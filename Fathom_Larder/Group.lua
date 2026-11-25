-- Larder group buff reminder (roadmap 5.6): out of combat, a small box
-- listing what the player can cast that is missing: a class buff on group
-- members, a self buff, a paladin aura or feral form, a healthstone in the
-- bags.
-- Display only, never casts. Off by default (/larder groupbuffs on, or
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
G.CLASSES = {
    PRIEST = {
        { key = "fortitude", kind = "group", english = { "Power Word: Fortitude", "Prayer of Fortitude" },
          ids = { 1243, 1244, 1245, 2791, 10937, 10938 }, also = { 21562, 21564 } },
        { key = "spirit", kind = "group", mana = true, english = { "Divine Spirit", "Prayer of Spirit" },
          ids = { 14752, 14818, 14819, 27841 }, also = { 27681 } },
        { key = "innerFire", kind = "self", english = { "Inner Fire" },
          ids = { 588, 7128, 602, 1006, 10951, 10952 } },
    },
    MAGE = {
        { key = "intellect", kind = "group", mana = true, english = { "Arcane Intellect", "Arcane Brilliance" },
          ids = { 1459, 1460, 1461, 10156, 10157 }, also = { 23028 } },
        { key = "armor", kind = "self", label = "Frost, Ice or Mage Armor",
          english = { "Frost Armor", "Ice Armor", "Mage Armor" },
          ids = { 168, 7300, 7301, 7302, 7320, 10219, 10220, 6117, 22782, 22783 } },
    },
    DRUID = {
        { key = "wild", kind = "group", english = { "Mark of the Wild", "Gift of the Wild" },
          ids = { 1126, 5232, 6756, 5234, 8907, 9884, 9885 }, also = { 21849, 21850 } },
        { key = "omen", kind = "self", english = { "Omen of Clarity" }, ids = { 16864 } },
        { key = "form", kind = "form", label = "Bear or Cat Form", specs = { feral = true, guardian = true },
          known = { 5487, 9634, 768 } },
    },
    PALADIN = {
        { key = "blessing", kind = "group", label = "A blessing",
          english = { "Blessing of Might", "Blessing of Wisdom", "Blessing of Kings", "Blessing of Salvation",
              "Blessing of Light", "Blessing of Sanctuary", "Greater Blessing of Might", "Greater Blessing of Wisdom",
              "Greater Blessing of Kings", "Greater Blessing of Salvation", "Greater Blessing of Light",
              "Greater Blessing of Sanctuary" },
          ids = { 19740, 19834, 19835, 19836, 19837, 19838, 25291, 19742, 19850, 19852, 19853, 19854, 25290,
              20217, 1038, 19977, 19978, 19979, 20911, 20912, 20913, 20914 },
          also = { 25782, 25916, 25894, 25918, 25898, 25895, 25890, 25899 } },
        { key = "aura", kind = "self", label = "A paladin aura", form = true,
          english = { "Devotion Aura", "Retribution Aura", "Concentration Aura", "Shadow Resistance Aura",
              "Frost Resistance Aura", "Fire Resistance Aura", "Sanctity Aura" },
          ids = { 465, 10290, 643, 10291, 1032, 10292, 10293, 7294, 10298, 10299, 10300, 10301, 19746,
              19876, 19895, 19896, 19888, 19897, 19898, 19891, 19899, 19900, 20218 } },
    },
    WARLOCK = {
        { key = "healthstone", kind = "item", label = "A healthstone in your bags",
          known = { 6201, 6202, 5699, 11729, 11730 } }, -- Create Healthstone; items from Data.healthstone
        { key = "armor", kind = "self", label = "Demon Skin or Demon Armor", english = { "Demon Skin", "Demon Armor" },
          ids = { 687, 696, 706, 1086, 11733, 11734, 11735 } },
    },
    HUNTER = {
        { key = "aspect", kind = "self", label = "An aspect",
          english = { "Aspect of the Hawk", "Aspect of the Monkey", "Aspect of the Cheetah", "Aspect of the Pack",
              "Aspect of the Wild", "Aspect of the Beast" },
          ids = { 13165, 14318, 14319, 14320, 14321, 14322, 25296, 13163, 5118, 13159, 20043, 20190, 13161 } },
        { key = "trueshot", kind = "self", english = { "Trueshot Aura" }, ids = { 19506, 20905, 20906 } },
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

-- The group's units to check (the player's own buffs come from the shared
-- list): raid1..n in a raid (the player is one of them), party1..4 in a
-- party, none alone.
local function others()
    local list = {}
    if IsInRaid and IsInRaid() then
        for i = 1, math.min(40, S.Number(GetNumGroupMembers()) or 0) do
            local u = "raid" .. i
            if not (UnitIsUnit and S.Plain(UnitIsUnit(u, "player"))) then list[#list + 1] = u end
        end
    elseif IsInGroup and IsInGroup() then
        for i = 1, 4 do list[#list + 1] = "party" .. i end
    end
    return list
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

local function specKey()
    if not ns.ActiveSpec then return nil end
    local _, spec = ns.ActiveSpec()
    return spec
end

-- What's missing right now, as a list of { entry =, label =, icon =,
-- missing = number of members (group buffs), names = { ... } }; nil when
-- auras can't be read (combat, restricted content).
-- playerClass: the player's class file name (ns.PlayerClass, checked).
function G.Missing(playerClass)
    local entries = G.CLASSES[playerClass or ""]
    if not entries then return {} end
    local buffs = Core.PlayerBuffs()
    if not buffs then return nil end
    local out, group = {}, {}
    local spec = specKey()
    for _, entry in ipairs(entries) do
        local spell = knowsAny(entry.known or entry.ids)
        if spell and (not entry.specs or entry.specs[spec]) then
            local line = { entry = entry, label = G.Label(entry), icon = icon(entry, spell), missing = 0, names = {} }
            if entry.kind == "item" then
                if not hasHealthstone() then out[#out + 1] = line end
            elseif entry.kind == "form" then
                if not shapeshifted() then out[#out + 1] = line end
            else
                local m, has = matcher(entry), false
                for _, aura in ipairs(buffs) do
                    if matches(m, aura.name, aura.spellId) then has = true break end
                end
                if entry.kind == "self" then
                    if not has and not (entry.form and shapeshifted()) then out[#out + 1] = line end
                else
                    if not has and (not entry.mana or hasMana("player")) then
                        line.missing = 1
                        line.names[1] = unitName("player")
                    end
                    line.m = m
                    group[#group + 1] = line
                end
            end
        end
    end
    -- One walk per member covers every group buff.
    if #group > 0 then
        local found, skip, left = {}, {}, 0
        local function visit(name, id)
            for i, line in ipairs(group) do
                if not found[i] and not skip[i] and matches(line.m, name, id) then
                    found[i] = true
                    left = left - 1
                end
            end
            return left == 0 -- every group buff found: stop walking
        end
        for _, u in ipairs(others()) do
            if checkable(u) then
                for i in pairs(found) do found[i] = nil end
                local mana = hasMana(u)
                left = 0
                for i, line in ipairs(group) do
                    skip[i] = line.entry.mana and not mana or nil
                    if not skip[i] then left = left + 1 end
                end
                if left > 0 and Core.EachUnitBuff(u, visit) then
                    for i, line in ipairs(group) do
                        if not found[i] and not skip[i] then
                            line.missing = line.missing + 1
                            line.names[#line.names + 1] = unitName(u)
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
-- The box
---------------------------------------------------------------------------

local box
local ROW, WIDTH, MAX_ROWS = 18, 230, 6
local LEFT, GAP, RIGHT, PAD = 9, 6, 12, 6
local last -- the lines shown, for the tooltip and /larder status

local function on()
    local db = ns.GetDB and ns.GetDB()
    return db and db.groupBuffs == true
end

local function Build()
    local UI = ns.UI
    local f = CreateFrame("Frame", nil, UIParent)
    f:SetSize(WIDTH, 30)
    f:SetFrameStrata("MEDIUM")
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        ns.SaveBoxPosition(self, "groupBuffsPos")
        -- Anchored by its centre again (StartMoving leaves a corner), so a
        -- box that resizes to its text later grows around where it was put.
        ns.ApplyBoxPosition(self, "groupBuffsPos")
    end)
    f:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:SetText(L["Larder: missing buffs"])
        for _, line in ipairs(last or {}) do
            if line.entry.kind == "group" then
                local names = {}
                for i = 1, math.min(8, #line.names) do names[i] = line.names[i] end
                local more = #line.names > 8 and L[" and %d more"]:format(#line.names - 8) or ""
                GameTooltip:AddLine(("%s: %s%s"):format(line.label, table.concat(names, ", "), more), 1, 1, 1, true)
            end
        end
        GameTooltip:AddLine(L["Drag to move. Turn off with /larder groupbuffs off."], 0.7, 0.7, 0.7, true)
        GameTooltip:Show()
    end)
    f:SetScript("OnLeave", function() GameTooltip:Hide() end)

    UI.fill(f, "BACKGROUND", UI.BG, 0.92):SetAllPoints()
    UI.border(f, UI.LINE2)
    local bar = UI.fill(f, "ARTWORK", UI.ACCENT)
    bar:SetPoint("TOPLEFT", 1, -1); bar:SetPoint("BOTTOMLEFT", 1, 1); bar:SetWidth(3)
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

local function Hide()
    if box then box:Hide() end
end

-- The rows' font: Fathom's chosen font and frame text size (host:SetFont;
-- the standalone's own font at 12).
function G.StyleRows(f)
    for _, row in ipairs(f.rows) do
        ns.host:SetFont(row.text, "body", 12)
        row.text:SetTextColor(ns.UI.color(ns.UI.INK))
    end
end

-- The box fits its rows (Linus, 2026-11-25: with a wider font text ran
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
            G.Fit(box, box.rowsShown or 0)
        end)
    end
end

-- Why the box is hidden right now, or nil when the checks should run.
local function HiddenBecause()
    if not on() then return L["turned off (/larder groupbuffs on)"] end
    if InCombatLockdown() then return L["in combat"] end
    if UnitIsDeadOrGhost("player") then return L["dead"] end
    if UnitOnTaxi and UnitOnTaxi("player") then return L["on a flight path"] end
    return nil
end

local errorShown = false
G.refreshes = 0 -- (tests)

function G.Refresh()
    if HiddenBecause() then
        Hide()
        return
    end
    G.refreshes = G.refreshes + 1
    local ok, lines = pcall(G.Missing, ns.PlayerClass and ns.PlayerClass())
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

events:SetScript("OnEvent", function(_, event, _, _, spellID)
    if event == "PLAYER_REGEN_DISABLED" then
        Hide() -- out of combat only; auras can't be read now anyway
        return
    end
    if InCombatLockdown() then return end -- leaving combat checks again
    if event == "UNIT_SPELLCAST_SUCCEEDED" then
        -- Out of combat only (above); a secret ID is no buff of ours.
        local id = S.Number(spellID)
        if not (id and castSpells[id]) then return end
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
        -- listens to (it registers the player's auras only).
        if events.RegisterUnitEvent then
            pcall(events.RegisterUnitEvent, events, "UNIT_SPELLCAST_SUCCEEDED", "player")
        end
        Queue(0.2)
    else
        events:UnregisterAllEvents()
        Hide()
    end
end

-- Fathom's fonts or text size changed (applied with the theme; the
-- standalone never fires this): the new font, then measured again.
ns.host:On("THEME_CHANGED", function()
    if not box then return end
    G.StyleRows(box)
    for _, row in ipairs(box.rows) do
        local words = row.text:GetText()
        row.text:SetText(""); row.text:SetText(words)
    end
    G.Fit(box, box.rowsShown or 0)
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
G.events = events -- (tests)
