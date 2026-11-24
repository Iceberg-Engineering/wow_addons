-- The minimap button and addon compartment entry.
local T = dofile("tests/lib/wow.lua")
_G.GameTooltip = T.newObject("GameTooltip", "GameTooltip")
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
T.check(p[4] < 0 and p[5] < 0, "bottom-left by default")

-- Dragging moves it around the edge and saves the angle.
b.scripts.OnDragStart(b)
cursor[1], cursor[2] = 500, 600 -- straight above the centre
b.scripts.OnUpdate(b, 0.1)
b.scripts.OnDragStop(b)
T.eq(F.DB.account.minimap.angle, 90, "angle saved")
T.check(math.abs(b.points[1][4]) < 0.001 and b.points[1][5] > 70, "now at the top")
T.check(b.scripts.OnUpdate == nil, "stops following after the drag")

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

-- Tooltip.
b.scripts.OnEnter(b)
T.eq(GameTooltip.text or (GameTooltip.lines and GameTooltip.lines[1]), F.NAME, "tooltip names Fettle")

-- Hide and show: /fettle minimap, saved account-wide.
SlashCmdList.FETTLE("minimap off")
T.check(not b:IsShown(), "hidden")
T.eq(F.DB.account.minimap.hide, true, "saved")
SlashCmdList.FETTLE("minimap")
T.check(b:IsShown(), "toggled back")
SlashCmdList.FETTLE("minimap sideways")
T.check(T.world.printed[#T.world.printed]:find("usage", 1, true), "usage for a bad word")

-- The addon compartment works the same way.
opened = nil
Fettle_OnAddonCompartmentClick("Fettle", "LeftButton")
T.eq(opened, "general", "compartment click opens the settings")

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
T.done("minimap")
