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
-- bag ID) (69 there, where nothing is worn) only as the fallback. Bags are
-- put on, swapped and taken off with the same calls as your own
-- (PutItemInBag, PickupBagFromSlot): not protected, so they work in combat.
-- Showing or hiding the row lays the bank window out again, which in combat
-- waits until combat ends (the window's Layout).
--
-- Buying. Fathom never calls C_Bank.PurchaseBankTab: the game refuses it
-- from addon code (ADDON_ACTION_FORBIDDEN). The slots not bought are shown
-- locked; the next one's tooltip shows its price,
-- C_Bank.FetchNextPurchasableBankTabData(type).tabCost (red when it can't
-- be paid: canAfford false, or less gold than that), and says to use the
-- Purchase button. Under the row, as in the game's own bank, are the cost
-- and a Purchase button: a button of Fathom's made from
-- InsecureActionButtonTemplate (as the dialogue key's proxy,
-- Fathom_QoL/DialogKey.lua; not protected, so it sits in the bank window
-- like any other button), type "click", clickbutton the game's own purchase
-- button, BankPanel.PurchaseButton, else
-- BankPanel.PurchasePrompt.TabCostFrame.PurchaseButton. A click is the
-- template's own click on the game's button, which asks its own
-- confirmation. Nothing is written on the game's frames (they are only
-- read) and no StaticPopup is touched. The template clicks only out of
-- combat. The button has its attributes only while it can be used: you are
-- out of combat, at the banker, the bank can buy a tab (CanPurchaseBankTab,
-- not HasMaxBankTabs), a next slot and its price are known, the price can
-- be paid, and the game's button exists. Otherwise it is greyed, with
-- type and clickbutton cleared and the reason in its tooltip ("Not in
-- combat.", ...); with no slot to buy the line isn't there. A click on a
-- locked slot says the same in chat. A client that can't say which slots
-- are bought shows every slot as a plain slot and has no buying. The row
-- listens to PLAYER_MONEY only while it shows, to redraw and to refresh
-- the tooltip under the pointer. Every value the game returns goes through
-- ns.plain.

local _, ns = ...
local host = ns.host
local L = host.L
local Slots = ns.Slots

local BankSlots = {}
ns.BankSlots = BankSlots

local Kit = host:Kit()

local LOCK_ICON = "Interface\\Buttons\\LockButton-Locked-Up"
BankSlots.DEFAULT_SLOTS = 8 -- bank bag slots, when the client doesn't say (tabs 2 to 9)

local wanted = false
local row, toggle
local visual, costText, events -- the Purchase button, the cost beside it, the combat listener
local placedLine = false -- the last layout made room for the Purchase line
local needLayout = false -- the line changed in combat: lay out when it ends
local laying = false
local attrTarget -- the game's button the Purchase button's clickbutton is now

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
-- can: the bank can buy a tab now (CanPurchaseBankTab, not HasMaxBankTabs).
-- nil when this client can't say.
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

-- Is the next slot out of reach for the gold (the game's canAfford, or less
-- gold than the price)?
local function poor(cost)
    local d, have = nextData(), money()
    if d and d.afford == false then return true end
    return have ~= nil and cost ~= nil and have < cost
end

-- The game's own purchase button, which the secure button clicks: the bank
-- panel's, else the one in its purchase prompt. nil while the game has made
-- neither (BankPanel may not exist until the bank first opens). Only read.
local function isButton(b) return type(b) == "table" and type(b.Click) == "function" and b or nil end
function BankSlots.GameButton()
    local panel = _G.BankPanel
    if type(panel) ~= "table" then return nil end
    local b = isButton(panel.PurchaseButton)
    if b then return b end
    local prompt = panel.PurchasePrompt
    local cost = type(prompt) == "table" and prompt.TabCostFrame
    return type(cost) == "table" and isButton(cost.PurchaseButton) or nil
end

-- Why the Purchase button can't be used now (a sentence), nil when it can.
local function reason(cost)
    if InCombatLockdown() then return L["Not in combat."] end
    if not bank().atBanker then return L["Talk to a banker to buy it."] end
    if poor(cost) then return L["You don't have enough gold."] end
    if not BankSlots.GameButton() then return L["Buy it in the game's bank window."] end
    return nil
end

local function state(b)
    local info = BankSlots.Info()
    b.locked = info ~= nil and not info.set[b.bag]
    b.next = info ~= nil and info.next == b.bank
end

-- A tooltip's price line, red when it can't be paid.
local function priceLine(cost)
    local r, g, bl
    if poor(cost) then r, g, bl = host:Color("bad") else r, g, bl = 1, 1, 1 end
    GameTooltip:AddLine(ns.MoneyText(cost), r, g, bl)
end

-- Can this next slot be bought at all (the bank can, a price is known)?
local function buyable(info)
    return info ~= nil and info.next ~= nil and info.can and BankSlots.Cost(info) ~= nil
end

local function enter(b)
    if not b.locked then return false end
    local info = BankSlots.Info()
    if not (b.next and buyable(info)) then
        GameTooltip:SetText(L["Bank slot not bought"], 1, 1, 1, 1, true)
        if info and b.next == false and info.can then
            GameTooltip:AddLine(L["Buy the slot before it first."], nil, nil, nil, true)
        end
        return true
    end
    GameTooltip:SetText(L["Buy a bank bag slot"], 1, 1, 1, 1, true)
    local cost = BankSlots.Cost(info)
    priceLine(cost)
    GameTooltip:AddLine(reason(cost) or L["Use the Purchase button."], nil, nil, nil, true)
    return true
end

-- A click on a locked slot buys nothing: it points to the Purchase button.
local function click(b)
    local info = BankSlots.Info()
    if not info then return end
    if not b.next then
        if info.can then host:Print(L["Buy the slot before it first."]) end
        return
    end
    if not buyable(info) then return end
    local why = reason(BankSlots.Cost(info))
    host:Print(why or L["Use the Purchase button."])
end

---------------------------------------------------------------------------
-- The Purchase button
---------------------------------------------------------------------------

-- The Purchase button's tooltip.
local function showTip(owner)
    local info = BankSlots.Info()
    local cost = buyable(info) and BankSlots.Cost(info) or nil
    if not cost then return end
    GameTooltip:SetOwner(owner, "ANCHOR_TOP")
    GameTooltip:SetText(L["Buy a bank bag slot"], 1, 1, 1, 1, true)
    priceLine(cost)
    GameTooltip:AddLine(reason(cost) or L["The game asks you to confirm."], nil, nil, nil, true)
    GameTooltip:Show()
end

-- The attributes on while the button can be used, off otherwise. Not
-- protected, so also in combat (where the template clicks nothing anyway).
local function setAttributes(target)
    if attrTarget == target then return end
    visual:SetAttribute("type", target and "click" or nil)
    visual:SetAttribute("clickbutton", target)
    attrTarget = target
end

-- Does the Purchase line belong in the layout (the row shows on the
-- character bank, and a slot can be bought)?
local function lineWanted()
    if not (row and wanted and toggle and bank().Current()) then return false end
    local v = bank().Current()
    if v.kind ~= "character" then return false end
    return buyable(BankSlots.Info())
end

-- Bring the Purchase line up to date: the button, the cost, its attributes.
function BankSlots.Update()
    if not visual then return end
    local line = lineWanted()
    local shown = line and placedLine and row.frame:IsVisible()
    visual:SetShown(shown)
    costText:SetShown(shown)
    local why
    if shown then
        local info = BankSlots.Info()
        local cost = BankSlots.Cost(info)
        why = reason(cost)
        costText.token = poor(cost) and Kit.BAD or Kit.INK
        costText:SetTextColor(host:Color(costText.token))
        costText:SetText(L["Cost: %s"]:format(ns.MoneyText(cost)))
        Kit.SetEnabled(visual, why == nil, why)
    end
    setAttributes(shown and why == nil and BankSlots.GameButton() or nil)
    if line ~= placedLine and not laying and row.frame:IsVisible() then
        if InCombatLockdown() then needLayout = true else ns.BankWindow.Layout() end
    end
end

-- The Purchase button: a Kit-looking button made from
-- InsecureActionButtonTemplate, type "click" (as the dialogue key's proxy).
-- RegisterForClicks("AnyDown", "AnyUp"): the template's OnClick acts on the
-- edge SecureActionButton_ShouldUseOnKeyDown says (the press with
-- ActionButtonUseKeyDown on, else the release) and ignores the other, so
-- one click is one purchase button click on either setting.
local function makeButton(parent)
    local b = CreateFrame("Button", nil, parent, "InsecureActionButtonTemplate")
    b:RegisterForClicks("AnyDown", "AnyUp")
    b:SetHeight(Kit.px(24))
    local bg = Kit.fill(b, "BACKGROUND", Kit.SURFACE2)
    bg:SetAllPoints()
    local edge = Kit.Border(b, Kit.CONTROL)
    b.label = Kit.text(b, "bodyBold", 12, Kit.INK)
    b.label:SetPoint("CENTER", 0, 0)
    b.label:SetText(L["Purchase"])
    b:SetWidth(math.max(24, 24 + b.label:GetStringWidth()))
    b:SetScript("OnEnter", function(self)
        if not self.off then
            bg:SetColorTexture(host:Color(Kit.LINE2))
            Kit.SetBorder(edge, Kit.ACCENT)
        end
        showTip(self)
    end)
    b:SetScript("OnLeave", function()
        bg:SetColorTexture(host:Color(Kit.SURFACE2))
        Kit.SetBorder(edge, Kit.CONTROL)
        GameTooltip:Hide()
    end)
    -- Reached with the attributes off (the click does nothing else): say why.
    b:HookScript("PostClick", function()
        if attrTarget then return end
        local info = BankSlots.Info()
        if buyable(info) then host:Print(reason(BankSlots.Cost(info)) or L["Use the Purchase button."]) end
    end)
    return b
end

local function buildLine()
    visual = makeButton(row.frame)
    visual:Hide()
    costText = Kit.text(row.frame, "body", 12, Kit.INK, "RIGHT")
    costText:SetPoint("RIGHT", visual, "LEFT", -8, 0)
    costText:Hide()
    -- Combat greys the button (and ends it): plain updates.
    events = CreateFrame("Frame")
    events:RegisterEvent("PLAYER_REGEN_DISABLED")
    events:RegisterEvent("PLAYER_REGEN_ENABLED")
    events:SetScript("OnEvent", function()
        BankSlots.Update()
        if needLayout and not InCombatLockdown() then
            needLayout = false
            ns.BankWindow.Layout()
        end
    end)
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
        after = function() BankSlots.Update() end,
    })
    toggle = Slots.Toggle(win, { Slots.BACKPACK_ICON },
        function() return wanted and L["Hide bank bag slots"] or L["Show bank bag slots"] end,
        L["Shows or hides your bank's bag slots, so you can swap a bag or buy a slot."],
        function() BankSlots.ToggleWanted() end, Slots.ToggleLeave(paint))
    buildLine()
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
    laying = true
    placedLine = show and lineWanted()
    visual:ClearAllPoints()
    visual:SetPoint("TOPRIGHT", row.frame, "BOTTOMRIGHT", 0, -4)
    costText:SetWidth(math.max(40, width - visual:GetWidth() - 8))
    local h = Slots.Place(row, win, y, width, size, wanted and show)
    laying = false
    if h > 0 and placedLine then h = h + visual:GetHeight() + 4 else placedLine = false end
    BankSlots.Update()
    return h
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

-- Draw the slots again (a bank bag put on or taken off, a slot bought),
-- only while shown.
function BankSlots.Draw()
    if row and row.frame:IsShown() then row.Draw() end
    BankSlots.Update()
end

-- The window closed: the Purchase line goes with it.
function BankSlots.Sync()
    BankSlots.Update()
end

-- The view changed: the icon shows or hides at once (a plain frame of
-- Fathom's own, fine in combat; the row itself is placed by the layout,
-- which waits for the end of combat, so only hiding it can't wait).
function BankSlots.SyncView()
    if not row then return end
    local show = onBank()
    toggle:SetShown(show)
    if not show then row.frame:Hide() end
    BankSlots.Update()
end

function BankSlots.Buttons() return row and row.buttons or {} end
function BankSlots.Toggle() return toggle end
function BankSlots.Row() return row and row.frame end
function BankSlots.Purchase() return visual end -- the Purchase button
function BankSlots.CostText() return costText end
