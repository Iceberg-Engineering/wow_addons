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

T.done("chat_fade")
