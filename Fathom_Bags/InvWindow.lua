-- Fathom_Bags: the All characters window. It shows what InvStore.lua kept
-- for every character on the account (any realm): their bags and bank, and
-- the warband bank, read-only. Opened from the icon in the bag window's
-- search row (Window.lua), left of the bag slots icon.
--
-- On the left a list of the characters (the one you play first, then by
-- name and realm; the warband bank last), each with its realm and how old
-- its snapshot is; on the right the picked one's items, one cell per item
-- ID with the counts added together, under BAGS and BANK headings. Search
-- hides the cells whose name doesn't match and says, on each list row, how
-- many of its items do. "Forget this character" drops a character that was
-- deleted or moved (the game never says so); never the one you play.
--
-- Everything here is a plain frame of Fathom's own: the cells are not item
-- buttons and do nothing when clicked or dragged, so this window works in
-- combat too and writes no field on a game frame.

local _, ns = ...
local host = ns.host
local L = host.L
local Kit = host:Kit()
local Store, Item = ns.InvStore, ns.Item
local plain = ns.plain

local W = {}
ns.InvWindow = W

local PAD, GAP = 10, 10
W.WARBAND = "warband" -- the key of the warband bank's row

local win, search, hint, list, listContent, pane, paneContent
local header, headerMoney, gold, listNote, noMatch, forget, confirm, divider
local rows = {}     -- list rows, reused
local cells = {}    -- item cells, reused
local heads = {}    -- section headings { text, age, note }, reused
local picked        -- a character's GUID, or W.WARBAND
local query = ""
local orders = {}   -- [section key] = item IDs in the order shown
local orderFor      -- the pick and generation the orders were made for
local names = {}    -- [itemID] = name in lower case, once the client has it

local function db() return host:GetDB() end

local function rowHeights()
    return Kit.px(28) + 2, Kit.px(22) + 8, Kit.px(24) + 6
end

---------------------------------------------------------------------------
-- Words
---------------------------------------------------------------------------

-- How old a snapshot is, short (the list): "now", "12 min", "3 h", "3 d".
function W.Age(t, now)
    local s = math.max(0, (now or time()) - (tonumber(t) or 0))
    if s < 60 then return L["now"] end
    if s < 3600 then return L["%d min"]:format(math.floor(s / 60)) end
    if s < 86400 then return L["%d h"]:format(math.floor(s / 3600)) end
    return L["%d d"]:format(math.floor(s / 86400))
end

-- The same for a section heading: "seen just now", "seen 12 min ago", ...
function W.Seen(t, now)
    local s = math.max(0, (now or time()) - (tonumber(t) or 0))
    if s < 60 then return L["seen just now"] end
    if s < 3600 then return L["seen %d min ago"]:format(math.floor(s / 60)) end
    if s < 86400 then return L["seen %d h ago"]:format(math.floor(s / 3600)) end
    local d = math.floor(s / 86400)
    if d == 1 then return L["seen 1 day ago"] end
    return L["seen %d days ago"]:format(d)
end

-- A count on a cell: none for one, "10k" from 10,000 up.
function W.CountText(n)
    n = tonumber(n) or 0
    if n >= 10000 then return ("%dk"):format(math.floor(n / 1000)) end
    if n > 1 then return tostring(n) end
    return ""
end

local function factionName(f)
    if type(f) ~= "string" then return nil end
    local loc = _G["FACTION_" .. f:upper()]
    return type(loc) == "string" and loc or f
end

---------------------------------------------------------------------------
-- Item data
---------------------------------------------------------------------------

-- The item's name in lower case and its quality, or nil while the client
-- hasn't loaded it (asked for then; GET_ITEM_INFO_RECEIVED redraws).
local function itemData(id)
    if not (C_Item and C_Item.GetItemInfo) then return nil, nil end
    local name, _, quality = C_Item.GetItemInfo(id)
    name, quality = plain(name), plain(quality)
    if type(name) ~= "string" then
        if C_Item.RequestLoadItemDataByID then C_Item.RequestLoadItemDataByID(id) end
        return nil, nil
    end
    names[id] = names[id] or name:lower()
    return names[id], type(quality) == "number" and quality or nil
end

