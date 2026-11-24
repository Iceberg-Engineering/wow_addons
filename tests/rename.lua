-- Tests for tools/rename.lua and tools/check_name.lua on a throwaway copy
-- of the whole tree (docs/fettle/DESIGN.md, "Renaming"). About 3 s.
--   lua5.1 tests/rename.lua
-- The full proof, by hand before the rename PR: rename a copy and run
-- lua5.1 tools/check.lua in it (DESIGN says how).
local R = dofile("tools/renaming.lua")
local config = dofile(R.NAME_FILE)
local OLD = config.name
-- A scratch name that isn't this one (this suite also runs in a renamed copy).
local NEW = OLD == "Zzname" and "Qqname" or "Zzname"
local old, new = OLD:lower(), NEW:lower()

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

-- History the rename must leave alone, and live text it must change.
write(root .. "/Zhistory/CHANGELOG.md", table.concat({
    "# Zhistory changelog", "", "## 0.2.0 (unreleased)", "", "- Now part of " .. OLD .. ".", "",
    "## 0.1.0 (2026-01-01)", "", "- Works with " .. OLD .. " and /" .. old .. ".", "" }, "\n"))
write(root .. "/docs/" .. old .. "/reviews/round9.md", "# " .. OLD .. " round 9 review\n")
write(root .. "/Zhistory/notes.txt", "kept: " .. OLD .. " -- " .. R.MARKER .. "\nlive: " .. OLD .. "\n")

-- Today's tree passes the name check.
out, code = run(IN .. "tools/check_name.lua")
check(code == 0, "the name check passes before a rename: " .. out)

-- Refused: a wrong old name, a bad new name, one that contains the old.
out, code = run(IN .. "tools/rename.lua Wrong " .. NEW)
check(code ~= 0 and out:find("says the name is " .. OLD, 1, true), "a wrong old name is refused: " .. out)
out, code = run(IN .. "tools/rename.lua " .. OLD .. " my_name")
check(code ~= 0 and out:find("capitalised word", 1, true), "a new name with _ is refused: " .. out)
out, code = run(IN .. "tools/rename.lua " .. OLD .. " " .. OLD .. "X")
check(code ~= 0 and out:find("contain the old", 1, true), "a new name holding the old is refused: " .. out)
out, code = run(IN .. "tools/rename.lua " .. OLD .. " Larder")
check(code ~= 0 and out:find("already exists", 1, true), "a name whose folder exists is refused: " .. out)

-- A dry run writes nothing.
out, code = run(IN .. "tools/rename.lua " .. OLD .. " " .. NEW .. " --dry-run")
check(code == 0 and out:find("dry run", 1, true), "dry run succeeds: " .. out)
check(out:find(OLD .. "/ -> " .. NEW .. "/", 1, true), "dry run lists the core folder move")
check(exists(root .. "/" .. OLD .. "/" .. OLD .. ".toc") and not exists(root .. "/" .. NEW), "dry run moved nothing")

-- The rename.
out, code = run(IN .. "tools/rename.lua " .. OLD .. " " .. NEW)
check(code == 0, "rename succeeds: " .. out)
local function read(path) return R.read(root .. "/" .. path) or "" end
check(not exists(root .. "/" .. OLD .. "/" .. OLD .. ".toc"), "the old core folder is gone")
local toc = read(NEW .. "/" .. NEW .. ".toc")
check(toc:find("## Title: " .. NEW .. "\n", 1, true), "the core TOC has the new title")
-- (Names from earlier renames stay on these lines too.)
local account = toc:match("\n## SavedVariables: ([^\n]*)") or ""
local char = toc:match("\n## SavedVariablesPerCharacter: ([^\n]*)") or ""
check(account:find("^" .. NEW .. "DB, ") and (account .. ","):find(", " .. OLD .. "DB,", 1, true),
    "the core TOC keeps the old account variable: " .. account)
check(char:find("^" .. NEW .. "CharDB, ") and (char .. ","):find(", " .. OLD .. "CharDB,", 1, true),
    "and the old character one: " .. char)
check(read(NEW .. "/DB.lua"):find('DB.FORMER_NAMES = { "' .. OLD .. '"', 1, true), "the core lists the former name first")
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
check(read("Chinwag/Chinwag.toc") == R.read("Chinwag/Chinwag.toc"), "a standalone that doesn't name the project is untouched")
check(not read(".luacheckrc"):find(OLD, 1, true) and not read("tools/build.lua"):find(OLD, 1, true), "tools are rewritten")

-- The renamed copy passes the name check; a leftover old name fails it.
out, code = run(IN .. "tools/check_name.lua")
check(code == 0, "the name check passes after the rename: " .. out)
write(root .. "/" .. NEW .. "/Leftover.lua", "-- still says " .. old .. "\n")
out, code = run(IN .. "tools/check_name.lua")
check(code ~= 0 and out:find(NEW .. "/Leftover.lua:1: still says " .. old, 1, true), "a leftover old name fails the check: " .. out)
os.remove(root .. "/" .. NEW .. "/Leftover.lua")
write(root .. "/" .. NEW .. "/Spelled.lua", 'print("Open ' .. NEW .. ' now")\n')
out, code = run(IN .. "tools/check_name.lua")
check(code ~= 0 and out:find(NEW .. "/Spelled.lua:1:", 1, true), "the name spelled in a string fails the check: " .. out)
os.remove(root .. "/" .. NEW .. "/Spelled.lua")

-- The renamed core moves the old saved settings on the first login.
write(root .. "/adopt_test.lua", ([[
local T = dofile("tests/lib/wow.lua")
local old = { version = 3, windowScale = 1.25 }
T.world.sv.%sDB = old
T.loadAddon("%s")
T.check(%sDB == old, "old settings moved to the new name")
T.check(rawget(_G, "%sDB") == nil, "old variable cleared")
T.done("adopt")
]]):format(OLD, NEW, NEW, OLD))
out, code = run(IN .. "adopt_test.lua")
check(code == 0, "the renamed core adopts the old saved variables: " .. out)

-- One suite of the renamed tree still runs.
out, code = run(IN .. "tests/" .. new .. "/core.lua")
check(code == 0, "a renamed suite passes: " .. out:sub(-300))

os.execute("rm -rf " .. R.quote(root))
print(("rename: %d passed, %d failed"):format(passes, failures))
if failures > 0 or passes == 0 then os.exit(1) end
