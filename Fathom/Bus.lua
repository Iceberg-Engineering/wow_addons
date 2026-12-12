-- Fathom core: a tiny publish/subscribe bus so modules never need each other.
--
--   ns.bus.On(event, fn, owner)   fn(owner, ...) with an owner, else fn(event, ...)
--   ns.bus.Off(event, ownerOrFn)  remove that owner's subscriptions (or that fn)
--   ns.bus.Fire(event, ...)
--   ns.bus.FireOwner(owner, event, ...)  only that owner's subscriptions
--
-- Every subscriber runs protected: an error goes to the error handler and the
-- others still run. Subscribers added during a Fire wait for the next one;
-- subscribers removed during a Fire don't run in it.
--
-- Events modules may rely on (both hosts fire these, see DESIGN.md "Host
-- interface"): READY, PROFILE_CHANGED (name), THEME_CHANGED (theme), and
-- LIMITS_CHANGED, fired to one module only (FireOwner; Host:SetLimits).
-- Core-only: SETTINGS_PAGE_ADDED (key), MODULE_LOADED (key, status),
-- EDIT_MODE (true/false), EDIT_SELECT (key, movable: the movable picked in Edit Mode, or nil),
-- LAYOUT_CHANGED (layout name), SIZES_CHANGED (window scale: it was set),
-- TAKEOVER (count: standalone settings were taken over), WHICH_CHANGED (a frame's Fathom.Which choice changed; the settings
-- window refreshes), COLOURBLIND_CHANGED (on: the game's colour-blind mode,
-- ColourBlind.lua).

local _, ns = ...

local bus = {}
ns.bus = bus

local subscribers = {} -- [event] = { { fn, owner }, ... }; replaced, never edited, on Off

function bus.On(event, fn, owner)
    local list = subscribers[event]
    if not list then
        list = {}
        subscribers[event] = list
    end
    list[#list + 1] = { fn = fn, owner = owner }
end

function bus.Off(event, ownerOrFn)
    assert(ownerOrFn ~= nil, "bus.Off needs an owner or a function")
    local list = subscribers[event]
    if not list then return end
    local kept = {}
    for _, sub in ipairs(list) do
        if sub.owner == ownerOrFn or sub.fn == ownerOrFn then
            sub.removed = true
        else
            kept[#kept + 1] = sub
        end
    end
    subscribers[event] = kept
end

local function fire(only, event, ...)
    local list = subscribers[event]
    if not list then return end
    local handler = geterrorhandler()
    for i = 1, #list do
        local sub = list[i]
        if not sub.removed and (only == nil or sub.owner == only) then
            local ok, err
            if sub.owner ~= nil then
                ok, err = pcall(sub.fn, sub.owner, ...)
            else
                ok, err = pcall(sub.fn, event, ...)
            end
            if not ok then handler(err) end
        end
    end
end

function bus.Fire(event, ...)
    fire(nil, event, ...)
end

-- One owner's subscriptions only (a module's host: LIMITS_CHANGED, its
-- redraw after a limit clamped its settings, Host:SetLimits).
function bus.FireOwner(owner, event, ...)
    assert(owner ~= nil, "bus.FireOwner needs an owner")
    fire(owner, event, ...)
end

-- Run fn protected, like a subscriber.
function bus.Call(fn, ...)
    local ok, err = pcall(fn, ...)
    if not ok then geterrorhandler()(err) end
    return ok
end
