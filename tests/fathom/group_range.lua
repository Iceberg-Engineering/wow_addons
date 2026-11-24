-- Range fading and status icons on the party and raid frames (roadmap 3.5).
local T = dofile("tests/lib/wow.lua")
local Secret = dofile("tests/lib/secret.lua")
_G.Settings = {
    RegisterCanvasLayoutCategory = function(frame, name) return { frame = frame, name = name } end,
    RegisterAddOnCategory = function() end,
}
_G.GameTooltip = T.newObject("GameTooltip", "GameTooltip")
_G.PartyFrame = T.newObject("Frame", "PartyFrame", UIParent)
_G.CompactRaidFrameManager = T.newObject("Frame", "CompactRaidFrameManager", UIParent)
_G.CompactRaidFrameContainer = T.newObject("Frame", "CompactRaidFrameContainer", UIParent)

T.world.units.player = { name = "Tester", class = "PRIEST", isPlayer = true, health = 800, maxHealth = 1000,
    power = 500, maxPower = 1000, powerType = 0, level = 60, role = "HEALER" }
T.world.player.role = "HEALER"
T.addon("Fathom_Options")
T.addon("Fathom_Group")
local F = T.loadAddon("Fathom", { modulesOn = true })
T.login()
local ns = T.world.addons.Fathom_Group.ns
local host = ns.host
local db = host:GetDB()

T.eq(db.rangeFade, true, "range fading on by default")
T.eq(db.rangeAlpha, 40, "out of range at 40% by default")
T.eq(db.readyCheck, true, "ready check answers on by default")
T.eq(db.statusIcons, true, "status icons on by default")
T.eq(db.party.showLeader, true, "the party leader's crown on by default")

-- A party of three: a tank, you and a rogue.
T.world.units.party1 = { name = "Tankard", class = "WARRIOR", isPlayer = true, health = 900, maxHealth = 1000,
    power = 20, maxPower = 100, powerType = 1, level = 60, role = "TANK", leader = true }
T.world.units.party2 = { name = "Stabby", class = "ROGUE", isPlayer = true, health = 400, maxHealth = 800,
    power = 50, maxPower = 100, powerType = 3, level = 60, role = "DAMAGER" }
T.world.groupSize = 3
T.fire("GROUP_ROSTER_UPDATE")
T.runStateDrivers()
T.nextFrame()
local function buttonFor(unit, kind)
    for _, b in ipairs(ns.kindButtons[kind or "party"]) do if b.unit == unit then return b end end
end
local tank, rogue, me = buttonFor("party1"), buttonFor("party2"), buttonFor("player")
T.check(tank and rogue and me, "three party buttons")

-- What fades: Fathom's own plain pieces, never the secure button.
local function alphas(b)
    local out = {}
    for i, r in ipairs(b.fades) do out[i] = Secret.reveal(r.alpha == nil and 1 or r.alpha) end
    return out
end
local function allAt(b, a, msg)
    for i, v in ipairs(alphas(b)) do T.eq(v, a, msg .. " (piece " .. i .. ")") end
