-- Larder options window: /larder config. Plain frames only (no Settings
-- API), built on first open so it costs nothing until it is used.

local _, ns = ...

local WIDTH, PAD = 380, 14
local panel

local OPTIONS = {
    {
        label = "Keep the macros updated automatically",
        get = function(db) return db.enabled end,
        set = function(v) ns.SetOption("enabled", v) end,
    },
    {
        label = "While levelling, eat bonus-XP food first",
        get = function(db) return db.xpFood end,
        set = function(v) ns.SetOption("xpFood", v) end,
    },
    {
        label = "Between XP foods, pick by my spec's stats (not most health)",
        get = function(db) return db.xpBySpec ~= false end,
        set = function(v) ns.SetOption("xpBySpec", v) end,
    },
    {
        label = "Allow any Well Fed food (raid buff food)",
        get = function(db) return db.buffFood end,
        set = function(v) ns.SetOption("buffFood", v) end,
    },
    {
        label = "In combat, use the potion before the healthstone / mana gem",
        get = function(db) return db.order == "potion" end,
        set = function(v) ns.SetOption("order", v and "potion" or "stone") end,
    },
    {
        label = "Keep a Larder Buff macro on the best buff food for my spec",
        get = function(db) return db.buffMacro end,
        set = function(v) ns.SetOption("buffMacro", v) end,
    },
    {
        label = "Remind me outside cities when I have no XP buff (levelling)",
        get = function(db) return db.xpReminder end,
        set = function(v)
            ns.GetDB().xpReminder = v
            if ns.RefreshReminder then ns.RefreshReminder() end
        end,
    },
    {
        label = "Show the minimap button",
        get = function(db) return not (db.minimap and db.minimap.hide) end,
        set = function(v) ns.SetMinimapShown(v) end,
    },
    {
        label = "Create new macros for this character only",
        get = function(db) return db.perCharacter end,
        set = function(v) ns.SetOption("perCharacter", v) end,
    },
}

