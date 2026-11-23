-- Larder as a Fettle module (roadmap 1.10): loads through the core, keeps
-- its settings in FettleCharDB, and never touches LarderCharDB. The
-- standalone build's behaviour is covered by tests/run.lua, which loads the
-- same module code through Standalone/Host.lua.
local T = dofile("tests/lib/wow.lua")
T.addon("Fettle_Larder")
local F = T.loadAddon("Fettle")
T.eq(F.Modules.state.Larder.status, "loaded", "Larder module loads")
local ns = T.world.addons.Fettle_Larder.ns
T.check(ns.host and ns.host.isFettle, "Fettle host in use")
T.eq(ns.host.prefix, "Fettle_Larder", "prefix for globals")
T.check(SlashCmdList.FETTLE_LARDER ~= nil, "slash handler under the Fettle prefix")
T.eq(_G.SLASH_FETTLE_LARDER1, "/larder", "/larder kept")
T.check(SlashCmdList.LARDER == nil, "no standalone global")
T.eq(ns.GetDB().order, "stone", "defaults through the host")
ns.GetDB().order = "potion"
T.eq(rawget(FettleCharDB.char, "Larder").order, "potion", "settings stored per character in FettleCharDB")
T.check(LarderCharDB == nil, "standalone saved variable untouched")
T.check(ns.UI.FONTS.body:find("Fettle\\media", 1, true), "fonts from Fettle's theme")
T.check(ns.UI.LOGO:find("Fettle_Larder\\media", 1, true), "logo from the module folder")
T.fire("PLAYER_LOGOUT")
T.saveVariables("FettleDB", "FettleCharDB")
T.eq(T.world.sv.FettleCharDB.char.Larder.order, "potion", "changed value saved")
T.check(T.world.sv.FettleCharDB.char.Larder.enabled == nil, "defaults not saved")
-- The standalone keeps the module off.
T.reset()
T.addon("Fettle_Larder")
T.world.addons.Larder = { meta = {}, enabled = true }
F = T.loadAddon("Fettle")
T.eq(F.Modules.state.Larder.status, "standalone", "standalone Larder keeps the module off")
T.done("larder")
