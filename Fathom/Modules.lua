-- Fathom core: the module registry and load-on-demand loader.
--
-- Every UI area is its own LoadOnDemand addon (Fathom_Chat, Fathom_Units,
-- ...). The core knows them all up front, decides which are on (per account,
-- or per character as an override; never per spec or role), and loads only
-- those, from its own ADDON_LOADED so modules still see PLAYER_LOGIN.
-- A module that is off is never loaded and costs nothing.

local _, ns = ...
local L = ns.L

local Modules = {}
ns.Modules = Modules

-- optIn: what the module changes in the game. Such a module starts off and
-- the player switches it on (first-login prompt, Fathom/Welcome.lua, or the
-- takeover, which keeps a standalone's module on).
-- key, addon folder, title, settings scope, and the standalone addon that
-- does the same job (kept off while that standalone is enabled) with the
-- saved variable its settings live in (copied by the takeover,
-- Fathom/Takeover.lua).
-- notSuggested: the first-run wizard doesn't tick it for you (R3.8, UX
-- R3UX-05): Chat, Huddle and Larder change how you play the most, so the
-- player picks them.
Modules.list = {
    -- charVar: the standalone's character table, copied whole into the
    -- module's character data (Hubbub keeps it at the top of HubbubCharDB).
    { key = "Chat", addon = "Fathom_Chat", title = "Chat (Hubbub)", scope = "global", standalone = "Hubbub", savedVar = "HubbubDB",
        charVar = "HubbubCharDB", notSuggested = true, optIn = L["replaces the game's chat window with Hubbub's tabs and windows"] },
    -- onOpen: loads the first time you open it, not at login (see Modules.Arm).
    { key = "LFG", addon = "Fathom_LFG", title = "Looking For Group (Huddle)", scope = "global", standalone = "Huddle", savedVar = "HuddleDB",
        onOpen = { slash = "/huddle", slashKey = "FATHOM_LFG", toggle = "Fathom_LFG_Toggle",
            panel = "LFGParentFrame", panelAddon = "Blizzard_GroupFinder_VanillaStyle" },
        notSuggested = true, optIn = L["replaces the game's Looking For Group panel with a sortable list"] },
    { key = "Larder", addon = "Fathom_Larder", title = "Food and Potion Macros (Larder)", scope = "character", standalone = "Larder", savedVar = "LarderCharDB",
        notSuggested = true, optIn = L["makes three character macros (food, drink, buff food) and a No XP buff reminder"] },
    { key = "Units", addon = "Fathom_Units", title = "Unit frames", scope = "profile",
        optIn = L["adds player, target, focus and pet frames, and replaces the game's cast bars and focus and pet frames"] },
    { key = "Group", addon = "Fathom_Group", title = "Party and raid frames", scope = "profile",
        optIn = L["adds party and raid frames and hides the game's party and raid frames (the game's raid tools stay until you choose)"] },
    { key = "ActionBars", addon = "Fathom_ActionBars", title = "Action bars", scope = "profile",
        optIn = L["replaces the game's action bars 1 to 5 with {name}'s (your key bindings carry over)"] },
    { key = "Auras", addon = "Fathom_Auras", title = "Buffs and debuffs", scope = "profile" },
    { key = "Bags", addon = "Fathom_Bags", title = "Bags", scope = "global",
        optIn = L["replaces the game's bags with one window for all your bags, with search and a button to sell junk"] },
    { key = "Minimap", addon = "Fathom_Minimap", title = "Minimap", scope = "profile",
        optIn = L["moves the minimap into {name}'s frame, square or round, with a clock, coordinates and a drawer for addon buttons"] },
    { key = "Tooltip", addon = "Fathom_Tooltip", title = "Tooltips", scope = "profile",
        optIn = L["restyles the game's tooltips in your theme and moves them to a spot you choose, with class colours, guild, target and other players' item level"] },
    { key = "DataBars", addon = "Fathom_DataBars", title = "Data bars", scope = "profile",
        optIn = L["adds XP and reputation bars beside the game's status bars (which keep honor and other bars until you choose), and moves the game's micro menu and bag buttons into bars you place in Edit Mode"] },
    { key = "Skins", addon = "Fathom_Skins", title = "Skins", scope = "profile",
        optIn = L["gives your theme to the game's quest tracker, world map, character panel, talent window, spellbook, loot window, damage meter and your buffs and debuffs, and to the error text, raid warnings and toasts. The quest tracker, your buffs and debuffs and those three can also be hidden, and the error text moved up or down"] },
    -- Round 5 (roadmap 5.2): loads the first time the character panel
    -- opens; off until the player switches it on (not ticked by the wizard).
    { key = "Gear", addon = "Fathom_Gear", title = "Gear (character panel)", scope = "profile",
        onOpen = { panel = "CharacterFrame", panelAddon = "Blizzard_UIPanels_Game" },
        notSuggested = true, optIn = L["adds item level, durability and a mark for a missing enchant to the item slots on your character panel"] },
    -- Round 5 (roadmap 5.4): small helpers, each its own switch.
    -- helpers: the module's settings that each switch one helper on, with
    -- their defaults. Switched on, it loads at login only while one of
    -- them is on; with all off it waits (state "ready") and loads when the
    -- settings window opens, so they can be ticked again.
    { key = "QoL", addon = "Fathom_QoL", title = "Quality of life", scope = "global",
        helpers = { deleteWord = true, sellCoin = false, sellChat = false, cooldownKeys = false, dialogKey = false,
            fishing = false },
        notSuggested = true, optIn = L["adds small helpers, each with its own switch, such as typing the word the game asks for before you destroy a good item or marking the quest reward that sells for the most"] },
}
-- What a part changes, as one plain sentence (the wizard, the welcome
-- prompt and the General page show it under the part's switch).
function Modules.Describe(m)
    if not m.optIn then return L["On unless you switch it off."] end
    return (m.optIn:gsub("^%l", string.upper)) .. "."
end

Modules.byKey = {}
for i, m in ipairs(Modules.list) do
    m.order = i
    Modules.byKey[m.key] = m
end

-- [key] = { status = "loaded" | "off" | "standalone" | "missing" | "failed", reason = string? }
Modules.state = {}

local playerName = ns.AddonCharacter -- the AddOns list's key for this character (Init.lua)

-- Is the standalone version of this module going to run? Enabled for this
-- character and able to load (not out of date, no missing dependency).
function Modules.IsStandaloneEnabled(m)
    if not m.standalone then return false end
    if C_AddOns.IsAddOnLoaded(m.standalone) then return true end
    if (C_AddOns.GetAddOnEnableState(m.standalone, playerName()) or 0) == 0 then return false end
    if C_AddOns.IsAddOnLoadable then
        return (C_AddOns.IsAddOnLoadable(m.standalone, playerName())) and true or false
    end
    return true
end

-- Is the module switched on? Character override first, then account, then
-- on (off for an opt-in module).
function Modules.IsEnabled(key)
    local char = ns.DB.char and rawget(ns.DB.char.modules, key)
    if type(char) == "boolean" then return char end
    local account = ns.DB.account and rawget(ns.DB.account.modules, key)
    if type(account) == "boolean" then return account end
    local m = Modules.byKey[key]
    return not (m and m.optIn)
end

-- Did the player (or a takeover) switch this module on or off?
function Modules.IsSwitched(key)
    return type(ns.DB.char and rawget(ns.DB.char.modules, key)) == "boolean"
        or type(ns.DB.account and rawget(ns.DB.account.modules, key)) == "boolean"
end

-- Is the module's folder installed? (Modules for later rounds are listed
-- here before their folders ship.)
function Modules.IsInstalled(m)
    if C_AddOns.DoesAddOnExist then return C_AddOns.DoesAddOnExist(m.addon) and true or false end
    return select(5, C_AddOns.GetAddOnInfo(m.addon)) ~= "MISSING"
