# PCB ChidoPago para fresar en CNC: una sola cara (cobre abajo), 50 x 70 mm, cabe en la carcasa.
# Cambia las MEDIDAS y vuelve a generar el proyecto de KiCad con el Python de KiCad:
#   /Applications/KiCad/KiCad.app/Contents/Frameworks/Python.framework/Versions/Current/bin/python3 generar.py
# OJO: sobrescribe la placa y el esquema; los cambios hechos a mano en KiCad se pierden.
import ctypes
import json
import math
import os
import platform
import subprocess
import sys
import tempfile
import uuid

import pcbnew

import modelos3d

AQUI = os.path.dirname(os.path.abspath(__file__))
NOMBRE = 'chidopago'

# ---------- REGLAS DE FRESADO (mm) ----------
SEP = 0.8        # separación mínima entre cobres: sirve con fresa de hasta 0.8
SENAL = 1.0      # pista de señal
POTENCIA = 1.5   # pista de alimentación
BORDE = 0.8      # cobre al borde de la placa
ANCHO, ALTO = 50.0, 70.0
RADIO = 3.0      # esquinas redondeadas del contorno
ESQUINA = 5.0    # la tapa apoya la placa en 5x5 mm por esquina: ahí no va ninguna soldadura (una pista plana sí puede pasar)

# ---------- MEDIDAS QUE HAY QUE VERIFICAR CON LA PIEZA EN LA MANO ----------
ESP_FILAS = 15.24            # entre las dos filas de pines del ESP32-S3 Super Mini
# Módulo MP1584EN (22 x 17): cada terminal tiene 2 agujeros. Desde su centro:
MP_X = 9.3                   # a lo largo (entrada a salida)
MP_Y1, MP_Y2 = 6.7, 4.2      # a lo ancho, los dos agujeros de cada terminal
FUSIBLE_PASO = 5.08
BORNERA_PASO = 5.0

# Coordenadas como en diseno/carcasa/placa.svg: desde la esquina inferior izquierda, lado componentes.


def paso(x, y, dx, dy, n):
    return [(x + dx * i, y + dy * i) for i in range(n)]


# ref: (valor, huella, [(pad, x, y, red)], (ancho, alto, taladro) del pad, (x0, y0, x1, y1) del cuerpo)
PIEZAS = {}


def pieza(ref, valor, huella, pads, pad, cuerpo):
    PIEZAS[ref] = (valor, huella, [(str(i + 1), x, y, red) for i, (x, y, red) in enumerate(pads)], pad, cuerpo)


def en(puntos, redes):
    return [(x, y, r) for (x, y), r in zip(puntos, redes)]


# ESP32 con el USB a la izquierda: abajo TX..7, arriba 5V..8 (de izquierda a derecha)
ESP_X, ESP_Y = 3.09, 55.0
abajo = [None, None, None, None, None, None, 'GPIO5', 'GPIO6', 'TFT_BL']
arriba = ['+5V', 'GND', '+3V3', None, 'TFT_SCLK', 'TFT_MOSI', 'TFT_CS', 'TFT_DC', 'TFT_RST']
pieza('U1', 'ESP32-S3 Super Mini', 'ESP32_S3_SuperMini',
      en(paso(ESP_X, ESP_Y - ESP_FILAS / 2, 2.54, 0, 9), abajo) +
      en(paso(ESP_X, ESP_Y + ESP_FILAS / 2, 2.54, 0, 9), arriba),
      (1.7, 2.6, 1.0), (1.5, 46, 25, 64))

# Lo que se puede mover: (centro x, centro y, giro en grados)
COLOCACION = {
    'J2': (28.6, 55.39, 0),
    'A1': (32.5, 26.5, 270),
    'F1': (9, 12, 90),
    'D1': (21, 13.5, 0),
    'U2': (15, 24, 180),
    'U3': (40, 49.5, 270),
    'R1': (44.5, 22, 270),
    'R2': (9.5, 39.5, 0),
    'LOGO': (43.9, 7.1, 0),
}

# Grabado en el cobre (ancho, alto): se reserva antes de rutear
GRABADOS = {'LOGO': (10.4, 12.4)}
ZONAS = {}

bx = ANCHO / 2 - 1.5 * BORNERA_PASO


