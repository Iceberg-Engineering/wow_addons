-- Class power (roadmap 2.4).
local T = dofile("tests/lib/wow.lua")
-- Every game frame this suite hides is checked against what its code calls
-- on its parent (tests/lib/parents.lua), before each reset and at the end.
T.auditHeld = true
_G.GameTooltip = T.newObject("GameTooltip", "GameTooltip")
Enum.PowerType.HolyPower = 9
Enum.PowerType.Chi = 12
-- Power by type: units[u].pw[type] = { cur, max }.
local Secret = T.Secret
local function pw(u, pt)
    local d = T.world.units[u]
    return d and d.pw and d.pw[pt]
end
_G.UnitPower = function(u, pt) local p = pw(u, pt) return Secret.maybe(T.world.powerSecret or T.world.countSecret, p and p[1] or 0) end
_G.UnitPowerMax = function(u, pt) local p = pw(u, pt) return Secret.maybe(T.world.powerSecret, p and p[2] or 0) end
_G.UnitPowerType = function(u) local d = T.world.units[u] return d and d.powerType or 0, "MANA" end

_G.PlayerFrame = T.newObject("Frame", "PlayerFrame", UIParent)
_G.PaladinPowerBarFrame = T.newObject("Frame", "PaladinPowerBarFrame", _G.PlayerFrame)
_G.PaladinPowerBarFrame:RegisterEvent("UNIT_POWER_FREQUENT")
T.world.units.player = { name = "Tester", class = "ROGUE", isPlayer = true, health = 10, maxHealth = 10,
    powerType = 3, pw = { [4] = { 2, 5 } } }
T.addon("Fettle_Units")
local F = T.loadAddon("Fettle", { modulesOn = true })
T.login()
local ns = T.world.addons.Fettle_Units.ns
local cp = ns.classPower

local function lit()
    local n, placed = 0, 0
    for _, p in ipairs(cp.pips) do
        if p.bg:IsShown() then placed = placed + 1 end
        if p:IsShown() then n = n + 1 end
    end
    return n, placed
end

-- A rogue: five pips, two lit.
T.check(cp.frame:IsShown(), "shown for a rogue")
T.eq(cp.mode, "pips", "readable: pips")
local n, placed = lit()
T.eq(placed, 5, "one pip per combo point")
T.eq(n, 2, "two lit")
T.eq(cp.pips[1].width, math.floor((220 - 2 * 4) / 5), "pips share the width, in whole pixels")
T.eq(cp.pips[2].points[1][4], math.floor((220 - 2 * 4) / 5) + 2, "with a gap")
T.check(F.EditMode.Position("Units.classPower") ~= nil, "moved in Edit Mode")

T.world.units.player.pw[4][1] = 5
T.fire("UNIT_POWER_FREQUENT", "player", "COMBO_POINTS")
n = lit()
T.eq(n, 5, "updates on power events")
T.world.units.player.pw[4] = { 1, 6 }
T.fire("UNIT_MAXPOWER", "player")
n, placed = lit()
T.eq(placed, 6, "more pips when the most goes up")
T.eq(n, 1, "and lit to match")

-- Secret: one bar fed the values, no pips.
T.world.powerSecret = true
T.fire("UNIT_POWER_FREQUENT", "player", "COMBO_POINTS")
T.eq(cp.mode, "bar", "secret: a bar")
T.check(cp.bar:IsShown(), "bar shown")
T.check(cp.bar.secretAspects.BarValue, "bar fed the secret value")
T.eq(cp.bar.value, 1, "value")
T.eq(cp.bar.max, 6, "max")
n, placed = lit()
T.eq(placed + n, 0, "no pips with secrets")
local marks = 0
for _, m in ipairs(cp.marks) do if m:IsShown() then marks = marks + 1 end end
T.eq(marks, 0, "no dividers when the most is secret")
-- A secret count with a readable most: dividers between the points.
T.world.powerSecret = false
T.world.countSecret = true
T.fire("UNIT_POWER_FREQUENT", "player", "COMBO_POINTS")
marks = 0
for _, m in ipairs(cp.marks) do if m:IsShown() then marks = marks + 1 end end
T.eq(cp.mode, "bar", "secret count: a bar")
T.eq(marks, 5, "with a divider between each of the 6 points")
T.world.countSecret = false
T.fire("UNIT_POWER_FREQUENT", "player", "COMBO_POINTS")
T.eq(cp.mode, "pips", "back to pips when readable")
-- Only the shown power's events count.
local updates = 0
local real = cp.Update
cp.Update = function(...) updates = updates + 1 return real(...) end
T.fire("UNIT_POWER_FREQUENT", "player", "ENERGY")
T.eq(updates, 0, "energy ticks are skipped")
T.fire("UNIT_POWER_FREQUENT", "player", "COMBO_POINTS")
T.eq(updates, 1, "combo point changes aren't")
T.fire("UNIT_POWER_POINT_CHARGE", "player")
T.eq(updates, 2, "charged combo points update too")
cp.Update = nil
-- Theme changes restyle the pips.
F.Themes.Set("neutral")
T.eq(cp.pips[1].color[1], F.Themes.builtin.neutral.accent[1], "pips in the new accent")
T.eq(cp.pips[1].bg.color[1], F.Themes.builtin.neutral.surface[1], "on the new surface")
F.Themes.Set("raidsage")
T.check(not cp.bar:IsShown(), "bar hidden again")

