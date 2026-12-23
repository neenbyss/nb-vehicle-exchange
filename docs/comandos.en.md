---
title: Commands and exports
description: nb-vehicle-exchange commands, permissions, keybinds, exports and events for your other resources.
resource: nb-vehicle-exchange
version: 1.0.0
page: comandos
---

# Commands and exports

## Commands

| Command | Arguments | Where | Who | Effect |
|---|---|---|---|---|
| `/vehicle-exchange` | — | Chat | Everyone | Opens the player tablet. |
| `/vehicle-exchange-dealer` | — | Chat | Dealership employees | Opens the business panel of the dealership where you work. |
| `/vehicle-exchange-admin` | — | Chat | `nb_vehicle_exchange.admin` | Opens the global administration panel. |
| `/vehicle-exchange-creator` | — | Chat | `nb_vehicle_exchange.admin` | Opens the dealership creator. |
| `vehicle-exchange-status` | — | Server console | Console only | Shows the detected framework, garage, business account and resources. |

Change the command names in `Config.Commands`.

## Permissions

| Permission (ACE) | Allows |
|---|---|
| `nb_vehicle_exchange.admin` | Opening `/vehicle-exchange-admin` and `/vehicle-exchange-creator` and using the administration actions. |

Dealership employees do not use ACE permissions. Their access depends on the role and permissions their business holder assigns.

## Keybinds

| Key | Action |
|---|---|
| `F7` | Opens the player tablet. |
| `F8` | Offers your vehicle to the nearest player. |
| `E` | Interacts with an attention point or a showroom vehicle when no target is installed. |

Players can rebind `F7` and `F8` in Settings > Key Bindings > FiveM.

## Client exports

| Export | What it is for |
|---|---|
| `OpenPanel` | Opens the tablet on a given view. |
| `ClosePanel` | Closes the tablet. |
| `IsPanelOpen` | Tells whether the tablet is open. |

### `OpenPanel`

Opens the tablet on the given view.

- **Arguments:** `view` (optional): `'player'`, `'dealer'`, `'admin'` or `'creator'`. Default `'player'`. `context` (optional): table with the initial screen, for example `{ screen = 'sell' }`.
- **Returns:** table with `success`.

```lua
exports['nb-vehicle-exchange']:OpenPanel('player', { screen = 'sell' })
```

### `ClosePanel`

Closes the tablet if it is open.

- **Arguments:** none.
- **Returns:** table with `success`.

```lua
exports['nb-vehicle-exchange']:ClosePanel()
```

### `IsPanelOpen`

Tells whether the tablet is open.

- **Arguments:** none.
- **Returns:** `true` or `false`.

```lua
if exports['nb-vehicle-exchange']:IsPanelOpen() then
    exports['nb-vehicle-exchange']:ClosePanel()
end
```

## Server exports

| Export | What it is for |
|---|---|
| `IsAdmin` | Checks whether a player has the administration permission. |
| `GetVehicleRecord` | Returns the police record of a vehicle by plate. |
| `GetVehicleHistory` | Returns the full history of a vehicle by plate. |
| `GetPublicVehicle` | Returns the public file of a vehicle by plate. |
| `GetDealers` | Lists the published dealerships. |
| `GetVehicleById` | Returns the record of a vehicle by its identifier. |

### `IsAdmin`

Tells whether a player has the administration permission.

- **Arguments:** `source` (number): the player id.
- **Returns:** `true` or `false`.

```lua
if exports['nb-vehicle-exchange']:IsAdmin(source) then
    print('Administrator')
end
```

### `GetVehicleRecord`

Returns the holder and transfer data of a vehicle for a police system.

- **Arguments:** `source` (number): the officer id. `plate` (string): the current or previous plate.
- **Returns:** table with `plate`, `previousPlates`, `model`, `owner`, `previousOwners`, `transfers`, `contractReferences`, `registrationStatus` and `transferStatus`; or `nil` if the officer lacks permission or the vehicle does not exist.

```lua
local record = exports['nb-vehicle-exchange']:GetVehicleRecord(source, 'AB12CD')
if record then
    print(record.plate, record.owner and record.owner.name)
end
```

### `GetVehicleHistory`

Returns every event of a vehicle, including private ones.

- **Arguments:** `source` (number): the officer id. `plate` (string): the current or previous plate.
- **Returns:** list of events with `type`, `origin`, `createdAt`, `actorName`, `contractId`, `dealerId` and `details`; or `nil` if the officer lacks permission.

```lua
local events = exports['nb-vehicle-exchange']:GetVehicleHistory(source, 'AB12CD')
if events then
    print(#events)
end
```

