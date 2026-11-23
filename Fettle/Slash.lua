-- Fettle core: /fettle.
--
--   /fettle                 open settings (loads Fettle_Options)
--   /fettle modules         list modules and their state
--   /fettle profile <name>  use a profile on this character ("-" to clear)
--   /fettle help

local _, ns = ...

ns.commands = {}

local function openOptions(page)
    local ok, why = C_AddOns.LoadAddOn("Fettle_Options")
    if ok and ns.OpenOptions then
        ns.OpenOptions(page)
    else
        ns.Print("the settings window isn't installed (" .. tostring(why or "Fettle_Options") .. ").")
    end
end
ns.Open = openOptions

ns.commands.modules = function()
    for _, m in ipairs(ns.Modules.list) do
        local s = ns.Modules.state[m.key] or { status = "off" }
        ns.Print(("%s: %s%s"):format(m.title, s.status, s.reason and (" (" .. s.reason .. ")") or ""))
    end
end

ns.commands.profile = function(name)
    if name == "" then
        ns.Print("active profile: " .. ns.DB.ActiveProfileName())
        return
    end
    if name == "-" then
        ns.DB.char.override = false
    elseif ns.DB.ProfileExists(name) then
        ns.DB.char.override = name
    else
        ns.Print("no profile called " .. name .. ".")
        return
    end
    ns.SetProfileChanged()
    ns.Print("active profile: " .. ns.DB.ActiveProfileName())
end

ns.commands.help = function()
    ns.Print("/fettle (settings), /fettle modules, /fettle profile <name>, /fettle wizard, /fettle perf")
end

-- Tell modules the active profile may have changed (after combat).
local lastProfile
function ns.SetProfileChanged()
    ns.combat.Run(function()
        local name = ns.DB.ActiveProfileName()
        if name ~= lastProfile then
            lastProfile = name
            ns.bus.Fire("PROFILE_CHANGED", name)
        end
    end, "profile")
end
ns.On("PLAYER_LOGIN", function() lastProfile = ns.DB.ActiveProfileName() end)

SLASH_FETTLE1 = "/fettle"
SlashCmdList.FETTLE = function(msg)
    msg = strtrim(msg or "")
    local cmd, rest = msg:match("^(%S*)%s*(.-)$")
    cmd = (cmd or ""):lower()
    if cmd == "" then
        openOptions()
    elseif ns.commands[cmd] then
        ns.commands[cmd](rest or "")
    else
        ns.commands.help()
    end
end
