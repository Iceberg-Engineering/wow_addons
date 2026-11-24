-- Bags (roadmap R3.10, review findings P3-04, P3-05 and R4-P3): what a bag
-- event costs. BAG_UPDATE names its bag, and only that bag is redrawn, once
-- per frame; with categories on, one layout per update and no second
-- redraw; the bank's buttons are one set shared by every tab; the bank
-- deposit catchers are made only once they are wanted.
local T = dofile("tests/lib/wow.lua")

local function gameWorld()
    _G.GameTooltip = T.newObject("GameTooltip", "GameTooltip")
    _G.MerchantFrame = T.newObject("Frame", "MerchantFrame", UIParent)
    T.gameBankFrame()
    _G.ContainerFrameCombinedBags = T.newObject("Frame", "ContainerFrameCombinedBags", UIParent)
    for i = 1, 13 do T.newObject("Frame", "ContainerFrame" .. i, UIParent) end
    for _, name in ipairs({ "OpenBackpack", "CloseBackpack", "OpenBag", "CloseBag", "OpenAllBags", "CloseAllBags",
        "ToggleAllBags", "ToggleBackpack", "ToggleBag" }) do
        _G[name] = function() end
    end
end

local function item(id, name, extra)
    local it = { itemID = id, name = name, quality = 1, stackCount = 1, icon = 1000 + id, sellPrice = 1 }
    for k, v in pairs(extra or {}) do it[k] = v end
    return it
end
local function bag(size, items)
    items = items or {}
    items.size = size
    return items
end

-- Classes (Enum.ItemClass): 0 consumable, 4 armour, 7 trade goods.
T.world.bags = {
    [0] = bag(16, { [1] = item(6948, "Hearthstone"), [2] = item(2589, "Linen Cloth", { stackCount = 20, classID = 7 }) }),
    [1] = bag(20, { [1] = item(118, "Minor Healing Potion", { stackCount = 5, classID = 0 }) }),
    [2] = bag(12, { [1] = item(2592, "Wool Cloth", { classID = 7 }) }),
    [3] = { size = 0 }, [4] = { size = 0 },
    [5] = bag(8),
    -- Bank tabs of 98, 98 and 60 slots, and a warband tab of 98.
    [6] = bag(98, { [1] = item(7001, "Copper Ore", { stackCount = 12, classID = 7 }) }),
    [7] = bag(98, { [1] = item(7003, "Silk Cloth", { stackCount = 4, classID = 7 }) }),
    [8] = bag(60, { [1] = item(7005, "Iron Ore", { stackCount = 3, classID = 7 }) }),
    [9] = { size = 0 }, [10] = { size = 0 }, [11] = { size = 0 },
    [12] = bag(98, { [1] = item(7004, "Mageweave", { stackCount = 2, classID = 7 }) }),
}
gameWorld()
_G.Settings = {
    RegisterCanvasLayoutCategory = function(frame, name) return { frame = frame, name = name } end,
    RegisterAddOnCategory = function() end,
}
T.addon("Fathom_Options")
T.addon("Fathom_Bags")
T.loadAddon("Fathom", { modulesOn = true })
T.login()
local ns = T.world.addons.Fathom_Bags.ns
local W, BW, Bank, Item, Deposit = ns.Window, ns.BankWindow, ns.Bank, ns.Item, ns.Deposit
local P = Item.parts
local db = ns.host:GetDB()
local SLOTS = { [0] = 16, [1] = 20, [2] = 12, [5] = 8 }

-- Counted: item redraws by bag, and layouts.
local drawn, layouts = {}, 0
local function total()
    local n = 0
    for _, c in pairs(drawn) do n = n + c end
    return n
end
local function reset()
    for k in pairs(drawn) do drawn[k] = nil end
    layouts = 0
end
local realUpdate, realLayout = Item.Update, W.Layout
Item.Update = function(b, ...)
    local bagID = P[b].bag
    drawn[bagID] = (drawn[bagID] or 0) + 1
    return realUpdate(b, ...)
end
W.Layout = function(...)
    layouts = layouts + 1
    return realLayout(...)
end

