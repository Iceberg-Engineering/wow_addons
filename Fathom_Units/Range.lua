-- Fathom_Units: range to the target as text left of the target frame
-- (roadmap 5.7), such as "8-20 yd". Off by default ("target.range").
--
-- A short ladder of yes/no checks, nearest first; the band is from the
-- farthest check that said "out of range" to the nearest that said "in
-- range" (LibRangeCheck's idea, without the library):
--   - CheckInteractDistance(unit, 3) (about 8 yards) and (unit, 4) (28
--     yards): out of combat only. The API docs mark neither secret nor
--     protected, but on modern clients addon calls are blocked in combat,
--     so the ladder skips them while InCombatLockdown() says so;
--   - C_Spell.IsSpellInRange(spell, "target") for one or two spells the
--     player knows (SPELLS below, C_SpellBook.IsSpellKnown): allowed from
--     addon code in combat (SecretArguments AllowedWhenTainted, not secret
--     returns). Nil (a spell that can't be cast on this target, a heal on
--     an enemy) just skips that step.
-- Not used: UnitInRange (always secret, and 40 yards for group members
-- only), UnitDistanceSquared (group members only, maybe secret), and
-- C_Item.IsItemInRange (restricted on hostile units in combat, and needs
-- items in the bags).
-- Every answer goes through Fathom.Secret first: a secret answer is
-- skipped as if the step weren't there, so in combat the band is coarser,
-- and with no readable answer the text is empty.
--
-- CPU: a C_Timer ticker four times a second, only while the setting is on,
-- Fathom's target frame shows and a target exists (started on OnShow and
-- PLAYER_TARGET_CHANGED, cancelled on OnHide, a lost target or the setting
-- off); each tick makes at most one call per step (four at most) and sets
-- the text only when the band changes. No tables or strings per tick.

local _, ns = ...

local readable = Fathom.Secret.Readable
local number = Fathom.Secret.Number
local plain = Fathom.Secret.Plain
local L = ns.host.L

local EVERY = 0.25

