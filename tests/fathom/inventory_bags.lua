-- Bags: every character's bags and bank, kept in FathomInventoryDB
-- (Fathom_Bags/InvStore.lua), and the All characters window that shows
-- them (Fathom_Bags/InvWindow.lua), opened from an icon in the bag
-- window's search row, left of the bag slots icon.
--
--   FathomInventoryDB = { version = 1, chars = { [guid] = C }, warband = W|nil }
--   C = { name, realm (normalized), realmDisplay (readable, optional),
--         class, faction, money, updated, bags = Items,
--         bank = Items|nil (nil: never seen), bankUpdated }
--   Items = { [itemID] = count }
local T = dofile("tests/lib/wow.lua")
T.auditHeld = true

local Secret = T.Secret
local ME = "Player-1-Tester" -- the mock's GUID for the player

local function gameWorld()
    _G.GameTooltip = T.installTooltip()
    GameTooltip.SetItemByID = function(self, id) self.lines = { "item " .. tostring(id) } end
    GameTooltip.Show = function(self) self.shown = true end
    T.widgetMethods(GameTooltip)
    _G.MerchantFrame = T.newObject("Frame", "MerchantFrame", UIParent)
    T.gameBankFrame()
    _G.ContainerFrameCombinedBags = T.newObject("Frame", "ContainerFrameCombinedBags", UIParent)
    for i = 1, 13 do T.newObject("Frame", "ContainerFrame" .. i, UIParent) end
    for _, name in ipairs({ "OpenBackpack", "CloseBackpack", "OpenBag", "CloseBag", "OpenAllBags", "CloseAllBags",
        "ToggleAllBags", "ToggleBackpack", "ToggleBag" }) do
        _G[name] = function() end
    end
    _G.UnitFactionGroup = function(u) assert(u == "player") return T.world.faction, T.world.faction end
    -- The realm: readable from GetRealmName, normalized (no spaces or
    -- hyphens) from GetNormalizedRealmName.
    _G.GetRealmName = function() return "Argent Dawn" end
    _G.GetNormalizedRealmName = function() return "ArgentDawn" end
    T.world.faction = "Alliance"
end

local function item(id, name, quality, count)
    return { itemID = id, name = name, quality = quality, stackCount = count or 1, icon = 1000 + id, sellPrice = 0 }
end
local function bag(size, items)
    items = items or {}
    items.size = size
    return items
end

