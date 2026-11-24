-- Fettle build script. Run from the repo root with Lua 5.1:
--
--   lua5.1 tools/build.lua                    build every zip into dist/
--   lua5.1 tools/build.lua --install <path>   also copy the built folders into an AddOns folder
--   lua5.1 tools/build.lua --only Larder      build one target (Fettle or a standalone name)
--
-- Fettle's own folders (Fettle/, Fettle_*/) load straight from the repo, so
-- the Fettle zip is just those folders. The standalone addons (Chinwag,
-- Huddle, Larder) are assembled: their repo folder holds the TOC, a short
-- setup file, docs and media, and the build copies in the module's code and
-- the shared standalone host. See docs/fettle/DESIGN.md, "Host interface".
--
-- Per-build global names (key bindings, slash commands) are not rewritten
-- here: module code builds them at run time from ns.host.prefix, and each
-- build ships its own Bindings.xml.
--
-- Builds are reproducible: the same commit gives the same zip bytes. Every
-- staged file gets the commit's time (or SOURCE_DATE_EPOCH) and fixed
-- permissions, files go into the zip in sorted order without extra
-- attributes, and dist/SHA256SUMS lists every zip's checksum.
--
-- Needs: a POSIX shell with cp, mkdir, rm, find, sort, touch, chmod, zip
-- and sha256sum (or shasum).

local DIST = "dist"

local function succeeded(ok)
    return ok == 0 or ok == true
end

local function sh(cmd)
    if not succeeded(os.execute(cmd)) then
        error("command failed: " .. cmd, 2)
    end
end

local function quote(s)
    return "'" .. tostring(s):gsub("'", "'\\''") .. "'"
end

local function exists(path)
    local f = io.open(path, "r")
    if f then f:close() return true end
    return false
end

local function isDir(path)
    return succeeded(os.execute("test -d " .. quote(path)))
end

