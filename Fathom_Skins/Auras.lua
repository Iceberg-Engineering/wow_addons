-- Fathom_Skins: your buffs and debuffs (roadmap 2.9). The game's own buff
-- and debuff icons in Fathom's look, never icons of Fathom's: on WoW
-- Forever every aura call from addon code errors in combat and the
-- UNIT_AURA payload is secret, and there is no secure aura header
-- (DESIGN.md, "Probe findings"), so only the game's own code can show
-- auras in a fight. Out of combat Fathom restyles the game's buttons; in
-- combat the game fills them in, and Fathom's look stays on them.
--
-- The game's frames (Blizzard_BuffFrame, Gethe/wow-ui-source branches
-- forever and live, 2026-11-24): BuffFrame and DebuffFrame, each an
-- AuraFrameEditModeTemplate (an Edit Mode system: where it sits, its icon
-- size, wrap, direction, padding, opacity and when it shows are Edit
-- Mode's). AuraFrameMixin:AuraFrame_OnLoad makes all its buttons at once
-- (BUFF_MAX_DISPLAY 32 and DEBUFF_MAX_DISPLAY 16, AuraButtonTemplate, in
-- self.AuraContainer) and lists them in self.auraFrames, followed on the
-- debuff frame by six private aura anchors (isAuraAnchor: frames the
-- game's secure code draws in, left alone). No pool: the same buttons are
-- filled in again on every update (AuraButtonMixin:Update). A button
-- (AuraButtonArtTemplate) has Icon (30 x 30), Duration (GameFontNormal-
-- Small, under the icon), Count (NumberFontNormal), Symbol (the dispel
-- type's letter), DebuffBorder (its colour is the dispel type) and
-- TempEnchantBorder (weapon enchants).
--
-- What changes, per frame, with Fathom's look: each icon's built-in edge
-- trimmed (SetTexCoord), a 1 px line of the theme round it (textures of
-- Fathom's on the button: Style:Edges), and the count, time left and
-- dispel letter in Fathom's fonts at the size the game gives them. The
-- time left keeps the game's own text ("5 m"): a format of Fathom's would
-- need the time left, which is very likely secret in combat on Forever,
-- so it would quietly go back to the game's at the pull (DESIGN.md).
-- What never changes: where the frames are and how big (Edit Mode), the
-- icons themselves, the time's text and colour, the debuff borders'
-- dispel colours and letters, the weapon enchant border, the warning
-- flash of a buff about to run out, tooltips, the collapse button and
-- consolidated buffs, private auras, DeadlyDebuffFrame, and right-click
-- to cancel a buff.
--
-- zhTW: there (SMALLER_AURA_DURATION_FONT_MIN_THRESHOLD set, Blizzard_-
-- FrameXMLUtil/Localization.lua) the button's OnUpdate gives Duration a
-- font object on every frame (BuffFrame.lua:1275-1284), so its font is
-- left as the game's there rather than fought every frame; the count and
-- dispel letter still take Fathom's.
--
-- Hooks, taint and cost. Restyling is done once, out of combat, when the
-- skin is switched on and on theme and profile changes: every button
-- exists from the game's load, so nothing waits for an aura to show. The
-- texture coordinates, fonts and Fathom's lines stay on a button through
-- the game's updates (Update sets the icon's file, the count's text and
-- the borders' shown state, never fonts or texture coordinates). One
-- secure post-hook per frame, set once: TryEditModeUpdateAuraButtons,
-- which in Edit Mode gives the example icons' times the game's font
-- object (DEFAULT_AURA_DURATION_FONT); while Edit Mode is open the hook
-- gives them Fathom's font again. Outside Edit Mode it returns at once.
-- No OnUpdate of Fathom's, nothing per frame, no events of its own but
-- Edit Mode's exit (below). The hook only calls widget methods (SetFont,
-- GetFont) on the game's font strings and IsEditing, and reads fields
-- (Duration, Icon, isAuraAnchor); nothing writes a field on any of the
-- game's frames (what Fathom knows is kept in its own tables), and
-- OnClick, buttonInfo and auraType, which CancelUnitBuff reads, are never
-- touched, so right-click cancels a buff in combat as before. The buttons
-- are plain Buttons (not secure), so Fathom's lines can be made on them
-- at any time.
--
-- Hidden: each frame's one choice is Fathom's look, the game's look or
-- hidden (Which.NO_BOTH over enabled and hideGame, as the quest tracker).
-- Hidden works with the skin's look off: Sync holds the frame under a
-- hidden frame of Fathom's through the core's hider (Fathom.HideGame,
-- Hold), out of combat, and Release puts it back with no /reload. The
-- frame keeps its events, so it is up to date when it comes back. Its
-- code never calls a method on its parent (tests/lib/parents.lua). Taking
-- it off the screen runs its OnHide (EditModeSystemMixin:OnSystemHide,
-- which calls EditModeManagerFrame:ClearSelectedSystem when the frame is
-- selected) as Fathom's; so while Edit Mode is open
-- (EditModeManagerFrame:IsEditModeActive) the hold waits for
-- EventRegistry's "EditMode.Exit", after the game has cleared every
-- selection. It has no OnShow. Its Edit Mode box is a child, so a hidden
-- frame can't be moved in Edit Mode; Edit Mode's own "Visibility:
-- Hidden" is the game's way to hide it and works too. Hiding the debuff
-- frame also hides the private auras the game shows in it (boss
-- mechanics), and the tab says so.
--
-- Classic-style clients (BuffButton1 and friends, no auraFrames list) are
-- left alone: the skin finds no frame there.

local _, ns = ...
local L = ns.L
local host = ns.host
local Skins = ns.Skins
local Which = Fathom.Which

local FRAMES = { buffs = "BuffFrame", debuffs = "DebuffFrame" }
local ORDER = { "buffs", "debuffs" }
-- The share of a spell icon's built-in edge trimmed from each side.
local CROP = 0.08
-- Each frame's choice, read when a setting is missing (never written).
local NONE = {}

local skin
-- Fathom's look on each frame now (kept up to date by Apply).
local look = { buffs = false, debuffs = false }

local function settings() return Skins.Settings(skin) end

-- "fathom", "game" or "none" for one frame (Which.Get with no both).
local function choice(key)
    local s = settings()
    local c = type(s) == "table" and s[key]
    if type(c) ~= "table" then c = NONE end
    if c.enabled then return "fathom" end
    return c.hideGame and "none" or "game"
end

-- The game's frame for buffs or debuffs, when it is the modern one.
local function frameOf(key)
    local f = _G[FRAMES[key]]
    if type(f) == "table" and type(f.GetObjectType) == "function" and type(f.auraFrames) == "table" then
        return f
    end
end

-- fn(button) for each of the frame's aura buttons (not the private aura
-- anchors).
local function eachButton(f, fn)
    for _, b in ipairs(f.auraFrames) do
        if type(b) == "table" and not b.isAuraAnchor and ns.Usable(b) then fn(b) end
    end
end

---------------------------------------------------------------------------
-- The buttons
---------------------------------------------------------------------------

local function styleButton(style, b)
    if not ns.Plain(b) then return end
    if ns.Usable(b.Icon) then
        style:Crop(b.Icon, CROP)
        style:Edges(b, b.Icon, "line2")
    end
    style:Font(b.Count, "bodyBold")
    -- zhTW: the game gives the time a font object every frame (see the
    -- top of the file); left as the game's.
    if not _G.SMALLER_AURA_DURATION_FONT_MIN_THRESHOLD then style:Font(b.Duration, "body") end
    style:Font(b.Symbol, "bodyBold")
end

local function styleFrame(style, f)
    eachButton(f, function(b) styleButton(style, b) end)
end

-- After the game's Edit Mode pass over a frame's buttons: in Edit Mode
-- the example times were given the game's font object; Fathom's again.
local function editModePass(key, f)
    if not look[key] or type(f.IsEditing) ~= "function" or not f:IsEditing() then return end
    styleFrame(skin.style, f)
end

---------------------------------------------------------------------------
-- Hidden: under a hidden frame of Fathom's
---------------------------------------------------------------------------

local hider = Fathom.HideGame.New(host)

-- Is the game's Edit Mode open? (Its manager's own flag.)
local function editing()
    local m = _G.EditModeManagerFrame
    return type(m) == "table" and type(m.IsEditModeActive) == "function" and m:IsEditModeActive() and true or false
end
-- A hold put off while Edit Mode was open: done when it closes.
local waiting = false

-- True while the choice keeps the game's frame hidden (for tests).
function ns.AurasHidden(key)
    local f = frameOf(key)
    return f ~= nil and hider:IsHeld(f)
end

---------------------------------------------------------------------------
-- The skin
---------------------------------------------------------------------------

local function frameChoice(key, label, noun, tip)
    return {
        label = label, tip = tip, noBoth = true, host = host, noun = noun,
        settings = function() return settings()[key] end,
        apply = function() Skins.Refresh(skin) end,
        wasHidden = function() return false end, -- back with no reload
    }
end

local BUFFS = frameChoice("buffs", L["Your buffs"], L["buffs"],
    L["The icons of your buffs and weapon enchants by the minimap. {name}'s gives them a thin border and your theme's fonts. Hidden takes them off the screen; right-click on a buff still cancels it while it shows."])
local DEBUFFS = frameChoice("debuffs", L["Your debuffs"], L["debuffs"],
    L["The icons of your debuffs, under your buffs. {name}'s gives them a thin border and your theme's fonts and keeps the game's dispel colours. Hidden also hides the boss warnings the game shows there (private auras)."])

skin = Skins.Register({
    id = "auras",
    tab = L["Buffs and debuffs"],
    switch = false, -- each frame has its own choice
    options = {
        Which.Entry(BUFFS),
        Which.Entry(DEBUFFS),
        { type = "text", text = L["Where your buffs and debuffs sit, how big their icons are, how many fit in a row and when they show are set in the game's Edit Mode (Buff Frame and Debuff Frame)."] },
        { type = "text", text = L["These are the game's own icons, so they keep working in combat and right-click still cancels a buff: {name} only changes how they look."] },
    },
    addon = "Blizzard_BuffFrame",
    IsLoaded = function() return frameOf("buffs") ~= nil or frameOf("debuffs") ~= nil end,
    Apply = function(self, style)
        -- From the game's look each time, so a frame set to the game's (or
        -- hidden) goes back to it.
        style:RestoreAll()
        for _, key in ipairs(ORDER) do
            local f = frameOf(key)
            look[key] = false
            if f then
                Skins.Hook(self, f, "TryEditModeUpdateAuraButtons", function(frame) editModePass(key, frame) end)
                if choice(key) == "fathom" then
                    look[key] = true
                    styleFrame(style, f)
                end
            end
        end
    end,
    Restore = function()
        look.buffs, look.debuffs = false, false
    end,
    -- At every refresh, the skin on or off: enabled in step with the two
    -- choices, and what is hidden.
    Sync = function()
        local s = settings()
        local on = choice("buffs") == "fathom" or choice("debuffs") == "fathom"
        if s.enabled ~= on then
            s.enabled = on
            Skins.Refresh(skin)
        end
        waiting = false
        for _, key in ipairs(ORDER) do
            local f = frameOf(key)
            if f then
                if choice(key) ~= "none" then
                    hider:Release(f)
                elseif not hider:IsHeld(f) then
                    if editing() then waiting = true else hider:Hold(f) end
                end
            end
        end
    end,
})

-- Edit Mode closed: a hold put off while it was open (Sync again, out of
-- combat).
if EventRegistry and EventRegistry.RegisterCallback then
    EventRegistry:RegisterCallback("EditMode.Exit", function()
        if waiting then Skins.Refresh(skin) end
    end, skin)
end
