-- Range to the target as text on the target frame (roadmap 5.7,
-- Fathom_Units/Range.lua).
local T = dofile("tests/lib/wow.lua")
local Secret = T.Secret
local W = T.world

_G.GameTooltip = T.newObject("GameTooltip", "GameTooltip")
W.units.player = { name = "Tester", class = "PRIEST", isPlayer = true, health = 800, maxHealth = 1000,
    power = 500, maxPower = 1000, powerType = 0, level = 60 }

-- The checks, from a distance in yards (W.dist) and whether the target is
-- hostile. Smite (585, 30 yd) only on enemies, Lesser Heal (2050, 40 yd)
-- only on friends: nil otherwise, as the client's "invalid check".
local known = { [585] = true, [2050] = true }
local SPELL = { [585] = { range = 30, hostile = true }, [2050] = { range = 40, friendly = true },
    [133] = { range = 35, hostile = true }, [2136] = { range = 20, hostile = true } }
local calls = { interact = 0, interactInCombat = 0, spell = 0 }
local spellSecret, spellError, interactSecret, hostile = false, false, false, true
W.dist = 15
local function install()
    _G.C_SpellBook = { IsSpellKnown = function(id) return known[id] == true end }
    _G.CheckInteractDistance = function(unit, index)
        calls.interact = calls.interact + 1
        if W.combat then calls.interactInCombat = calls.interactInCombat + 1 end
        if not W.units[unit] then return false end
        local r = W.dist <= (index == 3 and 8 or index == 4 and 28 or 0)
        if interactSecret then return Secret.new(r) end
        return r
    end
    _G.C_Spell.IsSpellInRange = function(id, unit)
        calls.spell = calls.spell + 1
        if spellError then error("range check failed") end
        local s = SPELL[id]
        if not s or not W.units[unit] then return nil end
        if (s.hostile and not hostile) or (s.friendly and hostile) then return nil end
        local r = W.dist <= s.range
        if spellSecret then return Secret.new(r) end
        return r
    end
    _G.C_Spell.GetSpellInfo = function(id)
        local s = SPELL[id]
        if not s then return nil end
        return { spellID = id, minRange = s.min or 0, maxRange = s.info or s.range }
    end
end
install()

T.addon("Fathom_Units")
local F = T.loadAddon("Fathom", { modulesOn = true })
T.login()
local ns = T.world.addons.Fathom_Units.ns
local db = ns.host:GetDB()
local range = ns.range
local tf = _G.FathomUnits_target
local fs = range.text

-- Writes to the text, counted.
local writes = 0
local realSet, realFmt = fs.SetText, fs.SetFormattedText
fs.SetText = function(...) writes = writes + 1 return realSet(...) end
fs.SetFormattedText = function(...) writes = writes + 1 return realFmt(...) end

-- Off by default: no ticker, no events, nothing called.
T.eq(db.target.range, false, "off by default")
W.units.target = { name = "Boar", health = 50, maxHealth = 100, level = 5, reaction = 2 }
tf:Show()
T.fire("PLAYER_TARGET_CHANGED")
T.advance(1)
T.check(range.ticker == nil, "off: no ticker")
T.check(not (range.events.events and range.events.events.PLAYER_TARGET_CHANGED), "off: no events")
T.eq(calls.interact + calls.spell, 0, "off: no range checks")
T.check(fs.text == nil or fs.text == "", "off: no text")

-- The toggle on the Target tab, greyed while the target frame isn't Fathom's.
local entry
for _, e in ipairs(F.settingsPages.Units.options) do
    if e.key == "target.range" then entry = e end
end
T.check(entry ~= nil and entry.type == "toggle", "a toggle on the Units page")
T.check(entry.label == "Distance to your target" and entry.tip:find("8-20 yd", 1, true), "plain label and tip")

