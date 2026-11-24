-- Fettle core: the small pieces every unit frame shares (Units, Group):
-- a bar, health as a percent, and health and power colours. Every value
-- that may be secret goes straight to a widget or is checked with
-- issecretvalue first (docs/fettle/DESIGN.md, "Combat and secret values").
-- Modules reach it as Fettle.UnitBars.

local _, ns = ...

local UnitBars = {}
ns.UnitBars = UnitBars

UnitBars.WHITE = "Interface\\Buttons\\WHITE8x8"

-- True for a value addon code may compare or use as a key.
local function readable(v)
    return v ~= nil and not (issecretvalue and issecretvalue(v)) -- secret-ok
end
UnitBars.Readable = readable

-- A status bar with a background, both on the plain white texture.
function UnitBars.NewBar(parent)
    local b = CreateFrame("StatusBar", nil, parent)
    b:SetStatusBarTexture(UnitBars.WHITE)
    b.bg = b:CreateTexture(nil, "BACKGROUND")
    b.bg:SetTexture(UnitBars.WHITE)
    b.bg:SetAllPoints()
    return b
end

-- Health as 0 to 100, for text: UnitHealthPercent scaled by a curve, so
-- no maths happens on the (secret) value in Lua. Nil without that API.
local percentCurve
function UnitBars.HealthPercent(unit)
    if not UnitHealthPercent then return nil end
    if not percentCurve then
        if CurveConstants and CurveConstants.ScaleTo100 then
            percentCurve = CurveConstants.ScaleTo100
        elseif C_CurveUtil and C_CurveUtil.CreateCurve then
            percentCurve = C_CurveUtil.CreateCurve()
            percentCurve:AddPoint(0, 0)
            percentCurve:AddPoint(1, 100)
        end
    end
    return UnitHealthPercent(unit, true, percentCurve)
end

local WHITE = { 1, 1, 1, 1 }
local function theme(token)
    local t = ns.theme or ns.FALLBACK_THEME_GET()
    local c = t[token]
    if type(c) ~= "table" then c = WHITE end
    return c[1], c[2], c[3], c[4] or 1
end

-- Power colours by power type (Enum.PowerType numbers).
local POWER = {
    [1] = { 0.85, 0.25, 0.25 },  -- rage
    [2] = { 0.95, 0.55, 0.25 },  -- focus
    [3] = { 0.95, 0.85, 0.35 },  -- energy
    [6] = { 0.30, 0.80, 0.95 },  -- runic power
    [8] = { 0.30, 0.52, 0.90 },  -- lunar power
    [11] = { 0.00, 0.50, 1.00 }, -- maelstrom
    [13] = { 0.60, 0.25, 0.85 }, -- insanity
    [17] = { 0.79, 0.26, 0.99 }, -- fury
    [18] = { 1.00, 0.61, 0.00 }, -- pain
}

-- Health bar colour for a unit as r, g, b: class colour for players,
-- reaction for others (when asked for), else the theme's health colour.
-- A secret identity falls back to the theme's colour. No tables made:
-- this runs on frequent events.
function UnitBars.HealthColor(unit, classColours)
    if classColours then
        local isPlayer = UnitIsPlayer(unit)
        if readable(isPlayer) and isPlayer then -- secret-ok (checked)
            local _, class = UnitClass(unit)
            if readable(class) then -- secret-ok (the check itself)
                local c = RAID_CLASS_COLORS and RAID_CLASS_COLORS[class] -- secret-ok (checked)
                if c then return c.r, c.g, c.b end
            end
        elseif readable(isPlayer) then
            local reaction = UnitReaction(unit, "player")
            if readable(reaction) then
                if reaction <= 3 then return theme("bad") end -- secret-ok (checked)
                if reaction == 4 then return theme("warn") end -- secret-ok (checked)
                return theme("good")
            end
        end
    end
    return theme("health")
end

function UnitBars.PowerColor(unit)
    local powerType = UnitPowerType(unit)
    local c = readable(powerType) and POWER[powerType] -- secret-ok (checked)
    if c then return c[1], c[2], c[3] end
    return theme("mana")
end
