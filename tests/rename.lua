-- Tests for tools/rename.lua and tools/check_name.lua on a throwaway copy
-- of the whole tree (docs/fathom/DESIGN.md, "Renaming"). About 4 s.
--   lua5.1 tests/rename.lua
-- The full proof, by hand before the rename PR: rename a copy and run
-- lua5.1 tools/check.lua in it (DESIGN says how).
local R = dofile("tools/renaming.lua")
local config = dofile(R.NAME_FILE)
local OLD = config.name

-- Two scratch names the tree doesn't hold yet (the tool refuses a name it
-- holds), written in pieces so this file doesn't hold them either.
local text = {}
for _, path in ipairs(R.files(".")) do
    local s = R.read(path) or ""
    if not R.isBinary(s) then text[#text + 1] = path:lower() .. "\n" .. s:lower() end
end
text = table.concat(text, "\n")
local scratch = {}
for _, name in ipairs({ "Qv" .. "rok", "Zx" .. "ombe", "Yq" .. "uill", "Wp" .. "ent", "Vk" .. "ary" }) do
    if not text:find(name:lower(), 1, true) and name ~= OLD then scratch[#scratch + 1] = name end
end
assert(#scratch >= 2, "no scratch names left")
local NEW, NEXT = scratch[1], scratch[2]
local old, new, nextName = OLD:lower(), NEW:lower(), NEXT:lower()

local failures, passes = 0, 0
local function check(cond, msg)
    if cond then passes = passes + 1 else failures = failures + 1; io.write("FAIL: " .. msg .. "\n") end
end
local function run(cmd)
    local p = io.popen(cmd .. " 2>&1; echo \"exit=$?\"")
    local out = p:read("*a"); p:close()
    return out, tonumber(out:match("exit=(%d+)%s*$"))
end
local function write(path, s)
    os.execute("mkdir -p " .. R.quote(path:match("^(.*)/[^/]+$")))
    local f = assert(io.open(path, "wb")); f:write(s); f:close()
end
local function exists(path)
    local f = io.open(path, "rb")
    if f then f:close() end
    return f ~= nil
end

-- The copy: every file of the project, without .git.
local root = os.tmpname(); os.remove(root)
local list = os.tmpname()
do
    local f = assert(io.open(list, "w"))
    for _, path in ipairs(R.files(".")) do f:write(path, "\n") end
    f:close()
end
local out, code = run("mkdir -p " .. R.quote(root) .. " && tar -cf - -T " .. R.quote(list) .. " | tar -xf - -C " .. R.quote(root))
os.remove(list)
check(code == 0, "copy the tree: " .. out)
local IN = "cd " .. R.quote(root) .. " && lua5.1 "
local function read(path) return R.read(root .. "/" .. path) or "" end

-- History the rename must leave alone, and live text it must change.
write(root .. "/Zhistory/CHANGELOG.md", table.concat({
    "# Zhistory changelog", "", "## 0.2.0 (unreleased)", "", "- Now part of " .. OLD .. ".", "",
    "## 0.1.0 (2026-01-01)", "", "- Works with " .. OLD .. " and /" .. old .. ".", "" }, "\n"))
write(root .. "/docs/" .. old .. "/reviews/round9.md", "# " .. OLD .. " round 9 review\n")
write(root .. "/Zhistory/notes.txt", "kept: " .. OLD .. " -- " .. R.MARKER .. "\nlive: " .. OLD .. "\n")

-- Today's tree passes the name check.
out, code = run(IN .. "tools/check_name.lua")
check(code == 0, "the name check passes before a rename: " .. out)

-- Refused: a wrong old name; a bad new name; one that contains the old.
out, code = run(IN .. "tools/rename.lua Wrong " .. NEW)
check(code ~= 0 and out:find("says the name is " .. OLD, 1, true), "a wrong old name is refused: " .. out)
for _, bad in ipairs({ "my_name", NEW .. "9", NEW:upper(), new }) do
    out, code = run(IN .. "tools/rename.lua " .. OLD .. " " .. bad .. " --dry-run")
    check(code ~= 0 and out:find("capitalised word", 1, true), bad .. " is refused: " .. out)
end
out, code = run(IN .. "tools/rename.lua " .. OLD .. " " .. OLD .. "Kit --dry-run")
check(code ~= 0 and out:find("contain the old", 1, true), "a new name holding the old is refused: " .. out)
-- A name the tree already holds: a later rename would rewrite those places
-- too (Lard -> X turns Larder/ into Xer/).
for _, taken in ipairs({ "Lard", "Hud", "Chin", "Seal", "Bar", "Map", "Larder" }) do
    out, code = run(IN .. "tools/rename.lua " .. OLD .. " " .. taken .. " --dry-run")
    check(code ~= 0 and out:find("is already in the tree", 1, true), taken .. " is refused (already in the tree): " .. out:sub(1, 200))
end
out, code = run(IN .. "tools/rename.lua " .. OLD .. " Lard --dry-run --force")
check(code == 0 and out:find("dry run", 1, true), "--force allows it: " .. out:sub(1, 200))
-- A symbolic link is never read or written through.
os.execute("ln -s ../Zhistory/notes.txt " .. R.quote(root .. "/" .. OLD .. "/link.txt"))
out, code = run(IN .. "tools/rename.lua " .. OLD .. " " .. NEW .. " --dry-run")
check(code ~= 0 and out:find("symbolic links", 1, true) and out:find(OLD .. "/link.txt", 1, true), "a symbolic link is refused: " .. out)
os.remove(root .. "/" .. OLD .. "/link.txt")
-- A git checkout with uncommitted changes is refused (not a dry run).
out, code = run("cd " .. R.quote(root) .. " && git init -q . && lua5.1 tools/rename.lua " .. OLD .. " " .. NEW)
check(code ~= 0 and out:find("uncommitted changes", 1, true), "a dirty checkout is refused: " .. out:sub(1, 200))
os.execute("rm -rf " .. R.quote(root .. "/.git"))
check(exists(root .. "/" .. OLD .. "/" .. OLD .. ".toc"), "and nothing was written")

-- A dry run writes nothing.
out, code = run(IN .. "tools/rename.lua " .. OLD .. " " .. NEW .. " --dry-run")
check(code == 0 and out:find("dry run", 1, true), "dry run succeeds: " .. out)
check(out:find(OLD .. "/ -> " .. NEW .. "/", 1, true), "dry run lists the core folder move")
check(exists(root .. "/" .. OLD .. "/" .. OLD .. ".toc") and not exists(root .. "/" .. NEW), "dry run moved nothing")

-- The rename, without --migrate: nothing of the old saved variables kept.
out, code = run(IN .. "tools/rename.lua " .. OLD .. " " .. NEW)
check(code == 0, "rename succeeds: " .. out)
check(out:find("not kept (no --migrate)", 1, true), "the summary says settings aren't kept")
check(not exists(root .. "/" .. OLD .. "/" .. OLD .. ".toc"), "the old core folder is gone")
local toc = read(NEW .. "/" .. NEW .. ".toc")
check(toc:find("## Title: " .. NEW .. "\n", 1, true), "the core TOC has the new title")
check(toc:find("\n## SavedVariables: " .. NEW .. "DB\n", 1, true), "the core TOC declares only the new account variable")
check(toc:find("\n## SavedVariablesPerCharacter: " .. NEW .. "CharDB\n", 1, true), "and only the new character one")
check(read(NEW .. "/DB.lua"):find("DB.FORMER_NAMES = {} -- " .. R.MARKER, 1, true), "the core lists no former name")
check(read(NEW .. "/Init.lua"):find('ns.NAME = "' .. NEW .. '"', 1, true), "ns.NAME is the new name")
check(exists(root .. "/docs/" .. new .. "/DESIGN.md") and exists(root .. "/tests/" .. new .. "/core.lua"), "docs and tests folders moved")
check(exists(root .. "/" .. NEW .. "_Chat/" .. NEW .. "Setup.lua"), "files named after the project are renamed")
local renamed = dofile(root .. "/" .. R.NAME_FILE)
check(renamed.name == NEW and renamed.former[1] == OLD, "tools/name.lua has the new name and the former one")
local log = read("Zhistory/CHANGELOG.md")
check(log:find("Now part of " .. NEW .. ".", 1, true), "an unreleased changelog entry is rewritten")
check(log:find("Works with " .. OLD .. " and /" .. old .. ".", 1, true), "a released changelog entry is history")
check(read("docs/" .. new .. "/reviews/round9.md") == "# " .. OLD .. " round 9 review\n", "a review report is history (moved, not rewritten)")
local notes = read("Zhistory/notes.txt")
check(notes:find("kept: " .. OLD, 1, true) and notes:find("live: " .. NEW, 1, true), "a marked line is kept, the next one rewritten")
check(read("Larder/Larder.toc") == R.read("Larder/Larder.toc") and exists(root .. "/Larder/Larder.toc"), "a standalone that doesn't name the project is untouched")
check(not read(".luacheckrc"):find(OLD, 1, true) and not read("tools/build.lua"):find(OLD, 1, true), "tools are rewritten")

-- The renamed copy passes the name check; a leftover old name fails it.
out, code = run(IN .. "tools/check_name.lua")
check(code == 0, "the name check passes after the rename: " .. out)
write(root .. "/" .. NEW .. "/Leftover.lua", "-- still says " .. old .. "\n")
out, code = run(IN .. "tools/check_name.lua")
check(code ~= 0 and out:find(NEW .. "/Leftover.lua:1: still says " .. old, 1, true), "a leftover old name fails the check: " .. out)
os.remove(root .. "/" .. NEW .. "/Leftover.lua")
write(root .. "/" .. NEW .. "/Spelled.lua", 'print("Open ' .. NEW .. ' now", "' .. NEW .. '.Field is fine")\n')
out, code = run(IN .. "tools/check_name.lua")
check(code ~= 0 and out:find(NEW .. "/Spelled.lua:1:", 1, true), "the name spelled in a string fails the check: " .. out)
check(not out:find("Field is fine", 1, true), "but the namespace in a message doesn't: " .. out)
os.remove(root .. "/" .. NEW .. "/Spelled.lua")
-- The name at the end of a string, and as the whole string.
write(root .. "/" .. NEW .. "/Spelled.lua", table.concat({
    'print("Welcome to ' .. NEW .. '")', 'print("' .. NEW .. '")', 'print("' .. NEW .. '.Field: fine")', "" }, "\n"))
out, code = run(IN .. "tools/check_name.lua")
check(code ~= 0 and out:find(NEW .. "/Spelled.lua:1:", 1, true), "the name ending a string fails the check: " .. out)
check(out:find(NEW .. "/Spelled.lua:2:", 1, true), "the name as the whole string fails the check: " .. out)
check(not out:find(NEW .. "/Spelled.lua:3:", 1, true), "the namespace before a colon doesn't: " .. out)
os.remove(root .. "/" .. NEW .. "/Spelled.lua")

-- A second rename, with --migrate: the old saved variables move on login.
out, code = run(IN .. "tools/rename.lua " .. NEW .. " " .. NEXT .. " --migrate")
check(code == 0, "a second rename with --migrate succeeds: " .. out)
toc = read(NEXT .. "/" .. NEXT .. ".toc")
check(toc:find("\n## SavedVariables: " .. NEXT .. "DB, " .. NEW .. "DB\n", 1, true), "the core TOC keeps the old account variable: " .. toc:sub(1, 300))
check(toc:find("\n## SavedVariablesPerCharacter: " .. NEXT .. "CharDB, " .. NEW .. "CharDB\n", 1, true), "and the old character one")
check(read(NEXT .. "/DB.lua"):find('DB.FORMER_NAMES = { "' .. NEW .. '" }', 1, true), "the core lists the former name")
renamed = dofile(root .. "/" .. R.NAME_FILE)
check(renamed.name == NEXT and renamed.former[1] == NEW and renamed.former[2] == OLD, "tools/name.lua lists both former names, newest first")
out, code = run(IN .. "tools/check_name.lua")
check(code == 0, "the name check passes after the second rename: " .. out)
write(root .. "/adopt_test.lua", ([[
local T = dofile("tests/lib/wow.lua")
local old = { version = 3, windowScale = 1.25 }
T.world.sv.%sDB = old
T.loadAddon("%s")
T.check(%sDB == old, "old settings moved to the new name")
T.check(rawget(_G, "%sDB") == nil, "old variable cleared")
T.done("adopt")
]]):format(NEW, NEXT, NEXT, NEW))
out, code = run(IN .. "adopt_test.lua")
check(code == 0, "the renamed core adopts the old saved variables: " .. out)

-- One suite of the renamed tree still runs.
out, code = run(IN .. "tests/" .. nextName .. "/core.lua")
check(code == 0, "a renamed suite passes: " .. out:sub(-300))

os.execute("rm -rf " .. R.quote(root))
print(("rename: %d passed, %d failed"):format(passes, failures))
if failures > 0 or passes == 0 then os.exit(1) end
