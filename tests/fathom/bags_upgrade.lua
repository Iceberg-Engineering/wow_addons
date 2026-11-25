-- Bags: upgrade arrows (roadmap 5.3). A green arrow on gear in the bags
-- whose item level beats what is worn in its slot: off by default, its
-- events only while on, one verdict per link, one redraw when the worn
-- gear changes, and no arrow when anything is unsure.
local T = dofile("tests/lib/wow.lua")

local function gameWorld()
    _G.GameTooltip = T.newObject("GameTooltip", "GameTooltip")
    _G.MerchantFrame = T.newObject("Frame", "MerchantFrame", UIParent)
    _G.ContainerFrameCombinedBags = T.newObject("Frame", "ContainerFrameCombinedBags", UIParent)
    for i = 1, 13 do T.newObject("Frame", "ContainerFrame" .. i, UIParent) end
    for _, name in ipairs({ "OpenBackpack", "CloseBackpack", "OpenBag", "CloseBag", "OpenAllBags", "CloseAllBags",
        "ToggleAllBags", "ToggleBackpack", "ToggleBag" }) do
        _G[name] = function() end
    end
end

-- Gear: classID 4 armour (subclass 0 misc, 1 cloth, 2 leather, 4 plate),
-- 2 weapon (10 staff, 15 dagger, 8 two-hand sword, 19 wand).
local function gear(id, name, level, equipLoc, classID, subClassID, extra)
    local it = { itemID = id, name = name, quality = 2, stackCount = 1, icon = 1000 + id, sellPrice = 1,
        level = level, equipLoc = equipLoc, classID = classID, subClassID = subClassID }
    for k, v in pairs(extra or {}) do it[k] = v end
    return it
end
local function bag(size, items)
    items = items or {}
    items.size = size
    return items
end

T.world.bags = {
    [0] = bag(16, {
        [1] = gear(9001, "Better Hood", 50, "INVTYPE_HEAD", 4, 1),
        [2] = gear(9002, "Worse Hood", 30, "INVTYPE_HEAD", 4, 1),
        [3] = gear(9003, "Leather Vest", 70, "INVTYPE_CHEST", 4, 2),
        [4] = gear(9004, "Better Ring", 45, "INVTYPE_FINGER", 4, 0),
        [5] = gear(9005, "Weak Ring", 41, "INVTYPE_FINGER", 4, 0),
        [6] = gear(9006, "Any Cloak", 10, "INVTYPE_CLOAK", 4, 1),
        [7] = gear(9007, "Better Wand", 55, "INVTYPE_RANGEDRIGHT", 2, 19),
        [8] = gear(9008, "Staff", 58, "INVTYPE_2HWEAPON", 2, 10),
        [9] = gear(9009, "Greatsword", 80, "INVTYPE_2HWEAPON", 2, 8),
        [10] = gear(9010, "Future Hood", 90, "INVTYPE_HEAD", 4, 1),
        [11] = gear(9011, "Cursed Hood", 90, "INVTYPE_HEAD", 4, 1),
        [12] = gear(9012, "Slow Hood", 90, "INVTYPE_HEAD", 4, 1),
        [13] = { itemID = 2589, name = "Linen Cloth", quality = 1, stackCount = 20, classID = 7 },
        [14] = gear(9014, "Fancy Shirt", 90, "INVTYPE_BODY", 4, 1),
        [15] = gear(9015, "Quick Dagger", 50, "INVTYPE_WEAPON", 2, 15),
    }),
    [1] = { size = 0 }, [2] = { size = 0 }, [3] = { size = 0 }, [4] = { size = 0 },
}
T.world.minLevel[9010] = 70  -- above the player's 60
T.world.unusable[9011] = true -- the game says no
T.world.uncached[9012] = true -- not in the item cache yet
-- Worn: head 40, rings 50 and 42, no cloak, wand 50, a dagger 55 and an
-- off-hand 60.
T.world.equipped = {
    [1] = gear(8001, "Old Hood", 40, "INVTYPE_HEAD", 4, 1),
    [11] = gear(8011, "Ring A", 50, "INVTYPE_FINGER", 4, 0),
    [12] = gear(8012, "Ring B", 42, "INVTYPE_FINGER", 4, 0),
    [18] = gear(8018, "Old Wand", 50, "INVTYPE_RANGEDRIGHT", 2, 19),
    [16] = gear(8016, "Old Dagger", 55, "INVTYPE_WEAPON", 2, 15),
    [17] = gear(8017, "Orb", 60, "INVTYPE_HOLDABLE", 4, 0),
}
gameWorld()
_G.Settings = {
    RegisterCanvasLayoutCategory = function(frame, name) return { frame = frame, name = name } end,
    RegisterAddOnCategory = function() end,
}
T.addon("Fathom_Options")
T.addon("Fathom_Bags")
local F = T.loadAddon("Fathom", { modulesOn = true })
T.login()
local ns = T.world.addons.Fathom_Bags.ns
local W, Item, Upgrade = ns.Window, ns.Item, ns.Upgrade
local P = Item.parts
local db = ns.host:GetDB()
T.eq(T.world.player.class, "PRIEST", "a priest (cloth, staves, daggers, wands)")

