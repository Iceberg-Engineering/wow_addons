-- Fathom_QoL: "Show keys on the cooldown manager" (roadmap 5.14). The
-- game's cooldown manager (Blizzard_CooldownViewer, loaded with the game)
-- draws an icon for each of the player's spells with a cooldown in
-- EssentialCooldownViewer and UtilityCooldownViewer. This helper writes, in
-- the icon's top right corner, the key of the action button that casts the
-- spell (directly or through a macro), in the same short form as Fathom's
-- bars (Shift-1 is "S1", Mouse Button 4 "M4"). A spell on no button with a
-- key shows nothing. The buff viewers (BuffIconCooldownViewer,
-- BuffBarCooldownViewer) are left alone: buffs aren't cast.
--
-- Where the spell comes from (Blizzard_CooldownViewer, forever branch):
-- each viewer's itemFramePool is refilled in CooldownViewerMixin:
-- RefreshLayout (CooldownViewer.lua:2033), which calls RefreshData
-- (:2083) to give each item its cooldownID; OnCooldownDataChanged calls
-- RefreshData alone when the count stays the same (:2027). An item's spell
-- is GetBaseSpellID (cooldownInfo.spellID, CooldownViewerItemData.lua:211),
-- the base spell, which is what C_ActionBar.FindSpellActionButtons expects.
--
-- Spell to slots: FindSpellActionButtons first. Spells come in ranks on
-- WoW Forever and a bar may hold another rank than the icon, or a macro,
-- so when none of its slots has a key, slots 1 to 180 are read once per
-- redraw with GetActionInfo and matched by spell ID, by base spell
-- (FindBaseSpellByID) or by name (C_Spell.GetSpellName). A macro slot
-- counts with the spell it casts: GetActionInfo's id with subType
-- "spell", or GetMacroSpell of the macro's index.
--
-- Slot to key: the binding command of the button that shows the slot now.
-- Bar 1's (ACTIONBUTTON1 to 12) when the slot is on bar 1's page: with
-- Fathom's bar 1, the page attribute its secure page driver sets on its
-- header; with the game's, worked out as the game's ActionBarController
-- does (vehicle, override and temporary shapeshift bars, then the bonus
-- bar of a stance, form or possess on page 1, else the page). Then the
-- fixed bars (Fathom_ActionBars/Setup.lua, the game's own bindings), and
-- Fathom's bars 9 and 10 only while they are on (their keys do nothing
-- otherwise). The first slot with a key (GetBindingKey) wins.
--
-- Taint (docs/fathom/DESIGN.md, "QoL"): the game's viewers and items are
-- only read (itemFramePool, and the items' own GetCooldownID,
-- GetBaseSpellID, GetWidth, GetFrameLevel). The key text is a frame of
-- Fathom's, a child of the item, kept in a weak table keyed by the item;
-- nothing is written on the game's frames and no script is set on them.
-- Two secure post-hooks per viewer (RefreshLayout and RefreshData, its
-- own methods), made once, the first time the helper is on; they only
-- queue a redraw, and do nothing while the helper is off.
--
-- Spell IDs may be secret in combat: every value read goes through
-- Fathom.Secret. The text is kept per cooldownID, so an icon whose spell
-- reads as secret keeps the text it had instead of going blank.
--
-- Redraws: after the viewers' layout, and on the events in Keys.EVENTS
-- (registered only while the helper is on), coalesced into one redraw at
-- the next frame through the core's shared flush (Fathom.UnitBars.Queue).
-- No OnUpdate of its own, no polling; a few dozen icons at most.
--
-- Size: each row's "Key text size" in points (cooldownKeysSize.essential,
-- 6 to 20, default 14; .utility, 6 to 12, default 8; Setup.lua), the
-- sizes it always had on the game's fixed 50 and 30 px icons
-- (CooldownViewer.xml). Edit Mode's icon size is the viewer's scale
-- (CooldownViewer.lua:1997), which the label follows as the item's child.
-- The font string is the icon's width less 2 px each side, with no wrap,
-- so a key too wide (a bigger frame text size) is cut rather than spill.
-- A change redraws at the next frame; only Fathom's own font strings get
-- a new font.
--
-- What is worked out is kept, since the viewers lay out again often (every
-- full aura update of the player or the target, CooldownViewer.lua:1813)
-- while bindings and bars rarely change: each spell's text until any of
-- Keys.EVENTS comes or Fathom's bar 1 changes page, and the read of all
-- 180 slots until a slot, a macro or the spells change (Keys.RESCAN). A
-- redraw after a layout alone only puts the kept text on the icons. Both
-- are kept only from a redraw, which runs only while the helper is on and
-- its events come in, so they can't go stale while it is off.

