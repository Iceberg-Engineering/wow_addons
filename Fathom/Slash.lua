-- Fathom core: /fathom.
--
--   /fathom                 open settings (loads Fathom_Options)
--   /fathom modules         list modules and their state
--   /fathom profile <name>  use a profile on this character ("-" to clear)
--   /fathom help            one line per command
-- Other files add theme, scale, minimap, perf, takeover and welcome
-- (ns.AddCommand); the full list is in docs/fathom/DESIGN.md, "Core
-- responsibilities". Unknown commands: "Unknown command 'x'. Type /fathom
-- help."; a known command with a bad value prints only its usage.

local _, ns = ...

local function openOptions(page)
    local ok, why = C_AddOns.LoadAddOn("Fathom_Options")
    if ok and ns.OpenOptions then
        ns.OpenOptions(page)
    elseif ok then
        ns.Print("the settings window failed to start; check for errors.")
    elseif why == "MISSING" then
        ns.Print("the settings window (Fathom_Options) isn't installed.")
    else
        ns.Print("the settings window can't load (" .. tostring(why) .. ").")
    end
end
ns.Open = openOptions


ns.AddCommand("modules", "/fathom modules", "list the parts and whether each is on", function()
    local later = {}
    for _, m in ipairs(ns.Modules.list) do
        if ns.Modules.IsInstalled(m) then
            ns.Print(("%s: %s."):format(m.title, ns.Modules.StatusText(m.key)))
        else
            later[#later + 1] = m.title
        end
    end
    if #later > 0 then ns.Print("coming in a later version: " .. table.concat(later, ", ") .. ".") end
end)

-- Words split on spaces; "quoted words" stay together (profile names may
-- have spaces).
local function words(text)
    local out = {}
    text = text or ""
    local pos = 1
    while pos <= #text do
        local s, e, quoted = text:find('^%s*"([^"]*)"', pos)
        if s then
            out[#out + 1] = quoted
            pos = e + 1
        else
            local s2, e2, word = text:find("^%s*(%S+)", pos)
            if not s2 then break end
            out[#out + 1] = word
            pos = e2 + 1
        end
    end
    return out
end
ns.SplitWords = words

local function said(ok, why, done)
    if ok then
        if done then ns.Print(done) end
    else
        ns.Print(why .. ".")
    end
    return ok
end

local function activeLine()
    local now, next = ns.DB.activeName or ns.DB.ActiveProfileName(), ns.DB.ActiveProfileName()
    local _, why = ns.DB.ActiveProfileName()
    if now ~= next then
        return ("Active profile: %s (%s after combat)."):format(now, next)
    end
    return ("Active profile: %s (%s)."):format(now, ns.Profiles.WHY[why] or why)
end

local PROFILE_HELP = {
    "/fathom profile - which profile is active, and why",
    "/fathom profile list",
    "/fathom profile <name> - this character uses it (- to follow the rules again)",
    "/fathom profile new <name> [from <profile>]",
    "/fathom profile rename <old> <new>, /fathom profile delete <name>",
    "/fathom profile account <name> - the account default",
    "/fathom profile spec <name> - your current spec uses it (- to clear)",
    "/fathom profile role <tank, healer or damager> <name> (- to clear)",
    "/fathom profile grouprole on or off - in a group, use the role you were given",
    'Names with spaces go in quotes: /fathom profile new "My raid".',
}

local function clearing(name)
    if name == "-" then return nil end
    return name
end

ns.AddCommand("profile", "/fathom profile [help]", "say which profile is active, or change profiles (help lists how)", function(rest)
    local w = words(rest)
    local sub = (w[1] or ""):lower()
    local P = ns.Profiles
    if sub == "" then
        ns.Print(activeLine())
    elseif sub == "help" then
        for _, line in ipairs(PROFILE_HELP) do ns.Print(line) end
    elseif sub == "list" then
        ns.Print("Profiles: " .. table.concat(P.List(), ", ") .. ".")
    elseif sub == "new" then
        local from
        if #w == 4 and w[3]:lower() == "from" then
            from = w[4]
        elseif #w ~= 2 then
            return ns.Print(ns.L['Usage: /fathom profile new <name> [from <profile>] (a name with spaces in quotes).'])
        end
        local ok, name = P.Create(w[2], from)
        said(ok, name, ok and ("profile " .. name .. " created" .. (from and (" from " .. from) or "") .. "."))
    elseif sub == "rename" then
        if #w ~= 3 then return ns.Print(ns.L['Usage: /fathom profile rename <old> <new> (a name with spaces in quotes).']) end
        local ok, why = P.Rename(w[2], w[3])
        said(ok, why, ok and ("profile " .. w[2] .. " is now " .. why .. "."))
    elseif sub == "delete" then
        if #w ~= 2 then return ns.Print(ns.L['Usage: /fathom profile delete <name> (a name with spaces in quotes).']) end
        local ok, why = P.Delete(w[2])
        said(ok, why, ok and ("profile " .. w[2] .. " deleted.") or nil)
        if ok then ns.Print(activeLine()) end
    elseif sub == "account" then
        if #w ~= 2 then return ns.Print(ns.L["Usage: /fathom profile account <name>."]) end
        if said(P.SetAccount(clearing(w[2]))) then ns.Print(activeLine()) end
    elseif sub == "spec" then
        if #w ~= 2 then return ns.Print(ns.L["Usage: /fathom profile spec <name> (- to clear)."]) end
        if said(P.SetSpec(clearing(w[2]))) then ns.Print(activeLine()) end
    elseif sub == "role" then
        if #w ~= 3 then return ns.Print(ns.L["Usage: /fathom profile role <tank, healer or damager> <name> (- to clear)."]) end
        if said(P.SetRole(w[2]:upper(), clearing(w[3]))) then ns.Print(activeLine()) end
    elseif sub == "grouprole" then
        local on = (w[2] or ""):lower()
        if on ~= "on" and on ~= "off" then
            ns.Print(ns.L["Usage: /fathom profile grouprole on or off."])
        else
            P.SetUseGroupRole(on == "on")
            ns.Print(activeLine())
        end
    else
        -- /fathom profile <name>: this character's own choice.
        local name = #w == 1 and w[1] or strtrim(rest)
        if said(P.SetCharacter(clearing(name))) then ns.Print(activeLine()) end
    end
end)

-- /fathom fishing: the fishing sessions window of Quality of life (roadmap
-- 5.13). It loads the module, with the fishing helper off too, so old
-- sessions can still be read; the module then replaces this command with
-- its own and the command is passed on.
local function fishing(rest)
    local m = ns.Modules.byKey.QoL
    if not ns.Modules.IsEnabled("QoL") then
        return ns.Print(("%s is off. Switch it on in /fathom."):format(m.title))
    end
    if not ns.Modules.Load("QoL") then
        local s = ns.Modules.state.QoL
        return ns.Print(("%s can't load: %s."):format(m.title, s and s.reason or "unknown"))
    end
    local real = ns.commands.fishing
    if real and real ~= fishing then return real(rest) end
    ns.Print(("%s didn't set up /fathom fishing."):format(m.title))
end
ns.AddCommand("fishing", "/fathom fishing [pole]",
    "open your fishing sessions, or (pole) equip your best fishing pole and back", fishing)

SLASH_FATHOM1 = "/fathom"
SlashCmdList.FATHOM = function(msg)
    msg = strtrim(msg or "")
    local cmd, rest = msg:match("^(%S*)%s*(.-)$")
    cmd = (cmd or ""):lower()
    if cmd == "" then
        openOptions()
    elseif cmd == "help" then
        for _, line in ipairs(ns.HelpLines()) do ns.Print(line) end
    elseif ns.commands[cmd] then
        -- A command that takes nothing, given something: its usage.
        if ns.TakesNothing(cmd) and (rest or "") ~= "" then return ns.Usage(cmd) end
        ns.commands[cmd](rest or "")
    else
        ns.Print(ns.L["Unknown command '%s'. Type /fathom help."]:format(cmd))
    end
end
