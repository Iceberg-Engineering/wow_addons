-- Fettle core: a tiny publish/subscribe bus so modules never need each other.
--
--   ns.bus.On("PROFILE_CHANGED", fn, owner)   fn(owner or event, ...)
--   ns.bus.Off("PROFILE_CHANGED", owner)
--   ns.bus.Fire("PROFILE_CHANGED", ...)
--
-- Core events: PROFILE_CHANGED (name), THEME_CHANGED (theme),
-- MODULE_LOADED (key), EDIT_MODE (true/false), LAYOUT_CHANGED (layout name).

local _, ns = ...

local bus = {}
ns.bus = bus

local subscribers = {} -- [event] = { { fn, owner }, ... }

function bus.On(event, fn, owner)
    local list = subscribers[event]
    if not list then
        list = {}
        subscribers[event] = list
    end
    list[#list + 1] = { fn = fn, owner = owner }
end

function bus.Off(event, owner)
    local list = subscribers[event]
    if not list then return end
    for i = #list, 1, -1 do
        if list[i].owner == owner then table.remove(list, i) end
    end
end

-- Each subscriber runs protected: one broken module never stops the others.
function bus.Fire(event, ...)
    local list = subscribers[event]
    if not list then return end
    local handler = geterrorhandler()
    for i = 1, #list do
        local sub = list[i]
        if sub then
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
