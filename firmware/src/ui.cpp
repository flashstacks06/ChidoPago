#include "ui.h"
#include <LovyanGFX.hpp>
#include <lgfx/utility/lgfx_qrcode.h>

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


// ---------- Pantalla chica (2.4" 240x320): estética de diseno/modulo ----------
static const uint32_t NAVY2 = 0x1D3547, AMBER = 0xFFC46B, LINE = 0xE3EAF0, PEACH = 0xFDEBD3, MUTED = 0xB9C6D0, MUTED2 = 0x8796A3;

// La fuente japonesa (única con acentos) dibuja mal algunas letras, como la "m", y es delgada.
// Si el texto es ASCII puro y cabe, se usa DejaVu, que se lee mucho mejor en esta pantalla.
static const lgfx::IFont* asciiFont(const lgfx::IFont* f) {
  if (f == &lgfx::fonts::lgfxJapanGothic_12) return &lgfx::fonts::DejaVu12;
  if (f == &lgfx::fonts::lgfxJapanGothic_16 || f == &lgfx::fonts::lgfxJapanGothic_20) return &lgfx::fonts::DejaVu18;
  if (f == &lgfx::fonts::lgfxJapanGothic_24) return &lgfx::fonts::DejaVu24;
  return f;
}

static bool isAscii(const char* s) {
  for (; *s; s++) if ((uint8_t)*s >= 0x80) return false;
  return true;
}

// bold: se dibuja dos veces con 1 px de diferencia.
static void textAt(const char* s, int x, int y, const lgfx::IFont* font, uint32_t color, lgfx::textdatum::textdatum_t datum, bool bold = false, bool sameFont = false) {
  if (!sameFont && isAscii(s)) {
    const lgfx::IFont* alt = asciiFont(font);
    if (alt != font) {
      tft.setFont(alt);
      int w = tft.textWidth(s);
      bool center = datum == lgfx::top_center, left = datum == lgfx::top_left;
      int room = center ? 2 * min(x, 240 - x) : (left ? 240 - x : x);
      if (w <= room - 4) font = alt;
    }
  }
  tft.setFont(font);
  tft.setTextColor(color);
  tft.setTextDatum(datum);
  tft.drawString(s, x, y);
  if (bold) tft.drawString(s, x + 1, y);
}

// Recorta con "…" lo que no cabe en maxW píxeles.
static String fit(const char* s, int maxW, const lgfx::IFont* font) {
  tft.setFont(font);
  String t = s;
  if (tft.textWidth(t) <= maxW) return t;
  while (t.length() > 1 && tft.textWidth(t + "…") > maxW) {
    t.remove(t.length() - 1);
    while (t.length() > 1 && ((uint8_t)t[t.length() - 1] & 0xC0) == 0x80) t.remove(t.length() - 1);  // no partir un carácter UTF-8
  }
  return t + "…";
}

