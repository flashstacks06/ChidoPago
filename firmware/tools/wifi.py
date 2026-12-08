#!/usr/bin/env python3
"""Redes que ve el módulo conectado por USB, y cambio de red.

Uso:  ~/.platformio/penv/bin/python firmware/tools/wifi.py                lista las redes
      ~/.platformio/penv/bin/python firmware/tools/wifi.py --probar        ¿hay portal? ¿llega al servidor?
      ~/.platformio/penv/bin/python firmware/tools/wifi.py "Mi red"       conecta (pide la clave si la red tiene)
"""
import getpass
import glob
import sys
import time

import serial  # viene con PlatformIO

AUTH = {0: "abierta", 1: "WEP", 2: "WPA", 3: "WPA2", 4: "WPA/WPA2", 5: "empresarial (usuario y clave)", 6: "WPA3",
        7: "WPA2/WPA3", 9: "abierta cifrada (OWE)"}


def ask(s, cmd, tag, secs):
    s.reset_input_buffer()
    s.write(cmd)
    lines, inside, end = [], False, time.time() + secs
    while time.time() < end:
        line = s.readline().decode("utf-8", "replace").rstrip("\r\n")
        if line == tag:
            inside = True
        elif line == "@@FIN" and inside:
            return lines
        elif inside:
            lines.append(line)
    sys.exit("El módulo no respondió. ¿Hay un monitor serial abierto?")


def main():
    ports = glob.glob("/dev/cu.usbmodem*") + glob.glob("/dev/ttyACM*")
    if not ports:
        sys.exit("No hay ningún módulo conectado por USB.")
    with serial.Serial(ports[0], 115200, timeout=1) as s:
        if sys.argv[1:] == ["--probar"]:
            print("\n".join(ask(s, b"T", "@@PRUEBA", 40)))
            return
        nets = [l.split("\t", 3) for l in ask(s, b"E", "@@REDES", 20)]
        if len(sys.argv) < 2:
            for rssi, auth, ch, name in sorted(nets, key=lambda n: -int(n[0])):
                print(f"{rssi:>4} dBm  canal {ch:>2}  {AUTH.get(int(auth), auth):<30} {name}")
            return
        ssid = sys.argv[1]
        found = [int(n[1]) for n in nets if n[3] == ssid]
        if not found:
            sys.exit(f"El módulo no ve la red «{ssid}» (solo ve 2.4 GHz; distingue mayúsculas).")
        if found[0] == 5:
            sys.exit("Es una red empresarial (usuario y clave): este firmware no la soporta.")
        password = "" if found[0] in (0, 9) else getpass.getpass(f"Clave de «{ssid}»: ")
        time.sleep(3)
        print("\n".join(ask(s, f"W{ssid}\t{password}\n".encode(), "@@WIFI", 60)))


if __name__ == "__main__":
    main()
