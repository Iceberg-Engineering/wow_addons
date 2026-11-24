-- Action bars: when each bar shows (Linus, 2026-11-24). A per-bar choice
-- (always, in combat, out of combat, on mouseover, hidden, custom macro
-- conditions) set as the bar's secure visibility driver, out of combat
-- only, after the bar's own hides (vehicles, pet battles); the mouseover
-- fade is alpha on Fettle's own header from OnEnter and OnLeave hooks;
-- every bar shows while Edit Mode is open.
local T = dofile("tests/lib/wow.lua")
_G.GameTooltip = T.newObject("GameTooltip", "GameTooltip")
T.world.actions[1] = { texture = 136207 }
T.world.bindings.ACTIONBUTTON1 = { "1" }
-- The game's parser: the mock's condition reader, which raises on what it
-- doesn't know (a stand-in for a string the game can't read).
local parsed = 0
_G.SecureCmdOptionParse = function(text)
    parsed = parsed + 1
    return T.evalConditions(text)
end
T.addon("Fettle_ActionBars")
local F = T.loadAddon("Fettle", { modulesOn = true })
T.login()
local ns = T.world.addons.Fettle_ActionBars.ns
local bars = ns.bars
local page = F.settingsPages.ActionBars
local db = ns.host:GetDB()
local function set(key, v)
    local barKey, field = key:match("^([^.]+)%.(.+)$")
    db[barKey][field] = v
    page.onChange(ns.host, key, v)
end
local printed
ns.host.Print = function(_, msg) printed = msg end
local HIDES = "[petbattle] hide; [overridebar] hide; [vehicleui] hide; "
local bar1, bar2 = bars.bar1, bars.bar2
local function driver(bar) return bar.header.stateDrivers and bar.header.stateDrivers.visibility end

-- Defaults: always, the driver as before.
for _, def in ipairs(ns.BARS) do
    T.eq(db[def.key].visibility, "always", def.key .. ": always by default")
    T.eq(db[def.key].visibilityCustom, "", def.key .. ": no custom conditions")
end
T.eq(driver(bar1), HIDES .. "show", "bar 1: shown, after its hides")
T.eq(bar1.header.alpha or 1, 1, "not faded")
T.check(not bar1.header:IsMouseEnabled(), "the header doesn't take the mouse")

-- Each choice's driver.
local WANT = {
    always = "show", combat = "[combat] show; hide", nocombat = "[combat] hide; show",
    mouseover = "show", hidden = "hide",
}
for _, ch in ipairs(ns.VISIBILITY) do
    if ch.value ~= "custom" then
        set("bar2.visibility", ch.value)
        T.eq(driver(bar2), HIDES .. WANT[ch.value], "bar 2 " .. ch.value .. ": its driver")
    end
end
-- The game's state driver follows them (the mock reads the conditions).
set("bar2.visibility", "combat")
T.runStateDrivers()
T.check(not bar2.header:IsShown(), "in combat only: hidden out of combat")
T.world.combat = true
T.runStateDrivers()
T.check(bar2.header:IsShown(), "and shown in combat")
T.world.combat = false
T.world.vehicleUI = true
set("bar2.visibility", "always")
T.runStateDrivers()
T.check(not bar2.header:IsShown(), "the game's vehicle bar still hides it")
T.world.vehicleUI = false
T.runStateDrivers()
-- The pet and stance bars keep their own hides first.
set("pet.visibility", "combat")
T.eq(driver(bars.pet), "[petbattle] hide; [overridebar] hide; [vehicleui] hide; [possessbar] hide; [@pet,noexists] hide; [combat] show; hide",
    "the pet bar: only with a pet, then the choice")
set("stance.visibility", "hidden")
T.eq(driver(bars.stance), "[petbattle] hide; [overridebar] hide; [vehicleui] hide; [possessbar] hide; hide", "the stance bar hidden")
set("pet.visibility", "always")
set("stance.visibility", "always")

