-- Fettle_Units: class power (roadmap 2.4; docs/fettle/DESIGN.md, "Class
-- power"). Combo points, holy power, soul shards, chi, arcane charges and
-- essence, under the player frame and moved in Edit Mode.
--
-- The count and the most there can be may be secret. When both can be
-- read they are drawn as pips; otherwise one bar takes them as its min,
-- max and value (widgets accept secrets) and no Lua maths is done on them.
-- Death knight runes are a different system and not shown here.

local _, ns = ...

local ClassPower = {}
ClassPower.__index = ClassPower
ns.ClassPower = ClassPower

local WHITE = "Interface\\Buttons\\WHITE8x8"
local MAX_PIPS = 10
local GAP = 2

local function readable(...)
    if not issecretvalue then return true end
    for i = 1, select("#", ...) do
        if issecretvalue((select(i, ...))) then return false end -- secret-ok
    end
    return true
end

local function powerType(name, number)
    local pt = Enum and Enum.PowerType and rawget(Enum.PowerType, name)
    return pt or number
end

-- Which power a class shows, if any, right now. need: a further test
-- (druids in cat form, arcane mages).
local CLASS = {
    ROGUE = { name = "ComboPoints", number = 4 },
    DRUID = { name = "ComboPoints", number = 4, need = function()
        local pt = UnitPowerType("player")
        return readable(pt) and pt == powerType("Energy", 3) -- secret-ok (checked)
    end },
    PALADIN = { name = "HolyPower", number = 9 },
    WARLOCK = { name = "SoulShards", number = 7 },
    MONK = { name = "Chi", number = 12, need = function()
        local spec = GetSpecialization and GetSpecialization()
        return spec == 3 -- Windwalker
    end },
    MAGE = { name = "ArcaneCharges", number = 16, need = function()
        local spec = GetSpecialization and GetSpecialization()
        return spec == 1 -- Arcane
    end },
    EVOKER = { name = "Essence", number = 19 },
}

local EVENTS_UNIT = { "UNIT_POWER_FREQUENT", "UNIT_MAXPOWER", "UNIT_DISPLAYPOWER",
    "UNIT_ENTERED_VEHICLE", "UNIT_EXITED_VEHICLE" }
local EVENTS = { "PLAYER_ENTERING_WORLD", "UPDATE_SHAPESHIFT_FORM", "PLAYER_SPECIALIZATION_CHANGED",
    "PLAYER_TALENT_UPDATE" }

function ns.NewClassPower()
    local f = CreateFrame("Frame", "FettleUnits_classpower", UIParent)
    local self = setmetatable({ frame = f, pips = {}, marks = {} }, ClassPower)
    f:Hide()
    self.bar = CreateFrame("StatusBar", nil, f)
    self.bar:SetStatusBarTexture(WHITE)
    self.bar:SetAllPoints()
    self.bar.bg = self.bar:CreateTexture(nil, "BACKGROUND")
    self.bar.bg:SetTexture(WHITE)
    self.bar.bg:SetAllPoints()
    self.bar:Hide()
    self.events = CreateFrame("Frame", nil, UIParent)
    self.events:SetScript("OnEvent", function() self:Update() end)
    return self
end

function ClassPower.Settings()
    return ns.host:GetDB().classPower
end

-- The power type to show now, or nil.
function ClassPower.PowerType()
    local _, class = UnitClass("player")
    local def = readable(class) and CLASS[class] -- secret-ok (checked)
    if not def or (def.need and not def.need()) then return nil end
    local vehicle = UnitHasVehicleUI and UnitHasVehicleUI("player")
    if readable(vehicle) and vehicle then return nil end -- secret-ok (checked)
    return powerType(def.name, def.number)
end

function ClassPower:Layout()
    local s = self:Settings()
    self.frame:SetSize(s.width, s.height)
    self.laidOut = nil -- pips placed again on the next update
    self:Style()
end

function ClassPower:Style()
    local host = ns.host
    self.bar.bg:SetVertexColor(host:Color("surface"))
    self.bar:SetStatusBarColor(host:Color("accent"))
    for _, p in ipairs(self.pips) do p.bg:SetVertexColor(host:Color("surface")) end
    for _, m in ipairs(self.marks) do m:SetVertexColor(host:Color("bg")) end
    self.laidOut = nil
    if self.frame:IsShown() then self:Update() end
end

function ClassPower:Enable(on)
    local e = self.events
    e:UnregisterAllEvents()
    if on then
        for _, event in ipairs(EVENTS_UNIT) do e:RegisterUnitEvent(event, "player") end
        for _, event in ipairs(EVENTS) do e:RegisterEvent(event) end
        self:Update()
    else
        self.frame:Hide()
    end
end

local function pip(self, i)
    local p = self.pips[i]
    if not p then
        p = self.frame:CreateTexture(nil, "ARTWORK")
        p:SetTexture(WHITE)
        p.bg = self.frame:CreateTexture(nil, "BACKGROUND")
        p.bg:SetTexture(WHITE)
        p.bg:SetAllPoints(p)
        p.bg:SetVertexColor(ns.host:Color("surface"))
        self.pips[i] = p
    end
    return p
end

-- n pips across the frame's stored width (our own number, never read back).
function ClassPower:PlacePips(n)
    if self.laidOut == n then return end
    local s = self:Settings()
    local w = (s.width - GAP * (n - 1)) / n
    for i = 1, MAX_PIPS do
        local p = pip(self, i)
        if i <= n then
            p:ClearAllPoints()
            p:SetSize(w, s.height)
            p:SetPoint("LEFT", self.frame, "LEFT", (i - 1) * (w + GAP), 0)
            p.bg:Show()
        else
            p:Hide()
            p.bg:Hide()
        end
    end
    self.laidOut = n
end

-- Dividers on the bar when the most there can be is known.
function ClassPower:Marks(n)
    for _, m in ipairs(self.marks) do m:Hide() end
    if not n then return end
    local s = self:Settings()
    for i = 1, n - 1 do
        local m = self.marks[i]
        if not m then
            m = self.bar:CreateTexture(nil, "OVERLAY")
            m:SetTexture(WHITE)
            m:SetVertexColor(ns.host:Color("bg"))
            self.marks[i] = m
        end
        m:ClearAllPoints()
        m:SetSize(GAP, s.height)
        m:SetPoint("LEFT", self.bar, "LEFT", s.width * i / n - GAP / 2, 0)
        m:Show()
    end
end

function ClassPower:Update()
    local pt = ClassPower.PowerType()
    if not pt then
        self.frame:Hide()
        return
    end
    local cur, max = UnitPower("player", pt), UnitPowerMax("player", pt)
    if readable(cur, max) then -- secret-ok (the check)
        if type(max) ~= "number" or max <= 0 then -- secret-ok (checked)
            self.frame:Hide()
            return
        end
        max = math.min(max, MAX_PIPS)
        self.bar:Hide()
        self:PlacePips(max)
        local r, g, b = ns.host:Color("accent")
        for i = 1, max do -- secret-ok (checked)
            local p = self.pips[i]
            p:SetVertexColor(r, g, b)
            p:SetShown(i <= cur) -- secret-ok (checked)
        end
        self.mode = "pips"
    else
        -- Secret: no comparisons, no maths. The bar draws it.
        for _, p in ipairs(self.pips) do p:Hide(); p.bg:Hide() end
        self.laidOut = nil
        self.bar:SetMinMaxValues(0, max)
        self.bar:SetValue(cur)
        self.bar:Show()
        if readable(max) and type(max) == "number" and max > 1 and max <= MAX_PIPS then -- secret-ok (checked first)
            self:Marks(max)
        else
            self:Marks(nil)
        end
        self.mode = "bar"
    end
    self.frame:Show()
end
