-- Larder: keeps macros ("Larder HP", "Larder MP", "Larder Buff") pointed at the best
-- food/water out of combat and the best healthstone/mana gem + potion in
-- combat. Macros cannot be changed in combat, so updates wait until it ends.

local addonName, ns = ...
-- ns.host (set up by Setup.lua: Fathom's host, or the standalone host) owns
-- the saved settings; defaults are in Defaults.lua.
local Core = ns.Core

local MACRO_NAMES = { hp = "Larder HP", mp = "Larder MP", buff = "Larder Buff" }
local MACRO_ORDER = { "hp", "mp", "buff" } -- status prints in this order
local MACRO_ICON = 134400 -- the "?" icon: lets #showtooltip show the item it will use
local THROTTLE = 0.5


local db
local ready = false        -- PLAYER_ENTERING_WORLD has fired
local macrosLoaded = false -- macro data is available (UPDATE_MACROS seen)
local levelOverride       -- PLAYER_LEVEL_UP passes the new level before UnitLevel updates
local pending = false     -- an update is owed once combat / the macro UI allows
local scheduled = false
local retryToken = 0
local retryAt             -- GetTime() at which the pending retry timer fires
local warnedFull = false
local waitingForData = false -- some bag item's data was still loading at last scan
local lastResult
local wellFed = false     -- player currently has the Well Fed buff
local xpTipShown = false

local frame = CreateFrame("Frame")
ns.frame = frame

-- Whole sentences, starting with a capital (roadmap 2.17).
local function Print(msg)
    print("|cff7fbf3fLarder|r: " .. msg:gsub("^%l", string.upper))
end

local function ItemLabel(id)
    if not id then return "none" end
    local name = C_Item.GetItemNameByID and C_Item.GetItemNameByID(id)
    return name and ("%s (%d)"):format(name, id) or ("item %d"):format(id)
end

local function MacroUIOpen()
    return MacroFrame and MacroFrame:IsShown()
end

-- Macros whose icon has been reset to "?" this session (see WriteMacro).
local iconReset = {}

-- Creates or updates one macro. Returns false if it had to be deferred.
local function WriteMacro(name, body)
    local index = GetMacroIndexByName(name)
    if index and index > 0 then
        if GetMacroBody(index) == body and iconReset[name] then
            return true
        end
        -- Always write the "?" icon. Only that icon lets #showtooltip swap the
        -- button picture when [combat] flips. GetMacroInfo returns the picture
        -- shown right now (e.g. the food), so passing that back would freeze
        -- the icon. The first write each session also repairs macros saved by
        -- older versions that did exactly that.
        local ok, err = pcall(EditMacro, index, name, MACRO_ICON, body)
        iconReset[name] = ok or nil
        if not ok then
            Print("could not update macro " .. name .. ": " .. tostring(err))
        end
        return ok
    end

    local numAccount, numCharacter = GetNumMacros()
    local maxAccount = MAX_ACCOUNT_MACROS or 120
    local maxCharacter = MAX_CHARACTER_MACROS or 18
    local perCharacter = db.perCharacter
    if perCharacter and numCharacter >= maxCharacter then
        perCharacter = false
    elseif not perCharacter and numAccount >= maxAccount then
        perCharacter = true
    end
    if (perCharacter and numCharacter >= maxCharacter) or (not perCharacter and numAccount >= maxAccount) then
        if not warnedFull then
            Print("your macro slots are full; delete a macro so Larder can create " .. name .. ".")
            warnedFull = true
        end
        return true
    end
    local ok, err = pcall(CreateMacro, name, MACRO_ICON, body, perCharacter)
    iconReset[name] = ok or nil
    if not ok then
        Print("could not create macro " .. name .. ": " .. tostring(err))
    end
    return ok
end

local RequestUpdate

-- Keeps at most one live retry timer; re-arming for the same moment is a no-op.
local function ScheduleRetry(seconds)
    local at = GetTime() + seconds + 0.1
    if retryAt and math.abs(retryAt - at) < 1 then
        return
    end
    retryAt = at
    retryToken = retryToken + 1
    local token = retryToken
    C_Timer.After(seconds + 0.1, function()
        if token == retryToken then
            retryAt = nil
            RequestUpdate()
        end
    end)
end

-- WoW Forever's level cap. Not read from GetMaxLevelForPlayerExpansion():
-- Forever runs on the retail client, which may report the retail cap.
local LEVEL_CAP = 60

-- Still earning XP: below the cap and XP not switched off at an XP vendor.
local function IsLeveling(level)
    if IsXPUserDisabled and IsXPUserDisabled() then return false end
    return level < LEVEL_CAP
end

-- Well Fed by its name in the client's language (Core.AuraName). When buffs
-- can't be read right now (combat, secret auras), the last known answer
-- stands.
local recheckQueued = false
local HasWellFed
function HasWellFed()
    local aura = Core.FindPlayerAura and Core.FindPlayerAura(Core.AuraName("wellFed"))
    if aura == nil then
        -- Unreadable outside combat (restricted content): look again later,
        -- since no aura event may come once the restriction lifts.
        if not recheckQueued and not InCombatLockdown() then
            recheckQueued = true
            C_Timer.After(10, function()
                recheckQueued = false
                if InCombatLockdown() then return end -- combat end rechecks anyway
                local now = Core.FindPlayerAura(Core.AuraName("wellFed"))
                if now == nil then
                    HasWellFed() -- still unreadable: queue another look
                elseif (now ~= false) ~= wellFed then
                    RequestUpdate()
                end
            end)
        end
        return wellFed
    end
    return aura ~= false
end

local isSecret = ns.host:Secret().IsSecret

-- The player's class file name ("PRIEST"). A secret (never expected for the
-- player, but the API allows it) reads as unknown.
local function PlayerClass()
    local _, classFile = UnitClass("player")
    if isSecret(classFile) or type(classFile) ~= "string" then return nil end -- secret-ok: checked first
    return classFile
