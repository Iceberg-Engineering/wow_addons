-- Standalone Larder: the shared standalone host (Shared/Host.lua), keeping
-- the LarderCharDB saved variable existing players already have.

local _, ns = ...

ns.host = ns.NewStandaloneHost({
    key = "Larder",
    title = "Larder",
    scope = "character",
    charVar = "LarderCharDB",
    defaults = ns.DEFAULTS,
})
