// Contador de monedas para ESP32-C3 (Super Mini).
// Cuenta los pulsos del monedero SR-1213 ($1 por pulso) y mide el ancho de cada uno.
//
// Conexión (el cable blanco está a 12 V en reposo: NO va directo al ESP32):
//   Fuente 12 V (+) ── ROJO
//   Fuente 12 V (−) ── NEGRO ── GND del ESP32-C3   (tierra común)
//   BLANCO ──|◄── GPIO4      diodo Schottky (1N5819 / BAT85): la raya (cátodo) hacia el BLANCO
//   GPIO4 ── 10 kΩ ── 3V3    (pull-up; también se activa la interna)
//   Opcional: GPIO4 ── 100 nF ── GND, para quitar los picos de ruido de microsegundos.
// En reposo el diodo no conduce y el GPIO lee 3.3 V; durante el pulso el blanco baja a 0 V
// y el GPIO queda en ~0.3 V (bajo).
//
// La línea se lee por muestreo con antirrebote: un cambio cuenta solo si dura ANTIRREBOTE_US.
// (La versión con interrupciones perdía monedas cuando un pico de ruido caía justo en el flanco.)
// Los picos más cortos se reportan como "ruido" con su ancho.
//
// Monitor serie a 115200. Comandos: r = reiniciar contador.

#include <Arduino.h>

#ifndef PIN_MONEDA
#define PIN_MONEDA 4
#endif
#ifndef PIN_LED
#define PIN_LED 8  // LED azul del Super Mini (se enciende con nivel bajo)
#endif

static const uint32_t ANTIRREBOTE_US = 2000;  // un nivel debe sostenerse 2 ms para aceptarse
static const uint32_t MIN_US = 10000;         // pulso bajo < 10 ms: no es moneda
static const uint32_t MAX_US = 200000;        // pulso bajo > 200 ms: no es moneda
static const int PESOS_POR_PULSO = 1;

static bool estable = true;        // nivel aceptado (true = alto, reposo)
static bool candidato = true;      // último nivel leído
static uint32_t desdeUs = 0;       // cuándo empezó el nivel candidato
static uint32_t caidaUs = 0;       // cuándo empezó el pulso bajo aceptado

static uint32_t pulsos = 0, descartados = 0, ruidos = 0;
static uint32_t minUs = UINT32_MAX, maxUs = 0, medidos = 0;
static uint64_t sumaUs = 0;
static uint32_t ledHastaMs = 0;

static void reiniciar() {
  pulsos = descartados = ruidos = 0;
  minUs = UINT32_MAX;
  maxUs = 0;
  sumaUs = 0;
  medidos = 0;
  Serial.println("\n--- contador en 0 ---");
}

static void alPulso(uint32_t w) {
  if (w < MIN_US || w > MAX_US) {
    descartados++;
    Serial.printf("  descartado: pulso de %.1f ms (fuera de 10-200 ms)\n", w / 1000.0);
    return;
  }
  pulsos++;
  if (w < minUs) minUs = w;
  if (w > maxUs) maxUs = w;
  sumaUs += w;
  medidos++;
  Serial.printf("Moneda #%lu  ancho %.1f ms  | total $%lu  | min %.1f  prom %.1f  max %.1f ms",
                (unsigned long)pulsos, w / 1000.0, (unsigned long)(pulsos * PESOS_POR_PULSO),
                minUs / 1000.0, (double)sumaUs / medidos / 1000.0, maxUs / 1000.0);
  if (ruidos) Serial.printf("  | picos de ruido %lu", (unsigned long)ruidos);
  if (descartados) Serial.printf("  | descartados %lu", (unsigned long)descartados);
  Serial.println();
  digitalWrite(PIN_LED, LOW);
  ledHastaMs = millis() + 80;
}

void setup() {
  Serial.begin(115200);
  pinMode(PIN_LED, OUTPUT);
  digitalWrite(PIN_LED, HIGH);
  pinMode(PIN_MONEDA, INPUT_PULLUP);
  delay(1500);  // da tiempo a abrir el monitor serie
  estable = candidato = digitalRead(PIN_MONEDA);
  desdeUs = micros();
  Serial.printf("\nContador de monedas listo (GPIO%d). 'r' = reiniciar.\n", PIN_MONEDA);
  Serial.printf("Línea en reposo: %s\n", estable ? "ALTO (bien)" : "BAJO (revisa conexión)");
}

void loop() {
  if (Serial.available()) {
    char c = Serial.read();
    if (c == 'r' || c == 'R') reiniciar();
  }
  if (ledHastaMs && (int32_t)(millis() - ledHastaMs) >= 0) {
    digitalWrite(PIN_LED, HIGH);
    ledHastaMs = 0;
  }

  uint32_t t = micros();
  bool nivel = digitalRead(PIN_MONEDA);

  if (nivel != candidato) {
    // El nivel anterior no llegó a aceptarse: fue un pico de ruido.
    if (candidato != estable) {
      ruidos++;
      uint32_t w = t - desdeUs;
      Serial.printf("  ruido: pico de %lu us (ignorado)\n", (unsigned long)w);
    }
    candidato = nivel;
    desdeUs = t;
    return;
  }

  if (candidato != estable && t - desdeUs >= ANTIRREBOTE_US) {
    estable = candidato;
    if (!estable) {
      caidaUs = desdeUs;            // el pulso empezó cuando cambió, no al aceptarlo
    } else if (caidaUs) {
      alPulso(desdeUs - caidaUs);
      caidaUs = 0;
    }
  }
}
