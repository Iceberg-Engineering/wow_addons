-- Action bars (roadmap 2.5).
local T = dofile("tests/lib/wow.lua")
_G.GameTooltip = T.newObject("GameTooltip", "GameTooltip")
_G.MainActionBar = T.newObject("Frame", "MainActionBar", UIParent)
_G.MultiBarBottomLeft = T.newObject("Frame", "MultiBarBottomLeft", UIParent)
_G.MultiBar5 = T.newObject("Frame", "MultiBar5", UIParent)
for i = 1, 12 do
    local b = T.newObject("CheckButton", "ActionButton" .. i, _G.MainActionBar)
    b:RegisterEvent("ACTIONBAR_SLOT_CHANGED")
    T.newObject("CheckButton", "MultiBar5Button" .. i, _G.MultiBar5)
end
T.world.actions[1] = { texture = 136207, text = "Pain" }
T.world.actions[3] = { texture = 135940, count = 4, consumable = true }
T.world.actions[61] = { texture = 136224 }
T.world.bindings.ACTIONBUTTON1 = { "1" }
T.world.bindings.ACTIONBUTTON2 = { "SHIFT-MOUSEWHEELUP", "2" }
T.world.bindings.MULTIACTIONBAR1BUTTON1 = { "CTRL-1" }
T.addon("Fettle_ActionBars")
local F = T.loadAddon("Fettle", { modulesOn = true })
T.login()
T.eq(F.Modules.state.ActionBars.status, "loaded", "module loaded")
local ns = T.world.addons.Fettle_ActionBars.ns
local bar1, bar2, bar6 = ns.bars.bar1, ns.bars.bar2, ns.bars.bar6
T.check(F.Modules.byKey.ActionBars.optIn ~= nil, "opt-in: replacing the bars is the player's choice")

-- Buttons: secure action buttons on the right slots.
local b1 = bar1.buttons[1].frame
T.eq(b1.template, "SecureActionButtonTemplate", "secure action button")
T.eq(b1:GetAttribute("type"), "action", "type action")
T.eq(b1:GetAttribute("action"), 1, "bar 1 starts at slot 1")
T.eq(bar2.buttons[1].frame:GetAttribute("action"), 61, "bar 2 is slots 61 to 72")
T.eq(ns.bars.bar3.buttons[12].frame:GetAttribute("action"), 60, "bar 3 is slots 49 to 60")
T.eq(ns.bars.bar4.buttons[1].frame:GetAttribute("action"), 25, "bar 4 is slots 25 to 36")
T.eq(ns.bars.bar5.buttons[1].frame:GetAttribute("action"), 37, "bar 5 is slots 37 to 48")
T.eq(ns.bars.bar8.buttons[1].frame:GetAttribute("action"), 169, "bar 8 is slots 169 to 180")

-- Paging: bar 1 has a page driver and a secure snippet; the others don't.
T.check(bar1.header.stateDrivers.page:find("[bonusbar:1] 7", 1, true), "bar 1 pages with stance and form")
T.check(bar1.header.stateDrivers.page:find("[possessbar] possess", 1, true), "and possess")
T.check(bar1.header:GetAttribute("_onstate-page"):find("ChildUpdate", 1, true), "the page snippet updates the buttons")
T.check(b1:GetAttribute("_childupdate-page"):find("CallMethod", 1, true), "buttons redraw after a page change")
T.eq(bar2.header.stateDrivers.page, nil, "bar 2 doesn't page")
T.check(bar1.header.stateDrivers.visibility:find("[vehicleui] hide", 1, true), "hidden while the game's vehicle bar shows")
T.check(bar1.header.stateDrivers.visibility:find("[petbattle] hide", 1, true), "and in pet battles")
-- The snippet's page arithmetic, run as plain Lua.
b1:SetAttribute("action", (3 - 1) * 12 + b1:GetAttribute("index"))
b1.Refresh()
T.eq(bar1.buttons[1].slot, 25, "page 3: button 1 shows slot 25")
b1:SetAttribute("action", 1)
b1.Refresh()

