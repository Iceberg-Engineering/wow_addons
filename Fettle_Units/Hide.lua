-- Fettle_Units: hiding the game's unit frames (DESIGN.md, "Hiding the
-- Blizzard frames Fettle replaces"). Out of combat only: each frame is
-- reparented to a hidden frame and it and its bars stop listening for
-- events, so Blizzard's handlers no longer run for it. No fields are written
-- on the frames and no functions replaced (secure hooks only). Showing them
-- again needs a /reload (their event registrations are gone).
--
-- Some game frames hang inside another one and have their own choice
-- (roadmap R2.4: every frame can be kept, replaced or hidden on its own):
-- * The game's pet frame and class power bars live in the player frame's
--   bottom container (PlayerBottomManagedFrameContainer), which the game
--   lays out and puts them back into whenever they show. When the game's
--   player frame is hidden and either of them is kept, that container (a
--   plain frame, not a protected one) is lifted out to UIParent, keeping its
--   anchor below the player frame and the player frame's scale, so the
--   game's own layout code goes on working. Moving the pet frame or the bars
--   out one by one would not last: the game moves them back into the
--   container the next time they show, even in combat.
-- * The game's target and focus cast bars must keep their frame as parent
--   (their code calls methods on GetParent()). When the game's target frame
--   is hidden and its cast bar kept, the frame stays where it is but is
--   emptied: its art and bars (TargetFrameContainer, TargetFrameContent)
--   are hidden, its own events stop, it no longer takes the mouse, and it
--   is kept shown (nothing else would show it again) so the cast bar can.

local _, ns = ...

local Hide = {}
ns.Hide = Hide

local hidden
local done = {}    -- [name] = true once hidden (or emptied) this session
local emptied = {} -- [name] = true while a frame is only emptied (its cast bar kept)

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
-- A frame whose cast bar has its own choice: the cast bar's key.
local CAST_OF = { TargetFrame = "cast.target", FocusFrame = "cast.focus" }
-- What an emptied frame hides: its art and its bars (with the auras).
local PARTS = { "TargetFrameContainer", "TargetFrameContent" }
-- Kept frames inside the game's player frame (its bottom container).
local IN_PLAYER = { "pet", "classPower" }

local function hiddenParent()
    hidden = hidden or CreateFrame("Frame", nil, UIParent)
    hidden:Hide()
    return hidden
end

local function stopListening(f, keepSpellbar)
    f:UnregisterAllEvents()
    for _, child in ipairs(CHILDREN) do
        local c = f[child]
        if type(c) == "table" and c.UnregisterAllEvents and not (keepSpellbar and child == "spellbar") then
            c:UnregisterAllEvents()
        end
    end
end

-- The game moves some of these frames itself (Edit Mode puts the pet frame
-- back in its container when a layout is applied): put them back under the
-- hidden frame, after combat if need be.
local guarded = {}
local function guard(f, name)
    if guarded[name] then return end
    guarded[name] = true
    hooksecurefunc(f, "SetParent", function(_, parent)
        if parent ~= hidden and not emptied[name] then
            ns.host:RunOutOfCombat(function() f:SetParent(hidden) end, "rehide." .. name)
        end
    end)
end

local function hideFrame(name)
    local f = _G[name]
    if not f then return end
    if emptied[name] then
        -- Its cast bar is no longer kept: the whole frame goes now.
        emptied[name] = nil
        f:SetParent(hiddenParent())
        guard(f, name)
        return
    end
    if done[name] then return end
    hiddenParent()
    stopListening(f)
    f:Hide()
    if not KEEP_PARENT[name] then
        f:SetParent(hidden)
        guard(f, name)
    end
    done[name] = true
end

-- Hide a frame's art, bars and mouse but keep the frame (and its cast bar)
-- where it is. The game's target and focus frames show and hide themselves
-- only from PLAYER_TARGET_CHANGED and PLAYER_FOCUS_CHANGED, which stop here,
-- so an emptied frame is shown and kept shown (it has nothing left to
-- see or click); the cast bar's own events then show and hide the bar.
local showHooked = {}
local function emptyFrame(name)
    local f = _G[name]
    if not f or done[name] then return end
    stopListening(f, true)
    for _, key in ipairs(PARTS) do
        local part = f[key]
        if type(part) == "table" and part.Hide then part:Hide() end
    end
    f:EnableMouse(false)
    done[name] = true
    emptied[name] = true
    f:Show()
    if not showHooked[name] then
        -- The game's code may still hide it (its Update with no target, run
        -- from Edit Mode): show it again, after combat if need be.
        showHooked[name] = true
        hooksecurefunc(f, "Hide", function()
            if emptied[name] then
                ns.host:RunOutOfCombat(function()
                    if emptied[name] then f:Show() end
                end, "reshow." .. name)
            end
        end)
    end
end

-- The player frame's bottom container: lifted out to UIParent while the
-- game's player frame is hidden and its pet frame or class power is kept.
local lifted, liftScale, scaleHooked = false, 1, false

local function containerScale(pf)
    return liftScale * ((pf.GetScale and pf:GetScale()) or 1)
end

local function setLifted(on)
    local c, pf = _G.PlayerBottomManagedFrameContainer, _G.PlayerFrame
    if not (c and pf) or on == lifted then return end
    if on then
        liftScale = (c.GetScale and c:GetScale()) or 1
        c:SetParent(UIParent)
        c:SetScale(containerScale(pf))
        if not scaleHooked then
            -- Edit Mode's frame size for the player frame: follow it.
            scaleHooked = true
            hooksecurefunc(pf, "SetScale", function()
                if lifted then
                    ns.host:RunOutOfCombat(function()
                        if lifted then c:SetScale(containerScale(pf)) end
                    end, "liftScale")
                end
            end)
        end
    else
        c:SetParent(pf)
        c:SetScale(liftScale)
    end
    lifted = on
end

-- Hide the game's frames for the keys set in units (hideGame on, whether
-- or not Fettle's own frame shows). A frame's own key decides for it, even
-- inside another frame: the pet frame and class power stay with the player
-- frame hidden when their keys aren't set, and so do the target and focus
-- cast bars with their frames.
function Hide.Apply(units)
    ns.host:RunOutOfCombat(function()
        local keepChild = false
        for _, key in ipairs(IN_PLAYER) do
            if not units[key] then keepChild = true end
        end
        -- Lift before the player frame goes, so the kept frames never blink.
        -- (A player frame hidden this session stays hidden until a reload.)
        setLifted((units.player or done.PlayerFrame) and keepChild and true or false)
        for unit, names in pairs(FRAMES) do
            if units[unit] then
                for _, name in ipairs(names) do
                    if CAST_OF[name] and not units[CAST_OF[name]] then
                        emptyFrame(name)
                    else
                        hideFrame(name)
                    end
                end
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

-- For tests and the settings page: is the player frame's container lifted
-- out, and is a frame only emptied (kept for its cast bar)?
function Hide.Lifted() return lifted end
function Hide.Emptied(name) return emptied[name] == true end
