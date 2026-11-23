-- Widget kit: flat, themed controls built from plain frames and one 1x1
-- texture. Shared by Fettle_Options and the standalone builds (the build
-- copies this file into each standalone zip as Shared/Kit.lua), so it only
-- talks to the outside through Kit.theme and Kit.setFont, which the loader
-- sets:
--
--   Kit.theme = function() return <theme table> end
--   Kit.setFont = function(fontString, which, size) end
--
-- Every widget remembers how to restyle itself; Kit.Restyle() runs that for
-- all of them after THEME_CHANGED. Controls read and write settings through
-- get/set functions, so the kit never knows where settings live.

local _, ns = ...

local Kit = {}
ns.Kit = Kit

local WHITE = "Interface\\Buttons\\WHITE8x8"

Kit.theme = function() return nil end
Kit.setFont = function(fs, _, size) fs:SetFont(STANDARD_TEXT_FONT, size or 12, "") end

local styled = setmetatable({}, { __mode = "k" }) -- [widget] = restyle function

local function c(token, alpha)
    local t = Kit.theme()
    local col = t and t[token] or { 1, 1, 1, 1 }
    return col[1], col[2], col[3], alpha or col[4] or 1
end
Kit.color = c

local function remember(widget, fn)
    styled[widget] = fn
    fn()
    return widget
end

function Kit.Restyle()
    for _, fn in pairs(styled) do fn() end
end

---------------------------------------------------------------------------
-- Basics
---------------------------------------------------------------------------

function Kit.Fill(parent, token, layer, alpha)
    local t = parent:CreateTexture(nil, layer or "BACKGROUND")
    t:SetTexture(WHITE)
    remember(t, function() t:SetVertexColor(c(token, alpha)) end)
    return t
end

-- A 1px border (theme edge width) from four textures.
function Kit.Border(parent, token)
    local sides = {}
    for i = 1, 4 do
        local s = parent:CreateTexture(nil, "BORDER")
        s:SetTexture(WHITE)
        sides[i] = s
    end
    sides[1]:SetPoint("TOPLEFT"); sides[1]:SetPoint("TOPRIGHT")
    sides[2]:SetPoint("BOTTOMLEFT"); sides[2]:SetPoint("BOTTOMRIGHT")
    sides[3]:SetPoint("TOPLEFT"); sides[3]:SetPoint("BOTTOMLEFT")
    sides[4]:SetPoint("TOPRIGHT"); sides[4]:SetPoint("BOTTOMRIGHT")
    sides.token = token
    remember(sides, function()
        local t = Kit.theme()
        local edge = t and t.edge or 1
        for i = 1, 4 do
            sides[i]:SetVertexColor(c(sides.token))
            if i <= 2 then sides[i]:SetHeight(edge) else sides[i]:SetWidth(edge) end
        end
    end)
    return sides
end

-- which: "body", "bodyBold", "head", "mono"; token: a text colour.
function Kit.Text(parent, which, size, token, justify)
    local fs = parent:CreateFontString(nil, "OVERLAY")
    fs:SetJustifyH(justify or "LEFT")
    fs.token = token or "text"
    remember(fs, function()
        Kit.setFont(fs, which or "body", size or 12)
        fs:SetTextColor(c(fs.token))
    end)
    return fs
end

function Kit.Header(parent, words)
    local fs = Kit.Text(parent, "head", 15, "text")
    fs:SetText(words)
    return fs
end

---------------------------------------------------------------------------
-- Window
---------------------------------------------------------------------------

