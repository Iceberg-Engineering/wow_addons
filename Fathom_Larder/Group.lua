-- Larder group buff reminder (roadmap 5.6): a small box (greyed in combat)
-- listing what the player can cast that is missing: a class buff on group
-- members, a self buff, a paladin aura or feral form, a healthstone in the
-- bags.
-- Clicking casts the next missing buff (secure button, out of combat only).
-- In combat the box is greyed and ignores the mouse, so clicks reach the world
-- and nameplates under it. If combat starts during the lockdown it keeps the
-- mouse for that fight, and its tooltip says clicks are off.
-- Off by default (/larder groupbuffs on, or
-- Larder's options).
--
-- Auras are read only out of combat (Core.AurasReadable) and only through
-- Larder's one aura walk (Core.PlayerBuffs for the player, shared with the
-- macros and the No XP buff reminder; Core.EachUnitBuff for the others).
-- Reads wait for a refresh coalesced to at most one a second, so a raid's
-- GROUP_ROSTER_UPDATE storm costs one walk of the raid.

local _, ns = ...

local G = {}
ns.GroupBuffs = G

local L = ns.host.L
local S = ns.host:Secret()
local Core = ns.Core

-- What each class can give, small and by hand. Every entry needs one of
-- its spells known (any rank, `known` or `ids`), so a priest without
-- Divine Spirit is never asked for it.
--   kind "group": a buff for every group member (the player too); `also`
--                 are the group-wide versions that count as well; `mana`
--                 skips members without mana (Intellect, Spirit)
--   kind "self":  a buff on the player; `form` also counts any aura or
--                 form on the stance bar
--   kind "form":  any form (GetShapeshiftForm), `specs` limits it
--   kind "item":  one of `items` in the bags
-- Buffs match by spell ID (every rank) or by the spells' names in the
-- client's language (the first ID's name, then `english`).
--
-- What a click casts (additive, the checks above don't use it):
--   cast:  spell lines in order of preference. Each line lists its ranks
--          lowest first, { id =, level = }; a rank may go on a target when
--          level - 10 <= the target's level (no level: no limit). A line
--          may carry who = "mana" or "nomana", reagent = itemID, spec (form
--          lines) and norank (its ranks are different spells by name).
--   group: the group version's ranks, lowest first, { id =, reagent =, level = },
--          cast when 3 or more of one subgroup miss the buff.
-- Rank levels are vanilla data, to be confirmed in game on Forever.
local function ranks(spec)
    local out = {}
    for i = 1, #spec, 2 do out[#out + 1] = { id = spec[i], level = spec[i + 1] } end
    return out
end
local function spellLine(ids, extra)
    local out = {}
    for i, id in ipairs(ids) do out[i] = { id = id } end
    for k, v in pairs(extra or {}) do out[k] = v end
    return out
end
local function with(list, extra)
    for k, v in pairs(extra) do list[k] = v end
    return list
end

-- The paladin's blessings, numbered as PallyPower numbers them (1 Wisdom,
-- 2 Might, 3 Kings, 4 Salvation, 5 Light, 6 Sanctuary; PallyPower's 7 and 8,
-- Sacrifice and Horn of Lordaeron, are not blessings Larder casts, so an
-- assignment of them is treated as none). Each has its normal ranks and its
-- Greater Blessing ranks, lowest first, { id, level }. Rank levels are
-- vanilla data, to be confirmed in game on Forever.
local WISDOM = { 19742, 14, 19850, 24, 19852, 34, 19853, 44, 19854, 54, 25290, 60 }
local MIGHT = { 19740, 4, 19834, 12, 19835, 22, 19836, 32, 19837, 42, 19838, 52, 25291, 60 }
local KINGS = { 20217, 20 }
local SYMBOL_OF_KINGS = 21177
local BLESSINGS = {
    { normal = WISDOM, greater = { 25894, 54, 25918, 60 },
      english = { "Blessing of Wisdom", "Greater Blessing of Wisdom" } },
    { normal = MIGHT, greater = { 25782, 52, 25916, 60 },
      english = { "Blessing of Might", "Greater Blessing of Might" } },
    { normal = KINGS, greater = { 25898, 60 },
      english = { "Blessing of Kings", "Greater Blessing of Kings" } },
    { normal = { 1038, 26 }, greater = { 25895, 60 },
      english = { "Blessing of Salvation", "Greater Blessing of Salvation" } },
    { normal = { 19977, 40, 19978, 50, 19979, 60 }, greater = { 25890, 60 },
      english = { "Blessing of Light", "Greater Blessing of Light" } },
    { normal = { 20911, 30, 20912, 40, 20913, 50, 20914, 60 }, greater = { 25899, 60 },
      english = { "Blessing of Sanctuary", "Greater Blessing of Sanctuary" } },
}
local BLESSING_OF = {} -- normal spell ID -> blessing number
for n, b in ipairs(BLESSINGS) do
    b.ids, b.also = {}, {}
    for i = 1, #b.normal, 2 do b.ids[#b.ids + 1] = b.normal[i]; BLESSING_OF[b.normal[i]] = n end
    for i = 1, #b.greater, 2 do b.also[#b.also + 1] = b.greater[i] end
    b.cast = { ranks(b.normal) } -- what `pick` reads (as a class entry's)
    b.greaterRanks = ranks(b.greater)
end
G.BLESSINGS = BLESSINGS -- (tests)

G.CLASSES = {
    PRIEST = {
        { key = "fortitude", kind = "group", english = { "Power Word: Fortitude", "Prayer of Fortitude" },
          ids = { 1243, 1244, 1245, 2791, 10937, 10938 }, also = { 21562, 21564 },
          cast = { ranks({ 1243, 1, 1244, 12, 1245, 24, 2791, 36, 10937, 48, 10938, 60 }) },
          group = { { id = 21562, reagent = 17028, level = 48 }, { id = 21564, reagent = 17029, level = 60 } } },
        { key = "spirit", kind = "group", mana = true, english = { "Divine Spirit", "Prayer of Spirit" },
          ids = { 14752, 14818, 14819, 27841 }, also = { 27681 },
          cast = { ranks({ 14752, 30, 14818, 40, 14819, 50, 27841, 60 }) },
          group = { { id = 27681, reagent = 17029, level = 60 } } },
        { key = "innerFire", kind = "self", english = { "Inner Fire" },
          ids = { 588, 7128, 602, 1006, 10951, 10952 },
          cast = { spellLine({ 588, 7128, 602, 1006, 10951, 10952 }) } },
    },
    MAGE = {
        { key = "intellect", kind = "group", mana = true, english = { "Arcane Intellect", "Arcane Brilliance" },
          ids = { 1459, 1460, 1461, 10156, 10157 }, also = { 23028 },
          cast = { ranks({ 1459, 1, 1460, 14, 1461, 28, 10156, 42, 10157, 56 }) },
          group = { { id = 23028, reagent = 17020, level = 56 } } },
        { key = "armor", kind = "self", label = "Frost, Ice or Mage Armor",
          english = { "Frost Armor", "Ice Armor", "Mage Armor" },
          ids = { 168, 7300, 7301, 7302, 7320, 10219, 10220, 6117, 22782, 22783 },
          cast = { spellLine({ 6117, 22782, 22783 }), spellLine({ 7302, 7320, 10219, 10220 }), spellLine({ 168, 7300, 7301 }) } },
    },
    DRUID = {
        { key = "wild", kind = "group", english = { "Mark of the Wild", "Gift of the Wild" },
          ids = { 1126, 5232, 6756, 5234, 8907, 9884, 9885 }, also = { 21849, 21850 },
          cast = { ranks({ 1126, 1, 5232, 10, 6756, 20, 5234, 30, 8907, 40, 9884, 50, 9885, 60 }) },
          group = { { id = 21849, reagent = 17021, level = 50 }, { id = 21850, reagent = 17026, level = 60 } } },
        { key = "omen", kind = "self", english = { "Omen of Clarity" }, ids = { 16864 },
          cast = { spellLine({ 16864 }) } },
        { key = "form", kind = "form", label = "Bear or Cat Form", specs = { feral = true, guardian = true },
          known = { 5487, 9634, 768 },
          cast = { spellLine({ 768 }, { spec = "feral", norank = true }),
              spellLine({ 5487, 9634 }, { spec = "guardian", norank = true }) } },
    },
    PALADIN = {
        { key = "blessing", kind = "group", label = "A blessing", blessing = true,
          english = { "Blessing of Might", "Blessing of Wisdom", "Blessing of Kings", "Blessing of Salvation",
              "Blessing of Light", "Blessing of Sanctuary", "Greater Blessing of Might", "Greater Blessing of Wisdom",
              "Greater Blessing of Kings", "Greater Blessing of Salvation", "Greater Blessing of Light",
              "Greater Blessing of Sanctuary" },
          ids = { 19740, 19834, 19835, 19836, 19837, 19838, 25291, 19742, 19850, 19852, 19853, 19854, 25290,
              20217, 1038, 19977, 19978, 19979, 20911, 20912, 20913, 20914 },
          also = { 25782, 25916, 25894, 25918, 25898, 25895, 25890, 25899 },
          -- Without a PallyPower assignment: Kings, else Wisdom on mana
          -- users and Might on the rest, and any blessing counts as
          -- buffed. With one (Group.lua, `assignedFor`): the assigned
          -- blessing, and only it (normal or Greater) counts. Greater
          -- Blessings: see `blessingCast`.
          cast = { ranks(KINGS),
              with(ranks(WISDOM), { who = "mana" }),
              with(ranks(MIGHT), { who = "nomana" }) } },
        { key = "aura", kind = "self", label = "A paladin aura", form = true,
          english = { "Devotion Aura", "Retribution Aura", "Concentration Aura", "Shadow Resistance Aura",
              "Frost Resistance Aura", "Fire Resistance Aura", "Sanctity Aura" },
          ids = { 465, 10290, 643, 10291, 1032, 10292, 10293, 7294, 10298, 10299, 10300, 10301, 19746,
              19876, 19895, 19896, 19888, 19897, 19898, 19891, 19899, 19900, 20218 },
          cast = { spellLine({ 465, 10290, 643, 10291, 1032, 10292, 10293 }) } },
    },
    WARLOCK = {
        { key = "healthstone", kind = "item", label = "A healthstone in your bags",
          known = { 6201, 6202, 5699, 11729, 11730 }, -- Create Healthstone; items from Data.healthstone
          cast = { spellLine({ 6201, 6202, 5699, 11729, 11730 }, { reagent = 6265, norank = true }) } }, -- Soul Shard
        { key = "armor", kind = "self", label = "Demon Skin or Demon Armor", english = { "Demon Skin", "Demon Armor" },
          ids = { 687, 696, 706, 1086, 11733, 11734, 11735 },
          cast = { spellLine({ 706, 1086, 11733, 11734, 11735 }), spellLine({ 687, 696 }) } },
    },
    HUNTER = {
        { key = "aspect", kind = "self", label = "An aspect",
          english = { "Aspect of the Hawk", "Aspect of the Monkey", "Aspect of the Cheetah", "Aspect of the Pack",
              "Aspect of the Wild", "Aspect of the Beast" },
          ids = { 13165, 14318, 14319, 14320, 14321, 14322, 25296, 13163, 5118, 13159, 20043, 20190, 13161 },
          cast = { spellLine({ 13165, 14318, 14319, 14320, 14321, 14322, 25296 }) } },
        { key = "trueshot", kind = "self", english = { "Trueshot Aura" }, ids = { 19506, 20905, 20906 },
          cast = { spellLine({ 19506, 20905, 20906 }) } },
    },
    -- Rogues and shamans: weapon poisons and totems aren't buffs Larder can
    -- see this way, so nothing for them. Warriors: always in a stance once
    -- they have one, so nothing either.
}

---------------------------------------------------------------------------
-- Checks (no frames)
---------------------------------------------------------------------------

local function knows(id)
    local book = C_SpellBook
    local ok, v
    if book and book.IsSpellKnown then
        ok, v = pcall(book.IsSpellKnown, id)
    elseif IsPlayerSpell then
        ok, v = pcall(IsPlayerSpell, id)
    else
        return false
    end
    return ok and S.Readable(v) and v == true -- secret-ok (checked)
end

local function knowsAny(list)
    for _, id in ipairs(list or {}) do
        if knows(id) then return id end
    end
    return nil
end

local function spellName(id)
    local get = C_Spell and C_Spell.GetSpellName
    if not get then return nil end
    local ok, name = pcall(get, id)
    if ok and type(name) == "string" and name ~= "" then return name end
    return nil
end

-- An entry's matchers, made once per session: ids (all ranks and the
-- group versions) and names. A name that hadn't loaded yet makes another
-- try at the next refresh, up to 5 tries.
local matchers = {}
local function matcher(entry)
    local m = matchers[entry]
    if m and (m.complete or m.tries >= 5) then return m end
    m = { ids = {}, names = {}, complete = true, tries = (m and m.tries or 0) + 1 }
    for _, list in ipairs({ entry.ids or {}, entry.also or {} }) do
        for _, id in ipairs(list) do m.ids[id] = true end
    end
    for _, n in ipairs(entry.english or {}) do m.names[n] = true end
    -- The localised names: one per spell, so the first ID of each rank
    -- list is enough, but which ID starts a spell isn't kept; ask all.
    for id in pairs(m.ids) do
        local n = spellName(id)
        if n then m.names[n] = true else m.complete = false end
    end
    matchers[entry] = m
    return m