local function itemIcon(id)
    local icon
    if C_Item and C_Item.GetItemInfoInstant then icon = plain((select(5, C_Item.GetItemInfoInstant(id)))) end
    if icon == nil and C_Item and C_Item.GetItemIconByID then icon = plain(C_Item.GetItemIconByID(id)) end
    return icon
end

local function matches(id)
    if query == "" then return true end
    local name = names[id] or itemData(id)
    return name ~= nil and name:find(query, 1, true) ~= nil
end

-- Quality (best first), then name, then ID; items without a name yet
-- after them, by ID.
local function sortedIDs(items)
    local ids, key = {}, {}
    for id in pairs(items or {}) do
        ids[#ids + 1] = id
        local name, quality = itemData(id)
        key[id] = { name = name, quality = quality or -1 }
    end
    table.sort(ids, function(a, b)
        local ka, kb = key[a], key[b]
        if (ka.name ~= nil) ~= (kb.name ~= nil) then return ka.name ~= nil end
        if ka.name == nil then return a < b end
        if ka.quality ~= kb.quality then return ka.quality > kb.quality end
        if ka.name ~= kb.name then return ka.name < kb.name end
        return a < b
    end)
    return ids
end

---------------------------------------------------------------------------
-- What there is to show
---------------------------------------------------------------------------

local function hasWarband()
    return Store.Warband() ~= nil or ns.EnumValue("BagIndex", "AccountBankTab_1") ~= nil
end

-- The list's entries in order: { key, c } (c nil for the warband bank).
local function entries()
    local out, me = {}, Store.CurrentGUID()
    for guid, c in pairs(Store.Chars()) do out[#out + 1] = { key = guid, c = c } end
    table.sort(out, function(a, b)
        if (a.key == me) ~= (b.key == me) then return a.key == me end
        local na, nb = a.c.name:lower(), b.c.name:lower()
        if na ~= nb then return na < nb end
        if a.c.realm ~= b.c.realm then return a.c.realm < b.c.realm end
        return a.key < b.key
    end)
    if hasWarband() then out[#out + 1] = { key = W.WARBAND } end
    return out
end

-- The picked entry's sections: { key, title, items (nil: never seen),
-- when, never, empty }.
local function sectionsFor(key)
    if key == W.WARBAND then
        local w = Store.Warband()
        return { {
            key = "warband", title = L["WARBAND BANK"], items = w and w.items, when = w and w.updated,
            never = L["Warband bank never seen. Open it at a banker."], empty = L["The bank was empty."],
        } }
    end
    local c = Store.Chars()[key]
    if not c then return {} end
    return {
        { key = "bags", title = L["BAGS"], items = c.bags, when = c.updated, empty = L["Nothing in the bags."] },
        { key = "bank", title = L["BANK"], items = c.bank, when = c.bankUpdated,
            never = L["Bank never seen. Open the bank once on this character."], empty = L["The bank was empty."] },
    }
end

-- How many of an entry's item IDs match the search.
local function matchCount(key)
    local n, seen = 0, {}
    for _, s in ipairs(sectionsFor(key)) do
        for id in pairs(s.items or {}) do
            if not seen[id] then
                seen[id] = true
                if matches(id) then n = n + 1 end
            end
        end
    end
    return n
end

-- A picked character that is gone (forgotten) goes back to the one you
-- play, else the first in the list.
local function checkPick()
    if picked == W.WARBAND and hasWarband() then return end
    if picked and Store.Chars()[picked] then return end
    local me = Store.CurrentGUID()
    if me and Store.Chars()[me] then
        picked = me
    else
        local first = entries()[1]
        picked = first and first.key or nil
    end
end

---------------------------------------------------------------------------
-- Building
---------------------------------------------------------------------------

local function setFill(t, token) t:SetColorTexture(Kit.color(token)) end

local function paintRow(r)
    local on = r.key == picked
    if on then
        r.bg:SetColorTexture(Kit.color(Kit.TINT))
    elseif r.hover then
        setFill(r.bg, Kit.LINE2)
    else
        r.bg:SetColorTexture(0, 0, 0, 0)
    end
    r.bar:SetShown(on)
end

local function newRow()
    local r = CreateFrame("Button", nil, listContent)
    r.bg = r:CreateTexture(nil, "BACKGROUND")
    r.bg:SetAllPoints()
    r.bar = Kit.fill(r, "ARTWORK", Kit.ACCENT)
    r.bar:SetPoint("TOPLEFT")
    r.bar:SetPoint("BOTTOMLEFT")
    r.bar:SetWidth(2)
    r.name = Kit.text(r, "bodyBold", 12, Kit.INK)
    r.name:SetWordWrap(false)
    r.sub = Kit.text(r, "body", 11, Kit.DIM)
    r.sub:SetWordWrap(false)
    r.count = Kit.text(r, "bodyBold", 12, Kit.ACCENT, "RIGHT")
    r:SetScript("OnClick", function(self) W.Pick(self.key) end)
    r:SetScript("OnEnter", function(self) self.hover = true paintRow(self) end)
    r:SetScript("OnLeave", function(self) self.hover = false paintRow(self) end)
    rows[#rows + 1] = r
    return r
end

local function cellEnter(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    if GameTooltip.SetItemByID then GameTooltip:SetItemByID(self.itemID) end
    GameTooltip:Show()
end
local function cellLeave() GameTooltip:Hide() end

local WHITE = "Interface\\Buttons\\WHITE8X8"
local function styleCell(c)
    Kit.setFont(c.count, "mono", 11, "OUTLINE")
    c.count:SetTextColor(1, 1, 1, 1)
end

-- A cell: a plain frame that takes the mouse for its tooltip only.
local function newCell()
    local c = CreateFrame("Frame", nil, paneContent)
    c:EnableMouse(true)
    Kit.fill(c, "BACKGROUND", Kit.SURFACE2):SetAllPoints()
    c.icon = c:CreateTexture(nil, "ARTWORK")
    c.icon:SetAllPoints()
    c.border = {}
    for i = 1, 4 do
        local t = c:CreateTexture(nil, "OVERLAY")
        t:SetTexture(WHITE)
        c.border[i] = t
    end
    c.border[1]:SetPoint("TOPLEFT"); c.border[1]:SetPoint("TOPRIGHT"); c.border[1]:SetHeight(2)
    c.border[2]:SetPoint("BOTTOMLEFT"); c.border[2]:SetPoint("BOTTOMRIGHT"); c.border[2]:SetHeight(2)
    c.border[3]:SetPoint("TOPLEFT"); c.border[3]:SetPoint("BOTTOMLEFT"); c.border[3]:SetWidth(2)
    c.border[4]:SetPoint("TOPRIGHT"); c.border[4]:SetPoint("BOTTOMRIGHT"); c.border[4]:SetWidth(2)
    c.count = c:CreateFontString(nil, "OVERLAY")
    c.count:SetPoint("BOTTOMRIGHT", -2, 2)
    c.count:SetJustifyH("RIGHT")
    styleCell(c)
    c:SetScript("OnEnter", cellEnter)
    c:SetScript("OnLeave", cellLeave)
    cells[#cells + 1] = c
    return c
end

local function drawCell(c, id, count)
    c.itemID, c.n = id, count
    c.icon:SetTexture(itemIcon(id))
    c.count:SetText(W.CountText(count))
    local _, quality = itemData(id)
    local on = db().showQuality and type(quality) == "number" and quality >= 2
    local r, g, b = 1, 1, 1
    if on then r, g, b = Item.QualityColor(quality) end
    for i = 1, 4 do
        if on then c.border[i]:SetVertexColor(r, g, b, 1) end
        c.border[i]:SetShown(on and true or false)
    end
end

local function head(n)
    local h = heads[n]
    if not h then
        h = {
            text = Kit.text(paneContent, "bodyBold", 12, Kit.MUTED),
            age = Kit.text(paneContent, "body", 12, Kit.DIM, "RIGHT"),
            note = Kit.text(paneContent, "body", 12, Kit.MUTED),
        }
        h.note:SetJustifyH("LEFT")
        heads[n] = h
    end
    return h
end

-- The question before forgetting, inside the window (as the settings
-- window asks): Forget, or Cancel (Esc too).
local function buildConfirm()
    local p = CreateFrame("Frame", nil, win)
    p:SetSize(300, 120)
    p:SetPoint("CENTER")
    p:SetFrameLevel((win:GetFrameLevel() or 1) + 20)
    p:EnableMouse(true)
    Kit.fill(p, "BACKGROUND", Kit.SURFACE2):SetAllPoints()
    Kit.border(p, Kit.ACCENT)
    p.label = Kit.text(p, "body", 12, Kit.INK)
    p.label:SetPoint("TOPLEFT", 12, -10)
    p.label:SetWidth(276)
    p.ok = Kit.button(p, L["Forget"], function() W.ConfirmForget() end, true)
    p.ok:SetPoint("BOTTOMRIGHT", -12, 8)
    p.cancel = Kit.button(p, L["Cancel"], function() p:Hide() end)
    p.cancel:SetPoint("RIGHT", p.ok, "LEFT", -8, 0)
    -- Esc closes the question, not the window. Keys reach the game as
    -- usual otherwise; only out of combat (the client allows the choice
    -- only then), so asked in combat, Esc closes the window.
    p:SetScript("OnShow", function(self)
        if InCombatLockdown() then return end
        self:EnableKeyboard(true)
        self:SetPropagateKeyboardInput(true)
    end)
    p:SetScript("OnHide", function(self)
        if not InCombatLockdown() then self:EnableKeyboard(false) end
    end)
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
    confirm = p
end

local function place()
    ns.PlaceSavedPoint(win, "charsPoint", function()
        -- Left of the bag window, bottoms level.
        local bags = ns.Window.Frame()
        if bags and bags:IsShown() then
            win:SetPoint("BOTTOMRIGHT", bags, "BOTTOMLEFT", -8, 0)
        else
            win:SetPoint("BOTTOMRIGHT", UIParent, "BOTTOMRIGHT", -540, 110)
        end
    end)
end

function W.ResetPosition()
    ns.ResetSavedPoint("charsPoint")
    if win then place() end
end

local infoPending = false
local function build()
    win = Kit.Window("FathomInventoryWindow", L["All characters"], 600, 400)
    win:SetFrameStrata("HIGH")
    win:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        ns.SaveDraggedPoint(self, "charsPoint")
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
    list, listContent = Kit.Scroll(win)
    listNote = Kit.text(listContent, "body", 11, Kit.MUTED)
    listNote:SetText(L["Other characters show here once you log in on them with {name} on."])
    divider = Kit.fill(win, "ARTWORK", Kit.LINE2)
    divider:SetWidth(1)
    pane, paneContent = Kit.Scroll(win)
    header = Kit.text(win, "bodyBold", 12, Kit.INK)
    header:SetWordWrap(false)
    headerMoney = Kit.text(win, "mono", 12, Kit.INK, "RIGHT")
    noMatch = Kit.text(paneContent, "body", 12, Kit.MUTED)
    gold = Kit.text(win, "mono", 12, Kit.INK)
    gold:SetPoint("BOTTOMLEFT", PAD, 10)
    forget = Kit.button(win, L["Forget this character"], function(self)
        if self.off then return end
        W.AskForget()
    end)
    forget:SetPoint("BOTTOMRIGHT", -PAD, 6)
    forget:SetTip(function(self) return self.offWhy end)
    buildConfirm()
    win:SetScript("OnShow", function(self)
        Kit.Refont()
        place()
        self:RegisterEvent("GET_ITEM_INFO_RECEIVED")
        W.Refresh(true)
        ns.Window.PaintToggles()
    end)
    win:SetScript("OnHide", function(self)
        search:ClearFocus()
        confirm:Hide()
        self:UnregisterEvent("GET_ITEM_INFO_RECEIVED")
        ns.Window.PaintToggles()
    end)
    -- Names and qualities that arrive late: matched and drawn, in place
    -- (the order stays until the next open or pick).
    win:SetScript("OnEvent", function()
        if infoPending then return end
        infoPending = true
        C_Timer.After(0.2, function()
            infoPending = false
            W.Refresh(false)
        end)
    end)
end

---------------------------------------------------------------------------
-- Drawing
---------------------------------------------------------------------------

-- Cut the realm with "…" so the line fits; the age always shows.
local function fitSub(fs, realm, age, width)
    local text = realm .. " · " .. age
    fs:SetText(text)
    local cut, n = realm, 0
    while (fs:GetStringWidth() or 0) > width and cut ~= "" and n < 64 do
        cut = cut:gsub("[%z\1-\127\194-\244][\128-\191]*$", "")
        fs:SetText(cut .. "…" .. " · " .. age)
        n = n + 1
    end
end

local function classColour(fs, class)
    local t = host:Theme()
    local c = t.useClassColours and type(class) == "string" and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
    if type(c) == "table" and c.r then
        fs:SetTextColor(c.r, c.g, c.b, 1)
    else
        fs:SetTextColor(Kit.color(Kit.INK))
    end
end

local function drawList(listW)
    local now = time()
    local h = Kit.px(34)
    local list0, n = entries(), 0
    local others = 0
    for i, e in ipairs(list0) do
        n = i
        local r = rows[i] or newRow()
        r.key = e.key
        r:ClearAllPoints()
        r:SetPoint("TOPLEFT", listContent, "TOPLEFT", 0, -(i - 1) * h)
        r:SetSize(listW, h)
        r.name:ClearAllPoints()
        r.name:SetPoint("TOPLEFT", 8, -4)
        r.sub:ClearAllPoints()
        r.sub:SetPoint("TOPLEFT", 8, -(4 + Kit.px(15)))
        r.count:ClearAllPoints()
        r.count:SetPoint("RIGHT", -6, 0)
        local countW = 0
        if query ~= "" then
            r.count:SetText(tostring(matchCount(e.key)))
            r.count:Show()
            countW = (r.count:GetStringWidth() or 0) + 6
        else
            r.count:Hide()
        end
        local textW = listW - 14 - countW
        r.name:SetWidth(textW)
        r.sub:SetWidth(textW)
        if e.c then
            others = others + (e.key == Store.CurrentGUID() and 0 or 1)
            r.name:SetText(e.c.name)
            classColour(r.name, e.c.class)
            fitSub(r.sub, e.c.realmDisplay or e.c.realm, W.Age(e.c.updated, now), textW)
            r.sub:Show()
        else
            r.name:SetText(L["Warband bank"])
            r.name:SetTextColor(Kit.color(Kit.INK))
            r.sub:SetText("")
            r.sub:Hide()
        end
        paintRow(r)
        r:Show()
    end
    for i = n + 1, #rows do rows[i]:Hide() end
    local y = n * h
    -- Only the one you play is known yet.
    local alone = others == 0
    listNote:SetShown(alone)
    if alone then
        listNote:ClearAllPoints()
        listNote:SetPoint("TOPLEFT", listContent, "TOPLEFT", 8, -(y + 8))
        listNote:SetWidth(listW - 16)
        y = y + 8 + (listNote:GetStringHeight() or 14) + 8
    end
    listContent:SetHeight(math.max(1, y))
    return y
end

-- The picked entry's sections, cells and notes. Returns the height.
local function drawPane(cols, size, gap)
    local now, step = time(), size + gap
    local y, used, shown, k = 0, 0, 0, 0
    local headH = Kit.px(18) + 4
    for _, s in ipairs(sectionsFor(picked)) do
        local ids = orders[s.key] or {}
        local hits = {}
        for _, id in ipairs(ids) do
            if matches(id) then hits[#hits + 1] = id end
        end
        -- Searching: a section with no match is left out.
        if query == "" or #hits > 0 then
            shown = shown + 1
            k = k + 1
            local h = head(k)
            h.text:SetText(s.title)
            h.text:ClearAllPoints()
            h.text:SetPoint("TOPLEFT", paneContent, "TOPLEFT", 0, -(y + 2))
            h.age:ClearAllPoints()
            h.age:SetPoint("TOPRIGHT", paneContent, "TOPRIGHT", 0, -(y + 2))
            if s.items == nil then
                h.age:SetText(L["never"])
                h.age:SetTextColor(Kit.color(Kit.WARN))
            else
                h.age:SetText(W.Seen(s.when, now))
                h.age:SetTextColor(Kit.color(Kit.DIM))
            end
            h.text:Show()
            h.age:Show()
            y = y + headH
            local note = s.items == nil and s.never or (#ids == 0 and s.empty) or nil
            if note then
                h.note:SetText(note)
                h.note:ClearAllPoints()
                h.note:SetPoint("TOPLEFT", paneContent, "TOPLEFT", 0, -(y + 2))
                h.note:SetWidth(cols * step - gap)
                h.note:Show()
                y = y + (h.note:GetStringHeight() or 14) + 10
            else
                h.note:Hide()
                for i, id in ipairs(hits) do
                    used = used + 1
                    local c = cells[used] or newCell()
                    local n = i - 1
                    c:ClearAllPoints()
                    c:SetSize(size, size)
                    c:SetPoint("TOPLEFT", paneContent, "TOPLEFT", (n % cols) * step, -(y + math.floor(n / cols) * step))
                    drawCell(c, id, s.items[id])
                    c:Show()
                end
                y = y + math.ceil(#hits / cols) * step - gap + 10
            end
        end
    end
    for i = k + 1, #heads do
        heads[i].text:Hide()
        heads[i].age:Hide()
        heads[i].note:Hide()
    end
    for i = used + 1, #cells do cells[i]:Hide() end
    W.shownCells = used
    local none = query ~= "" and shown == 0
    noMatch:SetShown(none)
    if none then
        noMatch:SetText(L['No items match "%s".']:format(query))
        noMatch:ClearAllPoints()
        noMatch:SetPoint("TOPLEFT", paneContent, "TOPLEFT", 0, -4)
        noMatch:SetWidth(cols * step - gap)
        y = (noMatch:GetStringHeight() or 14) + 8
    end
    paneContent:SetHeight(math.max(1, y))
    return y
end

local function drawHeader()
    local c = picked ~= W.WARBAND and Store.Chars()[picked] or nil
    if c then
        local parts = { c.name, c.realmDisplay or c.realm }
        local f = factionName(c.faction)
        if f then parts[#parts + 1] = f end
        header:SetText(table.concat(parts, " · "))
        headerMoney:SetText(c.money and ns.MoneyText(c.money) or "")
    else
        header:SetText(picked == W.WARBAND and L["Warband bank"] or "")
        headerMoney:SetText("")
    end
    local total = 0
    for _, ch in pairs(Store.Chars()) do total = total + (ch.money or 0) end
    gold:SetText(L["Gold"] .. "  " .. ns.MoneyText(total))
    -- Forget: characters only, never the one you play.
    forget:SetShown(c ~= nil)
    if c then
        local mine = picked == Store.CurrentGUID()
        Kit.SetEnabled(forget, not mine, mine and L["You are playing this character."] or nil)
    end
end

-- Draw it all (only while it shows). reorder: work the item order out
-- again (on open and on a pick; also when the data changed).
function W.Refresh(reorder)
    if not (win and win:IsShown()) then return end
    checkPick()
    local key = tostring(picked) .. ":" .. Store.Generation()
    if reorder or orderFor ~= key then
        orderFor = key
        for k in pairs(orders) do orders[k] = nil end
        for _, s in ipairs(sectionsFor(picked)) do orders[s.key] = sortedIDs(s.items) end
    end
    local s = db()
    local cols = math.max(1, math.floor(tonumber(s.columns) or 10))
    local size = math.max(16, tonumber(s.size) or 37)
    local gap = math.max(0, tonumber(s.spacing) or 4)
    local gridW = cols * size + (cols - 1) * gap
    local listW, paneW = Kit.px(170), gridW + 12
    local width = PAD + listW + GAP + paneW + PAD
    local top, searchH, footH = rowHeights()
    local headerH = Kit.px(20) + 4
    local bodyTop = top + searchH + 4

    search:ClearAllPoints()
    search:SetPoint("TOPLEFT", PAD, -(top + 4))
    search:SetPoint("TOPRIGHT", -PAD, -(top + 4))

    local listH = drawList(listW - 12)
    local paneH = drawPane(cols, size, gap)
    drawHeader()

    local body = math.max(Kit.px(320), headerH + paneH, listH)
    local screen = (UIParent and UIParent:GetHeight() or 768) / (win:GetScale() or 1)
    local most = screen * 0.7 - (top + searchH + footH + 8)
    body = math.max(Kit.px(120), math.min(body, most))

    list:ClearAllPoints()
    list:SetPoint("TOPLEFT", PAD, -bodyTop)
    list:SetSize(listW, body)
    list:Update()
    divider:ClearAllPoints()
    divider:SetPoint("TOPLEFT", win, "TOPLEFT", PAD + listW + GAP / 2, -bodyTop)
    divider:SetHeight(body)
    local x = PAD + listW + GAP
    header:ClearAllPoints()
    header:SetPoint("TOPLEFT", x, -(bodyTop + 2))
    -- The name takes the pane's width less the money's, right of it.
    header:SetWidth(math.max(Kit.px(60), paneW - Kit.LineWidth(headerMoney) - 8))
    headerMoney:ClearAllPoints()
    headerMoney:SetPoint("TOPRIGHT", -PAD, -(bodyTop + 2))
    pane:ClearAllPoints()
    pane:SetPoint("TOPLEFT", x, -(bodyTop + headerH))
    pane:SetSize(paneW, body - headerH)
    pane:Update()
    win:SetSize(width, bodyTop + body + 8 + footH)
end

---------------------------------------------------------------------------
-- Use
---------------------------------------------------------------------------

function W.Search(text)
    query = (text or ""):lower()
    W.Refresh(false)
    return W.shownCells or 0
end

function W.SetSearch(text)
    if not win then build() end
    search:SetText(text or "")
    return W.Search(text)
end

function W.Pick(key)
    picked = key
    if confirm then confirm:Hide() end
    W.Refresh(true)
end
function W.Picked() return picked end

function W.AskForget()
    local c = Store.Chars()[picked]
    if not c or picked == Store.CurrentGUID() then return false end
    confirm.guid = picked
    confirm.label:SetText(L["Forget %s (%s)? {name} drops this character's bags and bank until you log in on it again."]
        :format(c.name, c.realmDisplay or c.realm))
    confirm:SetHeight((confirm.label:GetStringHeight() or 32) + 56)
    confirm:Show()
    return true
end

-- The question's Forget button.
function W.ConfirmForget()
    local guid = confirm and confirm.guid
    if confirm then confirm:Hide() end
    if not guid or not Store.Forget(guid) then return false end
    picked = Store.CurrentGUID()
    W.Refresh(true)
    return true
end

function W.IsShown() return win ~= nil and win:IsShown() end
function W.Show()
    if not win then build() end
    win:Show()
end
function W.Hide() if win then win:Hide() end end
function W.Toggle() if W.IsShown() then W.Hide() else W.Show() end end

-- (Tests.)
function W.Frame() return win end
function W.Rows()
    local out = {}
    for _, r in ipairs(rows) do if r:IsShown() then out[#out + 1] = r end end
    return out
end
function W.Cells()
    local out = {}
    for i = 1, W.shownCells or 0 do out[#out + 1] = cells[i] end
    return out
end
function W.Notes()
    local out = {}
    for _, h in ipairs(heads) do if h.note:IsShown() then out[#out + 1] = h.note:GetText() end end
    if noMatch and noMatch:IsShown() then out[#out + 1] = noMatch:GetText() end
    return out
end
function W.Headings()
    local out = {}
    for _, h in ipairs(heads) do
        if h.text:IsShown() then out[#out + 1] = { text = h.text:GetText(), age = h.age:GetText() } end
    end
    return out
end
function W.Header() return header and header:GetText(), headerMoney and headerMoney:GetText() end
function W.Gold() return gold and gold:GetText() end
function W.ListNote() return listNote and listNote:IsShown() and listNote:GetText() or nil end
function W.ForgetButton() return forget end
function W.Confirm() return confirm end
function W.SearchBox() return search end

-- New data while it shows: drawn at once (in order again, as the items
-- changed).
Store.onChange = function() if W.IsShown() then W.Refresh(false) end end

host:On("THEME_CHANGED", function()
    for _, c in ipairs(cells) do styleCell(c) end
    W.Refresh(false)
end)
host:On("SIZES_CHANGED", function() W.Refresh(false) end)

-- /fathom chars: the All characters window, whichever bags are in use
-- (snapshots are taken anyway); it needs neither Fathom's bag window nor
-- its icon. Extra words: the core prints the usage line (a command that
-- takes nothing).
Fathom.AddCommand("chars", "/fathom chars", L["show or hide every character's bags and bank"],
    function() W.Toggle() end)