-- Per class: { rank 1 spell ID (Classic Era), range in yards }. The range
-- is used when the game's spell info doesn't give one (melee spells have
-- none: the melee range is about 5 yards). Spells with a minimum range
-- (a hunter's shots, Charge) are left out: their "out of range" means too
-- near as well as too far.
local SPELLS = {
    WARRIOR = { { 78, 5 } },                    -- Heroic Strike
    ROGUE = { { 1752, 5 } },                    -- Sinister Strike
    HUNTER = { { 2973, 5 }, { 1130, 100 } },    -- Raptor Strike, Hunter's Mark
    MAGE = { { 2136, 20 }, { 133, 35 } },       -- Fire Blast, Fireball
    WARLOCK = { { 686, 30 } },                  -- Shadow Bolt
    PRIEST = { { 585, 30 }, { 2050, 40 } },     -- Smite, Lesser Heal
    PALADIN = { { 20271, 10 }, { 635, 40 } },   -- Judgement, Holy Light
    DRUID = { { 5176, 30 }, { 5185, 40 } },     -- Wrath, Healing Touch
    SHAMAN = { { 403, 30 }, { 331, 40 } },      -- Lightning Bolt, Healing Wave
}
ns.RANGE_SPELLS = SPELLS

-- CheckInteractDistance's indices: 3 duel (about 8 yards), 4 follow (28).
local INTERACT = { { 3, 8 }, { 4, 28 } }

local function knows(id)
    local book = C_SpellBook
    local v
    if book and book.IsSpellKnown then
        v = book.IsSpellKnown(id)
    elseif IsPlayerSpell then
        v = IsPlayerSpell(id)
    else
        return false
    end
    return readable(v) and v == true -- secret-ok (checked)
end

-- The spell's own range (talents included) when the game gives a plain
-- one; false for a spell with a minimum range.
local function spellRange(id, fallback)
    local get = C_Spell and C_Spell.GetSpellInfo
    if not get then return fallback end
    local ok, info = pcall(get, id)
    if not ok or type(info) ~= "table" then return fallback end
    local min, max = number(info.minRange), number(info.maxRange)
    if min and min > 0 then return false end
    if max and max > 0 then return math.floor(max + 0.5) end
    return fallback
end

-- The ladder, nearest first: { range, interact index or nil, spell ID or nil }.
local ladder, built = {}, false
local function build()
    for i = #ladder, 1, -1 do ladder[i] = nil end
    for _, c in ipairs(INTERACT) do
        if CheckInteractDistance then ladder[#ladder + 1] = { range = c[2], index = c[1] } end
    end
    local class = plain((select(2, UnitClass("player"))))
    local list = type(class) == "string" and SPELLS[class] -- secret-ok (Plain)
    if list and C_Spell and C_Spell.IsSpellInRange then
        for _, s in ipairs(list) do
            local range = knows(s[1]) and spellRange(s[1], s[2])
            if range then ladder[#ladder + 1] = { range = range, spell = s[1] } end
        end
    end
    table.sort(ladder, function(a, b) return a.range < b.range end)
    built = true
end
ns.RangeLadder = function() if not built then build() end return ladder end

-- The band: lo, hi (hi nil: farther than lo), or nil when nothing could
-- be read.
local function band()
    local combat = InCombatLockdown()
    local lo = 0
    for i = 1, #ladder do
        local c = ladder[i]
        local r
        if c.spell then
            r = plain(C_Spell.IsSpellInRange(c.spell, "target"))
        elseif not combat then
            r = plain(CheckInteractDistance("target", c.index))
        end
        if type(r) == "boolean" then
            if r then
                if c.range > lo then return lo, c.range end
            elseif c.range > lo then
                lo = c.range
            end
        end
    end
    if lo > 0 then return lo, nil end
    return nil
end

local Range = {}
Range.__index = Range

-- uf: the target UnitFrame.
function ns.NewRange(uf)
    local self = setmetatable({ uf = uf }, Range)
    self.text = uf.frame:CreateFontString(nil, "OVERLAY")
    -- Left of the frame, in the gap towards the player frame: above it the
    -- text sat on the player cast bar (Damage and Tank) and below it on the
    -- target cast bar (Healer); tests/fathom/layout.lua.
    self.text:SetPoint("RIGHT", uf.frame, "LEFT", -4, 0)
    self.text:SetJustifyH("RIGHT")
    self.events = CreateFrame("Frame")
    self.events:SetScript("OnEvent", function(_, event)
        if event == "SPELLS_CHANGED" then built = false end
        self.lo, self.hi, self.drawn = nil, nil, false
        self:Refresh()
    end)
    self.tick = function() self:Tick() end
    uf.frame:HookScript("OnShow", function() self:Refresh() end)
    uf.frame:HookScript("OnHide", function() self:Refresh() end)
    self:Style()
    return self
end

function Range:Style()
    local host = ns.host
    host:SetFont(self.text, "body", 11, "OUTLINE")
    self.text:SetTextColor(host:Color("text"))
end

function Range.On()
    local s = ns.host:GetDB().target
    return s.enabled and s.range and true or false
end

-- Events only while the setting is on and Fathom's frame is in use.
function Range:Enable()
    local e = self.events
    e:UnregisterAllEvents()
    if self:On() then
        e:RegisterEvent("PLAYER_TARGET_CHANGED")
        e:RegisterEvent("SPELLS_CHANGED")
    end
    self.lo, self.hi, self.drawn = nil, nil, false
    built = false -- spells learned while the setting was off
    self:Refresh()
end

-- Start or stop the ticker.
function Range:Refresh()
    local want = self:On() and self.uf.frame:IsVisible() and UnitExists("target")
    if want then
        if not self.ticker then self.ticker = C_Timer.NewTicker(EVERY, self.tick) end
        self:Tick()
    else
        if self.ticker then
            self.ticker:Cancel()
            self.ticker = nil
        end
        self:Draw(nil, nil)
    end
end

function Range:Tick()
    if not UnitExists("target") then return self:Draw(nil, nil) end
    if not built then build() end
    local ok, lo, hi = pcall(band)
    if not ok then lo, hi = nil, nil end
    self:Draw(lo, hi)
end

-- Text only when the band changed.
function Range:Draw(lo, hi)
    if self.drawn and lo == self.lo and hi == self.hi then return end
    self.lo, self.hi, self.drawn = lo, hi, true
    if not lo then
        self.text:SetText("")
    elseif hi then
        self.text:SetFormattedText(L["%d-%d yd"], lo, hi)
    else
        self.text:SetFormattedText(L["%d+ yd"], lo)
    end
end
