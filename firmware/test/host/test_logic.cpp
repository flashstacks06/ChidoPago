#include <assert.h>
#include <stdio.h>
#include "../../lib/logic/coin_settings.h"
#include "../../lib/logic/ledger.h"

static Credit mk(const char* tx, uint32_t pesos, uint32_t folio = 1) {
  Credit c{};
  c.folio = folio;
  c.pesos = pesos;
  strncpy(c.txid, tx, sizeof(c.txid) - 1);
  return c;
}

// Corre el motor `ms` milisegundos en pasos de 1 ms; cuenta flancos de subida.
static int run(PulseEngine& e, uint32_t& t, uint32_t ms) {
  int rising = 0;
  bool prev = false;
  for (uint32_t i = 0; i < ms; i++, t++) {
    bool lvl = e.update(t);
    if (lvl && !prev) rising++;
    prev = lvl;
  }
  return rising;
}

static void test_pulse_timing() {
  PulseEngine e(50, 50);
  uint32_t t = 1000;
  e.add(3);
  bool prev = false;
  uint32_t riseAt[3] = {0}, fallAt[3] = {0};
  int r = 0, f = 0;
  for (uint32_t i = 0; i < 400; i++, t++) {
    bool lvl = e.update(t);
    if (lvl && !prev && r < 3) riseAt[r++] = t;
    if (!lvl && prev && f < 3) fallAt[f++] = t;
    prev = lvl;
  }
  assert(r == 3 && f == 3);
  for (int i = 0; i < 3; i++) assert(fallAt[i] - riseAt[i] == 50);  // ancho del pulso
  assert(riseAt[1] - fallAt[0] == 50);                              // separación
  assert(e.remaining() == 0 && e.completedTotal() == 3);
}

static void test_millis_wrap() {
  PulseEngine e(10, 10);
  uint32_t t = 0xFFFFFFF0u;  // cruza el desbordamiento de millis()
  e.add(4);
  int rising = run(e, t, 200);
  assert(rising == 4 && e.completedTotal() == 4);
}

static void test_ledger_dedupe_and_results() {
  PulseEngine e(5, 5);
  Ledger l(e, 1, 500);
  assert(l.onCredit(mk("tx-1", 3, 10)) == Ledger::Accepted);
  assert(l.onCredit(mk("tx-1", 3, 10)) == Ledger::Duplicate);  // reentrega: no duplica crédito
  assert(l.onCredit(mk("tx-2", 2, 11)) == Ledger::Accepted);
  assert(e.queuedTotal() == 5);

  Credit out{};
  assert(!l.popFinished(out));  // aún no sale ningún pulso
  uint32_t t = 0;
  run(e, t, 31);  // 3 pulsos completos = 30 ms
  assert(l.popFinished(out) && out.folio == 10);
  assert(!l.popFinished(out));
  run(e, t, 30);
  assert(l.popFinished(out) && out.folio == 11);
  assert(e.completedTotal() == 5);
}

static void test_invalid() {
  PulseEngine e(5, 5);
  Ledger l(e, 1, 100);
  assert(l.onCredit(mk("", 5)) == Ledger::Invalid);       // sin transactionId
  assert(l.onCredit(mk("a", 0)) == Ledger::Invalid);      // monto cero
  assert(l.onCredit(mk("b", 101)) == Ledger::Invalid);    // fuera de rango razonable
  Credit full{};
  full.pesos = 1;
  memset(full.txid, 'x', sizeof(full.txid));              // sin terminador
  assert(l.onCredit(full) == Ledger::Invalid);
  assert(e.queuedTotal() == 0);
}

static void test_seen_ring_evicts_oldest() {
  PulseEngine e(1, 1);
  Ledger l(e, 1, 100);
  char id[8];
  for (int i = 0; i < SeenIds::N + 1; i++) {
    snprintf(id, sizeof id, "t%d", i);
    assert(l.onCredit(mk(id, 1)) == Ledger::Accepted);
  }
  assert(l.onCredit(mk("t16", 1)) == Ledger::Duplicate);  // el más reciente sigue recordado
  assert(l.onCredit(mk("t0", 1)) == Ledger::Accepted);    // el más viejo ya se olvidó
}

static void test_pulses_per_peso_and_queue_overflow() {
  PulseEngine e(1, 1);
  Ledger l(e, 2, 100);  // 2 pulsos por peso
  char id[8];
  for (int i = 0; i < 12; i++) {  // más créditos que la cola de seguimiento (8)
    snprintf(id, sizeof id, "q%d", i);
    assert(l.onCredit(mk(id, 1, i)) == Ledger::Accepted);
  }
  assert(e.queuedTotal() == 24);  // todo se entrega aunque no se rastree
  uint32_t t = 0;
  run(e, t, 100);
  int n = 0;
  Credit out{};
  while (l.popFinished(out)) n++;
  assert(n == 8 && e.completedTotal() == 24);
}

