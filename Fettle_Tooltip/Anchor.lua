-- Fettle_Tooltip: where the tooltip shows. The game places tooltips that
-- have no place of their own with GameTooltip_SetDefaultAnchor; a secure
-- hook on it moves the tooltip afterwards, to Fettle's spot or to the
-- mouse pointer, but only for units: the world (owner UIParent or
-- WorldFrame) and unit frames (an owner with a unit). Every other owner
-- (action buttons, which call the function every 0.2 s while the game's
-- detailed tooltips are on, bag slots, the game's panels) is left exactly
-- where the game put it. The hook never calls SetOwner (that clears the
-- tooltip, which would run the game's OnTooltipCleared from addon code):
-- it only changes the anchor type or the points.
-- Fettle's spot is an empty frame that moves in Edit Mode; the tooltip
-- grows away from the nearest screen corner.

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

-- An owner whose tooltip shows a unit: the world, or a unit frame (a
-- unit attribute or field, read only).
function Anchor.IsUnitOwner(owner)
    if owner == nil or owner == UIParent or owner == _G.WorldFrame then return true end
    if type(owner) ~= "table" then return false end
    local ok, unit = pcall(function()
        return (owner.GetAttribute and owner:GetAttribute("unit")) or rawget(owner, "unit")
    end)
    return ok and ns.readable(unit) and type(unit) == "string" and unit ~= ""
end

local function place(tip, parent)
    if tip ~= _G.GameTooltip or not ns.IsOurs(tip) then return end
    local db = host:GetDB()
    if not ns.Styled(db) or not Anchor.IsUnitOwner(parent) then return end
    if db.anchor == "cursor" then
        if tip.SetAnchorType then
            tip:SetAnchorType("ANCHOR_CURSOR")
        else
            local x, y = GetCursorPosition()
            local scale = UIParent:GetEffectiveScale() or 1
            tip:ClearAllPoints()
            tip:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", x / scale + 16, y / scale - 16)
        end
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
