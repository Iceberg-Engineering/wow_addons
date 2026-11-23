-- Standalone Huddle: the shared standalone host (Shared/Host.lua), keeping
-- the HuddleDB saved variable existing players already have. Huddle.lua
-- fills in and repairs the settings itself.

local _, ns = ...

ns.host = ns.NewStandaloneHost({
    key = "LFG",
    title = "Huddle",
    scope = "global",
    savedVar = "HuddleDB",
    defaults = ns.DEFAULTS,
})
