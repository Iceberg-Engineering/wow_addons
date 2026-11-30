-- Action bars: the key text size, per bar (pet and stance bars too). A
-- font size on Fathom's own font strings: drawn at once, in combat too,
-- with no protected call. 10 by default, as before the setting.
local T = dofile("tests/lib/wow.lua")
_G.GameTooltip = T.newObject("GameTooltip", "GameTooltip")
T.world.actions[1] = { texture = 136207 }
T.world.actions[61] = { texture = 136224 }
T.world.bindings.ACTIONBUTTON1 = { "1" }
T.world.forms[1] = { texture = 2001, active = true, spellID = 768 }
T.world.petActions[1] = { name = "Attack", texture = 1, active = true }
T.addon("Fathom_ActionBars")
local F = T.loadAddon("Fathom", { modulesOn = true })
T.login()
local ns = T.world.addons.Fathom_ActionBars.ns
local bars = ns.bars
local page = F.settingsPages.ActionBars
local db = ns.host:GetDB()
local function set(key, v)
    local barKey, field = key:match("^([^.]+)%.(.+)$")
    db[barKey][field] = v
    page.onChange(ns.host, key, v)
end
local function size(fs) return fs.font and fs.font[2] end

-- Defaults: 10 on every bar, as before; the range 6 to 20, whole numbers.
for _, def in ipairs(ns.BARS) do
    T.eq(db[def.key].hotkeySize, 10, def.key .. ": key text size 10 by default")
    local lim = ns.LIMITS[def.key .. ".hotkeySize"]
    T.check(lim and lim[1] == 6 and lim[2] == 20 and lim[3] == true, def.key .. ": 6 to 20, whole numbers")
end
local btn1 = bars.bar1.buttons[1]
T.eq(size(btn1.frame.hotkey), 10, "bar 1's key text drawn at 10")
T.eq(size(btn1.rangeKey), 10, "and its red copy")
T.eq(size(btn1.frame.count), 11, "the count keeps its own size")

-- A change draws at once on that bar's buttons only, red copy too.
set("bar1.hotkeySize", 14)
for i, btn in ipairs(bars.bar1.buttons) do
    T.eq(size(btn.frame.hotkey), 14, "bar 1 button " .. i .. ": 14")
    T.eq(size(btn.rangeKey), 14, "bar 1 button " .. i .. ": red copy 14")
end
T.eq(size(bars.bar2.buttons[1].frame.hotkey), 10, "bar 2 unchanged")
T.eq(btn1.frame.hotkey.text, "1", "the key text itself unchanged")

-- The pet and stance bars share the button: their own setting.
set("pet.hotkeySize", 8)
set("stance.hotkeySize", 16)
for _, btn in ipairs(bars.pet.buttons) do T.eq(size(btn.frame.hotkey), 8, "pet button: 8") end
for _, btn in ipairs(bars.stance.buttons) do T.eq(size(btn.frame.hotkey), 16, "stance button: 16") end
T.eq(size(btn1.frame.hotkey), 14, "bar 1 keeps its own")

