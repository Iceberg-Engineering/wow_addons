-- Fettle core: the combat queue. Anything that touches secure frames
-- (creating, showing, anchoring) waits until combat ends.
--
--   ns.combat.Run(fn, key)   run now, or after combat; a repeated key
--                            replaces the earlier queued call

local _, ns = ...

local combat = {}
ns.combat = combat

local queue = {}  -- ordered { fn, key }
local byKey = {}  -- [key] = entry

function combat.Run(fn, key)
    if not InCombatLockdown() then
        fn()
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
    return #queue
end

ns.On("PLAYER_REGEN_ENABLED", function()
    local handler = geterrorhandler()
    local i = 1
    -- Entries queued while flushing (they run out of combat) run in this pass.
    while i <= #queue do
        if InCombatLockdown() then break end
        local entry = queue[i]
        local ok, err = pcall(entry.fn)
        if not ok then handler(err) end
        i = i + 1
    end
    for _ = 1, i - 1 do
        local entry = table.remove(queue, 1)
        if entry.key then byKey[entry.key] = nil end
    end
end)
