-- Bags (roadmap 3.8): the bank window, sorting and categories, on a 12.x
-- client with bank tabs and the warband bank, and on an older client with
-- the bank bags (-1 and 6 to 11) and no sorting or C_Bank.
local T = dofile("tests/lib/wow.lua")

local game
local function gameWorld()
    game = { open = false }
    _G.GameTooltip = T.newObject("GameTooltip", "GameTooltip")
    _G.MerchantFrame = T.newObject("Frame", "MerchantFrame", UIParent)
    _G.BankFrame = T.newObject("Frame", "BankFrame", UIParent)
    _G.ContainerFrameCombinedBags = T.newObject("Frame", "ContainerFrameCombinedBags", UIParent)
    for i = 1, 13 do T.newObject("Frame", "ContainerFrame" .. i, UIParent) end
    _G.OpenBackpack = function() end
    _G.CloseBackpack = function() end
    _G.OpenBag = function() end
    _G.CloseBag = function() end
    _G.OpenAllBags = function(frame)
        if game.open then return end
        game.opener = frame
        game.open = true
    end
    _G.CloseAllBags = function(frame)
        if frame and frame ~= game.opener then return end
        game.opener = nil
        game.open = false
    end
    _G.ToggleAllBags = function()
        if game.open then CloseAllBags() else game.open = true end
    end
    _G.ToggleBackpack = function() end
    _G.ToggleBag = function() end
end

local function item(id, name, quality, extra)
    local it = { itemID = id, name = name, quality = quality, stackCount = 1, icon = 1000 + id, sellPrice = 0 }
    for k, v in pairs(extra or {}) do it[k == "count" and "stackCount" or k] = v end
    return it
end
local function bag(size, items)
    items = items or {}
    items.size = size
    return items
end

-- Classes (Enum.ItemClass): 0 consumable, 2 weapon, 4 armour, 7 trade goods,
-- 12 quest, 15 miscellaneous.
local function bagsWorld()
    T.world.bags = {
        [0] = bag(16, {
            [1] = item(6948, "Hearthstone", 1, { classID = 15 }),
            [2] = item(2589, "Linen Cloth", 1, { count = 20, classID = 7 }),
            [3] = item(3300, "Broken Fang", 0, { count = 3, sellPrice = 5, classID = 15 }),
            [4] = item(2488, "Gladius", 2, { level = 25, classID = 2, equipLoc = "INVTYPE_WEAPON" }),
            [5] = item(118, "Minor Healing Potion", 1, { count = 5, classID = 0 }),
        }),
        [1] = bag(10, {
            [1] = item(5000, "New Ring", 3, { new = true, level = 30, classID = 4, equipLoc = "INVTYPE_FINGER" }),
            [2] = item(5100, "Wolf Pelt", 1, { classID = 12, quest = true }),
        }),
        [2] = { size = 0 }, [3] = { size = 0 }, [4] = { size = 0 },
        [5] = bag(8),
        -- Bank tabs: two character tabs bought (6, 7), one warband tab (12).
        [6] = bag(98, {
            [1] = item(7001, "Copper Ore", 1, { count = 12, classID = 7 }),
            [2] = item(7002, "Old Helm", 2, { classID = 4, equipLoc = "INVTYPE_HEAD", level = 20 }),
        }),
        [7] = bag(98, { [1] = item(7003, "Silk Cloth", 1, { count = 4, classID = 7 }) }),
        [8] = { size = 0 }, [9] = { size = 0 }, [10] = { size = 0 }, [11] = { size = 0 },
        [12] = bag(98, { [1] = item(7004, "Heirloom Sword", 7, { classID = 2, equipLoc = "INVTYPE_WEAPON" }) }),
        [13] = { size = 0 },
    }
    T.world.bankTabNames[6] = "Gear"
end

local function setup(opts)
    T.reset()
    gameWorld()
    bagsWorld()
    if opts and opts.before then opts.before() end
    _G.Settings = {
        RegisterCanvasLayoutCategory = function(frame, name) return { frame = frame, name = name } end,
        RegisterAddOnCategory = function() end,
    }
    T.addon("Fettle_Options")
    T.addon("Fettle_Bags")
    local F = T.loadAddon("Fettle", { modulesOn = true })
    T.login()
    return F, T.world.addons.Fettle_Bags.ns