end
ns.PlayerClass = PlayerClass

-- Returns "CLASS:spec", the spec key, whether it was auto-detected.
local function ActiveSpec()
    local class = PlayerClass() or "WARRIOR"
    local spec, auto = db and db.spec, false
    local valid = false
    for _, s in ipairs(ns.Buff.SPECS[class] or {}) do
        if s.key == spec then valid = true end
    end
    if not valid then
        spec, auto = ns.Buff.DetectSpec(class), true
    end
    return class .. ":" .. spec, spec, auto, class
end
ns.ActiveSpec = ActiveSpec

local function HasMana()
    if not UnitPowerMax then return true end
    local max = UnitPowerMax("player", 0) -- 0 = Enum.PowerType.Mana
    if isSecret(max) then return true end -- secret-ok: unknown, keep the MP macro
    return (max or 0) > 0 -- secret-ok: checked above
end

-- An update is owed once combat ends / the macro window closes.
local function MarkPending()
    if not pending then
        pending = true
        if ns.OnUpdated then ns.OnUpdated() end
    end
end

local function Update()
    if db and not db.enabled and pending then
        -- Updates were switched off while one was owed: nothing is owed now.
        pending = false
        if ns.OnUpdated then ns.OnUpdated() end
    end
    if not ready or not macrosLoaded or not db.enabled then
        return
    end
    if InCombatLockdown() or MacroUIOpen() then
        MarkPending()
        return
    end
    pending = false
    if not ns.Buff then
        Print("Buff.lua did not load; reinstall Larder.")
        db.buffMacro = false
    end

    -- Copy so the level override never lands in SavedVariables.
    local level = levelOverride or UnitLevel("player") or 1
    wellFed = HasWellFed()
    local specKey = ns.Buff and ActiveSpec()
    local settings = setmetatable({
        level = levelOverride,
        leveling = IsLeveling(level),
        wellFed = wellFed,
        firstAid = Core.FirstAidSkill(),
        weights = ns.Buff and ns.Buff.Weights(specKey, db.weights) or {},
    }, { __index = db })
    -- Classes without mana (warriors, rogues) get no MP macro.
    local skip = { mp = not HasMana() or nil, buff = not db.buffMacro or nil }
    local result, nextRetry, needsRetry = Core.Compute(settings, GetTime(), skip)
    lastResult = result
    waitingForData = needsRetry
    for key, name in pairs(MACRO_NAMES) do
        if result[key] then
            WriteMacro(name, result[key].body)
            local chosen = result[key].chosen
            if chosen.restXp and not xpTipShown then
                xpTipShown = true
                Print(("you're levelling, so %s will %s %s for its bonus-XP Well Fed buff. Turn this off with /larder xpfood off."):format(
                    name, key == "mp" and "drink" or "eat", ItemLabel(chosen.rest)))
            end
        end
    end

    if ns.OnUpdated then ns.OnUpdated() end
    if ns.RefreshReminder then ns.RefreshReminder() end

    if needsRetry then
        -- Some item data was still loading; GET_ITEM_INFO_RECEIVED usually
        -- covers this, the timer is a safety net. One timer only, so a
        -- longer cooldown retry must not push it back.
        ScheduleRetry(nextRetry and math.min(nextRetry, 2) or 2)
    elseif nextRetry then
        ScheduleRetry(nextRetry)
    end
