-- Bags: the tooltip on the gold in the bag window (Fathom_Bags/Window.lua,
-- W.goldHover and ns.GoldTooltip). What it checks:
--   - pointing at the gold shows the tooltip, owned by the gold's frame;
--     leaving hides it;
--   - one heading per realm with the realm's total, then each character
--     with their gold; the current character's realm first, the others
--     alphabetical (by the readable name); within a realm the most gold
--     first, ties by name;
--   - names in class colour when the class is known (and the class colours
--     setting is on), else the theme's text colour; the colours are the
--     theme's: title and amounts "text", headings and the total's label "muted";
--   - a last line, "Total", over all realms;
--   - the current character: GetMoney, not the saved gold; the others: the
--     saved gold; a character with no saved gold is left out (a saved 0
--     is gold), and a group of nobody with gold has no heading;
--   - the money is written with the bag window's helper (ns.MoneyText:
--     the game's coin string when it has one, else "12g 34s 56c");
--   - characters are grouped by realm key and faction (InvStore.RealmKey): a
--     heading "Realm, Faction" ("Argent Dawn, Alliance", "This realm, Horde",
--     "Realm 4002, Horde"); when every group is on the current realm, the
--     faction alone ("Alliance", "Horde"); exactly one group: no heading and
--     no indent; the current realm and faction first, then the rest of the
--     current realm, then by label;
--   - WoW Forever (interface 16001): a character's name is "First Surname",
--     the stored realm may be an old surname and is never grouped by or
--     shown; the realm is the server in the GUID. Characters with the same
--     surname on two servers are two groups;
--   - one group only; a secret GetMoney (the current character shows the
--     saved gold); the current character missing from the store (the game's
--     name, class and gold; the store untouched); the realm heading stable
--     whatever the order characters are stored in; a drag on the gold moves
--     the window; the store never written.
local T = dofile("tests/lib/wow.lua")
T.auditHeld = true

local Secret = T.Secret
local ME = "Player-1-Tester" -- the mock's GUID for the player

local function gameWorld()
    T.installGameTooltips()
    _G.MerchantFrame = T.newObject("Frame", "MerchantFrame", UIParent)
    T.gameBankFrame()
    _G.ContainerFrameCombinedBags = T.newObject("Frame", "ContainerFrameCombinedBags", UIParent)
    for i = 1, 13 do T.newObject("Frame", "ContainerFrame" .. i, UIParent) end
    for _, name in ipairs({ "OpenBackpack", "CloseBackpack", "OpenBag", "CloseBag", "OpenAllBags", "CloseAllBags",
        "ToggleAllBags", "ToggleBackpack", "ToggleBag" }) do
        _G[name] = function() end
    end
    _G.UnitFactionGroup = function(u) assert(u == "player") return T.world.faction, T.world.faction end
    _G.GetRealmName = function() return "Argent Dawn" end
    _G.GetNormalizedRealmName = function() return "ArgentDawn" end
    T.world.faction = "Alliance"
    rawset(RAID_CLASS_COLORS, "MAGE", { r = 0.25, g = 0.78, b = 0.92, colorStr = "ff3fc7eb" })
    rawset(RAID_CLASS_COLORS, "WARRIOR", { r = 0.78, g = 0.61, b = 0.43, colorStr = "ffc79c6e" })
    rawset(RAID_CLASS_COLORS, "PRIEST", { r = 0.9, g = 0.8, b = 0.7, colorStr = "ffe6ccb3" })
    rawset(RAID_CLASS_COLORS, "ROGUE", { r = 1, g = 0.96, b = 0.41, colorStr = "fffff569" })
    rawset(RAID_CLASS_COLORS, "DRUID", { r = 1, g = 0.49, b = 0.04, colorStr = "ffff7d0a" })
    rawset(RAID_CLASS_COLORS, "HUNTER", { r = 0.67, g = 0.83, b = 0.45, colorStr = "ffabd473" })
end

local function chr(name, realm, display, class, money, faction)
    return { name = name, realm = realm, realmDisplay = display, class = class, faction = faction or "Alliance", money = money,
        updated = time(), bags = {} }
end

-- Four realms. Argent Dawn is the current one (and sorts after Aerie
-- Peak); Gehennas has one character and no saved gold.
local function seeded()
    return {
        version = 1,
        chars = {
            [ME] = chr("Tester", "ArgentDawn", "Argent Dawn", "MAGE", 1), -- (the live gold is another)
            ["Player-2-Brin"] = chr("Brin", "ArgentDawn", "Argent Dawn", "WARRIOR", 5000000),
            ["Player-2-Aaa"] = chr("Aaa", "ArgentDawn", "Argent Dawn", "PRIEST", 5000000),
            ["Player-2-Zed"] = chr("Zed", "ArgentDawn", "Argent Dawn", nil, 1000),
            ["Player-2-Nil"] = chr("Nomoney", "ArgentDawn", "Argent Dawn", "ROGUE", nil),
            ["Player-3-Mira"] = chr("Mira", "AeriePeak", "Aerie Peak", "DRUID", 250000),
            ["Player-3-Ola"] = chr("Ola", "AeriePeak", "Aerie Peak", "HUNTER", 0),
            ["Player-4-Cara"] = chr("Cara", "Firemaw", nil, "PRIEST", 300000),
            ["Player-4-Rik"] = chr("Rik", "Firemaw", nil, "MAGE", 7),
            ["Player-5-Zip"] = chr("Zip", "Gehennas", "Gehennas", "ROGUE", nil),
        },
    }
end

local LIVE = 1234567 -- 123g 45s 67c

