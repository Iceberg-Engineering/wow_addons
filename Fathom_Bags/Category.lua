-- Fathom_Bags: categories (roadmap 3.8). An optional view of the bag window,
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

-- Each value is read into its own name before ns.plain, so the secrets
-- lint (tools/check_secrets.lua) flags any raw comparison of it here.
local function isQuest(bag, slot)
    if not C_Container.GetContainerItemQuestInfo then return false end
    local quest = C_Container.GetContainerItemQuestInfo(bag, slot)
    if type(quest) ~= "table" then return false end
    return ns.plain(quest.isQuestItem) == true or type(ns.plain(quest.questID)) == "number"
end

local function isNew(bag, slot)
    if not (C_NewItems and C_NewItems.IsNewItem) then return false end
    local new = C_NewItems.IsNewItem(bag, slot)
    return ns.plain(new) == true
end

local function classOf(id)
    if not (C_Item and C_Item.GetItemInfoInstant) then return nil end
    local _, _, _, _, _, classID = C_Item.GetItemInfoInstant(id)
    local plainClass = ns.plain(classID)
    return type(plainClass) == "number" and plainClass or nil
end

-- The group of an item from its GetContainerItemInfo table (nil: an empty
-- slot), as already read for drawing it. bag, slot: where it is (for the
-- new-item and quest flags). newFlag: the new-item flag as already read for
-- drawing it (Item.Update, already plain), so it is not read twice; nil
-- reads it.
function Category.FromInfo(info, bag, slot, newFlag)
    if not info then return "empty" end
    if newFlag == nil then newFlag = isNew(bag, slot) end
    if newFlag then return "new" end
    if ns.plain(info.quality) == 0 then return "junk" end
    if isQuest(bag, slot) then return "quest" end
    local id = ns.plain(info.itemID)
    local class = type(id) == "number" and classOf(id) or nil
    return class and BY_CLASS[class] or "other"
end

-- The group of the item in bag, slot, read now.
function Category.Of(bag, slot)
    local info = C_Container.GetContainerItemInfo(bag, slot)
    return Category.FromInfo(info, bag, slot)
end