---------------------------------------------------------------------------
-- The bag window: only the bags an update names, once per frame
---------------------------------------------------------------------------
W.SetShown(true)
T.nextFrame()
T.check(not ns.FlushPending(), "nothing waits for the next frame after opening")
reset()
T.world.bags[1][1].stackCount = 4
T.bagUpdate(1)
T.eq(total(), 0, "BAG_UPDATE only marks its bag")
T.check(ns.FlushPending(), "and asks for the next frame")
T.nextFrame()
T.eq(drawn[1], SLOTS[1], "the next frame redraws that bag's slots")
T.eq(total(), SLOTS[1], "and no other bag's (" .. total() .. " redraws)")
T.eq(P[W.Button(1, 1)].count.text, "4", "drawn")
T.eq(layouts, 0, "no layout")
T.check(not ns.FlushPending(), "nothing runs once it is drawn")
T.eq(T.nextFrame(), 0, "no OnUpdate at all while nothing changed")
-- A burst: one bag named five times and another once, in one frame.
reset()
for _ = 1, 5 do T.fire("BAG_UPDATE", 1) end
T.fire("BAG_UPDATE", 2)
T.fire("BAG_UPDATE_DELAYED")
T.nextFrame()
T.eq(drawn[1], SLOTS[1], "a bag named five times is drawn once")
T.eq(drawn[2], SLOTS[2], "the other once")
T.eq(total(), SLOTS[1] + SLOTS[2], "nothing else")
-- The bag ID list is read once, not per redraw or per bag looked up.
local realBagIDs, idReads = ns.BagIDs, 0
ns.BagIDs = function(...)
    idReads = idReads + 1
    return realBagIDs(...)
end
T.bagUpdate(0, 1, 2)
T.nextFrame()
W.Refresh()
T.eq(idReads, 0, "no bag ID list made for a redraw")
ns.BagIDs = realBagIDs
-- The free slots follow.
T.world.bags[2][2] = item(2592, "Wool Cloth", { classID = 7 })
T.bagUpdate(2)
T.nextFrame()
T.eq(W.free, 14 + 19 + 10 + 8, "the free slots follow a one-bag redraw")
-- BAG_UPDATE_DELAYED alone (it names no bag) redraws nothing.
reset()
T.fire("BAG_UPDATE_DELAYED")
T.nextFrame()
T.eq(total(), 0, "BAG_UPDATE_DELAYED alone redraws nothing")
-- An event that names no bag (bags swapped) redraws every bag, once.
reset()
T.fire("BAG_CONTAINER_UPDATE")
T.bagUpdate(1)
T.nextFrame()
T.eq(total(), 16 + 20 + 12 + 8, "bags swapped: every slot, once")

-- New items (BAG_NEW_ITEMS_UPDATED names no bag): only the bags with a
-- slot whose new-item flag changed.
reset()
T.fire("BAG_NEW_ITEMS_UPDATED")
T.nextFrame()
T.eq(total(), 0, "no flag changed: nothing redrawn")
T.world.bags[2][1].new = true
T.fire("BAG_NEW_ITEMS_UPDATED")
T.nextFrame()
T.eq(drawn[2], SLOTS[2], "the bag with a new item is redrawn")
T.eq(total(), SLOTS[2], "only that bag")
T.check(P[W.Button(2, 1)].glow.shown, "with its glow")
-- An item looted as new: BAG_UPDATE for its bag and BAG_NEW_ITEMS_UPDATED,
-- one redraw of that bag.
reset()
T.world.bags[0][3] = item(5000, "Ring", { new = true, classID = 4, equipLoc = "INVTYPE_FINGER" })
T.fire("BAG_UPDATE", 0)
T.fire("BAG_NEW_ITEMS_UPDATED")
T.fire("BAG_UPDATE_DELAYED")
T.nextFrame()
T.eq(drawn[0], SLOTS[0], "a looted item: its bag redrawn once")
T.eq(total(), SLOTS[0], "and nothing else")

-- Closed: nothing redrawn, every bag on the next open.
W.SetShown(false)
reset()
T.world.bags[1][1].stackCount = 6
T.bagUpdate(1)
T.nextFrame()
T.eq(total(), 0, "closed: nothing redrawn")
T.check(W.IsDirty(), "but marked")
W.SetShown(true)
T.eq(P[W.Button(1, 1)].count.text, "6", "drawn on open")
T.nextFrame()