end

RequestUpdate = function()
    if scheduled then
        return
    end
    scheduled = true
    C_Timer.After(THROTTLE, function()
        scheduled = false
        Update()
    end)
end
ns.RequestUpdate = RequestUpdate

---------------------------------------------------------------------------
-- Accessors for the options window (Config.lua)
---------------------------------------------------------------------------

ns.MACRO_NAMES = MACRO_NAMES
ns.ItemLabel = ItemLabel
ns.Print = Print
ns.Update = Update
function ns.GetDB() return db end
function ns.GetState() return lastResult, pending end

-- Changes one setting and rebuilds the macros if it affects them.
function ns.SetOption(key, value)
    db[key] = value
    if key == "perCharacter" then
        Print("new macros will be " .. (value and "character" or "account") ..
            "-specific. Delete the existing Larder macros to move them.")
    elseif key == "enabled" and not value then
        Update() -- clears any pending update
    else
        RequestUpdate()
    end
end

-- Spec for buff food weights: a spec key of the player's class, or "auto".
function ns.SetSpec(spec)
    db.spec = spec
    RequestUpdate()
end

-- One stat weight for the active spec; nil restores the default.
function ns.SetWeight(stat, value)
    local specKey = ActiveSpec()
    db.weights[specKey] = db.weights[specKey] or {}
    db.weights[specKey][stat] = value
    if next(db.weights[specKey]) == nil then db.weights[specKey] = nil end
    RequestUpdate()
end

function ns.ResetWeights()
    db.weights[ActiveSpec()] = nil
    RequestUpdate()
end

function ns.CurrentWeights()
    return ns.Buff.Weights((ActiveSpec()), db.weights)
end

function ns.IsLeveling()
    return IsLeveling(levelOverride or UnitLevel("player") or 1)
end

function ns.SetIgnored(itemID, ignored)
    db.ignore[itemID] = ignored and true or nil
    RequestUpdate()
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------

local function HookMacroUI()
    if MacroFrame and not frame.macroHooked then
        frame.macroHooked = true
        MacroFrame:HookScript("OnHide", function()
            if pending then RequestUpdate() end
        end)
    end
end

local handlers = {}

local function Generic()
    if InCombatLockdown() then
        MarkPending()
    else
        RequestUpdate()
    end
end

