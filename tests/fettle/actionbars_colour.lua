-- Action bars: range and usable colouring, cooldown numbers (roadmap 2.7).
-- Range, usable and out-of-mana booleans may be secret on WoW Forever: they
-- reach the widgets through the FromBoolean setters, and Lua branches on
-- one only after the secret check says it is plain. Everything is driven
-- by events (no OnUpdate).
local T = dofile("tests/lib/wow.lua")
local Secret = T.Secret
_G.GameTooltip = T.newObject("GameTooltip", "GameTooltip")
T.world.actions[1] = { texture = 136207 }
T.world.actions[2] = { texture = 135940 }
T.world.actions[61] = { texture = 136224 }
T.world.bindings.ACTIONBUTTON1 = { "1" }
T.world.forms[1] = { texture = 2001, active = true, spellID = 768 }
T.world.petActions[1] = { name = "Attack", texture = 1, active = true }
T.addon("Fettle_ActionBars")
local F = T.loadAddon("Fettle", { modulesOn = true })
T.login()
local ns = T.world.addons.Fettle_ActionBars.ns
local bars = ns.bars
local page = F.settingsPages.ActionBars
local db = ns.host:GetDB()
local function set(key, v)
    db[key] = v
    page.onChange(ns.host, key, v)
end

local btn1, btn2 = bars.bar1.buttons[1], bars.bar1.buttons[2]
local b1 = btn1.frame
local function rgb(region) return region.color[1], region.color[2], region.color[3] end

-- Defaults: all on, range in red on the icon.
T.eq(db.range, "icon", "out of range: red icon by default")
T.eq(db.usable, true, "usable colouring on by default")
T.eq(db.cooldownNumbers, true, "cooldown numbers on by default")

-- Nothing polls: no OnUpdate on any action button or its pieces.
T.eq(T.nextFrame(), 0, "no OnUpdate runs")

---------------------------------------------------------------------------
-- Range checks: switched on for the slots shown with an action, once
---------------------------------------------------------------------------
T.eq(T.world.rangeChecks[1], true, "range checks on for slot 1")
T.eq(T.world.rangeChecks[61], true, "and bar 2's slot 61")
T.eq(T.world.rangeChecks[3], nil, "not for an empty slot")
local enables = 0
local realEnable = C_ActionBar.EnableActionRangeCheck
C_ActionBar.EnableActionRangeCheck = function(...) enables = enables + 1 return realEnable(...) end
bars.bar1:Update()
T.eq(enables, 0, "a slot's range check is switched on once, not on every redraw")
C_ActionBar.EnableActionRangeCheck = realEnable
-- Paged to a new slot: that slot is switched on too.
T.world.actions[25] = { texture = 7 }
b1:SetAttribute("action", 25)
btn1:UpdatePage()
T.eq(T.world.rangeChecks[25], true, "a page's new slot gets range checks")
b1:SetAttribute("action", 1)
btn1:UpdatePage()

---------------------------------------------------------------------------
-- Usable and out of mana, plain
---------------------------------------------------------------------------
T.eq(select(1, rgb(b1.icon)), 1, "usable: the icon is white")
T.eq(btn1.mana.alpha, 0, "no blue")
T.fire("ACTION_USABLE_CHANGED", { { slot = 1, usable = false, noMana = false } })
T.eq(b1.icon.color[1], 0.4, "not usable: grey at once, from the event's own values")
T.eq(btn1.mana.alpha, 0, "not blue")
T.eq(btn2.frame.icon.color[1], 1, "another slot untouched")
T.fire("ACTION_USABLE_CHANGED", { { slot = 1, usable = false, noMana = true } })
T.eq(btn1.mana.alpha, 1, "out of mana: the blue copy of the icon shows")
T.eq(btn1.mana.texture, 136207, "the copy is the icon")
T.eq(btn1.mana.color[3], 1, "and blue")
T.check(btn1.mana.color[1] < 1, "blue, not white")
T.fire("ACTION_USABLE_CHANGED", { { slot = 1, usable = true, noMana = true } })
T.eq(b1.icon.color[1], 1, "plainly usable wins, as on the game's buttons")
T.eq(btn1.mana.alpha, 0, "and no blue")

