-- The name check (docs/fathom/DESIGN.md, "Renaming"). Run from anywhere:
--
--   lua5.1 tools/check_name.lua
--
-- Reads tools/name.lua (the current name and the former ones) and fails on:
--   1. a former name (Name, name or NAME) left in any file or path, except
--      in history: review reports (reviews/ folders), CHANGELOG.md from the
--      first dated release heading down, lines marked "rename: keep", TOC
--      saved variable lines (the old variables a rename keeps to move them)
--      and tools/name.lua itself;
--   2. a core that doesn't carry the current name: <Name>/<Name>.toc with
--      that title, ns.NAME set to it, docs/<name>/DESIGN.md;
--   3. the current name written as a word in a string in the addon's
--      shipped Lua code: text a player reads uses ns.NAME, or "{name}" in
--      ns.L text, so a rename never has to find it.
-- Prints each problem and exits 1 if there is any.

local script = arg and arg[0] or "tools/check_name.lua"
local tools = script:match("^(.*/)") or "./"
local R = dofile(tools .. "renaming.lua")
local root = R.root(script)
if not io.open(root .. "/" .. R.NAME_FILE) then
    io.stderr:write("run tools/check_name.lua from the repo (can't find " .. R.NAME_FILE .. ")\n")
    os.exit(1)
end

local config = dofile(root .. "/" .. R.NAME_FILE)
local NAME, FORMER = config.name, config.former or {}
assert(type(NAME) == "string" and R.validName(NAME), R.NAME_FILE .. ": name must be a capitalised word of letters")

local problems = {}
local function bad(fmt, ...) problems[#problems + 1] = fmt:format(...) end

-- 1. Former names.
local files = R.files(root)
local formerVariants = {}
for _, old in ipairs(FORMER) do
    for _, pair in ipairs(R.variants(old, NAME)) do formerVariants[#formerVariants + 1] = pair[1] end
end
local function leftover(text)
    for _, v in ipairs(formerVariants) do
        if text:find(v, 1, true) then return v end
    end
end
if #formerVariants > 0 then
    for _, path in ipairs(files) do
        if path ~= R.NAME_FILE and not R.isHistoryFile(path) then
            local v = leftover(path)
            if v then bad("%s: the path still says %s", path, v) end
            local content = R.read(root .. "/" .. path) or ""
            if not R.isBinary(content) then
                local fileLines = {}
                for i, l in ipairs(R.splitLines(content)) do fileLines[i] = l[1] end
                local stop = R.historyFrom(path, fileLines) or (#fileLines + 1)
                for i = 1, stop - 1 do
                    local line = fileLines[i]
                    v = leftover(line)
                    if v and not line:find(R.MARKER, 1, true) and not R.isSavedVariablesLine(path, line) then
                        bad("%s:%d: still says %s", path, i, v)
                    end
                end
            end
        end
    end
end

-- 2. The core carries the current name.
local toc = R.read(("%s/%s/%s.toc"):format(root, NAME, NAME))
if not toc then
    bad("%s/%s.toc is missing (tools/name.lua says the name is %s)", NAME, NAME, NAME)
elseif not toc:find("\n## Title: " .. NAME .. "\r?\n") and not toc:find("^## Title: " .. NAME .. "\r?\n") then
    bad("%s/%s.toc: its title isn't %s", NAME, NAME, NAME)
end
local init = R.read(("%s/%s/Init.lua"):format(root, NAME)) or ""
if not init:find('\nns%.NAME = "' .. NAME .. '"\n') then
    bad('%s/Init.lua: ns.NAME isn\'t "%s"', NAME, NAME)
end
if not R.read(("%s/docs/%s/DESIGN.md"):format(root, NAME:lower())) then
    bad("docs/%s/DESIGN.md is missing", NAME:lower())
end

-- 3. The name as a word in a string in shipped code. Every string literal
-- of a Lua file, with its line (comments skipped).
local function strings(src)
    local out, i, line, n = {}, 1, 1, #src
    local function advance(to)
        local _, nl = src:sub(i, to - 1):gsub("\n", "")
        line = line + nl
        i = to
    end
    while i <= n do
        local c = src:sub(i, i)
        if src:sub(i, i + 1) == "--" then
            local eq = src:match("^%[(=*)%[", i + 2)
            if eq then
                local _, e = src:find("]" .. eq .. "]", i, true)
                advance((e or n) + 1)
            else
                local e = src:find("\n", i, true) or (n + 1)
                advance(e)
            end
        elseif c == '"' or c == "'" then
            local j, startLine = i + 1, line
            local buf = {}
            while j <= n do
                local d = src:sub(j, j)
                if d == "\\" then
                    buf[#buf + 1] = src:sub(j, j + 1)
                    j = j + 2
                elseif d == c or d == "\n" then
                    break
                else
                    buf[#buf + 1] = d
                    j = j + 1
                end
            end
            out[#out + 1] = { line = startLine, text = table.concat(buf) }
            advance(j + 1)
        elseif c == "[" and src:match("^%[=*%[", i) then
            local eq = src:match("^%[(=*)%[", i)
            local s = i + #eq + 2
            local e1, e2 = src:find("]" .. eq .. "]", s, true)
            out[#out + 1] = { line = line, text = src:sub(s, (e1 or n + 1) - 1) }
            advance((e2 or n) + 1)
        else
            i = i + 1
            if c == "\n" then line = line + 1 end
        end
    end
    return out
end
R.strings = strings

-- Folders of the addon that never ship (tools/build.lua, NOT_SHIPPED): test
-- tools whose text no player reads.
local DEV_ONLY = { [NAME .. "_Probe"] = true }
-- The name as a word; "Name.Field" is the global namespace in a developer
-- message (an identifier, renamed like any other), not text.
local function spells(text)
    for pos, after in (text .. "\0"):gmatch("%f[%w_]()" .. NAME .. "%f[^%w_](.?.?)") do
        if not after:match("^%.[%a_]") then return pos end
    end
end
for _, path in ipairs(files) do
    local top = path:match("^([^/]+)/")
    if path:match("%.lua$") and top and (top == NAME or top:find("^" .. NAME .. "_")) and not DEV_ONLY[top] then
        local src = R.read(root .. "/" .. path) or ""
        local srcLines = {}
        for l in (src .. "\n"):gmatch("([^\n]*)\n") do srcLines[#srcLines + 1] = l end
        for _, s in ipairs(strings(src)) do
            local l = srcLines[s.line] or ""
            local definition = path == NAME .. "/Init.lua" and l:find("^ns%.NAME = ")
            if spells(s.text) and not definition then
                bad('%s:%d: "%s" spells the name: use ns.NAME (or "{name}" in L text)', path, s.line,
                    #s.text > 60 and (s.text:sub(1, 57) .. "...") or s.text)
            end
        end
    end
end

for _, p in ipairs(problems) do print(p) end
if #problems > 0 then
    print(("%d name problems (tools/name.lua: %s%s)"):format(#problems, NAME,
        #FORMER > 0 and (", formerly " .. table.concat(FORMER, ", ")) or ""))
    os.exit(1)
end
print(("name check passed: %s, %d files%s"):format(NAME, #files,
    #FORMER > 0 and (", no " .. table.concat(FORMER, ", ") .. " left") or ""))
