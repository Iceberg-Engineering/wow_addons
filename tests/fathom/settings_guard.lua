-- Roadmap R2.5: imported and saved settings can't break a module (round 2
-- review R2-1, R2-2, R2-5 to R2-8). Settings are checked against their
-- defaults when a module loads (Fathom's core and the standalone host),
-- numbers clamped to the settings' slider ranges, share strings sized
-- before inflating, positions and theme values checked where they are
-- read, imported theme names held to the theme editor's rules.
local T = dofile("tests/lib/wow.lua")

local function hex(h) return (h:gsub("%x%x", function(x) return string.char(tonumber(x, 16)) end)) end

-- The last printed line matching pattern, and how many did.
local function printedMatching(pattern)
    local n, last = 0, nil
    for _, line in ipairs(T.world.printed) do
        if line:find(pattern) then n, last = n + 1, line end
    end
    return last, n
end

local function same(a, b)
    if type(a) ~= "table" or type(b) ~= "table" then return a == b end
    for k, v in pairs(a) do if not same(v, b[k]) then return false end end
    for k in pairs(b) do if a[k] == nil then return false end end
    return true
end

local function copy(v)
    if type(v) ~= "table" then return v end
    local out = {}
    for k, x in pairs(v) do out[k] = copy(x) end
    return out
end

local function boot(sv, on, extra)
    T.reset()
    _G.GameTooltip = T.newObject("GameTooltip", "GameTooltip")
    T.world.units.player = { name = "Tester", class = "PRIEST", isPlayer = true, health = 10, maxHealth = 10 }
    T.world.sv = sv
    T.addon("Fathom_Units")
    T.addon("Fathom_ActionBars")
    T.addon("Fathom_Group")
    for _, name in ipairs(extra or {}) do T.addon(name) end
    local F = T.loadAddon("Fathom", { modulesOn = on })
    T.login()
    return F
end

local enc
local function make(payload)
    return "!FTL1!" .. enc.EncodeBase64(enc.CompressString("CBOR" .. T.cbor(payload)))
end

local MONO = "Interface\\AddOns\\Fathom\\media\\fonts\\JetBrainsMono-Regular.ttf"

---------------------------------------------------------------------------
-- R2-1: a loaded module's hand-edited settings
---------------------------------------------------------------------------

local F = boot({ FathomDB = { profiles = { Default = {
    Units = { player = 5, cast = { target = { width = "wide", height = 30 } }, classColours = "yes" },
    ActionBars = { bar1 = { size = 1e9, spacing = -40, showHotkeys = false } },
}, Other = { Units = { target = "x", focus = { width = 300 } } } } } }, true)
T.eq(F.Modules.state.Units.status, "loaded", "Units loads with Units.player = 5")
T.eq(F.Modules.state.ActionBars.status, "loaded", "ActionBars loads")
local units = F.hosts.Units:GetDB()
T.eq(type(units.player), "table", "the bad frame settings are back to their defaults")
T.eq(units.player.width, 220, "with the default width")
T.eq(units.cast.target.width, 220, "a wrong-typed number goes back to its default")
T.eq(units.cast.target.height, 30, "a good value next to it stays")
T.eq(units.classColours, true, "a wrong-typed switch goes back to its default")
local bars = F.hosts.ActionBars:GetDB()
T.eq(bars.bar1.size, 64, "a huge size is clamped to the slider's top")
T.eq(bars.bar1.spacing, 0, "a negative spacing to its bottom")
T.eq(bars.bar1.showHotkeys, false, "a good value stays")
local line, count = printedMatching("damaged")
T.eq(count, 1, "one line says what was reset")
T.check(line and line:find("Units.player (profile Default)", 1, true) and line:find("ActionBars.bar1.size", 1, true),
    "naming the settings")
T.check(line and line:find("Some saved settings were damaged", 1, true) and line:sub(-1) == ".", "as a whole sentence")
T.check(not line:find("more", 1, true), "with no count when all are named")
-- A profile that isn't active is repaired too.
local other = F.DB.GetProfile("Other")
T.eq(rawget(other.Units, "target"), nil, "an inactive profile's bad setting is removed")
T.eq(other.Units.focus.width, 300, "and its good one kept")
T.check(line and line:find("Units.target (profile Other)", 1, true), "named with its profile")

---------------------------------------------------------------------------
-- R2-1: global scope (Huddle in Fathom) and character scope (Larder in
-- Fathom), and the count past eight names
---------------------------------------------------------------------------

F = boot({
    FathomDB = { global = { LFG = { sortDesc = "x", sortKey = "name" } } },
    FathomCharDB = { char = { Larder = { ignore = 5, enabled = "x", order = 1, buffFood = "x", xpFood = 1, bandage = 1,
        perCharacter = 1, buffMacro = 1, spec = 1, weights = 1, xpReminder = true } } },
}, true, { "Fathom_Larder", "Fathom_LFG" })
T.eq(F.Modules.state.Larder.status, "loaded", "Larder loads in Fathom with bad character settings")
local lchar = F.DB.char.char.Larder
T.eq(type(lchar.ignore), "table", "a character-scope setting is repaired")
T.eq(rawget(lchar, "spec"), nil, "every bad one")
T.eq(lchar.xpReminder, true, "a good one kept")
line, count = printedMatching("damaged")
T.eq(count, 1, "one line")
T.check(line and line:find("Larder.ignore", 1, true), "naming them")
T.check(line and line:find(" and 2 more%.$"), "at most eight names, and a count for the rest")
T.eq(F.Modules.Load("LFG"), true, "Huddle loads in Fathom")
T.check(F.DB.account.global.LFG.sortDesc ~= "x", "a global-scope setting is repaired")
T.eq(F.DB.account.global.LFG.sortKey, "name", "a good one kept")
T.eq(select(2, printedMatching("damaged")), 1, "no second line")

---------------------------------------------------------------------------
-- R2-1: an import for a module that isn't loaded, checked when it loads
---------------------------------------------------------------------------

F = boot({ FathomDB = { modules = { Units = false, Group = false } } })
enc = C_EncodingUtil
T.eq(F.Modules.state.Units.status, "off", "Units starts off")
local d = assert(F.Share.Decode(make({ v = 1, kind = "profile", name = "Shared", profile = {
    Units = { player = 5, focus = { width = 5000, height = 30 } },
} })))
T.eq(d.profile.Units.player, 5, "an unloaded module's settings are only plain data at import")
assert(F.Share.Import(d, "Shared"))
assert(F.Profiles.SetCharacter("Shared"))
T.eq(F.DB.activeName, "Shared", "the imported profile is active")
T.eq(F.Modules.SetEnabled("Units", true), "loaded", "switching Units on loads it")
units = F.hosts.Units:GetDB()
T.eq(units.player.width, 220, "Units.player = 5 is back to its default")
T.eq(units.focus.width, 400, "the imported width is clamped to the slider")
T.eq(units.focus.height, 30, "a good value stays")
line, count = printedMatching("damaged")
T.eq(count, 1, "one line when the module loads")
T.check(line and line:find("Units.player (profile Shared)", 1, true), "naming the profile")
-- At most one line a session.
F.DB.GetProfile("Shared").Group = { party = 9 }
F.Modules.SetEnabled("Group", true)
T.eq(F.hosts.Group:GetDB().party.width, 120, "a later module is still repaired")
T.eq(select(2, printedMatching("damaged")), 1, "but no second line")

---------------------------------------------------------------------------
-- R2-1: the standalone builds (Standalone/Host.lua)
---------------------------------------------------------------------------

T.reset()
T.world.sv = { LarderCharDB = { ignore = 5, enabled = "yes", order = "potion" } }
local L = T.loadStandalone("Larder")
T.login()
local ldb = L.host:GetDB()
T.eq(type(ldb.ignore), "table", "Larder's ignore list is a table again")
T.eq(ldb.enabled, true, "a wrong-typed switch goes back to its default")
T.eq(ldb.order, "potion", "a good value stays")
line, count = printedMatching("damaged")
T.eq(count, 1, "one line")
T.check(line and line:find("Some saved settings were damaged and have been reset: ", 1, true)
    and line:find("ignore", 1, true) and line:find("Larder", 1, true), "naming what was reset")
L.host:GetDB()
T.eq(select(2, printedMatching("damaged")), 1, "checked once a session")
-- Huddle too, and its window position.
T.reset()
T.world.sv = { HuddleDB = { sortDesc = "x", point = { "NOWHERE", "CENTER", 1, 2 } } }
local H = T.loadStandalone("Huddle")
T.login()
local hdb = H.GetDB()
T.eq(hdb.sortDesc, false, "Huddle's wrong-typed switch reset")
T.eq(hdb.point, nil, "a window position with an unknown anchor is dropped")
-- The standalone host's own check: numbers that aren't finite, nested
-- tables, lists as one value, and the count past eight names.
T.reset()
local sns = {}
assert(loadfile("Standalone/Host.lua"))("TestAddon", sns)
local sdefaults = { nested = { n = 1, keep = true }, list = { 1, 2 }, open = {}, flag = true }
for i = 1, 9 do sdefaults["n" .. i] = i end
local shost = sns.NewStandaloneHost({ key = "Test", title = "Test", savedVar = "TestDB", defaults = sdefaults })
_G.TestDB = { nested = { n = math.huge, keep = false }, list = { 5 }, open = { anything = "x" }, n1 = 0 / 0, n2 = -math.huge,
    n3 = "3", n4 = 4.5, n5 = 1e300, n6 = {}, n7 = true, n8 = math.huge, n9 = 0 / 0, flag = 1 }
local sdb = shost:GetDB()
T.eq(sdb.n1, 1, "NaN goes back to its default")
T.eq(sdb.n2, 2, "minus infinity too")
T.eq(sdb.n3, 3, "a string where a number belongs too")
T.eq(sdb.n4, 4.5, "an ordinary number stays")
T.eq(sdb.n5, 1e300, "a big but finite one too (no limits in a standalone)")
T.eq(sdb.nested.n, nil, "infinity inside a checked table is removed")
T.eq(sdb.nested.keep, false, "a good value next to it stays")
T.eq(sdb.list[1], 5, "a list is one value")
T.eq(sdb.open.anything, "x", "an open table is free-form")
line, count = printedMatching("damaged")
T.eq(count, 1, "one line")
T.check(line and line:find("and 1 more%.$"), "eight names and a count: " .. tostring(line))
local listed = line and line:match("have been reset: (.-) and 1 more%.$") or ""
local names = {}
for name in listed:gmatch("[^,]+") do names[#names + 1] = name end
T.eq(#names, 8, "exactly eight names before the count")

---------------------------------------------------------------------------
-- R2-2: huge numbers in an import, the module loaded
---------------------------------------------------------------------------

F = boot({}, true, { "Fathom_DataBars" })
enc = C_EncodingUtil
d = assert(F.Share.Decode(make({ v = 1, kind = "profile", name = "Big", profile = {
    ActionBars = { bar1 = { size = 999999999, perRow = -999999999, buttons = 6 } },
    Units = { player = { width = 1e8 } },
    Group = { party = { height = 0 } },
} })))
T.eq(d.profile.ActionBars.bar1.size, 64, "bar 1's size clamped to 64")
T.eq(d.profile.ActionBars.bar1.perRow, 1, "buttons per row clamped to 1")
T.eq(d.profile.ActionBars.bar1.buttons, 6, "an ordinary number untouched")
T.eq(d.profile.Units.player.width, 400, "unit frame width clamped")
T.eq(d.profile.Group.party.height, 20, "party frame height clamped")
-- Every module's defaults sit inside its sliders' ranges.
T.check(F.DB.limits.Units and F.DB.limits.ActionBars and F.DB.limits.Group and F.DB.limits.DataBars, "limits from each module's sliders")
for key, limits in pairs(F.DB.limits) do
    local defaults = F.DB.ACCOUNT.profiles["?"][key]
    for path, lim in pairs(limits) do
        local v = defaults
        for part in path:gmatch("[^.]+") do v = v and v[part] end
        T.check(type(v) == "number" and v >= lim[1] and v <= lim[2], key .. "." .. path .. " default inside its slider")
    end
end

---------------------------------------------------------------------------
-- R2-5: share strings are sized before they are inflated
---------------------------------------------------------------------------

local S = F.Share
local inflated = 0
local realInflate = enc.DecompressString
enc.DecompressString = function(...) inflated = inflated + 1 return realInflate(...) end
-- 200 000 zero bytes as real deflate (zlib, raw): 211 bytes.
local BOMB = hex("edc13101000000c2a0f54f6d067fa0" .. ("00"):rep(193) .. "80d700")
T.eq(#BOMB, 211, "the test's bomb is 211 bytes")
T.eq(select(2, S.Decode("!FTL1!" .. enc.EncodeBase64(BOMB))), "that string is damaged or incomplete", "a bomb is refused")
T.eq(inflated, 0, "before the game inflates it")
S.MAX_INPUT = 1e6
T.eq(select(2, S.Decode("!FTL1!" .. enc.EncodeBase64(("\0"):rep(S.MAX_PACKED + 1)))), "that string is damaged or incomplete",
    "an encoded payload over the cap refused")
S.MAX_INPUT = 16 * 1024
T.eq(inflated, 0, "without inflating")
assert(S.Decode(make({ v = 1, kind = "profile", name = "Ok", profile = {} })))
T.eq(inflated, 1, "a good string is inflated once")
-- The encoded cap comes before the size reader.
local realReader, read = S.InflatedSizeWithin, 0
S.InflatedSizeWithin = function(...) read = read + 1 return realReader(...) end
S.MAX_INPUT = 1e6
S.Decode("!FTL1!" .. enc.EncodeBase64(("\0"):rep(S.MAX_PACKED + 1)))
T.eq(read, 0, "a payload over 12 KB never reaches the size reader")
S.Decode("!FTL1!" .. enc.EncodeBase64(("\0"):rep(S.MAX_PACKED)))
T.eq(read, 1, "one at the cap does")
S.MAX_INPUT = 16 * 1024
S.InflatedSizeWithin = realReader
-- A stream the reader can't follow (a format it doesn't know) is inflated
-- anyway, under the encoded cap, and checked after.
local realPack = enc.CompressString
enc.CompressString = function(text) return "\6" .. text end -- block type 3: no deflate reading parses
local realInflate2 = realInflate
realInflate = function(text)
    -- Valid CBOR for a good profile, padded past 64 KB: only the size check
    -- after inflating can refuse it.
    if text == "\6big" then
        local big = "CBOR" .. T.cbor({ v = 1, kind = "profile", name = "Big", profile = {}, pad = ("x"):rep(S.MAX_DATA) })
        assert(#big > S.MAX_DATA and C_EncodingUtil.DeserializeCBOR(big).name == "Big")
        return big
    end
    if text:sub(1, 1) == "\6" then return text:sub(2) end
    return realInflate2(text)
end
T.eq(S.InflatedSizeWithin("\6CBOR{}", S.MAX_DATA), nil, "the reader can't follow it")
inflated = 0
d = S.Decode(make({ v = 1, kind = "profile", name = "Odd", profile = {} }))
T.eq(d and d.name, "Odd", "an unknown format still imports")
T.eq(inflated, 1, "inflated by the game")
T.eq(select(2, S.Decode("!FTL1!" .. enc.EncodeBase64("\6big"))), "that string is damaged or incomplete",
    "and is refused when it inflates past 64 KB")
T.eq(inflated, 2, "checked after inflating")
enc.CompressString = realPack
realInflate = realInflate2
enc.DecompressString = realInflate
-- The size reader on real deflate streams (made with zlib).
local FIXED = hex("cb48cdc9c957c84022cbf38b725200")
T.check(S.InflatedSizeWithin(FIXED, 23), "fixed codes: 23 bytes")
T.check(not S.InflatedSizeWithin(FIXED, 22), "one byte over the limit is refused")
local DYN = hex("3556db61243108fba70a5a33cffe3b5849cce62ed9643c362009618be8570f5fe12fe72d7ecb78890f333dd75abcb985c00a7e86ed337e86c773d7b37c9391cbd30c2f5734fed5dbd071d17a7fb8e7a2e1b5c1824514c3e120444f45e177d9eb729c1fce87a3173c7a1ae72c8fe25a608f0f3e190e5fdcc8929a2118d8b6336c18738b793dbf92f0392f2bd25834f367052894792288f2ce9d603db9ceaa7860aca188cd4c64e3f8694614b0202cf05a3d5680b4467f3beb76f336213961843c8250c71491cdb4f5449dc1bdb9a15ac701173250b68f00a772c7394a8a60e1f761526f819d316c983b21c6a38e19264dd00988700e71dcc832012f80220979b8588adb485693d88353b5a62f27a01e78a94e19817c5023ff61b7882d6a216e7975a0083989e9fc7a4a637a43415912190e70c1773a8948b02e637d059e7353f96bc5491597b1137213c65428440395b0bcfa443c975a088f992fe7300509ed59933491b86a467296dc3feea42baf0ed05bd288c4876de6195fde423fdc47e803d8353d02cbd93e5920101481ee7e277ddb545eccda20266f290109e07f632396255820fa4f6257eb141197ed5a34766cc5f951800844d7fc6b5b2e2c609dfdc7636d39a5be63fef1b515d5056457a7775e55948ea70472dc84144b2ef08479436cfc233bd7641d6c0ba1cefd84f4097c853d9505944730ed0f1d0fed51cfd04f668b6948d6d7ab0085f5b5481d892fa0edb5cc8fed0669103b6a28ca01aaddfa00e0912a5cce85c76c77f415b611a64556e805243f122c6d8bb9241d059bda8915799000b2acaf57ba5619aff7a885e7d862dbc8dc58160e1cca4acec996ca6b65225c0219fe82cce37a0286c80ddc218afa8c937b2a6a962f46795e5f7c3d5504143d41bf92c663d7a193a08f21507c6253db24d4d0cd3c6168e3f5efa38b25be0843e345716df0272690ff60051368cd06c3171ef4f56a9c4e3fd6c5345a8686d662169a63668a17e733e75c6f44197b0a7d8af43814eef573273fa9ca604f05109e93687472a9ab3063d8fcf792c0e25e52cdc1807a1b0361d918cc8dcba0427a2df9c55eaf316fae752f782e19074b0c4d026155f219aa83f66b5d9215cd7e5b28d03d6fc8c4b575bccf0df57815e626a26b088e3c8c00d4d7a19225cc43c38d9b69c24f6e797e47a1ac99cb58d9e09c476c46592658766312453518c3cc37df74bae618abc1c081a1203e796c4e88e0afd0a469d24144b073affd72afa2ba648be49668d30ec9c68802ea686e0a405e67d371928a9b1298684f7b44c29c6bab29d455943d5527bc199cb8487dd4a4e191f7ed1693c5db84ec8bfe054c64004aaf2f699e5a4e8b0829a6d4a2bc28f48dabe4e5806d695724bcc04fc4bc8bc4198162c8015d75c0d939b680216f41f227dd721ee3b748467e1c129895540f61709bafb92c092f7cd57171006cf00f307c267533a44e9818e09c4f987dab0c061b288e3c0dd2cddc75ef601b519defd475135b9dc2b6b08f014c51febe767ecc8d60a934339b4db01a22c31b8c827c052f2520f5423171c365eea2a6fb1c19630b08f139fedf014c67aa235a369a379f9723974e865890ae82f1c23171c3439dc0ab0d5679ed815e6f12b3ffe5f24910699dbce219d0e6650b08b5ae20ca61743520bf73fea40b0b4b53634a21792616f73d12ca8d9f7b9d2e94a2fa7fcd00e5359419ae5694b8cadaa76138c9fb2309b73d8ee4a29f7b51c5e167ead6378ece085847feef4d7bc527ee3db8227d969c7dda610fe98efb03")
T.check(S.InflatedSizeWithin(DYN, 3000), "dynamic codes: 3000 bytes")
T.check(not S.InflatedSizeWithin(DYN, 2999), "and not 2999")
T.check(not S.InflatedSizeWithin(BOMB, 64 * 1024), "the bomb is over 64 KB")
T.check(S.InflatedSizeWithin(BOMB, 200000), "and exactly 200 000 bytes")
T.eq(S.InflatedSizeWithin(DYN:sub(1, 600), 1e6), nil, "a cut-off stream doesn't parse")
T.eq(S.InflatedSizeWithin("\255\255\255", 1e6), nil, "nor does junk")
T.eq(S.InflatedSizeWithin(BOMB:sub(1, 100), 64 * 1024), false,
    "a stream is too big as soon as its output passes the limit, before it ends")
T.check(S.InflatedSizeWithin("\120\218" .. DYN .. "\0\0\0\0", 3000), "behind a zlib header")
T.check(not S.InflatedSizeWithin("\120\218" .. BOMB, 64 * 1024), "a bomb behind a zlib header refused")
T.check(S.InflatedSizeWithin(enc.CompressString(("y"):rep(70000)), 70000), "stored blocks counted")
T.eq(S.InflatedSizeWithin(enc.CompressString(("y"):rep(70000)), 69999), false, "and refused one byte over")

---------------------------------------------------------------------------
-- R2-6: bad saved positions fall back to the default
---------------------------------------------------------------------------

local goodPos = { "TOPLEFT", 40, -60, 1.25 }
F = boot({ FathomDB = { layouts = { Modern = {
    ["Units.player"] = { "NOWHERE", 1, 2 },
    ["Units.target"] = { "TOP", "x", 0 },
    ["Units.focus"] = { "TOP", 1e9, 0 },
    ["Units.pet"] = copy(goodPos),
} } } }, true)
local E = F.EditMode
local default = { E.Position("Units.player") }
T.check(default[1] ~= "NOWHERE" and type(default[2]) == "number" and type(default[3]) == "number", "a frame with a bad anchor has its default place")
T.check(type((select(2, E.Position("Units.target")))) == "number", "a bad number falls back")
local layout = F.DB.account.layouts.Modern
T.eq(rawget(layout, "Units.player"), nil, "the bad position is dropped at login")
T.eq(rawget(layout, "Units.target"), nil, "one with a bad number too")
T.eq(rawget(layout, "Units.focus"), nil, "one far off the screen too")
T.check(same(rawget(layout, "Units.pet"), goodPos), "a good one is kept as it was")
T.check(same({ E.Position("Units.pet") }, goodPos), "and used")
line = printedMatching("damaged")
T.check(line and line:find("layouts.Modern.Units.player", 1, true), "named in the line")
-- Bad positions written later are passed over when read.
rawset(layout, "Units.player", { "NOWHERE", 1, 2, 1 })
T.check(same({ E.Position("Units.player") }, default), "a bad position read later gives the default")
rawset(layout, "Units.player", { "TOP", 1, 2, 50 })
T.eq(select(4, E.Position("Units.player")), 2, "a scale out of range is held to 2")
E.PlaceAll()
-- Chat's windows (both builds): an unknown anchor gives a default place.
local chat = {}
assert(loadfile("Fathom_Chat/Core.lua"))("Fathom_Chat", chat)
local p = chat.Core.Sanitize({ windows = { { tabs = { { name = "A" } }, point = { "BOTTOMLEFT", "NOWHERE", 1, 2 } },
    { tabs = { { name = "B" } }, point = { "BOTTOMLEFT", "BOTTOMLEFT", 32, 95 } } } })
T.eq(p.windows[1].point[1], "CENTER", "a chat window with a bad anchor gets the centre")
T.check(same(p.windows[2].point, { "BOTTOMLEFT", "BOTTOMLEFT", 32, 95 }), "a good one is kept")

---------------------------------------------------------------------------
-- R2-7: bad theme tokens
---------------------------------------------------------------------------

F = boot({ FathomDB = {
    profiles = { Default = { theme = "Dusk" } },
    themes = { Dusk = { base = "neutral", accent = "orange", bg = { 2, 0, 0 }, text = { 1, 1, 1, 1 }, tint = { 1, 0 },
        fonts = { body = 5, head = MONO, nope = MONO }, fontSize = 1e9, edge = 2, useClassColours = "no", junk = 1 } },
} }, true)
local custom = F.DB.account.themes.Dusk
T.eq(custom.accent, nil, "a colour that is a string is dropped at login")
T.eq(custom.bg, nil, "a colour out of range too")
T.eq(custom.tint, nil, "a colour with two parts too")
T.check(same(custom.text, { 1, 1, 1, 1 }), "a good colour kept")
T.eq(custom.fonts.body, nil, "a font that isn't a file name dropped")
T.eq(custom.fonts.nope, nil, "a font role the theme doesn't have dropped")
T.eq(custom.fonts.head, MONO, "a good font kept")
T.eq(custom.fontSize, nil, "an absurd text size dropped")
T.eq(custom.edge, 2, "a good number kept")
T.eq(custom.useClassColours, nil, "a switch that isn't one dropped")
T.eq(custom.junk, nil, "an unknown key dropped")
line = printedMatching("damaged")
T.check(line and line:find("themes.Dusk.accent", 1, true), "named in the line")
-- Resolve checks too (values written after login).
custom.accent = "red"
custom.line = { "a", "b", "c" }
custom.fonts.body = {}
local t = F.Themes.Resolve("Dusk")
T.check(same(t.accent, F.Themes.builtin.neutral.accent), "a bad colour gives the base's")
T.check(same(t.line, F.Themes.builtin.neutral.line), "for each token")
T.eq(t.fonts.body, F.Themes.builtin.neutral.fonts.body, "a bad font gives the base's")
T.eq(t.text[1], 1, "good values still apply")
F.Themes.Apply(true)
T.eq(F.theme.key, "Dusk", "the theme is in use")
T.eq(type(F.theme.accent), "table", "with colours for every token")
EventRegistry:TriggerEvent("EditMode.Enter")
F.EditMode.Select("Units.player")
T.check(F.EditMode.HasPending() == false, "Edit Mode's overlays draw with it")
EventRegistry:TriggerEvent("EditMode.Exit")

---------------------------------------------------------------------------
-- R2-8: imported theme names follow the theme editor's rules
---------------------------------------------------------------------------

enc = C_EncodingUtil
local THEME = { base = "neutral", accent = { 1, 0, 0, 1 } }
for _, bad in ipairs({ "help", "copy", " Dusk", "a|cffbad", ("n"):rep(49), "" }) do
    d = assert(F.Share.Decode(make({ v = 1, kind = "profile", name = "T", profile = { theme = bad }, theme = THEME })))
    T.eq(d.themeName, nil, ("the theme name %q is refused"):format(bad))
    T.eq(d.theme, nil, "and its theme isn't made")
end
d = assert(F.Share.Decode(make({ v = 1, kind = "profile", name = "T", profile = { theme = "Ember" }, theme = THEME })))
T.eq(d.themeName, "Ember", "a good name is kept")
-- Import itself holds the name to the rules (a decoded table passed in).
d.themeName = "help"
local made = assert(F.Share.Import(d, "T1"))
T.eq(F.DB.GetProfile(made).theme, "Imported", "a name that breaks them becomes Imported")
local long = ("L"):rep(48)
assert(F.Themes.Copy("neutral", long))
d.themeName = long
made = assert(F.Share.Import(d, "T2"))
local got = F.DB.GetProfile(made).theme
T.eq(got, ("L"):rep(46) .. " 2", "a number added to a long name still fits")
T.check(F.Themes.CheckName(got) == got, "and follows the rules")

---------------------------------------------------------------------------
-- An error while loading at startup is passed on with its stack, and a
-- module loaded later still says what its check reset
---------------------------------------------------------------------------

T.reset()
_G.GameTooltip = T.newObject("GameTooltip", "GameTooltip")
T.world.units.player = { name = "Tester", class = "PRIEST", isPlayer = true, health = 10, maxHealth = 10 }
T.world.sv = { FathomDB = { modules = { Units = false }, profiles = { Default = { Units = { player = 5 } } } } }
T.addon("Fathom_Units")
local fathom = T.addon("Fathom")
local realLoad = fathom.load
fathom.load = function()
    realLoad()
    local previous = fathom.ns.OnDBReady
    fathom.ns.OnDBReady = function()
        if previous then previous() end
        error("startup boom")
    end
end
local errors = {}
local realHandler = _G.geterrorhandler
_G.geterrorhandler = function() return function(e) errors[#errors + 1] = e end end
assert(T.doLoad("Fathom"))
_G.geterrorhandler = realHandler
local thrown
for _, e in ipairs(errors) do
    if tostring(e):find("startup boom", 1, true) then thrown = tostring(e) end
end
T.check(thrown ~= nil, "the error is passed on to the error handler")
T.check(thrown and thrown:find("stack traceback", 1, true), "with the stack where it happened")
F = fathom.ns
T.login()
T.eq(F.Modules.SetEnabled("Units", true), "loaded", "a module switched on after the error loads")
T.check(printedMatching("Units.player"), "and its repair is reported (the startup flag was reset)")

---------------------------------------------------------------------------
-- Valid data is left byte-identical
---------------------------------------------------------------------------

-- The fixture is at the current schema (version 3, roadmap R4.3), so no
-- migration runs and anything that changes is the check's doing. Raid
-- settings sit at their sliders' ends and away from their defaults.
local VALID = {
    FathomDB = {
        version = 3,
        modules = { Units = true, ActionBars = true, Group = true, DataBars = true, LFG = true },
        global = { LFG = { mode = "hide", sortKey = "name", sortDesc = true, categoryID = 2 } },
        profiles = {
            Default = { theme = "Mine",
                DataBars = { enabled = false, xp = { width = 1200, height = 4, text = "full", rested = false, hideAtMax = false },
                    rep = { show = false, width = 80, height = 30, text = "none", showName = false } },
                Units = { player = { width = 300, healthText = "both" }, cast = { focus = { enabled = false } }, classColours = false },
                ActionBars = { bar1 = { size = 40, perRow = 6 }, showEmpty = true },
                Group = { party = { growth = "up", width = 150 },
                    raid = { enabled = false, hideGame = false, sortBy = "role", growth = "right", groupsPerLine = 8,
                        spacing = 0, groupSpacing = 40, width = 200, height = 16, showPower = true, powerHeight = 12,
                        nameLength = 0, showLeader = false },
                    raidTools = { enabled = true, hideGame = true } } },
            Healer = { Units = { pet = { height = 30 } },
                Group = { raid = { groupsPerLine = 1, width = 30, height = 80, nameLength = 12, powerHeight = 2 },
                    classColours = false } },
        },
        themes = { Mine = { base = "neutral", accent = { 1, 0.5, 0, 1 }, fonts = { head = MONO }, edge = 2 } },
        layouts = { Modern = { ["Units.player"] = { "TOPLEFT", 40, -60, 1.25 }, ["ActionBars.bar1"] = { "BOTTOM", 0, 20, 1 },
            ["Group.raid"] = { "TOPLEFT", 20, -200, 1 }, ["DataBars.xp"] = { "BOTTOM", 0, 2, 1 } } },
    },
}
local GUARDED = { "Fathom_DataBars", "Fathom_LFG" }
local before = copy(VALID)
F = boot(copy(VALID), nil, GUARDED)
T.eq(F.DB.SCHEMA, VALID.FathomDB.version, "the fixture is at the current schema")
T.eq(F.Modules.state.Units.status, "loaded", "the modules load")
T.eq(F.Modules.state.Group.status, "loaded", "raid settings included")
T.eq(F.Modules.state.DataBars.status, "loaded", "data bar settings included")
T.eq(F.Modules.Load("LFG"), true, "Huddle's settings (its hide mode) included")
T.check(printedMatching("damaged") == nil, "no line for good settings")
T.eq(F.hosts.Group:GetDB().raid.groupsPerLine, 8, "raid settings at a slider's end are kept")
T.eq(F.hosts.DataBars:GetDB().xp.width, 1200, "data bar settings at a slider's end are kept")
T.eq(F.hosts.LFG:GetDB().mode, "hide", "Huddle's hide mode is kept")
T.fire("PLAYER_LOGOUT")
T.saveVariables("FathomDB")
local saved = T.world.sv.FathomDB
for _, key in ipairs({ "version", "profiles", "themes", "layouts", "modules", "global" }) do
    T.check(same(saved[key], before.FathomDB[key]), key .. " saved exactly as they were")
end

-- A schema 1 file: the migration to 2 (not the check) sets its raid
-- choice, and nothing is reported as damaged.
local OLD = copy(VALID)
OLD.FathomDB.version = nil
OLD.FathomDB.profiles.Default.Group.raid = nil
OLD.FathomDB.profiles.Default.Group.raidTools = nil
F = boot(OLD)
T.check(printedMatching("damaged") == nil, "migrating a schema 1 file reports nothing")
T.eq(F.DB.GetProfile("Default").Group.raid.enabled, false, "the migration's raid choice stands")
T.eq(F.DB.GetProfile("Healer").Group.raid.groupsPerLine, 1, "and good raid settings stay")

T.done("settings_guard")
