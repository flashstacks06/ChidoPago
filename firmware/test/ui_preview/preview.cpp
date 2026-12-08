// Dibuja las pantallas del módulo (240x320) en la computadora, con el mismo ui.cpp y LovyanGFX. Ver run.sh.
#include <string.h>
#include <time.h>
#include <ctype.h>
#include <math.h>
#include <algorithm>
#include <cstdio>
#include <cstdlib>
#include <fstream>
#include <map>
#include <string>
using std::max;
using std::min;

static uint32_t fakeMs = 0;
static uint32_t millis() { return fakeMs += 40; }
#include "ui.cpp"

Identity ident;
const char* identityLine() { return "cp-0001 · Firmware 1.0.0"; }

// Desktop: LovyanGFX pide estas dos aunque no haya ventana.
namespace lgfx { inline namespace v1 {
unsigned long millis() { return 0; }
void delay(unsigned long) {}
void gpio_hi(uint32_t) {}
void gpio_lo(uint32_t) {}
void pinMode(int_fast16_t, pin_mode_t) {}
} }

static void save(const char* dir, const char* name) {
  std::string path = std::string(dir) + "/" + name + ".ppm";
  FILE* f = fopen(path.c_str(), "wb");
  fprintf(f, "P6\n%d %d\n255\n", (int)tft.width(), (int)tft.height());
  for (int y = 0; y < tft.height(); y++)
    for (int x = 0; x < tft.width(); x++) {
      auto c = tft.readPixelRGB(x, y);
      uint8_t p[3] = {c.r, c.g, c.b};
      fwrite(p, 1, 3, f);
    }
  fclose(f);
}

// Redibuja la pantalla que mandó el módulo por serial (líneas clave=valor).
static void render(const char* dir, const char* stateFile) {
  std::map<std::string, std::string> v;
  std::ifstream in(stateFile);
  for (std::string line; std::getline(in, line);) {
    size_t eq = line.find('=');
    if (eq != std::string::npos) v[line.substr(0, eq)] = line.substr(eq + 1);
  }
  auto num = [&](const char* k) { return strtoul(v[k].c_str(), nullptr, 10); };
  auto str = [&](char* out, size_t n, const char* k) { snprintf(out, n, "%s", v[k].c_str()); };

  str(ident.id, sizeof ident.id, "id");
  str(ident.uid, sizeof ident.uid, "uid");
  ident.provisioned = num("provisioned");

  static ModuleConfig cfg;
  str(cfg.name, sizeof cfg.name, "name");
  str(cfg.tagline, sizeof cfg.tagline, "tagline");
  str(cfg.qr, sizeof cfg.qr, "qr");
  cfg.accent = num("accent");
  cfg.hasLogo = v["logo"].size() == 2 * LOGO_BYTES;
  for (size_t i = 0; cfg.hasLogo && i < LOGO_BYTES; i++) cfg.logo[i] = strtoul(v["logo"].substr(2 * i, 2).c_str(), nullptr, 16);
  if (num("dark")) {  // horario de todo el día: así sale oscuro sin importar la hora de la computadora
    cfg.darkAuto = true;
    cfg.darkFrom = 0;
    cfg.darkTo = 24;
  }

  Ui ui;
  switch (num("screen")) {
    case 1:
      for (int i = 0; i < 400; i++) ui.boot(atof(v["boot"].c_str()));
      break;
    case 2: ui.home(cfg); break;
    case 3: ui.paid(num("pesos"), num("folio")); break;
    case 4: ui.offline(cfg.name[0] ? cfg.name : "ChidoPago"); break;
    case 5: ui.tech(v["code"].c_str(), v["wifi"].c_str(), num("wifiOk"), num("secs")); break;
    case 6: ui.unlinked(); break;
    default: fprintf(stderr, "pantalla desconocida\n"); exit(1);
  }
  save(dir, "pantalla");
}

int main(int argc, char** argv) {
  const char* dir = argv[1];
  tft.setColorDepth(16);
  if (argc > 3) tft.createSprite(atoi(argv[3]), atoi(argv[4]));
  else tft.createSprite(240, 320);
  loadFonts();
  if (argc > 2) {
    render(dir, argv[2]);
    return 0;
  }
  strcpy(ident.id, "cp-0001");
  ident.provisioned = true;

  Ui ui;
  for (int i = 0; i < 400; i++) ui.boot(0.7f);
  save(dir, "1-encendido");

  ModuleConfig cfg;
  strcpy(cfg.name, "Purificadora Lupita");
  strcpy(cfg.tagline, "Agua purificada · Autoservicio");
  // Texto de relleno del largo de un QR CoDi real (da 73-77 módulos).
  std::string q = "{\"TYP\":20,\"v\":{\"DEV\":\"VISTA-PREVIA-NO-ES-UN-COBRO\"},\"ic\":\"";
  while (q.size() < 395) q += "Ab3dE9fGh2";
  strcpy(cfg.qr, q.c_str());
  ui.home(cfg);
  save(dir, "2-inicio");
  smallHome(cfg, true);
  save(dir, "3-inicio-oscuro");

  ui.paid(15, 1234);
  save(dir, "4-pago");
  ui.offline("Purificadora Lupita");
  save(dir, "5-sin-internet");
  ui.tech("4f2a91c3", "Conectado", true, 287);
  save(dir, "6-tecnico");
}
