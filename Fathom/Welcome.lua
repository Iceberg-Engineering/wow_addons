-- Fathom core: the first login on an account. One line in chat says what
-- Fathom is and where its settings are, and the first-run wizard opens
-- (Wizard.lua, pages in Fathom_Options/Wizard.lua). Modules that change how
-- the game behaves (Modules.list optIn) start off; the wizard is where they
-- are switched on. A part no welcome offered yet (it was covered by a
-- standalone on the first character) is offered later in a small prompt.

local _, ns = ...

local Welcome = {}
ns.Welcome = Welcome

local playerName = ns.AddonCharacter -- the AddOns list's key for this character (Init.lua)

-- Can this module's addon load as it is (installed, up to date and switched
-- on in the AddOns list)? A module switched off there is left out: the
-- player chose that in the game's list.
function Welcome.CanLoad(m)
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
        if m.optIn and not ns.Modules.IsEnabled(m.key) and not ns.Modules.IsStandaloneEnabled(m) and Welcome.CanLoad(m)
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

-- Fathom_Options holds the prompt and the wizard. Returns false (and says
-- so, once per account) when it can't load.
local function options(fn)
    if not ns[fn] then C_AddOns.LoadAddOn("Fathom_Options") end
    if ns[fn] then return true end
    -- Said once per account; later logins try again quietly.
    if not ns.DB.account.welcomeBlocked then
        ns.Print(ns.L["Can't show the welcome: {name} Options is switched off or missing in the AddOns list."])
        ns.DB.account.welcomeBlocked = true
    end
    return false
end

-- The small prompt for parts no welcome offered yet.
local function prompt(list)
    if not options("ShowWelcome") then return false end
    for _, m in ipairs(list) do ns.DB.account.welcomeOffered[m.key] = true end
    ns.ShowWelcome(list)
    return true
end

-- The wizard (also /fathom wizard and /fathom welcome). It counts as done
-- once it opened: closing it early doesn't bring it back next login.
-- quiet: no welcome line in chat.
function Welcome.Show(quiet)
    -- Saved settings held (see DB migrations): nothing chosen would last.
    if ns.DB.Held() then
        ns.Print(ns.L["Can't open the setup guide this session: your settings can't be saved right now (see the message at login)."])
        return
    end
    if not quiet then
        ns.Print(ns.L["Welcome! A short setup guide is opening. Type /fathom for settings any time."])
    end
    ns.combat.Run(function()
        if not options("ShowWizard") then return end
        for _, m in ipairs(Welcome.Offered()) do ns.DB.account.welcomeOffered[m.key] = true end
        -- The account's first run: the parts page ticks the recommended
        -- parts until the wizard is finished (Wizard.FirstRun).
        if not ns.DB.account.welcomed then ns.DB.account.wizardFirstRun = true end
        ns.DB.account.welcomed = true
        ns.ShowWizard()
    end, "welcome")
end

-- At login, after the takeover prompt had its turn: the wizard the first
-- time on the account, or later just the parts no welcome offered yet (a
-- module that was covered by a standalone on the first character, say).
function Welcome.Maybe()
    if ns.DB.Held() then return end -- its choices couldn't be saved
    if #ns.Takeover.Candidates(false) > 0 then return end -- next login
    if not ns.DB.account.welcomed then
        -- After a blocked wizard the welcome line was already said.
        Welcome.Show(ns.DB.account.welcomeBlocked)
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

ns.AddCommand("wizard", "/fathom wizard", "open the setup guide: theme, parts, layout and profiles", function() Welcome.Show(true) end)
ns.AddCommand("welcome", "/fathom welcome", "the same as /fathom wizard", function() Welcome.Show(true) end)
