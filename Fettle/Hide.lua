-- Fettle core: one way to hide a game frame (roadmap R2.10; DESIGN.md,
-- "Hiding the Blizzard frames Fettle replaces"). Every module that hides a
-- game frame does it through here, so the rules live in one place:
--
-- * Out of combat only. Each call runs now, or is queued through the
--   module's host:RunOutOfCombat (the core's combat queue) and runs when
--   combat ends. A later call for the same frame replaces a queued one.
-- * Reparenting, never Hide alone: a held frame is moved under a hidden
--   frame of the module's, so nothing the game shows on it is seen.
-- * The SetParent guard. Each held frame gets one secure post-hook on its
--   SetParent (set once per frame, whatever happens to it later). When the
--   game moves a held frame somewhere else (Edit Mode, a managed frame's
--   OnShow), the hook notes the parent the game wanted and puts the frame
--   back under the hidden frame, after combat if need be. A frame already
--   held is never held twice (no second hook, its first parent kept).
-- * Released frames go back to the parent they had (or the one the game
--   gave them while held), with no /reload.
--
-- No fields are written on the game's frames and no functions replaced:
-- the only hooks are secure ones (SetParent for a held frame, SetAlpha for
-- a veiled one), and what Fettle knows about a frame is kept in tables of
-- its own, keyed by the frame. Nothing is ever added to the hidden frame
-- either: game code calling a function of an addon's would taint the rest
-- of its path.
--
-- Three ways to hide, chosen per frame by the module (DESIGN's table says
-- which each uses):
--   Hold    reparent only; the frame keeps its events, so Release brings it
--           back at once.
--   Kill    UnregisterAllEvents on the frame (and the bars it names), Hide,
--           then Hold. The game's frame no longer runs its handlers; it
--           comes back only after a /reload, so it is never released (the
--           module's settings say so: Fettle.Which's reload note).
--   Veil    for a frame that must stay with its parent: its own code calls
--           methods on GetParent() (the mail icon's OnEvent runs
--           self:GetParent():Layout()), which a plain hidden frame does
--           not have. Not moved: SetAlpha(0) and EnableMouse(false), with
--           a secure post-hook on SetAlpha that puts 0 back (after combat
--           if need be). Release gives back the alpha and mouse it had.
--
-- What to hold: the topmost game frame, never a child whose game code
-- reaches its parent (a status bar container calls
-- self:GetParent():CheckForLayoutChange(); the manager above it is held
-- instead, and the containers stay under it). DESIGN's table lists, per
-- frame, why its hold is safe.
--
--   local hider = Fettle.HideGame.New(host, { fill = true })
--     fill: the hidden frame covers UIParent (for a frame that sizes itself
--     from its parent: the quest tracker).
--   hider:Parent()              the hidden frame (made the first time)
--   hider:Hold(f)               hide f (reparent); again does nothing; a
--                               frame another hider holds is refused
--                               (an error through geterrorhandler)
--   hider:Release(f)            back under its parent; nothing if not held
--                               or killed
--   hider:Forget(f)             stop holding f but leave it where it is
--                               (the guard stops re-hiding it)
--   hider:Kill(f, children, keepParent)
--                               quiet f and f[child] for each key in
--                               children, Hide it, and Hold it unless
--                               keepParent (the frame must stay with its
--                               parent: only quieted and hidden); a
--                               frame another hider holds is refused
--                               as Hold refuses it, and left as it is
--   hider:Veil(f)               hide f in place (alpha 0, no mouse); again
--                               does nothing; Release brings it back
--   hider:IsHeld(f)             true while held (or veiled)
--   hider:IsVeiled(f)           true while veiled
--   hider:WasKilled(f)          true once killed this session
--   hider:AnyKilled()           true once any frame was killed this session
--   hider:Moved()               true once a frame was moved under the
--                               hidden frame this session
--   HideGame.Quiet(f, children, skip)
--                               UnregisterAllEvents on f and its named bars
--                               (not the one named skip)

local _, ns = ...

local HideGame = {}
ns.HideGame = HideGame

local Hider = {}
Hider.__index = Hider

-- [frame] = the hider holding it, core-wide. Two hiders holding one frame
-- would each put it back under their own hidden frame from their guard,
-- with no end, so a second hider is refused.
local owner = setmetatable({}, { __mode = "k" })

function HideGame.New(host, opts)
    assert(host and host.RunOutOfCombat, "Fettle.HideGame.New needs the module's host")
    return setmetatable({
        host = host,
        fill = opts and opts.fill or false,
        holding = {}, -- [frame] = true while held
        home = {},    -- [frame] = the parent to put it back under
        hooked = {},  -- [frame] = true once its SetParent guard is in
        killed = {},  -- [frame] = true once killed (this session)
        veiled = {},  -- [frame] = { alpha, mouse } it had, while veiled
        alphaHooked = {}, -- [frame] = true once its SetAlpha guard is in
        moved = false,
    }, Hider)
end

function Hider:Parent()
    local hidden = self.hidden
    if not hidden then
        hidden = CreateFrame("Frame", nil, UIParent)
        if self.fill then hidden:SetAllPoints(UIParent) end
        self.hidden = hidden
    end
    hidden:Hide()
    return hidden
end

-- Out of combat now, or queued under one key per frame (the last call for
-- a frame wins).
function Hider:run(f, fn)
    return self.host:RunOutOfCombat(fn, "hide." .. tostring(f))
end

