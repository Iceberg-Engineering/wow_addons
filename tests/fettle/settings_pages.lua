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

T.done("settings_pages")
