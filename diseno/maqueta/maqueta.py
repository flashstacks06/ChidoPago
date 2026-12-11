# Maqueta de máquina de agua para ChidoPago: fachada compacta para grabar de frente. Medidas en mm.
# Cambia las MEDIDAS y vuelve a ejecutar:
#   python3 maqueta.py     -> laser/ (SVG y DXF) y arte/arte_frontal.svg
#   desde Fusion           -> además crea un diseño nuevo en 3D, lo revisa y exporta stl/
#
# Ejes: x = derecha, y = altura desde la mesa, z = hacia atrás (z = 0 es la cara de fuera de la fachada).
import math
import os

CARPETA = globals().get('CARPETA') or os.path.dirname(os.path.abspath(__file__))

T = 2.5                       # grosor del MDF (el proveedor solo tiene 2.5 mm)
F = 2 * T                     # la fachada es doble (dos capas pegadas): delgada sola se pandea
W, H = 260.0, 380.0           # fachada: ancho y alto total
BASE_Z0, BASE_Z1 = -80.0, 120.0   # la base sale 8 cm al frente (vaso) y 12 cm atrás
SOPORTE_Z, SOPORTE_Y = 110.0, 200.0
SOPORTE_X = W / 2 - 12.0      # centro de cada soporte trasero

BOTON_D = 28.0                # botón de maquinita: MIDE la rosca
BOTONES = [(-23.0, 215.0), (19.0, 215.0)]   # garrafón $15, medio $8
BOTON_LADO = (55.0, 100.0)    # (z, y) en el soporte derecho: moneda simulada
FILA_Y = 250.0                # centro del monedero y del módulo
MONEDERO_X, PANTALLA_X, MODULO_X = -82.0, -2.0, 80.0
PANTALLA_Y = 280.0            # centro del área visible
# Monedero SR-1213 (unimoneda, 12 V). Del plano del vendedor: frente 64 x 130 y 143 de fondo total (incluye
# la copa de devolución, que sale ~20 al frente). Tornillos (4 agujeros cuadrados en las esquinas) y cuerpo
# estimados de la foto: MÍDELOS antes de cortar.
MON_FRENTE = (64.0, 130.0)
MON_FONDO = 120.0              # cuerpo detrás de la fachada: 143 - placa - copa
MON_CUERPO = (38.0, 120.0)     # parte que pasa por el hueco (ancho x alto), estimada
MON_TORNILLOS = [(sx * 25.0, sy * 58.0) for sx in (-1, 1) for sy in (-1, 1)]
# Cruz: brazo alto para el cuerpo y brazo ancho entre las filas de tornillos. El frente la tapa.
# PRUÉBALA con plantilla_monedero.pdf.
MON_HUECO = [(40.0, 124.0), (58.0, 104.0)]   # deja ~3 mm de MDF junto a cada tornillo
CANO_Y, LED = 150.0, (0.0, 172.0)

# Pantalla 2.4" ST7789V
PCB_W, PCB_H, PCB_T = 47.0, 71.0, 1.6
LCD_T = 3.0
AG_DX, AG_DY = 38.5, 66.0
AA_W, AA_H, AA_DY = 37.6, 49.4, 2.9
VENTANA = (AA_W + 1.4, AA_H + 1.4)

# Módulo ChidoPago (diseno/carcasa)
MOD_W, MOD_H, MOD_D = 72.0, 132.0, 38.0
MOD_TORNILLOS = [(sx * 22.0, y) for sx in (-1, 1) for y in (-52.0, 45.0)]
MOD_CABLE = (0.0, -55.0, 12.0)
# Case real (diseno/carcasa/carcasa.py): tapa de 3, frente de 35 de fondo, ventana centrada 12.9 arriba del centro
CASE_TAPA, CASE_FONDO = 3.0, 35.0
CASE_VENTANA_DY = 12.9            # PCB_CY + AA_DY de carcasa.py
CASE_PANTALLA = (37.4, 49.7)      # área visible de la pantalla

MANGUERA_D = 8.2              # diámetro exterior de la manguera


class Panel:
    """Pieza plana. eje = dirección del grosor; (u, v) son las otras dos, en orden x, y, z."""

    def __init__(self, nombre, eje, desde, u0, u1, v0, v1, grosor=T):
        self.nombre, self.eje, self.desde, self.grosor = nombre, eje, desde, grosor
        self.mas = [(u0, v0, u1, v1)]
        self.menos = []     # rectángulos (u0, v0, u1, v1)
        self.circulos = []  # (u, v, diámetro)
        self.diagonal = None  # ((u1, v1), (u2, v2)): se quita lo que queda arriba a la derecha

    def rect(self, u, v, w, h):
        self.menos.append((u - w / 2, v - h / 2, u + w / 2, v + h / 2))

    def pestana(self, u0, v0, u1, v1):
        self.mas.append((u0, v0, u1, v1))

    def circulo(self, u, v, d):
        self.circulos.append((u, v, d))

    def contornos(self):
        """Lazos del borde de (unión de `mas`) menos (unión de `menos`)."""
        us = sorted({round(c, 4) for r in self.mas + self.menos for c in (r[0], r[2])})
        vs = sorted({round(c, 4) for r in self.mas + self.menos for c in (r[1], r[3])})

        def dentro(i, j):
            if not (0 <= i < len(us) - 1 and 0 <= j < len(vs) - 1):
                return False
            u, v = (us[i] + us[i + 1]) / 2, (vs[j] + vs[j + 1]) / 2
            en = lambda r: r[0] < u < r[2] and r[1] < v < r[3]
            return any(map(en, self.mas)) and not any(map(en, self.menos))

        aristas = {}
        for i in range(len(us) - 1):
            for j in range(len(vs) - 1):
                if not dentro(i, j):
                    continue
                for vecino, a, b in (((i, j - 1), (i, j), (i + 1, j)), ((i + 1, j), (i + 1, j), (i + 1, j + 1)),
                                     ((i, j + 1), (i + 1, j + 1), (i, j + 1)), ((i - 1, j), (i, j + 1), (i, j))):
                    if not dentro(*vecino):
                        aristas.setdefault(a, []).append(b)
        lazos = []
        while aristas:
            inicio = next(iter(aristas))
            p, lazo = inicio, [inicio]
            while True:
                q = aristas[p].pop()
                if not aristas[p]:
                    del aristas[p]
                if q == inicio:
                    break
                lazo.append(q)
                p = q
            n = len(lazo)
            esquinas = [lazo[k] for k in range(n)
                        if not (lazo[k - 1][0] == lazo[k][0] == lazo[(k + 1) % n][0]
                                or lazo[k - 1][1] == lazo[k][1] == lazo[(k + 1) % n][1])]
            lazos.append([(us[i], vs[j]) for i, j in esquinas])
        if self.diagonal:
            (a, b), (c, d) = self.diagonal
            for lazo in lazos:
                arriba = max(range(len(lazo)), key=lambda k: (lazo[k][0] + lazo[k][1]))
                corte = [(a, b), (c, d)]
                if lazo[arriba - 1][1] > lazo[arriba][1] - 1e-6 and lazo[arriba - 1][0] < lazo[arriba][0]:
                    corte.reverse()
                lazo[arriba:arriba + 1] = corte
        return lazos


