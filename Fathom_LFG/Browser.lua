-- Huddle window: the list of people and groups looking for group, with
-- filters on the left and sortable columns. Built on first open.

local _, ns = ...

local UI, Core = ns.UI, ns.Core
local color = UI.color

local WIDTH, HEIGHT, PAD = 1000, 548, 14
local SIDEBAR = 226
-- Filter chips sit in a fixed grid so long labels can't push past the sidebar.
local CHIP3 = math.floor((SIDEBAR - 2 * PAD - 8) / 3)
local CHIP2 = math.floor((SIDEBAR - 2 * PAD - 4) / 2)
local HEADER_Y = -46      -- line under the title
local TOOLBAR_Y = -58
local LIST_TOP = -96
local FOOTER = 44
local ROW_H = 24
local SCROLLBAR = 8

local ARROW = "Interface\\Buttons\\Arrow-Down-Up"

-- Columns: key (sort key), title, x, width.
local COLUMNS = {
    { key = "name", title = "Name", x = 8, w = 122 },
    { key = "level", title = "Lvl", x = 134, w = 34, justify = "CENTER" },
    { key = "class", title = "Class", x = 172, w = 36 },
    { key = "role", title = "Roles", x = 210, w = 58 },
    { key = "dungeon", title = "Dungeon", x = 272, w = 130 },
    { key = "zone", title = "Zone", x = 406, w = 148 },
    { key = "mood", title = "Mood", x = 558, w = 76 },
    { key = "size", title = "Size", x = 638, w = 40, justify = "CENTER" },
    { key = "age", title = "Listed", x = 682, w = 46, justify = "RIGHT" },
}

local ZONE_TAG = 44 -- room for the tag in front of the zone name
local ZONE_TAGS = { ["in"] = "[in]", dungeon = "[D]", here = "[here]" }
local ZONE_TAG_COLORS = { ["in"] = "73B3FF", dungeon = UI.GOOD, here = UI.ACCENT_HI }
local ZONE_TAG_TIPS = { ["in"] = "in the dungeon", dungeon = "near the dungeon", here = "in your zone" }

local ROLE_ATLAS = {
    tank = "groupfinder-icon-role-micro-tank",
    healer = "groupfinder-icon-role-micro-heal",
    dps = "groupfinder-icon-role-micro-dps",
}
local ROLE_NAMES = { tank = "Tank", healer = "Healer", dps = "Damage" }

local MOOD_COLORS = { [1] = "8FC8F0", [2] = "7BC67B", [3] = UI.WARN, [4] = UI.ACCENT_HI }

local Browser = {}
ns.Browser = Browser

local frame         -- the window
local rows = {}     -- row buttons
local shown = {}    -- the rows after filtering and sorting
local allCount = 0  -- rows read before filtering
local offset = 0
local selectedId
local docked = false
local lockedOut = false

local function db() return ns.GetDB() end
local function filters() return db().filters end

-- A greyed-out button says why in its tooltip.
local function setEnabled(b, on, why)
    b:SetEnabled(on and true or false)
    b:SetAlpha(on and 1 or 0.4)
    if b.SetTip then b:SetTip(not on and why or nil) end
end

local function classColor(class)
    local c = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
    if c then return c.r, c.g, c.b end
    return color(UI.INK)
end

local function selectedRow()
    if not selectedId then return nil end
    for _, r in ipairs(shown) do
        if r.id == selectedId then return r end
    end
    return nil
end

