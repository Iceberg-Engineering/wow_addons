-- Bags (roadmap 3.8): the bank window, sorting and categories, on a 12.x
-- client with bank tabs and the warband bank, and on an older client with
-- the bank (-1) and the bank bag slots after the bags (NUM_BANKBAGSLOTS),
-- and no sorting or C_Bank, and on WoW Forever's bag-slot bank (tab 1 the
-- bank, tabs 2 to 9 its bag slots: the bag slots row and buying a slot).
local T = dofile("tests/lib/wow.lua")
dofile("tests/lib/staticpopup.lua")(T)
dofile("tests/lib/questinfo.lua")(T)
dofile("tests/lib/dialogs.lua")(T)
-- Every game frame this suite hides is checked against what its code calls
-- on its parent (tests/lib/parents.lua), before each reset and at the end.
T.auditHeld = true

local game
local function gameWorld()
    game = { open = false }
    _G.GameTooltip = T.newObject("GameTooltip", "GameTooltip")
    _G.MerchantFrame = T.newObject("Frame", "MerchantFrame", UIParent)
    T.gameBankFrame()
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
    T.addon("Fathom_Options")
    T.addon("Fathom_Bags")
    local F = T.loadAddon("Fathom", { modulesOn = true })
    T.login()
    return F, T.world.addons.Fathom_Bags.ns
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
T.eq(ns.BankWhich(), "both", "both banks by default (hiding the game's is not confirmed in game)")
T.eq(BankFrame:GetParent(), UIParent, "the game's bank not hidden by default")
ns.SetBankWhich("fathom")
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
T.eq(ns.BankSlots.Toggle(), nil, "a bank with tabs has no bank bag slots icon")
T.eq(ns.BankSlots.Row(), nil, "and no row of bank bag slots")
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
for k in pairs(b) do if not MOCK[k] and not T.containerItemOwn(b, k) then extra[#extra + 1] = tostring(k) end end
T.eq(table.concat(extra, ","), "", "no fields written on the bank's item buttons (right-click is the template's)")
local P = ns.Item.parts
T.eq(P[BW.Button(6, 1)].count.text, "12", "bank items drawn")
T.eq(T.containerItemGlows(BW.Button(6, 1)), "", "none of the game's glows on a bank slot")
T.eq(T.containerItemGlows(BW.Button(6, 98)), "", "nor on an empty one")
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
-- The second event finds the bank open already: it doesn't open again
-- what you closed since.
W.SetShown(false)
T.fire("BANKFRAME_OPENED")
T.check(not W.IsShown(), "bags closed at the bank stay closed on the second event")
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
local accent = { ns.host:Color("accent") }
local text = { ns.host:Color("text") }
local function lit(words)
    local c = findButton(bwin, words).label.textColor
    return c[1] == accent[1] and c[2] == accent[2] and c[3] == accent[3]
end
T.check(lit("Gear") and not lit("Warband tab 1"), "the picked tab is marked")
T.check(accent[1] ~= text[1] or accent[2] ~= text[2] or accent[3] ~= text[3], "(in a colour of its own)")
findButton(bwin, "Warband tab 1"):Click()
T.eq(select(2, Bank.Current()), 3, "the warband tab picked")
T.check(lit("Warband tab 1") and not lit("Gear"), "the mark follows the picked tab")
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
-- A tab picked in combat shows at once, with the buttons it has.
T.enterCombat()
findButton(bwin, "Tab 2"):Click()
T.check(lit("Tab 2"), "picked in combat: marked")
T.check(BW.BagFrame(6) and not BW.BagFrame(6):IsShown(), "the other tab hidden at once")
T.check(printed():find("This bank tab shows its items when combat ends.", 1, true), "a tab never seen says so: " .. printed())
T.eq(BW.Button(7, 1), nil, "its buttons wait for combat to end")
T.eq(#T.world.secureCalls, 0, "no protected calls in combat")
findButton(bwin, "Gear"):Click()
T.check(BW.BagFrame(6):IsShown(), "a tab seen before shows at once in combat")
findButton(bwin, "Tab 2"):Click()
T.leaveCombat()
T.check(BW.Button(7, 1) ~= nil and BW.Button(7, 1):IsShown(), "made when combat ends")
T.eq(P[BW.Button(7, 1)].count.text, "4", "and drawn")
findButton(bwin, "Gear"):Click()
-- Items moving in the bank redraw it (BAG_UPDATE_DELAYED), after a short
-- wait shared with the bank's own slot events: one redraw for both.
local realRefresh, redraws = BW.Refresh, 0
BW.Refresh = function(...) redraws = redraws + 1 return realRefresh(...) end
T.world.bags[6][1].stackCount = 13
T.fire("PLAYERBANKSLOTS_CHANGED", 1)
T.fire("BAG_UPDATE_DELAYED")
T.eq(redraws, 0, "not straight away")
T.advance(Bank.THROTTLE)
T.eq(P[BW.Button(6, 1)].count.text, "13", "a bank item redraws")
T.eq(redraws, 1, "once for the slot event and BAG_UPDATE_DELAYED together")
-- Slot events come in bursts: one redraw.
for _ = 1, 5 do T.fire("PLAYERBANKSLOTS_CHANGED", 3) end
T.eq(redraws, 1, "not straight away")
T.advance(Bank.THROTTLE)
T.eq(redraws, 2, "once for a burst of five")
BW.Refresh = realRefresh
-- A new tab bought shows up, before the warband tab you look at.
findButton(bwin, "Warband tab 1"):Click()
T.world.bags[8] = bag(98)
T.fire("BANK_TABS_CHANGED")
T.advance(Bank.THROTTLE)
T.eq(#Bank.GetViews(), 4, "a new tab")
T.check(findButton(bwin, "Tab 3") ~= nil, "with its own button")
T.eq(Bank.Current().label, "Warband tab 1", "still on the tab you looked at")
T.eq(select(2, Bank.Current()), 4, "now fourth")
T.check(lit("Warband tab 1") and not lit("Tab 3"), "and still marked")
findButton(bwin, "Gear"):Click()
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
T.check(not Bank.Deposit(), "no deposit away from the banker")
T.eq(#T.world.deposits, 2, "nothing deposited")
T.world.bags[6][1].stackCount = 1
T.bagUpdate(6)
T.nextFrame()
T.advance(Bank.THROTTLE)
T.eq(P[BW.Button(6, 1)].count.text, "13", "not redrawn away from the bank")
T.check(BW.IsDirty(), "but redrawn on the next open")
T.banker(true)
T.eq(P[BW.Button(6, 1)].count.text, "", "redrawn on open")
T.banker(false)

-- The game's hidden bank is never closed with the bags: its OnHide would
-- end the banker talk.
T.banker(true)
T.check(BankFrame:IsShown() and not BankFrame:IsVisible(), "the game's bank shown under the hidden frame")
T.eq(T.world.bankFrameShows, 0, "its OnShow never ran (nor opened the bags)")
ns.Hide.CloseHidden()
T.check(BankFrame:IsShown(), "closing the game's hidden bags leaves the bank")
W.SetShown(true)
W.Frame().close:Click()
T.check(BankFrame:IsShown(), "closing the bag window leaves the game's bank")
T.check(T.world.bankOpen and Bank.atBanker and bwin:IsShown(), "and the bank open")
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
T.check(not bwin:IsShown(), "Fathom's bank stays shut")
T.check(T.world.bankFrameShows == 1 and W.IsShown(), "the game's bank shows and opens the bags itself")
-- Switching at the banker opens Fathom's at once, but the game's bank,
-- showing, is left until the banker closes: hiding it would end the talk.
bankEntry.set("fathom")
T.check(bwin:IsShown(), "picked at the banker: opens at once")
T.eq(BankFrame:GetParent(), UIParent, "the game's bank not moved while it shows")
T.check(T.world.bankOpen and T.world.bankEndedByHide == 0, "so the banker talk goes on")
T.check(printed():find("The game's bank hides when you leave the banker.", 1, true), "says so: " .. printed())
T.check(Bank.IsHidePending(), "waiting")
-- The client's order: BANKFRAME_CLOSED, the interaction manager's hide,
-- then the game hides its bank. Fathom moves it only after that.
T.fire("BANKFRAME_CLOSED")
T.check(not Bank.atBanker, "the banker closed")
T.advance(0)
T.eq(BankFrame:GetParent(), UIParent, "the game's bank, still visible, not moved on BANKFRAME_CLOSED")
T.check(Bank.IsHidePending(), "still waiting")
T.fire("PLAYER_INTERACTION_MANAGER_FRAME_HIDE", 8)
T.advance(0)
T.eq(BankFrame:GetParent(), UIParent, "nor on the interaction manager's hide")
T.world.bankOpen = false
BankFrame:Hide()
T.eq(BankFrame:GetParent(), UIParent, "not inside the game's own hide either")
T.advance(0)
T.check(BankFrame:GetParent() ~= UIParent, "hidden on the next frame, once the game hid it")
T.eq(T.world.bankReparentedVisible, 0, "never moved while it was visible")
T.eq(T.world.bankEndedByHide, 0, "so its OnHide never ran from Fathom")
T.check(not Bank.IsHidePending(), "done")
T.banker(true)
bankEntry.set("game")
T.check(not bwin:IsShown(), "the game's again: Fathom's closes")
T.eq(BankFrame:GetParent(), UIParent, "the game's comes back at once")
T.check(T.world.bankOpen, "without ending the banker talk")
T.banker(false)
-- Both.
bankEntry.set("both")
T.eq(BankFrame:GetParent(), UIParent, "both: the game's shows")
T.banker(true)
T.check(bwin:IsShown(), "and Fathom's")
T.eq(bwin.points[1][4], Bank.BESIDE_GAME, "Fathom's starts clear of the game's")
T.check(W.IsShown(), "the bags open (by the game's bank)")
T.banker(false)
T.check(not W.IsShown(), "and close with it")
-- Neither.
bankEntry.set("none")
T.check(BankFrame:GetParent() ~= UIParent, "neither: the game's hidden")
T.banker(true)
T.check(not bwin:IsShown(), "and Fathom's never opens")
T.check(not W.IsShown(), "nor the bags")
T.banker(false)
-- In combat the game's bank waits to be hidden.
bankEntry.set("game")
T.enterCombat()
bankEntry.set("fathom")
T.eq(BankFrame:GetParent(), UIParent, "not moved in combat")
T.leaveCombat()
T.check(BankFrame:GetParent() ~= UIParent, "hidden when combat ends")
T.eq(ns.BankWhich(), "fathom", "Fathom's again")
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
-- A saved bank position that isn't one (R2.5) gives the default place.
T.banker(true)
local home = { bwin.points[1][1], bwin.points[1][4], bwin.points[1][5] }
T.banker(false)
for _, bad in ipairs({ { "NOWHERE", "TOPLEFT", 1, 2 }, { "TOPLEFT", "SIDEWAYS", 1, 2 }, { "TOPLEFT", "TOPLEFT", "x", 0 },
    { "TOPLEFT", "TOPLEFT", 0 / 0, 0 }, "TOPLEFT" }) do
    db.bankPoint = bad
    T.banker(true)
    T.check(bwin.points[1][1] == home[1] and bwin.points[1][4] == home[2] and bwin.points[1][5] == home[3],
        "a bad saved bank position gives the default place")
    T.banker(false)
end
db.bankPoint = { "TOPLEFT", "TOPLEFT", 200, -70, 1 }
T.banker(true)
T.eq(bwin.points[1][4], 200, "a good one is still used")
T.banker(false)
-- The whole saved shape, { point, relPoint, x, y, scale }, comes from a drag.
T.banker(true)
bwin.points = { { "BOTTOMLEFT", UIParent, "TOPRIGHT", 30, 40 } }
bwin.scripts.OnDragStop(bwin)
T.eq(db.bankPoint[1], "BOTTOMLEFT", "a drag saves the bank's point")
T.eq(db.bankPoint[2], "TOPRIGHT", "and the point it is anchored to")
T.eq(db.bankPoint[3], 30, "and x")
T.eq(db.bankPoint[4], 40, "and y")
T.eq(db.bankPoint[5], bwin:GetScale(), "and the window's scale")
T.banker(false)
-- A position saved before the scale was kept (four values) still loads.
db.bankPoint = { "TOPLEFT", "TOPLEFT", 200, -70 }
T.banker(true)
T.check(bwin.points[1][1] == "TOPLEFT" and bwin.points[1][4] == 200 and bwin.points[1][5] == -70,
    "an old four-value bank position still loads")
T.banker(false)
-- "Put the bank window back" clears it and puts the open window at its default place.
local putBackBank = entry(F, "Put the bank window back")
T.check(putBackBank and putBackBank.type == "button" and type(putBackBank.onClick) == "function",
    "the Bank settings have \"Put the bank window back\"")
if putBackBank then
    T.banker(true)
    T.eq(bwin.points[1][4], 200, "(moved off its default)")
    putBackBank.onClick()
    T.eq(db.bankPoint, nil, "clicking it clears the saved bank position")
    T.check(bwin.points[1][1] == home[1] and bwin.points[1][4] == home[2] and bwin.points[1][5] == home[3],
        "and the open bank window goes to its default place at once")
    T.banker(false)
end
db.bankPoint = nil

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
T.check(BW.SortButton().tip:find("character bank", 1, true), "the tip says which bank: " .. BW.SortButton().tip)
for i, view in ipairs(Bank.GetViews()) do if view.kind == "account" then Bank.ShowView(i) end end
BW.SortButton():Click()
T.eq(T.world.sorted[3], "account", "the warband bank with SortAccountBankBags")
T.check(BW.SortButton().tip:find("warband bank", 1, true), "the tip says which bank: " .. BW.SortButton().tip)
-- Newer clients sort a bank by its type.
C_Container.SortBank = function(t) T.world.sorted[#T.world.sorted + 1] = "sortbank:" .. t end
BW.SortButton():Click()
T.eq(T.world.sorted[4], "sortbank:2", "the warband bank with SortBank(Account)")
Bank.ShowView(1)
BW.SortButton():Click()
T.eq(T.world.sorted[5], "sortbank:0", "the character bank with SortBank(Character)")
C_Container.SortBank = nil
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
T.bagUpdate(0)
T.nextFrame()
x, y = at(0, 6)
T.check(x == 41 and y == -(6 * H + 5 * 41), "a new stack of cloth moves to trade goods: " .. x .. "," .. y)
-- In combat it waits; the slot is drawn where it is.
T.enterCombat()
T.world.bags[0][7] = item(118, "Minor Healing Potion", 1, { count = 2, classID = 0 })
T.bagUpdate(0)
T.nextFrame()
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
T.eq(C.FromInfo({ quality = T.Secret.new(0), itemID = 3300 }, 0, 3), "other", "a secret quality is never junk")
T.eq(C.FromInfo({ quality = 1, itemID = T.Secret.new(3300) }, 0, 3), "other", "a secret item ID is Other")
T.eq(C.FromInfo({ quality = 0, itemID = 3300 }, 0, 3), "junk", "and readable junk is junk")
T.eq(C.FromInfo(nil, 0, 3), "empty", "no info: an empty slot")
-- Lua can't make `secret == 0` fail, so the secrets lint covers the raw
-- comparisons: each of these changes to Category.lua is flagged.
do
    local h = io.popen("mktemp -d")
    local tmp = h:read("*l")
    h:close()
    os.execute("mkdir -p '" .. tmp .. "/Fathom_Bags'")
    local f = io.open("Fathom_Bags/Category.lua")
    local src = f:read("*a")
    f:close()
    local function lint(from, to)
        local mutated = src
        if from then
            local a, b = src:find(from, 1, true)
            assert(a, from)
            mutated = src:sub(1, a - 1) .. to .. src:sub(b + 1)
        end
        local file = tmp .. "/Fathom_Bags/Category.lua"
        local out = io.open(file, "w")
        out:write(mutated)
        out:close()
        local p = io.popen("lua5.1 tools/check_secrets.lua '" .. file .. "' 2>&1; echo \"exit=$?\"")
        local text = p:read("*a")
        p:close()
        return tonumber(text:match("exit=(%d+)")), text
    end
    T.eq((lint()), 0, "Category.lua passes the lint as it is")
    for _, m in ipairs({
        { "ns.plain(info.quality) == 0", "info.quality == 0", "quality" },
        { "ns.plain(quest.isQuestItem) == true", "quest.isQuestItem == true", "quest flag" },
        { "ns.plain(new) == true", "new == true", "new flag" },
        { "local plainClass = ns.plain(classID)", "local plainClass = BY_CLASS[classID] and classID", "item class" },
    }) do
        local code, text = lint(m[1], m[2])
        T.eq(code, 1, "the lint flags a raw " .. m[3] .. ": " .. text)
    end
    os.execute("rm -r '" .. tmp .. "'")
end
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
C_AddOns.LoadAddOn("Fathom_Options")
F.OpenOptions("Bags")
local optionsWin = _G.FathomOptionsWindow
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
-- A bank this character can't use, no tabs bought yet
---------------------------------------------------------------------------
F, ns = setup({ before = function()
    T.world.bankUnusable[2] = true
    T.world.bags[7] = { size = 0 }
end })
T.banker(true)
T.eq(#ns.Bank.GetViews(), 1, "the warband tab has slots, but the game says this character can't use it")
T.eq(ns.Bank.GetViews()[1].kind, "character", "only the character tab")
T.check(findButton(ns.BankWindow.Frame(), "Gear") == nil or not findButton(ns.BankWindow.Frame(), "Gear"):IsShown(),
    "no tab row for one tab")
T.banker(false)
T.world.bankUnusable[2], T.world.bankUnusable[0] = nil, true
T.banker(true)
local only = ns.Bank.GetViews()
T.check(#only == 1 and only[1].kind == "account", "the warband banker only: the warband tab alone")
T.banker(false)
T.world.bankUnusable[0] = nil
T.world.bags[6], T.world.bags[12] = { size = 0 }, { size = 0 }
T.banker(true)
T.eq(#ns.Bank.GetViews(), 0, "no tabs bought")
local bankWin = ns.BankWindow.Frame()
local note = findText(bankWin, "You have no bank tabs yet. Buy one in the game's bank, which shows next to this window unless you picked Fathom's bank alone under Bags in /fathom.")
T.check(note and note:IsShown(), "the window says how to buy one")
-- It fits at the largest text size: as wide as the window, the grid as
-- tall as the note.
ns.host:GetDB().bankColumns = 7 -- the narrowest window
F.Kit.textScale = function() return 1.3 end
F.Kit.Refont() -- (as a /reload with the new size does)
F.bus.Fire("SIZES_CHANGED", 1)
T.eq(note.width, bankWin.width - 20, "the note as wide as the window")
local gridH = ns.BankWindow.Grid().height
T.check(gridH >= note:GetStringHeight() + 8, ("the grid holds the note at 130%% (%d for %d)"):format(gridH, note:GetStringHeight()))
T.check(gridH > 37, "more than one row of slots tall: " .. gridH)
F.Kit.textScale = realScale
F.Kit.Refont()
F.bus.Fire("SIZES_CHANGED", 1)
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
T.check(not ns.BankWindow.IsShown(), "Fathom's bank doesn't open")
T.eq(ns.BankWindow.Frame(), nil, "nor is it made")
T.banker(false)

---------------------------------------------------------------------------
-- The game's bank picked: nothing is made at the banker
---------------------------------------------------------------------------
F, ns = setup({ before = function()
    T.world.sv.FathomDB = { global = { Bags = { bank = { enabled = false, hideGame = false } } } }
end })
T.eq(ns.BankWhich(), "game", "the game's bank")
T.banker(true)
T.eq(ns.BankWindow.Frame(), nil, "no bank window made")
T.eq(ns.Item.Count(), BAG_SLOTS, "no bank buttons made")
T.banker(false)

---------------------------------------------------------------------------
-- An older client: the bank (-1) and its bag slots after the bags, no
-- sorting, no C_Bank
---------------------------------------------------------------------------
local function classic()
    T.olderBankClient({
        [-1] = bag(24, { [1] = item(7001, "Copper Ore", 1, { count = 12, classID = 7 }) }),
        [6] = bag(10, { [1] = item(7003, "Silk Cloth", 1, { count = 4, classID = 7 }) }),
        [7] = { size = 0 },
        [12] = false,
    })
    C_Container.SortBags, C_Container.SortBankBags, C_Container.SortAccountBankBags = nil, nil, nil
    C_Container.GetSortBagsRightToLeft, C_Container.SetSortBagsRightToLeft = nil, nil
    C_Container.GetContainerItemQuestInfo = nil
end
F, ns = setup({ before = classic })
BW, Bank = ns.BankWindow, ns.Bank
T.check(not Bank.IsModern(), "no bank tabs on this client")
T.banker(true)
bwin = BW.Frame()
T.check(bwin and bwin:IsShown(), "the bank opens on BANKFRAME_OPENED")
local v = Bank.GetViews()
T.eq(#v, 1, "one view")
T.eq(table.concat(v[1].bags, ","), "-1,6,7,8,9,10,11,12", "the bank and NUM_BANKBAGSLOTS bank bags after the five bags")
-- Read from the client's globals: without a reagent bag (no
-- NUM_TOTAL_EQUIPPED_BAG_SLOTS), after bag 4.
local equipped, bankSlots = NUM_TOTAL_EQUIPPED_BAG_SLOTS, NUM_BANKBAGSLOTS
_G.NUM_TOTAL_EQUIPPED_BAG_SLOTS, _G.NUM_BANKBAGSLOTS = nil, 6
T.eq(table.concat(Bank.ClassicBags(), ","), "-1,5,6,7,8,9,10", "an older client's six bank bags after bag 4")
_G.NUM_TOTAL_EQUIPPED_BAG_SLOTS, _G.NUM_BANKBAGSLOTS = equipped, bankSlots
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

---------------------------------------------------------------------------
-- WoW Forever's bank: a bag-slot bank (tab 1 the bank, tabs 2 to 9 its bag
-- slots), as one grid with the bag slots row, and buying a slot
---------------------------------------------------------------------------
local G = { cursor = nil, calls = {}, colors = {}, popupsMade = 0, popupsShown = 0,
    worn = { [65] = 7001 }, sizes = { [7001] = 8, [7002] = 6 } }
local S
local function forever()
    S = T.bagSlotBank({ warband = true })
    S.bought = { 6, 7, 8 } -- the bank and two bank bag slots
    local b = T.world.bags
    b[6] = bag(48, {
        [1] = item(7001, "Copper Ore", 1, { count = 12, classID = 7 }),
        [2] = item(7002, "Old Helm", 2, { classID = 4, equipLoc = "INVTYPE_HEAD", level = 20 }),
    })
    b[7] = bag(8, { [1] = item(7010, "Tin Ore", 1, { count = 4, classID = 7 }) })
    b[8] = { size = 0 }
    for id = 9, 14 do b[id] = { size = 0 } end
    b[15] = bag(98, { [1] = item(7004, "Heirloom Sword", 7, { classID = 2, equipLoc = "INVTYPE_WEAPON" }) })
    b[16], b[17], b[18], b[19] = { size = 0 }, { size = 0 }, { size = 0 }, { size = 0 }
    _G.GameTooltip = T.installTooltip()
    GameTooltip.SetInventoryItem = function(self, unit, inv) self.lines = { "inventory " .. unit .. " " .. inv } end
    local addLine = GameTooltip.AddLine
    GameTooltip.AddLine = function(self, text, r, g, bl)
        addLine(self, text)
        G.colors[text] = r and { r, g, bl } or nil
    end
    -- The game's own purchase buttons (found in game, with its bank open):
    -- BankPanel.PurchaseButton, and the one in its purchase prompt. Clicking
    -- one is the game's own purchase confirmation.
    G.gameClicks = 0
    G.gameButton = CreateFrame("Button", nil, UIParent)
    G.gameButton.scripts.OnClick = function() G.gameClicks = G.gameClicks + 1 end
    G.promptButton = CreateFrame("Button", nil, UIParent)
    _G.BankPanel = { PurchaseButton = G.gameButton, PurchasePrompt = { TabCostFrame = { PurchaseButton = G.promptButton } } }
    -- The game's popups are never used (they are shared with protected
    -- confirmations).
    _G.StaticPopupDialogs = setmetatable({}, { __newindex = function() G.popupsMade = G.popupsMade + 1 end })
    _G.StaticPopup_Show = function() G.popupsShown = G.popupsShown + 1 end
    -- A bank bag is worn at 58 + its bag ID (65 for bag 7; the mock's
    -- C_Bank call says 69 there, where nothing is worn). Your own bags: id + 100.
    local bankBagSlot = C_Container.ContainerIDToInventoryID
    C_Container.ContainerIDToInventoryID = function(id)
        if id >= 7 and id <= 14 then return bankBagSlot(id) end
        return id + 100
    end
    _G.CursorHasItem = function() return G.cursor ~= nil end
    local function resize(inv, tex)
        T.world.bags[inv - 58] = { size = tex and G.sizes[tex] or 0 }
        T.fire("PLAYERBANKSLOTS_CHANGED", inv - 58)
        T.fire("BAG_CONTAINER_UPDATE")
    end
    -- As on WoW Forever: PutItemInBag works on an empty bank bag slot, and
    -- does nothing on an occupied one (the dragged bag stays where it was);
    -- the swap is PickupContainerItem(-2, n) (S.state, T.bagSlotBank).
    _G.PutItemInBag = function(inv)
        G.calls[#G.calls + 1] = "PutItemInBag(" .. inv .. ")"
        if inv >= 59 and G.worn[inv] then return end
        G.worn[inv], G.cursor = G.cursor, G.worn[inv]
        resize(inv, G.worn[inv])
    end
    S.state = G
    S.changed = function(inv) resize(inv, G.worn[inv]) end
    _G.PickupBagFromSlot = function(inv)
        G.calls[#G.calls + 1] = "PickupBagFromSlot(" .. inv .. ")"
        G.cursor, G.worn[inv] = G.worn[inv], nil
        resize(inv, nil)
    end
    _G.GetInventoryItemTexture = function(unit, inv) return unit == "player" and G.worn[inv] or nil end
    _G.IsInventoryItemLocked = function() return false end
end
-- k bank bag slots bought (the bank itself too), told to the addon.
local function setBought(k)
    S.bought = {}
    for id = 6, 6 + k do S.bought[#S.bought + 1] = id end
    T.fire("BANK_TABS_CHANGED")
    T.advance(Bank.THROTTLE)
end

F, ns = setup({ before = forever })
BW, Bank = ns.BankWindow, ns.Bank
local BS = ns.BankSlots
T.world.money = 50000
T.check(Bank.BagSlotBank() and Bank.IsModern(), "WoW Forever's bank is a bag-slot bank")
T.eq(Bank.Layout(), "one", "the default there is one grid")
T.eq(ns.host:GetDB().bank.layout, "auto", "the setting is auto until the player chooses")
T.banker(true)
bwin = BW.Frame()
v = Bank.GetViews()
T.eq(#v, 2, "the character bank as one view, and the warband bank")
T.eq(table.concat(v[1].bags, ","), "6,7,8", "every bought tab's bag in one view, the bank first")
T.eq(v[1].kind, "character", "a view of the character bank")
T.eq(v[2].kind, "account", "the warband bank stays its own view")
T.eq(BW.slots, 48 + 8, "the bank and the bank bag in one grid")
T.eq(BW.Button(6, 1):GetParent():GetID(), 6, "the bank's slots are under bag 6")
T.eq(BW.Button(7, 1):GetParent():GetID(), 7, "and the bank bag's under bag 7")
local x, y = BW.Button(7, 1).points[1][4], BW.Button(7, 1).points[1][5]
T.check(x == (48 % 14) * 41 and y == -math.floor(48 / 14) * 41, "the bank bag follows the bank in the grid: " .. x .. "," .. y)
-- No character tab buttons; a view button for the warband bank only exists
-- with more than one view.
T.check(findButton(bwin, "Tab 1") == nil and findButton(bwin, "Tab 2") == nil, "no tab buttons for the character bank")

local toggle = BS.Toggle()
T.check(toggle ~= nil and toggle:GetParent() == bwin, "a bank bag slots icon in the bank window")
T.check(not BS.Row():IsShown(), "the row starts hidden")
local btn = BS.Buttons()
T.eq(#btn, 8, "a button per bank bag slot")
T.eq(btn[1].bag, 7, "the first is character tab 2")
T.eq(btn[8].bag, 14, "the last is character tab 9")
toggle:Click()
T.check(BS.Row():IsShown() and BS.Wanted(), "the icon shows the row")
T.eq(btn[1].icon.texture, 7001, "a worn bank bag shows its icon (read at its inventory slot, 65)")
T.eq(btn[2].icon.texture, nil, "a bought empty slot shows no icon")
T.check(btn[3].locked and btn[3].next, "the next slot is locked, and the next")
T.check(btn[4].locked and not btn[4].next, "the slots after it are locked")
T.check(not btn[1].locked and not btn[2].locked, "bought slots are not locked")
T.eq(btn[3].icon.texture, "Interface\\Buttons\\LockButton-Locked-Up", "a lock on a slot not bought")
local slotsNow = BW.slots
for _, e in ipairs({ "BAG_CONTAINER_UPDATE", "ITEM_LOCK_CHANGED", "PLAYER_EQUIPMENT_CHANGED", "PLAYER_MONEY" }) do
    T.check(BS.Row():IsEventRegistered(e), "the row listens to " .. e .. " while it shows")
end

-- The inventory slot comes from ContainerIDToInventoryID (65 for bag 7),
-- not from C_Bank.BankBagTypeAndIDToInvSlot (69 there, nothing worn).
T.eq(ns.Slots.InvSlot(7, 1), 65, "bank bag slot 1: inventory slot 65")
T.eq(ns.Slots.InvSlot(8, 2), 66, "slot 2: 66")
T.eq(ns.Slots.InvSlot(9, 3), 67, "and one not bought too")

-- Putting on, swapping and taking off a bank bag: on WoW Forever with
-- PickupContainerItem on container -2 (slot n = bag - 5: bag 8 is slot 3),
-- never PutItemInBag, which refuses a swap into an occupied slot there.
local function tabCalls()
    local c = table.concat(S.log, ",")
    S.log = {}
    return c
end
T.eq(ns.EnumValue("BagIndex", "Characterbanktab"), -2, "the game's container -2")
G.cursor = 7001
btn[2]:Click()
T.eq(tabCalls(), "PickupContainerItem(-2,3)", "a bag put on an empty bank slot: the container call, slot 3 for bag 8")
T.eq(#G.calls, 0, "PutItemInBag is not called")
T.eq(G.worn[66], 7001, "the bag is on")
G.calls = {}
T.advance(Bank.THROTTLE)
T.eq(BW.slots, slotsNow + 8, "the bank grid shows the new bank bag's slots")
T.eq(btn[2].icon.texture, 7001, "and the slot its icon")
G.cursor = 7002
btn[2]:Click()
T.eq(tabCalls(), "PickupContainerItem(-2,3)", "a drop on an occupied slot swaps with the container call")
T.eq(#G.calls, 0, "(PutItemInBag would do nothing there, as in game)")
G.calls = {}
T.advance(Bank.THROTTLE)
T.eq(G.cursor, 7001, "the old bag is on the cursor")
T.eq(BW.slots, slotsNow + 6, "the grid has the new bag's size")
T.eq(btn[2].icon.texture, 7002, "and its icon")
G.cursor = nil
btn[2]:Click()
T.eq(tabCalls(), "PickupContainerItem(-2,3)", "a click with nothing on the cursor picks the bag up")
T.eq(G.cursor, 7002, "it is on the cursor")
G.calls = {}
T.advance(Bank.THROTTLE)
T.eq(BW.slots, slotsNow, "the bag's slots leave the grid")
T.eq(btn[2].icon.texture, nil, "and its icon")
G.cursor = nil
btn[1].scripts.OnDragStart(btn[1])
T.eq(tabCalls(), "PickupContainerItem(-2,2)", "a drag picks the bag up (bag 7 is slot 2)")
G.calls = {}
G.cursor = nil
G.worn[65] = 7001
T.world.bags[7] = bag(8, { [1] = item(7010, "Tin Ore", 1, { count = 4, classID = 7 }) })
T.fire("PLAYERBANKSLOTS_CHANGED", 7)
T.advance(Bank.THROTTLE)
-- A locked slot takes no bag, and none is picked up from it.
G.cursor = 7001
btn[4]:Click()
T.eq(#G.calls + #S.log, 0, "a bag dropped on a locked slot goes nowhere")
btn[4].scripts.OnReceiveDrag(btn[4])
btn[4].scripts.OnDragStart(btn[4])
T.eq(#G.calls + #S.log, 0, "nor by a drop or a drag")
G.cursor = nil
-- Without container -2 (the enum has no Characterbanktab), the old calls.
do
    local saved = Enum.BagIndex.Characterbanktab
    Enum.BagIndex.Characterbanktab = nil
    G.calls, S.log = {}, {}
    G.worn[66], G.cursor = nil, 7001
    btn[2]:Click()
    T.eq(table.concat(G.calls, ","), "PutItemInBag(66)", "no container -2: PutItemInBag as before")
    T.eq(#S.log, 0, "and no container call")
    T.advance(0.1)
    G.calls, G.cursor = {}, nil
    btn[2]:Click()
    T.eq(table.concat(G.calls, ","), "PickupBagFromSlot(66)", "and PickupBagFromSlot")
    Enum.BagIndex.Characterbanktab = saved
    G.calls, S.log, G.cursor, G.worn[66] = {}, {}, nil, nil
    T.advance(Bank.THROTTLE)
end
G.cursor = nil
btn[4].scripts.OnDragStart(btn[4])
T.eq(#G.calls, 0, "a drag on a locked slot picks nothing up")

-- Search runs over every bag of the one view.
T.eq(BW.SetSearch("ore"), 2, "search finds items in the bank and in the bank bag")
BW.SetSearch("")

-- The tooltips of the locked slots.
local coin = ns.MoneyText(10000)
btn[3].scripts.OnEnter(btn[3])
T.check(GameTooltip:Text():find("Buy a bank bag slot", 1, true), "the next slot's tooltip says what it is")
T.check(GameTooltip:Text():find(coin, 1, true), "and its price (tabCost): " .. GameTooltip:Text())
T.check(GameTooltip:Text():find("Use the Purchase button.", 1, true), "and that the Purchase button buys it")
T.check(G.colors[coin] and G.colors[coin][1] == 1, "the price is plain when you can pay it")
btn[4].scripts.OnEnter(btn[4])
T.check(GameTooltip:Text():find("Buy the slot before it first.", 1, true), "a later slot says to buy the one before")
T.check(not GameTooltip:Text():find(coin, 1, true), "and shows no price")
btn[1].scripts.OnEnter(btn[1])
T.eq(GameTooltip:Text(), "inventory player 65", "a worn bag shows its own tooltip")
btn[2].scripts.OnEnter(btn[2])
T.check(GameTooltip:Text():find("Empty bag slot", 1, true), "an empty bought slot says to drop a bag")
-- Gold spent while the pointer is on the slot: the tooltip follows.
btn[3].scripts.OnEnter(btn[3])
T.world.money = 5000
T.fire("PLAYER_MONEY")
local br, bg, bb = ns.host:Color("bad")
T.check(G.colors[coin] and G.colors[coin][1] == br and G.colors[coin][2] == bg and G.colors[coin][3] == bb,
    "the price turns red when the gold goes while the pointer is on the slot")
T.check(GameTooltip:Text():find("You don't have enough gold.", 1, true), "and says so")
T.world.money = 50000
T.fire("PLAYER_MONEY")
T.check(G.colors[coin][1] == 1 and GameTooltip:Text():find("Use the Purchase button.", 1, true), "and plain again with the gold back")
-- The game's own canAfford counts too.
S.afford = false
T.fire("PLAYER_MONEY")
T.check(G.colors[coin][1] == br and GameTooltip:Text():find("You don't have enough gold.", 1, true), "canAfford false: red, with plenty of gold")
S.afford = nil
btn[3].scripts.OnLeave(btn[3])
T.fire("PLAYER_MONEY")
T.check(not GameTooltip.shown or GameTooltip.owner == nil, "no tooltip after the pointer left")

-- Buying: a Purchase button under the row. Fathom never buys itself: the
-- button is an InsecureActionButtonTemplate button (as the dialogue key's
-- proxy) whose click is the game's own purchase button's.
local pv, costText = BS.Purchase(), BS.CostText()
-- Usable: shown, type click and clickbutton set, and not greyed.
local function usable(target)
    return pv ~= nil and pv:IsShown() and not pv.off and pv:GetAttribute("type") == "click"
        and pv:GetAttribute("clickbutton") == (target or G.gameButton)
end
-- Off: greyed (or gone) with no type and no clickbutton.
local function off()
    return pv:GetAttribute("type") == nil and pv:GetAttribute("clickbutton") == nil and (not pv:IsShown() or pv.off)
end
T.check(pv and pv:IsShown() and pv:GetParent() == bwin, "a Purchase button under the slots, in the bank window")
T.eq(pv.template, "InsecureActionButtonTemplate", "made from InsecureActionButtonTemplate, as the dialogue key's proxy")
T.eq(pv.label.text, "Purchase", "named as in the game's bank")
T.check(costText:IsShown() and costText.text:find(coin, 1, true), "with the cost beside it: " .. tostring(costText.text))
T.check(usable(), "type click, clickbutton the game's BankPanel.PurchaseButton")
T.eq(pv.scripts.OnClick, nil, "no click script of Fathom's: the click is the template's")
T.check(not T.protectedAt(bwin) and not T.protectedAt(BS.Row()) and not T.protectedAt(pv), "no frame of the window, the row or the button is protected")
T.eq(S.calls, 0, "nothing has called PurchaseBankTab")
-- Hovering shows the price and what it does.
pv.scripts.OnEnter(pv)
T.check(GameTooltip:Text():find("Buy a bank bag slot", 1, true) and GameTooltip:Text():find(coin, 1, true), "its tooltip: the slot and the price: " .. GameTooltip:Text())
T.check(GameTooltip:Text():find("The game asks you to confirm.", 1, true), "and that the game asks to confirm")
pv.scripts.OnLeave(pv)
-- A click on the locked slot buys nothing: it points to the button.
T.world.printed = {}
btn[3]:Click()
T.check(printed():find("Use the Purchase button.", 1, true), "a click on the next slot points to the Purchase button: " .. printed())
btn[5]:Click()
T.check(printed():find("Buy the slot before it first.", 1, true), "a later slot says to buy the one before")
T.eq(G.gameClicks, 0, "Fathom never clicked the game's button")
-- The line takes room in the window, and fits at its narrowest.
local withLine = bwin.height
T.check(costText.width + pv.width + 8 <= bwin.width - 20, "the cost and the button fit the window's width")
-- The slot bought through the game's own button (its confirmation is the game's).
S.answer()
T.advance(Bank.THROTTLE)
T.eq(#S.bought, 4, "(the game bought a slot)")
T.check(not btn[3].locked and btn[4].next, "the next slot is now the one after")
T.eq(S.calls, 0, "and Fathom made no call to buy it")
T.eq(G.popupsMade + G.popupsShown, 0, "none of the game's popups is made or shown")
-- Not enough gold: greyed with the reason, no attributes.
T.world.money = 100
T.fire("PLAYER_MONEY")
T.check(pv:IsShown() and pv.off and off(), "too little gold: greyed, no type, no clickbutton")
pv.scripts.OnEnter(pv)
T.check(GameTooltip:Text():find("You don't have enough gold.", 1, true), "and the tooltip says why: " .. GameTooltip:Text())
pv.scripts.OnLeave(pv)
T.eq(costText.token, "bad", "the cost is red")
btn[4]:Click()
T.check(printed():find("enough gold", 1, true), "a click on the slot says so: " .. printed())
pv:Click()
T.eq(G.gameClicks, 0, "the greyed button clicks nothing")
T.world.money = 50000
T.fire("PLAYER_MONEY")
T.check(usable() and costText.token == "text", "gold back: on again")
-- canAfford false counts too.
S.afford = false
T.fire("PLAYER_MONEY")
T.check(pv.off and off(), "canAfford false: off")
S.afford = nil
T.fire("PLAYER_MONEY")
T.check(usable(), "and on again")
-- The bank can't buy a tab, or has the most: no line at all.
S.canPurchase = false
BS.Draw()
T.check(not pv:IsShown() and not costText:IsShown() and off(), "CanPurchaseBankTab false: no Purchase line")
T.check(not BS.OneLine(), "and nothing laid out for it")
btn[4].scripts.OnEnter(btn[4])
T.check(not GameTooltip:Text():find("Purchase", 1, true), "the slot doesn't offer it")
btn[4].scripts.OnLeave(btn[4])
S.canPurchase = true
BS.Draw()
T.check(usable() and bwin.height == withLine, "back with it")

-- Where the line goes: on the slots' own line, right-aligned and centred on
-- the slots, when they and the cost and the button fit the width; otherwise
-- on a line under them.
do
    local frame = BS.Row()
    local slot = 37
    local function need()
        return 8 * slot + 7 * 4 + 12 + costText:GetUnboundedStringWidth() + 8 + pv:GetWidth()
    end
    T.check(BS.OneLine(), "a wide window: the Purchase line is on the slots' line")
    local pt = pv.points[1]
    T.check(pt[1] == "RIGHT" and pt[2] == frame and pt[3] == "TOPRIGHT" and pt[4] == 0, "right-aligned to the row's right edge")
    T.eq(pt[5], -slot / 2, "vertically centred on the slots")
    local cp = costText.points[1]
    T.check(cp[1] == "RIGHT" and cp[2] == pv and cp[3] == "LEFT", "the cost sits left of the button")
    local one = BS.Anchor(bwin, 60, 590, slot)
    T.check(BS.OneLine() and one == slot + 6, "the row is no taller than the slots: " .. one)
    local n = need()
    T.check(BS.Anchor(bwin, 60, n, slot) == one and BS.OneLine(), "exactly wide enough: still one line")
    local two = BS.Anchor(bwin, 60, n - 1, slot)
    pt = pv.points[1]
    T.check(not BS.OneLine() and pt[1] == "TOPRIGHT" and pt[3] == "BOTTOMRIGHT", "one pixel less: its own line under the slots")
    T.check(two == slot + 6 + pv:GetHeight() + 4, "and the row is taller by the button and a gap: " .. two)
    T.check(two > one, "(taller than on one line)")
    -- A bigger text size needs more: the same width now drops it.
    F.Kit.textScale = function() return 1.3 end
    F.bus.Fire("SIZES_CHANGED", 1)
    F.Kit.Refont()
    T.check(need() > n, "bigger text asks for more width")
    BS.Anchor(bwin, 60, n, slot)
    T.check(not BS.OneLine(), "so a width that fitted at 100% text drops it at 130%")
    F.Kit.textScale = realScale
    F.bus.Fire("SIZES_CHANGED", 1)
    F.Kit.Refont()
    BS.Anchor(bwin, 60, 590, slot)
    -- The window narrowed and widened again: laid out again at each.
    ns.host:GetDB().bankColumns = 7
    F.settingsPages.Bags.onChange(ns.host, "bankColumns", 7)
    T.check(not BS.OneLine() and bwin.width <= 330, "the narrowest window: two lines")
    ns.host:GetDB().bankColumns = 14
    F.settingsPages.Bags.onChange(ns.host, "bankColumns", 14)
    T.check(BS.OneLine(), "the widest again: one line")
    -- A purchase changes the cost (usually a longer text): with nothing else
    -- laying the window out, the line is measured again and moves to its own
    -- line when it no longer fits (the window at exactly the boundary width).
    do
        local realLayout, layouts, W = ns.BankWindow.Layout, 0, nil
        ns.BankWindow.Layout = function() layouts = layouts + 1; BS.Anchor(bwin, 60, W, slot) end
        local oldCost = S.cost
        S.cost = 10000
        BS.Draw()
        W = need()
        BS.Anchor(bwin, 60, W, slot)
        T.check(BS.OneLine(), "a cost that just fits: one line")
        layouts = 0
        S.cost = 1000000000 -- the next slot costs far more
        BS.Draw()
        T.check(layouts == 1 and not BS.OneLine(), "the purchase made the cost longer: laid out again, two lines (" .. layouts .. ")")
        T.check(pv.points[1][1] == "TOPRIGHT" and costText.width >= 40, "and the cost has the width for its line")
        layouts = 0
        BS.Draw()
        T.eq(layouts, 0, "nothing changed: no layout again")
        -- In combat: the layout waits for its end.
        S.cost = 10000
        BS.Draw()
        BS.Anchor(bwin, 60, need(), slot)
        W = need()
        T.check(BS.OneLine(), "(fits again)")
        layouts = 0
        T.enterCombat()
        S.cost = 1000000000
        BS.Draw()
        T.eq(layouts, 0, "in combat: no layout")
        T.leaveCombat()
        T.eq(layouts, 1, "laid out when combat ends")
        T.check(not BS.OneLine(), "on two lines")
        S.cost = oldCost
        ns.BankWindow.Layout = realLayout
        BS.Draw()
        BS.Anchor(bwin, 60, 590, slot)
    end
    -- A Purchase button taller than the slots would spill into the row above
    -- on one line: it goes on a line of its own.
    do
        local h = pv:GetHeight()
        pv:SetHeight(slot + 10)
        BS.Anchor(bwin, 60, 590, slot)
        T.check(not BS.OneLine() and pv.points[1][3] == "BOTTOMRIGHT", "a button taller than the slots: its own line")
        pv:SetHeight(h)
        BS.Anchor(bwin, 60, 590, slot)
        T.check(BS.OneLine(), "back to the usual height: one line")
    end
    -- The line hidden: no room, and the row is the slots' height only.
    S.canPurchase = false
    BS.Draw()
    T.eq(BS.Anchor(bwin, 60, 590, slot), slot + 6, "no line to place: the slots' height only")
    S.canPurchase = true
    BS.Draw()
    BS.Anchor(bwin, 60, 590, slot)
    T.check(usable(), "back")
end

-- A drop can come as a receive-drag and a click both: the bag goes on once
-- (a second put would swap the old bag straight back).
do
    G.calls = {}
    G.worn[66] = 7001
    G.cursor = 7002
    btn[2].scripts.OnReceiveDrag(btn[2])
    btn[2].scripts.OnClick(btn[2], "LeftButton")
    T.eq(tabCalls(), "PickupContainerItem(-2,3)", "a swap by drop then click: one call")
    T.eq(G.cursor, 7001, "the old bag stays on the cursor")
    T.eq(G.worn[66], 7002, "and the new bag stays on")
    -- Onto an empty slot: the click after the drop must not take it off.
    T.advance(0.1)
    G.calls = {}
    G.cursor = nil
    btn[2].scripts.OnClick(btn[2], "LeftButton") -- pick it up
    T.advance(0.1)
    G.calls, S.log = {}, {}
    G.cursor = 7002
    btn[2].scripts.OnReceiveDrag(btn[2])
    btn[2].scripts.OnClick(btn[2], "LeftButton")
    T.eq(tabCalls(), "PickupContainerItem(-2,3)", "onto an empty slot: put on, not picked up again")
    T.advance(0.1)
    G.calls = {}
    G.cursor = nil
    G.worn[66] = nil
    T.advance(Bank.THROTTLE)
end
local hasMax = C_Bank.HasMaxBankTabs
C_Bank.HasMaxBankTabs = function() return true end
BS.Draw()
T.check(not pv:IsShown() and off(), "HasMaxBankTabs: nothing to buy")
C_Bank.HasMaxBankTabs = hasMax
BS.Draw()
-- No price from the client: no line, no error.
local nextData = C_Bank.FetchNextPurchasableBankTabData
C_Bank.FetchNextPurchasableBankTabData = function() return nil end
local okPrice, errPrice = pcall(function() BS.Draw(); btn[4]:Click() end)
T.check(okPrice, "no price: no error " .. tostring(errPrice))
T.check(not pv:IsShown() and off(), "and no Purchase line")
C_Bank.FetchNextPurchasableBankTabData = nextData
BS.Draw()
-- The game's button: the fallback in its purchase prompt, then none.
local panelButton = _G.BankPanel.PurchaseButton
_G.BankPanel.PurchaseButton = nil
BS.Draw()
T.check(usable(G.promptButton), "no BankPanel.PurchaseButton: the one in its purchase prompt")
_G.BankPanel.PurchasePrompt.TabCostFrame.PurchaseButton = {}
BS.Draw()
T.check(pv.off and off(), "a field that is no button: none")
_G.BankPanel.PurchasePrompt = nil
BS.Draw()
T.check(pv:IsShown() and pv.off and off(), "no game button: greyed, no attributes")
pv.scripts.OnEnter(pv)
T.check(GameTooltip:Text():find("Buy it in the game's bank window.", 1, true), "and it says to buy it in the game's bank window")
pv.scripts.OnLeave(pv)
btn[4]:Click()
T.check(printed():find("Buy it in the game's bank window.", 1, true), "so does a click on the slot")
local savedPanel = _G.BankPanel
_G.BankPanel = nil
T.check(pcall(BS.Draw) and off(), "no BankPanel yet (the bank never opened): no error, off")
_G.BankPanel = savedPanel
_G.BankPanel.PurchaseButton = panelButton
_G.BankPanel.PurchasePrompt = { TabCostFrame = { PurchaseButton = G.promptButton } }
BS.Draw()
T.check(usable(), "the game's button found again: on, the first choice")
-- Away from the banker: off with the window.
T.banker(false)
T.check(not pv:IsShown() and off(), "the bank closed: no Purchase button")
T.banker(true)
T.check(usable(), "and on again with the bank")
-- Combat: greyed, "Not in combat.", nothing protected touched; back after.
T.world.secureCalls = {}
T.enterCombat()
T.check(pv:IsShown() and pv.off and off(), "combat starts: greyed, no attributes")
pv.scripts.OnEnter(pv)
T.check(GameTooltip:Text():find("Not in combat.", 1, true), "the tooltip says: " .. GameTooltip:Text())
pv.scripts.OnLeave(pv)
btn[4]:Click()
T.check(printed():find("Not in combat.", 1, true), "a click on the slot says so too")
T.world.money = 100
T.fire("PLAYER_MONEY")
S.canPurchase = false
BS.Draw()
T.banker(false)
T.banker(true)
T.eq(#T.world.secureCalls, 0, "no protected call in combat")
T.eq(S.calls, 0, "no purchase call either")
T.leaveCombat()
T.check(not pv:IsShown() and off(), "after combat it follows what changed (no slot to buy)")
S.canPurchase = true
T.world.money = 50000
BS.Draw()
T.check(usable(), "back on")
T.enterCombat()
T.leaveCombat()
T.check(usable(), "combat that changed nothing: on again")
-- A bank opened in combat: the line shows greyed, and is on after combat.
F, ns = setup({ before = forever })
Bank, BW, BS = ns.Bank, ns.BankWindow, ns.BankSlots
T.world.money = 50000
T.world.secureCalls = {}
T.enterCombat()
T.banker(true)
bwin = BW.Frame()
BS.Toggle():Click()
T.eq(#T.world.secureCalls, 0, "the bank opened in combat: no protected call")
T.leaveCombat()
pv = BS.Purchase()
T.check(usable(), "on when combat ends")
T.banker(false)
F, ns = setup({ before = forever })
Bank, BW, BS = ns.Bank, ns.BankWindow, ns.BankSlots
T.world.money = 50000
T.banker(true)
bwin = BW.Frame()
btn, toggle = BS.Buttons(), BS.Toggle()
pv, costText = BS.Purchase(), BS.CostText()
T.check(not pv:IsShown() and off(), "(a fresh bank: the row isn't shown, so no Purchase button)")
toggle:Click()
T.check(usable(), "the row shown: the Purchase button on")
-- The view changing: the Purchase line goes with the row.
local wbtn = findButton(bwin, "Warband tab 1")
wbtn:Click()
T.check(not pv:IsShown() and off(), "on the warband view: no Purchase button")
findButton(bwin, "Bank"):Click()
T.check(usable(), "back on the character bank: it is back")
T.enterCombat()
wbtn:Click()
T.check(not toggle:IsShown() and not BS.Row():IsShown() and not pv:IsShown(), "in combat, on the warband view: it goes at once")
findButton(bwin, "Bank"):Click()
T.leaveCombat()
T.check(toggle:IsShown() and BS.Row():IsShown() and usable(), "after combat: icon, row and button")
-- Hiding the row hides the button.
toggle:Click()
T.check(not pv:IsShown() and off(), "the row hidden: no Purchase button")
toggle:Click()
T.check(usable(), "the row shown: it is back")
-- The slots themselves work in combat.
G.cursor = 7001
G.calls = {}
T.enterCombat()
btn[2]:Click()
T.eq(tabCalls(), "PickupContainerItem(-2,3)", "a bank bag can be put on in combat")
G.cursor = nil
G.calls = {}
T.leaveCombat()
T.advance(Bank.THROTTLE)
-- A whole cycle: open, hover, click, close. Fathom never calls PurchaseBankTab.
S.calls = 0
T.banker(false)
T.banker(true)
toggle:Click()
toggle:Click()
btn[3].scripts.OnEnter(btn[3])
btn[3]:Click()
btn[3].scripts.OnLeave(btn[3])
pv = BS.Purchase()
pv.scripts.OnEnter(pv)
pv.scripts.OnLeave(pv)
pv:Click()
T.banker(false)
T.eq(S.calls, 0, "open, hover, click and close: C_Bank.PurchaseBankTab is never called by Fathom")
T.eq(G.popupsMade + G.popupsShown, 0, "no popup made or shown")

-- The row's icon in combat: the layout waits.
toggle:Click()
T.check(not BS.Wanted() and not BS.Row():IsShown(), "off again")
T.enterCombat()
toggle:Click()
T.check(BS.Wanted(), "turned on in combat")
T.check(not BS.Row():IsShown(), "the row waits for combat to end")
T.check(printed():find("when combat ends", 1, true), "and says so")
T.leaveCombat()
T.check(BS.Row():IsShown(), "the row shows when combat ends")
-- The row's events only while it shows.
toggle:Click()
T.check(not BS.Row():IsShown() and not BS.Row():IsEventRegistered("PLAYER_MONEY"), "no PLAYER_MONEY while it is hidden")
toggle:Click()

-- The bag window's row and the bank's together.
ns.Window.SetBagSlotsWanted(true)
T.check(ns.Window.BagSlotButtons()[1]:GetParent():IsShown() and BS.Row():IsShown(), "both rows shown together")
local bagBtn = ns.Window.BagSlotButtons()[2]
bagBtn.scripts.OnEnter(bagBtn)
T.check(GameTooltip:Text():find("Empty bag slot", 1, true), "bag slot: an empty slot")
G.worn[101] = 9001
T.fire("PLAYER_EQUIPMENT_CHANGED")
T.eq(GameTooltip:Text(), "inventory player 101", "the bag window's tooltip follows a bag put on")
GameTooltip:Hide()
GameTooltip.shown = false
G.worn[101] = nil
bagBtn:GetParent().scripts.OnEvent(bagBtn:GetParent())
T.check(not GameTooltip.shown, "the bag window's slot doesn't reopen a tooltip the pointer left")
btn[2].scripts.OnEnter(btn[2])
GameTooltip:Hide()
GameTooltip.shown = false
BS.Row().scripts.OnEvent(BS.Row())
T.check(not GameTooltip.shown, "nor the bank's")
ns.Window.SetBagSlotsWanted(false)

-- Without the calls: every slot plain, nothing to buy.
T.banker(true)
local ids = C_Bank.FetchPurchasedBankTabIDs
C_Bank.FetchPurchasedBankTabIDs = nil
BS.Row().scripts.OnShow(BS.Row())
T.check(not btn[5].locked, "no FetchPurchasedBankTabIDs: no locked slots")
btn[5]:Click()
T.check(not BS.Purchase():IsShown() and BS.Purchase():GetAttribute("clickbutton") == nil, "and no Purchase button")
C_Bank.FetchPurchasedBankTabIDs = ids
BS.Row().scripts.OnShow(BS.Row())
-- A client without PurchaseBankTab buys the same way: Fathom doesn't use it.
local purchase = C_Bank.PurchaseBankTab
C_Bank.PurchaseBankTab = nil
BS.Draw()
T.check(BS.Purchase():IsShown() and BS.Purchase():GetAttribute("clickbutton") == G.gameButton, "no PurchaseBankTab needed: the line shows")
C_Bank.PurchaseBankTab = purchase
T.eq(S.calls, 0, "no call to buy, with or without it")
-- Every slot bought: none locked.
setBought(8)
BS.Row().scripts.OnShow(BS.Row())
T.check(not btn[8].locked and not btn[1].locked, "all eight bought: none locked")
T.check(not btn[8].next, "and none next")
btn[8]:Click()
T.check(not BS.Purchase():IsShown() and BS.Purchase():GetAttribute("clickbutton") == nil, "and nothing to buy: no Purchase button")
setBought(2)

---------------------------------------------------------------------------
-- The bank layout setting: one grid or tabs
---------------------------------------------------------------------------
G.worn[66], G.cursor = nil, nil
T.world.bags[8] = { size = 0 }
T.world.bags[7] = bag(8, { [1] = item(7010, "Tin Ore", 1, { count = 4, classID = 7 }) })
T.banker(true)
T.fire("PLAYERBANKSLOTS_CHANGED", 8)
T.advance(Bank.THROTTLE)
local pageEntry = entry(F, "Bank layout")
T.check(pageEntry and pageEntry.type == "dropdown", "the Bags page has a Bank layout choice")
T.eq(#pageEntry.choices, 2, "with two choices")
T.eq(pageEntry.choices[1].value, "one", "all in one")
T.eq(pageEntry.choices[2].value, "tabs", "and tabs")
T.eq(pageEntry.choices[1].text, "All in one", "named plainly")
T.eq(pageEntry.get(), "one", "it shows the default for this client")
pageEntry.set("auto")
T.eq(ns.host:GetDB().bank.layout, "auto", "auto is accepted")
pageEntry.set("nonsense")
T.eq(ns.host:GetDB().bank.layout, "auto", "anything else is auto")
-- Tabs: a view per bag with slots, as on any bank with tabs.
pageEntry.set("tabs")
T.eq(ns.host:GetDB().bank.layout, "tabs", "the choice is stored")
T.eq(pageEntry.get(), "tabs", "and read back")
v = Bank.GetViews()
T.eq(#v, 3, "tabs: a view per character bag with slots, and the warband tab")
T.eq(table.concat(v[1].bags, ","), "6", "the first tab is the bank")
T.eq(table.concat(v[2].bags, ","), "7", "the second is the bank bag")
T.eq(BW.slots, 48, "one tab's slots in the grid")
T.check(findButton(bwin, "Gear") ~= nil, "tab buttons are back")
T.check(toggle:IsShown(), "the bag slots icon shows on a character tab too")
findButton(bwin, "Tab 2"):Click()
T.eq(BW.slots, 8, "the bank bag's tab")
T.check(toggle:IsShown() and BS.Row():IsShown(), "and the row")
-- Back to one grid, with the window open.
pageEntry.set("one")
v = Bank.GetViews()
T.eq(#v, 2, "one: the character bank is one view again")
T.eq(BW.slots, 48 + 8, "with every bag in the grid")
T.eq(select(2, Bank.Current()), 1, "on the first view")
-- A switch in combat waits for combat to end.
T.enterCombat()
pageEntry.set("tabs")
T.eq(#Bank.GetViews(), 2, "in combat: the views stay")
T.leaveCombat()
T.eq(#Bank.GetViews(), 3, "and change when combat ends")
T.eq(BW.slots, 48, "the grid with them")
-- The deposit and right-click target follow the view's kind, not a bag.
pageEntry.set("one")
T.eq(ns.Deposit.BankType(), 0, "right-click stores into the character bank from the one view")
wbtn = findButton(bwin, "Warband tab 1")
wbtn:Click()
T.eq(ns.Deposit.BankType(), 2, "and into the warband bank from its view")
findButton(bwin, "Bank"):Click()
T.eq(Bank.DepositKind(), "character", "the deposit button deposits into the character bank from the one view")
T.banker(false)
-- Nothing stored but the player's choice.
ns.host:GetDB().bank.layout = nil
T.eq(Bank.Layout(), "one", "a saved nil reads as auto: the client's default")
ns.host:GetDB().bank.layout = "auto"
T.eq(Bank.Layout(), "one", "auto is one grid on this bank")
ns.host:GetDB().bank.layout = "sideways"
T.eq(Bank.Layout(), "one", "an unknown value counts as auto")

-- The layout switch keeps the Purchase button right.
F, ns = setup({ before = forever })
Bank, BW, BS = ns.Bank, ns.BankWindow, ns.BankSlots
S.bought = { 6, 7, 8 }
T.world.money = 50000
T.banker(true)
BS.Toggle():Click()
T.eq(BS.Purchase():GetAttribute("clickbutton"), G.gameButton, "the Purchase button is on")
ns.SetBankLayout("tabs")
T.check(BS.Purchase():GetAttribute("clickbutton") == G.gameButton and BS.Purchase():IsShown(), "switching the layout keeps it")
-- R1 (Ester): the bank can't buy any more.
S.canPurchase = false
T.fire("BANK_TABS_CHANGED")
T.advance(Bank.THROTTLE)
T.check(BS.Purchase():GetAttribute("clickbutton") == nil and not BS.Purchase():IsShown(), "CanPurchaseBankTab turns false: it goes")
S.canPurchase = true
T.eq(S.calls, 0, "(no purchase call)")
-- The profile's share string carries the profile modules only, and Bags is
-- account-wide: the setting stays as it is across an export and import.
ns.SetBankLayout("tabs")
local text = Fathom.Share.Export("Default")
T.check(text ~= nil, "a share string is made")
local decoded = Fathom.Share.Decode(text)
T.check(decoded ~= nil, "and read back")
Fathom.Share.Import(decoded, "Imported")
T.eq(ns.host:GetDB().bank.layout, "tabs", "the bank layout survives an export and an import")
T.eq(Bank.Layout(), "tabs", "and still applies")
T.banker(false)

-- R2 (Ester): the character bank can't be used: the warband view alone.
F, ns = setup({ before = function() forever(); C_Bank.CanUseBank = function(t) return t ~= 0 end end })
T.banker(true)
local vs = ns.Bank.GetViews()
T.check(#vs == 1 and vs[1].kind == "account", "the character bank unusable: the warband view only (" .. #vs .. ")")
T.banker(false)

-- R3 (Ester): the bag is worn at ContainerIDToInventoryID (65 for bag 7)
-- and nowhere else: C_Bank.BankBagTypeAndIDToInvSlot (69 there, another
-- bank bag's slot) is never used, not even as a fallback; an answer inside
-- the equipment slots (19 and below) is none.
F, ns = setup({ before = forever })
T.eq(ns.Slots.InvSlot(7, 1), 65, "the bag is worn at ContainerIDToInventoryID: slot 65, not 69")
local slotCall, containerCall = C_Bank.BankBagTypeAndIDToInvSlot, C_Container.ContainerIDToInventoryID
local bankCalls = 0
C_Bank.BankBagTypeAndIDToInvSlot = function() bankCalls = bankCalls + 1 return 69 end
T.eq(ns.Slots.InvSlot(7, 1), 65, "with the bank call there, still 65")
C_Container.ContainerIDToInventoryID = function() return nil end
T.eq(ns.Slots.InvSlot(7, 1), nil, "without an answer from the container call: none, no fallback to the bank call")
C_Container.ContainerIDToInventoryID = function() return 12 end
T.eq(ns.Slots.InvSlot(7, 1), nil, "an answer inside the equipment slots is not taken")
C_Container.ContainerIDToInventoryID = function() return 19 end
T.eq(ns.Slots.InvSlot(7, 1), nil, "19 too")
C_Container.ContainerIDToInventoryID = function() return "x" end
T.eq(ns.Slots.InvSlot(7, 1), nil, "and a non-number")
T.eq(bankCalls, 0, "C_Bank.BankBagTypeAndIDToInvSlot was never called")
C_Bank.BankBagTypeAndIDToInvSlot, C_Container.ContainerIDToInventoryID = slotCall, containerCall

-- The normal client (bank tabs, no bag slots): tabs by default, no row.
F, ns = setup()
BW, Bank = ns.BankWindow, ns.Bank
T.check(not Bank.BagSlotBank(), "the normal client has no bag-slot bank")
T.eq(Bank.Layout(), "tabs", "the default there is tabs")
T.banker(true)
T.eq(#Bank.GetViews(), 3, "a view per tab, as before")
T.eq(ns.BankSlots.Toggle(), nil, "and no bank bag slots icon")
T.eq(entry(F, "Bank layout"), nil, "no Bank layout choice on the normal client")
-- A stored "one" (from a shared profile, say) is ignored there.
ns.host:GetDB().bank.layout = "one"
T.eq(Bank.Layout(), "tabs", "a stored one is tabs on the normal client")
Bank.UpdateViews()
v = Bank.GetViews()
T.eq(#v, 3, "a view per tab still")
ns.host:GetDB().bank.layout = "auto"
T.banker(false)

-- An older client: no C_Bank, so not a bag-slot bank; no row.
F, ns = setup({ before = classic })
T.check(not ns.Bank.BagSlotBank(), "the older bank is not a bag-slot bank")
T.eq(ns.Bank.Layout(), "tabs", "its layout is tabs (it has one view)")
T.banker(true)
T.eq(ns.BankSlots.Toggle(), nil, "and has no bank bag slots icon")
T.banker(false)

-- Without WoW Forever's interface number a client with the call is not one.
F, ns = setup({ before = function()
    forever()
    T.world.forever = false
end })
T.check(not ns.Bank.BagSlotBank(), "interface 120105 with the call: not a bag-slot bank")

---------------------------------------------------------------------------
-- The Purchase button's real click (the template's own, tests/lib/dialogs.lua
-- as the dialogue key's tests use it), the game's bank type, combat start
---------------------------------------------------------------------------
F, ns = setup({ before = function()
    T.installDialogs(T.installQuestInfo()) -- (before the button is made: the template's OnClick)
    forever()
end })
Bank, BW, BS = ns.Bank, ns.BankWindow, ns.BankSlots
T.world.money = 50000
T.banker(true)
bwin = BW.Frame()
btn, toggle = BS.Buttons(), BS.Toggle()
pv, costText = BS.Purchase(), BS.CostText()
T.check(not BS.Listening(), "the combat events aren't registered while the line can't show")
toggle:Click()
T.check(usable() and BS.Listening(), "the row shown: the button on, and the combat events registered")
toggle:Click()
T.check(not BS.Listening(), "the row hidden: the events are unregistered again")
toggle:Click()

-- 1. The bank the game's own panel shows: its button buys for that one.
local shownType = 0
local typeSelf
_G.BankPanel.GetActiveBankType = function(self) typeSelf = self return shownType end
BS.Draw()
T.check(usable() and typeSelf == _G.BankPanel, "the game's panel shows the character bank (0): on, asked as a method")
shownType = 2
BS.Draw()
T.check(pv:IsShown() and pv.off and off(), "the game's panel shows the warband bank: greyed, no attributes")
pv.scripts.OnEnter(pv)
T.check(GameTooltip:Text():find("Show the character bank in the game's bank window.", 1, true), "its tooltip says to show the character bank: " .. GameTooltip:Text())
pv.scripts.OnLeave(pv)
btn[3]:Click()
T.check(printed():find("Show the character bank in the game's bank window.", 1, true), "and so does a click on the slot")
shownType = nil
BS.Draw()
T.check(usable(), "the panel can't say (nil): left as it is, on")
_G.BankPanel.GetActiveBankType = nil
shownType = 2
BS.Draw()
T.check(usable(), "no GetActiveBankType: left as it is, on")
_G.BankPanel.GetActiveBankType = function() error("boom") end
T.check(pcall(BS.Draw) and usable(), "a GetActiveBankType that errors: no error, left as it is")
_G.BankPanel.GetActiveBankType = function() return T.Secret.new(2) end
BS.Draw()
T.check(usable(), "a secret answer is not read: left as it is")
_G.BankPanel.GetActiveBankType = function() return "x" end
BS.Draw()
T.check(usable(), "a non-number: left as it is")
_G.BankPanel.GetActiveBankType = nil

-- 2. Combat starts: PLAYER_REGEN_DISABLED comes before the lockdown, so
-- InCombatLockdown is still false; the button greys at once.
T.check(not InCombatLockdown(), "(the lockdown hasn't started)")
T.fire("PLAYER_REGEN_DISABLED")
T.check(pv.off and off(), "PLAYER_REGEN_DISABLED: greyed at once, no attributes")
pv.scripts.OnEnter(pv)
T.check(GameTooltip:Text():find("Not in combat.", 1, true), "with 'Not in combat.': " .. GameTooltip:Text())
pv.scripts.OnLeave(pv)
T.fire("PLAYER_REGEN_ENABLED")
T.check(usable(), "PLAYER_REGEN_ENABLED: on again")
-- Being in combat (UnitAffectingCombat) counts too.
_G.UnitAffectingCombat = function() return true end
BS.Draw()
T.check(pv.off and off(), "UnitAffectingCombat true: greyed")
_G.UnitAffectingCombat = nil
BS.Draw()
T.check(usable(), "and on again when it isn't")

-- 3 and 4. The real click: the template's OnClick and Fathom's PostClick,
-- on the press and the release, with ActionButtonUseKeyDown on and off.
local function press(cvar, b)
    T.world.cvars.ActionButtonUseKeyDown = cvar
    b = b or pv
    for _, down in ipairs({ true, false }) do
        b.scripts.OnClick(b, "LeftButton", down)
        if b.scripts.PostClick then b.scripts.PostClick(b, "LeftButton", down) end
    end
end
local function messages() return #T.world.printed end
G.promptClicks = 0
G.promptButton.scripts.OnClick = function() G.promptClicks = G.promptClicks + 1 end
for _, cvar in ipairs({ "1", "0" }) do
    G.gameClicks = 0
    local before = messages()
    press(cvar)
    T.eq(G.gameClicks, 1, "an active click is one click on the game's button (ActionButtonUseKeyDown " .. cvar .. ")")
    T.eq(messages(), before, "and says nothing (" .. cvar .. ")")
end
-- No BankPanel.PurchaseButton: the fallback gets the click.
local first = _G.BankPanel.PurchaseButton
_G.BankPanel.PurchaseButton = nil
BS.Draw()
T.check(usable(G.promptButton), "(the fallback is on)")
for _, cvar in ipairs({ "1", "0" }) do
    G.gameClicks, G.promptClicks = 0, 0
    press(cvar)
    T.check(G.promptClicks == 1 and G.gameClicks == 0, "the fallback button gets one click (" .. cvar .. ")")
end
_G.BankPanel.PurchaseButton = first
BS.Draw()
T.check(usable(), "(the first choice again)")
-- Greyed (too little gold): the template runs and clicks nothing; one
-- message per click, whichever edge the setting acts on.
T.world.money = 100
T.fire("PLAYER_MONEY")
T.check(pv.off and off(), "(greyed)")
for _, cvar in ipairs({ "1", "0" }) do
    G.gameClicks, G.promptClicks = 0, 0
    local before = messages()
    press(cvar)
    T.check(G.gameClicks == 0 and G.promptClicks == 0, "a greyed button gives no click on the game's buttons (" .. cvar .. ")")
    T.eq(messages() - before, 1, "and one message per click, not two (" .. cvar .. "): " .. printed())
    T.check(printed():find("You don't have enough gold.", 1, true), "saying why")
end
-- Without SecureActionButton_ShouldUseOnKeyDown: the release only.
local shouldUse = _G.SecureActionButton_ShouldUseOnKeyDown
_G.SecureActionButton_ShouldUseOnKeyDown = nil
local before = messages()
pv.scripts.PostClick(pv, "LeftButton", true)
T.eq(messages(), before, "no ShouldUseOnKeyDown: the press says nothing")
pv.scripts.PostClick(pv, "LeftButton", false)
T.eq(messages() - before, 1, "and the release says it")
_G.SecureActionButton_ShouldUseOnKeyDown = shouldUse
T.world.money = 50000
T.fire("PLAYER_MONEY")
T.check(usable(), "(on again)")

-- 5. It looks and sizes as a Kit button: measured again on show and with
-- its label, and it clears its hover highlight when it greys.
local w0 = pv:GetWidth()
pv.label:SetText("A much longer label for the purchase button")
pv.scripts.OnShow(pv)
T.check(pv:GetWidth() > w0, "measured again on show: wider with a longer label")
pv:SetLabel("Purchase")
T.eq(pv:GetWidth(), w0, "and back with its own words")
T.check(type(pv.Fit) == "function" and type(pv.unhover) == "function", "Kit.Button's Fit and unhover")
local unhovered = 0
local realUnhover = pv.unhover
pv.unhover = function() unhovered = unhovered + 1 realUnhover() end
pv.scripts.OnEnter(pv)
T.fire("PLAYER_REGEN_DISABLED")
T.check(pv.off and unhovered > 0, "greyed under the pointer: the hover highlight is cleared")
pv.scripts.OnLeave(pv)
pv.unhover = realUnhover
T.fire("PLAYER_REGEN_ENABLED")
T.check(usable(), "(on again)")
T.banker(false)

---------------------------------------------------------------------------
-- WoW Forever, a character with no bank bought: the bank itself (tab 1)
-- is free but has to be "bought" first
---------------------------------------------------------------------------
do
    local firstForever = forever
    local function noBank()
        firstForever()
        -- (forever() made the mock with tabs; start over with none bought)
        S = T.bagSlotBank({ warband = true, noTabs = true })
        T.world.bags[6] = { size = 0 } -- (the bank has no slots until bought)
        T.world.bags[7], T.world.bags[8] = { size = 0 }, { size = 0 }
    end
    F, ns = setup({ before = noBank })
    BW, Bank, BS = ns.BankWindow, ns.Bank, ns.BankSlots
    T.world.money = 50000
    local panelButton, promptButton = G.gameButton, G.promptButton
    T.check(Bank.BagSlotBank(), "(a bag-slot bank)")
    T.banker(true)
    bwin = BW.Frame()
    -- (the warband bank has tabs: its view comes after the empty one)
    local views0 = Bank.GetViews()
    T.eq(#views0, 2, "the empty bank view and the warband tab")
    T.check(views0[1].empty and views0[1].kind == "character", "the empty character view is first")
    T.eq(views0[2].kind, "account", "then the warband tab")
    T.eq(Bank.Current(), views0[1], "and in view")
    T.check(Bank.TabButtons()[1] and Bank.TabButtons()[1]:IsShown(), "with its tab, as the character bank has")
    T.check(BS.Toggle() and not BS.Toggle():IsShown(), "no bag slots icon on it")
    local pv, costText = BS.Purchase(), BS.CostText()
    local function note() return findText(bwin, "Your bank isn't open yet.") end
    T.check(note() and note():IsShown(), "the empty view says: Your bank isn't open yet.")
    T.check(findText(bwin, "You have no bank tabs yet.") == nil, "not the old note")
    T.check(pv:IsShown() and costText:IsShown(), "with the Purchase line")
    T.eq(pv:GetParent(), bwin, "the button is a child of the window")
    T.check(costText.text:find("Free", 1, true) and not costText.text:find("0", 1, true), "a cost of 0 reads Free: " .. tostring(costText.text))
    T.eq(BS.Cost({ next = 1 }), 0, "the price is 0 and that is a price")
    T.check(pv.points[1][1] == "TOPRIGHT" and pv.points[1][2] == note() and pv.points[1][3] == "BOTTOMRIGHT", "under the note, right-aligned")
    T.check(BW.Grid().height >= note():GetStringHeight() + 8 + pv:GetHeight(), "the grid is tall enough for note and button")
    -- Which of the game's buttons: neither shown, the panel's first.
    promptButton:Hide()
    panelButton:Hide()
    BS.Update()
    T.eq(pv:GetAttribute("type"), "click", "type click")
    T.eq(pv:GetAttribute("clickbutton"), panelButton, "neither shown: the bank panel's button")
    -- Only the prompt's shown (a bank with nothing bought): that one.
    panelButton:Hide()
    promptButton:Show()
    BS.Update()
    T.eq(pv:GetAttribute("clickbutton"), promptButton, "only the prompt's shown: the prompt's button")
    -- Both shown: the first.
    panelButton:Show()
    BS.Update()
    T.eq(pv:GetAttribute("clickbutton"), panelButton, "both shown: the bank panel's")
    -- Only the panel's shown.
    promptButton:Hide()
    BS.Update()
    T.eq(pv:GetAttribute("clickbutton"), panelButton, "only the panel's shown: the panel's")
    -- Neither shown, the panel's missing: the prompt's.
    panelButton:Hide()
    _G.BankPanel.PurchaseButton = nil
    BS.Update()
    T.eq(pv:GetAttribute("clickbutton"), promptButton, "neither shown, no panel button: the prompt's")
    _G.BankPanel.PurchaseButton = panelButton
    promptButton:Show()
    BS.Update()
    -- Free is a price: tooltip, no "can't buy".
    pv.scripts.OnEnter(pv)
    T.check(GameTooltip:Text():find("Free", 1, true) and GameTooltip:Text():find("The game asks you to confirm.", 1, true),
        "the tooltip says Free and that the game asks: " .. GameTooltip:Text())
    T.check(GameTooltip:Text():find("Open your bank", 1, true) and not GameTooltip:Text():find("bank bag slot", 1, true),
        "the empty view's tooltip says it opens the bank: " .. GameTooltip:Text())
    pv.scripts.OnLeave(pv)
    -- Nothing from the addon calls the purchase; a click is the game's.
    pv:Click()
    T.eq(S.calls, 0, "PurchaseBankTab never called")
    -- Combat: greyed, no attributes, nothing protected.
    T.world.secureCalls = {}
    T.enterCombat()
    T.check(pv:IsShown() and pv.off and pv:GetAttribute("type") == nil and pv:GetAttribute("clickbutton") == nil, "combat: greyed, no attributes")
    T.eq(#T.world.secureCalls, 0, "no protected call in combat")
    T.leaveCombat()
    T.check(not pv.off and pv:GetAttribute("type") == "click", "after combat: on again")
    -- Away from the banker and back.
    T.banker(false)
    T.check(not pv:IsShown(), "the bank closed: no button")
    T.banker(true)
    T.check(pv:IsShown() and not pv.off, "and back")
    -- Not buyable: the line is gone and the old note says what to do.
    S.canPurchase = false
    BS.Draw()
    T.check(not pv:IsShown(), "the bank can't buy: no line")
    T.check(findText(bwin, "You have no bank tabs yet. Buy one in the game's bank, which shows next to this window unless you picked Fathom's bank alone under Bags in /fathom.") ~= nil, "the old note is back")
    S.canPurchase = true
    BS.Draw()
    T.check(pv:IsShown() and note(), "and the line again")
    -- The purchase, done by the game: the empty view gives way to the bank.
    T.world.bags[6] = bag(48, {})
    S.answer()
    T.check(not Bank.GetViews()[1].empty, "the empty view gives way at once, before the throttle")
    T.advance(Bank.THROTTLE)
    T.eq(#S.bought, 1, "(the game bought tab 1)")
    T.eq(table.concat(Bank.GetViews()[1].bags, ","), "6", "the views are read again: the bank itself")
    T.check(not Bank.GetViews()[1].empty, "(no longer the empty view)")
    T.eq(BW.slots, 48, "the one-grid bank shows")
    T.check(not pv:IsShown() and not costText:IsShown(), "the Purchase line is gone")
    T.check(note() == nil or not note():IsShown(), "and so is the note")
    T.check(BS.Toggle():IsShown(), "the bag slots icon is there")
    BS.Toggle():Click()
    T.check(BS.Row():IsShown(), "the row shows")
    T.eq(BS.Buttons()[1].bag, 7, "with the bank bag slots")
    T.check(BS.Buttons()[1].locked and BS.Buttons()[1].next, "the next one is the Purchase line's, as before")
    T.eq(S.calls, 0, "still no PurchaseBankTab call")
    T.banker(false)
    -- No warband bank at all: the empty view is the only one, no tab row.
    F, ns = setup({ before = function()
        firstForever()
        S = T.bagSlotBank({ noTabs = true })
        T.world.bags[6] = { size = 0 }
        T.world.bags[7], T.world.bags[8] = { size = 0 }, { size = 0 }
        for i = 1, 5 do Enum.BagIndex["AccountBankTab_" .. i] = nil end
    end })
    BW, Bank, BS = ns.BankWindow, ns.Bank, ns.BankSlots
    T.banker(true)
    bwin = BW.Frame()
    T.eq(#Bank.GetViews(), 1, "no warband: the empty view alone")
    T.check(Bank.GetViews()[1].empty, "(the empty one)")
    T.check(findText(bwin, "Your bank isn't open yet.") ~= nil, "it says the bank isn't open")
    T.check(BS.Purchase():IsShown(), "with the Purchase line")
    T.check(not (Bank.TabButtons()[1] and Bank.TabButtons()[1]:IsShown()), "and no tab row")
    T.banker(false)
    -- Another client: the old note, unchanged.
    F, ns = setup({})
    T.banker(true)
    ns.BankWindow.Frame()
    T.check(findText(ns.BankWindow.Frame(), "Your bank isn't open yet.") == nil, "not a bag-slot bank: no such line")
    T.banker(false)
end

T.done("bank")
