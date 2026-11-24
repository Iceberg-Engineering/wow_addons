-- Fettle_Skins: the restyling kit every skin uses. Each skin gets its own
-- recorder (ns.NewStyle), which changes a game frame only through widget
-- methods (SetFont, SetTextColor, SetAlpha, SetStatusBarTexture and
-- SetStatusBarColor) and frames of Fettle's own, and remembers what each
-- region had before, so RestoreAll gives the game's look back without a
-- /reload. Nothing here writes a field on a game frame or replaces a game
-- function: what it remembers is kept in its own tables, keyed by the
-- game's objects.
--
-- Rules every skin follows (DESIGN.md, "Skins"):
--   - never move, size or scale a game frame (Edit Mode owns that);
--   - never touch an explicitly protected frame (quest item buttons are
--     secure), and never make or anchor anything inside a protected one in
--     combat;
--   - backgrounds are frames of Fettle's, behind the game's frame; the
--     game's own art (NineSlice pieces, header atlases, bar frames) is
--     only faded out with SetAlpha(0), and faded back in on restore;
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
local FOREIGN = { "^Questie" }
function ns.Usable(obj)
    if type(obj) ~= "table" or type(obj.GetObjectType) ~= "function" then return false end
    if type(obj.IsForbidden) == "function" and obj:IsForbidden() then return false end
    local name = type(obj.GetName) == "function" and obj:GetName()
    if type(name) == "string" then
        for _, pattern in ipairs(FOREIGN) do
            if name:find(pattern) then return false end
        end
    end
    return true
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
-- nothing of Fettle's may be made inside it or anchored to it now.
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
        fonts = {},     -- [fontString or Font object] = the font file it had
        objects = {},   -- [fontString] = the font object it followed, if any
        done = {},      -- [fontString] = { file asked for, file the client then reported }
        colours = {},   -- [fontString] = { r, g, b, a } it had
        alphas = {},    -- [region] = the alpha it had
        bars = {},      -- [statusBar] = { atlas, file, r, g, b, a } it had
        backdrops = {}, -- [game frame] = Fettle's backdrop behind it (kept for reuse)
    }, Style)
end

-- The theme's face for a role ("body", "bodyBold", "head"), at the size
-- and outline the game gave this font string or Font object. A font
-- string stops following its font object once it has a font of its own,
-- so the object is remembered and given back on restore.
function Style:Font(fs, role)
    if not ns.Usable(fs) or type(fs.GetFont) ~= "function" then return end
    local file, size, flags = fs:GetFont()
    if not ns.readable(file) or not ns.readable(size) then return end
    local want = Fettle.Themes.Font(role)
    if file == want then return end
    -- Already done: the client may report the file it was given in
    -- another spelling (slashes, case), so compare with what it reported
    -- right after we set it, not with what we asked for.
    local done = self.done[fs]
    if done and done[1] == want and done[2] == file then return end
    if self.fonts[fs] == nil then
        self.fonts[fs] = file
        if fs:GetObjectType() == "FontString" and type(fs.GetFontObject) == "function" then
            self.objects[fs] = fs:GetFontObject() or nil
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

-- A status bar in the theme: a flat fill in a theme colour.
function Style:Bar(bar, token)
    if not ns.Usable(bar) or bar:GetObjectType() ~= "StatusBar" then return end
    if self.bars[bar] == nil then
        -- An atlas first (modern bars), else the file.
        local tex = bar:GetStatusBarTexture()
        local atlas = tex and type(tex.GetAtlas) == "function" and tex:GetAtlas() or nil
        if not (ns.readable(atlas) and atlas ~= "") then atlas = nil end
        local file = not atlas and tex and tex:GetTexture() or nil
        if not ns.readable(file) then file = nil end
        local r, g, b, a = bar:GetStatusBarColor()
        if not (ns.readable(r) and ns.readable(g) and ns.readable(b)) then r, g, b, a = 1, 1, 1, 1 end
        self.bars[bar] = { atlas, file, r, g, b, ns.readable(a) and a or 1 }
    end
    bar:SetStatusBarTexture(WHITE)
    bar:SetStatusBarColor(host:Color(token))
end

-- A themed background with a 1 px border behind a game frame: a frame of
-- Fettle's, a child of the game frame's parent at the parent's level (so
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
-- and Fettle's backdrops hidden.
function Style:RestoreAll()
    for fs, file in pairs(self.fonts) do
        local object = self.objects[fs]
        if object then
            -- Following its font object again (and so the game's text size).
            fs:SetFontObject(object)
        else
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
        bar:SetStatusBarColor(b[3], b[4], b[5], b[6])
        self.bars[bar] = nil
    end
    for _, f in pairs(self.backdrops) do f:Hide() end
end

-- Is anything restyled now? (Tests, and a skin that wants to know.)
function Style:IsEmpty()
    return next(self.fonts) == nil and next(self.colours) == nil and next(self.alphas) == nil
        and next(self.bars) == nil
end
