// Maqueta de máquina de garrafones.
//
//  Módulo ChidoPago (salida del PC817) ──► PIN_PULSE_IN   (entrada con pull-up: el pulso la lleva a GND)
//  Botón "moneda" ──► PIN_BTN_COIN          (simula el monedero: suma $1, prueba que las monedas siguen sirviendo)
//  Botones de producto ──► PIN_BTN_PROD1/2  (a GND)
//  PIN_PUMP ──► LED (con resistencia) o relé de la bomba
//
// Es un demo: no sustituye una máquina real ni mide agua.
#include <Arduino.h>
#include "pulse_counter.h"
#include "vending.h"

#ifndef PULSES_PER_PESO
#define PULSES_PER_PESO 1       // debe coincidir con el módulo (firmware/src/config.h)
#endif
#ifndef PULSE_ACTIVE_LOW
#define PULSE_ACTIVE_LOW 1      // el opto cierra la línea a GND al pulsar
#endif
#define DEBOUNCE_MS 5           // los pulsos del módulo duran ~50 ms
#define BTN_DEBOUNCE_MS 30

static const Product PRODUCTS[] = {
    {"Garrafon 20 L", 15, 4000},
    {"Medio 10 L", 8, 2000},
};
static const int N_PRODUCTS = sizeof(PRODUCTS) / sizeof(PRODUCTS[0]);

static PulseCounter line(DEBOUNCE_MS);       // pulsos del módulo
static Vending machine(PRODUCTS, N_PRODUCTS, PULSES_PER_PESO);

// Botón con antirrebote: true una sola vez por pulsación.
struct Button {
  uint8_t pin;
  bool stable = false, cand = false;
  uint32_t since = 0;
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
  Serial.printf("[%lu] CREDITO +$%lu (%s) -> saldo $%lu\n", (unsigned long)millis(), (unsigned long)pesos, source,
                (unsigned long)machine.credit());
}

static void buy(int idx) {
  switch (machine.press(idx, millis())) {
    case Vending::Started:
      Serial.printf("[%lu] COMPRA %s $%u -> bomba %lu ms, saldo $%lu\n", (unsigned long)millis(), PRODUCTS[idx].name,
                    PRODUCTS[idx].price, (unsigned long)PRODUCTS[idx].runMs, (unsigned long)machine.credit());
      break;
    case Vending::NoCredit:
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
  pinMode(PIN_PUMP, OUTPUT);
  digitalWrite(PIN_PUMP, LOW);
  Serial.println("Maqueta lista. Esperando pulsos del módulo.");
}

void loop() {
  uint32_t now = millis();

  // Línea de pulsos (módulo o monedero real)
  bool level = digitalRead(PIN_PULSE_IN) == (PULSE_ACTIVE_LOW ? LOW : HIGH);
  line.sample(level, now);
  uint32_t pulses = line.take();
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

  digitalWrite(PIN_PUMP, machine.pumpOn(now) ? HIGH : LOW);
  delay(1);  // muestreo a 1 kHz: sobra para pulsos de ~50 ms
}
