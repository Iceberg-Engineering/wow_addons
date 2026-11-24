-- Kit.Slider: a hit area taller than its track, and arrow keys that step
-- it while the pointer is over it (roadmap R2.15).
local T = dofile("tests/lib/wow.lua")
local F = T.loadAddon("Fettle")
T.login()

local stored = 4
local sl = F.Kit.Slider(UIParent, "Size", function() return stored end, function(v) stored = v end,
    { min = 1, max = 5, step = 0.5 })
local s = sl.slider

-- Hit area: taller than the 12 px track.
local l, r, top, bottom = s:GetHitRectInsets()
T.check(top < 0 and bottom < 0, "hit area reaches above and below the track")
T.eq(l, 0, "no wider than the slider")
T.eq(r, 0, "no wider than the slider")

-- No keys until the pointer is over it.
T.check(not s.keyboard, "keys off at first")
s.scripts.OnEnter(s)
T.check(s.keyboard, "keys on while the pointer is over it")
T.eq(s.propagate, true, "other keys go on to the game")
T.check(s:IsEventRegistered("PLAYER_REGEN_DISABLED"), "listens for combat while keys are on")

s.scripts.OnKeyDown(s, "RIGHT")
T.eq(stored, 4.5, "Right steps up by the step")
T.eq(s.propagate, false, "an arrow key stays with the slider")
T.eq(s.value, 4.5, "the slider moves with it")
T.eq(sl.value.text, "4.5", "and shows the value")
s.scripts.OnKeyDown(s, "UP")
T.eq(stored, 5, "Up steps up")
s.scripts.OnKeyDown(s, "RIGHT")
T.eq(stored, 5, "never past the maximum")
s.scripts.OnKeyDown(s, "LEFT")
T.eq(stored, 4.5, "Left steps down")
s.scripts.OnKeyDown(s, "DOWN")
T.eq(stored, 4, "Down steps down")
s.scripts.OnKeyDown(s, "W")
T.eq(stored, 4, "other keys don't change it")
T.eq(s.propagate, true, "and go on to the game")
-- Holding W, tapping Right, then letting go of W: W's key-up reaches the game.
s.scripts.OnKeyDown(s, "RIGHT")
T.eq(s.propagate, false, "the arrow stays with the slider")
s.scripts.OnKeyUp(s, "W")
T.eq(s.propagate, true, "a key-up after it goes on to the game")
s.scripts.OnKeyDown(s, "LEFT")
T.eq(stored, 4, "back to 4")

s.scripts.OnLeave(s)
T.check(not s.keyboard, "keys off when the pointer leaves")
T.check(not s:IsEventRegistered("PLAYER_REGEN_DISABLED"), "stops listening for combat")

-- A value-less slider steps from its minimum.
local none
local sl2 = F.Kit.Slider(UIParent, "None", function() return none end, function(v) none = v end, { min = 1, max = 5 })
sl2.slider.scripts.OnEnter(sl2.slider)
sl2.slider.scripts.OnKeyDown(sl2.slider, "RIGHT")
T.eq(none, 2, "no value: steps from the minimum")
sl2.slider.scripts.OnLeave(sl2.slider)

-- Combat: keys let go as it starts, and no restricted call during it.
s.scripts.OnEnter(s)
s.scripts.OnKeyDown(s, "LEFT") -- propagation now off
T.eq(stored, 3.5, "stepped before combat")
T.enterCombat()
T.check(not s.keyboard, "keys let go when combat starts")
local before = #T.world.secureCalls
s.scripts.OnLeave(s)
s.scripts.OnEnter(s)
T.check(not s.keyboard, "no keys in combat")
s.scripts.OnKeyDown(s, "LEFT")
T.eq(stored, 3.5, "arrow keys do nothing in combat")
s.scripts.OnLeave(s)
s.scripts.OnHide(s)
T.eq(#T.world.secureCalls, before, "no restricted calls in combat")
s.scripts.OnKeyUp(s, "LEFT")
T.eq(#T.world.secureCalls, before, "no restricted calls in combat")
T.leaveCombat()
T.check(not s.keyboard, "pointer not over it at combat end: keys stay off")
T.check(not s:IsEventRegistered("PLAYER_REGEN_ENABLED"), "and nothing waits for combat end")
s.scripts.OnEnter(s)
T.check(s.keyboard, "keys back after combat")
-- Pointer still over it when combat ends: keys come back on their own.
T.enterCombat()
T.check(not s.keyboard, "keys off in combat")
T.check(s:IsEventRegistered("PLAYER_REGEN_ENABLED"), "waits for combat end")
T.leaveCombat()
T.check(s.keyboard, "keys back at combat end while the pointer is over it")
T.eq(s.propagate, true, "other keys go on to the game")
T.check(not s:IsEventRegistered("PLAYER_REGEN_ENABLED"), "stops waiting")
-- Entering during combat: keys come on at combat end.
s.scripts.OnLeave(s)
T.enterCombat()
s.scripts.OnEnter(s)
T.check(not s.keyboard, "entered in combat: no keys yet")
T.leaveCombat()
T.check(s.keyboard, "keys on at combat end")
s.scripts.OnHide(s)
T.check(not s.keyboard, "keys off when hidden")

T.done("slider_keys")
