-- Taking over from standalone Huddle and Larder (roadmap 1.13).
local T = dofile("tests/lib/wow.lua")
_G.GameTooltip = T.newObject("GameTooltip", "GameTooltip")

local function setup()
    T.reset()
    _G.GameTooltip = T.newObject("GameTooltip", "GameTooltip")
    T.addon("Fathom_Options")
    T.addon("Fathom_Larder")
    T.addon("Fathom_LFG")
    T.world.addons.Larder = { meta = {}, enabled = true }
    T.world.addons.Huddle = { meta = {}, enabled = true }
    T.modulesOn()
    local F = T.loadAddon("Fathom")
    -- The standalones load after Fathom, with their saved variables.
    T.world.loaded.Larder, T.world.loaded.Huddle = true, true
    _G.LarderCharDB = { order = "potion", ignore = { [118] = true }, enabled = true }
    _G.HuddleDB = { filters = { minLevel = 20 }, mode = "beside" }
    T.login()
    return F
end

local F = setup()
T.eq(F.Modules.state.Larder.status, "standalone", "Larder module kept off")
T.eq(#F.Takeover.Candidates(), 2, "both standalones offered")
T.advance(3.1)
T.check(_G.FathomTakeoverWindow and _G.FathomTakeoverWindow:IsShown(), "prompt shown a few seconds after login")

-- Taking over copies settings, switches the standalones off for this
-- character, and reloads.
local go = _G.FathomTakeoverWindow.go
go.scripts.OnClick(go, "LeftButton")
T.check(T.world.reloaded, "reloaded")
T.eq(FathomCharDB.char.Larder.order, "potion", "Larder settings copied")
T.check(FathomCharDB.char.Larder.ignore[118], "nested settings copied")
T.check(FathomCharDB.char.Larder.ignore ~= LarderCharDB.ignore, "copied, not shared")
T.eq(FathomDB.global.LFG.mode, "beside", "Huddle settings copied")
T.eq(FathomDB.global.LFG.filters.minLevel, 20, "Huddle filters copied")
T.eq(T.world.addons.Larder.enabled, false, "standalone Larder switched off")
T.eq(T.world.addons.Larder.disabledFor, "Tester", "for this character only")
T.check(FathomCharDB.migrated.Larder and FathomCharDB.migrated.Huddle, "remembered")
T.eq(#F.Takeover.Candidates(), 0, "not offered again before the reload")

-- Account-wide settings already in Fathom (another character took over
-- first) are kept.
F = setup()
FathomDB.global.LFG = { mode = "replace" }
F.Takeover.Run(F.Takeover.Candidates())
T.eq(FathomDB.global.LFG.mode, "replace", "existing account settings kept")
T.eq(FathomCharDB.char.Larder.order, "potion", "character settings still copied")

-- Keep them: not offered again at login, but /fathom takeover still can.
F = setup()
T.advance(3.1)
local keep = _G.FathomTakeoverWindow.keep
keep.scripts.OnClick(keep, "LeftButton")
T.check(not _G.FathomTakeoverWindow:IsShown(), "prompt closed")
T.eq(#F.Takeover.Candidates(), 0, "declined ones not offered")
T.eq(#F.Takeover.Candidates(true), 2, "but /fathom takeover lists them")
T.check(T.world.addons.Larder.enabled, "standalone left alone")
SlashCmdList.FATHOM("takeover")
T.check(_G.FathomTakeoverWindow:IsShown(), "/fathom takeover shows the prompt")

-- Unticking one only takes over the other.
F = setup()
T.advance(3.1)
local w = _G.FathomTakeoverWindow
local unticked = 0
for _, child in ipairs(w.children or {}) do
    if rawget(child, "key") == "LFG" then child.scripts.OnClick(child); unticked = unticked + 1 end
end
T.eq(unticked, 1, "found the Huddle switch")
w.go.scripts.OnClick(w.go, "LeftButton")
T.check(T.world.addons.Huddle.enabled ~= false, "unticked Huddle kept")
T.eq(T.world.addons.Larder.enabled, false, "Larder taken over")

-- In combat nothing is copied.
F = setup()
T.enterCombat()
T.eq(F.Takeover.Run(F.Takeover.Candidates()), 0, "no takeover in combat")
T.check(rawget(FathomCharDB.char, "Larder") == nil, "nothing copied in combat")
T.leaveCombat()

-- Round trip: take over, log out (pruned before the modules exist), log in
-- with the standalones off: the modules load and read the copied settings.
F = setup()
F.Takeover.Run(F.Takeover.Candidates())
T.fire("PLAYER_LOGOUT")
T.saveVariables("FathomDB", "FathomCharDB")
local fdb, fcdb = T.world.sv.FathomDB, T.world.sv.FathomCharDB
T.reset()
T.world.sv.FathomDB, T.world.sv.FathomCharDB = fdb, fcdb
_G.GameTooltip = T.newObject("GameTooltip", "GameTooltip")
T.addon("Fathom_Options"); T.addon("Fathom_Larder"); T.addon("Fathom_LFG")
F = T.loadAddon("Fathom")
T.login()
T.eq(F.Modules.state.Larder.status, "loaded", "Larder module on after the reload")
T.eq(F.Modules.state.LFG.status, "ready", "LFG module on after the reload")
F.Modules.LoadReady()
T.eq(T.world.addons.Fathom_Larder.ns.GetDB().order, "potion", "Larder reads the copied setting")
T.check(T.world.addons.Fathom_Larder.ns.GetDB().ignore[118], "and the nested one")
T.eq(T.world.addons.Fathom_LFG.ns.GetDB().filters.minLevel, 20, "LFG reads the copied filters")
T.advance(3.1)
T.check(_G.FathomTakeoverWindow == nil, "no prompt once taken over")

-- A module the player switched off is still offered, and switched on.
T.reset()
_G.GameTooltip = T.newObject("GameTooltip", "GameTooltip")
T.addon("Fathom_Options"); T.addon("Fathom_Larder")
T.world.addons.Larder = { meta = {}, enabled = true }
T.world.sv.FathomDB = { modules = { Larder = false } }
F = T.loadAddon("Fathom")
T.world.loaded.Larder = true
_G.LarderCharDB = { order = "potion" }
T.login()
T.eq(F.Modules.state.Larder.status, "off", "switched off")
T.eq(#F.Takeover.Candidates(), 1, "still offered")
F.Takeover.Run(F.Takeover.Candidates())
T.check(F.Modules.IsEnabled("Larder"), "switched on by the takeover")

-- Taken over before but switched on again: not at login, but the command
-- offers it.
F.Modules.state.Larder = { status = "standalone" }
T.eq(#F.Takeover.Candidates(), 0, "not offered at login again")
T.eq(#F.Takeover.Candidates(true), 1, "/fathom takeover offers it")

-- Enabled but not loaded (out of date): nothing to copy, nothing offered.
T.reset()
_G.GameTooltip = T.newObject("GameTooltip", "GameTooltip")
T.addon("Fathom_Options"); T.addon("Fathom_Larder")
T.world.addons.Larder = { meta = {}, enabled = true }
F = T.loadAddon("Fathom")
T.login()
T.eq(#F.Takeover.Candidates(true), 0, "not offered when it didn't load")

-- SR-4: Fathom's module can't load (out of date, missing): not offered,
-- the standalone stays on, and the command says why.
F = setup()
T.world.addons.Fathom_LFG.loadable = false
T.world.addons.Fathom_LFG.why = "INTERFACE_VERSION"
local list, blocked = F.Takeover.Candidates(true)
T.eq(#list, 1, "only the module that can load is offered")
T.eq(list[1].key, "Larder", "Larder still offered")
T.eq(#blocked, 1, "LFG reported as blocked")
T.eq(blocked[1].why, "INTERFACE_VERSION", "with the reason")
T.world.printed = {}
F.Takeover.Offer(true)
local said = false
for _, line in ipairs(T.world.printed) do
    if line:find("Can't take over Huddle") and line:find("out of date") then said = true end
end
T.check(said, "the command says why Huddle can't be taken over")
F.Takeover.Run({ F.Modules.byKey.LFG })
T.check(T.world.addons.Huddle.enabled ~= false, "Huddle never switched off when LFG can't load")

-- Fathom's module switched off in the AddOns list: offered, and the
-- takeover switches it on.
F = setup()
T.world.addons.Fathom_LFG.enabled = false
T.eq(#F.Takeover.Candidates(), 2, "a switched-off module is still offered")
F.Takeover.Run({ F.Modules.byKey.LFG })
T.check(T.world.addons.Fathom_LFG.enabled, "the takeover switches Fathom's module on")
T.eq(T.world.addons.Fathom_LFG.enabledFor, "Tester", "for this character only")
T.check(T.world.addons.Huddle.enabled == false, "and Huddle off")

-- Per character, through the AddOns API (not the mock's fields): on for
-- everyone but switched off on this character only. The takeover switches it
-- on here, leaves other characters alone, and turns Huddle off here only.
F = setup()
C_AddOns.EnableAddOn("Fathom_LFG")
C_AddOns.DisableAddOn("Fathom_LFG", "Player-1-Tester")
T.eq(C_AddOns.GetAddOnEnableState("Fathom_LFG", "Player-1-Tester"), 0, "off on this character")
F.Takeover.Run({ F.Modules.byKey.LFG })
T.eq(C_AddOns.GetAddOnEnableState("Fathom_LFG", "Player-1-Tester"), 2, "switched on for this character")
T.eq(C_AddOns.GetAddOnEnableState("Fathom_LFG", "Player-1-Other"), 2, "other characters unchanged")
T.eq(C_AddOns.GetAddOnEnableState("Huddle", "Player-1-Tester"), 0, "Huddle off here")
T.eq(C_AddOns.GetAddOnEnableState("Huddle", "Player-1-Other"), 2, "Huddle still on for other characters")
-- Switched back off when it still can't load: for this character only.
F = setup()
C_AddOns.EnableAddOn("Fathom_LFG")
C_AddOns.DisableAddOn("Fathom_LFG", "Player-1-Tester")
T.world.addons.Fathom_LFG.loadable = false
T.eq(F.Takeover.Run({ F.Modules.byKey.LFG }), 0, "nothing taken over")
T.eq(C_AddOns.GetAddOnEnableState("Fathom_LFG", "Player-1-Tester"), 0, "switched back off here")
T.eq(C_AddOns.GetAddOnEnableState("Fathom_LFG", "Player-1-Other"), 2, "still on for other characters")

-- Both switched off and out of date: the client may report "switched off"
-- first. The takeover switches it on, sees it still can't load, switches it
-- back off and leaves Huddle alone.
F = setup()
T.world.addons.Fathom_LFG.enabled = false
T.world.addons.Fathom_LFG.loadable = false
T.eq(F.Takeover.Run({ F.Modules.byKey.LFG }), 0, "nothing taken over")
T.check(T.world.addons.Fathom_LFG.enabled == false, "module switched back off")
T.check(T.world.addons.Huddle.enabled ~= false, "Huddle stays on")

-- Load-on-demand modules that aren't loaded yet count as loadable.
F = setup()
T.check(T.world.addons.Fathom_LFG.loadOnDemand, "LFG is load on demand")
T.check(F.Takeover.ModuleLoadable(F.Modules.byKey.LFG), "not loaded yet is fine")

-- Nothing installed: no prompt, and the command says so.
T.reset()
_G.GameTooltip = T.newObject("GameTooltip", "GameTooltip")
T.addon("Fathom_Options")
F = T.loadAddon("Fathom")
T.login()
T.advance(3.1)
T.check(_G.FathomTakeoverWindow == nil, "no prompt without standalones")
T.check(not F.Takeover.Offer(true), "nothing to offer")
T.done("takeover")
