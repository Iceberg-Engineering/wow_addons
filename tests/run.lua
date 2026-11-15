-- Minimal test runner with a mocked WoW API. Run from the repo root:
--   lua5.1 tests/run.lua
-- WoW uses Lua 5.1, so the tests do too.

local failures, passes = 0, 0

local function check(cond, msg)
    if cond then
        passes = passes + 1
    else
        failures = failures + 1
        io.write("FAIL: " .. msg .. "\n" .. debug.traceback("", 2) .. "\n")
    end
end

local function eq(a, b, msg)
    check(a == b, ("%s (expected %s, got %s)"):format(msg, tostring(b), tostring(a)))
end

---------------------------------------------------------------------------
-- Mock world
---------------------------------------------------------------------------

local W -- current world state

local function resetWorld()
    W = {
        bags = {},          -- [bag] = { {itemID=, stackCount=}, ... }
        level = 60,
        minLevel = {},      -- [itemID] = level
        unusable = {},      -- [itemID] = true
        cooldowns = {},     -- [itemID] = { start, duration }
        now = 1000,
        combat = false,
        macros = {},        -- list of { name=, icon=, body=, perCharacter= }
        timers = {},
        instant = {},       -- [itemID] = { classID, subclassID }
        names = {},         -- [itemID] = name
        spells = {},        -- [itemID] = spellID
        descs = {},         -- [spellID] = description
        editCount = 0,
        frames = {},
        printed = {},
    }
end
resetWorld()

NUM_BAG_SLOTS = 4
NUM_TOTAL_EQUIPPED_BAG_SLOTS = 5
MAX_ACCOUNT_MACROS = 120
MAX_CHARACTER_MACROS = 18

C_Container = {
    GetContainerNumSlots = function(bag) return W.bags[bag] and #W.bags[bag] or 0 end,
    GetContainerItemInfo = function(bag, slot) return W.bags[bag] and W.bags[bag][slot] end,
    GetItemCooldown = function(id)
        local cd = W.cooldowns[id]
        if cd then return cd[1], cd[2], 1 end
        return 0, 0, 1
    end,
}

C_Item = {
    GetItemInfo = function(id)
        return "Item" .. id, nil, nil, nil, W.minLevel[id] or 1
    end,
    IsUsableItem = function(id) return not W.unusable[id], false end,
    GetItemInfoInstant = function(id)
        local i = W.instant[id]
        if not i then return nil end
        return id, nil, nil, nil, nil, i[1], i[2]
    end,
    GetItemNameByID = function(id) return W.names[id] end,
    GetItemSpell = function(id)
        local s = W.spells[id]
        if s then return "Spell", s end
    end,
    RequestLoadItemDataByID = function() end,
}

C_Spell = {
    GetSpellDescription = function(spellID) return W.descs[spellID] end,
    RequestLoadSpellData = function() end,
}

C_Timer = {
    After = function(delay, fn) table.insert(W.timers, { at = W.now + delay, fn = fn }) end,
}

function UnitLevel() return W.level end
function GetTime() return W.now end
function InCombatLockdown() return W.combat end
function wipe(t) for k in pairs(t) do t[k] = nil end return t end
function print(...) table.insert(W.printed, table.concat({ ... }, " ")) end

function GetMacroIndexByName(name)
    for i, m in ipairs(W.macros) do if m.name == name then return i end end
    return 0
end
function GetMacroBody(i) return W.macros[i] and W.macros[i].body end
function GetMacroInfo(i) local m = W.macros[i]; if m then return m.name, m.icon, m.body end end
function GetNumMacros()
    local a, c = 0, 0
    for _, m in ipairs(W.macros) do if m.perCharacter then c = c + 1 else a = a + 1 end end
    return a, c
end
function CreateMacro(name, icon, body, perCharacter)
    assert(not W.combat, "CreateMacro in combat")
    table.insert(W.macros, { name = name, icon = icon, body = body, perCharacter = perCharacter })
    W.editCount = W.editCount + 1
    return #W.macros
