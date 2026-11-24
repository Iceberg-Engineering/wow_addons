-- Cast bars (roadmap 2.3).
local T = dofile("tests/lib/wow.lua")
_G.GameTooltip = T.newObject("GameTooltip", "GameTooltip")
_G.PlayerCastingBarFrame = T.newObject("Frame", "PlayerCastingBarFrame", UIParent)
_G.TargetFrame = T.newObject("Frame", "TargetFrame", UIParent)
_G.TargetFrameSpellBar = T.newObject("Frame", "TargetFrameSpellBar", _G.TargetFrame)
_G.TargetFrameSpellBar:RegisterEvent("UNIT_SPELLCAST_START")
_G.GetUnitEmpowerHoldAtMaxTime = function() return 500 end
T.world.units.player = { name = "Tester", class = "PRIEST", isPlayer = true, health = 10, maxHealth = 10 }
T.addon("Fettle_Units")
local F = T.loadAddon("Fettle", { modulesOn = true })
T.login()
local ns = T.world.addons.Fettle_Units.ns
local cb = ns.casts.player
T.check(not cb.frame:IsShown(), "hidden while not casting")
T.check(_G.PlayerCastingBarFrame.parent ~= UIParent, "game cast bar hidden")
T.check(type(cb.events.events.UNIT_SPELLCAST_START) == "table", "cast events per unit")

-- A readable cast: min/max from the times, value from the clock, time text.
T.world.now = 100
T.world.units.player.cast = { name = "Mind Blast", icon = 136224, startMs = 100000, endMs = 101500 }
T.fire("UNIT_SPELLCAST_START", "player")
T.check(cb.frame:IsShown(), "shown when casting")
T.eq(cb.bar.min, 100000, "min from start time")
T.eq(cb.bar.max, 101500, "max from end time")
T.eq(cb.bar.value, 100000, "value from the clock")
T.eq(cb.name.text, "Mind Blast", "spell name")
T.eq(cb.time.text, "1.5", "time left")
T.world.now = 100.5
cb.frame.scripts.OnUpdate(cb.frame, 0.5)
T.eq(cb.bar.value, 100500, "advances")
T.eq(cb.time.text, "1.0", "time left updates")
T.world.units.player.cast = nil
T.fire("UNIT_SPELLCAST_STOP", "player")
T.check(not cb.frame:IsShown(), "hidden when the cast stops")
T.check(cb.frame.scripts.OnUpdate == nil, "no OnUpdate after the cast")

-- Secret times (restricted casts): the bar still works, no maths, no text.
T.world.castsSecret = true
T.world.now = 200
T.world.units.player.cast = { name = "Shadow Word: Pain", startMs = 200000, endMs = 201000, notInterruptible = true }
T.fire("UNIT_SPELLCAST_START", "player")
T.check(cb.bar.secretAspects.BarValue, "secret times handed to the bar")
T.eq(cb.time.text, "", "no time text with secret times")
T.world.now = 200.4
cb.frame.scripts.OnUpdate(cb.frame, 0.4)
T.eq(cb.bar.value, 200400, "advances from the clock")
T.check(cb.shield.secretAspects.Alpha, "shield driven by the secret flag")
T.check(cb.name.secretAspects.Text and cb.name.text == "Shadow Word: Pain", "secret spell name handed to the text as is")
T.world.units.player.cast = nil

-- Channels drain when readable, fill when secret.
T.world.castsSecret = false
T.world.now = 300
T.world.units.player.channel = { name = "Mind Flay", startMs = 300000, endMs = 303000 }
T.fire("UNIT_SPELLCAST_CHANNEL_START", "player")
T.world.now = 301
cb.frame.scripts.OnUpdate(cb.frame, 1)
T.eq(cb.bar.value, 302000, "readable channel drains")
T.world.castsSecret = true
T.fire("UNIT_SPELLCAST_CHANNEL_UPDATE", "player")
cb.frame.scripts.OnUpdate(cb.frame, 0)
T.eq(cb.bar.value, 301000, "secret channel fills")
T.world.castsSecret = false
T.world.units.player.channel = nil
T.fire("UNIT_SPELLCAST_CHANNEL_STOP", "player")
T.check(not cb.frame:IsShown(), "hidden after the channel")

