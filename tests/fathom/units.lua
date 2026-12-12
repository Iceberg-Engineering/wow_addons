-- Player and target frames (roadmap 2.1).
local T = dofile("tests/lib/wow.lua")
-- Every game frame this suite hides is checked against what its code calls
-- on its parent (tests/lib/parents.lua), before each reset and at the end.
T.auditHeld = true
_G.GameTooltip = T.newObject("GameTooltip", "GameTooltip")
_G.PlayerFrame = T.newObject("Frame", "PlayerFrame", UIParent)
_G.TargetFrame = T.newObject("Frame", "TargetFrame", UIParent)
_G.TargetFrameToT = T.newObject("Frame", "TargetFrameToT", UIParent)
_G.FocusFrame = T.newObject("Frame", "FocusFrame", UIParent)
_G.PetFrame = T.newObject("Frame", "PetFrame", UIParent)
T.world.units.player = { name = "Tester", class = "PRIEST", isPlayer = true, health = 800, maxHealth = 1000,
    power = 500, maxPower = 1000, powerType = 0, level = 60 }
T.addon("Fathom_Units")
local F = T.loadAddon("Fathom", { modulesOn = true })
T.login()
T.eq(F.Modules.state.Units.status, "loaded", "Units module loads")
local ns = T.world.addons.Fathom_Units.ns
local player, target = ns.frames.player, ns.frames.target

-- Secure frames, set up for clicks and click-casting.
local pf = _G.FathomUnits_player
T.check(pf ~= nil, "player frame named")
T.eq(pf.attributes.unit, "player", "unit attribute")
T.eq(pf.attributes["*type1"], "target", "left click targets")
T.eq(pf.attributes["*type2"], "togglemenu", "right click opens the menu")
T.check(ClickCastFrames[pf], "registered for click-casting")
T.check(_G.FathomUnits_target.unitWatch, "target shown by unit watch")
T.eq(pf.width, 220, "width from settings")

-- Values go straight to the bars, secret or not.
T.check(player.health.secretAspects.BarValue, "health bar fed the secret value")
T.eq(player.health.value, 800, "health value")
T.eq(player.healthText.text, "80%", "percent text from UnitHealthPercent")
T.eq(player.name.text, "Tester", "name")
T.eq(player.level.text, 60, "level")
-- The level sits inside the health bar, the name after it.
local function point(fs, which)
    for _, p in ipairs(fs.points) do if p[1] == which then return p end end
