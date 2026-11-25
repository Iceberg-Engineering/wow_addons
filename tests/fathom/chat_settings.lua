-- Chinwag's settings window inside Fathom (roadmap R2.3): split into tabs,
-- each fitting the window, and the window fitting a 768-high screen at the
-- largest window size (125%) with room for bigger text. The standalone
-- build's window is the same code (tests/chinwag.lua).
local T = dofile("tests/lib/wow.lua")
_G.GameTooltip = T.newObject("GameTooltip", "GameTooltip")
_G.DEFAULT_CHAT_FRAME = T.newObject("Frame", "ChatFrame1", UIParent)
_G.ChatFrame1 = _G.DEFAULT_CHAT_FRAME
_G.CHAT_FRAMES = { "ChatFrame1" }
_G.NUM_CHAT_WINDOWS = 1
_G.ChatTypeInfo = { SAY = { r = 1, g = 1, b = 1 } }
_G.ChatTypeGroup = { SAY = { "CHAT_MSG_SAY" } }
_G.ChatFrameMixin = {}
_G.GetChannelList = function() return 1, "General", false, 2, "Trade", false end
T.addon("Fathom_Chat")
local F = T.loadAddon("Fathom", { modulesOn = true })
T.login()
local ns = T.world.addons.Fathom_Chat.ns
local Core = ns.Core
local rows = dofile("tests/lib/chinwag_settings.lua")

