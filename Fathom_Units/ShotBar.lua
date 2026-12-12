-- Fathom_Units: the shot timer, a bar for your repeating ranged attacks:
-- Auto Shot, wands, and Shoot or Throw. It fills from one shot to the next.
--
-- Melee swings are not shown: the game gives addons no event for them and
-- hides the attack speed in combat. Ranged shots are reported one by one
-- (UNIT_SPELLCAST_SUCCEEDED), so the bar times real shots.
--
-- How long a shot cycle takes is learned, in this order: the ranged speed
-- when it is readable (usually out of combat); the interval between two
-- clean shots in this run (it follows haste); the last readable speed; and,
-- when only a secret speed is on offer, the secret itself, handed to the bar
-- as its range and nothing else (no maths, no storing). With none of these
-- the bar shows without a fill.
--
-- The bar never predicts the next shot. When the cycle's time is up and no
-- shot has come (moving, casting, out of range), it stays full and dims
-- until the shot goes. Intervals with another cast between them are never
-- used as the shot speed (Aimed Shot and Multi-Shot change the cycle).
--
-- The states (ShotBar.state): "hidden", "waiting" (a run is on, no shot
-- yet), "running", "held" (full, waiting for a late shot) and "ending"
-- (held for a moment, then faded out).
--
-- A shot learned as the shot speed must be on time: an interval that ends a
-- "held" cycle (the shot was late, with a plain duration known) is not
-- learned. Only when two late intervals in a row agree within LATE_AGREE
-- seconds is the longer one learned, so a real attack-speed slow still
-- adjusts the bar, up to the cap (a quarter over the cached speed in
-- combat); a stronger slow is never learned, and the bar holds each cycle.
--
-- A shot that arrives within STOP_GRACE seconds after STOP_AUTOREPEAT_SPELL,
-- for the run's own spell, is that run's last shot, not a new run.
--
-- The clip mark is for WoW Forever only (interface below 20000): on the
-- 12.x client it never draws, whatever the saved setting.
--
-- A missed STOP event must not leave the bar up. While waiting, held, or
-- running without a plain duration, every CHECK_EVERY seconds the game is
-- asked whether the spell is still on (a plain false ends the run), and a run
-- with no shot for QUIET_MAX seconds ends whatever the game says.
--
-- Sizes come from the settings, never read back from the frames: the bar may
-- hold a secret range.

local _, ns = ...

local ShotBar = {}
ShotBar.__index = ShotBar
ns.ShotBar = ShotBar

local WHITE = "Interface\\Buttons\\WHITE8x8"

