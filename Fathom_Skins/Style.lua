-- Fathom_Skins: the restyling kit every skin uses. Each skin gets its own
-- recorder (ns.NewStyle), which changes a game frame only through widget
-- methods (SetFont, SetTextColor, SetAlpha, SetTexCoord,
-- SetStatusBarTexture and SetStatusBarColor, and SetTexture, SetAtlas and
-- SetColorTexture on a texture it restyles in place), frames of Fathom's own and textures of Fathom's own
-- made on a game frame (Fill, Edges), and remembers what each
-- region had before, so RestoreAll gives the game's look back without a
-- /reload. Nothing here writes a field on a game frame or replaces a game
-- function: what it remembers is kept in its own tables, keyed by the
-- game's objects.
--
-- Rules every skin follows (DESIGN.md, "Skins"):
--   - never move, size or scale a game frame (Edit Mode owns that; the
--     error text, which no Edit Mode system or game layout owns, is the
--     one exception: Alerts.lua);
--   - never touch an explicitly protected frame (quest item buttons are
--     secure), and never make or anchor anything inside a protected one in
--     combat;
--   - backgrounds are frames of Fathom's behind the game's frame
--     (Backdrop), or textures of Fathom's on the game's frame itself
--     (Fill, Edges) where a frame behind it can't be placed under it (a
--     panel whose pages share its frame level, a pooled list row); either
--     is kept in the recorder's tables (never a field on the game's
--     frame), reused, hidden on restore, and never made inside a protected
--     frame in combat; the game's own art (NineSlice pieces, header
--     atlases, bar frames) is only faded out with SetAlpha(0), and faded
--     back in on restore;
--   - fonts take the theme's face at the size the game gave, so the game's
--     own line heights still fit. Where the game's strings inherit a font
--     object of the panel's own (the tracker's line and header fonts), the
--     face goes on that object, so the strings keep following it (and the
--     game's text size); a string given a font of its own gets its font
--     object back on restore;
--   - leave other addons' frames alone (Questie's above all).

local _, ns = ...
local host = ns.host
local Kit = host:Kit()

local WHITE = "Interface\\Buttons\\WHITE8x8"