ns.Options.Open(1, 1)
local f = ns.Options.Frame()
T.check(f ~= nil and f:IsShown(), "settings window open")
f.scripts.OnShow(f)
local bar = f.bar
local names = {}
for _, b in ipairs(bar.buttons) do names[#names + 1] = b.label:GetText() end
T.eq(table.concat(names, ","), "Chat tabs,Look,Whispers and history,Shared settings", "one tab per group of settings")

-- What a control is on: the page (panel) it sits in.
local function pageOf(w)
    while w do
        for n, panel in ipairs(f.panels) do if w == panel then return n end end
        w = w:GetParent()
    end
end

-- Every tab's rows sit inside the window, and the window fits the screen
-- at the game's largest UI scale (768 / 1.15 units high) at 100% and 125%
-- window size. (130% text is below, in a world loaded with it.)
local function fits(scale)
    SlashCmdList.FATHOM("scale " .. scale)
    T.eq(f:GetScale(), scale / 100, "window size " .. scale .. "%")
    for n, b in ipairs(bar.buttons) do
        b:Click()
        for i, panel in ipairs(f.panels) do
            T.eq(panel:IsShown(), i == n, ("%s: only its own page shows (page %d)"):format(names[n], i))
        end
        rows.check(f, n, T.check, ("%s at %d%%"):format(names[n], scale))
    end
    local h = f:GetHeight() * f:GetScale()
    T.check(h <= rows.SCREEN, ("the window fits the screen at %d%% (%d of %d)"):format(scale, h, rows.SCREEN))
end
local function fitsAll()
    fits(100)
    fits(125)
    SlashCmdList.FATHOM("scale 100")
end
fitsAll()

-- Every setting is reachable: on a page, and seen when its tab is picked.
local function reachable(w, label, n)
    T.eq(pageOf(w), n, label .. " on page " .. n)
    bar.buttons[n]:Click()
    T.check(w:IsVisible(), label .. " seen when its tab is picked")
end
local function byLabel(n, label)
    for _, item in ipairs(f.panels[n].items) do
        local w = item.widget
        if (w.label and w.label:GetText() or w:GetText()) == label then return w end
    end
end
local pages = {
    [2] = { "Text size", "Background", "Time", "Input box", "Fade old lines after 2 minutes", "Lock windows",
        "Show the game's chat buttons", "Chat text in Fathom's Text font", "Reset window positions" },
    [3] = { "Whispers", "Show whispers only in the whisper window", "Keep chat history between sessions", "Keep it for", "Join my channels on every character" },
    [4] = { "Own settings for this character", "Share these with all characters", "Take tabs from the game's chat" },
}
-- Share shows only for a character with its own settings.
byLabel(4, "Own settings for this character"):Click()
T.check(ns.Options.charState(), "this character now keeps its own")
for n, labels in pairs(pages) do
    for _, label in ipairs(labels) do
        local w = byLabel(n, label)
        T.check(w ~= nil, label .. " is there")
        if w then reachable(w, label, n) end
    end
end
T.check(f.panels[4].contentHeight <= f.body, "Shared settings with Share shown still fits")
byLabel(4, "Own settings for this character"):Click()
T.check(not ns.Options.charState(), "and back to shared")
for _, w in ipairs({ f.nameBox, f.allChannels, f.newTab, f.deleteTab }) do
    reachable(w, w.label and w.label:GetText() or "Name box", 1)
end
for _, section in ipairs(Core.SECTIONS) do
    for _, def in ipairs(section.types) do
        local row = f.typeRows[def.key]
        T.check(row ~= nil and pageOf(row) == 1, def.label .. " in the Chat tabs list")
    end
end

-- Settings still work from their tab.
local p = ns.Options.profile()
local was = p.fade
byLabel(2, "Fade old lines after 2 minutes"):Click()
T.eq(p.fade, not was, "Fade switches from the Look tab")
local tab = p.windows[1].tabs[1]
local had = tab.types.GUILD
f.typeRows.GUILD:Click()
T.eq(tab.types.GUILD and true or false, not had, "a message type switches from the Chat tabs list")

-- The window is sized from its content: bigger text wraps the notes onto
-- more lines, and the pages and window grow to hold them.
local before, lookBefore = f:GetHeight(), f.panels[2].contentHeight
local realSet = F.Kit.setFont
local function textTimes(k)
    F.Kit.setFont = function(fs, which, size) realSet(fs, which, (size or 12) * k) end
    F.Kit.Restyle()
    ns.Options.Refresh()
end
textTimes(3)
T.check(f.panels[2].contentHeight > lookBefore, "bigger text: the Look page's note takes more room")
T.check(f:GetHeight() > before, "and the window grows to hold it")
for n in ipairs(f.panels) do rows.check(f, n, T.check, names[n] .. " with bigger text") end
F.Kit.setFont = realSet
F.Kit.Restyle()
ns.Options.Refresh()
T.eq(f:GetHeight(), before, "and shrinks back")

-- The window is kept, so it opens again on the page last picked; a chat
-- tab's gear opens the Chat tabs page.
bar.buttons[3]:Click()
f:Hide()
ns.Options.Open()
T.eq(bar.selected, 3, "reopens on the page last picked")
T.check(f.panels[3]:IsShown() and not f.panels[1]:IsShown(), "showing that page")
ns.Options.Open(1, 1)
T.eq(bar.selected, 1, "a chat tab's gear opens the Chat tabs page")
local normal = f:GetHeight()

-- Text in windows at 130% (2.20, set before loading, as after a /reload):
-- fonts and rows grow, the notes hold their wrapped text, and every tab
-- still fits; at 125% window size the window fits the screen (668).
T.reset()
_G.GameTooltip = T.newObject("GameTooltip", "GameTooltip")
_G.DEFAULT_CHAT_FRAME = T.newObject("Frame", "ChatFrame1", UIParent)
_G.ChatFrame1 = _G.DEFAULT_CHAT_FRAME
_G.CHAT_FRAMES = { "ChatFrame1" }
_G.NUM_CHAT_WINDOWS = 1
_G.ChatTypeInfo = { SAY = { r = 1, g = 1, b = 1 } }
_G.ChatTypeGroup = { SAY = { "CHAT_MSG_SAY" } }
_G.ChatFrameMixin = {}
_G.GetChannelList = function() return 1, "General", false, 2, "Trade", false end
T.world.sv = { FathomDB = { windowText = 1.3 } }
T.addon("Fathom_Chat")
F = T.loadAddon("Fathom", { modulesOn = true })
T.login()
ns = T.world.addons.Fathom_Chat.ns
T.eq(ns.UI.textScale(), 1.3, "text in windows at 130%")
ns.Options.Open(1, 1)
f = ns.Options.Frame()
f.scripts.OnShow(f)
bar = f.bar
T.check(f:GetHeight() > normal, ("130%% text: a taller window (%d, was %d)"):format(f:GetHeight(), normal))
T.check(f.timestampTip:GetHeight() >= f.timestampTip:GetStringHeight(), "the timestamp tip holds its text")
T.check(f.shareNote:GetHeight() >= f.shareNote:GetStringHeight(), "the share note holds its text")
fitsAll()
SlashCmdList.FATHOM("scale 125")
local big = f:GetHeight() * f:GetScale()
T.check(big <= rows.SCREEN, ("130%% text at 125%%: the window fits the screen (%d of %d)"):format(big, rows.SCREEN))
-- The selected chat tab's chip is accent-filled with dark text: it never
-- takes Fathom's text outline (a black outline buries the letters); the
-- others do, and the outline follows the selection.
do
    local p2 = ns.Options.profile()
    local w1 = p2.windows[1]
    local added = #w1.tabs < 2
    if added then w1.tabs[#w1.tabs + 1] = Core.NewTab("Second", { "SAY" }) end
    F.Themes.SetOutline("outline")
    ns.Options.Open(1, 1)
    local chips = f.tabChips
    T.eq(chips[1].label.font[3], "", "selected tab chip: no outline")
    T.eq(chips[2].label.font[3], "OUTLINE", "the other tab chip: the outline")
    chips[2].scripts.OnClick(chips[2])
    T.eq(chips[1].label.font[3], "OUTLINE", "selection moved: the first chip takes the outline")
    T.eq(chips[2].label.font[3], "", "and the newly selected one drops it")
    chips[1].scripts.OnClick(chips[1])
    F.Themes.SetOutline("none")
    if added then w1.tabs[#w1.tabs] = nil end
    ns.Options.Open(1, 1)
end

T.done("chat_settings")
