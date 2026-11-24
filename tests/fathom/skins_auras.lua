-- Skins (roadmap 2.9): your buffs and debuffs, the game's own icons in
-- Fathom's look. Each aura button's icon trimmed with a line of the theme
-- round it, its count, time left and dispel letter in the theme's fonts
-- at the game's sizes; the time's text left the game's (no hook on
-- UpdateDuration, no work per frame); the private aura anchors and
-- consolidated buffs left alone; no fields written on the game's frames;
-- right-click still cancels a buff, in combat too; Edit Mode's example
-- icons; one choice per frame (Fathom's look, the game's, hidden), hidden
-- with no /reload to come back, queued out of combat and put off while
-- Edit Mode is open; zhTW's font object on every frame left alone;
-- theme changes; the game's frames loaded after Fathom; and the settings
-- tab at 100% and 130% text.
local T = dofile("tests/lib/wow.lua")
dofile("tests/lib/auras.lua")(T)
local W, F, ns, skin, style, host, Themes, A
T.auditHeld = true

local CROP = "0.08,0.92,0.08,0.92"
local GAME_FONT = "Fonts\\FRIZQT__.TTF"
local hooked, hookCount

local function fieldsWritten() return T.fieldsWritten(T.auras.frames, T.auras.keys, hooked) end