-- An object a skin may restyle: a widget that isn't forbidden and isn't
-- another addon's (Questie puts its own frames next to the game's).
-- The answer is kept per object (weak keys): a widget's name and whether
-- it is forbidden are fixed when it is made, and skins ask again for the
-- same objects on every update (the quest tracker walks every block and
-- line after each module's Update, in combat too; P3-12).
local FOREIGN = { "^Questie" }
local usable = setmetatable({}, { __mode = "k" })
function ns.Usable(obj)
    if type(obj) ~= "table" or type(obj.GetObjectType) ~= "function" then return false end
    local known = usable[obj]
    if known ~= nil then return known end
    known = true
    if type(obj.IsForbidden) == "function" and obj:IsForbidden() then
        known = false
    else
        local name = type(obj.GetName) == "function" and obj:GetName()
        if type(name) == "string" then
            for _, pattern in ipairs(FOREIGN) do
                if name:find(pattern) then known = false end
            end
        end
    end
    usable[obj] = known
    return known
end

-- IsProtected gives two answers: protected at all, and explicitly so. A
-- frame is explicitly protected when it is secure itself (a quest item
-- button); it is implicitly protected when a protected frame is anchored
-- to it or sits inside it, which spreads up from a quest item button to
-- its block, the module's contents, the module and the whole tracker.
local function protection(f)
    if type(f.IsProtected) ~= "function" then return false, false end
    local any, explicit = f:IsProtected()
    return any and true or false, explicit and true or false
end

-- A frame a skin may look into and restyle the regions of: usable and not
-- explicitly protected. Widget methods on the font strings and textures
-- of an implicitly protected frame are fine at any time; what isn't, in
-- combat, is moving, sizing or reparenting such a frame, or making a new
-- frame inside it or anchored to it (see Style:Backdrop).
function ns.Plain(f)
    if not ns.Usable(f) then return false end
    local _, explicit = protection(f)
    return not explicit
end

-- Protected at all (explicitly or implicitly) while combat locks it down:
-- nothing of Fathom's may be made inside it or anchored to it now.
function ns.Locked(f)
    if not InCombatLockdown() then return false end
    local any = protection(f)
    return any
end

local Style = {}
Style.__index = Style

-- skin: the skin this recorder belongs to (its hooks do nothing while it
-- is off); later(): asks for the skin to be applied again once combat
-- ends, for what had to wait.
function ns.NewStyle(id, skin, later)
    return setmetatable({
        id = id, skin = skin, later = later,
        fonts = {},     -- [fontString, Font object or message frame] = the font file it had (the game gave it last)
        objects = {},   -- [fontString or message frame] = the font object it followed, if any
        done = {},      -- [fontString] = { file asked for, file the client then reported }
        colours = {},   -- [fontString] = { r, g, b, a } it had
        alphas = {},    -- [region] = the alpha it had
        bars = {},      -- [statusBar] = { atlas, file, r, g, b, a } it had
        barFills = {},  -- [statusBar] = { atlas, file } its fill had (BarFill)
        flats = {},     -- [texture] = { atlas, file } it had (Flat)
        coords = {},    -- [texture] = the eight texture coordinates it had
        backdrops = {}, -- [game frame] = Fathom's backdrop behind it (kept for reuse)
        fills = {},     -- [game frame] = { [layer] = Fathom's texture on it } (kept for reuse)
        edges = {},     -- [game frame] = Fathom's four border lines on it (kept for reuse)
    }, Style)
end

-- One font file in two spellings (the core's Fathom.SameFile).
local function sameFile(a, b) return Fathom.SameFile(a, b) end

-- The theme's face for a role ("body", "bodyBold", "head"), at the size
-- and outline the game gave this font string, Font object or message
-- frame (the error text). A font string stops following its font object
-- once it has a font of its own, so the object is remembered and given
-- back on restore. A string the game gave another font since it was
-- styled (a pooled toast set up again) is recorded again, so restore
-- gives back what the game gave it last.
function Style:Font(fs, role)
    if not ns.Usable(fs) or type(fs.GetFont) ~= "function" then return end
    local file, size, flags = fs:GetFont()
    if not ns.readable(file) or not ns.readable(size) then return end
    local want = Fathom.Themes.Font(role)
    if file == want then return end
    -- Already done: the client may report the file it was given in
    -- another spelling (slashes, case), so compare with what it reported
    -- right after we set it, not with what we asked for.
    local done = self.done[fs]
    if done and done[1] == want and sameFile(done[2], file) then return end
    if self.fonts[fs] == nil or (done and not sameFile(done[2], file)) then
        self.fonts[fs] = file
        if fs:GetObjectType() ~= "Font" and type(fs.GetFontObject) == "function" then
            -- A message frame (the error text) is a font of its own: once
            -- given a font, the client reports the frame itself as its
            -- font object, and SetFontObject(itself) errors ("Can't create
            -- a font object loop", seen in game 2026-11-25, a font picked
            -- while the game's text was in Fathom's fonts). Never record
            -- that; keep what was recorded before.
            local object = fs:GetFontObject()
            if object ~= fs then self.objects[fs] = object or nil end
        end
    end
    -- A font string that can't use the file answers false; a Font object
    -- answers nothing.
    if fs:SetFont(want, size, flags or "") == false then
        -- Refused (not loaded, or a script it can't draw): the game's.
        fs:SetFont(self.fonts[fs], size, flags or "")
    end
    done = done or {}
    done[1], done[2] = want, (fs:GetFont())
    self.done[fs] = done
end

-- Text in a theme colour.
function Style:TextColour(fs, token)
    if not ns.Usable(fs) then return end
    if self.colours[fs] == nil then
        local r, g, b, a = fs:GetTextColor()
        if not (ns.readable(r) and ns.readable(g) and ns.readable(b)) then return end
        self.colours[fs] = { r, g, b, ns.readable(a) and a or 1 }
    end
    fs:SetTextColor(host:Color(token))
end

-- Fade one of the game's own textures (or a NineSlice) out. rest: the
-- alpha to give back, for a region the game animates (header art fades in
-- with an animation, so the alpha read now may be half way): the
-- template's own alpha rather than whatever it reads now.
function Style:Dim(region, rest)
    if not ns.Usable(region) then return end
    if self.alphas[region] == nil then
        local a = rest
        if a == nil then
            a = region:GetAlpha()
            if not (ns.readable(a) and type(a) == "number") then a = 1 end
        end
        self.alphas[region] = a
    end
    region:SetAlpha(0)
end

-- Give one faded region its alpha back now (a setting switched off while
-- the skin stays on) and forget it.
function Style:Undim(region)
    local a = self.alphas[region]
    if a ~= nil then
        region:SetAlpha(a)
        self.alphas[region] = nil
    end
end

-- Trim the edge of one of the game's textures (an icon's built-in border):
-- inset is the share cut from each side (0.08 for spell icons). Records
-- the coordinates it had the first time, for restore.
function Style:Crop(tex, inset)
    if not ns.Usable(tex) or type(tex.SetTexCoord) ~= "function" then return end
    if self.coords[tex] == nil then
        local c = { 0, 0, 0, 1, 1, 0, 1, 1 }
        if type(tex.GetTexCoord) == "function" then
            local got = { tex:GetTexCoord() }
            local ok = #got == 8
            for i = 1, #got do
                if not (ns.readable(got[i]) and type(got[i]) == "number") then ok = false end
            end
            if ok then c = got end
        end
        self.coords[tex] = c
    end
    tex:SetTexCoord(inset, 1 - inset, inset, 1 - inset)
end

-- A status bar in the theme: a flat fill in a theme colour, or, with no
-- token, a flat fill in the colour the game gives it (a colour that means
-- something, such as a reputation standing): then the colour is never
-- recorded or set, so a pooled bar's colour is always the game's latest.
function Style:Bar(bar, token)
    if not ns.Usable(bar) or bar:GetObjectType() ~= "StatusBar" then return end
    if self.bars[bar] == nil then
        -- An atlas first (modern bars), else the file.
        local tex = bar:GetStatusBarTexture()
        local atlas = tex and type(tex.GetAtlas) == "function" and tex:GetAtlas() or nil
        if not (ns.readable(atlas) and atlas ~= "") then atlas = nil end
        local file = not atlas and tex and tex:GetTexture() or nil
        if not ns.readable(file) then file = nil end
        if token then
            local r, g, b, a = bar:GetStatusBarColor()
            if not (ns.readable(r) and ns.readable(g) and ns.readable(b)) then r, g, b, a = 1, 1, 1, 1 end
            self.bars[bar] = { atlas, file, r, g, b, ns.readable(a) and a or 1 }
        else
            self.bars[bar] = { atlas, file }
        end
    end
    bar:SetStatusBarTexture(WHITE)
    if token then bar:SetStatusBarColor(host:Color(token)) end
end

-- The atlas or file a texture shows now, when readable: atlas, file (one
-- of them), or nil when neither can be read.
local function artOf(tex)
    local atlas = type(tex.GetAtlas) == "function" and tex:GetAtlas() or nil
    if not (ns.readable(atlas) and type(atlas) == "string" and atlas ~= "") then atlas = nil end
    local file = nil
    if not atlas and type(tex.GetTexture) == "function" then
        file = tex:GetTexture()
        if not ns.readable(file) then file = nil end
    end
    if atlas or file then return atlas, file end
end

-- Give a texture the art it had (an atlas, else a file).
local function giveArt(tex, art)
    if art[1] then tex:SetAtlas(art[1]) elseif art[2] then tex:SetTexture(art[2]) end
end

-- A status bar's fill made flat, keeping the colour the game gives it.
-- For a bar the game colours through its fill texture's vertex colour
-- (the damage meter's class colours, DamageMeterEntryMixin:SetStatus-
-- BarColor), not through SetStatusBarColor: the file goes on the bar's
-- own fill texture (SetTexture), which leaves the vertex colour alone.
-- SetStatusBarTexture and SetStatusBarColor are not used here, since the
-- bar would put its own colour (white) back over the game's, and the game
-- sets the colour again only when it changes. Nothing about the bar's
-- values is read, so a bar whose values are secret takes it at any time.
-- On restore the atlas goes back the game's way, SetStatusBarTexture on
-- the bar (as UnitFrame.lua and MirrorTimer.lua set atlas fills), with
-- the fill's vertex colour read just before and set again after it
-- (see RestoreAll).
function Style:BarFill(bar)
    if not ns.Usable(bar) or bar:GetObjectType() ~= "StatusBar" then return end
    local tex = bar:GetStatusBarTexture()
    if not ns.Usable(tex) or type(tex.SetTexture) ~= "function" then return end
    if self.barFills[bar] == nil then
        local atlas, file = artOf(tex)
        if not (atlas or file) then return end -- nothing to give back
        self.barFills[bar] = { atlas, file }
    end
    tex:SetTexture(WHITE)
end

-- Give a BarFill bar its art back with SetStatusBarTexture, keeping the
-- fill's vertex colour (which that call may reset, and which the game
-- won't send again: it caches the colour it last set).
local function giveBarArt(bar, art)
    local r, g, b, a = bar:GetStatusBarTexture():GetVertexColor()
    local keep = ns.readable(r) and ns.readable(g) and ns.readable(b)
    bar:SetStatusBarTexture(art[1] or art[2])
    if keep then
        bar:GetStatusBarTexture():SetVertexColor(r, g, b, ns.readable(a) and a or 1)
    end
end

-- One of the game's textures (a header strip, a window's background)
-- filled with a flat theme colour in place: SetColorTexture on the game's
-- own region, so it keeps the game's anchors, size, layer and alpha (the
-- alpha the game sets from Edit Mode's opacity still applies). Its atlas
-- or file is remembered and given back on restore; a texture whose art
-- can't be read is left alone.
function Style:Flat(tex, token)
    if not ns.Usable(tex) or type(tex.SetColorTexture) ~= "function" then return end
    if self.flats[tex] == nil then
        local atlas, file = artOf(tex)
        if not (atlas or file) then return end
        self.flats[tex] = { atlas, file }
    end
    tex:SetColorTexture(host:Color(token))
end

-- May the recorder add a texture to this game frame now? Not to an
-- explicitly protected one, and not inside a protected one in combat:
-- then it waits for the end of combat (self.later).
function Style:CanAdd(f)
    if not ns.Plain(f) then return false end
    if ns.Locked(f) then
        if self.later then self.later() end
        return false
    end
    return true
end

-- A flat texture of Fathom's on a game frame, in a theme colour: a region
-- of the frame, so it draws with the frame (layer BACKGROUND: under the
-- frame's own art, at sublevel -8; HIGHLIGHT: only while the frame is
-- pointed at) and shows and hides with it, with no script hooked. dx, dy:
-- inset from the frame's edges (0: all of it); or dx a table { left, top,
-- right, bottom } for an inset per side (read when the fill is made).
-- alpha: the fill's own
-- alpha (default 1). Made once per frame and layer, reused, hidden on
-- restore. Returns the texture, or nil while it has to wait.
function Style:Fill(f, token, layer, dx, dy, alpha)
    layer = layer or "BACKGROUND"
    local mine = self.fills[f]
    local t = mine and mine[layer]
    if not t then
        if not self:CanAdd(f) then return end
        t = f:CreateTexture(nil, layer, nil, layer == "BACKGROUND" and -8 or 0)
        t:SetTexture(WHITE)
        local l, top, r, b
        if type(dx) == "table" then
            l, top, r, b = dx[1], dx[2], dx[3], dx[4]
        else
            l, top, r, b = dx or 0, dy or 0, dx or 0, dy or 0
        end
        t:SetPoint("TOPLEFT", f, "TOPLEFT", l, -top)
        t:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -r, b)
        mine = mine or {}
        mine[layer] = t
        self.fills[f] = mine
    end
    local r, g, b = host:Color(token)
    t:SetVertexColor(r, g, b, alpha or 1)
    t:Show()
    return t
