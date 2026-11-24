-- Fettle_Units: hiding the game's unit frames (DESIGN.md, "Replacing
-- Blizzard frames"). Out of combat only: each frame is reparented to a
-- hidden frame and it and its bars stop listening for events, so Blizzard's
-- handlers no longer run for it. Anything parented to it hides too (the
-- player frame carries the class resource, totem and pet bars). No fields
-- are written on the frames and no functions replaced. Showing them again
-- needs a /reload (their event registrations are gone).

local _, ns = ...

local Hide = {}
ns.Hide = Hide

local hidden
local done = {}

local FRAMES = {
    player = { "PlayerFrame" },
    -- The game's target-of-target lives inside its target frame and is
    -- driven by it, so it only goes together with that frame.
    target = { "TargetFrame", "TargetFrameToT" },
    focus = { "FocusFrame", "FocusFrameToT" },
    pet = { "PetFrame" },
    ["cast.player"] = { "PlayerCastingBarFrame" },
    ["cast.target"] = { "TargetFrameSpellBar" },
    ["cast.focus"] = { "FocusFrameSpellBar" },
    -- The game's class power bars (whichever exist on this client).
    classPower = { "RogueComboPointBarFrame", "DruidComboPointBarFrame", "PaladinPowerBarFrame",
        "WarlockPowerFrame", "MonkHarmonyBarFrame", "MageArcaneChargesFrame", "EssencePlayerFrame" },
}
-- Frames that stay with their parent and only stop listening: the game's
-- target and focus frames call methods on their cast bar's parent
-- (ShouldAnchorSpellBarToAuraContainer), so moving those bars would error.
-- Without events they never show again, and they hide with their parent.
-- The class power bars are moved out like the frames: the game's player
-- frame calls Setup (and Show) on them again after a loading screen or a
-- vehicle, so only a hidden parent keeps them out of sight.
local KEEP_PARENT = { TargetFrameSpellBar = true, FocusFrameSpellBar = true }
-- Bars inside a unit frame that register their own events.
local CHILDREN = { "healthbar", "manabar", "spellbar", "powerBarAlt" }

local function hideFrame(name)
    local f = _G[name]
    if not f or done[name] then return end
    hidden = hidden or CreateFrame("Frame", nil, UIParent)
    hidden:Hide()
    f:UnregisterAllEvents()
    for _, child in ipairs(CHILDREN) do
        local c = f[child]
        if type(c) == "table" and c.UnregisterAllEvents then c:UnregisterAllEvents() end
    end
    f:Hide()
    if not KEEP_PARENT[name] then f:SetParent(hidden) end
    done[name] = true
end

-- Hide the game's frames for the keys set in units (hideGame on, whether
-- or not Fettle's own frame shows).
function Hide.Apply(units)
    ns.host:RunOutOfCombat(function()
        for unit, names in pairs(FRAMES) do
            if units[unit] then
                for _, name in ipairs(names) do hideFrame(name) end
            end
        end
    end, "hideBlizzard")
end

-- Does Fettle hide a game frame for this key?
function Hide.CanHide(key)
    return FRAMES[key] ~= nil
end

-- True once a game frame was hidden this session (showing it again needs a
-- reload).
function Hide.AnyHidden()
    return next(done) ~= nil
end

-- True once the game's frames for this key were hidden this session.
function Hide.WasHidden(key)
    for _, name in ipairs(FRAMES[key] or {}) do
        if done[name] then return true end
    end
    return false
end
