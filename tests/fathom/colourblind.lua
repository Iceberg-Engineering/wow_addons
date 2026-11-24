-- R4.4: Fathom follows the game's colour-blind mode (the CVar
-- colorblindMode, or ENABLE_COLORBLIND_MODE on clients without it), read
-- once and again only when CVAR_UPDATE names it.
local T = dofile("tests/lib/wow.lua")

local F = T.loadAddon("Fathom")
T.login()
local CB = F.ColourBlind
local fired = {}
F.bus.On("COLOURBLIND_CHANGED", function(_, on) fired[#fired + 1] = on end)

T.eq(CB.On(), false, "off while the CVar is unset")

-- Count the reads: one, kept until the CVar changes.
local reads = 0
local get = C_CVar.GetCVar
C_CVar.GetCVar = function(k) reads = reads + 1 return get(k) end
SetCVar("colorblindMode", 1)
T.eq(CB.On(), true, "on once the game's setting is")
T.eq(fired[#fired], true, "COLOURBLIND_CHANGED (true)")
local after = reads
for _ = 1, 5 do CB.On() end
T.eq(reads, after, "kept: no read per use")
SetCVar("nameplateShowAll", 1)
T.eq(reads, after, "another CVar's change reads nothing")
SetCVar("colorblindMode", "0")
T.eq(CB.On(), false, "off again")
T.eq(fired[#fired], false, "COLOURBLIND_CHANGED (false)")
local n = #fired
CB.Refresh()
T.eq(#fired, n, "no event when nothing changed")
C_CVar.GetCVar = get

-- A secret or failing read counts as off.
C_CVar.GetCVar = function() error("no") end
CB.Refresh()
T.eq(CB.On(), false, "an error reads as off")
C_CVar.GetCVar = get

-- The game's word for a standing or reaction, else the English one.
T.eq(CB.StandingWord(2), "Hostile", "2: Hostile")
_G.FACTION_STANDING_LABEL2 = "Feindselig"
T.eq(CB.StandingWord(2), "Feindselig", "the game's own word")
_G.FACTION_STANDING_LABEL2 = nil
T.eq(CB.StandingWord(9) .. CB.StandingWord(nil) .. CB.StandingWord(T.Secret.new(2)), "", "nothing for anything else")

-- Dispel types (R3.7, R3UX-12): a letter as well as the colour while the
-- mode is on, as the game's AuraUtil.SetAuraSymbol does; none while off.
T.eq(CB.On(), false, "(off)")
T.eq(CB.DispelSymbol("Poison"), "", "off: no letter, the colour alone as the game shows it")
local r, g, b = CB.DispelColour("Poison")
T.check(r == 0 and g == 0.6 and b == 0, "poison's colour either way")
SetCVar("colorblindMode", 1)
local letters = {}
for _, kind in ipairs(CB.DISPEL_ORDER) do letters[#letters + 1] = CB.DispelSymbol(kind) end
T.eq(table.concat(letters, ","), "M,C,D,P,B", "on: each type's letter")
_G.DEBUFF_SYMBOL_DISEASE = "K"
T.eq(CB.DispelSymbol("Disease"), "K", "the game's own symbol where it has one")
_G.DEBUFF_SYMBOL_DISEASE = nil
-- The client refuses a secret as a table key: the mock's tables don't, so
-- this one raises on it.
setmetatable(CB.DISPEL, { __index = function(_, k)
    if T.Secret.is(k) then error("secret used as a key") end
end })
local okSymbol, symbol = pcall(CB.DispelSymbol, T.Secret.new("Magic"))
T.check(okSymbol and symbol == "", "a secret name: no letter, and never used as a key")
local okColour, colour = pcall(CB.DispelColour, T.Secret.new("Magic"))
T.check(okColour and colour == nil, "no colour looked up for a secret name")
setmetatable(CB.DISPEL, nil)
T.eq(CB.DispelSymbol("None") .. CB.DispelSymbol(nil), "", "nothing for no type or nil")
SetCVar("colorblindMode", "0")
T.eq(CB.DispelSymbol("Magic"), "", "off again: no letter")

-- Older clients: no C_CVar and no such CVar, only the global the game set.
T.reset()
local F2 = T.loadAddon("Fathom")
_G.C_CVar = nil
_G.ENABLE_COLORBLIND_MODE = "1"
T.login()
T.eq(F2.ColourBlind.On(), true, "ENABLE_COLORBLIND_MODE where the CVar doesn't exist")
_G.ENABLE_COLORBLIND_MODE = "0"
T.fire("CVAR_UPDATE", "USE_COLORBLIND_MODE", "0")
T.eq(F2.ColourBlind.On(), false, "the older clients' name for the change")
_G.ENABLE_COLORBLIND_MODE = nil

T.done("colourblind")
