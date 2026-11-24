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
--   * Never a change of visibility from Fettle's code. On 12.x every micro
--     button's OnShow and OnHide runs MicroMenuContainer:Layout(), which
--     would then run as Fettle's (tainted) code and write the game's layout
--     fields. So Fettle's frame is shown before buttons move into it, the
--     "hidden" frame is a shown frame off the screen at zero alpha, and a
--     bar's frame is hidden only once it holds no buttons (the bag bar in a
--     pet battle is the one exception: bag buttons don't lay anything out).
--   * Hooks only record and ask for one pass (Soon), which runs on the
--     next frame; a pass asked for while one runs waits for its end, so
--     passes never nest.
--   * When the game moves a button (its own layout code), the hooks note
--     where it put it (for giving it back later) and the next pass puts it
--     back in Fettle's bar, after combat if need be.
--   * Lent, not fought over: the game's vehicle bar and pet battle frame
--     borrow the micro buttons (see MicroBags.lua for how each client does
--     it). While a borrowing frame has them they stay there; Fettle takes
--     them back once the game puts them home or that frame has gone.
--   * Picking the game's puts each button back under the parent the game
--     last gave it, at the anchors the game last gave it, with no reload.
--   * opts.box: the game's own bar for these buttons, held (Hide.lua, the
--     core's hider) while the choice isn't the game's and opts.boxWhen()
--     is true (the bag bar: BagsBar, only while Edit Mode is open), so its
--     empty Edit Mode box goes. Held only after the buttons have left it
--     and given back before they return to it, so holding it changes no
--     button's visibility.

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
-- Bars that asked for a pass while one was running: run after it.
local waiting = {}

