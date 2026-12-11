// Pantalla de la maqueta (240x320) con LVGL: lo que mostraría la máquina.
// Crédito y productos, aviso al entrar crédito, avance del despacho y "¡Listo!".
#pragma once
#include <stdint.h>
#include "vending.h"

class Screen {
 public:
  void begin(const Product* products, int count);
  void idle(uint32_t credit, uint32_t missing);        // missing > 0: "Faltan $X"
  void dispensing(int idx, int percent, uint32_t credit);
  void done(int idx, uint32_t credit);                 // "¡Listo!" al terminar de despachar
  void credited(uint32_t pesos, bool fromModule);      // aviso "+$15 · CoDi" (solo se ve en la pantalla de crédito)
  void service();                                      // llamar en cada vuelta de loop(): anima y dibuja

 private:
  const Product* p_ = nullptr;
  int n_ = 0;
  int mode_ = 0;  // 0 nada, 1 crédito, 2 despachando, 3 listo
  int percent_ = -1;
  uint32_t credit_ = 0, missing_ = 0;
};
