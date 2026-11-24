-- Fathom_Group: one party or raid member's button. The game's secure group
-- header makes the button (a SecureUnitButton, so targeting, the unit menu
-- and Blizzard's Click Bindings work in combat) and sets its "unit"
-- attribute as people join and leave, in combat too; this file only draws
-- it.
--
-- What is drawn follows DESIGN.md, "Combat and secret values": health and
-- power go straight to the bars (UnitHealth is secret in combat), and
-- identity (name length, class, role, raid marker, leader) is checked with
-- issecretvalue before it is used, falling back to the theme's colour, the
-- whole name and no icon. Sizes are our own stored numbers, never read
-- back from a bar that was given a secret. Nothing here makes a protected
-- call: the header sizes and shows the buttons, and Group.lua and Raid.lua
-- size them out of combat.
--
-- Heal prediction and absorbs (3.3) are the core's overlays
-- (Fathom.UnitBars.NewPrediction): StatusBars anchored to the health bar's
-- fill and given the game's amounts as they come, secret or not.

local _, ns = ...

local host = ns.host
local L = host.L
local UnitBars = Fathom.UnitBars
local readable = UnitBars.Readable

local Button = {}
Button.__index = Button
ns.Button = Button

-- Take a header's buttons off their anchors (out of combat, with the
-- header hidden). The game's header (SecureGroupHeaders.lua,
-- configureChildren) calls SetPoint on each shown button without
-- ClearAllPoints first, so after the point attribute changes a button
-- would keep its old anchor too (TOP and BOTTOM, or TOP and LEFT) and
-- stretch. The header sets them again when it next shows.
function ns.ClearButtonPoints(hd)
    local i = 1
    local b = hd:GetAttribute("child1")
    while b do
        b:ClearAllPoints()
        i = i + 1
        b = hd:GetAttribute("child" .. i)
    end
end

ns.buttons = {} -- every button the headers made, party and raid, in order
ns.kindButtons = { party = {}, raid = {} } -- the same, by kind
local byFrame = {}

local PAD = 1
-- Per kind: icon size and the name and status font sizes.
local LOOK = {
    party = { icon = 14, name = 11, status = 10 },
    raid = { icon = 12, name = 10, status = 9 },
}
local ROLE_ATLAS = { TANK = "roleicon-tiny-tank", HEALER = "roleicon-tiny-healer", DAMAGER = "roleicon-tiny-dps" }
local RAID_ICONS = "Interface\\TargetingFrame\\UI-RaidTargetingIcons"
local LEADER_ICON = "Interface\\GroupFrame\\UI-Group-LeaderIcon"

-- Run by the game's secure code on each button a header makes, in combat
-- too: size, clicks (left targets, right opens the unit menu, as wildcards
-- so click-casting bindings win), then Fathom's own drawing (NewButton)
-- through the header's InitButton, and last the button goes to the
-- click-casting addon's header, if there is one (the core's ClickCast).
ns.INIT = [[
    local header = self:GetParent()
    self:SetWidth(header:GetAttribute("buttonWidth"))
    self:SetHeight(header:GetAttribute("buttonHeight"))
    self:SetAttribute("*type1", "target")
    self:SetAttribute("*type2", "togglemenu")
    header:CallMethod("InitButton", self:GetName())
]] .. Fathom.ClickCast.HEADER_SNIPPET

-- Events for the button's unit only; the power ones only while the power
-- bar shows (raid buttons have none by default), the heal prediction ones
-- only while any of its overlays is switched on.
local UNIT_EVENTS = {
    "UNIT_HEALTH", "UNIT_MAXHEALTH", "UNIT_NAME_UPDATE", "UNIT_CONNECTION", "UNIT_FLAGS",
}
local POWER_EVENTS = { "UNIT_POWER_FREQUENT", "UNIT_MAXPOWER", "UNIT_DISPLAYPOWER" }
local PREDICTION_EVENTS = UnitBars.PREDICTION_EVENTS
local IS_PREDICTION_EVENT = UnitBars.IS_PREDICTION_EVENT
local predictionWanted = UnitBars.PredictionWanted