-- On: the band from the ladder (interact 8 and 28, Smite 30, Lesser Heal 40).
db.target.range = true
ns.Apply()
T.check(range.ticker ~= nil, "on with a target: ticker running")
T.check(fs.font ~= nil, "font set before the text")
T.eq(fs.text, "8-28 yd", "15 yards out of combat: between the interact distances")
local ladder = ns.RangeLadder()
T.eq(#ladder, 4, "two interact steps and two known spells")
T.eq(ladder[1].range .. "," .. ladder[2].range .. "," .. ladder[3].range .. "," .. ladder[4].range, "8,28,30,40", "nearest first")

local n = writes
T.advance(1)
T.eq(writes, n, "same band: the text is not set again")
W.dist = 29
T.advance(0.25)
T.eq(fs.text, "28-30 yd", "29 yards")
W.dist = 50
T.advance(0.25)
T.eq(fs.text, "30+ yd", "past the farthest check that answers (the heal says nothing on an enemy)")
W.dist = 5
T.advance(0.25)
T.eq(fs.text, "0-8 yd", "5 yards")
-- A friend: the heal answers, Smite doesn't.
hostile = false
W.dist = 35
T.advance(0.25)
T.eq(fs.text, "28-40 yd", "a friend at 35 yards")
hostile = true

-- Ticker rate: four checks a second at most.
local before = calls.spell
T.advance(1)
T.check(calls.spell - before <= 2 * 4, "four ticks a second, two spells each at most")

-- Combat: no interact calls at all; the spells alone.
W.dist = 15
T.enterCombat()
calls.interactInCombat = 0
T.advance(1)
T.eq(calls.interactInCombat, 0, "never CheckInteractDistance in combat")
T.eq(fs.text, "0-30 yd", "in combat: coarser, from Smite alone")
W.dist = 32
T.advance(0.25)
T.eq(fs.text, "30+ yd", "in combat out of Smite's range")
-- Secret answers in combat: nothing.
spellSecret = true
T.advance(0.25)
T.eq(fs.text, "", "secret answers: no text")
T.check(not fs.secretAspects.Text, "no secret reaches the text")
T.leaveCombat()
-- Out of combat, the spells secret: the interact steps alone.
W.dist = 15
T.advance(0.25)
T.eq(fs.text, "8-28 yd", "secret spells skipped, interact still answers")
interactSecret = true
T.advance(0.25)
T.eq(fs.text, "", "every answer secret: no text")
spellSecret, interactSecret = false, false
-- A check that errors: no error, no text.
spellError = true
W.dist = 29 -- past the interact steps, so the spell is asked
T.advance(0.25)
T.eq(fs.text, "", "an erroring check shows nothing")
W.dist = 15
spellError = false
T.advance(0.25)
T.eq(fs.text, "8-28 yd", "and comes back")

-- No target: the ticker stops and the text clears.
W.units.target = nil
T.fire("PLAYER_TARGET_CHANGED")
T.check(range.ticker == nil, "target lost: ticker stopped")
T.eq(fs.text, "", "target lost: no text")
local quiet = calls.spell + calls.interact
T.advance(2)
T.eq(calls.spell + calls.interact, quiet, "nothing runs without a target")
W.units.target = { name = "Wolf", health = 50, maxHealth = 100, level = 5, reaction = 2 }
T.fire("PLAYER_TARGET_CHANGED")
T.check(range.ticker ~= nil, "a new target: running again")
T.eq(fs.text, "8-28 yd", "drawn at once on a new target")

-- The frame hidden: stopped; shown: running.
tf:Hide()
T.check(range.ticker == nil, "frame hidden: ticker stopped")
quiet = calls.spell + calls.interact
T.advance(2)
T.eq(calls.spell + calls.interact, quiet, "nothing runs while hidden")
tf:Show()
T.check(range.ticker ~= nil, "frame shown: running")

-- Off again: stopped, events gone, text cleared.
db.target.range = false
ns.Apply()
T.check(range.ticker == nil, "off: ticker stopped")
T.check(not (range.events.events and range.events.events.PLAYER_TARGET_CHANGED), "off: events unregistered")
T.eq(fs.text, "", "off: text cleared")
-- Fathom's target frame off: no range either.
db.target.range = true
db.target.enabled = false
ns.Apply()
T.check(range.ticker == nil, "the game's target frame: no ticker")
db.target.enabled = true
ns.Apply()
tf:Show() -- the unit watch shows it in game
T.check(range.ticker ~= nil, "Fathom's again: running")

-- Learning spells rebuilds the ladder; the game's range (talents) is used;
-- a spell with a minimum range is left out.
W.units.player.class = "MAGE"
known = { [133] = true, [2136] = true }
SPELL[133].info = 41 -- a talent
SPELL[2136].min = 5
T.fire("SPELLS_CHANGED")
ladder = ns.RangeLadder()
T.eq(#ladder, 3, "interact steps and Fireball (Fire Blast has a minimum range)")
T.eq(ladder[3].range, 41, "the game's own range for Fireball")
W.dist = 15
T.advance(0.25)
T.eq(fs.text, "8-28 yd", "a mage at 15 yards")
-- Nothing known: interact alone; in combat nothing.
known = {}
T.fire("SPELLS_CHANGED")
T.eq(#ns.RangeLadder(), 2, "interact alone")
T.enterCombat()
T.advance(0.25)
T.eq(fs.text, "", "in combat with no spell: nothing")
T.leaveCombat()
T.advance(0.25)
T.eq(fs.text, "8-28 yd", "out of combat again")

T.done("units_range")