end
T.eq(#tank.fades, 4, "four faded pieces: background, health, power, texts and icons")
for _, r in ipairs(tank.fades) do T.check(r ~= tank.frame, "the secure button itself is never faded") end

---------------------------------------------------------------------------
-- Range fading
---------------------------------------------------------------------------

allAt(tank, 1, "in range: whole")
-- The range event only for its own unit, only while shown.
local ev = tank.events.events.UNIT_IN_RANGE_UPDATE
T.check(type(ev) == "table" and ev[1] == "party1", "UNIT_IN_RANGE_UPDATE registered for the button's unit")
T.world.units.party1.inRange = false
T.fire("UNIT_IN_RANGE_UPDATE", "party1", Secret.new(false))
T.nextFrame()
allAt(tank, 0.4, "out of range: faded to the setting")
allAt(rogue, 1, "others unchanged")
T.check(tank.health.secretAspects.Alpha, "the secret went straight to SetAlphaFromBoolean")
T.check(not tank.frame.secretAspects.Alpha and (tank.frame.alpha == nil or tank.frame.alpha == 1),
    "the secure button's own alpha untouched")
-- Back in range.
T.world.units.party1.inRange = nil
T.fire("UNIT_IN_RANGE_UPDATE", "party1", Secret.new(true))
T.nextFrame()
allAt(tank, 1, "back in range: whole")
-- Ten range events in a frame: drawn once.
local draws = 0
local real = tank.UpdateRange
tank.UpdateRange = function(self) draws = draws + 1 return real(self) end
for _ = 1, 10 do T.fire("UNIT_IN_RANGE_UPDATE", "party1", Secret.new(true)) end
T.nextFrame()
T.eq(draws, 1, "ten range events in one frame: one draw")
tank.UpdateRange = nil

-- You never fade: the game answers "not checked" for you, secretly.
allAt(me, 1, "your own frame whole")
T.check(me.events.events.UNIT_IN_RANGE_UPDATE ~= nil, "your button listens too (it may be someone else later)")
T.fire("UNIT_IN_RANGE_UPDATE", "player", Secret.new(false))
T.nextFrame()
allAt(me, 1, "your own frame still whole after a range event")

-- Not checked (readable false): whole, as the game's frames.
local realRange = _G.UnitInRange
_G.UnitInRange = function(u) if u == "party2" then return false, false end return realRange(u) end
T.fire("UNIT_IN_RANGE_UPDATE", "party2")
T.nextFrame()
allAt(rogue, 1, "not checked: not faded")
-- Readable answers are used as they are.
_G.UnitInRange = function(u) if u == "party2" then return false, true end return realRange(u) end
T.fire("UNIT_IN_RANGE_UPDATE", "party2")
T.nextFrame()
allAt(rogue, 0.4, "readable out of range: faded")
-- nil (no answer): whole.
_G.UnitInRange = function(u) if u == "party2" then return nil end return realRange(u) end
T.fire("UNIT_IN_RANGE_UPDATE", "party2")
T.nextFrame()
allAt(rogue, 1, "no answer: whole")
_G.UnitInRange = realRange

-- Light refreshes: your target changing, and a roster change.
T.world.units.party2.inRange = false
T.fire("PLAYER_TARGET_CHANGED")
T.nextFrame()
allAt(rogue, 0.4, "a target change refreshes range")
T.world.units.party2.inRange = nil
T.fire("GROUP_ROSTER_UPDATE")
T.nextFrame()
allAt(rogue, 1, "a roster change refreshes range")

-- The setting: how visible, and off.
T.world.units.party2.inRange = false
db.rangeAlpha = 60
ns.ApplyKey("rangeAlpha")
allAt(rogue, 0.6, "the out-of-range alpha follows the setting")
db.rangeFade = false
ns.ApplyKey("rangeFade")
allAt(rogue, 1, "fading off: whole")
T.eq(rogue.events.events.UNIT_IN_RANGE_UPDATE, nil, "fading off: the range event is not listened to")
db.rangeFade = true
ns.ApplyKey("rangeFade")
allAt(rogue, 0.6, "fading on again")
T.check(rogue.events.events.UNIT_IN_RANGE_UPDATE ~= nil, "and the event back")
T.world.units.party2.inRange = nil
db.rangeAlpha = 40
ns.ApplyKey("rangeAlpha")
-- The limits keep it readable.
T.eq(ns.RangeAlpha({ rangeAlpha = 0 }), 0.05, "never fully invisible")
T.eq(ns.RangeAlpha({ rangeAlpha = 500 }), 1, "never over whole")
T.eq(ns.RangeAlpha({}), 0.4, "40% without a value")

-- Hidden buttons don't listen for range (the game's frames don't either).
T.world.groupSize = 0
T.world.units.party1, T.world.units.party2 = nil, nil
T.fire("GROUP_ROSTER_UPDATE")
T.runStateDrivers()
T.check(not tank.frame:IsVisible(), "party hidden alone")
T.eq(tank.events.events.UNIT_IN_RANGE_UPDATE, nil, "a hidden button drops the range event")
T.world.units.party1 = { name = "Tankard", class = "WARRIOR", isPlayer = true, health = 900, maxHealth = 1000,
    power = 20, maxPower = 100, powerType = 1, level = 60, role = "TANK", leader = true, inRange = false }
T.world.units.party2 = { name = "Stabby", class = "ROGUE", isPlayer = true, health = 400, maxHealth = 800,
    power = 50, maxPower = 100, powerType = 3, level = 60, role = "DAMAGER" }
T.world.groupSize = 3
T.fire("GROUP_ROSTER_UPDATE")
T.runStateDrivers()
T.nextFrame()
tank = buttonFor("party1")
rogue = buttonFor("party2")
T.check(tank.events.events.UNIT_IN_RANGE_UPDATE ~= nil, "shown again: the range event back")
allAt(tank, 0.4, "shown again out of range: faded at once")
T.world.units.party1.inRange = nil
T.fire("UNIT_IN_RANGE_UPDATE", "party1")
T.nextFrame()

-- In combat everything is secret; range still fades, nothing errors.
T.enterCombat()
T.world.identitySecret = true
T.world.units.party2.inRange = false
T.fire("UNIT_IN_RANGE_UPDATE", "party2", Secret.new(false))
T.nextFrame()
allAt(rogue, 0.4, "in combat: faded")
T.world.units.party2.inRange = nil
T.fire("UNIT_IN_RANGE_UPDATE", "party2", Secret.new(true))
T.nextFrame()
allAt(rogue, 1, "in combat: back")
T.world.identitySecret = false
T.leaveCombat()

---------------------------------------------------------------------------
-- Leader's crown in the party
---------------------------------------------------------------------------

T.fire("PARTY_LEADER_CHANGED")
T.check(tank.leader:IsShown(), "the party leader's crown")
T.check(not rogue.leader:IsShown(), "no crown for the others")
db.party.showLeader = false
ns.ApplyKey("party.showLeader")
T.check(not tank.leader:IsShown(), "crown off with the setting")
db.party.showLeader = true
ns.ApplyKey("party.showLeader")

---------------------------------------------------------------------------
-- Ready check
---------------------------------------------------------------------------

T.check(not tank.readyIcon:IsShown(), "no ready check: no icon")
T.world.units.party1.ready = "waiting"
T.world.units.party2.ready = "waiting"
T.world.units.player.ready = "ready"
T.fire("READY_CHECK", "Tankard", 30)
T.check(tank.readyIcon:IsShown(), "a ready check: the icon shows")
T.eq(tank.readyIcon.texture, "Interface\\RaidFrame\\ReadyCheck-Waiting", "waiting")
T.eq(me.readyIcon.texture, "Interface\\RaidFrame\\ReadyCheck-Ready", "you are ready")
T.world.units.party1.ready = "ready"
T.fire("READY_CHECK_CONFIRM", "party1", true)
T.eq(tank.readyIcon.texture, "Interface\\RaidFrame\\ReadyCheck-Ready", "an answer: ready")
T.eq(rogue.readyIcon.texture, "Interface\\RaidFrame\\ReadyCheck-Waiting", "the others unchanged")
-- The check ends: no answer is not ready; the icons stay a few seconds.
T.world.units.party1.ready, T.world.units.party2.ready, T.world.units.player.ready = nil, nil, nil
T.fire("READY_CHECK_FINISHED")
T.eq(rogue.readyIcon.texture, "Interface\\RaidFrame\\ReadyCheck-NotReady", "no answer: not ready")
T.eq(tank.readyIcon.texture, "Interface\\RaidFrame\\ReadyCheck-Ready", "ready stays ready")
T.check(tank.readyIcon:IsShown(), "still shown just after the check")
-- A full redraw meanwhile keeps the answers.
tank:Update()
T.check(tank.readyIcon:IsShown(), "a redraw keeps the answer after the check")
T.advance(5)
T.check(rogue.readyIcon:IsShown(), "still shown after 5 seconds")
T.advance(7)
T.check(not rogue.readyIcon:IsShown() and not tank.readyIcon:IsShown(), "gone after 11 seconds")
-- A new check during the linger: the old timer doesn't clear it.
T.world.units.party1.ready = "waiting"
T.fire("READY_CHECK", "Tankard", 30)
T.fire("READY_CHECK_FINISHED")
T.advance(6)
T.fire("READY_CHECK", "Tankard", 30)
T.advance(6)
T.check(tank.readyIcon:IsShown(), "a new check isn't cleared by the last one's timer")
T.world.units.party1.ready = nil
T.fire("READY_CHECK_FINISHED")
T.advance(12)
T.check(not tank.readyIcon:IsShown(), "and goes after its own")
-- A secret answer shows nothing.
local realReady = _G.GetReadyCheckStatus
_G.GetReadyCheckStatus = function() return Secret.new("ready") end
T.fire("READY_CHECK", "Tankard", 30)
T.check(not tank.readyIcon:IsShown(), "a secret answer: no icon")
_G.GetReadyCheckStatus = realReady
T.fire("READY_CHECK_FINISHED")
T.advance(12)
-- Off.
db.readyCheck = false
ns.ApplyKey("readyCheck")
T.world.units.party1.ready = "ready"
T.fire("READY_CHECK", "Tankard", 30)
T.check(not tank.readyIcon:IsShown(), "setting off: no icon")
db.readyCheck = true
ns.ApplyKey("readyCheck")
T.check(tank.readyIcon:IsShown(), "setting on mid-check: the icon")
T.world.units.party1.ready = nil
T.fire("READY_CHECK_FINISHED")
T.advance(12)

---------------------------------------------------------------------------
-- Status icons: summon, resurrect, phase
---------------------------------------------------------------------------

T.check(not tank.statusIcon:IsShown(), "nothing pending: no status icon")
T.world.units.party1.resurrect = true
T.fire("INCOMING_RESURRECT_CHANGED", "party1")
T.nextFrame()
T.check(tank.statusIcon:IsShown(), "a resurrection on its way")
T.eq(tank.statusIcon.atlas, "RaidFrame-Icon-Rez", "the game's resurrect icon")
T.check(not rogue.statusIcon:IsShown(), "only on that member")
-- A summon goes before a resurrection, as in the game's frames.
T.world.units.party1.summon = 1
T.fire("INCOMING_SUMMON_CHANGED", "party1")
T.nextFrame()
T.eq(tank.statusIcon.atlas, "RaidFrame-Icon-SummonPending", "summon pending")
T.world.units.party1.summon = 2
T.fire("INCOMING_SUMMON_CHANGED", "party1")
T.nextFrame()
T.eq(tank.statusIcon.atlas, "RaidFrame-Icon-SummonAccepted", "summon accepted")
T.world.units.party1.summon = 3
T.fire("INCOMING_SUMMON_CHANGED", "party1")
T.nextFrame()
T.eq(tank.statusIcon.atlas, "RaidFrame-Icon-SummonDeclined", "summon declined")
T.world.units.party1.summon, T.world.units.party1.resurrect = nil, nil
T.fire("INCOMING_SUMMON_CHANGED", "party1")
T.nextFrame()
T.check(not tank.statusIcon:IsShown(), "nothing pending: gone")
-- Phase: only within 250 yards, as the game's frames.
T.check(rogue.events.events.UNIT_PHASE ~= nil, "UNIT_PHASE listened to for the button's unit")
T.world.units.party2.phase = 2
T.fire("UNIT_PHASE", "party2")
T.nextFrame()
T.eq(rogue.statusIcon.atlas, "RaidFrame-Icon-Phasing", "nearby in another phase")
T.world.units.party2.distance = 300 * 300
T.fire("UNIT_PHASE", "party2")
T.nextFrame()
T.check(not rogue.statusIcon:IsShown(), "far away: no phasing icon")
T.world.units.party2.distance = nil
-- Secret phase (identity restricted): no icon, no error.
T.world.identitySecret = true
T.fire("UNIT_PHASE", "party2")
T.nextFrame()
T.check(not rogue.statusIcon:IsShown(), "a secret phase: no icon")
T.world.identitySecret = false
T.fire("UNIT_PHASE", "party2")
T.nextFrame()
T.check(rogue.statusIcon:IsShown(), "readable again: the icon")
-- Off.
db.statusIcons = false
ns.ApplyKey("statusIcons")
T.check(not rogue.statusIcon:IsShown(), "setting off: no icon")
T.eq(rogue.events.events.UNIT_PHASE, nil, "and UNIT_PHASE not listened to")
db.statusIcons = true
ns.ApplyKey("statusIcons")
T.check(rogue.statusIcon:IsShown(), "setting on: the icon back")
T.world.units.party2.phase = nil
T.fire("UNIT_PHASE", "party2")
T.nextFrame()
-- Secret summon answers: skipped.
T.world.units.party1.resurrect = true
local realSummon = _G.C_IncomingSummon
_G.C_IncomingSummon = {
    HasIncomingSummon = function() return Secret.new(true) end,
    IncomingSummonStatus = function() return Secret.new(1) end,
}
T.fire("INCOMING_SUMMON_CHANGED", "party1")
T.nextFrame()
T.eq(tank.statusIcon.atlas, "RaidFrame-Icon-Rez", "a secret summon is skipped, the resurrection shows")
_G.C_IncomingSummon = realSummon
T.world.units.party1.resurrect = nil
T.fire("INCOMING_RESURRECT_CHANGED", "party1")
T.nextFrame()
-- Missing APIs (an older client): nothing shows, nothing errors.
local saved = {
    UnitHasIncomingResurrection = _G.UnitHasIncomingResurrection, C_IncomingSummon = _G.C_IncomingSummon,
    UnitPhaseReason = _G.UnitPhaseReason, GetReadyCheckStatus = _G.GetReadyCheckStatus, UnitInRange = _G.UnitInRange,
}
for k in pairs(saved) do _G[k] = nil end
tank:Update()
T.check(not tank.statusIcon:IsShown() and not tank.readyIcon:IsShown(), "missing APIs: no icons")
allAt(tank, 1, "missing range API: whole")
for k, v in pairs(saved) do _G[k] = v end

-- Distance (the phasing icon's 250 yards) is listened to while shown, as
-- the game's frames do, and walking into 250 yards shows the icon.
T.check(rogue.events.events.UNIT_DISTANCE_CHECK_UPDATE ~= nil
    and rogue.events.events.UNIT_DISTANCE_CHECK_UPDATE[1] == "party2", "UNIT_DISTANCE_CHECK_UPDATE for the button's unit")
T.world.units.party2.phase, T.world.units.party2.distance = 2, 300 * 300
T.fire("UNIT_PHASE", "party2")
T.nextFrame()
T.check(not rogue.statusIcon:IsShown(), "phased but far: no icon")
T.world.units.party2.distance = nil
T.fire("UNIT_DISTANCE_CHECK_UPDATE", "party2")
T.nextFrame()
T.check(rogue.statusIcon:IsShown(), "coming within 250 yards shows the phasing icon (distance event alone)")
db.statusIcons = false
ns.ApplyKey("statusIcons")
T.eq(rogue.events.events.UNIT_DISTANCE_CHECK_UPDATE, nil, "status icons off: no distance event")
db.statusIcons = true
ns.ApplyKey("statusIcons")
ns.anchor:Hide()
T.eq(rogue.events.events.UNIT_DISTANCE_CHECK_UPDATE, nil, "hidden: no distance event")
T.check(rogue.events.events.UNIT_PHASE ~= nil, "UNIT_PHASE kept while hidden")
ns.anchor:Show()
T.check(rogue.events.events.UNIT_DISTANCE_CHECK_UPDATE ~= nil, "shown again: the distance event back")
T.world.units.party2.phase = nil
T.fire("UNIT_PHASE", "party2")
T.nextFrame()

-- Ready check answers on hidden and reused buttons.
T.world.units.party1.ready, T.world.units.party2.ready = "ready", "waiting"
T.fire("READY_CHECK", "Tankard", 30)
T.eq(rogue.ready, "waiting", "rogue waiting")
ns.anchor:Hide() -- the whole party hidden (the UI hidden, say)
T.world.units.party1.ready, T.world.units.party2.ready = nil, nil
T.fire("READY_CHECK_FINISHED")
T.eq(rogue.ready, "notready", "a hidden button's waiting turns into not ready too")
ns.anchor:Show()
T.eq(rogue.readyIcon.texture, "Interface\\RaidFrame\\ReadyCheck-NotReady", "and shows not ready when it appears")
-- Someone else moves onto the tank's button during the linger.
T.eq(tank.ready, "ready", "the tank answered ready")
T.world.units.party1 = { name = "Newcomer", class = "MAGE", isPlayer = true, health = 900, maxHealth = 1000,
    level = 60, role = "TANK" }
T.fire("GROUP_ROSTER_UPDATE")
T.nextFrame()
T.eq(tank.name.text, "Newcomer", "the button now shows someone else")
T.eq(tank.ready, nil, "the last person's answer is dropped")
T.check(not tank.readyIcon:IsShown(), "and not shown on the newcomer")
T.check(rogue.readyIcon:IsShown(), "the same person keeps theirs")
T.advance(12)
T.check(not rogue.readyIcon:IsShown(), "gone after the linger")

---------------------------------------------------------------------------
-- Raid: you as a raid member, assistants
---------------------------------------------------------------------------

for i = 1, 40 do T.world.units["raid" .. i] = nil end
T.world.units.party1, T.world.units.party2 = nil, nil
for i = 1, 6 do
    T.world.units["raid" .. i] = { name = i == 1 and "Tester" or ("Member" .. i), class = "MAGE", isPlayer = true,
        health = 500, maxHealth = 1000, level = 60, role = "DAMAGER" }
end
T.world.units.raid1.is = "player" -- you
T.world.units.raid2.leader = true
T.world.units.raid3.assist = true
T.world.raid, T.world.groupSize = true, 6
T.fire("GROUP_ROSTER_UPDATE")
T.runStateDrivers()
T.nextFrame()
local r1, r2, r3, r4 = buttonFor("raid1", "raid"), buttonFor("raid2", "raid"), buttonFor("raid3", "raid"),
    buttonFor("raid4", "raid")
T.check(r1 and r2 and r3 and r4, "raid buttons")
T.check(r2.leader:IsShown() and r2.leader.texture == "Interface\\GroupFrame\\UI-Group-LeaderIcon", "raid leader's crown")
T.check(r3.leader:IsShown() and r3.leader.texture == "Interface\\GroupFrame\\UI-Group-AssistantIcon",
    "an assistant's flag")
T.check(not r4.leader:IsShown(), "nobody else")
-- A promotion comes as a roster change.
T.world.units.raid4.assist = true
T.fire("GROUP_ROSTER_UPDATE")
T.nextFrame()
T.check(r4.leader:IsShown(), "a new assistant shows after the roster change")
-- You as raid1: the game says "not checked" for you; you never fade.
T.world.units.raid1.inRange = false
T.fire("UNIT_IN_RANGE_UPDATE", "raid1", Secret.new(false))
T.nextFrame()
allAt(r1, 1, "you in the raid: never faded")
T.world.units.raid4.inRange = false
T.fire("UNIT_IN_RANGE_UPDATE", "raid4", Secret.new(false))
T.nextFrame()
allAt(r4, 0.4, "a raid member out of range: faded")
-- In combat with identity secret, you're known by the GUID drawn.
T.enterCombat()
T.world.identitySecret = true
T.fire("UNIT_IN_RANGE_UPDATE", "raid1", Secret.new(false))
T.nextFrame()
allAt(r1, 1, "you in the raid, identity secret: still whole")
r3:UpdateLeader()
T.check(not r3.leader:IsShown(), "a secret assistant answer: no flag")
T.world.identitySecret = false
T.leaveCombat()
T.world.raid, T.world.groupSize = nil, 0
for i = 1, 6 do T.world.units["raid" .. i] = nil end
T.fire("GROUP_ROSTER_UPDATE")
T.runStateDrivers()

---------------------------------------------------------------------------
-- Settings page
---------------------------------------------------------------------------

local page = F.settingsPages.Group
local section, byKey = nil, {}
for _, e in ipairs(page.options) do
    if e.type == "tab" then section = e.text end
    if e.key then byKey[e.key] = { e = e, section = section } end
end
for _, k in ipairs({ "rangeFade", "rangeAlpha", "readyCheck", "statusIcons" }) do
    T.check(byKey[k] ~= nil, k .. " has a setting")
    T.eq(byKey[k] and byKey[k].section, "Range and status", k .. " in the Range and status section")
    T.check(byKey[k] and byKey[k].e.tip and byKey[k].e.tip:match("%.$"), k .. " explained in a sentence")
end
T.eq(byKey.rangeAlpha.e.format, "%d%%", "shown as a percent")
T.eq(byKey["party.showLeader"].section, "Party size", "the party crown with the party's look")
T.eq(F.DB.limits.Group.rangeAlpha[1], 10, "at least 10%")
T.eq(F.DB.limits.Group.rangeAlpha[2], 90, "at most 90%")
-- Greyed out while neither party nor raid frames are Fathom's.
T.check(byKey.rangeFade.e.enabledWhen ~= nil, "greys out with the game's frames")

T.done("group_range")
