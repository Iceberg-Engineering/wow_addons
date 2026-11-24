-- Settings tabs (roadmap 2.22): long pages split into tabs instead of one
-- long scroll. Kit.Render's "tab" entries and the Unit frames page.
local T = dofile("tests/lib/wow.lua")
_G.Settings = {
    RegisterCanvasLayoutCategory = function(frame, name) return { frame = frame, name = name } end,
    RegisterAddOnCategory = function() end,
}
_G.GameTooltip = T.newObject("GameTooltip", "GameTooltip")
T.addon("Fettle_Options")
T.addon("Fettle_Units")
local F = T.loadAddon("Fettle", { modulesOn = true })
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
-- Hover doesn't lose the picked colour.
bar.buttons[1].scripts.OnEnter(bar.buttons[1])
bar.buttons[1].scripts.OnLeave(bar.buttons[1])
T.eq(bar.buttons[1].label.token, "muted", "unpicked tab back to muted after hover")
-- A remembered tab opens first.
local p2 = CreateFrame("Frame", nil, UIParent)
p2:SetWidth(500)
local _, c2 = Kit.Render(p2, entries, function() return db end, nil, { tab = 2 })
T.eq(c2.tabs.selected, 2, "opens on the remembered tab")
local _, c3 = Kit.Render(p2, entries, function() return db end, nil, { tab = 9 })
T.eq(c3.tabs.selected, 2, "a tab that no longer exists: the last one")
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
local last = c5.tabs.buttons[12].points[1]
T.check(last[2] + c5.tabs.buttons[12]:GetWidth() <= 300 - 24 + 0.001, "and stays inside the page")

-- The Unit frames page: one tab per frame, cast bars and class power.
SlashCmdList.FETTLE("")
local Options = T.world.addons.Fettle_Options.ns.Options
Options.Show("Units")
local page = Options.pages.Units
local tabs = page.controls.tabs
T.check(tabs ~= nil, "Unit frames page has tabs")
local names = {}
for _, b in ipairs(tabs.buttons) do names[#names + 1] = b.label.text end
T.eq(table.concat(names, ","), "Player,Target,Target of target,Focus,Pet,Player cast bar,Target cast bar,Focus cast bar,Class power", "the tabs")
local first = page.content.height
tabs.buttons[6]:Click()
T.check(page.content.height ~= first, "the scroll area follows the tab's height")
-- Every tab fits the window: no scrollbar (the window less its title bar,
-- gap and reload bar).
local view = Options.HEIGHT - 29 - 8 - 36
for i, b in ipairs(tabs.buttons) do
    b:Click()
    T.check(page.content.height <= view, ("%s fits (%d of %d px)"):format(b.label.text, page.content.height, view))
end
tabs.buttons[6]:Click()
T.eq(page.tab, 6, "tab remembered")
-- Settings still work inside a tab.
local function findToggle(frame, words)
    for _, child in ipairs(frame.children) do
        if rawget(child, "Refresh") and child.label and child.label.text == words and child:IsVisible() then return child end
        local found = findToggle(child, words)
        if found then return found end
    end
end
tabs.buttons[9]:Click()
local show = findToggle(page.content, "Show")
T.check(show ~= nil, "class power's Show toggle visible in its tab")
show:Click()
T.eq(F.hosts.Units:GetDB().classPower.enabled, false, "and it changes the setting")
T.done("tabs")
