-- Fathom_Skins: the character panel skin (roadmap 4.7). The game's
-- CharacterFrame (a UI panel the game places: never moved, sized or
-- scaled here) with its three tabs: the paper doll (PaperDollFrame, its
-- item slots and the stats pane), reputation (ReputationFrame) and
-- currency (TokenFrame, from Blizzard_TokenUI). Frame names and hook
-- points follow the live 12.x source (Blizzard_UIPanels_Game/Mainline:
-- CharacterFrame, PaperDollFrame, ReputationFrame; Blizzard_TokenUI).
--
-- What changes: the panel gets a flat themed background and a 1 px border
-- (the kit's Fill and Edges: textures on the panel itself, under what it
-- draws), and the game's frame art fades out (its NineSlice border, rock
-- background, top streaks, the panel and inset backgrounds, the portrait
-- and the paper doll's inner border); the three tabs lose the game's tab
-- art and get a flat fill and border (the shown tab in the surface colour
-- with an accent border) and a faint hover glow; the item slots lose
-- their slot frames and get a thin border in the item's quality colour
-- (an option: off, the game's own quality border stays and the thin
-- border is plain); the stats pane
-- and the panel's title and level line take the theme's faces, the
-- category titles the accent colour; the reputation and currency lists'
-- headers get a flat fill in place of their bar art and their text the
-- theme's faces, and reputation bars a flat fill in the game's own
-- standing colour.
--
-- What never changes: where the panel is and how big (the game's UI panel
-- manager owns that), the 3D model and its race background, the item
-- slot buttons' behaviour (they are only restyled through widget methods,
-- never given a script, an attribute or a field), colours that mean
-- something (standing colours, item level colour, disabled currencies,
-- broken items in red), the headers' collapse arrows, the tab text (a
-- button's text font is swapped by the client on every hover, so it keeps
-- the game's), the sidebars (titles, equipment manager), the reputation
-- detail and currency popups.
--
-- Hooks (secure post-hooks; they run after the game's code, call nothing
-- of the game's, write no field and only call widget methods that aren't
-- protected, so they may run in combat):
--   - each item slot's SetItemButtonQuality: PaperDollItemSlotButton_Update
--     (every slot update: show, equipment change, cooldowns) calls the
--     global SetItemButtonQuality(button, quality, itemID, ...), which
--     calls button:SetItemButtonQuality(...) through the instance
--     (ItemButtonMixin, copied onto each ItemButton when it is made, so
--     a hook on the mixin table would never be seen). The hook gets the
--     game's own quality for this update;
--   - CharacterFrame:RefreshDisplay (ToggleCharacter calls it through
--     CharacterFrame after every tab switch, Expand and Collapse through
--     self): the tabs' shown state;
--   - the global PaperDollFrame_UpdateStats (called by name from the
--     paper doll's OnShow, its events and its queued OnUpdate): the stat
--     lines the pool hands out;
--   - each list's ScrollBox through ScrollUtil.AddInitializedFrameCallback,
--     the game's own hook for addons: it runs after the element
--     initializer (button:Initialize(elementData)) for every row the list
--     acquires or reuses, through the callback registry's
--     securecallfunction, so an error or taint of ours never reaches the
--     list.

local _, ns = ...
local L = ns.L
local Skins = ns.Skins

-- The item slots by global name (PaperDollFrame.xml).
local SLOTS = {
    "CharacterHeadSlot", "CharacterNeckSlot", "CharacterShoulderSlot", "CharacterBackSlot",
    "CharacterChestSlot", "CharacterShirtSlot", "CharacterTabardSlot", "CharacterWristSlot",
    "CharacterHandsSlot", "CharacterWaistSlot", "CharacterLegsSlot", "CharacterFeetSlot",
    "CharacterFinger0Slot", "CharacterFinger1Slot", "CharacterTrinket0Slot", "CharacterTrinket1Slot",
    "CharacterMainHandSlot", "CharacterSecondaryHandSlot",
}
-- The paper doll's inner border around the model (named textures).
local INNER_BORDER = {
    "PaperDollInnerBorderTopLeft", "PaperDollInnerBorderTopRight", "PaperDollInnerBorderBottomLeft",
    "PaperDollInnerBorderBottomRight", "PaperDollInnerBorderLeft", "PaperDollInnerBorderRight",
    "PaperDollInnerBorderTop", "PaperDollInnerBorderBottom", "PaperDollInnerBorderBottom2",
}
-- A tab's art (PanelTabButtonTemplate): the six pieces at the template's
-- alpha 1, its hover pieces at 0.4.
local TAB_ART = { "Left", "Middle", "Right", "LeftActive", "MiddleActive", "RightActive" }
local TAB_HOVER = { "LeftHighlight", "MiddleHighlight", "RightHighlight" }
local TAB_HOVER_ALPHA = 0.4
-- Fathom's own hover glow on a tab (its HIGHLIGHT layer), in place of the
-- game's faded hover pieces.
local TAB_GLOW_ALPHA = 0.15
-- The panel's own art (ButtonFrameTemplate) and its insets.
local PANEL_ART = { "NineSlice", "Bg", "TopTileStreaks", "Background", "PortraitContainer" }
local INSETS = { "Inset", "InsetRight" }
-- The two weapon slots, which carry an unnamed end piece next to their
-- slot frame.
local WEAPON_SLOTS = { CharacterMainHandSlot = true, CharacterSecondaryHandSlot = true }
-- The stats pane's categories (CharacterFrame.xml).
local CATEGORIES = { "ItemLevelCategory", "AttributesCategory", "EnhancementsCategory" }
-- The template alpha of a stat line's and the item level's stripe.
local STRIPE_ALPHA = 0.3
-- The template alpha of everything else faded here.
local ART_ALPHA = 1
-- Quality colours where the client has no C_Item.GetItemQualityColor.
local QUALITY = {
    [2] = { 0.12, 1, 0 }, [3] = { 0, 0.44, 0.87 }, [4] = { 0.64, 0.21, 0.93 }, [5] = { 1, 0.5, 0 },
    [6] = { 0.9, 0.8, 0.5 }, [7] = { 0, 0.8, 1 }, [8] = { 0, 0.8, 1 },
}

local skin

-- Stat lines styled since the last apply (the pool hands the same ones
-- out again on every stats update).
local styledLines = setmetatable({}, { __mode = "k" })
-- The callback registry's owner for the list hooks.
local OWNER = {}
local hookedBoxes = setmetatable({}, { __mode = "k" })

---------------------------------------------------------------------------
-- Small helpers
---------------------------------------------------------------------------

local function frame()
    local f = _G.CharacterFrame
    if type(f) == "table" and type(f.RefreshDisplay) == "function" then return f end
end

local function settings()
    return Skins.Settings(skin) or {}
end

-- A weapon slot's unnamed end piece (its BACKGROUND textures other than
-- the slot frame and the icon), faded at the alpha it has now. Walks the
-- regions without making a table.
local function weaponEnds(style, frameTex, icon, region, ...)
    if region == nil then return end
    if region ~= frameTex and region ~= icon and ns.Usable(region) and region:GetObjectType() == "Texture"
        and region:GetDrawLayer() == "BACKGROUND" then
        style:Dim(region)
    end
    return weaponEnds(style, frameTex, icon, ...)
