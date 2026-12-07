// Generador de pulsos sin Arduino: se llama con el reloj en ms y devuelve el nivel de la salida.
// Es lo único que toca la temporización hacia la máquina, por eso se prueba en el host.
#pragma once
#include <stdint.h>

class PulseEngine {
 public:
  PulseEngine(uint32_t onMs, uint32_t offMs) : on_(onMs), off_(offMs) {}

  // Cambia los tiempos en caliente. Un pulso en curso termina con los tiempos nuevos; no se pierde ninguno.
  void setTiming(uint32_t onMs, uint32_t offMs) {
    on_ = onMs;
    off_ = offMs;
  }

  void add(uint32_t pulses) {
    pending_ += pulses;
    queued_ += pulses;
  }

  // true = pulso activo (salida encendida). Seguro ante el desbordamiento de millis().
  bool update(uint32_t now) {
    if (!active_) {
      if (pending_ == 0) return false;
      start(now);
      return true;
    }
    uint32_t elapsed = now - start_;
    if (high_) {
      if (elapsed >= on_) {
        high_ = false;
        start_ = now;
      }
    } else if (elapsed >= off_) {
      active_ = false;
      completed_++;
      if (pending_ > 0) start(now);
    }
    return active_ && high_;
  }

  // Pulsos que faltan (incluye el que está en curso).
  uint32_t remaining() const { return pending_ + (active_ ? 1 : 0); }
  uint32_t queuedTotal() const { return queued_; }
  uint32_t completedTotal() const { return completed_; }

 private:
  void start(uint32_t now) {
    active_ = true;
    high_ = true;
    start_ = now;
    pending_--;
  }
  uint32_t on_, off_;
  uint32_t pending_ = 0, queued_ = 0, completed_ = 0;
  uint32_t start_ = 0;
  bool active_ = false, high_ = false;
};
