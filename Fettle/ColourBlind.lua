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
