-- R1.12 (UX-08): a text size and a window size for Fettle's windows,
-- account-wide, applied at once to windows already built.
local T = dofile("tests/lib/wow.lua")

local F = T.loadAddon("Fettle")
T.login()
local Kit = F.Kit
local function said(words)
    for _, line in ipairs(T.world.printed) do if line:find(words, 1, true) then return true end end
    return false
end

local text, window = F.Themes.Sizes()
T.eq(text, 1, "text at 100% by default")
T.eq(window, 1, "windows at 100% by default")

local win = Kit.Window("SizesTestWindow", "Test", 300, 200)
local title = Kit.Text(win, "body", 12, "muted")
local small = Kit.text(win, "body", 10, "muted")
local b = Kit.Button(win, "Invite", function() end)
local mb = Kit.button(win, "Whisper", function() end)
local fixed = Kit.Button(win, "OK", function() end, { width = 80 })
title:SetTextColor(1, 0, 0, 1) -- a colour set by hand (a selected tab)
title:SetText("Hello")
local before = b:GetWidth()
T.eq(select(2, title:GetFont()), 12, "text at its size")
T.eq(win:GetScale(), 1, "window at its size")

F.Themes.SetSizes(1.2, 1.1)
T.eq(select(2, title:GetFont()), 14, "text grows (12 at 120%)")
T.eq(select(2, small:GetFont()), 12, "module text grows too (10 at 120%)")
T.eq(win:GetScale(), 1.1, "the open window rescales")
T.check(b:GetWidth() > before, "a button fits its bigger label")
T.check(mb:GetWidth() > 24 + 7 * 6, "a module button too")
T.eq(fixed:GetWidth(), 80, "a fixed-width button keeps its width")
T.eq(title.textColor[1], 1, "colours set by hand are kept")
T.eq(title:GetText(), "Hello", "and the text")
local later = Kit.Window(nil, "Later", 100, 100)
T.eq(later:GetScale(), 1.1, "windows made later use the size too")
local w2 = Kit.window(nil, 100, 100)
T.eq(w2:GetScale(), 1.1, "module windows too")

-- Only the offered sizes.
F.Themes.SetSizes(5, 0.1)
text, window = F.Themes.Sizes()
T.eq(text, 1.3, "too big: the largest text size")
T.eq(window, 0.8, "too small: the smallest window size")

-- Slash commands.
T.world.printed = {}
SlashCmdList.FETTLE("textsize 110")
T.eq((F.Themes.Sizes()), 1.1, "/fettle textsize 110")
T.check(said("Text size set to 110%"), "says so")
SlashCmdList.FETTLE("scale 125%")
T.eq(select(2, F.Themes.Sizes()), 1.25, "/fettle scale 125%")
SlashCmdList.FETTLE("scale")
T.check(said("Window size: 125%. Choose 80%, 90%, 100%, 110%, 125%."), "/fettle scale lists the sizes")

-- Saved for the account, and a damaged value is repaired.
T.fire("PLAYER_LOGOUT")
T.saveVariables("FettleDB", "FettleCharDB")
T.eq(T.world.sv.FettleDB.textSize, 1.1, "text size saved")
T.eq(T.world.sv.FettleDB.windowScale, 1.25, "window size saved")
local sv = T.world.sv
T.reset()
T.world.sv = sv
sv.FettleDB.textSize = "huge"
F = T.loadAddon("Fettle")
T.login()
text, window = F.Themes.Sizes()
T.eq(text, 1, "a damaged text size goes back to 100%")
T.eq(window, 1.25, "the window size is kept")

T.done("sizes")