def paneles():
    frente = Panel('fachada', 'z', 0.0, -W / 2, W / 2, T, H)
    base = Panel('base', 'y', 0.0, -W / 2, W / 2, BASE_Z0, BASE_Z1)   # u = x, v = z
    for x in (-75.0, 0.0, 75.0):
        frente.pestana(x - 15, 0, x + 15, T)
        base.rect(x, F / 2, 30.0, F)

    soportes = []
    for nombre, sx in (('soporte_izq', -1), ('soporte_der', 1)):
        x = sx * SOPORTE_X
        p = Panel(nombre, 'x', x - T / 2, F, SOPORTE_Z, T, SOPORTE_Y)   # u = z, v = y
        p.diagonal = ((SOPORTE_Z, 40.0), (30.0, SOPORTE_Y))
        for y in (60.0, 160.0):
            p.pestana(0, y - 12.5, F, y + 12.5)
            frente.rect(x, y, T, 25.0)
        for z in (35.0, 85.0):
            p.pestana(z - 10, 0, z + 10, T)
            base.rect(x, z, T, 20.0)
        soportes.append(p)
    soportes[1].circulo(BOTON_LADO[0], BOTON_LADO[1], BOTON_D)

    for x, y in BOTONES:
        frente.circulo(x, y, BOTON_D)
    for w, h in MON_HUECO:
        frente.rect(MONEDERO_X, FILA_Y, w, h)
    for x, y in MON_TORNILLOS:
        frente.circulo(MONEDERO_X + x, FILA_Y + y, 4.2)
    frente.rect(PANTALLA_X, PANTALLA_Y, *VENTANA)
    for x, y in MOD_TORNILLOS:
        frente.circulo(MODULO_X + x, FILA_Y + y, 3.5)
    frente.circulo(MODULO_X + MOD_CABLE[0], FILA_Y + MOD_CABLE[1], MOD_CABLE[2])
    frente.rect(0, CANO_Y, 14.2, 14.2)           # caño
    frente.circulo(LED[0], LED[1], 5.2)
    refuerzo = Panel('fachada_refuerzo', 'z', T, -W / 2, W / 2, T, H)   # idéntica, pegada atrás
    refuerzo.mas, refuerzo.menos, refuerzo.circulos = frente.mas, frente.menos, frente.circulos
    return [frente, base] + soportes + [refuerzo]


# ---------- ARCHIVOS PARA LÁSER ----------
def acomodar(lista, ancho=600.0, alto=400.0, sep=4.0):
    """Prueba las dos formas de partir el sobrante y varios criterios; se queda con el de menos hojas."""
    return min((_acomodo(lista, ancho, alto, sep, corte, punt) for corte in (0, 1) for punt in (0, 1, 2)), key=len)


def _acomodo(lista, ancho, alto, sep, corte, punt):
    """Acomoda las piezas (girando 90 grados si conviene). Devuelve [[(panel, girado, dx, dy)]]."""
    def caja(p):
        pts = [q for lazo in p.contornos() for q in lazo]
        return min(u for u, _ in pts), min(v for _, v in pts), max(u for u, _ in pts), max(v for _, v in pts)

    hojas, libres = [], []  # libres = (hoja, x, y, w, h)
    for p in sorted(lista, key=lambda p: -(caja(p)[2] - caja(p)[0]) * (caja(p)[3] - caja(p)[1])):
        u0, v0, u1, v1 = caja(p)
        while True:
            opciones = []
            for k, (n, x, y, w, h) in enumerate(libres):
                for girado, a, b in ((False, u1 - u0, v1 - v0), (True, v1 - v0, u1 - u0)):
                    if a + sep <= w and b + sep <= h:
                        opciones.append((n, (min(w - a, h - b), max(w - a, h - b), w * h)[punt], k, girado, a, b))
            if opciones:
                break
            libres.append((len(hojas), sep, sep, ancho - sep, alto - sep))
            hojas.append([])
        n, _, k, girado, a, b = min(opciones)
        _, x, y, w, h = libres.pop(k)
        dx, dy = (x + v1, y - u0) if girado else (x - u0, y - v0)
        hojas[n].append((p, girado, dx, dy))
        a, b = a + sep, b + sep
        if (w - a > h - b) != bool(corte):   # corte guillotina
            libres += [(n, x + a, y, w - a, h), (n, x, y + b, a, h - b)]
        else:
            libres += [(n, x + a, y, w - a, b), (n, x, y + b, w, h - b)]
    return hojas


def poligono(x, y, r, error=0.01):
    """Círculo como polígono cerrado (el lado se separa del círculo como mucho `error` mm). LaserCAD dibujaba los
    CIRCLE del DXF con una línea tangente pegada que no se podía borrar sin borrar el círculo. Se usa en el boceto
    de Fusion y en los DXF de respaldo."""
    n = max(24, math.ceil(math.pi / math.acos(1 - error / r)))
    return [(x + r * math.cos(2 * math.pi * k / n), y + r * math.sin(2 * math.pi * k / n)) for k in range(n)]


