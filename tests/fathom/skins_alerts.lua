-- Skins (roadmap 4.11): the error and alert text skin. The error text
-- (UIErrorsFrame) in the theme's bold face at the size picked, moved up or
-- down out of combat, or hidden (the skin on or off); raid warnings and
-- boss emotes (RaidWarningFrame's pooled lines) in the heading face; the
-- alert toasts' text in the body face, restyled on every reuse. No
-- protected calls in combat; no fields written on the game's frames;
-- message text never read; the game's look back without a reload; older
-- clients' fixed raid warning lines; and the settings tab at 100% and 130%
-- text.
local T = dofile("tests/lib/wow.lua")
dofile("tests/lib/alerts.lua")(T)
local W, F, ns, skin, style, host, Themes, A

local GAME_FONT = "Fonts\\FRIZQT__.TTF"

local settingsStub = T.settingsStub

-- Secure hooks may add to the game's tables; nothing else may. The hooks
-- run as addon code (T.trackHooks), so their protected calls in combat count.
local hooked, hookCount

local function fieldsWritten() return T.fieldsWritten(T.alerts.frames, T.alerts.keys, hooked) end
local function noReads(label)
    T.eq(table.concat(T.alerts.reads, ", "), "", label .. ": no message text read")
end
local function noScriptHooks(label)
    for _, o in ipairs(T.alerts.frames) do
        for script in pairs(o.hooks or {}) do
            T.check(false, label .. ": a script hooked on the game's " .. tostring(o.name or o.kind) .. ": " .. script)
        end
    end
end

-- A fresh world. opts: as for T.installAlerts, plus sv, none (no alert
-- frames at all), before().
local function world(opts)
    opts = opts or {}
    T.reset()
    settingsStub()
    T.installTooltip()
    hooked, hookCount = T.trackHooks()
    W = T.world
    T.implicitProtection = true
    if opts.sv then W.sv = opts.sv end
    if not opts.none then A = T.installAlerts(opts) end
    if opts.before then opts.before() end
    T.addon("Fathom_Options")
    T.addon("Fathom_Skins")
    F = T.loadAddon("Fathom", { modulesOn = true })
    Themes = F.Themes
    T.login()
    T.strictFrames = true
    ns = W.addons.Fathom_Skins.ns
    host = ns.host
    skin = ns.Skins.byId.alerts
    style = skin and skin.style
end

local function font(fs) return (fs:GetFont()) end
local function size(fs) return select(2, fs:GetFont()) end
local rgb = T.rgb
local function db() return host:GetDB().alerts end
local function set(key, v)
    db()[key] = v
    F.settingsPages.Skins.onChange(host, "alerts." .. key, v)
end
-- A frame's choice, through its settings entry (Fathom.Which).
local LABELS = { errors = "Error text", raid = "Raid warnings and boss emotes", toasts = "Toasts" }
local function entryFor(key)
    for _, e in ipairs(F.settingsPages.Skins.options) do
        if e.type == "dropdown" and e.label == LABELS[key] then return e end
    end
end
local function choose(key, v) entryFor(key).set(v) end
local function chosen(key) return entryFor(key).get() end
local function point(f)
    local p = f.points[1]
    return #f.points .. ":" .. table.concat({ p[1], tostring(p[2] and p[2].name), p[3], p[4] or 0, p[5] or 0 }, ",")
end
local HOME = "1:TOP,UIParent,TOP,0,-122"

---------------------------------------------------------------------------
-- Registered; applied at login (the frames come with the game's UI)
---------------------------------------------------------------------------
world({ secret = true })
T.check(skin ~= nil, "an alerts skin is registered")
local d = db()
T.eq(table.concat({ tostring(d.enabled), tostring(d.errorsY), chosen("errors"), chosen("raid"), chosen("toasts") }, ","),
    "true,0,fathom,fathom,fathom", "defaults: Fathom's error text at its place, raid warnings and toasts")
T.eq(skin.addon, nil, "no addon to wait for: the frames come with the game's interface")
T.check(skin.active, "applied at login")
local bold, head, body = Themes.Font("bodyBold"), Themes.Font("head"), Themes.Font("body")
T.check(bold ~= GAME_FONT and head ~= GAME_FONT and body ~= GAME_FONT, "the theme has its own faces (RaidSage)")

---------------------------------------------------------------------------
-- The error text
---------------------------------------------------------------------------
local ef = A.errors
T.eq(font(ef), bold, "the error text takes the theme's bold face")
T.eq(size(ef), 16, "at the game's size")
T.eq(font(_G.ErrorFont), GAME_FONT, "the font is the frame's own: ErrorFont itself is unchanged")
T.eq(font(_G.GameFontNormalLarge), GAME_FONT, "and so is GameFontNormalLarge")
T.eq(point(ef), HOME, "not moved at the default height")
T.eq(ef.alpha, 1, "shown")
A.error("Not enough mana")
A.info("Quest accepted")
local red, yellow = A.messages[1], A.messages[2]
T.eq(font(red), bold, "an error drawn in the theme's face")
T.eq(rgb(red.textColor), "1,0.1,0.1", "still red (the game's colour)")
T.eq(rgb(yellow.textColor), "1,1,0", "information still yellow")
for _, m in ipairs(A.messages) do T.eq(style.fonts[m], nil, "a message line itself is never styled") end
noReads("errors")

-- Height: up to 12 px under the top of the screen, down to 400 px.
set("errorsY", 40)
T.eq(point(ef), "1:TOP,UIParent,TOP,0,-82", "moved 40 px up from the template's place")
set("errorsY", -60)
T.eq(point(ef), "1:TOP,UIParent,TOP,0,-182", "and 60 px down")
set("errorsY", 9999)
T.eq(point(ef), "1:TOP,UIParent,TOP,0,-12", "a pasted value too high is held on screen (110 px up)")
set("errorsY", -9999)
T.eq(point(ef), "1:TOP,UIParent,TOP,0,-522", "and too low to 400 px down")
set("errorsY", "nonsense")
T.eq(point(ef), HOME, "and not a number to the template's place")
T.eq(DeadlyDebuffFrame.points[1][2], ef, "the game's DeadlyDebuffFrame still hangs under the error text (moved with it)")
T.eq(style.alphas[DeadlyDebuffFrame], nil, "and is never touched")
set("errorsY", 0)

-- The game's look for the error text alone.
set("errorsY", 30)
choose("errors", "game")
T.eq(ef:GetFontObject(), _G.ErrorFont, "the game's: the frame follows ErrorFont again")
T.eq(font(ef) .. "/" .. size(ef), GAME_FONT .. "/16", "the game's face and size")
T.eq(point(ef), HOME, "and its place")
T.check(skin.active, "the skin stays on for the raid warnings and toasts")

-- Hidden.
choose("errors", "none")
T.eq(ef.alpha, 0, "hidden: the error frame faded out")
T.eq(ef.shown, true, "faded, never Hide")
T.eq(ef.events.UI_ERROR_MESSAGE and ef.events.UI_INFO_MESSAGE and ef.events.SYSMSG, true,
    "its events stay registered (sounds and other addons' lines still work)")
A.error("Out of range")
T.eq(#A.messages, 3, "the game still adds its lines (unseen)")
-- Nothing else Fathom's: the skin is off, the error text still hidden.
choose("raid", "game")
choose("toasts", "game")
T.check(not skin.active, "nothing Fathom's: the skin is off")
T.eq(db().enabled, false, "and its enabled follows")
T.eq(ef.alpha, 0, "hidden doesn't depend on the skin")
T.eq(chosen("errors"), "none", "the choice says hidden")
choose("errors", "game")
T.eq(ef.alpha, 1, "shown again, with no reload: the template's alpha")
choose("errors", "fathom")
T.check(skin.active and db().enabled, "Fathom's again: the skin on")
T.eq(font(ef), bold, "and the error text themed")
choose("raid", "fathom")
choose("toasts", "fathom")
-- Another addon's alpha on the error text is left alone.
ef:SetAlpha(0.5)
Themes.Set("neutral")
Themes.Set("raidsage")
choose("raid", "game")
choose("raid", "fathom")
T.eq(ef.alpha, 0.5, "an alpha Fathom didn't set is never overridden")
-- Hidden and shown again: the other addon's alpha back, not 1 (R4-S4).
choose("errors", "none")
T.eq(ef.alpha, 0, "hidden over another addon's alpha")
choose("errors", "game")
T.eq(ef.alpha, 0.5, "the game's again: the alpha it had back, not 1")
choose("errors", "fathom")
ef:SetAlpha(1)
noReads("hidden")

---------------------------------------------------------------------------
-- The barbershop moves the error text itself
---------------------------------------------------------------------------
set("errorsY", 40)
A.barber(true)
T.eq(ef:GetParent(), A.barberShop, "the barbershop is the game's top-level parent")
T.eq(ef.points[1][2], A.barberShop.BodyTypes, "and has anchored the error text under its buttons")
set("errorsY", 80)
Themes.Set("neutral")
T.eq(ef.points[1][2], A.barberShop.BodyTypes, "Fathom doesn't pull it away while the barbershop is open")
A.barber(false)
T.eq(point(ef), "1:TOP,UIParent,TOP,0,-82", "closed: the game puts back the point it saved")
T.advance(0)
T.eq(point(ef), "1:TOP,UIParent,TOP,0,-42", "and Fathom moves it to the new height on the next frame")
Themes.Set("raidsage")
-- The skin switched off while the barbershop is open.
A.barber(true)
choose("errors", "game")
choose("raid", "game")
choose("toasts", "game")
T.check(not skin.active, "off while the barbershop is open")
T.eq(ef.points[1][2], A.barberShop.BodyTypes, "the error text stays where the barbershop put it")
A.barber(false)
T.advance(0)
T.eq(point(ef), HOME, "closed: back at the template's place")
choose("errors", "fathom")
choose("raid", "fathom")
choose("toasts", "fathom")
set("errorsY", 0)
-- At height 0 Fathom never touches the anchor around the barbershop.
A.barber(true)
A.barber(false)
T.advance(0)
T.eq(point(ef), HOME, "the game's own point back, untouched by Fathom")

---------------------------------------------------------------------------
-- Raid warnings and boss emotes: pooled lines
---------------------------------------------------------------------------
local rw = A.raid
A.raidWarning("Stack on the tank")
A.bossEmote("Ragnaros begins to cast Wrath of Ragnaros")
A.utilMessage("Ready check")
local lines = { rw:GetRegions() }
T.eq(#lines, 3, "three lines from the pool")
for i, fs in ipairs(lines) do
    T.eq(font(fs), head, "line " .. i .. ": the theme's heading face (the AddMessage hook)")
    T.eq(size(fs), 20, "line " .. i .. ": at the pool's size")
end
T.eq(rgb(lines[1].textColor), "1,0.28,0", "the raid warning keeps its colour")
T.eq(font(_G.GameFontNormalHuge), GAME_FONT, "the shared GameFontNormalHuge is unchanged")
T.eq(rw.points[1][5], -182, "the raid warning frame is never moved (an Edit Mode system)")
T.eq(style.fonts[A.private], nil, "the private aura warning anchor is left alone")
-- Released and handed out again, in combat; four at most (one evicted).
A.clearRaid()
T.check(not lines[1]:IsShown(), "the game released the lines")
T.enterCombat()
A.raidWarning("Run out")
A.bossEmote("The boss turns to stone")
A.raidWarning("Run in")
A.raidWarning("Move")
A.raidWarning("Again")
T.leaveCombat()
T.eq(#A.active, 4, "four lines at most: the game evicted one")
T.eq(A.active[4].messageType, 2, "the boss emote laid out under the raid warnings")
local again = { rw:GetRegions() }
T.eq(#again, 4, "three reused, one new")
for i, fs in ipairs(again) do T.eq(font(fs), head, "line " .. i .. ": themed after reuse and when new") end
T.eq(#W.secureCalls, 0, "no protected calls in combat")
noReads("raid warnings")
-- Raid warnings hidden.
choose("raid", "none")
T.eq(rw.alpha, 0, "hidden: the raid warning frame faded out")
T.eq(A.private.alpha, 1, "the private aura warnings stay")
T.eq(A.deadly.alpha, 1, "and so does the deadly debuff warning")
for i, fs in ipairs(again) do T.eq(fs:GetFontObject(), _G.GameFontNormalHuge, "line " .. i .. ": the game's font object back") end
A.raidWarning("Unseen")
T.eq(font(again[1]), GAME_FONT, "the hook leaves new lines alone while hidden")
T.eq(font(ef), bold, "the error text stays themed")
T.check(entryFor("raid").tip:find("boss emotes", 1, true), "the choice warns that hidden hides boss emotes too")
choose("raid", "fathom")
T.eq(rw.alpha, 1, "shown again")
T.eq(font(again[1]), head, "and themed")

-- Hidden raid warnings keep their Edit Mode box (R4.2, R4-S3): the box
-- ignores its parent's alpha, so with the frame at alpha 0 it still shows
-- (once the player turns it on: the raid system hides it by default) and
-- can be dragged. Edit Mode changes no alpha, so hidden raid warnings stay
-- unseen in Edit Mode too.
A.clearRaid()
T.eq(A.seen(rw.Selection), 0, "outside Edit Mode the box isn't shown")
A.editMode(true)
T.eq(A.seen(rw.Selection), 0, "the raid system hides its box on entering Edit Mode (defaultHideSelection)")
A.showSelection()
T.eq(A.seen(rw.Selection), 1, "Fathom's: the box shows when turned on")
A.editMode(false)
choose("raid", "none")
A.editMode(true)
T.eq(rw.alpha, 0, "hidden: the frame stays faded in Edit Mode")
T.check(rw:IsVisible(), "the game shows it in Edit Mode")
A.showSelection()
T.eq(A.seen(rw.Selection), 1, "its box shows at full alpha (it ignores the frame's alpha)")
T.check(A.dragSelection(0, -250), "and can be dragged")
T.eq(point(rw), "1:TOP,UIParent,TOP,0,-250", "the frame moves with it")
A.raidWarning("Unseen in Edit Mode")
T.eq(A.seen(A.active[1]), 0, "a raid warning in Edit Mode stays hidden")
A.clearRaid()
Themes.Set("neutral")
T.eq(rw.alpha, 0, "a refresh in Edit Mode keeps it faded")
Themes.Set("raidsage")
A.editMode(false)
T.eq(rw.alpha, 0, "still faded after Edit Mode")
T.eq(A.seen(rw.Selection), 0, "and the box goes with Edit Mode")
choose("raid", "game")
T.eq(rw.alpha, 1, "the game's: given back")
-- Another addon's alpha is left alone through Edit Mode when not hidden.
rw:SetAlpha(0.5)
A.editMode(true)
A.editMode(false)
T.eq(rw.alpha, 0.5, "the game's look: Edit Mode changes no alpha")
-- Hidden and shown again: the other addon's alpha back, not 1 (R4-S4).
choose("raid", "none")
T.eq(rw.alpha, 0, "hidden over another addon's alpha")
choose("raid", "game")
T.eq(rw.alpha, 0.5, "the game's again: the alpha it had back, not 1")
rw:SetAlpha(1)
T.eq(#W.secureCalls, 0, "no protected calls")
noScriptHooks("Edit Mode")
choose("raid", "fathom")

---------------------------------------------------------------------------
-- Toasts: pooled, set up again on every reuse
---------------------------------------------------------------------------
local ach = A.achievement("Level 60")
T.eq(font(ach.Name) .. font(ach.Unlocked) .. font(ach.GuildName), body .. body .. body, "an achievement toast's text in the body face")
T.eq(font(ach.Shield.Points), body, "and its shield's points (one level down)")
T.eq(size(ach.Name) .. "/" .. size(ach.Unlocked), "12/9", "at the game's sizes (GameFontBlackTiny is 9 on live)")
T.eq(rgb(ach.Unlocked.textColor), "0,0,0", "its colours are the game's")
T.eq(ach.Background.alpha .. ach.Icon.Overlay.alpha, "11", "its art is the game's")
T.eq(ach.glow:IsShown(), true, "and its glow plays")
local loot = A.loot("Thunderfury", 98)
T.eq(font(loot.ItemName) .. font(loot.Label) .. font(loot.RollValue), body .. body .. body, "a loot toast's text")
T.eq(font(loot.lootItem.Count), body, "and its item's count")
T.eq(rgb(loot.ItemName.color), "0.64,0.21,0.93", "the quality colour is the game's")
for _, name in ipairs({ "GameFontNormal", "GameFontHighlight", "GameFontBlackTiny", "GameFontNormalMed3", "GameFontGreen" }) do
    T.eq(font(_G[name]), GAME_FONT, "the shared " .. name .. " is unchanged")
end
-- An entitlement toast: the game gives its title a font object at each set
-- up, and another when the name doesn't fit.
local ent = A.entitlement("Mount", false)
T.eq(font(ent.Title) .. "/" .. size(ent.Title), body .. "/16", "the entitlement title themed at GameFontNormalLarge's size")
A.hideToast(ent)
T.check(not ent:IsShown(), "back to the pool")
T.enterCombat()
local ent2 = A.entitlement("A very long mount name indeed", true)
T.leaveCombat()
T.eq(ent2, ent, "the pool hands the same toast out again")
T.eq(font(ent.Title) .. "/" .. size(ent.Title), body .. "/12", "restyled on reuse, at the size the game picked this time (GameFontNormal)")
T.eq(#W.secureCalls, 0, "no protected calls from the toast hook in combat")
A.hideToast(ach)
A.hideToast(loot)
T.enterCombat()
local ach2 = A.achievement("Level 70")
local loot2 = A.loot("Sulfuras")
T.leaveCombat()
T.check(ach2 == ach and loot2 == loot, "reused")
T.eq(font(ach.Name) .. font(loot.ItemName), body .. body, "still themed")
noReads("toasts")

-- A theme change restyles what's on screen.
Themes.Set("neutral")
T.eq(font(ef), Themes.Font("bodyBold"), "a theme change restyles the error text")
T.eq(font(again[1]), Themes.Font("head"), "the raid lines")
T.eq(font(ach.Name), Themes.Font("body"), "and the toasts shown")
Themes.Set("raidsage")
T.eq(font(ach.Name), body, "and back")

-- Toasts hidden while the rest is Fathom's: a new toast is faded, not themed.
choose("toasts", "none")
local ach3 = A.achievement("Level 75")
T.check(ach3 ~= ach, "a new toast from the pool")
T.eq(ach3.alpha .. "/" .. font(ach3.Name), "0/" .. GAME_FONT, "faded and left in the game's font")
A.hideToast(ach3)
choose("toasts", "fathom")
-- Toasts hidden, with the rest of the skin off too.
choose("errors", "game")
choose("raid", "game")
choose("toasts", "none")
T.check(not skin.active, "nothing Fathom's: the skin is off")
T.eq(ach.alpha .. "/" .. tostring(ach.mouse), "0/false", "a toast on screen faded, its mouse off")
T.eq(ach.Name:GetFontObject(), _G.GameFontHighlight, "and its text the game's")
T.enterCombat()
local fresh = A.loot("Hidden loot")
T.leaveCombat()
T.check(fresh ~= loot, "a toast never seen before")
T.eq(fresh.alpha .. "/" .. tostring(fresh.mouse), "0/false", "a toast shown later is faded too, in combat (the hook of its own)")
T.eq(font(fresh.ItemName), GAME_FONT, "and not themed")
T.eq(fresh.shown, true, "faded, never hidden (the game's pool still owns it)")
A.hideToast(fresh)
choose("toasts", "fathom")
T.eq(ach.alpha .. "/" .. tostring(ach.mouse), "1/true", "shown again: the template's alpha, its mouse back")
T.eq(font(ach.Name), body, "and themed")
choose("errors", "fathom")
choose("raid", "fathom")

---------------------------------------------------------------------------
-- The game's look, with no reload
---------------------------------------------------------------------------
set("errorsY", 30)
local printed = #W.printed
choose("errors", "game")
choose("raid", "game")
choose("toasts", "game")
T.check(not skin.active, "switched off")
T.eq(#W.printed, printed, "no reload note")
T.eq(ef:GetFontObject(), _G.ErrorFont, "the error text follows ErrorFont again")
T.eq(font(ef) .. "/" .. size(ef), GAME_FONT .. "/16", "at the template's face and size")
T.eq(point(ef), HOME, "at the template's place")
T.eq(ef.alpha, 1, "shown")
for _, fs in ipairs({ rw:GetRegions() }) do
    T.eq(fs:GetFontObject(), _G.GameFontNormalHuge, "a raid line follows GameFontNormalHuge again")
end
for _, t in ipairs(A.toasts) do
    for _, fs in ipairs({ t:GetRegions() }) do
        if fs.kind == "FontString" then T.eq(font(fs), GAME_FONT, "a toast's text in the game's font") end
    end
end
T.eq(ach.Name:GetFontObject(), _G.GameFontHighlight, "an achievement name's object back")
T.eq(ent.Title:GetFontObject(), _G.GameFontNormal, "a reused toast gets the font object the game gave it last")
T.check(style:IsEmpty(), "nothing left restyled")
-- While off, the hooks do nothing.
A.raidWarning("Off")
A.hideToast(loot)
A.loot("Ashkandi")
T.eq(font(loot.ItemName), GAME_FONT, "the toast hook does nothing while the skin is off")
T.eq(loot.alpha, 1, "nor fades")
for _, fs in ipairs({ rw:GetRegions() }) do T.eq(font(fs), GAME_FONT, "nor the raid hook") end
-- On again.
choose("errors", "fathom")
choose("toasts", "fathom")
T.eq(font(ef), bold, "on again: the error text themed")
T.eq(point(ef), "1:TOP,UIParent,TOP,0,-92", "and 30 px up")
T.eq(font(loot.ItemName), body, "the toast on screen themed")
set("errorsY", 0)
T.eq(point(ef), HOME, "height 0 puts it back at the template's place")
choose("raid", "fathom")

-- Switching off in combat waits for the end of combat.
T.enterCombat()
choose("errors", "game")
T.eq(font(ef), bold, "nothing changed in combat")
T.leaveCombat()
T.eq(font(ef), GAME_FONT, "the game's when combat ends")
choose("errors", "fathom")

-- A profile with everything the game's, the error text hidden.
set("errorsY", 30)
F.DB.CreateProfile("Plain")
F.DB.GetProfile("Plain").Skins = { alerts = { enabled = false, errors = { enabled = false, hideGame = true },
    raid = { enabled = false }, toasts = { enabled = false } } }
F.DB.char.override = "Plain"
F.SetProfileChanged()
T.check(not skin.active and font(ef) == GAME_FONT, "a profile with nothing Fathom's gives the game's look")
T.eq(host:GetDB().alerts.enabled, false, "its enabled follows its choices")
T.eq(ef.alpha, 0, "and its hidden error text")
T.eq(point(ef), HOME, "the error text back at its place (the skin's restore)")
F.DB.char.override = nil
F.SetProfileChanged()
T.check(skin.active and font(ef) == bold and ef.alpha == 1, "and back")
set("errorsY", 0)

-- An error in a hook never reaches the game's code.
local errors = {}
local realHandler = _G.geterrorhandler
_G.geterrorhandler = function() return function(e) errors[#errors + 1] = tostring(e) end end
local realFont = style.Font
style.Font = function() error("skin trouble") end
local ok, err = pcall(A.raidWarning, "Boom")
local ok2, err2 = pcall(A.achievement, "Boom")
style.Font = realFont
T.check(ok and ok2, "an error in the skin never reaches the game's code: " .. tostring(err) .. tostring(err2))
T.check(#errors >= 2 and errors[1]:find("skin trouble"), "it goes to the error handler")
_G.geterrorhandler = realHandler

-- Nothing written on the game's frames, nothing protected in combat, no
-- polling, the hooks once each, no script hooks.
T.eq(fieldsWritten(), "", "no fields written on the game's frames (secure hooks only)")
T.eq(#W.secureCalls, 0, "no protected calls in combat")
for _, f in ipairs(T.frames) do
    T.check(f.scripts.OnUpdate == nil, "no OnUpdate on any frame (" .. tostring(f.name) .. ")")
end
noScriptHooks("at the end")
local hookedNames = {}
for tbl, names in pairs(hooked) do
    for name in pairs(names) do
        hookedNames[#hookedNames + 1] = (tbl == _G and "_G" or tostring(tbl.name)) .. "." .. name
    end
end
table.sort(hookedNames)
T.eq(table.concat(hookedNames, ","), "RaidWarningFrame.AddMessage,_G.AlertFrame_ShowNewAlert,_G.ClearAlternateTopLevelParent",
    "only RaidWarningFrame:AddMessage and the globals AlertFrame_ShowNewAlert and ClearAlternateTopLevelParent are hooked")
T.eq(hookCount[rw].AddMessage .. hookCount[_G].AlertFrame_ShowNewAlert .. hookCount[_G].ClearAlternateTopLevelParent, "111",
    "each once, through every apply")
T.eq(hooked[A.errors], nil, "nothing hooked on the error frame")
noReads("at the end")

---------------------------------------------------------------------------
-- Combat and protection
---------------------------------------------------------------------------
-- Another addon's secure button anchored to the error text makes it
-- implicitly protected: the height changed in combat waits.
world({ anchoredErrors = true })
ef = A.errors
do
    local any, explicit = ef:IsProtected()
    T.check(any and not explicit, "the error frame is implicitly protected")
end
T.check(skin.active and font(ef) == Themes.Font("bodyBold"), "still themed (its font is no protected call)")
T.enterCombat()
set("errorsY", 50)
choose("errors", "none")
A.error("In combat")
T.eq(#W.secureCalls, 0, "no protected calls in combat: " .. table.concat(W.secureCalls, ", "))
T.eq(point(ef), HOME, "not moved in combat")
T.leaveCombat()
T.eq(ef.alpha, 0, "hidden after combat")
choose("errors", "fathom")
T.eq(point(ef), "1:TOP,UIParent,TOP,0,-72", "and moved out of combat")
T.eq(#W.secureCalls, 0, "still no protected calls")

-- A client where the error frame is secure: never touched.
world({ protectedErrors = true })
ef = A.errors
T.eq(ef:GetFontObject(), _G.ErrorFont, "an explicitly protected error frame keeps its font")
T.eq(font(ef), GAME_FONT, "the game's face")
set("errorsY", 40)
choose("errors", "none")
T.eq(point(ef) .. "/" .. ef.alpha, HOME .. "/1", "never moved or faded")
T.check(skin.active, "the rest of the skin works")
A.raidWarning("Still themed")
T.eq(font(A.raid:GetRegions()), Themes.Font("head"), "raid lines still themed")

-- A toast holding an explicitly protected part: that part is skipped, and
-- a hidden toast's mouse is left alone in combat.
world({ protectedToast = true })
local t = A.loot("Bindings of the Windseeker", 77)
T.eq(font(t.ItemName), Themes.Font("body"), "the toast's own text themed")
T.eq(font(t.lootItem.Count), GAME_FONT, "the protected part left alone")
world({ protectedToast = true })
choose("toasts", "none")
T.enterCombat()
t = A.loot("Hidden in combat", 12)
T.leaveCombat()
T.eq(t.alpha, 0, "faded in combat")
T.eq(t.mouse, true, "its mouse untouched while it holds a protected frame in combat")
T.eq(#W.secureCalls, 0, "no protected calls")

-- A raid warning frame that is explicitly protected: its lines left alone.
world({ before = function() A.raid.protected = true end })
A.raidWarning("Locked")
T.eq(font(A.raid:GetRegions()), GAME_FONT, "a line of a protected frame keeps the game's font (the hook checks too)")
T.eq(#W.secureCalls, 0, "no protected calls")

-- An error frame with no font object: restore gives back its own file.
world({ noFontObject = true })
ef = A.errors
T.eq(font(ef) .. "/" .. size(ef), Themes.Font("bodyBold") .. "/16", "themed at its size")
choose("errors", "game")
T.eq(font(ef) .. "/" .. size(ef), GAME_FONT .. "/16", "restore: the game's file at its size")

---------------------------------------------------------------------------
-- Older clients: fixed raid warning and boss emote lines
---------------------------------------------------------------------------
world({ legacy = true })
for _, fs in ipairs(A.slots) do T.eq(font(fs), Themes.Font("head"), (fs.name or "slot") .. ": themed, found by name") end
A.raidWarning("Old")
T.eq(font(A.slots[1]), Themes.Font("head"), "still themed after a message")
T.eq(hooked[A.raid], nil, "no AddMessage to hook there")
choose("raid", "none")
T.eq(A.raid.alpha .. RaidBossEmoteFrame.alpha, "00", "hidden: both frames faded")
choose("raid", "game")
T.eq(A.raid.alpha .. RaidBossEmoteFrame.alpha, "11", "shown again")
for _, fs in ipairs(A.slots) do T.eq(fs:GetFontObject(), _G.GameFontNormalHuge, "the game's font object back") end
T.eq(fieldsWritten(), "", "no fields written")

---------------------------------------------------------------------------
-- A client with none of these frames: loads, never errors.
---------------------------------------------------------------------------
world({ none = true })
T.check(not skin.active, "nothing to skin: inactive")
ok, err = pcall(Themes.Set, "neutral")
T.check(ok, "a theme change without the frames doesn't error: " .. tostring(err))

---------------------------------------------------------------------------
-- Hidden toasts and their animations (AlertFrameSystems.xml: animIn and
-- waitAndAnimOut animate the toast itself, over its own alpha)
---------------------------------------------------------------------------
world()
local function fromTo(a) local st = A.animState(a) return st.from .. ">" .. st.to end
local function animsOf(t)
    local out = {}
    for _, g in ipairs({ t.animIn, t.waitAndAnimOut }) do
        for _, a in ipairs({ g:GetAnimations() }) do out[#out + 1] = fromTo(a) end
    end
    return table.concat(out, " ")
end
local TEMPLATE = "1>0 0>1 1>0"
local function drawnAt(t, times)
    local out, last = {}, 0
    for _, at in ipairs(times) do
        T.advance(at - last)
        last = at
        out[#out + 1] = string.format("%.2f", A.drawnAlpha(t))
    end
    return table.concat(out, " ")
end
local TIMES = { 0, 0.1, 0.2, 1, 4.5, 5.2 }

-- The game's: the mock's animations draw the toast in and out.
choose("toasts", "game")
local seen = A.achievement("Shown by the game")
T.eq(drawnAt(seen, TIMES), "0.00 0.50 1.00 1.00 0.67 0.20", "the game's: the toast fades in, waits and fades out")
T.advance(1)
T.eq(seen.shown, false, "and hides itself at the end")

-- Hidden: nothing shows at any point, and the toast still hides itself.
choose("toasts", "none")
local t = A.achievement("Never seen")
T.eq(t, seen, "the same toast, from its pool")
T.eq(drawnAt(t, TIMES), "0.00 0.00 0.00 0.00 0.00 0.00", "hidden: never drawn, through the fade in, the wait and the fade out")
T.eq(animsOf(t), "0>0 0>0 0>0", "its own Alpha animations held at 0")
T.eq(t.alpha .. "/" .. tostring(t.mouse), "0/false", "its alpha 0, its mouse off")
T.eq(t.shown, true, "still shown while its animations play (never hidden by Fathom)")
T.advance(1)
T.eq(t.shown, false, "it hides itself when waitAndAnimOut finishes, so its queue moves on")
local free = A.achievementSystem.alertFramePool.free
T.eq(free[#free], t, "back in its pool")
T.eq(fieldsWritten(), "", "no field written on a toast or its animations")
noScriptHooks("hidden toasts")

-- Hidden again: the template's values are not recorded as 0.
t = A.achievement("Hidden twice")
T.eq(animsOf(t), "0>0 0>0 0>0", "held at 0 again")
T.advance(6)
choose("toasts", "fathom")
t = A.achievement("Shown again")
T.eq(animsOf(t), TEMPLATE, "Fathom's: the template's from and to back exactly")
T.eq(drawnAt(t, { 0, 0.1, 0.2 }), "0.00 0.50 1.00", "and the toast fades in again")
T.eq(t.alpha .. "/" .. tostring(t.mouse), "1/true", "its alpha and mouse back")
T.advance(6)

-- A choice changed while a hidden toast is on screen.
choose("toasts", "none")
t = A.achievement("On screen")
choose("toasts", "game")
T.eq(animsOf(t), TEMPLATE, "the game's, picked while it shows: the template's values back at once")
T.eq(t.alpha .. "/" .. tostring(t.mouse), "1/true", "and its alpha and mouse")
choose("toasts", "none")
T.eq(animsOf(t) .. " " .. t.alpha, "0>0 0>0 0>0 0", "hidden while it shows: held at 0 at once")
T.advance(6)
choose("toasts", "game")

-- An Alpha on a part (by childKey, as in LootUpgradeFrameTemplate) is
-- left alone: the part draws under the toast's alpha.
world()
local part = A.loot("A part animated")
local partAlpha = A.addAlpha(part.animIn, { target = part.glow, from = 0, to = 1, duration = 0.2 })
T.advance(6)
choose("toasts", "none")
part = A.loot("A part animated, hidden")
T.eq(fromTo(partAlpha), "0>1", "an animation on a part keeps its values")
T.eq(animsOf(part), "0>0 0>0 0>1 0>0", "the toast's own held at 0, the part's not")
T.advance(6)

-- The mouse: given back as it was; taken under the cursor too, and the
-- fade out the game holds for OnLeave started by Fathom (R4-S2).
world()
local m = A.loot("Mouse off already")
T.advance(6)
m:EnableMouse(false) -- another addon's
choose("toasts", "none")
m = A.loot("Mouse off already, hidden")
T.advance(6)
choose("toasts", "fathom")
m = A.loot("Mouse off already, shown")
T.eq(m.mouse, false, "a toast whose mouse was off gets it back off")
T.advance(6)
m:EnableMouse(true)
choose("toasts", "none")
-- A new toast, made under the cursor.
A.cursorOverNew = true
local made, fresh = #A.toasts, nil
for _ = 1, 5 do
    fresh = A.entitlement("New, under the cursor")
    if #A.toasts > made then break end
end
A.cursorOverNew = nil
T.eq(#A.toasts, made + 1, "a new toast")
T.eq(tostring(fresh.mouse) .. "/" .. tostring(fresh.waitAndAnimOut:IsPlaying()), "false/true", "made under the cursor: its mouse taken, its fade out started")
T.eq(A.click(fresh, "LeftButton"), "none", "a click doesn't reach it")
T.advance(6)
T.eq(fresh.shown, false, "it hides itself")
fresh.mouseOver = false
m.mouseOver = true
local opened = A.opened
m = A.loot("Under the cursor")
T.eq(m.mouse, false, "under the cursor: its mouse is taken too")
T.eq(A.click(m, "LeftButton") .. "/" .. A.opened, "none/" .. opened, "a left-click on the unseen toast opens nothing")
T.eq(A.click(m, "RightButton"), "none", "and a right-click doesn't reach it")
T.eq(m.waitAndAnimOut:IsPlaying(), true, "its fade out started, as OnLeave would")
T.eq(A.drawnAlpha(m), 0, "still not drawn")
T.advance(3)
T.eq(m.shown, false, "it hides itself without waiting for the cursor, so its queue moves on")
-- Shown again from its pool, still under the cursor (its mouse taken at
-- the last showing): the same.
local again = A.loot("Under the cursor again")
T.eq(again, m, "the same toast from its pool")
T.eq(m.waitAndAnimOut:IsPlaying(), true, "its fade out started again")
T.advance(3)
T.eq(m.shown, false, "and it hides itself")
-- In combat: the same at once (the call does nothing restricted), so the
-- toast doesn't hold its queue slot until combat ends.
T.enterCombat()
m = A.loot("Under the cursor in combat")
T.eq(tostring(m.mouse) .. "/" .. tostring(m.waitAndAnimOut:IsPlaying()), "false/true", "in combat: its mouse taken, its fade out started")
T.advance(3)
T.eq(m.shown, false, "it hides itself in combat")
T.eq(#W.secureCalls, 0, "no protected calls")
T.leaveCombat()
m.mouseOver = false
m = A.loot("Mouse taken")
T.eq(m.mouse, false, "away from the cursor: its mouse is taken")
T.advance(6)
-- Reward icons have an OnEnter of their own (4.11 review): a hidden
-- toast's take no mouse, so they show no tooltip; given back when toasts
-- show again; in combat too.
A.tips = 0
local d = A.dungeon("Deadmines", 2)
T.eq(A.hoverReward(d, 1), false, "a hidden toast's reward icon shows no tooltip")
T.eq(A.hoverReward(d, 2), false, "nor its second")
T.eq(A.tips, 0, "no tooltip at all")
T.advance(6)
T.enterCombat()
d = A.dungeon("Deadmines", 3)
T.leaveCombat()
T.eq(A.hoverReward(d, 3), false, "a reward icon made in combat takes no mouse either")
T.eq(#W.secureCalls, 0, "no protected calls")
T.advance(6)
choose("toasts", "game")
d = A.dungeon("Deadmines", 2)
T.eq(A.hoverReward(d, 1), true, "toasts shown again: the reward icon's tooltip works")
T.eq(A.tips, 1, "once")
T.advance(6)

-- Alphas given back (R4-S4, review): only while still at Fathom's 0, so
-- an alpha another addon set while hidden stays; a secret alpha is never
-- recorded or given back; a toast gets the template's 1, not the alpha
-- read half way through its own fade-in.
world()
local ef2 = _G.UIErrorsFrame
choose("errors", "none")
ef2:SetAlpha(0.7) -- another addon's, while hidden
choose("errors", "game")
T.eq(ef2.alpha, 0.7, "an alpha set while hidden stays")
ef2.GetAlpha = function() return T.Secret.new(0.5) end
choose("errors", "none")
T.eq(ef2.alpha, 0, "a secret alpha: hidden all the same")
ef2.GetAlpha = nil
choose("errors", "game")
T.check(not T.Secret.is(ef2.alpha) and ef2.alpha == 1, "a secret alpha is never recorded: the template's 1 back")
choose("errors", "none")
ef2.GetAlpha = function() return T.Secret.new(0) end
choose("errors", "game")
ef2.GetAlpha = nil
T.eq(ef2.alpha, 0, "a secret alpha now: left alone, never compared")
ef2:SetAlpha(1)
local rw2 = _G.RaidWarningFrame
choose("raid", "none")
rw2:SetAlpha(0.7)
choose("raid", "game")
T.eq(rw2.alpha, 0.7, "raid warnings: an alpha set while hidden stays")
rw2:SetAlpha(1)
choose("toasts", "game")
local halfWay = A.achievement("Half way in")
T.advance(6)
T.eq(halfWay.shown, false, "(back in its pool, never faded)")
halfWay.GetAlpha = function() return 0.3 end -- a client reporting its fade-in half way
choose("toasts", "none")
T.eq(A.achievement("Half way in, again"), halfWay, "(the same toast from its pool)")
T.eq(halfWay.alpha, 0, "a toast faded")
halfWay.GetAlpha = nil
choose("toasts", "game")
T.eq(halfWay.alpha, 1, "a toast gets the template's 1 back, not the alpha read during its fade-in")
T.advance(6)

-- The fade out is started only where the game held it: never again on a
-- toast whose own fade out plays, never on one not shown, and never on
-- one away from the cursor (the game's own function, called by Fathom).
world()
local resumes = 0
local resumeReal = _G.AlertFrame_ResumeOutAnimation
_G.AlertFrame_ResumeOutAnimation = function(f)
    if not T.isSecure() then resumes = resumes + 1 end
    return resumeReal(f)
end
choose("toasts", "none")
local playing = A.loot("Fading on its own")
T.eq(playing.waitAndAnimOut:IsPlaying(), true, "(away from the cursor: the game's fade out plays)")
T.advance(0.5)
playing.mouseOver = true -- the cursor moves over it (its mouse off: no OnEnter)
Themes.Set("neutral")
T.eq(resumes, 0, "its own fade out plays: not started again")
T.advance(3)
T.eq(playing.shown, true, "so it keeps its full time")
T.advance(3)
T.eq(playing.shown, false, "and then hides itself")
-- In its pool, under the cursor: not shown, nothing started.
T.eq(playing.waitAndAnimOut:IsPlaying(), false, "(back in its pool)")
Themes.Set("raidsage")
T.eq(resumes, 0, "a toast not shown: nothing started")
T.eq(playing.waitAndAnimOut:IsPlaying(), false, "its fade out not played in the pool")
playing.mouseOver = false
-- A toast that doesn't manage its own outro (the game plays none) and
-- isn't under the cursor: not Fathom's to start.
local own = A.entitlement("Outro of its queue's")
T.advance(6)
own.ManagesOwnOutroAnimation = function() return false end
own = A.entitlement("Outro of its queue's, again")
T.eq(own.waitAndAnimOut:IsPlaying(), false, "(the game plays no outro for it)")
Themes.Set("neutral")
T.eq(resumes, 0, "away from the cursor: Fathom calls nothing")
own.ManagesOwnOutroAnimation = nil
_G.AlertFrame_ResumeOutAnimation = resumeReal
A.hideToast(own)

-- Style:Font compares font files across spellings: the client reporting
-- the same file with other slashes or case is not a new font.
world()
local st = ns.NewStyle("spelling", skin)
local fs = T.newObject("FontString", nil, UIParent)
fs:SetFont("Fonts\\FRIZQT__.TTF", 12, "")
st:Font(fs, "body")
local themed = fs.font[1]
T.check(themed ~= "Fonts\\FRIZQT__.TTF", "themed")
local calls = 0
local setFont = fs.SetFont
fs.SetFont = function(...) calls = calls + 1 return setFont(...) end
fs.font[1] = themed:lower():gsub("\\", "/")
st:Font(fs, "body")
T.eq(calls, 0, "the same file in another spelling: nothing set again")
T.eq(st.fonts[fs], "Fonts\\FRIZQT__.TTF", "and the game's font still the one recorded")
st:RestoreAll()
T.eq(fs.font[1], "Fonts\\FRIZQT__.TTF", "restore gives back the game's")

-- A message frame (the error text) is a font of its own: after a SetFont
-- the client reports the frame itself as its font object, and
-- SetFontObject(itself) errors. Never recorded, never set (in game,
-- 2026-11-25: "Can't create a font object loop" on a font pick).
do
    local st2 = ns.NewStyle("loop", skin)
    local mf = T.newObject("MessageFrame", nil, UIParent)
    mf:SetFontObject(_G.ErrorFont)
    mf.SetFontObject = function(self, o)
        if o == self then error("Can't create a font object loop") end
        rawset(self, "fontObject", o)
    end
    local realSet = mf.SetFont
    mf.SetFont = function(self, ...)
        local ok = realSet(self, ...)
        rawset(self, "fontObject", self) -- the client's answer for a message frame
        return ok
    end
    -- First recorded while it still follows ErrorFont (its template's).
    st2:Font(mf, "bodyBold")
    T.eq(st2.objects[mf], _G.ErrorFont, "recorded following ErrorFont")
    T.check(st2.objects[mf] ~= mf, "the frame itself is never recorded as its font object")
    -- The game's text changes under it (the game fonts switch): recorded again.
    mf.font[1] = "Fonts\\ARIALN.TTF"
    st2:Font(mf, "bodyBold")
    T.eq(st2.objects[mf], _G.ErrorFont, "nor when it is recorded again: ErrorFont is kept")
    local ok, err = pcall(st2.RestoreAll, st2)
    T.check(ok, "restore raises no loop error: " .. tostring(err))
    T.eq(mf:GetFontObject(), _G.ErrorFont, "and it follows ErrorFont again, as the game set it up")
    -- One that really follows a font object still gets it back.
    local st3 = ns.NewStyle("follow", skin)
    local fs3 = T.newObject("FontString", nil, UIParent)
    fs3:SetFontObject(_G.ErrorFont)
    st3:Font(fs3, "body")
    st3:RestoreAll()
    T.eq(fs3:GetFontObject(), _G.ErrorFont, "a font string follows its font object again")
end

---------------------------------------------------------------------------
-- The settings tab, at 100% and 130% text
---------------------------------------------------------------------------
local function settingsChecks(label)
    local page = F.settingsPages.Skins
    local inTab, entries = false, {}
    for _, e in ipairs(page.options) do
        if e.type == "tab" then inTab = e.text == "Errors and alerts" elseif inTab then entries[#entries + 1] = e end
        if e.tip then T.check(e.tip:find("%.$"), "tip is a sentence: " .. e.tip) end
        if e.type == "text" then T.check(e.text:find("^%u") and e.text:find("%.$"), "text is a sentence: " .. e.text) end
    end
    local kinds = {}
    for _, e in ipairs(entries) do kinds[#kinds + 1] = e.type .. ":" .. tostring(e.key or e.label) end
    T.eq(table.concat(kinds, ","), "dropdown:Error text,slider:alerts.errorsY,dropdown:Raid warnings and boss emotes,dropdown:Toasts",
        label .. ": a choice per frame and the height, no separate switch")
    for _, e in ipairs(entries) do
        if e.type == "dropdown" then
            local choices = {}
            for _, c in ipairs(e.choices) do choices[#choices + 1] = c.value end
            T.eq(table.concat(choices, ","), "fathom,game,none", label .. ": " .. e.label .. ": Fathom's, the game's or hidden")
        end
    end
    SlashCmdList.FATHOM("")
    local Options = W.addons.Fathom_Options.ns.Options
    Options.Show("Skins")
    local shown = Options.pages.Skins
    T.check(shown and shown.controls.tabs ~= nil, label .. ": page shown with tabs")
    -- Each section opens from the side list (tests/fathom/page_budget.lua
    -- checks that each fits).
    local found = false
    for n, words in ipairs(shown.controls.tabs.labels) do
        Options.subButtons[n]:Click()
        T.eq(shown.controls.tabs.selected, n, ("%s: %s opens"):format(label, words))
        if words == "Errors and alerts" then found = true end
    end
    T.check(found, label .. ": the Errors and alerts tab is clickable")
end
world()
settingsChecks("100% text")
T.fire("PLAYER_LOGOUT")
T.saveVariables("FathomDB")
T.eq(W.sv.FathomDB.profiles.Default.Skins, nil, "defaults aren't saved")
world({ sv = { FathomDB = { windowText = 1.3 } } })
T.eq(F.Kit.textScale(), 1.3, "text in windows at 130%")
settingsChecks("130% text")

T.done("skins_alerts")
