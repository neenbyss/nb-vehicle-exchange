---
title: Common errors
description: Frequent nb-vehicle-exchange symptoms, their cause and how to fix them.
resource: nb-vehicle-exchange
version: 1.1.0
page: problemas
---

# Common errors

Check the server console and the client console (F8) first.

## Quick fixes

| Symptom | Cause | Fix |
|---|---|---|
| `/vehicle-exchange-admin` answers **You do not have permission**. | Your license lacks `nb_vehicle_exchange.admin`. | Review the lines in [Grant permissions](instalacion.md) and restart the server. |
| The tablet does not open. | `ox_lib` is missing or the resource started before the framework. | Put `ensure ox_lib` and the framework before `ensure nb-vehicle-exchange`. |
| A sale fails with **The garage did not answer**. | The garage did not start or its table lacks the expected columns. | Check the garage line in `vehicle-exchange-status` and review the console. |
| A sale fails with **There are not enough funds** or **One of the parties is not online** when confirming. | At that moment the buyer lacked funds or the other party was offline. No money moved. | Fix the cause and confirm the operation again; there is no need to create another offer. |
| An operation shows **Manual review** in Administration. | The server stopped while the payment was being taken, or a refund did not complete. It is not retried on its own so nobody is charged twice. | Check the balances of the player and the dealership and fix what is missing by hand. |
| A vehicle does not appear in **My vehicles**. | Its plate is not registered and was not found in the garage. | Press **Sync garage** or incorporate it from administration. |
| **Pay commissions** fails with **There are not enough funds**. | The business account does not cover the commission. | Add funds or pay fewer commissions at once. |
| Saving a dealership shows **The color is not valid** or **The logo address must start with https://**. | The color only accepts `#rrggbb` and the logo only accepts `https://` addresses. | Pick the color with the selector and paste a secure image address, or leave the field empty. |
| Automatic sale is not offered. | It is disabled or outside its schedule. | Enable it in the business settings and review its time range. |

## Detailed fixes

### The dealership does not appear to players

**Cause:** the establishment is still a draft or is disabled.

1. Open `/vehicle-exchange-creator`.
2. Check that the status is published and that it has a holder assigned.
3. If it was disabled, press `Enable`.

**Check:** the dealership appears in `Dealerships` on a player's tablet.

### The employee cannot open the business panel

**Cause:** they have no record in that dealership, or they are suspended or dismissed.

1. Open `/vehicle-exchange-dealer` as the business holder.
2. Enter `Employees` and review the player's status.
3. If missing, hire them with access permission; if suspended or dismissed, reactivate them or hire them again.

**Check:** the employee opens `/vehicle-exchange-dealer` and sees their role.

### The operation fails halfway

**Cause:** one transfer step did not answer, for example the garage or the payment.

1. Open `/vehicle-exchange-admin`.
2. Enter `Operations` and find the failed operation.
3. Press `Retry` once the garage or the money system answers again.

**Check:** the operation moves to done or closes without charging, and the vehicle and the money stay in one state. If it closed without charging after a charge, review the audit and reverse the movement.

### The physical contract does not reach the player

1. Check the console on start: if it says `contract item "nb_contract" is not available`, add the item as described in the installation page and restart `ox_inventory`.
2. Set `Config.Debug = true` and repeat the action: every step writes a `[contract-item]` line with the player, the contract and the reason for the failure.
3. If the seller's inventory is full they get a no-space notice. If they lose the item they can generate another one: the previous copy is voided.

## Diagnostics

Run this command in the server console:

```text
vehicle-exchange-status
```

The output shows the framework, garage, business account, police, vehicle photos and database state. If an optional integration says `none`, that resource is not started or started later.

## Before asking for support

- nb-vehicle-exchange version.
- Framework and its version.
- Garage, business account and target installed.
- Steps to reproduce the problem.
- Exact console error.
- Screenshot, if the problem is visual.
- Never send passwords, license keys or webhooks.
