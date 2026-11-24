-- R1.12 (UX-08): one window and text size for Fettle's windows,
-- account-wide, applied at once to windows already built, which stay where
-- they are.
local T = dofile("tests/lib/wow.lua")

local F = T.loadAddon("Fettle")
T.login()
local Kit = F.Kit
local function said(words)
    for _, line in ipairs(T.world.printed) do if line:find(words, 1, true) then return true end end
    return false
end

T.eq(F.Themes.WindowScale(), 1, "100% by default")

local win = Kit.Window("SizesTestWindow", "Test", 300, 200)
local title = Kit.Text(win, "body", 12.5, "muted")
T.eq(select(2, title:GetFont()), 12.5, "fonts keep their own size (the window scales them)")
T.eq(win:GetScale(), 1, "window at 100%")
win:ClearAllPoints()
win:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 200, -100)

F.Themes.SetWindowScale(1.25)
T.eq(win:GetScale(), 1.25, "an open window rescales")
local _, _, _, x, y = win:GetPoint(1)
T.eq(x * 1.25, 200, "and stays where it was (x)")
T.eq(y * 1.25, -100, "and stays where it was (y)")
T.eq(select(2, title:GetFont()), 12.5, "fonts aren't set twice over")
local later = Kit.Window(nil, "Later", 100, 100)
T.eq(later:GetScale(), 1.25, "windows made later use the size too")
T.eq(Kit.window(nil, 100, 100):GetScale(), 1.25, "module windows too")

-- An open list closes (it would be left at the old size).
local value = 1
local dd = Kit.Dropdown(win, "Pick", function() return { { value = 1, text = "One" } } end,
    function() return value end, function(v) value = v end, 200)
dd.button:Click()
local pop = Kit.DropdownPopup()
T.eq(pop:GetScale(), 1.25, "a list opens at the window size")
F.Themes.SetWindowScale(1)
T.check(not pop:IsShown(), "an open list closes on a size change")

-- Only the offered sizes.
F.Themes.SetWindowScale(5)
T.eq(F.Themes.WindowScale(), 1.25, "too big: the largest size")
F.Themes.SetWindowScale(0.1)
T.eq(F.Themes.WindowScale(), 0.8, "too small: the smallest size")

-- Slash command.
T.world.printed = {}
SlashCmdList.FETTLE("scale 110%")
T.eq(F.Themes.WindowScale(), 1.1, "/fettle scale 110%")
T.check(said("Window size set to 110%"), "says so")
SlashCmdList.FETTLE("scale")
T.check(said("Window size: 110%. Choose 80%, 90%, 100%, 110%, 125%."), "/fettle scale lists the sizes")

-- Saved for the account; a damaged value is repaired (and said).
T.fire("PLAYER_LOGOUT")
T.saveVariables("FettleDB", "FettleCharDB")
T.eq(T.world.sv.FettleDB.windowScale, 1.1, "saved")
local sv = T.world.sv
T.reset()
T.world.sv = sv
sv.FettleDB.windowScale = "huge"
F = T.loadAddon("Fettle")
T.login()
T.eq(rawget(F.DB.account, "windowScale"), nil, "a damaged size is removed")
T.eq(F.Themes.WindowScale(), 1, "and 100% is used")

-- Huddle saves its scale with its position, so it opens in the same place
-- after the size changed.
T.reset()
_G.C_LFGList = setmetatable({}, { __index = function() return function() return nil end end })
_G.C_LFGList.GetAvailableCategories = function() return { 2 } end
_G.C_LFGList.GetLfgCategoryInfo = function() return { name = "Dungeons" } end
_G.C_LFGList.GetAvailableActivities = function() return {} end
_G.C_LFGList.GetSearchResults = function() return 0, {} end
_G.GameTooltip = T.newObject("GameTooltip", "GameTooltip")
T.addon("Fettle_LFG")
F = T.loadAddon("Fettle", { modulesOn = true })
T.login()
F.Themes.SetWindowScale(1.25)
SlashCmdList.FETTLE_LFG("")
local ns = T.world.addons.Fettle_LFG.ns
local frame = ns.Browser.GetFrame()
frame:ClearAllPoints()
frame:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 80, -40)
frame.scripts.OnDragStop(frame)
T.eq(ns.GetDB().point[5], 1.25, "the scale is saved with the position")
ns.Browser.Hide()
F.Themes.SetWindowScale(1)
ns.Browser.Show()
local _, _, _, px, py = frame:GetPoint(1)
T.eq(px, 100, "opens in the same place at the new size (x)")
T.eq(py, -50, "(y)")

T.done("sizes")
