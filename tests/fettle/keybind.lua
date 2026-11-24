-- Keybind mode (roadmap 2.8).
local T = dofile("tests/lib/wow.lua")
_G.GameTooltip = T.newObject("GameTooltip", "GameTooltip")
T.world.bindings.ACTIONBUTTON1 = { "1" }
T.addon("Fettle_ActionBars")
local F = T.loadAddon("Fettle", { modulesOn = true })
T.login()
local ns = T.world.addons.Fettle_ActionBars.ns
local K = ns.Keybind
local b1, b2 = ns.bars.bar1.buttons[1], ns.bars.bar1.buttons[2]

-- Starting: the dialog shows and empty buttons show so they can get keys.
T.check(K.Start(), "keybind mode on")
T.check(ns.grid, "empty buttons shown")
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
T.world.mods.shift = false
T.fire("UPDATE_BINDINGS")
T.eq(T.world.overrideBindings["SHIFT-Q"].click, b2.frame:GetName(), "and Fettle's button answers it")
-- The wheel and extra mouse buttons; plain left and right clicks stay clicks.
binder.scripts.OnMouseWheel(binder, 1)
T.eq(T.world.bindings.ACTIONBUTTON2[2], "MOUSEWHEELUP", "wheel up")
binder.scripts.OnClick(binder, "Button4")
T.eq(T.world.bindings.ACTIONBUTTON2[3], "BUTTON4", "mouse button 4")
binder.scripts.OnClick(binder, "LeftButton")
T.eq(#T.world.bindings.ACTIONBUTTON2, 3, "left click binds nothing")
-- A key used elsewhere moves here.
binder.scripts.OnKeyDown(binder, "1")
T.eq(#T.world.bindings.ACTIONBUTTON1, 0, "key 1 left button 1")
T.eq(T.world.bindings.ACTIONBUTTON2[4], "1", "and went to button 2")
-- Escape clears the button's keys.
binder.scripts.OnKeyDown(binder, "ESCAPE")
T.eq(#T.world.bindings.ACTIONBUTTON2, 0, "Escape clears")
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
T.check(not ns.grid, "empty buttons hidden again")
T.check(not K.Start(), "can't start in combat")
T.eq(#T.world.secureCalls, 0, "no bindings changed in combat")
T.leaveCombat()
K.Start()
K.Toggle()
T.check(not K.on, "toggle stops it")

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
