-- The game's compact unit frames go quiet once Group hides their parent
-- (roadmap R3.16, review P3-06): the raid-style party frame's member and
-- pet frames, and the raid frame container's groups and unit frames.
local T = dofile("tests/lib/wow.lua")
T.auditHeld = true
_G.Settings = {
    RegisterCanvasLayoutCategory = function(frame, name) return { frame = frame, name = name } end,
    RegisterAddOnCategory = function() end,
}
_G.GameTooltip = T.newObject("GameTooltip", "GameTooltip")
_G.PartyFrame = T.newObject("Frame", "PartyFrame", UIParent)
_G.PartyFrame:RegisterEvent("GROUP_ROSTER_UPDATE")
_G.CompactRaidFrameManager = T.newObject("Frame", "CompactRaidFrameManager", UIParent)
_G.CompactRaidFrameManager:RegisterEvent("GROUP_ROSTER_UPDATE")
_G.CompactRaidFrameContainer = T.newObject("Frame", "CompactRaidFrameContainer", UIParent)
_G.CompactRaidFrameContainer:RegisterEvent("GROUP_ROSTER_UPDATE")

-- The game's compact unit frame code, as far as events go
-- (CompactUnitFrame.lua): a frame registers its own events when made, its
-- unit's when it gets a unit, and an "update all" event.
_G.CompactUnitFrame_RegisterEvents = function(frame)
    frame:RegisterEvent("UNIT_HEALTH")
    frame:RegisterEvent("UNIT_AURA")
end
_G.CompactUnitFrame_SetUpdateAllEvent = function(frame, event)
    frame:RegisterEvent(event)
