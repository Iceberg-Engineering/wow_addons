-- Bags (roadmap R3.2, review finding R3-2): right-click on a bag item at a
-- banker stores it in the bank in every bank choice, and never uses or
-- equips it. The game's click and bank are modelled on the 12.x source in
-- tests/lib/containerclick.lua: the game's right-click passes
-- BankFrame:GetActiveBankType(), which is nil until the game's BankFrame
-- has run its OnShow, and a hidden BankFrame never does.
local T = dofile("tests/lib/wow.lua")
-- Every game frame this suite hides is checked against what its code calls
-- on its parent (tests/lib/parents.lua), before each reset and at the end.
T.auditHeld = true
local Click = dofile("tests/lib/containerclick.lua")
-- Only real widget methods (Deposit.Supported asks for three by name).
T.strictFrames = true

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
    Click.install(T)
end

local function item(id, name, extra)
    local it = { itemID = id, name = name, quality = 1, stackCount = 1, icon = 1000 + id, sellPrice = 0 }
    for k, v in pairs(extra or {}) do it[k] = v end
    return it
end
local function bag(size, items)
    items = items or {}
    items.size = size
    return items
end

local function bagsWorld()
    T.world.bags = {
        [0] = bag(16, {
            [1] = item(118, "Minor Healing Potion", { stackCount = 5, classID = 0 }),
            [2] = item(2488, "Gladius", { classID = 2, equipLoc = "INVTYPE_WEAPON" }),
            [3] = item(4540, "Tough Hunk of Bread", { classID = 0 }),
            [4] = item(6948, "Hearthstone", { classID = 15 }),
            [5] = item(9001, "Tome of Learning", { classID = 0 }),
            [6] = item(9002, "Bought Today", { classID = 4, equipLoc = "INVTYPE_HEAD" }),
        }),
        [1] = bag(10), [2] = { size = 0 }, [3] = { size = 0 }, [4] = { size = 0 }, [5] = bag(8),
        [6] = bag(98, { [1] = item(7001, "Copper Ore", { stackCount = 12, classID = 7 }) }),
        [7] = bag(98),
        [8] = { size = 0 }, [9] = { size = 0 }, [10] = { size = 0 }, [11] = { size = 0 },
        [12] = bag(98, { [1] = item(7004, "Heirloom Sword", { classID = 2 }) }),
        [13] = { size = 0 },
    }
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
-- Where an item is now: "bag:slot", or nil.
local function whereIs(name)
    for b, list in pairs(T.world.bags) do
        for slot, it in pairs(list) do
            if type(slot) == "number" and type(it) == "table" and it.name == name then return b .. ":" .. slot end
        end
    end
end

local F, ns = setup()
local W, BW, Bank, Deposit = ns.Window, ns.BankWindow, ns.Bank, ns.Deposit
local P = ns.Item.parts
local bankEntry = entry(F, "Bank shown")

---------------------------------------------------------------------------
-- The model: what the 12.x source does with and without the game's bank
---------------------------------------------------------------------------
T.eq(BankFrame:GetActiveBankType(), nil, "the game's bank has no bank type before its OnShow")
T.check(not BankFrame.BankPanel:IsShown(), "its BankPanel is hidden (BankFrame.xml)")
T.check(Deposit.Supported(), "this client can make a right-click-only frame")

