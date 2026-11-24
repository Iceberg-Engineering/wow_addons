-- Release checks (docs/fathom/DESIGN.md, "Release and process"). Run from
-- the repo root with Lua 5.1:
--
--   lua5.1 tools/release_check.lua
--       every addon: its TOC version and CHANGELOG.md agree (run in CI on
--       every push and pull request)
--   lua5.1 tools/release_check.lua --tag huddle-v0.2.2 [--notes <file>]
--       a release tag: the tag names an addon, and the tag, that addon's
--       TOC version and its top changelog heading (dated) all agree. With
--       --notes, writes that version's changelog section to <file> (the
--       GitHub Release notes). Prints the addon folder name on success.
--
-- The rules, per addon:
--   - Changelog headings are "## X.Y.Z (YYYY-MM-DD)" or "## X.Y.Z (unreleased)",
--     newest first, versions strictly going down.
--   - At most one "(unreleased)" heading, and only at the top.
--   - The TOC version is the newest dated heading (version numbers change
--     only in release commits). Before an addon's first release, its TOC
--     version is the "(unreleased)" heading's.
--   - A "(unreleased)" heading above a release is a higher version.
--   - Fathom's module TOCs (Fathom_*) carry Fathom's version.
-- Exits 1 with one line per problem.

-- Folder, tag prefix. An addon is checked when its folder has a TOC and a
-- CHANGELOG.md.
local ADDONS = {
    { folder = "Fathom", tag = "fathom" },
    { folder = "Chinwag", tag = "chinwag" },
    { folder = "Huddle", tag = "huddle" },
    { folder = "Larder", tag = "larder" },
    { folder = "SealBark", tag = "sealbark" },
}

local function readFile(path)
    local f = io.open(path, "rb")
    if not f then return nil end
    local s = f:read("*a")
    f:close()
    return s
end

