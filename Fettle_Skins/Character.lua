-- Fettle_Skins: the character panel skin (roadmap 4.7). The game's
-- CharacterFrame (a UI panel the game places: never moved, sized or
-- scaled here) with its three tabs: the paper doll (PaperDollFrame, its
-- item slots and the stats pane), reputation (ReputationFrame) and
-- currency (TokenFrame, from Blizzard_TokenUI). Frame names and hook
-- points follow the live 12.x source (Blizzard_UIPanels_Game/Mainline:
-- CharacterFrame, PaperDollFrame, ReputationFrame; Blizzard_TokenUI).
--
-- What changes: the panel gets a flat themed background and a 1 px border
-- (textures of Fettle's on the panel itself, under everything the game
-- draws), and the game's frame art fades out (its NineSlice border, rock
-- background, top streaks, the panel and inset backgrounds, the portrait
-- and the paper doll's inner border); the three tabs lose the game's tab
-- art and get a flat fill and border (the shown tab in the surface colour
-- with an accent border); the item slots lose their slot frames and get a
-- thin border in the item's quality colour (an option: off, the game's
-- own quality border stays and the thin border is plain); the stats pane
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
local host = ns.host
local Skins = ns.Skins

local WHITE = "Interface\\Buttons\\WHITE8x8"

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

-- What the skin made or changed outside the style kit, kept for reuse and
-- for Restore: textures of Fettle's on the game's frames (never fields on
-- them), and the reputation bars' fill.
local own = {
    panel = nil,  -- { fill, edges } on CharacterFrame
    tabs = {},    -- [tab] = { fill, edges }
    slots = {},   -- [slot button] = edges
    rows = {},    -- [list header] = fill
    fills = {},   -- [status bar] = { atlas, file } it had
}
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

-- A flat texture of Fettle's on a game frame (a region, so it shows and
-- hides with the frame and draws with it, under its own art).
local function flat(f, layer, sub)
    local t = f:CreateTexture(nil, layer, nil, sub)
    t:SetTexture(WHITE)
    return t
end

-- Four 1 px lines around a region.
local function edges(f, around, layer, sub)
    local e = {}
    for i = 1, 4 do e[i] = flat(f, layer, sub) end
    e[1]:SetPoint("TOPLEFT", around, "TOPLEFT"); e[1]:SetPoint("TOPRIGHT", around, "TOPRIGHT"); e[1]:SetHeight(1)
    e[2]:SetPoint("BOTTOMLEFT", around, "BOTTOMLEFT"); e[2]:SetPoint("BOTTOMRIGHT", around, "BOTTOMRIGHT"); e[2]:SetHeight(1)
    e[3]:SetPoint("TOPLEFT", around, "TOPLEFT"); e[3]:SetPoint("BOTTOMLEFT", around, "BOTTOMLEFT"); e[3]:SetWidth(1)
    e[4]:SetPoint("TOPRIGHT", around, "TOPRIGHT"); e[4]:SetPoint("BOTTOMRIGHT", around, "BOTTOMRIGHT"); e[4]:SetWidth(1)
    return e
end

local function paint(list, r, g, b, a)
    for _, t in ipairs(list) do
        t:SetVertexColor(r, g, b, a or 1)
        t:Show()
    end
end

local function hideAll(list)
    for _, t in ipairs(list) do t:Hide() end
end

-- May Fettle add a texture to this game frame now? Not inside a protected
-- frame in combat: then it waits for the end of combat, when the skin is
-- applied again.
local function canMake(f)
    if ns.Locked(f) then
        if skin.style.later then skin.style.later() end
        return false
    end
    return true
end

-- Give a faded region its recorded alpha back now (the quality option
-- switched off) and forget it.
local function undim(style, region)
    local a = style.alphas[region]
    if a ~= nil then
        region:SetAlpha(a)
        style.alphas[region] = nil
    end
end

