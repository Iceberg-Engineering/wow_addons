-- Tests for tools/build.lua against a throwaway fixture repo.
--   lua5.1 tests/build.lua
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
    os.execute("mkdir -p '" .. path:match("^(.*)/[^/]+$") .. "'")
    local f = assert(io.open(path, "w")); f:write(s); f:close()
end

local root = os.tmpname(); os.remove(root)
os.execute("mkdir -p '" .. root .. "/tools'")
os.execute("cp tools/build.lua '" .. root .. "/tools/'")
local function fixture()
    os.execute("rm -rf '" .. root .. "'/Fettle* '" .. root .. "'/Demo '" .. root .. "'/Legacy '" .. root .. "'/Standalone '" .. root .. "'/dist")
    write(root .. "/Fettle/Fettle.toc", "## Interface: 16001\n## Version: 1.2.3\nInit.lua\n")
    write(root .. "/Fettle/Init.lua", "-- core\n")
    write(root .. "/Fettle/Kit.lua", "-- kit\n")
    write(root .. "/Fettle_Demo/Fettle_Demo.toc", "## Interface: 16001\n## Version: 1.2.3\nHost.lua\nDemo.lua\n")
    write(root .. "/Fettle_Demo/Host.lua", "-- fettle host\n")
    write(root .. "/Fettle_Demo/Demo.lua", "-- demo code\n")
    write(root .. "/Standalone/Host.lua", "-- standalone host\n")
    write(root .. "/Demo/Demo.toc", "## Version: 0.4.0\nShared/Kit.lua\nShared/Host.lua\nSetup.lua\nDemo.lua\n")
    write(root .. "/Demo/Setup.lua", "-- setup\n")
    write(root .. "/Demo/CURSEFORGE.md", "listing notes\n")
    write(root .. "/tools/standalones.lua", [[return { { name = "Demo", module = "Fettle_Demo", fettleOnly = { "Host.lua" }, shared = { "Fettle/Kit.lua", "Standalone/Host.lua" } } }]])
end

fixture()
local out, code = run("cd '" .. root .. "' && lua5.1 tools/build.lua")
check(code == 0, "build succeeds: " .. out)
check(out:find("Fettle 1.2.3", 1, true), "reports the Fettle version")
local list = run("cd '" .. root .. "/dist' && unzip -Z1 Fettle-1.2.3.zip")
check(list:find("Fettle/Init.lua", 1, true) and list:find("Fettle_Demo/Demo.lua", 1, true), "Fettle zip holds core and modules: " .. list)
list = run("cd '" .. root .. "/dist' && unzip -Z1 Demo-0.4.0.zip")
check(list:find("Demo/Demo.lua", 1, true), "standalone has module code")
check(list:find("Demo/Shared/Host.lua", 1, true) and list:find("Demo/Shared/Kit.lua", 1, true), "standalone has shared files")
check(not list:find("Demo/Host.lua", 1, true), "Fettle-only host left out")
check(not list:find("CURSEFORGE.md", 1, true), "listing notes left out")
-- A TOC that lists a missing file fails the build.
fixture()
write(root .. "/Demo/Demo.toc", "## Version: 0.4.0\nNope.lua\n")
out, code = run("cd '" .. root .. "' && lua5.1 tools/build.lua")
check(code ~= 0 and out:find("Nope.lua", 1, true), "missing TOC file fails the build")

-- --install copies into an AddOns folder.
fixture()
os.execute("mkdir -p '" .. root .. "/AddOns'")
out, code = run("cd '" .. root .. "' && lua5.1 tools/build.lua --install AddOns")
check(code == 0, "install succeeds: " .. out)
check(io.open(root .. "/AddOns/Fettle_Demo/Demo.lua") ~= nil and io.open(root .. "/AddOns/Demo/Shared/Host.lua") ~= nil, "installed both builds")

-- Dotfiles are not shipped; a spec with no module ships its folder as is.
fixture()
write(root .. "/Fettle/.DS_Store", "junk")
write(root .. "/Legacy/Legacy.toc", "## Version: 2.0.0\nLegacy.lua\n")
write(root .. "/Legacy/Legacy.lua", "-- legacy\n")
write(root .. "/Legacy/DESCRIPTION.md", "listing\n")
write(root .. "/tools/standalones.lua", [[return { { name = "Legacy" } }]])
out, code = run("cd '" .. root .. "' && lua5.1 tools/build.lua")
check(code == 0, "legacy build succeeds: " .. out)
list = run("cd '" .. root .. "/dist' && unzip -Z1 Fettle-1.2.3.zip")
check(not list:find(".DS_Store", 1, true), "dotfiles left out")
list = run("cd '" .. root .. "/dist' && unzip -Z1 Legacy-2.0.0.zip")
check(list:find("Legacy/Legacy.lua", 1, true) and not list:find("DESCRIPTION.md", 1, true), "legacy folder shipped as is")