-- A usable change the event can't say which slot it was for: every button
-- is read again, at the next frame.
T.world.actions[1].usable, T.world.actions[1].noMana = false, true
T.fire("ACTION_USABLE_CHANGED", Secret.new({ { slot = 1, usable = false, noMana = true } }))
T.eq(btn1.mana.alpha, 0, "a secret list: nothing read from it")
T.check(ns.RedrawPending(), "a redraw is queued")
T.nextFrame()
T.eq(b1.icon.color[1], 0.4, "and the next frame reads usable for every button")
T.eq(btn1.mana.alpha, 1, "out of mana too")
T.world.actions[1].usable, T.world.actions[1].noMana = nil, nil
T.fire("ACTION_USABLE_CHANGED", { { slot = Secret.new(1), usable = true, noMana = false } })
T.nextFrame()
T.eq(b1.icon.color[1], 1, "a secret slot: read again, never used as a key")
T.fire("ACTION_USABLE_CHANGED", { Secret.new({ slot = 1 }) })
T.nextFrame()
T.check(true, "a secret entry is no error")

---------------------------------------------------------------------------
-- Usable and out of mana, secret
---------------------------------------------------------------------------
T.world.strictIsSecret = true
local unhook = Secret.strictNil("Fettle_ActionBars/[%w]+%.lua$")
local ok, why = pcall(function()
    T.fire("ACTION_USABLE_CHANGED", { { slot = 1, usable = Secret.new(false), noMana = Secret.new(false) } })
end)
T.check(ok, "secret usable: no error: " .. tostring(why))
T.check(b1.icon.secretAspects.VertexColor, "secret usable: the icon's colour from SetVertexColorFromBoolean")
T.eq(b1.icon.color[1], 0.4, "grey")
T.check(btn1.mana.secretAspects.Alpha, "secret noMana: the blue copy's alpha from SetAlphaFromBoolean")
T.eq(btn1.mana.alpha, 0, "not blue")
T.fire("ACTION_USABLE_CHANGED", { { slot = 1, usable = Secret.new(false), noMana = Secret.new(true) } })
T.eq(btn1.mana.alpha, 1, "both secret, out of mana: blue over grey")
T.fire("ACTION_USABLE_CHANGED", { { slot = 1, usable = Secret.new(true), noMana = Secret.new(false) } })
T.eq(b1.icon.color[1], 1, "both secret, usable: white")
T.eq(btn1.mana.alpha, 0, "and no blue")
-- Read from the API, secret (a full redraw).
T.world.actions[1].usable, T.world.actions[1].noMana = Secret.new(false), Secret.new(true)
ok, why = pcall(function() btn1:Update() end)
T.check(ok, "secret IsUsableAction on a redraw: no error: " .. tostring(why))
T.eq(b1.icon.color[1], 0.4, "grey")
T.eq(btn1.mana.alpha, 1, "blue")
T.world.actions[1].usable, T.world.actions[1].noMana = nil, nil
btn1:Update()
T.eq(b1.icon.color[1], 1, "a plain answer again: white")

