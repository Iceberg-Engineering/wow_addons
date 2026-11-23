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

local function sh(cmd)
    local ok = os.execute(cmd)
    if ok ~= 0 and ok ~= true then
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
    return os.execute("test -d " .. quote(path)) == 0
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
    local v = readFile(toc):match("\n## Version:%s*([^\r\n]+)") or readFile(toc):match("^## Version:%s*([^\r\n]+)")
    return v and v:gsub("%s+$", "") or "0.0.0"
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

-- Fettle's addon folders, core first.
local function fettleFolders()
    local out = {}
    if isDir("Fettle") then out[1] = "Fettle" end
    for _, dir in ipairs(lines("find . -maxdepth 1 -type d -name 'Fettle_*' | sort")) do
        out[#out + 1] = dir:gsub("^%./", "")
    end
    return out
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
        sh("cp -R " .. quote(folder) .. " " .. quote(stage .. "/" .. folder))
    end
    local zip = ("Fettle-%s.zip"):format(version)
    sh(("cd %s && rm -f %s && zip -qr %s %s"):format(quote(stage), quote("../" .. zip), quote("../" .. zip), table.concat(folders, " ")))
    print(("Fettle %s: %s (%d folders)"):format(version, DIST .. "/" .. zip, #folders))
    return { stage = stage, folders = folders }
end

-- Docs that stay in the repo and are not shipped inside the zip.
local SKIP = { ["CURSEFORGE.md"] = true, ["DESCRIPTION.md"] = true }

local function buildStandalone(spec)
    local name = spec.name
    if not isDir(spec.module) then
        print(("%s: %s/ not in the repo yet, skipped"):format(name, spec.module))
        return nil
    end
    local stage = DIST .. "/standalone/" .. name
    sh("rm -rf " .. quote(stage))
    sh("mkdir -p " .. quote(stage))
    -- 1. The standalone's own folder: TOC, setup, docs, media.
    for _, entry in ipairs(lines("ls -A " .. quote(name))) do
        if not SKIP[entry] then
            sh("cp -R " .. quote(name .. "/" .. entry) .. " " .. quote(stage .. "/" .. entry))
        end
    end
    -- 2. The module's code (not its TOC or its Fettle-only files).
    local moduleOnly = {}
    for _, f in ipairs(spec.fettleOnly or {}) do moduleOnly[f] = true end
    for _, entry in ipairs(lines("ls -A " .. quote(spec.module))) do
        local skip = moduleOnly[entry] or entry:find("%.toc$") or entry == "media"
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
        sh("mkdir -p " .. quote(stage .. "/Shared"))
        for _, file in ipairs(spec.shared) do
            local base = file:match("([^/]+)$")
            sh("cp " .. quote(file) .. " " .. quote(stage .. "/Shared/" .. base))
        end
    end
    checkToc(stage, name .. ".toc")
    local version = tocVersion(stage .. "/" .. name .. ".toc")
    local zip = ("%s-%s.zip"):format(name, version)
    sh(("cd %s && rm -f %s && zip -qr %s %s"):format(quote(DIST .. "/standalone"), quote("../" .. zip), quote("../" .. zip), quote(name)))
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
        if args[i] == "--install" then
            installPath = args[i + 1]
            i = i + 2
        elseif args[i] == "--only" then
            only = args[i + 1]
            i = i + 2
        else
            error("unknown argument: " .. tostring(args[i]))
        end
    end
    if installPath and not isDir(installPath) then
        error("AddOns folder not found: " .. installPath)
    end
    sh("mkdir -p " .. quote(DIST))

    local results = {}
    if not only or only == "Fettle" then
        results[#results + 1] = buildFettle()
    end
    for _, spec in ipairs(dofile("tools/standalones.lua")) do
        if not only or only == spec.name then
            results[#results + 1] = buildStandalone(spec)
        end
    end
    if installPath then
        for _, r in pairs(results) do
            install(r, installPath)
        end
    end
end

main(arg or {})
