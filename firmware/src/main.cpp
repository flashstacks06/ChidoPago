#include <Arduino.h>
#include <ArduinoJson.h>
#include <Preferences.h>
#include <WiFi.h>
#include <HTTPClient.h>
#include <mbedtls/base64.h>
#include "config.h"
#include "ledger.h"
#include "net.h"
#include "tech.h"
#include "ui.h"

static Preferences prefs;
static bool bootDone = false;
static uint32_t unlinkAt = 0;      // el servidor lo desvinculó: cuándo borrar las credenciales
static uint32_t cfgChangedAt = 0;  // el redibujado espera a que dejen de llegar configs (si no, parpadea con cada versión)
static PulseEngine engine(PULSE_ON_MS, PULSE_OFF_MS);
static Ledger ledger(engine, PULSES_PER_PESO, MAX_PESOS_SANE);
static Outbox outbox{};  // resultados por avisar; solo se toca desde loop()
static Net net;
static Ui ui;

#ifdef USE_LVGL
// Pruebas de pantalla por serial, sin red (solo en el entorno lvgl): H inicio, D inicio oscuro, Q tamaño del QR (231, 211, 192, 154 px), P pago, O sin internet, U sin vincular, M modo técnico, B encendido, X salir.
static int demoMode = 0;
static uint32_t demoPesos = 15;
static ModuleConfig demoCfg;
extern bool g_forceDark;
extern int g_qrTarget;
static void demoStart(int mode, bool dark) {
  if (demoCfg.qr[0] == 0) {
    strcpy(demoCfg.name, "Purificadora Aqua Pura");
    strcpy(demoCfg.tagline, "Agua purificada · Garrafón");
    // Texto de prueba del largo de un QR de CoDi (no es un pago real).
    // Datos pseudoaleatorios de ~490 caracteres: da un QR denso de 77 módulos, como el de un cobro real (no se paga).
    uint32_t seed = 12345;
    for (int i = 0; i < 490; i++) {
      seed = seed * 1664525u + 1013904223u;
      demoCfg.qr[i] = "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789"[(seed >> 16) % 62];
    }
    demoCfg.qr[490] = 0;
  }
  g_forceDark = dark;
  demoMode = mode;
  ui.invalidate();
}
#endif
static Tech tech;
static ModuleConfig cfg;

static uint32_t paidUntil = 0, paidPesos = 0, paidFolio = 0;
static uint32_t lastPersisted = 0xFFFFFFFFu;

// El motor de pulsos corre en su propia tarea; el motor y el ledger se tocan solo dentro de este candado.
static portMUX_TYPE mux = portMUX_INITIALIZER_UNLOCKED;
struct Lock {
  Lock() { portENTER_CRITICAL(&mux); }
  ~Lock() { portEXIT_CRITICAL(&mux); }
};

// NA/NC del monedero (se elige en la app). Hay un opto para cada caso y el otro se queda apagado:
// PIN_PULSE va en paralelo con la señal (NA); PIN_PULSE_NC va en serie (NC), conduce en reposo y se
// corta durante el pulso (ver optoOn).
static volatile bool coinNc = false;

static void writeOpto(int pin, bool on) {
  digitalWrite(pin, (on == (PULSE_ACTIVE_HIGH != 0)) ? HIGH : LOW);
}

static void setPulse(bool pulse) {
  const bool nc = coinNc;
  const bool opto = optoOn(pulse, nc);
  writeOpto(PIN_PULSE, !nc && opto);
  writeOpto(PIN_PULSE_NC, nc && opto);
}

// Aplica y guarda lo que el técnico mandó desde la app. Corre en loop(); el motor se toca bajo el candado.
static void applyCoin(const CoinSettings& c) {
  {
    Lock l;
    engine.setTiming(c.onMs, c.offMs);
  }
  coinNc = c.nc;
  prefs.putUShort("coinOn", c.onMs);
  prefs.putUShort("coinOff", c.offMs);
  prefs.putBool("coinNc", c.nc);
  tech.setCoin(c);
}