---------------------------------------------------------------------------
-- Range
---------------------------------------------------------------------------
-- What shows of a red copy: its alpha times its vertex colour's alpha
-- (the game multiplies them).
local function red(r) return r.alpha * ((r.color and r.color[4]) or 1) end
local icon1, key1 = btn1.rangeIcon, btn1.rangeKey
T.eq(red(icon1), 0, "no target: range not checked, nothing red")
T.fire("ACTION_RANGE_CHECK_UPDATE", 1, false, true)
T.eq(red(icon1), 1, "out of range: a red icon")
T.eq(icon1.texture, 136207, "the icon's copy")
T.eq(icon1.color[1], 0.9, "red")
T.eq(red(key1), 0, "not the key text")
T.eq(red(btn2.rangeIcon), 0, "another slot untouched")
T.fire("ACTION_RANGE_CHECK_UPDATE", 1, true, true)
T.eq(red(icon1), 0, "in range: not red")
T.fire("ACTION_RANGE_CHECK_UPDATE", 1, false, false)
T.eq(red(icon1), 0, "range not checked: not red, whatever inRange says")
-- Secret payload.
ok, why = pcall(T.fire, "ACTION_RANGE_CHECK_UPDATE", 1, Secret.new(false), Secret.new(true))
T.check(ok, "secret range: no error: " .. tostring(why))
T.check(icon1.secretAspects.VertexColor, "secret checksRange: the vertex colour's alpha from SetVertexColorFromBoolean")
T.check(icon1.secretAspects.Alpha, "secret inRange: the red icon's alpha from SetAlphaFromBoolean")
T.eq(red(icon1), 1, "checked and out of range: red")
T.fire("ACTION_RANGE_CHECK_UPDATE", 1, Secret.new(true), Secret.new(true))
T.eq(red(icon1), 0, "checked and in range: not red")
T.fire("ACTION_RANGE_CHECK_UPDATE", 1, Secret.new(false), Secret.new(false))
T.eq(red(icon1), 0, "not checked, though inRange says false: not red")
T.fire("ACTION_RANGE_CHECK_UPDATE", 1, Secret.new(false), true)
T.eq(red(icon1), 1, "plain checked, secret out of range: red")
-- A secret slot: every button reads its range again at the next frame.
T.world.actions[1].inRange = Secret.new(true)
ok, why = pcall(T.fire, "ACTION_RANGE_CHECK_UPDATE", Secret.new(1), false, true)
T.check(ok, "a secret slot: no error: " .. tostring(why))
T.nextFrame()
T.eq(red(icon1), 0, "read again: secret in range, not red")
T.world.actions[1].inRange = Secret.new(false)
btn1:Update()
T.eq(red(icon1), 1, "a redraw reads a secret out of range: red")
T.world.actions[1].inRange = nil
btn1:Update()
T.eq(red(icon1), 0, "no target: range can't be checked, not red")
unhook()
T.world.strictIsSecret = false

-- The ACTION_RANGE_CHECK_UPDATE client reads range on a new target only
-- through that event (PLAYER_TARGET_CHANGED is for older clients).
T.nextFrame()
T.fire("PLAYER_TARGET_CHANGED")
T.check(not ns.RedrawPending(), "a new target reads nothing where the range event registers")

-- Bar 1 paged: an event for the slot it left leaves it alone; one for its
-- new slot draws it.
T.world.actions[25] = { texture = 7 }
b1:SetAttribute("action", 25)
btn1:UpdatePage()
T.fire("ACTION_RANGE_CHECK_UPDATE", 1, false, true)
T.eq(red(icon1), 0, "paged away: an event for the old slot leaves the button alone")
T.fire("ACTION_USABLE_CHANGED", { { slot = 1, usable = false, noMana = true } })
T.eq(b1.icon.color[1], 1, "and a usable change for it too")
T.fire("ACTION_RANGE_CHECK_UPDATE", 25, false, true)
T.eq(red(icon1), 1, "an event for the new slot draws it")
b1:SetAttribute("action", 1)
btn1:UpdatePage()
T.world.actions[25] = nil

-- Red key text instead of the icon.
T.world.actions[1].inRange = false
set("range", "hotkey")
T.eq(red(key1), 1, "red key text")
T.eq(key1.text, b1.hotkey.text, "the key text's copy")
T.eq(key1.text, "1", "the binding")
T.eq(red(icon1), 0, "and no red icon")
-- On a font string the vertex colour is the text colour (the mock keeps
-- one colour for both, as the client): the "checked" alpha must keep it red.
local function isBad(fs, label)
    local r, g, b = ns.host:Color("bad")
    T.eq(fs.textColor[1], r, label .. ": red")
    T.eq(fs.textColor[2], g, label .. ": red (green part)")
    T.eq(fs.textColor[3], b, label .. ": red (blue part)")
end
isBad(key1, "plain out of range")
T.eq(key1.textColor[4], 1, "and opaque")
T.fire("ACTION_RANGE_CHECK_UPDATE", 1, Secret.new(false), Secret.new(true))
isBad(key1, "secret checked, out of range")
T.check(key1.secretAspects.VertexColor, "secret checksRange: from SetVertexColorFromBoolean")
T.eq(red(key1), 1, "shown")
T.fire("ACTION_RANGE_CHECK_UPDATE", 1, Secret.new(false), Secret.new(false))
isBad(key1, "secret not checked")
T.eq(red(key1), 0, "clear")
T.fire("ACTION_RANGE_CHECK_UPDATE", 1, false, true)
-- A theme with another "bad" colour: the red key text follows at once.
F.Themes.Set("neutral")
isBad(key1, "after a theme change")
T.eq(red(key1), 1, "still shown")
T.fire("ACTION_RANGE_CHECK_UPDATE", 1, Secret.new(false), Secret.new(true))
isBad(key1, "after a theme change, secret")
set("range", "off")
T.eq(red(key1) + red(icon1), 0, "off: nothing red")
T.fire("ACTION_RANGE_CHECK_UPDATE", 1, false, true)
T.eq(red(key1) + red(icon1), 0, "and the event draws nothing")
set("range", "icon")
T.eq(red(icon1), 1, "back on: red icon at once")

