-- Fettle_Skins: the error and alert text skin (roadmap 4.11).
--
-- The game's frames, found by name (from the live and forever UI source,
-- 2026-11-24):
--   UIErrorsFrame (Blizzard_UIErrorsFrame): the red error and yellow
--     information text. A MessageFrame (not a ScrollingMessageFrame) whose
--     own font comes from ErrorFont (GameFontNormalLarge, 16), anchored TOP
--     of UIParent at 0, -122. It is not secure, holds no secure frame and
--     is not an Edit Mode system. Two things in the game place it: its
--     OnLoad asks FrameUtil to reparent it when the game's top-level
--     parent changes (SetParentMaintainRenderLayering, which keeps its
--     anchor), and the barbershop (BarberShopMixin:OnShow) saves its first
--     point, sets itself as that top-level parent and anchors the text
--     under its body type buttons; its OnHide clears the top-level parent
--     (ClearAlternateTopLevelParent) and puts the saved point back. The
--     game's DeadlyDebuffFrame is anchored under it in XML, until
--     RaidWarningUtil anchors it under the raid warnings at their first
--     layout;
--   RaidWarningFrame (Blizzard_RaidWarning): raid warnings and, on 12.x,
--     boss emotes and whispers too (RaidBossEmoteFrame no longer exists:
--     they are a message type of the same frame). Its lines are font
--     strings from a pool on the frame (GameFontNormalHuge), handed out
--     again with whatever font they had; the game fades and grows them
--     itself (SetAlpha, SetTextHeight). It is an Edit Mode system frame,
--     so it is never moved. Older clients' fixed strings
--     (RaidWarningFrameSlot1 and 2, RaidBossEmoteFrameSlot1 and 2, in
--     RaidWarningFrame and RaidBossEmoteFrame) are found by name;
--   the alert toasts (Blizzard_FrameXML AlertFrames and
--     AlertFrameSystems): achievements, loot won, new mounts, Battle.net,
--     voice chat, Delves and the rest, each system a pool of frames from
--     its own template, shown through the global
--     AlertFrame_ShowNewAlert(frame).
--
-- Each of the three has the choice every frame Fettle covers has (DESIGN,
-- Skins): Fettle's look, the game's, or hidden (Which.NO_BOTH, stored as
-- enabled and hideGame per frame). The skin is on while any of them is
-- Fettle's (Sync keeps enabled in step), so there is no separate switch.
-- Fettle's look: the error text takes the theme's bold face and can be
-- moved up or down from its place; raid warning and boss emote lines take
-- the heading face; each toast's text takes the body face. Sizes and
-- colours stay the game's (red errors, yellow information, raid warning
-- and quality colours mean something), and so does the toasts' art (each
-- of some forty templates draws its own shaped art). Hidden: SetAlpha(0)
-- on UIErrorsFrame, on RaidWarningFrame (and RaidBossEmoteFrame), and on
-- each toast as it shows (with its mouse off, so a hidden toast can't be
-- clicked); each given back as the template's alpha 1 (and the toast's
-- mouse on) only where Fettle faded it, so another addon's alpha is left
-- alone. Hiding works whether or not anything is Fettle's: it is done in
-- Sync and in a toast hook of its own, never through the skin's Apply.
-- No CVar hides these, and no event is unregistered: the game still plays
-- its error and raid warning sounds, and other addons may still add lines.
--
-- Message text is never read: in 12.x it can be secret, so nothing here
-- reads, compares or measures a message, a line or a toast's text. Only
-- fonts, the error frame's anchor and alphas (and a hidden toast's mouse)
-- are set, and no field is written on a game frame.
--
-- Taint and hooks: the error frame is styled and moved out of combat when
-- the skin applies (its font is the frame's own, so nothing the game does
-- later resets it, and no hook is needed there). It is never moved while
-- another frame is the game's top-level parent (the barbershop, which
-- moves it itself, the house editor, the report frame): then a secure
-- post-hook on the global ClearAlternateTopLevelParent (the barbershop's
-- OnHide calls it by name, before putting its saved point back) asks for
-- the move again on the next frame, out of combat. Two more secure
-- post-hooks, each checked against the source to be called through the
-- hooked reference at call time: RaidWarningFrame:AddMessage (the frame's
-- OnEvent calls self:AddMessage, and RaidWarningUtil.AddMessage calls
-- RaidWarningFrame:AddMessage), which gives a pooled line the face after
-- the game has set it up; and the global AlertFrame_ShowNewAlert (the
-- alert container's AddAlertFrame calls it by its global name) for each
-- toast shown, new or reused. They run after the game's code has finished
-- and may run in combat: they only ask frames for their regions and
-- children and call SetFont, SetAlpha and EnableMouse on frames that
-- aren't explicitly protected (EnableMouse only out of combat on a toast
-- that holds a protected frame), and C_Timer.After.

