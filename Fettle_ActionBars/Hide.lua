-- Fettle_ActionBars: hiding the game's action bars (DESIGN.md, "Hiding the
-- Blizzard frames Fettle replaces"). Out of combat only: each bar is
-- reparented to a hidden frame by the core's hider (Fettle.HideGame, Hold,
-- never released, with its SetParent guard), and its buttons are
-- unregistered from their own events and marked hidden for the game's own
-- secure code ("statehidden"), as other bar addons do. (On current clients
-- the buttons are mostly driven by shared event frames, which are left
-- alone so the extra action button keeps working; hidden buttons cost
-- little.) No fields are written on the frames and no functions replaced
-- (secure hooks only). The game's override, vehicle and possess bars are
-- never touched. Showing a hidden bar again needs a /reload.

local _, ns = ...

local Hide = {}
ns.Hide = Hide

-- The core's hider (Fettle/Hide.lua): Hold, with the SetParent guard, for
-- the bars; the buttons are Fettle_ActionBars' own (statehidden).
local hider = Fettle.HideGame.New(ns.host)
local done = {} -- [button name] = true once hidden

-- The game's pet and stance bars are managed frames: the game puts them
-- back in its bottom container (SetParent) when they show again, and they
-- show themselves on their own events (a pet summoned). So those are also
-- taken out of the container, unregistered and hidden; the core's guard
-- puts them (like every hidden bar) back under the hidden frame if the
-- game reparents them anyway.
local function quietBar(f)
    local ok, container = pcall(function() return f.GetManagedFrameContainer and f:GetManagedFrameContainer() end)
    container = ok and container or _G.UIParentBottomManagedFrameContainer
    if container and container.RemoveManagedFrame then pcall(container.RemoveManagedFrame, container, f) end
    f:UnregisterAllEvents()
    f:Hide()
end

-- The game's action buttons switch their slot's range check off when they
-- hide (ActionBarButtonRangeCheckFrameMixin:UnregisterFrame, from OnHide),
-- which would stop Fettle's buttons on the same slot getting
-- ACTION_RANGE_CHECK_UPDATE. A secure hook on their OnHide (no fields, no
-- replaced script) has Fettle forget which slots it switched on, and switch
-- them on again at the next frame (ns.RangeLost). Hooked before the bar is
-- held, so that hide counts too. The first hide comes while the module
-- loads, before ns.RangeLost exists: forgetting is enough then, as
-- PLAYER_ENTERING_WORLD redraws every button after it.
local hooked = {} -- [button name] = true
local function rangeLost()
    ns.ForgetRangeChecks()
    if ns.RangeLost then ns.RangeLost() end
end

-- Hooks the game's buttons of an action bar, once each, out of combat:
-- for every bar Fettle hides and every bar Fettle shows (Bar:Enable), so
-- with "Both" the game's buttons hiding on their own count too.
function Hide.Watch(def)
    if def.kind or not def.gameButton then return end
    for i = 1, 12 do
        local name = def.gameButton .. i
        local b = _G[name]
        if b and not hooked[name] and b.HookScript then
            b:HookScript("OnHide", rangeLost)
            hooked[name] = true
        end
    end
end

local function hideBar(def)
    Hide.Watch(def)
    for _, name in ipairs(def.game) do
        local f = _G[name]
        if f and not hider:IsHeld(f) then
            hider:Hold(f)
            if def.kind then quietBar(f) end
        end
    end
    for i = 1, def.gameButton and 12 or 0 do
        local name = def.gameButton .. i
        local b = _G[name]
        if b and not done[name] then
            b:UnregisterAllEvents()
            b:SetAttribute("statehidden", true)
            b:Hide()
            done[name] = true
        end
    end
end

-- bars: [key] = true for each bar whose game bar is to be hidden.
function Hide.Apply(bars)
    ns.host:RunOutOfCombat(function()
        for _, def in ipairs(ns.BARS) do
            if bars[def.key] then hideBar(def) end
        end
    end, "hideBlizzard")
end

-- True once this bar's game bar was hidden this session.
function Hide.WasHidden(key)
    for _, def in ipairs(ns.BARS) do
        if def.key == key then
            for _, name in ipairs(def.game) do
                if hider:IsHeld(_G[name]) then return true end
            end
        end
    end
    return false
end
