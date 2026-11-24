-- 2.20: the text size in windows, apart from the window size. Account-wide,
-- used from the next login (layouts are worked out when a window is built).
local T = dofile("tests/lib/wow.lua")

local F = T.loadAddon("Fettle")
T.login()
local Kit, Th = F.Kit, F.Themes
local function said(words)
    for _, line in ipairs(T.world.printed) do if line:find(words, 1, true) then return true end end
    return false
end

T.eq(Th.WindowText(), 1, "100% by default")
T.eq(Kit.px(26), 26, "heights as they are")
T.eq(Th.SetWindowText(1.3), true, "a new size waits for a reload")
T.eq(Th.WindowText(), 1, "the size in use doesn't change before it")
T.eq(Th.WindowTextSetting(), 1.3, "the saved size does")
T.eq(Th.SetWindowText(1.04), false, "back to the size in use: nothing waits")
T.eq(Th.WindowTextSetting(), 1, "the nearest offered size is kept")
Th.SetWindowText(1.3)

-- The settings page entry says when it waits.
SlashCmdList.FETTLE("")
T.fire("PLAYER_LOGOUT")
T.saveVariables("FettleDB", "FettleCharDB")
local sv = T.world.sv
T.eq(sv.FettleDB.windowText, 1.3, "saved account-wide")

-- Next login: the text and the rows that hold it grow; the window doesn't.
T.reset()
T.world.sv = sv
F = T.loadAddon("Fettle")
T.login()
Kit, Th = F.Kit, F.Themes
T.eq(Th.WindowText(), 1.3, "used after the login")
local win = Kit.Window("TextSizeWindow", "Test", 300, 200)
T.eq(win:GetScale(), 1, "the window keeps its size")
local fs = Kit.Text(win, "body", 12, "text")
T.check(math.abs(select(2, fs:GetFont()) - 15.6) < 0.01, "text 30% bigger")
local toggle = Kit.Toggle(win, "Thing", function() return false end, function() end, 200)
T.eq(toggle:GetHeight(), Kit.px(22), "a toggle row grows with it")
T.eq(Kit.px(22), 29, "rounded up to whole pixels")
local button = Kit.Button(win, "Go", function() end)
T.eq(button:GetHeight(), 32, "buttons too")
local m = Kit.text(win, "player", 12)
T.check(math.abs(select(2, m:GetFont()) - 15.6) < 0.01, "players' text (names, notes) too")
-- A settings page lays out around the bigger rows.
local page = CreateFrame("Frame", nil, win)
page:SetWidth(400)
local h = Kit.Render(page, {
    { type = "toggle", label = "One", get = function() return true end, set = function() end },
    { type = "toggle", label = "Two", get = function() return true end, set = function() end },
}, function() return {} end)
T.eq(h, 2 * Kit.px(26), "rows spaced for the bigger text")
local tabs = Kit.Tabs(page, { "A", "B" })
T.eq(tabs:GetHeight(), Kit.px(26), "tab rows too")

-- Smaller than normal: text shrinks, rows keep their height.
Th.SetWindowText(0.9)
T.reset()
T.world.sv = { FettleDB = { windowText = 0.9 } }
F = T.loadAddon("Fettle")
T.login()
T.eq(F.Kit.px(22), 22, "rows never shrink")
fs = F.Kit.Text(F.Kit.Window("Small", "S", 100, 100), "body", 10, "text")
T.check(math.abs(select(2, fs:GetFont()) - 9) < 0.01, "text 10% smaller")

-- A damaged saved size is cleared.
T.reset()
T.world.sv = { FettleDB = { windowText = "big" } }
F = T.loadAddon("Fettle")
T.login()
T.eq(rawget(F.DB.account, "windowText"), nil, "damaged size removed")
T.eq(F.Themes.WindowText(), 1, "normal size used")

T.done("textsize")
