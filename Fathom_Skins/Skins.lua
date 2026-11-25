-- Fathom_Skins: the skin registry. A skin is one small entry:
--
--   ns.Skins.Register({
--       id = "tracker",                    -- its settings table (ns.DEFAULTS[id] = { enabled = true, ... })
--       tab = L["Quest tracker"],          -- its tab on the Skins page
--       label = L["..."], tip = L["..."],  -- its on/off switch
--       switch = false,                    -- optional: no switch on the page (the
--                                          -- skin's own choices keep enabled:
--                                          -- its Sync writes settings.enabled
--                                          -- and refreshes, as Alerts.lua does)
--       notes = { L["..."] },              -- whole sentences under the switch (optional)
--       options = { ... },                 -- more settings entries on its tab (optional;
--                                          -- needsSkin = true greys one out while
--                                          -- the skin is off, Which.Needs)
--       addon = "Blizzard_ObjectiveTracker", -- the ADDON_LOADED name (or a list of
--                                          -- names) it waits for, nil when the
--                                          -- game always loads its target
--       IsLoaded = function() end,         -- is the game's frame there now?
--       Apply = function(skin, style) end, -- restyle (again): runs when switched
--                                          -- on, when its target loads, and on
--                                          -- theme and profile changes
--       Restore = function(skin, style) end, -- optional: anything style:RestoreAll
--                                          -- doesn't undo (it runs after this)
--       Sync = function(skin) end,         -- optional: settings of the skin's entry
--                                          -- that work whether its theme is on or
--                                          -- off (the world map's coordinates);
--                                          -- runs after every refresh, out of
--                                          -- combat, once the target is loaded
--   })
--
-- The registry switches each skin on and off from its settings, waits for
-- a load-on-demand target's ADDON_LOADED, restyles on THEME_CHANGED and
-- PROFILE_CHANGED, and runs Apply and Restore out of combat. A skin's
-- hooks go through Skins.Hook and Skins.HookScript: secure hooks, set once,
-- that do nothing while the skin is off and never let an error reach the
-- game's code.

local _, ns = ...
local host = ns.host

local Skins = { list = {}, byId = {} }
ns.Skins = Skins

function Skins.Register(skin)
    assert(type(skin.id) == "string" and ns.DEFAULTS[skin.id], "a skin needs an id with defaults in Setup.lua")
    assert(not Skins.byId[skin.id], "skin registered twice: " .. skin.id)
    skin.style = ns.NewStyle(skin.id, skin, function() Skins.Refresh(skin) end)
    skin.active = false
    Skins.list[#Skins.list + 1] = skin
    Skins.byId[skin.id] = skin
    return skin
end

-- The skin's settings in the active profile.
function Skins.Settings(skin)
    return host:GetDB()[skin.id]
end

function Skins.IsOn(skin)
    local s = Skins.Settings(skin)
    return type(s) == "table" and s.enabled == true
end

local function loaded(skin)
    local ok, yes = pcall(skin.IsLoaded, skin)
    return ok and yes and true or false
end

-- Bring one skin in line with its setting, now if out of combat, else when
-- combat ends (one queued call per skin; it looks again when it runs).
local function sync(skin)
    local here = loaded(skin)
    if Skins.IsOn(skin) then
        if here then
            skin.active = true
            ns.safe(skin.Apply, skin, skin.style)
        end
    elseif skin.active then
        skin.active = false
        if skin.Restore then ns.safe(skin.Restore, skin, skin.style) end
        skin.style:RestoreAll()
        -- With "Use these fonts for the game's text too" on, the game's
        -- font objects the skin gave back take Fathom's fonts again.
        local G = Fathom.GameFonts
        if G and G.IsOn() then G.Apply() end
    end
    if skin.Sync and here then ns.safe(skin.Sync, skin) end
end

-- One sync closure and queue key per skin, made once: a refresh asked for
-- again (in combat, each addon loading) builds nothing new.
local syncers, syncKeys = {}, {}
function Skins.Refresh(skin)
    local run = syncers[skin]
    if not run then
        run = function() sync(skin) end
        syncers[skin], syncKeys[skin] = run, "skin." .. skin.id
    end
    host:RunOutOfCombat(run, syncKeys[skin])
end

function Skins.RefreshAll()
    for _, skin in ipairs(Skins.list) do Skins.Refresh(skin) end
end

-- hooksecurefunc(tbl, method, fn), once per skin, table and method. fn
-- runs only while the skin is on, protected. Returns false when there is
-- no such function to hook.
local hooks = {} -- [skin id .. method] = { [tbl] = true }
function Skins.Hook(skin, tbl, method, fn)
    if type(tbl) ~= "table" or type(tbl[method]) ~= "function" then return false end
    local key = skin.id .. "." .. method
    hooks[key] = hooks[key] or setmetatable({}, { __mode = "k" })
    if hooks[key][tbl] then return true end
    hooks[key][tbl] = true
    hooksecurefunc(tbl, method, function(...)
        if skin.active then ns.safe(fn, ...) end
    end)
    return true
end

-- The same for a global function (QuestWatch_Update).
function Skins.HookGlobal(skin, name, fn)
    if type(_G[name]) ~= "function" then return false end
    local key = skin.id .. ".global." .. name
    if hooks[key] then return true end
    hooks[key] = true
    hooksecurefunc(name, function(...)
        if skin.active then ns.safe(fn, ...) end
    end)
    return true
end

-- obj:HookScript(script, fn), once, the same way.
function Skins.HookScript(skin, obj, script, fn)
    if type(obj) ~= "table" or type(obj.HookScript) ~= "function" then return false end
    local key = skin.id .. ".script." .. script
    hooks[key] = hooks[key] or setmetatable({}, { __mode = "k" })
    if hooks[key][obj] then return true end
    hooks[key][obj] = true
    obj:HookScript(script, function(...)
        if skin.active then ns.safe(fn, ...) end
    end)
    return true
end

-- A load-on-demand target: apply when its addon loads.
local function waitsFor(skin, name)
    local a = skin.addon
    if type(a) == "string" then return a == name end
    if type(a) == "table" then
        for _, n in ipairs(a) do if n == name then return true end end
    end
    return false
end

local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:SetScript("OnEvent", function(_, _, name)
    for _, skin in ipairs(Skins.list) do
        if waitsFor(skin, name) then Skins.Refresh(skin) end
    end
end)

-- THEME_CHANGED always comes out of combat; a profile switch can turn
-- skins on or off.
host:On("THEME_CHANGED", function() Skins.RefreshAll() end)
host:On("PROFILE_CHANGED", function() Skins.RefreshAll() end)
