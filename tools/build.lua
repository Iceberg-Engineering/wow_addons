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
-- Needs: a POSIX shell with cp, mkdir, rm, find and zip.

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

-- Fettle_* folders that are test tools, never shipped (for example the
-- secrets probe, roadmap 1.4).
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

-- Files never shipped: editor and OS junk.
local ZIP_EXCLUDE = "-x '*.DS_Store' -x '*.swp' -x '*/.*'"

local function zipFolders(dir, zip, folders)
    local quoted = {}
    for i, f in ipairs(folders) do quoted[i] = quote(f) end
    sh(("cd %s && rm -f %s && zip -qr %s %s %s"):format(quote(dir), quote("../" .. zip), quote("../" .. zip),
        table.concat(quoted, " "), ZIP_EXCLUDE))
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
        local own = "\n" .. readFile(folder .. "/" .. folder .. ".toc")
        local v = own:match("\n## Version:%s*([^\r\n]+)")
        if v and v:gsub("%s+$", "") ~= version then
            error(("%s/%s.toc has version %s but Fettle is %s"):format(folder, folder, v, version))
        end
        sh("cp -R " .. quote(folder) .. " " .. quote(stage .. "/" .. folder))
    end
    local zip = ("Fettle-%s.zip"):format(version)
    zipFolders(stage, zip, folders)
    print(("Fettle %s: %s (%d folders)"):format(version, DIST .. "/" .. zip, #folders))
    return { stage = stage, folders = folders }
end

-- Docs that stay in the repo and are not shipped inside the zip.
local SKIP = { ["CURSEFORGE.md"] = true, ["DESCRIPTION.md"] = true }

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
        if not SKIP[entry] and not entry:find("^%.") then
            sh("cp -R " .. quote(name .. "/" .. entry) .. " " .. quote(stage .. "/" .. entry))
        end
    end
    -- 2. The module's code (not its TOC or its Fettle-only files). A spec
    --    without a module ships its folder as it is (addons not ported yet).
    local moduleOnly = {}
    for _, f in ipairs(spec.fettleOnly or {}) do moduleOnly[f] = true end
    for _, entry in ipairs(spec.module and lines("ls -A " .. quote(spec.module)) or {}) do
        local skip = moduleOnly[entry] or entry:find("%.toc$") or entry == "media" or entry:find("^%.")
        if not skip then
            local target = stage .. "/" .. entry
            if exists(target) or isDir(target) then
                error(("%s: %s exists in both %s/ and %s/"):format(name, entry, name, spec.module))
            end
            sh("cp -R " .. quote(spec.module .. "/" .. entry) .. " " .. quote(target))
        end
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
    checkToc(stage, name .. ".toc")
    local version = tocVersion(stage .. "/" .. name .. ".toc")
    local zip = ("%s-%s.zip"):format(name, version)
    zipFolders(DIST .. "/standalone", zip, { name })
    print(("%s %s: %s"):format(name, version, DIST .. "/" .. zip))
    return { stage = DIST .. "/standalone", folders = { name } }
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
    if installPath then
        for _, r in pairs(results) do
            install(r, installPath)
        end
    end
end

main(arg or {})
