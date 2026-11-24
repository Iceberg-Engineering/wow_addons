-- The project's name (docs/fathom/DESIGN.md, "Renaming"). tools/rename.lua
-- updates this file; tools/check_name.lua reads it.
--
--   name    the current name, as the core folder and ns.NAME spell it
--   former  names the project had before, newest first. None of them may
--           be left in the tree outside the history the check allows.
return {
    name = "Fathom",
    former = { "Fettle" },
}
