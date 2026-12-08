#!/usr/bin/env python3
"""Guarda como PNG lo que muestra el módulo conectado por USB.

Uso:  ~/.platformio/penv/bin/python firmware/tools/ver_pantalla.py [salida.png]

El panel no se puede leer: el módulo manda qué pantalla tiene y con qué datos, y aquí se redibuja con el mismo
ui.cpp. No detecta fallas físicas (colores invertidos, cableado, retroiluminación). Requiere `pio run` antes.
"""
import glob
import struct
import subprocess
import sys
import time
import zlib
from pathlib import Path

import serial  # viene con PlatformIO

FW = Path(__file__).resolve().parent.parent
WORK = FW / ".pio" / "ver_pantalla"


def capture(port):
    with serial.Serial(port, 115200, timeout=1) as s:
        s.reset_input_buffer()
        s.write(b"S")
        lines, inside, end = [], False, time.time() + 5
        while time.time() < end:
            line = s.readline().decode("utf-8", "replace").rstrip("\r\n")
            if line == "@@PANTALLA":
                inside, lines = True, []
            elif line == "@@FIN" and inside:
                return lines
            elif inside:
                lines.append(line)
    sys.exit("El módulo no respondió. ¿Tiene este firmware? ¿Hay un monitor serial abierto?")


def to_png(ppm, png):
    _, size, _, pixels = ppm.read_bytes().split(b"\n", 3)
    w, h = map(int, size.split())
    rows = b""
    for y in range(h):  # al doble, para leer bien las letras chicas
        row = pixels[y * w * 3:(y + 1) * w * 3]
        wide = b"".join(row[x:x + 3] * 2 for x in range(0, len(row), 3))
        rows += (b"\0" + wide) * 2

    def chunk(kind, data):
        return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))

    png.write_bytes(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w * 2, h * 2, 8, 2, 0, 0, 0))
                    + chunk(b"IDAT", zlib.compress(rows)) + chunk(b"IEND", b""))


def main():
    ports = glob.glob("/dev/cu.usbmodem*") + glob.glob("/dev/ttyACM*")
    if not ports:
        sys.exit("No hay ningún módulo conectado por USB.")
    WORK.mkdir(parents=True, exist_ok=True)
    state = WORK / "estado.txt"
    state.write_text("\n".join(capture(ports[0])) + "\n", encoding="utf-8")
    ini = (FW / "platformio.ini").read_text()
    big = not any(l.strip() == "-DTFT_PANEL_ST7789" for l in ini.splitlines())
    size = ["320", "480"] if big else ["240", "320"]
    r = subprocess.run(["sh", str(FW / "test/ui_preview/run.sh"), str(WORK), str(state), *size])
    if r.returncode:
        sys.exit(r.returncode)
    out = Path(sys.argv[1] if len(sys.argv) > 1 else WORK / "pantalla.png").resolve()
    to_png(WORK / "pantalla.ppm", out)
    info = dict(l.split("=", 1) for l in state.read_text(encoding="utf-8").splitlines() if "=" in l)
    names = {"1": "encendido", "2": "inicio", "3": "pago recibido", "4": "sin internet", "5": "modo técnico", "6": "sin vincular"}
    print(f"Pantalla: {names.get(info['screen'], '?')} (encendido hace {int(info['ms']) // 1000} s)\n{out}")


if __name__ == "__main__":
    main()
