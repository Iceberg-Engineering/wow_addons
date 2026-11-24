-- Fathom_Minimap: hiding the game's minimap pieces (DESIGN.md, "Hiding the
-- Blizzard frames Fathom replaces"), through the core's hider
-- (Fathom.HideGame, Hold). Out of combat only. A piece is moved under a
-- hidden frame of Fathom's, so it and everything on it stop showing; it
-- keeps its events, so putting it back (its old parent) needs no /reload.
-- If the game moves a hidden piece somewhere else (SetParent), the core's
-- guard notes the new parent and hides it again after combat. A piece
-- whose own code calls methods on its parent (the mail icon: its
-- UPDATE_PENDING_MAIL handler runs self:GetParent():Layout()) is never
-- moved: the core's Veil hides it in place (alpha 0, no mouse), so the
-- game's code still finds its own parent. No fields are written on the
-- game's frames and no functions replaced.

local _, ns = ...

local Hide = {}
ns.Hide = Hide

-- The core's hider (Fathom/Hide.lua): Hold, with the SetParent guard.
local hider = Fathom.HideGame.New(ns.host)
function Hide.Parent() return hider:Parent() end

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
                if not hide then
                    hider:Release(f)
                elseif p.veil then
                    hider:Veil(f)
                else
                    hider:Hold(f)
                end
            end
        end
    end, "hide")
end

-- True while Fathom hides this game frame.
function Hide.IsHidden(f)
    return hider:IsHeld(f)
end