-- A delayed cast moves the end.
T.world.now = 400
T.world.units.player.cast = { name = "Mind Blast", startMs = 400000, endMs = 401500 }
T.fire("UNIT_SPELLCAST_START", "player")
T.world.units.player.cast.endMs = 402000
T.fire("UNIT_SPELLCAST_DELAYED", "player")
T.eq(cb.bar.max, 402000, "delay moves the end")

-- A missed stop event: the bar notices within a quarter second.
T.world.units.player.cast = nil
cb.frame.scripts.OnUpdate(cb.frame, 0.1)
T.check(cb.frame:IsShown(), "not checked before the interval")
cb.frame.scripts.OnUpdate(cb.frame, 0.2)
T.check(not cb.frame:IsShown(), "hidden once the cast is gone, without a stop event")
T.check(cb.frame.scripts.OnUpdate == nil, "and the OnUpdate is gone")

-- Empowered channels (Evoker) fill and include the hold-at-max time.
T.world.now = 500
T.world.units.player.channel = { name = "Fire Breath", startMs = 500000, endMs = 502000, empowered = true, stages = 3 }
T.fire("UNIT_SPELLCAST_EMPOWER_START", "player")
T.eq(cb.bar.max, 502500, "hold time added to the end")
T.world.now = 501
cb.frame.scripts.OnUpdate(cb.frame, 0.1)
T.eq(cb.bar.value, 501000, "empowered channel fills")
T.eq(cb.time.text, "1.5", "time left includes the hold")
T.world.units.player.channel = nil
T.fire("UNIT_SPELLCAST_EMPOWER_STOP", "player")

-- The focus bar works the same way.
T.world.units.focus = { name = "Healer", health = 1, maxHealth = 1, cast = { name = "Heal", startMs = 1, endMs = 2 } }
T.fire("PLAYER_FOCUS_CHANGED")
T.check(ns.casts.focus.frame:IsShown(), "focus cast shown on focus change")

-- A new target that is mid-cast shows at once.
T.world.units.target = { name = "Caster", health = 1, maxHealth = 1, cast = { name = "Fireball", startMs = 1, endMs = 2 } }
T.fire("PLAYER_TARGET_CHANGED")
T.check(ns.casts.target.frame:IsShown(), "target's cast shown on target change")