static void pulseTask(void*) {
  for (;;) {
    bool level;
    {
      Lock l;
      level = engine.update(millis());
    }
    setPulse(level);
    vTaskDelay(1);  // 1 ms; prioridad mayor que loop(), así un TLS lento no deforma el pulso
  }
}

// Guarda lo que debe sobrevivir a un corte de luz: pulsos pendientes y créditos ya vistos.
static void persist() {
  uint32_t remaining;
  SeenIds seen;
  Ledger::Tracked tracked;
  {
    Lock l;
    remaining = engine.remaining();
    seen = ledger.seen();
    tracked = ledger.snapshot();
  }
  prefs.putUInt("pend", remaining);
  prefs.putBytes("seen", &seen, sizeof(seen));
  prefs.putBytes("trk", &tracked, sizeof(tracked));
  lastPersisted = remaining;
}

static void queueReport(const Credit& c, uint32_t pulses, bool ok) {
  Report r{};
  r.folio = c.folio;
  r.pulses = pulses;
  r.ok = ok;
  strlcpy(r.txid, c.txid, sizeof r.txid);
  outbox.push(r);
  prefs.putBytes("out", &outbox, sizeof(outbox));
}

static bool parseConfig(const char* json, size_t len, ModuleConfig& out, bool* unlinked = nullptr) {
  JsonDocument d;
  if (deserializeJson(d, json, len)) return false;
  if (!d["version"].is<uint32_t>()) return false;
  out.version = d["version"];
  if (unlinked) *unlinked = d["unlinked"] | false;
  strlcpy(out.name, d["name"] | "ChidoPago", sizeof out.name);
  strlcpy(out.qr, d["qr"] | "", sizeof out.qr);
  out.minPesos = d["minPesos"] | 1;
  out.maxPesos = d["maxPesos"] | 100;
  out.hasLogo = false;
  const char* lg = d["logo"] | "";
  size_t olen = 0;
  if (lg[0] && mbedtls_base64_decode(out.logo, sizeof out.logo, &olen, (const uint8_t*)lg, strlen(lg)) == 0 && olen == LOGO_BYTES)
    out.hasLogo = true;  // si no mide lo esperado se ignora y se dibuja el genérico
  const char* ac = d["accent"] | "";
  out.accent = (ac[0] == '#' && strlen(ac) == 7) ? (uint32_t)strtoul(ac + 1, nullptr, 16) : 0x0277BD;
  strlcpy(out.tagline, d["tagline"] | "", sizeof out.tagline);
  out.darkAuto = d["darkAuto"] | false;
  uint32_t df = d["darkFrom"] | 20, dt = d["darkTo"] | 6;
  out.darkFrom = df < 24 ? df : 20;
  out.darkTo = dt < 24 ? dt : 6;
  out.hasCoin = false;
  if (d["pulseOnMs"].is<uint32_t>() && d["pulseOffMs"].is<uint32_t>() && d["coinNc"].is<bool>()) {
    uint32_t on = d["pulseOnMs"], off = d["pulseOffMs"];
    if (coinValid(on, off)) {  // fuera de rango: se ignora el monedero, el resto de la config sí se aplica
      out.coin = {(uint16_t)on, (uint16_t)off, d["coinNc"].as<bool>()};
      out.hasCoin = true;
    }
  }
  return true;
}

