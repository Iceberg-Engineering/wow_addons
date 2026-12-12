-- Fathom.Inventory, the core slot for item counts across characters. Bags
-- sets the source (SetSource); Tooltip reads Counts, and treats nil as "no
-- line". A source that errors must never break the tooltip.
local T = dofile("tests/lib/wow.lua")
local F = T.loadAddon("Fathom")
T.login()
local Inv = F.Inventory
T.check(type(Inv) == "table", "core has Fathom.Inventory")
T.check(_G.Fathom.Inventory == Inv, "reached through the global, as modules do")

-- No source yet: nothing to show.
local list, warband = Inv.Counts(6948)
T.eq(list, nil, "no source: no list")
T.eq(warband, nil, "no source: no warband")
T.eq(Inv.Generation(), 0, "no source: generation 0")

-- A fake source: its list and warband pass through unchanged.
local asked = {}
local gen = 1
local first = {
    Counts = function(itemID)
        asked[#asked + 1] = itemID
        return {
            { name = "Aria", realm = "Firemaw", class = "MAGE", bags = 3, bank = 0, isCurrent = true },
            { name = "Brom", realm = "Gehennas", class = "WARRIOR", bags = 0, bank = 12, isCurrent = false },
        }, 7
    end,
    Generation = function() return gen end,
}
Inv.SetSource(first)
list, warband = Inv.Counts(2589)
T.eq(asked[#asked], 2589, "source asked for the item")
T.check(type(list) == "table", "source's list returned")
T.eq(list and #list, 2, "every character in the list")
local a, b = list and list[1] or {}, list and list[2] or {}
T.eq(a.name, "Aria", "first name")
T.eq(a.realm, "Firemaw", "first realm")
T.eq(a.class, "MAGE", "first class")
T.eq(a.bags, 3, "first bags")
T.eq(a.bank, 0, "first bank")
T.eq(a.isCurrent, true, "first is the current character")
T.eq(b.name, "Brom", "second name")
T.eq(b.realm, "Gehennas", "second realm")
T.eq(b.class, "WARRIOR", "second class")
T.eq(b.bags, 0, "second bags")
T.eq(b.bank, 12, "second bank")
T.eq(b.isCurrent, false, "second is not the current character")
T.eq(warband, 7, "warband count passed through")

-- No warband count: nil passes through as nil.
Inv.SetSource({
    Counts = function() return { { name = "Aria", realm = "Firemaw", class = "MAGE", bags = 1, bank = 0, isCurrent = true } }, nil end,
    Generation = function() return 0 end,
})
list, warband = Inv.Counts(2589)
T.eq(list and #list, 1, "list without a warband count")
T.eq(warband, nil, "no warband count: nil")

-- Entries from a Forever client's store: no realm, but the realm key, its
-- label, whether it is a name and whether it is this realm. The core passes
-- every field through unchanged, nil included.
Inv.SetSource({
    Counts = function()
        return {
            { name = "Aria Surname", realm = nil, realmKey = "server:4001", sameRealm = true, realmLabel = "This realm",
                realmNamed = false, class = "MAGE", bags = 1, bank = 0, isCurrent = true },
            { name = "Brom Surname", realm = nil, realmKey = "server:4002", sameRealm = false, realmLabel = "Realm 4002",
                realmNamed = false, class = "WARRIOR", bags = 0, bank = 2, isCurrent = false },
            { name = "Cael Surname", realmKey = "server:4003", realmLabel = "Kelso", realmNamed = true, bags = 3, bank = 0 },
        }, nil
    end,
    Generation = function() return 0 end,
})
list = Inv.Counts(2589)
T.eq(list and #list, 3, "Forever entries: every character in the list")
T.eq(list[1].realm, nil, "Forever entries: no realm")
T.eq(list[1].realmKey, "server:4001", "Forever entries: the realm key passes through")
T.eq(list[1].sameRealm, true, "Forever entries: sameRealm true passes through")
T.eq(list[1].realmLabel, "This realm", "Forever entries: the label passes through")
T.eq(list[1].realmNamed, false, "Forever entries: realmNamed false passes through (not turned into nil)")
T.eq(list[2].realmKey, "server:4002", "Forever entries: another server's key")
T.eq(list[2].sameRealm, false, "Forever entries: sameRealm false passes through (not turned into nil)")
T.eq(list[2].realmLabel, "Realm 4002", "Forever entries: another server's label")
T.eq(list[3].realmNamed, true, "Forever entries: a named label")
T.eq(list[3].sameRealm, nil, "Forever entries: sameRealm nil (no current character) stays nil")

-- Generation follows the source as it goes up.
Inv.SetSource(first)
gen = 1
T.eq(Inv.Generation(), 1, "generation from the source")
gen = 2
T.eq(Inv.Generation(), 2, "generation goes up with the source")
gen = 41
T.eq(Inv.Generation(), 41, "generation read each time, not cached")

-- SetSource replaces the earlier source.
local second = {
    Counts = function() return { { name = "Cael", realm = "Firemaw", class = "PRIEST", bags = 5, bank = 1, isCurrent = false } }, 3 end,
    Generation = function() return 100 end,
}
local before = #asked
Inv.SetSource(second)
list, warband = Inv.Counts(2589)
T.eq(#asked, before, "earlier source no longer asked")
T.eq(list and list[1] and list[1].name, "Cael", "list from the new source")
T.eq(warband, 3, "warband from the new source")
T.eq(Inv.Generation(), 100, "generation from the new source")

-- A source whose Counts errors: nil, nil, and no error raised.
Inv.SetSource({
    Counts = function() error("saved data broken") end,
    Generation = function() return 9 end,
})
local ok, l, w = pcall(Inv.Counts, 2589)
T.check(ok, "a source's error does not raise (got " .. tostring(l) .. ")")
T.eq(ok and l or nil, nil, "erroring source: no list")
T.eq(ok and w or nil, nil, "erroring source: no warband")
T.eq(Inv.Generation(), 9, "Counts erroring leaves Generation working")

-- A source whose Generation errors: 0, and no error raised.
Inv.SetSource({
    Counts = function() return {}, nil end,
    Generation = function() error("saved data broken") end,
})
local gok, g = pcall(Inv.Generation)
T.check(gok, "a source's Generation error does not raise (got " .. tostring(g) .. ")")
T.eq(gok and g or nil, 0, "erroring generation: 0")

-- Replacing a broken source with a working one works again.
Inv.SetSource(second)
list, warband = Inv.Counts(2589)
T.eq(list and list[1] and list[1].name, "Cael", "working again after a broken source")
T.eq(Inv.Generation(), 100, "generation again after a broken source")

T.done("inventory")
