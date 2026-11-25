-- Fathom_DataBars: one bar. A plain frame (never protected) that moves in
-- Edit Mode, holding what shows: a background, a lighter bar behind the
-- fill (rested XP), two quest XP bars between them, the fill, a 1px
-- border and centred text. The frame
-- itself stays put while there is nothing to show (so Edit Mode can still
-- move it); only what it holds hides. It hides in pet battles, as the
-- game's bars do, on the pet battle events: the frame isn't protected, so
-- it may be shown and hidden in combat. (A state driver would not do: its
-- registration goes through the game's secure state driver manager, which
-- is protected and refused in combat, and settings, the "which shows"
-- choice and profile switches can all apply in combat.)

local _, ns = ...
local host = ns.host
local Kit = host:Kit()

local WHITE = "Interface\\Buttons\\WHITE8x8"
local PET_BATTLE_START, PET_BATTLE_END = "PET_BATTLE_OPENING_START", "PET_BATTLE_CLOSE"

-- In a pet battle now? (At enable; the events follow it after.)
local function inPetBattle()
    local v = ns.call(_G.C_PetBattles and _G.C_PetBattles.IsInBattle)
    return ns.readable(v) and v == true
end

local Bar = {}
Bar.__index = Bar
ns.Bar = Bar

function ns.NewBar(key)
    local f = CreateFrame("Frame", "FathomDataBars_" .. key, UIParent)
    f:SetFrameStrata("LOW")
    local self = setmetatable({ key = key, frame = f, hovered = false }, Bar)
    local body = CreateFrame("Frame", nil, f)
    body:SetAllPoints(f)
    body:EnableMouse(true)
    body:Hide()
    self.body = body
    body.bg = body:CreateTexture(nil, "BACKGROUND")
    body.bg:SetTexture(WHITE)
    body.bg:SetAllPoints(body)
    self.rested = CreateFrame("StatusBar", nil, body)
    self.rested:SetStatusBarTexture(WHITE)
    self.rested:SetPoint("TOPLEFT", body, "TOPLEFT", 1, -1)
    self.rested:SetPoint("BOTTOMRIGHT", body, "BOTTOMRIGHT", -1, 1)
    self.rested:Hide()
    -- Quest XP (5.10): every quest in the log (fainter) over rested, the
    -- quests ready to turn in over that, the fill on top. Each runs from
    -- the bar's start, so what shows of it is the part past the one above.
    local level = self.rested:GetFrameLevel()
    self.questAll = CreateFrame("StatusBar", nil, body)
    self.questDone = CreateFrame("StatusBar", nil, body)
    for i, q in ipairs({ self.questAll, self.questDone }) do
        q:SetStatusBarTexture(WHITE)
        q:SetPoint("TOPLEFT", body, "TOPLEFT", 1, -1)
        q:SetPoint("BOTTOMRIGHT", body, "BOTTOMRIGHT", -1, 1)
        q:SetFrameLevel(level + i)
        q:Hide()
    end
    self.fill = CreateFrame("StatusBar", nil, body)
    self.fill:SetStatusBarTexture(WHITE)
    self.fill:SetPoint("TOPLEFT", body, "TOPLEFT", 1, -1)
    self.fill:SetPoint("BOTTOMRIGHT", body, "BOTTOMRIGHT", -1, 1)
    self.fill:SetFrameLevel(level + 3)
    self.edge = Kit.Border(body, "line2")
    self.text = self.fill:CreateFontString(nil, "OVERLAY")
    self.text:SetPoint("CENTER", body, "CENTER", 0, 0)
    self.text:SetWordWrap(false)
    self.text:SetMaxLines(1)
    body:SetScript("OnEnter", function()
        self.hovered = true
        self:ShowTip()
    end)
    body:SetScript("OnLeave", function()
        self.hovered = false
        GameTooltip:Hide()
    end)
    self.events = CreateFrame("Frame", nil, UIParent)
    self.events:SetScript("OnEvent", function(_, event, ...)
        if event == PET_BATTLE_START then
            self.frame:Hide()
        elseif event == PET_BATTLE_END then
            self.frame:Show()
        elseif self.OnEvent then
            self:OnEvent(event, ...)
        end
    end)
    return self
end

-- s: this bar's settings (width, height).
function Bar:Layout(s)
    self.settings = s
    self:Style()
end

