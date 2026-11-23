-- Fettle_Options: the settings window. Loaded by /fettle (or the AddOns
-- settings list) and never before, so it costs nothing until opened.
--
-- Left: a list of pages (General, one per loaded module that registered a
-- page, About). Right: the page, built the first time it is shown. Controls
-- read settings through functions, so after PROFILE_CHANGED a refresh is
-- enough; after THEME_CHANGED the kit restyles every widget.

local _, ns = ...
local F = Fettle
local Kit = ns.Kit

Kit.theme = function() return F.theme or F.Themes.builtin.raidsage end
Kit.setFont = function(fs, which, size) F.Themes.SetFont(fs, which, size) end

local Options = {}
ns.Options = Options

local WIDTH, HEIGHT, NAV = 720, 520, 170
local window, nav, body
local pages, order = {}, {}   -- [key] = { title, build, frame, controls }
local navButtons = {}
local current
local needsReload = false

---------------------------------------------------------------------------
-- Pages
---------------------------------------------------------------------------

local function statusText(m)
    local s = F.Modules.state[m.key] or { status = "off" }
    local words = {
        loaded = "on", off = "off", standalone = "kept off", missing = "not installed", failed = "can't load",
    }
    local text = words[s.status] or s.status
    if s.reason then text = text .. ": " .. s.reason end
    return text
end

local function showReload()
    needsReload = true
    if window and window.reloadBar then window.reloadBar:Show() end
end

