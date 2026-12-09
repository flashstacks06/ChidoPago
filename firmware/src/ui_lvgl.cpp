// Pantallas del módulo con LVGL (2.4" 240x320): Inicio con QR y Pago recibido. Solo se compila con -DUSE_LVGL.
// Las demás pantallas siguen en ui.cpp (LovyanGFX) hasta que se migren.
#ifdef USE_LVGL
#include <lvgl.h>
#include <lgfx/utility/lgfx_qrcode.h>
#include <Arduino.h>
#include "config.h"
#include "ui.h"

LV_FONT_DECLARE(lv_font_inter12);
LV_FONT_DECLARE(lv_font_inter15);
LV_FONT_DECLARE(lv_font_inter19);
LV_FONT_DECLARE(lv_font_inter28);
LV_FONT_DECLARE(lv_font_inter64);

// Colores de los diseños (los mismos de ui.cpp).
static const uint32_t TEXT = 0x10212E, TEXT2 = 0x4A5A67, COLOR_OK = 0x1B7F3B, WARN = 0xA04A00, WHITE = 0xFFFFFF;
static const uint32_t LIGHTBLUE = 0x7CC4F2, AMBER = 0xFFC46B, MUTED = 0xB9C6D0, MUTED2 = 0x8796A3;
static const uint32_t NAVY2 = 0x1D3547, SOFT = 0xF4F7FA, LINE = 0xE3EAF0, PEACH = 0xFDEBD3, ACCENT = 0x0277BD, RULE = 0x2A3B48;

static lv_color_t C(uint32_t c) { return lv_color_hex(c); }

static uint32_t luma(uint32_t c) { return (((c >> 16) & 255) * 299 + ((c >> 8) & 255) * 587 + (c & 255) * 114) / 1000; }
static uint32_t onDark(uint32_t c) { return luma(c) < 90 ? LIGHTBLUE : c; }

extern bool g_lvActive;

// Pantalla nueva y vacía; la anterior se borra al cargarla.
static lv_obj_t* g_techCount = nullptr;  // cuenta regresiva del modo técnico (se borra con la pantalla)
static lv_obj_t* g_bootBar = nullptr;
static lv_obj_t* g_bootStatus = nullptr;

static lv_obj_t* newScreen(uint32_t bg) {
  g_techCount = g_bootBar = g_bootStatus = nullptr;
  lv_obj_t* old = lv_screen_active();
  lv_obj_t* s = lv_obj_create(nullptr);
  lv_obj_remove_flag(s, LV_OBJ_FLAG_SCROLLABLE);
  lv_obj_set_style_bg_color(s, C(bg), 0);
  lv_obj_set_style_bg_opa(s, LV_OPA_COVER, 0);
  lv_obj_set_style_pad_all(s, 0, 0);
  lv_obj_set_style_border_width(s, 0, 0);
  lv_screen_load(s);
  g_lvActive = true;
  if (old) lv_obj_delete(old);
  return s;
}

// Caja sin borde ni relleno propio, para apilar formas.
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

// Texto de una línea. `cy` es el centro vertical; `x`,`w` el ancho en el que se alinea.
static lv_obj_t* label(lv_obj_t* parent, const char* s, const lv_font_t* f, uint32_t color, int cy, int x = 0, int w = 240,
                       lv_text_align_t align = LV_TEXT_ALIGN_CENTER) {
  lv_obj_t* l = lv_label_create(parent);
  lv_obj_set_style_text_font(l, f, 0);
  lv_obj_set_style_text_color(l, C(color), 0);
  lv_obj_set_style_text_align(l, align, 0);
  lv_label_set_long_mode(l, LV_LABEL_LONG_DOT);
  lv_obj_set_size(l, w, f->line_height);  // alto fijo: con LONG_DOT el texto largo termina en "..." y no baja de renglón
  lv_label_set_text(l, s);
  lv_obj_set_pos(l, x, cy - f->line_height / 2);
  return l;
}

