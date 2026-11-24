-- Rename the project in one step (docs/fathom/DESIGN.md, "Renaming"). Run
-- from anywhere with Lua 5.1:
--
--   lua5.1 tools/rename.lua <Old> <New> [--dry-run] [--migrate] [--force]
--
-- <Old> is the current name (tools/name.lua); <New> a capitalised word of
-- letters ("Name", or "NameKit"). In every live file it rewrites the three
-- spellings (Old, old, OLD to New, new, NEW) as plain substrings, with no
-- word boundaries: folder and file names (the addon folders, docs/<old>/,
-- tests/<old>/, <Old>Setup.lua), TOC titles and dependencies, saved
-- variables, slash commands, the global namespace, frame and binding names,
-- tools, CI, tests, docs and text. Then it records <Old> as a former name in
-- tools/name.lua, so tools/check_name.lua (part of tools/check.lua) fails on
-- any old name left behind.
--
-- Because replacement has no word boundaries, the new name must not appear
-- anywhere yet (in any spelling, in a live file or path): a later rename
-- would rewrite those too (Lard -> X would turn Larder/ into Xer/). The tool
-- refuses, as it does a git checkout with uncommitted changes or any
-- symbolic link; --force skips the first two refusals.
--
-- Left alone (history, see tools/renaming.lua): .git, review reports
-- (reviews/ folders), every CHANGELOG.md from its first dated release
-- heading down, lines marked "rename: keep", and files that aren't text.
-- The standalone addons are rewritten only where they name the project.
--
-- --migrate keeps saved settings: the core TOC keeps declaring the old saved
-- variables next to the new ones, and the core's DB.FORMER_NAMES gets <Old>,
-- so the first login moves <Old>DB and <Old>CharDB into the new names once
-- (DB.Adopt). The game reads a saved file named after the addon folder, so
-- this works only once the old files are copied to the new name; the
-- summary says how. Without it, nothing of the old saved variables is kept.
--
-- --dry-run prints the same summary and changes nothing. Everything is
-- planned before anything is written, but a failure while writing (a full
-- disk) can leave the tree half renamed: run it on a clean checkout, and
-- git checkout . && git clean -fd undoes it.

local script = arg and arg[0] or "tools/rename.lua"
local tools = script:match("^(.*/)") or "./"
local R = dofile(tools .. "renaming.lua")
local root = R.root(script)

local function fail(msg)
    io.stderr:write("rename: " .. msg .. "\n")
    os.exit(1)
end