-- A movable flat window with a title bar and close button; Esc closes it.
function Kit.Window(name, title, width, height)
    local f = CreateFrame("Frame", name, UIParent)
    f:SetSize(width, height)
    f:SetPoint("CENTER")
    f:SetFrameStrata("DIALOG")
    f:SetToplevel(true)
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    Kit.Fill(f, "bg"):SetAllPoints()
    Kit.Border(f, "line2")
    local bar = Kit.Fill(f, "surface", "BORDER")
    bar:SetPoint("TOPLEFT", 1, -1)
    bar:SetPoint("TOPRIGHT", -1, -1)
    bar:SetHeight(28)
    f.title = Kit.Text(f, "head", 14, "text")
    f.title:SetPoint("TOPLEFT", 12, -8)
    f.title:SetText(title)
    f.close = Kit.Button(f, "×", function() f:Hide() end, { width = 28, plain = true })
    f.close:SetPoint("TOPRIGHT", -1, -1)
    if name then table.insert(UISpecialFrames, name) end
    f:Hide()
    return f
end

-- A vertical scroll area; returns the scroll frame and its content frame
-- (set the content's height after filling it).
function Kit.Scroll(parent)
    local scroll = CreateFrame("ScrollFrame", nil, parent)
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(1, 1)
    scroll:SetScrollChild(content)
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", function(self, delta)
        local max = math.max(0, content:GetHeight() - self:GetHeight())
        local v = math.min(max, math.max(0, self:GetVerticalScroll() - delta * 40))
        self:SetVerticalScroll(v)
    end)
    scroll:SetScript("OnSizeChanged", function(self, w) content:SetWidth(w) end)
    return scroll, content
end

---------------------------------------------------------------------------
-- Controls
---------------------------------------------------------------------------

-- opts: width, primary (accent button), plain (no box), tooltip.
function Kit.Button(parent, label, onClick, opts)
    opts = opts or {}
    local b = CreateFrame("Button", nil, parent)
    b:SetHeight(opts.height or 24)
    local bg = not opts.plain and Kit.Fill(b, opts.primary and "accent" or "surface2") or nil
    if bg then bg:SetAllPoints() end
    local border = not opts.plain and Kit.Border(b, opts.primary and "accent" or "line2") or nil
    b.label = Kit.Text(b, "bodyBold", opts.plain and 16 or 12, opts.primary and "onAccent" or (opts.plain and "muted" or "text"), "CENTER")
    b.label:SetPoint("CENTER")
    function b:SetLabel(words)
        self.label:SetText(words)
        if not opts.width then self:SetWidth(math.max(24, 24 + self.label:GetStringWidth())) end
    end
    b:SetLabel(label)
    if opts.width then b:SetWidth(opts.width) end
    local function hover(on)
        if bg then
            bg:SetVertexColor(c(on and (opts.primary and "accentHi" or "line") or (opts.primary and "accent" or "surface2")))
        else
            b.label:SetTextColor(c(on and "text" or "muted"))
        end
    end
    b:SetScript("OnClick", function(self, button) if onClick then onClick(self, button) end end)
    b:SetScript("OnEnter", function(self)
        hover(true)
        if opts.tooltip then Kit.ShowTip(self, opts.tooltip) end
    end)
    b:SetScript("OnLeave", function() hover(false); Kit.HideTip() end)
    b.border = border
    return b
end

-- An on/off switch with a label. get() -> bool, set(bool).
function Kit.Toggle(parent, label, get, set, width)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(width or 300, 22)
    local track = b:CreateTexture(nil, "BACKGROUND")
    track:SetTexture(WHITE)
    track:SetSize(28, 14)
    track:SetPoint("LEFT")
    local knob = b:CreateTexture(nil, "ARTWORK")
    knob:SetTexture(WHITE)
    knob:SetSize(10, 10)
    b.label = Kit.Text(b, "body", 12.5, "text")
    b.label:SetPoint("LEFT", 38, 0)
    b.label:SetPoint("RIGHT")
    b.label:SetText(label)
    function b:Refresh()
        local on = get() and true or false
        track:SetVertexColor(c(on and "accent" or "line2"))
        knob:ClearAllPoints()
        knob:SetPoint("LEFT", track, "LEFT", on and 16 or 2, 0)
        knob:SetVertexColor(c(on and "onAccent" or "muted"))
    end
    b:SetScript("OnClick", function(self)
        set(not get())
        self:Refresh()
    end)
    remember(b, function() b:Refresh() end)
    return b
