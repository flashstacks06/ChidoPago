# Carcasa ChidoPago para EXTERIOR, para Fusion. Medidas en mm.
# Cambia las MEDIDAS y vuelve a ejecutar: crea un diseño nuevo y exporta los STL a ./stl
# Cada pieza es su propio componente (ensamble): ./stl/piezas/*.stl una por pieza, y ./stl/ensamble.step/.3mf/.f3d juntas.
#
# Montaje con dos juegos de tornillos (M3x25 cortados):
#   1) CIERRE: 4 de 12 mm, por detrás de la tapa hacia el frente. La cabeza queda a ras.
#   2) MONTAJE: 4 de 10 mm, desde dentro de la purificadora hacia la tapa. Sus hoyos son ciegos
#      (no entra agua a la caja). Perforar la máquina con plantilla.svg.
# Por fuera no queda ningún tornillo a la vista.
# Imprimir en ASA o PETG (el PLA se deforma al sol).
import math
import os
import adsk.core, adsk.fusion

CARPETA = globals().get('CARPETA') or os.path.dirname(os.path.abspath(__file__))

# ---------- PANTALLA 2.4" ST7789V (placa de 47x71 según la ficha) ----------
PCB_W = 46.9      # placa: ancho (medido del 3MF de la pantalla)
PCB_H = 71.0      #   alto (pines arriba)
PCB_T = 1.2       #   grosor
LCD_T = 3.3       #   cuánto sobresale el cristal sobre la placa (3MF: 4.5 de alto total − 1.2 de placa; confirma con calibrador)
AG_DX = 37.7      # distancia entre agujeros, horizontal (3MF)
AG_DY = 65.8      #   vertical
AA_W = 37.4       # área visible (3MF)
AA_H = 49.7
AA_DY = 2.9       # el área visible queda más arriba que el centro de la placa

PERF_W = 50.0     # placa perforada (la de 5x7 cm)
PERF_H = 70.0
PERF_T = 1.6
PERF_R = 3.0      # esquinas redondeadas de la placa (Edge.Cuts de KiCad: arcos de 3 mm)

# ---------- CARCASA ----------
W_EXT, H_EXT, D = 72.0, 132.0, 35.0   # D = fondo del frente (sin la tapa)
R = 9.0
WALL = 3.0        # paredes y cara frontal
TAPA = 3.0
HOLG = 0.3
PCB_CY = 10.0     # centro de la placa de la pantalla
PERF_CY = -12.0   # centro de la placa perforada
PERF_Z = 4.0      # separación bajo la placa perforada (soldaduras)

MICA_W, MICA_H, MICA_T = 54.0, 78.0, 3.0   # acrílico POR DENTRO, más grande que la pantalla (ver protector.svg)
MICA_AG = 6.0     # 4 agujeros del acrílico, por donde pasan los postes de la pantalla
CABLE_D = 12.0    # agujero del cable, en la tapa (entra por detrás)
CABLE_Y = -55.0
MONTAJE = [(sx * 22.0, y) for sx in (-1, 1) for y in (-52.0, 45.0)]
CIERRE_Z = 5.0    # alto de las torres de la tapa para los tornillos de cierre
TX, TY = W_EXT / 2 - 7.4, H_EXT / 2 - 7.4  # tornillos

SALIDA = os.path.join(CARPETA, 'stl')

P = adsk.core.Point3D.create
V = adsk.core.Vector3D.create
U = adsk.fusion.BooleanTypes.UnionBooleanType
DIF = adsk.fusion.BooleanTypes.DifferenceBooleanType
INT = adsk.fusion.BooleanTypes.IntersectionBooleanType


