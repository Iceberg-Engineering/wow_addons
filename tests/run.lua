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
        uncached = {},      -- [itemID] = true: GetItemInfo returns nil
        mana = 1000,
        combatAttempts = 0, -- CreateMacro/EditMacro calls made in combat
        wellFed = false,
        class = "PRIEST",
        spec = nil,         -- GetSpecialization() index, or nil for none
        specNames = {},     -- [index] = name
        talentTabs = nil,   -- { { name, points }, ... } for the classic API
        resting = false,
        dead = false,
        prices = {},        -- [itemID] = vendor sell price
        wellFedSpell = nil, -- spellId of the Well Fed aura
        spellNames = {},    -- [spellID] = name in the client's language (C_Spell.GetSpellName)
        wellFedName = "Well Fed", wellRestedName = "Well-Rested", -- buff names in the client's language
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
        if W.uncached[id] then return nil end
        return "Item" .. id, nil, nil, nil, W.minLevel[id] or 1, nil, nil, nil, nil, nil, W.prices[id] or 0
    end,
    GetItemIconByID = function(id) return 1000000 + id end,
    IsUsableItem = function(id) return not W.unusable[id], false end,
    GetItemInfoInstant = function(id)
        -- Items in bags always have instant info in the real client; default
        -- to "consumable, other" so known items fall through to Data.lua.
        local i = W.instant[id] or { 0, 8 }
        return id, nil, nil, nil, nil, i[1], i[2]
    end,
    GetItemNameByID = function(id) return W.names[id] or ("Item" .. id) end,
    GetItemSpell = function(id)
        local s = W.spells[id]
        if s then return "Spell", s end
    end,
    RequestLoadItemDataByID = function() end,
}

C_Spell = {
    GetSpellDescription = function(spellID) return W.descs[spellID] end,
    GetSpellName = function(spellID) return W.spellNames[spellID] end,
    RequestLoadSpellData = function() end,
}

C_Timer = {
    After = function(delay, fn) table.insert(W.timers, { at = W.now + delay, fn = fn }) end,
}

function UnitLevel() return W.level end
function UnitPowerMax() return W.mana end
function GetMaxLevelForPlayerExpansion() return 80 end -- retail value; Larder must ignore it
function IsXPUserDisabled() return W.xpDisabled end
-- Like WoW Forever: no GetPlayerAuraBySpellName, so Larder must walk the
-- player's buffs by index.
local function playerBuffs()
    local list = { { name = "Power Word: Fortitude", spellId = 1243 } }
    if W.wellRested then table.insert(list, { name = W.wellRestedName, spellId = 429959 }) end
    if W.wellFed then table.insert(list, { name = W.wellFedName, spellId = W.wellFedSpell }) end
    if W.extraBuff then table.insert(list, W.extraBuff) end
    return list
end
C_UnitAuras = {
    GetAuraDataByIndex = function(unit, i, filter)
        assert(unit == "player" and filter == "HELPFUL")
        W.auraReads = (W.auraReads or 0) + 1
        -- Like the modern client: secret auras can't be read by addon code.
        if W.combat or W.secretAuras then
            error("GetAuraDataByIndex(): Auras cannot be accessed when secret while tainted by 'Larder'")
        end
        return playerBuffs()[i]
    end,
    GetPlayerAuraBySpellID = function(id)
        if id == 429959 and W.wellRested then return { name = "Well-Rested", spellId = id } end
    end,
}
MacroFrame = {
    shown = false,
    IsShown = function(self) return self.shown end,
    HookScript = function(self, _, fn) self.onHide = fn end,
}
function GetTime() return W.now end
function UnitClass() return "Class", W.class end
function GetSpecialization() return W.spec end
function GetSpecializationInfo(i) return i, W.specNames[i] end
function GetNumTalentTabs() return W.talentTabs and #W.talentTabs or 0 end
function GetTalentTabInfo(i) local t = W.talentTabs[i]; return t[1], nil, t[2] end
function IsResting() return W.resting end
C_Map = { GetBestMapForUnit = function() return W.mapID end }
function GetRealZoneText() return W.zone or "Elwynn Forest" end
function UnitIsDeadOrGhost() return W.dead end
function UnitOnTaxi() return W.taxi end
function InCombatLockdown() return W.combat end
function wipe(t) for k in pairs(t) do t[k] = nil end return t end
function print(...) table.insert(W.printed, table.concat({ ... }, " ")) end

function GetMacroIndexByName(name)
    for i, m in ipairs(W.macros) do if m.name == name then return i end end
    return 0
end
function GetMacroBody(i) return W.macros[i] and W.macros[i].body end
-- Like the real client: a "?" macro reports the picture it shows right now.
function GetMacroInfo(i)
    local m = W.macros[i]
    if m then return m.name, m.icon == 134400 and 133950 or m.icon, m.body end
end
function GetNumMacros()
    local a, c = 0, 0
    for _, m in ipairs(W.macros) do if m.perCharacter then c = c + 1 else a = a + 1 end end
    return a, c
end
function CreateMacro(name, icon, body, perCharacter)
    if W.combat then W.combatAttempts = W.combatAttempts + 1; error("blocked in combat") end
    table.insert(W.macros, { name = name, icon = icon, body = body, perCharacter = perCharacter })
    W.editCount = W.editCount + 1
    return #W.macros
end
function EditMacro(i, name, icon, body)
    if W.combat then W.combatAttempts = W.combatAttempts + 1; error("blocked in combat") end
    local m = W.macros[i]
    m.name, m.icon, m.body = name or m.name, icon or m.icon, body
    W.editCount = W.editCount + 1
    return i
end

-- UI widget mock for the options window: records scripts, text and checked
-- state. Only real FrameXML methods are accepted as no-ops, so a misspelt
-- or non-existent method fails the tests.
local WIDGET_NOOPS = {}
for _, m in ipairs({
    "SetSize", "SetPoint", "ClearAllPoints", "SetFrameStrata", "SetClampedToScreen", "SetMovable",
    "EnableMouse", "RegisterForDrag", "StartMoving", "StopMovingOrSizing", "SetWidth", "SetHeight",
    "SetJustifyH", "SetJustifyV", "SetTextColor", "SetFontObject", "SetHitRectInsets", "SetEnabled",
    "SetAutoFocus", "SetMaxLetters", "ClearFocus", "SetTexture", "SetFrameLevel", "RegisterForClicks",
    "SetHighlightTexture", "SetTexCoord", "EnableMouseWheel", "SetColorTexture", "SetVertexColor",
    "SetAlpha", "SetTextInsets", "SetAllPoints",
}) do WIDGET_NOOPS[m] = function() end end
local function Widget(kind)
    local w = { kind = kind, scripts = {}, shown = true, checked = false }
    w.SetScript = function(self, k, fn) self.scripts[k] = fn end
    w.GetScript = function(self, k) return self.scripts[k] end
    w.SetText = function(self, t) self.text = t end
    w.GetText = function(self) return self.text end
    w.SetChecked = function(self, c) self.checked = c and true or false end
    w.GetChecked = function(self) return self.checked end
    w.Show = function(self)
        if not self.shown then
            self.shown = true
            if self.scripts.OnShow then self.scripts.OnShow(self) end
        end
    end
    w.Hide = function(self)
        if self.shown then
            self.shown = false
            if self.scripts.OnHide then self.scripts.OnHide(self) end
        end
    end
    w.IsShown = function(self) return self.shown end
    w.CreateFontString = function() return Widget("FontString") end
    w.CreateTexture = function() return Widget("Texture") end
    w.HasFocus = function() return false end
    w.SetFont = function(self, path) self.font = path end
    w.GetFont = function(self) return self.font end
    w.GetStringWidth = function(self) return #(self.text or "") * 6 end
    w.GetPoint = function() return "TOP", UIParent, "TOP", 0, -120 end
    w.scale = 1
    w.SetScale = function(self, v) self.scale = v end
    w.GetScale = function(self) return self.scale end
    w.GetCenter = function(self) return 500 / self.scale, 700 / self.scale end
    w.SetTexture = function(self, t) self.texture = t end
    w.SetPoint = function(self, ...) self.point = { ... } end
    return setmetatable(w, { __index = function(_, k)
        if WIDGET_NOOPS[k] then return WIDGET_NOOPS[k] end
        error("widget mock: unknown method or field " .. tostring(k), 2)
    end })
end
UIParent = Widget("Frame")
STANDARD_TEXT_FONT = "Fonts\\FRIZQT__.TTF"
GetLocale = function() return "enUS" end
local loggedIn = false -- true once the login events have fired
IsLoggedIn = function() return loggedIn end
geterrorhandler = function() return function(e) error(e, 0) end end
C_AddOns = {
    GetAddOnMetadata = function(addon, field) if addon == "Larder" and field == "Version" then return "0.1.0" end end,
    DoesAddOnExist = function(folder) return W.installed and W.installed[folder] or false end,
}
GameTooltip = Widget("GameTooltip")
Minimap = Widget("Minimap")
Minimap.GetWidth = function() return 140 end
Minimap.GetCenter = function() return 1000, 600 end
Minimap.GetEffectiveScale = function() return 1 end
local cursor = { 0, 0 }
function GetCursorPosition() return cursor[1], cursor[2] end
UISpecialFrames = {}