def girar(dx, dy, g):
    for _ in range((g // 90) % 4):
        dx, dy = -dy, dx
    return dx, dy


def colocar(col=None):
    col = col or COLOCACION

    def puestos(ref, relativos):
        cx, cy, g = col[ref]
        return [(round(cx + a, 3), round(cy + b, 3)) for a, b in (girar(x, y, g) for x, y in relativos)]

    def cuerpo(ref, w, h):
        cx, cy, g = col[ref]
        if g % 180:
            w, h = h, w
        return (cx - w / 2, cy - h / 2, cx + w / 2, cy + h / 2)

    def pad_girado(ref, w, h, taladro):
        return (h, w, taladro) if col[ref][2] % 180 else (w, h, taladro)

    # Conector de la pantalla: el orden sigue al del ESP32 para no cruzar pistas
    pieza('J2', 'Pantalla ST7789V', 'Pines_1x08',
          en(puestos('J2', paso(0, 8.89, 0, -2.54, 8)),
             ['TFT_RST', 'TFT_DC', 'TFT_CS', 'TFT_MOSI', 'TFT_SCLK', '+3V3', 'GND', 'TFT_BL']),
          pad_girado('J2', 2.6, 1.7, 1.0), cuerpo('J2', 2.6, 20.4))
    for ref, a, b in (('R1', 'GPIO6', 'LED_NA'), ('R2', 'GPIO5', 'LED_NC')):
        pieza(ref, '330', 'R_axial_%s' % ref, en(puestos(ref, [(-5.08, 0), (5.08, 0)]), [a, b]),
              (2.2, 2.2, 0.9), cuerpo(ref, 6.4, 2.4))
    for ref, valor, redes in (('U2', '4N25 NA', ['LED_NA', 'GND', None, 'GND_MAQ', 'SENAL_MAQ', None]),
                              ('U3', '4N25 NC', ['LED_NC', 'GND', None, 'SENAL_MON', 'SENAL_MAQ', None])):
        patas = paso(-3.81, 2.54, 0, -2.54, 3) + paso(3.81, -2.54, 0, 2.54, 3)   # 1,2,3 y 4,5,6
        pieza(ref, valor, 'DIP6_%s' % ref, en(puestos(ref, patas), redes),
              pad_girado(ref, 2.4, 1.7, 0.9), cuerpo(ref, 4.8, 7.2))
    pieza('J1', 'Bornera 4 polos', 'Bornera_1x04',
          en(paso(bx, 6.0, BORNERA_PASO, 0, 4), ['VIN', 'GND_MAQ', 'SENAL_MAQ', 'SENAL_MON']),
          (3.0, 3.0, 1.3), (bx - 2.5, 2, bx + 3 * BORNERA_PASO + 2.5, 10))
    pieza('F1', 'PTC 0.5 A (min. 30 V)', 'PTC_radial',
          en(puestos('F1', [(-FUSIBLE_PASO / 2, 0), (FUSIBLE_PASO / 2, 0)]), ['VIN', 'VFUS']),
          (2.4, 2.4, 1.1), cuerpo('F1', 8, 4))
    # Pad 1 = cátodo (la raya)
    pieza('D1', '1N5819', 'D_DO41', en(puestos('D1', [(5.08, 0), (-5.08, 0)]), ['VPROT', 'VFUS']),
          (2.6, 2.6, 1.2), cuerpo('D1', 5.2, 3.0))
    entrada = [(MP_X, MP_Y1), (MP_X, MP_Y2), (MP_X, -MP_Y2), (MP_X, -MP_Y1)]      # IN+ IN+ IN- IN-
    salida = [(-MP_X, MP_Y1), (-MP_X, MP_Y2), (-MP_X, -MP_Y2), (-MP_X, -MP_Y1)]   # OUT+ OUT+ OUT- OUT-
    pieza('A1', 'MP1584EN a 5 V', 'MP1584EN_modulo',
          en(puestos('A1', entrada + salida),
             ['VPROT', 'VPROT', 'GND_MAQ', 'GND_MAQ', '+5V', '+5V', 'GND', 'GND']),
          (2.0, 2.0, 1.0), cuerpo('A1', 22, 17))
    ZONAS.clear()
    for ref, (w, h) in GRABADOS.items():
        ZONAS[ref] = cuerpo(ref, w, h)
    REDES.clear()
    for _, _, pads, _, _ in PIEZAS.values():
        for _, x, y, red in pads:
            if red:
                REDES.setdefault(red, []).append((x, y))


REDES = {}


def valida():
    """La colocación cabe: sin cuerpos encimados, sin pads juntos ni en los apoyos de las esquinas."""
    lista = list(PIEZAS.items())
    for ref, (_, _, pads, (w, h, _d), (x0, y0, x1, y1)) in lista:
        if x0 < 0.5 or y0 < 0.5 or x1 > ANCHO - 0.5 or y1 > ALTO - 0.5:
            return False
        for _, x, y, _r in pads:
            if x - w / 2 < BORDE or x + w / 2 > ANCHO - BORDE or y - h / 2 < BORDE or y + h / 2 > ALTO - BORDE:
                return False
            if (x - w / 2 < ESQUINA or x + w / 2 > ANCHO - ESQUINA) and (y - h / 2 < ESQUINA or y + h / 2 > ALTO - ESQUINA):
                return False
    def caja(v):
        _, _, pads, (w, h, _d), c = v
        return (min([c[0]] + [x - w / 2 for _, x, _y, _r in pads]), min([c[1]] + [y - h / 2 for _, _x, y, _r in pads]),
                max([c[2]] + [x + w / 2 for _, x, _y, _r in pads]), max([c[3]] + [y + h / 2 for _, _x, y, _r in pads]))
    zonas = list(ZONAS.values())
    for k, (x0, y0, x1, y1) in enumerate(zonas):
        if x0 < BORDE or y0 < BORDE or x1 > ANCHO - BORDE or y1 > ALTO - BORDE:
            return False
        for _, (_, _, pads, (w, h, _d), _) in lista:      # el grabado solo choca con pads (está por abajo)
            for _, x, y, _r in pads:
                if x - w / 2 < x1 + SEP and x0 - SEP < x + w / 2 and y - h / 2 < y1 + SEP and y0 - SEP < y + h / 2:
                    return False
        for o in zonas[k + 1:]:
            if x0 < o[2] + SEP and o[0] < x1 + SEP and y0 < o[3] + SEP and o[1] < y1 + SEP:
                return False
    cajas = {ref: caja(v) for ref, v in lista}
    for i, (a, _) in enumerate(lista):
        for b, _ in lista[i + 1:]:
            p, q = cajas[a], cajas[b]
            if p[0] < q[2] + 0.5 and q[0] < p[2] + 0.5 and p[1] < q[3] + 0.5 and q[1] < p[3] + 0.5:
                return False
    return True


ANCHOS = {r: POTENCIA for r in ('VIN', 'VFUS', 'VPROT', 'GND_MAQ', '+5V', 'GND')}


def ancho_de(red):
    return ANCHOS.get(red, SENAL)


PUENTE_PAD, PUENTE_TALADRO = 2.4, 1.0   # los dos agujeros de cada puente de alambre
PUENTE_COSTO = 500                      # cuanto más alto, menos puentes

# ====================================================================== ruteo en rejilla (una cara)
G = 0.2
NX, NY = int(round(ANCHO / G)) + 1, int(round(ALTO / G)) + 1
HISTORIA = (ctypes.c_double * (NX * NY))()


def dist_pad(px, py, x, y, w, h):
    """Distancia de un punto al pad ovalado."""
    r = min(w, h) / 2
    dx = max(abs(px - x) - (w / 2 - r), 0)
    dy = max(abs(py - y) - (h / 2 - r), 0)
    return math.hypot(dx, dy) - r


def celdas_en(x, y, rx, ry):
    for i in range(max(0, int((x - rx) / G)), min(NX, int((x + rx) / G) + 2)):
        for j in range(max(0, int((y - ry) / G)), min(NY, int((y + ry) / G) + 2)):
            yield i, j, i * G, j * G


def compilar():
    """La búsqueda de caminos está en buscar.c (necesita las herramientas de Xcode)."""
    global _LIB
    if _LIB is None:
        lib = os.path.join(tempfile.mkdtemp(), 'buscar.dylib')
        subprocess.run(['cc', '-O3', '-shared', '-arch', platform.machine(), '-o', lib, os.path.join(AQUI, 'buscar.c')],
                       check=True)
        _LIB = ctypes.CDLL(lib)
    return _LIB


_LIB = None


def buscar(lib, origen, metas, mal, estorbo, presion, sin_puente, estorbo_puente, tapado):
    total = NX * NY
    marca = (ctypes.c_ubyte * total)()
    for m in metas:
        marca[m] = 1
    camino = (ctypes.c_int * (total * 2))()
    n = lib.buscar(NX, NY, (ctypes.c_int * len(origen))(*sorted(origen)), len(origen), marca,
                   (ctypes.c_ubyte * total).from_buffer(mal), estorbo, HISTORIA, ctypes.c_double(presion),
                   (ctypes.c_ubyte * total).from_buffer(sin_puente), estorbo_puente, ctypes.c_double(PUENTE_COSTO),
                   25, 125, (ctypes.c_ubyte * total).from_buffer(tapado), camino)   # puentes de 5 a 25 mm
    return camino[:n][::-1] if n else None


def celda(x, y):
    return (int(round(x / G)), int(round(y / G)))


def plano(x, y):
    i, j = celda(x, y)
    return i * NY + j


def fijas(red):
    """Lo que nunca se puede pisar: bordes y pads de otras redes."""
    mal = bytearray(NX * NY)
    medio = ancho_de(red) / 2
    borde = BORDE + medio
    for i in range(NX):
        for j in range(NY):
            if not (borde <= i * G <= ANCHO - borde and borde <= j * G <= ALTO - borde):
                mal[i * NY + j] = 1
    margen = SEP + medio + 0.02
    for _, _, pads, (w, h, _d), _ in PIEZAS.values():
        for _, px, py, r in pads:
            if r == red:
                continue
            for i, j, x, y in celdas_en(px, py, w / 2 + margen, h / 2 + margen):
                if dist_pad(x, y, px, py, w, h) < margen:
                    mal[i * NY + j] = 1
    vetar_grabados(mal, margen)
    return mal


def vetar_grabados(mal, margen):
    for x0, y0, x1, y1 in ZONAS.values():
        for i in range(max(0, int((x0 - margen) / G)), min(NX, int((x1 + margen) / G) + 2)):
            for j in range(max(0, int((y0 - margen) / G)), min(NY, int((y1 + margen) / G) + 2)):
                x, y = i * G, j * G
                if x0 - margen < x < x1 + margen and y0 - margen < y < y1 + margen:
                    mal[i * NY + j] = 1


# Piezas pegadas a la placa. El ESP32 y el MP1584 van elevados sobre pines: debajo sí cabe un puente,
# pero no puede cruzar sus tiras de pines (el plástico va pegado a la placa).
TIRAS = {'U1': [range(0, 9), range(9, 18)], 'A1': [(0, 1), (2, 3), (4, 5), (6, 7)]}   # pads de cada tira
AL_RAS = ('J1', 'J2', 'F1', 'D1', 'R1', 'R2', 'U2', 'U3')


def tapadas(holgura):
    """Celdas ocupadas (o a menos de `holgura`) por el cuerpo o los pads de una pieza al ras."""
    mal = bytearray(NX * NY)
    cajas = []
    for ref in AL_RAS:
        _, _, pads, (w, h, _d), (x0, y0, x1, y1) = PIEZAS[ref]
        cajas.append((min([x0] + [x - w / 2 for _, x, _y, _r in pads]), min([y0] + [y - h / 2 for _, _x, y, _r in pads]),
                      max([x1] + [x + w / 2 for _, x, _y, _r in pads]), max([y1] + [y + h / 2 for _, _x, y, _r in pads])))
    for ref, tiras in TIRAS.items():
        pads = PIEZAS[ref][2]
        for tira in tiras:                                   # el plástico mide 2.54 de ancho
            xs, ys = [pads[i][1] for i in tira], [pads[i][2] for i in tira]
            cajas.append((min(xs) - 1.27, min(ys) - 1.27, max(xs) + 1.27, max(ys) + 1.27))
    for x0, y0, x1, y1 in cajas:
        x0, y0, x1, y1 = x0 - holgura, y0 - holgura, x1 + holgura, y1 + holgura
        for i in range(max(0, int(x0 / G)), min(NX, int(x1 / G) + 2)):
            for j in range(max(0, int(y0 / G)), min(NY, int(y1 / G) + 2)):
                if x0 <= i * G <= x1 and y0 <= j * G <= y1:
                    mal[i * NY + j] = 1
    return mal


def sin_puentes():
    """Donde no puede ir un agujero de puente: pegado a un borde, a una esquina o a cualquier pad."""
    medio = PUENTE_PAD / 2
    mal = bytearray(NX * NY)
    for i in range(NX):
        for j in range(NY):
            x, y = i * G, j * G
            if not (BORDE + medio <= x <= ANCHO - BORDE - medio and BORDE + medio <= y <= ALTO - BORDE - medio):
                mal[i * NY + j] = 1
            elif (x < ESQUINA + medio or x > ANCHO - ESQUINA - medio) and (y < ESQUINA + medio or y > ALTO - ESQUINA - medio):
                mal[i * NY + j] = 1
    margen = SEP + medio
    for _, _, pads, (w, h, _d), _ in PIEZAS.values():
        for _, px, py, _r in pads:
            for i, j, x, y in celdas_en(px, py, w / 2 + margen, h / 2 + margen):
                if dist_pad(x, y, px, py, w, h) < margen:
                    mal[i * NY + j] = 1
    vetar_grabados(mal, margen)
    return mal


def puentes_de(caminos):
    return [(a, b) for camino in caminos for a, b in zip(camino, camino[1:])
            if max(abs(a // NY - b // NY), abs(a % NY - b % NY)) > 1]


def halo(caminos, radio):
    n = int(radio / G) + 1
    disco = [(a, b) for a in range(-n, n + 1) for b in range(-n, n + 1) if math.hypot(a, b) * G < radio]
    celdas = set()
    for camino in caminos:
        for c in camino:
            i, j = divmod(c, NY)
            for a, b in disco:
                if 0 <= i + a < NX and 0 <= j + b < NY:
                    celdas.add((i + a) * NY + j + b)
    return celdas


def rutear(vueltas=80, callado=False):
    for i in range(NX * NY):
        HISTORIA[i] = 0
    anchos = (SENAL, POTENCIA, PUENTE_PAD)
    prohibido_puente = sin_puentes()
    tapado = tapadas(0.55)                       # el alambre mide 0.5 de radio
    for c, t in enumerate(tapadas(PUENTE_PAD / 2)):
        if t:
            prohibido_puente[c] = 1
    lib = compilar()
    mal = {r: fijas(r) for r in REDES}
    ocupado = {w: (ctypes.c_int * (NX * NY))() for w in anchos}   # cuántas redes estorban a una pista de ancho w
    rutas, halos = {}, {}
    orden = sorted(REDES, key=lambda r: -max(math.dist(a, b) for a in REDES[r] for b in REDES[r]))
    presion = 0.5
    for vuelta in range(vueltas):
        for red in orden:
            for w, h in halos.pop(red, {}).items():
                for c in h:
                    ocupado[w][c] -= 1
            puntos = REDES[red]
            arbol, falta, caminos = {plano(*puntos[0])}, {plano(*p) for p in puntos[1:]}, []
            while falta:
                camino = buscar(lib, arbol, falta, mal[red], ocupado[ancho_de(red)], presion,
                                prohibido_puente, ocupado[PUENTE_PAD], tapado)
                if camino is None:
                    raise SystemExit('la red %s no tiene paso ni estando sola' % red)
                falta.discard(camino[-1])
                arbol.update(camino)
                caminos.append(camino)
            rutas[red] = caminos
            extremos = [[c] for par in puentes_de(caminos) for c in par]
            halos[red] = {w: halo(caminos, SEP + 0.02 + (w + ancho_de(red)) / 2)
                          | halo(extremos, SEP + 0.02 + (w + PUENTE_PAD) / 2) for w in anchos}
            for w, h in halos[red].items():
                for c in h:
                    ocupado[w][c] += 1
        choques = {}
        for red, caminos in rutas.items():
            propio = halos[red][ancho_de(red)]
            for camino in caminos:
                for c in camino:
                    if ocupado[ancho_de(red)][c] - (c in propio) > 0:
                        choques.setdefault(red, []).append(c)
            propio = halos[red][PUENTE_PAD]
            for c in (c for par in puentes_de(caminos) for c in par):
                if ocupado[PUENTE_PAD][c] - (c in propio) > 0:
                    choques.setdefault(red, []).append(c)
        if not callado:
            print('vuelta', vuelta + 1, 'choques:', {r: len(v) for r, v in choques.items()} or 'ninguno', flush=True)
        if not choques:
            return {r: [[divmod(c, NY) for c in camino] for camino in cs] for r, cs in rutas.items()}
        for v in choques.values():
            for c in v:
                HISTORIA[c] += 0.4
        presion *= 1.35
    for red, v in choques.items():
        print(red, 'choca cerca de', sorted({(round(c // NY * G), round(c % NY * G)) for c in v})[:12])
    raise SystemExit('no se pudo rutear: mueve piezas')


# ====================================================================== KiCad
def mm(v):
    return pcbnew.FromMM(float(v))


def V(x, y):
    """De coordenadas de placa (abajo-izquierda) a las de KiCad."""
    return pcbnew.VECTOR2I(mm(100 + x), mm(100 + ALTO - y))


def uid(*partes):
    return str(uuid.uuid5(uuid.NAMESPACE_URL, 'chidopago-pcb/' + '/'.join(partes)))


def linea(padre, a, b, capa, grueso=0.15):
    s = pcbnew.PCB_SHAPE(padre, pcbnew.SHAPE_T_SEGMENT)
    s.SetStart(a)
    s.SetEnd(b)
    s.SetLayer(capa)
    s.SetWidth(mm(grueso))
    padre.Add(s)


def rect(padre, x0, y0, x1, y1, capa, grueso=0.15):
    e = [(x0, y0), (x1, y0), (x1, y1), (x0, y1)]
    for a, b in zip(e, e[1:] + e[:1]):
        linea(padre, V(*a), V(*b), capa, grueso)


def contorno(placa):
    """Borde de la placa con las esquinas redondeadas."""
    r, w, h = RADIO, ANCHO, ALTO
    for a, b in [((r, 0), (w - r, 0)), ((w, r), (w, h - r)), ((w - r, h), (r, h)), ((0, h - r), (0, r))]:
        linea(placa, V(*a), V(*b), pcbnew.Edge_Cuts, 0.1)
    k = r * (1 - math.cos(math.pi / 4))
    for a, m, b in [((w - r, 0), (w - k, k), (w, r)), ((w, h - r), (w - k, h - k), (w - r, h)),
                    ((r, h), (k, h - k), (0, h - r)), ((0, r), (k, k), (r, 0))]:
        s = pcbnew.PCB_SHAPE(placa, pcbnew.SHAPE_T_ARC)
        s.SetArcGeometry(V(*a), V(*m), V(*b))
        s.SetLayer(pcbnew.Edge_Cuts)
        s.SetWidth(mm(0.1))
        placa.Add(s)


def texto(placa, s, x, y, capa, alto=1.0, giro=0, espejo=False):
    t = pcbnew.PCB_TEXT(placa)
    t.SetText(s)
    t.SetPosition(V(x, y))
    t.SetLayer(capa)
    t.SetTextSize(pcbnew.VECTOR2I(mm(alto), mm(alto)))
    t.SetTextThickness(mm(alto * 0.15))
    t.SetTextAngle(pcbnew.EDA_ANGLE(giro, pcbnew.DEGREES_T))
    t.SetMirrored(espejo)
    placa.Add(t)


def modelo(fp, nombre, cajas, origen):
    modelos3d.escribir(os.path.join(AQUI, '3d'), nombre, cajas, origen)
    m = pcbnew.FP_3DMODEL()
    m.m_Filename = '${KIPRJMOD}/3d/%s.wrl' % nombre
    fp.Add3DModel(m)


def crear_placa(rutas):
    archivo = os.path.join(AQUI, NOMBRE + '.kicad_pcb')
    placa = pcbnew.NewBoard(archivo)
    redes = {}
    for nombre in sorted(REDES):
        redes[nombre] = pcbnew.NETINFO_ITEM(placa, nombre)
        placa.Add(redes[nombre])

    biblioteca = os.path.join(AQUI, NOMBRE + '.pretty')
    os.makedirs(biblioteca, exist_ok=True)
    plug = pcbnew.PCB_IO_MGR.FindPlugin(pcbnew.PCB_IO_MGR.KICAD_SEXP)
    cajas = modelos3d.solidos(sys.modules[__name__])

    for ref, (valor, huella, pads, (w, h, taladro), cuerpo) in PIEZAS.items():
        fp = pcbnew.FOOTPRINT(placa)
        fp.SetFPID(pcbnew.LIB_ID(NOMBRE, huella))
        fp.SetReference(ref)
        fp.SetValue(valor)
        origen = pads[0]
        fp.SetPosition(V(origen[1], origen[2]))
        fp.SetAttributes(pcbnew.FP_THROUGH_HOLE)
        placa.Add(fp)
        for num, x, y, red in pads:
            p = pcbnew.PAD(fp)
            p.SetNumber(num)
            p.SetAttribute(pcbnew.PAD_ATTRIB_PTH)
            p.SetShape(pcbnew.PAD_SHAPE_CIRCLE if w == h else pcbnew.PAD_SHAPE_OVAL)
            p.SetSize(pcbnew.VECTOR2I(mm(w), mm(h)))
            p.SetDrillSize(pcbnew.VECTOR2I(mm(taladro), mm(taladro)))
            p.SetLayerSet(pcbnew.PAD.PTHMask())
            p.SetPosition(V(x, y))
            if red:
                p.SetNet(redes[red])
            fp.Add(p)
        rect(fp, *cuerpo, pcbnew.F_Fab, 0.1)
        modelo(fp, huella, cajas[ref], (origen[1], origen[2]))
        fp.Reference().SetVisible(False)
        fp.Value().SetVisible(False)
        fp.Reference().SetPosition(V((cuerpo[0] + cuerpo[2]) / 2, (cuerpo[1] + cuerpo[3]) / 2))
        fp.Reference().SetLayer(pcbnew.F_Fab)
        fp.SetPath(pcbnew.KIID_PATH('/' + uid('sym', ref)))
        plug.FootprintSave(biblioteca, fp)

    contorno(placa)

    def pista(red, a, b, capa, ancho):
        t = pcbnew.PCB_TRACK(placa)
        t.SetStart(V(*a))
        t.SetEnd(V(*b))
        t.SetWidth(mm(ancho))
        t.SetLayer(capa)
        t.SetNet(redes[red])
        placa.Add(t)

    puentes = []
    for red, caminos in rutas.items():
        for camino in caminos:
            tramos, actual = [], [camino[0]]
            for a, b in zip(camino, camino[1:]):
                if max(abs(a[0] - b[0]), abs(a[1] - b[1])) > 1:
                    puentes.append((red, (a[0] * G, a[1] * G), (b[0] * G, b[1] * G)))
                    tramos.append(actual)
                    actual = []
                actual.append(b)
            tramos.append(actual)
            for tramo in tramos:
                if len(tramo) < 2:
                    continue
                puntos = [tramo[0]]
                for a, b, c in zip(tramo, tramo[1:], tramo[2:]):
                    if (b[0] - a[0], b[1] - a[1]) != (c[0] - b[0], c[1] - b[1]):
                        puntos.append(b)
                puntos.append(tramo[-1])
                coords = [(i * G, j * G) for i, j in puntos]
                for a, b in zip(coords, coords[1:]):
                    pista(red, a, b, pcbnew.B_Cu, ancho_de(red))
                # remate corto (dentro del pad) hasta su centro exacto
                for k in (0, len(coords) - 1):
                    for p in REDES[red]:
                        if celda(*p) == puntos[k] and math.dist(p, coords[k]) > 1e-3:
                            pista(red, coords[k], p, pcbnew.B_Cu, ancho_de(red))

    # Puentes de alambre: dos agujeros con el mismo número = unidos por el alambre
    for n, (red, a, b) in enumerate(puentes, 1):
        ref = 'P%d' % n
        fp = pcbnew.FOOTPRINT(placa)
        fp.SetFPID(pcbnew.LIB_ID(NOMBRE, 'Puente_%s' % ref))
        fp.SetReference(ref)
        fp.SetValue('Puente de alambre')
        fp.SetPosition(V(*a))
        fp.SetAttributes(pcbnew.FP_THROUGH_HOLE)
        fp.SetDuplicatePadNumbersAreJumpers(True)
        placa.Add(fp)
        for p in (a, b):
            pad = pcbnew.PAD(fp)
            pad.SetNumber('1')
            pad.SetAttribute(pcbnew.PAD_ATTRIB_PTH)
            pad.SetShape(pcbnew.PAD_SHAPE_CIRCLE)
            pad.SetSize(pcbnew.VECTOR2I(mm(PUENTE_PAD), mm(PUENTE_PAD)))
            pad.SetDrillSize(pcbnew.VECTOR2I(mm(PUENTE_TALADRO), mm(PUENTE_TALADRO)))
            pad.SetLayerSet(pcbnew.PAD.PTHMask())
            pad.SetPosition(V(*p))
            pad.SetNet(redes[red])
            fp.Add(pad)
        linea(fp, V(*a), V(*b), pcbnew.F_Fab, 0.5)
        modelo(fp, 'Puente_%s' % ref, modelos3d.puente(a, b), a)
        fp.Reference().SetLayer(pcbnew.F_Fab)
        fp.Reference().SetPosition(V((a[0] + b[0]) / 2 + 1.2, (a[1] + b[1]) / 2 + 1.2))
        fp.Value().SetVisible(False)
        fp.SetPath(pcbnew.KIID_PATH('/' + uid('sym', ref)))
        plug.FootprintSave(biblioteca, fp)
        print('puente %-3s %-10s %.1f mm' % (ref, red, math.dist(a, b)))
    print('puentes en total:', len(puentes))

    # Guía de montaje (capa de dibujo F.Fab: se imprime en papel, no se fresa)
    F = pcbnew.F_Fab
    for ref, (_, _, pads, _, c) in PIEZAS.items():
        nombre = {'U1': 'ESP32-S3  < USB', 'A1': 'MP1584', 'U2': '4N25 NA', 'U3': '4N25 NC', 'R1': '330 NA',
                  'R2': '330 NC', 'F1': 'PTC', 'D1': '1N5819'}.get(ref)
        if nombre:
            texto(placa, nombre, (c[0] + c[2]) / 2, (c[1] + c[3]) / 2, F, 0.8)
        if ref == 'A1':
            for (_, x, y, red), s in list(zip(pads, ['IN+', '', 'IN-', '', 'OUT+', '', 'OUT-', '']))[::2]:
                texto(placa, s, x, y, F, 0.7)
        if ref == 'J2':
            for (_, x, y, _r), s in zip(pads, ['RES', 'DC', 'CS', 'SDA', 'SCL', 'VCC', 'GND', 'BL']):
                texto(placa, s, x + 3.0, y, F, 0.8)
        if ref == 'J1':
            for (_, x, y, _r), s in zip(pads, ['+12V', 'GND', 'MAQ', 'MON']):
                texto(placa, s, x, y + 5, F, 0.9)
        if ref in ('U2', 'U3'):                       # el punto de la pieza va junto a este "1"
            _, x, y, _r = pads[0]
            dx, dy = (c[0] + c[2]) / 2 - x, (c[1] + c[3]) / 2 - y
            if abs(dx) > abs(dy):
                texto(placa, '*1', x + math.copysign(2.3, dx), y, F, 0.9)
            else:
                texto(placa, '*1', x, y + math.copysign(2.3, dy), F, 0.9)
        if ref == 'D1':
            _, x, y, _r = pads[0]
            texto(placa, 'raya', x, y + 2, F, 0.7)

    grabar(placa)
    pcbnew.SaveBoard(archivo, placa)
    return puentes


def grabar(placa):
    """Logo en el cobre de abajo, en espejo para verse bien por ese lado."""
    def poli(puntos):
        ps = pcbnew.SHAPE_POLY_SET()
        ps.NewOutline()
        for x, y in puntos:
            ps.Append(mm(x), mm(y))
        return ps

    def circulo(c, radio):
        return poli([(c[0] + radio * math.cos(a * math.pi / 24), c[1] + radio * math.sin(a * math.pi / 24))
                     for a in range(48)])

    def trazo(puntos, grueso):
        total = pcbnew.SHAPE_POLY_SET()
        for a, b in zip(puntos, puntos[1:]):
            d = math.dist(a, b)
            nx, ny = -(b[1] - a[1]) / d * grueso / 2, (b[0] - a[0]) / d * grueso / 2
            for parte in (circulo(a, grueso / 2), circulo(b, grueso / 2),
                          poli([(a[0] + nx, a[1] + ny), (b[0] + nx, b[1] + ny), (b[0] - nx, b[1] - ny), (a[0] - nx, a[1] - ny)])):
                total.BooleanAdd(parte)
        return total

    # coordenadas del dibujo original (diseno/modulo/Icono), y hacia abajo
    def bezier(p0, p1, p2, p3):
        return [tuple((1 - t) ** 3 * p0[k] + 3 * (1 - t) ** 2 * t * p1[k] + 3 * (1 - t) * t ** 2 * p2[k] + t ** 3 * p3[k]
                      for k in (0, 1)) for t in (i / 20 for i in range(21))]

    x0, y0, x1, y1 = ZONAS['LOGO']
    cx, cy = (x0 + x1) / 2, (y0 + y1) / 2
    e = (y1 - y0) / 88.0                       # el dibujo ocupa x 34..103, y 18..103

    def L(p):                                  # a coordenadas de KiCad, en espejo
        v = V(cx - (p[0] - 68.5) * e, cy - (p[1] - 60.5) * e)
        return (pcbnew.ToMM(v.x), pcbnew.ToMM(v.y))

    gota = bezier((56, 18), (69, 33.5), (78, 46), (78, 58.5))
    gota += [(56 + 22 * math.cos(a), 58.5 + 22 * math.sin(a)) for a in (math.pi * i / 36 for i in range(1, 36))]
    gota += bezier((34, 58.5), (34, 46), (43, 33.5), (56, 18))[:-1]
    forma = poli([L(p) for p in gota])
    forma.BooleanSubtract(trazo([L(p) for p in ((45.5, 60.5), (53, 68), (67, 53))], 6.5 * e))
    moneda = circulo(L((86, 86)), 17 * e)
    ese = [(91, 80), (86, 78.5), (81.5, 81), (82.5, 85), (89.5, 87), (90.5, 91), (86, 93.5), (81, 92)]
    peso = trazo([L(p) for p in ese], 3.6 * e)
    peso.BooleanAdd(trazo([L((86, 74.5)), L((86, 97.5))], 3.6 * e))
    moneda.BooleanSubtract(peso)
    for ps in (forma, moneda):
        ps.Fracture()
        for i in range(ps.OutlineCount()):       # KiCad solo dibuja un contorno por figura
            una = pcbnew.SHAPE_POLY_SET()
            una.AddOutline(ps.COutline(i))
            s = pcbnew.PCB_SHAPE(placa, pcbnew.SHAPE_T_POLY)
            s.SetPolyShape(una)
            s.SetFilled(True)
            s.SetWidth(0)
            s.SetLayer(pcbnew.B_Cu)
            placa.Add(s)


# ====================================================================== esquema
def esquema(puentes):
    """Cada pieza es una caja con sus pines y una etiqueta por red (sin cables largos)."""
    nombres = {
        'U1': ['TX', 'RX', 'GP1', 'GP2', 'GP3', 'GP4', 'GP5', 'GP6', 'GP7',
               '5V', 'GND', '3V3', 'GP13', 'GP12', 'GP11', 'GP10', 'GP9', 'GP8'],
        'J1': ['+12V/24V', 'GND maquina', 'Senal maquina', 'Senal monedero'],
        'J2': ['RES', 'DC', 'CS', 'SDA', 'SCL', 'VCC', 'GND', 'BL'],
        'U2': ['A', 'K', 'NC', 'E', 'C', 'B'], 'U3': ['A', 'K', 'NC', 'E', 'C', 'B'],
        'D1': ['K', 'A'], 'A1': ['IN+', 'IN+', 'IN-', 'IN-', 'OUT+', 'OUT+', 'OUT-', 'OUT-'],
    }
    lugar = {'J1': (40, 45), 'F1': (40, 75), 'D1': (40, 95), 'A1': (40, 120), 'U1': (130, 70), 'J2': (215, 55),
             'R1': (130, 135), 'R2': (130, 155), 'U2': (215, 105), 'U3': (215, 140)}
    P = 2.54

    def q(s):
        return json.dumps(s)

    def efecto(extra=''):
        return '(effects (font (size 1.27 1.27))%s)' % extra

    simbolos, instancias = [], []
    raiz = uid('hoja')
    piezas = dict(PIEZAS)
    for n, (red, a, b) in enumerate(puentes, 1):
        piezas['P%d' % n] = ('Puente de alambre', 'Puente_P%d' % n, [('1', a[0], a[1], red)], None, None)
        lugar['P%d' % n] = (95, 40 + 12 * n)
    for ref, (valor, huella, pads, _, _) in piezas.items():
        n = len(pads)
        etiquetas = nombres.get(ref, [str(i + 1) for i in range(n)])
        alto = P * (n - 1)
        y_pin = [alto / 2 - P * i for i in range(n)]
        pines = ''.join(
            '(pin passive line (at -12.7 %g 0) (length 2.54) (name %s %s) (number "%d" %s))'
            % (y, q(etiquetas[i]), efecto(), i + 1, efecto()) for i, y in enumerate(y_pin))
        simbolos.append(
            '(symbol "chidopago:%s" (pin_names (offset 1.016)) (in_bom yes) (on_board yes)'
            '(property "Reference" %s (at 0 0 0) %s)(property "Value" %s (at 0 0 0) %s)'
            '(symbol "%s_1_1" (rectangle (start -10.16 %g) (end 10.16 %g) (stroke (width 0.254) (type default)) (fill (type background)))%s))'
            % (ref, q(ref), efecto(), q(valor), efecto(), ref, alto / 2 + P, -alto / 2 - P, pines))
        # centro redondeado a la rejilla de 1.27
        cx, cy = (round(v / 1.27) * 1.27 for v in lugar[ref])
        if n % 2 == 0:
            cy += 1.27
        instancias.append(
            '(symbol (lib_id "chidopago:%s") (at %.2f %.2f 0) (unit 1) (in_bom yes) (on_board yes) (dnp no) (uuid "%s")'
            '(property "Reference" %s (at %.2f %.2f 0) %s)(property "Value" %s (at %.2f %.2f 0) %s)'
            '(property "Footprint" "chidopago:%s" (at %.2f %.2f 0) %s)'
            '(instances (project "chidopago" (path "/%s" (reference %s) (unit 1)))))'
            % (ref, cx, cy, uid('sym', ref), q(ref), cx, cy - alto / 2 - 6.35, efecto(), q(valor), cx, cy + alto / 2 + 5.08,
               efecto(), huella, cx, cy, efecto(' hide'), raiz, q(ref)))
        for (num, _, _, red), y in zip(pads, y_pin):
            x, y = cx - 12.7, cy - y
            if red:
                instancias.append('(global_label %s (shape passive) (at %.2f %.2f 180) %s (uuid "%s"))'
                                  % (q(red), x, y, efecto(' (justify right)'), uid('lab', ref, num)))
            else:
                instancias.append('(no_connect (at %.2f %.2f) (uuid "%s"))' % (x, y, uid('nc', ref, num)))

    with open(os.path.join(AQUI, NOMBRE + '.kicad_sch'), 'w') as f:
        f.write('(kicad_sch (version 20231120) (generator "generar_py") (uuid "%s") (paper "A4")\n'
                '(title_block (title "ChidoPago - modulo") (rev "1"))\n(lib_symbols\n%s)\n%s\n'
                '(sheet_instances (path "/" (page "1"))))\n' % (raiz, '\n'.join(simbolos), '\n'.join(instancias)))
    with open(os.path.join(AQUI, NOMBRE + '.kicad_sym'), 'w') as f:
        f.write('(kicad_symbol_lib (version 20231120) (generator "generar_py")\n%s)\n'
                % '\n'.join(s.replace('(symbol "chidopago:', '(symbol "', 1) for s in simbolos))
    for tabla, tipo, ruta in [('sym-lib-table', 'sym_lib_table', NOMBRE + '.kicad_sym'),
                              ('fp-lib-table', 'fp_lib_table', NOMBRE + '.pretty')]:
        with open(os.path.join(AQUI, tabla), 'w') as f:
            f.write('(%s (version 7)\n (lib (name "chidopago")(type "KiCad")(uri "${KIPRJMOD}/%s")(options "")(descr "")))\n'
                    % (tipo, ruta))


def proyecto():
    """Reglas de fresado en el proyecto, para que KiCad las respete si editas a mano."""
    def clase(nombre, ancho, prioridad):
        return {'name': nombre, 'clearance': SEP, 'track_width': ancho, 'via_diameter': 2.4, 'via_drill': 1.0,
                'priority': prioridad}
    datos = {
        'meta': {'filename': NOMBRE + '.kicad_pro', 'version': 1},
        'board': {'design_settings': {'rules': {'min_clearance': SEP, 'min_track_width': SENAL,
                                                'min_copper_edge_clearance': BORDE, 'min_through_hole_diameter': 0.8},
                                      'track_widths': [0.0, SENAL, POTENCIA]}},
        'net_settings': {'classes': [clase('Default', SENAL, 2147483647), clase('Potencia', POTENCIA, 0)],
                         'meta': {'version': 3},
                         'netclass_patterns': [{'netclass': 'Potencia', 'pattern': r} for r in ANCHOS]},
    }
    with open(os.path.join(AQUI, NOMBRE + '.kicad_pro'), 'w') as f:
        json.dump(datos, f, indent=2)


if __name__ == '__main__':
    colocar()
    assert valida(), 'la colocación no cabe'
    puentes = crear_placa(rutear())
    esquema(puentes)
    modelos3d.revisar(sys.modules[__name__], puentes)
    proyecto()
    print('listo:', AQUI)