end

---------------------------------------------------------------------------
-- The panel and its tabs
---------------------------------------------------------------------------

local function panel(style, cf)
    for _, key in ipairs(PANEL_ART) do style:Dim(cf[key], ART_ALPHA) end
    for _, key in ipairs(INSETS) do
        local inset = cf[key]
        if ns.Plain(inset) then
            style:Dim(inset.Bg, ART_ALPHA)
            style:Dim(inset.NineSlice, ART_ALPHA)
        end
    end
    style:Fill(cf, "bg")
    style:Edges(cf, cf, "line2")
    local title = cf.TitleContainer
    if ns.Plain(title) then style:Font(title.TitleText, "head") end
end

-- A tab: the game's art faded, a fill and border of Fathom's; the shown
-- tab (the game shows its Active pieces) in the surface colour with an
-- accent border.
local function tab(style, t)
    if not ns.Plain(t) then return end
    for _, key in ipairs(TAB_ART) do style:Dim(t[key], ART_ALPHA) end
    for _, key in ipairs(TAB_HOVER) do style:Dim(t[key], TAB_HOVER_ALPHA) end
    local active = t.LeftActive
    local shown = ns.Usable(active) and active:IsShown() and true or false
    local fill = style:Fill(t, shown and "surface" or "bg", "BACKGROUND", 1, 2)
    if not fill then return end
    style:Edges(t, fill, shown and "accent" or "line2")
    -- Hover: a faint glow of Fathom's on the tab's HIGHLIGHT layer.
    style:Fill(t, "text", "HIGHLIGHT", 1, 2, TAB_GLOW_ALPHA)
