-- Fathom_Bags: one window for the backpack, bags 1 to 4 and the reagent bag
-- (roadmap 3.7). Settings are account-wide (scope "global"), so a spec or
-- profile change never rebuilds the bags. The bank window, sorting and
-- categories came with 3.8.

local _, ns = ...

-- enabled (Fathom's window opens on the bag keys) and hideGame (the game's
-- bag windows are hidden): the four-way choice every replaced frame has
-- (Fathom/Which.lua; DESIGN.md, "Hiding the Blizzard frames Fathom
-- replaces"). Fathom's by default.
ns.DEFAULTS = {
    enabled = true, hideGame = true,
    columns = 10,          -- slots per row
    size = 37,             -- slot size in pixels (the game's own is 37)
    spacing = 4,
    showQuality = true,    -- a border in the item's quality colour (uncommon and better)
    showItemLevel = true,  -- item level on weapons and armour
    showJunk = true,       -- a coin on grey items that sell
    showNew = true,        -- a glow on items new since the bags were last closed
    showUpgrades = false,  -- a green arrow on gear with a higher item level than what is worn (Upgrade.lua; 5.3)
    autoSellJunk = false,  -- sell grey items when a merchant opens
    categories = false,    -- group the bag window's items under headings (Category.lua)
    -- The bank window: the same four-way choice for the game's BankFrame.
    -- Both by default: hiding the game's bank is not yet confirmed in game
    -- (right-click deposits through it, DESIGN.md hide table).
    -- bank.layout ("one" or "tabs": the character bank as one grid or a
    -- view per tab) is not here: it stays nil until the player chooses, so
    -- the default can follow the client (Bank.Layout).
    bank = { enabled = true, hideGame = false },
    bankColumns = 14,      -- bank slots per row (a modern bank tab holds 98: 7 rows)
    -- point = { point, relPoint, x, y, scale }: where the window was left
    -- (saved when it is dragged, as Huddle saves its window); bankPoint the
    -- same for the bank window, charsPoint for the All characters window
    -- (InvWindow.lua).
}

-- The bags in the window, in order: the backpack (0), bags 1 to 4, then
-- the reagent bag where the client has one (it starts its own row).
function ns.BagIDs()
    local ids = {}
    local last = NUM_BAG_SLOTS or 4
    for bag = 0, last do ids[#ids + 1] = bag end
    local reagent = ns.EnumValue("BagIndex", "ReagentBag")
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

-- A key of Enum.BagIndex (or another Enum table) when this client has it,
-- else nil. rawget: never a made-up default.
function ns.EnumValue(group, key)
    local t = Enum and rawget(Enum, group)
    local v = type(t) == "table" and rawget(t, key) or nil
    return type(v) == "number" and v or nil
end

-- The client's function by its C_Container name or its old global name,
-- else nil (Sort.lua, the bag slot row in Window.lua).
function ns.api(name)
    local fn = C_Container and C_Container[name]
    if type(fn) ~= "function" then fn = _G[name] end
    return type(fn) == "function" and fn or nil
end

-- Enum.BankType where the client has it (Character 0, Account 2).
function ns.BankType(kind)
    if kind == "account" then return ns.EnumValue("BankType", "Account") or 2 end
    return ns.EnumValue("BankType", "Character") or 0
end

-- A value the game might one day hand over as a secret (item data is not
-- secret today, but reading it costs nothing): nil when it is, so it is
-- never compared or used as a key.
-- Nil stays nil, and issecretvalue is never asked about it (Secret.lua).
-- Call it on the API's result, so the raw value is never named unchecked:
-- local n = ns.plain(C_Bank.FetchNumPurchasedBankTabs(t)).
ns.plain = Fathom.Secret.Plain

-- Number limits: the ranges of the settings page's sliders (they take them
-- from here), known before the window is first drawn (roadmap R3.1).
-- A third value true: a count, held to whole numbers.
ns.LIMITS = { columns = { 4, 24, true }, size = { 24, 56 }, spacing = { 0, 10 }, bankColumns = { 7, 24, true } }

ns.host = Fathom.NewHost("Bags", { defaults = ns.DEFAULTS, limits = ns.LIMITS })
