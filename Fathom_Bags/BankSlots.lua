-- Fathom_Bags: the bank's bag slots, in Fathom's bank window, on an older
-- client (the bank, -1, and its bag slots; Bank.ClassicBags). A bag icon in
-- the bank's top row, left of Sort, shows or hides a row of the bank bag
-- slots, as the bag window's icon does for your bags (Slots.lua has the
-- shared code). Shown or hidden is kept for the session only (no setting).
-- On a client with bank tabs there is no row and no icon.
--
-- Bank bags are put on, swapped and taken off with the same calls as your
-- own (PutItemInBag, PickupBagFromSlot): not protected, so they work in
-- combat. Showing or hiding the row lays the bank window out again, which
-- in combat waits until combat ends (the window's Layout).
--
-- Buying. GetNumBankSlots gives how many slots are bought (and whether all
-- are), so the rest are shown locked. The next one's tooltip shows its
-- price, GetBankSlotCost, red when you can't pay it. A click on it asks a
-- yes/no question in a panel of Fathom's own inside the bank window (as the
-- All characters window asks before forgetting a character), never one of
-- the game's popups: they are shared with protected confirmations, so
-- Fathom writes nothing to them. PurchaseSlot runs only on Yes, and only
-- when you are out of combat and still at the banker, the slot is still the
-- next one, the price is the one asked and the gold is enough; and not
-- again until the game has answered the last purchase
-- (PLAYERBANKBAGSLOTS_CHANGED with one more slot bought, or a few seconds). The question goes away
-- when the bank closes, the view changes, the slot or its price changes, or
-- combat starts; Esc closes it. A later locked slot only says to buy the one
-- before it first. A client without these calls shows every slot as a plain
-- slot and buys nothing. The row listens to PLAYER_MONEY only while it
-- shows, to redraw and to refresh the tooltip under the pointer. Every value
-- the game returns goes through ns.plain.

local _, ns = ...
local host = ns.host
local L = host.L
local Slots = ns.Slots

local BankSlots = {}
ns.BankSlots = BankSlots

local Kit = host:Kit()

local LOCK_ICON = "Interface\\Buttons\\LockButton-Locked-Up"
BankSlots.PENDING_SECONDS = 5 -- a purchase the game hasn't answered counts for this long at most

local wanted = false
local row, toggle, panel
local pendingToken = 0
local pendingFrom = 0 -- GetNumBankSlots' count when the purchase was made
local pending = false -- PurchaseSlot was called and the game hasn't answered yet

local function bank() return ns.Bank end

-- How many bank bag slots are bought and which is next: { bought, next,
-- total }, next nil when all are bought. nil when this client can't say.
function BankSlots.Info()
    if not row or type(_G.GetNumBankSlots) ~= "function" then return nil end
    local n, full = _G.GetNumBankSlots()
    n, full = ns.plain(n), ns.plain(full)
    if type(n) ~= "number" then return nil end
    local total = #row.buttons
    if full == true then n = total end
    local nxt = not (full == true or n >= total) and n + 1 or nil
    return { bought = n, next = nxt, total = total }
end

-- The next slot's price in copper, nil when the client can't say.
function BankSlots.Cost(info)
    if not (info and info.next) or type(_G.GetBankSlotCost) ~= "function" then return nil end
    local c = ns.plain(_G.GetBankSlotCost(info.bought))
    return type(c) == "number" and c or nil
end

local function money()
    local m = type(GetMoney) == "function" and ns.plain(GetMoney()) or nil
    return type(m) == "number" and m or nil
end

-- Can this client buy a slot at all?
local function canBuy() return type(_G.PurchaseSlot) == "function" and type(_G.GetBankSlotCost) == "function" end

local function state(b)
    local info = BankSlots.Info()
    b.locked = info ~= nil and b.bank > info.bought
    b.next = info ~= nil and info.next == b.bank
end

local function enter(b)
    if not b.locked then return false end
    local info = BankSlots.Info()
    if not (b.next and info and canBuy()) then
        GameTooltip:SetText(L["Bank slot not bought"], 1, 1, 1, 1, true)
        if info and b.next == false and canBuy() then
            GameTooltip:AddLine(L["Buy the slot before it first."], nil, nil, nil, true)
        end
        return true
    end
    GameTooltip:SetText(L["Buy a bank bag slot"], 1, 1, 1, 1, true)
    local cost, have = BankSlots.Cost(info), money()
    if cost then
        local poor = have ~= nil and have < cost
        local r, g, bl
        if poor then r, g, bl = host:Color("bad") else r, g, bl = 1, 1, 1 end
        GameTooltip:AddLine(ns.MoneyText(cost), r, g, bl)
        if not bank().atBanker then
            GameTooltip:AddLine(L["Talk to a banker to buy it."], nil, nil, nil, true)
        elseif poor then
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
    if not (info and info.next == panel.data.slot and BankSlots.Cost(info) == panel.data.cost) then
        panel:Hide()
    end
end

-- From a click on the next slot: say why not, or ask. Buys nothing itself.
function BankSlots.Ask(index)
    if not (panel and canBuy()) or pending then return false end
    if InCombatLockdown() then
        host:Print(L["You can't buy a bank slot in combat."])
        return false
    end
    if not bank().atBanker then
        host:Print(L["Talk to a banker to buy a bank slot."])
        return false
    end
    local info = BankSlots.Info()
    if not (info and info.next == index) then return false end
    local cost, have = BankSlots.Cost(info), money()
    if not cost then return false end
    if have ~= nil and have < cost then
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
    if type(data) ~= "table" or not canBuy() or pending then return false end
    if InCombatLockdown() then
        host:Print(L["You can't buy a bank slot in combat."])
        return false
    end
    if not bank().atBanker then
        host:Print(L["Talk to a banker to buy a bank slot."])
        return false
    end
    local info = BankSlots.Info()
    if not (info and info.next == data.slot) then return false end -- (changed meanwhile)
    local cost, have = BankSlots.Cost(info), money()
    if not cost or cost ~= data.cost then return false end -- (the price changed)
    if have ~= nil and have < cost then
        host:Print(L["You don't have enough gold for a bank slot."])
        return false
    end
    pending, pendingFrom = true, info.bought
    pendingToken = pendingToken + 1
    local token = pendingToken
    C_Timer.After(BankSlots.PENDING_SECONDS, function()
        if pendingToken == token then pending = false end
    end)
    _G.PurchaseSlot()
    return true
end

-- The game answered (PLAYERBANKBAGSLOTS_CHANGED, from Bank.lua).
-- Only a higher count than at the purchase is the answer; the timer ends
-- the wait if none comes.
function BankSlots.Answered()
    if not pending then return end
    local info = BankSlots.Info()
    if not (info and info.bought > pendingFrom) then return end
    pending = false
    pendingToken = pendingToken + 1
end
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

-- Called from the bank window's onBuild. Nothing on a client with bank tabs.
function BankSlots.Build(win)
    if bank().IsModern() then return end
    local ids, specs = bank().ClassicBags(), {}
    for i = 2, #ids do specs[#specs + 1] = { bag = ids[i], bank = i - 1 } end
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

-- Is the bank's own view (not the reagent bank) in view?
local function onBank()
    local v = bank().Current()
    return v ~= nil and v.kind == "bank"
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
