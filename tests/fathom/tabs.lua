-- Settings tabs (roadmap 2.22): long pages split into tabs instead of one
-- long scroll. Kit.Render's "tab" entries, drawn as a tab row or (R3.5)
-- listed by the caller, and the Unit frames page, whose tabs are sections
-- in the settings window's side list.
local T = dofile("tests/lib/wow.lua")
_G.Settings = {
    RegisterCanvasLayoutCategory = function(frame, name) return { frame = frame, name = name } end,
    RegisterAddOnCategory = function() end,
}
_G.GameTooltip = T.newObject("GameTooltip", "GameTooltip")
T.addon("Fathom_Options")
T.addon("Fathom_Units")
local F = T.loadAddon("Fathom", { modulesOn = true })
T.login()
local Kit = F.Kit

-- Kit level: entries before the first tab sit above the row; each tab's
-- entries show only while it is picked.
local parent = CreateFrame("Frame", nil, UIParent)
parent:SetWidth(500)
local db = { a = true, b = 5, c = false }
local picked = {}
local entries = {
    { type = "toggle", label = "Above", key = "a" },
    { type = "tab", text = "One" },
    { type = "slider", label = "B", key = "b", min = 0, max = 10, step = 1 },
    { type = "tab", text = "Two" },
    { type = "toggle", label = "C", key = "c" },
    { type = "toggle", label = "C again", key = "c" },
    { type = "toggle", label = "C thrice", key = "c" },
}
local h, controls = Kit.Render(parent, entries, function() return db end, nil,
    { onTab = function(n, total) picked[#picked + 1] = { n, total } end })
local bar = controls.tabs
T.check(bar ~= nil and #bar.buttons == 2, "a tab row with two tabs")
T.eq(bar.selected, 1, "first tab picked")
T.check(controls[1] and controls[1]:GetParent() == parent, "entries before the tabs stay on the page")
local panel1, panel2 = controls[3]:GetParent(), controls[5]:GetParent()
T.check(panel1 ~= panel2 and panel1 ~= parent, "each tab has its own panel")
T.check(controls[6]:GetParent() == panel2 and controls[7]:GetParent() == panel2, "following entries go in the same tab")
T.check(panel1:IsShown() and not panel2:IsShown(), "only the picked tab shows")
T.check(bar.buttons[1].mark:IsShown() and not bar.buttons[2].mark:IsShown(), "picked tab underlined")
T.eq(bar.buttons[1].label.token, "text", "picked tab in the text colour")
T.eq(bar.buttons[2].label.token, "muted", "the others muted")
T.eq(#picked, 1, "told which tab at build")
T.eq(picked[1][2], h, "the height returned is the picked tab's")
local one = h
bar.buttons[2]:Click()
T.check(panel2:IsShown() and not panel1:IsShown(), "clicking a tab switches")
T.eq(picked[2][1], 2, "told about the switch")
T.check(picked[2][2] > one, "three toggles are taller than a slider: the page height follows")
-- Colours: picked in the text colour, others muted, hover lights up and
-- leaving puts back the right one; a restyle keeps them.
local function col(b) return table.concat({ b.label.textColor[1], b.label.textColor[2], b.label.textColor[3] }, ",") end
local function tok(t) local r, g, b = Kit.color(t) return table.concat({ r, g, b }, ",") end
T.eq(col(bar.buttons[2]), tok("text"), "picked tab drawn in the text colour")
T.eq(col(bar.buttons[1]), tok("muted"), "other tab drawn muted")
bar.buttons[1].scripts.OnEnter(bar.buttons[1])
T.eq(col(bar.buttons[1]), tok("text"), "hover lights an unpicked tab")
bar.buttons[1].scripts.OnLeave(bar.buttons[1])
T.eq(col(bar.buttons[1]), tok("muted"), "and leaving puts it back to muted")
bar.buttons[2].scripts.OnEnter(bar.buttons[2])
bar.buttons[2].scripts.OnLeave(bar.buttons[2])
T.eq(col(bar.buttons[2]), tok("text"), "the picked tab keeps its colour after hover")
Kit.Restyle()
T.eq(col(bar.buttons[2]) .. "|" .. col(bar.buttons[1]), tok("text") .. "|" .. tok("muted"), "a restyle keeps picked and muted")
-- Where things sit: the row below the entries above it, panels below the
-- row, entries inside a panel on the panel's own y, with their indent.
T.eq(bar.points[1][3], -(26 + 6), "tab row under the toggle above it, after a 6 px gap")
local gap = Kit.TAB_GAP
T.eq(panel1.points[1][3], -(26 + 6 + 26 + gap), "panels under the row")
local sp = controls[3].points[1]
T.check(sp[2] == panel1 and sp[3] == "TOPLEFT" and sp[4] == 12 and sp[5] == 0, "first entry at the panel's top")
T.eq(panel1.width, 500 - 24 + 24, "panel as wide as the page")
-- A remembered tab opens first.
local p2 = CreateFrame("Frame", nil, UIParent)
p2:SetWidth(500)
local _, c2 = Kit.Render(p2, entries, function() return db end, nil, { tab = 2 })
T.eq(c2.tabs.selected, 2, "opens on the remembered tab")
local _, c3 = Kit.Render(p2, entries, function() return db end, nil, { tab = 9 })
T.eq(c3.tabs.selected, 2, "a tab that no longer exists: the last one")
for _, bad in ipairs({ 0, -1, "x" }) do
    local _, cb = Kit.Render(p2, entries, function() return db end, nil, { tab = bad })
    T.eq(cb.tabs.selected, 1, "a bad remembered tab (" .. tostring(bad) .. "): the first")
end
-- Inside a panel: a header that isn't first gets its gap, indents count.
local inner = {
    { type = "tab", text = "Only" },
    { type = "toggle", label = "T1", key = "a" },
    { type = "header", text = "Later" },
    { type = "toggle", label = "T2", key = "a", indent = 20 },
}
local _, ci = Kit.Render(p2, inner, function() return db end)
T.eq(ci[3].points[1][5], -(26 + 10), "a later header in a panel: 10 px gap")
T.eq(ci[4].points[1][4], 12 + 20, "indent inside a panel")
T.eq(ci[4].points[1][5], -(26 + 10 + 26), "on the panel's own y")
-- A theme with wider fonts: tabs re-measured, the row fitted again, and
-- the page told of the new height.
local wide = CreateFrame("Frame", nil, UIParent)
wide:SetWidth(224)
local heard = {}
local _, cw = Kit.Render(wide, entries, function() return db end, nil, { onTab = function(n, total) heard[#heard + 1] = total end })
local w0, h0 = cw.tabs.buttons[1]:GetWidth(), cw.tabs:GetHeight()
local realSet = Kit.setFont
Kit.setFont = function(fs, which, size) realSet(fs, which, (size or 12) * 5) end
Kit.Restyle()
T.check(cw.tabs.buttons[1]:GetWidth() > w0, "tabs re-measured after new fonts")
T.check(cw.tabs:GetHeight() > h0, "the row wraps again")
T.check(heard[#heard] > heard[1], "and the page hears the new height")
Kit.setFont = realSet
Kit.Restyle()
-- No tabs: just as before.
local _, c4 = Kit.Render(p2, { { type = "toggle", label = "X", key = "a" } }, function() return db end)
T.check(c4.tabs == nil, "no tab row without tabs")
-- A row wider than the page wraps.
local many = {}
for i = 1, 12 do many[#many + 1] = { type = "tab", text = "Tab number " .. i } end
local narrow = CreateFrame("Frame", nil, UIParent)
narrow:SetWidth(300)
local _, c5 = Kit.Render(narrow, many, function() return db end)
T.check(c5.tabs:GetHeight() > 26, "a long row wraps onto more lines")
local lines, shown = c5.tabs:GetHeight() / 26, 0
for n, r in ipairs(c5.tabs.rules) do
    if r:IsShown() then
        shown = shown + 1
        T.eq(r.points[1][3], -(26 * n - 1), "rule " .. n .. " under its line")
    end
end
T.eq(shown, lines, "a rule under each line")
local last = c5.tabs.buttons[12].points[1]
T.check(last[2] + c5.tabs.buttons[12]:GetWidth() <= 300 - 24 + 0.001, "and stays inside the page")

-- Listed by the caller (opts.nav): no tab row; the panels start where the
-- row would have, and controls.tabs picks one.
local np = CreateFrame("Frame", nil, UIParent)
np:SetWidth(500)
local heardNav = {}
local nh, nc = Kit.Render(np, entries, function() return db end, nil,
    { nav = true, tab = 2, onTab = function(n, total) heardNav[#heardNav + 1] = { n, total } end })
local set = nc.tabs
T.check(set ~= nil and set.buttons == nil, "no tab row drawn")
for _, child in ipairs(np.children) do
    T.check(not (child.buttons and child.rules), "no tab bar among the page's frames")
end
T.eq(table.concat(set.labels, ","), "One,Two", "the tab names, for the caller's list")
T.eq(set.selected, 2, "the remembered tab picked")
local np1, np2 = nc[3]:GetParent(), nc[5]:GetParent()
T.check(np2:IsShown() and not np1:IsShown(), "only its panel shows")
T.eq(np1.points[1][3], -(26 + 6), "panels right under the entries above (no row, no gap for one)")
T.eq(heardNav[1][1], 2, "told which tab at build")
T.eq(nh, 26 + 6 + 3 * 26, "the height returned is the picked tab's")
set:Select(1)
T.check(np1:IsShown() and not np2:IsShown(), "Select switches")
T.eq(heardNav[2][2], 26 + 6 + Kit.px(46), "and tells the new height")
set:Select(7)
T.eq(set.selected, 2, "a tab that doesn't exist: the last")

-- The Unit frames page: one tab per frame, cast bars and class power,
-- each a section under the page in the side list.
SlashCmdList.FATHOM("")
local Options = T.world.addons.Fathom_Options.ns.Options
Options.Show("Units")
local page = Options.pages.Units
local tabs = page.controls.tabs
T.check(tabs ~= nil, "Unit frames page has tabs")
T.eq(table.concat(tabs.labels, ","), "Player,Target,Target buffs and debuffs,Target of target,Focus,Focus buffs and debuffs,Pet,Player cast bar,Target cast bar,Focus cast bar,Shot timer,Class power,Heals and absorbs,Personal resource bar", "the tabs")
local subs = {}
for _, s in ipairs(Options.subButtons) do if s:IsShown() then subs[#subs + 1] = s.label.text end end
T.eq(table.concat(subs, ","), table.concat(tabs.labels, ","), "listed under the page in the side list")
local first = page.content.height
Options.subButtons[6]:Click()
T.eq(tabs.selected, 6, "a section opens from the side list")
T.check(page.content.height ~= first, "the scroll area follows the tab's height")
T.check(Options.subButtons[6].mark:IsShown() and not Options.subButtons[1].mark:IsShown(), "the open section marked")
T.eq(Options.subButtons[6].label.token, "accent", "in the accent colour")
T.eq(Options.subButtons[1].label.token, "muted", "the others muted")
T.eq(page.tab, 6, "tab remembered")
-- A section opens at its top, wherever the last one was scrolled to (on
-- a small screen, where Player scrolls).
UIParent.height = 400
_G.FathomOptionsWindow:Hide()
F.OpenOptions("Units")
Options.subButtons[1]:Click()
T.check(page.frame.bar:IsShown(), "on a small screen the section scrolls")
page.frame.scripts.OnMouseWheel(page.frame, -1)
T.check(page.frame:GetVerticalScroll() > 0, "scrolled down")
Options.subButtons[2]:Click()
T.eq(page.frame:GetVerticalScroll(), 0, "a section opens at its top")
UIParent.height = 1080
F.OpenOptions("Units")
Options.subButtons[6]:Click()
-- Another page and back: the sections follow the open page, and the
-- remembered one is still picked.
Options.Show("general")
for _, s in ipairs(Options.subButtons) do T.check(not s:IsShown(), "General has no sections listed") end
Options.navButtons[5]:Click()
T.eq(Options.pages.Units.controls.tabs.selected, 6, "back on Unit frames, the same section")
-- The scroll area follows: content height + 12, scroll told.
local updates = 0
local realUpdate = page.frame.Update
page.frame.Update = function(...) updates = updates + 1 return realUpdate(...) end
Options.subButtons[1]:Click()
-- (once from the switch, once from the content's OnSizeChanged as its
-- height changes, as in the client)
T.eq(updates, 2, "scroll area updated on a switch")
page.frame.Update = realUpdate
-- The hide switch explains itself on hover.
local tipText
local realTip = Kit.ShowTip
Kit.ShowTip = function(_, words) tipText = words end
for i, e in ipairs(page.entries) do
    if e.label == "Frame shown" and e.tip and e.tip:find("totem", 1, true) then
        -- Hover what takes the mouse: the dropdown's button.
        T.hover(page.controls[i].button)
    end
end
Kit.ShowTip = realTip
T.check(tipText and tipText:find("totem", 1, true) and tipText:find("reload", 1, true), "hide switch tooltip: what else goes, and the reload")
-- Settings still work inside a tab: class power's frame choice.
Options.subButtons[12]:Click() -- (after the Shot timer tab, which has a "Bar shown" of its own)
for i, e in ipairs(page.entries) do
    if e.label == "Bar shown" and e.key ~= "shot.enabled" then
        T.check(page.controls[i]:IsVisible(), "class power's choice visible in its tab")
        e.set("none")
    end
end
T.eq(F.hosts.Units:GetDB().classPower.enabled, false, "and it changes the setting")
T.done("tabs")
