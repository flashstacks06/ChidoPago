// Ajustes del monedero que el técnico cambia desde la app (BLE). Sin Arduino, para probarlo en el host.
#pragma once
#include <stdint.h>

struct CoinSettings {
  uint16_t onMs;   // ancho del pulso
  uint16_t offMs;  // separación entre pulsos
  bool nc;         // false = NA (reposo apagado, el pulso cierra); true = NC (reposo cerrado, el pulso abre)
};

// Límites: por debajo de 20 ms la máquina (y el antirrebote de la maqueta) pueden no contarlo;
// por encima de 1 s un crédito grande tardaría demasiado en entregarse.
constexpr uint16_t COIN_MIN_MS = 20;
constexpr uint16_t COIN_MAX_MS = 1000;

inline bool coinValid(uint32_t onMs, uint32_t offMs) {
  return onMs >= COIN_MIN_MS && onMs <= COIN_MAX_MS && offMs >= COIN_MIN_MS && offMs <= COIN_MAX_MS;
}

// Nivel que se debe poner en la salida del optoacoplador: `pulse` es el estado del motor de pulsos
// (true = en pulso). NA: el opto conduce durante el pulso. NC: conduce en reposo y se corta en el pulso.
inline bool optoOn(bool pulse, bool nc) { return pulse != nc; }
