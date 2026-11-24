-- Fettle_Group: one party member's button. The game's secure group header
-- makes the button (a SecureUnitButton, so targeting, the unit menu and
-- Blizzard's Click Bindings work in combat) and sets its "unit" attribute
-- as people join and leave, in combat too; this file only draws it.
--
-- What is drawn follows DESIGN.md, "Combat and secret values": health and
-- power go straight to the bars (UnitHealth is secret in combat), and
-- identity (class, role, raid marker) is checked with issecretvalue
-- before it is used, falling back to the theme's colour and no icon. Sizes
-- are our own stored numbers, never read back from a bar that was given a
-- secret. Nothing here makes a protected call: the header sizes and shows
-- the buttons, and Group.lua sizes them out of combat.

local _, ns = ...
-- luacheck: globals ClickCastFrames

local host = ns.host
local L = host.L
local UnitBars = Fettle.UnitBars
local readable = UnitBars.Readable

local Button = {}
Button.__index = Button
ns.Button = Button

ns.buttons = {} -- every button the header made, in order
local byFrame = {}

local PAD = 1
local ICON = 14
local ROLE_ATLAS = { TANK = "roleicon-tiny-tank", HEALER = "roleicon-tiny-healer", DAMAGER = "roleicon-tiny-dps" }
local RAID_ICONS = "Interface\\TargetingFrame\\UI-RaidTargetingIcons"

-- Events for the button's unit only.
local UNIT_EVENTS = {
    "UNIT_HEALTH", "UNIT_MAXHEALTH", "UNIT_POWER_FREQUENT", "UNIT_MAXPOWER", "UNIT_DISPLAYPOWER",
    "UNIT_NAME_UPDATE", "UNIT_CONNECTION", "UNIT_FLAGS",
}

-- Set up a button the header just made (now, in combat too: nothing
-- protected happens here; clicks are registered once combat ends).
function ns.NewButton(f)
    if byFrame[f] then return byFrame[f] end
    local self = setmetatable({ frame = f }, Button)
    byFrame[f] = self
    ns.buttons[#ns.buttons + 1] = self

    self.bg = f:CreateTexture(nil, "BACKGROUND")
    self.bg:SetTexture(UnitBars.WHITE)
    self.bg:SetAllPoints()
    self.health = UnitBars.NewBar(f)
    self.power = UnitBars.NewBar(f)
    local over = CreateFrame("Frame", nil, f)
    over:SetAllPoints()
    over:SetFrameLevel(self.health:GetFrameLevel() + 2)
    self.name = over:CreateFontString(nil, "OVERLAY")
    self.name:SetJustifyH("LEFT")
    self.name:SetWordWrap(false)
    self.status = over:CreateFontString(nil, "OVERLAY") -- Offline, Dead, Ghost
    self.status:SetJustifyH("LEFT")
    self.role = over:CreateTexture(nil, "OVERLAY")
    self.role:SetSize(ICON, ICON)
    self.role:Hide()
    self.marker = over:CreateTexture(nil, "OVERLAY")
    self.marker:SetSize(ICON, ICON)
    self.marker:SetTexture(RAID_ICONS)
    self.marker:Hide()

    self.events = CreateFrame("Frame", nil, f)
    self.events:SetScript("OnEvent", function(_, event) self:OnEvent(event) end)
    f:HookScript("OnAttributeChanged", function(_, name, value)
        if name == "unit" then self:SetUnit(value) end
    end)

    -- Clique and other click-casting addons look here.
    ClickCastFrames = ClickCastFrames or {}
    ClickCastFrames[f] = true
    host:RunOutOfCombat(function() f:RegisterForClicks("AnyUp") end, "clicks:" .. tostring(f:GetName()))

    self:Layout()
    self:SetUnit(f:GetAttribute("unit"))
    return self
end

function Button:Settings() -- luacheck: ignore 212
    return host:GetDB().party
end

-- Bar heights from the settings (plain numbers): at least 4 px of health
-- bar whatever the sliders say.
function Button:PowerHeight()
    local s = self:Settings()
    local powerH = s.showPower and math.min(s.powerHeight, s.height - 3 * PAD - 4) or 0
    return powerH < 1 and 0 or powerH
end

function Button:HealthHeight()
    local s = self:Settings()
    local powerH = self:PowerHeight()
    return s.height - 2 * PAD - (powerH > 0 and powerH + PAD or 0)
end

-- The inner layout: bars, texts and icons are the button's own plain
-- children, so this needs no protected call (the button's size is set by
-- Group.lua, out of combat).
function Button:Layout()
    local s = self:Settings()
    local powerH = self:PowerHeight()
    self.health:ClearAllPoints()
    self.health:SetPoint("TOPLEFT", PAD, -PAD)
    self.health:SetPoint("TOPRIGHT", -PAD, -PAD)
    self.health:SetHeight(self:HealthHeight())
    self.power:ClearAllPoints()
    self.power:SetPoint("BOTTOMLEFT", PAD, PAD)
    self.power:SetPoint("BOTTOMRIGHT", -PAD, PAD)
    self.power:SetHeight(math.max(1, powerH))
    self.power:SetShown(powerH > 0)
    -- Role icon first on the top line, then the name; the status word
    -- under them; the raid marker at the top right.
    self.role:ClearAllPoints()
    self.role:SetPoint("TOPLEFT", self.health, "TOPLEFT", 3, -3)
    self.name:ClearAllPoints()
    if s.showRole then
        self.name:SetPoint("TOPLEFT", self.role, "TOPRIGHT", 3, 0)
    else
        self.name:SetPoint("TOPLEFT", self.health, "TOPLEFT", 4, -3)
    end
    self.name:SetPoint("RIGHT", self.health, "RIGHT", -(ICON + 6), 0)
    self.status:ClearAllPoints()
    self.status:SetPoint("BOTTOMLEFT", self.health, "BOTTOMLEFT", 4, 3)
    self.marker:ClearAllPoints()
    self.marker:SetPoint("TOPRIGHT", self.health, "TOPRIGHT", -3, -3)
    self.name:SetShown(s.showName)
    self:Style()
end

function Button:Style()
    self.bg:SetVertexColor(host:Color("line"))
    self.health.bg:SetVertexColor(host:Color("surface"))
    self.power.bg:SetVertexColor(host:Color("surface"))
    -- Text never taller than the health bar it sits on (large text sizes).
    local max = math.max(6, math.floor((self:HealthHeight() - 4) / 2))
    host:SetFont(self.name, "bodyBold", 11, "OUTLINE", max)
    host:SetFont(self.status, "body", 10, "OUTLINE", max)
    self.name:SetTextColor(host:Color("text"))
    self.status:SetTextColor(host:Color("muted"))
    self:Update()
end

-- A new unit (or none) from the header: listen for that unit only.
function Button:SetUnit(unit)
    if type(unit) ~= "string" then unit = nil end
    if unit ~= self.unit then
        self.unit = unit
        local e = self.events
        e:UnregisterAllEvents()
        if unit then
            for _, event in ipairs(UNIT_EVENTS) do e:RegisterUnitEvent(event, unit) end
        end
    end
    self:Update()
end

function Button:OnEvent(event)
    if event == "UNIT_HEALTH" or event == "UNIT_MAXHEALTH" then
        self:UpdateHealth()
    elseif event == "UNIT_POWER_FREQUENT" or event == "UNIT_MAXPOWER" then
        self:UpdatePower()
    elseif event == "UNIT_DISPLAYPOWER" then
        self:UpdatePower(true)
    elseif event == "UNIT_NAME_UPDATE" then
        self:UpdateName()
        self:UpdateHealth(true)
    else -- connection, flags (dead, ghost)
        self:UpdateHealth(true)
    end
end

-- Everything, when the unit or the group changes.
function Button:Update()
    local unit = self.unit
    if not unit or not UnitExists(unit) then return end
    self:UpdateName()
    self:UpdateHealth(true)
    self:UpdatePower(true)
    self:UpdateRole()
    self:UpdateMarker()
end

function Button:UpdateName()
    self.name:SetText((UnitName(self.unit))) -- secret names still show; nil clears
end

-- Offline, a ghost or dead: a word under the name. Each is checked with
-- issecretvalue; a secret answer shows no word.
function Button:StatusWord()
    local unit = self.unit
    local connected = UnitIsConnected(unit)
    if readable(connected) and not connected then return L["Offline"] end -- secret-ok (checked)
    local ghost = UnitIsGhost(unit)
    if readable(ghost) and ghost then return L["Ghost"] end -- secret-ok (checked)
    local dead = UnitIsDeadOrGhost(unit)
    if readable(dead) and dead then return L["Dead"] end -- secret-ok (checked)
    return nil
end

function Button:UpdateHealth(recolour)
    local unit = self.unit
    if not unit then return end
    self.health:SetMinMaxValues(0, UnitHealthMax(unit))
    self.health:SetValue(UnitHealth(unit))
    local word = self:StatusWord()
    if word ~= self.word then
        self.word = word
        self.status:SetText(word or "")
        recolour = true
    end
    if recolour then self:UpdateColour() end
end

-- Class colour (or the theme's health colour); offline and dead in the
-- theme's dim colour.
function Button:UpdateColour()
    if self.word then
        self.health:SetStatusBarColor(host:Color("dim"))
    else
        self.health:SetStatusBarColor(UnitBars.HealthColor(self.unit, host:GetDB().classColours))
    end
end

function Button:UpdatePower(recolour)
    local unit = self.unit
    if not unit or not self.power:IsShown() then return end
    self.power:SetMinMaxValues(0, UnitPowerMax(unit))
    self.power:SetValue(UnitPower(unit))
    if recolour then self.power:SetStatusBarColor(UnitBars.PowerColor(unit)) end
end

-- The role the group gave this member, as a small icon; none when the
-- role is secret or not set.
function Button:UpdateRole()
    local atlas
    if self.unit and self:Settings().showRole then
        local role = UnitGroupRolesAssigned(self.unit)
        atlas = readable(role) and ROLE_ATLAS[role] -- secret-ok (checked)
    end
    if atlas then
        self.role:SetAtlas(atlas)
        self.role:Show()
    else
        self.role:Hide()
    end
end

-- The raid target marker (star, circle, ... skull), cut from the game's
-- sheet of eight; none when the marker is secret.
function Button:UpdateMarker()
    local index
    if self.unit and self:Settings().showRaidIcon then
        index = GetRaidTargetIndex(self.unit)
        if not readable(index) or type(index) ~= "number" or index < 1 or index > 8 then index = nil end -- secret-ok (checked)
    end
    if index then -- secret-ok (nil unless readable)
        local col, row = (index - 1) % 4, math.floor((index - 1) / 4) -- secret-ok (checked above)
        self.marker:SetTexCoord(col / 4, (col + 1) / 4, row / 4, (row + 1) / 4)
        self.marker:Show()
    else
        self.marker:Hide()
    end
end