end

-- A number slider with a label and value. opts: min, max, step, format.
function Kit.Slider(parent, label, get, set, opts)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(opts.width or 300, 40)
    f.label = Kit.Text(f, "body", 12.5, "text")
    f.label:SetPoint("TOPLEFT")
    f.label:SetText(label)
    f.value = Kit.Text(f, "mono", 11, "muted", "RIGHT")
    f.value:SetPoint("TOPRIGHT")
    local s = CreateFrame("Slider", nil, f)
    s:SetOrientation("HORIZONTAL")
    s:SetPoint("BOTTOMLEFT", 0, 4)
    s:SetPoint("BOTTOMRIGHT", 0, 4)
    s:SetHeight(12)
    s:SetMinMaxValues(opts.min, opts.max)
    s:SetValueStep(opts.step or 1)
    s:SetObeyStepOnDrag(true)
    local track = Kit.Fill(s, "line2")
    track:SetPoint("LEFT"); track:SetPoint("RIGHT"); track:SetHeight(4)
    local thumb = s:CreateTexture(nil, "ARTWORK")
    thumb:SetTexture(WHITE)
    thumb:SetSize(10, 14)
    s:SetThumbTexture(thumb)
    remember(thumb, function() thumb:SetVertexColor(c("accent")) end)
    local fmt = opts.format or "%s"
    local quiet = false
    function f:Refresh()
        quiet = true
        s:SetValue(get())
        quiet = false
        f.value:SetText(fmt:format(get()))
    end
    s:SetScript("OnValueChanged", function(_, v)
        if quiet then return end
        local step = opts.step or 1
        v = math.floor(v / step + 0.5) * step
        set(v)
        f.value:SetText(fmt:format(v))
    end)
    f.slider = s
    f:Refresh()
    return f
end

-- A one-line text box. onCommit(text) on Enter or focus loss.
function Kit.Input(parent, width, onCommit, opts)
    opts = opts or {}
    local box = CreateFrame("EditBox", nil, parent)
    box:SetSize(width, 22)
    box:SetAutoFocus(false)
    box:SetTextInsets(6, 6, 0, 0)
    box:SetMaxLetters(opts.maxLetters or 64)
    Kit.Fill(box, "surface"):SetAllPoints()
    Kit.Border(box, "line2")
    remember(box, function()
        Kit.setFont(box, opts.mono and "mono" or "body", 12)
        box:SetTextColor(c("text"))
    end)
    box:SetScript("OnEnterPressed", function(self)
        self:ClearFocus()
    end)
    box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    box:SetScript("OnEditFocusLost", function(self)
        if onCommit then onCommit(self:GetText()) end
    end)
    return box
end

-- A picker: a button showing the current choice; clicking lists the
-- choices. choices() -> { { value = v, text = "..." }, ... }.
local popup
local function ensurePopup()
    if popup then return popup end
    popup = CreateFrame("Frame", nil, UIParent)
    popup:SetFrameStrata("FULLSCREEN_DIALOG")
    popup:SetClampedToScreen(true)
    popup:EnableMouse(true)
    Kit.Fill(popup, "surface"):SetAllPoints()
    Kit.Border(popup, "line2")
    popup.rows = {}
    popup:Hide()
    return popup
end

