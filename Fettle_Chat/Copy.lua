-- Chinwag copy box: shows text selected, ready for Ctrl+C. Used for a tab's
-- lines, a single line (click its timestamp) and web addresses from chat.

local _, ns = ...
local UI = ns.UI

local Copy = {}
ns.Copy = Copy

local f

local function build()
    f = UI.window("ChinwagCopyFrame", 560, 380)
    f.title = UI.text(f, "head", 14, UI.INK)
    f.title:SetPoint("TOPLEFT", 14, -12)
    f.hint = UI.text(f, "body", 11.5, UI.MUTED)
    f.hint:SetPoint("BOTTOMLEFT", 14, 10)
    f.hint:SetText("Ctrl+C copies the selected text. Esc closes.")
    local close = UI.glyphButton(f, "\195\151", 22, function() f:Hide() end)
    close:SetPoint("TOPRIGHT", -6, -6)

    f.scroll = CreateFrame("ScrollFrame", nil, f)
    f.scroll:SetPoint("TOPLEFT", 12, -38)
    f.scroll:SetPoint("BOTTOMRIGHT", -12, 30)
    UI.fill(f.scroll, "BACKGROUND", UI.SURFACE, 0.8):SetAllPoints()
    f.scroll:EnableMouseWheel(true)
    f.scroll:SetScript("OnMouseWheel", function(self, delta)
        local y = self:GetVerticalScroll() - delta * 40
        local max = self:GetVerticalScrollRange() or 0
        self:SetVerticalScroll(math.min(math.max(y, 0), max))
    end)

    f.box = CreateFrame("EditBox", nil, f.scroll)
    f.box:SetMultiLine(true)
    f.box:SetAutoFocus(false)
    f.box:SetMaxLetters(0)
    f.box:SetWidth(520)
    f.box:SetTextInsets(6, 6, 6, 6)
    UI.setFont(f.box, "body", 12.5)
    -- The game's font if the theme's isn't there, at the text size in
    -- windows when the kit has one.
    if not f.box:GetFont() then f.box:SetFont(STANDARD_TEXT_FONT, UI.sized and UI.sized(12.5) or 12.5, "") end
    f.box:SetTextColor(UI.color(UI.INK))
    f.scroll:SetScrollChild(f.box)
    f.box:SetScript("OnEscapePressed", function() f:Hide() end)
    -- Read-only: typing puts the text back and selects it again.
    f.box:SetScript("OnTextChanged", function(self, user)
        if user then
            self:SetText(f.content or "")
            self:HighlightText()
        end
    end)
    -- Keep the cursor in view while selecting with the keyboard.
    f.box:SetScript("OnCursorChanged", function(_, _, y, _, h)
        local top = f.scroll:GetVerticalScroll()
        local height = f.scroll:GetHeight()
        y = -y
        if y < top then
            f.scroll:SetVerticalScroll(y)
        elseif y + h > top + height then
            f.scroll:SetVerticalScroll(y + h - height)
        end
    end)
end

-- Shows `text` selected. atEnd: start at the bottom (newest chat lines).
function Copy.Show(title, text, atEnd)
    if not f then build() end
    f.content = text or ""
    f.title:SetText(title or "Copy")
    f.box:SetText(f.content)
    f:Show()
    f.box:SetFocus()
    f.box:HighlightText()
    f.box:SetCursorPosition(atEnd and #f.content or 0)
    f.box:HighlightText()
    -- The box only knows its height after a frame; then show the newest lines.
    if atEnd and C_Timer then
        C_Timer.After(0, function()
            f.scroll:SetVerticalScroll(f.scroll:GetVerticalScrollRange() or 0)
        end)
    end
end

function Copy.Frame() return f end
