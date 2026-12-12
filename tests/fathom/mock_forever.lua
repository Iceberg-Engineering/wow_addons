-- The mock client's Forever mode (tests/lib/wow.lua, T.installForever). What
-- it checks:
--   - default mode: GetBuildInfo's interface number is 120105, UnitName gives
--     name and realm, UnitGUID is "Player-1-<name>", and GetUnitName,
--     GetRealmName and GetNormalizedRealmName do not exist;
--   - after T.installForever(): GetBuildInfo is the Forever build
--     ("1.60.1", "71309", "Dec  4 2026", 16001); UnitName and UnitFullName
--     give the name and the surname; GetUnitName gives "Name Surname", or the
--     name alone without a surname, whatever showServer is; GetRealmName and
--     GetNormalizedRealmName give ""; UnitGUID gives d.guid, else
--     "Player-<serverID or 4001>-<name>"; the same for other units;
--   - a secret name stays secret through UnitName, UnitFullName and
--     GetUnitName in Forever mode (identitySecret; the player never);
--   - T.reset() after it puts every value back, and a second
--     T.installForever() after a reset works again;
--   - the next T.reset() clears GetUnitName, GetRealmName and
--     GetNormalizedRealmName, and any global a suite sets (a GetRealmName
--     of its own included).
local T = dofile("tests/lib/wow.lua")
local Secret = T.Secret

local function defaultWorld()
    T.reset()
    return T.world
end

-- Default mode ---------------------------------------------------------------

do
    local W = defaultWorld()
    T.check(not W.forever, "default: W.forever is not set")
    local ver, build, date, iface = GetBuildInfo()
    T.eq(iface, 120105, "default: GetBuildInfo's interface number")
    T.eq(ver, "12.0.5", "default: GetBuildInfo's version")
    T.eq(build, "1", "default: GetBuildInfo's build")
    T.eq(date, "Nov 2026", "default: GetBuildInfo's date")
    local n, r = UnitName("player")
    T.eq(n, "Tester", "default: UnitName's name")
    T.eq(r, "Realm", "default: UnitName's realm")
    local fn, fr = UnitFullName("player")
    T.eq(fn, "Tester", "default: UnitFullName's name")
    T.eq(fr, "Realm", "default: UnitFullName's realm")
    T.eq(UnitGUID("player"), "Player-1-Tester", "default: UnitGUID of the player")
    T.eq(GetUnitName, nil, "default: no GetUnitName")
    T.eq(GetRealmName, nil, "default: no GetRealmName")
    T.eq(GetNormalizedRealmName, nil, "default: no GetNormalizedRealmName")
    -- a surname means nothing in default mode
    W.player.surname = "Surname"
    local n2 = UnitName("player")
    T.eq(n2, "Tester", "default: a surname is ignored by UnitName")
    T.eq(select(2, UnitName("player")), "Realm", "default: and the realm stays the second value")
    W.units.target = { name = "Other", guid = nil, serverID = 77 }
    T.eq(UnitGUID("target"), "Player-1-Other", "default: serverID is ignored by UnitGUID")
end

-- Forever mode ---------------------------------------------------------------

