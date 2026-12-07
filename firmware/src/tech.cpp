#include "tech.h"
#include <ArduinoJson.h>
#include <NimBLEDevice.h>
#include <WiFi.h>
#include <mbedtls/md.h>
#include "config.h"
#include "net.h"

#define UUID_BASE_SUFFIX "-5c3d-4b8a-9f00-c0d1c0d1aa01"
#define UUID(n) "7a1e" n UUID_BASE_SUFFIX
static const char* SVC = UUID("0001");
static const char* C_INFO = UUID("0002");     // leer
static const char* C_WIFI = UUID("0003");     // escribir {"ssid","pass"}
static const char* C_CMD = UUID("0004");      // escribir "reiniciar" | "olvidar-wifi"
static const char* C_ESTADO = UUID("0005");   // notificar
static const char* C_VINCULO = UUID("0006");  // leer
static const char* C_REDES = UUID("0007");    // leer: redes de 2.4 GHz que ve el módulo
static const char* C_MONEDERO = UUID("0008"); // leer/escribir {"on":ms,"off":ms,"nc":bool}
static const char* C_PASE = UUID("0009");     // escribir: pase de vinculación (un solo uso) que dio el servidor al técnico

#ifndef PIN_TECH_BUTTON
#define PIN_TECH_BUTTON 0
#endif
#define TECH_HOLD_MS 5000
#define TECH_WINDOW_MS (5UL * 60UL * 1000UL)

// Lo que escribe la app se aplica desde loop(), no desde la tarea de BLE.
struct TechAccess {
  static Tech* self;
  static bool wifiPending;
  static char ssid[33], pass[64];
  static uint8_t cmd;  // 1 reiniciar, 2 olvidar wifi, 3 buscar redes, 4 desvincular
  static bool paseSet;
  static char pase[72];
  static bool coinPending;
  static CoinSettings coin;
};
bool TechAccess::coinPending = false;
CoinSettings TechAccess::coin{50, 50, false};
Tech* TechAccess::self = nullptr;
bool TechAccess::wifiPending = false;
char TechAccess::ssid[33] = "";
char TechAccess::pass[64] = "";
uint8_t TechAccess::cmd = 0;
bool TechAccess::paseSet = false;
char TechAccess::pase[72] = "";

static NimBLECharacteristic *cInfo, *cEstado, *cVinculo, *cRedes, *cMonedero;
static bool connected = false;

// Primeros 8 hex de HMAC-SHA256(secreto, "vincular:" + id): el código que se ve en pantalla.
// Sin vincular no hay secreto: el código es aleatorio en cada arranque (solo sirve para reconocer el módulo en pantalla).
static void linkCode(char out[9]) {
  if (!ident.provisioned) {
    snprintf(out, 9, "%08lx", (unsigned long)esp_random());
    return;
  }
  char msg[40];
  snprintf(msg, sizeof msg, "vincular:%s", ident.id);
  uint8_t mac[32];
  mbedtls_md_hmac(mbedtls_md_info_from_type(MBEDTLS_MD_SHA256), (const uint8_t*)ident.secret, strlen(ident.secret),
                  (const uint8_t*)msg, strlen(msg), mac);
  for (int i = 0; i < 4; i++) snprintf(out + i * 2, 3, "%02x", mac[i]);
}

class ServerCb : public NimBLEServerCallbacks {
  void onConnect(NimBLEServer*, NimBLEConnInfo&) override { connected = true; }
  void onDisconnect(NimBLEServer*, NimBLEConnInfo&, int) override {
    connected = false;
    if (TechAccess::self && TechAccess::self->active()) NimBLEDevice::startAdvertising();
  }
};

class CharCb : public NimBLECharacteristicCallbacks {
  void onRead(NimBLECharacteristic* c, NimBLEConnInfo&) override {
    if (c != cInfo) return;
    JsonDocument d;
    d["id"] = ident.provisioned ? ident.id : "";
    d["uid"] = ident.uid;
    d["fw"] = FW_VERSION;
    d["ssid"] = WiFi.SSID();
    std::string s;
    serializeJson(d, s);
    c->setValue(s);
  }

