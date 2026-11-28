-- Fathom_QoL: the fishing sessions window (roadmap 5.13). One row per
-- session, newest first: when, where it mostly was, how long, casts,
-- catches and fish per hour; a click shows that session's catches, its
-- totals per item at the top. A session is deleted from its row (a second
-- click confirms). A filter shows this character's sessions or every
-- character's. Opened from the fishing bar or /fathom fishing, which works
-- with the helper off too, so old sessions can still be read. Built the
-- first time it opens.

local _, ns = ...
local host = ns.host
local L = ns.L
local Log = ns.FishLog

local List = {}
ns.FishingList = List

local WIDTH, HEIGHT, PAD, ROW = 620, 440, 14, 22
local CONFIRM = 3 -- seconds a delete waits for its second click

local frame
local rows = {}
local viewing      -- the session shown in detail, or nil for the list
local armedDelete  -- the session whose delete waits for a second click

local function db() return host:GetDB() end

-- "1 h 05 min", "12 min", "40 s".
function List.Duration(secs)
    secs = math.floor(secs or 0)
    if secs < 60 then return L["%d s"]:format(secs) end
    local m = math.floor(secs / 60)
    if m < 60 then return L["%d min"]:format(m) end
    return L["%d h %02d min"]:format(math.floor(m / 60), m % 60)
end

local function placeText(p)
    if type(p) ~= "table" then return "" end
    local zone, sub = p[2] or "", p[3] or ""
    if sub ~= "" and zone ~= "" and sub ~= zone then return sub .. ", " .. zone end
    return zone ~= "" and zone or sub
end

local function itemText(id)
    local name = Fathom.Secret.Plain(C_Item.GetItemInfo(id))
    return type(name) == "string" and name or (L["Item %d"]):format(id)
end

-- Only the rows in view exist (VISIBLE of them, made once): a session can
-- hold thousands of catches, so each paint fills the same rows from the
-- item at the scroll offset on.
local VISIBLE = math.floor((HEIGHT - 2 * PAD - 52) / ROW)
local offset = 0
local items = { n = 0 } -- what the view lists now: the count and how to draw item i
local listed = {}       -- the list view's sessions, newest first
local totals = {}       -- the session view's totals per item

local function makeRow(i)
    local K = host:Kit()
    local r = CreateFrame("Button", nil, frame.body)
    r:SetHeight(ROW)
    r:SetPoint("TOPLEFT", 0, -(i - 1) * ROW)
    r:SetPoint("TOPRIGHT", -12, -(i - 1) * ROW)
    r.hover = K.fill(r, "BACKGROUND", "surface2")
    r.hover:SetAllPoints()
    r.hover:Hide()
    r.icon = r:CreateTexture(nil, "ARTWORK")
    r.icon:SetSize(ROW - 4, ROW - 4)
    r.icon:SetPoint("LEFT", 2, 0)
    r.cols = {}
    r:SetScript("OnEnter", function() r.hover:Show() end)
    r:SetScript("OnLeave", function() r.hover:Hide() end)
    r:SetScript("OnClick", function()
        if r.session then List.Show(r.session) end
    end)
    return r
end

-- A row's delete button, made the first time a session row needs one.
local function deleteButton(r)
    if not r.del then
        r.del = host:Kit().glyphButton(r, "\195\151", 18, function() List.DeleteRow(r) end)
        r.del:SetPoint("RIGHT", -2, 0)
    end
    return r.del
end

local function col(r, n, x, w, justify)
    local fs = r.cols[n]
    if not fs then
        fs = host:Kit().text(r, n == 1 and "mono" or "body", 11.5, "text", justify or "LEFT")
        r.cols[n] = fs
    end
    fs:ClearAllPoints()
    fs:SetPoint("LEFT", r, "LEFT", x, 0)
    fs:SetWidth(w)
    fs:SetJustifyH(justify or "LEFT")
    fs:Show()
    return fs
end

local function clear(r)
    r.session, r.char = nil, nil
    for _, fs in pairs(r.cols) do fs:Hide() end
    r.icon:Hide()
    if r.del then r.del:Hide() end
    r:Show()
    return r
end

local function tint(r, token)
    for _, fs in pairs(r.cols) do fs:SetTextColor(host:Color(token)) end
end