-- Only out of combat: a change in combat waits, and makes no protected call.
local calls = #T.world.secureCalls
T.enterCombat()
set("bar1.visibility", "nocombat")
T.eq(driver(bar1), HIDES .. "show", "changed in combat: the driver waits")
T.eq(#T.world.secureCalls, calls, "no protected call in combat")
set("bar1.visibility", "hidden")
T.leaveCombat()
T.eq(driver(bar1), HIDES .. "hide", "after combat: the last choice made")
T.eq(#T.world.secureCalls, calls, "still none")
set("bar1.visibility", "always")

-- Custom conditions.
local CUSTOM = "[combat][harm] show; hide"
set("bar1.visibility", "custom")
T.check(printed and printed:find("shows always", 1, true), "custom with nothing written: says the bar shows always")
T.eq(driver(bar1), HIDES .. "show", "and it does")
printed = nil
set("bar1.visibilityCustom", "[combat] show; hide")
T.eq(driver(bar1), HIDES .. "[combat] show; hide", "a custom string, after the bar's hides")
T.eq(printed, nil, "nothing said for a good one")
T.check(parsed > 0, "the game's parser read it")
T.eq(ns.CheckVisibility(CUSTOM), CUSTOM, "two condition groups")
set("bar1.visibilityCustom", CUSTOM)
T.world.harm = true
T.runStateDrivers()
T.check(bar1.header:IsShown(), "either group: a hostile target out of combat shows it")
T.world.harm = false
T.runStateDrivers()
T.check(not bar1.header:IsShown(), "neither: hidden")
T.world.combat = true
T.runStateDrivers()
T.check(bar1.header:IsShown(), "in combat: shown")
T.world.combat = false
T.eq(ns.CheckVisibility("  [combat] show ;  hide ; "), "[combat] show; hide", "spaces and a last ; tidied")
T.eq(ns.CheckVisibility("[combat] show"), "[combat] show; show", "no plain clause: show when nothing matches")
T.eq(ns.CheckVisibility("hide"), "hide", "a plain hide")
for _, bad in ipairs({ "", "   ", "[combat show; hide", "[combat] blink; hide", "[combat]] show", "[[combat] show",
    "show me", "[nocombat] Show", 42 }) do
    T.eq(ns.CheckVisibility(bad), nil, "not valid: " .. tostring(bad))
end
-- One the game's parser refuses (the mock raises on an unknown condition).
T.eq(ns.CheckVisibility("[flying] hide; show"), nil, "the game's parser refusing it: not valid")
printed = nil
set("bar1.visibilityCustom", "[combat show; hide")
T.eq(driver(bar1), HIDES .. "show", "not valid: always")
T.check(printed and printed:find("Action bar 1 shows always", 1, true), "and says so")
printed = nil
set("bar1.visibilityCustom", "[combat show; hide")
T.eq(printed, nil, "the same text again (the box losing focus): said once only")
set("bar1.visibilityCustom", "[combat] blink")
T.check(printed ~= nil, "new text that is still wrong: said again")
T.eq(db.bar1.visibilityCustom, "[combat] blink", "what was written is kept, to fix")
-- Without the game's parser (an older client) the check stands alone.
local parse = _G.SecureCmdOptionParse
_G.SecureCmdOptionParse = nil
T.eq(ns.CheckVisibility("[mounted] hide; show"), "[mounted] hide; show", "no parser: the shape is checked")
_G.SecureCmdOptionParse = parse
set("bar1.visibilityCustom", "")
set("bar1.visibility", "always")

-- Mouseover: faded until the pointer is over the bar or a button.
local h = bar1.header
local b1, b2 = bar1.buttons[1].frame, bar1.buttons[2].frame
set("bar1.visibility", "mouseover")
T.eq(driver(bar1), HIDES .. "show", "mouseover: the bar shows")
T.eq(h.alpha, ns.FADED, "faded")
T.check(h:IsMouseEnabled(), "the header takes the mouse (the gaps between buttons)")
T.hover(b1)
T.eq(h.alpha, 1, "pointing at a button: shown")
-- To the next button through the gap: the header has the pointer.
h.mouseOver = true
b1.scripts.OnLeave(b1)
T.eq(h.alpha, 1, "leaving a button for the gap: still shown")
T.hover(b2)
h.mouseOver = false
b2.mouseOver = false
b2.scripts.OnLeave(b2)
T.eq(h.alpha, ns.FADED, "off the bar and its buttons: faded again")
T.hover(h)
T.eq(h.alpha, 1, "pointing at the bar itself")
h.scripts.OnLeave(h)
T.eq(h.alpha, ns.FADED, "leaving it")
-- Hidden while pointed at (a vehicle): no OnLeave comes. Shown again with
-- the pointer gone, it fades.
T.hover(b1)
T.eq(h.alpha, 1, "pointed at")
T.world.vehicleUI = true
T.runStateDrivers()
T.check(not h:IsShown(), "hidden by its driver while pointed at")
T.check(not bar1:MouseIsOver(), "a hidden bar is never under the pointer")
T.world.vehicleUI = false
T.runStateDrivers()
T.check(h:IsShown(), "shown again")
T.eq(h.alpha, ns.FADED, "and faded, the pointer elsewhere")
-- The game's parser isn't asked on hovers.
set("bar3.visibility", "custom")
set("bar3.visibilityCustom", "[combat] show; hide")
local before = parsed
for _ = 1, 5 do
    T.hover(b1)
    b1.scripts.OnLeave(b1)
    bars.bar3:UpdateFade()
end
T.eq(parsed, before, "no parsing on hover")
set("bar3.visibility", "always")
-- In combat too: alpha only, no protected call.
calls = #T.world.secureCalls
T.enterCombat()
T.hover(b1)
T.eq(h.alpha, 1, "shown in combat")
b1.scripts.OnLeave(b1)
T.eq(h.alpha, ns.FADED, "faded in combat")
T.leaveCombat()
T.eq(#T.world.secureCalls, calls, "the fade makes no protected call")
-- Hooks, not scripts of its own, and nothing polls.
T.eq(T.nextFrame(), 0, "no OnUpdate")
T.eq(#h.hooks.OnEnter, 1, "the bar's OnEnter hooked once")
-- Keybind mode shows faded bars, and they fade when it ends.
ns.Keybind.Start()
T.eq(h.alpha, 1, "keybind mode: shown")
ns.Keybind.Stop()
T.eq(h.alpha, ns.FADED, "and faded after")
-- Another choice: not faded, the header lets the mouse through again.
set("bar1.visibility", "always")
T.eq(h.alpha, 1, "always: not faded")
T.check(not h:IsMouseEnabled(), "and the header lets the mouse through")

-- Edit Mode: every bar that is on shows, whatever its choice.
set("bar1.visibility", "hidden")
set("bar2.visibility", "mouseover")
set("bar3.visibility", "custom")
set("bar3.visibilityCustom", "[combat] show; hide")
EventRegistry:TriggerEvent("EditMode.Enter")
for _, key in ipairs({ "bar1", "bar2", "bar3" }) do
    T.eq(driver(bars[key]), HIDES .. "show", key .. " shows in Edit Mode")
    T.eq(bars[key].header.alpha or 1, 1, key .. " not faded in Edit Mode")
end
T.check(not bars.bar2.header:IsMouseEnabled(), "no fade hover in Edit Mode")
T.eq(driver(bars.bar6), nil, "a bar that is off stays off")
EventRegistry:TriggerEvent("EditMode.Exit")
T.eq(driver(bar1), HIDES .. "hide", "Edit Mode closed: hidden again")
T.eq(bars.bar2.header.alpha, ns.FADED, "faded again")
T.eq(driver(bars.bar3), HIDES .. "[combat] show; hide", "custom again")
-- Edit Mode closing in combat: the drivers wait for its end.
EventRegistry:TriggerEvent("EditMode.Enter")
calls = #T.world.secureCalls
T.enterCombat()
EventRegistry:TriggerEvent("EditMode.Exit")
T.eq(driver(bar1), HIDES .. "show", "closed in combat: the driver waits")
T.eq(bars.bar2.header.alpha, ns.FADED, "the fade is back at once")
T.leaveCombat()
T.eq(driver(bar1), HIDES .. "hide", "and lands after")
T.eq(#T.world.secureCalls, calls, "no protected call")
for _, key in ipairs({ "bar1", "bar2", "bar3" }) do set(key .. ".visibility", "always") end

-- A bar switched on later gets its choice.
set("bar6.visibility", "combat")
ns.SetWhich("bar6", "fettle")
T.eq(driver(bars.bar6), HIDES .. "[combat] show; hide", "bar 6 switched on: its choice")
ns.SetWhich("bar6", "game")

-- The settings: Shows and Custom conditions on each bar's tab; the
-- conditions only with Custom picked.
local shows, custom = {}, {}
for _, e in ipairs(page.options) do
    if e.type == "dropdown" and e.label == "Shows" then shows[e.key] = e end
    if e.type == "input" and e.label == "Custom conditions" then custom[e.key] = e end
end
for _, def in ipairs(ns.BARS) do
    T.check(shows[def.key .. ".visibility"], def.key .. ": a Shows choice")
    T.check(custom[def.key .. ".visibilityCustom"], def.key .. ": a custom conditions box")
end
local box = custom["bar1.visibilityCustom"]
T.check(not box.enabledWhen(), "custom conditions greyed until Custom is picked")
T.check(box.whyNot():find("Custom", 1, true), "saying so")
db.bar1.visibility = "custom"
T.check(box.enabledWhen(), "and usable with it")
db.bar1.visibility = "always"
ns.SetWhich("bar1", "game")
T.check(not box.enabledWhen() and not box.whyNot():find("Custom", 1, true), "the game's bar: greyed for that reason")
ns.SetWhich("bar1", "fettle")

-- Kit.Render's input: commits on Enter, Escape puts it back, greyed takes nothing.
local Kit = F.Kit
local parent = CreateFrame("Frame", nil, UIParent)
parent:SetWidth(500)
local store = { text = "old", on = true }
local changed = {}
local _, c = Kit.Render(parent, {
    { type = "input", label = "Words", key = "text", enabledWhen = function() return store.on end, whyNot = "Off." },
}, function() return store end, function(key, v) changed[#changed + 1] = key .. "=" .. v end)
local field = c[1]
local input = field.input
T.eq(input:GetText(), "old", "the box shows the setting")
input.scripts.OnEditFocusGained(input)
input:SetText("new")
input.scripts.OnEnterPressed(input)
T.eq(store.text, "new", "Enter saves")
T.eq(changed[1], "text=new", "and tells the page")
input.scripts.OnEditFocusGained(input)
input:SetText("typo")
input.scripts.OnEscapePressed(input)
T.eq(input:GetText(), "new", "Escape puts it back")
T.eq(store.text, "new", "and saves nothing")
store.on = false
field:Refresh()
T.check(field.off and not input:IsMouseEnabled(), "greyed: the box takes no mouse")
input:SetText("nope")
input.scripts.OnEnterPressed(input)
T.eq(store.text, "new", "greyed: nothing saved")
T.eq(input:GetText(), "new", "and the box shows the setting again")

T.done("actionbars_visibility")
