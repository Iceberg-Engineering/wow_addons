-- QoL (roadmap 5.4): "Type DELETE for me" in the game's delete-item popup,
-- on the mock of the forever StaticPopup (tests/lib/staticpopup.lua).
-- Off by default; switched on it loads at login only while a helper is
-- ticked; the word typed only into DELETE_GOOD_ITEM and
-- DELETE_GOOD_QUEST_ITEM, never into another popup or over text already
-- there; Yes and Enter then destroy the item from the game's own secure
-- code; nothing written on the popups or their definitions; the hook is
-- one secure post-hook; the settings page.
local T = dofile("tests/lib/wow.lua")
dofile("tests/lib/staticpopup.lua")(T)
dofile("tests/lib/questinfo.lua")(T)
local W, F, P, Q, ns, hooked, hookCount

-- A fresh world. on: QoL switched on; sv: the saved QoL settings; dui:
-- DialogueUI's window exists before the module loads.
local function world(on, qol, dui)
    T.reset()
    T.settingsStub()
    T.installTooltip()
    hooked, hookCount = T.trackHooks()
    W = T.world
    P = T.installStaticPopup()
    Q = T.installQuestInfo()
    if dui then Q.installDUI() end
    local sv = { FathomDB = { modules = {}, global = {} } }
    if on then sv.FathomDB.modules.QoL = true end
    if qol then sv.FathomDB.global.QoL = qol end
    W.sv = sv
    T.addon("Fathom_Options")
    T.addon("Fathom_QoL")
    F = T.loadAddon("Fathom")
    T.login()
    ns = W.loaded.Fathom_QoL and W.addons.Fathom_QoL.ns or nil
end
local function text(d) return d:GetEditBox():GetText() end
local function yes(d) return d:GetButton1():IsEnabled() end
local function noWrites(label)
    T.eq(T.fieldsWritten(P.frames, P.keys, hooked), "", label .. ": no field written on the popups")
    T.eq(P.defsWritten(), "", label .. ": no popup definition changed")
end

---------------------------------------------------------------------------
-- Off by default
---------------------------------------------------------------------------
world(false)
T.eq(F.Modules.state.QoL.status, "off", "a fresh install has QoL off")
T.check(not F.Modules.IsEnabled("QoL"), "it is opt-in")
T.check(F.Modules.byKey.QoL.notSuggested, "and the first-run wizard doesn't tick it")
T.check(not W.loaded.Fathom_QoL, "not loaded")
local d = P.deleteItem(4)
T.eq(d.which, "DELETE_GOOD_ITEM", "an epic asks for the word")
T.eq(text(d), "", "nothing is typed while QoL is off")
T.check(not yes(d), "and Yes stays greyed")
T.eq(hooked[_G], nil, "nothing hooked")
P.cancel(d)

---------------------------------------------------------------------------
-- Switched on: loads at login, types the word
---------------------------------------------------------------------------
world(true)
T.eq(F.Modules.state.QoL.status, "loaded", "switched on, it loads at login")
T.check(ns.host:GetDB().deleteWord, "Type DELETE for me is on by default")
T.check(hooked[_G] and hooked[_G].StaticPopup_Show, "one secure hook on StaticPopup_Show")
T.eq(hookCount[_G].StaticPopup_Show, 1, "hooked once")
local hookedGlobals = 0
for _ in pairs(hooked[_G]) do hookedGlobals = hookedGlobals + 1 end
T.eq(hookedGlobals, 1, "and nothing else hooked")