-- Layering: the red icon draws over the icon and the blue copy, but under
-- the key text, count, macro name and the hover, pushed and checked
-- textures, and under the cooldown swipe (with its numbers).
local order = T.drawOrder
T.check(order(icon1) > order(b1.icon), "red over the icon")
T.check(order(icon1) > order(btn1.mana), "and over the blue copy")
for _, k in ipairs({ "hotkey", "count", "macro" }) do
    T.check(order(icon1) < order(b1[k]), "red icon under the " .. k .. " text")
end
for _, k in ipairs({ "highlight", "pushed", "checked" }) do
    T.check(order(icon1) < order(btn1[k]), "red icon under the " .. k .. " texture")
end
T.check(order(b1.cooldown) > order(icon1), "the cooldown swipe over the red icon")
T.check(order(b1.cooldown) > order(key1), "and over the red key text")
T.check(order(b1.cooldown:GetCountdownFontString()) > order(icon1), "its numbers too")
T.check(order(key1) > order(b1.hotkey), "the red key text over the key text")
T.eq(icon1.parent, b1, "the red icon is the button's own region")
T.world.actions[1].inRange = nil
btn1:Update()
T.world.actions[1].inRange = nil
btn1:Update()

-- Usable colouring off.
T.world.actions[1].usable = false
btn1:Update()
T.eq(b1.icon.color[1], 0.4, "grey")
set("usable", false)
T.eq(b1.icon.color[1], 1, "usable colouring off: white")
T.fire("ACTION_USABLE_CHANGED", { { slot = 1, usable = false, noMana = true } })
T.eq(b1.icon.color[1], 1, "and stays white")
T.eq(btn1.mana.alpha, 0, "never blue")
set("usable", true)
T.eq(b1.icon.color[1], 0.4, "back on: grey at once")
T.world.actions[1].usable = nil
btn1:Update()

-- An empty slot: no colours.
T.world.actions[2] = nil
T.fire("ACTIONBAR_SLOT_CHANGED", 2)
T.nextFrame()
T.fire("ACTION_RANGE_CHECK_UPDATE", 2, false, true)
T.eq(red(btn2.rangeIcon), 0, "an empty slot: nothing red")
T.eq(btn2.mana.alpha, 0, "nor blue")

-- The pet and stance bars have no range or usable colouring; a setting
-- change reaching them is no error.
ok, why = pcall(set, "range", "hotkey")
T.check(ok, "pet and stance buttons take the setting change: " .. tostring(why))
set("range", "icon")

