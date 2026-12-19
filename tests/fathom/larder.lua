-- Larder as a Fathom module (roadmap 1.10): loads through the core, keeps
-- its settings in FathomCharDB, and never touches LarderCharDB. Larder's
-- own behaviour is covered by tests/larder.lua, which runs every case
-- against both this module and the standalone build.
local T = dofile("tests/lib/wow.lua")
T.addon("Fathom_Larder")
local F = T.loadAddon("Fathom", { modulesOn = true })
T.eq(F.Modules.state.Larder.status, "loaded", "Larder module loads")
local ns = T.world.addons.Fathom_Larder.ns
T.check(ns.host and ns.host.isFathom, "Fathom host in use")
T.eq(ns.host.prefix, "Fathom_Larder", "prefix for globals")
T.check(SlashCmdList.FATHOM_LARDER ~= nil, "slash handler under the Fathom prefix")
T.eq(_G.SLASH_FATHOM_LARDER1, "/larder", "/larder kept")
T.check(SlashCmdList.LARDER == nil, "no standalone global")
T.eq(ns.GetDB().order, "stone", "defaults through the host")
ns.GetDB().order = "potion"
T.eq(rawget(FathomCharDB.char, "Larder").order, "potion", "settings stored per character in FathomCharDB")
T.check(LarderCharDB == nil, "standalone saved variable untouched")
T.check(ns.UI.FONTS.body:find("Fathom\\media", 1, true), "fonts from Fathom's theme")
T.check(ns.UI.LOGO:find("Fathom_Larder\\media", 1, true), "logo from the module folder")
-- A font file the game refuses: the module falls back to the game font.
T.world.refusedFonts[ns.UI.FONTS.body] = true
local fs = CreateFrame("Frame"):CreateFontString()
ns.UI.setFont(fs, "body", 12)
T.eq((fs:GetFont()), STANDARD_TEXT_FONT, "refused font falls back to the game font")
T.world.refusedFonts[ns.UI.FONTS.body] = nil
-- About shows this build's version (Fathom's), not standalone Larder's.
T.world.addons.Fathom_Larder.meta = T.world.addons.Fathom_Larder.meta or {}
T.world.addons.Fathom_Larder.meta.Version = "0.1.0"
T.world.addons.Larder = { meta = { Version = "0.2.1" }, enabled = false }
local opened = pcall(ns.ToggleConfig)
T.check(opened, "config window opens")
local version
for _, f in ipairs(T.frames) do
    if f.text and type(f.text) == "string" and f.text:find("^v%d") then version = f.text end
end
T.eq(version, "v0.1.0 (in Fathom)", "About shows Fathom's build version")
T.world.addons.Larder = nil
T.fire("PLAYER_LOGOUT")
T.saveVariables("FathomDB", "FathomCharDB")
T.eq(T.world.sv.FathomCharDB.char.Larder.order, "potion", "changed value saved")
T.check(T.world.sv.FathomCharDB.char.Larder.enabled == nil, "defaults not saved")
-- The standalone keeps the module off.
T.reset()
T.addon("Fathom_Larder")
T.world.addons.Larder = { meta = {}, enabled = true }
F = T.loadAddon("Fathom", { modulesOn = true })
T.eq(F.Modules.state.Larder.status, "standalone", "standalone Larder keeps the module off")
-- Switched on after login: starts without waiting for login events.
T.reset()
T.addon("Fathom_Larder")
T.world.sv.FathomDB = { modules = { Larder = false } }
F = T.loadAddon("Fathom", { modulesOn = true })
T.login()
T.check(F.Modules.state.Larder.status ~= "loaded", "Larder off at login")
T.eq(F.Modules.SetEnabled("Larder", true), "loaded", "switched on mid-session")
local computed = 0
T.world.addons.Fathom_Larder.ns.Core.Compute = function() computed = computed + 1 return {} end
T.advance(1)
T.check(computed > 0, "macros updated without another loading screen")

