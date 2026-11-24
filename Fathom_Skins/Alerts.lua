-- Fathom_Skins: the error and alert text skin (roadmap 4.11).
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
-- Each of the three has the choice every frame Fathom covers has (DESIGN,
-- Skins): Fathom's look, the game's, or hidden (Which.NO_BOTH, stored as
-- enabled and hideGame per frame). The skin is on while any of them is
-- Fathom's (Sync keeps enabled in step), so there is no separate switch.
-- Fathom's look: the error text takes the theme's bold face and can be
-- moved up or down from its place; raid warning and boss emote lines take
-- the heading face; each toast's text takes the body face. Sizes and
-- colours stay the game's (red errors, yellow information, raid warning
-- and quality colours mean something), and so does the toasts' art (each
-- of some forty templates draws its own shaped art). Hidden: SetAlpha(0)
-- on UIErrorsFrame, on RaidWarningFrame (and RaidBossEmoteFrame), and on
-- each toast as it shows; each given back only where Fathom faded it, so
-- another addon's alpha is left alone: the frames the alpha they had
-- before (R4-S4), a toast the template's 1 (its own animations may be
-- half way when it is faded). The raid
-- frame's Edit Mode box ignores its parent's alpha, so a hidden raid frame
-- can still be moved in Edit Mode (R4.2). A toast
-- plays Alpha animations on itself (animIn, waitAndAnimOut, from the
-- template, with no childKey) that would draw it over its own alpha, so a
-- hidden toast's own Alpha animations are held at 0 (SetFromAlpha and
-- SetToAlpha, the template's values recorded once and given back when
-- the toast shows again not hidden); it still plays them and hides itself
-- at the end, so its queue moves on. Its mouse is turned off too, and its
-- children's (reward icons have tooltips of their own) (so it
-- can't be clicked), and given back as it was; under the cursor too,
-- where the game waits for OnLeave to fade it out, so Fathom starts that
-- fade itself with the call OnLeave makes (AlertFrame_ResumeOutAnimation,
-- in and out of combat; R4-S2). Private
-- aura warnings (PrivateRaidBossEmoteFrameAnchor, a child of UIParent)
-- still show with raid warnings hidden. Hiding works whether or not anything is Fathom's: it is done in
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
-- children (and a toast for its animation groups) and call SetFont,
-- SetAlpha, EnableMouse and the Alpha animations' SetFromAlpha and
-- SetToAlpha on frames that aren't explicitly protected (EnableMouse only
-- out of combat on a toast that holds a protected frame), and
-- C_Timer.After. The game's AlertFrame_ResumeOutAnimation (SetStartDelay
-- and Play on the toast's waitAndAnimOut, no field written) is called in
-- and out of combat, never on a toast holding a protected frame in
-- combat.

local _, ns = ...
local L = ns.L
local host = ns.host
local Skins = ns.Skins
local Which = Fathom.Which

-- UIErrorsFrame.xml: anchored TOP of its parent (UIParent) at 0, -122.
local HOME_Y = -122
-- How far the error text may move (Setup.lua, ns.LIMITS).
local MOVE_MIN, MOVE_MAX = ns.LIMITS["alerts.errorsY"][1], ns.LIMITS["alerts.errorsY"][2]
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
-- those still on screen; and the frames Fathom faded. Both keyed by the
-- game's frames, in tables of Fathom's (faded: the alpha to give back).
local toasts = setmetatable({}, { __mode = "k" })
local faded = setmetatable({}, { __mode = "k" })
-- A hidden toast's own Alpha animations, found once per toast; the from
-- and to alphas each had in the game's template, recorded once; the
-- toasts whose animations Fathom holds at 0; and whether a toast's mouse
-- was on before Fathom took it.
local anims = setmetatable({}, { __mode = "k" })
local fromTo = setmetatable({}, { __mode = "k" })
local held = setmetatable({}, { __mode = "k" })
local mice = setmetatable({}, { __mode = "k" })
local moved = false   -- the error frame anchored by Fathom
local pending = false -- a move that waits for the game's top-level parent
local hooked = false  -- the toast and top-level parent hooks

local function settings() return Skins.Settings(skin) end

-- "fathom", "game" or "none" for one of the three (as Which.Get with no
-- both: Fathom's when enabled, hidden when the game's is hidden).
local function choice(key)
    local s = settings()
    local c = type(s) == "table" and s[key]
    if type(c) ~= "table" then c = NONE end
    if c.enabled then return "fathom" end
    return c.hideGame and "none" or "game"
end

local function clamp(v, lo, hi)
    v = tonumber(v)
    if not v then return 0 end
    return math.max(lo, math.min(hi, v))
end

