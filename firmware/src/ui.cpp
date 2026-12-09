#include "ui.h"
#ifdef UI_HOST
#include <lgfx/v1/LGFX_Sprite.hpp>
using lgfx::LGFX_Sprite;
#else
#include <LovyanGFX.hpp>
#endif
#include <lgfx/utility/lgfx_qrcode.h>
#include <string>
#include "fonts_inter.h"

#ifdef UI_HOST
LGFX_Sprite tft;  // vista previa en la computadora (test/ui_preview)
#else
class Display : public lgfx::LGFX_Device {
#ifdef TFT_PANEL_ST7789
  lgfx::Panel_ST7789 panel_;  // 2.4" 240x320
#else
  lgfx::Panel_ST7796 panel_;  // 3.5" 320x480
#endif
  lgfx::Bus_SPI bus_;

 public:
  Display() {
    {
      auto c = bus_.config();
      c.spi_host = SPI2_HOST;
      c.spi_mode = 0;
#ifdef TFT_PANEL_ST7789
      c.freq_write = 20000000;  // si se ve basura, baja a 10000000
#else
      c.freq_write = 40000000;
#endif
      c.freq_read = 16000000;
      c.pin_sclk = PIN_TFT_SCLK;
      c.pin_mosi = PIN_TFT_MOSI;
      c.pin_miso = -1;
      c.pin_dc = PIN_TFT_DC;
      bus_.config(c);
      panel_.setBus(&bus_);
    }
    {
      auto c = panel_.config();
      c.pin_cs = PIN_TFT_CS;
      c.pin_rst = PIN_TFT_RST;
      c.pin_busy = -1;
#ifdef TFT_PANEL_ST7789
      c.panel_width = 240;
      c.panel_height = 320;
      c.invert = true;  // la mayoría de los ST7789V; si los colores salen en negativo, pon false
#else
      c.panel_width = 320;
      c.panel_height = 480;
#endif
      c.readable = false;
      panel_.config(c);
    }
    setPanel(&panel_);
  }
};

static Display tft;
#endif

// Colores de los diseños.
static const uint32_t TEXT = 0x10212E, TEXT2 = 0x4A5A67, ACCENT = 0x0277BD, COLOR_OK = 0x1B7F3B;
static const uint32_t WARN = 0xA04A00, WHITE = 0xFFFFFF, SOFT = 0xF4F7FA, LIGHTBLUE = 0x7CC4F2;

static uint32_t fnv(const char* s, uint32_t h = 2166136261u) {
  while (*s) h = (h ^ (uint8_t)*s++) * 16777619u;
  return h;
}

static void text(const char* s, int y, const lgfx::IFont* font, uint32_t color) {
  tft.setFont(font);
  tft.setTextColor(color);
  tft.setTextDatum(lgfx::top_center);
  tft.drawString(s, tft.width() / 2, y);
}

// Dibuja el QR más chico que alcance (versión 4..16) escalado a lo más grande que quepa.
static int drawQr(const char* data, int top, int maxPx, bool paper = false) {
  static uint8_t buf[1200];
  QRCode qr;
  for (uint8_t v = 4; v <= 16; v++) {
    if (lgfx_qrcode_getBufferSize(v) > sizeof(buf)) return 0;
    if (lgfx_qrcode_initText(&qr, buf, v, ECC_LOW, data) == 0) {
      int scale = maxPx / qr.size;
      if (scale < 2) return 0;  // demasiado denso para escanearse
      int side = qr.size * scale;
      int x0 = (tft.width() - side) / 2;
      // Sobre fondo oscuro el QR lleva un recuadro blanco: negro sobre blanco es lo que lee cualquier cámara.
      if (paper) tft.fillRoundRect(x0 - 5, top - 5, side + 10, side + 10, 8, 0xFFFFFF);
      for (int y = 0; y < qr.size; y++)
        for (int x = 0; x < qr.size; x++)
          if (lgfx_qrcode_getModule(&qr, x, y)) tft.fillRect(x0 + x * scale, top + y * scale, scale, scale, 0x000000);
      return side;
    }
  }
  return 0;
}

// Pantalla chica (2.4" 240x320): otra distribución, mismos textos.
static bool small() { return tft.height() < 400; }

static const uint32_t NAVY2 = 0x1D3547, AMBER = 0xFFC46B, LINE = 0xE3EAF0, PEACH = 0xFDEBD3, MUTED = 0xB9C6D0, MUTED2 = 0x8796A3;