static void test_coin_settings() {
  assert(coinValid(50, 50));
  assert(coinValid(COIN_MIN_MS, COIN_MAX_MS));
  assert(!coinValid(19, 50));       // demasiado corto
  assert(!coinValid(50, 1001));     // demasiado largo
  assert(!coinValid(0, 0));
  // NA: el opto conduce solo durante el pulso. NC: conduce en reposo y se corta durante el pulso.
  assert(optoOn(true, false) && !optoOn(false, false));
  assert(!optoOn(true, true) && optoOn(false, true));
}

static void test_set_timing_live() {
  PulseEngine e(10, 10);
  uint32_t t = 0;
  e.add(6);
  run(e, t, 25);                 // un par de pulsos con 10/10
  e.setTiming(30, 20);           // el técnico cambia el ancho a mitad de entrega
  int before = e.completedTotal();
  run(e, t, 500);
  assert(e.remaining() == 0 && e.completedTotal() == 6);  // no se pierde ni se duplica ninguno
  assert(before < 6);
  // Con 30/20 un pulso nuevo dura 30 ms y la separación es de 20 ms.
  PulseEngine f(10, 10);
  f.setTiming(30, 20);
  f.add(2);
  uint32_t u = 0, riseAt[2] = {0, 0}, fallAt[2] = {0, 0};
  bool last = false;
  int r = 0, d = 0;
  for (; u < 200; u++) {
    bool lv = f.update(u);
    if (lv && !last && r < 2) riseAt[r++] = u;
    if (!lv && last && d < 2) fallAt[d++] = u;
    last = lv;
  }
  assert(fallAt[0] - riseAt[0] == 30);
  assert(riseAt[1] - fallAt[0] == 20);
}

static void test_expired_credit() {
  PulseEngine e(5, 5);
  Ledger l(e, 1, 500);
  assert(!creditExpired(0, 1000000, 300));  // sin hora: no caduca
  assert(!creditExpired(1000, 1300, 300));
  assert(creditExpired(1000, 1301, 300));
  assert(!creditExpired(1000, 990, 300));  // reloj del módulo un poco atrás
  assert(l.onCredit(mk("viejo", 5), true) == Ledger::Expired);
  assert(e.queuedTotal() == 0);
  assert(l.onCredit(mk("nuevo", 2)) == Ledger::Accepted);
  assert(l.onCredit(mk("nuevo", 2), true) == Ledger::Duplicate);  // reentrega tardía de algo ya aceptado
}

// Se corta la luz a media entrega: al volver, cada crédito se avisa cuando salen SUS pulsos.
static void test_tracked_survives_reboot() {
  PulseEngine e(5, 5);
  Ledger l(e, 1, 500);
  l.onCredit(mk("a", 3, 1));
  l.onCredit(mk("b", 4, 2));
  uint32_t t = 0;
  run(e, t, 15);  // sale 1 pulso y empieza el 2o
  uint32_t pend = e.remaining();
  assert(pend == 6);
  Ledger::Tracked saved = l.snapshot();

  PulseEngine e2(5, 5);
  Ledger l2(e2, 1, 500);
  e2.add(pend);
  l2.restore(saved);
  Credit out;
  assert(!l2.popFinished(out));
  uint32_t t2 = 0;
  while (e2.completedTotal() < 2) e2.update(t2++);
  assert(l2.popFinished(out) && out.folio == 1);
  assert(!l2.popFinished(out));
  run(e2, t2, 200);
  assert(l2.popFinished(out) && out.folio == 2);
  assert(!l2.popFinished(out));
}

static void test_outbox() {
  Outbox o{};
  for (uint32_t i = 0; i < Outbox::N + 2; i++) o.push(Report{i, 0, "x", true});
  assert(o.count == Outbox::N && o.items[0].folio == 2);
  o.pop();
  assert(o.count == Outbox::N - 1 && o.items[0].folio == 3);
}

int main() {
  test_expired_credit();
  test_tracked_survives_reboot();
  test_outbox();
  test_pulse_timing();
  test_millis_wrap();
  test_ledger_dedupe_and_results();
  test_invalid();
  test_seen_ring_evicts_oldest();
  test_pulses_per_peso_and_queue_overflow();
  test_coin_settings();
  test_set_timing_live();
  puts("OK: todas las pruebas de lógica pasaron");
  return 0;
}