-- The list view: item 1 is the column heads, then one item per session.
local function drawListItem(r, i)
    if i == 1 then
        col(r, 1, 4, 120):SetText(L["When"])
        col(r, 2, 128, 170):SetText(L["Where"])
        col(r, 3, 302, 70, "RIGHT"):SetText(L["How long"])
        col(r, 4, 376, 44, "RIGHT"):SetText(L["Casts"])
        col(r, 5, 424, 54, "RIGHT"):SetText(L["Catches"])
        col(r, 6, 482, 60, "RIGHT"):SetText(L["Per hour"])
        return tint(r, "muted")
    end
    local e = listed[i - 1]
    local s = e.session
    r.session, r.char = s, e.char
    col(r, 1, 4, 120):SetText(date("%Y-%m-%d %H:%M", s.start or 0))
    local where = placeText(Log.MainPlace(s))
    if db().fishingListAll then where = where .. " (" .. (e.char:match("^[^-]+") or e.char) .. ")" end
    col(r, 2, 128, 170):SetText(where)
    col(r, 3, 302, 70, "RIGHT"):SetText(List.Duration(Log.Length(s)))
    col(r, 4, 376, 44, "RIGHT"):SetText(tostring(s.casts or 0))
    col(r, 5, 424, 54, "RIGHT"):SetText(tostring(Log.CatchCount(s)))
    local ph = Log.PerHour(s)
    col(r, 6, 482, 60, "RIGHT"):SetText(ph and ("%.1f"):format(ph) or "-")
    tint(r, "text")
    local del = deleteButton(r)
    del:Show()
    del:setLabel(armedDelete == s and L["Delete?"] or "\195\151")
end

