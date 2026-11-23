-- Fettle_Units: one unit frame. A SecureUnitButton (so targeting, the
-- unit menu and Blizzard's Click Bindings work in combat) with a health bar,
-- an optional power bar and texts. Health and power values are always
-- passed straight to the widgets, never into Lua maths: UnitHealth is
-- secret in combat. Sizes are our own stored numbers, never read back from
-- a bar that was given a secret.

local _, ns = ...
-- luacheck: globals ClickCastFrames

local UnitFrame = {}
UnitFrame.__index = UnitFrame
ns.UnitFrame = UnitFrame

local WHITE = "Interface\\Buttons\\WHITE8x8"
local PAD = 1

local function readable(v)
    return v ~= nil and not (issecretvalue and issecretvalue(v)) -- secret-ok
end

-- Health as percent text: a 0..1 value scaled to 0..100 by a curve, so no
-- maths happens on the (secret) value in Lua.
local percentCurve
local function healthPercent(unit)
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

local function bar(parent)
    local b = CreateFrame("StatusBar", nil, parent)
    b:SetStatusBarTexture(WHITE)
    b.bg = b:CreateTexture(nil, "BACKGROUND")
    b.bg:SetTexture(WHITE)
    b.bg:SetAllPoints()
    return b
end

-- key: the settings key ("player", "target", "focus", ...).
function ns.NewUnitFrame(key, unit, label)
    local f = CreateFrame("Button", "FettleUnits_" .. key, UIParent, "SecureUnitButtonTemplate")
    local self = setmetatable({ key = key, unit = unit, frame = f, label = label }, UnitFrame)
    f:SetAttribute("unit", unit)
    f:SetAttribute("*type1", "target")
    f:SetAttribute("*type2", "togglemenu")
    f:RegisterForClicks("AnyUp")
    -- No toggleForVehicle yet: clicks would go to the vehicle while the
    -- frame still shows the player (vehicle swap is ROADMAP 2.15).
    -- Clique and other click-casting addons look here.
    ClickCastFrames = ClickCastFrames or {}
    ClickCastFrames[f] = true

    f.bg = f:CreateTexture(nil, "BACKGROUND")
    f.bg:SetTexture(WHITE)
    f.bg:SetAllPoints()
    self.health = bar(f)
    self.power = bar(f)
    local text = CreateFrame("Frame", nil, f)
    text:SetAllPoints()
    text:SetFrameLevel(self.health:GetFrameLevel() + 2)
    self.name = text:CreateFontString(nil, "OVERLAY")
    self.level = text:CreateFontString(nil, "OVERLAY")
    self.healthText = text:CreateFontString(nil, "OVERLAY")
    self.status = text:CreateFontString(nil, "OVERLAY") -- Dead, Offline
    self.name:SetJustifyH("LEFT")
    self.healthText:SetJustifyH("RIGHT")
    self.name:SetWordWrap(false)

    self.events = CreateFrame("Frame", nil, f)
    self.events:SetScript("OnEvent", function(_, event) self:OnEvent(event) end)
    return self
end

function UnitFrame:Settings()
    return ns.host:GetDB()[self.key]
end

-- Size and inner layout. Secure frame: out of combat only.
function UnitFrame:Layout()
    local s = self:Settings()
    ns.host:RunOutOfCombat(function()
        local f = self.frame
        f:SetSize(s.width, s.height)
        -- Keep at least 4 px of health bar whatever the sliders say.
        local powerH = s.showPower and math.min(s.powerHeight, s.height - 3 * PAD - 4) or 0
        if powerH < 1 then powerH = 0 end
        self.health:ClearAllPoints()
        self.health:SetPoint("TOPLEFT", PAD, -PAD)
        self.health:SetPoint("TOPRIGHT", -PAD, -PAD)
        self.health:SetHeight(s.height - 2 * PAD - (powerH > 0 and powerH + PAD or 0))
        self.power:ClearAllPoints()
        self.power:SetPoint("BOTTOMLEFT", PAD, PAD)
        self.power:SetPoint("BOTTOMRIGHT", -PAD, PAD)
        self.power:SetHeight(math.max(1, powerH))
        self.power:SetShown(powerH > 0)
        self.name:ClearAllPoints()
        self.name:SetPoint("LEFT", self.health, "LEFT", 6, 0)
        -- Room for the health text only when there is one.
        self.name:SetPoint("RIGHT", self.health, "RIGHT", s.healthText == "none" and -6 or -60, 0)
        self.level:ClearAllPoints()
        self.level:SetPoint("BOTTOMLEFT", f, "TOPLEFT", 2, 2)
        self.healthText:ClearAllPoints()
        self.healthText:SetPoint("RIGHT", self.health, "RIGHT", -6, 0)
        self.status:ClearAllPoints()
        self.status:SetPoint("CENTER", self.health, "CENTER")
        self.name:SetShown(s.showName)
        self.level:SetShown(s.showLevel)
        self.healthText:SetShown(s.healthText ~= "none")
    end, "layout:" .. self.key)
    self:Style()
end

function UnitFrame:Style()
    local host = ns.host
    self.frame.bg:SetVertexColor(host:Color("line"))
    self.health.bg:SetVertexColor(host:Color("surface"))
    self.power.bg:SetVertexColor(host:Color("surface"))
    host:SetFont(self.name, "bodyBold", 12, "OUTLINE")
    host:SetFont(self.level, "body", 11, "OUTLINE")
    host:SetFont(self.healthText, "body", 11, "OUTLINE")
    host:SetFont(self.status, "bodyBold", 12, "OUTLINE")
    self.name:SetTextColor(host:Color("text"))
    self.level:SetTextColor(host:Color("muted"))
    self.healthText:SetTextColor(host:Color("text"))
    self.status:SetTextColor(host:Color("muted"))
    self:Update()
end

-- Events for this frame's unit only.
local UNIT_EVENTS = {
    "UNIT_HEALTH", "UNIT_MAXHEALTH", "UNIT_POWER_FREQUENT", "UNIT_MAXPOWER", "UNIT_DISPLAYPOWER",
    "UNIT_NAME_UPDATE", "UNIT_LEVEL", "UNIT_CONNECTION", "UNIT_FACTION", "UNIT_FLAGS",
}

-- Events that mean "a different unit now": a full update.
local CHANGED = {
    target = { "PLAYER_TARGET_CHANGED" },
    focus = { "PLAYER_FOCUS_CHANGED" },
    pet = { "UNIT_PET", "UNIT_ENTERED_VEHICLE", "UNIT_EXITED_VEHICLE", "PET_UI_UPDATE" }, -- UNIT_* for the player
    targettarget = { "PLAYER_TARGET_CHANGED", "UNIT_TARGET" }, -- UNIT_TARGET for "target"
}
-- Units the game sends no unit events for: polled while shown.
local POLLED = { targettarget = 0.25 }

function UnitFrame:Enable(on)
    local e = self.events
    e:UnregisterAllEvents()
    e:SetScript("OnUpdate", nil)
    if on then
        if not POLLED[self.unit] then
            for _, event in ipairs(UNIT_EVENTS) do e:RegisterUnitEvent(event, self.unit) end
        end
        e:RegisterEvent("PLAYER_ENTERING_WORLD")
        for _, event in ipairs(CHANGED[self.unit] or {}) do
            if event == "UNIT_PET" or event == "UNIT_ENTERED_VEHICLE" or event == "UNIT_EXITED_VEHICLE" then
                e:RegisterUnitEvent(event, "player")
            elseif event == "UNIT_TARGET" then
                e:RegisterUnitEvent(event, "target")
            else
                e:RegisterEvent(event)
            end
        end
        local every = POLLED[self.unit]
        if every then
            -- Only while the frame is shown (the unit exists): the events
            -- frame is its child, so OnUpdate stops when the frame hides.
            local wait = 0
            e:SetScript("OnUpdate", function(_, elapsed)
                wait = wait - elapsed
                if wait > 0 then return end
                wait = every
                self:Poll()
            end)
        end
    end
    ns.host:RunOutOfCombat(function()
        if on then
            if self.unit == "player" then
                self.frame:Show()
            else
                RegisterUnitWatch(self.frame)
            end
        else
            if self.unit ~= "player" then UnregisterUnitWatch(self.frame) end
            self.frame:Hide()
        end
    end, "enable:" .. self.key)
    if on then self:Update() end
end

function UnitFrame:OnEvent(event)
    if event == "UNIT_HEALTH" or event == "UNIT_MAXHEALTH" then
        self:UpdateHealth()
    elseif event == "UNIT_POWER_FREQUENT" or event == "UNIT_MAXPOWER" then
        self:UpdatePower()
    elseif event == "UNIT_DISPLAYPOWER" then
        self:UpdatePower(true)
    elseif event == "UNIT_NAME_UPDATE" then
        self:UpdateName()
    elseif event == "UNIT_LEVEL" then
        self:UpdateLevel()
    elseif event == "UNIT_FLAGS" or event == "UNIT_FACTION" then
        self:UpdateColour()
    else
        self:Update()
    end
end

-- The polled update (target of target): bars and status only; name,
-- level and colours change with the unit, on PLAYER_TARGET_CHANGED and
-- UNIT_TARGET.
function UnitFrame:Poll()
    if not UnitExists(self.unit) then return end
    self:UpdateHealth(true) -- recolour too: no events tell it of a faction change
    self:UpdatePower()
end

function UnitFrame:Update()
    if not UnitExists(self.unit) then return end
    self:UpdateName()
    self:UpdateLevel()
    self:UpdateHealth(true)
    self:UpdatePower(true)
end

function UnitFrame:UpdateName()
    self.name:SetText((UnitName(self.unit))) -- nil clears it
end

function UnitFrame:UpdateLevel()
    local level = UnitLevel(self.unit)
    if readable(level) and level <= 0 then -- secret-ok (checked)
        self.level:SetText("??")
    else
        self.level:SetText(level)
    end
end

-- Dead or offline: a word over the bar, health text hidden.
function UnitFrame:StatusWord()
    local connected = UnitIsConnected(self.unit)
    if readable(connected) and not connected then return "Offline" end -- secret-ok (checked)
    local dead = UnitIsDeadOrGhost(self.unit)
    if readable(dead) and dead then return "Dead" end -- secret-ok (checked)
    return nil
end

function UnitFrame:UpdateHealth(recolour)
    local unit, s = self.unit, self:Settings()
    self.health:SetMinMaxValues(0, UnitHealthMax(unit))
    self.health:SetValue(UnitHealth(unit))
    if recolour then self:UpdateColour() end
    local word = self:StatusWord()
    self.status:SetText(word or "")
    local mode = word and "none" or s.healthText
    if mode == "none" then
        self.healthText:SetText("")
    elseif mode == "percent" then
        self:SetPercent()
    elseif mode == "current" then
        self:SetCurrent()
    else
        self:SetCurrent(true)
    end
end

function UnitFrame:UpdateColour()
    self.health:SetStatusBarColor(ns.Colors.Health(self.unit, ns.host:GetDB().classColours))
end

-- Text setters run through pcall (formatting game values may fail) without
-- making a closure per health event.
local function setPercent(self)
    self.healthText:SetFormattedText("%.0f%%", healthPercent(self.unit))
end
local function setCurrent(self)
    self.healthText:SetText(AbbreviateNumbers(UnitHealth(self.unit)))
end
local function setBoth(self)
    self.healthText:SetFormattedText("%s  %.0f%%", AbbreviateNumbers(UnitHealth(self.unit)), healthPercent(self.unit))
end

-- The value from UnitHealthPercent may be secret, so it is never tested:
-- without that API the percent is left out.
function UnitFrame:SetPercent()
    if not (UnitHealthPercent and pcall(setPercent, self)) then self.healthText:SetText("") end
end

-- Abbreviated current health ("12.3K"), and the percent after it.
function UnitFrame:SetCurrent(withPercent)
    local fn = (withPercent and UnitHealthPercent) and setBoth or setCurrent
    if not pcall(fn, self) then self.healthText:SetText("") end
end

function UnitFrame:UpdatePower(recolour)
    local unit = self.unit
    self.power:SetMinMaxValues(0, UnitPowerMax(unit))
    self.power:SetValue(UnitPower(unit))
    if recolour then self.power:SetStatusBarColor(ns.Colors.Power(unit)) end
end
