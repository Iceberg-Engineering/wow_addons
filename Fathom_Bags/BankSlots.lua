-- Fathom_Bags: the bank's bag slots, in Fathom's bank window, on WoW
-- Forever's bank (a "bag-slot bank", Bank.BagSlotBank: character tab 1 is
-- the bank itself, tabs 2 to 9 are the bank's 8 bag slots). A bag icon in
-- the bank's top row, left of Sort, shows or hides a row of the bank bag
-- slots, as the bag window's icon does for your bags (Slots.lua has the
-- shared code). Shown or hidden is kept for the session only (no setting).
-- It shows on the character bank's views, never on the warband bank's, and
-- on no other client.
--
-- A slot is bag ID Enum.BagIndex.CharacterBankTab_1 + i. It is bought when
-- its ID is in C_Bank.FetchPurchasedBankTabIDs(Enum.BankType.Character);
-- its inventory slot is ContainerIDToInventoryID(bag ID) (bag 7 is 65 on
-- WoW Forever; Slots.InvSlot), with C_Bank.BankBagTypeAndIDToInvSlot(type,
-- bag ID) (69 there, where nothing is worn) only as the fallback. Bags are put on, swapped and
-- taken off with the same calls as your own (PutItemInBag,
-- PickupBagFromSlot): not protected, so they work in combat. Showing or
-- hiding the row lays the bank window out again, which in combat waits
-- until combat ends (the window's Layout).
--
-- Buying. The slots not bought are shown locked. The next one's tooltip
-- shows its price, C_Bank.FetchNextPurchasableBankTabData(type).tabCost
-- (red when it can't be paid: canAfford false, or less gold than that). A
-- click on it asks a yes/no question in a panel of Fathom's own inside the
-- bank window (as the All characters window asks before forgetting a
-- character), never one of the game's popups: they are shared with
-- protected confirmations, so Fathom writes nothing to them.
-- C_Bank.PurchaseBankTab runs only on Yes, and only when you are out of
-- combat and still at the banker, the bank can buy a tab (CanPurchaseBankTab,
-- not HasMaxBankTabs), the slot is still the next one, the price is the one
-- asked and the gold is enough; and not again until the game has answered
-- the last purchase (FetchNumPurchasedBankTabs higher than at the purchase,
-- signalled by BANK_TABS_CHANGED or PLAYERBANKSLOTS_CHANGED; or a few
-- seconds). The call is wrapped so a refusal can't throw; if the game
-- blocks it for an addon it shows ADDON_ACTION_BLOCKED and buys nothing.
-- After the wait the count is read again: higher, all is well; else Fathom
-- says there is no answer yet and asks nothing more until the count rises
-- or the bank is closed and opened again (a late answer can't let a second
-- Yes buy at the old price). The
-- question goes away when the bank closes, the view changes, the slot or
-- its price changes, or combat starts; Esc closes it. A later locked slot
-- only says to buy the one before it first. A client that can't say which
-- slots are bought shows every slot as a plain slot and buys nothing. The
-- row listens to PLAYER_MONEY only while it shows, to redraw and to
-- refresh the tooltip under the pointer. Every value the game returns goes
-- through ns.plain.

local _, ns = ...
local host = ns.host
local L = host.L
local Slots = ns.Slots

local BankSlots = {}
ns.BankSlots = BankSlots

local Kit = host:Kit()

local LOCK_ICON = "Interface\\Buttons\\LockButton-Locked-Up"
BankSlots.PENDING_SECONDS = 5 -- a purchase the game hasn't answered counts for this long at most
BankSlots.DEFAULT_SLOTS = 8 -- bank bag slots, when the client doesn't say (tabs 2 to 9)

local wanted = false
local row, toggle, panel
local pendingToken = 0
local pendingFrom = 0 -- FetchNumPurchasedBankTabs' count when the purchase was made
local pending = false -- PurchaseBankTab was called and the game hasn't answered yet
-- The wait ran out with no answer: no new question or purchase until the
-- count of bought tabs is above pendingFrom or the bank has closed, so a
-- late answer can't let a second Yes buy at the old price.
local unanswered = false

local function bank() return ns.Bank end
local function charType() return ns.BankType("character") end

-- The character bank's number of bought tabs (the bank itself counts one).
local function numBought(set)
    local n = C_Bank and C_Bank.FetchNumPurchasedBankTabs and ns.plain(C_Bank.FetchNumPurchasedBankTabs(charType()))
    if type(n) == "number" then return n end
    local c = 0
    for _ in pairs(set) do c = c + 1 end
    return c
end

-- Which bank bag slots are bought and which is next: { bought, next, nextBag,
-- total, can, afford }. bought: the character tabs bought (the bank counts
-- one); next: the number of the first slot not bought, nil when all are;
-- can: the bank can buy a tab now (CanPurchaseBankTab, not HasMaxBankTabs);
-- afford: the game's canAfford for the next one (nil: unknown). nil when
-- this client can't say.
function BankSlots.Info()
    if not row or not (C_Bank and C_Bank.FetchPurchasedBankTabIDs) then return nil end
    local set = bank().PurchasedIDs()
    if not set then return nil end
    local info = { bought = numBought(set), total = #row.buttons, can = true }
    for i, b in ipairs(row.buttons) do
        if not set[b.bag] then
            info.next, info.nextBag = i, b.bag
            break
        end
    end
    if C_Bank.HasMaxBankTabs and ns.plain(C_Bank.HasMaxBankTabs(charType())) == true then info.next, info.nextBag = nil, nil end
    if C_Bank.CanPurchaseBankTab and ns.plain(C_Bank.CanPurchaseBankTab(charType())) == false then info.can = false end
    info.set = set
    return info
end

-- The next slot's data from the game: { cost = copper, afford = bool or nil },
-- nil when the client can't say.
local function nextData()
    local f = C_Bank and C_Bank.FetchNextPurchasableBankTabData
    if not f then return nil end
    local ok, d = pcall(f, charType())
    if not (ok and type(d) == "table") then return nil end
    local c = ns.plain(d.tabCost)
    if type(c) ~= "number" then return nil end
    local afford = ns.plain(d.canAfford)
    if type(afford) ~= "boolean" then afford = nil end
    return { cost = c, afford = afford }
end

-- The next slot's price in copper, nil when the client can't say.
function BankSlots.Cost(info)
    if not (info and info.next) then return nil end
    local d = nextData()
    return d and d.cost or nil
end

local function money()
    local m = type(GetMoney) == "function" and ns.plain(GetMoney()) or nil
    return type(m) == "number" and m or nil
end

-- Can this client buy a slot at all?
local function canBuy() return C_Bank ~= nil and type(C_Bank.PurchaseBankTab) == "function" end

-- Is the next slot out of reach for the gold (the game's canAfford, or less
-- gold than the price)?
local function poor(cost)
    local d, have = nextData(), money()
    if d and d.afford == false then return true end
    return have ~= nil and cost ~= nil and have < cost
end

local function state(b)
    local info = BankSlots.Info()
    b.locked = info ~= nil and not info.set[b.bag]
    b.next = info ~= nil and info.next == b.bank
end

local function enter(b)
    if not b.locked then return false end
    local info = BankSlots.Info()
    if not (b.next and info and info.can and canBuy()) then
        GameTooltip:SetText(L["Bank slot not bought"], 1, 1, 1, 1, true)
        if info and b.next == false and canBuy() then
            GameTooltip:AddLine(L["Buy the slot before it first."], nil, nil, nil, true)
        end
        return true
    end
    GameTooltip:SetText(L["Buy a bank bag slot"], 1, 1, 1, 1, true)
    local cost = BankSlots.Cost(info)
    if cost then
        local short = poor(cost)
        local r, g, bl
        if short then r, g, bl = host:Color("bad") else r, g, bl = 1, 1, 1 end
        GameTooltip:AddLine(ns.MoneyText(cost), r, g, bl)
        if not bank().atBanker then
            GameTooltip:AddLine(L["Talk to a banker to buy it."], nil, nil, nil, true)
        elseif short then
            GameTooltip:AddLine(L["You don't have enough gold."], nil, nil, nil, true)
        else
            GameTooltip:AddLine(L["Click to buy."], nil, nil, nil, true)
        end
    end
    return true
end

---------------------------------------------------------------------------
-- Buying
---------------------------------------------------------------------------

-- The question, in the bank window. Yes and No; Esc closes it.
local function buildPanel(win)
    local p = CreateFrame("Frame", nil, win)
    p:SetSize(300, 100)
    p:SetPoint("CENTER")
    p:SetFrameLevel((win:GetFrameLevel() or 1) + 20)
    p:EnableMouse(true)
    Kit.fill(p, "BACKGROUND", Kit.SURFACE2):SetAllPoints()
    Kit.border(p, Kit.ACCENT)
    p.label = Kit.text(p, "body", 12, Kit.INK)
    p.label:SetPoint("TOPLEFT", 12, -10)
    p.label:SetWidth(276)
    p.yes = Kit.button(p, L["Yes"], function() BankSlots.Confirm(p.data) end, true)
    p.yes:SetPoint("BOTTOMRIGHT", -12, 8)
    p.no = Kit.button(p, L["No"], function() p:Hide() end)
    p.no:SetPoint("RIGHT", p.yes, "LEFT", -8, 0)
    -- Esc closes the question, not the window; only out of combat (the
    -- client allows the choice only then). Combat start closes the question.
    p:SetScript("OnShow", function(self)
        pcall(self.RegisterEvent, self, "PLAYER_REGEN_DISABLED")
        if InCombatLockdown() then return end
        self:EnableKeyboard(true)
        self:SetPropagateKeyboardInput(true)
    end)
    p:SetScript("OnHide", function(self)
        self:UnregisterAllEvents()
        self.data = nil
        if not InCombatLockdown() then self:EnableKeyboard(false) end
    end)
    p:SetScript("OnEvent", function(self) self:Hide() end)
    p:SetScript("OnKeyDown", function(self, key)
        if InCombatLockdown() then return end
        if key == "ESCAPE" then
            self:SetPropagateKeyboardInput(false)
            self:Hide()
        else
            self:SetPropagateKeyboardInput(true)
        end
    end)
    p:Hide()
    panel = p
end

-- Close the question (the bank closed, the view changed, combat started).
function BankSlots.Cancel()
    if panel and panel:IsShown() then panel:Hide() end
end

-- The question goes when its slot or price is no longer the one asked.
function BankSlots.Recheck()
    if not (panel and panel:IsShown() and panel.data) then return end
    local info = BankSlots.Info()
    if not (info and info.can and info.next == panel.data.slot and BankSlots.Cost(info) == panel.data.cost) then
        panel:Hide()
    end
end

-- From a click on the next slot: say why not, or ask. Buys nothing itself.
function BankSlots.Ask(index)
    if not (panel and canBuy()) or pending or unanswered then return false end
    if InCombatLockdown() then
        host:Print(L["You can't buy a bank slot in combat."])
        return false
    end
    if not bank().atBanker then
        host:Print(L["Talk to a banker to buy a bank slot."])
        return false
    end
    local info = BankSlots.Info()
    if not (info and info.can and info.next == index) then return false end
    local cost = BankSlots.Cost(info)
    if not cost then return false end
    if poor(cost) then
        host:Print(L["You don't have enough gold for a bank slot."])
        return false
    end
    panel.data = { slot = index, cost = cost }
    panel.label:SetText(L["Buy a bank bag slot for %s?"]:format(ns.MoneyText(cost)))
    panel:SetHeight((panel.label:GetStringHeight() or 16) + 52)
    panel:Show()
    return true
end

-- Yes was clicked: look again, then buy.
function BankSlots.Confirm(data)
    if panel then panel:Hide() end
    if type(data) ~= "table" or not canBuy() or pending or unanswered then return false end
    if InCombatLockdown() then
        host:Print(L["You can't buy a bank slot in combat."])
        return false
    end
    if not bank().atBanker then
        host:Print(L["Talk to a banker to buy a bank slot."])
        return false
    end
    local info = BankSlots.Info()
    if not (info and info.can and info.next == data.slot) then return false end -- (changed meanwhile)
    local cost = BankSlots.Cost(info)
    if not cost or cost ~= data.cost then return false end -- (the price changed)
    if poor(cost) then
        host:Print(L["You don't have enough gold for a bank slot."])
        return false
    end
    pending, pendingFrom = true, info.bought
    pendingToken = pendingToken + 1
    local token = pendingToken
    C_Timer.After(BankSlots.PENDING_SECONDS, function()
        if pendingToken ~= token or not pending then return end
        pending = false
        -- The answer may have come without an event we heard.
        local now = BankSlots.Info()
        if now and now.bought > pendingFrom then return end
        -- No answer (yet): a call blocked for addons shows
        -- ADDON_ACTION_BLOCKED and does nothing else; a slow game may still
        -- answer, so nothing is asked until it has or the bank closes.
        unanswered = true
        host:Print(L["No answer from the game yet; check the game's bank window."])
    end)
    -- Never an error from the call, whatever the game does with it.
    if not pcall(C_Bank.PurchaseBankTab, charType()) then
        pending = false
        pendingToken = pendingToken + 1
        host:Print(L["The game did not buy the bank slot. Buy it in the game's bank window."])
        return false
    end
    return true
end

-- The game answered (BANK_TABS_CHANGED, PLAYERBANKSLOTS_CHANGED, from
-- Bank.lua). Only a higher count of bought tabs than at the purchase is
-- the answer; the timer ends the wait if none comes.
function BankSlots.Answered()
    if not (pending or unanswered) then return end
    local info = BankSlots.Info()
    if not (info and info.bought > pendingFrom) then return end
    pending, unanswered = false, false
    pendingToken = pendingToken + 1
end
-- The banker closed: a purchase never answered is let go.
function BankSlots.BankClosed()
    unanswered = false
end
function BankSlots.Unanswered() return unanswered end
function BankSlots.Pending() return pending end

local function click(b)
    local info = BankSlots.Info()
    if not (info and canBuy()) then return end
    if b.next then
        BankSlots.Ask(b.bank)
    else
        host:Print(L["Buy the slot before it first."])
    end
end

---------------------------------------------------------------------------
-- The row and its icon
---------------------------------------------------------------------------

local function paint() Slots.Paint(toggle, wanted) end

-- The bag IDs of the bank bag slots: character tabs 2 to the most the bank
-- has (8 slots when the client doesn't say).
local function slotBags()
    local first = ns.EnumValue("BagIndex", "CharacterBankTab_1")
    if not first then return {} end
    local max = C_Bank and C_Bank.FetchMaxNumBankTabs and ns.plain(C_Bank.FetchMaxNumBankTabs(charType()))
    local n = (type(max) == "number" and max >= 2 and max <= 24) and (max - 1) or BankSlots.DEFAULT_SLOTS
    local ids = {}
    for i = 1, n do ids[i] = first + i end
    return ids
end

-- Called from the bank window's onBuild. Nothing but on a bag-slot bank.
function BankSlots.Build(win)
    if not bank().BagSlotBank() then return end
    local specs = {}
    for i, id in ipairs(slotBags()) do specs[i] = { bag = id, bank = i } end
    row = Slots.NewRow(win, specs, {
        events = { "BAG_CONTAINER_UPDATE", "ITEM_LOCK_CHANGED", "PLAYER_EQUIPMENT_CHANGED", "PLAYER_MONEY" },
        state = state, enter = enter, click = click, lockedIcon = LOCK_ICON,
    })
    toggle = Slots.Toggle(win, { Slots.BACKPACK_ICON },
        function() return wanted and L["Hide bank bag slots"] or L["Show bank bag slots"] end,
        L["Shows or hides your bank's bag slots, so you can swap a bag or buy a slot."],
        function() BankSlots.ToggleWanted() end, Slots.ToggleLeave(paint))
    buildPanel(win)
    paint()
end

-- Is a view of the character bank (not the warband bank) in view?
local function onBank()
    local v = bank().Current()
    return v ~= nil and v.kind == "character"
end

-- The search row's icon, when there is one to show now.
function BankSlots.RowButtons()
    if toggle and onBank() then return { toggle } end
    return {}
end

-- Place the row (out of combat, from the window's Layout); its height.
function BankSlots.Anchor(win, y, width, size)
    if not row then return 0 end
    local show = onBank()
    toggle:SetShown(show)
    return Slots.Place(row, win, y, width, size, wanted and show)
end

function BankSlots.Wanted() return wanted end
function BankSlots.SetWanted(on)
    wanted = on and true or false
    paint()
    if toggle and toggle.hover then Slots.ToggleEnter(toggle) end -- (the tooltip's title)
    if InCombatLockdown() then host:Print(L["Your bank bag slots show or hide when combat ends."]) end
    ns.BankWindow.Layout()
end
function BankSlots.ToggleWanted() BankSlots.SetWanted(not wanted) end

-- Draw the slots again (a bank bag put on or taken off), only while shown.
function BankSlots.Draw()
    BankSlots.Recheck()
    if row and row.frame:IsShown() then row.Draw() end
end

-- The view changed: the question goes, and the icon shows or hides at once
-- (a plain frame of Fathom's own, fine in combat; the row itself is placed
-- by the layout, which waits for the end of combat, so only hiding it can't
-- wait).
function BankSlots.SyncView()
    BankSlots.Cancel()
    if not row then return end
    local show = onBank()
    toggle:SetShown(show)
    if not show then row.frame:Hide() end
end

function BankSlots.Panel() return panel end
function BankSlots.Buttons() return row and row.buttons or {} end
function BankSlots.Toggle() return toggle end
function BankSlots.Row() return row and row.frame end
