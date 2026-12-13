-- Faded lines stay faded: a line that arrives in a tab that isn't open, or
-- a new person's whisper tab added to "One window", never brings the open
-- tab's faded lines back (the views that didn't change are not drawn again).
local T = dofile("tests/lib/wow.lua")
_G.GameTooltip = T.newObject("GameTooltip", "GameTooltip")
_G.DEFAULT_CHAT_FRAME = T.newObject("Frame", "ChatFrame1", UIParent)
_G.ChatFrame1 = _G.DEFAULT_CHAT_FRAME
_G.CHAT_FRAMES = { "ChatFrame1" }
_G.NUM_CHAT_WINDOWS = 1
_G.ChatTypeInfo = { SAY = { r = 1, g = 1, b = 1 }, EMOTE = { r = 1, g = 1, b = 1 } }
_G.ChatTypeGroup = { SAY = { "CHAT_MSG_SAY" }, EMOTE = { "CHAT_MSG_EMOTE" } }
_G.ChatFrameMixin = {}
T.addon("Fathom_Chat")
T.loadAddon("Fathom", { modulesOn = true })
T.login()
local ns = T.world.addons.Fathom_Chat.ns
local Core, W = ns.Core, ns.Windows
local profile = ns.Options.profile()
profile.fade = true
profile.fadeAfter = 30
profile.whisperWindows = "combined"

local w1 = profile.windows[1]
w1.tabs = { Core.NewTab("Say", { "SAY" }), Core.NewTab("Emotes", { "EMOTE" }) }
w1.selected = 1
W.Build(profile)
local f1 = W.Frame(1)
local function say(group, text) W.Add(text, 1, 1, 1, { groups = { group } }) end

-- A line in another existing tab.
say("SAY", "Mira Ashvale says: hello")
say("SAY", "Mira Ashvale says: still here?")
local open = f1.views[1]
T.eq(open.fading, true, "fading is on in the views")
T.fadeOut(open)
local faded, total = T.fadedLines(open)
T.eq(faded, 2, "the open tab's lines have faded")
say("EMOTE", "Mira Ashvale waves.")
faded, total = T.fadedLines(open)
T.check(faded == 2 and total == 2, "a line in another tab leaves the open tab's lines faded")
T.eq(f1.views[2].smfLines[1].faded, false, "the new line is plain in its own tab")
T.eq(f1.views[1], open, "and the open view is the same one")

-- The first whisper from a new person in "One window".
local function whisper(name, text)
    W.Add(name .. " whispers: " .. text, 1, 0.5, 1, { whisper = name, groups = { "WHISPER" } })
