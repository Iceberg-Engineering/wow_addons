-- Fettle_Group: hiding the game's party and raid frames (DESIGN.md,
-- "Hiding the Blizzard frames Fettle replaces"), through the core's hider
-- (Fettle.HideGame, Kill), as Fettle_Units hides the game's unit frames.
-- Out of combat only: each frame stops listening for events and moves
-- under a hidden frame, so the game's handlers no longer run for it and
-- anything it shows stays hidden. No fields are written on the frames and
-- no functions replaced. The hooks are secure ones: the core's on each
-- hidden frame's SetParent, which puts a frame back under the hidden one
-- if the game moves it out (Edit Mode), and two on the game's global
-- compact unit frame functions (below), which quiet the unit frames inside
-- again when the game gives them a unit. Showing them again needs a
-- /reload (their event registrations are gone).
--
--   party: PartyFrame and CompactPartyFrame (the game's party frames and
--          its "raid-style" party frames), and the member frames inside
--          (the raid-style ones' member and pet unit frames too)
--   raid:  CompactRaidFrameContainer (the game's raid frames), and the
--          group and unit frames it made (CompactRaidGroup1 to 8 and their
--          members, CompactRaidFrame1 and on)
--   raidTools: CompactRaidFrameManager (the raid tools panel at the left
--          edge: markers, ready check, role check), its own choice so
--          that Fettle's raid frames keep the game's leader tools

local _, ns = ...
local host = ns.host

local Hide = {}
ns.Hide = Hide

-- The core's hider (Fettle/Hide.lua): Kill, with the SetParent guard.
local hider = Fettle.HideGame.New(host)
local wanted = {}

local FRAMES = {
    party = { "PartyFrame", "CompactPartyFrame" },
    raid = { "CompactRaidFrameContainer" },
    raidTools = { "CompactRaidFrameManager" },
}

local function quiet(f)
    if type(f) == "table" and f.UnregisterAllEvents then f:UnregisterAllEvents() end
end

-- The party member frames inside the game's party frame register their
-- own events: older clients name them PartyMemberFrame1 to 4, newer ones
-- keep them in a pool on PartyFrame (read, never written).
local function quietMembers(f)
    for i = 1, 4 do quiet(_G["PartyMemberFrame" .. i]) end
    local pool = f.PartyMemberFramePool
    if type(pool) == "table" and pool.EnumerateActive then
        pcall(function()
            for member in pool:EnumerateActive() do quiet(member) end
        end)
    end
end

-- The game's compact unit frames inside a hidden raid-style party frame
-- or raid frame container (R3.16, review P3-06). Each registers about 27
-- events of its unit, and a full update on every roster change, from the
-- moment the game gives it a unit: hidden, it still runs them all. They
-- are quieted with their parent: the party frame's member and pet frames
-- (its memberUnitFrames and petUnitFrames arrays, read, never written);
-- the raid groups CompactRaidGroup1 to 8 with their members, and the loose
-- CompactRaidFrame1 and on, which the container names in order.
local function quietList(list)
    if type(list) ~= "table" then return end
    for _, uf in ipairs(list) do quiet(uf) end
end
local function quietUnitFrames()
    local party = _G.CompactPartyFrame
    if party and hider:WasKilled(party) then
        quietList(party.memberUnitFrames)
        quietList(party.petUnitFrames)
    end
    if hider:WasKilled(_G.CompactRaidFrameContainer) then
        for i = 1, 8 do
            local g = _G["CompactRaidGroup" .. i]
            if g then
                quiet(g)
                quietList(g.memberUnitFrames)
            end
        end
        local i = 1
        while _G["CompactRaidFrame" .. i] do
            quiet(_G["CompactRaidFrame" .. i])
            i = i + 1
        end
    end
end

-- The game gives one of them a unit again (Edit Mode refreshing its party
-- frames or raid frames, a raid frame made after the hide): it registers
-- its events again, so they are quieted again, out of combat. The hooks
-- are on the game's global functions (secure ones, nothing on the frames)
-- and go in only once something was hidden. They run for every compact
-- frame, nameplates included: a forbidden frame (an instance's nameplates)
-- is let go before any other call on it, as touching it errors inside the
-- game's SetUnit; others get only a name check. One refresh calls them
-- about 25 times, so one walk is queued for the next frame, then run out
-- of combat.
local OURS = { "^CompactPartyFrameMember%d", "^CompactPartyFramePet%d", "^CompactRaidGroup%d", "^CompactRaidFrame%d" }
local pending = false
local function walk()
    pending = false
    host:RunOutOfCombat(quietUnitFrames, "quietUnitFrames")
end
local function reregistered(frame)
    if type(frame) ~= "table" then return end
    if type(frame.IsForbidden) == "function" and frame:IsForbidden() then return end
    if pending or type(frame.GetName) ~= "function" then return end
    local name = frame:GetName()
    if type(name) ~= "string" or name:sub(1, 7) ~= "Compact" then return end
    for _, pattern in ipairs(OURS) do
        if name:find(pattern) then
            pending = true
            C_Timer.After(0, walk)
            return
        end
    end
end
local unitHooks = false
local function hookUnitFrames()
    if unitHooks then return end
    unitHooks = true
    for _, fn in ipairs({ "CompactUnitFrame_RegisterEvents", "CompactUnitFrame_SetUpdateAllEvent" }) do
        if type(_G[fn]) == "function" then hooksecurefunc(fn, reregistered) end
    end
end

local function hideFrame(name)
    local f = _G[name]
    if not f or hider:WasKilled(f) then return end
    if name == "PartyFrame" then quietMembers(f) end
    hider:Kill(f)
end

-- Hide the game's frames for each key set in keys (party, raid,
-- raidTools), whether or not Fettle's frames show.
function Hide.Apply(keys)
    for key in pairs(FRAMES) do wanted[key] = keys[key] and true or nil end
    host:RunOutOfCombat(function()
        for key, names in pairs(FRAMES) do
            if wanted[key] then
                for _, name in ipairs(names) do hideFrame(name) end
            end
        end
        if hider:WasKilled(_G.CompactPartyFrame) or hider:WasKilled(_G.CompactRaidFrameContainer) then
            quietUnitFrames()
            hookUnitFrames()
        end
    end, "hideBlizzard")
end

-- True once the game's frames for this key were hidden this session
-- (showing them again needs a reload).
function Hide.WasHidden(key)
    for _, name in ipairs(FRAMES[key] or {}) do
        if hider:WasKilled(_G[name]) then return true end
    end
    return false
end

-- The game makes its raid-style party frames and raid frames when its
-- raid frames addon loads (and the party ones again when that option is
-- switched on), which can be after Fettle: hide those then too.
local function again()
    if next(wanted) then Hide.Apply(wanted) end
end
local hooked = false
local function hookGenerate()
    if hooked or type(_G.CompactPartyFrame_Generate) ~= "function" then return end
    hooked = true
    hooksecurefunc("CompactPartyFrame_Generate", again)
end
hookGenerate()
local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:SetScript("OnEvent", function(_, _, name)
    if name == "Blizzard_CompactRaidFrames" then
        hookGenerate()
        again()
    end
end)
