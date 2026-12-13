-- QoL (roadmap 5.12): one key for dialogues, on the mocks of the forever
-- popups (tests/lib/staticpopup.lua), quest frame (tests/lib/questinfo.lua)
-- and quest pages, gossip list and key presses (tests/lib/dialogs.lua).
-- Off by default and nothing registered while off; switched on, Space
-- reaches a one-shot override binding to Fathom's click proxy, and the
-- game's own secure click presses: the top popup's first button (not a
-- skipped one, nor one too new, empty, greyed or missing), the quest
-- frame's button (never a reward for you while there is a choice), the
-- first gossip line that isn't a quest in progress, the greeting page's
-- first quest; 1 to 9 pick a gossip line, a greeting quest or a reward,
-- and gossip lines show their numbers. Nothing while typing, with a
-- modifier, in combat or with DialogueUI's window open. The binding goes
-- after its click, by the failsafe and at combat start, on both
-- settings of ActionButtonUseKeyDown; nothing is written on the game's
-- frames.
local T = dofile("tests/lib/wow.lua")
dofile("tests/lib/staticpopup.lua")(T)
dofile("tests/lib/questinfo.lua")(T)
dofile("tests/lib/dialogs.lua")(T)
local W, F, P, Q, D, ns, DK, hooked, hookCount

local function world(qol, opts)
    opts = opts or {}
    T.reset()
    T.settingsStub()
    T.installTooltip()
    hooked, hookCount = T.trackHooks()
    W = T.world
    P = T.installStaticPopup()
    Q = T.installQuestInfo()
    D = T.installDialogs(Q)
    if opts.dui then Q.installDUI() end
    local sv = { FathomDB = { modules = { QoL = true }, global = {} } }
    if qol then sv.FathomDB.global.QoL = qol end
    W.sv = sv
    T.addon("Fathom_Options")
    T.addon("Fathom_QoL")
    F = T.loadAddon("Fathom")
    T.login()
    ns = W.loaded.Fathom_QoL and W.addons.Fathom_QoL.ns or nil
    DK = ns and ns.DialogKey
end
local function db() return ns.host:GetDB() end
local function change(key, value)
    local t, k = db(), key
    local a, b = key:match("^(.-)%.(.+)$")
    if a then t, k = db()[a], b end
    t[k] = value
    F.settingsPages.QoL.onChange(ns.host, key, value)
end
-- A popup shown by the game, old enough to be pressed.
local function popup(which, ...)
    local d = P.show(which, ...)
    T.advance(0.5)
    return d
