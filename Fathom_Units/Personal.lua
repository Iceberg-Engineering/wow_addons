-- Fathom_Units: the personal resource bar (roadmap 5.8). A small frame of
-- your own health and power, apart from the player frame, below the middle
-- of the screen, moved in Edit Mode. Built from the core's shared bar
-- pieces (Fathom.UnitBars: NewBar, Queue, the health and power colours),
-- as the player frame is; values go straight to the bars (secret in combat
-- on Forever), never into Lua maths or a branch.
--
-- Off by default, and nothing is made until it is first switched on: no
-- frame, no movable, no events. A plain frame, not a secure one, that
-- takes no mouse: Show and Hide work in combat, and nothing protected
-- touches it. When it shows ("show" setting):
--   always   always (pet battles too; it hides only with the whole UI)
--   combat   only in combat (PLAYER_REGEN_DISABLED to PLAYER_REGEN_ENABLED)
--   target   with a target, or in combat (also PLAYER_TARGET_CHANGED)
-- and always while Edit Mode is open, so it can be seen where it goes.
-- Health and power events are registered only while the frame shows
-- (OnShow, OnHide), so "in combat only" costs nothing out of combat; they
-- only mark what changed and queue the frame for the core's once-a-frame
-- flush (UnitBars.Queue), no OnUpdate of its own.
--
-- The game's own Personal Resource Display (Blizzard_PersonalResourceDisplay,
-- loaded on WoW Forever too, with a Camelot file of its own) shows while
-- the CVar nameplateShowSelf is on (Options > Combat). Hiding it never
-- touches its frame: Fathom turns the CVar off, out of combat, through the
-- core's KeepCVar (which keeps the value it had where the game keeps the
-- CVar, and gives it back at login when Units doesn't load), and gives it
-- back when the game's display is picked again (no /reload: the game
-- follows the CVar at once, CVarCallbackRegistry). Only when hideGame
-- changes, and once when Units loads: a player who ticks the option again
-- keeps it until then.

local _, ns = ...
local host = ns.host
local UnitBars = Fathom.UnitBars

local Personal = {}
ns.Personal = Personal

