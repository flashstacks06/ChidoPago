#!/bin/sh
# Pruebas de la lógica de créditos/pulsos en tu computadora (sin ESP32).
set -e
cd "$(dirname "$0")"
c++ -std=c++17 -Wall -Wextra -O1 -fsanitize=address,undefined test_logic.cpp -o test_logic
./test_logic
