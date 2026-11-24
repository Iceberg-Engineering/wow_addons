-- Fettle_DataBars: a bar that holds some of the game's own buttons (the
-- micro menu, the bag bar; roadmap 4.4). The buttons are never rebuilt:
-- each is moved (SetParent) into a plain frame of Fettle's and placed on a
-- grid there, so a click is the game's own button running the game's own
-- code (opening talents or the spellbook never runs from addon code).
--
-- The rules (DESIGN.md, "Hiding the Blizzard frames Fettle replaces"):
--   * Out of combat only. Every move goes through host:RunOutOfCombat
--     under one key per bar, so a change in combat waits and runs once.
--   * No fields written on the game's buttons and no functions replaced:
--     only secure hooks (hooksecurefunc on SetParent, SetPoint,
--     ClearAllPoints, Show, Hide and SetShown; HookScript on OnEnter and
--     OnLeave for the fade). Scale and fade go on Fettle's own frames,
--     never on the buttons.
--   * When the game moves a button (its own layout code), the hooks note
--     where it put it (for giving it back later) and put it back in
--     Fettle's bar, after combat if need be.
--   * Lent, not fought over: when the game moves the buttons into its
--     vehicle bar (OverrideActionBar, or VehicleMenuBar on older clients)
--     or the pet battle frame, they stay there while that shows. Fettle
--     takes them back when the game puts them home again, or once that
--     frame has gone (its OnHide, PET_BATTLE_CLOSE or
--     ActionBarController_ResetToDefault).
--   * Picking the game's puts each button back under the parent the game
--     last gave it, at the anchors the game last gave it, with no reload.

local _, ns = ...
local host = ns.host

local FADED = 0.25 -- alpha while faded and the mouse is elsewhere
local PET_BATTLE_START, PET_BATTLE_END = "PET_BATTLE_OPENING_START", "PET_BATTLE_CLOSE"

-- The game's frames that borrow the buttons for a while.
local BORROWERS = { "OverrideActionBar", "PetBattleFrame", "VehicleMenuBar" }

local ButtonBar = {}
ButtonBar.__index = ButtonBar
ns.ButtonBar = ButtonBar

-- Set while Fettle itself moves a button, so its own hooks ignore it.
local busy = false

local hidden
-- The hidden frame the buttons go under when the choice is "hidden".
function ButtonBar.Hidden()
    if not hidden then
        hidden = CreateFrame("Frame", nil, UIParent)
        hidden:Hide()
    end
    return hidden
end

-- The borrowing frame (vehicle bar, pet battle frame) a frame sits in, if
-- any: its parents are walked up (reading only).
function ButtonBar.Borrower(p)
    for _ = 1, 20 do
        if type(p) ~= "table" then return nil end
        for _, name in ipairs(BORROWERS) do
            local b = _G[name]
            if b ~= nil and p == b then return b end
        end
        if type(p.GetParent) ~= "function" then return nil end
        p = p:GetParent()
    end
end

local function inPetBattle()
    local v = ns.call(_G.C_PetBattles and _G.C_PetBattles.IsInBattle)
    return ns.readable(v) and v == true
end

-- key: "micro" or "bags" (the frame is FettleDataBars_<key>).
-- list(): the game's buttons, in order (only those that exist).
-- home(): the game's usual parent for them, when it has one (used only to
-- give back a button Fettle first met in a vehicle or pet battle bar).
function ns.NewButtonBar(key, list, home)
    local f = CreateFrame("Frame", "FettleDataBars_" .. key, UIParent)
    f:SetSize(40, 40)
    f:Hide()
    -- The buttons sit in an inner frame that takes the size setting as its
    -- scale, so the outer frame keeps the scale Edit Mode gives it.
    local inner = CreateFrame("Frame", nil, f)
    inner:SetPoint("TOPLEFT", f, "TOPLEFT", 0, 0)
    inner:SetSize(40, 40)
    local self = setmetatable({
        key = key, frame = f, inner = inner, list = list, home = home,
        mode = "game", hovered = false,
        held = {},   -- [button] = { parent = the game's parent, points = the game's anchors }
        lent = {},   -- [button] = true while the game's vehicle or pet battle bar has it
        hooked = {}, -- [button] = true once its hooks are in
        colW = {}, rowH = {}, shown = {},
    }, ButtonBar)
    self.events = CreateFrame("Frame", nil, UIParent)
    self.events:SetScript("OnEvent", function(_, event)
        if event == PET_BATTLE_START then
            self.petBattle = true
        elseif event == PET_BATTLE_END then
            self.petBattle = false
            self.reclaim = true
        end
        self:Request()
    end)
    return self