-- In combat: drawn at once, no protected call, nothing queued.
local calls = #T.world.secureCalls
T.enterCombat()
set("bar1.hotkeySize", 18)
T.eq(size(btn1.frame.hotkey), 18, "in combat: drawn at once")
T.eq(#T.world.secureCalls, calls, "no protected call")
T.leaveCombat()
T.eq(size(btn1.frame.hotkey), 18, "still 18 after combat")

-- A theme change keeps each bar's size.
F.Themes.Set("neutral")
T.eq(size(btn1.frame.hotkey), 18, "theme change: bar 1 keeps 18")
T.eq(size(bars.pet.buttons[1].frame.hotkey), 8, "and the pet bar 8")

-- A profile switch applies that profile's sizes, with no theme change to
-- restyle the buttons: both profiles use the same theme.
F.DB.CreateProfile("Other")
F.DB.char.override = "Other"
F.SetProfileChanged()
F.Themes.Set("neutral")
ns.host:GetDB().bar1.hotkeySize = 12 -- stored in the other profile, no page change
F.DB.char.override = nil
F.SetProfileChanged()
T.eq(size(btn1.frame.hotkey), 18, "(back on the first profile: 18)")
local themes = 0
F.bus.On("THEME_CHANGED", function() themes = themes + 1 end, {})
local styled = 0
local realStyle = ns.Button.Style
ns.Button.Style = function(...) styled = styled + 1 return realStyle(...) end
F.DB.char.override = "Other"
F.SetProfileChanged()
T.eq(themes, 0, "(the switch changes no theme)")
T.eq(styled, 0, "(and restyles no button)")
T.eq(size(btn1.frame.hotkey), 12, "switched profile: its size, 12")
T.eq(size(btn1.rangeKey), 12, "the red copy too")
T.eq(size(bars.pet.buttons[1].frame.hotkey), 10, "its pet bar's: 10")
F.DB.char.override = nil
F.SetProfileChanged()
T.eq(themes, 0, "(still no theme change)")
T.eq(size(btn1.frame.hotkey), 18, "and back: 18")
T.eq(size(bars.pet.buttons[1].frame.hotkey), 8, "and the pet bar's 8")
ns.Button.Style = realStyle
db = ns.host:GetDB()

-- A limit that clamps a stored size (LIMITS_CHANGED) redraws it.
ns.host:SetLimits({ ["bar1.hotkeySize"] = { 6, 15, true } })
T.eq(db.bar1.hotkeySize, 15, "a lower limit clamps the stored size")
T.eq(size(btn1.frame.hotkey), 15, "and the key text is redrawn at it")
ns.host:SetLimits({ ["bar1.hotkeySize"] = { 6, 20, true } })
set("bar1.hotkeySize", 18)

-- The key text spans the button less 2 px each side, on one line, so a
-- large size is cut rather than running past the button.
local hk = btn1.frame.hotkey
T.eq(hk.wordWrap, false, "no wrap")
T.eq(btn1.rangeKey.wordWrap, false, "nor on the red copy")
T.eq(hk:GetStringWidth() <= btn1.frame:GetWidth() - 4 and 1, 1, "within the button")
set("bar1.size", 50)
T.eq(btn1.frame:GetWidth(), 50, "(a bigger button)")
hk:SetText("SM10SM10SM10")
T.eq(hk:GetStringWidth(), 46, "a long key is cut at the button's width less 2 px each side")
set("bar1.size", 36)
bars.bar1:UpdateHotkeys()

-- A bar made later (bar 6, off by default) is drawn at its size.
db.bar6.hotkeySize = 12
set("bar6.enabled", true)
T.eq(size(bars.bar6.buttons[1].frame.hotkey), 12, "bar 6 made at its own size")

-- The settings page: a slider on each bar's tab, after Key bindings, with
-- a plain tip; greyed out while the key text is hidden.
local found = 0
local tab, section
for i, e in ipairs(page.options) do
    if e.type == "tab" then tab, section = e.text, nil end
    if e.type == "header" then section = e.text end
    if e.key and e.key:match("%.hotkeySize$") then
        found = found + 1
        T.eq(e.type, "slider", tab .. ": a slider")
        T.eq(e.step, 1, tab .. ": whole steps")
        T.eq(e.label, "Key text size", tab .. ": its label")
        T.check(type(e.tip) == "string" and e.tip ~= "", tab .. ": a tip")
        T.eq(section, "Showing", tab .. ": in the Showing section, before Layout")
        T.eq(page.options[i - 1].key, e.key:gsub("hotkeySize", "showHotkeys"), tab .. ": after Key bindings")
    end
end
T.eq(found, #ns.BARS, "one per bar, pet and stance too")
local slider
for _, e in ipairs(page.options) do if e.key == "bar1.hotkeySize" then slider = e end end
T.check(slider.enabledWhen(), "on with key bindings shown")
db.bar1.showHotkeys = false
T.check(not slider.enabledWhen(), "greyed with key bindings hidden")
T.eq(slider.whyNot(), "Only while \"Key bindings\" is on.", "and says why")
db.bar1.showHotkeys = true
ns.SetWhich("bar1", "game")
T.check(not slider.enabledWhen(), "greyed with the game's bar")
ns.SetWhich("bar1", "fathom")

T.done("actionbars_keysize")
