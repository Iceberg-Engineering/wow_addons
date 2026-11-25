-- Larder XP reminder: a small movable box that says "No XP buff" while you
-- are levelling, outside a city or inn, not on a flight path, and not Well Fed with a buff that
-- raises experience. Display only; use the Larder Buff macro to eat.

local _, ns = ...

local ICON_DEFAULT = 133950 -- generic food icon
local box

local WELL_RESTED_ID = 429959

-- The buff that covers the player's XP bonus, or nil. In WoW Forever the
-- Well Fed buff's own text may list only the stat, so any Well Fed buff
-- counts; so does any other food buff whose text mentions experience.
-- Returns the aura and a short reason for /larder status.
-- Returns nil, "unknown" when the buffs can't be read right now.
-- [spellId] = true/false: does this buff raise experience? A spell's text
-- never changes, so each is read once per session. pending holds spells
-- whose text hadn't loaded yet; only their SPELL_DATA_LOAD_RESULT matters.
-- Each spell is asked for once: if its text is still empty after its load
-- result (or the load failed), it counts as not raising experience, so a
-- spell that never loads can't keep the reminder refreshing.
local givesXp, pending, requested = {}, {}, {}
ns.xpSpells, ns.xpPending = givesXp, pending -- (tests)

local function raisesXp(spellId)
    local known = givesXp[spellId]
    if known ~= nil then return known end
    local ok, desc = pcall(C_Spell.GetSpellDescription, spellId)
    if not ok or type(desc) ~= "string" or desc == "" then
        if requested[spellId] then
            if not pending[spellId] then givesXp[spellId] = false end -- loaded, still empty
            return false
        end
        requested[spellId] = true
        pending[spellId] = true
        if C_Spell.RequestLoadSpellData then pcall(C_Spell.RequestLoadSpellData, spellId) end
        return false
    end
    pending[spellId] = nil
    givesXp[spellId] = desc:lower():find("experience gained", 1, true) ~= nil
    return givesXp[spellId]
end

-- While a buff name falls back to English (its spell data not loaded yet),
-- wait for that data too, so the localised name is picked up when it comes.
local function awaitName(key)
    if ns.Core.auraNames[key] then return end
    for _, id in ipairs(ns.Core.AURA_IDS[key]) do
        if not requested[id] then
            requested[id] = true
            pending[id] = true
            if C_Spell.RequestLoadSpellData then pcall(C_Spell.RequestLoadSpellData, id) end
        end
    end
end

function ns.FindXpBuff()
    local buffs = ns.Core.PlayerBuffs()
    if not buffs then return nil, "unknown" end
    local wellFed, wellRestedName = ns.Core.AuraName("wellFed"), ns.Core.AuraName("wellRested")
    awaitName("wellFed")
    awaitName("wellRested")
    for _, aura in ipairs(buffs) do
        local name = type(aura.name) == "string" and aura.name or ""
        if name:find(wellFed, 1, true) then
            return aura, "Well Fed"
        end
        if aura.spellId ~= WELL_RESTED_ID and name ~= wellRestedName and aura.spellId and raisesXp(aura.spellId) then
            return aura, name
        end
    end
    return nil
end

-- Last known Well-Rested state, kept while buffs can't be read.
local wellRested = false

-- WoW Forever's sleeping bag gives "Well-Rested", which also turns on the
-- resting state anywhere. While it is up, resting alone no longer means a
-- city or inn, so fall back to the capital cities by map or zone name.
local WELL_RESTED = 429959
local CAPITAL_MAPS = { [84] = true, [85] = true, [87] = true, [88] = true, [89] = true, [90] = true }
local CAPITAL_NAMES = {
    ["Stormwind City"] = true, ["Orgrimmar"] = true, ["Ironforge"] = true,
    ["Thunder Bluff"] = true, ["Darnassus"] = true, ["Undercity"] = true,
}

-- From the shared buff list (Core.PlayerBuffs): by spell ID, or by the
-- name in the client's language.
local function HasWellRested()
    local buffs = ns.Core.PlayerBuffs()
    if not buffs then return wellRested end
    local name = ns.Core.AuraName("wellRested")
    wellRested = false
    for _, aura in ipairs(buffs) do
        if aura.spellId == WELL_RESTED or aura.name == name then
            wellRested = true
            break
        end
    end
    return wellRested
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
    -- Keep the box as it is in combat: auras are secret then.
    if InCombatLockdown() then return box ~= nil and box:IsShown() end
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
    if UnitOnTaxi and UnitOnTaxi("player") then return "on a flight path" end
    local aura, why = ns.FindXpBuff()
    if why == "unknown" then return "buffs can't be read right now (combat or restricted content)" end
    if aura then
        return ("you have %s (spell %s)"):format(why, tostring(aura.spellId))
    end
    return nil
