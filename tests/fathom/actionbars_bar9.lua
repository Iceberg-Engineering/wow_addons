-- Action bars 9 and 10 (2026-11-24): Fathom's own bars on action
-- pages 9 and 10 (slots 97 to 108 and 109 to 120), druid Bear Form and
-- Moonkin Form; bar 1 switches to them in those forms. Off by default, movable in Edit Mode, no game bar to hide, keys
-- through Fathom's own bindings (Fathom/Bindings.xml).
local T = dofile("tests/lib/wow.lua")
_G.GameTooltip = T.newObject("GameTooltip", "GameTooltip")
T.world.actions[97] = { texture = 9701 }
T.world.actions[120] = { texture = 12001 }
T.world.bindings.ACTIONBUTTON1 = { "1" }
T.world.bindings.FATHOM_ACTIONBAR9BUTTON1 = { "F1" }
T.world.bindings.FATHOM_ACTIONBAR10BUTTON12 = { "ALT-F12" }
T.addon("Fathom_ActionBars")
local F = T.loadAddon("Fathom", { modulesOn = true })
T.login()
local ns = T.world.addons.Fathom_ActionBars.ns
local bars = ns.bars
local bar9, bar10 = bars.bar9, bars.bar10
local db = ns.host:GetDB()

-- Off by default, unmade, movable.
for _, key in ipairs({ "bar9", "bar10" }) do
    T.eq(db[key].enabled, false, key .. " off by default")
    T.eq(db[key].hideGame, false, key .. ": nothing of the game's hidden")
    T.eq(#bars[key].buttons, 0, key .. ": no buttons until switched on")
    T.eq(bars[key].header.stateDrivers and bars[key].header.stateDrivers.visibility, nil, key .. ": no driver while off")
    T.check(F.EditMode.Position("ActionBars." .. key) == "BOTTOM", key .. " movable in Edit Mode")
end
T.eq(T.world.overrideBindings.F1, nil, "no keys taken while off")
T.eq(ns.Which("bar9"), "game", "reads as off")

-- On: plain slot bars on pages 9 and 10.
ns.SetWhich("bar9", "fathom")
ns.SetWhich("bar10", "fathom")
T.check(bar9.on and bar10.on, "switched on")
T.eq(#bar9.buttons, 12, "bar 9 made")
for i = 1, 12 do
    T.eq(bar9.buttons[i].frame:GetAttribute("action"), 96 + i, "bar 9 button " .. i .. " is slot " .. (96 + i))
    T.eq(bar10.buttons[i].frame:GetAttribute("action"), 108 + i, "bar 10 button " .. i .. " is slot " .. (108 + i))
end
T.eq(bar9.header.stateDrivers.page, nil, "bar 9 doesn't page")
T.eq(bar9.buttons[1].frame:GetAttribute("_childupdate-page"), nil, "nor do its buttons")
T.eq(bar9.header.stateDrivers.visibility, "[petbattle] hide; [overridebar] hide; [vehicleui] hide; show", "the usual hides")
T.eq(bar9.buttons[1].frame.icon.texture, 9701, "drawn from its slot")
T.eq(bar10.buttons[12].frame.icon.texture, 12001, "bar 10's last slot")
T.eq(ns.Hide.WasHidden("bar9"), false, "no game bar hidden")
T.eq(ns.Which("bar9"), "fathom", "reads back")

-- Bar 1 paging to page 9 (a form): both bars show slot 97, and a change to
-- it redraws both. Bar 1's page driver is unchanged.
local b1 = bars.bar1.buttons[1]
T.check(bars.bar1.header.stateDrivers.page:find("[bonusbar:3] 9", 1, true), "bar 1 still pages to 9 in that form")
b1.frame:SetAttribute("action", 97)
b1:Update()
local set = ns.ButtonsFor(97)
T.check(set[b1] and set[bar9.buttons[1]], "slot 97 on bar 1 and bar 9 together")
T.world.actions[97] = { texture = 9702 }
T.fire("ACTIONBAR_SLOT_CHANGED", 97)
T.nextFrame()
T.eq(b1.frame.icon.texture, 9702, "bar 1 redrawn")
T.eq(bar9.buttons[1].frame.icon.texture, 9702, "bar 9 redrawn")
T.eq(bar9.buttons[1].frame:GetAttribute("action"), 97, "bar 9 keeps its slot")
b1.frame:SetAttribute("action", 1)
b1:Update()

-- Keys: Fathom's own bindings, clicked by override bindings.
T.eq(T.world.overrideBindings.F1.click, bar9.buttons[1].frame:GetName(), "Fathom's binding clicks bar 9 button 1")
T.eq(T.world.overrideBindings["ALT-F12"].click, bar10.buttons[12].frame:GetName(), "and bar 10 button 12")
T.eq(bar9.buttons[1].frame.hotkey.text ~= "", true, "the key shows")
T.eq(_G.BINDING_HEADER_FATHOM_ACTIONBAR9, "Fathom action bar 9", "a Key Bindings header")
T.eq(_G.BINDING_NAME_FATHOM_ACTIONBAR10BUTTON12, "Action bar 10 button 12", "a name per button")
local xml = io.open("Fathom/Bindings.xml"):read("*a")
for _, bar in ipairs({ 9, 10 }) do
    for i = 1, 12 do
        T.check(xml:find('name="FATHOM_ACTIONBAR' .. bar .. "BUTTON" .. i .. '"', 1, true),
            "binding for bar " .. bar .. " button " .. i)
    end
end
-- Keybind mode binds them like any button.
local K = ns.Keybind
T.check(K.Start(), "keybind mode on")
local target = bar10.buttons[3].frame
target.scripts.OnEnter(target)
local binder
for _, f in ipairs(T.frames) do if f.scripts.OnKeyDown then binder = f end end
binder.scripts.OnKeyDown(binder, "G")
T.eq(T.world.bindings.FATHOM_ACTIONBAR10BUTTON3[1], "G", "a key for bar 10 button 3")
T.fire("UPDATE_BINDINGS")
T.eq(T.world.overrideBindings.G.click, target:GetName(), "and the button answers it")
binder.scripts.OnClick(binder, "RightButton")
T.eq(#T.world.bindings.FATHOM_ACTIONBAR10BUTTON3, 0, "right-click clears it")
K.Stop()
-- In combat nothing is bound or changed.
local calls = #T.world.secureCalls
T.enterCombat()
T.fire("UPDATE_BINDINGS")
T.leaveCombat()
T.eq(#T.world.secureCalls, calls, "no protected call in combat")
T.eq(T.world.overrideBindings.F1.click, bar9.buttons[1].frame:GetName(), "keys still Fathom's after combat")

-- Visibility works on them like any bar.
db.bar9.visibility = "combat"
F.settingsPages.ActionBars.onChange(ns.host, "bar9.visibility", "combat")
T.eq(bar9.header.stateDrivers.visibility, "[petbattle] hide; [overridebar] hide; [vehicleui] hide; [combat] show; hide", "in combat only")

-- Off again: keys go, the driver goes.
ns.SetWhich("bar9", "none")
T.eq(T.world.overrideBindings.F1, nil, "off: its keys free")
T.eq(bar9.header.stateDrivers.visibility, nil, "off: no driver")

-- The settings: an on/off choice (no game bar), the note, one tab each.
local page = F.settingsPages.ActionBars
local tabs, note, choice = {}, nil, nil
for _, e in ipairs(page.options) do
    if e.type == "tab" then tabs[e.text] = true end
    if e.type == "text" and e.text:find("Druids:", 1, true) then note = e end
    if e.label == "Bar shown" and e.choices and #e.choices == 2 then choice = choice or e end
end
T.check(tabs["Bar 9"] and tabs["Bar 10"] and not tabs["Bar 9 layout"] and not tabs["Bar 10 layout"], "one tab each")
T.eq(note and note.text, "Druids: these slots are your Bear Form (bar 9) and Moonkin Form (bar 10) actions. What you place here also shows on bar 1 in that form.", "the note")
T.check(choice, "Fathom's or not shown")
choice.set("fathom")
T.check(bar9.on, "switched on from the page")
choice.set("none")
T.check(not bar9.on, "and off")

T.done("actionbars_bar9")
