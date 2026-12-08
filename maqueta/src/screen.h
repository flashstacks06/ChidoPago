// Pantalla de la maqueta (240x320): lo que mostraría la máquina. Solo redibuja lo que cambia.
#pragma once
#include <stdint.h>
#include "vending.h"

class Screen {
 public:
  void begin(const Product* products, int count);
  void idle(uint32_t credit, uint32_t missing);  // missing > 0: "Faltan $X"
  void dispensing(int idx, int percent, uint32_t credit);

 private:
  const Product* p_ = nullptr;
  int n_ = 0;
  int mode_ = 0, percent_ = -1;
  uint32_t credit_ = 0, missing_ = 0;
};