end
function EditMacro(i, name, icon, body)
    assert(not W.combat, "EditMacro in combat")
    local m = W.macros[i]
    m.name, m.icon, m.body = name or m.name, icon or m.icon, body
    W.editCount = W.editCount + 1
    return i
end

function CreateFrame()
    local f = { events = {} }
    function f:RegisterEvent(e) self.events[e] = true end
    function f:SetScript(_, fn) self.onEvent = fn end
    function f:HookScript() end
    table.insert(W.frames, f)
    return f
end

SlashCmdList = {}

-- Runs due timers (and timers they schedule) up to `seconds` from now.
local function advance(seconds)
    local target = W.now + seconds
    while true do
        table.sort(W.timers, function(a, b) return a.at < b.at end)
        local t = W.timers[1]
        if not t or t.at > target then break end
        table.remove(W.timers, 1)
        W.now = t.at
        t.fn()
    end
    W.now = target
end

local function bag(items)
    W.bags[0] = {}
    for _, it in ipairs(items) do
        table.insert(W.bags[0], { itemID = it[1], stackCount = it[2] or 1 })
    end
end

---------------------------------------------------------------------------
-- Load addon
---------------------------------------------------------------------------

local ns = {}
for _, file in ipairs({ "Data.lua", "Core.lua", "Larder.lua" }) do
    local chunk = assert(loadfile("Larder/" .. file))
    chunk("Larder", ns)
end
local Core = ns.Core
local frame = W.frames[1]
local function fire(event, ...) frame.onEvent(frame, event, ...) end

local hp = Core.MACROS[1]
local mp = Core.MACROS[2]

local function body(spec, settings)
    local ranked = Core.Rank(Core.ScanBags(), settings or {})
    return (Core.BuildBody(spec, ranked, settings or {}, W.now))
end

---------------------------------------------------------------------------
-- Core tests
---------------------------------------------------------------------------

do -- best of each category, combat sequence stone -> potion
    bag({ { 4540, 5 }, { 8950, 3 }, { 13446, 2 }, { 929, 4 }, { 19013 }, { 5509 } })
    eq(body(hp), "#showtooltip\n/castsequence [combat] reset=combat item:19013, item:13446\n/use [nocombat] item:8950",
        "HP picks best stone, potion and food")
end

do -- potion-first order
    eq(body(hp, { order = "potion" }),
        "#showtooltip\n/castsequence [combat] reset=combat item:13446, item:19013\n/use [nocombat] item:8950",
        "order=potion swaps sequence")
end

do -- level requirement filters
    W.level = 40
    W.minLevel[8950] = 45; W.minLevel[13446] = 45
    eq(body(hp), "#showtooltip\n/castsequence [combat] reset=combat item:19013, item:929\n/use [nocombat] item:4540",
        "items above player level are skipped")
    W.level = 60; W.minLevel = {}
end

do -- single combat item uses /use
    bag({ { 13446 }, { 8079, 20 } })
    eq(body(hp), "#showtooltip\n/use [combat] item:13446", "single potion, no food")
    eq(body(mp), "#showtooltip\n/use [nocombat] item:8079", "only water")
end

do -- empty bags
    bag({})
    eq(body(hp), '#showtooltip\n/run print("Larder: no food, healthstones or healing potions in your bags.")',
        "empty HP macro explains itself")
end

do -- conjured wins ties, then smaller stack
    bag({ { 8766, 5 }, { 8078, 20 } })
    eq(body(mp), "#showtooltip\n/use [nocombat] item:8078", "conjured water wins tie")
    bag({ { 4599, 20 }, { 4601, 3 } })
    eq(body(hp), "#showtooltip\n/use [nocombat] item:4601", "smaller stack wins tie")
end