function CreateFrame(kind, name, parent, template)
    if name or template or parent or (kind and kind ~= "Frame") then
        local w = Widget(kind)
        w.name, w.template = name, template
        -- Child regions the real templates provide.
        if template == "BasicFrameTemplateWithInset" then w.TitleText = Widget("FontString") end
        if template == "UICheckButtonTemplate" then w.Text = Widget("FontString") end
        W.widgets = W.widgets or {}
        table.insert(W.widgets, w)
        return w
    end
    local f = { events = {} }
    function f:RegisterEvent(e) self.events[e] = true end
    function f:RegisterUnitEvent(e, unit) self.events[e] = unit end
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

-- The standalone build's load order (Larder/Larder.toc): the shared host,
-- the module's defaults, the standalone setup, then the module code.
local FILES = { "Fettle/Kit.lua", "Standalone/Host.lua", "Fettle_Larder/Defaults.lua", "Larder/Setup.lua", "Fettle_Larder/Data.lua",
    "Fettle_Larder/Core.lua", "Fettle_Larder/Buff.lua", "Fettle_Larder/Larder.lua", "Fettle_Larder/UI.lua",
    "Fettle_Larder/Config.lua", "Fettle_Larder/Indicator.lua", "Fettle_Larder/Minimap.lua" }

---------------------------------------------------------------------------
-- Load addon
---------------------------------------------------------------------------

local ns = {}
for _, file in ipairs(FILES) do
    local chunk = assert(loadfile(file))
    chunk("Larder", ns)
end
local Core = ns.Core
local frame = ns.frame
local fire
-- Like the client: the first PLAYER_ENTERING_WORLD after a load comes
-- after PLAYER_LOGIN, which every registered frame gets (the shared host's
-- OnReady queue, the minimap button).
local function login()
    loggedIn = true
    for _, f in ipairs(W.frames) do
        if f ~= frame and f.events.PLAYER_LOGIN and f.onEvent then f.onEvent(f, "PLAYER_LOGIN") end
    end
    if frame.events.PLAYER_LOGIN then frame.onEvent(frame, "PLAYER_LOGIN") end
end
function fire(event, ...)
    if event == "PLAYER_LOGIN" then return login() end
    if event == "PLAYER_ENTERING_WORLD" and not loggedIn then login() end
    if event == "PLAYER_ENTERING_WORLD" or event == "PLAYER_LOGIN" then loggedIn = true end
    -- Every load in these tests is a login or /reload, which load addons
    -- before the login events.
    if event == "ADDON_LOADED" and ... == "Larder" then loggedIn = false end
    frame.onEvent(frame, event, ...)
    -- The shared host's frame too (OnReady callbacks, the combat queue), as
    -- the client delivers an event to every frame registered for it.
    if event ~= "PLAYER_LOGIN" then
        local hf = ns.hostFrame
        if hf and hf ~= frame and hf.events[event] and hf.onEvent then hf.onEvent(hf, event, ...) end
    end
end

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
    eq(body(hp), "#showtooltip\n/castsequence [combat] reset=combat item:19013, item:13446, item:13446, item:13446, item:13446\n/use [nocombat] item:8950",
        "HP picks best stone, potion and food")
end

do -- potion-first order
    eq(body(hp, { order = "potion" }),
        "#showtooltip\n/castsequence [combat] reset=combat item:13446, item:19013, item:13446, item:13446, item:13446\n/use [nocombat] item:8950",
        "order=potion swaps sequence")
end