end

-- After the game's RefreshDisplay (a tab switch, Expand, Collapse). Only
-- the game's three tabs: one another addon adds is left as it made it.
local function chrome(style, cf)
    panel(style, cf)
    for i = 1, 3 do tab(style, _G["CharacterFrameTab" .. i]) end
end

---------------------------------------------------------------------------
-- Item slots
---------------------------------------------------------------------------

local function qualityColour(q)
    if not (ns.readable(q) and type(q) == "number" and q >= 2) then return nil end
    local C = _G.C_Item
    if C and C.GetItemQualityColor then
        local r, g, b = C.GetItemQualityColor(q)
        if ns.readable(r) and ns.readable(g) and ns.readable(b) and r then return r, g, b end
    end
    local c = QUALITY[q]
    if c then return c[1], c[2], c[3] end
end

-- The slot's thin border: the item's quality colour (quality: the
-- game's, as passed to SetItemButtonQuality; nil for an empty slot; a
-- secret or a quality under Uncommon gives the plain line colour), with
-- the game's own quality border faded; with the option off, the plain
-- line colour and the game's border.
local function slotBorder(style, b, quality)
    if not ns.Plain(b) then return end
    local r, g, bl
    if settings().quality ~= false then
        r, g, bl = qualityColour(quality)
    end
    local e = style:Edges(b, b, r or "line2", g, bl)
    if not e then return end
    if settings().quality ~= false then
        style:Dim(b.IconBorder, ART_ALPHA)
    else
        style:Undim(b.IconBorder)
    end
end

-- The slot's art: its slot frame (<name>Frame), the weapon slots' end
-- piece, and the button's rim; never the icon, nor another addon's
-- texture on any other slot.
local function slotArt(style, b)
    if not ns.Plain(b) then return end
    local name = b:GetName()
    local frameTex = name and _G[name .. "Frame"]
    style:Dim(frameTex, ART_ALPHA)
    if name and WEAPON_SLOTS[name] then weaponEnds(style, frameTex, b.icon, b:GetRegions()) end
    style:Dim(b.NormalTexture, ART_ALPHA)
end

-- The quality the game shows now, for a restyle between its updates.
local function equippedQuality(b)
    local get = _G.GetInventoryItemQuality
    if type(get) ~= "function" then return nil end
    local q = get("player", b:GetID())
    if ns.readable(q) then return q end
end

-- After the game's own SetItemButtonQuality on a slot.
local function slotUpdated(b, quality)
    slotBorder(skin.style, b, quality)
end

local function slots(style)
    for _, name in ipairs(SLOTS) do
        local b = _G[name]
        if type(b) == "table" then
            slotArt(style, b)
            slotBorder(style, b, equippedQuality(b))
        end
    end
end

---------------------------------------------------------------------------
-- The paper doll and the stats pane
---------------------------------------------------------------------------

-- The pool's stat lines (children of the pane with a Label and a Value).
local function statLines(style, f, ...)
    if f == nil then return end
    if not styledLines[f] and ns.Plain(f) and f.Label and f.Value then
        styledLines[f] = true
        style:Font(f.Label, "body")
        style:Font(f.Value, "body")
        style:Dim(f.Background, STRIPE_ALPHA)
    end
    return statLines(style, ...)
end

local function stats(style)
    local pane = _G.CharacterStatsPane
    if not ns.Plain(pane) then return end
    style:Dim(pane.ClassBackground, ART_ALPHA)
    for _, key in ipairs(CATEGORIES) do
        local c = pane[key]
        if ns.Plain(c) then
            style:Dim(c.Background, ART_ALPHA)
            style:Font(c.Title, "bodyBold")
            style:TextColour(c.Title, "accent")
        end
    end
    local il = pane.ItemLevelFrame
    if ns.Plain(il) then
        style:Dim(il.Background, STRIPE_ALPHA)
        style:Font(il.Value, "head")
    end
    statLines(style, pane:GetChildren())
end

local function paperDoll(style)
    for _, name in ipairs(INNER_BORDER) do style:Dim(_G[name], ART_ALPHA) end
    style:Font(_G.CharacterLevelText, "body")
    slots(style)
    stats(style)
