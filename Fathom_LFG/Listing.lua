-- Huddle listing page: list yourself (or your group, as its leader) without
-- leaving Huddle. It takes the place of the list inside the Huddle window.
--
-- Pick dungeons, a mood, your roles and "new player friendly", write a note,
-- and press List yourself. The calls are the game's own (see Core.PostListing).
--
-- The note box is the game's own (LFGListingComment, from the game's Looking
-- For Group panel), borrowed while this page is open and handed back after.
-- The game reads the note straight from that box; addons can't set it, so a
-- box of our own wouldn't reach the listing.

local _, ns = ...

local UI, Core = ns.UI, ns.Core
local color = UI.color

local Listing = {}
ns.Listing = Listing

local BLIZZARD_ADDON = "Blizzard_GroupFinder_VanillaStyle"
local NOTE_H = 62

local page          -- the page, inside the Huddle window
local rows = {}     -- dungeon rows
local acts = {}     -- the dungeons offered for the picked category
local offset = 0
local open = false
local posting = false -- a post or removal from this page is on its way
local postGen = 0     -- which post the give-up timer belongs to

-- What you're about to list. Kept until you log out (or your listing ends),
-- so closing the page or the window doesn't lose your picks.
local draft = { categoryID = nil, picks = {}, mood = nil, roles = {}, newPlayer = false }
local loaded = false -- draft filled from your listing or your search

local note = { box = nil, parent = nil, points = nil, width = nil, height = nil }

local function db() return ns.GetDB() end
local function kit() return ns.Browser.kit end

---------------------------------------------------------------------------
-- The draft
---------------------------------------------------------------------------

local function copySet(set)
    local out = {}
    for k, v in pairs(set or {}) do
        if v then out[k] = true end
    end
    return out
end

local function savedRoles()
    local r = C_LFGListRoles and C_LFGListRoles.GetRoles and C_LFGListRoles.GetRoles()
    if type(r) ~= "table" then return {} end
    return { tank = r.tank and true or nil, healer = r.healer and true or nil, dps = r.dps and true or nil }
end

-- Fill the draft from your listing if you have one, else from what you
-- searched for last.
local function loadDraft()
    local active = Core.ActiveListing()
    draft.roles = savedRoles()
    if active and not active.locked and #active.activities > 0 then
        local first = Core.ActivityInfo(active.activities[1])
        draft.categoryID = first and first.categoryID or draft.categoryID
        draft.picks = {}
        for _, id in ipairs(active.activities) do draft.picks[id] = true end
        draft.mood = active.mood or draft.mood or db().listMood
        draft.newPlayer = active.newPlayer
        loaded = true
        return
    end
    if loaded then return end
    loaded = true
    local d = db()
    draft.categoryID = d.categoryID
    if not Core.CanListInCategory(draft.categoryID) then draft.categoryID = Core.DefaultListingCategory() end
    draft.picks = copySet(d.filters.activities)
    Core.PrunePicks(draft.picks, draft.categoryID)
    draft.mood = d.listMood
    draft.newPlayer = GetCVarBool("lfgNewPlayerFriendly") and true or false
end

---------------------------------------------------------------------------
-- The game's note box
---------------------------------------------------------------------------

-- The game's panel loads on demand; its note box comes with it.
local function noteBox()
    if not LFGListingComment and not InCombatLockdown() and C_AddOns and C_AddOns.LoadAddOn then
        pcall(C_AddOns.LoadAddOn, BLIZZARD_ADDON)
    end
    return LFGListingComment
end

-- True while the game's own listing tab is on screen; the box is its then.
local function gameListingShown()
    return LFGListingFrame ~= nil and LFGListingFrame.IsVisible ~= nil and LFGListingFrame:IsVisible() and true or false
end