-- This addon's files have loaded: set up. From its own ADDON_LOADED, or
-- (inside Fathom) from the core right after it loads the module, as the
-- client may not pass a load-on-demand addon its own ADDON_LOADED when it
-- is loaded during another addon's (2026-11-24). The event, when it
-- comes, is during the load and so first; the core's call then does nothing.
-- Inside Fathom a late event does nothing either; a standalone sets up again
-- on every ADDON_LOADED of its own, as before.
local loaded = false
local function onLoaded(fromEvent)
    if loaded and (not fromEvent or ns.host.OnLoaded) then return end
    loaded = true
    ns.setups = (ns.setups or 0) + 1 -- (the tests count them)
    db = ns.host:GetDB()
    -- The group buff reminder's events, only while it is on.
    if ns.GroupBuffs then ns.GroupBuffs.Apply() end
    -- Switched on in Fathom after login: the login events have been and
    -- gone (and with them UPDATE_MACROS), so start as they would.
    if IsLoggedIn() then
        macrosLoaded = true
        handlers.PLAYER_ENTERING_WORLD()
        if ns.RefreshMinimap then ns.RefreshMinimap() end
    end
end
if ns.host.OnLoaded then ns.host:OnLoaded(function() onLoaded(false) end) end

function handlers.ADDON_LOADED(name)
    if name == addonName then
        onLoaded(true)
    elseif name == "Blizzard_MacroUI" then
        HookMacroUI()
    end
end

function handlers.PLAYER_ENTERING_WORLD()
    -- After a loading screen the buffs may differ without an aura event,
    -- and the bags are read afresh.
    Core.ForgetBuffs()
    Core.BagsChanged()
    HookMacroUI()
    ready = true
    -- Creating a macro before the client has loaded the existing ones would
    -- make a duplicate, so wait for UPDATE_MACROS (registered at load, so it
    -- cannot be missed). The timer is a last resort if it never fires.
    if macrosLoaded then
        RequestUpdate()
    else
        C_Timer.After(5, function()
            macrosLoaded = true
            RequestUpdate()
        end)
    end
end

function handlers.UPDATE_MACROS()
    if not macrosLoaded then
        macrosLoaded = true
        RequestUpdate()
    end
end

function handlers.PLAYER_LEVEL_UP(level)
    levelOverride = tonumber(level)
    Generic()
end

function handlers.PLAYER_REGEN_ENABLED()
    -- Buffs may have changed in combat with no read to notice it.
    Core.ForgetBuffs()
    -- Always rebuild after combat: cooldowns and stacks have likely changed.
    RequestUpdate()
end

function handlers.PLAYER_REGEN_DISABLED()
    Core.ForgetBuffs()
end

-- The bags changed (once after a burst of BAG_UPDATE): the next update
-- scans them again. Every other update reuses the last scan.
function handlers.BAG_UPDATE_DELAYED()
    Core.BagsChanged()
    Generic()
end

for _, event in ipairs({
    "PLAYER_ALIVE",
    "PLAYER_UNGHOST", "ZONE_CHANGED_NEW_AREA", "ENABLE_XP_GAIN", "DISABLE_XP_GAIN",
    "PLAYER_TALENT_UPDATE", "SKILL_LINES_CHANGED", "CHARACTER_POINTS_CHANGED", "ACTIVE_TALENT_GROUP_CHANGED",
}) do
    handlers[event] = Generic
end

-- These fire for every item/spell the client loads, so only react while a
-- bag item we could not classify yet is still waiting for its data, or when
-- the data of an item Larder gave up on has arrived after all.
function handlers.GET_ITEM_INFO_RECEIVED(itemID)
    local revived = Core.RetryGivenUpItem(itemID)
    if revived or waitingForData then Generic() end
end
function handlers.SPELL_DATA_LOAD_RESULT(spellID, success)
    local revived = success and Core.RetryGivenUpSpell(spellID)
    if revived or waitingForData then Generic() end
end

-- Larder's one UNIT_AURA handler. A real change (not a duration or stack
-- refresh) drops the shared buff list, does Larder's own check, then tells
-- the listeners (the reminders, Core.OnBuffsChanged); the next read walks
-- the buffs once for all of them. Here only the Well Fed buff matters.
function handlers.UNIT_AURA(unit, updateInfo)
    if unit ~= "player" then return end
    if not ns.Core.AurasChanged(updateInfo) then return end
    ns.Core.ForgetBuffs()
    -- Larder's own handling first, then the listeners (each under pcall).
    if InCombatLockdown() then
        -- Auras are secret in combat; check again when combat ends.
        MarkPending()
    elseif HasWellFed() ~= wellFed then
        Generic()
    end
    ns.Core.BuffsChanged()
