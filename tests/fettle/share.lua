-- Roadmap 2.11: profile import and export strings.
local T = dofile("tests/lib/wow.lua")
_G.GameTooltip = T.newObject("GameTooltip", "GameTooltip")
T.world.units.player = { name = "Tester", class = "PRIEST", isPlayer = true, health = 10, maxHealth = 10 }
T.addon("Fettle_Units")
local F = T.loadAddon("Fettle", { modulesOn = true })
T.login()
local S, DB = F.Share, F.DB

T.check(S.Available(), "the client can make strings")

-- Export: the profile's own values, its custom theme, the layout if asked.
F.Themes.Copy("neutral", "Dusk")
F.Themes.SetValue("Dusk", "accent", { 1, 0, 0, 1 })
local raid = DB.CreateProfile("Raid")
raid.theme = "Dusk"
raid.Units = { player = { width = 300 }, cast = { focus = { enabled = false } } }
local function layout() return DB.GetLayout(F.EditMode.ActiveLayoutKey()) end
layout()["Units.player"] = { "TOPLEFT", 40, -60, 1.25 }
local str = S.Export("Raid", { layout = true })
T.check(type(str) == "string" and str:sub(1, 6) == "!FTL1!", "string starts with the prefix")
T.check(not str:find("classColours", 1, true), "defaults aren't in it")
local noLayout = S.Export("Raid")
T.check(not noLayout:find("TOPLEFT", 1, true), "no positions unless asked")
T.eq(select(2, S.Export("Nope")), "no profile called Nope", "unknown profile")

-- Decode: what it holds, checked; nothing written yet.
local d = assert(S.Decode("  " .. str .. "\n"))
T.eq(d.name, "Raid", "name")
T.eq(table.concat(d.modules, ","), "Units", "modules listed")
T.eq(d.profile.Units.player.width, 300, "a setting")
T.eq(d.theme.accent[1], 1, "the custom theme travels with it")
T.eq(d.layout["Units.player"][1], "TOPLEFT", "positions")
T.check(S.Describe(d):find("Profile Raid: settings for Units; its own theme, Dusk; positions for 1 frame.", 1, true), "described in words")
T.check(not DB.ProfileExists("Raid (2)"), "nothing written by decoding")

-- Import into a new profile, with a theme name that doesn't clash.
local before = layout()["Units.player"]
local name = assert(S.Import(d, "Raid (2)", { layout = false }))
T.eq(layout()["Units.player"], before, "positions untouched unless asked")
T.eq(name, "Raid (2)", "imported under the new name")
local p = DB.GetProfile("Raid (2)")
T.eq(p.Units.player.width, 300, "settings copied")
T.eq(rawget(p.Units.player, "height"), nil, "only the stored values")
T.eq(p.theme, "Dusk 2", "the theme comes in as a new one, never over yours")
T.eq(F.Themes.Resolve("Dusk 2").accent[1], 1, "with its colours")
T.eq(select(2, S.Import(d, "Raid")), "a profile called Raid already exists", "profile names follow the rules")
-- Positions only when asked.
layout()["Units.player"] = nil
S.Import(d, "Raid 3", { layout = true })
local point, x = F.EditMode.Position("Units.player")
T.check(point == "TOPLEFT" and x == 40, "positions written to the active layout")

-- Bad strings are refused with a reason.
T.eq(select(2, S.Decode("hello")), "that isn't a Fettle profile string", "not ours")
T.eq(select(2, S.Decode("!FTL1!Bnope")), "that string is damaged or incomplete", "damaged")
T.eq(select(2, S.Decode("!FTL1!" .. ("A"):rep(70000))), "that string is too long", "capped before decoding")
local function make(payload)
    local enc = C_EncodingUtil
    return "!FTL1!" .. enc.EncodeBase64(enc.CompressString("CBOR" .. T.cbor(payload)))
end
T.eq(select(2, S.Decode(make({ v = 2, kind = "profile", profile = {} }))), "that string is from a newer Fettle, or isn't a profile", "newer version")
-- Strings carry the saved-settings schema (roadmap R4.3); one from before
-- carries none and gets the profile steps it missed: its data bars,
-- "hidden" under the old default, stay hidden.
local realSerialize, packedData = C_EncodingUtil.SerializeCBOR, nil
C_EncodingUtil.SerializeCBOR = function(v) packedData = v; return realSerialize(v) end
S.Export("Raid")
C_EncodingUtil.SerializeCBOR = realSerialize
T.eq(packedData and packedData.schema, DB.SCHEMA, "an export carries its schema")
T.eq(packedData and packedData.v, 1, "and stays format 1, so older Fettles still read it")
T.eq(packedData.profile.DataBars, nil, "no data bar settings, module not loaded here: none added")
-- The data bars' choice goes out in full, so an older Fettle (whose
-- default was "Fettle's") reads the game's bars as the game's.
DB.GetProfile("Raid").DataBars = { enabled = false, xp = { width = 300 } }
C_EncodingUtil.SerializeCBOR = function(v) packedData = v; return realSerialize(v) end
S.Export("Raid")
C_EncodingUtil.SerializeCBOR = realSerialize
local bars = packedData.profile.DataBars
T.check(bars.enabled == false and bars.hideGame == false, "both halves of the choice exported")
T.eq(bars.xp.width, 300, "with the rest")
T.eq(rawget(DB.GetProfile("Raid").DataBars, "hideGame"), nil, "the profile itself untouched")
DB.GetProfile("Raid").DataBars = nil
d = assert(S.Decode(make({ v = 1, kind = "profile", name = "Old", profile = { DataBars = { enabled = false } } })))
T.eq(d.profile.DataBars.hideGame, true, "an old string's hidden data bars stay hidden")
d = assert(S.Decode(make({ v = 1, kind = "profile", name = "New", schema = DB.SCHEMA, profile = { DataBars = { enabled = false } } })))
T.eq(d.profile.DataBars.hideGame, nil, "a current string's choice is read as it is (the game's)")
-- Only known keys and types are kept.
d = assert(S.Decode(make({ v = 1, kind = "profile", name = "Evil|cff", profile = {
    theme = "neutral",
    Units = { player = { width = "wide", height = 50, bogus = true }, classColours = false },
    ["bad key!"] = { x = 1 },
    Group = { anything = { 1, 2, 3 }, deep = { a = { b = { c = { d = { e = { f = { g = { h = { i = 1 } } } } } } } } } },
}, theme = { base = "nope", accent = { 2, 0, 0 }, bad = { 1, 0, 0 }, fonts = { body = "C:\\evil.ttf" } },
    layout = { ["Units.player"] = { "NOWHERE", 1, 2 }, ok = { "TOP", 10, -10, 9 } } })))
