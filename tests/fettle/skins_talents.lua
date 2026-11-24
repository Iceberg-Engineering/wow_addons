-- Skins (roadmap 4.8): the talent panel skin. Outer chrome only: the
-- window's frame art faded behind a backdrop of Fettle's, its title in the
-- theme's heading face, its tabs themed. Nothing under the talent tree
-- canvas (or any other page) touched; no protected calls in combat; no
-- fields written on the game's frames; the game's look back without a
-- reload; waiting for the load-on-demand window; the hooks doing their
-- work when the game itself picks, shows and hides tabs; WoW Forever's
-- hidden tab system, the 10.x ClassTalentFrame and the classic-style
-- PlayerTalentFrame; and the settings tab at 100% and 130% text.
local T = dofile("tests/lib/wow.lua")
dofile("tests/lib/playerspells.lua")(T)
local W, F, ns, skin, style, win, host, Themes, Kit

local GAME_FONT = "Fonts\\FRIZQT__.TTF"

local function settingsStub()
    _G.Settings = {
        RegisterCanvasLayoutCategory = function(frame, name) return { frame = frame, name = name } end,
        RegisterAddOnCategory = function() end,
    }
end

-- Secure hooks may add to the game's tables; nothing else may. Like the
-- client, a hook runs as addon code even when the game's own (secure) code
-- called the hooked function, so its protected calls in combat count.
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
        return realHook(tbl, name, function(...) T.insecure(fn, ...) end)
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
    for _, f in ipairs(T.talents.frames) do
        local keys = T.talents.keys[f]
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

