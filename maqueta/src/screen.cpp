#include "screen.h"
#include <Arduino.h>
#include <LovyanGFX.hpp>
#include <lvgl.h>
#include <stdio.h>

LV_FONT_DECLARE(lv_font_inter12);
LV_FONT_DECLARE(lv_font_inter15);
LV_FONT_DECLARE(lv_font_inter19);
LV_FONT_DECLARE(lv_font_inter28);
LV_FONT_DECLARE(lv_font_inter64);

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

// Colores de los diseños (los mismos del módulo).
static const uint32_t TEXT = 0x10212E, TEXT2 = 0x4A5A67, ACCENT = 0x0277BD, OK_GREEN = 0x1B7F3B, OK_SOFT = 0x2E9A52;
static const uint32_t WARN = 0xA04A00, WHITE = 0xFFFFFF, SOFT = 0xF4F7FA, LINE = 0xE3EAF0, WATER = 0x7CC4F2, PEACH = 0xFDEBD3;

alignas(64) static uint8_t lvBuf[240 * 32 * 2];  // buffer parcial: 32 renglones

static void lvFlush(lv_display_t* d, const lv_area_t* a, uint8_t* px) {
  uint32_t w = a->x2 - a->x1 + 1, h = a->y2 - a->y1 + 1;
  tft.startWrite();
  tft.setAddrWindow(a->x1, a->y1, w, h);
  tft.writePixels((const lgfx::rgb565_t*)px, w * h);  // RGB565 de LVGL; LovyanGFX lo pasa al orden del panel
  tft.endWrite();
  lv_display_flush_ready(d);
}

static lv_color_t C(uint32_t c) { return lv_color_hex(c); }

// ---------- Utilidades ----------
static lv_obj_t *g_credit, *g_hint, *g_chip, *g_chipText, *g_bar, *g_pct, *g_left;
static lv_obj_t *g_card[2], *g_cardBadge[2], *g_cardBadgeNum[2], *g_cardName[2], *g_cardPrice[2];

static lv_obj_t* newScreen(uint32_t bg) {
  g_credit = g_hint = g_chip = g_chipText = g_bar = g_pct = g_left = nullptr;
  for (int i = 0; i < 2; i++) g_card[i] = g_cardBadge[i] = g_cardBadgeNum[i] = g_cardName[i] = g_cardPrice[i] = nullptr;
  lv_obj_t* old = lv_screen_active();
  lv_obj_t* s = lv_obj_create(nullptr);
  lv_obj_remove_flag(s, LV_OBJ_FLAG_SCROLLABLE);
  lv_obj_set_style_bg_color(s, C(bg), 0);
  lv_obj_set_style_bg_opa(s, LV_OPA_COVER, 0);
  lv_obj_set_style_pad_all(s, 0, 0);
  lv_obj_set_style_border_width(s, 0, 0);
  lv_screen_load(s);
  if (old) lv_obj_delete(old);
  return s;
}

static lv_obj_t* box(lv_obj_t* parent, int x, int y, int w, int h, uint32_t bg, int radius = 0) {
  lv_obj_t* o = lv_obj_create(parent);
  lv_obj_remove_flag(o, LV_OBJ_FLAG_SCROLLABLE);
  lv_obj_set_pos(o, x, y);
  lv_obj_set_size(o, w, h);
  lv_obj_set_style_bg_color(o, C(bg), 0);
  lv_obj_set_style_bg_opa(o, LV_OPA_COVER, 0);
  lv_obj_set_style_radius(o, radius, 0);
  lv_obj_set_style_border_width(o, 0, 0);
  lv_obj_set_style_pad_all(o, 0, 0);
  return o;
}

// Texto de una línea; `cy` es el centro vertical.
static lv_obj_t* label(lv_obj_t* parent, const char* s, const lv_font_t* f, uint32_t color, int cy, int x = 0, int w = 240,
                       lv_text_align_t align = LV_TEXT_ALIGN_CENTER) {
  lv_obj_t* l = lv_label_create(parent);
  lv_obj_set_style_text_font(l, f, 0);
  lv_obj_set_style_text_color(l, C(color), 0);
  lv_obj_set_style_text_align(l, align, 0);
  lv_label_set_long_mode(l, LV_LABEL_LONG_DOT);
  lv_obj_set_size(l, w, f->line_height);
  lv_label_set_text(l, s);
  lv_obj_set_pos(l, x, cy - f->line_height / 2);
  return l;
}

