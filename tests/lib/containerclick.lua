-- The game's container item click and its bank, as the 12.x source has
-- them (Gethe/wow-ui-source, live 12.1.5, Blizzard_UIPanels_Game/Mainline;
-- forever loads its own Mainline copy with a Camelot override, and the
-- click path is identical), for the bank
-- deposit tests (roadmap R3.2, review finding R3-2). Load after T.reset and
-- T.gameBankFrame:
--
--   local Click = dofile("tests/lib/containerclick.lua")
--   Click.install(T)
--
-- What it models:
--
-- * BankFrame (BankFrame.lua): a BankPanel child, hidden in its XML
--   (hidden="true"), and two tabs, the character bank and the warband
--   bank (GenerateBankTypeTabs). Only BankFrameMixin:OnShow picks a tab
--   (SelectDefaultTab -> SelectFirstAvailableTab -> SetTab, which calls
--   BankPanel:SetBankType and shows the panel through the tab system).
--   GetActiveBankType is `self.BankPanel:IsShown() and
--   self.BankPanel:GetActiveBankType() or nil`. OnShow runs only when the
--   frame becomes visible, so never under a hidden parent.
--
-- * ContainerFrameItemButtonTemplate's OnClick (ContainerFrame.lua,
--   ContainerFrameItemButtonMixin:OnClick and ContainerFrameItemButton_OnClick):
--   a modified click goes to OnModifiedClick (no use, no deposit), except a
--   modified right-click on a lootable item with AUTOLOOTTOGGLE; a left
--   click picks the item up; a right click ends in
--   `C_Container.UseContainerItem(bag, slot, nil, BankFrame:GetActiveBankType(), false)`.
--   On an older client (no Enum.BankType; Classic ContainerFrame_Shared.lua)
--   the right click is `UseContainerItem(bag, slot, nil, nil,
--   BankFrame:IsShown() and BankFrame.selectedTab == 2)`. The template's
--   code is the game's: it runs inside T.secure.
--
-- * C_Container.UseContainerItem's outcome (what the server does), logged
--   in T.world.useLog as { bag, slot, bankType, secure, outcome }:
--   "sold" at a merchant; at a banker, an item in the bank comes back to
--   the bags ("withdraw"); an item in the bags with a bank type goes into
--   that bank ("deposit:0" character, "deposit:2" warband), into the first
--   free slot of its tabs; with no bank type it is used or equipped
--   ("used", the R3-2 failure), as it is with a bank type that can't be
--   used there (W.bankUnusable, W.bankLocked, or no tab bought: the worst
--   case, R4-S1), and on an older
--   client it goes into the
--   bank ("deposit:bank", or "deposit:reagent"). Away from a banker it is
--   "used". A protected call from addon code in combat is recorded in
--   T.world.secureCalls (and nothing moves).
--
-- * T.mouseClick(button, mouseButton): a hardware click on an item
--   button. Like the client, the click goes to the topmost visible frame
--   over it that takes mouse clicks (IsMouseClickEnabled) and doesn't pass
--   that button through (SetPassThroughButtons); here, a child frame with a
--   higher frame level. That frame's OnClick runs as addon code if it is
--   registered for the click (RegisterForClicks "RightButtonUp"); a frame
--   that takes the click without being registered swallows it. With none,
--   the item button's own (template) OnClick runs, as the game's code, if
--   the button is registered for it (the template's OnLoad registers
--   LeftButtonUp and RightButtonUp).
--   T.world.templateClicks counts those.
--
-- * IsModifiedClick from T.world.mods (shift, ctrl, alt).
--
-- Modelling choices (where the mock is simpler than the client):
--   - BankFrame has two tabs, character then warband; SelectDefaultTab
--     takes the first whose C_Bank.CanUseBank is true (the game asks
--     CanViewBank for tab visibility; the mock has only CanUseBank).
--   - The tab system is reduced to SetTab showing BankPanel and setting
--     selectedTab; no tab buttons, title or purchase tab.
--   - OnModifiedClick only counts (T.world.modifiedClicks): socketing,
--     links, dress-up and split stack are not modelled. AUTOLOOTTOGGLE is
--     Shift, and the mock's items never have loot, so that path is
--     reachable but not exercised.
--   - The server's outcome is simplified: a deposit goes to the first free
--     slot of that bank type's tabs (tab assignment flags ignored), a
--     withdrawal to the first free slot of bags 0 to 4, and "used" removes
--     the item whatever it is (consumed, learned or equipped).
--   - Hit-testing looks only at the item button's own descendants with a
--     higher frame level (not at other windows over it), and pointing
--     (OnEnter) is not routed: the catcher's motion flag is checked
--     directly.
--   - Taint is modelled only as "game code" (T.secure) versus "addon
--     code": a protected call from addon code in combat is recorded, and
--     the template click runs as the game's. Tainting by reading a field
--     addon code wrote is not modelled; the suites check instead that no
--     field is written on the item buttons.

