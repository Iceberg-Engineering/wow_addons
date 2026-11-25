-- Fathom_Units: buffs and debuffs under Fathom's target and focus frames
-- (roadmap 2.14). Built on the core's Fathom.AuraRow: the game's own aura
-- container (Blizzard_AuraContainer, CustomAuraContainerTemplate) on each
-- frame, which the game's secure code fills from UNIT_AURA, in combat too.
-- This file only configures it; it never calls an aura API (addon code
-- can't read auras in combat on Forever).
--
-- Rows, in order (DESIGN.md, "Target and focus auras"):
--   mine     your debuffs (HARMFUL|PLAYER|INCLUDE_NAME_PLATE_ONLY),
--            larger icons
--   debuffs  creatures' debuffs (HARMFUL|!PLAYER|INCLUDE_NAME_PLATE_ONLY,
--            candidate filter isFromPlayerOrPlayerPet = false), unless
--            "Only my debuffs". Other players' debuffs are left out, so a
--            raid's DoTs never flood a boss: the game's target frame
--            hides them on hostile NPCs too (TargetFrameAuraContainer.lua,
--            ShouldShowAuraAsDebuff), though it shows them on players
--   buffs    HELPFUL, a buff you can steal edged in its dispel colour
-- Each row starts on a new line under the frame (or above it, "up"),
-- as wide as the frame.
--
-- Nothing is made until a frame's auras are first wanted (Fathom's frame
-- on, buffs or debuffs on), and then out of combat. Switched off later,
-- the container is disabled and hidden (it drops its events; the game
-- can't take a container's groups away). A container is the frame's child:
-- hidden with it by its unit watch, it does nothing.
--
-- The frame's Update (a new target or focus, the frame shown, a loading
-- screen) asks the container for a full rebuild: the game sends no
-- UNIT_AURA when "target" or "focus" changes to someone else. Size, text
-- and theme changes redraw the buttons only while the game lets addon code
-- touch them (AuraRow: out of combat, auras not secret); filters, counts,
-- order and place apply at once.

local _, ns = ...
local host = ns.host
local AuraRow = Fathom.AuraRow

local Auras = {}
ns.Auras = Auras

local FRAMES = { "target", "focus" }
local GAP = 3 -- between the frame and the first row

-- [key] = growth setting -> container growth, and where the container sits
-- on the frame.
local GROWTH = {
    right = { h = "RIGHT", v = "DOWN", at = "BOTTOMLEFT", y = -1 },
    left = { h = "LEFT", v = "DOWN", at = "BOTTOMRIGHT", y = -1 },
    up = { h = "RIGHT", v = "UP", at = "TOPLEFT", y = 1 },
}
Auras.GROWTH = GROWTH

local rows = {} -- [frame key] = AuraRow handle, made at first use
Auras.rows = rows

local function settings(key) return host:GetDB()[key] end

-- Wanted at all: Fathom's frame on and a row on.
local function wanted(key)
    local s = settings(key)
    local a = s.auras
    return s.enabled == true and (a.buffs == true or a.debuffs == true)
end
Auras.Wanted = wanted

local function look(key)
    return AuraRow.Look({ time = settings(key).auras.time ~= false })
end

-- The container's spec from the settings (a fresh copy each time).
function Auras.Spec(key, uf)
    local s = settings(key)
    local a = s.auras
    local g = GROWTH[a.growth] or GROWTH.right
    local point = AuraRow.AnchorPoint(g)
    return {
        unit = uf.unit,
        point = { point, uf.frame, g.at, 0, g.y * GAP },
        growth = { h = g.h, v = g.v },
        width = s.width,
        spacing = 2,
        groups = {
            { key = "mine", filter = "HARMFUL|PLAYER|INCLUDE_NAME_PLATE_ONLY", kind = "harmful", max = a.count, size = a.size,
                enabled = a.debuffs == true, newLine = true },
            { key = "debuffs", filter = "HARMFUL|!PLAYER|INCLUDE_NAME_PLATE_ONLY", kind = "harmful", max = a.count,
                size = a.smallSize, enabled = a.debuffs == true and a.onlyMine ~= true, newLine = true,
                candidateFilters = { isFromPlayerOrPlayerPet = false } },
            { key = "buffs", filter = "HELPFUL", kind = "helpful", stealable = true, max = a.count,
                size = a.smallSize, enabled = a.buffs == true, newLine = true },
        },
    }
end

