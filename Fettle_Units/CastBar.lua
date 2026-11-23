-- Fettle_Units: cast bars for the player, target and focus (roadmap 2.3;
-- docs/fettle/DESIGN.md, "Cast bars").
--
-- Cast times may be secret. The bar takes them as its min and max (allowed
-- with secrets) and an OnUpdate, which exists only while a cast shows, sets
-- the value to GetTime() in milliseconds. Remaining-time text and draining
-- channels need maths on the times, so they only happen when the times are
-- readable; a channel with secret times fills instead, and so does an
-- empowered channel (Evoker), as in the game's own bar. "Is it casting?" is
-- answered by castBarID, which is never secret.

local _, ns = ...

local CastBar = {}
CastBar.__index = CastBar
ns.CastBar = CastBar

local WHITE = "Interface\\Buttons\\WHITE8x8"
local TEXT_EVERY = 0.1 -- seconds between remaining-time text updates

local function readable(...)
    if not issecretvalue then return true end
    for i = 1, select("#", ...) do
        if issecretvalue((select(i, ...))) then return false end -- secret-ok
    end
    return true
end

local EVENTS = {
    "UNIT_SPELLCAST_START", "UNIT_SPELLCAST_STOP", "UNIT_SPELLCAST_FAILED", "UNIT_SPELLCAST_INTERRUPTED",
    "UNIT_SPELLCAST_DELAYED", "UNIT_SPELLCAST_CHANNEL_START", "UNIT_SPELLCAST_CHANNEL_UPDATE",
    "UNIT_SPELLCAST_CHANNEL_STOP", "UNIT_SPELLCAST_INTERRUPTIBLE", "UNIT_SPELLCAST_NOT_INTERRUPTIBLE",
    "UNIT_SPELLCAST_EMPOWER_START", "UNIT_SPELLCAST_EMPOWER_UPDATE", "UNIT_SPELLCAST_EMPOWER_STOP",
}
-- Events meaning "another unit now": look for a cast in progress.
local CHANGED = { target = "PLAYER_TARGET_CHANGED", focus = "PLAYER_FOCUS_CHANGED" }

function ns.NewCastBar(key, unit, label)
    local f = CreateFrame("Frame", "FettleUnits_cast_" .. key, UIParent)
    local self = setmetatable({ key = key, unit = unit, frame = f, label = label }, CastBar)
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
    self.name = self.bar:CreateFontString(nil, "OVERLAY")
    self.time = self.bar:CreateFontString(nil, "OVERLAY")
    self.name:SetJustifyH("LEFT")
    self.name:SetWordWrap(false)
    self.time:SetJustifyH("RIGHT")
    self.events = CreateFrame("Frame", nil, UIParent)
    self.events:SetScript("OnEvent", function(_, event) self:OnEvent(event) end)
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
    self.name:ClearAllPoints()
    self.name:SetPoint("LEFT", 4, 0)
    self.name:SetPoint("RIGHT", -40, 0)
    self.time:ClearAllPoints()
    self.time:SetPoint("RIGHT", -4, 0)
    self.time:SetShown(s.showTime)
    self:Style()
end

function CastBar:Style()
    local host = ns.host
    self.frame.bg:SetVertexColor(host:Color("surface"))
    self.shield:SetVertexColor(host:Color("dim"))
    host:SetFont(self.name, "body", 11, "OUTLINE")
    host:SetFont(self.time, "mono", 10, "OUTLINE")
    self.name:SetTextColor(host:Color("text"))
    self.time:SetTextColor(host:Color("text"))
end

function CastBar:Enable(on)
    local e = self.events
    e:UnregisterAllEvents()
    if on then
        for _, event in ipairs(EVENTS) do e:RegisterUnitEvent(event, self.unit) end
        if CHANGED[self.unit] then e:RegisterEvent(CHANGED[self.unit]) end
        e:RegisterEvent("PLAYER_ENTERING_WORLD")
        self:Check()
    else
        self:Stop()
    end
end

-- Every event (start, stop, delay, interruptible, a new target) comes down
-- to "what is the unit casting now?": a stopped cast may already have been
-- followed by the next one.
function CastBar:OnEvent()
    self:Check()
end

-- Show whatever the unit is casting or channelling now, or hide.
function CastBar:Check()
    local unit = self.unit
    local name, _, icon, startMs, endMs, _, _, notInterruptible, _, castBarID = UnitCastingInfo(unit)
    if castBarID ~= nil then
        return self:Start(false, false, name, icon, startMs, endMs, notInterruptible)
    end
    local cname, _, cicon, cstart, cend, _, cNotInterruptible, _, isEmpowered, _, ccastBarID = UnitChannelInfo(unit)
    if ccastBarID ~= nil then
        -- isEmpowered is never secret.
        return self:Start(true, isEmpowered and true or false, cname, cicon, cstart, cend, cNotInterruptible)
    end
    self:Stop()
end

-- One OnUpdate for every bar, set only while a cast shows. State lives on
-- the bar so no closure is made per cast.
local CHECK_EVERY = 0.25 -- seconds between "still casting?" checks
local function onUpdate(f, elapsed)
    local self = f.owner
    local nowMs = GetTime() * 1000
    if self.drain then
        self.bar:SetValue(self.startMs + self.endMs - nowMs)
    else
        self.bar:SetValue(nowMs)
    end
    if self.showTime then
        self.textWait = self.textWait - (elapsed or 0)
        if self.textWait <= 0 then
            self.textWait = TEXT_EVERY
            local left = (self.endMs - nowMs) / 1000
            self.time:SetFormattedText("%.1f", left > 0 and left or 0)
        end
    end
    -- A missed stop event must not leave the bar up (and this OnUpdate
    -- running): look again every CHECK_EVERY. castBarID is never secret.
    self.checkWait = self.checkWait - (elapsed or 0)
    if self.checkWait <= 0 then
        self.checkWait = CHECK_EVERY
        if select(10, UnitCastingInfo(self.unit)) == nil and select(11, UnitChannelInfo(self.unit)) == nil then
            self:Stop()
        end
    end
end

-- empowered: an empowered channel (Evoker), which fills like a cast and
-- holds at full for the hold-at-max time.
function CastBar:Start(channel, empowered, name, icon, startMs, endMs, notInterruptible)
    local s, host = self:Settings(), ns.host
    local open = readable(startMs, endMs)
    if empowered and open and GetUnitEmpowerHoldAtMaxTime then
        local hold = GetUnitEmpowerHoldAtMaxTime(self.unit)
        if readable(hold) and type(hold) == "number" then endMs = endMs + hold end
    end
    self.name:SetText(name)
    self.icon:SetTexture(icon)
    self.shield:SetAlphaFromBoolean(notInterruptible, 0.6, 0)
    local colour = channel and not empowered and "good" or "accent"
    self.bar:SetStatusBarColor(host:Color(colour))
    self.bar:SetMinMaxValues(startMs, endMs)
    -- Draining a channel and showing time left need the times in Lua.
    self.drain = channel and open and not empowered
    self.showTime = s.showTime and open
    -- Secret times are kept only by the bar; the OnUpdate never reads them.
    if open then
        self.startMs, self.endMs = startMs, endMs
    else
        self.startMs, self.endMs = nil, nil
    end
    if not self.showTime then self.time:SetText("") end
    self.textWait, self.checkWait = 0, CHECK_EVERY
    onUpdate(self.frame, 0)
    self.frame:SetScript("OnUpdate", onUpdate)
    self.frame:Show()
end

function CastBar:Stop()
    self.frame:SetScript("OnUpdate", nil)
    self.frame:Hide()
end
