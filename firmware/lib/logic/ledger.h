// Créditos recibidos por MQTT: deduplica por transactionId y los convierte en pulsos.
// Sin Arduino, para probarlo en el host.
#pragma once
#include <stdint.h>
#include <string.h>
#include "pulse_engine.h"

// Últimos transactionId vistos. El broker puede reentregar (QoS 1), y un reintento del
// backend repite el mensaje: sin esto el cliente recibiría crédito doble.
struct SeenIds {
  static constexpr int N = 16;
  static constexpr int LEN = 40;
  char ids[N][LEN];
  uint8_t next;

  bool has(const char* id) const {
    for (int i = 0; i < N; i++)
      if (ids[i][0] && strncmp(ids[i], id, LEN) == 0) return true;
    return false;
  }
  void add(const char* id) {
    strncpy(ids[next], id, LEN - 1);
    ids[next][LEN - 1] = 0;
    next = (next + 1) % N;
  }
};

struct Credit {
  uint32_t folio;
  uint32_t pesos;
  char txid[SeenIds::LEN];
};

// Un crédito viejo ya no se entrega: quien pagó ya no está frente a la máquina. `at` es la hora del pago
// (segundos Unix; 0 = el servidor no la mandó) y `now` la del módulo (con NTP).
inline bool creditExpired(uint32_t at, uint32_t now, uint32_t ttl) { return at != 0 && now > at && now - at > ttl; }

// Resultado por avisar al servidor. Se guarda en flash hasta que sale.
struct Report {
  uint32_t folio;
  uint32_t pulses;
  char txid[SeenIds::LEN];
  bool ok;
};

struct Outbox {
  static constexpr int N = 8;
  Report items[N];
  uint8_t count;

  void push(const Report& r) {
    if (count == N) pop();  // se pierde el más viejo; el servidor lo marca "sin confirmar"
    items[count++] = r;
  }
  void pop() {
    if (count == 0) return;
    memmove(items, items + 1, sizeof(Report) * (--count));
  }
};

class Ledger {
 public:
  enum Result { Accepted, Duplicate, Invalid, Expired };
  static constexpr int Q = 8;

  // Créditos a medio entregar, para guardarlos en flash. `after` son los pulsos encolados detrás de cada uno:
  // no cambia mientras se entrega, así que la flash solo se escribe cuando entra o sale un crédito.
  struct Tracked {
    uint8_t count;
    Credit credit[Q];
    uint32_t after[Q];
  };

  Ledger(PulseEngine& engine, uint32_t pulsesPerPeso, uint32_t maxPesos)
      : e_(engine), perPeso_(pulsesPerPeso), maxPesos_(maxPesos) {
    memset(&seen_, 0, sizeof(seen_));
  }

  Result onCredit(const Credit& c, bool expired = false) {
    if (c.txid[0] == 0 || memchr(c.txid, 0, SeenIds::LEN) == nullptr) return Invalid;
    if (c.pesos == 0 || c.pesos > maxPesos_) return Invalid;
    if (seen_.has(c.txid)) return Duplicate;  // antes que la edad: lo ya aceptado no se reporta como rechazado
    if (expired) return Expired;
    seen_.add(c.txid);
    e_.add(c.pesos * perPeso_);
    if (count_ < Q) {  // si la cola de seguimiento está llena, el crédito se entrega igual, sin aviso de resultado
      q_[(head_ + count_) % Q] = {c, e_.queuedTotal()};
      count_++;
    }
    return Accepted;
  }

  // Devuelve (de uno en uno, en orden) los créditos cuyos pulsos ya salieron todos.
  bool popFinished(Credit& out) {
    if (count_ == 0) return false;
    const Item& it = q_[head_];
    if ((int32_t)(e_.completedTotal() - it.endCount) < 0) return false;
    out = it.credit;
    head_ = (head_ + 1) % Q;
    count_--;
    return true;
  }

  SeenIds& seen() { return seen_; }

  Tracked snapshot() const {
    Tracked t;
    memset(&t, 0, sizeof(t));
    t.count = count_;
    for (int i = 0; i < count_; i++) {
      const Item& it = q_[(head_ + i) % Q];
      t.credit[i] = it.credit;
      t.after[i] = e_.queuedTotal() - it.endCount;
    }
    return t;
  }

  // Tras un reinicio. Llamar después de volver a encolar en el motor los pulsos pendientes.
  void restore(const Tracked& t) {
    head_ = 0;
    count_ = t.count <= Q ? t.count : 0;
    for (int i = 0; i < count_; i++) {
      uint32_t left = e_.remaining() > t.after[i] ? e_.remaining() - t.after[i] : 0;
      q_[i] = {t.credit[i], e_.completedTotal() + left};
    }
  }

 private:
  struct Item {
    Credit credit;
    uint32_t endCount;
  };
  PulseEngine& e_;
  uint32_t perPeso_, maxPesos_;
  SeenIds seen_;
  Item q_[Q];
  uint8_t head_ = 0, count_ = 0;
};