local PAD = 1
local CVAR = "nameplateShowSelf"
Personal.CVAR = CVAR
-- Default place: below the middle of the screen, above the player cast bar
-- (CENTER 0, -110) and the target cast bar (CENTER 180, -83, its top at
-- -74; at -64 the bar's bottom touched it), clear of the unit frames at
-- either side.
Personal.DEFAULT = { point = "CENTER", x = 0, y = -52 }
-- The Healer layout keeps the middle for group frames (BOTTOM 0, 207 and
-- up) and puts the player frame above the game's: there it goes over the
-- player cast bar (CENTER -340, 42), at the left.
Personal.PRESETS = { Healer = { "CENTER", -340, 70 } }

local bar                     -- the frame and its bars, made at first use
local inCombat = false        -- between PLAYER_REGEN_DISABLED and _ENABLED
local editing = false         -- Edit Mode open

local function settings() return host:GetDB().personal end

---------------------------------------------------------------------------
-- The game's display (the CVar)
---------------------------------------------------------------------------

local Keep = Fathom.KeepCVar

-- Does this client have the game's display: its CVar, and no game rule
-- turning the display off (Blizzard_SettingsDefinitions_Frame/Combat.lua
-- offers the option only without PersonalResourceDisplayDisabled)?
function Personal.GameHasDisplay()
    local C = _G.C_CVar
    local get = (C and C.GetCVar) or _G.GetCVar
    if not get or get(CVAR) == nil then return false end
    local rules, rule = _G.C_GameRules, _G.Enum and _G.Enum.GameRule and _G.Enum.GameRule.PersonalResourceDisplayDisabled
    if rules and rules.IsGameRuleActive and rule ~= nil then
        local ok, active = pcall(rules.IsGameRuleActive, rule)
        if ok and active == true then return false end
    end
    return true
end

-- Is the game's display switched on in its options now?
function Personal.GameShown()
    local C = _G.C_CVar
    local get = (C and C.GetCVar) or _G.GetCVar
    local v = get and get(CVAR)
    return v ~= nil and tostring(v) ~= "0"
end

-- hide: the game's display should be hidden. Out of combat only (the CVar
-- may be one the game won't let addons change in combat).
function Personal.ApplyGame(hide)
    host:RunOutOfCombat(function()
        if hide then
            if Personal.GameHasDisplay() then Keep.Hide("Units", CVAR, "0") end
        else
            Keep.Restore(CVAR)
        end
    end, "personal:game")
end

-- The hideGame last applied this session (nil: none yet).
local lastHide

---------------------------------------------------------------------------
-- Fathom's bar
---------------------------------------------------------------------------

local UNIT_EVENTS = { "UNIT_HEALTH", "UNIT_MAXHEALTH", "UNIT_POWER_FREQUENT", "UNIT_MAXPOWER", "UNIT_DISPLAYPOWER" }

local Bar = {}
Bar.__index = Bar

-- Health and power: marks, then one redraw at the next frame.
function Bar:OnUnitEvent(event)
    if event == "UNIT_HEALTH" or event == "UNIT_MAXHEALTH" then
        self.dHealth = true
    elseif event == "UNIT_DISPLAYPOWER" then
        self.dPower, self.dPowerColour = true, true
    else
        self.dPower = true
    end
    UnitBars.Queue(self)
end

function Bar:Flush()
    local health, power, colour = self.dHealth, self.dPower, self.dPowerColour
    self.dHealth, self.dPower, self.dPowerColour = false, false, false
    if not self.frame:IsVisible() then return end -- OnShow redraws it
    if health then self:UpdateHealth() end
    if power then self:UpdatePower(colour) end
end

function Bar:UpdateHealth()
    self.health:SetMinMaxValues(0, UnitHealthMax("player"))
    self.health:SetValue(UnitHealth("player"))
end

function Bar:UpdatePower(recolour)
    self.power:SetMinMaxValues(0, UnitPowerMax("player"))
    self.power:SetValue(UnitPower("player"))
    if recolour then self.power:SetStatusBarColor(ns.Colors.Power("player")) end
end

function Bar:Update()
    self.dHealth, self.dPower, self.dPowerColour = false, false, false
    self:UpdateHealth()
    self:UpdatePower(true)
    self.health:SetStatusBarColor(ns.Colors.Health("player", host:GetDB().classColours))
end

-- Sizes from the stored numbers only (never read back from a bar).
function Bar:Layout()
    local s = settings()
    local powerH = s.showPower and s.powerHeight or 0
    local f = self.frame
    f:SetSize(s.width, s.height + 2 * PAD + (powerH > 0 and powerH + PAD or 0))
    self.health:ClearAllPoints()
    self.health:SetPoint("TOPLEFT", PAD, -PAD)
    self.health:SetPoint("TOPRIGHT", -PAD, -PAD)
    self.health:SetHeight(s.height)
    self.power:ClearAllPoints()
    self.power:SetPoint("BOTTOMLEFT", PAD, PAD)
    self.power:SetPoint("BOTTOMRIGHT", -PAD, PAD)
    self.power:SetHeight(math.max(1, powerH))
    self.power:SetShown(powerH > 0)
    self:Style()
end

function Bar:Style()
    self.frame.bg:SetVertexColor(host:Color("line"))
    self.health.bg:SetVertexColor(host:Color("surface"))
    self.power.bg:SetVertexColor(host:Color("surface"))
    if self.frame:IsVisible() then self:Update() end
end

local function build()
    local f = CreateFrame("Frame", "FathomUnits_Personal", UIParent)
    local self = setmetatable({ frame = f }, Bar)
    -- Edit Mode may already be open (switched on from its panel).
    local E = Fathom.EditMode
    editing = (E and E.IsActive and E.IsActive()) and true or false
    f:EnableMouse(false) -- clicks go through to the world
    f:Hide()
    f.bg = f:CreateTexture(nil, "BACKGROUND")
    f.bg:SetTexture(UnitBars.WHITE)
    f.bg:SetAllPoints()
    self.health = UnitBars.NewBar(f)
    self.power = UnitBars.NewBar(f)
    -- Health and power events only while it shows: a hidden bar listens
    -- to nothing but the few that decide whether it shows.
    f:SetScript("OnEvent", function(_, event) self:OnUnitEvent(event) end)
    f:SetScript("OnShow", function()
        for _, event in ipairs(UNIT_EVENTS) do f:RegisterUnitEvent(event, "player") end
        self:Update()
    end)
    f:SetScript("OnHide", function() f:UnregisterAllEvents() end)
    -- What decides whether it shows: registered only while it is on.
    self.events = CreateFrame("Frame")
    self.events:SetScript("OnEvent", function(_, event)
        if event == "PLAYER_REGEN_DISABLED" then
            inCombat = true
        elseif event == "PLAYER_REGEN_ENABLED" then
            inCombat = false
        elseif event == "PLAYER_ENTERING_WORLD" then
            inCombat = InCombatLockdown() and true or false
            if f:IsShown() then self:Update() end
        end
        Personal.UpdateShown()
    end)
    host:AddMovable(f, "personal", { label = "Personal resource bar", point = Personal.DEFAULT.point,
        x = Personal.DEFAULT.x, y = Personal.DEFAULT.y, presets = Personal.PRESETS, visible = function() return settings().enabled == true end })
    return self
end

-- Should Fathom's bar show now? Plain booleans only (UnitExists is never
-- secret: the game's own frames branch on it).
local function wanted(s)
    if not s.enabled then return false end
    if editing then return true end
    if s.show == "combat" then return inCombat end
    if s.show == "target" then return inCombat or (UnitExists("target") and true or false) end
    return true
end
Personal.Wanted = function() return wanted(settings()) end

function Personal.UpdateShown()
    if not bar then return end
    bar.frame:SetShown(wanted(settings()))
end

-- Settings or profile changed: build when first switched on, then lay out,
-- (un)register what decides whether it shows, and show or hide.
function Personal.Apply()
    local s = settings()
    -- The game's option only when the choice changed (or first, when Units
    -- loads), so a profile change or another setting never undoes what the
    -- player set in the game's options meanwhile.
    local hide = s.hideGame == true
    if hide ~= lastHide then
        lastHide = hide
        Personal.ApplyGame(hide)
    end
    if not s.enabled and not bar then return end
    bar = bar or build()
    local e = bar.events
    e:UnregisterAllEvents()
    if s.enabled then
        inCombat = InCombatLockdown() and true or false
        e:RegisterEvent("PLAYER_ENTERING_WORLD")
        if s.show == "combat" or s.show == "target" then
            e:RegisterEvent("PLAYER_REGEN_DISABLED")
            e:RegisterEvent("PLAYER_REGEN_ENABLED")
        end
        if s.show == "target" then e:RegisterEvent("PLAYER_TARGET_CHANGED") end
        bar:Layout()
    end
    Personal.UpdateShown()
    if Fathom.EditMode.UpdateOverlay then Fathom.EditMode.UpdateOverlay("Units.personal") end
end

function Personal.Style()
    if bar then bar:Style() end
end

-- (tests)
function Personal.Bar() return bar end

host:On("EDIT_MODE", function(_, on)
    editing = on == true
    Personal.UpdateShown()
end)