-- Take a bank snapshot and return two sorted, comma-joined lists of bag IDs:
-- the bags it read, and the bags the bank window shows.
local function snapshotBankBags(store, nsNow)
    local readBy = {}
    local itemInfo = C_Container.GetContainerItemInfo
    C_Container.GetContainerItemInfo = function(bagID, slot) readBy[bagID] = true return itemInfo(bagID, slot) end
    T.eq(store.SnapshotBank(), true, "(a bank snapshot, with the reads listed)")
    C_Container.GetContainerItemInfo = itemInfo
    local shown = {}
    for _, v in ipairs(nsNow.Bank.GetViews()) do
        for _, id in ipairs(v.bags) do shown[id] = true end
    end
    local function list(t)
        local out = {}
        for id in pairs(t) do out[#out + 1] = id end
        table.sort(out)
        return table.concat(out, ",")
    end
    return list(readBy), list(shown)
end

-- A 12.x client: the bags, two character bank tabs (6, 7) and one warband
-- tab (12). Linen Cloth (2589) in two stacks.
local function bagsWorld()
    T.world.bags = {
        [0] = bag(16, {
            [1] = item(6948, "Hearthstone", 1),
            [2] = item(2589, "Linen Cloth", 1, 20),
            [3] = item(2589, "Linen Cloth", 1, 7),
            [4] = item(2488, "Gladius", 2),
            [5] = item(118, "Minor Healing Potion", 1, 5),
        }),
        [1] = bag(10, { [1] = item(5000, "New Ring", 3) }),
        [2] = { size = 0 }, [3] = { size = 0 }, [4] = { size = 0 },
        [5] = bag(8),
        [6] = bag(98, { [1] = item(7001, "Copper Ore", 1, 12), [2] = item(2589, "Linen Cloth", 1, 100) }),
        [7] = bag(98, { [1] = item(7003, "Silk Cloth", 1, 4) }),
        [8] = { size = 0 }, [9] = { size = 0 }, [10] = { size = 0 }, [11] = { size = 0 },
        [12] = bag(98, { [1] = item(7004, "Heirloom Sword", 7), [2] = item(2589, "Linen Cloth", 1, 3) }),
        [13] = { size = 0 },
    }
    T.world.money = 123456
end

local function setup(opts)
    opts = opts or {}
    T.reset()
    gameWorld()
    bagsWorld()
    if opts.before then opts.before() end
    _G.Settings = {
        RegisterCanvasLayoutCategory = function(frame, name) return { frame = frame, name = name } end,
        RegisterAddOnCategory = function() end,
    }
    T.addon("Fathom_Bags")
    local F = T.loadAddon("Fathom", { modulesOn = true })
    if opts.beforeLogin then opts.beforeLogin() end
    T.login()
    return F, T.world.addons.Fathom_Bags.ns
end

-- Nothing secret anywhere in a table (keys or values).
local function secretFree(t, seen)
    seen = seen or {}
    if Secret.is(t) then return false end
    if type(t) ~= "table" or seen[t] then return true end
    seen[t] = true
    for k, v in pairs(t) do
        if Secret.is(k) or not secretFree(v, seen) then return false end
    end
    return true
end
local function copy(v)
    if type(v) ~= "table" then return v end
    local out = {}
    for k, x in pairs(v) do out[k] = copy(x) end
    return out
end
local function same(a, b)
    if type(a) ~= type(b) then return false end
    if type(a) ~= "table" then return a == b end
    for k, v in pairs(a) do if not same(v, b[k]) then return false end end
    for k in pairs(b) do if a[k] == nil then return false end end
    return true
end
local function nkeys(t)
    local n = 0
    for _ in pairs(t or {}) do n = n + 1 end
    return n
end

---------------------------------------------------------------------------
-- 1. The check on load (Store.Check, Store.CheckItems): bad parts reset,
-- never raised.
---------------------------------------------------------------------------
local F, ns = setup()
local Store = ns.InvStore
T.eq(Store.VERSION, 1, "version 1")

-- Never raises, on anything.
for i, raw in ipairs({ "x", 5, true, function() end, { version = "2" }, { chars = "x" }, { chars = { 1, 2 } },
    { chars = { [ME] = "x" } }, { chars = { [ME] = { name = 5 } } }, { warband = "x" }, { warband = { items = 5 } },
    { version = 0 / 0 }, { version = math.huge }, { chars = { [""] = { name = "A", realm = "B" } } } }) do
    local ok, out, newer = pcall(Store.Check, raw)
    T.check(ok, "Check never raises (case " .. i .. "): " .. tostring(out))
    T.check(ok and type(out) == "table" and out.version == 1 and type(out.chars) == "table",
        "case " .. i .. ": a clean version 1 file")
    T.eq(newer, false, "case " .. i .. ": not newer")
end
local clean = Store.Check(nil)
T.eq(clean.version, 1, "nothing saved: version 1")
T.eq(nkeys(clean.chars), 0, "nothing saved: no characters")
T.eq(clean.warband, nil, "nothing saved: no warband bank")

-- Items: number keys and values only; counts whole, 1 .. 10^6.
local items = Store.CheckItems({
    [6948] = 1, [2589] = 27.9, [118] = 0, [119] = -5, [120] = 2e7, [121] = 1000000, [126] = 0.9, [127] = 1.2,
    ["6948"] = 3, [122] = "5", [123] = true, [124] = 0 / 0, [125] = math.huge,
    [0] = 3, [-4] = 3, [1.5] = 3, [math.huge] = 3,
})
T.eq(items[6948], 1, "a count kept")
T.eq(items[2589], 27, "a count made whole")
T.eq(items[118], nil, "a count of 0 dropped")
T.eq(items[119], nil, "a count below 0 dropped")
T.eq(items[126], nil, "a count that floors below 1 dropped")
T.eq(items[127], 1, "1.2 floored to 1")
T.eq(items[120], 1000000, "above 10^6 cut to 10^6")
T.eq(items[121], 1000000, "10^6 kept")
T.eq(items["6948"], nil, "a string key dropped")
T.eq(items[122], nil, "a string count dropped")
T.eq(items[123], nil, "a boolean count dropped")
T.eq(items[124], nil, "NaN dropped")
T.eq(items[125], nil, "an endless count dropped")
T.eq(items[0], nil, "item ID 0 dropped")
T.eq(items[-4], nil, "a negative ID dropped")
T.eq(items[1.5], nil, "a fractional ID dropped")
T.eq(items[math.huge], nil, "an endless ID dropped")
T.eq(nkeys(items), 5, "five entries left")
for _, v in ipairs({ "x", 5, false }) do
    T.eq(nkeys(Store.CheckItems(v)), 0, "Items that are no table: empty (" .. tostring(v) .. ")")
end
-- At most 2000 entries.
local many = {}
for id = 1, 2500 do many[id] = 1 end
T.eq(Store.MAX_ITEMS, 2000, "2000 items a list")
T.eq(nkeys(Store.CheckItems(many)), 2000, "2500 entries cut to 2000")

-- Characters.
local raw = {
    version = 1,
    chars = {
        [ME] = { name = "Tester", realm = "Realm", class = "PRIEST", faction = "Alliance", money = 5.5,
            updated = 100, bags = { [6948] = 1, x = 2 }, bank = nil },
        ["Player-1-Empty"] = { name = "Empty", realm = "Realm", updated = 50, bags = {}, bank = {}, bankUpdated = 40 },
        ["Player-1-Bad"] = { name = "Bad", realm = "Realm", class = 5, faction = {}, money = -3, updated = "x",
            bags = "x", bank = "x", bankUpdated = 7 },
        ["Player-1-NoName"] = { realm = "Realm", bags = {} },
        ["Player-1-Disp"] = { name = "Disp", realm = "ArgentDawn", realmDisplay = "Argent Dawn", bags = {} },
        ["Player-1-Long"] = { name = "Long", realm = "R", realmDisplay = string.rep("x", 65), bags = {} },
        ["Player-1-Max"] = { name = "Max", realm = "R", realmDisplay = string.rep("x", 64), bags = {} },
        ["Player-1-NumDisp"] = { name = "NumDisp", realm = "R", realmDisplay = 5, bags = {} },
        ["Player-1-NoRealm"] = { name = "X", bags = {} },
        [42] = { name = "Number", realm = "Realm", bags = {} },
    },
    warband = { updated = 77, items = { [7004] = 1, bad = 1 } },
    junk = "dropped",
}
local out, newer = Store.Check(raw)
T.eq(newer, false, "version 1: not newer")
T.check(out ~= raw, "a new table, not the saved one")
local c = out.chars[ME]
T.check(c ~= nil, "a good character kept")
T.eq(c and c.name, "Tester", "its name")
T.eq(c and c.money, 5, "money made whole")
T.eq(c and c.bags[6948], 1, "its bags")
T.eq(c and c.bags.x, nil, "a bad bag entry dropped")
T.eq(c and c.bank, nil, "bank nil stays nil (never seen)")
T.eq(c and c.bankUpdated, nil, "and no bank age")
local e = out.chars["Player-1-Empty"]
T.check(e and type(e.bank) == "table" and nkeys(e.bank) == 0, "an empty bank stays empty, not never seen")
T.eq(e and e.bankUpdated, 40, "with its age")
local b = out.chars["Player-1-Bad"]
T.check(b ~= nil, "a character with bad parts kept")
T.eq(b and b.class, nil, "bad class reset")
T.eq(b and b.faction, nil, "bad faction reset")
T.eq(b and b.money, nil, "negative money reset")
T.eq(b and b.updated, 0, "bad updated reset to 0")
T.check(b and type(b.bags) == "table" and nkeys(b.bags) == 0, "bad bags reset to empty")
T.eq(b and b.bank, nil, "a bank that is no table: never seen")
T.eq(out.chars["Player-1-NoName"], nil, "no name: dropped")
T.eq(out.chars["Player-1-Disp"].realmDisplay, "Argent Dawn", "realmDisplay kept")
T.eq(out.chars["Player-1-Disp"].realm, "ArgentDawn", "beside the normalized realm")
T.eq(out.chars["Player-1-Max"].realmDisplay, string.rep("x", 64), "realmDisplay of 64 characters kept")
T.eq(out.chars["Player-1-Long"].realmDisplay, nil, "realmDisplay over 64 characters dropped")
T.check(out.chars["Player-1-Long"] ~= nil, "(the character kept)")
T.eq(out.chars["Player-1-NumDisp"].realmDisplay, nil, "realmDisplay that is no string dropped")
T.eq(c and c.realmDisplay, nil, "no realmDisplay: nil")
-- (Changed: a character with no realm used to be dropped. On the Forever
-- client there is no realm to store, so the entry stays, without one.)
T.check(out.chars["Player-1-NoRealm"] ~= nil, "no realm: kept")
T.eq(out.chars["Player-1-NoRealm"] and out.chars["Player-1-NoRealm"].name, "X", "no realm: kept, with its name")
T.eq(out.chars["Player-1-NoRealm"] and out.chars["Player-1-NoRealm"].realm, nil, "no realm: and no realm")
T.eq(out.chars[42], nil, "a key that is no GUID string: dropped")
T.eq(out.warband and out.warband.updated, 77, "the warband bank kept")
T.eq(out.warband and out.warband.items[7004], 1, "with its items")
T.eq(out.warband and out.warband.items.bad, nil, "checked like any Items")
T.eq(out.junk, nil, "unknown fields dropped")
-- At most 100 characters, the oldest (by updated) dropped first.
T.eq(Store.MAX_CHARS, 100, "100 characters")
local crowd = { version = 1, chars = {} }
for i = 1, 105 do
    crowd.chars["Player-1-C" .. i] = { name = "C" .. i, realm = "R", updated = i * 10, bags = {} }
end
out = Store.Check(crowd)
T.eq(nkeys(out.chars), 100, "105 characters cut to 100")
for i = 1, 5 do T.eq(out.chars["Player-1-C" .. i], nil, "the oldest dropped: C" .. i) end
T.check(out.chars["Player-1-C6"] ~= nil and out.chars["Player-1-C105"] ~= nil, "the newer kept")
-- Newer than this code.
out, newer = Store.Check({ version = 2, chars = {} })
T.eq(newer, true, "version 2: newer")
T.eq(out.version, 2, "its version kept")

---------------------------------------------------------------------------
-- 2. Load: the saved variable is checked, replaced, then the core's
-- source is set (once, after the check).
---------------------------------------------------------------------------
local OTHER, THIRD = "Player-2-Brom", "Player-3-Aria"
local ok0, err0
local function seeded()
    local now = time()
    return {
        version = 1,
        chars = {
            [ME] = { name = "OldName", realm = "Realm", class = "PRIEST", updated = now - 600, bags = { [6948] = 1 } },
            [OTHER] = { name = "Brom", realm = "Gehennas", realmDisplay = "Gehennas Old", class = "WARRIOR", faction = "Horde", money = 50000,
                updated = now - 7200, bags = { [2589] = 5, [9999] = 2 }, bank = { [2589] = 40 }, bankUpdated = now - 90000 },
            [THIRD] = { name = "aria", realm = "Firemaw", class = "MAGE", money = 7, updated = now - 3 * 86400,
                bags = { [7001] = 12000 } },
            ["Player-4-Bad"] = { name = 5 },
        },
        warband = { updated = now - 30, items = { [2589] = 9 } },
        junk = { 1, 2 },
    }
end
F, ns = setup({ before = function() T.world.sv.FathomInventoryDB = seeded() end })
Store = ns.InvStore
local db = _G.FathomInventoryDB
T.eq(db and db.version, 1, "the saved variable is version 1 after load")
T.eq(db and db.junk, nil, "and checked: junk dropped")
T.eq(db and db.chars["Player-4-Bad"], nil, "a bad character dropped")
T.eq(db, Store.Data(), "the global is the store's checked table")
T.check(F.Inventory.Generation() > 0, "the core's source is set at load")
-- Load sets the source once, after the check.
local setCalls, sawClean = 0, nil
local realSet = F.Inventory.SetSource
F.Inventory.SetSource = function(src)
    setCalls = setCalls + 1
    sawClean = _G.FathomInventoryDB and _G.FathomInventoryDB.junk == nil and _G.FathomInventoryDB.version == 1
    realSet(src)
end
local g0 = Store.Generation()
Store.Load({ version = 1, chars = {}, junk = 1 })
T.eq(setCalls, 1, "Load sets the source once")
T.eq(sawClean, true, "after the check (the global is clean when it is set)")
T.check(Store.Generation() > g0, "Load bumps the generation")
F.Inventory.SetSource = realSet
-- Back to the seeded file for the rest.
T.reset()
F, ns = setup({ before = function() T.world.sv.FathomInventoryDB = seeded() end })
Store = ns.InvStore
db = _G.FathomInventoryDB

---------------------------------------------------------------------------
-- 3. Snapshots: the bags at login, the GUID kept through a rename
---------------------------------------------------------------------------
local me = db.chars[ME]
T.check(me ~= nil, "the current character, by GUID")
T.eq(me and me.name, "Tester", "renamed: the entry keeps its GUID and takes the new name")
local n = 0
for _, ch in pairs(db.chars) do if ch.name == "Tester" or ch.name == "OldName" then n = n + 1 end end
T.eq(n, 1, "one entry for the renamed character")
T.eq(me.realm, "ArgentDawn", "its realm, normalized")
T.eq(me.realmDisplay, "Argent Dawn", "and readable")
T.eq(me.class, "PRIEST", "its class (the file name, not the localised one)")
T.eq(me.faction, "Alliance", "its faction")
T.eq(me.money, 123456, "its money")
T.eq(me.updated, time(), "updated now")
T.eq(me.bags[2589], 27, "one count per item ID: two stacks added")
T.eq(me.bags[6948], 1, "the hearthstone")
T.eq(me.bags[5000], 1, "bag 1 read too")
T.eq(me.bags[7001], nil, "the bank is not read as bags")
T.eq(nkeys(me.bags), 5, "five item IDs")
T.eq(me.bank, nil, "bank never seen: nil, not empty")
for id, v in pairs(me.bags) do
    T.check(type(id) == "number" and type(v) == "number", "IDs and counts only")
end

-- After a burst of bag events: one snapshot a second later.
local gen = Store.Generation()
T.world.bags[0][1] = nil
T.bagUpdate(0)
T.bagUpdate(0)
T.advance(0.5)
T.bagUpdate(0)
T.eq(db.chars[ME].bags[6948], 1, "not before the second has passed")
T.eq(Store.Generation(), gen, "nothing written yet")
T.advance(0.6)
T.eq(db.chars[ME].bags[6948], nil, "a second after the first event: snapshot")
T.eq(Store.Generation(), gen + 1, "one write for the burst")
T.advance(2)
T.eq(Store.Generation(), gen + 1, "and no second")

-- Money.
gen = Store.Generation()
T.world.money = 99
T.fire("PLAYER_MONEY")
T.advance(1)
T.eq(db.chars[ME].money, 99, "money changes: snapshot")
T.eq(Store.Generation(), gen + 1, "generation up")

-- In combat: waits until combat ends.
T.enterCombat()
T.world.bags[1][2] = item(118, "Minor Healing Potion", 1, 2)
T.bagUpdate(1)
T.advance(5)
T.eq(db.chars[ME].bags[118], 5, "in combat: no snapshot")
T.leaveCombat()
T.eq(db.chars[ME].bags[118], 7, "after combat: taken")

-- Logout: at once.
T.world.bags[0][5] = nil
T.world.money = 0 -- WoW Forever reports 0 gold at a logout to the character list
T.fire("PLAYER_LOGOUT")
T.eq(db.chars[ME].bags[118], 2, "at logout, at once")
T.eq(db.chars[ME].money, 99, "at logout: the session's gold, not the 0 the game reports then")
-- Gold that changes just before logout, its snapshot not run yet: the
-- logout keeps the new amount, and a real 0 (all spent) is kept too.
F, ns = setup({ before = function() T.world.sv.FathomInventoryDB = seeded() end })
Store, db = ns.InvStore, _G.FathomInventoryDB
T.world.money = 555
T.fire("PLAYER_MONEY")
T.world.money = 0
T.fire("PLAYER_LOGOUT")
T.eq(db.chars[ME].money, 555, "logout before the money snapshot ran: the PLAYER_MONEY gold")
F, ns = setup({ before = function() T.world.sv.FathomInventoryDB = seeded() end })
Store, db = ns.InvStore, _G.FathomInventoryDB
T.world.money = 0
T.fire("PLAYER_MONEY")
T.fire("PLAYER_LOGOUT")
T.eq(db.chars[ME].money, 0, "all gold spent in the session: 0 at logout")
-- Nothing read this session (login in combat, logout before it ended):
-- the stored gold stays.
F, ns = setup({ before = function()
    T.world.sv.FathomInventoryDB = seeded()
    T.world.sv.FathomInventoryDB.chars[ME].money = 777
    T.enterCombat()
end })
Store, db = ns.InvStore, _G.FathomInventoryDB
T.world.money = 0
T.fire("PLAYER_LOGOUT")
T.eq(db.chars[ME].money, 777, "no gold read this session: the stored gold stays at logout")
-- (Logout ends the session: a new one for the rest.)
F, ns = setup({ before = function() T.world.sv.FathomInventoryDB = seeded() end })
Store, db = ns.InvStore, _G.FathomInventoryDB

-- No GetNormalizedRealmName: the readable realm without spaces or hyphens.
local normal = _G.GetNormalizedRealmName
_G.GetNormalizedRealmName = nil
_G.GetRealmName = function() return "Azjol-Nerub Two" end
Store.Snapshot()
T.eq(db.chars[ME].realm, "AzjolNerubTwo", "normalized from the readable realm")
T.eq(db.chars[ME].realmDisplay, "Azjol-Nerub Two", "the readable one kept as it is")
_G.GetRealmName = function() return string.rep("y", 70) end
Store.Snapshot()
T.eq(db.chars[ME].realmDisplay, "Azjol-Nerub Two", "a readable realm over 64 characters: the stored one stays")
T.eq(db.chars[ME].realm, "AzjolNerubTwo", "and so does the stored realm (one unreadable moment does not wipe it)")
_G.GetRealmName = function() return Secret.new("Argent Dawn") end
_G.GetNormalizedRealmName = function() return Secret.new("ArgentDawn") end
ok0, err0 = pcall(Store.Snapshot)
T.check(ok0, "a secret realm doesn't error: " .. tostring(err0))
T.check(type(db.chars[ME].realm) == "string" and not Secret.is(db.chars[ME].realm), "a secret realm is not stored")
T.eq(db.chars[ME].realmDisplay, nil, "nor a secret readable one")
_G.GetNormalizedRealmName = normal
_G.GetRealmName = function() return "Argent Dawn" end
Store.Snapshot()
T.eq(db.chars[ME].realm, "ArgentDawn", "(realm back)")

-- Bags that read as no slots keep the last snapshot.
local saved = T.world.bags
T.world.bags = {}
T.world.money = 4321
T.check(Store.Snapshot(), "a snapshot with no bags loaded still writes")
T.eq(db.chars[ME].money, 4321, "the money (changed before it)")
T.eq(db.chars[ME].bags[2589], 27, "and keeps the last bags")
T.world.bags = saved
T.world.money = 123456
Store.Snapshot()

-- Text the game shows as is: a "|" escape (a colour, a texture) or more
-- than 64 characters in a name, realm, readable realm or class never
-- stays in the file, whether hand-edited or read from the client.
local PIPE = { "|cffff0000Evil|r", "|TInterface\\Icons\\x:0|t", "a||b", "|" }
local LONG = string.rep("z", 65)
local function cleanText(c, what)
    for _, k in ipairs({ "name", "realm", "realmDisplay", "class" }) do
        local v = c[k]
        T.check(v == nil or (type(v) == "string" and not v:find("|", 1, true)), what .. ": no \"|\" in " .. k
            .. " (" .. tostring(v) .. ")")
        T.check(v == nil or #v <= 64, what .. ": " .. k .. " at most 64 characters")
    end
end
local edited = { version = 1, chars = {
    ["Player-1-Fine"] = { name = "Fine", realm = "ArgentDawn", realmDisplay = "Argent Dawn", class = "MAGE", bags = { [1] = 1 } },
    ["Player-1-Long1"] = { name = LONG, realm = "R", bags = {} },
    ["Player-1-Long2"] = { name = "L2", realm = LONG, bags = {} },
    ["Player-1-Long3"] = { name = "L3", realm = "R", class = LONG, bags = {} },
} }
for i, s in ipairs(PIPE) do
    edited.chars["Player-1-PN" .. i] = { name = s, realm = "R", bags = {} }
    edited.chars["Player-1-PR" .. i] = { name = "PR" .. i, realm = s, bags = {} }
    edited.chars["Player-1-PD" .. i] = { name = "PD" .. i, realm = "R", realmDisplay = s, bags = {} }
    edited.chars["Player-1-PC" .. i] = { name = "PC" .. i, realm = "R", class = s, bags = {} }
end
local checked = Store.Check(edited)
for guid, ch in pairs(checked.chars) do cleanText(ch, "hand-edited " .. guid) end
local fine = checked.chars["Player-1-Fine"]
T.check(fine and fine.name == "Fine" and fine.realm == "ArgentDawn" and fine.realmDisplay == "Argent Dawn"
    and fine.class == "MAGE", "a clean character is kept as it was")
T.check(checked.chars["Player-1-Long1"] == nil or checked.chars["Player-1-Long1"].name ~= LONG, "a name over 64: dropped")
T.check(checked.chars["Player-1-Long2"] == nil or checked.chars["Player-1-Long2"].realm ~= LONG, "a realm over 64: dropped")
T.eq(checked.chars["Player-1-Long3"] and checked.chars["Player-1-Long3"].class, nil, "a class over 64: dropped")
-- (Each "|" taken out; the rest of the text kept.)
T.eq(checked.chars["Player-1-PD1"].realmDisplay, "cffff0000Evilr", "a colour code's \"|\" taken out of a readable realm")
T.eq(checked.chars["Player-1-PC2"].class, "TInterface\\Icons\\x:0t", "a texture's \"|\" taken out of a class")
T.eq(checked.chars["Player-1-PR3"].realm, "ab", "\"||\" taken out of a realm")
T.eq(checked.chars["Player-1-PN1"] and checked.chars["Player-1-PN1"].name, "cffff0000Evilr", "and out of a name")
-- The same from the client.
local unitName, unitClass, realmOf, normalOf = _G.UnitName, _G.UnitClass, _G.GetRealmName, _G.GetNormalizedRealmName
for i, s in ipairs({ PIPE[1], PIPE[2], LONG }) do
    _G.UnitName = function(u) if u == "player" then return s end return unitName(u) end
    _G.UnitClass = function(u) if u == "player" then return "Evil", s, 5 end return unitClass(u) end
    _G.GetRealmName = function() return s end
    _G.GetNormalizedRealmName = function() return s end
    ok0, err0 = pcall(Store.Snapshot)
    T.check(ok0, "odd text from the client doesn't error: " .. tostring(err0))
    cleanText(db.chars[ME], "from the client (" .. i .. ")")
end
_G.UnitName, _G.UnitClass, _G.GetRealmName, _G.GetNormalizedRealmName = unitName, unitClass, realmOf, normalOf
Store.Snapshot()
T.eq(db.chars[ME].name, "Tester", "(name back)")
T.eq(db.chars[ME].class, "PRIEST", "(class back)")
T.eq(db.chars[ME].realm, "ArgentDawn", "(realm back)")
-- A count over 10^6 stops there.
T.world.bags[5][1] = item(4000, "Sand", 1, 999999)
T.world.bags[5][2] = item(4000, "Sand", 1, 999999)
Store.Snapshot()
T.eq(db.chars[ME].bags[4000], 1000000, "counts stop at 10^6")
T.world.bags[5][1], T.world.bags[5][2] = nil, nil

---------------------------------------------------------------------------
-- 4. Secret values: a secret slot is skipped, nothing secret stored
---------------------------------------------------------------------------
local getInfo = C_Container.GetContainerItemInfo
-- One slot's ID secret, another's count, a third's whole record.
C_Container.GetContainerItemInfo = function(bagID, slot)
    local info = getInfo(bagID, slot)
    if bagID == 0 and slot == 2 and info then info.itemID = Secret.new(info.itemID) end
    if bagID == 0 and slot == 4 and info then info.stackCount = Secret.new(info.stackCount) end
    if bagID == 1 and slot == 1 and info then return Secret.new(info) end
    return info
end
local getMoney = _G.GetMoney
_G.GetMoney = function() return Secret.new(5) end
local ok, err = pcall(Store.Snapshot)
T.check(ok, "secret item data doesn't error: " .. tostring(err))
me = db.chars[ME]
T.eq(me.bags[2589], 7, "a secret ID: that stack skipped, the other kept")
T.eq(me.bags[2488], nil, "a secret count: that slot skipped")
T.eq(me.bags[5000], nil, "a secret record: that slot skipped")
T.eq(me.bags[6948], 1, "a readable slot read")
T.eq(me.money, 123456, "secret money: the last money kept")
T.check(secretFree(db), "nothing secret in FathomInventoryDB")
-- Every value secret (W.bagsSecret), in combat and out.
C_Container.GetContainerItemInfo = getInfo
_G.GetMoney = getMoney
T.world.bagsSecret = true
T.enterCombat()
T.bagUpdate(0)
T.advance(2)
T.leaveCombat()
T.check(secretFree(db), "after combat with every value secret: nothing secret stored")
T.eq(nkeys(db.chars[ME].bags), 0, "every slot skipped")
T.world.bagsSecret = false
Store.Snapshot()
T.eq(db.chars[ME].bags[2589], 27, "readable again: read again")

---------------------------------------------------------------------------
-- 5. The bank: only at a banker; never on closing
---------------------------------------------------------------------------
T.eq(Store.SnapshotBank(), false, "no bank snapshot away from a banker")
T.eq(db.chars[ME].bank, nil, "still never seen")
T.fire("PLAYERBANKSLOTS_CHANGED")
T.advance(2)
T.eq(db.chars[ME].bank, nil, "a bank slot event away from the banker reads nothing")
local wb0 = db.warband
gen = Store.Generation()
T.banker(true)
T.eq(Store.Generation(), gen + 1, "the bank opens: one write, the generation up by one")
me = db.chars[ME]
T.check(type(me.bank) == "table", "the bank opens: read")
T.eq(me.bank[7001], 12, "the first tab")
T.eq(me.bank[7003], 4, "the second tab")
T.eq(me.bank[2589], 100, "bank counts apart from the bags")
T.eq(me.bank[7004], nil, "the warband tab is not this character's bank")
T.eq(me.bankUpdated, time(), "bank age now")
T.check(db.warband ~= wb0 and db.warband.items[7004] == 1, "the warband bank read (usable here)")
T.eq(db.warband.items[2589], 3, "with its counts")
T.eq(db.warband.updated, time(), "warband age now")
-- The bank snapshot reads the bags the bank window shows (the character
-- tabs for the character bank, the warband tabs for the warband bank).
do
    local readBy, shown = snapshotBankBags(Store, ns)
    T.eq(shown, "6,7,12", "(the bank window shows the two character tabs and the warband tab)")
    T.eq(readBy, shown, "the bank snapshot reads exactly the bags the bank window shows")
end
-- A slot event at the banker: read again, a second later.
T.world.bags[6][1] = item(7001, "Copper Ore", 1, 30)
gen = Store.Generation()
T.fire("PLAYERBANKSLOTS_CHANGED")
T.eq(db.chars[ME].bank[7001], 12, "not at once")
T.eq(Store.Generation(), gen, "nor the generation")
T.advance(1.1)
T.eq(db.chars[ME].bank[7001], 30, "a bank slot event: the bank read again")
T.eq(Store.Generation(), gen + 1, "a bank slot event: one write, the generation up by one")
-- Closing: no snapshot, even of what changed.
T.world.bags[6][1] = item(7001, "Copper Ore", 1, 1)
T.advance(0.2)
T.banker(false)
T.advance(2)
T.eq(db.chars[ME].bank[7001], 30, "BANKFRAME_CLOSED takes no snapshot")
T.fire("PLAYERBANKSLOTS_CHANGED")
T.bagUpdate(6)
T.advance(2)
T.eq(db.chars[ME].bank[7001], 30, "nor any bank event after it")
-- The warband bank not usable: kept as it was.
T.world.bankUnusable[2] = true
local wb1 = db.warband
T.world.bags[12][1] = nil
T.banker(true)
T.eq(db.warband, wb1, "CanUseBank(Account) false: the warband bank not written")
T.eq(db.warband.items[7004], 1, "and kept as it was")
T.eq(db.chars[ME].bank[7001], 1, "the character bank still read")
T.banker(false)
T.world.bankUnusable[2] = nil
-- The character bank not usable here (a warband-only banker:
-- CanUseBank(Character) false): the saved bank and its age stay exactly
-- as they were; the warband bank is still read.
local CHAR = Enum.BankType.Character
T.advance(30)
local bank0, bankAge0 = db.chars[ME].bank, db.chars[ME].bankUpdated
local bankCopy = copy(bank0)
T.check(nkeys(bank0) > 0, "(an earlier bank with items)")
T.world.bankUnusable[CHAR] = true
T.world.bags[6][1] = item(7001, "Copper Ore", 1, 77)
T.world.bags[12][2] = item(2589, "Linen Cloth", 1, 15)
T.banker(true)
T.eq(db.chars[ME].bank, bank0, "CanUseBank(Character) false: the bank not replaced")
T.check(same(db.chars[ME].bank, bankCopy), "nor changed (not blanked)")
T.eq(db.chars[ME].bankUpdated, bankAge0, "and its age kept")
T.eq(db.warband.items[2589], 15, "the warband bank still read")
T.eq(db.warband.updated, time(), "with its age now")
-- A slot event there: the same.
T.world.bags[6][1] = item(7001, "Copper Ore", 1, 78)
T.fire("PLAYERBANKSLOTS_CHANGED")
T.advance(1.1)
T.check(same(db.chars[ME].bank, bankCopy), "a slot event at a warband-only banker: the bank kept")
T.eq(db.chars[ME].bankUpdated, bankAge0, "and its age")
T.banker(false)
T.world.bankUnusable[CHAR] = nil
-- The character bank tabs read as no slots: kept too.
T.advance(30)
local tabs = { T.world.bags[6], T.world.bags[7] }
T.world.bags[6], T.world.bags[7] = { size = 0 }, { size = 0 }
T.banker(true)
T.eq(db.chars[ME].bank, bank0, "bank tabs with 0 slots: the bank not replaced")
T.check(same(db.chars[ME].bank, bankCopy), "nor blanked")
T.eq(db.chars[ME].bankUpdated, bankAge0, "and its age kept")
T.banker(false)
T.world.bags[6], T.world.bags[7] = tabs[1], tabs[2]
T.world.bags[6][1] = item(7001, "Copper Ore", 1, 1)
T.world.bags[12][2] = item(2589, "Linen Cloth", 1, 3)
-- At the banker in combat: waits.
T.world.bags[7][1] = item(7003, "Silk Cloth", 1, 9)
T.enterCombat()
T.banker(true)
T.eq(db.chars[ME].bank[7003], 4, "the bank opened in combat: not read yet")
T.leaveCombat()
T.eq(db.chars[ME].bank[7003], 9, "read when combat ends")
T.banker(false)
-- An empty bank is empty, not never seen.
for id = 6, 7 do for slot = 1, 98 do T.world.bags[id][slot] = nil end end
T.banker(true)
T.check(type(db.chars[ME].bank) == "table" and nkeys(db.chars[ME].bank) == 0, "an empty bank: empty, not nil")
T.banker(false)
T.check(secretFree(db), "nothing secret after the bank")

---------------------------------------------------------------------------
-- 6. Counts (the core's source) and Forget
---------------------------------------------------------------------------
local list, warband = F.Inventory.Counts(2589)
T.check(type(list) == "table", "Fathom.Inventory.Counts reads the store")
local byName = {}
for _, x in ipairs(list or {}) do byName[x.name] = x end
T.eq(list and #list, 2, "every character holding it, none other")
T.eq(byName.Tester and byName.Tester.bags, 27, "the current character's bags")
T.eq(byName.Tester and byName.Tester.bank, 0, "and bank")
T.eq(byName.Tester and byName.Tester.isCurrent, true, "marked current")
T.eq(byName.Tester and byName.Tester.realm, "ArgentDawn", "with realm")
T.eq(byName.Tester and byName.Tester.realmDisplay, "Argent Dawn", "and the readable realm")
T.eq(byName.Brom and byName.Brom.realmDisplay, "Gehennas Old", "another's readable realm")
T.eq(byName.Tester and byName.Tester.class, "PRIEST", "and class")
T.eq(byName.Brom and byName.Brom.bags, 5, "another's bags")
T.eq(byName.Brom and byName.Brom.bank, 40, "and bank")
T.eq(byName.Brom and byName.Brom.isCurrent, false, "not current")
T.eq(byName.aria, nil, "a character without it is not listed")
T.eq(warband, 3, "the warband count")
list, warband = F.Inventory.Counts(1)
T.eq(#list, 0, "an item nobody has: an empty list")
T.eq(warband, nil, "and no warband count")
-- Forget.
gen = Store.Generation()
T.eq(Store.Forget(ME), false, "the current character can't be forgotten")
T.eq(Store.Forget("Player-9-Nobody"), false, "nor an unknown one")
T.eq(Store.Forget(5), false, "nor a key that is no GUID")
T.eq(Store.Generation(), gen, "no write, no new generation")
T.eq(Store.Forget(OTHER), true, "another character is forgotten")
T.eq(db.chars[OTHER], nil, "its entry dropped")
T.eq(Store.Generation(), gen + 1, "Forget bumps the generation")
T.eq(F.Inventory.Generation(), gen + 1, "seen through the core")
list = F.Inventory.Counts(2589)
T.eq(#list, 1, "gone from the counts")

---------------------------------------------------------------------------
-- 7. A newer file (version 2): read, never written
---------------------------------------------------------------------------
local future = { version = 2, chars = { [ME] = { name = "Tester", realm = "Realm", updated = 5, bags = { [6948] = 4 } },
    [OTHER] = { name = "Brom", realm = "Gehennas", updated = 5, bags = { [2589] = 2 } } }, extra = { keep = "me" } }
local before = copy(future)
F, ns = setup({ before = function() T.world.sv.FathomInventoryDB = future end })
Store = ns.InvStore
T.eq(Store.IsNewer(), true, "a version 2 file is newer")
T.eq(_G.FathomInventoryDB, future, "the saved variable is left as it was")
T.bagUpdate(0)
T.fire("PLAYER_MONEY")
T.advance(2)
T.banker(true)
T.advance(2)
T.banker(false)
T.eq(Store.Forget(OTHER), false, "Forget does nothing")
T.fire("PLAYER_LOGOUT")
T.check(same(_G.FathomInventoryDB, before), "after login, bag, money, bank and logout: never written")
list = F.Inventory.Counts(6948)
T.eq(list and #list, 1, "but read")
T.eq(list and list[1] and list[1].bags, 4, "its counts")

---------------------------------------------------------------------------
-- 8. The All characters icon in the bag window's search row
---------------------------------------------------------------------------
local Kit
local function edgesAre(b, token)
    local r, g, bl = Kit.color(token)
    local edges = 0
    for _, t in ipairs(b.children or {}) do
        if t.kind == "Texture" and t.layer == "BORDER" then
            edges = edges + 1
            local col = t.color
            if not (type(col) == "table" and math.abs(col[1] - r) < 1e-6 and math.abs(col[2] - g) < 1e-6
                and math.abs(col[3] - bl) < 1e-6) then return false end
        end
    end
    return edges == 4
end
local function anchorOf(f, point)
    for _, p in ipairs(f.points) do if p[1] == point then return p end end
end

F, ns = setup({ before = function() T.world.sv.FathomInventoryDB = seeded() end })
Store, db = ns.InvStore, _G.FathomInventoryDB
Kit = ns.host:Kit()
local BW, IW = ns.Window, ns.InvWindow
local win = BW.Frame()
win:Show()
local icon = BW.InventoryToggle()
local slotsIcon = BW.BagSlotToggle()
T.check(icon ~= nil and icon ~= slotsIcon, "an All characters icon of its own")
T.eq(icon:GetParent(), win, "on the bag window")
T.eq(icon:GetWidth(), Kit.px(24), "Kit.px(24) wide")
T.eq(icon.height, Kit.px(24), "and tall")
local ia, sa = anchorOf(icon, "TOPRIGHT"), anchorOf(slotsIcon, "TOPRIGHT")
-- (The short form SetPoint("TOPRIGHT", x, y): relative to the parent.)
T.check(ia and sa and type(ia[2]) == "number" and type(sa[2]) == "number", "both placed from the window's right edge")
T.eq(ia and ia[2], sa and (sa[2] - slotsIcon:GetWidth() - 6), "left of the bag slots icon, 6 px apart")
T.eq(ia and ia[3], sa and sa[3], "level with it")
T.check(icon.icon.texture == "Interface\\Icons\\INV_Misc_GroupNeedMore"
    or icon.icon.texture == "Interface\\Icons\\INV_Misc_Bag_10_Blue", "the group icon (or its fallback)")
T.eq(ns.InvWindow, IW, "the All characters window is ns.InvWindow")
T.eq(BW.InventoryWindow, nil, "the bag window no longer exports it")
-- Closed: greyed, control border.
T.eq(icon.icon.desaturated, true, "closed: greyed")
T.check(edgesAre(icon, Kit.CONTROL), "closed: control border")
-- The tooltip.
icon.scripts.OnEnter(icon)
T.eq(GameTooltip.lines[1], "All characters", "tooltip title")
T.check(GameTooltip:Text():find("Every character's bags and bank, and your warband bank. Read-only.", 1, true),
    "tooltip line: " .. GameTooltip:Text())
icon.scripts.OnLeave(icon)
-- A click opens the window: in colour, accent border.
icon:Click()
T.check(IW.IsShown(), "a click opens the All characters window")
T.eq(icon.icon.desaturated, false, "open: in colour")
T.check(edgesAre(icon, Kit.ACCENT), "open: accent border")
T.eq(BW.BagSlotsWanted(), false, "the bag slots stay as they were")
icon:Click()
T.check(not IW.IsShown(), "a second click closes it")
T.eq(icon.icon.desaturated, true, "closed again: greyed")
T.check(edgesAre(icon, Kit.CONTROL), "closed again: control border")
IW.Show()
T.eq(icon.icon.desaturated, false, "opened any other way: the icon follows")
IW.Frame():Hide() -- (Esc, or its close button)
T.eq(icon.icon.desaturated, true, "closed any other way: the icon follows")
-- The bank window has no icons.
T.banker(true)
local bwin = ns.BankWindow.Frame()
local ICONS = { ["Interface\\Icons\\INV_Misc_GroupNeedMore"] = true, ["Interface\\Icons\\INV_Misc_Bag_10_Blue"] = true,
    ["Interface\\Buttons\\Button-Backpack-Up"] = true }
local function hasIcon(f, seen)
    seen = seen or {}
    if seen[f] then return false end
    seen[f] = true
    if f.kind == "Texture" and ICONS[f.texture] then return true end
    for _, ch in ipairs(f.children or {}) do if hasIcon(ch, seen) then return true end end
    return false
end
T.check(bwin ~= nil and not hasIcon(bwin), "the bank window has neither icon")
T.check(hasIcon(win), "(the probe finds the bag window's)")
T.banker(false)

---------------------------------------------------------------------------
-- 9. The window
---------------------------------------------------------------------------
IW.Show()
local iwin = IW.Frame()
T.eq(_G.FathomInventoryWindow, iwin, "the frame FathomInventoryWindow")
local esc = false
for _, name in ipairs(UISpecialFrames) do if name == "FathomInventoryWindow" then esc = true end end
T.check(esc, "closes with Esc (UISpecialFrames)")
T.eq(iwin.strata, "HIGH", "strata HIGH")
-- Its place, kept in charsPoint.
iwin.points = { { "TOPLEFT", UIParent, "TOPLEFT", 120, -80 } }
iwin.scripts.OnDragStop(iwin)
local cp = ns.host:GetDB().charsPoint
T.check(cp and cp[1] == "TOPLEFT" and cp[3] == 120 and cp[4] == -80, "a drag saves charsPoint")
T.eq(ns.host:GetDB().point, nil, "not the bag window's point")
IW.Hide()
IW.Show()
local p1 = iwin.points[1]
T.check(p1 and p1[1] == "TOPLEFT" and p1[4] == 120 and p1[5] == -80, "opened again where it was left")
-- The Bags settings put it back.
local putBack
for _, e in ipairs(F.settingsPages.Bags.options) do
    if e.label == "Put the All characters window back" then putBack = e end
end
T.check(putBack and putBack.type == "button" and type(putBack.onClick) == "function",
    "the Bags settings have \"Put the All characters window back\"")
local defaultAt
if putBack then
    putBack.onClick()
    T.eq(ns.host:GetDB().charsPoint, nil, "clicking it clears charsPoint")
    defaultAt = iwin.points[1]
    T.check(defaultAt and defaultAt[1] == "BOTTOMRIGHT", "and moves the open window to its default place at once")
    IW.Hide()
    IW.Show()
    p1 = iwin.points[1]
    T.check(p1 and defaultAt and p1[1] == defaultAt[1] and p1[2] == defaultAt[2] and p1[3] == defaultAt[3]
        and p1[4] == defaultAt[4] and p1[5] == defaultAt[5], "opened again: at its default place")
    T.check(p1 and not (p1[1] == "TOPLEFT" and p1[4] == 120), "not where it was dragged")
end
-- The whole saved shape, { point, relPoint, x, y, scale }, comes from a drag.
local fdb = ns.host:GetDB()
iwin.points = { { "BOTTOMLEFT", UIParent, "TOPRIGHT", 30, 40 } }
iwin.scripts.OnDragStop(iwin)
T.eq(fdb.charsPoint[1], "BOTTOMLEFT", "a drag saves the point")
T.eq(fdb.charsPoint[2], "TOPRIGHT", "and the point it is anchored to")
T.eq(fdb.charsPoint[3], 30, "and x")
T.eq(fdb.charsPoint[4], 40, "and y")
T.eq(fdb.charsPoint[5], iwin:GetScale(), "and the window's scale")
T.eq(fdb.bankPoint, nil, "not the bank window's place")
-- A position saved before the scale was kept (four values) still loads.
fdb.charsPoint = { "TOPLEFT", "TOPLEFT", 120, -80 }
IW.Hide()
IW.Show()
T.check(iwin.points[1][1] == "TOPLEFT" and iwin.points[1][4] == 120 and iwin.points[1][5] == -80,
    "an old four-value position still loads")
-- No anchor-to point: it anchors to itself.
fdb.charsPoint = { "TOPRIGHT", nil, -20, -30, 1 }
IW.Hide()
IW.Show()
T.check(iwin.points[1][1] == "TOPRIGHT" and iwin.points[1][3] == "TOPRIGHT" and iwin.points[1][4] == -20,
    "a position with no relPoint loads")
-- A saved position that isn't one gives the default place.
fdb.charsPoint = nil
IW.Hide()
IW.Show()
local home = { iwin.points[1][1], iwin.points[1][2], iwin.points[1][3], iwin.points[1][4], iwin.points[1][5] }
for _, bad in ipairs({ { "NOWHERE", "TOPLEFT", 1, 2 }, { "TOPLEFT", "SIDEWAYS", 1, 2 }, { "TOPLEFT", "TOPLEFT", "x", 0 },
    { "TOPLEFT", "TOPLEFT", 0 / 0, 0 }, { "TOPLEFT", "TOPLEFT", 1, math.huge }, "TOPLEFT" }) do
    fdb.charsPoint = bad
    IW.Hide()
    IW.Show()
    local q = iwin.points[1]
    T.check(q[1] == home[1] and q[2] == home[2] and q[3] == home[3] and q[4] == home[4] and q[5] == home[5],
        "a bad saved All characters position gives the default place")
end
fdb.charsPoint = { "TOPLEFT", "TOPLEFT", 120, -80, 1 }
IW.Hide()
IW.Show()
T.eq(iwin.points[1][4], 120, "a good one is still used")
-- (Back to the dragged place for the rest.)
iwin.points = { { "TOPLEFT", UIParent, "TOPLEFT", 120, -80 } }
iwin.scripts.OnDragStop(iwin)

-- The list: the current character first, then by name, then realm; the
-- warband bank last.
local now = time()
db.chars["Player-5-Aria"] = { name = "Aria", realm = "Zeta", class = "MAGE", updated = now - 120, bags = {} }
db.chars["Player-6-Aria"] = { name = "Aria", realm = "Alpha", class = "MAGE", updated = now - 120, bags = {} }
IW.Pick(ME)
local rows = IW.Rows()
local names = {}
for _, r in ipairs(rows) do names[#names + 1] = r.name:GetText() .. "/" .. (r.sub:IsShown() and r.sub:GetText() or "") end
T.eq(table.concat(names, "|"),
    "Tester/Argent Dawn · now|Aria/Alpha · 2 min|aria/Firemaw · 3 d|Aria/Zeta · 2 min|Brom/Gehennas Old · 2 h|Warband bank/",
    "current first, then name (any case), then realm, warband last; the readable realm (else realm) and age under the name")
T.eq(rows[#rows].key, IW.WARBAND, "the warband row's key")
-- The picked row.
for _, r in ipairs(rows) do
    T.eq(r.bar:IsShown(), r.key == ME, "only the picked row has its bar: " .. r.name:GetText())
end
IW.Pick(OTHER)
T.eq(IW.Picked(), OTHER, "a pick")
for _, r in ipairs(IW.Rows()) do
    if r.key == OTHER then T.check(r.bar:IsShown(), "the picked row marked") end
    if r.key == ME then T.check(not r.bar:IsShown(), "the other unmarked") end
end
-- Clicking a row picks it.
IW.Rows()[1]:Click()
T.eq(IW.Picked(), ME, "a click on a row picks it")
T.eq(IW.ListNote(), nil, "other characters known: no note under the list")

-- Header and sections with their ages.
IW.Pick(OTHER)
local htext = IW.Header()
T.check(htext:find("Brom", 1, true) and htext:find("Gehennas Old", 1, true), "header: name and readable realm: " .. htext)
local heads = IW.Headings()
T.eq(#heads, 2, "two sections")
T.eq(heads[1].text, "BAGS", "BAGS")
T.eq(heads[1].age, "seen 2 h ago", "with its age")
T.eq(heads[2].text, "BANK", "BANK")
T.eq(heads[2].age, "seen 1 day ago", "with its age")
IW.Pick(THIRD)
heads = IW.Headings()
T.eq(heads[1].age, "seen 3 days ago", "days")
T.eq(heads[2].age, "never", "a bank never seen: never")
T.check(IW.Header():find("Firemaw", 1, true), "no readable realm: the header falls back to realm")
local notes = IW.Notes()
T.eq(notes[1], "Bank never seen. Open the bank once on this character.", "and says so")
local cells = IW.Cells()
T.eq(#cells, 1, "one cell")
T.eq(cells[1].n, 12000, "the count")
T.eq(cells[1].count:GetText(), "12k", "10,000 and up: 12k")
T.eq(IW.CountText(10000), "10k", "10000: 10k")
T.eq(IW.CountText(9999), "9999", "9999 written out")
T.eq(IW.CountText(1), "", "one: no number")
T.eq(IW.CountText(2), "2", "two")
T.eq(IW.Age(now - 59, now), "now", "under a minute: now")
T.eq(IW.Age(now - 3599, now), "59 min", "minutes")
T.eq(IW.Seen(now - 2 * 86400, now), "seen 2 days ago", "seen days ago")

-- Cells: one per item ID, by quality, then name, then ID.
T.world.bags[0][6] = item(7100, "Same Name", 1)
T.world.bags[0][7] = item(7099, "Same Name", 1)
T.world.bags[0][8] = item(7200, "Unknown", 4)
T.world.uncached[7200] = true
Store.Snapshot()
IW.Pick(ME)
local ids = {}
for _, cell in ipairs(IW.Cells()) do ids[#ids + 1] = tostring(cell.itemID) end
T.eq(table.concat(ids, ","), "5000,2488,6948,2589,118,7099,7100,7200,7001,2589,7003",
    "bags then bank; quality best first, then name, then ID; unknown names last")
local cl = IW.Cells()
T.eq(cl[4].n, 27, "one cell for two stacks of an item")
T.eq(cl[4].count:GetText(), "27", "with their count")
T.eq(cl[1].border[1]:IsShown(), true, "a quality border (rare)")
T.eq(cl[3].border[1]:IsShown(), false, "none for common")
heads = IW.Headings()
T.eq(heads[1].age, "seen just now", "bags seen just now")
T.eq(heads[2].age, "seen just now", "bank seen just now (opened earlier)")
local header, money = IW.Header()
T.check(header:find("Tester", 1, true) and header:find("Argent Dawn", 1, true) and header:find("Alliance", 1, true),
    "header: name, realm and faction: " .. header)
T.check(money ~= "", "the character's money")
T.check(IW.Gold():find("Gold", 1, true), "the account's gold in the foot")
-- The header's width: the pane's, less the money and 8 px, at least
-- Kit.px(60).
local function textChild(f, text)
    for _, ch in ipairs(f.children or {}) do
        if ch.kind == "FontString" and ch:GetText() == text then return ch end
    end
end
local headerFS, moneyFS = textChild(iwin, header), textChild(iwin, money)
T.check(headerFS ~= nil and moneyFS ~= nil, "(the header and money texts found)")
local bagsDB = ns.host:GetDB()
local layout0 = { bagsDB.columns, bagsDB.size, bagsDB.spacing }
local function paneWidth()
    local cols = math.max(1, math.floor(tonumber(bagsDB.columns) or 10))
    local size = math.max(16, tonumber(bagsDB.size) or 37)
    local gap = math.max(0, tonumber(bagsDB.spacing) or 4)
    return cols * size + (cols - 1) * gap + 12
end
for _, case in ipairs({ { 2, 16, 0, "narrow" }, { 4, 30, 2, "middling" }, { 12, 37, 4, "wide" } }) do
    bagsDB.columns, bagsDB.size, bagsDB.spacing = case[1], case[2], case[3]
    IW.Refresh(true)
    if headerFS and moneyFS then
        local want = math.max(Kit.px(60), paneWidth() - moneyFS:GetStringWidth() - 8)
        T.eq(headerFS:GetWidth(), want, case[4] .. " pane (" .. paneWidth() .. " px): the header's width")
    end
end
bagsDB.columns, bagsDB.size, bagsDB.spacing = 2, 16, 0
IW.Refresh(true)
T.check(headerFS and headerFS:GetWidth() >= Kit.px(60), "a narrow pane: never below Kit.px(60)")
bagsDB.columns, bagsDB.size, bagsDB.spacing = layout0[1], layout0[2], layout0[3]
IW.Refresh(true)

-- Search.
local shown = IW.SetSearch("cloth")
T.eq(shown, 3, "three cells match (Linen Cloth in bags and bank, Silk Cloth in the bank)")
for _, cell in ipairs(IW.Cells()) do
    T.check(cell.itemID == 2589 or cell.itemID == 7003, "only matching cells show: " .. cell.itemID)
end
for _, r in ipairs(IW.Rows()) do
    T.check(r.count:IsShown(), "a match count on every row: " .. r.name:GetText())
end
local counts = {}
for _, r in ipairs(IW.Rows()) do counts[r.name:GetText() .. "/" .. tostring(r.key)] = r.count:GetText() end
T.eq(counts["Tester/" .. ME], "2", "the current character: two item IDs match (bags and bank counted once)")
T.eq(counts["Brom/" .. OTHER], "1", "Brom: one")
T.eq(counts["aria/" .. THIRD], "0", "aria: none")
T.eq(counts["Warband bank/" .. IW.WARBAND], "1", "the warband bank: one")
shown = IW.SetSearch("zzz")
T.eq(shown, 0, "nothing matches")
T.eq(IW.Notes()[#IW.Notes()], 'No items match "zzz".', "says so")
T.eq(#IW.Headings(), 0, "no headings while nothing matches")
IW.SetSearch("")
T.eq(#IW.Cells(), 11, "search cleared: every cell back")
for _, r in ipairs(IW.Rows()) do T.check(not r.count:IsShown(), "no match counts without a search") end

-- Empty states.
for slot = 1, 16 do T.world.bags[0][slot] = nil end
T.world.bags[1][1], T.world.bags[1][2] = nil, nil
Store.Snapshot()
IW.Pick(ME)
notes = IW.Notes()
T.eq(notes[1], "Nothing in the bags.", "empty bags")
T.banker(true)
T.banker(false)
IW.Pick(ME)
notes = IW.Notes()
T.eq(notes[2], nil, "the bank has items: no note")
T.world.bags[6], T.world.bags[7] = bag(98), bag(98)
T.banker(true)
T.banker(false)
IW.Pick(ME)
notes = IW.Notes()
T.eq(notes[2], "The bank was empty.", "an empty bank")
IW.Pick(IW.WARBAND)
T.eq(IW.Headings()[1].text, "WARBAND BANK", "the warband bank's heading")
db.warband = nil
IW.Pick(IW.WARBAND)
T.eq(IW.Notes()[1], "Warband bank never seen. Open it at a banker.", "warband bank never seen")
T.eq(IW.Headings()[1].age, "never", "and its age never")
db.warband = { updated = now, items = {} }
IW.Pick(IW.WARBAND)
T.eq(IW.Notes()[1], "The bank was empty.", "an empty warband bank")

-- Forget.
IW.Pick(ME)
local fb = IW.ForgetButton()
T.check(fb:IsShown(), "Forget shows for a character")
T.eq(fb.off, true, "greyed on the current character")
T.eq(fb.offWhy, "You are playing this character.", "and says why")
T.eq(IW.AskForget(), false, "and asks nothing")
IW.Pick(IW.WARBAND)
T.check(not fb:IsShown(), "no Forget on the warband bank")
IW.Pick(OTHER)
T.eq(fb.off, false, "another character: Forget active")
T.eq(IW.AskForget(), true, "asks first")
local conf = IW.Confirm()
T.check(conf:IsShown(), "the question shows")
T.check(conf.label:GetText():find("Brom (Gehennas Old)", 1, true), "naming the character and readable realm: "
    .. conf.label:GetText())
T.check(db.chars[OTHER] ~= nil, "nothing dropped while it asks")
conf.cancel:Click()
T.check(not conf:IsShown(), "Cancel closes the question")
T.check(db.chars[OTHER] ~= nil, "and keeps the character")
IW.AskForget()
conf.ok:Click()
T.eq(db.chars[OTHER], nil, "Forget drops the entry")
T.eq(IW.Picked(), ME, "and picks the current character")
for _, r in ipairs(IW.Rows()) do T.check(r.key ~= OTHER, "gone from the list") end

-- Only the current character known: the note under the list.
for guid in pairs(db.chars) do if guid ~= ME then Store.Forget(guid) end end
IW.Pick(ME)
local note = IW.ListNote()
T.check(note ~= nil and note:find("Other characters show here once you log in on them with", 1, true),
    "alone: the note under the list: " .. tostring(note))
T.check(note and not note:find("{name}", 1, true), "with the addon's name filled in")

-- Data changes while it shows: drawn at once.
T.world.bags[0][1] = item(6948, "Hearthstone", 1)
Store.Snapshot()
T.eq(#IW.Cells(), 1, "a new snapshot shows at once")
IW.Hide()
T.check(secretFree(db), "nothing secret at the end")

---------------------------------------------------------------------------
-- 10. The bank snapshot's bags on an older client: the bank (-1), its bag
-- slots after the bags, and the reagent bank, as the bank window shows them
---------------------------------------------------------------------------
local function classic()
    T.olderBankClient({
        [-1] = bag(24, { [1] = item(7001, "Copper Ore", 1, 12) }),
        [6] = bag(10, { [1] = item(7003, "Silk Cloth", 1, 4) }),
        [7] = { size = 0 },
        [12] = false,
        [-3] = bag(98, { [1] = item(7005, "Mithril Ore", 1, 9) }),
    })
    _G.REAGENTBANK_CONTAINER = -3
    _G.IsReagentBankUnlocked = function() return true end
end
F, ns = setup({ before = classic })
Store, db = ns.InvStore, _G.FathomInventoryDB
T.check(not ns.Bank.IsModern(), "(an older client: no bank tabs)")
T.banker(true)
do
    local readBy, shown = snapshotBankBags(Store, ns)
    T.eq(shown, "-3,-1,6,7,8,9,10,11,12", "(the bank window shows the bank, its bag slots and the reagent bank)")
    T.eq(readBy, "-3,-1,6", "(only bags with slots are read)")
    T.eq(db.chars[ME].bank[7001], 12, "the bank read")
    T.eq(db.chars[ME].bank[7003], 4, "and its bank bag")
    T.eq(db.chars[ME].bank[7005], 9, "and the reagent bank, as the bank window shows it")
end
T.banker(false)
T.eq(table.concat(ns.Bank.BagIDs("character"), ","), "-1,6,7,8,9,10,11,12,-3", "an older client's character bank: its bags, then the reagent bank")
T.eq(#ns.Bank.BagIDs("account"), 0, "and no warband tabs")

---------------------------------------------------------------------------
-- 11. The bank's bag IDs (Bank.BagIDs), a 12.x client
---------------------------------------------------------------------------
F, ns = setup()
T.check(ns.Bank.IsModern(), "(a 12.x client)")
local tabs = ns.Bank.BagIDs("character")
T.check(#tabs >= 2 and tabs[1] == 6 and tabs[2] == 7, "the character tabs, from the first: " .. table.concat(tabs, ","))
local wtabs = ns.Bank.BagIDs("account")
T.check(#wtabs >= 1 and wtabs[1] == 12, "the warband tabs, from the first: " .. table.concat(wtabs, ","))
for _, id in ipairs(wtabs) do
    for _, other in ipairs(tabs) do T.check(id ~= other, "no bag in both banks: " .. id) end
end

---------------------------------------------------------------------------
-- 12. /fathom chars
---------------------------------------------------------------------------
-- Not there without Fathom Bags.
T.reset()
gameWorld()
_G.Settings = { RegisterCanvasLayoutCategory = function(frame, name) return { frame = frame, name = name } end,
    RegisterAddOnCategory = function() end }
T.loadAddon("Fathom", { modulesOn = true })
T.login()
SlashCmdList.FATHOM("chars")
T.eq(T.world.printed[#T.world.printed], "|cffff8000Fathom|r: Unknown command 'chars'. Type /fathom help.",
    "without Fathom Bags there is no /fathom chars")

-- With it: registered once.
F, ns = setup({ before = function() T.world.sv.FathomInventoryDB = seeded() end })
IW = ns.InvWindow
BW = ns.Window
local core = T.world.addons.Fathom.ns -- (Fathom's own, which keeps the command list)
local named = 0
for _, c in ipairs(core.commandList) do if c.name == "chars" then named = named + 1 end end
T.eq(named, 1, "/fathom chars is registered once")
T.check(type(core.commands.chars) == "function", "with a function to run")
T.check(core.TakesNothing("chars"), "a command that takes nothing")
for _, line in ipairs(core.HelpLines()) do
    if line:find("/fathom chars", 1, true) then T.check(not line:find("|", 1, true), "no | in its help (the game reads it as a code): " .. line) end
end
local function helpLines()
    local from = #T.world.printed
    SlashCmdList.FATHOM("help")
    local out = {}
    for i = from + 1, #T.world.printed do out[#out + 1] = T.world.printed[i] end
    return out
end
local listed = 0
for _, line in ipairs(helpLines()) do
    if line:find("/fathom chars - ", 1, true) then
        listed = listed + 1
        T.check(line:find("/fathom chars %- %l"), "its help line says what it does: " .. line)
    end
end
T.eq(listed, 1, "/fathom help lists /fathom chars once")
-- It opens, then closes, the All characters window.
T.check(not IW.IsShown(), "(the window is closed)")
SlashCmdList.FATHOM("chars")
T.check(IW.IsShown() and IW.Frame():IsShown(), "/fathom chars opens the All characters window")
SlashCmdList.FATHOM("chars")
T.check(not IW.IsShown(), "and again closes it")
SlashCmdList.FATHOM("chars")
T.check(IW.IsShown(), "and opens it again")
-- An extra word: the usage line, and the window is left as it is.
local before = #T.world.printed
SlashCmdList.FATHOM("chars now")
T.eq(#T.world.printed, before + 1, "an extra word: one line")
T.eq(T.world.printed[#T.world.printed], "|cffff8000Fathom|r: Usage: /fathom chars.", "the usage line")
T.check(IW.IsShown(), "an open window stays open")
IW.Hide()
SlashCmdList.FATHOM("chars now")
T.check(not IW.IsShown(), "a closed window stays closed")
T.eq(T.world.printed[#T.world.printed], "|cffff8000Fathom|r: Usage: /fathom chars.", "(the usage line again)")

-- With the game's bags picked: Fathom's bag window is never built or shown.
F, ns = setup({ before = function()
    T.world.sv.FathomDB = { global = { Bags = { enabled = false, hideGame = false } } }
    T.world.sv.FathomInventoryDB = seeded()
end })
IW, BW = ns.InvWindow, ns.Window
T.eq(ns.Which(), "game", "(the game's bags)")
T.eq(BW.Frame() ~= nil and BW.Frame():IsShown(), false, "(Fathom's bag window is not shown)")
SlashCmdList.FATHOM("chars")
T.check(IW.IsShown(), "with the game's bags: /fathom chars opens the All characters window")
T.check(IW.Frame():IsShown(), "(its frame shows)")
T.eq(BW.Frame() ~= nil and BW.Frame():IsShown(), false, "without Fathom's bag window")
T.eq(BW.Button(0, 1), nil, "and without building its item buttons")
SlashCmdList.FATHOM("chars")
T.check(not IW.IsShown(), "and closes it again")
T.eq(BW.Frame() ~= nil and BW.Frame():IsShown(), false, "(still no bag window)")

---------------------------------------------------------------------------
-- 13. WoW Forever (interface 16001): UnitName's second value is a surname,
--     not a realm, and the game has no realm name. A character is "First
--     Surname"; its realm is the server in its GUID, never the surname.
---------------------------------------------------------------------------
-- A Forever client: the mock's Forever mode, the player "Tester Surname" on
-- server 4001 (GUID "Player-4001-Tester"). (gameWorld() set a realm name;
-- the Forever client has none.)
local ME_F = "Player-4001-Tester"
local function foreverSetup(opts)
    opts = opts or {}
    local before, beforeLogin = opts.before, opts.beforeLogin
    opts.before = function()
        T.installForever()
        T.world.player.surname = "Surname"
        if before then before() end
    end
    opts.beforeLogin = beforeLogin
    local F2, ns2 = setup(opts)
    T.eq(GetRealmName(), "", "(Forever: no realm name)")
    T.eq(select(4, GetBuildInfo()), 16001, "(Forever: interface 16001)")
    return F2, ns2
end

-- 13.1 SurnameClient: Forever yes, the default client no.
F, ns = foreverSetup()
Store = ns.InvStore
T.eq(Store.SurnameClient(), true, "Forever: a surname client")
F, ns = setup()
T.eq(ns.InvStore.SurnameClient(), false, "the default client (120105): not a surname client")
-- Only a number below 20000, with no realm name, counts. The answer is kept
-- once it is readable, so each case starts a fresh world.
do
    local function client(iface, realm, normalized)
        local _, n2 = setup({ before = function()
            _G.GetBuildInfo = function() return "1", "2", "3", iface end
            _G.GetRealmName = function() return realm end
            _G.GetNormalizedRealmName = function() return normalized end
        end })
        return n2.InvStore
    end
    for _, case in ipairs({ { 19999, "", "", true }, { 19999, nil, nil, true }, { 20000, "", "", false },
        { 120105, "", "", false }, { "16001", "", "", false }, { false, "", "", false },
        { 19999, "Firemaw", "Firemaw", false }, { 19999, "", "Firemaw", false }, { 19999, "Firemaw", "", false } }) do
        local St = client(case[1], case[2], case[3])
        T.eq(St.SurnameClient(), case[4], "SurnameClient with interface " .. tostring(case[1]) .. ", realm " .. tostring(case[2])
            .. "/" .. tostring(case[3]))
    end
    local St = client(Secret.new(16001), "", "")
    T.eq(St.SurnameClient(), false, "a secret interface number: not a surname client, no error")
    -- An unreadable answer is not kept: a later readable one counts.
    local build = { Secret.new(16001) }
    local _, n3 = setup({ before = function()
        _G.GetBuildInfo = function() return "1", "2", "3", build[1] end
        _G.GetRealmName = function() return "" end
        _G.GetNormalizedRealmName = function() return "" end
    end })
    T.eq(n3.InvStore.SurnameClient(), false, "unreadable interface: false")
    build[1] = 16001
    T.eq(n3.InvStore.SurnameClient(), true, "a readable answer later: true, and kept")
    build[1] = 120105
    T.eq(n3.InvStore.SurnameClient(), true, "once readable, the answer is kept")
    -- A secret realm name reads as empty for that call (it is not taken for
    -- a realm) but the answer is not kept.
    local realmNow = Secret.new("Firemaw")
    local _, n4 = setup({ before = function()
        _G.GetBuildInfo = function() return "1", "2", "3", 16001 end
        _G.GetRealmName = function() return realmNow end
        _G.GetNormalizedRealmName = function() return "" end
    end })
    T.eq(n4.InvStore.SurnameClient(), true, "a secret realm name: read as empty")
    realmNow = "Firemaw"
    T.eq(n4.InvStore.SurnameClient(), false, "a secret answer was not kept: a later plain realm name counts")
    realmNow = ""
    T.eq(n4.InvStore.SurnameClient(), false, "and that plain answer is kept")
end

-- 13.2 The stored name and realm on Forever.
F, ns = foreverSetup()
Store, db = ns.InvStore, _G.FathomInventoryDB
T.eq(Store.CurrentGUID(), ME_F, "(Forever GUID carries the server)")
local f = db.chars[ME_F]
T.check(f ~= nil, "Forever: the character is stored")
T.eq(f and f.name, "Tester Surname", "Forever: the stored name is 'First Surname'")
T.eq(f and f.realm, nil, "Forever: no realm stored (the surname is not one)")
T.eq(f and f.realmDisplay, nil, "Forever: no readable realm stored")
T.eq(Store.PlayerName(), "Tester Surname", "PlayerName: first and surname")
local idf = Store.Identity()
T.eq(idf and idf.name, "Tester Surname", "Identity: the name")
T.eq(idf and idf.realm, nil, "Identity: no realm")
T.eq(idf and idf.realmDisplay, nil, "Identity: no readable realm")
T.eq(idf and idf.faction, "Alliance", "Identity: the faction")
T.eq(idf and idf.money, 123456, "Identity: the money")
T.eq(idf and idf.class, "PRIEST", "Identity: the class")
T.check(secretFree(db), "Forever: nothing secret stored")

-- An old entry's surname-as-realm is cleared by the next snapshot.
db.chars[ME_F].realm, db.chars[ME_F].realmDisplay = "Surname", "Surname"
Store.Snapshot()
T.eq(db.chars[ME_F].realm, nil, "a snapshot clears an old surname stored as realm")
T.eq(db.chars[ME_F].realmDisplay, nil, "and as readable realm")
T.eq(db.chars[ME_F].name, "Tester Surname", "and keeps the name")

-- The surname from UnitFullName when UnitName gives none. Only UnitFullName
-- can supply it here: GetUnitName is gone, so deleting the UnitFullName
-- branch of Store.PlayerName fails this.
F, ns = foreverSetup({ beforeLogin = function()
    local un = _G.UnitName
    _G.UnitName = function(u) return (un(u)) end -- the first value only
    _G.UnitFullName = function() return "Tester", "Surname" end
    _G.GetUnitName = nil
end })
Store, db = ns.InvStore, _G.FathomInventoryDB
T.eq(select(2, UnitName("player")), nil, "(UnitName gives no second value)")
T.eq(GetUnitName, nil, "(no GetUnitName)")
T.eq(select(2, UnitFullName("player")), "Surname", "(UnitFullName gives the surname)")
T.eq(db.chars[ME_F] and db.chars[ME_F].name, "Tester Surname", "UnitName v2 nil: the surname from UnitFullName")
T.eq(Store.PlayerName(), "Tester Surname", "UnitName v2 nil: PlayerName from UnitFullName alone")
-- A secret surname from UnitFullName and no GetUnitName: the first name.
_G.UnitFullName = function() return "Tester", Secret.new("Surname") end
T.eq(Store.PlayerName(), "Tester", "a secret UnitFullName surname, no GetUnitName: the first name")
-- ... and with UnitFullName gone too, from GetUnitName.
F, ns = foreverSetup({ beforeLogin = function()
    local un = _G.UnitName
    _G.UnitName = function(u) return (un(u)) end
    _G.UnitFullName = nil
end })
Store, db = ns.InvStore, _G.FathomInventoryDB
T.eq(UnitFullName, nil, "(no UnitFullName)")
T.eq(db.chars[ME_F] and db.chars[ME_F].name, "Tester Surname", "UnitName v2 nil, no UnitFullName: the surname from GetUnitName")
T.eq(db.chars[ME_F] and db.chars[ME_F].realm, nil, "(and no realm)")
-- GetUnitName that does not start with the first name: not used.
Store.Snapshot()
local gun = _G.GetUnitName
_G.GetUnitName = function() return "Other Surname" end
T.eq(Store.PlayerName(), "Tester", "GetUnitName not starting with 'First ': no surname, the first name")
_G.GetUnitName = function() return Secret.new("Tester Surname") end
T.eq(Store.PlayerName(), "Tester", "a secret GetUnitName: the first name")
_G.GetUnitName = gun

-- No surname at all: the first name.
F, ns = foreverSetup({ before = function() T.world.player.surname = nil end })
Store, db = ns.InvStore, _G.FathomInventoryDB
T.eq(db.chars[ME_F] and db.chars[ME_F].name, "Tester", "no surname: the first name")
T.eq(db.chars[ME_F] and db.chars[ME_F].realm, nil, "no surname: no realm either")

-- A name over 64 characters: the first name.
F, ns = foreverSetup({ before = function() T.world.player.surname = string.rep("s", 60) end })
Store, db = ns.InvStore, _G.FathomInventoryDB
T.eq(Store.PlayerName(), "Tester", "'First Surname' over 64 characters: the first name")
T.eq(db.chars[ME_F] and db.chars[ME_F].name, "Tester", "and that is what is stored")
F, ns = foreverSetup({ before = function() T.world.player.surname = string.rep("s", 57) end })
T.eq(ns.InvStore.PlayerName(), "Tester " .. string.rep("s", 57), "exactly 64 characters: kept")
-- A "|" in the surname is taken out.
F, ns = foreverSetup({ before = function() T.world.player.surname = "Sur|cffname" end })
T.eq(ns.InvStore.PlayerName(), "Tester Surcffname", "a '|' in the surname is taken out")

-- A secret UnitName: no identity, nothing stored.
F, ns = foreverSetup({ before = function() T.world.sv.FathomInventoryDB = nil end, beforeLogin = function()
    _G.UnitName = function() return Secret.new("Tester"), Secret.new("Surname") end
end })
Store, db = ns.InvStore, _G.FathomInventoryDB
T.eq(Store.PlayerName(), nil, "a secret UnitName: no name")
T.eq(Store.Identity(), nil, "a secret UnitName: no identity")
T.eq(nkeys(db.chars), 0, "a secret UnitName: nothing stored")
T.eq(Store.Snapshot(), false, "and a snapshot writes nothing")
-- Only the surname secret: the first name.
_G.UnitName = function() return "Tester", Secret.new("Surname") end
_G.UnitFullName = function() return "Tester", Secret.new("Surname") end
_G.GetUnitName = function() return Secret.new("Tester Surname") end
T.eq(Store.PlayerName(), "Tester", "only the surname secret: the first name")
T.check(secretFree(db), "nothing secret in the store")

-- 13.3 The default client: the name is UnitName's first value only; the
--      realm as before.
F, ns = setup({ beforeLogin = function()
    _G.GetUnitName = function() return "Tester Elsewhere" end -- (must be ignored)
end })
Store, db = ns.InvStore, _G.FathomInventoryDB
T.eq(Store.PlayerName(), "Tester", "default: the name is UnitName's first value")
T.eq(db.chars[ME].name, "Tester", "default: stored name")
T.eq(db.chars[ME].realm, "ArgentDawn", "default: the normalized realm")
T.eq(db.chars[ME].realmDisplay, "Argent Dawn", "default: the readable realm")
-- No realm name anywhere: UnitFullName's second value (not a surname here).
F, ns = setup({ beforeLogin = function()
    _G.GetRealmName, _G.GetNormalizedRealmName = nil, nil
end })
T.eq(_G.FathomInventoryDB.chars[ME].realm, "Realm", "default, no realm API: UnitFullName's realm")
-- Empty strings count as missing.
F, ns = setup({ beforeLogin = function()
    _G.GetRealmName = function() return "" end
    _G.GetNormalizedRealmName = function() return "" end
end })
T.eq(_G.FathomInventoryDB.chars[ME].realm, "Realm", "default, empty realm names: UnitFullName's realm")
T.eq(_G.FathomInventoryDB.chars[ME].realmDisplay, nil, "and no readable realm")

-- 13.4 An old Forever file: the player's entry was { name = "Mira",
--      realm = "Ashvale" } (the surname as realm). One login snapshot fixes
--      it; another character's entry keeps its fields, but its realm is
--      its GUID's server and the surname is no label.
local MIRA, BRIN = "Player-4001-Mira", "Player-4002-Brin"
F, ns = foreverSetup({
    before = function()
        T.world.player.name, T.world.player.surname = "Mira", "Ashvale"
        local now = time()
        T.world.sv.FathomInventoryDB = { version = 1, chars = {
            [MIRA] = { name = "Mira", realm = "Ashvale", class = "PRIEST", updated = now - 600, bags = {}, bank = { [2589] = 4 }, bankUpdated = now - 900 },
            [BRIN] = { name = "Brin", realm = "Kelso", class = "MAGE", faction = "Horde", money = 99, updated = now - 600,
                bags = { [2589] = 6 } },
        } }
    end,
})
Store, db = ns.InvStore, _G.FathomInventoryDB
T.eq(Store.CurrentGUID(), MIRA, "(the player is Mira)")
T.eq(db.chars[MIRA].name, "Mira Ashvale", "old entry: the name is now 'Mira Ashvale'")
T.eq(db.chars[MIRA].realm, nil, "old entry: the surname is no longer stored as the realm")
T.eq(db.chars[MIRA].realmDisplay, nil, "old entry: no readable realm")
T.eq(db.chars[MIRA].bank and db.chars[MIRA].bank[2589], 4, "old entry: the saved bank kept (it is the same entry, by GUID)")
T.eq(nkeys(db.chars), 2, "no second entry for the same character")
T.eq(db.chars[BRIN].name, "Brin", "another old entry: name as it was")
T.eq(db.chars[BRIN].realm, "Kelso", "another old entry: the stored fields are kept as they are")
T.eq(Store.RealmKey(BRIN, db.chars[BRIN]), "server:4002", "another old entry: grouped by the server in its GUID")
local label, named = Store.RealmLabel(BRIN, db.chars[BRIN])
T.eq(label, "Realm 4002", "another old entry: no surname label")
T.eq(named, false, "another old entry: an unnamed label")
local list13 = F.Inventory.Counts(2589)
local by13 = {}
for _, x in ipairs(list13) do by13[x.name] = x end
T.eq(by13["Mira Ashvale"] and by13["Mira Ashvale"].realm, nil, "Counts: the fixed entry has no realm")
T.eq(by13.Brin and by13.Brin.realm, nil, "Counts: another old entry has no realm either (not 'Kelso')")
T.eq(by13.Brin and by13.Brin.realmKey, "server:4002", "Counts: its realmKey")
T.eq(by13.Brin and by13.Brin.realmLabel, "Realm 4002", "Counts: its label")
T.eq(by13.Brin and by13.Brin.sameRealm, false, "Counts: another server")
T.eq(by13["Mira Ashvale"] and by13["Mira Ashvale"].sameRealm, true, "Counts: the player's own server")
T.eq(by13["Mira Ashvale"] and by13["Mira Ashvale"].realmLabel, "This realm", "Counts: 'This realm'")
T.eq(db.version, 1, "the file's version stays 1")
T.eq(db.chars[MIRA].serverType, nil, "no serverType field")

-- 13.5 RealmKey.
F, ns = foreverSetup()
Store = ns.InvStore
T.eq(Store.RealmKey("Player-4001-0000ABCD", { name = "A", realm = "Ashvale" }), "server:4001",
    "Forever: the server in the GUID, even with a stored realm")
T.eq(Store.RealmKey("Player-4001-0000ABCD", { name = "A" }), "server:4001", "Forever: no realm: the server")
T.eq(Store.RealmKey("x", { name = "A" }), "guid:x", "a GUID that is no GUID: 'guid:x'")
T.eq(Store.RealmKey("x", { name = "A", realm = "Ashvale" }), "guid:x", "Forever: and a stored surname is no key")
T.eq(Store.RealmKey("x", nil), "guid:x", "no entry: 'guid:x'")
T.eq(Store.RealmKey("Player-4001-0000ABCD", nil), "server:4001", "no entry: the server")
F, ns = setup()
Store = ns.InvStore
T.eq(Store.RealmKey("Player-9-0000ABCD", { name = "A", realm = "ArgentDawn" }), "realm:ArgentDawn",
    "default: 'realm:' and the realm")
T.eq(Store.RealmKey("Player-9-0000ABCD", { name = "A", realm = "Other" }), "realm:Other", "default: another realm, another key (same server)")
T.eq(Store.RealmKey("Player-9-0000ABCD", { name = "A" }), "server:9", "default: no realm: the server in the GUID")
T.eq(Store.RealmKey("x", { name = "A" }), "guid:x", "default: no realm, no GUID shape: 'guid:x'")
T.eq(Store.RealmKey("x", { name = "A", realm = "ArgentDawn" }), "realm:ArgentDawn", "default: the realm wins over the GUID")

-- 13.6 CurrentRealmKey and SameRealm.
F, ns = foreverSetup()
Store = ns.InvStore
T.eq(Store.CurrentRealmKey(), "server:4001", "Forever: the current key is the player's server")
T.eq(Store.SameRealm("Player-4001-Aaa", { name = "A", realm = "Other" }), true, "same server: the same realm")
T.eq(Store.SameRealm("Player-4002-Aaa", { name = "A", realm = "Surname" }), false, "another server: not the same")
T.eq(Store.SameRealm("Player-4002-Aaa", { name = "A", realm = "Surname" }), false, "(even with the same surname stored)")
do
    local addonChar = Fathom.AddonCharacter
    Fathom.AddonCharacter = function() return nil end
    T.eq(Store.CurrentRealmKey(), nil, "no current GUID: no current key")
    T.eq(Store.SameRealm("Player-4001-Aaa", { name = "A" }), nil, "no current key: SameRealm is nil")
    Fathom.AddonCharacter = addonChar
end
F, ns = setup()
Store = ns.InvStore
T.eq(Store.CurrentRealmKey(), "realm:ArgentDawn", "default: the current key is the player's realm")
T.eq(Store.SameRealm("Player-9-Aaa", { name = "A", realm = "ArgentDawn" }), true, "default: same realm")
T.eq(Store.SameRealm("Player-1-Aaa", { name = "A", realm = "Gehennas" }), false, "default: another realm on the same server id")

-- 13.7 RealmLabel.
F, ns = foreverSetup()
Store = ns.InvStore
local function lab(guid, c)
    local l, n = Store.RealmLabel(guid, c)
    return l .. "|" .. tostring(n)
end
T.eq(lab("Player-4002-A", { name = "A", realmDisplay = "Kelso" }), "Kelso|true", "Forever: a readable realm is a named label")
T.eq(lab("Player-4001-A", { name = "A", realmDisplay = "Kelso" }), "Kelso|true", "Forever: even on this server")
T.eq(lab("Player-4001-A", { name = "A", realm = "Surname" }), "This realm|false", "Forever: this server: 'This realm', not the surname")
T.eq(lab("Player-4002-A", { name = "A", realm = "Surname" }), "Realm 4002|false", "Forever: another server: 'Realm 4002', not the surname")
T.eq(lab("Player-4002-A", { name = "A" }), "Realm 4002|false", "Forever: no realm: 'Realm 4002'")
T.eq(lab("x", { name = "A", realm = "Surname" }), "Another realm|false", "Forever: no server known: 'Another realm'")
T.eq(lab("x", { name = "A" }), "Another realm|false", "Forever: no server, no realm: 'Another realm'")
T.eq(lab("Player-4001-A", { name = "A" }), "This realm|false", "Forever: this server, no realm")
for _, g in ipairs({ "Player-4001-A", "Player-4002-A", "x" }) do
    T.check(Store.RealmLabel(g, { name = "A", realm = "Surname" }) ~= "Surname", "Forever: the stored surname is never the label (" .. g .. ")")
end
F, ns = setup()
Store = ns.InvStore
T.eq(lab("Player-9-A", { name = "A", realm = "ArgentDawn", realmDisplay = "Argent Dawn" }), "Argent Dawn|true", "default: the readable realm")
T.eq(lab("Player-9-A", { name = "A", realm = "ArgentDawn" }), "ArgentDawn|true", "default: no readable realm: the realm, named")
T.eq(lab("Player-1-A", { name = "A" }), "Realm 1|false", "default: no realm: the GUID's server (the current key is a realm key, so not 'This realm')")
T.eq(lab("Player-9-A", { name = "A" }), "Realm 9|false", "default: no realm, another server id: 'Realm 9'")
T.eq(lab("x", { name = "A" }), "Another realm|false", "default: no realm, no GUID shape: 'Another realm'")

-- 13.8 FactionName.
do
    local had = { _G.FACTION_HORDE, _G.FACTION_ALLIANCE }
    _G.FACTION_HORDE, _G.FACTION_ALLIANCE = nil, nil
    T.eq(Store.FactionName("Horde"), "Horde", "FactionName: no localised global: the faction as it is")
    _G.FACTION_HORDE, _G.FACTION_ALLIANCE = "Horda", "Allianz"
    T.eq(Store.FactionName("Horde"), "Horda", "FactionName: the game's word for it")
    T.eq(Store.FactionName("Alliance"), "Allianz", "FactionName: Alliance")
    _G.FACTION_HORDE = 5
    T.eq(Store.FactionName("Horde"), "Horde", "FactionName: a global that is no string is not used")
    T.eq(Store.FactionName("Neutral"), "Neutral", "FactionName: a faction with no global")
    T.eq(Store.FactionName(nil), nil, "FactionName: nil")
    T.eq(Store.FactionName(""), nil, "FactionName: empty")
    T.eq(Store.FactionName(5), nil, "FactionName: a number")
    T.eq(Store.FactionName({}), nil, "FactionName: a table")
    _G.FACTION_HORDE, _G.FACTION_ALLIANCE = had[1], had[2]
end

-- 13.9 Counts entries on Forever and on the default client.
local function countsSeed()
    local now = time()
    return { version = 1, chars = {
        [ME_F] = { name = "Tester", realm = "Surname", updated = now, bags = {} },
        ["Player-4001-Mate"] = { name = "Mate Surname", updated = now, bags = { [2589] = 1 } },
        ["Player-4002-Away"] = { name = "Away Surname", realm = "Surname", updated = now, bags = { [2589] = 2 } },
        ["Player-4003-Named"] = { name = "Named Surname", realmDisplay = "Kelso", updated = now, bags = { [2589] = 3 } },
        ["odd"] = { name = "Odd Surname", updated = now, bags = { [2589] = 4 } },
    } }
end
F, ns = foreverSetup({ before = function() T.world.sv.FathomInventoryDB = countsSeed() end })
Store = ns.InvStore
local cl13 = {}
for _, x in ipairs((F.Inventory.Counts(2589))) do cl13[x.name] = x end
local function cnt(name, key, sameRealm, label, isNamed, realm)
    local x = cl13[name]
    T.check(x ~= nil, "Counts: " .. name .. " listed")
    if not x then return end
    T.eq(x.realmKey, key, "Counts: " .. name .. " realmKey")
    T.eq(x.sameRealm, sameRealm, "Counts: " .. name .. " sameRealm")
    T.eq(x.realmLabel, label, "Counts: " .. name .. " realmLabel")
    T.eq(x.realmNamed, isNamed, "Counts: " .. name .. " realmNamed")
    T.eq(x.realm, realm, "Counts: " .. name .. " realm (nil on Forever)")
end
cnt("Mate Surname", "server:4001", true, "This realm", false, nil)
cnt("Away Surname", "server:4002", false, "Realm 4002", false, nil)
cnt("Named Surname", "server:4003", false, "Kelso", true, nil)
cnt("Odd Surname", "guid:odd", false, "Another realm", false, nil)
T.eq(cl13["Away Surname"] and cl13["Away Surname"].realmDisplay, nil, "Counts: no readable realm where there is none")
T.eq(cl13["Named Surname"] and cl13["Named Surname"].realmDisplay, "Kelso", "Counts: the readable realm kept")
-- No current GUID: sameRealm unknown.
do
    local addonChar = Fathom.AddonCharacter
    Fathom.AddonCharacter = function() return nil end
    local l2 = Store.Counts(2589)
    T.check(#l2 > 0, "(Counts without a current GUID)")
    for _, x in ipairs(l2) do
        T.eq(x.sameRealm, nil, "no current GUID: sameRealm is nil (" .. x.name .. ")")
        T.eq(x.isCurrent, false, "no current GUID: nobody is current (" .. x.name .. ")")
        T.eq(x.realmKey ~= nil, true, "no current GUID: still a realmKey (" .. x.name .. ")")
    end
    Fathom.AddonCharacter = addonChar
end
-- The default client: the realm is there.
F, ns = setup({ before = function() T.world.sv.FathomInventoryDB = seeded() end })
local cd13 = {}
for _, x in ipairs((F.Inventory.Counts(2589))) do cd13[x.name] = x end
T.eq(cd13.Brom and cd13.Brom.realm, "Gehennas", "default Counts: the realm")
T.eq(cd13.Brom and cd13.Brom.realmKey, "realm:Gehennas", "default Counts: realmKey")
T.eq(cd13.Brom and cd13.Brom.realmLabel, "Gehennas Old", "default Counts: the readable realm as label")
T.eq(cd13.Brom and cd13.Brom.realmNamed, true, "default Counts: named")
T.eq(cd13.Brom and cd13.Brom.sameRealm, false, "default Counts: another realm")
T.eq(cd13.Tester and cd13.Tester.sameRealm, true, "default Counts: your own realm")

-- 13.10 The All characters window on Forever. Stored entries from an older
--       Fathom hold the surname as a realm; none of them may show.
local FNOW = time()
F, ns = foreverSetup({
    before = function()
        T.world.sv.FathomInventoryDB = { version = 1, chars = {
            [ME_F] = { name = "Tester Surname", faction = "Alliance", updated = FNOW, bags = {} },
            ["Player-4001-Mate"] = { name = "Aria Surname", realm = "Surname", faction = "Alliance", money = 5, updated = FNOW - 120, bags = { [2589] = 1 } },
            ["Player-4002-Aria"] = { name = "Aria Surname", realm = "Surname", faction = "Horde", money = 7, updated = FNOW - 120, bags = { [2589] = 1 } },
            ["Player-4002-Aria2"] = { name = "Aria Surname", updated = FNOW - 120, bags = {} }, -- same name, server, and no faction
            ["Player-4003-Zed"] = { name = "zed Surname", realm = "Surname", realmDisplay = "Kelso", updated = FNOW - 7200, bags = {} },
        } }
    end,
})
Store, db = ns.InvStore, _G.FathomInventoryDB
IW = ns.InvWindow
local ok13, err13 = pcall(IW.Show)
T.check(ok13, "Forever: the window opens with no realm on any entry: " .. tostring(err13))
local rows13 = IW.Rows()
local subs = {}
for _, r in ipairs(rows13) do
    subs[#subs + 1] = r.name:GetText() .. "/" .. (r.sub:IsShown() and r.sub:GetText() or "")
end
T.eq(table.concat(subs, "|"),
    "Tester Surname/This realm · now|Aria Surname/This realm · 2 min|Aria Surname/Realm 4002 · 2 min|Aria Surname/Realm 4002 · 2 min|zed Surname/Kelso · 2 h|Warband bank/",
    "Forever: current first, then name, then realm key (server 4001 before 4002), then GUID; the label under the name")
-- (The two Arias on server 4002 are told apart by GUID.)
local aria = {}
for _, r in ipairs(rows13) do if r.name:GetText() == "Aria Surname" then aria[#aria + 1] = r.key end end
T.eq(table.concat(aria, ","), "Player-4001-Mate,Player-4002-Aria,Player-4002-Aria2", "Forever: same name and server: by GUID")
-- Header: name · label · faction; no faction: just name and label.
IW.Pick("Player-4002-Aria")
local h13 = IW.Header()
T.eq(h13, "Aria Surname · Realm 4002 · Horde", "Forever: the header has the label and the faction")
IW.Pick("Player-4002-Aria2")
T.eq(IW.Header(), "Aria Surname · Realm 4002", "Forever: no faction: the header leaves it out")
IW.Pick(ME_F)
T.eq(IW.Header(), "Tester Surname · This realm · Alliance", "Forever: your own header: 'This realm'")
IW.Pick("Player-4003-Zed")
T.eq(IW.Header(), "zed Surname · Kelso", "Forever: a readable realm in the header (no faction)")
-- The Forget question.
IW.Pick("Player-4002-Aria")
T.eq(IW.AskForget(), true, "Forever: Forget asks")
local q13 = IW.Confirm().label:GetText()
T.check(q13:find("Forget Aria Surname (Realm 4002)?", 1, true), "Forever: the question names the label: " .. q13)
T.check(not q13:find("(Surname)", 1, true), "Forever: and never the stored surname as a realm: " .. q13)
IW.Confirm().cancel:Click()
IW.Pick("Player-4003-Zed")
IW.AskForget()
T.check(IW.Confirm().label:GetText():find("Forget zed Surname (Kelso)?", 1, true), "Forever: a readable realm in the question")
IW.Confirm().cancel:Click()
T.check(secretFree(db), "Forever: nothing secret in the store after the window")

-- Default client: the same window, a name with no realm stored (kept now).
F, ns = setup({ before = function()
    T.world.sv.FathomInventoryDB = { version = 1, chars = {
        ["Player-5-NoRealm"] = { name = "Nora", faction = "Horde", updated = FNOW - 60, bags = {} },
    } }
end })
IW = ns.InvWindow
local ok14, err14 = pcall(IW.Show)
T.check(ok14, "default: the window opens with an entry with no realm: " .. tostring(err14))
IW.Pick("Player-5-NoRealm")
T.eq(IW.Header(), "Nora · Realm 5 · Horde", "default: no realm stored: the label from the GUID's server")

-- 14. Hand-edited faction and a very long server id (security): a saved
--     faction is checked like the other text fields (at most 64 characters,
--     no "|"), FactionName checks its input the same way, and a server id of
--     more than 10 digits is no server (the key falls back to the GUID).
local ESC_ICON, ESC_COLOUR = "|TInterface\\Icons\\X:64|t", "|cffff0000Horde|r"
local function noEscapes(s) return type(s) == "string" and not s:find("|", 1, true) end
local BIG = "Player-" .. string.rep("9", 11) .. "-x"
local TEN = "Player-" .. string.rep("9", 10) .. "-x"
F, ns = foreverSetup({
    before = function()
        T.world.sv.FathomInventoryDB = { version = 1, chars = {
            [ME_F] = { name = "Tester Surname", faction = "Alliance", updated = FNOW, bags = {} },
            ["Player-4001-Icon"] = { name = "Icon Surname", faction = ESC_ICON, updated = FNOW - 60, bags = { [2589] = 1 } },
            ["Player-4001-Col"] = { name = "Col Surname", faction = ESC_COLOUR, updated = FNOW - 60, bags = { [2589] = 1 } },
            ["Player-4001-Max"] = { name = "Max Surname", faction = string.rep("f", 64), updated = FNOW - 60, bags = {} },
            ["Player-4001-Long"] = { name = "Long Surname", faction = string.rep("f", 65), updated = FNOW - 60, bags = {} },
            ["Player-4001-Pipe"] = { name = "Pipe Surname", faction = "||||", updated = FNOW - 60, bags = {} },
            [BIG] = { name = "Big Surname", faction = "Horde", updated = FNOW - 60, bags = { [2589] = 3 } },
            [TEN] = { name = "Ten Surname", faction = "Horde", updated = FNOW - 60, bags = { [2589] = 4 } },
        } }
    end,
})
Store, db = ns.InvStore, _G.FathomInventoryDB
IW = ns.InvWindow
-- 14.1 The stored faction has no "|".
local icon, col = db.chars["Player-4001-Icon"], db.chars["Player-4001-Col"]
T.check(icon ~= nil and noEscapes(icon.faction), "a saved faction with a texture code: no | left: " .. tostring(icon and icon.faction))
T.check(col ~= nil and noEscapes(col.faction), "a saved faction with a colour code: no | left: " .. tostring(col and col.faction))
T.eq(col and col.faction, "cffff0000Horder", "the colour code's text is kept, only the | taken out")
T.eq(db.chars["Player-4001-Pipe"] and db.chars["Player-4001-Pipe"].faction, nil, "a faction of only | : nothing left, nil")
T.check(db.chars["Player-4001-Pipe"] ~= nil, "(the character kept)")
T.eq(db.chars[ME_F].faction, "Alliance", "a good faction unchanged")
T.eq(Store.Check({ version = 1, chars = { a = { name = "A", faction = ESC_ICON, bags = {} } } }).chars.a.faction,
    "TInterface\\Icons\\X:64t", "Check: the texture code loses its |")
-- 14.2 At most 64 characters, like realmDisplay: 65 dropped, 64 kept.
T.eq(db.chars["Player-4001-Max"].faction, string.rep("f", 64), "a faction of 64 characters kept")
T.eq(db.chars["Player-4001-Long"].faction, nil, "a faction over 64 characters dropped, as realmDisplay is")
T.check(db.chars["Player-4001-Long"] ~= nil, "(the character kept)")
-- 14.3 FactionName on raw text.
T.check(noEscapes(Store.FactionName(ESC_ICON)), "FactionName: a raw texture code has no |")
T.check(noEscapes(Store.FactionName(ESC_COLOUR)), "FactionName: a raw colour code has no |")
T.eq(Store.FactionName(ESC_COLOUR), "cffff0000Horder", "FactionName: cleaned like the stored value")
T.eq(Store.FactionName("|Hitem:1|h"), "Hitem:1h", "FactionName: a link start loses its |")
T.eq(Store.FactionName("||"), nil, "FactionName: only | : nil")
T.eq(Store.FactionName(string.rep("f", 64)), string.rep("f", 64), "FactionName: 64 characters kept")
T.eq(Store.FactionName(string.rep("f", 65)), nil, "FactionName: 65 characters: nil")
T.eq(Store.FactionName(string.rep("|", 70)), nil, "FactionName: long: nil")
do
    local had = _G.FACTION_HORDE
    _G.FACTION_HORDE = nil
    T.eq(Store.FactionName("Horde"), "Horde", "FactionName: Horde without a global: Horde")
    _G.FACTION_HORDE = "Horda"
    T.eq(Store.FactionName("Horde"), "Horda", "FactionName: Horde with a global: the global")
    T.eq(Store.FactionName("Hor|de"), "Horda", "FactionName: cleaned before the global is looked up")
    _G.FACTION_HORDE = had
    T.eq(Store.FactionName(nil), nil, "FactionName: nil")
    T.eq(Store.FactionName(""), nil, "FactionName: empty")
    T.eq(Store.FactionName(7), nil, "FactionName: a number")
    T.eq(Store.FactionName({}), nil, "FactionName: a table")
    T.eq(Store.FactionName(true), nil, "FactionName: a boolean")
end
-- 14.4 The All characters window: no | from a saved faction in the header.
local function headerOf(guid)
    IW.Pick(guid)
    return (IW.Header())
end
IW.Show()
for _, g in ipairs({ "Player-4001-Icon", "Player-4001-Col", "Player-4001-Max", "Player-4001-Long", "Player-4001-Pipe" }) do
    local h = headerOf(g)
    T.check(type(h) == "string" and not h:find("|", 1, true), "window header of " .. g .. " has no | (" .. tostring(h) .. ")")
end
T.eq(headerOf("Player-4001-Col"), "Col Surname · This realm · cffff0000Horder", "window header: the cleaned faction")
T.eq(headerOf("Player-4001-Long"), "Long Surname · This realm", "window header: a too long faction leaves it out")
-- 14.5 RealmKey and RealmLabel with a long server id.
T.eq(Store.RealmKey(BIG, { name = "A" }), "guid:" .. BIG, "Forever: an 11-digit server id is no server: guid key")
T.eq(Store.RealmKey(TEN, { name = "A" }), "server:" .. string.rep("9", 10), "Forever: a 10-digit id is a server")
T.eq(Store.RealmKey("Player-9999-x", nil), "server:9999", "Forever: 4 digits unchanged")
T.eq(Store.RealmKey("Player-" .. string.rep("9", 200) .. "-x", nil), "guid:Player-" .. string.rep("9", 200) .. "-x", "a very long id: guid key")
T.eq(lab(BIG, { name = "A" }), "Another realm|false", "Forever: an 11-digit id: 'Another realm'")
T.eq(lab(TEN, { name = "A" }), "Realm " .. string.rep("9", 10) .. "|false", "Forever: a 10-digit id: 'Realm <id>'")
T.eq(lab("Player-4002-A", { name = "A" }), "Realm 4002|false", "Forever: 4 digits: 'Realm 4002'")
T.check(not (Store.RealmLabel(BIG, nil)):find("Realm 9", 1, true), "Forever: no 'Realm 999...' label for an 11-digit id")
-- The item count entries (Counts) for them.
local big14 = {}
for _, x in ipairs((F.Inventory.Counts(2589))) do big14[x.name] = x end
T.eq(big14["Big Surname"] and big14["Big Surname"].realmKey, "guid:" .. BIG, "Counts: an 11-digit id: guid realmKey")
T.eq(big14["Big Surname"] and big14["Big Surname"].realmLabel, "Another realm", "Counts: an 11-digit id: 'Another realm'")
T.eq(big14["Big Surname"] and big14["Big Surname"].realmNamed, false, "Counts: and not a named label")
T.eq(big14["Ten Surname"] and big14["Ten Surname"].realmLabel, "Realm " .. string.rep("9", 10), "Counts: a 10-digit id: 'Realm <id>'")
for name, x in pairs(big14) do
    if name ~= "Ten Surname" then
        T.check(not tostring(x.realmLabel):find("Realm 9", 1, true), "Counts: no 'Realm 999...' label (" .. name .. ")")
    end
end
-- The window's row and header for the 11-digit GUID.
IW.Show()
T.eq(headerOf(BIG), "Big Surname · Another realm · Horde", "window header: an 11-digit id: 'Another realm'")

-- 15. Review fixes.
-- 15.1 One unreadable realm does not wipe a stored one (default client).
F, ns = setup()
Store, db = ns.InvStore, _G.FathomInventoryDB
T.eq(db.chars[ME].realm ~= nil, true, "(a realm is stored)")
local realm15, display15 = db.chars[ME].realm, db.chars[ME].realmDisplay
_G.GetRealmName = function() return Secret.new("Argent Dawn") end
_G.GetNormalizedRealmName = function() return Secret.new("ArgentDawn") end
_G.UnitFullName = function() return "Tester", Secret.new("Realm") end
T.eq(Store.Identity().realm, nil, "(no realm is readable now)")
Store.Snapshot()
T.eq(db.chars[ME].realm, realm15, "an unreadable realm keeps the stored realm")
T.eq(db.chars[ME].realmDisplay, display15, "and the stored readable realm")

-- 15.2 An unreadable surname on Forever keeps a stored "First Surname".
F, ns = foreverSetup()
Store, db = ns.InvStore, _G.FathomInventoryDB
T.eq(db.chars[ME_F].name, "Tester Surname", "(the full name is stored)")
do
    local un, ufn, gun = _G.UnitName, _G.UnitFullName, _G.GetUnitName
    _G.UnitName = function() return "Tester", Secret.new("Surname") end
    _G.UnitFullName = function() return "Tester", Secret.new("Surname") end
    _G.GetUnitName = function() return Secret.new("Tester Surname") end
    local pn, hidden = Store.PlayerName()
    T.eq(pn, "Tester", "(the surname is unreadable: the first name)")
    T.eq(hidden, true, "(and PlayerName says it was unreadable)")
    Store.Snapshot()
    T.eq(db.chars[ME_F].name, "Tester Surname", "an unreadable surname keeps the stored full name")
    db.chars[ME_F].name = "Other Surname"
    Store.Snapshot()
    T.eq(db.chars[ME_F].name, "Tester", "a stored name that is not this first name + space is replaced")
    db.chars[ME_F].name = "Testerson Surname"
    Store.Snapshot()
    T.eq(db.chars[ME_F].name, "Tester", "'Testerson Surname' does not start with 'Tester '")
    -- A surname that reads as empty (not secret): the first name replaces it.
    _G.UnitName = function() return "Tester" end
    _G.UnitFullName = function() return "Tester", "" end
    _G.GetUnitName = function() return "Tester" end
    db.chars[ME_F].name = "Tester Surname"
    pn, hidden = Store.PlayerName()
    T.eq(hidden, false, "an empty surname is not 'unreadable'")
    Store.Snapshot()
    T.eq(db.chars[ME_F].name, "Tester", "a readable empty surname replaces the stored full name")
    _G.UnitName, _G.UnitFullName, _G.GetUnitName = un, ufn, gun
end

-- 15.3 and 15.4 Faction from the game and control characters in a file.
F, ns = setup({ before = function()
    _G.UnitFactionGroup = function() return "Hor|cffff0000de\nX", "x" end
end })
Store, db = ns.InvStore, _G.FathomInventoryDB
T.eq(db.chars[ME].faction, "Horcffff0000deX", "a snapshot's faction goes through the same cleaning")
T.eq(Store.Identity().faction, "Horcffff0000deX", "and so does Identity's")
do
    local out = Store.Check({ version = 1, chars = {
        ["Player-1-A"] = { name = "Bob\nTotal", realm = "Re\1al\127m\t", realmDisplay = "Real\r\nm", class = "MA\0GE",
            faction = "Hor\nde", bags = {} },
        ["Player-1-B"] = { name = "\n\t", realm = "R", bags = {} },
    } })
    local a = out.chars["Player-1-A"]
    T.eq(a and a.name, "BobTotal", "a line break in a saved name is taken out")
    T.eq(a and a.realm, "Realm", "control characters in a realm")
    T.eq(a and a.realmDisplay, "Realm", "in the readable realm")
    T.eq(a and a.class, "MAGE", "in the class")
    T.eq(a and a.faction, "Horde", "in the faction")
    T.eq(out.chars["Player-1-B"], nil, "a name that is only control characters: dropped")
end

-- 15.5 Gold is capped (the tooltip's total stays finite).
do
    local out = Store.Check({ version = 1, chars = {
        ["Player-1-A"] = { name = "A", money = 1e300, bags = {} },
        ["Player-1-B"] = { name = "B", money = 1e13, bags = {} },
        ["Player-1-C"] = { name = "C", money = 1e13 + 5, bags = {} },
        ["Player-1-D"] = { name = "D", money = math.huge, bags = {} },
        ["Player-1-E"] = { name = "E", money = 12345.9, bags = {} },
    } })
    T.eq(out.chars["Player-1-A"].money, Store.MAX_MONEY, "a huge saved amount is clamped")
    T.eq(out.chars["Player-1-B"].money, 1e13, "the cap itself is kept")
    T.eq(out.chars["Player-1-C"].money, 1e13, "just above the cap is clamped")
    T.eq(out.chars["Player-1-D"].money, nil, "infinity is dropped")
    T.eq(out.chars["Player-1-E"].money, 12345, "an ordinary amount is floored")
    local gm = _G.GetMoney
    _G.GetMoney = function() return 1e20 end
    T.eq(Store.LiveMoney(), Store.MAX_MONEY, "live gold is clamped the same way")
    _G.GetMoney = gm
end

T.done("inventory_bags")