do -- level requirement filters
    W.level = 40
    W.minLevel[8950] = 45; W.minLevel[13446] = 45
    eq(body(hp), "#showtooltip\n/castsequence [combat] reset=combat item:19013, item:929, item:929, item:929, item:929\n/use [nocombat] item:4540",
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
    eq(body(hp), '#showtooltip\n/run print("Larder: no food, healthstones, healing potions or bandages in your bags.")',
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
    eq(b, "#showtooltip\n/castsequence [combat] reset=combat item:19013, item:13446, item:13446, item:13446, item:13446", "last item kept on cooldown")
    eq(retry, nil, "no retry needed for last item")
    -- GCD is ignored
    W.cooldowns = { [19013] = { W.now, 1.5 } }
    b = body(hp)
    eq(b, "#showtooltip\n/castsequence [combat] reset=combat item:19013, item:13446, item:13446, item:13446, item:13446", "GCD does not count")
    W.cooldowns = {}
end

do -- MP macro full
    bag({ { 8008 }, { 5514 }, { 13444 }, { 8079, 10 }, { 13724, 2 } })
    eq(body(mp), "#showtooltip\n/castsequence [combat] reset=combat item:8008, item:13444, item:13444, item:13444, item:13444\n/use [nocombat] item:13724",
        "MP: best gem, potion, biscuit beats crystal water")
end

do -- ignore list and unusable items
    eq(body(mp, { ignore = { [13724] = true } }),
        "#showtooltip\n/castsequence [combat] reset=combat item:8008, item:13444, item:13444, item:13444, item:13444\n/use [nocombat] item:8079",
        "ignored item skipped")
    W.unusable[8008] = true
    eq(body(mp, { ignore = { [13724] = true } }),
        "#showtooltip\n/castsequence [combat] reset=combat item:5514, item:13444, item:13444, item:13444, item:13444\n/use [nocombat] item:8079",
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

do -- review fixes: unsafe potions, rejuvenation, retry cap, uncached items, lengths
    W.instant[12190] = { 0, 1 }; W.spells[12190] = 20; W.names[12190] = "Dreamless Sleep Potion"
    W.descs[20] = "Puts the imbiber in a dreamless sleep for 12 sec. During that time the imbiber heals 1200 health and 1200 mana."
    W.instant[900020] = { 0, 1 }; W.spells[900020] = 21; W.names[900020] = "Sleepy Draught"
    W.descs[21] = "You fall asleep and restore 5000 health."
    bag({ { 12190 }, { 900020 }, { 929 } })
    eq(body(hp), "#showtooltip\n/use [combat] item:929", "sleep potions are never used")

    bag({ { 18253 }, { 13444 } })
    eq(body(hp), "#showtooltip\n/use [combat] item:18253", "rejuvenation potion counts for health")
    eq(body(mp), "#showtooltip\n/use [combat] item:13444", "major mana beats rejuvenation for mana")

    -- Healthstone on cooldown with no potion stays (it is the only item).
    bag({ { 19013 } })
    W.cooldowns[19013] = { W.now, 120 }
    local b, _, retry = Core.BuildBody(hp, Core.Rank(Core.ScanBags(), {}), {}, W.now)
    eq(b, "#showtooltip\n/use [combat] item:19013", "lone stone kept while cooling down")
    eq(retry, nil, "no retry for lone stone")
    W.cooldowns = {}

    -- An item whose description never loads stops asking after a few scans.
    W.instant[900030] = { 0, 1 }; W.spells[900030] = 30; W.names[900030] = "Broken Potion"
    bag({ { 900030 } })
    local _, again = Core.Rank(Core.ScanBags(), {})
    for _ = 1, 50 do again = select(2, Core.Rank(Core.ScanBags(), {})) end
    eq(again, true, "many quick rescans do not give up early")
    W.now = W.now + 31
    again = select(2, Core.Rank(Core.ScanBags(), {}))
    eq(again, false, "gives up after 30 seconds")

    -- Known item whose data is not cached: skipped for now and retried.
    W.uncached[13446] = true
    bag({ { 13446 }, { 929 } })
    local ranked, again = Core.Rank(Core.ScanBags(), {})
    eq(again, true, "uncached known item asks for a retry")
    eq(Core.BuildBody(hp, ranked, {}, W.now), "#showtooltip\n/use [combat] item:929", "uncached item skipped meanwhile")
    W.uncached = {}

    -- Level passed explicitly (PLAYER_LEVEL_UP) wins over UnitLevel.
    W.level = 44; W.minLevel[13446] = 45
    eq(body(hp, { level = 45 }), "#showtooltip\n/use [combat] item:13446", "level override")
    W.level = 60; W.minLevel = {}

    -- Worst-case body stays under the 255-character macro limit.
    bag({ { 19013 }, { 13446 }, { 22895 } })
    check(#body(hp) <= 255, "body within 255 characters")
    bag({ { 8008 }, { 13444 }, { 8079 } })
    check(#body(mp) <= 255, "MP body within 255 characters")
end

do -- Forever changed some classic food: the live tooltip wins over Data.lua
    W.instant[4594] = { 0, 5 }; W.spells[4594] = 40; W.names[4594] = "Rockscale Cod"
    W.descs[40] = "Restores 841 health over 27 sec. Must remain seated while eating. If you spend at least 10 sec eating, you will become well fed and gain 12 Fishing Skill for 15 min. Additionally, experience gained from kills is increased by 5%."
    bag({ { 4594, 6 }, { 4542, 5 } })
    eq(body(hp), "#showtooltip\n/use [nocombat] item:4542", "known food that is Well Fed in Forever is skipped")
    local ranked = Core.Rank(Core.ScanBags(), { buffFood = true })
    eq(ranked.food[1].id, 4594, "allowed with buff food on")
    eq(ranked.food[1].amount, 841, "tooltip amount overrides table")

    -- Known food whose tooltip has not loaded yet is held back and retried.
    W.instant[8952] = { 0, 5 }; W.spells[8952] = 41
    bag({ { 8952 }, { 4542 } })
    local _, again = Core.Rank(Core.ScanBags(), {})
    eq(again, true, "known food waits for its tooltip")
    eq(body(hp), "#showtooltip\n/use [nocombat] item:4542", "unverified food not used yet")
    W.descs[41] = "Restores 2148 health over 30 sec. Must remain seated while eating."
    eq(body(hp), "#showtooltip\n/use [nocombat] item:8952", "used once tooltip confirms plain food")
end

do -- XP buff food while levelling
    local cod = "Restores 841 health over 27 sec. Must remain seated while eating. If you spend at least 10 sec eating, you will become well fed and gain 12 Fishing Skill for 15 min. Additionally, experience gained from kills is increased by 5%."
    W.descs[40] = cod -- Rockscale Cod (4594), set up above
    W.instant[8953] = { 0, 5 }; W.spells[8953] = 42
    W.descs[42] = "Restores 2148 health over 27 sec. Must remain seated while eating."
    W.instant[900040] = { 0, 5 }; W.spells[900040] = 43; W.names[900040] = "Stamina Stew"
    W.descs[43] = "Restores 3000 health over 30 sec. Must remain seated while eating. If you spend at least 10 sec eating you will become well fed and gain 12 Stamina for 15 min."
    bag({ { 4594 }, { 8953 }, { 900040 } })
    local function rest(settings)
        local ranked = Core.Rank(Core.ScanBags(), settings)
        local _, chosen = Core.BuildBody(hp, ranked, settings, W.now)
        return chosen.rest, chosen.restXp
    end
    local id, xp = rest({ leveling = true })
    eq(id, 4594, "levelling: XP food preferred over better plain food")
    eq(xp, true, "flagged as XP pick")
    eq(rest({ leveling = true, wellFed = true }), 8953, "already Well Fed: plain food")
    eq(rest({ leveling = false }), 8953, "at cap: XP food skipped")
    eq(rest({ leveling = true, xpFood = false }), 8953, "xpfood off")
    eq(rest({ buffFood = true }), 900040, "bufffood on: ranked by health")
    eq(rest({ buffFood = true, wellFed = true }), 8953, "bufffood on but Well Fed: plain first")

    -- Dual item: tooltip amounts for both food and drink.
    W.instant[19301] = { 0, 5 }; W.spells[19301] = 44
    W.descs[44] = "Restores 4410 health and 4410 mana over 30 sec. Must remain seated while eating."
    bag({ { 19301 } })
    local ranked = Core.Rank(Core.ScanBags(), {})
    eq(ranked.food and ranked.food[1].id, 19301, "biscuit counts as food")
    eq(ranked.drink and ranked.drink[1].id, 19301, "biscuit counts as drink")

    -- Well Fed drink is skipped like food.
    W.instant[1645] = { 0, 5 }; W.spells[1645] = 45
    W.descs[45] = "Restores 1992 mana over 30 sec. Must remain seated while drinking. If you spend at least 10 seconds drinking you will become well fed and gain 8 Spirit."
    bag({ { 1645 }, { 1708 } })
    eq(body(mp), "#showtooltip\n/use [nocombat] item:1708", "Well Fed drink skipped")

    -- Non-English tooltip: no parse, Data.lua amount is trusted.
    W.instant[8932] = { 0, 5 }; W.spells[8932] = 46
    W.descs[46] = "Stellt im Verlauf von 27 Sek. 2148 Gesundheit wieder her."
    bag({ { 8932 } })
    ranked = Core.Rank(Core.ScanBags(), {})
    eq(ranked.food and ranked.food[1].amount, 2148, "non-English tooltip falls back to Data.lua")

    -- Known food whose tooltip never loads is used after the 30 s give-up.
    W.instant[8957] = { 0, 5 }; W.spells[8957] = 47
    bag({ { 8957 } })
    local _, again = Core.Rank(Core.ScanBags(), {})
    eq(again, true, "known food waits for tooltip")
    W.now = W.now + 31
    ranked, again = Core.Rank(Core.ScanBags(), {})
    eq(again, false, "stops waiting after 30 s")
    eq(ranked.food and ranked.food[1].id, 8957, "then trusts Data.lua")
end

---------------------------------------------------------------------------
-- Event / macro layer tests
---------------------------------------------------------------------------

do
    fire("ADDON_LOADED", "Larder")
    bag({ { 8950, 3 }, { 13446 }, { 19013 }, { 8079, 10 } })
    fire("PLAYER_ENTERING_WORLD")
    advance(2)
    eq(#W.macros, 0, "no macros created before macro data is loaded")
    fire("UPDATE_MACROS")
    advance(1)
    eq(#W.macros, 3, "three macros created on login")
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
    eq(W.combatAttempts, 0, "no macro API calls in combat")
    W.combat = false
    fire("PLAYER_REGEN_ENABLED"); advance(1)
    eq(W.macros[GetMacroIndexByName("Larder HP")].body,
        "#showtooltip\n/castsequence [combat] reset=combat item:19013, item:13446, item:13446, item:13446, item:13446\n/use [nocombat] item:4540",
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
    fire("BAG_UPDATE_COOLDOWN"); advance(3)
    eq(W.macros[GetMacroIndexByName("Larder HP")].body,
        "#showtooltip\n/use [combat] item:13446\n/use [nocombat] item:4541", "stone dropped while on cooldown")
    advance(125)
    eq(W.macros[GetMacroIndexByName("Larder HP")].body,
        "#showtooltip\n/castsequence [combat] reset=combat item:19013, item:13446, item:13446, item:13446, item:13446\n/use [nocombat] item:4541",
        "stone re-added when cooldown ends")

    -- Slash commands
    SlashCmdList.LARDER("order potion"); advance(1)
    eq(W.macros[GetMacroIndexByName("Larder HP")].body,
        "#showtooltip\n/castsequence [combat] reset=combat item:13446, item:19013, item:13446, item:13446, item:13446\n/use [nocombat] item:4541",
        "/larder order potion")
    SlashCmdList.LARDER("off")
    bag({})
    fire("BAG_UPDATE_DELAYED"); advance(1)
    check(W.macros[GetMacroIndexByName("Larder HP")].body:find("4541"), "/larder off stops updates")
    SlashCmdList.LARDER("rebuild")
    check(W.printed[#W.printed]:find("/larder on"), "rebuild while off explains")
    SlashCmdList.LARDER("status")
    SlashCmdList.LARDER("help")

    -- Macro window open: updates wait for it to close.
    SlashCmdList.LARDER("on"); advance(1)
    bag({ { 8950 } })
    MacroFrame.shown = true
    local edits = W.editCount
    fire("BAG_UPDATE_DELAYED"); advance(1)
    eq(W.editCount, edits, "no edits while macro window is open")
    MacroFrame.shown = false
    MacroFrame.onHide(); advance(1)
    eq(W.macros[GetMacroIndexByName("Larder HP")].body, "#showtooltip\n/use [nocombat] item:8950",
        "update applied when macro window closes")
end

do -- full character macro slots fall back to account
    resetWorld()
    for i = 1, 18 do table.insert(W.macros, { name = "m" .. i, body = "", perCharacter = true }) end
    LarderCharDB = nil
    ns = {}
    for _, file in ipairs(FILES) do
        assert(loadfile(file))("Larder", ns)
    end
    frame = ns.frame
    fire("ADDON_LOADED", "Larder")
    fire("PLAYER_ENTERING_WORLD"); fire("UPDATE_MACROS"); advance(2)
    eq(W.macros[GetMacroIndexByName("Larder HP")].perCharacter, false, "falls back to account macro")
end

local function reload()
    LarderCharDB = nil
    ns = {}
    for _, file in ipairs(FILES) do
        assert(loadfile(file))("Larder", ns)
    end
    frame = ns.frame
    fire("ADDON_LOADED", "Larder")
end

do -- both macro pools full: one warning, nothing created
    resetWorld()
    for i = 1, 18 do table.insert(W.macros, { name = "c" .. i, body = "", perCharacter = true }) end
    for i = 1, 120 do table.insert(W.macros, { name = "a" .. i, body = "", perCharacter = false }) end
    reload()
    fire("PLAYER_ENTERING_WORLD"); fire("UPDATE_MACROS"); advance(2)
    eq(GetMacroIndexByName("Larder HP"), 0, "nothing created when full")
    local warnings = 0
    for _, line in ipairs(W.printed) do if line:find("slots are full") then warnings = warnings + 1 end end
    eq(warnings, 1, "full warning shown once")
end

do -- no-mana class gets no MP macro; level-up uses the new level
    resetWorld()
    W.mana = 0
    W.level = 44; W.minLevel[13446] = 45
    bag({ { 13446 }, { 8079 } })
    reload()
    fire("PLAYER_ENTERING_WORLD"); advance(6)
    eq(GetMacroIndexByName("Larder MP"), 0, "no MP macro without mana")
    eq(W.macros[GetMacroIndexByName("Larder HP")].body,
        '#showtooltip\n/run print("Larder: no food, healthstones, healing potions or bandages in your bags.")', "potion above level")
    local before = #W.printed
    SlashCmdList.LARDER("status")
    local found = false
    for i = before + 1, #W.printed do
        if W.printed[i]:find("Larder MP: not used on this character") then found = true end
    end
    check(found, "status works without an MP macro")
    fire("PLAYER_LEVEL_UP", 45); advance(1)
    eq(LarderCharDB.level, nil, "level override not saved")
    eq(W.macros[GetMacroIndexByName("Larder HP")].body, "#showtooltip\n/use [combat] item:13446", "level-up applies new level")
end

do -- combat: stone cooldown timer firing mid-combat defers, applied after
    resetWorld()
    bag({ { 19013 }, { 13446 } })
    W.cooldowns[19013] = { W.now, 10 }
    reload()
    fire("PLAYER_ENTERING_WORLD"); advance(6)
    eq(W.macros[GetMacroIndexByName("Larder HP")].body, "#showtooltip\n/use [combat] item:13446", "stone left out")
    W.combat = true
    advance(20)
    eq(W.macros[GetMacroIndexByName("Larder HP")].body, "#showtooltip\n/use [combat] item:13446", "no edit in combat")
    W.combat = false
    fire("PLAYER_REGEN_ENABLED"); advance(1)
    check(W.macros[GetMacroIndexByName("Larder HP")].body:find("19013"), "stone added after combat")
end

do -- levelling: XP food in the macro, tip once, Well Fed aura flips it
    resetWorld()
    W.level = 30
    W.instant[4594] = { 0, 5 }; W.spells[4594] = 40
    W.instant[8953] = { 0, 5 }; W.spells[8953] = 42
    W.descs[40] = "Restores 841 health over 27 sec. Must remain seated while eating. If you spend at least 10 sec eating, you will become well fed and gain 12 Fishing Skill for 15 min. Additionally, experience gained from kills is increased by 5%."
    W.descs[42] = "Restores 2148 health over 27 sec. Must remain seated while eating."
    bag({ { 4594 }, { 8953 } })
    reload()
    fire("PLAYER_ENTERING_WORLD"); fire("UPDATE_MACROS"); advance(1)
    eq(W.macros[GetMacroIndexByName("Larder HP")].body, "#showtooltip\n/use [nocombat] item:4594", "macro eats XP food")
    local tips = 0
    for _, line in ipairs(W.printed) do if line:find("bonus%-XP") then tips = tips + 1 end end
    eq(tips, 1, "XP tip shown")
    W.wellFed = true
    fire("UNIT_AURA", "player"); advance(1)
    eq(W.macros[GetMacroIndexByName("Larder HP")].body, "#showtooltip\n/use [nocombat] item:8953", "Well Fed: plain food")
    local edits = W.editCount
    fire("UNIT_AURA", "player"); fire("UNIT_AURA", "target"); advance(1)
    eq(W.editCount, edits, "unrelated aura changes do nothing")
    W.wellFed = false
    fire("UNIT_AURA", "player"); advance(1)
    tips = 0
    for _, line in ipairs(W.printed) do if line:find("bonus%-XP") then tips = tips + 1 end end
    eq(tips, 1, "tip only once per session")
    eq(frame.events.UNIT_AURA, "player", "UNIT_AURA registered for the player only")

    -- A German client: Well Fed is "Satt" and still flips the food choice.
    W.spellNames[19705], W.wellFedName = "Satt", "Satt"
    W.wellFed = true
    fire("UNIT_AURA", "player"); advance(1)
    eq(W.macros[GetMacroIndexByName("Larder HP")].body, "#showtooltip\n/use [nocombat] item:8953", "German Well Fed: plain food")
    W.wellFed = false
    fire("UNIT_AURA", "player"); advance(1)
    eq(W.macros[GetMacroIndexByName("Larder HP")].body, "#showtooltip\n/use [nocombat] item:4594", "German, no buff: XP food")
    W.spellNames[19705], W.wellFedName = nil, "Well Fed"
    for k in pairs(ns.Core.auraNames) do ns.Core.auraNames[k] = nil end

    -- Aura change in combat waits for combat to end.
    W.combat = true; W.wellFed = true
    fire("UNIT_AURA", "player"); advance(1)
    eq(W.macros[GetMacroIndexByName("Larder HP")].body, "#showtooltip\n/use [nocombat] item:4594", "no change in combat")
    W.combat = false
    fire("PLAYER_REGEN_ENABLED"); advance(1)
    eq(W.macros[GetMacroIndexByName("Larder HP")].body, "#showtooltip\n/use [nocombat] item:8953", "applied after combat")
    W.wellFed = false
    fire("UNIT_AURA", "player"); advance(1)

    -- Secret auras: never read in combat, and a refused read changes nothing.
    W.auraReads = 0; W.combat = true; W.wellFed = true
    fire("UNIT_AURA", "player"); advance(1)
    eq(W.auraReads, 0, "auras are not read in combat")
    W.combat = false; W.secretAuras = true
    fire("PLAYER_REGEN_ENABLED"); advance(1)
    fire("UNIT_AURA", "player"); advance(1)
    eq(W.macros[GetMacroIndexByName("Larder HP")].body, "#showtooltip\n/use [nocombat] item:4594", "secret auras: last known state kept")
    W.secretAuras = false
    advance(11)
    eq(W.macros[GetMacroIndexByName("Larder HP")].body, "#showtooltip\n/use [nocombat] item:8953", "readable again: rechecked without an aura event")
    C_Secrets = { ShouldAurasBeSecret = function() return true end }
    W.wellFed = false; W.auraReads = 0
    fire("UNIT_AURA", "player"); advance(1)
    eq(W.auraReads, 0, "C_Secrets says secret: no reads")
    eq(W.macros[GetMacroIndexByName("Larder HP")].body, "#showtooltip\n/use [nocombat] item:8953", "C_Secrets: last known state kept")
    C_Secrets = nil
    W.wellFed = true
    _G.issecretvalue = function(v) return v == "Power Word: Fortitude" end
    W.wellFed = false
    fire("UNIT_AURA", "player"); advance(1)
    eq(W.macros[GetMacroIndexByName("Larder HP")].body, "#showtooltip\n/use [nocombat] item:8953", "secret values: last known state kept")
    _G.issecretvalue = nil
    fire("UNIT_AURA", "player"); advance(1)
    eq(W.macros[GetMacroIndexByName("Larder HP")].body, "#showtooltip\n/use [nocombat] item:4594", "and updated once readable")

    -- /larder xpfood off|on
    SlashCmdList.LARDER("xpfood off"); advance(1)
    eq(W.macros[GetMacroIndexByName("Larder HP")].body, "#showtooltip\n/use [nocombat] item:8953", "xpfood off")
    SlashCmdList.LARDER("xpfood on"); advance(1)
    eq(W.macros[GetMacroIndexByName("Larder HP")].body, "#showtooltip\n/use [nocombat] item:4594", "xpfood on")

    -- XP turned off at an XP vendor: not levelling.
    W.xpDisabled = true
    fire("BAG_UPDATE_DELAYED"); advance(1)
    eq(W.macros[GetMacroIndexByName("Larder HP")].body, "#showtooltip\n/use [nocombat] item:8953", "XP disabled: plain food")
    W.xpDisabled = false
    fire("BAG_UPDATE_DELAYED"); advance(1)

    -- Reaching level 60 (cap is 60 even though the client reports 80).
    fire("PLAYER_LEVEL_UP", 60); advance(1)
    eq(W.macros[GetMacroIndexByName("Larder HP")].body, "#showtooltip\n/use [nocombat] item:8953", "at 60: plain food")
end

do -- XP drink in the MP macro, with "drink" wording in the tip
    resetWorld()
    W.level = 30
    W.instant[900050] = { 0, 5 }; W.spells[900050] = 50; W.names[900050] = "Riverglade Tea"
    W.descs[50] = "Restores 1500 mana over 24 sec. Must remain seated while drinking. If you spend at least 10 sec drinking you will become well fed and experience gained from kills is increased by 5%."
    W.instant[1708] = { 0, 5 }; W.spells[1708] = 51
    W.descs[51] = "Restores 1344 mana over 27 sec. Must remain seated while drinking."
    bag({ { 900050 }, { 1708 } })
    reload()
    fire("PLAYER_ENTERING_WORLD"); fire("UPDATE_MACROS"); advance(1)
    eq(W.macros[GetMacroIndexByName("Larder MP")].body, "#showtooltip\n/use [nocombat] item:900050", "MP drinks XP drink")
    local found = false
    for _, line in ipairs(W.printed) do if line:find("Larder MP will drink Riverglade Tea") then found = true end end
    check(found, "tip says drink for MP")
end

do -- options window
    resetWorld()
    bag({ { 8950, 3 }, { 13446 }, { 8079, 10 } })
    reload()
    fire("PLAYER_ENTERING_WORLD"); fire("UPDATE_MACROS"); advance(2)

    SlashCmdList.LARDER("config")
    local f = ns.GetConfigFrame()
    check(f ~= nil, "config window built")
    eq(f:IsShown(), true, "config window shown")
    eq(UISpecialFrames[#UISpecialFrames], "LarderConfigFrame", "Esc closes the window")
    eq(#f.checks, 9, "nine toggles")
    eq(f.checks[1].IsOn(), true, "updates toggle reflects db")
    eq(f.checks[5].IsOn(), false, "order toggle reflects db")
    check(f.hp:GetText():find("Larder HP") and f.hp:GetText():find("8950"), "HP pick line shows resting food")
    check(f.mp:GetText():find("8079"), "MP pick line shows water")

    local function click(i)
        local cb = f.checks[i]
        cb.scripts.OnClick(cb)
    end

    -- Potion first: db changes and the macro is rebuilt.
    click(5)
    eq(LarderCharDB.order, "potion", "order toggle sets db.order")
    advance(1)
    eq(W.macros[GetMacroIndexByName("Larder HP")].body,
        "#showtooltip\n/use [combat] item:13446\n/use [nocombat] item:8950", "rebuild after toggle")

    click(4); eq(LarderCharDB.buffFood, true, "buff food toggle")
    click(2); eq(LarderCharDB.xpFood, false, "xp food toggle")
    click(9); eq(LarderCharDB.perCharacter, false, "per character toggle")

    -- Turning updates off stops rebuilds; Rebuild now after turning on works.
    click(1); eq(LarderCharDB.enabled, false, "updates toggle")
    bag({ { 4540 } })
    fire("BAG_UPDATE_DELAYED"); advance(1)
    check(W.macros[GetMacroIndexByName("Larder HP")].body:find("8950"), "no rebuild while off")
    click(1); eq(LarderCharDB.enabled, true, "updates back on")
    f.rebuild.scripts.OnClick(f.rebuild)
    eq(W.macros[GetMacroIndexByName("Larder HP")].body, "#showtooltip\n/use [nocombat] item:4540", "rebuild now")
    check(f.hp:GetText():find("4540"), "pick line refreshed after rebuild")

    -- Pick lines refresh after a rebuild triggered by bags.
    bag({ { 8950 } })
    fire("BAG_UPDATE_DELAYED"); advance(1)
    check(f.hp:GetText():find("8950"), "pick line refreshed on bag change")

    -- Combat: note shows a pending update.
    W.combat = true
    bag({ { 4540 } })
    fire("BAG_UPDATE_DELAYED"); advance(1)
    check(f.note:GetText():find("waiting"), "pending note shown")
    W.combat = false
    fire("PLAYER_REGEN_ENABLED"); advance(1)
    eq(f.note:GetText(), "", "pending note cleared")

    -- Rebuild clicked in combat explains it will happen afterwards.
    W.combat = true
    f.rebuild.scripts.OnClick(f.rebuild)
    check(W.printed[#W.printed]:find("will rebuild afterwards"), "rebuild in combat explains")
    -- Turning updates off while an update is owed clears the note.
    check(f.note:GetText():find("waiting"), "pending before turning off")
    click(1)
    eq(f.note:GetText(), "", "turning updates off clears the pending note")
    W.combat = false
    click(1)
    advance(1)

    -- Character-macro toggle explains how to move existing macros.
    click(9)
    check(W.printed[#W.printed]:find("Delete the existing Larder macros"), "per-character toggle explains")
    eq(f.word:GetText(), "larder", "wordmark in the header")
    eq(f.checks[1].label:GetText(), "Keep the macros updated automatically", "toggle label")
    -- Tabs: Settings shown first; About shows the version and other addons.
    eq(f.pages.settings:IsShown(), true, "settings tab shown first")
    f.tabs.about.scripts.OnClick(f.tabs.about)
    eq(f.pages.about:IsShown(), true, "about tab opens")
    eq(f.pages.settings:IsShown(), false, "settings tab hidden")
    eq(f.version:GetText(), "v0.1.0", "about shows the version from the TOC")
    eq(f.others[1].title:GetText(), "RaidSage Bridge", "about lists RaidSage Bridge")
    eq(f.others[1].state:GetText(), "not installed", "and whether it is installed")
    f.tabs.settings.scripts.OnClick(f.tabs.settings)

    SlashCmdList.LARDER("config")
    eq(f:IsShown(), false, "second /larder config closes it")
    SlashCmdList.LARDER("config")
    eq(f:IsShown(), true, "and opens it again")
end

do -- icon: always the "?" so #showtooltip can follow [combat]
    resetWorld()
    bag({ { 8950 }, { 13446 } })
    -- A macro saved by an older version with the food's picture frozen in,
    -- and the same body Larder would write now.
    table.insert(W.macros, { name = "Larder HP", icon = 133950, perCharacter = true,
        body = "#showtooltip\n/use [combat] item:13446\n/use [nocombat] item:8950" })
    reload()
    fire("PLAYER_ENTERING_WORLD"); fire("UPDATE_MACROS"); advance(1)
    eq(W.macros[1].icon, 134400, "frozen icon repaired on first update")
    eq(W.macros[1].body, "#showtooltip\n/use [combat] item:13446\n/use [nocombat] item:8950", "body unchanged by repair")
    local edits = W.editCount
    fire("BAG_UPDATE_DELAYED"); advance(1)
    eq(W.editCount, edits, "no further writes once repaired")
    bag({ { 4540 }, { 13446 } })
    fire("BAG_UPDATE_DELAYED"); advance(1)
    eq(W.macros[1].icon, 134400, "edits keep the ? icon")
    eq(W.macros[GetMacroIndexByName("Larder MP")].icon, 134400, "created macros use the ? icon")
end

---------------------------------------------------------------------------
-- Buff food: parsing, spec weights, Larder Buff macro, XP reminder
---------------------------------------------------------------------------

local SAGEFISH = "Restores 234 health over 21 sec. Must remain seated while eating. If you spend at least 10 sec eating, you will become well fed and gain 4 Spell Damage for 15 min. Additionally, experience gained from kills is increased by 5%."
local WOLF = "Restores 58 health over 18 sec. Must remain seated while eating. If you spend at least 10 sec eating, you will become well fed and gain 1 Agility for 15 min. Additionally, experience gained from kills is increased by 5%."
local COD = "Restores 841 health over 27 sec. Must remain seated while eating. If you spend at least 10 sec eating, you will become well fed and gain 12 Fishing Skill for 15 min. Additionally, experience gained from kills is increased by 5%."

local function setupBuffFood()
    W.instant[21072] = { 0, 5 }; W.spells[21072] = 60; W.descs[60] = SAGEFISH; W.names[21072] = "Smoked Sagefish"
    W.instant[2680] = { 0, 5 }; W.spells[2680] = 61; W.descs[61] = WOLF; W.names[2680] = "Spiced Wolf Meat"
    W.instant[4594] = { 0, 5 }; W.spells[4594] = 62; W.descs[62] = COD; W.names[4594] = "Rockscale Cod"
end

do -- tooltip parsing (exact WoW Forever texts)
    local B = ns.Buff
    local function parsed(text)
        local t = B.Parse(text:lower())
        local keys = {}
        for k, v in pairs(t) do table.insert(keys, k .. "=" .. v) end
        table.sort(keys)
        return table.concat(keys, ",")
    end
    eq(parsed(SAGEFISH), "sp=4,xp=5", "Smoked Sagefish: spell damage and XP")
    eq(parsed(WOLF), "agi=1,xp=5", "Spiced Wolf Meat: agility and XP")
    eq(parsed(COD), "xp=5", "Rockscale Cod: fishing is not a weighted stat")
    eq(parsed("you will become well fed and gain 12 Stamina and Spirit for 15 min."), "spi=12,sta=12", "stamina and spirit")
    eq(parsed("you will become well fed and restore 8 mana every 5 seconds for 15 min."), "mp5=8", "mana per 5")
    eq(parsed("well fed: increases spell damage done by up to 22 for 10 min."), "sp=22", "classic spell damage wording")
    eq(parsed("restores 100 health. no buff."), "", "plain food has no stats")
    eq(parsed("well fed: increases stamina and spirit by 12 for 15 min."), "spi=12,sta=12", "stamina and spirit by N")
    eq(parsed("well fed: increases stamina by 10 and spirit by 6 for 15 min."), "spi=6,sta=10", "two stats, two amounts")
    eq(parsed("you will become well fed and gain 10 agility and 6 spirit."), "agi=10,spi=6", "number-first pairs")
    eq(B.Describe({ sp = 4, xp = 5 }), "+4 Spell, +5% XP", "describe")
end

do -- per-spec choice between XP buff foods
    resetWorld()
    setupBuffFood()
    local function pick(specKey, level, overrides)
        W.level = level or 30
        local leveling = W.level < 60
        local best = Core.PickBuff(Core.ScanBags(), { leveling = leveling, xpFood = true,
            weights = ns.Buff.Weights(specKey, overrides) })
        return best and best.id
    end
    bag({ { 2680, 5 }, { 21072, 5 }, { 4594, 5 } })
    eq(pick("PRIEST:shadow"), 21072, "shadow priest levelling: Sagefish")
    eq(pick("ROGUE:combat"), 2680, "rogue levelling: Wolf Meat")
    eq(pick("PRIEST:shadow", 30, { ["PRIEST:shadow"] = { agi = 10 } }), 2680, "player weights override defaults")
    bag({ { 4594, 5 } })
    eq(pick("WARRIOR:arms"), 4594, "warrior with only Cod: XP still counts")
    eq(pick("WARRIOR:arms", 60), nil, "at the cap, no-stat Cod is not buff food")
    bag({ { 2680, 5 }, { 21072, 5 } })
    eq(pick("PRIEST:shadow", 60), 21072, "at the cap: still by stats")
    eq(Core.BuffBody({ id = 21072 }), "#showtooltip\n/use [nocombat] item:21072", "buff macro body")
    W.level = 60
end

do -- HP macro: between XP foods, the spec's stats win over heal amount
    resetWorld()
    setupBuffFood()
    W.instant[3729] = { 0, 5 }; W.spells[3729] = 63; W.names[3729] = "Soothing Turtle Bisque"
    W.descs[63] = "Restores 552 health over 21 sec. Must remain seated while eating. If you spend at least 10 sec eating, you will become well fed and gain 5 Stamina for 15 min. Additionally, experience gained from kills is increased by 5%."
    W.level = 30
    bag({ { 4594, 5 }, { 3729, 5 } })
    local settings = { leveling = true, weights = ns.Buff.Weights("PRIEST:shadow") }
    local _, chosen = Core.BuildBody(hp, Core.Rank(Core.ScanBags(), settings), settings, W.now)
    eq(chosen.rest, 3729, "Stamina XP food beats Rockscale Cod's Fishing for a shadow priest")
    eq(chosen.restXp, true, "still flagged as the XP pick")
    settings.xpBySpec = false
    _, chosen = Core.BuildBody(hp, Core.Rank(Core.ScanBags(), settings), settings, W.now)
    eq(chosen.rest, 4594, "xpchoice health: the XP food that heals most")
    W.level = 60
end

do -- bandages: Larder HP's last resort
    resetWorld()
    local function build(settings)
        return Core.BuildBody(hp, Core.Rank(Core.ScanBags(), settings), settings, W.now)
    end
    W.instant[8953] = { 0, 5 }; W.spells[8953] = 42
    W.descs[42] = "Restores 2148 health over 27 sec. Must remain seated while eating."
    bag({ { 8953, 5 }, { 1251, 10 }, { 6450, 3 } })
    local body, chosen = build({ firstAid = 150 })
    eq(chosen.rest, 8953, "food still wins out of combat")
    eq(body, "#showtooltip\n/use [combat,@player] item:6450\n/use [nocombat] item:8953", "no stone or potion: best bandage in combat")
    bag({ { 5512 }, { 118, 2 }, { 1251, 10 } })
    body = build({ firstAid = 150 })
    eq(body, "#showtooltip\n/use [combat,mod:shift,@player] item:1251\n/castsequence [combat,nomod:shift] reset=combat item:5512, item:118, item:118, item:118, item:118\n/use [nocombat,@player] item:1251",
        "stone and potion in combat, shift-click bandages; bandage out of combat when there's no food")
    bag({ { 118, 2 }, { 1251, 10 } })
    body, chosen = build({ firstAid = 150 })
    eq(body, "#showtooltip\n/use [combat,mod:shift,@player] item:1251\n/use [combat,nomod:shift] item:118\n/use [nocombat,@player] item:1251",
        "potion only: shift-click bandages")
    eq(chosen.shiftBandage, 1251, "status knows the shift-click bandage")
    body = build({ firstAid = 150, bandage = false })
    eq(body, "#showtooltip\n/use [combat] item:118", "bandage off: no shift line")
    bag({ { 1251, 10 }, { 6450, 3 } })
    body, chosen = build({ firstAid = 50 })
    eq(chosen.bandage, 1251, "Silk Bandage needs First Aid 100: Linen instead")
    eq(body, "#showtooltip\n/use [combat,@player] item:1251\n/use [nocombat,@player] item:1251", "bandage both ways when it's all you have")
    W.unusable[1251] = true; W.unusable[6450] = true
    body = build({})
    eq(body:find("item:", 1, true), nil, "no First Aid (client says unusable): no bandage")
    W.unusable[1251] = nil; W.unusable[6450] = nil
    body = build({ firstAid = 150, bandage = false })
    eq(body:find("item:", 1, true), nil, "/larder bandage off")
    _, chosen = build({})
    eq(chosen.bandage, 6450, "skill unknown to the client: trust IsUsableItem")

    -- First Aid skill from the client.
    GetNumSkillLines = function() return 2 end
    GetSkillLineInfo = function(i)
        if i == 1 then return "Secondary Skills", true end
        return "First Aid", false, nil, 120
    end
    eq(Core.FirstAidSkill(), 120, "classic skill lines")
    GetSkillLineInfo = function() return "Cooking", false, nil, 50 end
    eq(Core.FirstAidSkill(), nil, "First Aid not listed: unknown, IsUsableItem decides")
    GetNumSkillLines, GetSkillLineInfo = nil, nil
    GetProfessions = function() return nil, nil, nil, nil, nil, 7 end
    GetProfessionInfo = function(i) if i == 7 then return "First Aid", 0, 225, 300, 0, 0, 129 end end
    eq(Core.FirstAidSkill(), 225, "profession API")
    GetProfessions, GetProfessionInfo = nil, nil
    eq(Core.FirstAidSkill(), nil, "no API: unknown")
end

do -- spec detection
    local B = ns.Buff
    W.level = 30
    W.spec = 3; W.specNames = { [3] = "Shadow" }
    eq(B.DetectSpec("PRIEST"), "shadow", "specialization API")
    W.spec = nil
    W.talentTabs = { { "Discipline", 2 }, { "Holy", 0 }, { "Shadow", 14 } }
    eq(B.DetectSpec("PRIEST"), "shadow", "classic talent tabs: most points")
    W.talentTabs = { { "Arms", 2 }, { "Fury", 1 }, { "Protection", 0 } }
    eq(B.DetectSpec("WARRIOR"), "arms", "under 5 points: class default")
    W.talentTabs = { { "Assassination", 10 }, { "Outlaw", 10 }, { "Subtlety", 0 } }
    eq(B.DetectSpec("ROGUE"), "combat", "tie: class default")
    W.talentTabs = { { "Balance", 0 }, { "Feral Combat", 20 }, { "Restoration", 0 } }
    eq(B.DetectSpec("DRUID"), "feral", "feral combat tab")
    W.talentTabs = nil
    W.level = 60
end

do -- Larder Buff macro, slash commands and settings
    resetWorld()
    setupBuffFood()
    W.level = 30
    W.spec = 3; W.specNames = { [3] = "Shadow" }
    bag({ { 2680, 5 }, { 21072, 5 }, { 4594, 5 }, { 8950, 5 } })
    reload()
    fire("PLAYER_ENTERING_WORLD"); fire("UPDATE_MACROS"); advance(2)
    local function buffBody() return W.macros[GetMacroIndexByName("Larder Buff")].body end
    eq(buffBody(), "#showtooltip\n/use [nocombat] item:21072", "Larder Buff on Sagefish for shadow")

    SlashCmdList.LARDER("spec discipline"); advance(1)
    eq(LarderCharDB.spec, "discipline", "spec set")
    SlashCmdList.LARDER("spec warrior")
    eq(LarderCharDB.spec, "discipline", "invalid spec rejected")
    check(W.printed[#W.printed]:find("discipline, holy, shadow"), "invalid spec lists choices")
    SlashCmdList.LARDER("spec auto"); advance(1)

    SlashCmdList.LARDER("weight agi 5"); advance(1)
    eq(LarderCharDB.weights["PRIEST:shadow"].agi, 5, "weight stored for the active spec")
    eq(buffBody(), "#showtooltip\n/use [nocombat] item:2680", "edited weight changes the pick")
    SlashCmdList.LARDER("weight agi default"); advance(1)
    eq(LarderCharDB.weights["PRIEST:shadow"], nil, "default removes the edit")
    eq(buffBody(), "#showtooltip\n/use [nocombat] item:21072", "back to the default pick")
    SlashCmdList.LARDER("weight luck 3")
    check(W.printed[#W.printed]:find("Usage: /larder weight"), "unknown stat explains usage")
    SlashCmdList.LARDER("weights")
    check(W.printed[#W.printed]:find("Shadow %(detected%)") and W.printed[#W.printed]:find("sp 1"), "weights listed")
    SlashCmdList.LARDER("status")

    -- Config window: spec button and weight boxes.
    SlashCmdList.LARDER("config")
    local f = ns.GetConfigFrame()
    eq(f.spec.label:GetText(), "Shadow (auto)", "spec button shows detected spec")
    eq(f.weights.sp:GetText(), "1", "weight box shows default")
    check(f.buff:GetText():find("21072") and f.buff:GetText():find("Spell"), "buff pick line")
    f.weights.agi:SetText("5")
    f.weights.agi.scripts.OnEnterPressed(f.weights.agi); advance(1)
    eq(LarderCharDB.weights["PRIEST:shadow"].agi, 5, "weight edited in the window")
    eq(buffBody(), "#showtooltip\n/use [nocombat] item:2680", "window edit rebuilds the macro")
    f.weights.agi:SetText("abc")
    f.weights.agi.scripts.OnEnterPressed(f.weights.agi)
    eq(LarderCharDB.weights["PRIEST:shadow"].agi, 5, "invalid input ignored")
    eq(f.weights.agi:GetText(), "5", "box restored after invalid input")
    f.reset.scripts.OnClick(f.reset); advance(1)
    eq(LarderCharDB.weights["PRIEST:shadow"], nil, "Defaults button resets the spec")
    f.spec.scripts.OnClick(f.spec)
    eq(LarderCharDB.spec, "discipline", "spec button cycles from auto to the first spec")
    eq(f.spec.label:GetText(), "Discipline", "spec button label")
    f.spec.scripts.OnClick(f.spec); f.spec.scripts.OnClick(f.spec); f.spec.scripts.OnClick(f.spec)
    eq(LarderCharDB.spec, "auto", "and back to auto")
    SlashCmdList.LARDER("config")

    -- Turning the buff macro off stops writing it.
    SlashCmdList.LARDER("buffmacro off"); advance(1)
    bag({ { 2680, 5 }, { 8950, 5 } })
    fire("BAG_UPDATE_DELAYED"); advance(1)
    eq(buffBody(), "#showtooltip\n/use [nocombat] item:21072", "buff macro left alone when off")
    W.level = 60
end

do -- missing-XP-buff reminder
    resetWorld()
    setupBuffFood()
    W.level = 30
    bag({ { 21072, 5 } })
    reload()
    fire("PLAYER_ENTERING_WORLD"); fire("UPDATE_MACROS"); advance(2)
    local r = ns.GetReminderFrame()
    check(r and r:IsShown(), "shown while levelling outside a city without an XP buff")
    eq(r.icon.texture, 1000000 + 21072, "shows the buff food it would eat")

    W.resting = true; ns.RefreshReminder()
    eq(r:IsShown(), false, "hidden in a city or inn")
    SlashCmdList.LARDER("status")
    local said = false
    for _, line in ipairs(W.printed) do if line:find("reminder: hidden, resting") then said = true end end
    check(said, "status says why the reminder is hidden")
    -- Sleeping bag: Well-Rested turns resting on outside towns too.
    W.wellRested = true
    ns.RefreshReminder()
    eq(r:IsShown(), true, "Well-Rested in the wild: resting is ignored")
    W.mapID = 84; ns.RefreshReminder()
    eq(r:IsShown(), false, "Well-Rested in Stormwind: hidden")
    W.mapID = nil; W.zone = "Orgrimmar"; ns.RefreshReminder()
    eq(r:IsShown(), false, "Well-Rested in a capital by zone name: hidden")
    W.zone = nil; W.wellRested = false
    W.resting = false; W.dead = true; ns.RefreshReminder()
    eq(r:IsShown(), false, "hidden while dead")
    W.dead = false
    W.taxi = true; ns.RefreshReminder()
    eq(r:IsShown(), false, "hidden on a flight path")
    W.taxi = false; ns.RefreshReminder()
    eq(r:IsShown(), true, "back after landing")
    W.wellFed = true; W.wellFedSpell = 70; W.descs[70] = "Spell damage increased by 4. Experience gained from kills increased by 5%."
    ns.RefreshReminder()
    eq(r:IsShown(), false, "hidden with an XP Well Fed buff")
    W.descs[70] = "Stamina increased by 5."
    ns.RefreshReminder()
    eq(r:IsShown(), false, "Forever: Well Fed text lists only the stat, still counts")
    W.descs[70] = nil
    ns.RefreshReminder()
    eq(r:IsShown(), false, "buff text not loaded yet: still counts")
    -- A German client: the buff is "Satt", found by its spell ID's name.
    W.spellNames[19705], W.wellFedName = "Satt", "Satt"
    ns.RefreshReminder()
    eq(r:IsShown(), false, "German client: Well Fed found by spell ID")
    eq(ns.Core.AuraName("wellFed"), "Satt", "the client's own name is used")
    W.wellFed = false; ns.RefreshReminder()
    eq(r:IsShown(), true, "German client: shows again without the buff")
    W.wellFed = true
    W.spellNames[19705], W.wellFedName = nil, "Well Fed"
    for k in pairs(ns.Core.auraNames) do ns.Core.auraNames[k] = nil end
    -- No spell name yet: English, not cached, so a name arriving later wins.
    eq(ns.Core.AuraName("wellFed"), "Well Fed", "English fallback while the spell name is unknown")
    W.spellNames[19705] = "Rassasié"
    eq(ns.Core.AuraName("wellFed"), "Rassasié", "a name arriving later is used")
    W.spellNames[19705] = nil
    for k in pairs(ns.Core.auraNames) do ns.Core.auraNames[k] = nil end
    local getName = C_Spell.GetSpellName
    C_Spell.GetSpellName = nil
    eq(ns.Core.AuraName("wellFed"), "Well Fed", "English when the API is missing")
    C_Spell.GetSpellName = getName
    W.wellFed = false; ns.RefreshReminder()
    W.combat = true; W.wellFed = true; ns.RefreshReminder()
    eq(r:IsShown(), true, "kept as it is in combat")
    W.combat = false; W.wellFed = false
    W.secretAuras = true; ns.RefreshReminder()
    eq(r:IsShown(), false, "secret auras: reminder hidden, no error")
    local said2 = false
    SlashCmdList.LARDER("status")
    for _, line in ipairs(W.printed) do if line:find("can't be read right now", 1, true) then said2 = true end end
    check(said2, "status explains unreadable buffs")
    W.secretAuras = false; ns.RefreshReminder()
    eq(r:IsShown(), true, "back once readable")
    SlashCmdList.LARDER("xpreminder off")
    eq(r:IsShown(), false, "turned off with /larder xpreminder off")
    SlashCmdList.LARDER("xpreminder on")
    eq(r:IsShown(), true, "and back on")
    -- Size: slash command, mouse wheel, limits, position kept.
    SlashCmdList.LARDER("xpreminder size 150")
    eq(r.scale, 1.5, "size 150%")
    eq(LarderCharDB.reminderScale, 1.5, "size saved")
    SlashCmdList.LARDER("xpreminder size 900")
    eq(r.scale, 3, "capped at 300%")
    eq(r.scripts.OnMouseWheel, nil, "mouse wheel does not resize it")
    SlashCmdList.LARDER("xpreminder size 100")
    eq(LarderCharDB.reminderScale, nil, "100% clears the setting")
    r.scripts.OnDragStop(r)
    ns.SetReminderScale(2)
    eq(r.point[4] * r.scale, 500, "centre stays put when resized (x)")
    eq(r.point[5] * r.scale, 700, "centre stays put when resized (y)")
    SlashCmdList.LARDER("xpreminder size big")
    check(W.printed[#W.printed]:find("Usage: /larder xpreminder size"), "bad size explains usage")
    SlashCmdList.LARDER("config")
    local cf = ns.GetConfigFrame()
    eq(cf.size:GetText(), "200%", "options window shows the size")
    cf.sizeDown.scripts.OnClick(cf.sizeDown)
    eq(r.scale, 1.9, "minus button shrinks it")
    eq(cf.size:GetText(), "190%", "label follows")
    SlashCmdList.LARDER("config")
    W.level = 60; ns.RefreshReminder()
    eq(r:IsShown(), false, "hidden at the level cap")
end

do -- the shared host's OnReady queue runs at login (font warm-up)
    resetWorld()
    reload()
    local ran = false
    ns.host:OnReady(function() ran = true end)
    check(not ran, "OnReady waits for login")
    fire("PLAYER_ENTERING_WORLD")
    check(ran, "the shared host runs queued OnReady callbacks at login")
end

do -- minimap button
    resetWorld()
    reload()
    fire("PLAYER_ENTERING_WORLD"); fire("UPDATE_MACROS"); advance(2)
    ns.RefreshMinimap() -- PLAYER_LOGIN
    local b = ns.GetMinimapButton()
    check(b and b:IsShown(), "minimap button shown by default")
    eq(b.icon.texture, "Interface\\AddOns\\Larder\\media\\logo", "uses the Larder icon")
    local x, y = b.point[4], b.point[5]
    check(math.abs(math.sqrt(x * x + y * y) - 75) < 0.01, "sits on the minimap edge")

    b.scripts.OnClick(b, "LeftButton")
    eq(ns.GetConfigFrame():IsShown(), true, "left-click opens the options")
    b.scripts.OnClick(b, "LeftButton")
    eq(ns.GetConfigFrame():IsShown(), false, "and closes them")
    local printed = #W.printed
    b.scripts.OnClick(b, "RightButton")
    check(#W.printed > printed, "right-click prints the status")

    -- Dragging moves it around the edge and saves the angle.
    b.scripts.OnDragStart(b)
    cursor[1], cursor[2] = 1000, 700 -- straight above the centre
    b.scripts.OnUpdate(b)
    b.scripts.OnDragStop(b)
    eq(LarderCharDB.minimap.angle, 90, "angle saved")
    check(math.abs(b.point[4]) < 0.01 and math.abs(b.point[5] - 75) < 0.01, "moved to the top")
    eq(b.scripts.OnUpdate, nil, "stops following the cursor")

    b.scripts.OnDragStart(b) -- hidden mid-drag
    SlashCmdList.LARDER("minimap off")
    eq(b:IsShown(), false, "/larder minimap off hides it")
    eq(LarderCharDB.minimap.hide, true, "hidden state saved")
    eq(b.scripts.OnUpdate, nil, "not following the cursor while hidden")
    SlashCmdList.LARDER("minimap on")
    eq(b:IsShown(), true, "/larder minimap on shows it")

    SlashCmdList.LARDER("config")
    local f = ns.GetConfigFrame()
    eq(f.checks[8].IsOn(), true, "options checkbox reflects it")
    f.checks[8].scripts.OnClick(f.checks[8])
    eq(b:IsShown(), false, "options checkbox hides it")
    f.checks[8].scripts.OnClick(f.checks[8])
    eq(b:IsShown(), true, "and shows it again")
    SlashCmdList.LARDER("minimap off")
    eq(f.checks[8].IsOn(), false, "slash command updates the open window")
    SlashCmdList.LARDER("minimap on")
    SlashCmdList.LARDER("config")
end

do -- R1.13: gear costs nothing, aura and spell-data events are filtered
    resetWorld()
    reload()
    fire("PLAYER_ENTERING_WORLD"); advance(2)
    -- Gear in the bags: never asked about usability, never cached, no rescans.
    W.instant[7001] = { 4, 0 } -- armour
    W.uncached[7001] = true    -- its item info not loaded yet
    bag({ { 4540, 5 }, { 7001, 1 } })
    local usableAsked = {}
    local realInfo = C_Item.GetItemInfo
    C_Item.GetItemInfo = function(id, ...) usableAsked[id] = true return realInfo(id, ...) end
    local ranked, retry = Core.Rank(Core.ScanBags(), {})
    C_Item.GetItemInfo = realInfo
    check(not usableAsked[7001], "gear never reaches the usable check")
    check(ranked.food and ranked.food[1] and ranked.food[1].id == 4540, "consumables still ranked")
    eq(retry, false, "uncached gear doesn't cause a rescan")
    eq(Core.fallbackCache[7001], nil, "gear is not cached")
    check(Core.Classify(7001) == Core.EMPTY, "gear classifies as the shared empty answer")
    check(not pcall(function() Core.EMPTY.food = 1 end), "the shared empty answer is read-only")

    -- The XP-buff check reads each spell's text once.
    local reads = 0
    local realDesc = C_Spell.GetSpellDescription
    C_Spell.GetSpellDescription = function(id) reads = reads + 1 return realDesc(id) end
    W.level = 20
    W.descs[1243] = "Increases Stamina."
    ns.FindXpBuff(); ns.FindXpBuff(); ns.FindXpBuff()
    eq(reads, 1, "a buff's text is read once per session")
    -- A buff whose text hasn't loaded: only its own data event matters.
    ns.xpSpells[1243] = nil
    W.descs[1243] = nil
    ns.FindXpBuff()
    check(ns.xpPending[1243], "waiting for the buff's text")
    C_Spell.GetSpellDescription = realDesc
    local indicator
    for _, f in ipairs(W.frames) do
        if f ~= frame and f.events.SPELL_DATA_LOAD_RESULT and f.events.PLAYER_UPDATE_RESTING then indicator = f end
    end
    check(indicator ~= nil, "found the reminder's event frame")
    local timers = #W.timers
    for id = 1, 50 do indicator.onEvent(indicator, "SPELL_DATA_LOAD_RESULT", 5000 + id, true) end
    eq(#W.timers, timers, "unrelated spell data loads are ignored")
    indicator.onEvent(indicator, "SPELL_DATA_LOAD_RESULT", 1243, true)
    eq(#W.timers, timers + 1, "the awaited spell's data load refreshes the reminder")
    check(not ns.xpPending[1243], "no longer waiting")
    advance(1)

    -- UNIT_AURA: duration and stack refreshes are ignored by both files.
    timers = #W.timers
    indicator.onEvent(indicator, "UNIT_AURA", "player", { updatedAuraInstanceIDs = { 7 } })
    eq(#W.timers, timers, "reminder: a refreshed aura is ignored")
    indicator.onEvent(indicator, "UNIT_AURA", "player", { addedAuras = { {} } })
    eq(#W.timers, timers + 1, "reminder: an added aura refreshes")
    advance(1)
    W.auraReads = 0
    fire("UNIT_AURA", "player", { updatedAuraInstanceIDs = { 7 } })
    eq(W.auraReads, 0, "Larder: a refreshed aura reads nothing")
    fire("UNIT_AURA", "player", { removedAuraInstanceIDs = { 7 } })
    check(W.auraReads > 0, "Larder: a removed aura is checked")
    W.auraReads = 0
    fire("UNIT_AURA", "player", { isFullUpdate = true })
    check(W.auraReads > 0, "Larder: a full update is checked")
    W.auraReads = 0
    fire("UNIT_AURA", "player")
    check(W.auraReads > 0, "Larder: no update info is checked")
    W.level = 60
end

do -- R1.13 review: no refresh loop, end-to-end aura filtering, combat
    resetWorld()
    W.level = 30
    W.instant[4594] = { 0, 5 }; W.spells[4594] = 40
    W.instant[8953] = { 0, 5 }; W.spells[8953] = 42
    W.descs[40] = "Restores 841 health over 27 sec. Must remain seated while eating. If you spend at least 10 sec eating, you will become well fed and gain 12 Fishing Skill for 15 min. Additionally, experience gained from kills is increased by 5%."
    W.descs[42] = "Restores 2148 health over 27 sec. Must remain seated while eating."
    bag({ { 4594 }, { 8953 } })
    -- The client answers each spell-data request with its load result.
    local requests = {}
    C_Spell.RequestLoadSpellData = function(id)
        requests[#requests + 1] = id
        table.insert(W.timers, { at = W.now + 0.01, fn = function() if W.deliver then W.deliver("SPELL_DATA_LOAD_RESULT", id, W.loadOk ~= false) end end })
    end
    reload()
    -- fire() reaches Larder's frames; the reminder has its own, as in game.
    local indicator
    for _, f in ipairs(W.frames) do
        if f.events.SPELL_DATA_LOAD_RESULT and f.events.PLAYER_UPDATE_RESTING then indicator = f end
    end
    local larderFire = fire
    local function fire(event, ...)
        larderFire(event, ...)
        if indicator.events[event] then indicator.onEvent(indicator, event, ...) end
    end
    fire("PLAYER_ENTERING_WORLD"); fire("UPDATE_MACROS"); advance(1)
    W.deliver = fire
    local HP = function() return W.macros[GetMacroIndexByName("Larder HP")].body end
    eq(HP(), "#showtooltip\n/use [nocombat] item:4594", "starts on XP food")
    local r = ns.GetReminderFrame()

    -- A buff whose text never loads (load fails, or loads empty): asked for
    -- once, then counted as no XP; no endless refreshes.
    for _, ok in ipairs({ false, true }) do
        W.loadOk = ok
        local id = ok and 9002 or 9001
        W.extraBuff = { name = "Odd Buff " .. id, spellId = id }
        local before = #requests
        local calls = 0
        local realRefresh = ns.RefreshReminder
        ns.RefreshReminder = function(...) calls = calls + 1 return realRefresh(...) end
        fire("UNIT_AURA", "player", { addedAuras = { {} } })
        advance(60)
        ns.RefreshReminder = realRefresh
        local mine = 0
        for i = before + 1, #requests do if requests[i] == id then mine = mine + 1 end end
        eq(mine, 1, ("spell text asked for once (load %s)"):format(tostring(ok)))
        check(calls <= 2, ("no refresh loop (load %s): %d refreshes"):format(tostring(ok), calls))
        eq(ns.xpSpells[id], false, ("counts as no XP (load %s)"):format(tostring(ok)))
        check(not ns.xpPending[id], "not waiting any more")
    end
    W.extraBuff, W.loadOk = nil, nil

    -- Gaining and losing Well Fed through added/removed lists, end to end.
    W.wellFed = true
    fire("UNIT_AURA", "player", { addedAuras = { { auraInstanceID = 5 } } }); advance(1)
    eq(HP(), "#showtooltip\n/use [nocombat] item:8953", "added Well Fed: plain food")
    eq(r:IsShown(), false, "added Well Fed: reminder hidden")
    W.wellFed = false
    fire("UNIT_AURA", "player", { removedAuraInstanceIDs = { 5 } }); advance(1)
    eq(HP(), "#showtooltip\n/use [nocombat] item:4594", "removed Well Fed: XP food")
    eq(r:IsShown(), true, "removed Well Fed: reminder back")

    -- A secret isFullUpdate counts as a change.
    W.wellFed = true
    local secret = {}
    _G.issecretvalue = function(v) return v == secret end
    fire("UNIT_AURA", "player", { isFullUpdate = secret }); advance(1)
    _G.issecretvalue = nil
    eq(HP(), "#showtooltip\n/use [nocombat] item:8953", "secret full update is checked")
    W.wellFed = false
    fire("UNIT_AURA", "player", { isFullUpdate = true }); advance(1)

    -- In combat: a refresh-only event owes nothing; an added aura owes an
    -- update, made when combat ends.
    W.combat = true
    fire("UNIT_AURA", "player", { updatedAuraInstanceIDs = { 5 } }); advance(1)
    local _, owed = ns.GetState()
    eq(owed, false, "combat: a refreshed aura owes no update")
    W.wellFed = true
    fire("UNIT_AURA", "player", { addedAuras = { {} } }); advance(1)
    _, owed = ns.GetState()
    eq(owed, true, "combat: an added aura owes an update")
    eq(HP(), "#showtooltip\n/use [nocombat] item:4594", "nothing changed in combat")
    W.combat = false
    fire("PLAYER_REGEN_ENABLED"); advance(1)
    eq(HP(), "#showtooltip\n/use [nocombat] item:8953", "caught up after combat")
    W.wellFed = false
    C_Spell.RequestLoadSpellData = function() end
end

do -- R1.13 review: the localised Well Fed name is picked up when it loads
    resetWorld()
    W.level = 30
    for k in pairs(ns.Core.auraNames) do ns.Core.auraNames[k] = nil end
    local requested = {}
    C_Spell.RequestLoadSpellData = function(id) requested[id] = true end
    reload()
    fire("PLAYER_ENTERING_WORLD"); advance(2)
    ns.FindXpBuff()
    check(requested[19705], "Well Fed's spell data asked for while its name is unknown")
    check(ns.xpPending[19705], "and waited for")
    W.spellNames[19705], W.wellFedName, W.wellFed, W.wellFedSpell = "Satt", "Satt", true, 70
    W.descs[70] = "Stamina increased by 5."
    local timers = #W.timers
    for _, f in ipairs(W.frames) do
        if f.events.SPELL_DATA_LOAD_RESULT and f.events.PLAYER_UPDATE_RESTING then
            f.onEvent(f, "SPELL_DATA_LOAD_RESULT", 19705, true)
        end
    end
    check(#W.timers > timers, "its load result refreshes the reminder")
    advance(1)
    eq(ns.FindXpBuff() and true, true, "the localised name is found")
    W.spellNames[19705], W.wellFedName, W.wellFed = nil, "Well Fed", false
    for k in pairs(ns.Core.auraNames) do ns.Core.auraNames[k] = nil end
    C_Spell.RequestLoadSpellData = function() end
end

do -- R1.13 review: an item whose info arrives clears its give-up clock
    resetWorld()
    reload()
    fire("PLAYER_ENTERING_WORLD"); advance(2)
    W.uncached[4540] = true
    bag({ { 4540, 5 } })
    Core.Rank(Core.ScanBags(), {})
    advance(100)
    W.uncached[4540] = nil
    Core.Rank(Core.ScanBags(), {})
    W.uncached[4540] = true
    local _, retry = Core.Rank(Core.ScanBags(), {})
    eq(retry, true, "info gone again: waits afresh instead of giving up at once")
    W.uncached[4540] = nil
end

eq(W.combatAttempts, 0, "never touched macros in combat (last world)")
io.write(("%d passed, %d failed\n"):format(passes, failures))
os.exit(failures == 0 and 0 or 1)
