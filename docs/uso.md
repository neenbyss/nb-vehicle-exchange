---
title: Uso
description: Qué hace cada pantalla de nb-vehicle-exchange, cómo se vende un vehículo, cómo se gestiona un concesionario y qué ajustes básicos ofrece.
resource: nb-vehicle-exchange
version: 1.0.0
page: uso
---

# Uso

## Acceso

Los jugadores abren la tablet con `/vehicle-exchange` o con la tecla `F7`. Con `F8` ofrecen su vehículo al jugador más cercano. Un empleado de concesionario abre el panel empresarial con `/vehicle-exchange-dealer`. Los administradores usan `/vehicle-exchange-admin` y `/vehicle-exchange-creator`. Un jugador sin permiso que escribe un comando de administrador recibe el aviso **No tienes permiso**.

La tablet muestra solo lo personal: `Inicio` con lo que tienes pendiente, `Mis vehículos`, `Vender`, `Concesionarios`, `Negociaciones`, `Contratos` y `Consultar matrícula`. Quien trabaja en un concesionario o administra el servidor tiene aparte, bajo `Otros paneles`, los accesos `Mi negocio` y `Administración`.

El panel empresarial enseña a cada puesto solo sus secciones. Por ejemplo, recepción ve el resumen y el inventario, sin saldo ni finanzas.

## Jugadores

### Vender un vehículo a otro jugador

1. Abre `Vender` y elige el coche. También puedes pulsar `Vender` desde `Mis vehículos`.
2. Elige `A otro jugador`, selecciona al comprador cercano y escribe el precio.
3. Pulsa `Enviar oferta` y espera la respuesta.

**Resultado:** la negociación aparece en `Negociaciones` con su historial de ofertas y el vehículo queda reservado mientras siga abierta.

### Responder una oferta

1. Entra en `Negociaciones`, abre la negociación y revisa el historial.
2. Escribe una contraoferta y pulsa `Enviar contraoferta`, o pulsa `Aceptar`.

**Resultado:** si aceptas, la otra parte recibe un documento para confirmar. La operación se completa cuando las dos partes lo confirman.

### Confirmar un documento

1. Entra en `Contratos` y abre el documento pendiente.
2. Revisa partes, vehículo, precio y condiciones.
3. Pulsa `Firmar contrato` y espera la confirmación de la otra parte.

**Resultado:** el dinero cambia de manos, el vehículo pasa al comprador y los dos conservan el documento completado.

### Comprar en un concesionario

1. Entra en `Concesionarios`, elige uno y abre su catálogo.
2. Selecciona un vehículo y revisa su ficha.
3. Pulsa `Comprar ahora` si el concesionario tiene la venta automática activa, o `Solicitar atención` para hablar con un empleado.

**Resultado:** en la compra automática el vehículo entra en tu garaje al confirmar el pago. Con atención, un empleado recibe el aviso y puede prepararte una oferta.

### Consultar el historial de un vehículo

1. Abre `Consultar matrícula`.
2. Escribe una matrícula y pulsa `Consultar`.

**Resultado:** ves el modelo, los cambios de titular habilitados por el servidor y sus eventos públicos.

## Administradores

![Tablet del jugador con vehículos, ofertas pendientes y documentos recientes](assets/uso-player-home.png)

### Crear un concesionario

1. Escribe `/vehicle-exchange-creator` y pulsa `Crear borrador`.
2. En `Identidad`, escribe el nombre y elige al dueño en la lista, por su nombre o su ID.
3. En `Ubicación y atención`, usa `Usar mi posición` para el local y para el punto de atención.
4. En `Exhibición`, pulsa `Colocar vehículo en el mundo`, llévalo a su sitio y confírmalo con `E`.
5. En `Reglas y límites` y `Comisiones`, ajusta lo que necesite el negocio.
6. Entra en `Publicar` y pulsa `Publicar`.

**Resultado:** el concesionario aparece en la tablet de todos los jugadores y su dueño puede abrir el panel empresarial.

![Creator con la pestaña de identidad de un concesionario](assets/uso-creator.png)

### Gestionar la administración global

1. Escribe `/vehicle-exchange-admin`.
2. En `Búsqueda global`, busca una matrícula, un documento o un personaje.
3. Abre la ficha de un vehículo para cambiar su matrícula, corregir datos o incorporar un vehículo existente.
4. Revisa `Operaciones` y pulsa `Reintentar` en una operación fallida si quieres retomarla.

**Resultado:** cada cambio queda en `Auditoría` con su responsable, motivo y estado anterior y nuevo.

![Panel de administración con los concesionarios del servidor](assets/uso-admin.png)

### Gestionar un concesionario como dueño

1. Abre `/vehicle-exchange-dealer` y entra en el concesionario donde trabajas.
2. En `Empleados`, elige a un jugador cercano, asígnale un puesto y pulsa `Contratar`.
3. En `Inventario`, abre un vehículo para fijar su precio y su espacio de exhibición.
4. En `Finanzas`, revisa las comisiones pendientes y pulsa `Pagar seleccionadas`.

**Resultado:** el personal trabaja con los permisos de su puesto y cada venta deja su movimiento y su comisión registrados.

![Panel empresarial con el resumen del negocio](assets/uso-dealer.png)

## Procesos

### Cerrar una venta entre dos jugadores

1. El vendedor abre `Mis vehículos`, pulsa `Vender` y envía la oferta al comprador.
2. El comprador abre `Negociaciones` y responde con una contraoferta.
3. El vendedor acepta la contraoferta y se genera el documento.
4. El vendedor y el comprador confirman el documento en `Contratos`.
5. El comprador consulta el vehículo en `Mis vehículos`.

