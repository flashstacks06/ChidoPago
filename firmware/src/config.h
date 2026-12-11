#pragma once
#include <stddef.h>
#include <stdint.h>
#include "secrets.h"  // copia secrets.example.h a secrets.h
#include "coin_settings.h"

#define FW_VERSION "1.0.0"

// ---- Monedero: SR-1213 (unimoneda, 12 V) ----
// Moneda de muestra de $1 → 1 pulso por peso. Selector del monedero en N.O. (el módulo en NA, en
// paralelo con el cable blanco) y velocidad en "medium". Medido con osciloscopio (dic 2026): el pulso
// en "medium" dura ~40 ms (la etiqueta dice 50 ms), baja de 12 V a 0 V. Se ajusta desde la app del técnico.
#ifndef PULSES_PER_PESO
#define PULSES_PER_PESO 1      // pulsos que la máquina cuenta por $1 (moneda de muestra de $1)
#endif
#ifndef PULSE_ON_MS
#define PULSE_ON_MS 40         // ancho del pulso (SR-1213 en "medium", medido)
#endif
#ifndef PULSE_OFF_MS
#define PULSE_OFF_MS 50        // separación entre pulsos
#endif
#ifndef PULSE_ACTIVE_HIGH
#define PULSE_ACTIVE_HIGH 1    // 1: GPIO alto enciende el LED del 4N25
#endif

// ---- Comportamiento ----
#define MAX_PESOS_SANE 500          // tope de cordura de un solo crédito
#define CREDIT_TTL_S 300            // un crédito más viejo ya no se entrega (igual que CREDIT_TTL_MS del servidor)
#define PAID_SCREEN_MS 10000        // cuánto se muestra "Pago recibido"
#define BOOT_MIN_MS 8000  // duración mínima del encendido
#define BOOT_TIMEOUT_MS 25000  // tope de la pantalla de encendido
#define OFFLINE_GRACE_MS 10000      // sin conexión este tiempo -> "solo monedas"
#define MQTT_RETRY_MS 5000
#define DIAG_EVERY_MS 60000         // diagnóstico periódico (señal, caídas) a chidopago/<id>/diag
#define WIFI_RESET_MS 180000        // sin conexión tanto tiempo: se reinicia solo el Wi-Fi
#define OFFLINE_RESTART_MS 900000   // sin conexión 15 min (y sin nada que entregar): se reinicia el módulo

// ---- Tópicos ----
// El id del módulo ya no está en el código: lo recibe del servidor al vincularse (ver identity.cpp).
struct Topics {
  char base[40], estado[56], config[56], pagada[64], resultado[64], diag[56];
};
extern Topics g_t;
#define T_BASE g_t.base
#define T_ESTADO g_t.estado
#define T_CONFIG g_t.config
#define T_PAGADA g_t.pagada
#define T_RESULTADO g_t.resultado
#define T_DIAG g_t.diag

// Identidad del módulo. De fábrica el firmware es igual para todos: solo tiene `uid` (su MAC). `id` y `secret`
// (usuario y secreto de MQTT) llegan del servidor al vincularlo y se guardan en NVS.
struct Identity {
  char id[24] = "";
  char secret[64] = "";
  char uid[13] = "";  // MAC en 12 hex minúsculas
  bool provisioned = false;
  bool unlinked = false;  // lo desvincularon: "solo monedas" hasta que un técnico use el botón interno
};
extern Identity ident;
void identityLoad();                                         // NVS; si no hay y el build trae credenciales fijas (cp-0001), usa esas
void identitySave(const char* id, const char* secret);
void identityClear();                                        // desvincular: borra credenciales, pase y config, y lo marca
const char* identityLine();                                  // "cp-0001 · Firmware 1.0.0" o "Sin vincular · 1A2B3C"

constexpr size_t LOGO_BYTES = 48 * 6;

struct ModuleConfig {
  uint32_t version = 0;
  char name[48] = "";
  char qr[1024] = "";
  uint16_t minPesos = 1;
  uint16_t maxPesos = 100;
  // Monedero que manda el servidor (técnico por internet). Sin estos campos el módulo conserva los suyos.
  bool hasCoin = false;
  CoinSettings coin{PULSE_ON_MS, PULSE_OFF_MS, false};
  // Pantalla: logo propio (bitmap de 1 bit, 48x48, filas de 6 bytes, MSB primero), color de acento y subtítulo.
  bool hasLogo = false;
  uint8_t logo[LOGO_BYTES] = {0};
  uint32_t accent = 0x0277BD;
  char tagline[48] = "";
  // Modo oscuro automático del Inicio (horas locales 0-23).
  bool darkAuto = false;
  uint8_t darkFrom = 20, darkTo = 6;
};
