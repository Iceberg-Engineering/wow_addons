-- Fettle_Bags: one window for the backpack, bags 1 to 4 and the reagent bag
-- (roadmap 3.7). Settings are account-wide (scope "global"), so a spec or
-- profile change never rebuilds the bags. The bank, sorting and categories
-- are 3.8.

local _, ns = ...

-- enabled (Fettle's window opens on the bag keys) and hideGame (the game's
-- bag windows are hidden): for bags the two always go together, as one
-- of two choices (Fettle/Which.lua, ONE_OF_TWO; DESIGN.md, "Hiding the
-- Blizzard frames Fettle replaces").
ns.DEFAULTS = {
    enabled = true, hideGame = true,
    columns = 10,          -- slots per row
    size = 37,             -- slot size in pixels (the game's own is 37)
    spacing = 4,
    showQuality = true,    -- a border in the item's quality colour (uncommon and better)
    showItemLevel = true,  -- item level on weapons and armour
    showJunk = true,       -- a coin on grey items that sell
    showNew = true,        -- a glow on items new since the bags were last closed
    autoSellJunk = false,  -- sell grey items when a merchant opens
    -- point = { point, relPoint, x, y, scale }: where the window was left
    -- (saved when it is dragged, as Huddle saves its window).
}

-- The bags in the window, in order: the backpack (0), bags 1 to 4, then
-- the reagent bag where the client has one (it starts its own row).
function ns.BagIDs()
    local ids = {}
    local last = NUM_BAG_SLOTS or 4
    for bag = 0, last do ids[#ids + 1] = bag end
    local reagent = Enum and Enum.BagIndex and rawget(Enum.BagIndex, "ReagentBag")
    if type(reagent) == "number" and reagent > last then ids[#ids + 1] = reagent end
    return ids, reagent
end

-- Is this one of the window's bags (for the game's ToggleBag and OpenBag)?
function ns.IsOurBag(id)
    if type(id) ~= "number" then return false end
    for _, bag in ipairs((ns.BagIDs())) do
        if bag == id then return true end
    end
    return false
end

-- A value the game might one day hand over as a secret (item data is not
-- secret today, but reading it costs nothing): nil when it is, so it is
-- never compared or used as a key.
function ns.plain(v)
    if issecretvalue and issecretvalue(v) then return nil end
    return v
end

ns.host = Fettle.NewHost("Bags", { defaults = ns.DEFAULTS })