-- Fade a game frame out, or give back where Fathom faded it the alpha it
-- had before (another addon's, a fader's, may not be 1; R4-S4), recorded
-- the first time, when readable; only while it is still at 0, so an alpha
-- set since by someone else stays. rest: the alpha to give back instead,
-- for a toast, whose own animations may be half way through when it is
-- faded (the template's 1).
local function fade(f, out, rest)
    if out then
        if not ns.Plain(f) then return end
        if faded[f] == nil then
            local a = rest
            if a == nil then
                a = f:GetAlpha()
                if not (ns.readable(a) and type(a) == "number") then a = 1 end
            end
            faded[f] = a
        end
        f:SetAlpha(0)
    elseif faded[f] ~= nil then
        -- Only while it is still at Fathom's 0: an alpha another addon
        -- set since (or one that can't be read) is left alone.
        local now = f:GetAlpha()
        if ns.readable(now) and now == 0 then f:SetAlpha(faded[f]) end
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
    local mine = choice("errors") == "fathom"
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
    if choice("raid") == "fathom" and ns.Plain(frame) then lines(skin.style, frame:GetRegions()) end
end

-- Hidden raid warnings: the frame faded. Its Edit Mode box (Selection,
-- EditModeSystemSelectionBaseTemplate) sets ignoreParentAlpha, so it is
-- never faded with the frame and Edit Mode can still show and move it;
-- nothing needs to change for Edit Mode (R4.2). Fading the lines instead
-- would not last: the game sets each line's alpha itself on every frame
-- while it fades in, holds and fades out (FadingFrame_OnUpdate).
local function raidShown()
    local hide = choice("raid") == "none"
    for _, name in ipairs(RAID_FRAMES) do
        local f = widget(name)
        if f then fade(f, hide) end
    end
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

-- A toast's Alpha animations that animate the toast itself (animIn and
-- waitAndAnimOut have no childKey). Those on a part (by childKey) are
-- left alone: the part draws under the toast's alpha.
local function ownAlphas(list, frame, ...)
    for i = 1, select("#", ...) do
        local a = select(i, ...)
        if type(a) == "table" and type(a.GetObjectType) == "function" and a:GetObjectType() == "Alpha"
            and type(a.SetFromAlpha) == "function" and type(a.SetToAlpha) == "function" then
            local target = type(a.GetTarget) == "function" and a:GetTarget() or frame
            if target == frame then list[#list + 1] = a end
        end
    end
end

local function ownGroups(list, frame, ...)
    for i = 1, select("#", ...) do
        local g = select(i, ...)
        if type(g) == "table" and type(g.GetAnimations) == "function" then ownAlphas(list, frame, g:GetAnimations()) end
    end
end

local function alphaAnims(frame)
    local list = anims[frame]
    if not list then
        list = {}
        if type(frame.GetAnimationGroups) == "function" then ownGroups(list, frame, frame:GetAnimationGroups()) end
        anims[frame] = list
    end
    return list
end

-- Hold a toast's own Alpha animations at 0 (they would draw it again over
-- its alpha), or give each back the from and to it had.
local function hold(frame, on)
    if on then
        for _, a in ipairs(alphaAnims(frame)) do
            if not fromTo[a] then fromTo[a] = { a:GetFromAlpha(), a:GetToAlpha() } end
            a:SetFromAlpha(0)
            a:SetToAlpha(0)
        end
        held[frame] = true
    elseif held[frame] then
        for _, a in ipairs(anims[frame]) do
            local v = fromTo[a]
            if v then
                a:SetFromAlpha(v[1])
                a:SetToAlpha(v[2])
            end
        end
        held[frame] = nil
    end
end

-- A hidden toast that showed under the cursor: the game held its fade
-- out for OnLeave (AlertFrame_PlayOutroAnimation), which a toast with its
-- mouse off never gets. Fathom starts it as that OnLeave would, through
-- the game's own AlertFrame_ResumeOutAnimation (the outro after 1 s), at
-- once, in combat too: it only asks the toast ManagesOwnOutroAnimation
-- and calls SetStartDelay and Play on its waitAndAnimOut (no field
-- written, nothing restricted), and mouse() never gets here for a
-- protected toast in combat (ns.Locked). One whose outro already plays
-- (shown again from its pool, the game's own fade under way) is left
-- alone.
local function over(f)
    local o = f:IsMouseOver()
    return ns.readable(o) and o and true or false
end
-- Its outro (waitAndAnimOut, AlertFrameTemplate's) playing, or none.
local function fading(f)
    local out = f.waitAndAnimOut
    if type(out) ~= "table" or type(out.IsPlaying) ~= "function" then return true end
    return out:IsPlaying() and true or false
end
local function outro(frame)
    local resume = _G.AlertFrame_ResumeOutAnimation
    if type(resume) == "function" then resume(frame) end
end

-- Take a hidden toast's mouse away, so it can't be clicked (a left-click
-- opens its window, a right-click dismisses it), or give back what it
-- had. Not in combat on a toast holding a protected frame. Under the
-- cursor too (R4-S2): the game then waits for OnLeave to fade it out,
-- so Fathom starts that fade itself.
-- One frame's mouse taken (its old state kept) or given back.
local function mouseOf(f, off)
    if off then
        if mice[f] == nil then
            mice[f] = f:IsMouseEnabled() and true or false
            f:EnableMouse(false)
        end
    elseif mice[f] ~= nil then
        f:EnableMouse(mice[f])
        mice[f] = nil
    end
end
-- The toast's own buttons: reward icons (DungeonCompletionAlertFrame-
-- RewardTemplate and those inheriting it, made by the toast's set up as
-- children of the toast) have an OnEnter of their own, so they take the
-- mouse whatever the toast's is and would show their tooltips over a
-- hidden toast (4.11 review). Walked without making a table.
local function children(off, child, ...)
    if child == nil then return end
    if ns.Plain(child) and not ns.Locked(child) and type(child.EnableMouse) == "function" then mouseOf(child, off) end
    return children(off, ...)
end
local function mouse(frame, off)
    if ns.Locked(frame) then return end
    mouseOf(frame, off)
    children(off, frame:GetChildren())
    -- (Also a toast whose mouse Fathom took at an earlier showing,
    -- shown again from its pool under the cursor.)
    if off and frame:IsShown() and over(frame) and not fading(frame) then outro(frame) end
end

-- Hide a toast (alpha 0, its own alpha animations held at 0, its mouse
-- off), or give back what Fathom changed. It still plays its animations,
-- and hides itself when waitAndAnimOut finishes, so its queue moves on.
local function fadeToast(frame, out)
    if out and not ns.Plain(frame) then return end
    fade(frame, out, 1)
    hold(frame, out)
    mouse(frame, out)
end

-- After the game has set a toast up (new or from its pool) and shown it.
-- Hidden works with the skin on or off, so this hook is Fathom's own
-- (set once, protected), not one that only runs while the skin is on.
local function toastShown(frame)
    if not ns.Usable(frame) then return end
    toasts[frame] = true
    local c = choice("toasts")
    fadeToast(frame, c == "none")
    if c == "fathom" and skin.active then toast(skin.style, frame) end
end

---------------------------------------------------------------------------
-- The skin
---------------------------------------------------------------------------

local function frameChoice(key, label, tip)
    return {
        label = label, tip = tip, noBoth = true, host = host, noun = label,
        settings = function() return settings()[key] end,
        apply = function() Skins.Refresh(skin) end,
        wasHidden = function() return false end, -- shown again with no reload
    }
end
local function entry(key, label, tip) return Which.Entry(frameChoice(key, label, tip)) end
local ERRORS = frameChoice("errors", L["Error text"], L["The red and yellow messages in the middle of the screen. {name}'s gives them your theme's font and moves them up or down by the position below. Hidden still lets the game play its error sounds."])

skin = Skins.Register({
    id = "alerts",
    tab = L["Errors and alerts"],
    switch = false, -- each frame has its own choice
    options = {
        Which.Entry(ERRORS),
        -- Where the text sits, not its size (R4-U8). Only Fathom's moves it.
        Which.Needs(ERRORS, { type = "slider", label = L["Error text position (up/down)"], key = "alerts.errorsY",
            min = MOVE_MIN, max = MOVE_MAX, step = 10, format = "%d",
            tip = L["Moves the error text up (more) or down (less), in pixels. At 0 it sits where the game puts it."] }),
        entry("raid", L["Raid warnings and boss emotes"], L["{name}'s gives them your theme's heading font. Hidden also hides boss emotes and whispers, which often tell you what to do next in a fight. Private aura warnings still show."]),
        entry("toasts", L["Toasts"], L["Achievements, loot won, new mounts and the like. {name}'s gives their text your theme's font; their pictures stay the game's."]),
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
        if choice("raid") == "fathom" then raid(style) end
        if choice("toasts") == "fathom" then
            for f in pairs(toasts) do toast(style, f) end
        end
    end,
    Restore = function() home() end,
    -- At every refresh, the skin on or off: enabled in step with the three
    -- choices, the hooks hidden needs, and what is hidden.
    Sync = function()
        local s = settings()
        local on = choice("errors") == "fathom" or choice("raid") == "fathom" or choice("toasts") == "fathom"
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
        raidShown()
        local hide = choice("toasts") == "none"
        for t in pairs(toasts) do fadeToast(t, hide) end
    end,
})