end

-- A module's state in words for the settings window and /fathom modules:
-- the status, then the reason when it says more.
local WORDS = {
    loaded = "on", ready = "on", loading = "on", off = "off", pending = "on after combat", standalone = "kept off",
    missing = "not installed", failed = "can't load",
}
-- Also returns the status word and the reason on their own (the settings
-- window shows the word on the switch's line and the reason as a tooltip).
function Modules.StatusText(key)
    local s = Modules.state[key] or { status = "off" }
    local word = WORDS[s.status] or tostring(s.status)
    local reason = s.reason ~= word and s.reason or nil
    return reason and (word .. ": " .. reason) or word, word, reason
end

function Modules.IsLoaded(key)
    local s = Modules.state[key]
    return s ~= nil and s.status == "loaded"
end

local REASONS = {
    MISSING = "not installed",
    DISABLED = "switched off in the game's AddOns list",
    INTERFACE_VERSION = "out of date for this game version",
    DEP_MISSING = "needs an addon that is missing",
    DEP_DISABLED = "needs an addon that is switched off",
    CORRUPT = "damaged files; reinstall",
    BANNED = "blocked by the game",
}

-- A load failure code in words.
function Modules.Reason(why)
    return REASONS[why] or tostring(why)
end

local starting = false -- in the core's ADDON_LOADED, loading the modules that are on

-- Try to load one module. Returns true when it is (now) loaded.
function Modules.Load(key)
    local m = Modules.byKey[key]
    if not m then return false end
    if Modules.IsLoaded(key) then return true end
    if Modules.IsStandaloneEnabled(m) then
        Modules.state[key] = { status = "standalone", reason = m.standalone .. " is installed and enabled" }
        return false
    end
    -- A module that loads on open can be asked again while it is loading
    -- (its settings page reopens the settings window): load it once.
    if Modules.state[key] and Modules.state[key].status == "loading" then return false end
    Modules.state[key] = { status = "loading", reason = "loading" }
    local ok, why = C_AddOns.LoadAddOn(m.addon)
    if ok then
        Modules.state[key] = { status = "loaded" }
        ns.RunLoaded(key)
    elseif why == "MISSING" then
        Modules.state[key] = { status = "missing", reason = REASONS.MISSING }
    else
        Modules.state[key] = { status = "failed", reason = REASONS[why] or tostring(why) }
    end
    -- A module loaded later in the session says what its check reset.
    if not starting then ns.DB.ReportRepairs() end
    -- MODULE_LOADED (key, status) after every attempt, loaded or not.
    if ns.bus then ns.bus.Fire("MODULE_LOADED", key, Modules.state[key].status) end
    return ok and true or false
end

-- Modules that load when first opened (m.onOpen) wait at login with stand-ins
-- for their ways in: the slash command, the key binding's global and the
-- game panel they replace. The first use loads the module, which replaces
-- the stand-ins, and passes the use on. Such a module makes no secure
-- frames, so it may load in combat.
local function openModule(m, how)
    if not Modules.IsEnabled(m.key) then
        if how ~= "panel" then
            ns.Print(("%s is off. Switch it on in /fathom."):format(m.title))
        end
        return false
    end
    if not Modules.Load(m.key) then
        local s = Modules.state[m.key]
        if how == "panel" then return false end
        ns.Print(("%s can't load: %s."):format(m.title, s and s.reason or "unknown"))
        return false
    end
    return true
end

local function armStandIns(m)
    if m.armed then return end
    m.armed = true
    local o = m.onOpen
    -- A module with only a panel (Gear: the character panel) has no slash
    -- command or key binding of its own.
    if o.slash then
        local slashStub
        slashStub = function(msg)
            local wasLoaded = Modules.IsLoaded(m.key)
            if not openModule(m, "slash") then return end
            -- The game caches the function a slash command first ran, so this
            -- stand-in keeps passing commands on after the module replaced it.
            local real = SlashCmdList[o.slashKey]
            if real and real ~= slashStub then real(msg)
            elseif wasLoaded then ns.Print(("%s didn't set up %s."):format(m.title, o.slash)) end
        end
        _G["SLASH_" .. o.slashKey .. "1"] = o.slash
        SlashCmdList[o.slashKey] = slashStub
    end
    if o.toggle then
        local toggleStub
        toggleStub = function(...)
            if not openModule(m, "key") then return end
            local real = _G[o.toggle]
            if real and real ~= toggleStub then real(...) end
        end
        _G[o.toggle] = toggleStub
    end
    -- The game's own panel: open it and the module loads and takes over
    -- (it checks whether the panel is showing as it loads).
    local function hookPanel()
        local panel = _G[o.panel]
        if not panel or m.panelHooked then return end
        m.panelHooked = true
        panel:HookScript("OnShow", function()
            if not Modules.IsLoaded(m.key) then openModule(m, "panel") end
        end)
    end
    hookPanel()
    if not m.panelHooked then
        ns.On("ADDON_LOADED", function(_, name) if name == o.panelAddon then hookPanel() end end)
    end
end

-- Get an onOpen module ready: it loads when first opened.
function Modules.Arm(key)
    local m = Modules.byKey[key]
    if not m or not m.onOpen then return Modules.Load(key) end
    if Modules.IsLoaded(key) then return true end
    if Modules.IsStandaloneEnabled(m) then
        Modules.state[key] = { status = "standalone", reason = m.standalone .. " is installed and enabled" }
        return false
    end
    if not Modules.IsInstalled(m) then
        Modules.state[key] = { status = "missing", reason = REASONS.MISSING }
        return false
    end
    -- Say now if it couldn't load when opened (switched off in the AddOns
    -- list, out of date), as loading at login would have.
    if C_AddOns.IsAddOnLoadable then
        local ok, why = C_AddOns.IsAddOnLoadable(m.addon, playerName(), true)
        if not ok and why ~= "DEMAND_LOADED" then
            Modules.state[key] = { status = "failed", reason = REASONS[why] or tostring(why) }
            return false
        end
    end
    Modules.state[key] = { status = "ready", reason = "loads when you open it" }
    armStandIns(m)
    return true
