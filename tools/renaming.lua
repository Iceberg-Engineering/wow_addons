-- Shared by tools/rename.lua and tools/check_name.lua: which files carry the
-- name, and which parts of them are history that a rename leaves alone
-- (docs/fettle/DESIGN.md, "Renaming"). Lua 5.1, no libraries.

local R = {}

-- A line holding this marker keeps its old name (a rename doesn't rewrite
-- it and the check doesn't count it).
R.MARKER = "rename: keep"

local function quote(s)
    return "'" .. tostring(s):gsub("'", "'\\''") .. "'"
end
R.quote = quote

local function succeeded(a, _, c)
    if type(a) == "number" then return a == 0 end -- Lua 5.1
    return a == true and (c == nil or c == 0)
end
R.succeeded = succeeded

local function lines(cmd)
    local out = {}
    local p = io.popen(cmd .. "; echo \"exit=$?\"")
    for line in p:lines() do out[#out + 1] = line end
    p:close()
    local status = table.remove(out)
    if status ~= "exit=0" then error("command failed: " .. cmd, 2) end
    return out
end
R.lines = lines

-- The spellings a rename changes, in the order it changes them:
-- { from, to } for Name, name and NAME.
function R.variants(old, new)
    local out, seen = {}, {}
    for _, pair in ipairs({ { old, new }, { old:lower(), new:lower() }, { old:upper(), new:upper() } }) do
        if not seen[pair[1]] then
            seen[pair[1]] = true
            out[#out + 1] = pair
        end
    end
    return out
end

-- Folders never looked in: git's own, build output, local tool state.
local SKIP_DIRS = { [".git"] = true, dist = true, [".claude"] = true }

-- The whole output of a command, failing when it fails.
local function output(cmd)
    local p = io.popen(cmd .. "; printf '\\0exit=%d' $?")
    local out = p:read("*a")
    p:close()
    local body, status = out:match("^(.*)%z(exit=%d+)$")
    if status ~= "exit=0" then error("command failed: " .. cmd, 2) end
    return body
end

-- NUL-separated entries, without the empty one after the last NUL.
local function splitNul(text)
    local out = {}
    for entry in text:gmatch("([^%z]+)") do out[#out + 1] = entry end
    return out
end

function R.isGit(root)
    return succeeded(os.execute("git -C " .. quote(root) .. " rev-parse --is-inside-work-tree > /dev/null 2>&1"))
end

local function git(root, args)
    return "git -C " .. quote(root) .. " -c core.quotePath=false " .. args
end

-- Files and links under root outside SKIP_DIRS ("f" or "l"), never
-- following a link.
local function find(root, kind)
    local prune = {}
    for dir in pairs(SKIP_DIRS) do prune[#prune + 1] = "-name " .. quote(dir) end
    table.sort(prune)
    local list = splitNul(output("cd " .. quote(root) .. " && find . \\( " .. table.concat(prune, " -o ")
        .. " \\) -prune -o -type " .. kind .. " -print0"))
    for i, path in ipairs(list) do list[i] = path:gsub("^%./", "") end
    return list
end

-- Every file of the project, as paths relative to root: what git tracks
-- (less files deleted from the work tree) plus new files it doesn't
-- ignore, or (outside a git checkout, such as a copied tree) every file
-- outside SKIP_DIRS. Symbolic links are never listed, so nothing is read
-- or written through one. Fails on a listed file that can't be opened.
function R.files(root)
    local list = {}
    if R.isGit(root) then
        local deleted = {}
        for _, path in ipairs(splitNul(output(git(root, "ls-files -z --deleted")))) do deleted[path] = true end
        for _, entry in ipairs(splitNul(output(git(root, "ls-files -z -s --cached")))) do
            local mode, path = entry:match("^(%d+) %x+ %d+\t(.*)$")
            if mode ~= "120000" and mode ~= "160000" and not deleted[path] then list[#list + 1] = path end
        end
        local links = {}
        for _, path in ipairs(find(root, "l")) do links[path] = true end
        for _, path in ipairs(splitNul(output(git(root, "ls-files -z --others --exclude-standard")))) do
            if not links[path] then list[#list + 1] = path end
        end
    else
        list = find(root, "f")
    end
    local out, seen = {}, {}
    for _, path in ipairs(list) do
        local top = path:match("^([^/]+)/")
        if not (top and SKIP_DIRS[top]) and not seen[path] then
            local f = io.open(root .. "/" .. path, "rb")
            if not f then error("can't open " .. path, 2) end
            f:close()
            seen[path] = true
            out[#out + 1] = path
        end
    end
    table.sort(out)
    return out
end

-- Any symbolic link under root (outside SKIP_DIRS).
function R.links(root)
    return find(root, "l")
end

-- Uncommitted changes in a git checkout (git status --porcelain), or "".
function R.dirty(root)
    if not R.isGit(root) then return "" end
    return output(git(root, "status --porcelain"))
end

-- A name the tools accept: a capital and small letters, optionally one more
-- capital part ("Fettle", "Quuxwidget", "QuuxWidget"); no digits, no all-caps.
function R.validName(name)
    return type(name) == "string" and (name:match("^%u%l+$") or name:match("^%u%l+%u%l+$")) ~= nil
end

function R.read(path)
    local f = io.open(path, "rb")
    if not f then return nil end
    local s = f:read("*a")
    f:close()
    return s
end

-- A file that isn't text (images, fonts, sounds): never rewritten.
function R.isBinary(content)
    return content:find("\0", 1, true) ~= nil
end

-- Whole files that are history: past review reports (any reviews/ folder).
function R.isHistoryFile(path)
    return path:find("^reviews/") ~= nil or path:find("/reviews/") ~= nil
end

-- tools/name.lua holds the former names on purpose; the rename writes it
-- whole (R.nameFile) and the check skips it.
R.NAME_FILE = "tools/name.lua"

-- The first line that is history in a file, or nil when all of it is live.
-- In a CHANGELOG.md, everything from the first dated release heading
-- (## X.Y.Z (YYYY-MM-DD)) down is history: it says what shipped under the
-- name it shipped with. The (unreleased) section above it is live.
function R.historyFrom(path, fileLines)
    if not path:find("CHANGELOG%.md$") then return nil end
    for i, line in ipairs(fileLines) do
        if line:find("^## %d+%.%d+%.%d+ %(%d%d%d%d%-%d%d%-%d%d%)") then return i end
    end
    return nil
end

-- A TOC's saved variable lines may name a former name: the rename adds the
-- old variables there so the core can move them (DB.Adopt).
function R.isSavedVariablesLine(path, line)
    return path:find("%.toc$") ~= nil and line:find("^## SavedVariables") ~= nil
end

-- Split text into lines, keeping each line's ending.
function R.splitLines(text)
    local out = {}
    for line, nl in text:gmatch("([^\n]*)(\n?)") do
        if line == "" and nl == "" then break end
        out[#out + 1] = { line, nl }
    end
    return out
end

-- tools/name.lua's text for a name and its former names.
function R.nameFile(name, former)
    local quoted = {}
    for i, old in ipairs(former) do quoted[i] = ("%q"):format(old) end
    return table.concat({
        "-- The project's name (docs/" .. name:lower() .. "/DESIGN.md, \"Renaming\"). tools/rename.lua",
        "-- updates this file; tools/check_name.lua reads it.",
        "--",
        "--   name    the current name, as the core folder and ns.NAME spell it",
        "--   former  names the project had before, newest first. None of them may",
        "--           be left in the tree outside the history the check allows.",
        "return {",
        ("    name = %q,"):format(name),
        "    former = {" .. (#quoted > 0 and (" " .. table.concat(quoted, ", ") .. " ") or "") .. "},",
        "}",
        "",
    }, "\n")
end

-- Where the repo root is, from a tool's own path (tools/<x>.lua).
function R.root(script)
    script = script or "tools/x.lua"
    return script:match("^(.*)/tools/[^/]+$") or (script:match("^tools/") and ".") or ".."
end

return R