d = P.deleteItem(4)
T.eq(text(d), "DELETE", "the word is typed into the good-item popup")
T.check(yes(d), "the game's own handler enabled Yes")
T.check(d:GetEditBox():HasFocus(), "the box keeps the focus the game gave it")
local last = P.textChanged[#P.textChanged]
T.check(not last.secure and last.user == false, "the game's OnTextChanged ran as addon code, not as typing")
noWrites("after typing the word")
P.clickYes(d)
T.eq(#P.deleted, 1, "Yes destroys the item")
T.eq(P.deleted[1].call, "C_Item.DeleteItem", "by the item's GUID, as Forever's popup data says")
T.eq(P.deleted[1].guid, "Item-1-0-0000000000000001", "the GUID the game passed")
T.check(P.deleted[1].secure, "C_Item.DeleteItem runs from the game's secure code (not blocked)")
T.check(not d:IsShown(), "and the popup closes")
T.eq(text(d), "", "the game empties the box as it hides")

-- Enter works the same.
d = P.deleteItem(3, true)
T.eq(d.which, "DELETE_GOOD_QUEST_ITEM", "a rare quest item has its own popup")
T.eq(text(d), "DELETE", "the word is typed there too")
P.pressEnter(d)
T.eq(#P.deleted, 2, "Enter destroys it")
T.eq(P.deleted[2].call, "C_Item.DeleteItem", "by its GUID")
T.check(P.deleted[2].secure, "securely")

-- A popup with no GUID (the Mainline handler) takes the cursor's item.
d = P.show("DELETE_GOOD_ITEM", "Thunderfury")
T.eq(text(d), "DELETE", "the word is typed with no popup data too")
P.clickYes(d)
T.eq(P.deleted[#P.deleted].call, "DeleteCursorItem", "Yes destroys the cursor's item")
T.check(P.deleted[#P.deleted].secure, "securely")
T.check(not d:IsShown(), "and closes the popup")

-- Shown again while open (the game reuses the dialog).
d = P.deleteItem(4)
local again = P.deleteItem(4, false, "Ashbringer")
T.check(again == d, "the same popup is reused")
T.eq(text(again), "DELETE", "the word is typed again after the game emptied it")
P.cancel(again)
T.eq(#P.deleted, 3, "No (or Esc) still cancels")

-- Popups with nothing to type, or not ours.
d = P.deleteItem(2)
T.eq(d.which, "DELETE_ITEM", "a lesser item asks only Yes or No")
T.check(not d:GetEditBox():IsShown(), "with no box")
T.eq(text(d), "", "nothing typed")
P.cancel(d)
d = P.show("DELETE_GOOD_ITEM_GAMEPAD", "Thunderfury")
T.eq(text(d), "", "the gamepad popup (no box) is left alone")
P.cancel(d)
d = P.show("ADD_FRIEND")
T.eq(text(d), "", "another popup's box is never filled")
P.cancel(d)
noWrites("after other popups")

-- Text already there is kept.
d = P.deleteItem(4)
P.cancel(d)
local box = d:GetEditBox()
local realFind = _G.StaticPopup_FindVisible
_G.StaticPopup_FindVisible = function(which, data)
    local found = realFind(which, data)
    if found then rawset(found:GetEditBox(), "text", "del") end
    return found
end
d = P.deleteItem(4)
T.eq(text(d), "del", "text already in the box is left as it is")
_G.StaticPopup_FindVisible = realFind
P.cancel(d)
T.check(box ~= nil, "the box is the dialog's own")

-- A client with the old editBox key and no GetEditBox.
T.check(ns.Delete.Fill("DELETE_GOOD_ITEM") == false, "nothing to fill with no popup shown")
d = P.deleteItem(4)
rawset(d.EditBox, "text", "")
local getBox = d.GetEditBox
rawset(d, "GetEditBox", nil)
rawset(d, "editBox", d.EditBox)
T.check(ns.Delete.Fill("DELETE_GOOD_ITEM"), "the editBox key works too")
T.eq(d.EditBox:GetText(), "DELETE", "and gets the word")
rawset(d, "GetEditBox", getBox)
rawset(d, "editBox", nil)
P.cancel(d)

-- In combat too (the popup isn't protected).
T.enterCombat()
d = P.deleteItem(4)
T.eq(text(d), "DELETE", "the word is typed in combat")
P.clickYes(d)
T.check(P.deleted[#P.deleted].secure, "and the item goes, securely")
T.leaveCombat()
T.eq(#W.secureCalls, 0, "no protected call from addon code")

-- An error of ours never reaches the game's popup code.
local errors = {}
_G.geterrorhandler = function() return function(e) errors[#errors + 1] = e end end
ns.host.GetDB = function() error("boom") end
d = P.deleteItem(4)
T.check(d and d:IsShown(), "the popup still shows when the helper fails")
T.eq(#errors, 1, "and the error goes to the error handler")
ns.host.GetDB = nil
P.cancel(d)

---------------------------------------------------------------------------
-- The settings page
---------------------------------------------------------------------------
local page = F.settingsPages.QoL
T.check(page ~= nil, "QoL has a settings page")
local toggle
for _, e in ipairs(page.options) do
    if e.key == "deleteWord" then toggle = e end
    if e.tip then T.check(e.tip:find("%.$"), "tip is a sentence: " .. e.tip) end
    if e.type == "text" then T.check(e.text:find("%.$"), "text is a sentence") end
end
T.eq(toggle and toggle.label, "Type DELETE for me", "the helper's switch")
T.check(not toggle.tip:find("{name}", 1, true) and toggle.tip:find(F.NAME, 1, true), "its tip names the addon through ns.NAME")
ns.host:GetDB().deleteWord = false
d = P.deleteItem(4)
T.eq(text(d), "", "switched off, nothing is typed (no reload)")
T.check(not yes(d), "and Yes waits for the player")
P.typed(d, "delete")
T.check(yes(d), "typing it by hand still works")
P.clickYes(d)
ns.host:GetDB().deleteWord = true
d = P.deleteItem(4)
T.eq(text(d), "DELETE", "back on, it types again")
P.cancel(d)
noWrites("at the end")

-- Every helper off: not loaded at login, loads when the settings open.
world(true, { deleteWord = false })
T.eq(F.Modules.state.QoL.status, "ready", "with no helper ticked it waits at login")
T.check(not W.loaded.Fathom_QoL, "not loaded")
T.eq(F.Modules.StatusText("QoL"), "on: no helper is ticked; loads when you open its settings", "the settings say why")
d = P.deleteItem(4)
T.eq(text(d), "", "nothing typed")
P.cancel(d)
F.Modules.LoadReady()
T.eq(F.Modules.state.QoL.status, "loaded", "opening the settings loads it")
T.check(F.settingsPages.QoL ~= nil, "so its page is there to tick a helper")
W.addons.Fathom_QoL.ns.host:GetDB().deleteWord = true
d = P.deleteItem(4)
T.eq(text(d), "DELETE", "ticked again, it works at once")
P.cancel(d)

-- Switched on later from the General page: loads at once.
world(false)
T.eq(F.Modules.SetEnabled("QoL", true), "loaded", "switching it on loads it")
d = P.deleteItem(4)
T.eq(text(d), "DELETE", "and it types the word")
P.cancel(d)

---------------------------------------------------------------------------
-- Mark the reward that sells for the most (roadmap 5.11)
---------------------------------------------------------------------------
-- Items: 101 Outlaw Sabre 1g 20s, 102 Hunting Spear 80s, 103 Leather Cap
-- 30s (3 of them: 90s), 104 Plain Robe 1g 20s (a tie with the sabre).
local SABRE = { id = 101, name = "Outlaw Sabre" }
local SPEAR = { id = 102, name = "Hunting Spear" }
local CAPS = { id = 103, name = "Leather Cap", count = 3 }
local ROBE = { id = 104, name = "Plain Robe" }
local function prices()
    W.prices[101], W.prices[102], W.prices[103], W.prices[104], W.prices[105] = 12000, 8000, 3000, 12000, 0
end
local function marked(b)
    local c = b and ns.Coin.CoinOf(b)
    return c ~= nil and c:IsShown()
end
-- The game buttons' marks as a string: "1,3" = choices 1 and 3 marked.
local function marks()
    local out = {}
    for i, b in pairs(Q.choiceButtons()) do if marked(b) then out[#out + 1] = i end end
    table.sort(out)
    return table.concat(out, ",")
end
local function duiMarks()
    local out = {}
    for i, b in pairs(Q.duiChoices()) do if marked(b) then out[#out + 1] = i end end
    table.sort(out)
    return table.concat(out, ",")
end
local function anyCoinShown()
    for _, b in ipairs(Q.rewardsFrame.RewardButtons) do if marked(b) then return true end end
    return false
end
local function said(n)
    local count = 0
    for _, line in ipairs(W.printed) do if line:find("for the most", 1, true) then count = count + 1 end end
    T.eq(count, n, "said in chat " .. n .. " time(s)")
end
local function noQuestWrites(label)
    T.eq(T.fieldsWritten(Q.frames, Q.keys, hooked), "", label .. ": no field written on the game's quest frames")
end

-- Off by default: nothing registered, nothing hooked, nothing marked.
world(true)
prices()
T.check(not ns.host:GetDB().sellCoin, "the coin is off by default")
T.check(not ns.host:GetDB().sellChat, "and so is the chat line")
T.eq(F.Modules.byKey.QoL.helpers.sellCoin, false, "the coin is a helper, off by default")
T.eq(F.Modules.byKey.QoL.helpers.sellChat, false, "the chat line too")
T.eq((ns.Coin.Listening()), false, "no quest events while both are off")
T.check(not hooked[_G].QuestInfo_Display, "the quest frame isn't hooked")
Q.complete({ SABRE, SPEAR })
T.check(not anyCoinShown(), "helper off: nothing marked")
said(0)
Q.finish()

-- Switched on: marks the choice worth the most.
world(true, { sellCoin = true })
prices()
T.eq((ns.Coin.Listening()), true, "switched on, it listens for the turn-in page")
T.check(hooked[_G].QuestInfo_Display and hooked[_G].QuestInfo_ShowRewards, "secure hooks on QuestInfo_Display and QuestInfo_ShowRewards")
T.eq(hookCount[_G].QuestInfo_Display, 1, "hooked once")
Q.complete({ SPEAR, SABRE, CAPS }, { rewards = 2 })
T.eq(marks(), "2", "the sabre (1g 20s) is marked, not the spear (80s) or three caps (90s)")
local coin = ns.Coin.CoinOf(Q.choiceButtons()[2])
T.eq(coin.tex:GetAtlas(), "coin-gold", "with the game's gold coin")
T.check(coin:GetParent() == Q.choiceButtons()[2], "a frame of Fathom's on the button")
T.eq((select(2, coin:GetPoint(1))), Q.choiceButtons()[2].Icon, "at the button's icon")
T.eq((select(3, coin:GetPoint(1))), "TOPLEFT", "on its top-left corner, clear of the count at the bottom right")
for _, b in ipairs(Q.rewardsFrame.RewardButtons) do
    if b.type == "reward" then T.check(not marked(b), "a fixed reward is never marked") end
end
said(0)
noQuestWrites("after marking")
Q.finish()
T.check(not anyCoinShown(), "QUEST_FINISHED clears the mark")

-- The event before the game's layout works the same.
Q.complete({ SABRE, SPEAR }, { eventFirst = true })
T.eq(marks(), "1", "marked when the event comes before the game draws the page")
-- A new page replaces the marks.
Q.complete({ SPEAR, CAPS })
T.eq(marks(), "2", "count multiplies: three caps (90s) beat one spear (80s)")
Q.complete({ SABRE, SPEAR, ROBE })
T.eq(marks(), "1,3", "a tie marks both")
Q.itemUpdate()
T.eq(marks(), "1,3", "still marked after the game lays the rewards out again")

-- Nothing to mark.
Q.complete({ SABRE })
T.check(not anyCoinShown(), "one reward: nothing to choose, no mark")
Q.complete({})
T.check(not anyCoinShown(), "no reward: no mark")
Q.complete({ { id = 105, name = "Worthless" }, { id = 105, name = "Worthless" } })
T.check(not anyCoinShown(), "every choice worth nothing: no mark")
Q.complete({ SABRE, { id = 200, name = "Some Currency", currency = true } })
T.eq(marks(), "1", "a currency choice sells for nothing and doesn't stop the mark")

-- An item not in the cache yet: no mark until its data arrives.
W.uncached[102] = true
Q.complete({ SABRE, SPEAR })
T.check(not anyCoinShown(), "unsure while an item's data is missing: no mark")
T.eq(select(2, ns.Coin.Listening()), true, "it waits for GET_ITEM_INFO_RECEIVED")
Q.received(102)
T.eq(marks(), "1", "marked once the data arrives")
T.eq(select(2, ns.Coin.Listening()), false, "and stops waiting")
-- Bounded: it gives up after a few events.
W.uncached[102] = true
Q.complete({ SABRE, SPEAR })
for _ = 1, ns.Coin.MAX_TRIES do T.fire("GET_ITEM_INFO_RECEIVED", 999, true) end
T.eq(select(2, ns.Coin.Listening()), false, "gives up after MAX_TRIES item events")
T.check(not anyCoinShown(), "still no mark")
W.uncached[102] = nil
-- No link yet for a choice: unsure, no mark.
Q.complete({ SABRE, { id = 102, name = "Hunting Spear", noLink = true } })
T.check(not anyCoinShown(), "a choice with no link yet: no mark")
-- Closed while waiting: stops waiting.
W.uncached[102] = true
Q.complete({ SABRE, SPEAR })
Q.finish()
T.eq(select(2, ns.Coin.Listening()), false, "the page closing stops the wait")
W.uncached[102] = nil

-- The quest log reuses the buttons: never marked there.
Q.complete({ SABRE, SPEAR })
Q.questLog({ SABRE, SPEAR })
T.check(not anyCoinShown(), "the quest log's buttons get no coin")
Q.finish()

-- In combat too.
T.enterCombat()
Q.complete({ SPEAR, SABRE })
T.eq(marks(), "2", "marked in combat")
Q.finish()
T.leaveCombat()
T.eq(#W.secureCalls, 0, "no protected call from addon code")
noQuestWrites("at the end")

-- Switched off from the page: stops at once.
Q.complete({ SPEAR, SABRE })
ns.host:GetDB().sellCoin = false
ns.Coin.Listen()
T.check(not anyCoinShown(), "unticked, the mark goes")
T.eq((ns.Coin.Listening()), false, "and the events are unregistered")
Q.complete({ SPEAR, SABRE })
T.check(not anyCoinShown(), "and nothing is marked")

-- The chat line: once per page.
world(true, { sellChat = true })
prices()
Q.complete({ SPEAR, SABRE })
said(1)
T.check(T.said("Outlaw Sabre") and T.said("1g 20s"), "it names the sabre and its price")
T.check(not anyCoinShown(), "the chat line alone puts no coin on")
Q.itemUpdate()
T.fire("QUEST_COMPLETE")
said(2)
Q.received(101)
said(2)
Q.complete({ SABRE, ROBE })
said(3)
T.check(T.said("Outlaw Sabre") and T.said("Plain Robe") and T.said("tie for the most (1g 20s for each choice)"), "a tie names both")
Q.complete({ SABRE })
said(3)
Q.complete({ { id = 105, name = "Worthless" }, { id = 105, name = "Worthless" } })
said(3)
Q.complete({ SPEAR, SABRE })
ns.Coin.Update()
ns.Coin.Update()
said(4)
W.uncached[102] = true
Q.complete({ SABRE, SPEAR })
said(4)
Q.received(102)
said(5)
T.check(not T.said("|cffff8000Fathom|r: |cff1eff00|Hitem:102"), "the spear isn't named")
_G.GetMoneyString = function(c) return "MONEY" .. c end
Q.complete({ SABRE, SPEAR })
T.check(T.said("(MONEY12000)"), "the game's money format when it has one")
_G.GetMoneyString = nil
Q.finish()

-- DialogueUI's window.
world(true, { sellCoin = true }, true)
prices()
Q.complete({ SPEAR, SABRE, CAPS }, { rewards = 1 })
T.eq(duiMarks(), "2", "DialogueUI's sabre button is marked")
T.eq(marks(), "2", "and the game's")
local duiCoin = ns.Coin.CoinOf(Q.duiChoices()[2])
T.eq((select(3, duiCoin:GetPoint(1))), "TOPRIGHT", "at the icon's top right, clear of its upgrade arrow")
for _, b in ipairs(Q.dui.itemButtonPool.active) do
    if b.type == "reward" then T.check(not marked(b), "its fixed reward isn't marked") end
end
-- The pool reuses buttons: the old coin goes.
local was = Q.duiChoices()[2]
Q.complete({ SABRE, SPEAR })
T.check(Q.dui.itemButtonPool.made <= 4, "the pool reused its buttons")
T.eq(duiMarks(), "1", "the new page marks only its best")
if Q.duiChoices()[1] ~= was then T.check(not marked(was), "the reused button lost its old coin") end
local reused = 0
for _, b in ipairs(Q.dui.itemButtonPool.active) do if marked(b) then reused = reused + 1 end end
T.eq(reused, 1, "exactly one coin on DialogueUI's buttons")
Q.dui:Hide()
T.eq(duiMarks(), "", "hidden with DialogueUI's window")
Q.complete({ SPEAR, SABRE })
Q.finish()
T.eq(duiMarks(), "", "QUEST_FINISHED clears DialogueUI's coins")

-- DialogueUI loads after QoL: hooked on its ADDON_LOADED.
world(true, { sellCoin = true })
prices()
Q.installDUI()
T.fire("ADDON_LOADED", "DialogueUI")
Q.complete({ SPEAR, SABRE })
T.eq(duiMarks(), "2", "DialogueUI loaded later is marked too")
-- A DialogueUI without the expected pool: no error, the game's frame still marked.
world(true, { sellCoin = true, sellChat = true }, true)
prices()
local errs = {}
_G.geterrorhandler = function() return function(e) errs[#errs + 1] = e end end
Q.dui.itemButtonPool = nil
Q.dui.FormatRewards = function() end
Q.complete({ SPEAR, SABRE })
T.eq(#errs, 0, "no error with a DialogueUI that has no pool")
T.eq(marks(), "2", "the game's frame is still marked")
said(1)
-- No DialogueUI at all: no error.
world(true, { sellCoin = true })
prices()
T.check(_G.DUIQuestFrame == nil, "no DialogueUI")
Q.complete({ SPEAR, SABRE })
T.eq(marks(), "2", "marks without DialogueUI")

-- Review fixes.
-- A chained quest: the next page comes with no QUEST_FINISHED.
for _, event in ipairs({ "QUEST_DETAIL", "QUEST_PROGRESS", "QUEST_GREETING", "GOSSIP_SHOW" }) do
    world(true, { sellCoin = true, sellChat = true }, true)
    prices()
    Q.complete({ SPEAR, SABRE })
    T.eq(duiMarks(), "2", event .. ": the reward page is marked")
    Q.nextPage(event, { SABRE, SPEAR })
    T.eq(duiMarks(), "", event .. " with no finish: DialogueUI's new page keeps no old mark")
    T.check(not anyCoinShown(), event .. ": nor the game's")
    Q.dui:FormatRewards()
    T.eq(duiMarks(), "", event .. ": a later re-format marks nothing either")
    said(1)
end

-- A link that turns up only with QUEST_ITEM_UPDATE (no item event left).
world(true, { sellCoin = true })
prices()
local late = { id = 102, name = "Hunting Spear", noLink = true }
Q.complete({ SABRE, late })
T.check(not anyCoinShown(), "no link yet: no mark")
late.noLink = nil
Q.itemUpdate()
T.eq(marks(), "1", "QUEST_ITEM_UPDATE works it out again and marks")
-- Bounded: re-layouts count with the item events.
late.noLink = true
Q.complete({ SABRE, late })
for _ = 1, ns.Coin.MAX_TRIES do Q.itemUpdate() end
late.noLink = nil
Q.itemUpdate()
T.check(not anyCoinShown(), "after MAX_TRIES it stops working it out")
Q.finish()
-- The same for the chat line alone (no hooks).
world(true, { deleteWord = false, sellChat = true })
prices()
late.noLink = true
Q.complete({ SABRE, late })
said(0)
late.noLink = nil
T.fire("QUEST_ITEM_UPDATE")
said(1)

-- Stacks in the chat line.
Q.complete({ SPEAR, CAPS })
T.check(T.said("[Leather Cap]|h|r x3 sells for the most (90s)"), "a stack says how many")
Q.complete({ { id = 103, name = "Leather Cap", count = 4 }, SABRE })
T.check(T.said("[Leather Cap]|h|r x4, |cff1eff00|Hitem:101::::::::60:::::|h[Outlaw Sabre]|h|r tie for the most (1g 20s for each choice)"),
    "a tie with a stack: each named, its stack size kept")

-- Secret answers: no mark, no line, no error.
world(true, { sellCoin = true, sellChat = true })
prices()
for _, which in ipairs({ "num", "link", "count" }) do
    Q.secret[which] = true
    Q.complete({ SPEAR, SABRE })
    T.check(not anyCoinShown(), "a secret " .. which .. ": no mark")
    said(0)
    Q.secret[which] = nil
    Q.finish()
end
local realInfo = C_Item.GetItemInfo
C_Item.GetItemInfo = function(link)
    local r = { realInfo(link) }
    r[11] = T.Secret.new(r[11])
    return unpack(r, 1, 12)
end
Q.complete({ SPEAR, SABRE })
T.check(not anyCoinShown(), "a secret price: no mark")
said(0)
C_Item.GetItemInfo = realInfo
Q.finish()

-- DialogueUI loaded before QoL, its window made after: no ADDON_LOADED
-- comes, so QUEST_COMPLETE looks for it.
world(true, { sellCoin = true })
prices()
W.loaded.DialogueUI = true -- (loaded, but its window isn't made yet)
ns.Coin.Listen()
T.eq(select(3, ns.Coin.Listening()), false, "DialogueUI already loaded: ADDON_LOADED isn't kept registered")
Q.installDUI()
Q.complete({ SPEAR, SABRE })
T.eq(duiMarks(), "2", "found on QUEST_COMPLETE and marked")
-- Hidden and shown again on the same page: the coin comes back.
Q.dui:Hide()
T.eq(duiMarks(), "", "hidden with the window")
Q.dui:Show()
T.eq(duiMarks(), "2", "shown again, marked again")
world(true, { sellCoin = true }, true)
T.eq(select(3, ns.Coin.Listening()), false, "hooked at load: no ADDON_LOADED")
world(true, { sellCoin = true })
T.eq(select(3, ns.Coin.Listening()), true, "no DialogueUI yet: waits for its ADDON_LOADED")

-- Every helper off: still not loaded at login.
world(true, { deleteWord = false, sellCoin = false, sellChat = false })
T.eq(F.Modules.state.QoL.status, "ready", "with all three helpers off it waits at login")
T.check(not W.loaded.Fathom_QoL, "not loaded")
T.check(not hooked[_G] or not hooked[_G].QuestInfo_Display, "nothing hooked")
world(true, { deleteWord = false, sellChat = true })
T.eq(F.Modules.state.QoL.status, "loaded", "the chat line alone loads it")
world(true, { deleteWord = false, sellCoin = true })
T.eq(F.Modules.state.QoL.status, "loaded", "the coin alone loads it")
-- The settings page's switches.
local coinToggle, chatToggle
for _, e in ipairs(F.settingsPages.QoL.options) do
    if e.key == "sellCoin" then coinToggle = e end
    if e.key == "sellChat" then chatToggle = e end
end
T.eq(coinToggle and coinToggle.label, "Mark the reward that sells for the most", "the coin's switch")
T.check(chatToggle and chatToggle.tip:find(F.NAME, 1, true), "the chat line's switch, its tip naming the addon")
prices()
ns.host:GetDB().sellCoin = false
F.settingsPages.QoL.onChange(ns.host, "sellCoin", false)
T.eq((ns.Coin.Listening()), false, "unticked on the page: events off")
ns.host:GetDB().sellCoin = true
F.settingsPages.QoL.onChange(ns.host, "sellCoin", true)
Q.complete({ SPEAR, SABRE })
T.eq(marks(), "2", "ticked again on the page: marks at once (no reload)")

T.done("qol")