end

-- Load every module that is waiting to be opened (the settings window shows
-- their pages).
function Modules.LoadReady()
    for _, m in ipairs(Modules.list) do
        local s = Modules.state[m.key]
        if s and s.status == "ready" and Modules.IsEnabled(m.key) then Modules.Load(m.key) end
    end
end

-- Is any of a module's helpers on (m.helpers)? Read from its saved
-- settings before it loads: a helper never saved keeps its default.
function Modules.AnyHelperOn(m)
    if not m.helpers then return true end
    local db = ns.DB.ModuleDB(m.key, m.scope)
    for key, default in pairs(m.helpers) do
        local v = rawget(db, key)
        if v == true or (v == nil and default) then return true end
    end
    return false
end

function Modules.LoadEnabled()
    -- Once per character: a takeover from before modules could be opt-in
    -- wrote no switch, so keep that module on (its standalone is off now).
    if not ns.DB.char.optInUpgraded then
        for _, m in ipairs(Modules.list) do
            if m.optIn and m.standalone and rawget(ns.DB.char.migrated, m.standalone)
                and rawget(ns.DB.char.modules, m.key) == nil and rawget(ns.DB.account.modules, m.key) == nil then
                ns.DB.char.modules[m.key] = true
            end
        end
        ns.DB.char.optInUpgraded = true
    end
    for _, m in ipairs(Modules.list) do
        if Modules.IsEnabled(m.key) then
            if m.onOpen then
                Modules.Arm(m.key)
            elseif not Modules.AnyHelperOn(m) then
                Modules.state[m.key] = { status = "ready", reason = "no helper is ticked; loads when you open its settings" }
            else
                Modules.Load(m.key)
            end
        elseif Modules.IsStandaloneEnabled(m) and not Modules.IsSwitched(m.key) then
            Modules.state[m.key] = { status = "standalone", reason = m.standalone .. " is installed and enabled" }
        else
            Modules.state[m.key] = { status = "off" }
        end
    end
