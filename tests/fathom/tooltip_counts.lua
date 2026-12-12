-- Item counts on all characters in item tooltips (Fathom_Tooltip). The
-- counts come from Fathom.Inventory (core); this suite sets a fake source
-- there, never Fathom_Bags. What it checks:
--   - no source (Bags off) and a source that errors: no lines, no error;
--   - the right side: "12", "bank 40", "12 · bank 40"; the left side: the
--     name in class colour (text colour with the theme's class colours
--     off), "-Realm" in dim for another realm; the warband line's muted
--     label; every line an AddDoubleLine;
--   - order: the current character, then by total, then by name; the
--     warband bank last; "Total" (muted) only with two lines or more;
--   - at most 8 character lines, then "+N more characters" in dim with
--     their sum;
--   - the setting itemCounts: on by default, off gives no lines, on the
--     Tooltips page, tab "Items and spells"; the game's tooltip picked:
--     the lines still show;
--   - Bagnon, Baganator, Syndicator or ElvUI loaded: no lines, and the
--     toggle greyed with "<addon> already shows these counts.";
--   - a secret item ID: no lines and the source not asked, in and out of
--     combat;
--   - the cache: keyed by item and Fathom.Inventory.Generation();
--   - the module never reads FathomInventoryDB itself.
local T = dofile("tests/lib/wow.lua")
local Secret = T.Secret

local DOT = " · " -- between the bags and the bank count (U+00B7)

local F, ns, tip, host
local realmCalls = 0
local calls -- AddDoubleLine and AddLine calls on the main tooltip since the last show()