-- Set up a button a header just made (now, in combat too: nothing
-- protected happens here; clicks are registered once combat ends).
-- kind: "party" or "raid", which settings it follows.
function ns.NewButton(f, kind)
    if byFrame[f] then return byFrame[f] end
    kind = kind or "party"
    local self = setmetatable({ frame = f, kind = kind, look = LOOK[kind] or LOOK.party }, Button)
    byFrame[f] = self
    ns.buttons[#ns.buttons + 1] = self
    local list = ns.kindButtons[kind]
    list[#list + 1] = self

    self.bg = f:CreateTexture(nil, "BACKGROUND")
    self.bg:SetTexture(UnitBars.WHITE)
    self.bg:SetAllPoints()
    self.health = UnitBars.NewBar(f)
    self.predict = UnitBars.NewPrediction(self.health, function() return host:GetDB() end)
    self.power = UnitBars.NewBar(f)
    local over = CreateFrame("Frame", nil, f)
    over:SetAllPoints()
    over:SetFrameLevel(self.health:GetFrameLevel() + 2)
    local icon = self.look.icon
    self.name = over:CreateFontString(nil, "OVERLAY")
    self.name:SetJustifyH("LEFT")
    self.name:SetWordWrap(false)
    self.status = over:CreateFontString(nil, "OVERLAY") -- Offline, Dead, Ghost
    self.status:SetJustifyH("LEFT")
    self.role = over:CreateTexture(nil, "OVERLAY")
    self.role:SetSize(icon, icon)
    self.role:Hide()
    self.marker = over:CreateTexture(nil, "OVERLAY")
    self.marker:SetSize(icon, icon)
    self.marker:SetTexture(RAID_ICONS)
    self.marker:Hide()
    self.leader = over:CreateTexture(nil, "OVERLAY")
    self.leader:SetSize(icon, icon)
    self.leader:SetTexture(LEADER_ICON)
    self.leader:Hide()

    self.events = CreateFrame("Frame", nil, f)
    self.events:SetScript("OnEvent", function(_, event) self:OnEvent(event) end)
    f:HookScript("OnAttributeChanged", function(_, name, value)
        if name == "unit" then self:SetUnit(value) end
    end)
    -- A hidden button draws nothing (its header, or the whole UI, is
    -- hidden); it catches up in full when it shows.
    f:HookScript("OnShow", function() self:Update() end)
    -- The member's tooltip on mouseover (the core's UnitBars.HookTooltip).
    UnitBars.HookTooltip(f, function() return self.unit end)

    -- Clicks, then ClickCastFrames (Clique and other click-casting
    -- addons), once out of combat. A button made in combat already went
    -- to the click-casting header in the INIT snippet.
    Fathom.ClickCast.Register(f)

    self:Layout()
    self:SetUnit(f:GetAttribute("unit"))
    return self
end

function Button:Settings()
    return host:GetDB()[self.kind]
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
-- Group.lua or Raid.lua, out of combat).
function Button:Layout()
    local s = self:Settings()
    local icon = self.look.icon
    local powerH = self:PowerHeight()
    self.health:ClearAllPoints()
    self.health:SetPoint("TOPLEFT", PAD, -PAD)
    self.health:SetPoint("TOPRIGHT", -PAD, -PAD)
    self.health:SetHeight(self:HealthHeight())
    self.predict:SetWidth(s.width - 2 * PAD) -- the health bar's width
    self.power:ClearAllPoints()
    self.power:SetPoint("BOTTOMLEFT", PAD, PAD)
    self.power:SetPoint("BOTTOMRIGHT", -PAD, PAD)
    self.power:SetHeight(math.max(1, powerH))
    self.power:SetShown(powerH > 0)
    -- Role icon first on the top line, then the name; the status word
    -- under them; the raid marker at the top right, the leader's crown at
    -- the bottom right.
    self.role:ClearAllPoints()
    self.role:SetPoint("TOPLEFT", self.health, "TOPLEFT", 2, -2)
    self.name:ClearAllPoints()
    if s.showRole then
        self.name:SetPoint("TOPLEFT", self.role, "TOPRIGHT", 2, 0)
    else
        self.name:SetPoint("TOPLEFT", self.health, "TOPLEFT", 3, -2)
    end
    self.name:SetPoint("RIGHT", self.health, "RIGHT", -(icon + 4), 0)
    self.status:ClearAllPoints()
    self.status:SetPoint("BOTTOMLEFT", self.health, "BOTTOMLEFT", 3, 2)
    self.marker:ClearAllPoints()
    self.marker:SetPoint("TOPRIGHT", self.health, "TOPRIGHT", -2, -2)
    self.leader:ClearAllPoints()
    self.leader:SetPoint("BOTTOMRIGHT", self.health, "BOTTOMRIGHT", -2, 2)
    self.name:SetShown(s.showName)
    self:RegisterUnitEvents()
    self:Style()
end

