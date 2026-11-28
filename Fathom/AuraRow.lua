-- Fathom core: rows of buffs and debuffs on Fathom's own frames (roadmap
-- 2.14 target and focus; 3.4 party and raid builds on it). Modules reach it
-- as Fathom.AuraRow. Plan: AURAS-PLAN.md; design: docs/fathom/DESIGN.md,
-- "Target and focus auras".
--
-- WoW Forever ships the game's own aura container for addons
-- (Blizzard_AuraContainer): CreateFrame("AuraContainer", nil, parent,
-- "CustomAuraContainerTemplate"). The game's secure code reads the auras,
-- picks the buttons and lays them out, from UNIT_AURA, in combat too.
-- Fathom only configures it (SetUnit, AddAuraGroup with filter strings,
-- the flow layout) and draws each button once, when the container makes
-- it (initializeFrame). Fathom's code never calls an aura API: addon code
-- can't read auras in combat on Forever (Probe findings).
--
--   AuraRow.Available()        true, or false and why (no template, no
--                              C_Secrets): the feature then turns itself
--                              off and its settings say why
--   AuraRow.New(parent, spec)  a handle (below); makes the container
--   AuraRow.Look(opts)         a copy of what the theme gives a button
--   AuraRow.StyleButton(btn, look, group)   draws one button (the
--                              initializeFrame every group shares)
--   AuraRow.Problems()         what the game refused (said once in chat;
--                              /probe lists them)
--
-- spec (plain data, copied; never read from the database later):
--   unit        "target", "focus", "party1", ... ("none": no unit)
--   point       { point, relativeTo, relativePoint, x, y }: where the
--               container sits. Only the container is anchored, to a frame
--               of Fathom's; nothing is ever anchored to the container (its
--               size is secret once a group is added)
--   growth      { h = "RIGHT" | "LEFT", v = "DOWN" | "UP" }: the corner the
--               icons start from and where they flow
--   width       the row width (icons wrap after it); nil: no limit
--   spacing     between icons and rows (default 2)
--   groups      in layout order: { key, filter, max (0 to 10), size,
--               kind = "harmful" | "helpful", stealable (helpful: edge
--               the stealable ones), sort, direction, candidateFilters,
--               enabled, newLine }
--   processAura true or the policy's options: AuraUtil.ProcessAura's
--               classes, for groups using candidateFilters.processedAuraType
--   look        AuraRow.Look(...)
--
-- handle:
--   :SetUnit(unit)    follow another unit (the game's SetUnit does nothing
--                     for the same token)
--   :Refresh()        UpdateAllAuras: a full rebuild at the container's
--                     next frame, for target and focus changes (no
--                     UNIT_AURA comes for those) and a new person behind a
--                     group token
--   :Apply(spec)      filters, counts, sizes, layout and place, at once
--                     (container calls, no button touched); groups added
--                     the first time they are enabled, out of combat
--   :Restyle(look)    the buttons' look (size, fonts, theme line, time
--                     text): only while the game lets addon code touch
--                     them (C_Secrets.ShouldAurasBeSecret() false, never in
--                     combat); otherwise kept and done once it can
--   :SetShown(on)     off: every group and slot disabled, the container
--                     disabled (its events dropped) and hidden
--   :AddDispelSlot(key, filter, cover)   one button over a whole frame
--                     that shows while a matching aura is up, edged in its
--                     dispel colour (3.4's highlight); out of combat
--   :SetSlot(key, on, filter)   a slot on or off and its filter (container
--                     calls: in combat too); a slot whose mouse the game
--                     wouldn't turn off stays off
--
-- Buttons (the container's, CustomAuraButtonTemplate) get no Lua fields:
-- what Fathom made on each is kept in a table of its own here. The
-- container gets none either: its state lives in the handle.
--
-- Combat. Making a container, adding a group (10 buttons at once) and
-- placing the container wait until combat ends (the core's combat queue).
-- Every group keeps at most 10 icons, the first batch the container makes,
-- so no button is ever made in combat. SetUnit, UpdateAllAuras and the
-- group setters are the container's inbound calls, which the game runs in
-- its own secure code; they work in combat, confirmed in game (DESIGN.md,
-- "Probe findings", 2026-11-25: made, SetUnit, UpdateAllAuras, Apply,
-- SetShown and Refresh in combat, no refused button step). The buttons
-- are forbidden objects to addon code in combat.

local _, ns = ...

local AuraRow = {}
ns.AuraRow = AuraRow

local TEMPLATE = "CustomAuraContainerTemplate"
AuraRow.TEMPLATE = TEMPLATE
-- The container makes buttons 10 at a time (CustomAuraContainerConstants.
-- FrameCreationBatchSize) and the first 10 when a group is added: a group
-- of at most 10 never makes one later (in combat).
AuraRow.MAX = 10
local WHITE = "Interface\\Buttons\\WHITE8x8"
-- The icon's own border trimmed off, as Fathom's action buttons do.
local TRIM = { 0.08, 0.92, 0.08, 0.92 }

---------------------------------------------------------------------------
-- Is it there?
---------------------------------------------------------------------------

local available, why
function AuraRow.Available()
    if available ~= nil then return available, why end
    available, why = false, nil
    local xml = _G.C_XMLUtil
    if not (xml and xml.GetTemplateInfo) then
        why = ns.L["This game version has no aura container for addons."]
    else
        local ok, info = pcall(xml.GetTemplateInfo, TEMPLATE)
        if not ok or info == nil then
            why = ns.L["This game version has no aura container for addons."]
        elseif not (C_Secrets and C_Secrets.ShouldAurasBeSecret) then
            why = ns.L["This game version can't say when buffs and debuffs are hidden from addons."]
        else
            available = true
        end
    end
    return available, why
end
-- Tests: forget the answer.
function AuraRow.Forget() available, why = nil, nil end

-- May addon code touch the buttons now? Never in combat; out of combat
-- only while the game doesn't keep auras secret (each button is closed to
-- addon code then: DenyTaintedAccessWhenAurasAreSecret). An answer that
-- errors or is secret counts as no.
local function canTouch()
    if InCombatLockdown() then return false end
    local ok, secret = pcall(C_Secrets.ShouldAurasBeSecret)
    return ok and secret == false -- secret-ok: a secret never equals false
end
AuraRow.CanTouch = canTouch

---------------------------------------------------------------------------
-- Problems, said once
---------------------------------------------------------------------------

-- A step the game refused: [what] = the first error. initializeFrame runs
-- through securecallfunction, which would swallow an error, so every step
-- runs under pcall and lands here; the first problem is said in chat once
-- per session, and /probe lists them all (AuraRow.Problems).
local problems, said = {}, false
local function report(what, err)
    if problems[what] then return end
    problems[what] = tostring(err or "refused"):gsub("^.-:%d+: ", ""):sub(1, 160)
    if not said then
        said = true
        ns.Print(ns.L["Buffs and debuffs: the game refused %s (%s). /probe says more."]:format(what, problems[what]))
    end
end
AuraRow.Report = report
function AuraRow.Problems() return problems end

-- Runs one call on a button or region, reporting a refusal. True when it
-- worked.
local function step(what, fn, ...)
    local ok, err = pcall(fn, ...)
    if not ok then report(what, err) end
    return ok
end

---------------------------------------------------------------------------
-- The look
---------------------------------------------------------------------------

-- What a button needs from the theme, copied (so a button never reads the
-- database or the theme later). opts: time (show the time left, default
-- true), tooltipInCombat (default true), motion (the icons take the
-- pointer, for their tooltip; default true. Off: no aura tooltip, the
-- pointer stays on the frame under them. @mouseover macros reach the unit
-- either way on party frames, in game: Linus 2026-11-25).
function AuraRow.Look(opts)
    opts = opts or {}
    local t = ns.theme or ns.Themes.builtin.raidsage
    local function c(name)
        local v = t[name] or { 1, 1, 1, 1 }
        return { v[1], v[2], v[3], v[4] or 1 }
    end
    return {
        edge = tonumber(t.edge) or 1,
        line = c("line2"), back = c("surface"), text = c("text"),
        scale = ns.Themes.FrameText(),
        time = opts.time ~= false,
        tooltipInCombat = opts.tooltipInCombat ~= false,
        motion = opts.motion ~= false,
    }
end

-- A font on a font string: the theme's font at size times the frame text
-- size, as Host:SetFont does. Always before any text is set.
local function font(fs, look, which, size)
    ns.Themes.SetFont(fs, which, math.max(6, math.floor(size * (look.scale or 1) + 0.5)), "OUTLINE")
end

-- What Fathom made on each button: [button] = { back, edge, icon, cd,
-- count, time, letter, timeShown, slot }. Weak keys: the container owns
-- its buttons.
local parts = setmetatable({}, { __mode = "k" })
AuraRow.parts = parts -- tests

local function DispelStyle(name)
    local e = Enum and Enum.CustomAuraButtonDispelTypeTextureStyle
    return e and e[name]
end

-- The time left's colour, through the duration text binding's options:
-- once handed over, the font string's colour is a secret aspect
-- (CustomAuraButton.lua: SetDurationText), so addon code never sets it
-- again. A one-point colour curve over the remaining time; nil (the
-- colour it had when handed over) where the client can't make one.
local function timeOptions(look)
    local ok, opts = pcall(function()
        local curve = C_CurveUtil.CreateColorCurve()
        curve:AddPoint(0, CreateColor(look.text[1], look.text[2], look.text[3], 1))
        return { textColor = { curve = curve, property = Enum.DurationTextBindingProperty.RemainingDuration } }
    end)
    return ok and opts or nil
end

-- Size, fonts and the line colour (again on Restyle). Never sets text:
-- the container does. The time left's colour goes with its binding
-- (timeText), never SetTextColor after hand-over.
local function paint(btn, p, look, size)
    btn:SetSize(size, size)
    local edge = look.edge
    p.back:SetVertexColor(look.line[1], look.line[2], look.line[3], look.line[4])
    p.icon:ClearAllPoints()
    p.icon:SetPoint("TOPLEFT", edge, -edge)
    p.icon:SetPoint("BOTTOMRIGHT", -edge, edge)
    font(p.count, look, "bodyBold", math.max(8, size * 0.45))
    p.count:SetTextColor(look.text[1], look.text[2], look.text[3]) -- count: Text and Shown aspects only
    if p.time then font(p.time, look, "body", math.max(7, size * 0.36)) end
    if p.letter then font(p.letter, look, "bodyBold", math.max(8, size * 0.4)) end
end

-- The time left on or off. On: made the first time (inside the icon, at
-- its bottom, so it never reaches the next row), coloured and handed to
-- the container's duration text binding. Off: the binding let go
-- (ClearDurationText leaves the last text behind) and the text hidden
-- (Shown is not one of its secret aspects).
local function newTime(btn, p, look)
    p.time = p.cd:CreateFontString(nil, "OVERLAY")
    p.time:SetPoint("BOTTOM", p.icon, "BOTTOM", 0, 1)
    font(p.time, look, "body", math.max(7, (btn:GetWidth() or 18) * 0.36))
    p.time:SetTextColor(look.text[1], look.text[2], look.text[3]) -- before the hand-over only
end

local function timeText(btn, p, look)
    local on = look.time
    if on and not p.time then newTime(btn, p, look) end
    if not p.time then return end
    if on then
        p.time:Show()
        step("SetDurationText", btn.SetDurationText, btn, p.time, timeOptions(look))
    elseif p.timeShown then
        step("ClearDurationText", btn.ClearDurationText, btn)
        p.time:Hide()
    end
    p.timeShown = on
end

-- One button, drawn once. group: { size, kind = "harmful" | "helpful",
-- stealable }. Mouse clicks go through (click-casting and targeting on the
-- frame under it still work); hovering shows the game's aura tooltip.
-- Each hand-over runs on its own, so one refusal leaves the rest working,
-- and is reported (securecallfunction would hide it).
function AuraRow.StyleButton(btn, look, group)
    local p = {}
    -- The theme line: a square behind the icon, showing around it.
    p.back = btn:CreateTexture(nil, "BACKGROUND")
    p.back:SetTexture(WHITE)
    p.back:SetAllPoints()
    -- The dispel colour over the line (the game's colours for the type,
    -- PreserveAsset: Fathom's texture, tinted), only for a debuff with a
    -- dispel type, or (helpful rows) a buff you can steal.
    p.edge = btn:CreateTexture(nil, "BORDER")
    p.edge:SetTexture(WHITE)
    p.edge:SetAllPoints()
    p.edge:Hide()
    p.icon = btn:CreateTexture(nil, "ARTWORK")
    p.icon:SetTexCoord(TRIM[1], TRIM[2], TRIM[3], TRIM[4])
    p.cd = CreateFrame("Cooldown", nil, btn, "CooldownFrameTemplate")
    p.cd:SetAllPoints(p.icon)
    p.cd:SetReverse(true)
    p.cd:SetDrawEdge(false)
    p.cd:SetHideCountdownNumbers(true)
    -- Texts on the cooldown, above its swipe (no frame of their own).
    p.count = p.cd:CreateFontString(nil, "OVERLAY")
    p.count:SetPoint("TOPRIGHT", p.icon, "TOPRIGHT", 1, 0)
    if group.kind == "harmful" then
        p.letter = p.cd:CreateFontString(nil, "OVERLAY")
        p.letter:SetPoint("TOPLEFT", p.icon, "TOPLEFT", 1, -1)
    end
    paint(btn, p, look, group.size)
    -- The time text now, while the cooldown is still Fathom's alone; with
    -- time left off it is made later, only if switched on.
    if look.time then newTime(btn, p, look) end
    parts[btn] = p

    step("SetIcon", btn.SetIcon, btn, p.icon)
    step("SetDurationCooldown", btn.SetDurationCooldown, btn, p.cd)
    step("SetApplicationCount", btn.SetApplicationCount, btn, p.count)
    local style = DispelStyle("PreserveAsset")
    if style ~= nil then
        local opts = { style = style }
        if group.kind == "helpful" then
            if not group.stealable then opts = nil else
                opts.showWhenHarmful, opts.showWhenHelpful = false, true
                local f = Enum.CustomAuraButtonDispelTypeStealableFilter
                opts.stealableFilter = f and f.Stealable
            end
        end
        if opts then step("AddDispelTypeTexture", btn.AddDispelTypeTexture, btn, p.edge, opts) end
    end
    -- The dispel type's letter while the game's colour-blind mode is on
    -- (the game's AuraUtil.SetAuraSymbol, as ColourBlind.DispelSymbol).
    if p.letter then step("SetDispelTypeText", btn.SetDispelTypeText, btn, p.letter) end
    p.timeShown = false
    timeText(btn, p, look)
    if not look.tooltipInCombat then step("SetHideTooltipInCombat", btn.SetHideTooltipInCombat, btn, true) end
    -- Clicks pass through to the frame below; the tooltip stays (motion).
    step("SetMouseClickEnabled", btn.SetMouseClickEnabled, btn, false)
    if not look.motion then step("SetMouseMotionEnabled", btn.SetMouseMotionEnabled, btn, false) end
    return p
end

---------------------------------------------------------------------------
-- The handle
---------------------------------------------------------------------------

local Row = {}
Row.__index = Row

-- Plain data copied; a frame (a table with a metatable: the point's
-- relativeTo) is kept as it is.
local function copy(t)
    if type(t) ~= "table" or getmetatable(t) ~= nil then return t end
    local out = {}
    for k, v in pairs(t) do out[k] = copy(v) end
    return out
end

local function anchorPoint(growth)
    return ((growth.v == "UP") and "BOTTOM" or "TOP") .. ((growth.h == "LEFT") and "RIGHT" or "LEFT")
end
AuraRow.AnchorPoint = anchorPoint

local function clampMax(n)
    n = math.floor(tonumber(n) or 0)
    if n < 0 then return 0 end
    if n > AuraRow.MAX then return AuraRow.MAX end
    return n
end

local function layoutFor(spec, g)
    local s = spec.spacing or 2
    return {
        elementSpacing = s, lineSpacing = s, groupSpacing = s, groupLineSpacing = s,
        forceNewLine = g.newLine == true, elementWidth = g.size, elementHeight = g.size,
        layoutIndex = g.index,
    }
end

local function sortOf(g)
    local m = _G.AuraContainerSortMethod
    local d = _G.AuraContainerSortDirection
    return m and m[g.sort or "Default"], d and d[g.direction or "Normal"]
end

local function groupOn(g) return g.enabled ~= false and clampMax(g.max) > 0 end

-- parent: a frame of Fathom's (the container is its child, so it hides
-- with it and then costs nothing). Out of combat. The handle comes back
-- even when configuring failed (reported), so a caller keeps it and never
-- makes a second container.
function AuraRow.New(parent, spec)
    local self = setmetatable({ parent = parent, groups = {}, slots = {}, made = {}, look = spec.look or AuraRow.Look() }, Row)
    local c = CreateFrame("AuraContainer", nil, parent, TEMPLATE)
    self.container = c
    c:SetFrameLevel(parent:GetFrameLevel() + 5)
    if spec.processAura then
        local policy = _G.CustomAuraContainerAuraProcessingPolicy
        if policy then
            step("SetAuraProcessingPolicy", c.SetAuraProcessingPolicy, c, policy.ProcessAura,
                type(spec.processAura) == "table" and copy(spec.processAura) or nil)
        end
    end
    step("Apply", self.Apply, self, spec)
    return self
end

-- The initializeFrame for one group: draws the button from the handle's
-- look at the time (a copy of the theme, never the database).
function Row:InitFor(key)
    return function(btn)
        local g = self.groups[key]
        self.made[#self.made + 1] = { btn = btn, key = key }
        AuraRow.StyleButton(btn, self.look, g)
    end
end

function Row:AddGroup(g)
    local c = self.container
    local m, d = sortOf(g)
    c:AddAuraGroup(g.key, g.filter, {
        maxFrameCount = clampMax(g.max),
        initializeFrame = self:InitFor(g.key),
        candidateFilters = copy(g.candidateFilters),
        sortMethod = m, sortDirection = d,
        layout = layoutFor(self.spec, g),
    })
    g.added = true
    self:Show() -- added on: off again if the row is off now
end

-- Is anything on: a group, or a slot (a slot-only container, a raid
-- frame's dispel highlight, stays on)?
function Row:AnyOn()
    for _, g in pairs(self.groups) do if groupOn(g) then return true end end
    for _, s in pairs(self.slots) do if s.enabled ~= false and not s.refused then return true end end
    return false
end

-- Everything but the buttons' look: container calls only.
function Row:Apply(spec)
    spec = copy(spec)
    spec.look = nil
    self.spec = spec
    local c = self.container
    local growth = spec.growth or { h = "RIGHT", v = "DOWN" }
    local flow = _G.AnchorUtil and _G.AnchorUtil.FlowDirection
    c:SetFlowLayoutAnchorPoint(anchorPoint(growth))
    if flow then
        c:SetFlowLayoutGrowthDirection(growth.h == "LEFT" and flow.Left or flow.Right, growth.v == "UP" and flow.Up or flow.Down)
    end
    c:SetFlowLayoutMaximumLineSize(spec.width)
    if spec.point then
        local pt = spec.point
        ns.combat.Run(function()
            c:ClearAllPoints()
            c:SetPoint(pt[1], pt[2], pt[3], pt[4] or 0, pt[5] or 0)
        end, "aurarow:point:" .. tostring(self))
    end
    for i, g in ipairs(spec.groups or {}) do
        g.index = i
        local old = self.groups[g.key]
        g.added = old and old.added
        self.groups[g.key] = g
        if g.added then
            c:SetAuraGroupFilterString(g.key, g.filter)
            c:SetAuraGroupMaxFrameCount(g.key, clampMax(g.max))
            c:SetAuraGroupCandidateFilters(g.key, copy(g.candidateFilters))
            local m, d = sortOf(g)
            if m ~= nil and d ~= nil then c:SetAuraGroupSortMethod(g.key, m, d) end
            c:SetAuraGroupLayout(g.key, layoutFor(spec, g))
        elseif groupOn(g) then
            -- First time on: its 10 buttons are made now, out of combat.
            ns.combat.Run(function()
                if not g.added and self.groups[g.key] == g then self:AddGroup(g) end
            end, "aurarow:add:" .. g.key .. ":" .. tostring(self))
        end
    end
    self:Show()
    local unit = spec.unit or "none"
    if c:GetUnit() ~= unit then c:SetUnit(unit) end
    return self
end

function Row:SetUnit(unit)
    unit = unit or "none"
    self.spec.unit = unit
    if self.container:GetUnit() ~= unit then self.container:SetUnit(unit) end
end

function Row:Refresh()
    self.container:UpdateAllAuras()
end

-- Shown and enabled only while a group or slot is on and the module wants
-- it (SetShown; wanted until it says otherwise).
function Row:SetShown(on)
    self.wanted = on and true or false
    self:Show()
end

function Row:Show()
    local c = self.container
    local on = self.wanted ~= false and self:AnyOn()
    for key, g in pairs(self.groups) do
        if g.added then c:SetAuraGroupEnabled(key, (on and groupOn(g)) and true or false) end
    end
    for key, s in pairs(self.slots) do
        if s.added then c:SetAuraSlotEnabled(key, (on and s.enabled ~= false and not s.refused) and true or false) end
    end
    c:SetEnabled(on and true or false)
    ns.combat.Run(function() c:SetShown(on and true or false) end, "aurarow:shown:" .. tostring(self))
end

---------------------------------------------------------------------------
-- A dispel highlight over a whole frame (3.4)
---------------------------------------------------------------------------

local SIDES = { { "TOPLEFT", "TOPRIGHT" }, { "BOTTOMLEFT", "BOTTOMRIGHT" }, { "TOPLEFT", "BOTTOMLEFT" }, { "TOPRIGHT", "BOTTOMRIGHT" } }

-- Edge thickness and the letter's font (again on Restyle).
local function paintSlot(p, look)
    for i = 1, 4 do
        if i <= 2 then p[i]:SetHeight(look.edge * 2) else p[i]:SetWidth(look.edge * 2) end
    end
    font(p.letter, look, "bodyBold", 10)
end

-- One aura slot: a button over cover (a frame of Fathom's) that shows
-- only while an aura matching filter is up ("HARMFUL|RAID": one you can
-- dispel), edged in its dispel colour, with its letter in colour-blind
-- mode. No mouse: clicks and the unit tooltip stay the frame's. It covers
-- the frame only once its mouse is off: EnableMouse(false), else clicks
-- and motion off one by one; if the game refuses all of that, the slot is
-- left uncovering nothing and switched off for good (reported), since a
-- frame-sized button taking clicks would block targeting and click-casting
-- on the unit button just when a healer needs to dispel. Made out of combat
-- (queued); a key used twice is ignored.
-- Counts as on (Show keeps a slot-only container enabled).
function Row:AddDispelSlot(key, filter, cover)
    if self.slots[key] then return end
    local s = { key = key, filter = filter, cover = cover, enabled = true }
    self.slots[key] = s
    ns.combat.Run(function()
        local c = self.container
        -- The container has no public HasAuraSlot: a slot that exists
        -- has a frame.
        if c:GetAuraSlotFrame(key) then s.added = true return end
        c:AddAuraSlot(key, s.filter, {
            initializeFrame = function(btn)
                local look = self.look
                btn:ClearAllPoints()
                local quiet = step("EnableMouse(false) on a dispel slot", btn.EnableMouse, btn, false)
                if not quiet then
                    local clicks = step("SetMouseClickEnabled(false) on a dispel slot", btn.SetMouseClickEnabled, btn, false)
                    local motion = step("SetMouseMotionEnabled(false) on a dispel slot", btn.SetMouseMotionEnabled, btn, false)
                    quiet = clicks and motion
                end
                if quiet then
                    btn:SetAllPoints(cover)
                else
                    s.refused = true -- never shown: it would take the frame's clicks
                    report("a dispel highlight without the mouse", "mouse could not be turned off")
                end
                local p = { slot = key }
                local style = DispelStyle("PreserveAsset")
                for i, side in ipairs(SIDES) do
                    local t = btn:CreateTexture(nil, "OVERLAY")
                    t:SetTexture(WHITE)
                    t:SetPoint(side[1])
                    t:SetPoint(side[2])
                    p[i] = t
                end
                p.letter = btn:CreateFontString(nil, "OVERLAY")
                p.letter:SetPoint("TOPRIGHT", -2, -2)
                paintSlot(p, look)
                parts[btn] = p
                s.btn = btn
                for i = 1, 4 do
                    if style ~= nil then step("AddDispelTypeTexture", btn.AddDispelTypeTexture, btn, p[i], { style = style }) end
                end
                step("SetDispelTypeText", btn.SetDispelTypeText, btn, p.letter)
            end,
        })
        s.added = true
        self:Show()
    end, "aurarow:slot:" .. key .. ":" .. tostring(self))
end

-- A slot on or off, and what it shows (3.4: dispellable by you or by
-- anyone). Container calls only; a slot not made yet (queued) is made
-- with them.
function Row:SetSlot(key, on, filter)
    local s = self.slots[key]
    if not s then return end
    s.enabled = on ~= false
    if filter and filter ~= s.filter then
        s.filter = filter
        if s.added then self.container:SetAuraSlotFilterString(key, filter) end
    end
    self:Show()
end

---------------------------------------------------------------------------
-- Restyling, only while the buttons are open to addon code
---------------------------------------------------------------------------

local waiting = {} -- [handle] = failed tries: a restyle the game didn't allow yet
local waiter      -- the frame that listens for it, made at the first wait
local TRIES = 3   -- a restyle that errors this often is given up (reported)

local function restyleNow(self)
    local look = self.look
    for _, m in ipairs(self.made) do
        local p, g = parts[m.btn], self.groups[m.key]
        if p and g then
            paint(m.btn, p, look, g.size)
            timeText(m.btn, p, look)
            m.btn:SetHideTooltipInCombat(not look.tooltipInCombat)
            -- Each on its own: one refused leaves the other done (reported).
            step("SetMouseMotionEnabled", m.btn.SetMouseMotionEnabled, m.btn, look.motion and true or false)
            step("SetMouseClickEnabled", m.btn.SetMouseClickEnabled, m.btn, false) -- clicks always reach the frame below
        end
    end
    for _, s in pairs(self.slots) do
        local p = s.btn and parts[s.btn]
        if p then paintSlot(p, look) end
    end
end

-- One try: true when done (or given up).
local function try(h)
    local ok, err = pcall(restyleNow, h)
    if ok then return true end
    waiting[h] = (waiting[h] or 0) + 1
    if waiting[h] >= TRIES then
        report("a new look for the buff and debuff icons", err)
        return true
    end
    return false
end

local function tryWaiting()
    if not canTouch() then return end
    for h in pairs(waiting) do
        if try(h) then waiting[h] = nil end
    end
    if not next(waiting) and waiter then waiter:UnregisterAllEvents() end
end
AuraRow.TryWaiting = tryWaiting

-- The events that may end a wait: combat ending, the game lifting a
-- restriction (an instance's, a fight's), a loading screen.
local WAIT_EVENTS = { "PLAYER_REGEN_ENABLED", "ADDON_RESTRICTION_STATE_CHANGED", "PLAYER_ENTERING_WORLD" }

function Row:Restyle(look)
    if look then self.look = look end
    if canTouch() and try(self) then
        waiting[self] = nil
        return true
    end
    waiting[self] = waiting[self] or 0
    if not waiter then
        waiter = CreateFrame("Frame")
        waiter:SetScript("OnEvent", tryWaiting)
    end
    for _, e in ipairs(WAIT_EVENTS) do pcall(waiter.RegisterEvent, waiter, e) end
    return false
end

function AuraRow.Waiting(h) return waiting[h] ~= nil end
