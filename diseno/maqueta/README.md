# Maqueta compacta (para grabar de frente)

Fachada de 26 × 38 cm sobre una base de 20 cm de fondo, abierta por detrás. MDF de **3 mm**, 2 hojas de 60 × 40 cm: la 1 lleva las dos capas de la fachada y la 2 la base y los apoyos.
Todo sale de `maqueta.py` (cambia las medidas arriba y vuelve a ejecutar).

## Antes de cortar, mide
| Qué | Variable | Supuesto |
|---|---|---|
| Grosor del MDF | `T` | 3 mm |
| Rosca de los botones | `BOTON_D` | 28 mm |
| Manguera (solo con bomba) | `MANGUERA_D` | 8.2 mm |

**Prueba el hueco del monedero:** imprime `plantilla_monedero.pdf` al 100 %, recórtala en cartón y monta ahí el frente y el cuerpo. Si no entra, cambia `MON_HUECO`.

## Monedero ICT UCAES
Se atornilla el frente a la fachada y el cuerpo se engancha por detrás con sus clips. Debe quedar vertical (máximo 3°).

| Cable (arnés WEL-RMS03) | Conexión |
|---|---|
| Rojo | +12 V |
| **Naranja** | GND (unido al GND del ESP32) |
| Azul (crédito) | GPIO4, con 10 kΩ a 3V3. Directo, sin 4N25: es salida de drenador abierto |
| Verde (inhibir) | sin conectar; si el LED del monedero queda naranja, a GND |
| Amarillo (contador) | sin conectar |

Antes de unir el azul al ESP32, enciende el monedero y mide azul contra GND: debe marcar cerca de 0 V. Si marca 5 o 12 V, no lo conectes.
Interruptor 8 en *Normal Open*. Los pulsos por moneda se leen en la etiqueta lateral.

## Archivos
- Corte: `laser/hoja1.dxf` y `hoja2.dxf`, unidades en mm, todas las líneas son de corte.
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
