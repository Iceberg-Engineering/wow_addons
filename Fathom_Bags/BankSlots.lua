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
-- WoW Forever; Slots.InvSlot), and only that: C_Bank's
-- BankBagTypeAndIDToInvSlot gives another bank bag's slot there (69). Bags are
-- put on, swapped and taken off with PickupContainerItem on container -2
-- (Enum.BagIndex.Characterbanktab, slot n = bag - 5), as the game's bank
-- window does; PutItemInBag refuses a swap there (Slots.lua): not protected, so they work in combat.
-- Showing or hiding the row lays the bank window out again, which in combat
-- waits until combat ends (the window's Layout).
--
-- Buying. Fathom never calls C_Bank.PurchaseBankTab: the game refuses it
-- from addon code (ADDON_ACTION_FORBIDDEN). The slots not bought are shown
-- locked; the next one's tooltip shows its price,
-- C_Bank.FetchNextPurchasableBankTabData(type).tabCost (red when it can't
-- be paid: canAfford false, or less gold than that), and says to use the
-- Purchase button. On the slots' own line, at its right end and centred on it (under
-- the slots when the window is too narrow for both), as in the game's own
-- bank, are the cost and a Purchase button: a button of Fathom's made from
-- InsecureActionButtonTemplate (as the dialogue key's proxy,
-- Fathom_QoL/DialogKey.lua; not protected, so it sits in the bank window
-- like any other button) through Kit.Button's template option, so it looks
-- and sizes as every Kit button, type "click", clickbutton the game's own purchase
-- button, BankPanel.PurchaseButton, else
-- BankPanel.PurchasePrompt.TabCostFrame.PurchaseButton. A click is the
-- template's own click on the game's button, which asks its own
-- confirmation. Nothing is written on the game's frames (they are only
-- read) and no StaticPopup is touched. The template clicks only out of
-- combat. The button has its attributes only while it can be used: you are
-- out of combat, at the banker, the bank can buy a tab (CanPurchaseBankTab,
-- not HasMaxBankTabs), a next slot and its price are known, the price can
-- be paid, the game's button exists, and the game's own bank panel shows
-- the character bank (BankPanel:GetActiveBankType, read only; the game's
-- button buys for the bank it shows; a panel that can't say is let be).
-- With no character tab bought (the bank itself, tab 1, is the first one to
-- "buy" and costs 0, shown as "Free") the bank has no view: the empty view
-- shows the same cost and button under its note (AnchorEmpty), and the game's
-- button is the first of its two that is shown.
-- Otherwise it is greyed, with
-- type and clickbutton cleared and the reason in its tooltip ("Not in
-- combat.", ...); with no slot to buy the line isn't there. A click on a
-- locked slot says the same in chat. A client that can't say which slots
-- are bought shows every slot as a plain slot and has no buying. The row
-- listens to PLAYER_MONEY only while it shows, to redraw and to refresh
-- the tooltip under the pointer, and the line to the combat events only
-- while it can show (PLAYER_REGEN_DISABLED counts as combat at once: the
-- lockdown starts after it). Every value the game returns goes through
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
local window -- the bank window (the Purchase line is a child of it)
local emptyPlaced = false -- the last layout made room for the line in the empty view
local placedLine = false -- the last layout made room for the Purchase line
local oneLine = false -- ... on the slots' own line (else on a line under them)
local needLayout = false -- the line changed in combat: lay out when it ends
local laying = false
local attrTarget -- the game's button the Purchase button's clickbutton is now
local inCombat = false -- PLAYER_REGEN_DISABLED seen, PLAYER_REGEN_ENABLED not yet
local listening = false -- the combat events are registered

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

-- A price as text: "Free" for 0 (the first character tab on WoW Forever, the
-- bank itself, costs nothing but must be "bought"), else the money string.
function BankSlots.PriceText(cost)
    if cost == 0 then return L["Free"] end
    return ns.MoneyText(cost)
end

-- The next slot's price in copper (0 is a price), nil when the client can't say.
function BankSlots.Cost(info)
    if not (info and info.next) then return nil end
    local d = nextData()
    if d == nil then return nil end
    return d.cost
end

local function money()
    local m = type(GetMoney) == "function" and ns.plain(GetMoney()) or nil
    return type(m) == "number" and m or nil
end

-- Is the next slot out of reach for the gold (the game's canAfford in d, or
-- less gold than the price)?
local function poor(d)
    if not d then return false end
    if d.afford == false then return true end
    local have = money()
    return have ~= nil and have < d.cost
end

-- What the game says now: the bank bag slots (BankSlots.Info) and the next
-- slot's data. Read once by whoever needs them and passed down.
local function read()
    local info = BankSlots.Info()
    return info, info and info.next and nextData() or nil
end

-- The game's own purchase button, which the Purchase button clicks. The game
-- has two: the bank panel's and the one in its purchase prompt (which a bank
-- with nothing bought yet shows). The first of the two that is shown; if
-- neither is, the bank panel's, else the prompt's. nil while the game has
-- made neither (BankPanel may not exist until the bank first opens). Only
-- read.
local function isButton(b) return type(b) == "table" and type(b.Click) == "function" and b or nil end
local function isShown(b)
    if type(b.IsShown) ~= "function" then return false end
    local ok, r = pcall(b.IsShown, b)
    return ok and ns.plain(r) == true
end
function BankSlots.GameButton()
    local panel = _G.BankPanel
    if type(panel) ~= "table" then return nil end
    local prompt = panel.PurchasePrompt
    local cost = type(prompt) == "table" and prompt.TabCostFrame
    local first = isButton(panel.PurchaseButton)
    local second = type(cost) == "table" and isButton(cost.PurchaseButton) or nil
    if first and isShown(first) then return first end
    if second and isShown(second) then return second end
    return first or second
end

-- Which bank the game's panel shows now (BankPanel:GetActiveBankType, only
-- read), nil when it can't say: the game's purchase button buys for that
-- bank, not for the one in Fathom's window.
local function gameBankType()
    local panel = _G.BankPanel
    if type(panel) ~= "table" or type(panel.GetActiveBankType) ~= "function" then return nil end
    local ok, t = pcall(panel.GetActiveBankType, panel)
    t = ok and ns.plain(t) or nil
    return type(t) == "number" and t or nil