  void onWrite(NimBLECharacteristic* c, NimBLEConnInfo&) override {
    // Solo se acepta en modo técnico (con el botón físico). Fuera de él ni siquiera se anuncia.
    if (!TechAccess::self || !TechAccess::self->active()) return;
    std::string v = c->getValue();
    if (c->getUUID().equals(NimBLEUUID(C_WIFI))) {
      JsonDocument d;
      if (deserializeJson(d, v) || !d["ssid"].is<const char*>()) return;
      const char* ssid = d["ssid"];
      const char* pass = d["pass"] | "";
      if (!ssid[0] || strlen(ssid) > 32 || strlen(pass) > 63) return;
      strlcpy(TechAccess::ssid, ssid, sizeof TechAccess::ssid);
      strlcpy(TechAccess::pass, pass, sizeof TechAccess::pass);
      TechAccess::wifiPending = true;
    } else if (c->getUUID().equals(NimBLEUUID(C_MONEDERO))) {
      JsonDocument d;
      if (deserializeJson(d, v)) return;
      if (!d["on"].is<uint32_t>() || !d["off"].is<uint32_t>() || !d["nc"].is<bool>()) return;
      uint32_t on = d["on"], off = d["off"];
      if (!coinValid(on, off)) return;  // fuera de rango: se descarta, queda lo que había
      TechAccess::coin = {(uint16_t)on, (uint16_t)off, d["nc"].as<bool>()};
      TechAccess::coinPending = true;
    } else if (c->getUUID().equals(NimBLEUUID(C_PASE))) {
      if (v.size() < 20 || v.size() >= sizeof TechAccess::pase) return;
      for (char ch : v) if (!isalnum((unsigned char)ch) && ch != '-' && ch != '_') return;  // base64url
      strlcpy(TechAccess::pase, v.c_str(), sizeof TechAccess::pase);
      TechAccess::paseSet = true;
    } else if (c->getUUID().equals(NimBLEUUID(C_CMD))) {
      if (v == "reiniciar") TechAccess::cmd = 1;
      else if (v == "desvincular") TechAccess::cmd = 4;
      else if (v == "olvidar-wifi") TechAccess::cmd = 2;
      else if (v == "redes") TechAccess::cmd = 3;
    }
  }
};

static std::string coinJson(const CoinSettings& c) {
  JsonDocument d;
  d["on"] = c.onMs;
  d["off"] = c.offMs;
  d["nc"] = c.nc;
  std::string s;
  serializeJson(d, s);
  return s;
}

void Tech::setCoin(const CoinSettings& c) {
  coin_ = c;
  if (cMonedero) cMonedero->setValue(coinJson(c));
}

void Tech::begin(Net* net, CoinCb onCoin) {
  net_ = net;
  onCoin_ = onCoin;
  TechAccess::self = this;
  pinMode(PIN_TECH_BUTTON, INPUT_PULLUP);
  linkCode(code_);

  static char bleName[32];
  snprintf(bleName, sizeof bleName, "ChidoPago-%s", ident.provisioned ? ident.id : ident.uid + 6);
  NimBLEDevice::init(bleName);
  NimBLEServer* server = NimBLEDevice::createServer();
  server->setCallbacks(new ServerCb());
  NimBLEService* svc = server->createService(SVC);
  auto* cb = new CharCb();
  cInfo = svc->createCharacteristic(C_INFO, NIMBLE_PROPERTY::READ);
  auto* cWifi = svc->createCharacteristic(C_WIFI, NIMBLE_PROPERTY::WRITE);
  auto* cCmd = svc->createCharacteristic(C_CMD, NIMBLE_PROPERTY::WRITE);
  cEstado = svc->createCharacteristic(C_ESTADO, NIMBLE_PROPERTY::READ | NIMBLE_PROPERTY::NOTIFY);
  cVinculo = svc->createCharacteristic(C_VINCULO, NIMBLE_PROPERTY::READ);
  cRedes = svc->createCharacteristic(C_REDES, NIMBLE_PROPERTY::READ);
  cRedes->setValue(std::string("{\"seq\":0,\"redes\":[]}"));
  cMonedero = svc->createCharacteristic(C_MONEDERO, NIMBLE_PROPERTY::READ | NIMBLE_PROPERTY::WRITE);
  cMonedero->setValue(coinJson(coin_));
  auto* cPase = svc->createCharacteristic(C_PASE, NIMBLE_PROPERTY::WRITE);
  for (auto* c : {cInfo, cWifi, cCmd, cMonedero, cPase}) c->setCallbacks(cb);
  cVinculo->setValue(std::string(code_));
  svc->start();

  NimBLEAdvertising* adv = NimBLEDevice::getAdvertising();
  adv->addServiceUUID(SVC);
  adv->enableScanResponse(true);
  // Sin anunciar hasta que se active el modo técnico.
}

void Tech::enter(uint32_t now) {
  active_ = true;
  until_ = now + TECH_WINDOW_MS;
  NimBLEDevice::startAdvertising();
  Serial.println("modo técnico: activado");
}

void Tech::leave() {
  active_ = false;
  NimBLEDevice::stopAdvertising();
  if (connected) {
    for (auto& peer : NimBLEDevice::getServer()->getPeerDevices()) NimBLEDevice::getServer()->disconnect(peer);
  }
  Serial.println("modo técnico: desactivado");
}

