#include "net.h"
#include <Arduino.h>
#include <PubSubClient.h>
#include <WiFi.h>
#include <WiFiClientSecure.h>
#include <Preferences.h>
#include <esp_system.h>
#include <time.h>
#include <ArduinoJson.h>
#include <HTTPClient.h>
#include "config.h"

static WiFiClientSecure tls;
static PubSubClient mqtt(tls);
static Net::Handler hPaid, hConfig;
static const char* T_SERVER = "chidopago/servidor/estado";  // retained: "online" | "offline"

// Contadores para el diagnóstico: por qué se cae la conexión es justo lo que no se ve desde el servidor.
static volatile uint32_t wifiDisc = 0;  // veces que el Wi-Fi perdió al router
static volatile int wifiReason = 0;     // último motivo (200 = sin beacons/señal, 201 = no ve la red, 15 = handshake...)
static uint32_t mqttDrops = 0;          // veces que se cayó MQTT con el Wi-Fi arriba o abajo
static int mqttState = 0;               // último estado de PubSubClient (-3 conexión perdida, -4 timeout)

void Net::begin(Handler onPaid, Handler onConfig) {
  hPaid = onPaid;
  hConfig = onConfig;
  WiFi.mode(WIFI_STA);
  // OJO: no usar WiFi.setSleep(false). Con Bluetooth activo (modo técnico por BLE) el ahorro de energía del Wi-Fi
  // debe quedar encendido: si no, NimBLEDevice::init() aborta en coex_enable y el módulo se reinicia en bucle.
  WiFi.setAutoReconnect(true);
  WiFi.onEvent([](arduino_event_id_t, arduino_event_info_t info) {
    wifiDisc = wifiDisc + 1;
    wifiReason = info.wifi_sta_disconnected.reason;
  }, ARDUINO_EVENT_WIFI_STA_DISCONNECTED);
  Preferences p;
  p.begin("cp", true);
#ifdef GENERIC_FIRMWARE
  // El firmware de fábrica es igual para todos: no lleva ningún Wi-Fi dentro, solo el que le dé el técnico.
  String ssid = p.getString("ssid", ""), pass = p.getString("pass", "");
#else
  String ssid = p.getString("ssid", WIFI_SSID), pass = p.getString("pass", WIFI_PASS);
#endif
  p.end();
  if (ssid.length()) WiFi.begin(ssid.c_str(), pass.c_str());
  tls.setCACert(MQTT_CA_PEM);  // se valida el servidor; nunca setInsecure()
  tls.setTimeout(8);
  mqtt.setServer(MQTT_HOST, MQTT_PORT);
  mqtt.setBufferSize(2048);
  mqtt.setKeepAlive(15);  // el servidor nota que se apagó en ~23 s
  mqtt.setCallback([this](char* topic, uint8_t* payload, unsigned int len) {
    // PubSubClient manda el PUBACK al volver de este callback: lo que haya que
    // persistir (crédito pendiente) debe quedar guardado antes de regresar.
    if (strcmp(topic, T_PAGADA) == 0 && hPaid) hPaid((const char*)payload, len);
    else if (strcmp(topic, T_CONFIG) == 0 && hConfig) hConfig((const char*)payload, len);
    else if (strcmp(topic, T_SERVER) == 0) onServerState((const char*)payload, len);
  });
  lastOk_ = millis();
}

static const char* resetReason() {
  switch (esp_reset_reason()) {
    case ESP_RST_POWERON: return "encendido";
    case ESP_RST_SW: return "software";
    case ESP_RST_PANIC: return "panic";
    case ESP_RST_INT_WDT: return "watchdog_int";
    case ESP_RST_TASK_WDT: return "watchdog_tarea";
    case ESP_RST_WDT: return "watchdog";
    case ESP_RST_BROWNOUT: return "brownout";
    case ESP_RST_DEEPSLEEP: return "deepsleep";
    default: return "otro";
  }
}

// Diagnóstico para el servidor: por qué arrancó, cuánto lleva encendido y cómo está la señal.
// Si "up" es chico, el módulo se reinició; si es grande, solo se reconectó.
char g_diagExtra[64] = "";  // lo llena main: versión de config y estado del modo oscuro

