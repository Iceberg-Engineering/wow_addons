-- Fathom_Gear: the settings page and the first draw.

local _, ns = ...
local host = ns.host
local L = ns.L
local Gear = ns.Gear

host:AddSettingsPage({
    title = L["Gear"],
    options = {
        { type = "text", text = L["Marks on the item slots of your character panel. Each one is a number or a sign, so you don't need to tell colours apart."] },
        { type = "toggle", label = L["Item level"], key = "itemLevel",
            tip = L["The item level at the bottom of each slot, in the colour of the item's quality."] },
        { type = "toggle", label = L["Durability"], key = "durability",
            tip = L["How worn each item is, as a percentage at the top left of its slot, in your theme's colour for fine, low (half or less) or very low (a fifth or less). Items that can't wear out show nothing."] },
        { type = "toggle", label = L["Missing enchant"], key = "enchant",
            tip = L["A red ! at the top right of a slot that can be enchanted but isn't: back, chest, wrists, hands, feet, main hand, and the off hand when it holds a shield or a weapon. Head and legs are left out: their bonuses come from reputation items, not enchants."] },
    },
    onChange = function() Gear.RefreshAll() end,
})

-- The panel's slots exist once the game's interface has loaded, which is
-- before the panel can open.
if Gear.Setup() then Gear.RefreshAll() end