end

-- Fires on many item and spell uses. Cooldowns only matter for the start of
-- a healthstone or mana gem cooldown, so a slower, coalesced rebuild is enough.
local cooldownScheduled = false
function handlers.BAG_UPDATE_COOLDOWN()
    if InCombatLockdown() then
        MarkPending()
        return
    end
    if cooldownScheduled then return end
    cooldownScheduled = true
    C_Timer.After(2, function()
        cooldownScheduled = false
        Generic()
    end)
end

frame:SetScript("OnEvent", function(_, event, ...)
    handlers[event](...)
end)
for event in pairs(handlers) do
    -- Not every event exists in every client; registering an unknown one errors.
    if event == "UNIT_AURA" and frame.RegisterUnitEvent then
        -- Player only; otherwise this fires for every nameplate and raid member.
        pcall(frame.RegisterUnitEvent, frame, event, "player")
    else
        pcall(frame.RegisterEvent, frame, event)
    end
end

---------------------------------------------------------------------------
-- Slash command
---------------------------------------------------------------------------

local HELP = {
    "/larder config (or options) - open the options window",
    "/larder status - show which items each macro uses",
    "/larder rebuild - rebuild the macros now",
    "/larder on or off - turn automatic updates on or off",
    "/larder order stone or potion - in combat, use healthstone/mana gem first (default) or potion first",
    "/larder bufffood on or off - allow any Well Fed food (default off)",
    "/larder xpfood on or off - while levelling, prefer Well Fed food that boosts XP (default on)",
    "/larder bandage on or off - Larder HP uses a bandage when no food, healthstone or potion is left (default on)",
    "/larder ignore <itemID>, /larder unignore <itemID> - never use an item, or allow it again",
    "/larder character or account - where new macros are created (default character)",
    "/larder buffmacro on or off - keep a Larder Buff macro on the best buff food for your spec (default on)",
    "/larder spec auto or <spec> - spec used to rate buff food (default auto)",
    "/larder weights - show the stat weights used to rate buff food",
    "/larder weight <stat> <number> or default - change one weight for this spec",
    "/larder xpchoice spec or health - between XP foods, HP/MP pick by spec stats (default) or most health",
    "/larder minimap on or off - show or hide the minimap button",
    "/larder xpreminder size <50-300> - reminder size in percent",
    "/larder xpreminder on or off - show a reminder outside cities when you have no XP buff (default on)",
    "/larder groupbuffs on or off - out of combat, list buffs you can cast that you or your group are missing (default off)",
}

-- Commands that take a value, for the usage line when the value is wrong.
local USAGE = {
    order = "/larder order stone or potion", xpfood = "/larder xpfood on or off",
    bandage = "/larder bandage on or off", bufffood = "/larder bufffood on or off",
    ignore = "/larder ignore <itemID>", unignore = "/larder unignore <itemID>",
    buffmacro = "/larder buffmacro on or off", xpchoice = "/larder xpchoice spec or health",
    minimap = "/larder minimap on or off", xpreminder = "/larder xpreminder on, off or size <50-300>",
    spec = "/larder spec auto or <spec>", groupbuffs = "/larder groupbuffs on or off",
}

-- One line on the No XP buff reminder; any error in its checks is shown
-- instead of silently cutting /larder status short.
local function ReminderStatus()
    if not ns.ReminderReason then return end
    local ok, why = pcall(ns.ReminderReason)
    if not ok then
        Print("No XP buff reminder: error, please report: " .. tostring(why))
        return
    end
    local box = ns.GetReminderFrame and ns.GetReminderFrame()
    Print("No XP buff reminder: " .. (why and ("hidden, " .. why) or
        ((box and box:IsShown()) and "showing" or "should show; it updates within a second")) .. ".")
    Print(("No XP buff reminder looks for: %s, %s."):format(Core.AuraName("wellFed"), Core.AuraName("wellRested")))
    if ns.GroupBuffs then Print(ns.GroupBuffs.Status()) end