end
G.matcher = matcher

local function matches(m, name, id)
    return (id ~= nil and m.ids[id]) or (name ~= nil and m.names[name]) or false
end

-- The label shown for an entry: its spell's name in the client's
-- language, or the entry's own words.
function G.Label(entry)
    if entry.label then return L[entry.label] end
    return spellName(entry.ids[1]) or entry.english[1]
end

local function icon(entry, spellID)
    if entry.kind == "item" then
        return C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(5512) or 134400
    end
    local get = C_Spell and C_Spell.GetSpellTexture
    if get and spellID then
        local ok, tex = pcall(get, spellID)
        if ok and S.Readable(tex) then return tex end
    end
    return 134400
end

local function shapeshifted()
    if not GetShapeshiftForm then return false end
    local ok, form = pcall(GetShapeshiftForm)
    form = ok and S.Number(form) or 0
    return form > 0
end

local HEALTHSTONES = {}
for _, entry in ipairs(ns.Data and ns.Data.healthstone or {}) do HEALTHSTONES[entry[1]] = true end

local function hasHealthstone()
    for id in pairs(Core.ScanBags()) do
        if HEALTHSTONES[id] then return true end
    end
    return false
end

-- A raid member's subgroup (1-8), or nil when unreadable.
local function raidSubgroup(i)
    if not GetRaidRosterInfo then return nil end
    local ok, _, _, sg = pcall(GetRaidRosterInfo, i)
    sg = ok and S.Number(sg) or nil
    if sg and sg >= 1 and sg <= 8 then return sg end
    return nil