// Captura por serial: al recibir 'S' se manda qué pantalla se ve y con qué datos (nunca secretos). La computadora
// la redibuja con el mismo ui.cpp (tools/ver_pantalla.py); el panel no se puede leer.
static void dumpScreen(uint32_t now, const char* techWifi, bool techWifiOk) {
  Serial.println("@@PANTALLA");
  Serial.printf("screen=%u\nms=%lu\n", ui.screen(), (unsigned long)now);
  Serial.printf("id=%s\nuid=%s\nprovisioned=%d\n", ident.id, ident.uid, ident.provisioned);
  Serial.printf("boot=%.3f\ndark=%d\n", ui.bootProgress(), ui.dark());
  Serial.printf("name=%s\ntagline=%s\naccent=%lu\n", cfg.name, cfg.tagline, (unsigned long)cfg.accent);
  Serial.printf("qr=%s\n", cfg.qr);
  if (cfg.hasLogo) {
    Serial.print("logo=");
    for (size_t i = 0; i < LOGO_BYTES; i++) Serial.printf("%02x", cfg.logo[i]);
    Serial.println();
  }
  Serial.printf("pesos=%lu\nfolio=%lu\n", (unsigned long)paidPesos, (unsigned long)paidFolio);
  if (tech.active())
    Serial.printf("code=%s\nwifi=%s\nwifiOk=%d\nsecs=%lu\n", tech.code(), techWifi, techWifiOk,
                  (unsigned long)tech.secondsLeft(now));
  Serial.println("@@FIN");
}

#ifndef GENERIC_FIRMWARE
// Wi-Fi por USB para pruebas (tools/wifi.py). El firmware de fábrica no lo lleva: ahí el Wi-Fi solo entra por BLE.
static void serialScan() {
  WiFi.disconnect();  // no se puede escanear mientras intenta conectarse
  delay(200);
  int n = WiFi.scanNetworks();
  Serial.println("@@REDES");
  for (int i = 0; i < n; i++)
    Serial.printf("%d\t%d\t%d\t%s\n", (int)WiFi.RSSI(i), (int)WiFi.encryptionType(i), (int)WiFi.channel(i), WiFi.SSID(i).c_str());
  Serial.println("@@FIN");
  WiFi.scanDelete();
  WiFi.reconnect();
}

// 'T': ¿hay portal de acceso? ¿la red deja salir a los puertos del servidor?
static void serialTest() {
  Serial.println("@@PRUEBA");
  Serial.printf("wifi: %s «%s» ip %s dns %s rssi %d motivo %d\n", net.wifiState(), WiFi.SSID().c_str(),
                WiFi.localIP().toString().c_str(), WiFi.dnsIP().toString().c_str(), (int)WiFi.RSSI(), net.wifiReasonCode());
  HTTPClient http;
  http.setTimeout(6000);
  int code = http.begin("http://connectivitycheck.gstatic.com/generate_204") ? http.GET() : -1;
  Serial.printf("portal: respuesta %d (204 = sin portal) %s\n", code, code > 0 && code != 204 ? http.getLocation().c_str() : "");
  http.end();
  const uint16_t ports[] = {443, MQTT_PORT};
  for (uint16_t port : ports) {
    WiFiClient c;
    bool ok = c.connect(MQTT_HOST, port, 6000);
    Serial.printf("servidor:%u %s\n", port, ok ? "abre" : "NO abre");
    c.stop();
  }
  Serial.println("@@FIN");
}

// "W<red>\t<clave>\n": intenta conectarse y solo guarda la red si lo logra (si no, se conserva la anterior).
static void serialWifi() {
  Serial.setTimeout(1000);
  String line = Serial.readStringUntil('\n');
  int tab = line.indexOf('\t');
  String ssid = tab < 0 ? line : line.substring(0, tab), pass = tab < 0 ? String() : line.substring(tab + 1);
  if (!ssid.length()) return;
  WiFi.disconnect();
  delay(200);
  WiFi.begin(ssid.c_str(), pass.c_str());
  for (uint32_t t = millis(); WiFi.status() != WL_CONNECTED && millis() - t < 20000;) delay(100);
  Serial.println("@@WIFI");
  if (WiFi.status() == WL_CONNECTED) {
    net.saveWifi(ssid.c_str(), pass.c_str());  // sin reconectar: ya está dentro
    Serial.printf("ok=1\nip=%s\nrssi=%d\n", WiFi.localIP().toString().c_str(), (int)WiFi.RSSI());
  } else {
    Serial.printf("ok=0\nestado=%s\nmotivo=%d\n", net.wifiState(), net.wifiReasonCode());
  }
  Serial.println("@@FIN");
  if (WiFi.status() != WL_CONNECTED) {
    Serial.flush();
    delay(200);
    ESP.restart();  // vuelve a la red guardada
  }
}
#endif