// ---------- Fuentes: Inter suavizada (la de los diseños), con acentos ----------
struct Font {
  lgfx::VLWfont vlw;
  lgfx::PointerWrapper data;  // los glifos se leen de aquí al dibujar: debe vivir tanto como la fuente
  void load(const uint8_t* p) {
    data.set(p);
    vlw.loadFont(&data);
  }
};
static Font F12, F15, F19, F28, F64;

static void loadFonts() {
  F12.load(inter12_vlw);
  F15.load(inter15_vlw);
  F19.load(inter19_vlw);
  F28.load(inter28_vlw);
  F64.load(inter64_vlw);
}

// El suavizado necesita saber el color de fondo (la pantalla no se puede leer): siempre se pasa `bg`.
// `y` es el centro vertical del renglón.
static void label(const char* s, int x, int y, const Font& f, uint32_t color, uint32_t bg,
                  lgfx::textdatum::textdatum_t datum = lgfx::middle_center) {
  tft.setFont(&f.vlw);
  tft.setTextColor(color, bg);
  tft.setTextDatum(datum);
  tft.drawString(s, x, y);
}

static int widthOf(const char* s, const Font& f) {
  tft.setFont(&f.vlw);
  return tft.textWidth(s);
}

// Recorta con "…" lo que no cabe en maxW píxeles.
static std::string fit(const char* s, int maxW, const lgfx::IFont* font) {
  tft.setFont(font);
  std::string t = s;
  if (tft.textWidth(t.c_str()) <= maxW) return t;
  while (t.size() > 1 && tft.textWidth((t + "…").c_str()) > maxW) {
    t.pop_back();
    while (t.size() > 1 && ((uint8_t)t.back() & 0xC0) == 0x80) t.pop_back();  // no partir un carácter UTF-8
  }
  return t + "…";
}

// ---------- Formas con borde suave ----------
static uint32_t mix(uint32_t c, uint32_t bg, float a) {
  uint32_t out = 0;
  for (int sh = 0; sh <= 16; sh += 8) {
    float v = ((c >> sh) & 255) * a + ((bg >> sh) & 255) * (1 - a);
    out |= (uint32_t)(v + 0.5f) << sh;
  }
  return out;
}

// Segmento grueso de puntas redondas; con los dos extremos iguales es un círculo.
static void stroke(float ax, float ay, float bx, float by, float r, uint32_t color, uint32_t bg) {
  float dx = bx - ax, dy = by - ay, len2 = dx * dx + dy * dy;
  int x0 = floorf(fminf(ax, bx) - r - 1), x1 = ceilf(fmaxf(ax, bx) + r + 1);
  int y0 = floorf(fminf(ay, by) - r - 1), y1 = ceilf(fmaxf(ay, by) + r + 1);
  tft.startWrite();
  for (int y = y0; y <= y1; y++)
    for (int x = x0; x <= x1; x++) {
      float px = x - ax, py = y - ay;
      float t = len2 > 0 ? fminf(1, fmaxf(0, (px * dx + py * dy) / len2)) : 0;
      float a = r + 0.5f - hypotf(px - dx * t, py - dy * t);
      if (a > 0.02f) tft.drawPixel(x, y, a >= 1 ? color : mix(color, bg, a));
    }
  tft.endWrite();
}
static void disc(float cx, float cy, float r, uint32_t color, uint32_t bg) { stroke(cx, cy, cx, cy, r, color, bg); }

static void pill(int x, int y, int w, int h, int r, uint32_t color, uint32_t bg) {
  tft.fillRect(x, y + r, w, h - 2 * r, color);
  tft.fillRect(x + r, y, w - 2 * r, r, color);
  tft.fillRect(x + r, y + h - r, w - 2 * r, r, color);
  tft.startWrite();
  for (int j = 0; j < r; j++)
    for (int i = 0; i < r; i++) {
      float a = r + 0.5f - hypotf(r - i - 0.5f, r - j - 0.5f);
      if (a <= 0) continue;
      uint32_t c = a >= 1 ? color : mix(color, bg, a);
      tft.drawPixel(x + i, y + j, c);
      tft.drawPixel(x + w - 1 - i, y + j, c);
      tft.drawPixel(x + i, y + h - 1 - j, c);
      tft.drawPixel(x + w - 1 - i, y + h - 1 - j, c);
    }
  tft.endWrite();
}

