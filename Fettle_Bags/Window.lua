-- Fettle_Bags: the windows. ns.NewWindow makes one kit window (Fettle/Kit.lua)
-- with a search box, a Sort button, one grid of slots for its bags, and a
-- footer. The bag window (ns.Window, below) shows your money, the free
-- slots and, at a merchant, "Sell junk"; the bank window (Bank.lua) shows
-- one bank tab at a time. Each is dragged where you want it and stays
-- there (saved like Huddle's window, not in Edit Mode: a bag window is
-- opened and moved often, by hand).
--
-- A window itself is a plain frame and is made whenever it is first
-- needed, in combat too. Laying out the slots (making the item buttons,
-- anchoring them, showing or hiding them) happens out of combat only, and
-- only once that window is in use: a bag that changes size in combat (or a
-- window first opened in combat) is laid out when combat ends. Drawing the
-- items (icons, counts, borders, search) works any time. With categories
-- on (the bag window only), the slots are placed under headings by what
-- they hold; each redraw works out the groups from the item data it has
-- just read, and items that changed group are placed again, out of combat
-- only.

local _, ns = ...
local host = ns.host
local L = host.L
local Kit = host:Kit()
local Item = ns.Item

local PAD = 10

-- Money as gold, silver and copper ("12g 5s 30c"), in plain text.
function ns.Money(copper)
    copper = math.floor(tonumber(copper) or 0)
    local g, s, c = math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100
    if g > 0 then return ("%dg %ds %dc"):format(g, s, c) end
    if s > 0 then return ("%ds %dc"):format(s, c) end
    return ("%dc"):format(c)
end

local function moneyText(copper)
    if GetCoinTextureString then return GetCoinTextureString(copper) end
    return ns.Money(copper)
end

-- The rows that hold text grow with the text size (Kit.px, roadmap 2.20):
-- the title bar, the search row, the footer and a category heading.
local function rowHeights()
    return Kit.px(28) + 2, Kit.px(22) + 8, Kit.px(24) + 6
end
local function headingHeight() return Kit.px(18) + 4 end

