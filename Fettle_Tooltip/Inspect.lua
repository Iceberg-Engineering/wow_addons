-- Fettle_Tooltip: other players' item level and specialization. The game
-- only tells addons these after an inspect (NotifyInspect, then
-- INSPECT_READY), which the server throttles. So Fettle asks:
--   * only out of combat (combat empties the queue),
--   * never while the game's inspect window is open (it shares the one
--     inspect the game keeps; Fettle doesn't clear it then either),
--   * at most one at a time, waiting WAIT seconds for an answer,
--   * GAP seconds after the last inspect, Fettle's or anyone's (a secure
--     hook on NotifyInspect notes every one),
--   * for at most MAX_QUEUE players waiting (the oldest goes first), each
--     checked again before asking: still the same player, still in range,
-- and remembers each answer per GUID for TTL seconds. Timers run only
-- while something waits; nothing polls.

local _, ns = ...
local readable = ns.readable

local Inspect = {}
ns.Inspect = Inspect

Inspect.TTL = 300
Inspect.GAP = 1.5
Inspect.WAIT = 4
Inspect.MAX_QUEUE = 4
Inspect.MAX_CACHE = 200

local cache, cached = {}, 0 -- [guid] = { at, level, spec }
local queue = {}            -- { guid, unit } waiting, oldest first
local inFlight              -- { guid, unit, timer } asked and not answered
local lastNotify = -math.huge
local pumpTimer

-- A fresh answer for this GUID, or nil.
function Inspect.Get(guid)
    if not readable(guid) then return nil end
    local e = cache[guid]
    if e and GetTime() - e.at < Inspect.TTL then return e end
    return nil
end

local function inspectWindowOpen()
    local f = _G.InspectFrame
    return f ~= nil and f.IsShown ~= nil and f:IsShown() and true or false
end

local function blocked()
    return InCombatLockdown() or inspectWindowOpen()
end
Inspect.Blocked = blocked

function Inspect.Busy()
    return inFlight ~= nil
end

function Inspect.Waiting()
    return #queue
end

local function remember(guid, level, spec)
    if cached >= Inspect.MAX_CACHE then
        local now = GetTime()
        for g, e in pairs(cache) do
            if now - e.at >= Inspect.TTL then cache[g] = nil; cached = cached - 1 end
        end
        if cached >= Inspect.MAX_CACHE then wipe(cache); cached = 0 end
    end
    if not cache[guid] then cached = cached + 1 end
    cache[guid] = { at = GetTime(), level = level, spec = spec }
end
Inspect.Remember = remember

-- The average item level of an inspected unit: the game's own number when
-- the client has it, else worked out from the gear (a two-hander counts
-- twice with no off hand, as the game counts it).
local SLOTS = { 1, 2, 3, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17 }
local function itemLevel(unit)
    local api = _G.C_PaperDollInfo and _G.C_PaperDollInfo.GetInspectItemLevel
    if api then
        local ok, level = pcall(api, unit)
        if ok and readable(level) and type(level) == "number" and level > 0 then return math.floor(level + 0.5) end -- secret-ok (checked)
        return nil
    end
    if not (_G.GetInventoryItemLink and C_Item and C_Item.GetDetailedItemLevelInfo) then return nil end
    local total, found = 0, 0
    for _, slot in ipairs(SLOTS) do
        local link = GetInventoryItemLink(unit, slot)
        if readable(link) then
            local level = C_Item.GetDetailedItemLevelInfo(link)
            if not (readable(level) and type(level) == "number") then return nil end -- not in the item cache yet
            total, found = total + level, found + 1
            if slot == 16 then
                local _, _, _, equipLoc = C_Item.GetItemInfoInstant(link)
                if equipLoc == "INVTYPE_2HWEAPON" then total = total + level end
            end
        end
    end
    if found == 0 then return nil end
    return math.floor(total / 16 + 0.5)
end
Inspect.ItemLevel = itemLevel

local function specName(unit)
    if not (_G.GetInspectSpecialization and _G.GetSpecializationInfoByID) then return nil end
    local id = GetInspectSpecialization(unit)
    if not (readable(id) and type(id) == "number" and id > 0) then return nil end -- secret-ok (checked)
    local _, name = GetSpecializationInfoByID(id)
    if readable(name) and name ~= "" then return name end -- secret-ok (checked)
    return nil
end

local pump

local function schedule(delay)
    if pumpTimer then return end
    pumpTimer = C_Timer.NewTimer(delay, function()
        pumpTimer = nil
        pump()
    end)
end

local function finish()
    if inFlight and inFlight.timer then inFlight.timer:Cancel() end
    inFlight = nil
end

-- Ask for the next player in the queue when the rules allow.
function pump()
    if inFlight or pumpTimer or #queue == 0 then return end
    if blocked() then wipe(queue) return end
    local wait = lastNotify + Inspect.GAP - GetTime()
    if wait > 0 then return schedule(wait) end
    while #queue > 0 do
        local q = table.remove(queue, 1)
        local seen = UnitGUID(q.unit)
        local can = CanInspect and CanInspect(q.unit)
        if readable(seen) and seen == q.guid and readable(can) and can then -- secret-ok (checked)
            local asked = { guid = q.guid, unit = q.unit }
            inFlight = asked
            asked.timer = C_Timer.NewTimer(Inspect.WAIT, function()
                if inFlight == asked then
                    inFlight = nil
                    pump()
                end
            end)
            NotifyInspect(q.unit)
            return
        end
    end
end
Inspect.Pump = pump

-- Queue a player (by GUID, and a unit token that shows them now).
function Inspect.Request(guid, unit)
    if not (readable(guid) and readable(unit)) or blocked() then return false end
    if inFlight and inFlight.guid == guid then return true end
    for _, q in ipairs(queue) do
        if q.guid == guid then
            q.unit = unit
            return true
        end
    end
    if #queue >= Inspect.MAX_QUEUE then table.remove(queue, 1) end
    queue[#queue + 1] = { guid = guid, unit = unit }
    pump()
    return true
end

-- The answer: read it if it is the one Fettle asked for, while the unit
-- still is that player.
local function ready(guid)
    if not (inFlight and readable(guid) and guid == inFlight.guid) then return end -- secret-ok (checked)
    local unit = inFlight.unit
    finish()
    local current = UnitGUID(unit)
    if readable(current) and current == guid then -- secret-ok (checked)
        local level, spec = itemLevel(unit), specName(unit)
        if level or spec then
            remember(guid, level, spec)
            if ns.OnInspected then ns.OnInspected(guid, unit) end
        end
    end
    -- Done with it, unless the game's inspect window is using it.
    if _G.ClearInspectPlayer and not inspectWindowOpen() then ClearInspectPlayer() end
    pump()
end
Inspect.Ready = ready

local events = CreateFrame("Frame")
events:RegisterEvent("INSPECT_READY")
events:RegisterEvent("PLAYER_REGEN_DISABLED")
events:SetScript("OnEvent", function(_, event, guid)
    if event == "INSPECT_READY" then
        ready(guid)
    elseif event == "PLAYER_REGEN_DISABLED" then
        wipe(queue)
        if pumpTimer then pumpTimer:Cancel(); pumpTimer = nil end
    end
end)

-- Every inspect counts towards the gap, whoever asked.
if type(_G.NotifyInspect) == "function" then
    hooksecurefunc("NotifyInspect", function() lastNotify = GetTime() end)
end
