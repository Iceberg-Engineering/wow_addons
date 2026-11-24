-- Fettle_Tooltip: where the tooltip shows. The game places tooltips that
-- have no place of their own (units in the world, unit frames, most of the
-- game's panels) with GameTooltip_SetDefaultAnchor; a secure hook on it
-- moves the tooltip to Fettle's spot or to the mouse pointer afterwards.
-- Fettle's spot is an empty frame that moves in Edit Mode; the tooltip
-- grows away from the nearest screen corner. Tooltips that buttons place
-- themselves (action buttons, bag slots) stay where they are put.

local _, ns = ...
local host = ns.host
local L = ns.L

local Anchor = {}
ns.Anchor = Anchor

local mover = CreateFrame("Frame", "FettleTooltipAnchor", UIParent)
mover:SetSize(180, 64)
mover:SetFrameStrata("TOOLTIP")
Anchor.mover = mover
host:AddMovable(mover, "anchor", { label = L["Tooltip"], point = "BOTTOMRIGHT", x = -24, y = 180 })

-- The corner of Fettle's spot nearest a screen corner, so the tooltip
-- grows towards the middle of the screen.
function Anchor.Corner()
    local x, y = mover:GetCenter()
    local scale = mover:GetEffectiveScale() or 1
    local ui = UIParent:GetEffectiveScale() or 1
    local w, h = UIParent:GetWidth() * ui, UIParent:GetHeight() * ui
    if not (x and y) then return "BOTTOMRIGHT" end
    x, y = x * scale, y * scale
    return (y > h / 2 and "TOP" or "BOTTOM") .. (x > w / 2 and "RIGHT" or "LEFT")
end

local function place(tip, parent)
    if tip ~= _G.GameTooltip or not ns.IsOurs(tip) then return end
    local db = host:GetDB()
    if not ns.Styled(db) then return end
    if db.anchor == "cursor" then
        tip:SetOwner(parent or UIParent, "ANCHOR_CURSOR")
    else
        local corner = Anchor.Corner()
        tip:ClearAllPoints()
        tip:SetPoint(corner, mover, corner, 0, 0)
    end
end
Anchor.Place = place

if type(_G.GameTooltip_SetDefaultAnchor) == "function" then
    hooksecurefunc("GameTooltip_SetDefaultAnchor", place)
end
