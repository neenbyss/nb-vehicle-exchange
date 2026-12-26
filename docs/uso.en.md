---
title: Usage
description: What each nb-vehicle-exchange screen does, how to sell a vehicle, how to run a dealership and what basic settings it offers.
resource: nb-vehicle-exchange
version: 1.1.1
page: uso
---

# Usage

## Access

Players open the tablet with `/vehicle-exchange` or the `F7` key. With `F8` they offer their vehicle to the nearest player. A dealership employee opens the business panel with `/vehicle-exchange-dealer`. Administrators use `/vehicle-exchange-admin` and `/vehicle-exchange-creator`. A player without permission who types an administrator command receives the **You do not have permission** notice.

The tablet shows only personal matters: `Home` with what is waiting for you, `My vehicles`, `Sell`, `Dealerships`, `Negotiations`, `Contracts` and `Plate check`. Whoever works at a dealership or administers the server finds `My business` and `Administration` apart, under `Other panels`.

The business panel shows each position only its own sections. For example, reception sees the overview and the inventory, without balance or finance.

## Players

### Sell a vehicle to another player

1. Open `Sell` and pick the car. You can also press `Sell` from `My vehicles`.
2. Choose `To another player`, select the nearby buyer and write the price.
3. Press `Send offer` and wait for the answer.

**Result:** the negotiation appears in `Negotiations` with its offer history and the vehicle stays reserved while it is open.

### Answer an offer

1. Open `Negotiations`, open the negotiation and review the history.
2. Write a counter-offer and press `Send counter-offer`, or press `Accept`.

**Result:** if you accept, the other party receives a document to confirm. The operation completes when both parties confirm it.

### Confirm a document

1. Open `Contracts` and open the pending document.
2. Review parties, vehicle, price and conditions.
3. Press `Sign contract` and wait for the other party's confirmation.

**Result:** the money changes hands, the vehicle goes to the buyer and both keep the completed document.

### Buy from a dealership

1. Open `Dealerships`, pick one and open its catalog.
2. Select a vehicle and review its file.
3. Press `Buy now` if the dealership has automatic sale enabled, or `Request attention` to talk to an employee.

**Result:** with automatic sale the vehicle enters your garage when you confirm the payment. With attention, an employee receives the notice and can prepare an offer.

### Check a vehicle history

1. Open `Plate check`.
2. Write a plate and press `Look up`.

**Result:** you see the model, the holder changes enabled by the server and its public events.

## Administrators

![Player tablet with vehicles, pending offers and recent documents](assets/uso-player-home.png)

### Create a dealership

1. Type `/vehicle-exchange-creator` and press `Create draft`.
2. In `Identity`, write the name and pick the business holder from the list, by name or ID.
3. In `Location and attention`, use `Use my position` for the premises and for the attention point.
4. In `Showroom`, press `Place vehicle in the world`, move it into place and confirm with `E`.
5. In `Rules and limits` and `Commissions`, adjust what the business needs.
6. Open `Publish` and press `Publish`.

**Result:** the dealership appears in every player's tablet and its holder can open the business panel.

![Creator with the identity tab of a dealership](assets/uso-creator.png)

### Manage global administration

1. Type `/vehicle-exchange-admin`.
2. In `Global search`, search a plate, a document or a character.
3. Open a vehicle record to change its plate, correct data or incorporate an existing vehicle.
4. Review `Operations` and press `Retry` on a failed operation if you want to resume it.

**Result:** every change is stored in `Audit` with its administrator, reason and previous and new state.

![Administration panel with the server dealerships](assets/uso-admin.png)

### Run a dealership as its holder

1. Open `/vehicle-exchange-dealer` and enter the dealership where you work.
2. In `Employees`, pick a nearby player, assign a role and press `Hire`.
3. In `Inventory`, open a vehicle to set its price and showroom slot.
4. In `Finance`, review the pending commissions and press `Pay selected`.

**Result:** staff work with the permissions of their role and every sale leaves its movement and its commission recorded.

![Business panel with the business overview](assets/uso-dealer.png)

## Processes

### Close a sale between two players

1. The seller opens `My vehicles`, presses `Sell` and sends the offer to the buyer.
2. The buyer opens `Negotiations` and answers with a counter-offer.
3. The seller accepts the counter-offer and the document is generated.
4. The seller and the buyer confirm the document in `Contracts`.
5. The buyer checks the vehicle in `My vehicles`.

