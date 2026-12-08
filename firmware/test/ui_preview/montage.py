# Junta las capturas en una sola imagen al doble de tamaño.
import sys
from pathlib import Path
from PIL import Image, ImageDraw

d = Path(sys.argv[1])
shots = [Image.open(p) for p in sorted(d.glob("*.ppm"))]
out = Image.new("RGB", (3 * 500 + 20, 2 * 660 + 20), (120, 124, 130))
for i, im in enumerate(shots):
    out.paste(im.resize((480, 640), Image.NEAREST), (20 + (i % 3) * 500, 20 + (i // 3) * 660))
out.save(d / "pantallas.png")