-- The open tab stays marked when the window opens again and the theme changes.
local lns = T.world.addons.Fathom_Larder.ns
lns.ShowConfig()
local cfg = lns.GetConfigFrame()
cfg:SetTab("buff")
cfg:Hide()
lns.ShowConfig()
T.advance(0.5) -- the font retries
local function inked(fs) return fs.textColor[1] == F.theme.text[1] and fs.textColor[2] == F.theme.text[2] end
T.check(inked(cfg.tabs.buff.label), "the open tab is still marked after reopening")
T.check(not inked(cfg.tabs.settings.label), "and the others aren't")
F.Themes.Set(F.theme.key == "neutral" and "raidsage" or "neutral")
T.check(inked(cfg.tabs.buff.label), "and after a theme change")

-- One slash pattern (2.17): an unknown command says so and points at help.
SlashCmdList[ns.host.prefix:upper()]("xyz")
T.check(T.world.printed[#T.world.printed]:find("Unknown command 'xyz'. Type /larder help.", 1, true), "/larder unknown command")
local n = #T.world.printed
SlashCmdList[ns.host.prefix:upper()]("order sideways")
T.eq(#T.world.printed, n + 1, "a bad value: one line")
T.check(T.world.printed[#T.world.printed]:find("Usage: /larder order stone or potion.", 1, true), "/larder order sideways: only the usage")
SlashCmdList[ns.host.prefix:upper()]("help")
T.check(#T.world.printed > n + 5, "/larder help lists the commands")
SlashCmdList[ns.host.prefix:upper()]("on")
T.check(T.world.printed[#T.world.printed]:find("Larder|r: Automatic updates on.", 1, true), "Larder's lines start with a capital")

-- PallyPower (read only): the Fathom module reads it through its own host and
-- writes nothing to it, and sends no addon messages.
do
    local sent = 0
    _G.C_ChatInfo = { SendAddonMessage = function() sent = sent + 1 end }
    _G.SendAddonMessage = function() sent = sent + 1 end
    local assign = { Pally = { [1] = 2 } }
    local normal = { Pally = { [1] = { Mira = 3 } } }
    local pp = { player = "Pally", ClassToID = { WARRIOR = 1 } }
    function pp:GetSpellID(classId, name)
        local n = normal.Pally[classId] and name and normal.Pally[classId][name] or 0
        local g = assign.Pally[classId] or 0
        if n == 0 then n = g end
        return n, g
    end
    _G.PallyPower, _G.PallyPower_Assignments, _G.PallyPower_NormalAssignments = pp, assign, normal
    local reader = lns.PallyPowerReader
    T.check(reader ~= nil, "the module has its PallyPower reader")
    T.eq(select(1, reader.Assignment("WARRIOR", "Rook")), 2, "the class assignment")
    local blessing, per = reader.Assignment("WARRIOR", "Mira")
    T.eq(blessing, 3, "the per-player assignment")
    T.eq(per, true, "flagged per player")
    T.eq(reader.Assignment("MAGE", "Rook"), nil, "a class PallyPower has no number for")
    T.eq(assign.Pally[1], 2, "nothing written to the class assignments")
    T.eq(normal.Pally[1].Mira, 3, "nothing written to the per-player assignments")
    T.eq(sent, 0, "no addon messages")
    T.check(next(pp, nil) ~= nil and pp.player == "Pally" and pp.ClassToID.WARRIOR == 1 and pp.ClassToID.MAGE == nil, "PallyPower's own table untouched")
    _G.PallyPower, _G.PallyPower_Assignments, _G.PallyPower_NormalAssignments = nil, nil, nil
    _G.C_ChatInfo, _G.SendAddonMessage = nil, nil
    T.eq(reader.Assignment("WARRIOR", "Rook"), nil, "PallyPower gone: no assignment")
end
T.done("larder")
