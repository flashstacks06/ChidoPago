#include <Arduino.h>
#include <Preferences.h>
#include <esp_mac.h>
#include "config.h"

Topics g_t;
Identity ident;

static void buildTopics() {
  snprintf(g_t.base, sizeof g_t.base, "chidopago/%s", ident.id);
  snprintf(g_t.estado, sizeof g_t.estado, "%s/estado", g_t.base);
  snprintf(g_t.config, sizeof g_t.config, "%s/config", g_t.base);
  snprintf(g_t.pagada, sizeof g_t.pagada, "%s/orden/pagada", g_t.base);
  snprintf(g_t.resultado, sizeof g_t.resultado, "%s/orden/resultado", g_t.base);
  snprintf(g_t.diag, sizeof g_t.diag, "%s/diag", g_t.base);
}

void identityLoad() {
  uint8_t mac[6];
  esp_read_mac(mac, ESP_MAC_WIFI_STA);
  snprintf(ident.uid, sizeof ident.uid, "%02x%02x%02x%02x%02x%02x", mac[0], mac[1], mac[2], mac[3], mac[4], mac[5]);
  Preferences p;
  p.begin("cp", true);
  String id = p.getString("mid", ""), sec = p.getString("msec", "");
  ident.unlinked = p.getBool("unlk", false);
  p.end();
  if (id.length() && sec.length()) {
    strlcpy(ident.id, id.c_str(), sizeof ident.id);
    strlcpy(ident.secret, sec.c_str(), sizeof ident.secret);
    ident.provisioned = true;
  }
#if !defined(GENERIC_FIRMWARE) && defined(MODULE_ID) && defined(MQTT_SECRET)
  else if (!ident.unlinked) {  // build antiguo con credenciales fijas (cp-0001): se sigue comportando igual
    strlcpy(ident.id, MODULE_ID, sizeof ident.id);
    strlcpy(ident.secret, MQTT_SECRET, sizeof ident.secret);
    ident.provisioned = true;
  }
#endif
  buildTopics();
}

void identitySave(const char* id, const char* secret) {
  Preferences p;
  p.begin("cp", false);
  p.putString("mid", id);
  p.putString("msec", secret);
  p.remove("unlk");
  p.remove("pase");
  p.remove("cfg");  // la config era de la identidad anterior
  p.end();
}

void identityClear() {
  Preferences p;
  p.begin("cp", false);
  p.remove("mid");
  p.remove("msec");
  p.remove("pase");
  p.remove("cfg");  // la configuración era del negocio anterior
  p.putBool("unlk", true);
  p.end();
}

const char* identityLine() {
  static char b[48];
  if (ident.provisioned) snprintf(b, sizeof b, "%s · Firmware %s", ident.id, FW_VERSION);
  else snprintf(b, sizeof b, "Sin vincular · %s", ident.uid + 6);
  return b;
}
