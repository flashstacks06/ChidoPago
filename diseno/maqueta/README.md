# Maqueta compacta (para grabar de frente)

Fachada de 26 × 38 cm sobre una base de 20 cm de fondo, abierta por detrás. MDF de **2.5 mm**, 2 hojas de 60 × 40 cm: la 1 lleva las dos capas de la fachada y la 2 la base y los apoyos.
Todo sale de `maqueta.py` (cambia las medidas arriba y vuelve a ejecutar).

## Antes de cortar, mide
| Qué | Variable | Supuesto |
|---|---|---|
| Grosor del MDF | `T` | 2.5 mm (mide el real: las ranuras miden `T`) |
| Rosca de los botones | `BOTON_D` | 28 mm |
| Manguera (solo con bomba) | `MANGUERA_D` | 8.2 mm |

**Prueba el hueco del monedero:** imprime `plantilla_monedero.pdf` al 100 %, recórtala en cartón y monta ahí el frente y el cuerpo. Si no entra, cambia `MON_HUECO`.

## Monedero SR-1213
Unimoneda de 12 V con moneda de muestra de **$1** (va en el compartimento "REPLACE COIN"): 1 pulso por peso.
Se atornilla el frente a la fachada desde atrás. Del plano del vendedor: frente **64 × 130** y **143** de fondo total.
Los tornillos (50 × 116 entre centros, 4 agujeros en las esquinas) y el cuerpo (38 × 120) están **estimados de la
foto**: mídelos y corrige `MON_TORNILLOS`, `MON_CUERPO` y `MON_HUECO` antes de cortar.

| Cable | Conexión |
|---|---|
| Rojo | +12 V |
| Negro | GND (unido al GND del ESP32) |
| Blanco (pulsos) | GPIO4, con 10 kΩ a 3V3 |

Antes de unir el blanco al ESP32, enciende el monedero y mide blanco contra GND: si marca 5 o 12 V, no lo conectes
directo (necesita un divisor o un opto).
Selector en **N.O.** (en N.C. da pulsos sin parar) y velocidad en **medium**.

## Archivos
- Corte: `laser/todas_las_piezas.dxf`, todas las piezas juntas en **78.6 × 38 cm** (3 mm entre piezas; los soportes encajados por la diagonal), escala 1:1 en mm. Si solo hay hojas de 60 × 40 cm, usa `hoja1.dxf` y `hoja2.dxf`. Todas las líneas son de corte. Los DXF los escribe **Fusion** (al correr `maqueta.py` desde Fusion), proyectando las caras reales de los paneles; con `python3 maqueta.py` solo salen los SVG y unos DXF de respaldo.
- Adhesivo: `arte/arte_frontal.pdf`, tabloide, **al 100 %**.
- Impresión: `stl/barra_pantalla` (×2, necesarias), `marco_pantalla` (acabado), `cano` (solo con bomba).

## Armado
1. Pega las dos capas de la fachada, bien alineadas y bajo peso.
1. Pega el adhesivo en la fachada y recorta los huecos con cúter.
2. Pega la fachada a la base y los dos soportes por detrás.
3. Atornilla las barras a la pantalla (M2.5×6, pines arriba), centra la imagen en la ventana y pégalas al MDF.
4. Monta botones, monedero y módulo (sus tornillos van desde atrás).

## Electrónica y agua
- La electrónica se pega atrás, en la fachada. **El recipiente y la bomba van fuera de la base**, detrás: no salen en cámara.
- Relé de 2 canales, se usa IN1: quita el puente JD-VCC; VCC → 3V3, JD-VCC → 5 V, GND → GND, IN1 → GPIO1.
- COM → 5 V. De NO a GND: la bomba y, en paralelo, 330 Ω + LED. Sin bomba queda solo el LED; el código no cambia.