end

local function Status()
    Print(("updates %s, combat order: %s first, buff food %s, XP food while levelling %s%s."):format(
        db.enabled and "on" or "off",
        db.order == "potion" and "potion" or "healthstone/mana gem",
        db.buffFood and "on" or "off",
        db.xpFood and "on" or "off",
        pending and ", update waiting for combat to end" or ""))
    if not lastResult then
        Print("no scan yet.")
        ReminderStatus()
        return
    end
    for _, key in ipairs(MACRO_ORDER) do
        local name = MACRO_NAMES[key]
        local chosen = lastResult[key] and lastResult[key].chosen
        if not chosen then
            Print(name .. ": not used on this character.")
        elseif key == "buff" then
            local _, spec = ActiveSpec()
            local best = chosen.buff
            Print(("%s (%s): %s"):format(name, ns.Buff.SpecLabel(spec), best and
                ("%s, %s, score %.1f"):format(ItemLabel(best.id), ns.Buff.Describe(best.stats), best.score) or "none"))
        else
            local combat = {}
            for i, id in ipairs(chosen.combat) do combat[i] = ItemLabel(id) end
            Print(("%s: resting %s; combat %s%s"):format(name, ItemLabel(chosen.rest),
                #combat > 0 and table.concat(combat, " then ") or "none",
                chosen.shiftBandage and ("; shift-click in combat " .. ItemLabel(chosen.shiftBandage)) or ""))
        end
    end
    ReminderStatus()
end