local function PickLine(key)
    local name = ns.MACRO_NAMES[key]
    local result = ns.GetState()
    local chosen = result and result[key] and result[key].chosen
    if not result then
        return name .. ": not scanned yet"
    elseif not chosen then
        return name .. ": not used on this character"
    end
    if key == "buff" then
        local best = chosen.buff
        return best and ("%s: %s (%s)"):format(name, ns.ItemLabel(best.id), ns.Buff.Describe(best.stats))
            or name .. ": no buff food in your bags suits this spec"
    end
    local combat = {}
    for i, id in ipairs(chosen.combat) do combat[i] = ns.ItemLabel(id) end
    return ("%s\n  resting: %s\n  combat: %s"):format(name, ns.ItemLabel(chosen.rest),
        #combat > 0 and table.concat(combat, " then ") or "none")
end

local function FormatWeight(v)
    return (("%.2f"):format(v or 0):gsub("0+$", ""):gsub("%.$", ""))
end

-- Spec button order: Auto, then the class's specs.
local function NextSpec()
    local db = ns.GetDB()
    local _, class = UnitClass("player")
    local list = { "auto" }
    for _, s in ipairs(ns.Buff.SPECS[class] or {}) do table.insert(list, s.key) end
    for i, key in ipairs(list) do
        if key == db.spec then return list[i % #list + 1] end
    end
    return list[2] or "auto"
end

local function Refresh()
    if not panel or not panel:IsShown() then return end
    local db = ns.GetDB()
    for i, opt in ipairs(OPTIONS) do
        panel.checks[i]:SetChecked(opt.get(db) and true or false)
    end
    local _, spec, auto = ns.ActiveSpec()
    panel.size:SetText(("%d%%"):format((db.reminderScale or 1) * 100 + 0.5))
    panel.spec:SetText(ns.Buff.SpecLabel(spec) .. (auto and " (auto)" or ""))
    local weights = ns.CurrentWeights()
    for stat, box in pairs(panel.weights) do
        if not box:HasFocus() then box:SetText(FormatWeight(weights[stat])) end
    end
    local _, pending = ns.GetState()
    panel.hp:SetText(PickLine("hp"))
    panel.mp:SetText(PickLine("mp"))
    panel.buff:SetText(PickLine("buff"))
    panel.note:SetText(pending and "Update waiting for combat to end (or the macro window to close)." or "")
end
ns.OnUpdated = Refresh

local function Build()
    local f = CreateFrame("Frame", "LarderConfigFrame", UIParent, "BasicFrameTemplateWithInset")
    f:SetSize(WIDTH, 718)
    f:SetPoint("CENTER")
    f:SetFrameStrata("DIALOG")
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    f:SetScript("OnShow", Refresh)
    f:Hide()
    -- Esc closes it.
    table.insert(UISpecialFrames, "LarderConfigFrame")

    -- BasicFrameTemplateWithInset provides TitleText; fall back just in case.
    local title = f.TitleText
    if not title then
        title = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        title:SetPoint("TOP", f, "TOP", 0, -5)
    end
    title:SetText("Larder")

    f.checks = {}
    local y = -32
    for i, opt in ipairs(OPTIONS) do
        local cb = CreateFrame("CheckButton", nil, f, "UICheckButtonTemplate")
        cb:SetSize(24, 24)
        cb:SetPoint("TOPLEFT", f, "TOPLEFT", PAD, y)
        cb:SetScript("OnClick", function(self)
            opt.set(self:GetChecked() and true or false)
            Refresh()
        end)
        -- Use the template's own label (.Text on modern clients, .text on
        -- older ones) so clicking the text toggles the box too.
        local label = cb.Text or cb.text
        if not label then
            label = cb:CreateFontString(nil, "OVERLAY")
        end
        label:SetFontObject("GameFontHighlightSmall")
        label:ClearAllPoints()
        label:SetPoint("LEFT", cb, "RIGHT", 2, 0)
        label:SetWidth(WIDTH - PAD * 2 - 30)
        label:SetJustifyH("LEFT")
        label:SetText(opt.label)
        cb:SetHitRectInsets(0, -(WIDTH - PAD * 2 - 30), 0, 0)
        f.checks[i] = cb
        y = y - 26
    end

    -- No XP buff reminder size.
    local sizeLabel = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    sizeLabel:SetPoint("TOPLEFT", f, "TOPLEFT", PAD + 4, y - 6)
    sizeLabel:SetText("Reminder size")
    local function SizeButton(text, delta, x)
        local b = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        b:SetSize(24, 20)
        b:SetPoint("TOPLEFT", f, "TOPLEFT", x, y - 2)
        b:SetText(text)
        b:SetScript("OnClick", function()
            ns.SetReminderScale((ns.GetDB().reminderScale or 1) + delta)
            Refresh()
        end)
        return b
    end
    f.sizeDown = SizeButton("-", -0.1, PAD + 110)
    f.size = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.size:SetPoint("TOPLEFT", f, "TOPLEFT", PAD + 140, y - 6)
    f.sizeUp = SizeButton("+", 0.1, PAD + 182)
    y = y - 26

    -- Buff food stat weights for the active spec.
    local wHeader = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    wHeader:SetPoint("TOPLEFT", f, "TOPLEFT", PAD, y - 8)
    wHeader:SetText("Buff food stat weights for")
    local specButton = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    specButton:SetSize(140, 22)
    specButton:SetPoint("LEFT", wHeader, "RIGHT", 8, 0)
    specButton:SetScript("OnClick", function()
        ns.SetSpec(NextSpec())
        Refresh()
    end)
    f.spec = specButton
    y = y - 38

    f.weights = {}
    local colWidth = (WIDTH - PAD * 2) / 2
    for i, stat in ipairs(ns.Buff.STATS) do
        local col, row = (i - 1) % 2, math.floor((i - 1) / 2)
        local label = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        label:SetPoint("TOPLEFT", f, "TOPLEFT", PAD + col * colWidth, y - row * 24 - 4)
        label:SetText(ns.Buff.STAT_LABELS[stat])
        local box = CreateFrame("EditBox", nil, f, "InputBoxTemplate")
        box:SetSize(44, 20)
        box:SetPoint("TOPLEFT", f, "TOPLEFT", PAD + col * colWidth + colWidth - 56, y - row * 24)
        box:SetAutoFocus(false)
        box:SetMaxLetters(5)
        local function commit(self)
            local n = tonumber(self:GetText())
            if n and n >= 0 and n <= 10 then
                local default = (ns.Buff.DEFAULT_WEIGHTS[(ns.ActiveSpec())] or {})[stat] or 0
                ns.SetWeight(stat, n ~= default and n or nil)
            end
            self:ClearFocus()
            Refresh()
        end
        box:SetScript("OnEnterPressed", commit)
        box:SetScript("OnEditFocusLost", function(self)
            local n = tonumber(self:GetText())
            if n then commit(self) else Refresh() end
        end)
        box:SetScript("OnEscapePressed", function(self)
            self:ClearFocus()
            Refresh()
        end)
        f.weights[stat] = box
    end
    y = y - math.ceil(#ns.Buff.STATS / 2) * 24 - 4

    local hint = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    hint:SetPoint("TOPLEFT", f, "TOPLEFT", PAD, y - 4)
    hint:SetWidth(WIDTH - PAD * 2 - 90)
    hint:SetJustifyH("LEFT")
    hint:SetText("Value of one point of each stat. 0 ignores it.")
    local reset = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    reset:SetSize(80, 20)
    reset:SetPoint("TOPRIGHT", f, "TOPRIGHT", -PAD, y)
    reset:SetText("Defaults")
    reset:SetScript("OnClick", function()
        ns.ResetWeights()
        Refresh()
    end)
    f.reset = reset
    y = y - 26

    local header = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    header:SetPoint("TOPLEFT", f, "TOPLEFT", PAD, y - 8)
    header:SetText("Currently using")

    local function Line(anchor, offset)
        local fs = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        fs:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, offset)
        fs:SetWidth(WIDTH - PAD * 2)
        fs:SetJustifyH("LEFT")
        return fs
    end
    f.hp = Line(header, -6)
    f.mp = Line(f.hp, -8)
    f.buff = Line(f.mp, -8)
    f.note = Line(f.buff, -8)
    f.note:SetTextColor(1, 0.82, 0)

    local rebuild = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    rebuild:SetSize(110, 22)
    rebuild:SetPoint("BOTTOM", f, "BOTTOM", 0, 12)
    rebuild:SetText("Rebuild now")
    rebuild:SetScript("OnClick", function()
        if not ns.GetDB().enabled then
            ns.Print("automatic updates are off; tick the first box to turn them on.")
            return
        end
        ns.Update()
        local _, pending = ns.GetState()
        if pending then
            ns.Print("in combat or macro window open; will rebuild afterwards.")
        end
        Refresh()
    end)
    f.rebuild = rebuild

    return f
end

function ns.ToggleConfig()
    panel = panel or Build()
    if panel:IsShown() then
        panel:Hide()
    else
        panel:Show()
    end
end

ns.GetConfigFrame = function() return panel end