end
local function lastClick() return P.clicked[#P.clicked] end
local function lastCall() return D.calls[#D.calls] end
local function bound() return W.overrideBindings.SPACE end
local function clean(label)
    T.eq(T.fieldsWritten(P.frames, P.keys, hooked), "", label .. ": no field written on the popups")
    T.eq(P.defsWritten(), "", label .. ": no popup definition changed")
    T.eq(T.fieldsWritten(Q.frames, Q.keys, hooked), "", label .. ": nor on the quest frame")
    T.eq(T.fieldsWritten(D.frames, D.keys, hooked), "", label .. ": nor on the quest pages and gossip lines")
    T.eq(#W.secureCalls, 0, label .. ": no protected call from addon code")
    for _, c in ipairs(D.calls) do
        T.check(c.secure, label .. ": " .. c.call .. " ran from the game's secure click")
    end
    for _, c in ipairs(P.clicked) do
        T.check(c.secure, label .. ": popup " .. tostring(c.which) .. " pressed by the game's secure click")
    end
end
local function keyFrames()
    local n = 0
    for _, f in ipairs(T.frames) do
        if rawget(f, "keyboard") and f.scripts.OnKeyDown and f:IsVisible() then n = n + 1 end
    end
    return n
end
-- Combat start as the client orders it: the event, then lockdown.
local function combatStarts()
    T.fire("PLAYER_REGEN_DISABLED")
    W.combat = true
end

---------------------------------------------------------------------------
-- Off by default
---------------------------------------------------------------------------
world()
T.eq(F.Modules.byKey.QoL.helpers.dialogKey, false, "one key for dialogues is a helper, off by default")
T.check(not db().dialogKey, "off in a fresh install")
T.eq(db().dialogKeyBind, "SPACE", "its key is Space by default")
T.check(db().dialogNumbers, "number keys on by default (within the helper)")
T.eq(F.Modules.byKey.QoL.helpers.dialogNumbers, nil, "the number keys are a setting, not a helper")
T.check(DK.Proxy() == nil, "off: no proxy made")
T.eq((DK.Listening()), false, "no events")
T.eq(keyFrames(), 0, "no frame takes the keyboard")
T.eq(D.callbacks("OnAcquiredFrame") + D.callbacks("OnDataRangeChanged"), 0, "no callback on the gossip list")
T.eq(hookCount[_G].StaticPopup_Show, 1, "only the one popup hook, Type DELETE's")
local d = popup("CONFIRM_BINDER", "Goldshire")
T.eq(D.press("SPACE"), "game", "off: Space goes to the game")
T.check(d:IsShown(), "the popup stays")
P.cancel(d)
D.gossip({ options = { { "Hello" } } })
T.check(not DK.LabelOf(D.lineFor(D.data[4])), "off: no numbers on gossip lines")
D.closeGossip()
-- Alone, it loads the module.
world({ deleteWord = false, dialogKey = true })
T.eq(F.Modules.state.QoL.status, "loaded", "the dialogue key alone loads QoL at login")
world({ deleteWord = false })
T.eq(F.Modules.state.QoL.status, "ready", "with every helper off it still waits")

---------------------------------------------------------------------------
-- Switched on: the proxy
---------------------------------------------------------------------------
world({ dialogKey = true })
local proxy = DK.Proxy()
T.check(proxy ~= nil, "switched on, the proxy is made")
T.eq(proxy:GetName(), "FathomDialogKeyProxy", "named, for the binding")
T.eq(proxy.template, "InsecureActionButtonTemplate", "from the game's click template")
T.eq(proxy:GetAttribute("type"), "click", "a click action")
T.eq(table.concat(proxy.clicks, ","), "AnyDown,AnyUp", "registered for the press and the release")
T.eq(proxy.strata, "TOOLTIP", "above everything")
T.check(proxy.keyboard and proxy.propagate == true, "takes the keyboard and lets every key go on")
T.check(proxy:IsShown(), "shown out of combat")
T.eq((DK.Listening()), true, "combat events registered")
T.eq(hookCount[_G].StaticPopup_Show, 1, "still one secure hook on StaticPopup_Show (shared)")
local globals = 0
for _ in pairs(hooked[_G]) do globals = globals + 1 end
T.eq(globals, 1, "and nothing else of the game's hooked")
T.eq(D.callbacks("OnAcquiredFrame"), 1, "one acquired-frame callback on the gossip list")
T.eq(D.callbacks("OnDataRangeChanged"), 1, "and one on its data range")

-- Nothing open: Space jumps.
T.eq(D.press("SPACE"), "game", "nothing open: Space goes to the game (jumps)")
T.check(bound() == nil, "and nothing is bound")

---------------------------------------------------------------------------
-- Popups
---------------------------------------------------------------------------
-- ActionButtonUseKeyDown on (the default): the press clicks.
d = popup("CONFIRM_BINDER", "Goldshire")
local down, up = D.press("SPACE")
T.eq(down, "click", "Space reaches the proxy's binding")
T.eq(up, "game", "the release goes to the game again")
T.eq(lastClick().which, "CONFIRM_BINDER", "the popup was pressed")
T.eq(lastClick().index, 1, "its first button")
T.check(lastClick().secure, "by the game's secure click")
T.check(not d:IsShown(), "and it closes")
T.check(bound() == nil, "the binding went after its click")
T.eq(proxy:GetAttribute("clickbutton"), nil, "and so did the target")
-- Off: the release clicks.
W.cvars.ActionButtonUseKeyDown = "0"
d = popup("CONFIRM_BINDER", "Goldshire")
local before = #P.clicked
T.eq(D.press("SPACE", { held = true }), "click", "CVar off: the press reaches the binding")
T.eq(#P.clicked, before, "but doesn't act")
T.check(d:IsShown(), "the popup still shows while the key is held")
T.check(bound() ~= nil, "and the binding waits for the release")
T.eq(D.release("SPACE"), "click", "the release clicks")
T.eq(lastClick().which, "CONFIRM_BINDER", "and presses the popup")
T.check(not d:IsShown() and bound() == nil, "closed, and the binding gone")
W.cvars.ActionButtonUseKeyDown = "1"
T.eq(W.overrideBindings.SPACE, nil, "no binding left")

-- The 0.3 s rule.
d = P.show("CONFIRM_BINDER", "Goldshire")
T.eq(D.press("SPACE"), "game", "a popup that just appeared: Space jumps")
T.check(d:IsShown(), "and it stays")
T.advance(0.2)
T.eq(D.press("SPACE"), "game", "still too new at 0.2 s")
T.advance(0.15)
T.eq(D.press("SPACE"), "click", "pressed once 0.3 s have passed")
T.check(not d:IsShown(), "accepted")

-- Skipped by default.
for _, which in ipairs({ "SKINNED_REPOP", "CONFIRM_BATTLEFIELD_ENTRY", "CONFIRM_LOOT_DISTRIBUTION" }) do
    T.check(DK.Skipped(which), which .. " is skipped by default")
end
for _, which in ipairs({ "CONFIRM_SUMMON", "DUEL_REQUESTED", "RESURRECT", "PARTY_INVITE", "CONFIRM_LOOT_ROLL",
    "SHARD_TRANSFER_IMMEDIATE", "ADDON_ACTION_FORBIDDEN" }) do
    d = popup(which, "Someone")
    T.eq(D.press("SPACE"), "game", which .. " is left alone")
    T.check(d:IsShown(), which .. " stays")
    P.cancel(d)
end
-- Purchases: skipped by default, pressed when the group is off, and on for
-- an old saved profile that has no such key.
T.check(DK.Skipped("CONFIRM_BUY_BANK_TAB"), "CONFIRM_BUY_BANK_TAB is skipped by default")
d = popup("CONFIRM_BUY_BANK_TAB", "10g")
T.eq(D.press("SPACE"), "game", "the bank tab purchase is left alone")
T.check(d:IsShown(), "and stays")
P.cancel(d)
db().dialogSkip.purchases = nil
T.check(DK.Skipped("CONFIRM_BUY_BANK_TAB"), "an old profile without the key skips purchases")
db().dialogSkip.purchases = true
change("dialogSkip.purchases", false)
d = popup("CONFIRM_BUY_BANK_TAB", "10g")
T.eq(D.press("SPACE"), "click", "purchases unticked: the purchase is accepted")
T.check(not d:IsShown(), "and closes")
change("dialogSkip.purchases", true)
-- A group unticked: pressed.
change("dialogSkip.summons", false)
d = popup("CONFIRM_SUMMON", "Someone wants to summon you.")
T.eq(D.press("SPACE"), "click", "summons unticked: the summon is accepted")
T.check(not d:IsShown(), "closed")
-- Its text still empty (the game fills it in later): left alone.
d = popup("CONFIRM_SUMMON", "")
T.eq(D.press("SPACE"), "game", "a popup with no text yet is left alone")
P.setText(d, "Someone wants to summon you.")
T.eq(D.press("SPACE"), "click", "pressed once its text is in")
change("dialogSkip.summons", true)
-- Always skipped, whatever the groups.
for _, g in ipairs(DK.SKIP) do change("dialogSkip." .. g.key, false) end
d = popup("ADDON_ACTION_FORBIDDEN", "Something")
T.eq(D.press("SPACE"), "game", "the popup that turns an addon off is never pressed")
P.cancel(d)
for _, g in ipairs(DK.SKIP) do change("dialogSkip." .. g.key, true) end
-- A skipped popup is as if not there: the gossip behind it is picked.
D.gossip({ options = { { "Train me." } } })
d = popup("DUEL_REQUESTED", "Someone")
T.eq(D.press("SPACE"), "click", "a skipped popup lets the key through to the gossip behind it")
T.eq(lastCall().call, "C_GossipInfo.SelectOptionByIndex", "the gossip line was picked")
T.check(d:IsShown(), "and the duel is still asked")
P.cancel(d)
D.closeGossip()

-- Nothing to press on the top popup: the key passes, never to what's under it.
d = popup("BATTLEFIELD_DELAYED")
T.check(not d:GetButton1():IsEnabled(), "a popup counting down greys its first button")
T.eq(D.press("SPACE"), "game", "a greyed first button: Space jumps")
P.endDelay(d)
T.eq(D.press("SPACE"), "click", "pressed once it can be")
d = popup("CAMP", 20)
T.check(not d:GetButton1():IsShown(), "CAMP has only Cancel")
T.eq(D.press("SPACE"), "game", "a popup with no first button: the key passes (no logout cancelled)")
local d2 = popup("CONFIRM_BINDER", "Goldshire")
T.eq(D.press("SPACE"), "game", "the popup under it isn't pressed either")
T.check(d:IsShown() and d2:IsShown(), "both still show")
P.cancel(d)
T.eq(D.press("SPACE"), "click", "with the top one gone, the next is pressed")
local getB = d2.GetButton1
d = popup("CONFIRM_BINDER", "Goldshire")
rawset(d, "GetButton1", function() return nil end)
T.eq(D.press("SPACE"), "game", "a dialog with no first button at all: the key passes")
rawset(d, "GetButton1", getB)
P.cancel(d)

-- Typing, modifiers.
d = popup("ADD_FRIEND")
T.check(d:GetEditBox():HasFocus(), "the friend popup's box has focus")
T.eq(D.press("SPACE"), "game", "while an edit box has focus, Space types")
P.cancel(d)
d:GetEditBox():ClearFocus()
local chat = CreateFrame("EditBox", "ChatFrame1EditBox", UIParent)
d = popup("CONFIRM_BINDER", "Goldshire")
chat:SetFocus()
T.eq(D.press("SPACE"), "game", "typing in chat with a popup open: Space types")
chat:ClearFocus()
for _, m in ipairs({ "shift", "ctrl", "alt" }) do
    W.mods[m] = true
    T.eq(D.press("SPACE"), "game", m .. " held: the key does what it always does")
    W.mods[m] = nil
end
T.check(d:IsShown(), "the popup waited")
T.eq(D.press("SPACE"), "click", "and is pressed after")

-- In combat: nothing.
d = popup("CONFIRM_BINDER", "Goldshire")
combatStarts()
T.check(not proxy:IsShown(), "combat hides the proxy")
T.eq(D.press("SPACE"), "game", "in combat Space is the game's")
T.check(bound() == nil and d:IsShown(), "nothing bound, nothing pressed")
T.leaveCombat()
T.check(proxy:IsShown(), "shown again after combat")
T.eq(D.press("SPACE"), "click", "and the key works again")
clean("after popups")

---------------------------------------------------------------------------
-- The quest window
---------------------------------------------------------------------------
D.progress(true)
T.eq(D.press("SPACE"), "click", "progress page: Space")
T.eq(lastCall().call, "CompleteQuest", "continues (Complete)")
D.progress(false)
local n = #D.calls
T.eq(D.press("SPACE"), "game", "a quest you can't hand in yet: the key passes")
T.eq(#D.calls, n, "nothing called")
D.detail(true)
D.press("SPACE")
T.eq(lastCall().call, "AcceptQuest", "details page: accepts")
D.detail(false)
T.eq(D.press("SPACE"), "game", "while the text fades in (Accept greyed): passes")

local A, B, C = { id = 101, name = "A" }, { id = 102, name = "B" }, { id = 103, name = "C" }
D.rewardPage({})
D.press("SPACE")
T.eq(lastCall().call, "GetQuestReward", "no choice: hands in")
T.eq(lastCall().arg, 0, "with no reward picked")
D.rewardPage({ A })
D.press("SPACE")
T.eq(lastCall().call .. ":" .. lastCall().arg, "GetQuestReward:1", "one choice: the game takes it")
D.rewardPage({ A, B, C })
n = #D.calls
T.eq(D.press("SPACE"), "game", "a choice to make, none picked: the key passes")
T.eq(#D.calls, n, "never a reward picked for you (not even the error)")
T.eq(D.press("2"), "click", "2 picks the second reward")
T.eq(Q.info.itemChoice, 2, "by the reward button's own click")
T.eq(#D.calls, n, "picking doesn't hand in")
D.press("SPACE")
T.eq(lastCall().call .. ":" .. lastCall().arg, "GetQuestReward:2", "then Space hands it in")
D.rewardPage({ A, B, C })
T.secure(function() Q.choiceButtons()[3]:Click() end)
T.eq(Q.info.itemChoice, 3, "picked with the mouse")
D.press("SPACE")
T.eq(lastCall().arg, 3, "Space hands in the one you picked")
D.rewardPage({ A, B, C })
T.eq(D.press("NUMPAD1"), "click", "the numpad's 1 picks too")
T.eq(Q.info.itemChoice, 1, "the first")
T.eq(D.press("5"), "game", "5 with three rewards: key 5 is the action button's")
D.rewardPage({ A })
T.eq(D.press("1"), "game", "one reward: the numbers stay the action buttons'")
D.closeQuest()
-- Greeting page.
D.greeting({ { title = "Started", isComplete = false }, { title = "Done", isComplete = true } }, { { title = "New" } })
D.press("SPACE")
T.eq(lastCall().call .. ":" .. lastCall().arg, "SelectActiveQuest:2", "greeting: the first quest, past one not done yet")
D.press("1")
T.eq(lastCall().call .. ":" .. lastCall().arg, "SelectActiveQuest:1", "1: the first quest shown")
D.press("3")
T.eq(lastCall().call .. ":" .. lastCall().arg, "SelectAvailableQuest:1", "3: the quest on offer after your two")
T.eq(D.press("4"), "game", "4: nothing there")
D.greeting({}, { { title = "New" } })
D.press("SPACE")
T.eq(lastCall().call, "SelectAvailableQuest", "a quest on offer only: picked")
D.closeQuest()
clean("after the quest window")

---------------------------------------------------------------------------
-- Gossip
---------------------------------------------------------------------------
D.gossip({ available = { { "Offer", 501 } }, active = { { "Started", 502, false }, { "Done", 503, true } },
    options = { { "Train me." }, { "Goodbye." } } })
D.press("SPACE")
T.eq(lastCall().call .. ":" .. lastCall().arg, "C_GossipInfo.SelectAvailableQuest:501", "Space picks the first line")
D.gossip({ active = { { "Started", 502, false }, { "Done", 503, true } }, options = { { "Train me." } } })
D.press("SPACE")
T.eq(lastCall().call .. ":" .. lastCall().arg, "C_GossipInfo.SelectActiveQuest:503", "past a quest in progress")
D.gossip({ active = { { "Started", 502, false } }, options = { { "Train me." }, { "Goodbye." } } })
D.press("SPACE")
T.eq(lastCall().call .. ":" .. lastCall().arg, "C_GossipInfo.SelectOptionByIndex:0", "to the first option")
D.press("1")
T.eq(lastCall().call .. ":" .. lastCall().arg, "C_GossipInfo.SelectActiveQuest:502", "1 picks line 1, in progress or not")
D.press("3")
T.eq(lastCall().call .. ":" .. lastCall().arg, "C_GossipInfo.SelectOptionByIndex:1", "3 picks line 3")
T.eq(D.press("4"), "game", "4: no line 4, the action button's")
-- The numbers drawn.
local function labelText(e)
    local f = DK.LabelOf(D.lineFor(e))
    return f and f:IsShown() and f.text:GetText() or nil
end
local lines = {}
for _, e in ipairs(D.data) do if e.index then lines[#lines + 1] = e end end
T.eq(labelText(lines[1]) .. labelText(lines[2]) .. labelText(lines[3]), "123", "each line shows its number")
T.eq(DK.LabelOf(D.lineFor(D.data[1])), nil, "the greeting text has none")
T.check(DK.LabelOf(lines[1] and D.lineFor(lines[1])):GetParent() == D.lineFor(lines[1]), "a frame of Fathom's on the line")
-- Inside the line's bounds (the list clips anything outside a line).
do
    local line = D.lineFor(lines[1])
    local f = DK.LabelOf(line)
    local point, rel, relPoint, x, y = f:GetPoint(1)
    T.eq(point .. ">" .. relPoint, "TOPRIGHT>TOPLEFT", "anchored by its top right to the line's left edge")
    T.check(rel == line, "to the line itself")
    local w, h = f:GetSize()
    T.check(x - w >= 0, "inside the line (the list clips what lies outside)")
    T.check(y <= 1 and h <= 16 + 1, "and within its height")
    T.check(f:GetFrameLevel() > line:GetFrameLevel(), "drawn above the line")
    -- The line moves over to make room: bullet and text 18 px right, the
    -- text 18 px narrower so it still ends at the line's edge, the number
    -- right-aligned 3 px before the bullet.
    local _, _, _, ix = line.Icon:GetPoint(1)
    T.eq(ix, 21, "the bullet moved right (x 21)")
    T.eq(x, 18, "the number ends 3 px before the bullet")
    T.check(x <= ix, "the number left of the bullet, not over it")
    local tpt, trel = f.text:GetPoint(1)
    T.eq(tpt, "RIGHT", "the digit anchored by its right edge only")
    T.check(trel == f and (f.text:GetWidth() or 0) == 0, "with no fixed width, so it is never cut to dots")
    local tp, _, _, tx = line:GetFontString():GetPoint(1)
    T.eq(tp .. tx, "LEFT38", "the text moved right (x 38)")
    T.eq(line:GetFontString():GetWidth(), 257, "and is 18 px narrower")
    T.check(tx + line:GetFontString():GetWidth() <= line:GetWidth(), "so it still ends inside the line")
    T.check(D.layouts >= 1, "the list laid out again once the lines were set up (real heights)")
end
-- A long list that scrolls.
local opts = {}
for i = 1, 11 do opts[i] = { "Option " .. i } end
D.gossip({ options = opts }, { rows = 8 })
local long = {}
for _, e in ipairs(D.data) do if e.index then long[#long + 1] = e end end
T.eq(labelText(long[5]), "5", "in view: numbered")
T.check(D.lineFor(long[7]) == nil, "line 7 is out of view")
T.eq(D.press("7"), "game", "a line out of view isn't clicked (nothing scrolled from addon code)")
D.scroll(5)
T.eq(labelText(long[7]), "7", "scrolled in, it is numbered (acquired-frame callback)")
D.press("7")
T.eq(lastCall().arg, 6, "and 7 picks it")
D.scroll(8)
T.check(D.lineFor(long[10]) ~= nil and labelText(long[10]) == nil, "line 10 has no number (keys 1 to 9 only)")
do
    local _, _, _, ix = D.lineFor(long[10]).Icon:GetPoint(1)
    T.eq(ix, 21, "but moves over like the numbered lines, so the list stays in line")
end
-- A recycled line takes its new number.
D.gossip({ options = { { "Only" } } })
T.eq(labelText(D.data[4]), "1", "a reused line shows its new number")
local shownLabels = 0
for _, f in ipairs(T.frames) do
    for _, line in ipairs(D.box.GetFrames()) do
        if DK.LabelOf(line) == f and f:IsShown() then shownLabels = shownLabels + 1 end
    end
end
T.eq(shownLabels, 1, "only the one line numbered")
-- Number keys off.
local resizesBefore, layoutsBefore = D.resizes, D.layouts
change("dialogNumbers", false)
T.check(D.resizes > resizesBefore, "numbers off with the window open: the line sized again for its old width")
T.check(D.layouts > layoutsBefore, "and the list laid out again")
T.eq(labelText(D.data[4]), nil, "numbers off: no number drawn")
do
    local line = D.lineFor(D.data[4])
    local _, _, _, ix = line.Icon:GetPoint(1)
    local _, _, _, tx = line:GetFontString():GetPoint(1)
    T.eq(ix .. "/" .. tx .. "/" .. line:GetFontString():GetWidth(), "3/20/275", "numbers off: the line is back where the game put it")
end
T.eq(D.press("1"), "game", "and 1 is the action button's")
D.press("SPACE")
T.eq(lastCall().call, "C_GossipInfo.SelectOptionByIndex", "the main key still picks")
change("dialogNumbers", true)
T.eq(labelText(D.data[4]), "1", "back on: drawn again")
D.closeGossip()
clean("after gossip")

---------------------------------------------------------------------------
-- DialogueUI's window
---------------------------------------------------------------------------
world({ dialogKey = true }, { dui = true })
T.check(not DK.DialogueUIOwnsKeys(), "DialogueUI's window hidden: not its keys")
Q.dui:Show()
T.check(DK.DialogueUIOwnsKeys(), "shown: its keys")
_G.DialogueUI_DB = { PrimaryControlKey = 0 }
T.check(DK.DialogueUIOwnsKeys(), "its window is its own even with its keys off (its settings never read)")
D.progress(true)
n = #D.calls
T.eq(D.press("SPACE"), "game", "with DialogueUI's window open, Space is left to it")
D.gossip({ options = { { "Hi" } } })
T.eq(D.press("1"), "game", "and so is 1")
T.eq(#D.calls, n, "nothing pressed on the quest or gossip window")
d = popup("CONFIRM_BINDER", "Goldshire")
T.eq(D.press("SPACE"), "click", "a popup is still pressed (DialogueUI doesn't touch popups)")
T.check(not d:IsShown(), "accepted")
Q.dui:Hide()
_G.DialogueUI_DB = nil
D.press("SPACE")
T.eq(lastCall().call, "CompleteQuest", "its window closed: the game's quest window again")
D.closeGossip()
clean("after DialogueUI")

---------------------------------------------------------------------------
-- The failsafe, combat, a helper sharing the key
---------------------------------------------------------------------------
world({ dialogKey = true })
local shared = {}
DK.ShareKey({ yield = function(key) shared[#shared + 1] = "yield " .. key end,
    reclaim = function(key) shared[#shared + 1] = "reclaim " .. key end })
d = popup("CONFIRM_BINDER", "Goldshire")
D.press("SPACE")
T.eq(table.concat(shared, ","), "yield SPACE,reclaim SPACE", "a helper on the same key gives it up and gets it back")
-- CVar off, the release never comes: cleared after 2 s.
W.cvars.ActionButtonUseKeyDown = "0"
shared = {}
DK.ShareKey({ reclaim = function(key) shared[#shared + 1] = key end })
d = popup("CONFIRM_BINDER", "Goldshire")
D.press("SPACE", { held = true })
T.check(bound() ~= nil, "bound while the key is held")
T.advance(1.9)
T.check(bound() ~= nil, "still there at 1.9 s")
T.advance(0.2)
T.check(bound() == nil, "the failsafe clears it at 2 s")
T.eq(select(2, DK.Listening()), nil, "nothing armed")
T.check(#shared >= 1, "and the sharing helper gets its key back")
T.eq(D.release("SPACE"), "game", "the late release goes to the game")
T.check(d:IsShown(), "nothing pressed")
-- CVar on, no click came: cleared at the next frame.
W.cvars.ActionButtonUseKeyDown = "1"
DK.Proxy().scripts.OnKeyDown(DK.Proxy(), "SPACE")
T.check(bound() ~= nil, "bound")
T.nextFrame()
T.check(bound() == nil, "CVar on: cleared the next frame when no click came")
-- Combat start clears it.
W.cvars.ActionButtonUseKeyDown = "0"
D.press("SPACE", { held = true })
T.check(bound() ~= nil, "bound, waiting for the release")
combatStarts()
T.check(bound() == nil, "combat start clears the binding")
T.check(not DK.Proxy():IsShown(), "and hides the proxy")
T.eq(#W.secureCalls, 0, "all before lockdown")
T.eq(D.release("SPACE"), "game", "the release in combat is the game's")
T.leaveCombat()
W.cvars.ActionButtonUseKeyDown = "1"
P.cancel(d)
-- A key held down: no second binding.
d = popup("CONFIRM_BINDER", "Goldshire")
W.cvars.ActionButtonUseKeyDown = "0"
D.press("SPACE", { held = true })
DK.Proxy().scripts.OnKeyDown(DK.Proxy(), "SPACE")
T.eq(D.release("SPACE"), "click", "a repeat while held changes nothing")
T.eq(#P.clicked, 2, "pressed once")
W.cvars.ActionButtonUseKeyDown = "1"
clean("after the failsafe")

-- Switched on in combat: the proxy waits for combat to end.
world()
combatStarts()
change("dialogKey", true)
T.check(DK.Proxy() == nil, "switched on in combat: no proxy yet")
T.leaveCombat()
T.check(DK.Proxy() ~= nil and DK.Proxy():IsShown(), "made and shown when combat ends")
T.eq(#W.secureCalls, 0, "nothing restricted done in combat")

---------------------------------------------------------------------------
-- Switching off, and the settings page
---------------------------------------------------------------------------
world({ dialogKey = true })
D.gossip({ options = { { "Hi" } } })
T.eq(labelText(D.data[4]), "1", "numbered")
change("dialogKey", false)
T.eq((DK.Listening()), false, "unticked: events unregistered")
T.check(not DK.Proxy():IsShown(), "the proxy hidden")
T.eq(keyFrames(), 0, "nothing takes the keyboard")
T.eq(labelText(D.data[4]), nil, "numbers gone")
T.eq(D.press("SPACE"), "game", "Space is the game's")
change("dialogKey", true)
T.eq(D.press("SPACE"), "click", "ticked again: works at once")
D.closeGossip()

local page = F.settingsPages.QoL
local byKey, skips = {}, 0
for _, e in ipairs(page.options) do
    if e.key then byKey[e.key] = e end
    if e.key and e.key:find("^dialogSkip%.") then skips = skips + 1 end
    if e.tip then T.check(e.tip:find("%.$"), "tip is a sentence: " .. e.tip) end
    if e.type == "text" then T.check(e.text:find("%.$"), "text is a sentence") end
end
T.eq(byKey.dialogKey.label, "One key for dialogues", "the helper's switch")
T.eq(byKey.dialogKeyBind.type, "key", "the key is picked by pressing it")
T.eq(byKey.dialogNumbers.type, "toggle", "the number keys' switch")
T.eq(skips, #DK.SKIP, "a switch for each group of skipped popups")
T.check(byKey["dialogSkip.summons"] and byKey["dialogSkip.invites"] and byKey["dialogSkip.votes"], "summons, invites, kick votes")
db().dialogKey = false
T.check(not byKey.dialogKeyBind.enabledWhen(), "greyed while the helper is off")
db().dialogKey = true

-- The key picker (Kit's "key").
local Kit = ns.host:Kit()
local value = "SPACE"
local field = Kit.KeyField(UIParent, "The key", function() return value end, function(v) value = v end, 300,
    { prompt = "Press a key", none = "None" })
T.eq(field.button.label:GetText(), "SPACE", "shows the key")
field.button.scripts.OnClick(field.button, "LeftButton")
T.eq(field.button.label:GetText(), "Press a key", "clicked: asks for a key")
T.check(field.button.keyboard and field.button.propagate == false, "and keeps the next key from the game")
D.press("LSHIFT")
T.eq(value, "SPACE", "Shift alone is waited past")
D.press("F")
T.eq(value, "F", "the key pressed is set")
T.check(not field.button.keyboard, "and it stops listening")
field.button.scripts.OnClick(field.button, "LeftButton")
D.press("ESCAPE")
T.eq(value, "F", "Escape gives up")
W.combat = true
field.button.scripts.OnClick(field.button, "LeftButton")
T.check(not field.button.keyboard, "in combat a click asks for nothing")
W.combat = false
field.button.scripts.OnClick(field.button, "LeftButton")
combatStarts()
T.check(not field.button.keyboard, "combat start gives up")
T.leaveCombat()

-- Another key.
change("dialogKeyBind", "F")
d = popup("CONFIRM_BINDER", "Goldshire")
T.eq(D.press("SPACE"), "game", "Space jumps again")
T.eq(D.press("F"), "click", "F presses the popup")
T.check(W.overrideBindings.F == nil, "its binding gone after")
clean("at the end")

T.done("qol_dialogkey")