-- Under the hidden frame, unless it is there already (no second move: a
-- visibility change would run the frame's OnHide again).
function Hider:tuck(f)
    local hidden = self:Parent()
    if f:GetParent() ~= hidden then
        self.moved = true
        f:SetParent(hidden)
    end
end

-- The game moved a held frame: where it wanted it is where Release puts it
-- back; it goes under the hidden frame again once out of combat. The key
-- is the frame itself, so two unnamed frames never replace each other.
local function onSetParent(self, f, parent)
    if not self.holding[f] or parent == self.hidden then return end
    self.home[f] = parent
    self.host:RunOutOfCombat(function()
        if self.holding[f] then self:tuck(f) end
    end, "rehide." .. tostring(f))
end

function Hider:guard(f)
    if self.hooked[f] then return end
    self.hooked[f] = true
    hooksecurefunc(f, "SetParent", function(_, parent)
        -- Runs right after the game's own SetParent: an error of ours must
        -- never reach the game's code.
        local ok, err = pcall(onSetParent, self, f, parent)
        if not ok then geterrorhandler()(err) end
    end)
end

-- True (after an error through geterrorhandler) when another hider holds f.
function Hider:taken(f)
    if not owner[f] or owner[f] == self then return false end
    geterrorhandler()("Fettle.HideGame: " .. tostring(f:GetName() or f)
        .. " is already held by another module's hider")
    return true
end

function Hider:hold(f)
    if self.holding[f] or self.veiled[f] or self:taken(f) then return end
    owner[f] = self
    -- The parent it has now, unless it is still under the hidden frame
    -- (held again after Forget): then the one noted before.
    local parent = f:GetParent()
    if parent ~= self.hidden then
        self.home[f] = parent or UIParent
    elseif not self.home[f] then
        self.home[f] = UIParent
    end
    self.holding[f] = true
    self:guard(f)
    self:tuck(f)
end

function Hider:Hold(f)
    if type(f) ~= "table" then return end
    return self:run(f, function() self:hold(f) end)
end

function Hider:Release(f)
    if type(f) ~= "table" then return end
    return self:run(f, function()
        if self.veiled[f] then return self:unveil(f) end
        -- A killed frame has lost its events: it only comes back after a
        -- /reload, so it is never put back.
        if not self.holding[f] or self.killed[f] then return end
        local parent = self.home[f] or UIParent
        self.holding[f], self.home[f] = nil, nil
        owner[f] = nil
        f:SetParent(parent)
    end)
end

---------------------------------------------------------------------------
-- Veil: hidden where it is
---------------------------------------------------------------------------

-- The game set the alpha of a veiled frame: 0 again, after combat if need
-- be (the frame is never protected, but every change Fettle makes to a
-- game frame keeps to the one queue).
local function onSetAlpha(self, f, alpha)
    local v = self.veiled[f]
    if not v or self.setting or alpha == 0 then return end
    v.alpha = alpha
    self.host:RunOutOfCombat(function()
        if self.veiled[f] then
            self.setting = true
            f:SetAlpha(0)
            self.setting = false
        end
    end, "reveil." .. tostring(f))
end

function Hider:veil(f)
    if self.veiled[f] or self.holding[f] or self:taken(f) then return end
    owner[f] = self
    self.veiled[f] = {
        alpha = f.GetAlpha and f:GetAlpha() or 1,
        mouse = f.IsMouseEnabled and f:IsMouseEnabled() and true or false,
    }
    if not self.alphaHooked[f] then
        self.alphaHooked[f] = true
        hooksecurefunc(f, "SetAlpha", function(_, alpha)
            local ok, err = pcall(onSetAlpha, self, f, alpha)
            if not ok then geterrorhandler()(err) end
        end)
    end
    self.setting = true
    f:SetAlpha(0)
    self.setting = false
    if f.EnableMouse then f:EnableMouse(false) end
end

function Hider:unveil(f)
    local v = self.veiled[f]
    self.veiled[f] = nil
    owner[f] = nil
    self.setting = true
    f:SetAlpha(v.alpha or 1)
    self.setting = false
    if f.EnableMouse then f:EnableMouse(v.mouse) end
end

function Hider:Veil(f)
    if type(f) ~= "table" then return end
    return self:run(f, function() self:veil(f) end)
end

-- Not run through the queue: nothing on the frame changes.
function Hider:Forget(f)
    if type(f) == "table" and self.holding[f] then
        self.holding[f] = nil
        owner[f] = nil
    end
end

function HideGame.Quiet(f, children, skip)
    f:UnregisterAllEvents()
    for _, key in ipairs(children or {}) do
        local c = f[key]
        if key ~= skip and type(c) == "table" and c.UnregisterAllEvents then c:UnregisterAllEvents() end
    end
end

function Hider:Kill(f, children, keepParent)
    if type(f) ~= "table" then return end
    return self:run(f, function()
        -- Another hider's frame is left alone: not quieted, not hidden.
        if self.killed[f] or self:taken(f) then return end
        HideGame.Quiet(f, children)
        f:Hide()
        if not keepParent then self:hold(f) end
        self.killed[f] = true
    end)
end

function Hider:IsHeld(f) return f ~= nil and (self.holding[f] == true or self.veiled[f] ~= nil) end
function Hider:IsVeiled(f) return f ~= nil and self.veiled[f] ~= nil end
function Hider:WasKilled(f) return f ~= nil and self.killed[f] == true end
function Hider:AnyKilled() return next(self.killed) ~= nil end
function Hider:Moved() return self.moved end
