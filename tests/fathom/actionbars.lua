-- Action bars (roadmap 2.5).
local T = dofile("tests/lib/wow.lua")
-- Every game frame this suite hides is checked against what its code calls
-- on its parent (tests/lib/parents.lua), before each reset and at the end.
T.auditHeld = true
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
-- The hooks ActionBars puts on the game's bars run as Fathom's code (the
-- mock's hooksecurefunc); hookCount says which and how often.
local _, hookCount = T.trackHooks()
T.addon("Fathom_ActionBars")
local F = T.loadAddon("Fathom", { modulesOn = true })
T.login()
T.eq(F.Modules.state.ActionBars.status, "loaded", "module loaded")
local ns = T.world.addons.Fathom_ActionBars.ns
local bar1, bar2, bar6 = ns.bars.bar1, ns.bars.bar2, ns.bars.bar6
T.check(F.Modules.byKey.ActionBars.optIn ~= nil, "opt-in: replacing the bars is the player's choice")

-- Default places (R4.10): the bottom bars clear the game's XP and
-- reputation bars, which stay by default (its two status bars at y 0 and
-- 17 of StatusTrackingBarManager; the game's own main bar starts at 45,
-- MAIN_ACTION_BAR_DEFAULT_OFFSET_Y in the live Blizzard_EditMode), and no
-- two bottom bars overlap at their default sizes, bars 6 to 8 included.
-- (Fathom's data bars are at the top of the screen: databars.lua; the unit,
-- cast, class power and group frames against these: layout.lua.)
do
    local GAME_MAIN_BAR_Y = 45
    local rects = {}
    for _, def in ipairs(ns.BARS) do
        if def.point == "BOTTOM" then
            local s = ns.DEFAULTS[def.key]
            local rows = math.ceil(s.buttons / s.perRow)
            local w = s.perRow * s.size + (s.perRow - 1) * s.spacing
            local h = rows * s.size + (rows - 1) * s.spacing
            rects[#rects + 1] = { key = def.key, l = def.x - w / 2, r = def.x + w / 2, b = def.y, t = def.y + h }
            T.check(def.y >= GAME_MAIN_BAR_Y, def.key .. " starts above the game's status bars")
        end
    end
    T.eq(ns.BARS[1].y, GAME_MAIN_BAR_Y, "bar 1 where the game's main bar is")
    for i = 1, #rects do
        for j = i + 1, #rects do
            local a, c = rects[i], rects[j]
            local apart = a.r <= c.l or c.r <= a.l or a.t <= c.b or c.t <= a.b
            T.check(apart, a.key .. " and " .. c.key .. " don't overlap")
        end
    end
end

-- Buttons: secure action buttons on the right slots.
local b1 = bar1.buttons[1].frame
T.eq(b1.template, "SecureActionButtonTemplate", "secure action button")
T.eq(b1:GetAttribute("type"), "action", "type action")
-- The game's mouseover, self and focus cast settings work on Fathom's buttons.
T.eq(b1:GetAttribute("checkmouseovercast"), true, "mouseover cast honoured")
T.eq(b1:GetAttribute("checkselfcast"), true, "self cast honoured")
T.eq(b1:GetAttribute("checkfocuscast"), true, "focus cast honoured")
T.eq(b1:GetAttribute("action"), 1, "bar 1 starts at slot 1")
T.eq(bar2.buttons[1].frame:GetAttribute("action"), 61, "bar 2 is slots 61 to 72")
T.eq(ns.bars.bar3.buttons[12].frame:GetAttribute("action"), 60, "bar 3 is slots 49 to 60")
T.eq(ns.bars.bar4.buttons[1].frame:GetAttribute("action"), 25, "bar 4 is slots 25 to 36")
T.eq(ns.bars.bar5.buttons[1].frame:GetAttribute("action"), 37, "bar 5 is slots 37 to 48")

-- Paging: bar 1 has a page driver and a secure snippet; the others don't.
T.check(bar1.header.stateDrivers.page:find("[bonusbar:1] 7", 1, true), "bar 1 pages with stance and form")
T.check(bar1.header.stateDrivers.page:find("[possessbar] possess", 1, true), "and possess")
T.check(bar1.header:GetAttribute("_onstate-page"):find("ChildUpdate", 1, true), "the page snippet updates the buttons")
T.check(b1:GetAttribute("_childupdate-page"):find("CallMethod", 1, true), "buttons redraw after a page change")
T.eq(bar2.header.stateDrivers.page, nil, "bar 2 doesn't page")
T.check(bar1.header.stateDrivers.visibility:find("[vehicleui] hide", 1, true), "hidden while the game's vehicle bar shows")
T.check(bar1.header.stateDrivers.visibility:find("[petbattle] hide", 1, true), "and in pet battles")
T.eq(bar1.header.stateDrivers.page, "[overridebar] possess; [vehicleui] possess; [possessbar] possess; [shapeshift] possess; "
    .. "[bonusbar:5] 11; [bar:2] 2; [bar:3] 3; [bar:4] 4; [bar:5] 5; [bar:6] 6; "
    .. "[bonusbar:1] 7; [bonusbar:2] 8; [bonusbar:3] 9; [bonusbar:4] 10; 1", "the whole page driver")
T.eq(bar1.header.stateDrivers.visibility, "[petbattle] hide; [overridebar] hide; [vehicleui] hide; show", "the whole visibility driver")

-- The secure snippets, run as plain Lua with the restricted calls stubbed.
local special = {}
local env = {
    tonumber = tonumber,
    HasVehicleActionBar = function() return special.vehicle end, GetVehicleBarIndex = function() return 16 end,
    HasOverrideActionBar = function() return special.override end, GetOverrideBarIndex = function() return 18 end,
    HasTempShapeshiftActionBar = function() return special.temp end, GetTempShapeshiftBarIndex = function() return 17 end,
    HasBonusActionBar = function() return special.bonus end, GetBonusBarIndex = function() return 8 end,
}
local function onPage(newstate)
    local updates = {}
    env.self = bar1.header
    env.newstate = newstate
    env.control = { ChildUpdate = function(_, what, msg)
        for _, btn in ipairs(bar1.buttons) do
            local f = btn.frame
            local child = setfenv(assert(loadstring(f:GetAttribute("_childupdate-" .. what))),
                { self = f, message = msg, GetActionInfo = GetActionInfo,
                    IsPressHoldReleaseSpell = C_Spell.IsPressHoldReleaseSpell })
            T.secure(child) -- a secure snippet, as in the client
        end
        updates[#updates + 1] = msg
    end }
    T.secure(setfenv(assert(loadstring(bar1.header:GetAttribute("_onstate-page"))), env))
    return bar1.header:GetAttribute("page"), updates
end
local page = onPage("3")
T.eq(page, 3, "page 3")
T.eq(b1:GetAttribute("action"), 25, "page 3: button 1 is slot 25")
T.eq(bar1.buttons[12].frame:GetAttribute("action"), 36, "button 12 is slot 36")
T.eq(bar1.buttons[1].slot, 25, "and the button redrew from the snippet")
-- A page change (it can come in combat) marks a press-and-hold spell on
-- the new slot in the snippet itself.
T.world.holdSpells = { [357208] = true }
T.world.actions[37] = { texture = 5, spell = 357208 }
T.enterCombat()
onPage("4")
T.eq(b1:GetAttribute("pressAndHoldAction"), true, "page change in combat: press-and-hold spell marked")
onPage("3")
T.eq(b1:GetAttribute("pressAndHoldAction"), false, "and unmarked on a page without one")
T.leaveCombat()
T.world.actions[37], T.world.holdSpells = nil, nil
special.vehicle = true
T.eq(onPage("possess"), 16, "possess with a vehicle bar: the vehicle page")
special.vehicle, special.override = false, true
T.eq(onPage("possess"), 18, "override page")
special.override, special.temp = false, true
T.eq(onPage("possess"), 17, "temporary shapeshift page")
special.temp, special.bonus = false, true
T.eq(onPage("possess"), 8, "bonus page")
special.bonus = false
T.eq(onPage("possess"), 12, "possess with nothing else: page 12")
T.eq(onPage("11"), 11, "skyriding page")
onPage("1")
T.eq(b1:GetAttribute("action"), 1, "back to page 1")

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
T.nextFrame()
T.eq(bar1.buttons[4].frame.alpha, 1, "new action shows")
T.eq(bar1.buttons[4].frame.icon.texture, 1, "with its icon")
-- Press and Hold Casting: the release runs "actionrelease", and a slot
-- holding a press-and-hold (empowered) spell is marked, out of combat only.
local b4 = bar1.buttons[4].frame
T.eq(b4:GetAttribute("typerelease"), "actionrelease", "key release handled")
T.eq(b4:GetAttribute("pressAndHoldAction") or false, false, "an item isn't press-and-hold")
T.world.holdSpells = { [357208] = true }
T.world.actions[4] = { texture = 2, spell = 357208 }
T.fire("ACTIONBAR_SLOT_CHANGED", 4)
T.nextFrame()
T.eq(b4:GetAttribute("pressAndHoldAction"), true, "a press-and-hold spell is marked")
T.enterCombat()
T.world.actions[4] = { texture = 3, spell = 100 }
T.fire("ACTIONBAR_SLOT_CHANGED", 4)
T.nextFrame()
T.eq(b4:GetAttribute("pressAndHoldAction"), true, "not changed in combat")
T.leaveCombat()
T.eq(b4:GetAttribute("pressAndHoldAction"), false, "changed once combat ends")
T.world.actions[4] = { texture = 1 }
T.fire("ACTIONBAR_SLOT_CHANGED", 4)
T.nextFrame()
T.world.holdSpells = nil
T.world.actions[1].current = true
T.fire("ACTIONBAR_UPDATE_STATE")
T.nextFrame()
T.check(b1.checked, "current action checked")
-- Cooldowns: readable times drawn, secret ones left alone.
T.world.actions[1].cooldown = { 50, 8 }
T.fire("ACTIONBAR_UPDATE_COOLDOWN")
T.nextFrame()
T.eq(b1.cooldown.cooldown[2], 8, "cooldown drawn")
local Secret = dofile("tests/lib/secret.lua")
T.world.actions[1].cooldown = { Secret.new(60), Secret.new(8) }
T.fire("ACTIONBAR_UPDATE_COOLDOWN")
T.nextFrame()
T.eq(b1.cooldown.cooldown[1], 50, "secret cooldown times never reach the widget")
T.check(not b1.cooldown.secretAspects.Cooldown, "no secret given to the cooldown")

-- Clients with duration objects: the cooldown comes from one; one that's
-- refused (secret) leaves the swipe alone.
local given
_G.C_ActionBar = { GetActionCooldownDuration = function(slot) return slot == 1 and "dur1" or nil end }
b1.cooldown.SetCooldownFromDurationObject = function(_, d) given = d end
T.fire("ACTIONBAR_UPDATE_COOLDOWN")
T.nextFrame()
T.eq(given, "dur1", "cooldown from the duration object")
local cleared
bar1.buttons[3].frame.cooldown.Clear = function() cleared = true end
T.fire("ACTIONBAR_UPDATE_COOLDOWN")
T.nextFrame()
T.check(cleared, "no duration object: the cooldown is cleared")
bar1.buttons[3].frame.cooldown.Clear = nil
b1.cooldown.SetCooldownFromDurationObject = function() error("secret") end
T.fire("ACTIONBAR_UPDATE_COOLDOWN")
T.nextFrame()
T.check(true, "a refused duration object is no error")
b1.cooldown.SetCooldownFromDurationObject = nil
_G.C_ActionBar = nil

-- Settings that change what shows.
db = ns.host:GetDB()
db.bar1.showHotkeys, db.bar1.showMacroText = false, false
ns.Apply()
bar1:Update()
T.eq(b1.hotkey.text, "", "key bindings can be hidden")
T.eq(b1.macro.text, "", "macro names can be hidden")
db.bar1.showHotkeys, db.bar1.showMacroText = true, true
db.showEmpty = true
bar1:Update()
T.eq(bar1.buttons[6].frame.alpha, 1, "empty buttons can stay visible")
db.showEmpty = false
bar1:Update()
T.eq(ns.ShortKey("BACKSPACE"), "BS", "Backspace")
T.eq(ns.ShortKey("CTRL-SHIFT-SPACE"), "CSSp", "modifiers")

-- Key bindings: the game's bindings click Fathom's buttons.
T.eq(T.world.overrideBindings["1"].click, b1:GetName(), "key 1 clicks Fathom's button 1")
T.eq(T.world.overrideBindings["2"].click, bar1.buttons[2].frame:GetName(), "every key of a binding")
T.eq(T.world.overrideBindings["CTRL-1"].click, bar2.buttons[1].frame:GetName(), "bar 2's bindings too")
T.world.bindings.ACTIONBUTTON5 = { "5" }
T.fire("UPDATE_BINDINGS")
T.eq(T.world.overrideBindings["5"].click, bar1.buttons[5].frame:GetName(), "new binding picked up")
T.eq(bar1.buttons[5].frame.hotkey.text, "5", "and shown")
-- Clicks: down and up, always (the template reads "cast on key down").
local clicks
b1.RegisterForClicks = function(_, ...) clicks = table.concat({ ... }, ",") end
ns.Apply()
T.eq(clicks, "AnyUp,AnyDown", "both clicks registered")
b1.RegisterForClicks = nil

-- Pet battles: the keys go back to the game for the battle.
T.fire("PET_BATTLE_OPENING_START")
T.eq(T.world.overrideBindings["1"], nil, "pet battle: key 1 is the game's")
T.fire("PET_BATTLE_CLOSE")
T.fire("PET_BATTLE_CLOSE") -- the game fires it twice
T.eq(T.world.overrideBindings["1"].click, b1:GetName(), "after it: Fathom's again")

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
T.check(not _G.ActionButton1:IsShown(), "game buttons hidden")
T.check(_G.MultiBarBottomLeft.parent ~= UIParent, "game bar 2 hidden")
T.check(_G.MultiBar5.parent == UIParent, "game bar 6 kept by default")
-- Every hidden game bar has the core's SetParent guard (R2.10), not only
-- the pet and stance bars: a bar the game moves (Edit Mode putting a
-- managed bar back in its container) is hidden again after combat.
-- The bar holds the game's secure action buttons, so it is protected in
-- combat: the hook makes no protected call then (R4.10).
local hiddenBars = _G.MultiBarBottomLeft.parent
T.eq(hookCount[_G.MultiBarBottomLeft] and hookCount[_G.MultiBarBottomLeft].SetParent, 1, "its SetParent hooked once")
rawset(_G.MultiBarBottomLeft, "protected", true)
local callsBefore = #T.world.secureCalls
T.enterCombat()
T.secure(function() _G.MultiBarBottomLeft:SetParent(UIParent) end)
T.check(_G.MultiBarBottomLeft.parent == UIParent, "the game's move stands in combat")
T.leaveCombat()
T.eq(#T.world.secureCalls, callsBefore, "the SetParent hook makes no protected call in combat")
T.check(_G.MultiBarBottomLeft.parent == hiddenBars, "game bar 2 hidden again after combat")
rawset(_G.MultiBarBottomLeft, "protected", nil)
T.check(not bar6.on, "Fathom's bar 6 off by default")
T.eq(T.world.overrideBindings["MULTIBAR5"], nil, "no bindings taken for a bar that's off")

-- The four-way choice.
T.eq(ns.Which("bar1"), "fathom", "bar 1: Fathom's")
T.eq(ns.Which("bar6"), "game", "bar 6: the game's")
ns.SetWhich("bar6", "both")
T.check(bar6.on and db.bar6.enabled and not db.bar6.hideGame, "both: Fathom's on, the game's kept")
T.check(bar6.header.stateDrivers.visibility ~= nil, "visibility driver on")
ns.SetWhich("bar6", "none")
T.check(not bar6.on and _G.MultiBar5.parent ~= UIParent, "neither: both gone")
T.eq(bar6.header.stateDrivers.visibility, nil, "visibility driver off")
local printed
local realPrint = ns.host.Print
ns.host.Print = function(_, msg) printed = msg end
ns.SetWhich("bar6", "game")
T.eq(printed, "The game's action bar 6 comes back after a /reload.", "asking a hidden game bar back: reload note")
T.eq(ns.Which("bar6"), "game", "reads back")
for _, v in ipairs({ "fathom", "both", "none", "game" }) do
    ns.SetWhich("bar7", v)
    T.eq(ns.Which("bar7"), v, "bar 7 reads back " .. v)
end
printed = nil
ns.SetWhich("bar8", "both")
ns.SetWhich("bar8", "game")
T.eq(printed, nil, "no reload note when the game's bar was never hidden")
ns.host.Print = realPrint
-- Fathom's bar 2 off: its key bindings go back to the game.
ns.SetWhich("bar2", "game")
T.eq(T.world.overrideBindings["CTRL-1"], nil, "bar 2 off: its keys are the game's again")
ns.SetWhich("bar2", "fathom")
T.eq(T.world.overrideBindings["CTRL-1"].click, bar2.buttons[1].frame:GetName(), "and Fathom's when on")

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

-- A profile switch applies that profile's bars.
db.bar1.size = 44
ns.Apply()
T.eq(b1.width, 44, "this profile's size")
F.DB.CreateProfile("Second")
F.DB.char.override = "Second"
F.SetProfileChanged()
T.eq(b1.width, 36, "new profile's defaults")
F.DB.char.override = nil
F.SetProfileChanged()
T.eq(b1.width, 44, "and back")
db = ns.host:GetDB()
db.bar1.size = 36
ns.Apply()

-- Theme change restyles.
F.Themes.Set("neutral")
T.eq(b1.bg.color[1], F.Themes.builtin.neutral.surface[1], "button background follows the theme")

-- Settings page: one tab per bar, in two sections (Showing, Layout), the four choices on each.
local page = F.settingsPages.ActionBars
T.check(page ~= nil, "settings page")
local tabs, shown = 0, 0
for _, e in ipairs(page.options) do
    if e.type == "tab" then tabs = tabs + 1 end
    if e.label == "Bar shown" then
        shown = shown + 1
        T.eq(#e.choices, (shown == 9 or shown == 10) and 2 or 4, "four choices; bars 9 and 10, with no game bar: on or off")
    end
end
T.eq(tabs, 13, "a tab per bar, pet and stance too, and All bars")
-- Each bar's tab: a Showing section, then a Layout section with its sliders.
local inTab, order = nil, {}
for _, e in ipairs(page.options) do
    if e.type == "tab" then
        inTab = e.text
        order[inTab] = {}
        if inTab ~= "All bars" then T.eq(e.scrolls, true, inTab .. ": taller than the smallest window, scrolls there") end
    elseif inTab and e.type == "header" then
        order[inTab][#order[inTab] + 1] = e.text
    elseif inTab and e.key and e.key:match("%.size$") then
        order[inTab][#order[inTab] + 1] = "size"
    elseif inTab and e.key and e.key:match("%.showHotkeys$") then
        order[inTab][#order[inTab] + 1] = "keys"
    end
end
for _, def in ipairs(ns.BARS) do
    local tab = def.label:gsub("Action bar ", "Bar ")
    T.eq(table.concat(order[tab] or {}, ","), "Showing,keys,Layout,size", tab .. ": Showing (key bindings), then Layout (size)")
end
-- The choice reads and writes the active profile's settings, at use.
local entry
for _, e in ipairs(page.options) do if e.label == "Bar shown" and not entry then entry = e end end
F.DB.CreateProfile("Third")
F.DB.char.override = "Third"
F.SetProfileChanged()
entry.set("both")
T.eq(ns.host:GetDB().bar1.hideGame, false, "written to the profile in use")
F.DB.char.override = nil
F.SetProfileChanged()
T.eq(entry.get(), "fathom", "and read from the profile in use")
T.eq(shown, 12, "a choice per bar")

-- Edit Mode movers, at the default places.
T.check(F.EditMode.Position("ActionBars.bar1") == "BOTTOM", "bar 1 movable, at the bottom")
T.check(F.EditMode.Position("ActionBars.bar4") == "RIGHT", "bar 4 on the right")
T.done("actionbars")
