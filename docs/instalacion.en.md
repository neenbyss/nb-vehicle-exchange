---
title: Installation
description: Install nb-vehicle-exchange, prepare the database, grant permissions and verify that it works.
resource: nb-vehicle-exchange
version: 1.1.1
page: instalacion
---

# Installation

## Requirements

| Resource | Required | Used for |
|---|---|---|
| ESX Legacy, QBCore or Qbox | Yes | Identifies the player, their job and their money. |
| `ox_lib` | Yes | Commands, menus, notifications and keybinds. |
| `oxmysql` | Yes | Stores dealerships, vehicles, operations and documents. |
| `ox_target` or `qb-target` | No | Opens the attention points and showroom files by pointing. Without a target the `E` key is used. |

## Install

1. Copy the `nb-vehicle-exchange` folder into `resources`. Do not rename the folder.
2. Add the start lines to your `server.cfg`, after the framework and the garage:

    ```cfg
    setr nb:locale es
    ensure ox_lib
    ensure oxmysql
    ensure nb-vehicle-exchange
    ```

    `setr nb:locale es` sets every Neenbyss resource to Spanish; use `en` for English. Without that line, each player gets their `ox_lib` language.

3. Restart the server. The resource creates its tables and needs no import.
4. Grant administrator permissions to your license with the next section.

## Database

The resource creates its tables automatically the first time it starts and updates keep your data. If you prefer to control the schema by hand, set `Config.Database.autoMigrate` to `false` and import the SQL file that ships with the resource.

## Grant permissions

```cfg
add_ace group.admin nb_vehicle_exchange.admin allow
add_principal identifier.license:YOUR_LICENSE group.admin
```

Only `nb_vehicle_exchange.admin` opens the administration panel and the creator. Dealership employees need no permissions: their access depends on the role the business holder assigns. The full list is in [Commands and exports](comandos.md).

## Physical contract (optional, ox_inventory)

If you use `ox_inventory`, add this item to `ox_inventory/data/items.lua` and restart `ox_inventory`. Without it the physical contract cannot be delivered:

```lua
['nb_contract'] = {
    label = 'Contrato de compraventa',
    weight = 10,
    stack = false,
    close = true,
    consume = 0,
    description = 'Vehicle sale contract. The buyer uses it to sign.',
},
```

On start, the console tells you whether the item is available. Without `ox_inventory`, digital signing keeps working.

## Verify the installation

1. Type `vehicle-exchange-status` in the server console.
2. Check the line it prints.

```text
framework: qbx | garage: qbx_qb | billing: ledger | police: nb-police-creator | catalog: nb-carmanager | database: ready | dealerships: 0 | pending operations: 0
```

**Result:** the framework and garage lines show the detected resource and the database says `ready`. Then enter the game and type `/vehicle-exchange`: the tablet opens on the home screen.

## Update

1. Replace the `nb-vehicle-exchange` folder with the new version. Keep `config/` if you edited it.
2. Restart the server. New tables are added on their own and your data stays.
3. Check the changelog in case a new version asks to adjust a configuration value.

## Uninstall

1. Type `stop nb-vehicle-exchange` or remove its `ensure` line from `server.cfg`.
2. If you will not install it again, delete its tables from the database. Player vehicles and money no longer depend on this resource.
3. Remove the `add_ace` lines for `nb_vehicle_exchange.admin` if you added them.