void Net::publishDiag() {
  char msg[360];
  snprintf(msg, sizeof msg,
           "{\"rst\":\"%s\",\"up\":%lu,\"heap\":%lu,\"minheap\":%lu,\"rssi\":%d,\"fw\":\"%s\",\"wd\":%lu,\"wr\":%d,\"md\":%lu,\"ms\":%d,\"x\":\"%s\"}",
           resetReason(), (unsigned long)(millis() / 1000), (unsigned long)ESP.getFreeHeap(), (unsigned long)ESP.getMinFreeHeap(),
           WiFi.RSSI(), FW_VERSION, (unsigned long)wifiDisc, (int)wifiReason, (unsigned long)mqttDrops, mqttState, g_diagExtra);
  mqtt.publish(T_DIAG, msg);
}

bool Net::connectMqtt() {
  // sesión persistente (cleanSession=false) + LWT retained para "en línea" en la app
  bool ok = mqtt.connect(ident.id, ident.id, ident.secret, T_ESTADO, 1, true, "offline", false);
  if (!ok) {
    Serial.printf("mqtt: fallo de conexión rc=%d\n", mqtt.state());
    return false;
  }
  mqtt.publish(T_ESTADO, "online", true);
  publishDiag();
  lastDiag_ = millis();
  mqtt.subscribe(T_CONFIG, 1);
  mqtt.subscribe(T_PAGADA, 1);
  serverDownAt_ = 0;
  serverSeen_ = false;
  mqtt.subscribe(T_SERVER, 1);
  return true;
}

void Net::onServerState(const char* payload, unsigned int len) {
  bool down = len == 7 && memcmp(payload, "offline", 7) == 0;
  uint32_t now = millis();
  // Si ya estaba caído al conectarnos no hay nada que esperar; si cae después, corre la misma gracia que sin internet
  // (un reinicio del backend no debe hacer parpadear la pantalla).
  if (!down) serverDownAt_ = 0;
  else if (!serverDownAt_) serverDownAt_ = (serverSeen_ ? now : now - OFFLINE_GRACE_MS - 1) | 1;
  serverSeen_ = true;
}

void Net::loop() {
  uint32_t now = millis();

  // Una caída de MQTT queda registrada con su motivo y la señal del momento.
  bool up = mqtt.connected();
  if (wasConnected_ && !up) {
    mqttDrops++;
    mqttState = mqtt.state();
    Serial.printf("mqtt: se cayó la conexión (estado %d, wifi %d, rssi %d)\n", mqttState, (int)WiFi.status(), WiFi.RSSI());
  }
  wasConnected_ = up;

  // Mucho tiempo sin conexión: se vuelve a empezar con el Wi-Fi (a veces la pila se queda atorada).
  if (!up && now - lastOk_ > WIFI_RESET_MS && now - lastWifiReset_ > WIFI_RESET_MS) {
    lastWifiReset_ = now;
    Serial.println("sin conexión por mucho tiempo: se reinicia el Wi-Fi");
    WiFi.disconnect(false);
    WiFi.reconnect();
  }

  if (WiFi.status() != WL_CONNECTED) return;
  if (!ntp_) {
    configTime(-6 * 3600, 0, "pool.ntp.org", "time.google.com");
    ntp_ = true;
  }
  if (time(nullptr) < 1700000000) return;  // sin hora no se puede validar el certificado
  if (!ident.provisioned) {  // de fábrica: sin MQTT; si la app dejó un pase, se canjea por credenciales
    redeem();
    return;
  }
  if (!mqtt.connected()) {
    if (lastTry_ == 0 || now - lastTry_ >= MQTT_RETRY_MS) {
      lastTry_ = now ? now : 1;
      connectMqtt();
    }
    return;
  }
  mqtt.loop();
  lastOk_ = now;
  if (now - lastDiag_ >= DIAG_EVERY_MS) {
    lastDiag_ = now;
    publishDiag();
  }
}

bool Net::connected() { return mqtt.connected(); }

uint32_t Net::offlineFor(uint32_t now) { return mqtt.connected() ? 0 : now - lastOk_; }

const char* Net::status() {
  if (WiFi.status() != WL_CONNECTED) return "Conectando a internet…";
  if (!mqtt.connected()) return "Conectando al servidor…";
  return "Esperando configuración…";
}

