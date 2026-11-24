-- Keybind mode (roadmap 2.8).
local T = dofile("tests/lib/wow.lua")
_G.GameTooltip = T.newObject("GameTooltip", "GameTooltip")
T.world.bindings.ACTIONBUTTON1 = { "1" }
T.addon("Fathom_ActionBars")
local F = T.loadAddon("Fathom", { modulesOn = true })
T.login()
local ns = T.world.addons.Fathom_ActionBars.ns
local K = ns.Keybind
local b1, b2 = ns.bars.bar1.buttons[1], ns.bars.bar1.buttons[2]

-- Starting: the dialog shows and empty buttons show so they can get keys.
T.check(K.Start(), "keybind mode on")
T.check(ns.bindGrid, "empty buttons shown")
T.eq(b2.frame.alpha, 1, "an empty button is visible")
-- Pointing at a button puts the binder over it.
b2.frame.scripts.OnEnter(b2.frame)
local binder
for _, f in ipairs(T.frames) do if f.scripts.OnKeyDown then binder = f end end
T.check(binder and binder:IsShown(), "binder over the button")
-- A key binds to the button's game binding, with modifiers.
T.world.mods.shift = true
binder.scripts.OnKeyDown(binder, "LSHIFT")
T.eq(T.world.bindings.ACTIONBUTTON2, nil, "a modifier on its own binds nothing")
binder.scripts.OnKeyDown(binder, "Q")
T.eq(T.world.bindings.ACTIONBUTTON2[1], "SHIFT-Q", "Shift+Q bound to button 2")
T.check(T.world.savedBindings > 0, "bindings saved")
T.eq(T.world.savedSet, 2, "to the binding set in use")
local saves = T.world.savedBindings
binder.scripts.OnKeyDown(binder, "Q")
T.eq(T.world.savedBindings, saves, "a held key that repeats binds once")
binder.scripts.OnKeyUp(binder, "Q")
T.world.mods.shift = false
T.fire("UPDATE_BINDINGS")
T.eq(T.world.overrideBindings["SHIFT-Q"].click, b2.frame:GetName(), "and Fathom's button answers it")
-- The wheel and extra mouse buttons; plain left and right clicks stay clicks.
binder.scripts.OnMouseWheel(binder, 1)
T.eq(T.world.bindings.ACTIONBUTTON2[2], "MOUSEWHEELUP", "wheel up")
binder.scripts.OnClick(binder, "Button4")
T.eq(T.world.bindings.ACTIONBUTTON2[3], "BUTTON4", "mouse button 4")
binder.scripts.OnClick(binder, "LeftButton")
T.eq(#T.world.bindings.ACTIONBUTTON2, 3, "left click binds nothing")
binder.scripts.OnClick(binder, "Button7")
T.eq(T.world.bindings.ACTIONBUTTON2[4], "BUTTON7", "side buttons of bigger mice")
binder.scripts.OnClick(binder, "MiddleButton")
T.eq(T.world.bindings.ACTIONBUTTON2[5], "BUTTON3", "middle button")
binder.scripts.OnMouseWheel(binder, -1)
T.eq(T.world.bindings.ACTIONBUTTON2[6], "MOUSEWHEELDOWN", "wheel down")
for _ = 4, 6 do table.remove(T.world.bindings.ACTIONBUTTON2) end
-- Every modifier, in the game's order.
T.world.mods = { alt = true, ctrl = true, shift = true, meta = true }
T.eq(K.KeyName("Q"), "ALT-CTRL-SHIFT-META-Q", "Alt, Ctrl, Shift and Cmd")
T.world.mods = {}
-- The screenshot key keeps taking screenshots.
T.world.bindings.SCREENSHOT = { "PRINTSCREEN" }
binder.scripts.OnKeyDown(binder, "PRINTSCREEN")
T.eq(T.world.bindings.SCREENSHOT[1], "PRINTSCREEN", "the screenshot key isn't taken")
T.eq(T.world.screenshots, 1, "it takes a screenshot instead")
-- A key used elsewhere moves here.
binder.scripts.OnKeyDown(binder, "1")
T.eq(#T.world.bindings.ACTIONBUTTON1, 0, "key 1 left button 1")
T.eq(T.world.bindings.ACTIONBUTTON2[4], "1", "and went to button 2")
T.check(T.world.printed[#T.world.printed]:find("It was used for ACTIONBUTTON1.", 1, true), "and says what it was used for")
T.check(T.world.printed[#T.world.printed - 0]:find("1 now presses Action bar 1 button 2.", 1, true), "in words")
-- A screenshot key with a modifier is spared too.
T.world.bindings.SCREENSHOT = { "CTRL-P" }
T.world.mods.ctrl = true
binder.scripts.OnKeyDown(binder, "P")
T.world.mods.ctrl = false
T.eq(T.world.bindings.SCREENSHOT[1], "CTRL-P", "Ctrl+P screenshot key isn't taken")
T.eq(T.world.screenshots, 2, "it takes a screenshot")
-- A key the button already has doesn't say it was used for the button itself.
binder.scripts.OnKeyUp(binder, "1")
binder.scripts.OnKeyDown(binder, "1")
T.check(not T.world.printed[#T.world.printed]:find("It was used for", 1, true), "no 'used for' about itself")
binder.scripts.OnKeyUp(binder, "1")
-- A key the game refuses: nothing saved, and it says so.
T.world.bindFails = true
local before = T.world.savedBindings
binder.scripts.OnKeyDown(binder, "K")
T.world.bindFails = nil
T.eq(T.world.savedBindings, before, "a refused key saves nothing")
T.check(T.world.printed[#T.world.printed]:find("Couldn't bind", 1, true), "and says it couldn't bind")
saves = T.world.savedBindings
-- Escape over a button ends the mode and leaves the button's keys.
local keys = #T.world.bindings.ACTIONBUTTON2
T.check(keys > 0, "button 2 has keys")
binder.scripts.OnKeyDown(binder, "ESCAPE")
T.check(not K.on, "Escape over a button ends keybind mode")
T.check(not binder:IsShown(), "the binder goes")
T.check(not _G.FathomKeybindDialog:IsShown(), "and the dialog")
T.eq(#T.world.bindings.ACTIONBUTTON2, keys, "Escape leaves the button's keys")
T.eq(T.world.savedBindings, saves, "and saves nothing")
binder.scripts.OnKeyUp(binder, "ESCAPE")
K.Start()
b2.frame.scripts.OnEnter(b2.frame)
-- Right-click in combat does nothing (bindings can't change in it).
T.world.combat = true
local lines = #T.world.printed
binder.scripts.OnClick(binder, "RightButton")
T.world.combat = false
T.eq(#T.world.bindings.ACTIONBUTTON2, keys, "right-click in combat clears nothing")
T.eq(T.world.savedBindings, saves, "and saves nothing")
T.eq(#T.world.printed, lines, "and says nothing")
-- Right-click clears the button's keys, saves, and says so.
binder.scripts.OnClick(binder, "RightButton")
T.eq(#T.world.bindings.ACTIONBUTTON2, 0, "right-click clears")
T.eq(T.world.savedBindings, saves + 1, "and saves")
T.check(T.world.printed[#T.world.printed]:find("Keys cleared from Action bar 1 button 2.", 1, true), "in words")
T.check(K.on and binder:IsShown(), "and the mode stays on")
-- A second right-click finds no keys: nothing saved, and it says so.
binder.scripts.OnClick(binder, "RightButton")
T.eq(T.world.savedBindings, saves + 1, "nothing to clear saves nothing")
T.check(T.world.printed[#T.world.printed]:find("Action bar 1 button 2 has no keys to clear.", 1, true), "and says so")
-- Leaving the button hides the binder; keys then do nothing.
binder.scripts.OnLeave(binder)
T.check(not binder:IsShown(), "binder gone off the button")
binder.scripts.OnKeyDown(binder, "E")
T.eq(#T.world.bindings.ACTIONBUTTON2, 0, "no button, no binding")
-- Pet and stance buttons bind to their own commands.
local p1 = ns.bars.pet.buttons[1]
p1.frame.scripts.OnEnter(p1.frame)
binder.scripts.OnKeyDown(binder, "F1")
T.eq(T.world.bindings.BONUSACTIONBUTTON1[1], "F1", "pet button binding")

-- Combat ends the mode, and it can't start in combat.
T.enterCombat()
T.check(not K.on, "combat ends keybind mode")
T.check(not ns.bindGrid, "empty buttons hidden again")
T.check(not K.Start(), "can't start in combat")
T.check(not K.Bind(b1, "Z") and not K.Clear(b1), "nor bind or clear")
T.eq(#T.world.secureCalls, 0, "no bindings changed in combat")
T.leaveCombat()
K.Start()
local dialog = _G.FathomKeybindDialog
T.check(dialog:IsShown(), "the dialog shows")
-- The dialog is tall enough for its wrapped text and the Done button.
T.check(dialog.text:GetText():find("Right-click a button to clear its keys.", 1, true), "the dialog says right-click clears")
T.check(dialog.text:GetText():find("Press Escape or Done to end keybind mode.", 1, true), "and Escape ends the mode")
T.check(dialog:GetHeight() >= 10 + dialog.text:GetStringHeight() + 8 + dialog.done:GetHeight() + 10, "the dialog fits its text")
T.check(dialog.text:GetStringHeight() > 14, "the text wraps over more than one line")
K.Toggle()
T.check(not K.on, "toggle stops it")
T.check(not dialog:IsShown(), "and the dialog goes")
-- After the mode, pointing at a button puts nothing over it.
b1.frame.scripts.OnEnter(b1.frame)
T.check(not binder:IsShown(), "no binder once the mode is off")
-- Escape closes it like any window.
K.Start()
T.check(#UISpecialFrames > 0 and UISpecialFrames[#UISpecialFrames] == "FathomKeybindDialog", "Escape closes the dialog")
dialog:Hide()
T.check(not K.on, "closing the dialog ends the mode")
-- Starting again doesn't hook buttons twice.
local enters = 0
local real = GameTooltip.SetOwner
GameTooltip.SetOwner = function(...) enters = enters + 1 return real(...) end
K.Start(); K.Stop(); K.Start()
b1.frame.scripts.OnEnter(b1.frame)
T.eq(enters, 1, "one binder per pointing")
GameTooltip.SetOwner = real
K.Stop()

-- The settings page has the button.
local found
for _, e in ipairs(F.settingsPages.ActionBars.options) do
    if e.type == "button" and e.label == "Keybind mode" then found = e end
end
T.check(found, "keybind mode button in settings")
found.onClick()
T.check(K.on, "and it starts the mode")
K.Stop()
T.done("keybind")