do
    local W = defaultWorld()
    T.installForever()
    T.eq(W.forever, true, "forever: W.forever is set")
    T.check(T.world == W, "forever: the world is the one reset made")

    local ver, build, date, iface = GetBuildInfo()
    T.eq(ver, "1.60.1", "forever: GetBuildInfo's version")
    T.eq(build, "71309", "forever: GetBuildInfo's build")
    T.eq(date, "Dec  4 2026", "forever: GetBuildInfo's date (two spaces)")
    T.eq(iface, 16001, "forever: GetBuildInfo's interface number")

    T.eq(type(GetUnitName), "function", "forever: GetUnitName exists")
    T.eq(type(GetRealmName), "function", "forever: GetRealmName exists")
    T.eq(type(GetNormalizedRealmName), "function", "forever: GetNormalizedRealmName exists")
    T.eq(GetRealmName(), "", "forever: GetRealmName is empty")
    T.eq(GetNormalizedRealmName(), "", "forever: GetNormalizedRealmName is empty")

    -- no surname: the name alone
    T.eq(W.player.surname, nil, "forever: the player has no surname by default")
    local n, s = UnitName("player")
    T.eq(n, "Tester", "forever: UnitName's name, no surname")
    T.eq(s, nil, "forever: UnitName's second value is nil, no surname")
    T.eq(GetUnitName("player"), "Tester", "forever: GetUnitName without a surname")
    T.eq(GetUnitName("player", true), "Tester", "forever: GetUnitName(showServer) without a surname")
    T.eq(GetUnitName("player", false), "Tester", "forever: GetUnitName(no showServer) without a surname")
    T.eq(GetUnitName("nobody"), nil, "forever: GetUnitName of a unit that is not there")

    -- a surname
    W.player.surname = "Surname"
    local n3, s3 = UnitName("player")
    T.eq(n3, "Tester", "forever: UnitName's first value is the name")
    T.eq(s3, "Surname", "forever: UnitName's second value is the surname")
    local fn, fs = UnitFullName("player")
    T.eq(fn, "Tester", "forever: UnitFullName's first value is the name")
    T.eq(fs, "Surname", "forever: UnitFullName's second value is the surname")
    T.eq(GetUnitName("player", true), "Tester Surname", "forever: GetUnitName(showServer) is Name Surname")
    T.eq(GetUnitName("player", false), "Tester Surname", "forever: GetUnitName(no showServer) is Name Surname")
    T.eq(GetUnitName("player"), "Tester Surname", "forever: GetUnitName() is Name Surname")
    T.eq(GetRealmName(), "", "forever: the realm stays empty with a surname")

    -- another unit
    W.units.target = { name = "Other", surname = "Person" }
    T.eq(GetUnitName("target", true), "Other Person", "forever: GetUnitName of another unit with a surname")
    local tn, ts = UnitName("target")
    T.eq(tn, "Other", "forever: UnitName of another unit, name")
    T.eq(ts, "Person", "forever: UnitName of another unit, surname")
    W.units.party1 = { name = "Solo" }
    T.eq(GetUnitName("party1", true), "Solo", "forever: GetUnitName of another unit without a surname")

    -- GUIDs
    T.eq(UnitGUID("player"), "Player-4001-Tester", "forever: UnitGUID of the player, default server")
    T.eq(UnitGUID("target"), "Player-4001-Other", "forever: UnitGUID of another unit, default server")
    W.units.target.serverID = 4242
    T.eq(UnitGUID("target"), "Player-4242-Other", "forever: UnitGUID uses serverID")
    W.units.target.guid = "Player-9-Given"
    T.eq(UnitGUID("target"), "Player-9-Given", "forever: UnitGUID prefers d.guid")
    W.player.guid = "Player-5-Me"
    T.eq(UnitGUID("player"), "Player-5-Me", "forever: UnitGUID of the player prefers d.guid")
    T.eq(UnitGUID("nobody"), nil, "forever: UnitGUID of a unit that is not there")
end

-- Secret names in Forever mode -------------------------------------------------

do
    local W = defaultWorld()
    T.installForever()
    W.identitySecret = true
    W.units.target = { name = "Hidden", surname = "Name" }
    local n, s = UnitName("target")
    T.check(Secret.is(n), "secret: UnitName's name is secret")
    T.check(Secret.is(s), "secret: UnitName's surname is secret")
    T.eq(Secret.reveal(n), "Hidden", "secret: the name behind it")
    T.eq(Secret.reveal(s), "Name", "secret: the surname behind it")
    local fn, fs = UnitFullName("target")
    T.check(Secret.is(fn), "secret: UnitFullName's name is secret")
    T.check(Secret.is(fs), "secret: UnitFullName's surname is secret")
    local g = UnitGUID("target")
    T.check(Secret.is(g), "secret: the GUID is secret")
    local ok, full = pcall(GetUnitName, "target", true)
    T.check(ok, "secret: GetUnitName does not raise on a secret name")
    if ok and full ~= nil then
        T.check(Secret.is(full), "secret: GetUnitName gives a secret, not a plain string")
    end
    -- the player is never secret
    W.player.surname = "Surname"
    local pn, ps = UnitName("player")
    T.check(not Secret.is(pn) and not Secret.is(ps), "secret: the player's name is plain")
    T.eq(GetUnitName("player", true), "Tester Surname", "secret: GetUnitName of the player is plain")
    T.check(not Secret.is(UnitGUID("player")), "secret: the player's GUID is plain")