---------------------------------------------------------------------------
-- Categories: one layout per update, no second redraw
---------------------------------------------------------------------------
db.categories = true
ns.Apply()
T.nextFrame()
reset()
T.world.bags[1][1].stackCount = 7
T.bagUpdate(1)
T.nextFrame()
T.eq(total(), SLOTS[1], "categories on: one bag's slots")
T.eq(layouts, 0, "no item changed group: no layout")
-- Items that change group in two bags in one frame: one layout, and each
-- slot of those bags drawn once (the layout doesn't draw again).
reset()
T.world.bags[1][2] = item(2593, "Thread", { classID = 7 })
T.world.bags[2][3] = item(119, "Potion", { classID = 0 })
T.bagUpdate(1, 2)
T.nextFrame()
T.eq(layouts, 1, "one layout for two bags")
T.eq(total(), SLOTS[1] + SLOTS[2], "each of their slots drawn once: " .. total())
T.eq(P[W.Button(1, 2)].cat, "trade", "the thread's group read")
local tradeY = W.Button(0, 2).points[1][5]
T.eq(W.Button(1, 2).points[1][5], tradeY, "and placed with the trade goods")
-- The same in combat: drawn now, placed once when combat ends.
T.enterCombat()
reset()
T.world.bags[2][4] = item(2594, "Silk", { classID = 7 })
T.bagUpdate(2)
T.nextFrame()
T.eq(total(), SLOTS[2], "in combat: the bag drawn")
T.eq(P[W.Button(2, 4)].count.text, "", "(one Silk)")
T.eq(layouts, 0, "placed when combat ends")
T.leaveCombat()
T.eq(layouts, 1, "once, after combat")
T.eq(W.Button(2, 4).points[1][5], tradeY, "with the trade goods")
-- A layout from a redraw with a slot that has no group yet: read, never a
-- nil group.
P[W.Button(0, 2)].cat = nil
T.check(pcall(W.Layout, true), "a layout from a redraw with a slot of no group")
T.eq(P[W.Button(0, 2)].cat, "trade", "its group read")
T.eq(W.Button(0, 2).points[1][5], tradeY, "and placed with the trade goods")
-- A new item pointed at: the game clears its flag, and the glow goes at
-- once (OnLeave). It stays under New until the next new-items check (or
-- its bag's next redraw), which finds the flag changed and places it again.
T.world.bags[2][5] = item(5001, "Band", { new = true, classID = 4, equipLoc = "INVTYPE_FINGER" })
T.bagUpdate(2)
T.nextFrame()
local band = W.Button(2, 5)
T.eq(P[band].cat, "new", "a new item under New")
T.world.bags[2][5].new = nil -- (the game's C_NewItems.RemoveNewItem on pointing)
Item.UpdateNew(band)
T.check(not P[band].glow.shown, "pointed at: the glow goes")
T.eq(P[band].cat, "new", "still under New until the next check")
reset()
T.fire("BAG_NEW_ITEMS_UPDATED")
T.nextFrame()
T.eq(P[band].cat, "equipment", "the next new-items check places it again")
T.eq(total(), SLOTS[2], "only its bag redrawn")
T.eq(layouts, 1, "laid out once")
-- Quest status changes with no bag event (a quest accepted or turned in):
-- QUEST_ACCEPTED and the player's UNIT_QUEST_LOG_CHANGED redraw every bag
-- once at the next frame, as the game's bags do.
local function hasHeading(text)
    for _, h in ipairs(W.Headings()) do if h == text then return true end end
    return false
end
T.check(not hasHeading("Quest"), "no quest items yet")
T.world.bags[1][1].quest = true
reset()
T.fire("UNIT_QUEST_LOG_CHANGED", "target")
T.nextFrame()
T.eq(total(), 0, "another unit's quest log: nothing")
T.fire("UNIT_QUEST_LOG_CHANGED", "player")
T.eq(total(), 0, "not straight away")
T.nextFrame()
T.eq(total(), 16 + 20 + 12 + 8, "the player's quest log: every slot, once")
T.eq(layouts, 1, "laid out once")
T.check(hasHeading("Quest") and P[W.Button(1, 1)].cat == "quest", "the potion now under Quest")
T.world.bags[1][1].quest = nil
reset()
T.fire("QUEST_ACCEPTED", 1234)
T.nextFrame()
T.eq(total(), 16 + 20 + 12 + 8, "QUEST_ACCEPTED: every slot, once")
T.check(not hasHeading("Quest"), "and back out of Quest")
db.categories = false
ns.Apply()
W.SetShown(false)

---------------------------------------------------------------------------
-- The bank: one set of buttons for every tab
---------------------------------------------------------------------------
local before = Item.Count()
T.banker(true)
T.check(BW.IsShown(), "the bank opens")
local first = BW.Button(6, 1)
T.eq(Item.Count() - before, 98, "98 buttons for the first tab")
for i = 2, #Bank.GetViews() do Bank.ShowView(i) end
Bank.ShowView(1)
T.eq(#Bank.GetViews(), 4, "four tabs")
T.eq(Item.Count() - before, 98, "every tab visited: still 98 buttons")
Bank.ShowView(2)
T.eq(BW.Button(7, 1), first, "the next tab uses the same buttons")
T.eq(first:GetParent():GetID(), 7, "moved under that tab")
T.eq(first:GetID(), 1, "slot 1")
T.eq(BW.Button(6, 1), nil, "the tab before has none now")
T.eq(P[first].count.text, "4", "drawn with this tab's item")
Bank.ShowView(3)
T.eq(BW.slots, 60, "a smaller tab")
T.eq(BW.Button(8, 61), nil, "no slot 61")
local shown, spare = 0, 0
for b, p in pairs(P) do
    if not p.deposit then
        if b:IsShown() then shown = shown + 1 else spare = spare + 1 end
    end
end
T.eq(shown, 60, "60 buttons show")
T.eq(spare, 38, "the rest hide until a larger tab")
-- Bag events for a tab not in view redraw nothing; for the tab in view,
-- only it, after the bank's short wait.
reset()
T.world.bags[6][1].stackCount = 1
T.bagUpdate(6)
T.nextFrame()
T.advance(Bank.THROTTLE)
T.eq(total(), 0, "a tab not in view: nothing redrawn")
T.world.bags[8][1].stackCount = 9
T.bagUpdate(8)
T.nextFrame()
T.advance(Bank.THROTTLE)
T.eq(drawn[8], 60, "the tab in view: its slots")
T.eq(total(), 60, "only those")
T.eq(P[BW.Button(8, 1)].count.text, "9", "drawn")
-- A tab picked in combat: the shared buttons stay where they are (no
-- layout in combat), and the tab says so.
T.enterCombat()
local parentBefore = BW.Button(8, 1):GetParent()
Bank.ShowView(1)
T.eq(BW.Button(8, 1) and BW.Button(8, 1):GetParent(), parentBefore, "no button moved in combat")
T.check(not BW.BagFrame(8):IsShown(), "the other tab hidden")
T.check((T.world.printed[#T.world.printed] or ""):find("shows its items when combat ends", 1, true), "says so")
T.leaveCombat()
T.eq(BW.Button(6, 1), first, "moved when combat ends")
T.eq(P[first].count.text, "", "and drawn (one Copper Ore)")
T.eq(#T.world.secureCalls, 0, "no protected calls in combat")
T.banker(false)

---------------------------------------------------------------------------
-- Deposit catchers: none until "Fathom's alone" hides the game's bank,
-- and then made out of combat only (SetPassThroughButtons is restricted)
---------------------------------------------------------------------------
local function countCatchers()
    local n = 0
    for _, p in pairs(P) do if p.catch then n = n + 1 end end
    return n
end
T.eq(countCatchers(), 0, "no catchers with the bank on both (the default)")
T.check(not Deposit.watcher:IsEventRegistered("MODIFIER_STATE_CHANGED"), "and no modifier key event")
local bagSlots = 0
for _, p in pairs(P) do
    if p.deposit then bagSlots = bagSlots + 1 end
end
-- Picked in combat: nothing is made until combat ends (the game's bank is
-- hidden then too).
T.enterCombat()
ns.SetBankWhich("fathom")
T.eq(countCatchers(), 0, "picked in combat: none made in combat")
T.check(not Deposit.Made(), "(not marked made)")
T.eq(#T.world.secureCalls, 0, "no restricted calls in combat")
T.leaveCombat()
T.eq(countCatchers(), bagSlots, "made when combat ends: one per bag window slot")
local anyShown = false
for _, p in pairs(P) do if p.catch and p.catch:IsShown() then anyShown = true end end
T.check(not anyShown, "hidden away from a banker")
-- The first banker, in combat: they exist already, and only show.
T.enterCombat()
T.banker(true)
T.check(Deposit.active and Deposit.Shown(), "catchers shown at the banker in combat")
T.check(P[W.Button(0, 1)].catch:IsShown(), "over the bag slots")
T.eq(#T.world.secureCalls, 0, "no restricted calls in combat")
T.leaveCombat()
-- A bag that grows while they are in use: its new slots get one.
T.world.bags[3] = bag(4)
T.bagUpdate(3)
T.nextFrame()
T.check(W.Button(3, 4) and P[W.Button(3, 4)].catch ~= nil, "a new slot gets its catcher")
T.check(Deposit.watcher:IsEventRegistered("MODIFIER_STATE_CHANGED"), "modifier keys followed at the banker")
T.banker(false)
T.check(not Deposit.watcher:IsEventRegistered("MODIFIER_STATE_CHANGED"), "and not after")

T.done("bags_redraw")
