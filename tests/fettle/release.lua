-- Tests for tools/release_check.lua (roadmap R1.8): TOC versions and
-- changelogs agree, and release tags match both.
local T = dofile("tests/lib/wow.lua")

RELEASE_CHECK_LIB = true
local RC = assert(loadfile("tools/release_check.lua"))()
RELEASE_CHECK_LIB = nil

-- A fake repo: path -> text.
local files
local function use(f)
    files = f
    RC.io.read = function(path) return files[path] end
    RC.io.moduleTocs = function()
        local out = {}
        for path in pairs(files) do
            if path:match("^Fettle_[%w_]+/Fettle_[%w_]+%.toc$") then out[#out + 1] = path end
        end
        table.sort(out)
        return out
    end
end
local function toc(v) return "## Interface: 120005\n## Title: X\n## Version: " .. v .. "\n\nX.lua\n" end
local function problems(folder)
    for _, a in ipairs(RC.ADDONS) do
        if a.folder == folder then return (RC.checkAddon(a)) end
    end
end
local function has(list, words)
    for _, p in ipairs(list) do if p:find(words, 1, true) then return true end end
    return false
end

-- Released, with the next version unreleased on top: fine.
use({
    ["Huddle/Huddle.toc"] = toc("0.2.1"),
    ["Huddle/CHANGELOG.md"] = "# Huddle\n\n## 0.2.2 (unreleased)\n\n- next\n\n## 0.2.1 (2026-11-24)\n\n- fix one\n- fix two\n\n## 0.2.0 (2026-11-23)\n\n- old\n",
})
T.eq(#problems("Huddle"), 0, "released with an unreleased heading on top")
T.eq(RC.section(files["Huddle/CHANGELOG.md"], "0.2.1"), "- fix one\n- fix two", "a version's section")

-- The TOC bumped ahead of a release.
files["Huddle/Huddle.toc"] = toc("0.2.2")
T.check(has(problems("Huddle"), "not the newest released version 0.2.1"), "TOC bumped before the release commit")
files["Huddle/Huddle.toc"] = toc("0.2.1")

-- Badly formed headings, two unreleased, wrong order, unreleased below a release.
files["Huddle/CHANGELOG.md"] = "## 0.2.2 (soon)\n\n## 0.2.1 (2026-11-24)\n"
T.check(has(problems("Huddle"), "is not \"## X.Y.Z (YYYY-MM-DD)\""), "unknown heading note")
files["Huddle/CHANGELOG.md"] = "## 0.2.1 (2026-11-24)\n\n## 0.2.2 (2026-11-23)\n"
T.check(has(problems("Huddle"), "is not newer than"), "versions must go down")
files["Huddle/CHANGELOG.md"] = "## 0.2.2 (2026-11-25)\n\n## 0.2.1 (unreleased)\n"
T.check(has(problems("Huddle"), "only the top heading may be (unreleased)"), "unreleased only on top")
files["Huddle/CHANGELOG.md"] = "## 0.2.1 (unreleased)\n\n## 0.2.1 (2026-11-24)\n"
T.check(has(problems("Huddle"), "is not newer than"), "the unreleased heading must be a new version")
files["Huddle/CHANGELOG.md"] = "## 0.2.1 (2026-11-24)\n"
T.eq(#problems("Huddle"), 0, "just released")

-- Before the first release: the unreleased heading is the TOC version;
-- module TOCs carry Fettle's.
use({
    ["Fettle/Fettle.toc"] = toc("0.1.0"),
    ["Fettle/CHANGELOG.md"] = "## 0.1.0 (unreleased)\n\n- first\n",
    ["Fettle_LFG/Fettle_LFG.toc"] = toc("0.1.0"),
    ["Fettle_Units/Fettle_Units.toc"] = toc("0.1.0"),
})
T.eq(#problems("Fettle"), 0, "first release in the making")
files["Fettle_Units/Fettle_Units.toc"] = toc("0.0.9")
T.check(has(problems("Fettle"), "Fettle_Units/Fettle_Units.toc has version 0.0.9"), "module TOC version mismatch")
files["Fettle_Units/Fettle_Units.toc"] = toc("0.1.0")
files["Fettle/CHANGELOG.md"] = "## 0.2.0 (unreleased)\n"
T.check(has(problems("Fettle"), "is not the first release's version 0.2.0"), "first release version must match the TOC")

-- Tags.
use({
    ["Larder/Larder.toc"] = toc("0.2.2"),
    ["Larder/CHANGELOG.md"] = "## 0.2.2 (2026-11-25)\n\n- Well Fed in every language.\n\n## 0.2.1 (2026-11-24)\n\n- older\n",
})
local notes = os.tmpname()
local ok, folder = pcall(RC.checkTag, "larder-v0.2.2", notes)
T.check(ok and folder == "Larder", "a matching tag passes and names the addon")
local text = assert(io.open(notes)):read("*a")
os.remove(notes)
T.eq(text, "- Well Fed in every language.\n", "release notes are that version's section")
local err
ok, err = pcall(RC.checkTag, "larder-v0.2.3")
T.check(not ok and err:find("TOC says 0.2.2", 1, true), "tag ahead of the TOC refused")
ok, err = pcall(RC.checkTag, "nope-v1.0.0")
T.check(not ok and err:find("no addon with the tag prefix nope", 1, true), "unknown prefix refused")
ok, err = pcall(RC.checkTag, "larder-0.2.2")
T.check(not ok and err:find("is not <addon>-vX.Y.Z", 1, true), "badly formed tag refused")
files["Larder/CHANGELOG.md"] = "## 0.2.2 (2026-11-25)\n\n## 0.2.1 (2026-11-24)\n\n- older\n"
ok, err = pcall(RC.checkTag, "larder-v0.2.2")
T.check(not ok and err:find("section is empty", 1, true), "a release with no notes refused")
files["Larder/CHANGELOG.md"] = "## 0.2.3 (unreleased)\n\n## 0.2.2 (2026-11-25)\n"
ok, err = pcall(RC.checkTag, "larder-v0.2.2")
T.check(not ok and err:find("top CHANGELOG.md heading must be", 1, true), "a release tag needs its version dated on top")

-- Fettle's first release (roadmap "Release 0.1.0 (Beta)"): one version
-- whose notes are grouped under "### " area headings, which are not
-- version headings and go into the release notes as they are.
use({
    ["Fettle/Fettle.toc"] = toc("0.1.0"),
    ["Fettle/CHANGELOG.md"] = "# Fettle\n\n## 0.1.0 (2026-12-01)\n\nFirst.\n\n### Getting started\n\n- one\n\n### Skins\n\n- two\n",
    ["Fettle_Skins/Fettle_Skins.toc"] = toc("0.1.0"),
})
T.eq(#problems("Fettle"), 0, "area headings inside a version are allowed")
notes = os.tmpname()
ok, folder = pcall(RC.checkTag, "fettle-v0.1.0", notes)
T.check(ok and folder == "Fettle", "fettle-v0.1.0 passes and names Fettle")
text = assert(io.open(notes)):read("*a")
os.remove(notes)
T.eq(text, "First.\n\n### Getting started\n\n- one\n\n### Skins\n\n- two\n", "the area headings are kept in the release notes")

-- The real repository agrees with itself.
RC.io.read = function(path)
    local f = io.open(path, "rb")
    if not f then return nil end
    local s = f:read("*a")
    f:close()
    return s
end
RC.io.moduleTocs = function()
    local out = {}
    local find = io.popen("find . -maxdepth 2 -path './Fettle_*/Fettle_*.toc' | sort")
    for path in find:lines() do out[#out + 1] = (path:gsub("^%./", "")) end
    find:close()
    return out
end
for _, a in ipairs(RC.ADDONS) do
    if RC.io.read(a.folder .. "/CHANGELOG.md") and RC.io.read(a.folder .. "/" .. a.folder .. ".toc") then
        local list = RC.checkAddon(a)
        T.eq(#list, 0, a.folder .. " in the repo agrees with its changelog" .. (list[1] and (": " .. list[1]) or ""))
    end
end

T.done("release")
