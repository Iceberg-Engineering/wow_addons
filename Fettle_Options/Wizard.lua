-- Fettle_Options: the first-run wizard's pages (roadmap 2.12; the logic is
-- in Fettle/Wizard.lua). Opens on the first login on an account and with
-- /fettle wizard. Each page can be skipped, which leaves that part as it
-- is; nothing but the theme changes until Finish, and closing the wizard
-- puts the theme back too. The parts page starts with the recommended
-- parts ticked, and a text size step sets the text on Fettle's frames
-- (R3.8, UX R3UX-05, R3UX-06).

local F = Fettle
local Kit = Fettle.Kit
local L = F.L

local WIDTH, TOP, PAD = 520, -78, 16
local px = Kit.px or function(n) return n end -- text-size heights (2.20)
local LIST_MAX = 300 -- the parts list scrolls past this height
local window
local pages, order, step = {}, {}, 1
local choice = {}

-- A paragraph across the page, its top y down from the page's top.
-- Returns it and the y under it.
local function text(parent, words, y, size, token)
    local t = Kit.Text(parent, "body", size or 12.5, token or "text")
    t:SetPoint("TOPLEFT", PAD, y)
    t:SetPoint("TOPRIGHT", -PAD, y)
    t:SetJustifyH("LEFT")
    t:SetWidth(WIDTH - 2 * PAD) -- measured wrapped, before the page is shown
    t:SetText(words)
    local h = t:GetStringHeight()
    return t, y - ((h and h > 0) and h or 16) - 10
end

-- Toggles are reused (frames are never freed): pool[i] for the i-th row.
local function toggleAt(pool, parent, i, get, set)
    local r = pool[i]
    if not r then
        -- The row is read at click time (rows are reused for other items);
        -- before it exists (the toggle draws itself once) it reads off.
        r = Kit.Toggle(parent, "", function() return pool[i] ~= nil and get(pool[i]) end,
            function(on) set(pool[i], on) end, WIDTH - 2 * PAD)
        pool[i] = r
    end
    r:Show()
    return r
end

local function hideFrom(pool, n)
    for i = n, #pool do
        pool[i]:Hide()
        if pool[i].note then pool[i].note:Hide() end
    end
end

