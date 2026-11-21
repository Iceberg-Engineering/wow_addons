-- SealBark options window: /sealbark. One page in the RaidSage look
-- (UI.lua). Built on first open.

local _, ns = ...

local WIDTH, HEIGHT, PAD = 380, 424, 14
local UI = ns.UI
local panel

local OPTIONS = {
    { key = "enabled", label = "Warn when I fight without a Seal" },
    { key = "beforePull", label = "Also warn when I target an enemy out of combat" },
    { key = "judgementUsesSeal", label = "Judgement uses up my Seal (classic rule)" },
    { key = "auraReminder", label = "Also warn when none of my Auras is on" },
    { key = "locked", label = "Lock the alert in place (click-through)" },
}

local function heading(parent, words, y)
    local h = UI.text(parent, "bodyBold", 11, UI.ACCENT)
    h:SetPoint("TOPLEFT", PAD, y)
    h:SetText(words:upper())
    return h
end

local function refresh()
    if not panel or not panel:IsShown() then return end
    local db = ns.GetDB()
    for _, t in ipairs(panel.checks) do t.refresh() end
    for key, b in pairs(panel.sounds) do
        local on = db.sound == key
        b.bg:SetColorTexture(UI.color(on and UI.ACCENT or UI.SURFACE2))
        b.label:SetTextColor(UI.color(on and UI.ON_ACCENT or UI.INK))
    end
    panel.custom:SetText(db.sound == "custom" and ("Own file: " .. db.customSound) or "")
    if not panel.rep:HasFocus() then panel.rep:SetText(tostring(db.repeatSeconds or 0)) end
    panel.size:SetText(("%d%%"):format((db.scale or 1) * 100 + 0.5))
    local _, reason = ns.Evaluate(GetTime())
    panel.status:SetText("Now: " .. tostring(reason))
end

local function soundButton(parent, s)
    local b = UI.button(parent, s.label, function()
        ns.SetOption("sound", s.key)
        ns.PlayBark()
        refresh()
    end)
    -- UI.button keeps its background private; add our own to show the pick.
    b.bg = b:CreateTexture(nil, "BACKGROUND", nil, 1)
    b.bg:SetColorTexture(UI.color(UI.SURFACE2))
    b.bg:SetAllPoints()
    b:SetScript("OnEnter", nil)
    b:SetScript("OnLeave", nil)
    return b
end

