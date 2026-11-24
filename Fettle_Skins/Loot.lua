-- Fettle_Skins: the loot skin (roadmap 4.10). The loot window and the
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
-- of Fettle's takes their place; its title takes the heading face and the
-- accent colour. Each loot element's card art (NameFrame, BorderFrame)
-- fades out and it gets a card of Fettle's in surface, with a 1 px edge in
-- the item's quality colour (uncommon and better; line2 otherwise, and
-- whenever the quality can't be read); its name and quality label take the
-- body face and keep the game's quality colours. Each roll frame's
-- toast art (Background, Border) fades out, it gets a card with the same
-- quality edge, its item name takes the body face and its timer a flat
-- accent fill. The bonus roll prompt gets the same card, faces and timer.
--
-- What never changes, by design: the item buttons (Item on a loot element,
-- IconFrame on a roll frame) and the need, greed, transmog, pass and bonus
-- roll buttons. Their clicks call LootSlot, RollOnLoot and the spell
-- confirmation prompt; nothing of theirs is read, styled, hooked or
-- anchored to. Also left alone: where the frames are and how big (Edit
-- Mode and the alert container own that), the quality stripe and the
-- hover and pushed highlights, the need roll animation, the scroll bar,
-- the close button, and the loot history.
--
-- Taint and hooks. The frames are restyled once out of combat when the
-- skin is switched on (and on theme and profile changes). After that, two
-- secure post-hooks, both checked in the live source to be called
-- through the hooked reference at call time:
--   LootFrame.ScrollBox's own Update. Every path that acquires and
--     initialises loot elements (SetDataProvider, scrolling, a resize)
--     calls self:Update() on the scroll box, a method the mixin copied onto
--     the frame, and runs the elements' initialisers inside it; the hook
--     runs after them and restyles the elements shown.
--   GroupLootContainer_AddFrame, a global the game calls by name to show a
--     roll frame or the bonus roll prompt (GroupLootContainer_OpenNewFrame,
--     BonusRollFrame_StartBonusRoll). It ends with frame:Show(), so the
--     game's OnShow (which sets the item, its quality and the timer's
--     frame level) has run when the hook does. The OnShow scripts are not
--     hooked: the XML captures GroupLootFrame_OnShow, so a hook on the
--     global would never run, and no script is hooked on any game frame.
-- The hooks read parentKeys and fields only, call widget methods that
-- aren't protected on regions and frames that aren't explicitly
-- protected, and two read-only lookups: an element's GetElementData
-- accessor (a closure the scroll view gives each element, which returns
-- its data table) and GetLootRollItemInfo for a roll's quality. A quality
-- is used only after ns.readable says it isn't secret. Fettle's cards are
-- children of the game's frames below their art (as the game itself puts
-- a roll frame's timer below the frame), so they show, hide, fade and
-- slide with them, and a pooled element reused for another slot keeps its
-- one card. A card is never made inside a protected frame in combat; it
-- waits for the end of combat.

local _, ns = ...
local L = ns.L
local Skins = ns.Skins
local Kit = ns.host:Kit()

local ROLLS = { "GroupLootFrame1", "GroupLootFrame2", "GroupLootFrame3", "GroupLootFrame4" }
local BONUS = "BonusRollFrame"

-- Frame levels Fettle's cards sit below the frame they belong to: a loot
-- element's art is on the element (1 below); a roll frame's timer is put
-- 1 below the frame by its OnShow (2 below); the bonus roll prompt's
-- timer is 1 below and its black timer backing 2 below (3 below).
local BELOW_ELEMENT, BELOW_ROLL, BELOW_BONUS = 1, 2, 3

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
        if ns.readable(r) and ns.readable(g) and ns.readable(b) then return r, g, b end
    end
    local c = QUALITY[q]
    if c then return c[1], c[2], c[3] end
end

-- A card of Fettle's inside the game frame f, `below` levels under it (so
-- under all of f's own art and text), shown while f is (a child of f).
local function card(style, f, below, bg, quality)
    local bd = style:Backdrop(f, f, 0, bg, "line2")
    if not bd then return end
    local level = f:GetFrameLevel() - below
    bd:SetFrameLevel(level > 0 and level or 0)
    bd:Show()
    Kit.SetBorder(bd.edge, "line2")
    local r, g, b = qualityColour(quality)
    if r then
        for i = 1, 4 do bd.edge[i]:SetVertexColor(r, g, b, 1) end
    end
    return bd
