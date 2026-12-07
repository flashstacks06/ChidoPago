# ChidoPago

**CoDi para las purificadoras de garrafón que ya existen.**

## El problema

Las purificadoras de autoservicio suelen cobrar solo con monedas. Si el cliente no trae cambio, no compra. Cambiar la máquina es caro y las terminales cobran comisión en cada venta (Clip 3.6% + IVA, Mercado Pago 3.5% + IVA), que pesa mucho en tickets pequeños.

## La solución

Un módulo ESP32 con pantalla que se conecta a la señal del monedero mediante optoacopladores, sin modificar la máquina. La pantalla muestra un QR fijo. El cliente lo escanea, escribe el monto en la app de su banco y el módulo entrega el crédito como si fueran monedas. Elige su producto con los botones de siempre. Las monedas siguen funcionando.

## Cómo usamos la API de pey

1. **`POST /codi/qr`** crea un QR por módulo al instalarlo, con `amount: 0` (el pagador escribe el monto) y `expiration: 0` (no caduca). El concepto es el nombre de la purificadora.
2. **Webhook `codi.qr.payment_received`:** verificamos la firma Standard Webhooks antes de actuar. `codiQrId` identifica la máquina y `transactionId` evita acreditar dos veces.
3. **`GET /transaction/codi/qr/{id}`:** si un webhook no llega, el servidor encuentra el pago y lo procesa.

El servidor envía el crédito por MQTT con TLS; cada módulo tiene usuario y clave propios y nunca habla con pey. El módulo confirma la entrega.

## Cuando algo falla

El dinero real exige no perderlo ni regalarlo. Un crédito de más de cinco minutos no se entrega, para que no lo aproveche otra persona. Pagos con centavos, montos fuera de rango y entregas sin confirmar aparecen en la app como "por resolver". Sin internet, la pantalla avisa "solo monedas".

## Para el dueño y el técnico

La app (Flutter) muestra ventas del día, pagos y estado de cada módulo, y permite personalizar la pantalla. El técnico instala y configura el Wi-Fi y el monedero por Bluetooth, y vincula el módulo con el número de negocio del dueño.

## Modelo de negocio

Kit más mensualidad de $99 a $149 por módulo, con 0% de comisión de ChidoPago por venta. Distribución mediante técnicos y refaccionarias que ya atienden estas máquinas.

## Estado actual

Servidor en producción con HTTPS, módulo físico, app y página de demo pública. En este piloto todos los pagos llegan a una sola cuenta, la del equipo; el siguiente paso es que cada dueño cobre en la suya. Citas con técnicos y administración están solo diseñadas.
