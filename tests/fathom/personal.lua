-- The personal resource bar (roadmap 5.8): your own health and power on
-- the core's bar pieces, off by default, shown always, in combat or with a
-- target, moved in Edit Mode; the game's Personal Resource Display hidden
-- through its CVar only, and given back.
local T = dofile("tests/lib/wow.lua")
_G.GameTooltip = T.newObject("GameTooltip", "GameTooltip")
_G.PlayerFrame = T.newObject("Frame", "PlayerFrame", UIParent)
T.world.units.player = { name = "Tester", class = "PRIEST", isPlayer = true, health = 800, maxHealth = 1000,
    power = 500, maxPower = 1000, powerType = 0, level = 60 }
T.world.cvars.nameplateShowSelf = "1" -- the player has the game's display on
T.addon("Fathom_Units")
local F = T.loadAddon("Fathom", { modulesOn = true })
T.login()
T.eq(F.Modules.state.Units.status, "loaded", "Units module loads")
local ns = T.world.addons.Fathom_Units.ns
local P = ns.Personal
local db = ns.host:GetDB()

-- Off by default: nothing made, nothing registered, the game's untouched.
T.eq(db.personal.enabled, false, "off by default")
T.eq(ns.Which("personal"), "game", "the game's by default")
T.eq(P.Bar(), nil, "no frame made while off")
T.eq(_G.FathomUnits_Personal, nil, "no named frame either")
T.check(not pcall(F.EditMode.Position, "Units.personal"), "no mover while off")
T.eq(T.world.cvars.nameplateShowSelf, "1", "the game's display left alone")

-- Fathom's: made, placed below the middle, shown, fed straight from the game.
ns.SetWhich("personal", "fathom")
local bar = P.Bar()
T.check(bar ~= nil, "made when switched on")
local f = bar.frame
T.check(f:IsShown(), "shown (always)")
local point, x, y = F.EditMode.Position("Units.personal")
T.eq(point .. "," .. x .. "," .. y, "CENTER,0,-64", "movable in Edit Mode, below the middle of the screen")
T.eq(f.width, 160, "width from settings")
T.eq(f.height, 10 + 6 + 3, "health, power and three 1 px gaps")
T.eq(bar.health.value, 800, "health")
T.check(bar.health.secretAspects.BarValue, "health bar fed the (secret) value as it is")
T.eq(bar.power.value, 500, "power")
T.eq(f.mouse, false, "takes no clicks")

-- The game's display: hidden through its own setting, kept per character.
T.eq(T.world.cvars.nameplateShowSelf, "0", "the game's display turned off")
T.eq(ns.host:GetCharDB().showSelfWas, "1", "the player's value kept")

-- Health and power events: queued, drawn once at the next frame.
T.world.units.player.health = 600
T.fire("UNIT_HEALTH", "player")
T.fire("UNIT_HEALTH", "player")
T.eq(bar.health.value, 800, "not drawn at the event")
T.check(Fathom.UnitBars.FlushPending(), "queued")
T.nextFrame()
T.eq(bar.health.value, 600, "drawn at the next frame")
T.world.units.player.power = 200
T.fire("UNIT_POWER_FREQUENT", "player", "MANA")
T.nextFrame()
T.eq(bar.power.value, 200, "power follows")
T.check(f.events and f.events.UNIT_HEALTH, "health events while shown")

-- In combat only.
db.personal.show = "combat"
ns.Apply()
T.check(not f:IsShown(), "combat only: hidden out of combat")
T.check(not (f.events and f.events.UNIT_HEALTH), "no health events while hidden")
T.world.units.player.health = 500
T.fire("UNIT_HEALTH", "player")
T.check(not bar.queued, "nothing queued while hidden")
T.enterCombat()
T.check(f:IsShown(), "shown in combat")
T.eq(bar.health.value, 500, "and drawn in full when it shows")
T.leaveCombat()
T.check(not f:IsShown(), "hidden after combat")

-- With a target or in combat.
db.personal.show = "target"
ns.Apply()
T.check(not f:IsShown(), "no target, out of combat: hidden")
T.world.units.target = { name = "Dummy", health = 10, maxHealth = 10 }
T.fire("PLAYER_TARGET_CHANGED")
T.check(f:IsShown(), "shown with a target")
T.world.units.target = nil
T.fire("PLAYER_TARGET_CHANGED")
T.check(not f:IsShown(), "hidden when the target goes")
T.enterCombat()
T.check(f:IsShown(), "shown in combat with no target")
T.leaveCombat()

