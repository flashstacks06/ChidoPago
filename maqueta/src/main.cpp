// Maqueta de máquina de garrafones.
//
//  Bornera del módulo: 1 = +12 V, 2 = GND (unido al GND de este ESP32), 3 = PIN_PULSE_IN
//  Monedero SR-1213 ($1, selector N.O., SW2 en MEDIUM = pulso de ~40 ms): su cable blanco está a 12 V
//  en reposo, así que entra por un diodo Schottky (1N5819/BAT85, la raya hacia el blanco):
//    BLANCO ──|◄── PIN_PULSE_IN ── 10 kΩ ── 3V3      y el NEGRO del monedero al GND de este ESP32
//  Botones de producto ──► PIN_BTN_PROD1/2  (a GND)
//  Botón "moneda" ──► PIN_BTN_COIN          (respaldo si el monedero no está: suma $1)
//  PIN_PUMP ──► relé de la bomba (la bomba con su propia fuente)
//  Pantalla: crédito, productos y avance del despacho (screen.cpp)
//
// Es un demo: no sustituye una máquina real ni mide agua.
#include <Arduino.h>
#include "pulse_counter.h"
#include "screen.h"
#include "vending.h"

#ifndef PULSES_PER_PESO
#define PULSES_PER_PESO 1       // debe coincidir con el módulo (firmware/src/config.h)
#endif
#ifndef PULSE_ACTIVE_LOW
#define PULSE_ACTIVE_LOW 1      // el opto cierra la línea a GND al pulsar
#endif
#ifndef PUMP_ACTIVE_LOW
#define PUMP_ACTIVE_LOW 1
#endif
#define NOTICE_MS 2000          // cuánto se muestra "Faltan $X"
#define DEBOUNCE_MS 5           // los pulsos del módulo duran ~40 ms
#define BTN_DEBOUNCE_MS 30

static const Product PRODUCTS[] = {
    {"Garrafón 20 L", 15, 4000},
    {"Medio 10 L", 8, 2000},
};
static const int N_PRODUCTS = sizeof(PRODUCTS) / sizeof(PRODUCTS[0]);

static PulseCounter line(DEBOUNCE_MS);       // pulsos del módulo
static Vending machine(PRODUCTS, N_PRODUCTS, PULSES_PER_PESO);
static Screen screen;
static uint32_t missing = 0, noticeAt = 0;
#define DONE_MS 2500            // cuánto se muestra "¡Listo!" al terminar
static uint32_t doneAt = 0;
static int lastIdx = 0;
static bool wasPumping = false;

// La línea se muestrea en su propia tarea: dibujar la pantalla tarda más que un pulso.
static portMUX_TYPE mux = portMUX_INITIALIZER_UNLOCKED;
static void pulseTask(void*) {
  for (;;) {
    bool level = digitalRead(PIN_PULSE_IN) == (PULSE_ACTIVE_LOW ? LOW : HIGH);
    portENTER_CRITICAL(&mux);
    line.sample(level, millis());
    portEXIT_CRITICAL(&mux);
    vTaskDelay(1);  // 1 ms
  }
}

static void setPump(bool on) {
  digitalWrite(PIN_PUMP, (on != (PUMP_ACTIVE_LOW != 0)) ? HIGH : LOW);
}

// Botón con antirrebote: true una sola vez por pulsación.
struct Button {
  uint8_t pin;
  bool stable = false, cand = false;
  uint32_t since = 0;
  explicit Button(uint8_t p) : pin(p) {}
  bool pressed(uint32_t now) {
    bool raw = digitalRead(pin) == LOW;
    if (raw == stable) { cand = stable; return false; }
    if (cand != raw) { cand = raw; since = now; return false; }
    if (now - since < BTN_DEBOUNCE_MS) return false;
    stable = raw;
    return stable;
  }
};
static Button btnCoin{PIN_BTN_COIN}, btn1{PIN_BTN_PROD1}, btn2{PIN_BTN_PROD2};

