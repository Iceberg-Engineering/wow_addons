-- Fettle_Options: the first-run wizard's pages (roadmap 2.12; the logic is
-- in Fettle/Wizard.lua). Opens on the first login on an account and with
-- /fettle wizard. Each page can be skipped, which leaves that part as it
-- is; nothing but the theme changes until Finish.

local F = Fettle
local Kit = Fettle.Kit
local L = F.L

local WIDTH, TOP = 520, -78
local window
local pages, order, step = {}, {}, 1
local choice = {}

local function text(parent, words, size, token)
    local t = Kit.Text(parent, "body", size or 12.5, token or "text")
    t:SetPoint("LEFT", 16, 0)
    t:SetPoint("RIGHT", -16, 0)
    t:SetJustifyH("LEFT")
    if words then t:SetText(words) end
    return t
end

-- A column of toggles that act as one choice.
local function radios(parent, list, get, set, y)
    local rows = {}
    for i, item in ipairs(list) do
        local r = Kit.Toggle(parent, item.text, function() return get() == item.key end, function()
            set(item.key)
            for _, other in ipairs(rows) do other:Refresh() end
        end, WIDTH - 32)
        r:SetPoint("TOPLEFT", 16, y - (i - 1) * 26)
        r.key = item.key
        rows[i] = r
    end
    return rows
end

---------------------------------------------------------------------------
-- Pages: build(frame) once, enter(frame) each time it shows, skip() puts
-- the page's choice back to "no change". height: the page's own height.
---------------------------------------------------------------------------

pages.welcome = {
    title = L["Welcome to Fettle"],
    build = function(p)
        local t = text(p, L["Fettle replaces the game's interface one part at a time: chat, unit frames, action bars and more. Each part can be switched on or off, and every frame Fettle replaces can show Fettle's, the game's, both or neither."])
        t:SetPoint("TOP", 0, 0)
        local t2 = text(p, L["The next few steps pick a look, the parts you want and where the frames sit. Skip any step to leave it as it is. You can change all of it later with /fettle, and open this guide again with /fettle wizard."], 12.5, "muted")
        t2:SetPoint("TOP", t, "BOTTOM", 0, -12)
        p.height = 150
    end,
}