-- A module file that clashes with a standalone file fails.
fixture()
write(root .. "/Demo/Demo.lua", "-- clash\n")
out, code = run("cd '" .. root .. "' && lua5.1 tools/build.lua")
check(code ~= 0 and out:find("exists in both", 1, true), "file clash fails")

-- A TOC without a version fails.
fixture()
write(root .. "/Demo/Demo.toc", "Shared/Kit.lua\nShared/Host.lua\nSetup.lua\nDemo.lua\n")
out, code = run("cd '" .. root .. "' && lua5.1 tools/build.lua")
check(code ~= 0 and out:find("no ## Version", 1, true), "missing version fails")

-- Modules without a core fail with a clear message.
fixture()
os.execute("rm -rf '" .. root .. "/Fettle'")
out, code = run("cd '" .. root .. "' && lua5.1 tools/build.lua")
check(code ~= 0 and out:find("no Fettle/ core folder", 1, true), "missing core fails")

-- Bad arguments fail.
fixture()
out, code = run("cd '" .. root .. "' && lua5.1 tools/build.lua --install")
check(code ~= 0 and out:find("needs a value", 1, true), "--install without a path fails")
out, code = run("cd '" .. root .. "' && lua5.1 tools/build.lua --only Typo")
check(code ~= 0 and out:find("matches no build target", 1, true), "--only typo fails")
out, code = run("cd '" .. root .. "' && lua5.1 tools/build.lua --install .")
check(code ~= 0 and out:find("not the repo root", 1, true), "--install into the repo root fails")

-- A module TOC whose version differs from Fettle's fails the build.
fixture()
write(root .. "/Fettle_Demo/Fettle_Demo.toc", "## Interface: 16001\n## Version: 1.0.0\nHost.lua\nDemo.lua\n")
out, code = run("cd '" .. root .. "' && lua5.1 tools/build.lua")
check(code ~= 0 and out:find("version 1.0.0 but Fettle is 1.2.3", 1, true), "module version drift fails: " .. out)
write(root .. "/Fettle_Demo/Fettle_Demo.toc", "## Interface: 16001\n## Version: 1.2.3\nHost.lua\nDemo.lua\n")
out, code = run("cd '" .. root .. "' && lua5.1 tools/build.lua")
check(code == 0, "matching module version builds: " .. out)

-- Reproducible: two builds (touching the sources in between) give the
-- same bytes, and SHA256SUMS lists every zip.
local function sums()
    local f = io.open(root .. "/dist/SHA256SUMS")
    local text = f and f:read("*a") or ""
    if f then f:close() end
    return text
end
fixture()
out, code = run("cd '" .. root .. "' && lua5.1 tools/build.lua")
local first = sums()
check(code == 0 and first:find("Fettle%-1%.2%.3%.zip") and first:find("Demo%-0%.4%.0%.zip"), "SHA256SUMS lists the zips: " .. first)
os.execute("sleep 1; touch '" .. root .. "/Fettle/Init.lua'; chmod 600 '" .. root .. "/Demo/Setup.lua'")
out, code = run("cd '" .. root .. "' && lua5.1 tools/build.lua")
check(code == 0 and sums() == first, "a second build gives the same bytes")
out, code = run("cd '" .. root .. "' && SOURCE_DATE_EPOCH=1700000000 lua5.1 tools/build.lua")
local epochHash = sums():match("(%x+)%s+Demo%-0%.4%.0%.zip")
check(code == 0 and epochHash and #epochHash == 64 and epochHash ~= first:match("(%x+)%s+Demo%-0%.4%.0%.zip"),
    "SOURCE_DATE_EPOCH sets the file times: " .. out)
