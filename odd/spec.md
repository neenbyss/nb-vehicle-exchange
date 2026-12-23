# nb-vehicle-exchange — internal build spec

Product: Neenbyss Vehicle Exchange (Kamerr x Neenbyss). FiveM resource, `nb-vehicle-exchange`.
Tables: `nb_vehicle_exchange_*`.

## Routing table (nsf_orchestrator)

| Task | Skills | Placement | Public surface |
|---|---|---|---|
| New resource | nsf_resource_starter (generator 0.5.1) | canonical tree | — |
| Config + text | nsf_config_i18n | `config/*.lua`, `locales/{en,es}.json` | `Config.Commands`, `Config.Permissions`, `Config.Locale = 'auto'` |
| RPC + events | nsf_rpc_events | `server/controllers/*.lua`, `server/services/*.lua` | one `<resource>:request` router, PublicEvent facts |
| Framework/garage/billing/keys | nsf_framework_bridge | `custom/framework`, `custom/garage/server`, `custom/billing/server`, `custom/hooks` | — |
| Persistence | nsf_persistence_db | `server/db/*.lua`, `sql/install.sql` | — |
| NUI | nsf_nui_bridge + impeccable + Neenbyss palette | `ui/src/{app,pages,components,stores,services,hooks,lib,types,styles,dev}` | `OpenPanel`, `ClosePanel`, `IsPanelOpen` |
| World interaction | nsf_interaction_zones | `client/modules/{interaction,exhibition,creator}.lua`, `custom/target/client` | keybinds in `client/commands.lua` |
| Loops | nsf_thread_optimization | event-driven, lib.points only | — |
| Docs | nsf_resource_docs | `docs/*.md` + `*.en.md` | all exports/events/commands |

## Modules

- Vehicles: persistent registry, plate aliases, events history, garage sync, plate change, admin corrections.
- Negotiations: player↔player, dealer purchase, dealer sale, consignment; offers timeline; expiry; single active deal per vehicle.
- Contracts: player_sale, dealer_purchase, dealer_sale, consignment, consignment_cancel; versioned snapshot; dual signature; corrections log.
- Transfers: idempotent operation ledger, locks, compensation, recovery on boot.
- Dealers: drafts/published/disabled, slots, settings, permissions, employees + history, inventory.
- Finance: movements, commissions (none/fixed/sale %/margin %/per employee; auto or pending), consignment split, payouts.
- Stats: summary, per employee, periods, series.
- Valuation: reference + category + engine/body + mileage + capped mods + dealer rules; limitations reported.
- Auto sale / auto buy: schedule, categories, payment methods, limits, valuation factor.
- Admin: global search, audit, operations, contract corrections, imports.
- Integrations: garage (qbx/qb/esx/registry), billing (qb-management/esx_addonaccount/ledger), police (nb-police-creator), catalog photos (nb-carmanager), optional.

## Visual identity

Graphite ink surfaces (#0f1116 / #161922 / #1d2130), electric violet primary (#8b6cff, hover #7a58f0),
lime price/success (#3fe96f), amber warning (#f5c26b), coral danger (#ff7a8a). Barlow + Barlow Condensed.
neenOS shell (device frame, status bar, sidebar). Operate mode: task first, calm hierarchy, real data, no mock buttons.

## Verified vs live

- Verified locally: Lua compile, manifest parity, layout/primitives gates, locale parity, pure domain unit tests, UI type-check/build, browser UI flows against the dev mock, docs lint.
- Needs a live FiveM server: framework money/garage writes, society billing providers, key handover, world exhibition props, placement camera/controls, police resource call.
