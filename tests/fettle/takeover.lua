-- Taking over from standalone Huddle and Larder (roadmap 1.13).
local T = dofile("tests/lib/wow.lua")
_G.GameTooltip = T.newObject("GameTooltip", "GameTooltip")

local function setup()
    T.reset()
    _G.GameTooltip = T.newObject("GameTooltip", "GameTooltip")
    T.addon("Fettle_Options")
    T.addon("Fettle_Larder")
    T.addon("Fettle_LFG")
    T.world.addons.Larder = { meta = {}, enabled = true }
    T.world.addons.Huddle = { meta = {}, enabled = true }
    local F = T.loadAddon("Fettle")
    -- The standalones load after Fettle, with their saved variables.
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
T.check(_G.FettleTakeoverWindow and _G.FettleTakeoverWindow:IsShown(), "prompt shown a few seconds after login")

-- Taking over copies settings, switches the standalones off for this
-- character, and reloads.
local go = _G.FettleTakeoverWindow.go
go.scripts.OnClick(go, "LeftButton")
T.check(T.world.reloaded, "reloaded")
T.eq(FettleCharDB.char.Larder.order, "potion", "Larder settings copied")
T.check(FettleCharDB.char.Larder.ignore[118], "nested settings copied")
T.check(FettleCharDB.char.Larder.ignore ~= LarderCharDB.ignore, "copied, not shared")
T.eq(FettleDB.global.LFG.mode, "beside", "Huddle settings copied")
T.eq(FettleDB.global.LFG.filters.minLevel, 20, "Huddle filters copied")
T.eq(T.world.addons.Larder.enabled, false, "standalone Larder switched off")
T.eq(T.world.addons.Larder.disabledFor, "Tester", "for this character only")
T.check(FettleCharDB.migrated.Larder and FettleCharDB.migrated.Huddle, "remembered")
T.eq(#F.Takeover.Candidates(true), 0, "nothing left to offer")

-- Account-wide settings already in Fettle (another character took over
-- first) are kept.
F = setup()
FettleDB.global.LFG = { mode = "replace" }
F.Takeover.Run(F.Takeover.Candidates())
T.eq(FettleDB.global.LFG.mode, "replace", "existing account settings kept")
T.eq(FettleCharDB.char.Larder.order, "potion", "character settings still copied")

-- Keep them: not offered again at login, but /fettle takeover still can.
F = setup()
T.advance(3.1)
local keep = _G.FettleTakeoverWindow.keep
keep.scripts.OnClick(keep, "LeftButton")
T.check(not _G.FettleTakeoverWindow:IsShown(), "prompt closed")
T.eq(#F.Takeover.Candidates(), 0, "declined ones not offered")
T.eq(#F.Takeover.Candidates(true), 2, "but /fettle takeover lists them")
T.check(T.world.addons.Larder.enabled, "standalone left alone")
SlashCmdList.FETTLE("takeover")
T.check(_G.FettleTakeoverWindow:IsShown(), "/fettle takeover shows the prompt")

-- Unticking one only takes over the other.
F = setup()
T.advance(3.1)
local w = _G.FettleTakeoverWindow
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
T.check(rawget(FettleCharDB.char, "Larder") == nil, "nothing copied in combat")
T.leaveCombat()

-- Nothing installed: no prompt, and the command says so.
T.reset()
_G.GameTooltip = T.newObject("GameTooltip", "GameTooltip")
T.addon("Fettle_Options")
F = T.loadAddon("Fettle")
T.login()
T.advance(3.1)
T.check(_G.FettleTakeoverWindow == nil, "no prompt without standalones")
T.check(not F.Takeover.Offer(true), "nothing to offer")
T.done("takeover")
