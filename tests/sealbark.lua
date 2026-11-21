-- SealBark tests with a mocked WoW API. Run from the repo root:
--   lua5.1 tests/sealbark.lua

local failures, passes = 0, 0

local function check(cond, msg)
    if cond then
        passes = passes + 1
    else
        failures = failures + 1
        io.write("FAIL: " .. msg .. "\n" .. debug.traceback("", 2) .. "\n")
    end
end

local function eq(a, b, msg)
    check(a == b, ("%s (expected %s, got %s)"):format(msg, tostring(b), tostring(a)))
end

---------------------------------------------------------------------------
-- Mock world
---------------------------------------------------------------------------

local W

local function mockObject()
    local o = { shown = false, text = "", scale = 1, scripts = {}, events = {} }
    local methods = {
        Show = function(self) self.shown = true; if self.scripts.OnShow then self.scripts.OnShow(self) end end,
        Hide = function(self) self.shown = false end,
        IsShown = function(self) return self.shown end,
        SetText = function(self, t) self.text = t end,
        GetText = function(self) return self.text end,
        GetStringWidth = function() return 50 end,
        GetWidth = function() return 80 end,
        GetCenter = function() return 500, 600 end,
        GetScale = function(self) return self.scale end,
        SetScale = function(self, s) self.scale = s end,
        GetFont = function() return "font" end,
        HasFocus = function() return false end,
        SetScript = function(self, name, fn) self.scripts[name] = fn end,
        GetScript = function(self, name) return self.scripts[name] end,
        RegisterEvent = function(self, e) self.events[e] = true end,
        UnregisterEvent = function(self, e) self.events[e] = nil end,
        RegisterUnitEvent = function(self, e) self.events[e] = true end,
        EnableMouse = function(self, on) self.mouse = on end,
        Play = function(self) self.playing = true end,
        Stop = function(self) self.playing = false end,
    }
    return setmetatable(o, {
        __index = function(_, k)
            if methods[k] then return methods[k] end
            -- Anything else: a no-op that returns a new mock (CreateTexture etc.).
            return function() return mockObject() end
        end,
    })
end

local frames = {}

local function resetWorld()
    -- Time keeps moving between tests, like the real clock, so the
    -- addon's "last bark" times from one test never block the next.
    local now = (W and W.now or 1000) + 100
    W = {
        class = "PALADIN",
        combat = false,
        now = now,
        dead = false,
        taxi = false,
        mounted = false,
        target = nil,       -- { enemy = true, dead = false }
        buffs = {},         -- list of aura tables
        secretAuras = false,
        auraReadsInCombat = 0,
        sounds = {},
        timers = {},
        spellNames = { [20271] = "Judgement", [21084] = "Seal of Righteousness", [20154] = "Seal of Righteousness", [99002] = "Seal of Vengeance",
            [999] = "Blessing of Might", [20166] = "Seal of Wisdom",
            [465] = "Devotion Aura", [7294] = "Retribution Aura", [99003] = "Crusader Aura",
            [19506] = "Trueshot Aura", [24907] = "Moonkin Aura" },
        secretIds = {},
        knows = { [21084] = true }, -- IsPlayerSpell
        creature = "Beast",
    }
end
resetWorld()

