#!/usr/bin/env python3
"""Genera src/fonts_inter.h (Inter suavizada, formato VLW de LovyanGFX) desde la fuente de la app.

Uso: python3 tools/gen_fonts.py   (necesita Pillow). Inter es de Rasmus Andersson, licencia SIL OFL 1.1.
"""
import struct
from pathlib import Path
from PIL import ImageFont

ROOT = Path(__file__).resolve().parents[2]
TTF = ROOT / "chidopago_app/assets/fonts/Inter.ttf"
OUT = ROOT / "firmware/src/fonts_inter.h"

TEXT = "".join(map(chr, range(33, 127))) + "¡¿·°ÁÉÍÓÚÜÑáéíóúüñ’“”…"
# nombre, tamaño en px, peso, caracteres
FONTS = [("inter12", 12, 600, TEXT), ("inter15", 15, 700, TEXT), ("inter19", 19, 800, TEXT),
         ("inter28", 28, 800, TEXT), ("inter64", 64, 800, "$0123456789")]


def vlw(size, weight, chars):
    font = ImageFont.truetype(str(TTF), size)
    # Ejes de la fuente variable: tamaño óptico y peso.
    font.set_variation_by_axes([max(14, min(32, size)), weight])
    ascent = -font.getbbox("d", anchor="ls")[1]
    descent = font.getbbox("p", anchor="ls")[3]
    heads, bitmaps = b"", b""
    chars = sorted(set(chars))
    for ch in chars:
        x0, y0, x1, y1 = font.getbbox(ch, anchor="ls")
        mask = font.getmask(ch, mode="L", anchor="ls")
        w, h = mask.size
        assert (w, h) == (x1 - x0, y1 - y0), (ch, mask.size, (x0, y0, x1, y1))
        heads += struct.pack(">7i", ord(ch), h, w, round(font.getlength(ch)), -y0, x0, 0)
        bitmaps += bytes(mask)
    return struct.pack(">6i", len(chars), 11, size, 0, ascent, descent) + heads + bitmaps


with OUT.open("w") as f:
    f.write("// Generado por tools/gen_fonts.py. No editar. Inter, licencia SIL OFL 1.1.\n#pragma once\n#include <stdint.h>\n")
    for name, size, weight, chars in FONTS:
        data = vlw(size, weight, chars)
        f.write(f"\nstatic const uint8_t {name}_vlw[{len(data)}] = {{\n")
        for i in range(0, len(data), 24):
            f.write(",".join(map(str, data[i:i + 24])) + ",\n")
        f.write("};\n")
        print(name, len(data), "bytes")
