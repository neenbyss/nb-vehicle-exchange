-- config/server.lua - server_scripts only. Never list this file in shared_scripts or files {}.
-- Tags: [EDIT] safe to change
ServerConfig = {}

-- [EDIT] Prefer a convar so the URL never lives in a file: set nb_vehicle_exchange_webhook "https://..."
ServerConfig.Webhook = GetConvar('nb_vehicle_exchange_webhook', '')

-- [EDIT] Optional key for an external audit endpoint; leave empty to disable.
ServerConfig.AuditKey = GetConvar('nb_vehicle_exchange_audit_key', '')
