-- Fettle_Bags: the window. A kit window (Fettle/Kit.lua) with a search box,
-- one grid of slots for all the bags, and a footer with your money, the
-- free slots and, at a merchant, "Sell junk". It is dragged where you want
-- it and stays there (saved like Huddle's window, not in Edit Mode: a bag
-- window is opened and moved often, by hand).
--
-- The window itself is a plain frame and is made whenever it is first
-- needed, in combat too. Laying out the slots (making the item buttons,
-- anchoring them, showing or hiding them) happens out of combat only, and
-- only once Fettle's bags are in use: a bag that changes size in combat
-- (or a window first opened in combat) is laid out when combat ends.
-- Drawing the items (icons, counts, borders, search) works any time.

local _, ns = ...
local host = ns.host
local L = host.L
local Kit = host:Kit()
local Item = ns.Item

local Window = {}
ns.Window = Window

local PAD = 10
local win, grid, search, hint, money, free, sell

-- The rows that hold text grow with the text size (Kit.px, roadmap 2.20):
-- the title bar, the search row and the footer.
local function rowHeights()
    return Kit.px(28) + 2, Kit.px(22) + 8, Kit.px(24) + 6
end

-- Put the search box and the grid under a title bar of today's height.
local function anchorRows()
    local top, searchH = rowHeights()
    search:ClearAllPoints()
    search:SetPoint("TOPLEFT", PAD, -(top + 4))
    search:SetPoint("TOPRIGHT", -PAD, -(top + 4))
    grid:ClearAllPoints()
    grid:SetPoint("TOPLEFT", PAD, -(top + searchH + 4))
end

local bagFrames = {}  -- [bag] = parent frame with SetID(bag)
local buttons = {}    -- [bag] = { [slot] = button }
local sizes = {}      -- [bag] = slots laid out
local made = 0        -- buttons made so far (for their names)
local query = ""      -- search text, lower case
local dirty = true    -- something changed while the window was closed
local laidOut = false -- the slots were laid out at least once

local function db() return host:GetDB() end

-- Money as gold, silver and copper ("12g 5s 30c"), in plain text.
function Window.Money(copper)
    copper = math.floor(tonumber(copper) or 0)
    local g, s, c = math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100
    if g > 0 then return ("%dg %ds %dc"):format(g, s, c) end
    if s > 0 then return ("%ds %dc"):format(s, c) end
    return ("%dc"):format(c)
end

local function moneyText(copper)
    if GetCoinTextureString then return GetCoinTextureString(copper) end
    return Window.Money(copper)
end

-- How far left Fettle's window starts when the game's bags show too.
Window.BESIDE_GAME = 480

local function place()
    win:ClearAllPoints()
    local p = db().point
    if type(p) == "table" and type(p[1]) == "string" then
        local saved = tonumber(p[5])
        if not saved or saved < 0.5 or saved > 2 then saved = 1 end -- (hand-edited)
        local k = saved / (win:GetScale() or 1)
        win:SetPoint(p[1], UIParent, p[2] or p[1], (tonumber(p[3]) or 0) * k, (tonumber(p[4]) or 0) * k)
    elseif db().hideGame then
        win:SetPoint("BOTTOMRIGHT", UIParent, "BOTTOMRIGHT", -60, 110)
    else
        -- Both windows show: leave the bottom right, where the game's bags
        -- open, to them.
        win:SetPoint("BOTTOMRIGHT", UIParent, "BOTTOMRIGHT", -Window.BESIDE_GAME, 110)
    end
end

function Window.ResetPosition()
    db().point = nil
    if win then place() end
end

local function build()
    win = Kit.Window("FettleBagsWindow", L["Bags"], 400, 300)
    win:SetFrameStrata("HIGH")
    win:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, relPoint, x, y = self:GetPoint(1)
        -- With the scale: offsets are in the window's own scaled units.
        db().point = { point, relPoint, x, y, self:GetScale() }
    end)
    search = Kit.textBox(win, 200, false, true)
    hint = Kit.text(search, "body", 12, Kit.DIM)
    hint:SetPoint("LEFT", 6, 0)
    hint:SetText(L["Search"])
    search:SetScript("OnTextChanged", function(self)
        local text = self:GetText() or ""
        hint:SetShown(text == "" and not self:HasFocus())
        Window.Search(text)
    end)
    search:SetScript("OnEditFocusGained", function() hint:Hide() end)
    search:SetScript("OnEditFocusLost", function(self) hint:SetShown((self:GetText() or "") == "") end)
    search:SetScript("OnEscapePressed", function(self)
        self:SetText("")
        self:ClearFocus()
    end)
    grid = CreateFrame("Frame", nil, win)
    anchorRows()
    money = Kit.text(win, "mono", 12, Kit.INK)
    money:SetPoint("BOTTOMLEFT", PAD, 10)
    free = Kit.text(win, "body", 12, Kit.MUTED)
    free:SetPoint("LEFT", money, "RIGHT", 14, 0)
    sell = Kit.button(win, L["Sell junk"], function() ns.Junk.Sell(false) end)
    sell:SetPoint("BOTTOMRIGHT", -PAD, 6)
    sell:SetTip(L["Sells every grey item in your bags to this merchant."])
    sell:Hide()
    win:SetScript("OnShow", function()
        Kit.Refont()
        place()
        Window.Refresh()
        sell:SetShown(ns.Junk.merchantOpen == true)
    end)
    -- The close button and Esc (UISpecialFrames) both just hide the
    -- window; OnHide below does the rest for either.
    win:SetScript("OnHide", function()
        search:ClearFocus()
        ns.Hide.CloseHidden()
        -- As the game does when its bags close: items are no longer new.
        if C_NewItems and C_NewItems.ClearAll then C_NewItems.ClearAll() end
    end)
