-- Fettle core: taking over from the standalone addons (docs/fettle/DESIGN.md,
-- "Migration from the standalones").
--
-- While standalone Chinwag, Huddle or Larder is enabled, Fettle keeps its matching
-- module off (Modules.lua). WoW only loads a standalone's saved variables
-- while it is enabled, so the takeover runs then: at login Fettle offers it
-- (the prompt is in Fettle_Options, loaded only when there is something to
-- offer); on yes it copies the standalone's settings into Fettle, switches
-- the standalone off for this character only, and the player reloads.
-- Other characters keep the standalone until they take over too, each with
-- their own per-character settings.

local _, ns = ...

local Takeover = {}
ns.Takeover = Takeover

local function copy(v)
    if type(v) ~= "table" then return v end
    local out = {}
    for k, x in pairs(v) do out[k] = copy(x) end
    return out
end

local playerName = ns.AddonCharacter -- the AddOns list's key for this character (Init.lua)

-- Can the module's own addon load on this character? Switched off in the
-- AddOns list is fine (the takeover switches it on); missing, out of date
-- or damaged is not. Returns true, or false and the reason code.
function Takeover.ModuleLoadable(m)
    if not C_AddOns.IsAddOnLoadable then return true end
    -- demandLoaded: modules are load on demand and not loaded yet.
    local ok, why = C_AddOns.IsAddOnLoadable(m.addon, playerName(), true)
    if ok or why == "DISABLED" or why == "DEMAND_LOADED" then return true end
    return false, why
end

-- Switch the module's addon on for this character if it is off, then check
-- again that it can load (it may be both off and out of date). On failure
-- it is switched back off and false returned: the standalone stays.
function Takeover.ReadyModule(m)
    if not Takeover.ModuleLoadable(m) then return false end
    local player = playerName()
    if not player then return false end
    if (C_AddOns.GetAddOnEnableState(m.addon, player) or 0) ~= 0 then return true end
    C_AddOns.EnableAddOn(m.addon, player)
    local ok, why = true, nil
    if C_AddOns.IsAddOnLoadable then ok, why = C_AddOns.IsAddOnLoadable(m.addon, player, true) end
    if ok or why == "DEMAND_LOADED" then return true end
    C_AddOns.DisableAddOn(m.addon, player)
    return false
end

-- Modules whose standalone is running now with its settings loaded (the
-- module itself is then off, whether kept off for the standalone or
-- switched off by the player). all (for /fettle takeover): also ones the
-- player said to keep, and ones taken over before whose standalone was
-- switched on again.
-- A module whose own addon can't load is never offered: taking over would
-- leave the player with neither. It is returned second, with the reason.
function Takeover.Candidates(all)
    local out, blocked = {}, {}
    for _, m in ipairs(ns.Modules.list) do
        if m.savedVar and C_AddOns.IsAddOnLoaded(m.standalone)
            and (all or not (rawget(ns.DB.char.migrated, m.standalone) or rawget(ns.DB.char.declined, m.standalone))) then
            local ok, why = Takeover.ModuleLoadable(m)
            if ok then
                out[#out + 1] = m
            else
                blocked[#blocked + 1] = { module = m, why = why }
            end
        end
    end
    return out, blocked
end

-- Copy a standalone's settings into Fettle. The standalone host keeps its
-- data (history, caches) under "data" in the character table, or in the
-- account table when there is none. Character data goes to the module's
-- data table; account-wide data has no place in Fettle (no module uses it
-- today) and is left behind.
-- Account-wide settings that Fettle already has (another character took
-- over first) are kept. Returns true, or false and a reason.
function Takeover.Copy(m)
    local source = _G[m.savedVar]
    if type(source) ~= "table" then return false, m.standalone .. " has no saved settings" end
    local parent = m.scope == "global" and ns.DB.account.global or ns.DB.char.char
    local existing = rawget(parent, m.key)
    if not (m.scope == "global" and type(existing) == "table" and next(existing)) then
        local settings = {}
        for k, v in pairs(source) do
            if k ~= "data" then settings[k] = copy(v) end
        end
        rawset(parent, m.key, settings)
    end
    if m.scope == "character" and type(source.data) == "table" then
        rawset(ns.DB.char.data, m.key, copy(source.data))
    end
    -- The character table, copied whole (Chinwag keeps its history at the
    -- top of it); like the account copy, what Fettle already has stays.
    if m.charVar and type(_G[m.charVar]) == "table" then
        local have = rawget(ns.DB.char.data, m.key)
        if not (type(have) == "table" and next(have)) then
            rawset(ns.DB.char.data, m.key, copy(_G[m.charVar]))
        end
    end
    return true
end

-- Take over the given modules: copy, switch the standalone off for this
-- character, make sure the module is on. Out of combat only. Returns how
-- many were taken over; a reload finishes the job.
function Takeover.Run(list)
    if InCombatLockdown() then return 0 end
    -- Saved settings held (see DB migrations): the standalone would be
    -- switched off for good while the copied settings were thrown away.
    if ns.DB.Held() then return 0 end
    local done = 0
    for _, m in ipairs(list) do
        if Takeover.ReadyModule(m) and Takeover.Copy(m) then
            -- Never without a character: that would switch it off for all.
            local who = playerName()
            if who then C_AddOns.DisableAddOn(m.standalone, who) end
            -- A standalone the player had switched off in itself (/chinwag
            -- off) stays off: its settings come along, the module isn't on.
            local source = _G[m.savedVar]
            local wasOff = type(source) == "table" and source.enabled == false
            if not wasOff and not ns.Modules.IsEnabled(m.key) then ns.DB.char.modules[m.key] = true end
            ns.DB.char.migrated[m.standalone] = true
            ns.DB.char.declined[m.standalone] = nil
            done = done + 1
        end
    end
    if done > 0 then ns.bus.Fire("TAKEOVER", done) end
    return done
end

-- The player wants to keep these standalones: stop asking on this character.
function Takeover.Decline(list)
    for _, m in ipairs(list) do ns.DB.char.declined[m.standalone] = true end
end

-- Show the prompt (loads Fettle_Options). all: also ones declined before.
function Takeover.Offer(all)
    if ns.DB.Held() then
        if all then
            ns.Print("can't take over this session: saved settings can't be saved right now (see the message at login).")
        end
        return all
    end
    local list, blocked = Takeover.Candidates(all)
    if all then
        for _, b in ipairs(blocked) do
            ns.Print(("can't take over %s yet: %s's %s part can't load (%s)."):format(b.module.standalone,
                ns.NAME, b.module.title, ns.Modules.Reason(b.why)))
        end
    end
    if #list == 0 then return #blocked > 0 end
    ns.combat.Run(function()
        if not ns.ShowTakeover then C_AddOns.LoadAddOn("Fettle_Options") end
        if ns.ShowTakeover then
            ns.ShowTakeover(list)
        else
            ns.Print(ns.L["can't show the takeover prompt: {name} Options is switched off or missing in the AddOns list."])
        end
    end, "takeover")
    return true
end

-- A few seconds after login, once the loading screen and other addons'
-- greetings are out of the way.
ns.On("PLAYER_LOGIN", function()
    C_Timer.After(3, function() Takeover.Offer(false) end)
end)

ns.AddCommand("takeover", "/fettle takeover", "offer again to move standalone Chinwag, Huddle and Larder into {name}", function()
    if not Takeover.Offer(true) then
        ns.Print("nothing to take over: standalone Chinwag, Huddle and Larder aren't running on this character.")
    end
end)