local _, ns = ...
local host = ns.host
local Secret = Fathom.Secret
local isSecret, plain, number = Secret.IsSecret, Secret.Plain, Secret.Number

local Keys = {}
ns.CooldownKeys = Keys

-- The viewers whose icons get a key, and the key of each one's size
-- setting (cooldownKeysSize.<size>, Setup.lua).
Keys.VIEWERS = { "EssentialCooldownViewer", "UtilityCooldownViewer" }
Keys.SIZE_KEYS = { EssentialCooldownViewer = "essential", UtilityCooldownViewer = "utility" }
-- Registered while the helper is on: bindings, what the bars hold, bar 1's
-- page (paging, stances and forms), macros and spells learned.
Keys.EVENTS = { "UPDATE_BINDINGS", "ACTIONBAR_SLOT_CHANGED", "ACTIONBAR_PAGE_CHANGED", "UPDATE_BONUS_ACTIONBAR",
    "UPDATE_SHAPESHIFT_FORM", "UPDATE_VEHICLE_ACTIONBAR", "UPDATE_OVERRIDE_ACTIONBAR", "UPDATE_POSSESS_BAR",
    "UPDATE_MACROS", "SPELLS_CHANGED", "PLAYER_ENTERING_WORLD" }
-- Of those, the ones that change what the slots hold: the slot read is
-- made again.
Keys.RESCAN = { ACTIONBAR_SLOT_CHANGED = true, UPDATE_MACROS = true, SPELLS_CHANGED = true }
-- The last action slot read when looking for another rank or a macro
-- (bars 6 to 8 end at 180).
Keys.LAST_SLOT = 180
-- The bars that always show the same twelve slots: their first slot and
-- the binding command of their buttons (Fathom_ActionBars/Setup.lua,
-- ns.BARS). fathom: Fathom's bar only (no game bar, no game binding),
-- counted only while that bar is on.
Keys.BARS = {
    { slot = 61, binding = "MULTIACTIONBAR1BUTTON" },
    { slot = 49, binding = "MULTIACTIONBAR2BUTTON" },
    { slot = 25, binding = "MULTIACTIONBAR3BUTTON" },
    { slot = 37, binding = "MULTIACTIONBAR4BUTTON" },
    { slot = 145, binding = "MULTIACTIONBAR5BUTTON" },
    { slot = 157, binding = "MULTIACTIONBAR6BUTTON" },
    { slot = 169, binding = "MULTIACTIONBAR7BUTTON" },
    { slot = 97, binding = "FATHOM_ACTIONBAR9BUTTON", fathom = "bar9" },
    { slot = 109, binding = "FATHOM_ACTIONBAR10BUTTON", fathom = "bar10" },
}
-- The key text's room: the icon's width less this on each side.
Keys.PAD = 2

-- [item frame] = Fathom's frame holding its key text.
local labels = setmetatable({}, { __mode = "k" })
-- [cooldownID] = the text last worked out for it.
local cache = {}
Keys.cache = cache
-- [spellID] = its text, kept until something it depends on changes.
local texts = {}
-- Bumped when the theme (and with it the font) changes: each label sets
-- its font again when its size or this differs from what it last used.
local fontGen = 0
-- [viewer] = true once its methods are hooked.
local hookedViewers = setmetatable({}, { __mode = "k" })
local headerHooked = false
local events -- our event frame

local function isOn() return host:GetDB().cooldownKeys and true or false end

---------------------------------------------------------------------------
-- Which bar shows a slot, and its key
---------------------------------------------------------------------------

-- Is Fathom's bar `key` ("bar1", "bar9", ...) on? Only while the action
-- bars module runs; its settings follow the profile.
local function fathomBarOn(key)
    if not Fathom.Modules.IsLoaded("ActionBars") then return false end
    local h = Fathom.hosts and Fathom.hosts.ActionBars
    local db = h and h:GetDB()
    local s = type(db) == "table" and db[key]
    return type(s) == "table" and s.enabled == true
end