end
local GAME = { _G.PartyFrame, _G.CompactRaidFrameManager, _G.CompactRaidFrameContainer }
local function unitFrame(name, parent)
    local f = T.newObject("Button", name, parent)
    f:Show()
    f:RegisterEvent("PLAYER_TARGET_CHANGED")
    -- Some of the game's frames register again as they hide: the quiet has
    -- to come after its parent is hidden, not before.
    f:SetScript("OnHide", function(self) self:RegisterEvent("UNIT_AURA") end)
    _G.CompactUnitFrame_RegisterEvents(f)
    _G.CompactUnitFrame_SetUpdateAllEvent(f, "GROUP_ROSTER_UPDATE")
    GAME[#GAME + 1] = f
    return f
end
-- Group 1 and two loose raid frames, made before Fathom hides the
-- container (a /reload in a raid).
local group1 = T.newObject("Frame", "CompactRaidGroup1", _G.CompactRaidFrameContainer)
_G.CompactRaidGroup1 = group1
group1:RegisterEvent("GROUP_ROSTER_UPDATE")
group1.memberUnitFrames = {}
for i = 1, 5 do
    local m = unitFrame("CompactRaidGroup1Member" .. i, group1)
    _G["CompactRaidGroup1Member" .. i] = m
    group1.memberUnitFrames[i] = m
end
GAME[#GAME + 1] = group1
for i = 1, 2 do _G["CompactRaidFrame" .. i] = unitFrame("CompactRaidFrame" .. i, _G.CompactRaidFrameContainer) end
-- A nameplate: the same code, never Fathom's business.
local plate = unitFrame("NamePlate1UnitFrame", UIParent)
-- The raid-style party frames, made when the game wants them.
_G.CompactPartyFrame_Generate = function()
    local f = T.newObject("Frame", "CompactPartyFrame", _G.PartyFrame)
    _G.CompactPartyFrame = f
    f:RegisterEvent("GROUP_ROSTER_UPDATE")
    f.memberUnitFrames, f.petUnitFrames = {}, {}
    for i = 1, 5 do f.memberUnitFrames[i] = unitFrame("CompactPartyFrameMember" .. i, f) end
    for i = 1, 5 do f.petUnitFrames[i] = unitFrame("CompactPartyFramePet" .. i, f) end
    GAME[#GAME + 1] = f
    return f
end

T.world.units.player = { name = "Tester", class = "PRIEST", isPlayer = true, health = 800, maxHealth = 1000,
    power = 500, maxPower = 1000, powerType = 0, level = 60, role = "HEALER" }
T.addon("Fathom_Options")
T.addon("Fathom_Group")
local before = T.rememberFields(GAME)
local hooked = T.trackHooks()
local F = T.loadAddon("Fathom", { modulesOn = true })
T.login()
T.eq(F.Modules.state.Group.status, "loaded", "Group module loads")

local function quiet(f)
    for _, e in ipairs({ "PLAYER_TARGET_CHANGED", "UNIT_HEALTH", "UNIT_AURA", "GROUP_ROSTER_UPDATE" }) do
        if f:IsEventRegistered(e) then return false end
    end
    return true
end

-- The raid frames made before the hide.
T.check(quiet(_G.CompactRaidFrameContainer), "the game's raid frame container is quiet")
T.check(quiet(group1), "its group 1 too")
for i = 1, 5 do T.check(quiet(group1.memberUnitFrames[i]), "group 1 member " .. i .. " too") end
T.check(quiet(_G.CompactRaidFrame1) and quiet(_G.CompactRaidFrame2), "and the loose raid frames")
T.check(not quiet(plate), "a nameplate keeps its events")

-- The raid-style party frames, made after: quiet with their frame.
local party = _G.CompactPartyFrame_Generate()
T.check(quiet(party), "the raid-style party frame is quiet")
for i = 1, 5 do
    T.check(quiet(party.memberUnitFrames[i]), "its member frame " .. i .. " too")
    T.check(quiet(party.petUnitFrames[i]), "its pet frame " .. i .. " too")
end

-- Edit Mode refreshes the party frames (RefreshMembers gives a member a
-- unit again): quiet again at once, out of combat.
_G.CompactUnitFrame_RegisterEvents(party.memberUnitFrames[1])
_G.CompactUnitFrame_SetUpdateAllEvent(party.petUnitFrames[2], "UNIT_PET")
T.check(party.memberUnitFrames[1]:IsEventRegistered("UNIT_HEALTH"), "quieted at the next frame, not in the game's call")
T.nextFrame()
T.check(quiet(party.memberUnitFrames[1]), "a member given a unit again goes quiet again")
T.check(not party.petUnitFrames[2]:IsEventRegistered("UNIT_PET"), "and a pet given an update-all event")

-- In combat it waits: nothing is touched until combat ends.
T.enterCombat()
T.world.secureCalls = {}
_G.CompactUnitFrame_RegisterEvents(party.memberUnitFrames[2])
T.nextFrame()
T.check(party.memberUnitFrames[2]:IsEventRegistered("UNIT_HEALTH"), "in combat: left alone")
T.eq(#T.world.secureCalls, 0, "no protected calls in combat")
T.leaveCombat()
T.check(quiet(party.memberUnitFrames[2]), "quieted once combat ends")

-- A raid frame the container makes later, and a group.
_G.CompactRaidFrame3 = unitFrame("CompactRaidFrame3", _G.CompactRaidFrameContainer)
T.nextFrame()
T.check(quiet(_G.CompactRaidFrame3), "a raid frame made after the hide goes quiet")
local group2 = T.newObject("Frame", "CompactRaidGroup2", _G.CompactRaidFrameContainer)
_G.CompactRaidGroup2 = group2
group2:RegisterEvent("GROUP_ROSTER_UPDATE")
-- Its members exist with the group (the template's parentArray); the
-- container then gives them units.
local m = T.newObject("Button", "CompactRaidGroup2Member1", group2)
group2.memberUnitFrames = { m }
GAME[#GAME + 1] = group2
GAME[#GAME + 1] = m
_G.CompactUnitFrame_RegisterEvents(m)
T.nextFrame()
T.check(quiet(group2) and quiet(group2.memberUnitFrames[1]), "and a group made after, with its members")

-- A whole refresh (every member and pet given a unit and an update-all
-- event, about 20 hook calls) is one walk at the next frame.
do
    local timers = #T.world.timers
    for _, list in ipairs({ party.memberUnitFrames, party.petUnitFrames }) do
        for _, f in ipairs(list) do
            _G.CompactUnitFrame_RegisterEvents(f)
            _G.CompactUnitFrame_SetUpdateAllEvent(f, "GROUP_ROSTER_UPDATE")
        end
    end
    T.eq(#T.world.timers - timers, 1, "a whole party refresh queues one walk")
    T.nextFrame()
    local all = true
    for _, list in ipairs({ party.memberUnitFrames, party.petUnitFrames }) do
        for _, f in ipairs(list) do all = all and quiet(f) end
    end
    T.check(all, "and that walk quiets them all")
end

-- A forbidden nameplate (in an instance): the game's own code may call
-- its methods, addon code may not. The hook lets it go before touching it.
do
    local events = {}
    local forbidden = setmetatable({}, { __index = function(_, k)
        if k == "IsForbidden" then return function() return true end end
        if k == "RegisterEvent" then return function(_, e) events[e] = true end end
        error("attempt to access forbidden object (" .. tostring(k) .. ")", 2)
    end })
    local ok, err = pcall(_G.CompactUnitFrame_RegisterEvents, forbidden)
    T.check(ok, "a forbidden frame given a unit: no error (" .. tostring(err) .. ")")
    T.check(events.UNIT_HEALTH, "and the game's own call went through")
end

-- Nameplates are left alone however often they get a unit.
_G.CompactUnitFrame_RegisterEvents(plate)
T.check(not quiet(plate), "a nameplate given a unit keeps its events")
T.check(plate.parent == UIParent, "and its place")

-- Read, never written: no field on any of the game's frames, only secure
-- hooks (on the game's global functions, not on the frames).
T.eq(T.fieldsWritten(GAME, before, hooked), "", "no fields written on the game's frames")
T.check(hooked[_G] and hooked[_G].CompactUnitFrame_RegisterEvents, "the hook is on the game's global function")
T.done("group_quiet")
