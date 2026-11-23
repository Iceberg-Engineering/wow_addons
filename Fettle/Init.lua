-- Fettle core: namespace and a single event frame.
--
-- Fettle is a working name (docs/fettle/DESIGN.md, "Renaming"): display text
-- uses ns.NAME, never the literal.

local addonName, ns = ...

_G.Fettle = ns -- the one global; modules reach the core through it
ns.NAME = "Fettle"
ns.ADDON = addonName
ns.VERSION = C_AddOns.GetAddOnMetadata(addonName, "Version") or "dev"

-- One frame for every core event. Handlers: ns.On(event, fn); fn(event, ...).
local handlers = {}
local frame = CreateFrame("Frame")
ns.eventFrame = frame

function ns.On(event, fn)
    local list = handlers[event]
    if not list then
        list = {}
        handlers[event] = list
        frame:RegisterEvent(event)
    end
    list[#list + 1] = fn
end

-- Each handler runs protected: an error goes to the error handler and the
-- other handlers for the event still run (as with bus subscribers).
frame:SetScript("OnEvent", function(_, event, ...)
    local list = handlers[event]
    if not list then return end
    for i = 1, #list do
        local ok, err = pcall(list[i], event, ...)
        if not ok then geterrorhandler()(err) end
    end
end)

-- Chat output with the addon's colour.
function ns.Print(...)
    print("|cffff8000" .. ns.NAME .. "|r:", ...)
end

-- Key binding labels (Bindings.xml).
BINDING_HEADER_FETTLE = ns.NAME
BINDING_NAME_FETTLE_LFG_TOGGLE = "Open or close the group finder (LFG module)"
