#!/bin/sh
# Vista previa de las pantallas sin hardware. Uso: ./run.sh <carpeta_salida>  (requiere `pio run` antes; Pillow para el PNG)
set -e
HERE=$(cd "$(dirname "$0")" && pwd); FW="$HERE/../.."; OUT=${1:?carpeta de salida}
L="$FW/.pio/libdeps/esp32s3/LovyanGFX/src"
mkdir -p "$OUT/obj/stub/SDL2"
# LovyanGFX solo necesita que "exista" SDL para compilar en la computadora; no se usa ventana.
printf '#pragma once\n#define SDL_h_\n' > "$OUT/obj/stub/SDL2/SDL.h"; : > "$OUT/obj/stub/SDL2/SDL_main.h"
for f in "$L"/lgfx/utility/*.c; do cc -O1 -w -I"$L" -c "$f" -o "$OUT/obj/$(basename "$f").o"; done
for f in lgfx_v1 lgfx_fonts LGFXBase; do c++ -std=gnu++17 -O1 -w -I"$OUT/obj/stub" -I"$L" -c "$L/lgfx/v1/$f.cpp" -o "$OUT/obj/$f.o"; done
for f in "$L"/lgfx/Fonts/efont/*.c "$L"/lgfx/Fonts/IPA/*.c; do o="$OUT/obj/$(basename "$f").o"; [ -f "$o" ] || cc -O1 -w -I"$L" -c "$f" -o "$o"; done
# De los paneles solo hace falta la base común (el sprite hereda de ella).
printf '#define LGFX_V1_IMPLEMENTATION\n#include <lgfx/v1/panel/Panel_Device.inl>\n' > "$OUT/obj/panel.cc"
c++ -std=gnu++17 -O1 -w -I"$OUT/obj/stub" -I"$L" -c "$OUT/obj/panel.cc" -o "$OUT/obj/panel.o"
c++ -std=gnu++17 -O1 -DUI_HOST -I"$OUT/obj/stub" -I"$L" -I"$FW/src" -I"$FW/lib/logic" "$HERE/preview.cpp" "$OUT"/obj/*.o -o "$OUT/obj/preview"
if [ -n "$2" ]; then exec "$OUT/obj/preview" "$OUT" "$2" "${3:-240}" "${4:-320}"; fi  # solo la pantalla capturada
"$OUT/obj/preview" "$OUT"
"${PYTHON:-python3}" "$HERE/montage.py" "$OUT" && echo "$OUT/pantallas.png"
