-- Fettle_Bags: right-click at a banker stores the item when the game's bank
-- is hidden (roadmap R3.2, review finding R3-2).
--
-- What the 12.x source shows (Blizzard_UIPanels_Game/Mainline, live
-- 12.1.5; the forever branch loads its own Mainline copy of
-- ContainerFrame.lua with a Camelot override, and the click path is
-- identical): the item
-- button's right-click ends in
--   C_Container.UseContainerItem(bag, slot, nil, BankFrame:GetActiveBankType(), false)
-- and BankFrame:GetActiveBankType() is
--   self.BankPanel:IsShown() and self.BankPanel:GetActiveBankType() or nil.
-- BankPanel is hidden in its XML and gets a bank type only from SetTab,
-- which only BankFrameMixin:OnShow runs (SelectDefaultTab). Under Fettle's
-- hidden parent the game's bank is never visible, so its OnShow never runs:
-- the bank type is nil (or stale, from the last time the game's bank
-- showed), and with no bank type UseContainerItem uses or equips the item.
--
-- Writing the game's bank type (BankFrame:SetTab, BankPanel:SetBankType)
-- would write fields on a game frame from addon code, and every later
-- click would read them: the game's click would be tainted. So Fettle
-- doesn't make the game's click work. Instead, on Fettle's own bag slots,
-- a frame of Fettle's own (the catcher) lies over each item button while
-- the game's bank is hidden at a banker. It takes only right-clicks: its
-- mouse motion is off (pointing still reaches the item button, so its
-- tooltip shows) and left, middle and side clicks pass through to the item
-- button (SetPassThroughButtons), so picking up, dragging and dropping
-- stay the game's. A plain right-click on it calls
--   C_Container.UseContainerItem(bag, slot, nil, bankType, false)
-- from Fettle's code, out of combat only, with the bank type of the tab
-- shown in Fettle's bank window (the character bank, or the warband bank
-- on a warband tab). With Fettle's bank window closed (Neither) or empty,
-- it falls back as the game's bank does (SelectFirstAvailableTab): the
-- character bank if it can be used, else the warband bank (a warband
-- banker). The game's click code never runs for that click, so nothing of
-- the game's is read or written. While Shift, Ctrl or Alt is held the
-- catchers hide (MODIFIER_STATE_CHANGED; while hidden that way an
-- OnUpdate checks the keys each frame, so a release the game never told
-- of still brings them back), so a modified right-click is the
-- game's own (socketing, links, dress-up, split stack, and autoloot-toggle
-- opening a lootable item, the one modified click that acts); the game's
-- modified right-click never deposits. In combat a catcher does nothing
-- but say so: the bank can't be used in combat, and the catcher keeps the
-- click from using the item.
--
-- The catcher is a child of the item button (as Fettle's drawing overlay
-- is): no field of the button is written and no script hooked. Catchers
-- are made only once the game's 12.x bank is hidden (R4-P3: the bank
-- defaults to "both", where they never show): then, hidden, for every bag
-- window button there is, and from then on with each new one. Making one
-- calls SetPassThroughButtons, which the API docs mark HasRestrictions
-- (refused from addon code in combat), so they are made out of combat
-- only; the game's bank is hidden out of combat only too (Hide.ApplyBank),
-- so they exist before a banker can want them, even one first opened in
-- combat. Showing and hiding them (plain frames) works in combat.
-- MODIFIER_STATE_CHANGED is registered only while they are in use.
--
-- The bank window's own slots get no catcher: right-click on an item in
-- the bank brings it back to the bags with no bank type (the game's own
-- bank buttons call UseContainerItem(tab, slot) too).
--
-- Older clients (no bank tabs) need none: their right-click passes no
-- bank type, only "reagent bank open" (BankFrame.selectedTab == 2), and
-- stores the item in the bank whenever the bank is open.

local _, ns = ...
local host = ns.host
local L = host.L

local Deposit = {}
ns.Deposit = Deposit

Deposit.active = false -- catchers shown

