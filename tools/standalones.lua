-- Standalone addons built from Fettle modules (see tools/build.lua).
--
-- Each entry:
--   name       the standalone addon (its repo folder holds <name>.toc, a
--              setup file, docs and media)
--   module     the Fettle module folder whose code it ships; leave it out
--              for an addon not ported yet, which then ships its own folder
--   fettleOnly top-level files in the module folder that only make sense
--              inside Fettle
--   shared     files copied into the standalone's Shared/ folder (their
--              file names must differ)
--   fonts      a fonts folder copied into the standalone's media/fonts/
-- The module's media/ folder (logo, dot) is copied into the standalone's
-- media/ too, so media lives once in the repo; the standalone folder keeps
-- only its listing art (never shipped).
return {
    { name = "Chinwag", module = "Fettle_Chat", fettleOnly = { "FettleSetup.lua" }, shared = { "Fettle/Kit.lua", "Fettle/Secret.lua", "Standalone/Host.lua" }, fonts = "Fettle/media/fonts" },
    { name = "Huddle", module = "Fettle_LFG", fettleOnly = { "FettleSetup.lua" }, shared = { "Fettle/Kit.lua", "Fettle/Secret.lua", "Standalone/Host.lua" }, fonts = "Fettle/media/fonts" },
    { name = "Larder", module = "Fettle_Larder", fettleOnly = { "FettleSetup.lua" }, shared = { "Fettle/Kit.lua", "Fettle/Secret.lua", "Standalone/Host.lua" }, fonts = "Fettle/media/fonts" },
    -- Not part of Fettle (Linus, 2026-11-23): ships its own folder as it is.
    { name = "SealBark" },
}