static void onConfig(const char* payload, unsigned int len) {
  ModuleConfig n;
  bool unlinked = false;
  if (!parseConfig(payload, len, n, &unlinked)) {
    Serial.println("config inválida, se ignora");
    return;
  }
  if (n.version <= cfg.version) return;  // solo se aplica una versión más nueva
  if (unlinked) {
    // En modo técnico la app manda además "desvincular" por BLE: se le da tiempo para no cortarle la conexión.
    uint32_t at = millis() + (tech.active() ? 10000 : 1000);
    unlinkAt = at ? at : 1;
    Serial.println("el servidor desvinculó este módulo");
    return;
  }
  cfg = n;
  prefs.putString("cfg", String(payload).substring(0, len));
  prefs.putString("cfgid", ident.id);
  if (n.hasCoin) applyCoin(n.coin);  // el técnico cambió el monedero por internet
  cfgChangedAt = millis() ? millis() : 1;
  Serial.printf("config v%lu aplicada\n", (unsigned long)cfg.version);
}

static void onPaid(const char* payload, unsigned int len) {
  JsonDocument d;
  if (deserializeJson(d, payload, len)) {
    Serial.println("orden/pagada con JSON inválido");
    return;
  }
  Credit c{};
  c.folio = d["folio"] | 0;
  c.pesos = d["pesos"] | 0;
  strlcpy(c.txid, d["transactionId"] | "", sizeof c.txid);

  bool expired = creditExpired(d["at"] | 0u, (uint32_t)time(nullptr), CREDIT_TTL_S);
  Ledger::Result r;
  {
    Lock l;
    r = ledger.onCredit(c, expired);
  }
  switch (r) {
    case Ledger::Accepted:
      persist();  // antes de volver (y de que se mande el PUBACK)
      paidPesos = c.pesos;
      paidFolio = c.folio;
      paidUntil = millis() + PAID_SCREEN_MS;
      Serial.printf("crédito $%lu folio %lu aceptado\n", (unsigned long)c.pesos, (unsigned long)c.folio);
      break;
    case Ledger::Duplicate:
      Serial.printf("crédito repetido %s, ignorado\n", c.txid);
      break;
    case Ledger::Invalid:
      Serial.println("crédito inválido, ignorado");
      break;
    case Ledger::Expired:
      queueReport(c, 0, false);  // el servidor lo pasa a "por resolver"
      Serial.printf("crédito del folio %lu llegó tarde, no se entrega\n", (unsigned long)c.folio);
      break;
  }
}