---------------------------------------------------------------------------
-- Menus (the game's own MenuUtil, as its panel uses)
---------------------------------------------------------------------------

local function menu(owner, build)
    if not (MenuUtil and MenuUtil.CreateContextMenu) then
        ns.Print("Menus aren't available on this client.")
        return
    end
    MenuUtil.CreateContextMenu(owner, function(_, root) build(root) end)
end

local searchToken = 0

local function validCategory()
    local d = db()
    -- Right after login the game hasn't sent its lists yet; change nothing then.
    if #Core.Categories() == 0 then return d.categoryID end
    if not d.categoryID or not Core.HasCategory(d.categoryID) then d.categoryID = Core.DefaultCategory() end
    return d.categoryID
end

local function doSearch()
    local cat = validCategory()
    Core.PrunePicks(filters().activities, cat)
    local ok, why = Core.Search(cat, filters().activities)
    if ok then
        ns.searching = true
        ns.searchFailed = false
        searchToken = searchToken + 1
        local token = searchToken
        -- If the answer never comes, let the button work again.
        C_Timer.After(6, function()
            if ns.searching and token == searchToken then
                ns.searching = false
                ns.Refresh()
            end
        end)
    elseif why then
        ns.Print(why)
    end
    ns.Refresh()
end
Browser.Search = doSearch

local function categoryName(id)
    for _, c in ipairs(Core.Categories()) do -- cached in Core
        if c.id == id then return c.name end
    end
    return "Category"
end

local function categoryMenu(owner)
    menu(owner, function(root)
        local cats = Core.Categories()
        if #cats == 0 then
            root:CreateTitle("Nothing to search right now")
            return
        end
        for _, c in ipairs(cats) do
            root:CreateRadio(c.name, function() return db().categoryID == c.id end, function()
                db().categoryID = c.id
                filters().activities = {}
                doSearch()
            end, c.id)
        end
    end)
end

local function activityMenu(owner)
    menu(owner, function(root)
        local d = db()
        if not d.categoryID then d.categoryID = Core.DefaultCategory() end
        local acts = Core.Activities(d.categoryID)
        if #acts == 0 then
            root:CreateTitle("Pick a category first")
            return
        end
        root:CreateButton("Any", function()
            filters().activities = {}
            ns.Refresh()
        end)
        for _, id in ipairs(acts) do
            root:CreateCheckbox(Core.ActivityName(id), function() return filters().activities[id] == true end, function()
                local set = filters().activities
                set[id] = (not set[id]) or nil
                ns.Refresh()
            end, id)
        end
    end)
end

local function classMenu(owner)
    menu(owner, function(root)
        root:CreateButton("Any class", function()
            filters().classes = {}
            ns.Refresh()
        end)
        for _, class in ipairs(Core.CLASSES) do
            local r, g, b = classColor(class)
            local label = ("|cff%02x%02x%02x%s|r"):format(r * 255, g * 255, b * 255, Core.ClassName(class))
            root:CreateCheckbox(label, function() return filters().classes[class] == true end, function()
                local set = filters().classes
                set[class] = (not set[class]) or nil
                ns.Refresh()
            end, class)
        end
    end)
end

local function optionsMenu(owner)
    menu(owner, function(root)
        root:CreateTitle("When the game's Looking For Group panel opens")
        local labels = {
            replace = ns.host.L["Open Huddle instead"],
            beside = ns.host.L["Open Huddle next to it"],
            off = ns.host.L["Leave it alone"],
            hide = ns.host.L["Close it and open nothing"],
        }
        for _, mode in ipairs(ns.MODES) do
            root:CreateRadio(labels[mode], function() return db().mode == mode end, function()
                ns.SetMode(mode)
            end, mode)
        end
        root:CreateDivider()
        root:CreateCheckbox("Show dungeons for every level", function()
            return GetCVarBool("disableSuggestedLevelActivityFilter")
        end, function()
            SetCVar("disableSuggestedLevelActivityFilter", GetCVarBool("disableSuggestedLevelActivityFilter") and "0" or "1")
        end)
        root:CreateDivider()
        root:CreateButton("Open the game's panel", function() ns.OpenBlizzardPanel(2) end)
        root:CreateButton("Clear all filters", function() ns.ResetFilters() end)
    end)
end

local function rowMenu(owner, row)
    menu(owner, function(root)
        root:CreateTitle(row.name)
        local w = root:CreateButton("Send Message", function() Core.Whisper(row) end)
        if w.SetEnabled then w:SetEnabled(Core.CanWhisper(row)) end
        if row.solo then
            local b = root:CreateButton("Group Invite", function() Core.Invite(row) end)
            if b.SetEnabled then b:SetEnabled(Core.CanInvite(row)) end
        else
            local b = root:CreateButton("Ask to join", function() Core.AskToJoin(row) end)
            if b.SetEnabled then b:SetEnabled(Core.CanAskToJoin(row)) end
        end
    end)
end

---------------------------------------------------------------------------
-- Tooltip
---------------------------------------------------------------------------

local function rolesText(roles)
    local out = {}
    for _, r in ipairs(Core.ROLE_ORDER) do
        if roles[r] then out[#out + 1] = ROLE_NAMES[r] end
    end
    return table.concat(out, ", ")
end

local function showTooltip(owner, row)
    local tip = GameTooltip
    tip:SetOwner(owner, "ANCHOR_RIGHT")
    local r, g, b = classColor(row.class)
    tip:AddDoubleLine(row.name, row.level and ("Level " .. row.level) or "", r, g, b, 1, 1, 1)
    if row.solo then
        if row.class then tip:AddLine(Core.ClassName(row.class), r, g, b) end
        local roles = rolesText(row.roles)
        if roles ~= "" then tip:AddLine("Can play: " .. roles, 1, 1, 1) end
    else
        tip:AddLine(("Group of %d%s"):format(row.size, row.max and ("/" .. row.max) or ""), 1, 1, 1)
        local roles = rolesText(row.roles)
        if roles ~= "" then tip:AddLine("Looking for: " .. roles, 1, 1, 1) end
    end
    if row.mood then
        local mr, mg, mb = color(MOOD_COLORS[row.mood] or UI.INK)
        tip:AddLine(Core.MoodName(row.mood), mr, mg, mb)
    end
    if row.area then
        local near = row.near
        tip:AddLine((row.solo and "In " or "Leader in ") .. row.area .. (near and (" (" .. ZONE_TAG_TIPS[near] .. ")") or ""), 0.75, 0.75, 0.75)
    end
    if row.newPlayer then tip:AddLine("New player friendly", 0.5, 0.9, 0.5) end
    if row.delisted then tip:AddLine("No longer listed", 0.6, 0.6, 0.6) end
    if #row.activities > 0 then
        tip:AddLine(" ")
        for _, id in ipairs(row.activities) do
            local info = Core.ActivityInfo(id)
            tip:AddLine(info and info.fullName ~= "" and info.fullName or Core.ActivityName(id), 0.45, 0.7, 1)
        end
    end
    if row.comment and row.comment ~= "" then
        tip:AddLine(" ")
        tip:AddLine("\"" .. row.comment .. "\"", 0.85, 0.85, 0.85, true)
    end
    if not row.solo then
        local members = Core.Members(row.id, row.size)
        if #members > 0 then
            tip:AddLine(" ")
            for _, m in ipairs(members) do
                local mr, mg, mb = classColor(m.class)
                local role = m.role and ({ TANK = "Tank", HEALER = "Healer", DAMAGER = "Damage" })[m.role] or ""
                tip:AddDoubleLine((m.leader and "* " or "") .. m.name .. (m.level and ("  " .. m.level) or ""), role,
                    mr, mg, mb, 0.75, 0.75, 0.75)
            end
        end
    end
    local age = Core.Age(row)
    if age then
        tip:AddLine(" ")
        tip:AddLine("Listed " .. Core.FormatAge(age) .. " ago", 0.6, 0.6, 0.6)
    end
    if not row.self then
        tip:AddLine("Double-click to whisper. Right-click for more.", 0.6, 0.6, 0.6)
    end
    tip:Show()
end

---------------------------------------------------------------------------
-- Rows
---------------------------------------------------------------------------

local function columnText(parent, col, key, size)
    local fs = UI.text(parent, key or "body", size or 12, UI.INK, col.justify)
    fs:SetPoint("LEFT", parent, "LEFT", col.x, 0)
    fs:SetWidth(col.w)
    fs:SetWordWrap(false)
    return fs
end

local function makeRow(list, i)
    local b = CreateFrame("Button", nil, list)
    b:SetHeight(ROW_H)
    b:SetPoint("TOPLEFT", 0, -(i - 1) * ROW_H)
    b:SetPoint("RIGHT", list, "RIGHT", -SCROLLBAR - 4, 0)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b.stripe = UI.fill(b, "BACKGROUND", UI.SURFACE, i % 2 == 0 and 0.6 or 0)
    b.stripe:SetAllPoints()
    b.hover = UI.fill(b, "BORDER", UI.LINE, 0.8)
    b.hover:SetAllPoints()
    b.hover:Hide()
    b.sel = UI.fill(b, "BORDER", UI.TINT, 1)
    b.sel:SetAllPoints()
    b.sel:Hide()
    b.selBar = UI.fill(b, "ARTWORK", UI.ACCENT)
    b.selBar:SetPoint("TOPLEFT"); b.selBar:SetPoint("BOTTOMLEFT"); b.selBar:SetWidth(2)
    b.selBar:Hide()

    b.name = columnText(b, COLUMNS[1], "player", 12.5) -- any script
    b.level = columnText(b, COLUMNS[2], "mono", 11.5)
    b.classIcon = b:CreateTexture(nil, "ARTWORK")
    b.classIcon:SetSize(16, 16)
    b.classIcon:SetPoint("LEFT", COLUMNS[3].x + 2, 0)
    b.roleIcons = {}
    for k = 1, 3 do
        local t = b:CreateTexture(nil, "ARTWORK")
        t:SetSize(16, 16)
        t:SetPoint("LEFT", COLUMNS[4].x + (k - 1) * 18, 0)
        b.roleIcons[k] = t
    end
    b.dungeon = columnText(b, COLUMNS[5], "body", 12)
    -- The zone: a short tag first ([D] near the dungeon, [me] near me; text,
    -- so it reads without telling the colours apart), then the zone name.
    b.tag = columnText(b, { x = COLUMNS[6].x, w = ZONE_TAG }, "mono", 10.5)
    b.zone = columnText(b, { x = COLUMNS[6].x + ZONE_TAG, w = COLUMNS[6].w - ZONE_TAG }, "body", 12)
    b.mood = columnText(b, COLUMNS[7], "body", 12)
    b.size = columnText(b, COLUMNS[8], "mono", 11.5)
    b.age = columnText(b, COLUMNS[9], "mono", 11)

    b:SetScript("OnEnter", function(self)
        if not self.sel:IsShown() then self.hover:Show() end
        if self.row then showTooltip(self, self.row) end
    end)
    b:SetScript("OnLeave", function(self)
        self.hover:Hide()
        GameTooltip:Hide()
    end)
    b:SetScript("OnClick", function(self, button)
        local row = self.row
        if not row or row.self then return end
        if button == "RightButton" then
            selectedId = row.id
            Browser.Paint()
            rowMenu(self, row)
        else
            selectedId = (selectedId ~= row.id) and row.id or nil
            Browser.Paint()
        end
    end)
    b:SetScript("OnDoubleClick", function(self)
        if self.row then
            selectedId = self.row.id
            Core.Whisper(self.row)
            Browser.Paint()
        end
    end)
    return b
end

local function paintRow(b, row)
    b.row = row
    if not row then
        b:Hide()
        return
    end
    b:Show()
    local dim = row.delisted
    local r, g, bl = classColor(row.class)
    if dim then r, g, bl = 0.45, 0.45, 0.45 end
    b.name:SetText(row.self and (row.name .. " (you)") or row.name)
    b.name:SetTextColor(r, g, bl)

    b.level:SetText(row.level and tostring(row.level) or "")
    b.level:SetTextColor(color(dim and UI.DIM or UI.MUTED))

    if row.class then
        b.classIcon:SetAtlas("groupfinder-icon-class-" .. row.class:lower())
        b.classIcon:Show()
    else
        b.classIcon:Hide()
    end
    b.classIcon:SetDesaturated(dim)

    local k = 1
    for _, role in ipairs(Core.ROLE_ORDER) do
        if row.roles[role] then
            local t = b.roleIcons[k]
            t:SetAtlas(ROLE_ATLAS[role])
            t:SetDesaturated(dim)
            t:SetAlpha(row.solo and 1 or 0.65)
            t:Show()
            k = k + 1
        end
    end
    for j = k, 3 do b.roleIcons[j]:Hide() end

    b.dungeon:SetText(row.activity)
    b.dungeon:SetTextColor(color(dim and UI.DIM or "73B3FF"))
    local near = row.near
    b.tag:SetText(near and ZONE_TAGS[near] or "")
    b.tag:SetTextColor(color(dim and UI.DIM or (near and ZONE_TAG_COLORS[near]) or UI.MUTED))
    b.zone:SetText(row.area or "")
    b.zone:SetTextColor(color(dim and UI.DIM or (near and UI.INK) or UI.MUTED))
    local mood = Core.MoodName(row.mood)
    b.mood:SetText(mood or "")
    b.mood:SetTextColor(color(dim and UI.DIM or (MOOD_COLORS[row.mood] or UI.MUTED)))
    if row.solo then
        b.size:SetText("solo")
    else
        b.size:SetText(row.max and (row.size .. "/" .. row.max) or tostring(row.size))
    end
    b.size:SetTextColor(color(UI.MUTED))
    b.age:SetText(Core.FormatAge(Core.Age(row)))
    b.age:SetTextColor(color(UI.DIM))

    local sel = row.id == selectedId
    b.sel:SetShown(sel)
    b.selBar:SetShown(sel)
    if sel then b.hover:Hide() end
end

---------------------------------------------------------------------------
-- Rendering
---------------------------------------------------------------------------

local function visibleRows()
    return #rows
end

local function clampOffset()
    local max = math.max(0, #shown - visibleRows())
    if offset > max then offset = max end
    if offset < 0 then offset = 0 end
    return max
end

local function emptyText()
    if lockedOut then return "Hidden during boss fights and rated content. It comes back afterwards." end
    if ns.searching then return "Searching..." end
    if ns.searchFailed then return "The search failed. Try again in a moment." end
    if allCount == 0 then return "No one listed yet. Pick a dungeon and press Search." end
    return "Nobody matches your filters. Loosen them, or press Clear filters."
end

local function updateControls()
    local d, f = db(), filters()
    frame.category:setText(d.categoryID and categoryName(d.categoryID) or "Category")
    local picked = {}
    for _, id in ipairs(Core.Activities(d.categoryID)) do
        if f.activities[id] then picked[#picked + 1] = id end
    end
    if #picked == 0 then
        frame.activity:setText("Any dungeon")
    elseif #picked == 1 then
        frame.activity:setText(Core.ActivityName(picked[1]))
    else
        frame.activity:setText(("%d dungeons"):format(#picked))
    end
    local nClasses = 0
    for _, on in pairs(f.classes) do if on then nClasses = nClasses + 1 end end
    frame.classes:setText(nClasses == 0 and "Any class" or (nClasses == 1 and (function()
        for c, on in pairs(f.classes) do if on then return Core.ClassName(c) end end
    end)() or (nClasses .. " classes")))
    for _, c in ipairs(frame.chips) do c.refresh() end
    if not frame.minLevel:HasFocus() then frame.minLevel:SetText(f.minLevel and tostring(f.minLevel) or "") end
    if not frame.maxLevel:HasFocus() then frame.maxLevel:SetText(f.maxLevel and tostring(f.maxLevel) or "") end
    if not frame.search:HasFocus() and frame.search:GetText() ~= (f.text or "") then frame.search:SetText(f.text or "") end
    frame.searchHint:SetShown(frame.search:GetText() == "" and not frame.search:HasFocus())
    frame.hideDelisted.refresh()
    frame.nearDungeon.refresh()

    setEnabled(frame.searchButton, not ns.searching, "Waiting for the last search to answer.")
    frame.searchButton:setLabel(ns.searching and "Searching..." or "Search")

    local row = selectedRow()
    setEnabled(frame.whisper, Core.CanWhisper(row), Core.WhyNot("whisper", row))
    if row and not row.solo then
        frame.invite:setLabel("Ask to join")
        setEnabled(frame.invite, Core.CanAskToJoin(row), Core.WhyNot("join", row))
    else
        frame.invite:setLabel("Group Invite")
        setEnabled(frame.invite, Core.CanInvite(row), Core.WhyNot("invite", row))
    end

    for _, h in ipairs(frame.headers) do
        local active = h.key == d.sortKey
        h.label:SetTextColor(color(active and UI.ACCENT or UI.MUTED))
        h.arrow:SetShown(active)
        if d.sortDesc then h.arrow:SetTexCoord(0, 1, 0, 1) else h.arrow:SetTexCoord(0, 1, 1, 0) end
    end
    frame.listButton:setLabel(ns.Listing.ButtonLabel())

    local grouped = IsInGroup() and true or false
    frame.roleCheck:SetShown(grouped)
    if grouped then
        local can = Core.CanRoleCheck()
        setEnabled(frame.roleCheck, can, Core.RoleCheckWhyNot())
        if can then frame.roleCheck:SetTip("Ask everyone in your group to pick their role.") end
    end
end

-- Read (from Core's row cache), filter, sort, then paint. Call when the
-- results, a filter or the sort changed.
local totalFound
function Browser.Render()
    if not frame or not frame:IsShown() then return end
    local d = db()
    validCategory()
    Core.PrunePicks(d.filters.activities, d.categoryID)
    local all, total = Core.Collect()
    lockedOut = all == nil
    all = all or {}
    allCount = #all
    Core.Annotate(all)
    shown = Core.Sort(Core.Filter(all, d.filters), d.sortKey, d.sortDesc)
    if selectedId and not selectedRow() then selectedId = nil end
    totalFound = total
    Browser.Paint()
end

-- Repaint from the rows already read, filtered and sorted: scrolling,
-- selecting and the "Listed" clock. Reads no search results; the controls
-- (buttons, filter labels) and the listing page are refreshed too.
function Browser.Paint()
    if not frame or not frame:IsShown() then return end
    local total = totalFound
    local max = clampOffset()
    for i, b in ipairs(rows) do paintRow(b, shown[offset + i]) end
    frame.scroll:SetMinMaxValues(0, max)
    frame.scroll:SetValue(offset)
    frame.scroll:SetShown(max > 0)

    frame.empty:SetShown(#shown == 0)
    frame.empty:SetText(emptyText())
    if lockedOut then
        frame.count:SetText("")
    else
        local hidden = allCount - #shown
        local words = ("%d shown"):format(#shown)
        if hidden > 0 then words = words .. (" (%d hidden by filters)"):format(hidden) end
        if total and total > allCount then words = words .. (", %d found"):format(total) end
        frame.count:SetText(words)
    end
    updateControls()
    ns.Listing.Render()
end

---------------------------------------------------------------------------
-- Building the window
---------------------------------------------------------------------------

-- A button that opens a menu: fixed width, label on the left, arrow on the right.
local function menuButton(parent, width, onClick)
    local b = UI.button(parent, "", function(self) onClick(self) end)
    b.label:ClearAllPoints()
    b.label:SetPoint("LEFT", 8, 0)
    b.label:SetPoint("RIGHT", -20, 0)
    b.label:SetJustifyH("LEFT")
    b.label:SetWordWrap(false)
    b.setText = function(self, words) self.label:SetText(words) end
    b.setLabel = b.setText -- keep the fixed width after a refont
    local arrow = UI.icon(b, ARROW, 12, UI.MUTED)
    arrow:SetPoint("RIGHT", -6, -1)
    b:SetWidth(width)
    return b
end

local function heading(parent, words, y)
    local h = UI.text(parent, "bodyBold", 10.5, UI.ACCENT)
    h:SetPoint("TOPLEFT", PAD, y)
    h:SetText(words:upper())
    parent.headings = parent.headings or {} -- (tests)
    parent.headings[#parent.headings + 1] = h
    return h
end

local function levelValue(box)
    local n = tonumber(box:GetText())
    if n then n = math.floor(n) end
    if n and n < 1 then n = nil end
    return n
end

-- Shared with the listing page (Listing.lua).
Browser.kit = {
    WIDTH = WIDTH, HEIGHT = HEIGHT, PAD = PAD, SIDEBAR = SIDEBAR, CHIP2 = CHIP2, CHIP3 = CHIP3,
    TOOLBAR_Y = TOOLBAR_Y, FOOTER = FOOTER, ROW_H = ROW_H, SCROLLBAR = SCROLLBAR, ROLE_NAMES = ROLE_NAMES,
    menu = menu, menuButton = menuButton, heading = heading, setEnabled = setEnabled, categoryName = categoryName,
}

local function build()
    local f = UI.window("HuddleFrame", WIDTH, HEIGHT)
    frame = f
    -- Under the game's popups (role check, ready check, group invites; all
    -- DIALOG), which you answer while Huddle is open, but over its panels.
    f:SetFrameStrata("HIGH")
    f.chips = {}

    -- Title
    local logo = f:CreateTexture(nil, "ARTWORK")
    logo:SetTexture(UI.LOGO)
    logo:SetSize(30, 30)
    logo:SetPoint("TOPLEFT", 12, -9)
    local word = UI.text(f, "head", 15, UI.INK)
    word:SetPoint("TOPLEFT", 48, -8)
    word:SetText("Huddle")
    f.word = word
    local ver = UI.text(f, "mono", 10, UI.DIM)
    ver:SetPoint("LEFT", word, "RIGHT", 6, 0)
    ver:SetText("v" .. ns.VERSION)
    local close = UI.glyphButton(f, "\195\151", 24, function() Browser.Hide() end)
    close:SetPoint("TOPRIGHT", -8, -9)
    local gear = UI.button(f, "Options", function(self) optionsMenu(self) end)
    gear:SetPoint("RIGHT", close, "LEFT", -6, 0)
    local list = UI.button(f, "List yourself", function()
        if ns.Listing.IsOpen() then ns.Listing.Close() else ns.Listing.Open() end
    end)
    list:SetPoint("RIGHT", gear, "LEFT", -6, 0)
    f.listButton = list
    -- Under the title, stopping short of the buttons; wraps at big text sizes.
    local sub = UI.text(f, "body", 11.5, UI.MUTED)
    sub:SetPoint("TOPLEFT", word, "BOTTOMLEFT", 0, -2)
    sub:SetPoint("RIGHT", list, "LEFT", -8, 0)
    sub:SetText("Looking For Group, with filters and sorting")
    f.sub = sub
    -- The rule under the title and subtitle: where it always was, or lower
    -- when the bigger text needs it; everything under it moves down as much
    -- (headerShift) and the window grows by that.
    local textBottom = 8 + (word:GetStringHeight() or 0) + 2 + (sub:GetStringHeight() or 0) + 4
    f.headerShift = math.max(0, math.ceil(textBottom) + HEADER_Y)
    local ruleY = HEADER_Y - f.headerShift
    local line = UI.fill(f, "BORDER", UI.LINE)
    line:SetPoint("TOPLEFT", 1, ruleY); line:SetPoint("TOPRIGHT", -1, ruleY); line:SetHeight(1)
    f.headerRule = line

    -- Everything below the title belongs to the list page; the listing page
    -- (Listing.lua) takes its place when you list yourself.
    local browse = CreateFrame("Frame", nil, f)
    browse:SetPoint("TOPLEFT", 0, -f.headerShift)
    browse:SetPoint("BOTTOMRIGHT")
    f.browse = browse

    -- Toolbar: what to search for
    f.category = menuButton(browse, 150, categoryMenu)
    f.category:SetPoint("TOPLEFT", PAD, TOOLBAR_Y)
    f.activity = menuButton(browse, 190, activityMenu)
    f.activity:SetPoint("LEFT", f.category, "RIGHT", 8, 0)
    f.searchButton = UI.button(browse, "Search", function() doSearch() end, true)
    f.searchButton:SetPoint("LEFT", f.activity, "RIGHT", 8, 0)

    f.search = UI.textBox(browse, 230, false, true)
    f.search:SetPoint("TOPRIGHT", -PAD, TOOLBAR_Y)
    f.searchHint = UI.text(f.search, "body", 11.5, UI.DIM)
    f.searchHint:SetPoint("LEFT", 7, 0)
    f.searchHint:SetText("Find a name, note or dungeon")
    f.search:SetScript("OnTextChanged", function(self, user)
        if user then
            filters().text = self:GetText()
            offset = 0
            ns.Refresh()
        end
    end)
    f.search:SetScript("OnEditFocusGained", function() f.searchHint:Hide() end)
    f.search:SetScript("OnEditFocusLost", function() ns.Refresh() end)

    -- Sidebar: filters
    local side = CreateFrame("Frame", nil, browse)
    side:SetPoint("TOPLEFT", 0, LIST_TOP + 6)
    side:SetPoint("BOTTOMLEFT", 0, FOOTER)
    side:SetWidth(SIDEBAR)
    local sideLine = UI.fill(browse, "BORDER", UI.LINE)
    sideLine:SetPoint("TOPLEFT", side, "TOPRIGHT", 0, 0)
    sideLine:SetPoint("BOTTOMLEFT", side, "BOTTOMRIGHT", 0, 0)
    sideLine:SetWidth(1)

    local y = -8
    heading(side, "Show", y)
    y = y - UI.px(18)
    local x = PAD
    for _, opt in ipairs({ { "all", "All" }, { "players", "Players" }, { "groups", "Groups" } }) do
        local c = UI.chip(side, opt[2], function() return filters().show == opt[1] end, function()
            filters().show = opt[1]
            offset = 0
            ns.Refresh()
        end)
        c:SetWidth(CHIP3)
        c:SetPoint("TOPLEFT", x, y)
        x = x + CHIP3 + 4
        f.chips[#f.chips + 1] = c
    end

    y = y - UI.px(34)
    heading(side, "Level", y)
    y = y - UI.px(18)
    f.minLevel = UI.numberBox(side, 38)
    f.minLevel:SetMaxLetters(3)
    f.minLevel:SetPoint("TOPLEFT", PAD, y)
    local dash = UI.text(side, "body", 12, UI.MUTED)
    dash:SetPoint("LEFT", f.minLevel, "RIGHT", 5, 0)
    dash:SetText("to")
    f.maxLevel = UI.numberBox(side, 38)
    f.maxLevel:SetMaxLetters(3)
    f.maxLevel:SetPoint("LEFT", dash, "RIGHT", 5, 0)
    for _, box in ipairs({ f.minLevel, f.maxLevel }) do
        box:SetScript("OnTextChanged", function(self, user)
            if not user then return end
            if self == f.minLevel then filters().minLevel = levelValue(self) else filters().maxLevel = levelValue(self) end
            offset = 0
            ns.Refresh()
        end)
        box:SetScript("OnEnterPressed", box.ClearFocus)
        box:SetScript("OnEscapePressed", box.ClearFocus)
        box:SetScript("OnEditFocusLost", function() ns.Refresh() end)
    end
    local near = UI.button(side, "Near me", function()
        local lvl = UnitLevel("player") or 1
        filters().minLevel = math.max(1, lvl - 5)
        filters().maxLevel = lvl + 5
        offset = 0
        ns.Refresh()
    end)
    near:SetHeight(UI.px(20))
    f.near = near
    near:SetPoint("LEFT", f.maxLevel, "RIGHT", 8, 0)
    near:SetPoint("RIGHT", side, "RIGHT", -PAD, 0)
    near.setLabel = function(self, words) self.label:SetText(words) end -- keep the width after a refont

    y = y - UI.px(36)
    heading(side, "Roles", y)
    y = y - UI.px(18)
    x = PAD
    for _, role in ipairs(Core.ROLE_ORDER) do
        local c = UI.chip(side, ROLE_NAMES[role], function() return filters().roles[role] end, function(on)
            filters().roles[role] = on or nil
            offset = 0
            ns.Refresh()
        end)
        c:SetWidth(CHIP3)
        c:SetPoint("TOPLEFT", x, y)
        x = x + CHIP3 + 4
        f.chips[#f.chips + 1] = c
    end

    y = y - UI.px(34)
    heading(side, "Mood", y)
    y = y - UI.px(18)
    x = PAD
    for i, m in ipairs(Core.MOODS) do
        local c = UI.chip(side, Core.MoodName(m.value), function() return filters().moods[m.value] end, function(on)
            filters().moods[m.value] = on or nil
            offset = 0
            ns.Refresh()
        end)
        if i == 3 then
            x = PAD
            y = y - c:GetHeight() - 4 -- a chip row
        end
        c:SetWidth(CHIP2)
        c:SetPoint("TOPLEFT", x, y)
        x = x + CHIP2 + 4
        f.chips[#f.chips + 1] = c
    end

    y = y - UI.px(34)
    heading(side, "Class", y)
    y = y - UI.px(18)
    f.classes = menuButton(side, SIDEBAR - 2 * PAD, classMenu)
    f.classes:SetPoint("TOPLEFT", PAD, y)

    y = y - UI.px(36)
    f.hideDelisted = UI.toggle(side, "Hide unlisted", SIDEBAR - 2 * PAD, function() return filters().hideDelisted end,
        function(on)
            filters().hideDelisted = on
            ns.Refresh()
        end)
    f.hideDelisted:SetPoint("TOPLEFT", PAD, y)

    y = y - UI.px(30)
    f.nearDungeon = UI.toggle(side, "Near the dungeon only", SIDEBAR - 2 * PAD, function() return filters().nearDungeon end,
        function(on)
            filters().nearDungeon = on
            ns.Refresh()
        end)
    f.nearDungeon:SetPoint("TOPLEFT", PAD, y)

    local clear = UI.button(side, "Clear filters", function() ns.ResetFilters() end)
    clear:SetPoint("BOTTOMLEFT", PAD, 8)
    -- At the bigger text sizes the filters need more room: the window grows
    -- so Clear filters stays under them (the list gets the extra rows).
    local sideNeeded = -y + f.nearDungeon:GetHeight() + 8 + clear:GetHeight() + 8
    f:SetHeight(math.max(HEIGHT, math.ceil(sideNeeded - (LIST_TOP + 6) + FOOTER)) + f.headerShift)

    -- List
    local listArea = CreateFrame("Frame", nil, browse)
    listArea:SetPoint("TOPLEFT", SIDEBAR + 8, LIST_TOP)
    listArea:SetPoint("BOTTOMRIGHT", -PAD, FOOTER)
    f.listArea = listArea

    f.headers = {}
    for _, col in ipairs(COLUMNS) do
        local h = CreateFrame("Button", nil, listArea)
        h:SetHeight(18)
        h:SetPoint("TOPLEFT", col.x, 0)
        h:SetWidth(col.w)
        h.key = col.key
        h.label = UI.text(h, "bodyBold", 11, UI.MUTED, col.justify)
        h.label:SetPoint(col.justify or "LEFT", h, col.justify or "LEFT", 0, 0)
        h.label:SetText(col.title)
        h.arrow = UI.icon(h, ARROW, 10, UI.ACCENT)
        if col.justify == "RIGHT" then
            h.arrow:SetPoint("RIGHT", h.label, "LEFT", -2, 0)
        else
            h.arrow:SetPoint("LEFT", h.label, "RIGHT", 2, 0)
        end
        h:SetScript("OnClick", function()
            local d = db()
            if d.sortKey == col.key then
                d.sortDesc = not d.sortDesc
            else
                d.sortKey = col.key
                d.sortDesc = col.key == "level" -- highest level first feels natural
            end
            ns.Refresh()
        end)
        f.headers[#f.headers + 1] = h
    end
    local headLine = UI.fill(listArea, "BORDER", UI.LINE)
    headLine:SetPoint("TOPLEFT", 0, -20); headLine:SetPoint("TOPRIGHT", 0, -20); headLine:SetHeight(1)

    local body = CreateFrame("Frame", nil, listArea)
    body:SetPoint("TOPLEFT", 0, -22)
    body:SetPoint("BOTTOMRIGHT", 0, 0)
    body:EnableMouseWheel(true)
    body:SetScript("OnMouseWheel", function(_, delta)
        offset = offset - delta * 3
        clampOffset()
        Browser.Paint()
    end)
    local listHeight = f:GetHeight() - f.headerShift + LIST_TOP - FOOTER - 22
    for i = 1, math.floor(listHeight / ROW_H) do rows[i] = makeRow(body, i) end

    local scroll = CreateFrame("Slider", nil, body)
    scroll:SetOrientation("VERTICAL")
    scroll:SetPoint("TOPRIGHT", 0, 0)
    scroll:SetPoint("BOTTOMRIGHT", 0, 0)
    scroll:SetWidth(SCROLLBAR)
    UI.fill(scroll, "BACKGROUND", UI.SURFACE):SetAllPoints()
    local thumb = UI.fill(scroll, "OVERLAY", UI.CONTROL)
    thumb:SetSize(SCROLLBAR, 40)
    scroll:SetThumbTexture(thumb)
    scroll:SetValueStep(1)
    scroll:SetObeyStepOnDrag(true)
    scroll:SetMinMaxValues(0, 0)
    scroll:SetScript("OnValueChanged", function(_, value, user)
        if not user then return end
        local v = math.floor(value + 0.5)
        if v ~= offset then
            offset = v
            Browser.Paint()
        end
    end)
    f.scroll = scroll

    f.empty = UI.text(body, "body", 12.5, UI.MUTED, "CENTER")
    f.empty:SetPoint("TOP", 0, -60)
    f.empty:SetWidth(420)

    -- Footer
    local footLine = UI.fill(browse, "BORDER", UI.LINE)
    footLine:SetPoint("BOTTOMLEFT", 1, FOOTER); footLine:SetPoint("BOTTOMRIGHT", -1, FOOTER); footLine:SetHeight(1)
    f.count = UI.text(browse, "body", 11.5, UI.MUTED)
    f.count:SetPoint("BOTTOMLEFT", SIDEBAR + 8, 16)
    f.invite = UI.button(browse, "Group Invite", function()
        local row = selectedRow()
        if not row then return end
        if row.solo then Core.Invite(row) else Core.AskToJoin(row) end
    end, true)
    f.invite:SetPoint("BOTTOMRIGHT", -PAD, 10)
    f.whisper = UI.button(browse, "Send Message", function() Core.Whisper(selectedRow()) end)
    f.whisper:SetPoint("RIGHT", f.invite, "LEFT", -8, 0)
    -- Role check, in the footer under the sidebar while you're in a group. On the window,
    -- not the list page, so the listing page shows it too (Listing.lua
    -- moves its status line over for it).
    f.roleCheck = UI.button(f, "Role Check", function()
        Core.RoleCheck()
    end)
    f.roleCheck:SetPoint("BOTTOMLEFT", PAD, 10)
    f.roleCheck:Hide()

    -- "Listed" times move on: repaint every 15 s while the window is open
    -- (ages count on from when each row was read, Core.Age).
    local ticker
    f:SetScript("OnShow", function()
        UI.Refont()
        if not ticker then
            ticker = C_Timer.NewTicker(15, function()
                -- No event says a lockdown began or ended: look here.
                if Core.Locked() ~= lockedOut then Browser.Render() else Browser.Paint() end
            end)
        end
    end)
    f:SetScript("OnHide", function()
        if ticker then ticker:Cancel(); ticker = nil end
        Core.Invalidate() -- nothing is read while the window is closed
        GameTooltip:Hide()
        docked = false
        ns.Listing.OnWindowHidden()
    end)
    f:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        if docked then return end
        local point, _, relPoint, px, py = self:GetPoint(1)
        -- With the scale: offsets are in the window's own scaled units.
        db().point = { point, relPoint, px, py, self:GetScale() }
    end)
    f:SetScript("OnDragStart", function(self)
        if not docked then self:StartMoving() end
    end)
    return f
end

---------------------------------------------------------------------------
-- Showing
---------------------------------------------------------------------------

local function place(how)
    frame:ClearAllPoints()
    docked = false
    if how == "beside" and LFGParentFrame and LFGParentFrame:IsShown() then
        frame:SetPoint("TOPLEFT", LFGParentFrame, "TOPRIGHT", 6, 0)
        docked = true
        return
    end
    local p = db().point
    if p then
        local saved = tonumber(p[5])
        if not saved or saved < 0.5 or saved > 2 then saved = 1 end -- (hand-edited)
        local k = saved / (frame:GetScale() or 1)
        frame:SetPoint(p[1], UIParent, p[2], (tonumber(p[3]) or 0) * k, (tonumber(p[4]) or 0) * k)
    else
        frame:SetPoint("CENTER")
    end
end

function Browser.Show(how)
    if not frame then build() end
    -- "beside" docks a newly opened window; one already open stays put.
    if not (how == "beside" and frame:IsShown() and not docked) then place(how) end
    validCategory()
    frame:Show()
    Browser.Render()
end

function Browser.Hide()
    if frame then frame:Hide() end
end

function Browser.IsShown()
    return frame ~= nil and frame:IsShown()
end

function Browser.IsDocked()
    return Browser.IsShown() and docked
end

function Browser.ResetPosition()
    if frame and not docked then
        frame:ClearAllPoints()
        frame:SetPoint("CENTER")
    end
end

-- For tests.
function Browser.GetFrame() return frame end
function Browser.GetShown() return shown end
function Browser.Select(id) selectedId = id end

-- A theme change: the kit restyles its widgets; repaint rows and states.
ns.host:On("THEME_CHANGED", function()
    if Browser.IsShown() then Browser.Render() end
end)