-- Edit Mode shows it whatever the setting, so it can be placed.
F.bus.Fire("EDIT_MODE", true)
T.check(f:IsShown(), "shown in Edit Mode")
F.bus.Fire("EDIT_MODE", false)
T.check(not f:IsShown(), "hidden again after")
db.personal.show = "always"

-- Sizes from the settings.
db.personal.width, db.personal.height, db.personal.showPower = 240, 14, false
ns.Apply()
T.eq(f.width, 240, "new width")
T.eq(f.height, 16, "no power bar: health and two gaps")
T.check(not bar.power:IsShown(), "power bar hidden")
db.personal.showPower = true

-- Both: Fathom's shown and the game's setting given back at once.
ns.SetWhich("personal", "both")
T.check(f:IsShown(), "both: Fathom's shown")
T.eq(T.world.cvars.nameplateShowSelf, "1", "both: the game's display given back")
T.eq(ns.host:GetCharDB().showSelfWas, nil, "nothing kept any more")

-- Neither: in combat, the setting waits for combat to end.
T.enterCombat()
ns.SetWhich("personal", "none")
T.check(not f:IsShown(), "neither: Fathom's hidden at once, even in combat (a plain frame)")
T.eq(T.world.cvars.nameplateShowSelf, "1", "the game's setting not changed in combat")
T.leaveCombat()
T.eq(T.world.cvars.nameplateShowSelf, "0", "changed when combat ends")
T.check(not (bar.events.events and bar.events.events.PLAYER_REGEN_DISABLED), "no visibility events while off")

-- The player's own "off" is never saved over: nothing kept, nothing changed back.
ns.SetWhich("personal", "game")
T.eq(T.world.cvars.nameplateShowSelf, "1", "the game's: given back")
T.world.cvars.nameplateShowSelf = "0"
ns.SetWhich("personal", "fathom")
T.eq(ns.host:GetCharDB().showSelfWas, nil, "already off: nothing kept")
ns.SetWhich("personal", "game")
T.eq(T.world.cvars.nameplateShowSelf, "0", "and left off")

-- Theme changes restyle it.
ns.SetWhich("personal", "fathom")
F.bus.Fire("THEME_CHANGED")
T.eq(f.bg.color[1], F.Themes.builtin.raidsage.line[1], "theme line colour")

-- The settings page: its tab, the four choices, the show choices.
local entry, show, tab
for _, e in ipairs(F.settingsPages.Units.options) do
    if e.label == "Resource bar shown" then entry = e end
    if e.key == "personal.show" then show = e end
    if e.type == "tab" and e.text == "Personal resource bar" then tab = e end
end
T.check(tab ~= nil, "its own tab")
T.eq(entry and #entry.choices, 4, "Fathom's, the game's, both, neither")
T.check(entry.tip:find("Options > Combat", 1, true) and entry.tip:find(F.NAME .. " turns that option off", 1, true), "says where the game's is, with the name from ns.NAME")
T.eq(show and #show.choices, 3, "always, in combat, with a target")

-- Units switched off this session (it won't load next time): the
-- player's own setting goes back at logout.
T.world.cvars.nameplateShowSelf = "1"
ns.SetWhich("personal", "fathom")
T.eq(T.world.cvars.nameplateShowSelf, "0", "hidden again")
local realEnabled = F.Modules.IsEnabled
F.Modules.IsEnabled = function(key) return key ~= "Units" end
T.fire("PLAYER_LOGOUT")
F.Modules.IsEnabled = realEnabled
T.eq(T.world.cvars.nameplateShowSelf, "1", "given back at logout when Units is switched off")

-- No game display on this client (no CVar): only on or off.
T.reset()
_G.GameTooltip = T.newObject("GameTooltip", "GameTooltip")
T.world.units.player = { name = "Tester", class = "PRIEST", isPlayer = true, health = 800, maxHealth = 1000,
    power = 500, maxPower = 1000, powerType = 0, level = 60 }
T.addon("Fathom_Units")
F = T.loadAddon("Fathom", { modulesOn = true })
T.login()
ns = T.world.addons.Fathom_Units.ns
T.check(not ns.Personal.GameHasDisplay(), "no CVar: no game display")
for _, e in ipairs(F.settingsPages.Units.options) do
    if e.label == "Resource bar shown" then entry = e end
end
T.eq(#entry.choices, 2, "on or off only")
entry.set("fathom")
T.check(ns.Personal.Bar().frame:IsShown(), "switched on")
T.eq(T.world.cvars.nameplateShowSelf, nil, "no CVar written")

T.done("personal")