-- Display: icon, count for consumables, macro name, hotkey, empty buttons.
T.eq(b1.icon.texture, 136207, "icon")
T.eq(b1.macro.text, "Pain", "macro name")
T.eq(b1.hotkey.text, "1", "hotkey")
T.eq(bar1.buttons[2].frame.hotkey.text, "SWU", "short key names")
T.eq(bar1.buttons[3].frame.count.text, 4, "item count")
T.eq(b1.alpha, 1, "button with an action shows")
T.eq(bar1.buttons[4].frame.alpha, 0, "empty button see-through")
T.fire("ACTIONBAR_SHOWGRID")
T.eq(bar1.buttons[4].frame.alpha, 1, "shown while dragging")
T.fire("ACTIONBAR_HIDEGRID")
T.eq(bar1.buttons[4].frame.alpha, 0, "and see-through again")
-- A slot changing updates just that button.
T.world.actions[4] = { texture = 1 }
T.fire("ACTIONBAR_SLOT_CHANGED", 4)
T.eq(bar1.buttons[4].frame.alpha, 1, "new action shows")
T.eq(bar1.buttons[4].frame.icon.texture, 1, "with its icon")
T.world.actions[1].current = true
T.fire("ACTIONBAR_UPDATE_STATE")
T.check(b1.checked, "current action checked")
-- Cooldowns: readable times drawn, secret ones left alone.
T.world.actions[1].cooldown = { 50, 8 }
T.fire("ACTIONBAR_UPDATE_COOLDOWN")
T.eq(b1.cooldown.cooldown[2], 8, "cooldown drawn")
local Secret = dofile("tests/lib/secret.lua")
T.world.actions[1].cooldown = { Secret.new(60), Secret.new(8) }
T.fire("ACTIONBAR_UPDATE_COOLDOWN")
T.eq(b1.cooldown.cooldown[1], 50, "secret cooldown times never reach the widget")
T.check(not b1.cooldown.secretAspects.Cooldown, "no secret given to the cooldown")

-- Key bindings: the game's bindings click Fettle's buttons.
T.eq(T.world.overrideBindings["1"].click, b1:GetName(), "key 1 clicks Fettle's button 1")
T.eq(T.world.overrideBindings["2"].click, bar1.buttons[2].frame:GetName(), "every key of a binding")
T.eq(T.world.overrideBindings["CTRL-1"].click, bar2.buttons[1].frame:GetName(), "bar 2's bindings too")
T.world.bindings.ACTIONBUTTON5 = { "5" }
T.fire("UPDATE_BINDINGS")
T.eq(T.world.overrideBindings["5"].click, bar1.buttons[5].frame:GetName(), "new binding picked up")
T.eq(bar1.buttons[5].frame.hotkey.text, "5", "and shown")
-- Clicks follow "cast on key down".
local clicks
b1.RegisterForClicks = function(_, ...) clicks = table.concat({ ... }, ",") end
T.world.cvars.ActionButtonUseKeyDown = "1"
T.fire("CVAR_UPDATE")
T.eq(clicks, "AnyDown", "cast on key down: clicks on down")
T.world.cvars.ActionButtonUseKeyDown = "0"
T.fire("CVAR_UPDATE")
T.eq(clicks, "AnyUp", "otherwise on release")
b1.RegisterForClicks = nil

