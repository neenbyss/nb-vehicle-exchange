---
title: Integrations
description: Frameworks, garages, business accounts, police and vehicle photos that nb-vehicle-exchange detects automatically.
resource: nb-vehicle-exchange
version: 1.0.0
page: integraciones
---

# Integrations

## Frameworks

| Framework | Status |
|---|---|
| ESX Legacy | Supported |
| QBCore | Supported |
| Qbox | Supported |
| Standalone | Supported without player money |

The resource detects the framework at start. You do not need to configure it. If you need to force one, change `Config.Integrations.framework`.

## Dependencies

| Resource | Used for | Without it |
|---|---|---|
| `ox_lib` | Commands, menus, notifications and keybinds. | The resource does not start. |
| `oxmysql` | Stores dealerships, vehicles, operations and documents. | The resource does not start. |

## Optional integrations

| Type | Supported resources | With none |
|---|---|---|
| Target | `ox_target`, `qb-target` | The `E` key is used near points. |
| Garage | Qbox and QBCore (`player_vehicles`), ESX Legacy (`owned_vehicles`) | The resource's own registry is used. |
| Business account | `qb-management`, `esx_addonaccount` | The business balance is stored inside the resource. |
| Police | `nb-police-creator` | Police records are not shared. |
| Vehicle photos | `nb-carmanager` | The photo stored in the file or the fallback image is used. |
| On-screen notifications | `nb-hud` 0.4.0 or later | The ones from `ox_lib` are used. |

## Connect with other resources

### ox_target or qb-target

1. Install the target and make sure it starts before `nb-vehicle-exchange`.
2. Restart `nb-vehicle-exchange`.

**Result:** players use the attention points and showroom files by pointing. Without a target everything keeps working with the `E` key.

### Garage

1. Keep your garage started before `nb-vehicle-exchange`.
2. If you use a custom garage with different tables, add its connection in the garage folder and set `Config.Integrations.garage` to its name.

**Result:** completing a sale updates the vehicle holder in the garage and delivers it to the buyer. `Config.Transfer.noSlotBehavior` decides what happens when the buyer has no free slot.

### Business account

1. Make sure `qb-management` or `esx_addonaccount` starts before the resource.
2. Write the society name in the dealership file from the creator.

**Result:** business purchases and sales move the balance of that account. With neither resource the balance lives inside the resource.

### nb-police-creator

1. Install `nb-police-creator` and start both resources.
2. Type `vehicle-exchange-status` in the server console and check that the police line shows `nb-police-creator`.

**Result:** the police resource queries the plate, previous plates, current holder and authorized previous holders. It also gets transfer dates and document references with `GetVehicleRecord`. The query requires the permission set in `Config.Integrations.policePermission`.

### nb-carmanager

1. Install `nb-carmanager` with its vehicle photos.
2. Start both resources.

**Result:** files, catalog, inventory and negotiations use the vehicle photo when one exists. When it is missing, the panel draws its own fallback image and the sale is not blocked.

### Keys and other systems

1. Open the resource server hooks file.
2. Fill the key handover and key revocation functions with your keys resource.
3. Restart the resource.

**Result:** completing a transfer hands the keys to the buyer and revokes them from the seller. Every other integration works without touching that file.
