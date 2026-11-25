-- Fathom_Bags: the upgrade arrow (roadmap 5.3). A small green arrow on
-- gear in the bags whose item level beats what is worn in its slot. Off by
-- default; while off nothing here runs, no event is registered and no
-- arrow texture is made.
--
-- Tooltip-free: everything comes from item data (C_Item.GetItemInfoInstant
-- for the slot and the armour or weapon kind, C_Item.GetItemInfo for the
-- level needed, C_Item.GetDetailedItemLevelInfo for item level) and the
-- worn items (GetInventoryItemLink). Conservative: when anything is not
-- known (item data not loaded yet, a class or kind not in the tables
-- below, a secret value), there is no arrow.
--
-- Costs: one verdict per item link, kept until the worn gear, the
-- player's level or the setting changes; the worn item levels are read
-- once per slot and kept until PLAYER_EQUIPMENT_CHANGED. The arrow is
-- drawn in Item.Update (the per-item redraw), never on a timer.

local _, ns = ...

local Upgrade = {}
ns.Upgrade = Upgrade

local ATLAS = "bags-greenarrow" -- the game's own (ContainerFrame.xml UpgradeIcon; also in the forever source)

-- Inventory slots (INVSLOT_*; the numbers where the client has none).
local function slot(name, n) return type(_G[name]) == "number" and _G[name] or n end
local HEAD, NECK, SHOULDER = slot("INVSLOT_HEAD", 1), slot("INVSLOT_NECK", 2), slot("INVSLOT_SHOULDER", 3)
local CHEST, WAIST, LEGS, FEET = slot("INVSLOT_CHEST", 5), slot("INVSLOT_WAIST", 6), slot("INVSLOT_LEGS", 7), slot("INVSLOT_FEET", 8)
local WRIST, HAND = slot("INVSLOT_WRIST", 9), slot("INVSLOT_HAND", 10)
local FINGER1, FINGER2 = slot("INVSLOT_FINGER1", 11), slot("INVSLOT_FINGER2", 12)
local TRINKET1, TRINKET2 = slot("INVSLOT_TRINKET1", 13), slot("INVSLOT_TRINKET2", 14)
local BACK, MAINHAND, OFFHAND, RANGED = slot("INVSLOT_BACK", 15), slot("INVSLOT_MAINHAND", 16), slot("INVSLOT_OFFHAND", 17), slot("INVSLOT_RANGED", 18)

-- equipLoc to the slot it goes in. Rings, trinkets and one-hand weapons
-- have two (compared with the lower); the weapons are handled below.
-- Shirts, tabards, bags, ammo and anything else: no arrow.
local SLOTS = {
    INVTYPE_HEAD = { HEAD }, INVTYPE_NECK = { NECK }, INVTYPE_SHOULDER = { SHOULDER },
    INVTYPE_CHEST = { CHEST }, INVTYPE_ROBE = { CHEST }, INVTYPE_WAIST = { WAIST }, INVTYPE_LEGS = { LEGS },
    INVTYPE_FEET = { FEET }, INVTYPE_WRIST = { WRIST }, INVTYPE_HAND = { HAND }, INVTYPE_CLOAK = { BACK },
    INVTYPE_FINGER = { FINGER1, FINGER2 }, INVTYPE_TRINKET = { TRINKET1, TRINKET2 },
    INVTYPE_RANGED = { RANGED }, INVTYPE_RANGEDRIGHT = { RANGED }, INVTYPE_THROWN = { RANGED },
    INVTYPE_RELIC = { RANGED },
}
local ONE_HAND, TWO_HAND = "INVTYPE_WEAPON", "INVTYPE_2HWEAPON"
local MAIN_ONLY = { INVTYPE_WEAPONMAINHAND = true }
local OFF_ONLY = { INVTYPE_WEAPONOFFHAND = true, INVTYPE_SHIELD = true, INVTYPE_HOLDABLE = true }

