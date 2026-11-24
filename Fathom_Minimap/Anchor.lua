-- Fathom_Minimap: holding a game frame where Fathom puts it (the Minimap
-- in Fathom's frame, the addon menu by the drawer) without writing fields
-- on it or reparenting it. Fathom notes the frame's own anchors, anchors it
-- itself, and puts the noted anchors back when it lets go. While Fathom
-- holds it, secure hooks note where the game moves it (so letting go puts
-- it where the game wants it now) and anchor it again after combat.

local _, ns = ...

local Anchor = {}
ns.Anchor = Anchor

local holds = {} -- [frame] = { points, place, taken, busy, key }

local function points(f)
    local out = {}
    for i = 1, (f:GetNumPoints() or 0) do
        out[i] = { f:GetPoint(i) }
    end
    return out
end

local function run(h)
    h.busy = true
    local ok, err = pcall(h.place, h.frame)
    h.busy = false
    if not ok then geterrorhandler()(err) end
end

local function hook(h)
    local f = h.frame
    hooksecurefunc(f, "ClearAllPoints", function()
        if h.taken and not h.busy then
            h.points = {}
            ns.host:RunOutOfCombat(function()
                if h.taken then run(h) end
            end, h.key .. ".again")
        end
    end)
    hooksecurefunc(f, "SetPoint", function(_, ...)
        if h.taken and not h.busy then
            -- A frame has one anchor per point: the same point again
            -- replaces it, so the list never grows past the nine points.
            local p = { ... }
            local at = #h.points + 1
            for i, q in ipairs(h.points) do
                if q[1] == p[1] then at = i break end
            end
            if at <= 9 then h.points[at] = p end
            ns.host:RunOutOfCombat(function()
                if h.taken then run(h) end
            end, h.key .. ".again")
        end
    end)
end

-- Anchor frame with place(frame), now or after combat; key names the
-- combat queue entry. Taking and giving share one entry, so the last asked
-- wins; anchoring again (".again") runs after it and only while held.
function Anchor.Take(f, key, place)
    local h = holds[f]
    if not h then
        h = { frame = f, key = "anchor." .. key, points = {} }
        holds[f] = h
        hook(h)
    end
    h.place = place
    ns.host:RunOutOfCombat(function()
        if not h.taken then
            h.points = points(f)
            h.taken = true
        end
        run(h)
    end, h.key)
end

-- Put the frame back where the game had it (or last moved it).
function Anchor.Give(f)
    local h = holds[f]
    if not h then return end
    ns.host:RunOutOfCombat(function()
        if not h.taken then return end
        h.taken = false
        h.busy = true
        f:ClearAllPoints()
        for _, p in ipairs(h.points) do f:SetPoint(unpack(p)) end
        h.busy = false
    end, h.key)
end

-- Anchor a held frame again (its place depends on settings).
function Anchor.Refresh(f)
    local h = holds[f]
    if h and h.taken then
        ns.host:RunOutOfCombat(function()
            if h.taken then run(h) end
        end, h.key .. ".again")
    end
end

function Anchor.IsTaken(f)
    local h = holds[f]
    return h ~= nil and h.taken == true
end
