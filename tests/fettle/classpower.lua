-- Class power (roadmap 2.4).
local T = dofile("tests/lib/wow.lua")
_G.GameTooltip = T.newObject("GameTooltip", "GameTooltip")
Enum.PowerType.HolyPower = 9
Enum.PowerType.Chi = 12
-- Power by type: units[u].pw[type] = { cur, max }.
local Secret = T.Secret
_G.UnitHasVehicleUI = function(u) return u == "player" and T.world.inVehicle == true end
local function pw(u, pt)
    local d = T.world.units[u]
    return d and d.pw and d.pw[pt]
end
_G.UnitPower = function(u, pt) local p = pw(u, pt) return Secret.maybe(T.world.powerSecret, p and p[1] or 0) end
_G.UnitPowerMax = function(u, pt) local p = pw(u, pt) return Secret.maybe(T.world.powerSecret, p and p[2] or 0) end
_G.UnitPowerType = function(u) local d = T.world.units[u] return d and d.powerType or 0, "MANA" end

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
T.eq(cp.pips[1].width, (220 - 2 * 4) / 5, "pips share the width")
T.eq(cp.pips[2].points[1][4], (220 - 2 * 4) / 5 + 2, "with a gap")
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
T.world.powerSecret = false
T.fire("UNIT_POWER_FREQUENT", "player", "COMBO_POINTS")
T.eq(cp.mode, "pips", "back to pips when readable")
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

-- Settings: size and off.
ns.host:GetDB().classPower.width = 120
ns.Apply()
T.eq(cp.frame.width, 120, "width from settings")
T.eq(cp.pips[1].width, (120 - 2 * 2) / 3, "pips placed again")
ns.host:GetDB().classPower.enabled = false
ns.Apply()
T.check(not cp.frame:IsShown(), "hidden when switched off")
T.check(next(cp.events.events) == nil, "no events when switched off")
T.check(F.settingsPages.Units ~= nil, "settings page")

T.done("classpower")