local function lines(cmd)
    local out = {}
    local p = io.popen(cmd)
    for line in p:lines() do out[#out + 1] = line end
    p:close()
    return out
end

local function readFile(path)
    local f = assert(io.open(path, "rb"))
    local s = f:read("*a")
    f:close()
    return s
end

-- The version from a TOC's "## Version:" line.
local function tocVersion(toc)
    local text = "\n" .. readFile(toc)
    local v = text:match("\n## Version:%s*([^\r\n]+)")
    if not v then
        error(toc .. " has no ## Version: line")
    end
    return (v:gsub("%s+$", ""))
end

-- Files a TOC loads (every line that isn't a comment, a ## tag or blank).
local function tocFiles(toc)
    local out = {}
    for line in readFile(toc):gmatch("[^\r\n]+") do
        line = line:gsub("^%s+", ""):gsub("%s+$", "")
        if line ~= "" and not line:find("^#") then
            out[#out + 1] = line:gsub("\\", "/")
        end
    end
    return out
end

local function checkToc(folder, tocName)
    local missing = {}
    for _, file in ipairs(tocFiles(folder .. "/" .. tocName)) do
        if not exists(folder .. "/" .. file) then
            missing[#missing + 1] = file
        end
    end
    if #missing > 0 then
        error(("%s/%s lists files that are not in the build: %s"):format(folder, tocName, table.concat(missing, ", ")))
    end
end

-- Fettle_* folders that are test tools, never shipped (files never shipped
-- in any build are NEVER_SHIPPED below), such as the secrets probe
-- (roadmap 1.4).
local NOT_SHIPPED = { Fettle_Probe = true }

-- Fettle's addon folders, core first.
local function fettleFolders()
    local out = {}
    if isDir("Fettle") then out[1] = "Fettle" end
    for _, dir in ipairs(lines("find . -maxdepth 1 -type d -name 'Fettle_*' | sort")) do
        dir = dir:gsub("^%./", "")
        if not NOT_SHIPPED[dir] then out[#out + 1] = dir end
    end
    if #out > 0 and out[1] ~= "Fettle" then
        error("found " .. out[1] .. "/ but no Fettle/ core folder")
    end
    return out
end

-- Files never shipped, in any build: listing docs and source art that stay
-- in the repo, editor and OS junk. Patterns match a file's name.
local NEVER_SHIPPED = {
    "^CURSEFORGE%.md$", "^DESCRIPTION%.md$", "%.svg$", "^icon%-400%.png$",
    "^%.", "%.swp$",
}

local function shippable(name)
    for _, pattern in ipairs(NEVER_SHIPPED) do
        if name:find(pattern) then return false end
    end
    return true
end

-- Drop never-shipped files from a staged folder.
local function prune(dir)
    for _, path in ipairs(lines("cd " .. quote(dir) .. " && find . -mindepth 1 | LC_ALL=C sort -r")) do
        if not shippable(path:match("([^/]+)$")) then sh("rm -rf " .. quote(dir .. "/" .. path:gsub("^%./", ""))) end
    end
end

-- The time every zipped file gets: SOURCE_DATE_EPOCH, else the commit's
-- time, else a fixed date (a folder that isn't a git checkout).
local function buildTime()
    local env = tonumber(os.getenv("SOURCE_DATE_EPOCH") or "")
    if env then return env end
    local out = lines("git log -1 --format=%ct 2>/dev/null")[1]
    return tonumber(out or "") or 946684800 -- 2000-01-01
end

local function zipFolders(dir, zip, folders)
    local quoted = {}
    for i, f in ipairs(folders) do quoted[i] = quote(f) end
    local list = table.concat(quoted, " ")
    local stamp = os.date("!%Y%m%d%H%M.%S", buildTime())
    sh(("cd %s && find %s -type d -exec chmod 755 {} + && find %s -type f -exec chmod 644 {} +"
        .. " && TZ=UTC find %s -exec touch -h -t %s {} +"):format(quote(dir), list, list, list, stamp))
    sh(("cd %s && rm -f %s && find %s | LC_ALL=C sort | TZ=UTC zip -qX -@ %s"):format(quote(dir),
        quote("../" .. zip), list, quote("../" .. zip)))
end

-- dist/SHA256SUMS for the zips built in this run (names in dist/).
local function writeSums(zips)
    sh("rm -f " .. quote(DIST .. "/SHA256SUMS"))
    if #zips == 0 then return end
    table.sort(zips)
    local quoted = {}
    for i, z in ipairs(zips) do quoted[i] = quote(z) end
    local tool = succeeded(os.execute("command -v sha256sum >/dev/null 2>&1")) and "sha256sum" or "shasum -a 256"
    sh(("cd %s && %s %s > SHA256SUMS"):format(quote(DIST), tool, table.concat(quoted, " ")))
end

local function buildFettle()
    local folders = fettleFolders()
    if #folders == 0 then
        print("Fettle: no Fettle/ folder yet, skipped")
        return nil
    end
    local version = tocVersion("Fettle/Fettle.toc")
    local stage = DIST .. "/Fettle"
    sh("rm -rf " .. quote(stage))
    sh("mkdir -p " .. quote(stage))
    for _, folder in ipairs(folders) do
        checkToc(folder, folder .. ".toc")
        -- A module's version (shown in its own About text) is Fettle's.
        local v = tocVersion(folder .. "/" .. folder .. ".toc")
        if v ~= version then
            error(("%s/%s.toc has version %s but Fettle is %s"):format(folder, folder, v, version))
        end
        sh("cp -R " .. quote(folder) .. " " .. quote(stage .. "/" .. folder))
    end
    prune(stage)
    for _, folder in ipairs(folders) do checkToc(stage .. "/" .. folder, folder .. ".toc") end
    local zip = ("Fettle-%s.zip"):format(version)
    zipFolders(stage, zip, folders)
    print(("Fettle %s: %s (%d folders)"):format(version, DIST .. "/" .. zip, #folders))
    return { stage = stage, folders = folders, zip = zip }
end

-- Copy every file under from/ into to/, failing on a name both have.
local function merge(from, to, name)
    if not isDir(from) then error(("%s: %s/ not found"):format(name, from)) end
    for _, path in ipairs(lines("cd " .. quote(from) .. " && find . -type f | LC_ALL=C sort")) do
        path = path:gsub("^%./", "")
        local shipped = true
        for part in path:gmatch("[^/]+") do shipped = shipped and shippable(part) end
        local target = to .. "/" .. path
        if not shipped then target = nil end
        if target and exists(target) then
            error(("%s: %s is in both %s/ and the standalone folder"):format(name, path, from))
        end
        if target then
            sh("mkdir -p " .. quote(target:match("^(.*)/[^/]+$")))
            sh("cp " .. quote(from .. "/" .. path) .. " " .. quote(target))
        end
    end
end

local function buildStandalone(spec)
    local name = spec.name
    if not isDir(name) or not exists(name .. "/" .. name .. ".toc") then
        error(("%s: no %s/%s.toc in the repo"):format(name, name, name))
    end
    if spec.module and not isDir(spec.module) then
        print(("%s: %s/ not in the repo yet, skipped"):format(name, spec.module))
        return nil
    end
    local stage = DIST .. "/standalone/" .. name
    sh("rm -rf " .. quote(stage))
    sh("mkdir -p " .. quote(stage))
    -- 1. The standalone's own folder: TOC, setup, docs, media.
    for _, entry in ipairs(lines("ls -A " .. quote(name))) do
        if shippable(entry) then
            sh("cp -R " .. quote(name .. "/" .. entry) .. " " .. quote(stage .. "/" .. entry))
        end
    end
    -- 2. The module's code (not its TOC or its Fettle-only files). A spec
    --    without a module ships its folder as it is (addons not ported yet).
    local moduleOnly = {}
    for _, f in ipairs(spec.fettleOnly or {}) do moduleOnly[f] = true end
    for _, entry in ipairs(spec.module and lines("ls -A " .. quote(spec.module)) or {}) do
        local skip = moduleOnly[entry] or entry:find("%.toc$") or entry == "media" or not shippable(entry)
        if not skip then
            local target = stage .. "/" .. entry
            if exists(target) or isDir(target) then
                error(("%s: %s exists in both %s/ and %s/"):format(name, entry, name, spec.module))
            end
            sh("cp -R " .. quote(spec.module .. "/" .. entry) .. " " .. quote(target))
        end
    end
    -- 2b. Media kept once in the repo: the module's media/ (logo, dot) and
    --     the shared fonts, into the standalone's media/.
    if spec.module and isDir(spec.module .. "/media") then
        merge(spec.module .. "/media", stage .. "/media", name)
    end
    if spec.fonts then
        merge(spec.fonts, stage .. "/media/fonts", name)
    end
    -- 3. Shared files (standalone host, widget kit), under Shared/.
    if spec.shared and #spec.shared > 0 then
        if isDir(stage .. "/Shared") then
            error(name .. ": Shared/ already exists; that name is reserved for shared files")
        end
        sh("mkdir -p " .. quote(stage .. "/Shared"))
        for _, file in ipairs(spec.shared) do
            local base = file:match("([^/]+)$")
            if exists(stage .. "/Shared/" .. base) then
                error(name .. ": two shared files are both called " .. base)
            end
            sh("cp " .. quote(file) .. " " .. quote(stage .. "/Shared/" .. base))
        end
    end
    prune(stage)
    checkToc(stage, name .. ".toc")
    local version = tocVersion(stage .. "/" .. name .. ".toc")
    local zip = ("%s-%s.zip"):format(name, version)
    zipFolders(DIST .. "/standalone", zip, { name })
    print(("%s %s: %s"):format(name, version, DIST .. "/" .. zip))
    return { stage = DIST .. "/standalone", folders = { name }, zip = zip }
end

local function install(result, addons)
    for _, folder in ipairs(result.folders) do
        local target = addons .. "/" .. folder
        sh("rm -rf " .. quote(target))
        sh("cp -R " .. quote(result.stage .. "/" .. folder) .. " " .. quote(target))
        print("  installed " .. target)
    end
end

local function main(args)
    local installPath, only
    local i = 1
    while i <= #args do
        if args[i] == "--install" or args[i] == "--only" then
            local value = args[i + 1]
            if not value or value:find("^%-%-") then
                error(args[i] .. " needs a value")
            end
            if args[i] == "--install" then installPath = value else only = value end
            i = i + 2
        else
            error("unknown argument: " .. tostring(args[i]))
        end
    end
    if installPath then
        if not isDir(installPath) then
            error("AddOns folder not found: " .. installPath)
        end
        local real = lines("cd " .. quote(installPath) .. " && pwd -P")[1]
        local repo = lines("pwd -P")[1]
        local dist = repo .. "/" .. DIST
        if real == repo or real == dist or real:sub(1, #dist + 1) == dist .. "/" then
            error("--install must point at an AddOns folder, not the repo root or dist/: " .. installPath)
        end
    end
    sh("mkdir -p " .. quote(DIST))
    if not only then
        sh("rm -f " .. quote(DIST) .. "/*.zip")
    end

    local results, matched = {}, false
    if not only or only == "Fettle" then
        matched = true
        results[#results + 1] = buildFettle()
    end
    for _, spec in ipairs(dofile("tools/standalones.lua")) do
        if not only or only == spec.name then
            matched = true
            results[#results + 1] = buildStandalone(spec)
        end
    end
    if not matched then
        error("--only " .. only .. " matches no build target")
    end
    local zips = {}
    for _, r in pairs(results) do zips[#zips + 1] = r.zip end
    writeSums(zips)
    if installPath then
        for _, r in pairs(results) do
            install(r, installPath)
        end
    end
end

main(arg or {})