---------------------------------------------------------------------------
-- In combat: nothing protected, no polling
---------------------------------------------------------------------------
T.enterCombat()
local calls = #T.world.secureCalls
T.fire("ACTION_RANGE_CHECK_UPDATE", 1, Secret.new(false), Secret.new(true))
T.fire("ACTION_USABLE_CHANGED", { { slot = 1, usable = Secret.new(false), noMana = Secret.new(true) } })
T.fire("ACTION_USABLE_CHANGED", Secret.new({}))
T.nextFrame() -- the shared once-per-frame flush draws what the events marked
T.eq(T.nextFrame(), 0, "in combat: nothing runs after it (no polling)")
T.eq(#T.world.secureCalls, calls, "no protected calls in combat")
T.leaveCombat()

---------------------------------------------------------------------------
-- Cooldown numbers: the game's own countdown on the swipe
---------------------------------------------------------------------------
T.eq(b1.cooldown.hideCountdownNumbers, false, "countdown numbers shown")
T.eq(b1.cooldown.minimumCountdownDuration, 1500, "none for the global cooldown")
local fs = b1.cooldown:GetCountdownFontString()
T.eq(fs.font[2], 14, "sized from the button (36 px)")
T.eq(fs.font[3], "OUTLINE", "outlined")
T.eq(bars.pet.buttons[1].frame.cooldown.hideCountdownNumbers, false, "the pet bar's too")
T.eq(bars.stance.buttons[1].frame.cooldown.hideCountdownNumbers, false, "and the stance bar's")
db.bar1.size = 50
page.onChange(ns.host, "bar1.size", 50)
T.eq(fs.font[2], 20, "bigger buttons, bigger numbers")
db.bar1.size = 36
page.onChange(ns.host, "bar1.size", 36)
set("cooldownNumbers", false)
T.eq(b1.cooldown.hideCountdownNumbers, true, "numbers can be turned off")
T.eq(bars.bar2.buttons[1].frame.cooldown.hideCountdownNumbers, true, "on every bar")
T.eq(bars.pet.buttons[1].frame.cooldown.hideCountdownNumbers, true, "pet too")
F.Themes.Set("neutral")
T.eq(b1.cooldown.hideCountdownNumbers, true, "a theme change keeps them off")
set("cooldownNumbers", true)
T.eq(b1.cooldown.hideCountdownNumbers, false, "and on again")
-- A secret cooldown still never reaches a time setter (the numbers are
-- the widget's own, from what it was given).
T.world.actions[1].cooldown = { Secret.new(60), Secret.new(8) }
ok, why = pcall(function()
    T.fire("ACTIONBAR_UPDATE_COOLDOWN")
    T.nextFrame()
end)
T.check(ok, "secret cooldown: no error: " .. tostring(why))
T.check(not b1.cooldown.secretAspects.Cooldown, "no secret given to the cooldown")

---------------------------------------------------------------------------
-- Settings page: the three settings, in the All bars section
---------------------------------------------------------------------------
local section, found = nil, {}
for _, e in ipairs(page.options) do
    if e.type == "tab" then section = e.text end
    if e.key == "range" or e.key == "usable" or e.key == "cooldownNumbers" or e.key == "showEmpty" then
        found[e.key] = section
    end
end
T.eq(found.range, "All bars", "Out of range in All bars")
T.eq(found.usable, "All bars", "Grey when unusable in All bars")
T.eq(found.cooldownNumbers, "All bars", "Cooldown numbers in All bars")
T.eq(found.showEmpty, "All bars", "with Show empty buttons")
for _, e in ipairs(page.options) do
    if e.key == "range" then
        T.eq(e.type, "dropdown", "range is a choice")
        T.eq(#e.choices, 3, "icon, key text or off")
    end
end

-- Profiles: a new profile has the defaults.
F.DB.CreateProfile("Second")
F.DB.char.override = "Second"
F.SetProfileChanged()
T.eq(ns.host:GetDB().range, "icon", "new profile: red icon")
F.DB.char.override = nil
F.SetProfileChanged()

---------------------------------------------------------------------------
-- The game's buttons switching range checks off (Forever's
-- ActionBarButtonRangeCheckFrameMixin:UnregisterFrame, from OnHide): Fettle
-- switches its slots on again, and keeps getting range events.
---------------------------------------------------------------------------
T.reset()
_G.GameTooltip = T.newObject("GameTooltip", "GameTooltip")
_G.MainActionBar = T.newObject("Frame", "MainActionBar", UIParent)
for i = 1, 12 do
    local gb = T.newObject("CheckButton", "ActionButton" .. i, _G.MainActionBar)
    -- The game's own script: hiding unregisters the slot's range check.
    gb:SetScript("OnHide", function() C_ActionBar.EnableActionRangeCheck(i, false) end)
    gb:SetScript("OnShow", function() C_ActionBar.EnableActionRangeCheck(i, true) end)
end
-- Bar 6 (the game's by default): its buttons, slots 145 to 156.
_G.MultiBar5 = T.newObject("Frame", "MultiBar5", UIParent)
for i = 1, 12 do
    local gb = T.newObject("CheckButton", "MultiBar5Button" .. i, _G.MultiBar5)
    gb:SetScript("OnHide", function() C_ActionBar.EnableActionRangeCheck(144 + i, false) end)
end
T.world.actions[145] = { texture = 9 }
T.world.actions[1] = { texture = 136207 }
T.addon("Fettle_ActionBars")
F = T.loadAddon("Fettle", { modulesOn = true })
T.login()
ns = T.world.addons.Fettle_ActionBars.ns
btn1 = ns.bars.bar1.buttons[1]
-- The client sends range events only for slots whose check is on.
local function rangeEvent(slot, inRange, checks)
    if T.world.rangeChecks[slot] then T.fire("ACTION_RANGE_CHECK_UPDATE", slot, inRange, checks) end
end
T.check(not _G.ActionButton1:IsShown() or _G.MainActionBar.parent ~= UIParent, "the game's bar 1 is hidden")
-- The game's buttons hid (switching slot 1 off) after Fettle's bars were
-- drawn while the module loaded; entering the world drew them again.
T.nextFrame()
T.eq(T.world.rangeChecks[1], true, "slot 1's check on after the game's buttons hid at load")
rangeEvent(1, false, true)
T.eq(red(btn1.rangeIcon), 1, "and Fettle's button gets range events")
-- Later: the game shows and hides its button again (Edit Mode, a vehicle).
rangeEvent(1, true, true)
T.secure(function()
    _G.ActionButton1:Show()
    _G.ActionButton1:Hide()
end)
T.eq(T.world.rangeChecks[1], false, "a later hide switches it off again")
T.nextFrame()
T.eq(T.world.rangeChecks[1], true, "and Fettle on again")
rangeEvent(1, false, true)
T.eq(red(btn1.rangeIcon), 1, "range events still come")
-- A page change: the new slot is switched on even if it was on before and
-- the game switched it off since.
T.world.actions[25] = { texture = 7 }
local b1r = btn1.frame
b1r:SetAttribute("action", 25)
btn1:UpdatePage()
T.eq(T.world.rangeChecks[25], true, "page 3: slot 25 on")
C_ActionBar.EnableActionRangeCheck(25, false)
b1r:SetAttribute("action", 1)
btn1:UpdatePage()
-- "Both" for bar 6: the game's buttons stay, and hiding on their own (a
-- vehicle, Edit Mode) switches the slot off; Fettle switches it on again.
ns.SetWhich("bar6", "both")
T.nextFrame()
T.eq(T.world.rangeChecks[145], true, "bar 6 shown: slot 145 on")
T.secure(function() _G.MultiBar5Button1:Hide() end)
T.eq(T.world.rangeChecks[145], false, "the game's bar 6 button hid: off")
T.nextFrame()
T.eq(T.world.rangeChecks[145], true, "and Fettle's bar 6 switched it on again")
local hooks = #(_G.MultiBar5Button1.hooks.OnHide or {})
ns.SetWhich("bar6", "game")
ns.SetWhich("bar6", "both")
T.eq(#(_G.MultiBar5Button1.hooks.OnHide or {}), hooks, "each game button hooked once")
T.enterCombat()
ns.SetWhich("bar6", "game")
ns.SetWhich("bar6", "both")
T.eq(#T.world.secureCalls, 0, "no protected calls in combat")
T.leaveCombat()
b1r:SetAttribute("action", 25)
btn1:UpdatePage()
T.eq(T.world.rangeChecks[25], true, "back to page 3: slot 25 on again")
b1r:SetAttribute("action", 1)
btn1:UpdatePage()

---------------------------------------------------------------------------
-- Older clients: no ACTION_RANGE_CHECK_UPDATE or ACTION_USABLE_CHANGED
---------------------------------------------------------------------------
T.reset()
T.world.unknownEvents = { ACTION_RANGE_CHECK_UPDATE = true, ACTION_USABLE_CHANGED = true }
_G.GameTooltip = T.newObject("GameTooltip", "GameTooltip")
T.world.actions[1] = { texture = 136207 }
T.addon("Fettle_ActionBars")
F = T.loadAddon("Fettle", { modulesOn = true })
T.login()
ns = T.world.addons.Fettle_ActionBars.ns
btn1 = ns.bars.bar1.buttons[1]
T.world.actions[1].inRange = false
T.fire("PLAYER_TARGET_CHANGED")
T.nextFrame()
T.eq(red(btn1.rangeIcon), 1, "a new target reads range again")
T.world.actions[1].usable = false
T.fire("ACTIONBAR_UPDATE_USABLE")
T.nextFrame()
T.eq(btn1.frame.icon.color[1], 0.4, "the older usable event reads usable again")

T.done("actionbars_colour")
