#!/usr/bin/env python3
"""Genera src/lv_fonts/*.c (Inter para LVGL, 4 bpp) desde la fuente de la app.

Uso: python3 tools/gen_fonts_lvgl.py   (necesita fonttools y Node/npx; baja lv_font_conv).
Mismos tamaños, pesos y caracteres que tools/gen_fonts.py. Inter es de Rasmus Andersson, licencia SIL OFL 1.1.
"""
import subprocess, tempfile
from pathlib import Path
from fontTools.ttLib import TTFont
from fontTools.varLib import instancer

ROOT = Path(__file__).resolve().parents[2]
TTF = ROOT / "chidopago_app/assets/fonts/Inter.ttf"
OUT = ROOT / "firmware/src/lv_fonts"

TEXT = "".join(map(chr, range(33, 127))) + "¡¿·°ÁÉÍÓÚÜÑáéíóúüñ’“”…"
FONTS = [("inter12", 12, 600, TEXT), ("inter15", 15, 700, TEXT), ("inter19", 19, 800, TEXT),
         ("inter28", 28, 800, TEXT), ("inter64", 64, 800, "$0123456789")]

OUT.mkdir(exist_ok=True)
with tempfile.TemporaryDirectory() as tmp:
    for name, size, weight, chars in FONTS:
        inst = instancer.instantiateVariableFont(TTFont(TTF), {"opsz": max(14, min(32, size)), "wght": weight})
        ttf = Path(tmp) / f"{name}.ttf"
        inst.save(ttf)
        c = OUT / f"{name}.c"
        subprocess.run(["npx", "--yes", "lv_font_conv@1.5.3", "--bpp", "4", "--size", str(size), "--font", str(ttf),
                        "--symbols", chars + " ", "--format", "lvgl", "--no-compress", "--lv-font-name", f"lv_font_{name}",
                        "-o", str(c)], check=True)
        # Solo se compila con LVGL (el entorno normal no lo usa).
        c.write_text("#ifdef USE_LVGL\n" + c.read_text() + "\n#endif\n")
        print(name, c.stat().st_size, "bytes de fuente C")
