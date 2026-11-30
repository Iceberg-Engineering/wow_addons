-- QoL (roadmap 5.14): keys on the game's cooldown manager, on the mock of
-- the forever Blizzard_CooldownViewer (tests/lib/cooldownviewer.lua).
-- Off by default and nothing hooked while off; switched on, each
-- Essential and Utility icon shows the short key of the action button
-- that casts its spell (on bar 2, bar 1 on its page or form, a macro,
-- another rank found by name, Fathom's bars 9 and 10 while they are on),
-- nothing for a spell on no bound button; rebinding redraws, once, at
-- the next frame; a secret spell ID keeps the last text; nothing written
-- on the game's frames.
local T = dofile("tests/lib/wow.lua")
dofile("tests/lib/cooldownviewer.lua")(T)
local W, F, V, ns, hooked, hookCount, Keys

-- A fresh world. qol: the saved QoL settings; bars: Fathom's action bars on.
local function world(qol, bars, combat)
    T.reset()
    T.settingsStub()
    T.installTooltip()
    hooked, hookCount = T.trackHooks()
    W = T.world
    V = T.installCooldownViewer()
    local sv = { FathomDB = { modules = { QoL = true }, global = {} } }
    if qol then sv.FathomDB.global.QoL = qol end
    if bars then sv.FathomDB.modules.ActionBars = true end
    W.sv = sv
    T.addon("Fathom_Options")
    T.addon("Fathom_QoL")
    if bars then T.addon("Fathom_ActionBars") end
    F = T.loadAddon("Fathom")
    if combat then W.combat = true end -- a /reload in combat
    T.login()
    ns = W.loaded.Fathom_QoL and W.addons.Fathom_QoL.ns or nil
    Keys = ns and ns.CooldownKeys
end

-- Item i's key text in a viewer ("" when none shows).
local function key(which, i)
    local item = V.items(which)[i]
    local f = item and Keys.LabelOf(item)
    if not f or not f:IsShown() then return "" end
    return f.text:GetText() or ""
end
local function noWrites(label)
    T.eq(T.fieldsWritten(V.frames, V.keys, hooked), "", label .. ": no field written on the game's viewers or icons")
end

-- Spells: 133 Fireball, 116 Frostbolt (rank 1) and 8406 (rank 4, same
-- name), 2136 Fire Blast, 1953 Blink, 122 Frost Nova, 120 Cone of Cold,
-- 12051 Evocation.
local function spells()
    W.spellNames[133] = "Fireball"
    W.spellNames[116] = "Frostbolt"
    W.spellNames[8406] = "Frostbolt"
    W.spellNames[2136] = "Fire Blast"
    W.spellNames[1953] = "Blink"
    W.spellNames[122] = "Frost Nova"
    W.spellNames[120] = "Cone of Cold"
    W.spellNames[12051] = "Evocation"
end

---------------------------------------------------------------------------
-- Off by default
---------------------------------------------------------------------------
world({ deleteWord = false, cooldownKeys = nil })
T.eq(F.Modules.byKey.QoL.helpers.cooldownKeys, false, "a helper, off by default")
T.eq(F.Modules.state.QoL.status, "ready", "with it off (and the others), QoL waits at login")
F.Modules.LoadReady()
ns = W.addons.Fathom_QoL.ns
Keys = ns.CooldownKeys
T.check(not ns.host:GetDB().cooldownKeys, "off once loaded")
T.eq((Keys.Listening()), false, "no events while off")
T.eq(hooked[V.viewers.Essential], nil, "the Essential viewer isn't hooked")
T.eq(hooked[V.viewers.Utility], nil, "nor the Utility viewer")
spells()
W.actions[61] = { spell = 133 }
W.bindings.MULTIACTIONBAR1BUTTON1 = { "SHIFT-1" }
V.set("Essential", { { id = 1, spell = 133 } })
T.nextFrame()
T.eq(key("Essential", 1), "", "helper off: no key on the icon")
T.check(not Keys.Pending(), "and nothing queued")
noWrites("off")

-- Its switch alone loads QoL at login.
world({ deleteWord = false, cooldownKeys = true })
T.eq(F.Modules.state.QoL.status, "loaded", "the cooldown keys helper alone loads QoL at login")

---------------------------------------------------------------------------
-- On, with the game's bars
---------------------------------------------------------------------------
world({ cooldownKeys = true })
spells()
T.eq((Keys.Listening()), true, "switched on, it listens")
T.check(hooked[V.viewers.Essential].RefreshLayout and hooked[V.viewers.Essential].RefreshData,
    "secure hooks on the Essential viewer's RefreshLayout and RefreshData")
T.check(hooked[V.viewers.Utility].RefreshLayout and hooked[V.viewers.Utility].RefreshData, "and the Utility viewer's")
T.eq(hookCount[V.viewers.Essential].RefreshLayout, 1, "hooked once")
T.eq(hooked[V.viewers.BuffIcon], nil, "the buff viewer is left alone")
T.eq(hooked[_G], nil, "no global hooked")

-- A spell on bar 2 with a key.
W.actions[61] = { spell = 133 }
W.bindings.MULTIACTIONBAR1BUTTON1 = { "SHIFT-1" }
V.set("Essential", { { id = 1, spell = 133 }, { id = 2, spell = 1953 } })
T.check(Keys.Pending(), "the layout queues a redraw")
T.eq(key("Essential", 1), "", "drawn at the next frame, not inside the game's layout")
T.nextFrame()
T.eq(key("Essential", 1), "S1", "bar 2's first button: Shift-1, in Fathom's short form")
T.eq(key("Essential", 2), "", "a spell on no bar: no text")
T.eq(V.lastSet, Enum.ActionBarSet.Mkb, "the keyboard and mouse bars are searched")
local item = V.items("Essential")[1]
local label = Keys.LabelOf(item)
T.check(label:GetParent() == item, "a frame of Fathom's on the icon")
T.check(label:GetFrameLevel() > item:GetFrameLevel(), "above the icon and its cooldown")
T.eq((select(1, label.text:GetPoint(1))), "TOPRIGHT", "at the top right corner")
T.eq((select(2, label.text:GetFont())), 14, "the text sized for a 50 px icon")
T.eq((select(3, label.text:GetFont())), "OUTLINE", "outlined")
T.eq((select(1, label.text:GetFont())), F.Themes.Font("mono"), "in the mono font")

-- The Utility viewer, smaller icons.
W.actions[62] = { spell = 2136 }
W.bindings.MULTIACTIONBAR1BUTTON2 = { "CTRL-2" }
V.set("Utility", { { id = 10, spell = 2136 } })
T.nextFrame()
T.eq(key("Utility", 1), "C2", "the Utility viewer too")
T.eq((select(2, Keys.LabelOf(V.items("Utility")[1]).text:GetFont())), 8, "smaller on a 30 px icon")
T.eq(key("Utility", 2), "", "an empty icon (no cooldown) gets nothing")

-- Coalesced: many events, one redraw at the next frame.
local redraws = 0
local realRedraw = Keys.Redraw
Keys.Redraw = function(...) redraws = redraws + 1 return realRedraw(...) end
T.fire("UPDATE_BINDINGS")
T.fire("ACTIONBAR_SLOT_CHANGED", 61)
T.fire("ACTIONBAR_SLOT_CHANGED", 62)
T.fire("SPELLS_CHANGED")
V.set("Essential", { { id = 1, spell = 133 }, { id = 2, spell = 1953 } })
T.eq(redraws, 0, "nothing drawn during the events")
T.nextFrame()
T.eq(redraws, 1, "one redraw for them all")
T.nextFrame()
T.eq(redraws, 1, "and nothing after: no polling")
T.eq(#Keys.EVENTS, 11, "the events it listens to")
for _, e in ipairs(Keys.EVENTS) do
    T.fire(e)
    T.nextFrame()
end
T.eq(redraws, 1 + #Keys.EVENTS, "each event it listens to redraws")
Keys.Redraw = realRedraw

-- Rebinding updates the text.
W.bindings.MULTIACTIONBAR1BUTTON1 = { "BUTTON4" }
T.fire("UPDATE_BINDINGS")
T.nextFrame()
T.eq(key("Essential", 1), "M4", "rebound to Mouse Button 4")
W.bindings.MULTIACTIONBAR1BUTTON1 = { "SHIFT-MOUSEWHEELUP", "F" }
T.fire("UPDATE_BINDINGS")
T.nextFrame()
T.eq(key("Essential", 1), "SWU", "the first of two keys")
W.bindings.MULTIACTIONBAR1BUTTON1 = nil
T.fire("UPDATE_BINDINGS")
T.nextFrame()
T.eq(key("Essential", 1), "", "unbound: the text goes")
W.bindings.MULTIACTIONBAR1BUTTON1 = { "SHIFT-1" }
T.fire("UPDATE_BINDINGS")
T.nextFrame()
T.eq(key("Essential", 1), "S1", "bound again")

-- The other fixed bars.
W.actions[61] = nil
for _, case in ipairs({ { 49, "MULTIACTIONBAR2BUTTON1" }, { 36, "MULTIACTIONBAR3BUTTON12" }, { 37, "MULTIACTIONBAR4BUTTON1" },
    { 150, "MULTIACTIONBAR5BUTTON6" }, { 157, "MULTIACTIONBAR6BUTTON1" }, { 180, "MULTIACTIONBAR7BUTTON12" } }) do
    W.actions[case[1]] = { spell = 133 }
    W.bindings[case[2]] = { "Q" }
    T.fire("ACTIONBAR_SLOT_CHANGED", case[1])
    T.nextFrame()
    T.eq(key("Essential", 1), "Q", "slot " .. case[1] .. " is " .. case[2])
    W.actions[case[1]] = nil
    W.bindings[case[2]] = nil
end
W.actions[61] = { spell = 133 }

-- A spell on two bars: the first slot with a key.
W.actions[49] = { spell = 133 }
W.bindings.MULTIACTIONBAR2BUTTON1 = { "E" }
T.fire("ACTIONBAR_SLOT_CHANGED", 49)
T.nextFrame()
T.eq(key("Essential", 1), "E", "on bars 2 and 3: the first slot's key, one key shown")
W.bindings.MULTIACTIONBAR2BUTTON1 = nil
T.fire("UPDATE_BINDINGS")
T.nextFrame()
T.eq(key("Essential", 1), "S1", "that one unbound: the other bar's key")
W.actions[49] = nil

---------------------------------------------------------------------------
-- Bar 1: its page, stances and forms
---------------------------------------------------------------------------
W.actions[3] = { spell = 122 }
W.actions[15] = { spell = 120 }
W.actions[97] = { spell = 12051 }
W.bindings.ACTIONBUTTON1 = { "1" }
W.bindings.ACTIONBUTTON3 = { "3" }
V.set("Essential", { { id = 1, spell = 133 }, { id = 3, spell = 122 }, { id = 4, spell = 120 }, { id = 5, spell = 12051 } })
T.nextFrame()
T.eq(key("Essential", 2), "3", "bar 1, page 1: slot 3 is button 3")
T.eq(key("Essential", 3), "", "slot 15 isn't shown on page 1")
T.eq(key("Essential", 4), "", "slot 97 isn't shown (no form, no bar 9)")
V.page = 2
T.fire("ACTIONBAR_PAGE_CHANGED")
T.nextFrame()
T.eq(key("Essential", 2), "", "paged to 2: slot 3 has no key now")
T.eq(key("Essential", 3), "3", "and slot 15 is button 3")
V.page = 1
V.bonusOffset = 3 -- a druid's Bear Form: page 9
T.fire("UPDATE_BONUS_ACTIONBAR")
T.nextFrame()
T.eq(key("Essential", 4), "1", "in a form, bar 1 shows slots 97 to 108")
T.eq(key("Essential", 2), "", "and not slot 3")
V.page = 2
T.fire("ACTIONBAR_PAGE_CHANGED")
T.nextFrame()
T.eq(key("Essential", 3), "3", "paging by hand wins over the form, as on the game's bar")
V.page, V.bonusOffset = 1, 0
-- A vehicle (or possess) bar replaces page 1 with its own page.
V.vehicle = 12
W.actions[3], W.actions[135] = nil, { spell = 122 }
T.fire("UPDATE_BONUS_ACTIONBAR")
T.nextFrame()
T.eq(key("Essential", 2), "3", "a vehicle's page 12: slot 135 is button 3")
V.vehicle = nil
T.fire("UPDATE_BONUS_ACTIONBAR")
T.nextFrame()
T.eq(key("Essential", 2), "", "out of the vehicle: slot 135 isn't shown")
W.actions[3], W.actions[135] = { spell = 122 }, nil
T.fire("ACTIONBAR_SLOT_CHANGED", 3)
T.nextFrame()
T.eq(key("Essential", 2), "3", "back on page 1")

---------------------------------------------------------------------------
-- Ranks and macros
---------------------------------------------------------------------------
-- The icon's spell is rank 1; the bar holds rank 4 (same name).
W.actions[63] = { spell = 8406 }
W.bindings.MULTIACTIONBAR1BUTTON3 = { "ALT-3" }
T.fire("ACTIONBAR_SLOT_CHANGED", 63) -- as the client, when a spell is placed
V.set("Essential", { { id = 6, spell = 116 } })
T.nextFrame()
T.eq(key("Essential", 1), "A3", "another rank on the bar, found by its name")
-- By base spell when the names differ.
W.actions[63] = { spell = 9001 }
W.spellNames[9001] = "Frostbolt (Rank 4)"
V.baseSpells[9001] = 116
T.fire("ACTIONBAR_SLOT_CHANGED", 63)
T.nextFrame()
T.eq(key("Essential", 1), "A3", "found by its base spell")
V.baseSpells[9001] = nil
W.actions[63] = nil
T.fire("ACTIONBAR_SLOT_CHANGED", 63)
T.nextFrame()
T.eq(key("Essential", 1), "", "taken off the bar: no text")

-- A macro: by its index (GetMacroSpell) and as newer clients answer.
W.actions[64] = { macro = 5 }
V.macroSpells[5] = 1953
W.bindings.MULTIACTIONBAR1BUTTON4 = { "NUMPAD4" }
T.fire("ACTIONBAR_SLOT_CHANGED", 64)
V.set("Essential", { { id = 2, spell = 1953 } })
T.nextFrame()
T.eq(key("Essential", 1), "N4", "a macro that casts the spell gives its key")
W.actions[64] = { macro = 7, macroSpell = 1953 }
T.fire("ACTIONBAR_SLOT_CHANGED", 64)
T.nextFrame()
T.eq(key("Essential", 1), "N4", "also when the slot names the macro's spell")
V.macroSpells[5] = 2136
W.actions[64] = { macro = 5 }
T.fire("UPDATE_MACROS")
T.nextFrame()
T.eq(key("Essential", 1), "", "the macro changed to another spell: no text")
-- The spell found on an unbound slot, and a macro on a bound one.
W.actions[70] = { spell = 1953 }
V.macroSpells[5] = 1953
T.fire("UPDATE_MACROS")
T.nextFrame()
T.eq(key("Essential", 1), "N4", "on a slot with no key and in a bound macro: the macro's key")
W.actions[64], W.actions[70] = nil, nil
T.fire("ACTIONBAR_SLOT_CHANGED", 0)
T.nextFrame()
T.eq(key("Essential", 1), "", "nowhere: no text")

---------------------------------------------------------------------------
-- Kept between redraws: the viewers lay out again often
---------------------------------------------------------------------------
-- One spell with a key on bar 2, one on no bar (so the slots are read).
W.actions[61] = { spell = 133 }
W.bindings.MULTIACTIONBAR1BUTTON1 = { "SHIFT-1" }
T.fire("ACTIONBAR_SLOT_CHANGED", 61)
V.set("Essential", { { id = 1, spell = 133 }, { id = 2, spell = 1953 } })
T.nextFrame()
T.eq(key("Essential", 1), "S1", "drawn")
local calls = {}
local function counted(tbl, name, label)
    local real = tbl[name]
    tbl[name] = function(...)
        calls[label] = (calls[label] or 0) + 1
        return real(...)
    end
    return function() tbl[name] = real end
end
local undo = {
    counted(_G, "GetActionInfo", "slots"), counted(C_ActionBar, "FindSpellActionButtons", "find"),
    counted(_G, "GetBindingKey", "keys"), counted(C_Spell, "GetSpellName", "names"),
    counted(C_ActionBar, "GetActionBarPage", "page"), counted(ns.host, "SetFont", "fonts"),
}
local function reads(label) return calls[label] or 0 end
local function reset() calls = {} end
-- The game lays out again (a full aura update, say) five times.
for _ = 1, 5 do
    T.secure(function() V.viewers.Essential:RefreshLayout() end)
    T.nextFrame()
end
T.eq(reads("slots"), 0, "five layouts: no slot read again")
T.eq(reads("find"), 0, "no spell looked up again")
T.eq(reads("keys"), 0, "no binding read again")
T.eq(reads("names"), 0, "no spell name read again")
T.eq(reads("page"), 0, "bar 1's page not worked out again")
T.eq(reads("fonts"), 0, "and no font set again")
T.eq(key("Essential", 1), "S1", "the kept text is on the icon")
T.eq(key("Essential", 2), "", "and none on the other")
-- A binding or page change works the text out again, with the slots kept.
reset()
T.fire("UPDATE_BINDINGS")
T.nextFrame()
T.check(reads("find") > 0 and reads("keys") > 0, "a binding change works the keys out again")
T.eq(reads("slots"), 0, "with the slot read kept")
reset()
T.fire("UPDATE_SHAPESHIFT_FORM")
T.nextFrame()
T.eq(reads("page"), 1, "a form change: bar 1's page worked out once for all icons")
T.eq(reads("slots"), 0, "and the slots not read again")
-- A slot, a macro or the spells changing reads the slots again, once.
for _, e in ipairs({ "ACTIONBAR_SLOT_CHANGED", "UPDATE_MACROS", "SPELLS_CHANGED" }) do
    reset()
    T.fire(e)
    T.fire(e)
    T.nextFrame()
    T.eq(reads("slots"), Keys.LAST_SLOT, e .. ": the slots read again, once")
end
-- The theme changing sets the font again, once per label.
reset()
F.bus.Fire("THEME_CHANGED", F.theme)
T.nextFrame()
T.eq(key("Utility", 1), "C2", "(a label on the Utility viewer too)")
T.eq(reads("fonts"), 2, "a theme change sets each shown label's font again, once")
T.eq(reads("slots"), 0, "and reads nothing")
-- A wider icon: the text's room follows it, the size stays the row's (the
-- game's icons are a fixed size; Edit Mode scales the viewer).
reset()
V.items("Essential")[1]:SetSize(64, 64)
T.secure(function() V.viewers.Essential:RefreshData() end)
T.nextFrame()
T.eq(reads("fonts"), 0, "an icon's width changing sets no font")
T.eq((select(2, Keys.LabelOf(V.items("Essential")[1]).text:GetFont())), 14, "the row's size")
T.eq(Keys.LabelOf(V.items("Essential")[1]).text:GetWidth(), 60, "its room: the icon less 2 px each side")
V.items("Essential")[1]:SetSize(50, 50)
for _, fn in ipairs(undo) do fn() end

-- Outside a redraw nothing is kept: a slot changing with no event between
-- two looks (as while the helper is off) is seen at once.
Keys.Forget(true)
T.eq(Keys.TextFor(1953), "", "Blink on no bar")
W.actions[66] = { macro = 8, macroSpell = 1953 }
W.bindings.MULTIACTIONBAR1BUTTON6 = { "Z" }
T.eq(Keys.TextFor(1953), "Z", "put in a bound macro: seen by the next look")
W.actions[66] = nil
T.fire("ACTIONBAR_SLOT_CHANGED", 66)
T.nextFrame()

---------------------------------------------------------------------------
-- A secret spell ID keeps the cached text
---------------------------------------------------------------------------
W.actions[61] = { spell = 133 }
W.bindings.MULTIACTIONBAR1BUTTON1 = { "SHIFT-1" }
V.set("Essential", { { id = 1, spell = 133 }, { id = 9, spell = 122, secret = true } })
T.nextFrame()
T.eq(key("Essential", 1), "S1", "drawn")
T.eq(key("Essential", 2), "", "a spell secret from the start: nothing to keep, no text")
T.enterCombat()
V.secret("Essential", 1, true)
W.bindings.MULTIACTIONBAR1BUTTON1 = { "G" }
T.fire("UPDATE_BINDINGS")
T.nextFrame()
T.eq(key("Essential", 1), "S1", "its spell secret in combat: the icon keeps its last text")
V.secret("Essential", 1, false)
T.fire("UPDATE_BINDINGS")
T.nextFrame()
T.eq(key("Essential", 1), "G", "readable again: worked out again, in combat too")
T.leaveCombat()
T.eq(#W.secureCalls, 0, "no protected call from addon code")
noWrites("after drawing")

-- An error of ours never reaches the game's layout.
local errors = {}
_G.geterrorhandler = function() return function(e) errors[#errors + 1] = e end end
local realText = Keys.TextFor
Keys.TextFor = function() error("boom") end
V.set("Essential", { { id = 1, spell = 133 } })
T.nextFrame()
T.check(#errors >= 1, "an error goes to the error handler")
T.check(V.items("Essential")[1] ~= nil, "and the game's layout ran")
Keys.TextFor = realText

-- Switched off from the page: stops at once.
V.set("Essential", { { id = 1, spell = 133 } })
T.nextFrame()
T.eq(key("Essential", 1), "G", "on")
ns.host:GetDB().cooldownKeys = false
Keys.Listen()
T.eq(key("Essential", 1), "", "unticked: the text goes")
T.eq((Keys.Listening()), false, "and the events are unregistered")
V.set("Essential", { { id = 1, spell = 133 }, { id = 2, spell = 1953 } })
T.check(not Keys.Pending(), "the hooks stay, but queue nothing while off")
T.nextFrame()
T.eq(key("Essential", 1), "", "nothing drawn")
ns.host:GetDB().cooldownKeys = true
Keys.Listen()
T.nextFrame()
T.eq(key("Essential", 1), "G", "ticked again, drawn at once")
T.eq(hookCount[V.viewers.Essential].RefreshLayout, 1, "still hooked only once")

-- The settings page.
local toggle
for _, e in ipairs(F.settingsPages.QoL.options) do
    if e.key == "cooldownKeys" then toggle = e end
end
T.eq(toggle and toggle.label, "Show keys on the cooldown manager", "the helper's switch on the QoL page")
T.check(toggle.tip:find("%.$") and toggle.tip:find(F.NAME, 1, true), "its tip is a sentence and names the addon")

---------------------------------------------------------------------------
-- Fathom's bars
---------------------------------------------------------------------------
world({ cooldownKeys = true }, true)
spells()
local AB = W.addons.Fathom_ActionBars.ns
T.eq(F.Modules.state.ActionBars.status, "loaded", "Fathom's action bars on")
T.eq(AB.Which("bar1"), "fathom", "with Fathom's bar 1")
W.actions[15] = { spell = 120 }
W.actions[97] = { spell = 12051 }
W.actions[109] = { spell = 1953 }
W.bindings.ACTIONBUTTON3 = { "3" }
W.bindings.FATHOM_ACTIONBAR9BUTTON1 = { "F1" }
W.bindings.FATHOM_ACTIONBAR10BUTTON1 = { "CTRL-F" }
V.set("Essential", { { id = 4, spell = 120 }, { id = 5, spell = 12051 }, { id = 2, spell = 1953 } })
T.nextFrame()
T.eq(key("Essential", 1), "", "Fathom's bar 1 on page 1: slot 15 isn't shown")
T.eq(key("Essential", 2), "", "bar 9 off: its key does nothing, so no text")
T.eq(key("Essential", 3), "", "bar 10 off too")

-- Bar 1's page from its header, as its page driver sets it.
local header = AB.bars.bar1.header
T.secure(function() header:SetAttribute("page", 2) end)
T.check(Keys.Pending(), "the header's page changing queues a redraw")
T.nextFrame()
T.eq(key("Essential", 1), "3", "Fathom's bar 1 on page 2: slot 15 is button 3")
T.secure(function() header:SetAttribute("page", 9) end)
T.nextFrame()
T.eq(key("Essential", 2), "", "page 9 (a form): slot 97 is bar 1's button 1, with no key yet")
W.bindings.ACTIONBUTTON1 = { "1" }
T.fire("UPDATE_BINDINGS")
T.nextFrame()
T.eq(key("Essential", 2), "1", "bound: slot 97 shows bar 1's key in the form")
T.secure(function() header:SetAttribute("page", 1) end)
T.nextFrame()
T.eq(key("Essential", 1), "", "back to page 1")

-- Bars 9 and 10 switched on.
AB.SetWhich("bar9", "fathom")
AB.SetWhich("bar10", "fathom")
T.fire("UPDATE_BINDINGS") -- the client sends it as the override bindings change
T.nextFrame()
T.eq(key("Essential", 2), "F1", "bar 9 on: slot 97 is its first button")
T.eq(key("Essential", 3), "CF", "bar 10 on: slot 109 is its first button")
T.secure(function() header:SetAttribute("page", 9) end)
T.nextFrame()
T.eq(key("Essential", 2), "1", "in the form, bar 1's key comes first")
W.bindings.ACTIONBUTTON1 = nil
T.fire("UPDATE_BINDINGS")
T.nextFrame()
T.eq(key("Essential", 2), "F1", "bar 1's button unbound: bar 9's key")
AB.SetWhich("bar10", "game")
T.fire("UPDATE_BINDINGS")
T.nextFrame()
T.eq(key("Essential", 3), "", "bar 10 off again: no text")
noWrites("with Fathom's bars")
T.eq(#W.secureCalls, 0, "no protected call from addon code")

-- Started in combat (a /reload, or ticked): the hook on Fathom's bar 1
-- header waits for combat to end, and nothing is kept until then.
world({ cooldownKeys = true }, true, true)
spells()
AB = W.addons.Fathom_ActionBars.ns
header = AB.bars.bar1.header
W.actions[15] = { spell = 120 }
W.bindings.ACTIONBUTTON3 = { "3" }
V.set("Essential", { { id = 4, spell = 120 } })
T.nextFrame()
T.eq(key("Essential", 1), "", "in combat, page 1: slot 15 isn't shown")
T.eq(rawget(header, "hooks").OnAttributeChanged, nil, "the header isn't hooked in combat")
T.secure(function() header:SetAttribute("page", 2) end)
T.check(not Keys.Pending(), "a page change with no hook queues nothing")
T.secure(function() V.viewers.Essential:RefreshLayout() end)
T.nextFrame()
T.eq(key("Essential", 1), "3", "but no text was kept: the next layout shows the new page's key")
T.leaveCombat()
T.check(rawget(header, "hooks").OnAttributeChanged ~= nil, "combat over: the header is hooked")
T.check(Keys.Pending(), "and a redraw queued")
T.nextFrame()
T.eq(key("Essential", 1), "3", "drawn")
T.secure(function() header:SetAttribute("page", 1) end)
T.check(Keys.Pending(), "now a page change queues a redraw")
T.nextFrame()
T.eq(key("Essential", 1), "", "and the key follows the page")
local finds = V.findCalls
T.secure(function() V.viewers.Essential:RefreshLayout() end)
T.nextFrame()
T.eq(V.findCalls, finds, "with the header hooked, the text is kept again")
T.enterCombat()
T.leaveCombat()
T.eq(#rawget(header, "hooks").OnAttributeChanged, 1, "hooked once")

---------------------------------------------------------------------------
-- Key text size, per row
---------------------------------------------------------------------------
world({ cooldownKeys = true })
spells()
local function fontSize(which, i)
    local f = Keys.LabelOf(V.items(which)[i])
    return f and (select(2, f.text:GetFont()))
end
local function setSize(row, v)
    ns.host:GetDB().cooldownKeysSize[row] = v
    F.settingsPages.QoL.onChange(ns.host, "cooldownKeysSize." .. row, v)
end
local sizes = ns.host:GetDB().cooldownKeysSize
T.eq(sizes.essential, 14, "Essential row: 14 by default, its size before the setting")
T.eq(sizes.utility, 8, "Utility row: 8 by default, its size before the setting")
local LIMIT = { essential = 20, utility = 12 }
for row, most in pairs(LIMIT) do
    local lim = ns.LIMITS["cooldownKeysSize." .. row]
    T.check(lim and lim[1] == 6 and lim[2] == most and lim[3] == true, row .. ": 6 to " .. most .. ", whole numbers")
end
T.eq(ns.host.lateLimits, nil, "declared up front")
W.actions[61] = { spell = 133 }
W.bindings.MULTIACTIONBAR1BUTTON1 = { "SHIFT-1" }
W.actions[62] = { spell = 2136 }
W.bindings.MULTIACTIONBAR1BUTTON2 = { "CTRL-2" }
V.set("Essential", { { id = 1, spell = 133 } })
V.set("Utility", { { id = 10, spell = 2136 } })
T.nextFrame()
T.eq(fontSize("Essential", 1), 14, "by default 14 on the Essential icons, as before")
T.eq(fontSize("Utility", 1), 8, "and 8 on the Utility icons, as before")
local essLabel = Keys.LabelOf(V.items("Essential")[1]).text
local utilLabel = Keys.LabelOf(V.items("Utility")[1]).text
T.eq(essLabel:GetWidth(), 46, "the Essential text's room: 50 px less 2 each side")
T.eq(utilLabel:GetWidth(), 26, "the Utility text's room: 30 px less 2 each side")
T.eq(essLabel.wordWrap, false, "one line, no wrap")

-- Every step from 6 to the row's most draws a new size: no dead stops.
for row, most in pairs(LIMIT) do
    local which = row == "essential" and "Essential" or "Utility"
    local last
    for v = 6, most do
        setSize(row, v)
        T.nextFrame()
        local got = fontSize(which, 1)
        T.eq(got, v, which .. " at " .. v)
        T.check(got ~= last, which .. " at " .. v .. ": a change from the step before")
        last = got
    end
end
-- The largest still fits a three-character key: JetBrains Mono's glyphs
-- are 0.6 of the size wide, plus about 2 px of outline.
T.check(3 * 0.6 * 20 + 2 <= 46, "\"CS1\" at 20 fits the Essential icon")
T.check(3 * 0.6 * 12 + 2 <= 26, "\"CS1\" at 12 fits the Utility icon")
T.check(3 * 0.6 * 21 + 2 <= 46 and 3 * 0.6 * 14 + 2 > 26, "(Utility's 12 is its largest that fits)")

-- A change queues one redraw; only that row's text changes.
setSize("essential", 14)
setSize("utility", 8)
T.nextFrame()
setSize("essential", 18)
T.check(Keys.Pending(), "a size change queues a redraw")
T.nextFrame()
T.eq(fontSize("Essential", 1), 18, "Essential at 18")
T.eq(fontSize("Utility", 1), 8, "Utility unchanged")
T.eq(key("Essential", 1), "S1", "the text itself unchanged")

-- In combat: drawn too, only Fathom's own font strings, no protected call.
T.enterCombat()
setSize("utility", 11)
T.nextFrame()
T.eq(fontSize("Utility", 1), 11, "in combat: drawn at the next frame")
T.leaveCombat()
T.eq(#W.secureCalls, 0, "no protected call")
noWrites("after a size change")

-- A theme change keeps the row's size.
F.bus.Fire("THEME_CHANGED", F.theme)
T.nextFrame()
T.eq(fontSize("Essential", 1), 18, "a theme change keeps 18")

-- With the helper off, a size change queues nothing and draws nothing.
ns.host:GetDB().cooldownKeys = false
Keys.Listen()
setSize("essential", 14)
T.check(not Keys.Pending(), "off: a size change queues nothing")
ns.host:GetDB().cooldownKeys = true
Keys.Listen()
T.nextFrame()
T.eq(fontSize("Essential", 1), 14, "ticked again: drawn at the size set meanwhile")

-- The settings page: under the helper's switch, indented, greyed while it is off.
local opts = F.settingsPages.QoL.options
local at
for i, e in ipairs(opts) do if e.key == "cooldownKeys" then at = i end end
for n, row in ipairs({ "essential", "utility" }) do
    local e = opts[at + n]
    T.eq(e.key, "cooldownKeysSize." .. row, row .. ": right under the helper's switch")
    T.eq(e.type, "slider", row .. ": a slider")
    T.eq(e.indent, 16, row .. ": indented")
    T.eq(e.step, 1, row .. ": steps of 1")
    T.eq(e.format, "%d", row .. ": a plain number")
    T.eq(e.min, 6, row .. ": from 6")
    T.eq(e.max, LIMIT[row], row .. ": to " .. LIMIT[row])
    T.check(type(e.tip) == "string" and e.tip:find("%.$"), row .. ": its tip is a sentence")
    T.check(e.enabledWhen(), row .. ": on with the helper")
    ns.host:GetDB().cooldownKeys = false
    T.check(not e.enabledWhen(), row .. ": greyed with the helper off")
    T.eq(e.whyNot, "Tick Show keys on the cooldown manager first.", row .. ": and says why")
    ns.host:GetDB().cooldownKeys = true
end

-- Saved settings from before the setting (no cooldownKeysSize table): the
-- defaults, and a first drag of the page's own slider writes and draws.
world({ cooldownKeys = true, dialogKey = false })
spells()
T.eq(rawget(W.sv.FathomDB.global.QoL, "cooldownKeysSize"), nil, "(saved with no size table)")
W.actions[61] = { spell = 133 }
W.bindings.MULTIACTIONBAR1BUTTON1 = { "SHIFT-1" }
V.set("Essential", { { id = 1, spell = 133 } })
T.nextFrame()
T.eq(fontSize("Essential", 1), 14, "no size table: drawn at the default")
SlashCmdList.FATHOM("")
F.OpenOptions("QoL")
local function findText(frame, words)
    for _, child in ipairs(frame.children) do
        if child.text and tostring(child.text):find(words, 1, true) then return child end
        local found = findText(child, words)
        if found then return found end
    end
end
local row = findText(_G.FathomOptionsWindow, "Key text size, Essential row")
T.check(row ~= nil, "the slider is on the Quality of life page")
local widget = row:GetParent()
T.eq(widget.slider.value, 14, "it shows the default")
widget.slider.scripts.OnValueChanged(widget.slider, 17.4)
T.eq(ns.host:GetDB().cooldownKeysSize.essential, 17, "a first drag writes the setting, snapped to a whole size")
T.eq(ns.host:GetDB().cooldownKeysSize.utility, 8, "the other row keeps its default")
T.check(Keys.Pending(), "and queues a redraw")
T.nextFrame()
T.eq(fontSize("Essential", 1), 17, "drawn at the new size")

-- Out-of-range stored values (a hand-edited file, an import) are clamped
-- before anything is drawn.
world({ cooldownKeys = true, cooldownKeysSize = { essential = 99, utility = 1 } })
spells()
T.eq(ns.host:GetDB().cooldownKeysSize.essential, 20, "too big: clamped to 20")
T.eq(ns.host:GetDB().cooldownKeysSize.utility, 6, "too small: clamped to 6")
W.actions[61] = { spell = 133 }
W.bindings.MULTIACTIONBAR1BUTTON1 = { "SHIFT-1" }
W.actions[62] = { spell = 2136 }
W.bindings.MULTIACTIONBAR1BUTTON2 = { "CTRL-2" }
V.set("Essential", { { id = 1, spell = 133 } })
V.set("Utility", { { id = 10, spell = 2136 } })
T.nextFrame()
T.eq(fontSize("Essential", 1), 20, "drawn at 20")
T.eq(fontSize("Utility", 1), 6, "drawn at 6")
-- And a value put out of range after load is kept in range when drawn.
ns.host:GetDB().cooldownKeysSize.utility = 40
T.eq(Keys.SizeFor("UtilityCooldownViewer"), 12, "read within its limits")

T.done("qol_cooldownkeys")
