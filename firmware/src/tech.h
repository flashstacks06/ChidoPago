#pragma once
#include <stdint.h>

#include "coin_settings.h"

class Net;

// Modo técnico por BLE (CLAUDE.md): el técnico mantiene el botón interno ~5 s, el módulo
// anuncia el servicio y, durante unos minutos, acepta el Wi-Fi y comandos desde la app.
// Fuera de ese modo no anuncia y descarta cualquier escritura.
class Tech {
 public:
  // `onCoin` se llama desde loop() cuando la app manda ajustes válidos del monedero; main los aplica y guarda.
  using CoinCb = void (*)(const CoinSettings&);
  void begin(Net* net, CoinCb onCoin);
  // Los ajustes vigentes: es lo que la app lee por BLE. Llamar antes de begin() o después de aplicar un cambio.
  void setCoin(const CoinSettings& c);
  void loop(uint32_t now);
  void enter(uint32_t now);  // sin vincular entra solo (main lo llama): es la única forma de configurarlo
  bool active() const { return active_; }
  const char* code() const { return code_; }
  uint32_t secondsLeft(uint32_t now) const { return active_ && (int32_t)(until_ - now) > 0 ? (until_ - now) / 1000 : 0; }

 private:
  void leave();
  void notifyState();
  void scanNetworks();

  Net* net_ = nullptr;
  CoinCb onCoin_ = nullptr;
  CoinSettings coin_{50, 50, false};
  bool active_ = false;
  uint32_t until_ = 0, pressedAt_ = 0, lastNotify_ = 0;
  char code_[9] = "";
  friend struct TechAccess;
};
