// Máquina de mentiras para la maqueta: acumula crédito con los pulsos y,
// al elegir producto, descuenta y enciende la bomba (LED/relé) un tiempo.
#pragma once
#include <stdint.h>

struct Product {
  const char* name;
  uint16_t price;    // pesos
  uint32_t runMs;    // cuánto tiempo corre la bomba
};

class Vending {
 public:
  Vending(const Product* products, int count, uint32_t pulsesPerPeso)
      : p_(products), n_(count), perPeso_(pulsesPerPeso ? pulsesPerPeso : 1) {}

  // Suma pulsos; la fracción de peso que sobra se conserva para el siguiente lote.
  // Devuelve los pesos que se agregaron.
  uint32_t addPulses(uint32_t pulses) {
    rem_ += pulses;
    uint32_t pesos = rem_ / perPeso_;
    rem_ %= perPeso_;
    credit_ += pesos;
    return pesos;
  }

  enum Press { Started, NoCredit, Busy, Invalid };

  Press press(int idx, uint32_t now) {
    if (idx < 0 || idx >= n_) return Invalid;
    if (running_) return Busy;  // una compra a la vez
    if (credit_ < p_[idx].price) return NoCredit;
    credit_ -= p_[idx].price;
    running_ = true;
    start_ = now;
    runMs_ = p_[idx].runMs;
    return Started;
  }

  // true mientras la bomba debe estar encendida. Seguro ante el desbordamiento de millis().
  bool pumpOn(uint32_t now) {
    if (running_ && now - start_ >= runMs_) running_ = false;
    return running_;
  }

  uint32_t credit() const { return credit_; }

 private:
  const Product* p_;
  int n_;
  uint32_t perPeso_;
  uint32_t rem_ = 0, credit_ = 0;
  bool running_ = false;
  uint32_t start_ = 0, runMs_ = 0;
};
