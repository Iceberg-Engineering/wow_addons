-- Fathom_Units: cast bars for the player, target and focus (roadmap 2.3;
-- docs/fathom/DESIGN.md, "Cast bars").
--
-- Casts, channels and empowered channels are driven the way the game's own
-- timer bars are (12.x): the duration object from UnitCastingDuration,
-- UnitChannelDuration or UnitEmpoweredChannelDuration handed to
-- StatusBar:SetTimerDuration, which animates the bar in C, smoothly, secret
-- times inside it included. Casts and empowered channels fill (and hold),
-- channels drain (RemainingTime), as on the game's bar. UnitCastingDuration
-- is documented SecretReturns = true, but the in-game probe (DESIGN.md,
-- "Probe findings", 2026-11-25) found its object plain in combat and taken
-- by SetTimerDuration. SetTimerDuration refuses secrets from addon code, so
-- a duration object handed out as a secret itself, clients without those
-- APIs and a duration the bar refuses use the fallback: with readable times, values
-- relative to the cast start (0 to the cast's length), set from an
-- OnUpdate, never the raw millisecond times, which are so large
-- (milliseconds since the computer started) that the bar's 32-bit floats
-- can only step in 8-64 ms, and the bar jumps. With secret times there is
-- no maths: the times go to the bar as they are (allowed with secrets) and
-- it fills from the clock, as before (still choppy after long uptime).
--
-- Remaining-time text needs maths on the times, so it only shows when they
-- are readable. "Is it casting?" is answered by castBarID, which is never
-- secret. The OnUpdate, which exists only while a cast shows, does that
-- check every 0.25 s and the text every 0.1 s, plus the bar on the fallback
-- path.
--
-- A cast that is interrupted or fails stays up for a moment in red with
-- the word, then fades (roadmap 2.16). Empowered casts with readable times
-- show a mark at each stage.
--
-- A cast that can't be interrupted greys the bar and also shows a shield
-- shape on the icon (roadmap R2.15), so the colour isn't the only sign. Both
-- are driven by SetAlphaFromBoolean, as the flag may be secret.

local _, ns = ...

local CastBar = {}
CastBar.__index = CastBar
ns.CastBar = CastBar

local WHITE = "Interface\\Buttons\\WHITE8x8"
-- The game's nameplate cast bar shows this on the icon of a cast that
-- can't be interrupted (Blizzard_NamePlateCastingBar.lua).
CastBar.LOCK_ATLAS = "nameplates-InterruptShield"
local TEXT_EVERY = 0.1 -- seconds between remaining-time text updates

-- None of the values is secret (nil passes: callers test it themselves).
local noneSecret = Fathom.Secret.NoneSecret

local EVENTS = {
    "UNIT_SPELLCAST_START", "UNIT_SPELLCAST_STOP", "UNIT_SPELLCAST_FAILED", "UNIT_SPELLCAST_INTERRUPTED",
    "UNIT_SPELLCAST_DELAYED", "UNIT_SPELLCAST_CHANNEL_START", "UNIT_SPELLCAST_CHANNEL_UPDATE",
    "UNIT_SPELLCAST_CHANNEL_STOP", "UNIT_SPELLCAST_INTERRUPTIBLE", "UNIT_SPELLCAST_NOT_INTERRUPTIBLE",
    "UNIT_SPELLCAST_EMPOWER_START", "UNIT_SPELLCAST_EMPOWER_UPDATE", "UNIT_SPELLCAST_EMPOWER_STOP",
}
-- Events meaning "another unit now": look for a cast in progress.
local CHANGED = { target = "PLAYER_TARGET_CHANGED", focus = "PLAYER_FOCUS_CHANGED" }

function ns.NewCastBar(key, unit, label)
    local f = CreateFrame("Frame", "FathomUnits_cast_" .. key, UIParent)
    local self = setmetatable({ key = key, unit = unit, display = unit, frame = f, label = label }, CastBar)
    f.owner = self
    f:Hide()
    f.bg = f:CreateTexture(nil, "BACKGROUND")
    f.bg:SetTexture(WHITE)
    f.bg:SetAllPoints()
    self.bar = CreateFrame("StatusBar", nil, f)
    self.bar:SetStatusBarTexture(WHITE)
    self.icon = f:CreateTexture(nil, "ARTWORK")
    self.shield = f:CreateTexture(nil, "OVERLAY") -- can't be interrupted
    self.shield:SetTexture(WHITE)
    self.lock = f:CreateTexture(nil, "OVERLAY", nil, 1) -- and a shape for it
    self.lock:SetAtlas(CastBar.LOCK_ATLAS)
    self.lock:SetAlpha(0)
    self.name = self.bar:CreateFontString(nil, "OVERLAY")
    self.time = self.bar:CreateFontString(nil, "OVERLAY")
    self.name:SetJustifyH("LEFT")
    self.name:SetWordWrap(false)
    self.time:SetJustifyH("RIGHT")
    self.events = CreateFrame("Frame", nil, UIParent)
    self.events:SetScript("OnEvent", function(_, event, ...) self:OnEvent(event, ...) end)
    self.ticks = {} -- empower stage marks, made as needed
    self.bar:SetScript("OnSizeChanged", function()
        local info = self.stageInfo
        if info and self.frame:IsShown() and not self.ending then self:Ticks(info[1], info[2]) end
    end)
    return self
end

function CastBar:Settings()
    return ns.host:GetDB().cast[self.key]
end

-- Plain frame (not secure): layout may run any time.
function CastBar:Layout()
    local s, f = self:Settings(), self.frame
    f:SetSize(s.width, s.height)
    local iconW = s.showIcon and s.height or 0
    self.icon:ClearAllPoints()
    self.icon:SetPoint("TOPLEFT")
    self.icon:SetSize(math.max(1, iconW), s.height)
    self.icon:SetShown(s.showIcon)
    self.bar:ClearAllPoints()
    self.bar:SetPoint("TOPLEFT", iconW + 1, -1)
    self.bar:SetPoint("BOTTOMRIGHT", -1, 1)
    self.shield:ClearAllPoints()
    self.shield:SetPoint("TOPLEFT", self.bar, "TOPLEFT")
    self.shield:SetPoint("BOTTOMRIGHT", self.bar, "BOTTOMRIGHT")
    -- On the icon; without one, just left of the bar.
    local lockSize = math.max(8, math.floor(s.height * 0.8 + 0.5))
    self.lock:ClearAllPoints()
    self.lock:SetSize(lockSize, lockSize)
    if s.showIcon then
        self.lock:SetPoint("CENTER", self.icon, "CENTER")
    else
        self.lock:SetPoint("RIGHT", f, "LEFT", -2, 0)
    end
    self.name:ClearAllPoints()
    self.name:SetPoint("LEFT", 4, 0)
    self.time:ClearAllPoints()
    self.time:SetPoint("RIGHT", -4, 0)
    self.time:SetShown(s.showTime)
    self:Style()
end

function CastBar:Style()
    local host = ns.host
    self.frame.bg:SetVertexColor(host:Color("surface"))
    self.shield:SetVertexColor(host:Color("dim"))
    local s = self:Settings()
    local max = s.height - 4 -- never taller than the bar
    -- Room for the time, which grows with the text size (here, as a text
    -- size change restyles without a new layout).
    self.name:SetPoint("RIGHT", self.frame, "RIGHT", s.showTime and -math.floor(40 * host:FrameTextScale() + 0.5) or -4, 0)
    host:SetFont(self.name, "body", 11, "OUTLINE", max)
    host:SetFont(self.time, "mono", 10, "OUTLINE", max)
    self.name:SetTextColor(host:Color("text"))
    self.time:SetTextColor(host:Color("text"))
end

function CastBar:Enable(on)
    local e = self.events
    e:UnregisterAllEvents()
    if on then
        if self.unit == "player" then
            -- In a vehicle with its own player frame, the vehicle's casts
            -- show here (as on the game's bar).
            for _, event in ipairs(EVENTS) do e:RegisterUnitEvent(event, "player", "vehicle") end
            e:RegisterUnitEvent("UNIT_ENTERED_VEHICLE", "player")
            e:RegisterUnitEvent("UNIT_EXITED_VEHICLE", "player")
            e:RegisterEvent("VEHICLE_UPDATE")
        else
            for _, event in ipairs(EVENTS) do e:RegisterUnitEvent(event, self.unit) end
        end
        if CHANGED[self.unit] then e:RegisterEvent(CHANGED[self.unit]) end
        self.display = self:DisplayUnit()
        e:RegisterEvent("PLAYER_ENTERING_WORLD")
        self:Check()
    else
        self:Stop()
    end
end

-- Every event (start, stop, delay, interruptible, a new target) comes down
-- to "what is the unit casting now?": a stopped cast may already have been
-- followed by the next one.
local ENDED = { UNIT_SPELLCAST_INTERRUPTED = "Interrupted", UNIT_SPELLCAST_FAILED = "Failed" }
local STARTED = { UNIT_SPELLCAST_START = true, UNIT_SPELLCAST_CHANNEL_START = true, UNIT_SPELLCAST_EMPOWER_START = true }

-- Is this event about the cast the bar shows? Compared by castGUID when
-- both are readable; otherwise "the unit isn't casting any more" decides.
function CastBar:IsShownCast(castGUID)
    if noneSecret(self.castGUID, castGUID) and self.castGUID ~= nil and castGUID ~= nil then -- secret-ok: checked first
        return castGUID == self.castGUID -- secret-ok: both checked
    end
    return not self:Casting()
end

local VEHICLE_EVENT = { UNIT_ENTERED_VEHICLE = true, UNIT_EXITED_VEHICLE = true, VEHICLE_UPDATE = true }

function CastBar:DisplayUnit()
    if self.unit == "player" and ns.InVehicle() then return "vehicle" end
    return self.unit
end

function CastBar:OnEvent(event, eventUnit, castGUID, _, fourth)
    -- Another unit now (or a loading screen): an ending cast belonged to
    -- the old one.
    if VEHICLE_EVENT[event] then
        -- Only a real swap starts over (VEHICLE_UPDATE also comes on a
        -- seat change that keeps the same frame).
        local display = self:DisplayUnit()
        if display == self.display then return end
        self.ending, self.castGUID, self.display = false, nil, display
        return self:Check()
    elseif event == CHANGED[self.unit] or event == "PLAYER_ENTERING_WORLD" then
        self.ending, self.castGUID = false, nil
        self.display = self:DisplayUnit()
    elseif eventUnit ~= nil and eventUnit ~= self.display then
        return -- the player's casts while the vehicle's show, or the reverse
    end
    if STARTED[event] then self.castGUID = castGUID end
    -- Only the cast this bar shows ends this way: a failed attempt while
    -- nothing shows, or of another spell during a cast, says nothing.
    local showing = self.frame:IsShown() and not self.ending
    local word = ENDED[event]
    if showing and not word then
        -- A channel stopped by an interrupt says who did it (recent
        -- clients); an empower that didn't complete was interrupted.
        if event == "UNIT_SPELLCAST_CHANNEL_STOP" and noneSecret(fourth) and fourth ~= nil then -- secret-ok: checked first
            word = "Interrupted"
        elseif event == "UNIT_SPELLCAST_EMPOWER_STOP" and noneSecret(fourth) and fourth == false then -- secret-ok: checked first
            word = "Interrupted"
        end
    end
    if word and showing and self:IsShownCast(castGUID) then
        return self:Ended(word)
    end
    self:Check()
end

-- Is the unit casting or channelling now? (castBarID is never secret.)
function CastBar:Casting()
    return select(10, UnitCastingInfo(self.display)) ~= nil or select(11, UnitChannelInfo(self.display)) ~= nil
end

-- Show whatever the unit is casting or channelling now, or hide.
function CastBar:Check()
    local unit = self.display
    local name, _, icon, startMs, endMs, _, _, notInterruptible, _, castBarID = UnitCastingInfo(unit)
    if castBarID ~= nil then
        return self:Start(false, false, name, icon, startMs, endMs, notInterruptible)
    end
    local cname, _, cicon, cstart, cend, _, cNotInterruptible, _, isEmpowered, stages, ccastBarID = UnitChannelInfo(unit)
    if ccastBarID ~= nil then
        -- isEmpowered is never secret.
        return self:Start(true, isEmpowered and true or false, cname, cicon, cstart, cend, cNotInterruptible, stages)
    end
    -- An ended cast fades out on its own; the stop event after it waits.
    if not self.ending then self:Stop() end
end

-- Interrupted or failed: full bar in the "bad" colour with the word, held
-- briefly, then faded out.
local HOLD, FADE = 0.4, 0.4
local function fadeUpdate(f, elapsed)
    local self = f.owner
    self.fadeLeft = self.fadeLeft - (elapsed or 0)
    if self.fadeLeft <= 0 then return self:Stop() end
    f:SetAlpha(math.min(1, self.fadeLeft / FADE))
end
function CastBar:Ended(word)
    local host = ns.host
    self.ending = true
    self.mode = nil
    self.bar:SetMinMaxValues(0, 1) -- also stops a timer duration
    self.bar:SetValue(1)
    self.bar:SetStatusBarColor(host:Color("bad"))
    self.name:SetText(word)
    self.time:SetText("")
    self.shield:SetAlpha(0)
    self.lock:SetAlpha(0)
    self:HideTicks()
    self.stageInfo = nil
    self.fadeLeft = HOLD + FADE
    self.frame:SetAlpha(1)
    self.frame:SetScript("OnUpdate", fadeUpdate)
end

function CastBar:HideTicks()
    for _, t in ipairs(self.ticks) do t:Hide() end
end

-- Marks where each empower stage begins (after the first), when the stage
-- lengths can be read.
-- Stage i (from 0) lasts GetUnitEmpowerStageDuration(unit, i) ms; stage
-- 0 is the wind-up, so a 3-stage spell gets 3 marks, the last where it is
-- fully charged and the hold begins (as the game's own bar).
function CastBar:Ticks(stages, totalMs)
    self:HideTicks()
    self.stageInfo = nil
    if not noneSecret(stages) or type(stages) ~= "number" or stages < 1 or not GetUnitEmpowerStageDuration
        or not (totalMs and totalMs > 0) then return end
    self.stageInfo = { stages, totalMs } -- placed again when the bar resizes
    local width = self.bar:GetWidth() or 0
    if width <= 0 then return end
    local at = 0
    for i = 0, stages - 1 do
        local d = GetUnitEmpowerStageDuration(self.display, i)
        if not noneSecret(d) or type(d) ~= "number" then return self:HideTicks() end
        if d <= 0 then break end
        at = at + d
        local t = self.ticks[i + 1]
        if not t then
            t = self.bar:CreateTexture(nil, "OVERLAY")
            t:SetTexture(WHITE)
            t:SetWidth(2)
            self.ticks[i + 1] = t
        end
        t:SetVertexColor(ns.host:Color("text"))
        t:SetAlpha(0.8)
        t:ClearAllPoints()
        t:SetPoint("TOP", self.bar, "TOPLEFT", width * at / totalMs, 0)
        t:SetPoint("BOTTOM", self.bar, "BOTTOMLEFT", width * at / totalMs, 0)
        t:Show()
    end
end

-- One OnUpdate for every bar, set only while a cast shows. State lives on
-- the bar so no closure is made per cast.
local CHECK_EVERY = 0.25 -- seconds between "still casting?" checks
local function onUpdate(f, elapsed)
    local self = f.owner
    elapsed = elapsed or 0
    local mode = self.mode
    -- "timer": the game moves the bar. "relative": readable times, values
    -- from 0 to the cast's length. "clock": secret times as the bar's
    -- range, value from the clock (no maths on the times).
    if mode == "relative" then
        local nowMs = GetTime() * 1000
        if self.drain then
            self.bar:SetValue(self.endMs - nowMs)
        else
            self.bar:SetValue(nowMs - self.startMs)
        end
    elseif mode == "clock" then
        self.bar:SetValue(GetTime() * 1000)
    end
    if self.showTime then
        self.textWait = self.textWait - elapsed
        if self.textWait <= 0 then
            self.textWait = TEXT_EVERY
            local left = self.endMs / 1000 - GetTime()
            self.time:SetFormattedText("%.1f", left > 0 and left or 0)
        end
    end
    -- A missed stop event must not leave the bar up (and this OnUpdate
    -- running): look again every CHECK_EVERY. castBarID is never secret.
    self.checkWait = self.checkWait - elapsed
    if self.checkWait <= 0 then
        self.checkWait = CHECK_EVERY
        if select(10, UnitCastingInfo(self.display)) == nil and select(11, UnitChannelInfo(self.display)) == nil then
            self:Stop()
        end
    end
end

-- StatusBar enums (12.x), with their documented values for safety.
local function enumValue(enum, key, default)
    local e = Enum and Enum[enum]
    return e and e[key] or default
end

-- The cast's duration object, from the API for its kind (pcall: the API
-- may refuse the unit). UnitCastingDuration is documented SecretReturns =
-- true, but in game its object is plain, in combat too (probe, 2026-11-25);
-- a secret one is never handed on (CastBar:Timer).
local function getDuration(unit, channel, empowered)
    if empowered then
        return UnitEmpoweredChannelDuration(unit, true) -- with the hold at max, as the game's bar
    elseif channel then
        return UnitChannelDuration(unit)
    end
    return UnitCastingDuration(unit)
end

-- Hands the cast's duration object to the bar, which then animates itself.
-- False when the client has no such API, the API returns nothing or a
-- secret (SetTimerDuration takes secrets only from the game's own code,
-- SecretArguments = "AllowedWhenUntainted"), or the bar raises an error.
-- A readable duration object may still hold secret times inside it
-- (HasSecretValues): those are not read here, the bar uses them.
function CastBar:Timer(channel, empowered)
    local bar = self.bar
    if not bar.SetTimerDuration then return false end
    if empowered then
        if not UnitEmpoweredChannelDuration then return false end
    elseif channel then
        if not UnitChannelDuration then return false end
    elseif not UnitCastingDuration then
        return false
    end
    local ok, duration = pcall(getDuration, self.display, channel, empowered)
    if not ok or not noneSecret(duration) or duration == nil then return false end -- secret-ok: checked first
    -- Channels drain, casts and empowered channels fill, as on the game's bar.
    local direction = channel and not empowered and enumValue("StatusBarTimerDirection", "RemainingTime", 1)
        or enumValue("StatusBarTimerDirection", "ElapsedTime", 0)
    return (pcall(bar.SetTimerDuration, bar, duration, enumValue("StatusBarInterpolation", "Immediate", 0), direction))
end

-- empowered: an empowered channel (Evoker), which fills like a cast and
-- holds at full for the hold-at-max time.
function CastBar:Start(channel, empowered, name, icon, startMs, endMs, notInterruptible, stages)
    local s, host = self:Settings(), ns.host
    self.ending = false
    self.frame:SetAlpha(1)
    local open = noneSecret(startMs, endMs)
    if empowered and open and GetUnitEmpowerHoldAtMaxTime then
        local hold = GetUnitEmpowerHoldAtMaxTime(self.display)
        if noneSecret(hold) and type(hold) == "number" then endMs = endMs + hold end
    end
    self.name:SetText(name)
    self.icon:SetTexture(icon)
    self.shield:SetAlphaFromBoolean(notInterruptible, 0.6, 0)
    self.lock:SetAlphaFromBoolean(notInterruptible, 1, 0)
    local colour = channel and not empowered and "good" or "accent"
    self.bar:SetStatusBarColor(host:Color(colour))
    -- Draining a channel without a duration object needs the times in Lua.
    self.drain = channel and open and not empowered
    if self:Timer(channel, empowered) then
        self.mode = "timer" -- no SetMinMaxValues after this: it clears the timer
    elseif open then
        self.mode = "relative"
        self.bar:SetMinMaxValues(0, endMs - startMs)
    else
        self.mode = "clock"
        self.bar:SetMinMaxValues(startMs, endMs)
    end
    self.showTime = s.showTime and open
    -- Secret times are kept only by the bar; the OnUpdate never reads them.
    if open then
        self.startMs, self.endMs = startMs, endMs
    else
        self.startMs, self.endMs = nil, nil
    end
    if not self.showTime then self.time:SetText("") end
    if empowered and open then
        self:Ticks(stages, endMs - startMs)
    else
        self.stageInfo = nil
        self:HideTicks()
    end
    self.textWait, self.checkWait = 0, CHECK_EVERY
    onUpdate(self.frame, 0)
    self.frame:SetScript("OnUpdate", onUpdate)
    self.frame:Show()
end

function CastBar:Stop()
    self.ending = false
    self.mode = nil
    self.bar:SetMinMaxValues(0, 0) -- lets go of a timer's duration object
    self.frame:SetScript("OnUpdate", nil)
    self.frame:Hide()
    self.frame:SetAlpha(1)
end