-- Can this client make a frame that takes right-clicks only? (Without it a
-- catcher would also take left-clicks and pointing, so the game's bank is
-- not hidden at all: Bank.lua, ns.BankHidesGame.)
local supported
function Deposit.Supported()
    if supported == nil then
        local f = CreateFrame("Button")
        supported = type(f.SetPassThroughButtons) == "function" and type(f.SetMouseMotionEnabled) == "function"
            and type(f.SetMouseClickEnabled) == "function"
        f:Hide()
    end
    return supported
end

-- Catchers are needed while the game's 12.x bank is hidden at a banker.
function Deposit.Wanted()
    local Bank = ns.Bank
    return Bank.atBanker and Bank.IsModern() and ns.Hide.IsBankHidden() and Deposit.Supported() and true or false
end

-- Shift, Ctrl or Alt held: the click is a modified one, left to the game.
local function modifierDown()
    if IsModifierKeyDown then return IsModifierKeyDown() and true or false end
    return (IsShiftKeyDown and IsShiftKeyDown()) or (IsControlKeyDown and IsControlKeyDown())
        or (IsAltKeyDown and IsAltKeyDown()) or false
end

-- Catchers hidden by a modifier must come back even when the game never
-- says the key was let go (Alt released in another window after Alt-Tab):
-- else a plain right-click would reach the game's click with no bank
-- type. So while they are hidden that way (at a banker, a modifier held:
-- seconds at most), an OnUpdate on Fettle's own frame checks the keys
-- every frame; it is removed as soon as the catchers show or the banker
-- closes. No hook on the item buttons is needed for this.
local events = CreateFrame("Frame")
local function watch(on)
    events:SetScript("OnUpdate", on and Deposit.Resync or nil)
end

-- Catchers made so far: none until the game's bank is first hidden.
local made = false
function Deposit.Made() return made end

-- Give every bag window button its catcher, out of combat only: making
-- one calls SetPassThroughButtons, which the API docs mark
-- HasRestrictions (refused from addon code in combat).
local function makeAll()
    made = true
    for b, p in pairs(ns.Item.parts) do
        if p.deposit and not p.catch then p.catch = Deposit.NewCatcher(b) end
    end
end

-- Will catchers be wanted at a banker? The game's 12.x bank is hidden.
local function needed()
    return ns.Hide.IsBankHidden() and ns.Bank.IsModern() and Deposit.Supported() and true or false
end

-- Show or hide every catcher. Plain frames: shown and hidden in combat
-- too.
local shown = false
function Deposit.Update()
    local on = Deposit.Wanted()
    -- Made, hidden, as soon as the game's bank is hidden. That happens
    -- only out of combat (Hide.ApplyBank), which calls this, so they exist
    -- before any banker can want them; the queue is only a safety net.
    if not made and needed() then host:RunOutOfCombat(makeAll, "depositCatchers") end
    local was = Deposit.active
    Deposit.active = on
    local show = on and not modifierDown()
    shown = show
    if made then
        for _, p in pairs(ns.Item.parts) do
            if p.catch then p.catch:SetShown(show) end
        end
    end
    -- The modifier keys are followed only while catchers are in use.
    if on ~= was then
        if on then events:RegisterEvent("MODIFIER_STATE_CHANGED") else events:UnregisterEvent("MODIFIER_STATE_CHANGED") end
    end
    watch(on and not show)
end
function Deposit.Shown() return shown end
function Deposit.Watching() return events:GetScript("OnUpdate") ~= nil end
Deposit.watcher = events -- (tests run its OnUpdate)

-- Catchers shown or hidden to match the modifier keys now
-- (MODIFIER_STATE_CHANGED, the watch above, the bag window showing).
function Deposit.Resync()
    if Deposit.active and shown == modifierDown() then Deposit.Update() end
end

events:SetScript("OnEvent", function() Deposit.Resync() end)

-- Can this bank take an item here? Not when the banker gives no access
-- to it (CanUseBank false), when it is locked (FetchBankLockedReason not
-- nil, as BankPanelMixin:IsBankTypeLocked has it), or when none of its
-- tabs is bought (FetchNumPurchasedBankTabs 0, as the game's sort button
-- checks). Unknown (an older client without the call, a secret, or no
-- answer where one is expected) counts as yes: the game's own click would
-- send it too. Nil is never handed to issecretvalue (its argument is not
-- nilable).
local function usable(kind)
    if not C_Bank then return true end
    local bankType = ns.BankType(kind)
    if C_Bank.CanUseBank then
        local can = C_Bank.CanUseBank(bankType)
        if can ~= nil and ns.plain(can) == false then return false end
    end
    if C_Bank.FetchBankLockedReason then
        local reason = C_Bank.FetchBankLockedReason(bankType)
        if reason ~= nil and ns.plain(reason) ~= nil then return false end
    end
    if C_Bank.FetchNumPurchasedBankTabs then
        local n = C_Bank.FetchNumPurchasedBankTabs(bankType)
        if n ~= nil and type(ns.plain(n)) == "number" and n == 0 then return false end
    end
    return true