void setup() {
  Serial.begin(115200);
  prefs.begin("cp", false);
  identityLoad();  // id y secreto de MQTT: de NVS (o fijos en el build antiguo); sin ellos el módulo está sin vincular

  // Ajustes del monedero guardados (o los de config.h). Se cargan antes de tocar el pin: con NC el
  // reposo es "conduciendo", y un nivel equivocado al arrancar se vería como una moneda en la máquina.
  CoinSettings coin{PULSE_ON_MS, PULSE_OFF_MS, false};
  uint16_t sOn = prefs.getUShort("coinOn", coin.onMs), sOff = prefs.getUShort("coinOff", coin.offMs);
  if (coinValid(sOn, sOff)) coin = {sOn, sOff, prefs.getBool("coinNc", false)};
  engine.setTiming(coin.onMs, coin.offMs);
  coinNc = coin.nc;
  tech.setCoin(coin);
  pinMode(PIN_PULSE, OUTPUT);
  pinMode(PIN_PULSE_NC, OUTPUT);
  setPulse(false);

  ui.begin();

  // La config guardada solo vale si es de ESTE módulo: tras vincularlo de nuevo, la anterior tendría otro QR y una
  // versión mayor que haría ignorar las nuevas.
  String saved = prefs.getString("cfg", "");
  if (saved.length() && prefs.getString("cfgid", "") == ident.id) parseConfig(saved.c_str(), saved.length(), cfg);

  SeenIds seen;
  if (prefs.getBytesLength("seen") == sizeof(seen) && prefs.getBytes("seen", &seen, sizeof(seen)) == sizeof(seen)) {
    Lock l;
    ledger.seen() = seen;
  }
  uint32_t pend = prefs.getUInt("pend", 0);
  if (pend > 0) {  // se cortó la luz a media entrega: terminar lo que faltaba
    Lock l;
    engine.add(pend);
  }
  lastPersisted = pend;
  Ledger::Tracked tracked;
  if (prefs.getBytesLength("trk") == sizeof(tracked) && prefs.getBytes("trk", &tracked, sizeof(tracked)) == sizeof(tracked)) {
    Lock l;
    ledger.restore(tracked);
  }
  if (prefs.getBytesLength("out") != sizeof(outbox) || prefs.getBytes("out", &outbox, sizeof(outbox)) != sizeof(outbox) ||
      outbox.count > Outbox::N)
    outbox = Outbox{};

  xTaskCreatePinnedToCore(pulseTask, "pulses", 2048, nullptr, 5, nullptr, 1);
  net.begin(onPaid, onConfig);
  tech.begin(&net, applyCoin);
}

