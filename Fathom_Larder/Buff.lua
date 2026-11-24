-- Larder buff food: reads the stats a Well Fed buff gives, works out the
-- player's spec, and scores buff food with per-spec stat weights the player
-- can edit. Pure logic plus a few read-only client calls; no macros here.

local _, ns = ...
ns = ns or {}

local Buff = {}
ns.Buff = Buff

-- Stats the player can weight, in display order.
Buff.STATS = { "str", "agi", "sta", "int", "spi", "ap", "sp", "heal", "mp5", "hp5" }
Buff.STAT_LABELS = {
    str = "Strength", agi = "Agility", sta = "Stamina", int = "Intellect", spi = "Spirit",
    ap = "Attack power", sp = "Spell damage", heal = "Healing", mp5 = "Mana per 5 sec", hp5 = "Health per 5 sec",
}

-- Specs per class, in talent-tab order. `key` is stable; `names` are the
-- English tab / specialization names that map to it.
Buff.SPECS = {
    WARRIOR = { { key = "arms", names = { "arms" } }, { key = "fury", names = { "fury" } },
                { key = "protection", names = { "protection" } } },
    PALADIN = { { key = "holy", names = { "holy" } }, { key = "protection", names = { "protection" } },
                { key = "retribution", names = { "retribution" } } },
    HUNTER  = { { key = "beastmastery", names = { "beast mastery" } }, { key = "marksmanship", names = { "marksmanship" } },
                { key = "survival", names = { "survival" } } },
    ROGUE   = { { key = "assassination", names = { "assassination" } }, { key = "combat", names = { "combat", "outlaw" } },
                { key = "subtlety", names = { "subtlety" } } },
    PRIEST  = { { key = "discipline", names = { "discipline" } }, { key = "holy", names = { "holy" } },
                { key = "shadow", names = { "shadow" } } },
    SHAMAN  = { { key = "elemental", names = { "elemental" } }, { key = "enhancement", names = { "enhancement" } },
                { key = "restoration", names = { "restoration" } } },
    MAGE    = { { key = "arcane", names = { "arcane" } }, { key = "fire", names = { "fire" } },
                { key = "frost", names = { "frost" } } },
    WARLOCK = { { key = "affliction", names = { "affliction" } }, { key = "demonology", names = { "demonology" } },
                { key = "destruction", names = { "destruction" } } },
    DRUID   = { { key = "balance", names = { "balance" } }, { key = "feral", names = { "feral", "feral combat" } },
                { key = "guardian", names = { "guardian" } }, { key = "restoration", names = { "restoration" } } },
}

-- Spec used before 5 talent points are spent, or on a tie.
Buff.CLASS_DEFAULT = {
    WARRIOR = "arms", PALADIN = "retribution", HUNTER = "marksmanship", ROGUE = "combat",
    PRIEST = "shadow", SHAMAN = "enhancement", MAGE = "frost", WARLOCK = "affliction", DRUID = "feral",
}

-- Starting weights: value of one point of each stat (mp5/hp5 per point per
-- 5 sec). Starting values, not settled theorycraft; players edit them per spec.
local MELEE_STR = { str = 1.0, agi = 0.6, sta = 0.3, ap = 0.5, hp5 = 0.3 }
local TANK      = { sta = 1.0, agi = 0.5, str = 0.4, ap = 0.2, hp5 = 0.6 }
local AGI       = { agi = 1.0, str = 0.5, sta = 0.3, ap = 0.5, hp5 = 0.3 }
local HUNTER    = { agi = 1.0, int = 0.3, sta = 0.3, ap = 0.5, hp5 = 0.3 }
local HEALER    = { mp5 = 2.0, int = 0.8, spi = 0.8, sta = 0.3, heal = 0.5, sp = 0.5, hp5 = 0.3 }
local CASTER    = { mp5 = 1.2, int = 0.8, sta = 0.5, spi = 0.5, sp = 1.0, hp5 = 0.3 }