end

-- Switch a module on or off, for the account or (forCharacter) just this
-- character. Returns "loaded", "after combat" (loads when combat ends),
-- "reload" (switching off takes effect after /reload),
-- "unchanged", or the module's status ("standalone", "missing", "failed")
-- when switching on did not load it; Modules.state[key].reason says why.
function Modules.SetEnabled(key, on, forCharacter)
    local m = Modules.byKey[key]
    if not m then return "unchanged" end
    if forCharacter then
        ns.DB.char.modules[key] = on
    else
        ns.DB.account.modules[key] = on
        ns.DB.char.modules[key] = nil
    end
    if on then
        if Modules.IsLoaded(key) then return "unchanged" end
        if m.onOpen then
            if Modules.Arm(key) then return "ready" end
            return Modules.state[key] and Modules.state[key].status or "unchanged"
        end
        if InCombatLockdown() then
            -- Loading can create secure frames: wait for combat to end.
            Modules.state[key] = { status = "pending", reason = "loads when combat ends" }
            ns.combat.Run(function()
                if Modules.IsEnabled(key) then
                    Modules.Load(key)
                elseif Modules.state[key] and Modules.state[key].status == "pending" then
                    Modules.state[key] = { status = "off" }
                end
            end, "load:" .. key)
            return "after combat"
        end
        if Modules.Load(key) then return "loaded" end
        return Modules.state[key] and Modules.state[key].status or "unchanged"
    end
    if Modules.IsLoaded(key) then return "reload" end
    Modules.state[key] = { status = "off" }
    return "unchanged"
end

ns.On("ADDON_LOADED", function(_, name)
    if name ~= ns.ADDON then return end
    starting = true
    -- The error keeps the stack where it happened (passed on below).
    local ok, err = xpcall(function()
        ns.DB.Init()
        if ns.OnDBReady then ns.OnDBReady() end
        Modules.LoadEnabled()
    end, function(e)
        local trace = debugstack and debugstack(2) or (debug and debug.traceback and debug.traceback("", 2)) or ""
        return tostring(e) .. "\n" .. trace
    end)
    starting = false -- even after an error, so later loads still report
    -- What the files and the modules' checks reset, in one line.
    if ns.DB.account then ns.DB.ReportRepairs() end
    if not ok then error(err, 0) end
end)

ns.On("PLAYER_LOGOUT", function()
    ns.DB.Prune()
end)
