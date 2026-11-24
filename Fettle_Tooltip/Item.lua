-- Fettle_Tooltip: lines on item and spell tooltips, from
-- TooltipDataProcessor post-calls, each an option: the item level of gear
-- (unless the game's tooltip already says it), the item ID and the spell
-- ID; and the border in the item's quality colour. Aura tooltips give
-- their spell ID out of combat only: auras are never read in combat. Every
-- value from the tooltip data is checked with readable() first.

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

-- The last item asked about and what the game said of it. The game
-- refreshes a hovered item's tooltip every 0.2 s, running the post-call
-- each time for the same item; one entry is enough to answer those from
-- here. Only readable answers are kept (a quality not loaded yet is asked
-- again). Item.Forget() empties it (tests).
local last = {}
function Item.Forget() last = {} end

local function quality(item)
    if last.item == item and last.quality then return last.quality end
    local q = select(3, C_Item.GetItemInfo(item))
    if not (readable(q) and type(q) == "number") then return nil end
    if last.item ~= item then last = { item = item } end
    last.quality = q
    return q
end

-- The item level to show for gear, or nil (false kept: not gear, or none).
local function gearLevel(item)
    if last.item == item and last.level ~= nil then return last.level or nil end
    local level = false
    local _, _, _, _, _, classID = C_Item.GetItemInfoInstant(item)
    if readable(classID) and GEAR[classID] then -- secret-ok (checked)
        local l = C_Item.GetDetailedItemLevelInfo(item)
        if readable(l) and type(l) == "number" and l > 1 then level = l end
    end
    if last.item ~= item then last = { item = item } end
    last.level = level
    return level or nil
end

function Item.OnItem(tip, data)
    if not ns.IsOurs(tip) then return end
    local db = host:GetDB()
    if not db.enabled then return end
    local id = data and data.id
    if not (readable(id) and type(id) == "number") then id = nil end
    local link = linkOf(tip, data)
    local item = link or id
    if db.qualityBorder and item and C_Item.GetItemInfo then
        local q = quality(item)
        if q and q >= 2 and C_Item.GetItemQualityColor then
            local r, g, b = C_Item.GetItemQualityColor(q)
            if r then ns.Style.Border(tip, r, g, b) end
        end
    end
    if db.itemLevel and item and not hasLineStarting(tip, ITEM_LEVEL_WORD) then
        local level = gearLevel(item)
        if level then
            local r, g, b = host:Color("warn")
            tip:AddLine(L["Item level %d"]:format(level), r, g, b)
        end
    end
    if db.itemID and id then idLine(tip, L["Item ID"], id) end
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