end

---------------------------------------------------------------------------
-- The loot window
---------------------------------------------------------------------------

-- The window's own chrome: done at apply (it never changes).
local function window(style, f)
    if not ns.Plain(f) then return end
    local c = f.TitleContainer
    local title = type(c) == "table" and c.TitleText or nil
    if title then
        -- GameFontNormal is shared by the whole interface: on the string.
        style:Font(title, "head")
        style:TextColour(title, "accent")
    end
    if not ns.Usable(f.NineSlice) then return end
    style:Dim(f.NineSlice, 1)
    style:Dim(f.Bg, 1)
    -- Inside the window at its own level: under the title, the close
    -- button and the scroll box, so it shows round the elements; it
    -- fades in and out with the window's open and close animations.
    local bd = style:Backdrop(f, f, 0, "bg", "line2")
    if bd then bd:Show() end
end

-- One loot element (pooled; any template that has the card art).
local function element(style, e)
    if not ns.Plain(e) or not e:IsShown() then return end
    if not ns.Usable(e.NameFrame) or not ns.Usable(e.Text) then return end
    -- A released element has no accessor (the view takes it away).
    local get = e.GetElementData
    if type(get) ~= "function" then return end
    local data = get(e)
    local quality = type(data) == "table" and plainQuality(data.quality) or nil
    style:Dim(e.NameFrame, 1)
    style:Dim(e.BorderFrame, 1)
    style:Font(e.Text, "body")
    if e.QualityText then style:Font(e.QualityText, "body") end
    card(style, e, BELOW_ELEMENT, "surface", quality)
end

-- Every element the scroll box shows, walked as varargs (no table).
local function elements(style, ...)
    for i = 1, select("#", ...) do element(style, (select(i, ...))) end
end

local function lootElements(style, f)
    local box = f.ScrollBox
    local target = type(box) == "table" and box.ScrollTarget or nil
    if not ns.Plain(box) or not ns.Plain(target) then return end
    elements(style, target:GetChildren())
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
    if f.Name then style:Font(f.Name, "body") end
    if f.Timer then style:Bar(f.Timer, "accent") end
    card(style, f, BELOW_ROLL, "surface", f:IsShown() and rollQuality(f) or nil)
end

local function bonus(style, f)
    if not ns.Plain(f) then return end
    style:Dim(f.Background, 1)
    local prompt = f.PromptFrame
    if type(prompt) == "table" then
        local info = prompt.InfoFrame
        if type(info) == "table" then
            if info.Label then style:Font(info.Label, "head") end
            if info.Cost then style:Font(info.Cost, "body") end
        end
        if prompt.Timer then style:Bar(prompt.Timer, "accent") end
    end
    local rolling = f.RollingFrame
    if type(rolling) == "table" then
        if rolling.Label then style:Font(rolling.Label, "head") end
        if rolling.LootSpinnerFinalText then style:Font(rolling.LootSpinnerFinalText, "head") end
    end
    local count = f.CurrentCountFrame
    if type(count) == "table" and count.Text then style:Font(count.Text, "body") end
    card(style, f, BELOW_BONUS, "surface")
end

-- After the game shows a roll frame or the bonus roll prompt.
local function rollAdded(_, f)
    if type(f) ~= "table" then return end
    if f == frame(BONUS) then return bonus(skin.style, f) end
    for _, name in ipairs(ROLLS) do
        if f == frame(name) then return roll(skin.style, f) end
    end
end

---------------------------------------------------------------------------
-- The skin
---------------------------------------------------------------------------

local function restyle()
    local style = skin.style
    local f = frame("LootFrame")
    if f then
        window(style, f)
        lootElements(style, f)
    end
    for _, name in ipairs(ROLLS) do
        local r = frame(name)
        if r then roll(style, r) end
    end
    local b = frame(BONUS)
    if b then bonus(style, b) end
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
        if f and type(f.ScrollBox) == "table" then Skins.Hook(self, f.ScrollBox, "Update", boxUpdated) end
        Skins.HookGlobal(self, "GroupLootContainer_AddFrame", rollAdded)
        restyle()
    end,
})
