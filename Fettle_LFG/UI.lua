-- Huddle UI kit (same as Larder and SealBark): the RaidSage look (as in the RaidSage Bridge addon).
-- Flat dark panels with 1px texture borders, an orange accent, Figtree for
-- text, Familjen Grotesk for the wordmark, JetBrains Mono for numbers.
-- Fonts are under the SIL Open Font License (Fettle/media/fonts/OFL-*.txt).

local addonName, ns = ...

local UI = {}
ns.UI = UI

local MEDIA = "Interface\\AddOns\\" .. addonName .. "\\media\\"
UI.LOGO = MEDIA .. "logo"
UI.DOT = MEDIA .. "dot"
-- Fonts come from the host's theme (Fettle's, or the standalone's copies).
UI.FONTS = ns.host:Theme().fonts

UI.BG, UI.SURFACE, UI.SURFACE2 = "15100B", "1D1610", "251C14"
UI.LINE, UI.LINE2, UI.TINT = "33281C", "4A3A28", "3A2208"
UI.INK, UI.MUTED, UI.DIM = "F3E9D8", "BFAE94", "9A8C77"
UI.ACCENT, UI.ACCENT_HI, UI.ON_ACCENT = "FF8000", "FF9A33", "1A0D00"
UI.WARN, UI.BAD = "E8C33D", "F26B63"

-- "RRGGBB" and an alpha to r, g, b, a (0 to 1).
function UI.color(hex, alpha)
    return tonumber(hex:sub(1, 2), 16) / 255, tonumber(hex:sub(3, 4), 16) / 255,
        tonumber(hex:sub(5, 6), 16) / 255, alpha or 1
end
local color = UI.color

-- Our font, or the game's text font when the file is refused. Key
-- "player" is the game's own font, for text players write (names, notes):
-- it has the fallbacks for every script; ours cover Latin only.
function UI.setFont(fs, key, size)
    if key == "player" then
        fs:SetFont(STANDARD_TEXT_FONT, size, "")
        return
    end
    fs:SetFont(UI.FONTS[key], size, "")
    if not fs:GetFont() then fs:SetFont(STANDARD_TEXT_FONT, size, "") end
end

local texts = {} -- every font string we made, so text can be set again (see Refont)
local buttons = {} -- flat buttons, measured again after a refont

