-- Fettle_Tooltip: the look. Each of the game's tooltips gets a frame of
-- Fettle's behind its text (a child drawn at the tooltip's own level) with
-- the theme's background and a 1 px border, and the game's border
-- (NineSlice) is faded out with SetAlpha (and given the alpha it had
-- back, not 1, R4-S4). The game's health bar under a
-- unit tooltip gets a flat texture and the class, reaction or theme colour,
-- or is faded out. Nothing here writes a field on the game's frames or
-- replaces their functions: only method calls, a child frame of Fettle's
-- and secure script hooks.

local _, ns = ...
local host = ns.host
local WHITE = "Interface\\Buttons\\WHITE8x8"

local Style = {}
ns.Style = Style

local skins = {}   -- [tooltip] = Fettle's frame behind it
-- [NineSlice] = the alpha it had before Fettle faded it (another addon's
-- may not be 1), given back when the game's look is picked again.
local nineAlphas = setmetatable({}, { __mode = "k" })
local hooked = {}  -- [tooltip] = true once its scripts are hooked
local styled = false

local function edge(s, layer)
    local t = s:CreateTexture(nil, layer or "BORDER")
    t:SetTexture(WHITE)
    return t
end

local function makeSkin(tip)
    local s = CreateFrame("Frame", nil, tip)
    s:SetAllPoints(tip)
    -- Drawn with the tooltip's own level, so its BACKGROUND and BORDER
    -- layers sit under the tooltip's text (ARTWORK).
    if s.SetUsingParentLevel then s:SetUsingParentLevel(true) end
    s.bg = s:CreateTexture(nil, "BACKGROUND", nil, -7)
    s.bg:SetTexture(WHITE)
    s.bg:SetAllPoints(s)
    s.top, s.bottom, s.left, s.right = edge(s), edge(s), edge(s), edge(s)
    s.top:SetPoint("TOPLEFT"); s.top:SetPoint("TOPRIGHT"); s.top:SetHeight(1)
    s.bottom:SetPoint("BOTTOMLEFT"); s.bottom:SetPoint("BOTTOMRIGHT"); s.bottom:SetHeight(1)
    s.left:SetPoint("TOPLEFT"); s.left:SetPoint("BOTTOMLEFT"); s.left:SetWidth(1)
    s.right:SetPoint("TOPRIGHT"); s.right:SetPoint("BOTTOMRIGHT"); s.right:SetWidth(1)
    s:Hide()
    return s
end

function Style.Skin(tip)
    return skins[tip]
end

local function setEdge(s, r, g, b, a)
    s.top:SetVertexColor(r, g, b, a)
    s.bottom:SetVertexColor(r, g, b, a)
    s.left:SetVertexColor(r, g, b, a)
    s.right:SetVertexColor(r, g, b, a)
end

local function paint(s)
    s.bg:SetVertexColor(host:Color("bg"))
    setEdge(s, host:Color("line2"))
end