end

-- Four 1 px lines of Fathom's on a game frame (OVERLAY, sublevel 7) round
-- a region (the frame, or a Fill on it), in a theme colour (r a token) or
-- in r, g, b (an item's quality). Made once per frame, reused, hidden on
-- restore. Returns the lines, or nil while they have to wait.
function Style:Edges(f, around, r, g, b)
    local e = self.edges[f]
    if not e then
        if not self:CanAdd(f) then return end
        e = {}
        for i = 1, 4 do
            e[i] = f:CreateTexture(nil, "OVERLAY", nil, 7)
            e[i]:SetTexture(WHITE)
        end
        around = around or f
        e[1]:SetPoint("TOPLEFT", around, "TOPLEFT"); e[1]:SetPoint("TOPRIGHT", around, "TOPRIGHT"); e[1]:SetHeight(1)
        e[2]:SetPoint("BOTTOMLEFT", around, "BOTTOMLEFT"); e[2]:SetPoint("BOTTOMRIGHT", around, "BOTTOMRIGHT"); e[2]:SetHeight(1)
        e[3]:SetPoint("TOPLEFT", around, "TOPLEFT"); e[3]:SetPoint("BOTTOMLEFT", around, "BOTTOMLEFT"); e[3]:SetWidth(1)
        e[4]:SetPoint("TOPRIGHT", around, "TOPRIGHT"); e[4]:SetPoint("BOTTOMRIGHT", around, "BOTTOMRIGHT"); e[4]:SetWidth(1)
        self.edges[f] = e
    end
    if type(r) == "string" then r, g, b = host:Color(r) end
    for i = 1, 4 do
        e[i]:SetVertexColor(r, g, b, 1)
        e[i]:Show()
    end
    return e
end

-- A themed background with a 1 px border behind a game frame: a frame of
-- Fathom's, a child of the game frame's parent at the parent's level (so
-- it draws under the game frame, one level up), anchored around it by
-- inset px. It shows while the target shows, as checked at each restyle
-- (the skins' update hooks), and hides with the parent; no script is
-- hooked on the game's frame for it.
-- bg and edge: theme tokens. In combat a backdrop is never made inside, or
-- anchored to, a protected frame (an implicitly protected module or
-- block): it waits for the end of combat (self.later).
function Style:Backdrop(target, parent, inset, bg, edge)
    if not ns.Plain(target) or not ns.Plain(parent) then return end
    local f = self.backdrops[target]
    if not f and (ns.Locked(parent) or ns.Locked(target)) then
        if self.later then self.later() end
        return
    end
    if not f then
        f = CreateFrame("Frame", nil, parent)
        f.fill = f:CreateTexture(nil, "BACKGROUND")
        f.fill:SetAllPoints(f)
        f.edge = Kit.Border(f, edge)
        f:SetPoint("TOPLEFT", target, "TOPLEFT", -inset, inset)
        f:SetPoint("BOTTOMRIGHT", target, "BOTTOMRIGHT", inset, -inset)
        self.backdrops[target] = f
    end
    f:SetFrameLevel(parent:GetFrameLevel())
    f.fill:SetColorTexture(host:Color(bg))
    f:SetShown(target:IsShown() and true or false)
    return f
end

-- Give the game's look back: every font, colour, alpha and bar as it was,
-- and Fathom's backdrops, fills and edges hidden.
function Style:RestoreAll()
    for fs, file in pairs(self.fonts) do
        local object = self.objects[fs]
        -- Following its font object again (and so the game's text size);
        -- if the client won't (a loop), the file it had at its size.
        if not (object and object ~= fs and pcall(fs.SetFontObject, fs, object)) then
            local _, size, flags = fs:GetFont()
            if ns.readable(size) then fs:SetFont(file, size, flags or "") end
        end
        self.fonts[fs] = nil
        self.objects[fs] = nil
    end
    wipe(self.done)
    for fs, c in pairs(self.colours) do
        fs:SetTextColor(c[1], c[2], c[3], c[4])
        self.colours[fs] = nil
    end
    for region, a in pairs(self.alphas) do
        region:SetAlpha(a)
        self.alphas[region] = nil
    end
    for bar, b in pairs(self.bars) do
        if b[1] then
            bar:SetStatusBarTexture(b[1])
            local tex = bar:GetStatusBarTexture()
            if tex and type(tex.SetAtlas) == "function" then tex:SetAtlas(b[1]) end
        elseif b[2] then
            bar:SetStatusBarTexture(b[2])
        end
        if b[3] then bar:SetStatusBarColor(b[3], b[4], b[5], b[6]) end
        self.bars[bar] = nil
    end
    for tex, c in pairs(self.coords) do
        tex:SetTexCoord(c[1], c[2], c[3], c[4], c[5], c[6], c[7], c[8])
        self.coords[tex] = nil
    end
    for bar, art in pairs(self.barFills) do
        giveBarArt(bar, art)
        self.barFills[bar] = nil
    end
    for tex, art in pairs(self.flats) do
        giveArt(tex, art)
        self.flats[tex] = nil
    end
    for _, f in pairs(self.backdrops) do f:Hide() end
    for _, mine in pairs(self.fills) do
        for _, t in pairs(mine) do t:Hide() end
    end
    for _, e in pairs(self.edges) do
        for i = 1, 4 do e[i]:Hide() end
    end
end

-- Is anything restyled now? (Tests, and a skin that wants to know.)
function Style:IsEmpty()
    return next(self.fonts) == nil and next(self.colours) == nil and next(self.alphas) == nil
        and next(self.bars) == nil and next(self.coords) == nil
        and next(self.barFills) == nil and next(self.flats) == nil
end
