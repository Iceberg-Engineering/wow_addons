-- Action bars (roadmap R2.12, review findings P2-04, P2-05, P2-06 and
-- P2-09): what an event costs. Each busy event redraws only what it
-- changes, once per frame; bar 1 is drawn once per page change; bars 6 to 8
-- are made when first switched on; a setting redoes only its own bar.
local T = dofile("tests/lib/wow.lua")
_G.GameTooltip = T.newObject("GameTooltip", "GameTooltip")
T.world.petActions[1] = { name = "Attack", texture = 1, active = true }
T.world.petActions[4] = { name = "Bite", texture = 2, cooldown = { 10, 6 } }
T.world.forms[1] = { texture = 2001, active = true, spellID = 768 }
T.world.forms[2] = { texture = 2002, spellID = 5487 }
-- Bars 1 to 5 (slots 1 to 72): an action on every other slot, two items
-- with counts.
for s = 1, 72, 2 do T.world.actions[s] = { texture = s } end
T.world.actions[3] = { texture = 3, count = 4, consumable = true }
T.world.actions[63] = { texture = 63, count = 2, consumable = true }
for i = 1, 12 do T.world.bindings["ACTIONBUTTON" .. i] = { "SHIFT-" .. i } end
T.world.bindings.MULTIACTIONBAR5BUTTON1 = { "F5" }
T.world.bindings.MULTIACTIONBAR6BUTTON1 = { "F6" }
T.world.bindings.MULTIACTIONBAR7BUTTON1 = { "F7" }
T.world.bindings.MULTIACTIONBAR2BUTTON7 = { "F9" }
T.addon("Fathom_ActionBars")
local F = T.loadAddon("Fathom", { modulesOn = true })
T.login()
local ns = T.world.addons.Fathom_ActionBars.ns
local bars = ns.bars
local page = F.settingsPages.ActionBars
local db = ns.host:GetDB()

-- Counted: full redraws by bar, and the partial ones.
local full, calls = {}, {}
local function reset()
    for k in pairs(full) do full[k] = nil end
    for k in pairs(calls) do calls[k] = nil end
end
local function total(t)
    local n = 0
    for _, c in pairs(t) do n = n + c end
    return n
end
local function count(tbl, name, label)
    local real = tbl[name]
    tbl[name] = function(...)
        calls[label] = (calls[label] or 0) + 1
        return real(...)
    end
end
for _, class in ipairs({ ns.Button, ns.PetButton, ns.StanceButton }) do
    local real = class.Update
    class.Update = function(btn, ...)
        full[btn.bar.key] = (full[btn.bar.key] or 0) + 1
        return real(btn, ...)
    end
end
count(ns.Button, "UpdateCooldown", "cooldown")
count(ns.Button, "UpdateCount", "count")
count(ns.Button, "UpdateState", "state")
count(ns.Button, "UpdateIcon", "icon")
count(ns.PetButton, "UpdatePetCooldown", "petCooldown")
count(ns.StanceButton, "UpdateFormCooldown", "formCooldown")
count(ns.StanceButton, "UpdateFormUsable", "formUsable")
count(ns, "ShortKey", "shortKey")
count(_G, "HasAction", "hasAction")
count(_G, "GetActionCooldown", "cooldownReads")
count(_G, "SetOverrideBindingClick", "binds")
count(ns.Bar, "Layout", "layouts")
-- Buttons on bars 1 to 5 with an action (every other slot).
local WITH_ACTION = 30