Buff.DEFAULT_WEIGHTS = {
    ["WARRIOR:arms"] = MELEE_STR, ["WARRIOR:fury"] = MELEE_STR, ["WARRIOR:protection"] = TANK,
    ["PALADIN:holy"] = { mp5 = 2.0, int = 1.0, spi = 0.3, sta = 0.3, heal = 0.5, sp = 0.5, hp5 = 0.3 },
    ["PALADIN:protection"] = { sta = 1.0, agi = 0.4, str = 0.3, int = 0.2, hp5 = 0.6 },
    ["PALADIN:retribution"] = { str = 1.0, agi = 0.5, int = 0.2, sta = 0.3, ap = 0.5, sp = 0.3, hp5 = 0.3 },
    ["HUNTER:beastmastery"] = HUNTER, ["HUNTER:marksmanship"] = HUNTER, ["HUNTER:survival"] = HUNTER,
    ["ROGUE:assassination"] = AGI, ["ROGUE:combat"] = AGI, ["ROGUE:subtlety"] = AGI,
    ["PRIEST:discipline"] = HEALER, ["PRIEST:holy"] = HEALER,
    ["PRIEST:shadow"] = { mp5 = 1.2, int = 0.6, sta = 0.6, spi = 0.5, sp = 1.0, hp5 = 0.3 },
    ["SHAMAN:elemental"] = { mp5 = 1.5, int = 0.8, sta = 0.4, spi = 0.3, sp = 1.0, hp5 = 0.3 },
    ["SHAMAN:enhancement"] = { str = 1.0, agi = 0.7, sta = 0.3, int = 0.2, ap = 0.5, hp5 = 0.3 },
    ["SHAMAN:restoration"] = { mp5 = 2.0, int = 0.8, sta = 0.3, heal = 0.5, sp = 0.5, hp5 = 0.3 },
    ["MAGE:arcane"] = CASTER, ["MAGE:fire"] = CASTER, ["MAGE:frost"] = CASTER,
    ["WARLOCK:affliction"] = { sta = 0.8, int = 0.6, spi = 0.4, mp5 = 0.8, sp = 1.0, hp5 = 0.3 },
    ["WARLOCK:demonology"] = { sta = 0.8, int = 0.6, spi = 0.4, mp5 = 0.8, sp = 1.0, hp5 = 0.3 },
    ["WARLOCK:destruction"] = { sta = 0.8, int = 0.6, spi = 0.4, mp5 = 0.8, sp = 1.0, hp5 = 0.3 },
    ["DRUID:balance"] = { mp5 = 1.5, int = 0.8, spi = 0.4, sta = 0.4, sp = 1.0, hp5 = 0.3 },
    ["DRUID:feral"] = { agi = 1.0, str = 0.8, sta = 0.4, ap = 0.5, hp5 = 0.3 },
    ["DRUID:guardian"] = { sta = 1.0, agi = 0.7, str = 0.3, ap = 0.2, hp5 = 0.6 },
    ["DRUID:restoration"] = { mp5 = 2.0, int = 0.8, spi = 0.6, sta = 0.3, heal = 0.5, sp = 0.5, hp5 = 0.3 },
}

-- While levelling, Stamina and Spirit mean less downtime between pulls.
Buff.LEVELING_BONUS = { sta = 0.2, spi = 0.2 }

---------------------------------------------------------------------------
-- Parsing a Well Fed tooltip into stats (English clients)
---------------------------------------------------------------------------

local ATTRIBUTES = { stamina = "sta", spirit = "spi", strength = "str", agility = "agi", intellect = "int" }

-- Returns { stat = amount, ... } (possibly empty) and a list of unknown
-- effect words for /larder status. `text` is the lower-cased description.
function Buff.Parse(text)
    local stats = {}
    local fed = text:find("well fed", 1, true)
    if not fed then return stats end
    local buff = text:sub(fed):gsub("(%d),(%d)", "%1%2")

    -- "12 stamina and 12 spirit", "12 stamina and spirit", "increases strength by 20"
    -- Number first: the words right after it must start with an attribute
    -- and may only continue with attributes and "and".
    for amount, words in buff:gmatch("(%d+)%s+([%a%s]-)%f[^%a%s]") do
        local n = tonumber(amount)
        local first = true
        for word in words:gmatch("%a+") do
            local stat = ATTRIBUTES[word]
            if stat then
                stats[stat] = math.max(stats[stat] or 0, n)
            elseif first or word ~= "and" then
                break
            end
            first = false
        end
    end
    -- Number last: "stamina and spirit by 12", "stamina by 10 and spirit by 6".
    for words, amount in buff:gmatch("([%a%s]-) by (%d+)") do
        local list = {}
        for word in words:gmatch("%a+") do table.insert(list, word) end
        for i = #list, 1, -1 do
            local stat = ATTRIBUTES[list[i]]
            if stat then
                stats[stat] = math.max(stats[stat] or 0, tonumber(amount))
            elseif list[i] ~= "and" or i == #list then
                break
            end
        end
    end

    local mp5 = buff:match("(%d+) mana every 5 sec") or buff:match("(%d+) mana per 5 sec")
    if mp5 then stats.mp5 = tonumber(mp5) end
    local hp5 = buff:match("(%d+) health every 5 sec") or buff:match("(%d+) health per 5 sec")
    if hp5 then stats.hp5 = tonumber(hp5) end

    -- "gain 4 spell damage" (Forever), "spell damage ... by up to 22",
    -- "damage and healing ... by up to 12", "gain 20 healing"
    local both = buff:match("(%d+) spell damage and healing") or buff:match("damage and healing[%a%s]-by up to (%d+)")
    local sp = both or buff:match("(%d+) spell damage") or buff:match("(%d+) spell power")
        or buff:match("spell damage[%a%s]-by up to (%d+)")
    if sp then stats.sp = tonumber(sp) end
    local ap = buff:match("(%d+) attack power")
    if ap then stats.ap = tonumber(ap) end
    local heal = both or buff:match("(%d+) healing") or buff:match("healing[%a%s]-by up to (%d+)")
    if heal then stats.heal = tonumber(heal) end

    local xp = buff:match("experience[%a%s]-by (%d+)%%")
    if xp then stats.xp = tonumber(xp) end
    return stats