-- Auto Shot, Shoot (wand), Shoot Bow, Shoot Gun, Shoot Crossbow and Throw.
-- ORDER is the one list; SPELLS is built from it for lookups.
local ORDER = { 75, 5019, 2480, 7918, 7919, 2764 }
ShotBar.SPELLS = {}
for _, id in ipairs(ORDER) do ShotBar.SPELLS[id] = true end
ShotBar.CLIP = 0.5 -- the last seconds of an Auto Shot cycle, when moving delays the shot
ShotBar.HOLD = 0.4 -- seconds a stopped bar stays up, then fades over FADE
ShotBar.FADE = 0.4 -- (the hold and fade timing matches CastBar.lua's)
ShotBar.MIN_SHOT = 0.5 -- the shortest interval accepted as a measurement
ShotBar.MAX_SHOT = 5.0 -- the cap used only when nothing is cached or measured
ShotBar.CAP_CACHED = 1.25 -- an interval may be this many times the cached speed
ShotBar.CAP_MEASURED = 1.5 -- an interval may be this many times the last measured one
ShotBar.LATE_SLACK = 0.15 -- an interval this many seconds over the known duration is a late shot
ShotBar.LATE_AGREE = 0.2 -- two late intervals this close (seconds) agree: the longer one is learned
ShotBar.STOP_GRACE = 0.5 -- a shot this soon after a STOP is that run's last shot

local SPELLS, CLIP, HOLD, FADE = ShotBar.SPELLS, ShotBar.CLIP, ShotBar.HOLD, ShotBar.FADE
local MIN_SHOT, MAX_SHOT = ShotBar.MIN_SHOT, ShotBar.MAX_SHOT
local CAP_CACHED, CAP_MEASURED = ShotBar.CAP_CACHED, ShotBar.CAP_MEASURED
local LATE_SLACK, LATE_AGREE, STOP_GRACE = ShotBar.LATE_SLACK, ShotBar.LATE_AGREE, ShotBar.STOP_GRACE
-- Main hand, off hand, ranged, and the bag slots (20-23): on WoW Forever a
-- quiver or ammo pouch there changes the ranged speed.
local WEAPON_SLOTS = { [16] = true, [17] = true, [18] = true, [20] = true, [21] = true, [22] = true, [23] = true }
local AUTO_SHOT = 75
local TEXT_EVERY = 0.1 -- seconds between time text updates
local CHECK_EVERY = 0.25 -- seconds between "is it still on?" checks
local QUIET_MAX = 10 -- seconds with no shot (from the run's start or the last shot) that end a run

local noneSecret, readable, number = Fathom.Secret.NoneSecret, Fathom.Secret.Readable, Fathom.Secret.Number

local EVENTS = {
    "START_AUTOREPEAT_SPELL", "STOP_AUTOREPEAT_SPELL", "PLAYER_ENTERING_WORLD", "PLAYER_REGEN_ENABLED",
    "PLAYER_EQUIPMENT_CHANGED",
}

-- The clip mark is for WoW Forever only (interface below 20000). The build's
-- interface number is read through the secret helpers; unreadable counts as
-- not Forever. Read each time: it is cheap, and a client never changes.
function ShotBar.ClipAvailable()
    local get = _G.GetBuildInfo
    if type(get) ~= "function" then return false end
    local iface = number(select(4, get()))
    return iface ~= nil and iface < 20000
end

-- The player's ranged speed as the game gives it: a number, a secret, or nil
-- (no ranged weapon, or no such function).
local function rangedSpeed()
    if type(UnitRangedDamage) ~= "function" then return nil end
    return UnitRangedDamage("player")
end

-- Is this spell on auto-repeat? true or false when the game says so as a
-- plain boolean, nil when it can't be asked or the answer is unclear.
local function autoRepeat(id)
    local api = C_Spell and C_Spell.IsAutoRepeatSpell
    if type(api) ~= "function" then return nil end
    local ok, on = pcall(api, id)
    if not ok or not noneSecret(on) then return nil end
    if on == true then return true end -- secret-ok: checked first
    if on == false then return false end -- secret-ok: checked first
    return nil
end

-- The first ranged spell the game says is on auto-repeat, or nil.
local function activeSpell()
    for _, id in ipairs(ORDER) do
        if autoRepeat(id) == true then return id end
    end
    return nil
end

-- Is the run's spell (or any ranged spell, when it isn't known yet) still on
-- auto-repeat? true, false, or nil when the game doesn't say.
local function stillOn(spell)
    if spell then return autoRepeat(spell) end
    local answered = false
    for _, id in ipairs(ORDER) do
        local on = autoRepeat(id)
        if on then return true end
        if on == false then answered = true end
    end
    if answered then return false end
    return nil
end

function ns.NewShotBar()
    local f = CreateFrame("Frame", "FathomUnits_shot", UIParent)
    local self = setmetatable({ frame = f, state = "hidden", enabled = false }, ShotBar)
    f.owner = self
    f:Hide()
    f.bg = f:CreateTexture(nil, "BACKGROUND")
    f.bg:SetTexture(WHITE)
    f.bg:SetAllPoints()
    self.bar = CreateFrame("StatusBar", nil, f)
    self.bar:SetStatusBarTexture(WHITE)
    self.bar:SetMinMaxValues(0, 1)
    self.bar:SetValue(0)
    -- The last CLIP seconds of the cycle: a band at the bar's right end and
    -- a line where it starts (never colour alone).
    self.band = self.bar:CreateTexture(nil, "OVERLAY", nil, 0)
    self.band:SetTexture(WHITE)
    self.band:SetPoint("TOPRIGHT", self.bar, "TOPRIGHT")
    self.band:SetPoint("BOTTOMRIGHT", self.bar, "BOTTOMRIGHT")
    self.band:SetWidth(2)
    self.band:SetAlpha(0.45)
    self.band:Hide()
    self.edge = self.bar:CreateTexture(nil, "OVERLAY", nil, 1)
    self.edge:SetTexture(WHITE)
    self.edge:SetPoint("TOPRIGHT", self.band, "TOPLEFT")
    self.edge:SetPoint("BOTTOMRIGHT", self.band, "BOTTOMLEFT")
    self.edge:SetWidth(2)
    self.edge:SetAlpha(0.8)
    self.edge:Hide()
    self.time = self.bar:CreateFontString(nil, "OVERLAY")
    self.time:SetDrawLayer("OVERLAY", 7)
    self.time:SetJustifyH("RIGHT")
    self.bar:SetScript("OnSizeChanged", function()
        if self.band:IsShown() then self:Place() end
    end)
    self.events = CreateFrame("Frame", nil, UIParent)
    self.events:SetScript("OnEvent", function(_, event, ...) self:OnEvent(event, ...) end)
    return self
end

function ShotBar.Settings(_) -- one shot bar: no per-instance key, called as self:Settings()
    return ns.host:GetDB().shot
end

-- Plain frame (not secure): layout may run any time, hidden or not.
function ShotBar:Layout()
    local s, f = self:Settings(), self.frame
    f:SetSize(s.width, s.height)
    self.bar:ClearAllPoints()
    self.bar:SetPoint("TOPLEFT", 1, -1)
    self.bar:SetPoint("BOTTOMRIGHT", -1, 1)
    self.time:ClearAllPoints()
    self.time:SetPoint("RIGHT", -3, 0)
    self:Style()
    local state = self.state
    if state == "waiting" or state == "running" or state == "held" then
        self:Marks()
        self:Text()
    end
end

-- The fill's colour follows the state: dim while held, never reset blindly.
function ShotBar:Fill()
    self.bar:SetStatusBarColor(ns.host:Color(self.dim and "dim" or "good"))
end

function ShotBar:Style()
    local host = ns.host
    local r, g, b = host:Color("surface")
    self.frame.bg:SetVertexColor(r, g, b, 1)
    self:Fill()
    r, g, b = host:Color("warn")
    self.band:SetVertexColor(r, g, b)
    r, g, b = host:Color("text")
    self.edge:SetVertexColor(r, g, b)
    host:SetFont(self.time, "mono", 10, "OUTLINE", math.max(1, self:Settings().height - 4))
    self.time:SetTextColor(host:Color("text"))
end

---------------------------------------------------------------------------
-- The cycle's length
---------------------------------------------------------------------------

-- Reads the ranged speed; keeps it as the cache when it is a readable number
-- above 0. Returns that number, or nil.
function ShotBar:Cache()
    local speed = number(rangedSpeed())
    if speed and speed > 0 then
        self.cached = speed
        return speed
    end
    return nil
end

-- Chooses the cycle's length (duration) and where it came from (source), and
-- sets the bar's range to match. A secret speed goes to the bar as its range
-- and is never compared, stored or formatted.
function ShotBar:Pick()
    local bar = self.bar
    local speed = rangedSpeed()
    local plain = number(speed)
    if plain and plain > 0 then
        self.cached = plain
        self.duration, self.source = plain, "speed"
    elseif self.measured then
        self.duration, self.source = self.measured, "measured"
    elseif self.cached then
        self.duration, self.source = self.cached, "cached"
    else
        self.duration, self.source = nil, nil
        -- type() answers for a secret too and compares nothing.
        if plain == nil and type(speed) ~= "nil" then -- secret-ok: type() only
            if pcall(bar.SetMinMaxValues, bar, 0, speed) then self.source = "secret" end
        end
    end
    if self.duration then
        bar:SetMinMaxValues(0, self.duration)
    elseif not self.source then
        bar:SetMinMaxValues(0, 1)
    end
end

-- An interval between two shots that counts as the shot speed (nil if not).
-- A late shot (the interval is over the known plain duration by LATE_SLACK,
-- as when the bar was held) is not learned on its own: the first one is
-- remembered (lateInterval); a second in a row within LATE_AGREE of it
-- teaches the longer of the two. An on-time shot forgets the remembered one.
function ShotBar:Interval(now)
    if not (self.prevOK and self.lastShot) or self.foreign then
        self.lateInterval = nil
        return nil
    end
    local interval = now - self.lastShot
    local cap = self.cached and self.cached * CAP_CACHED or self.measured and self.measured * CAP_MEASURED or MAX_SHOT
    if not (interval >= MIN_SHOT and interval <= cap) then
        self.lateInterval = nil
        return nil
    end
    local d = self.duration
    if d and interval > d + LATE_SLACK then
        local before = self.lateInterval
        if before and math.abs(interval - before) <= LATE_AGREE then
            self.lateInterval = nil
            return math.max(interval, before)
        end
        self.lateInterval = interval
        return nil
    end
    self.lateInterval = nil
    return interval
end

---------------------------------------------------------------------------
-- What the bar shows
---------------------------------------------------------------------------

-- The clip band and its line: Auto Shot only, with a plain duration, while
-- the cycle shows.
function ShotBar:Marks()
    local state = self.state
    local on = ShotBar.ClipAvailable() and self:Settings().clipMark and self.spell == AUTO_SHOT and self.duration ~= nil
        and (state == "running" or state == "held")
    on = on and true or false
    self.band:SetShown(on)
    self.edge:SetShown(on)
    if on then self:Place() end
end

function ShotBar:Place()
    local d = self.duration
    if not d or d <= 0 then return end
    local w = self:Settings().width - 2 -- the bar's width: the 1 px inset on each side
    self.band:SetWidth(math.max(2, w * math.min(CLIP, d) / d))
end

-- The time left, when it is wanted and known.
function ShotBar:Text()
    local state, d = self.state, self.duration
    if self:Settings().showTime and d and self.lastShot and (state == "running" or state == "held") then
        local left = 0
        if state == "running" then left = math.max(0, d - (GetTime() - self.lastShot)) end
        self.time:SetFormattedText("%.1f", left)
    else
        self.time:SetText("")
    end
end

-- The bar's value for the state; a full cycle goes to "held".
function ShotBar:Tick()
    local state, bar, d = self.state, self.bar, self.duration
    if state == "running" then
        local elapsed = GetTime() - self.lastShot
        if d then
            if elapsed >= d then return self:Hold() end
            bar:SetValue(elapsed)
        elseif self.source == "secret" then
            bar:SetValue(elapsed) -- the range is the secret speed
        else
            bar:SetValue(0)
        end
    elseif state == "held" then
        bar:SetValue(d or 0)
    elseif state == "waiting" then
        bar:SetValue(0)
    end
end

-- Everything for the current state.
function ShotBar:Paint()
    self:Fill()
    self:Marks()
    self:Tick()
    self:Text()
end

function ShotBar:Hold()
    self.state, self.dim = "held", true
    self.bar:SetValue(self.duration or 0)
    self:Fill()
    self:Text()
end

---------------------------------------------------------------------------
-- Runs
---------------------------------------------------------------------------

local function onUpdate(f, elapsed)
    local self = f.owner
    elapsed = elapsed or 0
    self:Tick()
    self.textWait = self.textWait - elapsed
    if self.textWait <= 0 then
        self.textWait = TEXT_EVERY
        self:Text()
    end
    local state = self.state
    if state == "waiting" or state == "held" or state == "running" and not self.duration then
        self.checkWait = self.checkWait - elapsed
        if self.checkWait <= 0 then
            self.checkWait = CHECK_EVERY
            -- A missed stop event must not leave the bar up.
            if stillOn(self.spell) == false or GetTime() - self.quietSince >= QUIET_MAX then self:End() end
        end
    end
end

local function fadeUpdate(f, elapsed)
    local self = f.owner
    self.fadeLeft = self.fadeLeft - (elapsed or 0)
    if self.fadeLeft <= 0 then return self:Hide() end
    f:SetAlpha(math.min(1, self.fadeLeft / FADE))
end

-- Gone at once (a loading screen, or the bar turned off).
function ShotBar:Hide()
    self.state, self.dim = "hidden", false
    self.frame:SetScript("OnUpdate", nil)
    self.frame:Hide()
    self.frame:SetAlpha(1)
    self.band:Hide()
    self.edge:Hide()
    self.time:SetText("")
    self.bar:SetValue(0)
end

-- A run starts: by the game's start event (spell nil, or the ranged spell
-- the game says is on) or by a shot (its spell).
function ShotBar:StartRun(spell)
    local previous = self.spell
    self.measured, self.prevOK, self.foreign, self.dim = nil, false, false, false
    self.lateInterval, self.stoppedAt = nil, nil
    self.frame:SetAlpha(1)
    self.spell = spell
    if not spell then self.spell = activeSpell() end
    self:Pick()
    -- A cycle from just before is still under way.
    local d, now = self.duration, GetTime()
    if self.lastShot and d and now - self.lastShot < d then
        self.spell = self.spell or previous
        self.state = "running"
    else
        self.state = "waiting"
    end
    self.textWait, self.checkWait, self.quietSince = 0, CHECK_EVERY, now
    self.frame:SetScript("OnUpdate", onUpdate)
    self.frame:Show()
    self:Paint()
