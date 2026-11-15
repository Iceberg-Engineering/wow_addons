-- Larder XP reminder: a small movable box that says "No XP buff" while you
-- are levelling, outside a city or inn, and not Well Fed with a buff that
-- raises experience. Display only; use the Larder Buff macro to eat.

local _, ns = ...

local ICON_DEFAULT = 133950 -- generic food icon
local box

-- True when the player has a Well Fed buff that boosts XP. If the buff's
-- text has not loaded yet, count it as an XP buff rather than nag.
function ns.HasXpBuff()
    if not (C_UnitAuras and C_UnitAuras.GetPlayerAuraBySpellName) then return true end
    local aura = C_UnitAuras.GetPlayerAuraBySpellName("Well Fed")
    if not aura then return false end
    local desc = aura.spellId and C_Spell.GetSpellDescription(aura.spellId)
    if type(desc) ~= "string" or desc == "" then
        -- Not loaded yet: ask for it; SPELL_DATA_LOAD_RESULT refreshes us.
        if aura.spellId and C_Spell.RequestLoadSpellData then C_Spell.RequestLoadSpellData(aura.spellId) end
        return true
    end
    return desc:lower():find("experience", 1, true) ~= nil
end

-- WoW Forever's sleeping bag gives "Well-Rested", which also turns on the
-- resting state anywhere. While it is up, resting alone no longer means a
-- city or inn, so fall back to the capital cities by map or zone name.
local WELL_RESTED = 429959
local CAPITAL_MAPS = { [84] = true, [85] = true, [87] = true, [88] = true, [89] = true, [90] = true }
local CAPITAL_NAMES = {
    ["Stormwind City"] = true, ["Orgrimmar"] = true, ["Ironforge"] = true,
    ["Thunder Bluff"] = true, ["Darnassus"] = true, ["Undercity"] = true,
}

local function HasWellRested()
    if C_UnitAuras.GetPlayerAuraBySpellID and C_UnitAuras.GetPlayerAuraBySpellID(WELL_RESTED) then
        return true
    end
    return C_UnitAuras.GetPlayerAuraBySpellName and C_UnitAuras.GetPlayerAuraBySpellName("Well-Rested") ~= nil
end

local function InTown()
    if not IsResting() then return false end
    if not HasWellRested() then return true end -- resting really means a city or inn
    local mapID = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
    if mapID and CAPITAL_MAPS[mapID] then return true end
    local zone = GetRealZoneText and GetRealZoneText()
    return zone and CAPITAL_NAMES[zone] or false
end
ns.InTown = InTown

local function ShouldShow()
    -- Keep the box as it is in combat: newer clients hide aura details then.
    if InCombatLockdown() and box then return box:IsShown() end
    return ns.ReminderReason() == nil
end

-- Why the reminder is hidden right now, or nil when it should show.
-- Also used by /larder status, so players can see which check blocks it.
function ns.ReminderReason()
    local db = ns.GetDB and ns.GetDB()
    if not db then return "not loaded yet" end
    if not db.xpReminder then return "turned off (/larder xpreminder on)" end
    if not ns.IsLeveling() then return "not levelling (level cap reached or XP gain off)" end
    if InTown() then
        return HasWellRested() and "in a capital city" or "resting (city or inn)"
    end
    if UnitIsDeadOrGhost("player") then return "dead" end
    if ns.HasXpBuff() then
        local aura = C_UnitAuras.GetPlayerAuraBySpellName("Well Fed")
        local desc = aura and aura.spellId and C_Spell.GetSpellDescription(aura.spellId)
        if type(desc) ~= "string" or desc == "" then
            return ("Well Fed, but its text isn't loaded (spell %s)"):format(tostring(aura and aura.spellId))
        end
        return ("you have an XP Well Fed buff (spell %s)"):format(tostring(aura.spellId))
    end
    return nil
end

local function Build()
    local f = CreateFrame("Frame", "LarderXPReminder", UIParent)
    f:SetSize(150, 36)
    f:SetFrameStrata("MEDIUM")
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, relPoint, x, y = self:GetPoint()
        ns.GetDB().reminderPos = { point, relPoint, x, y }
    end)
    f:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:SetText("Larder: no XP buff")
        GameTooltip:AddLine("Eat buff food (your Larder Buff macro) for bonus experience.", 1, 1, 1, true)
        GameTooltip:AddLine("Drag to move. Turn off with /larder xpreminder off.", 0.7, 0.7, 0.7, true)
        GameTooltip:Show()
    end)
    f:SetScript("OnLeave", function() GameTooltip:Hide() end)

    local icon = f:CreateTexture(nil, "ARTWORK")
    icon:SetSize(32, 32)
    icon:SetPoint("LEFT", f, "LEFT", 2, 0)
    f.icon = icon

    local text = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    text:SetPoint("LEFT", icon, "RIGHT", 6, 0)
    text:SetTextColor(1, 0.3, 0.3)
    text:SetText("No XP buff")
    f.text = text

    local pos = ns.GetDB().reminderPos
    f:ClearAllPoints()
    if pos then
        f:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4])
    else
        f:SetPoint("TOP", UIParent, "TOP", 0, -120)
    end
    f:Hide()
    return f
end

local errorShown = false

function ns.RefreshReminder()
    if not ns.GetDB or not ns.GetDB() then return end
    local ok, show = pcall(ShouldShow)
    if not ok then
        -- Report once instead of failing silently on every aura change.
        if not errorShown then
            errorShown = true
            ns.Print("the No XP buff reminder hit an error, please report: " .. tostring(show))
        end
        show = false
    end
    if not show then
        if box then box:Hide() end
        return
    end
    box = box or Build()
    -- Show the buff food the Larder Buff macro would eat, if any.
    local result = ns.GetState()
    local best = result and result.buff and result.buff.chosen and result.buff.chosen.buff
    local iconID = best and C_Item.GetItemIconByID and C_Item.GetItemIconByID(best.id)
    box.icon:SetTexture(iconID or ICON_DEFAULT)
    box:Show()
end

ns.GetReminderFrame = function() return box end

local events = CreateFrame("Frame")
for _, event in ipairs({
    "PLAYER_ENTERING_WORLD", "PLAYER_UPDATE_RESTING", "ZONE_CHANGED_NEW_AREA", "PLAYER_LEVEL_UP",
    "PLAYER_DEAD", "PLAYER_ALIVE", "PLAYER_UNGHOST", "ENABLE_XP_GAIN", "DISABLE_XP_GAIN",
    "PLAYER_REGEN_ENABLED", "SPELL_DATA_LOAD_RESULT",
}) do
    pcall(events.RegisterEvent, events, event)
end
if events.RegisterUnitEvent then
    pcall(events.RegisterUnitEvent, events, "UNIT_AURA", "player")
end
-- Coalesced: UNIT_AURA can fire many times a second. The short delay also
-- lets Larder record the new level after PLAYER_LEVEL_UP.
local queued = false
events:SetScript("OnEvent", function()
    if queued then return end
    queued = true
    C_Timer.After(0.2, function()
        queued = false
        ns.RefreshReminder()
    end)
end)
