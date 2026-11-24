-- Fettle_Group: hiding the game's party and raid frames (DESIGN.md,
-- "Hiding the Blizzard frames Fettle replaces"), the way Fettle_Units
-- hides the game's unit frames. Out of combat only: each frame stops
-- listening for events and moves under a hidden frame, so the game's
-- handlers no longer run for it and anything it shows stays hidden. No
-- fields are written on the frames and no functions replaced: the only
-- hook is a secure one on SetParent, which puts a frame back under the
-- hidden one if the game moves it out (Edit Mode). Showing them again
-- needs a /reload (their event registrations are gone).
--
--   party: PartyFrame and CompactPartyFrame (the game's party frames and
--          its "raid-style" party frames), and the member frames inside
--   raid:  CompactRaidFrameContainer (the game's raid frames)
--   raidTools: CompactRaidFrameManager (the raid tools panel at the left
--          edge: markers, ready check, role check), its own choice so
--          that Fettle's raid frames keep the game's leader tools

local _, ns = ...
local host = ns.host

local Hide = {}
ns.Hide = Hide

local hidden
local done = {}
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

local function hideFrame(name)
    local f = _G[name]
    if not f or done[name] then return end
    if not hidden then
        hidden = CreateFrame("Frame", nil, UIParent)
        hidden:Hide()
    end
    f:UnregisterAllEvents()
    if name == "PartyFrame" then quietMembers(f) end
    f:Hide()
    f:SetParent(hidden)
    hooksecurefunc(f, "SetParent", function(_, parent)
        if parent ~= hidden then
            host:RunOutOfCombat(function() f:SetParent(hidden) end, "rehide." .. name)
        end
    end)
    done[name] = true
end

-- Hide the game's frames for each key set in keys (party, raid,
-- raidTools), whether
-- or not Fettle's frames show.
function Hide.Apply(keys)
    for key in pairs(FRAMES) do wanted[key] = keys[key] and true or nil end
    host:RunOutOfCombat(function()
        for key, names in pairs(FRAMES) do
            if wanted[key] then
                for _, name in ipairs(names) do hideFrame(name) end
            end
        end
    end, "hideBlizzard")
end

-- True once the game's frames for this key were hidden this session
-- (showing them again needs a reload).
function Hide.WasHidden(key)
    for _, name in ipairs(FRAMES[key] or {}) do
        if done[name] then return true end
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
