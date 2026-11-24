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
--   - never touch a protected frame (quest item buttons are secure), and
--     never parent anything to one;
--   - backgrounds are frames of Fettle's, behind the game's frame; the
--     game's own art (NineSlice pieces, header atlases, bar borders) is
--     only faded out with SetAlpha(0), and faded back in on restore;
--   - fonts take the theme's face at the size the game gave, so the game's
--     own line heights still fit;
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

-- A frame a skin may look into and put a backdrop behind: usable and not
-- protected (a secure button, or a frame the game made protected).
function ns.Plain(f)
    return ns.Usable(f) and not (type(f.IsProtected) == "function" and f:IsProtected())
end

local Style = {}
Style.__index = Style

function ns.NewStyle(id)
    return setmetatable({
        id = id,
        fonts = {},     -- [fontString] = the font file it had
        done = {},      -- [fontString] = { file asked for, file the client then reported }
        colours = {},   -- [fontString] = { r, g, b, a } it had
        alphas = {},    -- [region] = the alpha it had
        bars = {},      -- [statusBar] = { texture, r, g, b, a } it had
        backdrops = {}, -- [game frame] = Fettle's backdrop behind it (kept for reuse)
    }, Style)
end

-- The theme's face for a role ("body", "bodyBold", "head"), at the size
-- and outline the game gave this font string.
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
    if self.fonts[fs] == nil then self.fonts[fs] = file end
    if not fs:SetFont(want, size, flags or "") then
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

-- Fade one of the game's own textures (or a NineSlice) out.
function Style:Dim(region)
    if not ns.Usable(region) then return end
    if self.alphas[region] == nil then
        local a = region:GetAlpha()
        self.alphas[region] = (ns.readable(a) and type(a) == "number") and a or 1
    end
    region:SetAlpha(0)
end

-- A status bar in the theme: a flat fill in a theme colour.
function Style:Bar(bar, token)
    if not ns.Usable(bar) or bar:GetObjectType() ~= "StatusBar" then return end
    if self.bars[bar] == nil then
        local tex = bar:GetStatusBarTexture()
        local file = tex and tex:GetTexture()
        local r, g, b, a = bar:GetStatusBarColor()
        if not (ns.readable(r) and ns.readable(g) and ns.readable(b)) then r, g, b, a = 1, 1, 1, 1 end
        self.bars[bar] = { ns.readable(file) and file or nil, r, g, b, ns.readable(a) and a or 1 }
    end
    bar:SetStatusBarTexture(WHITE)
    bar:SetStatusBarColor(host:Color(token))
end

-- A themed background with a 1 px border behind a game frame: a frame of
-- Fettle's, a child of the game frame's parent at the parent's level (so
-- it draws under the game frame, one level up), anchored around it by
-- inset px. It shows and hides with the parent. bg and edge: theme tokens.
function Style:Backdrop(target, parent, inset, bg, edge)
    if not ns.Plain(target) or not ns.Plain(parent) then return end
    local f = self.backdrops[target]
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
    f:Show()
    return f
end

-- Give the game's look back: every font, colour, alpha and bar as it was,
-- and Fettle's backdrops hidden.
function Style:RestoreAll()
    for fs, file in pairs(self.fonts) do
        local _, size, flags = fs:GetFont()
        if ns.readable(size) then fs:SetFont(file, size, flags or "") end
        self.fonts[fs] = nil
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
        if b[1] then bar:SetStatusBarTexture(b[1]) end
        bar:SetStatusBarColor(b[2], b[3], b[4], b[5])
        self.bars[bar] = nil
    end
    for _, f in pairs(self.backdrops) do f:Hide() end
end

-- Is anything restyled now? (Tests, and a skin that wants to know.)
function Style:IsEmpty()
    return next(self.fonts) == nil and next(self.colours) == nil and next(self.alphas) == nil
        and next(self.bars) == nil
end