// Gota de agua: círculo con punta hacia arriba.
static void drop(float cx, float cy, float r, float tipY, uint32_t color, uint32_t bg) {
  float d = cy - tipY, ny = r * r / d, nx = r * sqrtf(1 - (r * r) / (d * d));  // puntos de tangencia
  // Primero los bordes suaves y encima el relleno, para que no queden puntos dentro.
  stroke(cx, tipY + 1, cx - nx, cy - ny, 0.6f, color, bg);
  stroke(cx, tipY + 1, cx + nx, cy - ny, 0.6f, color, bg);
  disc(cx, cy, r, color, bg);
  tft.fillTriangle(cx, tipY, cx - nx, cy - ny, cx + nx, cy - ny, color);
  tft.fillTriangle(cx - nx, cy - ny, cx + nx, cy - ny, cx, cy, color);
}

// Logo de ChidoPago (diseno/modulo/Icono): gota con palomita y moneda, en un cuadro azul.
// `ring` es el color del fondo.
static void logo(int x, int y, int s, uint32_t ring, uint32_t color = ACCENT) {
  pill(x, y, s, s, s / 4, color, ring);
  float cx = x + s * 0.48f, cy = y + s * 0.55f, r = s * 0.23f;
  drop(cx, cy, r, y + s * 0.12f, WHITE, color);
  float w = max(0.8f, s * 0.035f);
  stroke(cx - r * 0.45f, cy + r * 0.05f, cx - r * 0.08f, cy + r * 0.42f, w, color, WHITE);
  stroke(cx - r * 0.08f, cy + r * 0.42f, cx + r * 0.5f, cy - r * 0.3f, w, color, WHITE);
  float mx = x + s * 0.77f, my = y + s * 0.77f, mr = s * 0.12f;
  disc(mx, my, mr + max(1.0f, s * 0.035f), color, color);
  disc(mx, my, mr, AMBER, color);
  stroke(mx, my - mr * 0.45f, mx, my + mr * 0.45f, max(0.5f, s * 0.012f), TEXT, AMBER);
}

// Logo del negocio: el monocromo que mandó el técnico (en el color de acento) o el genérico de ChidoPago.
// Si `s` < 48 se reduce: un punto queda encendido si lo está al menos la mitad del bloque que cubre.
static void moduleLogo(const ModuleConfig& cfg, int x, int y, int s, uint32_t ring, uint32_t col) {
  if (!cfg.hasLogo) {
    logo(x, y, s, ring, col);
    return;
  }
  for (int dy = 0; dy < s; dy++) {
    int sy0 = dy * 48 / s, sy1 = max(sy0 + 1, (dy + 1) * 48 / s);
    for (int dx = 0; dx < s; dx++) {
      int sx0 = dx * 48 / s, sx1 = max(sx0 + 1, (dx + 1) * 48 / s);
      int on = 0, n = 0;
      for (int sy = sy0; sy < sy1; sy++)
        for (int sx = sx0; sx < sx1; sx++, n++) on += (cfg.logo[sy * 6 + sx / 8] >> (7 - sx % 8)) & 1;
      if (on * 2 >= n) tft.drawPixel(x + dx, y + dy, col);
    }
  }
}

static uint32_t luma(uint32_t c) { return (((c >> 16) & 255) * 299 + ((c >> 8) & 255) * 587 + (c & 255) * 114) / 1000; }

// Color de acento que se lee sobre fondo oscuro: si es muy oscuro se cambia por azul claro.
static uint32_t onDark(uint32_t c) { return luma(c) < 90 ? LIGHTBLUE : c; }

// ---------- Pantalla chica (2.4" 240x320) ----------
static void smallBoot() {
  tft.fillScreen(TEXT);
  logo(72, 40, 96, TEXT);
  int w1 = widthOf("Chido", F28), x0 = (240 - w1 - widthOf("Pago", F28)) / 2;
  label("Chido", x0, 166, F28, WHITE, TEXT, lgfx::middle_left);
  label("Pago", x0 + w1, 166, F28, LIGHTBLUE, TEXT, lgfx::middle_left);
  label("Cobra con CoDi en tu purificadora", 120, 196, F12, MUTED, TEXT);
  label(identityLine(), 120, 304, F12, MUTED2, TEXT);
}