end

-- A button (Kit.button) anywhere under frame with these words on it.
local function findButton(frame, words)
    for _, child in ipairs(frame.children) do
        if child.label and child.label.text == words then return child end
        local found = findButton(child, words)
        if found then return found end
    end
end
local function entry(F, label)
    for _, e in ipairs(F.settingsPages.Bags.options) do
        if e.label == label then return e end
    end
end
local function printed() return T.world.printed[#T.world.printed] or "" end

local F, ns = setup()
local W, BW, Bank = ns.Window, ns.BankWindow, ns.Bank
local db = ns.host:GetDB()
local BAG_SLOTS = 16 + 10 + 8

---------------------------------------------------------------------------
-- Buttons are not made until needed
---------------------------------------------------------------------------
T.eq(BW.Frame(), nil, "no bank window before the bank first opens")
T.eq(ns.Item.Count(), BAG_SLOTS, "only the bag window's buttons made at login")
T.eq(ns.BankWhich(), "fettle", "Fettle's bank by default")
local hiddenParent = BankFrame:GetParent()
T.check(hiddenParent ~= UIParent and not hiddenParent:IsShown(), "the game's bank is hidden at load")
T.check(ContainerFrameCombinedBags:GetParent() == hiddenParent, "under the same hidden frame as the bags")

---------------------------------------------------------------------------
-- The bank opens and closes with the banker
---------------------------------------------------------------------------
T.banker(true)
local bwin = BW.Frame()
T.check(bwin ~= nil and bwin:IsShown(), "the bank window opens with the banker")
T.check(Bank.atBanker, "at the banker")
T.check(W.IsShown(), "and the bags with it")
local views = Bank.GetViews()
T.eq(#views, 3, "two character tabs and one warband tab")
T.eq(views[1].label, "Gear", "a tab's own name")
T.eq(views[2].label, "Tab 2", "a tab without a name")
T.eq(views[3].label, "Warband tab 1", "the warband tab")
T.eq(BW.slots, 98, "one tab at a time")
T.eq(ns.Item.Count(), BAG_SLOTS + 98, "only the tab you look at gets buttons")
T.eq(BW.Button(7, 1), nil, "not the other tabs")
local b = BW.Button(6, 1)
T.eq(b.template, "ContainerFrameItemButtonTemplate", "the game's container item button")
T.eq(b:GetID(), 1, "button ID is the slot")
T.eq(b:GetParent():GetID(), 6, "parent ID is the bank tab")
local MOCK = { kind = 1, name = 1, parent = 1, shown = 1, scripts = 1, events = 1, attributes = 1, points = 1,
    children = 1, alpha = 1, width = 1, height = 1, hooks = 1, secretAspects = 1, template = 1, id = 1, level = 1 }
local extra = {}
for k in pairs(b) do if not MOCK[k] then extra[#extra + 1] = tostring(k) end end
T.eq(table.concat(extra, ","), "", "no fields written on the bank's item buttons (right-click is the template's)")
local P = ns.Item.parts
T.eq(P[BW.Button(6, 1)].count.text, "12", "bank items drawn")
T.eq(P[BW.Button(6, 2)].level.text, "20", "with item level")
local x, y = BW.Button(6, 15).points[1][4], BW.Button(6, 15).points[1][5]
T.check(x == 0 and y == -41, "14 slots per row: slot 15 starts row 2")
T.eq(bwin.width, 14 * 37 + 13 * 4 + 20, "as wide as fourteen slots")
for _, words in ipairs({ "Gear", "Tab 2", "Warband tab 1" }) do
    T.check(findButton(bwin, words) and findButton(bwin, words):IsShown(), "a button for tab " .. words)
end
T.eq(bwin.points[1][4], 40, "at the top left")
-- The banker closes: the bank and the bags it opened close.
T.banker(false)
T.check(not bwin:IsShown(), "the bank closes with the banker")
T.check(not Bank.atBanker, "not at the banker")
T.check(not W.IsShown(), "and the bags it opened")
-- Bags you opened yourself stay open.
T.advance(0.1)
ToggleAllBags()
T.check(W.IsShown(), "bags open")
T.banker(true)
T.banker(false)
T.check(W.IsShown(), "bags you opened stay open when the banker closes")
W.SetShown(false)
-- Closing the bank window yourself ends the talk with the banker.
T.banker(true)
bwin.close:Click()
T.check(not T.world.bankOpen, "closing the window ends the banker talk")
T.check(not Bank.atBanker and not W.IsShown(), "and the bags close with it")
-- Opening twice (both events for one banker) builds nothing twice.
T.banker(true)
local made = ns.Item.Count()
T.fire("BANKFRAME_OPENED")
T.fire("PLAYER_INTERACTION_MANAGER_FRAME_SHOW", 8)
T.eq(ns.Item.Count(), made, "the second event changes nothing")
-- A merchant's interaction events are not the bank's.
T.fire("PLAYER_INTERACTION_MANAGER_FRAME_HIDE", 5)
T.check(bwin:IsShown(), "a merchant closing leaves the bank open")
-- The warband banker (12.x) opens it too.
T.banker(false)
T.world.bankOpen = true
T.fire("PLAYER_INTERACTION_MANAGER_FRAME_SHOW", 68)
T.check(bwin:IsShown(), "the warband banker opens it")
T.fire("PLAYER_INTERACTION_MANAGER_FRAME_HIDE", 68)
T.check(not bwin:IsShown(), "and closes it")
T.world.bankOpen = false

---------------------------------------------------------------------------
-- Tabs, deposits, events
---------------------------------------------------------------------------
T.banker(true)
local deposit = findButton(bwin, "Deposit reagents")
T.check(deposit and deposit:IsShown(), "Deposit reagents on a character tab")
deposit:Click()
T.eq(table.concat(T.world.deposits, ","), "0", "deposits into the character bank")
findButton(bwin, "Warband tab 1"):Click()
T.eq(select(2, Bank.Current()), 3, "the warband tab picked")
T.check(BW.Button(12, 1) ~= nil, "its buttons made when first looked at")
T.check(not BW.BagFrame(6):IsShown(), "the other tab's slots hidden")
T.eq(BW.slots, 98, "one tab")
T.eq(deposit.label.text, "Deposit warbound items", "the warband tab deposits warbound items")
deposit:Click()
T.eq(table.concat(T.world.deposits, ","), "0,2", "into the warband bank")
T.enterCombat()
T.check(not Bank.Deposit(), "no deposit in combat")
T.check(printed():find("You can't move items into the bank in combat.", 1, true), "says why: " .. printed())
T.eq(#T.world.deposits, 2, "nothing deposited")
T.leaveCombat()
findButton(bwin, "Gear"):Click()
T.check(BW.BagFrame(6):IsShown() and not BW.BagFrame(12):IsShown(), "back on the first tab")
-- Items moving in the bank redraw it (BAG_UPDATE_DELAYED).
T.world.bags[6][1].stackCount = 13
T.fire("BAG_UPDATE_DELAYED")
T.eq(P[BW.Button(6, 1)].count.text, "13", "a bank item redraws")
-- Slot events come in bursts: one redraw.
local realRefresh, redraws = BW.Refresh, 0
BW.Refresh = function(...) redraws = redraws + 1 return realRefresh(...) end
for _ = 1, 5 do T.fire("PLAYERBANKSLOTS_CHANGED", 3) end
T.eq(redraws, 0, "not straight away")
T.advance(Bank.THROTTLE)
T.eq(redraws, 1, "once for a burst of five")
BW.Refresh = realRefresh
-- A new tab bought shows up.
T.world.bags[8] = bag(98)
T.fire("BANK_TABS_CHANGED")
T.advance(Bank.THROTTLE)
T.eq(#Bank.GetViews(), 4, "a new tab")
T.check(findButton(bwin, "Tab 3") ~= nil, "with its own button")
T.eq(Bank.Current().label, "Gear", "still on the tab you looked at")
-- An item lock in the bank redraws its slot.
T.world.bags[6][2].locked = true
T.fire("ITEM_LOCK_CHANGED", 6, 2)
T.check(P[BW.Button(6, 2)].icon.desaturated, "a lock redraws the bank slot")
T.world.bags[6][2].locked = nil
-- Search in the bank window.
T.eq(BW.SetSearch("ore"), 1, "search finds bank items")
BW.SetSearch("")
-- Bank events while away from the bank do nothing.
T.banker(false)
T.world.bags[6][1].stackCount = 1
T.fire("BAG_UPDATE_DELAYED")
T.eq(P[BW.Button(6, 1)].count.text, "13", "not redrawn away from the bank")
T.check(BW.IsDirty(), "but redrawn on the next open")
T.banker(true)
T.eq(P[BW.Button(6, 1)].count.text, "", "redrawn on open")
T.banker(false)

---------------------------------------------------------------------------
-- The four choices for the bank
---------------------------------------------------------------------------
local bankEntry = entry(F, "Bank shown")
T.check(bankEntry ~= nil and bankEntry.type == "dropdown", "a Bank shown choice")
T.eq(bankEntry.choices, F.Which.CHOICES, "the four choices every frame has")
T.check(bankEntry.tip:find("With Neither, talking to a banker opens nothing.", 1, true), "the tip says what Neither does")
T.check(entry(F, "Bags shown") ~= bankEntry, "apart from the bags' choice")
-- The game's.
local before = #T.world.printed
bankEntry.set("game")
T.eq(ns.BankWhich(), "game", "the game's bank")
T.eq(BankFrame:GetParent(), UIParent, "the game's bank back at once")
T.eq(#T.world.printed, before, "no reload note")
T.check(ContainerFrameCombinedBags:GetParent() ~= UIParent, "the bags' choice untouched")
T.banker(true)
T.check(not bwin:IsShown(), "Fettle's bank stays shut")
T.check(not W.IsShown(), "and doesn't open the bags (the game's bank does)")
-- Switching at the banker opens Fettle's at once.
bankEntry.set("fettle")
T.check(bwin:IsShown(), "picked at the banker: opens at once")
T.check(BankFrame:GetParent() ~= UIParent, "and the game's hides")
bankEntry.set("game")
T.check(not bwin:IsShown(), "the game's again: Fettle's closes")
T.check(T.world.bankOpen, "without ending the banker talk")
T.banker(false)
-- Both.
bankEntry.set("both")
T.eq(BankFrame:GetParent(), UIParent, "both: the game's shows")
T.banker(true)
T.check(bwin:IsShown(), "and Fettle's")
T.eq(bwin.points[1][4], Bank.BESIDE_GAME, "Fettle's starts clear of the game's")
T.check(not W.IsShown(), "the game's bank opens the bags itself")
T.banker(false)
-- Neither.
bankEntry.set("none")
T.check(BankFrame:GetParent() ~= UIParent, "neither: the game's hidden")
T.banker(true)
T.check(not bwin:IsShown(), "and Fettle's never opens")
T.banker(false)
-- In combat the game's bank waits to be hidden.
bankEntry.set("game")
T.enterCombat()
bankEntry.set("fettle")
T.eq(BankFrame:GetParent(), UIParent, "not moved in combat")
T.leaveCombat()
T.check(BankFrame:GetParent() ~= UIParent, "hidden when combat ends")
T.eq(ns.BankWhich(), "fettle", "Fettle's again")
-- A new slots-per-row applies on the next open.
db.bankColumns = 7
F.settingsPages.Bags.onChange(ns.host, "bankColumns", 7)
T.banker(true)
x, y = BW.Button(6, 8).points[1][4], BW.Button(6, 8).points[1][5]
T.check(x == 0 and y == -41, "seven per row")
T.banker(false)
db.bankColumns = 14
F.settingsPages.Bags.onChange(ns.host, "bankColumns", 14)
-- Position: dragged and kept, apart from the bags.
T.banker(true)
bwin.points = { { "TOPLEFT", UIParent, "TOPLEFT", 200, -70 } }
bwin.scripts.OnDragStop(bwin)
T.eq(db.bankPoint[3], 200, "bank position saved")
T.eq(db.point, nil, "the bags' position untouched")
BW.ResetPosition()
T.eq(db.bankPoint, nil, "reset")
T.banker(false)

---------------------------------------------------------------------------
-- Sorting
---------------------------------------------------------------------------
W.SetShown(true)
local wwin = W.Frame()
local sortBags = W.SortButton()
T.check(sortBags and sortBags:IsShown(), "a Sort button on the bag window")
T.eq(sortBags.label.text, "Sort", "named Sort")
sortBags:Click()
T.eq(table.concat(T.world.sorted, ","), "bags", "sorts the bags with the game's sort")
T.enterCombat()
sortBags:Click()
T.eq(table.concat(T.world.sorted, ","), "bags", "refused in combat")
T.check(printed():find("You can't sort your items in combat. Try again when combat ends.", 1, true), "says why: " .. printed())
T.banker(true)
BW.SortButton():Click()
T.eq(#T.world.sorted, 1, "the bank isn't sorted in combat either")
T.leaveCombat()
BW.SortButton():Click()
T.eq(T.world.sorted[2], "bank", "the character bank sorts with SortBankBags")
for i, view in ipairs(Bank.GetViews()) do if view.kind == "account" then Bank.ShowView(i) end end
BW.SortButton():Click()
T.eq(T.world.sorted[3], "account", "the warband bank with SortAccountBankBags")
Bank.ShowView(1)
T.banker(false)
W.SetShown(false)
-- Sort direction: the game's own setting.
local rtl = entry(F, "Sort from right to left")
T.check(rtl ~= nil, "a sort direction setting")
T.eq(rtl.get(), false, "reads the game's setting")
rtl.set(true)
T.eq(T.world.sortRightToLeft, true, "and writes it")
rtl.set(false)
-- A client without the sort: no button.
local realSort = C_Container.SortBags
C_Container.SortBags = nil
W.SetShown(true)
T.check(not sortBags:IsShown(), "no Sort button when the client can't sort")
T.check(not ns.Sort.Bags(), "and nothing to call")
T.check(printed():find("This game client can't sort these items.", 1, true), "says so")
W.SetShown(false)
C_Container.SortBags = realSort

---------------------------------------------------------------------------
-- Categories
---------------------------------------------------------------------------
T.eq(db.categories, false, "categories off by default")
W.SetShown(true)
T.eq(#W.Headings(), 0, "no headings when off")
local function catEntry() return entry(F, "Group items by kind") end
T.check(catEntry() ~= nil, "a categories setting")
T.world.bags[1][1].new = true
db.categories = true
F.settingsPages.Bags.onChange(ns.host, "categories", true)
T.eq(table.concat(W.Headings(), ","), "New,Junk,Quest,Equipment,Consumables,Trade goods,Other,Empty slots",
    "a heading per group in use, in order")
local C = ns.Category
T.eq(C.Of(1, 1), "new", "a new item")
T.eq(C.Of(0, 3), "junk", "grey is junk")
T.eq(C.Of(1, 2), "quest", "a quest item")
T.eq(C.Of(0, 4), "equipment", "a weapon")
T.eq(C.Of(0, 5), "consumable", "a potion")
T.eq(C.Of(0, 2), "trade", "cloth")
T.eq(C.Of(0, 1), "other", "the hearthstone")
T.eq(C.Of(0, 9), "empty", "an empty slot")
-- Placement: each group under its heading, rows of ten.
local H = 18 + 4 -- a heading's height at the normal text size
local function at(bagID, slot) local p = W.Button(bagID, slot).points[1] return p[4], p[5] end
x, y = at(1, 1)
T.check(x == 0 and y == -H, "the new item first, under its heading: " .. x .. "," .. y)
x, y = at(0, 3)
T.check(x == 0 and y == -(2 * H + 41), "junk next: " .. x .. "," .. y)
x, y = at(0, 2)
T.check(x == 0 and y == -(6 * H + 5 * 41), "trade goods sixth: " .. x .. "," .. y)
x, y = at(0, 6)
T.check(x == 0 and y == -(8 * H + 7 * 41), "the first empty slot last: " .. x .. "," .. y)
x, y = at(0, 7)
T.check(x == 41 and y == -(8 * H + 7 * 41), "the empty slots in a row")
T.eq(W.slots, BAG_SLOTS, "every slot still there")
-- An item that changes group moves (out of combat).
T.world.bags[0][6] = item(2592, "Wool Cloth", 1, { classID = 7 })
T.fire("BAG_UPDATE_DELAYED")
x, y = at(0, 6)
T.check(x == 41 and y == -(6 * H + 5 * 41), "a new stack of cloth moves to trade goods: " .. x .. "," .. y)
-- In combat it waits; the slot is drawn where it is.
T.enterCombat()
T.world.bags[0][7] = item(118, "Minor Healing Potion", 1, { count = 2, classID = 0 })
T.fire("BAG_UPDATE_DELAYED")
local cx, cy = at(0, 7)
T.check(cx == 0 and cy == -(8 * H + 7 * 41), "not moved in combat")
T.eq(P[W.Button(0, 7)].count.text, "2", "but drawn")
T.eq(#T.world.secureCalls, 0, "no protected calls in combat")
T.leaveCombat()
cx, cy = at(0, 7)
T.check(cx == 41 and cy == -(5 * H + 4 * 41), "moved to consumables when combat ends: " .. cx .. "," .. cy)
-- Closing clears "new": the new group goes on the next open.
W.SetShown(false)
W.SetShown(true)
T.check(W.Headings()[1] ~= "New", "no New heading once the bags were closed")
T.eq(C.Of(1, 1), "equipment", "the ring is equipment now")
-- Secret item data: never compared; such items count as Other.
T.world.bagsSecret = true
local ok, err = pcall(W.Layout)
T.check(ok, "secret item data lays out: " .. tostring(err))
local heads = table.concat(W.Headings(), ",")
T.eq(heads, "Other,Empty slots", "every secret item under Other: " .. heads)
T.eq(C.Of(0, 3), "other", "a secret grey item is not junk")
T.world.bagsSecret = false
T.eq(C.Of(0, 3, { quality = T.Secret.new(0), itemID = 3300 }), "other", "a secret quality is never junk")
T.eq(C.Of(0, 3, { quality = 1, itemID = T.Secret.new(3300) }), "other", "a secret item ID is Other")
T.eq(C.Of(0, 3, { quality = 0, itemID = 3300 }), "junk", "and readable junk is junk")
-- Larger text: the headings grow and the window with them.
W.Layout()
local h0 = wwin.height
local realScale = F.Kit.textScale
F.Kit.textScale = function() return 1.3 end
F.bus.Fire("SIZES_CHANGED", 1)
T.check(wwin.height > h0, ("taller with larger text (%d to %d)"):format(h0, wwin.height))
local _, y2 = at(1, 1)
T.check(y2 < -H, "slots start below a taller heading")
F.Kit.textScale = realScale
F.bus.Fire("SIZES_CHANGED", 1)
T.eq(wwin.height, h0, "and back")
-- Off again: the plain grid.
db.categories = false
F.settingsPages.Bags.onChange(ns.host, "categories", false)
T.eq(#W.Headings(), 0, "headings gone")
x, y = at(0, 1)
T.check(x == 0 and y == 0, "backpack slot 1 top left again")
W.SetShown(false)

---------------------------------------------------------------------------
-- Text size in the bank window
---------------------------------------------------------------------------
T.banker(true)
local bh = bwin.height
F.Kit.textScale = function() return 1.3 end
F.bus.Fire("SIZES_CHANGED", 1)
T.check(bwin.height > bh, ("the bank window grows with the text (%d to %d)"):format(bh, bwin.height))
F.Kit.textScale = realScale
F.bus.Fire("SIZES_CHANGED", 1)
T.eq(bwin.height, bh, "and back")
T.banker(false)

---------------------------------------------------------------------------
-- The settings page
---------------------------------------------------------------------------
local function findText(frame, words)
    for _, child in ipairs(frame.children) do
        if child.text == words then return child end
        local found = findText(child, words)
        if found then return found end
    end
end
C_AddOns.LoadAddOn("Fettle_Options")
F.OpenOptions("Bags")
local optionsWin = _G.FettleOptionsWindow
for _, words in ipairs({ "Bank", "Sorting", "Categories", "Bank shown", "Bank slots per row", "Group items by kind",
    "Sort from right to left" }) do
    T.check(findText(optionsWin, words) ~= nil, "settings show: " .. words)
end
optionsWin:Hide()

---------------------------------------------------------------------------
-- The bank opened in combat: its slots come when combat ends
---------------------------------------------------------------------------
F, ns = setup()
BW, Bank = ns.BankWindow, ns.Bank
T.enterCombat()
T.banker(true)
T.check(BW.IsShown(), "the bank window opens in combat")
T.eq(BW.Button(6, 1), nil, "its buttons wait")
T.eq(#T.world.secureCalls, 0, "no protected calls in combat")
T.leaveCombat()
T.check(BW.Button(6, 1) ~= nil and BW.Button(6, 1):IsShown(), "made when combat ends")
T.banker(false)

---------------------------------------------------------------------------
-- No unused tabs, no warband bank, no tabs bought yet
---------------------------------------------------------------------------
F, ns = setup({ before = function()
    T.world.bankUnusable[2] = true
    T.world.bags[7], T.world.bags[12] = { size = 0 }, { size = 0 }
end })
T.banker(true)
T.eq(#ns.Bank.GetViews(), 1, "one tab, no warband bank")
T.check(findButton(ns.BankWindow.Frame(), "Gear") == nil or not findButton(ns.BankWindow.Frame(), "Gear"):IsShown(),
    "no tab row for one tab")
T.banker(false)
T.world.bags[6] = { size = 0 }
T.banker(true)
T.eq(#ns.Bank.GetViews(), 0, "no tabs bought")
local note = findText(ns.BankWindow.Frame(), "You have no bank tabs yet. To buy one, pick the game's bank under Bags in /fettle.")
T.check(note and note:IsShown(), "the window says how to buy one")
T.banker(false)

---------------------------------------------------------------------------
-- Another bag addon: the bank is left to it
---------------------------------------------------------------------------
F, ns = setup({ before = function()
    T.world.addons.Bagnon = {}
    T.world.loaded.Bagnon = true
end })
T.eq(BankFrame:GetParent(), UIParent, "the game's bank left alone")
T.banker(true)
T.check(not ns.BankWindow.IsShown(), "Fettle's bank doesn't open")
T.eq(ns.BankWindow.Frame(), nil, "nor is it made")
T.banker(false)

---------------------------------------------------------------------------
-- The game's bank picked: nothing is made at the banker
---------------------------------------------------------------------------
F, ns = setup({ before = function()
    T.world.sv.FettleDB = { global = { Bags = { bank = { enabled = false, hideGame = false } } } }
end })
T.eq(ns.BankWhich(), "game", "the game's bank")
T.banker(true)
T.eq(ns.BankWindow.Frame(), nil, "no bank window made")
T.eq(ns.Item.Count(), BAG_SLOTS, "no bank buttons made")
T.banker(false)

---------------------------------------------------------------------------
-- An older client: bank bags -1 and 6 to 11, no sorting, no C_Bank
---------------------------------------------------------------------------
local function classic()
    for i = 1, 6 do Enum.BagIndex["CharacterBankTab_" .. i] = nil end
    for i = 1, 5 do Enum.BagIndex["AccountBankTab_" .. i] = nil end
    Enum.BagIndex.Bank = -1
    rawset(Enum, "BankType", nil)
    rawset(Enum, "PlayerInteractionType", nil)
    _G.NUM_BANKBAGSLOTS = 6
    _G.C_Bank = nil
    _G.CloseBankFrame = function() if T.world.bankOpen then T.banker(false) end end
    C_Container.SortBags, C_Container.SortBankBags, C_Container.SortAccountBankBags = nil, nil, nil
    C_Container.GetSortBagsRightToLeft, C_Container.SetSortBagsRightToLeft = nil, nil
    C_Container.GetContainerItemQuestInfo = nil
    T.world.bags[-1] = bag(24, { [1] = item(7001, "Copper Ore", 1, { count = 12, classID = 7 }) })
    T.world.bags[6] = bag(10, { [1] = item(7003, "Silk Cloth", 1, { count = 4, classID = 7 }) })
    T.world.bags[7] = { size = 0 }
    T.world.bags[12] = nil
end
F, ns = setup({ before = classic })
BW, Bank = ns.BankWindow, ns.Bank
T.check(not Bank.IsModern(), "no bank tabs on this client")
T.banker(true)
bwin = BW.Frame()
T.check(bwin and bwin:IsShown(), "the bank opens on BANKFRAME_OPENED")
local v = Bank.GetViews()
T.eq(#v, 1, "one view")
T.eq(table.concat(v[1].bags, ","), "-1,6,7,8,9,10,11", "the bank and bank bags 6 to 11")
T.eq(BW.slots, 24 + 10, "every bank slot in one grid")
T.eq(BW.Button(-1, 1):GetParent():GetID(), -1, "parent ID is the bank (-1)")
T.eq(BW.Button(6, 1):GetParent():GetID(), 6, "and a bank bag")
x, y = BW.Button(6, 1).points[1][4], BW.Button(6, 1).points[1][5]
T.check(x == 10 * 41 and y == -41, "bank bags follow the bank: " .. x .. "," .. y)
T.check(not BW.SortButton():IsShown(), "no Sort button without the sort")
T.check(not ns.Window.SortButton():IsShown(), "nor on the bag window")
T.check(findButton(bwin, "Deposit reagents") == nil or not findButton(bwin, "Deposit reagents"):IsShown(), "no deposit button")
T.check(not Bank.Deposit(), "nothing to deposit")
T.eq(entry(F, "Sort from right to left"), nil, "no sort direction setting")
local pageText = {}
for _, e in ipairs(F.settingsPages.Bags.options) do if e.type == "text" then pageText[#pageText + 1] = e.text end end
T.check(table.concat(pageText, " "):find("This game client has no sorting", 1, true), "the page says there is no sorting")
-- Categories without the quest info call.
ns.host:GetDB().categories = true
ok, err = pcall(ns.Window.Layout)
T.check(ok, "categories without GetContainerItemQuestInfo: " .. tostring(err))
T.eq(ns.Category.Of(1, 2), "quest", "the quest class still makes it a quest item")
ns.host:GetDB().categories = false
-- Closing it ends the banker talk through the old CloseBankFrame.
bwin.close:Click()
T.check(not T.world.bankOpen and not Bank.atBanker, "closed with CloseBankFrame")
-- A bank bag bought while at the bank (PLAYERBANKBAGSLOTS_CHANGED).
T.banker(true)
T.world.bags[7] = bag(6)
T.fire("PLAYERBANKBAGSLOTS_CHANGED")
T.advance(Bank.THROTTLE)
T.eq(BW.slots, 24 + 10 + 6, "a new bank bag is laid out")
T.banker(false)

-- An older client with the reagent bank.
F, ns = setup({ before = function()
    classic()
    Enum.BagIndex.Reagentbank = -3
    T.world.bags[-3] = bag(98)
    _G.IsReagentBankUnlocked = function() return true end
    T.world.reagentDeposits = 0
    _G.DepositReagentBank = function() T.world.reagentDeposits = T.world.reagentDeposits + 1 end
end })
T.banker(true)
v = ns.Bank.GetViews()
T.eq(#v, 2, "the bank and the reagent bank")
T.eq(v[2].label, "Reagents", "named Reagents")
bwin = ns.BankWindow.Frame()
local dep = findButton(bwin, "Deposit reagents")
T.check(dep and dep:IsShown(), "Deposit reagents")
dep:Click()
T.eq(T.world.reagentDeposits, 1, "with the older DepositReagentBank")
T.enterCombat()
dep:Click()
T.eq(T.world.reagentDeposits, 1, "not in combat")
T.leaveCombat()
findButton(bwin, "Reagents"):Click()
T.eq(ns.BankWindow.slots, 98, "the reagent bank's slots")
T.eq(ns.BankWindow.Button(-3, 1):GetParent():GetID(), -3, "under its own parent")
T.banker(false)
_G.IsReagentBankUnlocked, _G.DepositReagentBank = nil, nil

T.done("bank")
