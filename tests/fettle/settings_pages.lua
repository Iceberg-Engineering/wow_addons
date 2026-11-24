-- The settings window with the real modules installed (roadmap R1.4): the
-- General page fits the window without a scrollbar, and the Huddle and
-- Larder pages are in the side list and open their windows.
local T = dofile("tests/lib/wow.lua")

_G.Settings = {
    RegisterCanvasLayoutCategory = function(frame, name) return { frame = frame, name = name } end,
    RegisterAddOnCategory = function() end,
}
_G.GameTooltip = T.newObject("GameTooltip", "GameTooltip")

-- Enough of the group finder API for Huddle's window to open.
_G.C_LFGList = setmetatable({}, { __index = function() return function() return nil end end })
_G.C_LFGList.GetAvailableCategories = function() return { 2 } end
_G.C_LFGList.GetLfgCategoryInfo = function() return { name = "Dungeons" } end
_G.C_LFGList.GetAvailableActivities = function() return {} end
_G.C_LFGList.GetSearchResults = function() return 0, {} end

T.addon("Fettle_Options")
T.addon("Fettle_LFG")
T.addon("Fettle_Larder")
T.addon("Fettle_Units")
local F = T.loadAddon("Fettle", { modulesOn = true })
T.login()
SlashCmdList.FETTLE("")
local win = _G.FettleOptionsWindow
T.check(win and win:IsShown(), "settings window open")
local Options = T.world.addons.Fettle_Options.ns.Options

-- General fits: the window less its title bar, gap and reload bar.
local general = Options.pages.general
local view = Options.HEIGHT - 29 - 8 - 36
T.check(general.content.height <= view, ("General page fits (%d of %d px)"):format(general.content.height, view))

-- UX-05: a page taller than the window shows a scrollbar that scrolls it.
local Kit = Fettle.Kit
local scroll, content = Kit.Scroll(UIParent)
scroll:SetHeight(100)
content:SetHeight(80)
scroll:Update()
T.check(not scroll.bar:IsShown(), "no scrollbar when everything fits")
content:SetHeight(400)
scroll:Update()
T.check(scroll.bar:IsShown(), "a scrollbar when the content is taller")
local lo, hi = scroll.bar:GetMinMaxValues()
T.eq(hi - lo, 300, "it covers the hidden part")
scroll.scripts.OnMouseWheel(scroll, -1)
T.eq(scroll:GetVerticalScroll(), 40, "the wheel scrolls")
T.eq(scroll.bar:GetValue(), 40, "and moves the bar")
scroll.bar:SetValue(250)
scroll.bar.scripts.OnValueChanged(scroll.bar, 250)
T.eq(scroll:GetVerticalScroll(), 250, "dragging the bar scrolls")
for _ = 1, 20 do scroll.scripts.OnMouseWheel(scroll, -1) end
T.eq(scroll:GetVerticalScroll(), 300, "never past the end")

local function findButton(frame, words)
    for _, child in ipairs(frame.children) do
        if child.label and child.label.text == words then return child end
        local found = findButton(child, words)
        if found then return found end
    end
end

-- Huddle: listed, and its button opens Huddle (and keeps it open).
local nav = findButton(win, "Huddle")
T.check(nav ~= nil, "Huddle in the side list")
nav:Click()
local open = findButton(win, "Open Huddle")
T.check(open ~= nil, "Huddle page shown")
local lfg = T.world.addons.Fettle_LFG.ns
open:Click()
T.check(lfg.Browser.IsShown(), "Huddle opened")
T.check(not win:IsShown(), "settings window closed so it doesn't cover Huddle")
win:Show()
open:Click()
T.check(lfg.Browser.IsShown(), "clicking again keeps Huddle open")
lfg.Browser.Hide()

-- Larder: the same.
win:Show()
findButton(win, "Larder"):Click()
open = findButton(win, "Open Larder options")
T.check(open ~= nil, "Larder page shown")
local larder = T.world.addons.Fettle_Larder.ns
open:Click()
T.check(larder.GetConfigFrame() and larder.GetConfigFrame():IsShown(), "Larder options opened")
T.check(not win:IsShown(), "settings window closed so it doesn't cover Larder")
win:Show()
open:Click()
T.check(larder.GetConfigFrame():IsShown(), "clicking again keeps Larder options open")

-- Dropdowns (UX-19): an arrow, ten rows at most with the wheel for the
-- rest, Esc closes the list only, and a pick sets the value.
local Kit = _G.Fettle.Kit
local choices, value = {}, 1
for i = 1, 15 do choices[i] = { value = i, text = "Choice " .. i } end
local dd = Kit.Dropdown(UIParent, "Pick", function() return choices end,
    function() return value end, function(v) value = v end, 200)
T.check(dd.button.arrow ~= nil, "dropdown shows an arrow")
T.eq(dd.button.label.text, "Choice 1", "shows the current choice")
dd.button:Click()
local pop = Kit.DropdownPopup()
T.check(pop:IsShown(), "list opens")
local shownRows = 0
for _, r in ipairs(pop.rows) do if r:IsShown() then shownRows = shownRows + 1 end end
T.eq(shownRows, 10, "a long list shows ten rows")
for _ = 1, 20 do pop.scripts.OnMouseWheel(pop, -1) end
T.eq(pop.offset, 5, "the wheel scrolls to the last choice and no further")
T.eq(pop.rows[10].label.text, "Choice 15", "last row is the last choice")
win:Show()
T.eq(pop.keyboard, true, "an open list listens for keys")
T.eq(pop.propagate, true, "and passes keys on to the game")
pop.scripts.OnKeyDown(pop, "W")
T.eq(pop.propagate, true, "other keys still reach the game (moving, casting)")
pop.scripts.OnKeyDown(pop, "ESCAPE")
T.check(not pop:IsShown(), "Esc closes the list")
T.eq(pop.propagate, false, "and keeps Esc from the window under it")
T.check(win:IsShown(), "so the window stays open")
-- In combat the game won't let an addon hold a key back: the list closes
-- as combat starts, and one opened in combat leaves keys alone.
dd.button:Click()
T.enterCombat()
pop.scripts.OnEvent(pop, "PLAYER_REGEN_DISABLED")
T.check(not pop:IsShown(), "combat closes an open list")
dd.button:Click()
T.check(pop:IsShown(), "a list opens in combat")
T.check(not pop.keyboard, "without taking keys")
local okKey = pcall(pop.scripts.OnKeyDown, pop, "ESCAPE")
T.check(okKey, "a key in combat raises no blocked-action error")
pop:Hide()
T.leaveCombat()
dd.button:Click()
pop.rows[3]:Click()
T.eq(value, 3, "a pick sets the value")
T.eq(dd.button.label.text, "Choice 3", "and shows it")
T.check(not pop:IsShown(), "and closes the list")
dd.button:Click()
dd.button:Click()
T.check(not pop:IsShown(), "clicking the button again closes the list")

-- UX-24: a greyed-out button's reason shows when you point at it.
local shownTip
local realShowTip = Kit.ShowTip
Kit.ShowTip = function(_, words) shownTip = words end
local b = Kit.button(UIParent, "Invite")
b:SetTip("Only the leader can invite.")
b:SetEnabled(false)
T.hover(b)
Kit.ShowTip = realShowTip
T.eq(shownTip, "Only the leader can invite.", "a greyed-out button still shows why")
-- Refont measures buttons again (a font that loaded late is wider).
b.label:SetText("A much longer label")
Kit.Refont()
T.eq(b:GetWidth(), 24 + #"A much longer label" * 6, "Refont measures buttons again")

T.done("settings_pages")