static void setText(lv_obj_t* l, const char* s) {
  if (l && strcmp(lv_label_get_text(l), s)) lv_label_set_text(l, s);
}

// Cambia la fuente de una etiqueta de una línea y ajusta su alto: con LONG_DOT, un alto menor al de la fuente cuelga LVGL.
static void setFont(lv_obj_t* l, const lv_font_t* f, int cy) {
  if (!l) return;
  lv_obj_set_style_text_font(l, f, 0);
  lv_obj_set_height(l, f->line_height);
  lv_obj_set_y(l, cy - f->line_height / 2);
}

static void setColor(lv_obj_t* l, uint32_t c) { if (l) lv_obj_set_style_text_color(l, C(c), 0); }

static void freeBuf(lv_event_t* e) { lv_draw_buf_destroy((lv_draw_buf_t*)lv_event_get_user_data(e)); }

static lv_obj_t* canvasOf(lv_obj_t* parent, int w, int h, lv_color_format_t cf, int x, int y) {
  lv_draw_buf_t* buf = lv_draw_buf_create(w, h, cf, 0);
  lv_obj_t* c = lv_canvas_create(parent);
  lv_canvas_set_draw_buf(c, buf);
  lv_obj_set_pos(c, x, y);
  lv_obj_add_event_cb(c, freeBuf, LV_EVENT_DELETE, buf);
  return c;
}

static void stroke(lv_layer_t* l, int ax, int ay, int bx, int by, int w, uint32_t color) {
  lv_draw_line_dsc_t d;
  lv_draw_line_dsc_init(&d);
  d.color = C(color);
  d.width = w;
  d.round_start = d.round_end = 1;
  d.p1.x = ax;
  d.p1.y = ay;
  d.p2.x = bx;
  d.p2.y = by;
  lv_draw_line(l, &d);
}

static void header(lv_obj_t* s) {
  box(s, 0, 0, 240, 40, TEXT);
  label(s, "Purificadora de agua", &lv_font_inter19, WHITE, 21);
}

static void fadeY(void* o, int32_t v) { lv_obj_set_y((lv_obj_t*)o, v); }
static void fadeOpa(void* o, int32_t v) { lv_obj_set_style_opa((lv_obj_t*)o, v, 0); }
static void hideDone(lv_anim_t* a) { lv_obj_add_flag((lv_obj_t*)a->var, LV_OBJ_FLAG_HIDDEN); }
static void scaleAnim(void* o, int32_t v) { lv_obj_set_style_transform_scale((lv_obj_t*)o, v, 0); }

// ---------- Pantallas ----------
void Screen::begin(const Product* products, int count) {
#ifdef PIN_TFT_BL
  pinMode(PIN_TFT_BL, OUTPUT);
  digitalWrite(PIN_TFT_BL, HIGH);
#endif
  p_ = products;
  n_ = count > 2 ? 2 : count;  // caben dos
  tft.init();
  tft.setRotation(0);
  tft.fillScreen(TEXT);
  lv_init();
  lv_tick_set_cb([]() -> uint32_t { return millis(); });
  lv_display_t* d = lv_display_create(240, 320);
  lv_display_set_flush_cb(d, lvFlush);
  lv_display_set_buffers(d, lvBuf, nullptr, sizeof lvBuf, LV_DISPLAY_RENDER_MODE_PARTIAL);
  mode_ = 0;
}

void Screen::service() {
  if (mode_) lv_timer_handler();  // sin pantalla propia, la vacía de LVGL taparía lo anterior
}

static void styleCard(int i, bool enough) {
  lv_obj_set_style_bg_color(g_card[i], C(enough ? OK_GREEN : SOFT), 0);
  lv_obj_set_style_bg_color(g_cardBadge[i], C(enough ? WHITE : ACCENT), 0);
  setColor(g_cardBadgeNum[i], enough ? OK_GREEN : WHITE);
  setColor(g_cardName[i], enough ? WHITE : TEXT);
  setColor(g_cardPrice[i], enough ? WHITE : TEXT);
}