def crear():
    app = adsk.core.Application.get()
    app.documents.add(adsk.core.DocumentTypes.FusionDesignDocumentType)
    design = adsk.fusion.Design.cast(app.activeProduct)
    design.designType = adsk.fusion.DesignTypes.DirectDesignType
    root = design.rootComponent
    tb = adsk.fusion.TemporaryBRepManager.get()

    def box(x, y, z, w, h, d):
        c = P(x / 10, y / 10, (z + d / 2) / 10)
        return tb.createBox(adsk.core.OrientedBoundingBox3D.create(
            c, V(1, 0, 0), V(0, 1, 0), w / 10, h / 10, d / 10))

    def cyl(p0, p1, r):
        return tb.createCylinderOrCone(P(*[v / 10 for v in p0]), r / 10,
                                       P(*[v / 10 for v in p1]), r / 10)

    def vcyl(x, y, z0, z1, r):
        return cyl((x, y, z0), (x, y, z1), r)

    def refuerzo(x, y, z0, z1, r0, r1):
        """Cono en la base de un poste: hace de redondeo, nunca falla y se imprime sin soportes."""
        return tb.createCylinderOrCone(P(x / 10, y / 10, z0 / 10), r0 / 10, P(x / 10, y / 10, z1 / 10), r1 / 10)

    def unir(partes):
        total = partes[0]
        for p in partes[1:]:
            tb.booleanOperation(total, p, U)
        return total

    def quitar(cuerpo, *partes):
        for p in partes:
            tb.booleanOperation(cuerpo, p, DIF)
        return cuerpo

    def rbox(z, w, h, d, r):
        partes = [box(0, 0, z, w - 2 * r, h, d), box(0, 0, z, w, h - 2 * r, d)]
        for sx in (-1, 1):
            for sy in (-1, 1):
                partes.append(vcyl(sx * (w / 2 - r), sy * (h / 2 - r), z, z + d, r))
        return unir(partes)

    def anillo(z, d, a, b):
        """Anillo entre a y b mm medidos hacia dentro desde el contorno exterior."""
        r = rbox(z, W_EXT - 2 * a, H_EXT - 2 * a, d, R - a)
        return quitar(r, rbox(z - 0.1, W_EXT - 2 * b, H_EXT - 2 * b, d + 0.2, R - b))

    base = None
    for lib in app.materialLibraries:
        for a in lib.appearances:
            if adsk.core.ColorProperty.cast(a.appearanceProperties.itemById('opaque_albedo')):
                base = a
                break
        if base:
            break

    colores = {}

    def color(rgb):
        if rgb not in colores:
            ap = design.appearances.addByCopy(base, 'cp_%d_%d_%d' % rgb)
            prop = adsk.core.ColorProperty.cast(ap.appearanceProperties.itemById('opaque_albedo'))
            prop.value = adsk.core.Color.create(rgb[0], rgb[1], rgb[2], 255)
            colores[rgb] = ap
        return colores[rgb]

    BLANCO, AZUL, OSCURO = (240, 242, 244), (2, 119, 189), (12, 12, 14)
    GRIS, VERDE = (150, 158, 165), (30, 90, 60)

    def componente(nombre, padre=None):
        """Componente nuevo, dentro de `padre` (un subensamble) o en la raíz."""
        o = (padre or root).occurrences.addNewComponent(adsk.core.Matrix3D.create())
        o.component.name = nombre
        return o.component

    def agregar(cp, cuerpo, nombre, rgb):
        b = cp.bRepBodies.add(cuerpo)
        b.name = nombre
        b.appearance = color(rgb)
        return b

    usados = {}

    def suelta(padre, nombre, cuerpo, rgb):
        """Una pieza = un componente propio (dentro del subensamble `padre`) con su cuerpo."""
        usados[nombre] = usados.get(nombre, 0) + 1
        if usados[nombre] > 1:
            nombre = '%s %d' % (nombre, usados[nombre])
        return agregar(componente(nombre, padre), cuerpo, nombre, rgb)

    front_in = D - WALL
    poste = MICA_T + 0.5 + LCD_T          # protector + holgura (que no apriete el cristal) + cristal
    alto = poste + PCB_T
    pcb_back = front_in - alto
    in_w, in_h = W_EXT - 2 * WALL, H_EXT - 2 * WALL
    esquinas = [(sx * TX, sy * TY) for sx in (-1, 1) for sy in (-1, 1)]
    ventana_y = PCB_CY + AA_DY
    agujeros = [(sx * AG_DX / 2, PCB_CY + sy * AG_DY / 2) for sx in (-1, 1) for sy in (-1, 1)]

    # ---------- FRENTE ----------
    frente = rbox(0, W_EXT, H_EXT, D, R)
    quitar(frente, rbox(-0.1, in_w, in_h, front_in + 0.1, R - WALL))
    # columnas de los 4 tornillos
    z0, h = CIERRE_Z + 0.2, D - CIERRE_Z - 0.2
    partes_col = []
    for x, y in esquinas:
        sx, sy = (1 if x > 0 else -1), (1 if y > 0 else -1)
        partes_col += [vcyl(x, y, z0, D, 4.4),
                       box(x + sx * 3.5, y, z0, 7, 8.8, h),
                       box(x, y + sy * 3.5, z0, 8.8, 7, h)]
    columnas = unir(partes_col)
    tb.booleanOperation(columnas, rbox(0, W_EXT, H_EXT, D, R), INT)
    tb.booleanOperation(frente, columnas, U)
    for x, y in esquinas:
        quitar(frente, vcyl(x, y, CIERRE_Z, 19.0, 1.3))   # ciego: la cara del frente queda lisa
    # lengüeta que aprieta el empaque
    tb.booleanOperation(frente, anillo(-1.0, 1.0, 1.2, 2.4), U)
    # ventana
    quitar(frente, box(0, ventana_y, front_in - 1, AA_W + 1.4, AA_H + 1.4, WALL + 2))
    # guías del protector: se mete por dentro y se pega con silicón en todo el borde
    for sx in (-1, 1):
        tb.booleanOperation(frente, box(sx * (MICA_W / 2 + 0.9), PCB_CY, front_in - 2.5, 1.2, 40, 2.5), U)
    tb.booleanOperation(frente, box(0, PCB_CY - MICA_H / 2 - 0.9, front_in - 2.5, 24, 1.2, 2.5), U)
    # 4 postes para atornillar la pantalla (M2x6 autorroscante, desde atrás; hueco guía de 1.7 mm)
    for x, y in agujeros:
        tb.booleanOperation(frente, vcyl(x, y, front_in - poste, front_in, 2.2), U)
        tb.booleanOperation(frente, refuerzo(x, y, front_in - 1.5, front_in, 2.2, 2.8), U)
        quitar(frente, vcyl(x, y, front_in - poste - 1, front_in - poste + 4.6, 0.85))
    # ---------- TEXTOS grabados 0.6 mm ----------
    cp_txt = componente('Letras (otro color)')

    def texto(s, y, h, rgb):
        pi = cp_txt.constructionPlanes.createInput()
        pi.setByOffset(cp_txt.xYConstructionPlane, adsk.core.ValueInput.createByReal((D - 0.6) / 10))
        plano = cp_txt.constructionPlanes.add(pi)
        sk = cp_txt.sketches.add(plano)
        ti = sk.sketchTexts.createInput2(s, h / 10)
        ti.setAsMultiLine(P(-3.2, (y - h) / 10, 0), P(3.2, (y + h) / 10, 0),
                          adsk.core.HorizontalAlignments.CenterHorizontalAlignment,
                          adsk.core.VerticalAlignments.MiddleVerticalAlignment, 0)
        ti.fontName = 'Arial'
        ti.textStyle = adsk.fusion.TextStyles.TextStyleBold
        t = sk.sketchTexts.add(ti)
        ex = cp_txt.features.extrudeFeatures.addSimple(
            t, adsk.core.ValueInput.createByReal(0.06),
            adsk.fusion.FeatureOperations.NewBodyFeatureOperation)
        hechos = [ex.bodies.item(i) for i in range(ex.bodies.count)]
        copias = [tb.copy(b) for b in hechos]
        for b in hechos:
            b.deleteMe()
        sk.isVisible = False
        plano.isLightBulbOn = False
        for c in copias:
            quitar(frente, tb.copy(c))
            agregar(cp_txt, c, 'letra', rgb)

    texto('ChidoPago', 54.5, 7.5, OSCURO)
    texto('Paga con CoDi', -34, 6.0, OSCURO)

    cp_f = componente('Frente')
    b_frente = agregar(cp_f, frente, 'frente', BLANCO)

    # ---------- TAPA ----------
    tapa = rbox(-TAPA, W_EXT, H_EXT, TAPA, R)
    quitar(tapa, anillo(-1.4, 1.5, 0.8, 2.8))          # canal del empaque
    for x, y in esquinas:
        torre = vcyl(x, y, 0, CIERRE_Z, 3.8)
        tb.booleanOperation(torre, refuerzo(x, y, 0, 1.5, 5.3, 3.8), U)
        tb.booleanOperation(torre, rbox(0, in_w - 0.4, in_h - 0.4, CIERRE_Z, R - WALL - 0.2), INT)
        tb.booleanOperation(tapa, torre, U)
        # tornillo de cierre: paso y hueco para la cabeza, por detrás (la cabeza queda a ras)
        quitar(tapa, vcyl(x, y, -TAPA - 1, CIERRE_Z + 1, 1.7), vcyl(x, y, -TAPA - 1, 0.2, 3.2))
    # tornillos de montaje: torres en la tapa con hoyo ciego, abierto solo por detrás
    for x, y in MONTAJE:
        tb.booleanOperation(tapa, vcyl(x, y, 0, 7, 4.0), U)
        tb.booleanOperation(tapa, refuerzo(x, y, 0, 2.0, 6.0, 4.0), U)
        quitar(tapa, vcyl(x, y, -TAPA - 1, 6.5, 1.3))
    # placa (contorno redondeado, `extra` mm hacia afuera): sirve para los apoyos y para la placa de referencia
    def placa_redonda(z0, z1, extra=0.0):
        r = PERF_R + extra
        w, h = PERF_W + 2 * extra, PERF_H + 2 * extra
        partes = [box(0, PERF_CY, z0, w - 2 * r, h, z1 - z0), box(0, PERF_CY, z0, w, h - 2 * r, z1 - z0)]
        for sx in (-1, 1):
            for sy in (-1, 1):
                partes.append(vcyl(sx * (PERF_W / 2 - PERF_R), PERF_CY + sy * (PERF_H / 2 - PERF_R), z0, z1, r))
        return unir(partes)

    # placa: 4 apoyos con guías en L que siguen el redondeo de la esquina (fijar con un punto de silicón).
    # Abajo (hasta PERF_Z) es sólido y sostiene la placa; arriba queda solo la pared, a HOLG de la placa.
    alto_guia = PERF_Z + PERF_T + 0.8
    for sx in (-1, 1):
        for sy in (-1, 1):
            x, y = sx * PERF_W / 2, PERF_CY + sy * PERF_H / 2
            lado = 5 + HOLG + 2.0                      # cada pata: 5 mm hacia adentro + holgura + pared
            zona = box(x + sx * (HOLG + 2.0 - 5) / 2, y + sy * (HOLG + 2.0 - 5) / 2, 0, lado, lado, alto_guia)
            g = placa_redonda(0, alto_guia, HOLG + 2.0)
            tb.booleanOperation(g, zona, INT)
            quitar(g, placa_redonda(PERF_Z, alto_guia + 1, HOLG))
            tb.booleanOperation(tapa, g, U)
    # el cable entra por detrás; puente para sujetarlo con un cincho y que un jalón no llegue a la bornera
    quitar(tapa, vcyl(0, CABLE_Y, -TAPA - 1, 1, CABLE_D / 2))
    tb.booleanOperation(tapa, box(13, CABLE_Y, 0, 7, 9, 5.2), U)
    quitar(tapa, box(14, CABLE_Y, 0.8, 11, 3.5, 2.2))
    cp_t = componente('Tapa')
    b_tapa = agregar(cp_t, tapa, 'tapa', OSCURO)

    # ---------- PIEZAS DE REFERENCIA (no se imprimen): cada una es su componente, en subensambles ----------
    cp_pant = componente('Pantalla ST7789')
    cp_perf = componente('Placa perforada (ensamble)')
    cp_torn = componente('Tornillos de cierre M3x12')
    arriba = PERF_Z + PERF_T
    x0, y0 = -PERF_W / 2, PERF_CY - PERF_H / 2   # esquina inferior izquierda de la perforada

    def pieza(nombre, x, y, w, h, alt, rgb):
        """x, y = esquina inferior izquierda medida sobre la placa perforada."""
        return suelta(cp_perf, nombre, box(x0 + x + w / 2, y0 + y + h / 2, arriba, w, h, alt), rgb)

    pantalla = box(0, PCB_CY, pcb_back, PCB_W, PCB_H, PCB_T)
    for x, y in agujeros:
        quitar(pantalla, vcyl(x, y, pcb_back - 1, pcb_back + PCB_T + 1, 1.0))   # agujero de 2.0 mm
    refs = [
        suelta(cp_pant, 'placa pantalla', pantalla, VERDE),
        suelta(cp_pant, 'cristal', box(0, PCB_CY, pcb_back + PCB_T, 42.7, 61.1, LCD_T), OSCURO),
        suelta(cp_perf, 'placa perforada', placa_redonda(PERF_Z, PERF_Z + PERF_T), VERDE),
        pieza('bornera 4 polos', 15, 2, 20, 8, 10, VERDE),
        pieza('fusible', 8, 12, 8, 4, 8, (210, 170, 40)),
        pieza('diodo', 30, 12.5, 9, 3, 3, OSCURO),
        pieza('regulador LM2596', 3.5, 19, 43, 21, 14, GRIS),
        pieza('ESP32-S3 (USB a la izquierda)', 1.5, 46, 23.5, 18, 4.5, OSCURO),
        pieza('resistencia', 28, 59, 10, 2.5, 2.5, (200, 170, 120)),
        pieza('4N25 NA', 38, 52, 9, 7, 4, OSCURO),
        pieza('resistencia NC', 28, 55, 8, 2.5, 2.5, (200, 170, 120)),
        pieza('reed (modo técnico)', 47, 22, 2.5, 14, 2.5, (210, 170, 40)),
        pieza('4N25 NC', 38, 42.5, 9, 7, 4, OSCURO),
    ]
    acrilico = box(0, PCB_CY, front_in - MICA_T, MICA_W, MICA_H, MICA_T)
    for x, y in agujeros:
        quitar(acrilico, vcyl(x, y, front_in - MICA_T - 1, front_in + 1, MICA_AG / 2))
    b_mica = suelta(None, 'protector acrílico 3 mm', acrilico, (190, 225, 245))
    b_mica.opacity = 0.25

    # ---------- REDONDEOS ----------
    def cara_plana(cuerpo, z):
        """La cara plana más grande a la altura z."""
        caras = [f for f in cuerpo.faces
                 if abs(f.boundingBox.minPoint.z - z / 10) < 1e-4 and abs(f.boundingBox.maxPoint.z - z / 10) < 1e-4]
        return max(caras, key=lambda f: f.area)

    def bordes(cara, exterior):
        return [e for lazo in cara.loops if lazo.isOuter == exterior for e in lazo.edges]

    def redondear(cp, aristas, r, nombre):
        coleccion = adsk.core.ObjectCollection.create()
        for e in aristas:
            coleccion.add(e)
        fi = cp.features.filletFeatures
        entrada = fi.createInput()
        entrada.edgeSetInputs.addConstantRadiusEdgeSet(coleccion, adsk.core.ValueInput.createByReal(r / 10), True)
        fi.add(entrada)
        print('redondeo', nombre, r, 'mm,', len(aristas), 'aristas')

    def intentar(cp, buscar, radios, nombre):
        """Fusion no siempre puede con el radio mayor: se prueba el siguiente y se avisa."""
        for r in radios:
            try:
                redondear(cp, buscar(), r, nombre)
                return
            except RuntimeError as err:
                print('no se pudo', nombre, r, str(err).split('\n')[0][:90])

    # frente: canto visible y unión interior de las paredes con la cara
    intentar(cp_f, lambda: bordes(cara_plana(b_frente, D), True), (2.5, 2.0, 1.5), 'canto del frente')
    intentar(cp_f, lambda: bordes(cara_plana(b_frente, front_in), True), (1.5, 1.0, 0.6), 'unión interior del frente')
    def borde_ventana():
        for lazo in cara_plana(b_frente, D).loops:
            aristas = [e for e in lazo.edges]
            xs = [v for e in aristas for v in (e.boundingBox.minPoint.x, e.boundingBox.maxPoint.x)]
            if not lazo.isOuter and abs((max(xs) - min(xs)) * 10 - (AA_W + 1.4)) < 0.05:
                return aristas
        raise RuntimeError('ventana no encontrada')
    intentar(cp_f, borde_ventana, (1.2, 0.8), 'borde de la ventana')
    # tapa: entrada del cable sin filo (las bases llevan refuerzos cónicos)
    intentar(cp_t, lambda: [e for e in bordes(cara_plana(b_tapa, -TAPA), False)
                            if abs(e.boundingBox.maxPoint.x - CABLE_D / 20) < 1e-3], (1.5, 1.0), 'entrada del cable')
    intentar(cp_t, lambda: bordes(cara_plana(b_tapa, -TAPA), True), (0.8, 0.5), 'canto de la tapa')

    # base de los apoyos de la placa: la tapa se imprime sobre la cama y una esquina viva ahí se parte en la capa
    def base_apoyos(con_torres):
        elegidas = []
        for lazo in cara_plana(b_tapa, 0).loops:
            if lazo.isOuter:
                continue
            for e in lazo.edges:
                ev = e.evaluator
                _, a, b = ev.getParameterExtents()
                _, p = ev.getPointAtParameter((a + b) / 2)
                px, py = p.x * 10, p.y * 10
                cerca = any(abs(px - sx * PERF_W / 2) < 8.5 and abs(py - (PERF_CY + sy * PERF_H / 2)) < 8.5
                            for sx in (-1, 1) for sy in (-1, 1))
                # el cono de las torres de montaje ya es su propio redondeo
                torre = any(abs(math.hypot(px - mx, py - my) - 6.0) < 0.1 for mx, my in MONTAJE)
                if cerca and (con_torres or not torre):
                    elegidas.append(e)
        return elegidas

    hecho = False
    for con_torres in (False, True):
        for r in (1.5, 1.0, 0.6):
            try:
                redondear(cp_t, base_apoyos(con_torres), r, 'base de los apoyos de la placa')
                hecho = True
                break
            except RuntimeError as err:
                print('no se pudo base de los apoyos', r, 'con torres' if con_torres else '', str(err).split('\n')[0][:90])
        if hecho:
            break

    # ---------- DETALLE DE LA PANTALLA (de las fotos) ----------
    def det(nombre, x, y, z, w, h, d, rgb):
        """x, y respecto al centro de la placa de la pantalla; z = cara de abajo."""
        refs.append(suelta(cp_pant, nombre, box(x, PCB_CY + y, z, w, h, d), rgb))

    metal, negro, naranja = (205, 208, 212), (25, 25, 28), (200, 130, 40)
    frente_pcb = pcb_back + PCB_T
    for sx in (-1, 1):                       # pestañas metálicas a los lados del cristal
        for y in (-23.3, 23.3):
            det('pestaña', sx * (PCB_W / 2 - 0.65), y, frente_pcb, 1.2, 6.5, LCD_T - 0.8, metal)
    det('soldaduras de los pines', 0, 33.4, frente_pcb, 20.5, 2.4, 2.0, metal)
    det('plástico de los pines', 0, 33.4, pcb_back - 2.5, 20.5, 2.5, 2.5, negro)
    det('conectores Dupont', 0, 33.4, pcb_back - 16.5, 20.5, 2.6, 14.0, negro)
    det('conector de la cinta', 0, -17.0, pcb_back - 2.2, 17.0, 5.5, 2.2, (235, 232, 220))
    det('cinta naranja', 0, -26.0, pcb_back - 1.2, 12.0, 12.5, 1.2, naranja)

    # tornillos de cierre M3x12, para ver dónde van
    for i, (x, y) in enumerate(esquinas):
        t_ = unir([vcyl(x, y, 0.2 - 3.0, 0.2, 2.75), vcyl(x, y, 0.2, 12.2, 1.3)])
        refs.append(suelta(cp_torn, 'tornillo de cierre %d' % (i + 1), t_, (200, 200, 205)))

    # ---------- REVISIÓN DE PIEZAS (un choque no avisa si algo FALTA) ----------
    def hay(cuerpo, x, y, z):
        return cuerpo.pointContainment(P(x / 10, y / 10, z / 10)) == adsk.fusion.PointContainment.PointInsidePointContainment

    faltan = []
    for x, y in esquinas:
        ix, iy = x - (2.4 if x > 0 else -2.4), y   # un punto de la pared de cada torre, hacia adentro
        if not hay(b_tapa, ix, iy, CIERRE_Z - 1):
            faltan.append('torre de cierre en la tapa %g,%g' % (x, y))
        if not hay(b_frente, ix, iy, 10):
            faltan.append('columna en el frente %g,%g' % (x, y))
        if hay(b_tapa, x, y, 2) or hay(b_frente, x, y, 10):
            faltan.append('hoyo tapado %g,%g' % (x, y))
    for x, y in MONTAJE:
        if not hay(b_tapa, x + 2.4, y, 4):
            faltan.append('torre de montaje %g,%g' % (x, y))
    for x, y in agujeros:
        if not hay(b_frente, x + (1.8 if x < 0 else -1.8), y, front_in - 4):
            faltan.append('poste de pantalla %g,%g' % (x, y))
    for sx in (-1, 1):
        for sy in (-1, 1):
            x, y = sx * PERF_W / 2, PERF_CY + sy * PERF_H / 2
            if not (hay(b_tapa, x - sx * 1, y - sy * 1, PERF_Z - 1) and hay(b_tapa, x + sx * 1.3, y - sy * 2, PERF_Z + 1)):
                faltan.append('guía de la placa %g,%g' % (x, y))
    print('piezas:', faltan or 'completas')

    # ---------- REVISIÓN DE CHOQUES ----------
    revisar = [b_frente, b_tapa, b_mica] + refs
    choques = []
    for i, a in enumerate(revisar):
        for b in revisar[i + 1:]:
            x = tb.copy(a)
            tb.booleanOperation(x, tb.copy(b), INT)
            vol = x.volume * 1000 if x.faces.count else 0
            if vol > 0.5:
                choques.append('%s / %s: %.1f mm3' % (a.name, b.name, vol))
    print('choques:', choques or 'ninguno')
    print('trozos frente/tapa:', b_frente.lumps.count, b_tapa.lumps.count)

    # ---------- PLANTILLA para perforar la máquina (imprimir al 100 %) ----------
    m = 10
    o = ['<svg xmlns="http://www.w3.org/2000/svg" width="%gmm" height="%gmm" viewBox="0 0 %g %g">'
         % ((W_EXT + 2 * m, H_EXT + 2 * m) * 2),
         '<g fill="none" stroke="#000" stroke-width="0.25">',
         '<rect x="%g" y="%g" width="%g" height="%g" rx="%g"/>' % (m, m, W_EXT, H_EXT, R)]
    cx, cy = m + W_EXT / 2, m + H_EXT / 2
    for x, y, d in [(x, y, 3.5) for x, y in MONTAJE] + [(0, CABLE_Y, CABLE_D)]:
        px, py = cx + x, cy - y
        o.append('<circle cx="%g" cy="%g" r="%g"/>' % (px, py, d / 2))
        o.append('<path d="M%g %gh%gM%g %gv%g"/>' % (px - d / 2 - 2, py, d + 4, px, py - d / 2 - 2, d + 4))
    o.append('</g><g font-family="Arial" font-size="3.5" text-anchor="middle">')
    for y, t in [(30, 'ARRIBA'), (-8, '4 agujeros de 3.5 mm'), (-14, '1 agujero de 12 mm (cable)'),
                 (-24, 'Imprime al 100 %: el contorno'), (-29, 'debe medir %g x %g mm' % (W_EXT, H_EXT))]:
        o.append('<text x="%g" y="%g">%s</text>' % (cx, cy - y, t))
    o.append('</g></svg>')
    with open(os.path.join(CARPETA, 'plantilla.svg'), 'w', encoding='utf-8') as f:
        f.write('\n'.join(o))

    # ---------- PLANTILLA del acrílico (imprimir al 100 %) ----------
    m = 8
    o = ['<svg xmlns="http://www.w3.org/2000/svg" width="%gmm" height="%gmm" viewBox="0 0 %g %g">'
         % ((MICA_W + 2 * m, MICA_H + 2 * m) * 2),
         '<g fill="none" stroke="#000" stroke-width="0.25">',
         '<rect x="%g" y="%g" width="%g" height="%g"/>' % (m, m, MICA_W, MICA_H)]
    for x, y in agujeros:
        px, py = m + MICA_W / 2 + x, m + MICA_H / 2 - (y - PCB_CY)
        o.append('<circle cx="%g" cy="%g" r="%g"/>' % (px, py, MICA_AG / 2))
        o.append('<path d="M%g %gh%gM%g %gv%g"/>' % (px - 5, py, 10, px, py - 5, 10))
    o.append('</g><g font-family="Arial" font-size="3.2" text-anchor="middle">')
    for y, t in [(8, 'Acrílico 3 mm'), (1, '%g x %g mm' % (MICA_W, MICA_H)), (-6, '4 agujeros de %g mm' % MICA_AG),
                 (-14, 'Imprime al 100 %')]:
        o.append('<text x="%g" y="%g">%s</text>' % (m + MICA_W / 2, m + MICA_H / 2 - y, t))
    o.append('</g></svg>')
    with open(os.path.join(CARPETA, 'protector.svg'), 'w', encoding='utf-8') as f:
        f.write('\n'.join(o))

    # lo mismo en DXF (mm, capa CORTE) para el corte: contorno y 4 agujeros, con el origen en la esquina
    dxf = ['0', 'SECTION', '2', 'HEADER', '9', '$INSUNITS', '70', '4', '0', 'ENDSEC', '0', 'SECTION', '2', 'ENTITIES']
    esq = [(0, 0), (MICA_W, 0), (MICA_W, MICA_H), (0, MICA_H)]
    for (xa, ya), (xb, yb) in zip(esq, esq[1:] + esq[:1]):
        dxf += ['0', 'LINE', '8', 'CORTE', '10', '%g' % xa, '20', '%g' % ya, '11', '%g' % xb, '21', '%g' % yb]
    for x, y in agujeros:
        dxf += ['0', 'CIRCLE', '8', 'CORTE', '10', '%g' % round(MICA_W / 2 + x, 3),
                '20', '%g' % round(MICA_H / 2 + (y - PCB_CY), 3), '40', '%g' % (MICA_AG / 2)]
    dxf += ['0', 'ENDSEC', '0', 'EOF']
    with open(os.path.join(CARPETA, 'protector.dxf'), 'w', encoding='utf-8') as f:
        f.write('\n'.join(dxf) + '\n')

    # ---------- EXPORTAR ----------
    os.makedirs(SALIDA, exist_ok=True)
    em = design.exportManager

    def stl(entidad, nombre):
        ruta = os.path.join(SALIDA, nombre + '.stl')
        op = em.createSTLExportOptions(entidad, ruta)
        op.meshRefinement = adsk.fusion.MeshRefinementSettings.MeshRefinementHigh
        em.execute(op)
        print('exportado', nombre, os.path.getsize(ruta))

    stl(b_frente, 'frente')
    stl(b_tapa, 'tapa')

    # multicolor: un cuerpo por color, ya volteado con la cara frontal sobre la cama
    voltear = adsk.core.Matrix3D.create()
    voltear.setToRotation(3.141592653589793, V(0, 1, 0), P(0, 0, 0))
    voltear.translation = V(0, 0, D / 10)

    def por_color(rgb):
        marca = 'cp_%d_%d_%d' % rgb
        total = unir([tb.copy(b) for b in cp_txt.bRepBodies if b.appearance.name == marca])
        tb.transform(total, voltear)
        return total

    blanco = tb.copy(b_frente)
    tb.transform(blanco, voltear)
    cp_m = componente('Frente multicolor')
    piezas_color = [agregar(cp_m, blanco, 'frente_blanco', BLANCO),
                    agregar(cp_m, por_color(OSCURO), 'letras_negro', OSCURO)]
    SALIDA_COLOR = os.path.join(SALIDA, 'multicolor')
    os.makedirs(SALIDA_COLOR, exist_ok=True)
    for b in piezas_color:
        stl(b, os.path.join('multicolor', b.name))
    em.execute(em.createC3MFExportOptions(cp_m, os.path.join(SALIDA_COLOR, 'frente_multicolor.3mf')))
    root.occurrences.item(root.occurrences.count - 1).isLightBulbOn = False

    # marco de prueba: solo la zona de la pantalla, para verificar medidas antes de imprimir todo
    prueba = tb.copy(b_frente)
    tb.booleanOperation(prueba, box(0, PCB_CY, pcb_back, MICA_W + 6, MICA_H + 6, alto + WALL), INT)
    cp_p = componente('Marco de prueba')
    stl(agregar(cp_p, prueba, 'marco de prueba', GRIS), 'marco_prueba')
    root.occurrences.item(root.occurrences.count - 1).isLightBulbOn = False

    # ---------- PIEZAS INDIVIDUALES Y ENSAMBLE ----------
    # un STL por pieza, ya en su lugar del ensamble (importados juntos quedan armados)
    ayuda = ('Frente multicolor', 'Marco de prueba')
    carpeta_p = os.path.join(SALIDA, 'piezas')
    os.makedirs(carpeta_p, exist_ok=True)
    for f in os.listdir(carpeta_p):
        if f.endswith('.stl'):
            os.remove(os.path.join(carpeta_p, f))
    hojas = [o for o in root.allOccurrences
             if o.component.bRepBodies.count and o.component.name not in ayuda]
    for o in hojas:
        stl(o.component, os.path.join('piezas', o.component.name.replace(' ', '_').replace('/', '-')))
    print('piezas individuales:', len(hojas))
    # ensamble completo (lo oculto no se exporta)
    em.execute(em.createSTEPExportOptions(os.path.join(SALIDA, 'ensamble.step'), root))
    em.execute(em.createC3MFExportOptions(root, os.path.join(SALIDA, 'ensamble.3mf')))
    em.execute(em.createFusionArchiveExportOptions(os.path.join(SALIDA, 'ensamble.f3d'), root))
    print('ensamble exportado')

    vp = app.activeViewport
    cam = vp.camera
    cam.isSmoothTransition = False
    cam.cameraType = adsk.core.CameraTypes.OrthographicCameraType
    cam.target = P(0, 0, 0)
    cam.eye = P(30, 12, 80)
    cam.upVector = V(0, 1, 0)
    vp.camera = cam
    vp.fit()


crear()