end
T.eq(#player.level.points, 1, "level has one anchor (not also the old one above the frame)")
T.eq(table.concat({ player.level.points[1][1], tostring(player.level.points[1][2] == player.health), player.level.points[1][3], player.level.points[1][4], player.level.points[1][5] }, ","),
    "LEFT,true,LEFT,6,0", "level inside the health bar, at its left")
T.eq(#player.name.points, 2, "name: a left and a right anchor")
local nl = point(player.name, "LEFT")
T.check(nl[2] == player.level and nl[3] == "RIGHT" and nl[4] == 4, "name follows the level")
local nr = point(player.name, "RIGHT")
T.check(nr[2] == player.status and nr[3] == "LEFT" and nr[4] == -4, "name ends before the status word")
local sr = point(player.status, "RIGHT")
T.check(sr[2] == player.healthText and sr[3] == "LEFT" and sr[4] == 0, "status word ends where the health text starts")
T.eq(player.level.textColor[1], F.Themes.builtin.raidsage.text[1], "level in the text colour, readable on the bar")
ns.host:GetDB().player.showLevel = false
ns.host:GetDB().player.healthText = "none"
ns.Apply()
nl, nr = point(player.name, "LEFT"), point(player.name, "RIGHT")
T.check(nl[2] == player.health and nl[3] == "LEFT" and nl[4] == 6, "no level: the name starts the bar")
T.check(nr[2] == player.status and nr[3] == "LEFT", "no health text: the name still stops before the status word")
T.check(point(player.healthText, "RIGHT")[2] == player.health, "the empty health text holds the chain at the bar's end")
ns.host:GetDB().player.healthText = "percent"
ns.host:GetDB().player.showLevel = true
ns.Apply()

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
do
    local function rightOf(fs)
        for _, p in ipairs(fs.points or {}) do
            if p[1] == "RIGHT" then return p end
        end
    end
    local sp = rightOf(target.status)
    T.eq(sp and sp[2], target.healthText, "the word sits at the health text's place, at the bar's end")
    T.eq(sp and sp[3], "LEFT", "right up against the (empty) health text")
    local np = rightOf(target.name)
    T.eq(np and np[2], target.status, "the name stops before the word, so a long name never runs under it")
    local function sameColour(what)
        local want = { ns.host:Color("text") }
        local got = target.status.textColor or {}
        T.check(got[1] == want[1] and got[2] == want[2] and got[3] == want[3], what)
    end
    sameColour("the word in the text colour, not the faint muted one")
    target:Style()
    sameColour("still the text colour after a restyle")
end
-- With no health text at all (the pet frame's default) the chain still
-- keeps the name off the word.
do
    local pet = ns.frames and ns.frames.pet
    if pet then
        local np
        for _, p in ipairs(pet.name.points or {}) do if p[1] == "RIGHT" then np = p end end
        T.eq(np and np[2], pet.status, "pet frame: the name stops before the word too")
    end
end

-- Events for the frame's unit only.
T.check(type(player.events.events.UNIT_HEALTH) == "table" and player.events.events.UNIT_HEALTH[1] == "player",
    "unit events registered per unit")
T.world.units.player.health = 300
T.fire("UNIT_HEALTH", "player")
T.nextFrame()
T.eq(player.health.value, 300, "health event updates the bar")
-- Once per frame (R3.3): health, power and prediction events only mark
-- the frame; the shared flush draws each part once at the next frame.
do
    local UnitBars = F.UnitBars
    local health, power = 0, 0
    local realHealth, realPower = ns.UnitFrame.UpdateHealth, ns.UnitFrame.UpdatePower
    player.UpdateHealth = function(self, ...) health = health + 1 return realHealth(self, ...) end
    player.UpdatePower = function(self, ...) power = power + 1 return realPower(self, ...) end
    for i = 1, 10 do
        T.world.units.player.health = 300 + i
        T.fire("UNIT_HEALTH", "player")
        T.fire("UNIT_POWER_FREQUENT", "player")
    end
    T.eq(health, 0, "player frame: nothing drawn while the events come in")
    T.check(UnitBars.flusher.scripts.OnUpdate ~= nil, "the flush frame waits for the next frame")
    T.nextFrame()
    T.eq(health, 1, "ten health events in a frame: one draw")
    T.eq(power, 1, "ten power events: one draw")
    T.eq(player.health.value, 310, "with the last value")
    T.eq(UnitBars.flusher.scripts.OnUpdate, nil, "and the OnUpdate gone once idle")
    T.nextFrame()
    T.eq(health, 1, "an idle frame draws nothing")
    -- A frame switched off with marks waiting: the marks go, nothing drawn.
    health = 0
    T.fire("UNIT_HEALTH", "player")
    player:Enable(false)
    T.check(not player.dHealth, "switched off: its marks cleared")
    T.nextFrame()
    T.eq(health, 0, "and nothing drawn at the flush")
    player:Enable(true)
    -- Hidden by its unit watch (or the whole UI) before the flush: nothing
    -- drawn; shown again, a full redraw with what it missed.
    local full = 0
    target.Update = function(self) full = full + 1 return ns.UnitFrame.Update(self) end
    T.world.units.target.dead = nil
    T.world.units.target.health = 4
    T.fire("UNIT_HEALTH", "target")
    T.secure(function() target.frame:Hide() end)
    local drawnBefore = target.health.value
    T.nextFrame()
    T.eq(target.health.value, drawnBefore, "hidden before the flush: not drawn")
    T.secure(function() target.frame:Show() end)
    T.eq(full, 1, "shown again: one full redraw")
    T.eq(target.health.value, 4, "with the health it missed")
    -- A new target (or focus) comes before its unit watch shows the frame
    -- (R3.3 review): drawn once, when it shows, not also at the event.
    T.secure(function() target.frame:Hide() end)
    full = 0
    T.world.units.target.health = 5
    T.fire("PLAYER_TARGET_CHANGED")
    T.eq(full, 0, "a new target for a hidden frame: nothing drawn at the event")
    T.secure(function() target.frame:Show() end)
    T.eq(full, 1, "drawn once, when its unit watch shows it")
    T.eq(target.health.value, 5, "with the new target's health")
    T.fire("PLAYER_TARGET_CHANGED")
    T.eq(full, 2, "a new target for a frame already shown: drawn at once")
    target.Update = nil
    player.UpdateHealth, player.UpdatePower = nil, nil
    T.world.units.player.health = 300
    T.fire("UNIT_HEALTH", "player")
    T.nextFrame()
end

-- The game's player and target frames stay by default (they carry class
-- resources and target auras Fathom doesn't have yet); hiding them is a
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

-- Target of target, focus and pet (roadmap 2.2).
local tot, focus, pet = ns.frames.targettarget, ns.frames.focus, ns.frames.pet
T.check(_G.FathomUnits_targettarget.unitWatch and _G.FathomUnits_focus.unitWatch and _G.FathomUnits_pet.unitWatch,
    "shown by unit watch")
T.check(tot.events.scripts.OnUpdate ~= nil, "target of target polled (no unit events exist for it)")
T.check(tot.events.events.UNIT_HEALTH == nil, "and registers no unit events")
T.check(focus.events.scripts.OnUpdate == nil, "focus not polled")
T.world.units.targettarget = { name = "Tank", health = 90, maxHealth = 100, level = 60 }
tot.events.scripts.OnUpdate(tot.events, 0.1)
T.eq(tot.health.value, 90, "first poll updates the bars")
T.eq(tot.healthText.text, "90%", "target of target shows its health, not only a name")
T.world.units.targettarget.health = 40
tot.events.scripts.OnUpdate(tot.events, 0.1)
T.eq(tot.health.value, 90, "throttled between polls")
tot.events.scripts.OnUpdate(tot.events, 0.2)
T.eq(tot.health.value, 40, "polled again after a quarter second")
T.world.units.focus = { name = "Boss", health = 5, maxHealth = 10, level = -1 }
T.fire("PLAYER_FOCUS_CHANGED")
T.eq(focus.name.text, "Boss", "focus updated on change")
T.eq(focus.level.text, "??", "boss level")
T.world.units.pet = { name = "Shadowfiend", health = 10, maxHealth = 10, level = 60 }
T.fire("UNIT_PET", "player")
T.nextFrame()
T.eq(pet.name.text, "Shadowfiend", "pet updated on UNIT_PET")
T.check(_G.FocusFrame.parent ~= UIParent and _G.PetFrame.parent ~= UIParent, "game focus and pet frames hidden")
-- Edit Mode puts the game's pet frame back in its container when it
-- applies a layout: the core's SetParent guard hides it again, after combat.
local petHidden = _G.PetFrame.parent
T.enterCombat()
T.secure(function() _G.PetFrame:SetParent(UIParent) end)
T.check(_G.PetFrame.parent == UIParent, "the game's move stands in combat")
T.leaveCombat()
T.check(_G.PetFrame.parent == petHidden, "the game's pet frame hidden again after combat")
T.check(_G.TargetFrameToT.parent == UIParent, "game target of target stays with the game's target frame")
T.check(ns.Hide.CanHide("target") and not ns.Hide.CanHide("targettarget"), "no separate hide switch for target of target")
T.world.units.targettarget = { name = "Rogue", health = 1, maxHealth = 1, level = 60 }
T.fire("UNIT_TARGET", "target")
T.nextFrame()
T.eq(tot.name.text, "Rogue", "UNIT_TARGET on the target updates target of target")
T.world.units.pet.name = "Mechano-Hog"
T.fire("UNIT_EXITED_VEHICLE", "player")
T.nextFrame()
T.eq(pet.name.text, "Mechano-Hog", "pet frame follows vehicle changes")
ns.host:GetDB().targettarget.enabled = false
ns.Apply()
T.check(tot.events.scripts.OnUpdate == nil, "switching target of target off stops the poll")
ns.host:GetDB().targettarget.enabled = true
ns.Apply()
T.eq(_G.FathomUnits_targettarget.width, 120, "small frame defaults")

-- Vehicles (roadmap 2.15): the player frame shows the vehicle, the pet
-- frame the player; clicks follow (toggleForVehicle).
local pl = ns.frames.player
T.check(pl.frame.attributes.toggleForVehicle and pet.frame.attributes.toggleForVehicle, "player and pet frames swap clicks in a vehicle")
T.check(not focus.frame.attributes.toggleForVehicle, "other frames don't")
T.eq(pl.events.events.UNIT_HEALTH[2], "vehicle", "player frame listens for the vehicle too")
T.eq(pet.events.events.UNIT_HEALTH[2], "player", "pet frame listens for the player too")
T.world.units.vehicle = { name = "Siege Engine", health = 300, maxHealth = 500, level = 60 }
T.world.inVehicle = true
T.fire("UNIT_ENTERED_VEHICLE", "player")
T.nextFrame()
T.eq(pl.name.text, "Siege Engine", "player frame shows the vehicle")
T.eq(pl.health.value, 300, "and its health")
T.eq(pet.name.text, T.world.units.player.name, "pet frame shows the player")
T.world.units.player.health = 7
local updates = 0
local realUpdate = pl.UpdateHealth
pl.UpdateHealth = function(...) updates = updates + 1 return realUpdate(...) end
T.fire("UNIT_HEALTH", "player")
T.nextFrame()
T.eq(updates, 0, "player health events don't update the vehicle frame")
T.eq(pl.health.value, 300, "player health doesn't reach the vehicle frame")
T.eq(pet.health.value, 7, "it reaches the pet frame showing the player")
T.world.units.vehicle.health = 250
T.fire("UNIT_HEALTH", "vehicle")
T.nextFrame()
T.eq(pl.health.value, 250, "vehicle health updates the player frame")
T.world.inVehicle = false
T.world.units.vehicle = nil
T.fire("UNIT_EXITED_VEHICLE", "player")
T.nextFrame()
T.eq(pl.name.text, T.world.units.player.name, "back to the player after the vehicle")
T.eq(pet.name.text, "Mechano-Hog", "and the pet")
updates = 0
T.fire("UNIT_HEALTH", "vehicle")
T.nextFrame()
T.eq(updates, 0, "a stray vehicle event is ignored")
T.eq(pl.health.value, 7, "player health shown again")
pl.UpdateHealth = nil
-- Level hidden on the vehicle; a reload in a vehicle shows it at once.
T.world.units.vehicle = { name = "Catapult", health = 50, maxHealth = 50, level = -1 }
T.world.inVehicle = true
T.fire("PLAYER_ENTERING_WORLD")
T.eq(pl.name.text, "Catapult", "a reload in a vehicle shows the vehicle")
T.eq(pl.level.text, "", "no level on the vehicle")
-- A seat with a vehicle UI but no player frame for it: the frames stay.
T.world.inVehicle = false
T.world.vehicleUI = true
T.fire("VEHICLE_UPDATE")
T.eq(pl.name.text, T.world.units.player.name, "a seat change back to no vehicle frame shows the player")
T.world.vehicleUI = nil
T.world.units.vehicle = nil
T.fire("UNIT_EXITED_VEHICLE", "player")
T.nextFrame()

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
T.check(not _G.FathomUnits_target.unitWatch, "target unit watch removed")

-- Movable in Edit Mode.
T.check(F.EditMode.Position("Units.player") ~= nil, "player frame registered with Edit Mode")

-- A profile change re-applies.
F.DB.CreateProfile("Healer")
F.DB.char.override = "Healer"
F.SetProfileChanged()
T.eq(pf.width, 220, "new profile's defaults applied")

-- Settings page registered.
T.check(F.settingsPages.Units ~= nil, "settings page")

-- Each frame: Fathom's, the game's, both, or hidden (2026-11-24).
local db = ns.host:GetDB()
db.focus.enabled, db.focus.hideGame = true, false
T.eq(ns.Which("focus"), "both", "both shown")
ns.SetWhich("focus", "game")
T.check(not db.focus.enabled and not db.focus.hideGame, "the game's: Fathom's off, the game's kept")
ns.SetWhich("focus", "none")
T.check(not db.focus.enabled and db.focus.hideGame, "hidden: both off")
T.check(_G.FocusFrame.parent ~= UIParent and not _G.FocusFrame:IsShown(), "the game's focus frame hidden without Fathom's")
T.eq(ns.Which("focus"), "none", "and reads back as hidden")
ns.SetWhich("focus", "fathom")
T.check(db.focus.enabled and db.focus.hideGame, "Fathom's: on, the game's hidden")
T.eq(ns.Which("focus"), "fathom", "reads back")
-- Cast bars and class power the same way.
ns.SetWhich("cast.focus", "none")
T.check(not db.cast.focus.enabled and db.cast.focus.hideGame, "a cast bar can be just hidden")
ns.SetWhich("classPower", "game")
T.check(not db.classPower.enabled and not db.classPower.hideGame, "class power: the game's")
-- The settings page offers the four, and two for target of target.
local which, tot
for _, e in ipairs(F.settingsPages.Units.options) do
    if e.label == "Frame shown" and not which then which = e end
end
T.eq(#which.choices, 4, "four choices")
for _, e in ipairs(F.settingsPages.Units.options) do
    if e.label == "Frame shown" and #e.choices == 2 then tot = e end
end
T.check(tot ~= nil, "target of target: Fathom's or hidden (the game's goes with its target frame)")
T.check(tot.tip and tot.tip:find("target frame", 1, true), "target of target says why there are two choices")
-- Its choice round-trips and switches Fathom's frame.
tot.set("none")
T.eq(tot.get(), "none", "target of target reads back as not shown")
T.check(not db.targettarget.enabled and not _G.FathomUnits_targettarget:IsShown(), "target of target off")
tot.set("fathom")
T.eq(tot.get(), "fathom", "and back to Fathom's")
T.check(db.targettarget.enabled, "target of target on again")
-- Cast bars and class power offer all four, with the reload note.
local seen = {}
for _, e in ipairs(F.settingsPages.Units.options) do
    -- (The shot timer's "Bar shown" is a plain toggle, not a frame choice.)
    if (e.label == "Cast bar shown" or e.label == "Bar shown") and e.key ~= "shot.enabled" then
        seen[#seen + 1] = e
        T.eq(#e.choices, 4, e.label .. ": four choices")
        T.check(e.tip and e.tip:find("reload", 1, true), e.label .. ": reload note")
    end
end
T.eq(#seen, 4, "three cast bars and class power")

-- The game's frame hides whether or not Fathom's shows: what Units asks
-- Hide to hide, per choice.
local asked
local realApply = ns.Hide.Apply
ns.Hide.Apply = function(units) asked = units end
ns.SetWhich("player", "none")
T.check(asked.player and not db.player.enabled, "neither: the game's player frame is asked hidden with Fathom's off")
ns.SetWhich("player", "game")
T.check(not asked.player, "the game's: not hidden")
T.eq(ns.Which("player"), "game", "the game's reads back")
ns.SetWhich("player", "both")
T.check(db.player.enabled and not asked.player, "both: Fathom's on, the game's kept")
T.eq(ns.Which("player"), "both", "both reads back")
ns.SetWhich("cast.target", "none")
T.check(asked["cast.target"] and not db.cast.target.enabled, "a cast bar: neither")
ns.SetWhich("classPower", "none")
T.check(asked.classPower and not db.classPower.enabled, "class power: neither")
ns.SetWhich("classPower", "game")
T.check(not asked.classPower, "class power: the game's")
ns.Hide.Apply = realApply
-- For real: the game's target frame, still shown, goes with "neither".
T.check(_G.TargetFrame.parent == UIParent, "the game's target frame shown before")
-- Asking for nothing hidden back says nothing; asking for a hidden one
-- back says a reload is needed.
local printed
local realPrint = ns.host.Print
ns.host.Print = function(_, msg) printed = msg end
ns.SetWhich("target", "game")
T.eq(printed, nil, "no reload note when nothing hidden comes back")
ns.SetWhich("target", "none")
T.check(_G.TargetFrame.parent ~= UIParent and not _G.TargetFrame:IsShown(), "and hidden by neither, without Fathom's")
ns.SetWhich("target", "both")
T.eq(printed, "The game's target frame comes back after a /reload.", "back to the game's frame: told to reload")
ns.host.Print = realPrint
T.done("units")
