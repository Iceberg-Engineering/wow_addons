-- Fettle_ActionBars: hiding the game's action bars (DESIGN.md, "Hiding the
-- Blizzard frames Fettle replaces"). Out of combat only: each bar is
-- reparented to a hidden frame, and its buttons are unregistered from their
-- own events and marked hidden for the game's own secure code
-- ("statehidden"), as other bar addons do. (On current clients the buttons
-- are mostly driven by shared event frames, which are left alone so the
-- extra action button keeps working; hidden buttons cost little.) No
-- fields are written on the frames and no functions replaced (secure hooks only). The game's override, vehicle and possess bars are never
-- touched. Showing a hidden bar again needs a /reload.

local _, ns = ...

local Hide = {}
ns.Hide = Hide

local hidden
local done = {}

-- The game's pet and stance bars are managed frames: the game puts them
-- back in its bottom container (SetParent) when they show again, and they
-- show themselves on their own events (a pet summoned). So those are also
-- taken out of the container, unregistered and hidden, and put back under
-- the hidden frame if the game reparents them anyway.
local function holdBar(f)
    local ok, container = pcall(function() return f.GetManagedFrameContainer and f:GetManagedFrameContainer() end)
    container = ok and container or _G.UIParentBottomManagedFrameContainer
    if container and container.RemoveManagedFrame then pcall(container.RemoveManagedFrame, container, f) end
    f:UnregisterAllEvents()
    f:Hide()
    hooksecurefunc(f, "SetParent", function(_, parent)
        if parent ~= hidden then
            ns.host:RunOutOfCombat(function() f:SetParent(hidden) end, "rehide." .. tostring(f:GetName()))
        end
    end)
end

local function hideBar(def)
    for _, name in ipairs(def.game) do
        local f = _G[name]
        if f and not done[name] then
            hidden = hidden or CreateFrame("Frame", nil, UIParent)
            hidden:Hide()
            f:SetParent(hidden)
            if def.kind then holdBar(f) end
            done[name] = true
        end
    end
    for i = 1, 12 do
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
                if done[name] then return true end
            end
        end
    end
    return false
end
