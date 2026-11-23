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
local F = T.loadAddon("Fettle")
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
T.eq(opts.Kit ~= nil, true, "kit loaded")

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
local probe = opts.Kit.Fill(win, "accent")
T.eq(probe.color[1], accent[1], "fill uses the theme colour")
F.Themes.Set("raidsage")
T.eq(probe.color[3], F.theme.accent[3], "fill restyled on theme change")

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

-- Profile picker and new profile prompt.
F.DB.CreateProfile("Raid")
local drop = findText(win, "This character uses"):GetParent()
drop.button:Click()
findButton(UIParent, "Raid"):Click()
T.eq(F.DB.char.override, "Raid", "character override set")
T.eq(F.DB.activeName, "Raid", "profile switched")
T.check(findText(win, "Active profile: Raid"), "active profile shown")
findButton(win, "New profile from defaults"):Click()
win.prompt.input:SetText("Tank")
win.prompt.input.scripts.OnEnterPressed(win.prompt.input)
T.check(F.DB.ProfileExists("Tank"), "new profile created")
T.check(not win.prompt:IsShown(), "prompt closes")
win.prompt.input:SetText("Tank")
findButton(win, "New profile from defaults"):Click()
win.prompt.input:SetText("Tank")
win.prompt.input.scripts.OnEnterPressed(win.prompt.input)
T.check(win.prompt.label.text:find("already exists", 1, true), "duplicate name refused")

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

-- Kit on its own (as the standalone builds use it): no theme set falls back.
local kitNs = {}
assert(loadfile("Fettle_Options/Kit.lua"))("Standalone", kitNs)
local fill = kitNs.Kit.Fill(UIParent, "accent")
T.eq(fill.color[1], 1, "kit works without a theme")

T.done("options")