do -- cooling-down stone is left out of the sequence and a retry is scheduled
    bag({ { 19013 }, { 13446 } })
    W.cooldowns[19013] = { W.now - 30, 120 }
    local ranked = Core.Rank(Core.ScanBags(), {})
    local b, _, retry = Core.BuildBody(hp, ranked, {}, W.now)
    eq(b, "#showtooltip\n/use [combat] item:13446", "stone on cooldown is skipped")
    eq(retry, 90, "retry scheduled for when the stone is ready")
    -- potion (last in sequence) on cooldown is kept
    W.cooldowns = { [13446] = { W.now - 30, 120 } }
    b, _, retry = Core.BuildBody(hp, Core.Rank(Core.ScanBags(), {}), {}, W.now)
    eq(b, "#showtooltip\n/castsequence [combat] reset=combat item:19013, item:13446", "last item kept on cooldown")
    eq(retry, nil, "no retry needed for last item")
    -- GCD is ignored
    W.cooldowns = { [19013] = { W.now, 1.5 } }
    b = body(hp)
    eq(b, "#showtooltip\n/castsequence [combat] reset=combat item:19013, item:13446", "GCD does not count")
    W.cooldowns = {}
end

do -- MP macro full
    bag({ { 8008 }, { 5514 }, { 13444 }, { 8079, 10 }, { 13724, 2 } })
    eq(body(mp), "#showtooltip\n/castsequence [combat] reset=combat item:8008, item:13444\n/use [nocombat] item:13724",
        "MP: best gem, potion, biscuit beats crystal water")
end

do -- ignore list and unusable items
    eq(body(mp, { ignore = { [13724] = true } }),
        "#showtooltip\n/castsequence [combat] reset=combat item:8008, item:13444\n/use [nocombat] item:8079",
        "ignored item skipped")
    W.unusable[8008] = true
    eq(body(mp, { ignore = { [13724] = true } }),
        "#showtooltip\n/castsequence [combat] reset=combat item:5514, item:13444\n/use [nocombat] item:8079",
        "unusable item skipped")
    W.unusable = {}
end

do -- amount parsing
    eq(Core.ParseAmount("restores 1,050 to 1,750 health.", "health"), 1400, "range with commas")
    eq(Core.ParseAmount("restores 2148 health and 4410 mana over 30 sec.", "mana"), 4410, "mana in combo")
    eq(Core.ParseAmount("restores 4% of your health per second", "health"), nil, "percent ignored")
end

do -- tooltip fallback: unknown Forever food, drink, potion, buff food
    W.instant[900001] = { 0, 5 }; W.spells[900001] = 1; W.names[900001] = "Campfire Stew"
    W.descs[1] = "Restores 3,600 health over 30 sec. Must remain seated while eating."
    W.instant[900002] = { 0, 5 }; W.spells[900002] = 2; W.names[900002] = "Hyjal Spring Water"
    W.descs[2] = "Restores 5000 mana over 30 sec. Must remain seated while drinking."
    W.instant[900003] = { 0, 1 }; W.spells[900003] = 3; W.names[900003] = "Elixir of Something"
    W.descs[3] = "Restores 2000 to 3000 health."
    W.instant[900004] = { 0, 5 }; W.spells[900004] = 4; W.names[900004] = "Spicy Feast"
    W.descs[4] = "Restores 9000 health over 30 sec. If you spend at least 10 seconds eating you will become well fed."
    W.instant[900005] = { 2, 0 } -- a weapon
    bag({ { 900001 }, { 900002 }, { 900003 }, { 900004 }, { 900005 }, { 8076 }, { 13446 } })
    eq(body(hp), "#showtooltip\n/use [combat] item:900003\n/use [nocombat] item:900001",
        "fallback finds new food and potion, skips buff food")
    eq(body(hp, { buffFood = true }), "#showtooltip\n/use [combat] item:900003\n/use [nocombat] item:900004",
        "buff food allowed when enabled")
    eq(body(mp), "#showtooltip\n/use [nocombat] item:900002", "fallback finds new water")
end

do -- fallback retries when data is not loaded yet
    W.instant[900010] = { 0, 1 }; W.spells[900010] = 10; W.names[900010] = "Late Potion"
    bag({ { 900010 } })
    local _, retry = Core.Rank(Core.ScanBags(), {})
    eq(retry, true, "missing description requests a retry")
    W.descs[10] = "Restores 500 mana."
    eq(body(mp), "#showtooltip\n/use [combat] item:900010", "classified once data arrives")
