# Mensajes de ChidoPago

Ejemplos de lo que viaja entre pey, el servidor y el módulo. **Todos los valores son inventados**: no hay llaves, identificadores ni cuentas reales.

- [Un cobro de principio a fin](#un-cobro-de-principio-a-fin)
- [API de pey](#api-de-pey)
- [MQTT](#mqtt)
- [Instalación del módulo](#instalación-del-módulo)

## Un cobro de principio a fin

```mermaid
sequenceDiagram
  participant B as Banco del cliente
  participant P as pey
  participant S as Servidor
  participant M as Módulo
  B->>P: Pago CoDi al QR fijo
  P->>S: Webhook codi.qr.payment_received
  S->>S: Verifica la firma, descarta repetidos y guarda
  S->>M: orden/pagada
  M->>M: Pulsos a la máquina
  M->>S: orden/resultado
  S->>S: Pago ENTREGADA
```

## API de pey

Base `https://api.pey.mx`, con `Authorization: Bearer <llave>`. La llave solo existe en el servidor. Código: [`backend/src/pey.ts`](../backend/src/pey.ts).

### Crear el QR fijo de un módulo

`POST /codi/qr`

```json
{
  "amount": 0,
  "expiration": 0,
  "concept": "Purificadora Ejemplo",
  "bankAccountId": "01EJEMPLO0000000000CUENTA0",
  "generateImage": false
}
```

- `amount: 0`: el pagador escribe el monto.
- `expiration: 0`: el QR no caduca.
- `bankAccountId`: la cuenta del negocio. Se omite en el módulo de demostración, que cobra en la cuenta ligada a la llave.

Campos que usa el servidor de la respuesta:

```json
{
  "id": "01EJEMPLO00000000000000QR0",
  "qrString": "<cadena CoDi que el módulo dibuja como QR>"
}
```

### Webhook de pago

`codi.qr.payment_received`, recibido en `POST /webhooks/pey`.

Encabezados que se verifican ([Standard Webhooks](https://www.standardwebhooks.com/)): `webhook-id`, `webhook-timestamp` y `webhook-signature`. Con firma inválida se responde `401` y no se hace nada.

```json
{
  "type": "codi.qr.payment_received",
  "amount": 15,
  "apiKeyId": "01EJEMPLO000000000000LLAVE",
  "codiQrId": "01EJEMPLO00000000000000QR0",
  "concept": "Purificadora Ejemplo",
  "datePaid": 1796745600,
  "numRef": "1234567",
  "transactionId": "01EJEMPLO000000000000PAG01"
}
```

El servidor usa `codiQrId` (qué máquina), `amount` (cuánto crédito), `datePaid` (si todavía es reciente) y `transactionId` (para no acreditar dos veces). Lee los campos en la raíz o dentro de `data`.

### Recuperar webhooks perdidos

`GET /transaction/codi/qr/{id}`

```json
{
  "items": [
    { "id": "01EJEMPLO000000000000PAG01", "status": "PAID", "amount": 15, "datePaid": 1796745600 }
  ]
}
```

### Cuenta de banco del negocio

`POST /bank-account`

```json
{
  "alias": "Purificadora Ejemplo",
  "name": "Nombre del Titular",
  "clabe": "002010077777777771",
  "entity": "PERSON"
}
```

`taxId` (RFC) es opcional. La respuesta y `GET /bank-account/{id}` traen:

```json
{ "id": "01EJEMPLO0000000000CUENTA0", "codiStatus": "PENDING" }
```

`codiStatus` puede ser `PENDING`, `PROCESSING`, `ACTIVE` o `ERROR`. Solo con `ACTIVE` se crean QR para ese negocio. El webhook `bank.account.updated` (con `bankAccountId`) avisa de la activación.

## MQTT

Mosquitto con TLS en el puerto 8883. Cada módulo tiene usuario y secreto propios, y la [ACL](../deploy/mosquitto/acl) lo limita a sus tópicos. En los ejemplos, `<id>` es `cp-0000`.

### `chidopago/<id>/config`

Servidor → módulo. Retenido, QoS 1. El módulo aplica los cambios por número de versión.

```json
{
  "version": 3,
  "name": "Purificadora Ejemplo",
  "qr": "<qrString de pey>",
  "minPesos": 1,
  "maxPesos": 200,
  "pulseOnMs": 50,
  "pulseOffMs": 50,
  "coinNc": false,
  "logo": null,
  "accent": "#0277BD",
  "tagline": "Agua purificada",
  "darkAuto": true,
  "darkFrom": 20,
  "darkTo": 6
}
```

- `pulseOnMs`, `pulseOffMs`: de 20 a 1000 ms.
- `coinNc`: contacto del monedero normalmente cerrado.
- `logo`: mapa de bits de 48×48 y 1 bit, en base64; `null` usa el genérico.
- Al desvincular se agrega `"unlinked": true`.

### `chidopago/<id>/orden/pagada`

Servidor → módulo. QoS 1.

```json
{ "folio": 1302, "pesos": 15, "transactionId": "01EJEMPLO000000000000PAG01", "at": 1796745600 }
```

`at` es la hora del pago. Un crédito de más de 5 minutos no se entrega, y un `transactionId` repetido se ignora.

### `chidopago/<id>/orden/resultado`

Módulo → servidor. El módulo guarda el resultado hasta que puede enviarlo.

```json
{ "folio": 1302, "transactionId": "01EJEMPLO000000000000PAG01", "ok": true, "pulses": 15 }
```

### `chidopago/<id>/eventos`

Servidor → video en vivo. Retenido, QoS 1.

```json
{ "type": "entregada", "folio": 1302, "pesos": 15, "deliverMs": 1800, "at": "2026-12-08T16:00:02.000Z" }
```

`type` es `acreditada` o `entregada`.

### Estado de conexión

Texto simple, retenido, con testamento MQTT.

| Tópico | Valores | Quién lo publica |
|---|---|---|
| `chidopago/<id>/estado` | `online`, `offline` | Cada módulo |
| `chidopago/servidor/estado` | `online`, `offline` | El servidor |

Si el servidor está `offline`, el módulo quita el QR y muestra "solo monedas".

## Instalación del módulo

### Bluetooth (modo técnico)

Solo se anuncia y acepta cambios después de mantener el botón interno unos 5 segundos. Servicio `7a1e0001-5c3d-4b8a-9f00-c0d1c0d1aa01`; cada característica cambia el segundo grupo de cifras (`7a1e0002-…`). Código: [`firmware/src/tech.cpp`](../firmware/src/tech.cpp).

| Característica | Acceso | Contenido |
|---|---|---|
| `0002` información | Leer | `{"id","uid","fw","ssid"}` |
| `0003` Wi-Fi | Escribir | `{"ssid","pass"}` |
| `0004` comando | Escribir | `reiniciar`, `olvidar-wifi`, `redes`, `desvincular` |
| `0005` estado | Leer y notificar | `{"wifi","ssid","ip","mqtt","link"}` |
| `0006` código | Leer | Código de vinculación que se ve en pantalla |
| `0007` redes | Leer | `{"seq":1,"redes":[{"s":"MiRed","r":-55,"c":true}]}` |
| `0008` monedero | Leer y escribir | `{"on":50,"off":50,"nc":false}` |
| `0009` pase | Escribir | Pase de un solo uso para vincular |

### Canje del pase

El módulo nuevo cambia el pase que recibió por Bluetooth por sus credenciales de MQTT.

`POST /provision/redeem`

```json
{ "deviceUid": "a1b2c3d4e5f6", "token": "<pase-de-un-solo-uso>" }
```

Respuesta:

```json
{ "id": "cp-0000", "secret": "<secreto-del-módulo>" }
```