function Button:Style()
    self.bg:SetVertexColor(host:Color("line"))
    self.health.bg:SetVertexColor(host:Color("surface"))
    self.power.bg:SetVertexColor(host:Color("surface"))
    -- Text never taller than the health bar it sits on (large text sizes).
    local max = math.max(6, math.floor((self:HealthHeight() - 4) / 2))
    host:SetFont(self.name, "bodyBold", self.look.name, "OUTLINE", max)
    host:SetFont(self.status, "body", self.look.status, "OUTLINE", max)
    self.name:SetTextColor(host:Color("text"))
    self.status:SetTextColor(host:Color("muted"))
    self.predict:Style()
    self:Update()
end

-- Listen for this unit's events only (its power only while the power bar
-- shows, heal prediction only while an overlay is on). Again when the
-- unit, the power bar or the overlays change.
function Button:RegisterUnitEvents()
    local unit = self.unit
    local power = self.power:IsShown()
    local predict = predictionWanted(host:GetDB())
    if unit == self.registered and power == self.registeredPower and predict == self.registeredPredict then return end
    self.registered, self.registeredPower, self.registeredPredict = unit, power, predict
    local e = self.events
    e:UnregisterAllEvents()
    if not unit then return end
    for _, event in ipairs(UNIT_EVENTS) do e:RegisterUnitEvent(event, unit) end
    if power then
        for _, event in ipairs(POWER_EVENTS) do e:RegisterUnitEvent(event, unit) end
    end
    if predict then
        for _, event in ipairs(PREDICTION_EVENTS) do e:RegisterUnitEvent(event, unit) end
    end
end

-- A unit from the header. The header sets "unit" again on every child each
-- time it updates (SecureGroupHeader_Update), and it updates on every
-- GROUP_ROSTER_UPDATE and every UNIT_NAME_UPDATE of any unit, nameplates
-- included. So, as the game's CompactUnitFrame_SetUnit does, nothing
-- happens unless something changed: the same token with the same person
-- (a readable GUID equal to the one drawn) returns at once. A new token,
-- a unit appearing or going, or a different GUID redraws in full. With a
-- secret GUID (combat in 12.x) the same token on a drawn button also
-- returns: the header sets units on every name arriving for any unit,
-- nameplates included, and a real change of person always comes with
-- GROUP_ROSTER_UPDATE, whose roster check (MarkRoster) redraws a button
-- whose GUID it can't read.
function Button:SetUnit(unit)
    if type(unit) ~= "string" then unit = nil end
    if unit == self.unit and (unit == nil or self:Unchanged(unit)) then return end
    self.unit = unit
    self:RegisterUnitEvents()
    -- No unit: hidden, and forgotten (Update(nil)), so a flush after a
    -- skip is cleared never draws the unit it had (R3.4 review).
    if not unit then self.predict:Update(nil) end
    self:Update()
end

-- Is the person behind unit the one this button drew? Only a readable
-- GUID equal to the drawn one says yes; a secret or unknown one says no
-- (the caller redraws, as before). No secret is ever compared.
function Button:SamePerson(unit)
    local drawn = self.guid
    if drawn == nil then return false end
    local guid = UnitGUID(unit)
    return readable(guid) and guid == drawn -- secret-ok (checked)
end

-- SetUnit's test for the same token: drawn, and the GUID either readable
-- and equal to the drawn one, or secret (left to the roster check). A
-- readable GUID where the drawn one was secret redraws.
function Button:Unchanged(unit)
    if not self.drawn then return false end
    local guid = UnitGUID(unit)
    if not readable(guid) then return true end -- secret-ok (checked)
    return guid == self.guid -- secret-ok (checked)
end

-- Unit events only mark what changed (UnitBars.Queue), as the game's
-- CompactUnitFrame_OnEvent does; Flush draws it once at the next frame,
-- however many events came in between. A hidden button marks nothing: it
-- is redrawn in full on OnShow.
function Button:OnEvent(event)
    if not self.frame:IsVisible() then return end
    if IS_PREDICTION_EVENT[event] then
        self.dPredict = true
    elseif event == "UNIT_HEALTH" then
        self.dHealth = true
        -- The game clamps heals, absorbs and heal absorbs to the health
        -- (and the glow depends on it), so they are worked out again.
        if self.registeredPredict then self.dPredict = true end
    elseif event == "UNIT_MAXHEALTH" then
        self.dHealth, self.dMax, self.dPredict = true, true, true
    elseif event == "UNIT_POWER_FREQUENT" or event == "UNIT_MAXPOWER" then
        self.dPower = true
    elseif event == "UNIT_DISPLAYPOWER" then
        self.dPower, self.dPowerColour = true, true
    elseif event == "UNIT_NAME_UPDATE" then
        -- The name, and the class colour, may only now be known.
        self.dName, self.dHealth, self.dColour = true, true, true
    else -- connection, flags (dead, ghost): recoloured when the word changes
        self.dHealth = true
    end
    UnitBars.Queue(self)