-- --only: the checksums list only the zip built.
out, code = run("cd '" .. root .. "' && lua5.1 tools/build.lua --only Demo")
check(code == 0 and sums():find("Demo%-0%.4%.0%.zip") and not sums():find("Fettle%-"), "--only lists only its zip: " .. sums())
list = run("cd '" .. root .. "/dist' && unzip -Z1 Demo-0.4.0.zip")
local entries = {}
for line in list:gmatch("[^\n]+") do if line:find("^Demo/") then entries[#entries + 1] = line end end
local inOrder = true
for i = 2, #entries do if entries[i - 1] > entries[i] then inOrder = false end end
check(#entries > 3 and inOrder, "zip entries are in sorted order")
out = run("cd '" .. root .. "/dist' && unzip -Z -l Demo-0.4.0.zip Demo/Setup.lua")
check(out:find("-rw-r--r--", 1, true), "fixed file permissions: " .. out)

-- Test tools (Fettle_Probe) and listing art never ship; media is kept once
-- in the repo and assembled into the standalone.
fixture()
write(root .. "/Fettle_Probe/Fettle_Probe.toc", "## Version: 1.2.3\nProbe.lua\n")
write(root .. "/Fettle_Probe/Probe.lua", "-- probe\n")
write(root .. "/Fettle/CURSEFORGE.md", "listing\n")
write(root .. "/Fettle/media/fonts/Body.ttf", "font")
write(root .. "/Fettle_Demo/media/logo.tga", "logo")
write(root .. "/Demo/media/icon-400.png", "art")
write(root .. "/Demo/media/icon.svg", "art")
write(root .. "/tools/standalones.lua", [[return { { name = "Demo", module = "Fettle_Demo", fettleOnly = { "Host.lua" }, shared = { "Fettle/Kit.lua", "Standalone/Host.lua" }, fonts = "Fettle/media/fonts" } }]])
out, code = run("cd '" .. root .. "' && lua5.1 tools/build.lua")
check(code == 0, "media build succeeds: " .. out)
list = run("cd '" .. root .. "/dist' && unzip -Z1 Fettle-1.2.3.zip")
check(not list:find("Fettle_Probe", 1, true), "the probe is never shipped")
check(not list:find("CURSEFORGE.md", 1, true), "Fettle's listing notes left out")
list = run("cd '" .. root .. "/dist' && unzip -Z1 Demo-0.4.0.zip")
check(list:find("Demo/media/fonts/Body.ttf", 1, true), "standalone gets the shared fonts")
check(list:find("Demo/media/logo.tga", 1, true), "standalone gets the module's media")
check(not list:find("icon-400.png", 1, true) and not list:find(".svg", 1, true), "listing art left out")
write(root .. "/Demo/media/logo.tga", "other logo")
out, code = run("cd '" .. root .. "' && lua5.1 tools/build.lua")
check(code ~= 0 and out:find("logo.tga is in both", 1, true), "a media clash fails: " .. out)
-- Listing art in both media folders is no clash (neither ships).
os.execute("rm '" .. root .. "/Demo/media/logo.tga'")
write(root .. "/Fettle_Demo/media/icon.svg", "art")
out, code = run("cd '" .. root .. "' && lua5.1 tools/build.lua")
check(code == 0, "never-shipped files don't clash: " .. out)
-- A fonts path that doesn't exist fails instead of shipping no fonts.
write(root .. "/tools/standalones.lua", [[return { { name = "Demo", module = "Fettle_Demo", fettleOnly = { "Host.lua" }, shared = { "Fettle/Kit.lua", "Standalone/Host.lua" }, fonts = "Fettle/media/font" } }]])
out, code = run("cd '" .. root .. "' && lua5.1 tools/build.lua")
check(code ~= 0 and out:find("Fettle/media/font/ not found", 1, true), "a missing fonts folder fails: " .. out)

-- The real repo: every media file the standalones use at run time is in
-- their zips (the fonts Standalone/Host.lua names, the logo and dot).
local repoOut, repoCode = run("SOURCE_DATE_EPOCH=1700000000 lua5.1 tools/build.lua")
check(repoCode == 0, "the real repo builds: " .. repoOut)
local hostSrc = io.open("Standalone/Host.lua"):read("*a")
local fonts = {}
for f in hostSrc:gmatch('font%("([^"]+%.ttf)"%)') do fonts[#fonts + 1] = f end
check(#fonts == 4, "found the standalone host's fonts")
for _, spec in ipairs(dofile("tools/standalones.lua")) do
    local zip = run("ls dist/" .. spec.name .. "-*.zip"):match("(dist/[^\n]+%.zip)")
    local names = zip and run("unzip -Z1 " .. zip) or ""
    for _, f in ipairs(fonts) do
        check(names:find(spec.name .. "/media/fonts/" .. f, 1, true), spec.name .. " zip has " .. f)
    end
    check(names:find(spec.name .. "/media/logo.tga", 1, true) and names:find(spec.name .. "/media/dot.tga", 1, true),
        spec.name .. " zip has its logo and dot")
end

os.execute("rm -rf '" .. root .. "'")
print(("%d passed, %d failed"):format(passes, failures))
os.exit(failures == 0 and 0 or 1)