// El QR de CoDi tiene 73-77 módulos: a 3 px por módulo ocupa 219-231 de los 240 px de ancho.
// Por eso el encabezado y el pie son delgados: el QR manda.
static void smallHome(const ModuleConfig& cfg, bool dark) {
  const uint32_t bg = dark ? TEXT : WHITE, accent = dark ? onDark(cfg.accent) : cfg.accent;
  const uint32_t onAccent = luma(accent) > 140 ? TEXT : WHITE;
  tft.fillScreen(bg);
  moduleLogo(cfg, 8, 5, 32, bg, accent);
  bool tag = cfg.tagline[0];
  label(fit(cfg.name, 186, &F15.vlw).c_str(), 48, tag ? 13 : 21, F15, dark ? WHITE : TEXT, bg, lgfx::middle_left);
  if (tag) label(fit(cfg.tagline, 186, &F12.vlw).c_str(), 48, 31, F12, dark ? MUTED : TEXT2, bg, lgfx::middle_left);

  const int areaTop = 40, areaH = 236;
  static uint8_t probe[1200];
  QRCode qr;
  int modules = 0;
  for (uint8_t v = 4; v <= 16 && !modules; v++)
    if (lgfx_qrcode_getBufferSize(v) <= sizeof(probe) && lgfx_qrcode_initText(&qr, probe, v, ECC_LOW, cfg.qr) == 0) modules = qr.size;
  int side = modules ? (231 / modules) * modules : 0;
  if (side < modules * 2) side = 0;
  if (side) {
    int top = areaTop + (areaH - side) / 2;
    if (dark) {  // recuadro blanco: negro sobre blanco es lo que lee cualquier cámara
      int pad = min(6, (240 - side) / 2);
      int vpad = min(pad, 276 - (top + side));
      pill((240 - side) / 2 - pad, top - vpad, side + 2 * pad, side + 2 * vpad, vpad, WHITE, bg);
    }
    drawQr(cfg.qr, top, 231);
  } else {
    label("QR no disponible", 120, 150, F15, dark ? AMBER : WARN, bg);
    label("Usa monedas por ahora", 120, 172, F12, dark ? MUTED : TEXT2, bg);
  }

  tft.fillRect(0, 277, 240, 43, accent);
  label("Paga con CoDi", 120, 290, F19, onAccent, accent);
  label("Escanea y escribe pesos enteros", 120, 309, F12, onAccent, accent);
}

static void smallPaid(uint32_t pesos, uint32_t folio) {
  char line[40];
  tft.fillScreen(COLOR_OK);
  disc(120, 52, 36, 0x2E9A52, COLOR_OK);
  disc(120, 52, 28, WHITE, 0x2E9A52);
  stroke(107, 53, 116, 62, 3.5f, COLOR_OK, WHITE);
  stroke(116, 62, 134, 43, 3.5f, COLOR_OK, WHITE);
  label("¡Pago recibido!", 120, 108, F19, WHITE, COLOR_OK);
  snprintf(line, sizeof line, "$%lu", (unsigned long)pesos);
  label(line, 120, 158, F64, WHITE, COLOR_OK);  // lo que se lee desde lejos
  pill(12, 204, 216, 80, 14, WHITE, COLOR_OK);
  label("Elige tu producto", 120, 226, F19, COLOR_OK, WHITE);
  label("con los botones de la máquina,", 120, 249, F12, TEXT2, WHITE);
  label("como siempre", 120, 266, F12, TEXT2, WHITE);
  snprintf(line, sizeof line, "Folio #%lu", (unsigned long)folio);
  label(line, 120, 303, F12, 0xCFE9D8, COLOR_OK);
}

static void smallOffline(const char* name) {
  tft.fillScreen(SOFT);
  label(fit(name, 224, &F15.vlw).c_str(), 120, 21, F15, TEXT, SOFT);
  tft.drawFastHLine(0, 42, 240, LINE);
  disc(120, 100, 40, PEACH, SOFT);
  // Wi-Fi tachado.
  for (int r = 15; r <= 37; r += 11) tft.fillArc(120, 118, r - 2, r + 2, 225, 315, WARN);
  disc(120, 117, 4.5f, WARN, PEACH);
  stroke(99, 79, 141, 121, 4.5f, PEACH, PEACH);
  stroke(99, 79, 141, 121, 2.2f, WARN, PEACH);
  label("Solo monedas", 120, 172, F28, WARN, SOFT);
  label("El pago con CoDi no está", 120, 206, F15, TEXT, SOFT);
  label("disponible por ahora", 120, 226, F15, TEXT, SOFT);
  pill(12, 256, 216, 48, 14, WHITE, SOFT);
  disc(40, 280, 13, AMBER, WHITE);
  label("$", 40, 280, F15, TEXT, AMBER);
  label("Funcionan como siempre", 136, 280, F12, TEXT, WHITE);
}