---------------------------------------------------------------------------
-- Bars 6 to 8: made when first switched on
---------------------------------------------------------------------------
local built = 0
for _, bar in pairs(bars) do built = built + #bar.buttons end
T.eq(built, 80, "80 buttons made at login: bars 1 to 5, pet and stance")
for _, key in ipairs({ "bar6", "bar7", "bar8" }) do
    T.eq(#bars[key].buttons, 0, key .. " (off) has no buttons")
    T.check(bars[key].header ~= nil, key .. " has its header, the Edit Mode mover")
end
T.eq(_G.FathomActionBars_bar6_1, nil, "no button frame for bar 6")
T.check(F.EditMode.Position("ActionBars.bar6") == "BOTTOM", "bar 6 is still movable")
T.eq(bars.bar6.header.width, 12 * 36 + 11 * 4, "an unmade bar's mover has the size of its 12 buttons")
-- Switched on out of combat (keybind mode on: the new buttons take keys too).
ns.Keybind.Start()
local binder
for _, f in ipairs(T.frames) do if f.scripts.OnKeyDown then binder = f end end
T.check(binder and not binder:IsShown(), "keybind mode on, pointing at nothing")
ns.SetWhich("bar6", "fathom")
T.eq(#bars.bar6.buttons, 12, "bar 6 switched on: its buttons are made")
local b61 = bars.bar6.buttons[1].frame
b61.scripts.OnEnter(b61)
T.check(binder:IsShown(), "a button made in keybind mode takes keys")
ns.Keybind.Stop()
T.eq(b61:GetAttribute("action"), 145, "on its slots")
T.eq(b61.template, "SecureActionButtonTemplate", "secure")
T.eq(T.world.overrideBindings.F5.click, b61:GetName(), "its key binding")
T.eq(b61.hotkey.text, "F5", "shown")
T.eq(b61.width, 36, "laid out")
T.world.actions[145] = { texture = 145 }
T.fire("ACTIONBAR_SLOT_CHANGED", 145)
T.nextFrame()
T.eq(b61.icon.texture, 145, "and drawn from its events")
-- Off and on again: the same buttons, not new ones.
ns.SetWhich("bar6", "game")
ns.SetWhich("bar6", "fathom")
T.check(bars.bar6.buttons[1].frame == b61, "switched on again: the same buttons")
-- Switched on in combat after UPDATE_BINDINGS queued its bindings: made
-- after combat, then laid out, bound and drawn all the same.
T.world.actions[157] = { texture = 157 }
T.enterCombat()
T.fire("UPDATE_BINDINGS")
ns.SetWhich("bar7", "fathom")
T.eq(#bars.bar7.buttons, 0, "in combat: not made yet")
T.eq(#T.world.secureCalls, 0, "nothing secure in combat")
T.leaveCombat()
T.eq(#bars.bar7.buttons, 12, "made when combat ends")
local b71 = bars.bar7.buttons[1].frame
T.eq(b71:GetAttribute("action"), 157, "on its slots")
T.eq(b71.width, 36, "laid out, though its bindings were queued first")
T.check((b71.points or {})[1] ~= nil, "anchored")
T.check(b71:IsShown(), "shown")
T.eq(b71.icon.texture, 157, "drawn")
T.eq(b71.hotkey.text, "F6", "with its hotkey")
T.eq((T.world.overrideBindings.F6 or {}).click, b71:GetName(), "and its key binding")
-- Another bar's change in combat queued this one's layout first: still
-- laid out and bound.
T.enterCombat()
ns.SetWhich("bar6", "game") -- applies every bar: bar 8's layout is queued
ns.SetWhich("bar8", "fathom")
T.leaveCombat()
local b81 = bars.bar8.buttons[1].frame
T.eq(b81:GetAttribute("action"), 169, "bar 8 is slots 169 to 180")
T.eq(b81.width, 36, "laid out, though its layout was queued first")
T.check((b81.points or {})[1] ~= nil, "anchored")
T.eq((T.world.overrideBindings.F7 or {}).click, b81:GetName(), "and bound")
-- A paging bar made after its page driver picked a page starts on it.
local def = {}
for k, v in pairs(ns.BARS[1]) do def[k] = v end
def.key = "pagetest"
local paging = ns.NewBar(def)
paging.header:SetAttribute("page", 3)
paging:Build()
T.eq(paging.buttons[1].frame:GetAttribute("action"), 25, "a new bar 1 starts on the page already picked")
T.eq(paging.buttons[12].frame:GetAttribute("action"), 36, "every button")
for _, key in ipairs({ "bar6", "bar7", "bar8" }) do ns.SetWhich(key, "game") end
T.nextFrame()

---------------------------------------------------------------------------
-- Bags: counts only
---------------------------------------------------------------------------
reset()
T.world.actions[3].count = 3
T.fire("BAG_UPDATE_DELAYED")
T.eq(total(full) + total(calls), 0, "a bag event only marks")
T.check(ns.RedrawPending(), "and asks for the next frame")
T.nextFrame()
T.eq(total(full), 0, "BAG_UPDATE_DELAYED: no full redraw (was 80)")
T.eq(calls.count, 60, "the count pass looks at each shown action button")
T.eq(bars.bar1.buttons[3].frame.count.text, 3, "the new count drawn")
T.eq(calls.shortKey, nil, "no hotkey text redone")
T.eq(calls.cooldown, nil, "no cooldown read")
T.eq(bars.bar1.buttons[1].frame.count.text, "", "a button with no count shows none")
T.check(not ns.RedrawPending(), "nothing waits once drawn")
T.eq(T.nextFrame(), 0, "no OnUpdate at all while nothing changed")

---------------------------------------------------------------------------
-- Cooldowns: once per frame, buttons with an action only
---------------------------------------------------------------------------
reset()
T.world.actions[1].cooldown = { 50, 8 }
T.fire("ACTIONBAR_UPDATE_COOLDOWN")
T.fire("SPELL_UPDATE_CHARGES")
T.fire("ACTIONBAR_UPDATE_COOLDOWN")
T.nextFrame()
T.eq(calls.cooldown, 60, "three cooldown events in a frame: each shown button once (was 180)")
T.eq(calls.cooldownReads, WITH_ACTION, "cooldowns read for buttons with an action only")
T.eq(calls.hasAction, nil, "no HasAction read (was 60 per event)")
T.eq(total(full), 0, "no full redraw")
T.eq(bars.bar1.buttons[1].frame.cooldown.cooldown[2], 8, "drawn")
reset()
T.fire("ACTIONBAR_UPDATE_STATE")
T.fire("START_AUTOREPEAT_SPELL")
T.nextFrame()
T.eq(calls.state, 60, "state: each shown button once")
T.eq(total(full), 0, "no full redraw")

---------------------------------------------------------------------------
-- A slot: its buttons, once
---------------------------------------------------------------------------
reset()
T.world.actions[5] = { texture = 555 }
for _ = 1, 3 do T.fire("ACTIONBAR_SLOT_CHANGED", 5) end
T.nextFrame()
T.eq(full.bar1, 1, "a slot named three times: its button drawn once")
T.eq(total(full), 1, "no other button")
T.eq(bars.bar1.buttons[5].frame.icon.texture, 555, "drawn")
T.eq(calls.shortKey, nil, "a full redraw doesn't redo the hotkey text")
T.eq(bars.bar1.buttons[5].frame.hotkey.text, "S5", "which stays")
-- A slot changed together with a cooldown: drawn once, not twice.
reset()
T.fire("ACTIONBAR_SLOT_CHANGED", 5)
T.fire("ACTIONBAR_UPDATE_COOLDOWN")
T.nextFrame()
T.eq(full.bar1, 1, "slot and cooldown in one frame: one full redraw")
T.eq(calls.cooldown, 59, "and the cooldown pass skips it")
-- Slot 0: every action button.
reset()
T.fire("ACTIONBAR_SLOT_CHANGED", 0)
T.nextFrame()
T.eq(total(full), 60, "slot 0: every action button, once")

---------------------------------------------------------------------------
-- Bar 1: one redraw per page change
---------------------------------------------------------------------------
local function turnPage(offset)
    for _, btn in ipairs(bars.bar1.buttons) do
        btn.frame:SetAttribute("action", btn.frame:GetAttribute("action") + offset)
        btn.frame.Refresh() -- the secure page snippet's CallMethod
    end
end
reset()
turnPage(72)
T.fire("ACTIONBAR_PAGE_CHANGED")
T.fire("UPDATE_BONUS_ACTIONBAR")
T.nextFrame()
T.eq(full.bar1, 12, "a page change: bar 1 drawn once (was 24)")
T.eq(total(full), 12, "nothing else")
T.eq(bars.bar1.buttons[1].slot, 73, "on its new page")
reset()
T.fire("UPDATE_BONUS_ACTIONBAR")
T.fire("ACTIONBAR_PAGE_CHANGED")
T.nextFrame()
T.eq(total(full), 0, "page events with no new page: nothing redrawn (was 12)")
-- The snippet run again for the page already drawn.
reset()
turnPage(0)
T.eq(total(full), 0, "the page already drawn: nothing")
-- A page event before the snippet: drawn by the snippet, once.
reset()
T.fire("UPDATE_BONUS_ACTIONBAR")
turnPage(-72)
T.nextFrame()
T.eq(full.bar1, 12, "event first, snippet after: still once")
T.eq(bars.bar1.buttons[1].slot, 1, "back on page 1")

---------------------------------------------------------------------------
-- Forms: icons and the stance bar; stance and pet cooldowns alone
---------------------------------------------------------------------------
reset()
T.world.actions[1].texture = 111 -- a spell that looks different in a form
T.fire("UPDATE_SHAPESHIFT_FORM")
T.nextFrame()
T.eq(full.bar1, nil, "a form change: no full redraw of bar 1 (was 12)")
T.eq(bars.bar1.buttons[1].frame.icon.texture, 111, "its icons follow")
T.eq(full.stance, 10, "the stance bar is redrawn (the active form)")
reset()
T.world.forms[1].cooldown = { 30, 1.5 }
T.fire("UPDATE_SHAPESHIFT_COOLDOWN")
T.nextFrame()
T.eq(full.stance, nil, "stance cooldown: no full redraw (was 10)")
T.eq(calls.shortKey, nil, "no hotkey text")
T.eq(bars.stance.buttons[1].frame.cooldown.cooldown[1], 30, "the cooldown drawn")
reset()
T.world.forms[2].castable = false
T.fire("UPDATE_SHAPESHIFT_USABLE")
T.nextFrame()
T.eq(full.stance, nil, "stance usable: no full redraw (was 10)")
T.check(bars.stance.buttons[2].frame.icon.desaturated, "a form that can't be cast goes grey")
T.world.forms[2].castable = nil
T.fire("UPDATE_SHAPESHIFT_USABLE")
T.nextFrame()
T.check(not bars.stance.buttons[2].frame.icon.desaturated, "and back")
reset()
T.world.petActions[4].cooldown = { 40, 6 }
T.fire("PET_BAR_UPDATE_COOLDOWN")
T.nextFrame()
T.eq(full.pet, nil, "pet cooldown: no full redraw (was 10)")
T.eq(bars.pet.buttons[4].frame.cooldown.cooldown[1], 40, "the pet cooldown drawn")
-- A secret pet or form cooldown still never reaches the widget.
local Secret = dofile("tests/lib/secret.lua")
T.world.forms[1].cooldown = { Secret.new(31), Secret.new(1.5) }
T.fire("UPDATE_SHAPESHIFT_COOLDOWN")
T.nextFrame()
T.eq(bars.stance.buttons[1].frame.cooldown.cooldown[1], 30, "secret form cooldown left alone")
T.check(not bars.stance.buttons[1].frame.cooldown.secretAspects.Cooldown, "no secret given to the cooldown")
T.world.forms[1].cooldown = nil

-- A spell's icon changed: icons only.
reset()
T.world.actions[1].texture = 112
T.fire("SPELL_UPDATE_ICON")
T.nextFrame()
T.eq(bars.bar1.buttons[1].frame.icon.texture, 112, "SPELL_UPDATE_ICON: the new icon")
T.eq(total(full), 0, "no full redraw")

---------------------------------------------------------------------------
-- Hotkeys: only with the bindings
---------------------------------------------------------------------------
reset()
T.world.bindings.ACTIONBUTTON2 = { "CTRL-2" }
T.fire("UPDATE_BINDINGS")
T.eq(bars.bar1.buttons[2].frame.hotkey.text, "C2", "a new binding shown")
T.eq(total(full), 0, "no full redraw for bindings")
-- Entering the world: everything, hotkeys too.
T.world.bindings.ACTIONBUTTON3 = { "ALT-3" }
T.fire("PLAYER_ENTERING_WORLD")
T.eq(bars.bar1.buttons[3].frame.hotkey.text, "A3", "entering the world redraws the hotkeys")

---------------------------------------------------------------------------
-- Settings: only the changed bar, only what the setting changes
---------------------------------------------------------------------------
local function set(key, v)
    local barKey, field = key:match("^(.-)%.(.*)$")
    if barKey then db[barKey][field] = v else db[key] = v end
    page.onChange(ns.host, key, v)
end
local b31, b21 = bars.bar3.buttons[1].frame, bars.bar2.buttons[1].frame
reset()
set("bar3.size", 40)
T.eq(b31.width, 40, "bar 3's size changes")
T.eq(calls.layouts, 1, "a size step lays out one bar (was 10)")
T.eq(total(full), 0, "and redraws nothing (was 80)")
T.eq(calls.binds, nil, "and binds nothing")
T.eq(b21.width, 36, "bar 2 untouched")
reset()
set("bar3.spacing", 6)
set("bar3.perRow", 6)
T.eq(calls.layouts, 2, "spacing and per row: a layout each")
T.eq(total(full), 0, "no redraw")
reset()
set("bar3.buttons", 6)
T.eq(calls.layouts, 1, "button count: one layout")
T.eq(full.bar3, 12, "bar 3 redrawn")
T.eq(total(full), 12, "no other bar")
T.check(not bars.bar3.buttons[7].frame:IsShown(), "button 7 hidden")
T.eq(T.world.overrideBindings.F9, nil, "and its key given back")
set("bar3.buttons", 12)
T.check(bars.bar3.buttons[7].frame:IsShown(), "button 7 back")
T.eq((T.world.overrideBindings.F9 or {}).click, bars.bar3.buttons[7].frame:GetName(), "and bound again")
reset()
set("bar1.showHotkeys", false)
T.eq(bars.bar1.buttons[1].frame.hotkey.text, "", "hotkeys hidden")
T.eq(total(full), 0, "the hotkey toggle redraws nothing else")
set("bar1.showHotkeys", true)
T.eq(bars.bar1.buttons[1].frame.hotkey.text, "S1", "and back")
reset()
set("bar1.showMacroText", false)
T.eq(full.bar1, 12, "macro names: bar 1 redrawn")
T.eq(total(full), 12, "only bar 1")
set("bar1.showMacroText", true)
reset()
set("showEmpty", true)
T.eq(total(full), 0, "show empty: no full redraw, only the alpha")
T.eq(bars.bar1.buttons[2].frame.alpha, 1, "empty buttons show")
set("showEmpty", false)
T.eq(bars.bar1.buttons[2].frame.alpha, 0, "and go")
set("bar3.size", 36)
set("bar3.spacing", 4)
set("bar3.perRow", 12)
set("bar3.buttons", 12)
-- In combat a slider changes nothing secure until it ends.
T.enterCombat()
set("bar2.size", 30)
T.eq(#T.world.secureCalls, 0, "no protected call from a setting in combat")
T.eq(b21.width, 36, "the layout waits")
T.leaveCombat()
T.eq(b21.width, 30, "and lands after combat")
T.done("actionbars_redraw")
