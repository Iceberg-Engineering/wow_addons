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
--     is gold), and a realm of nobody with gold has no heading;
--   - the money is written with the bag window's helper (ns.MoneyText:
--     the game's coin string when it has one, else "12g 34s 56c");
--   - one realm only; a secret GetMoney (the current character shows the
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

local function chr(name, realm, display, class, money)
    return { name = name, realm = realm, realmDisplay = display, class = class, faction = "Alliance", money = money,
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
local function setup(sv)
    T.reset()
    gameWorld()
    T.world.bags = { [0] = { size = 4 }, [1] = { size = 0 }, [2] = { size = 0 }, [3] = { size = 0 }, [4] = { size = 0 } }
    T.world.money = LIVE
    T.world.player.name, T.world.player.realm, T.world.player.class = "Tester", "Argent Dawn", "MAGE"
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
    "Argent Dawn | " .. Money(11235567),
    "  Aaa | " .. Money(5000000),
    "  Brin | " .. Money(5000000),
    "  Tester | " .. Money(LIVE),
    "  Zed | " .. Money(1000),
    "Aerie Peak | " .. Money(250000),
    "  Mira | " .. Money(250000),
    "  Ola | " .. Money(0),
    "Firemaw | " .. Money(300007),
    "  Cara | " .. Money(300000),
    "  Rik | " .. Money(7),
    "Total | " .. Money(total),
}, "realms: the current first, the others A-Z; most gold first, ties by name; the total last")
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
T.eq(colour(byName["Argent Dawn"]), themeColour("muted"), "a realm heading in the muted colour")
T.eq(colour(byName["Aerie Peak"]), themeColour("muted"), "every heading")
T.eq(colour(byName.Total), themeColour("muted"), "the total's label muted")
T.eq(amountColour(byName.Brin), themeColour("text"), "the amounts in the text colour")
T.eq(amountColour(byName["Argent Dawn"]), themeColour("text"), "a realm's amount too")
T.eq(amountColour(byName.Total), themeColour("text"), "and the total's")
T.check(byName["Argent Dawn"].left == "Argent Dawn" and byName.Brin.left == "  Brin", "characters indented under their realm")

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
T.check(table.concat(flat(rec), "\n"):find("Argent Dawn | COIN<11235567>", 1, true), "and for a realm")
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
    "Argent Dawn | " .. Money(11235567 - LIVE + STORED),
    "  Aaa | " .. Money(5000000),
    "  Brin | " .. Money(5000000),
    "  Zed | " .. Money(1000),
    "  Tester | " .. Money(STORED),
    "Aerie Peak | " .. Money(250000),
    "  Mira | " .. Money(250000),
    "  Ola | " .. Money(0),
    "Firemaw | " .. Money(300007),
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
-- 4. One realm only.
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
    "Argent Dawn | " .. ns.MoneyText(LIVE + 50),
    "  Tester | " .. ns.MoneyText(LIVE),
    "  Brin | " .. ns.MoneyText(50),
    "Total | " .. ns.MoneyText(LIVE + 50),
}, "one realm: its heading, its characters, the total")
T.check(same(_G.FathomInventoryDB, one), "one realm: the store untouched")

-- Only the current character: the live gold, whatever the store has.
rec = setup({ version = 1, chars = { [ME] = chr("Tester", "ArgentDawn", "Argent Dawn", "MAGE", 1) } })
ns.InvStore.Chars()[ME].money = 1
T.hover(W.goldHover)
eqLines(rec, {
    "Argent Dawn | " .. ns.MoneyText(LIVE),
    "  Tester | " .. ns.MoneyText(LIVE),
    "Total | " .. ns.MoneyText(LIVE),
}, "only the current character")

-- A new account: nothing saved but the current character (the first
-- snapshot has them).
rec = setup(nil)
T.hover(W.goldHover)
eqLines(rec, {
    "Argent Dawn | " .. ns.MoneyText(LIVE),
    "  Tester | " .. ns.MoneyText(LIVE),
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
        "Argent Dawn | " .. ns.MoneyText(live + 50),
        "  Tester | " .. ns.MoneyText(live),
        "  Brin | " .. ns.MoneyText(50),
        "Aerie Peak | " .. ns.MoneyText(250000),
        "  Mira | " .. ns.MoneyText(250000),
        "Firemaw | " .. ns.MoneyText(300000),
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
    "Aerie Peak | " .. ns.MoneyText(250000),
    "  Mira | " .. ns.MoneyText(250000),
    "Argent Dawn | " .. ns.MoneyText(50),
    "  Brin | " .. ns.MoneyText(50),
    "Firemaw | " .. ns.MoneyText(300000),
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
    T.eq(table.concat(heads, ","), "Argent Dawn,Alpha Realm,Zeta Realm,Total",
        "order " .. n .. ": readable headings, A-Z by them, after your realm")
    local text = table.concat(flat(rec), "\n")
    T.check(not text:find("AAKey", 1, true) and not text:find("ZZKey", 1, true), "order " .. n .. ": no realm key as a heading")
    T.eq(rec.lines[3].left, "Alpha Realm", "order " .. n .. ": the Alpha heading")
    T.eq(rec.lines[3].right, ns.MoneyText(700), "order " .. n .. ": with its total")
end

T.done("gold_tooltip")