static void smallUnlinked() {
  logo(80, 32, 80, SOFT);
  label("Solo monedas", 120, 152, F28, WARN, SOFT);
  label("Sin vincular", 120, 184, F19, TEXT, SOFT);
  label("El pago con CoDi no está activo", 120, 214, F12, TEXT2, SOFT);
  pill(12, 242, 216, 48, 14, WHITE, SOFT);
  disc(40, 266, 13, AMBER, WHITE);
  label("$", 40, 266, F15, TEXT, AMBER);
  label("Funcionan como siempre", 136, 266, F12, TEXT, WHITE);
  label(ident.uid + 6, 120, 308, F12, MUTED2, SOFT);  // para reconocer cuál es
}

static void countdown(uint32_t secs) {
  char b[24];
  snprintf(b, sizeof b, "Sale en %lu:%02lu", (unsigned long)(secs / 60), (unsigned long)(secs % 60));
  tft.fillRect(136, 6, 100, 20, TEXT);
  label(b, 228, 16, F12, MUTED, TEXT, lgfx::middle_right);
}

static void smallTech(const char* code, const char* wifi, bool wifiOk, uint32_t secs) {
  tft.fillScreen(TEXT);
  label("MODO TÉCNICO", 12, 16, F12, AMBER, TEXT, lgfx::middle_left);
  countdown(secs);
  tft.drawFastHLine(0, 31, 240, 0x2A3B48);
  // Ícono de Bluetooth.
  disc(120, 66, 24, NAVY2, TEXT);
  stroke(120, 52, 120, 80, 1.3f, WHITE, NAVY2);
  stroke(120, 52, 128, 59, 1.3f, WHITE, NAVY2);
  stroke(128, 59, 112, 73, 1.3f, WHITE, NAVY2);
  stroke(120, 80, 128, 73, 1.3f, WHITE, NAVY2);
  stroke(128, 73, 112, 59, 1.3f, WHITE, NAVY2);
  label("Conéctate desde la app", 120, 106, F15, WHITE, TEXT);
  label(ident.provisioned ? ident.id : ident.uid, 120, 127, F12, MUTED, TEXT);

  pill(12, 144, 216, 76, 14, NAVY2, TEXT);
  label("Código de vinculación", 120, 163, F12, MUTED, NAVY2);
  char g[12] = "";  // "4F2A 91C3"
  for (int i = 0, o = 0; i < 8 && code[i]; i++) {
    if (i == 4) g[o++] = ' ';
    g[o++] = toupper((unsigned char)code[i]);
  }
  label(g, 120, 194, F28, WHITE, NAVY2);

  label("Wi-Fi", 14, 241, F12, MUTED, TEXT, lgfx::middle_left);
  label(fit(wifi, 160, &F12.vlw).c_str(), 226, 241, F12, wifiOk ? 0x5BD07E : AMBER, TEXT, lgfx::middle_right);
  tft.drawFastHLine(12, 253, 216, 0x2A3B48);
  label("Firmware", 14, 266, F12, MUTED, TEXT, lgfx::middle_left);
  label(FW_VERSION, 226, 266, F12, WHITE, TEXT, lgfx::middle_right);
  label("Para salir, toca el botón interno", 120, 304, F12, MUTED2, TEXT);
}

void Ui::begin() {
#ifdef PIN_TFT_BL
  pinMode(PIN_TFT_BL, OUTPUT);
  digitalWrite(PIN_TFT_BL, HIGH);
#endif
#ifndef UI_HOST
  tft.init();
  tft.setRotation(0);  // vertical
#endif
  loadFonts();
  tft.fillScreen(TEXT);
#ifdef USE_LVGL
  lvglBegin();
#endif
}

bool Ui::changed(uint8_t screen, uint32_t key) {
  if (cur_ == screen && key_ == key) return false;
  cur_ = screen;
  key_ = key;
  return true;
}

