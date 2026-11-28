-- Standalone Hubbub: the shared standalone host (Shared/Host.lua), keeping
-- the HubbubDB and HubbubCharDB saved variables existing players already
-- have. Hubbub.lua fills in and repairs the settings itself.

local _, ns = ...

ns.host = ns.NewStandaloneHost({
    key = "Chat",
    title = "Hubbub",
    scope = "global",
    savedVar = "HubbubDB",
    charVar = "HubbubCharDB",
    charRoot = true,
    defaults = ns.DEFAULTS,
})