local positional, dryRun, migrate, force = {}, false, false, false
for _, a in ipairs(arg or {}) do
    if a == "--dry-run" then
        dryRun = true
    elseif a == "--migrate" then
        migrate = true
    elseif a == "--force" then
        force = true
    elseif a:sub(1, 2) == "--" then
        fail("unknown option " .. a)
    else
        positional[#positional + 1] = a
    end
end
local OLD, NEW = positional[1], positional[2]
if not OLD or not NEW or positional[3] then
    fail("usage: lua5.1 tools/rename.lua <Old> <New> [--dry-run] [--migrate] [--force]")
end

local nameFile = R.read(root .. "/" .. R.NAME_FILE)
if not nameFile then fail("can't find " .. R.NAME_FILE .. " (run it from the repo)") end
local config = dofile(root .. "/" .. R.NAME_FILE)
if OLD ~= config.name then
    fail(("%s says the name is %s, not %s"):format(R.NAME_FILE, tostring(config.name), OLD))
end
if not R.validName(NEW) then
    fail(NEW .. ": the new name must be a capitalised word of letters, like Name or NameKit (no digits, _, spaces or all capitals)")
end
if NEW:lower():find(OLD:lower(), 1, true) or OLD:lower():find(NEW:lower(), 1, true) then
    fail("the new name can't contain the old one or be part of it (the check couldn't tell them apart)")
end
for _, old in ipairs(config.former or {}) do
    if old:lower() == NEW:lower() then fail(NEW .. " is a former name; pick another") end
end

local links = R.links(root)
if #links > 0 then
    fail(("symbolic links aren't renamed through; remove them first: %s"):format(table.concat(links, ", ")))
end
local dirty = R.dirty(root)
if dirty ~= "" and not force and not dryRun then
    fail("the git checkout has uncommitted changes; commit or stash them first (or --force):\n" .. dirty)
end

local VARIANTS = R.variants(OLD, NEW)
local function escape(s) return (s:gsub("%W", "%%%0")) end
local function replaceAll(text)
    local n = 0
    local counts = {}
    for i, pair in ipairs(VARIANTS) do
        local c
        text, c = text:gsub(escape(pair[1]), (pair[2]:gsub("%%", "%%%%")))
        counts[i] = c
        n = n + c
    end
    return text, n, counts
end

-- Plan every change first; nothing is written until the plan is whole.
local files = R.files(root)
local plan = {}               -- { path, newPath, content (nil: unchanged) }
local totals = { 0, 0, 0 }
local stats = { rewritten = 0, history = {}, kept = {}, binary = 0, existing = {} }
local CORE_TOC = NEW .. "/" .. NEW .. ".toc"
local migrated = { toc = {}, former = false }

for _, path in ipairs(files) do
    -- Enough to refuse (below): stop early.
    if not force and #stats.existing >= 8 then break end
    local newPath = (replaceAll(path))
    if path:lower():find(NEW:lower(), 1, true) then stats.existing[#stats.existing + 1] = path end
    local content = R.read(root .. "/" .. path)
    local out
    if not content then fail("can't read " .. path) end
    if path == R.NAME_FILE then
        local former = { OLD }
        for _, old in ipairs(config.former or {}) do former[#former + 1] = old end
        out = R.nameFile(NEW, former)
    elseif R.isBinary(content) then
        stats.binary = stats.binary + 1
    elseif R.isHistoryFile(path) then
        if select(2, replaceAll(content)) > 0 then stats.history[#stats.history + 1] = path end
    else
        local parts = R.splitLines(content)
        local plain = {}
        for i, l in ipairs(parts) do plain[i] = l[1] end
        local stop = R.historyFrom(path, plain)
        local changed = false
        for i, l in ipairs(parts) do
            local line = l[1]
            if not (stop and i >= stop) and line:lower():find(NEW:lower(), 1, true) then
                stats.existing[#stats.existing + 1] = ("%s:%d"):format(path, i)
            end
            if stop and i >= stop then
                if select(2, replaceAll(line)) > 0 and stats.history[#stats.history] ~= path .. " (released sections)" then
                    stats.history[#stats.history + 1] = path .. " (released sections)"
                end
            elseif line:find(R.MARKER, 1, true) then
                if select(2, replaceAll(line)) > 0 then stats.kept[#stats.kept + 1] = ("%s:%d"):format(path, i) end
                -- The core's list of former names: the old name goes first.
                if migrate and line:find("FORMER_NAMES = {", 1, true) then
                    local after = line:match("FORMER_NAMES = {%s*(.-)%s*}") or ""
                    local inner = ("%q"):format(OLD) .. (after ~= "" and (", " .. after) or "")
                    l[1] = line:gsub("FORMER_NAMES = {.-}", function() return "FORMER_NAMES = { " .. inner .. " }" end, 1)
                    migrated.former = ("%s:%d"):format(newPath, i)
                    changed = true
                end
            else
                local new, n, counts = replaceAll(line)
                if n > 0 then
                    for v = 1, #VARIANTS do totals[v] = totals[v] + counts[v] end
                    -- The core TOC keeps the old saved variables, to move them.
                    if migrate and newPath == CORE_TOC and new:find("^## SavedVariables") then
                        local head, vars = new:match("^(## SavedVariables%w*:%s*)(.-)%s*$")
                        local list, old = {}, {}
                        for var in vars:gmatch("[%w_]+") do
                            list[#list + 1] = var
                            local back = var
                            for _, pair in ipairs(VARIANTS) do back = back:gsub(escape(pair[2]), (pair[1]:gsub("%%", "%%%%"))) end
                            if back ~= var then old[#old + 1] = back end
                        end
                        for _, var in ipairs(old) do list[#list + 1] = var end
                        new = head .. table.concat(list, ", ") .. (new:match("\r$") or "")
                        migrated.toc[#migrated.toc + 1] = new
                    end
                    l[1] = new
                    changed = true
                end
            end
        end
        if changed then
            local buf = {}
            for i, l in ipairs(parts) do buf[i] = l[1] .. l[2] end
            out = table.concat(buf)
        end
    end
    if out == content then out = nil end
    if out then stats.rewritten = stats.rewritten + 1 end
    if out or newPath ~= path then plan[#plan + 1] = { path = path, newPath = newPath, content = out } end
end

-- The new name must be new: replacement has no word boundaries, so any
-- text already holding it would be renamed by a later rename too.
if #stats.existing > 0 and not force then
    local shown = {}
    for i = 1, math.min(8, #stats.existing) do shown[i] = stats.existing[i] end
    fail(("%s (in any spelling) is already in the tree, such as %s%s. A later rename would rewrite those too; "
        .. "pick another name (or --force)"):format(NEW, table.concat(shown, ", "), #stats.existing > #shown and ", ..." or ""))
end

-- The folders that move: the topmost folder of each moved path whose name
-- changes (Old/, Old_X/, docs/old/, tests/old/). None may exist already.
local tops = {}
for _, p in ipairs(plan) do
    local dir = ""
    for part in p.path:gmatch("([^/]+)/") do
        local d = dir == "" and part or (dir .. "/" .. part)
        local nd = (replaceAll(d))
        if nd ~= d then
            tops[d] = nd
            break
        end
        dir = d
    end
end
for from, to in pairs(tops) do
    if R.succeeded(os.execute("test -e " .. R.quote(root .. "/" .. to))) then
        fail(("%s already exists (%s/ would move there)"):format(to, from))
    end
end
-- Nor may any file be overwritten.
local taken, moved = {}, {}
for _, path in ipairs(files) do taken[path] = true end
for _, p in ipairs(plan) do
    if p.newPath ~= p.path then
        if moved[p.newPath] then fail(("%s and %s would both become %s"):format(moved[p.newPath], p.path, p.newPath)) end
        if taken[p.newPath] then fail(("%s would overwrite %s"):format(p.path, p.newPath)) end
        moved[p.newPath] = p.path
    end
end

-- Apply: write contents in place, then move files, then drop emptied folders.
if not dryRun then
    for _, p in ipairs(plan) do
        if p.content then
            local f = assert(io.open(root .. "/" .. p.path, "wb"))
            f:write(p.content)
            f:close()
        end
    end
    local dirs = {}
    for _, p in ipairs(plan) do
        if p.newPath ~= p.path then
            local parent = p.newPath:match("^(.*)/[^/]+$")
            if parent then assert(R.succeeded(os.execute("mkdir -p " .. R.quote(root .. "/" .. parent)))) end
            assert(os.rename(root .. "/" .. p.path, root .. "/" .. p.newPath))
            local d = p.path:match("^(.*)/[^/]+$")
            while d do
                dirs[d] = true
                d = d:match("^(.*)/[^/]+$")
            end
        end
    end
    local list = {}
    for d in pairs(dirs) do list[#list + 1] = d end
    table.sort(list, function(a, b) return #a > #b end)
    for _, d in ipairs(list) do os.remove(root .. "/" .. d) end -- only empty ones go
end

-- Summary.
local function sorted(t)
    local out = {}
    for k, v in pairs(t) do out[#out + 1] = type(k) == "number" and v or k end
    table.sort(out)
    return out
end
local movedCount = 0
for _, p in ipairs(plan) do if p.newPath ~= p.path then movedCount = movedCount + 1 end end
print(("%s %s to %s%s"):format(dryRun and "Would rename" or "Renamed", OLD, NEW, dryRun and " (dry run: nothing written)" or ""))
local spell = {}
for i, pair in ipairs(VARIANTS) do spell[#spell + 1] = ("%s -> %s: %d"):format(pair[1], pair[2], totals[i]) end
print(("  %d of %d files rewritten (%s)"):format(stats.rewritten, #files, table.concat(spell, ", ")))
print(("  %d files moved; folders:"):format(movedCount))
local froms = sorted(tops)
for _, from in ipairs(froms) do print(("    %s/ -> %s/"):format(from, tops[from])) end
print(("  %d text files left alone as history:"):format(#stats.history))
for _, h in ipairs(stats.history) do print("    " .. h) end
print(("  %d lines kept by \"%s\":"):format(#stats.kept, R.MARKER))
for _, k in ipairs(stats.kept) do print("    " .. k) end
if stats.binary > 0 then print(("  %d files that aren't text: names only"):format(stats.binary)) end
if migrate then
    print("  Saved settings (--migrate): " .. (#migrated.toc > 0 and "the core TOC keeps the old variables" or "NO core TOC saved variables found"))
    for _, line in ipairs(migrated.toc) do print("    " .. line) end
    print("    DB.FORMER_NAMES: " .. (migrated.former and ("now starts with " .. OLD .. " (" .. migrated.former .. ")") or "NOT FOUND"))
else
    print("  Saved settings: not kept (no --migrate): the core no longer declares " .. OLD .. "DB or " .. OLD .. "CharDB")
end
if #stats.existing > 0 then
    print(("  --force: %s was already in %d place(s), now mixed with the renamed text"):format(NEW, #stats.existing))
end
print(("  %s says %s, formerly %s"):format(R.NAME_FILE, NEW, OLD))
print("Still by hand:")
print("  - lua5.1 tools/check.lua (the name check fails on any " .. OLD .. " left outside history)")
print("  - \"working name\" notes: docs/" .. NEW:lower() .. "/DESIGN.md (top, Open questions), ROADMAP.md (top), README.md, comments in the core (grep -i \"working name\")")
print("  - saved settings: the game reads only SavedVariables/<folder>.lua, so " .. NEW .. " never sees " .. OLD .. ".lua.")
print("    To keep a tester's settings, rename with --migrate and copy, before the first login,")
print("    WTF/Account/<account>/SavedVariables/" .. OLD .. ".lua to " .. NEW .. ".lua and, for every character,")
print("    WTF/Account/<account>/<realm>/<character>/SavedVariables/" .. OLD .. ".lua to " .. NEW .. ".lua;")
print("    that login moves them to the new names. After a public release, ship a one-release " .. OLD)
print("    stub addon instead (DESIGN, \"Renaming\")")
print("  - the AddOns list and key bindings are kept per folder and command name: set them again")
print("  - CurseForge project, icon and release tags (old tags stay as they are)")
if not dryRun then print("Undo (in a git checkout): git checkout . && git clean -fd") end