-- No class power: a priest.
T.world.units.player.class = "PRIEST"
T.fire("PLAYER_ENTERING_WORLD")
T.check(not cp.frame:IsShown(), "hidden for a class without one")

-- Druids only in cat form (energy).
T.world.units.player.class = "DRUID"
T.world.units.player.powerType = 0
T.fire("UPDATE_SHAPESHIFT_FORM")
T.check(not cp.frame:IsShown(), "druid out of cat form: hidden")
T.world.units.player.powerType = 3
T.fire("UNIT_DISPLAYPOWER", "player")
T.check(cp.frame:IsShown(), "druid in cat form: shown")

-- Monks only as Windwalker.
T.world.units.player.class = "MONK"
T.world.units.player.pw[12] = { 3, 5 }
T.world.player.spec = 1
T.fire("PLAYER_SPECIALIZATION_CHANGED", "player")
T.check(not cp.frame:IsShown(), "brewmaster: hidden")
T.world.player.spec = 3
T.fire("PLAYER_SPECIALIZATION_CHANGED", "player")
T.check(cp.frame:IsShown(), "windwalker: shown")
n = lit()
T.eq(n, 3, "chi lit")

-- Mages only as Arcane.
T.world.units.player.class = "MAGE"
T.world.units.player.pw[16] = { 2, 4 }
T.world.player.spec = 2
T.fire("PLAYER_SPECIALIZATION_CHANGED", "player")
T.check(not cp.frame:IsShown(), "fire mage: hidden")
T.world.player.spec = 1
T.fire("PLAYER_SPECIALIZATION_CHANGED", "player")
T.check(cp.frame:IsShown(), "arcane mage: shown")

-- A paladin with no holy power yet (max 0): hidden.
T.world.units.player.class = "PALADIN"
T.fire("PLAYER_ENTERING_WORLD")
T.check(not cp.frame:IsShown(), "nothing to show while the most is 0")
T.world.units.player.pw[9] = { 0, 3 }
T.fire("UNIT_MAXPOWER", "player")
n, placed = lit()
T.check(cp.frame:IsShown() and placed == 3 and n == 0, "three empty pips")

-- In a vehicle: hidden.
T.world.inVehicle = true
T.fire("UNIT_ENTERED_VEHICLE", "player")
T.check(not cp.frame:IsShown(), "hidden in a vehicle")
T.world.inVehicle = false
T.fire("UNIT_EXITED_VEHICLE", "player")
T.check(cp.frame:IsShown(), "back after the vehicle")

-- Dividers sit between the points (secret count, readable most of 3).
T.world.countSecret = true
T.fire("UNIT_POWER_FREQUENT", "player", "HOLY_POWER")
T.check(cp.marks[1]:IsShown() and cp.marks[2]:IsShown() and not cp.marks[3]:IsShown(), "two dividers for three points")
T.eq(cp.marks[1].points[1][4], 220 / 3 - 1, "a third of the way, centred")
T.eq(cp.marks[1].color[1], F.Themes.builtin.raidsage.bg[1], "in the background colour")
T.world.countSecret = false
T.fire("UNIT_POWER_FREQUENT", "player", "HOLY_POWER")
-- A seat change into a vehicle frame (VEHICLE_UPDATE only).
T.world.inVehicle = true
T.fire("VEHICLE_UPDATE")
T.check(not cp.frame:IsShown(), "VEHICLE_UPDATE checks the vehicle too")
T.world.inVehicle = false
T.fire("VEHICLE_UPDATE")
-- New clients: the spec from C_SpecializationInfo only.
local oldGet = _G.GetSpecialization
_G.GetSpecialization = nil
T.world.units.player.class = "MAGE"
T.world.player.spec = 1
T.fire("PLAYER_SPECIALIZATION_CHANGED", "player")
T.check(cp.frame:IsShown(), "spec found without the old global")
_G.GetSpecialization = oldGet
T.world.units.player.class = "PALADIN"
T.fire("PLAYER_ENTERING_WORLD")

-- Keeping the game's bar asks the hider for nothing.
local asked
local realApply = ns.Hide.Apply
ns.Hide.Apply = function(units) asked = units return realApply(units) end
ns.host:GetDB().classPower.hideGame = false
ns.Apply()
T.check(not asked.classPower, "game's bar kept when asked")
ns.host:GetDB().classPower.hideGame = true
ns.Apply()
T.check(asked.classPower, "and hidden by default")
ns.Hide.Apply = realApply

-- Settings: size and off.
ns.host:GetDB().classPower.width = 120
ns.Apply()
T.eq(cp.frame.width, 120, "width from settings")
T.eq(cp.pips[1].width, math.floor((120 - 2 * 2) / 3), "pips placed again")
ns.host:GetDB().classPower.enabled = false
ns.Apply()
T.check(not cp.frame:IsShown(), "hidden when switched off")
T.check(next(cp.events.events) == nil, "no events when switched off")
T.check(F.settingsPages.Units ~= nil, "settings page")
-- A class without class power listens for nothing.
T.world.units.player.class = "PRIEST"
ns.host:GetDB().classPower.enabled = true
ns.Apply()
T.check(next(cp.events.events) == nil, "a priest registers no class power events")
-- The game's class power bar is hidden (it stays in the player frame).
T.check(not _G.PaladinPowerBarFrame:IsShown(), "game's bar hidden")
T.check(_G.PaladinPowerBarFrame.parent ~= _G.PlayerFrame, "and moved out of the player frame (it would be shown again there)")
T.check(next(_G.PaladinPowerBarFrame.events) == nil, "and stops listening")

T.done("classpower")
