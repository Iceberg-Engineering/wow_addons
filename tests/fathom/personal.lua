-- The personal resource bar (roadmap 5.8): your own health and power on
-- the core's bar pieces, off by default, shown always, in combat or with a
-- target, moved in Edit Mode; the game's Personal Resource Display hidden
-- through its CVar only (the core's KeepCVar), and given back.
local T = dofile("tests/lib/wow.lua")
local F, ns

-- A login (or a reload, with sv = the saved variables): perChar says
-- whether the game keeps nameplateShowSelf per character (GetCVarInfo).
-- opts.cvar: its value at login (nil: no such CVar); opts.unitsOff: Units
-- switched off; opts.combat: logging in in combat; opts.rule: the game
-- rule PersonalResourceDisplayDisabled active.
local function boot(opts)
    opts = opts or {}
    T.reset()
    if opts.sv then T.world.sv = opts.sv end
    _G.GameTooltip = T.newObject("GameTooltip", "GameTooltip")
    _G.PlayerFrame = T.newObject("Frame", "PlayerFrame", UIParent)
    T.world.units.player = { name = "Tester", class = "PRIEST", isPlayer = true, health = 800, maxHealth = 1000,
        power = 500, maxPower = 1000, powerType = 0, level = 60 }
    T.world.cvars.nameplateShowSelf = opts.cvar
    _G.C_CVar.GetCVarInfo = function(name)
        local v = T.world.cvars[name]
        if v == nil then return nil end
        return v, "0", not opts.perChar, opts.perChar == true, false, false, false
    end
    _G.Enum.GameRule = { PersonalResourceDisplayDisabled = 77 }
    _G.C_GameRules = { IsGameRuleActive = function(rule) return rule == 77 and opts.rule == true end }
    T.world.combat = opts.combat == true
    T.addon("Fathom_Units")
    if opts.unitsOff then
        T.world.sv.FathomDB = T.world.sv.FathomDB or {}
        T.world.sv.FathomDB.modules = T.world.sv.FathomDB.modules or {}
        T.world.sv.FathomDB.modules.Units = false
        F = T.loadAddon("Fathom")
    else
        F = T.loadAddon("Fathom", { modulesOn = true })
    end
    T.login()
    ns = T.world.addons.Fathom_Units and T.world.addons.Fathom_Units.ns
end
-- Log out and keep what would be saved.
local function logout()
    T.fire("PLAYER_LOGOUT")
    T.saveVariables("FathomDB", "FathomCharDB")
    return T.world.sv
end

boot({ cvar = "1" }) -- the player has the game's display on, kept account-wide
T.eq(F.Modules.state.Units.status, "loaded", "Units module loads")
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
T.eq(point .. "," .. x .. "," .. y, "CENTER,0,-52", "movable in Edit Mode, below the middle of the screen")
T.eq(f.width, 160, "width from settings")
T.eq(f.height, 10 + 6 + 3, "health, power and three 1 px gaps")
T.eq(bar.health.value, 800, "health")
T.check(bar.health.secretAspects.BarValue, "health bar fed the (secret) value as it is")
T.eq(bar.power.value, 500, "power")
T.eq(f.mouse, false, "takes no clicks")

T.eq(bar.power.barColor[1], F.Themes.builtin.raidsage.mana[1], "mana colour (the theme's)")
T.world.powerSecret = true
T.fire("UNIT_POWER_FREQUENT", "player", "MANA")
T.nextFrame()
T.check(bar.power.secretAspects.BarValue, "power bar fed the (secret) value as it is")
T.world.powerSecret = nil

-- The game's display: hidden through its own setting, kept account-wide
-- (the game keeps this CVar for the account here).
T.eq(T.world.cvars.nameplateShowSelf, "0", "the game's display turned off")
T.eq(F.KeepCVar.Kept("nameplateShowSelf"), "1", "the player's value kept")
T.eq(rawget(F.DB.account.keptCVars, "nameplateShowSelf").value, "1", "account-wide")
T.eq(rawget(F.DB.char, "keptCVars") and rawget(F.DB.char.keptCVars, "nameplateShowSelf"), nil, "not per character")

-- A new display power (a druid's form): the bar's colour changes.
T.world.units.player.powerType = 1
T.fire("UNIT_DISPLAYPOWER", "player")
T.nextFrame()
T.eq(bar.power.barColor[1], 0.85, "rage colour")
T.world.units.player.powerType = 0
T.fire("UNIT_DISPLAYPOWER", "player")
T.nextFrame()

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
T.eq(F.KeepCVar.Kept("nameplateShowSelf"), nil, "nothing kept any more")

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
T.eq(F.KeepCVar.Kept("nameplateShowSelf"), nil, "already off: nothing kept")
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

T.check(entry.tip:find("undone the next time you log in", 1, true), "says a re-ticked game option is undone")

-- Only a change of the choice touches the game's option: the player ticks
-- it again while Fathom's hides it, and other settings or an apply leave
-- it alone.
T.eq(ns.Which("personal"), "fathom", "Fathom's")
T.world.cvars.nameplateShowSelf = "1"
db.personal.width = 200
ns.Apply()
T.eq(T.world.cvars.nameplateShowSelf, "1", "the player's own tick kept on another change")

-- A profile switch: hidden in one, the game's in the other.
F.DB.CreateProfile("Healer")
F.DB.char.override = "Healer"
F.SetProfileChanged()
T.eq(ns.Which("personal"), "game", "the new profile: the game's")
T.eq(T.world.cvars.nameplateShowSelf, "1", "the game's option given back (nothing new kept)")
ns.host:GetDB().personal.enabled, ns.host:GetDB().personal.hideGame = true, true
ns.Apply()
T.eq(T.world.cvars.nameplateShowSelf, "0", "hidden in this profile")
F.DB.char.override = false
F.SetProfileChanged()
T.eq(ns.Which("personal"), "fathom", "back to the first profile: hidden there too")
T.eq(T.world.cvars.nameplateShowSelf, "0", "no change: nothing applied")
F.DB.char.override = "Healer"
F.SetProfileChanged()
ns.host:GetDB().personal.enabled, ns.host:GetDB().personal.hideGame = false, false
ns.Apply()
T.eq(T.world.cvars.nameplateShowSelf, "1", "a profile with the game's gives it back")
F.DB.char.override = false
F.SetProfileChanged()
T.eq(T.world.cvars.nameplateShowSelf, "0", "and one hiding it hides it")

-- The settings: a note when the game's is chosen but its option is off;
-- "Power bar height" greyed with the power bar off.
local note, height
for _, e in ipairs(F.settingsPages.Units.options) do
    if e.type == "text" and e.variants and e.variants[1]:find("Options > Combat", 1, true) then note = e end
    if e.key == "personal.powerHeight" then height = e end
end
local w = { SetText = function(self, t) self.text = t end }
note.refresh(w)
T.eq(w.text, "", "hidden by Fathom: no note")
ns.SetWhich("personal", "both")
T.world.cvars.nameplateShowSelf = "0"
note.refresh(w)
T.eq(w.text, note.variants[1], "the game's chosen, its option off: the note")
T.world.cvars.nameplateShowSelf = "1"
note.refresh(w)
T.eq(w.text, "", "its option on: no note")
T.check(height.enabledWhen(), "power bar height: on with the power bar")
ns.host:GetDB().personal.showPower = false
T.check(not height.enabledWhen(), "greyed with the power bar off")
T.check(height.whyNot():find("Power bar", 1, true), "saying why")
ns.host:GetDB().personal.showPower = true
ns.SetWhich("personal", "game")
T.check(not height.enabledWhen(), "greyed without Fathom's bar")

-- Units switched off this session (it won't load next time): the
-- player's own setting goes back at logout, out of combat.
ns.SetWhich("personal", "fathom")
T.eq(T.world.cvars.nameplateShowSelf, "0", "hidden again")
local realEnabled = F.Modules.IsEnabled
F.Modules.IsEnabled = function(key) return key ~= "Units" end
T.world.combat = true
T.fire("PLAYER_LOGOUT")
T.eq(T.world.cvars.nameplateShowSelf, "0", "not at a logout in combat")
T.world.combat = false
T.fire("PLAYER_LOGOUT")
F.Modules.IsEnabled = realEnabled
T.eq(T.world.cvars.nameplateShowSelf, "1", "given back at logout when Units is switched off")

-- A reload while hidden: the CVar is "0" already and the kept "1" stays.
boot({ cvar = "1" })
ns.SetWhich("personal", "fathom")
local sv = logout()
T.eq(T.world.cvars.nameplateShowSelf, "0", "hidden at logout")
boot({ sv = sv, cvar = "0" })
T.eq(ns.Which("personal"), "fathom", "still Fathom's after the reload")
T.eq(F.KeepCVar.Kept("nameplateShowSelf"), "1", "the player's value still kept")
T.eq(T.world.cvars.nameplateShowSelf, "0", "still hidden")
ns.SetWhich("personal", "game")
T.eq(T.world.cvars.nameplateShowSelf, "1", "given back after the reload")

-- Units not loaded next time (switched off, or off in the game's AddOns
-- list): the core gives it back at login, out of combat.
boot({ cvar = "1" })
ns.SetWhich("personal", "fathom")
sv = logout()
boot({ sv = sv, cvar = "0", unitsOff = true, combat = true })
T.check(ns == nil or F.Modules.state.Units.status ~= "loaded", "Units not loaded")
T.eq(T.world.cvars.nameplateShowSelf, "0", "in combat: waits")
T.leaveCombat()
T.eq(T.world.cvars.nameplateShowSelf, "1", "given back by the core when combat ends")
T.eq(F.KeepCVar.Kept("nameplateShowSelf"), nil, "and forgotten")

-- Per character when the game keeps the CVar per character.
boot({ cvar = "1", perChar = true })
ns.SetWhich("personal", "fathom")
T.eq(rawget(F.DB.char.keptCVars, "nameplateShowSelf").value, "1", "kept per character")
T.eq(rawget(F.DB.account, "keptCVars") and rawget(F.DB.account.keptCVars, "nameplateShowSelf"), nil, "not account-wide")
sv = logout()
boot({ sv = sv, cvar = "0", perChar = true, unitsOff = true })
T.eq(T.world.cvars.nameplateShowSelf, "1", "given back at login without Units, per character too")

-- Logging in in combat: the combat flag is set at PLAYER_ENTERING_WORLD.
boot({ cvar = "1" })
ns.host:GetDB().personal.show = "combat"
ns.SetWhich("personal", "fathom")
local pf = ns.Personal.Bar().frame
T.check(not pf:IsShown(), "combat only, out of combat: hidden")
T.world.combat = true
T.fire("PLAYER_ENTERING_WORLD", false, true)
T.check(pf:IsShown(), "in combat after a loading screen: shown")

-- First made while Edit Mode is open: shown, with its outline; switched
-- off there, both go.
boot({ cvar = "1" })
EventRegistry:TriggerEvent("EditMode.Enter")
ns.host:GetDB().personal.show = "combat"
ns.SetWhich("personal", "fathom")
pf = ns.Personal.Bar().frame
T.check(pf:IsShown(), "made in Edit Mode: shown whatever the setting")
local overlay = F.EditMode.Overlay("Units.personal")
T.check(overlay ~= nil and overlay:IsShown(), "with its outline")
ns.SetWhich("personal", "game")
T.check(not pf:IsShown(), "switched off in Edit Mode: hidden")
T.check(not overlay:IsShown(), "and no outline")
EventRegistry:TriggerEvent("EditMode.Exit")
EventRegistry:TriggerEvent("EditMode.Enter")
T.check(not overlay:IsShown(), "no outline the next time Edit Mode opens while it is off")
ns.SetWhich("personal", "fathom")
T.check(overlay:IsShown(), "back when switched on")
EventRegistry:TriggerEvent("EditMode.Exit")

-- The game rule turning the game's display off: only on or off.
boot({ cvar = "0", rule = true })
T.check(not ns.Personal.GameHasDisplay(), "game rule: no game display")

-- No game display on this client (no CVar): only on or off.
boot({})
T.check(not ns.Personal.GameHasDisplay(), "no CVar: no game display")
for _, e in ipairs(F.settingsPages.Units.options) do
    if e.label == "Resource bar shown" then entry = e end
end
T.eq(#entry.choices, 2, "on or off only")
entry.set("fathom")
T.check(ns.Personal.Bar().frame:IsShown(), "switched on")
T.eq(T.world.cvars.nameplateShowSelf, nil, "no CVar written")

T.done("personal")