end

-- The group's units to check (the player's own buffs come from the shared
-- list): raid1..n in a raid (the player is one of them) by subgroup then
-- index, party1..4 in a party, none alone. Also each one's subgroup (the
-- whole party is subgroup 1; nil when unknown) and the player's.
local function others()
    local list, groups, mine = {}, {}, 1
    if IsInRaid and IsInRaid() then
        mine = nil
        local order = {}
        for i = 1, math.min(40, S.Number(GetNumGroupMembers()) or 0) do
            local u = "raid" .. i
            local sg = raidSubgroup(i)
            if UnitIsUnit and S.Plain(UnitIsUnit(u, "player")) then
                mine = sg
            else
                order[#order + 1] = { u = u, sg = sg, i = i }
            end
        end
        table.sort(order, function(a, b)
            local x, y = a.sg or 9, b.sg or 9
            if x ~= y then return x < y end
            return a.i < b.i
        end)
        for n, o in ipairs(order) do list[n], groups[n] = o.u, o.sg end
    elseif IsInGroup and IsInGroup() then
        for i = 1, 4 do list[i], groups[i] = "party" .. i, 1 end
    end
    return list, groups, mine
end

-- A member whose buffs mean something: there, online, alive and near
-- enough for the client to know their auras. Anything unreadable skips them.
local function checkable(u)
    if not S.Plain(UnitExists(u)) then return false end
    if UnitIsConnected and not S.Plain(UnitIsConnected(u)) then return false end
    if UnitIsDeadOrGhost and S.Plain(UnitIsDeadOrGhost(u)) ~= false then return false end -- secret-ok: Plain
    if UnitIsVisible and not S.Plain(UnitIsVisible(u)) then return false end
    return true
end

-- Does the member use mana? Unknown (secret, missing API) counts as yes.
local NO_MANA = { WARRIOR = true, ROGUE = true }
local function hasMana(u)
    local classFile = S.Plain(select(2, UnitClass(u)))
    if type(classFile) == "string" and NO_MANA[classFile] then return false end
    if UnitPowerMax then
        local max = S.Number(UnitPowerMax(u, 0)) -- 0 = mana
        if max and max <= 0 then return false end
    end
    return true
end
G.hasMana = hasMana

local function unitName(u)
    local n = S.Plain(UnitName(u))
    return type(n) == "string" and n or u
end

-- The member's class file name, or nil when it can't be read.
local function classOf(u)
    local c = S.Plain(select(2, UnitClass(u)))
    return type(c) == "string" and c or nil
end

-- The name form PallyPower keys per-player assignments by: the full name
-- (GetUnitName(unit, true); "First Last" on WoW Forever), else UnitName.
local function fullName(u)
    local get = _G.GetUnitName
    if get then
        local ok, n = pcall(get, u, true)
        n = ok and S.Plain(n) or nil
        if type(n) == "string" and n ~= "" then return n end
    end
    local n = S.Plain(UnitName(u))
    return type(n) == "string" and n ~= "" and n or nil
end

-- Larder follows PallyPower only while another paladin is in the group or
-- raid: PallyPower keeps its assignments between sessions until they are
-- cleared, so an old raid's would silence a small group. A class that is
-- secret or unknown is not a paladin.
local function otherPaladins()
    local n = 0
    for _, u in ipairs((others())) do
        if classOf(u) == "PALADIN" then n = n + 1 end
    end
    return n
end

-- Does PallyPower have any assignment for this paladin, with another paladin
-- about? Then it decides who gets a blessing from them (read once per
-- refresh); also the number of other paladins. (Larder's own rule applies
-- when PallyPower is missing, has none for this paladin, or this paladin is
-- the only one.)
local function ppManaged()
    local PP = ns.PallyPowerReader
    if not (PP and PP.Present()) then return false, 0 end
    local ok, managed = pcall(PP.Managed)
    if not (ok and managed == true) then return false, 0 end
    local count = otherPaladins()
    return count > 0, count
end

-- With PallyPower managing this paladin: the blessing it has them cast on
-- this member, as its number in BLESSINGS, and whether it is a per-player
-- assignment. Nil, nil, true: nothing for Larder to cast on them (no
-- assignment, a blessing Larder doesn't cast such as Sacrifice or Horn, or
-- one this paladin doesn't know): another paladin's job, left alone.
-- Without PallyPower's say: nil, nil, false (the default rule).
local function assignedFor(u, classFile, managed)
    if not managed then return nil, nil, false end
    classFile = classFile or classOf(u)
    if not classFile then return nil, nil, true end
    local ok, n, per = pcall(ns.PallyPowerReader.Assignment, classFile, fullName(u))
    local b = ok and n and BLESSINGS[n]
    if not b or not (knowsAny(b.ids) or knowsAny(b.also)) then return nil, nil, true end
    return n, per == true, false
end

local function specKey()
    if not ns.ActiveSpec then return nil end
    local _, spec = ns.ActiveSpec()
    return spec
end

-- What's missing right now, as a list of { entry =, label =, icon =,
-- missing = number of members (group buffs), names = { ... }, units = { ... } (parallel to names), subgroups and
-- levels (parallel, nil when unknown), levelUnknown[i] = true (group lines:
-- a member whose level can't be read, skipped by clicks) }; nil when auras
-- can't be read (combat, restricted content). Group lines follow the
-- others, form lines come last.
-- playerClass: the player's class file name (ns.PlayerClass, checked).
function G.Missing(playerClass)
    local entries = G.CLASSES[playerClass or ""]
    if not entries then return {} end
    local buffs = Core.PlayerBuffs()
    if not buffs then return nil end
    local out, group, forms = {}, {}, {}
    local spec = specKey()
    local managed, otherCount = false, 0
    if playerClass == "PALADIN" then managed, otherCount = ppManaged() end
    for _, entry in ipairs(entries) do
        local spell = knowsAny(entry.known or entry.ids)
        if spell and (not entry.specs or entry.specs[spec]) then
            local line = { entry = entry, label = G.Label(entry), icon = icon(entry, spell), missing = 0,
                names = {}, units = {}, subgroups = {}, levels = {}, levelUnknown = {},
                assigned = {}, perPlayer = {}, classes = {}, ppPaladins = managed and otherCount + 1 or nil }
            if entry.kind == "item" then
                if not hasHealthstone() then out[#out + 1] = line end
            elseif entry.kind == "form" then
                if not shapeshifted() then forms[#forms + 1] = line end
            else
                local m, has = matcher(entry), false
                local myBlessing, myPer, myClass, myAlone
                if entry.blessing then
                    myClass = ns.PlayerClass and ns.PlayerClass() or nil
                    myBlessing, myPer, myAlone = assignedFor("player", myClass, managed)
                end
                local pm = myBlessing and matcher(BLESSINGS[myBlessing]) or m -- (the assigned blessing only)
                for _, aura in ipairs(buffs) do
                    if matches(pm, aura.name, aura.spellId) then has = true break end
                end
                if entry.kind == "self" then
                    if not has and not (entry.form and shapeshifted()) then out[#out + 1] = line end
                else
                    if not has and not myAlone and (not entry.mana or hasMana("player")) then
                        line.missing = 1
                        line.names[1] = unitName("player")
                        line.units[1] = "player"
                        line.assigned[1], line.perPlayer[1], line.classes[1] = myBlessing, myPer, myClass
                    end
                    line.m = m
                    group[#group + 1] = line
                end
            end
        end
    end
    -- One walk per member covers every group buff.
    if #group > 0 then
        local units, groups, mine = others()
        local myLevel = S.Number(UnitLevel("player")) -- the player's is always known
        for _, line in ipairs(group) do
            if line.missing > 0 then line.subgroups[1], line.levels[1] = mine, myLevel end
        end
        local found, skip, left = {}, {}, 0
        local blessLine, curM -- the blessing line, and what counts for this member
        for _, line in ipairs(group) do
            if line.entry.blessing then blessLine = line end
        end
        local function visit(name, id)
            for i, line in ipairs(group) do
                if not found[i] and not skip[i] and matches((line == blessLine and curM) or line.m, name, id) then
                    found[i] = true
                    left = left - 1
                end
            end
            return left == 0 -- every group buff found: stop walking
        end
        for n, u in ipairs(units) do
            if checkable(u) then
                for i in pairs(found) do found[i] = nil end
                local mana = hasMana(u)
                local bIdx, bPer, bClass, bAlone
                if blessLine then
                    bClass = classOf(u)
                    bIdx, bPer, bAlone = assignedFor(u, bClass, managed)
                    curM = bIdx and matcher(BLESSINGS[bIdx]) or nil
                end
                left = 0
                for i, line in ipairs(group) do
                    skip[i] = (line.entry.mana and not mana) or (line == blessLine and bAlone) or nil
                    if not skip[i] then left = left + 1 end
                end
                if left > 0 and Core.EachUnitBuff(u, visit) then
                    local level = S.Number(UnitLevel(u))
                    if level and level <= 0 then level = nil end
                    for i, line in ipairs(group) do
                        if not found[i] and not skip[i] then
                            line.missing = line.missing + 1
                            local k = #line.names + 1
                            line.names[k], line.units[k] = unitName(u), u
                            line.subgroups[k], line.levels[k] = groups[n], level
                            line.levelUnknown[k] = level == nil or nil
                            if line == blessLine then line.assigned[k], line.perPlayer[k], line.classes[k] = bIdx, bPer, bClass end
                        end
                    end
                end
            end
        end
        for _, line in ipairs(group) do
            line.m = nil
            if line.missing > 0 then out[#out + 1] = line end
        end
    end
    for _, line in ipairs(forms) do out[#out + 1] = line end
    return out
end

-- One line of text for a missing entry.
function G.LineText(line)
    local kind = line.entry.kind
    if kind == "group" then
        return L["%s (%d missing)"]:format(line.label, line.missing)
    elseif kind == "item" then
        return L["No healthstone in your bags"]
    end
    return L["%s is not on"]:format(line.label)
end

---------------------------------------------------------------------------
-- The next cast (no frames, no marks set: reads only)
---------------------------------------------------------------------------

-- Who was just buffed or just tried (a failed cast), per entry and unit,
-- until a time (GetTime()). Set only by the cast events below. A buffed
-- member is left out of the next clicks for a few seconds (the aura
-- refresh follows). A member whose cast failed (out of range, out of line
-- of sight, interrupted) is skipped for up to 30 s while anyone else (in
-- this line or a later one) can be offered; see G.NextCast. A cast that
-- landed, a roster change or the time running out clears the mark.
local MARKS = { done = 3, tried = 30 }
local marks = { done = {}, tried = {}, order = {} } -- order: when each tried mark was set (a counter)
local triedCounter = 0
local function marked(kind, entry, u)
    local t = marks[kind][entry]
    local untilTime = t and t[u]
    return untilTime ~= nil and untilTime > GetTime()
end
local function mark(kind, entry, u)
    marks[kind][entry] = marks[kind][entry] or {}
    marks[kind][entry][u] = GetTime() + MARKS[kind]
    if kind == "tried" then
        triedCounter = triedCounter + 1
        marks.order[entry] = marks.order[entry] or {}
        marks.order[entry][u] = triedCounter
    end
end
local function unmark(kind, entry, u)
    if marks[kind][entry] then marks[kind][entry][u] = nil end
end

local function fits(rank, level)
    return rank.level == nil or level == nil or rank.level - 10 <= level
end

local function hasReagent(item)
    return item == nil or (Core.ScanBags()[item] or 0) >= 1
end

-- Unknown or secret counts as usable: the click tries.
local function usable(id)
    local f = C_Spell and C_Spell.IsSpellUsable
    if not f then return true end
    local ok, v = pcall(f, id)
    if not ok then return true end
    return S.Plain(v) ~= false
end

-- In range for this spell: the spell's own range, else the interact
-- distance; still unknown counts as out of range.
local function inRange(id, u)
    local r
    if C_Spell and C_Spell.IsSpellInRange then
        local ok, v = pcall(C_Spell.IsSpellInRange, id, u)
        if ok then r = S.Plain(v) end
    elseif IsSpellInRange then
        local name = spellName(id)
        if name then
            local ok, v = pcall(IsSpellInRange, name, u)
            if ok then r = S.Plain(v) end
        end
    end
    if r == nil and CheckInteractDistance then
        local ok, v = pcall(CheckInteractDistance, u, 4)
        if ok then r = S.Plain(v) end
    end
    return r == true or r == 1
end

local function forWho(who, u)
    if who == "mana" then return hasMana(u) end
    if who == "nomana" then return not hasMana(u) end
    return true
end

-- The spell for one target: the first spell line that fits them (who,
-- spec, reagent) with a known rank their level allows and that isn't
-- reported unusable; its highest such rank. level nil: no limit. Returns
-- spellID, rank (nil for a norank line).
local function pick(entry, u, level, spec)
    for _, spells in ipairs(entry.cast or {}) do
        if (not spells.spec or spells.spec == spec) and forWho(spells.who, u) and hasReagent(spells.reagent) then
            for r = #spells, 1, -1 do
                local rank = spells[r]
                if fits(rank, level) and knows(rank.id) then
                    if usable(rank.id) then return rank.id, not spells.norank and r or nil end
                    break -- unusable: the next line
                end
            end
        end
    end
    return nil
end

-- The group version for a subgroup whose lowest missing member is `low`.
local function pickGroup(entry, low)
    local list = entry.group
    for r = #list, 1, -1 do
        local g = list[r]
        if fits(g, low) and knows(g.id) then
            if hasReagent(g.reagent) and usable(g.id) then return g.id, r end
            -- a lower rank may still have its reagent
        end
    end
    return nil
end

-- Members just buffed are skipped. A member whose cast failed (tried) can
-- still be offered, but only when nobody else can: `offer` returns true for
-- an untried member (return it now) and otherwise only notes the oldest
-- tried one in `best`.
local function skipped(entry, u)
    return marked("done", entry, u)
end
local function offer(best, entry, u, a, b, c, d, e, f, g)
    if not marked("tried", entry, u) then return true end
    local o = marks.order[entry] and marks.order[entry][u] or 0
    if not best.order or o < best.order then
        best.order, best.v = o, { a, b, c, d, e, f, g }
    end
    return false
end

-- The paladin's next blessing: for each member missing one (in the order
-- G.Missing lists them) the blessing PallyPower assigned them, else the
-- default (Kings, Wisdom or Might). A Greater Blessing replaces the normal
-- one when this paladin knows it, has a Symbol of Kings, the member has no
-- per-player assignment, and two or more members of their class miss the
-- same blessing (the cast buffs the whole class). Returns what NextCast
-- does, and as a 7th value the members a Greater Blessing covers.
local function blessingCast(line, spec, best)
    local entry = line.entry
    local plan = {}
    -- The normal spell and blessing number of member i (false: none).
    local function normalFor(i)
        local c = plan[i]
        if c then return c end
        local u, idx = line.units[i], line.assigned[i]
        local id, rank
        if idx then
            id, rank = pick(BLESSINGS[idx], u, line.levels[i], spec)
        else
            id, rank = pick(entry, u, line.levels[i], spec)
            idx = id and BLESSING_OF[id] or nil
        end
        c = { id = id, rank = rank, idx = idx }
        plan[i] = c
        return c
    end
    -- The members one Greater Blessing for member i would cover.
    local function coverage(i, idx)
        local class, members, low = line.classes[i], {}, nil
        if not class then return members end
        for j, u in ipairs(line.units) do
            if line.classes[j] == class and not line.levelUnknown[j] and not line.perPlayer[j]
                and not marked("done", entry, u) and normalFor(j).idx == idx then
                members[#members + 1] = u
                local lv = line.levels[j]
                if lv and (not low or lv < low) then low = lv end
            end
        end
        return members, low
    end
    for i, u in ipairs(line.units) do
        if not line.levelUnknown[i] and not skipped(entry, u) then
            local c = normalFor(i)
            if c.id then
                local id, rank, members = c.id, c.rank, nil
                if c.idx and not line.perPlayer[i] then
                    local covered, low = coverage(i, c.idx)
                    if #covered >= 2 and hasReagent(SYMBOL_OF_KINGS) then
                        local list = BLESSINGS[c.idx].greaterRanks
                        for r = #list, 1, -1 do
                            if fits(list[r], low) and knows(list[r].id) and usable(list[r].id) then
                                id, rank, members = list[r].id, #list > 1 and r or nil, covered
                                break
                            end
                        end
                    end
                end
                if (u == "player" or inRange(id, u)) and offer(best, entry, u, id, u, line, rank, nil, nil, members) then
                    return id, u, line, rank, nil, nil, members
                end
            end
        end
    end
    return nil
end

local function scan(lines, spec, best)
    for _, line in ipairs(lines or {}) do
        local entry = line.entry
        if entry.kind == "group" then
            if entry.blessing then
                local a, b, c, d, e, f, g = blessingCast(line, spec, best)
                if a then return a, b, c, d, e, f, g end
            else
                if entry.group then
                    local bySub = {}
                    for i, u in ipairs(line.units) do
                        local sg = line.subgroups[i]
                        if sg and not line.levelUnknown[i] and not marked("done", entry, u) then
                            bySub[sg] = bySub[sg] or {}
                            table.insert(bySub[sg], i)
                        end
                    end
                    for sg = 1, 8 do
                        local list = bySub[sg]
                        if list and #list >= 3 then
                            local low
                            for _, i in ipairs(list) do
                                local lv = line.levels[i]
                                if lv and (not low or lv < low) then low = lv end
                            end
                            local id, rank = pickGroup(entry, low)
                            if id then
                                for _, i in ipairs(list) do
                                    local u = line.units[i]
                                    if not skipped(entry, u) and (u == "player" or inRange(id, u))
                                        and offer(best, entry, u, id, u, line, rank, sg, #list) then
                                        return id, u, line, rank, sg, #list
                                    end
                                end
                            end
                        end
                    end
                end
                for i, u in ipairs(line.units) do
                    if not line.levelUnknown[i] and not skipped(entry, u) then
                        local id, rank = pick(entry, u, line.levels[i], spec)
                        if id and (u == "player" or inRange(id, u)) and offer(best, entry, u, id, u, line, rank) then
                            return id, u, line, rank
                        end
                    end
                end
            end
        elseif not skipped(entry, "player") then
            local id, rank = pick(entry, "player", nil, spec)
            if id and offer(best, entry, "player", id, "player", line, rank) then return id, "player", line, rank end
        end
    end
    return nil
end

-- What the next click casts, from the lines the last refresh kept:
-- spellID, unit, line, rank, subgroup, count, members; or nil. subgroup and
-- count only for a group spell (count: the missing members of that subgroup
-- that counted toward its 3 or more); members only for a Greater Blessing
-- (the units it covers). Reads only, sets nothing.
-- A member whose cast failed is skipped (for any line's cast on them, for up
-- to 30 s) while something else can be cast: another member, or a later
-- line. Only when nothing else can be offered does the oldest failure come
-- back (one pass: the castable tried member with the smallest mark order),
-- so the scan never repeats one failure and blocks the rest.
function G.NextCast(lines)
    local best = {}
    local a, b, c, d, e, f, g = scan(lines, specKey(), best)
    if a == nil and best.v then return unpack(best.v, 1, 7) end
    return a, b, c, d, e, f, g
end

---------------------------------------------------------------------------
-- The box
---------------------------------------------------------------------------


local box
local ROW, WIDTH, MAX_ROWS = 18, 230, 6
local LEFT, GAP, RIGHT, PAD = 9, 6, 12, 6
local HOVER = 0.6 -- the hover tint's alpha
local last -- the lines shown, for the tooltip, the clicks and /larder status
local greyed = false -- the combat colours (PLAYER_REGEN_DISABLED until ENABLED)
local pending -- what the last click armed: { spell =, entry =, unit =, units = }
local clickedAt -- GetTime() of the last click that armed something (see UI_ERROR_MESSAGE below)
local press -- what the click's down half armed: { spell =, unit = }
local dragging = false -- a right-drag started and not yet stopped
-- Set by GROUP_ROSTER_UPDATE (in combat too), cleared once G.Missing has
-- run again: until then the last lines' unit tokens may name someone else.
local rosterChanged = false

local function on()
    local db = ns.GetDB and ns.GetDB()
    return db and db.groupBuffs == true
end

local function rgb(token)
    local r, g, b = ns.UI.color(token)
    return r, g, b
end

-- The spell's name, with its rank when it has one.
local function castName(id, rank, line)
    local name = spellName(id) or line.label
    if rank then return L["%s (Rank %d)"]:format(name, rank) end
    return name
end

-- The name G.Missing gave the unit.
local function whoName(line, unit)
    for i, u in ipairs(line.units) do
        if u == unit then return line.names[i] end
    end
    return unitName(unit)
end

-- The tooltip. Out of combat it says what the next click casts (read
-- now, from the last refresh's lines); in combat it reads nothing.
local function ShowTooltip(button)
    local UI = ns.UI
    GameTooltip:SetOwner(button, "ANCHOR_BOTTOM")
    GameTooltip:SetText(L["Larder: missing buffs"])
    if greyed or InCombatLockdown() then
        local r, g, b = rgb(UI.WARN)
        GameTooltip:AddLine(L["Clicks are off in combat. The list is from before combat."], r, g, b, true)
    elseif rosterChanged then
        local r, g, b = rgb(UI.MUTED)
        GameTooltip:AddLine(L["Next click: nothing. The group just changed."], r, g, b, true)
    else
        local spell, unit, line, rank, subgroup, count, members = G.NextCast(last)
        if spell then
            local name = castName(spell, rank, line)
            local text
            if members then
                text = L["Next click: %s on %s, covering their class (%d missing)."]:format(name, whoName(line, unit), #members)
            elseif subgroup then
                text = L["Next click: %s on group %d (%d missing)."]:format(name, subgroup, count)
            elseif line.entry.kind == "item" or line.entry.kind == "form" then
                text = L["Next click: %s"]:format(name)
            elseif unit == "player" then
                text = L["Next click: %s on you."]:format(name)
            else
                text = L["Next click: %s on %s"]:format(name, whoName(line, unit))
            end
            local r, g, b = rgb(UI.ACCENT_HI)
            GameTooltip:AddLine(text, r, g, b, true)
            if line.entry.blessing and ns.PallyPowerReader and ns.PallyPowerReader.Present() then
                -- Where the choice came from (only with PallyPower loaded).
                local k = 1
                for i, u in ipairs(line.units) do
                    if u == unit then k = i break end
                end
                r, g, b = rgb(UI.MUTED)
                if line.assigned[k] then
                    GameTooltip:AddLine(line.perPlayer[k] and L["The blessing is assigned to this player by PallyPower."]
                        or L["The blessing is assigned by PallyPower."], r, g, b, true)
                else
                    GameTooltip:AddLine(L["The blessing is Larder's default (no other paladin, or no PallyPower assignment)."], r, g, b, true)
                end
                if line.ppPaladins then
                    GameTooltip:AddLine(L["Following PallyPower (%d paladins)."]:format(line.ppPaladins), r, g, b, true)
                end
            end
        else
            local r, g, b = rgb(UI.MUTED)
            GameTooltip:AddLine(L["Next click: nothing. Everyone missing a buff is out of range, too far below the spell's level, or was just tried."], r, g, b, true)
        end
    end
    local unknown = false
    for _, line in ipairs(rosterChanged and {} or last or {}) do -- names nobody until refreshed
        if line.entry.kind == "group" then
            local names = {}
            for i = 1, math.min(8, #line.names) do
                names[i] = line.names[i]
                if line.levelUnknown and line.levelUnknown[i] then
                    names[i] = names[i] .. L[" (level unknown)"]
                    unknown = true
                end
            end
            local more = #line.names > 8 and L[" and %d more"]:format(#line.names - 8) or ""
            local r, g, b = rgb(UI.INK)
            GameTooltip:AddLine(("%s: %s%s"):format(line.label, table.concat(names, ", "), more), r, g, b, true)
        end
    end
    local r, g, b = rgb(UI.MUTED)
    if unknown then
        GameTooltip:AddLine(L["Clicks skip members whose level is unknown."], r, g, b, true)
    end
    if greyed or InCombatLockdown() then
        GameTooltip:AddLine(L["Left-click: cast the next buff. Right-drag: move. Turn off with /larder groupbuffs off."], r, g, b, true)
    else
        GameTooltip:AddLine(L["Left-click: cast the next buff. Right-drag: move. In combat it is greyed and clicks go through it. Turn off with /larder groupbuffs off."], r, g, b, true)
    end
    GameTooltip:Show()
end

-- The tooltip again after a cast's result, only while it is up.
local function Retip()
    local button = box and box.button
    if button and GameTooltip.IsOwned and GameTooltip:IsOwned(button) then ShowTooltip(button) end
end

local function Hide()
    if box then box:Hide() end
end

-- The rows' colours: normal, or greyed in combat. Colours only (regions),
-- so this is safe in combat.
local function Paint(f)
    local UI = ns.UI
    for _, row in ipairs(f.rows) do
        row.text:SetTextColor(UI.color(greyed and UI.DIM or UI.INK))
        row.icon:SetDesaturated(greyed)
    end
    f.bar:SetColorTexture(UI.color(greyed and UI.LINE2 or UI.ACCENT))
    if greyed then f.tint:SetAlpha(0) end
end

local function SetGreyed(value)
    greyed = value
    if not box then return end
    Paint(box)
    -- The mouse: off while greyed, so clicks go through to the world.
    -- Only the secure button, and only outside the lockdown (protected).
    if not InCombatLockdown() then box.button:EnableMouse(not value) end
    if value then
        -- OnLeave may not fire once the mouse is off.
        if GameTooltip.IsOwned and GameTooltip:IsOwned(box.button) then GameTooltip:Hide() end
    else
        box.tint:SetAlpha(box.button:IsMouseOver() and HOVER or 0)
    end
end

-- Measured again: at once out of combat, else once combat ends (the box
-- holds a secure button, so its size can't change in combat).
local function FitLater()
    ns.host:RunOutOfCombat(function()
        if box then G.Fit(box, box.rowsShown or 0) end
    end, "groupBuffs.fit")
end

-- Is the global cooldown running? A click during it can't cast ("not ready"),
-- so it arms nothing and a failure then marks nobody. Out of combat the
-- numbers are readable; a secret or missing answer counts as not running.
local GCD_SPELL = 61304
local function onGlobalCooldown()
    local f = C_Spell and C_Spell.GetSpellCooldown
    if not f then return false end
    local ok, cd = pcall(f, GCD_SPELL)
    if not ok or type(cd) ~= "table" then return false end
    local start, duration = S.Number(cd.startTime), S.Number(cd.duration)
    if not start or not duration or start <= 0 or duration <= 0 then return false end
    return start + duration > GetTime()
end

local function Build()
    local UI = ns.UI
    local f = CreateFrame("Frame", nil, UIParent)
    f:SetSize(WIDTH, 30)
    f:SetFrameStrata("MEDIUM")
    f:SetClampedToScreen(true)
    f:SetMovable(true)

    UI.fill(f, "BACKGROUND", UI.BG, 0.92):SetAllPoints()
    -- The hover tint: on the box, just above its fill and below the border,
    -- bar, icons and text. Made once, here; after that only its alpha (and
    -- the theme's colour) change.
    local tint = UI.fill(f, "BACKGROUND", UI.TINT)
    tint:SetDrawLayer("BACKGROUND", 1)
    tint:SetAllPoints(f)
    tint:SetAlpha(0)
    f.tint = tint
    UI.border(f, UI.LINE2)
    local bar = UI.fill(f, "ARTWORK", UI.ACCENT)
    bar:SetPoint("TOPLEFT", 1, -1); bar:SetPoint("BOTTOMLEFT", 1, 1); bar:SetWidth(3)
    f.bar = bar

    -- The click: a secure button over the whole box, no name. Its spell
    -- and unit are set only out of combat (PreClick), cleared after the
    -- click (PostClick); in combat the driver turns it off.
    local button = CreateFrame("Button", nil, f, "SecureActionButtonTemplate")
    button:SetAllPoints(f)
    button:EnableMouse(true)
    button:RegisterForClicks("LeftButtonUp", "LeftButtonDown")
    button:RegisterForDrag("RightButton")
    RegisterAttributeDriver(button, "type", "[combat] none; spell")
    -- PreClick runs on both halves of a click. The down half arms fresh and
    -- remembers what it armed (press); the up half sets the same again, so
    -- a cast's result between the halves changes nothing.
    button:SetScript("PreClick", function(self, _, down)
        if InCombatLockdown() then return end
        if rosterChanged then -- old unit tokens: arm nothing until refreshed
            pending, press = nil, nil
            return
        end
        if not down and press then
            self:SetAttribute("spell", press.spell)
            self:SetAttribute("unit", press.unit)
            clickedAt = GetTime()
            return
        end
        if onGlobalCooldown() then -- it would only fail: nothing armed, nothing marked
            press = nil
            return
        end
        pending, press = nil, nil
        local spell, unit, line, _, subgroup, _, members = G.NextCast(last)
        if not spell then return end -- nothing armed: the click does nothing
        self:SetAttribute("spell", spell)
        self:SetAttribute("unit", unit)
        local units = members or { unit }
        if subgroup then
            units = {}
            for i, u in ipairs(line.units) do
                if line.subgroups[i] == subgroup then units[#units + 1] = u end
            end
        end
        pending = { spell = spell, entry = line.entry, unit = unit, units = units, at = GetTime() }
        press = { spell = spell, unit = unit }
        clickedAt = GetTime()
    end)
    button:SetScript("PostClick", function(self, _, down)
        if not down then press = nil end
        if InCombatLockdown() then return end
        self:SetAttribute("spell", nil)
        self:SetAttribute("unit", nil)
    end)
    button:SetScript("OnDragStart", function()
        if InCombatLockdown() or greyed then return end
        f:StartMoving()
        dragging = true
    end)
    button:SetScript("OnDragStop", function()
        if InCombatLockdown() then
            ns.host:RunOutOfCombat(G.DragDone, "groupBuffs.drag")
        else
            G.DragDone()
        end
    end)
    button:SetScript("OnEnter", function(self)
        if not (greyed or InCombatLockdown()) then f.tint:SetAlpha(HOVER) end
        ShowTooltip(self)
    end)
    button:SetScript("OnLeave", function()
        if not InCombatLockdown() then f.tint:SetAlpha(0) end
        GameTooltip:Hide()
    end)
    f.button = button

    f.rows = {}
    for i = 1, MAX_ROWS do
        local tex = f:CreateTexture(nil, "ARTWORK")
        tex:SetSize(ROW - 2, ROW - 2)
        -- A frame in the world, not a window. Plain font strings styled
        -- here (StyleRows), so a kit refont never puts back a size the box
        -- wasn't measured for.
        local text = f:CreateFontString(nil, "OVERLAY")
        text:SetJustifyH("LEFT")
        text:SetPoint("LEFT", tex, "RIGHT", GAP, 0)
        f.rows[i] = { icon = tex, text = text }
    end
    G.StyleRows(f) -- the font before any text
    ns.ApplyBoxPosition(f, "groupBuffsPos", 170)
    f:Hide()
    return f
end

-- Saved where it was put, and anchored by its centre again (StartMoving
-- leaves a corner), so a box that resizes to its text later grows around
-- where it was put. Out of combat only.
local function SavePosition()
    if not box then return end
    ns.SaveBoxPosition(box, "groupBuffsPos")
    ns.ApplyBoxPosition(box, "groupBuffsPos")
end

-- The end of a drag. Out of combat only; stopping twice does no harm.
function G.DragDone()
    if box then box:StopMovingOrSizing() end
    dragging = false
    SavePosition()
end

-- The rows' font: Fathom's chosen font and frame text size (host:SetFont;
-- the standalone's own font at 12), and their colours (the combat ones in
-- combat).
function G.StyleRows(f)
    for _, row in ipairs(f.rows) do
        ns.host:SetFont(row.text, "body", 12)
    end
    Paint(f)
end

-- The box fits its rows (2026-11-25: with a wider font text ran
-- past the right edge): as wide as the widest line (never narrower than
-- before), each row as tall as its text.
function G.Fit(f, n)
    local widest, y = 0, PAD
    for i = 1, n do
        local row = f.rows[i]
        local h = math.max(ROW, math.ceil((row.text:GetStringHeight() or 0) + 4))
        row.icon:ClearAllPoints()
        row.icon:SetPoint("TOPLEFT", f, "TOPLEFT", LEFT, -(y + math.floor((h - (ROW - 2)) / 2)))
        widest = math.max(widest, row.text:GetStringWidth() or 0)
        y = y + h
    end
    f:SetSize(math.max(WIDTH, math.ceil(LEFT + (ROW - 2) + GAP + widest + RIGHT)), y + PAD)
end

local function Show(lines)
    box = box or Build()
    local n = math.min(#lines, MAX_ROWS)
    for i, row in ipairs(box.rows) do
        local line = lines[i]
        if i <= n then
            row.icon:SetTexture(line.icon)
            row.text:SetText(G.LineText(line))
            row.icon:Show(); row.text:Show()
        else
            row.icon:Hide(); row.text:Hide()
        end
    end
    G.Fit(box, n)
    box.rowsShown = n
    if not box:IsShown() then
        box:Show()
        -- The words again, and measured, in case the font was still
        -- loading (as the No XP buff reminder does).
        C_Timer.After(0.3, function()
            for i = 1, box.rowsShown or 0 do
                local text = box.rows[i].text
                local words = text:GetText()
                text:SetText(""); text:SetText(words)
            end
            FitLater()
        end)
    end
end

-- Why the box is hidden right now, or nil when the checks should run.
local function HiddenBecause()
    if not on() then return L["turned off (/larder groupbuffs on)"] end
    if UnitIsDeadOrGhost("player") then return L["dead"] end
    if UnitOnTaxi and UnitOnTaxi("player") then return L["on a flight path"] end
    return nil
end

local errorShown = false
G.refreshes = 0 -- (tests)

-- Out of combat only: in combat it reads nothing and touches no frame
-- (the box keeps its list, greyed); leaving combat refreshes.
function G.Refresh()
    if InCombatLockdown() then return end
    if greyed then SetGreyed(false) end -- (combat ended while turned off)
    if HiddenBecause() then
        Hide()
        return
    end
    G.refreshes = G.refreshes + 1
    local ok, lines = pcall(G.Missing, ns.PlayerClass and ns.PlayerClass())
    rosterChanged = false -- the lines' unit tokens are current again
    if not ok then
        if not errorShown then
            errorShown = true
            ns.Print(L["the group buff reminder hit an error, please report: %s"]:format(tostring(lines)))
        end
        lines = {}
    end
    if lines == nil then
        -- Unreadable out of combat (restricted content): hide rather than
        -- show a list that may be stale, as the No XP buff reminder does.
        last = nil
        Hide()
        return
    end
    last = lines
    if #lines == 0 then Hide() else Show(lines) end
end

-- At most one walk a second, however many events come.
local queued = false
local function Queue(delay)
    if queued or not on() then return end
    queued = true
    C_Timer.After(delay or 1, function()
        queued = false
        G.Refresh()
    end)
end
G.Queue = Queue

-- The player's own buffs changed (Larder's one UNIT_AURA handler).
Core.OnBuffsChanged(function() Queue() end)

local events = CreateFrame("Frame")
local EVENTS = {
    "GROUP_ROSTER_UPDATE", "PLAYER_REGEN_ENABLED", "PLAYER_REGEN_DISABLED", "READY_CHECK",
    "PLAYER_ENTERING_WORLD", "UPDATE_SHAPESHIFT_FORM", "SPELLS_CHANGED",
    "PLAYER_ALIVE", "PLAYER_UNGHOST", "PLAYER_CONTROL_GAINED", "PLAYER_SPECIALIZATION_CHANGED",
    "CHARACTER_POINTS_CHANGED", "PLAYER_TALENT_UPDATE",
}

-- The class's spells (every rank and group version) whose cast can change
-- what the box shows; any other cast is ignored. Built when turned on.
local castSpells = {}
local function classEntries()
    return G.CLASSES[ns.PlayerClass and ns.PlayerClass() or ""] or {}
end
local function buildCastSpells()
    for k in pairs(castSpells) do castSpells[k] = nil end
    for _, entry in ipairs(classEntries()) do
        for _, list in ipairs({ entry.ids or {}, entry.also or {} }) do
            for _, id in ipairs(list) do castSpells[id] = true end
        end
    end
end
G.castSpells = castSpells -- (tests)

-- The player's casts that failed (out of range, out of line of sight,
-- interrupted). The client may send any of these for a buff that doesn't
-- go off; UI_ERROR_MESSAGE is the fallback (see the handler).
local FAILED = {
    UNIT_SPELLCAST_FAILED = true, UNIT_SPELLCAST_FAILED_QUIET = true, UNIT_SPELLCAST_INTERRUPTED = true,
}
-- A red error line counts as the click's failure only this long after the
-- click, and only while its cast has neither landed nor failed by an event.
local ERROR_WINDOW = 1.5
local PENDING_TTL = 5 -- seconds a click's cast is waited for

events:SetScript("OnEvent", function(_, event, _, _, spellID)
    if event == "GROUP_ROSTER_UPDATE" then
        rosterChanged = true -- in combat too
        marks.tried = {} -- someone left or joined: a new round
    end
    if event == "PLAYER_REGEN_DISABLED" then
        SetGreyed(true) -- greyed, mouse off (before the lockdown); stays where it is
        -- A drag still going: stopped now, just before the lockdown starts,
        -- and saved and anchored again at once (the lockdown is not on yet).
        if dragging and not InCombatLockdown() then
            if box then box:StopMovingOrSizing() end
            dragging = false
            ns.host:RunOutOfCombat(SavePosition, "groupBuffs.drag")
        end
        return
    end
    if event == "PLAYER_REGEN_ENABLED" then SetGreyed(false) end -- before the queued refresh
    if InCombatLockdown() then return end -- leaving combat checks again
    -- A cast long after its click (the same spell from an action bar, say) is
    -- not the click's.
    if pending and GetTime() - pending.at > PENDING_TTL then pending = nil end
    if event == "UI_ERROR_MESSAGE" then
        -- Out of range, line of sight and the like may come as a red error
        -- line alone. It is tied to the click only by time: right after the
        -- click, while its cast has not been answered by an event. The
        -- message itself is never read.
        if not (pending and clickedAt and GetTime() - clickedAt <= ERROR_WINDOW) then return end
        -- The cast's own event may still follow (a landed cast clears the
        -- mark and marks who it covered), so the pending cast stays.
        mark("tried", pending.entry, pending.unit)
        Retip()
    elseif event == "UNIT_SPELLCAST_SUCCEEDED" or FAILED[event] then
        -- Out of combat only (above); a secret ID is no buff of ours.
        local id = S.Number(spellID)
        local ours = pending and id and id == pending.spell
        if ours then
            -- The click's cast: who got it (a group spell: the subgroup, a
            -- Greater Blessing: the class), or who it failed on, is left out
            -- of the next clicks for a while (a failure: behind the others).
            if event == "UNIT_SPELLCAST_SUCCEEDED" then
                for _, u in ipairs(pending.units) do
                    mark("done", pending.entry, u)
                    unmark("tried", pending.entry, u)
                end
            else
                mark("tried", pending.entry, pending.unit)
            end
            pending = nil
            Retip()
        end
        -- A failed cast of the click's spell moves the list on too.
        if FAILED[event] then
            if not ours then return end
        elseif not (id and castSpells[id]) then
            return
        end
    end
    Queue()
end)

-- Events only while the reminder is on.
function G.Apply()
    if on() then
        for _, event in ipairs(EVENTS) do pcall(events.RegisterEvent, events, event) end
        -- Bags matter only to a class with an item entry (a healthstone).
        buildCastSpells()
        for _, entry in ipairs(classEntries()) do
            if entry.kind == "item" then pcall(events.RegisterEvent, events, "BAG_UPDATE_DELAYED") end
        end
        -- The player's casts: buffing the group sends no aura event Larder
        -- listens to (it registers the player's auras only). Failed ones
        -- move the next click on.
        if events.RegisterUnitEvent then
            pcall(events.RegisterUnitEvent, events, "UNIT_SPELLCAST_SUCCEEDED", "player")
            for event in pairs(FAILED) do pcall(events.RegisterUnitEvent, events, event, "player") end
        end
        pcall(events.RegisterEvent, events, "UI_ERROR_MESSAGE")
        Queue(0.2)
    else
        events:UnregisterAllEvents()
        ns.host:RunOutOfCombat(Hide, "groupBuffs.box")
    end
end

-- Fathom's fonts or text size changed (applied with the theme; the
-- standalone never fires this): the new font (in combat with the combat
-- colours), then measured again once out of combat.
ns.host:On("THEME_CHANGED", function()
    if not box then return end
    G.StyleRows(box)
    for _, row in ipairs(box.rows) do
        local words = row.text:GetText()
        row.text:SetText(""); row.text:SetText(words)
    end
    FitLater()
end)

function G.SetEnabled(value)
    ns.GetDB().groupBuffs = value and true or false
    G.Apply()
end

-- One line for /larder status.
function G.Status()
    local why = HiddenBecause()
    if why then return L["Group buff reminder: hidden, %s."]:format(why) end
    if not last or #last == 0 then return L["Group buff reminder: nothing missing."] end
    local parts = {}
    for i, line in ipairs(last) do parts[i] = G.LineText(line) end
    return L["Group buff reminder: %s."]:format(table.concat(parts, "; "))
end

G.GetFrame = function() return box end
G.GetButton = function() return box and box.button end
G.events = events -- (tests)
G.marks = marks -- (tests)
