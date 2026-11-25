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
--
-- Range fading and status icons (3.5), as the game's CompactUnitFrame
-- does them (Blizzard_UnitFrame/Shared/CompactUnitFrame.lua, live and
-- forever): UnitInRange is always secret, so its answer goes straight to
-- SetAlphaFromBoolean on the button's own plain pieces (the background,
-- the two bars and the overlay frame with the texts and icons), never
-- into an if. The secure button's own alpha is never set. The centre icon
-- shows a ready check, else an incoming summon, a resurrection or another
-- phase, in the game's order; each answer is checked with issecretvalue,
-- and a secret or missing API shows nothing.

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
local ASSIST_ICON = "Interface\\GroupFrame\\UI-Group-AssistantIcon"
-- Ready check answers (the game's READY_CHECK_*_TEXTURE files).
local READY_ICONS = {
    ready = _G.READY_CHECK_READY_TEXTURE or "Interface\\RaidFrame\\ReadyCheck-Ready",
    notready = _G.READY_CHECK_NOT_READY_TEXTURE or "Interface\\RaidFrame\\ReadyCheck-NotReady",
    waiting = _G.READY_CHECK_WAITING_TEXTURE or "Interface\\RaidFrame\\ReadyCheck-Waiting",
}
-- The centre icons of the game's raid frames (CompactUnitFrame.lua,
-- centerStatusSetupData): an atlas, and a file where there is one for a
-- client without the atlas.
local STATUS_ICONS = {
    summonPending = { "RaidFrame-Icon-SummonPending" },
    summonAccepted = { "RaidFrame-Icon-SummonAccepted" },
    summonDeclined = { "RaidFrame-Icon-SummonDeclined" },
    resurrect = { "RaidFrame-Icon-Rez", "Interface\\RaidFrame\\Raid-Icon-Rez" },
    phase = { "RaidFrame-Icon-Phasing" },
}
-- The game shows the phasing icon only for members within 250 yards
-- (CompactUnitFrame's DISTANCE_THRESHOLD_SQUARED).
local PHASE_DISTANCE_SQUARED = 250 * 250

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
-- Range: only while range fading is on and the button shows (the game
-- registers it only while its frame is visible: "C++ does extra work to
-- send these events while any frame is registered for them").
local RANGE_EVENTS = { "UNIT_IN_RANGE_UPDATE" }
-- Phase changes, for the status icon, where the client has them. The
-- summon, resurrect and ready check events are group-wide (Group.lua).
local STATUS_EVENTS = {}
if _G.UnitPhaseReason then STATUS_EVENTS[1] = "UNIT_PHASE" end
-- Distance, for the phasing icon's 250 yards: like the range event, only
-- while the button shows (the game's CompactUnitFrame_UpdateUnitEvents).
local DISTANCE_EVENTS = {}
if _G.UnitPhaseReason and _G.UnitDistanceSquared then DISTANCE_EVENTS[1] = "UNIT_DISTANCE_CHECK_UPDATE" end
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
    -- The centre: ready check over the status icon (summon, resurrect,
    -- phase), both in the middle of the health bar.
    self.statusIcon = over:CreateTexture(nil, "OVERLAY", nil, 1)
    self.statusIcon:Hide()
    self.readyIcon = over:CreateTexture(nil, "OVERLAY", nil, 2)
    self.readyIcon:Hide()
    self.over = over
    -- What range fading fades: Fathom's own plain pieces, never the
    -- secure button (DESIGN.md, "Range fading").
    self.fades = { self.bg, self.health, self.power, over }

    self.events = CreateFrame("Frame", nil, f)
    self.events:SetScript("OnEvent", function(_, event) self:OnEvent(event) end)
    f:HookScript("OnAttributeChanged", function(_, name, value)
        if name == "unit" then self:SetUnit(value) end
    end)
    -- A hidden button draws nothing (its header, or the whole UI, is
    -- hidden); it catches up in full when it shows.
    f:HookScript("OnShow", function()
        self:RegisterUnitEvents() -- the range event only while shown
        self:Update()
    end)
    f:HookScript("OnHide", function() self:RegisterUnitEvents() end)
    -- The member's tooltip on mouseover (the core's UnitBars.HookTooltip).
    UnitBars.HookTooltip(f, function() return self.unit end)

    -- Clicks, then ClickCastFrames (Clique and other click-casting
    -- addons), once out of combat. A button made in combat already went
    -- to the click-casting header in the INIT snippet.
    Fathom.ClickCast.Register(f)

    self:Layout()
    self:SetUnit(f:GetAttribute("unit"))
    -- Buffs, debuffs and the dispel highlight (3.4, Auras.lua): made out of
    -- combat, only those switched on.
    ns.Auras.Attach(self)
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
    -- The centre icons: a little bigger than the others, never taller
    -- than the health bar.
    local centre = math.max(8, math.min(math.floor(icon * 1.4), self:HealthHeight() - 4))
    for _, t in ipairs({ self.statusIcon, self.readyIcon }) do
        t:SetSize(centre, centre)
        t:ClearAllPoints()
        t:SetPoint("CENTER", self.health, "CENTER", 0, 0)
    end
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
    local db = host:GetDB()
    local power = self.power:IsShown()
    local predict = predictionWanted(db)
    local range = (db.rangeFade and self.frame:IsVisible()) and true or false
    local status = db.statusIcons and true or false
    local distance = (status and self.frame:IsVisible()) and true or false
    if unit == self.registered and power == self.registeredPower and predict == self.registeredPredict
        and range == self.registeredRange and status == self.registeredStatus
        and distance == self.registeredDistance then
        return
    end
    self.registered, self.registeredPower, self.registeredPredict = unit, power, predict
    self.registeredRange, self.registeredStatus, self.registeredDistance = range, status, distance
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
    if range then
        for _, event in ipairs(RANGE_EVENTS) do e:RegisterUnitEvent(event, unit) end
    end
    if status then
        for _, event in ipairs(STATUS_EVENTS) do e:RegisterUnitEvent(event, unit) end
    end
    if distance then
        for _, event in ipairs(DISTANCE_EVENTS) do e:RegisterUnitEvent(event, unit) end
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
    -- The aura containers don't follow the unit attribute: told here.
    ns.Auras.Follow(self)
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
    elseif event == "UNIT_IN_RANGE_UPDATE" then
        self.dRange = true
    elseif event == "UNIT_PHASE" or event == "UNIT_DISTANCE_CHECK_UPDATE" then
        self.dStatus = true
    else -- connection, flags (dead, ghost): recoloured when the word changes
        -- (the game's frames redo the centre icon on these too)
        self.dHealth, self.dStatus = true, true
    end
    UnitBars.Queue(self)
end

-- Group.lua's roster check, done at the next frame (after the headers set
-- their units): a full redraw only if someone else is now behind the token.
-- Not for a button already redrawn in full this frame (GetTime() is the
-- same all frame long): with a secret GUID it would redraw it twice.
function Button:MarkRoster()
    if self.drawnAt == GetTime() then return end
    self.dRoster, self.dRange = true, true
    UnitBars.Queue(self)
end

-- Group.lua's light refreshes: range (your target changed, a roster
-- change) and the centre icon (a summon or resurrection for this unit),
-- drawn at the next frame with everything else marked.
function Button:MarkRange()
    if not self.unit or not self.frame:IsVisible() then return end
    self.dRange = true
    UnitBars.Queue(self)
end

function Button:MarkStatus()
    if not self.unit or not self.frame:IsVisible() then return end
    self.dStatus = true
    UnitBars.Queue(self)
end

-- The flush (UnitBars.Queue): each marked part once. Marks are cleared
-- first, so a part that fails is not retried every frame.
function Button:Flush()
    local roster, name, health, colour, max = self.dRoster, self.dName, self.dHealth, self.dColour, self.dMax
    local power, powerColour, predict = self.dPower, self.dPowerColour, self.dPredict
    local range, status = self.dRange, self.dStatus
    self:ClearMarks()
    if not self.unit or not self.frame:IsVisible() then return end -- OnShow redraws it
    if roster and not self:SamePerson(self.unit) then return self:Update() end
    if roster then self:UpdateLeader() end -- assistants are promoted with a roster change
    if name then self:UpdateName() end
    if health then self:UpdateHealth(colour, max) end
    if power then self:UpdatePower(powerColour) end
    if range then self:UpdateRange() end
    if status then self:UpdateStatusIcon() end
    if predict then self:UpdatePrediction(max) end
end

function Button:ClearMarks()
    self.dRoster, self.dName, self.dHealth, self.dColour, self.dMax = false, false, false, false, false
    self.dPower, self.dPowerColour, self.dPredict, self.dRange, self.dStatus = false, false, false, false, false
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
        self.ready = nil
        return
    end
    -- Who was drawn (SetUnit's and the roster check's test); nil when secret.
    local guid = UnitGUID(unit)
    local known = readable(guid) and guid or nil -- secret-ok (checked)
    -- Someone else, or nobody can tell, or not drawn since it was hidden:
    -- the aura containers rebuild (the game's SetUnit does nothing for the
    -- same token). The same person drawn again costs nothing. A raid
    -- button showing someone for the first time gets its containers.
    ns.Auras.Update(self, not (self.drawn and known ~= nil and known == self.guid))
    -- Someone else (or nobody can tell): the last person's ready check
    -- answer, kept while it lingers, isn't theirs.
    if self.ready and not (known ~= nil and known == self.guid) then self.ready = nil end
    self.guid = known
    self.drawn, self.drawnAt = true, GetTime()
    self:UpdateName()
    self:UpdateHealth(true, true)
    self:UpdatePower(true)
    self:UpdateRole()
    self:UpdateMarker()
    self:UpdateLeader()
    self:UpdateRange()
    self:UpdateReadyCheck()
    self:UpdateStatusIcon()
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

-- The group leader's crown, or a raid assistant's flag, where the setting
-- asks for them; none when the answer is secret.
function Button:UpdateLeader()
    local file
    if self.unit and self:Settings().showLeader then
        local leader = UnitIsGroupLeader(self.unit)
        if readable(leader) and leader then -- secret-ok (checked)
            file = LEADER_ICON
        elseif _G.UnitIsGroupAssistant and IsInRaid() then
            local assist = UnitIsGroupAssistant(self.unit)
            if readable(assist) and assist then file = ASSIST_ICON end -- secret-ok (checked)
        end
    end
    if file then self.leader:SetTexture(file) end
    self.leader:SetShown(file ~= nil)
end

---------------------------------------------------------------------------
-- Range fading (3.5)
---------------------------------------------------------------------------

-- Is this button you? Your own frame never fades: the game answers "not
-- checked" for you, and that answer is secret too, so it can't be used.
-- The token, else UnitIsUnit when readable, else the GUID drawn.
function Button:IsPlayer()
    local unit = self.unit
    if unit == "player" then return true end
    local same = UnitIsUnit(unit, "player")
    if readable(same) then return same and true or false end -- secret-ok (checked)
    local mine = UnitGUID("player")
    return self.guid ~= nil and readable(mine) and self.guid == mine or false -- secret-ok (checked)
end

-- Every faded piece at one plain alpha.
function Button:SetFade(alpha)
    for _, r in ipairs(self.fades) do r:SetAlpha(alpha) end
end

-- The out-of-range alpha from the settings (a percent), 0.05 to 1.
function ns.RangeAlpha(db)
    local pct = tonumber(db.rangeAlpha) or 40
    return math.max(0.05, math.min(1, pct / 100))
end

-- In range: whole; out of range: the setting's alpha. As the game's
-- CompactUnitFrame_UpdateInRange: a member the game didn't check (you, or
-- someone it can't see) isn't faded. Readable answers are used as they
-- are; secret ones go straight to SetAlphaFromBoolean, which takes them.
-- A piece without that setter (an older client) stays whole.
function Button:UpdateRange()
    local unit = self.unit
    local db = host:GetDB()
    if not unit or not db.rangeFade or not _G.UnitInRange or self:IsPlayer() then return self:SetFade(1) end
    local inRange, checked = UnitInRange(unit)
    if readable(checked) and not checked then return self:SetFade(1) end -- secret-ok (checked)
    if type(inRange) == "nil" then return self:SetFade(1) end
    local out = ns.RangeAlpha(db)
    if readable(inRange) then return self:SetFade(inRange and 1 or out) end -- secret-ok (checked)
    for _, r in ipairs(self.fades) do
        if r.SetAlphaFromBoolean then
            r:SetAlphaFromBoolean(inRange, 1, out)
        else
            r:SetAlpha(1)
        end
    end
end

---------------------------------------------------------------------------
-- Ready check and the centre status icon (3.5)
---------------------------------------------------------------------------

-- Set texture t to an icon from STATUS_ICONS: the atlas when the client
-- has it (or can't say), else the file; false when it has neither.
local function setIcon(t, icon)
    local C = _G.C_Texture
    if not (C and C.GetAtlasInfo) or C.GetAtlasInfo(icon[1]) then
        t:SetAtlas(icon[1])
        return true
    end
    if icon[2] then
        t:SetTexture(icon[2])
        return true
    end
    return false
end

-- This member's ready check answer: "ready", "notready", "waiting" or nil
-- (no check, the setting off, or a secret answer). After the check ends
-- (ns.readyCheckOver, Group.lua), the answer stays as it was for a few
-- seconds, with "waiting" turned into "not ready", as the game's frames do.
function Button:UpdateReadyCheck()
    local status
    if self.unit and host:GetDB().readyCheck and _G.GetReadyCheckStatus then
        if ns.readyCheckOver then
            status = self.ready
        else
            local s = GetReadyCheckStatus(self.unit)
            if readable(s) and READY_ICONS[s] then status = s end -- secret-ok (checked)
        end
    end
    self.ready = status
    if status then
        self.readyIcon:SetTexture(READY_ICONS[status])
        self.readyIcon:Show()
    else
        self.readyIcon:Hide()
    end
end

-- The ready check ended: no answer yet means not ready.
function Button:FinishReadyCheck()
    if self.ready == "waiting" then self.ready = "notready" end
    self:UpdateReadyCheck()
end

-- Which centre icon, in the game's order: a summon (pending, accepted or
-- declined), a resurrection on its way, then another phase (only within
-- 250 yards, as the game's frames). Each API is looked up first and each
-- answer checked with issecretvalue; anything missing or secret is skipped.
function Button:StatusIconKey()
    local unit = self.unit
    local summon = _G.C_IncomingSummon
    if summon and summon.HasIncomingSummon and summon.IncomingSummonStatus then
        local has = summon.HasIncomingSummon(unit)
        if readable(has) and has then -- secret-ok (checked)
            local st = summon.IncomingSummonStatus(unit)
            local S = _G.Enum and Enum.SummonStatus or {}
            if readable(st) then -- secret-ok (checked)
                if st == (S.Pending or 1) then return "summonPending" end -- secret-ok (checked)
                if st == (S.Accepted or 2) then return "summonAccepted" end -- secret-ok (checked)
                if st == (S.Declined or 3) then return "summonDeclined" end -- secret-ok (checked)
            end
        end
    end
    if _G.UnitHasIncomingResurrection then
        local res = UnitHasIncomingResurrection(unit)
        if readable(res) and res then return "resurrect" end -- secret-ok (checked)
    end
    if _G.UnitPhaseReason and _G.UnitDistanceSquared then
        local d, checked = UnitDistanceSquared(unit)
        if readable(d) and readable(checked) and checked and type(d) == "number" -- secret-ok (checked)
            and d < PHASE_DISTANCE_SQUARED then -- secret-ok (checked)
            local reason = UnitPhaseReason(unit)
            if readable(reason) then return "phase" end -- secret-ok (checked)
        end
    end
    return nil
end

function Button:UpdateStatusIcon()
    local key
    if self.unit and host:GetDB().statusIcons then key = self:StatusIconKey() end
    if key and setIcon(self.statusIcon, STATUS_ICONS[key]) then
        self.statusKey = key
        self.statusIcon:Show()
    else
        self.statusKey = nil
        self.statusIcon:Hide()
    end
end
