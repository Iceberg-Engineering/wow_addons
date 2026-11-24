-- First login (round 1 follow-up R1.3): one line in chat, and a prompt for
-- the opt-in modules, which start off.
local T = dofile("tests/lib/wow.lua")

local function setup(sv)
    T.reset()
    _G.GameTooltip = T.newObject("GameTooltip", "GameTooltip")
    T.world.sv = sv or {}
    T.addon("Fathom_Options")
    T.addon("Fathom_LFG")
    T.addon("Fathom_Larder")
    T.addon("Fathom_Units")
    local F = T.loadAddon("Fathom")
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
T.check(_G.FathomWizardWindow == nil, "no wizard before the delay")
T.advance(4.1)
T.check(said("Type /fathom for settings"), "one line in chat says where the settings are")
local w = _G.FathomWizardWindow
T.check(w and w:IsShown(), "the wizard opens")
T.check(F.DB.account.welcomed, "only once per account")
local function next() w.next.scripts.OnClick(w.next, "LeftButton") end
local function moduleRows()
    local out = {}
    for _, r in ipairs(w.pages.modules.frame.rows) do if r:IsShown() then out[#out + 1] = r end end
    return out
end
next(); next(); next() -- welcome, theme, text size
T.eq(#moduleRows(), 3, "three parts offered")
-- The recommended part starts ticked (R3.8); Huddle and Larder are the
-- player's to pick.
for _, r in ipairs(moduleRows()) do
    T.check(r:IsOn() == (r.key == "Units") and r.key ~= nil, "ticked only if recommended: " .. tostring(r.key))
end

-- Ticking one switches it on at Finish; unticking one leaves it off.
for _, r in ipairs(moduleRows()) do
    if r.key == "LFG" or r.key == "Units" then r.scripts.OnClick(r, "LeftButton") end
end
T.eq(F.Modules.state.LFG.status, "off", "nothing changes before Finish")
next(); next() -- modules, layout (Finish: nothing to take over)
T.eq(F.Modules.state.LFG.status, "ready", "ticked part on (it loads when opened)")
T.eq(F.Modules.state.Units.status, "off", "unticked part stays off")
T.check(not w:IsShown(), "wizard closed")
T.check(said("Switched on: Huddle %(Looking For Group%)"), "says what it did")

-- Next login: no welcome.
T.fire("PLAYER_LOGOUT")
T.saveVariables("FathomDB", "FathomCharDB")
local sv = T.world.sv
F = setup(sv)
T.advance(4.1)
T.check(not said("Type /fathom for settings"), "not shown again")
T.eq(F.Modules.state.LFG.status, "ready", "the choice is kept")
F.Welcome.Show()
T.check(said("Type /fathom for settings"), "/fathom welcome shows it again")
w = _G.FathomWizardWindow
next(); next(); next()
local ticked = {}
for _, r in ipairs(moduleRows()) do ticked[r.key] = r:IsOn() end
T.check(ticked.LFG and not ticked.Units, "the parts page starts from what is on now (an unticked part stays unticked)")
w:Hide()
local function shownRows()
    local n = 0
    for _, r in ipairs(_G.FathomWelcomeWindow.rows) do if r:IsShown() then n = n + 1 end end
    return n
end

-- A standalone covers the module: the takeover offers it, the welcome waits.
T.reset()
_G.GameTooltip = T.newObject("GameTooltip", "GameTooltip")
T.addon("Fathom_Options"); T.addon("Fathom_LFG"); T.addon("Fathom_Larder"); T.addon("Fathom_Units")
T.world.addons.Huddle = { meta = {}, enabled = true }
F = T.loadAddon("Fathom")
T.world.loaded.Huddle = true
_G.HuddleDB = { mode = "beside" }
T.login()
T.eq(F.Modules.state.LFG.status, "standalone", "kept off for Huddle")
T.advance(4.1)
T.check(_G.FathomTakeoverWindow and _G.FathomTakeoverWindow:IsShown(), "takeover offered")
T.check(not F.DB.account.welcomed, "welcome waits for a login without a takeover")
local offered = F.Welcome.Offered()
for _, m in ipairs(offered) do T.check(m.key ~= "LFG", "LFG not in the welcome while Huddle runs") end

-- Declining the takeover: the welcome comes next login, without LFG, and a
-- later character where Huddle doesn't run gets offered LFG.
_G.FathomTakeoverWindow.keep.scripts.OnClick(_G.FathomTakeoverWindow.keep, "LeftButton")
T.fire("PLAYER_LOGOUT")
T.saveVariables("FathomDB", "FathomCharDB")
sv = T.world.sv
T.reset()
_G.GameTooltip = T.newObject("GameTooltip", "GameTooltip")
T.world.sv = sv
T.addon("Fathom_Options"); T.addon("Fathom_LFG"); T.addon("Fathom_Larder"); T.addon("Fathom_Units")
T.world.addons.Huddle = { meta = {}, enabled = true }
F = T.loadAddon("Fathom")
T.world.loaded.Huddle = true
_G.HuddleDB = { mode = "beside" }
T.login()
T.advance(4.1)
T.check(F.DB.account.welcomed, "welcome shown after the takeover was declined")
w = _G.FathomWizardWindow
next(); next(); next()
T.eq(#moduleRows(), 2, "Larder and Units offered, not LFG")
w:Hide()
T.fire("PLAYER_LOGOUT")
T.saveVariables("FathomDB", "FathomCharDB")
sv = T.world.sv
F = setup(sv) -- another character, no Huddle
T.advance(4.1)
T.check(_G.FathomWelcomeWindow and _G.FathomWelcomeWindow:IsShown(), "LFG offered once it can be")
T.eq(shownRows(), 1, "only the part no welcome offered yet")
T.check(not said("Type /fathom for settings"), "no second welcome line")

-- Fathom Options missing: says so, and asks again next time.
T.reset()
T.world.sv = {}
T.addon("Fathom_LFG"); T.addon("Fathom_Larder"); T.addon("Fathom_Units")
F = T.loadAddon("Fathom")
T.login()
T.advance(4.1)
T.check(said("Can't show the welcome"), "says the prompt can't open")
T.check(not F.DB.account.welcomed, "not counted as welcomed")
T.fire("PLAYER_LOGOUT")
T.saveVariables("FathomDB", "FathomCharDB")
sv = T.world.sv
T.reset()
T.world.sv = sv
T.addon("Fathom_LFG"); T.addon("Fathom_Larder"); T.addon("Fathom_Units")
F = T.loadAddon("Fathom")
T.login()
T.advance(4.1)
T.check(not said("Can't show the welcome") and not said("Type /fathom"), "next login: quiet")

-- A part switched off in the game's AddOns list isn't offered.
F = setup()
T.world.addons.Fathom_LFG.enabled = false
local keys = {}
for _, m in ipairs(F.Welcome.Offered()) do keys[m.key] = true end
T.check(not keys.LFG and keys.Larder, "switched-off addon left out")
-- A failure is reported, not counted as switched on.
T.world.addons.Fathom_Units.outOfDate = true
local loaded, later, failed = F.Welcome.Apply({ "Units" })
T.eq(#loaded + #later, 0, "nothing claimed")
T.eq(#failed, 1, "failure reported")

-- In combat: the prompt waits for combat to end.
F = setup()
T.enterCombat()
T.advance(4.1)
T.check(_G.FathomWizardWindow == nil or not _G.FathomWizardWindow:IsShown(), "no wizard in combat")
T.leaveCombat()
T.check(_G.FathomWizardWindow and _G.FathomWizardWindow:IsShown(), "wizard after combat")

-- Upgrading from a takeover made before modules were opt-in: kept on.
T.reset()
T.world.sv = { FathomCharDB = { migrated = { Huddle = true, Larder = true } } }
T.addon("Fathom_LFG"); T.addon("Fathom_Larder")
F = T.loadAddon("Fathom")
T.eq(F.Modules.state.LFG.status, "ready", "taken-over LFG stays on")
T.eq(F.Modules.state.Larder.status, "loaded", "taken-over Larder stays on")
-- Switching it off afterwards sticks across logins.
F.Modules.SetEnabled("LFG", false)
T.fire("PLAYER_LOGOUT")
T.saveVariables("FathomDB", "FathomCharDB")
sv = T.world.sv
T.reset()
T.world.sv = sv
T.addon("Fathom_LFG"); T.addon("Fathom_Larder")
F = T.loadAddon("Fathom")
T.eq(F.Modules.state.LFG.status, "off", "switched off after a takeover stays off")
T.eq(F.Modules.state.Larder.status, "loaded", "the other stays on")

-- Larder switched on mid-session gets its minimap button at once.
F = setup()
_G.Minimap = T.newObject("Frame", "Minimap", UIParent)
F.Modules.SetEnabled("Larder", true)
local larder = T.world.addons.Fathom_Larder.ns
T.check(larder.GetMinimapButton() == nil, "Larder's own button starts hidden inside Fathom (Fathom has one)")
larder.SetMinimapShown(true)
T.check(larder.GetMinimapButton() ~= nil and larder.GetMinimapButton():IsShown(), "minimap button without a reload, once asked for")
T.eq(larder.GetDB().minimap.hide, false, "kept as false, so the hidden default doesn't win at the next login")

T.done("welcome")
