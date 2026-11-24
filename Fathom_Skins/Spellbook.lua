-- Fathom_Skins: the spellbook skin (roadmap 4.9). Inside the spellbook
-- page only.
--
-- The game's spellbook, found by name: PlayerSpellsFrame.SpellBookFrame
-- (Blizzard_PlayerSpells, load on demand, on live and on WoW Forever,
-- where Forever's game type opens it from its own micro button and sizes
-- the window per page). The window around it (PlayerSpellsFrame: its
-- frame art, title and the Specialization, Talents and Spellbook tabs) is
-- shared with the talent window and belongs to the talent skin (4.8);
-- this skin never touches it. On classic game types the spellbook is the
-- old SpellBookFrame, which this skin doesn't style (it waits, and does
-- nothing).
--
-- What changes: the book's own art (the header strip, the two pages or
-- the halved page, the ribbon and the page corner) fades out, and a
-- backdrop of Fathom's in the theme's surface colour takes its place, with
-- a strip in surface2 behind the header; section headings take the
-- heading face and the accent colour, their backplate and divider faded;
-- spell names, subtexts and "available at level" lines take the theme's
-- body face and its text and muted colours (the game's dark ink is made
-- for parchment); the page number takes the body face; the category tabs
-- lose the game's tab art (text tabs, or the square icon tabs on WoW
-- Forever) and get a backdrop each, the picked one in surface2 with an
-- accent border.
--
-- What never changes, by design: the spell buttons (each spell's Button:
-- its icon, border, cooldown, glyph and click-binding art, autocast and
-- flyout arrow) and everything on them. Casting from the book, dragging a
-- spell to a bar and click bindings run from those buttons, so nothing of
-- Fathom's is read from, written to, hooked on or anchored to them, or to
-- the spell frames that hold them. Also left alone: the spell frames' own
-- hover backplate (the game sets its alpha on hover), the search box, the
-- settings menu, the help button, the assisted combat button, the paging
-- arrows, the tab labels' fonts and colours (the game gives a tab a new
-- font object each time a tab is picked), and the unlearned spells' alpha.
--
-- Fonts: the book's strings follow font objects the whole interface
-- shares (SystemFont_Huge2, SystemFont_Large, SystemFont_Med1,
-- SystemFont_Med3), so the face goes on each string, never on the object,
-- and the object comes back on restore.
--
-- Taint and hooks: the book is restyled once out of combat when the skin
-- is switched on or its addon loads (and on theme and profile changes).
-- After that, three secure post-hooks, each on a frame of the book's own
-- (the mixins' functions are copied onto them, and the game's paged frame
-- keeps closures of the mixins' Init functions, so hooking a mixin would
-- miss everything):
--   PagedSpellsFrame:ApplyLayout(layoutFrames, viewFrame), which the game
--     calls for each page view after it has taken the headings and spell
--     frames from its pools and before it fills them in, so their strings
--     are in the theme's face when the game measures them;
--   CategoryTabSystem:SetTabVisuallySelected and SetTabShown, which follow
--     a picked, shown, hidden or re-made category tab (Forever makes the
--     tabs again on every spell change, then picks one).
-- The hooks run after the game's code, read fields only, call nothing of
-- the game's, write no field and only call SetFont, SetTextColor and
-- SetAlpha on strings and textures, and show, hide and recolour frames of
-- Fathom's. The backdrops inside the book are made at apply, out of
-- combat: nothing in Blizzard_PlayerSpells is secure (a spell's button is
-- a plain FlyoutButtonTemplate button), but once a flyout has been opened
-- from the book, the shared SpellFlyout (a SecureFrameTemplate frame) stays
-- parented under that spell's button, and the spell frame, the page and
-- the window are implicitly protected from then on. A tab's backdrop may
-- be made from a hook in combat: the tab system never holds a protected
-- frame.

local _, ns = ...
local L = ns.L
local Skins = ns.Skins
local host = ns.host
local Kit = host:Kit()

-- The book's art, with the alpha each has in the template (what restore
-- gives back). The game only shows and hides it (minimised or not), never
-- fades it, so the fade lasts.
local BOOK_ART = { "TopBar", "BookBGLeft", "BookBGRight", "BookBGHalved", "Bookmark", "BookCornerFlipbook" }
-- A section heading's art: its backplate is at 0.65 in the template.
local HEADER_ART = { { "Backplate", 0.65 }, { "Border", 1 } }
-- A spell's strings (in its TextContainer), the theme role and colour.
local SPELL_TEXT = { { "Name", "body", "text" }, { "SubName", "body", "muted" }, { "RequiredLevel", "body", "muted" } }
-- A category tab's art (TabSystemButtonArtTemplate; the Square pieces are
-- the icon tabs'): the game shows and hides it, never fades it. The
-- highlights are at 0.4 in the template.
local TAB_ART = {
    { "Left", 1 }, { "Middle", 1 }, { "Right", 1 },
    { "LeftActive", 1 }, { "MiddleActive", 1 }, { "RightActive", 1 },
    { "SquareBackground", 1 }, { "SquareBackgroundActive", 1 }, { "SquareBackgroundActiveGlow", 1 },
    { "LeftHighlight", 0.4 }, { "MiddleHighlight", 0.4 }, { "RightHighlight", 0.4 },
}
-- A tab's backdrop sits 3 px inside the tab's art box.
local TAB_INSET = -3

-- The game's spellbook page, if its addon has loaded.
local function book()
    local f = _G.PlayerSpellsFrame
    if type(f) ~= "table" or type(f.GetObjectType) ~= "function" then return end
    local b = f.SpellBookFrame
    if type(b) == "table" and type(b.GetObjectType) == "function" then return b end
