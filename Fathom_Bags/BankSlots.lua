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
-- and a Purchase button (Kit look). It is only a picture and a tooltip: over
-- it lies a SecureActionButtonTemplate button of Fathom's (type "click",
-- clickbutton the game's own purchase button, BankPanel.PurchaseButton, else
-- BankPanel.PurchasePrompt.TabCostFrame.PurchaseButton), so a click is the
-- game's secure click on its own button, which asks its own confirmation.
-- Nothing is written on the game's frames and no StaticPopup is touched.
--
-- The secure button is a child of UIParent, anchored to UIParent only (a
-- protected frame parented or anchored to the bank window would make the
-- window protected too), placed over the picture from its screen position,
-- and put right again while it shows (the window moves, scales). It is made,
-- placed, shown, hidden and has its attributes set out of combat only; at
-- combat start a plain frame of Fathom's over it takes the mouse, and
-- leaves again with combat. It is on only when: the row shows on the
-- character bank, the bank can buy a tab (CanPurchaseBankTab, not
-- HasMaxBankTabs), a next slot and its price are known, you are at the
-- banker, the price can be paid, and the game's button exists. Otherwise
-- the Purchase picture shows greyed, with the reason in its tooltip, and the
-- secure button is hidden with no attributes. A click on a locked slot says
-- the same in chat. A client that can't say which slots are bought shows
-- every slot as a plain slot and has no buying. The row listens to
-- PLAYER_MONEY only while it shows, to redraw and to refresh the tooltip
-- under the pointer. Every value the game returns goes through ns.plain.

local _, ns = ...
local host = ns.host
local L = host.L
local Slots = ns.Slots

local BankSlots = {}
ns.BankSlots = BankSlots

local Kit = host:Kit()

local LOCK_ICON = "Interface\\Buttons\\LockButton-Locked-Up"
BankSlots.DEFAULT_SLOTS = 8 -- bank bag slots, when the client doesn't say (tabs 2 to 9)
BankSlots.WATCH = 0.2 -- seconds between looks at where the Purchase picture is

local wanted = false
local row, toggle, bankWin
local visual, costText -- the Purchase picture and the cost beside it (plain, in the row)
local overlay, cover, watcher -- the secure button, the plain frame that shields it in combat, the timer
local placedLine = false -- the last layout made room for the Purchase line
local needLayout = false -- the line changed in combat: lay out when it ends
local laying = false
local attrTarget -- the game's button the secure button's clickbutton is now
local placed = {} -- where the secure button was put: left, bottom, scale, width, height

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

-- The tooltip of the picture and of the secure button over it.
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

-- Put the secure button and its shield over the picture, from the picture's
-- place on the screen; true when they are there. Out of combat only.
local function reposition()
    local left, bottom = visual:GetLeft(), visual:GetBottom()
    if not (left and bottom) then return false end
    local scale = (visual:GetEffectiveScale() or 1) / (UIParent:GetEffectiveScale() or 1)
    local w, h = visual:GetWidth(), visual:GetHeight()
    if placed.left == left and placed.bottom == bottom and placed.scale == scale and placed.w == w and placed.h == h then
        return true
    end
    placed.left, placed.bottom, placed.scale, placed.w, placed.h = left, bottom, scale, w, h
    local strata = bankWin:GetFrameStrata()
    local level = (bankWin:GetFrameLevel() or 1) + 50
    for i, f in ipairs({ overlay, cover }) do
        f:ClearAllPoints()
        f:SetScale(scale)
        f:SetSize(w, h)
        f:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", left, bottom)
        f:SetFrameStrata(strata)
        f:SetFrameLevel(level + (i - 1) * 5)
    end
    return true
end

