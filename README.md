<p align="center">
  <img src="docs/logo.svg" width="140" alt="Logo de ChidoPago">
</p>

<h1 align="center">ChidoPago</h1>

<p align="center"><b>CoDi para las purificadoras de garrafón que ya existen.</b><br>
Un módulo ESP32 que agrega el pago con QR sin modificar la máquina.</p>

<p align="center">
  <a href="https://chidopago.duckdns.org/demo"><b>Demo pública</b></a> ·
  <a href="entrega/instrucciones-de-prueba.md">Cómo probarlo</a> ·
  <a href="entrega/descripcion.md">Descripción</a> ·
  <a href="entrega/componentes-de-terceros.md">Componentes de terceros</a>
</p>

Proyecto de **[Carlos Emmanuel Bernal Estrella](https://github.com/flashstacks06)** para el **Hackatón México 2026** (CoDi + API de pey).

<p align="center">
  <img src="docs/render-modulo.png" height="420" alt="Render del módulo ChidoPago con el QR en pantalla">
  <img src="docs/render-maqueta.png" height="420" alt="Render de la maqueta de purificadora con el módulo instalado">
  <br><sub>Renders 3D desde los diseños de Fusion: el módulo y la maqueta de demostración. El QR es de ejemplo.</sub>
</p>

## Contenido

- [El problema](#el-problema)
- [La solución](#la-solución)
- [Arquitectura](#arquitectura)
- [Integración con la API de pey](#integración-con-la-api-de-pey)
- [Cuando algo falla](#cuando-algo-falla)
- [Seguridad](#seguridad)
- [El módulo](#el-módulo)
- [App, demo, maqueta y cámara](#app-demo-maqueta-y-cámara)
- [Estructura del repositorio](#estructura-del-repositorio)
- [Correr, probar y desplegar](#correr-probar-y-desplegar)
- [Estado y limitaciones](#estado-y-limitaciones)
- [Modelo de negocio](#modelo-de-negocio)

## El problema

Las purificadoras de autoservicio suelen cobrar solo con monedas. Si el cliente no trae cambio, no compra. Cambiar la máquina es caro, y las terminales cobran comisión en cada venta (Clip 3.6% + IVA, Mercado Pago 3.5% + IVA).

## La solución

El módulo se conecta a la señal del monedero y entrega crédito **como si fueran monedas**.

1. El cliente escanea el QR fijo que está siempre en pantalla.
2. Escribe el monto (pesos enteros) en la app de su banco.
3. pey avisa al servidor y el servidor envía el crédito al módulo.
4. El módulo da pulsos a la máquina.
5. El cliente elige su producto con los botones de siempre. Las monedas siguen funcionando.

<p align="center">
  <img src="docs/pantallas-modulo.png" width="720" alt="Pantallas del módulo: encendido, QR claro y oscuro, pago recibido, solo monedas y modo técnico">
  <br><sub>Pantallas del módulo, generadas desde el código del firmware (datos de ejemplo).</sub>
</p>

## Arquitectura

```mermaid
flowchart LR
  C[Banco del cliente] -- CoDi --> P[pey]
  P -- webhook firmado --> S[Servidor]
  S -- MQTT sobre TLS --> M[Módulo ESP32-S3]
  M -- pulsos por optoacoplador --> V[Máquina]
  M -- resultado de la entrega --> S
  S -- HTTPS y socket.io --> A[App y demo web]
  S -- eventos MQTT --> J[Jetson: video en vivo]
  T[App del técnico] -- Bluetooth --> M
```

| Parte | Tecnología |
|---|---|
| Servidor | Node, TypeScript, Fastify, Prisma, PostgreSQL, Mosquitto, Caddy, Docker Compose |
| Módulo | ESP32-S3 Super Mini, TFT ST7789 240×320, LovyanGFX, NimBLE, optoacopladores 4N25 |
| App | Flutter, socket.io, Bluetooth LE |
| Demo y video | Página web en tiempo real; Jetson Orin Nano con FFmpeg |

## Integración con la API de pey

| Uso | Para qué |
|---|---|
| `POST /codi/qr` | Un QR fijo por módulo: `amount: 0` (el pagador escribe el monto) y `expiration: 0` (no caduca) |
| Webhook `codi.qr.payment_received` | `codiQrId` identifica la máquina; `transactionId` evita acreditar dos veces |
| `GET /transaction/codi/qr/{id}` | Recupera pagos cuyo webhook no llegó |
| `POST /bank-account`, `GET /bank-account/{id}` | Registra la cuenta donde cobra cada negocio |
| Webhook `bank.account.updated` | Activa la cuenta cuando pey la confirma |

La firma [Standard Webhooks](https://www.standardwebhooks.com/) se verifica **antes** de hacer cualquier cosa.

Ejemplos de cada petición, webhook y mensaje MQTT: [`docs/mensajes.md`](docs/mensajes.md).

### Estados de un pago

```mermaid
stateDiagram-v2
  [*] --> PAGADA: webhook válido
  [*] --> POR_RESOLVER: fuera de rango o aviso tardío
  PAGADA --> ACREDITADA: crédito publicado por MQTT
  ACREDITADA --> ENTREGADA: el módulo confirma los pulsos
  PAGADA --> POR_RESOLVER: no se pudo enviar
  ACREDITADA --> POR_RESOLVER: sin confirmación
  POR_RESOLVER --> REEMBOLSADA: el dueño devuelve por SPEI
  POR_RESOLVER --> ENTREGADA_MANUAL: el dueño entrega a mano
```

## Cuando algo falla

El dinero es real: no hay que perderlo ni regalarlo.

| Situación | Qué hace ChidoPago |
|---|---|
| El webhook llega dos veces | Se descarta por `transactionId` |
| El webhook no llega | El servidor consulta a pey y procesa el pago |
| El aviso tiene más de 5 minutos | No da crédito: el cliente ya no está frente a la máquina |
| Pago con centavos ($15.50) | Da $15 de crédito y deja el resto "por resolver" |
| Monto fuera del rango del módulo | "Por resolver" |
| El módulo no confirma la entrega | "Por resolver", visible en la app |
| El módulo o el servidor sin conexión | La pantalla quita el QR y muestra "solo monedas" |

pey no ofrece reembolsos por API: se hacen a mano por SPEI.

## Seguridad

- Las llaves de pey y el secreto de webhooks viven **solo en variables de entorno del servidor**.
- El módulo nunca habla con pey. Se conecta a nuestro Mosquitto con TLS, usuario y secreto propios.
- La [ACL de Mosquitto](deploy/mosquitto/acl) limita cada módulo a sus propios tópicos.
- La CLABE completa no se guarda en nuestra base de datos; solo los últimos 4 dígitos.
- Contraseñas con argon2, sesiones con JWT y límite de peticiones en rutas sensibles.
- Las rutas de administración no son accesibles desde internet.

ChidoPago no toca el dinero: pey lo envía a la cuenta ligada al QR.

## El módulo

- **Instalación:** el técnico mantiene el botón interno unos 5 segundos y configura por Bluetooth el Wi-Fi, la vinculación y el monedero.
- **Vinculación:** con el número de negocio del dueño (ej. `CP-48213`), el módulo aparece solo en su app.
- **Configuración remota:** nombre, logo, color, montos y pulsos llegan por MQTT, con número de versión.
- **Carcasa:** archivos de impresión en [`diseno/carcasa/`](diseno/carcasa/).

<p align="center">
  <img src="docs/render-despiece.png" width="720" alt="Despiece del módulo: frente, pantalla, placa con componentes, tapa y tornillos">
  <br><sub>Despiece del módulo: frente, pantalla, placa electrónica, tapa y tornillos (componentes simplificados).</sub>
</p>

### Tópicos MQTT

| Tópico | Contenido |
|---|---|
| `chidopago/<id>/config` | Configuración (retenida) |
| `chidopago/<id>/orden/pagada` | Crédito a entregar |
| `chidopago/<id>/orden/resultado` | Confirmación del módulo |
| `chidopago/<id>/estado` | En línea o desconectado (testamento MQTT) |
| `chidopago/<id>/eventos` | Eventos para el video en vivo |
| `chidopago/servidor/estado` | Si el servidor puede cobrar |

## App, demo, maqueta y cámara

<p align="center">
  <img src="docs/app/inicio.png" width="200" alt="App: ventas del día y estado de los módulos">
  <img src="docs/app/pagos.png" width="200" alt="App: lista de pagos con folio">
  <img src="docs/app/modulo.png" width="200" alt="App: detalle de un módulo">
  <img src="docs/app/resolver.png" width="200" alt="App: pago por resolver">
  <br><sub>App del dueño: inicio, pagos, módulo y pago por resolver. Capturas generadas desde el código de la app (datos de ejemplo).</sub>
</p>

<p align="center">
  <img src="docs/app/tecnico-cerca.png" width="200" alt="App del técnico: módulos cerca por Bluetooth">
  <img src="docs/app/tecnico-codigo.png" width="200" alt="App del técnico: verificación del código de vinculación">
  <img src="docs/app/tecnico-wifi.png" width="200" alt="App del técnico: elegir el Wi-Fi del negocio">
  <img src="docs/app/tecnico-remoto.png" width="200" alt="App del técnico: cobro de prueba y ajustes del monedero">
  <br><sub>App del técnico: buscar el módulo, verificar el código, configurar el Wi-Fi y hacer un cobro de prueba (datos de ejemplo).</sub>
</p>

- **App del dueño:** ventas del día, pagos con folio, estado de cada módulo, cuenta de banco y personalización de la pantalla.
- **App del técnico:** instalación por Bluetooth, ajustes del monedero y cobro de prueba.
- **[Demo pública](https://chidopago.duckdns.org/demo):** réplica de la pantalla del módulo y registro de cada pago en tiempo real.
- **Maqueta:** un segundo ESP32 hace de máquina, cuenta los pulsos y mueve un relé. Planos en [`diseno/maqueta/`](diseno/maqueta/).
- **Jetson:** transmite la cámara con el último pago sobrepuesto.

## Estructura del repositorio

| Carpeta | Contenido |
|---|---|
| [`backend/`](backend/) | Servidor y página de demo |
| [`firmware/`](firmware/) | Firmware del módulo |
| [`chidopago_app/`](chidopago_app/) | App Flutter |
| [`maqueta/`](maqueta/) | Firmware de la máquina de demostración |
| [`jetson/`](jetson/) | Transmisión de video |
| [`deploy/`](deploy/) | Docker Compose, Caddy y Mosquitto |
| [`diseno/`](diseno/) | Pantallas de referencia, carcasa y maqueta |
| [`entrega/`](entrega/) | Documentos del hackatón |

## Correr, probar y desplegar

**Servidor** (requiere PostgreSQL y Mosquitto; llena `.env` y carga las variables):

```sh
cd backend && npm ci && cp .env.example .env && npm run db:push && npm run dev
```

**Módulo** (requiere PlatformIO):

```sh
cd firmware && cp src/secrets.example.h src/secrets.h && pio run -t upload
```

La interfaz del módulo usa LVGL. Entornos de PlatformIO: `esp32s3` (producción, por defecto), `generic` (firmware de fábrica sin id ni secreto), `demo` (pruebas de pantalla por serial sin red; no es para producción) y `legacy` (la interfaz anterior, solo LovyanGFX, por si hay que volver atrás).

**App:**

```sh
cd chidopago_app && flutter run
```

**Pruebas:**

```sh
cd backend && npm run typecheck
sh firmware/test/host/run.sh
sh maqueta/test/host/run.sh
cd chidopago_app && flutter test
cd jetson && python3 -m unittest test_overlay
```

**Despliegue:** guía en [`deploy/README.md`](deploy/README.md).

## Estado y limitaciones

En funcionamiento: servidor con HTTPS, cobros CoDi reales, módulo físico, app y demo pública.

- La demo cobra en **la cuenta del equipo**. El registro de la cuenta propia de cada negocio está programado, pero falta validarlo con un negocio real.
- El circuito no se ha medido contra una purificadora comercial. Voltaje, pulsos por moneda y ancho de pulso pueden requerir ajustes.
- Las citas con técnicos y el panel de administración existen solo como diseño.

## Modelo de negocio

Kit más mensualidad de **$99 a $149 por módulo**, con **0% de comisión de ChidoPago** por venta. Distribución mediante los técnicos y refaccionarias que ya atienden estas máquinas.

## Autoría

Carlos Emmanuel Bernal Estrella.