-- Borrowed only out of combat (we leave the game's panel alone then) and
-- never while the game's own listing tab shows it. The box keeps its own
-- size: its text area is sized once when the game builds it.
local function attachNote()
    if note.box then return true end
    if InCombatLockdown() or gameListingShown() then return false end
    local box = noteBox()
    if not box or not box.SetParent then return false end
    note.parent = box:GetParent()
    note.points = {}
    for i = 1, (box.GetNumPoints and box:GetNumPoints() or 0) do note.points[i] = { box:GetPoint(i) } end
    note.width, note.height = box:GetWidth(), box:GetHeight()
    note.box = box
    box:SetParent(page.noteHolder)
    box:ClearAllPoints()
    box:SetPoint("TOPLEFT", 6, -6)
    box:SetHeight(NOTE_H - 12)
    page.noteHolder:SetWidth(math.min(page.noteArea:GetWidth(), (note.width or 394) + 34))
    box:Show()
    if Core.HasListing() and C_LFGList.CopyActiveEntryInfoToCreationFields then
        C_LFGList.CopyActiveEntryInfoToCreationFields()
    end
    return true
end

-- Hand the box back to the game's panel, where it was.
local function detachNote()
    local box = note.box
    if not box then return end
    if box.EditBox and box.EditBox.ClearFocus then box.EditBox:ClearFocus() end
    box:SetParent(note.parent)
    box:ClearAllPoints()
    for _, p in ipairs(note.points or {}) do box:SetPoint(unpack(p)) end
    if note.height then box:SetHeight(note.height) end
    note.box, note.parent, note.points, note.width, note.height = nil, nil, nil, nil, nil
end

---------------------------------------------------------------------------
-- Drawing
---------------------------------------------------------------------------

local function levelRange(id) -- plain numbers only: a secret suggestion counts as 0
    local lo, hi = Core.ActivityNumber(id, "minLevelSuggestion"), Core.ActivityNumber(id, "maxLevelSuggestion")
    if lo > 0 and hi > 0 then return ("%d-%d"):format(lo, hi) end
    if lo > 0 then return lo .. "+" end
    return ""
end

local function paintRow(b, id)
    b.id = id
    if not id then
        b:Hide()
        return
    end
    b:Show()
    local on = draft.picks[id] == true
    b.name:SetText(Core.ActivityName(id))
    b.levels:SetText(levelRange(id))
    b.box:SetColorTexture(color(on and UI.ACCENT or UI.SURFACE))
    b.tick:SetShown(on)
end

local function clampOffset()
    local max = math.max(0, #acts - #rows)
    if offset > max then offset = max end
    if offset < 0 then offset = 0 end
    return max
end

local function statusText(active)
    if not active then return "You're not listed.", UI.MUTED end
    if active.locked then return "You're listed.", UI.INK end
    local n = #active.activities
    local first = n > 0 and Core.ActivityName(active.activities[1]) or "?"
    local words = n > 1 and ("%s and %d more"):format(first, n - 1) or first
    return ("Listed for %s."):format(words), UI.INK
end

function Listing.ButtonLabel()
    if open then return "Back to list" end
    if Core.HasListing() then return "Your listing" end
    return Core.InHomeGroup() and "List your group" or "List yourself"
end

function Listing.Render()
    if not (page and open and page:IsShown()) then return end
    local k = kit()
    local active = Core.ActiveListing()
    local firstInfo = active and active.activities[1] and Core.ActivityInfo(active.activities[1])
    -- Listed from the game's panel in a category Huddle leaves to it.
    local foreign = firstInfo ~= nil and not Core.CanListInCategory(firstInfo.categoryID)
    if not foreign and #Core.ListingCategories() > 0 and not Core.CanListInCategory(draft.categoryID) then
        draft.categoryID = Core.DefaultListingCategory()
        draft.picks = {}
    end
    acts = Core.Activities(draft.categoryID)
    page.category:setText(draft.categoryID and k.categoryName(draft.categoryID) or "Category")

    local max = clampOffset()
    for i, b in ipairs(rows) do paintRow(b, acts[offset + i]) end
    page.scroll:SetMinMaxValues(0, max)
    page.scroll:SetValue(offset)
    page.scroll:SetShown(max > 0)
    page.empty:SetShown(#acts == 0)

    local picked = #Core.PickedList(draft.picks)
    page.pickCount:SetText(("%d picked, up to %d"):format(picked, Core.MaxActivities()))
    page.pickCount:SetTextColor(color(picked > Core.MaxActivities() and UI.BAD or UI.MUTED))

    for _, c in ipairs(page.chips) do c.refresh() end
    local solo = not Core.InHomeGroup()
    for _, c in ipairs(page.roleChips) do c:SetShown(solo) end
    page.groupRoles:SetShown(not solo)
    page.newPlayer.refresh()
    if note.box == nil then attachNote() end -- after combat, or once the game's tab closes
    page.noteMissing:SetShown(note.box == nil)
    for _, t in ipairs(page.noteHolder.frame) do t:SetShown(note.box == nil) end
    page.noteMissing:SetText(InCombatLockdown() and "The note box comes back after combat."
        or gameListingShown() and "The note box is in the game's own listing tab right now."
        or "The note box comes from the game's panel, which isn't loaded right now.")

    local ok, why = Core.CheckListing(draft)
    if foreign then ok, why = false, "Change this listing in the game's panel (Options)." end
    local words, hex = statusText(active)
    if not ok and why then words, hex = why, UI.WARN end
    if posting then words, hex = "Sending...", UI.MUTED end
    page.status:SetText(words)
    page.status:SetTextColor(color(hex))
    -- Beside the window's Role Check button when it shows (Browser.lua).
    local roleCheck = ns.Browser.GetFrame().roleCheck
    local left = roleCheck and roleCheck:IsShown() and (k.PAD + roleCheck:GetWidth() + 10) or k.PAD
    -- Its right edge stops at the buttons, so big text sizes get room; it
    -- sits mid-footer, where a wrapped second line still fits.
    page.status:ClearAllPoints()
    page.status:SetPoint("LEFT", page, "BOTTOMLEFT", left, k.FOOTER / 2)
    page.status:SetPoint("RIGHT", active and page.remove or page.post, "LEFT", -12, 0)

    page.post:setLabel(active and "Update listing" or (solo and "List yourself" or "List your group"))
    k.setEnabled(page.post, ok and not posting)
    page.remove:SetShown(active ~= nil)
    k.setEnabled(page.remove, active ~= nil and Core.CanEditListing() and not posting)
end

local function refresh()
    ns.Refresh()
end

---------------------------------------------------------------------------
-- Actions
---------------------------------------------------------------------------

-- Wait for the game's answer; if it never comes, let the buttons work again.
local function waitForGame()
    posting = true
    postGen = postGen + 1
    local gen = postGen
    C_Timer.After(6, function()
        if posting and gen == postGen then
            posting = false
            refresh()
        end
    end)
end

local function post()
    local ok, why = Core.PostListing(draft)
    if not ok then
        if why then ns.Print(why) end
        refresh()
        return
    end
    db().listMood = draft.mood
    waitForGame()
    refresh()
end

local function remove()
    if Core.RemoveListing() then waitForGame() end
    refresh()
end

-- The game says your listing changed (yours, or your leader's).
function Listing.OnEntryUpdate()
    local mine = posting
    posting = false
    if mine and Core.HasListing() and open then
        -- Listed: back to the list, where you show at the top.
        Listing.Close()
        return
    end
    if not Core.HasListing() then loaded = false end
    refresh()
end

---------------------------------------------------------------------------
-- Building the page
---------------------------------------------------------------------------

local function categoryMenu(owner)
    kit().menu(owner, function(root)
        local cats = Core.ListingCategories()
        if #cats == 0 then
            root:CreateTitle("Nothing to list for right now")
            return
        end
        for _, c in ipairs(cats) do
            root:CreateRadio(c.name, function() return draft.categoryID == c.id end, function()
                if draft.categoryID ~= c.id then
                    draft.categoryID = c.id
                    draft.picks = {}
                    offset = 0
                end
                refresh()
            end, c.id)
        end
    end)
end

local function makeRow(parent, i)
    local k = kit()
    local b = CreateFrame("Button", nil, parent)
    b:SetHeight(k.ROW_H)
    b:SetPoint("TOPLEFT", 0, -(i - 1) * k.ROW_H)
    b:SetPoint("RIGHT", parent, "RIGHT", -(k.SCROLLBAR + 6), 0)
    local hover = UI.fill(b, "BACKGROUND", UI.SURFACE2)
    hover:SetAllPoints()
    hover:Hide()
    local frameBox = CreateFrame("Frame", nil, b)
    frameBox:SetSize(14, 14)
    frameBox:SetPoint("LEFT", 8, 0)
    b.box = UI.fill(frameBox, "BACKGROUND", UI.SURFACE)
    b.box:SetAllPoints()
    UI.border(frameBox, UI.LINE2)
    -- The game's check mark, tinted dark on the orange box (our fonts have no
    -- check mark glyph).
    b.tick = frameBox:CreateTexture(nil, "ARTWORK")
    b.tick:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
    b.tick:SetSize(18, 18)
    b.tick:SetPoint("CENTER", 0, 0)
    b.tick:SetDesaturated(true)
    b.tick:SetVertexColor(color(UI.ON_ACCENT))
    b.name = UI.text(b, "body", 12.5, UI.INK)
    b.name:SetPoint("LEFT", 32, 0)
    b.levels = UI.text(b, "mono", 11, UI.MUTED, "RIGHT")
    b.levels:SetPoint("RIGHT", -8, 0)
    b:SetScript("OnEnter", function() hover:Show() end)
    b:SetScript("OnLeave", function() hover:Hide() end)
    b:SetScript("OnClick", function(self)
        if not self.id then return end
        draft.picks[self.id] = (not draft.picks[self.id]) or nil
        refresh()
    end)
    b:EnableMouseWheel(true)
    b:SetScript("OnMouseWheel", function(_, delta) parent:GetScript("OnMouseWheel")(parent, delta) end)
    return b
end

local function build()
    local k = kit()
    local f = ns.Browser.GetFrame()
    page = CreateFrame("Frame", nil, f)
    -- Under the header rule, like the list page (Browser.lua).
    local shift = f.headerShift or 0
    page:SetPoint("TOPLEFT", 0, -shift)
    page:SetPoint("BOTTOMRIGHT")
    page:Hide()
    page.chips = {}
    page.roleChips = {}
    local PAD, SIDEBAR = k.PAD, k.SIDEBAR

    -- Left: category, mood, roles, new player friendly.
    local side = CreateFrame("Frame", nil, page)
    side:SetPoint("TOPLEFT", 0, k.TOOLBAR_Y + 4)
    side:SetPoint("BOTTOMLEFT", 0, k.FOOTER)
    side:SetWidth(SIDEBAR)
    local sideLine = UI.fill(page, "BORDER", UI.LINE)
    sideLine:SetPoint("TOPLEFT", side, "TOPRIGHT", 0, -4)
    sideLine:SetPoint("BOTTOMLEFT", side, "BOTTOMRIGHT", 0, 0)
    sideLine:SetWidth(1)

    local y = -4
    k.heading(side, "List for", y)
    y = y - UI.px(18)
    page.category = k.menuButton(side, SIDEBAR - 2 * PAD, categoryMenu)
    page.category:SetPoint("TOPLEFT", PAD, y)

    y = y - UI.px(38)
    k.heading(side, "Mood", y)
    y = y - UI.px(18)
    local x = PAD
    for i, m in ipairs(Core.MOODS) do
        local c = UI.chip(side, Core.MoodName(m.value), function() return draft.mood == m.value end, function()
            draft.mood = m.value
            refresh()
        end)
        if i == 3 then
            x = PAD
            y = y - c:GetHeight() - 4 -- a chip row
        end
        c:SetWidth(k.CHIP2)
        c:SetPoint("TOPLEFT", x, y)
        x = x + k.CHIP2 + 4
        page.chips[#page.chips + 1] = c
    end

    y = y - UI.px(34)
    k.heading(side, "Your roles", y)
    y = y - UI.px(18)
    x = PAD
    for _, role in ipairs(Core.ROLE_ORDER) do
        local c = UI.chip(side, k.ROLE_NAMES[role], function() return draft.roles[role] end, function(on)
            draft.roles[role] = on or nil
            refresh()
        end)
        c:SetWidth(k.CHIP3)
        c:SetPoint("TOPLEFT", x, y)
        x = x + k.CHIP3 + 4
        page.chips[#page.chips + 1] = c
        page.roleChips[#page.roleChips + 1] = c
    end
    page.groupRoles = UI.text(side, "body", 11.5, UI.MUTED)
    page.groupRoles:SetPoint("TOPLEFT", PAD, y)
    page.groupRoles:SetWidth(SIDEBAR - 2 * PAD)
    page.groupRoles:SetText("Your group shows the roles it still needs.")

    y = y - UI.px(36)
    page.newPlayer = UI.toggle(side, "New player friendly", SIDEBAR - 2 * PAD,
        function() return draft.newPlayer end,
        function(on)
            draft.newPlayer = on
            refresh()
        end)
    page.newPlayer:SetPoint("TOPLEFT", PAD, y)

    local help = UI.text(side, "body", 11, UI.DIM)
    help:SetPoint("BOTTOMLEFT", PAD, 10)
    help:SetWidth(SIDEBAR - 2 * PAD)
    help:SetText("Your listing shows to everyone searching for these dungeons.")

    -- Right: the dungeons, then the note.
    local area = CreateFrame("Frame", nil, page)
    area:SetPoint("TOPLEFT", SIDEBAR + 8, k.TOOLBAR_Y + 4)
    area:SetPoint("BOTTOMRIGHT", -PAD, k.FOOTER)

    local title = UI.text(area, "bodyBold", 10.5, UI.ACCENT)
    title:SetPoint("TOPLEFT", 0, -4)
    title:SetText(("Dungeons"):upper())
    page.pickCount = UI.text(area, "body", 11, UI.MUTED, "RIGHT")
    page.pickCount:SetPoint("TOPRIGHT", 0, -4)
    local headLine = UI.fill(area, "BORDER", UI.LINE)
    headLine:SetPoint("TOPLEFT", 0, -20); headLine:SetPoint("TOPRIGHT", 0, -20); headLine:SetHeight(1)

    local body = CreateFrame("Frame", nil, area)
    body:SetPoint("TOPLEFT", 0, -22)
    body:SetPoint("BOTTOMRIGHT", 0, NOTE_H + 30)
    body:EnableMouseWheel(true)
    body:SetScript("OnMouseWheel", function(_, delta)
        offset = offset - delta * 3
        clampOffset()
        Listing.Render()
    end)
    local bodyHeight = f:GetHeight() - shift - k.FOOTER + (k.TOOLBAR_Y + 4) - 22 - (NOTE_H + 30)
    for i = 1, math.floor(bodyHeight / k.ROW_H) do rows[i] = makeRow(body, i) end

    local scroll = CreateFrame("Slider", nil, body)
    scroll:SetOrientation("VERTICAL")
    scroll:SetPoint("TOPRIGHT", 0, 0)
    scroll:SetPoint("BOTTOMRIGHT", 0, 0)
    scroll:SetWidth(k.SCROLLBAR)
    UI.fill(scroll, "BACKGROUND", UI.SURFACE):SetAllPoints()
    local thumb = UI.fill(scroll, "OVERLAY", UI.CONTROL)
    thumb:SetSize(k.SCROLLBAR, 40)
    scroll:SetThumbTexture(thumb)
    scroll:SetValueStep(1)
    scroll:SetObeyStepOnDrag(true)
    scroll:SetMinMaxValues(0, 0)
    scroll:SetScript("OnValueChanged", function(_, value, user)
        if not user then return end
        local v = math.floor(value + 0.5)
        if v ~= offset then
            offset = v
            Listing.Render()
        end
    end)
    page.scroll = scroll

    page.empty = UI.text(body, "body", 12.5, UI.MUTED, "CENTER")
    page.empty:SetPoint("TOP", 0, -60)
    page.empty:SetWidth(360)
    page.empty:SetText("Nothing to list for in this category at your level.")

    local noteTitle = UI.text(area, "bodyBold", 10.5, UI.ACCENT)
    noteTitle:SetPoint("BOTTOMLEFT", 0, NOTE_H + 8)
    noteTitle:SetText(("Note"):upper())
    local noteHint = UI.text(area, "body", 11, UI.DIM)
    noteHint:SetPoint("LEFT", noteTitle, "RIGHT", 8, 0)
    noteHint:SetText("optional, what you're after")
    local holder = CreateFrame("Frame", nil, area)
    page.noteArea = area
    holder:SetPoint("BOTTOMLEFT", 0, 4)
    holder:SetSize(428, NOTE_H)
    -- Our frame shows only while the game's box (which has its own) is away.
    holder.frame = { UI.fill(holder, "BACKGROUND", UI.SURFACE) }
    holder.frame[1]:SetAllPoints()
    for _, edge in ipairs(UI.border(holder, UI.LINE2)) do holder.frame[#holder.frame + 1] = edge end
    page.noteHolder = holder
    page.noteMissing = UI.text(holder, "body", 11.5, UI.MUTED, "CENTER")
    page.noteMissing:SetPoint("CENTER")
    page.noteMissing:SetWidth(420)
    page.noteMissing:SetText("The note box comes from the game's panel, which isn't loaded right now.")

    -- Footer
    local footLine = UI.fill(page, "BORDER", UI.LINE)
    footLine:SetPoint("BOTTOMLEFT", 1, k.FOOTER); footLine:SetPoint("BOTTOMRIGHT", -1, k.FOOTER); footLine:SetHeight(1)
    page.status = UI.text(page, "body", 11.5, UI.MUTED) -- placed in Render
    page.post = UI.button(page, "List yourself", function() post() end, true)
    page.post:SetPoint("BOTTOMRIGHT", -PAD, 10)
    page.remove = UI.button(page, "Remove listing", function() remove() end)
    page.remove:SetPoint("RIGHT", page.post, "LEFT", -8, 0)
end

---------------------------------------------------------------------------
-- Opening and closing
---------------------------------------------------------------------------

function Listing.IsOpen()
    return open
end

function Listing.Open()
    -- The game's own listing tab holds the note box while it shows; close
    -- the game's panel so the box can come here (never in combat). First, as
    -- a Huddle docked beside the panel closes with it.
    if gameListingShown() and not InCombatLockdown() and LFGParentFrame then HideUIPanel(LFGParentFrame) end
    if not ns.Browser.IsShown() then ns.Browser.Show() end
    local f = ns.Browser.GetFrame()
    if not page then build() end
    loadDraft()
    open = true
    offset = 0
    f.browse:Hide()
    page:Show()
    if not attachNote() then note.box = nil end
    UI.Refont()
    refresh()
end

function Listing.Close()
    if not open then return end
    open = false
    detachNote()
    if page then page:Hide() end
    local f = ns.Browser.GetFrame()
    if f then f.browse:Show() end
    refresh()
end

-- The Huddle window closed: put the note box back, and start on the list
-- next time.
function Listing.OnWindowHidden()
    if open then Listing.Close() end
end

-- The game's own listing tab opened: it needs its note box back.
function Listing.OnGameListingShown()
    if open then Listing.Close() end
end

-- For tests.
function Listing.GetPage() return page end
function Listing.GetDraft() return draft end
function Listing.GetRows() return rows end
function Listing.ResetDraft()
    loaded = false
    draft.picks, draft.mood = {}, nil
end
