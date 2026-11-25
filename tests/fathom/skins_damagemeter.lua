-- Skins (roadmap 5.5): the game's damage meter in Fathom's look. The
-- header strip and window backgrounds flat theme colours in place (the
-- game's opacity still applies), header texts and bar texts in the
-- theme's faces at the game's sizes, bar fills flat with the game's class
-- colours kept (never SetStatusBarTexture, which would whiten them), the
-- bars' shadow art faded and faded again when the game sets it back, a
-- track and icon lines of the theme; bars from the pools styled on
-- acquire (scrolling, more sources, the breakdown, a second window), in
-- combat with secret amounts and names; nothing read, no fields written,
-- hooks set once; switched off with no reload (and after combat); theme
-- changes; the meter loading after Fathom; and the settings tab.
local T = dofile("tests/lib/wow.lua")
dofile("tests/lib/damagemeter.lua")(T)
local W, F, ns, skin, style, host, Themes, D
local hooked, hookCount

local WHITE = "Interface\\Buttons\\WHITE8x8"
local GAME_FONT = "Fonts\\ARIALN.TTF"

local function fieldsWritten() return T.fieldsWritten(T.damageMeter.frames, T.damageMeter.keys, hooked) end

-- A fresh world. opts: sv, late (the meter comes after Fathom), off (the
-- skin off in the profile).
local function world(opts)
    opts = opts or {}
    T.reset()
    T.settingsStub()
    T.installTooltip()
    hooked, hookCount = T.trackHooks()
    W = T.world
    if opts.sv then W.sv = opts.sv end
    if opts.off then
        W.sv = { FathomDB = { profiles = { Default = { Skins = { damagemeter = { enabled = false } } } } } }
    end
    if not opts.late then D = T.installDamageMeter() end
    T.addon("Fathom_Options")
    T.addon("Fathom_Skins")
    F = T.loadAddon("Fathom", { modulesOn = true })
    Themes = F.Themes
    T.login()
    T.strictFrames = true
    ns = W.addons.Fathom_Skins.ns
    host = ns.host
    skin = ns.Skins.byId.damagemeter
    style = skin and skin.style
end

local function font(fs) return (fs:GetFont()) end
local function size(fs) return select(2, fs:GetFont()) end
local function theme(token)
    local r, g, b, a = host:Color(token)
    return table.concat({ r, g, b, a or 1 }, ",")
end
local function flat(tex) return tex.flat and table.concat({ tex.flat[1], tex.flat[2], tex.flat[3], tex.flat[4] or 1 }, ",") end
local function colour(tex) local r, g, b = tex:GetVertexColor() return table.concat({ r, g, b }, ",") end
local function classColour(class) local c = RAID_CLASS_COLORS[class] return table.concat({ c.r, c.g, c.b }, ",") end
local function edgesShown(f)
    local e = style.edges[f]
    return e ~= nil and e[1]:IsShown()
end
local function track(bar) return style.fills[bar] and style.fills[bar].BACKGROUND end
local function setSkin(on)
    host:GetDB().damagemeter.enabled = on
    F.settingsPages.Skins.onChange(host, "damagemeter.enabled", on)
end

local CLASSES = { "WARRIOR", "MAGE", "PRIEST" }
local function sources(n)
    local out = {}
    for i = 1, n do
        out[i] = { name = "Player" .. i, class = CLASSES[(i - 1) % 3 + 1], amount = 1000 - i * 10 }
    end
    return out
end

-- Fathom's look on one bar.
local function barStyled(e, label)
    local bar = e.StatusBar
    T.eq(font(bar.Name), Themes.Font("body"), label .. ": the name in the theme's face")
    T.eq(size(bar.Name), 14, label .. ": at the game's size")
    T.eq(font(bar.Value), Themes.Font("bodyBold"), label .. ": the amount in the bold face")
    T.eq(bar.barTexture.texture, WHITE, label .. ": a flat fill")
    T.eq(bar.Background.alpha, 0, label .. ": the shadow art faded")
    T.eq(bar.BackgroundEdge.alpha, 0, label .. ": and its edge")
    T.check(track(bar) ~= nil and track(bar):IsShown(), label .. ": a track of the theme under the fill")
    T.check(edgesShown(e.Icon), label .. ": a line round the icon")
end

world()
local w1 = D.window(1)
local body, bold, head = Themes.Font("body"), Themes.Font("bodyBold"), Themes.Font("head")
T.check(body ~= GAME_FONT and bold ~= GAME_FONT, "the theme has its own faces")

---------------------------------------------------------------------------
-- The window, on by default
---------------------------------------------------------------------------
T.check(skin ~= nil and skin.active, "the damage meter skin is on by default and active")
T.eq(host:GetDB().damagemeter.enabled, true, "on by default (the Skins module itself is opt-in)")
T.eq(flat(w1.Header), theme("surface"), "the header strip flat surface, in place")
T.eq(w1.Header.atlas, nil, "the game's header art replaced")
T.eq(w1.Header.height, 32, "the header keeps the game's size")
T.check(edgesShown(w1), "a line round the header")
T.eq(style.edges[w1][1].points[1][2], w1.Header, "round the header, not the window")
T.eq(font(w1.SessionTimer), bold, "the timer in the bold face")
T.eq(size(w1.SessionTimer), 13, "at the game's size")
T.eq(font(w1.DamageMeterTypeDropdown.TypeName), head, "the meter's type in the heading face")
T.eq(table.concat({ w1.DamageMeterTypeDropdown.TypeName:GetTextColor() }, ","):sub(1, 3), theme("text"):sub(1, 3), "in the theme's text colour")
T.eq(font(w1.SessionDropdown.SessionName), bold, "the session name in the bold face")
T.eq(flat(w1.MinimizeContainer.Background), theme("bg"), "the window's background flat bg")
T.eq(font(w1.MinimizeContainer.NotActive), body, "the empty-meter text in the body face")
T.eq(w1.SettingsDropdown.Icon.atlas, "common-dropdown-a-button-settings-shadowless", "the settings button is the game's")
T.eq(w1.DamageMeterTypeDropdown.Arrow.atlas, "common-dropdown-a-arrow", "the dropdown arrow is the game's")
T.eq(w1.MinimizeContainer.ScrollBar.alpha, 0.3, "the scroll bar is the game's")
T.eq(D.meter.parent, UIParent, "the meter stays where the game put it")
barStyled(w1.MinimizeContainer.LocalPlayerEntry, "your own bar")
T.eq(fieldsWritten(), "", "no fields written on the game's frames")

---------------------------------------------------------------------------
-- Bars from the pool, with the game's class colours
---------------------------------------------------------------------------
D.set(1, sources(3))
local bars = D.bars(1)
T.eq(#bars, 3, "three bars shown")
for i, e in ipairs(bars) do
    barStyled(e, "bar " .. i)
    T.eq(colour(e.StatusBar.barTexture), classColour(CLASSES[i]), "bar " .. i .. ": the game's class colour kept")
    T.eq(e.StatusBar.Name.text, "Player" .. i, "bar " .. i .. ": the game's name")
    T.eq(e.StatusBar.Value.text, 1000 - i * 10, "bar " .. i .. ": the game's amount")
end
T.eq(D.statusBarTextureCalls, 0, "SetStatusBarTexture never called (it would whiten the class colours)")
T.eq(bars[1].StatusBar.barColor, nil, "nor SetStatusBarColor")
T.eq(hookCount[D.meter].SetupSessionWindow, 1, "the window setup hooked once")
T.eq(hookCount[w1.MinimizeContainer.ScrollBox].Update, 1, "the bar list hooked once")
T.eq(hookCount[w1.MinimizeContainer.SourceWindow.ScrollBox].Update, 1, "the breakdown's list hooked once")
T.eq(hookCount[bars[1]].UpdateBackground, 1, "each bar's UpdateBackground hooked once")
T.eq(#bars[1].hooks, 0, "no script hooked on a bar")
T.eq(next(w1.hooks), nil, "nor on the window")

-- The game's updates: the same bars filled in again (no new acquire).
D.set(1, { { name = "Player1", class = "WARRIOR", amount = 5000 }, { name = "Player2", class = "MAGE", amount = 4000 },
    { name = "Player3", class = "PRIEST", amount = 10 } })
T.eq(D.bars(1)[1].StatusBar.Value.text, 5000, "the game's new amount")
barStyled(D.bars(1)[1], "after an update")

-- More sources than fit: scrolling hands out pooled bars.
D.set(1, sources(10))
for i, e in ipairs(D.bars(1)) do barStyled(e, "10 sources, bar " .. i) end
D.scroll(1, 4)
for i, e in ipairs(D.bars(1)) do
    barStyled(e, "scrolled, bar " .. i)
    T.eq(colour(e.StatusBar.barTexture), classColour(e.classFilename), "scrolled, bar " .. i .. ": its class colour")
end
D.scroll(1, 0)
T.eq(fieldsWritten(), "", "no fields written by the updates")

-- Edit Mode's settings: the game sets the art's alpha back, the hook fades it.
D.style("Bordered")
for i, e in ipairs(D.bars(1)) do
    T.eq(e.StatusBar.Background.alpha, 0, "Bordered style, bar " .. i .. ": the art faded again")
    T.eq(e.StatusBar.Background.atlas, "UI-HUD-CoolDownManager-Bar-BG", "the game still picks its art")
end
D.style("Default")
D.bgAlpha(0.4)
T.eq(w1.MinimizeContainer.Background.alpha, 0.4, "Edit Mode's background opacity still applies")
T.eq(flat(w1.MinimizeContainer.Background), theme("bg"), "to the flat colour")
T.eq(D.bars(1)[1].StatusBar.Background.alpha, 0, "a bar's art stays faded")
D.textScale(1.2)
T.eq(D.bars(1)[1].StatusBar.Name:GetTextScale(), 1.2, "Edit Mode's text size still applies")
T.eq(font(D.bars(1)[1].StatusBar.Name), body, "in the theme's face")
D.classColours(false)
T.eq(colour(D.bars(1)[1].StatusBar.barTexture), "0.5,0.5,0.5", "class colours off in Edit Mode: the game's colour")
D.classColours(true)
T.eq(colour(D.bars(1)[1].StatusBar.barTexture), classColour("WARRIOR"), "and back on")
D.minimize(1, true)
T.check(not w1.MinimizeContainer:IsShown(), "minimizing is the game's")
D.minimize(1, false)
D.timer(1, 75)
T.eq(w1.SessionTimer.text, "[1:15] ", "the timer's text is the game's")
T.eq(font(w1.SessionTimer), bold, "in the bold face")

---------------------------------------------------------------------------
-- Combat, with secret amounts and names
---------------------------------------------------------------------------
T.enterCombat()
W.damageSecret = true
local ok, err = pcall(D.set, 1, sources(12))
T.check(ok, "secret amounts raise nothing: " .. tostring(err))
ok, err = pcall(D.scroll, 1, 6)
T.check(ok, "scrolling in combat raises nothing: " .. tostring(err))
for i, e in ipairs(D.bars(1)) do
    barStyled(e, "in combat, bar " .. i)
    T.check(e.StatusBar.Value.secretAspects.Text and e.StatusBar.Name.secretAspects.Text,
        "in combat, bar " .. i .. ": the secret text is the game's")
    T.check(e.StatusBar.secretAspects.BarValue, "in combat, bar " .. i .. ": a secret bar value")
    T.eq(colour(e.StatusBar.barTexture), classColour(e.classFilename), "in combat, bar " .. i .. ": its class colour")
end
T.eq(#W.secureCalls, 0, "no protected calls in combat")
D.scroll(1, 0)
W.damageSecret = false
T.leaveCombat()
T.eq(fieldsWritten(), "", "no fields written in combat")

---------------------------------------------------------------------------
-- The breakdown, and a second window
---------------------------------------------------------------------------
local source = w1.MinimizeContainer.SourceWindow
D.openSource(1, 1, { { name = "Fireball", amount = 600 }, { name = "Frostbolt", amount = 300 }, { name = "Arcane Missiles", amount = 100 } })
T.check(source:IsShown(), "a click on a bar opens the game's breakdown")
T.eq(source.Background.alpha, 0, "its art (with a shadow margin) faded")
T.eq(source.Background.atlas, "common-dropdown-bg", "not replaced")
local panel = style.fills[source] and style.fills[source].BACKGROUND
T.check(panel ~= nil and panel:IsShown(), "a panel of Fathom's in its place")
T.eq(table.concat({ panel:GetVertexColor() }, ","):sub(1, 5), theme("bg"):sub(1, 5), "in bg")
T.eq(table.concat({ panel.points[1][4], panel.points[1][5], panel.points[2][4], panel.points[2][5] }, ","), "20,-15,-22,17",
    "hugging the bars, at the game's scroll box insets")
T.check(edgesShown(source), "with a line")
T.eq(style.edges[source][1].points[1][2], panel, "round the panel")
for i, e in ipairs(D.sourceBars(1)) do barStyled(e, "breakdown bar " .. i) end
T.eq(D.sourceBars(1)[1].StatusBar.Name.text, "Fireball", "the game's spell names")
-- The breakdown refreshes on every update: its initializer runs SetStyle
-- and UpdateBackground on each bar again.
D.refreshSource(1)
D.refreshSource(1)
for i, e in ipairs(D.sourceBars(1)) do
    T.eq(e.StatusBar.Background.alpha, 0, "breakdown refreshed, bar " .. i .. ": the art stays faded")
    barStyled(e, "breakdown refreshed, bar " .. i)
end

D.newWindow()
local w2 = D.window(2)
T.check(w2 and w2:IsShown(), "the game shows a second window")
T.eq(flat(w2.Header), theme("surface"), "styled at once")
T.eq(font(w2.DamageMeterTypeDropdown.TypeName), head, "its header texts too")
D.set(2, sources(4))
for i, e in ipairs(D.bars(2)) do barStyled(e, "second window, bar " .. i) end
T.eq(hookCount[w2.MinimizeContainer.ScrollBox].Update, 1, "its list hooked once")
D.newWindow()
T.eq(hookCount[w2.MinimizeContainer.ScrollBox].Update, 1, "a third window doesn't hook the second again")
T.eq(hookCount[D.meter].SetupSessionWindow, 1, "nor the meter")
T.eq(fieldsWritten(), "", "no fields written by the breakdown and new windows")

---------------------------------------------------------------------------
-- Theme change
---------------------------------------------------------------------------
Themes.Set("neutral")
T.eq(flat(w1.Header), theme("surface"), "a theme change recolours the header")
T.eq(font(D.bars(1)[1].StatusBar.Name), Themes.Font("body"), "and the bars' faces")
T.eq(table.concat({ track(D.bars(1)[1].StatusBar):GetVertexColor() }, ","):sub(1, 5), theme("surface"):sub(1, 5), "and the tracks")
Themes.Set("raidsage")
T.eq(flat(w1.Header), theme("surface"), "and back")

---------------------------------------------------------------------------
-- Off: the game's look, with no reload
---------------------------------------------------------------------------
local b1 = D.bars(1)[1]
setSkin(false)
T.check(not skin.active, "off")
T.check(style:IsEmpty(), "nothing restyled")
T.eq(w1.Header.atlas, "ui-damagemeters-header-bar", "the header's art back")
T.eq(w1.Header.flat, nil, "no flat colour")
T.eq(w1.MinimizeContainer.Background.atlas, "damagemeters-background", "the window's background back")
T.eq(w1.MinimizeContainer.Background.alpha, 0.4, "at Edit Mode's opacity")
T.eq(source.Background.alpha, 1, "the breakdown's art back")
T.check(not panel:IsShown() and not edgesShown(source), "and no panel")
T.eq(b1.StatusBar.barTexture.atlas, "UI-HUD-CoolDownManager-Bar", "the bar's fill back")
T.check(D.statusBarTextureCalls > 0, "the game's way: SetStatusBarTexture on the bar (which whitens the fill)")
T.eq(b1.StatusBar.barTexture.texture, nil, "no flat file left")
for i, e in ipairs(D.bars(1)) do
    T.eq(colour(e.StatusBar.barTexture), classColour(e.classFilename), "restored bar " .. i .. ": its class colour kept")
end
local calls = D.statusBarTextureCalls
D.set(1, { { name = "Player1", class = "WARRIOR", amount = 900 } })
T.eq(colour(D.bars(1)[1].StatusBar.barTexture), classColour("WARRIOR"), "and after the game's next update (it caches the colour)")
T.eq(D.statusBarTextureCalls, calls, "the game never sets the fill again itself")
T.eq(b1.StatusBar.Background.alpha, 1, "the shadow art back")
T.eq(b1.StatusBar.Name.fontObject, _G.NumberFontNormal, "the name follows its font object again")
T.eq(font(b1.StatusBar.Name), GAME_FONT, "the game's font")
T.eq(w1.SessionTimer.fontObject, _G.GameFontNormalMed1, "the timer too")
T.eq(table.concat({ w1.SessionTimer:GetTextColor() }, ","), "1,0.82,0,1", "in the game's gold")
T.check(not edgesShown(w1) and not edgesShown(b1.Icon), "no lines")
T.check(not track(b1.StatusBar):IsShown(), "no track")
D.style("Bordered")
T.eq(b1.StatusBar.Background.alpha, 1, "off: the hook leaves the game's art alone")
D.style("Default")
D.set(1, sources(9))
D.scroll(1, 3)
T.check(style:IsEmpty(), "off: new bars stay the game's")
T.eq(font(D.bars(1)[#D.bars(1)].StatusBar.Name), GAME_FONT, "in the game's font")
setSkin(true)
for i, e in ipairs(D.bars(1)) do barStyled(e, "on again, bar " .. i) end
T.eq(flat(w1.Header), theme("surface"), "the header too")
T.eq(hookCount[D.meter].SetupSessionWindow, 1, "hooks not set again")

-- Switching off in combat waits for the end of combat.
T.enterCombat()
setSkin(false)
T.check(skin.active and w1.Header.flat ~= nil, "still on in combat")
T.leaveCombat()
T.check(not skin.active and w1.Header.atlas == "ui-damagemeters-header-bar", "off when combat ends")
T.eq(fieldsWritten(), "", "no fields written switching on and off")

-- A profile with the skin off.
world({ off = true })
T.check(not skin.active, "a profile with the skin off")
T.eq(D.window(1).Header.atlas, "ui-damagemeters-header-bar", "the game's look")
T.check(style:IsEmpty(), "nothing restyled")

---------------------------------------------------------------------------
-- The meter loads after Fathom
---------------------------------------------------------------------------
world({ late = true })
T.check(not skin.active, "no meter yet: not active")
D = T.installDamageMeter()
T.fire("ADDON_LOADED", "Blizzard_DamageMeter")
T.check(skin.active, "active once Blizzard_DamageMeter loads")
T.eq(flat(D.window(1).Header), theme("surface"), "and restyled")
T.fire("ADDON_LOADED", "Blizzard_DamageMeter")
T.eq(hookCount[D.meter].SetupSessionWindow, 1, "hooked once when it fires twice")
-- Loaded in combat: styled when combat ends.
world({ late = true })
T.enterCombat()
D = T.installDamageMeter()
T.fire("ADDON_LOADED", "Blizzard_DamageMeter")
T.eq(D.window(1).Header.flat, nil, "loaded in combat: waits")
T.leaveCombat()
T.eq(flat(D.window(1).Header), theme("surface"), "styled when combat ends")
-- A client without the meter: nothing.
world({ late = true })
T.fire("ADDON_LOADED", "Blizzard_DamageMeter")
T.check(not skin.active, "no meter on this client: nothing done")

---------------------------------------------------------------------------
-- The settings tab, at 100% and 130% text
---------------------------------------------------------------------------
local function settingsChecks(label)
    local page = F.settingsPages.Skins
    local inTab, entries = false, {}
    for _, e in ipairs(page.options) do
        if e.type == "tab" then inTab = e.text == "Damage meter" elseif inTab then entries[#entries + 1] = e end
    end
    local kinds = {}
    for _, e in ipairs(entries) do
        kinds[#kinds + 1] = e.type .. ":" .. tostring(e.key)
        if e.tip then T.check(e.tip:find("%.$"), "tip is a sentence: " .. e.tip) end
        if e.type == "text" then T.check(e.text:find("^%u") and e.text:find("%.$"), "text is a sentence: " .. e.text) end
    end
    T.eq(table.concat(kinds, ","), "toggle:damagemeter.enabled,text:nil,text:nil", label .. ": an on/off switch and two notes")
    T.check(entries[3].text:find("Edit Mode", 1, true), label .. ": says Edit Mode places and sizes it")
    SlashCmdList.FATHOM("")
    local Options = W.addons.Fathom_Options.ns.Options
    Options.Show("Skins")
    local shown = Options.pages.Skins
    local found = false
    for n, words in ipairs(shown.controls.tabs.labels) do
        Options.subButtons[n]:Click()
        T.eq(shown.controls.tabs.selected, n, ("%s: %s opens"):format(label, words))
        if words == "Damage meter" then found = true end
    end
    T.check(found, label .. ": the Damage meter tab is clickable")
end
world()
settingsChecks("100% text")
T.fire("PLAYER_LOGOUT")
T.saveVariables("FathomDB")
T.eq(W.sv.FathomDB.profiles.Default.Skins, nil, "defaults aren't saved")
world({ sv = { FathomDB = { windowText = 1.3 } } })
settingsChecks("130% text")

T.done("skins_damagemeter")