end

-- Lay the slots out: as many as each bag has, row by row, the reagent bag
-- on a row of its own. Out of combat only: in combat it waits.
function Window.Layout()
    if not win then build() end -- a plain frame: fine in combat
    if InCombatLockdown() then
        host:RunOutOfCombat(Window.Layout, "layout")
        Window.Refresh() -- the slots there are still drawn now
        return false
    end
    laidOut = true
    local s = db()
    local cols = math.max(1, math.floor(tonumber(s.columns) or 10))
    local size = math.max(16, tonumber(s.size) or 37)
    local gap = math.max(0, tonumber(s.spacing) or 4)
    local i = 0
    local ids, reagent = ns.BagIDs()
    for _, bag in ipairs(ids) do
        local n = tonumber(C_Container.GetContainerNumSlots(bag)) or 0
        local parent = bagFrames[bag]
        if not parent then
            parent = CreateFrame("Frame", nil, grid)
            parent:SetID(bag)
            parent:SetAllPoints()
            bagFrames[bag] = parent
            buttons[bag] = {}
        end
        if bag == reagent and n > 0 and i % cols ~= 0 then i = i + cols - i % cols end
        local list = buttons[bag]
        for slot = 1, n do
            local b = list[slot]
            if not b then
                made = made + 1
                b = Item.New(parent, made)
                list[slot] = b
            end
            Item.Place(b, bag, slot)
            b:ClearAllPoints()
            b:SetSize(size, size)
            b:SetPoint("TOPLEFT", parent, "TOPLEFT", (i % cols) * (size + gap), -math.floor(i / cols) * (size + gap))
            b:Show()
            i = i + 1
        end
        for slot = n + 1, #list do list[slot]:Hide() end
        sizes[bag] = n
    end
    local rows = math.max(1, math.ceil(i / cols))
    local gw = cols * size + (cols - 1) * gap
    local gh = rows * size + (rows - 1) * gap
    grid:SetSize(gw, gh)
    anchorRows()
    local top, searchH, footH = rowHeights()
    win:SetSize(math.max(gw + PAD * 2, 240), top + searchH + 4 + gh + 8 + footH)
    Window.slots = i
    Window.Refresh()
    return true
end

-- Has any bag changed size since the last layout?
function Window.SizesChanged()
    for _, bag in ipairs((ns.BagIDs())) do
        if (tonumber(C_Container.GetContainerNumSlots(bag)) or 0) ~= (sizes[bag] or -1) then return true end
    end
    return false
end

local function eachButton(fn)
    for _, bag in ipairs((ns.BagIDs())) do
        local list = buttons[bag]
        if list then
            for slot = 1, sizes[bag] or 0 do fn(list[slot]) end
        end
    end
end
Window.EachButton = eachButton

function Window.UpdateFooter()
    if not win then return end
    money:SetText(moneyText(GetMoney and GetMoney() or 0))
    local n = 0
    for _, bag in ipairs((ns.BagIDs())) do
        n = n + (tonumber(ns.plain((C_Container.GetContainerNumFreeSlots(bag)))) or 0)
    end
    Window.free = n
    free:SetText(L["%d free"]:format(n))
end

-- Redraw every slot (only while the window shows; otherwise later).
function Window.Refresh()
    if not win or not win:IsShown() then
        dirty = true
        return
    end
    dirty = false
    eachButton(function(b) Item.Update(b, query) end)
    Window.UpdateFooter()
end

-- Redraw one slot (a lock changed).
function Window.UpdateSlot(bag, slot)
    local list = buttons[bag]
    local b = list and slot and slot <= (sizes[bag] or 0) and list[slot]
    if b and win and win:IsShown() then Item.Update(b, query) end
end

function Window.UpdateCooldowns()
    if win and win:IsShown() then eachButton(Item.UpdateCooldown) end
end

-- Dim every slot whose item name doesn't contain the text (any case).
-- Returns how many match.
function Window.Search(text)
    query = (text or ""):lower()
    local n = 0
    eachButton(function(b)
        if Item.UpdateSearch(b, query) and Item.parts[b].hasItem then n = n + 1 end
    end)
    return n
end

function Window.SetSearch(text)
    if not win then build() end -- (tests)
    search:SetText(text or "")
    return Window.Search(text)
end

function Window.Button(bag, slot)
    return buttons[bag] and buttons[bag][slot]
end

function Window.IsShown() return win ~= nil and win:IsShown() end

function Window.SetShown(on)
    if on then
        -- Laid out on first use, and again when a bag changed size.
        if not laidOut or Window.SizesChanged() then Window.Layout() end
        win:Show()
    elseif win then
        win:Hide()
    end
end

function Window.Toggle() Window.SetShown(not Window.IsShown()) end

function Window.ShowSell(on)
    if sell then sell:SetShown(on) end
end

function Window.Restyle()
    eachButton(Item.Style)
    if win and win:IsShown() then Window.Refresh() end
end

function Window.IsDirty() return dirty end
function Window.IsLaidOut() return laidOut end
function Window.Frame() return win end
function Window.Grid() return grid end
function Window.BagFrame(bag) return bagFrames[bag] end
