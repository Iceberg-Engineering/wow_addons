-- The unit tooltip on Fettle's unit, party and raid frames (R3.6, the
-- tooltip half of R2.15; review finding R3UX-08): shown on mouseover as
-- the game's own unit frames show it (GameTooltip_SetDefaultAnchor, then
-- SetUnit), placed by the Tooltip module when it is on, hidden in combat
-- by its "In combat" setting, hidden on leave; no protected call, no field
-- written on the game's tooltip, in and out of combat.
local T = dofile("tests/lib/wow.lua")
local W = T.world

_G.Settings = {
    RegisterCanvasLayoutCategory = function(frame, name) return { frame = frame, name = name } end,
    RegisterAddOnCategory = function() end,
}
local tip = T.installGameTooltips()
for _, name in ipairs({ "PlayerFrame", "TargetFrame", "TargetFrameToT", "FocusFrame", "PetFrame", "PartyFrame" }) do
    _G[name] = T.newObject("Frame", name, UIParent)
end
W.units.player = { name = "Tester", class = "PRIEST", isPlayer = true, health = 800, maxHealth = 1000,
    power = 500, maxPower = 1000, powerType = 0, level = 60, role = "HEALER" }
W.player.role = "HEALER"

-- Writing fields on the game's tooltip taints it: remember what it holds.
local before = {}
for k in pairs(tip) do before[k] = true end
local MOCK = { shown = true, points = true, owner = true, anchor = true, numLines = true, unit = true,
    setUnits = true, forbidden = true, fading = true, secretAspects = true, scripts = true, hooks = true, children = true }
