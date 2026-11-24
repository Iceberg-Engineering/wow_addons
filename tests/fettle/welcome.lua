-- First login (round 1 follow-up R1.3): one line in chat, and a prompt for
-- the opt-in modules, which start off.
local T = dofile("tests/lib/wow.lua")

local function setup(sv)
    T.reset()
    _G.GameTooltip = T.newObject("GameTooltip", "GameTooltip")
    T.world.sv = sv or {}
    T.addon("Fettle_Options")
    T.addon("Fettle_LFG")
    T.addon("Fettle_Larder")
    T.addon("Fettle_Units")
    local F = T.loadAddon("Fettle")
    T.login()
    return F
end

local function said(pattern)
    for _, line in ipairs(T.world.printed) do
        if line:find(pattern) then return true end
    end
    return false
end

-- Fresh install: the opt-in modules are off and nothing changed the game.
local F = setup()
for _, key in ipairs({ "LFG", "Larder", "Units" }) do
    T.eq(F.Modules.state[key].status, "off", key .. " starts off")
end
T.check(_G.FettleWelcomeWindow == nil, "no prompt before the delay")
T.advance(4.1)
T.check(said("/fettle opens its settings"), "one line in chat says where the settings are")
local w = _G.FettleWelcomeWindow
T.check(w and w:IsShown(), "prompt shown")
T.eq(#w.rows, 3, "three parts offered")
for _, r in ipairs(w.rows) do
    T.check(not r:GetChecked() and r.key ~= nil, "unticked: " .. tostring(r.key))
end
T.check(F.DB.account.welcomed, "only once per account")

-- Ticking one switches it on, live.
local lfgRow
for _, r in ipairs(w.rows) do if r.key == "LFG" then lfgRow = r end end
lfgRow.scripts.OnClick(lfgRow, "LeftButton")
w.go.scripts.OnClick(w.go, "LeftButton")
T.eq(F.Modules.state.LFG.status, "loaded", "ticked part loaded")
T.eq(F.Modules.state.Units.status, "off", "unticked part stays off")
T.check(not w:IsShown(), "prompt closed")
T.check(said("switched on: 1 part"), "says what it did")

-- Next login: no welcome.
T.fire("PLAYER_LOGOUT")
T.saveVariables("FettleDB", "FettleCharDB")
local sv = T.world.sv
F = setup(sv)
T.advance(4.1)
T.check(not said("/fettle opens its settings"), "not shown again")
T.eq(F.Modules.state.LFG.status, "loaded", "the choice is kept")
F.Welcome.Show()
T.check(said("/fettle opens its settings"), "/fettle welcome shows it again")
T.eq(#_G.FettleWelcomeWindow.rows > 0 and (function()
    local n = 0
    for _, r in ipairs(_G.FettleWelcomeWindow.rows) do if r:IsShown() then n = n + 1 end end
    return n
end)() or 0, 2, "only parts still off are offered")

-- A standalone covers the module: the takeover offers it, the welcome waits.
T.reset()
_G.GameTooltip = T.newObject("GameTooltip", "GameTooltip")
T.addon("Fettle_Options"); T.addon("Fettle_LFG"); T.addon("Fettle_Larder"); T.addon("Fettle_Units")
T.world.addons.Huddle = { meta = {}, enabled = true }
F = T.loadAddon("Fettle")
T.world.loaded.Huddle = true
_G.HuddleDB = { mode = "beside" }
T.login()
T.eq(F.Modules.state.LFG.status, "standalone", "kept off for Huddle")
T.advance(4.1)
T.check(_G.FettleTakeoverWindow and _G.FettleTakeoverWindow:IsShown(), "takeover offered")
T.check(not F.DB.account.welcomed, "welcome waits for a login without a takeover")
local offered = F.Welcome.Offered()
for _, m in ipairs(offered) do T.check(m.key ~= "LFG", "LFG not in the welcome while Huddle runs") end

T.done("welcome")
