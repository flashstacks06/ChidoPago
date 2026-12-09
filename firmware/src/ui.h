#pragma once
#include "config.h"

// Pantallas del módulo (2.4" 240x320). Solo redibuja cuando cambia el contenido.
class Ui {
 public:
  void begin();
  bool boot(float target);
  void home(const ModuleConfig& cfg);
  void paid(uint32_t pesos, uint32_t folio);
  void offline(const char* name);
  void tech(const char* code, const char* wifi, bool wifiOk, uint32_t secsLeft);
  void unlinked();  // "Sin vincular · solo monedas"
  void invalidate() { cur_ = 0; }
  // Para la captura por serial (tools/ver_pantalla.py): qué hay dibujado ahora.
  uint8_t screen() const { return cur_; }  // 1 encendido, 2 inicio, 3 pago, 4 sin internet, 5 técnico, 6 sin vincular
  bool dark() const { return dark_; }
  float bootProgress() const { return bootPos_; }

 private:
  bool changed(uint8_t screen, uint32_t key);
  uint8_t cur_ = 0;
  uint32_t key_ = 0, bootT_ = 0;
  float bootPos_ = 0;
  int bootShown_ = -1;
  bool dark_ = false;
};

#ifdef USE_LVGL
void lvglBegin();
void lvglLoop();
struct ModuleConfig;
void lvHome(const ModuleConfig& cfg, bool dark);
void lvPaid(uint32_t pesos, uint32_t folio);
void lvOffline(const char* name);
void lvUnlinked();
void lvTech(const char* code, const char* wifi, bool wifiOk, uint32_t secs);
void lvTechCountdown(uint32_t secs);
void lvBoot();
void lvBootSet(float pos, const char* status);
#endif