**Resultado:** el vendedor tiene el dinero, el comprador tiene el vehículo y los dos conservan el documento y el historial actualizado.

### Negociar la compra de un vehículo en un concesionario

1. El cliente acude al concesionario y pulsa `Solicitar atención`.
2. Un empleado con permiso de compra abre `Compras`, elige al cliente cercano y su vehículo.
3. El empleado escribe su oferta y la envía; el cliente la recibe en `Negociaciones`.
4. El cliente contraoferta y el empleado responde o aprueba dentro de sus límites.
5. Cuando hay precio acordado, el gerente aprueba si hacía falta y las dos partes confirman.
6. El vehículo aparece en `Inventario` con su precio publicado.

**Resultado:** el pago salió de la cuenta del negocio y el vehículo está disponible para revender. El empleado que lo compró queda registrado.

### Gestionar la salida de un empleado

1. El dueño abre `/vehicle-exchange-dealer` y entra en `Empleados`.
2. Pulsa `Despedir` en la ficha del empleado.
3. Revisa en `Estadísticas` que sus ventas siguen contando.
4. En `Finanzas`, liquida las comisiones pendientes que quieras pagar.

**Resultado:** el empleado pierde el acceso al panel, sus operaciones y comisiones siguen en el historial y puede volver a ser contratado.

### Poner un vehículo en consignación

1. Un empleado con permiso de consignación abre `Compras`, pulsa `Consignar`, elige al cliente y su vehículo, pone precio de venta y precio mínimo y pulsa `Crear acuerdo`.
2. El dueño del vehículo confirma el documento desde `Contratos` y el empleado lo confirma desde `Compras`, en el panel empresarial.
3. El vehículo entra en `Inventario` como consignación y puede exhibirse.
4. Cuando se vende, el importe se reparte entre el titular y el negocio según la comisión.
5. Si el titular quiere retirarlo, abre la ficha del vehículo en `Mis vehículos` y pulsa `Solicitar retirada`.
6. Si el plazo vence sin venta, el vehículo sale del inventario y vuelve a estar libre para su titular.

**Resultado:** el titular recibe su parte, el negocio su comisión y el documento queda completado.

### Preparar la exhibición de un concesionario

1. Abre `/vehicle-exchange-creator` y edita el concesionario.
2. Entra en `Exhibición` y pulsa `Colocar vehículo en el mundo`.
3. Mueve el vehículo con `W` y `S`, gíralo con `A` y `D` y confírmalo con `E`.
4. Repite para cada espacio y pulsa `Publicar`.
5. En el panel empresarial, asigna cada vehículo del inventario a un espacio.

**Resultado:** los vehículos se muestran en el mundo con la información configurada y desaparecen de la exhibición al venderse.

## Ajustes básicos

Los ajustes generales están en los archivos de `config/`. El negocio y sus reglas se cambian desde el panel empresarial y el creator, sin tocar archivos.

### Idioma

Escribe `setr nb:locale es` en tu `server.cfg`, antes de las líneas `ensure`, para fijar el idioma de todos los recursos Neenbyss. Sin esa línea, cada jugador ve su idioma de `ox_lib`. Un código en `Config.Locale` fuerza solo este recurso; el valor por defecto es `'auto'`.

| Código | Idioma |
|---|---|
| `es` | Español |
| `en` | Inglés |

### Nombres de los comandos

Cambia los nombres de los comandos en `Config.Commands`. Escribe `''` para desactivar uno.

### Moneda y comisiones por defecto

`Config.Business.currency` define el símbolo que se muestra junto a los importes. `Config.Business.defaultCommission` fija la comisión con la que nace un concesionario nuevo; cada negocio puede cambiarla después.

### Reglas por defecto de un negocio nuevo

`Config.Business.defaultSettings` define los límites con los que empieza un concesionario: precios mínimos y máximos, capacidad de inventario, descuentos y horario. Todo se puede cambiar desde el panel.

### Garaje y llaves

`Config.Transfer.noSlotBehavior` elige qué ocurre si el comprador no tiene plaza: `'require_slot'` exige plaza libre, `'temporary_depot'` deja el vehículo en el depósito y `'commercial_garage'` lo guarda en el garaje comercial. `Config.Transfer.depotGarage` nombra ese garaje.

### Valoración

`Config.Valuation.basePrice` es el valor de referencia de un vehículo estándar y `Config.Valuation.dealer.buyFactor` el porcentaje que paga por defecto un concesionario. `Config.Valuation.referencePrices` permite fijar un precio por modelo y `Config.Valuation.models` su nombre visible y su categoría.

### Ayuda en pantalla

`Config.Help.enabled` muestra el botón `Ayuda` y `Config.Help.url` abre una guía externa. `Config.Brand.colors` cambia los colores del panel.

## Límites y persistencia

- Los vehículos, negociaciones, documentos, inventario, movimientos y auditoría se guardan en la base de datos y sobreviven a los reinicios.
- Las ofertas caducan según `Config.Business.negotiation.expiryMinutes`, 1440 minutos por defecto.
- Un vehículo solo puede tener una operación abierta a la vez.
- Las ofertas y documentos pendientes se pueden cancelar; los documentos completados no se modifican, solo se corrigen con un registro aparte.
- La retención de registros se controla con `Config.Transfer.history.retentionDays`; con `0` se conserva todo.