T.eq(d.name, "Imported", "a name with | is replaced")
T.eq(d.profile.Units.player.width, nil, "wrong type dropped")
T.eq(d.profile.Units.player.height, 50, "right type kept")
T.eq(d.profile.Units.player.bogus, nil, "unknown key dropped")
T.eq(d.profile.Units.classColours, false, "known key kept")
T.eq(d.profile["bad key!"], nil, "odd module names dropped")
T.eq(d.profile.Group.anything[2], 2, "a known module not loaded here keeps plain data")
T.eq(d.profile.Group.deep.a.b.c.d.e.f.g, nil, "but not too deep")
T.eq(d.theme, nil, "a theme only travels with a profile that uses it")
d = assert(S.Decode(make({ v = 1, kind = "profile", name = "T", profile = { theme = "X" },
    theme = { base = "nope", accent = { 2, 0, 0 }, bad = { 1, 0, 0 }, fonts = { body = "C:\\evil.ttf" } },
    layout = { ["Units.player"] = { "NOWHERE", 1, 2 }, ok = { "TOP", 10, -10, 9 } } })))
T.eq(d.theme.base, "raidsage", "unknown base replaced")
T.eq(d.theme.accent, nil, "colours out of range dropped")
T.eq(d.theme.bad[3], 0, "good colours kept")
T.eq(d.theme.fonts, nil, "only offered fonts")
T.eq(d.layout["Units.player"], nil, "unknown anchor dropped")
T.eq(d.layout.ok[4], 2, "scale clamped")
local big = {}
for i = 1, 600 do big[i] = 1 end
S.MAX_NODES = 500 -- (real strings compress far better than the test's)
T.eq(select(2, S.Decode(make({ v = 1, kind = "profile", profile = { Group = big } }))), "that string holds more than a profile can", "too many values")
S.MAX_NODES = 5000
-- More of the rules.
d = assert(S.Decode(make({ v = 1, kind = "profile", name = "  ", profile = {
    Units = { player = { hideGame = true, width = 1e300, height = -0.5, [5] = true } },
    Junk = { a = 1 }, Larder = { b = 2 }, theme = "?",
}, layout = { far = { "TOP", 9000, 0 } } })))
T.eq(d.profile.Units.player.hideGame, true, "a setting whose default is false comes through")
T.eq(d.profile.Units.player.width, nil, "absurd numbers dropped")
T.eq(d.profile.Units.player.height, 20, "ordinary ones kept, clamped to the slider's range")
T.eq(d.profile.Units.player[5], nil, "number keys in a map dropped")
T.eq(d.profile.Junk, nil, "unknown modules dropped")
T.eq(d.profile.Larder, nil, "modules that don't keep settings in a profile dropped")
T.eq(d.profile.theme, nil, "a wildcard theme name dropped")
T.eq(d.name, "Imported", "an empty name gets one")
T.eq(d.layout, nil, "positions far off the screen dropped")
T.eq(select(2, S.Decode(make({ v = 1, kind = "profile", profile = 5 }))), "that string is damaged or incomplete", "a profile that isn't a table")
d = assert(S.Decode(make({ v = 1, kind = "profile", name = ("n"):rep(60), profile = {} })))
T.eq(#d.name, 36, "long names shortened so a suffix fits")
d = assert(S.Decode(make({ v = 1, kind = "profile", name = "Raid", profile = {}, theme = { base = "neutral", fonts = { head = F.Themes.FONTS.mono } } })))
-- The compression call uses only the method (no level).
local seen
local real = C_EncodingUtil.CompressString
C_EncodingUtil.CompressString = function(src, method, level) seen = { method, level } return real(src) end
S.Export("Raid")
C_EncodingUtil.CompressString = real
T.check(seen[1] == Enum.CompressionMethod.Deflate and seen[2] == nil, "deflate at the default level")
-- Fonts travel with a theme when they are offered ones.
d = assert(S.Decode(make({ v = 1, kind = "profile", name = "T", profile = { theme = "Mine" },
    theme = { base = "neutral", fonts = { head = F.Themes.FONTS.mono, body = "C:\\x.ttf" } } })))
T.eq(d.theme.fonts.head, F.Themes.FONTS.mono, "an offered font travels")
T.eq(d.theme.fonts.body, nil, "another file doesn't")

-- A client without C_EncodingUtil says so.
local saved = C_EncodingUtil
_G.C_EncodingUtil = nil
T.eq(select(2, S.Export("Raid")), "this game version can't make export strings", "no encoding: export says so")
T.eq(select(2, S.Decode(str)), "this game version can't read import strings", "and import")
_G.C_EncodingUtil = saved

T.done("share")