end

---------------------------------------------------------------------------
-- Spec detection
---------------------------------------------------------------------------

local function specByName(class, name)
    if not name then return nil end
    name = name:lower()
    for _, spec in ipairs(Buff.SPECS[class] or {}) do
        for _, n in ipairs(spec.names) do
            if n == name then return spec.key end
        end
    end
    return nil
end

-- Talent points in a classic talent tab. GetTalentTabInfo returns
-- (name, icon, points, ...) on classic clients and (id, name, desc, icon,
-- points, ...) on some others, so read whichever shape we get.
local function tabInfo(i)
    local a, b, c, _, e = GetTalentTabInfo(i)
    if type(a) == "string" then return a, tonumber(c) or 0 end
    return b, tonumber(e) or 0
end

-- Returns the spec key detected from the client, e.g. "shadow".
function Buff.DetectSpec(class)
    local level = UnitLevel and UnitLevel("player") or 60
    if GetSpecialization and GetSpecializationInfo then
        local index = GetSpecialization()
        if index and index > 0 then
            local _, name = GetSpecializationInfo(index)
            local key = specByName(class, name)
            if key then return key end
        end
    end
    if GetTalentTabInfo and GetNumTalentTabs then
        local best, bestPoints, tie, total = nil, 0, false, 0
        for i = 1, GetNumTalentTabs() or 0 do
            local name, points = tabInfo(i)
            total = total + points
            local key = specByName(class, name) or (Buff.SPECS[class] and Buff.SPECS[class][i] and Buff.SPECS[class][i].key)
            if points > bestPoints then
                best, bestPoints, tie = key, points, false
            elseif points == bestPoints and points > 0 then
                tie = true
            end
        end
        if best and total >= 5 and not tie then return best end
    end
    if class == "PRIEST" and level >= 60 then return "holy" end
    return Buff.CLASS_DEFAULT[class]
end

function Buff.SpecLabel(key)
    if not key then return "?" end
    local text = key:gsub("^%l", string.upper)
    if key == "beastmastery" then text = "Beast Mastery" end
    return text
end

---------------------------------------------------------------------------
-- Weights and scoring
---------------------------------------------------------------------------

-- Effective weights for "CLASS:spec": the player's edits over the defaults.
function Buff.Weights(specKey, overrides)
    local out = {}
    local defaults = Buff.DEFAULT_WEIGHTS[specKey] or {}
    local mine = overrides and overrides[specKey] or {}
    for _, stat in ipairs(Buff.STATS) do
        local v = mine[stat]
        if v == nil then v = defaults[stat] end
        out[stat] = v or 0
    end
    return out
end

function Buff.Score(stats, weights, leveling)
    local score = 0
    for stat, amount in pairs(stats) do
        local w = weights[stat] or 0
        if leveling and Buff.LEVELING_BONUS[stat] then
            w = w + Buff.LEVELING_BONUS[stat]
        end
        score = score + w * amount
    end
    return score
end

-- Short "+12 Sta, +12 Spi" text for the status line and config window.
local SHORT = { str = "Str", agi = "Agi", sta = "Sta", int = "Int", spi = "Spi", ap = "AP", sp = "Spell",
    heal = "Heal", mp5 = "mp5", hp5 = "hp5", xp = "% XP" }
function Buff.Describe(stats)
    local parts = {}
    for _, stat in ipairs(Buff.STATS) do
        if stats[stat] then table.insert(parts, ("+%d %s"):format(stats[stat], SHORT[stat])) end
    end
    if stats.xp then table.insert(parts, ("+%d%% XP"):format(stats.xp)) end
    return table.concat(parts, ", ")
end

return Buff
