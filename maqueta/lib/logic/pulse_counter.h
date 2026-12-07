// Cuenta pulsos de una línea (la que da el módulo ChidoPago o un monedero) con antirrebote.
// Sin Arduino: se llama con el nivel crudo y el reloj en ms.
#pragma once
#include <stdint.h>

class PulseCounter {
 public:
  explicit PulseCounter(uint32_t debounceMs) : debounce_(debounceMs) {}

  // `active` = la línea está en su nivel de pulso. Un pulso se cuenta al aceptar el flanco de subida.
  void sample(bool active, uint32_t now) {
    if (active == stable_) {
      cand_ = stable_;
      return;
    }
    if (cand_ != active) {
      cand_ = active;
      since_ = now;
    } else if (now - since_ >= debounce_) {
      stable_ = active;
      if (stable_) pulses_++;
    }
  }

  // Pulsos nuevos desde la última llamada.
  uint32_t take() {
    uint32_t p = pulses_;
    pulses_ = 0;
    return p;
  }

 private:
  uint32_t debounce_;
  bool stable_ = false, cand_ = false;
  uint32_t since_ = 0, pulses_ = 0;
};
