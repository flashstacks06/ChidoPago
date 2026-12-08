#pragma once
#include <functional>
#include <stdint.h>

// Wi-Fi + hora (NTP) + MQTT sobre TLS, con sesión persistente y LWT.
class Net {
 public:
  using Handler = std::function<void(const char* payload, unsigned int len)>;
  void begin(Handler onPaid, Handler onConfig);
  void loop();  // llamar seguido; puede bloquearse unos segundos al conectar
  bool connected();
  // ms sin conexión MQTT (0 si está conectado; cuenta desde el arranque si nunca conectó).
  uint32_t offlineFor(uint32_t now);
  // ms desde que el servidor avisó que no puede cobrar (0 si puede, o si nunca ha dicho nada).
  uint32_t serverDownFor(uint32_t now) const { return serverDownAt_ ? now - serverDownAt_ : 0; }
  const char* status();
  bool publishResult(uint32_t folio, const char* txid, uint32_t pulses, bool ok);
  // Wi-Fi: lo que da el técnico por BLE se guarda en NVS y manda sobre secrets.h.
  void setWifi(const char* ssid, const char* pass);
  void forgetWifi();
  // Vinculación de fábrica (ver identity.cpp): la app deja un pase por BLE y el módulo lo canjea por HTTPS.
  void setPase(const char* token);
  const char* linkState() const { return linkState_; }
  void saveWifi(const char* ssid, const char* pass);
  int wifiReasonCode();  // último motivo de desconexión (códigos de ESP-IDF)
  const char* wifiState();  // conectado | conectando | red_no_encontrada | clave_incorrecta

 private:
  bool connectMqtt();
  void publishDiag();
  void redeem();
  const char* linkState_ = "";
  uint8_t paseTries_ = 0;
  uint32_t lastRedeem_ = 0;
  uint32_t lastTry_ = 0, lastOk_ = 0, lastWifiReset_ = 0, lastDiag_ = 0;
  void onServerState(const char* payload, unsigned int len);
  uint32_t serverDownAt_ = 0;
  bool serverSeen_ = false;  // ya llegó el estado del servidor en esta conexión
  bool ntp_ = false, wasConnected_ = false;
};
