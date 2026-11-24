-- Fathom_Skins: the loot skin (roadmap 4.10). The loot window and the
-- group loot roll frames (need, greed, transmog and pass), and the bonus
-- roll prompt that shares their container.
--
-- The game's frames, found by name (Blizzard_UIPanels_Game, loaded with
-- the game's interface on live and on WoW Forever):
--   LootFrame (LootFrame.xml: a ScrollingFlatPanelTemplate, which is a
--     DefaultPanelFlatTemplate: NineSlice, the flat Bg frame,
--     TitleContainer.TitleText, ClosePanelButton, a ScrollBox of pooled
--     loot elements and its ScrollBar). Each loot element
--     (LootFrameItemElementTemplate or LootFrameMoneyElementTemplate) has
--     NameFrame (the card art, tinted in the item's quality colour),
--     BorderFrame (its stroke), Text (the item's name, tinted the same),
--     QualityStripe and QualityText (items only) and Item, the item button
--     whose click loots the slot;
--   GroupLootFrame1 to GroupLootFrame4 (GroupLootFrame.xml: Background,
--     Border, Name, IconFrame, the roll buttons and a Timer bar);
--   BonusRollFrame (its Background, PromptFrame with InfoFrame.Label,
--     InfoFrame.Cost and a Timer, RollingFrame's labels and
--     CurrentCountFrame.Text).
--
-- What changes: the loot window's NineSlice and Bg fade out and a backdrop
-- of Fathom's takes their place; its title takes the heading face and the
-- accent colour. Each loot element's card art (NameFrame, BorderFrame)
-- fades out and it gets a card drawn by the style kit on the element
-- itself: a flat surface Fill (BACKGROUND, sublevel -8, under the
-- element's own art and text) and 1 px Edges in the item's quality colour
-- (uncommon and better; line2 otherwise, and whenever the quality can't
-- be read); its name and quality label take the body face and keep the
-- game's quality tints. Each roll frame's toast art (Background, Border)
-- fades out and it gets the same card, inset clear of its timer strip
-- (the game puts the Timer one frame level under the roll frame, so any
-- region of the frame drawn over the strip would hide it), its item name
-- the body face and its timer a flat accent fill. The bonus roll prompt
-- gets the same card above its timer, faces and timer.
--
-- What never changes, by design: the item buttons (Item on a loot element,
-- IconFrame on a roll frame) and the need, greed, transmog, pass and bonus
-- roll buttons. Their clicks call LootSlot, RollOnLoot and the spell
-- confirmation prompt; nothing of theirs is read, styled, hooked or
-- anchored to. Also left alone: where the frames are and how big (Edit
-- Mode and the alert container own that), the quality stripe and the
-- hover and pushed highlights, the need roll animation, the scroll bar,
-- the close button, empty slots, and the loot history.
--
-- Taint and hooks. The frames are restyled once out of combat when the
-- skin is switched on (and on theme and profile changes). After that, two
-- secure post-hooks, both checked in the live source to be called
-- through the hooked reference at call time:
--   LootFrame.ScrollBox's own Update. Every path that acquires and
--     initialises loot elements (SetDataProvider, scrolling, a resize)
--     calls self:Update() on the scroll box, a method the mixin copied onto
--     the frame, and runs the elements' initialisers inside it; the hook
--     runs after them and restyles the elements shown whose data changed
--     (it runs on every smooth-scroll step).
--   GroupLootContainer_AddFrame, a global the game calls by name to show a
--     roll frame (GroupLootContainer_OpenNewFrame). It ends with
--     frame:Show(), so the game's OnShow (which sets the item and its
--     quality) has run when the hook does, and the roll frame's card takes
--     that roll's quality edge. The OnShow scripts are not hooked: the XML captures
--     GroupLootFrame_OnShow, so a hook on the global would never run, and
--     no script is hooked on any game frame.
-- The hooks read parentKeys and fields only, call widget methods that
-- aren't protected on regions and frames that aren't explicitly
-- protected, and three read-only lookups: an element's GetElementData
-- accessor (a closure the scroll view gives each element, which returns
-- its data table), GetLootRollItemInfo for a roll's quality and
-- C_Item.GetItemQualityColor. A quality is used only after ns.readable
-- says it isn't secret. The cards are regions of the game's frames, so
-- they show, hide, fade and slide with them, and a pooled element reused
-- for another slot keeps its one card. Nothing is added inside a
-- protected frame in combat; it waits for the end of combat.

local _, ns = ...
local L = ns.L
local Skins = ns.Skins

local ROLLS = { "GroupLootFrame1", "GroupLootFrame2", "GroupLootFrame3", "GroupLootFrame4" }
local BONUS = "BonusRollFrame"

-- Card insets (left, top, right, bottom) that keep the timer strips
-- clear: a roll frame's Timer is 8 px high, 2 px above its bottom edge;
-- the bonus prompt's is 9 px high, 6 px above it, with a black backing
-- the same size.
local ROLL_CARD = { 0, 0, 0, 11 }
local BONUS_CARD = { 0, 0, 0, 16 }

-- Quality colours where the client has no C_Item.GetItemQualityColor.
local QUALITY = {
    [2] = { 0.12, 1, 0 }, [3] = { 0, 0.44, 0.87 }, [4] = { 0.64, 0.21, 0.93 },
    [5] = { 1, 0.5, 0 }, [6] = { 0.9, 0.8, 0.5 }, [7] = { 0, 0.8, 1 }, [8] = { 0, 0.8, 1 },
}

local function frame(name)
    local f = _G[name]
    if type(f) == "table" and type(f.GetObjectType) == "function" then return f end
end

local skin

-- [element] = the data it was last styled for (weak keys: the pool's
-- frames). Emptied at every full restyle (a theme change).
local styled = setmetatable({}, { __mode = "k" })

---------------------------------------------------------------------------
-- Cards and quality edges
---------------------------------------------------------------------------

-- A quality that can be used: a plain number. A secret one (or none)
-- gives nil, and the card keeps the neutral edge.
local function plainQuality(q)
    if not ns.readable(q) or type(q) ~= "number" then return nil end
    return q
end

-- The edge colour for a plain quality: uncommon and better only.
local function qualityColour(q)
    if not q or q < 2 then return nil end
    if C_Item and C_Item.GetItemQualityColor then
        local r, g, b = C_Item.GetItemQualityColor(q)
        if r and ns.readable(r) and ns.readable(g) and ns.readable(b) then return r, g, b end
    end
    local c = QUALITY[q]
    if c then return c[1], c[2], c[3] end
end

-- A card on the game frame f: a surface Fill (inset, or all of f) and
-- Edges round it, in the quality's colour or line2. False while it has
-- to wait (a protected frame in combat).
local function card(style, f, inset, quality)
    local fill = style:Fill(f, "surface", "BACKGROUND", inset)
    if not fill then return false end
    local r, g, b = qualityColour(quality)
    if r then style:Edges(f, fill, r, g, b) else style:Edges(f, fill, "line2") end
    return true
end

---------------------------------------------------------------------------
-- The loot window
---------------------------------------------------------------------------

-- A part of a game frame by its parentKey, or nil where the frame (or
-- the part on its way) isn't there: a game type or patch without one
-- part must not stop the rest being styled (R4-S5). The kit's calls skip
-- a nil.
local function part(t, key, ...)
    if type(t) ~= "table" then return nil end
    local v = t[key]
    if select("#", ...) == 0 then return v end
    return part(v, ...)
end

-- The window's own chrome: done at apply (it never changes).
local function window(style, f)
    if not ns.Plain(f) then return end
    -- GameFontNormal is shared by the whole interface: on the string.
    local title = part(f, "TitleContainer", "TitleText")
    style:Font(title, "head")
    style:TextColour(title, "accent")
    style:Dim(f.NineSlice, 1)
    style:Dim(f.Bg, 1)
    -- Inside the window at its own level: under the title, the close
    -- button and the scroll box, so it shows round the elements; it
    -- fades in and out with the window's open and close animations.
    local bd = style:Backdrop(f, f, 0, "bg", "line2")
    if bd then bd:Show() end
end

-- One loot element (pooled). An empty slot's element
-- (LootFrameBaseElementTemplate) has no art and is left alone.
local function element(style, e)
    if not e.NameFrame then return end
    -- A released element has no accessor (the view takes it away).
    local get = e.GetElementData
    if type(get) ~= "function" then return end
    local data = get(e)
    if styled[e] == data then return end
    style:Dim(e.NameFrame, 1)
    style:Dim(e.BorderFrame, 1)
    style:Font(e.Text, "body")
    style:Font(e.QualityText, "body")
    if card(style, e, nil, type(data) == "table" and plainQuality(data.quality) or nil) then
        styled[e] = data
    end
end

-- Every element the scroll box shows, walked as varargs (no table).
local function elements(style, ...)
    for i = 1, select("#", ...) do element(style, (select(i, ...))) end
end

local function lootElements(style, f)
    local box = f.ScrollBox
    if not ns.Plain(box) or not ns.Plain(box.ScrollTarget) then return end
    elements(style, box.ScrollTarget:GetChildren())
end

-- After the scroll box has acquired and initialised its elements.
local function boxUpdated(box)
    local f = frame("LootFrame")
    if f and f.ScrollBox == box then lootElements(skin.style, f) end
end

---------------------------------------------------------------------------
-- The roll frames and the bonus roll prompt
---------------------------------------------------------------------------

-- A roll's quality: GetLootRollItemInfo's fourth return, when readable.
local function rollQuality(f)
    local id = f.rollID
    local info = _G.GetLootRollItemInfo
    if not ns.readable(id) or type(info) ~= "function" then return nil end
    local _, _, _, quality = info(id)
    return plainQuality(quality)
end

local function roll(style, f)
    if not ns.Plain(f) then return end
    style:Dim(f.Background, 1)
    style:Dim(f.Border, 1)
    style:Font(f.Name, "body")
    style:Bar(f.Timer, "accent")
    card(style, f, ROLL_CARD, f:IsShown() and rollQuality(f) or nil)
end

local function bonus(style, f)
    if not ns.Plain(f) then return end
    style:Dim(f.Background, 1)
    style:Font(part(f, "PromptFrame", "InfoFrame", "Label"), "head")
    style:Font(part(f, "PromptFrame", "InfoFrame", "Cost"), "body")
    style:Bar(part(f, "PromptFrame", "Timer"), "accent")
    style:Font(part(f, "RollingFrame", "Label"), "head")
    style:Font(part(f, "RollingFrame", "LootSpinnerFinalText"), "head")
    style:Font(part(f, "CurrentCountFrame", "Text"), "body")
    card(style, f, BONUS_CARD)
end

-- After the game shows a roll frame (for its roll's quality). The bonus
-- roll prompt it also shows needs nothing more: its card, faces and timer
-- were set at apply and don't change.
local function rollAdded(_, f)
    for _, name in ipairs(ROLLS) do
        if f == frame(name) then return roll(skin.style, f) end
    end
end

---------------------------------------------------------------------------
-- The skin
---------------------------------------------------------------------------

-- Each frame in a protected call of its own, so an error in one (a part
-- the lookups don't foresee) still leaves the others styled, and goes to
-- the error handler.
local function restyle()
    local style = skin.style
    wipe(styled)
    local f = frame("LootFrame")
    if f then
        ns.safe(window, style, f)
        ns.safe(lootElements, style, f)
    end
    for _, name in ipairs(ROLLS) do
        local r = frame(name)
        if r then ns.safe(roll, style, r) end
    end
    local b = frame(BONUS)
    if b then ns.safe(bonus, style, b) end
end
ns.RestyleLoot = restyle

skin = Skins.Register({
    id = "loot",
    tab = L["Loot"],
    label = L["Loot window and rolls in your theme"],
    tip = L["The loot window, the need and greed roll frames and the bonus roll prompt take your theme's colours and fonts. Untick it for the game's look, with no reload."],
    notes = {
        L["Each item gets a card with an edge in its quality colour, for uncommon items and better."],
        L["Only the frames, cards, names and timers change. The item icons and the need, greed, transmog and pass buttons are always the game's own, so looting and rolling work exactly as before."],
    },
    -- Loaded with the game's interface; waited for in case it comes later.
    addon = "Blizzard_UIPanels_Game",
    IsLoaded = function() return frame("LootFrame") ~= nil or frame(ROLLS[1]) ~= nil end,
    Apply = function(self)
        local f = frame("LootFrame")
        if f then Skins.Hook(self, f.ScrollBox, "Update", boxUpdated) end
        Skins.HookGlobal(self, "GroupLootContainer_AddFrame", rollAdded)
        restyle()
    end,
})
