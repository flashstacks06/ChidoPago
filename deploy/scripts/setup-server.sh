#!/bin/sh
# Firewall del droplet (Ubuntu/Debian): solo 22, 80, 443 y 8883. Correr como root, UNA vez.
# OJO: Docker publica sus puertos por encima de ufw; por eso el compose solo publica 80, 443 y 8883
# (y 3000 en 127.0.0.1). No agregues "ports:" a postgres ni al puerto 1883 de mosquitto.
set -eu
[ "$(id -u)" = 0 ] || { echo "Corre como root" >&2; exit 1; }
ufw default deny incoming
ufw default allow outgoing
ufw allow 22/tcp
ufw allow 80/tcp
ufw allow 443/tcp
ufw allow 443/udp
ufw allow 8883/tcp
ufw --force enable
ufw status verbose