-- Switched off: no events, hidden.
ns.host:GetDB().cast.target.enabled = false
ns.Apply()
T.check(not ns.casts.target.frame:IsShown(), "hidden when switched off")
T.check(ns.casts.target.events.events.UNIT_SPELLCAST_START == nil, "no events when switched off")
-- The game's target cast bar stops listening but stays with its frame,
-- which calls methods on its parent.
T.check(_G.TargetFrameSpellBar.parent == _G.TargetFrame, "target spell bar keeps its parent")
T.check(not _G.TargetFrameSpellBar:IsShown(), "target spell bar hidden")
T.check(next(_G.TargetFrameSpellBar.events) == nil, "target spell bar stopped listening")
T.check(F.EditMode.Position("Units.cast.player") ~= nil, "cast bar movable in Edit Mode")
-- 2.16: an interrupted cast stays up in red with the word, then fades.
T.world.castsSecret = false
T.world.units.player.channel = nil
T.world.now = 900
T.world.units.player.cast = { name = "Mind Blast", startMs = 900000, endMs = 901500 }
T.fire("UNIT_SPELLCAST_START", "player")
T.world.units.player.cast = nil
T.fire("UNIT_SPELLCAST_INTERRUPTED", "player")
T.check(cb.frame:IsShown(), "an interrupted cast stays up")
T.eq(cb.name.text, "Interrupted", "and says so")
T.eq(cb.bar.value, 1, "full bar")
T.eq(cb.bar.barColor[1], F.theme.bad[1], "in the bad colour")
T.eq(cb.bar.barColor[2], F.theme.bad[2], "(all of it)")
T.fire("UNIT_SPELLCAST_STOP", "player")
T.check(cb.frame:IsShown(), "the stop that follows doesn't cut it short")
cb.frame.scripts.OnUpdate(cb.frame, 0.4)
T.check(cb.frame:IsShown(), "held for a moment")
cb.frame.scripts.OnUpdate(cb.frame, 0.2)
T.check(cb.frame.alpha < 1 and cb.frame.alpha > 0, "then fades")
cb.frame.scripts.OnUpdate(cb.frame, 0.3)
T.check(not cb.frame:IsShown(), "and hides")
T.eq(cb.frame.alpha, 1, "ready to show the next cast at full")
-- Failed the same way.
T.world.units.player.cast = { name = "Smite", startMs = 900000, endMs = 901500 }
T.fire("UNIT_SPELLCAST_START", "player")
T.world.units.player.cast = nil
T.fire("UNIT_SPELLCAST_FAILED", "player")
T.eq(cb.name.text, "Failed", "a failed cast says Failed")
-- A new cast during the fade shows at once.
T.world.units.player.cast = { name = "Flash Heal", startMs = 900100, endMs = 901600 }
T.fire("UNIT_SPELLCAST_START", "player")
T.eq(cb.name.text, "Flash Heal", "a new cast replaces the fading one")
T.eq(cb.frame.alpha, 1, "at full")
T.world.units.player.cast = nil
T.fire("UNIT_SPELLCAST_STOP", "player")
T.check(not cb.frame:IsShown(), "a cast that finishes normally hides at once")
-- A failed attempt with no cast showing says nothing; one during another
-- cast leaves that cast up.
T.fire("UNIT_SPELLCAST_FAILED", "player")
T.check(not cb.frame:IsShown(), "a failed key press with nothing casting shows nothing")
T.world.units.player.cast = { name = "Mind Blast", startMs = 900000, endMs = 901500 }
T.fire("UNIT_SPELLCAST_START", "player")
T.fire("UNIT_SPELLCAST_FAILED", "player")
T.eq(cb.name.text, "Mind Blast", "a failed attempt during a cast leaves the cast up")
T.world.units.player.cast = nil
T.fire("UNIT_SPELLCAST_STOP", "player")

-- A target interrupted, then a new target: the old "Interrupted" goes.
local tcb = ns.casts.target
ns.host:GetDB().cast.target.enabled = true
ns.Apply()
T.world.units.target = { name = "Murloc", health = 10, maxHealth = 10, cast = { name = "Mud", startMs = 900000, endMs = 901000 } }
T.fire("UNIT_SPELLCAST_START", "target")
T.world.units.target.cast = nil
T.fire("UNIT_SPELLCAST_INTERRUPTED", "target")
T.eq(tcb.name.text, "Interrupted", "target's cast interrupted")
T.world.units.target = { name = "Gnoll", health = 10, maxHealth = 10 }
T.fire("PLAYER_TARGET_CHANGED")
T.check(not tcb.frame:IsShown(), "a new target clears the old target's ended cast")

-- Empower stage marks (readable stage lengths).
_G.GetUnitEmpowerStageDuration = function(_, i) return ({ 500, 500, 500 })[i + 1] end
cb.bar.width = 200
T.world.units.player.channel = { name = "Fire Breath", startMs = 500000, endMs = 501500, empowered = true, stages = 3 }
T.fire("UNIT_SPELLCAST_EMPOWER_START", "player")
local shown = 0
for _, t in ipairs(cb.ticks) do if t:IsShown() then shown = shown + 1 end end
T.eq(shown, 3, "a mark at the end of each of the 3 stages")
T.eq(cb.ticks[1].points[1][4], 200 * 500 / 2000, "at the right place (hold included in the bar)")
T.eq(cb.ticks[3].points[1][4], 200 * 1500 / 2000, "the last where the hold begins")
cb.bar.width = 400
cb.bar.scripts.OnSizeChanged(cb.bar)
T.eq(cb.ticks[1].points[1][4], 400 * 500 / 2000, "marks move when the bar is resized")
T.world.castsSecret = true
T.fire("UNIT_SPELLCAST_EMPOWER_UPDATE", "player")
shown = 0
for _, t in ipairs(cb.ticks) do if t:IsShown() then shown = shown + 1 end end
T.eq(shown, 0, "no marks with secret times")
T.world.castsSecret = false
T.world.units.player.channel = nil
T.fire("UNIT_SPELLCAST_EMPOWER_STOP", "player")
T.check(not cb.frame:IsShown(), "empowered cast done")