end

-- Are you in combat? PLAYER_REGEN_DISABLED comes before the lockdown starts,
-- so InCombatLockdown is still false then: the event itself counts
-- (inCombat, cleared by PLAYER_REGEN_ENABLED), and so does being in combat.
local function combat()
    if inCombat or InCombatLockdown() then return true end
    return type(UnitAffectingCombat) == "function" and UnitAffectingCombat("player") and true or false
end

-- Why the Purchase button can't be used now (a sentence), nil when it can.
-- d: the next slot's data.
local function reason(d)
    if combat() then return L["Not in combat."] end
    if not bank().atBanker then return L["Talk to a banker to buy it."] end
    if poor(d) then return L["You don't have enough gold."] end
    if not BankSlots.GameButton() then return L["Buy it in the game's bank window."] end
    local shown, mine = gameBankType(), charType()
    if shown ~= nil and mine ~= nil and shown ~= mine then
        return L["Show the character bank in the game's bank window."]
    end
    return nil
end

local function state(b)
    local info = BankSlots.Info()
    b.locked = info ~= nil and not info.set[b.bag]
    b.next = info ~= nil and info.next == b.bank
end

-- A tooltip's price line, red when it can't be paid.
local function priceLine(d)
    local r, g, bl
    if poor(d) then r, g, bl = host:Color("bad") else r, g, bl = 1, 1, 1 end
    GameTooltip:AddLine(BankSlots.PriceText(d.cost), r, g, bl)
end

-- Can this next slot be bought at all (the bank can, a price is known)?
local function buyable(info, d)
    return info ~= nil and info.next ~= nil and info.can and d ~= nil