end

---------------------------------------------------------------------------
-- The reputation and currency lists
---------------------------------------------------------------------------

-- A reputation bar: its frame art faded, a flat fill in the colour the
-- game gave it (the standing colour: never recorded or changed here).
local function repBar(style, bar)
    if not ns.Plain(bar) or bar:GetObjectType() ~= "StatusBar" then return end
    style:Dim(bar.LeftTexture, ART_ALPHA)
    style:Dim(bar.RightTexture, ART_ALPHA)
    style:Bar(bar)
    style:Font(bar.BarText, "body")
end

-- One row of either list, as the game has just initialized it.
local function row(style, r)
    if not ns.Plain(r) then return end
    local c = r.Content
    if ns.Plain(c) then
        -- An entry (a faction, a currency, a reputation subheader).
        style:Font(c.Name, "body")
        style:Font(c.Count, "body")
        repBar(style, c.ReputationBar)
    elseif r.Left and r.Middle and r.Name then
        -- A header: its bar art faded (not Right: it carries the collapse
        -- arrow), a flat fill of Fathom's.
        style:Dim(r.Left, ART_ALPHA)
        style:Dim(r.Middle, ART_ALPHA)
        style:Font(r.Name, "bodyBold")
        style:Fill(r, "surface", "BACKGROUND", 0, 1)
    elseif r.Text then
        -- A currency subheader.
        style:Font(r.Text, "bodyBold")
    end
end

local function rows(style, f, ...)
    if f == nil then return end
    row(style, f)
    return rows(style, ...)
end

-- The two lists' ScrollBoxes.
local function boxes()
    local out = {}
    for _, name in ipairs({ "ReputationFrame", "TokenFrame" }) do
        local f = _G[name]
        local box = type(f) == "table" and f.ScrollBox or nil
        if type(box) == "table" then out[#out + 1] = box end
    end
    return out
end

-- The game's hook for addons on a list's rows, once per list.
local function hookBox(self, box)
    if hookedBoxes[box] then return end
    local util = _G.ScrollUtil
    if not (type(util) == "table" and type(util.AddInitializedFrameCallback) == "function")
        or type(box.RegisterCallback) ~= "function" then
        return
    end
    hookedBoxes[box] = true
    util.AddInitializedFrameCallback(box, function(_, r)
        if self.active then ns.safe(row, self.style, r) end
    end, OWNER, false)
end

local function lists(style)
    for _, box in ipairs(boxes()) do
        local target = box.ScrollTarget
        if ns.Plain(target) then rows(style, target:GetChildren()) end
    end
end

---------------------------------------------------------------------------
-- The skin
---------------------------------------------------------------------------

local function restyle()
    local cf = frame()
    if not cf or not ns.Plain(cf) then return end
    local style = skin.style
    chrome(style, cf)
    paperDoll(style)
    lists(style)
end

skin = Skins.Register({
    id = "character",
    tab = L["Character panel"],
    label = L["Character panel in your theme"],
    tip = L["The character panel, its tabs, item slots, stats, reputations and currencies take your theme's colours and fonts. Untick it for the game's look, with no reload."],
    notes = {
        L["The panel opens where the game puts it, at the game's size."],
    },
    options = {
        { type = "toggle", label = L["Item slot borders in the item's quality colour"], key = "character.quality", needsSkin = true,
            tip = L["Each item slot gets a thin border in the colour of the item in it. Untick it to keep the game's own quality border."] },
    },
    -- The panel loads with the game's interface; the currency list comes
    -- from Blizzard_TokenUI, which may load later.
    addon = { "Blizzard_UIPanels_Game", "Blizzard_TokenUI" },
    IsLoaded = function() return frame() ~= nil end,
    Apply = function(self)
        local cf = frame()
        if not ns.Plain(cf) then return end
        local style = self.style
        wipe(styledLines)
        Skins.Hook(self, cf, "RefreshDisplay", function(f) chrome(style, f) end)
        Skins.HookGlobal(self, "PaperDollFrame_UpdateStats", function() stats(style) end)
        for _, name in ipairs(SLOTS) do
            local b = _G[name]
            if type(b) == "table" then Skins.Hook(self, b, "SetItemButtonQuality", slotUpdated) end
        end
        for _, box in ipairs(boxes()) do hookBox(self, box) end
        restyle()
    end,
})
