-- Fettle_Units: hiding the game's player and target frames (DESIGN.md,
-- "Replacing Blizzard frames"). Out of combat only: the frames are
-- reparented to a hidden frame and stop listening for events, so they cost
-- nothing. No fields are written on them and no functions replaced. Showing
-- them again needs a /reload (their event registrations are gone).

local _, ns = ...

local Hide = {}
ns.Hide = Hide

local hidden
local done = {}

local FRAMES = {
    player = { "PlayerFrame" },
    target = { "TargetFrame", "TargetFrameToT" },
}

local function hideFrame(name)
    local f = _G[name]
    if not f or done[name] then return end
    hidden = hidden or CreateFrame("Frame", nil, UIParent)
    hidden:Hide()
    f:UnregisterAllEvents()
    f:Hide()
    f:SetParent(hidden)
    done[name] = true
end

-- Hide the game's frames for the units Fettle shows.
function Hide.Apply(units)
    ns.host:RunOutOfCombat(function()
        for unit, names in pairs(FRAMES) do
            if units[unit] then
                for _, name in ipairs(names) do hideFrame(name) end
            end
        end
    end, "hideBlizzard")
end

-- True once a game frame was hidden this session (showing it again needs a
-- reload).
function Hide.AnyHidden()
    return next(done) ~= nil
end