// Pantalla de encendido: la barra avanza suave hacia `target` (0..1) y nunca retrocede.
// Devuelve true cuando la barra llegó al 100 %.
bool Ui::boot(float target) {
#ifdef USE_LVGL
  if (small()) {
    uint32_t t0 = millis();
    if (cur_ != 1) {
      cur_ = 1;
      key_ = 0;
      bootPos_ = 0;
      bootT_ = t0;
      lvBoot();
    }
    uint32_t d = t0 - bootT_;
    if (d < 25) return bootPos_ >= 0.999f;
    bootT_ = t0;
    float st = (float)d / BOOT_MIN_MS, gp = target - bootPos_;
    if (gp > 0) bootPos_ += gp < st ? gp : st;
    const char* msg = bootPos_ >= 0.999f ? "¡Listo!" : bootPos_ >= 0.75f ? "Cargando configuración…" : bootPos_ >= 0.5f ? "Conectando al servidor…" : bootPos_ >= 0.25f ? "Sincronizando la hora…" : "Conectando a internet…";
    lvBootSet(bootPos_, msg);
    return bootPos_ >= 0.999f;
  }
#endif
  const bool sm = small();
  const int bw = sm ? 192 : 280, bx = (tft.width() - bw) / 2, by = sm ? 244 : 330, ty = sm ? 262 : 350;
  uint32_t now = millis();
  if (cur_ != 1) {
    cur_ = 1;
    key_ = 0;
    bootPos_ = 0;
    bootT_ = now;
    bootShown_ = -1;
    tft.fillScreen(TEXT);
    if (sm) smallBoot();
    else {
      text("Chido", 150, &lgfx::fonts::lgfxJapanGothic_40, WHITE);
      text("Pago", 196, &lgfx::fonts::lgfxJapanGothic_40, LIGHTBLUE);
      text("Cobra con CoDi en tu purificadora", 260, &lgfx::fonts::lgfxJapanGothic_16, 0xB9C6D0);
      text(identityLine(), 440, &lgfx::fonts::lgfxJapanGothic_12, 0x8796A3);
    }
  }
  uint32_t dt = now - bootT_;
  if (dt < 25) return bootPos_ >= 0.999f;
  bootT_ = now;
  // Velocidad fija: 0 a 100 % en BOOT_MIN_MS; se detiene si la conexión aún no llega a ese punto.
  float step = (float)dt / BOOT_MIN_MS, gap = target - bootPos_;
  if (gap > 0) bootPos_ += gap < step ? gap : step;
  int fill = (int)(bw * bootPos_);
  if (bootShown_ < 0) tft.fillRoundRect(bx, by, bw, 8, 4, NAVY2);  // fondo una sola vez: así no parpadea
  if (fill != bootShown_) {
    // Solo se pinta el tramo nuevo (sin borrar lo anterior).
    uint32_t col = bootPos_ >= 0.999f ? 0x5BD68A : LIGHTBLUE;
    if (fill >= 8) tft.fillRoundRect(bx, by, fill, 8, 4, col);
    bootShown_ = fill;
  }
  const char* status = bootPos_ >= 0.999f ? "¡Listo!" : bootPos_ >= 0.75f ? "Cargando configuración…" : bootPos_ >= 0.5f ? "Conectando al servidor…" : bootPos_ >= 0.25f ? "Sincronizando la hora…" : "Conectando a internet…";
  uint32_t k = fnv(status);
  if (k != key_) {
    key_ = k;
    tft.fillRect(0, ty, tft.width(), 24, TEXT);
    if (sm) label(status, 120, ty + 12, F12, WHITE, TEXT);
    else text(status, ty, &lgfx::fonts::lgfxJapanGothic_16, WHITE);
  }
  return bootPos_ >= 0.999f;
}

// ¿Toca el modo oscuro? Solo con la opción activa, con hora válida y dentro del horario (puede cruzar la medianoche).
static bool isDark(const ModuleConfig& cfg) {
  if (!cfg.darkAuto || cfg.darkFrom == cfg.darkTo) return false;
  time_t t = time(nullptr);
  if (t < 1700000000) return false;
  struct tm tmv;
  localtime_r(&t, &tmv);
  int h = tmv.tm_hour;
  return cfg.darkFrom < cfg.darkTo ? (h >= cfg.darkFrom && h < cfg.darkTo) : (h >= cfg.darkFrom || h < cfg.darkTo);
}