local _, ns = ...
local L = ns.L
local host = ns.host
local Skins = ns.Skins
local Which = Fettle.Which

-- UIErrorsFrame.xml: anchored TOP of its parent (UIParent) at 0, -122.
local HOME_Y = -122
-- How far the error text may move: down to well past the middle of the
-- smallest screen (768 high), up to 12 px under the top edge (it is 60
-- high and anchored by its top).
local MOVE_MIN, MOVE_MAX = -400, 110
-- Older clients' fixed raid warning and boss emote lines and frames.
local SLOTS = { "RaidWarningFrameSlot1", "RaidWarningFrameSlot2", "RaidBossEmoteFrameSlot1", "RaidBossEmoteFrameSlot2" }
local RAID_FRAMES = { "RaidWarningFrame", "RaidBossEmoteFrame" }
-- Each frame's choice, read when a setting is missing (never written).
local NONE = {}

local function widget(name)
    local f = _G[name]
    if type(f) == "table" and type(f.GetObjectType) == "function" then return f end
end

local skin
-- Toasts seen (shown at least once), so a theme or choice change reaches
-- those still on screen; and the frames Fettle faded. Both keyed by the
-- game's frames, in tables of Fettle's.
local toasts = setmetatable({}, { __mode = "k" })
local faded = setmetatable({}, { __mode = "k" })
local moved = false   -- the error frame anchored by Fettle
local pending = false -- a move that waits for the game's top-level parent
local hooked = false  -- the toast and top-level parent hooks

local function settings() return Skins.Settings(skin) end

-- "fettle", "game" or "none" for one of the three (as Which.Get with no
-- both: Fettle's when enabled, hidden when the game's is hidden).
local function choice(key)
    local s = settings()
    local c = type(s) == "table" and s[key]
    if type(c) ~= "table" then c = NONE end
    if c.enabled then return "fettle" end
    return c.hideGame and "none" or "game"
end

local function clamp(v, lo, hi)
    v = tonumber(v)
    if not v then return 0 end
    return math.max(lo, math.min(hi, v))
end

-- Fade a game frame out, or give back the template's alpha where Fettle
-- faded it. mouse: also take its mouse away (a toast).
local function fade(f, out, mouse)
    if out then
        if not ns.Plain(f) then return end
        f:SetAlpha(0)
        if mouse and not ns.Locked(f) then f:EnableMouse(false) end
        faded[f] = true
    elseif faded[f] then
        f:SetAlpha(1)
        if mouse and not ns.Locked(f) then f:EnableMouse(true) end
        faded[f] = nil
    end
end

---------------------------------------------------------------------------
-- The error text
---------------------------------------------------------------------------

-- Another frame is the game's top-level parent (the barbershop has moved
-- the error text under its own buttons, and will put its point back).
local function away(f)
    local get = _G.GetAppropriateTopLevelParent
    local top = type(get) == "function" and get()
    return (top and top ~= UIParent) or f:GetParent() ~= UIParent
end

-- Put the error frame y px above (or below) its place in the template.
-- Only from Apply and Restore (and after the top-level parent comes
-- back), which run out of combat, so even a frame another addon's secure
-- frame is anchored to (implicitly protected) is moved only when that is
-- allowed.
local function place(f, y)
    if not ns.Plain(f) then return end
    if away(f) then
        pending = true
        return
    end
    pending = false
    f:ClearAllPoints()
    f:SetPoint("TOP", UIParent, "TOP", 0, HOME_Y + y)
    moved = y ~= 0
end

local function home()
    local f = widget("UIErrorsFrame")
    if f and (moved or pending) then place(f, 0) end
end

local function errors(style)
    local f = widget("UIErrorsFrame")
    if not f or not ns.Plain(f) then return end
    local mine = choice("errors") == "fettle"
    local y = mine and clamp(settings().errorsY, MOVE_MIN, MOVE_MAX) or 0
    if y ~= 0 or moved or pending then place(f, y) end
    if mine then style:Font(f, "bodyBold") end
end

-- The game's top-level parent is back (the barbershop closed): its
-- OnHide puts its saved point back right after this, so the move waits
-- for the next frame, then for the end of combat.
local function parentBack()
    if not pending then return end
    C_Timer.After(0, function()
        if skin.active then
            Skins.Refresh(skin)
        else
            host:RunOutOfCombat(home, "skin.alerts.home")
        end
    end)
end

---------------------------------------------------------------------------
-- Raid warnings and boss emotes
---------------------------------------------------------------------------

-- The heading face on each line of the frame (font strings from its pool,
-- in use or not); a line already done is skipped by the style kit.
local function lines(style, ...)
    for i = 1, select("#", ...) do
        local r = select(i, ...)
        if ns.Usable(r) and r:GetObjectType() == "FontString" then style:Font(r, "head") end
    end
