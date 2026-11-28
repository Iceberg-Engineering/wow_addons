-- Fathom_QoL: small quality-of-life helpers (roadmap round 5), each with
-- its own switch. Off until the player switches the part on; at login it
-- loads only while at least one helper is ticked (Fathom/Modules.lua,
-- helpers), so with every helper off it costs nothing until its settings
-- page is opened. Settings are account-wide.
--
-- Files:
--   Setup.lua   the host and the settings
--   Delete.lua  "Type DELETE for me" in the game's delete-item popup (5.4)
--   Coin.lua    a gold coin on the quest reward that sells for the most,
--               and the same said in chat (5.11)
--   CooldownKeys.lua  the key of each spell's action button on the game's
--               cooldown manager (5.14)
--   Page.lua    the settings page

local _, ns = ...

-- The helpers' switches and their defaults come from the core's module
-- list, so the core can tell whether any is on before this module loads.
ns.DEFAULTS = {}
for key, on in pairs(Fathom.Modules.byKey.QoL.helpers) do ns.DEFAULTS[key] = on end

ns.host = Fathom.NewHost("QoL", { defaults = ns.DEFAULTS })
ns.L = ns.host.L

-- Run fn(...) protected: an error goes to the error handler and nothing
-- else stops. Hooks here run right after the game's own code, which must
-- never see an error of ours.
function ns.safe(fn, ...)
    local ok, err = pcall(fn, ...)
    if not ok then
        local handler = geterrorhandler()
        if handler then handler(err) end
    end
    return ok
end
