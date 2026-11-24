-- Fathom's Chat choice (roadmap R2.4): Chinwag's, the game's, both or
-- neither, with a plain warning that neither hides every chat message.
local T = dofile("tests/lib/wow.lua")

local function gameChat()
    _G.GameTooltip = T.newObject("GameTooltip", "GameTooltip")
    local cf1 = T.newObject("Frame", "ChatFrame1", UIParent)
    cf1:RegisterEvent("CHAT_MSG_SAY")
    cf1:RegisterEvent("CHAT_MSG_WHISPER")
    cf1.editBox = T.newObject("EditBox", "ChatFrame1EditBox", cf1)
    -- A second game window that also shows whispers (a whisper tab).
    local cf2 = T.newObject("Frame", "ChatFrame2", UIParent)
    cf2:RegisterEvent("CHAT_MSG_WHISPER")
    _G.DEFAULT_CHAT_FRAME = cf1
    _G.CHAT_FRAMES = { "ChatFrame1", "ChatFrame2" }
    _G.NUM_CHAT_WINDOWS = 2
    _G.ChatTypeInfo = { SAY = { r = 1, g = 1, b = 1, id = 1 }, SYSTEM = { r = 1, g = 1, b = 0, id = 2 },
        WHISPER = { r = 1, g = 0.5, b = 1, id = 3 } }
    _G.ChatTypeGroup = { SAY = { "CHAT_MSG_SAY" }, SYSTEM = { "CHAT_MSG_SYSTEM" }, WHISPER = { "CHAT_MSG_WHISPER" } }
    _G.ChatFrameMixin = {}
    -- The game's small chat buttons (shown under Chinwag's window when asked).
    local menu = T.newObject("Button", "ChatFrameMenuButton", cf1)
    local channel = T.newObject("Button", "ChatFrameChannelButton", cf1)
    return cf1, cf2, menu, channel
end

local function count(text, words)
    local n, from = 0, 1
    while true do
        local s, e = text:find(words, from, true)
        if not s then return n end
        n, from = n + 1, e + 1
    end
end

