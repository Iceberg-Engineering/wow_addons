-- Fettle_ActionBars: hiding the game's action bars (DESIGN.md, "Hiding the
-- Blizzard frames Fettle replaces"). Out of combat only: each bar is
-- reparented to a hidden frame, and its buttons are unregistered from their
-- own events and marked hidden for the game's own secure code
-- ("statehidden"), as other bar addons do. (On current clients the buttons
-- are mostly driven by shared event frames, which are left alone so the
-- extra action button keeps working; hidden buttons cost little.) No fields are written on the frames and no functions
-- replaced. The game's override, vehicle and possess bars are never
-- touched. Showing a hidden bar again needs a /reload.

local _, ns = ...

local Hide = {}
ns.Hide = Hide

local hidden
local done = {}

local function hideBar(def)
    for _, name in ipairs(def.game) do
        local f = _G[name]
        if f and not done[name] then
            hidden = hidden or CreateFrame("Frame", nil, UIParent)
            hidden:Hide()
            f:SetParent(hidden)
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
