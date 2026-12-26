---
title: Integraciones
description: Frameworks, garajes, cuentas de negocio, policía y fotos de vehículos que nb-vehicle-exchange detecta automáticamente.
resource: nb-vehicle-exchange
version: 1.1.1
page: integraciones
---

# Integraciones

## Frameworks

| Framework | Estado |
|---|---|
| ESX Legacy | Soportado |
| QBCore | Soportado |
| Qbox | Soportado |
| Independiente | Soportado sin dinero de jugador |

El recurso detecta el framework al arrancar. No necesitas configurarlo. Si necesitas forzar uno, cambia `Config.Integrations.framework`.

## Dependencias

| Recurso | Para qué | Sin él |
|---|---|---|
| `ox_lib` | Comandos, menús, notificaciones y teclas. | El recurso no arranca. |
| `oxmysql` | Guarda concesionarios, vehículos, operaciones y documentos. | El recurso no arranca. |

## Integraciones opcionales

| Tipo | Recursos soportados | Sin ninguno |
|---|---|---|
| Target | `ox_target`, `qb-target` | Se usa la tecla `E` cerca de los puntos. |
| Garaje | Qbox y QBCore (`player_vehicles`), ESX Legacy (`owned_vehicles`) | Se usa el registro propio del recurso. |
| Cuenta de negocio | `qb-management`, `esx_addonaccount` | El saldo del negocio se guarda en el propio recurso. |
| Policía | `nb-police-creator` | Los registros policiales no se comparten. |
| Fotos de vehículos | `nb-carmanager` | Se usa la foto guardada en la ficha o la imagen de reserva. |
| Avisos en pantalla | `nb-hud` 0.4.0 o superior | Se usan los de `ox_lib`. |

## Conectar con otros recursos

### ox_target o qb-target

1. Instala el target y asegúrate de que arranque antes de `nb-vehicle-exchange`.
2. Reinicia `nb-vehicle-exchange`.

**Resultado:** los jugadores usan los puntos de atención y las fichas de exhibición apuntando. Sin target todo sigue funcionando con la tecla `E`.

### Garaje

1. Deja tu garaje arrancado antes de `nb-vehicle-exchange`.
2. Si usas un garaje propio con tablas distintas, añade su conexión en la carpeta de garajes y cambia `Config.Integrations.garage` a su nombre.

**Resultado:** al completar una venta se actualiza el titular del vehículo en el garaje y se entrega al comprador. Con `Config.Transfer.noSlotBehavior` decides qué ocurre si el comprador no tiene plaza.

### Cuenta de negocio

1. Asegúrate de que `qb-management` o `esx_addonaccount` arranca antes que el recurso.
2. Escribe el nombre de la sociedad en la ficha del concesionario desde el creator.

**Resultado:** las compras y ventas del negocio mueven el saldo de esa cuenta. Sin ninguno de los dos recursos el saldo vive en el propio recurso.

### nb-police-creator

1. Instala `nb-police-creator` y arranca ambos recursos.
2. En la consola del servidor escribe `vehicle-exchange-status` y comprueba que policía muestra `nb-police-creator`.

**Resultado:** el recurso policial consulta la matrícula, las matrículas anteriores, el titular actual y los anteriores autorizados. También obtiene las fechas de transferencia y las referencias de documentos con `GetVehicleRecord`. La consulta exige el permiso que indiques en `Config.Integrations.policePermission`.

### nb-carmanager

1. Instala `nb-carmanager` con sus fotos de vehículos.
2. Arranca ambos recursos.

**Resultado:** las fichas, el catálogo, el inventario y las negociaciones usan la foto del vehículo cuando existe. Si falta, el panel dibuja su propia imagen de reserva y la venta no se bloquea.

### Llaves y otros sistemas

1. Abre el archivo de ganchos de servidor del recurso.
2. Rellena las funciones de entrega y retirada de llaves con tu recurso de llaves.
3. Reinicia el recurso.

**Resultado:** al completar una transferencia se entregan las llaves al comprador y se retiran al vendedor. El resto de integraciones funcionan sin tocar ese archivo.