-- Counted: item redraws and the upgrade checks that reach the item data.
local drawn, asked = 0, 0
local realUpdate = Item.Update
Item.Update = function(...)
    drawn = drawn + 1
    return realUpdate(...)
end
local realInfo = C_Item.GetItemInfo
C_Item.GetItemInfo = function(...)
    asked = asked + 1
    return realInfo(...)
end

local function arrow(slot)
    local t = P[W.Button(0, slot)].upgrade
    return t ~= nil and t:IsShown()
end
local function anyRegion()
    for _, p in pairs(P) do if p.upgrade then return true end end
    return false
end

---------------------------------------------------------------------------
-- Off by default: nothing made, nothing registered
---------------------------------------------------------------------------
T.eq(db.showUpgrades, false, "off by default (round 5 rule)")
W.SetShown(true)
T.nextFrame()
T.check(not anyRegion(), "off: no arrow texture made")
T.check(not Upgrade.IsRegistered(), "off: no events registered")
T.eq(asked, 0, "off: no upgrade checks")
T.eq(Upgrade.CacheSize(), 0, "off: nothing cached")

---------------------------------------------------------------------------
-- On: the comparisons
---------------------------------------------------------------------------
db.showUpgrades = true
ns.Apply()
T.check(Upgrade.IsRegistered(), "on: events registered")
T.check(arrow(1), "a cloth hood above the worn one: arrow")
T.check(not arrow(2), "a cloth hood below it: none")
T.check(not arrow(3), "leather on a priest: none")
T.check(arrow(4), "a ring above the lower of the two worn rings: arrow")
T.check(not arrow(5), "a ring below both: none")
T.check(arrow(6), "a cloak for an empty back slot: arrow")
T.check(arrow(7), "a wand above the worn wand: arrow")
T.check(not arrow(8), "a staff (58) against dagger 55 and off-hand 60: none (it must beat the higher)")
T.check(not arrow(9), "a two-hand sword on a priest: none")
T.check(not arrow(10), "a level needed above the player's: none")
T.check(not arrow(11), "an item the game calls unusable: none")
T.check(not arrow(12), "item data not loaded yet: none")
T.check(not arrow(13), "trade goods: none")
T.check(not arrow(14), "a shirt (no slot compared): none")
T.check(not arrow(15), "a one-hand dagger (50) below the worn dagger (55), no dual-wield: none")
T.check(P[W.Button(0, 16)].upgrade == nil, "an empty slot gets no arrow texture")
local a1 = P[W.Button(0, 1)].upgrade
T.eq(a1.atlas, "bags-greenarrow", "the game's green arrow atlas")
T.eq(a1.points[1][1], "BOTTOMLEFT", "bottom left: clear of the count, item level and junk coin")
T.check(a1:GetParent() == P[W.Button(0, 1)].over, "on Fathom's own overlay, not a region of the game's button")

