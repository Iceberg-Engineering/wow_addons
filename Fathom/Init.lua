-- Fathom core: namespace and a single event frame.
--
-- The name lives in ns.NAME (docs/fathom/DESIGN.md, "Renaming"): display text
-- uses ns.NAME, or "{name}" inside ns.L text, never the literal
-- (tools/check_name.lua fails on one).

local addonName, ns = ...

_G.Fathom = ns -- the one global; modules reach the core through it
ns.NAME = "Fathom"
ns.ADDON = addonName
ns.VERSION = C_AddOns.GetAddOnMetadata(addonName, "Version") or "dev"

-- One frame for every core event. Handlers: ns.On(event, fn); fn(event, ...).
local handlers = {}
local frame = CreateFrame("Frame")
ns.eventFrame = frame

function ns.On(event, fn)
    local list = handlers[event]
    if not list then
        list = {}
        handlers[event] = list
        frame:RegisterEvent(event)
    end
    list[#list + 1] = fn
end

-- Each handler runs protected: an error goes to the error handler and the
-- other handlers for the event still run (as with bus subscribers).
frame:SetScript("OnEvent", function(_, event, ...)
    local list = handlers[event]
    if not list then return end
    for i = 1, #list do
        local ok, err = pcall(list[i], event, ...)
        if not ok then geterrorhandler()(err) end
    end
end)

-- One font file in two spellings: the client may report a file with other
-- slashes or case than it was given.
function ns.SameFile(a, b)
    if a == b then return true end
    if type(a) ~= "string" or type(b) ~= "string" then return false end
    return (a:lower():gsub("/", "\\")) == (b:lower():gsub("/", "\\"))
end

-- Text a player reads (roadmap 2.17): ns.L[english] gives the text for the
-- game's language, or the English itself until a translation exists.
-- "{name}" in the text becomes ns.NAME, so the addon's name is never a
-- literal (DESIGN, "Renaming"). Modules get it as host.L (the standalone
-- host has the same, with its own name).
local function named(text)
    if type(text) ~= "string" or not text:find("{name}", 1, true) then return text end
    return (text:gsub("{name}", function() return ns.NAME end))
end
ns.Named = named
-- Each filled text is kept, so it is made once.
ns.L = setmetatable({}, { __index = function(t, k)
    local text = named(k)
    if type(k) == "string" then rawset(t, k, text) end
    return text
end })

-- A message starts with a capital, whatever the call site wrote, so every
-- line reads "Fathom: Theme set to RaidSage." (one voice, 2.17).
function ns.Sentence(text)
    if type(text) ~= "string" then return text end
    return (text:gsub("^%l", string.upper))
end

-- Short key names for key text on buttons and icons: "SHIFT-MOUSEWHEELUP"
-- -> "SWU". Fathom's action bars and the cooldown manager's keys (QoL,
-- roadmap 5.14) both show keys this way, so they read the same.
local SHORT_KEYS = {
    { "ALT%-", "A" }, { "CTRL%-", "C" }, { "SHIFT%-", "S" }, { "META%-", "M" },
    { "MOUSEWHEELUP", "WU" }, { "MOUSEWHEELDOWN", "WD" }, { "MIDDLEBUTTON", "M3" },
    { "BUTTON", "M" }, { "NUMPAD", "N" }, { "PAGEUP", "PU" }, { "PAGEDOWN", "PD" },
    { "BACKSPACE", "BS" }, { "SPACE", "Sp" }, { "INSERT", "Ins" }, { "DELETE", "Del" }, { "HOME", "Hm" }, { "END", "End" },
    { "CAPSLOCK", "Caps" },
}
function ns.ShortKey(key)
    if type(key) ~= "string" then return "" end
    for _, r in ipairs(SHORT_KEYS) do key = key:gsub(r[1], r[2]) end
    return key
end

-- The character the game's AddOns list calls this one: its GUID on 12.x
-- and Forever clients (Blizzard_AddOnList/AddonList.lua); the game does
-- not take a name there, and acts on every character instead. (The
-- client's own AddOns list reads it before any addon loads.)
function ns.AddonCharacter()
    return UnitGUID("player")
end

-- Chat output with the addon's colour, as whole sentences.
function ns.Print(...)
    if select("#", ...) == 0 then return print("|cffff8000" .. ns.NAME .. "|r:") end
    local first = ...
    print("|cffff8000" .. ns.NAME .. "|r:", ns.Sentence(first), select(2, ...))
end

ns.commands = {}

-- Every /fathom command with its usage and one line on what it does, in
-- the order help and the About page list them (2.17). Files that add a
-- command call ns.AddCommand; adding a name again replaces it.
ns.commandList = {}
function ns.AddCommand(name, usage, help, fn)
    ns.commands[name] = fn
    for _, c in ipairs(ns.commandList) do
        if c.name == name then
            c.usage, c.help = usage, help
            return
        end
    end
    ns.commandList[#ns.commandList + 1] = { name = name, usage = usage, help = help }
end

local function find(name)
    for _, c in ipairs(ns.commandList) do
        if c.name == name then return c end
    end
end

-- A known command given a value it doesn't take: only its usage line.
function ns.Usage(name)
    local c = find(name)
    if c then return ns.Print(ns.L["Usage: %s."]:format(c.usage)) end
end

-- True for a command whose usage is just "/fathom <name>".
function ns.TakesNothing(name)
    local c = find(name)
    return c ~= nil and c.usage == "/fathom " .. name
end

-- The help lines, "/fathom x - what it does", for chat and the About page.
-- bind: /fathom bind comes with keybind mode (2.8).
local HELP_ORDER = { modules = 1, profile = 2, theme = 3, scale = 4, minimap = 5, bind = 6, perf = 7, takeover = 8, wizard = 9, welcome = 10, fishing = 11 }
function ns.HelpLines()
    local list = {}
    for i, c in ipairs(ns.commandList) do list[i] = c end
    table.sort(list, function(x, y)
        return (HELP_ORDER[x.name] or 99) < (HELP_ORDER[y.name] or 99) or
            ((HELP_ORDER[x.name] or 99) == (HELP_ORDER[y.name] or 99) and x.name < y.name)
    end)
    local out = { "/fathom - " .. ns.L["open the settings"] }
    for _, c in ipairs(list) do out[#out + 1] = c.usage .. " - " .. ns.L[c.help] end
    return out
end

-- Key binding labels (Bindings.xml).
BINDING_HEADER_FATHOM = ns.NAME
BINDING_NAME_FATHOM_LFG_TOGGLE = "Open or close Looking For Group (Huddle)"
-- Action bars 9 and 10 (Fathom_ActionBars): the game has no bindings for
-- these slots. Fathom's bar clicks its button on these keys (override
-- bindings, while the bar is on).
for _, bar in ipairs({ 9, 10 }) do
    _G["BINDING_HEADER_FATHOM_ACTIONBAR" .. bar] = ns.L["{name} action bar %d"]:format(bar)
    for i = 1, 12 do
        _G["BINDING_NAME_FATHOM_ACTIONBAR" .. bar .. "BUTTON" .. i] = ns.L["Action bar %d button %d"]:format(bar, i)
    end
end
