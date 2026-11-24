-- Fettle core: the first login on an account. One line in chat says what
-- Fettle is and where its settings are, and a small prompt offers the
-- modules that change how the game behaves (Modules.list optIn), which
-- start off. Until the round 2 wizard (roadmap 2.12) replaces it.

local _, ns = ...

local Welcome = {}
ns.Welcome = Welcome

local function playerName()
    return (UnitName("player"))
end

-- Can this module's addon load as it is (installed, up to date and switched
-- on in the AddOns list)? A module switched off there is left out: the
-- player chose that in the game's list.
local function canLoad(m)
    if not C_AddOns.IsAddOnLoadable then return true end
    local ok, why = C_AddOns.IsAddOnLoadable(m.addon, playerName(), true)
    return ok or why == "DEMAND_LOADED"
end

-- Opt-in modules that can load, are off, and are not covered by a running
-- standalone (those go through the takeover instead). onlyNew: just the
-- ones no welcome has offered yet.
function Welcome.Offered(onlyNew)
    local out = {}
    for _, m in ipairs(ns.Modules.list) do
        if m.optIn and not ns.Modules.IsEnabled(m.key) and not ns.Modules.IsStandaloneEnabled(m) and canLoad(m)
            and not (onlyNew and rawget(ns.DB.account.welcomeOffered, m.key)) then
            out[#out + 1] = m
        end
    end
    return out
end

-- Switch the chosen modules on for the account. Returns lists of keys:
-- loaded now, loading after combat, and failed ({ key, reason }).
function Welcome.Apply(keys)
    local loaded, later, failed = {}, {}, {}
    for _, key in ipairs(keys) do
        local result = ns.Modules.SetEnabled(key, true)
        if result == "loaded" or result == "ready" or result == "unchanged" then
            loaded[#loaded + 1] = key
        elseif result == "after combat" then
            later[#later + 1] = key
        else
            local s = ns.Modules.state[key]
            failed[#failed + 1] = { key = key, reason = s and s.reason or result }
        end
    end
    return loaded, later, failed
end

-- Open the prompt for these modules. Returns false (and says so) when the
-- settings addon can't load.
local function prompt(list)
    if not ns.ShowWelcome then C_AddOns.LoadAddOn("Fettle_Options") end
    if not ns.ShowWelcome then
        -- Said once per account; later logins try again quietly.
        if not ns.DB.account.welcomeBlocked then
            ns.Print("can't show the welcome: Fettle Options is switched off or missing in the AddOns list.")
            ns.DB.account.welcomeBlocked = true
        end
        return false
    end
    for _, m in ipairs(list) do ns.DB.account.welcomeOffered[m.key] = true end
    ns.ShowWelcome(list)
    return true
end

-- The welcome (also /fettle welcome): the chat line, then the prompt for
-- whatever is still off. The welcome counts as done once the prompt opened
-- (or there was nothing to offer).
function Welcome.Show(list, quiet)
    if not quiet then
        ns.Print("welcome! Type /fettle for settings, where you can switch each part on or off.")
    end
    list = list or Welcome.Offered()
    if #list == 0 then
        ns.DB.account.welcomed = true
        return
    end
    ns.combat.Run(function()
        if prompt(list) then ns.DB.account.welcomed = true end
    end, "welcome")
end

-- At login, after the takeover prompt had its turn: the first welcome on
-- the account, or later just the parts no welcome offered yet (a module
-- that was covered by a standalone on the first character, say).
function Welcome.Maybe()
    if ns.DB.Held() then return end -- its choices couldn't be saved
    if #ns.Takeover.Candidates(false) > 0 then return end -- next login
    if not ns.DB.account.welcomed then
        -- After a blocked prompt the welcome line was already said.
        Welcome.Show(nil, ns.DB.account.welcomeBlocked)
        return
    end
    local new = Welcome.Offered(true)
    if #new > 0 then
        ns.combat.Run(function() prompt(new) end, "welcome")
    end
end

ns.On("PLAYER_LOGIN", function()
    C_Timer.After(4, Welcome.Maybe)
end)

ns.AddCommand("welcome", "/fettle welcome", "show the first-login greeting again", function() Welcome.Show() end)
