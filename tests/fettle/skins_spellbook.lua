-- Skins (roadmap 4.9): the spellbook skin. Inside the spellbook page only:
-- the book's art, headings, spell names and category tabs themed; the
-- spell buttons and the window around the book (the talent skin's) left
-- alone; no protected call in combat and no field written on a game
-- frame; the game's look back without a reload; the load-on-demand
-- timing; WoW Forever's icon tabs made again on every refresh; and the
-- settings page at 100% and 130% text. Built on the mock in
-- tests/lib/spellbook.lua (from the live and forever UI source).
local T = dofile("tests/lib/wow.lua")
dofile("tests/lib/spellbook.lua")(T)
local W, F, ns, skin, style, host, Themes, SB

local GAME_FONT = "Fonts\\FRIZQT__.TTF"
local INK = "0.2,0.1,0.04"

local function settingsStub()
    _G.Settings = {
        RegisterCanvasLayoutCategory = function(frame, name) return { frame = frame, name = name } end,
        RegisterAddOnCategory = function() end,
    }
end

-- Secure hooks may add to the game's tables; nothing else may.
local hooked, hookCount
local function trackHooks()
    hooked, hookCount = {}, {}
    local realHook = _G.hooksecurefunc
    _G.hooksecurefunc = function(tbl, name, fn)
        if type(tbl) == "string" then tbl, name, fn = _G, tbl, name end
        hooked[tbl] = hooked[tbl] or {}
        hooked[tbl][name] = true
        hookCount[tbl] = hookCount[tbl] or {}
        hookCount[tbl][name] = (hookCount[tbl][name] or 0) + 1
        return realHook(tbl, name, fn)
    end
end

-- The mock's own state on a widget (what the client keeps in C).
local MOCK = {}
for k in ([[shown parent points width height scale clicks scripts hooks events id attributes secretAspects
    text font textColor color desaturated texture atlas texCoord alpha min max value vscroll level strata checked
    enabled mouse statusBarTexture barTexture barColor layer children kind name protected template fontObject]]):gmatch("%S+") do
    MOCK[k] = true
end
local function fieldsWritten()
    local bad = {}
    for _, f in ipairs(T.spellBook.frames) do
        local keys = T.spellBook.keys[f]
        if keys then
            for k in pairs(f) do
                if not keys[k] and not MOCK[k] and not (hooked[f] and hooked[f][k]) then
                    bad[#bad + 1] = tostring(f.name or f.kind) .. "." .. tostring(k)
                end
            end
        end
    end
    return table.concat(bad, ", ")
end

local function categories()
    local class = { name = "Priest", icon = 1, elements = { { header = "Holy" } } }
    for i = 1, 9 do
        class.elements[#class.elements + 1] = { name = "Spell " .. i, sub = i % 2 == 0 and "Rank 1" or nil,
            unlearned = i > 7, level = i > 7 and 40 or nil }
    end
    class.elements[#class.elements + 1] = { header = "Discipline" }
    for i = 1, 6 do class.elements[#class.elements + 1] = { name = "Disc " .. i } end
    W.spellBook = {
        class,
        { name = "General", icon = 2, elements = { { header = "General" }, { name = "Auto Attack" }, { name = "Hearthstone" } } },
        { name = "Pet", icon = 3, available = false, elements = {} },
    }
end

-- A fresh world. opts.late: Blizzard_PlayerSpells loads after Fettle
-- (when the spellbook is first opened); opts.none: never; opts.forever:
-- WoW Forever's game type; opts.sv: saved variables.
local function world(opts)
    opts = opts or {}
    T.reset()
    settingsStub()
    T.installTooltip()
    trackHooks()
    W = T.world
    -- A spell button makes its frame, the view, the paged frame, the book
    -- and the window implicitly protected, as in the client.
    T.implicitProtection = true
    categories()
    -- The talent skin (4.8) owns the window around the book; it is off here,
    -- so the suite sees only the spellbook skin's work.
    W.sv = opts.sv or { FettleDB = { profiles = { Default = { Skins = { talents = { enabled = false } } } } } }
    if not opts.late and not opts.none then T.installSpellBook(opts) end
    T.addon("Fettle_Options")
    T.addon("Fettle_Skins")
    F = T.loadAddon("Fettle", { modulesOn = true })
    Themes = F.Themes
    T.login()
    T.strictFrames = true
    ns = W.addons.Fettle_Skins.ns
    host = ns.host
    skin = ns.Skins.byId.spellbook
    style = skin.style
    SB = T.spellBook
end
local function late(opts)
    T.strictFrames = false
    T.installSpellBook(opts)
    T.strictFrames = true
    SB = T.spellBook
    T.fire("ADDON_LOADED", "Blizzard_PlayerSpells")
end

local function font(fs) return (fs:GetFont()) end
local function rgb(c) return table.concat({ c[1], c[2], c[3] }, ",") end
local function theme(token)
    local r, g, b = host:Color(token)
    return table.concat({ r, g, b }, ",")
end
local function backdropOf(target) return style.backdrops[target] end
local function shownOf(list)
    local out = {}
    for _, f in ipairs(list) do if f:IsShown() then out[#out + 1] = f end end
    return out
end
local function setting(on)
    local db = host:GetDB()
    db.spellbook.enabled = on
    F.settingsPages.Skins.onChange(host, "spellbook.enabled", on)
end

-- Everything on a spell button and on the window around the book, as it
-- is: compared after each step to check nothing of it changed.
local function snapshot(f)
    local s = { alpha = f.alpha, atlas = f.atlas, texture = f.texture, font = f.font and f.font[1],
        object = rawget(f, "fontObject"), colour = f.textColor and rgb(f.textColor), points = #f.points,
        children = #f.children, shown = f.shown }
    local n = 0
    for _ in pairs(f.scripts) do n = n + 1 end
    s.scripts = n
    n = 0
    for _ in pairs(f.hooks) do n = n + 1 end
    s.hooks = n
    return s
end
local function deep(f, out)
    out[#out + 1] = f
    for _, c in ipairs(f.children) do deep(c, out) end
    return out
end
local function untouchedSet()
    local list = {}
    for _, b in ipairs(SB.buttons) do deep(b, list) end
    local w = SB.window
    for _, f in ipairs({ w.NineSlice, w.Bg, w.TopTileStreaks, w.TitleContainer, w.TitleContainer.TitleText }) do
        list[#list + 1] = f
    end
    deep(w.TabSystem, list)
    -- The book's own controls the skin leaves to the game.
    local b = SB.book
    for _, f in ipairs({ b.SearchBox, b.SettingsDropdown, b.HelpPlateButton, b.AssistedCombatRotationSpellFrame }) do
        deep(f, list)
    end
    return list
end
local function takeSnapshot()
    local snap = {}
    for _, f in ipairs(untouchedSet()) do snap[f] = snapshot(f) end
    return snap
end
local function compare(snap, label)
    local changed = {}
    for f, before in pairs(snap) do
        local now = snapshot(f)
        for k, v in pairs(before) do
            if now[k] ~= v then changed[#changed + 1] = tostring(f.name or f.kind) .. "." .. k end
        end
    end
    T.eq(table.concat(changed, ", "), "", label)
end

---------------------------------------------------------------------------
-- Loaded at login (the window was loaded before Fettle_Skins)
---------------------------------------------------------------------------
world()
T.check(skin ~= nil and skin.active, "the spellbook skin is on by default and active")
T.eq(skin.addon, "Blizzard_PlayerSpells", "it waits for the window's addon")
T.eq(ns.DEFAULTS.spellbook.enabled, true, "on by default")
local book, paged, sys, window = SB.book, SB.paged, SB.tabSystem, SB.window
local body, head = Themes.Font("body"), Themes.Font("head")

-- Nothing was shown yet: the art is faded and the backdrop made, hidden
-- with the book (a child of it).
for _, key in ipairs({ "TopBar", "BookBGLeft", "BookBGRight", "BookBGHalved", "Bookmark", "BookCornerFlipbook" }) do
    T.eq(book[key].alpha, 0, "the book's " .. key .. " faded")
end
local bd = backdropOf(book)
T.check(bd and bd:GetParent() == book and bd:IsShown(), "a backdrop inside the book, shown with it")
T.eq(bd:GetFrameLevel(), book:GetFrameLevel(), "at the book's own level, under its pages")
T.eq(rgb(bd.fill.color), theme("surface"), "in the surface colour")
local strip = backdropOf(book.TopBar)
T.check(strip and strip.points[1][2] == book.TopBar, "a strip behind the header, anchored to it")
T.eq(rgb(strip.fill.color), theme("surface2"), "in surface2")

local snap = takeSnapshot()
SB.open()
local spells, headers = shownOf(SB.spells()), shownOf(SB.headers())
T.eq(#spells, 10, "the first page's spells shown")
T.eq(#headers, 2, "and its headings")
for _, s in ipairs(spells) do
    local tc = s.TextContainer
    T.eq(font(tc.Name), body, "a spell's name in the body face")
    T.eq(select(2, tc.Name:GetFont()), 16, "at the game's size")
    T.eq(rgb(tc.Name.textColor), theme("text"), "in the text colour, not the game's ink")
    T.eq(font(tc.SubName), body, "its subtext too")
    T.eq(rgb(tc.SubName.textColor), theme("muted"), "in the muted colour")
    T.eq(SB.measured[tc.Name], body, "measured by the game in the theme's face (themed before it is filled in)")
    T.eq(s.Backplate.alpha, 0.25, "its hover backplate left to the game")
end
T.eq(shownOf(SB.spells())[9].TextContainer.Name.alpha, 0.6, "an unlearned spell keeps the game's alpha")
for _, h in ipairs(headers) do
    T.eq(font(h.Text), head, "a heading in the heading face")
    T.eq(rgb(h.Text.textColor), theme("accent"), "in the accent colour")
    T.eq(h.Backplate.alpha .. h.Border.alpha, "00", "its backplate and divider faded")
end
T.eq(font(paged.PagingControls.PageText), body, "the page number in the body face")
T.eq(rgb(paged.PagingControls.PageText.textColor), theme("text"), "in the text colour")
-- Category tabs: the game's art faded, a backdrop each, the picked one marked.
T.eq(#sys.tabs, 3, "three category tabs")
for i, b in ipairs(sys.tabs) do
    T.eq(b.Left.alpha .. b.MiddleActive.alpha .. b.RightHighlight.alpha, "000", "tab " .. i .. ": the game's tab art faded")
    local tbd = backdropOf(b)
    T.check(tbd and tbd:GetParent() == sys, "tab " .. i .. ": a backdrop on the tab system, under the tab")
    T.eq(tbd:IsShown(), b:IsShown(), "tab " .. i .. ": shown while the tab is")
    T.eq(font(b.Text), GAME_FONT, "tab " .. i .. ": its label keeps the game's font")
end
T.check(not sys.tabs[3]:IsShown() and not backdropOf(sys.tabs[3]):IsShown(), "the hidden Pet tab's backdrop is hidden")
T.eq(rgb(backdropOf(sys.tabs[1]).fill.color), theme("surface2"), "the picked tab in surface2")
T.eq(rgb(backdropOf(sys.tabs[1]).edge[1].color), theme("accent"), "with an accent border")
T.eq(rgb(backdropOf(sys.tabs[2]).fill.color), theme("surface"), "the others in surface")
compare(snap, "nothing on a spell button, the window around the book or the search box changed")
T.eq(SB.window.NineSlice.alpha .. SB.window.Bg.alpha, "11", "the window's frame art is the talent skin's")
T.eq(SB.window.TitleContainer.TitleText:GetFontObject(), _G.GameFontNormal, "and its title")
T.eq(backdropOf(window), nil, "no backdrop on the window")
T.eq(backdropOf(SB.window.TabSystem.tabs[1]), nil, "nor on its tabs")

-- Paging, picking a category, spells changing: themed through the hooks.
SB.page(2)
for _, s in ipairs(shownOf(SB.spells())) do
    T.eq(font(s.TextContainer.Name), body, "page 2's spells themed")
end
SB.pick(2)
T.eq(sys.tabs[2].isSelected, true, "the General tab picked")
T.eq(rgb(backdropOf(sys.tabs[2]).fill.color), theme("surface2"), "and marked")
T.eq(rgb(backdropOf(sys.tabs[1]).fill.color), theme("surface"), "the Priest tab no longer")
W.spellBook[3].available = true
SB.spellsChanged()
T.check(sys.tabs[3]:IsShown() and backdropOf(sys.tabs[3]):IsShown(), "a tab the game shows gets its backdrop shown")
W.spellBook[3].available = false
SB.spellsChanged()
T.check(not backdropOf(sys.tabs[3]):IsShown(), "and hidden again")
SB.minimise(true)
T.eq(book.BookBGHalved.alpha, 0, "minimised: the halved page shown by the game stays faded")
T.check(book.BookBGHalved:IsShown(), "(the game showed it)")
SB.minimise(false)
SB.pick(1)

---------------------------------------------------------------------------
-- In combat: the spellbook opened, paged, picked and refreshed
---------------------------------------------------------------------------
SB.close()
local themedFrames = #SB.spells()
T.enterCombat()
SB.open()
SB.page(2)
SB.pick(2)
SB.spellsChanged()
-- New frames from the pool, made in combat: themed by the layout hook.
for i = 1, 20 do table.insert(W.spellBook[2].elements, { name = "Extra " .. i }) end
SB.pick(2)
T.check(#SB.spells() > themedFrames, "the pool made new spell frames in combat")
for _, s in ipairs(shownOf(SB.spells())) do
    T.eq(font(s.TextContainer.Name), body, "a spell shown in combat is themed")
    T.eq(SB.measured[s.TextContainer.Name], body, "before the game measures it")
end
T.eq(#W.secureCalls, 0, "no protected calls in combat")
-- A spell cast from the book in combat: the button's own click, untouched.
local casts = SB.casts
shownOf(SB.spells())[1].Button:Click()
T.eq(SB.casts, casts + 1, "the spell button's click is the game's")
T.leaveCombat()
T.eq(#W.secureCalls, 0, "none after combat either")
compare(snap, "spell buttons and the window still untouched after combat")
-- New buttons from combat: nothing of Fettle's on them.
for _, b in ipairs(SB.buttons) do
    T.eq(backdropOf(b), nil, "no backdrop behind a spell button")
    T.eq(b.hooks.OnClick, nil, "no script hooked on a spell button")
    T.eq(style.alphas[b.Icon] or style.alphas[b.Border], nil, "its art never faded")
end

---------------------------------------------------------------------------
-- Theme change
---------------------------------------------------------------------------
Themes.Set("neutral")
local s1 = shownOf(SB.spells())[1]
T.eq(font(s1.TextContainer.Name), Themes.Font("body"), "a theme change restyles the fonts")
T.eq(rgb(s1.TextContainer.Name.textColor), theme("text"), "and the colours")
T.eq(rgb(backdropOf(book).fill.color), theme("surface"), "and the backdrops")
Themes.Set("raidsage")

---------------------------------------------------------------------------
-- The game's look, with no reload
---------------------------------------------------------------------------
local printed = #W.printed
setting(false)
T.check(not skin.active, "switched off")
T.eq(#W.printed, printed, "no reload note")
for _, key in ipairs({ "TopBar", "BookBGLeft", "BookBGRight", "BookBGHalved", "Bookmark", "BookCornerFlipbook" }) do
    T.eq(book[key].alpha, 1, "the book's " .. key .. " back at the template's alpha")
end
T.check(not backdropOf(book):IsShown() and not backdropOf(book.TopBar):IsShown(), "Fettle's backdrops hidden")
for _, s in ipairs(SB.spells()) do
    local tc = s.TextContainer
    T.eq(tc.Name:GetFontObject(), _G.SystemFont_Large, "a spell's name follows the game's font object again")
    T.eq(font(tc.Name), GAME_FONT, "in the game's font")
    T.eq(rgb(tc.Name.textColor), INK, "and ink")
    T.eq(tc.SubName:GetFontObject(), _G.SystemFont_Med1, "its subtext too")
end
for _, h in ipairs(SB.headers()) do
    T.eq(h.Backplate.alpha, 0.65, "a heading's backplate back at the template's 0.65")
    T.eq(h.Border.alpha, 1, "its divider at 1")
    T.eq(h.Text:GetFontObject(), _G.SystemFont_Huge2, "its text on the game's font object")
end
for _, b in ipairs(sys.all) do
    T.eq(b.Left.alpha .. b.LeftHighlight.alpha, "10.4", "a tab's art at the template's alphas (highlights 0.4)")
    T.check(not backdropOf(b):IsShown(), "no tab backdrop")
end
T.eq(paged.PagingControls.PageText:GetFontObject(), _G.SystemFont_Med3, "the page number's font object back")
T.check(style:IsEmpty(), "nothing left restyled")
-- While off, the hooks do nothing.
SB.page(1)
SB.pick(1)
for _, s in ipairs(shownOf(SB.spells())) do
    T.eq(font(s.TextContainer.Name), GAME_FONT, "the hooks leave the book alone while the skin is off")
end
T.check(not backdropOf(sys.tabs[1]):IsShown(), "and the tabs")
-- On again.
setting(true)
T.eq(font(shownOf(SB.spells())[1].TextContainer.Name), body, "switched on again: restyled at once")
T.check(backdropOf(book):IsShown(), "the backdrop reused")
-- Switching off in combat waits for the end of combat.
T.enterCombat()
setting(false)
T.check(skin.active, "still on in combat")
T.leaveCombat()
T.check(not skin.active and book.TopBar.alpha == 1, "off when combat ends")
setting(true)

-- A profile with the skin off.
F.DB.CreateProfile("Plain")
F.DB.GetProfile("Plain").Skins = { spellbook = { enabled = false }, talents = { enabled = false } }
F.DB.char.override = "Plain"
F.SetProfileChanged()
T.check(not skin.active and book.TopBar.alpha == 1, "a profile with the skin off gives the game's look")
F.DB.char.override = nil
F.SetProfileChanged()
T.check(skin.active and book.TopBar.alpha == 0, "and back")

-- An error in a hook goes to the error handler; the game's page is shown.
local errors = {}
local realHandler = _G.geterrorhandler
_G.geterrorhandler = function() return function(e) errors[#errors + 1] = tostring(e) end end
local realFont = Themes.Font
Themes.Font = function() error("skin trouble") end
for i = 1, 14 do table.insert(W.spellBook[1].elements, { name = "Late " .. i }) end
local ok, err = pcall(SB.page, 3)
Themes.Font = realFont
_G.geterrorhandler = realHandler
T.check(ok, "an error in the skin never reaches the game's code: " .. tostring(err))
T.check(#errors >= 1 and errors[1]:find("skin trouble"), "it goes to the error handler")
T.check(#shownOf(SB.spells()) > 0, "the game's page was shown")

-- Nothing written on the game's frames; hooks only where they belong.
T.eq(fieldsWritten(), "", "no fields written on the game's frames (secure hooks only)")
T.eq(#W.secureCalls, 0, "no protected calls")
local hookedNames = {}
for tbl, names in pairs(hooked) do
    for name in pairs(names) do
        local who = tbl == paged and "paged" or tbl == sys and "tabs" or tostring(tbl.name or tbl.kind or tbl)
        hookedNames[#hookedNames + 1] = who .. "." .. name
    end
end
table.sort(hookedNames)
T.eq(table.concat(hookedNames, ","), "paged.ApplyLayout,tabs.SetTabShown,tabs.SetTabVisuallySelected",
    "only the paged frame's ApplyLayout and the category tab system are hooked")
T.eq(hookCount[paged].ApplyLayout, 1, "each once, through every apply")
T.eq(hookCount[sys].SetTabVisuallySelected, 1, "each once")
for _, f in ipairs(T.frames) do
    T.check(f.scripts.OnUpdate == nil, "no OnUpdate on any frame (" .. tostring(f.name) .. ")")
end
local scriptHooks = {}
for _, f in ipairs(SB.frames) do
    for script in pairs(f.hooks) do scriptHooks[#scriptHooks + 1] = tostring(f.name or f.kind) .. "." .. script end
end
T.eq(table.concat(scriptHooks, ", "), "", "no script hooked on any game frame (tabs included)")
-- Nothing of Fettle's inside a spell frame or a heading (pooled frames the
-- game hands out again; a spell frame is protected by its button).
for _, s in ipairs(SB.spells()) do
    T.eq(select("#", s:GetChildren()), 2, "a spell frame holds only its text container and button")
end
for _, h in ipairs(SB.headers()) do
    T.eq(select("#", h:GetChildren()), 0, "a heading holds no frame")
end
-- The interface-wide font objects keep the game's font.
for _, name in ipairs({ "SystemFont_Huge2", "SystemFont_Large", "SystemFont_Med1", "SystemFont_Med3", "GameFontNormalSmall" }) do
    T.eq(font(_G[name]), GAME_FONT, "the shared " .. name .. " keeps the game's font")
end

---------------------------------------------------------------------------
-- The settings page
---------------------------------------------------------------------------
local page = F.settingsPages.Skins
local tabsText, toggle = {}, nil
for _, e in ipairs(page.options) do
    if e.type == "tab" then tabsText[#tabsText + 1] = e.text end
    if e.type == "toggle" and e.key == "spellbook.enabled" then toggle = e end
    if e.tip then T.check(e.tip:find("%.$"), "tip is a sentence: " .. e.tip) end
    if e.type == "text" then T.check(e.text:find("^%u") and e.text:find("%.$"), "text is a sentence: " .. e.text) end
end
local found
for _, t in ipairs(tabsText) do if t == "Spellbook" then found = true end end
T.check(found, "a Spellbook tab on the Skins page")
T.check(toggle ~= nil and toggle.label == "Spellbook in your theme", "with its on/off switch")

local function fitsAll(label)
    SlashCmdList.FETTLE("")
    local Options = W.addons.Fettle_Options.ns.Options
    Options.Show("Skins")
    local shown = Options.pages.Skins
    T.check(shown and shown.controls.tabs ~= nil, label .. ": page shown with tabs")
    local view = Options.HEIGHT - 29 - 8 - 36
    for _, bt in ipairs(shown.controls.tabs.buttons) do
        bt:Click()
        T.check(shown.content.height <= view - 30,
            ("%s: %s fits (%d of %d px)"):format(label, bt.label.text, shown.content.height, view))
    end
end
fitsAll("100% text")
world({ sv = { FettleDB = { windowText = 1.3 } } })
T.eq(F.Kit.textScale(), 1.3, "text in windows at 130%")
fitsAll("130% text")

---------------------------------------------------------------------------
-- Load on demand: the window's addon loads when the spellbook first opens
---------------------------------------------------------------------------
world({ late = true })
T.check(not skin.active, "no spellbook yet: the skin waits")
T.eq(next(style.backdrops), nil, "and has made nothing")
T.fire("ADDON_LOADED", "Blizzard_SomethingElse")
T.check(not skin.active, "another addon's load changes nothing")
late()
T.check(skin.active, "applied when Blizzard_PlayerSpells loads")
SB.open()
T.eq(font(shownOf(SB.spells())[1].TextContainer.Name), Themes.Font("body"), "and the book opened right after is themed")
T.fire("ADDON_LOADED", "Blizzard_PlayerSpells")
SB.page(2)
T.eq(hookCount[SB.paged].ApplyLayout, 1, "loading twice hooks once")
T.eq(fieldsWritten(), "", "no fields written")
-- Loading in combat (the spellbook opened in combat): applied after.
world({ late = true })
T.enterCombat()
late()
T.check(not skin.active, "a spellbook that loads in combat waits")
SB.open()
T.eq(font(shownOf(SB.spells())[1].TextContainer.Name), GAME_FONT, "shown as the game's meanwhile")
T.eq(#W.secureCalls, 0, "with nothing made inside the protected window in combat")
T.leaveCombat()
T.check(skin.active, "styled when combat ends")
T.eq(font(shownOf(SB.spells())[1].TextContainer.Name), Themes.Font("body"), "including the page already shown")
T.eq(#W.secureCalls, 0, "no protected calls")
-- Off when it loads: nothing done, and on later.
world({ late = true, sv = { FettleDB = { profiles = { Default = { Skins = { spellbook = { enabled = false }, talents = { enabled = false } } } } } } })
late()
T.check(not skin.active and SB.book.TopBar.alpha == 1, "off: nothing styled when it loads")
setting(true)
T.check(skin.active and SB.book.TopBar.alpha == 0, "switched on later: styled")
-- No spellbook window at all (a classic game type's old SpellBookFrame).
world({ none = true })
_G.SpellBookFrame = T.newObject("Frame", "SpellBookFrame", UIParent)
T.fire("ADDON_LOADED", "Blizzard_PlayerSpells")
T.check(not skin.active, "no PlayerSpellsFrame: nothing applied")
local okTheme, errTheme = pcall(Themes.Set, "neutral")
T.check(okTheme, "a theme change without a spellbook doesn't error: " .. tostring(errTheme))
T.eq(#_G.SpellBookFrame.children, 0, "the classic SpellBookFrame is left alone")

---------------------------------------------------------------------------
-- WoW Forever (game type Camelot): icon tabs made again on every refresh
---------------------------------------------------------------------------
world({ forever = true })
SB = T.spellBook
sys = SB.tabSystem
snap = takeSnapshot()
SB.open()
T.eq(#sys.tabs, 2, "two icon tabs (the Pet category isn't available)")
local first = sys.tabs[1]
T.eq(first.squareMode, true, "square icon tabs")
T.eq(first.SquareBackgroundActive.alpha, 0, "their square art faded")
T.check(first.SquareBackgroundActive:IsShown(), "(shown by the game for the picked tab)")
T.eq(rgb(backdropOf(first).fill.color), theme("surface2"), "the picked tab marked")
T.eq(SB.book.TopBar.height, 0, "Forever's header strip has no height")
T.eq(SB.book.BookCornerFlipbook.alpha, 0, "its page corner (hidden by the game) faded all the same")
W.spellBook[3].available = true
SB.spellsChanged()
T.eq(#sys.tabs, 3, "the tabs made again, one more")
for _, b in ipairs(sys.tabs) do
    T.eq(b.SquareBackground.alpha .. b.SquareBackgroundActive.alpha, "00", "every remade tab faded")
    T.check(backdropOf(b):IsShown(), "with its backdrop")
end
W.spellBook[3].available = false
SB.spellsChanged()
T.eq(#sys.tabs, 2, "and one fewer")
local released = sys.pool[1]
T.check(released and not released:IsShown(), "the third tab back in the game's pool, hidden")
T.check(not backdropOf(released):IsShown(), "its backdrop hidden with it")
T.enterCombat()
W.spellBook[3].available = true
SB.spellsChanged()
SB.pick(3)
T.eq(rgb(backdropOf(sys.tabs[3]).fill.color), theme("surface2"), "a tab remade and picked in combat is themed")
T.eq(#W.secureCalls, 0, "no protected calls")
T.leaveCombat()
compare(snap, "Forever: spell buttons and the window untouched")
T.eq(fieldsWritten(), "", "Forever: no fields written")
setting(false)
for _, b in ipairs(sys.all) do
    T.eq(b.SquareBackground.alpha .. b.SquareBackgroundActive.alpha .. b.MiddleHighlight.alpha, "110.4",
        "Forever: the tabs' art back at the template's alphas")
end
T.check(style:IsEmpty(), "Forever: nothing left restyled")

T.done("skins_spellbook")