end

-- The run is over: held for a moment, then faded out.
function ShotBar:End()
    local state = self.state
    if state ~= "waiting" and state ~= "running" and state ~= "held" then return end
    self:Tick()
    self.state = "ending"
    self.fadeLeft = HOLD + FADE
    self.frame:SetAlpha(1)
    self.frame:SetScript("OnUpdate", fadeUpdate)
end

-- A shot went. The interval to the one before it is used only when nothing
-- else was cast in between (Aimed Shot, Multi-Shot) and it is plausible.
function ShotBar:Shot(id)
    local state, now = self.state, GetTime()
    if state == "ending" and self.stoppedAt and id == self.spell and now - self.stoppedAt <= STOP_GRACE then
        -- The run's last shot, arriving just after the STOP: not a new run.
        self.lastShot, self.quietSince, self.prevOK, self.foreign = now, now, true, false
        return
    end
    if state == "hidden" or state == "ending" then self:StartRun(id) end
    local same = self.spell == id
    if not same then self.measured, self.lateInterval = nil, nil end
    local interval = same and self:Interval(now) or nil
    if interval then self.measured = interval end
    self.foreign, self.prevOK = false, true
    self.lastShot, self.spell, self.quietSince = now, id, now
    self.state, self.dim = "running", false
    self:Pick()
    self:Paint()