-- Where files come from (tests swap these for fakes).
local io_ = {
    read = readFile,
    -- Fathom's module TOC paths.
    moduleTocs = function()
        local out = {}
        local find = io.popen("find . -maxdepth 2 -path './Fathom_*/Fathom_*.toc' | sort")
        for path in find:lines() do out[#out + 1] = (path:gsub("^%./", "")) end
        find:close()
        return out
    end,
}

local function tocVersion(path)
    local text = io_.read(path)
    if not text then return nil end
    local v = ("\n" .. text):match("\n## Version:%s*([^\r\n]-)%s*[\r\n]")
        or ("\n" .. text):match("\n## Version:%s*([^\r\n]-)%s*$")
    return v
end

local function parseVersion(v)
    local a, b, c = tostring(v):match("^(%d+)%.(%d+)%.(%d+)$")
    if not a then return nil end
    return { tonumber(a), tonumber(b), tonumber(c) }
end

-- -1, 0 or 1.
local function compare(x, y)
    for i = 1, 3 do
        if x[i] ~= y[i] then return x[i] < y[i] and -1 or 1 end
    end
    return 0
end

-- Headings in order: { version, date (nil when unreleased), line, text },
-- plus problems found while reading them.
local function headings(changelog)
    local list, problems = {}, {}
    local n = 0
    for line in (changelog .. "\n"):gmatch("([^\n]*)\n") do
        n = n + 1
        line = line:gsub("\r$", "")
        if line:find("^## ") then
            local version, note = line:match("^## (%S+) %(([^)]+)%)%s*$")
            local date = note and note:match("^(%d%d%d%d%-%d%d%-%d%d)$")
            if not version or not parseVersion(version) or not (date or note == "unreleased") then
                problems[#problems + 1] = ("line %d: heading %q is not \"## X.Y.Z (YYYY-MM-DD)\" or \"## X.Y.Z (unreleased)\""):format(n, line)
            else
                list[#list + 1] = { version = version, date = date, line = n }
            end
        end
    end
    return list, problems
end

-- The changelog text under one version's heading (without the heading).
local function section(changelog, version)
    local out, inside = {}, false
    for line in (changelog .. "\n"):gmatch("([^\n]*)\n") do
        line = line:gsub("\r$", "")
        if line:find("^## ") then
            if inside then break end
            inside = line:match("^## (%S+)") == version
        elseif inside then
            out[#out + 1] = line
        end
    end
    local text = table.concat(out, "\n"):gsub("^%s+", ""):gsub("%s+$", "")
    return text
end

-- Problems with one addon, as strings. Also returns its TOC version.
local function checkAddon(addon)
    local problems = {}
    local function bad(words) problems[#problems + 1] = addon.folder .. ": " .. words end
    local toc = tocVersion(addon.folder .. "/" .. addon.folder .. ".toc")
    local changelog = io_.read(addon.folder .. "/CHANGELOG.md")
    if not toc then bad("no ## Version: in " .. addon.folder .. ".toc") return problems end
    if not parseVersion(toc) then bad("TOC version " .. toc .. " is not X.Y.Z") return problems end
    local list, headingProblems = headings(changelog)
    for _, p in ipairs(headingProblems) do bad("CHANGELOG.md " .. p) end
    if #list == 0 then bad("CHANGELOG.md has no version headings") return problems, toc end
    for i = 2, #list do
        if not list[i].date then bad(("CHANGELOG.md line %d: only the top heading may be (unreleased)"):format(list[i].line)) end
        if compare(parseVersion(list[i - 1].version), parseVersion(list[i].version)) <= 0 then
            bad(("CHANGELOG.md line %d: %s is not newer than %s below it"):format(list[i - 1].line, list[i - 1].version, list[i].version))
        end
    end
    local released
    for _, h in ipairs(list) do
        if h.date then released = h break end
    end
    if released then
        if toc ~= released.version then
            bad(("TOC version %s is not the newest released version %s (change versions only in release commits)"):format(toc, released.version))
        end
    elseif toc ~= list[1].version then
        bad(("TOC version %s is not the first release's version %s"):format(toc, list[1].version))
    end
    if addon.folder == "Fathom" then
        for _, path in ipairs(io_.moduleTocs()) do
            local v = tocVersion(path)
            if v ~= toc then bad(("%s has version %s, not Fathom's %s"):format(path, tostring(v), toc)) end
        end
    end
    return problems, toc
end

local function installed(addon)
    return io_.read(addon.folder .. "/" .. addon.folder .. ".toc") ~= nil and io_.read(addon.folder .. "/CHANGELOG.md") ~= nil
end

local LIB = rawget(_G, "RELEASE_CHECK_LIB")

local function fail(problems)
    if LIB then error(table.concat(problems, "\n"), 0) end
    for _, p in ipairs(problems) do io.stderr:write(p .. "\n") end
    os.exit(1)
end

local function checkTag(tag, notesFile)
    local prefix, version = tostring(tag):match("^(%l+)%-v(%d+%.%d+%.%d+)$")
    if not prefix then fail({ "tag " .. tostring(tag) .. " is not <addon>-vX.Y.Z" }) end
    local addon
    for _, a in ipairs(ADDONS) do
        if a.tag == prefix then addon = a end
    end
    if not addon or not installed(addon) then fail({ "tag " .. tag .. ": no addon with the tag prefix " .. prefix }) end
    local problems, toc = checkAddon(addon)
    if toc and toc ~= version then
        problems[#problems + 1] = ("%s: tag %s but the TOC says %s"):format(addon.folder, tag, toc)
    end
    local changelog = io_.read(addon.folder .. "/CHANGELOG.md")
    local list = headings(changelog)
    if not list[1] or list[1].version ~= version or not list[1].date then
        problems[#problems + 1] = ("%s: the top CHANGELOG.md heading must be \"## %s (YYYY-MM-DD)\" for this release"):format(addon.folder, version)
    end
    if list[1] and list[1].version == version and section(changelog, version) == "" then
        problems[#problems + 1] = ("%s: the %s changelog section is empty; a release needs notes"):format(addon.folder, version)
    end
    if #problems > 0 then fail(problems) end
    if notesFile then
        local f = assert(io.open(notesFile, "wb"))
        f:write(section(changelog, version), "\n")
        f:close()
    end
    print(addon.folder)
    return addon.folder
end

local function main(args)
    local tag, notes
    local i = 1
    while i <= #args do
        if args[i] == "--tag" or args[i] == "--notes" then
            if not args[i + 1] then fail({ args[i] .. " needs a value" }) end
            if args[i] == "--tag" then tag = args[i + 1] else notes = args[i + 1] end
            i = i + 2
        else
            fail({ "unknown argument: " .. tostring(args[i]) })
        end
    end
    if tag then return checkTag(tag, notes) end
    local problems, checked = {}, {}
    for _, addon in ipairs(ADDONS) do
        if installed(addon) then
            checked[#checked + 1] = addon.folder
            for _, p in ipairs((checkAddon(addon))) do problems[#problems + 1] = p end
        end
    end
    if #problems > 0 then fail(problems) end
    print("release_check: " .. table.concat(checked, ", ") .. " agree with their changelogs")
end

-- Loaded by tests with RELEASE_CHECK_LIB set: hand back the functions and
-- the file access to fake. checkTag errors instead of exiting.
if LIB then
    return { checkAddon = checkAddon, headings = headings, section = section, checkTag = checkTag, main = main,
        ADDONS = ADDONS, io = io_ }
end
main(arg or {})
