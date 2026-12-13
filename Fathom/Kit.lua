-- Widget kit: flat, themed controls built from plain frames and one 1x1
-- texture. Shared by Fathom_Options and the standalone builds (the build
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

-- A dark fallback, used when the loader sets no theme.
local FALLBACK = {
    bg = { 0.08, 0.08, 0.09, 0.95 }, surface = { 0.11, 0.11, 0.12, 1 }, surface2 = { 0.15, 0.15, 0.16, 1 },
    line = { 0.2, 0.2, 0.22, 1 }, line2 = { 0.28, 0.28, 0.3, 1 }, control = { 0.42, 0.44, 0.47, 1 }, tint = { 0.16, 0.2, 0.24, 1 },
    text = { 0.92, 0.92, 0.92, 1 }, muted = { 0.68, 0.68, 0.7, 1 }, dim = { 0.56, 0.58, 0.6, 1 },
    accent = { 1, 0.5, 0, 1 }, accentHi = { 1, 0.6, 0.2, 1 }, onAccent = { 0.1, 0.05, 0, 1 },
    warn = { 0.91, 0.76, 0.24, 1 }, bad = { 0.95, 0.42, 0.39, 1 }, good = { 0.48, 0.79, 0.44, 1 },
    edge = 1,
}
Kit.FALLBACK = FALLBACK
Kit.theme = function() return FALLBACK end
Kit.setFont = function(fs, _, size) fs:SetFont(STANDARD_TEXT_FONT, size or 12, "") end
Kit.windowScale = function() return 1 end
-- Text size in windows, apart from the window size (roadmap 2.20): every
-- font size and the heights that hold text grow with it. Layouts are
-- worked out when a window is built, so a new size shows after a /reload.
Kit.textScale = function() return 1 end
-- A height that holds text, grown with the text size (never shrunk: the
-- smaller sizes still fit the normal heights).
function Kit.px(n)
    return math.ceil(n * math.max(1, Kit.textScale()) - 0.001)
end
local function sized(size) return (size or 12) * Kit.textScale() end
Kit.sized = sized
-- Inside Fathom the core's theme drives the kit (Theme.lua loads first).
if ns.Themes and ns.Themes.WireKit then ns.Themes.WireKit(Kit) end

-- [widget] = restyle function. Frames are never freed in WoW, so widgets
-- are built once and reused, never rebuilt.
local styled = {}

-- Run a callback supplied by other code protected: an error goes to the
-- error handler and the window keeps working. Returns ok, result.
function Kit.Call(fn, ...)
    if not fn then return true end
    local ok, result = pcall(fn, ...)
    if not ok then geterrorhandler()(result) end
    return ok, result
end
local function protect(fn)
    if not fn then return nil end
    return function(...)
        local _, result = Kit.Call(fn, ...)
        return result
    end
end
Kit.protect = protect

-- A theme token ("accent"), or "RRGGBB" for a fixed colour, as r, g, b, a.
local fixed = {}
local function c(token, alpha)
    local t = Kit.theme() or FALLBACK
    local col = t[token] or FALLBACK[token]
    if not col and type(token) == "string" and token:find("^%x%x%x%x%x%x$") then
        col = fixed[token]
        if not col then
            col = { tonumber(token:sub(1, 2), 16) / 255, tonumber(token:sub(3, 4), 16) / 255, tonumber(token:sub(5, 6), 16) / 255, 1 }
            fixed[token] = col
        end
    end
    col = col or FALLBACK.text
    return col[1], col[2], col[3], alpha or col[4] or 1
end
Kit.color = c

-- A colour as "rrggbb", for |cff colour codes in chat and menu text.
function Kit.hex(token)
    local r, g, b = c(token)
    return ("%02x%02x%02x"):format(math.floor(r * 255 + 0.5), math.floor(g * 255 + 0.5), math.floor(b * 255 + 0.5))
end

local function remember(widget, fn)
    styled[widget] = fn
    fn()
    return widget
end

function Kit.Restyle()
    for _, fn in pairs(styled) do fn() end
end

-- Windows, so a window size change (UX-08) reaches the ones already built.
local windows = {}
local function scaled(f)
    windows[#windows + 1] = f
    f:SetScale(Kit.windowScale())
    return f
end
Kit.scaled = scaled

-- Rescale a frame where it stands: point offsets are in the frame's own
-- scaled units, so they are converted to keep it in the same place.
local function rescale(f, new)
    local old = f:GetScale() or 1
    if old == new then return end
    if f:GetNumPoints() == 1 then
        local point, rel, relPoint, x, y = f:GetPoint(1)
        f:ClearAllPoints()
        f:SetPoint(point, rel, relPoint, (x or 0) * old / new, (y or 0) * old / new)
    end
    f:SetScale(new)
end
Kit.Rescale = rescale

-- A new window size: open and closed windows (and an open list) rescale.
function Kit.Resize()
    local new = Kit.windowScale()
    for _, f in ipairs(windows) do rescale(f, new) end
    local list = Kit.DropdownPopup and Kit.DropdownPopup()
    if list and list:IsShown() then list:Hide() end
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

-- Recolour a border from Kit.Border (hover, selection).
function Kit.SetBorder(sides, token)
    sides.token = token
    for i = 1, 4 do sides[i]:SetVertexColor(c(token)) end
end

-- which: "body", "bodyBold", "head", "mono"; token: a text colour.
function Kit.Text(parent, which, size, token, justify)
    local fs = parent:CreateFontString(nil, "OVERLAY")
    fs:SetJustifyH(justify or "LEFT")
    fs.token = token or "text"
    fs.kitWhich, fs.kitSize = which or "body", size
    remember(fs, function()
        Kit.setFont(fs, fs.kitWhich, sized(fs.kitSize))
        fs:SetTextColor(c(fs.token))
    end)
    return fs
end

-- Set a kit text's font again before it is measured: restyles run in no
-- fixed order, so a control that sizes from its text after a font change
-- sets its texts' fonts itself first (and a text is never set or measured
-- before its font).
local function refont(fs)
    if fs and fs.kitWhich then Kit.setFont(fs, fs.kitWhich, sized(fs.kitSize)) end
end
Kit.FontAgain = refont

-- The width a text takes on one line. GetStringWidth stops at the width a
-- string was given (SetWidth or two anchors), so a label held by its
-- control would measure no wider than the control it is to size. The
-- unbounded width can come back far too small for a Battle.net name (a
-- "|K...|k" escape the game shows as the real name), where GetStringWidth is
-- right, so the larger of the two counts. (GetStringWidth is never wider than
-- the unbounded width for a string held to a width, so this changes nothing
-- for other texts.)
local function lineWidth(fs)
    local w = fs.GetUnboundedStringWidth and fs:GetUnboundedStringWidth()
    local s = fs:GetStringWidth()
    if type(w) ~= "number" then w = s end
    w = tonumber(w) or 0
    s = tonumber(s) or 0
    if s > w then w = s end
    return w
end
Kit.LineWidth = lineWidth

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
    bar:SetHeight(Kit.px(28))
    f.titleBar = bar
    f.title = Kit.Text(f, "head", 14, "text")
    f.title:SetPoint("TOPLEFT", 12, -8)
    f.title:SetText(title)
    f.close = Kit.Button(f, "×", function() f:Hide() end, { width = 28, plain = true })
    f.close:SetPoint("TOPRIGHT", -1, -1)
    if name then table.insert(UISpecialFrames, name) end
    scaled(f)
    f:Hide()
    return f
end

-- A vertical scroll area; returns the scroll frame and its content frame
-- (set the content's height after filling it, then call scroll:Update()).
-- A thin scrollbar shows whenever the content is taller than the view; drag
-- it, click the track or use the mouse wheel.
local BAR = 8
function Kit.Scroll(parent)
    local scroll = CreateFrame("ScrollFrame", nil, parent)
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(1, 1)
    scroll:SetScrollChild(content)
    local bar = CreateFrame("Slider", nil, scroll)
    bar:SetOrientation("VERTICAL")
    bar:SetPoint("TOPRIGHT", 0, 0)
    bar:SetPoint("BOTTOMRIGHT", 0, 0)
    bar:SetWidth(BAR)
    bar:EnableMouse(true)
    Kit.Fill(bar, "surface"):SetAllPoints()
    local thumb = Kit.Fill(bar, "control", "OVERLAY")
    thumb:SetSize(BAR, 40)
    bar:SetThumbTexture(thumb)
    bar:SetValueStep(1)
    bar:SetObeyStepOnDrag(true)
    bar:Hide()
    scroll.bar = bar
    local function maxScroll()
        return math.max(0, (content:GetHeight() or 0) - (scroll:GetHeight() or 0))
    end
    -- A drop-down list opened from inside the content would float where
    -- its control was (over a title bar or a side list): moving closes it.
    local function closeListInside()
        local list = Kit.DropdownPopup and Kit.DropdownPopup()
        if not (list and list:IsShown() and list.owner) then return end
        local f = list.owner
        while f do
            if f == content then list:Hide() return end
            f = f:GetParent()
        end
    end
    local quiet = false
    local function setScroll(v)
        v = math.min(maxScroll(), math.max(0, v))
        if v ~= (scroll:GetVerticalScroll() or 0) then closeListInside() end
        scroll:SetVerticalScroll(v)
        quiet = true
        bar:SetValue(v)
        quiet = false
    end
    bar:SetScript("OnValueChanged", function(_, v) if not quiet then setScroll(v) end end)
    -- Scroll to v (clamped), or just enough that top..bottom (offsets
    -- down the content) is in view.
    function scroll:ScrollTo(v) setScroll(v) end
    function scroll:ScrollIntoView(top, bottom)
        local now, view = self:GetVerticalScroll() or 0, self:GetHeight() or 0
        if top < now then
            setScroll(top)
        elseif bottom > now + view then
            setScroll(math.min(top, bottom - view))
        end
    end
    function scroll:Update()
        local max = maxScroll()
        bar:SetMinMaxValues(0, max)
        bar:SetShown(max > 0)
        local view = self:GetHeight() or 0
        local total = content:GetHeight() or 0
        if total > 0 then thumb:SetHeight(math.max(24, view * view / total)) end
        setScroll(self:GetVerticalScroll() or 0)
    end
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", function(self, delta)
        setScroll((self:GetVerticalScroll() or 0) - delta * 40)
    end)
    scroll:SetScript("OnSizeChanged", function(self, w)
        content:SetWidth(w - BAR - 4)
        self:Update()
    end)
    content:SetScript("OnSizeChanged", function() scroll:Update() end)
    return scroll, content
end

---------------------------------------------------------------------------
-- Controls
---------------------------------------------------------------------------

-- opts: width, primary (accent button), plain (no box), tooltip, template
-- (a frame template the button is made from, as InsecureActionButtonTemplate;
-- then the button has no click script of its own, and onClick is not used:
-- the template's OnClick stays, and the caller hooks PostClick. Greying
-- with Kit.SetEnabled then does not stop the template's click: the caller
-- must clear the template's attributes itself).
-- Without opts.width it is as wide as its label plus room on each side
-- (never under 24), and without opts.height at least as tall as the label;
-- a font change measures it again (fonts change live).
function Kit.Button(parent, label, onClick, opts)
    opts = opts or {}
    local b = CreateFrame("Button", nil, parent, opts.template)
    b:SetHeight(Kit.px(opts.height or 24))
    local bg = not opts.plain and Kit.Fill(b, opts.primary and "accent" or "surface2") or nil
    if bg then bg:SetAllPoints() end
    local border = not opts.plain and Kit.Border(b, opts.primary and "accent" or "control") or nil
    b.label = Kit.Text(b, "bodyBold", opts.plain and 16 or 12, opts.primary and "onAccent" or (opts.plain and "muted" or "text"), "CENTER")
    if opts.primary then Kit.OnAccent(b.label, true) end
    b.label:SetPoint("CENTER")
    function b:Fit()
        local fs = self.label
        if not opts.width then self:SetWidth(math.max(24, 24 + math.ceil(lineWidth(fs)))) end
        -- A plain glyph button (the close ×) stays square.
        if not opts.height and not opts.plain then
            self:SetHeight(math.max(Kit.px(24), math.ceil(fs:GetStringHeight() or 0) + 6))
        end
    end
    function b:SetLabel(words)
        self.label:SetText(words)
        self:Fit()
    end
    b:SetLabel(label)
    if opts.width then b:SetWidth(opts.width) end
    remember(b, function()
        refont(b.label)
        b:Fit()
    end)
    -- Measured again when shown: a font file the game loaded only as the
    -- button was made can measure wrong in that first frame (windows of
    -- their own, as the welcome prompt and the setup guide, have no
    -- layout pass of their own to catch it).
    b:SetScript("OnShow", function(self) self:Fit() end)
    local function hover(on)
        if bg then
            bg:SetVertexColor(c(on and (opts.primary and "accentHi" or "line2") or (opts.primary and "accent" or "surface2")))
            if border and not opts.primary then Kit.SetBorder(border, on and "accent" or b.borderToken or "control") end
        else
            b.label:SetTextColor(c(on and "text" or "muted"))
        end
    end
    if not opts.template then
        b:SetScript("OnClick", function(self, button)
            if self.off then return end -- greyed out (Kit.SetEnabled)
            if onClick then onClick(self, button) end
        end)
    end
    -- Greyed out (Kit.SetEnabled): no hover highlight.
    b:SetScript("OnEnter", function(self)
        if not self.off then hover(true) end
        if opts.tooltip then Kit.ShowTip(self, opts.tooltip) end
    end)
    b:SetScript("OnLeave", function(self)
        if not self.off then hover(false) end
        Kit.HideTip()
    end)
    -- Kit.SetEnabled greys it at rest, even under the pointer (R4.1
    -- review: a button greyed while the pointer was on it kept its
    -- highlight).
    b.unhover = function() hover(false) end
    b.border = border
    return b
end

-- An on/off switch with a label. get() -> bool, set(bool).
function Kit.Toggle(parent, label, get, set, width)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(width or 300, Kit.px(22))
    local track = b:CreateTexture(nil, "BACKGROUND")
    track:SetTexture(WHITE)
    track:SetSize(28, 14)
    track:SetPoint("LEFT")
    local knob = b:CreateTexture(nil, "ARTWORK")
    knob:SetTexture(WHITE)
    knob:SetSize(10, 10)
    b.label = Kit.Text(b, "body", 12.5, "text")
    b.label:SetPoint("LEFT", 38, 0)
    b.label:SetWidth((width or 300) - 38)
    b.label:SetText(label)
    -- Kit.Render: w wide, and as tall as the (wrapped) label.
    function b:Fit(w)
        if w then
            self:SetWidth(w)
            self.label:SetWidth(w - 38)
        end
        refont(self.label)
        self:SetHeight(math.max(Kit.px(22), math.ceil(self.label:GetStringHeight() or 0) + 4))
    end
    function b:Refresh()
        local on = get() and true or false
        track:SetVertexColor(c(on and "accent" or "control"))
        knob:ClearAllPoints()
        knob:SetPoint("LEFT", track, "LEFT", on and 16 or 2, 0)
        knob:SetVertexColor(c(on and "onAccent" or "text"))
    end
    function b:IsOn() return get() and true or false end
    b:SetScript("OnClick", function(self)
        if self.off then return end -- greyed out (Kit.SetEnabled)
        set(not get())
        self:Refresh()
    end)
    remember(b, function() b:Refresh() end)
    return b
end

-- A colour swatch with a label. get() -> { r, g, b, a }.
-- opts.bind() is asked on each click and returns what the change is for
-- (a target passed to set and reset), or nil to refuse; then
-- opts.locked(retry) may offer a way in and call retry() to try again.
-- set(colour, target) runs only when the colour really changes (the game's
-- picker reports on opening and on every drag); reset(target) on
-- right-click; Cancel in the picker puts back the colour it started with.
-- opts.alpha: let the picker change opacity too.
Kit.pickerOwner = nil -- the swatch the open picker belongs to
function Kit.Swatch(parent, label, get, set, opts)
    opts = opts or {}
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(opts.width or 300, Kit.px(22))
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    local edge = b:CreateTexture(nil, "BACKGROUND")
    edge:SetTexture(WHITE)
    edge:SetSize(30, 16)
    edge:SetPoint("LEFT")
    local chip = b:CreateTexture(nil, "ARTWORK")
    chip:SetTexture(WHITE)
    chip:SetSize(28, 14)
    chip:SetPoint("CENTER", edge, "CENTER")
    b.chip = chip
    b.label = Kit.Text(b, "body", 12.5, "text")
    b.label:SetPoint("LEFT", 40, 0)
    b.label:SetWidth((opts.width or 300) - 40)
    b.label:SetText(label)
    function b:Fit(w)
        if w then
            self:SetWidth(w)
            self.label:SetWidth(w - 40)
        end
        refont(self.label)
        self:SetHeight(math.max(Kit.px(22), math.ceil(self.label:GetStringHeight() or 0) + 4))
    end
    function b:Refresh()
        local col = get() or { 1, 1, 1, 1 }
        chip:SetVertexColor(col[1], col[2], col[3], col[4] or 1)
        edge:SetVertexColor(c("control"))
    end
    local function same(x, y)
        for i = 1, 4 do
            if math.abs((x[i] or 1) - (y[i] or 1)) > 0.001 then return false end
        end
        return true
    end
    local function open()
        local target = true
        if opts.bind then
            target = opts.bind()
            if target == nil then
                if opts.locked then opts.locked(function() b:Click("LeftButton") end) end
                return
            end
        end
        local cp = ColorPickerFrame
        if not (cp and cp.SetupColorPickerAndShow) then return end
        local start = get() or { 1, 1, 1, 1 }
        local last = { start[1], start[2], start[3], start[4] or 1 }
        local function apply(col)
            if Kit.pickerOwner ~= b or same(col, last) then return end
            last = col
            set(col, target)
            b:Refresh()
        end
        local function pick()
            local r, g, bl = cp:GetColorRGB()
            local a = opts.alpha and cp.GetColorAlpha and cp:GetColorAlpha() or start[4] or 1
            apply({ r, g, bl, a })
        end
        if not Kit.pickerHooked and cp.HookScript then
            -- When it closes (OK, Cancel, anyone), it is no longer ours.
            Kit.pickerHooked = true
            cp:HookScript("OnHide", function() Kit.pickerOwner = nil end)
        end
        Kit.pickerOwner = b
        cp:SetupColorPickerAndShow({
            r = start[1], g = start[2], b = start[3], opacity = start[4] or 1, hasOpacity = opts.alpha and true or false,
            swatchFunc = pick, opacityFunc = pick,
            cancelFunc = function() apply({ start[1], start[2], start[3], start[4] or 1 }) end,
        })
    end
    b:SetScript("OnClick", function(self, button)
        if self.off then return end -- greyed out (Kit.SetEnabled)
        if button == "RightButton" then
            local target = true
            if opts.bind then target = opts.bind() end
            if target ~= nil and opts.reset then opts.reset(target) end
            return self:Refresh()
        end
        open()
    end)
    b:SetScript("OnEnter", function(self)
        local tip = opts.tip
        if type(tip) == "function" then tip = tip() end
        tip = tip or "Click to change it"
        -- Greyed out (Kit.SetEnabled): the reason first.
        if self.offWhy then tip = self.offWhy .. "\n\n" .. tip end
        Kit.ShowTip(self, tip)
    end)
    b:SetScript("OnLeave", function() Kit.HideTip() end)
    b:Refresh()
    remember(b, function() b:Refresh() end)
    return b
end

-- Close the colour picker if a swatch opened it (the page or the thing
-- it edits went away).
function Kit.ClosePicker()
    local cp = ColorPickerFrame
    -- Only a picker one of our swatches opened (another addon may have it
    -- open now); closing it keeps the last colour picked.
    if Kit.pickerOwner and cp and cp:IsShown() then
        if HideUIPanel then HideUIPanel(cp) else cp:Hide() end
    end
    Kit.pickerOwner = nil
end

-- A number slider with a label and value. opts: min, max, step, format.
-- Left/Down step it down and Right/Up step it up while the pointer is over it.
local ARROW_STEP = { LEFT = -1, DOWN = -1, RIGHT = 1, UP = 1 }
function Kit.Slider(parent, label, get, set, opts)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(opts.width or 300, Kit.px(40))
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
    -- A taller hit area than the 12 px track: from the label's foot to
    -- the frame's foot.
    s:SetHitRectInsets(0, 0, -8, -4)
    s:EnableMouse(true)
    s:SetMinMaxValues(opts.min, opts.max)
    s:SetValueStep(opts.step or 1)
    s:SetObeyStepOnDrag(true)
    local track = Kit.Fill(s, "control")
    track:SetPoint("LEFT"); track:SetPoint("RIGHT"); track:SetHeight(4)
    local thumb = s:CreateTexture(nil, "ARTWORK")
    thumb:SetTexture(WHITE)
    thumb:SetSize(12, 16)
    s:SetThumbTexture(thumb)
    remember(thumb, function() thumb:SetVertexColor(c("accent")) end)
    local fmt = opts.format or "%s"
    local min, step = opts.min, opts.step or 1
    local decimals = 0
    for _, n in ipairs({ step, min }) do
        local frac = tostring(n):match("%.(%d+)$")
        if frac and #frac > decimals then decimals = #frac end
    end
    local function snap(v)
        v = min + math.floor((v - min) / step + 0.5) * step
        v = tonumber(("%." .. decimals .. "f"):format(v))
        return math.max(min, math.min(opts.max, v))
    end
    local function show(v)
        f.value:SetText(v ~= nil and fmt:format(v) or "")
    end
    local quiet = false
    function f:Refresh()
        local v = get()
        quiet = true
        s:SetValue(v or min)
        quiet = false
        show(v)
    end
    s:SetScript("OnValueChanged", function(_, v)
        if quiet then return end
        v = snap(v)
        set(v)
        show(v)
    end)
    -- Arrow keys step the value while the pointer is over the slider.
    -- Keys only out of combat: the game lets addons choose whether a key
    -- goes on to the game only then, and every other key must. Combat
    -- start turns them off; combat end turns them back on if the pointer
    -- is still over it.
    local over = false
    local function keys(on)
        if InCombatLockdown() then
            -- Wait for the end of combat (RegisterEvent is fine in it).
            if on then s:RegisterEvent("PLAYER_REGEN_ENABLED") else s:UnregisterEvent("PLAYER_REGEN_ENABLED") end
            return
        end
        s:UnregisterEvent("PLAYER_REGEN_ENABLED")
        if on then
            s:SetPropagateKeyboardInput(true)
            s:RegisterEvent("PLAYER_REGEN_DISABLED")
        else
            s:UnregisterEvent("PLAYER_REGEN_DISABLED")
        end
        s:EnableKeyboard(on)
    end
    s:SetScript("OnEnter", function() over = true keys(true) end)
    s:SetScript("OnLeave", function() over = false keys(false) end)
    s:SetScript("OnHide", function() over = false keys(false) end)
    s:SetScript("OnEvent", function(self, event)
        if event == "PLAYER_REGEN_ENABLED" then
            if over then keys(true) else self:UnregisterEvent("PLAYER_REGEN_ENABLED") end
            return
        end
        -- PLAYER_REGEN_DISABLED fires just before lockdown, so keys can
        -- still be let go.
        self:UnregisterEvent("PLAYER_REGEN_DISABLED")
        self:EnableKeyboard(false)
        if over then self:RegisterEvent("PLAYER_REGEN_ENABLED") end
    end)
    -- An arrow's key-down stays here; whatever key comes up next goes on
    -- to the game (a held W let go must stop the character running).
    s:SetScript("OnKeyUp", function(self)
        if not InCombatLockdown() then self:SetPropagateKeyboardInput(true) end
    end)
    s:SetScript("OnKeyDown", function(self, key)
        if InCombatLockdown() then return end
        local dir = ARROW_STEP[key]
        self:SetPropagateKeyboardInput(not dir)
        if not dir then return end
        local v = snap((get() or min) + dir * step)
        quiet = true
        self:SetValue(v)
        quiet = false
        set(v)
        show(v)
    end)
    f.slider = s
    -- Kit.Render: w wide; the label wraps short of the value (room kept
    -- for the widest value it can show), the bar under it however tall.
    function f:Fit(w)
        if w then self:SetWidth(w) end
        local width = self:GetWidth() or 300
        refont(self.label)
        refont(self.value)
        local now, valueW = self.value:GetText(), 0
        for _, v in ipairs({ min, opts.max }) do
            self.value:SetText(fmt:format(v))
            valueW = math.max(valueW, lineWidth(self.value))
        end
        self.value:SetText(now or "")
        self.label:SetWidth(math.max(40, width - math.ceil(valueW) - 8))
        local top = math.max(self.label:GetStringHeight() or 0, self.value:GetStringHeight() or 0)
        self:SetHeight(math.max(Kit.px(40), math.ceil(top) + 26))
    end
    f:Refresh()
    return f
end

-- A one-line text box. opts.onCommit(text) runs on Enter and when focus
-- leaves (opts.commitOnBlur ~= false); Escape puts the text back and
-- commits nothing.
function Kit.Input(parent, width, opts)
    opts = opts or {}
    local box = CreateFrame("EditBox", nil, parent)
    box:SetSize(width, Kit.px(22))
    box:SetAutoFocus(false)
    box:SetTextInsets(6, 6, 0, 0)
    box:SetMaxLetters(opts.maxLetters or 64)
    Kit.Fill(box, "surface"):SetAllPoints()
    Kit.Border(box, "control")
    remember(box, function()
        Kit.setFont(box, opts.mono and "mono" or "body", sized(12))
        box:SetTextColor(c("text"))
    end)
    local before, skip
    local commit = protect(opts.onCommit)
    box:SetScript("OnEditFocusGained", function(self) before, skip = self:GetText(), false end)
    box:SetScript("OnEnterPressed", function(self)
        skip = true
        self:ClearFocus()
        if commit then commit(self:GetText()) end
    end)
    box:SetScript("OnEscapePressed", function(self)
        skip = true
        if before then self:SetText(before) end
        self:ClearFocus()
        if opts.onCancel then Kit.Call(opts.onCancel) end
    end)
    box:SetScript("OnEditFocusLost", function(self)
        if skip then skip = false return end
        if commit and opts.commitOnBlur ~= false then commit(self:GetText()) end
    end)
    return box
end

-- A labelled one-line text box for settings pages (Kit.Render's "input"):
-- the label on the left, as a toggle's, and the box filling the rest of
-- the row. set(text) on Enter or when focus leaves; Escape puts the text
-- back. Greyed (Kit.SetEnabled), it takes no text: the box loses the mouse
-- and a commit changes nothing.
function Kit.Field(parent, label, get, set, width, opts)
    opts = opts or {}
    width = width or 300
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(width, Kit.px(24))
    f.label = Kit.Text(f, "body", 12.5, "text")
    f.label:SetPoint("LEFT")
    f.label:SetText(label)
    local box = Kit.Input(f, math.max(80, width - (f.label:GetStringWidth() or 0) - 10), {
        maxLetters = opts.maxLetters or 255, mono = opts.mono,
        onCommit = function(text)
            if f.off then f:Refresh() return end
            if set then set(text) end
        end })
    box:SetPoint("LEFT", f.label, "RIGHT", 10, 0)
    box:SetPoint("RIGHT", f, "RIGHT")
    f.input = box
    -- Kit.Render: w wide. The label takes what it needs, wrapping so the
    -- box keeps at least 80 px; the row is as tall as the label.
    function f:Fit(w)
        if w then self:SetWidth(w) end
        local now = self:GetWidth() or 300
        refont(self.label)
        local most = math.max(40, now - 80 - 10)
        self.label:SetWidth(math.min(math.ceil(lineWidth(self.label)) + 1, most))
        self:SetHeight(math.max(Kit.px(24), math.ceil(self.label:GetStringHeight() or 0) + 4))
    end
    function f:Refresh()
        if box:HasFocus() then return end
        local v = get and get()
        box:SetText(type(v) == "string" and v or "")
    end
    f:Refresh()
    return f
end

-- A labelled key picker for settings pages (Kit.Render's "key"): the
-- label on the left, as a toggle's, and a button showing the key set now
-- (get() -> "SPACE"; opts.none when there is none). Clicking it asks for
-- a key (opts.prompt); the next key pressed is set(key), as the game names
-- it ("SPACE", "F", "NUMPAD1"). Shift, Ctrl, Alt and Meta alone are
-- waited past; Escape gives up. Keys only out of combat: the game lets
-- addons keep a key from the game only then, so a click in combat does
-- nothing, and combat start gives up. Greyed (Kit.SetEnabled), it asks
-- for nothing.
local MODIFIER_KEYS = { LSHIFT = true, RSHIFT = true, LCTRL = true, RCTRL = true, LALT = true, RALT = true,
    LMETA = true, RMETA = true }
function Kit.KeyField(parent, label, get, set, width, opts)
    opts = opts or {}
    width = width or 300
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(width, Kit.px(24))
    f.label = Kit.Text(f, "body", 12.5, "text")
    f.label:SetPoint("LEFT")
    f.label:SetText(label)
    local listening = false
    local b
    local function stop()
        if not listening then return end
        listening = false
        b:UnregisterEvent("PLAYER_REGEN_DISABLED")
        -- (Combat start runs this just before lockdown, so the key can
        -- still be let go.)
        b:EnableKeyboard(false)
        f:Refresh()
    end
    b = Kit.Button(f, "", function()
        if listening then stop() return end
        if InCombatLockdown() then return end
        listening = true
        b:SetLabel(opts.prompt or "...")
        b:EnableKeyboard(true)
        b:SetPropagateKeyboardInput(false)
        b:RegisterEvent("PLAYER_REGEN_DISABLED")
    end)
    b:SetPoint("LEFT", f.label, "RIGHT", 10, 0)
    b:SetScript("OnKeyDown", function(_, key)
        if not listening or MODIFIER_KEYS[key] then return end
        if key ~= "ESCAPE" and set then set(key) end
        stop()
    end)
    b:SetScript("OnEvent", stop)
    b:HookScript("OnHide", stop)
    f.button = b
    function f:Fit(w)
        if w then self:SetWidth(w) end
        local now = self:GetWidth() or 300
        refont(self.label)
        local most = math.max(40, now - 80 - 10)
        self.label:SetWidth(math.min(math.ceil(lineWidth(self.label)) + 1, most))
        b:Fit()
        self:SetHeight(math.max(Kit.px(24), math.ceil(self.label:GetStringHeight() or 0) + 4))
    end
    function f:Refresh()
        if listening then return end
        local v = get and get()
        b:SetLabel((type(v) == "string" and v ~= "") and v or (opts.none or "-"))
    end
    f:Refresh()
    return f
end

-- A picker: a button with an arrow showing the current choice; clicking
-- lists the choices. choices() -> { { value = v, text = "..." }, ... }.
-- Esc closes the list only; a long list shows ten rows and scrolls (the
-- wheel), with a bar on its right edge saying where it is. A choice with a
-- font (a font file) is shown in that font.
local ARROW = "Interface\\Buttons\\Arrow-Down-Up"
local ROW, MAX_ROWS = 22, 10
local popup
local function ensurePopup()
    if popup then return popup end
    popup = CreateFrame("Frame", nil, UIParent)
    popup:SetFrameStrata("FULLSCREEN_DIALOG")
    popup:SetClampedToScreen(true)
    popup:EnableMouse(true)
    popup:EnableMouseWheel(true)
    Kit.Fill(popup, "surface"):SetAllPoints()
    Kit.Border(popup, "control")
    popup.rows = {}
    popup.offset = 0
    popup.thumb = Kit.Fill(popup, "control", "ARTWORK")
    popup.thumb:SetWidth(3)
    -- Close on a click anywhere else and when combat starts (listened for
    -- only while open).
    popup:SetScript("OnShow", function(self)
        self:RegisterEvent("GLOBAL_MOUSE_DOWN")
        self:RegisterEvent("PLAYER_REGEN_DISABLED")
        -- Keys only out of combat: the game lets addons choose whether a
        -- key goes on to the game only then, and every other key must.
        -- (Combat start already turned keys off.)
        if not InCombatLockdown() then
            self:SetPropagateKeyboardInput(true)
            self:EnableKeyboard(true)
        end
    end)
    popup:SetScript("OnHide", function(self)
        self:UnregisterEvent("GLOBAL_MOUSE_DOWN")
        self:UnregisterEvent("PLAYER_REGEN_DISABLED")
        if not InCombatLockdown() then self:EnableKeyboard(false) end
    end)
    popup:SetScript("OnEvent", function(self, event)
        if event == "PLAYER_REGEN_DISABLED" then
            -- (Fires just before lockdown, so keys can still be let go.)
            self:EnableKeyboard(false)
            self:Hide()
            return
        end
        if not self:IsMouseOver() and not (self.owner and self.owner:IsMouseOver()) then self:Hide() end
    end)
    -- Esc closes this list, not the window under it; other keys pass on.
    popup:SetScript("OnKeyDown", function(self, key)
        if key == "ESCAPE" and not InCombatLockdown() then
            self:SetPropagateKeyboardInput(false)
            self:Hide()
        end
    end)
    popup:SetScript("OnMouseWheel", function(self, delta)
        local most = math.max(0, #self.list - MAX_ROWS)
        self.offset = math.max(0, math.min(most, self.offset - delta))
        self:Fill()
    end)
    function popup:Fill()
        local shown = math.min(#self.list, MAX_ROWS)
        local more = #self.list - MAX_ROWS
        local right = more > 0 and 5 or 1
        for i = 1, shown do
            local ch = self.list[self.offset + i]
            local row = self.rows[i]
            if not row then
                row = Kit.Button(self, "", nil, { height = ROW })
                self.rows[i] = row
                -- A restyle (theme change) keeps the row's font preview:
                -- the label's and the button's own restyles (which set the
                -- label's font again) each end with it.
                local plain = styled[row.label]
                local function preview()
                    if not row.previewFont then return end
                    -- (At the window font's size and flags: its outline.)
                    local _, size, flags = row.label:GetFont()
                    if not row.label:SetFont(row.previewFont, size or 12, flags or "") then plain() end
                end
                styled[row.label] = function() plain() preview() end
                local plainButton = styled[row]
                if plainButton then styled[row] = function() plainButton() preview() end end
            end
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", 1, -1 - (i - 1) * Kit.px(ROW))
            row:SetPoint("TOPRIGHT", -right, -1 - (i - 1) * Kit.px(ROW))
            row:SetLabel(ch.text)
            row.previewFont = type(ch.font) == "string" and ch.font or nil
            styled[row.label]()
            row:SetScript("OnClick", function()
                self:Hide()
                self.pick(ch.value)
            end)
            row:Show()
        end
        for i = shown + 1, #self.rows do self.rows[i]:Hide() end
        self:SetHeight(shown * Kit.px(ROW) + 2)
        if more > 0 then
            local h = shown * Kit.px(ROW)
            local th = math.max(8, h * MAX_ROWS / #self.list)
            self.thumb:SetHeight(th)
            self.thumb:ClearAllPoints()
            self.thumb:SetPoint("TOPRIGHT", -1, -1 - (h - th) * self.offset / more)
            self.thumb:Show()
        else
            self.thumb:Hide()
        end
    end
    popup:Hide()
    return popup
end
Kit.DropdownPopup = function() return popup end -- (tests)

-- width: the button's least width; it grows to hold the longest choice,
-- up to most (when given). A font change measures it again.
function Kit.Dropdown(parent, label, choices, get, set, width, most)
    local least = width or 300
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(width or 300, Kit.px(44))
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
        p.list, p.offset, p.owner = list, 0, button
        for i, ch in ipairs(list) do
            if ch.value == get() and i > MAX_ROWS then p.offset = math.min(i - 1, #list - MAX_ROWS) end
        end
        p.pick = function(value)
            -- Greyed out while the list was open: the pick changes nothing.
            if button.off then return end
            set(value)
            f:Refresh()
        end
        p:SetScale(Kit.windowScale())
        p:SetWidth(button:GetWidth())
        p:Fill()
        p:ClearAllPoints()
        p:SetPoint("TOPLEFT", button, "BOTTOMLEFT", 0, -2)
        p:Show()
    end, { width = width or 300 })
    button:SetPoint("BOTTOMLEFT")
    button.label:ClearAllPoints()
    button.label:SetPoint("LEFT", 8, 0)
    button.label:SetPoint("RIGHT", -22, 0)
    button.label:SetJustifyH("LEFT")
    button.arrow = Kit.icon(button, ARROW, 12, "muted")
    button.arrow:SetPoint("RIGHT", -6, -1)
    f.button = button
    -- As wide as the longest choice (the arrow's room too), between least
    -- and most; the label over the button, however tall the text.
    function f:Fit(w, max)
        if w then least = w end
        if max then most = max end
        refont(self.label)
        local fs = button.label
        refont(fs)
        local now, longest = fs:GetText(), 0
        for _, ch in ipairs(choices() or {}) do
            fs:SetText(ch.text ~= nil and tostring(ch.text) or "")
            longest = math.max(longest, lineWidth(fs))
        end
        fs:SetText(now or "")
        local bw = math.max(least, math.ceil(longest) + 34)
        if most then bw = math.min(bw, math.max(least, most)) end
        button:SetWidth(bw)
        button:Fit()
        -- The title over it wraps at the page's width (or the button's).
        local room = math.max(bw, most or bw)
        self.label:SetWidth(math.min(math.ceil(lineWidth(self.label)) + 1, room))
        self:SetSize(math.max(bw, self.label:GetWidth() or 0),
            math.max(Kit.px(44), math.ceil(self.label:GetStringHeight() or 0) + 6 + button:GetHeight()))
    end
    -- f.laidOut: Kit.Render measures it on each layout, so a refresh or a
    -- restyle leaves that to the layout that follows.
    function f:Refresh()
        button:SetLabel(textFor(get()))
        if not self.laidOut then self:Fit() end
    end
    f:Refresh()
    remember(f, function() if not f.laidOut then f:Fit() end end)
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

-- Grey a control out (on false) or bring it back. A greyed control shows
-- but takes no change: clicks are ignored and a slider's bar takes no
-- mouse (the row under it still does, for the tooltip). why: the sentence
-- Kit.Render's tooltip puts first while it is greyed.
Kit.GREYED = 0.45
-- Its labels (the control's and a dropdown button's) take the muted
-- colour while greyed, and their own back after; restyles keep it.
local function mute(fs, on)
    if not (fs and fs.token) then return end
    if not on then
        fs.ownToken = fs.ownToken or fs.token
        fs.token = "muted"
    elseif fs.ownToken then
        fs.token, fs.ownToken = fs.ownToken, nil
    end
    fs:SetTextColor(c(fs.token))
end
function Kit.SetEnabled(w, on, why)
    on = on and true or false
    w.off = not on
    w.offWhy = not on and why or nil
    w:SetAlpha(on and 1 or Kit.GREYED)
    mute(w.label, on)
    if not on and w.unhover then w.unhover() end -- no highlight left from a hover
    if w.button then
        w.button.off = w.off
        mute(w.button.label, on)
        if not on and w.button.unhover then w.button.unhover() end
    end
    if w.slider then w.slider:EnableMouse(on) end
    if w.input then
        w.input:EnableMouse(on)
        if not on then w.input:ClearFocus() end
    end
end

---------------------------------------------------------------------------
-- Module widgets: the API Huddle and Larder (and later modules) build
-- their windows with, in both builds. Colours are theme tokens (Kit.INK and
-- friends below are token names) or a fixed "RRGGBB"; every widget follows
-- the theme on Kit.Restyle(). Get one with host:Kit(), plus the module's own
-- media from Kit.ForModule.
---------------------------------------------------------------------------

Kit.BG, Kit.SURFACE, Kit.SURFACE2 = "bg", "surface", "surface2"
Kit.LINE, Kit.LINE2, Kit.CONTROL, Kit.TINT = "line", "line2", "control", "tint"
Kit.INK, Kit.MUTED, Kit.DIM = "text", "muted", "dim"
Kit.ACCENT, Kit.ACCENT_HI, Kit.ON_ACCENT = "accent", "accentHi", "onAccent"
Kit.WARN, Kit.BAD, Kit.GOOD = "warn", "bad", "good"

-- Font key "player": the game's own font, for text players write (names,
-- notes, search): it covers every script; the theme fonts cover Latin.
-- fixed: the size as given, not grown with the text size in windows (for
-- frames in the world, which follow their own size).
local function setFontKey(fs, key, size, exact)
    local px = exact and (size or 12) or sized(size)
    if key == "player" then
        fs:SetFont(STANDARD_TEXT_FONT, px, "")
    else
        Kit.setFont(fs, key or "body", px)
    end
end
Kit.setFontKey = setFontKey

local texts = {} -- font strings, so Refont can set their text again

-- Dark text on an accent fill (a primary button, a selected chip): its
-- font is set without the outline chosen on Fathom's Fonts and text page
-- (a black outline buries dark letters on orange; Themes.OnAccentFlags).
-- on false gives it the outline back (a chip no longer selected). The
-- font is set again at once when this changes.
function Kit.OnAccent(fs, on)
    on = on and true or false
    if (fs.kitOnAccent or false) == on then return end
    fs.kitOnAccent = on
    if fs.kitWhich then
        Kit.setFont(fs, fs.kitWhich, sized(fs.kitSize))
    elseif fs.fontKey ~= nil or fs.fontSize ~= nil then
        setFontKey(fs, fs.fontKey, fs.fontSize, fs.fixedSize)
    end
end

-- opts.fixed: keep the size as given (see setFontKey).
function Kit.text(parent, key, size, colour, justify, opts)
    local fs = parent:CreateFontString(nil, "OVERLAY")
    fs:SetJustifyH(justify or "LEFT")
    texts[#texts + 1] = fs
    fs.fontKey, fs.fontSize = key, size
    fs.fixedSize = opts and opts.fixed and true or false
    remember(fs, function()
        setFontKey(fs, key, size, fs.fixedSize)
        fs:SetTextColor(c(colour or "text"))
    end)
    return fs
end

-- Text on a frame in the world (not a window): the text size in windows
-- leaves it alone.
function Kit.rawText(parent, key, size, colour, justify)
    return Kit.text(parent, key, size, colour, justify, { fixed = true })
end

-- The game loads a font file the first time it is used, and text set at
-- that moment can stay blank: set every text again (and re-measure buttons).
-- Only fonts and text: colours set since (a selected tab, a hover) stay.
local measured = {} -- buttons that size to their label
function Kit.Refont()
    for _, fs in ipairs(texts) do
        setFontKey(fs, fs.fontKey, fs.fontSize, fs.fixedSize)
        local words = fs:GetText()
        fs:SetText("")
        fs:SetText(words)
    end
    for _, b in ipairs(measured) do b:setLabel(b.label:GetText() or "") end
end

-- A flat colour (a colour texture, so module code may recolour it later;
-- a theme change puts the base colour back).
function Kit.fill(parent, layer, colour, alpha)
    local t = parent:CreateTexture(nil, layer or "BACKGROUND")
    remember(t, function() t:SetColorTexture(c(colour, alpha)) end)
    return t
end

function Kit.border(parent, colour)
    return Kit.Border(parent, colour)
end

-- A round dot from the module's own texture.
function Kit.dot(parent, file, size, colour, layer, sublevel)
    local t = parent:CreateTexture(nil, layer or "ARTWORK", nil, sublevel)
    t:SetTexture(file)
    t:SetSize(size, size)
    remember(t, function() t:SetVertexColor(c(colour)) end)
    return t
end

Kit.icon = Kit.dot -- any texture file, tinted (arrows, icons)

-- A movable flat window without a title bar; Esc closes it.
function Kit.window(name, width, height)
    local f = CreateFrame("Frame", name, UIParent)
    f:SetSize(width, height)
    f:SetPoint("CENTER")
    Kit.fill(f, "BACKGROUND", "bg", 0.95):SetAllPoints()
    Kit.Border(f, "line2")
    f:SetFrameStrata("DIALOG")
    f:SetMovable(true)
    f:EnableMouse(true)
    f:SetClampedToScreen(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    if name then table.insert(UISpecialFrames, name) end
    scaled(f)
    f:Hide()
    return f
end

-- A tooltip on any control: words, or a function returning words (nil for
-- none). b:SetTip(words) changes it; a greyed-out control can say why.
local function tip(b, words)
    b.tip = words
    if b.tipHooked then return end
    b.tipHooked = true
    -- A greyed-out button gets OnEnter only with this on.
    if b.SetMotionScriptsWhileDisabled then b:SetMotionScriptsWhileDisabled(true) end
    b:HookScript("OnEnter", function(self)
        local w = self.tip
        if type(w) == "function" then w = w(self) end
        if w and w ~= "" then Kit.ShowTip(self, w) end
    end)
    b:HookScript("OnLeave", function() Kit.HideTip() end)
end
Kit.SetTip = tip

-- A flat button; `primary` is the accent one. b:setLabel(words) sizes it.
function Kit.button(parent, label, onClick, primary)
    local b = CreateFrame("Button", nil, parent)
    b:SetHeight(Kit.px(24))
    local base, hover = primary and "accent" or "surface2", primary and "accentHi" or "line2"
    local bg = Kit.fill(b, "BACKGROUND", base)
    bg:SetAllPoints()
    local edge = Kit.Border(b, primary and "accent" or "control")
    b.label = Kit.text(b, "bodyBold", 12, primary and "onAccent" or "text")
    if primary then Kit.OnAccent(b.label, true) end
    b.label:SetPoint("CENTER", 0, 0)
    b.setLabel = function(self, words)
        self.label:SetText(words)
        self:SetWidth(math.max(24, 24 + self.label:GetStringWidth()))
    end
    b.SetTip = tip
    measured[#measured + 1] = b
    b:setLabel(label)
    b:SetScript("OnClick", onClick)
    b:SetScript("OnEnter", function()
        if not b:IsEnabled() then return end -- greyed out: only its tooltip
        bg:SetColorTexture(c(hover))
        if not primary then Kit.SetBorder(edge, "accent") end
    end)
    b:SetScript("OnLeave", function()
        bg:SetColorTexture(c(base))
        if not primary then Kit.SetBorder(edge, "control") end
    end)
    return b
end

-- A small button with one glyph (close cross, minus, plus, "..."): size
-- square, or wider when the glyph is (a wide font draws "..." wider than
-- 22 px). Anchor it by one side: it grows away from that side. A font
-- change (a restyle, or Kit.Refont) measures it again.
function Kit.glyphButton(parent, glyph, size, onClick, boxed)
    local b = CreateFrame("Button", nil, parent)
    -- Grown with the text size in windows, as the glyph is.
    size = Kit.px(size)
    b:SetSize(size, size)
    local bg
    if boxed then
        bg = Kit.fill(b, "BACKGROUND", "surface2")
        bg:SetAllPoints()
        Kit.Border(b, "control")
    end
    b.label = Kit.text(b, "bodyBold", boxed and 14 or 20, "muted", "CENTER")
    b.label:SetPoint("CENTER", 0, boxed and 1 or 0)
    b.fit = function(self)
        self:SetWidth(math.max(size, math.ceil(lineWidth(self.label)) + (boxed and 8 or 4)))
    end
    b.setLabel = function(self, words)
        self.label:SetText(words)
        self:fit()
    end
    b:setLabel(glyph)
    measured[#measured + 1] = b
    -- The label's own restyle sets its font too, but restyles run in no
    -- fixed order: set it here before measuring.
    remember(b, function()
        local fs = b.label
        setFontKey(fs, fs.fontKey, fs.fontSize, fs.fixedSize)
        b:fit()
    end)
    b.SetTip = tip
    b:SetScript("OnClick", onClick)
    b:SetScript("OnEnter", function()
        b.label:SetTextColor(c("text"))
        if bg then bg:SetColorTexture(c("line2")) end
    end)
    b:SetScript("OnLeave", function()
        b.label:SetTextColor(c("muted"))
        if bg then bg:SetColorTexture(c("surface2")) end
    end)
    return b
end

-- An on/off switch with a label. b.IsOn() reads it, b.refresh() redraws.
function Kit.toggle(parent, label, width, get, set)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(width, Kit.px(20))
    local track = b:CreateTexture(nil, "BACKGROUND")
    track:SetSize(28, 14)
    track:SetPoint("LEFT")
    local knob = b:CreateTexture(nil, "ARTWORK")
    knob:SetTexture(WHITE)
    knob:SetSize(10, 10)
    b.label = Kit.text(b, "body", 12.5, "text")
    b.label:SetPoint("LEFT", 38, 0)
    b.label:SetWidth(width - 40)
    b.label:SetText(label)
    b.SetTip = tip
    b.IsOn = function() return get() and true or false end
    b.refresh = function()
        local on = b.IsOn()
        track:SetColorTexture(c(on and "accent" or "control"))
        knob:ClearAllPoints()
        knob:SetPoint("LEFT", track, "LEFT", on and 16 or 2, 0)
        knob:SetVertexColor(c(on and "onAccent" or "text"))
    end
    b:SetScript("OnClick", function()
        set(not b.IsOn())
        b.refresh()
    end)
    remember(b, b.refresh)
    return b
end

-- A small on/off pill for filters (Tank, Relaxed, ...). b.refresh() redraws.
function Kit.chip(parent, label, get, set)
    local b = CreateFrame("Button", nil, parent)
    b:SetHeight(Kit.px(20))
    local bg = b:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    local edge = Kit.Border(b, "control")
    b.label = Kit.text(b, "body", 11.5, "text", "CENTER")
    b.label:SetPoint("CENTER", 0, 0)
    b.label:SetText(label)
    b:SetWidth(math.max(20, 16 + b.label:GetStringWidth()))
    b.SetTip = tip
    b.IsOn = function() return get() and true or false end
    b.refresh = function()
        local on = b.IsOn()
        bg:SetColorTexture(c(on and "accent" or "surface2"))
        b.label:SetTextColor(c(on and "onAccent" or "text"))
        Kit.OnAccent(b.label, on)
        Kit.SetBorder(edge, on and "accent" or "control")
    end
    b:SetScript("OnClick", function()
        set(not b.IsOn())
        b.refresh()
    end)
    remember(b, b.refresh)
    return b
end

-- A flat one-line text box. mono: numbers; player: text players write.
function Kit.textBox(parent, width, mono, player)
    local box = CreateFrame("EditBox", nil, parent)
    box:SetSize(width, Kit.px(22))
    Kit.fill(box, "BACKGROUND", "surface"):SetAllPoints()
    Kit.Border(box, "control")
    remember(box, function()
        setFontKey(box, player and "player" or mono and "mono" or "body", 12)
        box:SetTextColor(c("text"))
    end)
    box:SetTextInsets(6, 6, 0, 0)
    box:SetAutoFocus(false)
    box:SetScript("OnEscapePressed", box.ClearFocus)
    box:SetScript("OnEnterPressed", box.ClearFocus)
    return box
end

-- A flat number box (mono font, centred, five digits).
function Kit.numberBox(parent, width)
    local box = Kit.textBox(parent, width, true)
    box:SetHeight(Kit.px(20))
    box:SetJustifyH("CENTER")
    box:SetTextInsets(4, 4, 0, 0)
    box:SetMaxLetters(5)
    box:SetScript("OnEscapePressed", nil)
    box:SetScript("OnEnterPressed", nil)
    return box
end

-- The kit for one module: Kit plus the module's media (LOGO, DOT, FONTS)
-- and a dot() that uses the module's dot texture.
function Kit.ForModule(media, fonts)
    local m = setmetatable({ LOGO = media .. "logo", DOT = media .. "dot", FONTS = fonts }, { __index = Kit })
    m.dot = function(parent, size, colour, layer, sublevel)
        return Kit.dot(parent, m.DOT, size, colour, layer, sublevel)
    end
    m.setFont = setFontKey
    return m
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
--   { type = "colour", label = "...", get, set, reset, bind, locked, alpha, tip }
--     (see Kit.Swatch)
--   { type = "tab", text = "..." } (see below)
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

-- A row of tabs. labels: { "Player", "Target", ... }; onSelect(i).
-- bar:Select(i) picks one: its label in the text colour with an accent
-- underline, the rest muted. bar:Fit(width) wraps the row (a rule under
-- each line) and returns its height. A theme change re-measures the
-- labels and fits the row again; bar.onRefit(height) hears of a new height.
local TAB_ROW = 26 -- a tab row's height at the normal text size
Kit.TAB_GAP = 8 -- between the tab row and what's under it
function Kit.Tabs(parent, labels, onSelect)
    local TAB_H = Kit.px(TAB_ROW)
    local bar = CreateFrame("Frame", nil, parent)
    bar:SetHeight(TAB_H)
    bar.buttons, bar.rules = {}, {}
    local function measure(b)
        b:SetWidth(math.max(40, 20 + (b.label:GetStringWidth() or 40)))
    end
    for i, label in ipairs(labels) do
        local b = CreateFrame("Button", nil, bar)
        b:SetHeight(TAB_H)
        b.label = Kit.Text(b, "bodyBold", 12.5, "muted", "CENTER")
        b.label:SetPoint("CENTER", 0, 1)
        b.label:SetText(label)
        measure(b)
        b.mark = Kit.Fill(b, "accent", "ARTWORK")
        b.mark:SetHeight(2)
        b.mark:SetPoint("BOTTOMLEFT", 6, 0)
        b.mark:SetPoint("BOTTOMRIGHT", -6, 0)
        b:SetScript("OnClick", function() bar:Select(i) end)
        b:SetScript("OnEnter", function(self) self.label:SetTextColor(c("text")) end)
        b:SetScript("OnLeave", function(self) self.label:SetTextColor(c(self.label.token)) end)
        bar.buttons[i] = b
    end
    local function rule(n)
        local r = bar.rules[n]
        if not r then
            r = Kit.Fill(bar, "line", "BACKGROUND")
            r:SetHeight(1)
            bar.rules[n] = r
        end
        return r
    end
    -- A row too long for the page wraps onto the next line.
    function bar:Fit(width)
        self.width = width
        local px, py = 0, 0
        for _, b in ipairs(self.buttons) do
            local w = b:GetWidth() or 60
            if px > 0 and px + w > width then px, py = 0, py + TAB_H end
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", px, -py)
            px = px + w
        end
        local lines = py / TAB_H + 1
        for n, r in ipairs(self.rules) do r:SetShown(n <= lines) end
        for n = 1, lines do
            local r = rule(n)
            r:ClearAllPoints()
            r:SetPoint("TOPLEFT", 0, -(n * TAB_H - 1))
            r:SetPoint("TOPRIGHT", 0, -(n * TAB_H - 1))
            r:Show()
        end
        self:SetHeight(py + TAB_H)
        return py + TAB_H
    end
    function bar:Select(i)
        self.selected = i
        for j, b in ipairs(self.buttons) do
            b.mark:SetShown(j == i)
            b.label.token = j == i and "text" or "muted"
            b.label:SetTextColor(c(b.label.token))
        end
        if onSelect then onSelect(i) end
    end
    bar:Fit(math.huge)
    bar.width = nil -- not fitted to a page yet: the first restyle has nothing to redo
    -- New fonts change the label widths. The fonts are set here first: the
    -- order restyles run in isn't fixed.
    remember(bar, function()
        if not bar.width then return end
        local before = bar:GetHeight()
        for _, b in ipairs(bar.buttons) do
            Kit.setFont(b.label, "bodyBold", sized(12.5))
            measure(b)
        end
        local h = bar:Fit(bar.width)
        if h ~= before and bar.onRefit then bar.onRefit(h) end
    end)
    return bar
end

-- opts.tab: the tab to open first. opts.onTab(n, height): a tab was
-- picked; height is the page's height with it. opts.nav: the caller lists
-- the tabs itself (Fathom's settings window, in its left list), so no tab
-- row is drawn: controls.tabs is then { labels, selected, Select(n) }.
--
-- Every control sizes from its text (fonts can be wide, and change live):
-- a text or header is as tall as it wraps to, a button as wide as its
-- label, a dropdown as wide as its longest choice (up to the page), and
-- each control is placed under the real height of the one before.
-- Returns the page's height, the controls and a layout:
-- layout.Relayout() measures and places everything again (after a font,
-- text size or page width change, or a text that changed) and returns
-- the page's height now.
function Kit.Render(parent, entries, db, changed, opts)
    opts = opts or {}
    local width = math.max(200, (parent:GetWidth() or 0) - 24)
    local controls = {}
    changed = protect(changed)
    -- Entries with enabledWhen() grey out while it returns false, saying
    -- why (whyNot) in their tooltip: checked at build, after every change
    -- made on this page and at each Refresh.
    local gates = {}
    local function regate()
        for g = 1, #gates do gates[g]() end
    end
    -- Tabs: { type = "tab", text = "..." } starts a tab; the entries after
    -- it (to the next tab) show only while it is picked. Entries before the
    -- first tab show above the tab row. Every tab scrolls with the page
    -- when it is taller than the view; scrolls = true says a tab is meant
    -- to be taller than the smallest window (the page budget test,
    -- tests/fathom/page_budget.lua, then checks it scrolls rather than
    -- that it fits). Nothing here reads it.
    local target = parent
    local tabs, panels, heights, tabsTop
    -- What is placed, in order: { w, e, indent } or { tab = n }.
    local items = {}
    for i, e in ipairs(entries) do
        local get, set = protect(e.get), protect(e.set)
        if e.key and not e.get then
            get = protect(function() local t, k = path(db(), e.key) return t[k] end)
            set = protect(function(v)
                local t, k = path(db(), e.key)
                t[k] = v
                if changed then changed(e.key, v) end
            end)
        end
        if set then
            local inner = set
            set = function(...)
                inner(...)
                regate()
            end
        end
        local indent = e.indent or 0
        local w
        if e.type == "tab" then
            if not tabs then
                tabs = { labels = {} }
                panels, heights = {}, {}
            end
            tabs.labels[#tabs.labels + 1] = e.text
            local panel = CreateFrame("Frame", nil, parent)
            panel:SetWidth(width + 24)
            panel:SetHeight(1)
            panels[#panels + 1] = panel
            heights[#panels] = 0
            target = panel
            items[#items + 1] = { tab = #panels }
        elseif e.type == "header" then
            w = Kit.Header(target, e.text)
        elseif e.type == "text" then
            w = Kit.Text(target, "body", 12, "muted")
            w:SetWidth(width - indent)
            w:SetText(e.text)
            if e.refresh then Kit.Call(e.refresh, w) end
        elseif e.type == "toggle" then
            w = Kit.Toggle(target, e.label, get, set, width - indent)
        elseif e.type == "slider" then
            w = Kit.Slider(target, e.label, get, set, { min = e.min, max = e.max, step = e.step, format = e.format, width = math.min(width - indent, 320) })
        elseif e.type == "dropdown" then
            local choices = type(e.choices) == "function" and protect(e.choices) or function() return e.choices end
            local safe = function() return choices() or {} end
            w = Kit.Dropdown(target, e.label, safe, get, set, math.min(width - indent, 260), width - indent)
            w.laidOut = true
        elseif e.type == "input" then
            w = Kit.Field(target, e.label, get, set, math.min(width - indent, 320), { maxLetters = e.maxLetters, mono = e.mono })
        elseif e.type == "key" then
            w = Kit.KeyField(target, e.label, get, set, math.min(width - indent, 320), { prompt = e.prompt, none = e.none })
        elseif e.type == "colour" then
            w = Kit.Swatch(target, e.label, get, set, { reset = protect(e.reset), bind = e.bind, locked = e.locked,
                alpha = e.alpha, tip = e.tip, width = math.min(width - indent, 320) })
        elseif e.type == "button" then
            w = Kit.Button(target, e.label, protect(e.onClick), { primary = e.primary })
        end
        if w then
            controls[i] = w
            items[#items + 1] = { w = w, e = e, indent = indent }
            local when = e.enabledWhen
            if when then
                local function gate()
                    local why = e.whyNot
                    if type(why) == "function" then
                        local ok, said = Kit.Call(why)
                        why = ok and said or nil
                    end
                    local ok, on = Kit.Call(when)
                    Kit.SetEnabled(w, ok and on and true or false, why)
                end
                gates[#gates + 1] = gate
                local refresh = w.Refresh
                w.Refresh = function(self)
                    if refresh then refresh(self) end
                    gate()
                end
                gate()
            end
            -- The tip goes on what takes the mouse: a dropdown's button,
            -- not its (mouse-less) container; a slider's row and its bar.
            -- While greyed, the reason comes first.
            if (e.tip or when) and e.type ~= "colour" then
                local hovers = { w.button or w.input or w }
                if w.slider then
                    w:EnableMouse(true)
                    hovers[2] = w.slider
                end
                local function showTip(self)
                    local words = w.offWhy and (e.tip and w.offWhy .. "\n\n" .. e.tip or w.offWhy) or e.tip
                    if words then Kit.ShowTip(self, words) end
                end
                for _, hover in ipairs(hovers) do
                    if hover.HookScript then
                        hover:HookScript("OnEnter", showTip)
                        hover:HookScript("OnLeave", function() Kit.HideTip() end)
                    end
                end
            end
        end
    end

    -- How tall a control's row is, its text measured now (fonts first).
    local function measure(it)
        local w, e, room = it.w, it.e, width - it.indent
        if e.type == "header" then
            Kit.FontAgain(w)
            w:SetWidth(room)
            return math.max(Kit.px(26), math.ceil(w:GetStringHeight() or 0) + 9)
        elseif e.type == "text" then
            Kit.FontAgain(w)
            w:SetWidth(room)
            -- A text that can change (refresh) may list every text it can
            -- show in e.variants: the tallest is measured, so the space
            -- kept for it fits whichever shows later.
            local tallest = 0
            if e.variants then
                local now = w:GetText()
                for _, v in ipairs(e.variants) do
                    w:SetText(v)
                    tallest = math.max(tallest, w:GetStringHeight() or 0)
                end
                w:SetText(now or "")
            end
            return math.max(16, tallest, (w:GetStringHeight() or 16)) + 6
        elseif e.type == "toggle" then
            w:Fit(room)
            return math.max(Kit.px(26), w:GetHeight() + 4)
        elseif e.type == "slider" then
            w:Fit(math.min(room, 320))
            return math.max(Kit.px(46), w:GetHeight() + 6)
        elseif e.type == "dropdown" then
            w:Fit(math.min(room, 260), room)
            return math.max(Kit.px(50), w:GetHeight() + 6)
        elseif e.type == "input" or e.type == "key" then
            w:Fit(math.min(room, 320))
            return math.max(Kit.px(28), w:GetHeight() + 4)
        elseif e.type == "colour" then
            w:Fit(math.min(room, 320))
            return math.max(Kit.px(24), w:GetHeight() + 2)
        elseif e.type == "button" then
            Kit.FontAgain(w.label)
            w:Fit()
            return math.max(Kit.px(30), w:GetHeight() + 6)
        end
        return 0
    end

    -- Each control under the one before it, at its measured height.
    local bar, barH
    local GAP = Kit.TAB_GAP
    local function placePanels()
        local top = tabsTop + (bar and barH + GAP or 0)
        for _, panel in ipairs(panels) do
            panel:ClearAllPoints()
            panel:SetPoint("TOPLEFT", 0, -top)
        end
    end
    local function layout()
        width = math.max(200, (parent:GetWidth() or 0) - 24)
        local y, ty, n = 0, 0, nil
        for _, it in ipairs(items) do
            if it.tab then
                if it.tab == 1 then
                    if y > 0 then y = y + 6 end
                    tabsTop = y
                end
                n, ty = it.tab, 0
                panels[n]:SetWidth(width + 24)
                heights[n] = 0
            else
                local h = measure(it)
                local at = n and ty or y
                if it.e.type == "header" and at > 0 then at = at + 10 end
                it.w:ClearAllPoints()
                if n then
                    it.w:SetPoint("TOPLEFT", panels[n], "TOPLEFT", 12 + it.indent, -at)
                    ty = at + h
                    heights[n] = ty
                else
                    it.w:SetPoint("TOPLEFT", 12 + it.indent, -at)
                    y = at + h
                end
            end
        end
        return y
    end
    local y = layout()
    local layoutObj = {}
    if not tabs then
        function layoutObj.Relayout() return layout() end
        return y, controls, layoutObj
    end
    local first = math.min(math.max(1, math.floor(tonumber(opts.tab) or 1)), #panels)
    if opts.nav then
        -- No row: the panels start where the row would have.
        local set = { labels = tabs.labels }
        function set:Select(n)
            n = math.min(math.max(1, math.floor(tonumber(n) or 1)), #panels)
            self.selected = n
            for j, panel in ipairs(panels) do panel:SetShown(j == n) end
            if opts.onTab then opts.onTab(n, tabsTop + heights[n]) end
        end
        placePanels()
        controls.tabs = set
        function layoutObj.Relayout()
            layout()
            placePanels()
            return tabsTop + heights[set.selected or first]
        end
        set:Select(first)
        return tabsTop + heights[first], controls, layoutObj
    end
    bar = Kit.Tabs(parent, tabs.labels, function(n)
        for j, panel in ipairs(panels) do panel:SetShown(j == n) end
        if opts.onTab then opts.onTab(n, tabsTop + barH + GAP + heights[n]) end
    end)
    local function placeBar()
        bar:ClearAllPoints()
        bar:SetPoint("TOPLEFT", 12, -tabsTop)
        bar:SetPoint("RIGHT", parent, "RIGHT", -12, 0)
    end
    placeBar()
    barH = bar:Fit(width)
    placePanels()
    bar.onRefit = function(h)
        barH = h
        placePanels()
        bar:Select(bar.selected)
    end
    controls.tabs = bar
    function layoutObj.Relayout()
        layout()
        placeBar()
        barH = bar:Fit(width)
        placePanels()
        return tabsTop + barH + GAP + heights[bar.selected or first]
    end
    bar:Select(first)
    return tabsTop + barH + GAP + heights[first], controls, layoutObj
end
