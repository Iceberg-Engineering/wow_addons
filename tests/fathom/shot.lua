-- The shot timer (Fathom_Units/ShotBar.lua): Auto Shot, wand and Shoot only.
-- The game's combat log doesn't reach addons on Forever, so the bar runs on
-- UNIT_SPELLCAST_SUCCEEDED, START/STOP_AUTOREPEAT_SPELL and UnitRangedDamage,
-- whose speed is secret in combat. Where the time is known it fills; where
-- it isn't, it never guesses.
local T = dofile("tests/lib/wow.lua")
local Secret = T.Secret
T.auditHeld = true
_G.GameTooltip = T.newObject("GameTooltip", "GameTooltip")
_G.PlayerCastingBarFrame = T.newObject("Frame", "PlayerCastingBarFrame", UIParent)
_G.GetUnitEmpowerHoldAtMaxTime = function() return 500 end
T.world.units.player = { name = "Tester", class = "HUNTER", isPlayer = true, health = 10, maxHealth = 10 }
T.world.player.rangedSpeed = 2.091
T.addon("Fathom_Units")
local F = T.loadAddon("Fathom", { modulesOn = true })
T.login()
T.eq(F.Modules.state.Units.status, "loaded", "Units loaded")
local ns = T.world.addons.Fathom_Units.ns
local W = T.world
local sw, S = ns.shot, ns.ShotBar
local db = ns.host:GetDB()
local realAutoRepeat = C_Spell.IsAutoRepeatSpell
local AUTO, WAND, SHOOT_BOW, AIMED = 75, 5019, 2480, 19434

-- The bar's parts (Fathom_Units/ShotBar.lua names them).
local function bar() return sw.bar end
local function clip() return sw.band end
local function text() return sw.time.text end

local function near(a, b, msg, tol)
    T.check(type(a) == "number" and type(b) == "number" and math.abs(a - b) < (tol or 1e-3),
        ("%s (got %s, want %s)"):format(msg, tostring(a), tostring(b)))
end
-- Frames drawn for `total` seconds, `dt` apart.
local function step(total, dt)
    dt = dt or 0.05
    for _ = 1, math.floor(total / dt + 0.5) do T.nextFrame(dt) end
end
local function secs(t) T.advance(t) end
local function rgb(c) return c[1] .. "," .. c[2] .. "," .. c[3] end
local function fill() return rgb(bar().barColor) end
local function theme(name) return rgb(F.theme[name]) end
-- A fresh world for each case: out of combat, one speed, defaults, no run,
-- the speed read again.
local function fresh()
    W.combat = false
    W.autoRepeat, W.autoRepeatError, W.unknownEvents = nil, nil, nil
    sw.bar.secretAspects = {}
    W.barRefusesSecretRange = nil
    W.rangedReadableInCombat = nil
    W.player.rangedSpeed = 2.091
    C_Spell.IsAutoRepeatSpell = realAutoRepeat
    local d = ns.DEFAULTS.shot
    for k, v in pairs(d) do db.shot[k] = v end
    ns.Apply()
    T.fire("PLAYER_ENTERING_WORLD", false, false)
    T.eq(sw.state, "hidden", "fresh: hidden")
end
local function case(name, fn)
    local ok, err = pcall(fn)
    T.check(ok, name .. ": " .. tostring(err))
    W.combat = false
    fresh()
end
-- One run in combat with the speed known from before (cached) and the
-- first shot taken.
local function combatRun(spell)
    spell = spell or AUTO
    T.enterCombat()
    T.autoRepeat(spell)
    T.castSucceeded(spell)
end