local hidden
-- Where the buttons go when the choice is "hidden": a frame that is shown
-- (so moving a button there fires no OnHide) but off the screen at zero
-- alpha, taking no mouse.
function ButtonBar.Hidden()
    if not hidden then
        hidden = CreateFrame("Frame", "FettleDataBars_Hidden", UIParent)
        hidden:SetSize(1, 1)
        hidden:SetAlpha(0)
        hidden:EnableMouse(false)
        hidden:SetPoint("TOPRIGHT", UIParent, "TOPLEFT", -10000, 10000)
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
-- home(): the game's usual parent for them (used only to give back a
-- button Fettle first met lent to a vehicle or pet battle bar).
-- opts.petBattle: "empty" hides the bar in a pet battle only while it
-- holds no buttons (the micro menu: never leave the player without one);
-- otherwise it hides in every pet battle.
-- opts.art(away): the same for art that isn't on a box (the micro menu's).
-- opts.boxArt(box, away): the box's own art drawn (away false) or not
-- (true: the buttons are in Fettle's bar or hidden), on every pass.
-- opts.box(): the game's frame that shows these buttons (see the header),
-- or nil. opts.boxWhen(): true while it should be held (when the choice
-- isn't the game's); always, if not given.
function ns.NewButtonBar(key, list, home, opts)
    local f = CreateFrame("Frame", "FettleDataBars_" .. key, UIParent)
    f:SetSize(40, 40)
    f:Hide()
    -- The buttons sit in an inner frame that takes the size setting as its
    -- scale, so the outer frame keeps the scale Edit Mode gives it.
    local inner = CreateFrame("Frame", nil, f)
    inner:SetPoint("TOPLEFT", f, "TOPLEFT", 0, 0)
    inner:SetSize(40, 40)
    local self = setmetatable({
        key = key, frame = f, inner = inner, list = list, home = home, opts = opts or {},
        mode = "game", hovered = false,
        held = {},   -- [button] = { parent = the game's parent, points = the game's anchors }
        lent = {},   -- [button] = true while the game's vehicle or pet battle bar has it
        hooked = {}, -- [button] = true once its hooks are in
        colW = {}, rowH = {}, shown = {},
        passes = 0,  -- passes run (for tests)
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

-- Bring the world in line with the choice: now, or once combat ends (one
-- queued pass per bar). Asked while a pass runs: after that pass.
local function drain()
    for _ = 1, 3 do
        local bar = next(waiting)
        if not bar then return end
        waiting[bar] = nil
        bar:Request()
    end
end

function ButtonBar:Request()
    if busy then
        waiting[self] = true
        return
    end
    host:RunOutOfCombat(function()
        self:Sync()
        -- Passes asked for while this one ran, one after the other.
        if not busy then drain() end
    end, "buttons." .. self.key)
end

-- From the hooks: one pass on the next frame, however many calls the game
-- made meanwhile.
function ButtonBar:Soon()
    if self.soon then return end
    self.soon = true
    C_Timer.After(0, function()
        self.soon = false
        self:Request()
    end)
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
function ButtonBar.AddPoint(points, ...)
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
        if parent == nil then
            -- The game took it out of every bar (a game rule): not ours,
            -- and not to be given back anywhere.
            self.held[b], self.lent[b] = nil, nil
            self:Soon()
            return
        end
        if ButtonBar.Borrower(parent) then
            -- The game's vehicle or pet battle bar takes it for a while.
            self.lent[b] = true
            return
        end
        self.lent[b] = nil
        if parent ~= self:Target() then
            rec.parent = parent -- where the game keeps it, for giving it back
            self:Soon()
        end
    end)
    hooksecurefunc(b, "ClearAllPoints", function()
        if busy or not self:Holds(b) then return end
        self.held[b].points = {}
        self:Soon()
    end)
    hooksecurefunc(b, "SetPoint", function(_, ...)
        if busy or not self:Holds(b) then return end
        ButtonBar.AddPoint(self.held[b].points, ...)
        self:Soon()
    end)
    -- The game shows and hides some buttons (the shop, a bag slot when the
    -- bag bar is folded): the grid closes up.
    local function changed()
        if busy or not self:Holds(b) then return end
        self:Soon()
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

-- The borrowing frames (vehicle bar, pet battle frame) hiding give the
-- buttons back. (No hooks on the game's layout functions themselves: the
-- per-button hooks and MicroMenu's SetParent hook see every move they
-- make, and a function hook runs after the layout, too late to lend.)
function ButtonBar:HookBorrowers()
    for _, name in ipairs(BORROWERS) do
        local b = _G[name]
        if type(b) == "table" and type(b.HookScript) == "function" then
            b:HookScript("OnHide", function() self:Reclaim() end)
        end
    end
end

-- Lend every button Fettle holds to the game's menu frame (12.x: the
-- game moves its whole MicroMenu into the vehicle bar or pet battle frame
-- and lays it out right after; buttons back in it are laid out with it).
-- Out of combat only: in combat they stay in Fettle's bar, so the player
-- still has them. Returns true when it lent them.
function ButtonBar:Lend(menu)
    if self.mode == "game" or InCombatLockdown() then return false end
    local was = busy
    busy = true
    local ok, err = pcall(function()
        for _, b in ipairs(self.list()) do
            if self:Holds(b) then
                b:SetParent(menu)
                -- No anchors: the game's layout skips a menu whose buttons
                -- haven't changed unless one has none, and Fettle's grid
                -- anchors would otherwise stay.
                b:ClearAllPoints()
                self.lent[b] = true
            end
        end
    end)
    busy = was
    if not ok then error(err, 0) end
    -- The game shows them in its menu now: its art with them, at once.
    if self.opts.art then self.opts.art(false) end
    self:Soon()
    return true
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

-- Should Fettle's frame show now?
function ButtonBar:ShouldShow()
    if self.mode ~= "fettle" then return false end
    if self.petBattle then
        if self.opts.petBattle == "empty" then return self:Count() > 0 end
        return false
    end
    return true
end

function ButtonBar:Sync()
    local reclaim = self.reclaim
    self.reclaim = nil
    self.passes = self.passes + 1
    local target = self:Target()
    local was = busy
    busy = true
    local box = self.opts.box and self.opts.box()
    local holdBox = box and target and (not self.opts.boxWhen or self.opts.boxWhen()) and true or false
    local ok, err = pcall(function()
        -- Shown before any button moves in, so the move changes no
        -- button's visibility (no OnShow or OnHide run from here).
        if self.mode == "fettle" then self.frame:Show() end
        -- Not held now (the game's, or Edit Mode closed): its own bar back
        -- first, so buttons given back return to a shown frame.
        if box and not holdBox then ns.Hide.Release(box) end
        for _, b in ipairs(self.list()) do
            if not target then
                if self.held[b] then self:Release(b) end
            else
                local p = b:GetParent()
                local borrower = ButtonBar.Borrower(p)
                if borrower and not (reclaim and not borrower:IsVisible()) then
                    -- Lent: the game's vehicle or pet battle bar shows it.
                    self:Hook(b)
                    self.held[b] = self.held[b] or { parent = nil, points = {} }
                    self.lent[b] = true
                elseif p ~= nil or self.held[b] then
                    -- (A button with no parent is one the game never put
                    -- in its bar: it is never taken.)
                    self:Hook(b)
                    self.lent[b] = nil
                    if not self.held[b] then
                        self.held[b] = { parent = p, points = readPoints(b) }
                    end
                    if p ~= target then b:SetParent(target) end
                end
            end
        end
        -- Fettle's or hidden: the game's bar, empty now, goes.
        if holdBox then ns.Hide.Hold(box) end
        -- Its own art (border, dividers) shows only with its buttons in it
        -- (or lent to the game's vehicle or pet battle bar).
        local away = target ~= nil and next(self.lent) == nil
        if box and self.opts.boxArt then self.opts.boxArt(box, away) end
        if self.opts.art then self.opts.art(away) end
        self:Layout()
    end)
    if self.frame:IsShown() ~= self:ShouldShow() then self.frame:SetShown(self:ShouldShow()) end
    busy = was
    self:Fade()
    if not ok then error(err, 0) end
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
    local scale = ButtonBar.Scale(s.scale)
    self.inner:SetScale(scale)
    self.inner:SetSize(w, h)
    self.frame:SetSize(w * scale, h * scale)
end

-- The size setting (percent) as a scale, kept between 0.5 and 2.
function ButtonBar.Scale(percent)
    return math.max(0.5, math.min(2, (tonumber(percent) or 100) / 100))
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