local Click = {}

local CHARACTER, ACCOUNT = 0, 2
local CHARACTER_TABS = { 6, 11 }
local ACCOUNT_TABS = { 12, 16 }

local function modern() return rawget(Enum, "BankType") ~= nil end

-- The 12.x BankFrame's tab state on the mock BankFrame (T.gameBankFrame).
local function bankFrame(T)
    local f = rawget(_G, "BankFrame")
    if not f then return end
    local panel = T.newObject("Frame", "BankPanel", f)
    panel.shown = false -- hidden="true" in BankFrame.xml
    f.BankPanel = panel
    function panel:SetBankType(t) self.bankType = t end
    function panel:GetActiveBankType() return self.bankType end
    f.TabIDToBankType = { [1] = CHARACTER, [2] = ACCOUNT }
    function f:SetTab(tabID)
        self.BankPanel:SetBankType(self.TabIDToBankType[tabID])
        self.BankPanel:Show() -- the tab system shows the tab's page
        self.selectedTab = tabID
    end
    function f:SelectDefaultTab()
        for tabID = 1, 2 do
            local canView = C_Bank == nil or C_Bank.CanUseBank == nil or C_Bank.CanUseBank(self.TabIDToBankType[tabID])
            if canView then
                self:SetTab(tabID)
                return
            end
        end
    end
    function f:GetActiveBankType()
        if not modern() then return nil end
        return self.BankPanel:IsShown() and self.BankPanel:GetActiveBankType() or nil
    end
    local onShow = f.scripts.OnShow
    f.scripts.OnShow = function(self)
        if not self:IsVisible() then return end
        onShow(self)
        T.secure(function() self:SelectDefaultTab() end)
    end
end