-- o: what makes this window its own:
--   key            for the combat queue ("layout", "bankLayout")
--   name, title    global frame name and title
--   pointKey       the setting its dragged position is saved in
--   defaultPoint(win)  where it opens when never dragged
--   bags()         the bag IDs it shows now, in order, and rowStart(bag)
--                  (true: that bag starts a row of its own)
--   columns()      slots per row
--   categories()   true: group the slots under headings (bag window)
--   money          show your money in the footer
--   sort()         the Sort button's click; canSort(): whether it shows
--   anchorExtra(win, y, width)  place a row of its own under the search
--                  row (the bank's tabs); returns its height
--   minWidth, onBuild(win), onShow(), onHide(), onFooter()
--   passive        bag events are followed only while it shows (the bank:
--                  its bags can only be read at a banker)
--   deposit        its slots get a right-click catcher for the bank
--                  (Deposit.lua; the bag window)
-- The anchor points a saved position may name (R2.5).
local POINTS = {
    CENTER = true, TOP = true, BOTTOM = true, LEFT = true, RIGHT = true,
    TOPLEFT = true, TOPRIGHT = true, BOTTOMLEFT = true, BOTTOMRIGHT = true,
}
local function finite(v)
    return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end

-- A saved position that isn't one (hand-edited, damaged) is passed over
-- for the window's default place, so it always has an anchor.
local function validPoint(p)
    return type(p) == "table" and POINTS[p[1]] == true and (p[2] == nil or POINTS[p[2]] == true)
        and finite(p[3]) and finite(p[4])
end

function ns.NewWindow(o)
    local W = {}
    local win, grid, search, hint, money, free, sortButton
    local bagFrames = {}  -- [bag] = parent frame with SetID(bag)
    local buttons = {}    -- [bag] = { [slot] = button }
    local sizes = {}      -- [bag] = slots laid out
    local headings = {}   -- category headings (font strings), reused
    local query = ""      -- search text, lower case
    local dirty = true    -- something changed while the window was closed
    local laidOut = false -- the slots were laid out at least once
    local groupSig        -- the groups at the last layout (nil: categories off)
    local extraH = 0      -- height of the window's own row (anchorExtra)
    local stale = false   -- laid out again on the next open (settings, views)

    local function db() return host:GetDB() end

    -- Put the search box, the Sort button, the window's own row and the
    -- grid under a title bar of today's height.
    local function anchorRows()
        local top, searchH = rowHeights()
        local sorting = sortButton and sortButton:IsShown()
        search:ClearAllPoints()
        search:SetPoint("TOPLEFT", PAD, -(top + 4))
        search:SetPoint("TOPRIGHT", sorting and -(PAD + (sortButton:GetWidth() or 40) + 6) or -PAD, -(top + 4))
        if sortButton then
            sortButton:ClearAllPoints()
            sortButton:SetPoint("TOPRIGHT", -PAD, -(top + 3))
        end
        grid:ClearAllPoints()
        grid:SetPoint("TOPLEFT", PAD, -(top + searchH + extraH + 4))
    end

    local function place()
        win:ClearAllPoints()
        local p = db()[o.pointKey]
        if validPoint(p) then
            local saved = tonumber(p[5])
            if not saved or saved < 0.5 or saved > 2 then saved = 1 end -- (hand-edited)
            local k = saved / (win:GetScale() or 1)
            win:SetPoint(p[1], UIParent, p[2] or p[1], p[3] * k, p[4] * k)
        else
            o.defaultPoint(win)
        end
    end

    function W.ResetPosition()
        db()[o.pointKey] = nil
        if win then place() end
    end

    local function showSort()
        if not sortButton then return end
        local can = o.canSort == nil or o.canSort()
        sortButton:SetShown(can and true or false)
        anchorRows()
    end

    local function build()
        win = Kit.Window(o.name, o.title, 400, 300)
        win:SetFrameStrata("HIGH")
        win:SetScript("OnDragStop", function(self)
            self:StopMovingOrSizing()
            local point, _, relPoint, x, y = self:GetPoint(1)
            -- With the scale: offsets are in the window's own scaled units.
            db()[o.pointKey] = { point, relPoint, x, y, self:GetScale() }
        end)
        search = Kit.textBox(win, 200, false, true)
        hint = Kit.text(search, "body", 12, Kit.DIM)
        hint:SetPoint("LEFT", 6, 0)
        hint:SetText(L["Search"])
        search:SetScript("OnTextChanged", function(self)
            local text = self:GetText() or ""
            hint:SetShown(text == "" and not self:HasFocus())
            W.Search(text)
        end)
        search:SetScript("OnEditFocusGained", function() hint:Hide() end)
        search:SetScript("OnEditFocusLost", function(self) hint:SetShown((self:GetText() or "") == "") end)
        search:SetScript("OnEscapePressed", function(self)
            self:SetText("")
            self:ClearFocus()
        end)
        if o.sort then
            sortButton = Kit.button(win, L["Sort"], function() o.sort() end)
            sortButton:SetTip(o.sortTip)
        end
        grid = CreateFrame("Frame", nil, win)
        if o.money then
            money = Kit.text(win, "mono", 12, Kit.INK)
            money:SetPoint("BOTTOMLEFT", PAD, 10)
        end
        free = Kit.text(win, "body", 12, Kit.MUTED)
        if money then free:SetPoint("LEFT", money, "RIGHT", 14, 0) else free:SetPoint("BOTTOMLEFT", PAD, 10) end
        if o.onBuild then o.onBuild(win) end
        showSort()
        win:SetScript("OnShow", function()
            Kit.Refont()
            place()
            showSort()
            W.Refresh()
            if o.onShow then o.onShow() end
        end)
        -- The close button and Esc (UISpecialFrames) both just hide the
        -- window; OnHide does the rest for either.
        win:SetScript("OnHide", function()
            search:ClearFocus()
            if o.onHide then o.onHide() end
        end)
    end

    local function heading(n)
        local fs = headings[n]
        if not fs then
            fs = Kit.text(grid, "bodyBold", 12, Kit.MUTED)
            headings[n] = fs
        end
        return fs
    end

    local function categoriesOn() return o.categories ~= nil and o.categories() and true or false end

    -- Lay the slots out: as many as each bag has, row by row (a bag marked
    -- rowStart on a row of its own), or under category headings. Out of
    -- combat only: in combat it waits.
    function W.Layout()
        if not win then build() end -- a plain frame: fine in combat
        if InCombatLockdown() then
            host:RunOutOfCombat(W.Layout, o.key)
            W.Refresh() -- the slots there are still drawn now
            return false
        end
        laidOut, stale = true, false
        local s = db()
        local cols = math.max(1, math.floor(tonumber(o.columns()) or 10))
        local size = math.max(16, tonumber(s.size) or 37)
        local gap = math.max(0, tonumber(s.spacing) or 4)
        local step = size + gap
        local cats = categoriesOn()
        local ids, rowStart = o.bags()
        W.ShowViewBags()
        local i, placed = 0, {}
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
            if not cats and rowStart and rowStart(bag) and n > 0 and i % cols ~= 0 then i = i + cols - i % cols end
            local list = buttons[bag]
            for slot = 1, n do
                local b = list[slot]
                if not b then
                    b = Item.New(parent, o.deposit)
                    list[slot] = b
                end
                Item.Place(b, bag, slot)
                b:ClearAllPoints()
                b:SetSize(size, size)
                if cats then
                    placed[#placed + 1] = b
                else
                    b:SetPoint("TOPLEFT", parent, "TOPLEFT", (i % cols) * step, -math.floor(i / cols) * step)
                end
                b:Show()
                i = i + 1
            end
            for slot = n + 1, #list do list[slot]:Hide() end
            sizes[bag] = n
        end
        local gh
        if cats then
            local groups, sig = {}, {}
            for k, b in ipairs(placed) do
                local p = Item.parts[b]
                local key = ns.Category.FromInfo(C_Container.GetContainerItemInfo(p.bag, p.slot), p.bag, p.slot)
                groups[key] = groups[key] or {}
                table.insert(groups[key], b)
                sig[k] = key
            end
            groupSig = table.concat(sig, ",")
            local y, h = 0, 0
            for _, c in ipairs(ns.Category.ORDER) do
                local list = groups[c.key]
                if list then
                    h = h + 1
                    local fs = heading(h)
                    fs:SetText(c.text)
                    fs:ClearAllPoints()
                    fs:SetPoint("TOPLEFT", grid, "TOPLEFT", 0, -(y + 2))
                    fs:Show()
                    y = y + headingHeight()
                    for k, b in ipairs(list) do
                        local n = k - 1
                        b:SetPoint("TOPLEFT", b:GetParent(), "TOPLEFT", (n % cols) * step, -(y + math.floor(n / cols) * step))
                    end
                    y = y + math.ceil(#list / cols) * step
                end
            end
            for k = h + 1, #headings do headings[k]:Hide() end
            gh = math.max(size, y - gap)
        else
            groupSig = nil
            for _, fs in ipairs(headings) do fs:Hide() end
            local rows = math.max(1, math.ceil(i / cols))
            gh = rows * size + (rows - 1) * gap
        end
        local gw = cols * size + (cols - 1) * gap
        local width = math.max(gw + PAD * 2, o.minWidth or 240)
        -- A window's own note in an empty grid (the bank with no tabs)
        -- sets a least height, at any text size.
        if o.minGridHeight then gh = math.max(gh, o.minGridHeight(width - PAD * 2) or 0) end
        grid:SetSize(gw, gh)
        local top, searchH, footH = rowHeights()
        extraH = o.anchorExtra and o.anchorExtra(win, top + searchH + 4, width - PAD * 2) or 0
        anchorRows()
        win:SetSize(width, top + searchH + extraH + 4 + gh + 8 + footH)
        W.slots = i
        W.Refresh()
        return true
    end

    -- Has any bag changed size since the last layout?
    function W.SizesChanged()
        for _, bag in ipairs((o.bags())) do
            if (tonumber(C_Container.GetContainerNumSlots(bag)) or 0) ~= (sizes[bag] or -1) then return true end
        end
        return false
    end

    -- Show the parents of the bags in view and hide the rest (the bank's
    -- other tabs keep their buttons, hidden with their parent). Plain
    -- frames: fine in combat, so a tab picked in combat shows at once with
    -- whatever buttons it already has.
    function W.ShowViewBags()
        local inView = {}
        for _, bag in ipairs((o.bags())) do inView[bag] = true end
        for bag, parent in pairs(bagFrames) do parent:SetShown(inView[bag] == true) end
    end

    -- Categories switched on or off since the last layout?
    local function categoriesSwitched() return categoriesOn() ~= (groupSig ~= nil) end

    local function eachButton(fn)
        for _, bag in ipairs((o.bags())) do
            local list = buttons[bag]
            if list then
                for slot = 1, sizes[bag] or 0 do fn(list[slot]) end
            end
        end
    end
    W.EachButton = eachButton

    function W.UpdateFooter()
        if not win then return end
        if money then money:SetText(moneyText(GetMoney and GetMoney() or 0)) end
        local n = 0
        for _, bag in ipairs((o.bags())) do
            n = n + (tonumber(ns.plain((C_Container.GetContainerNumFreeSlots(bag)))) or 0)
        end
        W.free = n
        free:SetText(L["%d free"]:format(n))
        if o.onFooter then o.onFooter() end
    end

    -- Redraw every slot (only while the window shows; otherwise later).
    function W.Refresh()
        if not win or not win:IsShown() then
            dirty = true
            return
        end
        dirty = false
        local cats = groupSig ~= nil and categoriesOn()
        local sig = cats and {} or nil
        eachButton(function(b)
            Item.Update(b, query)
            -- With categories on, each item's group from the data just read.
            if sig then
                local p = Item.parts[b]
                sig[#sig + 1] = ns.Category.FromInfo(p.info, p.bag, p.slot)
            end
        end)
        W.UpdateFooter()
        -- An item changed group: placed again, out of combat (in combat
        -- the slots stay where they are, drawn, until combat ends).
        if sig and table.concat(sig, ",") ~= groupSig then
            if InCombatLockdown() then host:RunOutOfCombat(W.Layout, o.key) else W.Layout() end
        end
    end

    -- Redraw one slot (a lock changed).
    function W.UpdateSlot(bag, slot)
        local list = buttons[bag]
        local b = list and slot and slot <= (sizes[bag] or 0) and list[slot]
        if b and win and win:IsShown() and bagFrames[bag]:IsShown() then Item.Update(b, query) end
    end

    function W.UpdateCooldowns()
        if win and win:IsShown() then eachButton(Item.UpdateCooldown) end
    end

    -- Dim every slot whose item name doesn't contain the text (any case).
    -- Returns how many match.
    function W.Search(text)
        query = (text or ""):lower()
        local n = 0
        eachButton(function(b)
            if Item.UpdateSearch(b, query) and Item.parts[b].hasItem then n = n + 1 end
        end)
        return n
    end

    function W.SetSearch(text)
        if not win then build() end -- (tests)
        search:SetText(text or "")
        return W.Search(text)
    end

    function W.Button(bag, slot)
        return buttons[bag] and buttons[bag][slot]
    end

    function W.IsShown() return win ~= nil and win:IsShown() end

    function W.SetShown(on)
        if on then
            -- Laid out on first use, and again when a bag changed size or
            -- categories were switched (an item that changed group is
            -- placed again by the redraw on show).
            if not laidOut or stale or categoriesSwitched() or W.SizesChanged() then W.Layout() end
            win:Show()
        elseif win then
            win:Hide()
        end
    end

    function W.Toggle() W.SetShown(not W.IsShown()) end

    -- A bag event: lay out again when a bag changed size; else redraw (now
    -- if shown, otherwise on the next open), which places again an item
    -- that changed group.
    function W.OnBagsChanged()
        if not laidOut then return end -- not in use yet: laid out when first opened
        if o.passive and not W.IsShown() then
            dirty = true
            return
        end
        if W.SizesChanged() then W.Layout() else W.Refresh() end
    end

    function W.Restyle()
        for _, list in pairs(buttons) do
            for _, b in pairs(list) do Item.Style(b) end
        end
        if win and win:IsShown() then W.Refresh() end
    end

    -- The category headings shown now, top to bottom (tests and the page).
    function W.Headings()
        local out = {}
        for _, fs in ipairs(headings) do
            if fs:IsShown() then out[#out + 1] = fs.text or fs:GetText() end
        end
        return out
    end

    function W.MarkStale() stale = true end
    function W.IsDirty() return dirty end
    function W.IsLaidOut() return laidOut end
    function W.Frame() return win end
    function W.Grid() return grid end
    function W.BagFrame(bag) return bagFrames[bag] end
    function W.SortButton() return sortButton end
    W.Build = function() if not win then build() end return win end
    return W
end

---------------------------------------------------------------------------
-- The bag window
---------------------------------------------------------------------------

local sell
local function db() return host:GetDB() end

local Window
Window = ns.NewWindow({
    key = "layout",
    name = "FettleBagsWindow",
    title = L["Bags"],
    pointKey = "point",
    defaultPoint = function(win)
        if db().hideGame then
            win:SetPoint("BOTTOMRIGHT", UIParent, "BOTTOMRIGHT", -60, 110)
        else
            -- Both windows show: leave the bottom right, where the game's
            -- bags open, to them.
            win:SetPoint("BOTTOMRIGHT", UIParent, "BOTTOMRIGHT", -Window.BESIDE_GAME, 110)
        end
    end,
    bags = function()
        local ids, reagent = ns.BagIDs()
        return ids, function(bag) return bag == reagent end
    end,
    columns = function() return db().columns end,
    categories = function() return db().categories end,
    money = true,
    deposit = true,
    sort = function() ns.Sort.Bags() end,
    canSort = function() return ns.Sort.CanSortBags() end,
    sortTip = L["Sorts the items in your bags, as the game's own clean-up button does. Not in combat."],
    onBuild = function(win)
        sell = Kit.button(win, L["Sell junk"], function() ns.Junk.Sell(false) end)
        sell:SetPoint("BOTTOMRIGHT", -PAD, 6)
        sell:SetTip(L["Sells every grey item in your bags to this merchant."])
        sell:Hide()
    end,
    onShow = function()
        sell:SetShown(ns.Junk.merchantOpen == true)
        ns.Deposit.Resync() -- (catchers follow the modifier keys now)
    end,
    onHide = function()
        ns.Hide.CloseHidden()
        -- As the game does when its bags close: items are no longer new.
        if C_NewItems and C_NewItems.ClearAll then C_NewItems.ClearAll() end
    end,
})
ns.Window = Window

-- (Kept for Junk.lua and the tests.)
Window.Money = ns.Money

-- How far left Fettle's window starts when the game's bags show too.
Window.BESIDE_GAME = 480

function Window.ShowSell(on)
    if sell then sell:SetShown(on) end
end
