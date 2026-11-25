-- The minimap button and addon compartment entry.
local T = dofile("tests/lib/wow.lua")
-- Every game frame this suite hides is checked against what its code calls
-- on its parent (tests/lib/parents.lua), before each reset and at the end.
T.auditHeld = true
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
local F = T.loadAddon("Fathom")
T.login()
local M = F.MinimapButton
local b = _G.FathomMinimapButton
T.check(b ~= nil and b:IsShown(), "shown at login")
local p = b.points[1]
T.eq(p[1], "CENTER", "on the minimap")
-- 185 degrees: just below level with the centre, clear of the game's
-- button at the bottom left (about 225) and of Fathom's lines down the
-- top left of its map (minimap_stats.lua).
T.check(p[4] < 0 and p[5] < 0 and p[5] > -15, "left of centre by default, level with it: clear of the game's bottom-left button")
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
T.check(tipSays("Drag to move") and tipSays("/fathom minimap button off"), "button tooltip explains dragging and hiding")

local function last(n) return T.world.printed[#T.world.printed - (n or 0)] or "" end
local function lastSays(words, n) return last(n):find(words, 1, true) ~= nil end

-- /fathom minimap opens the Minimap page (roadmap R4.3). With the Minimap
-- part off there is none: the General page, and a line saying why.
opened = nil
local printedBefore = #T.world.printed
SlashCmdList.FATHOM("minimap")
T.eq(opened, "general", "no Minimap part: the General page")
T.check(b:IsShown(), "the button is untouched")
T.check(lastSays(": Minimap: " .. F.Modules.StatusText("Minimap") .. "."), "and says why, in the part's own status")
F.Modules.state.Minimap = { status = "missing" }
SlashCmdList.FATHOM("minimap")
T.check(lastSays(": Minimap: not installed."), "not installed: says so, not \"off\"")
F.Modules.state.Minimap = nil
F.settingsPages.Minimap = { title = "Minimap" } -- as Fathom_Minimap registers it
opened = nil
printedBefore = #T.world.printed
SlashCmdList.FATHOM("MINIMAP")
T.eq(opened, "Minimap", "the Minimap page")
T.eq(#T.world.printed, printedBefore, "nothing said")
T.check(b:IsShown(), "the button is untouched")
F.settingsPages.Minimap = nil
opened = nil

-- Hide and show: /fathom minimap button, saved account-wide. With no
-- addon menu on this client, the line names /fathom and the game's
-- AddOns settings.
SlashCmdList.FATHOM("minimap button off")
T.check(not b:IsShown(), "hidden")
T.eq(F.DB.account.minimap.hide, true, "saved")
T.check(lastSays("/fathom minimap button on brings it back", 1), "says how to bring it back")
T.check(lastSays("/fathom opens the settings, as does Esc, then Options, AddOns, Fathom."), "no addon menu: names /fathom and the AddOns settings")
T.check(opened == nil, "no page opened")
SlashCmdList.FATHOM("minimap button")
T.check(b:IsShown(), "toggled back")
T.check(lastSays("Minimap button shown."), "said")
-- With the game's addon menu, the line says Fathom is still in it.
_G.AddonCompartmentFrame = T.newObject("Frame", "AddonCompartmentFrame", UIParent)
SlashCmdList.FATHOM("minimap button hide")
T.check(not b:IsShown(), "hidden again")
T.check(lastSays("addon menu by the minimap still lists Fathom"), "the addon menu named")
SlashCmdList.FATHOM("minimap button show")
T.check(b:IsShown(), "shown again")
-- Older versions told players to type /fathom minimap on or off.
SlashCmdList.FATHOM("minimap off")
T.check(not b:IsShown(), "a bare off still hides the button")
SlashCmdList.FATHOM("minimap on")
T.check(b:IsShown(), "a bare on brings it back")
T.check(opened == nil, "neither opens a page")
SlashCmdList.FATHOM("minimap sideways")
T.check(lastSays("Usage: /fathom minimap [button on or off]."), "usage for a bad word")
SlashCmdList.FATHOM("minimap button sideways")
T.check(lastSays("Usage: /fathom minimap [button on or off]."), "usage for a bad button word")
T.check(b:IsShown(), "and nothing changed")
SlashCmdList.FATHOM("minimap button off extra")
T.check(lastSays("Usage: /fathom minimap [button on or off]."), "usage for a word too many")
T.check(b:IsShown(), "and the button not hidden")
SlashCmdList.FATHOM("minimap button on extra")
T.check(lastSays("Usage: /fathom minimap [button on or off]."), "usage for on and a word too many")
local helpLine
for _, l in ipairs(F.HelpLines()) do if l:find("^/fathom minimap") then helpLine = l end end
T.eq(helpLine, "/fathom minimap [button on or off] - open the Minimap settings, or show or hide Fathom's minimap button", "help names both")

-- A cover (Fathom_Minimap's hidden map or addon menu) takes the ways
-- back away. Fathom speaks only when a change took the last one away.
local mapHidden, menuHidden = false, false
M.SetCover(function() return mapHidden, menuHidden end)
T.check(not M.SayWayBack(true), "button shown: nothing to say")
menuHidden = true
T.check(not M.SayWayBack(true), "addon menu hidden, button shown: nothing to say")
local shown, menu = M.WaysBack()
T.check(shown and not menu, "the button is the way back")
mapHidden = true
shown, menu = M.WaysBack()
T.check(not shown and not menu, "a hidden map takes the button and the menu")
T.check(M.SayWayBack(true) and lastSays("/fathom opens the settings"), "a way before, none after: said")
local count = #T.world.printed
T.check(not M.SayWayBack(false), "no way before either: nothing said again")
T.eq(#T.world.printed, count, "no line")
menuHidden = false
shown, menu = M.WaysBack()
T.check(not menu, "the menu lives on the hidden map too")
mapHidden = false
-- The addon menu counts only while the game shows it.
AddonCompartmentFrame:Hide()
shown, menu = M.WaysBack()
T.check(not menu, "the game's addon menu hidden by the game: not a way back")
AddonCompartmentFrame:Show()
SlashCmdList.FATHOM("minimap button off")
T.check(lastSays("still lists Fathom"), "button off, menu shown: the menu named")
SlashCmdList.FATHOM("minimap button on")
menuHidden = true
SlashCmdList.FATHOM("minimap button off")
T.check(lastSays("/fathom opens the settings, as does Esc"), "button off and menu hidden: /fathom named")
count = #T.world.printed
SlashCmdList.FATHOM("minimap button off")
T.eq(#T.world.printed, count + 1, "off again with no way left: only the hidden line, no repeat")
mapHidden = true
SlashCmdList.FATHOM("minimap button on")
T.check(lastSays("/fathom opens the settings"), "button on, on a hidden map: still no way, said")
mapHidden, menuHidden = false, false
M.SetCover(nil)
_G.AddonCompartmentFrame = nil

-- The addon compartment works the same way.
opened = nil
Fathom_OnAddonCompartmentClick("Fathom", "LeftButton")
T.eq(opened, "general", "compartment click opens the settings")
Fathom_OnAddonCompartmentClick("Fathom", "RightButton")
T.eq(shownPanel, _G.EditModeManagerFrame, "compartment right-click opens Edit Mode")
local menuRow = T.newObject("Frame", nil, UIParent)
Fathom_OnAddonCompartmentEnter("Fathom", menuRow)
T.eq(tip.owner, menuRow, "compartment tooltip on the menu row")
T.check(tipSays("Left-click") and not tipSays("Drag"), "no dragging advice in the menu")
-- The TOC names functions that exist.
local toc = io.open("Fathom/Fathom.toc"):read("*a")
local named = 0
for key, fn in toc:gmatch("## (AddonCompartmentFunc%a*): (%S+)") do
    named = named + 1
    T.check(type(_G[fn]) == "function", key .. " names a real function")
end
T.eq(named, 3, "click, enter and leave named")

-- Kept across logins; a damaged setting is repaired.
T.fire("PLAYER_LOGOUT")
T.saveVariables("FathomDB", "FathomCharDB")
local sv = T.world.sv
T.reset()
T.world.sv = sv
_G.GameTooltip = T.newObject("GameTooltip", "GameTooltip")
_G.Minimap = T.newObject("Frame", "Minimap", UIParent)
T.eq(sv.FathomDB.minimap.angle, 90, "angle saved in the file")
sv.FathomDB.minimap = "broken"
F = T.loadAddon("Fathom")
T.login()
T.check(type(F.DB.account.minimap) == "table" and F.MinimapButton.IsShown(), "repaired, and shown")
T.check(_G.FathomMinimapButton and _G.FathomMinimapButton:IsShown(), "the button itself is shown")
T.done("minimap")