bool Net::publishResult(uint32_t folio, const char* txid, uint32_t pulses, bool ok) {
  if (!mqtt.connected()) return false;
  char msg[160];
  snprintf(msg, sizeof msg, "{\"folio\":%lu,\"transactionId\":\"%s\",\"ok\":%s,\"pulses\":%lu}",
           (unsigned long)folio, txid, ok ? "true" : "false", (unsigned long)pulses);
  return mqtt.publish(T_RESULTADO, msg);
}

void Net::saveWifi(const char* ssid, const char* pass) {
  Preferences p;
  p.begin("cp", false);
  p.putString("ssid", ssid);
  p.putString("pass", pass);
  p.end();
}

void Net::setWifi(const char* ssid, const char* pass) {
  // La app puede reenviar lo mismo si no le llegó la confirmación BLE: si ya está conectado o intentándolo con
  // esos mismos datos, no se reinicia el intento (cada reinicio vuelve a ocupar la antena y retrasa la conexión).
  Preferences p;
  p.begin("cp", true);
  bool same = p.getString("ssid", "") == ssid && p.getString("pass", "") == pass;
  p.end();
  wl_status_t st = WiFi.status();
  if (same && st != WL_NO_SSID_AVAIL && st != WL_CONNECT_FAILED) return;
  saveWifi(ssid, pass);
  WiFi.disconnect();
  WiFi.begin(ssid, pass);
  lastTry_ = 0;
}

void Net::forgetWifi() {
  Preferences p;
  p.begin("cp", false);
  p.remove("ssid");
  p.remove("pass");
  p.end();
  WiFi.disconnect();
}

int Net::wifiReasonCode() { return wifiReason; }

const char* Net::wifiState() {
  switch (WiFi.status()) {
    case WL_CONNECTED: return "conectado";
    case WL_NO_SSID_AVAIL: return "red_no_encontrada";
    case WL_CONNECT_FAILED: return "clave_incorrecta";
    default: return "conectando";
  }
}

// ---- Vinculación: el pase (un solo uso, lo dio un técnico por BLE) se canjea por id y secreto de MQTT ----
void Net::setPase(const char* token) {
  Preferences p;
  p.begin("cp", false);
  p.putString("pase", token);
  p.end();
  paseTries_ = 0;
  lastRedeem_ = 0;
  linkState_ = "Vinculando…";
}

void Net::redeem() {
  Preferences p;
  p.begin("cp", true);
  String pase = p.getString("pase", "");
  p.end();
  if (!pase.length()) return;
  uint32_t now = millis();
  if (lastRedeem_ && now - lastRedeem_ < 10000) return;
  lastRedeem_ = now ? now : 1;
  linkState_ = "Vinculando…";

  WiFiClientSecure c;
  c.setCACert(MQTT_CA_PEM);
  c.setTimeout(10);
  HTTPClient http;
  http.setTimeout(10000);
  String url = String("https://") + MQTT_HOST + "/provision/redeem";
  if (!http.begin(c, url)) return;
  http.addHeader("Content-Type", "application/json");
  JsonDocument req;
  req["deviceUid"] = ident.uid;
  req["token"] = pase;
  String body;
  serializeJson(req, body);
  int code = http.POST(body);
  String resp = code > 0 ? http.getString() : "";
  http.end();
  Serial.printf("vincular: respuesta %d\n", code);

  if (code == 200) {
    JsonDocument d;
    const char* id = nullptr;
    const char* sec = nullptr;
    if (!deserializeJson(d, resp)) {
      id = d["id"] | (const char*)nullptr;
      sec = d["secret"] | (const char*)nullptr;
    }
    if (id && sec && strlen(id) >= 3 && strlen(sec) >= 16) {
      identitySave(id, sec);  // se guarda ANTES de reiniciar: las credenciales no se pueden pedir otra vez
      Serial.printf("vinculado como %s, reiniciando\n", id);
      delay(300);
      ESP.restart();
    }
    linkState_ = "Respuesta inválida";
    return;
  }
  if (code == 403 || code == 404) {  // pase vencido o ya usado: no sirve reintentar
    Preferences q;
    q.begin("cp", false);
    q.remove("pase");
    q.end();
    linkState_ = "Pase vencido, vuelve a vincular";
    return;
  }
  if (++paseTries_ >= 6) {
    Preferences q;
    q.begin("cp", false);
    q.remove("pase");
    q.end();
    linkState_ = "Sin respuesta del servidor";
    return;
  }
  linkState_ = "Reintentando…";
}