-- An empower let go before it completed was interrupted.
T.world.units.player.channel = { name = "Fire Breath", startMs = 500000, endMs = 501500, empowered = true, stages = 3 }
T.fire("UNIT_SPELLCAST_EMPOWER_START", "player")
T.world.units.player.channel = nil
T.fire("UNIT_SPELLCAST_EMPOWER_STOP", "player", "E1", 1, false)
T.eq(cb.name.text, "Interrupted", "an empower that didn't complete was interrupted")
cb.frame.scripts.OnUpdate(cb.frame, 1)
T.check(not cb.frame:IsShown(), "faded")
T.world.units.player.channel = { name = "Fire Breath", startMs = 500000, endMs = 501500, empowered = true, stages = 3 }
T.fire("UNIT_SPELLCAST_EMPOWER_START", "player")
T.world.units.player.channel = nil
T.fire("UNIT_SPELLCAST_EMPOWER_STOP", "player", "E2", 1, true)
T.check(not cb.frame:IsShown(), "a completed empower hides at once")

-- A channel stopped by someone's interrupt.
T.world.units.player.channel = { name = "Mind Flay", startMs = 900000, endMs = 903000 }
T.fire("UNIT_SPELLCAST_CHANNEL_START", "player")
T.world.units.player.channel = nil
T.fire("UNIT_SPELLCAST_CHANNEL_STOP", "player", nil, 15407, "Creature-0-1")
T.eq(cb.name.text, "Interrupted", "a channel interrupted by someone says so")
T.eq(cb.shield.alpha, 0, "no shield on an ended bar")
-- A second interrupt event doesn't restart the fade.
cb.frame.scripts.OnUpdate(cb.frame, 0.5)
T.fire("UNIT_SPELLCAST_INTERRUPTED", "player")
cb.frame.scripts.OnUpdate(cb.frame, 0.35)
T.check(not cb.frame:IsShown(), "a repeated interrupt doesn't restart the fade")
T.world.units.player.channel = { name = "Mind Flay", startMs = 900000, endMs = 903000 }
T.fire("UNIT_SPELLCAST_CHANNEL_START", "player")
T.world.units.player.channel = nil
T.fire("UNIT_SPELLCAST_CHANNEL_STOP", "player", nil, 15407, nil)
T.check(not cb.frame:IsShown(), "a channel that ran out hides at once")

-- A new cast part-way through the fade comes back at full.
T.world.units.player.cast = { name = "Mind Blast", startMs = 900000, endMs = 901500 }
T.fire("UNIT_SPELLCAST_START", "player", "G1")
T.world.units.player.cast = nil
T.fire("UNIT_SPELLCAST_INTERRUPTED", "player", "G1")
cb.frame.scripts.OnUpdate(cb.frame, 0.6)
T.check(cb.frame.alpha < 1, "part faded")
T.world.units.player.cast = { name = "Smite", startMs = 900000, endMs = 901500 }
T.fire("UNIT_SPELLCAST_START", "player", "G2")
T.eq(cb.frame.alpha, 1, "a new cast mid-fade is at full")
T.eq(cb.name.text, "Smite", "and named")