function Kit.Dropdown(parent, label, choices, get, set, width)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(width or 300, 44)
    f.label = Kit.Text(f, "body", 12.5, "text")
    f.label:SetPoint("TOPLEFT")
    f.label:SetText(label)
    local function textFor(value)
        for _, ch in ipairs(choices()) do
            if ch.value == value then return ch.text end
        end
        return tostring(value)
    end
    local button
    button = Kit.Button(f, "", function()
        local p = ensurePopup()
        if p:IsShown() and p.owner == button then p:Hide() return end
        local list = choices()
        for i, ch in ipairs(list) do
            local row = p.rows[i]
            if not row then
                row = Kit.Button(p, "", nil, { height = 22 })
                p.rows[i] = row
            end
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", 1, -1 - (i - 1) * 22)
            row:SetPoint("TOPRIGHT", -1, -1 - (i - 1) * 22)
            row:SetLabel(ch.text)
            row:SetScript("OnClick", function()
                p:Hide()
                set(ch.value)
                f:Refresh()
            end)
            row:Show()
        end
        for i = #list + 1, #p.rows do p.rows[i]:Hide() end
        p.owner = button
        p:SetSize(button:GetWidth(), #list * 22 + 2)
        p:ClearAllPoints()
        p:SetPoint("TOPLEFT", button, "BOTTOMLEFT", 0, -2)
        p:Show()
    end, { width = width or 300 })
    button:SetPoint("BOTTOMLEFT")
    f.button = button
    function f:Refresh() button:SetLabel(textFor(get())) end
    f:Refresh()
    f:SetScript("OnHide", function() if popup and popup.owner == button then popup:Hide() end end)
    return f
end

function Kit.ShowTip(owner, words)
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    GameTooltip:SetText(words, 1, 1, 1, 1, true)
    GameTooltip:Show()
end

function Kit.HideTip()
    GameTooltip:Hide()
end

---------------------------------------------------------------------------
-- Pages described as data
---------------------------------------------------------------------------

-- Lay out a list of controls top to bottom in `parent` and return the
-- height used. Each entry:
--   { type = "header", text = "..." }
--   { type = "text", text = "..." }
--   { type = "toggle", label = "...", key = "a.b" }
--   { type = "slider", label = "...", key = "...", min, max, step, format }
--   { type = "dropdown", label = "...", key = "...", choices = {...} or fn }
--   { type = "button", label = "...", onClick = fn }
-- `key` is a dotted path into db() (a function, so a profile change is
-- picked up); get/set functions may be given instead. changed(key, value)
-- runs after every write.
local function path(db, key)
    local t = db
    local parts = {}
    for part in key:gmatch("[^%.]+") do parts[#parts + 1] = part end
    for i = 1, #parts - 1 do t = t[parts[i]] end
    return t, parts[#parts]
end

function Kit.Render(parent, entries, db, changed)
    local y, width = 0, math.max(200, (parent:GetWidth() or 0) - 24)
    local controls = {}
    for i, e in ipairs(entries) do
        local get, set = e.get, e.set
        if e.key and not get then
            get = function() local t, k = path(db(), e.key) return t[k] end
            set = function(v)
                local t, k = path(db(), e.key)
                t[k] = v
                if changed then changed(e.key, v) end
            end
        end
        local w, h
        if e.type == "header" then
            w = Kit.Header(parent, e.text)
            h = 26
            if y > 0 then y = y + 10 end
        elseif e.type == "text" then
            w = Kit.Text(parent, "body", 12, "muted")
            w:SetWidth(width)
            w:SetText(e.text)
            h = math.max(16, (w:GetStringHeight() or 16)) + 6
        elseif e.type == "toggle" then
            w, h = Kit.Toggle(parent, e.label, get, set, width), 26
        elseif e.type == "slider" then
            w, h = Kit.Slider(parent, e.label, get, set, { min = e.min, max = e.max, step = e.step, format = e.format, width = math.min(width, 320) }), 46
        elseif e.type == "dropdown" then
            local choices = type(e.choices) == "function" and e.choices or function() return e.choices end
            w, h = Kit.Dropdown(parent, e.label, choices, get, set, math.min(width, 260)), 50
        elseif e.type == "button" then
            w, h = Kit.Button(parent, e.label, e.onClick, { primary = e.primary }), 30
        end
        if w then
            w:SetPoint("TOPLEFT", 12 + (e.indent or 0), -y)
            controls[i] = w
            y = y + h
        end
    end
    return y, controls
end