local function T_world() return Click.T.world end
local function bagSize(bag)
    local b = T_world().bags[bag]
    return b and (b.size or #b) or 0
end

local function inRange(bag, range) return bag >= range[1] and bag <= range[2] end
local function isBankBag(bag)
    if modern() then return inRange(bag, CHARACTER_TABS) or inRange(bag, ACCOUNT_TABS) end
    return bag == -1 or bag == -3 or (bag >= 6 and bag <= 12)
end

-- The first free slot in these bags, or nil.
local function freeSlot(bags)
    local W = T_world()
    for _, bag in ipairs(bags) do
        for slot = 1, bagSize(bag) do
            if not W.bags[bag][slot] then return bag, slot end
        end
    end
end
local function rangeList(r)
    local out = {}
    for b = r[1], r[2] do out[#out + 1] = b end
    return out
end

local function move(fromBag, fromSlot, toBag, toSlot)
    local W = T_world()
    W.bags[toBag][toSlot] = W.bags[fromBag][fromSlot]
    W.bags[fromBag][fromSlot] = nil
end

-- A bank type's bought tabs (its tab bags that have slots).
local function boughtTabs(bankType)
    local out = {}
    for _, b in ipairs(rangeList(bankType == ACCOUNT and ACCOUNT_TABS or CHARACTER_TABS)) do
        if bagSize(b) > 0 then out[#out + 1] = b end
    end
    return out
end

local function useContainerItem(T, bag, slot, unit, bankType, reagentBankOpen)
    local W = T.world
    local secure = T.isSecure()
    local entry = { bag = bag, slot = slot, bankType = bankType, secure = secure }
    W.useLog[#W.useLog + 1] = entry
    W.used[#W.used + 1] = bag .. ":" .. slot
    if W.combat and not secure then
        W.secureCalls[#W.secureCalls + 1] = "UseContainerItem"
        entry.outcome = "blocked"
        return
    end
    local b = W.bags[bag]
    local it = b and slot >= 1 and slot <= bagSize(bag) and b[slot] or nil
    if not it then
        entry.outcome = "empty"
        return
    end
    if W.merchant then
        W.money = W.money + (it.sellPrice or W.prices[it.itemID] or 0) * (it.stackCount or 1)
        b[slot] = nil
        entry.outcome = "sold"
        return
    end
    if W.bankOpen and isBankBag(bag) then
        local toBag, toSlot = freeSlot({ 0, 1, 2, 3, 4 })
        if toBag then move(bag, slot, toBag, toSlot) end
        entry.outcome = "withdraw"
        return
    end
    if W.bankOpen and not modern() then
        local reagent = reagentBankOpen and -3 or nil
        local toBag, toSlot = freeSlot(reagent and { -3 } or { -1, 6, 7, 8, 9, 10, 11, 12 })
        if toBag then move(bag, slot, toBag, toSlot) end
        entry.outcome = reagent and "deposit:reagent" or "deposit:bank"
        return
    end
    -- A bank type that can't be used here (W.bankUnusable, locked, or no
    -- tab bought, a warband banker before the warband bank is bought):
    -- not known from the
    -- source (UseContainerItem is the client's), so the mock takes the
    -- worst case of review finding R4-S1: like no bank type, the item is
    -- used or equipped.
    if W.bankOpen and bankType ~= nil and not W.bankUnusable[bankType] and W.bankLocked[bankType] == nil
        and #boughtTabs(bankType) > 0 then
        local range = bankType == ACCOUNT and ACCOUNT_TABS or CHARACTER_TABS
        local toBag, toSlot = freeSlot(rangeList(range))
        if toBag then move(bag, slot, toBag, toSlot) end
        entry.outcome = "deposit:" .. bankType
        return
    end
    -- Used: a consumable is consumed, gear is equipped (gone from the bags
    -- either way).
    b[slot] = nil
    W.consumed[#W.consumed + 1] = it.name or it.itemID
    entry.outcome = "used"
end

-- ContainerFrameItemButtonMixin:OnClick and ContainerFrameItemButton_OnClick.
local function templateOnClick(self, button)
    local T = Click.T
    local W = T.world
    W.templateClicks = W.templateClicks + 1
    local bag, slot = self:GetParent():GetID(), self:GetID()
    local modifiedClick = IsModifiedClick()
    if button ~= "LeftButton" and modifiedClick and IsModifiedClick("AUTOLOOTTOGGLE") then
        local info = C_Container.GetContainerItemInfo(bag, slot)
        if info and info.hasLoot then modifiedClick = false end
    end
    if modifiedClick then
        W.modifiedClicks = W.modifiedClicks + 1
        return
    end
    if button == "LeftButton" then
        W.pickups[#W.pickups + 1] = bag .. ":" .. slot
        return
    end
    if modern() then
        C_Container.UseContainerItem(bag, slot, nil, BankFrame:GetActiveBankType(), false)
    else
        C_Container.UseContainerItem(bag, slot, nil, nil, BankFrame:IsShown() and (BankFrame.selectedTab == 2))
    end
end

local function hasValue(list, v)
    for _, x in ipairs(list or {}) do if x == v then return true end end
    return false
end

-- The frame over `button` that takes this click, or nil.
local function catcherOver(button, mouseButton)
    local best
    local function walk(f)
        for _, c in ipairs(rawget(f, "children") or {}) do
            local kind = rawget(c, "kind")
            if kind ~= "Texture" and kind ~= "FontString" and kind ~= "MaskTexture" and kind ~= "AnimationGroup" then
                if c:IsVisible() and c:IsMouseClickEnabled() and not hasValue(rawget(c, "passThrough"), mouseButton)
                    and c:GetFrameLevel() > button:GetFrameLevel()
                    and (not best or c:GetFrameLevel() >= best:GetFrameLevel()) then
                    best = c
                end
                walk(c)
            end
        end
    end
    walk(button)
    return best
end
Click.CatcherOver = catcherOver

function Click.install(T)
    Click.T = T
    local W = T.world
    W.useLog, W.consumed, W.pickups = {}, {}, {}
    W.templateClicks, W.modifiedClicks = 0, 0
    bankFrame(T)
    C_Container.UseContainerItem = function(...) return useContainerItem(T, ...) end
    _G.IsModifiedClick = function(what)
        local m = W.mods or {}
        local any = m.shift or m.ctrl or m.alt
        if what == "AUTOLOOTTOGGLE" then return m.shift == true end
        return any and true or false
    end
    local create = _G.CreateFrame
    _G.CreateFrame = function(kind, name, parent, template)
        local f = create(kind, name, parent, template)
        if template and tostring(template):find("ContainerFrameItemButtonTemplate", 1, true) then
            f.scripts.OnClick = templateOnClick
            f.clicks = { "LeftButtonUp", "RightButtonUp" } -- (its OnLoad's RegisterForClicks)
        end
        return f
    end
    -- A hardware click on a slot.
    function T.mouseClick(button, mouseButton)
        mouseButton = mouseButton or "LeftButton"
        if not button:IsVisible() then return "hidden" end
        local over = catcherOver(button, mouseButton)
        if over then
            if hasValue(rawget(over, "clicks"), mouseButton .. "Up") and over.scripts.OnClick then
                T.insecure(over.scripts.OnClick, over, mouseButton, false)
                return "addon"
            end
            return "swallowed"
        end
        if not hasValue(rawget(button, "clicks"), mouseButton .. "Up") then return "unregistered" end
        T.secure(button.scripts.OnClick, button, mouseButton, false)
        return "game"
    end
    -- The last UseContainerItem outcome, or "" (none since n).
    function T.lastUse(n)
        local e = W.useLog[#W.useLog]
        if not e or (n and #W.useLog <= n) then return "" end
        return e.outcome
    end
end

return Click