end

local MIN_SCALE, MAX_SCALE = 0.5, 3

local function ClampScale(scale)
    scale = tonumber(scale) or 1
    return math.max(MIN_SCALE, math.min(MAX_SCALE, math.floor(scale * 10 + 0.5) / 10))
end

-- Saves the box position in screen terms (centre, unscaled), so it stays
-- put when the size changes. key: the setting it is saved in (the group
-- buff reminder keeps its own).
local function SavePosition(f, key)
    local x, y = f:GetCenter()
    if not x then return end
    local s = f:GetScale()
    ns.GetDB()[key or "reminderPos"] = { "CENTER", "BOTTOMLEFT", x * s, y * s }
end

-- The anchor points a saved position may name.
local POINTS = {
    CENTER = true, TOP = true, BOTTOM = true, LEFT = true, RIGHT = true,
    TOPLEFT = true, TOPRIGHT = true, BOTTOMLEFT = true, BOTTOMRIGHT = true,
}
local function finite(v)
    return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end

-- A saved position that isn't one (hand-edited, damaged) is passed over
-- for the default place, so the box always has an anchor. top: the
-- default place's distance from the top of the screen.
local function ApplyPosition(f, key, top)
    local pos = ns.GetDB()[key or "reminderPos"]
    if not (type(pos) == "table" and POINTS[pos[1]] and POINTS[pos[2]] and finite(pos[3]) and finite(pos[4])) then
        pos = nil
    end
    local s = f:GetScale()
    f:ClearAllPoints()
    if pos and pos[1] == "CENTER" and pos[2] == "BOTTOMLEFT" then
        f:SetPoint("CENTER", UIParent, "BOTTOMLEFT", pos[3] / s, pos[4] / s)
    elseif pos then
        f:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4]) -- older saves
    else
        f:SetPoint("TOP", UIParent, "TOP", 0, -(top or 120) / s)
    end
end
ns.SaveBoxPosition, ns.ApplyBoxPosition = SavePosition, ApplyPosition

-- The box fits its text (Linus, 2026-11-25: with a wider font the line
-- ran past the right edge). Its words follow the font and the text size
-- for frames in the world (host:SetFont: Fathom's chosen fonts and frame
-- text size; the standalone's own fonts at the size given), set before
-- the text, and the box is measured again whenever either changes.
local TITLE, SUBTITLE = "No XP buff", "Eat your Larder Buff food"
local PAD, LEFT, ICON, GAP, RIGHT = 7, 9, 26, 8, 12
local MIN_WIDTH, MIN_HEIGHT = 190, 40

local function StyleText(f)
    local UI = ns.UI
    ns.host:SetFont(f.text, "bodyBold", 13)
    f.text:SetTextColor(UI.color(UI.INK))
    ns.host:SetFont(f.sub, "body", 10.5)
    f.sub:SetTextColor(UI.color(UI.MUTED))
end

-- Size the box to its two lines: icon, gap, the wider line, padding; the
-- lines stacked and centred beside the icon.
local function Fit(f)
    local th, sh = f.text:GetStringHeight() or 0, f.sub:GetStringHeight() or 0
    local block = th + 2 + sh
    local h = math.max(MIN_HEIGHT, math.ceil(math.max(ICON, block) + 2 * PAD))
    local w = math.max(f.text:GetStringWidth() or 0, f.sub:GetStringWidth() or 0)
    f:SetSize(math.max(MIN_WIDTH, math.ceil(LEFT + ICON + GAP + w + RIGHT)), h)
    f.text:ClearAllPoints()
    f.text:SetPoint("TOPLEFT", f, "TOPLEFT", LEFT + ICON + GAP, -math.floor((h - block) / 2))
    f.sub:ClearAllPoints()
    f.sub:SetPoint("TOPLEFT", f.text, "BOTTOMLEFT", 0, -2)
end

-- The words again (the font may still have been loading at login), then
-- measured.
local function SetWords(f)
    f.text:SetText(""); f.text:SetText(TITLE)
    f.sub:SetText(""); f.sub:SetText(SUBTITLE)
    Fit(f)
end

local function Build()
    local f = CreateFrame("Frame", "LarderXPReminder", UIParent)
    f:SetSize(MIN_WIDTH, MIN_HEIGHT)
    f:SetFrameStrata("MEDIUM")
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        SavePosition(self)
        -- Anchored by its centre again (StartMoving leaves a corner), so a
        -- box that resizes to its text later grows around where it was put.
        ApplyPosition(self)
    end)
    f:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:SetText("Larder: no XP buff")
        GameTooltip:AddLine("Eat buff food (your Larder Buff macro) for bonus experience.", 1, 1, 1, true)
        GameTooltip:AddLine("Drag to move. Turn off with /larder xpreminder off.", 0.7, 0.7, 0.7, true)
        GameTooltip:Show()
    end)
    f:SetScript("OnLeave", function() GameTooltip:Hide() end)

    -- The RaidSage look: flat dark panel, 1px border, orange accent.
    local UI = ns.UI
    UI.fill(f, "BACKGROUND", UI.BG, 0.92):SetAllPoints()
    UI.border(f, UI.LINE2)
    local bar = UI.fill(f, "ARTWORK", UI.ACCENT)
    bar:SetPoint("TOPLEFT", 1, -1); bar:SetPoint("BOTTOMLEFT", 1, 1); bar:SetWidth(3)

    local icon = f:CreateTexture(nil, "ARTWORK")
    icon:SetSize(ICON, ICON)
    icon:SetPoint("LEFT", f, "LEFT", LEFT, 0)
    f.icon = icon

    -- A frame in the world, not a window: the text size in windows
    -- doesn't apply. Plain font strings styled here (StyleText), not the
    -- kit's, so a kit refont never puts back a size the box wasn't
    -- measured for.
    f.text = f:CreateFontString(nil, "OVERLAY")
    f.text:SetJustifyH("LEFT")
    f.sub = f:CreateFontString(nil, "OVERLAY")
    f.sub:SetJustifyH("LEFT")
    StyleText(f) -- the font before any text
    SetWords(f)

    f:SetScale(ClampScale(ns.GetDB().reminderScale))
    ApplyPosition(f)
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
    if not box:IsShown() then
        box:Show()
        -- Set the words again in case the font was still loading at login.
        C_Timer.After(0.3, function() SetWords(box) end)
    end
