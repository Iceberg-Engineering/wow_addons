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

-- Every file of the project, as paths relative to root: what git tracks
-- plus new files it doesn't ignore, or (outside a git checkout, such as a
-- copied tree) every file outside SKIP_DIRS.
function R.files(root)
    local list
    if succeeded(os.execute("git -C " .. quote(root) .. " rev-parse --is-inside-work-tree > /dev/null 2>&1")) then
        list = lines("git -C " .. quote(root) .. " ls-files --cached --others --exclude-standard")
    else
        local prune = {}
        for dir in pairs(SKIP_DIRS) do prune[#prune + 1] = "-name " .. quote(dir) end
        table.sort(prune)
        list = lines("cd " .. quote(root) .. " && find . \\( " .. table.concat(prune, " -o ")
            .. " \\) -prune -o -type f -print")
        for i, path in ipairs(list) do list[i] = path:gsub("^%./", "") end
    end
    local out, seen = {}, {}
    for _, path in ipairs(list) do
        local top = path:match("^([^/]+)/")
        -- git lists a deleted but unstaged file; skip what isn't there.
        local f = not (top and SKIP_DIRS[top]) and not seen[path] and io.open(root .. "/" .. path, "rb")
        if f then
            f:close()
            seen[path] = true
            out[#out + 1] = path
        end
    end
    table.sort(out)
    return out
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
