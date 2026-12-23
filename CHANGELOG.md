# Changelog

Format: [Keep a Changelog](https://keepachangelog.com/en/1.1.0/). Versioning: [SemVer](https://semver.org/).

## [Unreleased]

### Fixed

- Dealership and admin panels crashed on several calls: services called each other's methods with `.` instead of `:` (the dealer summary, contracts, stats and negotiation lists), `EmployeeService` referenced fields it does not have (hire, rehire, fire and suspend could not run), and the admin vehicle list called a method that does not exist.
- Player sale: the transfer rejected the vehicle with "cannot be transferred right now" because the sale itself had locked it. A locked vehicle is now accepted when the open deal is the one of the contract being signed.
- Signing: the transfer never ran after both parties signed (the completeness check received the signature table instead of the contract), leaving the sale pending forever.
- Accepting, rejecting, cancelling or countering a negotiation always answered "negotiation closed": the status transition bound the id and the status list in the wrong order, so no row ever matched. Same fix for dealership inventory transitions.
- Physical contract: the item is now defined in `ox_inventory/data/items.lua` (documented), the sign panel loads the contract, and issuing no longer depends on resource start order. A reissue voids the previous copy; a startup check and `[contract-item]` log lines explain any failure.
- Garage sync no longer fails on vehicles with engine or body health 1000: the garage 0-1000 value is converted to the 0-100 condition percentage.

## [1.0.0] - 2026-12-22

### Added

- Player to player sales: offers, counter-offers, dual confirmation, digital document, payment, ownership transfer and history.
- Independent dealerships with balance, inventory, showroom slots, employees, permissions, rules and automatic sale and purchase.
- Consignment agreements with split payments and withdrawal.
- Permanent vehicle history with plate aliases and admin corrections.
- In-game dealership creator with drafts, publication and visual showroom placement.
- Global administration with search, audit, corrections and operation recovery.
- Optional integrations with garage, society billing, nb-police-creator and nb-carmanager.
