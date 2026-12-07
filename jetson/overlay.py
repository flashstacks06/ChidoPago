#!/usr/bin/env python3
"""Escribe en un archivo el texto del último pago para que ffmpeg lo dibuje sobre el video.

Se suscribe a chidopago/<MODULE_ID>/eventos (lo publica el backend, retained):
  {"type":"acreditada"|"entregada","folio":1302,"pesos":1,"deliverMs":1800,"at":"2026-..."}
La Jetson solo LEE de Mosquitto; nunca habla con pey.
"""
import json
import os
import ssl
import sys
import time
from datetime import datetime, timezone

IDLE_TEXT = "Paga con CoDi: escanea el QR de la pantalla"


def money(n):
    return f"${int(n)}" if float(n) == int(n) else f"${n:.2f}"


def format_line(ev):
    """Texto de un evento, o None si el evento no sirve."""
    try:
        pesos, folio, kind = ev["pesos"], int(ev["folio"]), ev["type"]
    except (KeyError, TypeError, ValueError):
        return None
    base = f"✓ {money(pesos)} recibido · Folio #{folio}"
    if kind == "entregada":
        ms = ev.get("deliverMs")
        if isinstance(ms, (int, float)) and ms >= 0:
            return f"{base} · crédito en {ms / 1000:.1f} s"
        return f"{base} · crédito entregado"
    if kind == "acreditada":
        return f"{base} · enviando crédito…"
    return None


def parse_time(iso):
    try:
        return datetime.fromisoformat(iso.replace("Z", "+00:00")).timestamp()
    except (AttributeError, ValueError):
        return None


class Overlay:
    """Qué texto mostrar ahora. Sin red ni archivos, para poder probarlo."""

    def __init__(self, hold_s=90):
        self.hold_s = hold_s
        self.line = None
        self.shown_at = 0.0
        self.folio = None

    def on_event(self, ev, now):
        line = format_line(ev)
        if line is None:
            return
        at = parse_time(ev.get("at")) if isinstance(ev, dict) else None
        when = at if at is not None else now
        # Un evento viejo (el retained de un reinicio) no debe tapar el mensaje normal.
        if now - when > self.hold_s:
            return
        folio = int(ev["folio"])
        # "entregada" reemplaza a "acreditada" del mismo folio; no se retrocede a un folio anterior.
        if self.folio is not None and folio < self.folio:
            return
        self.line, self.folio, self.shown_at = line, folio, when

    def text(self, now):
        if self.line and now - self.shown_at <= self.hold_s:
            return self.line
        return IDLE_TEXT


def write_atomic(path, text):
    """ffmpeg lee el archivo cada fotograma: se escribe y se renombra para que nunca lo vea a medias."""
    os.makedirs(os.path.dirname(path), exist_ok=True)
    tmp = f"{path}.tmp"
    with open(tmp, "w", encoding="utf-8") as f:
        f.write(text)
    os.replace(tmp, path)


def env(name, default=None):
    v = os.environ.get(name, default)
    if v is None:
        sys.exit(f"Falta la variable {name} (ver .env.example)")
    return v


def main():
    import paho.mqtt.client as mqtt

    module_id = env("MODULE_ID")
    path = env("OVERLAY_FILE", "/run/chidopago/overlay.txt")
    ov = Overlay(hold_s=float(env("OVERLAY_HOLD_S", "90")))
    topic = f"chidopago/{module_id}/eventos"

    client = mqtt.Client(mqtt.CallbackAPIVersion.VERSION2, client_id=f"jetson-{module_id}")
    client.username_pw_set(env("MQTT_USER"), env("MQTT_PASSWORD"))
    client.tls_set(ca_certs=env("MQTT_CA_FILE"), cert_reqs=ssl.CERT_REQUIRED)
    client.reconnect_delay_set(min_delay=1, max_delay=30)

    def on_connect(c, _u, _f, rc, _p):
        print("MQTT conectado" if not rc.is_failure else f"MQTT falló: {rc}", flush=True)
        if not rc.is_failure:
            c.subscribe(topic, qos=1)

    def on_message(_c, _u, msg):
        try:
            ov.on_event(json.loads(msg.payload), time.time())
        except (ValueError, UnicodeDecodeError):
            print("evento con JSON inválido, se ignora", flush=True)

    client.on_connect, client.on_message = on_connect, on_message
    client.connect_async(env("MQTT_HOST"), int(env("MQTT_PORT", "8883")), keepalive=30)
    client.loop_start()

    last = None
    write_atomic(path, IDLE_TEXT)
    while True:  # reevalúa cada segundo para que el texto expire solo
        t = ov.text(time.time())
        if t != last:
            write_atomic(path, t)
            last = t
        time.sleep(1)


if __name__ == "__main__":
    main()