local F, ns, win, W
local function setup(sv, o)
    o = o or {}
    T.reset()
    gameWorld()
    if o.forever then
        T.installForever()
        T.world.player.surname = "Surname"
    end
    if o.faction then T.world.faction = o.faction end
    T.world.bags = { [0] = { size = 4 }, [1] = { size = 0 }, [2] = { size = 0 }, [3] = { size = 0 }, [4] = { size = 0 } }
    T.world.money = LIVE
    T.world.player.name, T.world.player.realm, T.world.player.class = "Tester", "Argent Dawn", "MAGE"
    if o.forever then T.world.player.realm = nil end
    T.world.sv.FathomInventoryDB = sv
    _G.Settings = {
        RegisterCanvasLayoutCategory = function(frame, name) return { frame = frame, name = name } end,
        RegisterAddOnCategory = function() end,
    }
    T.addon("Fathom_Bags")
    F = T.loadAddon("Fathom", { modulesOn = true })
    T.login()
    ns = T.world.addons.Fathom_Bags.ns
    W = ns.Window
    win = W.Frame()
    win:Show()
    -- What goes on the tooltip (the mock keeps only the left side's colour).
    local rec = { title = nil, lines = {} }
    local setText, addDouble = GameTooltip.SetText, GameTooltip.AddDoubleLine
    rawset(GameTooltip, "SetText", function(self, text, r, g, b, ...)
        rec.title, rec.lines = text, {}
        rec.tr, rec.tg, rec.tb = r, g, b
        return setText(self, text, r, g, b, ...)
    end)
    rawset(GameTooltip, "AddDoubleLine", function(self, left, right, lr, lg, lb, rr, rg, rb)
        rec.lines[#rec.lines + 1] = { left = left, right = right, lr = lr, lg = lg, lb = lb, rr = rr, rg = rg, rb = rb }
        return addDouble(self, left, right, lr, lg, lb, rr, rg, rb)
    end)
    return rec
end

-- The tooltip's lines as "left | right" (the left side as shown).
local function flat(rec)
    local out = {}
    for i, l in ipairs(rec.lines) do out[i] = l.left .. " | " .. l.right end
    return out
end
local function show(lines) return "\n  " .. table.concat(lines, "\n  ") end
local function eqLines(rec, want, msg)
    local got = flat(rec)
    local same = #got == #want
    for i = 1, #want do same = same and got[i] == want[i] end
    T.check(same, msg .. ": expected" .. show(want) .. "\ngot" .. show(got))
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

local function colour(l) return l.lr .. "," .. l.lg .. "," .. l.lb end
local function themeColour(token) -- the theme's colour as "r,g,b"
    local r, g, b = ns.host:Color(token)
    return r .. "," .. g .. "," .. b
end
local function amountColour(l) return l.rr .. "," .. l.rg .. "," .. l.rb end
local function classColour(class)
    local c = RAID_CLASS_COLORS[class]
    return c.r .. "," .. c.g .. "," .. c.b
end

---------------------------------------------------------------------------
-- 1. Several realms, several characters.
---------------------------------------------------------------------------
local rec = setup(seeded())
local Money = function(c) return ns.MoneyText(c) end
-- The current character's saved gold is not the live gold: set both after
-- the login's snapshot, the live one without an event.
T.eq(ns.InvStore.CurrentGUID(), ME, "(the player's GUID)")
ns.InvStore.Chars()[ME].money = 1
T.world.money = LIVE
local storeBefore = copy(_G.FathomInventoryDB)

local hover = W.goldHover
T.check(hover ~= nil, "the gold has a frame to point at")
T.check(hover and hover.mouse == true, "which takes the mouse")
T.check(hover and hover.scripts.OnEnter and hover.scripts.OnLeave, "with an OnEnter and an OnLeave")
T.eq(GameTooltip.shown, false, "no tooltip before pointing")

T.hover(hover)
T.eq(GameTooltip.shown, true, "pointing at the gold shows the tooltip")
T.eq(GameTooltip.owner, hover, "owned by the gold's frame")
T.eq(rec.title, "Gold on all characters", "its title")
T.eq(rec.tr .. "," .. rec.tg .. "," .. rec.tb, themeColour("text"), "the title in the theme's text colour")

local total = 11235567 + 250000 + 300007
eqLines(rec, {
    "Argent Dawn, Alliance | " .. Money(11235567),
    "  Aaa | " .. Money(5000000),
    "  Brin | " .. Money(5000000),
    "  Tester | " .. Money(LIVE),
    "  Zed | " .. Money(1000),
    "Aerie Peak, Alliance | " .. Money(250000),
    "  Mira | " .. Money(250000),
    "  Ola | " .. Money(0),
    "Firemaw, Alliance | " .. Money(300007),
    "  Cara | " .. Money(300000),
    "  Rik | " .. Money(7),
    "Total | " .. Money(total),
}, "groups: the current first, the others A-Z; most gold first, ties by name; the total last")
T.eq(total, 11785574, "(the total by hand)")

local text = table.concat(flat(rec), "\n")
T.check(not text:find("Nomoney", 1, true), "a character with no saved gold is left out")
T.check(not text:find("Gehennas", 1, true), "and a realm of such characters has no heading")
T.check(text:find("Ola | " .. Money(0), 1, true), "a saved 0 is gold: the character stays")
T.check(not text:find("Tester | " .. Money(1), 1, true), "the saved gold of the current character is not shown")

-- Colours: the characters' by class, the text colour when unknown; the
-- title and amounts in the theme's text colour, the headings and the
-- total's label in its muted colour.
local byName = {}
for _, l in ipairs(rec.lines) do byName[l.left:gsub("^%s+", "")] = l end
T.eq(colour(byName.Brin), classColour("WARRIOR"), "a warrior in the warrior colour")
T.eq(colour(byName.Aaa), classColour("PRIEST"), "a priest in the priest colour")
T.eq(colour(byName.Tester), classColour("MAGE"), "the current character in their class colour")
T.eq(colour(byName.Mira), classColour("DRUID"), "on another realm too")
T.check(themeColour("text") ~= themeColour("muted"), "(the theme's text and muted colours differ)")
T.eq(colour(byName.Zed), themeColour("text"), "no class: the theme's text colour")
T.eq(colour(byName["Argent Dawn, Alliance"]), themeColour("muted"), "a realm heading in the muted colour")
T.eq(colour(byName["Aerie Peak, Alliance"]), themeColour("muted"), "every heading")
T.eq(colour(byName.Total), themeColour("muted"), "the total's label muted")
T.eq(amountColour(byName.Brin), themeColour("text"), "the amounts in the text colour")
T.eq(amountColour(byName["Argent Dawn, Alliance"]), themeColour("text"), "a realm's amount too")
T.eq(amountColour(byName.Total), themeColour("text"), "and the total's")
T.check(byName["Argent Dawn, Alliance"].left == "Argent Dawn, Alliance" and byName.Brin.left == "  Brin", "characters indented under their realm")

-- The gold shown is the live one, and follows it.
T.world.money = 999
T.hover(hover)
T.check(table.concat(flat(rec), "\n"):find("Tester | " .. Money(999), 1, true), "the live gold again on the next look")
T.eq(rec.lines[1].right, Money(11235567 - LIVE + 999), "and in the realm's total")
T.eq(rec.lines[#rec.lines].right, Money(total - LIVE + 999), "and in the grand total")

-- Leaving.
hover.scripts.OnLeave(hover)
T.eq(GameTooltip.shown, false, "leaving hides the tooltip")

-- Never writes.
T.check(same(_G.FathomInventoryDB, storeBefore), "the tooltip never writes the store")
T.eq(ns.InvStore.Chars()[ME].money, 1, "(the current character's saved gold untouched)")

---------------------------------------------------------------------------
-- 2. The money is written with the bag window's helper.
---------------------------------------------------------------------------
T.world.money = LIVE
T.hover(hover)
T.eq(rec.lines[#rec.lines].right, ns.Money(total), "no coin string: the plain money helper's 'g s c'")
T.check(rec.lines[#rec.lines].right:find("g", 1, true) and rec.lines[#rec.lines].right:find("s", 1, true), "(as gold, silver, copper)")
_G.GetCoinTextureString = function(c) return "COIN<" .. c .. ">" end
T.hover(hover)
T.eq(rec.lines[#rec.lines].right, "COIN<" .. total .. ">", "with the game's coin string: that, for the total")
T.check(table.concat(flat(rec), "\n"):find("Tester | COIN<" .. LIVE .. ">", 1, true), "and for a character")
T.check(table.concat(flat(rec), "\n"):find("Argent Dawn, Alliance | COIN<11235567>", 1, true), "and for a realm")
_G.GetCoinTextureString = nil
hover.scripts.OnLeave(hover)

---------------------------------------------------------------------------
-- 3. A secret GetMoney: the current character shows the saved gold; no
--    error, and nothing secret on the tooltip.
---------------------------------------------------------------------------
local getMoney = _G.GetMoney
_G.GetMoney = function() return Secret.new(5) end
T.check(Secret.is(_G.GetMoney()), "(the mock's GetMoney is secret)")
local ok, err = pcall(hover.scripts.OnEnter, hover)
T.check(ok, "a secret GetMoney doesn't error: " .. tostring(err))
local STORED = 1 -- the current character's saved gold (set above)
eqLines(rec, {
    "Argent Dawn, Alliance | " .. Money(11235567 - LIVE + STORED),
    "  Aaa | " .. Money(5000000),
    "  Brin | " .. Money(5000000),
    "  Zed | " .. Money(1000),
    "  Tester | " .. Money(STORED),
    "Aerie Peak, Alliance | " .. Money(250000),
    "  Mira | " .. Money(250000),
    "  Ola | " .. Money(0),
    "Firemaw, Alliance | " .. Money(300007),
    "  Cara | " .. Money(300000),
    "  Rik | " .. Money(7),
    "Total | " .. Money(total - LIVE + STORED),
}, "a secret GetMoney: your line and the totals use the saved gold")
T.check(table.concat(flat(rec), "\n"):find("  Tester | " .. Money(STORED), 1, true), "your line, exactly, with the saved gold")
for _, l in ipairs(rec.lines) do
    T.check(not Secret.is(l.left) and not Secret.is(l.right), "nothing secret on the tooltip")
    for _, v in ipairs({ l.lr, l.lg, l.lb, l.rr, l.rg, l.rb }) do T.check(not Secret.is(v), "nor in a colour") end
end
T.check(not Secret.is(rec.title), "nor in the title")
T.check(same(_G.FathomInventoryDB, storeBefore), "and the store still untouched")
_G.GetMoney = getMoney
hover.scripts.OnLeave(hover)

---------------------------------------------------------------------------
-- 4. One group only: no heading and no indent.
---------------------------------------------------------------------------
rec = setup({
    version = 1,
    chars = {
        [ME] = chr("Tester", "ArgentDawn", "Argent Dawn", "MAGE", 1),
        ["Player-2-Brin"] = chr("Brin", "ArgentDawn", "Argent Dawn", "WARRIOR", 50),
    },
})
ns.InvStore.Chars()[ME].money = 1
local one = copy(_G.FathomInventoryDB)
T.hover(W.goldHover)
eqLines(rec, {
    "Tester | " .. ns.MoneyText(LIVE),
    "Brin | " .. ns.MoneyText(50),
    "Total | " .. ns.MoneyText(LIVE + 50),
}, "one group: no heading, no indent: the characters, the total")
T.check(same(_G.FathomInventoryDB, one), "one group: the store untouched")

-- Only the current character: the live gold, whatever the store has.
rec = setup({ version = 1, chars = { [ME] = chr("Tester", "ArgentDawn", "Argent Dawn", "MAGE", 1) } })
ns.InvStore.Chars()[ME].money = 1
T.hover(W.goldHover)
eqLines(rec, {
    "Tester | " .. ns.MoneyText(LIVE),
    "Total | " .. ns.MoneyText(LIVE),
}, "only the current character: no heading")

-- A new account: nothing saved but the current character (the first
-- snapshot has them).
rec = setup(nil)
T.hover(W.goldHover)
eqLines(rec, {
    "Tester | " .. ns.MoneyText(LIVE),
    "Total | " .. ns.MoneyText(LIVE),
}, "a fresh store")

---------------------------------------------------------------------------
-- 5. The current character missing from the store: the game's name, class
--    and gold; their realm first; counted in the totals; store untouched.
---------------------------------------------------------------------------
local function others()
    return {
        ["Player-2-Brin"] = chr("Brin", "ArgentDawn", "Argent Dawn", "WARRIOR", 50),
        ["Player-3-Mira"] = chr("Mira", "AeriePeak", "Aerie Peak", "DRUID", 250000),
        ["Player-4-Cara"] = chr("Cara", "Firemaw", "Firemaw", "PRIEST", 300000),
    }
end
-- The realm of someone else sorts first in the alphabet, so "your realm
-- first" is not luck: Aerie Peak < Argent Dawn.
local function wantMissing(live)
    return {
        "Argent Dawn, Alliance | " .. ns.MoneyText(live + 50),
        "  Tester | " .. ns.MoneyText(live),
        "  Brin | " .. ns.MoneyText(50),
        "Aerie Peak, Alliance | " .. ns.MoneyText(250000),
        "  Mira | " .. ns.MoneyText(250000),
        "Firemaw, Alliance | " .. ns.MoneyText(300000),
        "  Cara | " .. ns.MoneyText(300000),
        "Total | " .. ns.MoneyText(live + 50 + 250000 + 300000),
    }
end

-- (a) The store has the others only (your entry gone after the login).
rec = setup({ version = 1, chars = others() })
ns.InvStore.Chars()[ME] = nil
T.check(ns.InvStore.Chars()[ME] == nil, "(your entry is not in the store)")
local missing = copy(_G.FathomInventoryDB)
T.hover(W.goldHover)
eqLines(rec, wantMissing(LIVE), "you missing from the store: your line with the live gold, your realm first, in the totals")
local me = rec.lines[2]
T.eq(colour(me), classColour("MAGE"), "and in your class colour")
T.check(same(_G.FathomInventoryDB, missing), "the store unchanged afterwards")
T.check(ns.InvStore.Chars()[ME] == nil, "(and still without you)")
W.goldHover.scripts.OnLeave(W.goldHover)

-- (b) A store file from a newer Fathom: read, never written.
local raw = { version = 99, chars = others() }
rec = setup(raw)
T.check(ns.InvStore.IsNewer(), "(the file is newer)")
local newerBefore = copy(_G.FathomInventoryDB)
T.hover(W.goldHover)
eqLines(rec, wantMissing(LIVE), "a newer store file: the same")
T.check(same(_G.FathomInventoryDB, newerBefore), "the newer file unchanged afterwards")
T.eq(_G.FathomInventoryDB.version, 99, "(still version 99)")
T.check(_G.FathomInventoryDB.chars[ME] == nil, "(no entry written for you)")
W.goldHover.scripts.OnLeave(W.goldHover)

-- (c) With a secret GetMoney there is no gold to show for you: no line, no
-- error, nothing secret.
rec = setup({ version = 1, chars = others() })
ns.InvStore.Chars()[ME] = nil
missing = copy(_G.FathomInventoryDB)
_G.GetMoney = function() return Secret.new(5) end
ok, err = pcall(W.goldHover.scripts.OnEnter, W.goldHover)
T.check(ok, "missing from the store and a secret GetMoney: no error: " .. tostring(err))
T.check(not table.concat(flat(rec), "\n"):find("Tester", 1, true), "no line for you (no gold to show)")
T.eq(rec.lines[#rec.lines].right, ns.MoneyText(50 + 250000 + 300000), "the others' total")
for _, l in ipairs(rec.lines) do
    T.check(not Secret.is(l.left) and not Secret.is(l.right), "nothing secret")
end
T.check(same(_G.FathomInventoryDB, missing), "store unchanged")
_G.GetMoney = getMoney
W.goldHover.scripts.OnLeave(W.goldHover)

-- (d) A secret identity (UnitName / UnitClass of "player" hidden by the
-- game): no error, nothing secret on the tooltip, the store untouched.
local function noSecrets(label)
    for _, l in ipairs(rec.lines) do
        T.check(not Secret.is(l.left) and not Secret.is(l.right), label .. ": nothing secret in a line")
        for _, v in ipairs({ l.lr, l.lg, l.lb, l.rr, l.rg, l.rb }) do
            T.check(not Secret.is(v), label .. ": nor in a colour")
        end
    end
    T.check(not Secret.is(rec.title), label .. ": nor in the title")
    for _, v in ipairs({ rec.tr, rec.tg, rec.tb }) do T.check(not Secret.is(v), label .. ": nor in the title's colour") end
end
local unitName, unitClass

-- Your entry missing and a secret name: no line for you, the others and the
-- total as they are.
rec = setup({ version = 1, chars = others() })
ns.InvStore.Chars()[ME] = nil
missing = copy(_G.FathomInventoryDB)
unitName = _G.UnitName
_G.UnitName = function() return Secret.new("Tester"), Secret.new("Argent Dawn") end
T.check(Secret.is((_G.UnitName("player"))), "(UnitName is secret)")
ok, err = pcall(W.goldHover.scripts.OnEnter, W.goldHover)
T.check(ok, "missing from the store and a secret UnitName: no error: " .. tostring(err))
T.check(not table.concat(flat(rec), "\n"):find("Tester", 1, true), "a secret name: no line for you")
eqLines(rec, {
    "Aerie Peak, Alliance | " .. ns.MoneyText(250000),
    "  Mira | " .. ns.MoneyText(250000),
    "Argent Dawn, Alliance | " .. ns.MoneyText(50),
    "  Brin | " .. ns.MoneyText(50),
    "Firemaw, Alliance | " .. ns.MoneyText(300000),
    "  Cara | " .. ns.MoneyText(300000),
    "Total | " .. ns.MoneyText(50 + 250000 + 300000),
}, "a secret name: the others' lines and the total unchanged")
noSecrets("a secret name")
T.check(same(_G.FathomInventoryDB, missing), "a secret name: the store unchanged (deep compare)")
T.check(ns.InvStore.Chars()[ME] == nil, "(and still without you)")
_G.UnitName = unitName
W.goldHover.scripts.OnLeave(W.goldHover)

-- Your entry missing and a secret class: your line stays, in the text colour.
rec = setup({ version = 1, chars = others() })
ns.InvStore.Chars()[ME] = nil
missing = copy(_G.FathomInventoryDB)
unitClass = _G.UnitClass
_G.UnitClass = function() return Secret.new("Mage"), Secret.new("MAGE"), 1 end
T.check(Secret.is((select(2, _G.UnitClass("player")))), "(UnitClass is secret)")
ok, err = pcall(W.goldHover.scripts.OnEnter, W.goldHover)
T.check(ok, "missing from the store and a secret UnitClass: no error: " .. tostring(err))
eqLines(rec, wantMissing(LIVE), "a secret class: your line is still shown, with the live gold")
me = rec.lines[2]
T.eq(me.left, "  Tester", "(your line)")
T.eq(colour(me), themeColour("text"), "a secret class: your name in the text colour")
T.check(colour(me) ~= classColour("MAGE"), "(not the mage colour)")
noSecrets("a secret class")
T.check(same(_G.FathomInventoryDB, missing), "a secret class: the store unchanged")
_G.UnitClass = unitClass
W.goldHover.scripts.OnLeave(W.goldHover)

-- Your entry in the store and a secret name: your stored line still shows,
-- with the live gold; the hover writes nothing.
rec = setup({ version = 1, chars = others() })
T.check(ns.InvStore.Chars()[ME] ~= nil, "(your entry is in the store)")
ns.InvStore.Chars()[ME].money = 1
local inStore = copy(_G.FathomInventoryDB)
unitName = _G.UnitName
_G.UnitName = function() return Secret.new("Tester"), Secret.new("Argent Dawn") end
ok, err = pcall(W.goldHover.scripts.OnEnter, W.goldHover)
T.check(ok, "in the store and a secret UnitName: no error: " .. tostring(err))
eqLines(rec, wantMissing(LIVE), "in the store, a secret name: your stored line shows, with the live gold")
for _, l in ipairs(rec.lines) do
    if l.left == "  Tester" then T.eq(colour(l), classColour("MAGE"), "in your stored class colour") end
end
noSecrets("in the store, a secret name")
T.check(same(_G.FathomInventoryDB, inStore), "in the store, a secret name: the store unchanged by the hover")
_G.UnitName = unitName
W.goldHover.scripts.OnLeave(W.goldHover)

---------------------------------------------------------------------------
-- 6. A drag that starts on the gold moves the window.
---------------------------------------------------------------------------
rec = setup(seeded())
hover = W.goldHover
local db = ns.host:GetDB()
db.point = nil
T.check(hover.scripts.OnDragStart and hover.scripts.OnDragStop, "the gold has drag scripts")
T.check(win.moving ~= true, "(the window is not moving)")
T.scriptCall(hover:GetScript("OnDragStart"), hover)
T.eq(win.moving, true, "a drag on the gold starts moving the window")
win:ClearAllPoints()
win:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 123, -45)
T.scriptCall(hover:GetScript("OnDragStop"), hover)
T.eq(win.moving, false, "letting go stops it")
T.check(type(db.point) == "table" and db.point[1] == "TOPLEFT" and db.point[3] == 123 and db.point[4] == -45,
    "and saves where the window is, as a drag elsewhere on it does")
-- The same as the window's own scripts.
local viaWindow = copy(db.point)
db.point = nil
T.scriptCall(win:GetScript("OnDragStart"), win)
T.scriptCall(win:GetScript("OnDragStop"), win)
T.check(same(db.point, viaWindow), "(the saved point is what the window's own drag saves)")

---------------------------------------------------------------------------
-- 7. The class colours setting off: names in the text colour.
---------------------------------------------------------------------------
rec = setup(seeded())
F.Themes.Copy("raidsage", "Plain")
F.Themes.SetValue("Plain", "useClassColours", false)
F.Themes.Set("Plain")
T.hover(W.goldHover)
T.check(#rec.lines > 3, "(the tooltip is there)")
for _, l in ipairs(rec.lines) do
    if l.left:sub(1, 2) == "  " then
        T.eq(colour(l), themeColour("text"), "class colours off: " .. l.left:gsub("^%s+", "") .. " in the text colour")
    end
end
F.Themes.Set("raidsage")
T.hover(W.goldHover)
for _, l in ipairs(rec.lines) do
    if l.left == "  Brin" then T.eq(colour(l), classColour("WARRIOR"), "class colours on again: the class colour") end
end

---------------------------------------------------------------------------
-- 8. The realm heading is the readable name, whatever order the characters
--    are stored in.
---------------------------------------------------------------------------
-- Four characters on two realms; some have realmDisplay, some do not. The
-- readable names sort the other way round to the keys: "Zeta Realm" key
-- AAKey, "Alpha Realm" key ZZKey. Inserted in several orders.
local function mixed(order)
    local all = {
        { "Player-9-Aa", chr("Aa", "AAKey", nil, "MAGE", 100) },
        { "Player-9-Bb", chr("Bb", "AAKey", "Zeta Realm", "MAGE", 200) },
        { "Player-9-Cc", chr("Cc", "ZZKey", "Alpha Realm", "MAGE", 300) },
        { "Player-9-Dd", chr("Dd", "ZZKey", nil, "MAGE", 400) },
    }
    local chars = {}
    for _, i in ipairs(order) do chars[all[i][1]] = all[i][2] end
    return { version = 1, chars = chars }
end
local orders = { { 1, 2, 3, 4 }, { 4, 3, 2, 1 }, { 2, 1, 4, 3 }, { 3, 1, 4, 2 }, { 1, 3, 2, 4 }, { 4, 2, 3, 1 } }
for n, order in ipairs(orders) do
    rec = setup(mixed(order))
    ns.InvStore.Chars()[ME] = nil -- (you are on another realm, shown first)
    T.hover(W.goldHover)
    local heads = {}
    for _, l in ipairs(rec.lines) do if l.left:sub(1, 1) ~= " " then heads[#heads + 1] = l.left end end
    T.eq(table.concat(heads, ","), "Argent Dawn, Alliance,Alpha Realm, Alliance,Zeta Realm, Alliance,Total",
        "order " .. n .. ": readable headings, A-Z by them, after your realm")
    local text = table.concat(flat(rec), "\n")
    T.check(not text:find("AAKey", 1, true) and not text:find("ZZKey", 1, true), "order " .. n .. ": no realm key as a heading")
    T.eq(rec.lines[3].left, "Alpha Realm, Alliance", "order " .. n .. ": the Alpha heading")
    T.eq(rec.lines[3].right, ns.MoneyText(700), "order " .. n .. ": with its total")
end

---------------------------------------------------------------------------
-- 9. WoW Forever (interface 16001). A character is "First Surname"; the
--    realm is the server in the GUID. Entries saved by an older Fathom hold
--    the surname as their realm ("Surname" here): it is never a group or a
--    label.
---------------------------------------------------------------------------
local MEF = "Player-4001-Tester"
-- A saved Forever character: stale = the old surname stored as the realm.
local function fchr(name, faction, money, class, stale, display)
    return { name = name .. " Surname", realm = stale and "Surname" or nil, realmDisplay = display, class = class,
        faction = faction, money = money, updated = time(), bags = {} }
end
local function forever(chars, faction)
    local r = setup({ version = 1, chars = chars }, { forever = true, faction = faction })
    T.eq(GetRealmName(), "", "(Forever: no realm name)")
    T.eq(ns.InvStore.SurnameClient(), true, "(Forever: a surname client)")
    return r
end
-- Hover, check the store was not written, no secrets anywhere.
local function look(label, want)
    local before = copy(_G.FathomInventoryDB)
    T.hover(W.goldHover)
    eqLines(rec, want, label)
    T.check(same(_G.FathomInventoryDB, before), label .. ": the store is deep-equal before and after the hover")
    for _, l in ipairs(rec.lines) do
        T.check(not Secret.is(l.left) and not Secret.is(l.right), label .. ": nothing secret in a line")
        for _, v in ipairs({ l.lr, l.lg, l.lb, l.rr, l.rg, l.rb }) do T.check(not Secret.is(v), label .. ": nor in a colour") end
    end
    T.check(not Secret.is(rec.title), label .. ": nor in the title")
    local text9 = table.concat(flat(rec), "\n")
    -- The stored surname is a name part, never a heading or a label.
    for _, l in ipairs(rec.lines) do
        if l.left:sub(1, 1) ~= " " and l.left ~= "Total" and not (l.left:find("^[%u%l]+ Surname$")) then
            T.check(l.left ~= "Surname" and not l.left:find("^Surname,"), label .. ": heading '" .. l.left .. "' is not the surname")
        end
    end
    W.goldHover.scripts.OnLeave(W.goldHover)
    return text9
end
local M = function(c) return ns.MoneyText(c) end

-- (a) Three characters with the SAME surname on servers 4001 and 4002: two
-- groups, not one "Surname" realm.
rec = forever({
    ["Player-4001-Brin"] = fchr("Brin", "Alliance", 50, "WARRIOR", true),
    ["Player-4002-Cara"] = fchr("Cara", "Alliance", 300000, "PRIEST", true),
})
T.check(_G.FathomInventoryDB.chars[MEF] ~= nil, "(the login stored you)")
T.eq(_G.FathomInventoryDB.chars[MEF].name, "Tester Surname", "(as 'First Surname')")
T.eq(_G.FathomInventoryDB.chars[MEF].realm, nil, "(with no realm)")
look("same surname, two servers", {
    "This realm, Alliance | " .. M(LIVE + 50),
    "  Tester Surname | " .. M(LIVE),
    "  Brin Surname | " .. M(50),
    "Realm 4002, Alliance | " .. M(300000),
    "  Cara Surname | " .. M(300000),
    "Total | " .. M(LIVE + 50 + 300000),
})
-- Colours: class colours; headings muted.
T.hover(W.goldHover)
do
    local by = {}
    for _, l in ipairs(rec.lines) do by[l.left:gsub("^%s+", "")] = l end
    T.eq(colour(by["Cara Surname"]), classColour("PRIEST"), "Forever: a priest in the priest colour")
    T.eq(colour(by["Tester Surname"]), classColour("MAGE"), "Forever: you in your class colour")
    T.eq(colour(by["Realm 4002, Alliance"]), themeColour("muted"), "Forever: a heading muted")
    T.eq(colour(by.Total), themeColour("muted"), "Forever: the total's label muted")
    T.eq(amountColour(by["Realm 4002, Alliance"]), themeColour("text"), "Forever: a heading's amount in the text colour")
end
W.goldHover.scripts.OnLeave(W.goldHover)
-- Not in the stored order: the same lines.
for _, order in ipairs({ { "Player-4002-Cara", "Player-4001-Brin" }, { "Player-4001-Brin", "Player-4002-Cara" } }) do
    local all = { ["Player-4001-Brin"] = fchr("Brin", "Alliance", 50, "WARRIOR", true),
        ["Player-4002-Cara"] = fchr("Cara", "Alliance", 300000, "PRIEST", true) }
    local chars = {}
    for _, g in ipairs(order) do chars[g] = all[g] end
    rec = forever(chars)
    look("same surname, stored in another order", {
        "This realm, Alliance | " .. M(LIVE + 50),
        "  Tester Surname | " .. M(LIVE),
        "  Brin Surname | " .. M(50),
        "Realm 4002, Alliance | " .. M(300000),
        "  Cara Surname | " .. M(300000),
        "Total | " .. M(LIVE + 50 + 300000),
    })
end

-- (b) Two factions on one server only: the faction alone is the heading, the
-- current character's group first.
rec = forever({
    ["Player-4001-Brin"] = fchr("Brin", "Horde", 50, "WARRIOR", true),
    ["Player-4001-Dax"] = fchr("Dax", "Horde", 100, nil),
})
look("two factions, one server (you: Alliance)", {
    "Alliance | " .. M(LIVE),
    "  Tester Surname | " .. M(LIVE),
    "Horde | " .. M(150),
    "  Dax Surname | " .. M(100),
    "  Brin Surname | " .. M(50),
    "Total | " .. M(LIVE + 150),
})
-- You are Horde: your group first, not A-Z.
rec = forever({
    ["Player-4001-Brin"] = fchr("Brin", "Alliance", 50, "WARRIOR", true),
}, "Horde")
look("two factions, one server (you: Horde)", {
    "Horde | " .. M(LIVE),
    "  Tester Surname | " .. M(LIVE),
    "Alliance | " .. M(50),
    "  Brin Surname | " .. M(50),
    "Total | " .. M(LIVE + 50),
})

-- (c) Another realm present: "Label, Faction" headings. You are Horde on
-- server 4001. Order: your group, the rest of your server, then by label
-- (a readable name sorts with the others), server and faction.
local function big()
    return {
        ["Player-4001-Brin"] = fchr("Brin", "Alliance", 50, "WARRIOR", true),
        ["Player-4002-Cara"] = fchr("Cara", "Horde", 300000, "PRIEST", true),
        ["Player-4002-Dax"] = fchr("Dax", "Alliance", 70, "ROGUE"),
        ["Player-4003-Eve"] = fchr("Eve", "Horde", 9, "DRUID", true, "Kelso"),
        ["Player-4003-Fay"] = fchr("Fay", "Horde", 2000, "HUNTER"),
    }
end
local bigWant = {
    "This realm, Horde | " .. M(LIVE),
    "  Tester Surname | " .. M(LIVE),
    "This realm, Alliance | " .. M(50),
    "  Brin Surname | " .. M(50),
    "Kelso, Horde | " .. M(2009),
    "  Fay Surname | " .. M(2000),
    "  Eve Surname | " .. M(9),
    "Realm 4002, Alliance | " .. M(70),
    "  Dax Surname | " .. M(70),
    "Realm 4002, Horde | " .. M(300000),
    "  Cara Surname | " .. M(300000),
    "Total | " .. M(LIVE + 50 + 300000 + 70 + 2009),
}
rec = forever(big(), "Horde")
look("several servers and both factions", bigWant)
-- The same whatever order the characters were stored in.
do
    local ids = {}
    for guid in pairs(big()) do ids[#ids + 1] = guid end
    table.sort(ids)
    for n = 1, 4 do
        local all, chars = big(), {}
        for i = 0, #ids - 1 do
            local guid = ids[((i * (n + 1)) % #ids) + 1] -- a different walk each time
            chars[guid] = all[guid]
        end
        for guid, c in pairs(all) do chars[guid] = chars[guid] or c end
        rec = forever(chars, "Horde")
        look("several servers, stored order " .. n, bigWant)
    end
end
-- Same server and faction, one with a readable realm and one without: the
-- named label is the heading whatever the order.
do
    local order = { { "Player-4003-Eve", "Player-4003-Fay" }, { "Player-4003-Fay", "Player-4003-Eve" } }
    for n, o in ipairs(order) do
        local all, chars = big(), {} -- (Brin is left out)
        for _, g in ipairs(o) do chars[g] = all[g] end
        rec = forever(chars, "Horde")
        local t9 = look("named and unnamed on one server, order " .. n, {
            "This realm, Horde | " .. M(LIVE),
            "  Tester Surname | " .. M(LIVE),
            "Kelso, Horde | " .. M(2009),
            "  Fay Surname | " .. M(2000),
            "  Eve Surname | " .. M(9),
            "Total | " .. M(LIVE + 2009),
        })
        T.check(not t9:find("Realm 4003", 1, true), "the named label wins over 'Realm 4003'")
    end
end
-- A character whose GUID shows no server: "Another realm".
rec = forever({ ["odd"] = fchr("Odd", "Alliance", 10, nil, true) })
look("a GUID with no server", {
    "This realm, Alliance | " .. M(LIVE),
    "  Tester Surname | " .. M(LIVE),
    "Another realm, Alliance | " .. M(10),
    "  Odd Surname | " .. M(10),
    "Total | " .. M(LIVE + 10),
})
-- No faction saved: the label alone.
rec = forever({ ["Player-4002-Gil"] = fchr("Gil", nil, 10, nil, true) })
look("a character with no faction", {
    "This realm, Alliance | " .. M(LIVE),
    "  Tester Surname | " .. M(LIVE),
    "Realm 4002 | " .. M(10),
    "  Gil Surname | " .. M(10),
    "Total | " .. M(LIVE + 10),
})

-- (d) One group: no heading and no indent, the total last.
rec = forever({ ["Player-4001-Brin"] = fchr("Brin", "Alliance", 50, "WARRIOR", true) })
look("one group on Forever", {
    "Tester Surname | " .. M(LIVE),
    "Brin Surname | " .. M(50),
    "Total | " .. M(LIVE + 50),
})
T.eq(rec.lines[#rec.lines].left, "Total", "(Total is last)")
rec = forever({})
look("only you on Forever", {
    "Tester Surname | " .. M(LIVE),
    "Total | " .. M(LIVE),
})

-- (e) You are not in the store: grouped by RealmKey(you, Identity()), live
-- gold, the store untouched.
rec = forever({
    ["Player-4001-Brin"] = fchr("Brin", "Alliance", 50, "WARRIOR", true),
    ["Player-4002-Cara"] = fchr("Cara", "Alliance", 300000, "PRIEST", true),
})
ns.InvStore.Chars()[MEF] = nil
T.eq(ns.InvStore.Identity().realm, nil, "(your identity has no realm)")
look("you missing from the store, Forever", {
    "This realm, Alliance | " .. M(LIVE + 50),
    "  Tester Surname | " .. M(LIVE),
    "  Brin Surname | " .. M(50),
    "Realm 4002, Alliance | " .. M(300000),
    "  Cara Surname | " .. M(300000),
    "Total | " .. M(LIVE + 50 + 300000),
})
T.check(ns.InvStore.Chars()[MEF] == nil, "(and still not stored)")
rec = forever({ ["Player-4001-Brin"] = fchr("Brin", "Alliance", 50, "WARRIOR", true) })
ns.InvStore.Chars()[MEF] = nil
look("you missing, one group", {
    "Tester Surname | " .. M(LIVE),
    "Brin Surname | " .. M(50),
    "Total | " .. M(LIVE + 50),
})
-- A newer store file, Forever: read, never written.
rec = setup({ version = 99, chars = { ["Player-4002-Cara"] = fchr("Cara", "Alliance", 300000, "PRIEST", true) } }, { forever = true })
T.check(ns.InvStore.IsNewer(), "(the file is newer)")
look("a newer file, Forever", {
    "This realm, Alliance | " .. M(LIVE),
    "  Tester Surname | " .. M(LIVE),
    "Realm 4002, Alliance | " .. M(300000),
    "  Cara Surname | " .. M(300000),
    "Total | " .. M(LIVE + 300000),
})
T.eq(_G.FathomInventoryDB.version, 99, "(still version 99)")

-- (f) Secret values on Forever: GetMoney, and the name of the player.
rec = forever({
    ["Player-4001-Brin"] = fchr("Brin", "Alliance", 50, "WARRIOR", true),
    ["Player-4002-Cara"] = fchr("Cara", "Alliance", 300000, "PRIEST", true),
})
ns.InvStore.Chars()[MEF].money = 1
getMoney = _G.GetMoney
_G.GetMoney = function() return Secret.new(5) end
look("a secret GetMoney, Forever", {
    "This realm, Alliance | " .. M(51),
    "  Brin Surname | " .. M(50),
    "  Tester Surname | " .. M(1),
    "Realm 4002, Alliance | " .. M(300000),
    "  Cara Surname | " .. M(300000),
    "Total | " .. M(300051),
})
_G.GetMoney = getMoney
rec = forever({ ["Player-4002-Cara"] = fchr("Cara", "Alliance", 300000, "PRIEST", true) })
ns.InvStore.Chars()[MEF] = nil
unitName = _G.UnitName
_G.UnitName = function() return Secret.new("Tester"), Secret.new("Surname") end
local before9 = copy(_G.FathomInventoryDB)
ok, err = pcall(W.goldHover.scripts.OnEnter, W.goldHover)
T.check(ok, "Forever, missing and a secret UnitName: no error: " .. tostring(err))
-- (no current character is readable: no line for you, and no group is "yours")
T.check(not table.concat(flat(rec), "\n"):find("Tester", 1, true), "a secret name: no line for you")
T.eq(rec.lines[#rec.lines].right, M(300000), "a secret name: the others' total")
noSecrets("Forever, a secret name")
T.check(same(_G.FathomInventoryDB, before9), "Forever, a secret name: the store unchanged")
_G.UnitName = unitName
W.goldHover.scripts.OnLeave(W.goldHover)

-- (g) The default client: the heading is the realm and the faction; when
-- every group is on your realm, the faction alone.
rec = setup({ version = 1, chars = {
    ["Player-2-Brin"] = chr("Brin", "ArgentDawn", "Argent Dawn", "WARRIOR", 50, "Horde"),
    ["Player-2-Mira"] = chr("Mira", "AeriePeak", "Aerie Peak", "DRUID", 250000, "Alliance"),
} })
look("default client, two realms (your realm's other faction before another realm)", {
    "Argent Dawn, Alliance | " .. M(LIVE),
    "  Tester | " .. M(LIVE),
    "Argent Dawn, Horde | " .. M(50),
    "  Brin | " .. M(50),
    "Aerie Peak, Alliance | " .. M(250000),
    "  Mira | " .. M(250000),
    "Total | " .. M(LIVE + 250050),
})
rec = setup({ version = 1, chars = {
    ["Player-2-Brin"] = chr("Brin", "ArgentDawn", "Argent Dawn", "WARRIOR", 50, "Horde"),
} })
look("default client, one realm, two factions", {
    "Alliance | " .. M(LIVE),
    "  Tester | " .. M(LIVE),
    "Horde | " .. M(50),
    "  Brin | " .. M(50),
    "Total | " .. M(LIVE + 50),
})
-- Two realms on one server id (default client): two groups, as before.
rec = setup({ version = 1, chars = {
    ["Player-1-Bb"] = chr("Bb", "OtherRealm", "Other Realm", "MAGE", 200),
    ["Player-1-Cc"] = chr("Cc", "ThirdRealm", "Third Realm", "MAGE", 300),
} })
look("default client, realms on one server id", {
    "Argent Dawn, Alliance | " .. M(LIVE),
    "  Tester | " .. M(LIVE),
    "Other Realm, Alliance | " .. M(200),
    "  Bb | " .. M(200),
    "Third Realm, Alliance | " .. M(300),
    "  Cc | " .. M(300),
    "Total | " .. M(LIVE + 500),
})

-- 10. Order independence, proved for real. Insertion order may not change the
--     order pairs() walks in (LuaJIT, and the store copies its tables), so
--     while the tooltip is built, pairs walks every table's keys in a given
--     order: sorted forward, then sorted backwards. The lines must be the same.
local function withPairs(dir, fn)
    local real, walked = _G.pairs, {}
    _G.pairs = function(t)
        if type(t) ~= "table" then return real(t) end
        local keys = {}
        for k in real(t) do keys[#keys + 1] = k end
        table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
        if dir == "reversed" then
            for i = 1, math.floor(#keys / 2) do keys[i], keys[#keys + 1 - i] = keys[#keys + 1 - i], keys[i] end
        end
        if #keys > 1 then walked[#walked + 1] = tostring(keys[1]) end
        local i = 0
        return function()
            i = i + 1
            local k = keys[i]
            if k ~= nil then return k, t[k] end
        end, t, nil
    end
    local ok10, err10 = pcall(fn)
    _G.pairs = real -- (also when fn raised)
    if not ok10 then error(err10, 0) end
    return table.concat(walked, ",")
end
-- The tooltip under both walks: the same lines, and the walks differed.
local function bothWays(label, want)
    local walks = {}
    for _, dir in ipairs({ "forward", "reversed" }) do
        walks[dir] = withPairs(dir, function() T.hover(W.goldHover) end)
        eqLines(rec, want, label .. ", pairs " .. dir)
        W.goldHover.scripts.OnLeave(W.goldHover)
    end
    T.check(walks.forward ~= "" and walks.forward ~= walks.reversed,
        label .. ": the two walks really visited the keys in another order (" .. walks.forward .. " / " .. walks.reversed .. ")")
    T.check(_G.pairs == pairs and select("#", pairs({})) == 3, label .. ": pairs restored")
end
-- pairs comes back when the function raises.
do
    local real = _G.pairs
    local okE = pcall(withPairs, "forward", function() error("boom") end)
    T.check(not okE and _G.pairs == real, "withPairs restores pairs after an error")
end

-- (a) The label of a group: readable realmDisplay (3) over the bare realm (2)
-- over a stand-in (1), then the smaller text (lower case first, then raw), in
-- every walk. Default client; your realm first, then A-Z by label.
local function ranks()
    return { version = 1, chars = {
        ["Player-2-Bb"] = chr("Bb", "OtherKey", "Other Realm", "MAGE", 200),
        ["Player-2-Aa"] = chr("Aa", "OtherKey", nil, "MAGE", 100),
        ["Player-3-Cc"] = chr("Cc", "TwoKey", "Zed Realm", "MAGE", 300),
        ["Player-3-Dd"] = chr("Dd", "TwoKey", "Alpha Realm", "MAGE", 400),
        ["Player-3-Ee"] = chr("Ee", "TwoKey", "alpha realm", "MAGE", 500),
    } }
end
rec = setup(ranks())
bothWays("label ranks", {
    "Argent Dawn, Alliance | " .. M(LIVE),
    "  Tester | " .. M(LIVE),
    "Alpha Realm, Alliance | " .. M(1200),
    "  Ee | " .. M(500),
    "  Dd | " .. M(400),
    "  Cc | " .. M(300),
    "Other Realm, Alliance | " .. M(300),
    "  Bb | " .. M(200),
    "  Aa | " .. M(100),
    "Total | " .. M(LIVE + 1500),
})
-- (The bare realm alone is the label when nobody has a readable one.)
rec = setup({ version = 1, chars = { ["Player-2-Aa"] = chr("Aa", "OtherKey", nil, "MAGE", 100), ["Player-2-Ab"] = chr("Ab", "OtherKey", nil, "MAGE", 50) } })
bothWays("a bare realm label", {
    "Argent Dawn, Alliance | " .. M(LIVE),
    "  Tester | " .. M(LIVE),
    "OtherKey, Alliance | " .. M(150),
    "  Aa | " .. M(100),
    "  Ab | " .. M(50),
    "Total | " .. M(LIVE + 150),
})
-- Section 8's four characters, you on another realm.
rec = setup(mixed({ 1, 2, 3, 4 }))
ns.InvStore.Chars()[ME] = nil
bothWays("readable headings", {
    "Argent Dawn, Alliance | " .. M(LIVE),
    "  Tester | " .. M(LIVE),
    "Alpha Realm, Alliance | " .. M(700),
    "  Dd | " .. M(400),
    "  Cc | " .. M(300),
    "Zeta Realm, Alliance | " .. M(300),
    "  Bb | " .. M(200),
    "  Aa | " .. M(100),
    "Total | " .. M(LIVE + 1000),
})
-- The Forever list of section 9 (c), in both walks.
rec = forever(big(), "Horde")
bothWays("several servers, both factions", bigWant)

-- (b) The same label, different keys: then by key, before the faction. Two
-- GUIDs that show no server are both "Another realm"; the key is guid:<guid>,
-- and "aaa" (Horde) comes before "bbb" (Alliance) though Alliance sorts first.
local function twoOdd()
    return { version = 1, chars = {
        ["bbb"] = chr("Bob", nil, nil, "MAGE", 20, "Alliance"),
        ["aaa"] = chr("Abe", nil, nil, "MAGE", 10, "Horde"),
    } }
end
rec = setup(twoOdd())
bothWays("same label, two keys (default client)", {
    "Argent Dawn, Alliance | " .. M(LIVE),
    "  Tester | " .. M(LIVE),
    "Another realm, Horde | " .. M(10),
    "  Abe | " .. M(10),
    "Another realm, Alliance | " .. M(20),
    "  Bob | " .. M(20),
    "Total | " .. M(LIVE + 30),
})
rec = forever({
    ["bbb"] = fchr("Bob", "Alliance", 20, nil, true),
    ["aaa"] = fchr("Abe", "Horde", 10, nil, true),
})
bothWays("same label, two keys (Forever)", {
    "This realm, Alliance | " .. M(LIVE),
    "  Tester Surname | " .. M(LIVE),
    "Another realm, Horde | " .. M(10),
    "  Abe Surname | " .. M(10),
    "Another realm, Alliance | " .. M(20),
    "  Bob Surname | " .. M(20),
    "Total | " .. M(LIVE + 30),
})

-- 11. Your own faction: your stored entry has no faction, the game says Horde.
--     Your group is keyed by the game's faction like the first-group key is,
--     so it is first, with the others of that faction, and its heading is the
--     faction. A newer store file: never rewritten, so the entry stays as it
--     is.
local function noFaction(extra)
    local chars = { [MEF] = fchr("Tester", nil, 5, "MAGE") }
    for guid, c in pairs(extra) do chars[guid] = c end
    return { version = 99, chars = chars }
end
rec = setup(noFaction({
    ["Player-4001-Brin"] = fchr("Brin", "Horde", 50, "WARRIOR", true),
    ["Player-4001-Dax"] = fchr("Dax", "Alliance", 100, "ROGUE"),
}), { forever = true, faction = "Horde" })
T.check(ns.InvStore.IsNewer(), "(the file is newer: not rewritten)")
T.eq(ns.InvStore.Chars()[MEF].faction, nil, "(your stored entry has no faction)")
T.eq(ns.InvStore.Identity().faction, "Horde", "(the game says Horde)")
look("no stored faction, every group on your realm", {
    "Horde | " .. M(LIVE + 50),
    "  Tester Surname | " .. M(LIVE),
    "  Brin Surname | " .. M(50),
    "Alliance | " .. M(100),
    "  Dax Surname | " .. M(100),
    "Total | " .. M(LIVE + 150),
})
rec = setup(noFaction({
    ["Player-4001-Brin"] = fchr("Brin", "Horde", 50, "WARRIOR", true),
    ["Player-4002-Cara"] = fchr("Cara", "Alliance", 300000, "PRIEST", true),
    ["Player-4001-Dax"] = fchr("Dax", "Alliance", 100, "ROGUE"),
}), { forever = true, faction = "Horde" })
bothWays("no stored faction, another realm present", {
    "This realm, Horde | " .. M(LIVE + 50),
    "  Tester Surname | " .. M(LIVE),
    "  Brin Surname | " .. M(50),
    "This realm, Alliance | " .. M(100),
    "  Dax Surname | " .. M(100),
    "Realm 4002, Alliance | " .. M(300000),
    "  Cara Surname | " .. M(300000),
    "Total | " .. M(LIVE + 300150),
})
T.eq(_G.FathomInventoryDB.version, 99, "(still version 99)")
T.eq(ns.InvStore.Chars()[MEF].faction, nil, "(and your entry is still without a faction)")

-- 12. Security: a hand-edited faction and a very long server id. The
--     faction is checked on load (at most 64 characters, no "|"), so no
--     escape code reaches a heading; a server id of more than 10 digits is
--     no server, so no "Realm 999..." label either.
local function escFree(s) return type(s) == "string" and not s:find("|", 1, true) end
local function noCodes(rec, label)
    T.check(escFree(rec.title) or rec.title == nil, label .. ": no | in the title")
    for _, l in ipairs(rec.lines) do
        T.check(escFree(l.left) and escFree(l.right), label .. ": no | in '" .. tostring(l.left) .. "'")
    end
end
local BIGG = "Player-" .. string.rep("9", 11) .. "-Big"
local TENG = "Player-" .. string.rep("9", 10) .. "-Ten"

-- (a) A texture code and a colour code as faction.
rec = forever({
    ["Player-4001-Icon"] = fchr("Icon", "|TInterface\\Icons\\X:64|t", 50, "WARRIOR"),
    ["Player-4001-Col"] = fchr("Col", "|cffff0000Horde|r", 100, "ROGUE"),
    ["Player-4001-Link"] = fchr("Link", "|Hitem:6948|h[Stone]|h", 7, "ROGUE"),
})
T.hover(W.goldHover)
noCodes(rec, "escape codes as faction")
local heads12 = {}
for _, l in ipairs(rec.lines) do
    if l.left:sub(1, 1) ~= " " and l.left ~= "Total" then heads12[#heads12 + 1] = l.left end
end
T.check(#heads12 == 4, "(four groups: yours and three odd factions): " .. table.concat(heads12, "; "))
T.check(table.concat(heads12, "\n"):find("cffff0000Horder", 1, true) ~= nil, "the colour code's text stays, without its |")
for _, h in ipairs(heads12) do
    T.check(not h:find("|T", 1, true) and not h:find("|c", 1, true) and not h:find("|H", 1, true), "heading '" .. h .. "' has no |T, |c or |H")
end
W.goldHover.scripts.OnLeave(W.goldHover)
-- The store holds the cleaned text.
for _, g in ipairs({ "Player-4001-Icon", "Player-4001-Col", "Player-4001-Link" }) do
    T.check(escFree(_G.FathomInventoryDB.chars[g].faction), "the stored faction of " .. g .. " has no |")
end
-- The same, from a newer file (read, never written).
rec = setup({ version = 99, chars = {
    [MEF] = fchr("Tester", "Alliance", 5, "MAGE"),
    ["Player-4001-Col"] = fchr("Col", "|cffff0000Horde|r", 100, "ROGUE"),
} }, { forever = true })
T.check(ns.InvStore.IsNewer(), "(the file is newer)")
T.hover(W.goldHover)
noCodes(rec, "escape codes as faction, newer file")
W.goldHover.scripts.OnLeave(W.goldHover)

-- (b) A faction of 65 characters is dropped: the group has the label alone.
rec = forever({
    ["Player-4001-Long"] = fchr("Long", string.rep("f", 65), 50, "WARRIOR"),
    ["Player-4001-Max"] = fchr("Max", string.rep("f", 64), 100, "ROGUE"),
})
T.eq(_G.FathomInventoryDB.chars["Player-4001-Long"].faction, nil, "a faction of 65 characters is dropped")
look("a too long faction", {
    "Alliance | " .. M(LIVE),
    "  Tester Surname | " .. M(LIVE),
    "This realm | " .. M(50),
    "  Long Surname | " .. M(50),
    string.rep("f", 64) .. " | " .. M(100),
    "  Max Surname | " .. M(100),
    "Total | " .. M(LIVE + 150),
})

-- (c) A server id of 11 digits: 'Another realm'; of 10 digits: 'Realm <id>'.
rec = forever({
    [BIGG] = fchr("Big", "Alliance", 50, "WARRIOR"),
    [TENG] = fchr("Ten", "Alliance", 100, "ROGUE"),
    ["Player-4002-Cara"] = fchr("Cara", "Alliance", 300000, "PRIEST"),
})
local text12 = look("long server ids", {
    "This realm, Alliance | " .. M(LIVE),
    "  Tester Surname | " .. M(LIVE),
    "Another realm, Alliance | " .. M(50),
    "  Big Surname | " .. M(50),
    "Realm 4002, Alliance | " .. M(300000),
    "  Cara Surname | " .. M(300000),
    "Realm " .. string.rep("9", 10) .. ", Alliance | " .. M(100),
    "  Ten Surname | " .. M(100),
    "Total | " .. M(LIVE + 300150),
})
T.check(not text12:find("Realm " .. string.rep("9", 11), 1, true) and not text12:find("Realm 99999999999", 1, true), "no 'Realm 999...' of 11 digits")
T.eq(ns.InvStore.RealmKey(BIGG, nil), "guid:" .. BIGG, "(the key is the GUID)")

-- (h) No GUID for the player (UnitGUID gives nil) and you are not in the
-- store: your live gold and your name are still on the tooltip and in the
-- total (in your own group), on Forever and on the default client.
rec = forever({ ["Player-4001-Brin"] = fchr("Brin", "Alliance", 50, "WARRIOR", true) })
ns.InvStore.Chars()[MEF] = nil
F.AddonCharacter = function() return nil end
T.eq(ns.InvStore.CurrentGUID(), nil, "(no GUID for the player)")
look("no player GUID, Forever", {
    "This realm, Alliance | " .. M(LIVE),
    "  Tester Surname | " .. M(LIVE),
    "Realm 4001, Alliance | " .. M(50),
    "  Brin Surname | " .. M(50),
    "Total | " .. M(LIVE + 50),
})
rec = setup({ version = 1, chars = {
    ["Player-2-Brin"] = chr("Brin", "ArgentDawn", "Argent Dawn", "WARRIOR", 50),
    ["Player-3-Mira"] = chr("Mira", "AeriePeak", "Aerie Peak", "DRUID", 250000),
} })
ns.InvStore.Chars()[ME] = nil
F.AddonCharacter = function() return nil end
T.eq(ns.InvStore.CurrentGUID(), nil, "(no GUID for the player, default client)")
look("no player GUID, default client", {
    "Argent Dawn, Alliance | " .. M(LIVE + 50),
    "  Tester | " .. M(LIVE),
    "  Brin | " .. M(50),
    "Aerie Peak, Alliance | " .. M(250000),
    "  Mira | " .. M(250000),
    "Total | " .. M(LIVE + 50 + 250000),
})

-- (i) No player GUID, but you are in the store (an earlier login): that entry
-- is you, with live gold, once. Two entries with your name: not guessed, the
-- stored entries only.
rec = forever({
    [MEF] = fchr("Tester", "Alliance", 1, "MAGE"),
    ["Player-4001-Brin"] = fchr("Brin", "Alliance", 50, "WARRIOR"),
})
F.AddonCharacter = function() return nil end
ns.InvStore.Chars()[MEF].name = "Tester Surname"
look("no player GUID, stored, Forever", {
    "Tester Surname | " .. M(LIVE),
    "Brin Surname | " .. M(50),
    "Total | " .. M(LIVE + 50),
})
rec = forever({
    [MEF] = fchr("Tester", "Alliance", 1, "MAGE"),
    ["Player-4002-Tester"] = fchr("Tester", "Alliance", 7, "MAGE"),
})
F.AddonCharacter = function() return nil end
look("no player GUID, two stored with your name, Forever", {
    "Realm 4001, Alliance | " .. M(LIVE), -- (the login snapshot stored the live gold)
    "  Tester Surname | " .. M(LIVE),
    "Realm 4002, Alliance | " .. M(7),
    "  Tester Surname | " .. M(7),
    "Total | " .. M(LIVE + 7),
})
-- No player GUID and a secret surname: the stored "Tester Surname" is you,
-- once, not a second "Tester" line with the live gold again.
rec = forever({
    [MEF] = fchr("Tester", "Alliance", 1, "MAGE"),
    ["Player-4001-Brin"] = fchr("Brin", "Alliance", 50, "WARRIOR"),
})
F.AddonCharacter = function() return nil end
ns.InvStore.Chars()[MEF].name = "Tester Surname"
_G.UnitName = function() return "Tester", Secret.new("Surname") end
_G.UnitFullName = function() return "Tester", Secret.new("Surname") end
_G.GetUnitName = function() return Secret.new("Tester Surname") end
T.eq(ns.InvStore.Identity().name, "Tester", "(a secret surname: the first name only)")
look("no player GUID, secret surname, stored, Forever", {
    "Tester Surname | " .. M(LIVE),
    "Brin Surname | " .. M(50),
    "Total | " .. M(LIVE + 50),
})
rec = setup({ version = 1, chars = {
    [ME] = chr("Tester", "ArgentDawn", "Argent Dawn", "MAGE", 1),
    ["Player-2-Brin"] = chr("Brin", "ArgentDawn", "Argent Dawn", "WARRIOR", 50),
    ["Player-3-Tester"] = chr("Tester", "AeriePeak", "Aerie Peak", "MAGE", 9),
} })
F.AddonCharacter = function() return nil end
look("no player GUID, stored, default client (same name on another realm)", {
    "Argent Dawn, Alliance | " .. M(LIVE + 50),
    "  Tester | " .. M(LIVE),
    "  Brin | " .. M(50),
    "Aerie Peak, Alliance | " .. M(9),
    "  Tester | " .. M(9),
    "Total | " .. M(LIVE + 50 + 9),
})

T.done("gold_tooltip")