pages.theme = {
    title = L["Pick a look"],
    build = function(p)
        local t = text(p, L["The colours and fonts of every Fettle window and frame. This window changes as you pick, so you can see it."])
        t:SetPoint("TOP", 0, 0)
        p.rows = {}
        p.height = 60
    end,
    enter = function(p)
        for _, r in ipairs(p.rows) do r:Hide() end
        local list = {}
        for _, th in ipairs(F.Themes.List()) do list[#list + 1] = { key = th.key, text = th.name } end
        p.rows = radios(p, list, function() return F.DB.ActiveProfile().theme end, function(key)
            F.Themes.Set(key)
        end, -44)
        p.height = 60 + #list * 26
    end,
    skip = function() F.Themes.Set(choice.theme) end,
}

pages.modules = {
    title = L["Pick the parts you want"],
    build = function(p)
        local t = text(p, L["Parts marked with what they change start off. Ones that would clash with another addon you run say so."])
        t:SetPoint("TOP", 0, 0)
        p.rows = {}
    end,
    enter = function(p)
        for _, r in ipairs(p.rows) do r:Hide(); r.note:Hide() end
        p.rows = {}
        for i, row in ipairs(F.Wizard.Modules()) do
            local m = row.module
            local r = Kit.Toggle(p, m.title, function()
                return choice.modules[m.key]
            end, function(on) choice.modules[m.key] = on end, WIDTH - 32)
            r:SetPoint("TOPLEFT", 16, -44 - (i - 1) * 54)
            r.key = m.key
            r.note = Kit.Text(p, "body", 11, row.recommend and "muted" or "warn")
            r.note:SetPoint("TOPLEFT", r, "BOTTOMLEFT", 38, 0)
            r.note:SetWidth(WIDTH - 32 - 38)
            r.note:SetJustifyH("LEFT")
            local what = m.optIn and (m.optIn:gsub("^%l", string.upper) .. ". ") or ""
            r.note:SetText(what .. (row.overlap
                and L["%s is running and does this too: leave this off, or switch %s off."]:format(row.overlap, row.overlap)
                or L["Recommended."]))
            r:Refresh()
            p.rows[i] = r
        end
        p.height = 52 + #p.rows * 54
    end,
    skip = function()
        for k in pairs(choice.modules) do choice.modules[k] = F.Modules.IsEnabled(k) end
    end,
}

pages.layout = {
    title = L["Where the frames sit"],
    build = function(p)
        local t = text(p, L["A starting place for Fettle's frames in the Edit Mode layout you use now. Moves you made there before are reset. Move anything later in Edit Mode."])
        t:SetPoint("TOP", 0, 0)
        local list = { { key = false, text = L["Keep them where they are"] } }
        for _, pr in ipairs(F.Wizard.PRESETS) do list[#list + 1] = { key = pr.key, text = pr.text .. ": " .. pr.help } end
        p.rows = radios(p, list, function() return choice.preset or false end, function(key)
            choice.preset = key or nil
        end, -44)
        local y = -44 - #list * 26 - 14
        p.roles = Kit.Toggle(p, L["Make a profile for each role (Tank, Healer, Damage), used by your spec's role"], function()
            return choice.roles
        end, function(on) choice.roles = on end, WIDTH - 32)
        p.roles:SetPoint("TOPLEFT", 16, y)
        p.height = -y + 30
    end,
    enter = function(p)
        for _, r in ipairs(p.rows) do r:Refresh() end
        p.roles:Refresh()
    end,
    skip = function() choice.preset, choice.roles = nil, false end,
}

pages.takeover = {
    title = L["Move your separate addons into Fettle"],
    build = function(p)
        local t = text(p, L["Fettle has these built in. Move their settings into Fettle and switch the separate addon off for this character? Your other characters keep it until you say yes there too. This needs a reload."])
        t:SetPoint("TOP", 0, 0)
        p.rows = {}
    end,
    enter = function(p)
        for _, r in ipairs(p.rows) do r:Hide() end
        p.rows = {}
        for i, m in ipairs(choice.candidates) do
            local r = Kit.Toggle(p, m.title, function() return choice.takeover[m.key] end,
                function(on) choice.takeover[m.key] = on; p.changed() end, WIDTH - 32)
            r:SetPoint("TOPLEFT", 16, -60 - (i - 1) * 26)
            r.key = m.key
            r:Refresh()
            p.rows[i] = r
        end
        p.height = 70 + #p.rows * 26
    end,
    skip = function()
        for k in pairs(choice.takeover) do choice.takeover[k] = false end
    end,
}

---------------------------------------------------------------------------
-- The window
---------------------------------------------------------------------------

local function titles(keys)
    local out = {}
    for i, k in ipairs(keys) do out[i] = F.Modules.byKey[k].title end
    return table.concat(out, ", ")
end

local function finish()
    local list = {}
    for _, m in ipairs(choice.candidates) do
        if choice.takeover[m.key] then list[#list + 1] = m end
    end
    if #list > 0 and InCombatLockdown() then
        window.note:SetText(L["Can't move addons in combat. Try again when combat ends."])
        return
    end
    local r = F.Wizard.Finish({ modules = choice.modules, preset = choice.preset, roles = choice.roles, takeover = list })
    if #r.loaded > 0 then F.Print(L["Switched on: %s."]:format(titles(r.loaded))) end
    if #r.later > 0 then F.Print(L["Switched on after combat: %s."]:format(titles(r.later))) end
    for _, f in ipairs(r.failed) do
        F.Print(L["Couldn't switch on %s: %s."]:format(F.Modules.byKey[f.key].title, tostring(f.reason)))
    end
    if #r.off > 0 then F.Print(L["Switched off from the next /reload: %s."]:format(titles(r.off))) end
    if r.presetLater then F.Print(L["Couldn't place the frames yet: Edit Mode hasn't loaded. Pick the layout again with /fettle wizard."]) end
    if r.made > 0 then F.Print(L["Made a profile for each role. /fettle profile lists them."]) end
    window:Hide()
    if r.took > 0 then ReloadUI() end
end

local function nextLabel()
    local moving = false
    if step == #order then
        for _, on in pairs(choice.takeover) do moving = moving or on end
    end
    window.next:SetLabel(step == #order and (moving and L["Finish and reload"] or L["Finish"]) or L["Next"])
end
pages.takeover.changed = nextLabel

local function show(i)
    step = i
    for _, key in ipairs(order) do pages[key].frame:Hide() end
    local page = pages[order[i]]
    if page.enter then page.enter(page.frame) end
    page.frame:Show()
    window.step:SetText(L["Step %d of %d"]:format(i, #order))
    window.head:SetText(page.title)
    window.note:SetText("")
    window.back:SetShown(i > 1)
    window.skip:SetShown(page.skip ~= nil)
    nextLabel()
    window:SetHeight(-TOP + (page.frame.height or 150) + 60)
end

local function build()
    window = Kit.Window("FettleWizardWindow", F.NAME, WIDTH, 360)
    window.pages = pages
    window.step = Kit.Text(window, "body", 11, "muted")
    window.step:SetPoint("TOPRIGHT", -40, -10)
    window.head = Kit.Text(window, "head", 16, "text")
    window.head:SetPoint("TOPLEFT", 16, -42)
    window.note = Kit.Text(window, "body", 11, "muted")
    window.note:SetPoint("BOTTOMLEFT", 16, 44)
    window.note:SetPoint("RIGHT", -16, 0)
    for key, page in pairs(pages) do
        local f = CreateFrame("Frame", nil, window)
        f:SetPoint("TOPLEFT", 0, TOP)
        f:SetPoint("RIGHT")
        f:SetHeight(300)
        f:Hide()
        page.frame, f.key, f.changed = f, key, page.changed
        page.build(f)
    end
    window.next = Kit.Button(window, L["Next"], function()
        if step == #order then finish() else show(step + 1) end
    end, { primary = true })
    window.next:SetPoint("BOTTOMRIGHT", -12, 12)
    window.skip = Kit.Button(window, L["Skip"], function()
        pages[order[step]].skip()
        if step == #order then finish() else show(step + 1) end
    end, { tooltip = L["Leave this as it is."] })
    window.skip:SetPoint("RIGHT", window.next, "LEFT", -8, 0)
    window.back = Kit.Button(window, L["Back"], function() show(step - 1) end)
    window.back:SetPoint("BOTTOMLEFT", 12, 12)
end

function F.ShowWizard()
    if not window then build() end
    choice = { theme = F.DB.ActiveProfile().theme, modules = {}, preset = nil, roles = false, takeover = {} }
    for _, row in ipairs(F.Wizard.Modules()) do choice.modules[row.module.key] = row.on end
    choice.candidates = F.Takeover.Candidates(true)
    for _, m in ipairs(choice.candidates) do choice.takeover[m.key] = true end
    order = { "welcome", "theme", "modules", "layout" }
    if #choice.candidates > 0 then order[#order + 1] = "takeover" end
    window:Show()
    show(1)
end