#ifdef USE_LVGL
bool g_forceDark = false;  // prueba por serial (main.cpp)
#endif
void Ui::home(const ModuleConfig& cfg) {
#ifdef USE_LVGL
  const bool dark = small() && (g_forceDark || isDark(cfg));
#else
  const bool dark = small() && isDark(cfg);
#endif
  (void)0;  // la pantalla de 3.5" aún no tiene modo oscuro
  dark_ = dark;
  if (!changed(2, fnv(cfg.qr, cfg.version) ^ (dark ? 0x5bd1e995u : 0))) return;
#ifdef USE_LVGL
  if (small()) {
    lvHome(cfg, dark);
    return;
  }
#endif
  if (small()) {
    smallHome(cfg, dark);  // pinta su propio fondo: no pasar antes por blanco (se vería un destello al pasar a oscuro)
    return;
  }
  tft.fillScreen(WHITE);
  // Encabezado del diseño: logo, nombre y subtítulo, con una línea debajo.
  moduleLogo(cfg, 14, 10, 48, WHITE, cfg.accent);
  bool tag = cfg.tagline[0];
  std::string name = fit(cfg.name, 232, &lgfx::fonts::lgfxJapanGothic_24);
  tft.setFont(&lgfx::fonts::lgfxJapanGothic_24);
  tft.setTextColor(TEXT);
  tft.setTextDatum(lgfx::top_left);
  tft.drawString(name.c_str(), 74, tag ? 12 : 22);
  if (tag) {
    std::string line = fit(cfg.tagline, 232, &lgfx::fonts::lgfxJapanGothic_16);
    tft.setFont(&lgfx::fonts::lgfxJapanGothic_16);
    tft.setTextColor(TEXT2);
    tft.drawString(line.c_str(), 74, 42);
  }
  tft.drawFastHLine(0, 68, tft.width(), LINE);
  text("Paga con CoDi", 80, &lgfx::fonts::lgfxJapanGothic_20, cfg.accent);
  if (!drawQr(cfg.qr, 112, 236)) text("QR no disponible", 200, &lgfx::fonts::lgfxJapanGothic_20, WARN);
  text("1  Escanea con la app de tu banco", 356, &lgfx::fonts::lgfxJapanGothic_16, TEXT);
  text("2  Escribe el monto (pesos enteros)", 382, &lgfx::fonts::lgfxJapanGothic_16, TEXT);
  text("3  Elige tu producto en la máquina", 408, &lgfx::fonts::lgfxJapanGothic_16, TEXT);
  text("¿Traes monedas? Úsalas como siempre.", 448, &lgfx::fonts::lgfxJapanGothic_16, TEXT2);
}

void Ui::paid(uint32_t pesos, uint32_t folio) {
  if (!changed(3, pesos * 31u + folio)) return;
  char line[48];
#ifdef USE_LVGL
  if (small()) {
    lvPaid(pesos, folio);
    return;
  }
#endif
  tft.fillScreen(COLOR_OK);
  if (small()) {
    smallPaid(pesos, folio);
    return;
  }
  text("¡Pago recibido!", 90, &lgfx::fonts::lgfxJapanGothic_32, WHITE);
  snprintf(line, sizeof line, "$%lu · Folio #%lu", (unsigned long)pesos, (unsigned long)folio);
  text(line, 150, &lgfx::fonts::lgfxJapanGothic_24, WHITE);
  snprintf(line, sizeof line, "Tienes $%lu de crédito", (unsigned long)pesos);
  text(line, 230, &lgfx::fonts::lgfxJapanGothic_28, WHITE);
  text("Coloca tu garrafón y elige tu producto", 290, &lgfx::fonts::lgfxJapanGothic_16, WHITE);
  text("con los botones de la máquina.", 314, &lgfx::fonts::lgfxJapanGothic_16, WHITE);
  text("Gracias por tu compra", 430, &lgfx::fonts::lgfxJapanGothic_16, WHITE);
}

void Ui::offline(const char* name) {
  if (!changed(4, fnv(name))) return;
#ifdef USE_LVGL
  if (small()) {
    lvOffline(name);
    return;
  }
#endif
  tft.fillScreen(SOFT);
  if (small()) {
    smallOffline(name);
    return;
  }
  text(name, 30, &lgfx::fonts::lgfxJapanGothic_24, TEXT);
  text("Por ahora solo monedas", 170, &lgfx::fonts::lgfxJapanGothic_28, WARN);
  text("El pago con CoDi no está disponible", 240, &lgfx::fonts::lgfxJapanGothic_16, TEXT2);
  text("en este momento. Vuelve a intentarlo", 264, &lgfx::fonts::lgfxJapanGothic_16, TEXT2);
  text("en unos minutos.", 288, &lgfx::fonts::lgfxJapanGothic_16, TEXT2);
  text("Las monedas funcionan como siempre", 430, &lgfx::fonts::lgfxJapanGothic_16, TEXT);
}

