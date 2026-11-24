-- Standalone Chinwag: the shared standalone host (Shared/Host.lua), keeping
-- the ChinwagDB and ChinwagCharDB saved variables existing players already
-- have. Chinwag.lua fills in and repairs the settings itself.

local _, ns = ...

ns.host = ns.NewStandaloneHost({
    key = "Chat",
    title = "Chinwag",
    scope = "global",
    savedVar = "ChinwagDB",
    charVar = "ChinwagCharDB",
    charRoot = true,
    defaults = ns.DEFAULTS,
})