CreateFrame = function()
    local f = mockObject()
    frames[#frames + 1] = f
    return f
end
UIParent = mockObject()
UISpecialFrames = {}
GameTooltip = mockObject()
STANDARD_TEXT_FONT = "font"
SOUNDKIT = { RAID_WARNING = 8959, ALARM_CLOCK_WARNING_3 = 12889 }

function GetTime() return W.now end
function InCombatLockdown() return W.combat end
function UnitAffectingCombat() return W.combat end
function UnitClass() return W.class:lower(), W.class end
function UnitIsDeadOrGhost(unit)
    if unit == "player" then return W.dead end
    return W.target and W.target.dead or false
end
function UnitOnTaxi() return W.taxi end
function IsMounted() return W.mounted end
function IsPlayerSpell(id) return W.knows[id] == true end
function UnitCreatureType() return W.creature end
function UnitClassification() return W.classification or "normal" end
function UnitExists(unit) return unit == "target" and W.target ~= nil end
function UnitCanAttack() return W.target and W.target.enemy or false end
function PlaySoundFile(file, channel) W.sounds[#W.sounds + 1] = { file = file, channel = channel } end
function PlaySound(id, channel) W.sounds[#W.sounds + 1] = { id = id, channel = channel } end
function issecretvalue(v) return type(v) == "table" and v.secret == true end

local SECRET = { secret = true }

C_Timer = {
    After = function(_, fn) W.timers[#W.timers + 1] = fn end,
    NewTimer = function(_, fn)
        local t = { fn = fn, cancelled = false }
        t.Cancel = function(self) self.cancelled = true end
        W.timers[#W.timers + 1] = function() if not t.cancelled then fn() end end
        return t
    end,
}
local function runTimers()
    local list = W.timers
    W.timers = {}
    for _, fn in ipairs(list) do fn() end
end

C_Spell = {
    GetSpellName = function(id)
        if W.secretIds[id] then return SECRET end
        return W.spellNames[id]
    end,
}
C_Secrets = { ShouldAurasBeSecret = function() return W.secretAuras end }
C_UnitAuras = {
    GetAuraDataByIndex = function(_, i)
        if W.combat then
            W.auraReadsInCombat = W.auraReadsInCombat + 1
            error("attempt to read a secret aura (tainted by SealBark)")
        end
        return W.buffs[i]
    end,
}
C_AddOns = { GetAddOnMetadata = function() return "0.1.0" end }
SlashCmdList = {}
local printed = {}
print = function(msg) printed[#printed + 1] = msg end -- luacheck: ignore

---------------------------------------------------------------------------
-- Load the addon
---------------------------------------------------------------------------

local ns = {}
for _, file in ipairs({ "UI.lua", "Core.lua", "SealBark.lua", "Alert.lua", "Config.lua" }) do
    local chunk = assert(loadfile("SealBark/" .. file))
    chunk("SealBark", ns)
end

local eventFrame -- the frame that listens for ADDON_LOADED
for _, f in ipairs(frames) do
    if f.events.ADDON_LOADED then eventFrame = f end
end
assert(eventFrame, "SealBark registers ADDON_LOADED")

local function fire(event, ...)
    eventFrame.scripts.OnEvent(eventFrame, event, ...)
end

local function load()
    SealBarkDB = nil
    ns.Core.seal = nil
    ns.Core.seenSeal = nil
    ns.Core.seenAura = nil
    ns.Core.aura = nil
    fire("ADDON_LOADED", "SealBark")
    fire("SPELLS_CHANGED")
    runTimers()
    -- Settle the alert from the previous test (nothing to warn about yet).
    local combat, target = W.combat, W.target
    W.combat, W.target = false, nil
    ns.Tick(W.now)
    W.combat, W.target = combat, target
end

local function cast(id)
    fire("UNIT_SPELLCAST_SUCCEEDED", "player", "cast-guid", id)
end

local function tick(dt)
    W.now = W.now + (dt or 0)
    ns.Tick(W.now)
end

local function sealAura(id, remaining)
    return { name = W.spellNames[id], spellId = id, expirationTime = W.now + (remaining or 30), duration = 30 }
end

---------------------------------------------------------------------------
-- Tests
---------------------------------------------------------------------------

-- Core: names and IDs
do
    eq(ns.Core.IsSeal(21084), true, "rank 1 Seal of Righteousness is a seal")
    eq(ns.Core.IsSeal(99002), true, "unknown ID named Seal of ... is a seal")
    eq(ns.Core.IsSeal(999), false, "Blessing of Might is not a seal")
    eq(ns.Core.IsJudgement(20271), true, "Judgement by ID")
    eq(ns.Core.IsSeal(SECRET), false, "secret spell ID is not treated as a seal")
end

-- Login out of combat with no seal, then fighting: alert and bark.
do
    resetWorld(); load()
    eq(ns.Core.seal, false, "scan at login finds no seal")
    tick()
    eq(ns.IsAlerting(), false, "no alert while idle")
    W.combat = true
    tick(0.2)
    eq(ns.IsAlerting(), true, "alert in combat without a seal")
    eq(#W.sounds, 1, "barks once when the alert starts")
    eq(W.sounds[1].file, "Interface\\AddOns\\SealBark\\media\\bark.ogg", "default sound is the seal bark")
    eq(W.sounds[1].channel, "Master", "plays on the Master channel")
    eq(ns.GetAlertFrame():IsShown(), true, "alert box shown")
    tick(2)
    eq(#W.sounds, 1, "no repeat before repeatSeconds")
    tick(7)
    eq(#W.sounds, 2, "barks again after repeatSeconds in combat")
    cast(21084)
    tick(0.2)
    eq(ns.IsAlerting(), false, "casting a seal in combat clears the alert")
    eq(ns.GetAlertFrame():IsShown(), false, "alert box hidden")
    eq(W.auraReadsInCombat, 0, "never reads auras in combat")
end

-- Judgement uses the seal up; seals run out after their duration.
do
    resetWorld(); load()
    W.combat = true
    cast(21084)
    tick(0.2)
    eq(ns.IsAlerting(), false, "sealed")
    cast(20271)
    tick(0.2)
    eq(ns.IsAlerting(), true, "Judgement used the seal: alert")
    cast(21084)
    tick(0.2)
    eq(ns.IsAlerting(), false, "resealed")
    tick(29)
    eq(ns.IsAlerting(), false, "still sealed at 29 s")
    tick(1.5)
    eq(ns.IsAlerting(), true, "seal ran out after 30 s")

    ns.GetDB().judgementUsesSeal = false
    cast(21084); tick(0.2)
    cast(20271); tick(0.2)
    eq(ns.IsAlerting(), false, "with the option off, Judgement keeps the seal")
    eq(W.auraReadsInCombat, 0, "never reads auras in combat")
end

-- Out of combat the aura scan is the truth, and its duration is learned.
do
    resetWorld()
    W.buffs = { { name = "Blessing of Might", spellId = 999 }, sealAura(20166, 12) }
    load()
    eq(ns.Core.HasSeal(W.now), true, "scan found Seal of Wisdom")
    eq(ns.GetDB().learned.durations[20166], 30, "duration learned from the aura")
    W.combat = true
    tick(11)
    eq(ns.IsAlerting(), false, "sealed for the rest of its 12 s")
    tick(2)
    eq(ns.IsAlerting(), true, "scanned seal runs out on time")
    -- Leaving combat rescans.
    W.combat = false
    W.buffs = { sealAura(20166) }
    fire("PLAYER_REGEN_ENABLED")
    runTimers()
    eq(ns.Core.HasSeal(W.now), true, "rescan after combat")
    -- A seal the addon does not know by ID is learned by name.
    W.buffs = { { name = "Seal of Righteousness", spellId = 99001, expirationTime = W.now + 30, duration = 30 } }
    fire("UNIT_AURA", "player")
    runTimers()
    eq(ns.GetDB().learned.seals[99001], true, "new seal ID learned")
end

-- UNIT_AURA in combat must not read auras.
do
    resetWorld(); load()
    W.combat = true
    fire("UNIT_AURA", "player")
    runTimers()
    eq(W.auraReadsInCombat, 0, "UNIT_AURA in combat does not scan")
end

-- Secret auras out of combat: the scan gives up, the cast tracking stays.
do
    resetWorld()
    W.secretAuras = true
    load()
    eq(ns.Core.seal, nil, "unknown when auras are secret at login")
    W.combat = true
    tick(0.2)
    eq(ns.IsAlerting(), false, "no alert while the state is unknown")
    cast(21084)
    tick(0.2)
    eq(ns.IsAlerting(), false, "sealed after a cast")
    cast(20271)
    tick(0.2)
    eq(ns.IsAlerting(), true, "alert after Judgement even with secret auras")
end

-- A secret spell ID from the cast event is ignored.
do
    resetWorld(); load()
    W.combat = true
    cast(SECRET)
    tick(0.2)
    eq(ns.IsAlerting(), true, "secret cast changes nothing")
end

-- Before the pull: targeting an enemy out of combat.
do
    resetWorld(); load()
    W.target = { enemy = true }
    tick(0.2)
    eq(ns.IsAlerting(), true, "warns when targeting an enemy unsealed")
    eq(#W.sounds, 1, "barks for the pull")
    tick(20)
    eq(#W.sounds, 1, "does not repeat out of combat")
    W.target = nil
    tick(0.2)
    eq(ns.IsAlerting(), false, "untargeting clears it")
    W.target = { enemy = true }
    tick(1)
    eq(ns.IsAlerting(), true, "warns again")
    eq(#W.sounds, 2, "and barks again for the new pull")
    W.target = nil
    tick(0.2)
    W.target = { enemy = true }
    tick(0.5)
    eq(ns.IsAlerting(), true, "tab-targeting warns again")
    eq(#W.sounds, 2, "but no bark within the minimum gap")
    W.target = { enemy = false }
    tick(0.2)
    eq(ns.IsAlerting(), false, "friendly target: no warning")
    W.target = { enemy = true, dead = true }
    tick(0.2)
    eq(ns.IsAlerting(), false, "dead enemy: no warning")
    W.target = { enemy = true }
    W.mounted = true
    tick(0.2)
    eq(ns.IsAlerting(), false, "mounted out of combat: no warning")
    W.mounted = false
    ns.GetDB().beforePull = false
    tick(0.2)
    eq(ns.IsAlerting(), false, "option off: no warning before the pull")
end

-- Death clears the seal; dead players get no alert.
do
    resetWorld(); load()
    W.combat = true
    cast(21084)
    W.dead = true
    fire("PLAYER_DEAD")
    tick(0.2)
    eq(ns.IsAlerting(), false, "no alert while dead")
    eq(ns.Core.seal, false, "seal gone on death")
end

-- Not a paladin: idle.
do
    resetWorld()
    W.class = "PRIEST"
    load()
    W.combat = true
    tick(0.2)
    eq(ns.IsAlerting(), false, "no alert for other classes")
    eq(#W.sounds, 0, "silent for other classes")
end

-- Sound choices and slash commands.
do
    resetWorld(); load()
    local slash = SlashCmdList.SEALBARK
    slash("sound raid")
    eq(ns.GetDB().sound, "raid", "sound raid")
    eq(W.sounds[#W.sounds].id, 8959, "raid warning plays its sound kit")
    slash("sound none")
    local n = #W.sounds
    ns.PlayBark()
    eq(#W.sounds, n, "none is silent")
    slash("sound file Interface\\AddOns\\MySounds\\Bark.ogg")
    eq(ns.GetDB().sound, "custom", "custom sound")
    eq(W.sounds[#W.sounds].file, "Interface\\AddOns\\MySounds\\Bark.ogg", "custom path keeps its case")
    slash("repeat 0")
    eq(ns.GetDB().repeatSeconds, 0, "repeat 0")
    slash("repeat 999")
    eq(ns.GetDB().repeatSeconds, 60, "repeat capped at 60")
    slash("off")
    eq(ns.GetDB().enabled, false, "off")
    W.combat = true
    tick(0.2)
    eq(ns.IsAlerting(), false, "off means no alert")
    slash("on")
    eq(ns.GetDB().locked, true, "locked (click-through) by default")
    slash("unlock")
    eq(ns.GetDB().locked, false, "unlock")
    slash("lock")
    eq(ns.GetDB().locked, true, "lock")
    slash("size 150")
    eq(ns.GetDB().scale, 1.5, "size 150")
    slash("size 1000")
    eq(ns.GetDB().scale, 3, "size capped at 300%")
    slash("status")
    check(printed[#printed]:find("seal:", 1, true) ~= nil, "status prints the seal state")
    slash("test")
    eq(ns.GetAlertFrame():IsShown(), true, "test shows the alert")
    slash("")
    check(_G.SealBarkOptions == nil, "options window is a local mock")
end

-- Retail-style paladin with no Seals: quiet.
do
    resetWorld()
    W.knows = {}
    load()
    W.combat = true
    tick(0.2)
    eq(ns.IsAlerting(), false, "no Seal spells known: no alert")
    eq(#W.sounds, 0, "no Seal spells known: no bark")
    W.knows = { [20154] = true } -- learns rank 1
    fire("SPELLS_CHANGED")
    tick(0.2)
    eq(ns.IsAlerting(), true, "alerts once a Seal is learned")
end

-- Critters don't count as a pull.
do
    resetWorld(); load()
    W.target = { enemy = true }
    W.creature = "Critter"
    tick(0.2)
    eq(ns.IsAlerting(), false, "critter target: no warning")
    W.creature = "Kleintier" -- a German client
    W.classification = "minus"
    tick(0.2)
    eq(ns.IsAlerting(), false, "minus mob on any language: no warning")
    W.creature, W.classification = "Humanoid", nil
    tick(0.2)
    eq(ns.IsAlerting(), true, "humanoid target: warning")
end

-- Reload in combat: unknown until the first Seal cast.
do
    resetWorld()
    W.combat = true
    load()
    eq(ns.Core.seal, nil, "unknown after a reload in combat")
    tick(0.2)
    eq(ns.IsAlerting(), false, "quiet while unknown")
    cast(21084); tick(0.2)
    cast(20271); tick(0.2)
    eq(ns.IsAlerting(), true, "works after the first seal and Judgement")
    eq(W.auraReadsInCombat, 0, "never reads auras in combat")
end

-- A learned duration is used for seals cast in combat.
do
    resetWorld()
    W.buffs = { { name = "Seal of Wisdom", spellId = 20166, expirationTime = W.now + 60, duration = 60 } }
    load()
    W.combat = true
    cast(20166)
    tick(45)
    eq(ns.IsAlerting(), false, "learned 60 s duration keeps the seal at 45 s")
    tick(16)
    eq(ns.IsAlerting(), true, "and ends it after 60 s")
end

-- UNIT_AURA queued out of combat but run after combat starts: no read.
do
    resetWorld(); load()
    fire("UNIT_AURA", "player")
    W.combat = true
    runTimers()
    eq(W.auraReadsInCombat, 0, "queued scan skipped once combat starts")
end

-- Aura reminder.
local function devotion(source)
    return { name = "Devotion Aura", spellId = 465, expirationTime = 0, duration = 0, sourceUnit = source or "player" }
end

do
    resetWorld()
    W.knows = { [21084] = true, [465] = true }
    load()
    eq(ns.Core.HasAura(), false, "scan at login: no Aura")
    W.combat = true
    cast(21084)
    tick(0.2)
    eq(ns.IsAlerting(), true, "sealed but no Aura: alert")
    eq(ns.GetAlertFrame().text:GetText(), "No Aura!", "alert says No Aura")
    eq(#W.sounds, 1, "barks for the missing Aura")
    cast(465)
    tick(0.2)
    eq(ns.IsAlerting(), false, "casting Devotion Aura in combat clears it")
    cast(20271)
    tick(0.2)
    eq(ns.GetAlertFrame().text:GetText(), "No Seal!", "Aura on, seal used: No Seal")
    W.dead = true
    fire("PLAYER_DEAD")
    W.dead, W.combat = false, false
    fire("PLAYER_ALIVE")
    runTimers()
    eq(ns.Core.HasAura(), false, "Aura gone after death")
    W.combat = true
    tick(0.2)
    eq(ns.GetAlertFrame().text:GetText(), "No Seal or Aura!", "both missing")
    check(ns.LastReason():find("a Seal or an Aura", 1, true) ~= nil, "reason names both")
    SlashCmdList.SEALBARK("status")
    check(printed[#printed]:find("Aura: none", 1, true) ~= nil, "status shows the Aura")
    SlashCmdList.SEALBARK("aura off")
    eq(ns.GetDB().auraReminder, false, "aura off")
    tick(0.2)
    eq(ns.GetAlertFrame().text:GetText(), "No Seal!", "Aura reminder off: only the seal")
    cast(21084)
    tick(0.2)
    eq(ns.IsAlerting(), false, "Aura reminder off: sealed is enough")
    eq(W.auraReadsInCombat, 0, "never reads auras in combat")
end

-- The scan: our own Aura counts, another paladin's doesn't; new ones are learned.
do
    resetWorld()
    W.knows = { [21084] = true, [465] = true }
    W.buffs = { sealAura(21084), devotion("party1") }
    load()
    eq(ns.Core.HasAura(), false, "another paladin's Devotion Aura doesn't count")
    W.buffs = { devotion("player"), sealAura(21084) }
    fire("UNIT_AURA", "player")
    runTimers()
    eq(ns.Core.HasAura(), true, "our own Devotion Aura counts")
    eq(ns.Core.HasSeal(W.now), true, "and the seal after it is still found")
    W.knows[99003] = true
    W.buffs = { { name = "Crusader Aura", spellId = 99003, sourceUnit = "player" } }
    fire("UNIT_AURA", "player")
    runTimers()
    eq(ns.GetDB().learned.auras[99003], true, "unknown Aura ID learned by name")
    W.target = { enemy = true }
    W.buffs = { sealAura(21084) }
    fire("UNIT_AURA", "player")
    runTimers()
    tick(0.2)
    eq(ns.GetAlertFrame().text:GetText(), "No Aura!", "before the pull: No Aura")
end

-- Other classes' "... Aura" buffs never count; a hidden same-kind Aura does.
do
    resetWorld()
    W.knows = { [21084] = true, [465] = true }
    W.buffs = { { name = "Trueshot Aura", spellId = 19506 }, { name = "Moonkin Aura", spellId = 24907, sourceUnit = "player" } }
    load()
    eq(ns.Core.HasAura(), false, "Trueshot and Moonkin Aura don't count")
    eq(ns.GetDB().learned.auras[19506], nil, "and are not learned")
    W.combat = true
    cast(19506) -- even if somehow reported as our cast
    eq(ns.Core.HasAura(), false, "a Trueshot Aura cast doesn't count either")
    cast(465)
    W.combat = false
    -- A stronger Devotion Aura from someone else hides ours.
    W.buffs = { devotion("party2") }
    fire("PLAYER_REGEN_ENABLED")
    runTimers()
    eq(ns.Core.HasAura(), true, "our Devotion hidden behind another paladin's still counts")
    W.buffs = { { name = "Retribution Aura", spellId = 7294, sourceUnit = "party2" } }
    fire("UNIT_AURA", "player")
    runTimers()
    eq(ns.Core.HasAura(), false, "but a different Aura from someone else doesn't")
    W.buffs = { { name = "Devotion Aura", spellId = 465 } } -- no source fields
    fire("UNIT_AURA", "player")
    runTimers()
    eq(ns.Core.HasAura(), true, "no source fields: counts as ours")
end

-- Getting worse while alerting barks again (respecting the minimum gap).
do
    resetWorld()
    W.knows = { [21084] = true, [465] = true }
    load()
    W.combat = true
    cast(21084)
    tick(0.2)
    eq(ns.GetAlertFrame().text:GetText(), "No Aura!", "alerting for the Aura")
    eq(#W.sounds, 1, "one bark")
    tick(4)
    cast(20271)
    tick(0.2)
    eq(ns.GetAlertFrame().text:GetText(), "No Seal or Aura!", "now both")
    eq(#W.sounds, 2, "barks again when the seal goes too")
    cast(21084)
    tick(0.2)
    eq(#W.sounds, 2, "getting better doesn't bark")
end

-- Retail-style: Auras known but no Seals: quiet.
do
    resetWorld()
    W.knows = { [465] = true }
    load()
    W.combat = true
    tick(0.2)
    eq(ns.IsAlerting(), false, "no Seals known: no Aura warning either")
end

-- No Aura spells known: only the seal is checked.
do
    resetWorld(); load()
    W.combat = true
    cast(21084)
    tick(0.2)
    eq(ns.IsAlerting(), false, "no Aura known: no Aura warning")
end

-- Repeat 0: a single bark per warning.
do
    resetWorld(); load()
    ns.GetDB().repeatSeconds = 0
    W.combat = true
    tick(0.2)
    tick(30)
    eq(#W.sounds, 1, "repeat 0 barks once")
end

io.write(("%d passed, %d failed\n"):format(passes, failures))
if failures > 0 then os.exit(1) end