-- Everything under a frame (its child frames and regions, at any depth).
local function under(f, out)
    out = out or {}
    for _, c in ipairs(f.children or {}) do
        out[#out + 1] = c
        under(c, out)
    end
    return out
end
-- What the skin could have changed on an object, as text.
local function state(o)
    local font = o.font and table.concat({ tostring(o.font[1]), tostring(o.font[2]) }, "/") or "-"
    local c = o.textColor and table.concat(o.textColor, ",") or "-"
    local col = o.color and table.concat(o.color, ",") or "-"
    local n = 0
    for _ in pairs(o.children or {}) do n = n + 1 end
    local keys = {}
    for k in pairs(o) do if type(k) == "string" then keys[#keys + 1] = k end end
    table.sort(keys)
    return table.concat({ font, tostring(o.fontObject and o.fontObject.name), c, col, tostring(o.alpha),
        tostring(o.atlas), tostring(o.texture), tostring(o.shown), #(o.points or {}), n, tostring(o.level),
        table.concat(keys, " ") }, "|")
end
-- A snapshot of every page (the talent tree canvas above all) and all
-- that is under them.
local function snapshotPages()
    local snap = {}
    for _, page in ipairs(T.talents.pages) do
        snap[page] = state(page)
        for _, o in ipairs(under(page)) do snap[o] = state(o) end
    end
    return snap
end
-- The pages as the game left them: compared object by object, with what
-- the game itself changed since (the expected) applied to the snapshot.
local function pagesUntouched(snap, label)
    local bad = {}
    for o, before in pairs(snap) do
        if state(o) ~= before then bad[#bad + 1] = tostring(o.name or o.kind) end
        if hooked[o] then bad[#bad + 1] = "hook on " .. tostring(o.name or o.kind) end
        if style.backdrops[o] or style.alphas[o] or style.fonts[o] or style.colours[o] or style.bars[o] then
            bad[#bad + 1] = "styled " .. tostring(o.name or o.kind)
        end
    end
    T.eq(table.concat(bad, ", "), "", label .. ": nothing under the pages touched")
end
-- No frame of Fettle's anywhere under a page.
local function noneOfOursUnder(label)
    local mine = {}
    for _, bd in pairs(style.backdrops) do mine[bd] = true end
    local found = 0
    for _, page in ipairs(T.talents.pages) do
        for _, o in ipairs(under(page)) do if mine[o] then found = found + 1 end end
    end
    T.eq(found, 0, label .. ": no frame of Fettle's inside a page")
end

-- A fresh world. opts: as for T.installPlayerSpells, plus sv, late (the
-- window loads after Fettle), before().
local function world(opts)
    opts = opts or {}
    T.reset()
    settingsStub()
    T.installTooltip()
    trackHooks()
    W = T.world
    T.implicitProtection = true
    if opts.sv then W.sv = opts.sv end
    if not opts.late then win = T.installPlayerSpells(opts) end
    if opts.before then opts.before() end
    T.addon("Fettle_Options")
    T.addon("Fettle_Skins")
    F = T.loadAddon("Fettle", { modulesOn = true })
    Themes = F.Themes
    T.login()
    T.strictFrames = true
    ns = W.addons.Fettle_Skins.ns
    host = ns.host
    Kit = host:Kit()
    skin = ns.Skins.byId.talents
    style = skin and skin.style
end

local function font(fs) return (fs:GetFont()) end
local function rgb(c) return table.concat({ c[1], c[2], c[3] }, ",") end
local function theme(token)
    local r, g, b = host:Color(token)
    return table.concat({ r, g, b }, ",")
end
local function backdropOf(target) return style.backdrops[target] end
local function setSkin(on)
    local db = host:GetDB()
    db.talents.enabled = on
    F.settingsPages.Skins.onChange(host, "talents.enabled", on)
end

---------------------------------------------------------------------------
-- Registered; waits for the load-on-demand window
---------------------------------------------------------------------------
world({ late = true })
T.check(skin ~= nil, "a talent skin is registered")
T.eq(host:GetDB().talents.enabled, true, "on by default (the Skins module itself is opt-in)")
T.check(not skin.active, "no talent window yet: the skin waits")
T.eq(type(skin.addon), "table", "it names the addons it waits for")
local names = table.concat(skin.addon, ",")
T.check(names:find("Blizzard_PlayerSpells", 1, true) and names:find("Blizzard_ClassTalentUI", 1, true)
    and names:find("Blizzard_TalentUI", 1, true), "the live, 10.x and classic-style windows' addons")
T.fire("ADDON_LOADED", "Blizzard_SomethingElse")
T.check(not skin.active, "another addon loading changes nothing")
T.strictFrames = false
win = T.installPlayerSpells()
T.strictFrames = true
T.check(not skin.active, "the window is there, but nothing is done before its addon's ADDON_LOADED")
T.eq(win.NineSlice.alpha, 1, "the game's art untouched until then")
T.fire("ADDON_LOADED", "Blizzard_PlayerSpells")
T.check(skin.active, "applied when the window's addon loads")
T.eq(win.NineSlice.alpha, 0, "and the frame art faded at once")
T.fire("ADDON_LOADED", "Blizzard_PlayerSpells")
T.eq(hookCount[win.TabSystem].SetTabVisuallySelected, 1, "loading twice hooks once")
T.eq(fieldsWritten(), "", "no fields written")

-- Nothing in the window is secure of its own: without a flyout opened from
-- the spellbook, it isn't protected at all.
T.eq((win:IsProtected()), false, "no secure frame of the window's own")

-- Loaded in combat (a flyout opened from the spellbook earlier, so the
-- window is implicitly protected): applied when combat ends, never during it.
world({ late = true })
T.enterCombat()
T.strictFrames = false
win = T.installPlayerSpells({ flyout = true })
T.strictFrames = true
T.fire("ADDON_LOADED", "Blizzard_PlayerSpells")
T.check(not skin.active, "a window that loads in combat waits")
T.eq(win.NineSlice.alpha, 1, "nothing faded in combat")
T.eq(backdropOf(win), nil, "and no backdrop made inside the (implicitly protected) window in combat")
T.eq(#W.secureCalls, 0, "no protected calls")
T.leaveCombat()
T.check(skin.active, "styled after combat")
T.check(backdropOf(win) ~= nil, "the backdrop made out of combat")

-- Fettle_Skins loading after the window (already there at login).
world()
T.check(skin.active, "a window already loaded is styled at once")

---------------------------------------------------------------------------
-- The live window: themed chrome
---------------------------------------------------------------------------
world({ flyout = true })
local tabs = win.TabSystem.tabs
local TAB = T.talents.TAB
local pagesBefore = snapshotPages()
T.talents.open(TAB.TALENTS)
local snap = snapshotPages() -- the game opened the window and laid out the tree
local head = Themes.Font("head")
T.check(head ~= GAME_FONT, "the theme has its own heading font (RaidSage)")
do
    local any, explicit = win:IsProtected()
    T.check(any and not explicit, "the window is implicitly protected by the secure SpellFlyout left parented under a spellbook item")
    T.eq(T.talents.flyout:GetParent(), T.talents.flyoutButton, "reparented by AttachToButton, only hidden by DetatchFromButton")
end
-- The frame art faded, Fettle's backdrop in its place.
T.eq(win.NineSlice.alpha .. win.Bg.alpha .. win.TopTileStreaks.alpha, "000", "the frame's NineSlice, background and streaks fade out")
local bd = backdropOf(win)
T.check(bd and bd:IsShown() and bd:IsVisible(), "a themed backdrop shows with the window")
T.eq(bd:GetParent(), win, "inside the window (so it shows and hides with it)")
T.eq(bd:GetFrameLevel(), win:GetFrameLevel(), "at the window's own level, under its pages and title")
T.check(bd:GetFrameLevel() < win.TalentsFrame:GetFrameLevel(), "under the talent tree")
T.eq(bd.points[1][2], win, "anchored to the window")
T.eq(rgb(bd.fill.color), theme("bg"), "in the theme's background colour")
-- The title.
local title = win.TitleContainer.TitleText
T.eq(title.text, "Talents", "the game's title")
T.eq(font(title), head, "in the theme's heading face")
T.eq(select(2, title:GetFont()), 12, "at the game's size")
T.eq(rgb(title.textColor), theme("accent"), "in the accent colour")
-- What is left alone on the window itself.
T.eq(win.PortraitContainer.portrait.alpha, 1, "the portrait (the spec icon) is left alone")
T.eq(win.PortraitContainer.alpha .. win.CloseButton.alpha .. win.MaximizeMinimizeButton.alpha, "111", "and the window's buttons")
T.eq(#win.points .. "/" .. win.width .. "x" .. win.height, "1/1618x883", "the window isn't moved or sized")
T.eq(win.scale, nil, "or scaled")
-- The tabs.
for i, b in ipairs(tabs) do
    for _, k in ipairs({ "Left", "Middle", "Right", "LeftActive", "MiddleActive", "RightActive",
        "LeftHighlight", "MiddleHighlight", "RightHighlight" }) do
        T.eq(b[k].alpha, 0, "tab " .. i .. ": the game's " .. k .. " art faded")
    end
    local tbd = backdropOf(b)
    T.check(tbd and tbd:IsShown(), "tab " .. i .. ": a themed backdrop")
    T.eq(tbd:GetParent(), win.TabSystem, "a child of the tab system, not of the game's tab")
    T.check(tbd:GetFrameLevel() < b:GetFrameLevel(), "under the tab (so under its label)")
    T.eq(b.Text:GetFontObject(), b.isSelected and _G.GameFontHighlightSmall or _G.GameFontNormalSmall,
        "tab " .. i .. ": its label keeps the game's font object")
end
-- Tab labels keep the game's fonts; the shared font objects are never
-- changed.
for i, b in ipairs(tabs) do T.eq(font(b.Text), GAME_FONT, "tab " .. i .. ": its label in the game's font") end
for _, name in ipairs({ "GameFontNormal", "GameFontNormalSmall", "GameFontHighlightSmall" }) do
    T.eq(font(_G[name]), GAME_FONT, "the shared " .. name .. " is unchanged")
end
-- Frame levels (SetFrameLevelsFromBaseLevel(5000)): the NineSlice,
-- portrait, title and close button and the pages all sit above Fettle's
-- backdrop, so its edge shows only in the margin around the pages.
for _, o in ipairs({ win.NineSlice, win.PortraitContainer, win.TitleContainer, win.CloseButton, win.TalentsFrame }) do
    T.check(o:GetFrameLevel() > bd:GetFrameLevel(), "above the backdrop: level " .. o:GetFrameLevel())
end
local picked, other = tabs[TAB.TALENTS], tabs[TAB.SPEC]
T.check(picked.isSelected and not other.isSelected, "the game picked the talents tab")
T.eq(rgb(backdropOf(picked).fill.color), theme("surface2"), "the picked tab in surface2")
T.eq(backdropOf(picked).edge.token, "accent", "with an accent border")
T.eq(rgb(backdropOf(other).fill.color), theme("surface"), "the others in surface")
T.eq(backdropOf(other).edge.token, "line2", "with a line2 border")

-- Nothing under any page: the game's own changes only.
pagesUntouched(snap, "opened")
noneOfOursUnder("opened")
T.check(pagesBefore ~= nil, "pages snapshotted before opening")

---------------------------------------------------------------------------
-- The hooks have teeth: the game picks, shows and hides tabs itself
---------------------------------------------------------------------------
-- The game picks the spellbook (a tab click goes through the tab system's
-- callback to the window's SetTab).
win.TabSystem:SetTab(TAB.SPELLBOOK, true)
T.check(tabs[TAB.SPELLBOOK].isSelected and not picked.isSelected, "the game picked the spellbook tab")
T.eq(win.TitleContainer.TitleText.text, "Spellbook", "and set its title")
T.eq(backdropOf(tabs[TAB.SPELLBOOK]).edge.token, "accent", "the newly picked tab's border follows at once (the hook)")
T.eq(rgb(backdropOf(tabs[TAB.SPELLBOOK]).fill.color), theme("surface2"), "and its fill")
T.eq(backdropOf(picked).edge.token, "line2", "the old one goes back to line2")
T.eq(tabs[TAB.SPELLBOOK].Left.alpha .. tabs[TAB.SPELLBOOK].LeftActive.alpha, "00", "the game's tab art stays faded through its SetShown")
T.check(not tabs[TAB.SPELLBOOK].Left:IsShown() and tabs[TAB.SPELLBOOK].LeftActive:IsShown(), "the game still shows and hides its own art")
T.eq(font(win.TitleContainer.TitleText), head, "the title keeps the heading face through SetTitle")
-- The game hides a tab (UpdateTabs, the spec tab while unavailable).
T.talents.available[TAB.SPEC] = false
win:UpdateTabs()
T.check(not tabs[TAB.SPEC]:IsShown(), "the game hid the spec tab")
T.check(not backdropOf(tabs[TAB.SPEC]):IsShown(), "its backdrop hides with it (the SetTabShown hook)")
T.talents.available[TAB.SPEC] = true
win:UpdateTabs()
T.check(backdropOf(tabs[TAB.SPEC]):IsShown(), "and shows again")
-- Back to the talents tab for what follows.
win.TabSystem:SetTab(TAB.TALENTS, true)
T.eq(backdropOf(picked).edge.token, "accent", "back on the talents tab")

-- In combat: the game changes tabs and talents, applies a loadout; the
-- hooks run and call nothing protected.
T.enterCombat()
win.TabSystem:SetTab(TAB.SPEC, true)
T.talents.available[TAB.SPELLBOOK] = false
win:UpdateTabs()
T.talents.available[TAB.SPELLBOOK] = true
win:UpdateTabs()
T.talents.refreshTree(9)
T.talents.changeTalent(2)
T.talents.applyLoadout("Raid")
win.TabSystem:SetTab(TAB.TALENTS, true)
T.eq(#W.secureCalls, 0, "no protected calls in combat from the hooks: " .. table.concat(W.secureCalls, ", "))
T.eq(backdropOf(picked).edge.token, "accent", "the hooks still recolour in combat")
T.eq(T.talents.applied, "Raid", "the game's loadout applied")
T.leaveCombat()

-- The tree canvas: talents changed, a loadout applied, buttons and edges
-- acquired from the pools, all with the skin on. None of it is touched.
T.talents.refreshTree(12)
T.talents.changeTalent(3)
T.talents.applyLoadout("Mythic+")
local tree = T.talents.tree
for _, b in ipairs(T.talents.buttons) do
    T.check(style.fonts[b.SpendText] == nil and style.alphas[b.Border] == nil and style.alphas[b.Icon] == nil,
        "a talent button is never styled")
    T.eq(font(b.SpendText), GAME_FONT, "its text keeps the game's font")
end
for _, e in ipairs(T.talents.edges) do T.eq(style.alphas[e], nil, "an edge is never faded") end
T.eq(font(tree.ApplyButton.Text) .. font(tree.LoadSystem.Dropdown.Text), GAME_FONT .. GAME_FONT, "the apply button and loadout dropdown keep the game's font")
T.eq(font(tree.ClassCurrencyDisplay.CurrencyLabel), GAME_FONT, "the tree's own headings are the game's")
T.eq(tree.Background.alpha .. tree.BlackBG.alpha .. tree.BottomBar.alpha, "111", "the tree's background art is the game's")
local treeFns = {}
for k, v in pairs(tree) do if type(v) == "function" then treeFns[k] = v end end
T.eq(next(treeFns), nil, "the tree has no function fields of ours (nothing hooked on it)")
for _, o in ipairs({ win, win.TalentsFrame, win.SpecFrame, win.SpellBookFrame, tree.ApplyButton, tree.UndoButton,
    tree.LoadSystem, tree.LoadSystem.Dropdown, tree.ButtonsParent }) do
    T.eq(hooked[o], nil, "no secure hook on " .. tostring(o.name or o.kind))
    for script in pairs(o.hooks) do T.check(false, "a script hooked on " .. tostring(o.name or o.kind) .. ": " .. script) end
end
for _, o in ipairs(T.talents.frames) do
    for script in pairs(o.hooks or {}) do T.check(false, "a script hooked on the game's " .. tostring(o.name or o.kind) .. ": " .. script) end
end
local hookedTables = 0
for tbl in pairs(hooked) do
    hookedTables = hookedTables + 1
    T.eq(tbl, win.TabSystem, "the only table hooked is the tab system")
end
T.eq(hookedTables, 1, "one table hooked")
T.eq(table.concat((function()
    local t = {}
    for k in pairs(hooked[win.TabSystem]) do t[#t + 1] = k end
    table.sort(t)
    return t
end)(), ","), "SetTabShown,SetTabVisuallySelected", "and only its SetTabVisuallySelected and SetTabShown")
noneOfOursUnder("after talents and loadouts")
-- The page snapshot again, now with every change the game made since.
pagesUntouched(snapshotPages(), "after talents and loadouts (fresh)")

---------------------------------------------------------------------------
-- Theme change
---------------------------------------------------------------------------
Themes.Set("neutral")
T.eq(font(title), Themes.Font("head"), "a theme change restyles the title")
T.eq(rgb(title.textColor), theme("accent"), "and its colour")
T.eq(rgb(bd.fill.color), theme("bg"), "and the backdrop")
T.eq(rgb(backdropOf(picked).fill.color), theme("surface2"), "and the tabs")
Themes.Set("raidsage")
T.eq(font(title), head, "and back")

---------------------------------------------------------------------------
-- The game's look, with no reload
---------------------------------------------------------------------------
local printed = #W.printed
setSkin(false)
T.check(not skin.active, "switched off")
T.eq(#W.printed, printed, "no reload note")
T.eq(win.NineSlice.alpha .. win.Bg.alpha .. win.TopTileStreaks.alpha, "111", "the frame art is back")
T.check(not bd:IsShown(), "Fettle's backdrop hidden")
T.eq(title:GetFontObject(), _G.GameFontNormal, "the title follows the game's font object again")
T.eq(font(title), GAME_FONT, "the game's font")
T.eq(rgb(title.textColor), "1,0.82,0", "and colour")
for i, b in ipairs(tabs) do
    T.eq(b.Left.alpha .. b.Middle.alpha .. b.Right.alpha .. b.LeftActive.alpha .. b.MiddleActive.alpha .. b.RightActive.alpha,
        "111111", "tab " .. i .. ": its art back")
    T.eq(b.LeftHighlight.alpha .. "/" .. b.MiddleHighlight.alpha .. "/" .. b.RightHighlight.alpha, "0.4/0.4/0.4",
        "tab " .. i .. ": its highlights at the template's 0.4")
    T.check(not backdropOf(b):IsShown(), "tab " .. i .. ": no backdrop")
end
T.check(style:IsEmpty(), "nothing left restyled")
-- While off, the hooks do nothing.
win.TabSystem:SetTab(TAB.SPELLBOOK, true)
T.check(not backdropOf(tabs[TAB.SPELLBOOK]):IsShown(), "the hooks leave the tabs alone while the skin is off")
T.eq(backdropOf(tabs[TAB.SPELLBOOK]).edge.token, "line2", "not even recoloured")
T.eq(tabs[TAB.SPELLBOOK].Left.alpha, 1, "or faded")
-- Closed and opened again with the skin off.
T.talents.close()
T.talents.open(TAB.TALENTS)
T.check(not bd:IsShown(), "no backdrop on the game's look")
-- On again, while the window is closed: shown with it when it opens.
T.talents.close()
setSkin(true)
T.check(skin.active and bd:IsShown() and not bd:IsVisible(), "on again: the backdrop is ready, hidden with the closed window")
T.talents.open(TAB.TALENTS)
T.check(bd:IsVisible(), "and shows when the window opens")
T.eq(backdropOf(picked).edge.token, "accent", "the picked tab themed again")
-- Art recorded at an alpha other than the template's (caught mid-way
-- through something): restore gives the template's back.
setSkin(false)
tabs[1].LeftHighlight:SetAlpha(0.25)
tabs[1].Left:SetAlpha(0.5)
win.NineSlice:SetAlpha(0.6)
setSkin(true)
setSkin(false)
T.eq(tabs[1].LeftHighlight.alpha .. "/" .. tabs[1].Left.alpha .. "/" .. win.NineSlice.alpha, "0.4/1/1",
    "restore gives the template's alphas, not the ones read")
setSkin(true)

-- Switching off in combat waits for the end of combat.
T.enterCombat()
setSkin(false)
T.check(skin.active, "still on in combat")
T.eq(win.NineSlice.alpha, 0, "nothing changed in combat")
T.leaveCombat()
T.check(not skin.active and win.NineSlice.alpha == 1, "off when combat ends")
setSkin(true)

-- A profile with the skin off.
F.DB.CreateProfile("Plain")
F.DB.GetProfile("Plain").Skins = { talents = { enabled = false } }
F.DB.char.override = "Plain"
F.SetProfileChanged()
T.check(not skin.active and win.NineSlice.alpha == 1, "a profile with the skin off gives the game's look")
F.DB.char.override = nil
F.SetProfileChanged()
T.check(skin.active and win.NineSlice.alpha == 0, "and back")

-- An error in the skin's hook never reaches the game's code.
local errors = {}
local realHandler = _G.geterrorhandler
_G.geterrorhandler = function() return function(e) errors[#errors + 1] = tostring(e) end end
local realSetBorder = Kit.SetBorder
Kit.SetBorder = function() error("skin trouble") end
local ok, err = pcall(win.TabSystem.SetTab, win.TabSystem, TAB.SPELLBOOK, true)
Kit.SetBorder = realSetBorder
T.check(ok, "an error in the skin never reaches the game's tab change: " .. tostring(err))
T.check(#errors >= 1 and errors[1]:find("skin trouble"), "it goes to the error handler")
T.check(tabs[TAB.SPELLBOOK].isSelected, "the game's tab change did its work")
_G.geterrorhandler = realHandler

-- Nothing written on the game's frames, nothing protected in combat, no
-- polling.
T.eq(fieldsWritten(), "", "no fields written on the game's frames (secure hooks only)")
T.eq(#W.secureCalls, 0, "no protected calls in combat")
for _, f in ipairs(T.frames) do
    T.check(f.scripts.OnUpdate == nil, "no OnUpdate on any frame (" .. tostring(f.name) .. ")")
end
T.eq(hookCount[win.TabSystem].SetTabVisuallySelected .. hookCount[win.TabSystem].SetTabShown, "11",
    "each hook set once, through every apply")
pagesUntouched(snapshotPages(), "at the end")

---------------------------------------------------------------------------
-- WoW Forever: the tab system hidden by the game type, the window sized
-- per page
---------------------------------------------------------------------------
world({ forever = true })
T.talents.open(TAB.TALENTS)
T.check(not win.TabSystem:IsShown(), "Forever hides the tab system")
T.eq(win.width .. "x" .. win.height, "1218x708", "and sizes the window for the talents page")
T.eq(win.NineSlice.alpha, 0, "the frame art faded")
T.check(backdropOf(win):IsVisible(), "the backdrop shows with the window")
T.eq(backdropOf(win).points[1][2], win, "anchored to the window, so it follows the game's sizing")
T.eq(font(win.TitleContainer.TitleText), Themes.Font("head"), "the title themed")
T.check(not backdropOf(win.TabSystem.tabs[TAB.TALENTS]):IsVisible(), "the tab backdrops stay hidden with the hidden tab system")
win:SetTab(TAB.SPELLBOOK) -- the spellbook micro button
T.eq(win.width .. "x" .. win.height, "1154x720", "the spellbook page's size")
T.eq(font(win.TitleContainer.TitleText), Themes.Font("head"), "the title stays themed")
T.eq(#win.points, 1, "never moved by the skin")
T.eq(fieldsWritten(), "", "no fields written")

---------------------------------------------------------------------------
-- 10.x: ClassTalentFrame (the same portrait frame and tab system)
---------------------------------------------------------------------------
world({ name = "ClassTalentFrame" })
T.check(skin.active, "the skin finds ClassTalentFrame")
T.talents.open(TAB.TALENTS)
T.eq(win.NineSlice.alpha, 0, "its frame art faded")
T.eq(font(win.TitleContainer.TitleText), Themes.Font("head"), "its title themed")
T.eq(backdropOf(win.TabSystem.tabs[TAB.TALENTS]).edge.token, "accent", "its tabs themed")
T.eq(hookCount[win.TabSystem].SetTabVisuallySelected, 1, "its tab system hooked")

---------------------------------------------------------------------------
-- Classic-style: PlayerTalentFrame (ButtonFrameTemplate), and the oldest
-- one drawn by fixed textures
---------------------------------------------------------------------------
world({ classic = true })
T.check(skin.active, "the skin finds PlayerTalentFrame")
T.talents.open()
T.eq(win.NineSlice.alpha .. win.Bg.alpha .. win.TopTileStreaks.alpha, "000", "its frame art faded")
T.check(backdropOf(win):IsVisible(), "a backdrop in its place")
T.eq(font(win.TitleContainer.TitleText), Themes.Font("head"), "its title themed")
T.eq(win.Inset.NineSlice.alpha .. win.Inset.Bg.alpha, "11", "its inset (the content) left alone")
T.eq(T.talents.tabs[1].Left.alpha, 1, "classic tabs left alone (no hooks there)")
T.eq(next(hooked), nil, "nothing hooked")
setSkin(false)
T.eq(win.NineSlice.alpha, 1, "the game's look back")
T.eq(font(win.TitleContainer.TitleText), GAME_FONT, "and its title font")
T.eq(fieldsWritten(), "", "no fields written")

world({ vanilla = true })
T.check(skin.active, "the skin finds the oldest PlayerTalentFrame")
T.eq(font(_G.PlayerTalentFrameTitleText), Themes.Font("head"), "its title themed, found by name")
T.eq(backdropOf(win), nil, "no backdrop: the window's shape is its art's")
T.eq(_G.PlayerTalentFrameTopLeft.alpha, 1, "its art left alone")
setSkin(false)
T.eq(font(_G.PlayerTalentFrameTitleText), GAME_FONT, "the game's title font back")
T.eq(fieldsWritten(), "", "no fields written")

---------------------------------------------------------------------------
-- The settings tab, at 100% and 130% text
---------------------------------------------------------------------------
local function settingsChecks(label)
    local page = F.settingsPages.Skins
    local tabsSeen, inTalents = {}, false
    local toggle
    for _, e in ipairs(page.options) do
        if e.type == "tab" then
            tabsSeen[#tabsSeen + 1] = e.text
            inTalents = e.text == "Talents"
        elseif inTalents and e.type == "toggle" then
            toggle = e
        end
        if e.tip then T.check(e.tip:find("%.$"), "tip is a sentence: " .. e.tip) end
        if e.type == "text" then T.check(e.text:find("^%u") and e.text:find("%.$"), "text is a sentence: " .. e.text) end
    end
    T.check(table.concat(tabsSeen, ","):find("Talents", 1, true), label .. ": a Talents tab on the Skins page")
    T.eq(toggle and toggle.key, "talents.enabled", label .. ": its on/off switch")
    SlashCmdList.FETTLE("")
    local Options = W.addons.Fettle_Options.ns.Options
    Options.Show("Skins")
    local shown = Options.pages.Skins
    T.check(shown and shown.controls.tabs ~= nil, label .. ": page shown with tabs")
    -- Each section opens from the side list (tests/fettle/page_budget.lua
    -- checks that each fits).
    local found = false
    for n, words in ipairs(shown.controls.tabs.labels) do
        Options.subButtons[n]:Click()
        T.eq(shown.controls.tabs.selected, n, ("%s: %s opens"):format(label, words))
        if words == "Talents" then found = true end
    end
    T.check(found, label .. ": the Talents tab is clickable")
end
world()
settingsChecks("100% text")
T.fire("PLAYER_LOGOUT")
T.saveVariables("FettleDB")
T.eq(W.sv.FettleDB.profiles.Default.Skins, nil, "defaults aren't saved")
world({ sv = { FettleDB = { windowText = 1.3 } } })
T.eq(F.Kit.textScale(), 1.3, "text in windows at 130%")
settingsChecks("130% text")

-- A client with no talent window at all: loads, waits, never errors.
world({ late = true })
T.check(not skin.active, "no window: nothing applied")
ok, err = pcall(Themes.Set, "neutral")
T.check(ok, "a theme change without a window doesn't error: " .. tostring(err))

T.done("skins_talents")
