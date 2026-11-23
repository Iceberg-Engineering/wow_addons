-- Fettle_Units: health and power colours. Every identity value is checked
-- with issecretvalue first; a secret falls back to the theme's neutral
-- colours (docs/fettle/DESIGN.md, "Combat and secret values", rule 3).

local _, ns = ...

local Colors = {}
ns.Colors = Colors

local function theme(token)
    return ns.host:Color(token)
end

local function readable(v)
    return v ~= nil and not (issecretvalue and issecretvalue(v)) -- secret-ok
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
-- reaction for others (when the profile asks for it), else the theme's
-- health colour. No tables made: this runs on frequent events.
function Colors.Health(unit, classColours)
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

function Colors.Power(unit)
    local powerType = UnitPowerType(unit)
    local c = readable(powerType) and POWER[powerType] -- secret-ok (checked)
    if c then return c[1], c[2], c[3] end
    return theme("mana")
end
