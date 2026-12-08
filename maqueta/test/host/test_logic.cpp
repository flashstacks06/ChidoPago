#include <assert.h>
#include <stdio.h>
#include "../../lib/logic/pulse_counter.h"
#include "../../lib/logic/vending.h"

// Simula una línea que da `n` pulsos de `onMs` separados por `offMs`, muestreada cada 1 ms.
static uint32_t feed(PulseCounter& c, uint32_t& t, int n, int onMs, int offMs) {
  for (int i = 0; i < n; i++) {
    for (int k = 0; k < onMs; k++) c.sample(true, t++);
    for (int k = 0; k < offMs; k++) c.sample(false, t++);
  }
  return c.take();
}

static void test_counts_clean_pulses() {
  PulseCounter c(5);
  uint32_t t = 100;
  assert(feed(c, t, 15, 50, 50) == 15);  // $15 en pulsos de 50 ms
  assert(c.take() == 0);
}

static void test_ignores_bounce_and_glitches() {
  PulseCounter c(5);
  uint32_t t = 0;
  // un glitch de 2 ms no es pulso
  for (int k = 0; k < 2; k++) c.sample(true, t++);
  for (int k = 0; k < 20; k++) c.sample(false, t++);
  assert(c.take() == 0);
  // rebotes al inicio de un pulso real: sube/baja rápido, luego estable
  for (int k = 0; k < 3; k++) { c.sample(true, t++); c.sample(false, t++); }
  for (int k = 0; k < 50; k++) c.sample(true, t++);
  for (int k = 0; k < 50; k++) c.sample(false, t++);
  assert(c.take() == 1);
}

static void test_counter_millis_wrap() {
  PulseCounter c(5);
  uint32_t t = 0xFFFFFFE0u;
  assert(feed(c, t, 5, 20, 20) == 5);
}

static const Product P[] = {{"Garrafon", 15, 4000}, {"Medio", 8, 2000}};

static void test_vending_buy() {
  Vending v(P, 2, 1);
  assert(v.press(0, 0) == Vending::NoCredit);
  assert(v.addPulses(20) == 20);
  assert(v.press(0, 1000) == Vending::Started);
  assert(v.credit() == 5);                       // 20 - 15
  assert(v.pumpOn(1000) && v.pumpOn(4999));      // corre 4000 ms
  assert(!v.pumpOn(5000));
  assert(v.press(1, 6000) == Vending::NoCredit); // quedan $5, Medio cuesta $8
  v.addPulses(3);
  assert(v.press(1, 6000) == Vending::Started && v.credit() == 0);
}

static void test_vending_busy_and_invalid() {
  Vending v(P, 2, 1);
  v.addPulses(40);
  assert(v.press(0, 0) == Vending::Started);
  assert(v.press(1, 10) == Vending::Busy);       // no se puede comprar con la bomba andando
  assert(v.credit() == 25);
  assert(v.press(7, 10) == Vending::Invalid);
  assert(v.press(-1, 10) == Vending::Invalid);
}

static void test_pulses_per_peso_remainder() {
  Vending v(P, 2, 2);                            // 2 pulsos por peso
  assert(v.addPulses(3) == 1);                   // 1 peso, sobra 1 pulso
  assert(v.addPulses(1) == 1);                   // el pulso sobrante se completa
  assert(v.credit() == 2);
}

static void test_vending_millis_wrap() {
  Vending v(P, 2, 1);
  v.addPulses(15);
  uint32_t t = 0xFFFFFF00u;
  assert(v.press(0, t) == Vending::Started);
  assert(v.pumpOn(t + 3999));                    // cruza el desbordamiento
  assert(!v.pumpOn(t + 4000));
}

static void test_vending_progress() {
  Vending v(P, 2, 1);
  v.addPulses(8);
  assert(v.press(1, 1000) == Vending::Started);
  assert(v.current() == 1);
  assert(v.percent(1000) == 0 && v.percent(2000) == 50 && v.percent(9000) == 100);
}

int main() {
  test_vending_progress();
  test_counts_clean_pulses();
  test_ignores_bounce_and_glitches();
  test_counter_millis_wrap();
  test_vending_buy();
  test_vending_busy_and_invalid();
  test_pulses_per_peso_remainder();
  test_vending_millis_wrap();
  puts("OK: pruebas de la maqueta pasaron");
  return 0;
}