void loop() {
  net.loop();
  // De fábrica: modo técnico automático. Un módulo desvinculado no: ahí hace falta el botón interno.
  if (!ident.provisioned && !ident.unlinked && !tech.active()) tech.enter(millis());
  tech.loop(millis());

  // 15 minutos sin conexión y nada que entregar: reiniciar es mejor que quedarse atorado (el crédito pendiente
  // y los pulsos por dar ya están guardados en flash). Nunca en modo técnico ni a media entrega.
  if (ident.provisioned && net.offlineFor(millis()) > OFFLINE_RESTART_MS && !tech.active()) {
    bool idle;
    {
      Lock l;
      idle = engine.remaining() == 0;
    }
    if (idle) {
      Serial.println("15 min sin conexión: se reinicia el módulo");
      delay(200);
      ESP.restart();
    }
  }

  // Desvinculado desde internet: primero se termina de dar el crédito ya pagado.
  if (unlinkAt && (int32_t)(millis() - unlinkAt) >= 0) {
    bool idle;
    {
      Lock l;
      idle = engine.remaining() == 0;
    }
    if (idle) {
      identityClear();
      delay(300);
      ESP.restart();
    }
  }

  // Créditos cuyos pulsos ya salieron todos: avisar al backend (ACREDITADA -> ENTREGADA).
  for (;;) {
    Credit done;
    bool any;
    {
      Lock l;
      any = ledger.popFinished(done);
    }
    if (!any) break;
    queueReport(done, done.pesos * PULSES_PER_PESO, true);
    persist();  // ya no está "a medio entregar"
  }
  // Lo que no salga ahora (sin conexión) se reintenta en la siguiente vuelta, incluso tras un reinicio.
  while (outbox.count) {
    const Report& r = outbox.items[0];
    if (!net.publishResult(r.folio, r.txid, r.pulses, r.ok)) break;
    outbox.pop();
    prefs.putBytes("out", &outbox, sizeof(outbox));
  }

  // Guardar el avance cada peso entregado (no cada pulso, para no desgastar la flash).
  uint32_t rem;
  {
    Lock l;
    rem = engine.remaining();
  }
  if (rem != lastPersisted && rem % PULSES_PER_PESO == 0) persist();

  uint32_t now = millis();
  {
    static uint32_t lastX = 0;
    if (now - lastX > 5000) {
      lastX = now;
      time_t tt = time(nullptr);
      struct tm lt;
      localtime_r(&tt, &lt);
      extern char g_diagExtra[64];
      snprintf(g_diagExtra, sizeof g_diagExtra, "cv%lu da%d %u-%u h%d", (unsigned long)cfg.version, cfg.darkAuto, cfg.darkFrom, cfg.darkTo, lt.tm_hour);
    }
  }
  if (cfgChangedAt && now - cfgChangedAt > 500) {
    cfgChangedAt = 0;
    ui.invalidate();
  }
  const char* techWifi = "";
  bool techWifiOk = false;
#ifdef USE_LVGL
  if (demoMode == 1) ui.home(demoCfg);
  else if (demoMode == 2) ui.paid(demoPesos, 12345);
  else if (demoMode == 3) ui.offline("Purificadora Aqua Pura");
  else if (demoMode == 4) ui.unlinked();
  else if (demoMode == 5) ui.tech("4f2a91c3", "Conectado", true, 240 - (millis() / 1000) % 240);
  else if (demoMode == 6) ui.boot(0.7f);
  else
#endif
  if (tech.active()) {
    const char* w = net.wifiState();
    const char* link = net.linkState();
    const char* txt = link[0] ? link : !strcmp(w, "conectado") ? "Conectado" : !strcmp(w, "red_no_encontrada") ? "Red no encontrada" : !strcmp(w, "clave_incorrecta") ? "Clave incorrecta" : "Conectando…";
    techWifi = txt;
    techWifiOk = !strcmp(w, "conectado");
    ui.tech(tech.code(), txt, techWifiOk, tech.secondsLeft(now));
  } else if (unlinkAt || (!ident.provisioned && ident.unlinked)) {
    ui.unlinked();
  } else if (!bootDone) {
    // Encendido: todo ocurre aquí; la barra llena antes de mostrar el Inicio.
    bool wifi = net.wifiState()[0] == 'c' && !strcmp(net.wifiState(), "conectado");
    bool hora = time(nullptr) > 1700000000;
    bool mq = net.connected();
    bool cfgOk = cfg.qr[0];
    float target = !wifi ? 0.2f : !hora ? 0.45f : !mq ? 0.7f : !cfgOk ? 0.95f : 1.0f;
    if (now > BOOT_TIMEOUT_MS) target = 1.0f;  // sin red: se muestra lo que haya (Inicio con lo guardado o "solo monedas")
    if (ui.boot(target) && (target >= 1.0f)) {
      delay(250);
      bootDone = true;
      ui.invalidate();
    }
  } else if (paidUntil && (int32_t)(paidUntil - now) > 0) ui.paid(paidPesos, paidFolio);
  else if (net.offlineFor(now) > OFFLINE_GRACE_MS || net.serverDownFor(now) > OFFLINE_GRACE_MS) ui.offline(cfg.name[0] ? cfg.name : "ChidoPago");
  else if (cfg.qr[0]) ui.home(cfg);
  else ui.boot(0.95f);

#ifdef USE_LVGL
  lvglLoop();
#endif
  while (Serial.available()) {
    int c = Serial.read();
#ifdef USE_LVGL
    if (c == 'H') demoStart(1, false);
    else if (c == 'D') demoStart(1, true);
    else if (c == 'Q') {  // lado del QR: 231 (3 px) -> 211 (2.75) -> 192 (2.5) -> 154 (2), con un QR de 77 módulos
      g_qrTarget = g_qrTarget == 231 ? 211 : g_qrTarget == 211 ? 192 : g_qrTarget == 192 ? 154 : 231;
      demoStart(1, g_forceDark);
    }
    else if (c == 'P') demoStart(2, false);
    else if (c == 'O') demoStart(3, false);
    else if (c == 'U') demoStart(4, false);
    else if (c == 'M') demoStart(5, false);
    else if (c == 'B') demoStart(6, false);
    else if (c == 'X') { demoMode = 0; g_forceDark = false; ui.invalidate(); }
    else
#endif
    if (c == 'S') dumpScreen(now, techWifi, techWifiOk);
#ifndef GENERIC_FIRMWARE
    else if (c == 'E') serialScan();
    else if (c == 'W') serialWifi();
    else if (c == 'T') serialTest();
#endif
  }

  delay(5);
}
