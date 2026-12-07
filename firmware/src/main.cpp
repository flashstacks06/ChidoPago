#include <Arduino.h>
#include <ArduinoJson.h>
#include <Preferences.h>
#include <mbedtls/base64.h>
#include "config.h"
#include "ledger.h"
#include "net.h"
#include "tech.h"
#include "ui.h"

static Preferences prefs;
static bool bootDone = false;
static uint32_t cfgChangedAt = 0;  // el redibujado espera a que dejen de llegar configs (si no, parpadea con cada versión)
static PulseEngine engine(PULSE_ON_MS, PULSE_OFF_MS);
static Ledger ledger(engine, PULSES_PER_PESO, MAX_PESOS_SANE);
static Outbox outbox{};  // resultados por avisar; solo se toca desde loop()
static Net net;
static Ui ui;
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

// NA/NC del monedero: con NC el opto conduce en reposo y se corta durante el pulso (ver optoOn).
static volatile bool coinNc = false;

static void setPulse(bool pulse) {
  bool opto = optoOn(pulse, coinNc);
  digitalWrite(PIN_PULSE, (opto == (PULSE_ACTIVE_HIGH != 0)) ? HIGH : LOW);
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

static bool parseConfig(const char* json, size_t len, ModuleConfig& out) {
  JsonDocument d;
  if (deserializeJson(d, json, len)) return false;
  if (!d["version"].is<uint32_t>()) return false;
  out.version = d["version"];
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

static void onConfig(const char* payload, unsigned int len) {
  ModuleConfig n;
  if (!parseConfig(payload, len, n)) {
    Serial.println("config inválida, se ignora");
    return;
  }
  if (n.version <= cfg.version) return;  // solo se aplica una versión más nueva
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
  if (!ident.provisioned && !tech.active()) tech.enter(millis());  // de fábrica: modo técnico automático
  tech.loop(millis());

  // 15 minutos sin conexión y nada que entregar: reiniciar es mejor que quedarse atorado (el crédito pendiente
  // y los pulsos por dar ya están guardados en flash). Nunca en modo técnico ni a media entrega.
  if (net.offlineFor(millis()) > OFFLINE_RESTART_MS && !tech.active()) {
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
  if (tech.active()) {
    const char* w = net.wifiState();
    const char* link = net.linkState();
    const char* txt = link[0] ? link : !strcmp(w, "conectado") ? "Conectado" : !strcmp(w, "red_no_encontrada") ? "Red no encontrada" : !strcmp(w, "clave_incorrecta") ? "Clave incorrecta" : "Conectando…";
    ui.tech(tech.code(), txt, !strcmp(w, "conectado"), tech.secondsLeft(now));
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
  else if (net.offlineFor(now) > OFFLINE_GRACE_MS) ui.offline(cfg.name[0] ? cfg.name : "ChidoPago");
  else if (cfg.qr[0]) ui.home(cfg);
  else ui.boot(0.95f);

  delay(5);
}