end

-- Reset puts everything back ---------------------------------------------------

do
    local W = defaultWorld()
    T.installForever()
    W.player.surname = "Surname"
    W.units.target = { name = "Other", serverID = 4242 }
    T.reset()
    local W2 = T.world
    T.check(W2 ~= W, "reset: a new world")
    T.check(not W2.forever, "reset: W.forever is false again")
    T.eq(select(4, GetBuildInfo()), 120105, "reset: GetBuildInfo is the default again")
    T.eq(GetBuildInfo(), "12.0.5", "reset: GetBuildInfo's version is the default again")
    T.eq(GetUnitName, nil, "reset: GetUnitName is gone")
    T.eq(GetRealmName, nil, "reset: GetRealmName is gone")
    T.eq(GetNormalizedRealmName, nil, "reset: GetNormalizedRealmName is gone")
    T.eq(W2.player.surname, nil, "reset: the player has no surname")
    local n, r = UnitName("player")
    T.eq(n, "Tester", "reset: UnitName's name")
    T.eq(r, "Realm", "reset: UnitName's second value is the realm again")
    T.eq(UnitGUID("player"), "Player-1-Tester", "reset: UnitGUID is the default again")
    T.eq(UnitGUID("target"), nil, "reset: the old world's units are gone")

    -- and Forever mode can be entered again
    T.installForever()
    T.eq(W2.forever, true, "again: W.forever is set after a second install")
    T.eq(select(4, GetBuildInfo()), 16001, "again: GetBuildInfo is Forever")
    T.eq(GetRealmName(), "", "again: GetRealmName is back")
    T.reset()
    T.eq(GetRealmName, nil, "again: and gone after the next reset")
    T.eq(select(4, GetBuildInfo()), 120105, "again: GetBuildInfo is the default after the next reset")
end

-- Installing twice in one cycle changes nothing --------------------------------

do
    defaultWorld()
    T.installForever()
    T.installForever()
    T.eq(GetRealmName(), "", "twice: GetRealmName")
    T.eq(select(4, GetBuildInfo()), 16001, "twice: GetBuildInfo")
    T.reset()
    T.eq(GetRealmName, nil, "twice: reset still removes GetRealmName")
    T.eq(GetUnitName, nil, "twice: reset still removes GetUnitName")
    T.eq(GetNormalizedRealmName, nil, "twice: reset still removes GetNormalizedRealmName")
end

-- The next T.reset() clears the three globals -------------------------------------

do
    -- T.reset() clears every global the base snapshot does not hold: the
    -- three Forever installs, and any global a suite sets, GetRealmName
    -- included.
    defaultWorld()
    _G.GetRealmName = function() return "Argent Dawn" end
    _G.SuiteOwnGlobal = "mine"
    T.eq(GetRealmName(), "Argent Dawn", "own: the suite's GetRealmName answers in default mode")
    T.reset()
    T.eq(GetRealmName, nil, "own: T.reset() clears a GetRealmName the suite set")
    T.eq(SuiteOwnGlobal, nil, "own: and any other global the suite set")

    T.installForever()
    _G.SuiteOwnGlobal = "mine"
    T.eq(SuiteOwnGlobal, "mine", "own: a suite global set in Forever mode is there")
    T.reset()
    T.eq(GetUnitName, nil, "own: the next reset clears GetUnitName")
    T.eq(GetRealmName, nil, "own: the next reset clears GetRealmName")
    T.eq(GetNormalizedRealmName, nil, "own: the next reset clears GetNormalizedRealmName")
    T.eq(SuiteOwnGlobal, nil, "own: and the suite's global")
end

T.done("mock_forever")
