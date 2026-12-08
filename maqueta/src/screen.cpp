#include "screen.h"
#ifdef UI_HOST
#include <lgfx/v1/LGFX_Sprite.hpp>
#else
#include <Arduino.h>
#include <LovyanGFX.hpp>
#endif
#include <stdio.h>
#include "../../firmware/src/fonts_inter.h"

#ifdef UI_HOST
lgfx::LGFX_Sprite tft;  // para dibujar en la computadora
#else
// Misma pantalla y misma configuración que el módulo (firmware/src/ui.cpp).
class Display : public lgfx::LGFX_Device {
  lgfx::Panel_ST7789 panel_;
  lgfx::Bus_SPI bus_;

 public:
  Display() {
    auto b = bus_.config();
    b.spi_host = SPI2_HOST;
    b.spi_mode = 0;
    b.freq_write = 20000000;  // si se ve basura, baja a 10000000
    b.freq_read = 16000000;
    b.pin_sclk = PIN_TFT_SCLK;
    b.pin_mosi = PIN_TFT_MOSI;
    b.pin_miso = -1;
    b.pin_dc = PIN_TFT_DC;
    bus_.config(b);
    panel_.setBus(&bus_);
    auto c = panel_.config();
    c.pin_cs = PIN_TFT_CS;
    c.pin_rst = PIN_TFT_RST;
    c.pin_busy = -1;
    c.panel_width = 240;
    c.panel_height = 320;
    c.invert = true;  // si los colores salen en negativo, pon false
    c.readable = false;
    panel_.config(c);
    setPanel(&panel_);
  }
};
static Display tft;
#endif

static const uint32_t TEXT = 0x10212E, TEXT2 = 0x4A5A67, ACCENT = 0x0277BD, OK_GREEN = 0x1B7F3B;
static const uint32_t WARN = 0xA04A00, WHITE = 0xFFFFFF, SOFT = 0xF4F7FA, LINE = 0xE3EAF0;

struct Font {
  lgfx::VLWfont vlw;
  lgfx::PointerWrapper data;
  void load(const uint8_t* p) {
    data.set(p);
    vlw.loadFont(&data);
  }
};
static Font F12, F15, F19, F28, F64;

static void label(const char* s, int x, int y, const Font& f, uint32_t color, uint32_t bg,
                  lgfx::textdatum::textdatum_t datum = lgfx::middle_center) {
  tft.setFont(&f.vlw);
  tft.setTextColor(color, bg);
  tft.setTextDatum(datum);
  tft.drawString(s, x, y);
}

static void header() {
  tft.fillRect(0, 0, 240, 40, TEXT);
  label("Máquina de agua", 120, 21, F19, WHITE, TEXT);
}

static void creditAmount(uint32_t credit) {
  char s[12];
  snprintf(s, sizeof s, "$%lu", (unsigned long)credit);
  tft.fillRect(0, 70, 240, 80, WHITE);
  label(s, 120, 110, F64, credit ? ACCENT : TEXT, WHITE);
}

// Tarjeta de producto: verde cuando el crédito ya alcanza.
static void card(const Product& p, int y, bool enough) {
  uint32_t bg = enough ? OK_GREEN : SOFT, fg = enough ? WHITE : TEXT;
  tft.fillRoundRect(12, y, 216, 48, 10, bg);
  char s[12];
  snprintf(s, sizeof s, "$%u", (unsigned)p.price);
  label(p.name, 24, y + 25, F15, fg, bg, lgfx::middle_left);
  label(s, 216, y + 25, F28, fg, bg, lgfx::middle_right);
}

void Screen::begin(const Product* products, int count) {
  p_ = products;
  n_ = count > 2 ? 2 : count;  // caben dos
#ifndef UI_HOST
#ifdef PIN_TFT_BL
  pinMode(PIN_TFT_BL, OUTPUT);
  digitalWrite(PIN_TFT_BL, HIGH);
#endif
  tft.init();
  tft.setRotation(0);
#endif
  F12.load(inter12_vlw);
  F15.load(inter15_vlw);
  F19.load(inter19_vlw);
  F28.load(inter28_vlw);
  F64.load(inter64_vlw);
  mode_ = 0;
}

void Screen::idle(uint32_t credit, uint32_t missing) {
  const bool full = mode_ != 1;
  if (!full && credit == credit_ && missing == missing_) return;
  if (full) {
    tft.fillScreen(WHITE);
    header();
    label("Crédito", 120, 60, F15, TEXT2, WHITE);
  }
  if (full || credit != credit_) {
    creditAmount(credit);
    for (int i = 0; i < n_; i++) {
      bool enough = credit >= p_[i].price;
      if (full || enough != (credit_ >= p_[i].price)) card(p_[i], 196 + i * 56, enough);
    }
  }
  tft.fillRect(0, 156, 240, 32, WHITE);
  if (missing) {
    char s[24];
    snprintf(s, sizeof s, "Faltan $%lu", (unsigned long)missing);
    label(s, 120, 172, F19, WARN, WHITE);
  } else {
    label(credit ? "Elige tu producto" : "Paga con CoDi o monedas", 120, 172, F15, TEXT2, WHITE);
  }
  mode_ = 1;
  credit_ = credit;
  missing_ = missing;
}

void Screen::dispensing(int idx, int percent, uint32_t credit) {
  if (idx < 0 || idx >= n_) return;
  if (mode_ != 2) {
    tft.fillScreen(WHITE);
    header();
    label("Despachando", 120, 100, F28, ACCENT, WHITE);
    label(p_[idx].name, 120, 138, F19, TEXT, WHITE);
    tft.fillRoundRect(20, 180, 200, 16, 8, LINE);
    char s[24];
    snprintf(s, sizeof s, "Te queda $%lu", (unsigned long)credit);
    label(s, 120, 290, F15, TEXT2, WHITE);
    mode_ = 2;
    percent_ = -1;
  }
  if (percent == percent_) return;
  percent_ = percent;
  if (percent > 0) tft.fillRoundRect(20, 180, 16 + 184 * percent / 100, 16, 8, ACCENT);
}