-- Cached per link: a redraw asks nothing again (the uncached one is asked
-- again, as it isn't known yet).
local cached = Upgrade.CacheSize()
T.eq(cached, 14, "one verdict per link, the unsure one left out")
asked = 0
W.Refresh()
T.eq(asked, 1, "a redraw asks the item data only for the link not known yet")
-- Its data arrives: the next redraw knows it.
T.world.uncached[9012] = nil
W.Refresh()
T.check(arrow(12), "item data loaded: arrow")
asked = 0
W.Refresh()
T.eq(asked, 0, "and it is cached too")

---------------------------------------------------------------------------
-- The worn gear changes: one redraw, coalesced
---------------------------------------------------------------------------
T.world.equipped[1] = gear(8002, "New Hood", 60, "INVTYPE_HEAD", 4, 1)
T.world.equipped[15] = gear(8015, "New Cloak", 20, "INVTYPE_CLOAK", 4, 1)
drawn = 0
T.fire("PLAYER_EQUIPMENT_CHANGED", 1, true)
T.fire("PLAYER_EQUIPMENT_CHANGED", 15, true)
T.eq(drawn, 0, "nothing drawn at the event")
T.nextFrame()
T.eq(drawn, 16, "the window's slots redrawn once for two changes")
T.check(not arrow(1), "the hood is no upgrade over the new one")
T.check(not arrow(6), "nor the cloak over the new cloak")
T.check(arrow(4), "the ring still is")
drawn = 0
T.nextFrame()
T.eq(drawn, 0, "nothing more")
-- Closed: no redraw now, every slot on the next open.
W.SetShown(false)
T.world.equipped[1] = gear(8001, "Old Hood", 40, "INVTYPE_HEAD", 4, 1)
T.fire("PLAYER_EQUIPMENT_CHANGED", 1, false)
T.nextFrame()
T.eq(drawn, 0, "closed: nothing drawn")
W.SetShown(true)
T.nextFrame()
T.check(arrow(1), "opened again: the hood beats the old one again")

---------------------------------------------------------------------------
-- Class rules: dual-wield, armour from level 40
---------------------------------------------------------------------------
T.world.player.class = "ROGUE"
T.world.equipped[16] = gear(8016, "Old Dagger", 55, "INVTYPE_WEAPON", 2, 15)
T.world.equipped[17] = gear(8019, "Off Dagger", 45, "INVTYPE_WEAPON", 2, 15)
T.world.dualWield = false
T.fire("PLAYER_EQUIPMENT_CHANGED", 17, true)
T.nextFrame()
T.check(not arrow(15), "a rogue who can't dual-wield: the dagger is compared with the main hand only")
T.check(arrow(1), "cloth is fine for a rogue")
T.world.dualWield = true
T.fire("PLAYER_EQUIPMENT_CHANGED", 17, true)
T.nextFrame()
T.check(arrow(15), "dual-wield: compared with the lower hand (45)")
-- A shield in the off hand stays: the main hand (55) only.
T.world.equipped[17] = gear(8021, "Buckler", 20, "INVTYPE_SHIELD", 4, 6)
T.fire("PLAYER_EQUIPMENT_CHANGED", 17, true)
T.nextFrame()
T.check(not arrow(15), "dual-wield with a shield worn: compared with the main hand only")
T.world.equipped[17] = gear(8022, "Lantern", 20, "INVTYPE_HOLDABLE", 4, 0)
T.fire("PLAYER_EQUIPMENT_CHANGED", 17, true)
T.nextFrame()
T.check(not arrow(15), "nor a held item")
-- Dual Wield learned: cached verdicts go with it (a second later, once).
T.world.equipped[17] = gear(8019, "Off Dagger", 45, "INVTYPE_WEAPON", 2, 15)
T.world.dualWield = false
T.fire("PLAYER_EQUIPMENT_CHANGED", 17, true)
T.nextFrame()
T.check(not arrow(15), "no dual-wield yet: none")
T.world.dualWield = true
drawn = 0
T.fire("SKILL_LINES_CHANGED")
T.fire("SPELLS_CHANGED")
T.fire("LEARNED_SPELL_IN_TAB", 674)
T.fire("SPELLS_CHANGED")
T.nextFrame()
T.eq(drawn, 0, "learning: nothing at once")
T.check(not arrow(15), "the old verdict until then")
T.advance(1.1)
T.nextFrame()
T.check(arrow(15), "a second later: Dual Wield counts")
T.eq(drawn, 16, "one redraw for a burst of skill and spell events")
-- Two-hand worn: one-hand compared with it; off-hand items not at all.
T.world.equipped[16] = gear(8020, "Big Axe", 40, "INVTYPE_2HWEAPON", 2, 1)
T.world.equipped[17] = nil
T.world.player.class = "WARRIOR"
T.world.bags[0][16] = gear(9016, "Shield", 99, "INVTYPE_SHIELD", 4, 6)
T.world.bags[0][2] = gear(9017, "Plate Helm", 70, "INVTYPE_HEAD", 4, 4)
T.world.player.level = 30
T.fire("PLAYER_EQUIPMENT_CHANGED", 16, true)
T.fire("BAG_UPDATE", 0)
T.nextFrame()
T.check(arrow(15), "a one-hand dagger above the worn two-hand axe: arrow")
T.check(not arrow(16), "a shield while a two-hand weapon is worn: none")
T.check(not arrow(2), "plate before level 40: none")
-- PLAYER_LEVEL_UP while UnitLevel still gives the old level; it has the
-- new one by the retry a second later.
T.fire("PLAYER_LEVEL_UP", 40)
T.nextFrame()
T.check(not arrow(2), "the level-up event with the old level: still none")
T.world.player.level = 40
T.advance(1.1)
T.nextFrame()
T.check(arrow(2), "plate from level 40: arrow, from the retry")
-- Mail at 40 for hunters and shamans.
T.world.bags[0][2] = gear(9018, "Mail Coif", 70, "INVTYPE_HEAD", 4, 3)
for _, class in ipairs({ "HUNTER", "SHAMAN" }) do
    T.world.player.class, T.world.player.level = class, 39
    T.fire("PLAYER_EQUIPMENT_CHANGED", 1, true)
    T.nextFrame()
    T.check(not arrow(2), class .. ": no mail before 40")
    T.world.player.level = 40
    T.fire("PLAYER_EQUIPMENT_CHANGED", 1, true)
    T.nextFrame()
    T.check(arrow(2), class .. ": mail from 40")
end
T.world.player.class = "PRIEST"

T.world.player.class = "MONK"
T.fire("PLAYER_EQUIPMENT_CHANGED", 1, true)
T.nextFrame()
T.check(not arrow(1) and not arrow(4), "a class the tables don't know: no arrows at all")
T.world.player.class = "PRIEST"
T.world.player.level = 60

-- A worn item not loaded yet: not known, so no arrow and nothing kept.
T.world.uncached[8001] = true
T.fire("PLAYER_EQUIPMENT_CHANGED", 1, true)
T.nextFrame()
T.check(not arrow(1), "the worn hood not loaded yet: no arrow")
T.world.uncached[8001] = nil
W.Refresh()
T.check(arrow(1), "loaded: the next redraw shows it (nothing stale kept)")
-- A bag item not loaded yet, whose IsEquippableItem and IsUsableItem say
-- no until then: never kept as "no".
T.world.uncached[9001] = true
T.fire("PLAYER_EQUIPMENT_CHANGED", 1, true)
T.nextFrame()
T.check(not arrow(1), "a bag item not loaded yet: no arrow")
T.check(C_Item.IsEquippableItem(9001) == false, "(the mock says not equippable while not loaded)")
T.world.uncached[9001] = nil
W.Refresh()
T.check(arrow(1), "loaded: arrow, no stale verdict")

-- Secret item data: never compared, no arrow.
T.fire("PLAYER_EQUIPMENT_CHANGED", 1, true)
T.nextFrame()
T.check(arrow(1), "priest again: arrow")
T.world.bagsSecret = true
T.fire("PLAYER_EQUIPMENT_CHANGED", 1, true)
T.nextFrame()
T.check(not arrow(1), "secret bag data: no arrow")
T.world.bagsSecret = false
T.world.equippedSecret = true
T.fire("PLAYER_EQUIPMENT_CHANGED", 1, true)
T.nextFrame()
T.check(not arrow(1) and not arrow(4), "a secret worn link: no arrow (never taken for an empty slot)")
T.world.equippedSecret = false

---------------------------------------------------------------------------
-- No window of Fathom's in use: no events
---------------------------------------------------------------------------
db.enabled, db.bank.enabled = false, false
ns.Apply()
T.check(not Upgrade.IsRegistered(), "neither window Fathom's: events unregistered")
db.bank.enabled = true
ns.Apply()
T.check(Upgrade.IsRegistered(), "the bank window alone in use: registered")
db.bank.enabled = false
ns.Apply()
ns.overlap = "Bagnon"
db.enabled = true
ns.Apply()
T.check(not Upgrade.IsRegistered(), "another bag addon runs: unregistered")
ns.overlap = nil
ns.Apply()
T.check(Upgrade.IsRegistered(), "back to Fathom's bags: registered")
db.bank.enabled = true
ns.Apply()
W.SetShown(true)
T.nextFrame()

---------------------------------------------------------------------------
-- Off again: events gone, arrows hidden, cache emptied
---------------------------------------------------------------------------
db.showUpgrades = false
ns.Apply()
T.nextFrame()
T.check(not Upgrade.IsRegistered(), "off: events unregistered")
T.eq(Upgrade.CacheSize(), 0, "off: verdicts forgotten")
local shown = false
for _, p in pairs(P) do if p.upgrade and p.upgrade:IsShown() then shown = true end end
T.check(not shown, "off: every arrow hidden")
drawn = 0
T.fire("PLAYER_EQUIPMENT_CHANGED", 1, true)
T.nextFrame()
T.eq(drawn, 0, "off: a gear change redraws nothing")

-- The settings page has the toggle on the Items tab.
local found
for _, o in ipairs(F.settingsPages.Bags.options) do if o.key == "showUpgrades" then found = o end end
T.check(found ~= nil and found.type == "toggle", "a toggle on the Bags settings page")
T.check(found and not found.tip:find("{name}", 1, true), "its tip names the addon")

T.done("bags_upgrade")