-- 1. Defaults and limits --------------------------------------------------
case("defaults", function()
    local d = ns.DEFAULTS.shot
    T.eq(d.enabled, true, "enabled by default")
    T.eq(d.width, 96, "width 96")
    T.eq(d.height, 12, "height 12")
    T.eq(d.clipMark, true, "clip mark on")
    T.eq(d.showTime, false, "time off")
    local keys = {}
    for k in pairs(d) do keys[#keys + 1] = k end
    table.sort(keys)
    T.eq(table.concat(keys, ","), "clipMark,enabled,height,showTime,width", "exactly these settings")
    T.eq(ns.LIMITS["shot.width"][1] .. "," .. ns.LIMITS["shot.width"][2], "80,400", "width limit")
    T.eq(ns.LIMITS["shot.height"][1] .. "," .. ns.LIMITS["shot.height"][2], "4,30", "height limit")
    T.eq(F.DB.limits.Units["shot.width"][2], 400, "the limit is the module's")
    -- The limits clamp what is stored.
    db.shot.width, db.shot.height = 9999, 1
    ns.host:SetLimits({ ["shot.width"] = { 80, 399 }, ["shot.height"] = { 5, 30 } })
    T.eq(db.shot.width, 399, "a wide bar is clamped")
    T.eq(db.shot.height, 5, "a thin bar is clamped")
    ns.host:SetLimits({ ["shot.width"] = { 80, 400 }, ["shot.height"] = { 4, 30 } })
end)

-- 2. Hidden at login; START, then a shot ------------------------------------
case("hidden at login", function()
    T.check(S ~= nil and sw ~= nil, "ns.ShotBar and ns.shot exist")
    T.eq(_G.FathomUnits_shot, sw.frame, "the frame is named FathomUnits_shot")
    T.eq(S.CLIP, 0.5, "CLIP")
    T.eq(S.HOLD, 0.4, "HOLD")
    T.eq(S.FADE, 0.4, "FADE")
    T.eq(S.MIN_SHOT, 0.5, "MIN_SHOT")
    T.eq(S.MAX_SHOT, 5.0, "MAX_SHOT")
    T.eq(S.CAP_CACHED, 1.25, "CAP_CACHED")
    T.eq(S.CAP_MEASURED, 1.5, "CAP_MEASURED")
    for _, id in ipairs({ 75, 5019, 2480, 7918, 7919, 2764 }) do
        T.check(S.SPELLS[id], "SPELLS has " .. id)
    end
    T.check(not S.SPELLS[133], "SPELLS has not 133 (Fireball)")
    T.check(not sw.frame:IsShown(), "hidden at login")
    T.check(sw.frame.scripts.OnUpdate == nil, "no OnUpdate while hidden")
    T.eq(sw.state, "hidden", "state hidden")
    T.check(sw.events.events.START_AUTOREPEAT_SPELL, "listening for auto-repeat")
    T.autoRepeat(AUTO)
    T.check(sw.frame:IsShown(), "START shows the bar")
    T.eq(sw.state, "waiting", "waiting for the first shot")
    T.eq(bar().value, 0, "waiting: empty")
    T.check(not clip():IsShown(), "waiting: no clip band")
    T.eq(text(), "", "waiting: no text")
    T.check(sw.frame.scripts.OnUpdate ~= nil, "an OnUpdate while shown")
    T.castSucceeded(AUTO)
    T.eq(sw.state, "running", "a shot starts the bar")
    T.eq(sw.spell, AUTO, "the spell is Auto Shot")
end)

case("a run started by a shot alone", function()
    T.eq(sw.state, "hidden", "set up: no run, no START")
    T.eq(W.autoRepeat, nil, "set up: the game says nothing is on")
    T.castSucceeded(AUTO)
    T.eq(sw.state, "running", "a shot alone starts the bar")
    T.check(sw.frame:IsShown(), "and it shows")
    T.eq(sw.spell, AUTO, "with the shot's spell")
end)

-- 3. Out of combat: the speed, the text and the clip band ------------------------
case("out of combat", function()
    db.shot.showTime = true
    ns.Apply()
    T.autoRepeat(AUTO)
    T.castSucceeded(AUTO)
    T.eq(sw.source, "speed", "source speed")
    near(sw.duration, 2.091, "duration is the speed")
    near(sw.cached, 2.091, "and is cached")
    T.eq(fill(), theme("good"), "running: the fill colour is good")
    T.nextFrame(0.016)
    T.eq(text(), "2.1", "time left as %.1f")
    secs(1)
    step(0.15)
    near(tonumber(text()), 2.091 - 1.166, "the text counts down", 0.15)
    T.check(clip():IsShown(), "the clip band shows on Auto Shot")
    local barWidth = sw.frame:GetWidth() - 2
    near(clip():GetWidth(), barWidth * 0.5 / 2.091, "its width is the last 0.5 s of the bar")
    near(bar().value / bar().max, 1.166 / 2.091, "the bar is filled by the time passed", 0.05)
    -- Time off: no text.
    db.shot.showTime = false
    ns.Apply()
    step(0.2)
    T.eq(text(), "", "no text with showTime off")
    -- Clip mark off: no band.
    db.shot.clipMark = false
    ns.Apply()
    T.check(not clip():IsShown(), "no band with the clip mark off")
end)

case("the clip band's width comes from the setting", function()
    db.shot.width = 200
    ns.Apply()
    T.autoRepeat(AUTO)
    T.castSucceeded(AUTO)
    T.check(clip():IsShown(), "band shown")
    near(clip():GetWidth(), (200 - 2) * 0.5 / 2.091, "(width - 2) * 0.5 / duration")
    db.shot.width = 120
    ns.Apply()
    near(clip():GetWidth(), (120 - 2) * 0.5 / 2.091, "and follows a new width")
end)

case("clip band is at least 2 px", function()
    W.player.rangedSpeed = 30
    T.fire("UNIT_RANGEDDAMAGE", "player")
    db.shot.width = 80
    ns.Apply()
    T.autoRepeat(AUTO)
    T.castSucceeded(AUTO)
    near(sw.duration, 30, "a slow weapon")
    T.check(clip():IsShown(), "band shown")
    near(clip():GetWidth(), 2, "never narrower than 2 px")
    W.player.rangedSpeed = 0.3
    T.fire("UNIT_RANGEDDAMAGE", "player")
    T.castSucceeded(AUTO)
    near(sw.duration, 0.3, "a speed shorter than the clip")
    near(clip():GetWidth(), 78, "the whole bar (inset 1 px each side) when the cycle is shorter than 0.5 s")
end)

-- 4. In combat ---------------------------------------------------------------
case("in combat", function()
    combatRun()
    T.eq(sw.source, "cached", "the speed is secret: the cached one")
    near(sw.duration, 2.091, "cached duration")
    secs(1.8)
    T.castSucceeded(AUTO)
    T.eq(sw.source, "measured", "a clean second shot is measured")
    near(sw.duration, 1.8, "measured duration")
    near(sw.measured, 1.8, "measured")
    T.check(clip():IsShown(), "the band is still shown")
    near(clip():GetWidth(), (sw.frame:GetWidth() - 2) * 0.5 / 1.8, "and follows the measured time")
    -- The readable speed in combat, if the game shares it: speed first.
    W.rangedReadableInCombat = true
    W.player.rangedSpeed = 1.7
    secs(1.8)
    T.castSucceeded(AUTO)
    T.eq(sw.source, "speed", "a readable speed in combat is used")
    near(sw.duration, 1.7, "speed")
    near(sw.cached, 1.7, "and cached")
end)

-- 5. Interval rejection ------------------------------------------------------
local function twoShots()
    combatRun()
    secs(1.8)
    T.castSucceeded(AUTO)
    near(sw.measured, 1.8, "set up: measured 1.8")
end
case("an Aimed Shot cast between shots", function()
    twoShots()
    secs(0.9)
    T.fire("UNIT_SPELLCAST_START", "player", "G1", AIMED)
    secs(1.0)
    T.castSucceeded(AUTO)
    near(sw.measured, 1.8, "the interval with an Aimed Shot START is rejected; the old one kept")
    T.eq(sw.source, "measured", "still measured")
end)
case("an Aimed Shot that went off between shots", function()
    twoShots()
    secs(0.9)
    T.castSucceeded(AIMED)
    secs(1.0)
    T.castSucceeded(AUTO)
    near(sw.measured, 1.8, "a SUCCEEDED of another spell spoils it too")
end)
case("a stop between shots", function()
    twoShots()
    secs(0.9)
    T.autoRepeat(nil)
    secs(0.2)
    T.autoRepeat(AUTO)
    T.eq(sw.measured, nil, "the new run starts with measured = nil, right after START")
    secs(0.8)
    T.castSucceeded(AUTO)
    T.eq(sw.measured, nil, "the interval across a STOP is not measured")
    T.eq(sw.source, "cached", "and not used: the cached speed stays")
end)
case("an interval below the minimum", function()
    twoShots()
    secs(0.3)
    T.castSucceeded(AUTO)
    near(sw.measured, 1.8, "0.3 s is not a shot cycle")
end)
case("an interval above the cap", function()
    twoShots()
    -- cached 2.091: the cap is 1.25 times that, 2.614.
    secs(2.5)
    T.castSucceeded(AUTO)
    near(sw.measured, 2.5, "2.5 s is under the cap")
    secs(2.7)
    T.castSucceeded(AUTO)
    near(sw.measured, 2.5, "2.7 s is over it: the old one kept")
end)
case("the cap with no cached speed", function()
    combatRun()
    T.fire("PLAYER_EQUIPMENT_CHANGED", 16, false)
    T.eq(sw.cached, nil, "set up: no cached speed")
    secs(1.0)
    T.castSucceeded(AUTO) -- the first shot after the swap: not measured, but a clean start
    secs(5.5)
    T.castSucceeded(AUTO)
    T.eq(sw.measured, nil, "over MAX_SHOT: not measured")
    secs(4.0)
    T.castSucceeded(AUTO)
    near(sw.measured, 4.0, "up to MAX_SHOT")
    -- With a measured interval (and no cached speed) the cap is 1.5 times it,
    -- and MAX_SHOT no longer applies. Measured 4.0: the cap is 6.0.
    -- 5.5 is over MAX_SHOT (5.0) but under 6.0: accepted only by the 1.5 rule.
    secs(5.5)
    T.castSucceeded(AUTO)
    near(sw.measured, 5.5, "5.5 s: over MAX_SHOT but under 1.5 x 4.0, accepted")
    -- Measured 5.5: the cap is 8.25. 8.0 is under it and 8.5 over it.
    secs(8.5)
    T.castSucceeded(AUTO)
    near(sw.measured, 5.5, "8.5 s: over 1.5 x 5.5 (8.25), rejected")
    secs(8.0)
    T.castSucceeded(AUTO)
    near(sw.measured, 8.0, "8.0 s: under 8.25, accepted")
end)
case("the 1.5 times cap below MAX_SHOT", function()
    combatRun()
    T.fire("PLAYER_EQUIPMENT_CHANGED", 16, false)
    T.eq(sw.cached, nil, "set up: no cached speed")
    secs(2.0)
    T.castSucceeded(AUTO) -- the first shot after the swap: not measured
    secs(2.0)
    T.castSucceeded(AUTO)
    near(sw.measured, 2.0, "set up: measured 2.0, the cap is 3.0")
    -- 3.5 is under MAX_SHOT (5.0) and is rejected only by the 1.5 rule.
    secs(3.5)
    T.castSucceeded(AUTO)
    near(sw.measured, 2.0, "3.5 s: under MAX_SHOT, over 1.5 x 2.0, rejected")
    secs(2.9)
    T.castSucceeded(AUTO)
    near(sw.measured, 2.9, "2.9 s: under 3.0, accepted")
end)
case("a wand shot and an Auto Shot are not one pair", function()
    combatRun(WAND)
    secs(1.8)
    T.castSucceeded(AUTO)
    T.eq(sw.measured, nil, "1.8 s between a wand shot and an Auto Shot: not measured")
    T.eq(sw.spell, AUTO, "the run follows the new spell")
    secs(1.8)
    T.castSucceeded(AUTO)
    near(sw.measured, 1.8, "a clean Auto Shot pair 1.8 s apart measures")
end)

-- 6. Held ----------------------------------------------------------------------
case("held", function()
    db.shot.showTime = true
    ns.Apply()
    T.autoRepeat(AUTO)
    T.castSucceeded(AUTO)
    step(2.0)
    T.eq(sw.state, "running", "running before the time is up")
    step(0.3)
    T.eq(sw.state, "held", "held once the time is up")
    T.eq(bar().value, bar().max, "the bar is full")
    T.eq(fill(), theme("dim"), "in the dim colour")
    T.check(clip():IsShown(), "the clip band still shows on Auto Shot")
    T.eq(text(), "0.0", "the text says 0.0")
    step(3.0)
    T.eq(sw.state, "held", "it waits: no looping")
    T.eq(bar().value, bar().max, "still full")
    T.castSucceeded(AUTO)
    T.eq(sw.state, "running", "the next shot runs it again")
    T.eq(fill(), theme("good"), "in the good colour")
    step(0.1)
    T.check(bar().value / bar().max < 0.1, "from empty")
    -- A new theme while held keeps the dim colour.
    step(2.5)
    T.eq(sw.state, "held", "held again")
    F.bus.Fire("THEME_CHANGED")
    T.eq(sw.state, "held", "still held after a theme change")
    T.eq(fill(), theme("dim"), "and still dim")
end)

-- 7. Secret speed, nothing cached --------------------------------------------------
case("secret speed with nothing cached", function()
    db.shot.showTime = true
    ns.Apply()
    T.enterCombat()
    T.fire("PLAYER_EQUIPMENT_CHANGED", 16, false)
    T.eq(sw.cached, nil, "set up: nothing cached")
    T.autoRepeat(AUTO)
    T.castSucceeded(AUTO)
    T.eq(sw.state, "running", "running")
    T.eq(sw.source, "secret", "source secret")
    T.eq(sw.duration, nil, "no duration")
    T.check(bar().secretAspects.BarValue, "the bar got the secret as its maximum")
    T.eq(bar().max, 2.091, "(that very speed)")
    T.eq(bar().min, 0, "from 0")
    step(1.0)
    T.eq(text(), "", "no text")
    T.check(not clip():IsShown(), "no clip band")
    near(bar().value, 1.0, "the value is the time since the shot", 0.06)
    -- Every update without a comparison of the secret (the secret mock
    -- raises on one), and a second shot in the middle of it: the interval
    -- (under MAX_SHOT) is measured, so the bar knows its length from then on.
    step(2.0)
    T.castSucceeded(AUTO)
    T.eq(sw.source, "measured", "the second shot's interval is measured")
    near(sw.duration, 3.0, "3 s", 0.1)
    T.eq(bar().max, sw.duration, "the bar's range is the measured time")
end)

case("a bar that refuses a secret range", function()
    db.shot.showTime = true
    ns.Apply()
    T.enterCombat()
    T.fire("PLAYER_EQUIPMENT_CHANGED", 16, false)
    T.eq(sw.cached, nil, "set up: nothing cached")
    W.barRefusesSecretRange = true
    T.autoRepeat(AUTO)
    T.castSucceeded(AUTO) -- raises here if the bar's refusal isn't caught
    T.eq(sw.state, "running", "running")
    T.eq(sw.source, nil, "source nil: the secret was not taken")
    T.eq(sw.duration, nil, "no duration")
    step(1.0)
    T.eq(bar().value, 0, "an empty bar")
    T.eq(text(), "", "no text")
    T.check(not clip():IsShown(), "no clip band")
end)

-- 8. Unknown --------------------------------------------------------------------------
case("unknown speed", function()
    db.shot.showTime = true
    ns.Apply()
    W.player.rangedSpeed = nil
    T.fire("PLAYER_EQUIPMENT_CHANGED", 16, false)
    T.eq(sw.cached, nil, "nothing cached")
    T.autoRepeat(AUTO)
    T.castSucceeded(AUTO)
    T.eq(sw.source, nil, "source nil")
    T.eq(sw.duration, nil, "no duration")
    T.check(sw.frame:IsShown(), "the bar is shown")
    step(0.5)
    T.eq(bar().value, 0, "looks like waiting: empty")
    T.eq(text(), "", "no text")
    T.check(not clip():IsShown(), "no clip band")
end)

-- 9. Wand and Shoot ----------------------------------------------------------------------
for _, spell in ipairs({ WAND, SHOOT_BOW }) do
    case("spell " .. spell, function()
        db.shot.showTime = true
        ns.Apply()
        T.autoRepeat(spell)
        T.castSucceeded(spell)
        T.eq(sw.state, "running", "running")
        T.eq(sw.spell, spell, "spell")
        near(sw.duration, 2.091, "duration")
        step(0.2)
        T.check(not clip():IsShown(), "no clip band")
        T.check(text() ~= "", "a time")
    end)
end

for _, spell in ipairs({ WAND, SHOOT_BOW }) do
    case("spell " .. spell .. " in combat", function()
        -- Measured in combat; the spell's own START is not foreign.
        combatRun(spell)
        secs(0.5)
        T.fire("UNIT_SPELLCAST_START", "player", "G1", spell)
        secs(1.3)
        T.castSucceeded(spell)
        near(sw.measured, 1.8, "the spell's own START doesn't spoil the measurement")
        T.check(not clip():IsShown(), "still no clip band")
    end)
end

-- 10. Other spells ----------------------------------------------------------------------
case("other spells are not shots", function()
    T.castSucceeded(Secret.new(AUTO))
    T.eq(sw.state, "hidden", "a secret spell ID is not a shot")
    T.castSucceeded(133)
    T.eq(sw.state, "hidden", "nor a spell that isn't ranged")
    T.autoRepeat(AUTO)
    T.castSucceeded(133)
    T.eq(sw.state, "waiting", "nor while waiting")
    T.eq(sw.lastShot, nil, "no shot recorded")
end)
case("a secret spell ID between shots", function()
    combatRun()
    secs(0.9)
    T.castSucceeded(Secret.new(AIMED))
    secs(0.9)
    T.castSucceeded(AUTO)
    T.eq(sw.measured, nil, "spoils the measurement")
    T.eq(sw.source, "cached", "so the cached speed stays")
    secs(0.9)
    T.fire("UNIT_SPELLCAST_START", "player", "G2", Secret.new(AIMED))
    secs(0.9)
    T.castSucceeded(AUTO)
    T.eq(sw.measured, nil, "a secret START as well")
    secs(0.9)
    T.castSucceeded(133)
    secs(0.9)
    T.castSucceeded(AUTO)
    T.eq(sw.measured, nil, "and a spell that isn't ranged")
    secs(1.8)
    T.castSucceeded(AUTO)
    near(sw.measured, 1.8, "a clean pair measures again")
end)

-- 11. Ending --------------------------------------------------------------------------------
case("ending", function()
    T.autoRepeat(AUTO)
    T.castSucceeded(AUTO)
    step(0.5)
    T.autoRepeat(nil)
    T.eq(sw.state, "ending", "STOP ends it")
    T.check(sw.frame:IsShown(), "still shown")
    T.eq(sw.frame.alpha, 1, "at full")
    step(0.3)
    T.eq(sw.frame.alpha, 1, "held for HOLD")
    step(0.2)
    T.check(sw.frame.alpha < 1 and sw.frame.alpha > 0, "then fading")
    step(0.5)
    T.check(not sw.frame:IsShown(), "hidden after HOLD + FADE")
    T.eq(sw.state, "hidden", "state hidden")
    T.check(sw.frame.scripts.OnUpdate == nil, "no OnUpdate")
    T.eq(sw.frame.alpha, 1, "ready at full alpha")
    -- A START during the fade begins again.
    T.autoRepeat(AUTO)
    T.castSucceeded(AUTO)
    T.autoRepeat(nil)
    step(0.6)
    T.check(sw.frame.alpha < 1, "fading")
    T.autoRepeat(AUTO)
    T.check(sw.frame:IsShown(), "shown")
    T.eq(sw.frame.alpha, 1, "at full again")
    T.check(sw.state == "waiting" or sw.state == "running", "waiting or running again")
    -- So does a shot (a missed START, as after a /reload).
    T.autoRepeat(nil)
    step(0.6)
    T.castSucceeded(AUTO)
    T.eq(sw.frame.alpha, 1, "a shot during the fade: at full")
    T.eq(sw.state, "running", "running")
end)

-- 12. Loading screen -----------------------------------------------------------------------
case("a loading screen", function()
    T.autoRepeat(AUTO)
    T.castSucceeded(AUTO)
    W.autoRepeat = nil
    T.fire("PLAYER_ENTERING_WORLD", false, false)
    T.eq(sw.state, "hidden", "hides the bar")
    T.check(not sw.frame:IsShown(), "frame hidden")
    T.eq(sw.lastShot, nil, "forgets the last shot")
    T.eq(sw.measured, nil, "and the measurement")
    T.eq(sw.spell, nil, "and the spell")
    -- Auto Shot still on: a run again with its spell.
    T.autoRepeat(AUTO)
    T.castSucceeded(AUTO)
    T.fire("PLAYER_ENTERING_WORLD", false, false)
    T.check(sw.state ~= "hidden", "a run starts again while Auto Shot is on")
    T.eq(sw.spell, AUTO, "with that spell")
    T.check(sw.frame:IsShown(), "shown")
    -- Without the API, or with one that raises.
    W.autoRepeat = nil
    T.fire("PLAYER_ENTERING_WORLD", false, false)
    T.noAutoRepeatApi()
    T.check(C_Spell.IsAutoRepeatSpell == nil, "set up: no API")
    T.fire("PLAYER_ENTERING_WORLD", false, false)
    T.eq(sw.state, "hidden", "no API: hidden, no error")
    T.autoRepeat(AUTO)
    T.castSucceeded(AUTO)
    T.eq(sw.state, "running", "no API: the events are enough")
    C_Spell.IsAutoRepeatSpell = realAutoRepeat
    W.autoRepeatError = true
    T.fire("PLAYER_ENTERING_WORLD", false, false)
    T.eq(sw.state, "hidden", "an API that raises: hidden, no error")
    T.autoRepeat(AUTO)
    T.castSucceeded(AUTO)
    -- The API raises: nothing says it is still on, so the bar is held after
    -- the duration and ends 10 s after the shot, not before.
    step(2.3)
    T.eq(sw.state, "held", "an API that raises: held after the duration")
    step(7.0)
    T.eq(sw.state, "held", "still held 9.3 s after the shot")
    step(1.0)
    T.check(sw.state == "ending" or sw.state == "hidden", "ended 10.3 s after the shot, got " .. sw.state)
end)

-- 13. Missed STOP --------------------------------------------------------------------------
case("a missed STOP with the API", function()
    T.autoRepeat(AUTO)
    T.castSucceeded(AUTO)
    W.autoRepeat = nil -- the STOP never came
    step(2.0)
    T.eq(sw.state, "running", "still running before the time is up")
    step(0.4)
    T.check(sw.state == "ending" or sw.state == "hidden", "ends shortly after being held, got " .. sw.state)
    step(1.0)
    T.eq(sw.state, "hidden", "and goes")
end)
case("a missed STOP without the API", function()
    T.noAutoRepeatApi()
    T.autoRepeat(AUTO)
    T.castSucceeded(AUTO)
    step(2.2)
    T.eq(sw.state, "held", "held")
    step(7.0)
    T.eq(sw.state, "held", "still held 9.2 s after the shot")
    step(1.5)
    T.check(sw.state == "ending" or sw.state == "hidden", "ended 10.7 s after the shot, got " .. sw.state)
end)
case("still on: held, not ended before 10 s", function()
    T.autoRepeat(AUTO)
    T.castSucceeded(AUTO)
    step(9.75)
    T.eq(sw.state, "held", "the API says on: held 9.75 s after the shot, not ended")
    step(0.55)
    T.check(sw.state == "ending" or sw.state == "hidden",
        "10.3 s with no shot ends it even with the API saying on, got " .. sw.state)
end)
local function over() return sw.state == "ending" or sw.state == "hidden" end
case("waiting ends after 10 s with no shot", function()
    T.autoRepeat(AUTO)
    T.eq(sw.state, "waiting", "set up: waiting")
    step(9.75)
    T.eq(sw.state, "waiting", "the API says on: still waiting after 9.75 s")
    step(0.55)
    T.check(over(), "10.3 s with no shot ends it, got " .. sw.state)
end)
case("a plain false ends waiting within 0.3 s", function()
    T.autoRepeat(AUTO)
    T.eq(sw.state, "waiting", "set up: waiting")
    W.autoRepeat = nil -- the STOP never came; the API says false
    step(0.3)
    T.check(over(), "ended within 0.3 s, got " .. sw.state)
end)
case("running on a secret range ends after 10 s with no shot", function()
    T.enterCombat()
    T.fire("PLAYER_EQUIPMENT_CHANGED", 16, false)
    T.autoRepeat(AUTO)
    T.castSucceeded(AUTO)
    T.eq(sw.source, "secret", "set up: a secret range")
    step(9.75)
    T.eq(sw.state, "running", "the API says on: still running at 9.75 s")
    step(0.55)
    T.check(over(), "10.3 s with no shot ends it, got " .. sw.state)
end)
case("a plain false ends a secret run within 0.3 s", function()
    T.enterCombat()
    T.fire("PLAYER_EQUIPMENT_CHANGED", 16, false)
    T.autoRepeat(AUTO)
    T.castSucceeded(AUTO)
    T.eq(sw.source, "secret", "set up: a secret range")
    W.autoRepeat = nil
    step(0.3)
    T.check(over(), "ended within 0.3 s, got " .. sw.state)
end)
case("a plain false ends a run with no known length within 0.3 s", function()
    W.player.rangedSpeed = nil
    T.fire("PLAYER_EQUIPMENT_CHANGED", 16, false)
    T.autoRepeat(AUTO)
    T.castSucceeded(AUTO)
    T.eq(sw.source, nil, "set up: source nil")
    W.autoRepeat = nil
    step(0.3)
    T.check(over(), "ended within 0.3 s, got " .. sw.state)
end)
case("a shot every 2 s keeps the bar up", function()
    T.autoRepeat(AUTO)
    for i = 1, 8 do
        T.castSucceeded(AUTO)
        step(2.0)
        T.check(sw.state == "running" or sw.state == "held", "plain: shot " .. i .. ", got " .. sw.state)
    end
    -- And with a secret range, the same.
    fresh()
    T.enterCombat()
    T.fire("PLAYER_EQUIPMENT_CHANGED", 16, false)
    T.autoRepeat(AUTO)
    for i = 1, 8 do
        T.castSucceeded(AUTO)
        step(2.0)
        T.check(sw.state == "running" or sw.state == "held", "secret: shot " .. i .. ", got " .. sw.state)
    end
    T.check(sw.frame:IsShown(), "still shown after 16 s")
end)

-- 14. Equipment -------------------------------------------------------------------------------
case("a weapon swap between shots", function()
    T.enterCombat()
    T.autoRepeat(AUTO)
    T.castSucceeded(AUTO)
    secs(1.8)
    T.castSucceeded(AUTO)
    near(sw.measured, 1.8, "set up: measured")
    T.fire("PLAYER_EQUIPMENT_CHANGED", 16, false)
    secs(1.8)
    T.castSucceeded(AUTO)
    T.eq(sw.measured, nil, "the interval across a swap is not measured")
    secs(1.8)
    T.castSucceeded(AUTO)
    near(sw.measured, 1.8, "the next clean pair measures again")
end)
case("equipment changed", function()
    combatRun()
    secs(1.8)
    T.castSucceeded(AUTO)
    near(sw.measured, 1.8, "set up: measured")
    near(sw.cached, 2.091, "set up: cached")
    T.fire("PLAYER_EQUIPMENT_CHANGED", 16, false)
    T.eq(sw.cached, nil, "unreadable: the cache goes")
    T.eq(sw.measured, nil, "and the measurement")
    W.combat = false
    -- A readable speed out of combat, with a measurement from an earlier run
    -- in combat: the measurement goes, the cache is the new speed.
    T.fire("PLAYER_ENTERING_WORLD", false, false)
    combatRun()
    secs(1.8)
    T.castSucceeded(AUTO)
    near(sw.measured, 1.8, "set up: measured in combat")
    T.leaveCombat()
    W.player.rangedSpeed = 3.4
    T.fire("PLAYER_EQUIPMENT_CHANGED", 16, false)
    T.eq(sw.measured, nil, "readable: the measurement still goes")
    near(sw.cached, 3.4, "and the cache is the new speed")
    W.player.rangedSpeed = 3.0
    T.fire("PLAYER_EQUIPMENT_CHANGED", 16, false)
    near(sw.cached, 3.0, "readable: the cache is updated")
    W.player.rangedSpeed = 2.5
    T.fire("UNIT_RANGEDDAMAGE", "player")
    near(sw.cached, 2.5, "UNIT_RANGEDDAMAGE refreshes it")
    W.player.rangedSpeed = 2.2
    T.enterCombat()
    T.leaveCombat()
    near(sw.cached, 2.2, "so does leaving combat")
    W.player.rangedSpeed = 2.0
    T.fire("PLAYER_ENTERING_WORLD", false, false)
    near(sw.cached, 2.0, "and a loading screen")
    -- A speed that can't be read in combat leaves the cache alone, on other events.
    T.enterCombat()
    T.fire("UNIT_RANGEDDAMAGE", "player")
    near(sw.cached, 2.0, "a secret speed doesn't touch the cache")
end)

-- 15. Turning off ---------------------------------------------------------------------------------
case("turning off", function()
    T.autoRepeat(AUTO)
    T.castSucceeded(AUTO)
    T.check(sw.frame:IsShown(), "set up: running")
    db.shot.enabled = false
    ns.Apply()
    T.check(not sw.frame:IsShown(), "hidden at once")
    T.eq(sw.state, "hidden", "no fade")
    T.eq(sw.frame.alpha, 1, "at full alpha")
    T.check(next(sw.events.events) == nil, "no events")
    T.autoRepeat(AUTO)
    T.castSucceeded(AUTO)
    T.check(not sw.frame:IsShown(), "a later shot doesn't show it")
    T.autoRepeat(nil)
    db.shot.enabled = true
    ns.Apply()
    T.check(sw.events.events.UNIT_SPELLCAST_SUCCEEDED ~= nil, "listening again")
    T.check(not sw.frame:IsShown(), "and hidden until a run")
    -- A profile switch lays the bar out again.
    db.shot.width, db.shot.height = 150, 20
    F.bus.Fire("PROFILE_CHANGED")
    T.eq(sw.frame:GetWidth(), 150, "width follows the profile")
    T.eq(sw.frame:GetHeight(), 20, "height follows the profile")
    db.shot.width = 200
    F.bus.Fire("LIMITS_CHANGED")
    T.eq(sw.frame:GetWidth(), 200, "and a limit change")
    T.eq(ns.shot.frame:GetHeight() > 0, true, "the frame has a size while hidden")
end)
case("a client without UNIT_RANGEDDAMAGE", function()
    W.unknownEvents = { UNIT_RANGEDDAMAGE = true }
    ns.Apply()
    sw:Enable(false)
    sw:Enable(true)
    T.check(sw.events.events.UNIT_SPELLCAST_SUCCEEDED ~= nil, "the other events are registered")
    T.check(sw.events.events.UNIT_RANGEDDAMAGE == nil, "that one isn't")
    T.autoRepeat(AUTO)
    T.castSucceeded(AUTO)
    T.eq(sw.state, "running", "it runs")
end)

-- 16. Theme --------------------------------------------------------------------------------------------
case("theme", function()
    T.autoRepeat(AUTO)
    T.castSucceeded(AUTO)
    T.eq(fill(), theme("good"), "the fill is good")
    local good = F.theme.good
    local old = good[1]
    good[1] = (old + 0.37) % 1
    F.bus.Fire("THEME_CHANGED")
    T.eq(bar().barColor[1], good[1], "restyled on THEME_CHANGED")
    good[1] = old
    F.bus.Fire("THEME_CHANGED")
end)

-- 17. Globals the client doesn't have ----------------------------------------------------------------------
case("missing globals", function()
    T.eq(_G.IsCurrentSpell, nil, "IsCurrentSpell is nil")
    T.eq(_G.IsAutoRepeatSpell, nil, "IsAutoRepeatSpell is nil")
    T.eq(C_Spell.IsCurrentSpell, nil, "C_Spell.IsCurrentSpell is nil")
    T.autoRepeat(AUTO)
    T.castSucceeded(AUTO)
    step(2.5)
    T.eq(sw.state, "held", "and the module runs")
    local allowed = { UNIT_SPELLCAST_SUCCEEDED = true, UNIT_SPELLCAST_START = true, START_AUTOREPEAT_SPELL = true,
        STOP_AUTOREPEAT_SPELL = true, PLAYER_ENTERING_WORLD = true, PLAYER_REGEN_ENABLED = true,
        PLAYER_EQUIPMENT_CHANGED = true, UNIT_RANGEDDAMAGE = true }
    for e in pairs(sw.events.events) do T.check(allowed[e], "event " .. e .. " is one the contract allows") end
    -- The source calls nothing it must not.
    local f = io.open("Fathom_Units/ShotBar.lua", "r")
    T.check(f ~= nil, "ShotBar.lua exists")
    if f then
        local src = f:read("*a")
        f:close()
        src = src:gsub("%-%-[^\n]*", "")
        for _, name in ipairs({ "IsCurrentSpell", "IsAutoRepeatSpell%f[^%w_]", "UnitAttackSpeed", "CombatLogGetCurrentEventInfo",
            "COMBAT_LOG_EVENT_UNFILTERED", "PLAYER_ENTER_COMBAT", "PLAYER_LEAVE_COMBAT", "issecretvalue" }) do
            local at = src:find(name)
            -- C_Spell.IsAutoRepeatSpell is the one allowed use of that name.
            if name:find("IsAutoRepeatSpell", 1, true) then
                at = nil
                for pos in src:gmatch("()IsAutoRepeatSpell") do
                    if src:sub(pos - 8, pos - 1) ~= "C_Spell." then at = pos end
                end
            end
            T.check(at == nil, "ShotBar.lua doesn't use " .. name)
        end
    end
end)

-- 18. Settings and Edit Mode --------------------------------------------------------------------------------
case("settings", function()
    local options = F.settingsPages.Units.options
    local tab
    for i, o in ipairs(options) do
        if o.type == "tab" and o.text == "Focus cast bar" then tab = i end
    end
    T.check(tab ~= nil, "the Focus cast bar tab is there")
    local n = tab + 1
    while options[n] and options[n].type ~= "tab" do n = n + 1 end
    T.eq(options[n].text, "Shot timer", "the next tab is Shot timer")
    local rows, after = {}, n + 1
    while options[after] and options[after].type ~= "tab" do rows[#rows + 1] = options[after]; after = after + 1 end
    T.eq(options[after].text, "Class power", "and Class power follows it")
    T.eq(#rows, 7, "seven rows")
    local want = {
        { "text" }, { "text" },
        { "toggle", "Bar shown", "shot.enabled" },
        { "slider", "Width", "shot.width", 2 },
        { "slider", "Height", "shot.height", 1 },
        { "toggle", "Auto Shot clip window", "shot.clipMark" },
        { "toggle", "Time left (when known)", "shot.showTime" },
    }
    for i, w in ipairs(want) do
        local r = rows[i]
        T.eq(r.type, w[1], "row " .. i .. " type")
        if w[2] then T.eq(r.label, w[2], "row " .. i .. " label") end
        if w[3] then T.eq(r.key, w[3], "row " .. i .. " key") end
        if w[4] then T.eq(r.step, w[4], "row " .. i .. " step") end
    end
    T.eq(rows[4].min, 80, "the width slider takes the limit")
    T.eq(rows[5].max, 30, "and the height slider")
    T.check(rows[3].enabledWhen == nil, "Bar shown is never greyed")
    for i = 4, 7 do
        T.check(rows[i].enabledWhen ~= nil and rows[i].enabledWhen() == true, "row " .. i .. " usable with the bar on")
    end
    db.shot.enabled = false
    for i = 4, 7 do
        T.check(not rows[i].enabledWhen(), "row " .. i .. " greyed with the bar off")
    end
    db.shot.enabled = true
end)
case("Edit Mode", function()
    local E = F.EditMode
    for _, preset in ipairs({ "DPS", "Tank" }) do
        E.ApplyPreset(preset)
        local p, x, y = E.Position("Units.shot")
        T.eq(p .. "," .. x .. "," .. y, "CENTER,0,-164", preset .. " puts it under the player and target frames")
    end
    E.ApplyPreset("Healer")
    local p, x, y = E.Position("Units.shot")
    T.eq(p .. "," .. x .. "," .. y, "CENTER,-240,-46", "Healer puts it by the raid frames")
    E.ApplyPreset("DPS")
    local function overlay()
        for _, child in ipairs(UIParent.children) do
            if child.label and child.label.text == "Shot timer" and child:IsShown() then return child end
        end
    end
    EventRegistry:TriggerEvent("EditMode.Enter")
    local o = overlay()
    T.check(o ~= nil, "an outline labelled Shot timer in Edit Mode")
    T.eq(o and o.width, db.shot.width, "the outline is the bar's width")
    T.eq(o and o.height, math.max(16, db.shot.height), "and height (Edit Mode outlines are at least 16 high)")
    EventRegistry:TriggerEvent("EditMode.Exit")
    db.shot.enabled = false
    EventRegistry:TriggerEvent("EditMode.Enter")
    T.check(overlay() == nil, "no outline with the bar switched off")
    EventRegistry:TriggerEvent("EditMode.Exit")
    db.shot.enabled = true
    -- The setting changed while Edit Mode is open: the outline follows.
    EventRegistry:TriggerEvent("EditMode.Enter")
    T.check(overlay() ~= nil, "open: the outline is there")
    db.shot.enabled = false
    ns.Apply()
    T.check(overlay() == nil, "switched off while open and applied: the outline hides")
    db.shot.enabled = true
    ns.Apply()
    T.check(overlay() ~= nil, "switched on again and applied: it shows again")
    EventRegistry:TriggerEvent("EditMode.Exit")
end)

-- 19. The time text's font is capped by the bar's height ----------------------------------
case("font cap", function()
    local Th = F.Themes
    local was = Th.FrameTextSetting()
    Th.SetFrameText(1.3)
    local function size(h)
        db.shot.height = h
        ns.Apply()
        return sw.time.font and sw.time.font[2]
    end
    local s4, s12, s30 = size(4), size(12), size(30)
    T.check(type(s4) == "number" and type(s12) == "number" and type(s30) == "number", "the time text has a font size")
    T.check(s4 <= s12, ("at height 4 the text is not larger than at 12 (%s, %s)"):format(tostring(s4), tostring(s12)))
    T.check(s12 <= s30, "and not larger at 12 than at 30")
    T.eq(s4, 10, "a tiny bar keeps the size asked for, 130% text does not grow it")
    T.eq(s30, 13, "a tall bar lets the 130% text grow")
    Th.SetFrameText(was)
end)

T.done("shot")
