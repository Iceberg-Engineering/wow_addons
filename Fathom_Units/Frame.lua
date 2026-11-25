-- Fathom_Units: one unit frame. A SecureUnitButton (so targeting, the
-- unit menu and Blizzard's Click Bindings work in combat) with a health bar,
-- an optional power bar and texts. Health and power values are always
-- passed straight to the widgets, never into Lua maths: UnitHealth is
-- secret in combat. Sizes are our own stored numbers, never read back from
-- a bar that was given a secret. The player, target and focus frames also
-- show incoming heals, absorbs and heal absorbs (roadmap 3.3), with the
-- core's overlays (Fathom.UnitBars.NewPrediction), as the party and raid
-- frames do.

local _, ns = ...

local UnitFrame = {}
UnitFrame.__index = UnitFrame
ns.UnitFrame = UnitFrame

local PAD = 1
local UnitBars = Fathom.UnitBars
local healthPercent = UnitBars.HealthPercent
local bar = UnitBars.NewBar

-- Frames with heal prediction and absorbs. One set of settings for all
-- of them, at the top of the module's settings (heals, splitHeals,
-- absorbs, healAbsorbs).
local PREDICTED = { player = true, target = true, focus = true }
ns.PREDICTED = PREDICTED

local readable = Fathom.Secret.Readable

-- The unit each frame shows instead while the player is in a vehicle with
-- its own unit frame (the player frame shows the vehicle, the pet frame
-- the player, as the game's own frames do).
local VEHICLE_PARTNER = { player = "vehicle", pet = "player" }

-- key: the settings key ("player", "target", "focus", ...).
function ns.NewUnitFrame(key, unit, label)
    local f = CreateFrame("Button", "FathomUnits_" .. key, UIParent, "SecureUnitButtonTemplate")
    local self = setmetatable({ key = key, unit = unit, display = unit, frame = f, label = label }, UnitFrame)
    f:SetAttribute("unit", unit)
    f:SetAttribute("*type1", "target")
    f:SetAttribute("*type2", "togglemenu")
    -- In a vehicle the player frame acts on and shows the vehicle, and the
    -- pet frame the player (ROADMAP 2.15). The secure code swaps the unit
    -- clicks go to; Fathom swaps what is shown (self.display).
    if VEHICLE_PARTNER[unit] then f:SetAttribute("toggleForVehicle", true) end
    -- Clicks, then ClickCastFrames (Clique and other click-casting
    -- addons), after the attributes above (out of combat).
    Fathom.ClickCast.Register(f)

    f.bg = f:CreateTexture(nil, "BACKGROUND")
    f.bg:SetTexture(Fathom.UnitBars.WHITE)
    f.bg:SetAllPoints()
    self.health = bar(f)
    if PREDICTED[key] then self.predict = UnitBars.NewPrediction(self.health, function() return ns.host:GetDB() end) end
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
    self.events:SetScript("OnEvent", function(_, event, eventUnit) self:OnEvent(event, eventUnit) end)
    -- A frame that can't be seen draws nothing at the flush (hidden by its
    -- unit watch, or the whole UI hidden); it catches up in full when it
    -- shows.
    f:HookScript("OnShow", function() self:Update() end)
    -- The unit's tooltip on mouseover (the core's UnitBars.HookTooltip):
    -- the unit shown, so the vehicle while the player frame shows it.
    UnitBars.HookTooltip(f, function() return self.display end)
    return self
end

function UnitFrame:Settings()
    return ns.host:GetDB()[self.key]
end

-- Bar heights from the settings (plain numbers): at least 4 px of health
-- bar whatever the sliders say.
function UnitFrame:PowerHeight()
    local s = self:Settings()
    local powerH = s.showPower and math.min(s.powerHeight, s.height - 3 * PAD - 4) or 0
    return powerH < 1 and 0 or powerH
end

function UnitFrame:HealthHeight()
    local s = self:Settings()
    local powerH = self:PowerHeight()
    return s.height - 2 * PAD - (powerH > 0 and powerH + PAD or 0)
end

