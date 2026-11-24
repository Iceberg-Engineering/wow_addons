-- Fathom_Skins: the talent panel skin (roadmap 4.8). Outer chrome only.
--
-- The game's talent window, found by name:
--   PlayerSpellsFrame (Blizzard_PlayerSpells: live, and WoW Forever, where
--     it holds the specialisation, talent and spellbook pages behind a tab
--     system, and where Forever's game type hides that tab system and opens
--     each page from its own micro button instead);
--   ClassTalentFrame (Blizzard_ClassTalentUI, the 10.x talent window, the
--     same portrait frame with a tab system);
--   PlayerTalentFrame (Blizzard_TalentUI, classic-style clients).
--
-- What changes: the window's own frame art (its NineSlice border, its rock
-- background and the streaks under the title) fades out, and a backdrop
-- of Fathom's in the theme's background colour with a 1 px border takes
-- its place; the title takes the theme's heading face and the accent
-- colour; the tabs under the window lose the game's tab art and get a
-- backdrop each, the picked one in surface2 with an accent border. Tab
-- labels keep the game's fonts: the game gives a tab a new font object
-- each time a tab is picked and on every mouse-over, so a face set on the
-- label would not last without hooking the tab's scripts.
--
-- What never changes, by design: anything inside the pages. The talent
-- tree canvas (TalentsFrame: its buttons, nodes and edges, which come
-- from pools and are refreshed all the time), the loadout dropdown, the
-- apply, undo and reset buttons, the search box, the hero talents, the PvP
-- talents, the specialisation page and the spellbook page are the game's,
-- untouched: nothing is read, faded, styled, anchored or hooked under
-- them. Talent changes and loadouts go through protected paths, and those
-- pages are where the game's own code runs them. Also left alone: where
-- the window is and how big (the game's panel manager owns it), its
-- portrait (the spec icon), its close and maximise buttons, and the tab
-- labels' fonts and colours.
--
-- Taint and hooks: the window is restyled once out of combat when the skin
-- is switched on or its addon loads (and on theme and profile changes).
-- After that, two secure post-hooks on the tab system itself
-- (SetTabVisuallySelected, which the window's SetTab calls after it has
-- shown the page, and SetTabShown, which UpdateTabs calls) recolour and
-- show or hide Fathom's own tab backdrops and fade any new tab's art. They
-- run after the game's code has finished, read fields only (the tab
-- list, each tab's isSelected and its art's parentKeys), call nothing of
-- the game's, write no field and only call SetAlpha on the tabs' art; the
-- tab system is not a protected frame. No script is hooked on any game
-- frame. Classic-style windows get the frame art and title only, at
-- apply, with no hooks.

local _, ns = ...
local L = ns.L
local Skins = ns.Skins
local Kit = ns.host:Kit()

-- The windows that hold talents, modern ones first. Each is a portrait
-- frame (NineSlice, Bg, TopTileStreaks, TitleContainer.TitleText).
local MODERN = { "PlayerSpellsFrame", "ClassTalentFrame" }
local CLASSIC = "PlayerTalentFrame"
-- The frame art faded out, with the alpha each has in the template (what
-- restore gives back).
local FRAME_ART = { "NineSlice", "Bg", "TopTileStreaks" }
-- A tab's art (TabSystemButtonArtTemplate): shown and hidden by the game
-- as a tab is picked, never faded by it, so SetAlpha(0) lasts. The
-- highlights are at 0.4 in the template.
local TAB_ART = {
    { "Left", 1 }, { "Middle", 1 }, { "Right", 1 },
    { "LeftActive", 1 }, { "MiddleActive", 1 }, { "RightActive", 1 },
    { "LeftHighlight", 0.4 }, { "MiddleHighlight", 0.4 }, { "RightHighlight", 0.4 },
}
-- A tab's backdrop sits 3 px inside the tab's 32 px art box.
local TAB_INSET = -3

local function frame(name)
    local f = _G[name]
    if type(f) == "table" and type(f.GetObjectType) == "function" then return f end
end

