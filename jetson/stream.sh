#!/bin/sh
# Transmite la cámara a YouTube Live con el texto del último pago encima.
# La Orin Nano no tiene NVENC: se codifica con x264 por software (libx264).
# La llave viene de la variable de entorno YT_STREAM_KEY (archivo .env); nunca va en el código.
set -eu

: "${YT_STREAM_KEY:?Falta YT_STREAM_KEY (ver .env.example)}"
CAMERA="${CAMERA:-/dev/video0}"
RESOLUTION="${RESOLUTION:-1280x720}"
FPS="${FPS:-30}"
VIDEO_BITRATE="${VIDEO_BITRATE:-2500k}"
OVERLAY_FILE="${OVERLAY_FILE:-/run/chidopago/overlay.txt}"
FONT_FILE="${FONT_FILE:-/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf}"

[ -e "$CAMERA" ] || { echo "No existe la cámara $CAMERA" >&2; exit 1; }
[ -f "$FONT_FILE" ] || { echo "No existe la fuente $FONT_FILE (instala fonts-dejavu-core)" >&2; exit 1; }
[ -f "$OVERLAY_FILE" ] || { echo "Aún no existe $OVERLAY_FILE: ¿corre overlay.py?" >&2; exit 1; }

# drawtext relee el archivo en cada fotograma (reload=1) y lo dibuja en una caja oscura abajo.
FILTER="drawtext=fontfile=${FONT_FILE}:textfile=${OVERLAY_FILE}:reload=1:fontcolor=white:fontsize=h/24:box=1:boxcolor=0x0B1620@0.85:boxborderw=14:x=(w-text_w)/2:y=h-text_h-h/20"

# YouTube pide audio: se agrega una pista en silencio.
exec ffmpeg -hide_banner -loglevel warning \
  -f v4l2 -framerate "$FPS" -video_size "$RESOLUTION" -i "$CAMERA" \
  -f lavfi -i anullsrc=channel_layout=stereo:sample_rate=44100 \
  -vf "$FILTER" \
  -c:v libx264 -preset veryfast -tune zerolatency -pix_fmt yuv420p \
  -b:v "$VIDEO_BITRATE" -maxrate "$VIDEO_BITRATE" -bufsize "$(( ${VIDEO_BITRATE%k} * 2 ))k" \
  -g "$(( FPS * 2 ))" -keyint_min "$FPS" \
  -c:a aac -b:a 128k -ar 44100 \
  -f flv "rtmp://a.rtmp.youtube.com/live2/${YT_STREAM_KEY}"
