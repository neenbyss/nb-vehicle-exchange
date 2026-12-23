# nb-vehicle-exchange

Neenbyss FiveM resource. Before ANY change in this folder (feature, fix, refactor, review, text, config, events, commands, exports, items, SQL, NUI, docs):

1. Load the `nsf_orchestrator` and `nsf_house_standard` skills.
2. Fill the orchestrator routing table: owning skills, where each new file goes (canonical layout) and any public-surface change (command, export, event, permission, item). Text or config → `nsf_config_i18n`; observable change → `nsf_resource_docs`.
3. Finish with the Definition of Done from `nsf_house_standard` (G1–G15) and report each gate, including:

```sh
node <nb-skills>/skills/nsf_house_standard/assets/check_layout.mjs .
node <nb-skills>/skills/nsf_house_standard/assets/check_primitives.mjs .
node <nb-skills>/skills/nsf_resource_docs/assets/check_docs.mjs .
```

Non-negotiable here: ox_lib + oxmysql only (no bridge resource), vendor calls only in `custom/`, each concern in its canonical file (`controllers/`, `services/`, `domain/`, `commands.lua`, `exports.lua`), primitives copied verbatim from the skills, zero hardcoded user-facing text (`L()` / `t()` with semantic keys), lowercase error codes, secrets only in convars or `config/server.lua`, server decides every value, owner docs without internals.