static void freeBuf(lv_event_t* e) { lv_draw_buf_destroy((lv_draw_buf_t*)lv_event_get_user_data(e)); }

static lv_obj_t* canvasOf(lv_obj_t* parent, int w, int h, lv_color_format_t cf, int x, int y) {
  lv_draw_buf_t* buf = lv_draw_buf_create(w, h, cf, 0);
  lv_obj_t* c = lv_canvas_create(parent);
  lv_canvas_set_draw_buf(c, buf);
  lv_obj_set_pos(c, x, y);
  lv_obj_add_event_cb(c, freeBuf, LV_EVENT_DELETE, buf);
  return c;
}

static void fillCircle(lv_layer_t* l, int cx, int cy, int r, uint32_t color) {
  lv_draw_rect_dsc_t d;
  lv_draw_rect_dsc_init(&d);
  d.bg_color = C(color);
  d.radius = LV_RADIUS_CIRCLE;
  lv_area_t a = {cx - r, cy - r, cx + r - 1, cy + r - 1};
  lv_draw_rect(l, &d, &a);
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

// Logo genérico de ChidoPago (diseno/modulo/Icono): gota con palomita y moneda en un cuadro del color de acento.
static lv_obj_t* genericLogo(lv_obj_t* parent, int x, int y, int s, uint32_t ring, uint32_t accent) {
  lv_obj_t* c = canvasOf(parent, s, s, LV_COLOR_FORMAT_RGB565, x, y);
  lv_canvas_fill_bg(c, C(ring), LV_OPA_COVER);
  lv_layer_t l;
  lv_canvas_init_layer(c, &l);
  lv_draw_rect_dsc_t sq;
  lv_draw_rect_dsc_init(&sq);
  sq.bg_color = C(accent);
  sq.radius = s / 4;
  lv_area_t all = {0, 0, s - 1, s - 1};
  lv_draw_rect(&l, &sq, &all);
  float cx = s * 0.48f, cy = s * 0.55f, r = s * 0.23f, tip = s * 0.12f;
  float d = cy - tip, ny = r * r / d, nx = r * sqrtf(1 - (r * r) / (d * d));
  lv_draw_triangle_dsc_t t;
  lv_draw_triangle_dsc_init(&t);
  t.bg_color = C(WHITE);
  t.p[0] = {(int32_t)cx, (int32_t)tip};
  t.p[1] = {(int32_t)(cx - nx), (int32_t)(cy - ny)};
  t.p[2] = {(int32_t)(cx + nx), (int32_t)(cy - ny)};
  lv_draw_triangle(&l, &t);
  fillCircle(&l, (int)cx, (int)cy, (int)(r + 0.5f), WHITE);
  int w = max(1, (int)(s * 0.07f));
  stroke(&l, cx - r * 0.45f, cy + r * 0.05f, cx - r * 0.08f, cy + r * 0.42f, w, accent);
  stroke(&l, cx - r * 0.08f, cy + r * 0.42f, cx + r * 0.5f, cy - r * 0.3f, w, accent);
  int mx = (int)(s * 0.77f), my = (int)(s * 0.77f), mr = max(2, (int)(s * 0.12f));
  fillCircle(&l, mx, my, mr + max(1, (int)(s * 0.035f)), accent);
  fillCircle(&l, mx, my, mr, AMBER);
  lv_canvas_finish_layer(c, &l);
  return c;
}

// Logo del negocio: el monocromo de 48x48 que mandó el técnico, reducido a `s` px, o el genérico.
static void moduleLogo(lv_obj_t* parent, const ModuleConfig& cfg, int x, int y, int s, uint32_t ring, uint32_t accent) {
  if (!cfg.hasLogo) {
    genericLogo(parent, x, y, s, ring, accent);
    return;
  }
  lv_obj_t* c = canvasOf(parent, s, s, LV_COLOR_FORMAT_RGB565, x, y);
  lv_canvas_fill_bg(c, C(ring), LV_OPA_COVER);
  for (int dy = 0; dy < s; dy++) {
    int sy0 = dy * 48 / s, sy1 = max(sy0 + 1, (dy + 1) * 48 / s);
    for (int dx = 0; dx < s; dx++) {
      int sx0 = dx * 48 / s, sx1 = max(sx0 + 1, (dx + 1) * 48 / s), on = 0, n = 0;
      for (int sy = sy0; sy < sy1; sy++)
        for (int sx = sx0; sx < sx1; sx++, n++) on += (cfg.logo[sy * 6 + sx / 8] >> (7 - sx % 8)) & 1;
      if (on * 2 >= n) lv_canvas_set_px(c, dx, dy, C(accent), LV_OPA_COVER);
    }
  }
}

// Lado objetivo del QR en px (la tecla Q de pruebas lo cambia). El tamaño del módulo se elige para llegar lo más cerca sin pasarse.
int g_qrTarget = 192;

// QR de 1 bit: negro sobre blanco. Devuelve el lado en px (0 si no cabe o es muy denso para escanearse).
// El módulo mide q/4 px; solo se usan tamaños que se leen bien (probado con un simulador): 5, 4, 3, 2.75, 2.5 y 2 px.
// Con valores no enteros los módulos alternan 2 y 3 px: el borde de cada uno cae en floor(k * q / 4).
static int qrCanvas(lv_obj_t* parent, const char* data, int maxPx, int cx, int top) {
  static uint8_t buf[1200];
  QRCode qr;
  for (uint8_t v = 4; v <= 16; v++) {
    if (lgfx_qrcode_getBufferSize(v) > sizeof(buf)) return 0;
    if (lgfx_qrcode_initText(&qr, buf, v, ECC_LOW, data) != 0) continue;
    static const int SIZES[] = {20, 16, 12, 11, 10, 8};
    int limit = min(g_qrTarget, maxPx), q = 0;
    for (int c : SIZES)
      if (qr.size * c / 4 <= limit) {
        q = c;
        break;
      }
    if (!q) return 0;  // ni a 2 px por módulo cabe: demasiado denso para escanearse
    int side = qr.size * q / 4;
#ifdef UI_DEMO
    Serial.printf("qr: %d modulos, %.2f px por modulo, lado %d px\n", qr.size, q / 4.0f, side);
#endif
    // Escala de grises de 8 bits (negro 0, blanco 255): se pinta directo. El de 1 bit obliga a LVGL a convertirlo a 32 bits
    // antes de dibujarlo, y en el módulo salía a puntos sueltos.
    lv_obj_t* c = canvasOf(parent, side, side, LV_COLOR_FORMAT_L8, cx - side / 2, top);
    lv_canvas_fill_bg(c, lv_color_white(), LV_OPA_COVER);
    const lv_color_t black = lv_color_black();
    for (int y = 0; y < side; y++) {
      int my = min(y * 4 / q, (int)qr.size - 1);
      for (int x = 0; x < side; x++)
        if (lgfx_qrcode_getModule(&qr, min(x * 4 / q, (int)qr.size - 1), my)) lv_canvas_set_px(c, x, y, black, LV_OPA_COVER);
    }
    return side;
  }
  return 0;
}

void lvHome(const ModuleConfig& cfg, bool dark) {
  const uint32_t bg = dark ? TEXT : WHITE, accent = dark ? onDark(cfg.accent) : cfg.accent;
  const uint32_t onAccent = luma(accent) > 140 ? TEXT : WHITE;
  lv_obj_t* s = newScreen(bg);
  moduleLogo(s, cfg, 8, 5, 32, bg, accent);
  bool tag = cfg.tagline[0];
  label(s, cfg.name, &lv_font_inter15, dark ? WHITE : TEXT, tag ? 13 : 21, 48, 186, LV_TEXT_ALIGN_LEFT);
  if (tag) label(s, cfg.tagline, &lv_font_inter12, dark ? MUTED : TEXT2, 31, 48, 186, LV_TEXT_ALIGN_LEFT);

  const int areaTop = 40, areaH = 236;
  // El QR de CoDi tiene 73-77 módulos: a 3 px por módulo ocupa 219-231 de los 240 px de ancho.
  lv_obj_t* paper = box(s, 0, 0, 0, 0, WHITE, 12);  // tarjeta blanca de esquinas redondeadas: negro sobre blanco lo lee cualquier cámara
  if (!dark) {
    lv_obj_set_style_border_width(paper, 1, 0);
    lv_obj_set_style_border_color(paper, C(0xD5DEE6), 0);  // #E3EAF0 casi no se ve en este panel
  }
  int side = qrCanvas(s, cfg.qr, 231, 120, 0);
  if (side) {
    int top = areaTop + (areaH - side) / 2;
    lv_obj_t* qr = lv_obj_get_child(s, -1);
    lv_obj_set_y(qr, top);
    {
      int pad = min(8, min((240 - side) / 2, (areaH - side) / 2));  // aire alrededor del QR, dentro de la tarjeta
      lv_obj_set_pos(paper, (240 - side) / 2 - pad, top - pad);
      lv_obj_set_size(paper, side + 2 * pad, side + 2 * pad);
      lv_obj_set_style_radius(paper, 12, 0);
      lv_obj_move_background(paper);
    }
  } else {
    lv_obj_delete(paper);
    label(s, "QR no disponible", &lv_font_inter15, dark ? AMBER : WARN, 150);
    label(s, "Usa monedas por ahora", &lv_font_inter12, dark ? MUTED : TEXT2, 172);
  }

  box(s, 0, 277, 240, 43, accent);
  label(s, "Paga con CoDi", &lv_font_inter19, onAccent, 290);
  label(s, "Escanea y escribe pesos enteros", &lv_font_inter12, onAccent, 309);
}

static void scaleAnim(void* o, int32_t v) { lv_obj_set_style_transform_scale((lv_obj_t*)o, v, 0); }

void lvPaid(uint32_t pesos, uint32_t folio) {
  char line[40];
  lv_obj_t* s = newScreen(COLOR_OK);
  // Círculo con palomita: entra creciendo con un pequeño rebote.
  lv_obj_t* badge = box(s, 84, 16, 72, 72, 0x2E9A52, LV_RADIUS_CIRCLE);
  lv_obj_t* inner = box(badge, 8, 8, 56, 56, WHITE, LV_RADIUS_CIRCLE);
  lv_obj_t* tick = canvasOf(inner, 56, 56, LV_COLOR_FORMAT_ARGB8888, 0, 0);
  lv_canvas_fill_bg(tick, C(WHITE), LV_OPA_TRANSP);
  lv_layer_t l;
  lv_canvas_init_layer(tick, &l);
  stroke(&l, 14, 29, 23, 38, 7, COLOR_OK);  // palomita centrada en el círculo de 56 px (su caja queda en 28,28)
  stroke(&l, 23, 38, 41, 19, 7, COLOR_OK);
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

  label(s, "¡Pago recibido!", &lv_font_inter19, WHITE, 108);
  snprintf(line, sizeof line, "$%lu", (unsigned long)pesos);
  label(s, line, &lv_font_inter64, WHITE, 158);  // lo que se lee desde lejos
  lv_obj_t* card = box(s, 12, 204, 216, 80, WHITE, 14);
  label(card, "Elige tu producto", &lv_font_inter19, COLOR_OK, 22 - 0, 0, 216);
  label(card, "con los botones de la máquina,", &lv_font_inter12, TEXT2, 45, 0, 216);
  label(card, "como siempre", &lv_font_inter12, TEXT2, 62, 0, 216);
  snprintf(line, sizeof line, "Folio #%lu", (unsigned long)folio);
  label(s, line, &lv_font_inter12, 0xCFE9D8, 303);
}

// "$" en una moneda ámbar y el aviso de que las monedas siguen funcionando (Sin internet y Sin vincular).
static void coinsCard(lv_obj_t* s, int top) {
  box(s, 12, top, 216, 48, WHITE, 14);
  lv_obj_t* coin = box(s, 27, top + 11, 26, 26, AMBER, LV_RADIUS_CIRCLE);
  lv_obj_t* d = label(coin, "$", &lv_font_inter15, TEXT, 13, 0, 26);
  (void)d;
  label(s, "Funcionan como siempre", &lv_font_inter12, TEXT, top + 24, 60, 152);
}

void lvOffline(const char* name) {
  lv_obj_t* s = newScreen(SOFT);
  label(s, name, &lv_font_inter15, TEXT, 21, 8, 224);
  box(s, 0, 42, 240, 1, LINE);
  // Wi-Fi tachado en un círculo durazno (80x80, centro 40,40).
  lv_obj_t* c = canvasOf(s, 80, 80, LV_COLOR_FORMAT_RGB565, 80, 60);
  lv_canvas_fill_bg(c, C(SOFT), LV_OPA_COVER);
  lv_layer_t l;
  lv_canvas_init_layer(c, &l);
  fillCircle(&l, 40, 40, 40, PEACH);
  for (int r = 15; r <= 37; r += 11) {
    lv_draw_arc_dsc_t a;
    lv_draw_arc_dsc_init(&a);
    a.color = C(WARN);
    a.width = 4;
    a.center = {40, 58};
    a.radius = r + 2;
    a.start_angle = 225;
    a.end_angle = 315;
    lv_draw_arc(&l, &a);
  }
  lv_draw_rect_dsc_t dot;
  lv_draw_rect_dsc_init(&dot);
  dot.bg_color = C(WARN);
  dot.radius = LV_RADIUS_CIRCLE;
  lv_area_t da = {36, 53, 44, 61};
  lv_draw_rect(&l, &dot, &da);
  stroke(&l, 19, 19, 61, 61, 9, PEACH);
  stroke(&l, 19, 19, 61, 61, 4, WARN);
  lv_canvas_finish_layer(c, &l);
  label(s, "Solo monedas", &lv_font_inter28, WARN, 172);
  label(s, "El pago con CoDi no está", &lv_font_inter15, TEXT, 206);
  label(s, "disponible por ahora", &lv_font_inter15, TEXT, 226);
  coinsCard(s, 256);
}

void lvUnlinked() {
  lv_obj_t* s = newScreen(SOFT);
  genericLogo(s, 80, 32, 80, SOFT, ACCENT);
  label(s, "Solo monedas", &lv_font_inter28, WARN, 152);
  label(s, "Sin vincular", &lv_font_inter19, TEXT, 184);
  label(s, "El pago con CoDi no está activo", &lv_font_inter12, TEXT2, 214);
  coinsCard(s, 242);
  label(s, ident.uid + 6, &lv_font_inter12, MUTED2, 308);  // para reconocer cuál es
}

void lvTechCountdown(uint32_t secs) {
  if (!g_techCount) return;
  char b[24];
  snprintf(b, sizeof b, "Sale en %lu:%02lu", (unsigned long)(secs / 60), (unsigned long)(secs % 60));
  lv_label_set_text(g_techCount, b);
}

void lvTech(const char* code, const char* wifi, bool wifiOk, uint32_t secs) {
  lv_obj_t* s = newScreen(TEXT);
  label(s, "MODO TÉCNICO", &lv_font_inter12, AMBER, 16, 12, 120, LV_TEXT_ALIGN_LEFT);
  g_techCount = label(s, "", &lv_font_inter12, MUTED, 16, 128, 100, LV_TEXT_ALIGN_RIGHT);
  lvTechCountdown(secs);
  box(s, 0, 31, 240, 1, RULE);
  // Ícono de Bluetooth (48x48, centro 24,24).
  lv_obj_t* c = canvasOf(s, 48, 48, LV_COLOR_FORMAT_RGB565, 96, 42);
  lv_canvas_fill_bg(c, C(TEXT), LV_OPA_COVER);
  lv_layer_t l;
  lv_canvas_init_layer(c, &l);
  fillCircle(&l, 24, 24, 24, NAVY2);
  stroke(&l, 24, 10, 24, 38, 3, WHITE);
  stroke(&l, 24, 10, 32, 17, 3, WHITE);
  stroke(&l, 32, 17, 16, 31, 3, WHITE);
  stroke(&l, 24, 38, 32, 31, 3, WHITE);
  stroke(&l, 32, 31, 16, 17, 3, WHITE);
  lv_canvas_finish_layer(c, &l);
  label(s, "Conéctate desde la app", &lv_font_inter15, WHITE, 106);
  label(s, ident.provisioned ? ident.id : ident.uid, &lv_font_inter12, MUTED, 127);

  box(s, 12, 144, 216, 76, NAVY2, 14);
  label(s, "Código de vinculación", &lv_font_inter12, MUTED, 163);
  char g[12] = "";  // "4F2A 91C3"
  for (int i = 0, o = 0; i < 8 && code[i]; i++) {
    if (i == 4) g[o++] = ' ';
    g[o++] = toupper((unsigned char)code[i]);
  }
  label(s, g, &lv_font_inter28, WHITE, 194);

  label(s, "Wi-Fi", &lv_font_inter12, MUTED, 241, 14, 60, LV_TEXT_ALIGN_LEFT);
  label(s, wifi, &lv_font_inter12, wifiOk ? 0x5BD07E : AMBER, 241, 66, 160, LV_TEXT_ALIGN_RIGHT);
  box(s, 12, 253, 216, 1, RULE);
  label(s, "Firmware", &lv_font_inter12, MUTED, 266, 14, 100, LV_TEXT_ALIGN_LEFT);
  label(s, FW_VERSION, &lv_font_inter12, WHITE, 266, 126, 100, LV_TEXT_ALIGN_RIGHT);
  label(s, "Para salir, toca el botón interno", &lv_font_inter12, MUTED2, 304);
}

// Pantalla de encendido: logo, nombre, barra y estado. La barra se actualiza con lvBootSet.
void lvBoot() {
  lv_obj_t* s = newScreen(TEXT);
  genericLogo(s, 72, 40, 96, TEXT, ACCENT);
  int w1 = lv_text_get_width("Chido", 5, &lv_font_inter28, 0), w2 = lv_text_get_width("Pago", 4, &lv_font_inter28, 0);
  int x0 = (240 - w1 - w2) / 2;
  label(s, "Chido", &lv_font_inter28, WHITE, 166, x0, w1 + 2, LV_TEXT_ALIGN_LEFT);
  label(s, "Pago", &lv_font_inter28, LIGHTBLUE, 166, x0 + w1, w2 + 4, LV_TEXT_ALIGN_LEFT);
  label(s, "Cobra con CoDi en tu purificadora", &lv_font_inter12, MUTED, 196);
  label(s, identityLine(), &lv_font_inter12, MUTED2, 304);
  g_bootBar = lv_bar_create(s);
  lv_obj_set_pos(g_bootBar, 24, 244);
  lv_obj_set_size(g_bootBar, 192, 8);
  lv_bar_set_range(g_bootBar, 0, 1000);
  lv_obj_set_style_bg_color(g_bootBar, C(NAVY2), LV_PART_MAIN);
  lv_obj_set_style_radius(g_bootBar, 4, LV_PART_MAIN);
  lv_obj_set_style_bg_color(g_bootBar, C(LIGHTBLUE), LV_PART_INDICATOR);
  lv_obj_set_style_radius(g_bootBar, 4, LV_PART_INDICATOR);
  g_bootStatus = label(s, "", &lv_font_inter12, WHITE, 274);
}

void lvBootSet(float pos, const char* status) {
  if (!g_bootBar) return;
  lv_bar_set_value(g_bootBar, (int)(pos * 1000), LV_ANIM_OFF);
  lv_obj_set_style_bg_color(g_bootBar, C(pos >= 0.999f ? 0x5BD68A : LIGHTBLUE), LV_PART_INDICATOR);
  if (strcmp(lv_label_get_text(g_bootStatus), status)) lv_label_set_text(g_bootStatus, status);
}
#endif