-- The session view: its totals per item, then each catch.
local function drawSessionItem(r, i)
    local s = viewing
    if i <= #totals then
        local t = totals[i]
        r.icon:SetTexture(C_Item.GetItemIconByID and C_Item.GetItemIconByID(t.itemID) or nil)
        r.icon:Show()
        col(r, 1, ROW + 4, 300):SetText(itemText(t.itemID))
        col(r, 2, 330, 60, "RIGHT"):SetText(("%d"):format(t.count))
        return tint(r, "accent")
    end
    local c = s.catches[i - #totals]
    local places = type(s.places) == "table" and s.places or {}
    r.icon:SetTexture(C_Item.GetItemIconByID and C_Item.GetItemIconByID(c[1]) or nil)
    r.icon:Show()
    col(r, 1, ROW + 4, 50):SetText(date("%H:%M", c[3] or 0))
    local count = (c[2] or 1) > 1 and (" x" .. c[2]) or ""
    col(r, 2, ROW + 58, 200):SetText(itemText(c[1]) .. count)
    col(r, 3, ROW + 262, 200):SetText(placeText(places[c[4]]))
    col(r, 4, ROW + 466, 90, "RIGHT"):SetText(c[5] and ("%.1f, %.1f"):format(c[5] * 100, c[6] * 100) or "")
    tint(r, "text")
end

local function maxOffset() return math.max(0, items.n - VISIBLE) end

-- Fill the rows in view from the offset.
local function drawRows()
    offset = math.max(0, math.min(offset, maxOffset()))
    for i = 1, VISIBLE do
        local item = offset + i
        if item <= items.n then
            if not rows[i] then rows[i] = makeRow(i) end
            items.draw(clear(rows[i]), item)
        elseif rows[i] then
            rows[i]:Hide()
        end
    end
    frame.bar:SetMinMaxValues(0, maxOffset())
    frame.bar:SetValue(offset)
    frame.bar:SetShown(maxOffset() > 0)
end

local function paintList()
    local all = db().fishingListAll
    listed = Log.List(not all and Log.Me() or nil)
    frame.back:Hide()
    frame.filter:Show()
    frame.heading:SetText(L["Fishing sessions"])
    items.n, items.draw = #listed + 1, drawListItem
    frame.empty:SetShown(#listed == 0)
    drawRows()
    return #listed
end

local function paintSession(s)
    frame.back:Show()
    frame.filter:Hide()
    frame.empty:Hide()
    frame.heading:SetText(("%s, %s"):format(date("%Y-%m-%d %H:%M", s.start or 0), placeText(Log.MainPlace(s))))
    totals = Log.Totals(s)
    if type(s.catches) ~= "table" then s.catches = {} end
    items.n, items.draw = #totals + #s.catches, drawSessionItem
    drawRows()
    return items.n
end

function List.Paint()
    if not frame or not frame:IsShown() then return end
    if viewing then return paintSession(viewing) end
    return paintList()
end

-- Scroll by n items (positive: down).
function List.Scroll(n)
    offset = offset + n
    if frame and frame:IsShown() then drawRows() end
end

function List.Show(session)
    viewing = session
    armedDelete = nil
    offset = 0
    List.Paint()
end

-- A row's delete: the first click asks (the button says so), the second
-- within CONFIRM seconds deletes.
function List.DeleteRow(r)
    local s = r.session
    if not s then return end
    if armedDelete ~= s then
        armedDelete = s
        C_Timer.After(CONFIRM, function()
            if armedDelete == s then
                armedDelete = nil
                List.Paint()
            end
        end)
    else
        armedDelete = nil
        Log.Delete(s)
    end
    List.Paint()
end

local function build()
    local K = host:Kit()
    frame = K.window("FathomFishingSessions", WIDTH, HEIGHT)
    frame.title = K.text(frame, "head", 15, "text")
    frame.title:SetPoint("TOPLEFT", PAD, -PAD)
    frame.title:SetText(L["Fishing"])
    local close = K.glyphButton(frame, "\195\151", 22, function() frame:Hide() end)
    close:SetPoint("TOPRIGHT", -8, -8)
    frame.heading = K.text(frame, "bodyBold", 12, "muted")
    frame.heading:SetPoint("TOPLEFT", PAD, -PAD - 26)
    frame.back = K.button(frame, L["Back"], function() List.Show(nil) end)
    frame.back:SetPoint("TOPRIGHT", -PAD, -PAD - 22)
    frame.filter = K.chip(frame, L["All characters"], function() return db().fishingListAll end, function(v)
        db().fishingListAll = v and true or false
        List.Paint()
    end)
    frame.filter:SetPoint("TOPRIGHT", -PAD, -PAD - 22)
    frame.body = CreateFrame("Frame", nil, frame)
    frame.body:SetPoint("TOPLEFT", PAD, -PAD - 52)
    frame.body:SetPoint("BOTTOMRIGHT", -PAD, PAD)
    frame.body:EnableMouseWheel(true)
    frame.body:SetScript("OnMouseWheel", function(_, delta) List.Scroll(-delta * 3) end)
    local bar = CreateFrame("Slider", nil, frame.body)
    bar:EnableMouse(true)
    bar:SetOrientation("VERTICAL")
    bar:SetPoint("TOPRIGHT", 0, 0)
    bar:SetPoint("BOTTOMRIGHT", 0, 0)
    bar:SetWidth(8)
    K.fill(bar, "BACKGROUND", "surface"):SetAllPoints()
    local thumb = K.fill(bar, "OVERLAY", "control")
    thumb:SetSize(8, 40)
    bar:SetThumbTexture(thumb)
    bar:SetValueStep(1)
    bar:SetObeyStepOnDrag(true)
    bar:SetScript("OnValueChanged", function(_, v, user)
        if not user then return end
        v = math.floor(v + 0.5)
        if v ~= offset then
            offset = v
            drawRows()
        end
    end)
    frame.bar = bar
    frame.empty = K.text(frame, "body", 12, "muted", "CENTER")
    frame.empty:SetPoint("CENTER", 0, 0)
    frame.empty:SetText(L["No fishing sessions yet. A session starts at your first cast with a pole on, and ends when you take the pole off."])
    frame.empty:SetWidth(WIDTH - 80)
    frame:SetScript("OnShow", function()
        if frame.filter.refresh then frame.filter.refresh() end
        List.Paint()
    end)
end

function List.Open()
    if not frame then build() end
    viewing, armedDelete, offset = nil, nil, 0
    frame:Show()
    List.Paint()
end

function List.Toggle()
    if frame and frame:IsShown() then frame:Hide() else List.Open() end
end

-- For the tests: the window and its rows.
function List.Frame() return frame end
function List.Rows() return rows end

-- /fathom fishing (the core's command, replaced once this module loads):
-- the window, or "pole" to swap the pole.
Fathom.AddCommand("fishing", "/fathom fishing [pole]",
    "open your fishing sessions, or (pole) equip your best fishing pole and back", function(rest)
        if (rest or ""):lower():match("^%s*pole%s*$") then
            ns.Fishing.SwapPole()
        elseif (rest or ""):match("%S") then
            Fathom.Usage("fishing")
        else
            List.Toggle()
        end
    end)
