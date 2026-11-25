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
--   AuraRow.DispelSlot(handle, key, filter, cover, look)   one button over
--                              a whole frame that shows while a matching
--                              aura is up, edged in its dispel colour (3.4)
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
--   :SetShown(on)     off: every group disabled, the container disabled
--                     (its events dropped) and hidden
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
-- its own secure code; they work in combat on the source (not confirmed
-- in game: DESIGN.md's in-game checks, and /probe).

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
-- The look
---------------------------------------------------------------------------

-- What a button needs from the theme, copied (so a button never reads the
-- database or the theme later). opts: time (show the time left, default
-- true), tooltipInCombat (default true).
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
    }
end

-- A font on a font string: the theme's font at size times the frame text
-- size, as Host:SetFont does. Always before any text is set.
local function font(fs, look, which, size)
    ns.Themes.SetFont(fs, which, math.max(6, math.floor(size * (look.scale or 1) + 0.5)), "OUTLINE")
end

-- What Fathom made on each button: [button] = { icon, back, edge, cd,
-- over, count, time, letter, timeShown }. Weak keys: the container owns its
-- buttons.
local parts = setmetatable({}, { __mode = "k" })
AuraRow.parts = parts -- tests

local DispelStyle = function(name)
    local e = Enum and Enum.CustomAuraButtonDispelTypeTextureStyle
    return e and e[name]
end

-- Size, fonts and colours (again on Restyle). Never sets text: the
-- container sets it.
local function paint(btn, p, look, size)
    btn:SetSize(size, size)
    local edge = look.edge
    p.back:SetVertexColor(look.line[1], look.line[2], look.line[3], look.line[4])
    p.icon:ClearAllPoints()
    p.icon:SetPoint("TOPLEFT", edge, -edge)
    p.icon:SetPoint("BOTTOMRIGHT", -edge, edge)
    font(p.count, look, "bodyBold", math.max(8, size * 0.45))
    font(p.time, look, "body", math.max(8, size * 0.4))
    font(p.letter, look, "bodyBold", math.max(8, size * 0.4))
    p.count:SetTextColor(look.text[1], look.text[2], look.text[3])
    p.time:SetTextColor(look.text[1], look.text[2], look.text[3])
end

