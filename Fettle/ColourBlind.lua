-- Fettle core: the game's colour-blind mode (roadmap R4.4). Where Fettle
-- shows meaning only by colour (red, yellow, green), modules add a word or
-- a mark; some always, some only while this mode is on, as the game does.
--
-- The game keeps the choice in the CVar colorblindMode (live
-- Blizzard_SettingsDefinitions_Frame/Colorblind.lua: "Settings.
-- SetupCVarCheckbox(category, "colorblindMode", USE_COLORBLIND_MODE, ...)").
-- Its own code reads it through CVarCallbackRegistry, which caches a value
-- only for untainted callers; Fettle reads the CVar itself (C_CVar, or the
-- older GetCVarBool), so it never touches the game's cache. Older clients
-- kept the choice in the global ENABLE_COLORBLIND_MODE ("1" or "0"), which
-- is read only where the CVar doesn't exist.
--
-- Cost: one read, kept until CVAR_UPDATE names the CVar (a change in the
-- game's settings). Fires COLOURBLIND_CHANGED (on) on the bus when it
-- changes, so modules redraw then and never poll.
--
--   Fettle.ColourBlind.On()  true while the game's colour-blind mode is on
--   Fettle.ColourBlind.StandingWord(reaction)  the game's word for a
--       standing or reaction, 1 (Hated) to 8 (Exalted): "Hostile",
--       "Friendly"; "" for anything else
--   Fettle.ColourBlind.DispelColour(kind)  a dispel type's colour, r, g, b, a
--   Fettle.ColourBlind.DispelSymbol(kind)  its letter while the mode is on
--       ("M", "C", "D", "P", "B"), else ""

local _, ns = ...

local ColourBlind = {}
ns.ColourBlind = ColourBlind

local CVAR = "colorblindMode"
-- The names CVAR_UPDATE has given this setting: the CVar's, and the older
-- clients' name for the same choice.
local NAMES = { [CVAR] = true, USE_COLORBLIND_MODE = true }

local function readable(v)
    return v ~= nil and not (issecretvalue and issecretvalue(v)) -- secret-ok: checked first
end

local function read()
    local C = _G.C_CVar
    local get = C and C.GetCVar or _G.GetCVar
    if get then
        local ok, v = pcall(get, CVAR)
        if ok and readable(v) then
            return v ~= "0" and v ~= "" and v ~= false and v ~= 0
        end
    end
    -- Older clients: the global the game set from the setting.
    local old = _G.ENABLE_COLORBLIND_MODE
    return readable(old) and (old == "1" or old == true) or false
end

local known -- nil until read

-- The game's words (FACTION_STANDING_LABEL1 to 8), else English through L.
local STANDING_WORDS = { "Hated", "Hostile", "Unfriendly", "Neutral", "Friendly", "Honored", "Revered", "Exalted" }
function ColourBlind.StandingWord(reaction)
    if not (readable(reaction) and type(reaction) == "number") then return "" end
    local game = _G["FACTION_STANDING_LABEL" .. reaction]
    if type(game) == "string" and game ~= "" then return game end
    local word = STANDING_WORDS[reaction]
    return word and ns.L[word] or ""
end

-- Dispel types (R3.7, R3UX-12, ready for the dispel highlight of 3.4).
-- Poison green and disease brown look the same to a red-green
-- colour-blind eye, so, as the game does (AuraUtil.SetAuraSymbol, live:
-- while colorblindMode is on it shows DEBUFF_DISPLAY_INFO[type].
-- abbreviation, the DEBUFF_SYMBOL_* strings, and hides it otherwise),
-- a dispel mark carries the type's letter as well as its colour while the
-- game's colour-blind mode is on. The colours are the game's long-standing
-- dispel colours (DebuffTypeColor, as in the probe's curve; curse a
-- little lighter than the game's 0.6, 0, 1, which is 2.9:1 on Neutral's
-- raised panels), the same in every theme; tests/fettle/theme.lua checks
-- each at least 3:1 against every theme's bg, surface and surface2, as a
-- mark on a frame must be.
-- Keyed by the aura's dispelName.
ColourBlind.DISPEL = {
    Magic = { colour = { 0.2, 0.6, 1, 1 }, symbol = "DEBUFF_SYMBOL_MAGIC", letter = "M" },
    Curse = { colour = { 0.65, 0.25, 1, 1 }, symbol = "DEBUFF_SYMBOL_CURSE", letter = "C" },
    Disease = { colour = { 0.6, 0.4, 0, 1 }, symbol = "DEBUFF_SYMBOL_DISEASE", letter = "D" },
    Poison = { colour = { 0, 0.6, 0, 1 }, symbol = "DEBUFF_SYMBOL_POISON", letter = "P" },
    Bleed = { colour = { 1, 0, 0, 1 }, symbol = "DEBUFF_SYMBOL_BLEED", letter = "B" },
}
ColourBlind.DISPEL_ORDER = { "Magic", "Curse", "Disease", "Poison", "Bleed" }

-- The colour of a dispel type as r, g, b, a; nil for anything else (a
-- secret name included: the 3.4 code then colours through the game's
-- C_UnitAuras.GetAuraDispelTypeColor, which takes secrets).
function ColourBlind.DispelColour(kind)
    if not (readable(kind) and type(kind) == "string") then return nil end
    local d = ColourBlind.DISPEL[kind]
    if not d then return nil end
    local c = d.colour
    return c[1], c[2], c[3], c[4]
end

-- The letter to show with a dispel type's colour: the game's symbol (else
-- the English letter through L) while colour-blind mode is on, "" while it
-- is off, and "" for anything else, a secret name included (a secret is
-- never used as a key).
function ColourBlind.DispelSymbol(kind)
    if not ColourBlind.On() then return "" end
    if not (readable(kind) and type(kind) == "string") then return "" end
    local d = ColourBlind.DISPEL[kind]
    if not d then return "" end
    local game = _G[d.symbol]
    if type(game) == "string" and game ~= "" then return game end
    return ns.L[d.letter]
end

function ColourBlind.On()
    if known == nil then known = read() end
    return known
end

-- Read again (a CVar change, or saved CVars loaded late on older clients).
function ColourBlind.Refresh()
    local was = known
    known = read()
    if was ~= nil and was ~= known then ns.bus.Fire("COLOURBLIND_CHANGED", known) end
end

local events = CreateFrame("Frame")
events:RegisterEvent("CVAR_UPDATE")
events:RegisterEvent("VARIABLES_LOADED")
events:SetScript("OnEvent", function(_, event, name)
    if event == "VARIABLES_LOADED" or (readable(name) and NAMES[name]) then ColourBlind.Refresh() end
end)