end

local function raid(style)
    local f = widget("RaidWarningFrame")
    if f and ns.Plain(f) then lines(style, f:GetRegions()) end
    for _, name in ipairs(SLOTS) do
        local fs = widget(name)
        if fs then style:Font(fs, "head") end
    end
end

-- After the game has added a line (and so maybe made or reused one).
local function raidAdded(frame)
    if choice("raid") == "fettle" and ns.Plain(frame) then lines(skin.style, frame:GetRegions()) end
end

---------------------------------------------------------------------------
-- Toasts
---------------------------------------------------------------------------

local function toastText(style, ...)
    for i = 1, select("#", ...) do
        local r = select(i, ...)
        if ns.Usable(r) and r:GetObjectType() == "FontString" then style:Font(r, "body") end
    end
end

local function toastParts(style, ...)
    for i = 1, select("#", ...) do
        local c = select(i, ...)
        if ns.Plain(c) then toastText(style, c:GetRegions()) end
    end
end

-- A toast's own text and its parts' (one level down: the loot toast's
-- item, the achievement toast's shield).
local function toast(style, frame)
    if not ns.Plain(frame) then return end
    toastText(style, frame:GetRegions())
    toastParts(style, frame:GetChildren())
end

-- After the game has set a toast up (new or from its pool) and shown it.
-- Hidden works with the skin on or off, so this hook is Fettle's own
-- (set once, protected), not one that only runs while the skin is on.
local function toastShown(frame)
    if not ns.Usable(frame) then return end
    toasts[frame] = true
    local c = choice("toasts")
    fade(frame, c == "none", true)
    if c == "fettle" and skin.active then toast(skin.style, frame) end
end

---------------------------------------------------------------------------
-- The skin
---------------------------------------------------------------------------

local function entry(key, label, tip)
    return Which.Entry({
        label = label, tip = tip, noBoth = true, host = host, noun = label,
        settings = function() return settings()[key] end,
        apply = function() Skins.Refresh(skin) end,
        wasHidden = function() return false end, -- shown again with no reload
    })
end

skin = Skins.Register({
    id = "alerts",
    tab = L["Errors and alerts"],
    switch = false, -- each frame has its own choice
    options = {
        entry("errors", L["Error text"], L["The red and yellow messages in the middle of the screen. Fettle's gives them your theme's font and the height below. Hidden still lets the game play its error sounds."]),
        { type = "slider", label = L["Error text height"], key = "alerts.errorsY", min = MOVE_MIN, max = MOVE_MAX, step = 10, format = "%d" },
        entry("raid", L["Raid warnings and boss emotes"], L["Fettle's gives them your theme's heading font. Hidden also hides boss emotes and whispers, which often tell you what to do next in a fight."]),
        entry("toasts", L["Toasts"], L["Achievements, loot won, new mounts and the like. Fettle's gives their text your theme's font; their pictures stay the game's."]),
    },
    -- The three frames come with the game's interface on every client.
    IsLoaded = function()
        return widget("UIErrorsFrame") ~= nil or widget("RaidWarningFrame") ~= nil or widget("AlertFrame") ~= nil
    end,
    Apply = function(self, style)
        local rw = widget("RaidWarningFrame")
        if rw then Skins.Hook(self, rw, "AddMessage", raidAdded) end
        -- From the game's look each time, so a frame set to the game's (or
        -- hidden) goes back to it.
        style:RestoreAll()
        errors(style)
        if choice("raid") == "fettle" then raid(style) end
        if choice("toasts") == "fettle" then
            for f in pairs(toasts) do toast(style, f) end
        end
    end,
    Restore = function() home() end,
    -- At every refresh, the skin on or off: enabled in step with the three
    -- choices, the hooks hidden needs, and what is hidden.
    Sync = function()
        local s = settings()
        local on = choice("errors") == "fettle" or choice("raid") == "fettle" or choice("toasts") == "fettle"
        if s.enabled ~= on then
            s.enabled = on
            Skins.Refresh(skin)
        end
        if not hooked then
            hooked = true
            if type(_G.AlertFrame_ShowNewAlert) == "function" then
                hooksecurefunc("AlertFrame_ShowNewAlert", function(...) ns.safe(toastShown, ...) end)
            end
            if type(_G.ClearAlternateTopLevelParent) == "function" then
                hooksecurefunc("ClearAlternateTopLevelParent", function() ns.safe(parentBack) end)
            end
        end
        local f = widget("UIErrorsFrame")
        if f then fade(f, choice("errors") == "none") end
        for _, name in ipairs(RAID_FRAMES) do
            f = widget(name)
            if f then fade(f, choice("raid") == "none") end
        end
        local hide = choice("toasts") == "none"
        for t in pairs(toasts) do fade(t, hide, true) end
    end,
})