local function build()
    local f = UI.window("SealBarkOptions", WIDTH, HEIGHT)

    local logo = f:CreateTexture(nil, "ARTWORK")
    logo:SetTexture(UI.LOGO)
    logo:SetSize(30, 30)
    logo:SetPoint("TOPLEFT", 12, -9)
    local word = UI.text(f, "head", 15, UI.INK)
    word:SetPoint("TOPLEFT", 48, -8)
    word:SetText("SealBark")
    local ver = UI.text(f, "mono", 10, UI.DIM)
    ver:SetPoint("LEFT", word, "RIGHT", 6, 0)
    ver:SetText("v" .. ns.VERSION)
    local sub = UI.text(f, "body", 11.5, UI.MUTED)
    sub:SetPoint("TOPLEFT", 48, -27)
    sub:SetText("Barks when you fight without a Seal")
    local close = UI.glyphButton(f, "\195\151", 24, function() f:Hide() end)
    close:SetPoint("TOPRIGHT", -8, -9)
    local line = UI.fill(f, "BORDER", UI.LINE)
    line:SetPoint("TOPLEFT", 1, -46); line:SetPoint("TOPRIGHT", -1, -46); line:SetHeight(1)

    local y = -60
    heading(f, "Alert", y)
    y = y - 20
    f.checks = {}
    for _, o in ipairs(OPTIONS) do
        local t = UI.toggle(f, o.label, WIDTH - 2 * PAD,
            function() return ns.GetDB()[o.key] end,
            function(v) ns.SetOption(o.key, v); refresh() end)
        t:SetPoint("TOPLEFT", PAD, y)
        f.checks[#f.checks + 1] = t
        y = y - 24
    end

    y = y - 10
    heading(f, "Sound", y)
    y = y - 20
    f.sounds = {}
    local x = PAD
    for _, s in ipairs(ns.SOUNDS) do
        local b = soundButton(f, s)
        b:SetPoint("TOPLEFT", x, y)
        x = x + b:GetWidth() + 6
        f.sounds[s.key] = b
    end
    y = y - 30
    f.custom = UI.text(f, "body", 10.5, UI.DIM)
    f.custom:SetPoint("TOPLEFT", PAD, y)
    f.custom:SetWidth(WIDTH - 2 * PAD)
    y = y - 18

    local repLabel = UI.text(f, "body", 12.5, UI.INK)
    repLabel:SetPoint("TOPLEFT", PAD, y - 3)
    repLabel:SetText("Bark again in combat every (seconds, 0 = once)")
    f.rep = UI.numberBox(f, 44)
    f.rep:SetPoint("TOPRIGHT", -PAD, y)
    f.rep:SetMaxLetters(2)
    local function commit(box)
        local n = tonumber(box:GetText())
        if n then
            ns.SetOption("repeatSeconds", math.max(0, math.min(60, math.floor(n))))
        end
        box:ClearFocus()
        refresh()
    end
    f.rep:SetScript("OnEnterPressed", commit)
    f.rep:SetScript("OnEditFocusLost", commit)
    f.rep:SetScript("OnEscapePressed", function(box) box:ClearFocus(); refresh() end)
    y = y - 34

    heading(f, "Look", y)
    y = y - 22
    local sizeLabel = UI.text(f, "body", 12.5, UI.INK)
    sizeLabel:SetPoint("TOPLEFT", PAD, y - 3)
    sizeLabel:SetText("Alert size")
    local plus = UI.glyphButton(f, "+", 20, function()
        ns.SetAlertScale((ns.GetDB().scale or 1) + 0.1); refresh()
    end, true)
    plus:SetPoint("TOPRIGHT", -PAD, y)
    f.size = UI.text(f, "mono", 11, UI.INK, "CENTER")
    f.size:SetWidth(44)
    f.size:SetPoint("RIGHT", plus, "LEFT", -4, 0)
    local minus = UI.glyphButton(f, "-", 20, function()
        ns.SetAlertScale((ns.GetDB().scale or 1) - 0.1); refresh()
    end, true)
    minus:SetPoint("RIGHT", f.size, "LEFT", -4, 0)
    y = y - 30

    local test = UI.button(f, "Test alert", function()
        ns.TestAlert()
        ns.PlayBark()
    end, true)
    test:SetPoint("TOPLEFT", PAD, y)
    local reset = UI.button(f, "Reset position", function()
        ns.GetDB().alertPos = nil
        ns.ResetAlertPosition()
    end)
    reset:SetPoint("LEFT", test, "RIGHT", 6, 0)

    f.status = UI.text(f, "body", 11, UI.MUTED)
    f.status:SetPoint("BOTTOMLEFT", PAD, 30)
    f.status:SetWidth(WIDTH - 2 * PAD)
    local foot = UI.text(f, "body", 10, UI.DIM)
    foot:SetPoint("BOTTOMLEFT", PAD, 12)
    foot:SetText("/sealbark help lists the commands. MIT, Iceberg Engineering AB.")

    local acc = 0
    f:SetScript("OnUpdate", function(_, dt)
        acc = acc + dt
        if acc >= 0.5 then acc = 0; refresh() end
    end)
    f:SetScript("OnShow", function() UI.Refont(); refresh() end)
    return f
end

function ns.ToggleOptions()
    panel = panel or build()
    if panel:IsShown() then panel:Hide() else panel:Show() end
end
