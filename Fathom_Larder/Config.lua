-- Larder options window: /larder config. Drawn with the RaidSage look
-- (UI.lua) and three tabs: Settings, Buff food and About. Built on first
-- open so it costs nothing until it is used.

local addonName, ns = ...

local WIDTH, HEIGHT, PAD = 440, 560, 14
local UI = ns.UI
local TABS = { { id = "settings", label = "Settings" }, { id = "buff", label = "Buff food" }, { id = "about", label = "About" } }
local panel
local LayoutSettings -- below; Refresh lays the settings out again
local NOTE_PENDING = "Update waiting for combat to end (or the macro window to close)."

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
        label = "Show buffs I can cast that my group or I are missing; click the box to cast them out of combat",
        get = function(db) return db.groupBuffs == true end,
        set = function(v) ns.GroupBuffs.SetEnabled(v) end,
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
    local class = ns.PlayerClass()
    local list = { "auto" }
    for _, s in ipairs(ns.Buff.SPECS[class] or {}) do table.insert(list, s.key) end
    for i, key in ipairs(list) do
        if key == db.spec then return list[i % #list + 1] end
    end
    return list[2] or "auto"
end

-- Other addons by the same author, for the About tab.
local OTHER_ADDONS = {
    {
        folder = "RaidSage_Bridge", name = "RaidSage Bridge",
        line = "Load the raid plan from RaidSage: invite, sort groups, show your jobs.",
        url = "raidsage.io",
    },
}

local function AddonVersion()
    local get = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
    -- This build's own folder: Larder standalone, or Fathom_Larder (whose
    -- version is Fathom's; tools/build.lua keeps them equal).
    return get and get(addonName, "Version") or "?"
end

local function IsInstalled(folder)
    if C_AddOns and C_AddOns.DoesAddOnExist then return C_AddOns.DoesAddOnExist(folder) end
    local info = (C_AddOns and C_AddOns.GetAddOnInfo) or GetAddOnInfo
    if info then
        local name, _, _, _, reason = info(folder)
        return name ~= nil and reason ~= "MISSING"
    end
    return false
end

local function Refresh()
    if not panel or not panel:IsShown() then return end
    local db = ns.GetDB()
    for _, t in ipairs(panel.checks) do t.refresh() end
    local _, spec, auto = ns.ActiveSpec()
    panel.size:SetText(("%d%%"):format((db.reminderScale or 1) * 100 + 0.5))
    panel.spec:setLabel(ns.Buff.SpecLabel(spec) .. (auto and " (auto)" or ""))
    local weights = ns.CurrentWeights()
    for stat, box in pairs(panel.weights) do
        if not box:HasFocus() then box:SetText(FormatWeight(weights[stat])) end
    end
    local _, pending = ns.GetState()
    panel.hp:SetText(PickLine("hp"))
    panel.mp:SetText(PickLine("mp"))
    panel.buff:SetText(PickLine("buff"))
    panel.buffPick:SetText(PickLine("buff"))
    panel.note:SetText(pending and NOTE_PENDING or "")
    LayoutSettings(panel)
end
-- The kit restyled: redraw states, and mark the open tab again.
ns.host:On("THEME_CHANGED", function()
    if panel and panel.SetTab and panel.tab then panel:SetTab(panel.tab) end
    Refresh()
end)
ns.OnUpdated = Refresh

local function SetTab(f, id)
    f.tab = id
    for _, t in ipairs(TABS) do
        local on = t.id == id
        local b = f.tabs[t.id]
        if on then f.pages[t.id]:Show() else f.pages[t.id]:Hide() end
        if on then b.line:Show() else b.line:Hide() end
        b.label:SetTextColor(UI.color(on and UI.INK or UI.MUTED))
    end
end

local function Header(f)
    local logo = f:CreateTexture(nil, "ARTWORK")
    logo:SetTexture(UI.LOGO)
    logo:SetSize(28, 28)
    logo:SetPoint("TOPLEFT", 12, -9)
    f.word = UI.text(f, "head", 15, UI.INK)
    f.word:SetPoint("TOPLEFT", 48, -8)
    f.word:SetText("larder")
    local tail = UI.text(f, "head", 15, UI.MUTED)
    tail:SetPoint("LEFT", f.word, "RIGHT", 5, 0)
    tail:SetText("options")
    local close = UI.glyphButton(f, "\195\151", 24, function() f:Hide() end)
    close:SetPoint("TOPRIGHT", -8, -9)
    f.close = close
    -- Under the title and clear of the close button; wraps at big text sizes.
    local sub = UI.text(f, "body", 11.5, UI.MUTED)
    sub:SetPoint("TOPLEFT", f.word, "BOTTOMLEFT", 0, -2)
    sub:SetWidth(WIDTH - 48 - 40)
    sub:SetText("Your best food, water, potions and buff food, one button each.")
    f.sub = sub
    local line = UI.fill(f, "BORDER", UI.LINE)
    line:SetHeight(1)
    f.headerRule = line
end

-- The rule under the title and subtitle at -46, or lower when the bigger
-- text wraps the subtitle; the tab bar and the pages move down with it.
-- Again on show, since a font can finish loading after the build.
local function LayoutHeader(f)
    local bottom = 8 + (f.word:GetStringHeight() or 0) + 2 + (f.sub:GetStringHeight() or 0) + 4
    local y = math.max(46, math.ceil(bottom))
    f.headerY = y
    f.headerRule:ClearAllPoints()
    f.headerRule:SetPoint("TOPLEFT", 1, -y); f.headerRule:SetPoint("TOPRIGHT", -1, -y)
    f.tabBar:ClearAllPoints()
    f.tabBar:SetPoint("TOPLEFT", 1, -(y + 1))
    f.tabBar:SetPoint("TOPRIGHT", -1, -(y + 1))
    for _, page in pairs(f.pages) do
        page:ClearAllPoints()
        page:SetPoint("TOPLEFT", 1, -(y + 32))
        page:SetPoint("BOTTOMRIGHT", -1, 1)
    end
end

local function Tabs(f)
    local bar = CreateFrame("Frame", nil, f)
    bar:SetHeight(30)
    f.tabBar = bar
    local rule = UI.fill(bar, "BORDER", UI.LINE)
    rule:SetPoint("BOTTOMLEFT"); rule:SetPoint("BOTTOMRIGHT"); rule:SetHeight(1)
    f.tabs, f.pages = {}, {}
    for _, t in ipairs(TABS) do
        local b = CreateFrame("Button", nil, bar)
        b.label = UI.text(b, "body", 12.5, UI.MUTED, "CENTER")
        b.label:SetPoint("CENTER", 0, 1)
        b.label:SetText(t.label)
        b:SetHeight(30)
        b.line = UI.fill(b, "OVERLAY", UI.ACCENT)
        b.line:SetHeight(2)
        b.line:SetPoint("BOTTOMLEFT"); b.line:SetPoint("BOTTOMRIGHT")
        b.line:Hide()
        b:SetScript("OnClick", function() SetTab(f, t.id) end)
        b:SetScript("OnEnter", function() if f.tab ~= t.id then b.label:SetTextColor(UI.color(UI.INK)) end end)
        b:SetScript("OnLeave", function() if f.tab ~= t.id then b.label:SetTextColor(UI.color(UI.MUTED)) end end)
        f.tabs[t.id] = b
        local page = CreateFrame("Frame", nil, f) -- placed by LayoutHeader
        page:Hide()
        f.pages[t.id] = page
    end
end

-- Sizes and places the tabs from their text; again on show, since a font
-- can finish loading after the window is built.
local function LayoutTabs(f)
    local x = 10
    for _, t in ipairs(TABS) do
        local b = f.tabs[t.id]
        local width = math.max(60, b.label:GetStringWidth() + 26)
        b:SetWidth(width)
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", x, 0)
        x = x + width + 2
    end
end

local function Heading(page, label, y)
    local fs = UI.text(page, "bodyBold", 12.5, UI.INK)
    fs:SetPoint("TOPLEFT", PAD, y)
    fs:SetText(label)
    return fs
end

local function Help(page, width)
    local fs = UI.text(page, "body", 11.5, UI.MUTED)
    fs:SetWidth(width or (WIDTH - PAD * 2))
    return fs
end

-- Places the settings rows from their measured heights: a toggle is as tall
-- as its label (a long one wraps at the bigger text sizes), and the help
-- under "Currently using" pushes the Rebuild button down, growing the
-- window when it has to. Again on show and after each refresh, since fonts
-- and the item names change what the text measures.
function LayoutSettings(f)
    local s = f.settings
    if not s then return end
    local y = -12
    for _, t in ipairs(f.checks) do
        local h = math.max(UI.px(20), math.ceil(t.label:GetStringHeight() or 0))
        t:SetHeight(h)
        t:ClearAllPoints()
        t:SetPoint("TOPLEFT", PAD, y)
        y = y - h - 4
    end
    local row = math.max(f.sizeDown:GetHeight(), UI.px(20))
    f.sizeDown:ClearAllPoints()
    f.sizeDown:SetPoint("TOPLEFT", PAD + 150, y - 2)
    y = y - row - 14
    s.rule:ClearAllPoints()
    s.rule:SetPoint("TOPLEFT", PAD, y); s.rule:SetPoint("TOPRIGHT", -PAD, y)
    s.header:ClearAllPoints()
    s.header:SetPoint("TOPLEFT", PAD, y - 12)
    y = y - 12 - math.max(14, s.header:GetStringHeight() or 0)
    for _, fs in ipairs({ f.hp, f.mp, f.buff }) do
        -- Anchored one under the other 6 px apart, an empty one too.
        local text = fs:GetText()
        y = y - 6 - ((text and text ~= "") and (fs:GetStringHeight() or 0) or 0)
    end
    -- Room for the waiting note whether it shows or not, so nothing moves
    -- when it comes and goes.
    y = y - 6 - (s.noteRoom or 0)
    -- Rebuild now stays at the bottom; the window grows only when the help
    -- would reach it.
    local needed = (f.headerY or 46) + 32 + (-y) + 12 + f.rebuild:GetHeight() + 12
    f:SetHeight(math.max(HEIGHT, math.ceil(needed)))
end

local function BuildSettings(f, page)
    f.checks = {}
    f.settings = {}
    for i, opt in ipairs(OPTIONS) do
        local t = UI.toggle(page, opt.label, WIDTH - PAD * 2, function() return opt.get(ns.GetDB()) end, function(v)
            opt.set(v)
            Refresh()
        end)
        f.checks[i] = t
    end

    -- No XP buff reminder size.
    local sizeLabel = UI.text(page, "body", 12.5, UI.INK)
    sizeLabel:SetText("Reminder size")
    f.settings.sizeLabel = sizeLabel
    local function Step(delta)
        ns.SetReminderScale((ns.GetDB().reminderScale or 1) + delta)
        Refresh()
    end
    f.sizeDown = UI.glyphButton(page, "-", 20, function() Step(-0.1) end, true)
    sizeLabel:SetPoint("LEFT", f.sizeDown, "LEFT", -112, 0)
    f.size = UI.text(page, "mono", 11, UI.INK, "CENTER")
    f.size:SetWidth(44)
    f.size:SetPoint("LEFT", f.sizeDown, "RIGHT", 4, 0)
    f.sizeUp = UI.glyphButton(page, "+", 20, function() Step(0.1) end, true)
    f.sizeUp:SetPoint("LEFT", f.size, "RIGHT", 4, 0)

    local rule = UI.fill(page, "BORDER", UI.LINE)
    rule:SetHeight(1)
    f.settings.rule = rule
    local header = Heading(page, "Currently using", 0)
    f.settings.header = header
    f.hp = Help(page); f.hp:SetPoint("TOPLEFT", header, "BOTTOMLEFT", 0, -6)
    f.mp = Help(page); f.mp:SetPoint("TOPLEFT", f.hp, "BOTTOMLEFT", 0, -6)
    f.buff = Help(page); f.buff:SetPoint("TOPLEFT", f.mp, "BOTTOMLEFT", 0, -6)
    f.note = UI.text(page, "body", 11.5, UI.WARN)
    f.note:SetWidth(WIDTH - PAD * 2)
    f.note:SetPoint("TOPLEFT", f.buff, "BOTTOMLEFT", 0, -6)
    f.note:SetText(NOTE_PENDING)
    f.settings.noteRoom = f.note:GetStringHeight() or 14
    f.note:SetText("")

    f.rebuild = UI.button(page, "Rebuild now", function()
        if not ns.GetDB().enabled then
            ns.Print("automatic updates are off; switch them on in Settings first.")
            return
        end
        ns.Core.BagsChanged() -- a rebuild by hand reads the bags again
        ns.Update()
        local _, pending = ns.GetState()
        if pending then
            ns.Print("in combat or macro window open; will rebuild afterwards.")
        end
        Refresh()
    end, true)
    f.rebuild:SetPoint("BOTTOMRIGHT", -PAD, 12)
    LayoutSettings(f)
end

local function BuildBuff(f, page)
    local h = Heading(page, "Stat weights for", -16)
    f.spec = UI.button(page, "?", function()
        ns.SetSpec(NextSpec())
        Refresh()
    end)
    f.spec:SetPoint("LEFT", h, "RIGHT", 10, 0)
    local hint = Help(page)
    hint:SetPoint("TOPLEFT", PAD, -42)
    hint:SetText("Click the spec to change it. Each number is the value of one point of that stat; 0 ignores it. Press Enter to save.")

    f.weights = {}
    local colWidth = (WIDTH - PAD * 2) / 2
    -- Under the hint, however many lines it wraps to.
    local y = -math.max(84, math.ceil(42 + (hint:GetStringHeight() or 28) + 14))
    local rowStep = math.max(28, UI.px(20) + 8)
    for i, stat in ipairs(ns.Buff.STATS) do
        local col, row = (i - 1) % 2, math.floor((i - 1) / 2)
        local label = UI.text(page, "body", 12, UI.INK)
        label:SetPoint("TOPLEFT", PAD + col * colWidth, y - row * rowStep - 4)
        label:SetText(ns.Buff.STAT_LABELS[stat])
        local box = UI.numberBox(page, 48)
        box:SetPoint("TOPLEFT", PAD + col * colWidth + colWidth - 62, y - row * rowStep)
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
            if tonumber(self:GetText()) then commit(self) else Refresh() end
        end)
        box:SetScript("OnEscapePressed", function(self)
            self:ClearFocus()
            Refresh()
        end)
        f.weights[stat] = box
    end
    y = y - math.ceil(#ns.Buff.STATS / 2) * rowStep - 8

    f.reset = UI.button(page, "Defaults", function()
        ns.ResetWeights()
        Refresh()
    end)
    f.reset:SetPoint("TOPRIGHT", -PAD, y)
    y = y - 40
    local rule = UI.fill(page, "BORDER", UI.LINE)
    rule:SetPoint("TOPLEFT", PAD, y); rule:SetPoint("TOPRIGHT", -PAD, y); rule:SetHeight(1)
    local header = Heading(page, "Larder Buff eats", y - 12)
    f.buffPick = Help(page)
    f.buffPick:SetPoint("TOPLEFT", header, "BOTTOMLEFT", 0, -6)
end

-- A card's height from its measured text; returns it.
local function FitCard(e)
    local function tall(fs) return fs:GetStringHeight() or 14 end
    local h = 10 + tall(e.title) + 4 + tall(e.line) + 4 + tall(e.url) + 10
    h = math.max(64, math.ceil(h))
    e.card:SetHeight(h)
    return h
end

-- The About cards again from their measured heights (fonts can finish
-- loading after the window is built).
local function LayoutAbout(f)
    local y = f.aboutTop
    if not y then return end
    for _, e in ipairs(f.others) do
        e.card:ClearAllPoints()
        e.card:SetPoint("TOPLEFT", PAD, y)
        e.card:SetPoint("TOPRIGHT", -PAD, y)
        y = y - FitCard(e) - 8
    end
end

local function BuildAbout(f, page)
    local logo = page:CreateTexture(nil, "ARTWORK")
    logo:SetTexture(UI.LOGO)
    logo:SetSize(56, 56)
    logo:SetPoint("TOPLEFT", PAD, -16)
    local name = UI.text(page, "head", 20, UI.INK)
    name:SetPoint("TOPLEFT", PAD + 68, -20)
    name:SetText("larder")
    f.version = UI.text(page, "mono", 11, UI.ACCENT)
    f.version:SetPoint("LEFT", name, "RIGHT", 8, -1)
    if ns.host and ns.host.isFathom then
        f.version:SetText(("v%s (in %s)"):format(AddonVersion(), Fathom.NAME))
    else
        f.version:SetText("v" .. AddonVersion())
    end
    local by = Help(page, WIDTH - PAD * 2 - 68)
    by:SetPoint("TOPLEFT", PAD + 68, -46)
    by:SetText("Made by Iceberg Engineering AB. Free and open source (MIT licence).")

    local rule = UI.fill(page, "BORDER", UI.LINE)
    rule:SetPoint("TOPLEFT", PAD, -92); rule:SetPoint("TOPRIGHT", -PAD, -92); rule:SetHeight(1)
    Heading(page, "More addons from us", -106)
    f.others = {}
    local y = -134
    for _, a in ipairs(OTHER_ADDONS) do
        local card = CreateFrame("Frame", nil, page)
        card:SetPoint("TOPLEFT", PAD, y)
        card:SetPoint("TOPRIGHT", -PAD, y)
        UI.fill(card, "BACKGROUND", UI.SURFACE):SetAllPoints()
        UI.border(card, UI.LINE2)
        -- Title, line and address stacked, the card as tall as they are.
        local title = UI.text(card, "bodyBold", 12.5, UI.INK)
        title:SetPoint("TOPLEFT", 12, -10)
        title:SetText(a.name)
        local state = UI.text(card, "mono", 10, IsInstalled(a.folder) and UI.ACCENT or UI.DIM, "RIGHT")
        state:SetPoint("TOPRIGHT", -12, -11)
        state:SetText(IsInstalled(a.folder) and "installed" or "not installed")
        local line = UI.text(card, "body", 11.5, UI.MUTED)
        line:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -4)
        line:SetWidth(WIDTH - PAD * 2 - 24)
        line:SetText(a.line)
        local url = UI.text(card, "mono", 10, UI.ACCENT)
        url:SetPoint("TOPLEFT", line, "BOTTOMLEFT", 0, -4)
        url:SetText(a.url)
        local entry = { card = card, title = title, state = state, line = line, url = url }
        f.others[#f.others + 1] = entry
        y = y - FitCard(entry) - 8
    end
    f.aboutTop = -134
end

local function Build()
    local f = UI.window("LarderConfigFrame", WIDTH, HEIGHT)
    Header(f)
    Tabs(f)
    LayoutHeader(f)
    BuildSettings(f, f.pages.settings)
    BuildBuff(f, f.pages.buff)
    BuildAbout(f, f.pages.about)
    f.SetTab = SetTab
    LayoutTabs(f)
    SetTab(f, "settings")
    f:SetScript("OnShow", function()
        Refresh()
        -- Fonts can finish loading a moment after first use; set text again.
        local function again() UI.Refont(); LayoutHeader(f); LayoutTabs(f); LayoutAbout(f); Refresh() end -- (Refresh lays the settings out)
        again()
        C_Timer.After(0, again)
        C_Timer.After(0.3, again)
    end)
    return f
end

function ns.ShowConfig()
    panel = panel or Build()
    panel:Show()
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