-- The secure button: a SecureActionButtonTemplate button, as the dialogue
-- key's proxy (Fathom_QoL/DialogKey.lua) but visible to the mouse. Out of
-- combat only.
local function makeOverlay()
    if overlay or InCombatLockdown() then return overlay end
    overlay = CreateFrame("Button", nil, UIParent, "SecureActionButtonTemplate")
    overlay:RegisterForClicks("AnyDown", "AnyUp")
    overlay:Hide()
    overlay:SetScript("OnEnter", function(self)
        local f = visual:GetScript("OnEnter")
        if f then f(visual) end
        showTip(self)
    end)
    overlay:SetScript("OnLeave", function()
        local f = visual:GetScript("OnLeave")
        if f then f(visual) end
        GameTooltip:Hide()
    end)
    return overlay
end

-- The secure button on or off, with its attributes. Out of combat only.
local function syncOverlay(active)
    if active and makeOverlay() then
        local target = BankSlots.GameButton()
        if attrTarget ~= target then
            overlay:SetAttribute("type", "click")
            overlay:SetAttribute("clickbutton", target)
            attrTarget = target
        end
        if reposition() then
            overlay:Show()
            return
        end
    end
    if overlay then
        if overlay:IsShown() then overlay:Hide() end
        if attrTarget then
            overlay:SetAttribute("clickbutton", nil)
            overlay:SetAttribute("type", nil)
            attrTarget = nil
        end
    end
end

-- Does the Purchase line belong in the layout (the row shows on the
-- character bank, and a slot can be bought)?
local function lineWanted()
    if not (row and wanted and toggle and bank().Current()) then return false end
    local v = bank().Current()
    if v.kind ~= "character" then return false end
    return buyable(BankSlots.Info())
end

-- Bring the Purchase line up to date: the picture, the cost, the secure
-- button. Plain frames anywhere, the secure button out of combat only.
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
    if line ~= placedLine and not laying and row.frame:IsVisible() then
        if InCombatLockdown() then needLayout = true else ns.BankWindow.Layout() end
    end
    if InCombatLockdown() then return end
    syncOverlay(shown and why == nil)
end

local function buildLine(win)
    visual = Kit.button(row.frame, L["Purchase"], function()
        -- Only reached with the secure button off: say why.
        local info = BankSlots.Info()
        if buyable(info) then host:Print(reason(BankSlots.Cost(info)) or L["Use the Purchase button."]) end
    end)
    visual:Hide()
    visual:HookScript("OnEnter", function(self) if not (overlay and overlay:IsShown()) then showTip(self) end end)
    visual:HookScript("OnLeave", function() GameTooltip:Hide() end)
    costText = Kit.text(row.frame, "body", 12, Kit.INK, "RIGHT")
    costText:SetPoint("RIGHT", visual, "LEFT", -8, 0)
    costText:Hide()
    -- The plain frame that takes the mouse over the secure button in combat.
    cover = CreateFrame("Frame", nil, UIParent)
    cover:EnableMouse(true)
    cover:Hide()
    watcher = CreateFrame("Frame", nil, UIParent)
    local since = 0
    watcher:SetScript("OnUpdate", function(_, elapsed)
        since = since + elapsed
        if since < BankSlots.WATCH then return end
        since = 0
        -- Moved, scaled or first laid out: the secure button follows.
        if not InCombatLockdown() and row and row.frame:IsVisible() and visual:IsShown() then BankSlots.Update() end
    end)
    watcher:RegisterEvent("PLAYER_REGEN_DISABLED")
    watcher:RegisterEvent("PLAYER_REGEN_ENABLED")
    watcher:SetScript("OnEvent", function(_, event)
        if event == "PLAYER_REGEN_DISABLED" then
            cover:SetShown(overlay ~= nil and overlay:IsShown())
        else
            cover:Hide()
            BankSlots.Update()
            if needLayout then
                needLayout = false
                ns.BankWindow.Layout()
            end
        end
    end)
    bankWin = win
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
    buildLine(win)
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

-- The window closed or the view changed: the Purchase line follows at once
-- (plain frames; the secure button out of combat).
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
function BankSlots.Purchase() return visual end -- the picture
function BankSlots.Secure() return overlay end -- the secure button (nil until first needed)
function BankSlots.Cover() return cover end
function BankSlots.CostText() return costText end
