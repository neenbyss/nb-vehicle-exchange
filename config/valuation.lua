-- config/valuation.lua - commercial reference used by the estimate, automatic purchase and employee guidance.
Config.Valuation = {
    basePrice = 25000,                    -- [EDIT] value of a standard vehicle in regular condition with no mileage data
    categoryMultipliers = {               -- [EDIT] GTA vehicle class (0-21); missing classes use other
        [0] = 1.0, [1] = 1.0, [2] = 1.05, [3] = 0.95, [4] = 1.1, [5] = 1.0, [6] = 1.15, [7] = 1.25,
        [8] = 0.85, [9] = 1.0, [10] = 1.3, [11] = 1.0, [12] = 1.05, [13] = 0.9, [14] = 1.1, [15] = 1.05,
        [16] = 0.9, [17] = 0.9, [18] = 0.9, [19] = 0.9, [20] = 0.95, [21] = 0.85,
        other = 1.0,
    },
    condition = {
        engineWeight = 0.3,               -- share of the value that depends on engine health
        bodyWeight = 0.2,                 -- share of the value that depends on body health
    },
    mileage = {
        freeKm = 50000,                   -- [EDIT] kilometres with no penalty
        penaltyPerKm = 0.0000015,         -- value fraction lost per kilometre above freeKm
        maxPenalty = 0.35,                -- cap
    },
    mods = {
        perMod = 0.015,                   -- value bonus per installed modification
        maxBonus = 0.25,                  -- [EDIT] cap: modifications can never add more than 25 %
        counted = { 'engine', 'transmission', 'brakes', 'suspension', 'turbo', 'armor', 'wheels', 'body' },
    },
    dealer = {
        buyFactor = 0.85,                 -- [ADV] share of the estimate a dealership pays by default
        sellMargin = 0.15,                -- [ADV] suggested markup over acquisition cost
    },
    referencePrices = {                   -- [EDIT] model = price; overrides basePrice for that model
        -- ['adder'] = 1200000,
        -- ['zentorno'] = 950000,
    },
    models = {                            -- [EDIT] optional display labels and categories: model = { label = '...', category = 'sport' }
        -- ['adder'] = { label = 'Truffade Adder', category = 'super' },
    },
}
