-- Player and target frames (roadmap 2.1).
local T = dofile("tests/lib/wow.lua")
_G.GameTooltip = T.newObject("GameTooltip", "GameTooltip")
_G.PlayerFrame = T.newObject("Frame", "PlayerFrame", UIParent)
_G.TargetFrame = T.newObject("Frame", "TargetFrame", UIParent)
_G.TargetFrameToT = T.newObject("Frame", "TargetFrameToT", UIParent)
T.world.units.player = { name = "Tester", class = "PRIEST", isPlayer = true, health = 800, maxHealth = 1000,
    power = 500, maxPower = 1000, powerType = 0, level = 60 }
T.addon("Fettle_Units")
local F = T.loadAddon("Fettle")
T.login()
T.eq(F.Modules.state.Units.status, "loaded", "Units module loads")
local ns = T.world.addons.Fettle_Units.ns
local player, target = ns.frames.player, ns.frames.target

-- Secure frames, set up for clicks and click-casting.
local pf = _G.FettleUnits_player
T.check(pf ~= nil, "player frame named")
T.eq(pf.attributes.unit, "player", "unit attribute")
T.eq(pf.attributes["*type1"], "target", "left click targets")
T.eq(pf.attributes["*type2"], "togglemenu", "right click opens the menu")
T.check(ClickCastFrames[pf], "registered for click-casting")
T.check(_G.FettleUnits_target.unitWatch, "target shown by unit watch")
T.eq(pf.width, 220, "width from settings")

-- Values go straight to the bars, secret or not.
T.check(player.health.secretAspects.BarValue, "health bar fed the secret value")
T.eq(player.health.value, 800, "health value")
T.eq(player.healthText.text, "80%", "percent text from UnitHealthPercent")
T.eq(player.name.text, "Tester", "name")
T.eq(player.level.text, 60, "level")

-- Health text modes.
ns.host:GetDB().player.healthText = "both"
player:UpdateHealth()
T.eq(player.healthText.text, "800  80%", "current and percent")
ns.host:GetDB().player.healthText = "none"
player:UpdateHealth()
T.eq(player.healthText.text, "", "no health text")
-- Formatting that fails leaves the text empty instead of erroring.
local saved = _G.AbbreviateNumbers
_G.AbbreviateNumbers = function() error("restricted") end
ns.host:GetDB().player.healthText = "current"
player:UpdateHealth()
T.eq(player.healthText.text, "", "failed formatting clears the text")
_G.AbbreviateNumbers = saved
ns.host:GetDB().player.healthText = "percent"
-- Power bar never squeezes the health bar away.
ns.host:GetDB().player.height, ns.host:GetDB().player.powerHeight = 20, 30
player:Layout()
T.check(player.health.height >= 4, "health bar keeps at least 4 px")
ns.host:GetDB().player.height, ns.host:GetDB().player.powerHeight = 40, 8
player:Layout()

-- Target: class colour when identity is readable, neutral when secret.
T.world.units.target = { name = "Friend", class = "MAGE", isPlayer = true, health = 50, maxHealth = 100, level = 60 }
local seenColour
_G.RAID_CLASS_COLORS = setmetatable({}, { __index = function(_, k) seenColour = k return { r = 0.2, g = 0.4, b = 0.8 } end })
T.fire("PLAYER_TARGET_CHANGED")
T.eq(seenColour, "MAGE", "class colour looked up")
T.eq(target.health.barColor[3], 0.8, "class colour used")
T.world.identitySecret = true
T.world.combat = true
T.fire("PLAYER_TARGET_CHANGED")
local hr, hg, hb = ns.host:Color("health")
T.check(target.health.barColor[1] == hr and target.health.barColor[3] == hb, "secret identity falls back to the theme colour")
T.eq(target.name.secretAspects.Text, true, "secret name still shown")
T.world.identitySecret = false
T.world.combat = false

-- NPC reaction colours.
T.world.units.target = { name = "Boar", isPlayer = false, reaction = 2, health = 10, maxHealth = 10, level = 10 }
T.fire("PLAYER_TARGET_CHANGED")
local br = ns.host:Color("bad")
T.eq(target.health.barColor[1], br, "hostile NPC in the bad colour")

-- Dead and offline.
T.world.units.target.dead = true
T.fire("PLAYER_TARGET_CHANGED")
T.eq(target.status.text, "Dead", "dead")
T.eq(target.healthText.text, "", "no health text when dead")

-- Events for the frame's unit only.
T.check(type(player.events.events.UNIT_HEALTH) == "table" and player.events.events.UNIT_HEALTH[1] == "player",
    "unit events registered per unit")
T.world.units.player.health = 300
T.fire("UNIT_HEALTH", "player")
T.eq(player.health.value, 300, "health event updates the bar")

-- The game's player and target frames stay by default (they carry class
-- resources and target auras Fettle doesn't have yet); hiding them is a
-- per-frame choice, carried out after combat when asked in combat.
T.check(_G.PlayerFrame.parent == UIParent, "game player frame kept by default")
T.check(_G.TargetFrame.parent == UIParent, "game target frame kept by default")
_G.PlayerFrame.healthbar = T.newObject("StatusBar", nil, _G.PlayerFrame)
_G.PlayerFrame.healthbar:RegisterEvent("UNIT_HEALTH")
T.enterCombat()
ns.host:GetDB().player.hideGame = true
ns.Apply()
T.check(_G.PlayerFrame.parent == UIParent, "not hidden in combat")
T.leaveCombat()
T.check(_G.PlayerFrame.parent ~= UIParent and not _G.PlayerFrame:IsShown(), "hidden after combat")
T.check(not _G.PlayerFrame.healthbar:IsEventRegistered("UNIT_HEALTH"), "its bars stop listening too")

-- Settings changes in combat wait for combat to end.
T.enterCombat()
ns.host:GetDB().player.width = 300
ns.Apply()
T.eq(pf.width, 220, "no resize in combat")
T.leaveCombat()
T.eq(pf.width, 300, "resized after combat")

-- Switching a frame off.
ns.host:GetDB().target.enabled = false
ns.Apply()
T.check(not _G.FettleUnits_target.unitWatch, "target unit watch removed")

-- Movable in Edit Mode.
T.check(F.EditMode.Position("Units.player") ~= nil, "player frame registered with Edit Mode")

-- A profile change re-applies.
F.DB.CreateProfile("Healer")
F.DB.char.override = "Healer"
F.SetProfileChanged()
T.eq(pf.width, 220, "new profile's defaults applied")

-- Settings page registered.
T.check(F.settingsPages.Units ~= nil, "settings page")
T.done("units")
