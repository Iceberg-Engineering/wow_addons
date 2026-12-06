-- Fathom_Tooltip: tooltips (roadmap 4.2). The game's tooltip is the only
-- one: every game and addon tooltip call fills it, so Fathom can't put a
-- copy in its place. Instead it restyles the game's own (a themed backdrop
-- and border on a frame of Fathom's behind it), anchors it to a spot that
-- moves in Edit Mode or to the mouse pointer, and adds lines through
-- TooltipDataProcessor post-calls: class-coloured names, guild, a level,
-- race and class line, who a unit targets, other players' item level and
-- specialization (a throttled inspect queue, out of combat only), and item
-- level, item ID and spell ID. Only secure hooks (hooksecurefunc,
-- HookScript) touch the game's tooltips; no field is ever written on them.
-- Settings follow the active profile.

local _, ns = ...

-- enabled and hideGame: the "which shows" choice (Fathom.Which, NO_BOTH,
-- as for the minimap: there is only one tooltip, so no "both").
--   Fathom's   enabled                  the game's tooltip in Fathom's look and place, with Fathom's lines
--   The game's not enabled, not hideGame  Fathom changes nothing
--   Hidden     not enabled, hideGame      tooltips for units (people and creatures) are hidden; every
--                                         other tooltip still shows, as the game's (you need them to play)
ns.DEFAULTS = {
    enabled = true, hideGame = true,
    anchor = "mover",      -- "mover" (Fathom's spot, moved in Edit Mode) or "cursor"
    combat = "show",       -- unit tooltips in combat: "show", "hide" or "shift" (shown while Shift is held)
    healthBar = "class",   -- "class" (class or reaction colour), "theme", "game" or "none"
    qualityBorder = true,  -- item tooltips: the border in the item's quality colour
    classNames = true,     -- names in class colour (players) or reaction colour
    guild = true,
    guildRank = true,
    levelLine = true,      -- "Level 60 Human Priest" in place of the game's line
    target = true,         -- who the unit targets
    inspect = true,        -- other players' item level and specialization
    itemLevel = true,
    itemID = false,
    spellID = false,
    itemCounts = true,     -- item tooltips: how many on all characters (with any tooltip choice)
}

ns.host = Fathom.NewHost("Tooltip", { defaults = ns.DEFAULTS })
ns.L = ns.host.L

-- Not secret, and not nil. Tooltip data, unit identity and the text the
-- game put on a tooltip line can all be secret in combat.
ns.readable = Fathom.Secret.Readable

-- Fathom's look and lines are on (the choice is Fathom's).
function ns.Styled(db)
    return (db or ns.host:GetDB()).enabled and true or false
end

-- Unit tooltips hidden by the choice itself ("Hidden").
function ns.UnitsHidden(db)
    db = db or ns.host:GetDB()
    return (db.hideGame and not db.enabled) and true or false
end

-- The game's tooltips Fathom styles, by global name; whichever exist.
ns.TIPS = { "GameTooltip", "ItemRefTooltip", "ShoppingTooltip1", "ShoppingTooltip2" }

-- One of those, and one addon code may touch (a forbidden tooltip belongs
-- to the game's protected UI).
local known
function ns.IsOurs(tip)
    if not known then
        known = {}
        for _, name in ipairs(ns.TIPS) do
            local t = _G[name]
            if t then known[t] = true end
        end
    end
    if not known[tip] then return false end
    if tip.IsForbidden and tip:IsForbidden() then return false end
    return true
end

-- A theme colour as a "|cffrrggbb" code.
function ns.Code(r, g, b)
    local function c(v) return math.floor(math.max(0, math.min(1, v or 1)) * 255 + 0.5) end
    return ("|cff%02x%02x%02x"):format(c(r), c(g), c(b))
end

-- The font string of a tooltip line, read by its global name (the game's
-- own <name>TextLeft<n>). Nil for an unnamed tooltip. Found ones are kept
-- by tooltip, side and index: the game makes each line's font string once
-- and reuses it, and the post-calls ask for them on every 0.2 s refresh
-- of a hovered item, so each name is built only the first time.
local lineCache = { Left = setmetatable({}, { __mode = "k" }), Right = setmetatable({}, { __mode = "k" }) }
function ns.Line(tip, i, side)
    side = side or "Left"
    local byTip = lineCache[side][tip]
    local fs = byTip and byTip[i]
    if fs then return fs end
    local name = tip.GetName and tip:GetName()
    if not ns.readable(name) then return nil end
    fs = _G[name .. "Text" .. side .. i]
    if fs then
        if not byTip then
            byTip = {}
            lineCache[side][tip] = byTip
        end
        byTip[i] = fs
    end
    return fs
end

-- The text on line i when addon code may read it, else nil.
function ns.LineText(tip, i)
    local fs = ns.Line(tip, i)
    if not fs then return nil end
    local text = fs:GetText()
    if ns.readable(text) and type(text) == "string" then return text end
    return nil
end

function ns.NumLines(tip)
    local n = tip.NumLines and tip:NumLines() or 0
    return ns.readable(n) and n or 0
end