-- A fresh world with the tooltip module loaded; overlap: an addon name
-- loaded before Fathom.
local function boot(overlap)
    T.reset()
    _G.Settings = {
        RegisterCanvasLayoutCategory = function(frame, name) return { frame = frame, name = name } end,
        RegisterAddOnCategory = function() end,
    }
    tip = T.installGameTooltips()
    -- The game's tooltip lines have a font (GameTooltipText); the mock's
    -- have none until given one.
    for _ = 1, 20 do tip:gameLine("x") end
    for i = 1, 20 do
        _G["GameTooltipTextLeft" .. i]:SetFont(STANDARD_TEXT_FONT, 12, "")
        _G["GameTooltipTextRight" .. i]:SetFont(STANDARD_TEXT_FONT, 12, "")
    end
    tip:ClearLines()
    rawset(RAID_CLASS_COLORS, "MAGE", { r = 0.25, g = 0.78, b = 0.92, colorStr = "ff3fc7eb" })
    rawset(RAID_CLASS_COLORS, "WARRIOR", { r = 0.78, g = 0.61, b = 0.43, colorStr = "ffc79c6e" })
    rawset(RAID_CLASS_COLORS, "PRIEST", { r = 1, g = 1, b = 1, colorStr = "ffffffff" })
    rawset(RAID_CLASS_COLORS, "ROGUE", { r = 1, g = 0.96, b = 0.41, colorStr = "fffff569" })
    rawset(RAID_CLASS_COLORS, "DRUID", { r = 1, g = 0.49, b = 0.04, colorStr = "ffff7d0a" })
    rawset(RAID_CLASS_COLORS, "HUNTER", { r = 0.67, g = 0.83, b = 0.45, colorStr = "ffabd473" })
    T.world.player.name, T.world.player.realm, T.world.player.class = "Linus", "Realm", "MAGE"
    -- On Forever GetNormalizedRealmName gives "" and UnitName's second
    -- value is a surname; the module must never ask. A spy records calls.
    realmCalls = 0
    _G.GetNormalizedRealmName = function() realmCalls = realmCalls + 1 return "" end
    if overlap then
        T.world.addons[overlap] = {}
        T.world.loaded[overlap] = true
    end
    T.addon("Fathom_Options")
    T.addon("Fathom_Tooltip")
    F = T.loadAddon("Fathom", { modulesOn = true })
    T.login()
    T.eq(F.Modules.state.Tooltip.status, "loaded", "module loaded" .. (overlap and (" with " .. overlap) or ""))
    ns = T.world.addons.Fathom_Tooltip.ns
    host = ns.host
    -- Record what goes on the main tooltip (the mock keeps only the left
    -- side's colour).
    local addDouble, addLine = tip.AddDoubleLine, tip.AddLine
    rawset(tip, "AddDoubleLine", function(self, left, right, lr, lg, lb, rr, rg, rb)
        calls[#calls + 1] = { kind = "double", left = left, right = right, lr = lr, lg = lg, lb = lb, rr = rr, rg = rg, rb = rb }
        return addDouble(self, left, right, lr, lg, lb, rr, rg, rb)
    end)
    rawset(tip, "AddLine", function(self, text, r, g, b)
        calls[#calls + 1] = { kind = "single", left = text, lr = r, lg = g, lb = b }
        return addLine(self, text, r, g, b)
    end)
    calls = {}
end

-- The fake source: lists[itemID] = { characters }, warband[itemID] = n.
-- Counts gives a new list each time, as the contract says.
local src
local function setSource()
    src = { lists = {}, warband = {}, gen = 1, asked = 0, fail = false }
    F.Inventory.SetSource({
        Counts = function(id)
            src.asked = src.asked + 1
            src.lastID = id
            if src.fail then error("source broke") end
            local out = {}
            for i, c in ipairs(src.lists[id] or {}) do
                out[i] = { name = c.name, realm = c.realm, realmDisplay = c.realmDisplay, realmKey = c.realmKey, sameRealm = c.sameRealm,
                    realmLabel = c.realmLabel, realmNamed = c.realmNamed, class = c.class, bags = c.bags or 0, bank = c.bank or 0,
                    isCurrent = c.isCurrent == true }
            end
            return out, src.warband[id]
        end,
        Generation = function() return src.gen end,
    })
end

-- An entry on another realm with a real name (the source says so).
local function named(c, label)
    c.sameRealm, c.realmNamed, c.realmLabel = false, true, label or c.realm
    c.realmKey = c.realmKey or ("realm:" .. c.realmLabel)
    return c
end
-- An entry on the current realm.
local function here(c) c.sameRealm = true return c end

local function strip(s)
    return (tostring(s or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))
end
local function hexOf(r, g, b)
    local function c(v) return math.floor(math.max(0, math.min(1, v or 1)) * 255 + 0.5) end
    return ("%02x%02x%02x"):format(c(r), c(g), c(b))
end
local function themeHex(token) return hexOf(host:Color(token)) end
local function classHex(class) local c = RAID_CLASS_COLORS[class] return hexOf(c.r, c.g, c.b) end
-- The colour a piece of text starts in: its own "|cff" code, else the
-- colour passed with it.
local function startHex(text, r, g, b)
    local code = tostring(text or ""):match("^|c%x%x(%x%x%x%x%x%x)")
    if code then return code:lower() end
    if r == nil then return nil end
    return hexOf(r, g, b)
end
local function leftHex(c) return startHex(c.left, c.lr, c.lg, c.lb) end
local function rightHex(c) return startHex(c.right, c.rr, c.rg, c.rb) end

-- Hover itemID on the main tooltip; the count lines Fathom added.
local function show(itemID, opts)
    calls = {}
    T.tipItem(itemID, tip, opts)
    local out = {}
    for _, c in ipairs(calls) do
        c.name = strip(c.left)
        c.count = strip(c.right)
        out[#out + 1] = c
    end
    return out
end
local function names(lines)
    local out = {}
    for i, l in ipairs(lines) do out[i] = l.name end
    return table.concat(out, ", ")
end
local function find(lines, name)
    for _, l in ipairs(lines) do if l.name == name then return l end end
    return nil
end
-- Items the counts go on: none of them gear, so no item level line.
local ITEM = 6948

---------------------------------------------------------------------------
-- No source (Fathom_Bags off): nothing to show
---------------------------------------------------------------------------
boot()
T.eq(ns.DEFAULTS.itemCounts, true, "on by default")
T.eq(host:GetDB().itemCounts, true, "and on in a new profile")
T.eq(#show(ITEM), 0, "no source: no lines")
T.eq(tip:NumLines(), 1, "only the game's own line")

---------------------------------------------------------------------------
-- The lines
---------------------------------------------------------------------------
setSource()
src.lists[ITEM] = { { name = "Linus", realm = "Realm", class = "MAGE", bags = 12, bank = 40, isCurrent = true } }
local lines = show(ITEM)
T.eq(src.lastID, ITEM, "the source is asked for the hovered item")
T.eq(#lines, 1, "one character, no warband: one line, no total")
T.eq(lines[1].kind, "double", "an AddDoubleLine")
T.eq(lines[1].name, "Linus", "the current character's name, no realm")
T.eq(lines[1].count, "12" .. DOT .. "bank 40", "bags and bank: '12 · bank 40'")
T.eq(leftHex(lines[1]), classHex("MAGE"), "the name in its class colour")
T.eq(rightHex(lines[1]), themeHex("text"), "the count in the text colour")

src.lists[ITEM] = { { name = "Linus", realm = "Realm", class = "MAGE", bags = 12, bank = 0, isCurrent = true } }
src.gen = 2
T.eq(show(ITEM)[1].count, "12", "bags only: '12'")
src.lists[ITEM] = { { name = "Linus", realm = "Realm", class = "MAGE", bags = 0, bank = 40, isCurrent = true } }
src.gen = 3
T.eq(show(ITEM)[1].count, "bank 40", "bank only: 'bank 40'")

-- Another realm: "-Realm" in dim; every realm is shown.
src.lists[ITEM] = {
    { name = "Linus", realm = "Realm", class = "MAGE", bags = 12, bank = 40, isCurrent = true },
    named({ name = "Anna", realm = "Argent Dawn", class = "WARRIOR", bags = 0, bank = 8 }),
    here({ name = "Brom", realm = "Realm", class = "ROGUE", bags = 3 }),
}
src.warband[ITEM] = 12
src.gen = 4
lines = show(ITEM)
T.eq(names(lines), "Linus, Anna-Argent Dawn, Brom, Warband bank, Total", "every realm, the warband, the total")
local anna = find(lines, "Anna-Argent Dawn")
T.check(anna ~= nil, "another realm's character named with its realm")
anna = anna or { left = "", right = "" }
T.eq(leftHex(anna), classHex("WARRIOR"), "its name in its class colour")
local realmHex = tostring(anna.left):match("|c%x%x(%x%x%x%x%x%x)%-Argent Dawn")
T.eq(realmHex and realmHex:lower(), themeHex("dim"), "'-Realm' in dim: " .. tostring(anna.left))
T.eq(anna.count, "bank 8", "its count")
local brom = find(lines, "Brom") or { left = "" }
T.check(not tostring(brom.left):find("-", 1, true), "the current realm's characters get no suffix")
local warband = find(lines, "Warband bank") or {}
T.eq(warband.count, "12", "the warband bank's count")
T.eq(leftHex(warband), themeHex("muted"), "the warband label muted")
T.eq(rightHex(warband), themeHex("text"), "its count in the text colour")
local total = lines[#lines]
T.eq(total.name, "Total", "the total last")
T.eq(total.count, "75", "the total of every line: 12 + 40 + 8 + 3 + 12")
T.eq(leftHex(total), themeHex("muted"), "'Total' muted")
T.eq(T.tipLine(tip, tip:NumLines()):GetFont(), host:FontFile("bodyBold"), "'Total' in bodyBold")
T.check(T.tipLine(tip, tip:NumLines() - 1):GetFont() ~= host:FontFile("bodyBold") or host:FontFile("bodyBold") == host:FontFile("body"),
    "the line above it isn't")
local totalLine = tip:NumLines()
show(ITEM + 1)
T.eq(T.tipLine(tip, totalLine):GetFont(), STANDARD_TEXT_FONT, "the line's own font back once the tooltip is cleared")
for i, l in ipairs(lines) do T.eq(l.kind, "double", "line " .. i .. " is an AddDoubleLine") end

-- The design's example: the readable realm (realmDisplay) in the suffix.
src.lists[ITEM] = {
    { name = "Linus", realm = "Realm", class = "MAGE", bags = 12, bank = 40, isCurrent = true },
    named({ name = "Anna", realm = "ArgentDawn", realmDisplay = "Argent Dawn", class = "WARRIOR", bags = 0, bank = 8 }, "Argent Dawn"),
}
src.warband[ITEM] = 12
src.gen = 5
lines = show(ITEM)
T.eq(names(lines), "Linus, Anna-Argent Dawn, Warband bank, Total", "the design's example")
T.eq(lines[#lines].count, "72", "Total 72")
local annaHex = tostring(lines[2].left):match("|c%x%x(%x%x%x%x%x%x)%-Argent Dawn|r")
T.eq(annaHex and annaHex:lower(), themeHex("dim"), "'-Argent Dawn' (realmDisplay) in dim: " .. tostring(lines[2].left))

-- CHANGED (encoded the old behaviour: the stored realm shown as the suffix
-- when there is no realmDisplay). Now the module shows only the source's
-- realmLabel and never falls back to the stored realm.
src.lists[ITEM] = {
    { name = "Linus", realm = "Realm", class = "MAGE", bags = 12, isCurrent = true },
    { name = "Anna", realm = "ArgentDawn", sameRealm = false, class = "WARRIOR", bags = 3 },
}
src.warband[ITEM] = nil
src.gen = 51
lines = show(ITEM)
T.eq(names(lines), "Linus, Anna, Total", "no realmLabel: no suffix, the stored realm isn't used")

-- The current character never gets a suffix, even when its stored realm
-- is in another form than the client's normalized one.
src.lists[ITEM] = {
    { name = "Linus", realm = "The Realm", realmDisplay = "The Realm", sameRealm = false, realmNamed = true, realmLabel = "The Realm",
        class = "MAGE", bags = 2, isCurrent = true },
    named({ name = "Anna", realm = "ArgentDawn", realmDisplay = "Argent Dawn", class = "WARRIOR", bags = 3 }, "Argent Dawn"),
}
src.gen = 52
lines = show(ITEM)
T.eq(names(lines), "Linus, Anna-Argent Dawn, Total", "the current character: no suffix")
T.check(not tostring(find(lines, "Linus").left):find("-", 1, true), "no dim suffix on the current character")

-- Total only with two lines or more.
src.lists[ITEM] = { named({ name = "Anna", realm = "Argent Dawn", class = "WARRIOR", bags = 5 }) }
src.warband[ITEM] = nil
src.gen = 6
lines = show(ITEM)
T.eq(names(lines), "Anna-Argent Dawn", "a character not the current one, alone: one line")
src.lists[ITEM] = {}
src.warband[ITEM] = 4
src.gen = 7
lines = show(ITEM)
T.eq(names(lines), "Warband bank", "only the warband bank: one line, no total")
src.lists[ITEM] = { { name = "Linus", realm = "Realm", class = "MAGE", bags = 1, isCurrent = true } }
src.warband[ITEM] = 4
src.gen = 8
lines = show(ITEM)
T.eq(names(lines), "Linus, Warband bank, Total", "a character and the warband bank: a total")
T.eq(lines[3].count, "5", "of both")
src.lists[ITEM] = {}
src.warband[ITEM] = nil
src.gen = 9
T.eq(#show(ITEM), 0, "an empty list and no warband: no lines")
src.lists[ITEM] = nil
src.gen = 10
T.eq(#show(ITEM + 1), 0, "an item nobody has: no lines")

---------------------------------------------------------------------------
-- Order
---------------------------------------------------------------------------
-- The current character first even with the fewest; then by total,
-- highest first; equal totals by name; the warband bank last, whatever
-- order the source gives.
src.lists[ITEM] = {
    { name = "Zed", realm = "Realm", class = "ROGUE", bags = 5, bank = 5 },
    { name = "Warband", realm = "Realm", class = "HUNTER", bags = 1 },
    { name = "Amy", realm = "Realm", class = "DRUID", bags = 10 },
    { name = "Linus", realm = "Realm", class = "MAGE", bags = 1, isCurrent = true },
    named({ name = "Bob", realm = "Other", class = "WARRIOR", bags = 0, bank = 30 }),
    { name = "Cid", realm = "Realm", class = "PRIEST", bags = 10 },
}
src.warband[ITEM] = 100
src.gen = 11
lines = show(ITEM)
T.eq(names(lines), "Linus, Bob-Other, Amy, Cid, Zed, Warband, Warband bank, Total",
    "current first, then by total, then by name, the warband bank last")
T.eq(lines[#lines].count, "162", "the total of all")

---------------------------------------------------------------------------
-- At most 8 character lines
---------------------------------------------------------------------------
local many = { { name = "Linus", realm = "Realm", class = "MAGE", bags = 1, isCurrent = true } }
for i = 1, 10 do
    -- Totals 100, 90, ... 10: the three smallest (30, 20, 10) are left out.
    many[#many + 1] = { name = "Alt" .. string.char(64 + i), realm = "Realm", class = "PRIEST", bags = 110 - i * 10 }
end
src.lists[ITEM] = many
src.warband[ITEM] = 7
src.gen = 12
lines = show(ITEM)
T.eq(names(lines), "Linus, AltA, AltB, AltC, AltD, AltE, AltF, AltG, +3 more characters, Warband bank, Total",
    "8 character lines, then the rest on one line, then the warband bank and the total")
local more = find(lines, "+3 more characters") or {}
T.eq(more.count, "60", "their sum on the right: 30 + 20 + 10")
T.eq(leftHex(more), themeHex("dim"), "the 'more' line dim")
T.eq(find(lines, "Total") and find(lines, "Total").count, tostring(1 + 550 + 7), "the total counts the hidden ones too")
-- Exactly 8: no 'more' line.
local eight = {}
for i = 1, 8 do eight[i] = many[i] end
src.lists[ITEM] = eight
src.warband[ITEM] = nil
src.gen = 13
lines = show(ITEM)
T.eq(#lines, 9, "8 characters: 8 lines and the total")
T.check(not names(lines):find("more", 1, true), "and no 'more' line")
-- 9: "+1 more characters".
local nine = {}
for i = 1, 9 do nine[i] = many[i] end
src.lists[ITEM] = nine
src.gen = 14
lines = show(ITEM)
local one = lines[9] or {}
T.eq(strip(one.left):match("^%+1 more"), "+1 more", "9 characters: one left out (" .. tostring(one.name) .. ")")
T.eq(one.count, "30", "with its count")

---------------------------------------------------------------------------
-- The suffix comes from the source's fields, never from the client's realm
---------------------------------------------------------------------------
local function dimOf(text, suffix)
    local code = tostring(text):match("|c%x%x(%x%x%x%x%x%x)" .. suffix:gsub("%p", "%%%0") .. "|r")
    return code and code:lower()
end
local function withOther(c)
    src.lists[ITEM] = { { name = "Linus", realm = "Realm", class = "MAGE", bags = 1, isCurrent = true }, c }
    src.warband[ITEM] = nil
    src.gen = src.gen + 1
    local l = show(ITEM)
    return l[2] or { left = "", name = "", count = "" }, l
end

-- 1. A real realm name: "-Argent Dawn" in dim, directly after the name.
local l1 = withOther({ name = "Anna", class = "WARRIOR", bags = 1, sameRealm = false, realmNamed = true, realmLabel = "Argent Dawn", realmKey = "realm:ArgentDawn" })
T.eq(l1.name, "Anna-Argent Dawn", "a named realm: 'Anna' plus '-Argent Dawn'")
T.eq(dimOf(l1.left, "-Argent Dawn"), themeHex("dim"), "'-Argent Dawn' in dim: " .. tostring(l1.left))
T.eq(leftHex(l1), classHex("WARRIOR"), "the name keeps its class colour")

-- 2. No real name (a surname-era client): " (label)" in dim, with a space.
local l2 = withOther({ name = "Bo Reed", class = "ROGUE", bags = 1, sameRealm = false, realmNamed = false, realmLabel = "Realm 4002", realmKey = "server:4002" })
T.eq(l2.name, "Bo Reed (Realm 4002)", "an unnamed realm: 'Bo Reed' plus ' (Realm 4002)'")
T.eq(dimOf(l2.left, " (Realm 4002)"), themeHex("dim"), "' (Realm 4002)' in dim: " .. tostring(l2.left))
T.check(not l2.name:find("-", 1, true), "no hyphen")
local l2b = withOther({ name = "Bo Reed", class = "ROGUE", bags = 1, sameRealm = false, realmLabel = "Another realm", realmKey = "guid:Player-1-0A" })
T.eq(l2b.name, "Bo Reed (Another realm)", "realmNamed absent counts as not named: ' (Another realm)'")
local l2c = withOther({ name = "Bo Reed", class = "ROGUE", bags = 1, sameRealm = false, realmNamed = false, realmLabel = "Another realm" })
T.eq(l2c.name, "Bo Reed (Another realm)", "realmNamed false, no realmKey: ' (Another realm)'")

-- 3. No suffix.
local function bare(why, c)
    c.name, c.class, c.bags = c.name or "Cy Dun", "ROGUE", 1
    local row = withOther(c)
    T.eq(row.name, c.name, why .. ": no suffix")
    T.check(not tostring(row.left):find("|c%x%x%x%x%x%x%x%x[ %-(]"), why .. ": no dim text after the name: " .. tostring(row.left))
end
bare("sameRealm true", { sameRealm = true, realmNamed = true, realmLabel = "Argent Dawn", realmKey = "realm:ArgentDawn" })
bare("sameRealm nil", { realmNamed = true, realmLabel = "Argent Dawn", realmKey = "realm:ArgentDawn" })
bare("fields absent", { realm = "Whatever", realmDisplay = "Whatever Else" })
bare("an empty label", { sameRealm = false, realmNamed = true, realmLabel = "", realmKey = "realm:X" })
bare("an empty label, not named", { sameRealm = false, realmNamed = false, realmLabel = "", realmKey = "server:1" })
bare("no label", { sameRealm = false, realmNamed = true, realmKey = "realm:X" })
bare("a label that isn't text", { sameRealm = false, realmNamed = true, realmLabel = 4002, realmKey = "server:4002" })
bare("a secret label", { sameRealm = false, realmNamed = true, realmLabel = Secret.new("Argent Dawn"), realmKey = "realm:X" })
-- The current character, even with sameRealm false.
src.lists[ITEM] = {
    { name = "Linus", realm = "Realm", class = "MAGE", bags = 1, isCurrent = true, sameRealm = false, realmNamed = true, realmLabel = "Argent Dawn", realmKey = "realm:ArgentDawn" },
    { name = "Bo Reed", class = "ROGUE", bags = 1, sameRealm = false, realmLabel = "Realm 4002", realmKey = "server:4002" },
}
src.gen = src.gen + 1
lines = show(ITEM)
T.eq(names(lines), "Linus, Bo Reed (Realm 4002), Total", "the current character never gets a suffix, another does")

-- 4. The client's realm is never asked.
T.eq(realmCalls, 0, "GetNormalizedRealmName is never called")
-- (and no file of the module names it: the source scan further down.)

-- 5. Same name and total: ordered by realmKey (not by label or source order).
src.lists[ITEM] = {
    { name = "Linus", realm = "Realm", class = "MAGE", bags = 1, isCurrent = true },
    { name = "Sam", class = "ROGUE", bags = 4, sameRealm = false, realmNamed = true, realmLabel = "Zulu", realmKey = "realm:B" },
    { name = "Sam", class = "ROGUE", bags = 4, sameRealm = false, realmNamed = true, realmLabel = "Alpha", realmKey = "server:A" },
    { name = "Sam", class = "ROGUE", bags = 4, sameRealm = false, realmNamed = false, realmLabel = "Mid" },
    { name = "Sam", class = "ROGUE", bags = 4, sameRealm = false, realmNamed = true, realmLabel = "Beta", realmKey = "guid:C" },
}
src.gen = src.gen + 1
lines = show(ITEM)
T.eq(names(lines), "Linus, Sam (Mid), Sam-Beta, Sam-Zulu, Sam-Alpha, Total", "same name and total: by realmKey as a string (nil first, then guid:, realm:, server:)")
-- Total still first, name before key.
src.lists[ITEM] = {
    { name = "Linus", realm = "Realm", class = "MAGE", bags = 1, isCurrent = true },
    { name = "Bea", class = "ROGUE", bags = 4, sameRealm = false, realmNamed = true, realmLabel = "Q", realmKey = "realm:Z" },
    { name = "Abe", class = "ROGUE", bags = 4, sameRealm = false, realmNamed = true, realmLabel = "Q", realmKey = "realm:Z" },
    { name = "Zoe", class = "ROGUE", bags = 9, sameRealm = false, realmNamed = true, realmLabel = "Q", realmKey = "realm:Z" },
}
src.gen = src.gen + 1
T.eq(names(show(ITEM)), "Linus, Zoe-Q, Abe-Q, Bea-Q, Total", "total first, then name, before the key")

-- 6. The cache still empties when the generation changes.
src.lists[ITEM] = { { name = "Linus", realm = "Realm", class = "MAGE", bags = 1, isCurrent = true },
    { name = "Bo Reed", class = "ROGUE", bags = 1, sameRealm = false, realmLabel = "Realm 4002", realmKey = "server:4002" } }
src.gen = src.gen + 1
T.eq(names(show(ITEM)), "Linus, Bo Reed (Realm 4002), Total", "before the change")
src.lists[ITEM][2].realmLabel, src.lists[ITEM][2].realmNamed = "Argent Dawn", true
local askedBefore = src.asked
show(ITEM)
T.eq(src.asked, askedBefore, "same generation: cached, the old label")
src.gen = src.gen + 1
T.eq(names(show(ITEM)), "Linus, Bo Reed-Argent Dawn, Total", "a new generation: the new label")

-- 7. Nothing secret in any line or colour.
src.lists[ITEM] = {
    { name = "Linus", realm = "Realm", class = "MAGE", bags = 1, isCurrent = true },
    { name = "Bo Reed", class = "ROGUE", bags = 1, sameRealm = false, realmLabel = "Realm 4002", realmKey = "server:4002" },
    { name = "Anna", class = "WARRIOR", bags = 1, sameRealm = false, realmNamed = true, realmLabel = Secret.new("Argent Dawn"), realmKey = "realm:X" },
    { name = "Cy", class = "WARRIOR", bags = 1, sameRealm = Secret.new(false), realmNamed = Secret.new(true), realmLabel = "Hidden", realmKey = "realm:Y" },
}
src.gen = src.gen + 1
do
    local okS, got = pcall(ns.Counts.Lines, ITEM)
    T.check(okS, "secret fields raise nothing: " .. tostring(got))
    for i, l in ipairs(okS and got or {}) do
        T.check(not Secret.is(l.left) and not Secret.is(l.right), "line " .. i .. ": no secret text")
        for _, col in ipairs({ l.leftColour, l.rightColour }) do
            for k = 1, 3 do T.check(type(col[k]) == "number" and not Secret.is(col[k]), "line " .. i .. ": a plain colour") end
        end
    end
end

---------------------------------------------------------------------------
-- Class colours
---------------------------------------------------------------------------
src.lists[ITEM] = {
    { name = "Linus", realm = "Realm", class = "MAGE", bags = 2, isCurrent = true },
    named({ name = "Anna", realm = "Argent Dawn", class = "WARRIOR", bags = 1 }),
}
src.warband[ITEM] = nil
src.gen = 15
lines = show(ITEM)
T.eq(leftHex(lines[1]), classHex("MAGE"), "mage")
T.eq(leftHex(lines[2]), classHex("WARRIOR"), "warrior")
-- The theme's class colours off: names in the text colour.
F.Themes.Copy("raidsage", "Plain")
F.Themes.SetValue("Plain", "useClassColours", false)
F.Themes.Set("Plain")
src.gen = 16
lines = show(ITEM)
T.eq(leftHex(lines[1]), themeHex("text"), "class colours off: the name in the text colour")
T.eq(leftHex(lines[2]), themeHex("text"), "for every character")
T.check(not tostring(lines[1].left):lower():find(classHex("MAGE"), 1, true), "no class colour anywhere on the line")
F.Themes.Set("raidsage")

---------------------------------------------------------------------------
-- The setting
---------------------------------------------------------------------------
local db = host:GetDB()
-- The entry and the tab it is on.
local function entry()
    local tab
    for _, e in ipairs(ns.OPTIONS) do
        if e.type == "tab" then tab = e.text end
        if e.key == "itemCounts" then return e, tab end
    end
    return nil, nil
end
local e, tab = entry()
T.check(e ~= nil, "a setting for the counts")
e = e or {}
T.eq(e.type, "toggle", "a toggle")
T.eq(e.label, "How many you have on all characters", "its label")
T.eq(tab, "Items and spells", "on the 'Items and spells' tab")
T.check(F.settingsPages.Tooltip ~= nil or F.settingsPages.Tooltips ~= nil, "on the Tooltips page")
local function greyed(x) return x.enabledWhen ~= nil and not x.enabledWhen() end
local function why(x)
    local w = x.whyNot
    if type(w) == "function" then w = w() end
    return w
end
T.check(not greyed(e), "not greyed with nothing in the way")

src.gen = 17
T.check(#show(ITEM) > 0, "on: lines")
db.itemCounts = false
src.gen = 18
T.eq(#show(ITEM), 0, "off: no lines")
db.itemCounts = true

-- The game's tooltip picked: the lines still show, and the toggle works.
ns.SetWhich("game")
T.eq(db.enabled, false, "(the game's tooltip)")
src.gen = 19
lines = show(ITEM)
T.eq(names(lines), "Linus, Anna-Argent Dawn, Total", "with the game's tooltip the counts still show")
T.check(not greyed(e), "and the toggle isn't greyed")
db.itemCounts = false
src.gen = 20
T.eq(#show(ITEM), 0, "with the game's tooltip, off still means off")
db.itemCounts = true
ns.SetWhich("fathom")

-- Only Fathom's tooltips (ns.IsOurs): a forbidden one is left alone.
tip.forbidden = true
src.gen = 21
T.eq(#show(ITEM), 0, "a forbidden tooltip gets no lines")
tip.forbidden = nil
-- Other tooltips Fathom styles get them too.
calls = {}
T.tipItem(ITEM, _G.ItemRefTooltip)
T.check(T.tipLines(_G.ItemRefTooltip):find("Linus", 1, true), "the item link tooltip too")

---------------------------------------------------------------------------
-- Secret item IDs, in and out of combat
---------------------------------------------------------------------------
local before = src.asked
src.gen = 22
local ok, err = pcall(show, ITEM, { secret = true })
T.check(ok, "a secret item ID raises nothing: " .. tostring(err))
T.eq(#calls, 0, "a secret item ID: no lines")
T.eq(src.asked, before, "and the source isn't asked")
T.enterCombat()
src.gen = 23
lines = show(ITEM)
T.eq(names(lines), "Linus, Anna-Argent Dawn, Total", "in combat, a readable item ID: the counts show")
before = src.asked
src.gen = 24
ok, err = pcall(show, ITEM, { secret = true })
T.check(ok, "in combat, a secret item ID raises nothing: " .. tostring(err))
T.eq(#calls, 0, "in combat, a secret item ID: no lines")
T.eq(src.asked, before, "and the source isn't asked")
for i = 1, tip:NumLines() do
    T.check(not Secret.is(T.tipLine(tip, i).text) or i == 1, "no secret put on a line by Fathom")
end
-- Counts.Lines itself, with a secret item ID (in combat here, then out).
local function directSecret(when)
    local asked = src.asked
    src.gen = src.gen + 1
    local okL, res = pcall(ns.Counts.Lines, Secret.new(ITEM))
    T.check(okL, when .. ": Counts.Lines with a secret item ID raises nothing: " .. tostring(res))
    T.eq(res, nil, when .. ": Counts.Lines with a secret item ID: nil")
    T.eq(src.asked, asked, when .. ": and the source isn't asked")
    T.check(type(ns.Counts.Lines(ITEM)) == "table", when .. ": (the readable ID gives lines)")
end
directSecret("in combat")
T.leaveCombat()
directSecret("out of combat")

---------------------------------------------------------------------------
-- The cache: by item and Generation()
---------------------------------------------------------------------------
src.gen = 30
show(ITEM)
before = src.asked
lines = show(ITEM)
T.eq(src.asked, before, "the same item and generation: the source isn't asked again")
T.eq(names(lines), "Linus, Anna-Argent Dawn, Total", "and the lines are the same")
src.lists[ITEM][2].bags = 50
show(ITEM)
T.eq(src.asked, before, "a change the generation doesn't show isn't seen")
src.gen = 31
lines = show(ITEM)
T.eq(src.asked, before + 1, "a higher generation: asked again")
T.eq(names(lines), "Linus, Anna-Argent Dawn, Total", "with the new counts, the current character still first")
T.eq(lines[3] and lines[3].count, "52", "the new total")
src.lists[ITEM + 2] = { { name = "Cid", realm = "Realm", class = "PRIEST", bags = 1 } }
before = src.asked
lines = show(ITEM + 2)
T.eq(src.asked, before + 1, "another item, same generation: asked")
T.eq(names(lines), "Cid", "for that item")

---------------------------------------------------------------------------
-- A source that errors
---------------------------------------------------------------------------
local errors = {}
local realHandler = _G.geterrorhandler
_G.geterrorhandler = function() return function(x) errors[#errors + 1] = x end end
src.fail = true
src.gen = 40
ok, err = pcall(show, ITEM)
T.check(ok, "a source that errors raises nothing: " .. tostring(err))
T.eq(#calls, 0, "and adds no lines")
T.eq(#errors, 0, "nothing goes to the error handler")
T.check(tip:IsShown(), "the tooltip shows")
src.fail = false
F.Inventory.SetSource({ Counts = function() return {}, nil end, Generation = function() error("generation broke") end })
ok, err = pcall(show, ITEM)
T.check(ok, "a generation that errors raises nothing: " .. tostring(err))
T.eq(#errors, 0, "nothing goes to the error handler")
F.Inventory.SetSource({ Counts = function() return "nope", "seven" end, Generation = function() return 50 end })
ok, err = pcall(show, ITEM)
T.check(ok, "a list that isn't one raises nothing: " .. tostring(err))
T.eq(#calls, 0, "and adds no lines")
_G.geterrorhandler = realHandler
-- The source taken away (Bags switched off): nothing.
F.Inventory.SetSource(nil)
T.eq(#show(ITEM), 0, "source cleared: no lines")

---------------------------------------------------------------------------
-- The counts come through Fathom.Inventory only
---------------------------------------------------------------------------
do
    local p = io.popen("ls Fathom_Tooltip/*.lua")
    local seen = 0
    for path in p:lines() do
        local f = io.open(path)
        local text = f:read("*a"):gsub("%-%-[^\n]*", "") -- comments may name it
        f:close()
        seen = seen + 1
        T.check(not text:find("FathomInventoryDB", 1, true), path .. " never reads FathomInventoryDB")
        T.check(not text:find("GetNormalizedRealmName", 1, true), path .. " never names GetNormalizedRealmName")
    end
    p:close()
    T.check(seen > 0, "the module's files were read")
end

---------------------------------------------------------------------------
-- Another addon that shows counts: no lines, the toggle greyed
---------------------------------------------------------------------------
for _, name in ipairs({ "Bagnon", "Baganator", "Syndicator", "ElvUI" }) do
    boot(name)
    setSource()
    src.lists[ITEM] = {
        { name = "Linus", realm = "Realm", class = "MAGE", bags = 2, isCurrent = true },
        { name = "Anna", realm = "Argent Dawn", class = "WARRIOR", bags = 1 },
    }
    T.eq(#show(ITEM), 0, name .. " loaded: no lines")
    ns.SetWhich("game")
    T.eq(#show(ITEM), 0, name .. " loaded, the game's tooltip: no lines")
    ns.SetWhich("fathom")
    local x = entry() or {}
    T.check(greyed(x), name .. " loaded: the toggle greyed")
    T.eq(why(x), name .. " already shows these counts.", name .. ": the reason")
end
-- And without one, the same world shows them (the loop above isn't
-- passing for some other reason).
boot()
setSource()
src.lists[ITEM] = { { name = "Linus", realm = "Realm", class = "MAGE", bags = 2, isCurrent = true } }
T.eq(#show(ITEM), 1, "none loaded: the line")

T.done("tooltip_counts")
