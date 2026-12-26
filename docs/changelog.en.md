---
title: Changelog
description: Changes in each nb-vehicle-exchange version.
resource: nb-vehicle-exchange
version: 1.1.1
page: changelog
---

# Changelog

## 1.1.1 - 2026-12-26

### Fixed

- The language follows the one of the server. Before, it was always Spanish.
- The console no longer fills with diagnostic messages.

## 1.1.0 - 2026-12-26

### Added

- Consignments are created from **Purchases**, in the business panel.
- On-screen notifications appear in `nb-hud` while it runs. Without it, they still use `ox_lib`.

### Changed

- The player tablet shows only personal matters. The business and administration panels are separate.
- Each employee sees only the sections and data their position allows.
- In the Creator you pick people by name, and a position is saved when you capture it.
- The catalog has a maximum price filter, and the vehicle sheet shows the condition of engine and body.

### Fixed

- Sales, purchases and consignments complete once both sides sign.
- An interrupted payment, or one whose refund failed, is no longer charged twice. It waits for manual review.
- Valuation counts the upgrades that are really installed.
- Walking away from one dealership no longer removes the vehicles on display in the others.
- Panels no longer stay blocked after an action.
- The private data of a vehicle is only seen by the player who has it and the dealership staff.
- The minimum negotiable price is no longer sent to players.

## 1.0.0 - 2026-12-22

### Added

- Player to player sales with offer, counter-offer, confirmation from both sides, payment and transfer.
- Independent dealerships with balance, inventory, showroom slots and their own rules.
- Consignment with split between holder and business and vehicle withdrawal.
- Numbered digital documents with confirmations, versions and separate corrections.
- Permanent vehicle history with previous plates and public and private events.
- Employees with roles, per-action permissions, suspension, dismissal and rehiring.
- Fixed, percent of sale or percent of margin commissions, per employee and with pending payout.
- Financial movements, withdrawals, adjustments and reversals with audit.
- Statistics by period, employee and category with charts.
- In-game creator with drafts, publication, duplication and visual showroom editor.
- Automatic sale and purchase with schedule, limits and configurable valuation.
- Global administration with search, corrections, audit and operation recovery.
- Optional integrations with garages, business accounts, `nb-police-creator` and `nb-carmanager`.
- Spanish and English languages.
