-- Huddle as Fathom's LFG module (roadmap 1.11): loads through the core,
-- keeps its settings in FathomDB.global.LFG, and uses per-build global names.
-- Huddle's own behaviour is covered by tests/huddle.lua, which runs every
-- case against both this module and the standalone build.
local T = dofile("tests/lib/wow.lua")
T.addon("Fathom_LFG")
local F = T.loadAddon("Fathom", { modulesOn = true })
-- R1.14: the group finder waits until first opened.
T.eq(F.Modules.state.LFG.status, "ready", "LFG module waits at login")
T.check(not T.world.loaded.Fathom_LFG, "and isn't loaded")
T.eq((F.Modules.StatusText("LFG")), "on: loads when you open it", "status says so")
local slashStub = SlashCmdList.FATHOM_LFG
T.eq(_G.SLASH_FATHOM_LFG1, "/huddle", "/huddle works before it loads")
slashStub("help")
T.eq(F.Modules.state.LFG.status, "loaded", "the first /huddle loads it")
local said = T.said
T.check(said("/huddle mode replace"), "and the command runs")
T.check(SlashCmdList.FATHOM_LFG ~= slashStub, "the module's own command replaces the stand-in")
T.world.printed = {}
slashStub("help") -- the game keeps calling the first function it found
T.check(said("/huddle mode replace"), "the stand-in passes later commands on")
local ns = T.world.addons.Fathom_LFG.ns
ns.Print("lower case start.")
T.check(said("Lower case start."), "Huddle's lines start with a capital")
T.check(ns.host.isFathom, "Fathom host in use")
T.check(type(_G.Fathom_LFG_Toggle) == "function", "binding function under the Fathom prefix")
T.check(_G.Fathom_LFG_Toggle == ns.Toggle, "the module's toggle replaced the stand-in")
T.check(_G.Huddle_Toggle == nil, "no standalone binding global")
T.eq(_G.SLASH_FATHOM_LFG1, "/huddle", "/huddle kept")
T.check(SlashCmdList.FATHOM_LFG ~= nil and SlashCmdList.HUDDLE == nil, "slash under the Fathom prefix")
T.eq(_G.BINDING_NAME_FATHOM_LFG_TOGGLE ~= nil, true, "binding label defined by the core")
T.eq(ns.GetDB().mode, "replace", "defaults through the host")
ns.GetDB().mode = "beside"
T.eq(rawget(FathomDB.global, "LFG").mode, "beside", "settings stored account-wide in FathomDB")
T.check(HuddleDB == nil, "standalone saved variable untouched")
T.check(ns.UI.LOGO:find("Fathom_LFG\\media", 1, true), "logo from the module folder")
-- A font file the game refuses: text and boxes fall back to the game font.
T.world.refusedFonts[F.theme.fonts.body] = true
T.world.refusedFonts[F.theme.fonts.mono] = true
local fs = CreateFrame("Frame"):CreateFontString()
ns.UI.setFont(fs, "body", 12)
T.eq((fs:GetFont()), STANDARD_TEXT_FONT, "refused font falls back to the game font")
T.eq((ns.UI.textBox(UIParent, 80):GetFont()), STANDARD_TEXT_FONT, "text box falls back too")
T.eq((ns.UI.numberBox(UIParent, 40):GetFont()), STANDARD_TEXT_FONT, "number box falls back too")
T.world.refusedFonts[F.theme.fonts.body] = nil
T.world.refusedFonts[F.theme.fonts.mono] = nil
-- Roadmap H2: the zone data is part of the module, and the near-the-dungeon
-- filter is a default that is not saved until changed.
T.check(ns.Zones and ns.Zones.ENTRANCES[43], "the zone data is loaded with the module")
T.eq(ns.GetDB().filters.nearDungeon, false, "near the dungeon only: off by default")
local keepNames, keepZone = T.world.mapNames, T.world.zone
T.world.activities[12].mapID = 43 -- Wailing Caverns
T.world.mapNames = { [1413] = "The Barrens", [1411] = "Durotar" }
T.world.zone = "Durotar"
-- The zone tables hold only known zones, and no border is listed twice.
do
    local Z = ns.Zones
    for inst, zones in pairs(Z.ENTRANCES) do
        for _, id in ipairs(zones) do T.check(Z.KNOWN[id], "entrance zone " .. id .. " of instance " .. inst .. " is a known zone") end
    end
    local seen = {}
    for _, pair in ipairs(Z.BORDERS) do
        for _, id in ipairs(pair) do T.check(Z.KNOWN[id], "border zone " .. id .. " is a known zone") end
        T.check(pair[1] ~= pair[2], "a zone doesn't border itself")
        local key = math.min(pair[1], pair[2]) .. "-" .. math.max(pair[1], pair[2])
        T.check(not seen[key], "border " .. key .. " is listed once")
        seen[key] = true
    end
    T.check(Z.ENTRANCES[389] and Z.ENTRANCES[389][1] == 1454, "Ragefire Chasm: Orgrimmar")
    T.check(not seen["1446-1451"] and not seen["1431-1435"], "the removed borders stay removed")
end
T.world.results[1] = { info = { leaderName = "Lead", numMembers = 1, isDelisted = false, activityIDs = { 12 },
    hasSelf = false, comment = "", age = 10 },
    players = { { name = "Lead", level = 20, classFilename = "MAGE", isLeader = true, areaName = "The Barrens",
        lfgRoles = { dps = true } } } }
