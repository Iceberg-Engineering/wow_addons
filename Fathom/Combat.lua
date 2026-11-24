-- Fathom core: the combat queue. Anything that touches secure frames
-- (creating, showing, anchoring) waits until combat ends.
--
--   ns.combat.Run(fn, key)   run now, or after combat. A repeated key
--                            replaces the earlier queued call and keeps its
--                            place in the queue; running a key out of combat
--                            drops any call still queued under it.
--
-- Calls run protected (errors go to the error handler), now or later.

local _, ns = ...

local combat = {}
ns.combat = combat

local queue = {}  -- ordered { fn, key }
local byKey = {}  -- [key] = entry

function combat.Run(fn, key)
    if not InCombatLockdown() then
        if key and byKey[key] then
            byKey[key].fn = nil -- the flush skips it
            byKey[key] = nil
        end
        ns.bus.Call(fn)
        return true
    end
    if key and byKey[key] then
        byKey[key].fn = fn
        return false
    end
    local entry = { fn = fn, key = key }
    queue[#queue + 1] = entry
    if key then byKey[key] = entry end
    return false
end

function combat.Pending()
    local n = 0
    for _, entry in ipairs(queue) do
        if entry.fn then n = n + 1 end
    end
    return n
end

ns.On("PLAYER_REGEN_ENABLED", function()
    local i = 1
    -- Entries queued while flushing (they run out of combat) run in this pass.
    while i <= #queue do
        if InCombatLockdown() then break end
        local entry = queue[i]
        if entry.key and byKey[entry.key] == entry then byKey[entry.key] = nil end
        local fn = entry.fn
        entry.fn = nil
        if fn then ns.bus.Call(fn) end
        i = i + 1
    end
    local rest = {}
    for j = i, #queue do rest[#rest + 1] = queue[j] end
    queue = rest
end)
