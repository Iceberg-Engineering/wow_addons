-- Fettle core: the first login on an account. One line in chat says what
-- Fettle is and where its settings are, and a small prompt offers the
-- modules that change how the game behaves (Modules.list optIn), which
-- start off. Until the round 2 wizard (roadmap 2.12) replaces it.

local _, ns = ...

local Welcome = {}
ns.Welcome = Welcome

-- Opt-in modules that are installed, off, and not covered by a standalone
-- (those go through the takeover instead).
function Welcome.Offered()
    local out = {}
    for _, m in ipairs(ns.Modules.list) do
        if m.optIn and not ns.Modules.IsEnabled(m.key) and not ns.Modules.IsStandaloneEnabled(m)
            and ns.Takeover.ModuleLoadable(m) then
            out[#out + 1] = m
        end
    end
    return out
end

-- Switch the chosen modules on for the account. Returns how many.
function Welcome.Apply(keys)
    local n = 0
    for _, key in ipairs(keys) do
        ns.Modules.SetEnabled(key, true)
        n = n + 1
    end
    return n
end

-- Show the welcome now (also /fettle welcome). Returns true when shown.
function Welcome.Show()
    ns.Print("is on. /fettle opens its settings, where you can switch each part on or off.")
    local list = Welcome.Offered()
    if #list == 0 then return true end
    ns.combat.Run(function()
        if not ns.ShowWelcome then C_AddOns.LoadAddOn("Fettle_Options") end
        if ns.ShowWelcome then ns.ShowWelcome(list) end
    end, "welcome")
    return true
end

-- First login on this account, after the takeover prompt had its turn.
function Welcome.Maybe()
    if ns.DB.account.welcomed then return false end
    if #ns.Takeover.Candidates(false) > 0 then return false end -- next login
    ns.DB.account.welcomed = true
    return Welcome.Show()
end

ns.On("PLAYER_LOGIN", function()
    C_Timer.After(4, Welcome.Maybe)
end)

ns.commands = ns.commands or {}
ns.commands.welcome = function() Welcome.Show() end
