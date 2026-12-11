// Búsqueda de caminos para generar.py (en Python tardaba demasiado). Dijkstra en rejilla con puentes de alambre.
#include <math.h>
#include <stdlib.h>

typedef struct { double costo; int estado; } Nodo;
static Nodo *monton;
static int n_monton, cap;

static void meter(double costo, int estado) {
  if (n_monton == cap) monton = realloc(monton, sizeof(Nodo) * (cap = cap ? cap * 2 : 1 << 16));
  int i = n_monton++;
  while (i && monton[(i - 1) / 2].costo > costo) { monton[i] = monton[(i - 1) / 2]; i = (i - 1) / 2; }
  monton[i] = (Nodo){costo, estado};
}

static Nodo sacar(void) {
  Nodo r = monton[0], u = monton[--n_monton];
  int i = 0;
  for (int h = 1; h < n_monton; h = 2 * i + 1) {
    if (h + 1 < n_monton && monton[h + 1].costo < monton[h].costo) h++;
    if (u.costo <= monton[h].costo) break;
    monton[i] = monton[h];
    i = h;
  }
  monton[i] = u;
  return r;
}

// Estado = celda * 9 + dirección + 1. Devuelve el largo del camino (de la meta al origen) o 0 si no hay paso.
int buscar(int nx, int ny, const int *origen, int n_origen, const unsigned char *metas, const unsigned char *mal,
           const int *estorbo, const double *historia, double presion, const unsigned char *sin_puente,
           const int *estorbo_puente, double puente_costo, int puente_min, int puente_max, const unsigned char *tapado,
           int *camino) {
  static const int PX[8] = {1, -1, 0, 0, 1, 1, -1, -1}, PY[8] = {0, 0, 1, -1, 1, -1, 1, -1};
  int total = nx * ny, estados = total * 9, largo_camino = 0;
  double *mejor = malloc(sizeof(double) * estados);
  int *de = malloc(sizeof(int) * estados);
  for (int i = 0; i < estados; i++) { mejor[i] = 1e18; de[i] = -1; }
  n_monton = 0;
  for (int i = 0; i < n_origen; i++) { mejor[origen[i] * 9] = 0; meter(0, origen[i] * 9); }

#define PROBAR(nuevo_costo, nuevo_estado)                      \
  do {                                                         \
    double v_ = (nuevo_costo);                                 \
    int m_ = (nuevo_estado);                                   \
    if (v_ < mejor[m_]) { mejor[m_] = v_; de[m_] = e; meter(v_, m_); } \
  } while (0)

  while (n_monton) {
    Nodo a = sacar();
    int e = a.estado, c = e / 9, d = e % 9 - 1;
    if (a.costo > mejor[e]) continue;
    if (metas[c]) {
      for (int x = e; x >= 0; x = de[x]) camino[largo_camino++] = x / 9;
      break;
    }
    int i = c / ny, j = c % ny;
    if (!sin_puente[c]) {  // puente de alambre: recto, horizontal o vertical
      static const int BX[4] = {1, -1, 0, 0}, BY[4] = {0, 0, 1, -1};
      for (int k = 0; k < 4; k++)
        for (int l = 1; l <= puente_max; l++) {
          int u = i + BX[k] * l, v = j + BY[k] * l;
          if (u < 0 || u >= nx || v < 0 || v >= ny) break;
          int n = u * ny + v;
          if (tapado[n]) break;  // el alambre no puede pasar por donde hay una pieza al ras
          if (l < puente_min || l % 5) continue;
          if (sin_puente[n] || mal[n]) continue;
          PROBAR(a.costo + puente_costo + l + 20 * (historia[c] + historia[n]) +
                     presion * 30 * (estorbo_puente[c] + estorbo_puente[n]),
                 n * 9);
        }
    }
    for (int k = 0; k < 8; k++) {
      int u = i + PX[k], v = j + PY[k];
      if (u < 0 || u >= nx || v < 0 || v >= ny) continue;
      int n = u * ny + v;
      if (mal[n]) continue;
      double paso = (k < 4 ? 1.0 : M_SQRT2) * (1 + historia[n]) * (1 + presion * estorbo[n]);
      PROBAR(a.costo + paso + (d == -1 || d == k ? 0 : 1.0), n * 9 + k + 1);
    }
  }
  free(mejor);
  free(de);
  return largo_camino;
}