-- Size and inner layout. Secure frame: out of combat only.
function UnitFrame:Layout()
    local s = self:Settings()
    ns.host:RunOutOfCombat(function()
        local f = self.frame
        f:SetSize(s.width, s.height)
        local powerH = self:PowerHeight()
        self.health:ClearAllPoints()
        self.health:SetPoint("TOPLEFT", PAD, -PAD)
        self.health:SetPoint("TOPRIGHT", -PAD, -PAD)
        self.health:SetHeight(self:HealthHeight())
        if self.predict then self.predict:SetWidth(s.width - 2 * PAD) end -- the health bar's width
        self.power:ClearAllPoints()
        self.power:SetPoint("BOTTOMLEFT", PAD, PAD)
        self.power:SetPoint("BOTTOMRIGHT", -PAD, PAD)
        self.power:SetHeight(math.max(1, powerH))
        self.power:SetShown(powerH > 0)
        -- Level first, inside the health bar; the name after it.
        self.level:ClearAllPoints()
        self.level:SetPoint("LEFT", self.health, "LEFT", 6, 0)
        self.name:ClearAllPoints()
        if s.showLevel then
            self.name:SetPoint("LEFT", self.level, "RIGHT", 4, 0)
        else
            self.name:SetPoint("LEFT", self.health, "LEFT", 6, 0)
        end
        self.healthText:ClearAllPoints()
        self.healthText:SetPoint("RIGHT", self.health, "RIGHT", -6, 0)
        -- The name ends where the health text starts (it sizes to its own
        -- text, so no maths on the secret values), or at the bar's end.
        if s.healthText == "none" then
            self.name:SetPoint("RIGHT", self.health, "RIGHT", -6, 0)
        else
            self.name:SetPoint("RIGHT", self.healthText, "LEFT", -4, 0)
        end
        -- Where the health text would be (it is hidden while the word
        -- shows), so the word never sits on top of the name.
        self.status:ClearAllPoints()
        self.status:SetPoint("RIGHT", self.health, "RIGHT", -6, 0)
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
    -- Text never taller than the health bar it sits on (large text sizes).
    local max = self:HealthHeight() - 2
    host:SetFont(self.name, "bodyBold", 12, "OUTLINE", max)
    host:SetFont(self.level, "body", 11, "OUTLINE", max)
    host:SetFont(self.healthText, "body", 11, "OUTLINE", max)
    host:SetFont(self.status, "bodyBold", 12, "OUTLINE", max)
    self.name:SetTextColor(host:Color("text"))
    self.level:SetTextColor(host:Color("text")) -- on the coloured bar now: muted would be hard to read
    self.healthText:SetTextColor(host:Color("text"))
    self.status:SetTextColor(host:Color("text")) -- muted was too faint over the bar
    if self.predict then self.predict:Style() end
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
    -- VEHICLE_UPDATE: a seat change can change which frame the vehicle has.
    player = { "UNIT_ENTERED_VEHICLE", "UNIT_EXITED_VEHICLE", "VEHICLE_UPDATE" }, -- UNIT_* for the player
    pet = { "UNIT_PET", "UNIT_ENTERED_VEHICLE", "UNIT_EXITED_VEHICLE", "PET_UI_UPDATE", "VEHICLE_UPDATE" }, -- UNIT_* for the player
    targettarget = { "PLAYER_TARGET_CHANGED", "UNIT_TARGET" }, -- UNIT_TARGET for "target"
}
-- Units the game sends no unit events for: polled while shown.
local POLLED = { targettarget = 0.25 }

function UnitFrame:Enable(on)
    local e = self.events
    e:UnregisterAllEvents()
    e:SetScript("OnUpdate", nil)
    self:ClearMarks() -- nothing left for the flush
    if on then
        if not POLLED[self.unit] then
            -- Both units a frame can show (unit and its vehicle partner);
            -- OnEvent keeps the ones for the unit shown now.
            local partner = VEHICLE_PARTNER[self.unit]
            for _, event in ipairs(UNIT_EVENTS) do
                if partner then e:RegisterUnitEvent(event, self.unit, partner) else e:RegisterUnitEvent(event, self.unit) end
            end
            -- Heal prediction only while one of its overlays is on.
            if self.predict and UnitBars.PredictionWanted(ns.host:GetDB()) then
                for _, event in ipairs(UnitBars.PREDICTION_EVENTS) do
                    if partner then e:RegisterUnitEvent(event, self.unit, partner) else e:RegisterUnitEvent(event, self.unit) end
                end
            end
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

-- Is the player in a vehicle with its own player frame? Then the player
-- frame and player cast bar show the vehicle and the pet frame the player,
-- as the game's own frames do. Never secret (the game's frames branch on
-- it); checked anyway.
local function inVehicle()
    local has = UnitHasVehiclePlayerFrameUI or UnitHasVehicleUI
    if not has then return false end
    local v = has("player")
    return readable(v) and v and true or false -- secret-ok (checked)
end
ns.InVehicle = inVehicle

function UnitFrame:DisplayUnit()
    local partner = VEHICLE_PARTNER[self.unit]
    if partner and inVehicle() then return partner end
    return self.unit
end

local IS_UNIT_EVENT = {}
for _, event in ipairs(UNIT_EVENTS) do IS_UNIT_EVENT[event] = true end
for _, event in ipairs(UnitBars.PREDICTION_EVENTS) do IS_UNIT_EVENT[event] = true end
local IS_PREDICTION_EVENT = UnitBars.IS_PREDICTION_EVENT