T.eq(ns.Core.Near(ns.Core.ReadResult(1), GetRealZoneText()), "dungeon", "Wailing Caverns with its leader in the Barrens: near the dungeon")
T.world.zone = "Teldrassil"
T.world.results[1].players[1].areaName = "Teldrassil"
T.eq(ns.Core.Near(ns.Core.ReadResult(1), GetRealZoneText()), "here", "the leader in my zone: here")
T.world.results[1] = nil
T.world.activities[12].mapID = nil
T.world.mapNames, T.world.zone = keepNames, keepZone
T.fire("PLAYER_LOGOUT")
T.saveVariables("FathomDB", "FathomCharDB")
local saved = T.world.sv.FathomDB.global.LFG
T.eq(saved.mode, "beside", "changed value saved")
T.check(saved.sortKey == nil and saved.filters == nil, "defaults and unchanged filters not saved")
-- The binding in Fathom's Bindings.xml does nothing while the module is off.
local xml = io.open("Fathom/Bindings.xml"):read("*a")
T.check(xml:find("if Fathom_LFG_Toggle then Fathom_LFG_Toggle() end", 1, true), "binding guarded")

-- SR-5: every search-result field is secret-checked before any test, so a
-- stray secret outside chat lockdown can't error.
local Secret = dofile("tests/lib/secret.lua")
local core = ns.Core
local saved_C = _G.C_LFGList
_G.C_LFGList = setmetatable({
    GetSearchResultInfo = function()
        return { leaderName = "Lead", numMembers = 3, isDelisted = false, activityIDs = {}, hasSelf = false,
            comment = "", age = 10 }
    end,
    GetSearchResultLeaderInfo = function() return { name = "Lead", level = 60, classFilename = "PRIEST" } end,
    GetSearchResultMemberCounts = function()
        return { TANK_REMAINING = 1, HEALER_REMAINING = Secret.new(1), DAMAGER_REMAINING = 2 }
    end,
    GetSearchResultPlayerInfo = function(_, i)
        return { name = "P" .. i, level = 60, classFilename = Secret.new("MAGE"), isLeader = Secret.new(true) }
    end,
}, { __index = saved_C })
-- Plain Lua can't catch a truth test on a secret (a table is always
-- truthy); check_secrets guards that. These checks catch comparisons.
local ok, row = pcall(core.ReadResult, 1)
T.check(ok, "a secret member count or class doesn't error: " .. tostring(row))
T.check(ok and row and row.counts == nil, "secret counts are skipped")
T.check(ok and row and row.classes.MAGE == nil, "secret classes are skipped")
_G.C_LFGList.GetSearchResultPlayerInfo = function(_, i)
    return { name = "P" .. i, level = 60, classFilename = "MAGE", isLeader = Secret.new(true) }
end
local okMembers, members = pcall(core.Members, 1, 2)
_G.C_LFGList = saved_C
T.check(okMembers, "members read without error")
members = okMembers and members or {}
T.eq(#members, 2, "members read")
T.eq(members[1] and members[1].leader, false, "a secret leader flag reads as false")

-- UX-07: the module's widgets come from the one kit and follow the theme.
T.check(ns.UI.fill == F.Kit.fill, "Huddle builds with the core's kit")
local panel = ns.UI.fill(UIParent, "BACKGROUND", ns.UI.SURFACE)
local before = panel.color[1]
T.eq(before, F.theme.surface[1], "drawn in the active theme")
F.Themes.Set(F.theme.key == "neutral" and "raidsage" or "neutral")
T.eq(panel.color[1], F.theme.surface[1], "restyled when the theme changes")
T.check(panel.color[1] ~= before, "to the new theme's colour")
local btn = ns.UI.button(UIParent, "Go", function() end)
T.check(btn.SetTip ~= nil, "buttons can say why they are greyed out")

-- One slash pattern (2.17): an unknown command says so and points at help.
SlashCmdList[ns.host.prefix:upper()]("xyz")
T.check(T.world.printed[#T.world.printed]:find("Unknown command 'xyz'. Type /huddle help.", 1, true), "/huddle unknown command")

-- R2.4: Huddle's modes as Fathom's four choices on its settings page.
local choice
for _, e in ipairs(F.settingsPages.LFG.options) do
    if e.type == "dropdown" then choice = e end
end
T.check(choice ~= nil, "a choice on Fathom's Huddle page")
T.eq(#choice.choices, 4, "four choices")
local values = {}
for _, c in ipairs(choice.choices) do values[#values + 1] = c.value end
T.eq(table.concat(values, ","), "fathom,game,both,none", "Fathom's, the game's, both, neither")
for value, mode in pairs({ fathom = "replace", both = "beside", game = "off", none = "hide" }) do
    choice.set(value)
    T.eq(ns.GetDB().mode, mode, value .. " sets Huddle's " .. mode .. " mode")
    T.eq(choice.get(), value, value .. " reads back")
end
-- Huddle's own setting (its window, /huddle mode) shows on the page too.
SlashCmdList[ns.host.prefix:upper()]("mode beside")
T.eq(choice.get(), "both", "a mode set in Huddle reads back on Fathom's page")
T.check(choice.tip:find("neither closes it", 1, true), "the tip says what each choice does")
T.done("lfg")
