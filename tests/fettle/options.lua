-- Tests for Fettle_Options: the widget kit, the settings window and the
-- AddOns-list page (roadmap 1.8).
local T = dofile("tests/lib/wow.lua")

local registered = {}
_G.Settings = {
    RegisterCanvasLayoutCategory = function(frame, name) return { frame = frame, name = name } end,
    RegisterAddOnCategory = function(cat) registered[#registered + 1] = cat end,
}
_G.GameTooltip = T.newObject("GameTooltip", "GameTooltip")

T.addon("Fettle_Options")
T.addon("Fettle_Units", { enabled = false }) -- installed, never loaded here
local F = T.loadAddon("Fettle", { modulesOn = true })
T.login()
T.eq(#registered, 1, "page added to the AddOns settings list")
T.eq(registered[1].name, "Fettle", "page named after the addon")
T.check(not T.world.loaded.Fettle_Options, "options not loaded at login")

-- The AddOns-list button loads and opens the window.
local function findButton(frame, words)
    for _, child in ipairs(frame.children) do
        if child.text == words or (child.label and child.label.text == words) then return child end
        local found = findButton(child, words)
        if found then return found end
    end
end
findButton(registered[1].frame, "Open Fettle settings"):Click()
T.check(T.world.loaded.Fettle_Options, "button loads Fettle_Options")
local win = _G.FettleOptionsWindow
T.check(win and win:IsShown(), "window shown")
local opts = T.world.addons.Fettle_Options.ns
T.eq(Fettle.Kit ~= nil, true, "kit loaded (core)")

-- General page: theme picker switches theme.
local function findText(frame, words)
    for _, child in ipairs(frame.children) do
        if child.text and tostring(child.text):find(words, 1, true) then return child end
        local found = findText(child, words)
        if found then return found end
    end
end
local themeDrop = findText(win, "Theme (saved"):GetParent()
themeDrop.button:Click()
local popupRow = findButton(UIParent, "Neutral")
T.check(popupRow ~= nil, "theme choices listed")
popupRow:Click()
T.eq(F.theme.key, "neutral", "picking Neutral switches theme")
T.eq(themeDrop.button.label.text, "Neutral", "picker shows the new choice")

-- Restyle after THEME_CHANGED repaints widgets.
local accent = F.theme.accent
local probe = Fettle.Kit.Fill(win, "accent")
T.eq(probe.color[1], accent[1], "fill uses the theme colour")
F.Themes.Set("raidsage")
T.eq(probe.color[3], F.theme.accent[3], "fill restyled on theme change")

-- Only installed modules get a switch; the rest are named on one line.
T.check(findText(win, "Unit frames") ~= nil, "installed module listed")
T.check(findText(win, "Coming in a later version: Chat (Chinwag),") ~= nil, "modules to come named")
T.check(findText(win, "Action bars") and findText(win, "Action bars").text:find("Coming", 1, true), "no switch for a module that isn't installed")

-- Module toggles: switching a loaded module off asks for a reload.
local units = F.Modules.byKey.Units
F.Modules.state.Units = { status = "loaded" }
local toggle = findText(win, "Unit frames"):GetParent()
toggle:Click()
T.eq(F.Modules.IsEnabled("Units"), false, "toggle switched the module off")
T.check(win.reloadBar:IsShown(), "reload bar shown")
findButton(win.reloadBar, "Reload now"):Click()
T.check(T.world.reloaded, "reload button reloads")
T.check(units ~= nil, "module listed")

-- Profiles page (2.10): pick, then manage.
F.DB.CreateProfile("Raid")
F.OpenOptions("profiles")
T.check(findText(win, "Profiles") ~= nil, "Profiles page listed")
local drop = findText(win, "This character uses"):GetParent()
drop.button:Click()
findButton(UIParent, "Raid"):Click()
T.eq(F.DB.char.override, "Raid", "character override set")
T.eq(F.DB.activeName, "Raid", "profile switched")
T.check(findText(win, "Active profile: Raid (chosen for this character)"), "active profile shown with why")
findButton(win, "New profile"):Click()
win.prompt.input:SetText("Tank")
win.prompt.input.scripts.OnEnterPressed(win.prompt.input)
T.check(F.DB.ProfileExists("Tank"), "new profile created")
T.check(not win.prompt:IsShown(), "prompt closes")
findButton(win, "New profile"):Click()
win.prompt.input:SetText("Tank")
win.prompt.input.scripts.OnEnterPressed(win.prompt.input)
T.check(win.prompt.label.text:find("already exists", 1, true), "duplicate name refused")
T.check(win.prompt:IsShown(), "and the prompt stays open")
win.prompt:Hide()
-- The new profile is the one managed now: copy, rename, delete it.
F.Profiles.Create("Tank") -- (exists: no change)
F.DB.GetProfile("Tank").theme = "neutral"
findButton(win, "Copy this profile"):Click()
T.eq(win.prompt.input:GetText(), "Tank copy", "a copy suggests a name")
win.prompt.input.scripts.OnEnterPressed(win.prompt.input)
T.eq(F.DB.GetProfile("Tank copy").theme, "neutral", "the copy has the profile's settings")
findButton(win, "Rename this profile"):Click()
win.prompt.input:SetText("Off-tank")
win.prompt.input.scripts.OnEnterPressed(win.prompt.input)
T.check(F.DB.ProfileExists("Off-tank") and not F.DB.ProfileExists("Tank copy"), "renamed")
findButton(win, "Delete this profile"):Click()
win.prompt.input:SetText("nope")
win.prompt.input.scripts.OnEnterPressed(win.prompt.input)
T.check(F.DB.ProfileExists("Off-tank"), "delete needs the name typed")
T.check(win.prompt.label.text:find("type Off-tank to delete it", 1, true), "and says so")
win.prompt.input:SetText("Off-tank")
win.prompt.input.scripts.OnEnterPressed(win.prompt.input)
T.check(not F.DB.ProfileExists("Off-tank"), "deleted")
local function findExact(frame, words)
    for _, child in ipairs(frame.children) do
        if child.text == words and child:GetParent().button then return child end
        local found = findExact(child, words)
        if found then return found end
    end
end
local manageDrop = findExact(win, "Profile"):GetParent()
T.check(F.DB.ProfileExists(manageDrop.button.label.text), "after a delete the picker shows a profile that exists")
-- A refused name keeps the box ready to type in; closing the window or
-- changing page puts the question away.
findButton(win, "New profile"):Click()
win.prompt.input:SetText("Raid")
win.prompt.input.scripts.OnEnterPressed(win.prompt.input)
T.check(win.prompt.input:HasFocus(), "after a refusal the box has the focus again")
win:Hide()
T.check(not win.prompt:IsShown(), "closing the window puts the question away")
F.OpenOptions("profiles")
findButton(win, "New profile"):Click()
F.OpenOptions("general")
T.check(not win.prompt:IsShown(), "so does another page")
F.OpenOptions("profiles")
-- Role and spec pickers write the assignments.
local tankDrop = findText(win, "Tank role uses"):GetParent()
tankDrop.button:Click()
findButton(UIParent, "Tank"):Click()
T.eq(F.DB.account.assign.role.TANK, "Tank", "role assignment set")
F.Profiles.SetRole("TANK", nil)
F.OpenOptions("general")
T.check(findText(win, "Profile: Raid. Pick and manage profiles on the Profiles page."), "General points to the Profiles page")
F.OpenOptions("profiles")

-- Module pages: data-driven, read through the host, follow the profile.
local host = F.NewHost("Units", { defaults = { scale = 1, show = { player = true } } })
host:AddSettingsPage({ options = {
    { type = "header", text = "Unit frames" },
    { type = "toggle", label = "Show player frame", key = "show.player" },
    { type = "slider", label = "Scale", key = "scale", min = 0.5, max = 2, step = 0.1 },
} })
F.OpenOptions("Units")
local show = findText(win, "Show player frame"):GetParent()
show:Click()
T.eq(host:GetDB().show.player, false, "toggle writes the module setting")
local scale = findText(win, "Scale"):GetParent()
scale.slider.scripts.OnValueChanged(scale.slider, 1.26)
T.eq(host:GetDB().scale, 1.3, "slider snaps to its step and writes")
SlashCmdList.FETTLE("profile Tank")
T.eq(host:GetDB().scale, 1, "new profile has defaults")
T.eq(scale.slider.value, 1, "page refreshed after PROFILE_CHANGED")

-- A page whose build errors shows a message instead of breaking the window.
local errors = {}
_G.geterrorhandler = function() return function(e) errors[#errors + 1] = e end end
F.NewHost("Bags", {}):AddSettingsPage({ build = function() error("nope") end })
F.OpenOptions("Bags")
T.eq(#errors, 1, "build error reported")
T.check(findText(win, "failed to build"), "failure message shown")

-- Toggle closes and reopens; /fettle with the window open.
F.ToggleOptions()
T.check(not win:IsShown(), "toggle hides")
SlashCmdList.FETTLE("")
T.check(win:IsShown(), "/fettle opens")

-- Review fixes (#20).
-- Data pages tell the module about changes.
local seen
local dbHost = F.NewHost("DataBars", { defaults = { on = true } })
dbHost:AddSettingsPage({ options = { { type = "toggle", label = "XP bar on", key = "on" } },
    onChange = function(h, key, value) seen = { h, key, value } end })
F.OpenOptions("DataBars")
findText(win, "XP bar on"):GetParent():Click()
T.check(seen and seen[1] == dbHost and seen[2] == "on" and seen[3] == false, "onChange(host, key, value)")
-- Page order: General first, modules in list order, About last.
local titles = {}
for i = 1, 6 do
    local b = opts.Options and nil
    titles[i] = b
end
local navOrder = {}
for _, child in ipairs(win.children) do
    for _, b in ipairs(child.children) do
        if b.label and b.label.text and b.kind == "Button" and b.width == 154 then navOrder[#navOrder + 1] = b.label.text end
    end
end
T.eq(navOrder[1], "General", "General first")
T.eq(navOrder[#navOrder], "About", "About last")
-- The About page lists every /fettle command (2.17).
local aboutText = ""
for _, e in ipairs(opts.Options.pages.about.entries) do aboutText = aboutText .. (e.text or "") .. "\n" end
for _, line in ipairs(F.HelpLines()) do
    T.check(aboutText:find(line, 1, true), "About lists: " .. line)
end
T.eq(table.concat(navOrder, ","), "General,Profiles,Themes,Fonts and text,Unit frames,Bags,XP, reputation and menu bars,About", "General, Profiles, modules in list order")
-- Module code that throws never breaks the window.
errors = {}
F.NewHost("Minimap", {}):AddSettingsPage({ options = {
    { type = "toggle", label = "Broken", get = function() error("get") end, set = function() end },
    { type = "slider", label = "No value", key = "missing", min = 1, max = 5 },
    { type = "text", text = "x", refresh = function() error("refresh") end },
} })
T.check(pcall(F.OpenOptions, "Minimap"), "page with throwing callbacks opens")
T.check(#errors >= 2, "errors reported")
T.check(findText(win, "No value"), "slider without a value still drawn")
-- Slider snaps from its minimum and to its step's decimals.
local stored
local sl = Fettle.Kit.Slider(UIParent, "S", function() return stored end, function(v) stored = v end, { min = 1, max = 9, step = 2 })
sl.slider.scripts.OnValueChanged(sl.slider, 3.2)
T.eq(stored, 3, "snapped from the minimum")
sl = Fettle.Kit.Slider(UIParent, "S", function() return stored end, function(v) stored = v end, { min = 0, max = 1, step = 0.1 })
sl.slider.scripts.OnValueChanged(sl.slider, 0.7000001)
T.eq(stored, 0.7, "no float noise")
sl = Fettle.Kit.Slider(UIParent, "S", function() return stored end, function(v) stored = v end, { min = 0.25, max = 2, step = 0.5 })
sl.slider.scripts.OnValueChanged(sl.slider, 0.8)
T.eq(stored, 0.75, "decimals of the minimum kept")
-- Switching a module on in combat says so and loads after combat.
F.Modules.state.Units = { status = "off" }
F.DB.account.modules.Units = false
T.enterCombat()
F.OpenOptions("general")
local function findToggle(frame, words)
    for _, child in ipairs(frame.children) do
        if rawget(child, "Refresh") and child.label and tostring(child.label.text):sub(1, #words) == words then return child end
        local found = findToggle(child, words)
        if found then return found end
    end
end
findToggle(win, "Unit frames"):Click()
-- The minimap button's toggle on the General page.
findToggle(win, "Minimap button"):Click()
T.check(not F.MinimapButton.IsShown(), "General toggle hides the minimap button")
findToggle(win, "Minimap button"):Click()
T.check(F.MinimapButton.IsShown(), "and shows it again")
T.check(findText(win, "on after combat"), "status says on after combat")
T.leaveCombat()
T.check(F.Modules.state.Units.status ~= "pending", "load attempted after combat")
-- Input: Enter commits, Escape restores and commits nothing.
local committed
local input = Fettle.Kit.Input(UIParent, 100, { onCommit = function(t) committed = t end })
input:SetText("old")
input.scripts.OnEditFocusGained(input)
input:SetText("new")
input.scripts.OnEscapePressed(input)
input.scripts.OnEditFocusLost(input)
T.eq(committed, nil, "Escape commits nothing")
T.eq(input.text, "old", "Escape restores the text")
input.scripts.OnEditFocusGained(input)
input:SetText("typed")
input.scripts.OnEnterPressed(input)
input.scripts.OnEditFocusLost(input)
T.eq(committed, "typed", "Enter commits once")
-- "Follow the rules below" (false) can be picked.
F.OpenOptions("profiles")
drop.button:Click()
findButton(UIParent, "Follow the rules below"):Click()
T.eq(F.DB.char.override, false, "false choice picked")
-- The reload bar goes away when the module is switched back on.
F.Modules.state.Units = { status = "loaded" }
F.Modules.SetEnabled("Units", false)
opts.Options.Refresh()
T.check(win.reloadBar:IsShown(), "reload bar while a loaded module is off")
F.Modules.SetEnabled("Units", true)
opts.Options.Refresh()
T.check(not win.reloadBar:IsShown(), "reload bar gone when switched back on")

-- Kit on its own (as the standalone builds use it): no theme set falls back.
local kitNs = {}
assert(loadfile("Fettle/Kit.lua"))("Standalone", kitNs)
local fill = kitNs.Kit.Fill(UIParent, "accent")
T.eq(fill.color[1], 1, "kit works without a theme")
local text = kitNs.Kit.Text(UIParent, "body", 12, "text")
T.check(text.textColor[1] < 1, "fallback palette is dark-on-light text, not white-on-white")

-- R1.4: the theme picker shows a change waiting for combat to end.
F.OpenOptions("general")
T.enterCombat()
themeDrop.button:Click()
findButton(UIParent, "Neutral"):Click()
T.eq(F.theme.key, "raidsage", "theme waits for combat")
T.eq(themeDrop.button.label.text, "Neutral", "picker shows the chosen theme in combat")
T.eq(themeDrop.label.text, "Theme (changes to Neutral when combat ends)", "label says the change waits for combat")
T.leaveCombat()
T.eq(F.theme.key, "neutral", "theme changed after combat")
T.eq(themeDrop.label.text, "Theme (saved in the active profile)", "label back after combat")
-- The current page is marked by more than colour; hover and selection
-- borders use the theme tokens.
local navButtons = {}
for _, child in ipairs(win.children) do
    for _, b in ipairs(child.children) do
        if b.mark then navButtons[b.label.text] = b end
    end
end
T.check(navButtons.General.mark:IsShown(), "current page has its bar")
T.check(not navButtons.About.mark:IsShown(), "other pages have none")
T.eq(navButtons.General.border.token, "accent", "current page has an accent border")
navButtons.About.scripts.OnEnter(navButtons.About)
T.eq(navButtons.About.border.token, "accent", "hover brightens the border")
navButtons.About.scripts.OnLeave(navButtons.About)
T.eq(navButtons.About.border.token, "control", "leaving puts the border back")
navButtons.General.scripts.OnLeave(navButtons.General)
T.eq(navButtons.General.border.token, "accent", "leaving the current page keeps its border")
-- The off knob stands out from its track (3:1), in every built-in theme
-- and the kit's fallback palette.
local function lum(col)
    local sum = 0
    for i, w in ipairs({ 0.2126, 0.7152, 0.0722 }) do
        local x = col[i]
        x = x <= 0.03928 and x / 12.92 or ((x + 0.055) / 1.055) ^ 2.4
        sum = sum + w * x
    end
    return sum
end
local function contrast(a, b)
    local la, lb = lum(a), lum(b)
    if la < lb then la, lb = lb, la end
    return (la + 0.05) / (lb + 0.05)
end
local palettes = { fallback = Fettle.Kit.FALLBACK }
for key, t in pairs(F.Themes.builtin) do palettes[key] = t end
for key, t in pairs(palettes) do
    T.check(contrast(t.text, t.control) >= 3, key .. ": off knob on its track at least 3:1")
    T.check(contrast(t.onAccent, t.accent) >= 3, key .. ": on knob on its track at least 3:1")
    for _, back in ipairs({ "bg", "surface", "surface2" }) do
        for _, fore in ipairs({ "text", "muted", "dim" }) do
            T.check(contrast(t[fore], t[back]) >= 4.5, ("%s: %s on %s at least 4.5:1"):format(key, fore, back))
        end
        T.check(contrast(t.control, t[back]) >= 3, ("%s: control on %s at least 3:1"):format(key, back))
    end
end

-- Themes page (2.18): copy, change colours and fonts, delete.
-- The game's picker calls swatchFunc as it opens and on every drag.
local picker = { shown = false }
_G.ColorPickerFrame = picker
function picker:SetupColorPickerAndShow(info)
    self.info, self.shown = info, true
    self.r, self.g, self.b, self.a = info.r, info.g, info.b, info.opacity
    info.swatchFunc()
end
function picker:GetColorRGB() return self.r, self.g, self.b end
function picker:GetColorAlpha() return self.a end
function picker:IsShown() return self.shown end
function picker:Hide() self.shown = false if self.onHide then self.onHide() end end
function picker:HookScript(_, fn) self.onHide = fn end
local function drag(r, g, b, a)
    picker.r, picker.g, picker.b, picker.a = r, g, b, a or picker.a
    picker.info.swatchFunc()
end
local function swatch(words)
    local function walk(frame)
        for _, child in ipairs(frame.children) do
            if child.text == words and child:GetParent().chip then return child:GetParent() end
            local found = walk(child)
            if found then return found end
        end
    end
    return walk(win)
end
local applied = 0
F.bus.On("THEME_CHANGED", function() applied = applied + 1 end)
F.Themes.Set("raidsage")
F.OpenOptions("themes")
T.check(findText(win, "RaidSage is built in") ~= nil, "a built-in says so")
local accent = swatch("Accent")
T.check(accent ~= nil, "a swatch per colour")
T.eq(accent.chip.color[1], F.Themes.builtin.raidsage.accent[1], "showing the theme's colour")
-- A built-in asks for a copy before the picker opens.
accent:Click()
T.check(not picker.shown, "no picker on a built-in")
T.check(win.prompt:IsShown() and win.prompt.label.text:find("can't be changed", 1, true), "built-in: asks for a copy")
T.eq(win.prompt.input:GetText(), "RaidSage copy", "suggests a name")
win.prompt.input:SetText("Mine")
win.prompt.input.scripts.OnEnterPressed(win.prompt.input)
T.check(rawget(F.DB.account.themes, "Mine") ~= nil, "copy made")
T.check(picker.shown, "then the picker opens on the copy")
T.eq(next(F.DB.account.themes.Mine, next(F.DB.account.themes.Mine)), nil, "opening it changed nothing")
T.check(findText(win, "Based on RaidSage") ~= nil, "the page now edits the copy")
-- Dragging stores each colour; the screen catches up at most every 0.1 s.
F.Themes.Set("Mine")
picker.shown = false
applied = 0
accent:Click()
T.advance(0.2)
T.eq(applied, 0, "opening the picker on the theme in use changes nothing")
T.check(F.DB.account.themes.Mine.accent == nil, "and stores nothing")
drag(0, 1, 0)
drag(0, 0.9, 0)
T.eq(F.Themes.Resolve("Mine").accent[2], 0.9, "the latest colour is stored")
T.eq(F.Themes.Get("Mine", "accent")[2], 0.9, "Get reads the saved value")
T.eq(accent.chip.color[2], 0.9, "the swatch shows it")
T.eq(applied, 0, "not applied on every drag")
T.advance(0.2)
T.eq(applied, 1, "applied once after")
-- Cancel puts back the colour it started with.
picker.info.cancelFunc()
T.eq(F.Themes.Resolve("Mine").accent[1], F.Themes.builtin.raidsage.accent[1], "cancel puts it back")
-- Opacity only for backgrounds.
T.eq(picker.info.hasOpacity, false, "accent stays solid")
swatch("Window background"):Click()
T.eq(picker.info.hasOpacity, true, "backgrounds may be see-through")
drag(0.1, 0.1, 0.1, 0.5)
T.eq(F.Themes.Resolve("Mine").bg[4], 0.5, "opacity saved")
-- Right-click puts one back.
accent:Click()
drag(1, 0, 0)
accent:Click("RightButton")
T.eq(F.Themes.Resolve("Mine").accent[1], F.Themes.builtin.raidsage.accent[1], "right-click puts it back to the base")
T.check(F.DB.account.themes.Mine.accent == nil, "and stores nothing for it")
-- Switching the theme being edited closes the picker; late drags go nowhere.
accent:Click()
local stale = picker.info
local themeDropT = findExact(win, "Theme"):GetParent()
themeDropT.button:Click()
for _, row in ipairs(F.Kit.DropdownPopup().rows) do
    if row:IsShown() and row.label.text == "Neutral" then row:Click() break end
end
T.check(not picker.shown, "picker closed when another theme is picked")
picker.r, picker.g, picker.b = 0, 0, 1
stale.swatchFunc()
T.check(not win.prompt:IsShown(), "a late drag asks nothing")
T.eq(F.Themes.Resolve("Mine").accent[3], F.Themes.builtin.raidsage.accent[3], "and changes nothing")
themeDropT.button:Click()
for _, row in ipairs(F.Kit.DropdownPopup().rows) do
    if row:IsShown() and row.label.text == "Mine" then row:Click() break end
end
-- Changing page or closing the window closes our picker, not someone else's.
accent:Click()
F.OpenOptions("general")
T.check(not picker.shown, "picker closed on another page")
F.OpenOptions("themes")
accent:Click()
win:Hide()
T.check(not picker.shown, "and when the window closes")
F.OpenOptions("themes")
accent:Click()
picker:Hide() -- OK in the picker
picker.shown = true -- another addon opens it
F.OpenOptions("general")
T.check(picker.shown, "another addon's picker stays open")
picker.shown = false
F.OpenOptions("themes")
-- Fonts.
local headDrop = findExact(win, "Headings"):GetParent()
headDrop.button:Click()
for _, row in ipairs(F.Kit.DropdownPopup().rows) do
    if row:IsShown() and row.label.text == "JetBrains Mono" then row:Click() break end
end
T.eq(F.Themes.Resolve("Mine").fonts.head, F.Themes.FONTS.mono, "heading font changed")
-- Use it, then delete it (the name must be typed).
F.Themes.Set("raidsage")
findButton(win, "Use this theme"):Click()
T.eq(F.theme.key, "Mine", "the edited theme is used")
findButton(win, "Delete this theme"):Click()
win.prompt.input:SetText("mine?")
win.prompt.input.scripts.OnEnterPressed(win.prompt.input)
T.check(rawget(F.DB.account.themes, "Mine") ~= nil, "a wrong name doesn't delete")
win.prompt.input:SetText("Mine")
win.prompt.input.scripts.OnEnterPressed(win.prompt.input)
T.check(rawget(F.DB.account.themes, "Mine") == nil, "deleted")
T.eq(F.theme.key, "raidsage", "the profile goes back to RaidSage")
T.check(findText(win, "RaidSage is built in") ~= nil, "the page shows the theme in use")
-- Deleting a built-in is refused.
findButton(win, "Delete this theme"):Click()
T.check(not win.prompt:IsShown(), "no question for a built-in")
-- A theme deleted from chat: the page edits the one in use.
F.Themes.Copy("raidsage", "Gone")
F.OpenOptions("themes")
themeDropT.button:Click()
for _, row in ipairs(F.Kit.DropdownPopup().rows) do
    if row:IsShown() and row.label.text == "Gone" then row:Click() break end
end
SlashCmdList.FETTLE("theme delete Gone")
opts.Options.Refresh()
T.eq(themeDropT.button.label.text, "RaidSage", "after a delete elsewhere the page shows the theme in use")
-- Export and import (2.11).
F.DB.CreateProfile("Share me").theme = "neutral"
F.OpenOptions("profiles")
local manage = findExact(win, "Profile"):GetParent()
manage.button:Click()
for _, row in ipairs(F.Kit.DropdownPopup().rows) do
    if row:IsShown() and row.label.text == "Share me" then row:Click() break end
end
findButton(win, "Export this profile"):Click()
local tp = win.textPanel
T.check(tp:IsShown(), "export shows the string")
local exported = tp.box:GetText()
T.eq(exported:sub(1, 6), "!FTL1!", "a Fettle string")
T.check(not tp.go:IsShown(), "nothing to import while exporting")
tp.box:SetText("typed over")
tp.box.scripts.OnTextChanged(tp.box, true)
T.eq(tp.box:GetText(), exported, "the export can't be typed over")
tp.close:Click()
findButton(win, "Import a profile"):Click()
T.eq(tp.box:GetText(), "", "import starts empty")
T.eq(tp.go.label.text, "Check", "first it checks")
tp.box:SetText("nonsense")
tp.box.scripts.OnTextChanged(tp.box, true)
tp.go:Click()
T.check(tp.status.text:find("isn't a Fettle profile string", 1, true), "a bad string is explained")
tp.box:SetText(exported)
tp.box.scripts.OnTextChanged(tp.box, true)
tp.go:Click()
T.check(tp.status.text:find("Profile Share me", 1, true), "what it holds is shown")
T.eq(tp.go.label.text, "Import", "then it imports")
tp.go:Click()
T.check(not tp:IsShown() and win.prompt:IsShown(), "asks for a name")
T.eq(win.prompt.input:GetText(), "Share me (imported)", "suggests one that's free")
win.prompt.input.scripts.OnEnterPressed(win.prompt.input)
T.eq(F.DB.GetProfile("Share me (imported)").theme, "neutral", "imported")
-- The positions switch shows its real state on the next import.
findButton(win, "Import a profile"):Click()
T.eq(tp.withLayout, false, "positions off for a new import")

-- Status words never repeat themselves.
F.Modules.state.Units = { status = "missing", reason = "not installed" }
T.eq(F.Modules.StatusText("Units"), "not installed", "no doubled reason")
F.Modules.state.Units = { status = "failed", reason = "out of date for this game version" }
T.eq(F.Modules.StatusText("Units"), "can't load: out of date for this game version", "reason added when it says more")
F.OpenOptions("general")
opts.Options.Refresh()
local unitsToggle = findToggle(win, "Unit frames")
T.check(not unitsToggle.label.text:find("out of date", 1, true), "a long reason stays off the switch's line")
T.check(unitsToggle.label.text:find("can't load", 1, true), "the status word is on the line")
T.eq(unitsToggle.tip, "can't load: out of date for this game version", "the reason is the tooltip")

T.done("options")
