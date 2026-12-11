# Cómo probar ChidoPago

## 1. Demo pública (sin cuenta)

Abre <https://chidopago.duckdns.org/demo>. Muestra el módulo real: si está en línea, su pantalla, el QR, los pagos y el registro de lo que ocurre en el servidor.

## 2. Pago real con CoDi

El pago es dinero real y lo recibe el equipo de ChidoPago. Es una prueba: no se compra ningún producto.

1. Confirma que la página diga **"Módulo de demo en línea"**. Si no, el QR se oculta; no pagues.
2. Escanea el QR con la app de tu banco (CoDi).
3. Escribe **$1** y confirma.
4. En unos segundos la página muestra "¡Pago recibido!" con su folio, y el registro enseña el webhook de pey, el mensaje MQTT y la confirmación del módulo.

## 3. Qué más probar

| Prueba | Resultado esperado |
|---|---|
| Pagar con centavos, por ejemplo $2.50 | Da $2 de crédito y el pago queda "por resolver" |
| Pagar dos veces el mismo QR | Dos pagos, cada uno con su folio |

## 4. App del dueño

Descarga la app para Android (arm64): <https://chidopago.duckdns.org/demo/chidopago.apk>. También hay un botón en la página de demo. Al instalarla, Android pedirá permitir apps de fuera de Play Store.

Cuenta de demostración: **[correo]** / **[contraseña]**

Verás las ventas del día, la lista de pagos, el estado del módulo y la personalización de su pantalla.

## Si algo no responde

Los cobros de la página marcados como prueba son del técnico y no pasan por pey. Para pedir una demostración en vivo, escribe a **carlos.bernalestrella@gmail.com**.