end

-- Re-reads the speed and shows the cycle's length again.
function ShotBar:Refresh()
    local state = self.state
    if state == "ending" then
        self:Cache()
        return
    end
    self:Pick()
    if state == "hidden" then return end
    -- A longer or unknown cycle than before: not late after all.
    if state == "held" and not (self.duration and GetTime() - self.lastShot >= self.duration) then
        self.state, self.dim = "running", false
    end
    self:Paint()
end

function ShotBar:OnEvent(event, unit, _, id)
    if event == "UNIT_SPELLCAST_SUCCEEDED" then
        if readable(id) and SPELLS[id] then -- secret-ok: checked first
            self:Shot(id)
        else
            self.foreign = true -- a secret or other spell: not a shot
        end
    elseif event == "UNIT_SPELLCAST_START" then
        -- The shot's own cast (a wand's) is not foreign; anything else is.
        local own = readable(id) and SPELLS[id] and (self.spell == nil or self.spell == id) -- secret-ok: checked first
        if not own then self.foreign = true end
    elseif event == "START_AUTOREPEAT_SPELL" then
        local state = self.state
        if state == "hidden" or state == "ending" then
            self:StartRun(nil)
        elseif not self.spell then
            self.spell = activeSpell()
            self:Marks()
        end
    elseif event == "STOP_AUTOREPEAT_SPELL" then
        local state = self.state
        if state == "waiting" or state == "running" or state == "held" then self.stoppedAt = GetTime() end
        self:End()
    elseif event == "PLAYER_ENTERING_WORLD" then
        self:Reset()
    elseif event == "PLAYER_EQUIPMENT_CHANGED" then
        -- Only the weapon and bag slots (WEAPON_SLOTS) matter; a trinket
        -- or armour change leaves everything alone. An unreadable
        -- slot is taken as a weapon one.
        local slot = number(unit)
        if slot and not WEAPON_SLOTS[slot] then return end
        -- The weapon may have changed: the measured interval is the old
        -- weapon's, so it always goes. The cached speed is replaced by the
        -- new one when it can be read, and dropped when it can't (the old
        -- weapon's speed would be wrong).
        -- prevOK goes too: the gap between the last old-weapon shot and the
        -- first new one is never measured.
        self.measured, self.prevOK, self.lateInterval = nil, false, nil
        if not self:Cache() then self.cached = nil end
        self:Refresh()
    else -- PLAYER_REGEN_ENABLED, UNIT_RANGEDDAMAGE
        self:Refresh()
    end
end

-- A loading screen: start over, then pick up a run that is still on.
function ShotBar:Reset()
    self:Hide()
    self.lastShot, self.measured, self.spell, self.prevOK, self.foreign = nil, nil, nil, false, false
    self.lateInterval, self.stoppedAt = nil, nil
    self:Refresh()
    local id = activeSpell()
    if id then self:StartRun(id) end
end

function ShotBar:Enable(on)
    local e = self.events
    e:UnregisterAllEvents()
    if on then
        e:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
        e:RegisterUnitEvent("UNIT_SPELLCAST_START", "player")
        for _, event in ipairs(EVENTS) do e:RegisterEvent(event) end
        -- Not known to exist on every client: fewer refreshes without it.
        pcall(e.RegisterUnitEvent, e, "UNIT_RANGEDDAMAGE", "player")
        if not self.enabled then
            self.enabled = true
            self:Hide()
            self:Refresh()
            -- Turned on while a ranged spell is already on: a run at once.
            local id = activeSpell()
            if id then self:StartRun(id) end
        end
    else
        self.enabled = false
        self:Hide()
    end
end