end
whisper("Bram Oakes", "psst")
local ww = profile.windows[2]
T.check(ww and ww.whispers, "a whisper window of its own was made")
local wf = W.Frame(2)
local ann = wf.views[1]
T.fadeOut(ann)
T.eq((T.fadedLines(ann)), 1, "the open whisper tab has faded")
whisper("Cora Vell", "hello")
T.eq(#ww.tabs, 2, "the new person has a tab")
T.eq(wf.views[1], ann, "the open view is kept")
faded, total = T.fadedLines(ann)
T.check(faded == 1 and total == 1, "a new person's tab doesn't bring the open tab's lines back")
local new = wf.views[2]
T.check(new and #new.smfLines == 1 and not new.smfLines[1].faded, "the new tab has its line")
T.eq(new.fading, true, "with fading on")
T.eq(new.timeVisible, 30, "and its time")
T.eq(new:IsShown(), false, "and isn't the open one")
T.eq(ann:IsShown(), true, "the open tab is still shown")
T.check(wf.tabs[2]:IsShown(), "the tab button is there")


-- A plain tab in the whisper window that shows whispers still gets the new
-- person's line, and is marked unread.
ww.tabs[#ww.tabs + 1] = Core.NewTab("All whispers", { "WHISPER" })
W.AddTab(2)
local allIdx = #ww.tabs
W.Select(2, 1)
whisper("Dana Pike", "first from Dana")
local allView = wf.views[allIdx]
T.eq(ww.tabs[allIdx].name, "All whispers", "the plain tab is still last before Dana's tab")
allIdx = nil
for i, t in ipairs(ww.tabs) do if t.name == "All whispers" then allIdx = i end end
allView = wf.views[allIdx]
local n0 = #allView.smfLines
whisper("Eli Marsh", "hello from Eli")
local lastTab = #ww.tabs
T.eq(ww.tabs[lastTab].whisper, "Eli Marsh", "Eli has the last tab")
T.check(#allView.smfLines == n0 + 1, "the plain tab got Eli's line")
T.check(wf.unread[allIdx], "and is marked unread")
T.check(#wf.views[lastTab].smfLines == 1, "Eli's own tab has the line once")
T.eq(ww.selected, 1, "the selected tab stays selected")
local danaIdx
for i, t in ipairs(ww.tabs) do if t.whisper == "Dana Pike" then danaIdx = i end end
T.check(wf.unread[danaIdx], "Dana's tab keeps its unread mark")
T.check(wf.unread[lastTab], "Eli's tab is marked unread")
T.eq(#wf.views, #ww.tabs, "a view for each tab")

-- A tab put in without a view of its own: adding the next person's tab
-- draws the whole window again, and that already gives every tab the
-- line, so it isn't added a second time.
ww.tabs[#ww.tabs + 1] = Core.NewTab("More whispers", { "WHISPER" })
local moreIdx = #ww.tabs
whisper("Juno Hart", "only once from Juno")
local function count(view, text)
    local n = 0
    for _, l in ipairs(view.smfLines) do
        if type(l.text) == "string" and l.text:find(text, 1, true) then n = n + 1 end
    end
    return n
end
T.eq(count(wf.views[moreIdx], "only once from Juno"), 1, "a redrawn window's tab has the line once")
T.eq(count(wf.views[allIdx], "only once from Juno"), 1, "and so has the plain tab")
T.eq(count(wf.views[#ww.tabs], "only once from Juno"), 1, "and Juno's own tab")
T.eq(#wf.views, #ww.tabs, "a view for each tab")

-- Moving a person to the window ("Move to whisper window") into the
-- existing window: the open tab stays faded, the new tab is selected.
T.fadeOut(wf.views[1])
local cf = wf.views[1] -- one of Hubbub's own views, as the menu passes it
W.PopOutWhisper("WHISPER", "Gus Rowe", cf)
T.eq(#wf.views, #ww.tabs, "a view for each tab")
local gus = #ww.tabs
T.eq(ww.tabs[gus].whisper, "gus rowe", "the new tab is the last")
T.eq(ww.selected, gus, "and selected")
T.check(wf.views[gus]:IsShown() and not wf.views[1]:IsShown(), "and shown")
local faded1 = T.fadedLines(wf.views[1])
T.check(faded1 == #wf.views[1].smfLines, "the tab that was open keeps its lines faded")
W.Select(2, 1)

-- A tab removed first leaves a spare view: a new person still doesn't
-- redraw the others.
ww.tabs[#ww.tabs] = nil -- Gus's tab goes
W.Build(profile)
wf = W.Frame(2)
T.check(#wf.views > #ww.tabs, "a spare view is left")
T.fadeOut(wf.views[1])
local first = wf.views[1]
local spare = wf.views[#ww.tabs + 1]
whisper("Hana Voss", "hi")
T.eq(wf.views[#ww.tabs], spare, "the spare view is used for the new tab")
T.eq(wf.views[1], first, "the open view is kept")
T.eq((T.fadedLines(first)), #first.smfLines, "and stays faded after a tab was removed")
T.eq(#wf.views[#ww.tabs].smfLines >= 1, true, "the new tab has the line")

-- Windows hidden (hideAll): a new whisper doesn't show the window, and the
-- new tab is marked unread.
W.hideAll = true
W.Build(profile)
wf = W.Frame(2)
T.check(not wf:IsShown(), "the window is hidden")
whisper("Ivo Lane", "psst")
T.check(not wf:IsShown(), "a new whisper doesn't show it")
T.check(wf.unread[#ww.tabs], "the new tab is marked unread")
W.hideAll = false
W.Build(profile)

T.done("chat_fade")
