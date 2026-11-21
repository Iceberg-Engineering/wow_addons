-- SealBark core: knows whether the paladin has a Seal up, without reading
-- auras where the modern client makes them secret.
--
-- Two sources, in order of trust:
--  1. Out of combat, when auras are readable, a scan of the player's buffs
--     (seal, its spell ID and when it runs out).
--  2. Always, the player's own casts (UNIT_SPELLCAST_SUCCEEDED): a Seal cast
--     starts a seal, Judgement uses it up, and the seal runs out after its
--     duration. This is what keeps the state right in combat, where auras
--     are secret and must not be read.
--
-- State: Core.seal is nil (unknown), false (no seal) or
-- { spellId =, name =, expires = (GetTime() value, or nil for no limit) }.

local _, ns = ...

local Core = {}
ns.Core = Core

Core.DEFAULT_DURATION = 30 -- classic seals last 30 seconds

-- Classic Seal spell IDs, every rank. Other seals are recognised by name
-- ("Seal of ...", English clients) and remembered once seen.
Core.SEAL_IDS = {
    [20154] = true, [21084] = true, [20287] = true, [20288] = true, [20289] = true, -- Righteousness
    [20290] = true, [20291] = true, [20292] = true, [20293] = true,
    [21082] = true, [20162] = true, [20305] = true, [20306] = true, -- the Crusader
    [20307] = true, [20308] = true,
    [20375] = true, [20915] = true, [20918] = true, [20919] = true, [20920] = true, -- Command
    [20164] = true, -- Justice
    [20165] = true, [20347] = true, [20348] = true, [20349] = true, -- Light
    [20166] = true, [20356] = true, [20357] = true, -- Wisdom
}
Core.JUDGEMENT_IDS = { [20271] = true }

-- Saved data (set by SealBark.lua): learned seal IDs and durations.
local function learned()
    local db = ns.GetDB and ns.GetDB()
    if not db then return { seals = {}, durations = {} } end
    db.learned = db.learned or {}
    db.learned.seals = db.learned.seals or {}
    db.learned.durations = db.learned.durations or {}
    return db.learned
end

local function isSecret(v)
    return issecretvalue ~= nil and issecretvalue(v) and true or false
end
Core.IsSecret = isSecret

-- A plain number or string we may compare, or nil (secret or wrong type).
local function plain(v, kind)
    if v == nil or isSecret(v) or type(v) ~= kind then return nil end
    return v
end

function Core.SpellName(id)
    if not plain(id, "number") then return nil end
    if C_Spell and C_Spell.GetSpellName then
        local ok, name = pcall(C_Spell.GetSpellName, id)
        if ok then return plain(name, "string") end
    end
    return nil
end

function Core.IsSealName(name)
    return plain(name, "string") ~= nil and name:find("^Seal of ") ~= nil
end

function Core.IsSeal(id, name)
    id = plain(id, "number")
    if id and (Core.SEAL_IDS[id] or learned().seals[id]) then return true end
    return Core.IsSealName(name or (id and Core.SpellName(id)))
end

function Core.IsJudgement(id, name)
    id = plain(id, "number")
    if id and Core.JUDGEMENT_IDS[id] then return true end
    name = name or (id and Core.SpellName(id))
    return name == "Judgement" or name == "Judgment"
end

-- Whether this character has any Seal to cast. Retail paladins have no
-- Seals, so the addon stays quiet there. Unknown API: assume yes.
local SEAL_NAMES = { "Seal of Righteousness", "Seal of the Crusader", "Seal of Command", "Seal of Wisdom" }
function Core.KnowsSeal()
    if Core.seenSeal then return true end
    if not IsPlayerSpell then return true end
    local function known(id)
        local ok, yes = pcall(IsPlayerSpell, id)
        return ok and yes == true
    end
    for id in pairs(Core.SEAL_IDS) do
        if known(id) then return true end
    end
    for id in pairs(learned().seals) do
        if known(id) then return true end
    end
    if C_Spell and C_Spell.GetSpellInfo then
        for _, name in ipairs(SEAL_NAMES) do
            local ok, info = pcall(C_Spell.GetSpellInfo, name)
            if ok and type(info) == "table" and not isSecret(info) then return true end
        end
    end
    return false
end

-- Whether buffs may be read now: never in combat, never when the client
-- says auras are secret (reading them then taints the addon).
function Core.AurasReadable()
    if InCombatLockdown and InCombatLockdown() then return false end
    local S = C_Secrets
    if S and S.ShouldAurasBeSecret then
        local ok, secret = pcall(S.ShouldAurasBeSecret)
        if not ok or secret then return false end
    end
    return true
end

local function auraAt(i)
    local A = C_UnitAuras
    if not (A and A.GetAuraDataByIndex) then return nil end
    local aura = A.GetAuraDataByIndex("player", i, "HELPFUL")
    if not aura then return nil end
    if isSecret(aura.name) or isSecret(aura.spellId) or isSecret(aura.expirationTime) then
        error("secret aura")
    end
    return aura
end

local function findSeal()
    for i = 1, 40 do
        local aura = auraAt(i)
        if not aura then break end
        if Core.IsSeal(aura.spellId, aura.name) then
            local exp = plain(aura.expirationTime, "number")
            return {
                spellId = aura.spellId,
                name = aura.name,
                expires = exp and exp > 0 and exp or nil,
                duration = plain(aura.duration, "number"),
            }
        end
    end
    return false
end

-- The seal on the player from their buffs: a seal table, false (none) or
-- nil when the buffs can't be read right now.
function Core.ScanSeal()
    if not Core.AurasReadable() then return nil end
    local ok, result = pcall(findSeal)
    if not ok then return nil end
    return result
end

-- Refreshes the state from the buffs when allowed. Returns true if it did.
function Core.Rescan()
    local seal = Core.ScanSeal()
    if seal == nil then return false end
    if seal then
        Core.seenSeal = true
        local L = learned()
        if plain(seal.spellId, "number") then
            if not Core.SEAL_IDS[seal.spellId] then L.seals[seal.spellId] = true end
            if seal.duration and seal.duration > 0 then L.durations[seal.spellId] = seal.duration end
        end
        seal.duration = nil
    end
    Core.seal = seal
    return true
end

function Core.Duration(id)
    local d = id and learned().durations[id]
    return d or Core.DEFAULT_DURATION
end

-- The player cast a spell (UNIT_SPELLCAST_SUCCEEDED). Secret IDs are ignored.
function Core.OnCast(spellId, now, judgementUsesSeal)
    spellId = plain(spellId, "number")
    if not spellId then return end
    if Core.IsSeal(spellId) then
        Core.seenSeal = true
        Core.seal = { spellId = spellId, name = Core.SpellName(spellId), expires = now + Core.Duration(spellId) }
    elseif judgementUsesSeal and Core.IsJudgement(spellId) then
        Core.seal = false
    end
end

function Core.OnDeath()
    Core.seal = false
end

-- true (sealed), false (no seal) or nil (unknown). A seal past its expiry
-- counts as gone.
function Core.HasSeal(now)
    local seal = Core.seal
    if seal == nil then return nil end
    if not seal then return false end
    if seal.expires and now >= seal.expires then
        Core.seal = false
        return false
    end
    return true
end