// Escanea (bloquea unos segundos) y deja la lista en la característica REDES. "seq" cambia en cada
// escaneo para que la app sepa cuándo hay datos nuevos. Solo el 2.4 GHz: las únicas redes que sirven.
void Tech::scanNetworks() {
  static uint32_t seq = 0;
  int n = WiFi.scanNetworks(false, false);
  if (n < 0) {  // el intento de conexión en curso estorba al escaneo
    WiFi.disconnect();
    delay(300);
    n = WiFi.scanNetworks(false, false);
  }
  JsonDocument d;
  d["seq"] = ++seq;
  JsonArray arr = d["redes"].to<JsonArray>();
  bool used[64] = {false};
  for (int k = 0; k < 10; k++) {  // las 10 más fuertes, sin repetir nombre
    int best = -1;
    for (int i = 0; i < n && i < 64; i++) {
      if (used[i] || WiFi.SSID(i).length() == 0) continue;
      if (best < 0 || WiFi.RSSI(i) > WiFi.RSSI(best)) best = i;
    }
    if (best < 0) break;
    String name = WiFi.SSID(best);
    for (int i = 0; i < n && i < 64; i++) if (WiFi.SSID(i) == name) used[i] = true;
    JsonObject o = arr.add<JsonObject>();
    o["s"] = name;
    o["r"] = WiFi.RSSI(best);
    o["c"] = WiFi.encryptionType(best) != WIFI_AUTH_OPEN;
  }
  WiFi.scanDelete();
  std::string out;
  serializeJson(d, out);
  while (out.size() > 480 && arr.size() > 1) {  // cabe en un solo valor BLE
    arr.remove(arr.size() - 1);
    out.clear();
    serializeJson(d, out);
  }
  cRedes->setValue(out);
  Serial.printf("redes: %d encontradas\n", n);
}

void Tech::notifyState() {
  JsonDocument d;
  d["wifi"] = net_->wifiState();
  d["ssid"] = WiFi.SSID();
  d["ip"] = WiFi.localIP().toString();
  d["mqtt"] = net_->connected();
  d["link"] = net_->linkState();
  std::string s;
  serializeJson(d, s);
  cEstado->setValue(s);
  if (connected) cEstado->notify();
}

void Tech::loop(uint32_t now) {
  // Botón (activo en bajo): mantener ~5 s entra al modo; un toque corto adentro lo cierra.
  bool down = digitalRead(PIN_TECH_BUTTON) == LOW;
  if (down && !pressedAt_) pressedAt_ = now ? now : 1;
  if (down && pressedAt_ && !active_ && now - pressedAt_ >= TECH_HOLD_MS) {
    enter(now);
    pressedAt_ = 0xFFFFFFFFu;  // ya consumido hasta soltar
  }
  if (!down) {
    if (active_ && pressedAt_ && pressedAt_ != 0xFFFFFFFFu && now - pressedAt_ > 50 && now - pressedAt_ < 1000) leave();
    pressedAt_ = 0;
  }
  if (!active_) return;
  if ((int32_t)(until_ - now) <= 0) {
    leave();
    return;
  }

  if (TechAccess::wifiPending) {
    TechAccess::wifiPending = false;
    net_->setWifi(TechAccess::ssid, TechAccess::pass);
    until_ = now + TECH_WINDOW_MS;
    Serial.printf("wifi nuevo: %s\n", TechAccess::ssid);
  }
  if (TechAccess::coinPending) {
    TechAccess::coinPending = false;
    if (onCoin_) onCoin_(TechAccess::coin);
    until_ = now + TECH_WINDOW_MS;
    Serial.printf("monedero: pulso %u ms, separación %u ms, %s\n", TechAccess::coin.onMs, TechAccess::coin.offMs,
                  TechAccess::coin.nc ? "NC" : "NA");
  }
  if (TechAccess::paseSet) {
    TechAccess::paseSet = false;
    net_->setPase(TechAccess::pase);
    until_ = now + TECH_WINDOW_MS;
    Serial.println("vincular: pase recibido");
  }
  if (TechAccess::cmd) {
    uint8_t c = TechAccess::cmd;
    TechAccess::cmd = 0;
    if (c == 2) net_->forgetWifi();
    if (c == 3) scanNetworks();
    if (c == 4) {  // desvincular: solo llega aquí en modo técnico (botón físico)
      identityClear();
      Serial.println("desvinculado");
      delay(300);
      ESP.restart();
    }
    if (c == 1) {
      delay(300);
      ESP.restart();
    }
  }
  if (now - lastNotify_ >= 1000) {
    lastNotify_ = now;
    notifyState();
  }
}