local function profileChoices()
    local list = { { value = false, text = "Follow spec, role or account" } }
    local names = {}
    for name in pairs(F.DB.account.profiles) do names[#names + 1] = name end
    table.sort(names)
    for _, name in ipairs(names) do list[#list + 1] = { value = name, text = name } end
    return list
end

local function themeChoices()
    local list = {}
    for _, t in ipairs(F.Themes.List()) do list[#list + 1] = { value = t.key, text = t.name } end
    return list
end

local function generalEntries()
    local entries = {
        { type = "header", text = "Look" },
        { type = "dropdown", label = "Theme (saved in the active profile)", choices = themeChoices,
            get = function() return F.theme.key end, set = function(v) F.Themes.Set(v) end },
        { type = "header", text = "Profile" },
        { type = "text", text = "", refresh = function(w)
            local name, why = F.DB.activeName or F.DB.ActiveProfileName(), select(2, F.DB.ActiveProfileName())
            w:SetText(("Active profile: %s (from your %s setting)"):format(name, why))
        end },
        { type = "dropdown", label = "This character uses", choices = profileChoices,
            get = function() return F.DB.char.override end,
            set = function(v)
                F.DB.char.override = v
                F.SetProfileChanged()
            end },
        { type = "button", label = "New profile from defaults", onClick = function() Options.PromptNewProfile() end },
        { type = "header", text = "Modules" },
        { type = "text", text = "Modules you switch off are never loaded and cost nothing. Switching one off takes effect after a reload." },
    }
    for _, m in ipairs(F.Modules.list) do
        entries[#entries + 1] = { type = "toggle", label = m.title, module = m,
            get = function() return F.Modules.IsEnabled(m.key) end,
            set = function(on)
                local result = F.Modules.SetEnabled(m.key, on)
                if result == "reload" then showReload() end
                Options.Refresh()
            end }
        entries[#entries + 1] = { type = "text", text = "", indent = 38, refresh = function(w) w:SetText(statusText(m)) end }
    end
    return entries
end

local function aboutEntries()
    return {
        { type = "header", text = F.NAME .. " " .. F.VERSION },
        { type = "text", text = "A lightweight, modular replacement for the game's UI. /fettle opens this window; /fettle modules, /fettle profile and /fettle theme work from chat." },
        { type = "text", text = "MIT licence, Iceberg Engineering AB. Fonts under the SIL Open Font License." },
    }
end

local function addPage(key, title, entries, build, host)
    if not pages[key] then order[#order + 1] = key end
    pages[key] = { key = key, title = title, entries = entries, build = build, host = host }
end

-- Module pages registered through host:AddSettingsPage.
local function collectModulePages()
    local keys = {}
    for key in pairs(F.settingsPages) do
        if not pages[key] then keys[#keys + 1] = key end
    end
    table.sort(keys, function(a, b)
        local ma, mb = F.Modules.byKey[a], F.Modules.byKey[b]
        return (ma and ma.order or 99) < (mb and mb.order or 99)
    end)
    -- Keep About last.
    local about = table.remove(order)
    for _, key in ipairs(keys) do
        local spec = F.settingsPages[key]
        addPage(key, spec.title, spec.options, spec.build, F.hosts[key])
    end
    order[#order + 1] = about
end

local function buildPage(page)
    local scroll, content = Kit.Scroll(body)
    scroll:SetAllPoints()
    content:SetWidth(WIDTH - NAV - 24)
    page.frame, page.content = scroll, content
    local height
    if page.build then
        local ok, h = pcall(page.build, content, Kit, page.host)
        if not ok then
            geterrorhandler()(h)
            local fs = Kit.Text(content, "body", 12, "bad")
            fs:SetPoint("TOPLEFT", 12, -12)
            fs:SetText("This page failed to build. Check for errors.")
            h = 40
        end
        height = tonumber(h) or 400
        page.controls = {}
    else
        local db = page.host and function() return page.host:GetDB() end or function() return {} end
        height, page.controls = Kit.Render(content, page.entries, db)
    end
    content:SetHeight(height + 12)
end

local function refreshPage(page)
    if not page or not page.controls then return end
    for i, w in pairs(page.controls) do
        local e = page.entries and page.entries[i]
        if e and e.refresh then e.refresh(w) end
        if w.Refresh then w:Refresh() end
    end
end

function Options.Refresh()
    for _, page in pairs(pages) do refreshPage(page) end
end

function Options.Show(key)
    collectModulePages()
    key = pages[key] and key or current or "general"
    for k, page in pairs(pages) do
        if page.frame then page.frame:SetShown(k == key) end
    end
    local page = pages[key]
    if not page.frame then buildPage(page) end
    page.frame:Show()
    refreshPage(page)
    current = key
    Options.LayoutNav()
end

---------------------------------------------------------------------------
-- Window
---------------------------------------------------------------------------

function Options.LayoutNav()
    for i, key in ipairs(order) do
        local b = navButtons[i]
        if not b then
            b = Kit.Button(nav, "", nil, { width = NAV - 16, height = 24 })
            navButtons[i] = b
        end
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", 8, -8 - (i - 1) * 28)
        b:SetLabel(pages[key].title)
        b.label:SetTextColor(Kit.color(key == current and "accent" or "text"))
        b:SetScript("OnClick", function() Options.Show(key) end)
        b:Show()
    end
end

local function createWindow()
    window = Kit.Window("FettleOptionsWindow", F.NAME, WIDTH, HEIGHT)
    nav = CreateFrame("Frame", nil, window)
    nav:SetPoint("TOPLEFT", 1, -29)
    nav:SetPoint("BOTTOMLEFT", 1, 1)
    nav:SetWidth(NAV)
    Kit.Fill(nav, "surface"):SetAllPoints()
    body = CreateFrame("Frame", nil, window)
    body:SetPoint("TOPLEFT", nav, "TOPRIGHT", 0, -8)
    body:SetPoint("BOTTOMRIGHT", -1, 36)

    local bar = CreateFrame("Frame", nil, window)
    bar:SetPoint("BOTTOMLEFT", nav, "BOTTOMRIGHT", 0, 0)
    bar:SetPoint("BOTTOMRIGHT", -1, 1)
    bar:SetHeight(34)
    Kit.Fill(bar, "tint"):SetAllPoints()
    local words = Kit.Text(bar, "body", 12, "text")
    words:SetPoint("LEFT", 12, 0)
    words:SetText("Some changes take effect after a reload.")
    local reload = Kit.Button(bar, "Reload now", function() ReloadUI() end, { primary = true })
    reload:SetPoint("RIGHT", -8, 0)
    bar:SetShown(needsReload)
    window.reloadBar = bar

    addPage("general", "General", generalEntries())
    addPage("about", "About", aboutEntries())

    F.bus.On("THEME_CHANGED", function()
        Kit.Restyle()
        Options.Refresh()
        if window:IsShown() then Options.LayoutNav() end
    end)
    F.bus.On("PROFILE_CHANGED", function() Options.Refresh() end)
    F.bus.On("SETTINGS_PAGE_ADDED", function() if window:IsShown() then Options.Show(current) end end)
end

-- A small box asking for a new profile's name.
function Options.PromptNewProfile()
    if not window.prompt then
        local p = CreateFrame("Frame", nil, window)
        p:SetSize(300, 90)
        p:SetPoint("CENTER")
        p:SetFrameLevel(window:GetFrameLevel() + 20)
        p:EnableMouse(true)
        Kit.Fill(p, "surface2"):SetAllPoints()
        Kit.Border(p, "accent")
        local label = Kit.Text(p, "body", 12, "text")
        label:SetPoint("TOPLEFT", 12, -10)
        label:SetText("Name for the new profile")
        local create
        local input = Kit.Input(p, 276, nil)
        input:SetPoint("TOPLEFT", 12, -30)
        p.input = input
        create = function()
            local name = strtrim(input:GetText() or "")
            if name == "" then return end
            if F.DB.ProfileExists(name) then
                label:SetText("A profile called " .. name .. " already exists")
                return
            end
            F.DB.CreateProfile(name)
            p:Hide()
            Options.Refresh()
            F.Print("profile " .. name .. " created. Pick it under \"This character uses\".")
        end
        input:SetScript("OnEnterPressed", create)
        local ok = Kit.Button(p, "Create", create, { primary = true })
        ok:SetPoint("BOTTOMRIGHT", -12, 8)
        local cancel = Kit.Button(p, "Cancel", function() p:Hide() end)
        cancel:SetPoint("RIGHT", ok, "LEFT", -8, 0)
        p.label = label
        window.prompt = p
    end
    window.prompt.label:SetText("Name for the new profile")
    window.prompt.input:SetText("")
    window.prompt:Show()
    window.prompt.input:SetFocus()
end

function F.OpenOptions(page)
    if not window then createWindow() end
    window:Show()
    Options.Show(page)
end

function F.ToggleOptions(page)
    if window and window:IsShown() and (not page or page == current) then
        window:Hide()
    else
        F.OpenOptions(page)
    end
end
