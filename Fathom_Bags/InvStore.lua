-- Fathom_Bags: what every character carries, kept for the All characters
-- window (InvWindow.lua), for the bag window's gold tooltip (Window.lua) and
-- for the core's item counts (Fathom/Inventory.lua, read by Fathom_Tooltip). One account-wide saved variable of its own,
-- FathomInventoryDB, never FathomDB:
--
--   FathomInventoryDB = { version = 1, chars = { [guid] = C }, warband = W|nil }
--   C = { name, realm, realmDisplay, class, faction, money, updated,
--         bags = Items, bank = Items|nil, bankUpdated }
--         (realm: normalized, no spaces or hyphens, the key compared;
--          realmDisplay: readable, optional; bank nil: never at a banker)
--   W = { updated, items = Items }          (the warband bank, stored once)
--   Items = { [itemID] = count }            (IDs and whole counts only)
--
-- Read-only: only the game's container, money and unit APIs are read, every
-- value through ns.plain; a secret or missing value skips that slot, and
-- nothing secret is stored. No secure frame, no field on a game frame.
-- Snapshots wait until combat ends (the performance budget). The bags are
-- read at login, after a burst of bag changes (BAG_UPDATE_DELAYED, once a
-- second at most), when money changes and at logout; the bank only while
-- the character is at a banker (when it opens, and on its slot events), and
-- the warband bank only where the game says this character can use it.
-- Snapshots are taken whether or not Fathom's bag window is in use.
--
-- A file with a newer version (a later Fathom) is read, checked, and never
-- written back.

local _, ns = ...
local host = ns.host

local Store = {}
ns.InvStore = Store

Store.VERSION = 1
Store.MAX_CHARS = 100
Store.MAX_ITEMS = 2000
Store.MAX_COUNT = 1000000
Store.DELAY = 1 -- seconds: one snapshot for a burst of bag events

local data      -- the checked file (the saved variable itself, unless newer)
local newer = false
local gen = 0
local plain = ns.plain

---------------------------------------------------------------------------
-- The check on load
---------------------------------------------------------------------------

local function finite(v)
    return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end