def dxf_r12(lazos, circulos):
    """DXF R12 en mm: cada contorno es una POLYLINE cerrada y cada agujero redondo un CIRCLE. Con líneas sueltas,
    LaserCAD unía mal los tramos y dibujaba rayas que no existen."""
    d = ['0', 'SECTION', '2', 'HEADER', '9', '$ACADVER', '1', 'AC1009', '9', '$INSUNITS', '70', '4',
         '9', '$MEASUREMENT', '70', '1', '0', 'ENDSEC', '0', 'SECTION', '2', 'ENTITIES']
    for pts in lazos:
        d += ['0', 'POLYLINE', '8', 'CORTE', '66', '1', '10', '0.0', '20', '0.0', '30', '0.0', '70', '1']
        for x, y in pts:
            d += ['0', 'VERTEX', '8', 'CORTE', '10', '%.3f' % x, '20', '%.3f' % y, '30', '0.0']
        d += ['0', 'SEQEND', '8', 'CORTE']
    for x, y, r in circulos:   # como polígonos: ver poligono()
        d += ['0', 'POLYLINE', '8', 'CORTE', '66', '1', '10', '0.0', '20', '0.0', '30', '0.0', '70', '1']
        for px, py in poligono(x, y, r):
            d += ['0', 'VERTEX', '8', 'CORTE', '10', '%.4f' % px, '20', '%.4f' % py, '30', '0.0']
        d += ['0', 'SEQEND', '8', 'CORTE']
    return '\n'.join(d + ['0', 'ENDSEC', '0', 'EOF']) + '\n'


def escribir_laser():
    carpeta = os.path.join(CARPETA, 'laser')
    os.makedirs(carpeta, exist_ok=True)
    ancho, alto = 600.0, 400.0
    for viejo in os.listdir(carpeta):
        os.remove(os.path.join(carpeta, viejo))
    hojas = acomodar(paneles(), ancho, alto)
    for n, hoja in enumerate(hojas, 1):
        svg = ['<svg xmlns="http://www.w3.org/2000/svg" width="%gmm" height="%gmm" viewBox="0 0 %g %g">'
               % (ancho, alto, ancho, alto), '<g fill="none" stroke="#FF0000" stroke-width="0.1">']
        lazos, circulos = [], []
        for p, girado, dx, dy in hoja:
            def mover(u, v):
                return (dx - v, u + dy) if girado else (u + dx, v + dy)
            for lazo in p.contornos():
                pts = [mover(u, v) for u, v in lazo]
                lazos.append(pts)
                svg.append('<path d="M%s Z"/>' % ' L'.join('%.3f %.3f' % (u, alto - v) for u, v in pts))
            for cu, cv, d in p.circulos:
                u, v = mover(cu, cv)
                circulos.append((u, v, d / 2))
                svg.append('<circle cx="%.3f" cy="%.3f" r="%.3f"/>' % (u, alto - v, d / 2))
        svg.append('</g></svg>')
        with open(os.path.join(carpeta, 'hoja%d.svg' % n), 'w') as f:
            f.write('\n'.join(svg))
        with open(os.path.join(carpeta, 'hoja%d.dxf' % n), 'w') as f:
            f.write(dxf_r12(lazos, circulos))
        print('hoja', n, ', '.join(e[0].nombre for e in hoja))
    escribir_juntas(carpeta)


SEP_JUNTAS = 3.0   # separación entre piezas en todas_las_piezas.dxf


def _ancho_en(lazo, v):
    """Mayor u del contorno a la altura v (corte horizontal del polígono)."""
    us = []
    for (u1, v1), (u2, v2) in zip(lazo, lazo[1:] + lazo[:1]):
        if min(v1, v2) <= v <= max(v1, v2):
            us += [u1, u2] if v1 == v2 else [u1 + (u2 - u1) * (v - v1) / (v2 - v1)]
    return max(us) if us else 0.0


def acomodo_junto():
    """Todas las piezas en una sola área, lo más juntas posible, para comprar el mínimo de MDF.
    Fachada | refuerzo | base arriba y los dos soportes acostados abajo, encajados uno contra otro (el
    segundo girado 180°: la diagonal de uno entra en la del otro). Devuelve [(panel, mover(u, v))]."""
    s = SEP_JUNTAS
    frente, base, s_izq, s_der, refuerzo = paneles()
    fw = W                                          # fachada: u -W/2..W/2, v 0..H
    largo = SOPORTE_Y                               # soporte: u 0..SOPORTE_Z, v 0..SOPORTE_Y
    lazo = max(s_izq.contornos(), key=len)
    pasos = [largo * i / 400 for i in range(401)]
    alto_par = max(_ancho_en(lazo, v) + _ancho_en(lazo, largo - v) for v in pasos) + s
    x3 = 2 * (fw + s)
    yb = alto_par + s                                 # la base va arriba de los soportes
    return [
        (frente, lambda u, v: (u + fw / 2, v)),
        (refuerzo, lambda u, v: (u + fw / 2 + fw + s, v)),
        (base, lambda u, v: (x3 + u + fw / 2, yb + v - BASE_Z0)),
        (s_izq, lambda u, v: (x3 + v, u)),                       # acostado: largo en x, ancho en y
        (s_der, lambda u, v: (x3 + largo - v, alto_par - u)),    # girado 180°, encaja en la diagonal
    ]


def escribir_juntas(carpeta):
    piezas = acomodo_junto()
    lineas, circulos = [], []
    for p, mover in piezas:
        for lazo in p.contornos():
            pts = [mover(u, v) for u, v in lazo]
            lineas.append(pts)
        for cu, cv, d in p.circulos:
            circulos.append(mover(cu, cv) + (d / 2,))
    xs = [x for l in lineas for x, _ in l]
    ys = [y for l in lineas for _, y in l]
    ancho, alto = max(xs) - min(xs), max(ys) - min(ys)
    svg = ['<svg xmlns="http://www.w3.org/2000/svg" width="%.1fmm" height="%.1fmm" viewBox="0 0 %.3f %.3f">'
           % (ancho, alto, ancho, alto), '<g fill="none" stroke="#FF0000" stroke-width="0.2">']
    for pts in lineas:
        svg.append('<path d="M%s Z"/>' % ' L'.join('%.3f %.3f' % (u, alto - v) for u, v in pts))
    for u, v, r in circulos:
        svg.append('<circle cx="%.3f" cy="%.3f" r="%.3f"/>' % (u, alto - v, r))
    svg.append('</g></svg>')
    with open(os.path.join(carpeta, 'todas_las_piezas.dxf'), 'w') as f:
        f.write(dxf_r12(lineas, circulos))
    with open(os.path.join(carpeta, 'todas_las_piezas.svg'), 'w') as f:
        f.write('\n'.join(svg))
    print('todas_las_piezas.dxf: %.1f x %.1f mm (escala 1:1, mm)' % (ancho, alto))