function UI.text(parent, key, size, hex, justify)
    local fs = parent:CreateFontString(nil, "OVERLAY")
    UI.setFont(fs, key, size)
    fs:SetTextColor(color(hex))
    fs:SetJustifyH(justify or "LEFT")
    texts[#texts + 1] = { fs = fs, key = key, size = size }
    return fs
end

-- The game loads a font file the first time it is used, and text set at that
-- moment can stay blank. Setting it again fixes that (as RaidSage Bridge does).
function UI.Refont()
    for _, t in ipairs(texts) do
        local words = t.fs:GetText()
        UI.setFont(t.fs, t.key, t.size)
        t.fs:SetText("")
        t.fs:SetText(words)
    end
    for _, b in ipairs(buttons) do b:setLabel(b.label:GetText()) end
end

function UI.fill(parent, layer, hex, alpha)
    local t = parent:CreateTexture(nil, layer or "BACKGROUND")
    t:SetColorTexture(color(hex, alpha))
    return t
end

-- A 1px border from four textures.
function UI.border(parent, hex)
    local sides = {}
    for i = 1, 4 do sides[i] = UI.fill(parent, "BORDER", hex) end
    sides[1]:SetPoint("TOPLEFT"); sides[1]:SetPoint("TOPRIGHT"); sides[1]:SetHeight(1)
    sides[2]:SetPoint("BOTTOMLEFT"); sides[2]:SetPoint("BOTTOMRIGHT"); sides[2]:SetHeight(1)
    sides[3]:SetPoint("TOPLEFT"); sides[3]:SetPoint("BOTTOMLEFT"); sides[3]:SetWidth(1)
    sides[4]:SetPoint("TOPRIGHT"); sides[4]:SetPoint("BOTTOMRIGHT"); sides[4]:SetWidth(1)
    return sides
end

function UI.dot(parent, size, hex, layer, sublevel)
    local t = parent:CreateTexture(nil, layer or "ARTWORK", nil, sublevel)
    t:SetTexture(UI.DOT)
    t:SetSize(size, size)
    t:SetVertexColor(color(hex))
    return t
end

-- A movable flat window; Esc closes it.
function UI.window(name, width, height)
    local f = CreateFrame("Frame", name, UIParent)
    f:SetSize(width, height)
    f:SetPoint("CENTER")
    UI.fill(f, "BACKGROUND", UI.BG, 0.95):SetAllPoints()
    UI.border(f, UI.LINE2)
    f:SetFrameStrata("DIALOG")
    f:SetMovable(true)
    f:EnableMouse(true)
    f:SetClampedToScreen(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    table.insert(UISpecialFrames, name)
    f:Hide()
    return f
end

-- A flat button; `primary` is the orange one. button:setLabel(words) sizes it.
function UI.button(parent, label, onClick, primary)
    local b = CreateFrame("Button", nil, parent)
    b:SetHeight(24)
    local base, hover = primary and UI.ACCENT or UI.SURFACE2, primary and UI.ACCENT_HI or UI.LINE2
    local bg = UI.fill(b, "BACKGROUND", base)
    bg:SetAllPoints()
    UI.border(b, primary and UI.ACCENT or UI.LINE2)
    b.label = UI.text(b, "bodyBold", 12, primary and UI.ON_ACCENT or UI.INK)
    b.label:SetPoint("CENTER", 0, 0)
    b.setLabel = function(self, words)
        self.label:SetText(words)
        self:SetWidth(math.max(24, 24 + self.label:GetStringWidth()))
    end
    b:setLabel(label)
    buttons[#buttons + 1] = b
    b:SetScript("OnClick", onClick)
    b:SetScript("OnEnter", function() bg:SetColorTexture(color(hover)) end)
    b:SetScript("OnLeave", function() bg:SetColorTexture(color(base)) end)
    return b
end

-- A small square button with one glyph (close cross, minus, plus).
function UI.glyphButton(parent, glyph, size, onClick, boxed)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(size, size)
    local bg
    if boxed then
        bg = UI.fill(b, "BACKGROUND", UI.SURFACE2)
        bg:SetAllPoints()
        UI.border(b, UI.LINE2)
    end
    b.label = UI.text(b, "bodyBold", boxed and 14 or 20, UI.MUTED, "CENTER")
    b.label:SetPoint("CENTER", 0, boxed and 1 or 0)
    b.label:SetText(glyph)
    b:SetScript("OnClick", onClick)
    b:SetScript("OnEnter", function()
        b.label:SetTextColor(color(UI.INK))
        if bg then bg:SetColorTexture(color(UI.LINE)) end
    end)
    b:SetScript("OnLeave", function()
        b.label:SetTextColor(color(UI.MUTED))
        if bg then bg:SetColorTexture(color(UI.SURFACE2)) end
    end)
    return b
end

-- An on/off switch with a label, in place of a checkbox. b.IsOn() reads it.
function UI.toggle(parent, label, width, get, set)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(width, 20)
    local track = UI.fill(b, "BACKGROUND", UI.LINE2)
    track:SetSize(28, 14)
    track:SetPoint("LEFT")
    local knob = UI.dot(b, 10, UI.MUTED, "ARTWORK")
    b.label = UI.text(b, "body", 12.5, UI.INK)
    b.label:SetPoint("LEFT", 38, 0)
    b.label:SetWidth(width - 40)
    b.label:SetText(label)
    b.IsOn = function() return get() and true or false end
    b.refresh = function()
        local on = b.IsOn()
        track:SetColorTexture(color(on and UI.ACCENT or UI.LINE2))
        knob:ClearAllPoints()
        knob:SetPoint("LEFT", track, "LEFT", on and 16 or 2, 0)
        knob:SetVertexColor(color(on and UI.ON_ACCENT or UI.MUTED))
    end
    b:SetScript("OnClick", function()
        set(not b.IsOn())
        b.refresh()
    end)
    b.refresh()
    return b
end

-- A flat number box (mono font).
function UI.numberBox(parent, width)
    local box = CreateFrame("EditBox", nil, parent)
    box:SetSize(width, 20)
    UI.fill(box, "BACKGROUND", UI.SURFACE):SetAllPoints()
    UI.border(box, UI.LINE2)
    box:SetFont(UI.FONTS.mono, 11, "")
    if not box:GetFont() then box:SetFont(STANDARD_TEXT_FONT, 11, "") end
    box:SetTextColor(color(UI.INK))
    box:SetJustifyH("CENTER")
    box:SetTextInsets(4, 4, 0, 0)
    box:SetAutoFocus(false)
    box:SetMaxLetters(5)
    return box
end

-- A small on/off pill for filters (Tank, Relaxed, ...). b.refresh() redraws it.
function UI.chip(parent, label, get, set)
    local b = CreateFrame("Button", nil, parent)
    b:SetHeight(20)
    local bg = UI.fill(b, "BACKGROUND", UI.SURFACE2)
    bg:SetAllPoints()
    UI.border(b, UI.LINE2)
    b.label = UI.text(b, "body", 11.5, UI.INK, "CENTER")
    b.label:SetPoint("CENTER", 0, 0)
    b.label:SetText(label)
    b:SetWidth(math.max(20, 16 + b.label:GetStringWidth()))
    b.IsOn = function() return get() and true or false end
    b.refresh = function()
        local on = b.IsOn()
        bg:SetColorTexture(color(on and UI.ACCENT or UI.SURFACE2))
        b.label:SetTextColor(color(on and UI.ON_ACCENT or UI.INK))
    end
    b:SetScript("OnClick", function()
        set(not b.IsOn())
        b.refresh()
    end)
    b.refresh()
    return b
end

-- A flat one-line text box.
-- player: the box takes text players write (the game's font, see setFont).
function UI.textBox(parent, width, mono, player)
    local box = CreateFrame("EditBox", nil, parent)
    box:SetSize(width, 22)
    UI.fill(box, "BACKGROUND", UI.SURFACE):SetAllPoints()
    UI.border(box, UI.LINE2)
    local font = player and STANDARD_TEXT_FONT or mono and UI.FONTS.mono or UI.FONTS.body
    box:SetFont(font, 12, "")
    if not box:GetFont() then box:SetFont(STANDARD_TEXT_FONT, 12, "") end
    box:SetTextColor(color(UI.INK))
    box:SetTextInsets(6, 6, 0, 0)
    box:SetAutoFocus(false)
    box:SetScript("OnEscapePressed", box.ClearFocus)
    box:SetScript("OnEnterPressed", box.ClearFocus)
    return box
end

-- Uses each font once, out of sight, so the files are loaded before the
-- options window first opens.
function UI.WarmFonts()
    local f = CreateFrame("Frame", nil, UIParent)
    f:SetSize(1, 1)
    f:SetPoint("TOPLEFT", UIParent, "BOTTOMRIGHT", 100, -100)
    f:SetAlpha(0)
    for key in pairs(UI.FONTS) do
        local fs = f:CreateFontString(nil, "OVERLAY")
        UI.setFont(fs, key, 12)
        fs:SetPoint("TOPLEFT")
        fs:SetText("Huddle 0123")
    end
end

ns.host:OnReady(function() UI.WarmFonts() end) -- at login, or at once when loaded later
