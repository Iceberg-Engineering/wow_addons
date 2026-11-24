-- The core's one way to hide a game frame (Fettle/Hide.lua, roadmap R2.10):
-- out of combat only through the combat queue, the SetParent guard (one
-- hook per frame, the game's moves undone after combat), the parent a
-- frame had kept for Release, and Kill for frames that need a /reload.
local T = dofile("tests/lib/wow.lua")
local _, hookCount = T.trackHooks()
local F = T.loadAddon("Fettle")
T.login()
local HideGame = F.HideGame
T.check(type(HideGame) == "table" and Fettle.HideGame == HideGame, "the helper is the core's, on Fettle")

local host = F.NewHost("Units", {})
local hider = HideGame.New(host)
T.raises(function() HideGame.New(nil) end, "host", "a hider needs the module's host")

-- A game frame, protected like the frames Fettle hides, under its own parent.
local function gameFrame(name, parent)
    local f = CreateFrame("Frame", name, parent or UIParent)
    f.protected = true
    f:Show()
    return f
end
local function blocked() return table.concat(T.world.secureCalls, ",") end
local function fields(f)
    local out = {}
    for k in pairs(f) do out[#out + 1] = tostring(k) end
    table.sort(out)
    return table.concat(out, ",")
end

---------------------------------------------------------------------------
-- Hold and Release
---------------------------------------------------------------------------

local box = gameFrame("TestBox")
local home = gameFrame("TestHome")
local f = gameFrame("TestFrame", home)
local before = fields(f)
hider:Hold(f)
local hidden = hider:Parent()
T.eq(f:GetParent(), hidden, "held: under the hidden frame")
T.check(not hidden:IsShown() and not f:IsVisible(), "the hidden frame is hidden, so the game's frame is not seen")
T.eq(hidden:GetParent(), UIParent, "the hidden frame hangs off UIParent")
T.check(hider:IsHeld(f) and hider:Moved(), "reported held")
T.check(f:IsShown(), "Hold never calls Hide (the game keeps its own shown state)")
T.eq(hookCount[f] and hookCount[f].SetParent, 1, "one secure hook, on SetParent")
-- The mock's hooksecurefunc stores the hook on the frame as the method; any
-- other new key would be a field written by Fettle.
local after = {}
for k in (fields(f) .. ","):gmatch("([^,]*),") do
    if k ~= "SetParent" and not before:find(k, 1, true) then after[#after + 1] = k end
end
T.eq(table.concat(after, ","), "", "no field written on the game's frame")

hider:Release(f)
T.eq(f:GetParent(), home, "released: back under the parent it had")
T.check(not hider:IsHeld(f) and f:IsVisible(), "and seen again")
hider:Release(f)
T.eq(f:GetParent(), home, "a second Release does nothing")

---------------------------------------------------------------------------
-- The double-hide guard: held twice, still one hook and the first parent
---------------------------------------------------------------------------

hider:Hold(f)
hider:Hold(f)
T.eq(hookCount[f].SetParent, 1, "held again: never a second hook")
hider:Release(f)
T.eq(f:GetParent(), home, "held twice: the parent it had first is kept, not the hidden frame")

---------------------------------------------------------------------------
-- Out of combat only, through the combat queue
---------------------------------------------------------------------------

T.world.secureCalls = {}
T.enterCombat()
local pending = F.combat.Pending()
hider:Hold(f)
T.eq(f:GetParent(), home, "in combat: not moved")
T.check(not hider:IsHeld(f), "not held yet")
T.eq(F.combat.Pending(), pending + 1, "queued once")
hider:Hold(f)
T.eq(F.combat.Pending(), pending + 1, "asked twice: still one queued call for this frame")
T.leaveCombat()
T.eq(blocked(), "", "no protected call in combat")
T.eq(f:GetParent(), hidden, "moved once combat ends")
T.eq(hookCount[f].SetParent, 1, "still one hook")

-- The last call for a frame wins: hold, then release, in combat.
T.enterCombat()
hider:Release(f)
hider:Hold(f)
hider:Release(f)
T.leaveCombat()
T.eq(blocked(), "", "no protected call in combat")
T.eq(f:GetParent(), home, "released, the last thing asked")
T.check(not hider:IsHeld(f), "and not held")

---------------------------------------------------------------------------
-- The SetParent guard: the game moves a held frame
---------------------------------------------------------------------------

hider:Hold(f)
T.secure(function() f:SetParent(box) end)
T.eq(f:GetParent(), hidden, "the game's move undone at once out of combat")
hider:Release(f)
T.eq(f:GetParent(), box, "released under the parent the game wanted, not the old one")

hider:Hold(f)
T.enterCombat()
T.secure(function() f:SetParent(home) end)
T.eq(f:GetParent(), home, "in combat the game's move stands")
T.eq(blocked(), "", "and Fettle makes no protected call")
T.leaveCombat()
T.eq(f:GetParent(), hidden, "hidden again once combat ends")
T.eq(blocked(), "", "no protected call in combat")

-- Released in combat before the re-hide runs: it stays out.
T.enterCombat()
T.secure(function() f:SetParent(box) end)
hider:Release(f)
T.leaveCombat()
T.eq(f:GetParent(), box, "released: no re-hide after combat")
T.secure(function() f:SetParent(home) end)
T.eq(f:GetParent(), home, "a released frame the game moves stays where the game put it")

-- Released in combat first, then the game moves it while it is still
-- held: Release runs first after combat, and the re-hide queued after it
-- finds the frame no longer held, so it stays where the game put it.
hider:Hold(f)
T.enterCombat()
hider:Release(f)
T.secure(function() f:SetParent(box) end)
T.leaveCombat()
T.eq(f:GetParent(), box, "released, then moved by the game: the queued re-hide leaves it out")
T.check(not hider:IsHeld(f), "and not held")
T.secure(function() f:SetParent(home) end)

-- Two frames held in combat on one hider: one queued call per frame, so
-- the second never replaces the first.
local c1, c2 = gameFrame("TestHoldA", home), gameFrame("TestHoldB", home)
T.enterCombat()
hider:Hold(c1)
hider:Hold(c2)
T.leaveCombat()
T.check(hider:IsHeld(c1) and hider:IsHeld(c2), "both frames held in combat are held after it")
T.check(c1:GetParent() == hidden and c2:GetParent() == hidden, "and both under the hidden frame")

-- Two unnamed frames moved in combat: each has its own re-hide.
local a, b = gameFrame(nil, home), gameFrame(nil, home)
hider:Hold(a)
hider:Hold(b)
T.enterCombat()
T.secure(function() a:SetParent(box) b:SetParent(box) end)
T.leaveCombat()
T.check(a:GetParent() == hidden and b:GetParent() == hidden, "two unnamed frames both hidden again")

-- An error in the guard goes to the error handler, never into the game's
-- own SetParent call.
local errors = {}
local realHandler = geterrorhandler
_G.geterrorhandler = function() return function(e) errors[#errors + 1] = e end end
local realRun = host.RunOutOfCombat
host.RunOutOfCombat = function() error("boom") end
local ok = pcall(function() T.secure(function() a:SetParent(box) end) end)
host.RunOutOfCombat = realRun
_G.geterrorhandler = realHandler
T.check(ok and #errors == 1, "a guard error is reported, the game's call goes on")
hider:Hold(a) -- still held: nothing to do
hider:Release(a)
hider:Hold(a)
T.eq(a:GetParent(), hidden, "and it can be hidden again")

---------------------------------------------------------------------------
-- Forget: the quest tracker's way (never moved back by Fettle)
---------------------------------------------------------------------------

local t = gameFrame("TestTracker", home)
hider:Hold(t)
hider:Forget(t)
T.eq(t:GetParent(), hidden, "forgotten: left where it is")
T.check(not hider:IsHeld(t), "and not held")
T.secure(function() t:SetParent(box) end)
T.eq(t:GetParent(), box, "the game can move it out again, and it stays")
T.secure(function() t:SetParent(hidden) end) -- back under the hidden frame by hand
hider:Hold(t)
T.eq(hookCount[t].SetParent, 1, "held again after Forget: still one hook")
hider:Release(t)
T.eq(t:GetParent(), home, "held again from under the hidden frame: the parent noted when first held is kept")

---------------------------------------------------------------------------
-- Kill: quiet, hide and hold, once a session
---------------------------------------------------------------------------

local unit = gameFrame("TestUnit", home)
unit:RegisterEvent("UNIT_HEALTH")
unit.healthbar = CreateFrame("StatusBar", nil, unit)
unit.healthbar:RegisterEvent("UNIT_HEALTH")
unit.spellbar = CreateFrame("StatusBar", nil, unit)
unit.spellbar:RegisterEvent("UNIT_SPELLCAST_START")
T.check(not hider:AnyKilled(), "nothing killed yet")
T.enterCombat()
hider:Kill(unit, { "healthbar", "missing" })
T.check(unit:IsEventRegistered("UNIT_HEALTH") and unit:IsShown(), "in combat: nothing done")
T.leaveCombat()
T.eq(blocked(), "", "no protected call in combat")
T.check(not unit:IsEventRegistered("UNIT_HEALTH"), "killed: its events gone")
T.check(not unit.healthbar:IsEventRegistered("UNIT_HEALTH"), "and its named bars'")
T.check(unit.spellbar:IsEventRegistered("UNIT_SPELLCAST_START"), "a bar not named keeps its events")
T.check(not unit:IsShown() and unit:GetParent() == hidden, "hidden and held")
T.check(hider:WasKilled(unit) and hider:AnyKilled(), "reported killed this session")
unit:RegisterEvent("UNIT_HEALTH")
hider:Kill(unit)
T.check(unit:IsEventRegistered("UNIT_HEALTH"), "killed again: nothing done twice")
T.eq(hookCount[unit].SetParent, 1, "one hook")

-- Kill hides the frame before it moves it: its OnHide runs from the Hide,
-- under the parent it had, not from the reparent under the hidden frame.
local seen = gameFrame("TestSeen", home)
local hiddenUnder
T.gameScript(seen, "OnHide", function(self) hiddenUnder = self:GetParent() end)
hider:Kill(seen)
T.eq(hiddenUnder, home, "Kill: Hide first, then the reparent")
T.eq(seen:GetParent(), hidden, "and then held")

-- A killed frame lost its events: Release never puts it back.
hider:Release(unit)
T.check(unit:GetParent() == hidden and hider:IsHeld(unit), "Release on a killed frame does nothing")

local bar = gameFrame("TestCastBar", home)
bar:RegisterEvent("UNIT_SPELLCAST_START")
hider:Kill(bar, nil, true)
T.check(not bar:IsEventRegistered("UNIT_SPELLCAST_START") and not bar:IsShown(), "keepParent: quiet and hidden")
T.check(bar:GetParent() == home and not hider:IsHeld(bar), "but left with its parent")
T.check(not (hookCount[bar] and hookCount[bar].SetParent), "and not hooked")
T.check(hider:WasKilled(bar), "still killed")

-- Quiet with a bar skipped (the target frame emptied for its cast bar).
local target = gameFrame("TestTarget", home)
target.spellbar = CreateFrame("StatusBar", nil, target)
target.spellbar:RegisterEvent("UNIT_SPELLCAST_START")
target:RegisterEvent("PLAYER_TARGET_CHANGED")
HideGame.Quiet(target, { "spellbar" }, "spellbar")
T.check(not target:IsEventRegistered("PLAYER_TARGET_CHANGED"), "quieted")
T.check(target.spellbar:IsEventRegistered("UNIT_SPELLCAST_START"), "except the bar skipped")

---------------------------------------------------------------------------
-- Veil: hidden where it is, for a frame whose code calls its parent
---------------------------------------------------------------------------

-- A layout frame and a child whose own handler lays it out through
-- GetParent() (the minimap's mail icon on 12.x).
local layoutParent = gameFrame("TestLayout", home)
local laidOut = 0
layoutParent.Layout = function() laidOut = laidOut + 1 end
local icon = gameFrame("TestIcon", layoutParent)
icon:EnableMouse(true)
icon:SetAlpha(0.8)
icon:RegisterEvent("TEST_UPDATE")
T.gameScript(icon, "OnEvent", function(self) self:GetParent():Layout() end)
local iconFields = fields(icon)
T.enterCombat()
hider:Veil(icon)
T.eq(icon:GetAlpha(), 0.8, "Veil in combat: nothing done")
T.leaveCombat()
T.eq(blocked(), "", "no protected call in combat")
T.eq(icon:GetParent(), layoutParent, "veiled: never moved")
T.check(icon:GetAlpha() == 0 and not icon:IsMouseEnabled(), "unseen and takes no clicks")
T.check(hider:IsHeld(icon) and hider:IsVeiled(icon), "reported hidden (held) and veiled")
T.check(pcall(T.fire, "TEST_UPDATE") and laidOut == 1, "the game's handler still finds its parent's Layout")
T.eq(hookCount[icon] and hookCount[icon].SetAlpha, 1, "one secure hook, on SetAlpha")
T.check(not (hookCount[icon] and hookCount[icon].SetParent), "no SetParent guard: it never moves")
T.secure(function() icon:SetAlpha(1) end)
T.eq(icon:GetAlpha(), 0, "the game's alpha undone at once out of combat")
T.enterCombat()
T.secure(function() icon:SetAlpha(0.5) end)
T.eq(icon:GetAlpha(), 0.5, "in combat the game's alpha stands")
T.leaveCombat()
T.eq(icon:GetAlpha(), 0, "hidden again once combat ends")
hider:Veil(icon)
T.eq(hookCount[icon].SetAlpha, 1, "veiled again: never a second hook")
hider:Release(icon)
T.check(icon:GetAlpha() == 0.5 and icon:IsMouseEnabled(), "released: the alpha the game last set, and the mouse back")
T.check(not hider:IsHeld(icon) and not hider:IsVeiled(icon), "and not held")
T.secure(function() icon:SetAlpha(1) end)
T.eq(icon:GetAlpha(), 1, "a released frame's alpha is the game's")
local newKeys = {}
for k in (fields(icon) .. ","):gmatch("([^,]*),") do
    if k ~= "SetAlpha" and k ~= "" and not iconFields:find(k, 1, true) then newKeys[#newKeys + 1] = k end
end
T.eq(table.concat(newKeys, ","), "", "no field written on the game's frame")
-- Another hider's frame is refused, as for Hold.
local veilShared = gameFrame("TestVeilShared", home)
hider:Hold(veilShared)
local refusedVeil = {}
local realHandler3 = geterrorhandler
_G.geterrorhandler = function() return function(e) refusedVeil[#refusedVeil + 1] = e end end
local other0 = HideGame.New(host)
other0:Veil(veilShared)
_G.geterrorhandler = realHandler3
T.eq(#refusedVeil, 1, "Veil of a frame another hider holds is refused")
T.check(veilShared:GetAlpha() == 1 and not other0:IsVeiled(veilShared), "and nothing done to it")
hider:Release(veilShared)

---------------------------------------------------------------------------
-- One hidden frame per hider; fill covers UIParent
---------------------------------------------------------------------------

local other = HideGame.New(host, { fill = true })
local cover = other:Parent()
T.check(cover ~= hidden and not cover:IsShown(), "each hider has its own hidden frame")
T.eq(cover.points and cover.points[1] and cover.points[1][2], UIParent, "fill: it covers UIParent")
T.check(not (hidden.points and hidden.points[1]), "without fill it has no size")
local g = gameFrame("TestOther", home)
other:Hold(g)
T.secure(function() g:SetParent(hidden) end) -- another hider's frame is not this one's
T.eq(g:GetParent(), cover, "a held frame goes back under its own hider's frame")
T.eq(other:Parent(), cover, "made once")

-- Two hiders, one frame: the second is refused (else each guard would put
-- it back under its own hidden frame, with no end).
local shared = gameFrame("TestShared", home)
hider:Hold(shared)
local refused = {}
local realHandler2 = geterrorhandler
_G.geterrorhandler = function() return function(e) refused[#refused + 1] = e end end
other:Hold(shared)
_G.geterrorhandler = realHandler2
T.eq(#refused, 1, "a second hider is refused, through the error handler")
T.check(tostring(refused[1]):find("TestShared", 1, true) ~= nil, "naming the frame")
T.check(not other:IsHeld(shared) and hider:IsHeld(shared), "the first hider keeps it")
T.eq(shared:GetParent(), hidden, "under the first hider's frame")
T.eq(hookCount[shared].SetParent, 1, "and only the first hider's hook")
T.secure(function() shared:SetParent(box) end)
T.eq(shared:GetParent(), hidden, "a game move: back under the first hider's frame, once")
-- Released (or forgotten), another hider may hold it.
hider:Release(shared)
other:Hold(shared)
T.check(other:IsHeld(shared) and shared:GetParent() == cover, "released: another hider can hold it")
other:Forget(shared)
hider:Hold(shared)
T.check(hider:IsHeld(shared), "forgotten: so can the first again")
-- Kill on a frame another hider holds is refused too, before anything is
-- done to it: its events stay, it stays shown, and it is not marked killed.
local shownBefore = shared:IsShown()
local eventsBefore = 0
shared:RegisterEvent("TEST_EVENT")
for _ in pairs(shared.events or {}) do eventsBefore = eventsBefore + 1 end
refused = {}
_G.geterrorhandler = function() return function(e) refused[#refused + 1] = e end end
other:Kill(shared)
_G.geterrorhandler = realHandler2
local eventsAfter = 0
for _ in pairs(shared.events or {}) do eventsAfter = eventsAfter + 1 end
T.eq(#refused, 1, "Kill by a second hider is refused, through the error handler")
T.check(tostring(refused[1]):find("TestShared", 1, true) ~= nil, "naming the frame")
T.check(eventsBefore > 0 and eventsAfter == eventsBefore, "its events are left registered")
T.eq(shared:IsShown(), shownBefore, "its shown state is left alone")
T.check(not other:WasKilled(shared) and not other:IsHeld(shared), "not killed or held by the second hider")
T.check(hider:IsHeld(shared) and shared:GetParent() == hidden, "the first hider still holds it")
-- Its own hider may kill it.
hider:Kill(shared)
T.check(hider:WasKilled(shared), "its own hider kills it")

T.done("hide")
