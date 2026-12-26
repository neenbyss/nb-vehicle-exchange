---
title: Comandos y exports
description: Comandos, permisos, teclas, exports y eventos de nb-vehicle-exchange para usar desde tus recursos.
resource: nb-vehicle-exchange
version: 1.1.0
page: comandos
---

# Comandos y exports

## Comandos

| Comando | Argumentos | Dónde | Quién | Efecto |
|---|---|---|---|---|
| `/vehicle-exchange` | — | Chat | Todos | Abre la tablet del jugador. |
| `/vehicle-exchange-dealer` | — | Chat | Empleados de concesionario | Abre el panel empresarial del concesionario donde trabajas. |
| `/vehicle-exchange-admin` | — | Chat | `nb_vehicle_exchange.admin` | Abre el panel de administración global. |
| `/vehicle-exchange-creator` | — | Chat | `nb_vehicle_exchange.admin` | Abre el creator de concesionarios. |
| `vehicle-exchange-status` | — | Consola del servidor | Solo la consola | Muestra el framework, el garaje, la cuenta de negocio y los recursos detectados. |

Cambia los nombres de los comandos en `Config.Commands`.

## Permisos

| Permiso (ACE) | Permite |
|---|---|
| `nb_vehicle_exchange.admin` | Abrir `/vehicle-exchange-admin` y `/vehicle-exchange-creator` y usar las acciones de administración. |

Los empleados de un concesionario no usan permisos ACE. Su acceso depende del puesto y de los permisos que les asigna el dueño del negocio.

## Teclas

| Tecla | Acción |
|---|---|
| `F7` | Abre la tablet del jugador. |
| `F8` | Ofrece tu vehículo al jugador más cercano. |
| `E` | Interactúa con un punto de atención o un vehículo en exhibición cuando no hay target instalado. |

Cada jugador puede cambiar `F7` y `F8` en Ajustes > Asignación de teclas > FiveM.

## Exports de cliente

| Export | Para qué sirve |
|---|---|
| `OpenPanel` | Abre la tablet en una vista concreta. |
| `ClosePanel` | Cierra la tablet. |
| `IsPanelOpen` | Indica si la tablet está abierta. |

### `OpenPanel`

Abre la tablet en la vista indicada.

- **Argumentos:** `view` (opcional): `'player'`, `'dealer'`, `'admin'` o `'creator'`. Por defecto `'player'`. `context` (opcional): tabla con la pantalla inicial, por ejemplo `{ screen = 'sell' }`.
- **Devuelve:** tabla con `success`.

```lua
exports['nb-vehicle-exchange']:OpenPanel('player', { screen = 'sell' })
```

### `ClosePanel`

Cierra la tablet si está abierta.

- **Argumentos:** ninguno.
- **Devuelve:** tabla con `success`.

```lua
exports['nb-vehicle-exchange']:ClosePanel()
```

### `IsPanelOpen`

Indica si la tablet está abierta.

- **Argumentos:** ninguno.
- **Devuelve:** `true` o `false`.

```lua
if exports['nb-vehicle-exchange']:IsPanelOpen() then
    exports['nb-vehicle-exchange']:ClosePanel()
end
```

## Exports de servidor

| Export | Para qué sirve |
|---|---|
| `IsAdmin` | Comprueba si un jugador tiene permiso de administración. |
| `GetVehicleRecord` | Devuelve el registro policial de un vehículo por matrícula. |
| `GetVehicleHistory` | Devuelve el historial completo de un vehículo por matrícula. |
| `GetPublicVehicle` | Devuelve la ficha pública de un vehículo por matrícula. |
| `GetDealers` | Lista los concesionarios publicados. |
| `GetVehicleById` | Devuelve el registro de un vehículo por su identificador. |

### `IsAdmin`

Indica si un jugador tiene el permiso de administración.

- **Argumentos:** `source` (número): el id del jugador.
- **Devuelve:** `true` o `false`.

```lua
if exports['nb-vehicle-exchange']:IsAdmin(source) then
    print('Administrator')
end
```

### `GetVehicleRecord`

Devuelve los datos de titularidad y transferencias de un vehículo para un sistema policial.

- **Argumentos:** `source` (número): el id del agente. `plate` (cadena): la matrícula actual o anterior.
- **Devuelve:** tabla con `plate`, `previousPlates`, `model`, `owner`, `previousOwners`, `transfers`, `contractReferences`, `registrationStatus` y `transferStatus`; o `nil` si el agente no tiene permiso o el vehículo no existe.

```lua
local record = exports['nb-vehicle-exchange']:GetVehicleRecord(source, 'AB12CD')
if record then
    print(record.plate, record.owner and record.owner.name)
end
```

### `GetVehicleHistory`

Devuelve todos los eventos de un vehículo, incluidos los privados.

- **Argumentos:** `source` (número): el id del agente. `plate` (cadena): la matrícula actual o anterior.
- **Devuelve:** lista de eventos con `type`, `origin`, `createdAt`, `actorName`, `contractId`, `dealerId` y `details`; o `nil` si el agente no tiene permiso.