// Logo de ChidoPago (diseno/modulo/Icono): gota con palomita y moneda, en un cuadro azul.
// `ring` es el color del fondo, para el borde de la moneda.
static void logo(int x, int y, int s, uint32_t ring, uint32_t color = ACCENT) {
  tft.fillRoundRect(x, y, s, s, s / 4, color);
  float cx = x + s * 0.5f, cy = y + s * 0.56f, r = s * 0.2f;
  tft.fillTriangle(cx, y + s * 0.15f, cx - r, cy, cx + r, cy, WHITE);
  tft.fillCircle(cx, cy, r, WHITE);
  float w = max(1.0f, s * 0.035f);
  tft.drawWideLine(cx - r * 0.45f, cy + r * 0.05f, cx - r * 0.05f, cy + r * 0.45f, w, color);
  tft.drawWideLine(cx - r * 0.05f, cy + r * 0.45f, cx + r * 0.5f, cy - r * 0.35f, w, color);
  float mx = x + s * 0.77f, my = y + s * 0.77f, mr = s * 0.12f;
  tft.fillCircle(mx, my, mr + max(1.0f, s * 0.035f), ring);
  tft.fillCircle(mx, my, mr, AMBER);
  tft.drawWideLine(mx, my - mr * 0.5f, mx, my + mr * 0.5f, max(0.6f, s * 0.012f), TEXT);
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

static void wordmark(int y, const lgfx::IFont* font) {
  tft.setFont(font);
  int w1 = tft.textWidth("Chido"), w2 = tft.textWidth("Pago");
  int x0 = (tft.width() - w1 - w2) / 2;
  tft.setTextDatum(lgfx::top_left);
  tft.setTextColor(WHITE);
  tft.drawString("Chido", x0, y);
  tft.setTextColor(LIGHTBLUE);
  tft.drawString("Pago", x0 + w1, y);
}

static void smallBoot() {
  tft.fillScreen(TEXT);
  logo(72, 30, 96, TEXT);
  wordmark(142, &lgfx::fonts::lgfxJapanGothic_32);
  textAt("Cobra con CoDi en tu purificadora", 120, 184, &lgfx::fonts::lgfxJapanGothic_12, MUTED, lgfx::top_center);
  textAt(identityLine(), 120, 296, &lgfx::fonts::lgfxJapanGothic_12, MUTED2, lgfx::top_center);
}

// Color de acento que se lee sobre fondo oscuro: si es muy oscuro se cambia por azul claro.
static uint32_t onDark(uint32_t c) {
  uint32_t lum = (((c >> 16) & 255) * 299 + ((c >> 8) & 255) * 587 + (c & 255) * 114) / 1000;
  return lum < 90 ? LIGHTBLUE : c;
}

static void smallHome(const ModuleConfig& cfg, bool dark) {
  const uint32_t bg = dark ? TEXT : WHITE, band = dark ? NAVY2 : SOFT, line = dark ? 0x2A3B48 : LINE;
  const uint32_t nameC = dark ? WHITE : 0x000000, tagC = dark ? MUTED : TEXT2, accent = dark ? onDark(cfg.accent) : cfg.accent;
  tft.fillScreen(bg);
  tft.fillRect(0, 0, 240, 31, band);
  moduleLogo(cfg, 4, 4, 24, band, accent);
  bool tag = cfg.tagline[0];
  textAt(fit(cfg.name, 198, &lgfx::fonts::lgfxJapanGothic_16).c_str(), 34, tag ? 1 : 7, &lgfx::fonts::lgfxJapanGothic_16, nameC, lgfx::top_left, true);
  if (tag) textAt(fit(cfg.tagline, 200, &lgfx::fonts::lgfxJapanGothic_12).c_str(), 34, 17, &lgfx::fonts::lgfxJapanGothic_12, tagC, lgfx::top_left);
  tft.drawFastHLine(0, 31, 240, line);
  tft.fillRect(0, 32, 240, 2, accent);
  // QR a escala 3 si cabe (73-77 módulos): a escala 2 escanea mucho peor.
  int top = 40;
  int side = drawQr(cfg.qr, top, 231, dark);
  int bottom;
  if (side) {
    if (!dark) {
      int bx = (240 - side) / 2 - 4;
      tft.drawRoundRect(bx, top - 4, side + 8, side + 8, 8, 0x000000);
      tft.drawRoundRect(bx + 1, top - 3, side + 6, side + 6, 7, 0x000000);
    }
    bottom = top + side + 4;
  } else {
    textAt("QR no disponible", 120, 120, &lgfx::fonts::lgfxJapanGothic_16, dark ? AMBER : WARN, lgfx::top_center);
    bottom = 150;
  }
  tft.fillRoundRect(46, bottom + 4, 148, 24, 12, accent);
  textAt("Paga con CoDi", 120, bottom + 6, &lgfx::fonts::lgfxJapanGothic_16, accent == LIGHTBLUE && accent != cfg.accent ? TEXT : WHITE, lgfx::top_center, true);
  textAt("Escribe el monto en tu app", 120, bottom + 32, &lgfx::fonts::lgfxJapanGothic_12, dark ? MUTED : TEXT2, lgfx::top_center);
}

static void smallPaid(uint32_t pesos, uint32_t folio) {
  char line[40];
  tft.fillScreen(COLOR_OK);
  tft.fillCircle(120, 66, 44, 0x2E9A52);
  tft.fillCircle(120, 66, 34, WHITE);
  tft.drawWideLine(104, 67, 115, 78, 5, COLOR_OK);
  tft.drawWideLine(115, 78, 138, 54, 5, COLOR_OK);
  textAt("¡Pago recibido!", 120, 118, &lgfx::fonts::lgfxJapanGothic_24, WHITE, lgfx::top_center, true);
  tft.fillRoundRect(30, 150, 180, 58, 14, 0x14692F);
  snprintf(line, sizeof line, "$%lu", (unsigned long)pesos);
  textAt(line, 120, 158, &lgfx::fonts::lgfxJapanGothic_40, WHITE, lgfx::top_center);
  snprintf(line, sizeof line, "Folio #%lu", (unsigned long)folio);
  textAt(line, 120, 218, &lgfx::fonts::lgfxJapanGothic_12, 0xCFE9D8, lgfx::top_center);
  textAt("Elige tu producto con los", 120, 250, &lgfx::fonts::lgfxJapanGothic_12, WHITE, lgfx::top_center);
  textAt("botones de la máquina.", 120, 268, &lgfx::fonts::lgfxJapanGothic_12, WHITE, lgfx::top_center);
  textAt("Gracias por tu compra", 120, 296, &lgfx::fonts::lgfxJapanGothic_12, 0xCFE9D8, lgfx::top_center);
}

static void smallOffline(const char* name) {
  tft.fillScreen(SOFT);
  textAt(fit(name, 216, &lgfx::fonts::lgfxJapanGothic_16).c_str(), 120, 10, &lgfx::fonts::lgfxJapanGothic_16, TEXT, lgfx::top_center);
  tft.fillCircle(120, 84, 34, PEACH);
  tft.fillArc(120, 100, 22, 26, 225, 315, WARN);
  tft.fillArc(120, 100, 13, 17, 225, 315, WARN);
  tft.fillCircle(120, 100, 3, WARN);
  tft.drawWideLine(98, 62, 142, 106, 2.5f, WARN);  // tachado: sin internet
  textAt("Por ahora", 120, 134, &lgfx::fonts::lgfxJapanGothic_24, WARN, lgfx::top_center, true);
  textAt("solo monedas", 120, 164, &lgfx::fonts::lgfxJapanGothic_24, WARN, lgfx::top_center, true);
  tft.fillRoundRect(16, 204, 208, 52, 12, WHITE);
  textAt("El pago con CoDi no está", 120, 210, &lgfx::fonts::lgfxJapanGothic_16, TEXT, lgfx::top_center, false, true);
  textAt("disponible por ahora.", 120, 232, &lgfx::fonts::lgfxJapanGothic_16, TEXT, lgfx::top_center, false, true);
  tft.fillRoundRect(16, 272, 208, 30, 15, PEACH);
  textAt("Las monedas funcionan igual", 120, 279, &lgfx::fonts::lgfxJapanGothic_16, WARN, lgfx::top_center, true);
}

static void countdown(uint32_t secs) {
  char b[24];
  snprintf(b, sizeof b, "Sale en %lu:%02lu", (unsigned long)(secs / 60), (unsigned long)(secs % 60));
  tft.fillRect(120, 6, 116, 20, TEXT);
  textAt(b, 228, 9, &lgfx::fonts::lgfxJapanGothic_12, MUTED, lgfx::top_right);
}

static void smallTech(const char* code, const char* wifi, bool wifiOk, uint32_t secs) {
  tft.fillScreen(TEXT);
  textAt("MODO TÉCNICO", 12, 9, &lgfx::fonts::lgfxJapanGothic_12, AMBER, lgfx::top_left);
  countdown(secs);
  tft.drawFastHLine(0, 30, 240, 0x2A3B48);
  // Ícono de Bluetooth.
  tft.fillCircle(120, 62, 24, NAVY2);
  float w = 2.2f;
  tft.drawWideLine(120, 46, 120, 78, w, WHITE);
  tft.drawWideLine(120, 46, 131, 56, w, WHITE);
  tft.drawWideLine(131, 56, 109, 70, w, WHITE);
  tft.drawWideLine(120, 78, 131, 68, w, WHITE);
  tft.drawWideLine(131, 68, 109, 54, w, WHITE);
  textAt("Conéctate desde la app", 120, 96, &lgfx::fonts::lgfxJapanGothic_16, WHITE, lgfx::top_center);
  textAt("ChidoPago", 120, 116, &lgfx::fonts::lgfxJapanGothic_16, LIGHTBLUE, lgfx::top_center);
  textAt(ident.provisioned ? ident.id : ident.uid, 120, 140, &lgfx::fonts::lgfxJapanGothic_12, MUTED, lgfx::top_center);
  tft.fillRoundRect(12, 162, 216, 58, 12, NAVY2);
  textAt("Código de vinculación", 120, 168, &lgfx::fonts::lgfxJapanGothic_12, MUTED, lgfx::top_center);
  char g[12];  // "4F2A 91C3"
  snprintf(g, sizeof g, "%c%c%c%c %c%c%c%c", toupper(code[0]), toupper(code[1]), toupper(code[2]), toupper(code[3]), toupper(code[4]), toupper(code[5]), toupper(code[6]), toupper(code[7]));
  textAt(g, 120, 186, &lgfx::fonts::lgfxJapanGothic_28, WHITE, lgfx::top_center);
  textAt("Wi-Fi", 14, 234, &lgfx::fonts::lgfxJapanGothic_12, MUTED, lgfx::top_left);
  textAt(wifi, 226, 234, &lgfx::fonts::lgfxJapanGothic_12, wifiOk ? 0x5BD07E : AMBER, lgfx::top_right);
  textAt("Firmware", 14, 254, &lgfx::fonts::lgfxJapanGothic_12, MUTED, lgfx::top_left);
  textAt(FW_VERSION, 226, 254, &lgfx::fonts::lgfxJapanGothic_12, WHITE, lgfx::top_right);
  textAt("Para salir, toca el botón interno", 120, 298, &lgfx::fonts::lgfxJapanGothic_12, MUTED2, lgfx::top_center);
}

void Ui::begin() {
#ifdef PIN_TFT_BL
  pinMode(PIN_TFT_BL, OUTPUT);
  digitalWrite(PIN_TFT_BL, HIGH);
#endif
  tft.init();
  tft.setRotation(0);  // vertical
  tft.fillScreen(TEXT);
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
    int from = bootShown_ < 0 ? 0 : bootShown_;
    uint16_t col = bootPos_ >= 0.999f ? 0x5BD68A : LIGHTBLUE;
    if (fill >= 8) tft.fillRoundRect(bx, by, fill, 8, 4, col);
    (void)from;
    bootShown_ = fill;
  }
  const char* status = bootPos_ >= 0.999f ? "¡Listo!" : bootPos_ >= 0.75f ? "Cargando configuración…" : bootPos_ >= 0.5f ? "Conectando al servidor…" : bootPos_ >= 0.25f ? "Sincronizando la hora…" : "Conectando a internet…";
  uint32_t k = fnv(status);
  if (k != key_) {
    key_ = k;
    tft.fillRect(0, ty, tft.width(), 24, TEXT);
    textAt(status, tft.width() / 2, ty, &lgfx::fonts::lgfxJapanGothic_16, WHITE, lgfx::top_center);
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

void Ui::home(const ModuleConfig& cfg) {
  const bool dark = small() && isDark(cfg);  // la pantalla de 3.5" aún no tiene modo oscuro
  if (!changed(2, fnv(cfg.qr, cfg.version) ^ (dark ? 0x5bd1e995u : 0))) return;
  if (small()) {
    smallHome(cfg, dark);  // pinta su propio fondo: no pasar antes por blanco (se vería un destello al pasar a oscuro)
    return;
  }
  tft.fillScreen(WHITE);
  // Encabezado del diseño: logo, nombre y subtítulo, con una línea debajo.
  moduleLogo(cfg, 14, 10, 48, WHITE, cfg.accent);
  bool tag = cfg.tagline[0];
  String name = fit(cfg.name, 232, &lgfx::fonts::lgfxJapanGothic_24);
  tft.setFont(&lgfx::fonts::lgfxJapanGothic_24);
  tft.setTextColor(TEXT);
  tft.setTextDatum(lgfx::top_left);
  tft.drawString(name.c_str(), 74, tag ? 12 : 22);
  if (tag) {
    String line = fit(cfg.tagline, 232, &lgfx::fonts::lgfxJapanGothic_16);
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

void Ui::tech(const char* code, const char* wifi, bool wifiOk, uint32_t secs) {
  static uint32_t lastSecs = 0xFFFFFFFFu;
  if (!changed(5, fnv(wifi, fnv(code)))) {
    // Misma pantalla: solo se redibuja la cuenta regresiva (cada segundo), sin parpadeo.
    if (small() && secs != lastSecs) { lastSecs = secs; countdown(secs); }
    return;
  }
  lastSecs = secs;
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