void Ui::unlinked() {
  if (!changed(6, 0)) return;
#ifdef USE_LVGL
  if (small()) {
    lvUnlinked();
    return;
  }
#endif
  tft.fillScreen(SOFT);
  if (small()) {
    smallUnlinked();
    return;
  }
  text("Sin vincular", 170, &lgfx::fonts::lgfxJapanGothic_28, TEXT);
  text("Por ahora solo monedas", 220, &lgfx::fonts::lgfxJapanGothic_24, WARN);
}

void Ui::tech(const char* code, const char* wifi, bool wifiOk, uint32_t secs) {
  static uint32_t lastSecs = 0xFFFFFFFFu;
  if (!changed(5, fnv(wifi, fnv(code)))) {
    // Misma pantalla: solo se redibuja la cuenta regresiva (cada segundo), sin parpadeo.
    if (small() && secs != lastSecs) {
      lastSecs = secs;
#ifdef USE_LVGL
      lvTechCountdown(secs);
#else
      countdown(secs);
#endif
    }
    return;
  }
  lastSecs = secs;
#ifdef USE_LVGL
  if (small()) {
    lvTech(code, wifi, wifiOk, secs);
    return;
  }
#endif
  if (small()) {
    smallTech(code, wifi, wifiOk, secs);
    return;
  }
  tft.fillScreen(TEXT);
  text("Modo técnico", 60, &lgfx::fonts::lgfxJapanGothic_32, WHITE);
  text("Código de vinculación", 150, &lgfx::fonts::lgfxJapanGothic_16, 0xB9C6D0);
  text(code, 180, &lgfx::fonts::lgfxJapanGothic_40, LIGHTBLUE);
  text("Abre la app, entra como técnico", 280, &lgfx::fonts::lgfxJapanGothic_16, WHITE);
  text("y elige este módulo.", 304, &lgfx::fonts::lgfxJapanGothic_16, WHITE);
  text(wifi, 380, &lgfx::fonts::lgfxJapanGothic_20, WHITE);
  text("Toca el botón para salir", 440, &lgfx::fonts::lgfxJapanGothic_12, 0x8796A3);
}

#ifdef USE_LVGL
// ---------- LVGL: prototipo de medición ----------
#include <lvgl.h>

alignas(64) static uint8_t lvBuf[240 * 32 * 2];  // buffer parcial: 32 renglones (15 KB)

static void lvFlush(lv_display_t* d, const lv_area_t* a, uint8_t* px) {
  uint32_t w = a->x2 - a->x1 + 1, h = a->y2 - a->y1 + 1;
  tft.startWrite();
  tft.setAddrWindow(a->x1, a->y1, w, h);
  tft.writePixels((const lgfx::rgb565_t*)px, w * h);  // RGB565 de LVGL (little-endian); LovyanGFX lo convierte al orden del panel
  tft.endWrite();
  lv_display_flush_ready(d);
}

void lvglBegin() {
  Serial.println("lvgl: init");
  lv_init();
  Serial.println("lvgl: init ok");
  lv_tick_set_cb([]() -> uint32_t { return millis(); });
  lv_display_t* d = lv_display_create(240, 320);
  lv_display_set_flush_cb(d, lvFlush);
  lv_display_set_buffers(d, lvBuf, nullptr, sizeof lvBuf, LV_DISPLAY_RENDER_MODE_PARTIAL);
  Serial.println("lvgl: listo");
}

// LVGL solo dibuja cuando una de sus pantallas está activa (lvHome/lvPaid); si no, su pantalla vacía taparía las de LovyanGFX.
bool g_lvActive = false;

void lvglLoop() {
  if (!g_lvActive) return;
  static uint32_t last;
  uint32_t t = millis();
  lv_timer_handler();
  if (millis() - t > 200 || millis() - last > 5000) {
    last = millis();
    Serial.printf("lvgl: handler %lu ms, heap libre %u, mayor bloque %u\n", (unsigned long)(millis() - t), ESP.getFreeHeap(), (unsigned)heap_caps_get_largest_free_block(MALLOC_CAP_8BIT));
  }
}
#endif
