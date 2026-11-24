-- Fettle_Bags: categories (roadmap 3.8). An optional view of the bag window,
-- off by default, that groups the items under headings: New, Junk, Quest,
-- Equipment, Consumables, Trade goods, Other, and the empty slots last.
--
-- The group comes from the item's quality, its item class
-- (C_Item.GetItemInfoInstant) and the game's new-item and quest flags, each
-- read through ns.plain: item data is not secret today, but a value that
-- ever comes back secret is never compared, and the item then counts as
-- Other (a secret quality is never junk).

local _, ns = ...
local L = ns.host.L

local Category = {}
ns.Category = Category

-- In the order the headings show. Each: key and its heading.
Category.ORDER = {
    { key = "new", text = L["New"] },
    { key = "junk", text = L["Junk"] },
    { key = "quest", text = L["Quest"] },
    { key = "equipment", text = L["Equipment"] },
    { key = "consumable", text = L["Consumables"] },
    { key = "trade", text = L["Trade goods"] },
    { key = "other", text = L["Other"] },
    { key = "empty", text = L["Empty slots"] },
}
Category.TEXT = {}
for _, c in ipairs(Category.ORDER) do Category.TEXT[c.key] = c.text end

-- Enum.ItemClass: Consumable 0, Weapon 2, Gem 3, Armor 4, Reagent 5,
-- Tradegoods 7, ItemEnhancement 8, Recipe 9, Questitem 12, Profession 19.
local BY_CLASS = {
    [0] = "consumable",
    [2] = "equipment", [4] = "equipment",
    [3] = "trade", [5] = "trade", [7] = "trade", [8] = "trade", [9] = "trade", [19] = "trade",
    [12] = "quest",
}

local function isQuest(bag, slot)
    local get = C_Container.GetContainerItemQuestInfo
    if not get then return false end
    local q = get(bag, slot)
    if type(q) ~= "table" then return false end
    return ns.plain(q.isQuestItem) == true or type(ns.plain(q.questID)) == "number"
end

-- The group of the item in bag, slot. info: its GetContainerItemInfo
-- table when the caller already has it (nil for an empty slot).
function Category.Of(bag, slot, info)
    if info == nil then info = C_Container.GetContainerItemInfo(bag, slot) end
    if not info then return "empty" end
    if C_NewItems and C_NewItems.IsNewItem and ns.plain(C_NewItems.IsNewItem(bag, slot)) == true then
        return "new"
    end
    if ns.plain(info.quality) == 0 then return "junk" end
    if isQuest(bag, slot) then return "quest" end
    local id = ns.plain(info.itemID)
    if type(id) ~= "number" or not (C_Item and C_Item.GetItemInfoInstant) then return "other" end
    local classID = ns.plain((select(6, C_Item.GetItemInfoInstant(id))))
    return type(classID) == "number" and BY_CLASS[classID] or "other"
end