-- A fresh world. opts: sv, late (the game's frames come after Fathom),
-- zhTW (the zhTW client's smaller time font, tests/lib/auras.lua).
local function world(opts)
    opts = opts or {}
    T.reset()
    T.settingsStub()
    T.installTooltip()
    hooked, hookCount = T.trackHooks()
    W = T.world
    if opts.sv then W.sv = opts.sv end
    if not opts.late then A = T.installAuras(opts) end
    T.addon("Fathom_Options")
    T.addon("Fathom_Skins")
    F = T.loadAddon("Fathom", { modulesOn = true })
    Themes = F.Themes
    T.login()
    T.strictFrames = true
    ns = W.addons.Fathom_Skins.ns
    host = ns.host
    skin = ns.Skins.byId.auras
    style = skin and skin.style
end

local function font(fs) return (fs:GetFont()) end
local function size(fs) return select(2, fs:GetFont()) end
local function coords(tex) return table.concat({ tex:GetTexCoord() }, ","):gsub("0%.92000000000000%d*", "0.92") end
local function cropped(tex)
    local l, t, _, b, r = tex:GetTexCoord()
    return string.format("%.2f,%.2f,%.2f,%.2f", l, r, t, b)
end
local function db() return host:GetDB().auras end
local LABELS = { buffs = "Your buffs", debuffs = "Your debuffs" }
local function entryFor(key)
    for _, e in ipairs(F.settingsPages.Skins.options) do
        if e.type == "dropdown" and e.label == LABELS[key] then return e end
    end
end
local function choose(key, v) entryFor(key).set(v) end
local function edgesShown(b)
    local e = style.edges[b]
    return e ~= nil and e[1]:IsShown()
end

local BUFFS = {
    { icon = 1, duration = 600, left = 300 },             -- 5 minutes left
    { icon = 2, duration = 3600, left = 45, count = 3 },  -- 45 seconds, 3 stacks
    { icon = 3, duration = 0 },                           -- no duration
    { icon = 4, duration = 3600, left = 1800, enchant = true },
}
local DEBUFFS = {
    { icon = 10, duration = 30, left = 20, dispel = "Magic" },
    { icon = 11, duration = 0, count = 2 },
}

world()
---------------------------------------------------------------------------
-- Fathom's look on both frames, the default
---------------------------------------------------------------------------
T.check(skin ~= nil and skin.active, "the buffs and debuffs skin is on by default and active")
T.eq(db().buffs.enabled, true, "buffs: Fathom's look by default")
T.eq(db().debuffs.hideGame, false, "debuffs: not hidden by default")
T.eq(db().duration, nil, "no time format setting (dropped in review: it would stop in combat)")
local body, bold = Themes.Font("body"), Themes.Font("bodyBold")
T.check(body ~= GAME_FONT and bold ~= GAME_FONT, "the theme has its own faces")
for _, f in ipairs({ A.buff, A.debuff }) do
    local buttons = A.buttons(f)
    T.eq(#buttons, f == A.buff and 32 or 16, f.name .. ": every button the game made")
    for i, b in ipairs(buttons) do
        local label = f.name .. " button " .. i
        T.eq(cropped(b.Icon), CROP, label .. ": the icon's edge trimmed")
        T.check(edgesShown(b), label .. ": a line of the theme round it")
        T.eq(T.rgb(style.edges[b][1].color or { b.Icon:GetVertexColor() }), T.rgb({ host:Color("line2") }), label .. ": in line2")
        T.eq(style.edges[b][1].points[1][2], b.Icon, label .. ": round the icon, not the time under it")
        T.eq(font(b.Count), bold, label .. ": the count in the theme's bold face")
        T.eq(size(b.Count), 14, label .. ": at the game's size")
        T.eq(font(b.Duration), body, label .. ": the time left in the theme's face")
        T.eq(size(b.Duration), 10, label .. ": at the game's size")
        T.eq(font(b.Symbol), bold, label .. ": the dispel letter in the bold face")
        T.check(b.scripts.OnClick == b.OnClick, label .. ": the game's own click")
    end
end
for _, a in ipairs(A.debuff.PrivateAuraAnchors) do
    T.eq(style.edges[a], nil, "a private aura anchor is left alone")
    T.eq(#a.children, 0, "nothing of Fathom's made in it")
end
T.eq(cropped(A.buff.ConsolidatedBuffs.Icon), "0.11,0.39,0.22,0.78", "consolidated buffs keep the game's icon coordinates")
T.eq(A.buff.parent, UIParent, "the buff frame stays where the game put it")
T.eq(fieldsWritten(), "", "no fields written on the game's frames")

-- The game's updates: its own time text, nothing of Fathom's per frame.
A.set(BUFFS, DEBUFFS)
A.tick(0)
local b1, b2, b3, b4 = unpack(A.buttons(A.buff))
local d1, d2 = unpack(A.buttons(A.debuff))
T.eq(b1.Duration.text, "5 m", "5 minutes left: the game's text")
T.eq(b2.Duration.text, "45 s", "45 seconds left: the game's text")
T.eq(b2.Count.text, 3, "the count is the game's")
T.check(not b3.Duration:IsShown(), "no duration: no time shown (the game's)")
T.eq(b4.Duration.text, "30 m", "a weapon enchant too")
T.check(b4.TempEnchantBorder:IsShown(), "the weapon enchant keeps its border")
T.eq(d1.Duration.text, "20 s", "a debuff's time")
T.eq(d1.DebuffBorder.atlas, "ui-debuff-border-Magic-noicon", "the dispel colour is the game's")
T.check(d1.DebuffBorder:IsShown() and d1.Symbol:IsShown(), "the dispel border and letter show")
T.eq(font(b1.Duration), body, "the font stays through the game's updates")
T.eq(cropped(b1.Icon), CROP, "and the trim, after the game set the icon")
T.eq(b1.Icon.texture, 1, "the icon is the game's")
A.tick(61)
T.eq(b1.Duration.text, "4 m", "a minute later: 4 m")
T.eq(font(b1.Duration), body, "the font stays through every frame's update")
T.eq(fieldsWritten(), "", "no fields written by the updates")
T.eq(hookCount[b1], nil, "nothing hooked on the buttons (no UpdateDuration hook)")
T.eq(hookCount[A.buff].TryEditModeUpdateAuraButtons, 1, "the Edit Mode pass hooked once on each frame")

-- Combat: the game's updates go on, Fathom's hooks call nothing protected.
T.enterCombat()
A.set({ { icon = 5, duration = 120, left = 100 } }, nil)
A.tick(0)
T.eq(b1.Duration.text, "2 m", "in combat: the game's text (100 s: 2 m)")
T.eq(font(b1.Count), bold, "the count keeps Fathom's font in combat")
T.eq(#W.secureCalls, 0, "no protected calls in combat")
T.secure(function() b1:Click("RightButton") end)
T.eq(A.cancelled[#A.cancelled], "player:1:HELPFUL", "right-click cancels the buff, in combat")
-- A secret time left (WoW Forever in combat): left as the game wrote it.
W.aurasSecret = true
local ok, err = pcall(A.tick, 1)
T.check(ok, "a secret time left raises nothing: " .. tostring(err))
T.check(b1.Duration.secretAspects.Text == true and b1.Duration.text == 99, "a secret time left is shown as the game wrote it")
W.aurasSecret = false
T.leaveCombat()
T.eq(fieldsWritten(), "", "no fields written in combat")

---------------------------------------------------------------------------
-- Edit Mode's example icons
---------------------------------------------------------------------------
A.editMode(true)
T.eq(A.buttons(A.buff)[5].Duration.text, "5 m", "Edit Mode's example times are the game's")
T.eq(font(A.buttons(A.buff)[5].Duration), body, "in the theme's face again after the game gave them its font")
T.eq(font(A.buttons(A.debuff)[3].Duration), body, "on the debuff frame too")
A.editMode(false)
T.eq(font(A.buttons(A.buff)[5].Duration), body, "and after Edit Mode")
T.eq(fieldsWritten(), "", "no fields written in Edit Mode")

---------------------------------------------------------------------------
-- The game's look on one frame, then hidden
---------------------------------------------------------------------------
A.set(BUFFS, DEBUFFS)
choose("buffs", "game")
T.eq(entryFor("buffs").get(), "game", "buffs: the game's look")
T.eq(coords(b1.Icon), "0,0,0,1,1,0,1,1", "the buff icons' coordinates back")
T.check(not edgesShown(b1), "Fathom's line hidden")
T.eq(font(b1.Duration), GAME_FONT, "the game's font back")
T.eq(b1.Duration.fontObject, _G.GameFontNormalSmall, "following its font object again")
A.tick(0)
T.eq(font(d1.Count), bold, "the debuffs keep Fathom's look")
T.check(skin.active, "the skin stays on while one frame has Fathom's look")
T.eq(A.buff.parent, UIParent, "the game's look doesn't hide it")

choose("buffs", "none")
T.check(ns.AurasHidden("buffs"), "hidden: held by the hider")
T.check(A.buff.parent ~= UIParent and not A.buff.parent:IsShown(), "under a hidden frame of Fathom's")
T.check(not A.buff:IsVisible(), "the buffs are off the screen")
T.check(A.debuff:IsVisible(), "the debuffs still show")
T.eq(A.debuff.points[1][2], A.buff, "and stay anchored where the game put them")
A.set(BUFFS, nil)
T.check(b1:IsShown(), "the game keeps the hidden frame up to date")
choose("buffs", "fathom")
T.eq(A.buff.parent, UIParent, "Fathom's look: back under UIParent")
T.check(not T.said("/reload"), "no /reload needed")
T.eq(cropped(b1.Icon), CROP, "and in Fathom's look again")

-- Hidden asked in combat: done when combat ends.
T.enterCombat()
choose("debuffs", "none")
T.eq(A.debuff.parent, UIParent, "in combat: not moved")
T.eq(#W.secureCalls, 0, "and no protected call")
T.leaveCombat()
T.check(ns.AurasHidden("debuffs"), "hidden once combat ends")
T.check(not A.debuff:IsVisible(), "the debuffs are off the screen")

-- Neither frame in Fathom's look: the skin is off, everything given back.
choose("buffs", "game")
T.eq(db().enabled, false, "no frame in Fathom's look: the skin is off")
T.check(not skin.active, "and inactive")
T.check(style:IsEmpty(), "nothing restyled")
T.check(ns.AurasHidden("debuffs"), "hidden works with the skin off")
choose("debuffs", "game")
T.eq(A.debuff.parent, UIParent, "the game's look: the debuffs back")
choose("debuffs", "fathom")
T.check(skin.active, "a frame in Fathom's look turns the skin on again")
T.eq(font(d1.Count), bold, "debuffs in Fathom's look")
T.eq(font(b1.Count), font(_G.NumberFontNormal), "buffs keep the game's")
T.eq(fieldsWritten(), "", "no fields written by the choices")
T.checkHeldParents("choices")

---------------------------------------------------------------------------
-- Hidden while Edit Mode is open: put off until it closes
---------------------------------------------------------------------------
world()
A.editMode(true)
local selected = 0
local realHide = A.buff.scripts.OnHide
A.buff.scripts.OnHide = function(self) selected = selected + 1 return realHide(self) end
choose("buffs", "none")
T.eq(A.buff.parent, UIParent, "Edit Mode open: the buff frame isn't moved yet")
T.eq(selected, 0, "and its OnHide (ClearSelectedSystem) doesn't run as Fathom's")
T.check(not ns.AurasHidden("buffs"), "not held yet")
choose("debuffs", "game")
T.eq(A.buff.parent, UIParent, "another change in Edit Mode doesn't hold it either")
A.editMode(false)
T.check(ns.AurasHidden("buffs"), "held once Edit Mode closes")
T.check(not A.buff:IsVisible(), "the buffs are off the screen")
T.eq(selected, 1, "its OnHide ran once, after Edit Mode")
A.editMode(true)
choose("buffs", "game")
T.eq(A.buff.parent, UIParent, "showing it again doesn't wait for Edit Mode")
A.editMode(false)
T.eq(A.buff.parent, UIParent, "and nothing is held when it closes")
-- Asked in combat with Edit Mode closed, then Release: back with no reload.
T.enterCombat()
choose("buffs", "none")
T.leaveCombat()
T.check(ns.AurasHidden("buffs"), "a hold queued in combat runs after it")
choose("buffs", "fathom")
T.eq(A.buff.parent, UIParent, "and Release brings it back")
T.eq(fieldsWritten(), "", "no fields written around Edit Mode")
T.checkHeldParents("edit mode")

---------------------------------------------------------------------------
-- zhTW: the game gives the time a font object on every frame
---------------------------------------------------------------------------
world({ zhTW = true })
A.set({ { icon = 1, duration = 7200, left = 5000 }, { icon = 2, duration = 600, left = 300 } }, nil)
local z1, z2 = unpack(A.buttons(A.buff))
local before = A.fontObjectSets
local ok2, err2 = pcall(function() for _ = 1, 5 do A.tick(1) end end)
T.check(ok2, "the zhTW updates raise nothing: " .. tostring(err2))
T.eq(A.fontObjectSets - before, 10, "the game sets the font once a frame per timed button, nothing more")
T.eq(z1.Duration.fontObject, _G.GameFontHighlightSmall2, "over an hour: the game's smaller font, left alone")
T.eq(z2.Duration.fontObject, _G.GameFontNormalSmall, "under an hour: the game's default font, left alone")
T.eq(style.fonts[z1.Duration], nil, "Fathom never sets the time's font on zhTW")
T.eq(font(z1.Count), Themes.Font("bodyBold"), "the count still takes Fathom's font")
T.eq(cropped(z1.Icon), CROP, "and the icon its trim")
A.editMode(true)
A.editMode(false)
T.eq(style.fonts[z1.Duration], nil, "nor after Edit Mode")
T.eq(fieldsWritten(), "", "no fields written on zhTW")
_G.SMALLER_AURA_DURATION_FONT_MIN_THRESHOLD = nil

---------------------------------------------------------------------------
-- A theme change
---------------------------------------------------------------------------
world()
Themes.Set("neutral")
local b = A.buttons(A.buff)[1]
T.eq(font(b.Count), Themes.Font("bodyBold"), "a theme change restyles the count")
T.eq(T.rgb(style.edges[b][1].color or { 0 }), T.rgb({ host:Color("line2") }), "and the line")
Themes.Set("raidsage")
T.eq(font(b.Count), Themes.Font("bodyBold"), "and back")

---------------------------------------------------------------------------
-- The game's frames load after Fathom
---------------------------------------------------------------------------
world({ late = true })
T.check(not skin.active, "no frames yet: not active")
A = T.installAuras()
T.fire("ADDON_LOADED", "Blizzard_BuffFrame")
T.check(skin.active, "active once Blizzard_BuffFrame loads")
T.eq(cropped(A.buttons(A.buff)[1].Icon), CROP, "and restyled")

-- A profile saved before the skin existed: the defaults.
world({ sv = { FathomDB = { profiles = { Default = { Skins = { tracker = { enabled = true } } } } } } })
T.check(skin.active, "an older profile gets the skin's defaults")

---------------------------------------------------------------------------
-- The settings tab, at 100% and 130% text
---------------------------------------------------------------------------
local function settingsChecks(label)
    local page = F.settingsPages.Skins
    local inTab, entries = false, {}
    for _, e in ipairs(page.options) do
        if e.type == "tab" then inTab = e.text == "Buffs and debuffs" elseif inTab then entries[#entries + 1] = e end
    end
    local kinds = {}
    for _, e in ipairs(entries) do
        kinds[#kinds + 1] = e.type .. ":" .. tostring(e.key or e.label)
        if e.tip then T.check(e.tip:find("%.$"), "tip is a sentence: " .. e.tip) end
        if e.type == "text" then T.check(e.text:find("^%u") and e.text:find("%.$"), "text is a sentence: " .. e.text) end
        T.check(not ((e.text or "") .. (e.tip or "") .. (e.label or "")):find("{name}", 1, true), "the name filled in")
    end
    T.eq(table.concat(kinds, ","), "dropdown:Your buffs,dropdown:Your debuffs,text:nil,text:nil",
        label .. ": a choice per frame and two notes, no time format")
    for i = 1, 2 do
        local choices = {}
        for _, c in ipairs(entries[i].choices) do choices[#choices + 1] = c.value end
        T.eq(table.concat(choices, ","), "fathom,game,none", label .. ": " .. entries[i].label .. ": Fathom's, the game's or hidden")
    end
    T.check(entries[3].text:find("Edit Mode", 1, true), label .. ": says Edit Mode places and sizes them")
    SlashCmdList.FATHOM("")
    local Options = W.addons.Fathom_Options.ns.Options
    Options.Show("Skins")
    local shown = Options.pages.Skins
    local found = false
    for n, words in ipairs(shown.controls.tabs.labels) do
        Options.subButtons[n]:Click()
        T.eq(shown.controls.tabs.selected, n, ("%s: %s opens"):format(label, words))
        if words == "Buffs and debuffs" then found = true end
    end
    T.check(found, label .. ": the Buffs and debuffs tab is clickable")
end
world()
settingsChecks("100% text")
T.fire("PLAYER_LOGOUT")
T.saveVariables("FathomDB")
T.eq(W.sv.FathomDB.profiles.Default.Skins, nil, "defaults aren't saved")
world({ sv = { FathomDB = { windowText = 1.3 } } })
settingsChecks("130% text")

T.done("skins_auras")
