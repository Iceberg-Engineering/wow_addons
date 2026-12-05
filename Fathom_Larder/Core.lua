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
-- How many extra potion steps follow the first two in a /castsequence.
local SEQUENCE_REPEATS = 3

-- Which categories feed which macro, and in what role.
-- "rest" items are used out of combat, "combat" items in combat.
Core.MACROS = {
    {
        key = "hp",
        rest = "food",
        combat = { "healthstone", "healthPotion" }, -- order when "stone first"
        fallback = "bandage", -- when nothing else is left, and on shift-click in combat
        emptyHint = "no food, healthstones, healing potions or bandages in your bags",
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

for _, category in ipairs({ "food", "drink", "healthstone", "healthPotion", "manaGem", "manaPotion", "bandage" }) do
    addToIndex(category, Data[category])
end

-- itemID -> First Aid skill a bandage needs.
local bandageSkill = {}
for _, entry in ipairs(Data.bandage) do bandageSkill[entry[1]] = entry[3] end
Core.bandageSkill = bandageSkill

local FIRST_AID_LINE = 129

-- First Aid's rank at one profession index, or nil.
local function firstAidRank(profIndex)
    if profIndex == nil then return nil end
    local okInfo, name, _, rank, _, _, _, line = pcall(GetProfessionInfo, profIndex)
    if okInfo and (line == FIRST_AID_LINE or name == "First Aid") and rank then return rank end
    return nil
end

-- The player's First Aid skill, or nil when the client doesn't say (not
-- listed, another language, a collapsed skill header): then bandages are
-- left to IsUsableItem rather than switched off.
function Core.FirstAidSkill()
    if GetProfessions and GetProfessionInfo then
        local ok, a, b, c, d, e, f = pcall(GetProfessions)
        if ok then
            -- Each of the (up to six, some nil) indexes, without a table.
            local rank = firstAidRank(a) or firstAidRank(b) or firstAidRank(c) or firstAidRank(d)
                or firstAidRank(e) or firstAidRank(f)
            if rank then return rank end
        end
    end
    if GetNumSkillLines and GetSkillLineInfo then
        local ok, count = pcall(GetNumSkillLines)
        for i = 1, ok and tonumber(count) or 0 do
            local okLine, name, isHeader, _, rank = pcall(GetSkillLineInfo, i)
            if okLine and not isHeader and name == "First Aid" and rank then return rank end
        end
    end
    return nil
end

---------------------------------------------------------------------------
-- Tooltip fallback for items not in Data.lua (English clients only).
---------------------------------------------------------------------------

-- itemID -> categories table, for consumables (and EMPTY for items given
-- up on, which Core.RetryGivenUpItem / Core.RetryGivenUpSpell drop if
-- their data arrives later). Only definitive answers are cached; items whose data has not
-- loaded yet are retried on the next scan. Gear and other non-consumables
-- are never cached: GetItemInfoInstant answers them at once, so the cache
-- can't grow with everything that passes through the bags.
local fallbackCache = {}
Core.fallbackCache = fallbackCache

-- The shared "nothing usable here" answer. Read-only: never write to a
-- table Classify returns.
local EMPTY = setmetatable({}, { __newindex = function() error("Larder: EMPTY is read-only", 2) end })
Core.EMPTY = EMPTY

-- itemID -> GetTime() when its data was first found missing. Login fires
-- hundreds of data-load events, so the give-up rule is time based, not a scan count.
-- firstMissing is Classify's clock (use spell and its text); infoMissing is
-- isUsable's (name and level requirement). They are kept apart so that one
-- finding its data can't restart the other's clock while that is unresolved.
local firstMissing = {}
local infoMissing = {}
local GIVE_UP_AFTER = 30

-- Tooltip text that marks an item as unsafe to fire from a panic button even
-- though it also restores health or mana (Dreamless Sleep puts you to sleep).
local UNSAFE_WORDS = { "sleep", "stun", "asleep", "while you", "unable to" }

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

local function hasWord(text, word)
    return text:find("%f[%a]" .. word .. "%f[%A]") ~= nil
end

-- Data for some items never loads (removed items, broken spells). Give up
-- 30 seconds after first finding it missing instead of rescanning forever.
local function givenUp(itemID, clock)
    clock = clock or firstMissing
    local now = GetTime()
    clock[itemID] = clock[itemID] or now
    return now - clock[itemID] >= GIVE_UP_AFTER
end

-- Items given up on, so a late data-load event can still bring them back.
-- itemID -> true: item data or use spell still missing when given up.
-- spellID -> { [itemID] = true }: the spell's description had not loaded
-- when given up (several items can share one use spell).
local givenUpItems = {}
local givenUpSpells = {}

local function notLoaded(itemID, spellID)
    if givenUp(itemID) then
        fallbackCache[itemID] = EMPTY
        firstMissing[itemID] = nil
        if spellID then
            givenUpSpells[spellID] = givenUpSpells[spellID] or {}
            givenUpSpells[spellID][itemID] = true
        else
            givenUpItems[itemID] = true
        end
        return EMPTY
    end
    return nil
end

-- Drops a given-up answer so the next scan classifies the item again. The
-- clock is not restarted: if the data is still missing, it gives up at once.
local function forgive(itemID)
    fallbackCache[itemID] = nil
    givenUpItems[itemID] = nil
    firstMissing[itemID] = GetTime() - GIVE_UP_AFTER
end

-- GET_ITEM_INFO_RECEIVED: if a given-up item now has its use spell, forget
-- the give-up so it is classified again; returns true when it did. The
-- client may fire this again for data it already has, so an item with no
-- use spell never comes back.
function Core.RetryGivenUpItem(itemID)
    if not givenUpItems[itemID] then return false end
    local _, spellID = C_Item.GetItemSpell(itemID)
    if not spellID then return false end
    forgive(itemID)
    return true
end

-- SPELL_DATA_LOAD_RESULT: the same, for every item given up while this
-- spell's description had not loaded; returns true when it revived any.
function Core.RetryGivenUpSpell(spellID)
    local items = givenUpSpells[spellID]
    if not items then return false end
    local desc = C_Spell.GetSpellDescription(spellID)
    if not desc or desc == "" then return false end
    givenUpSpells[spellID] = nil
    for itemID in pairs(items) do forgive(itemID) end
    return true
end

-- A definitive answer for a consumable: cache it, stop the give-up clock.
local function answer(itemID, result)
    fallbackCache[itemID] = result
    firstMissing[itemID] = nil
    return result
end

-- Returns a categories table, or nil when the client has not loaded the data yet.
function Core.Classify(itemID)
    local cached = fallbackCache[itemID]
    if cached then
        return cached
    end
    if Data.exclude[itemID] then
        return EMPTY
    end

    local _, _, _, _, _, classID, subclassID = C_Item.GetItemInfoInstant(itemID)
    if classID == nil then
        return notLoaded(itemID)
    end
    if classID ~= CONSUMABLE then
        firstMissing[itemID] = nil
        return EMPTY
    end

    local name = C_Item.GetItemNameByID and C_Item.GetItemNameByID(itemID)
    local _, spellID = C_Item.GetItemSpell(itemID)
    if not spellID then
        -- Either no use effect or not cached yet, even when the name is: on
        -- WoW Forever some use spells load well after the item. Ask for it
        -- and retry; with no spell after 30 s, it has no use effect.
        if C_Item.RequestLoadItemDataByID then
            C_Item.RequestLoadItemDataByID(itemID)
        end
        return notLoaded(itemID)
    end

    local desc = C_Spell.GetSpellDescription(spellID)
    if not desc or desc == "" then
        if C_Spell.RequestLoadSpellData then
            C_Spell.RequestLoadSpellData(spellID)
        end
        return notLoaded(itemID, spellID)
    end

    local lower = desc:lower()
    local health = Core.ParseAmount(lower, "health")
    local mana = Core.ParseAmount(lower, "mana")
    local result = {}

    if subclassID ~= SUB_FOOD_DRINK then
        for _, word in ipairs(UNSAFE_WORDS) do
            if lower:find(word, 1, true) then
                return answer(itemID, result)
            end
        end
    end

    if subclassID == SUB_FOOD_DRINK then
        local seated = hasWord(lower, "eating") or hasWord(lower, "drinking") or hasWord(lower, "seated")
        local wellFed = lower:find("well fed") ~= nil
        if seated then
            if health then result.food = health end
            if mana then result.drink = mana end
            if wellFed and (health or mana) then
                result.buffFood = true
                -- WoW Forever buff food can also boost kill XP.
                result.xpFood = hasWord(lower, "experience") or nil
                -- What the buff gives, for the Larder Buff macro.
                result.buffStats = ns.Buff and ns.Buff.Parse(lower) or nil
            end
        end
    elseif subclassID == SUB_POTION then
        if not hasWord(lower, "seated") then
            if health then result.healthPotion = health end
            if mana then result.manaPotion = mana end
        end
    elseif name and name:lower():find("healthstone") and health then
        result.healthstone = health
    end

    return answer(itemID, result)
end

---------------------------------------------------------------------------
-- Bag scan
---------------------------------------------------------------------------

local function lastBagIndex()
    return NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4
end

-- Returns { [itemID] = count }: one table, filled again only after the
-- bags changed (Core.BagsChanged, on BAG_UPDATE_DELAYED and loading
-- screens). Read-only for callers. Before, every update scanned (and made a
-- table per occupied slot): item and spell uses fire BAG_UPDATE_COOLDOWN
-- all the time, and a cooldown changes no bag.
-- Empty slots are skipped with GetContainerItemID, which makes no table.
local bagCounts = {}
local bagsDirty = true
Core.scans = 0 -- bag scans made (tests)

function Core.BagsChanged()
    bagsDirty = true
end

function Core.ScanBags()
    if not bagsDirty then return bagCounts end
    Core.scans = Core.scans + 1
    wipe(bagCounts)
    local C = C_Container
    for bag = 0, lastBagIndex() do
        local slots = C.GetContainerNumSlots(bag) or 0
        for slot = 1, slots do
            if not C.GetContainerItemID or C.GetContainerItemID(bag, slot) then
                local info = C.GetContainerItemInfo(bag, slot)
                if info and info.itemID then
                    bagCounts[info.itemID] = (bagCounts[info.itemID] or 0) + (info.stackCount or 1)
                end
            end
        end
    end
    bagsDirty = false -- only once the whole scan worked
    return bagCounts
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

-- Returns usable, notLoaded.
local function isUsable(itemID, playerLevel)
    local name, _, _, _, minLevel = C_Item.GetItemInfo(itemID)
    if name then infoMissing[itemID] = nil end
    if not name then
        -- Level requirement unknown yet: skip for now and retry when data
        -- arrives. If it never does, stop waiting and fall back to IsUsableItem.
        if not givenUp(itemID, infoMissing) then
            if C_Item.RequestLoadItemDataByID then
                C_Item.RequestLoadItemDataByID(itemID)
            end
            return false, true
        end
    end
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

-- Reading auras. On the modern client (WoW Forever runs on it), auras are
-- "secret" in combat and in some restricted content: reading them from an
-- addon then raises "Auras cannot be accessed when secret while tainted",
-- and the values that do come back can't be compared. So Larder never reads
-- auras in combat, checks the client's own secrecy test when it has one,
-- and wraps every read in pcall. Callers get nil when the buffs are unknown
-- and keep whatever they believed before.

local isSecret = ns.host:Secret().IsSecret

-- True when Larder may try to read the player's auras right now.
function Core.AurasReadable()
    if InCombatLockdown and InCombatLockdown() then return false end
    local S = C_Secrets
    if S and S.ShouldAurasBeSecret then
        local ok, secret = pcall(S.ShouldAurasBeSecret)
        if not ok or secret then return false end
    end
    return true
end

-- The one aura walk (roadmap R2.16): every buff Larder reads, the player's
-- for Larder and its reminders and a group member's for the group buff
-- reminder, comes through walkBuffs. It calls fn(name, spellId) for each
-- helpful aura of the unit, up to 40, and stops early when fn returns
-- true. A secret name or spell ID raises, and
-- so does the game refusing the read: both are left to the caller's pcall.
local function walkBuffs(unit, fn)
    local A = C_UnitAuras
    for i = 1, 40 do
        local name, id
        if A and A.GetAuraDataByIndex then
            local aura = A.GetAuraDataByIndex(unit, i, "HELPFUL")
            if not aura then return end
            name, id = aura.name, aura.spellId
        elseif UnitBuff then
            local n, _, _, _, _, _, _, _, _, sid = UnitBuff(unit, i)
            if not n then return end
            name, id = n, sid
        else
            return
        end
        if isSecret(name) or isSecret(id) then error("secret aura") end
        if fn(name, id) then return end -- the caller has what it needs
    end
end

-- Does a UNIT_AURA change the set of buffs (not just a duration or stack
-- refresh)? Anything unreadable counts as a change.
function Core.AurasChanged(info)
    if isSecret(info) then return true end
    if type(info) ~= "table" then return true end
    local full = info.isFullUpdate
    if isSecret(full) then return true end
    if full then return true end -- secret-ok
    local added, removed = info.addedAuras, info.removedAuraInstanceIDs
    -- A safeguard: the lists can be secret too (probe, 2026-11-25; in
    -- combat isFullUpdate already is, so this is reached only if that
    -- changes). Never call next() on them then.
    if isSecret(added) or isSecret(removed) then return true end
    return (type(added) == "table" and next(added) ~= nil)
        or (type(removed) == "table" and next(removed) ~= nil)
end

-- The player's buffs, walked once per change and shared by everything that
-- asks until the next one: Larder.lua's one UNIT_AURA handler calls
-- Core.ForgetBuffs, does its own check, then Core.BuffsChanged tells the listeners
-- (the No XP buff reminder, the group buff reminder). Without the shared
-- list one change cost up to four walks (Well Fed twice, Well-Rested, the
-- XP buff). The list is dropped whenever a read finds auras unreadable
-- (combat, restricted content), and Larder.lua drops it on entering and
-- leaving combat and at a loading screen, so nothing read before combat
-- outlives it even when nothing asked during combat.
local playerBuffs
local listeners = {}
Core.walks = 0 -- player walks made (tests)

function Core.ForgetBuffs()
    playerBuffs = nil
end

-- fn() runs on every change to the player's buffs (not on duration or
-- stack refreshes), in combat too: it must not read auras itself there.
function Core.OnBuffsChanged(fn)
    listeners[#listeners + 1] = fn
end

-- Tells the listeners the player's buffs changed. Each runs under pcall,
-- so one that errors can't stop the others or Larder's own handling (which
-- runs first). The list itself is dropped by the caller (ForgetBuffs).
Core.listenerErrors = 0 -- (tests)
function Core.BuffsChanged()
    for _, fn in ipairs(listeners) do
        local ok = pcall(fn)
        if not ok then Core.listenerErrors = Core.listenerErrors + 1 end
    end
end

-- The player's buffs as a list of { name =, spellId = } (up to 40), or nil
-- when they can't be read right now (combat, secret auras).
function Core.PlayerBuffs()
    if not Core.AurasReadable() then
        playerBuffs = nil
        return nil
    end
    if playerBuffs then return playerBuffs end
    local list = {}
    Core.walks = Core.walks + 1
    local ok = pcall(walkBuffs, "player", function(name, id)
        list[#list + 1] = { name = name, spellId = id }
    end)
    if not ok then return nil end
    playerBuffs = list
    return list
end

-- Another unit's buffs through the same walk, each passed to fn(name,
-- spellId), which returns true to stop early. True when the walk finished; false when they can't be read
-- (combat, restricted, secret). Never cached: a group member's buffs send
-- Larder no events.
function Core.EachUnitBuff(unit, fn)
    if not Core.AurasReadable() then return false end
    return (pcall(walkBuffs, unit, fn))
end

-- Buff names in the client's language, read from the game by spell ID, so
-- the checks work on every client language. English is the fallback when
-- none of the IDs is known. Spell names are never secret.
local AURA_NAMES = {
    wellFed = { ids = { 19705, 24799, 33254 }, english = "Well Fed" },
    wellRested = { ids = { 429959 }, english = "Well-Rested" },
}
local auraNames = {}
Core.AURA_IDS = { wellFed = AURA_NAMES.wellFed.ids, wellRested = AURA_NAMES.wellRested.ids }
Core.auraNames = auraNames -- (tests reset it)
function Core.AuraName(key)
    local cached = auraNames[key]
    if cached then return cached end
    local def = AURA_NAMES[key]
    local get = C_Spell and C_Spell.GetSpellName
    if get then
        for _, id in ipairs(def.ids) do
            local ok, name = pcall(get, id)
            if ok and type(name) == "string" and name ~= "" then
                auraNames[key] = name
                return name
            end
        end
    end
    return def.english -- not cached: spell data may arrive later
end

-- Finds a buff on the player by name (Core.AuraName for a known one).
-- Returns the aura ({ name =, spellId = }) or false when it is not there,
-- or nil when the buffs can't be read right now.
function Core.FindPlayerAura(name)
    local buffs = Core.PlayerBuffs()
    if not buffs then return nil end
    for _, aura in ipairs(buffs) do
        if aura.name == name then return aura end
    end
    return false
end

-- Keys in a categories table that are flags, not categories.
local FLAGS = { buffFood = true, xpFood = true, buffStats = true }

-- Buff food is allowed when the player opted in, or when it boosts XP and
-- the character is still levelling (settings.leveling, set by Larder.lua).
local function buffAllowed(tip, settings)
    if settings.buffFood then return true end
    return tip.xpFood and settings.leveling and settings.xpFood ~= false or false
end

-- Data.lua knows the item and it is not food or drink (potions, stones,
-- gems, bandages): Data.lua is enough, no tooltip or use spell needed.
local function dataOnly(known)
    return known and not (known.food or known.drink)
end

-- Food and drink are always checked against the live tooltip, even when
-- Data.lua knows the item: WoW Forever gave some classic food a Well Fed buff
-- (Rockscale Cod gains +Fishing and +XP) and changed amounts. The tooltip's
-- amount wins, and Well Fed food is dropped unless buff food is allowed.
-- Returns categories (or nil), needsRetry.
function Core.Categories(itemID, settings)
    local known = index[itemID]
    if dataOnly(known) then
        return known, false -- potions, stones, gems: Data.lua is enough
    end
    local tip = Core.Classify(itemID)

    if not known then
        if tip == nil then
            return nil, true
        end
        if tip.buffFood and not buffAllowed(tip, settings) then
            return nil, false
        end
        return tip, false
    end

    local cats, retry = {}, false
    for category, amount in pairs(known) do
        if category ~= "food" and category ~= "drink" then
            cats[category] = amount
        end
    end
    if tip == nil then
        -- Tooltip not loaded yet: hold food/drink back until we know it is
        -- not buff food. Classify gives up after 30 s, returning {}.
        retry = true
    elseif tip.buffFood and not buffAllowed(tip, settings) then
        return cats, false -- Well Fed: leave food/drink out
    elseif tip.food or tip.drink then
        cats.food = known.food and (tip.food or known.food) or nil
        cats.drink = known.drink and (tip.drink or known.drink) or nil
        cats.buffFood, cats.xpFood, cats.buffStats = tip.buffFood, tip.xpFood, tip.buffStats
    else
        -- Tooltip could not be parsed (e.g. non-English client): trust Data.lua.
        cats.food, cats.drink = known.food, known.drink
    end
    return cats, retry
end

-- Builds { [category] = { {id=, amount=, count=}, ... } } sorted best first.
-- Returns candidates, needsRetry (true if some item data was not loaded yet).
function Core.Rank(counts, settings)
    settings = settings or {}
    local ignored = settings.ignore or {}
    local playerLevel = settings.level or UnitLevel("player") or 1
    local byCategory = {}
    local needsRetry = false

    for itemID, count in pairs(counts) do
        if not ignored[itemID] then
            local cats, retry = Core.Categories(itemID, settings)
            needsRetry = needsRetry or retry
            local usable = false
            -- Gear and other items with no categories never reach the
            -- usable check, so they cost nothing and never cause a rescan.
            if cats and next(cats) then
                local notLoadedYet
                usable, notLoadedYet = isUsable(itemID, playerLevel)
                needsRetry = needsRetry or notLoadedYet or false
            end
            if usable then
                for category, amount in pairs(cats) do
                    if not FLAGS[category] then
                        byCategory[category] = byCategory[category] or {}
                        table.insert(byCategory[category], {
                            id = itemID, amount = amount, count = count,
                            buff = cats.buffFood or false, xp = cats.xpFood or false,
                            stats = cats.buffStats,
                        })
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

-- Chooses the out-of-combat item from a ranked list.
-- While levelling and not yet Well Fed, XP buff food comes first even if it
-- heals less: the buff is worth more than the extra health. Between XP foods,
-- the spec's stat weights decide (see Buff.lua). Once Well Fed,
-- plain food comes first so buff food is not wasted re-applying the buff.
function Core.PickRest(list, settings)
    if not list or #list == 0 then return nil end
    if settings.leveling and settings.xpFood ~= false and not settings.wellFed then
        -- Among XP foods, the one whose other stats suit the spec best wins
        -- (Stamina food over Rockscale Cod's Fishing); the list is already
        -- sorted by amount, so ties keep the one that restores most.
        local best, bestScore
        for _, entry in ipairs(list) do
            if entry.xp then
                local score = (settings.xpBySpec ~= false and ns.Buff and entry.stats and settings.weights)
                    and ns.Buff.Score(entry.stats, settings.weights, true) or 0
                if not best or score > bestScore + 1e-9 then
                    best, bestScore = entry, score
                end
            end
        end
        if best then return best end
    end
    if settings.wellFed then
        for _, entry in ipairs(list) do
            if not entry.buff then return entry end
        end
    end
    return list[1]
end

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

    local found = {}
    for _, category in ipairs(order) do
        local best = ranked[category] and ranked[category][1]
        if best then
            table.insert(found, best.id)
        end
    end
    for position, id in ipairs(found) do
        -- A cooling-down item at the head of a /castsequence would block the
        -- whole sequence, so leave it out and rebuild once it is ready. The
        -- last item stays: nothing comes after it to block.
        local remaining = Core.CooldownRemaining(id, now)
        if remaining > 0 and position < #found then
            nextRetry = math.min(nextRetry or remaining, remaining)
        else
            table.insert(chosen.combat, id)
        end
    end

    local rest = Core.PickRest(ranked[spec.rest], settings)
    if rest then
        chosen.rest = rest.id
        chosen.restXp = rest.xp
    end

    -- Last resort: a bandage when there is nothing else for that state.
    -- With a stone or potion in combat, shift-click uses the bandage instead
    -- (for when they are on cooldown).
    if spec.fallback and settings.bandage ~= false then
        local skill = settings.firstAid
        for _, entry in ipairs(ranked[spec.fallback] or {}) do
            if skill == nil or skill >= (bandageSkill[entry.id] or 1) then
                chosen.bandage = entry.id
                if #chosen.combat == 0 then
                    chosen.combat = { entry.id }
                else
                    chosen.shiftBandage = entry.id
                end
                if not chosen.rest then chosen.rest = entry.id end
                break
            end
        end
    end

    local lines = { "#showtooltip" }
    -- A bandage heals your target when it is friendly; the HP button is for you.
    local function on(id) return id == chosen.bandage and ",@player" or "" end
    local noShift = ""
    if chosen.shiftBandage then
        table.insert(lines, ("/use [combat,mod:shift,@player] item:%d"):format(chosen.shiftBandage))
        noShift = ",nomod:shift"
    end
    if #chosen.combat == 1 then
        table.insert(lines, ("/use [combat%s%s] item:%d"):format(noShift, on(chosen.combat[1]), chosen.combat[1]))
    elseif #chosen.combat > 1 then
        -- /castsequence cannot step past an item that is used up, so once it
        -- wraps back to a consumed healthstone it would stick there. Repeating
        -- the potion keeps it usable for a few more cooldowns in long fights,
        -- whichever of the two goes first.
        local items = {}
        for i, id in ipairs(chosen.combat) do
            items[i] = ("item:%d"):format(id)
        end
        local potion = ranked[spec.combat[2]] and ranked[spec.combat[2]][1]
        if potion then
            for _ = 1, SEQUENCE_REPEATS do
                table.insert(items, ("item:%d"):format(potion.id))
            end
        end
        table.insert(lines, ("/castsequence [combat%s] reset=combat "):format(noShift) .. table.concat(items, ", "))
    end
    if chosen.rest then
        table.insert(lines, ("/use [nocombat%s] item:%d"):format(on(chosen.rest), chosen.rest))
    end
    if #lines == 1 then
        table.insert(lines, ("/run print(\"Larder: %s.\")"):format(spec.emptyHint))
    end

    return table.concat(lines, "\n"), chosen, nextRetry
end

---------------------------------------------------------------------------
-- Buff food (Larder Buff macro)
---------------------------------------------------------------------------

-- Best Well Fed food or drink for the player's spec.
-- settings: weights (from Buff.Weights), leveling, xpFood, ignore, level.
-- While levelling, bonus-XP food comes first; otherwise the highest stat
-- score wins. Food that scores 0 (say, only +Fishing) is never picked.
-- Returns the best { id=, score=, stats=, xp= } or nil, and needsRetry.
function Core.PickBuff(counts, settings)
    local ignored = settings.ignore or {}
    local playerLevel = settings.level or UnitLevel("player") or 1
    local weights = settings.weights or {}
    local wantXp = settings.leveling and settings.xpFood ~= false
    local list, needsRetry = {}, false
    for itemID, count in pairs(counts) do
        local known = index[itemID]
        -- Potions, stones, gems and bandages in Data.lua are never buff
        -- food: don't wait for their use spell (Core.Categories doesn't).
        if not ignored[itemID] and not dataOnly(known) then
            local tip = Core.Classify(itemID)
            if tip == nil then
                needsRetry = true
            elseif tip.buffFood and tip.buffStats then
                local usable, notLoadedYet = isUsable(itemID, playerLevel)
                needsRetry = needsRetry or notLoadedYet or false
                if usable then
                    local score = ns.Buff.Score(tip.buffStats, weights, settings.leveling)
                    local xp = (wantXp and tip.xpFood) and true or false
                    if score > 0 or xp then
                        local price = select(11, C_Item.GetItemInfo(itemID)) or 0
                        table.insert(list, { id = itemID, score = score, stats = tip.buffStats, xp = xp,
                            heal = tip.food or tip.drink or 0, price = price, count = count })
                    end
                end
            end
        end
    end
    table.sort(list, function(a, b)
        if a.xp ~= b.xp then return a.xp end
        if math.abs(a.score - b.score) > 1e-9 then return a.score > b.score end
        if a.heal ~= b.heal then return a.heal > b.heal end
        if a.price ~= b.price then return a.price < b.price end -- cheap food before raid food
        local ca, cb = Data.conjured[a.id] or false, Data.conjured[b.id] or false
        if ca ~= cb then return ca end
        if a.count ~= b.count then return a.count < b.count end
        return a.id < b.id
    end)
    return list[1], needsRetry
end

function Core.BuffBody(best)
    if best then
        return ("#showtooltip\n/use [nocombat] item:%d"):format(best.id)
    end
    return '#showtooltip\n/run print("Larder: no buff food in your bags that suits your spec.")'
end

-- Full pipeline: returns { [key] = { body=, chosen= } }, nextRetry, needsRetry.
-- Macros whose key is set in `skip` are not built.
function Core.Compute(settings, now, skip)
    local counts = Core.ScanBags()
    local ranked, needsRetry = Core.Rank(counts, settings)
    local out, nextRetry = {}, nil
    for _, spec in ipairs(Core.MACROS) do
        if not (skip and skip[spec.key]) then
            local body, chosen, retry = Core.BuildBody(spec, ranked, settings, now)
            out[spec.key] = { body = body, chosen = chosen }
            if retry then
                nextRetry = math.min(nextRetry or retry, retry)
            end
        end
    end
    if not (skip and skip.buff) then
        local best, retry = Core.PickBuff(counts, settings)
        needsRetry = needsRetry or retry
        out.buff = { body = Core.BuffBody(best), chosen = { rest = best and best.id, combat = {}, buff = best } }
    end
    return out, nextRetry, needsRetry
end

return Core
