-- Fathom_Gear: the marks on the character panel's item slots (roadmap 5.2).
--
-- Each slot the panel has (ns.SLOTS) gets a frame of Fathom's as a child,
-- covering the slot, with three font strings: the item level at the
-- bottom in the item's quality colour, durability as a percentage at the
-- top left in the theme's good, warn or bad colour, and a "!" at the top
-- right, in the bad colour, on an enchantable slot (ns.ENCHANTABLE) whose
-- item has no enchant. Every mark is a number or a sign, never a colour
-- alone. The game's slot buttons are never given a field, a script or an
-- attribute: what Fathom keeps about a slot sits in a weak table keyed by
-- the button.
--
-- When a slot is drawn:
--   - a secure post-hook on the global PaperDollItemSlotButton_Update
--     (Blizzard_UIPanels_Game/Mainline/PaperDollFrame.lua: each slot's
--     OnShow and its events, equipment changes among them, call it by
--     name). The game calls it often while the panel shows (every bag
--     change, every item cooldown, for every slot), so a slot is drawn
--     again only when its item link changed: the link holds the item, its
--     enchant and its upgrades, so the item level and the enchant mark
--     can't change without it;
--   - durability changes without the link: UPDATE_INVENTORY_DURABILITY,
--     registered only while the paper doll shows, and every slot's
--     durability is read again each time the paper doll shows (it may
--     have dropped while the panel was closed);
--   - PLAYER_EQUIPMENT_CHANGED (the slot), only while the paper doll
--     shows, in case another addon took over the game's own update;
--   - an item not yet in the item cache has no item level: the slot waits
--     for GET_ITEM_INFO_RECEIVED, registered only while a slot waits and
--     the paper doll shows;
--   - the module's settings, the profile or the theme changing: every
--     slot, at once.
-- What shows the paper doll is watched by a frame of Fathom's, a child of
-- PaperDollFrame, through its own OnShow and OnHide: nothing is hooked on
-- the game's panel.
--
-- Secret values: a link, quality, item level or durability that is secret
-- shows nothing (the panel's items aren't secret today; this is the
-- guard). Text is set only when it changes, after its font.

local _, ns = ...
local host = ns.host
local readable = ns.readable

local Gear = {}
ns.Gear = Gear

-- [button] = the slot's record: { id, frame, ilvl, dur, mark, link, ... }
local slots = setmetatable({}, { __mode = "k" })
-- Slots waiting for their item's data: [record] = true.
local waiting = setmetatable({}, { __mode = "k" })
-- The records in slot order (a list of our own tables).
local records = {}

local events -- our event frame
local watcher -- our child of PaperDollFrame
local shown = false -- the paper doll shows (watcher's OnShow)

-- Font sizes at 100% frame text; each may grow by at most two with the
-- account's frame text size (the slot is 37 px).
local SIZES = { ilvl = 11, dur = 9, mark = 14 }

local function settings()
    return host:GetDB() or ns.DEFAULTS
end

---------------------------------------------------------------------------
-- Reading the game
---------------------------------------------------------------------------

-- The equipped item's link, when addon code may read it.
local function linkOf(id)
    local get = _G.GetInventoryItemLink
    if type(get) ~= "function" then return nil end
    local link = get("player", id)
    if readable(link) and type(link) == "string" then return link end
end

-- The enchant ID in an item link (field 2 of "item:"), 0 for none.
function Gear.EnchantID(link)
    if type(link) ~= "string" then return nil end
    local e = link:match("item:%-?%d+:(%-?%d*)")
    if not e then return nil end
    return tonumber(e) or 0
end

-- Does this slot, with this item in it, take an enchant?
function Gear.Enchantable(id, link)
    local rule = ns.ENCHANTABLE[id]
    if rule == true then return true end
    if type(rule) ~= "table" then return false end
    local C = _G.C_Item
    local instant = C and C.GetItemInfoInstant
    if type(instant) ~= "function" then return false end
    local equipLoc = select(4, instant(link))
    return readable(equipLoc) and rule[equipLoc] == true or false
end

-- The item level (the effective one), or nil while the item isn't cached.
local function itemLevel(link)
    local C = _G.C_Item
    local lvl
    if C and type(C.GetDetailedItemLevelInfo) == "function" then
        lvl = C.GetDetailedItemLevelInfo(link)
    end
    if lvl == nil then
        local info = (C and C.GetItemInfo) or _G.GetItemInfo
        if type(info) == "function" then lvl = select(4, info(link)) end
    end
    if readable(lvl) and type(lvl) == "number" then return lvl end
end

-- The item's quality colour, or nil (then the theme's text colour).
local function qualityColour(id)
    local get = _G.GetInventoryItemQuality
    if type(get) ~= "function" then return nil end
    local q = get("player", id)
    if not (readable(q) and type(q) == "number") then return nil end
    local C = _G.C_Item
    if C and type(C.GetItemQualityColor) == "function" then
        local r, g, b = C.GetItemQualityColor(q)
        if readable(r) and readable(g) and readable(b) and type(r) == "number" then return r, g, b end
    end