-- The slash command's global names come from the build's prefix (Larder or
-- Fathom_Larder), so the two builds never share a global.
local SLASH = ns.host.prefix:upper()
_G["SLASH_" .. SLASH .. "1"] = "/larder"
local function Slash(msg)
    local cmd, arg = (msg or ""):lower():match("^%s*(%S*)%s*(.-)%s*$")
    if (cmd == "config" or cmd == "options") and ns.ToggleConfig then
        ns.ToggleConfig()
    elseif cmd == "status" or cmd == "" then
        Status()
    elseif cmd == "rebuild" then
        if not db.enabled then
            Print("automatic updates are off; turn them on with /larder on.")
            return
        end
        Core.BagsChanged() -- a rebuild by hand reads the bags again
        Update()
        if pending then Print("in combat or macro window open; will rebuild afterwards.") end
    elseif cmd == "on" or cmd == "off" then
        Print("automatic updates " .. cmd .. ".")
        ns.SetOption("enabled", cmd == "on")
    elseif cmd == "order" and (arg == "stone" or arg == "potion") then
        db.order = arg
        Print("combat order set to " .. arg .. " first.")
        RequestUpdate()
    elseif cmd == "xpfood" and (arg == "on" or arg == "off") then
        db.xpFood = arg == "on"
        Print("XP food while levelling " .. arg .. ".")
        RequestUpdate()
    elseif cmd == "bandage" and (arg == "on" or arg == "off") then
        db.bandage = arg == "on"
        Print("bandage as last resort " .. arg .. ".")
        RequestUpdate()
    elseif cmd == "bufffood" and (arg == "on" or arg == "off") then
        db.buffFood = arg == "on"
        Print("buff food " .. arg .. ".")
        RequestUpdate()
    elseif (cmd == "ignore" or cmd == "unignore") and tonumber(arg) then
        local id = tonumber(arg)
        ns.SetIgnored(id, cmd == "ignore")
        Print(ItemLabel(id) .. (cmd == "ignore" and " will not be used." or " can be used again."))
    elseif cmd == "buffmacro" and (arg == "on" or arg == "off") then
        db.buffMacro = arg == "on"
        Print("Larder Buff macro " .. arg .. (arg == "off" and "; delete it from /macro if you no longer want it." or "."))
        RequestUpdate()
    elseif cmd == "xpchoice" and (arg == "spec" or arg == "health") then
        ns.SetOption("xpBySpec", arg == "spec")
        Print("between XP foods, Larder HP and MP pick " .. (arg == "spec" and "the best stats for your spec." or "the one that restores most."))
        if ns.OnUpdated then ns.OnUpdated() end
    elseif cmd == "minimap" and (arg == "on" or arg == "off") then
        ns.SetMinimapShown(arg == "on")
        Print("minimap button " .. (arg == "on" and "shown." or "hidden. Bring it back with /larder minimap on."))
    elseif cmd == "xpreminder" and arg:match("^size") then
        local pct = tonumber(arg:match("^size%s+(%d+)%%?$"))
        if pct then
            local scale = ns.SetReminderScale(pct / 100)
            Print(("reminder size %d%%."):format(scale * 100 + 0.5))
        else
            Print("Usage: /larder xpreminder size <50-300> (percent).")
        end
    elseif cmd == "xpreminder" and (arg == "on" or arg == "off") then
        db.xpReminder = arg == "on"
        Print("missing-XP-buff reminder " .. arg .. ".")
        if ns.RefreshReminder then ns.RefreshReminder() end
        if ns.OnUpdated then ns.OnUpdated() end
    elseif cmd == "groupbuffs" and (arg == "on" or arg == "off") then
        ns.GroupBuffs.SetEnabled(arg == "on")
        Print(ns.host.L["Group buff reminder %s."]:format(arg))
        if ns.OnUpdated then ns.OnUpdated() end
    elseif cmd == "spec" and arg ~= "" then
        local class = PlayerClass()
        local ok = arg == "auto"
        for _, s in ipairs(ns.Buff.SPECS[class] or {}) do
            if s.key == arg then ok = true end
        end
        if ok then
            ns.SetSpec(arg)
            if ns.GroupBuffs then ns.GroupBuffs.Queue() end
            local _, spec, auto = ActiveSpec()
            Print(("buff food rated for %s%s."):format(ns.Buff.SpecLabel(spec), auto and " (detected)" or ""))
        else
            local keys = {}
            for i, s in ipairs(ns.Buff.SPECS[class] or {}) do keys[i] = s.key end
            Print("spec must be auto or one of: " .. table.concat(keys, ", ") .. ".")
        end
    elseif cmd == "weights" then
        local specKey, spec, auto = ActiveSpec()
        local w = ns.Buff.Weights(specKey, db.weights)
        local parts = {}
        for _, stat in ipairs(ns.Buff.STATS) do
            table.insert(parts, ("%s %s"):format(stat, tostring(w[stat])))
        end
        Print(("weights for %s%s: %s"):format(ns.Buff.SpecLabel(spec), auto and " (detected)" or "",
            table.concat(parts, ", ")))
    elseif cmd == "weight" then
        local stat, value = arg:match("^(%a+%d?)%s+(%S+)$")
        local known = false
        for _, s in ipairs(ns.Buff.STATS) do if s == stat then known = true end end
        local n = tonumber(value)
        if known and (value == "default" or (n and n >= 0 and n <= 10)) then
            ns.SetWeight(stat, value ~= "default" and n or nil)
            Print(("%s weight set to %s."):format(stat, value))
        else
            Print("Usage: /larder weight <" .. table.concat(ns.Buff.STATS, ", ") .. "> <0-10 or default>.")
        end
    elseif cmd == "character" or cmd == "account" then
        db.perCharacter = cmd == "character"
        Print("new macros will be " .. cmd .. "-specific. Delete the existing Larder macros to move them.")
    elseif cmd == "help" then
        for _, line in ipairs(HELP) do Print(line) end
    elseif USAGE[cmd] then
        -- A known command with a value it doesn't take: only its usage.
        Print(ns.host.L["Usage: %s."]:format(USAGE[cmd]))
    else
        Print(ns.host.L["Unknown command '%s'. Type /larder help."]:format(cmd))
    end
end
SlashCmdList[SLASH] = Slash
ns.Slash = Slash