-- The border in a colour of its own (an item's quality) until the tooltip
-- is cleared.
function Style.Border(tip, r, g, b)
    local s = skins[tip]
    if s and styled then setEdge(s, r, g, b, 1) end
end

-- The game's border, faded while Fettle's shows.
local function nineSlice(tip)
    local ok, nine = pcall(function() return tip.NineSlice end)
    if ok and type(nine) == "table" and nine.SetAlpha then return nine end
    return nil
end

local function hook(tip)
    if hooked[tip] then return end
    hooked[tip] = true
    -- A cleared tooltip goes back to the theme's border.
    tip:HookScript("OnTooltipCleared", function(self)
        local s = skins[self]
        if s and styled then setEdge(s, host:Color("line2")) end
    end)
end

---------------------------------------------------------------------------
-- The health bar under unit tooltips
---------------------------------------------------------------------------

local bar, barBack, barTexture
local gameColour            -- the game's colour when Fettle first changed it
local barColour = { 1, 1, 1 }
local barStyled = false
local barTouched = false    -- Fettle changed the bar (texture, colour or alpha)

local function healthBar()
    local tip = _G.GameTooltip
    local b = _G.GameTooltipStatusBar
    if not b and tip then
        local ok, sb = pcall(function() return tip.StatusBar end)
        if ok and type(sb) == "table" then b = sb end
    end
    return b
end

local function readColour(b)
    if not b.GetStatusBarColor then return nil end
    local ok, r, g, bl = pcall(b.GetStatusBarColor, b)
    if ok and ns.readable(r) and ns.readable(g) and ns.readable(bl) and type(r) == "number" then return { r, g, bl } end
    return nil
end

-- Made the first time Fettle's look changes the bar, never before: with
-- the game's tooltip chosen from the start, the bar is not touched at all.
local function setupBar(b)
    bar = b
    local tex = b.GetStatusBarTexture and b:GetStatusBarTexture()
    barTexture = tex and tex.GetTexture and tex:GetTexture() -- the game's, to put back
    gameColour = readColour(b) or { 0, 1, 0 } -- the game's default green
    barBack = CreateFrame("Frame", nil, b)
    barBack:SetAllPoints(b)
    if barBack.SetUsingParentLevel then barBack:SetUsingParentLevel(true) end
    barBack.tex = barBack:CreateTexture(nil, "BACKGROUND")
    barBack.tex:SetTexture(WHITE)
    barBack.tex:SetAllPoints(barBack)
    barBack:Hide()
    -- The game colours its bar again as health changes: colour it back.
    b:HookScript("OnValueChanged", function(self)
        if barStyled then self:SetStatusBarColor(barColour[1], barColour[2], barColour[3]) end
    end)
end

-- The bar's colour for this tooltip's unit (Unit.lua sets it).
function Style.BarColour(r, g, b)
    if not (bar and barStyled) then return end
    barColour[1], barColour[2], barColour[3] = r, g, b
    bar:SetStatusBarColor(r, g, b)
end

local function applyBar(db)
    local mode = styled and db.healthBar or "game"
    if mode == "game" then
        barStyled = false
        if not barTouched then return end -- nothing of Fettle's to undo
        barTouched = false
        if barTexture then bar:SetStatusBarTexture(barTexture) end
        bar:SetStatusBarColor(gameColour[1], gameColour[2], gameColour[3])
        bar:SetAlpha(1)
        barBack:Hide()
        return
    end
    local b = bar or healthBar()
    if not b then return end
    if not bar then setupBar(b) end
    barTouched = true
    barStyled = mode == "class" or mode == "theme"
    if barStyled then
        bar:SetStatusBarTexture(WHITE)
        barBack.tex:SetVertexColor(host:Color("surface"))
        barBack:Show()
    else
        if barTexture then bar:SetStatusBarTexture(barTexture) end
        bar:SetStatusBarColor(gameColour[1], gameColour[2], gameColour[3])
        barBack:Hide()
    end
    bar:SetAlpha(mode == "none" and 0 or 1)
end

function Style.BarMode()
    return barStyled and host:GetDB().healthBar or nil
end

---------------------------------------------------------------------------
-- Applying the settings
---------------------------------------------------------------------------

function Style.Apply(db)
    styled = ns.Styled(db)
    for _, name in ipairs(ns.TIPS) do
        local tip = _G[name]
        if tip and not (tip.IsForbidden and tip:IsForbidden()) then
            local s = skins[tip]
            if styled and not s then
                s = makeSkin(tip)
                skins[tip] = s
            end
            if styled then hook(tip) end
            if s then
                if styled then paint(s) end
                s:SetShown(styled)
            end
            local nine = nineSlice(tip)
            if nine and styled then
                if nineAlphas[nine] == nil then
                    local a = nine:GetAlpha()
                    nineAlphas[nine] = (ns.readable(a) and type(a) == "number") and a or 1
                end
                nine:SetAlpha(0)
            elseif nine and nineAlphas[nine] ~= nil then
                -- Only while it is still at Fettle's 0: an alpha another
                -- addon set since (or one that can't be read) stays.
                local now = nine:GetAlpha()
                if ns.readable(now) and now == 0 then nine:SetAlpha(nineAlphas[nine]) end
                nineAlphas[nine] = nil
            end
        end
    end
    applyBar(db)
end

-- A new theme: colours again.
function Style.Restyle()
    for _, s in pairs(skins) do paint(s) end
    if barBack then barBack.tex:SetVertexColor(host:Color("surface")) end
end