void Screen::idle(uint32_t credit, uint32_t missing) {
  if (mode_ != 1) {
    lv_obj_t* s = newScreen(WHITE);
    header(s);
    // Aviso de crédito nuevo: oculto hasta que llega crédito.
    g_chip = box(s, 56, 46, 128, 24, OK_GREEN, 12);
    g_chipText = label(g_chip, "", &lv_font_inter15, WHITE, 12, 0, 128);
    lv_obj_add_flag(g_chip, LV_OBJ_FLAG_HIDDEN);
    label(s, "Crédito", &lv_font_inter15, TEXT2, 82);
    g_credit = label(s, "", &lv_font_inter64, TEXT, 122);
    g_hint = label(s, "", &lv_font_inter15, TEXT2, 176);
    for (int i = 0; i < n_; i++) {
      int y = 200 + i * 56;
      char num[4], price[12];
      snprintf(num, sizeof num, "%d", i + 1);
      snprintf(price, sizeof price, "$%u", (unsigned)p_[i].price);
      g_card[i] = box(s, 12, y, 216, 48, SOFT, 10);
      g_cardBadge[i] = box(g_card[i], 12, 13, 22, 22, ACCENT, 11);   // número del botón físico
      g_cardBadgeNum[i] = label(g_cardBadge[i], num, &lv_font_inter12, WHITE, 11, 0, 22);
      g_cardName[i] = label(g_card[i], p_[i].name, &lv_font_inter15, TEXT, 24, 44, 110, LV_TEXT_ALIGN_LEFT);
      g_cardPrice[i] = label(g_card[i], price, &lv_font_inter28, TEXT, 24, 138, 66, LV_TEXT_ALIGN_RIGHT);
      styleCard(i, credit >= p_[i].price);
    }
    mode_ = 1;
    credit_ = ~0u;
    missing_ = ~0u;
  }
  if (credit == credit_ && missing == missing_) return;
  if (credit != credit_) {
    char s[12];
    snprintf(s, sizeof s, "$%lu", (unsigned long)credit);
    setText(g_credit, s);
    setColor(g_credit, credit ? ACCENT : TEXT);
    for (int i = 0; i < n_; i++) styleCard(i, credit >= p_[i].price);
  }
  if (missing) {
    char s[24];
    snprintf(s, sizeof s, "Faltan $%lu", (unsigned long)missing);
    setText(g_hint, s);
    setFont(g_hint, &lv_font_inter19, 176);
    setColor(g_hint, WARN);
  } else {
    setText(g_hint, credit ? "Elige tu producto" : "Paga con CoDi o monedas");
    setFont(g_hint, &lv_font_inter15, 176);
    setColor(g_hint, TEXT2);
  }
  credit_ = credit;
  missing_ = missing;
}

void Screen::credited(uint32_t pesos) {
  if (mode_ != 1 || !g_chip) return;
  // Sin origen: el módulo y el monedero entregan pulsos por la misma línea y no se distinguen.
  char s[16];
  snprintf(s, sizeof s, "+$%lu", (unsigned long)pesos);
  setText(g_chipText, s);
  lv_anim_delete(g_chip, nullptr);
  lv_obj_remove_flag(g_chip, LV_OBJ_FLAG_HIDDEN);
  lv_obj_set_style_opa(g_chip, LV_OPA_COVER, 0);
  lv_anim_t a;
  lv_anim_init(&a);
  lv_anim_set_var(&a, g_chip);
  lv_anim_set_exec_cb(&a, fadeY);  // baja un poco al aparecer
  lv_anim_set_values(&a, 36, 46);
  lv_anim_set_duration(&a, 250);
  lv_anim_set_path_cb(&a, lv_anim_path_ease_out);
  lv_anim_start(&a);
  lv_anim_t b;
  lv_anim_init(&b);
  lv_anim_set_var(&b, g_chip);
  lv_anim_set_exec_cb(&b, fadeOpa);  // y se desvanece a los 1.8 s
  lv_anim_set_values(&b, 255, 0);
  lv_anim_set_delay(&b, 1800);
  lv_anim_set_duration(&b, 300);
  lv_anim_set_completed_cb(&b, hideDone);
  lv_anim_start(&b);
}

