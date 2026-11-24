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
T.done("castbar")
