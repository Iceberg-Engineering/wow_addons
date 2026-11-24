-- Fettle core: /fettle.
--
--   /fettle                 open settings (loads Fettle_Options)
--   /fettle modules         list modules and their state
--   /fettle profile <name>  use a profile on this character ("-" to clear)
--   /fettle help
-- Other files add theme, textsize, scale, perf, takeover and welcome (ns.commands); the
-- full list is in docs/fettle/DESIGN.md, "Core responsibilities".

local _, ns = ...

ns.commands = ns.commands or {}

local function openOptions(page)
    local ok, why = C_AddOns.LoadAddOn("Fettle_Options")
    if ok and ns.OpenOptions then
        ns.OpenOptions(page)
    elseif ok then
        ns.Print("the settings window failed to start; check for errors.")
    elseif why == "MISSING" then
        ns.Print("the settings window (Fettle_Options) isn't installed.")
    else
        ns.Print("the settings window can't load (" .. tostring(why) .. ").")
    end
end
ns.Open = openOptions

ns.commands.modules = function()
    local later = {}
    for _, m in ipairs(ns.Modules.list) do
        if ns.Modules.IsInstalled(m) then
            ns.Print(("%s: %s"):format(m.title, ns.Modules.StatusText(m.key)))
        else
            later[#later + 1] = m.title
        end
    end
    if #later > 0 then ns.Print("coming in a later version: " .. table.concat(later, ", ")) end
end

ns.commands.profile = function(name)
    if name == "" then
        local now, next = ns.DB.activeName or ns.DB.ActiveProfileName(), ns.DB.ActiveProfileName()
        ns.Print("active profile: " .. now .. (now ~= next and (" (" .. next .. " after combat)") or ""))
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
    if ns.SetProfileChanged() then
        ns.Print("active profile: " .. ns.DB.ActiveProfileName())
    else
        ns.Print("active profile: " .. ns.DB.ActiveProfileName() .. " (after combat)")
    end
end

ns.commands.help = function()
    ns.Print("/fettle (settings), /fettle modules, /fettle profile <name> (- to clear), /fettle theme <name>, /fettle textsize <percent>, /fettle scale <percent>, /fettle perf, /fettle takeover, /fettle welcome")
end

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
