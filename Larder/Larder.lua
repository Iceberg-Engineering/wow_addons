-- Larder: keeps two macros ("Larder HP" and "Larder MP") pointed at the best
-- food/water out of combat and the best healthstone/mana gem + potion in
-- combat. Macros cannot be changed in combat, so updates wait until it ends.

local addonName, ns = ...
local Core = ns.Core

local MACRO_NAMES = { hp = "Larder HP", mp = "Larder MP" }
local MACRO_ICON = 134400 -- question mark; #showtooltip replaces it with the item
local THROTTLE = 0.5

local DEFAULTS = {
    enabled = true,
    order = "stone",       -- "stone": healthstone/mana gem before potion; "potion": the reverse
    buffFood = false,      -- allow "Well Fed" food found by the tooltip fallback
    perCharacter = true,   -- create character-specific macros (falls back to account)
    ignore = {},           -- [itemID] = true
}

local db
local ready = false
local pending = false     -- an update is owed once combat / the macro UI allows
local scheduled = false
local retryToken = 0
local warnedFull = false
local waitingForData = false -- some bag item's data was still loading at last scan
local lastResult

local frame = CreateFrame("Frame")
ns.frame = frame

local function Print(msg)
    print("|cff7fbf3fLarder|r: " .. msg)
end

local function ItemLabel(id)
    if not id then return "none" end
    local name = C_Item.GetItemNameByID and C_Item.GetItemNameByID(id)
    return name and ("%s (%d)"):format(name, id) or ("item %d"):format(id)
end

local function MacroUIOpen()
    return MacroFrame and MacroFrame:IsShown()
end

-- Creates or updates one macro. Returns false if it had to be deferred.
local function WriteMacro(name, body)
    local index = GetMacroIndexByName(name)
    if index and index > 0 then
        if GetMacroBody(index) == body then
            return true
        end
        local _, icon = GetMacroInfo(index)
        local ok, err = pcall(EditMacro, index, name, icon or MACRO_ICON, body)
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
    if not ok then
        Print("could not create macro " .. name .. ": " .. tostring(err))
    end
    return ok
end

local RequestUpdate

local function ScheduleRetry(seconds)
    retryToken = retryToken + 1
    local token = retryToken
    C_Timer.After(seconds + 0.1, function()
        if token == retryToken then
            RequestUpdate()
        end
    end)
end

local function Update()
    if not ready or not db.enabled then
        return
    end
    if InCombatLockdown() or MacroUIOpen() then
        pending = true
        return
    end
    pending = false

    local result, nextRetry, needsRetry = Core.Compute(db, GetTime())
    lastResult = result
    waitingForData = needsRetry
    for key, name in pairs(MACRO_NAMES) do
        WriteMacro(name, result[key].body)
    end

    if nextRetry then
        ScheduleRetry(nextRetry)
    elseif needsRetry then
        -- Some item data was still loading; GET_ITEM_INFO_RECEIVED usually
        -- covers this, the timer is a safety net.
        ScheduleRetry(2)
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

function handlers.ADDON_LOADED(name)
    if name == addonName then
        LarderCharDB = LarderCharDB or {}
        db = LarderCharDB
        for k, v in pairs(DEFAULTS) do
            if db[k] == nil then
                db[k] = type(v) == "table" and {} or v
            end
        end
    elseif name == "Blizzard_MacroUI" then
        HookMacroUI()
    end
end

function handlers.PLAYER_ENTERING_WORLD()
    HookMacroUI()
    -- Macro data is not reliably available on the very first frame.
    C_Timer.After(1, function()
        ready = true
        RequestUpdate()
    end)
end

function handlers.PLAYER_REGEN_ENABLED()
    -- Always rebuild after combat: cooldowns and stacks have likely changed.
    RequestUpdate()
end

local function Generic()
    if InCombatLockdown() then
        pending = true
    else
        RequestUpdate()
    end
end

for _, event in ipairs({
    "BAG_UPDATE_DELAYED", "BAG_UPDATE_COOLDOWN", "PLAYER_LEVEL_UP", "PLAYER_ALIVE",
    "PLAYER_UNGHOST", "ZONE_CHANGED_NEW_AREA",
}) do
    handlers[event] = Generic
end

-- These fire for every item/spell the client loads, so only react while a
-- bag item we could not classify yet is still waiting for its data.
local function DataLoaded()
    if waitingForData then Generic() end
end
handlers.GET_ITEM_INFO_RECEIVED = DataLoaded
handlers.SPELL_DATA_LOAD_RESULT = DataLoaded

frame:SetScript("OnEvent", function(_, event, ...)
    handlers[event](...)
end)
for event in pairs(handlers) do
    -- Not every event exists in every client; registering an unknown one errors.
    pcall(frame.RegisterEvent, frame, event)
end

---------------------------------------------------------------------------
-- Slash command
---------------------------------------------------------------------------

local HELP = {
    "/larder status - show which items each macro uses",
    "/larder rebuild - rebuild both macros now",
    "/larder on | off - turn automatic updates on or off",
    "/larder order stone | potion - in combat, use healthstone/mana gem first (default) or potion first",
    "/larder bufffood on | off - allow Well Fed food found from tooltips (default off)",
    "/larder ignore <itemID> | unignore <itemID> - never use an item, or allow it again",
    "/larder character | account - where new macros are created (default character)",
}

local function Status()
    Print(("updates %s, combat order: %s first, buff food %s%s."):format(
        db.enabled and "on" or "off",
        db.order == "potion" and "potion" or "healthstone/mana gem",
        db.buffFood and "on" or "off",
        pending and ", update waiting for combat to end" or ""))
    if not lastResult then
        Print("no scan yet.")
        return
    end
    for key, name in pairs(MACRO_NAMES) do
        local chosen = lastResult[key].chosen
        local combat = {}
        for i, id in ipairs(chosen.combat) do combat[i] = ItemLabel(id) end
        Print(("%s: resting %s; combat %s"):format(name, ItemLabel(chosen.rest),
            #combat > 0 and table.concat(combat, " then ") or "none"))
    end
end

SLASH_LARDER1 = "/larder"
SlashCmdList.LARDER = function(msg)
    local cmd, arg = (msg or ""):lower():match("^%s*(%S*)%s*(.-)%s*$")
    if cmd == "status" or cmd == "" then
        Status()
    elseif cmd == "rebuild" then
        Update()
        if pending then Print("in combat or macro window open; will rebuild afterwards.") end
    elseif cmd == "on" or cmd == "off" then
        db.enabled = cmd == "on"
        Print("automatic updates " .. cmd .. ".")
        if db.enabled then RequestUpdate() end
    elseif cmd == "order" and (arg == "stone" or arg == "potion") then
        db.order = arg
        Print("combat order set to " .. arg .. " first.")
        RequestUpdate()
    elseif cmd == "bufffood" and (arg == "on" or arg == "off") then
        db.buffFood = arg == "on"
        wipe(Core.fallbackCache)
        Print("buff food " .. arg .. ".")
        RequestUpdate()
    elseif (cmd == "ignore" or cmd == "unignore") and tonumber(arg) then
        local id = tonumber(arg)
        db.ignore[id] = cmd == "ignore" or nil
        Print(ItemLabel(id) .. (cmd == "ignore" and " will not be used." or " can be used again."))
        RequestUpdate()
    elseif cmd == "character" or cmd == "account" then
        db.perCharacter = cmd == "character"
        Print("new macros will be " .. cmd .. "-specific. Delete the existing Larder macros to move them.")
    else
        for _, line in ipairs(HELP) do Print(line) end
    end
end