-- Matched by castGUID: a failed other spell during a cast says nothing, the
-- shown cast interrupted ends even if the game still reports it a moment.
T.fire("UNIT_SPELLCAST_FAILED", "player", "G9")
T.eq(cb.name.text, "Smite", "another cast's failure leaves this one up")
T.fire("UNIT_SPELLCAST_INTERRUPTED", "player", "G2")
T.eq(cb.name.text, "Interrupted", "the shown cast's interrupt ends it")
T.world.units.player.cast = nil
cb.frame.scripts.OnUpdate(cb.frame, 1)

-- A stage of no length ends the marks.
_G.GetUnitEmpowerStageDuration = function(_, i) return ({ 500, 0, 500 })[i + 1] end
T.world.units.player.channel = { name = "Fire Breath", startMs = 500000, endMs = 501500, empowered = true, stages = 3 }
T.fire("UNIT_SPELLCAST_EMPOWER_START", "player")
shown = 0
for _, t in ipairs(cb.ticks) do if t:IsShown() then shown = shown + 1 end end
T.eq(shown, 1, "no marks after a stage of no length")
T.world.units.player.channel = nil
T.fire("UNIT_SPELLCAST_EMPOWER_STOP", "player", "E3", 1, true)

-- A new target already casting (no start event seen): its interrupt isn't
-- compared with the old target's castGUID.
T.world.units.target = { name = "Murloc", health = 10, maxHealth = 10, cast = { name = "Mud", startMs = 900000, endMs = 901000 } }
T.fire("PLAYER_TARGET_CHANGED")
T.fire("UNIT_SPELLCAST_START", "target", "T1")
T.world.units.target = { name = "Gnoll", health = 10, maxHealth = 10, cast = { name = "Bark", startMs = 900000, endMs = 901000 } }
T.fire("PLAYER_TARGET_CHANGED")
T.eq(tcb.name.text, "Bark", "new target's cast shown")
T.world.units.target.cast = nil
T.fire("UNIT_SPELLCAST_INTERRUPTED", "target", "T2")
T.eq(tcb.name.text, "Interrupted", "and its interrupt shows")

-- In a vehicle the player bar shows the vehicle's casts (roadmap 2.15).
T.check(cb.events.events.UNIT_SPELLCAST_START[2] == "vehicle", "player bar listens for the vehicle too")
T.world.units.vehicle = { name = "Siege Engine", health = 1, maxHealth = 1 }
T.world.inVehicle = true
T.fire("UNIT_ENTERED_VEHICLE", "player")
T.world.units.vehicle.cast = { name = "Hurl Boulder", startMs = 900000, endMs = 902000 }
T.fire("UNIT_SPELLCAST_START", "vehicle", "V1")
T.eq(cb.name.text, "Hurl Boulder", "the vehicle's cast shows")
T.fire("UNIT_SPELLCAST_STOP", "player")
T.check(cb.frame:IsShown(), "a player event doesn't touch it")
T.fire("UNIT_SPELLCAST_START", "player", "P1")
T.fire("VEHICLE_UPDATE")
T.eq(cb.name.text, "Hurl Boulder", "a seat update that changes nothing keeps the cast")
T.fire("UNIT_SPELLCAST_INTERRUPTED", "vehicle", "V1")
T.eq(cb.name.text, "Interrupted", "the vehicle's interrupt still matches after a player cast event")
cb.frame.scripts.OnUpdate(cb.frame, 1)
T.world.units.vehicle.cast = nil
T.fire("UNIT_SPELLCAST_STOP", "vehicle")
T.check(not cb.frame:IsShown(), "done")
T.world.inVehicle = false
T.world.units.vehicle = nil
T.fire("UNIT_EXITED_VEHICLE", "player")
T.world.units.player.cast = { name = "Smite", startMs = 900000, endMs = 901500 }
T.fire("UNIT_SPELLCAST_START", "player")
T.eq(cb.name.text, "Smite", "the player's casts again after the vehicle")
T.world.units.player.cast = nil
T.fire("UNIT_SPELLCAST_STOP", "player")

T.done("castbar")
