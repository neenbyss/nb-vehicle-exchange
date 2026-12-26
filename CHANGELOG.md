# Changelog

Format: [Keep a Changelog](https://keepachangelog.com/en/1.1.0/). Versioning: [SemVer](https://semver.org/).

## [1.1.1] - 2026-12-26

### Fixed

- `Config.Locale` ships as `'auto'` again, so the resource follows the language of the server instead of forcing Spanish.
- `Config.Debug` ships off, so the console no longer fills with diagnostic messages.

## [1.1.0] - 2026-12-26

### Added

- On-screen notifications appear in `nb-hud` while it runs, in each player's design. Without it, they still use `ox_lib`.
- Consignments can be created from `Purchases` in the business panel; until now no screen did it.

### Changed

- Creator: the dealership holder is picked from the connected players by name or ID instead of typing an identifier; the same picker is used to import a vehicle. An identifier can still be pasted for someone who is offline.
- Creator: capturing your position saves it at once, typed coordinates are saved on leaving the field, and there is no apply button. Showroom slots no longer ask for a vehicle model, and an empty slot is added where you stand. The society account is only asked for when an external account resource is in use. The manager identifier field, which had no effect, is gone: hire the manager from `Employees`.
- Player tablet: only personal matters. Home lists what is waiting for you; `Sell` has its own section; the business and administration panels moved to a separate "Other panels" block; deals you handle as dealership staff are only in the business panel; negotiation tabs no longer overlap; the history section is now a plate check, with your own operations under contracts.
- Business panel: each position sees only its sections. Consignments and their withdrawals are handled under purchases, and pending approvals can be given there.
- Players no longer see the pricing formula, the suggested dealership prices, the automatic purchase ceiling or character identifiers on documents.
- Staff without the matching permission no longer receive the business balance, its commission rules or what was paid for each vehicle.
- Player catalog: maximum price filter, result count and a clear button; typed filters send one request after a pause; every server category is listed.
- Vehicle sheet: engine and body shown as condition bars, upgrades named in the player's language, the balance left after buying (or the shortfall), and the discounted amount with the list price struck through.
- Dealership cards are tinted with their brand color and an open dealership is shown in green.
- Creator and dealership settings share `BrandFields` (color picker with hex input, logo with live preview); the creator identity tab groups brand and ownership fields.

### Fixed

- Consignment: no sale of a consigned vehicle could complete, and withdrawing one always failed. An expired consignment now releases the vehicle and its showroom slot on its own. The holder can no longer buy their own car or block the dealership with an open offer.
- Automatic sale, automatic purchase and the attention request failed on every use.
- The player catalog always answered with an error, the inventory sheet and the price change broke, and the statistics tab never loaded.
- Delivering a sold vehicle to the garage failed when the plate already existed, and a resale reset its engine, body and latest upgrades.
- `requireNearVehicle` and `evictPhysicalVehicle` in `config/transfer.lua` had no effect. Both work now; with the default settings the seller's vehicle is removed from the world when the sale completes.
- Publishing a dealership a second time could drop its showroom assignments and the manager's settings; enabling a never-published draft published it; changing the holder left the previous one in full control, who now becomes manager.
- A finance movement could be reversed twice, creating money.
- Police and vehicle records listed staff names as previous owners and lost their documents after a plate change.
- Importing a vehicle that is not in the garage no longer invents one.
- Catalog sheet: the consignment label appeared twice and a sold vehicle still offered staff attention.
- Business and administration panels stayed busy and stopped responding after almost any action, because the action waited for its own refresh.
- Staff were never offered the dealership's signature, so purchases, sales and consignments made by a dealership could not be completed from the tablet.
- Valuation: installed upgrades were matched by names the garage never uses (`engine` instead of `modEngine`), so real upgrades added nothing while the wheel type counted as one. Estimates, suggested prices and automatic purchase offers now follow the installed upgrades, so they change for tuned vehicles.
- Vehicle sheet: the whole garage property table (paint, fuel, health) could be listed as upgrades.
- Instant purchase: the confirmation button showed the list price even when the server charged the discounted one.
- Searches in the administration and dealership inventory no longer queue one request per key, and a failed search no longer leaves the spinner running.
- Showroom: walking away from one dealership removed the proximity areas of all of them, so no display vehicle appeared again until the next inventory change. Areas, vehicles and targets are now tracked per dealership; refreshes no longer stack duplicate areas, a model that finishes loading after you left spawns nothing, and attention points follow moved or disabled dealerships.
- Slot placement: the preview ignored where the camera was facing and used the ground normal as the position when the probe hit; the mouse was locked and the tablet covered the view. The device now hides while placing, the camera can be turned, and movement keys only move the preview. Closing the panel while the model loads cancels cleanly, and an invalid model no longer leaves the creator stuck in placing mode.
- Dealership panel: a slow response for a previously opened dealership can no longer overwrite the current one.
- Contracts: a failed instant purchase cancels its deal, and its leftover document can no longer be signed to complete it later at the old price. Administration can no longer re-run a payment whose refund failed, which would charge twice.
- Creator: a second click while the model loads cannot start a second placement.
- Creator: the dealership cards and the publish summary labelled the number of display slots as "Status".
- Brand fields in the creator and dealership settings now line up by their labels; the administration vehicle search shows its whole hint.
- Administration: an operation whose refund failed now reads "Manual review" instead of offering a retry the server refuses.
- Transfers: a failure before any value moved (validation, an offline party, a buyer without funds) was stored as a permanent failure, so signing again always returned the old error. Those failures now start a fresh attempt; failures after money moved still wait for administration.
- Transfers: when the payout failed after the buyer was charged, the refund result was ignored and, for dealership sales, never attempted. The refund is now verified and an unrecoverable one is reported as `reversal_failed`.
- Transfers: a dealership purchase now checks the price and the deal lock like the player sale does.
- Transfers: a payment interrupted by a restart or an error could be taken a second time on retry, and recovery recorded it as closed without charging. It is now left for manual review (`money_unverified`).
- Transfers: retrying after a refunded delivery skipped every check, so a vehicle the seller no longer owned could be charged and delivered again. The retry now validates from scratch.
- Instant purchase and sale: a failure that moved nothing left a document pending signature that administration could later complete, charging the player. The document and its operation are now closed.
- Administration: the operations table showed internal codes for type, step and error.
- Creator: unsaved changes were discarded without warning when going back to the list or to administration.
- Counts of one now read in the singular.
- Dealership and admin panels crashed on several calls: services called each other's methods with `.` instead of `:` (the dealer summary, contracts, stats and negotiation lists), `EmployeeService` referenced fields it does not have (hire, rehire, fire and suspend could not run), and the admin vehicle list called a method that does not exist.
- Player sale: the transfer rejected the vehicle with "cannot be transferred right now" because the sale itself had locked it. A locked vehicle is now accepted when the open deal is the one of the contract being signed.
- Signing: the transfer never ran after both parties signed (the completeness check received the signature table instead of the contract), leaving the sale pending forever.
- Accepting, rejecting, cancelling or countering a negotiation always answered "negotiation closed": the status transition bound the id and the status list in the wrong order, so no row ever matched. Same fix for dealership inventory transitions.
- Physical contract: the item is now defined in `ox_inventory/data/items.lua` (documented), the sign panel loads the contract, and issuing no longer depends on resource start order. A reissue voids the previous copy; a startup check and `[contract-item]` log lines explain any failure.
- Garage sync no longer fails on vehicles with engine or body health 1000: the garage 0-1000 value is converted to the 0-100 condition percentage.

### Security

- `getVehicle` returned the private file of any dealership-owned vehicle (previous owners, event details, the open deal and listing terms) to any player. It now requires ownership or membership in that dealership.
- The public showroom data included each listing's minimum negotiable price; it is no longer sent to clients.
- Dealership accent color and logo were stored as free text and rendered as a CSS custom property and an image source. `DealerRules.normalizeAccent` / `normalizeLogo` now canonicalize them (`#rrggbb`; `https://` or `nui://` only) on create, draft save, publish and profile update; invalid values answer `invalid_color` / `invalid_logo`. A stored legacy logo is kept untouched unless the editor changes it.

## [1.0.0] - 2026-12-22

### Added

- Player to player sales: offers, counter-offers, dual confirmation, digital document, payment, ownership transfer and history.
- Independent dealerships with balance, inventory, showroom slots, employees, permissions, rules and automatic sale and purchase.
- Consignment agreements with split payments and withdrawal.
- Permanent vehicle history with plate aliases and admin corrections.
- In-game dealership creator with drafts, publication and visual showroom placement.
- Global administration with search, audit, corrections and operation recovery.
- Optional integrations with garage, society billing, nb-police-creator and nb-carmanager.
