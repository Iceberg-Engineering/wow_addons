-- Fathom_Tooltip: lines on item and spell tooltips, from
-- TooltipDataProcessor post-calls, each an option: the item level of gear
-- (unless the game's tooltip already says it), the item ID and the spell
-- ID; and the border in the item's quality colour. Then, whichever
-- tooltip is chosen, the counts on all characters (Counts.lua). Aura
-- tooltips give their spell ID out of combat only: auras are never read in
-- combat. Every value from the tooltip data is checked with readable()
-- first.

local _, ns = ...
local host, L, readable = ns.host, ns.L, ns.readable

local Item = {}
ns.Item = Item

-- The start of the game's own item level line ("Item Level %d").
local ITEM_LEVEL_WORD = (type(_G.ITEM_LEVEL) == "string" and _G.ITEM_LEVEL:match("^(.-)%s*%%")) or "Item Level"
if ITEM_LEVEL_WORD == "" then ITEM_LEVEL_WORD = "Item Level" end

local function hasLineStarting(tip, word)
    for i = 2, ns.NumLines(tip) do
        local text = ns.LineText(tip, i)
        if text and text:find(word, 1, true) == 1 then return true end -- no substring made
    end
    return false
end

local function idLine(tip, label, id)
    local lr, lg, lb = host:Color("muted")
    local r, g, b = host:Color("text")
    tip:AddDoubleLine(label, tostring(id), lr, lg, lb, r, g, b)
end

-- The item's link from the tooltip, when readable.
local function linkOf(tip, data)
    if tip.GetItem then
        local ok, _, link = pcall(tip.GetItem, tip)
        if ok and readable(link) and type(link) == "string" then return link end
    end
    local h = data and data.hyperlink
    if readable(h) and type(h) == "string" then return h end
    return nil
end

local GEAR = { [2] = true, [4] = true } -- weapons, armour

-- Per tooltip, the last item asked about and what the game said of it.
-- The game refreshes a hovered item's tooltip every 0.2 s, running the
-- post-call each time for the same item (the comparison tooltips beside
-- it for theirs), so one entry per tooltip answers those from here. Only
-- final answers are kept: a quality or item level not loaded yet (nil,
-- secret, or a level of 1 or less) is asked again next time, so the line
-- appears once GET_ITEM_INFO_RECEIVED has filled it in; "not gear" is
-- kept only when the item's class was read. Item.Forget() empties it
-- (tests).
local lasts = setmetatable({}, { __mode = "k" })
function Item.Forget() lasts = setmetatable({}, { __mode = "k" }) end

-- The entry for tip and item, made fresh when the item changed.
local function entry(tip, item)
    local last = lasts[tip]
    if not last or last.item ~= item then
        last = { item = item }
        lasts[tip] = last
    end
    return last
end

local function quality(tip, item)
    local last = lasts[tip]
    if last and last.item == item and last.quality then return last.quality end
    local q = select(3, C_Item.GetItemInfo(item))
    if not (readable(q) and type(q) == "number") then return nil end
    entry(tip, item).quality = q
    return q
end

-- The item level to show for gear, or nil (false kept: not gear).
local function gearLevel(tip, item)
    local last = lasts[tip]
    if last and last.item == item and last.level ~= nil then return last.level or nil end
    local _, _, _, _, _, classID = C_Item.GetItemInfoInstant(item)
    if not (readable(classID) and type(classID) == "number") then return nil end -- unknown: ask again
    local level = false
    if GEAR[classID] then -- secret-ok (checked)
        local l = C_Item.GetDetailedItemLevelInfo(item)
        if not (readable(l) and type(l) == "number" and l > 1) then return nil end -- not loaded yet: ask again
        level = l
    end
    entry(tip, item).level = level
    return level or nil
end

-- The lines and border that show only with Fathom's tooltip.
local function fathoms(tip, data, db, id)
    local link = linkOf(tip, data)
    local item = link or id
    if db.qualityBorder and item and C_Item.GetItemInfo then
        local q = quality(tip, item)
        if q and q >= 2 and C_Item.GetItemQualityColor then
            local r, g, b = C_Item.GetItemQualityColor(q)
            if r then ns.Style.Border(tip, r, g, b) end
        end
    end
    if db.itemLevel and item and not hasLineStarting(tip, ITEM_LEVEL_WORD) then
        local level = gearLevel(tip, item)
        if level then
            local r, g, b = host:Color("warn")
            tip:AddLine(L["Item level %d"]:format(level), r, g, b)
        end
    end
    if db.itemID and id then idLine(tip, L["Item ID"], id) end
end

function Item.OnItem(tip, data)
    if not ns.IsOurs(tip) then return end
    local db = host:GetDB()
    local id = data and data.id
    if not (readable(id) and type(id) == "number") then id = nil end
    if db.enabled then fathoms(tip, data, db, id) end
    -- How many on all characters: on whichever tooltip is chosen.
    if db.itemCounts and id then ns.Counts.Add(tip, id) end
end

function Item.OnSpell(tip, data)
    if not ns.IsOurs(tip) then return end
    local db = host:GetDB()
    if not (db.enabled and db.spellID) then return end
    local id = data and data.id
    if readable(id) and type(id) == "number" and id > 0 then idLine(tip, L["Spell ID"], id) end
end

-- Aura tooltips: the aura's spell, out of combat only.
function Item.OnAura(tip, data)
    if InCombatLockdown() then return end
    return Item.OnSpell(tip, data)
end