end

local function enter(b)
    if not b.locked then return false end
    local info, d = read()
    if not (b.next and buyable(info, d)) then
        GameTooltip:SetText(L["Bank slot not bought"], 1, 1, 1, 1, true)
        if info and b.next == false and info.can then
            GameTooltip:AddLine(L["Buy the slot before it first."], nil, nil, nil, true)
        end
        return true
    end
    GameTooltip:SetText(L["Buy a bank bag slot"], 1, 1, 1, 1, true)
    priceLine(d)
    GameTooltip:AddLine(reason(d) or L["Use the Purchase button."], nil, nil, nil, true)
    return true
end

-- A click on a locked slot buys nothing: it points to the Purchase button.
local function click(b)
    local info, d = read()
    if not info then return end
    if not b.next then
        if info.can then host:Print(L["Buy the slot before it first."]) end
        return
    end
    if not buyable(info, d) then return end
    host:Print(reason(d) or L["Use the Purchase button."])
end

---------------------------------------------------------------------------
-- The Purchase button
---------------------------------------------------------------------------

-- The Purchase button's tooltip.
local function showTip(owner)
    local info, d = read()
    if not buyable(info, d) then return end
    GameTooltip:SetOwner(owner, "ANCHOR_TOP")
    -- (in the empty view the click buys the bank itself)
    GameTooltip:SetText(BankSlots.EmptyShown() and L["Open your bank"] or L["Buy a bank bag slot"], 1, 1, 1, 1, true)
    priceLine(d)
    GameTooltip:AddLine(reason(d) or L["The game asks you to confirm."], nil, nil, nil, true)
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
-- character bank, and a slot can be bought)? info, d: what read() gave.
local function lineWanted(info, d)
    if not (row and wanted and toggle and bank().Current()) then return false end
    local v = bank().Current()
    if v.kind ~= "character" or v.empty then return false end
    return buyable(info, d)
end

-- Can the bank itself be bought now (a bag-slot bank, no character tab
-- bought, the bank can buy one, its price is known)? Read from the game
-- alone, so Bank.Views can ask before the row is built.
function BankSlots.OpenWanted()
    if not (C_Bank and C_Bank.FetchPurchasedBankTabIDs) then return false end
    local set = bank().PurchasedIDs()
    if not set or numBought(set) ~= 0 then return false end
    if C_Bank.HasMaxBankTabs and ns.plain(C_Bank.HasMaxBankTabs(charType())) == true then return false end
    if C_Bank.CanPurchaseBankTab and ns.plain(C_Bank.CanPurchaseBankTab(charType())) == false then return false end
    return nextData() ~= nil
end

-- Does the Purchase line belong in the empty view (a bag-slot bank with no
-- character tab bought, and the first can be bought)? That view is the
-- character bank's own, empty, first among the views (Bank.Views), or the
-- only one, or no view at all when the bank can't be bought. Its price may
-- be 0 (Free).
local function emptyWanted(info, d)
    if not (row and window and bank().BagSlotBank()) then return false end
    local v = bank().Current()
    if v and not v.empty then return false end
    return info ~= nil and info.bought == 0 and buyable(info, d)
end

-- Is the empty view the one in view?
function BankSlots.EmptyShown()
    local v = bank().Current()
    return v ~= nil and v.empty == true
end

-- Which place the line is for now: "empty", "row" or nil.
local function lineMode(info, d)
    if emptyWanted(info, d) then return "empty" end
    if lineWanted(info, d) then return "row" end
    return nil
end

-- The combat events matter only while the line can show (or a layout waits
-- for the end of combat).
local function listen(on)
    if on == listening then return end
    listening = on
    inCombat = false
    if on then
        events:RegisterEvent("PLAYER_REGEN_DISABLED")
        events:RegisterEvent("PLAYER_REGEN_ENABLED")
        events:RegisterEvent("PLAYER_MONEY") -- (the empty view has no row to listen)
    else
        events:UnregisterEvent("PLAYER_MONEY")
        events:UnregisterEvent("PLAYER_REGEN_DISABLED")
        events:UnregisterEvent("PLAYER_REGEN_ENABLED")
    end