-- The page Fathom's bar 1 shows: its header's page attribute, set by its
-- secure page driver (Fathom_ActionBars/Bar.lua). The driver may run after
-- this module's redraw in the same frame, and changes the page with no
-- event of its own, so the attribute changing forgets the kept text and
-- queues a redraw (a hook on Fathom's own header, made out of combat).
-- Started in combat (ticked, or a /reload), the hook waits for combat to
-- end (PLAYER_REGEN_ENABLED, once), and no text is kept until then.
local function hookHeader()
    local header = _G.FathomActionBars_bar1
    if headerHooked or type(header) ~= "table" or type(header.HookScript) ~= "function" then return end
    if InCombatLockdown() then
        if events and not events.regenWait then
            events.regenWait = true
            events:RegisterEvent("PLAYER_REGEN_ENABLED")
        end
        return
    end
    headerHooked = true
    header:HookScript("OnAttributeChanged", function(_, name)
        if name == "page" and isOn() then
            Keys.Forget()
            Keys.Queue()
        end
    end)
end

local function fathomPage()
    local header = _G.FathomActionBars_bar1
    if type(header) ~= "table" then return 1 end
    hookHeader()
    return number(header:GetAttribute("page")) or 1
end

-- Can a spell's text be kept? Not while Fathom's bar 1 pages with no hook
-- on its header to say so.
local function canKeep()
    return headerHooked or not fathomBarOn("bar1")
end

-- The page the game's bar 1 shows, as its ActionBarController works it out
-- (Blizzard_ActionBarController/ActionBarController.lua:160-170).
local function gamePage()
    local AB = C_ActionBar
    if type(AB) ~= "table" then return 1 end
    local function yes(fn) return type(fn) == "function" and plain(fn()) == true end
    local function num(fn) return type(fn) == "function" and number(fn()) or nil end
    if yes(AB.HasVehicleActionBar) then return num(AB.GetVehicleBarIndex) end
    if yes(AB.HasOverrideActionBar) then return num(AB.GetOverrideBarIndex) end
    if yes(AB.HasTempShapeshiftActionBar) then return num(AB.GetTempShapeshiftBarIndex) end
    local page = num(AB.GetActionBarPage) or 1
    if page == 1 then
        -- A stance, form or possess: its bonus bar replaces page 1 (a
        -- druid's Bear Form shows slots 97 to 108).
        local offset = num(AB.GetBonusBarOffset)
        if offset and offset > 0 then return num(AB.GetBonusBarIndex) or (NUM_ACTIONBAR_PAGES or 6) + offset end
    end
    return page
end

-- Bar 1's page now; during a redraw, worked out once (the first time a
-- spell's text isn't kept) for all icons.
local bar1Page = false
local drawing = false
function Keys.Bar1Page()
    if bar1Page then return bar1Page end
    local page = (fathomBarOn("bar1") and fathomPage() or gamePage()) or 1
    if drawing then bar1Page = page end
    return page
end

-- The first key bound to a binding command, or nil.
local function boundKey(command)
    local key = plain(GetBindingKey(command))
    if type(key) == "string" and key ~= "" then return key end
    return nil
end

-- The key that presses the button showing `slot` now, or nil.
function Keys.KeyForSlot(slot)
    local page = Keys.Bar1Page()
    local first = (page - 1) * 12 + 1
    if slot >= first and slot < first + 12 then
        local key = boundKey("ACTIONBUTTON" .. (slot - first + 1))
        if key then return key end
    end
    for _, bar in ipairs(Keys.BARS) do
        if slot >= bar.slot and slot < bar.slot + 12 and (not bar.fathom or fathomBarOn(bar.fathom)) then
            local key = boundKey(bar.binding .. (slot - bar.slot + 1))
            if key then return key end
        end
    end
    return nil
end

-- The first of these slots with a key, or nil.
local function firstKey(slots)
    if type(slots) ~= "table" then return nil end
    for _, s in ipairs(slots) do
        s = number(s)
        local key = s and Keys.KeyForSlot(s)
        if key then return key end
    end
    return nil
end

---------------------------------------------------------------------------
-- Which slots hold a spell
---------------------------------------------------------------------------

local function findSlots(spell)
    local find = C_ActionBar and C_ActionBar.FindSpellActionButtons
    if type(find) ~= "function" then return nil end
    -- The keyboard and mouse bars, as the game's own lookup
    -- (ActionButtonUtil.GetMkbActionBarsForSpell).
    local set = Enum and Enum.ActionBarSet and Enum.ActionBarSet.Mkb
    if set then return find(spell, set) end
    return find(spell)
end

local function baseOf(spell)
    if type(FindBaseSpellByID) ~= "function" then return nil end
    return number(FindBaseSpellByID(spell))
end

local function nameOf(spell)
    local get = C_Spell and C_Spell.GetSpellName
    if type(get) ~= "function" then return nil end
    local name = plain(get(spell))
    if type(name) == "string" and name ~= "" then return name end
    return nil
end

-- The spell an action slot casts: a spell, or a macro's spell.
local function slotSpell(slot)
    local kind, id, sub = GetActionInfo(slot)
    kind, id, sub = plain(kind), number(id), plain(sub)
    if not id then return nil end
    if kind == "spell" then return id end
    if kind == "macro" then
        if sub == "spell" then return id end
        if type(GetMacroSpell) == "function" then return number(GetMacroSpell(id)) end
    end
    return nil
end

-- Every slot's spell, read only when needed and kept until Keys.RESCAN
-- (false: not read): { id = { [spellID] = slots }, base = ...,
-- name = { [name] = slots } }.
local scan = false
local function add(map, k, slot)
    local list = map[k]
    if not list then
        list = {}
        map[k] = list
    end
    list[#list + 1] = slot
end
local function scanned()
    if scan then return scan end
    local found = { id = {}, base = {}, name = {} }
    for slot = 1, Keys.LAST_SLOT do
        local spell = slotSpell(slot)
        if spell then
            add(found.id, spell, slot)
            local base = baseOf(spell)
            if base then add(found.base, base, slot) end
            local name = nameOf(spell)
            if name then add(found.name, name, slot) end
        end
    end
    if drawing then scan = found end
    return found
end

-- Drop what was worked out: every spell's text, and with rescan the slot
-- read too.
function Keys.Forget(rescan)
    wipe(texts)
    if rescan then scan = false end
end

-- The short key text for a (readable) spell ID: "" when it is on no
-- button with a key. Kept per spell from a redraw (above).
function Keys.TextFor(spell)
    local kept = texts[spell]
    if kept then return kept end
    local key = firstKey(findSlots(spell))
    if not key then
        local s = scanned()
        key = firstKey(s.id[spell])
        local base = not key and baseOf(spell)
        if base then key = firstKey(s.base[base]) end
        local name = not key and nameOf(spell)
        if name then key = firstKey(s.name[name]) end
    end
    local text = key and Fathom.ShortKey(key) or ""
    if drawing and canKeep() then texts[spell] = text end
    return text
end

---------------------------------------------------------------------------
-- Drawing
---------------------------------------------------------------------------

-- Fathom's frame for an item, made the first time it has a key: over the
-- item's icon, its cooldown swipe and charge count.
local function labelFor(item)
    local f = labels[item]
    if f then return f end
    f = CreateFrame("Frame", nil, item)
    f:SetAllPoints(item)
    f:SetFrameLevel(item:GetFrameLevel() + 5)
    local fs = f:CreateFontString(nil, "OVERLAY")
    fs:SetPoint("TOPRIGHT", f, "TOPRIGHT", -Keys.PAD, -Keys.PAD)
    fs:SetJustifyH("RIGHT")
    fs:SetWordWrap(false)
    f.text = fs
    labels[item] = f
    return f
end

-- The text for one item: worked out from its spell, or its last text while
-- the spell reads as secret.
local function textFor(item)
    if type(item.GetCooldownID) ~= "function" or type(item.GetBaseSpellID) ~= "function" then return "" end
    local id = plain(item:GetCooldownID())
    if type(id) == "nil" then return "" end -- an empty slot (Edit Mode's placeholders)
    local spell = item:GetBaseSpellID()
    if isSecret(spell) then return cache[id] or "" end
    spell = number(spell)
    local text = spell and Keys.TextFor(spell) or ""
    cache[id] = text
    return text
end

-- A row's key text size in points: its setting, kept within its limits
-- (the stored value is clamped at load too), else its default.
function Keys.SizeFor(viewerName)
    local row = Keys.SIZE_KEYS[viewerName]
    local sizes = host:GetDB().cooldownKeysSize
    local v = type(sizes) == "table" and tonumber(sizes[row]) or nil
    local lim = ns.LIMITS["cooldownKeysSize." .. tostring(row)]
    v = v or (ns.DEFAULTS.cooldownKeysSize[row]) or 10
    if lim then v = math.max(lim[1], math.min(lim[2], v)) end
    return math.floor(v + 0.5)
end

local function drawItem(item, viewerName)
    local text = textFor(item)
    local f = labels[item]
    if text == "" then
        if f then f:Hide() end
        return
    end
    f = f or labelFor(item)
    -- The row's size (the viewer's scale applies to Fathom's frame too);
    -- the font set only when that or the theme changed. The text's room:
    -- the icon's width less the padding, one line.
    local width = number(item:GetWidth()) or 36
    if f.width ~= width then
        f.text:SetWidth(math.max(1, width - 2 * Keys.PAD))
        f.width = width
    end
    local size = Keys.SizeFor(viewerName)
    if f.size ~= size or f.fontGen ~= fontGen then
        host:SetFont(f.text, "mono", size, "OUTLINE")
        f.size, f.fontGen = size, fontGen
    end
    if f.shown ~= text then
        f.text:SetText(text)
        f.shown = text
    end
    f:Show()
end

local function eachItem(fn)
    for _, name in ipairs(Keys.VIEWERS) do
        local viewer = _G[name]
        local pool = type(viewer) == "table" and viewer.itemFramePool
        if type(pool) == "table" and type(pool.EnumerateActive) == "function" then
            for item in pool:EnumerateActive() do ns.safe(fn, item, name) end
        end
    end
end

function Keys.Clear()
    for _, f in pairs(labels) do f:Hide() end
end

-- Every icon's key now.
function Keys.Redraw()
    if not isOn() then return Keys.Clear() end
    bar1Page, drawing = false, true
    ns.safe(eachItem, drawItem)
    bar1Page, drawing = false, false
end

-- One redraw at the next frame, however often this is called before it.
local flushing = { Flush = function() ns.safe(Keys.Redraw) end }
function Keys.Queue()
    Fathom.UnitBars.Queue(flushing)
end
function Keys.Pending() return flushing.queued == true end

---------------------------------------------------------------------------
-- Hooks and events
---------------------------------------------------------------------------

local function relayout()
    if isOn() then Keys.Queue() end
end

-- Hook each viewer once. Returns true when every viewer is hooked.
function Keys.Hook()
    local all = true
    for _, name in ipairs(Keys.VIEWERS) do
        local viewer = _G[name]
        if type(viewer) == "table" and type(viewer.RefreshLayout) == "function" then
            if not hookedViewers[viewer] then
                hookedViewers[viewer] = true
                hooksecurefunc(viewer, "RefreshLayout", relayout)
                if type(viewer.RefreshData) == "function" then hooksecurefunc(viewer, "RefreshData", relayout) end
            end
        else
            all = false
        end
    end
    return all
end

-- Register what the switch needs now. Called at load and when it changes
-- on the settings page.
function Keys.Listen()
    local on = isOn()
    if on and not events then
        events = CreateFrame("Frame")
        events:SetScript("OnEvent", function(_, event, name)
            if event == "PLAYER_REGEN_ENABLED" then
                events.regenWait = false
                events:UnregisterEvent("PLAYER_REGEN_ENABLED")
                hookHeader()
            end
            if event == "ADDON_LOADED" then
                if name == "Blizzard_CooldownViewer" and Keys.Hook() then
                    events.addonWait = false
                    events:UnregisterEvent("ADDON_LOADED")
                end
            end
            if isOn() then
                Keys.Forget(Keys.RESCAN[event])
                Keys.Queue()
            end
        end)
    end
    if not events then return end
    if on ~= (events.on or false) then
        events.on = on
        for _, e in ipairs(Keys.EVENTS) do
            if on then events:RegisterEvent(e) else events:UnregisterEvent(e) end
        end
    end
    -- The viewers come with the game, so they are there by now; on a
    -- client where they load later, wait for them.
    events.addonWait = on and not Keys.Hook()
    if events.addonWait then events:RegisterEvent("ADDON_LOADED") else events:UnregisterEvent("ADDON_LOADED") end
    -- Nothing kept from before it was off: no events said what changed.
    Keys.Forget(true)
    if on then Keys.Queue() else Keys.Clear() end
end

host:On("THEME_CHANGED", function()
    fontGen = fontGen + 1
    if isOn() then Keys.Queue() end
end)

-- For the tests: whether the events are registered, and an item's label.
function Keys.Listening()
    if not events then return false, false end
    return events.on or false, events.addonWait or false
end

function Keys.LabelOf(item)
    return labels[item]
end
