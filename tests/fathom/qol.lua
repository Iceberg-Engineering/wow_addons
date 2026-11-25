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
local W, F, P, ns, hooked, hookCount

-- A fresh world. on: QoL switched on; sv: the saved QoL settings.
local function world(on, qol)
    T.reset()
    T.settingsStub()
    T.installTooltip()
    hooked, hookCount = T.trackHooks()
    W = T.world
    P = T.installStaticPopup()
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

T.done("qol")