end

---------------------------------------------------------------------------
-- Event / macro layer tests
---------------------------------------------------------------------------

do
    fire("ADDON_LOADED", "Larder")
    bag({ { 8950, 3 }, { 13446 }, { 19013 }, { 8079, 10 } })
    fire("PLAYER_ENTERING_WORLD")
    advance(2)
    eq(#W.macros, 2, "two macros created on login")
    eq(W.macros[GetMacroIndexByName("Larder HP")].perCharacter, true, "macros are per character")
    eq(W.macros[GetMacroIndexByName("Larder MP")].body, "#showtooltip\n/use [nocombat] item:8079", "MP macro body")

    -- No rewrite when nothing changed.
    local edits = W.editCount
    fire("BAG_UPDATE_DELAYED"); advance(1)
    eq(W.editCount, edits, "unchanged bags do not rewrite macros")

    -- Combat: changes are queued, not applied.
    W.combat = true
    bag({ { 4540, 3 }, { 13446 }, { 19013 }, { 8079, 10 } })
    fire("BAG_UPDATE_DELAYED"); advance(1)
    eq(W.editCount, edits, "no macro edits in combat")
    W.combat = false
    fire("PLAYER_REGEN_ENABLED"); advance(1)
    eq(W.macros[GetMacroIndexByName("Larder HP")].body,
        "#showtooltip\n/castsequence [combat] reset=combat item:19013, item:13446\n/use [nocombat] item:4540",
        "queued update applied after combat")

    -- Burst of bag events is throttled into one rebuild.
    local before = W.editCount
    bag({ { 4541, 3 }, { 13446 }, { 19013 }, { 8079, 10 } })
    for _ = 1, 10 do fire("BAG_UPDATE_DELAYED") end
    eq(#W.timers >= 1, true, "update scheduled")
    advance(1)
    eq(W.editCount, before + 1, "burst collapses to one edit")

    -- Healthstone cooldown: dropped, then re-added when ready.
    W.cooldowns[19013] = { W.now, 120 }
    fire("BAG_UPDATE_COOLDOWN"); advance(1)
    eq(W.macros[GetMacroIndexByName("Larder HP")].body,
        "#showtooltip\n/use [combat] item:13446\n/use [nocombat] item:4541", "stone dropped while on cooldown")
    advance(125)
    eq(W.macros[GetMacroIndexByName("Larder HP")].body,
        "#showtooltip\n/castsequence [combat] reset=combat item:19013, item:13446\n/use [nocombat] item:4541",
        "stone re-added when cooldown ends")

    -- Slash commands
    SlashCmdList.LARDER("order potion"); advance(1)
    eq(W.macros[GetMacroIndexByName("Larder HP")].body,
        "#showtooltip\n/castsequence [combat] reset=combat item:13446, item:19013\n/use [nocombat] item:4541",
        "/larder order potion")
    SlashCmdList.LARDER("off")
    bag({})
    fire("BAG_UPDATE_DELAYED"); advance(1)
    check(W.macros[GetMacroIndexByName("Larder HP")].body:find("4541"), "/larder off stops updates")
    SlashCmdList.LARDER("status")
    SlashCmdList.LARDER("help")
end

do -- full character macro slots fall back to account
    resetWorld()
    for i = 1, 18 do table.insert(W.macros, { name = "m" .. i, body = "", perCharacter = true }) end
    LarderCharDB = nil
    ns = {}
    for _, file in ipairs({ "Data.lua", "Core.lua", "Larder.lua" }) do
        assert(loadfile("Larder/" .. file))("Larder", ns)
    end
    frame = W.frames[1]
    fire("ADDON_LOADED", "Larder")
    fire("PLAYER_ENTERING_WORLD"); advance(2)
    eq(W.macros[GetMacroIndexByName("Larder HP")].perCharacter, false, "falls back to account macro")
end

io.write(("%d passed, %d failed\n"):format(passes, failures))
os.exit(failures == 0 and 0 or 1)