local cf1, cf2, menu = gameChat()
local box = cf1.editBox
-- The hooks Chinwag puts on the game's chat run as Fathom's code (the
-- mock's hooksecurefunc); hookCount says which and how often.
local _, hookCount = T.trackHooks()

-- Saved: both (the game's chat kept beside Chinwag's), after an earlier
-- session that had set whispers inline for Chinwag.
T.world.sv.FathomDB = { global = { Chat = { hideGame = false, oldWhisperMode = "popout" } } }
T.world.cvars.whisperMode = "inline"
T.addon("Fathom_Chat")
local F = T.loadAddon("Fathom", { modulesOn = true })
T.login()
local ns = T.world.addons.Fathom_Chat.ns
local win = _G.ChinwagWindow1
local printed = {}
ns.host.Print = function(_, msg) printed[#printed + 1] = msg end
local function said(words)
    for _, m in ipairs(printed) do if m == words then return true end end
    return false
end

T.eq(ns.Which(), "both", "both read back")
T.check(win:IsShown(), "Chinwag's window shown")
T.check(cf1.parent == UIParent and cf1:IsVisible(), "the game's chat window kept")
T.check(cf1:IsEventRegistered("CHAT_MSG_SAY"), "and still listening")
T.check(box.parent == cf1, "its input box stays the game's")
T.eq(T.world.cvars.whisperMode, "popout", "the player's own whisper setting given back")
T.eq(ns.host:GetDB().oldWhisperMode, nil, "and forgotten")
-- Lines the game's window prints itself still reach Chinwag's.
cf1:AddMessage("You feel rested.", 1, 1, 0, 2)
T.check(ns.Windows.TabText(1, 1):find("You feel rested.", 1, true), "a system line reaches Chinwag's window too")
-- A chat line the game's window prints is not taken twice, and the
-- game's window isn't silenced.
cf1:AddMessage("[Bob]: hi", 1, 1, 1, 1, nil, nil, "CHAT_MSG_SAY")
T.check(not ns.Windows.TabText(1, 1):find("[Bob]: hi", 1, true), "chat lines come from Chinwag's own capture only")
T.check(cf1:IsEventRegistered("CHAT_MSG_SAY"), "the kept window isn't silenced")
-- Whispers come from the game's windows: from any of them, once.
cf2:AddMessage("[Ann] whispers: only here", 1, 0.5, 1, 3, nil, nil, "CHAT_MSG_WHISPER", { "only here", "Ann" })
T.eq(count(ns.Windows.TabText(1, 1), "only here"), 1, "a whisper shown only in another game window still reaches Chinwag")
T.advance(1)
cf1:AddMessage("[Ann] whispers: twice", 1, 0.5, 1, 3, nil, nil, "CHAT_MSG_WHISPER", { "twice", "Ann" })
cf2:AddMessage("[Ann] whispers: twice", 1, 0.5, 1, 3, nil, nil, "CHAT_MSG_WHISPER", { "twice", "Ann" })
T.eq(count(ns.Windows.TabText(1, 1), "whispers: twice"), 1, "a whisper shown in two game windows is one line")
T.advance(1)

-- Chinwag's: the game's chat hidden at once.
ns.SetWhich("fathom")
T.eq(ns.Which(), "fathom", "Chinwag's read back")
T.check(not cf1:IsVisible() and not cf1:IsEventRegistered("CHAT_MSG_SAY"), "the game's chat hidden and silenced at once")
T.check(box.parent == win, "the input box moves under Chinwag's window")
T.eq(T.world.cvars.whisperMode, "inline", "whispers inline")
T.eq(ns.host:GetDB().oldWhisperMode, "popout", "the old whisper setting kept to give back")
-- Hidden game windows: only the main window's whispers count.
cf2:AddMessage("[Ann] whispers: stray", 1, 0.5, 1, 3, nil, nil, "CHAT_MSG_WHISPER", { "stray", "Ann" })
T.eq(count(ns.Windows.TabText(1, 1), "stray"), 0, "a hidden second window's whisper isn't taken")
-- The game's chat buttons, when asked for, sit by Chinwag's window.
ns.Options.profile().gameButtons = true
ns.Options.lookChanged()
T.check(menu.parent == UIParent, "the game's chat buttons shown by Chinwag's window")
-- Back to both: told it needs a reload.
printed = {}
ns.SetWhich("both")
T.check(said("The game's chat window comes back after a /reload."), "the game's chat asked back: reload note")
T.check(win:IsShown(), "Chinwag's window still shown")

-- Neither: Chinwag's windows hidden too, with the warning; typing still works.
printed = {}
ns.SetWhich("none")
T.eq(ns.Which(), "none", "neither read back")
T.check(not win:IsShown() and not cf1:IsVisible(), "no chat window shows")
T.check(said("Neither hides every chat message. You can still type in the input box."), "warned")
T.check(menu.parent ~= UIParent and not menu:IsVisible(), "the game's chat buttons don't float where the hidden window is")
T.check(box.parent == UIParent, "the input box no longer hangs from a hidden window")
T.check(ns.Windows._boxBackground(box).parent == UIParent, "nor its background")
local p = box.points[1]
T.check(p and p[2] == win, "but sits where Chinwag's window is")
box:Show()
T.check(box:IsVisible(), "and shows when you start typing")
-- Something else anchoring the box the way Chinwag did leaves it be.
local points = {}
for i, pt in ipairs(box.points) do points[i] = pt end
local reparented = 0
local realSetParent = box.SetParent
box.SetParent = function(...) reparented = reparented + 1 return realSetParent(...) end
box:ClearAllPoints()
for _, pt in ipairs(points) do box:SetPoint(unpack(pt)) end
T.advance(0.1)
T.eq(reparented, 0, "the box anchored as Chinwag keeps it is left alone")
box:SetPoint("CENTER", UIParent, "CENTER")
T.advance(0.1)
T.check(reparented > 0 and box.parent == UIParent and box.points[1][2] == win, "moved elsewhere, it is put back")
box.SetParent = nil
cf1:AddMessage("Still recorded.", 1, 1, 0, 2)
T.check(ns.Windows.TabText(1, 1):find("Still recorded.", 1, true), "lines are still kept for when chat shows again")
-- Drawing only new windows (a whisper window) leaves the hidden ones as they are.
local cleared = 0
local view = win.views[1]
local realClear = view.Clear
view.Clear = function(...) cleared = cleared + 1 return realClear(...) end
ns.Windows.Build(ns.Options.profile(), true)
T.eq(cleared, 0, "hidden windows aren't drawn again for a new one")
T.check(not win:IsShown(), "and stay hidden")
view.Clear = nil
-- Chinwag's again: the windows come back at once.
ns.SetWhich("fathom")
T.check(win:IsShown() and box.parent == win, "Chinwag's window back, with the input box")
T.check(ns.Windows._boxBackground(box).parent == win, "and its background")
T.check(menu.parent == UIParent, "the game's chat buttons back by it")

-- In combat (R4.10): the hooks on the game's chat window and input box
-- run as Fathom's code and make no protected call. The game's chat
-- window isn't protected in the client; here it is, the stricter case, so
-- a hook that hid, moved or reparented it in combat would be counted.
T.eq(hookCount[cf1] and hookCount[cf1].AddMessage, 1, "the game's window's AddMessage hooked once")
T.eq(hookCount[cf1] and hookCount[cf1].AddMessageGroup, 1, "its message groups hooked once")
T.eq(hookCount[box] and hookCount[box].SetPoint, 1, "the input box's SetPoint hooked once")
T.eq(hookCount[box] and hookCount[box].Deactivate, 1, "and its Deactivate")
do
    local callsBefore = #T.world.secureCalls
    rawset(cf1, "protected", true)
    T.enterCombat()
    T.secure(function() -- the game's own chat code
        cf1:AddMessage("In combat.", 1, 1, 0, 2)
        cf1:AddMessageGroup("SAY")
        box:SetPoint("CENTER", UIParent, "CENTER")
        box:Deactivate()
    end)
    T.advance(0.1)
    T.leaveCombat()
    rawset(cf1, "protected", nil)
    T.eq(#T.world.secureCalls, callsBefore, "no chat hook makes a protected call in combat")
    T.check(ns.Windows.TabText(1, 1):find("In combat.", 1, true), "the line still reaches Chinwag's window")
    T.check(not cf1:IsEventRegistered("CHAT_MSG_SAY"), "the hidden window silenced again")
    T.check(box.points[1][2] == win, "the input box put back")
    T.check(not box:IsShown(), "and hidden when the game closes it")
end

-- The game's: the module goes off, after a reload.
printed = {}
ns.SetWhich("game")
T.check(not F.Modules.IsEnabled("Chat"), "the game's switches the Chat module off")
T.eq(ns.Which(), "game", "the game's read back")
T.check(said("The game's chat window comes back after a /reload."), "reload note")
T.check(said("To use Chinwag again, switch Chat back on under Modules on Fathom's General page."), "says where to switch it back on")
ns.SetWhich("fathom")
T.check(F.Modules.IsEnabled("Chat"), "picking Chinwag's again switches it back on")

-- The settings page: four choices and the warning sentence.
local page = F.settingsPages.Chat
local dropdown, warning
for _, e in ipairs(page.options) do
    if e.type == "dropdown" then dropdown = e end
    if e.type == "text" and e.text:find("Neither hides every chat message", 1, true) then warning = e end
end
T.eq(dropdown and #dropdown.choices, 4, "four choices")
T.eq(dropdown.get(), "fathom", "the page reads the choice")
T.check(warning ~= nil, "a plain warning that neither hides every chat message")
T.check(dropdown.tip:find("Modules on Fathom's General page", 1, true), "the page says where Chat is switched back on")

-- From both, the game's chat is already showing: no "comes back" note.
T.reset()
gameChat()
T.world.sv.FathomDB = { global = { Chat = { hideGame = false } } }
T.addon("Fathom_Chat")
F = T.loadAddon("Fathom", { modulesOn = true })
T.login()
ns = T.world.addons.Fathom_Chat.ns
printed = {}
ns.host.Print = function(_, msg) printed[#printed + 1] = msg end
ns.SetWhich("game")
T.check(not said("The game's chat window comes back after a /reload."), "no reload note for a chat already showing")
T.check(said("Chinwag's chat windows close after a /reload."), "Chinwag's windows close after the reload")

-- Bad saved values are cleared, not kept.
T.reset()
gameChat()
T.world.sv.FathomDB = { global = { Chat = { hideGame = "no", showWindows = 0 } } }
T.addon("Fathom_Chat")
T.loadAddon("Fathom", { modulesOn = true })
T.login()
ns = T.world.addons.Fathom_Chat.ns
local saved = ns.host:GetDB()
T.eq(rawget(saved, "hideGame"), nil, "a bad hideGame cleared")
T.eq(rawget(saved, "showWindows"), nil, "a bad showWindows cleared")
T.eq(ns.Which(), "fathom", "and they read as Chinwag's")
T.done("chat_which")