-- Fade the textures in a layer, except one (a slot's icon). Walks the
-- regions without making a table.
local function dimLayer(style, layer, keep, region, ...)
    if region == nil then return end
    if region ~= keep and ns.Usable(region) and region:GetObjectType() == "Texture"
        and region:GetDrawLayer() == layer then
        style:Dim(region, ART_ALPHA)
    end
    return dimLayer(style, layer, keep, ...)
end

---------------------------------------------------------------------------
-- The panel and its tabs
---------------------------------------------------------------------------

local function panel(style, cf)
    for _, key in ipairs({ "NineSlice", "Bg", "TopTileStreaks", "Background", "PortraitContainer" }) do
        style:Dim(cf[key], ART_ALPHA)
    end
    for _, key in ipairs({ "Inset", "InsetRight" }) do
        local inset = cf[key]
        if ns.Plain(inset) then
            style:Dim(inset.Bg, ART_ALPHA)
            style:Dim(inset.NineSlice, ART_ALPHA)
        end
    end
    if not own.panel and canMake(cf) then
        local fill = flat(cf, "BACKGROUND", -8)
        fill:SetAllPoints(cf)
        own.panel = { fill = fill, edges = edges(cf, cf, "BORDER", 7) }
    end
    if own.panel then
        local r, g, b = host:Color("bg")
        own.panel.fill:SetVertexColor(r, g, b, 1)
        own.panel.fill:Show()
        paint(own.panel.edges, host:Color("line2"))
    end
    local title = cf.TitleContainer
    if ns.Plain(title) then style:Font(title.TitleText, "head") end
end

-- A tab: the game's art faded, a fill and border of Fettle's; the shown
-- tab (the game shows its Active pieces) in the surface colour with an
-- accent border.
local function tab(style, t)
    if not ns.Plain(t) then return end
    for _, key in ipairs(TAB_ART) do style:Dim(t[key], ART_ALPHA) end
    for _, key in ipairs(TAB_HOVER) do style:Dim(t[key], TAB_HOVER_ALPHA) end
    local o = own.tabs[t]
    if not o and canMake(t) then
        local fill = flat(t, "BACKGROUND", -8)
        fill:SetPoint("TOPLEFT", t, "TOPLEFT", 1, -2)
        fill:SetPoint("BOTTOMRIGHT", t, "BOTTOMRIGHT", -1, 2)
        o = { fill = fill, edges = edges(t, fill, "BACKGROUND", -7) }
        own.tabs[t] = o
    end
    if not o then return end
    local active = t.LeftActive
    local shown = ns.Usable(active) and active:IsShown() and true or false
    local r, g, b = host:Color(shown and "surface" or "bg")
    o.fill:SetVertexColor(r, g, b, 1)
    o.fill:Show()
    paint(o.edges, host:Color(shown and "accent" or "line2"))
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
    local e = own.slots[b]
    if not e then
        if not canMake(b) then return end
        e = edges(b, b, "OVERLAY", 7)
        own.slots[b] = e
    end
    local r, g, bl
    if settings().quality ~= false then
        style:Dim(b.IconBorder, ART_ALPHA)
        r, g, bl = qualityColour(quality)
    else
        undim(style, b.IconBorder)
    end
    if r then paint(e, r, g, bl, 1) else paint(e, host:Color("line2")) end
end

-- The slot's art: its slot frame (and the weapon slots' end pieces, all
-- in its BACKGROUND layer; never the icon) and the button's rim.
local function slotArt(style, b)
    if not ns.Plain(b) then return end
    dimLayer(style, "BACKGROUND", b.icon, b:GetRegions())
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
    if ns.Plain(f) and f.Label and f.Value then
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
-- game gave it (the standing colour: never changed here).
local function repBar(style, bar)
    if not ns.Plain(bar) or bar:GetObjectType() ~= "StatusBar" then return end
    style:Dim(bar.LeftTexture, ART_ALPHA)
    style:Dim(bar.RightTexture, ART_ALPHA)
    if own.fills[bar] == nil then
        local tex = bar:GetStatusBarTexture()
        local atlas = tex and type(tex.GetAtlas) == "function" and tex:GetAtlas() or nil
        if not (ns.readable(atlas) and atlas ~= "") then atlas = nil end
        local file = not atlas and tex and tex:GetTexture() or nil
        if not ns.readable(file) then file = nil end
        own.fills[bar] = { atlas = atlas, file = file }
        bar:SetStatusBarTexture(WHITE)
    end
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
        -- arrow), a flat fill of Fettle's.
        style:Dim(r.Left, ART_ALPHA)
        style:Dim(r.Middle, ART_ALPHA)
        style:Font(r.Name, "bodyBold")
        local fill = own.rows[r]
        if not fill and canMake(r) then
            fill = flat(r, "BACKGROUND", -8)
            fill:SetPoint("TOPLEFT", r, "TOPLEFT", 0, -1)
            fill:SetPoint("BOTTOMRIGHT", r, "BOTTOMRIGHT", 0, 1)
            own.rows[r] = fill
        end
        if fill then
            local red, g, b = host:Color("surface")
            fill:SetVertexColor(red, g, b, 1)
            fill:Show()
        end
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
        { type = "toggle", label = L["Item slot borders in the item's quality colour"], key = "character.quality",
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
        Skins.Hook(self, cf, "RefreshDisplay", function(f) chrome(style, f) end)
        Skins.HookGlobal(self, "PaperDollFrame_UpdateStats", function() stats(style) end)
        for _, name in ipairs(SLOTS) do
            local b = _G[name]
            if type(b) == "table" then Skins.Hook(self, b, "SetItemButtonQuality", slotUpdated) end
        end
        for _, box in ipairs(boxes()) do hookBox(self, box) end
        restyle()
    end,
    -- What the style kit doesn't undo: Fettle's own textures hidden (kept
    -- for reuse), the reputation bars' fill given back.
    Restore = function()
        if own.panel then
            own.panel.fill:Hide()
            hideAll(own.panel.edges)
        end
        for _, o in pairs(own.tabs) do
            o.fill:Hide()
            hideAll(o.edges)
        end
        for _, e in pairs(own.slots) do hideAll(e) end
        for _, fill in pairs(own.rows) do fill:Hide() end
        for bar, was in pairs(own.fills) do
            if was.atlas then
                bar:SetStatusBarTexture(was.atlas)
                local tex = bar:GetStatusBarTexture()
                if tex and type(tex.SetAtlas) == "function" then tex:SetAtlas(was.atlas) end
            elseif was.file then
                bar:SetStatusBarTexture(was.file)
            end
            own.fills[bar] = nil
        end
    end,
})
