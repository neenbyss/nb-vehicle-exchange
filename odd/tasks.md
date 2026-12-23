# nb-vehicle-exchange — task list

## Phase 1 — Player to player
- [x] Config, shared rules, schema, migrations
- [x] Vehicle registry + garage sync + history
- [x] Negotiation service (offer/counter/accept/reject/cancel/expire)
- [x] Contract snapshot + dual signature
- [x] Transfer service (idempotent, compensated)
- [x] Player tablet (home, vehicles, detail, negotiations, contracts, history)

## Phase 2 — Dealerships
- [x] Dealer CRUD + drafts/publish/disable/duplicate
- [x] Slots + exhibition
- [x] Inventory + statuses + filters
- [x] Dealer purchase and sale negotiations
- [x] Employees, roles, permissions, suspend/fire/rehire

## Phase 3 — Business management
- [x] Finance movements + commissions (all modes) + payouts
- [x] Statistics (summary, per employee, periods, series)
- [x] Approvals, limits, employee history, audit
- [x] Manager approval kept when the buyer accepts the approved price; approving manager does not take the sale's employee
- [x] Administrators cannot negotiate or sign on behalf of players or staff

## Phase 4 — Creator
- [x] In-game dealer creator + draft/publish
- [x] Visual slot placement editor
- [x] Preview/test before publish

## Phase 5 — Consignment + integrations
- [x] Consignment agreement, sale split, cancellation
- [x] Garage adapters (qbx/qb/esx/registry), billing adapters, keys hook
- [ ] Police Creator integration: served through server exports (`GetVehicleRecord`, `GetVehicleHistory`); live call from `nb-police-creator` pending
- [ ] Admin Car photo lookup (`nb-carmanager`): reader implemented; live read pending

## Phase 6 — Automation, admin, product
- [x] Auto sale + auto buy + valuation
- [x] Global admin panel + audit + global search + operations recovery
- [x] Operation retry resumes from the last completed step; ownership interruption detected and money reversed once
- [x] Automatic sale failure releases the negotiation and keeps the operation for review
- [x] Locales en/es, docs es/en, install sql, tests, visual review

## Acceptance scenarios (§28)
- [x] Locally testable logic: negotiation rules, contracts, valuation, commission, consignment split (domain tests)
- [x] Locally testable logic: manager approval, admin impersonation, document signing (service tests)
- [x] Locally testable logic: UI flows in a browser with fake data (27 browser tests at 3 sizes)
- [ ] Scenario 1 — player deal: live money and garage transfer
- [ ] Scenario 2 — dealer buy: live society balance and garage ownership
- [ ] Scenario 3 — dealer sale + commission: live payment, commission debit and employee credit
- [ ] Scenario 4 — dismissal: live panel access revocation
- [ ] Scenario 5 — consignment split: live split payment and withdrawal
- [ ] Scenario 6 — creator publish: live showroom props, placement and publish
- [ ] Scenario 7 — plate change history: live plate change through the garage
- [ ] Scenario 8 — concurrent buyers: live double purchase over the network
- [ ] Scenario 9 — failed transfer consistency + admin review: live garage outage and retry
- [ ] Scenario 10 — police query tolerant: live call with and without `nb-police-creator`

## Pending live FiveM validation
- [ ] Framework money writes and reads (ESX, QBCore, Qbox) and standalone mode
- [ ] Garage tables (Qbox/QBCore `player_vehicles`, ESX `owned_vehicles`) and custom adapter path
- [ ] Society billing (`qb-management`, `esx_addonaccount`) and internal ledger
- [ ] Keys hook with the chosen keys resource
- [ ] World showroom props, attention points, target interaction and placement controls
- [ ] Panel inside CEF (fonts, focus, keybinds)
- [ ] `nb-police-creator` and `nb-carmanager` runtime queries
