-- Huddle as Fettle's LFG module (roadmap 1.11): loads through the core,
-- keeps its settings in FettleDB.global.LFG, and uses per-build global names.
-- The standalone build's behaviour is covered by tests/huddle.lua, which
-- loads the same module code through Standalone/Host.lua.
local T = dofile("tests/lib/wow.lua")
T.addon("Fettle_LFG")
local F = T.loadAddon("Fettle")
T.eq(F.Modules.state.LFG.status, "loaded", "LFG module loads")
local ns = T.world.addons.Fettle_LFG.ns
T.check(ns.host.isFettle, "Fettle host in use")
T.check(type(_G.Fettle_LFG_Toggle) == "function", "binding function under the Fettle prefix")
T.check(_G.Huddle_Toggle == nil, "no standalone binding global")
T.eq(_G.SLASH_FETTLE_LFG1, "/huddle", "/huddle kept")
T.check(SlashCmdList.FETTLE_LFG ~= nil and SlashCmdList.HUDDLE == nil, "slash under the Fettle prefix")
T.eq(_G.BINDING_NAME_FETTLE_LFG_TOGGLE ~= nil, true, "binding label defined by the core")
T.eq(ns.GetDB().mode, "replace", "defaults through the host")
ns.GetDB().mode = "beside"
T.eq(rawget(FettleDB.global, "LFG").mode, "beside", "settings stored account-wide in FettleDB")
T.check(HuddleDB == nil, "standalone saved variable untouched")
T.check(ns.UI.LOGO:find("Fettle_LFG\\media", 1, true), "logo from the module folder")
T.fire("PLAYER_LOGOUT")
T.saveVariables("FettleDB", "FettleCharDB")
local saved = T.world.sv.FettleDB.global.LFG
T.eq(saved.mode, "beside", "changed value saved")
T.check(saved.sortKey == nil and saved.filters == nil, "defaults and unchanged filters not saved")
-- The binding in Fettle's Bindings.xml does nothing while the module is off.
local xml = io.open("Fettle/Bindings.xml"):read("*a")
T.check(xml:find("if Fettle_LFG_Toggle then Fettle_LFG_Toggle() end", 1, true), "binding guarded")
T.done("lfg")
