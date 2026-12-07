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

class Ledger {
 public:
  enum Result { Accepted, Duplicate, Invalid };

  Ledger(PulseEngine& engine, uint32_t pulsesPerPeso, uint32_t maxPesos)
      : e_(engine), perPeso_(pulsesPerPeso), maxPesos_(maxPesos) {
    memset(&seen_, 0, sizeof(seen_));
  }

  Result onCredit(const Credit& c) {
    if (c.txid[0] == 0 || memchr(c.txid, 0, SeenIds::LEN) == nullptr) return Invalid;
    if (c.pesos == 0 || c.pesos > maxPesos_) return Invalid;
    if (seen_.has(c.txid)) return Duplicate;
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

 private:
  static constexpr int Q = 8;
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