end

-- Group.lua's roster check, done at the next frame (after the headers set
-- their units): a full redraw only if someone else is now behind the token.
-- Not for a button already redrawn in full this frame (GetTime() is the
-- same all frame long): with a secret GUID it would redraw it twice.
function Button:MarkRoster()
    if self.drawnAt == GetTime() then return end
    self.dRoster = true
    UnitBars.Queue(self)
end

-- The flush (UnitBars.Queue): each marked part once. Marks are cleared
-- first, so a part that fails is not retried every frame.
function Button:Flush()
    local roster, name, health, colour, max = self.dRoster, self.dName, self.dHealth, self.dColour, self.dMax
    local power, powerColour, predict = self.dPower, self.dPowerColour, self.dPredict
    self:ClearMarks()
    if not self.unit or not self.frame:IsVisible() then return end -- OnShow redraws it
    if roster and not self:SamePerson(self.unit) then return self:Update() end
    if name then self:UpdateName() end
    if health then self:UpdateHealth(colour, max) end
    if power then self:UpdatePower(powerColour) end
    if predict then self:UpdatePrediction(max) end
end

function Button:ClearMarks()
    self.dRoster, self.dName, self.dHealth, self.dColour, self.dMax = false, false, false, false, false
    self.dPower, self.dPowerColour, self.dPredict = false, false, false
end

-- Everything, when the unit or the group changes, or the button shows.
-- Only while the button can be seen: OnShow catches up. Anything marked
-- for the next frame is drawn here already.
function Button:Update()
    self:ClearMarks()
    local unit = self.unit
    -- Someone else under the pointer: their tooltip, if this button has it.
    UnitBars.RefreshTooltip(self.frame, unit)
    if not unit or not self.frame:IsVisible() or not UnitExists(unit) then
        self.guid, self.drawn = nil, false -- nobody drawn: the next SetUnit redraws
        return
    end
    -- Who was drawn (SetUnit's and the roster check's test); nil when secret.
    local guid = UnitGUID(unit)
    self.guid = readable(guid) and guid or nil -- secret-ok (checked)
    self.drawn, self.drawnAt = true, GetTime()
    self:UpdateName()
    self:UpdateHealth(true, true)
    self:UpdatePower(true)
    self:UpdateRole()
    self:UpdateMarker()
    self:UpdateLeader()
    -- Last, so nothing above ever waits on it.
    self:UpdatePrediction(true)
end

-- The first n letters (UTF-8 characters) of a readable name; a secret
-- name, or n of 0, as it is (the font string cuts it at the button's edge).
local CHAR = "()[%z\1-\127\194-\244][\128-\191]*"
local function shorten(name, n)
    if not n or n <= 0 or not readable(name) or type(name) ~= "string" then return name end -- secret-ok (checked)
    local count = 0
    for pos in name:gmatch(CHAR) do -- secret-ok (checked above)
        count = count + 1
        if count > n then return name:sub(1, pos - 1) end -- secret-ok (checked above)
    end
    return name
end
ns.Shorten = shorten

function Button:UpdateName()
    -- Secret names still show (whole); nil clears.
    self.name:SetText((shorten(UnitName(self.unit), self:Settings().nameLength)))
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

-- max: the maximum health may have changed too (UNIT_MAXHEALTH or a full
-- redraw; the game's frames set it only then, not per health event).
function Button:UpdateHealth(recolour, max)
    local unit = self.unit
    if not unit then return end
    if max then self.health:SetMinMaxValues(0, UnitHealthMax(unit)) end
    self.health:SetValue(UnitHealth(unit))
    local word = self:StatusWord()
    if word ~= self.word then
        self.word = word
        self.status:SetText(word or "")
        recolour = true
    end
    if recolour then self:UpdateColour() end
end

-- Incoming heals, absorbs and heal absorbs, as the settings ask. full:
-- the maximum health may have changed too.
function Button:UpdatePrediction(full)
    self.predict:Update(self.unit, host:GetDB(), full)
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

-- The group leader's crown, where the setting asks for it (raid frames);
-- none when the answer is secret.
function Button:UpdateLeader()
    local on = false
    if self.unit and self:Settings().showLeader then
        local leader = UnitIsGroupLeader(self.unit)
        on = readable(leader) and leader and true or false -- secret-ok (checked)
    end
    self.leader:SetShown(on)
end
