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
        if text and text:sub(1, #word) == word then return true end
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

function Item.OnItem(tip, data)
    if not ns.IsOurs(tip) then return end
    local db = host:GetDB()
    if not db.enabled then return end
    local id = data and data.id
    if not (readable(id) and type(id) == "number") then id = nil end
    local link = linkOf(tip, data)
    local item = link or id
    if db.qualityBorder and item and C_Item.GetItemInfo then
        local quality = select(3, C_Item.GetItemInfo(item))
        if readable(quality) and type(quality) == "number" and quality >= 2 and C_Item.GetItemQualityColor then
            local r, g, b = C_Item.GetItemQualityColor(quality)
            if r then ns.Style.Border(tip, r, g, b) end
        end
    end
    if db.itemLevel and item and not hasLineStarting(tip, ITEM_LEVEL_WORD) then
        local _, _, _, _, _, classID = C_Item.GetItemInfoInstant(item)
        if readable(classID) and GEAR[classID] then -- secret-ok (checked)
            local level = C_Item.GetDetailedItemLevelInfo(item)
            if readable(level) and type(level) == "number" and level > 1 then
                local r, g, b = host:Color("warn")
                tip:AddLine(L["Item level %d"]:format(level), r, g, b)
            end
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
