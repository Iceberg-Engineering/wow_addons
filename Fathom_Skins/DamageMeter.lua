-- Fathom_Skins: the game's damage meter (roadmap 5.5). Its windows, bars,
-- fonts and header in Fathom's look, restyled in place like the other
-- skins: the meter stays the game's own, so it keeps counting in combat
-- and Edit Mode keeps placing and sizing it.
--
-- The game's frames (Blizzard_DamageMeter, from the forever client's own
-- copy of the interface, 2026-11-25; its TOC loads every file on WoW
-- Forever, and the one Camelot file, Camelot/DamageMeterEntryOverrides.lua,
-- only turns off the elite and rare marks in names):
--   DamageMeter (DamageMeterTemplate, an Edit Mode system under UIParent):
--     windowDataList, up to three { sessionWindow = ... } entries. Its
--     SetupSessionWindow(index, windowData) makes a session window the
--     first time (CreateFrame, DamageMeterSessionWindowTemplate, named
--     DamageMeterSessionWindow1 to 3) and sets it up each time it is shown.
--   A session window: Header (a texture, atlas ui-damagemeters-header-
--     bar, 32 high), SessionTimer, DamageMeterTypeDropdown.TypeName and
--     SessionDropdown.SessionName (GameFontNormalMed1), the minimize and
--     settings buttons, and MinimizeContainer (hidden while minimized):
--     Background (atlas damagemeters-background, whose alpha the game sets
--     from Edit Mode's background opacity), NotActive, ScrollBox (a
--     WowScrollBoxList of pooled DamageMeterSourceEntryTemplate bars),
--     LocalPlayerEntry (one more bar, for you when you are scrolled out of
--     view), ScrollBar, ResizeButton and SourceWindow.
--   The source window (the breakdown that opens on a click on a bar):
--     Background (atlas common-dropdown-bg, with a shadow margin: the
--     game insets the scroll box 20, 15, 22 and 17 px from it), its own ScrollBox of pooled
--     DamageMeterSpellEntryTemplate bars, ScrollBar, ResizeButton and
--     CloseButton.
--   A bar (DamageMeterEntryTemplate, a Button): Icon (a frame, with the
--     class or spell texture Icon.Icon) and StatusBar, whose fill is the
--     atlas UI-HUD-CoolDownManager-Bar, with Background and BackgroundEdge
--     (BackgroundRegions), Name and Value (NumberFontNormal). The game
--     colours the fill through its texture's vertex colour (class colours,
--     or Edit Mode's ally and enemy colours), sets the two regions' alpha
--     to 1 in UpdateBackground (from SetStyle and SetBackgroundAlpha), and
--     sets the text scale on Name and Value.
--
-- What changes, with Fathom's look: the header strip and the window's
-- background are flat theme colours (surface and bg) in place, with a
-- 1 px line round the header, and the header's texts take the theme's
-- faces and colours; the breakdown window's art fades behind a flat bg
-- panel of Fathom's at the scroll box's insets, with a line round it; each bar's fill is flat (keeping the game's colour: class
-- colours stay), its shadow art fades and a flat track of the theme sits
-- under it, its name and amount take the theme's faces at the game's size
-- (Edit Mode's text size still applies), and a line of the theme goes
-- round its icon.
-- What never changes: where the windows are and how big (Edit Mode, and
-- the game's own move and resize of extra windows), their opacity (the
-- game's own alpha on the background still applies to the flat colour),
-- the bar colours, the icons, every text's words and numbers, the
-- dropdowns, minimize, resize and close buttons and the scroll bars, the
-- bars' clicks (the breakdown, the death recap), and when the meter shows.
--
-- Secret values. In combat the amounts, names and bar values may be
-- secret. The skin never reads a text, a value or a colour: it only sets
-- fonts, the fill's file, alphas and textures of its own, and reads the
-- fill's and the art's atlas or file (checked with ns.readable) to give
-- them back.
--
-- Hooks, taint and cost. Restyled once out of combat when the skin is
-- switched on, when Blizzard_DamageMeter loads, and on theme and profile
-- changes. After that, secure post-hooks on instance methods (the mixins
-- are copied onto each frame, and the game calls them as self:Method(),
-- so a hook on the frame runs):
--   DamageMeter:SetupSessionWindow, to style a window the game makes or
--     shows again later (a second or third window);
--   each window's ScrollBox:Update and its source window's ScrollBox:
--     Update (ScrollBoxListMixin:Update: every path that acquires pooled
--     bars runs through it, and their initialisers run inside it), to
--     style bars the pool hands out for the first time; bars already
--     styled are skipped, so a scroll or an update costs one table look-up
--     per bar shown;
--   each bar's UpdateBackground, which gives the shadow art its alpha back
--     (on SetStyle, when a pooled bar is set up again or Edit Mode's style
--     changes): the hook fades it again.
-- The hooks call only widget methods (SetFont, GetFont, SetAlpha,
-- SetTexture, CreateTexture on the bars, which are plain Buttons) and
-- read parentKeys; nothing writes a field on any of the game's frames
-- (what Fathom knows is kept in its own weak tables), no script is
-- hooked, there is no OnUpdate and no event of its own. Nothing in the
-- meter is protected, so its bars may be styled in combat.
--
-- Hidden is not offered: the game has its own off switch (Options) and
-- Edit Mode's visibility setting (always, in combat, in a group, hidden).

local _, ns = ...
local L = ns.L
local Skins = ns.Skins

local skin

-- [bar] = true once styled (weak keys: the pools' frames). Emptied at
-- every full restyle (a theme change) and when the skin goes off.
local styled = setmetatable({}, { __mode = "k" })

-- The breakdown's panel: the insets (left, top, right, bottom) at which
-- the game puts its scroll box inside common-dropdown-bg's shadow margin
-- (DamageMeterSourceWindow.lua, InitializeScrollBox: 20, -15 and -22, 17).
local SOURCE_INSETS = { 20, 15, 22, 17 }

-- The flat track under a bar's fill: its alpha.
local TRACK_ALPHA = 0.8

local function frame(f)
    if type(f) == "table" and type(f.GetObjectType) == "function" then return f end
end

-- A part of a game frame by its parentKeys, or nil where it (or a part on
-- the way) isn't there.
local function part(t, key, ...)
    if type(t) ~= "table" then return nil end
    local v = t[key]
    if select("#", ...) == 0 then return v end
    return part(v, ...)
end

local function meter()
    local m = frame(_G.DamageMeter)
    if m and type(m.windowDataList) == "table" then return m end
end

-- fn(window) for each session window the game has made.
local function eachWindow(fn)
    local m = meter()
    if not m then return end
    for _, data in pairs(m.windowDataList) do
        local w = type(data) == "table" and frame(data.sessionWindow)
        if w and ns.Usable(w) then fn(w) end
    end
end

---------------------------------------------------------------------------
-- Bars
---------------------------------------------------------------------------

-- The bar's shadow art, faded (the game sets it back to 1 in
-- UpdateBackground).
local function fadeArt(style, e)
    local bar = e.StatusBar
    if type(bar) ~= "table" then return end
    style:Dim(bar.Background, 1)
    style:Dim(bar.BackgroundEdge, 1)
end

local function afterBackground(e)
    if styled[e] then fadeArt(skin.style, e) end
end

local function styleBar(style, e)
    if styled[e] or not ns.Plain(e) then return end
    local bar = frame(e.StatusBar)
    if not bar or not ns.Plain(bar) then return end
    style:Font(bar.Name, "body")
    style:Font(bar.Value, "bodyBold")
    style:BarFill(bar)
    fadeArt(style, e)
    if not style:Fill(bar, "surface", "BACKGROUND", 0, 0, TRACK_ALPHA) then return end
    local icon = frame(e.Icon)
    if icon and ns.Plain(icon) then style:Edges(icon, icon, "line2") end
    Skins.Hook(skin, e, "UpdateBackground", afterBackground)
    styled[e] = true
end

-- Every bar a scroll box has made (shown or in its pool), walked as
-- varargs (no table).
local function bars(style, ...)
    for i = 1, select("#", ...) do
        local e = select(i, ...)
        if type(e) == "table" and type(e.StatusBar) == "table" then styleBar(style, e) end
    end
end

local function boxBars(style, box)
    local target = frame(part(box, "ScrollTarget"))
    if target and ns.Plain(target) then bars(style, target:GetChildren()) end
end

-- After a scroll box acquired and initialised its bars.
local function boxUpdated(box)
    boxBars(skin.style, box)
end

---------------------------------------------------------------------------
-- Windows
---------------------------------------------------------------------------

local function styleWindow(style, w)
    if not ns.Plain(w) then return end
    -- The header strip, in place.
    local header = w.Header
    style:Flat(header, "surface")
    if frame(header) then style:Edges(w, header, "line") end
    style:Font(w.SessionTimer, "bodyBold")
    style:TextColour(w.SessionTimer, "muted")
    local typeName = part(w, "DamageMeterTypeDropdown", "TypeName")
    style:Font(typeName, "head")
    style:TextColour(typeName, "text")
    local session = part(w, "SessionDropdown", "SessionName")
    style:Font(session, "bodyBold")
    style:TextColour(session, "text")

    local box = w.MinimizeContainer
    if frame(box) and ns.Plain(box) then
        style:Flat(box.Background, "bg")
        style:Font(box.NotActive, "body")
        style:TextColour(box.NotActive, "muted")
        if frame(box.LocalPlayerEntry) then styleBar(style, box.LocalPlayerEntry) end
        local list = frame(box.ScrollBox)
        if list then
            Skins.Hook(skin, list, "Update", boxUpdated)
            boxBars(style, list)
        end
        local source = frame(box.SourceWindow)
        if source and ns.Plain(source) then
            -- The game's art has a shadow margin built in; the panel of
            -- Fathom's hugs the bars instead, at the scroll box's insets.
            style:Dim(source.Background, 1)
            local panel = style:Fill(source, "bg", "BACKGROUND", SOURCE_INSETS)
            if panel then style:Edges(source, panel, "line2") end
            local sourceList = frame(source.ScrollBox)
            if sourceList then
                Skins.Hook(skin, sourceList, "Update", boxUpdated)
                boxBars(style, sourceList)
            end
        end
    end
end

-- After the game made or set up a session window (a second or third one
-- shown from the meter's settings).
local function windowSetUp()
    eachWindow(function(w) styleWindow(skin.style, w) end)
end

---------------------------------------------------------------------------
-- The skin
---------------------------------------------------------------------------

-- Each window in a protected call of its own, so a part the lookups don't
-- foresee still leaves the others styled.
local function restyle()
    local style = skin.style
    wipe(styled)
    eachWindow(function(w) ns.safe(styleWindow, style, w) end)
end

skin = Skins.Register({
    id = "damagemeter",
    tab = L["Damage meter"],
    label = L["Damage meter in your theme"],
    tip = L["The game's damage meter takes your theme's colours and fonts: its windows, header, bars and the breakdown that opens when you click a bar. Untick it for the game's look, with no reload."],
    notes = {
        L["The bars keep the game's colours, by class or as set in Edit Mode, and every number is the game's own, so the meter works in combat exactly as before."],
        L["Where the meter sits, its size, bar height, text size, opacity and when it shows are set in the game's Edit Mode (Damage Meter). To switch the meter itself off, use the game's own option."],
    },
    addon = "Blizzard_DamageMeter",
    IsLoaded = function() return meter() ~= nil end,
    Apply = function(self)
        local m = meter()
        if m then Skins.Hook(self, m, "SetupSessionWindow", windowSetUp) end
        restyle()
    end,
    Restore = function()
        wipe(styled)
    end,
})