end

local skin

---------------------------------------------------------------------------
-- Headings and spells
---------------------------------------------------------------------------

-- One frame the paged frame laid out: a spell (SpellBookItemTemplate, or
-- the outfit items built on it) or a heading (SpellBookHeaderTemplate).
-- Spacers and anything else are left alone. A spell's Button is never
-- looked at.
local function element(style, f)
    if not ns.Plain(f) then return end
    local tc = f.TextContainer
    if type(tc) == "table" then
        for _, s in ipairs(SPELL_TEXT) do
            local fs = tc[s[1]]
            if fs then
                style:Font(fs, s[2])
                style:TextColour(fs, s[3])
            end
        end
    elseif f.Text and f.Backplate then
        for _, art in ipairs(HEADER_ART) do style:Dim(f[art[1]], art[2]) end
        style:Font(f.Text, "head")
        style:TextColour(f.Text, "accent")
    end
end

-- Every frame in a view (as varargs: no table per update).
local function elements(style, f, ...)
    if f == nil then return end
    element(style, f)
    return elements(style, ...)
end

-- After the game's ApplyLayout: the frames it is about to fill in.
local function laidOut(_, layoutFrames)
    if type(layoutFrames) ~= "table" then return end
    for _, f in ipairs(layoutFrames) do element(skin.style, f) end
end

---------------------------------------------------------------------------
-- Category tabs
---------------------------------------------------------------------------

local function tab(style, b, sys)
    -- A tab of the game's (Fathom's own backdrops are children here too).
    if not ns.Plain(b) or (b.Left == nil and b.SquareBackground == nil) then return end
    for _, art in ipairs(TAB_ART) do style:Dim(b[art[1]], art[2]) end
    local picked = b.isSelected and true or false
    -- A child of the tab system, under the tab; shown while the tab is
    -- (a tab the game released to its pool is hidden, and so is its
    -- backdrop).
    local bd = style:Backdrop(b, sys, TAB_INSET, picked and "surface2" or "surface", "line2")
    if bd then Kit.SetBorder(bd.edge, picked and "accent" or "line2") end
end

-- Every tab button the tab system holds, in use or not.
local function eachTab(style, sys, b, ...)
    if b == nil then return end
    tab(style, b, sys)
    return eachTab(style, sys, ...)
end

local function tabs(style, sys)
    if not ns.Plain(sys) then return end
    eachTab(style, sys, sys:GetChildren())
end

-- After the game picks a tab (or makes them again and picks one).
local function tabsChanged(sys)
    tabs(skin.style, sys)
end

-- After the game shows or hides one tab: that tab.
local function tabShown(sys, tabID)
    local list = sys.tabs
    local b = type(list) == "table" and list[tabID] or nil
    if b and ns.Plain(sys) then tab(skin.style, b, sys) end
end

---------------------------------------------------------------------------
-- The skin
---------------------------------------------------------------------------

local function restyle()
    local b = book()
    if not b or not ns.Plain(b) then return end
    local style = skin.style
    for _, key in ipairs(BOOK_ART) do style:Dim(b[key], 1) end
    -- Inside the book, at its own level: under its tabs, pages and
    -- buttons, and shown and hidden with it.
    local bd = style:Backdrop(b, b, 0, "surface", "line2")
    if bd then
        bd:Show()
        -- The header strip: a texture of the backdrop's own (so it draws
        -- over the fill, never in an undefined order with another frame),
        -- anchored to TopBar, which the game sizes when the book is
        -- minimised or maximised. Made once; recoloured with the theme.
        local strip = bd.strip
        if not strip and ns.Usable(b.TopBar) then
            strip = bd:CreateTexture(nil, "BACKGROUND", nil, 1)
            strip:SetPoint("TOPLEFT", b.TopBar, "TOPLEFT")
            strip:SetPoint("BOTTOMRIGHT", b.TopBar, "BOTTOMRIGHT")
            bd.strip = strip
        end
        if strip then strip:SetColorTexture(host:Color("surface2")) end
    end
    tabs(style, b.CategoryTabSystem)
    local paged = b.PagedSpellsFrame
    if ns.Plain(paged) then
        if type(paged.ViewFrames) == "table" then
            for _, view in ipairs(paged.ViewFrames) do
                if ns.Plain(view) then elements(style, view:GetChildren()) end
            end
        end
        local pc = paged.PagingControls
        if type(pc) == "table" and pc.PageText then
            style:Font(pc.PageText, "body")
            style:TextColour(pc.PageText, "text")
        end
    end
end
ns.RestyleSpellbook = restyle

skin = Skins.Register({
    id = "spellbook",
    tab = L["Spellbook"],
    label = L["Spellbook in your theme"],
    tip = L["The spellbook's pages, headings, spell names and category tabs take your theme's colours and fonts. Untick it for the game's look, with no reload."],
    notes = {
        L["Only the inside of the spellbook changes. The spell buttons are always the game's own, so casting from the book, dragging spells to your bars and click bindings work exactly as before."],
        L["The window around the spellbook follows the Talents skin: its frame, its title and its tabs, where the game shows them."],
    },
    addon = "Blizzard_PlayerSpells",
    IsLoaded = function() return book() ~= nil end,
    Apply = function(self)
        local b = book()
        local paged = b.PagedSpellsFrame
        if type(paged) == "table" then Skins.Hook(self, paged, "ApplyLayout", laidOut) end
        local sys = b.CategoryTabSystem
        if type(sys) == "table" then
            Skins.Hook(self, sys, "SetTabVisuallySelected", tabsChanged)
            Skins.Hook(self, sys, "SetTabShown", tabShown)
        end
        restyle()
    end,
})