```lua
local events = exports['nb-vehicle-exchange']:GetVehicleHistory(source, 'AB12CD')
if events then
    print(#events)
end
```

### `GetPublicVehicle`

Devuelve la información comercial pública de un vehículo por matrícula.

- **Argumentos:** `plate` (cadena): la matrícula.
- **Devuelve:** tabla con `plate`, `model`, `events`, `transfers`, `available` y `listedPrice`; o `nil` si no existe.

```lua
local vehicle = exports['nb-vehicle-exchange']:GetPublicVehicle('AB12CD')
if vehicle and vehicle.available then
    print(vehicle.listedPrice)
end
```

### `GetDealers`

Lista los concesionarios publicados con su resumen público.

- **Argumentos:** ninguno.
- **Devuelve:** lista de concesionarios con `id`, `name`, `description`, `logo`, `accent`, `location`, `available` y `open`.

```lua
for _, dealer in ipairs(exports['nb-vehicle-exchange']:GetDealers()) do
    print(dealer.id, dealer.name)
end
```

### `GetVehicleById`

Devuelve el registro de un vehículo por su identificador persistente.

- **Argumentos:** `vehicleId` (número): el identificador del vehículo.
- **Devuelve:** tabla con la misma forma que `GetVehicleRecord`; o `nil` si no existe.

```lua
local vehicle = exports['nb-vehicle-exchange']:GetVehicleById(12)
if vehicle then
    print(vehicle.plate, vehicle.owner and vehicle.owner.name)
end
```

## Eventos

| Evento | Cuándo se emite |
|---|---|
| `nb-vehicle-exchange:server:ownershipTransferred` | Al completarse una venta o transferencia de propiedad. |
| `nb-vehicle-exchange:server:contractCompleted` | Al completarse cualquier documento. |
| `nb-vehicle-exchange:server:consignmentStarted` | Al completarse un acuerdo de consignación. |
| `nb-vehicle-exchange:server:consignmentEnded` | Al terminar una consignación. |
| `nb-vehicle-exchange:server:dealerPublished` | Al publicar o reactivar un concesionario. |
| `nb-vehicle-exchange:server:dealerDisabled` | Al desactivar un concesionario. |
| `nb-vehicle-exchange:server:dealerInventoryChanged` | Al cambiar el inventario o la exhibición de un concesionario. |

### `nb-vehicle-exchange:server:ownershipTransferred`

Se emite cuando una operación completada cambia el titular de un vehículo. Datos: `v`, `src`, `contractId`, `contractNumber`, `contractType`, `vehicleId`, `plate`, `model`, `price`, `dealerId`, `from` y `to`.

```lua
AddEventHandler('nb-vehicle-exchange:server:ownershipTransferred', function(data)
    print(data.plate, data.from.type, data.to.type)
end)
```

### `nb-vehicle-exchange:server:contractCompleted`

Se emite cuando un documento queda completado, sea del tipo que sea. Datos: `v`, `src`, `contractId`, `contractNumber`, `contractType`, `vehicleId`, `plate`, `model`, `price` y `dealerId`.

```lua
AddEventHandler('nb-vehicle-exchange:server:contractCompleted', function(data)
    print(data.contractNumber, data.contractType)
end)
```

### `nb-vehicle-exchange:server:consignmentStarted`

Se emite cuando las dos partes completan un acuerdo de consignación. Datos: `v`, `src`, `contractId`, `contractNumber`, `vehicleId`, `plate` y `dealerId`.

```lua
AddEventHandler('nb-vehicle-exchange:server:consignmentStarted', function(data)
    print('Consignment started', data.plate)
end)
```

### `nb-vehicle-exchange:server:consignmentEnded`

Se emite cuando una consignación se cancela o se vende. Datos: `v`, `src`, `contractId`, `contractNumber`, `vehicleId`, `plate` y `dealerId`.

```lua
AddEventHandler('nb-vehicle-exchange:server:consignmentEnded', function(data)
    print('Consignment ended', data.plate)
end)
```

### `nb-vehicle-exchange:server:dealerPublished`

Se emite al publicar un concesionario o reactivarlo. Datos: `v`, `src`, `dealerId` y `name`.

```lua
AddEventHandler('nb-vehicle-exchange:server:dealerPublished', function(data)
    print('Dealership available', data.name)
end)
```

### `nb-vehicle-exchange:server:dealerDisabled`

Se emite al desactivar un concesionario. Datos: `v`, `src` y `dealerId`.

```lua
AddEventHandler('nb-vehicle-exchange:server:dealerDisabled', function(data)
    print('Dealership disabled', data.dealerId)
end)
```

### `nb-vehicle-exchange:server:dealerInventoryChanged`

Se emite cuando cambia el inventario o la exhibición de un concesionario. Datos: `v`, `src` y `dealerId`.

```lua
AddEventHandler('nb-vehicle-exchange:server:dealerInventoryChanged', function(data)
    print('Inventory changed', data.dealerId)
end)
```