-- Health, power and heal prediction events only mark what changed and
-- queue the frame (UnitBars.Queue, the game's own pattern): Flush draws
-- each once at the next frame, however many came in between. The rest
-- are rare and draw at once.
function UnitFrame:OnEvent(event, eventUnit)
    -- A unit event for the other of the pair (the player while the vehicle
    -- is shown, say) is not for this frame now.
    if IS_UNIT_EVENT[event] and eventUnit ~= nil and eventUnit ~= self.display then return end
    if IS_PREDICTION_EVENT[event] then
        self.dPredict = true
    elseif event == "UNIT_MAXHEALTH" then
        self.dHealth, self.dMax, self.dPredict = true, true, true
    elseif event == "UNIT_HEALTH" then
        self.dHealth = true
        -- The game clamps heals, absorbs and heal absorbs to the health
        -- (and the glow depends on it), so they are worked out again.
        if self.predict and UnitBars.PredictionWanted(ns.host:GetDB()) then self.dPredict = true end
    elseif event == "UNIT_POWER_FREQUENT" or event == "UNIT_MAXPOWER" then
        self.dPower = true
    elseif event == "UNIT_DISPLAYPOWER" then
        self.dPower, self.dPowerColour = true, true
    else
        -- A frame that can't be seen draws nothing: OnShow draws it in
        -- full. A new target or focus comes before its unit watch shows
        -- the frame, so drawing here too would draw it twice.
        if not self.frame:IsVisible() then return end
        if event == "UNIT_NAME_UPDATE" then
            self:UpdateName()
        elseif event == "UNIT_LEVEL" then
            self:UpdateLevel()
        elseif event == "UNIT_FLAGS" or event == "UNIT_FACTION" then
            self:UpdateColour()
        else
            self:Update()
        end
        return
    end
    UnitBars.Queue(self)
end

-- The flush (UnitBars.Queue): each marked part once. Marks are cleared
-- first, so a part that fails is not retried every frame.
function UnitFrame:Flush()
    local health, max, predict, power, powerColour = self.dHealth, self.dMax, self.dPredict, self.dPower, self.dPowerColour
    self:ClearMarks()
    if not self.frame:IsVisible() or not UnitExists(self.display) then return end -- OnShow redraws it
    if health then self:UpdateHealth() end
    if power then self:UpdatePower(powerColour) end
    if predict then self:UpdatePrediction(max) end
end

function UnitFrame:ClearMarks()
    self.dHealth, self.dMax, self.dPredict, self.dPower, self.dPowerColour = false, false, false, false, false
end

-- The polled update (target of target): bars and status only; name,
-- level and colours change with the unit, on PLAYER_TARGET_CHANGED and
-- UNIT_TARGET.
function UnitFrame:Poll()
    if not UnitExists(self.display) then return end
    self:UpdateHealth(true) -- recolour too: no events tell it of a faction change
    self:UpdatePower()
end

function UnitFrame:Update()
    self:ClearMarks() -- anything marked is drawn here already
    self.display = self:DisplayUnit()
    -- Buffs and debuffs (target and focus, Auras.lua): a full rebuild at
    -- the container's next frame. The game sends no UNIT_AURA when the
    -- target or focus becomes someone else.
    if self.auras then self.auras:Refresh() end
    -- A new unit under the pointer: its tooltip, if this frame has it.
    UnitBars.RefreshTooltip(self.frame, self.display)
    if not UnitExists(self.display) then return end
    self:UpdateName()
    self:UpdateLevel()
    self:UpdateHealth(true)
    self:UpdatePower(true)
    -- Last, so nothing above ever waits on it.
    self:UpdatePrediction(true)
end

-- Incoming heals, absorbs and heal absorbs, as the settings ask. full:
-- the maximum health may have changed too.
function UnitFrame:UpdatePrediction(full)
    if self.predict then self.predict:Update(self.display, ns.host:GetDB(), full) end
end

function UnitFrame:UpdateName()
    self.name:SetText((UnitName(self.display))) -- nil clears it
end

function UnitFrame:UpdateLevel()
    if self.display == "vehicle" then return self.level:SetText("") end -- the game's vehicle frame shows none
    local level = UnitLevel(self.display)
    if readable(level) and level <= 0 then -- secret-ok (checked)
        self.level:SetText("??")
    else
        self.level:SetText(level)
    end
end

-- Dead or offline: a word over the bar, health text hidden.
function UnitFrame:StatusWord()
    local connected = UnitIsConnected(self.display)
    if readable(connected) and not connected then return "Offline" end -- secret-ok (checked)
    local dead = UnitIsDeadOrGhost(self.display)
    if readable(dead) and dead then return "Dead" end -- secret-ok (checked)
    return nil
end

function UnitFrame:UpdateHealth(recolour)
    local unit, s = self.display, self:Settings()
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
    self.health:SetStatusBarColor(ns.Colors.Health(self.display, ns.host:GetDB().classColours))
end

-- Text setters run through pcall (formatting game values may fail) without
-- making a closure per health event.
local function setPercent(self)
    self.healthText:SetFormattedText("%.0f%%", healthPercent(self.display))
end
local function setCurrent(self)
    self.healthText:SetText(AbbreviateNumbers(UnitHealth(self.display)))
end
local function setBoth(self)
    self.healthText:SetFormattedText("%s  %.0f%%", AbbreviateNumbers(UnitHealth(self.display)), healthPercent(self.display))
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
    local unit = self.display
    self.power:SetMinMaxValues(0, UnitPowerMax(unit))
    self.power:SetValue(UnitPower(unit))
    if recolour then self.power:SetStatusBarColor(ns.Colors.Power(unit)) end
end
