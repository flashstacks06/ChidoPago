// Copia a secrets.h (NO se sube al repo) y llena. Es provisional: cuando exista el modo
// técnico por BLE, el Wi-Fi y las credenciales del módulo se guardarán en NVS desde la app.
// Aquí NUNCA va una llave de pey: el módulo solo habla con tu Mosquitto.
#pragma once

#define WIFI_SSID "mi-wifi"
#define WIFI_PASS "mi-clave"

#define MODULE_ID "cp-0001"            // igual al id del módulo en el backend
#define MQTT_HOST "mqtt.ejemplo.me"    // tu dominio (DuckDNS/.me)
#define MQTT_PORT 8883
#define MQTT_USER "cp-0001"
#define MQTT_SECRET "secreto-de-este-modulo"

// CA que firmó el certificado de Mosquitto (p. ej. ISRG Root X1 si usas Let's Encrypt).
static const char MQTT_CA_PEM[] = R"PEM(
-----BEGIN CERTIFICATE-----
PEGA AQUÍ LA CA
-----END CERTIFICATE-----
)PEM";
