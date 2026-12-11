# PCB del módulo ChidoPago (fresada, una sola cara)

50 × 70 mm, cabe en la carcasa. Cobre solo por abajo; los componentes van arriba.
Abre `chidopago.kicad_pro` en KiCad 10.

## Antes de fresar: mide tus piezas

Imprime `guia_montaje.pdf` al 100 % y pon las piezas encima. Medidas supuestas:

| Pieza | Supuesto |
|---|---|
| ESP32-S3 Super Mini | 15.24 mm entre las dos filas de pines |
| MP1584EN | agujeros a ±9.3 mm (largo) y ±6.7 / ±4.2 mm (ancho) desde el centro, estimados de una foto |
| PTC | 5.08 mm entre patas |
| Bornera | 5.0 mm entre polos |

Si algo no coincide, cambia el valor al inicio de `generar.py` y vuelve a generar.

## CNC (carpeta `cnc/`)

- `chidopago-B_Cu.gbl`: pistas y logo. Es la cara de abajo: **espéjalo** en el programa del CNC.
- `chidopago.drl`: taladros (espejar igual que el cobre).
- `chidopago-Edge_Cuts.gm1`: contorno (corte).

Reglas: pista de señal 1.0 mm, potencia 1.5 mm, separación 0.8 mm. Las pistas salen con una
fresa de hasta 0.8 mm; el "$" del logo es más fino y pide punta en V (grabado).

## Armado

1. Primero los puentes `P1`…`P5`: alambre aislado, en línea recta, **por arriba** (el lado sin cobre). Se ven en la guía; donde dos se cruzan, uno pasa encima del otro.
2. Resistencias, diodo (la raya como dice la guía), 4N25 (el punto de la pieza junto al `*1` de la guía; están girados distinto), PTC, bornera y pines.
3. El MP1584EN y el ESP32 van **elevados sobre pines**: debajo de ellos pasan puentes.
4. **Antes de poner el ESP32**, alimenta la placa y ajusta el MP1584EN a 5.0 V con multímetro.
5. Modo técnico: con el botón BOOT del propio ESP32 (mantener ~5 s), abriendo la carcasa. No lleva reed ni
   botón externo a propósito: en modo técnico el Bluetooth no pide contraseña.
6. La pantalla se conecta por nombre (RES, DC, CS, SDA, SCL, VCC, GND, BL), no por posición.

Entrada máxima del MP1584EN: 28 V de corriente continua.

## Conexión al monedero SR-1213

Monedero unimoneda de 12 V con moneda de muestra de $1 (1 pulso por peso). Sin cortar cables de la máquina:

| Bornera J1 | Cable del SR-1213 |
|---|---|
| +12V | rojo (+12 V), en paralelo |
| GND | negro (tierra), en paralelo |
| MAQ | blanco (señal), en paralelo: el blanco sigue llegando a la máquina |
| MON | sin conectar |

- Selector del monedero en **N.O.** y en la app el módulo en **NA**. En N.C. el monedero da pulsos sin parar
  y la conexión en paralelo no funciona.
- Velocidad del monedero en **medium**. El firmware usa 50 ms de pulso y 50 ms de separación; mide el pulso
  real del monedero y, si es distinto, ajústalo desde la app del técnico.

## Modelos 3D y choques

Cada huella lleva un modelo sencillo (carpeta `3d/`, medidas aproximadas en `modelos3d.py`); en KiCad se ve
con `Alt+3`. Al generar se revisan choques entre piezas y puentes y la altura dentro de la carcasa
(la pieza más alta es el conector de pantalla con sus jumpers: 16.5 de 18.4 mm).

## Regenerar

`generar.py` sobrescribe la placa y el esquema (se pierden los cambios hechos a mano):

```bash
/Applications/KiCad/KiCad.app/Contents/Frameworks/Python.framework/Versions/Current/bin/python3 -B generar.py
```
