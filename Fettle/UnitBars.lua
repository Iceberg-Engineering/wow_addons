-- Fettle core: the small pieces every unit frame shares (Units, Group):
-- a bar, health as a percent, and health and power colours. Every value
-- that may be secret goes straight to a widget or is checked with
-- issecretvalue first (docs/fettle/DESIGN.md, "Combat and secret values").
-- Modules reach it as Fettle.UnitBars.

local _, ns = ...

local UnitBars = {}
ns.UnitBars = UnitBars

UnitBars.WHITE = "Interface\\Buttons\\WHITE8x8"

-- Nil is tested with type(v) == "nil", never v == nil (R3.4): type()
-- answers for a secret too (the hidden value's type, never "nil") and
-- compares nothing, while whether the client allows secret == nil from
-- addon code is for the probe to say. And issecretvalue is never given nil:
-- the API docs type its argument Nilable = false.
-- True for a value that is secret.
local function isSecret(v)
    if type(v) == "nil" or not issecretvalue then return false end
    return issecretvalue(v)
end
UnitBars.IsSecret = isSecret

-- True for a value addon code may compare or use as a key: not nil, and
-- not secret.
local function readable(v)
    if type(v) == "nil" then return false end
    return not isSecret(v)
end
UnitBars.Readable = readable

-- A status bar with a background, both on the plain white texture.
function UnitBars.NewBar(parent)
    local b = CreateFrame("StatusBar", nil, parent)
    b:SetStatusBarTexture(UnitBars.WHITE)
    b.bg = b:CreateTexture(nil, "BACKGROUND")
    b.bg:SetTexture(UnitBars.WHITE)
    b.bg:SetAllPoints()
    return b
end

-- Once-per-frame redraws, the game's own pattern for its raid frames
-- (CompactUnitFrame_SetHealthDirty and CompactUnitFrame_OnUpdate): a unit
-- event only marks what changed on the frame and queues it here; the
-- frame's :Flush() redraws it once, at the next OnUpdate. A heal that
-- sends UNIT_HEALTH and UNIT_HEAL_PREDICTION in the same frame is drawn
-- once. One flush frame for every unit and group frame, with an OnUpdate
-- only while something is queued: nothing runs while nothing changed.
-- Two lists swapped at each flush, so queueing makes no tables; obj.queued
-- keeps an object in a list at most once.
local queue, spare, count = {}, {}, 0
local flusher = CreateFrame("Frame") -- no parent: runs with the UI hidden too
local function flush(f)
    f:SetScript("OnUpdate", nil)
    local list, n = queue, count
    queue, spare, count = spare, list, 0
    -- All taken off first, so an object queued again during the pass goes
    -- to the next frame. Each Flush runs through securecallfunction, so an
    -- error goes to the error handler and the rest of the pass still draws.
    for i = 1, n do list[i].queued = false end
    for i = 1, n do
        local obj = list[i]
        securecallfunction(obj.Flush, obj)
    end
end
function UnitBars.Queue(obj)
    if obj.queued then return end
    obj.queued = true
    count = count + 1
    queue[count] = obj
    if count == 1 then flusher:SetScript("OnUpdate", flush) end
end
-- For tests and /fettle perf: is a flush waiting?
function UnitBars.FlushPending() return count > 0 end
UnitBars.flusher = flusher

-- Health as 0 to 100, for text: UnitHealthPercent scaled by a curve, so
-- no maths happens on the (secret) value in Lua. Nil without that API.
local percentCurve
function UnitBars.HealthPercent(unit)
    if not UnitHealthPercent then return nil end
    if not percentCurve then
        if CurveConstants and CurveConstants.ScaleTo100 then
            percentCurve = CurveConstants.ScaleTo100
        elseif C_CurveUtil and C_CurveUtil.CreateCurve then
            percentCurve = C_CurveUtil.CreateCurve()
            percentCurve:AddPoint(0, 0)
            percentCurve:AddPoint(1, 100)
        end
    end
    return UnitHealthPercent(unit, true, percentCurve)
end

local WHITE = { 1, 1, 1, 1 }
local function theme(token)
    local t = ns.theme or ns.FALLBACK_THEME_GET()
    local c = t[token]
    if type(c) ~= "table" then c = WHITE end
    return c[1], c[2], c[3], c[4] or 1
end

-- Power colours by power type (Enum.PowerType numbers).
local POWER = {
    [1] = { 0.85, 0.25, 0.25 },  -- rage
    [2] = { 0.95, 0.55, 0.25 },  -- focus
    [3] = { 0.95, 0.85, 0.35 },  -- energy
    [6] = { 0.30, 0.80, 0.95 },  -- runic power
    [8] = { 0.30, 0.52, 0.90 },  -- lunar power
    [11] = { 0.00, 0.50, 1.00 }, -- maelstrom
    [13] = { 0.60, 0.25, 0.85 }, -- insanity
    [17] = { 0.79, 0.26, 0.99 }, -- fury
    [18] = { 1.00, 0.61, 0.00 }, -- pain
}

-- Health bar colour for a unit as r, g, b: class colour for players,
-- reaction for others (when asked for), else the theme's health colour.
-- A secret identity falls back to the theme's colour. No tables made:
-- this runs on frequent events.
function UnitBars.HealthColor(unit, classColours)
    if classColours then
        local isPlayer = UnitIsPlayer(unit)
        if readable(isPlayer) and isPlayer then -- secret-ok (checked)
            local _, class = UnitClass(unit)
            if readable(class) then -- secret-ok (the check itself)
                local c = RAID_CLASS_COLORS and RAID_CLASS_COLORS[class] -- secret-ok (checked)
                if c then return c.r, c.g, c.b end
            end
        elseif readable(isPlayer) then
            local reaction = UnitReaction(unit, "player")
            if readable(reaction) then
                if reaction <= 3 then return theme("bad") end -- secret-ok (checked)
                if reaction == 4 then return theme("warn") end -- secret-ok (checked)
                return theme("good")
            end
        end
    end
    return theme("health")
end

function UnitBars.PowerColor(unit)
    local powerType = UnitPowerType(unit)
    local c = readable(powerType) and POWER[powerType] -- secret-ok (checked)
    if c then return c[1], c[2], c[3] end
    return theme("mana")
end

---------------------------------------------------------------------------
-- The unit tooltip on mouseover (R3.6, the tooltip half of R2.15)
---------------------------------------------------------------------------
--
-- As the game's own unit frames show it: UnitFrame_OnEnter (which the
-- game's CompactUnitFrame template uses too) calls
-- GameTooltip_SetDefaultAnchor(GameTooltip, self) and then
-- GameTooltip:SetUnit(unit), whose data handler runs the post-calls and
-- shows it; UnitFrame_OnLeave fades it out. Fettle does the same from a
-- HookScript on its own buttons (the secure templates have no OnEnter of
-- their own), with no protected call, so it works in combat.
--
-- What is different: UnitFrame_OnEnter also writes self.UpdateTooltip,
-- which GameTooltip's OnUpdate then calls every 0.2 s while the pointer
-- stays, filling the tooltip again. Without it the text would keep the
-- old unit when the unit behind the frame changes under the pointer (a
-- new target, a header moving raid members in combat, a vehicle). Fettle
-- keeps no polling: each frame calls RefreshTooltip from its own full
-- redraw, which already runs on exactly those changes, and that fills the
-- tooltip again only while this frame owns the shown tooltip. What is
-- still not refreshed: lines that change while the unit stays the same
-- (its target, say); the health bar under the tooltip follows its unit
-- by itself.
--
-- Going through GameTooltip_SetDefaultAnchor is what lets the Tooltip
-- module place it (its secure hook moves tooltips whose owner has a
-- "unit" attribute to Fettle's spot or the pointer) and hide it in combat
-- by its own "In combat" setting (its post-call). Without that module, the
-- tooltip is the game's, where the game puts it.

-- Show unit's tooltip for owner. False when there is nothing to show.
function UnitBars.ShowTooltip(owner, unit)
    local tip, anchor = _G.GameTooltip, _G.GameTooltip_SetDefaultAnchor
    if not tip or type(anchor) ~= "function" or type(unit) ~= "string" then return false end
    if tip.IsForbidden and tip:IsForbidden() then return false end
    local exists = UnitExists(unit)
    if not (readable(exists) and exists) then return false end -- secret-ok (checked)
    anchor(tip, owner)
    tip:SetUnit(unit)
    return true
end

-- Hide it when the pointer leaves, if it is still owner's.
function UnitBars.HideTooltip(owner)
    local tip = _G.GameTooltip
    if not tip or (tip.IsForbidden and tip:IsForbidden()) then return end
    if tip:GetOwner() ~= owner then return end
    if tip.FadeOut then tip:FadeOut() else tip:Hide() end
end

-- The unit behind owner changed (its full redraw): while owner's tooltip
-- shows and the pointer is still on owner, fill it for the new unit, or
-- hide it when there is none. After the pointer leaves, the tooltip fades
-- out still shown and owned; filling it then would bring it back at full
-- alpha with no OnLeave to follow, so it is left to fade. One GetOwner
-- call otherwise.
function UnitBars.RefreshTooltip(owner, unit)
    local tip = _G.GameTooltip
    if not tip or not tip.GetOwner or (tip.IsForbidden and tip:IsForbidden()) then return end
    if tip:GetOwner() ~= owner or not tip:IsShown() then return end
    if not owner:IsMouseOver() then return end
    if not UnitBars.ShowTooltip(owner, unit) then UnitBars.HideTooltip(owner) end
end

-- Give one of Fettle's own unit buttons the tooltip. unitOf(frame): the
-- unit it shows now (nil: none).
function UnitBars.HookTooltip(frame, unitOf)
    frame:HookScript("OnEnter", function(self) UnitBars.ShowTooltip(self, unitOf(self)) end)
    frame:HookScript("OnLeave", UnitBars.HideTooltip)
end

---------------------------------------------------------------------------
-- Heal prediction and absorbs (roadmap 3.3)
---------------------------------------------------------------------------
--
-- Overlays on a health bar, drawn the way the game's own 12.x raid frames
-- draw them: each overlay is a StatusBar as wide as the health bar, given
-- the same 0 to maximum health range and its amount as the value, and
-- anchored to the end of the fill before it (the health bar's fill
-- texture, from GetStatusBarTexture). So the game places every piece, and
-- Lua never does maths on, compares or reads back a value that may be
-- secret:
--
--   health fill > your heals > others' heals > absorb shield
--   heal absorb: back from the end of the health fill, over it
--
-- What runs past either end of the health bar is cut off there (the
-- health bar clips its children), so nothing draws outside the frame. An
-- absorb that doesn't fit shows as a glow at the bar's end, its alpha set
-- from the game's "clamped" answer (SetAlphaFromBoolean takes secrets).
--
-- The amounts come from the game's heal prediction calculator
-- (CreateUnitHealPredictionCalculator, filled by
-- UnitGetDetailedHealPrediction(unit, healer, calculator) with you as the
-- healer; UnitHealPredictionCalculatorAPI in the 12.1.5 API docs). The
-- game's own 12.1.5 unit frames don't use it: their code runs untainted
-- and works the amounts out from UnitGetIncomingHeals and friends with
-- maths, which addon code can't do on secrets. The calculator does the same
-- sums inside the game, and its clamp modes are set to match those frames
-- (see configure). It is used only once it proves itself: every method
-- this file calls must exist, and an error making it or setting its modes
-- drops it for good. An error filling or reading it (for one unit, say a
-- token the game refuses in an arena) only sends that one update to the
-- plain getters; several in a row with no success between pause it until
-- the next loading screen, which tries it again (R3.4).
--
-- The plain getters (a client without the calculator, or a failed call):
-- UnitGetIncomingHeals, UnitGetTotalAbsorbs and UnitGetTotalHealAbsorbs
-- also go straight to the bars; only the parts that need maths (your heals
-- apart from others', and the glow) are worked out, and only when every
-- value involved is readable (issecretvalue). Otherwise all heals show as
-- one and the glow stays off. They run under pcall too: if they fail as
-- well, that unit's overlays are hidden until the next loading screen or
-- roster change.
--
-- Secrets (R3.4): every value that comes back from the game is tested
-- for nil with type() and then with issecretvalue before anything else.

-- The unit events that change what the overlays show. Frames also redraw
-- them on UNIT_MAXHEALTH and, while any overlay shows, on UNIT_HEALTH
-- (the amounts are clamped to the health, and the glow depends on it),
-- which every health bar listens for anyway.
UnitBars.PREDICTION_EVENTS = { "UNIT_HEAL_PREDICTION", "UNIT_ABSORB_AMOUNT_CHANGED", "UNIT_HEAL_ABSORB_AMOUNT_CHANGED" }
local IS_PREDICTION_EVENT = {}
for _, e in ipairs(UnitBars.PREDICTION_EVENTS) do IS_PREDICTION_EVENT[e] = true end
UnitBars.IS_PREDICTION_EVENT = IS_PREDICTION_EVENT

-- The glow's width in pixels, at the health bar's right end.
UnitBars.GLOW_WIDTH = 3

-- Seen apart by more than colour (R3.7, R3UX-02): a colour alone fails
-- when the health colour is near it (a class colour, a reaction) or for a
-- colour-blind eye, so each piece also has a shape of its own, the same
-- for everyone (the game draws its absorbs this way whatever the setting):
--
--   health fill   solid, ending in a 1 px line in the theme's bg colour
--                 (its edge width), so incoming heals start at a visible
--                 edge whatever the two colours are. The line always sits
--                 on the last pixel of the health fill: health looks 1 px
--                 shorter, and full health shows a 1 px dark line at the
--                 bar's right end. Over the empty bar it is dark on dark
--                 and doesn't show. With class colours on (the default),
--                 health can be any colour, so this line alone carries
--                 the difference there
--   your heals    solid, ending in the same line when heals are split,
--                 so yours and others' meet at an edge too
--   all heals     ending in the same line, on the absorb bar (it hides
--                 with it), so heals and a shield meet at an edge: their
--                 colours are close, and a small shield may show no stripe
--   absorbs       striped: the game's shield overlay, tiled, in bg
--   heal absorbs  hatched: the game's heal absorb overlay, tiled, in text
--
-- The textures are the ones the game's own raid frames use
-- (CompactUnitFrame.lua, live: CompactUnitFrameLayout_SetupAbsorbElement
-- with "RaidFrame-Shield-Overlay" and "RaidFrame-Absorb-Overlay",
-- AddressModeWrap on both axes), set the way SetTextureWithAddressModeOptions
-- sets them: the atlas when C_Texture.GetAtlasInfo knows it, else the file
-- (UnitFrame.xml, live: TotalAbsorbBarOverlayTemplate,
-- file="Interface\RaidFrame\Shield-Overlay" horizTile vertTile), with
-- "REPEAT" wrapping and tiling on. The live source has no file for the heal
-- absorb overlay (only its atlas), so a client without that atlas gets the
-- shield file for both: there the two differ only by colour and position. Each overlay is anchored to its bar's
-- fill texture, and each line to the end of a fill, so the game moves them
-- with the amounts: no Lua runs per update. Textures are set once, when
-- the overlays are made; colours and the line width when the theme
-- changes (Style).
UnitBars.SHIELD_ATLAS = "RaidFrame-Shield-Overlay"
UnitBars.SHIELD_FILE = "Interface\\RaidFrame\\Shield-Overlay"
UnitBars.HEAL_ABSORB_ATLAS = "RaidFrame-Absorb-Overlay"

-- Set region to atlas (else file), repeated across its size.
local function tiled(region, atlas, file)
    local C = _G.C_Texture
    if C and C.GetAtlasInfo and C.GetAtlasInfo(atlas) then
        region:SetAtlas(atlas, false, nil, nil, "REPEAT", "REPEAT")
    else
        region:SetTexture(file, "REPEAT", "REPEAT")
    end
    region:SetHorizTile(true)
    region:SetVertTile(true)
end

-- A pattern over bar's fill: as wide as the amount, so it shows only
-- where the amount does.
local function hatch(bar, atlas)
    local t = bar:CreateTexture(nil, "OVERLAY")
    tiled(t, atlas, UnitBars.SHIELD_FILE)
    t:SetAllPoints(bar:GetStatusBarTexture())
    return t
end

-- A line on owner over the last pixels of fill (the end of a fill
-- texture).
local function edgeLine(owner, fill)
    local t = owner:CreateTexture(nil, "OVERLAY")
    t:SetTexture(UnitBars.WHITE)
    t:SetPoint("TOPRIGHT", fill, "TOPRIGHT", 0, 0)
    t:SetPoint("BOTTOMRIGHT", fill, "BOTTOMRIGHT", 0, 0)
    return t
end

local Prediction = {}
Prediction.__index = Prediction
UnitBars.Prediction = Prediction

-- The calculator methods this file calls; a calculator missing any of
-- them is not used.
UnitBars.CALCULATOR_METHODS = { "GetIncomingHeals", "GetDamageAbsorbs", "GetHealAbsorbs" }

-- The game's own unit frames (UnitFrameHealPredictionBars_Update in
-- Blizzard_UnitFrame, 12.1.5) draw an absorb only in the health still
-- missing after incoming heals, with the over-absorb glow for the rest; a
-- heal absorb only over the health there is, less incoming heals (hidden
-- once the heals cover it); heals only up to the missing health. The
-- calculator's modes for the same, each set only when
-- the client has the setter and the enum value (the API docs give no
-- defaults, so they are set rather than assumed; the probe records them).
local MODES = {
    { "SetDamageAbsorbClampMode", "UnitDamageAbsorbClampMode", "MissingHealth" },
    { "SetHealAbsorbClampMode", "UnitHealAbsorbClampMode", "CurrentHealth" },
    { "SetHealAbsorbMode", "UnitHealAbsorbMode", "ReducedByIncomingHeals" },
    { "SetIncomingHealClampMode", "UnitIncomingHealClampMode", "MissingHealth" },
}
UnitBars.CALCULATOR_MODES = MODES

-- c[name] as a function, or nil (indexing a userdata may raise).
local function method(c, name)
    local ok, fn = pcall(function() return c[name] end)
    if ok and type(fn) == "function" then return fn end
end

local function configure(c)
    for _, m in ipairs(MODES) do
        local set = method(c, m[1])
        local enum = Enum and Enum[m[2]]
        local value = type(enum) == "table" and enum[m[3]]
        if set and type(value) == "number" then set(c, value) end
    end
end

-- One calculator for every bar: each update fills it and reads it back at
-- once, so it holds nothing between calls. Made when first needed; false
-- once it is missing or broken (then the plain getters are used).
local calculator
-- Why the calculator is not in use (nil while it is in use or not yet
-- made); the probe records it. Set for good by drop, or while paused.
UnitBars.calculatorDropped = nil
-- The last error from filling or reading it, as it came (the probe
-- records it), and how many calls have failed in a row.
UnitBars.calculatorError = nil
UnitBars.calculatorFailures = 0
-- Failed calls in a row, with no success between, that pause it.
UnitBars.CALCULATOR_FAILURE_LIMIT = 5
-- The last error from the plain getters, as it came (for the probe).
UnitBars.gettersError = nil

-- err: an error message, or anything else (only a plain string is kept).
local function reason(why, err)
    if not isSecret(err) and type(err) == "string" then why = why .. ": " .. err:sub(1, 120) end
    return why
end
local function drop(why, err)
    UnitBars.calculatorDropped = reason(why, err)
    return false
end
local function makeCalculator()
    if type(CreateUnitHealPredictionCalculator) ~= "function" or type(UnitGetDetailedHealPrediction) ~= "function" then
        return drop("not on this client")
    end
    local ok, c = pcall(CreateUnitHealPredictionCalculator)
    if not ok then return drop("making it failed", c) end
    if type(c) == "nil" then return drop("making it gave nothing") end
    if isSecret(c) then return drop("making it gave a secret") end
    for _, name in ipairs(UnitBars.CALCULATOR_METHODS) do
        if not method(c, name) then return drop("no method " .. name) end
    end
    local set, err = pcall(configure, c)
    if not set then return drop("setting its modes failed", err) end
    return c
end

-- Paused after too many failed calls in a row: the next loading screen
-- (PLAYER_ENTERING_WORLD: leaving the arena or battleground, a new
-- instance) tries it again.
local paused = false
-- Units for which the calculator and the getters both failed (say tokens
-- the game refuses in an arena), keyed by token: their overlays stay
-- hidden, with no call at all, on unit events until the next loading
-- screen or roster change, so a refused unit costs two failed calls once,
-- not on every update. A full redraw (a new target, focus or vehicle: the
-- token may now be someone else) still tries it, and clears the skip when
-- it works.
local skipped = {}
UnitBars.skippedUnits = skipped
-- The overlays hidden by a skip, so that clearing the skips redraws them
-- at the next frame (UnitBars.Queue): the frames have handled the roster
-- change before this file hears of it, and no unit event may follow.
local waiting = {}
UnitBars.waitingPredictions = waiting
-- One frame for both. Its events are registered only while something is
-- paused or skipped: nothing runs otherwise.
local recover = CreateFrame("Frame") -- no parent: runs with the UI hidden too
UnitBars.calculatorResumer = recover
local function listen()
    if paused or next(skipped) then
        recover:RegisterEvent("PLAYER_ENTERING_WORLD")
    else
        recover:UnregisterEvent("PLAYER_ENTERING_WORLD")
    end
    if next(skipped) then
        recover:RegisterEvent("GROUP_ROSTER_UPDATE")
    else
        recover:UnregisterEvent("GROUP_ROSTER_UPDATE")
    end
end
recover:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_ENTERING_WORLD" and paused then
        paused = false
        UnitBars.calculatorFailures = 0
        UnitBars.calculatorDropped = nil
    end
    for unit in pairs(skipped) do skipped[unit] = nil end
    for p in pairs(waiting) do
        waiting[p] = nil
        UnitBars.Queue(p)
    end
    listen()
end)
local function failed(err)
    UnitBars.calculatorError = err
    local n = UnitBars.calculatorFailures + 1
    UnitBars.calculatorFailures = n
    if n >= UnitBars.CALCULATOR_FAILURE_LIMIT and not paused then
        paused = true
        UnitBars.calculatorDropped = reason("paused after " .. n .. " failed calls in a row", err)
        listen()
    end
end

local function getCalculator()
    if calculator == nil then calculator = makeCalculator() end
    if paused then return nil end
    return calculator or nil
end
UnitBars.PredictionCalculator = getCalculator

local function overlay(health, reverse)
    local b = CreateFrame("StatusBar", nil, health)
    b:SetStatusBarTexture(UnitBars.WHITE)
    if reverse then b:SetReverseFill(true) end
    b:SetMinMaxValues(0, 1)
    b:SetValue(0)
    b:Hide()
    return b
end

local function after(bar, prev)
    bar:SetPoint("TOPLEFT", prev, "TOPRIGHT", 0, 0)
    bar:SetPoint("BOTTOMLEFT", prev, "BOTTOMRIGHT", 0, 0)
end

-- Overlays for a health bar made with UnitBars.NewBar. The frame calls
-- SetWidth from its layout (the health bar's width, from its own stored
-- settings), Style on theme changes and Update on its unit's events.
function UnitBars.NewPrediction(health)
    local fill = health:GetStatusBarTexture()
    local self = setmetatable({ health = health, fill = fill }, Prediction)
    health:SetClipsChildren(true)
    self.healAbsorb = overlay(health, true)
    self.mine = overlay(health)
    self.others = overlay(health)
    self.absorb = overlay(health)
    -- Heal absorb: ends where the health fill ends and fills back over it.
    self.healAbsorb:SetPoint("TOPRIGHT", fill, "TOPRIGHT", 0, 0)
    self.healAbsorb:SetPoint("BOTTOMRIGHT", fill, "BOTTOMRIGHT", 0, 0)
    -- The rest, each from the end of the fill before it.
    after(self.mine, fill)
    after(self.others, self.mine:GetStatusBarTexture())
    after(self.absorb, self.others:GetStatusBarTexture())
    -- Over-absorb glow: a thin line at the health bar's right end, on the
    -- absorb bar (so it hides with it), additive like the game's.
    local glow = self.absorb:CreateTexture(nil, "OVERLAY")
    glow:SetTexture(UnitBars.WHITE)
    glow:SetBlendMode("ADD")
    glow:SetPoint("TOPRIGHT", health, "TOPRIGHT", 0, 0)
    glow:SetPoint("BOTTOMRIGHT", health, "BOTTOMRIGHT", 0, 0)
    glow:SetWidth(UnitBars.GLOW_WIDTH)
    glow:SetAlpha(0)
    self.glow = glow
    -- Shapes as well as colours (R3.7, see above). The health edge is on
    -- your heals' bar, so it hides with the overlays; the split edge is on
    -- others' bar, over the end of yours; the heals edge on the absorb
    -- bar, over the end of all heals.
    self.healthEdge = edgeLine(self.mine, fill)
    self.splitEdge = edgeLine(self.others, self.mine:GetStatusBarTexture())
    self.healsEdge = edgeLine(self.absorb, self.others:GetStatusBarTexture())
    self.absorbHatch = hatch(self.absorb, UnitBars.SHIELD_ATLAS)
    self.healAbsorbHatch = hatch(self.healAbsorb, UnitBars.HEAL_ABSORB_ATLAS)
    self:Style()
    return self
end

-- Each overlay as wide as the health bar, so its 0 to maximum health range
-- matches the health bar's pixel for pixel. A plain number from the
-- frame's settings, never read back from the health bar.
function Prediction:SetWidth(w)
    if type(w) ~= "number" or w < 1 then w = 1 end
    self.width = w
    self.healAbsorb:SetWidth(w)
    self.mine:SetWidth(w)
    self.others:SetWidth(w)
    self.absorb:SetWidth(w)
end

-- Colours from the theme: heal (your heals, or all heals when they are
-- not split), healOther (others' heals), absorb (shield and glow) and
-- healAbsorb; the edges and the absorb stripes in bg (opaque), the heal
-- absorb hatching in text, the edges as wide as the theme's edge. Only on
-- a theme change or when heals are split or joined, never per update.
function Prediction:Style()
    self.mine:SetStatusBarColor(theme("heal"))
    self.others:SetStatusBarColor(theme(self.split and "healOther" or "heal"))
    self.absorb:SetStatusBarColor(theme("absorb"))
    self.healAbsorb:SetStatusBarColor(theme("healAbsorb"))
    local r, g, b = theme("absorb")
    self.glow:SetVertexColor(r, g, b, 1)
    r, g, b = theme("bg")
    self.healthEdge:SetVertexColor(r, g, b, 1)
    self.splitEdge:SetVertexColor(r, g, b, 1)
    self.healsEdge:SetVertexColor(r, g, b, 1)
    self.absorbHatch:SetVertexColor(r, g, b, 1)
    r, g, b = theme("text")
    self.healAbsorbHatch:SetVertexColor(r, g, b, 1)
    local t = ns.theme or ns.FALLBACK_THEME_GET()
    local w = type(t.edge) == "number" and t.edge >= 1 and t.edge or 1
    self.healthEdge:SetWidth(w)
    self.splitEdge:SetWidth(w)
    self.healsEdge:SetWidth(w)
    -- Yours and others' meet at an edge only when they are split.
    if self.split then self.splitEdge:Show() else self.splitEdge:Hide() end
end

-- Everything hidden (no unit, or all switched off).
function Prediction:Clear()
    self.mine:Hide()
    self.others:Hide()
    self.absorb:Hide()
    self.healAbsorb:Hide()
end

-- True when opts switches any part on.
function UnitBars.PredictionWanted(opts)
    return opts ~= nil and (opts.heals or opts.absorbs or opts.healAbsorbs) and true or false
end

-- v, or 0 for nil. A secret is passed on as it is (type() compares
-- nothing).
local function orZero(v)
    if type(v) == "nil" then return 0 end
    return v
end

-- True when v holds an amount, a secret one included (the getters give nil
-- for yours when the split can't be worked out).
local function hasAmount(v)
    return type(v) ~= "nil"
end

-- fn(...) or 0, and 0 when the client has no fn.
local function amount(fn, ...)
    if not fn then return 0 end
    return orZero(fn(...))
end

-- The amounts from the game's calculator, as they come (maybe secret):
-- all heals, yours, others', absorb, absorb clamped (the glow), heal absorb.
-- Run under pcall (no closure: Update calls pcall(fromCalculator, c, unit)).
local function fromCalculator(c, unit)
    UnitGetDetailedHealPrediction(unit, "player", c)
    local all, mine, others = c:GetIncomingHeals()
    local absorb, clamped = c:GetDamageAbsorbs()
    local healAbsorb = c:GetHealAbsorbs()
    return orZero(all), orZero(mine), orZero(others), orZero(absorb), clamped, orZero(healAbsorb)
end

-- Older clients, or a failed calculator call: the plain getters, with
-- maths only on readable values. mine and others are nil when the split
-- can't be worked out, clamped is nil when it isn't known. Run under pcall
-- (no closure: Update calls pcall(fromGetters, unit)).
local function fromGetters(unit)
    local all = amount(UnitGetIncomingHeals, unit)
    local mine = amount(UnitGetIncomingHeals, unit, "player")
    local absorb = amount(UnitGetTotalAbsorbs, unit)
    local healAbsorb = amount(UnitGetTotalHealAbsorbs, unit)
    local others
    if readable(all) and readable(mine) then
        if mine > all then mine = all end -- secret-ok (checked)
        others = all - mine -- secret-ok (checked)
    else
        mine = nil
    end
    local clamped
    local health, max = UnitHealth(unit), UnitHealthMax(unit)
    if readable(health) and readable(max) and readable(all) and readable(absorb) then
        clamped = absorb > 0 and health + all + absorb > max -- secret-ok (checked)
    end
    return all, mine, others, absorb, clamped, healAbsorb
end

-- For the shared flush (UnitBars.Queue), after skips are cleared: a full
-- redraw of what it was last asked to show.
function Prediction:Flush()
    self:Update(self.lastUnit, self.lastOpts, true)
end

-- Every overlay's range: 0 to the unit's maximum health, as the health
-- bar's. Only on a full redraw and UNIT_MAXHEALTH, not per health event.
function Prediction:SetMax(unit)
    local max = UnitHealthMax(unit)
    self.mine:SetMinMaxValues(0, max)
    self.others:SetMinMaxValues(0, max)
    self.absorb:SetMinMaxValues(0, max)
    self.healAbsorb:SetMinMaxValues(0, max)
end

-- Redraw for unit. opts (the settings table): heals, splitHeals, absorbs,
-- healAbsorbs (booleans). full: the maximum health may have changed too
-- (a new unit, UNIT_MAXHEALTH, a full redraw).
-- No tables made: this runs on frequent unit events.
function Prediction:Update(unit, opts, full)
    -- What it was last asked to show, for Flush (plain fields, no table).
    self.lastUnit, self.lastOpts = unit, opts
    if not unit or not UnitBars.PredictionWanted(opts) then
        waiting[self] = nil
        return self:Clear()
    end
    local split = opts.splitHeals and true or false
    if split ~= self.split then
        self.split = split
        self:Style()
    end
    if full then self:SetMax(unit) end
    -- Refused before by both: hidden, with no call, until it may work
    -- again. A full redraw tries anyway (the token may be someone else now).
    if skipped[unit] and not full then
        waiting[self] = true
        return self:Clear()
    end
    local ok, all, mine, others, absorb, clamped, healAbsorb = false
    local c = getCalculator()
    if c then
        ok, all, mine, others, absorb, clamped, healAbsorb = pcall(fromCalculator, c, unit)
        -- A failed call sends this update to the getters; a success
        -- clears the count of failures in a row.
        if ok then
            UnitBars.calculatorFailures = 0
        else
            failed(all)
        end
    end
    if not ok then
        ok, all, mine, others, absorb, clamped, healAbsorb = pcall(fromGetters, unit)
        -- The getters failed too: nothing shown rather than a stale
        -- amount, and the unit skipped until the next loading screen or
        -- roster change.
        if not ok then
            UnitBars.gettersError = all
            skipped[unit] = true
            waiting[self] = true
            listen()
            return self:Clear()
        end
    end
    -- Drawn: no longer waiting, and a skipped token works again (a full
    -- redraw of a new target, say).
    waiting[self] = nil
    if skipped[unit] then
        skipped[unit] = nil
        listen()
    end
    -- Incoming heals: split, yours then others'; otherwise all of them in
    -- one, on the others' bar (yours stays empty). Switched off, both stay
    -- in the chain empty, so absorbs start at the health fill's end.
    if not opts.heals then
        self.mine:SetValue(0)
        self.others:SetValue(0)
    elseif split and hasAmount(mine) then
        self.mine:SetValue(mine)
        self.others:SetValue(others)
    else
        self.mine:SetValue(0)
        self.others:SetValue(all)
    end
    self.mine:Show()
    self.others:Show()
    if opts.absorbs then
        self.absorb:SetValue(absorb)
        -- nil when it isn't known (off); a secret goes straight to the
        -- widget; otherwise true or false.
        if type(clamped) == "nil" then
            self.glow:SetAlpha(0)
        elseif isSecret(clamped) then
            self.glow:SetAlphaFromBoolean(clamped, 1, 0)
        elseif clamped then -- secret-ok (checked just above)
            self.glow:SetAlpha(1)
        else
            self.glow:SetAlpha(0)
        end
        self.absorb:Show()
    else
        self.absorb:Hide()
    end
    if opts.healAbsorbs then
        self.healAbsorb:SetValue(healAbsorb)
        self.healAbsorb:Show()
    else
        self.healAbsorb:Hide()
    end
end