-- A column of toggles that act as one choice: items { key, text }.
local function radios(p, pool, items, get, set, y)
    for i, item in ipairs(items) do
        local r = toggleAt(pool, p, i, function(row) return get() == row.key end, function(row)
            set(row.key)
            for j = 1, #items do pool[j]:Refresh() end
        end)
        r.key = item.key
        r.label:SetText(item.text)
        r:ClearAllPoints()
        r:SetPoint("TOPLEFT", PAD, y)
        y = y - px(26)
    end
    hideFrom(pool, #items + 1)
    for i = 1, #items do pool[i]:Refresh() end
    return y
end

---------------------------------------------------------------------------
-- Pages: build(frame) once, enter(frame) each time it shows, skip() puts
-- the page's choice back to "no change". frame.height: the page's height.
---------------------------------------------------------------------------

pages.welcome = {
    title = L["Welcome to Fettle"],
    build = function(p)
        local _, y = text(p, L["Fettle replaces parts of the game's interface: chat, unit frames, action bars and more. You switch each part on or off. For every frame Fettle replaces you choose what shows: Fettle's frame, the game's, both or neither."], 0)
        _, y = text(p, L["The next steps pick a look, the parts you want and where the frames sit. Skip any step to leave it as it is. You can change all of it later with /fettle, and open this guide again with /fettle wizard."], y, 12.5, "muted")
        p.height = -y
    end,
}

pages.theme = {
    title = L["Pick a look"],
    build = function(p)
        p.intro, p.top = text(p, L["The colours and fonts of every Fettle window and frame. This window changes as you pick, so you can see it."], 0)
        p.rows = {}
    end,
    enter = function(p)
        local items = {}
        for _, th in ipairs(F.Themes.List()) do items[#items + 1] = { key = th.key, text = th.name } end
        local y = radios(p, p.rows, items, function() return F.DB.ActiveProfile().theme end,
            function(key) F.Themes.Set(key) end, p.top)
        p.height = -y + 4
    end,
    skip = function() F.Themes.Set(choice.theme) end,
}

-- The text on Fettle's frames in the world: the Fonts and text page's
-- setting (Themes.FrameText, R4.4), not a second one. Used at Finish; the
-- sample line under the sizes shows the size picked.
local SAMPLE = 12 -- a unit frame's name at 100%
local function frameTextItems()
    local out = {}
    for _, x in ipairs(F.Themes.FRAME_TEXT_SCALES) do
        local pct = math.floor(x * 100 + 0.5)
        out[#out + 1] = { key = x, text = pct == 100 and L["100% (normal)"] or (pct .. "%") }
    end
    return out
end

local function showSample(p)
    -- A plain font string (not the kit's): its size is the frame text
    -- size, not the window text size, and no restyle puts it back.
    local v = choice.frameText or F.Themes.FrameTextSetting()
    Kit.setFont(p.sample, "bodyBold", math.floor(SAMPLE * v + 0.5))
    p.sample:SetTextColor(Kit.color("text"))
    p.sample:SetText(L["A unit frame's name at this size"])
end

pages.text = {
    title = L["Pick a text size"],
    build = function(p)
        p.intro, p.top = text(p, L["How big the text is on Fettle's frames: unit, party and raid frames, cast bars, action buttons, the XP and reputation bars and the minimap. Bars and buttons grow with their text. The new size is used when you press Finish."], 0)
        p.rows = {}
        p.sample = p:CreateFontString(nil, "OVERLAY")
        p.sample:SetJustifyH("LEFT")
        p.note = Kit.Text(p, "body", 12, "muted")
        p.note:SetJustifyH("LEFT")
        p.note:SetText(L["Text in Fettle's windows has its own size, on the Fonts and text page of /fettle."])
    end,
    enter = function(p)
        local y = radios(p, p.rows, frameTextItems(), function() return choice.frameText end,
            function(v)
                choice.frameText = v
                showSample(p)
            end, p.top)
        y = y - 6
        showSample(p)
        p.sample:ClearAllPoints()
        p.sample:SetPoint("TOPLEFT", PAD + 38, y)
        p.sample:SetPoint("TOPRIGHT", -PAD, y)
        y = y - math.ceil(p.sample:GetStringHeight() or 18) - 10
        p.note:ClearAllPoints()
        p.note:SetPoint("TOPLEFT", PAD, y)
        p.note:SetPoint("TOPRIGHT", -PAD, y)
        p.note:SetWidth(WIDTH - 2 * PAD)
        y = y - math.ceil(p.note:GetStringHeight() or 16) - 6
        p.height = -y
    end,
    skip = function() choice.frameText = F.Themes.FrameTextSetting() end,
}

pages.modules = {
    title = L["Pick the parts you want"],
    build = function(p)
        local _, y = text(p, L["The ticked parts are the ones Fettle suggests; untick any you don't want. Chat, Huddle and Larder change how you play the most, so you pick those. A part that would clash with another addon you run says so and starts unticked."], 0)
        p.top = y
        p.scroll, p.list = Kit.Scroll(p)
        p.scroll:SetPoint("TOPLEFT", 0, y)
        p.scroll:SetPoint("TOPRIGHT", -PAD / 2, y)
        p.list:SetWidth(WIDTH - PAD)
        p.rows = {}
    end,
    enter = function(p)
        local list = p.list
        local y = 0
        local rows = F.Wizard.Modules()
        for i, row in ipairs(rows) do
            local m = row.module
            local r = toggleAt(p.rows, list, i, function(t) return choice.modules[t.key] end,
                function(t, on)
                    choice.modules[t.key] = on
                    -- Unticking a part the page ticked: recorded at Finish.
                    choice.declined[t.key] = (choice.suggested[t.key] and not on) or nil
                end)
            r.key = m.key
            r.label:SetText(m.title)
            r:ClearAllPoints()
            r:SetPoint("TOPLEFT", PAD, -y)
            if not r.note then
                r.note = Kit.Text(list, "body", 12, "muted") -- as the welcome prompt's
                r.note:SetPoint("TOPLEFT", r, "BOTTOMLEFT", 38, 0)
                r.note:SetWidth(WIDTH - 2 * PAD - 38 - 10)
                r.note:SetJustifyH("LEFT")
            end
            local words = F.Modules.Describe(m)
            if row.overlap then
                words = words .. " " .. L["%s is running and does this too: leave this off, or switch %s off."]:format(row.overlap, row.overlap)
            end
            r.note.token = row.overlap and "warn" or "muted"
            r.note:SetTextColor(Kit.color(r.note.token))
            r.note:SetText(words)
            r.note:Show()
            r:Refresh()
            y = y + r:GetHeight() + (r.note:GetStringHeight() or 14) + 10
        end
        hideFrom(p.rows, #rows + 1)
        list:SetHeight(math.max(1, y))
        local view = math.min(y, LIST_MAX)
        p.scroll:SetHeight(math.max(1, view))
        p.scroll:Update()
        p.height = -p.top + view + 4
    end,
    skip = function()
        for k in pairs(choice.modules) do choice.modules[k] = F.Modules.IsEnabled(k) end
        wipe(choice.declined) -- skipped: nothing was said no to
    end,
}

pages.layout = {
    title = L["Where the frames sit"],
    build = function(p)
        local _, y = text(p, L["Pick where Fettle's frames start in the Edit Mode layout you use now. Picking Damage, Healer or Tank resets the moves you made in that layout. You can move anything later in Edit Mode."], 0)
        p.top = y
        p.rows, p.helps = {}, {}
    end,
    enter = function(p)
        local items = { { key = false, text = L["Keep them where they are"] } }
        for _, pr in ipairs(F.Wizard.PRESETS) do items[#items + 1] = { key = pr.key, text = pr.text, help = pr.help } end
        local y = radios(p, p.rows, items, function() return choice.preset or false end,
            function(key) choice.preset = key or nil end, p.top)
        -- What each preset does, under the list.
        local words = {}
        for _, it in ipairs(items) do
            if it.help then words[#words + 1] = it.text .. ": " .. it.help end
        end
        if not p.help then p.help = Kit.Text(p, "body", 11, "muted") end
        p.help:ClearAllPoints()
        p.help:SetPoint("TOPLEFT", PAD + 38, y)
        p.help:SetPoint("TOPRIGHT", -PAD, y)
        p.help:SetJustifyH("LEFT")
        p.help:SetText(table.concat(words, "\n"))
        y = y - (p.help:GetStringHeight() or 40) - 14
        if not p.roles then
            p.roles = Kit.Toggle(p, L["Make a profile for each role (Tank, Healer, Damage)"], function()
                return choice.roles
            end, function(on) choice.roles = on end, WIDTH - 2 * PAD)
            p.rolesNote = Kit.Text(p, "body", 11, "muted")
            p.rolesNote:SetJustifyH("LEFT")
            p.rolesNote:SetText(L["Each is a copy of the profile you use now, and is used when your specialisation has that role. A role that already has a profile keeps it."])
        end
        p.roles:ClearAllPoints()
        p.roles:SetPoint("TOPLEFT", PAD, y)
        p.roles:Refresh()
        y = y - p.roles:GetHeight()
        p.rolesNote:ClearAllPoints()
        p.rolesNote:SetPoint("TOPLEFT", PAD + 38, y)
        p.rolesNote:SetPoint("TOPRIGHT", -PAD, y)
        y = y - (p.rolesNote:GetStringHeight() or 28) - 6
        p.height = -y
    end,
    skip = function() choice.preset, choice.roles = nil, false end,
}

pages.takeover = {
    title = L["Move your separate addons into Fettle"],
    build = function(p)
        local _, y = text(p, L["Fettle has these built in. Move their settings into Fettle and switch the separate addon off for this character? Your other characters keep it until you say yes there too. This needs a reload. One you said to keep before starts unticked."], 0)
        p.top = y
        p.rows = {}
    end,
    enter = function(p)
        local y = p.top
        for i, m in ipairs(choice.candidates) do
            local r = toggleAt(p.rows, p, i, function(t) return choice.takeover[t.key] end, function(t, on)
                choice.takeover[t.key] = on
                p.changed()
            end)
            r.key = m.key
            r.label:SetText(m.title)
            r:ClearAllPoints()
            r:SetPoint("TOPLEFT", PAD, y)
            r:Refresh()
            y = y - px(26)
        end
        hideFrom(p.rows, #choice.candidates + 1)
        p.height = -y + 4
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
    local list, kept = {}, {}
    for _, m in ipairs(choice.candidates) do
        if choice.takeover[m.key] then list[#list + 1] = m else kept[#kept + 1] = m end
    end
    if #list > 0 and InCombatLockdown() then
        window.note:SetText(L["Can't move addons in combat. Try again when combat ends."])
        return
    end
    local declined = {}
    for key in pairs(choice.declined) do
        if choice.modules[key] == false then declined[#declined + 1] = key end
    end
    table.sort(declined)
    local r = F.Wizard.Finish({ frameText = choice.frameText, modules = choice.modules, declined = declined,
        preset = choice.preset, roles = choice.roles, takeover = list })
    -- Separate addons left unticked: the player keeps them; stop asking.
    if #kept > 0 then F.Takeover.Decline(kept) end
    if r.frameText then
        F.Print(L["Text on Fettle's frames: %d%%."]:format(math.floor(r.frameText * 100 + 0.5)))
    end
    if #r.loaded > 0 then F.Print(L["Switched on: %s."]:format(titles(r.loaded))) end
    if #r.later > 0 then F.Print(L["Switched on after combat: %s."]:format(titles(r.later))) end
    for _, f in ipairs(r.failed) do
        F.Print(L["Couldn't switch on %s: %s."]:format(F.Modules.byKey[f.key].title, tostring(f.reason)))
    end
    if #r.off > 0 then F.Print(L["These switch off after a reload (type /reload): %s."]:format(titles(r.off))) end
    if r.presetLater then F.Print(L["Couldn't place the frames yet: Edit Mode hasn't loaded. Pick the layout again with /fettle wizard."]) end
    if r.made > 0 then F.Print(L["Made a profile for each role. /fettle profile lists them."]) end
    if #r.rolesKept > 0 then
        F.Print(L["Roles that already had a profile kept it (%s)."]:format(table.concat(r.rolesKept, ", ")))
    end
    if r.took < #list then
        F.Print(L["Some addons couldn't be moved. /fettle takeover says why."])
    end
    window.finished = true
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
    page.frame:SetHeight(math.max(1, page.frame.height or 150))
    page.frame:Show()
    window.step:SetText(L["Step %d of %d"]:format(i, #order))
    window.head:SetText(page.title)
    window.note:SetText("")
    window.back:SetShown(i > 1)
    window.skip:SetShown(page.skip ~= nil)
    nextLabel()
    window:SetHeight(-TOP + (page.frame.height or 150) + px(24) + 48)
end

local function build()
    window = Kit.Window("FettleWizardWindow", F.NAME, WIDTH, 360)
    window.pages = pages
    window.step = Kit.Text(window, "body", 11, "muted")
    window.step:SetPoint("TOPRIGHT", -40, -10)
    window.head = Kit.Text(window, "head", 16, "text")
    window.head:SetPoint("TOPLEFT", PAD, -42)
    window.note = Kit.Text(window, "body", 11, "warn")
    window.note:SetPoint("BOTTOMLEFT", PAD, px(24) + 18)
    window.note:SetPoint("BOTTOMRIGHT", -PAD, px(24) + 18)
    for key, page in pairs(pages) do
        local f = CreateFrame("Frame", nil, window)
        f:SetPoint("TOPLEFT", 0, TOP)
        f:SetPoint("TOPRIGHT", 0, TOP)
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
    -- Closed without Finish: nothing changes, so the theme goes back too.
    window:HookScript("OnHide", function()
        -- Still shown: the whole interface was hidden (Alt+Z, a cinematic).
        if window:IsShown() then return end
        if window.finished then return end
        if choice.theme and F.DB.ActiveProfile().theme ~= choice.theme then
            F.Themes.Set(choice.theme)
        end
        -- Esc or the close button: say how to get back (R2.9, UX R2UX-06).
        F.Print(L["Setup guide closed; nothing was changed. /fettle wizard opens it again."])
    end)
end

function F.ShowWizard()
    if not window then build() end
    if window:IsShown() then return end -- already open: keep its choices
    window.finished = false
    choice = { theme = F.DB.ActiveProfile().theme, frameText = F.Themes.FrameTextSetting(),
        modules = {}, suggested = {}, declined = {}, preset = nil, roles = false, takeover = {} }
    -- The recommended parts start ticked (R3.8, UX R3UX-05).
    for _, row in ipairs(F.Wizard.Modules()) do
        choice.modules[row.module.key] = row.tick
        if row.tick and not row.on then choice.suggested[row.module.key] = true end
    end
    -- Every separate addon that is running; ones the player said to keep
    -- before start unticked.
    choice.candidates = F.Takeover.Candidates(true)
    local fresh = {}
    for _, m in ipairs(F.Takeover.Candidates(false)) do fresh[m.key] = true end
    for _, m in ipairs(choice.candidates) do choice.takeover[m.key] = fresh[m.key] or false end
    order = { "welcome", "theme", "text", "modules", "layout" }
    if #choice.candidates > 0 then order[#order + 1] = "takeover" end
    window:Show()
    show(1)
end
