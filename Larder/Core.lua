-- Larder core: bag scanning, item ranking and macro body generation.
-- Nothing in this file touches macros or registers events, so it can be
-- unit tested against a mocked API (see tests/).

local _, ns = ...
ns = ns or {}

local Core = {}
ns.Core = Core

local Data = ns.Data

-- Cooldowns at or below this are the global cooldown, not a real item cooldown.
local GCD_THRESHOLD = 1.5

-- Which categories feed which macro, and in what role.
-- "rest" items are used out of combat, "combat" items in combat.
Core.MACROS = {
    {
        key = "hp",
        rest = "food",
        combat = { "healthstone", "healthPotion" }, -- order when "stone first"
        emptyHint = "no food, healthstones or healing potions in your bags",
    },
    {
        key = "mp",
        rest = "drink",
        combat = { "manaGem", "manaPotion" },
        emptyHint = "no water, mana gems or mana potions in your bags",
    },
}

-- itemID -> { [category] = amount }
local index = {}
Core.index = index

local function addToIndex(category, list)
    for _, entry in ipairs(list) do
        local id, amount = entry[1], entry[2]
        index[id] = index[id] or {}
        index[id][category] = amount
    end
end

for _, category in ipairs({ "food", "drink", "healthstone", "healthPotion", "manaGem", "manaPotion" }) do
    addToIndex(category, Data[category])
end

---------------------------------------------------------------------------
-- Tooltip fallback for items not in Data.lua (English clients only).
---------------------------------------------------------------------------

-- itemID -> categories table (possibly empty). Only definitive answers are
-- cached; items whose data has not loaded yet are retried on the next scan.
local fallbackCache = {}
Core.fallbackCache = fallbackCache

local CONSUMABLE = 0
local SUB_POTION = 1
local SUB_FOOD_DRINK = 5

-- Parses "Restores 1,050 to 1,750 health" / "Restores 2148 health" style text.
-- Percent-based effects ("4% of your health") are ignored on purpose.
function Core.ParseAmount(text, resource)
    text = text:gsub("(%d),(%d)", "%1%2")
    local lo, hi = text:match("(%d+) to (%d+) " .. resource)
    if lo then
        return math.floor((tonumber(lo) + tonumber(hi)) / 2)
    end
    local n = text:match("(%d+) " .. resource)
    return n and tonumber(n) or nil
end

-- Returns a categories table, or nil when the client has not loaded the data yet.
function Core.Classify(itemID, opts)
    opts = opts or {}
    local cached = fallbackCache[itemID]
    if cached and not opts.noCache then
        return cached
    end

    local _, _, _, _, _, classID, subclassID = C_Item.GetItemInfoInstant(itemID)
    if classID == nil then
        return nil
    end
    if classID ~= CONSUMABLE then
        fallbackCache[itemID] = {}
        return fallbackCache[itemID]
    end

    local name = C_Item.GetItemNameByID and C_Item.GetItemNameByID(itemID)
    local _, spellID = C_Item.GetItemSpell(itemID)
    if not spellID then
        -- Either no use effect or not cached yet; ask for it and retry later.
        if C_Item.RequestLoadItemDataByID then
            C_Item.RequestLoadItemDataByID(itemID)
        end
        if name then
            -- Item data is loaded and still no spell: it has no use effect.
            fallbackCache[itemID] = {}
            return fallbackCache[itemID]
        end
        return nil
    end

    local desc = C_Spell.GetSpellDescription(spellID)
    if not desc or desc == "" then
        if C_Spell.RequestLoadSpellData then
            C_Spell.RequestLoadSpellData(spellID)
        end
        return nil
    end

    local lower = desc:lower()
    local health = Core.ParseAmount(lower, "health")
    local mana = Core.ParseAmount(lower, "mana")
    local result = {}

    if subclassID == SUB_FOOD_DRINK then
        local seated = lower:find("eat") or lower:find("drink") or lower:find("seated")
        local wellFed = lower:find("well fed")
        if seated then
            if health then result.food = health; result.buffFood = wellFed and true or nil end
            if mana then result.drink = mana; result.buffFood = wellFed and true or nil end
        end
    elseif subclassID == SUB_POTION then
        if not lower:find("seated") then
            if health then result.healthPotion = health end
            if mana then result.manaPotion = mana end
        end
    elseif name and name:lower():find("healthstone") and health then
        result.healthstone = health
    end

    fallbackCache[itemID] = result
    return result
end

---------------------------------------------------------------------------
-- Bag scan
---------------------------------------------------------------------------

local function lastBagIndex()
    return NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4
end

-- Returns { [itemID] = count }.
function Core.ScanBags()
    local counts = {}
    for bag = 0, lastBagIndex() do
        local slots = C_Container.GetContainerNumSlots(bag) or 0
        for slot = 1, slots do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            if info and info.itemID then
                counts[info.itemID] = (counts[info.itemID] or 0) + (info.stackCount or 1)
            end
        end
    end
    return counts
end