static void logCredit(const char* source, uint32_t pesos) {
  screen.credited(pesos, source[0] == 'm' && source[1] == 'o' && source[2] == 'd');  // "modulo" = CoDi; "moneda" = el botón
  Serial.printf("[%lu] CREDITO +$%lu (%s) -> saldo $%lu\n", (unsigned long)millis(), (unsigned long)pesos, source,
                (unsigned long)machine.credit());
}

static void buy(int idx) {
  switch (machine.press(idx, millis())) {
    case Vending::Started:
      noticeAt = 0;
      Serial.printf("[%lu] COMPRA %s $%u -> bomba %lu ms, saldo $%lu\n", (unsigned long)millis(), PRODUCTS[idx].name,
                    PRODUCTS[idx].price, (unsigned long)PRODUCTS[idx].runMs, (unsigned long)machine.credit());
      break;
    case Vending::NoCredit:
      missing = PRODUCTS[idx].price - machine.credit();
      noticeAt = millis() ? millis() : 1;
      Serial.printf("[%lu] SIN CREDITO para %s ($%u), saldo $%lu\n", (unsigned long)millis(), PRODUCTS[idx].name,
                    PRODUCTS[idx].price, (unsigned long)machine.credit());
      break;
    case Vending::Busy:
      Serial.println("bomba en uso, espera");
      break;
    case Vending::Invalid:
      break;
  }
}

void setup() {
  Serial.begin(115200);
  pinMode(PIN_PULSE_IN, INPUT_PULLUP);
  pinMode(PIN_BTN_COIN, INPUT_PULLUP);
  pinMode(PIN_BTN_PROD1, INPUT_PULLUP);
  pinMode(PIN_BTN_PROD2, INPUT_PULLUP);
  setPump(false);  // antes de pinMode, para que el relé no chasquee al encender
  pinMode(PIN_PUMP, OUTPUT);
  setPump(false);
  screen.begin(PRODUCTS, N_PRODUCTS);
  // Sin fijar núcleo: el ESP32-C3 tiene uno solo y el S3 lo reparte solo.
  xTaskCreate(pulseTask, "pulses", 2048, nullptr, 5, nullptr);
  Serial.println("Maqueta lista. Esperando pulsos del módulo.");
}

void loop() {
  uint32_t now = millis();

  // Línea de pulsos (módulo o monedero real)
  portENTER_CRITICAL(&mux);
  uint32_t pulses = line.take();
  portEXIT_CRITICAL(&mux);
  if (pulses) {
    uint32_t pesos = machine.addPulses(pulses);
    if (pesos) logCredit("modulo", pesos);
  }

  if (btnCoin.pressed(now)) {  // moneda simulada: el monedero físico sigue funcionando
    uint32_t pesos = machine.addPulses(PULSES_PER_PESO);
    if (pesos) logCredit("moneda", pesos);
  }
  if (btn1.pressed(now)) buy(0);
  if (btn2.pressed(now)) buy(1);

  // Lo mismo por serial, para probar sin botones ni módulo: m moneda $1, c crédito de $15 del módulo, 1 y 2 productos.
  while (Serial.available()) {
    int ch = Serial.read();
    if (ch == 'm') {
      uint32_t pesos = machine.addPulses(PULSES_PER_PESO);
      if (pesos) logCredit("moneda", pesos);
    } else if (ch == 'c') {
      uint32_t pesos = machine.addPulses(15 * PULSES_PER_PESO);
      if (pesos) logCredit("modulo", pesos);
    } else if (ch == '1') buy(0);
    else if (ch == '2') buy(1);
  }

  now = millis();
  bool pumping = machine.pumpOn(now);
  setPump(pumping);
  if (noticeAt && now - noticeAt > NOTICE_MS) noticeAt = 0;
  if (pumping) {
    lastIdx = machine.current();
    screen.dispensing(lastIdx, machine.percent(now), machine.credit());
  } else {
    if (wasPumping) doneAt = now ? now : 1;  // acaba de terminar: "¡Listo!" un momento
    if (doneAt && now - doneAt < DONE_MS) screen.done(lastIdx, machine.credit());
    else {
      doneAt = 0;
      screen.idle(machine.credit(), noticeAt ? missing : 0);
    }
  }
  wasPumping = pumping;
  screen.service();
  delay(5);
}