**Result:** the seller has the money, the buyer has the vehicle and both keep the document and the updated history.

### Negotiate the purchase of a vehicle at a dealership

1. The client visits the dealership and presses `Request attention`.
2. An employee with purchase permission opens `Purchases`, picks the nearby client and their vehicle.
3. The employee writes an offer and sends it; the client receives it in `Negotiations`.
4. The client counter-offers and the employee answers or approves within their limits.
5. Once a price is agreed, the manager approves if needed and both parties confirm.
6. The vehicle appears in `Inventory` with its listed price.

**Result:** the payment came from the business account and the vehicle is available to resell. The employee who bought it is recorded.

### Handle an employee leaving

1. The business holder opens `/vehicle-exchange-dealer` and enters `Employees`.
2. Press `Dismiss` on the employee record.
3. Check in `Statistics` that their sales still count.
4. In `Finance`, pay the pending commissions you want to settle.

**Result:** the employee loses access to the panel, their operations and commissions stay in the history and they can be hired again.

### Put a vehicle on consignment

1. An employee with consignment permission opens `Purchases`, presses `Consign`, picks the customer and their vehicle, sets the sale price and minimum price, and presses `Create agreement`.
2. The vehicle holder confirms the document in `Contracts` and the employee confirms it from `Purchases`, in the business panel.
3. The vehicle enters `Inventory` as consignment and can be exhibited.
4. When it sells, the payment is split between the holder and the business according to the commission.
5. If the holder wants it back, they open the vehicle file in `My vehicles` and press `Request withdrawal`.
6. If the term ends without a sale, the vehicle leaves the inventory and is free for its holder again.

**Result:** the holder receives their share, the business its commission and the document is completed.

### Set up a dealership showroom

1. Open `/vehicle-exchange-creator` and edit the dealership.
2. Open `Showroom` and press `Place vehicle in the world`.
3. Move the vehicle with `W` and `S`, rotate it with `A` and `D` and confirm with `E`.
4. Repeat for each slot and press `Publish`.
5. In the business panel, assign each inventory vehicle to a slot.

**Result:** vehicles are shown in the world with the configured information and leave the showroom when sold.

## Basic settings

General settings live in the files under `config/`. The business and its rules are changed from the business panel and the creator, without editing files.

### Language

Write `setr nb:locale es` in your `server.cfg`, before the `ensure` lines, to set every Neenbyss resource to Spanish. Without that line, each player gets their `ox_lib` language. A code in `Config.Locale` forces only this resource; the default is `'auto'`.

| Code | Language |
|---|---|
| `es` | Spanish |
| `en` | English |

### Command names

Change the command names in `Config.Commands`. Write `''` to disable one.

### Currency and default commission

`Config.Business.currency` sets the symbol shown next to amounts. `Config.Business.defaultCommission` sets the commission a new dealership starts with; each business can change it later.

### Default rules of a new business

`Config.Business.defaultSettings` sets the limits a dealership starts with: minimum and maximum prices, inventory capacity, discounts and schedule. All of it can be changed from the panel.

### Garage and keys

`Config.Transfer.noSlotBehavior` chooses what happens when the buyer has no free slot. The options are `'require_slot'`, `'temporary_depot'` and `'commercial_garage'`. `Config.Transfer.depotGarage` names the depot garage.

### Valuation

`Config.Valuation.basePrice` is the reference value of a standard vehicle and `Config.Valuation.dealer.buyFactor` the share a dealership pays by default. `Config.Valuation.referencePrices` lets you set a price per model and `Config.Valuation.models` its display name and category.

### Help on screen

`Config.Help.enabled` shows the `Help` button and `Config.Help.url` opens an external guide. `Config.Brand.colors` changes the panel colors.

## Limits and persistence

- Vehicles, negotiations, documents, inventory, movements and audit are stored in the database and survive restarts.
- Offers expire according to `Config.Business.negotiation.expiryMinutes`, 1440 minutes by default.
- A vehicle can only have one open operation at a time.
- Pending offers and documents can be cancelled; completed documents are not modified, they are only corrected with a separate record.
- Record retention is controlled with `Config.Transfer.history.retentionDays`; with `0` everything is kept.
