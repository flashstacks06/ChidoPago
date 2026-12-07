# ChidoPago

Un módulo ESP32 que permite a una purificadora de garrafón **existente** cobrar con CoDi, sin modificar la máquina. El cliente escanea un QR fijo, escribe el monto en la app de su banco y el módulo entrega el crédito como si hubieran caído monedas.

Hecho para el Hackatón México 2026 (CoDi + API de pey). Demo pública: <https://chidopago.duckdns.org/demo>

## Cómo funciona

```
Banco del cliente ──CoDi──▶ pey ──webhook firmado──▶ servidor ──MQTT/TLS──▶ módulo ──pulsos──▶ máquina
                                                        │
                                                        └── HTTPS / socket.io ──▶ app y demo
```

## Carpetas

| Carpeta | Contenido |
|---|---|
| `backend/` | Servidor Node + TypeScript (Fastify, Prisma, MQTT, socket.io) y la página de demo |
| `firmware/` | Módulo ESP32-S3: pantalla, MQTT, pulsos y modo técnico por Bluetooth |
| `chidopago_app/` | App Flutter para dueños y técnicos |
| `maqueta/` | Segundo ESP32 que hace de máquina y cuenta los pulsos |
| `jetson/` | Transmisión de video con el último pago sobrepuesto |
| `deploy/` | Plantilla de despliegue con Docker Compose |
| `diseno/` | Diseños de referencia |

## Qué hace el cobro

- Un QR por módulo (`amount: 0`, sin expiración), creado con `POST /codi/qr`.
- Cada webhook `codi.qr.payment_received` se verifica (Standard Webhooks) y se deduplica por `transactionId`.
- Si un webhook no llega, el servidor consulta `GET /transaction/codi/qr/{id}` y recupera el pago.
- Un crédito de más de 5 minutos ya no se entrega: el pago queda "por resolver".
- Los centavos, los montos fuera de rango y las entregas sin confirmar quedan "por resolver". Los reembolsos son manuales por SPEI.

## Limitaciones del piloto

- Todos los QR cobran a **una sola cuenta**, la del equipo. Que cada dueño reciba en su propia cuenta está pendiente.
- El circuito hacia el monedero no se ha medido contra una máquina comercial; voltaje, pulsos por moneda y ancho de pulso son ajustables.
- Citas con técnicos y panel de administración existen solo como diseño.

## Correr y probar

```sh
cd backend && npm ci && cp .env.example .env && npm run dev   # requiere Postgres y Mosquitto
cd firmware && cp src/secrets.example.h src/secrets.h && pio run
cd chidopago_app && flutter run
```

Pruebas: `sh firmware/test/host/run.sh`, `sh maqueta/test/host/run.sh`, `cd chidopago_app && flutter test`, `cd jetson && python3 -m unittest test_overlay`, `cd backend && npm run typecheck`.

Ningún secreto va en el repositorio: usa `backend/.env.example`, `deploy/.env.example`, `jetson/.env.example` y `firmware/src/secrets.example.h`.