end

-- The bank a right-click stores into: the tab shown in Fettle's bank
-- window; else, as the game's bank picks its first tab, the character
-- bank if it can be used, then the warband bank.
function Deposit.BankType()
    local Bank, BankWindow = ns.Bank, ns.BankWindow
    local v = BankWindow.IsShown() and Bank.Current() or nil
    if v and (v.kind == "account" or v.kind == "character") then return ns.BankType(v.kind) end
    if not usable("character") and usable("account") then return ns.BankType("account") end
    return ns.BankType("character")
end

-- Storing a refundable item in the warband bank ends its refund; the
-- game asks first (ACCOUNT_BANK_DEPOSIT_NO_REFUND_CONFIRM, a game dialog
-- Fettle doesn't open from its own code), so Fettle leaves it.
local function refundable(bag, slot)
    if not (ItemLocation and ItemLocation.CreateFromBagAndSlot and C_Item and C_Item.CanBeRefunded) then return false end
    local ok, can = pcall(function()
        return C_Item.CanBeRefunded(ItemLocation:CreateFromBagAndSlot(bag, slot))
    end)
    return ok and ns.plain(can) == true
end

-- A right-click on a catcher (owner: the item button under it). Returns
-- true when the game was asked to store the item.
function Deposit.Click(owner)
    local p = ns.Item.parts[owner]
    if not p or not p.bag then return false end
    -- (A modifier held hides the catchers; one pressed too late for
    -- MODIFIER_STATE_CHANGED is not a deposit either, as in the game.)
    if IsModifiedClick() then return false end
    if not C_Container.GetContainerItemInfo(p.bag, p.slot) then return false end
    if InCombatLockdown() then
        host:Print(L["{name} doesn't move items into the bank in combat."])
        return false
    end
    -- (The banker closed since the catcher showed: nothing to store into.)
    if not Deposit.Wanted() then
        Deposit.Update()
        return false
    end
    local bankType = Deposit.BankType()
    local kind = bankType == ns.BankType("account") and "account" or "character"
    -- (Neither bank can be used here, say a warband banker before the
    -- warband bank is bought: a bank type the client can't use may be
    -- taken as none, and the item used or equipped. R4-S1.)
    if not usable(kind) then
        host:Print(L["That bank can't be used here, so the item stays in your bags."])
        return false
    end
    if kind == "account" and refundable(p.bag, p.slot) then
        host:Print(L["This item can still be refunded, and storing it in the warband bank would end that. It stays in your bags."])
        return false
    end
    C_Container.UseContainerItem(p.bag, p.slot, nil, bankType, false)
    return true
end

-- A new bag window button (Item.New, out of combat): its catcher, once
-- catchers are made.
function Deposit.Attach(owner)
    if made and not InCombatLockdown() then ns.Item.parts[owner].catch = Deposit.NewCatcher(owner) end
end

-- A catcher over a bag slot, or nil where the client can't make one. Out
-- of combat only (SetPassThroughButtons).
function Deposit.NewCatcher(owner)
    if not Deposit.Supported() then return nil end
    local c = CreateFrame("Button", nil, owner)
    c:SetAllPoints()
    c:SetFrameLevel((owner:GetFrameLevel() or 1) + 4)
    c:SetMouseClickEnabled(true)
    c:SetMouseMotionEnabled(false)
    c:SetPassThroughButtons("LeftButton", "MiddleButton", "Button4", "Button5")
    c:RegisterForClicks("RightButtonUp")
    c:SetScript("OnClick", function(_, button)
        if button == "RightButton" then Deposit.Click(owner) end
    end)
    c:SetShown(shown)
    return c
end
