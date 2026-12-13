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
-- Buying. GetNumBankSlots gives how many slots are bought, so the rest are
-- shown locked. The next one's tooltip shows its price, GetBankSlotCost,
-- red when you can't pay it. A click on it asks a yes/no popup of Fathom's
-- own (StaticPopupDialogs, named from the host's prefix so two builds can't
-- collide); PurchaseSlot runs only on Yes, and only if you are still at the
-- banker, the slot is still the next one and the price is the one shown
-- (else it asks again with the new price). It never runs in combat. Any
-- other locked slot says to buy the one before it first. A client without
-- these calls shows every slot as a plain slot and buys nothing. The row
-- listens to PLAYER_MONEY (the price's colour) only while it shows.
-- Every value the game returns goes through ns.plain.

local _, ns = ...
local host = ns.host
local L = host.L
local Slots = ns.Slots

local BankSlots = {}
ns.BankSlots = BankSlots

local LOCK_ICON = "Interface\\Buttons\\LockButton-Locked-Up"
local POPUP = (host.prefix or "FATHOM"):upper() .. "_BUY_BANK_SLOT"
BankSlots.POPUP = POPUP

local wanted = false
local row, toggle

local function bank() return ns.Bank end

-- How many bank bag slots are bought and which is next: { bought, next,
-- total }, next nil when all are bought. nil when this client can't say.
function BankSlots.Info()
    if not row or type(_G.GetNumBankSlots) ~= "function" then return nil end
    local n, full = _G.GetNumBankSlots()
    n, full = ns.plain(n), ns.plain(full)
    if type(n) ~= "number" then return nil end
    local total = #row.buttons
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

local function define()
    if type(_G.StaticPopupDialogs) ~= "table" then return false end
    if not _G.StaticPopupDialogs[POPUP] then
        _G.StaticPopupDialogs[POPUP] = {
            text = L["Buy a bank bag slot for %s?"],
            button1 = _G.YES or L["Yes"],
            button2 = _G.NO or L["No"],
            timeout = 0,
            whileDead = false,
            hideOnEscape = true,
            OnAccept = function(_, data) BankSlots.Confirm(data) end,
        }
    end
    return type(_G.StaticPopup_Show) == "function"
end

-- From a click on the next slot: say why not, or ask. Buys nothing itself.
function BankSlots.Ask(index)
    if not canBuy() then return false end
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
    if not define() then return false end
    _G.StaticPopup_Show(POPUP, ns.MoneyText(cost), nil, { slot = index, cost = cost })
    return true
end

-- Yes was clicked: look again, then buy.
function BankSlots.Confirm(data)
    if type(data) ~= "table" or not canBuy() then return false end
    if not bank().atBanker then
        host:Print(L["Talk to a banker to buy a bank slot."])
        return false
    end
    local info = BankSlots.Info()
    if not (info and info.next == data.slot) then return false end -- (changed meanwhile)
    local cost, have = BankSlots.Cost(info), money()
    if not cost then return false end
    if cost ~= data.cost then
        -- The price changed: ask again with the new one, once the game has
        -- closed this popup.
        C_Timer.After(0, function() BankSlots.Ask(data.slot) end)
        return false
    end
    if have ~= nil and have < cost then
        host:Print(L["You don't have enough gold for a bank slot."])
        return false
    end
    _G.PurchaseSlot()
    return true
end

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
        events = { "ITEM_LOCK_CHANGED", "PLAYER_EQUIPMENT_CHANGED", "PLAYERBANKBAGSLOTS_CHANGED", "PLAYER_MONEY" },
        state = state, enter = enter, click = click, lockedIcon = LOCK_ICON,
    })
    toggle = Slots.Toggle(win, { Slots.BACKPACK_ICON },
        function() return wanted and L["Hide bank bag slots"] or L["Show bank bag slots"] end,
        L["Shows or hides your bank's bag slots, so you can swap a bag or buy a slot."],
        function() BankSlots.ToggleWanted() end, Slots.ToggleLeave(paint))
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
    if row and row.frame:IsShown() then row.Draw() end
end

function BankSlots.Buttons() return row and row.buttons or {} end
function BankSlots.Toggle() return toggle end
function BankSlots.Row() return row and row.frame end
