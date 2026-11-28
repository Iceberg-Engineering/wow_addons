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

local function makeRow(content, i)
    local K = host:Kit()
    local r = CreateFrame("Button", nil, content)
    r:SetHeight(ROW)
    r:SetPoint("TOPLEFT", 0, -(i - 1) * ROW)
    r:SetPoint("TOPRIGHT", 0, -(i - 1) * ROW)
    r.hover = K.fill(r, "BACKGROUND", "surface2")
    r.hover:SetAllPoints()
    r.hover:Hide()
    r.icon = r:CreateTexture(nil, "ARTWORK")
    r.icon:SetSize(ROW - 4, ROW - 4)
    r.icon:SetPoint("LEFT", 2, 0)
    r.cols = {}
    r.del = K.glyphButton(r, "\195\151", 18, function() List.DeleteRow(r) end)
    r.del:SetPoint("RIGHT", -2, 0)
    r:SetScript("OnEnter", function() r.hover:Show() end)
    r:SetScript("OnLeave", function() r.hover:Hide() end)
    r:SetScript("OnClick", function()
        if r.session then List.Show(r.session) end
    end)
    return r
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

local function row(i)
    if not rows[i] then rows[i] = makeRow(frame.content, i) end
    local r = rows[i]
    r.session, r.char = nil, nil
    for _, fs in pairs(r.cols) do fs:Hide() end
    r.icon:Hide()
    r.del:Hide()
    r:Show()
    return r
end

-- The list: one row per session.
local function paintList()
    local all = db().fishingListAll
    local list = Log.List(not all and Log.Me() or nil)
    frame.back:Hide()
    frame.filter:Show()
    frame.heading:SetText(L["Fishing sessions"])
    local r = row(1)
    col(r, 1, 4, 120):SetText(L["When"])
    col(r, 2, 128, 170):SetText(L["Where"])
    col(r, 3, 302, 70, "RIGHT"):SetText(L["How long"])
    col(r, 4, 376, 44, "RIGHT"):SetText(L["Casts"])
    col(r, 5, 424, 54, "RIGHT"):SetText(L["Catches"])
    col(r, 6, 482, 60, "RIGHT"):SetText(L["Per hour"])
    for _, fs in pairs(r.cols) do fs:SetTextColor(host:Color("muted")) end
    for i, e in ipairs(list) do
        local s = e.session
        local rr = row(i + 1)
        rr.session, rr.char = s, e.char
        col(rr, 1, 4, 120):SetText(date("%Y-%m-%d %H:%M", s.start or 0))
        local where = placeText(Log.MainPlace(s))
        if all then where = where .. " (" .. (e.char:match("^[^-]+") or e.char) .. ")" end
        col(rr, 2, 128, 170):SetText(where)
        col(rr, 3, 302, 70, "RIGHT"):SetText(List.Duration(Log.Length(s)))
        col(rr, 4, 376, 44, "RIGHT"):SetText(tostring(s.casts or 0))
        col(rr, 5, 424, 54, "RIGHT"):SetText(tostring(Log.CatchCount(s)))
        local ph = Log.PerHour(s)
        col(rr, 6, 482, 60, "RIGHT"):SetText(ph and ("%.1f"):format(ph) or "-")
        for _, fs in pairs(rr.cols) do fs:SetTextColor(host:Color("text")) end
        rr.del:Show()
        rr.del:setLabel(armedDelete == s and L["Delete?"] or "\195\151")
    end
    for i = #list + 2, #rows do rows[i]:Hide() end
    frame.empty:SetShown(#list == 0)
    frame.content:SetHeight(math.max(1, (#list + 1) * ROW))
    frame.scroll:Update()
    return #list
end

-- One session: its totals per item, then each catch.
local function paintSession(s)
    frame.back:Show()
    frame.filter:Hide()
    frame.empty:Hide()
    frame.heading:SetText(("%s, %s"):format(date("%Y-%m-%d %H:%M", s.start or 0), placeText(Log.MainPlace(s))))
    local n = 0
    for _, t in ipairs(Log.Totals(s)) do
        n = n + 1
        local r = row(n)
        r.icon:SetTexture(C_Item.GetItemIconByID and C_Item.GetItemIconByID(t.itemID) or nil)
        r.icon:Show()
        col(r, 1, ROW + 4, 300):SetText(itemText(t.itemID))
        col(r, 2, 330, 60, "RIGHT"):SetText(("%d"):format(t.count))
        for _, fs in pairs(r.cols) do fs:SetTextColor(host:Color("accent")) end
    end
    local places = type(s.places) == "table" and s.places or {}
    for _, c in ipairs(type(s.catches) == "table" and s.catches or {}) do
        n = n + 1
        local r = row(n)
        r.icon:SetTexture(C_Item.GetItemIconByID and C_Item.GetItemIconByID(c[1]) or nil)
        r.icon:Show()
        col(r, 1, ROW + 4, 50):SetText(date("%H:%M", c[3] or 0))
        local count = (c[2] or 1) > 1 and (" x" .. c[2]) or ""
        col(r, 2, ROW + 58, 200):SetText(itemText(c[1]) .. count)
        col(r, 3, ROW + 262, 200):SetText(placeText(places[c[4]]))
        col(r, 4, ROW + 466, 90, "RIGHT"):SetText(c[5] and ("%.1f, %.1f"):format(c[5] * 100, c[6] * 100) or "")
        for _, fs in pairs(r.cols) do fs:SetTextColor(host:Color("text")) end
    end
    for i = n + 1, #rows do rows[i]:Hide() end
    frame.content:SetHeight(math.max(1, n * ROW))
    frame.scroll:Update()
    return n
end

function List.Paint()
    if not frame or not frame:IsShown() then return end
    if viewing then return paintSession(viewing) end
    return paintList()
end

function List.Show(session)
    viewing = session
    armedDelete = nil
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
    frame.scroll, frame.content = K.Scroll(frame)
    frame.scroll:SetPoint("TOPLEFT", PAD, -PAD - 52)
    frame.scroll:SetPoint("BOTTOMRIGHT", -PAD, PAD)
    frame.content:SetWidth(WIDTH - 2 * PAD - 12)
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
    viewing, armedDelete = nil, nil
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
