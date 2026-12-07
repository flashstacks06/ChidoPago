# Jetson: transmisión con el último pago

1. `sudo apt install ffmpeg fonts-dejavu-core python3-pip` y `pip3 install -r requirements.txt`.
2. Copia esta carpeta a `/opt/chidopago/jetson` y crea `/etc/chidopago/jetson.env` a partir de `.env.example`
   (permisos `600`). Ahí van la llave de YouTube y el usuario MQTT de **solo lectura**.
3. Pon la CA de Mosquitto en `/etc/chidopago/ca.pem`.
4. `sudo cp chidopago-*.service /etc/systemd/system/ && sudo systemctl enable --now chidopago-overlay chidopago-stream`.
5. Prueba sin transmitir: `python3 -m unittest test_overlay -v`.

En la ACL de Mosquitto el usuario `jetson` solo necesita leer `chidopago/<id>/eventos`.
