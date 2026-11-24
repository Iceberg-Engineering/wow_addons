-- Fettle_Minimap: hiding the game's minimap pieces (DESIGN.md, "Hiding the
-- Blizzard frames Fettle replaces"). Out of combat only. A piece is moved
-- under a hidden frame of Fettle's, so it and everything on it stop
-- showing; it keeps its events, so putting it back (its old parent) needs
-- no /reload. If the game moves a hidden piece somewhere else (SetParent),
-- a secure hook notes the new parent and hides it again after combat. No
-- fields are written on the game's frames and no functions replaced.

local _, ns = ...

local Hide = {}
ns.Hide = Hide

local hidden
local held = {}   -- [frame] = the parent it had (to put it back)
local hooked = {} -- [frame] = true once its SetParent hook is in

local function hiddenParent()
    if not hidden then
        hidden = CreateFrame("Frame", nil, UIParent)
        hidden:Hide()
    end
    return hidden
end
Hide.Parent = hiddenParent

local function hold(f)
    if held[f] then return end
    held[f] = f:GetParent() or UIParent
    if not hooked[f] then
        hooked[f] = true
        hooksecurefunc(f, "SetParent", function(_, parent)
            if held[f] and parent ~= hidden then
                held[f] = parent -- where the game wants it, for when it comes back
                ns.host:RunOutOfCombat(function()
                    if held[f] then f:SetParent(hiddenParent()) end
                end, "rehide." .. tostring(f))
            end
        end)
    end
    f:SetParent(hiddenParent())
end

local function release(f)
    local parent = held[f]
    if not parent then return end
    held[f] = nil
    f:SetParent(parent)
end

-- The game's frames for one piece, each once (two names can be one frame).
function Hide.Frames(key)
    local out, seen = {}, {}
    local p = ns.PIECE[key]
    for _, path in ipairs(p and p.game or {}) do
        local f = ns.Resolve(path)
        if f and not seen[f] and f ~= Minimap then
            seen[f] = true
            out[#out + 1] = f
        end
    end
    return out
end

-- pieces: [key] = true to hide that piece of the game's, false to show it.
function Hide.Apply(pieces)
    ns.host:RunOutOfCombat(function()
        for _, p in ipairs(ns.PIECES) do
            local hide = pieces[p.key] == true
            for _, f in ipairs(Hide.Frames(p.key)) do
                if hide then hold(f) else release(f) end
            end
        end
    end, "hide")
end

-- True while Fettle hides this game frame.
function Hide.IsHidden(f)
    return held[f] ~= nil
end