-- Items: number keys (whole, above 0) to whole counts, floored and at most
-- MAX_COUNT; a count below 1 drops the entry, as does anything else bad;
-- at most MAX_ITEMS, the lowest IDs kept.
local function checkItems(t)
    local out = {}
    if type(t) ~= "table" then return out end
    local ids = {}
    for k, v in pairs(t) do
        if finite(k) and k > 0 and k == math.floor(k) and finite(v) and math.floor(v) >= 1 then
            ids[#ids + 1] = k
        end
    end
    table.sort(ids)
    for i = 1, math.min(#ids, Store.MAX_ITEMS) do
        local id = ids[i]
        out[id] = math.min(Store.MAX_COUNT, math.floor(t[id]))
    end
    return out
end
Store.CheckItems = checkItems

local function str(v) return type(v) == "string" and v or nil end
local function time0(v) return finite(v) and v or 0 end
-- A name, realm or class shown in the window and tooltips: a string of at
-- most 64 characters, else nil, with every "|" taken out (no colour codes,
-- textures or links from a hand-edited file). nil when nothing is left.
local function text(v)
    if type(v) ~= "string" or #v > 64 then return nil end
    v = v:gsub("|", "")
    return v ~= "" and v or nil
end

local function checkChar(c)
    if type(c) ~= "table" then return nil end
    local name, realm = text(c.name), text(c.realm)
    if not name or not realm then return nil end
    local out = {
        name = name, realm = realm, realmDisplay = text(c.realmDisplay),
        class = text(c.class), faction = str(c.faction),
        money = finite(c.money) and c.money >= 0 and math.floor(c.money) or nil,
        updated = time0(c.updated),
        bags = checkItems(c.bags),
    }
    if type(c.bank) == "table" then
        out.bank = checkItems(c.bank)
        out.bankUpdated = time0(c.bankUpdated)
    end
    return out
end

-- Drop the oldest characters (by updated) above MAX_CHARS; keep: a GUID
-- never dropped (the current character).
local function trim(chars, keep)
    local list = {}
    for guid in pairs(chars) do list[#list + 1] = guid end
    if #list <= Store.MAX_CHARS then return end
    table.sort(list, function(a, b)
        if a == keep then return true end
        if b == keep then return false end
        local ua, ub = chars[a].updated or 0, chars[b].updated or 0
        if ua ~= ub then return ua > ub end
        return a < b
    end)
    for i = Store.MAX_CHARS + 1, #list do chars[list[i]] = nil end
end

-- A clean copy of a saved file (any value), and whether it is newer than
-- this code. Bad parts are reset, never raised.
function Store.Check(raw)
    if type(raw) ~= "table" then raw = {} end
    local isNewer = finite(raw.version) and raw.version > Store.VERSION
    local out = { version = isNewer and raw.version or Store.VERSION, chars = {} }
    if type(raw.chars) == "table" then
        for guid, c in pairs(raw.chars) do
            if type(guid) == "string" and guid ~= "" then out.chars[guid] = checkChar(c) end
        end
    end
    trim(out.chars)
    if type(raw.warband) == "table" then
        out.warband = { updated = time0(raw.warband.updated), items = checkItems(raw.warband.items) }
    end
    return out, isNewer
end

-- Read and check the saved variable (raw: a table to use instead, for
-- tests), and become the core's source of item counts. A newer file is
-- kept as it was and only read.
function Store.Load(raw)
    if raw == nil then raw = _G.FathomInventoryDB end
    data, newer = Store.Check(raw)
    if not newer then _G.FathomInventoryDB = data end
    gen = gen + 1
    local Inventory = Fathom.Inventory
    if Inventory and Inventory.SetSource then
        Inventory.SetSource({ Counts = Store.Counts, Generation = Store.Generation })
    end
    return data
end

---------------------------------------------------------------------------
-- Snapshots
---------------------------------------------------------------------------

local function wrote()
    gen = gen + 1
    if Store.onChange then Store.onChange() end
end

function Store.CurrentGUID()
    local f = Fathom.AddonCharacter
    local guid = f and plain(f()) or nil
    return type(guid) == "string" and guid ~= "" and guid or nil
end

-- The readable realm ("Argent Dawn"), or nil when it cannot be read.
local function readableRealm()
    local get = _G.GetRealmName
    local realm = type(get) == "function" and plain(get()) or nil
    return type(realm) == "string" and realm ~= "" and realm or nil
end

-- The normalized realm ("ArgentDawn"): the key realms are compared by.
local function realmName()
    local realm
    if type(GetNormalizedRealmName) == "function" then realm = plain(GetNormalizedRealmName()) end
    if type(realm) ~= "string" or realm == "" then
        realm = readableRealm()
        realm = realm and (realm:gsub("[%s%-]", "")) or nil
    end
    if (type(realm) ~= "string" or realm == "") and type(UnitFullName) == "function" then
        realm = plain((select(2, UnitFullName("player"))))
    end
    return type(realm) == "string" and realm or ""
end

-- The money the game reports now, in copper: plain, finite, not negative,
-- whole. nil when it cannot be read. Independent of the character's name.
function Store.LiveMoney()
    local money = type(GetMoney) == "function" and plain(GetMoney()) or nil
    return finite(money) and money >= 0 and math.floor(money) or nil
end

-- The character as the game reports it now, as the entry current() would
-- make but not stored anywhere: { name, class, realm, realmDisplay, money },
-- or nil when the name is not readable. For a reader whose own character is
-- missing from the store (a newer file; a first login in combat).
function Store.Identity()
    local name = text(plain(UnitName("player")))
    if not name or name == "" then return nil end
    return {
        name = name,
        class = text(plain((select(2, UnitClass("player"))))),
        realm = text(realmName()) or "",
        realmDisplay = text(readableRealm()),
        money = Store.LiveMoney(),
    }
end

-- Add the items of these bags to out. Returns the slots read (0: the
-- bags are not there, or not loaded yet).
local function readBags(ids, out, n)
    local slots = 0
    for _, bag in ipairs(ids) do
        local size = plain(C_Container.GetContainerNumSlots(bag))
        size = type(size) == "number" and size or 0
        for slot = 1, size do
            local info = plain(C_Container.GetContainerItemInfo(bag, slot))
            if type(info) == "table" then
                local id, count = plain(info.itemID), plain(info.stackCount)
                if finite(id) and id > 0 and finite(count) and count > 0 then
                    id = math.floor(id)
                    if out[id] then
                        out[id] = math.min(Store.MAX_COUNT, out[id] + math.floor(count))
                    elseif n < Store.MAX_ITEMS then
                        out[id] = math.min(Store.MAX_COUNT, math.floor(count))
                        n = n + 1
                    end
                end
            end
        end
        slots = slots + size
    end
    return slots, n
end

-- This character's entry, made or refreshed (name, realm, class, faction,
-- money). nil when the file is newer or the character is not known yet.
local function current()
    if not data or newer then return nil end
    local guid = Store.CurrentGUID()
    local id = Store.Identity()
    if not guid or not id then return nil end
    local c = data.chars[guid]
    if not c then
        c = { bags = {} }
        data.chars[guid] = c
    end
    c.name, c.realm, c.realmDisplay = id.name, id.realm, id.realmDisplay
    c.class = id.class or c.class
    local factionOf = _G.UnitFactionGroup
    local faction = type(factionOf) == "function" and plain((factionOf("player"))) or nil
    c.faction = type(faction) == "string" and faction or c.faction
    if id.money then c.money = id.money end
    c.updated = time()
    trim(data.chars, guid)
    return c
end

-- The bags and money now. Returns true when written. Bags that read as no
-- slots at all (not loaded yet at login, or gone at logout) leave the last
-- snapshot as it was. quiet: the caller reports the write (wrote()).
function Store.Snapshot(quiet)
    if not data or newer then return false end
    local items = {}
    local slots = readBags((ns.BagIDs()), items, 0)
    local c = current()
    if not c then return false end
    if slots > 0 then c.bags = items end
    if not quiet then wrote() end
    return true
end

local function canUseWarband()
    if not (C_Bank and C_Bank.CanUseBank) then return false end
    if not ns.EnumValue("BagIndex", "AccountBankTab_1") then return false end
    return plain(C_Bank.CanUseBank(ns.BankType("account"))) == true
end

-- The bank now (and the warband bank, where usable): only at a banker.
-- Returns true when written. The character bank is written only where the
-- game does not say it cannot be used and its bags read as some slots: at
-- a warband-only banker, or before the tabs load, the last snapshot stays.
-- quiet: the caller reports the write (wrote()).
function Store.SnapshotBank(quiet)
    if not data or newer or not (ns.Bank and ns.Bank.atBanker) then return false end
    local c = current()
    if not c then return false end
    if ns.Bank.CanUse("character") then
        local items = {}
        local slots = readBags(ns.Bank.BagIDs("character"), items, 0)
        if slots > 0 then c.bank, c.bankUpdated = items, time() end
    end
    if canUseWarband() then
        local w = {}
        readBags(ns.Bank.BagIDs("account"), w, 0)
        data.warband = { updated = time(), items = w }
    end
    if not quiet then wrote() end
    return true
end

-- Drop a character (not the one being played). Returns true when dropped.
function Store.Forget(guid)
    if not data or newer or type(guid) ~= "string" then return false end
    if guid == Store.CurrentGUID() or not data.chars[guid] then return false end
    data.chars[guid] = nil
    wrote()
    return true
end

---------------------------------------------------------------------------
-- Reading (Fathom.Inventory's source, and the window)
---------------------------------------------------------------------------

-- A new list of { name, realm, realmDisplay, class, bags, bank, isCurrent } per character
-- holding the item, and the warband bank's count or nil.
function Store.Counts(itemID)
    local list = {}
    itemID = tonumber(itemID)
    if not data or not itemID then return list, nil end
    local me = Store.CurrentGUID()
    for guid, c in pairs(data.chars) do
        local b = c.bags[itemID] or 0
        local k = c.bank and c.bank[itemID] or 0
        if b + k > 0 then
            list[#list + 1] = {
                name = c.name, realm = c.realm, realmDisplay = c.realmDisplay, class = c.class,
                bags = b, bank = k, isCurrent = guid == me,
            }
        end
    end
    local w = data.warband and data.warband.items[itemID]
    return list, w
end

function Store.Generation() return gen end
function Store.Chars() return data and data.chars or {} end
function Store.Warband() return data and data.warband or nil end
function Store.IsNewer() return newer end
function Store.Data() return data end

---------------------------------------------------------------------------
-- When
---------------------------------------------------------------------------

local pending, bankWanted = false, false

-- One write (one generation, one onChange) for the bags and the bank.
local function run()
    local any = Store.Snapshot(true)
    if bankWanted then
        bankWanted = false
        any = Store.SnapshotBank(true) or any
    end
    if any then wrote() end
end

-- One snapshot, a second after the first of a burst, out of combat.
function Store.Schedule(bank)
    if bank then bankWanted = true end
    if pending then return end
    pending = true
    C_Timer.After(Store.DELAY, function()
        pending = false
        host:RunOutOfCombat(run, "inventory")
    end)
end

-- The bank opened (Bank.lua): read it now, out of combat.
function Store.OnBankOpen()
    host:RunOutOfCombat(Store.SnapshotBank, "inventoryBank")
end

-- A bank slot event (Bank.lua): read the bank again, throttled. At the
-- banker only; checked again when it runs.
function Store.OnBankChanged()
    if ns.Bank.atBanker then Store.Schedule(true) end
end

local events = CreateFrame("Frame")
pcall(events.RegisterEvent, events, "BAG_UPDATE_DELAYED")
pcall(events.RegisterEvent, events, "PLAYER_MONEY")
events:SetScript("OnEvent", function()
    if not data then return end
    -- A bank tab is a bag too: what moves in or out of it at the banker
    -- comes as BAG_UPDATE, then this.
    Store.Schedule(ns.Bank.atBanker)
end)

host:OnLoaded(function()
    Store.Load()
    host:OnReady(function() host:RunOutOfCombat(Store.Snapshot, "inventory") end)
end)
host:OnLogout(function() Store.Snapshot() end)