end

-- Where the buttons go for the current choice: Fettle's bar, the hidden
-- frame, or nil (the game's).
function ButtonBar:Target()
    if self.mode == "fettle" then return self.inner end
    if self.mode == "none" then return ButtonBar.Hidden() end
    return nil
end

-- Bring the world in line with the choice: now, or once combat ends.
function ButtonBar:Request()
    host:RunOutOfCombat(function() self:Sync() end, "buttons." .. self.key)
end

-- After the borrowing frames may have gone: take back what they had.
function ButtonBar:Reclaim()
    self.reclaim = true
    self:Request()
end

---------------------------------------------------------------------------
-- Hooks on the game's buttons (secure hooks only; each button once)
---------------------------------------------------------------------------

-- A button Fettle holds right now (in its bar or hidden, not lent).
function ButtonBar:Holds(b)
    return self.held[b] ~= nil and not self.lent[b]
end

-- SetPoint's anchors as a record: an anchor point replaces the earlier
-- anchor on the same point, as the client does.
local function addPoint(points, ...)
    local point = ...
    if type(point) == "string" then
        for i, p in ipairs(points) do
            if p[1] == point then
                points[i] = { ... }
                return
            end
        end
    end
    points[#points + 1] = { ... }
end

function ButtonBar:Hook(b)
    if self.hooked[b] then return end
    self.hooked[b] = true
    hooksecurefunc(b, "SetParent", function(_, parent)
        local rec = self.held[b]
        if busy or not rec then return end
        if ButtonBar.Borrower(parent) then
            -- The game's vehicle or pet battle bar takes it for a while.
            self.lent[b] = true
            return
        end
        self.lent[b] = nil
        if parent ~= self:Target() then
            rec.parent = parent -- where the game keeps it, for giving it back
            self:Request()
        end
    end)
    hooksecurefunc(b, "ClearAllPoints", function()
        if busy or not self:Holds(b) then return end
        self.held[b].points = {}
        self:Request()
    end)
    hooksecurefunc(b, "SetPoint", function(_, ...)
        if busy or not self:Holds(b) then return end
        addPoint(self.held[b].points, ...)
        self:Request()
    end)
    -- The game shows and hides some buttons (the shop, a bag slot when the
    -- bag bar is folded): the grid closes up.
    local function changed()
        if busy or not self:Holds(b) then return end
        self:Request()
    end
    hooksecurefunc(b, "Show", changed)
    hooksecurefunc(b, "Hide", changed)
    hooksecurefunc(b, "SetShown", changed)
    b:HookScript("OnEnter", function()
        if self:Holds(b) then self:SetHovered(true) end
    end)
    b:HookScript("OnLeave", function()
        if self:Holds(b) then self:SetHovered(false) end
    end)
end

-- The game's own layout calls (global functions and frame methods, where
-- the client has them): after one runs, put things right again. reclaim:
-- the call also means the borrowing frames are done with the buttons.
function ButtonBar:HookGame(calls)
    for _, c in ipairs(calls) do
        local owner, name = c[1], c[2]
        if owner == nil then owner = _G end
        if type(owner) == "table" and type(owner[name]) == "function" then
            if c.reclaim then
                hooksecurefunc(owner, name, function() self:Reclaim() end)
            else
                hooksecurefunc(owner, name, function() self:Request() end)
            end
        end
    end
    -- A borrowing frame hiding gives the buttons back.
    for _, name in ipairs(BORROWERS) do
        local b = _G[name]
        if type(b) == "table" and type(b.HookScript) == "function" then
            b:HookScript("OnHide", function() self:Reclaim() end)
        end
    end
end

---------------------------------------------------------------------------
-- Moving
---------------------------------------------------------------------------

local function readPoints(b)
    local out = {}
    for i = 1, (b:GetNumPoints() or 0) do out[i] = { b:GetPoint(i) } end
    return out
end

-- Give a button back to the game: the parent and anchors the game last
-- gave it. A button the game's vehicle or pet battle bar has is the
-- game's already.
function ButtonBar:Release(b)
    local rec, lent = self.held[b], self.lent[b]
    self.held[b], self.lent[b] = nil, nil
    if lent or ButtonBar.Borrower(b:GetParent()) then return end
    b:SetParent(rec.parent or (self.home and self.home()) or UIParent)
    if #rec.points > 0 then
        b:ClearAllPoints()
        for _, p in ipairs(rec.points) do b:SetPoint(unpack(p)) end
    end
end

function ButtonBar:Sync()
    local reclaim = self.reclaim
    self.reclaim = nil
    local target = self:Target()
    busy = true
    local ok, err = pcall(function()
        for _, b in ipairs(self.list()) do
            if not target then
                if self.held[b] then self:Release(b) end
            else
                self:Hook(b)
                local p = b:GetParent()
                local borrower = ButtonBar.Borrower(p)
                if borrower and not (reclaim and not borrower:IsVisible()) then
                    -- Lent: the game's vehicle or pet battle bar shows it.
                    self.held[b] = self.held[b] or { parent = nil, points = {} }
                    self.lent[b] = true
                else
                    self.lent[b] = nil
                    if not self.held[b] then
                        self.held[b] = { parent = p, points = readPoints(b) }
                    end
                    if p ~= target then b:SetParent(target) end
                end
            end
        end
        self:Layout()
    end)
    busy = false
    if not ok then error(err, 0) end
    self.frame:SetShown(self.mode == "fettle" and not self.petBattle)
    self:Fade()
end

-- The grid: perRow buttons to a row (1 makes a column), each column as
-- wide as its widest button and each row as tall as its tallest, spacing
-- between. Only buttons the game shows take a place.
function ButtonBar:Layout()
    local s = self.settings
    if self.mode ~= "fettle" or not s then return end
    local shown, colW, rowH = self.shown, self.colW, self.rowH
    for i = #shown, 1, -1 do shown[i] = nil end
    for _, b in ipairs(self.list()) do
        if self:Holds(b) and b:GetParent() == self.inner and b:IsShown() then shown[#shown + 1] = b end
    end
    local n = #shown
    local perRow = math.max(1, math.min(math.floor(tonumber(s.perRow) or n), math.max(n, 1)))
    local spacing = math.max(0, tonumber(s.spacing) or 0)
    for i = #colW, 1, -1 do colW[i] = nil end
    for i = #rowH, 1, -1 do rowH[i] = nil end
    for i, b in ipairs(shown) do
        local c, r = (i - 1) % perRow + 1, math.floor((i - 1) / perRow) + 1
        colW[c] = math.max(colW[c] or 0, b:GetWidth() or 0)
        rowH[r] = math.max(rowH[r] or 0, b:GetHeight() or 0)
    end
    local y = 0
    for r = 1, #rowH do
        local x = 0
        for c = 1, #colW do
            local b = shown[(r - 1) * perRow + c]
            if b then
                b:ClearAllPoints()
                b:SetPoint("CENTER", self.inner, "TOPLEFT", x + colW[c] / 2, -(y + rowH[r] / 2))
            end
            x = x + colW[c] + spacing
        end
        y = y + rowH[r] + spacing
    end
    local w, h = 0, 0
    for c = 1, #colW do w = w + colW[c] end
    for r = 1, #rowH do h = h + rowH[r] end
    w = math.max(20, w + spacing * math.max(0, #colW - 1))
    h = math.max(20, h + spacing * math.max(0, #rowH - 1))
    local scale = math.max(0.5, math.min(2, (tonumber(s.scale) or 100) / 100))
    self.inner:SetScale(scale)
    self.inner:SetSize(w, h)
    self.frame:SetSize(w * scale, h * scale)
end

---------------------------------------------------------------------------
-- The choice, the fade
---------------------------------------------------------------------------

-- s: the bar's settings ({ enabled, hideGame, perRow, scale, spacing, fade }).
function ButtonBar:Apply(s)
    self.settings = s
    if s.enabled then
        self.mode = "fettle"
    else
        self.mode = s.hideGame and "none" or "game"
    end
    local e = self.events
    e:UnregisterAllEvents()
    if self.mode ~= "game" then
        pcall(e.RegisterEvent, e, PET_BATTLE_START)
        pcall(e.RegisterEvent, e, PET_BATTLE_END)
        self.petBattle = inPetBattle()
    end
    self:Request()
end

function ButtonBar:SetHovered(on)
    self.hovered = on
    self:Fade()
end

-- Fettle's frame, not the buttons, fades (SetAlpha is never protected).
function ButtonBar:Fade()
    local s = self.settings
    self.frame:SetAlpha((s and s.fade and not self.hovered) and FADED or 1)
end

-- How many of the game's buttons Fettle's bar holds now (not lent).
function ButtonBar:Count()
    local n = 0
    for b in pairs(self.held) do
        if not self.lent[b] then n = n + 1 end
    end
    return n
end