---------------------------------------------------------------------------
-- Both (the default): the game's bank shows and its click deposits
---------------------------------------------------------------------------
T.eq(ns.BankWhich(), "both", "both by default")
T.banker(true)
T.check(BankFrame:IsVisible(), "the game's bank shows")
T.eq(BankFrame:GetActiveBankType(), 0, "its OnShow picked the character bank")
T.check(W.IsShown(), "Fathom's bags open")
T.check(not Deposit.active, "no catchers: the game's click works")
local potion = W.Button(0, 1)
-- (R4-P3) "Both" never shows a catcher, so none is made, and the modifier
-- keys are not followed.
T.eq(P[potion].catch, nil, "no catcher made for the bag slot")
T.check(not Deposit.Made(), "none made at all")
T.check(not Deposit.watcher:IsEventRegistered("MODIFIER_STATE_CHANGED"), "MODIFIER_STATE_CHANGED not registered")
T.eq(T.mouseClick(potion, "RightButton"), "game", "the right-click is the game's")
T.eq(T.lastUse(), "deposit:0", "and stores the potion in the character bank")
T.check(T.world.useLog[#T.world.useLog].secure, "from the game's own code")
T.eq(whereIs("Minor Healing Potion"), "6:2", "in the first free slot of the character tabs")
-- The game's bank on its warband tab: the game's click follows it.
BankFrame:SetTab(2)
T.eq(T.mouseClick(W.Button(0, 3), "RightButton"), "game", "still the game's click")
T.eq(T.lastUse(), "deposit:2", "into the warband bank the game's window shows")
BankFrame:SetTab(1)
T.banker(false)
T.eq(#T.world.consumed, 0, "nothing used")

---------------------------------------------------------------------------
-- The game's: the same through the game's bank
---------------------------------------------------------------------------
bankEntry.set("game")
T.banker(true)
T.check(BankFrame:IsVisible() and not Deposit.active, "the game's bank, no catchers")
W.SetShown(true)
T.eq(T.mouseClick(W.Button(0, 2), "RightButton"), "game", "the game's click")
T.eq(T.lastUse(), "deposit:0", "the Gladius goes into the bank, not onto the character")
T.banker(false)
T.eq(#T.world.consumed, 0, "nothing used or equipped")

---------------------------------------------------------------------------
-- Fathom's alone: the game's bank hidden, Fathom's catcher deposits
---------------------------------------------------------------------------
bankEntry.set("fathom")
T.check(BankFrame:GetParent() ~= UIParent, "the game's bank hidden")
-- (Fresh bread and a new Gladius: the first ones are in the bank now.)
T.world.bags[0][2] = item(2489, "Gladius", { classID = 2, equipLoc = "INVTYPE_WEAPON" })
T.world.bags[0][3] = item(4540, "Tough Hunk of Bread", { classID = 0 })
T.banker(true)
T.check(BankFrame:IsShown() and not BankFrame:IsVisible(), "shown to the game, never visible")
-- (It ran its OnShow while it was visible earlier; the stale tab is still
-- there, but Fathom's click doesn't read it.)
T.check(Deposit.active, "catchers up at the banker")
-- (R4-P3) Made when the game's bank was hidden (out of combat): one per
-- bag slot.
local catchers, slots = 0, 0
W.EachButton(function(b)
    slots = slots + 1
    if P[b].catch then catchers = catchers + 1 end
end)
T.check(Deposit.Made() and slots > 0 and catchers == slots, ("a catcher for every bag slot (%d of %d)"):format(catchers, slots))
T.check(Deposit.watcher:IsEventRegistered("MODIFIER_STATE_CHANGED"), "the modifier keys followed now")
T.check(W.IsShown() and BW.IsShown(), "Fathom's bags and bank open")
local bread = W.Button(0, 4)
local c = P[bread].catch
T.check(c:IsVisible(), "over each bag slot")
T.check(c:GetFrameLevel() > bread:GetFrameLevel(), "above the item button")
T.eq(c:IsMouseMotionEnabled(), false, "pointing passes to the item button (its tooltip)")
T.eq(table.concat({ c:GetPassThroughButtons() }, ","), "LeftButton,MiddleButton,Button4,Button5",
    "every click but the right one passes through")
T.eq(table.concat(c.clicks, ","), "RightButtonUp", "registered for right-click only")
T.eq(c:GetParent(), bread, "a child of the slot, as Fathom's overlay")
local templateClicks = T.world.templateClicks
local n = #T.world.useLog
T.eq(T.mouseClick(W.Button(0, 3), "RightButton"), "addon", "the right-click goes to Fathom's catcher")
T.eq(T.world.templateClicks, templateClicks, "the game's click code never runs for it")
T.eq(T.lastUse(n), "deposit:0", "the bread is stored in the character bank")
local e = T.world.useLog[#T.world.useLog]
T.check(not e.secure and e.bankType == 0, "by Fathom, with the bank type")
T.eq(T.world.bags[0][3], nil, "out of the bags")
T.eq(T.world.bags[6][4].name, "Tough Hunk of Bread", "into the bank's first free slot")
-- A left click is the game's: pick up, drag, drop.
n = #T.world.useLog
T.eq(T.mouseClick(W.Button(0, 4), "LeftButton"), "game", "left-click passes through")
T.eq(T.world.pickups[#T.world.pickups], "0:4", "and picks the item up")
T.eq(T.mouseClick(W.Button(0, 4), "MiddleButton"), "unregistered", "the middle button reaches it too (which takes no middle click)")
T.eq(#T.world.useLog, n, "nothing used")
-- The warband tab shown in Fathom's window: into the warband bank.
for i, v in ipairs(Bank.GetViews()) do if v.kind == "account" then Bank.ShowView(i) end end
T.eq(Deposit.BankType(), 2, "the warband tab shown")
T.mouseClick(W.Button(0, 2), "RightButton")
T.eq(T.lastUse(), "deposit:2", "the Gladius goes into the warband bank")
T.eq(T.world.bags[12][3].name, "Gladius", "on a warband tab")
-- A refundable item is not stored in the warband bank (that ends the
-- refund; the game asks first).
_G.ItemLocation = { CreateFromBagAndSlot = function(_, b, s) return { bag = b, slot = s } end }
C_Item.CanBeRefunded = function(loc) return loc.bag == 0 and loc.slot == 6 end
n = #T.world.useLog
T.mouseClick(W.Button(0, 6), "RightButton")
T.eq(#T.world.useLog, n, "a refundable item stays")
T.check(printed():find("can still be refunded", 1, true), "says why: " .. printed())
T.eq(whereIs("Bought Today"), "0:6", "in the bags")
Bank.ShowView(1)
T.mouseClick(W.Button(0, 6), "RightButton")
T.eq(T.lastUse(n), "deposit:0", "the character bank takes it (no refund lost)")
_G.ItemLocation, C_Item.CanBeRefunded = nil, nil
-- A modifier held: the catchers hide, so a modified right-click is the
-- game's (socket, split stack, links, dress-up), which never deposits.
n = #T.world.useLog
local modified = T.world.modifiedClicks
-- Through IsModifierKeyDown (the client's), then through the three
-- keys one by one (a client without it); the left and the right key.
local realModifier = _G.IsModifierKeyDown
local modifierAsked = 0
local function spyModifier(...)
    modifierAsked = modifierAsked + 1
    return realModifier(...)
end
for _, how in ipairs({ "IsModifierKeyDown", "each key" }) do
    _G.IsModifierKeyDown = how == "IsModifierKeyDown" and spyModifier or nil
    modifierAsked = 0
    for _, key in ipairs({ "shift", "ctrl", "alt" }) do
        for _, side in ipairs({ "left", "right" }) do
            local what = how .. ", " .. side .. " " .. key
            T.world.mods[key] = side
            T.fire("MODIFIER_STATE_CHANGED", key, 1)
            T.check(Deposit.active and not P[W.Button(0, 5)].catch:IsShown(), what .. " held: the catchers hide")
            T.eq(T.mouseClick(W.Button(0, 5), "RightButton"), "game", what .. ": the right-click is the game's")
            T.world.mods[key] = nil
            T.fire("MODIFIER_STATE_CHANGED", key, 0)
            T.check(P[W.Button(0, 5)].catch:IsShown(), what .. " let go: back")
        end
    end
    if how == "IsModifierKeyDown" then
        T.check(modifierAsked > 0, "the client's IsModifierKeyDown is asked (" .. modifierAsked .. " times)")
    end
end
_G.IsModifierKeyDown = realModifier
T.eq(T.world.modifiedClicks, modified + 12, "each to the game's OnModifiedClick")
T.eq(#T.world.useLog, n, "none uses or stores the item")
-- A modifier the event hasn't told of yet: the catcher takes the click and
-- does nothing.
T.world.mods.shift = true
T.eq(T.mouseClick(W.Button(0, 5), "RightButton"), "addon", "(the event not yet heard)")
T.world.mods.shift = false
T.eq(#T.world.useLog, n, "nothing used or stored")
T.eq(whereIs("Tome of Learning"), "0:5", "the tome is not learned")
-- A release the game never told of (Alt let go in another window after
-- Alt-Tab): the watch brings the catchers back on the next frame.
T.check(not Deposit.Watching(), "no OnUpdate while the catchers show")
T.world.mods.alt = true
T.fire("MODIFIER_STATE_CHANGED", "LALT", 1)
T.check(not P[W.Button(0, 5)].catch:IsShown(), "alt held: hidden")
T.check(Deposit.Watching(), "watched while hidden by a modifier")
local onUpdate = Deposit.watcher:GetScript("OnUpdate")
onUpdate(Deposit.watcher, 0.016)
T.check(not P[W.Button(0, 5)].catch:IsShown(), "still held: still hidden")
T.world.mods.alt = false -- (no event)
onUpdate(Deposit.watcher, 0.016)
T.check(P[W.Button(0, 5)].catch:IsShown(), "back on the next frame")
T.check(not Deposit.Watching(), "and the OnUpdate is gone")
T.eq(T.mouseClick(W.Button(0, 5), "RightButton"), "addon", "a plain right-click is Fathom's")
T.eq(T.lastUse(n), "deposit:0", "and stores the tome")
T.world.bags[0][5] = item(9001, "Tome of Learning", { classID = 0 })
n = #T.world.useLog
-- And as the bag window shows.
T.world.mods.ctrl = true
T.fire("MODIFIER_STATE_CHANGED", "LCTRL", 1)
W.SetShown(false)
T.world.mods.ctrl = false -- (no event)
W.SetShown(true)
T.check(P[W.Button(0, 5)].catch:IsShown(), "back as the bag window shows")
-- The banker closing with a modifier held ends the watch.
T.world.mods.shift = true
T.fire("MODIFIER_STATE_CHANGED", "LSHIFT", 1)
T.check(Deposit.Watching(), "(watching)")
T.banker(false)
T.check(not Deposit.Watching(), "no OnUpdate away from the banker")
T.world.mods.shift = false
T.fire("MODIFIER_STATE_CHANGED", "LSHIFT", 0)
T.banker(true)
W.SetShown(true)
-- In combat too (plain frames), with no protected call.
T.enterCombat()
T.world.mods.shift = true
T.fire("MODIFIER_STATE_CHANGED", "LSHIFT", 1)
T.check(not P[W.Button(0, 5)].catch:IsShown(), "hidden with shift in combat")
T.world.mods.shift = false
T.fire("MODIFIER_STATE_CHANGED", "LSHIFT", 0)
T.check(P[W.Button(0, 5)].catch:IsShown(), "and back")
T.eq(#T.world.secureCalls, 0, "no protected call")
T.leaveCombat()
-- An empty slot: nothing.
T.mouseClick(W.Button(1, 1), "RightButton")
T.eq(#T.world.useLog, n, "nothing for an empty slot")
-- The bank window's slots are the game's: right-click brings an item back.
local ore = BW.Button(6, 1)
T.eq(P[ore].catch, nil, "no catcher on bank slots")
T.eq(T.mouseClick(ore, "RightButton"), "game", "the game's click")
T.eq(T.lastUse(), "withdraw", "the ore comes back to the bags")
T.eq(whereIs("Copper Ore"), "0:1", "into the first free bag slot")
-- Combat: nothing is called, and the item isn't used.
T.enterCombat()
T.check(Deposit.active, "catchers stay in combat")
n = #T.world.useLog
T.eq(T.mouseClick(W.Button(0, 5), "RightButton"), "addon", "the catcher takes the click in combat")
T.eq(#T.world.useLog, n, "no UseContainerItem in combat")
T.eq(#T.world.secureCalls, 0, "no protected call in combat")
T.check(printed():find("Fathom doesn't move items into the bank in combat.", 1, true), "says why: " .. printed())
T.eq(whereIs("Tome of Learning"), "0:5", "the tome is not used")
T.leaveCombat()
T.mouseClick(W.Button(0, 5), "RightButton")
T.eq(T.lastUse(n), "deposit:0", "after combat it is stored")
-- The banker closes: catchers go, and right-click uses items again.
T.banker(false)
T.check(not Deposit.active, "no catchers away from the banker")
T.check(not P[W.Button(0, 1)].catch:IsShown(), "hidden")
T.check(not Deposit.watcher:IsEventRegistered("MODIFIER_STATE_CHANGED"), "and the modifier keys no longer followed")
W.SetShown(true)
T.world.bags[0][7] = item(4541, "Freshly Baked Bread", { classID = 0 })
W.Refresh()
n = #T.world.useLog
T.eq(T.mouseClick(W.Button(0, 7), "RightButton"), "game", "the game's click away from the banker")
T.eq(T.lastUse(n), "used", "eats the bread, as it should")
W.SetShown(false)
-- In combat at the banker's close, the catchers still go.
T.banker(true)
T.enterCombat()
T.banker(false)
T.check(not Deposit.active and not P[W.Button(0, 1)].catch:IsShown(), "hidden in combat too")
T.leaveCombat()
-- A bag that grows at the banker: its new slots get catchers, shown.
T.banker(true)
T.world.bags[1] = bag(12)
T.bagUpdate(1)
T.nextFrame()
T.check(W.Button(1, 12) and P[W.Button(1, 12)].catch:IsShown(), "a new slot's catcher shows at once")
-- The game's bank picked back at the banker: it shows, catchers go.
bankEntry.set("game")
T.check(BankFrame:IsVisible() and not Deposit.active, "the game's bank back: no catchers")
T.check(not P[W.Button(0, 1)].catch:IsShown(), "hidden")
T.banker(false)
bankEntry.set("fathom")
-- A banker opened in combat: the catchers are up at once.
T.enterCombat()
T.banker(true)
T.check(Deposit.active and P[W.Button(0, 1)].catch:IsShown(), "catchers up at a banker opened in combat")
T.banker(false)
T.leaveCombat()
-- A catcher left showing away from the banker (it can't be: a guard)
-- stores nothing and hides.
W.SetShown(true)
P[W.Button(0, 4)].catch:Show()
n = #T.world.useLog
T.eq(T.mouseClick(W.Button(0, 4), "RightButton"), "addon", "(a stray catcher)")
T.eq(#T.world.useLog, n, "stores nothing away from the banker")
T.check(not P[W.Button(0, 4)].catch:IsShown(), "and hides")
W.SetShown(false)

---------------------------------------------------------------------------
-- Neither: no bank window, but the bags opened by key still store
---------------------------------------------------------------------------
bankEntry.set("none")
T.check(BankFrame:GetParent() ~= UIParent, "the game's bank hidden")
T.banker(true)
T.check(not BW.IsShown(), "no bank window")
T.check(Deposit.active, "catchers up")
W.SetShown(true)
T.world.bags[0][9] = item(4543, "Mulgore Spice Bread", { classID = 0 })
W.Refresh()
n = #T.world.useLog
T.eq(T.mouseClick(W.Button(0, 9), "RightButton"), "addon", "Fathom's catcher")
T.eq(T.lastUse(n), "deposit:0", "into the character bank")
T.banker(false)
-- A warband banker, where the character bank can't be used: as the game's
-- bank picks its first tab it can use, the warband bank.
T.world.bankUnusable[0] = true
T.banker(true, 68)
T.check(Deposit.active, "catchers up at the warband banker")
T.eq(Deposit.BankType(), 2, "the warband bank")
T.world.bags[0][9] = item(4545, "Warbound Trinket", { classID = 4 })
W.Refresh()
n = #T.world.useLog
T.mouseClick(W.Button(0, 9), "RightButton")
T.eq(T.lastUse(n), "deposit:2", "stored in the warband bank")
T.banker(false, 68)
-- Neither bank usable (R4-S1): Fathom says so and sends nothing, so the
-- item is never used or equipped. A warband banker before the warband
-- bank is bought: the banker gives access (CanUseBank true), but no
-- warband tab is bought (FetchNumPurchasedBankTabs 0).
local savedTabs = {}
for id = 12, 16 do savedTabs[id], T.world.bags[id] = T.world.bags[id], { size = 0 } end
T.banker(true, 68)
T.eq(C_Bank.CanUseBank(2), true, "(the banker gives access to the warband bank)")
T.eq(C_Bank.FetchNumPurchasedBankTabs(2), 0, "(but none of its tabs is bought)")
T.world.bags[0][9] = item(4547, "Unbound Cloak", { classID = 4 })
W.Refresh()
n = #T.world.useLog
T.eq(T.mouseClick(W.Button(0, 9), "RightButton"), "addon", "no tab bought: Fathom's catcher takes the click")
T.eq(#T.world.useLog, n, "no tab bought: nothing sent to the game")
T.eq(whereIs("Unbound Cloak"), "0:9", "no tab bought: the cloak stays in the bags, not equipped")
T.check(printed():find("can't be used here", 1, true), "no tab bought: says why: " .. printed())
T.banker(false, 68)
for id = 12, 16 do T.world.bags[id] = savedTabs[id] end
-- The warband bank locked (FetchBankLockedReason not nil, as the game's
-- BankPanelMixin:IsBankTypeLocked has it).
T.world.bankLocked[2] = 1 -- Enum.BankLockedReason.NoAccountInventoryLock
T.banker(true, 68)
n = #T.world.useLog
T.mouseClick(W.Button(0, 9), "RightButton")
T.eq(#T.world.useLog, n, "locked: nothing sent to the game")
T.eq(whereIs("Unbound Cloak"), "0:9", "locked: the cloak stays in the bags")
T.banker(false, 68)
-- A secret lock reason and tab count: unknown, so usable.
T.world.bankLocked[2] = nil
local fetchCount, fetchLocked = C_Bank.FetchNumPurchasedBankTabs, C_Bank.FetchBankLockedReason
C_Bank.FetchNumPurchasedBankTabs = function() return T.Secret.new(0) end
C_Bank.FetchBankLockedReason = function() return T.Secret.new(1) end
T.banker(true, 68)
n = #T.world.useLog
T.mouseClick(W.Button(0, 9), "RightButton")
T.eq(T.lastUse(n), "deposit:2", "secret answers: stored in the warband bank")
T.banker(false, 68)
C_Bank.FetchNumPurchasedBankTabs, C_Bank.FetchBankLockedReason = fetchCount, fetchLocked
-- The banker gives access to neither bank (CanUseBank false for both).
T.world.bankUnusable[2] = true
T.banker(true, 68)
T.check(Deposit.active, "catchers up at a banker with no usable bank")
T.world.bags[0][9] = item(4546, "Unbound Ring", { classID = 4 })
W.Refresh()
n = #T.world.useLog
T.eq(T.mouseClick(W.Button(0, 9), "RightButton"), "addon", "Fathom's catcher takes the click")
T.eq(#T.world.useLog, n, "nothing sent to the game")
T.eq(whereIs("Unbound Ring"), "0:9", "the ring stays in the bags, not equipped")
T.check(printed():find("can't be used here", 1, true), "says why: " .. printed())
T.banker(false, 68)
T.world.bankUnusable[0], T.world.bankUnusable[2] = nil, nil
-- No answer from CanUseBank: usable, as the game's click would send it,
-- and nil is never handed to issecretvalue (its argument is not nilable).
local canUseBank = C_Bank.CanUseBank
C_Bank.CanUseBank = function() return nil end
T.world.strictIsSecret = true
local nilCalls = T.world.isSecretNilCalls
T.banker(true)
n = #T.world.useLog
T.mouseClick(W.Button(0, 9), "RightButton")
T.eq(T.lastUse(n), "deposit:0", "no answer: stored in the character bank")
T.eq(T.world.isSecretNilCalls, nilCalls, "issecretvalue never given nil")
T.world.strictIsSecret = false
C_Bank.CanUseBank = canUseBank
T.banker(false)
-- A secret answer from CanUseBank (R4.9): unknown, so usable, and the item
-- is stored. Deposit.lua checks each answer as the call returns it, never
-- naming the raw value first: under Secret.strictNil a local holding the
-- secret compared with nil raises, as a client that refuses secret == nil
-- would.
C_Bank.CanUseBank = function() return T.Secret.new(false) end
T.world.strictIsSecret = true
nilCalls = T.world.isSecretNilCalls
local unhook = T.Secret.strictNil("Fathom_Bags/Deposit%.lua$")
T.banker(true)
T.world.bags[0][9] = item(4548, "Unbound Charm", { classID = 4 })
W.Refresh()
n = #T.world.useLog
local okClick, why = pcall(T.mouseClick, W.Button(0, 9), "RightButton")
unhook()
T.check(okClick, "a secret CanUseBank: no secret compared with nil: " .. tostring(why))
T.eq(T.lastUse(n), "deposit:0", "a secret CanUseBank: the charm is stored in the character bank")
T.eq(T.world.isSecretNilCalls, nilCalls, "a secret CanUseBank: issecretvalue never given nil")
T.world.strictIsSecret = false
C_Bank.CanUseBank = canUseBank
T.banker(false)
T.banker(true)
T.eq(Deposit.BankType(), 0, "the character bank again at a banker")
T.banker(false)
W.SetShown(false)

---------------------------------------------------------------------------
-- The game's bags showing: the game's bank is not hidden
---------------------------------------------------------------------------
bankEntry.set("fathom")
ns.SetWhich("both")
T.eq(ns.BankWhich(), "fathom", "the bank choice is kept")
T.check(not ns.BankHidesGame(), "but the game's bags show, so the game's bank does too")
T.eq(BankFrame:GetParent(), UIParent, "put back")
ns.host:GetDB().bankPoint = nil
T.advance(1) -- (a new moment: no bag key press heard at this time)
T.banker(true)
T.check(BankFrame:IsVisible() and not Deposit.active, "the game's bank deposits")
T.eq(BankFrame:GetActiveBankType(), 0, "with its bank type")
T.eq(BW.Frame().points[1][4], Bank.BESIDE_GAME, "Fathom's bank starts clear of the game's")
T.check(W.IsShown(), "the bags open")
ns.CloseBagsFor(Bank.OPENER)
T.check(W.IsShown(), "opened by the game's bank, not by Fathom's")
T.banker(false)
ns.SetWhich("game")
T.eq(BankFrame:GetParent(), UIParent, "the game's bags alone: the same")
T.banker(true)
T.check(BW.IsShown() and not W.IsShown(), "Fathom's bank opens, Fathom's bags don't")
T.eq(BW.Frame().points[1][4], Bank.BESIDE_GAME, "clear of the game's bank")
T.check(game.open, "the game's bags open (by the game's bank)")
T.banker(false)
ns.SetWhich("fathom")
T.check(BankFrame:GetParent() ~= UIParent, "Fathom's bags alone: hidden again")
local page = {}
for _, o in ipairs(F.settingsPages.Bags.options) do if o.type == "text" then page[#page + 1] = o.text end end
T.check(table.concat(page, " "):find("hides only while the game's bags are hidden too", 1, true), "the page says so")
T.check(table.concat(page, " "):find("never uses or equips it", 1, true), "and what right-click does")

---------------------------------------------------------------------------
-- Picked at the banker: until the game's bank hides, its click works
---------------------------------------------------------------------------
bankEntry.set("game")
T.banker(true)
bankEntry.set("fathom")
T.check(Bank.IsHidePending(), "the game's bank hides when the banker closes")
T.check(not Deposit.active, "no catchers while it shows")
W.SetShown(true)
T.world.bags[0][10] = item(4544, "Homemade Cherry Pie", { classID = 0 })
W.Refresh()
n = #T.world.useLog
T.eq(T.mouseClick(W.Button(0, 10), "RightButton"), "game", "the game's click")
T.eq(T.lastUse(n), "deposit:0", "stores it")
T.banker(false)
BankFrame:Hide()
T.advance(0)
T.check(BankFrame:GetParent() ~= UIParent, "hidden once the game hid it")
T.check(not Deposit.active, "no catchers away from the banker")
T.banker(true)
T.check(Deposit.active, "and up at the next banker")
T.banker(false)
W.SetShown(false)

---------------------------------------------------------------------------
-- No fields written on the game's buttons
---------------------------------------------------------------------------
local MOCK = { kind = 1, name = 1, parent = 1, shown = 1, scripts = 1, events = 1, attributes = 1, points = 1,
    children = 1, alpha = 1, width = 1, height = 1, hooks = 1, secretAspects = 1, template = 1, id = 1, level = 1,
    clicks = 1 } -- (clicks: the template's own RegisterForClicks, in the mock)
local extra = {}
for k in pairs(W.Button(0, 1)) do if not MOCK[k] and not T.containerItemOwn(W.Button(0, 1), k) then extra[#extra + 1] = tostring(k) end end
T.eq(table.concat(extra, ","), "", "no fields written on a bag slot")
T.eq(W.Button(0, 1).hooks.OnClick, nil, "its click not hooked")
local bankFields = {}
for k in pairs(BankFrame.BankPanel) do if not MOCK[k] then bankFields[#bankFields + 1] = tostring(k) end end
table.sort(bankFields)
T.eq(table.concat(bankFields, ","), "GetActiveBankType,SetBankType,bankType",
    "the game's bank type is only ever the game's (set in its OnShow)")

---------------------------------------------------------------------------
-- A client that can't make a right-click-only frame: the bank stays
---------------------------------------------------------------------------
F, ns = setup({ before = function()
    T.world.sv.FathomDB = { global = { Bags = { bank = { enabled = true, hideGame = true } } } }
end })
T.check(ns.Deposit.Supported(), "(supported)")
T.check(BankFrame:GetParent() ~= UIParent, "Fathom's alone from the saved choice hides it")
-- The bug itself (R3-2): in a session where the game's bank never showed,
-- the game's click has no bank type and uses the item.
T.banker(true)
T.eq(BankFrame:GetActiveBankType(), nil, "no bank type: its OnShow never ran")
T.eq(T.world.bankFrameShows, 0, "(never visible)")
for _, p in pairs(ns.Item.parts) do if p.catch then p.catch:Hide() end end
T.eq(T.mouseClick(ns.Window.Button(0, 1), "RightButton"), "game", "without the catcher (hidden by hand)")
T.eq(T.lastUse(), "used", "the game's click drinks the potion")
T.eq(T.world.consumed[1], "Minor Healing Potion", "gone")
ns.Deposit.Update()
T.eq(T.mouseClick(ns.Window.Button(0, 2), "RightButton"), "addon", "with it")
T.eq(T.lastUse(), "deposit:0", "the Gladius is stored, not equipped")
T.banker(false)
local realSupported = ns.Deposit.Supported
ns.Deposit.Supported = function() return false end
ns.Apply()
T.eq(BankFrame:GetParent(), UIParent, "without catchers the game's bank is not hidden")
T.banker(true)
T.eq(T.mouseClick(ns.Window.Button(0, 3), "RightButton"), "game", "the game's click")
T.eq(T.lastUse(), "deposit:0", "stores the item through the game's bank")
T.banker(false)
ns.Deposit.Supported = realSupported

---------------------------------------------------------------------------
-- An older client: no bank type at all; right-click stores in the bank
---------------------------------------------------------------------------
local function classic()
    for i = 1, 6 do Enum.BagIndex["CharacterBankTab_" .. i] = nil end
    for i = 1, 5 do Enum.BagIndex["AccountBankTab_" .. i] = nil end
    Enum.BagIndex.Bank = -1
    Enum.BagIndex.Reagentbank = -3
    rawset(Enum, "BankType", nil)
    rawset(Enum, "PlayerInteractionType", nil)
    _G.NUM_BANKBAGSLOTS = 7
    _G.C_Bank = nil
    _G.CloseBankFrame = function() if T.world.bankOpen then T.banker(false) end end
    _G.IsReagentBankUnlocked = function() return true end
    T.world.bags[-1] = bag(24)
    T.world.bags[-3] = bag(98)
    for b = 6, 12 do T.world.bags[b] = { size = 0 } end
    T.world.sv.FathomDB = { global = { Bags = { bank = { enabled = true, hideGame = true } } } }
end
F, ns = setup({ before = classic })
T.check(BankFrame:GetParent() ~= UIParent, "the game's bank hidden")
T.banker(true)
T.check(not ns.Deposit.active, "no catchers on an older client")
for i, v in ipairs(ns.Bank.GetViews()) do if v.kind == "reagent" then ns.Bank.ShowView(i) end end
n = #T.world.useLog
T.eq(T.mouseClick(ns.Window.Button(0, 1), "RightButton"), "game", "the game's click")
T.eq(T.lastUse(n), "deposit:bank", "stores the potion in the bank (the reagent bank only through the game's tab)")
T.eq(#T.world.consumed, 0, "nothing used")
T.banker(false)
_G.IsReagentBankUnlocked = nil

T.done("bankdeposit")