-- The text's size at the account's frame text size (host:SetFont's).
local TEXT_SIZE = 10
function ns.BarTextSize()
    return math.floor(TEXT_SIZE * host:FrameTextScale() + 0.5)
end

function Bar:Style()
    local s = self.settings
    -- The text follows the frame text size all the way (R4.4), and the bar
    -- is at least as tall as the text, growing down from its top. The
    -- text is as wide as the bar, on one line, cut with "..." where it
    -- doesn't fit, so a long faction name never runs onto the other bar.
    local size = ns.BarTextSize()
    if s then
        self.frame:SetSize(s.width, math.max(s.height, size))
        self.text:SetWidth(math.max(1, s.width - 4))
    end
    self.body.bg:SetVertexColor(host:Color("surface"))
    host:SetFont(self.text, "body", TEXT_SIZE, "OUTLINE")
    self.text:SetTextColor(host:Color("text"))
    if self.colour then self:SetColour(self.colour) end
    if self.restedColour then self.rested:SetStatusBarColor(host:Color(self.restedColour)) end
    if self.restedAlpha then self.rested:SetAlpha(self.restedAlpha) end
    if self.questColour then self:QuestColours() end
end

-- token: a theme colour, or { r, g, b } for a fixed one.
function Bar:SetColour(token)
    self.colour = token
    if type(token) == "table" then
        self.fill:SetStatusBarColor(token[1], token[2], token[3])
    else
        self.fill:SetStatusBarColor(host:Color(token))
    end
end

-- The fill: value out of max (numbers checked readable by the caller).
function Bar:Set(value, max, text)
    self.fill:SetMinMaxValues(0, max)
    self.fill:SetValue(value)
    self.text:SetText(text or "")
end

-- The lighter bar behind the fill (rested XP): up to value out of max, or
-- none (nil).
function Bar:SetRested(value, max, token, alpha)
    if not value then
        self.rested:Hide()
        return
    end
    self.restedColour, self.restedAlpha = token, alpha
    self.rested:SetStatusBarColor(host:Color(token))
    self.rested:SetAlpha(alpha or 1)
    self.rested:SetMinMaxValues(0, max)
    self.rested:SetValue(value)
    self.rested:Show()
end

function Bar:QuestColours()
    local r, g, b = host:Color(self.questColour)
    self.questDone:SetStatusBarColor(r, g, b)
    self.questDone:SetAlpha(1)
    self.questAll:SetStatusBarColor(r, g, b)
    self.questAll:SetAlpha(self.questAllAlpha or 1)
end

local function segment(q, v, max)
    if v then
        q:SetMinMaxValues(0, max)
        q:SetValue(v)
        q:Show()
    else
        q:Hide()
    end
end

-- Quest XP past the fill: the quests ready to turn in up to done, every
-- quest up to all (fainter), each out of max; nil for none. The caller
-- keeps them within max.
function Bar:SetQuest(done, all, max, token, allAlpha)
    if done or all then
        self.questColour, self.questAllAlpha = token, allAlpha
        self:QuestColours()
    end
    segment(self.questDone, done, max)
    segment(self.questAll, all, max)
end

-- What the bar holds shows (true) or not (false); the frame stays.
function Bar:SetShown(on)
    self.body:SetShown(on)
    if not on and self.hovered then
        self.hovered = false
        GameTooltip:Hide()
    end
end

function Bar:IsShowing()
    return self.frame:IsShown() and self.body:IsShown()
end

-- Listen for an event, skipping one this client doesn't know.
local function register(e, name, unit)
    local check = _G.C_EventUtils and _G.C_EventUtils.IsEventValid
    if check and not check(name) then return end
    if unit then
        pcall(e.RegisterUnitEvent, e, name, unit)
    else
        pcall(e.RegisterEvent, e, name)
    end
end

-- On or off: the frame and its events (its own and the pet battle ones).
-- The frame isn't protected and nothing here is a protected call, so this
-- may run in combat. events: a list of
-- { name, unit } (unit for RegisterUnitEvent), registered only while on;
-- an event the client doesn't know is skipped.
function Bar:Enable(on, events)
    local f, e = self.frame, self.events
    e:UnregisterAllEvents()
    if on then
        f:SetShown(not inPetBattle())
        register(e, PET_BATTLE_START)
        register(e, PET_BATTLE_END)
        for _, ev in ipairs(events) do register(e, ev[1], ev[2]) end
    else
        f:Hide()
        self:SetShown(false)
    end
    self.on = on
end

-- The tooltip: self.Tip(tooltip) fills it (set by DataBars.lua). Above
-- the bar in the lower half of the screen, below it in the upper half.
function Bar:ShowTip()
    if not self.Tip then return end
    local _, y = self.frame:GetCenter()
    local high = type(y) == "number" and y > (UIParent:GetHeight() or 0) / 2
    GameTooltip:SetOwner(self.body, high and "ANCHOR_BOTTOM" or "ANCHOR_TOP")
    self.Tip(GameTooltip)
    GameTooltip:Show()
end

-- After an update: a tooltip that is open shows the new numbers.
function Bar:RefreshTip()
    if self.hovered and self.body:IsVisible() then self:ShowTip() end
end
