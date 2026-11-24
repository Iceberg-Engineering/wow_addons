-- Fettle_DataBars: hiding the game's status bars (DESIGN.md, "Hiding the
-- Blizzard frames Fettle replaces"), through the core's hider
-- (Fettle.HideGame, Hold, as the minimap and bags use it). Out of combat
-- only, each of the game's frames is moved under a hidden frame of
-- Fettle's: it keeps its events and its own state, so choosing the game's
-- bars again puts each back under the parent it had, with no /reload. If
-- the game moves a hidden frame somewhere else (SetParent), the core's
-- guard notes the new parent and hides it again after combat. No fields
-- are written on the game's frames and no functions replaced.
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

-- The core's hider (Fettle/Hide.lua): Hold, with the SetParent guard.
local hider = Fettle.HideGame.New(ns.host)
function Hide.Parent() return hider:Parent() end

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
            if on then hider:Hold(f) else hider:Release(f) end
        end
    end, "hide")
end

-- One more of the game's frames, held while Fettle's choice wants it gone
-- (the game's empty BagsBar: MicroBags.lua). Out of combat (the hider's
-- queue); again does nothing.
function Hide.Hold(f) hider:Hold(f) end
function Hide.Release(f) hider:Release(f) end

-- True while Fettle hides this game frame.
function Hide.IsHidden(f)
    return hider:IsHeld(f)
end
