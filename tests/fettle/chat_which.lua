-- Fettle's Chat choice (roadmap R2.4): Chinwag's, the game's, both or
-- neither, with a plain warning that neither hides every chat message.
local T = dofile("tests/lib/wow.lua")
_G.GameTooltip = T.newObject("GameTooltip", "GameTooltip")
local cf1 = T.newObject("Frame", "ChatFrame1", UIParent)
cf1:RegisterEvent("CHAT_MSG_SAY")
cf1.editBox = T.newObject("EditBox", "ChatFrame1EditBox", cf1)
_G.DEFAULT_CHAT_FRAME = cf1
_G.CHAT_FRAMES = { "ChatFrame1" }
_G.NUM_CHAT_WINDOWS = 1
_G.ChatTypeInfo = { SAY = { r = 1, g = 1, b = 1, id = 1 }, SYSTEM = { r = 1, g = 1, b = 0, id = 2 } }
_G.ChatTypeGroup = { SAY = { "CHAT_MSG_SAY" }, SYSTEM = { "CHAT_MSG_SYSTEM" } }
_G.ChatFrameMixin = {}
local box = cf1.editBox

-- Saved: both (the game's chat kept beside Chinwag's).
T.world.sv.FettleDB = { global = { Chat = { hideGame = false } } }
T.world.cvars.whisperMode = "popout"
T.addon("Fettle_Chat")
local F = T.loadAddon("Fettle", { modulesOn = true })
T.login()
local ns = T.world.addons.Fettle_Chat.ns
local win = _G.ChinwagWindow1
local printed
ns.host.Print = function(_, msg) printed = msg end

T.eq(ns.Which(), "both", "both read back")
T.check(win:IsShown(), "Chinwag's window shown")
T.check(cf1.parent == UIParent and cf1:IsVisible(), "the game's chat window kept")
T.check(cf1:IsEventRegistered("CHAT_MSG_SAY"), "and still listening")
T.check(box.parent == cf1, "its input box stays the game's")
T.eq(T.world.cvars.whisperMode, "popout", "the whisper setting left alone")
-- Lines the game's window prints itself still reach Chinwag's.
cf1:AddMessage("You feel rested.", 1, 1, 0, 2)
T.check(ns.Windows.TabText(1, 1):find("You feel rested.", 1, true), "a system line reaches Chinwag's window too")
-- A chat line the game's window prints is not taken twice, and the
-- game's window isn't silenced.
cf1:AddMessage("[Bob]: hi", 1, 1, 1, 1, nil, nil, "CHAT_MSG_SAY")
T.check(not ns.Windows.TabText(1, 1):find("[Bob]: hi", 1, true), "chat lines come from Chinwag's own capture only")
T.check(cf1:IsEventRegistered("CHAT_MSG_SAY"), "the kept window isn't silenced")

-- Chinwag's: the game's chat hidden at once.
ns.SetWhich("fettle")
T.eq(ns.Which(), "fettle", "Chinwag's read back")
T.check(not cf1:IsVisible() and not cf1:IsEventRegistered("CHAT_MSG_SAY"), "the game's chat hidden and silenced at once")
T.check(box.parent == win, "the input box moves under Chinwag's window")
T.eq(T.world.cvars.whisperMode, "inline", "whispers inline")
T.eq(ns.host:GetDB().oldWhisperMode, "popout", "the old whisper setting kept to give back")
-- Back to both: told it needs a reload.
printed = nil
ns.SetWhich("both")
T.eq(printed, "The game's chat window comes back after a /reload.", "the game's chat asked back: reload note")
T.check(win:IsShown(), "Chinwag's window still shown")

-- Neither: Chinwag's windows hidden too, with the warning; typing still works.
printed = nil
ns.SetWhich("none")
T.eq(ns.Which(), "none", "neither read back")
T.check(not win:IsShown() and not cf1:IsVisible(), "no chat window shows")
T.eq(printed, "Neither hides every chat message. You can still type in the input box.", "warned")
T.check(box.parent == UIParent, "the input box no longer hangs from a hidden window")
local p = box.points[1]
T.check(p and p[2] == win, "but sits where Chinwag's window is")
box:Show()
T.check(box:IsVisible(), "and shows when you start typing")
cf1:AddMessage("Still recorded.", 1, 1, 0, 2)
T.check(ns.Windows.TabText(1, 1):find("Still recorded.", 1, true), "lines are still kept for when chat shows again")
-- Chinwag's again: the windows come back at once.
ns.SetWhich("fettle")
T.check(win:IsShown() and box.parent == win, "Chinwag's window back, with the input box")

-- The game's: the module goes off, after a reload.
printed = nil
ns.SetWhich("game")
T.check(not F.Modules.IsEnabled("Chat"), "the game's switches the Chat module off")
T.eq(ns.Which(), "game", "the game's read back")
T.eq(printed, "The game's chat window comes back after a /reload.", "reload note")
ns.SetWhich("fettle")
T.check(F.Modules.IsEnabled("Chat"), "picking Chinwag's again switches it back on")

-- The settings page: four choices and the warning sentence.
local page = F.settingsPages.Chat
local dropdown, warning
for _, e in ipairs(page.options) do
    if e.type == "dropdown" then dropdown = e end
    if e.type == "text" and e.text:find("Neither hides every chat message", 1, true) then warning = e end
end
T.eq(dropdown and #dropdown.choices, 4, "four choices")
T.eq(dropdown.get(), "fettle", "the page reads the choice")
T.check(warning ~= nil, "a plain warning that neither hides every chat message")

-- A bad saved value is repaired.
T.reset()
_G.DEFAULT_CHAT_FRAME = T.newObject("Frame", "ChatFrame1", UIParent)
_G.CHAT_FRAMES = { "ChatFrame1" }
_G.ChatFrameMixin = {}
T.world.sv.FettleDB = { global = { Chat = { hideGame = "yes", showWindows = 3 } } }
T.addon("Fettle_Chat")
T.loadAddon("Fettle", { modulesOn = true })
T.login()
ns = T.world.addons.Fettle_Chat.ns
T.eq(ns.Which(), "fettle", "bad saved values read as Chinwag's")
T.done("chat_which")