-- What each class can wear and wield, by Enum.ItemClass (2 weapon, 4
-- armour) and subclass, as in the original game (WoW Forever's content).
-- Armour 0 (rings, necks, trinkets, cloaks' kind on some items, held in
-- off hand) is for everyone. A value of a number: from that level (mail
-- and plate at 40). A class missing here (one the original game didn't
-- have): no arrow.
-- Armour: 1 cloth, 2 leather, 3 mail, 4 plate, 6 shield, 7 libram, 8 idol, 9 totem.
-- Weapons: 0 axe, 1 two-hand axe, 2 bow, 3 gun, 4 mace, 5 two-hand mace,
-- 6 polearm, 7 sword, 8 two-hand sword, 10 staff, 13 fist weapon,
-- 15 dagger, 16 thrown, 18 crossbow, 19 wand.
local function set(...)
    local t = {}
    for i = 1, select("#", ...) do t[select(i, ...)] = true end
    return t
end
local CAN = {
    WARRIOR = { armour = { [1] = true, [2] = true, [3] = true, [4] = 40, [6] = true },
        weapon = set(0, 1, 2, 3, 4, 5, 6, 7, 8, 10, 13, 15, 16, 18) },
    PALADIN = { armour = { [1] = true, [2] = true, [3] = true, [4] = 40, [6] = true, [7] = true },
        weapon = set(0, 1, 4, 5, 6, 7, 8) },
    HUNTER = { armour = { [1] = true, [2] = true, [3] = 40 },
        weapon = set(0, 1, 2, 3, 6, 7, 8, 10, 13, 15, 16, 18) },
    ROGUE = { armour = { [1] = true, [2] = true }, weapon = set(2, 3, 4, 7, 13, 15, 16, 18) },
    PRIEST = { armour = { [1] = true }, weapon = set(4, 10, 15, 19) },
    SHAMAN = { armour = { [1] = true, [2] = true, [3] = 40, [6] = true, [9] = true },
        weapon = set(0, 1, 4, 5, 10, 13, 15) },
    MAGE = { armour = { [1] = true }, weapon = set(7, 10, 15, 19) },
    WARLOCK = { armour = { [1] = true }, weapon = set(7, 10, 15, 19) },
    DRUID = { armour = { [1] = true, [2] = true, [8] = true }, weapon = set(4, 5, 10, 13, 15) },
}
Upgrade.CAN = CAN

local plain = ns.plain

local verdicts = {}  -- [link] = true or false (only when sure)
local nVerdicts = 0
local worn = {}      -- [inventory slot] = item level, or false for an empty slot (only when known)
local MAX_VERDICTS = 512 -- bags and bank hold fewer links; a guard, wiped when reached

local function forget()
    for k in pairs(verdicts) do verdicts[k] = nil end
    for k in pairs(worn) do worn[k] = nil end
    nVerdicts = 0
end
Upgrade.Forget = forget

-- The link worn in a slot: a string, false when the slot is empty, nil
-- when not known (a secret value is never taken for an empty slot).
local function wornLink(s)
    if not GetInventoryItemLink then return nil end
    local raw = GetInventoryItemLink("player", s)
    if Fathom.Secret.IsSecret(raw) then return nil end
    local link = plain(raw)
    if link == nil then return false end
    return type(link) == "string" and link or nil
end

-- The item level worn in a slot: a number, false when the slot is empty,
-- nil when not known (not loaded yet, or secret).
local function wornLevel(s)
    local v = worn[s]
    if v ~= nil then return v end
    local link = wornLink(s)
    if link == false then
        v = false
    elseif type(link) == "string" then
        local level = plain(C_Item.GetDetailedItemLevelInfo(link))
        v = type(level) == "number" and level or nil
    end
    worn[s] = v
    return v
end

-- Beats every slot in the list taken together: the lowest of them (an
-- empty one counts as lowest). nil when one isn't known.
local function beatsLowest(level, a, b)
    local la = wornLevel(a)
    if la == nil then return nil end
    if la == false then return true end
    if b then
        local lb = wornLevel(b)
        if lb == nil then return nil end
        if lb == false then return true end
        if lb < la then la = lb end
    end
    return level > la
end

local function canDualWield()
    return CanDualWield ~= nil and plain(CanDualWield()) == true
end

-- The equipLoc worn in a slot: a string, false when empty, nil when not
-- known.
local function wornLoc(s)
    local link = wornLink(s)
    if link == false then return false end
    if link == nil then return nil end
    local loc = plain(select(4, C_Item.GetItemInfoInstant(link)))
    if type(loc) ~= "string" then return nil end
    return loc
end

-- Is the main hand's item a two-hand weapon? nil when not known.
local function twoHandInMain()
    local loc = wornLoc(MAINHAND)
    if loc == nil then return nil end
    return loc == TWO_HAND
end
local NOT_A_WEAPON = { INVTYPE_SHIELD = true, INVTYPE_HOLDABLE = true }

-- The weapons and off-hand items.
local function weaponVerdict(loc, level)
    if loc == TWO_HAND then
        -- Against the higher of the main and off hand: it replaces both.
        local m, o = wornLevel(MAINHAND), wornLevel(OFFHAND)
        if m == nil or o == nil then return nil end
        local best = math.max(m or 0, o or 0)
        if m == false and o == false then return true end
        return level > best
    end
    if MAIN_ONLY[loc] then return beatsLowest(level, MAINHAND) end
    local two = twoHandInMain()
    if two == nil then return nil end
    if OFF_ONLY[loc] then
        -- Not while a two-hand weapon is worn: it would come off too.
        if two then return false end
        if loc == "INVTYPE_WEAPONOFFHAND" and not canDualWield() then return false end
        return beatsLowest(level, OFFHAND)
    end
    -- One-hand: the main hand, or the lower of both hands for a player who
    -- can dual-wield (not while a two-hand weapon is worn).
    if two then return beatsLowest(level, MAINHAND) end
    if canDualWield() then
        -- A shield or held item in the off hand stays: the main hand only.
        local off = wornLoc(OFFHAND)
        if off == nil then return nil end
        if off and NOT_A_WEAPON[off] then return beatsLowest(level, MAINHAND) end
        return beatsLowest(level, MAINHAND, OFFHAND)
    end
    return beatsLowest(level, MAINHAND)
end

local function compute(link)
    local _, _, _, rawLoc, _, rawClass, rawSub = C_Item.GetItemInfoInstant(link)
    local loc, classID, subClassID = plain(rawLoc), plain(rawClass), plain(rawSub)
    -- Not worn (no slot, "" in the client): never an upgrade.
    if type(loc) ~= "string" or loc == "" then return false end
    if type(classID) ~= "number" or type(subClassID) ~= "number" then return nil end
    local weapon = loc == ONE_HAND or loc == TWO_HAND or MAIN_ONLY[loc] or OFF_ONLY[loc]
    if not (SLOTS[loc] or weapon) then return false end
    -- The class can wear or wield this kind.
    local _, class = UnitClass("player")
    local can = CAN[plain(class) or ""]
    if not can then return nil end
    local playerLevel = plain(UnitLevel("player"))
    if type(playerLevel) ~= "number" then return nil end
    local ok
    if classID == 2 then
        ok = can.weapon[subClassID]
    elseif classID == 4 then
        ok = subClassID == 0 or can.armour[subClassID]
    end
    if type(ok) == "number" then ok = playerLevel >= ok end
    if not ok then return false end
    -- Level needed (from the item cache) and the game's own usable check.
    local minLevel = plain(select(5, C_Item.GetItemInfo(link)))
    if type(minLevel) ~= "number" then return nil end
    if minLevel > playerLevel then return false end
    -- (After the item cache is known to hold the item: a "no" from an
    -- item not loaded yet is never kept.)
    if C_Item.IsEquippableItem and plain(C_Item.IsEquippableItem(link)) ~= true then return false end
    if C_Item.IsUsableItem and plain(C_Item.IsUsableItem(link)) == false then return false end
    local level = plain(C_Item.GetDetailedItemLevelInfo(link))
    if type(level) ~= "number" or level <= 1 then return nil end
    if weapon then return weaponVerdict(loc, level) end
    local slots = SLOTS[loc]
    return beatsLowest(level, slots[1], slots[2])
end

-- Is the item with this link an upgrade? true or false; nil when not
-- sure (not kept, asked again on the next redraw).
function Upgrade.Is(link)
    if type(link) ~= "string" then return nil end
    local v = verdicts[link]
    if v ~= nil then return v end
    if not (C_Item and C_Item.GetItemInfoInstant and C_Item.GetDetailedItemLevelInfo and C_Item.GetItemInfo) then
        return nil
    end
    v = compute(link)
    if v ~= nil then
        if nVerdicts >= MAX_VERDICTS then forget() end
        verdicts[link] = v
        nVerdicts = nVerdicts + 1
    end
    return v
end

-- The arrow on a button's overlay, made the first time it is wanted.
function Upgrade.Region(p)
    local t = p.upgrade
    if not t then
        t = p.over:CreateTexture(nil, "OVERLAY", nil, 4)
        if C_Texture and C_Texture.GetAtlasInfo and not C_Texture.GetAtlasInfo(ATLAS) then
            -- (No such atlas: a plain green mark rather than nothing.)
            t:SetTexture("Interface\\Buttons\\WHITE8X8")
            t:SetVertexColor(0.1, 1, 0.1, 1)
        else
            t:SetAtlas(ATLAS)
        end
        t:SetSize(14, 14)
        -- Bottom left: the count is bottom right, the item level top
        -- right, the junk coin top left.
        t:SetPoint("BOTTOMLEFT", 1, 1)
        p.upgrade = t
    end
    return t
end

-- Called with the item's link (nil for an empty slot) from Item.Update.
function Upgrade.Draw(p, link, on)
    if on and link and Upgrade.Is(link) then
        Upgrade.Region(p):Show()
    elseif p.upgrade then
        p.upgrade:Hide()
    end
end

-- Events, only while the setting is on. The worn gear and the player's
-- level change the verdicts; one redraw follows (onChange, coalesced by
-- the caller to once per frame).
local events = CreateFrame("Frame")
local registered = false
local function changed()
    forget()
    if Upgrade.onChange then Upgrade.onChange() end
end
-- Once, a second from now, however many events ask meanwhile.
local laterPending = false
local function later()
    if laterPending or not C_Timer then return end
    laterPending = true
    C_Timer.After(1, function()
        laterPending = false
        if registered then changed() end
    end)
end
-- PLAYER_EQUIPMENT_CHANGED: at once (the caller redraws at the next
-- frame). PLAYER_LEVEL_UP: at once and again a second later (UnitLevel can
-- still give the old level during the event). Skills and spells learned
-- (plate or mail at 40, a weapon skill, Dual Wield change what
-- IsUsableItem and CanDualWield say): a second later, once for a burst
-- (SPELLS_CHANGED and SKILL_LINES_CHANGED come often, the latter with
-- every weapon skill point).
local EVENTS = { "PLAYER_EQUIPMENT_CHANGED", "PLAYER_LEVEL_UP", "SKILL_LINES_CHANGED", "SPELLS_CHANGED",
    "LEARNED_SPELL_IN_TAB" }
Upgrade.EVENTS = EVENTS
events:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_EQUIPMENT_CHANGED" or event == "PLAYER_LEVEL_UP" then changed() end
    if event ~= "PLAYER_EQUIPMENT_CHANGED" then later() end
end)

function Upgrade.Apply(on)
    on = on and true or false
    if on == registered then return end
    registered = on
    forget()
    if on then
        for _, e in ipairs(EVENTS) do pcall(events.RegisterEvent, events, e) end
    else
        events:UnregisterAllEvents()
    end
end
function Upgrade.IsRegistered() return registered end
function Upgrade.CacheSize() return nVerdicts end