### `GetPublicVehicle`

Returns the public commercial information of a vehicle by plate.

- **Arguments:** `plate` (string): the plate.
- **Returns:** table with `plate`, `model`, `events`, `transfers`, `available` and `listedPrice`; or `nil` if it does not exist.

```lua
local vehicle = exports['nb-vehicle-exchange']:GetPublicVehicle('AB12CD')
if vehicle and vehicle.available then
    print(vehicle.listedPrice)
end
```

### `GetDealers`

Lists the published dealerships with their public summary.

- **Arguments:** none.
- **Returns:** list of dealerships with `id`, `name`, `description`, `logo`, `accent`, `location`, `available` and `open`.

```lua
for _, dealer in ipairs(exports['nb-vehicle-exchange']:GetDealers()) do
    print(dealer.id, dealer.name)
end
```

### `GetVehicleById`

Returns the record of a vehicle by its persistent identifier.

- **Arguments:** `vehicleId` (number): the vehicle identifier.
- **Returns:** table with the same shape as `GetVehicleRecord`; or `nil` if it does not exist.

```lua
local vehicle = exports['nb-vehicle-exchange']:GetVehicleById(12)
if vehicle then
    print(vehicle.plate, vehicle.owner and vehicle.owner.name)
end
```

## Events

| Event | When it fires |
|---|---|
| `nb-vehicle-exchange:server:ownershipTransferred` | When a sale or ownership transfer completes. |
| `nb-vehicle-exchange:server:contractCompleted` | When any document completes. |
| `nb-vehicle-exchange:server:consignmentStarted` | When a consignment agreement completes. |
| `nb-vehicle-exchange:server:consignmentEnded` | When a consignment ends. |
| `nb-vehicle-exchange:server:dealerPublished` | When a dealership is published or reactivated. |
| `nb-vehicle-exchange:server:dealerDisabled` | When a dealership is disabled. |
| `nb-vehicle-exchange:server:dealerInventoryChanged` | When a dealership inventory or showroom changes. |

### `nb-vehicle-exchange:server:ownershipTransferred`

Fires when a completed operation changes the holder of a vehicle. Data: `v`, `src`, `contractId`, `contractNumber`, `contractType`, `vehicleId`, `plate`, `model`, `price`, `dealerId`, `from` and `to`.

```lua
AddEventHandler('nb-vehicle-exchange:server:ownershipTransferred', function(data)
    print(data.plate, data.from.type, data.to.type)
end)
```

### `nb-vehicle-exchange:server:contractCompleted`

Fires when a document is completed, whatever its type. Data: `v`, `src`, `contractId`, `contractNumber`, `contractType`, `vehicleId`, `plate`, `model`, `price` and `dealerId`.

```lua
AddEventHandler('nb-vehicle-exchange:server:contractCompleted', function(data)
    print(data.contractNumber, data.contractType)
end)
```

### `nb-vehicle-exchange:server:consignmentStarted`

Fires when both parties complete a consignment agreement. Data: `v`, `src`, `contractId`, `contractNumber`, `vehicleId`, `plate` and `dealerId`.

```lua
AddEventHandler('nb-vehicle-exchange:server:consignmentStarted', function(data)
    print('Consignment started', data.plate)
end)
```

### `nb-vehicle-exchange:server:consignmentEnded`

Fires when a consignment is cancelled or sold. Data: `v`, `src`, `contractId`, `contractNumber`, `vehicleId`, `plate` and `dealerId`.

```lua
AddEventHandler('nb-vehicle-exchange:server:consignmentEnded', function(data)
    print('Consignment ended', data.plate)
end)
```

### `nb-vehicle-exchange:server:dealerPublished`

Fires when a dealership is published or reactivated. Data: `v`, `src`, `dealerId` and `name`.

```lua
AddEventHandler('nb-vehicle-exchange:server:dealerPublished', function(data)
    print('Dealership available', data.name)
end)
```

### `nb-vehicle-exchange:server:dealerDisabled`

Fires when a dealership is disabled. Data: `v`, `src` and `dealerId`.

```lua
AddEventHandler('nb-vehicle-exchange:server:dealerDisabled', function(data)
    print('Dealership disabled', data.dealerId)
end)
```

### `nb-vehicle-exchange:server:dealerInventoryChanged`

Fires when a dealership inventory or showroom changes. Data: `v`, `src` and `dealerId`.

```lua
AddEventHandler('nb-vehicle-exchange:server:dealerInventoryChanged', function(data)
    print('Inventory changed', data.dealerId)
end)
```