end

-- How many are in the slot (a stack of thrown weapons), 1 when unreadable.
local function stackCount(id)
    local get = _G.GetInventoryItemCount
    if type(get) ~= "function" then return 1 end
    local n = get("player", id)
    if readable(n) and type(n) == "number" then return n end
    return 1
end

-- Durability as a whole percentage, or nil for an item without any.
local function durability(id)
    local get = _G.GetInventoryItemDurability
    if type(get) ~= "function" then return nil end
    local cur, max = get(id)
    if not (readable(cur) and readable(max) and type(cur) == "number" and type(max) == "number") or max <= 0 then
        return nil
    end
    return math.floor(cur / max * 100 + 0.5)
end

function Gear.DurabilityColour(pct)
    if pct <= ns.DURABILITY.bad then return "bad" end
    if pct <= ns.DURABILITY.warn then return "warn" end
    return "good"
end

---------------------------------------------------------------------------
-- Drawing
---------------------------------------------------------------------------

-- Set a font string's text and colour, only when they changed.
local function put(rec, key, text, r, g, b)
    local fs = rec[key]
    if text == nil then
        if rec[key .. "Text"] ~= nil then
            rec[key .. "Text"] = nil
            fs:SetText("")
            fs:Hide()
        end
        return
    end
    local colour = ("%.3f,%.3f,%.3f"):format(r, g, b)
    if rec[key .. "Text"] ~= text or rec[key .. "Colour"] ~= colour then
        rec[key .. "Text"], rec[key .. "Colour"] = text, colour
        fs:SetText(text)
        fs:SetTextColor(r, g, b)
        fs:Show()
    end
end

local listen -- below

local function drawDurability(rec, db)
    local pct = db.durability and rec.link and durability(rec.id)
    if not pct then return put(rec, "dur", nil) end
    put(rec, "dur", pct .. "%", host:Color(Gear.DurabilityColour(pct)))
end

-- Draw one slot from its item link (read again here).
local function draw(rec)
    local db = settings()
    local link = linkOf(rec.id)
    rec.link, rec.drawn = link, true
    waiting[rec] = nil
    if not link then
        put(rec, "ilvl", nil)
        put(rec, "dur", nil)
        put(rec, "mark", nil)
        return
    end
    -- A stack (thrown weapons in the ranged slot) shows the game's count
    -- at the bottom, where the item level would go: no item level then.
    local stack = ns.STACKS[rec.id] and stackCount(rec.id) or 1
    rec.count = stack
    if db.itemLevel and stack <= 1 then
        local lvl = itemLevel(link)
        if lvl and lvl > 0 then
            local r, g, b = qualityColour(rec.id)
            if not r then r, g, b = host:Color("text") end
            put(rec, "ilvl", tostring(lvl), r, g, b)
        else
            put(rec, "ilvl", nil)
            -- Not cached yet: draw it again when the data comes.
            if lvl == nil then waiting[rec] = true end
        end
    else
        put(rec, "ilvl", nil)
    end
    drawDurability(rec, db)
    local enchant = db.enchant and Gear.Enchantable(rec.id, link) and Gear.EnchantID(link)
    if enchant == 0 then
        put(rec, "mark", "!", host:Color("bad"))
    else
        put(rec, "mark", nil)
    end
    listen()
end

-- The hook: a slot the game just updated (or any other button the game
-- passes it: only the panel's slots are ours). Drawn again only when its
-- link changed or its item's data is still on the way (durability has its
-- own event; a slot that can hold a stack also when its count changed).
local function updated(button)
    local rec = slots[button]
    if not rec then return end
    if rec.drawn and not waiting[rec] and linkOf(rec.id) == rec.link
        and not (ns.STACKS[rec.id] and stackCount(rec.id) ~= rec.count) then
        return
    end
    ns.safe(draw, rec)
end

local function setFonts(rec)
    for key, size in pairs(SIZES) do
        host:SetFont(rec[key], key == "dur" and "body" or "bodyBold", size, "OUTLINE", size + 2)
    end
end

