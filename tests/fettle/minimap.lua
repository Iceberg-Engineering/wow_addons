-- The minimap button and addon compartment entry.
local T = dofile("tests/lib/wow.lua")
_G.GameTooltip = T.newObject("GameTooltip", "GameTooltip")
local tip = { lines = {} }
GameTooltip.SetOwner = function(_, owner) tip.owner, tip.lines = owner, {} end
GameTooltip.AddLine = function(_, text) tip.lines[#tip.lines + 1] = text end
local function tipSays(words)
    for _, l in ipairs(tip.lines) do if l:find(words, 1, true) then return true end end
end
local shape
_G.GetMinimapShape = function() return shape end
_G.Minimap = T.newObject("Frame", "Minimap", UIParent)
Minimap:SetSize(140, 140)
Minimap.GetCenter = function() return 500, 500 end
Minimap.GetEffectiveScale = function() return 1 end
local cursor = { 600, 500 }
_G.GetCursorPosition = function() return cursor[1], cursor[2] end
local shownPanel
_G.ShowUIPanel = function(f) shownPanel = f end
local F = T.loadAddon("Fettle")
T.login()
local M = F.MinimapButton
local b = _G.FettleMinimapButton
T.check(b ~= nil and b:IsShown(), "shown at login")
local p = b.points[1]
T.eq(p[1], "CENTER", "on the minimap")
T.check(p[4] < 0 and p[5] > 0, "left of centre by default, clear of the game's bottom-left button")
T.eq(F.DB.ACCOUNT.minimap.angle, F.MinimapButton.DEFAULT_ANGLE, "one default angle")

-- Dragging moves it around the edge and saves the angle.
b.scripts.OnDragStart(b)
cursor[1], cursor[2] = 500, 600 -- straight above the centre
b.scripts.OnUpdate(b, 0.1)
b.scripts.OnDragStop(b)
T.eq(F.DB.account.minimap.angle, 90, "angle saved")
T.check(math.abs(b.points[1][4]) < 0.001 and b.points[1][5] > 70, "now at the top")
T.check(b.scripts.OnUpdate == nil, "stops following after the drag")
-- The cursor is in screen pixels: divided by the minimap's scale.
Minimap.GetEffectiveScale = function() return 2 end
b.scripts.OnDragStart(b)
cursor[1], cursor[2] = 1000, 800 -- (500, 400) at scale 2: straight below
b.scripts.OnUpdate(b, 0.1)
T.eq(F.DB.account.minimap.angle, 270, "cursor scaled to the minimap")
-- Hidden mid-drag: it stops following.
b:Hide()
T.check(b.scripts.OnUpdate == nil, "hidden mid-drag: stops following")
b:Show()
Minimap.GetEffectiveScale = function() return 1 end
F.DB.account.minimap.angle = 90
-- A square minimap: the corners, not a circle.
shape = "SQUARE"
F.DB.account.minimap.angle = 45
M.Refresh()
T.check(math.abs(b.points[1][4] - 75) < 0.001 and math.abs(b.points[1][5] - 75) < 0.001, "square minimap: in the corner")
shape = nil
F.DB.account.minimap.angle = 90
M.Refresh()

-- Clicks: left opens settings, right Edit Mode (not in combat).
local opened
F.Open = function(page) opened = page or "general" end
b:Click("LeftButton")
T.eq(opened, "general", "left-click opens the settings")
b:Click("RightButton")
T.eq(shownPanel, _G.EditModeManagerFrame, "right-click opens Edit Mode")
shownPanel = nil
T.enterCombat()
b:Click("RightButton")
T.check(shownPanel == nil and T.world.printed[#T.world.printed]:find("after combat", 1, true), "not in combat")
T.leaveCombat()
-- Characters that can't use Edit Mode yet.
EditModeManagerFrame.CanEnterEditMode = function() return false end
b:Click("RightButton")
T.check(shownPanel == nil, "not when the game says Edit Mode is unavailable")
EditModeManagerFrame.CanEnterEditMode = nil
-- With the settings window loaded, left-click toggles it.
local toggled = 0
F.ToggleOptions = function() toggled = toggled + 1 end
b:Click("LeftButton")
T.eq(toggled, 1, "left-click toggles the open window")
F.ToggleOptions = nil

-- Tooltip.
b.scripts.OnEnter(b)
T.eq(tip.owner, b, "tooltip on the button")
T.check(tipSays("Drag to move"), "button tooltip explains dragging")

-- Hide and show: /fettle minimap, saved account-wide.
SlashCmdList.FETTLE("minimap off")
T.check(not b:IsShown(), "hidden")
T.eq(F.DB.account.minimap.hide, true, "saved")
SlashCmdList.FETTLE("minimap")
T.check(b:IsShown(), "toggled back")
SlashCmdList.FETTLE("minimap sideways")
T.check(T.world.printed[#T.world.printed]:find("Usage: /fettle minimap on or off.", 1, true), "usage for a bad word")

-- The addon compartment works the same way.
opened = nil
Fettle_OnAddonCompartmentClick("Fettle", "LeftButton")
T.eq(opened, "general", "compartment click opens the settings")
Fettle_OnAddonCompartmentClick("Fettle", "RightButton")
T.eq(shownPanel, _G.EditModeManagerFrame, "compartment right-click opens Edit Mode")
local menuRow = T.newObject("Frame", nil, UIParent)
Fettle_OnAddonCompartmentEnter("Fettle", menuRow)
T.eq(tip.owner, menuRow, "compartment tooltip on the menu row")
T.check(tipSays("Left-click") and not tipSays("Drag"), "no dragging advice in the menu")
-- The TOC names functions that exist.
local toc = io.open("Fettle/Fettle.toc"):read("*a")
local named = 0
for key, fn in toc:gmatch("## (AddonCompartmentFunc%a*): (%S+)") do
    named = named + 1
    T.check(type(_G[fn]) == "function", key .. " names a real function")
end
T.eq(named, 3, "click, enter and leave named")

-- Kept across logins; a damaged setting is repaired.
T.fire("PLAYER_LOGOUT")
T.saveVariables("FettleDB", "FettleCharDB")
local sv = T.world.sv
T.reset()
T.world.sv = sv
_G.GameTooltip = T.newObject("GameTooltip", "GameTooltip")
_G.Minimap = T.newObject("Frame", "Minimap", UIParent)
T.eq(sv.FettleDB.minimap.angle, 90, "angle saved in the file")
sv.FettleDB.minimap = "broken"
F = T.loadAddon("Fettle")
T.login()
T.check(type(F.DB.account.minimap) == "table" and F.MinimapButton.IsShown(), "repaired, and shown")
T.check(_G.FettleMinimapButton and _G.FettleMinimapButton:IsShown(), "the button itself is shown")
T.done("minimap")