-- The time left on or off (the container's duration text binding).
local function timeText(btn, p, on)
    if on == p.timeShown then return end
    if on then btn:SetDurationText(p.time) else btn:ClearDurationText() end
    p.timeShown = on
end

-- One button, drawn once. group: { size, kind = "harmful" | "helpful",
-- stealable }. Mouse clicks go through (click-casting and targeting on the
-- frame under it still work); hovering shows the game's aura tooltip.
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
    -- Texts above the swipe.
    p.over = CreateFrame("Frame", nil, btn)
    p.over:SetAllPoints()
    p.over:SetFrameLevel(p.cd:GetFrameLevel() + 1)
    p.count = p.over:CreateFontString(nil, "OVERLAY")
    p.count:SetPoint("BOTTOMRIGHT", 1, 0)
    p.time = p.over:CreateFontString(nil, "OVERLAY")
    p.time:SetPoint("TOP", btn, "BOTTOM", 0, -1)
    p.letter = p.over:CreateFontString(nil, "OVERLAY")
    p.letter:SetPoint("TOPLEFT", 1, -1)
    paint(btn, p, look, group.size)

    btn:SetIcon(p.icon)
    btn:SetDurationCooldown(p.cd)
    btn:SetApplicationCount(p.count)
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
        if opts then btn:AddDispelTypeTexture(p.edge, opts) end
    end
    -- The dispel type's letter while the game's colour-blind mode is on
    -- (the game's AuraUtil.SetAuraSymbol, as ColourBlind.DispelSymbol).
    if group.kind == "harmful" then btn:SetDispelTypeText(p.letter) end
    p.timeShown = false
    timeText(btn, p, look.time)
    if not look.tooltipInCombat then btn:SetHideTooltipInCombat(true) end
    -- Clicks pass through to the frame below; the tooltip stays (motion).
    pcall(btn.SetMouseClickEnabled, btn, false)
    parts[btn] = p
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

-- parent: a frame of Fathom's (the container is its child, so it hides
-- with it and then costs nothing). Out of combat.
function AuraRow.New(parent, spec)
    local self = setmetatable({ parent = parent, groups = {}, made = {}, look = spec.look or AuraRow.Look() }, Row)
    local c = CreateFrame("AuraContainer", nil, parent, TEMPLATE)
    self.container = c
    c:SetFrameLevel(parent:GetFrameLevel() + 5)
    if spec.processAura then
        local policy = _G.CustomAuraContainerAuraProcessingPolicy
        if policy then
            c:SetAuraProcessingPolicy(policy.ProcessAura, type(spec.processAura) == "table" and copy(spec.processAura) or nil)
        end
    end
    self:Apply(spec)
    return self
end

-- The initializeFrame for one group: draws the button from the handle's
-- look at the time (a copy of the theme, never the database).
function Row:InitFor(key)
    return function(btn)
        local g = self.groups[key]
        AuraRow.StyleButton(btn, self.look, g)
        self.made[#self.made + 1] = { btn = btn, key = key }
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

local function groupOn(g) return g.enabled ~= false and clampMax(g.max) > 0 end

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
    local anyOn = false
    for i, g in ipairs(spec.groups or {}) do
        g.index = i
        local on = groupOn(g)
        anyOn = anyOn or on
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
        elseif on then
            -- First time on: its 10 buttons are made now, out of combat.
            ns.combat.Run(function()
                if not g.added and self.groups[g.key] == g then self:AddGroup(g) end
            end, "aurarow:add:" .. g.key .. ":" .. tostring(self))
        end
    end
    self.on = anyOn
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

-- Shown and enabled only while some group is on and the module wants it
-- (SetShown; wanted until it says otherwise).
function Row:SetShown(on)
    self.wanted = on and true or false
    self:Show()
end

function Row:Show()
    local c = self.container
    local on = self.wanted ~= false and self.on
    for key, g in pairs(self.groups) do
        if g.added then c:SetAuraGroupEnabled(key, (on and groupOn(g)) and true or false) end
    end
    c:SetEnabled(on and true or false)
    ns.combat.Run(function() c:SetShown(on and true or false) end, "aurarow:shown:" .. tostring(self))
end

---------------------------------------------------------------------------
-- Restyling, only while the buttons are open to addon code
---------------------------------------------------------------------------

local waiting = {} -- [handle] = true: a restyle the game didn't allow yet
local waiter      -- the frame that listens for it, made at the first wait

local function restyleNow(self)
    local look = self.look
    for _, m in ipairs(self.made) do
        local p, g = parts[m.btn], self.groups[m.key]
        if p and g then
            paint(m.btn, p, look, g.size)
            timeText(m.btn, p, look.time)
            m.btn:SetHideTooltipInCombat(not look.tooltipInCombat)
        end
    end
end

local function tryWaiting()
    if not canTouch() then return end
    for h in pairs(waiting) do
        waiting[h] = nil
        local ok = pcall(restyleNow, h)
        if not ok then waiting[h] = true end -- refused after all: next time
    end
    if not next(waiting) and waiter then waiter:UnregisterAllEvents() end
end
AuraRow.TryWaiting = tryWaiting

-- The events that may end a wait: combat ending, the game lifting a
-- restriction (an instance's, a fight's), a loading screen.
local WAIT_EVENTS = { "PLAYER_REGEN_ENABLED", "ADDON_RESTRICTION_STATE_CHANGED", "PLAYER_ENTERING_WORLD" }

function Row:Restyle(look)
    if look then self.look = look end
    if canTouch() and pcall(restyleNow, self) then
        waiting[self] = nil
        return true
    end
    waiting[self] = true
    if not waiter then
        waiter = CreateFrame("Frame")
        waiter:SetScript("OnEvent", tryWaiting)
    end
    for _, e in ipairs(WAIT_EVENTS) do pcall(waiter.RegisterEvent, waiter, e) end
    return false
end

function AuraRow.Waiting(h) return waiting[h] == true end

---------------------------------------------------------------------------
-- A dispel highlight over a whole frame (3.4)
---------------------------------------------------------------------------

-- One aura slot: a button over cover (a frame of Fathom's) that shows
-- only while an aura matching filter is up ("HARMFUL|RAID": one you can
-- dispel), edged in its dispel colour. No mouse: clicks and the unit
-- tooltip stay the frame's. Out of combat.
function AuraRow.DispelSlot(self, key, filter, cover, look)
    look = look or self.look
    local edge = look.edge
    self.container:AddAuraSlot(key, filter, {
        initializeFrame = function(btn)
            btn:ClearAllPoints()
            btn:SetAllPoints(cover)
            btn:EnableMouse(false)
            local p = {}
            for i, side in ipairs({ { "TOPLEFT", "TOPRIGHT" }, { "BOTTOMLEFT", "BOTTOMRIGHT" },
                { "TOPLEFT", "BOTTOMLEFT" }, { "TOPRIGHT", "BOTTOMRIGHT" } }) do
                local t = btn:CreateTexture(nil, "OVERLAY")
                t:SetTexture(WHITE)
                t:SetPoint(side[1])
                t:SetPoint(side[2])
                if i <= 2 then t:SetHeight(edge * 2) else t:SetWidth(edge * 2) end
                local style = DispelStyle("PreserveAsset")
                if style ~= nil then btn:AddDispelTypeTexture(t, { style = style }) end
                p[i] = t
            end
            p.letter = btn:CreateFontString(nil, "OVERLAY")
            font(p.letter, look, "bodyBold", 10)
            p.letter:SetPoint("TOPRIGHT", -2, -2)
            btn:SetDispelTypeText(p.letter)
            parts[btn] = p
        end,
    })
end