# ---------- ARTE ADHESIVO (cubre toda la fachada, cabe en tabloide) ----------
def escribir_arte():
    carpeta = os.path.join(CARPETA, 'arte')
    os.makedirs(carpeta, exist_ok=True)
    alto = H - T
    X = lambda x: x + W / 2
    Y = lambda y: H - y
    texto = lambda x, y, s, t, peso, color: o.append(
        '<text x="%g" y="%g" font-size="%g" font-weight="%d" fill="%s">%s</text>' % (X(x), Y(y), t, peso, color, s))
    o = ['<svg xmlns="http://www.w3.org/2000/svg" width="%gmm" height="%gmm" viewBox="0 0 %g %g" '
         'font-family="Inter, Helvetica, Arial" text-anchor="middle">' % (W, alto, W, alto),
         '<rect width="%g" height="%g" fill="#FFFFFF"/>' % (W, alto),
         '<rect width="%g" height="48" fill="#0277BD"/>' % W,
         '<rect x="55" y="%g" width="150" height="%g" rx="12" fill="#E3F2FB"/>' % (Y(180), 180 - T - 8)]
    texto(0, H - 27, 'Agua purificada', 23, 800, '#FFFFFF')
    texto(0, H - 41, 'Autoservicio · Paga con CoDi o monedas', 8, 600, '#FFFFFF')
    texto(PANTALLA_X, PANTALLA_Y + 39.5, 'TU CRÉDITO', 6.5, 700, '#4A5A67')
    for (x, y), nombre, precio in zip(BOTONES, ('Garrafón 20 L', 'Medio 10 L'), ('$15', '$8')):
        texto(x, y - 29, precio, 12, 800, '#10212E')
        texto(x, y - 36, nombre, 5, 600, '#4A5A67')
    texto(0, 8 + T, 'Maqueta de demostración', 4.5, 500, '#4A5A67')
    o.append('<g fill="none" stroke="#B9C6D0" stroke-width="0.3">')   # guías para recortar
    for p in paneles()[:1]:
        for u, v, d in p.circulos:
            o.append('<circle cx="%g" cy="%g" r="%g"/>' % (X(u), Y(v), d / 2))
    for x, y, w, h in ((PANTALLA_X, PANTALLA_Y) + VENTANA, (0, CANO_Y, 14.2, 14.2)):
        o.append('<rect x="%g" y="%g" width="%g" height="%g"/>' % (X(x - w / 2), Y(y + h / 2), w, h))
    cruz = Panel('c', 'z', 0, -50, 50, -75, 75)           # un solo contorno para el hueco del monedero
    for w, h in MON_HUECO:
        cruz.rect(0, 0, w, h)
    lazo = min(cruz.contornos(), key=lambda l: max(u for u, _ in l) - min(u for u, _ in l))
    o.append('<path d="M%s Z"/>' % ' L'.join('%g %g' % (X(MONEDERO_X + u), Y(FILA_Y + v)) for u, v in lazo))
    o.append('</g></svg>')
    with open(os.path.join(carpeta, 'arte_frontal.svg'), 'w', encoding='utf-8') as f:
        f.write('\n'.join(o))


# ---------- PLANTILLA 1:1 para probar el hueco del monedero en cartón ----------
def escribir_plantilla():
    p = Panel('p', 'z', 0, -50, 50, -75, 75)
    for w, h in MON_HUECO:
        p.rect(0, 0, w, h)
    hueco = p.contornos()
    o = ['<svg xmlns="http://www.w3.org/2000/svg" width="100mm" height="150mm" viewBox="-50 -75 100 150" '
         'font-family="Arial" font-size="3.5" text-anchor="middle">', '<g fill="none" stroke="#000" stroke-width="0.25">']
    interior = min(hueco, key=lambda l: max(u for u, _ in l) - min(u for u, _ in l))
    o.append('<path d="M%s Z"/>' % ' L'.join('%g %g' % (u, -v) for u, v in interior))
    o += ['<circle cx="%g" cy="%g" r="2.1"/>' % (x, -y) for x, y in MON_TORNILLOS]
    fw, fh = MON_FRENTE
    o.append('<rect x="%g" y="%g" width="%g" height="%g" rx="4" stroke-dasharray="2 2"/></g>' % (-fw / 2, -fh / 2, fw, fh))
    o.append('<text y="-69">ARRIBA · imprime al 100 %%: la línea punteada mide %g x %g</text>' % (fw, fh))
    o.append('<text y="0">cortar este hueco</text></svg>')
    with open(os.path.join(CARPETA, 'plantilla_monedero.svg'), 'w', encoding='utf-8') as f:
        f.write('\n'.join(o))