-- Dragging: out of combat only.
b1.scripts.OnDragStart(b1)
T.eq(T.world.picked[1], "pickup:1", "pick up out of combat")
T.enterCombat()
b1.scripts.OnReceiveDrag(b1)
T.eq(#T.world.picked, 1, "nothing placed in combat")
T.leaveCombat()
T.world.cvars.lockActionBars = "1"
b1.scripts.OnDragStart(b1)
T.eq(#T.world.picked, 1, "locked bars need the pick-up modifier")
T.world.cvars.lockActionBars = nil

-- The game's bars: hidden for bars 1 to 5 by default, 6 to 8 kept.
T.check(_G.MainActionBar.parent ~= UIParent, "game main bar hidden")
T.check(not _G.ActionButton1:IsEventRegistered("ACTIONBAR_SLOT_CHANGED"), "its buttons stop listening")
T.eq(_G.ActionButton1:GetAttribute("statehidden"), true, "and are marked hidden")
T.check(_G.MultiBarBottomLeft.parent ~= UIParent, "game bar 2 hidden")
T.check(_G.MultiBar5.parent == UIParent, "game bar 6 kept by default")
T.check(not bar6.on, "Fettle's bar 6 off by default")
T.eq(T.world.overrideBindings["MULTIBAR5"], nil, "no bindings taken for a bar that's off")

-- The four-way choice.
local db = ns.host:GetDB()
T.eq(ns.Which("bar1"), "fettle", "bar 1: Fettle's")
T.eq(ns.Which("bar6"), "game", "bar 6: the game's")
ns.SetWhich("bar6", "both")
T.check(bar6.on and db.bar6.enabled and not db.bar6.hideGame, "both: Fettle's on, the game's kept")
T.check(bar6.header.stateDrivers.visibility ~= nil, "visibility driver on")
ns.SetWhich("bar6", "none")
T.check(not bar6.on and _G.MultiBar5.parent ~= UIParent, "neither: both gone")
T.eq(bar6.header.stateDrivers.visibility, nil, "visibility driver off")
local printed
local realPrint = ns.host.Print
ns.host.Print = function(_, msg) printed = msg end
ns.SetWhich("bar6", "game")
T.check(printed and printed:find("/reload", 1, true), "asking a hidden game bar back: reload note")
T.eq(ns.Which("bar6"), "game", "reads back")
ns.host.Print = realPrint
-- Fettle's bar 2 off: its key bindings go back to the game.
ns.SetWhich("bar2", "game")
T.eq(T.world.overrideBindings["CTRL-1"], nil, "bar 2 off: its keys are the game's again")
ns.SetWhich("bar2", "fettle")
T.eq(T.world.overrideBindings["CTRL-1"].click, bar2.buttons[1].frame:GetName(), "and Fettle's when on")

-- Layout: grid from the settings; fewer buttons hide the rest and drop
-- their bindings.
db.bar1.buttons, db.bar1.perRow, db.bar1.size, db.bar1.spacing = 6, 3, 30, 2
ns.Apply()
T.eq(bar1.header.width, 3 * 30 + 2 * 2, "width from buttons per row")
T.eq(bar1.header.height, 2 * 30 + 2, "two rows")
T.check(not bar1.buttons[7].frame:IsShown(), "button 7 hidden")
local p = bar1.buttons[5].frame.points[1]
T.eq(p[4], 32, "column 2")
T.eq(p[5], -32, "row 2")
db.bar1.buttons = 4
ns.Apply()
T.eq(T.world.overrideBindings["5"], nil, "a hidden button's key goes back to the game")
db.bar1.buttons, db.bar1.perRow, db.bar1.size, db.bar1.spacing = 12, 12, 36, 4
ns.Apply()

-- In combat nothing secure changes until it ends.
T.enterCombat()
db.bar1.size = 40
ns.Apply()
T.fire("UPDATE_BINDINGS")
T.eq(#T.world.secureCalls, 0, "no protected calls in combat")
T.eq(b1.width, 36, "layout waits")
T.leaveCombat()
T.eq(b1.width, 40, "and happens after combat")
db.bar1.size = 36
ns.Apply()

-- Theme change restyles.
F.Themes.Set("neutral")
T.eq(b1.bg.color[1], F.Themes.builtin.neutral.surface[1], "button background follows the theme")

-- Settings page: a tab per bar, the four choices on each.
local page = F.settingsPages.ActionBars
T.check(page ~= nil, "settings page")
local tabs, shown = 0, 0
for _, e in ipairs(page.options) do
    if e.type == "tab" then tabs = tabs + 1 end
    if e.label == "Bar shown" then
        shown = shown + 1
        T.eq(#e.choices, 4, "four choices")
    end
end
T.eq(tabs, 8, "a tab per bar")
T.eq(shown, 8, "a choice per bar")

-- Edit Mode movers, at the default places.
T.check(F.EditMode.Position("ActionBars.bar1") == "BOTTOM", "bar 1 movable, at the bottom")
T.check(F.EditMode.Position("ActionBars.bar4") == "RIGHT", "bar 4 on the right")
T.done("actionbars")
