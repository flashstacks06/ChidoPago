# Modelos 3D sencillos (cajas) a la medida de cada pieza, y revisión de choques con ellos.
# Coordenadas como en generar.py: mm desde la esquina inferior izquierda; z = 0 es la cara de componentes.
# Las medidas son aproximadas: confírmalas con la pieza en la mano.
import math
import os

ALTO_CARCASA = 18.4         # de la placa a la parte trasera de la pantalla (diseno/carcasa/carcasa.py)

NEGRO, METAL, AZUL, VERDE = (0.08, 0.08, 0.09), (0.75, 0.76, 0.78), (0.05, 0.25, 0.6), (0.1, 0.45, 0.2)
GRIS, BEIGE, AMARILLO, ROJO = (0.45, 0.47, 0.5), (0.8, 0.68, 0.48), (0.85, 0.65, 0.1), (0.75, 0.15, 0.1)


def _caja(x, y, w, h, z0, z1, color):
    return (x - w / 2, y - h / 2, z0, x + w / 2, y + h / 2, z1, color)


def _tira(pads, indices):
    """Plástico de una tira de pines (2.54 de ancho y 2.5 de alto) y sus pines."""
    xs, ys = [pads[i][1] for i in indices], [pads[i][2] for i in indices]
    cajas = [(min(xs) - 1.27, min(ys) - 1.27, 0, max(xs) + 1.27, max(ys) + 1.27, 2.5, NEGRO)]
    cajas += [_caja(x, y, 0.64, 0.64, 0, 4.4, AMARILLO) for x, y in zip(xs, ys)]
    return cajas


def solidos(g):
    """{ref: [cajas]} de todas las piezas colocadas."""
    s = {}
    for ref, (_, _, pads, _, (x0, y0, x1, y1)) in g.PIEZAS.items():
        cx, cy = (x0 + x1) / 2, (y0 + y1) / 2
        acostado = (x1 - x0) >= (y1 - y0)
        ax, ay = pads[0][1], pads[0][2]
        bx, by = pads[-1][1], pads[-1][2]
        mx, my = (ax + bx) / 2, (ay + by) / 2

        def largo(l, ancho, z0, z1, color, x=None, y=None):
            """Caja alineada con la pieza: `l` en su dirección larga."""
            return _caja(mx if x is None else x, my if y is None else y,
                         l if acostado else ancho, ancho if acostado else l, z0, z1, color)

        if ref == 'U1':
            c = _tira(pads, range(0, 9)) + _tira(pads, range(9, 18))
            c += [(x0, y0, 2.5, x1, y1, 3.7, AZUL),
                  (x0 - 1.0, cy - 4.5, 3.7, x0 + 6.5, cy + 4.5, 6.9, METAL),     # USB-C
                  _caja(cx + 2, cy, 8, 8, 3.7, 4.7, NEGRO)]
        elif ref == 'A1':
            c = []
            for i in (0, 2, 4, 6):
                c += _tira(pads, (i, i + 1))
            px, py, giro = g.COLOCACION['A1']

            def rel(dx, dy, w, h, z0, z1, color):
                u, v = g.girar(dx, dy, giro)
                if giro % 180:
                    w, h = h, w
                return _caja(px + u, py + v, w, h, z0, z1, color)

            c += [rel(0, 0, 22, 17, 2.5, 3.7, VERDE), rel(-3.2, -2.0, 7, 7, 3.7, 8.5, GRIS),
                  rel(3.2, 1.0, 5, 4, 3.7, 5.2, NEGRO), rel(-3.5, 5.0, 3.8, 3.8, 3.7, 7.7, AZUL)]
        elif ref == 'J1':
            c = [(x0, y0, 0, x1, y1, 10, VERDE)]
            c += [_caja(x, y, 3, 3, 10, 10.4, METAL) for _, x, y, _r in pads]
        elif ref == 'J2':
            c = _tira(pads, range(8))
            c += [_caja(x, y, 2.54, 2.5, 2.5, 16.5, GRIS) for _, x, y, _r in pads]   # jumpers Dupont puestos
        elif ref in ('R1', 'R2'):
            c = [largo(6.3, 2.4, 0.1, 2.5, BEIGE), largo(10.16, 0.6, 0.9, 1.5, METAL)]
        elif ref in ('U2', 'U3'):
            giro = g.COLOCACION[ref][2]
            w, h = (7.3, 6.5) if giro % 180 else (6.5, 7.3)
            px, py = g.COLOCACION[ref][:2]
            c = [_caja(px, py, w, h, 0.5, 4.0, NEGRO)]
            c += [_caja(x, y, 1.2, 0.5, 0, 2.0, METAL) if not giro % 180 else _caja(x, y, 0.5, 1.2, 0, 2.0, METAL)
                  for _, x, y, _r in pads]
        elif ref == 'F1':
            c = [largo(7.4, 3.1, 1.0, 11.0, AMARILLO)] + [_caja(x, y, 0.6, 0.6, 0, 1.0, METAL) for _, x, y, _r in pads]
        elif ref == 'D1':
            kx, ky = pads[0][1], pads[0][2]
            c = [largo(5.2, 2.7, 0.1, 2.8, NEGRO), largo(10.16, 0.8, 1.0, 1.8, METAL),
                 largo(0.8, 2.8, 0.05, 2.85, METAL, mx + (kx - mx) * 0.35, my + (ky - my) * 0.35)]   # raya = cátodo
        else:
            raise ValueError(ref)
        s[ref] = c
    return s