# ---------- FUSION: modelo 3D, revisión y STL ----------
def fusion():
    import adsk.core, adsk.fusion
    app = adsk.core.Application.get()
    app.documents.add(adsk.core.DocumentTypes.FusionDesignDocumentType)
    design = adsk.fusion.Design.cast(app.activeProduct)
    design.designType = adsk.fusion.DesignTypes.DirectDesignType
    root = design.rootComponent
    tb = adsk.fusion.TemporaryBRepManager.get()
    U = adsk.fusion.BooleanTypes.UnionBooleanType
    DIF = adsk.fusion.BooleanTypes.DifferenceBooleanType
    INT = adsk.fusion.BooleanTypes.IntersectionBooleanType

    def P(x, y, z):  # nuestro z va hacia el fondo; en Fusion el frente mira a +Z
        return adsk.core.Point3D.create(x / 10, y / 10, -z / 10)

    def box(x0, y0, z0, x1, y1, z1):
        c = P((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2)
        ob = adsk.core.OrientedBoundingBox3D.create(
            c, adsk.core.Vector3D.create(1, 0, 0), adsk.core.Vector3D.create(0, 1, 0),
            (x1 - x0) / 10, (y1 - y0) / 10, (z1 - z0) / 10)
        return tb.createBox(ob)

    def cyl(p0, p1, r0, r1=None):
        return tb.createCylinderOrCone(P(*p0), r0 / 10, P(*p1), (r0 if r1 is None else r1) / 10)

    def unir(partes):
        total = partes[0]
        for p in partes[1:]:
            tb.booleanOperation(total, p, U)
        return total

    def quitar(cuerpo, *partes):
        for p in partes:
            tb.booleanOperation(cuerpo, p, DIF)
        return cuerpo

    def buscar(propiedad):
        for lib in app.materialLibraries:
            for a in lib.appearances:
                if adsk.core.ColorProperty.cast(a.appearanceProperties.itemById(propiedad)):
                    return a

    base, metal = buscar('opaque_albedo'), buscar('metal_f0')
    colores = {}

    def ajustar(ap, prop, valor):
        p = ap.appearanceProperties.itemById(prop)
        if p:
            p.value = valor

    def color(rgb):
        if rgb not in colores:
            es_metal = rgb == CROMO and metal is not None
            ap = design.appearances.addByCopy(metal if es_metal else base, 'm_%d_%d_%d' % rgb)
            ajustar(ap, 'metal_f0' if es_metal else 'opaque_albedo', adsk.core.Color.create(rgb[0], rgb[1], rgb[2], 255))
            if es_metal:
                ajustar(ap, 'surface_roughness', 0.3)
            else:
                # la apariencia base es translúcida (deja pasar luz naranja): eso daba el halo en las fotos
                ajustar(ap, 'opaque_translucency', False)
                ajustar(ap, 'opaque_f0', 0.02)
                ajustar(ap, 'surface_roughness', 0.7)
            colores[rgb] = ap
        return colores[rgb]

    MDF, BLANCO, AZUL, OSCURO = (196, 160, 118), (240, 242, 244), (2, 119, 189), (22, 28, 34)
    GRIS, AMARILLO, VERDE, CROMO = (165, 172, 178), (240, 196, 20), (27, 127, 59), (200, 204, 208)

    def componente(nombre):
        o = root.occurrences.addNewComponent(adsk.core.Matrix3D.create())
        o.component.name = nombre
        return o

    def agregar(oc, cuerpo, nombre, rgb):
        b = oc.component.bRepBodies.add(cuerpo)
        b.name = nombre
        b.appearance = color(rgb)
        return b

    # ---- paneles de MDF ----
    def prisma(p, u0, v0, u1, v1):
        a, b = p.desde, p.desde + p.grosor
        if p.eje == 'x':
            return box(a, v0, u0, b, v1, u1)
        if p.eje == 'y':
            return box(u0, a, v0, u1, b, v1)
        return box(u0, v0, a, u1, v1, b)

    def hoyo(p, u, v, d):
        a, b = p.desde - 1, p.desde + p.grosor + 1
        if p.eje == 'x':
            return cyl((a, v, u), (b, v, u), d / 2)
        if p.eje == 'y':
            return cyl((u, a, v), (u, b, v), d / 2)
        return cyl((u, v, a), (u, v, b), d / 2)

    def inclinado(p):
        """Caja girada que quita lo que sobra arriba de la diagonal de un soporte (eje x)."""
        (z1, y1), (z2, y2) = p.diagonal
        dz, dy = z2 - z1, y2 - y1
        n = math.hypot(dz, dy)
        dz, dy = dz / n, dy / n
        nz, ny = dy, -dz                      # normal hacia fuera
        if nz < 0:
            nz, ny = -nz, -ny
        centro = P(p.desde + p.grosor / 2, (y1 + y2) / 2 + ny * 100, (z1 + z2) / 2 + nz * 100)
        largo = adsk.core.Vector3D.create(0, dy, -dz)
        ancho = adsk.core.Vector3D.create(0, ny, -nz)
        return tb.createBox(adsk.core.OrientedBoundingBox3D.create(centro, largo, ancho, (n + 60) / 10, 20.0, 2.0))

    oc_mdf = componente('MDF')
    for p in paneles():
        cuerpo = unir([prisma(p, *r) for r in p.mas])
        for r in p.menos:
            quitar(cuerpo, prisma(p, *r))
        for c in p.circulos:
            quitar(cuerpo, hoyo(p, *c))
        if p.diagonal:
            quitar(cuerpo, inclinado(p))
        agregar(oc_mdf, cuerpo, p.nombre, BLANCO if p.nombre.startswith('fachada') else MDF)

    # ---- corte láser exportado por Fusion ----
    # Los DXF escritos a mano salían con rayas que no existen en LaserCAD. Aquí cada panel 3D se acuesta en su
    # lugar del acomodo, se proyecta su cara a un boceto y Fusion escribe el DXF (reemplaza los de laser/).
    def laser_fusion():
        V3 = adsk.core.Vector3D.create
        mdf = {b.name: b for b in oc_mdf.component.bRepBodies}
        ejes = {'z': (V3(1, 0, 0), V3(0, 1, 0)), 'y': (V3(1, 0, 0), V3(0, 0, -1)), 'x': (V3(0, 0, -1), V3(0, 1, 0))}

        def origen(p):   # punto (u, v) = (0, 0) en la cara del panel
            return {'z': P(0, 0, p.desde), 'y': P(0, p.desde, 0), 'x': P(p.desde, 0, 0)}[p.eje]

        def mov(girado, dx, dy):   # igual que en escribir_laser
            return (lambda u, v: (dx - v, u + dy)) if girado else (lambda u, v: (u + dx, v + dy))

        hojas = [('todas_las_piezas', acomodo_junto())]
        for n, hoja in enumerate(acomodar(paneles(), 600.0, 400.0), 1):
            hojas.append(('hoja%d' % n, [(p, mov(g, dx, dy)) for p, g, dx, dy in hoja]))
        for nombre, piezas in hojas:
            oc = componente('Láser ' + nombre)
            sk = oc.component.sketches.add(oc.component.xYConstructionPlane)
            sk.name = nombre
            for p, mover in piezas:
                (x0, y0), (xu, yu), (xv, yv) = mover(0, 0), mover(1, 0), mover(0, 1)
                au, av = ejes[p.eje]
                hx, hy = V3(xu - x0, yu - y0, 0), V3(xv - x0, yv - y0, 0)
                m = adsk.core.Matrix3D.create()   # giro rígido: si el acomodo voltea la pieza, la da vuelta
                m.setToAlignCoordinateSystems(origen(p), au, av, au.crossProduct(av),
                                              adsk.core.Point3D.create(x0 / 10, y0 / 10, 0), hx, hy, hx.crossProduct(hy))
                c = tb.copy(mdf[p.nombre])
                tb.transform(c, m)
                b = oc.component.bRepBodies.add(c)
                b.name = p.nombre
                planas = [f for f in b.faces if isinstance(f.geometry, adsk.core.Plane)
                          and abs(f.geometry.normal.z) > 0.999]
                sk.project2([max(planas, key=lambda f: f.area)], False)   # sin vínculo: curvas normales del boceto
            # los círculos proyectados se cambian por polígonos en el mismo boceto (ver poligono())
            sk.isComputeDeferred = True
            circulos = [c for c in sk.sketchCurves.sketchCircles]
            for c in circulos:
                cx, cy, r = c.centerSketchPoint.geometry.x * 10, c.centerSketchPoint.geometry.y * 10, c.radius * 10
                c.deleteMe()
                pts = [adsk.core.Point3D.create(x / 10, y / 10, 0) for x, y in poligono(cx, cy, r)]
                lineas = sk.sketchCurves.sketchLines
                primera = anterior = lineas.addByTwoPoints(pts[0], pts[1])
                for q in pts[2:]:
                    anterior = lineas.addByTwoPoints(anterior.endSketchPoint, q)
                lineas.addByTwoPoints(anterior.endSketchPoint, primera.startSketchPoint)
            sk.isComputeDeferred = False
            sk.saveAsDXF(os.path.join(CARPETA, 'laser', nombre + '.dxf'))
            print('círculos a polígonos en el boceto:', len(circulos), '| quedan círculos:', sk.sketchCurves.sketchCircles.count)
            oc.isLightBulbOn = False
            print('DXF de Fusion:', nombre, sk.sketchCurves.count, 'curvas')

    laser_fusion()

    # ---- piezas impresas ----
    oc_imp = componente('Impresas')
    impresas = {}
    py = PANTALLA_Y - AA_DY
    z_pcb = F + LCD_T
    barras = []
    for sy in (-1, 1):
        y = py + sy * AG_DY / 2
        b = box(PANTALLA_X - 22.0, y - 2.2, F, PANTALLA_X + 22.0, y + 2.2, z_pcb)
        quitar(b, box(PANTALLA_X - 11.0, y - 2.3, z_pcb - 2.2, PANTALLA_X + 11.0, y + 2.3, z_pcb + 1))
        for sx in (-1, 1):
            quitar(b, cyl((PANTALLA_X + sx * AG_DX / 2, y, F - 1), (PANTALLA_X + sx * AG_DX / 2, y, z_pcb + 1), 1.05))
        barras.append(agregar(oc_imp, b, 'barra pantalla', GRIS))
    impresas['barra_pantalla_x2'] = barras[0]

    marco = box(PANTALLA_X - 26, PANTALLA_Y - 33, -2.5, PANTALLA_X + 26, PANTALLA_Y + 33, 0)
    quitar(marco, box(PANTALLA_X - VENTANA[0] / 2, PANTALLA_Y - VENTANA[1] / 2, -3,
                      PANTALLA_X + VENTANA[0] / 2, PANTALLA_Y + VENTANA[1] / 2, 1))
    impresas['marco_pantalla'] = agregar(oc_imp, marco, 'marco pantalla', OSCURO)

    # caño: espiga cuadrada que entra en la fachada; la manguera llega por detrás y el agua baja por la punta
    cano = unir([box(-7, CANO_Y - 7, 0, 7, CANO_Y + 7, F + 3), box(-10, CANO_Y - 9, -34, 10, CANO_Y + 9, 0),
                 cyl((0, CANO_Y - 14, -26), (0, CANO_Y - 9, -26), 6.0)])
    quitar(cano, cyl((0, CANO_Y, F + 4), (0, CANO_Y, -30), MANGUERA_D / 2),
           cyl((0, CANO_Y, -26), (0, CANO_Y - 15, -26), 3.0))
    impresas['cano'] = agregar(oc_imp, cano, 'cano', AZUL)

    def case_real():
        """Importa el case de verdad (diseno/carcasa/stl/ensamble.f3d) y lo pone en su lugar en la fachada.
        Se importa desde una copia temporal: Fusion deja una carpeta _XRef_ junto al archivo que importa."""
        ruta = os.path.join(CARPETA, '..', 'carcasa', 'stl', 'ensamble.f3d')
        if not os.path.exists(ruta):
            return None
        import shutil, tempfile
        tmp = tempfile.mkdtemp()
        copia = os.path.join(tmp, 'ensamble.f3d')
        shutil.copy(ruta, copia)
        im = app.importManager
        occ = im.importToTarget2(im.createFusionArchiveImportOptions(copia), root).item(0)
        shutil.rmtree(tmp, ignore_errors=True)
        occ.component.name = 'Case ChidoPago'
        m = adsk.core.Matrix3D.create()        # en el case la tapa va de z -3 a 0 y el frente mira a +Z
        m.translation = adsk.core.Vector3D.create(MODULO_X / 10, FILA_Y / 10, CASE_TAPA / 10 + 0.002)
        occ.transform2 = m
        return occ

    # ---- referencias ----
    oc_ref = componente('Referencia')
    pant = box(PANTALLA_X - PCB_W / 2, py - PCB_H / 2, z_pcb, PANTALLA_X + PCB_W / 2, py + PCB_H / 2, z_pcb + PCB_T)
    for sx in (-1, 1):
        for sy in (-1, 1):
            x, y = PANTALLA_X + sx * AG_DX / 2, py + sy * AG_DY / 2
            quitar(pant, cyl((x, y, z_pcb - 1), (x, y, z_pcb + 3), 1.4))
    agregar(oc_ref, pant, 'placa pantalla', VERDE)
    agregar(oc_ref, box(PANTALLA_X - 22.2, py - 30.75, F, PANTALLA_X + 22.2, py + 30.75, z_pcb), 'cristal', OSCURO)
    mx, my = MODULO_X, FILA_Y
    case = case_real()
    if case is None:   # sin el ensamble de diseno/carcasa: una caja con la foto del frente
        agregar(oc_ref, box(mx - MOD_W / 2, my - MOD_H / 2, -MOD_D, mx + MOD_W / 2, my + MOD_H / 2, 0), 'modulo ChidoPago', BLANCO)
    # monedero SR-1213: frente cromado, entrada redonda de la moneda arriba, palanca de rechazo y copa de
    # devolución abajo; cuerpo de MON_FONDO hacia atrás
    cx, cy = MONEDERO_X, FILA_Y
    fw, fh = MON_FRENTE[0] / 2, MON_FRENTE[1] / 2
    agregar(oc_ref, box(cx - fw, cy - fh, -4, cx + fw, cy + fh, 0), 'monedero frente', CROMO)
    entrada = cyl((cx, cy + 36, -12), (cx, cy + 36, -4), 16.0)
    quitar(entrada, box(cx - 1.5, cy + 24, -13, cx + 1.5, cy + 48, -10))
    agregar(oc_ref, entrada, 'entrada de moneda', CROMO)
    agregar(oc_ref, box(cx - 20, cy + 4, -4.5, cx + 20, cy + 14, -4), 'etiqueta', (40, 80, 170))
    agregar(oc_ref, box(cx - 4, cy - 30, -10, cx + 4, cy + 2, -4), 'palanca de rechazo', CROMO)
    agregar(oc_ref, box(cx - 5, cy - 48, -4.5, cx + 5, cy - 22, -4), 'canal de devolucion', (8, 10, 12))
    agregar(oc_ref, box(cx - 11, cy - 62, -20, cx + 11, cy - 48, -4), 'copa de devolucion', CROMO)
    for i, (x, y) in enumerate(MON_TORNILLOS):
        agregar(oc_ref, cyl((cx + x, cy + y, -6), (cx + x, cy + y, -4), 3.8), 'tornillo %d' % (i + 1), GRIS)
    bw, bh = MON_CUERPO[0] / 2, MON_CUERPO[1] / 2
    agregar(oc_ref, box(cx - bw, cy - bh, 0, cx + bw, cy + bh, MON_FONDO), 'monedero cuerpo', (92, 104, 118))
    for i, (x, y) in enumerate(BOTONES):
        agregar(oc_ref, unir([cyl((x, y, -4), (x, y, 0), 16.5), cyl((x, y, -10), (x, y, -4), 12.0)]),
                'boton %d' % (i + 1), AMARILLO)
        agregar(oc_ref, cyl((x, y, 0), (x, y, 45), BOTON_D / 2 - 0.3), 'cuerpo boton %d' % (i + 1), AMARILLO)
    z, y = BOTON_LADO
    xs = SOPORTE_X + T / 2
    agregar(oc_ref, unir([cyl((xs, y, z), (xs + 4, y, z), 16.5), cyl((xs + 4, y, z), (xs + 10, y, z), 12.0)]),
            'boton moneda', AMARILLO)
    vaso = agregar(oc_ref, cyl((0, T, -38), (0, T + 100, -38), 28.0, 34.0), 'vaso', (150, 205, 240))
    vaso.opacity = 0.45

    # ---- imágenes sobre las caras (solo para las fotos) ----
    def calcomania(ocurrencia, cuerpo, z, archivo, x, y, ancho, alto):
        ruta = os.path.join(CARPETA, 'arte', 'fotos', archivo)
        if not os.path.exists(ruta):
            return
        cara = [c for c in cuerpo.faces if abs(c.boundingBox.minPoint.z + z / 10) < 1e-4
                and abs(c.boundingBox.maxPoint.z + z / 10) < 1e-4][0]
        comp = cuerpo.parentComponent
        entrada = comp.decals.createInput(ruta, [cara], P(x, y, z))
        giro = adsk.core.Matrix3D.create()
        giro.setWithCoordinateSystem(P(x, y, z), adsk.core.Vector3D.create(ancho / 10, 0, 0),
                                     adsk.core.Vector3D.create(0, alto / 10, 0), adsk.core.Vector3D.create(0, 0, 1))
        entrada.transform = giro
        comp.decals.add(entrada)

    # La fachada va como textura del material y no como calcomanía: Fusion dibuja las calcomanías con brillo y
    # en la foto salía una raya blanca sobre el título y reflejos en las esquinas.
    def textura(cuerpo, archivo, x0, y_arriba, ancho, alto):
        ruta = os.path.join(CARPETA, 'arte', 'fotos', archivo)
        if not os.path.exists(ruta):
            return
        fuente = None
        for lib in app.materialLibraries:
            for a in lib.appearances:
                c = adsk.core.ColorProperty.cast(a.appearanceProperties.itemById('opaque_albedo'))
                if c and c.connectedTexture and c.connectedTexture.textureType == 1:   # imagen
                    fuente = a
                    break
            if fuente:
                break
        ap = design.appearances.addByCopy(fuente, 'imagen ' + archivo)
        ajustar(ap, 'opaque_f0', 0.02)
        ajustar(ap, 'surface_roughness', 0.8)
        tex = adsk.core.ColorProperty.cast(ap.appearanceProperties.itemById('opaque_albedo')).connectedTexture
        tex.changeTextureImage(ruta)
        caja = cuerpo.boundingBox                      # la imagen arranca en el centro de la cara (en cm)
        cx = (caja.minPoint.x + caja.maxPoint.x) * 5
        cy = (caja.minPoint.y + caja.maxPoint.y) * 5
        pulgadas = 25.4                                # Fusion mide la textura en pulgadas
        # sin repetir, Fusion deja la cara negra; con repetir, un solo mosaico cubre la cara exacta
        for clave, valor in (('texture_URepeat', True), ('texture_VRepeat', True), ('texture_ScaleLock', False),
                             ('texture_RealWorldScaleX', ancho / pulgadas), ('texture_RealWorldScaleY', alto / pulgadas),
                             ('texture_RealWorldOffsetX', (x0 - cx) / pulgadas),
                             ('texture_RealWorldOffsetY', (y_arriba - cy) / pulgadas)):
            tex.properties.itemById(clave).value = valor
        cuerpo.appearance = ap

    def cuerpo_de(oc, nombre):
        return oc.component.bRepBodies.itemByName(nombre)

    if case is None:
        calcomania(oc_ref, cuerpo_de(oc_ref, 'modulo ChidoPago'), -MOD_D, 'modulo.png', MODULO_X, FILA_Y, MOD_W, MOD_H)
    else:   # la pantalla de inicio (QR) dentro de la ventana del case, que atraviesa la cara de 3 mm
        vx, vy, vw, vh = MODULO_X, FILA_Y + CASE_VENTANA_DY, CASE_PANTALLA[0], CASE_PANTALLA[1]
        img = agregar(oc_ref, box(vx - vw / 2, vy - vh / 2, -(CASE_TAPA + CASE_FONDO) + 1.0, vx + vw / 2, vy + vh / 2,
                                  -(CASE_TAPA + CASE_FONDO) + 1.5), 'pantalla modulo', BLANCO)
        textura(img, 'pantalla_modulo.png', vx - vw / 2, vy + vh / 2, vw, vh)

    # ---- revisión de choques entre piezas reales ----
    cuerpos = [oc_mdf.bRepBodies.item(i) for i in range(oc_mdf.bRepBodies.count)] \
        + [oc_imp.bRepBodies.item(i) for i in range(oc_imp.bRepBodies.count)] \
        + [oc_ref.bRepBodies.item(i) for i in range(oc_ref.bRepBodies.count)]
    n_reales = oc_mdf.bRepBodies.count + oc_imp.bRepBodies.count
    if case is not None:   # las piezas visibles del case también cuentan como referencia
        for o in [case] + [x for x in root.allOccurrences if x.fullPathName.startswith(case.name + '+')]:
            if o.isVisible:
                cuerpos += [c for c in o.bRepBodies if c.isVisible]
    choques = []
    for i, a in enumerate(cuerpos[:n_reales]):
        for b in cuerpos[i + 1:]:
            x = tb.copy(a)
            tb.booleanOperation(x, tb.copy(b), INT)
            vol = x.volume * 1000 if x.faces.count else 0
            if vol > 1:
                choques.append('%s / %s: %.0f mm3' % (a.name, b.name, vol))
    print('choques:', choques or 'ninguno')
    print('piezas partidas:', [c.name for c in cuerpos[:n_reales] if c.lumps.count != 1] or 'ninguna')

    # el adhesivo y la imagen de la pantalla son láminas lisas (se agregan después de revisar choques):
    # sobre una cara con huecos Fusion deforma la imagen
    oc_foto = componente('Adhesivo (solo fotos)')
    agregar(oc_foto, box(-W / 2, T, -0.7, W / 2, H, -0.5), 'adhesivo', BLANCO)
    agregar(oc_foto, box(PANTALLA_X - VENTANA[0] / 2, PANTALLA_Y - VENTANA[1] / 2, -1.2,
                         PANTALLA_X + VENTANA[0] / 2, PANTALLA_Y + VENTANA[1] / 2, -1.0), 'imagen pantalla', OSCURO)
    agregar(oc_foto, cyl((LED[0], LED[1], -2.5), (LED[0], LED[1], -0.5), 3.0), 'led', (53, 196, 106))
    textura(cuerpo_de(oc_foto, 'adhesivo'), 'fachada.png', -W / 2, H, W, H - T)
    calcomania(oc_foto, cuerpo_de(oc_foto, 'imagen pantalla'), -1.2, 'pantalla.png', PANTALLA_X, PANTALLA_Y,
               VENTANA[0], VENTANA[1])

    # ---- STL ----
    salida = os.path.join(CARPETA, 'stl')
    os.makedirs(salida, exist_ok=True)
    em = design.exportManager
    for nombre, cuerpo in impresas.items():
        op = em.createSTLExportOptions(cuerpo, os.path.join(salida, nombre + '.stl'))
        op.meshRefinement = adsk.fusion.MeshRefinementSettings.MeshRefinementHigh
        em.execute(op)
    print('STL:', ', '.join(impresas))

    root.isOriginFolderLightBulbOn = False
    vp = app.activeViewport
    for nombre, ojo, mira, tipo in (('atras', (-80, 55, -100), (0, 18, -2), 0),
                                    ('monedero', (-45, 36, 55), (-8, 24, 0), 1),
                                    ('frente', (0, 24, 150), (0, 19, -2), 0),
                                    ('vista', (60, 40, 105), (0, 18, -2), 0)):
        cam = vp.camera
        cam.isSmoothTransition = False
        cam.cameraType = adsk.core.CameraTypes.PerspectiveCameraType
        cam.target = adsk.core.Point3D.create(*mira)
        cam.eye = adsk.core.Point3D.create(*ojo)
        cam.upVector = adsk.core.Vector3D.create(0, 1, 0)
        vp.camera = cam
        oc_foto.isLightBulbOn = nombre != 'atras'
        if not tipo:
            vp.fit()
        vp.refresh()
        adsk.doEvents()
        vp.saveAsImageFile(os.path.join(CARPETA, nombre + '.png'), 1100, 1300)


def run(_context=''):
    escribir_laser()
    escribir_arte()
    escribir_plantilla()
    try:
        import adsk.core  # noqa: F401
    except ImportError:
        print('Sin Fusion: solo se generaron laser/ y arte/')
        return
    fusion()


if __name__ == '__main__':
    run()