---------------------------------------------------------------------------
-- Ranking
---------------------------------------------------------------------------

-- Seconds of real (non-GCD) cooldown left on an item, or 0.
function Core.CooldownRemaining(itemID, now)
    local getCooldown = (C_Container and C_Container.GetItemCooldown) or (C_Item and C_Item.GetItemCooldown)
    if not getCooldown then
        return 0
    end
    local start, duration, enable = getCooldown(itemID)
    if enable == false then enable = 0 end
    if not start or enable == 0 or not duration or duration <= GCD_THRESHOLD or start <= 0 then
        return 0
    end
    local remaining = start + duration - now
    return remaining > 0 and remaining or 0
end

local function isUsable(itemID, playerLevel)
    local minLevel = select(5, C_Item.GetItemInfo(itemID))
    if minLevel and minLevel > playerLevel then
        return false
    end
    if C_Item.IsUsableItem then
        local usable = C_Item.IsUsableItem(itemID)
        if usable == false then
            return false
        end
    end
    return true
end

-- Builds { [category] = { {id=, amount=, count=}, ... } } sorted best first.
-- Returns candidates, needsRetry (true if some item data was not loaded yet).
function Core.Rank(counts, settings)
    settings = settings or {}
    local ignored = settings.ignore or {}
    local playerLevel = UnitLevel("player") or 1
    local byCategory = {}
    local needsRetry = false

    for itemID, count in pairs(counts) do
        if not ignored[itemID] then
            local cats = index[itemID]
            if not cats then
                cats = Core.Classify(itemID)
                if cats == nil then
                    needsRetry = true
                elseif cats.buffFood and not settings.buffFood then
                    cats = nil
                end
            end
            if cats and isUsable(itemID, playerLevel) then
                for category, amount in pairs(cats) do
                    if category ~= "buffFood" then
                        byCategory[category] = byCategory[category] or {}
                        table.insert(byCategory[category], { id = itemID, amount = amount, count = count })
                    end
                end
            end
        end
    end

    for _, list in pairs(byCategory) do
        table.sort(list, function(a, b)
            if a.amount ~= b.amount then return a.amount > b.amount end
            local ca, cb = Data.conjured[a.id] or false, Data.conjured[b.id] or false
            if ca ~= cb then return ca end
            -- Finish smaller stacks first to free bag space.
            if a.count ~= b.count then return a.count < b.count end
            return a.id < b.id
        end)
    end

    return byCategory, needsRetry
end

---------------------------------------------------------------------------
-- Macro bodies
---------------------------------------------------------------------------

-- Returns body, chosen, nextRetry where chosen = { rest = id?, combat = {ids} }
-- and nextRetry is seconds until a skipped (cooling down) item is ready, or nil.
function Core.BuildBody(spec, ranked, settings, now)
    settings = settings or {}
    local chosen = { combat = {} }
    local nextRetry

    local order = { spec.combat[1], spec.combat[2] }
    if settings.order == "potion" then
        order = { spec.combat[2], spec.combat[1] }
    end

    for position, category in ipairs(order) do
        local best = ranked[category] and ranked[category][1]
        if best then
            -- A cooling-down item at the head of a /castsequence would block
            -- the whole sequence, so leave it out and rebuild once it is ready.
            -- The last item can stay: nothing comes after it to block.
            local remaining = Core.CooldownRemaining(best.id, now)
            if remaining > 0 and position < #order then
                nextRetry = math.min(nextRetry or remaining, remaining)
            else
                table.insert(chosen.combat, best.id)
            end
        end
    end

    local rest = ranked[spec.rest] and ranked[spec.rest][1]
    if rest then
        chosen.rest = rest.id
    end

    local lines = { "#showtooltip" }
    if #chosen.combat == 1 then
        table.insert(lines, ("/use [combat] item:%d"):format(chosen.combat[1]))
    elseif #chosen.combat > 1 then
        local items = {}
        for i, id in ipairs(chosen.combat) do
            items[i] = ("item:%d"):format(id)
        end
        table.insert(lines, "/castsequence [combat] reset=combat " .. table.concat(items, ", "))
    end
    if chosen.rest then
        table.insert(lines, ("/use [nocombat] item:%d"):format(chosen.rest))
    end
    if #lines == 1 then
        table.insert(lines, ("/run print(\"Larder: %s.\")"):format(spec.emptyHint))
    end

    return table.concat(lines, "\n"), chosen, nextRetry
end

-- Full pipeline: returns { [key] = { body=, chosen= } }, nextRetry, needsRetry.
function Core.Compute(settings, now)
    local ranked, needsRetry = Core.Rank(Core.ScanBags(), settings)
    local out, nextRetry = {}, nil
    for _, spec in ipairs(Core.MACROS) do
        local body, chosen, retry = Core.BuildBody(spec, ranked, settings, now)
        out[spec.key] = { body = body, chosen = chosen }
        if retry then
            nextRetry = math.min(nextRetry or retry, retry)
        end
    end
    return out, nextRetry, needsRetry
end

return Core