end

-- What Anchor placed against: the slots' size and count, the window's width.
local placedSlot, placedN, placedWidth = 0, 0, 0

-- Set the cost text and measure it (the one place a width is cleared, as a
-- width set before would cap the measure), then give it its width again for
-- the line it is on. Returns the text's width.
function BankSlots.MeasureCost(d)
    costText:SetWidth(0)
    costText:SetText(L["Cost: %s"]:format(BankSlots.PriceText(d.cost)))
    local costW = costText:GetStringWidth()
    if placedLine or emptyPlaced then
        if oneLine or emptyPlaced then
            costText:SetWidth(math.max(1, costW))
        else
            costText:SetWidth(math.max(40, placedWidth - visual:GetWidth() - 8))
        end
    end
    return costW
end

local PAD = 12 -- between the slots and the cost

-- Do the slots, a gap, the cost and the button fit on one line? Not when the
-- button is taller than the slots (it would spill into the row above).
local function fitsOneLine(costW)
    local slotsW = placedN * placedSlot + (placedN - 1) * Slots.GAP
    return visual:GetHeight() <= placedSlot
        and slotsW + PAD + costW + 8 + visual:GetWidth() <= placedWidth
end

-- Bring the Purchase line up to date: the button, the cost, its attributes.
-- The game is read once here.
function BankSlots.Update()
    if not visual then return end
    local info, d = read()
    local mode = lineMode(info, d)
    local inEmpty = mode == "empty"
    local placed = inEmpty and emptyPlaced or (mode == "row" and placedLine)
    local host_ = inEmpty and window or row.frame
    local shown = mode ~= nil and placed and host_:IsVisible() and true or false
    local relayout = false
    visual:SetShown(shown)
    costText:SetShown(shown)
    local why
    if shown then
        why = reason(d)
        costText.token = poor(d) and Kit.BAD or Kit.INK
        costText:SetTextColor(host:Color(costText.token))
        -- (the text may be longer now, or the button another size: does the
        -- line still fit where Anchor put it?)
        local costW = BankSlots.MeasureCost(d)
        Kit.SetEnabled(visual, why == nil, why)
        if mode == "row" and not laying and oneLine ~= fitsOneLine(costW) then relayout = true end
    end
    setAttributes(shown and why == nil and BankSlots.GameButton() or nil)
    local stale = ((mode == "row") ~= placedLine and row.frame:IsVisible())
        or ((inEmpty) ~= emptyPlaced and window:IsVisible())
    if (stale or relayout) and not laying then
        if InCombatLockdown() then needLayout = true else needLayout = false; ns.BankWindow.Layout() end
    end
    listen(mode ~= nil or needLayout)
end

