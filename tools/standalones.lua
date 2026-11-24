-- Standalone addons built from Fathom modules (see tools/build.lua).
--
-- Each entry:
--   name       the standalone addon (its repo folder holds <name>.toc, a
--              setup file, docs and media)
--   module     the Fathom module folder whose code it ships; leave it out
--              for an addon not ported yet, which then ships its own folder
--   fathomOnly top-level files in the module folder that only make sense
--              inside Fathom
--   shared     files copied into the standalone's Shared/ folder (their
--              file names must differ)
--   fonts      a fonts folder copied into the standalone's media/fonts/
-- The module's media/ folder (logo, dot) is copied into the standalone's
-- media/ too, so media lives once in the repo; the standalone folder keeps
-- only its listing art (never shipped).
return {
    { name = "Chinwag", module = "Fathom_Chat", fathomOnly = { "FathomSetup.lua" }, shared = { "Fathom/Kit.lua", "Fathom/Secret.lua", "Standalone/Host.lua" }, fonts = "Fathom/media/fonts" },
    { name = "Huddle", module = "Fathom_LFG", fathomOnly = { "FathomSetup.lua" }, shared = { "Fathom/Kit.lua", "Fathom/Secret.lua", "Standalone/Host.lua" }, fonts = "Fathom/media/fonts" },
    { name = "Larder", module = "Fathom_Larder", fathomOnly = { "FathomSetup.lua" }, shared = { "Fathom/Kit.lua", "Fathom/Secret.lua", "Standalone/Host.lua" }, fonts = "Fathom/media/fonts" },
    -- Not part of Fathom (Linus, 2026-11-23): ships its own folder as it is.
    { name = "SealBark" },
}