-- Settings, profile and limit changes (Units' apply). Out of combat for
-- anything made or placed; the rest at once.
function Auras.Apply()
    if not AuraRow.Available() then return end
    for _, key in ipairs(FRAMES) do
        local uf = ns.frames[key]
        local row = rows[key]
        if wanted(key) then
            if row == nil then
                host:RunOutOfCombat(function()
                    if rows[key] ~= nil or not wanted(key) then return end
                    -- Marked first: a New that fails (reported) is never
                    -- tried again this session, so no second container.
                    rows[key] = false
                    local spec = Auras.Spec(key, uf)
                    spec.look = look(key)
                    local made = AuraRow.New(uf.frame, spec)
                    rows[key] = made
                    uf.auras = made
                end, "auras:make:" .. key)
            elseif row then
                row:Apply(Auras.Spec(key, uf))
                row:SetShown(true)
                row:Restyle(look(key))
            end
        elseif row then
            row:SetShown(false)
        end
    end
end

-- Theme or text size changes: the buttons' look (waits while they are
-- closed to addon code).
function Auras.Style()
    for key, row in pairs(rows) do
        if row and wanted(key) then row:Restyle(look(key)) end
    end
end

---------------------------------------------------------------------------
-- Settings: an Auras section on the Target and Focus tabs
---------------------------------------------------------------------------

local L = host.L
-- Said on the settings that redraw the icons themselves.
local LATER = L["While the game keeps buffs and debuffs hidden from addons (in combat, and in some dungeons and raids), the change shows once that ends."]
local GROWTH_CHOICES = {
    { value = "right", text = L["Below, left to right"] },
    { value = "left", text = L["Below, right to left"] },
    { value = "up", text = L["Above, left to right"] },
}

-- The entries for one frame's tab of its own ("Target buffs and
-- debuffs"). needs: Which.Needs for that frame's choice (greyed while the
-- frame shown isn't Fathom's).
local TABS = { target = L["Target buffs and debuffs"], focus = L["Focus buffs and debuffs"] }
function Auras.Entries(key, title, needs)
    local ok, why = AuraRow.Available()
    local list = { { type = "tab", text = TABS[key] or title } }
    if not ok then
        list[#list + 1] = { type = "text", text = L["Not available: %s"]:format(why or "") }
        return list
    end
    local p = key .. ".auras."
    local entries = {
        { type = "toggle", label = L["Debuffs"], key = p .. "debuffs",
            tip = L["Debuffs on this unit under the frame, yours first in larger icons. The game updates them in combat too."] },
        { type = "toggle", label = L["Only my debuffs"], key = p .. "onlyMine",
            tip = L["Leaves out the debuffs creatures put on this unit. Other players' debuffs are never shown, so a raid's never floods a boss."] },
        { type = "toggle", label = L["Buffs"], key = p .. "buffs",
            tip = L["Buffs on this unit, in a row after the debuffs. A buff you can steal or purge is edged in its colour."] },
        { type = "slider", label = L["Icon size, your debuffs"], key = p .. "size", step = 1, tip = LATER },
        { type = "slider", label = L["Icon size, others"], key = p .. "smallSize", step = 1, tip = LATER },
        { type = "slider", label = L["Most icons of each kind"], key = p .. "count", step = 1 },
        { type = "dropdown", label = L["Rows grow"], key = p .. "growth", choices = GROWTH_CHOICES },
        { type = "toggle", label = L["Time left on each icon"], key = p .. "time", tip = LATER },
    }
    -- Greyed with the frame's choice, and with the rows they size or
    -- narrow switched off.
    local function a() return host:GetDB()[key].auras end
    local ALSO = {
        [p .. "onlyMine"] = { function() return a().debuffs == true end, L["Debuffs"] },
        [p .. "size"] = { function() return a().debuffs == true end, L["Debuffs"] },
        [p .. "smallSize"] = { function() return (a().debuffs == true and a().onlyMine ~= true) or a().buffs == true end,
            L["Debuffs"] .. " / " .. L["Buffs"] },
    }
    for _, e in ipairs(entries) do
        needs(e)
        local also = ALSO[e.key]
        if also then
            local frameOn, frameWhy = e.enabledWhen, e.whyNot
            e.enabledWhen = function() return frameOn() and also[1]() end
            e.whyNot = function()
                if not frameOn() then return type(frameWhy) == "function" and frameWhy() or frameWhy end
                return L["Only while \"%s\" is on."]:format(also[2])
            end
        end
        list[#list + 1] = e
    end
    return list
end