void Screen::dispensing(int idx, int percent, uint32_t credit) {
  if (idx < 0 || idx >= n_) return;
  if (mode_ != 2) {
    lv_obj_t* s = newScreen(WHITE);
    header(s);
    label(s, "Despachando", &lv_font_inter28, ACCENT, 68);
    label(s, p_[idx].name, &lv_font_inter19, TEXT, 100);
    // Garrafón que se llena: tapa, cuello y cuerpo con el agua.
    box(s, 106, 122, 28, 8, ACCENT, 3);
    box(s, 110, 128, 20, 10, LINE, 2);
    g_bar = lv_bar_create(s);
    lv_obj_set_pos(g_bar, 78, 136);
    lv_obj_set_size(g_bar, 84, 118);
    lv_bar_set_range(g_bar, 0, 100);
    lv_obj_set_style_bg_color(g_bar, C(LINE), LV_PART_MAIN);
    lv_obj_set_style_radius(g_bar, 18, LV_PART_MAIN);
    lv_obj_set_style_bg_color(g_bar, C(WATER), LV_PART_INDICATOR);
    lv_obj_set_style_radius(g_bar, 18, LV_PART_INDICATOR);
    lv_obj_set_style_anim_duration(g_bar, 250, LV_PART_MAIN);
    g_pct = label(s, "0%", &lv_font_inter28, TEXT, 195, 78, 84);
    char t[24];
    snprintf(t, sizeof t, "Te queda $%lu", (unsigned long)credit);
    g_left = label(s, t, &lv_font_inter15, TEXT2, 288);
    mode_ = 2;
    percent_ = -1;
  }
  if (percent == percent_) return;
  percent_ = percent;
  lv_bar_set_value(g_bar, percent, LV_ANIM_ON);
  char t[8];
  snprintf(t, sizeof t, "%d%%", percent);
  setText(g_pct, t);
}

void Screen::done(int idx, uint32_t credit) {
  if (idx < 0 || idx >= n_ || mode_ == 3) return;
  lv_obj_t* s = newScreen(OK_GREEN);
  lv_obj_t* badge = box(s, 84, 40, 72, 72, OK_SOFT, 36);
  lv_obj_t* inner = box(badge, 8, 8, 56, 56, WHITE, 28);
  lv_obj_t* tick = canvasOf(inner, 56, 56, LV_COLOR_FORMAT_ARGB8888, 0, 0);
  lv_canvas_fill_bg(tick, C(WHITE), LV_OPA_TRANSP);
  lv_layer_t l;
  lv_canvas_init_layer(tick, &l);
  stroke(&l, 14, 29, 23, 38, 7, OK_GREEN);
  stroke(&l, 23, 38, 41, 19, 7, OK_GREEN);
  lv_canvas_finish_layer(tick, &l);
  lv_obj_set_style_transform_pivot_x(badge, 36, 0);
  lv_obj_set_style_transform_pivot_y(badge, 36, 0);
  lv_anim_t a;
  lv_anim_init(&a);
  lv_anim_set_var(&a, badge);
  lv_anim_set_exec_cb(&a, scaleAnim);
  lv_anim_set_values(&a, 90, 256);
  lv_anim_set_duration(&a, 420);
  lv_anim_set_path_cb(&a, lv_anim_path_overshoot);
  lv_anim_start(&a);
  label(s, "¡Listo!", &lv_font_inter28, WHITE, 146);
  label(s, p_[idx].name, &lv_font_inter19, WHITE, 182);
  box(s, 12, 214, 216, 56, WHITE, 14);
  label(s, "Retira tu garrafón", &lv_font_inter19, OK_GREEN, 234);
  label(s, "con cuidado", &lv_font_inter12, TEXT2, 254);
  char t[24];
  snprintf(t, sizeof t, "Te queda $%lu", (unsigned long)credit);
  label(s, t, &lv_font_inter15, 0xCFE9D8, 298);
  mode_ = 3;
}