-- The Purchase button: Kit.Button made from InsecureActionButtonTemplate,
-- type "click" (as the dialogue key's proxy). It is as wide and as tall as
-- its label asks, as every Kit button. RegisterForClicks("AnyDown",
-- "AnyUp"): the template's OnClick acts on the edge
-- SecureActionButton_ShouldUseOnKeyDown says (the press with
-- ActionButtonUseKeyDown on, else the release) and ignores the other, so
-- one click is one purchase button click on either setting.
local function makeButton(parent)
    local b = Kit.Button(parent, L["Purchase"], nil, { template = "InsecureActionButtonTemplate" })
    b:RegisterForClicks("AnyDown", "AnyUp")
    b:HookScript("OnEnter", function(self) showTip(self) end)
    b:HookScript("OnLeave", function() GameTooltip:Hide() end)
    -- Reached with the attributes off (the click does nothing else): say
    -- why, on one edge only, the one the template acts on when it can click.
    b:HookScript("PostClick", function(self, _, down)
        if attrTarget then return end
        local useDown = false
        local should = _G.SecureActionButton_ShouldUseOnKeyDown
        if type(should) == "function" then
            useDown = should(self) and true or false
        end
        if (down and true or false) ~= useDown then return end
        local info, d = read()
        if buyable(info, d) then host:Print(reason(d) or L["Use the Purchase button."]) end
    end)
    return b
end

local function buildLine(win)
    window = win
    visual = makeButton(win) -- (a child of the window: the row is hidden in the empty view)
    visual:Hide()
    costText = Kit.text(win, "body", 12, Kit.INK, "RIGHT")
    costText:SetPoint("RIGHT", visual, "LEFT", -8, 0)
    costText:Hide()
    -- Combat greys the button (and ends it): plain updates. The events are
    -- registered by Update, only while the line can show.
    events = CreateFrame("Frame")
    events:SetScript("OnEvent", function(_, event)
        if event == "PLAYER_REGEN_DISABLED" then inCombat = true
        elseif event == "PLAYER_REGEN_ENABLED" then inCombat = false end
        BankSlots.Update()
        if needLayout and not InCombatLockdown() then
            needLayout = false
            ns.BankWindow.Layout()
            BankSlots.Update()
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
    buildLine(win)
    paint()
end

-- Is a view of the character bank (not the warband bank, not the empty view
-- of a bank not bought yet) in view?
local function onBank()
    local v = bank().Current()
    return v ~= nil and v.kind == "character" and not v.empty
end

-- The search row's icon, when there is one to show now.
function BankSlots.RowButtons()
    if toggle and onBank() then return { toggle } end
    return {}
end

-- Place the row (out of combat, from the window's Layout); its height. The
-- cost and the Purchase button go on the slots' own line, right-aligned to the
-- window's right edge and centred on the slots, when the slots, a gap, the
-- cost and the button all fit in the width; otherwise on a line of their own
-- under the slots. Measured again at every layout (a resize, a text size
-- change, the line showing or hiding all lay the window out again).
function BankSlots.Anchor(win, y, width, size)
    if not row then return 0 end
    local show = onBank()
    toggle:SetShown(show)
    laying = true
    local info, d = read()
    placedLine = show and lineWanted(info, d)
    local h = Slots.Place(row, win, y, width, size, wanted and show)
    oneLine = false
    if h > 0 and placedLine then
        local slot = h - 6
        placedSlot, placedN, placedWidth = slot, #row.buttons, width
        local costW = BankSlots.MeasureCost(d)
        local btnH = visual:GetHeight()
        visual:ClearAllPoints()
        if fitsOneLine(costW) then
            oneLine = true
            visual:SetPoint("RIGHT", row.frame, "TOPRIGHT", 0, -slot / 2)
            h = math.max(h, math.ceil((slot + btnH) / 2) + 6)
        else
            visual:SetPoint("TOPRIGHT", row.frame, "BOTTOMRIGHT", 0, -4)
            h = h + btnH + 4
        end
        BankSlots.MeasureCost(d) -- (the widths for the line it is on)
    else
        placedLine = false
    end
    laying = false
    BankSlots.Update()
    return h
end

-- The empty view's line (no character tab bought, the first can be): placed
-- under the note, right-aligned. Called at every layout from the window's
-- minGridHeight, whatever the views; its height (0 when there is no line).
-- Not Update: the layout's Anchor calls it next.
function BankSlots.AnchorEmpty(note)
    if not (visual and note) then return 0 end
    laying = true
    local info, d = read()
    emptyPlaced = emptyWanted(info, d)
    local h = 0
    if emptyPlaced then
        visual:ClearAllPoints()
        visual:SetPoint("TOPRIGHT", note, "BOTTOMRIGHT", 0, -6)
        BankSlots.MeasureCost(d)
        h = visual:GetHeight() + 6
    end
    laying = false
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
function BankSlots.Listening() return listening end -- the combat events are registered
function BankSlots.OneLine() return oneLine end
function BankSlots.Purchase() return visual end -- the Purchase button
function BankSlots.CostText() return costText end
