-- Fettle_DataBars: hiding the game's status bars (DESIGN.md, "Hiding the
-- Blizzard frames Fettle replaces"). Out of combat only, each of the
-- game's frames is moved under a hidden frame of Fettle's, the pattern the
-- minimap and bags use: it keeps its events and its own state, so choosing
-- the game's bars again puts each back under the parent it had, with no
-- /reload. If the game moves a hidden frame somewhere else (SetParent), a
-- secure hook notes the new parent and hides it again after combat. No
-- fields are written on the game's frames and no functions replaced.
--
-- The frames, by every name modern and classic-style clients use (only
-- those that exist are touched). On modern clients one pair of containers
-- carries every bar the game tracks (XP, reputation, honor and others,
-- whichever apply), so they can't be hidden one bar at a time: one choice
-- covers them all.

local _, ns = ...

local Hide = {}
ns.Hide = Hide

Hide.NAMES = {
    "StatusTrackingBarManager",            -- the bars' manager (older modern clients hold the bars in it)
    "MainStatusTrackingBarContainer",      -- modern: the main bar's container
    "SecondaryStatusTrackingBarContainer", -- modern: the second bar's container
    "MainMenuExpBar",                      -- classic-style: the XP bar
    "ReputationWatchBar",                  -- classic-style: the reputation bar
    "MainMenuBarMaxLevelBar",              -- classic-style: what fills the XP bar's place at the cap
}

local hidden
local held = {}   -- [frame] = the parent it had (to put it back)
local hooked = {} -- [frame] = true once its SetParent hook is in

local function hiddenParent()
    if not hidden then
        hidden = CreateFrame("Frame", nil, UIParent)
        hidden:Hide()
    end
    return hidden
end
Hide.Parent = hiddenParent

local function hold(f)
    if held[f] then return end
    held[f] = f:GetParent() or UIParent
    if not hooked[f] then
        hooked[f] = true
        hooksecurefunc(f, "SetParent", function(_, parent)
            if held[f] and parent ~= hidden then
                held[f] = parent -- where the game wants it, for when it comes back
                ns.host:RunOutOfCombat(function()
                    if held[f] then f:SetParent(hiddenParent()) end
                end, "rehide." .. tostring(f:GetName()))
            end
        end)
    end
    f:SetParent(hiddenParent())
end

local function release(f)
    local parent = held[f]
    if not parent then return end
    held[f] = nil
    f:SetParent(parent)
end

-- The game's frames on this client, each once.
function Hide.Frames()
    local out, seen = {}, {}
    for _, name in ipairs(Hide.NAMES) do
        local f = _G[name]
        if type(f) == "table" and type(f.SetParent) == "function" and not seen[f] then
            seen[f] = true
            out[#out + 1] = f
        end
    end
    return out
end

-- on: the game's status bars are hidden (true) or the game's own (false).
function Hide.Apply(on)
    ns.host:RunOutOfCombat(function()
        for _, f in ipairs(Hide.Frames()) do
            if on then hold(f) else release(f) end
        end
    end, "hide")
end

-- True while Fettle hides this game frame.
function Hide.IsHidden(f)
    return held[f] ~= nil
end