-- Every slot, now (settings, profile, theme, the first draw).
function Gear.RefreshAll(fonts)
    for _, rec in ipairs(records) do
        if fonts then setFonts(rec) end
        -- Colours come from the theme: forget what was set.
        rec.ilvlColour, rec.durColour, rec.markColour = nil, nil, nil
        ns.safe(draw, rec)
    end
end

---------------------------------------------------------------------------
-- Events, only while the paper doll shows
---------------------------------------------------------------------------

local HANDLERS = {
    UPDATE_INVENTORY_DURABILITY = function()
        local db = settings()
        for _, rec in ipairs(records) do ns.safe(drawDurability, rec, db) end
    end,
    PLAYER_EQUIPMENT_CHANGED = function(slot)
        for _, rec in ipairs(records) do
            if rec.id == slot then ns.safe(draw, rec) end
        end
    end,
    GET_ITEM_INFO_RECEIVED = function()
        for rec in pairs(waiting) do ns.safe(draw, rec) end
    end,
}

-- The events registered while the paper doll shows.
local GEAR_EVENTS = { "UPDATE_INVENTORY_DURABILITY", "PLAYER_EQUIPMENT_CHANGED" }

-- Register what is needed now: the two gear events while the paper doll
-- shows, the item data event only while a slot also waits.
function listen()
    if not events then return end
    local on = shown and next(records) ~= nil
    if on ~= events.on then
        events.on = on
        for _, e in ipairs(GEAR_EVENTS) do
            if on then events:RegisterEvent(e) else events:UnregisterEvent(e) end
        end
    end
    local wait = on and next(waiting) ~= nil
    if wait ~= events.waiting then
        events.waiting = wait
        if wait then events:RegisterEvent("GET_ITEM_INFO_RECEIVED") else events:UnregisterEvent("GET_ITEM_INFO_RECEIVED") end
    end
end

---------------------------------------------------------------------------
-- Setup
---------------------------------------------------------------------------

local function makeSlot(button, id)
    local f = CreateFrame("Frame", nil, button)
    f:SetAllPoints(button)
    -- Above the slot's own children (its cooldown swipe).
    f:SetFrameLevel(button:GetFrameLevel() + 3)
    local rec = { id = id, frame = f }
    rec.ilvl = f:CreateFontString(nil, "OVERLAY")
    rec.ilvl:SetPoint("BOTTOM", f, "BOTTOM", 0, 2)
    rec.dur = f:CreateFontString(nil, "OVERLAY")
    rec.dur:SetPoint("TOPLEFT", f, "TOPLEFT", 2, -2)
    rec.mark = f:CreateFontString(nil, "OVERLAY")
    rec.mark:SetPoint("TOPRIGHT", f, "TOPRIGHT", -2, -1)
    setFonts(rec)
    for _, key in ipairs({ "ilvl", "dur", "mark" }) do rec[key]:Hide() end
    slots[button] = rec
    records[#records + 1] = rec
end

-- Find the panel's slots and hook the game's update, once.
function Gear.Setup()
    if Gear.ready then return true end
    if type(_G.PaperDollItemSlotButton_Update) ~= "function" then return false end
    for _, s in ipairs(ns.SLOTS) do
        local b = _G[s[1]]
        if type(b) == "table" and type(b.GetObjectType) == "function" and not slots[b] then makeSlot(b, s[2]) end
    end
    if #records == 0 then return false end
    Gear.ready = true
    hooksecurefunc("PaperDollItemSlotButton_Update", updated)
    events = CreateFrame("Frame")
    events:SetScript("OnEvent", function(_, event, ...)
        local fn = HANDLERS[event]
        if fn then ns.safe(fn, ...) end
    end)
    local pd = _G.PaperDollFrame or _G.CharacterFrame
    if type(pd) == "table" then
        watcher = CreateFrame("Frame", nil, pd)
        watcher:SetScript("OnShow", function()
            shown = true
            -- Durability may have dropped while the panel was closed, and
            -- the slots' own updates skip a slot whose link is the same.
            ns.safe(HANDLERS.UPDATE_INVENTORY_DURABILITY)
            listen()
        end)
        watcher:SetScript("OnHide", function()
            shown = false
            listen()
        end)
        shown = pd:IsVisible() and true or false
    end
    listen()
    return true
end

-- For the tests: a slot's record, and what is registered now.
function Gear.Record(button) return slots[button] end

function Gear.Listening()
    return events and events.on or false, events and events.waiting or false
end

host:On("PROFILE_CHANGED", function() Gear.RefreshAll() end)
host:On("THEME_CHANGED", function() Gear.RefreshAll(true) end)
