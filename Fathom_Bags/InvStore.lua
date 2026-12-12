-- Fathom_Bags: what every character carries, kept for the All characters
-- window (InvWindow.lua), for the bag window's gold tooltip (Window.lua) and
-- for the core's item counts (Fathom/Inventory.lua, read by Fathom_Tooltip). One account-wide saved variable of its own,
-- FathomInventoryDB, never FathomDB:
--
--   FathomInventoryDB = { version = 1, chars = { [guid] = C }, warband = W|nil }
--   C = { name, realm, realmDisplay, class, faction, money, updated,
--         bags = Items, bank = Items|nil, bankUpdated }
--         (name: required, the full name where characters have a surname;
--          realm: optional, normalized, no spaces or hyphens, nil on the
--          Forever client, which has no realm name (an old entry may hold a
--          surname there; readers ignore it on that client);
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
Store.MAX_MONEY = 1e13 -- copper; a larger saved value is clamped to this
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

local function time0(v) return finite(v) and v or 0 end
-- A name, realm, class or faction shown in the window and tooltips: a string
-- of at most 64 characters, else nil, with every "|" and control character
-- taken out (no colour codes, textures, links or line breaks from a
-- hand-edited file). nil when nothing is left.
local function text(v)
    if type(v) ~= "string" or #v > 64 then return nil end
    v = v:gsub("[|%c]", "")
    return v ~= "" and v or nil
end

local function checkChar(c)
    if type(c) ~= "table" then return nil end
    local name, realm = text(c.name), text(c.realm)
    if not name then return nil end
    local out = {
        name = name, realm = realm, realmDisplay = text(c.realmDisplay),
        class = text(c.class), faction = text(c.faction),
        money = finite(c.money) and c.money >= 0 and math.min(Store.MAX_MONEY, math.floor(c.money)) or nil,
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

-- True on a client where a character has a first name and a surname (the
-- Forever client): the interface number is below 20000 and the game gives
-- no realm name (an out-of-date addon on Classic Era is not taken for it).
-- UnitName's second value is then the surname, not a realm. A realm name
-- reading "" or nil, or a missing function, counts as empty. Worked out
-- once and kept only when both realm names were plain (readable) reads; a
-- secret one counts as empty for that call but is not kept, nor is an
-- unreadable interface number.
local surnameClient
function Store.SurnameClient()
    if surnameClient ~= nil then return surnameClient end
    local get = _G.GetBuildInfo
    if type(get) ~= "function" then return false end
    local _, _, _, iface = get()
    iface = plain(iface)
    if type(iface) ~= "number" then return false end
    local result, readable = false, true
    if iface < 20000 then
        result = true
        for _, name in ipairs({ "GetNormalizedRealmName", "GetRealmName" }) do
            local f = _G[name]
            if type(f) == "function" then
                local raw = f()
                if Fathom.Secret.IsSecret(raw) then
                    readable = false
                elseif raw ~= nil and raw ~= "" then
                    result = false
                end
            end
        end
    end
    if readable then surnameClient = result end
    return result
end

local function plainString(v)
    v = plain(v)
    return type(v) == "string" and v ~= "" and v or nil
end

-- The character's name: first name, and on a surname client the surname too
-- ("First Surname"). nil when the first name cannot be read. The second
-- value is true when no surname was found and a read of it was secret (not
-- merely empty).
function Store.PlayerName()
    local first = plainString((UnitName("player")))
    if not first then return nil end
    if not Store.SurnameClient() then return text(first), false end
    local hidden = false
    local function read(v)
        if Fathom.Secret.IsSecret(v) then hidden = true end
        return plainString(v)
    end
    local _, second = UnitName("player")
    local surname = read(second)
    if not surname and type(UnitFullName) == "function" then
        local _, s2 = UnitFullName("player")
        surname = read(s2)
    end
    if not surname and type(_G.GetUnitName) == "function" then
        local full = read(_G.GetUnitName("player", true))
        local prefix = first .. " "
        if full and full:sub(1, #prefix) == prefix then
            surname = plainString(full:sub(#prefix + 1))
        end
    end
    if surname then return text(first .. " " .. surname) or text(first), false end
    return text(first), hidden
end

-- The normalized realm ("ArgentDawn"): nil when there is none. On a surname
-- client UnitFullName's second value is a surname, so it is not used.
local function realmName()
    local realm
    if type(GetNormalizedRealmName) == "function" then realm = plainString(GetNormalizedRealmName()) end
    if not realm then
        realm = readableRealm()
        realm = realm and plainString((realm:gsub("[%s%-]", ""))) or nil
    end
    if not realm and not Store.SurnameClient() and type(UnitFullName) == "function" then
        realm = plainString((select(2, UnitFullName("player"))))
    end
    return realm
end

-- The money the game reports now, in copper: plain, finite, not negative,
-- whole, at most MAX_MONEY. nil when it cannot be read. Independent of the
-- character's name.
function Store.LiveMoney()
    local money = type(GetMoney) == "function" and plain(GetMoney()) or nil
    return finite(money) and money >= 0 and math.min(Store.MAX_MONEY, math.floor(money)) or nil
end

-- The character as the game reports it now, as the entry current() would
-- make but not stored anywhere: { name, surnameUnreadable, class, realm, realmDisplay, faction,
-- money }, or nil when the name is not readable. For a reader whose own
-- character is missing from the store (a newer file; a first login in
-- combat).
function Store.Identity()
    local name, unreadable = Store.PlayerName()
    if not name then return nil end
    local factionOf = _G.UnitFactionGroup
    local faction = type(factionOf) == "function" and text(plainString((factionOf("player")))) or nil
    return {
        name = name, surnameUnreadable = unreadable,
        class = text(plain((select(2, UnitClass("player"))))),
        realm = text(realmName()),
        realmDisplay = text(readableRealm()),
        faction = faction,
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

-- The gold last read this session, outside logout (a snapshot or a
-- PLAYER_MONEY). At logout the game may already report 0 (WoW Forever,
-- logging out to the character list), so logout writes this instead.
local sessionMoney

-- This character's entry, made or refreshed (name, realm, class, faction,
-- money). nil when the file is newer or the character is not known yet.
-- logout: money from the session, not read from the game now.
local function current(logout)
    if not data or newer then return nil end
    local guid = Store.CurrentGUID()
    local id = Store.Identity()
    if not guid or not id then return nil end
    local c = data.chars[guid]
    if not c then
        c = { bags = {} }
        data.chars[guid] = c
    end
    -- An unreadable surname leaves only the first name: keep a stored
    -- "First Surname" rather than cut it down to "First".
    local prefix = id.name .. " "
    if not (id.surnameUnreadable and c.name and c.name:sub(1, #prefix) == prefix) then
        c.name = id.name
    end
    -- One unreadable realm does not wipe a good one (a surname client has
    -- none, and clears what an old entry held).
    if id.realm or Store.SurnameClient() then
        c.realm, c.realmDisplay = id.realm, id.realmDisplay
    end
    c.class = id.class or c.class
    c.faction = id.faction or c.faction
    if logout then
        if sessionMoney then c.money = sessionMoney end
    elseif id.money then
        c.money, sessionMoney = id.money, id.money
    end
    c.updated = time()
    trim(data.chars, guid)
    return c
end

-- The bags and money now. Returns true when written. Bags that read as no
-- slots at all (not loaded yet at login, or gone at logout) leave the last
-- snapshot as it was. quiet: the caller reports the write (wrote()).
-- logout: the gold is the session's last (see sessionMoney).
function Store.Snapshot(quiet, logout)
    if not data or newer then return false end
    local items = {}
    local slots = readBags((ns.BagIDs()), items, 0)
    local c = current(logout)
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

local L = host.L

-- The key characters are told apart by realm with; never stored. c may be
-- nil. On a surname client a stored realm is a surname and is never used.
function Store.RealmKey(guid, c)
    local realm = text(c and c.realm)
    if not Store.SurnameClient() and realm then return "realm:" .. realm end
    if type(guid) == "string" then
        local id = guid:match("^Player%-(%d+)%-")
        if id and #id <= 10 then return "server:" .. id end
    end
    return "guid:" .. tostring(guid)
end

function Store.CurrentRealmKey()
    local me = Store.CurrentGUID()
    if not me then return nil end
    return Store.RealmKey(me, Store.Chars()[me] or Store.Identity())
end

-- true: the same realm as the character you play; false: another; nil: not
-- known. currentKey: the current key, when the caller has it already.
function Store.SameRealm(guid, c, currentKey)
    currentKey = currentKey or Store.CurrentRealmKey()
    if currentKey == nil then return nil end
    return Store.RealmKey(guid, c) == currentKey
end

-- The realm as text, and whether it is a real name (true) or a stand-in.
-- A third value ranks the label: 3 a readable realmDisplay, 2 the bare
-- stored realm, 1 a stand-in.
function Store.RealmLabel(guid, c, currentKey)
    local display = text(c and c.realmDisplay)
    if display then return display, true, 3 end
    local realm = text(c and c.realm)
    if not Store.SurnameClient() and realm then return realm, true, 2 end
    if Store.SameRealm(guid, c, currentKey) == true then return L["This realm"], false, 1 end
    local id = Store.RealmKey(guid, c):match("^server:(%d+)$")
    if id then return L["Realm %s"]:format(id), false, 1 end
    return L["Another realm"], false, 1
end

-- The faction as the player reads it ("Horde"), or the value itself.
function Store.FactionName(f)
    f = text(f)
    if not f then return nil end
    local loc = _G["FACTION_" .. f:upper()]
    return type(loc) == "string" and loc or f
end

-- A new list of { name, realm, realmDisplay, realmKey, sameRealm, realmLabel,
-- realmNamed, class, bags, bank, isCurrent } per character holding the item,
-- and the warband bank's count or nil. realm is nil on a surname client.

function Store.Counts(itemID)
    local list = {}
    itemID = tonumber(itemID)
    if not data or not itemID then return list, nil end
    local me = Store.CurrentGUID()
    local surname = Store.SurnameClient()
    local mineKey = Store.CurrentRealmKey()
    for guid, c in pairs(data.chars) do
        local b = c.bags[itemID] or 0
        local k = c.bank and c.bank[itemID] or 0
        if b + k > 0 then
            local key = Store.RealmKey(guid, c)
            local label, named = Store.RealmLabel(guid, c, mineKey)
            local same
            if mineKey ~= nil then same = key == mineKey end
            list[#list + 1] = {
                name = c.name, realm = (not surname) and c.realm or nil, realmDisplay = c.realmDisplay,
                realmKey = key, sameRealm = same, realmLabel = label, realmNamed = named,
                class = c.class, bags = b, bank = k, isCurrent = guid == me,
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
events:SetScript("OnEvent", function(_, event)
    if not data then return end
    -- The gold now, for logout: the snapshot it schedules may not run first.
    if event == "PLAYER_MONEY" then sessionMoney = Store.LiveMoney() or sessionMoney end
    -- A bank tab is a bag too: what moves in or out of it at the banker
    -- comes as BAG_UPDATE, then this.
    Store.Schedule(ns.Bank.atBanker)
end)

host:OnLoaded(function()
    Store.Load()
    host:OnReady(function() host:RunOutOfCombat(Store.Snapshot, "inventory") end)
end)
host:OnLogout(function() Store.Snapshot(nil, true) end)
