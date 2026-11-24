-- Fettle_Bags: hiding the game's bag windows (DESIGN.md, "Hiding the
-- Blizzard frames Fettle replaces"). Out of combat only, each of the game's
-- container frames (the combined bag and ContainerFrame1 to N) is moved
-- under a hidden frame, so it never shows, even for a moment, when the game
-- opens it. Nothing else is changed: its events, its functions and its
-- fields stay the game's, so it keeps track of itself as usual. Picking the
-- game's bags again puts each back under the parent it had, out of combat,
-- with no reload. The bank (BankFrame) is left to 3.8.

local _, ns = ...

local Hide = {}
ns.Hide = Hide

local hidden
local moved = {} -- [frame] = the parent it had

function Hide.Names()
    local names = { "ContainerFrameCombinedBags" }
    for i = 1, (tonumber(NUM_CONTAINER_FRAMES) or 13) do names[#names + 1] = "ContainerFrame" .. i end
    return names
end

local function apply(on)
    for _, name in ipairs(Hide.Names()) do
        local f = _G[name]
        if type(f) == "table" and f.SetParent then
            if on and not moved[f] then
                hidden = hidden or CreateFrame("Frame", nil, UIParent)
                hidden:Hide()
                moved[f] = f:GetParent() or UIParent
                f:SetParent(hidden)
            elseif not on and moved[f] then
                f:SetParent(moved[f])
                moved[f] = nil
            end
        end
    end
end

-- on: the game's bag windows are hidden (true) or the game's own (false).
function Hide.Apply(on)
    ns.host:RunOutOfCombat(function() apply(on and true or false) end, "hideBlizzard")
end

-- When Fettle's window closes (its close button, Esc, a bag key), close
-- the game's hidden bag windows too, so the game doesn't think its bags are
-- still open. Calling the game's CloseAllBags from here would run its bag
-- code as Fettle's (tainted) and leave its own state written by addon
-- code, so instead each hidden frame still marked shown is hidden
-- directly: under the hidden parent it was never visible, so neither its
-- OnShow nor its OnHide ever runs, and no game code or field is touched.
-- Hide works on these frames in combat (they are not protected).
function Hide.CloseHidden()
    for f in pairs(moved) do
        if f:IsShown() and not f:IsVisible() then f:Hide() end
    end
end

-- True while the game's bag windows are hidden.
function Hide.IsHidden()
    return next(moved) ~= nil
end