end

-- Size of the reminder, 0.5 to 3 (1 = normal). Keeps its position.
function ns.SetReminderScale(scale)
    scale = ClampScale(scale)
    ns.GetDB().reminderScale = scale ~= 1 and scale or nil
    if box then
        if ns.GetDB().reminderPos then SavePosition(box) end
        box:SetScale(scale)
        ApplyPosition(box)
    end
    if ns.OnUpdated then ns.OnUpdated() end
    return scale
end

ns.GetReminderFrame = function() return box end

-- Fathom's fonts or text size changed (applied with the theme; the
-- standalone never fires this): the new font, then measured again.
ns.host:On("THEME_CHANGED", function()
    if not box then return end
    StyleText(box)
    SetWords(box)
end)

local events = CreateFrame("Frame")
for _, event in ipairs({
    "PLAYER_ENTERING_WORLD", "PLAYER_UPDATE_RESTING", "ZONE_CHANGED_NEW_AREA", "PLAYER_LEVEL_UP",
    "PLAYER_DEAD", "PLAYER_ALIVE", "PLAYER_UNGHOST", "ENABLE_XP_GAIN", "DISABLE_XP_GAIN",
    "PLAYER_REGEN_ENABLED", "SPELL_DATA_LOAD_RESULT", "PLAYER_CONTROL_LOST", "PLAYER_CONTROL_GAINED",
}) do
    pcall(events.RegisterEvent, events, event)
end
-- Coalesced: aura changes can come many times a second. The short delay
-- also lets Larder record the new level after PLAYER_LEVEL_UP.
local queued = false
local function Queue()
    if queued then return end
    queued = true
    C_Timer.After(0.2, function()
        queued = false
        ns.RefreshReminder()
    end)
end
-- The player's buffs changed: Larder's own UNIT_AURA handler says so
-- (Core.OnBuffsChanged), and the refresh reads the list it walked.
ns.Core.OnBuffsChanged(Queue)
events:SetScript("OnEvent", function(_, event, arg1, arg2)
    -- Fires for every spell the client loads: only spells whose text the
    -- reminder is waiting for matter.
    if event == "SPELL_DATA_LOAD_RESULT" then
        if not pending[arg1] then return end
        pending[arg1] = nil
        if arg2 == false then
            if givesXp[arg1] == nil then givesXp[arg1] = false end
            return
        end
    end
    Queue()
end)
