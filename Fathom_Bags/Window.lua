-- Fathom_Bags: the windows. ns.NewWindow makes one kit window (Fathom/Kit.lua)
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
--
-- A bag event redraws only the bags it named (R3.10): BAG_UPDATE marks its
-- bag (W.MarkBag), and W.OnBagsChanged, run once per frame (Bags.lua),
-- redraws the marked bags in view and then, with categories on, lays the
-- window out at most once for all of them, from the groups just read (no
-- second redraw). A window that shows one view of its bags at a time (the
-- bank's tabs, o.shared) keeps one set of buttons by position, moved under
-- the bag in view when it is laid out (out of combat), not one set per bag.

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
ns.MoneyText = moneyText -- (the All characters window, InvWindow.lua)

-- The colour a character's name is drawn in: its class colour when the
-- class colours setting is on and the class is known, else the text colour.
-- Returns r, g, b (the All characters window and the gold tooltip).
function ns.ClassRGB(class)
    local c = host:Theme().useClassColours and type(class) == "string" and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
    if type(c) == "table" and c.r then return c.r, c.g, c.b end
    return Kit.color(Kit.INK)
end

-- The tooltip on the bag window's gold: the gold of every character, in
-- groups of realm and faction, each with its total, then the total over
-- all. One group: just the characters. Reads the store, never writes it.
-- Your own character comes from the game when the store has no entry for it
-- (a newer store file, a first login in combat).
function ns.GoldTooltip(tip)
    local Store = ns.InvStore
    local chars, me = Store.Chars(), Store.CurrentGUID()
    local id = Store.Identity()
    local live = Store.LiveMoney()
    local mineKey = Store.CurrentRealmKey()
    -- No GUID to read: you are the one stored entry with your name (and, on
    -- a client with realm names, your realm, when both are known). With the
    -- surname unreadable, a stored "First Surname" counts as your name too,
    -- the rule the snapshot keeps names by. Two or more match: not guessed,
    -- the stored entries only. None: you come from the game's own identity.
    local ambiguous = false
    if not me and id then
        local found, n = nil, 0
        local prefix = id.surnameUnreadable and (id.name .. " ")
        for guid, c in pairs(chars) do
            local sameName = c.name == id.name
                or (prefix and c.name:sub(1, #prefix) == prefix)
            if sameName and (Store.SurnameClient() or not id.realm or not c.realm or c.realm == id.realm) then
                found, n = guid, n + 1
            end
        end
        if n == 1 then
            me = found
            mineKey = Store.RealmKey(me, chars[me])
        elseif n > 1 then
            ambiguous = true
        else
            mineKey = Store.RealmKey(nil, id)
        end
    end
    local mine = me and chars[me]
    -- Your own faction, decided once: the stored one, else the game's.
    local myFaction = (mine and mine.faction) or (id and id.faction)
    local groups, list, all = {}, {}, 0
    local function add(guid, c, gold)
        if type(gold) ~= "number" then return end
        gold = math.floor(gold)
        local realmKey = Store.RealmKey(guid, c)
        local faction = c.faction
        if guid == me then faction = myFaction end
        local key = realmKey .. "|" .. (faction or "")
        local g = groups[key]
        if not g then
            g = { key = key, realmKey = realmKey, faction = faction, gold = 0, chars = {} }
            groups[key] = g
            list[#list + 1] = g
        end
        -- One label per group, whatever order the characters come in: the
        -- higher rank wins (readable name, bare realm, stand-in), then the
        -- smaller text.
        local label, _, rank = Store.RealmLabel(guid, c, mineKey)
        if not g.label or rank > g.rank
            or (rank == g.rank and (label:lower() < g.label:lower()
                or (label:lower() == g.label:lower() and label < g.label))) then
            g.label, g.rank = label, rank
        end
        g.gold = g.gold + gold
        g.chars[#g.chars + 1] = { name = c.name or "", class = c.class, gold = gold }
        all = all + gold
    end
    for guid, c in pairs(chars) do
        add(guid, c, guid == me and type(live) == "number" and live or c.money)
    end
    if not mine and id and not ambiguous then add(me, id, live) end
    local first = mineKey and (mineKey .. "|" .. (myFaction or "")) or nil
    table.sort(list, function(a, b)
        if first and (a.key == first) ~= (b.key == first) then return a.key == first end
        local ma, mb = a.realmKey == mineKey, b.realmKey == mineKey
        if ma ~= mb then return ma end
        local na, nb = a.label:lower(), b.label:lower()
        if na ~= nb then return na < nb end
        if a.realmKey ~= b.realmKey then return a.realmKey < b.realmKey end
        return (a.faction or "") < (b.faction or "")
    end)
    local onlyHere = true
    for _, g in ipairs(list) do
        if g.realmKey ~= mineKey then onlyHere = false end
    end
    local function heading(g)
        local f = Store.FactionName(g.faction)
        if onlyHere then return f or L["This realm"] end
        if not f then return g.label end
        return L["%s, %s"]:format(g.label, f)
    end
    -- Title and amounts in the text colour (Kit.INK), group headings and
    -- the total's label in the muted one (Kit.MUTED), as the item count
    -- tooltip does.
    local tr, tg, tb = Kit.color(Kit.INK)
    local mr, mg, mb = Kit.color(Kit.MUTED)
    tip:SetText(L["Gold on all characters"], tr, tg, tb, 1, true)
    local indent = #list > 1 and "  " or ""
    for _, g in ipairs(list) do
        if #list > 1 then
            tip:AddDoubleLine(heading(g), moneyText(g.gold), mr, mg, mb, tr, tg, tb)
        end
        table.sort(g.chars, function(a, b)
            if a.gold ~= b.gold then return a.gold > b.gold end
            local la, lb = a.name:lower(), b.name:lower()
            if la ~= lb then return la < lb end
            if a.name ~= b.name then return a.name < b.name end
            return tostring(a.class) < tostring(b.class)
        end)
        for _, c in ipairs(g.chars) do
            local cr, cg, cb = ns.ClassRGB(c.class)
            tip:AddDoubleLine(indent .. c.name, moneyText(c.gold), cr, cg, cb, tr, tg, tb)
        end
    end
    tip:AddDoubleLine(L["Total"], moneyText(all), mr, mg, mb, tr, tg, tb)
end

-- The rows that hold text grow with the text size (Kit.px, roadmap 2.20):
-- the title bar, the search row, the footer and a category heading.
local function rowHeights()
    return Kit.px(28) + 2, Kit.px(22) + 8, Kit.px(24) + 6
end
local function headingHeight() return Kit.px(18) + 4 end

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

-- A window's saved position, kept in the settings under `key` as
-- { point, relPoint, x, y, scale } (the bag, bank and All characters
-- windows; InvWindow.lua uses these too).
-- Put win where it was left, else where defaultPoint(win) says.
function ns.PlaceSavedPoint(win, key, defaultPoint)
    win:ClearAllPoints()
    local p = host:GetDB()[key]
    if validPoint(p) then
        local saved = tonumber(p[5])
        if not saved or saved < 0.5 or saved > 2 then saved = 1 end -- (hand-edited)
        local k = saved / (win:GetScale() or 1)
        win:SetPoint(p[1], UIParent, p[2] or p[1], p[3] * k, p[4] * k)
    else
        defaultPoint(win)
    end
end

-- Keep where win was dragged to. With the scale: offsets are in the
-- window's own scaled units.
function ns.SaveDraggedPoint(win, key)
    local point, _, relPoint, x, y = win:GetPoint(1)
    host:GetDB()[key] = { point, relPoint, x, y, win:GetScale() }
end

function ns.ResetSavedPoint(key) host:GetDB()[key] = nil end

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
--   rowButtons()   buttons of its own for the search row, placed right to
--                  left between the search box and Sort (the bag window's
--                  bag slots icon, then its All characters icon); nil for
--                  none
--   anchorExtra(win, y, width, size)  place a row of its own under the
--                  search row (the bank's tabs, the bag slots; size: the
--                  grid's slot size); returns its height
--   minWidth, onBuild(win), onShow(), onHide(), onFooter()
--   passive        bag events are followed only while it shows (the bank:
--                  its bags can only be read at a banker)
--   deposit        its slots get a right-click catcher for the bank
--                  (Deposit.lua; the bag window)
--   shared         one set of buttons for every view (the bank's tabs):
--                  button k is the k-th slot of whatever is in view
function ns.NewWindow(o)
    local W = {}
    local win, grid, search, hint, money, free, sortButton
    local bagFrames = {}  -- [bag] = parent frame with SetID(bag)
    local buttons = {}    -- [bag] = { [slot] = button } (shared: the bags in view only)
    local sizes = {}      -- [bag] = slots laid out
    local all = {}        -- every button this window made
    local pool = o.shared and {} or nil -- shared: [k] = the button of the k-th slot in view
    local marked = {}     -- [bag] = true: redrawn by the next W.OnBagsChanged
    local allMarked = false -- every bag in view is redrawn (an event that names none)
    local newCheck = false  -- BAG_NEW_ITEMS_UPDATED: the bags whose new items changed are redrawn
    local headings = {}   -- category headings (font strings), reused
    local query = ""      -- search text, lower case
    local dirty = true    -- something changed while the window was closed
    local laidOut = false -- the slots were laid out at least once
    local catsLaidOut = false -- the last layout put the slots under headings
    local extraH = 0      -- height of the window's own row (anchorExtra)
    local stale = false   -- laid out again on the next open (settings, views)

    local function db() return host:GetDB() end

    -- Put the search box, the window's row buttons (o.rowButtons), the Sort
    -- button and the grid under a title bar of today's height.
    local function anchorRows()
        local top, searchH = rowHeights()
        local sorting = sortButton and sortButton:IsShown()
        local right = sorting and -(PAD + (sortButton:GetWidth() or 40) + 6) or -PAD
        for _, extra in ipairs(o.rowButtons and o.rowButtons() or {}) do
            extra:ClearAllPoints()
            extra:SetPoint("TOPRIGHT", right, -(top + 3))
            right = right - ((extra:GetWidth() or 24) + 6)
        end
        search:ClearAllPoints()
        search:SetPoint("TOPLEFT", PAD, -(top + 4))
        search:SetPoint("TOPRIGHT", right, -(top + 4))
        if sortButton then
            sortButton:ClearAllPoints()
            sortButton:SetPoint("TOPRIGHT", -PAD, -(top + 3))
        end
        grid:ClearAllPoints()
        grid:SetPoint("TOPLEFT", PAD, -(top + searchH + extraH + 4))
    end

    local function place() ns.PlaceSavedPoint(win, o.pointKey, o.defaultPoint) end

    function W.ResetPosition()
        ns.ResetSavedPoint(o.pointKey)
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
            ns.SaveDraggedPoint(self, o.pointKey)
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
            -- Text can't take the mouse: a frame over it shows the gold tooltip.
            local hover = CreateFrame("Frame", nil, win)
            hover:SetAllPoints(money)
            hover:EnableMouse(true)
            -- A drag that starts on the gold moves the window, as anywhere
            -- else on it (the window's own handlers, Kit.Window and build).
            hover:RegisterForDrag("LeftButton")
            hover:SetScript("OnDragStart", function()
                local f = win:GetScript("OnDragStart")
                if f then f(win) end
            end)
            hover:SetScript("OnDragStop", function()
                local f = win:GetScript("OnDragStop")
                if f then f(win) end
            end)
            hover:SetScript("OnEnter", function(self)
                GameTooltip:SetOwner(self, "ANCHOR_TOP")
                ns.GoldTooltip(GameTooltip)
                GameTooltip:Show()
            end)
            hover:SetScript("OnLeave", function() GameTooltip:Hide() end)
            W.goldHover = hover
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

    -- Draw one slot. With categories (cats), also its group from the data
    -- just read; returns true when that differs from where it is placed.
    local Category = ns.Category
    local function draw(b, cats)
        Item.Update(b, query)
        if not cats then return false end
        local p = Item.parts[b]
        local key = Category.FromInfo(p.info, p.bag, p.slot, p.new)
        if key == p.cat then return false end
        p.cat = key
        return true
    end

    local function clearMarks()
        for bag in pairs(marked) do marked[bag] = nil end
        allMarked, newCheck = false, false
    end

    -- Lay the slots out: as many as each bag has, row by row (a bag marked
    -- rowStart on a row of its own), or under category headings. Out of
    -- combat only: in combat it waits. drawn: a redraw has just drawn
    -- every slot and read its group, so neither is done again here.
    function W.Layout(drawn)
        if not win then build() end -- a plain frame: fine in combat
        if InCombatLockdown() then
            host:RunOutOfCombat(W.Layout, o.key)
            W.Refresh() -- the slots there are still drawn now
            return false
        end
        laidOut, stale = true, false
        drawn = drawn == true
        local s = db()
        local cols = math.max(1, math.floor(tonumber(o.columns()) or 10))
        local size = math.max(16, tonumber(s.size) or 37)
        local gap = math.max(0, tonumber(s.spacing) or 4)
        local step = size + gap
        local cats = categoriesOn()
        local ids, rowStart = o.bags()
        W.ShowViewBags()
        if pool then
            -- The shared buttons belong to the bags in view only: the
            -- other bags' lists are emptied (their buttons move below).
            for bag, list in pairs(buttons) do
                if not W.InView(bag) then
                    for slot in pairs(list) do list[slot] = nil end
                    sizes[bag] = nil
                end
            end
        end
        local i, pos, placed = 0, 0, {}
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
                pos = pos + 1
                local b = list[slot]
                if pool then
                    -- The shared button for this position, moved under
                    -- this bag's parent (Fathom's own frames, out of
                    -- combat).
                    b = pool[pos]
                    if not b then
                        b = Item.New(parent, o.deposit)
                        pool[pos] = b
                        all[#all + 1] = b
                    elseif b:GetParent() ~= parent then
                        b:SetParent(parent)
                    end
                    list[slot] = b
                elseif not b then
                    b = Item.New(parent, o.deposit)
                    list[slot] = b
                    all[#all + 1] = b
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
            if pool then
                for slot = n + 1, #list do list[slot] = nil end
            else
                for slot = n + 1, #list do list[slot]:Hide() end
            end
            sizes[bag] = n
        end
        if pool then
            for j = pos + 1, #pool do pool[j]:Hide() end
        end
        local shown = win:IsShown()
        local gh
        if cats then
            -- Each slot's group: as just drawn (drawn); else drawn now while
            -- the window shows (so no second pass at the end), or read while
            -- it is closed (drawn on the next open). A slot with no group
            -- yet (never placed under headings) is read even when drawn.
            local groups = {}
            for _, b in ipairs(placed) do
                local p = Item.parts[b]
                if not drawn or p.cat == nil then
                    if shown then
                        draw(b, true)
                    else
                        p.cat = Category.Of(p.bag, p.slot)
                    end
                end
                local key = p.cat
                groups[key] = groups[key] or {}
                table.insert(groups[key], b)
            end
            catsLaidOut = true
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
            catsLaidOut = false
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
        extraH = o.anchorExtra and o.anchorExtra(win, top + searchH + 4, width - PAD * 2, size) or 0
        anchorRows()
        win:SetSize(width, top + searchH + extraH + 4 + gh + 8 + footH)
        W.slots = i
        if drawn then
            return true -- (the redraw that asked updates the footer)
        elseif cats and shown then
            -- Every slot was drawn above.
            clearMarks()
            dirty = false
            W.UpdateFooter()
        else
            W.Refresh()
        end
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
        for bag, parent in pairs(bagFrames) do parent:SetShown(W.InView(bag)) end
    end

    -- Is this bag one the window shows now? (A short list, kept by each
    -- window's o.bags: no table made.)
    function W.InView(bag)
        for _, id in ipairs((o.bags())) do
            if id == bag then return true end
        end
        return false
    end

    -- Categories switched on or off since the last layout?
    local function categoriesSwitched() return categoriesOn() ~= catsLaidOut end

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

    -- An item changed group: placed again, once, out of combat (in combat
    -- the slots stay where they are, drawn, until combat ends).
    local function placeAgain()
        if InCombatLockdown() then host:RunOutOfCombat(W.Layout, o.key) else W.Layout(true) end
    end

    -- Redraw one bag's slots; true when an item changed group.
    local function drawBag(bag, cats)
        local list, moved = buttons[bag], false
        if not list then return false end
        for slot = 1, sizes[bag] or 0 do
            if draw(list[slot], cats) then moved = true end
        end
        return moved
    end

    -- Redraw every slot (only while the window shows; otherwise later).
    function W.Refresh()
        if not win or not win:IsShown() then
            dirty = true
            return
        end
        dirty = false
        clearMarks()
        local cats, moved = catsLaidOut and categoriesOn(), false
        for _, bag in ipairs((o.bags())) do
            if drawBag(bag, cats) then moved = true end
        end
        W.UpdateFooter()
        if moved then placeAgain() end
    end

    -- BAG_UPDATE named this bag (nil: none named, so every bag): redrawn
    -- by the next W.OnBagsChanged. Closed: every bag on the next open.
    function W.MarkBag(bag)
        if not (win and win:IsShown()) then dirty = true end
        if type(bag) == "number" then marked[bag] = true else allMarked = true end
    end
    -- An event that names no bag: every bag in view is redrawn.
    function W.MarkAll()
        if not (win and win:IsShown()) then dirty = true end
        allMarked = true
    end
    -- New items changed (BAG_NEW_ITEMS_UPDATED, which names no bag): only
    -- the bags with a slot whose new-item flag differs from its last draw
    -- are redrawn.
    function W.MarkNew() newCheck = true end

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

    -- After bag events (once per frame, Bags.lua; the bank's throttle): lay
    -- out again when a bag changed size; else redraw the marked bags (now
    -- if shown; closed, every bag on the next open) and, with categories,
    -- place the slots again once if an item changed group.
    function W.OnBagsChanged()
        if not laidOut then -- not in use yet: laid out when first opened
            clearMarks()
            return
        end
        local shown = W.IsShown()
        if o.passive and not shown then
            clearMarks()
            dirty = true
            return
        end
        if W.SizesChanged() then
            clearMarks()
            W.Layout()
            return
        end
        if not shown then
            clearMarks()
            dirty = true
            return
        end
        if allMarked then
            W.Refresh()
            return
        end
        local cats, moved, any = catsLaidOut and categoriesOn(), false, false
        for _, bag in ipairs((o.bags())) do
            local redraw = marked[bag]
            local list = buttons[bag]
            if not redraw and newCheck and list then
                for slot = 1, sizes[bag] or 0 do
                    if Item.NewChanged(list[slot]) then
                        redraw = true
                        break
                    end
                end
            end
            if redraw then
                any = true
                if drawBag(bag, cats) then moved = true end
            end
        end
        clearMarks()
        if any then W.UpdateFooter() end
        if moved then placeAgain() end
    end

    function W.Restyle()
        for _, b in ipairs(all) do Item.Style(b) end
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
local bagIDs, isReagent -- the bag window's bags, read once (below)
local function db() return host:GetDB() end

-- The bag slots: a row under the search box with the backpack and each
-- equipped bag (the reagent bag too where the client has one), shown and
-- hidden by a bag icon in the search row, left of Sort, so a bag can be
-- swapped as on the game's bag bar. Shown or not is kept for the session only (no setting).
-- Each slot is a plain button of Fathom's own (not the game's bag button,
-- whose fields Fathom may not write): a click or a drop with an item on
-- the cursor puts it there (PutItemInBag, PutItemInBackpack), a click or
-- a drag with none picks the bag up (PickupBagFromSlot). None of these is
-- protected. Showing or hiding the row lays the window out again, so in
-- combat that waits until combat ends (W.Layout); the slots themselves
-- work in combat.
local BACKPACK_ICON = "Interface\\Buttons\\Button-Backpack-Up"
-- The All characters icon (InvWindow.lua), left of the bag slots icon; the
-- second where this client has no first.
local CHARS_ICON = "Interface\\Icons\\INV_Misc_GroupNeedMore"
local CHARS_ICON_FALLBACK = "Interface\\Icons\\INV_Misc_Bag_10_Blue"
local slotsWanted = false
local slotRow, slotToggle -- the row (a plain frame) and the search row's icon button
local charsToggle         -- the search row's All characters icon
local slotButtons = {}    -- one per bag, in the window's bag order

local api = ns.api -- C_Container first, then the old global (Setup.lua)

-- The inventory slot a bag is worn in (nil for the backpack).
local function invSlot(bag)
    if bag == 0 then return nil end
    local f = api("ContainerIDToInventoryID")
    if not f then return nil end
    local id = ns.plain(f(bag))
    return type(id) == "number" and id or nil
end

local function cursorHasItem()
    local f = api("CursorHasItem")
    return f ~= nil and f() and true or false
end

-- Put the item on the cursor into this slot, or pick its bag up.
local function slotPut(self)
    if self.bag == 0 then
        local put = api("PutItemInBackpack")
        if put and cursorHasItem() then put() end
        return
    end
    local inv = invSlot(self.bag)
    if not inv then return end
    if cursorHasItem() then
        local put = api("PutItemInBag")
        if put then put(inv) end
    else
        local pickup = api("PickupBagFromSlot")
        if pickup then pickup(inv) end
    end
end

-- A drag with an item on the cursor does nothing.
local function slotPickup(self)
    if cursorHasItem() then return end
    local inv = invSlot(self.bag)
    local f = api("PickupBagFromSlot")
    if inv and f then f(inv) end
end

-- The icon of the bag worn in inventory slot inv, or nil.
local function wornIcon(inv)
    local tex = api("GetInventoryItemTexture")
    if not (inv and tex) then return nil end
    return ns.plain(tex("player", inv)) or nil
end

local function slotEnter(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    local inv = invSlot(self.bag)
    if self.bag == 0 then
        GameTooltip:SetText(L["Backpack"], 1, 1, 1, 1, true)
    elseif wornIcon(inv) then
        GameTooltip:SetInventoryItem("player", inv)
    else
        GameTooltip:SetText(L["Empty bag slot. Drop a bag here to put it on."], 1, 1, 1, 1, true)
    end
    GameTooltip:Show()
end

local function slotLeave() GameTooltip:Hide() end

-- Each slot's icon from the bag worn there (dimmed while picked up).
local function drawSlots()
    local locked = api("IsInventoryItemLocked")
    for _, b in ipairs(slotButtons) do
        local icon, dim = nil, false
        if b.bag == 0 then
            icon = BACKPACK_ICON
        else
            local inv = invSlot(b.bag)
            if inv then
                icon = wornIcon(inv)
                dim = locked and ns.plain(locked(inv)) == true or false
            end
        end
        b.icon:SetTexture(icon)
        b.icon:SetDesaturated(dim)
    end
end

-- A toggle's look: on (the player's choice, so in combat too, while the
-- row waits for combat to end; or the All characters window open) is the
-- icon in colour with an accent border; off is the icon greyed with the
-- control border. Only our own frame's textures; the border's token
-- survives a theme change.
local function paintOne(b, on)
    if not b then return end
    b.icon:SetDesaturated(not on)
    if not b.hover then
        Kit.SetBorder(b.edge, on and Kit.ACCENT or Kit.CONTROL)
    end
end

local function charsOpen() return ns.InvWindow ~= nil and ns.InvWindow.IsShown() end

local function paintToggle()
    paintOne(slotToggle, slotsWanted)
    paintOne(charsToggle, charsOpen())
end

local function toggleEnter(self)
    self.hover = true
    self.bg:SetColorTexture(Kit.color(Kit.LINE2))
    Kit.SetBorder(self.edge, Kit.ACCENT)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:SetText(self.title(), 1, 1, 1, 1, true)
    GameTooltip:AddLine(self.tip, nil, nil, nil, true)
    GameTooltip:Show()
end

local function toggleLeave(self)
    self.hover = false
    self.bg:SetColorTexture(Kit.color(Kit.SURFACE2))
    paintToggle()
    GameTooltip:Hide()
end

-- A square icon in the search row, left of Sort: the same height and top
-- as Sort, so they line up (anchorRows places it). icons: the texture
-- files to try, in order (the first this client has).
local function squareToggle(win, icons, title, tip, onClick)
    local b = CreateFrame("Button", nil, win)
    local size = Kit.px(24)
    b:SetSize(size, size)
    b.bg = Kit.fill(b, "BACKGROUND", Kit.SURFACE2)
    b.bg:SetAllPoints()
    b.edge = Kit.border(b, Kit.CONTROL)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetPoint("TOPLEFT", 3, -3)
    b.icon:SetPoint("BOTTOMRIGHT", -3, 3)
    for _, file in ipairs(icons) do
        -- (SetTexture says false for a file the client doesn't have.)
        if b.icon:SetTexture(file) ~= false and b.icon:GetTexture() ~= nil then break end
    end
    b.title, b.tip = title, tip
    b:SetScript("OnClick", onClick)
    b:SetScript("OnEnter", toggleEnter)
    b:SetScript("OnLeave", toggleLeave)
    return b
end

local function buildToggle(win)
    slotToggle = squareToggle(win, { BACKPACK_ICON },
        function() return slotsWanted and L["Hide bag slots"] or L["Show bag slots"] end,
        L["Shows or hides your bags, so you can swap one: drop a bag on a slot, or drag one off."],
        function() ns.Window.ToggleBagSlots() end) -- (Window: set below)
    charsToggle = squareToggle(win, { CHARS_ICON, CHARS_ICON_FALLBACK },
        function() return L["All characters"] end,
        L["Every character's bags and bank, and your warband bank. Read-only."],
        function() ns.InvWindow.Toggle() end) -- (InvWindow.lua)
    paintToggle()
end

local function buildSlots(win)
    slotRow = CreateFrame("Frame", nil, win)
    slotRow:Hide()
    for _, bag in ipairs((ns.BagIDs())) do
        local b = CreateFrame("Button", nil, slotRow)
        b.bag = bag
        Kit.fill(b, "BACKGROUND", Kit.SURFACE2):SetAllPoints()
        Kit.border(b, Kit.CONTROL)
        b.icon = b:CreateTexture(nil, "ARTWORK")
        b.icon:SetPoint("TOPLEFT", 2, -2)
        b.icon:SetPoint("BOTTOMRIGHT", -2, 2)
        b:RegisterForDrag("LeftButton")
        b:SetScript("OnClick", slotPut)
        b:SetScript("OnReceiveDrag", slotPut)
        b:SetScript("OnDragStart", slotPickup)
        b:SetScript("OnEnter", slotEnter)
        b:SetScript("OnLeave", slotLeave)
        slotButtons[#slotButtons + 1] = b
    end
    -- A bag put on, taken off or picked up: the icons are drawn again,
    -- only while the row shows.
    slotRow:SetScript("OnShow", function(self)
        for _, e in ipairs({ "BAG_CONTAINER_UPDATE", "ITEM_LOCK_CHANGED", "PLAYER_EQUIPMENT_CHANGED" }) do
            pcall(self.RegisterEvent, self, e)
        end
        drawSlots()
    end)
    slotRow:SetScript("OnHide", function(self) self:UnregisterAllEvents() end)
    slotRow:SetScript("OnEvent", drawSlots)
end

-- Place the row under the search box (out of combat, from W.Layout);
-- returns its height, 0 while hidden.
local function anchorSlots(win, y, width, size)
    if not slotRow then return 0 end
    if not slotsWanted then
        slotRow:Hide()
        return 0
    end
    local n, gap = #slotButtons, 4
    size = math.max(16, math.min(size, math.floor((width - gap * (n - 1)) / math.max(1, n))))
    slotRow:ClearAllPoints()
    slotRow:SetPoint("TOPLEFT", win, "TOPLEFT", PAD, -y)
    slotRow:SetSize(width, size)
    for i, b in ipairs(slotButtons) do
        b:ClearAllPoints()
        b:SetSize(size, size)
        b:SetPoint("TOPLEFT", slotRow, "TOPLEFT", (i - 1) * (size + gap), 0)
    end
    slotRow:Show()
    drawSlots()
    return size + 6
end

local Window
Window = ns.NewWindow({
    key = "layout",
    name = "FathomBagsWindow",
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
    -- The bag IDs come from the client's constants, which don't change in
    -- a session: read once, so a redraw, W.InView and the layout make no
    -- table or closure each time.
    bags = function()
        if not bagIDs then
            local reagent
            bagIDs, reagent = ns.BagIDs()
            isReagent = function(bag) return bag == reagent end
        end
        return bagIDs, isReagent
    end,
    columns = function() return db().columns end,
    categories = function() return db().categories end,
    money = true,
    deposit = true,
    sort = function() ns.Sort.Bags() end,
    canSort = function() return ns.Sort.CanSortBags() end,
    sortTip = L["Sorts the items in your bags, as the game's own clean-up button does. Not in combat."],
    anchorExtra = anchorSlots,
    -- Right to left: the bag slots icon, then All characters.
    rowButtons = function() return { slotToggle, charsToggle } end,
    onBuild = function(win)
        buildSlots(win)
        buildToggle(win)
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

-- How far left Fathom's window starts when the game's bags show too.
Window.BESIDE_GAME = 480

function Window.ShowSell(on)
    if sell then sell:SetShown(on) end
end

-- The bag slots row (above): shown or hidden for this session. The window
-- is laid out again for it, after combat if in combat.
-- Wanted, not shown: this is the player's choice, which in combat can
-- differ from whether the row is visible.
function Window.BagSlotsWanted() return slotsWanted end
function Window.SetBagSlotsWanted(on)
    slotsWanted = on and true or false
    paintToggle()
    if slotToggle and slotToggle.hover then toggleEnter(slotToggle) end -- (the tooltip's title)
    if InCombatLockdown() then host:Print(L["Your bag slots show or hide when combat ends."]) end
    Window.Layout()
end
function Window.ToggleBagSlots() Window.SetBagSlotsWanted(not slotsWanted) end
function Window.BagSlotButtons() return slotButtons end
function Window.BagSlotToggle() return slotToggle end

-- The All characters icon (InvWindow.lua repaints it when its window opens
-- or closes).
function Window.InventoryToggle() return charsToggle end
function Window.PaintToggles() paintToggle() end