-- The game's talent window on this client, its name, and whether it is a
-- modern one (with a tab system).
local function window()
    for _, name in ipairs(MODERN) do
        local f = frame(name)
        if f then return f, name, true end
    end
    local f = frame(CLASSIC)
    if f then return f, CLASSIC, false end
end

local skin

---------------------------------------------------------------------------
-- The window's own chrome
---------------------------------------------------------------------------

-- The title: the window's own string (the template's TitleContainer
-- TitleText, or a classic window's named one). It follows the shared
-- GameFontNormal, which the whole interface uses, so the face goes on the
-- string and its font object comes back on restore.
local function title(f, name)
    local c = f.TitleContainer
    local fs = type(c) == "table" and c.TitleText or nil
    if fs == nil then fs = _G[name .. "TitleText"] end
    return fs
end

local function chrome(style, f, name)
    if not ns.Plain(f) then return end
    local fs = title(f, name)
    if fs then
        style:Font(fs, "head")
        style:TextColour(fs, "accent")
    end
    -- A window drawn by a NineSlice gets Fathom's backdrop in place of its
    -- art; a classic window drawn by fixed textures keeps its art (its
    -- shape is the art's, not the frame's) and only gets the title.
    if not ns.Usable(f.NineSlice) then return end
    for _, key in ipairs(FRAME_ART) do style:Dim(f[key], 1) end
    -- Inside the window, at its own level: under its pages, title and
    -- buttons (SetFrameLevelsFromBaseLevel puts them 100 to 510 above),
    -- so it shows only in the title strip and the margin around the
    -- pages; shown and hidden with the window (a frame of Fathom's, so
    -- showing it never touches the game's).
    local bd = style:Backdrop(f, f, 0, "bg", "line2")
    if bd then bd:Show() end
end

---------------------------------------------------------------------------
-- The tabs (modern windows)
---------------------------------------------------------------------------

local function tab(style, b, sys)
    if not ns.Plain(b) then return end
    for _, art in ipairs(TAB_ART) do style:Dim(b[art[1]], art[2]) end
    local picked = b.isSelected and true or false
    -- A child of the tab system, under the tab; shown while the tab is.
    local bd = style:Backdrop(b, sys, TAB_INSET, picked and "surface2" or "surface", "line2")
    if bd then Kit.SetBorder(bd.edge, picked and "accent" or "line2") end
end

local function tabs(style, f)
    local sys = f.TabSystem
    if not ns.Plain(sys) or type(sys.tabs) ~= "table" then return end
    for _, b in ipairs(sys.tabs) do tab(style, b, sys) end
end

-- After the game picks a tab or shows or hides one.
local function tabsChanged(sys)
    local f = window()
    if f and f.TabSystem == sys then tabs(skin.style, f) end
end

---------------------------------------------------------------------------
-- The skin
---------------------------------------------------------------------------

local function restyle()
    local f, name, modern = window()
    if not f then return end
    chrome(skin.style, f, name)
    if modern then tabs(skin.style, f) end
end
ns.RestyleTalents = restyle

skin = Skins.Register({
    id = "talents",
    tab = L["Talents"],
    label = L["Talent window in your theme"],
    tip = L["The talent window's frame, title and tabs take your theme's colours and fonts. Untick it for the game's look, with no reload."],
    notes = {
        L["Only the window's frame, title and tabs change. The talent tree, its buttons, your loadouts and the Apply and Undo buttons are always the game's own, so changing talents works exactly as before."],
        L["Where the spellbook shares the talent window, its frame and tabs follow this setting too."],
    },
    -- Load on demand: the window's addon on live and WoW Forever, on 10.x
    -- clients and on classic-style ones.
    addon = { "Blizzard_PlayerSpells", "Blizzard_ClassTalentUI", "Blizzard_TalentUI" },
    IsLoaded = function() return window() ~= nil end,
    Apply = function(self)
        local f, _, modern = window()
        if modern and type(f.TabSystem) == "table" then
            Skins.Hook(self, f.TabSystem, "SetTabVisuallySelected", tabsChanged)
            Skins.Hook(self, f.TabSystem, "SetTabShown", tabsChanged)
        end
        restyle()
    end,
})