def puente(a, b):
    """Alambre aislado de 1 mm, recto y acostado sobre la placa."""
    return [(min(a[0], b[0]) - 0.5, min(a[1], b[1]) - 0.5, 0, max(a[0], b[0]) + 0.5, max(a[1], b[1]) + 0.5, 1.1, ROJO)]


def escribir(carpeta, nombre, cajas, origen):
    """VRML para KiCad (1 unidad = 2.54 mm), relativo al origen de la huella."""
    os.makedirs(carpeta, exist_ok=True)
    partes = ['#VRML V2.0 utf8\n']
    for x0, y0, z0, x1, y1, z1, color in cajas:
        t = ((x0 + x1) / 2 - origen[0], (y0 + y1) / 2 - origen[1], (z0 + z1) / 2)
        partes.append('Transform { translation %.4f %.4f %.4f children [ Shape {\n'
                      ' appearance Appearance { material Material { diffuseColor %.2f %.2f %.2f } }\n'
                      ' geometry Box { size %.4f %.4f %.4f } } ] }\n'
                      % (*[v / 2.54 for v in t], *color, (x1 - x0) / 2.54, (y1 - y0) / 2.54, (z1 - z0) / 2.54))
    with open(os.path.join(carpeta, nombre + '.wrl'), 'w') as f:
        f.write(''.join(partes))


def revisar(g, puentes):
    """Choques entre piezas y puentes, altura contra la carcasa y salidas de la placa."""
    todo = solidos(g)
    for n, (_, a, b) in enumerate(puentes, 1):
        todo['P%d' % n] = puente(a, b)
    choques, cruces = [], []
    refs = list(todo)
    for i, a in enumerate(refs):
        for b in refs[i + 1:]:
            vol = 0.0
            for p in todo[a]:
                for q in todo[b]:
                    d = [min(p[k + 3], q[k + 3]) - max(p[k], q[k]) for k in range(3)]
                    if min(d) > 0.05:
                        vol += math.prod(d)
            if vol > 0.1:
                (cruces if a[0] == 'P' and b[0] == 'P' else choques).append('%s / %s: %.1f mm3' % (a, b, vol))
    alta = max((c[5], ref) for ref, cajas in todo.items() for c in cajas)
    fuera = sorted({ref for ref, cajas in todo.items() for c in cajas
                    if c[0] < 0 or c[1] < 0 or c[3] > g.ANCHO or c[4] > g.ALTO})
    print('3D choques:', choques or 'ninguno')
    print('3D puentes que se cruzan entre sí (van aislados, uno sobre otro):', cruces or 'ninguno')
    print('3D pieza más alta: %s, %.1f mm de %.1f disponibles' % (alta[1], alta[0], ALTO_CARCASA))
    print('3D sobresalen de la placa:', fuera or 'nada')
