-- Fettle_Bags: hiding the game's bag windows and bank (DESIGN.md, "Hiding
-- the Blizzard frames Fettle replaces"), through the core's hider
-- (Fettle.HideGame, Hold). Out of combat only, each of the game's
-- container frames (the combined bag and ContainerFrame1 to N), and for
-- the bank its BankFrame, is moved under a hidden frame, so it never
-- shows, even for a moment, when the game opens it. Nothing else is
-- changed: its events, its functions and its fields stay the game's, so it
-- keeps track of itself as usual (BankFrame stays "shown" at a banker, but
-- its OnShow never runs, so it has no bank type: Deposit.lua). If the game
-- moves one somewhere else (its ReparentContainerFrames, for a full-screen
-- frame), the core's guard notes the new parent and hides it again after
-- combat. Picking the game's bags or bank again puts each back under the
-- parent it had (or the one the game gave it since), out of combat, with
-- no reload.

local _, ns = ...

local Hide = {}
ns.Hide = Hide

-- The core's hider (Fettle/Hide.lua): Hold, with the SetParent guard.
local hider = Fettle.HideGame.New(ns.host)
local groupOf = {} -- [frame] = "bags" or "bank", while held

function Hide.Names()
    local names = { "ContainerFrameCombinedBags" }
    for i = 1, (tonumber(NUM_CONTAINER_FRAMES) or 13) do names[#names + 1] = "ContainerFrame" .. i end
    return names
end

function Hide.BankNames() return { "BankFrame" } end

local function apply(names, group, on)
    for _, name in ipairs(names) do
        local f = _G[name]
        if type(f) == "table" and f.SetParent then
            if on and not hider:IsHeld(f) then
                groupOf[f] = group
                hider:Hold(f)
            elseif not on and hider:IsHeld(f) then
                hider:Release(f)
                groupOf[f] = nil
            end
        end
    end
end

-- on: the game's bag windows are hidden (true) or the game's own (false).
function Hide.Apply(on)
    ns.host:RunOutOfCombat(function() apply(Hide.Names(), "bags", on and true or false) end, "hideBlizzard")
end

-- on: the game's bank (BankFrame) is hidden (true) or the game's own.
-- Right-click at the banker follows (Deposit.lua).
function Hide.ApplyBank(on)
    ns.host:RunOutOfCombat(function()
        apply(Hide.BankNames(), "bank", on and true or false)
        ns.Deposit.Update()
    end, "hideBank")
end

-- When Fettle's window closes (its close button, Esc, a bag key), close
-- the game's hidden bag windows too, so the game doesn't think its bags are
-- still open. Calling the game's CloseAllBags from here would run its bag
-- code as Fettle's (tainted) and leave its own state written by addon
-- code, so instead each hidden frame still marked shown is hidden
-- directly: under the hidden parent it was never visible, so neither its
-- OnShow nor its OnHide ever runs, and no game code or field is touched.
-- Hide works on these frames in combat (they are not protected). The
-- bank's frame is not touched here: the game hides it itself when the
-- banker closes.
function Hide.CloseHidden()
    for f, group in pairs(groupOf) do
        if group == "bags" and f:IsShown() and not f:IsVisible() then f:Hide() end
    end
end

local function any(group)
    for _, g in pairs(groupOf) do
        if g == group then return true end
    end
    return false
end

-- True while the game's bag windows are hidden.
function Hide.IsHidden() return any("bags") end

-- True while the game's bank is hidden.
function Hide.IsBankHidden() return any("bank") end
