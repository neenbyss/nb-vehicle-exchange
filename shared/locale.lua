---@diagnostic disable: undefined-global
-- shared/locale.lua — house locale engine. Loaded after config/*.lua and before any module that calls L().
-- ox_lib's locale() is intentionally not used: it formats with positional %s (translators cannot reorder),
-- follows the server-wide ox:locale convar only, and returns the raw key silently when one is missing.

Locale = {
    lang = 'en',
    messages = {},
}

local BASE = 'en'
-- Shared by every nb-* resource. Owners must use `setr`, or clients never see it.
local SERVER_CONVAR = 'nb:locale'
local warnedMissing = {}
local loaded = false

local function flatten(source, target, prefix)
    for key, value in pairs(source) do
        local fullKey = prefix and (prefix .. '.' .. key) or key
        if type(value) == 'table' then
            flatten(value, target, fullKey)
        elseif type(value) == 'string' then
            target[fullKey] = value
        end
    end
    return target
end

local function readLocale(lang)
    local raw = LoadResourceFile(cache.resource, ('locales/%s.json'):format(lang))
    if not raw then return nil end

    local ok, data = pcall(json.decode, raw)
    if not ok or type(data) ~= 'table' then
        lib.print.error(('locales/%s.json is not valid JSON'):format(lang))
        return nil
    end

    return flatten(data, {})
end

local function resolveLanguage()
    local wanted = Config and Config.Locale or BASE
    if wanted ~= 'auto' then return wanted end

    local forced = GetConvar(SERVER_CONVAR, '')
    if forced ~= '' then return forced end

    return lib.getLocaleKey and lib.getLocaleKey() or BASE
end

function Locale.load()
    local base = readLocale(BASE)
    if not base then
        error(('[%s] locales/%s.json is missing or invalid; it is the mandatory baseline'):format(cache.resource, BASE))
    end

    local lang = resolveLanguage()
    local messages = base

    if lang ~= BASE then
        local selected = readLocale(lang)
        if not selected then
            lib.print.warn(('locale "%s" not found, falling back to "%s"'):format(lang, BASE))
            lang = BASE
        else
            local missing = {}
            for key, value in pairs(base) do
                if selected[key] == nil then
                    selected[key] = value
                    missing[#missing + 1] = key
                end
            end
            if #missing > 0 then
                table.sort(missing)
                lib.print.warn(('locales/%s.json is missing %d keys (using "%s"): %s'):format(
                    lang, #missing, BASE, table.concat(missing, ', ', 1, math.min(#missing, 20))))
            end
            messages = selected
        end
    end

    Locale.lang = lang
    Locale.messages = messages
    warnedMissing = {}
    loaded = true
end

---The active language and its whole dictionary, loading them first when no L() call has done it yet.
---Read the dictionary through here: `Locale.messages` is empty until the first load.
---@return { locale: string, messages: table<string, string> }
function Locale.snapshot()
    if not loaded then Locale.load() end
    return { locale = Locale.lang, messages = Locale.messages }
end

local function interpolate(text, params)
    return (text:gsub('{([%w_]+)}', function(name)
        local value = params[name]
        if value == nil then return '{' .. name .. '}' end
        return tostring(value)
    end))
end

---@param key string semantic dot key, e.g. 'shop.cart.checkout'
---@param params? table<string, string|number>
---@return string
function L(key, params)
    if not loaded then Locale.load() end

    local text = Locale.messages[key]
    if not text then
        if not warnedMissing[key] then
            warnedMissing[key] = true
            lib.print.warn(('missing locale key "%s" (%s)'):format(key, Locale.lang))
        end
        return ('[%s]'):format(key)
    end

    if params then
        return interpolate(text, params)
    end
    return text
end

if IsDuplicityVersion() then return end

AddEventHandler('ox_lib:setLocale', function()
    if Config and Config.Locale == 'auto' and GetConvar(SERVER_CONVAR, '') == '' then
        Locale.load()
        TriggerEvent(('%s:client:localeChanged'):format(cache.resource), Locale.lang)
    end
end)