local function fieldsWritten()
    local bad = {}
    for k in pairs(tip) do
        if not before[k] and not MOCK[k] then bad[#bad + 1] = tostring(k) end
    end
    return table.concat(bad, ", ")
end

T.addon("Fettle_Options")
T.addon("Fettle_Units")
T.addon("Fettle_Group")
T.addon("Fettle_Tooltip")
local F = T.loadAddon("Fettle", { modulesOn = true })
T.login()
T.eq(F.Modules.state.Units.status, "loaded", "Units loaded")
T.eq(F.Modules.state.Group.status, "loaded", "Group loaded")
T.eq(F.Modules.state.Tooltip.status, "loaded", "Tooltip loaded")
local units = T.world.addons.Fettle_Units.ns
local group = T.world.addons.Fettle_Group.ns
local tipNS = T.world.addons.Fettle_Tooltip.ns
local tipDB = tipNS.host:GetDB()
local spot = _G.FettleTooltipAnchor

-- Pointing at a frame and leaving it, as the game does: the pointer is
-- over it while pointed at, and the tooltip fades out after leaving.
local realHover = T.hover
T.hover = function(f)
    f.mouseOver = true
    return realHover(f)
end
local function leave(f)
    f.mouseOver = false
    f.scripts.OnLeave(f)
    T.endFade(tip)
end

---------------------------------------------------------------------------
-- Unit frames
---------------------------------------------------------------------------

local pf = _G.FettleUnits_player
T.check(pf.scripts.OnEnter ~= nil and pf.scripts.OnLeave ~= nil, "the player frame has mouseover scripts")
T.eq(#(pf.hooks.OnEnter or {}), 1, "hooked once (HookScript on Fettle's own frame)")
T.hover(pf)
T.check(tip:IsShown(), "mouseover shows the tooltip")
T.eq(tip.owner, pf, "owned by the frame (GameTooltip_SetDefaultAnchor)")
T.eq(tip.unit, "player", "for the frame's unit (SetUnit)")
T.eq(tip.setUnits, 1, "filled once on mouseover")
T.check(T.tipLines():find("Tester", 1, true) ~= nil, "the game's lines")
T.eq(tip.points[#tip.points][2], spot, "placed at the Tooltip module's spot")
leave(pf)
T.check(not tip:IsShown(), "hidden on leave")

-- The pointer, when the Tooltip module asks for it.
tipDB.anchor = "cursor"
T.hover(pf)
T.eq(tip.anchor, "ANCHOR_CURSOR", "at the mouse pointer when the Tooltip module says so")
leave(pf)
tipDB.anchor = "mover"

-- Leaving a frame whose tooltip another frame took over hides nothing.
T.hover(pf)
tip:SetOwner(UIParent, "ANCHOR_NONE")
tip:Show()
leave(pf)
T.check(tip:IsShown(), "leaving doesn't hide a tooltip that belongs to someone else")
tip:Hide()

-- The target frame: its own unit; nothing for a unit that isn't there.
local tf = _G.FettleUnits_target
W.units.target = nil
T.hover(tf)
T.check(not tip:IsShown(), "no target: no tooltip")
T.eq(tip.setUnits, 3, "and no SetUnit for it")
W.units.target = { name = "Gnoll", isPlayer = false, health = 50, maxHealth = 100, level = 20, reaction = 2 }
T.hover(tf)
T.eq(tip.unit, "target", "the target frame shows its target's tooltip")
leave(tf)

-- What the frame shows, so the vehicle while the player frame shows it.
local player = units.frames.player
player.display = "vehicle"
W.units.vehicle = { name = "Siege Engine", isPlayer = false, health = 1, maxHealth = 1 }
T.hover(pf)
T.eq(tip.unit, "vehicle", "the unit shown (the vehicle), not the one clicked")
leave(pf)
player.display = "player"
W.units.vehicle = nil

---------------------------------------------------------------------------
-- Party and raid buttons
---------------------------------------------------------------------------

W.units.party1 = { name = "Tankard", class = "WARRIOR", isPlayer = true, health = 900, maxHealth = 1000, role = "TANK", level = 60 }
W.groupSize = 2
T.fire("GROUP_ROSTER_UPDATE")
T.runStateDrivers()
local shown
for _, b in ipairs(group.kindButtons.party) do
    if b.unit == "party1" then shown = b end
end
T.check(shown ~= nil, "a party button for party1")
T.eq(#(shown.frame.hooks.OnEnter or {}), 1, "the party button has its mouseover hook")
T.hover(shown.frame)
T.check(tip:IsShown(), "mouseover shows the member's tooltip")
T.eq(tip.owner, shown.frame, "owned by the button")
T.eq(tip.unit, "party1", "for the button's unit")
T.eq(tip.points[#tip.points][2], spot, "placed by the Tooltip module (the button has a unit attribute)")
leave(shown.frame)
T.check(not tip:IsShown(), "hidden on leave")

-- A button with nobody on it shows nothing.
local empty = group.kindButtons.raid[40]
local n = tip.setUnits
T.hover(empty.frame)
T.check(not tip:IsShown(), "an empty raid button: no tooltip")
T.eq(tip.setUnits, n, "and no SetUnit")

-- A raid member's button.
for i = 1, 3 do
    W.units["raid" .. i] = { name = i == 1 and "Tester" or ("Member" .. i), class = "MAGE", isPlayer = true,
        health = 100, maxHealth = 100, level = 60 }
end
W.units.party1 = nil
W.raid, W.groupSize = true, 3
T.fire("GROUP_ROSTER_UPDATE")
T.runStateDrivers()
local r2 = group.kindButtons.raid[2]
T.eq(r2.unit, "raid2", "raid button 2 is raid2")
T.hover(r2.frame)
T.eq(tip.unit, "raid2", "the raid member's tooltip")
leave(r2.frame)

---------------------------------------------------------------------------
-- In combat: no protected call; the Tooltip module's "In combat" setting
---------------------------------------------------------------------------

T.enterCombat()
W.secureCalls = {}
tipDB.combat = "show"
T.hover(r2.frame)
T.check(tip:IsShown(), "in combat: shown when the Tooltip module shows unit tooltips in combat")
leave(r2.frame)
T.hover(pf)
T.check(tip:IsShown(), "the unit frames too")
leave(pf)
tipDB.combat = "hide"
T.hover(r2.frame)
T.check(not tip:IsShown(), "in combat: hidden when the Tooltip module hides unit tooltips in combat")
T.hover(pf)
T.check(not tip:IsShown(), "on the unit frames too")
leave(pf)
tipDB.combat = "shift"
W.shift = true
_G.IsShiftKeyDown = function() return W.shift end
T.hover(r2.frame)
T.check(tip:IsShown(), "shown while Shift is held, when it says so")
leave(r2.frame)
T.eq(#W.secureCalls, 0, "no protected call from the mouseover scripts in combat")
T.leaveCombat()
tipDB.combat = "hide"
T.hover(r2.frame)
T.check(tip:IsShown(), "out of combat the combat setting doesn't hide it")
leave(r2.frame)
tipDB.combat = "show"

-- The Tooltip module's own choices: the game's (placed where the game
-- puts it) and hidden (unit tooltips hidden everywhere).
tipNS.SetWhich("game")
T.hover(r2.frame)
T.check(tip:IsShown(), "with the game's tooltip: shown")
T.eq(tip.points[#tip.points][2], UIParent, "where the game puts it")
leave(r2.frame)
tipNS.SetWhich("none")
T.hover(r2.frame)
T.check(not tip:IsShown(), "with unit tooltips hidden: not shown on the frames either")
tipNS.SetWhich("fettle")

T.eq(fieldsWritten(), "", "no field written on the game's tooltip")
-- No 0.2 s polling: refreshed from the frames' own redraws instead (below).
for _, f in ipairs({ pf, r2.frame }) do
    T.eq(rawget(f, "UpdateTooltip"), nil, "no UpdateTooltip polling on " .. f:GetName())
end

---------------------------------------------------------------------------
-- The unit changing under the pointer: the tooltip follows
---------------------------------------------------------------------------

-- Tab-targeting while pointing at the target frame.
W.units.target = { name = "Gnoll", isPlayer = false, health = 50, maxHealth = 100, level = 20 }
T.fire("PLAYER_TARGET_CHANGED")
T.hover(tf)
T.check(T.tipLines():find("Gnoll", 1, true) ~= nil, "the first target's tooltip")
W.units.target = { name = "Kobold", isPlayer = false, health = 50, maxHealth = 100, level = 21 }
T.fire("PLAYER_TARGET_CHANGED")
T.check(tip:IsShown() and T.tipLines():find("Kobold", 1, true) ~= nil, "a new target under the pointer: its tooltip")
T.check(T.tipLines():find("Gnoll", 1, true) == nil, "the old one's lines gone")
W.units.target = nil
T.fire("PLAYER_TARGET_CHANGED")
T.check(tip.fading == true, "target cleared under the pointer: the tooltip fades out")
leave(tf)
-- Leaving while it fades: a redraw then doesn't bring it back.
W.units.target = { name = "Gnoll", isPlayer = false, health = 50, maxHealth = 100, level = 20 }
T.fire("PLAYER_TARGET_CHANGED")
T.hover(tf)
local before = tip.setUnits
tf.mouseOver = false
tf.scripts.OnLeave(tf)
T.check(tip.fading and tip:IsShown(), "leaving: the tooltip fades out, still shown")
W.units.target = { name = "Kobold", isPlayer = false, health = 50, maxHealth = 100, level = 21 }
T.fire("PLAYER_TARGET_CHANGED")
T.eq(tip.setUnits, before, "a new target while it fades: not filled again")
T.check(tip.fading, "and it keeps fading")
T.endFade(tip)
T.check(not tip:IsShown(), "then it is gone")
-- Hidden by the Tooltip module (in combat): a redraw doesn't show it.
T.enterCombat()
tipDB.combat = "hide"
T.hover(tf)
T.check(not tip:IsShown(), "in combat, hidden by the Tooltip module")
before = tip.setUnits
W.units.target = { name = "Gnoll", isPlayer = false, health = 50, maxHealth = 100, level = 20 }
T.fire("PLAYER_TARGET_CHANGED")
T.eq(tip.setUnits, before, "a new target while it is hidden: not filled again")
T.check(not tip:IsShown(), "and it stays hidden")
leave(tf)
tipDB.combat = "show"
T.leaveCombat()
-- Another frame's tooltip is left alone by a target change.
W.units.target = { name = "Gnoll", isPlayer = false, health = 50, maxHealth = 100, level = 20 }
T.hover(pf)
local filled = tip.setUnits
T.fire("PLAYER_TARGET_CHANGED")
T.eq(tip.unit, "player", "pointing at the player frame: a target change keeps its tooltip")
T.eq(tip.setUnits, filled, "and doesn't fill it again")
leave(pf)

-- A header moving raid members between buttons in combat.
T.enterCombat()
W.secureCalls = {}
T.hover(r2.frame)
T.check(T.tipLines():find("Member2", 1, true) ~= nil, "raid button 2: Member2")
W.units.raid2 = { name = "Swapped", class = "ROGUE", isPlayer = true, health = 100, maxHealth = 100, level = 60, guid = "Player-swapped" }
T.fire("GROUP_ROSTER_UPDATE")
T.nextFrame()
T.check(tip:IsShown() and T.tipLines():find("Swapped", 1, true) ~= nil, "someone else on the button in combat: their tooltip")
T.eq(#W.secureCalls, 0, "with no protected call")
leave(r2.frame)
T.leaveCombat()

-- Entering and leaving a vehicle while pointing at the player frame.
W.units.vehicle = { name = "Siege Engine", isPlayer = false, health = 1, maxHealth = 1 }
T.hover(pf)
T.eq(tip.unit, "player", "you, before the vehicle")
local realVehicle = _G.UnitHasVehiclePlayerFrameUI
_G.UnitHasVehiclePlayerFrameUI = function() return true end
T.fire("UNIT_ENTERED_VEHICLE", "player")
T.eq(tip.unit, "vehicle", "in the vehicle: the vehicle's tooltip")
T.check(T.tipLines():find("Siege Engine", 1, true) ~= nil, "with its lines")
_G.UnitHasVehiclePlayerFrameUI = function() return false end
T.fire("UNIT_EXITED_VEHICLE", "player")
T.eq(tip.unit, "player", "out of it: yours again")
leave(pf)
_G.UnitHasVehiclePlayerFrameUI = realVehicle
W.units.vehicle = nil

---------------------------------------------------------------------------
-- A forbidden tooltip is never touched
---------------------------------------------------------------------------
tip:Hide()
tip.forbidden = true
local calls = tip.setUnits
T.hover(pf)
T.check(not tip:IsShown(), "forbidden: no tooltip")
T.eq(tip.setUnits, calls, "no SetUnit on a forbidden tooltip")
tip:SetOwner(pf, "ANCHOR_NONE")
tip:Show()
leave(pf)
T.check(tip:IsShown(), "and leaving doesn't hide it")
tip:SetOwner(tf, "ANCHOR_NONE")
tip:Show()
T.fire("PLAYER_TARGET_CHANGED")
T.eq(tip.setUnits, calls, "nor does a redraw fill it")
tip.forbidden = nil
tip:Hide()

T.done("unit_tooltips")
