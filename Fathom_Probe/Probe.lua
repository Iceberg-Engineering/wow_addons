-- Fathom Probe: a throwaway test addon (roadmap 1.4, not shipped).
--
-- It calls the game APIs Fathom's design depends on, from addon (tainted)
-- code, and records for each one whether it worked with plain values,
-- returned secret values, or raised an error. Run it out of combat, in
-- open-world combat, in a dungeon and in a raid, then paste the report back.
--
--   /probe          run the checks now (and again 2 s into your next fight)
--   /probe auto     also run them 2 s into every fight (toggle)
--   /probe show     open the report window (Ctrl+A, Ctrl+C to copy)
--   /probe clear    forget saved results (do this first after updating the
--                   probe: newer builds write "|" as "||" and record some
--                   values, so old and new lines would mix)
--
-- Each run also tries the game's aura container for addons (roadmap 2.14,
-- AURAS-PLAN.md): makes one CustomAuraContainerTemplate container the way
-- Fathom does (Fathom.AuraRow, when Fathom is loaded; once, in whatever
-- state the first run finds), then SetUnit("target") and UpdateAllAuras
-- (and in combat Fathom's Apply, SetShown and Refresh), lists any step the
-- game refused in Fathom's button drawing, and prints one line saying what
-- worked, out of combat and (2 s into the next fight) in combat. Its icons
-- sit near the top of the screen and follow your target.
--
-- Each run also records what the client tells addon code about where a
-- player listed in Huddle is (the "Huddle location:" lines): field names,
-- value types, counts, empty/zero for place-sounding fields, and error text
-- with digits masked; never a name, text, ID or map. Search in Huddle first,
-- then /probe.
--
-- Each run, and at PLAYER_ENTERING_WORLD, also records the "realmChecks:" lines
-- (only an explicit list of read-only getters is called, and a table's keys
-- are written only when they are known field names):
-- on WoW Forever a character has a first and a last name, so what UnitName,
-- UnitFullName, GetUnitName, GetRealmName, the GUID calls and the server type
-- calls return is recorded as shapes only (type, word count, hyphen, same or
-- different between two calls), never a name, realm, ID or GUID text.
-- Each run also records the shot timer inputs (weapon speed,
-- C_Spell.IsCurrentSpell and C_Spell.IsAutoRepeatSpell by ID and by name;
-- in combat also whether a secret speed can be a bar's range). From login
-- on the probe listens for UNIT_SPELLCAST_START/STOP/FAILED/INTERRUPTED/
-- SUCCEEDED (player), UNIT_RANGEDDAMAGE and START/STOP_AUTOREPEAT_SPELL,
-- and records what each carries, in and out of combat, plus the time between
-- ranged shots and how other casts move the next Auto Shot. To fill it:
--   hunter: Auto Shot on and off out of combat and in combat; some Aimed
--     Shots and Multi-Shots during a run; move during the last half second
--     of a shot once; /reload in the middle of a run with Auto Shot on;
--   wand user: Shoot on and off;
--   warrior or rogue: Shoot Bow/Gun or Throw, if you can;
-- then /probe in combat, and /probe show.
--
-- Rule for this file: anything that may hold a secret is only touched inside
-- a check closure, which runs under pcall. Code outside closures never
-- compares, tests, indexes or iterates a value that came from the game.

local _, ns = ...

local results = {}        -- lines for this session
local seen = {}           -- [context|check|outcome] = true
local autoNext = false
local auraEventSeen = {}  -- [context|unit] = true

local function safe(fn, ...)
    local ok, a = pcall(fn, ...)
    if ok then return a end
end

local function context()
    local parts = { InCombatLockdown() and "combat" or "nocombat" }
    local _, kind = IsInInstance()
    parts[#parts + 1] = kind or "none"
    if safe(function() return C_Secrets.HasSecretRestrictions() end) then parts[#parts + 1] = "restricted" end
    if safe(function() return IsEncounterInProgress() end) then parts[#parts + 1] = "boss" end
    if safe(function() return C_ChallengeMode.IsChallengeModeActive() end) then parts[#parts + 1] = "mythicplus" end
    return table.concat(parts, "/")
end

-- A description of one value that never errors.
local function describeOne(v)
    -- nil first: issecretvalue's argument is Nilable = false.
    if type(v) == "nil" then return "nil" end
    if issecretvalue and issecretvalue(v) then return "SECRET" end
    if type(v) == "table" then
        if issecrettable and issecrettable(v) then return "SECRET-TABLE" end
        if canaccesstable and not canaccesstable(v) then return "NO-ACCESS-TABLE" end
        local anySecret = false
        local ok = pcall(function()
            for _, fv in pairs(v) do
                if issecretvalue(fv) then anySecret = true break end
            end
        end)
        if not ok then return "table(unreadable)" end
        return anySecret and "table(secret fields)" or "table"
    end
    if v == nil then return "nil" end
    return type(v)
end

local function describe(...)
    local n = select("#", ...)
    if n == 0 then return "nothing" end
    local parts = {}
    for i = 1, math.min(n, 11) do
        local ok, d = pcall(describeOne, (select(i, ...)))
        parts[#parts + 1] = ok and d or "describe-failed"
    end
    return table.concat(parts, ",")
end

-- "|" doubled, so a filter like HARMFUL|RAID isn't read as a colour code
-- ("|R") when the lines are shown.
local function record(check, outcome)
    local line = ("%s | %s | %s"):format(context(), (check:gsub("|", "||")), (outcome:gsub("|", "||")))
    if seen[line] then return end
    seen[line] = true
    results[#results + 1] = line
    if FathomProbeDB and FathomProbeDB.results then
        FathomProbeDB.results[line] = true -- events between runs are kept too
    end
end

-- Run fn under pcall and record what it returned or the error. Returns
-- ok plus every return value (nils included).
local function try(check, fn, ...)
    local packed = { n = 0 }
    local function capture(ok, ...)
        packed.n = select("#", ...)
        for i = 1, packed.n do packed[i] = (select(i, ...)) end
        return ok
    end
    local ok = capture(pcall(fn, ...))
    if ok then
        record(check, "ok: " .. describe(unpack(packed, 1, packed.n)))
        return true, unpack(packed, 1, packed.n)
    end
    local msg = describeOne(packed[1]) == "string" and packed[1]:gsub("^.-:%d+: ", "") or "non-string error"
    record(check, "ERROR: " .. msg:sub(1, 140))
    return false
end

-- One widget per check label (reused across runs), so a secret aspect from
-- one check never colours a different check's reading.
local holder = CreateFrame("Frame", nil, UIParent)
holder:SetSize(1, 1)
holder:SetPoint("TOPLEFT", UIParent, "BOTTOMRIGHT", 100, -100) -- off screen
local pool = {}
local function widget(kind, label, template)
    local key = kind .. "|" .. label
    if not pool[key] then
        if kind == "Texture" then
            pool[key] = holder:CreateTexture()
        elseif kind == "FontString" then
            pool[key] = holder:CreateFontString(nil, "ARTWORK", "GameFontNormal")
        else
            pool[key] = CreateFrame(kind, nil, holder, template)
            pool[key]:SetSize(10, 10)
        end
    end
    return pool[key]
end

local function units()
    local list = { "player", "target" }
    if IsInRaid() then
        for i = 1, math.min(GetNumGroupMembers(), 3) do list[#list + 1] = "raid" .. i end
    elseif IsInGroup() then
        for i = 1, math.min(GetNumGroupMembers() - 1, 2) do list[#list + 1] = "party" .. i end
    end
    return list
end

-- Step colour curve: one distinct colour per dispel type ID (0 = none,
-- 1 Magic, 2 Curse, 3 Disease, 4 Poison, ...).
local curve, curveError
local function dispelCurve()
    if curve or curveError then return curve end
    local ok, err = pcall(function()
        local c = C_CurveUtil.CreateColorCurve()
        if c.SetType and Enum.LuaCurveType then c:SetType(Enum.LuaCurveType.Step) end
        local colours = { { 0, 0, 0 }, { 0.2, 0.6, 1 }, { 0.6, 0, 1 }, { 0.6, 0.4, 0 }, { 0, 0.6, 0 }, { 1, 0, 0 } }
        for i, rgb in ipairs(colours) do
            c:AddPoint(i - 1, CreateColor(rgb[1], rgb[2], rgb[3], 1))
        end
        curve = c
    end)
    if not ok then
        curveError = tostring(err)
        record("C_CurveUtil colour curve setup", "ERROR: " .. curveError:sub(1, 140))
    end
    return curve
end

local function healthChecks(unit)
    try("UnitHealth(" .. unit .. ")", UnitHealth, unit)
    try("UnitHealthMax(" .. unit .. ")", UnitHealthMax, unit)
    try("UnitPower(" .. unit .. ")", UnitPower, unit)
    try("UnitPowerMax(" .. unit .. ")", UnitPowerMax, unit)
    try("UnitPower(" .. unit .. ", combo points)", UnitPower, unit, Enum.PowerType.ComboPoints)
    try("StatusBar:SetMinMaxValues(0, UnitHealthMax)", function()
        widget("StatusBar", "max"):SetMinMaxValues(0, UnitHealthMax(unit))
    end)
    try("StatusBar:SetValue(UnitHealth)", function()
        local bar = widget("StatusBar", "hp")
        bar:SetMinMaxValues(0, 100)
        bar:SetValue(UnitHealth(unit))
        return bar:GetValue(), bar.HasSecretAspect and bar:HasSecretAspect(Enum.SecretAspect.BarValue)
    end)
    try("FontString:SetText(UnitHealth)", function() widget("FontString", "hp"):SetText(UnitHealth(unit)) end)
    try("FontString:SetFormattedText(%d, UnitHealth)", function() widget("FontString", "hpf"):SetFormattedText("%d", UnitHealth(unit)) end)
    try("AbbreviateNumbers(UnitHealth)", function() return AbbreviateNumbers(UnitHealth(unit)) end)
    -- Fathom_Units' health percent text (roadmap 2.1).
    try("UnitHealthPercent(" .. unit .. ")", function() return UnitHealthPercent(unit, true) end)
    try("UnitHealthPercent(" .. unit .. ", ScaleTo100)", function()
        local scale = CurveConstants and CurveConstants.ScaleTo100
        local pct = UnitHealthPercent(unit, true, scale)
        widget("FontString", "pct"):SetFormattedText("%.0f%%", pct)
        return pct, scale ~= nil
    end)
    try("UnitReaction(" .. unit .. ",player)", UnitReaction, unit, "player")
end

local function identityChecks(unit)
    try("UnitName(" .. unit .. ")", UnitName, unit)
    try("UnitClass(" .. unit .. ")", UnitClass, unit)
    try("UnitGUID(" .. unit .. ")", UnitGUID, unit)
    try("UnitGroupRolesAssigned(" .. unit .. ")", UnitGroupRolesAssigned, unit)
    try("UnitIsUnit(" .. unit .. ",target)", UnitIsUnit, unit, "target")
    try("UnitThreatSituation(" .. unit .. ")", UnitThreatSituation, unit)
end

local function rangeChecks(unit)
    try("UnitInRange(" .. unit .. ")", UnitInRange, unit)
    try("Texture:SetAlphaFromBoolean(UnitInRange)", function()
        local inRange = UnitInRange(unit)
        widget("Texture", "range"):SetAlphaFromBoolean(inRange, 1, 0.4)
    end)
    try("Texture:SetVertexColorFromBoolean(UnitInRange)", function()
        local inRange = UnitInRange(unit)
        widget("Texture", "rangec"):SetVertexColorFromBoolean(inRange, CreateColor(1, 1, 1, 1), CreateColor(1, 0, 0, 1))
    end)
    -- Group's range fading (3.5) fades its own bars and overlay frame.
    try("StatusBar:SetAlphaFromBoolean(UnitInRange)", function()
        local inRange = UnitInRange(unit)
        widget("StatusBar", "rangebar"):SetAlphaFromBoolean(inRange, 1, 0.4)
    end)
    try("Frame:SetShown(UnitInRange) (expected to fail)", function()
        widget("Frame", "shown"):SetShown(UnitInRange(unit))
    end)
end

local function predictionChecks(unit)
    try("UnitGetIncomingHeals(" .. unit .. ")", UnitGetIncomingHeals, unit)
    try("UnitGetTotalAbsorbs(" .. unit .. ")", UnitGetTotalAbsorbs, unit)
    try("UnitGetDetailedHealPrediction(" .. unit .. ",player,calc)", function()
        local calc = CreateUnitHealPredictionCalculator()
        return UnitGetDetailedHealPrediction(unit, "player", calc)
    end)
    try("StatusBar:SetValue(UnitGetTotalAbsorbs)", function()
        local bar = widget("StatusBar", "absorb")
        bar:SetMinMaxValues(0, UnitHealthMax(unit))
        bar:SetValue(UnitGetTotalAbsorbs(unit))
    end)
    -- What each read returns (how many values, and which are secret), on
    -- a fresh calculator with its default modes, filled for this unit.
    local ok, calc = pcall(CreateUnitHealPredictionCalculator)
    if not ok or calc == nil then return end
    if not pcall(UnitGetDetailedHealPrediction, unit, "player", calc) then return end
    for _, name in ipairs({ "GetIncomingHeals", "GetDamageAbsorbs", "GetHealAbsorbs" }) do
        try("calculator:" .. name .. "() after (" .. unit .. ",player)", function() return calc[name](calc) end)
    end
end

-- The heal prediction calculator (3.3): which methods a fresh one has,
-- its clamp modes before anything sets them (the API docs give no
-- defaults; Fathom sets its own, see Fathom/UnitBars.lua), and the enums.
local CALCULATOR_METHODS = {
    "GetIncomingHeals", "GetDamageAbsorbs", "GetHealAbsorbs",
    "SetDamageAbsorbClampMode", "SetHealAbsorbClampMode", "SetHealAbsorbMode", "SetIncomingHealClampMode",
    "SetIncomingHealOverflowPercent", "SetMaximumHealthMode", "HasSecretValues", "Reset", "SetToDefaults",
}
local CALCULATOR_MODES = {
    "GetDamageAbsorbClampMode", "GetHealAbsorbClampMode", "GetHealAbsorbMode", "GetIncomingHealClampMode",
    "GetIncomingHealOverflowPercent", "GetMaximumHealthMode",
}
local CALCULATOR_ENUMS = {
    "UnitDamageAbsorbClampMode", "UnitHealAbsorbClampMode", "UnitHealAbsorbMode", "UnitIncomingHealClampMode",
    "UnitMaximumHealthMode",
}
-- A plain value as text: numbers and booleans as they are, else its kind.
local function shown(v)
    if type(v) == "nil" then return "nil" end
    if issecretvalue and issecretvalue(v) then return "SECRET" end
    if type(v) == "number" or type(v) == "boolean" then return tostring(v) end
    return describeOne(v)
end
-- Like try, but records the values themselves (shown; plain strings as
-- they are), not only their kinds.
local function tryValues(check, fn, ...)
    local packed = { n = 0 }
    local function capture(...)
        packed.n = select("#", ...)
        for i = 1, packed.n do packed[i] = (select(i, ...)) end
    end
    capture(pcall(fn, ...))
    if not packed[1] then
        local err = packed[2]
        local msg = describeOne(err) == "string" and err:gsub("^.-:%d+: ", "") or "non-string error"
        record(check, "ERROR: " .. msg:sub(1, 140))
        return false
    end
    if packed.n < 2 then
        record(check, "ok: nothing")
        return true
    end
    local parts = {}
    for i = 2, packed.n do
        local v = packed[i]
        local plain = type(v) ~= "nil" and not (issecretvalue and issecretvalue(v))
        parts[#parts + 1] = (plain and type(v) == "string") and v:sub(1, 60) or shown(v)
    end
    record(check, "ok: " .. table.concat(parts, ","))
    return true, unpack(packed, 2, packed.n)
end
local function calculatorChecks()
    record("CreateUnitHealPredictionCalculator exists", tostring(type(CreateUnitHealPredictionCalculator) == "function"))
    record("UnitGetDetailedHealPrediction exists", tostring(type(UnitGetDetailedHealPrediction) == "function"))
    -- Whether Fathom dropped its calculator for the plain getters, and why.
    local bars = Fathom and Fathom.UnitBars
    if bars then
        local why = bars.calculatorDropped
        record("Fathom heal prediction calculator dropped", type(why) == "string" and why or "no")
        -- R3.4: a failed call no longer drops it; the last errors kept.
        -- describeOne checks for a secret first: "nil", "SECRET", "string"...
        local function lastError(err)
            local kind = describeOne(err)
            if kind == "string" then return err:sub(1, 140) end
            return kind == "nil" and "none" or kind
        end
        record("Fathom heal prediction calculator last error", lastError(bars.calculatorError))
        record("Fathom heal prediction getters last error", lastError(bars.gettersError))
    end
    local ok, calc = try("CreateUnitHealPredictionCalculator()", CreateUnitHealPredictionCalculator)
    if not ok or calc == nil then return end
    for _, name in ipairs(CALCULATOR_METHODS) do
        local has, fn = pcall(function() return calc[name] end)
        record("calculator:" .. name .. " exists", tostring(has and type(fn) == "function"))
    end
    for _, name in ipairs(CALCULATOR_MODES) do
        local has, fn = pcall(function() return calc[name] end)
        if has and type(fn) == "function" then
            local got, v = pcall(fn, calc)
            record("calculator:" .. name .. "() default", got and shown(v) or "ERROR")
        else
            record("calculator:" .. name .. "() default", "missing")
        end
    end
    for _, enum in ipairs(CALCULATOR_ENUMS) do
        local t = Enum and Enum[enum]
        local parts = {}
        if type(t) == "table" then
            for k, v in pairs(t) do parts[#parts + 1] = tostring(k) .. "=" .. shown(v) end
            table.sort(parts)
        end
        record("Enum." .. enum, type(t) == "table" and table.concat(parts, ",") or "missing")
    end
end

local function castChecks(unit)
    try("UnitCastingInfo(" .. unit .. ")", UnitCastingInfo, unit)
    try("UnitChannelInfo(" .. unit .. ")", UnitChannelInfo, unit)
    try("cast bar from UnitCastingInfo times", function()
        local _, _, _, startMs, endMs, isTradeskill = UnitCastingInfo(unit)
        if isTradeskill == nil then return "not casting" end
        local bar = widget("StatusBar", "cast")
        bar:SetMinMaxValues(startMs, endMs)
        bar:SetValue(GetTime() * 1000)
        return "drawn"
    end)
    try("cast shield from notInterruptible", function()
        local _, _, _, _, _, isTradeskill, _, notInterruptible = UnitCastingInfo(unit)
        if isTradeskill == nil then return "not casting" end
        widget("Texture", "shield"):SetAlphaFromBoolean(notInterruptible, 1, 0)
        return "drawn"
    end)
    try("channel bar from UnitChannelInfo times", function()
        local _, _, _, startMs, endMs, isTradeskill = UnitChannelInfo(unit)
        if isTradeskill == nil then return "not channelling" end
        local bar = widget("StatusBar", "channel")
        bar:SetMinMaxValues(startMs, endMs)
        bar:SetValue(GetTime() * 1000)
        return "drawn"
    end)
    -- Cast bars (Fathom_Units/CastBar.lua): UnitCastingDuration is
    -- documented SecretReturns = true but was plain in combat (2026-11-25),
    -- SetTimerDuration raises an error when it refuses, and SetMinMaxValues
    -- lets go of a running timer.
    if UnitCastingDuration and issecretvalue then
        try("UnitCastingDuration(" .. unit .. ") while casting", function()
            if select(10, UnitCastingInfo(unit)) == nil then return "not casting" end
            return UnitCastingDuration(unit) -- recorded as SECRET, table or userdata
        end)
        tryValues("StatusBar:SetTimerDuration(UnitCastingDuration(" .. unit .. "))", function() -- taken or not casting
            if select(10, UnitCastingInfo(unit)) == nil then return "not casting" end
            local bar = widget("StatusBar", "castTimer")
            bar:SetTimerDuration(UnitCastingDuration(unit))
            return "taken"
        end)
    end
    if UnitChannelDuration and issecretvalue then
        try("StatusBar:SetTimerDuration(UnitChannelDuration(" .. unit .. ")), then SetMinMaxValues", function()
            if select(11, UnitChannelInfo(unit)) == nil then return "not channelling" end
            local bar = widget("StatusBar", "channelTimer")
            bar:SetTimerDuration(UnitChannelDuration(unit))
            local before = bar.GetTimerDuration and bar:GetTimerDuration()
            bar:SetMinMaxValues(0, 0)
            local after = bar.GetTimerDuration and bar:GetTimerDuration()
            -- Fathom wants: a duration object before, nil after.
            return before, after
        end)
    end
end

local AURA_FIELDS = { "auraInstanceID", "spellId", "name", "icon", "duration", "expirationTime", "applications",
    "dispelName", "sourceUnit", "isFromPlayerOrPlayerPet", "isHelpful", "isHarmful" }

local function auraChecks(unit)
    tryValues("C_Secrets.ShouldAurasBeSecret()", C_Secrets.ShouldAurasBeSecret) -- true or false, not only its kind
    try("C_Secrets.ShouldUnitAuraIndexBeSecret(" .. unit .. ",1,HELPFUL)", function()
        return C_Secrets.ShouldUnitAuraIndexBeSecret(unit, 1, "HELPFUL")
    end)
    for _, filter in ipairs({ "HELPFUL", "HARMFUL", "HELPFUL|PLAYER", "HARMFUL|RAID" }) do
        local where = "(" .. unit .. "," .. filter .. ")"
        try("GetAuraDataByIndex" .. where, C_UnitAuras.GetAuraDataByIndex, unit, 1, filter)
        for _, field in ipairs(AURA_FIELDS) do
            try("aura field " .. field .. " " .. where, function()
                local aura = C_UnitAuras.GetAuraDataByIndex(unit, 1, filter)
                if aura == nil then return "no aura" end
                return aura[field]
            end)
        end
        local function withAura(label, fn)
            try(label .. " " .. where, function()
                local aura = C_UnitAuras.GetAuraDataByIndex(unit, 1, filter)
                if aura == nil then return "no aura" end
                return fn(aura, aura.auraInstanceID)
            end)
        end
        withAura("GetAuraDataByAuraInstanceID", function(_, id) return C_UnitAuras.GetAuraDataByAuraInstanceID(unit, id) end)
        withAura("GetAuraDuration", function(_, id) return C_UnitAuras.GetAuraDuration(unit, id) end)
        withAura("Cooldown:SetCooldownFromDurationObject(GetAuraDuration)", function(_, id)
            widget("Cooldown", "dur", "CooldownFrameTemplate"):SetCooldownFromDurationObject(C_UnitAuras.GetAuraDuration(unit, id))
        end)
        withAura("Cooldown:SetCooldownFromExpirationTime(aura fields)", function(aura)
            widget("Cooldown", "exp", "CooldownFrameTemplate"):SetCooldownFromExpirationTime(aura.expirationTime, aura.duration)
        end)
        withAura("GetAuraApplicationDisplayCount", function(_, id) return C_UnitAuras.GetAuraApplicationDisplayCount(unit, id, 2, 99) end)
        withAura("FontString:SetText(GetAuraApplicationDisplayCount)", function(_, id)
            widget("FontString", "stacks"):SetText(C_UnitAuras.GetAuraApplicationDisplayCount(unit, id, 2, 99))
        end)
        withAura("IsAuraFilteredOutByInstanceID(HELPFUL|RAID)", function(_, id)
            return C_UnitAuras.IsAuraFilteredOutByInstanceID(unit, id, "HELPFUL|RAID")
        end)
        withAura("Texture:SetTexture(aura.icon)", function(aura) widget("Texture", "icon"):SetTexture(aura.icon) end)
        withAura("GetAuraDispelTypeColor", function(_, id)
            local c = dispelCurve()
            if not c then return "no curve" end
            local color = C_UnitAuras.GetAuraDispelTypeColor(unit, id, c)
            if issecretvalue(color) then return color end -- secret-ok: the secrecy check itself
            return color and ("%.1f,%.1f,%.1f"):format(color:GetRGB()) or "nil" -- secret-ok: checked just above
        end)
        withAura("Texture:SetVertexColor(dispel colour)", function(_, id)
            local c = dispelCurve()
            if not c then return "no curve" end
            local color = C_UnitAuras.GetAuraDispelTypeColor(unit, id, c)
            widget("Texture", "dispel"):SetVertexColor(color:GetRGBA())
        end)
    end
    try("GetUnitAuraInstanceIDs(" .. unit .. ",HELPFUL)", function() return C_UnitAuras.GetUnitAuraInstanceIDs(unit, "HELPFUL") end)
end

-- The aura container for addons (2.14): does addon code get to make one,
-- point it at the target and ask for a rebuild, out of combat and in it?
-- With Fathom loaded, the container is made the way Fathom makes its own
-- (Fathom.AuraRow.New, its own initializeFrame), so every hand-over Fathom
-- relies on is tried; initializeFrame runs through securecallfunction,
-- which hides errors, so AuraRow pcalls each step and the probe lists what
-- it refused. In combat the handle's Apply (the group setters), SetShown
-- and Refresh are tried too. The container itself reads the auras in the
-- game's secure code; nothing here reads one. Recorded per context, and
-- said in chat.
local container, handle, containerMadeIn
local rowHolder
local SPEC
local function rowSpec()
    if SPEC then return SPEC end
    SPEC = {
        unit = "target", point = { "TOPLEFT", rowHolder, "TOPLEFT", 0, 0 }, growth = { h = "RIGHT", v = "DOWN" },
        width = 240, spacing = 2,
        groups = {
            { key = "d", filter = "HARMFUL|PLAYER|INCLUDE_NAME_PLATE_ONLY", kind = "harmful", max = 8, size = 24, newLine = true },
            { key = "o", filter = "HARMFUL|!PLAYER|INCLUDE_NAME_PLATE_ONLY", kind = "harmful", max = 8, size = 18, newLine = true,
                candidateFilters = { isFromPlayerOrPlayerPet = false } },
            { key = "b", filter = "HELPFUL", kind = "helpful", stealable = true, max = 8, size = 18, newLine = true },
        },
    }
    return SPEC
end

local hideGen = 0 -- bumped on every run: only the latest run's hide counts

local function auraContainerChecks()
    local said = {}
    local function step(label, check, fn)
        local ok = try(check, fn)
        said[#said + 1] = label .. " " .. (ok and "ok" or "FAILED")
        return ok
    end
    try("C_XMLUtil.GetTemplateInfo(CustomAuraContainerTemplate)", function()
        return C_XMLUtil.GetTemplateInfo("CustomAuraContainerTemplate")
    end)
    local AuraRow = Fathom and Fathom.AuraRow
    if not container then
        local made
        if AuraRow then
            made = step("create (Fathom's way)", "Fathom.AuraRow.New(target, 3 rows)", function()
                rowHolder = CreateFrame("Frame", nil, UIParent)
                rowHolder:SetSize(240, 1)
                rowHolder:SetPoint("TOP", UIParent, "TOP", 0, -140)
                handle = AuraRow.New(rowHolder, rowSpec())
                container = handle.container
            end)
        else
            made = step("create", "CreateFrame(AuraContainer, CustomAuraContainerTemplate)", function()
                local c = CreateFrame("AuraContainer", nil, UIParent, "CustomAuraContainerTemplate")
                c:SetPoint("TOP", UIParent, "TOP", 0, -140)
                c:AddAuraGroup("d", "HARMFUL", { maxFrameCount = 8, initializeFrame = function(b)
                    b:SetSize(24, 24)
                    local t = b:CreateTexture()
                    t:SetAllPoints()
                    b:SetIcon(t)
                end })
                container = c
            end)
        end
        containerMadeIn = InCombatLockdown() and "combat" or "nocombat"
        if not made then
            print("|cffff8000Fathom Probe|r: aura container: " .. table.concat(said, ", ") .. ".")
            return
        end
    end
    -- A row hidden after an earlier in-combat run comes back for this one,
    -- and that run's pending hide no longer counts.
    hideGen = hideGen + 1
    if handle then pcall(handle.SetShown, handle, true) end
    -- From another unit, so SetUnit really changes (the same token does nothing).
    step("SetUnit(target)", "AuraContainer:SetUnit(player then target)", function()
        container:SetUnit("player")
        container:SetUnit("target")
        return container:GetUnit()
    end)
    step("UpdateAllAuras", "AuraContainer:UpdateAllAuras()", function() container:UpdateAllAuras() end)
    if handle and InCombatLockdown() then
        -- What Fathom calls in combat on a settings change or a frame
        -- switched off and on.
        step("Apply", "AuraRow handle:Apply (group setters) in combat", function() handle:Apply(rowSpec()) end)
        step("SetShown", "AuraRow handle:SetShown(false then true) in combat", function()
            handle:SetShown(false)
            handle:SetShown(true)
        end)
        step("Refresh", "AuraRow handle:Refresh() in combat", function() handle:Refresh() end)
    end
    record("aura container made in", containerMadeIn or "not made")
    tryValues("AuraContainer:GetAuraGroupFrameCount(d)", function() return container:GetAuraGroupFrameCount("d") end)
    -- Expected refused while auras are secret (in combat), allowed otherwise.
    try("AuraContainer button:SetAlpha (refused while auras are secret)", function()
        container:GetAuraGroupFrame("d", 1):SetAlpha(1)
    end)
    tryValues("C_Secrets.ShouldAurasBeSecret() (container run)", C_Secrets.ShouldAurasBeSecret)
    -- What the game refused inside Fathom's initializeFrame (or later):
    -- each step's first error, "none" when every hand-over worked.
    if AuraRow and AuraRow.Problems then
        local list = {}
        for what, err in pairs(AuraRow.Problems()) do list[#list + 1] = what .. ": " .. err end
        table.sort(list)
        record("Fathom.AuraRow refused steps", #list == 0 and "none" or table.concat(list, "; "))
        said[#said + 1] = "button steps " .. (#list == 0 and "ok" or ("FAILED: " .. table.concat(list, "; ")))
    end
    print(("|cffff8000Fathom Probe|r: aura container (%s, made %s): %s."):format(
        InCombatLockdown() and "in combat" or "out of combat", containerMadeIn, table.concat(said, ", ")))
    if not InCombatLockdown() then
        print("|cffff8000Fathom Probe|r: now target a mob, put a DoT on it and fight: the icons near the top of the screen should update in combat (yours on the first row).")
    elseif handle then
        -- The in-combat run answers the question: the test row near the top
        -- of the screen has done its job, so it goes after a short look.
        -- (SetShown is what the in-combat step above just proved works.)
        print("|cffff8000Fathom Probe|r: the test icons near the top of the screen hide in 30 seconds.")
        local gen = hideGen
        C_Timer.After(30, function()
            if gen == hideGen then pcall(handle.SetShown, handle, false) end
        end)
    end
end

local function unitChecks(unit)
    if not UnitExists(unit) then return end
    healthChecks(unit)
    identityChecks(unit)
    rangeChecks(unit)
    predictionChecks(unit)
    castChecks(unit)
    auraChecks(unit)
end

-- R3.4, for 1.4b: does the client let addon code compare a secret with
-- nil? Lua itself would answer false; a client that refuses it raises.
-- Fathom checks for nil with type() and then issecretvalue either way;
-- this settles whether that order matters. Getting the value runs under
-- its own pcall ("setup failed: ..."), apart from the answer. Recorded
-- only when the value really is secret (in combat health is); "not secret
-- here" otherwise.
local function errorText(err)
    local msg = describeOne(err) == "string" and err:gsub("^.-:%d+: ", "") or "non-string error"
    return msg:sub(1, 140)
end
-- Error text with every digit run and every run of six or more hex digits
-- (a GUID's last part) masked, so no ID, map or GUID gets saved.
local function maskedErrorText(err)
    return (errorText(err):gsub("%x%x%x%x%x%x+", "#"):gsub("%d+", "#"))
end
local function secretNilCheck(label, get)
    local got, v = pcall(get)
    if not got then return record(label, "setup failed: " .. errorText(v)) end
    if type(v) == "nil" then return record(label, "not secret here (nil)") end
    local known, secret = pcall(issecretvalue, v)
    if not known then return record(label, "setup failed: issecretvalue: " .. errorText(secret)) end
    if not secret then return record(label, "not secret here") end
    local ok, out = pcall(function(x)
        local a = x == nil -- secret-ok: this comparison is what the probe tests
        local b = x ~= nil -- secret-ok: likewise
        return "allowed: == nil gives " .. shown(a) .. ", ~= nil gives " .. shown(b)
    end, v)
    record(label, ok and out or ("ERROR: " .. errorText(out)))
end

local function generalChecks()
    -- issecretvalue's argument is Nilable = false in the API docs: does
    -- it raise on nil, or answer?
    try("issecretvalue(nil)", issecretvalue, nil)
    -- Health of several units, so at least one has a chance to be secret.
    for _, unit in ipairs({ "player", "target", "party1" }) do
        secretNilCheck("secret == nil (number, UnitHealth(" .. unit .. "))", function() return UnitHealth(unit) end)
    end
    secretNilCheck("secret == nil (boolean, calculator clamped)", function()
        local calc = CreateUnitHealPredictionCalculator()
        UnitGetDetailedHealPrediction("player", "player", calc)
        local _, clamped = calc:GetDamageAbsorbs()
        return clamped
    end)
    try("C_Secrets.HasSecretRestrictions()", function() return C_Secrets.HasSecretRestrictions() end)
    try("C_Secrets.GetPowerTypeSecrecy(ComboPoints)", function() return C_Secrets.GetPowerTypeSecrecy(Enum.PowerType.ComboPoints) end)
    try("type() of a secret", function() return type(UnitHealth("player")) end)
    try("GetSpecialization()", GetSpecialization)
    try("C_EditMode.GetLayouts()", function() return C_EditMode.GetLayouts() end)
    record("EditModeManagerFrame exists", tostring(EditModeManagerFrame ~= nil))
    record("ClickCastFrames exists", tostring(ClickCastFrames ~= nil))
    record("C_ClickBindings exists", tostring(C_ClickBindings ~= nil))
    record("ToggleClickBindingFrame exists", tostring(ToggleClickBindingFrame ~= nil))
    record("C_CurveUtil.CreateColorCurve exists", tostring(C_CurveUtil ~= nil and C_CurveUtil.CreateColorCurve ~= nil))
    try("C_Spell.GetSpellCooldown(61304 GCD)", function() return C_Spell.GetSpellCooldown(61304) end)
    try("C_ChatInfo.InChatMessagingLockdown()", function() return C_ChatInfo.InChatMessagingLockdown() end)
end

-- Huddle location check: what does the client tell addon code about where a
-- listed player is? Records field names, value types and counts, for
-- place-sounding fields whether a string is empty or a number is zero, and
-- error text with digits masked; never a name, text, ID or map. Look in
-- Huddle first, then /probe. Every game value is read inside a pcall'd
-- closure; only strings built here are recorded.
local LOCATION_WORDS = { "zone", "area", "map", "location", "position", "distance", "coord", "continent", "instance" }
local function locationChecks()
    local PREFIX = "Huddle location: "
    local sampleIds, sampleCount = {}, 0 -- result IDs by position, only passed as arguments
    local infoReturns = {}               -- what GetSearchResultInfo returned, by position
    local allIds = {}                    -- every result ID of the list, only passed as arguments
    local leaderReturns = {}             -- what GetSearchResultLeaderInfo returned, by position

    -- Client error text with digit and hex runs masked, so no ID or map gets saved.
    local maskedError = maskedErrorText
    local function isReadable(kind) return kind == "table" or kind == "table(secret fields)" end
    local function isPlace(name) -- name is a string
        local low = name:lower()
        for _, word in ipairs(LOCATION_WORDS) do
            if low:find(word, 1, true) then return true end
        end
        return false
    end
    -- A key's text is only ever written when it is a plain identifier.
    local function fieldName(key)
        local kind = describeOne(key)
        if kind == "string" and #key <= 40 and key:match("^[%a_][%w_]*$") then return key, true end
        return "[" .. kind .. "]", false
    end
    -- == "" and == 0 are allowed only after describeOne said plain string or number.
    local function tokenOf(value, name, real)
        local kind = describeOne(value)
        if real and isPlace(name) then
            if kind == "string" then return value == "" and "string(empty)" or "string(non-empty)" end
            if kind == "number" then return value == 0 and "number(zero)" or "number(non-zero)" end
        end
        return kind
    end
    local function readFields(tbl) -- tbl is a readable table
        local map = {}
        for key, value in pairs(tbl) do
            local name, real = fieldName(key)
            map[name] = map[name] or {}
            map[name][tokenOf(value, name, real)] = true
        end
        return map
    end
    local function fieldsText(maps)
        local names, sets = {}, {}
        for _, map in ipairs(maps) do
            for name, tokens in pairs(map) do
                if not sets[name] then
                    sets[name] = {}
                    names[#names + 1] = name
                end
                for token in pairs(tokens) do sets[name][token] = true end
            end
        end
        table.sort(names)
        local parts = {}
        for _, name in ipairs(names) do
            for _, map in ipairs(maps) do
                if not map[name] then sets[name]["nil"] = true end
            end
            local list = {}
            for token in pairs(sets[name]) do list[#list + 1] = token end
            table.sort(list)
            parts[#parts + 1] = name .. ":" .. table.concat(list, "/")
        end
        return table.concat(parts, ",")
    end
    -- Call fn once per ID; returns the CALLS text and what the calls returned.
    local function callAll(ids, count, fn, slot)
        local counts, maps, kept, firstError = {}, {}, {}, nil
        for i = 1, count do
            local ok, ret
            if slot then ok, ret = pcall(fn, ids[i], slot) else ok, ret = pcall(fn, ids[i]) end
            local outcome = "ERROR"
            if ok then
                kept[i] = ret
                local readOk, kind, map = pcall(function()
                    local k = describeOne(ret)
                    if isReadable(k) then return k, readFields(ret) end
                    return k
                end)
                if readOk then
                    outcome = kind
                    if map then maps[#maps + 1] = map end
                else
                    ok, ret = false, kind
                end
            end
            if not ok and not firstError then firstError = maskedError(ret) end
            counts[outcome] = (counts[outcome] or 0) + 1
        end
        local keys = {}
        for outcome in pairs(counts) do keys[#keys + 1] = outcome end
        table.sort(keys)
        local parts = {}
        for _, outcome in ipairs(keys) do parts[#parts + 1] = outcome .. " x" .. counts[outcome] end
        local text = table.concat(parts, ", ")
        local fields = fieldsText(maps)
        if fields ~= "" then text = text .. ": " .. fields end
        if firstError then text = text .. "; first error: " .. firstError end
        return text, kept
    end
    local function line(label, fn)
        local ok, out = pcall(fn)
        if not ok then
            out = "ERROR: " .. maskedError(out)
        elseif type(out) ~= "string" then
            out = "PROBE BUG: outcome is " .. describeOne(out)
        end
        record(PREFIX .. label, out)
    end
    local function perResult(label, name, slot)
        line(label, function()
            local fn = C_LFGList[name]
            if type(fn) ~= "function" then return "missing" end
            if sampleCount == 0 then return "no search results" end
            local text, kept = callAll(sampleIds, sampleCount, fn, slot)
            if name == "GetSearchResultInfo" then infoReturns = kept end
            if name == "GetSearchResultLeaderInfo" then leaderReturns = kept end
            return text
        end)
    end

    if type(C_LFGList) ~= "table" then
        line("C_LFGList", function() return "missing" end)
    else
        line("search results", function()
            local getter, getterName
            if type(C_LFGList.GetFilteredSearchResults) == "function" then
                getter, getterName = C_LFGList.GetFilteredSearchResults, "GetFilteredSearchResults"
            elseif type(C_LFGList.GetSearchResults) == "function" then
                getter, getterName = C_LFGList.GetSearchResults, "GetSearchResults"
            else
                return "missing"
            end
            local ok, first, list = pcall(getter)
            if not ok then return "ERROR: " .. maskedError(first) end
            local kind = describeOne(list)
            if not isReadable(kind) then return "none (list is " .. kind .. ")" end
            if type(list[1]) == "nil" then return "none: search in Huddle first, then /probe again" end
            for i = 1, 500 do
                if type(list[i]) == "nil" then break end
                allIds[i] = list[i]
                if i <= 5 then
                    sampleIds[i] = list[i]
                    sampleCount = i
                end
            end
            return sampleCount .. " sampled (" .. getterName .. ")"
        end)
        perResult("C_LFGList.GetSearchResultInfo fields", "GetSearchResultInfo")
        perResult("C_LFGList.GetSearchResultPlayerInfo(result, 1) fields", "GetSearchResultPlayerInfo", 1)
        perResult("C_LFGList.GetSearchResultLeaderInfo fields", "GetSearchResultLeaderInfo")
        line("C_LFGList.GetActivityInfoTable(listed activity) fields", function()
            local fn = C_LFGList.GetActivityInfoTable
            if type(fn) ~= "function" then return "missing" end
            if sampleCount == 0 then return "no search results" end
            local activityId
            for i = 1, sampleCount do
                local returned = infoReturns[i]
                if isReadable(describeOne(returned)) then
                    local listed = returned.activityIDs
                    if isReadable(describeOne(listed)) then
                        local firstId = listed[1]
                        if describeOne(firstId) == "number" then
                            activityId = firstId
                            break
                        end
                    end
                end
            end
            if type(activityId) == "nil" then return "no readable activity ID" end
            return (callAll({ activityId }, 1, fn))
        end)
        line("C_LFGList place-sounding functions", function()
            local names = {}
            for key, value in pairs(C_LFGList) do
                local name, real = fieldName(key)
                if real and isPlace(name) and describeOne(value) == "function" then names[#names + 1] = name end
            end
            table.sort(names)
            return #names == 0 and "none" or table.concat(names, ",")
        end)
        -- The follow-up lines compare text inside the closures and record
        -- only counts: is areaName a zone name or a subzone name?
        local function plainText(v) return describeOne(v) == "string" and v or nil end
        local function readString(tbl, key) -- tbl[key] when plain text, else nil
            if not isReadable(describeOne(tbl)) then return nil end
            return plainText(tbl[key])
        end
        local function callText(fn) -- a game function's plain-text return, else nil
            if type(fn) ~= "function" then return nil end
            local ok, ret = pcall(fn)
            return ok and plainText(ret) or nil
        end
        line("leader areaName vs zone map names", function()
            if sampleCount == 0 then return "no search results" end
            if type(C_Map) ~= "table" or type(C_Map.GetMapChildrenInfo) ~= "function" then return "missing" end
            local mapType = type(Enum) == "table" and type(Enum.UIMapType) == "table" and Enum.UIMapType or nil
            local zoneType = mapType and mapType.Zone
            if describeOne(zoneType) ~= "number" then return "no zone map type" end
            local continentType = mapType.Continent
            local names, zones = {}, 0
            local function walk(parentId, wantType, cap, fn)
                local ok, list = pcall(C_Map.GetMapChildrenInfo, parentId, wantType, true)
                if not ok or not isReadable(describeOne(list)) then return end
                for i = 1, math.min(#list, cap) do
                    local entry = list[i]
                    if isReadable(describeOne(entry)) then fn(entry) end
                end
            end
            -- Continents: anywhere under the cosmic map (946), else under 947, and
            -- the continent above the player's own map, whatever the top map is.
            local continents, continentCount = {}, 0
            local function addContinent(id)
                if describeOne(id) == "number" and not continents[id] and continentCount < 20 then
                    continents[id] = true
                    continentCount = continentCount + 1
                end
            end
            if describeOne(continentType) == "number" then
                walk(946, continentType, 20, function(c) addContinent(c.mapID) end)
                if continentCount == 0 then walk(947, continentType, 20, function(c) addContinent(c.mapID) end) end
                if type(C_Map.GetBestMapForUnit) == "function" and type(C_Map.GetMapInfo) == "function" then
                    local ok, id = pcall(C_Map.GetBestMapForUnit, "player")
                    for _ = 1, 10 do
                        if not ok or describeOne(id) ~= "number" then break end
                        local iok, mapInfo = pcall(C_Map.GetMapInfo, id)
                        if not iok or not isReadable(describeOne(mapInfo)) then break end
                        if describeOne(mapInfo.mapType) == "number" and mapInfo.mapType == continentType then
                            addContinent(id)
                            break
                        end
                        id = mapInfo.parentMapID
                    end
                end
            end
            for id in pairs(continents) do
                walk(id, zoneType, 1000, function(zone)
                    local name = readString(zone, "name")
                    if name and describeOne(zone.mapType) == "number" and zone.mapType == zoneType
                        and name ~= "" and not names[name] then
                        names[name] = true
                        zones = zones + 1
                    end
                end)
            end
            if zones == 0 then return ("no zone maps (continents %d)"):format(continentCount) end
            local matched, other, empty = 0, 0, 0
            for i = 1, sampleCount do
                local area = readString(leaderReturns[i], "areaName")
                if area == "" then
                    empty = empty + 1
                elseif area then
                    if names[area] then matched = matched + 1 else other = other + 1 end
                end
            end
            return ("zone-name match %d of %d (zone maps %d); not a zone name %d; areaName empty %d"):format(
                matched, matched + other, zones, other, empty)
        end)
        line("own listing areaName vs real zone and subzone", function()
            if sampleCount == 0 then return "no search results" end
            local infoFn, leaderFn = C_LFGList.GetSearchResultInfo, C_LFGList.GetSearchResultLeaderInfo
            if type(infoFn) ~= "function" or type(leaderFn) ~= "function" then return "missing" end
            local zone, sub = callText(GetRealZoneText), callText(_G.GetSubZoneText)
            local own, zoneMatch, subMatch, areaEmpty = 0, 0, 0, 0
            -- The whole list, not only the sample; the first five reuse the sample's reads.
            for i = 1, math.min(#allIds, 500) do
                local info = infoReturns[i]
                if i > sampleCount then
                    local ok, ret = pcall(infoFn, allIds[i])
                    info = ok and ret or nil
                end
                if isReadable(describeOne(info)) and describeOne(info.hasSelf) == "boolean" and info.hasSelf == true then
                    own = own + 1
                    local leader = leaderReturns[i]
                    if i > sampleCount then
                        local ok, ret = pcall(leaderFn, allIds[i])
                        leader = ok and ret or nil
                    end
                    local area = readString(leader, "areaName")
                    if area == "" then areaEmpty = areaEmpty + 1 end
                    if area and area ~= "" and zone and zone ~= "" and area == zone then zoneMatch = zoneMatch + 1 end
                    if area and area ~= "" and sub and sub ~= "" and area == sub then subMatch = subMatch + 1 end
                end
            end
            if own == 0 then return "no own listing" end
            local function yesNo(flag) return flag and "yes" or "no" end
            return ("own listing %d: equals GetRealZoneText %d, equals GetSubZoneText %d; areaName empty %d; "
                .. "GetRealZoneText empty %s, GetSubZoneText empty %s, subzone same as zone %s"):format(own, zoneMatch, subMatch,
                areaEmpty, yesNo(not zone or zone == ""), yesNo(not sub or sub == ""), yesNo(zone ~= nil and zone == sub))
        end)
        line("activity mapID known to C_Map", function()
            if sampleCount == 0 then return "no search results" end
            if type(C_Map) ~= "table" or type(C_Map.GetMapInfo) ~= "function" then return "missing" end
            if type(C_LFGList.GetActivityInfoTable) ~= "function" then return "no activity info (missing)" end
            local known, unknown, doneIds, noId = 0, 0, {}, 0
            for i = 1, sampleCount do
                local info = infoReturns[i]
                local listed = isReadable(describeOne(info)) and info.activityIDs or nil
                local activityId = isReadable(describeOne(listed)) and listed[1] or nil
                if describeOne(activityId) == "number" and not doneIds[activityId] then
                    doneIds[activityId] = true
                    local ok, activity = pcall(C_LFGList.GetActivityInfoTable, activityId)
                    local mapId = ok and isReadable(describeOne(activity)) and activity.mapID or nil
                    if describeOne(mapId) == "number" then
                        local mok, mapInfo = pcall(C_Map.GetMapInfo, mapId)
                        if mok and describeOne(mapInfo) == "table" then known = known + 1 else unknown = unknown + 1 end
                    else
                        noId = noId + 1
                    end
                end
            end
            return ("activities: C_Map knows the mapID %d, does not %d, no mapID %d"):format(known, unknown, noId)
        end)
        -- Is the activity's mapID one of the Classic instance map IDs? Counts only.
        line("activity mapID is a known Classic instance ID", function()
            if sampleCount == 0 then return "no search results" end
            if type(C_LFGList.GetActivityInfoTable) ~= "function" then return "missing" end
            local classic = {}
            for _, id in ipairs({ 36, 43, 33, 48, 34, 90, 47, 129, 189, 70, 209, 349, 109, 230, 229, 429, 289,
                329, 309, 409, 469, 249, 509, 531, 533 }) do classic[id] = true end
            local known, total, doneIds = 0, 0, {}
            for i = 1, sampleCount do
                local info = infoReturns[i]
                local listed = isReadable(describeOne(info)) and info.activityIDs or nil
                local activityId = isReadable(describeOne(listed)) and listed[1] or nil
                if describeOne(activityId) == "number" and not doneIds[activityId] then
                    doneIds[activityId] = true
                    local ok, activity = pcall(C_LFGList.GetActivityInfoTable, activityId)
                    local mapId = ok and isReadable(describeOne(activity)) and activity.mapID or nil
                    if describeOne(mapId) == "number" then
                        total = total + 1
                        if classic[mapId] then known = known + 1 end
                    end
                end
            end
            return ("known %d of %d"):format(known, total)
        end)
    end

    for _, member in ipairs({ "SendWho", "GetWhoInfo", "SetWhoToUi" }) do
        line("C_FriendList." .. member .. " exists", function()
            return tostring(type(C_FriendList) == "table" and type(C_FriendList[member]) == "function")
        end)
    end

    line("C_EncounterJournal.GetDungeonEntrancesForMap(player's map)", function()
        if type(C_EncounterJournal) ~= "table" or type(C_EncounterJournal.GetDungeonEntrancesForMap) ~= "function" then
            return "missing"
        end
        if type(C_Map) ~= "table" or type(C_Map.GetBestMapForUnit) ~= "function" then return "no map (missing)" end
        local mapOk, mapId = pcall(C_Map.GetBestMapForUnit, "player")
        if not mapOk then return "no map (ERROR: " .. maskedError(mapId) .. ")" end
        local mapKind = describeOne(mapId)
        if mapKind ~= "number" then return "no map (" .. mapKind .. ")" end
        local ok, entrances = pcall(C_EncounterJournal.GetDungeonEntrancesForMap, mapId)
        if not ok then return "ERROR: " .. maskedError(entrances) end
        local kind = describeOne(entrances)
        if not isReadable(kind) then return "returned " .. kind end
        local count = #entrances
        if count == 0 then return "count 0" end
        local firstKind = describeOne(entrances[1])
        local first
        if isReadable(firstKind) then
            first = fieldsText({ readFields(entrances[1]) })
            if first == "" then first = "(no fields)" end
        else
            first = "(" .. firstKind .. ")"
        end
        return ("count %d, first: %s"):format(count, first)
    end)
end

-- Realm checks: on WoW Forever a character has a first and a last name, and
-- Fathom's realm read gives the last name. What does each name and realm call
-- return, and how is the server type (PvE, PvP, RP, RP-PvP) read? Recorded as
-- SHAPES only (type, empty or not, word count, hyphen, space, length bucket,
-- same/different between two returns, compared in the closure), never a name,
-- realm, ID or GUID text. Server type values are matched against a fixed word
-- list and recorded as the word that matched, or "other".
local SERVER_WORDS = { "pve", "pvp", "rp", "rppvp", "rppve", "normal", "pvprp", "pverp", "roleplaying" }
local function realmChecks()
    local G = _G
    local PREFIX = "realmChecks: "
    local got = {} -- what each call returned, by key; used for the equalities

    local function bucket(n)
        if n <= 5 then return "1-5" elseif n <= 10 then return "6-10" elseif n <= 20 then return "11-20" end
        return "21+"
    end
    local function words(s)
        local n = 0
        for _ in s:gmatch("%S+") do n = n + 1 end
        return n
    end
    -- vocab: a word list the value may be matched against; small whole
    -- numbers are written as they are only then.
    local function shapeOf(v, vocab)
        local kind = describeOne(v)
        if kind == "number" then
            if vocab and v >= 0 and v <= 9 and v == math.floor(v) then return "number(" .. v .. ")" end
            return "number"
        end
        if kind == "boolean" then return "boolean(" .. tostring(v) .. ")" end
        if kind ~= "string" then return kind end
        if v == "" then return "string(empty)" end
        if vocab then
            local low = (v:lower():gsub("[%s%-_]", ""))
            for _, w in ipairs(vocab) do
                if low == w then return "string(known:" .. w .. ")" end
            end
        end
        return ("string(words=%d,hyphen=%s,space=%s,len=%s)"):format(words(v),
            v:find("-", 1, true) and "yes" or "no", v:find(" ", 1, true) and "yes" or "no", bucket(#v))
    end
    local fieldShapes -- defined below; call() uses it for table values
    local maskedError = maskedErrorText
    local function line(label, fn)
        local ok, out = pcall(fn)
        if not ok then
            out = "ERROR: " .. maskedError(out)
        elseif type(out) ~= "string" then
            out = "PROBE BUG: outcome is " .. describeOne(out)
        end
        record(PREFIX .. label, out)
    end
    -- Call fn(...) once, keep its values in got[key], record each value's shape.
    local function call(label, key, vocab, fn, ...)
        local args = { n = select("#", ...), ... }
        line(label, function()
            if type(fn) ~= "function" then return "missing" end
            local packed = { n = 0 }
            local function capture(ok, ...)
                packed.n = select("#", ...)
                for i = 1, packed.n do packed[i] = (select(i, ...)) end
                return ok
            end
            if not capture(pcall(fn, unpack(args, 1, args.n))) then return "ERROR: " .. maskedError(packed[1]) end
            got[key] = packed
            if packed.n == 0 then return "0 values" end
            local parts = {}
            for i = 1, packed.n do
                parts[#parts + 1] = describeOne(packed[i]) == "table" and fieldShapes(packed[i], vocab) or shapeOf(packed[i], vocab)
            end
            return packed.n .. " values: " .. table.concat(parts, ",")
        end)
    end
    local function val(key, i)
        local p = got[key]
        return p and p[i]
    end
    -- "same" or "different" for two plain strings, else why not.
    local function sameText(a, b)
        local ka, kb = describeOne(a), describeOne(b)
        if ka ~= "string" or kb ~= "string" then return "n/a (" .. ka .. " vs " .. kb .. ")" end
        return a == b and "same" or "different"
    end
    local function lastWord(s)
        if describeOne(s) ~= "string" then return s end
        return s:match("(%S+)%s*$") or ""
    end
    local function joined(a, b)
        if describeOne(a) ~= "string" or describeOne(b) ~= "string" then return nil end
        return a .. "-" .. b
    end
    local function equal(label, fn)
        line("equal: " .. label, function() return sameText(fn()) end)
    end
    local function exists(label, fn)
        line(label .. " exists", function() return tostring(type(fn) == "function") end)
    end
    local function names(prefix, tbl, pattern)
        local list = {}
        for key, value in pairs(tbl) do
            -- The name first: describeOne walks every table it is given.
            if type(key) == "string" and #key <= 60 and (not pattern or key:lower():find(pattern))
                and key:match("^[%a_][%w_]*$") and describeOne(value) == "function" then
                list[#list + 1] = key
            end
        end
        table.sort(list)
        local more = #list > 60 and (" (+" .. (#list - 60) .. " more)") or ""
        for i = #list, 61, -1 do list[i] = nil end
        record(PREFIX .. prefix, #list == 0 and "none" or (table.concat(list, ",") .. more))
    end
    -- As they are, for values that are not personal (build, faction); text capped.
    local function plain(v)
        local kind = describeOne(v)
        if kind == "number" or kind == "boolean" then return tostring(v) end
        if kind == "string" then return '"' .. v:sub(1, 40) .. '"' end
        return kind
    end
    -- A key is written only when it is a known field name of a realm table;
    -- any other (a name or realm could be a key) shows as its type.
    local KNOWN_FIELDS = {}
    for _, k in ipairs({ "realmName", "realmID", "realmAddress", "name", "realm", "isPvP", "isRP", "isHome",
        "isConnected", "isOnline", "isInstance", "faction", "type", "kind", "locale", "region", "timezone",
        "population", "populationState", "battlegroup", "category", "serverType", "realmType" }) do
        KNOWN_FIELDS[k] = true
    end
    function fieldShapes(t, vocab)
        if describeOne(t) ~= "table" then return shapeOf(t, vocab) end
        local list = {}
        for key, value in pairs(t) do
            if type(key) == "string" and KNOWN_FIELDS[key] then
                list[#list + 1] = key .. ":" .. shapeOf(value, vocab)
            else
                list[#list + 1] = "[" .. type(key) .. "]:" .. shapeOf(value, vocab)
            end
        end
        table.sort(list)
        for i = #list, 21, -1 do list[i] = nil end
        return "table " .. table.concat(list, ",")
    end
    local function guidShape(guid)
        if describeOne(guid) ~= "string" then return shapeOf(guid) end
        local KNOWN = { Player = true, Creature = true, Pet = true, Vehicle = true, GameObject = true, Item = true,
            BattlePet = true, Vignette = true, Cast = true, Transport = true }
        local parts, n = {}, 0
        for part in (guid .. "-"):gmatch("([^-]*)-") do
            n = n + 1
            local kind
            if part == "" then kind = "empty"
            elseif part:find("^%d+$") then kind = "digits"
            elseif part:find("^%x+$") then kind = "hex"
            elseif part:find("^%a+$") then kind = "letters"
            else kind = "mixed" end
            if n == 1 then kind = KNOWN[part] and part or ("other-" .. kind) end
            parts[#parts + 1] = kind .. (n == 1 and "" or ("/" .. #part))
        end
        return n .. " parts: " .. table.concat(parts, ",")
    end

    -- Names: the first and last name, and where each call puts them.
    call('UnitName("player")', "unitName", nil, G.UnitName, "player")
    call('UnitFullName("player")', "fullName", nil, G.UnitFullName, "player")
    call('GetUnitName("player", true)', "unitNameTrue", nil, G.GetUnitName, "player", true)
    call('GetUnitName("player", false)', "unitNameFalse", nil, G.GetUnitName, "player", false)
    call("GetRealmName()", "realmName", nil, G.GetRealmName)
    call("GetNormalizedRealmName()", "normRealm", nil, G.GetNormalizedRealmName)
    call("GetRealmID()", "realmID", nil, G.GetRealmID) -- "number", never the value

    -- Client and faction: not personal, recorded as they are.
    line("GetBuildInfo()", function()
        if type(G.GetBuildInfo) ~= "function" then return "missing" end
        local packed = { pcall(G.GetBuildInfo) }
        if not packed[1] then return "ERROR: " .. maskedError(packed[2]) end
        local parts = {}
        for i = 2, 5 do parts[#parts + 1] = plain(packed[i]) end
        return "4 values: " .. table.concat(parts, ",")
    end)
    line('UnitFactionGroup("player")', function()
        if type(G.UnitFactionGroup) ~= "function" then return "missing" end
        local packed = { pcall(G.UnitFactionGroup, "player") }
        if not packed[1] then return "ERROR: " .. maskedError(packed[2]) end
        return "2 values: " .. plain(packed[2]) .. "," .. plain(packed[3])
    end)
    line("FACTION_HORDE / FACTION_ALLIANCE exist", function()
        return type(G.FACTION_HORDE) .. "," .. type(G.FACTION_ALLIANCE)
    end)
    -- Names that exist only on some clients, to tell clients apart without the build number.
    for _, hint in ipairs({ "C_Seasons", "C_SeasonInfo", "C_GameRules", "C_ClassicSeason" }) do
        line("Forever hint: " .. hint, function() return describeOne(G[hint]) end)
    end

    -- The player's GUID and what the game says about it.
    call('UnitGUID("player")', "guid", nil, G.UnitGUID, "player")
    line('UnitGUID("player") parts', function()
        if val("guid", 1) == nil then return "no GUID" end
        return guidShape(val("guid", 1))
    end)
    call("GetPlayerInfoByGUID(guid)", "byGuid", nil, G.GetPlayerInfoByGUID, val("guid", 1))
    local cpi = type(G.C_PlayerInfo) == "table" and G.C_PlayerInfo or nil
    exists("C_PlayerInfo.GetPlayerInfoByGUID", cpi and cpi.GetPlayerInfoByGUID)
    call("C_PlayerInfo.GetPlayerInfoByGUID(guid)", "cpiByGuid", nil, cpi and cpi.GetPlayerInfoByGUID, val("guid", 1))
    exists("C_PlayerInfo.GetName", cpi and cpi.GetName)
    line("C_PlayerInfo.GetName(PlayerLocation from guid)", function()
        if not (cpi and type(cpi.GetName) == "function") then return "missing" end
        local PL = G.PlayerLocation
        if type(PL) ~= "table" or type(PL.CreateFromGUID) ~= "function" then return "no PlayerLocation:CreateFromGUID" end
        local loc = PL:CreateFromGUID(val("guid", 1))
        local name = cpi.GetName(loc)
        got.cpiName = { name, n = 1 }
        return "1 value: " .. shapeOf(name)
    end)

    -- Realm API: its keys, and what the current realm's info looks like.
    local cri = type(G.C_RealmInfo) == "table" and G.C_RealmInfo or nil
    -- The realm and server tables: their keys, and the read-only getters on
    -- this explicit list that take no arguments, each called once. Nothing
    -- else in them is called, whatever its name.
    local REALM_TABLES = { "C_RealmInfo", "C_RealmList", "C_Realm", "C_ServerInfo" }
    local REALM_GETTERS = {
        C_RealmInfo = { "GetRealmID", "GetServerType", "GetRealmType" },
        C_ServerInfo = { "GetServerKind", "GetServerType" },
    }
    for _, tname in ipairs(REALM_TABLES) do
        local tbl = type(G[tname]) == "table" and G[tname] or nil
        line(tname .. " keys that are functions", function()
            if not tbl then return "missing" end
            local list = {}
            for key, value in pairs(tbl) do
                if type(key) == "string" and #key <= 60 and key:match("^[%a_][%w_]*$") and describeOne(value) == "function" then
                    list[#list + 1] = key
                end
            end
            table.sort(list)
            local more = #list > 60 and (" (+" .. (#list - 60) .. " more)") or ""
            for i = #list, 61, -1 do list[i] = nil end
            return #list == 0 and "none" or (table.concat(list, ",") .. more)
        end)
        if tbl then
            line(tname .. " other keys", function()
                local list = {}
                for key, value in pairs(tbl) do
                    if type(key) == "string" and #key <= 60 and key:match("^[%a_][%w_]*$") and describeOne(value) ~= "function" then
                        list[#list + 1] = key .. ":" .. describeOne(value)
                    end
                end
                table.sort(list)
                for i = #list, 41, -1 do list[i] = nil end
                return #list == 0 and "none" or table.concat(list, ",")
            end)
            for _, key in ipairs(REALM_GETTERS[tname] or {}) do
                -- Small whole numbers are written only where they may be a server type, never an ID.
                if type(tbl[key]) == "function" then
                    call(tname .. "." .. key .. "() with no arguments", "realmGetter", (not key:find("ID")) and SERVER_WORDS or nil, tbl[key])
                end
            end
        end
    end
    line("C_RealmInfo.GetCurrentRealmInfo()", function()
        if not (cri and type(cri.GetCurrentRealmInfo) == "function") then return "missing" end
        local packed = { pcall(cri.GetCurrentRealmInfo) }
        if not packed[1] then return "ERROR: " .. maskedError(packed[2]) end
        return fieldShapes(packed[2])
    end)
    line("C_RealmInfo.GetRealmInfoByID(GetRealmID())", function()
        if not (cri and type(cri.GetRealmInfoByID) == "function") then return "missing" end
        if describeOne(val("realmID", 1)) ~= "number" then return "no realm ID" end
        local packed = { pcall(cri.GetRealmInfoByID, val("realmID", 1)) }
        if not packed[1] then return "ERROR: " .. maskedError(packed[2]) end
        return fieldShapes(packed[2])
    end)

    -- Server type candidates (PvE, PvP, RP, RP-PvP).
    call("GetServerType()", "serverType", SERVER_WORDS, G.GetServerType)
    call("GetRealmType()", "realmType", SERVER_WORDS, G.GetRealmType)
    call("IsWarModeFeatureEnabled()", "warMode", nil, G.IsWarModeFeatureEnabled)
    local cpvp = type(G.C_PvP) == "table" and G.C_PvP or nil
    call("C_PvP.IsWarModeFeatureEnabled()", "cWarMode", nil, cpvp and cpvp.IsWarModeFeatureEnabled)
    call("C_PvP.IsPVPMap()", "pvpMap", nil, cpvp and cpvp.IsPVPMap)
    -- The scans over every global: out of combat only. They don't depend on
    -- combat, and in a boss fight the game stops a script that runs too long.
    if not (type(G.InCombatLockdown) == "function" and G.InCombatLockdown()) then
        line("global REALM_TYPE_*/server type strings", function()
            local list = {}
            local KNOWN = { PVP = true, PVE = true, RP = true, RPPVP = true, NORMAL = true, PVPRP = true }
            for key, value in pairs(G) do
                if type(key) == "string" and #key <= 60
                    and (key:find("^REALM_TYPE") or key:find("^SERVER_TYPE") or KNOWN[key])
                    and key:match("^[%a_][%w_]*$") and describeOne(value) == "string" then
                    list[#list + 1] = key .. "=" .. shapeOf(value)
                end
            end
            table.sort(list)
            return #list == 0 and "none" or table.concat(list, ";")
        end)
        names("global functions named *realm*", G, "realm")
        names("global functions named *server*", G, "server")
    end

    -- The equalities that answer the question.
    equal("UnitFullName value 2 vs GetNormalizedRealmName()", function() return val("fullName", 2), val("normRealm", 1) end)
    equal("UnitFullName value 2 vs GetRealmName()", function() return val("fullName", 2), val("realmName", 1) end)
    equal("GetRealmName() vs GetNormalizedRealmName()", function() return val("realmName", 1), val("normRealm", 1) end)
    equal("UnitName value 1 vs UnitFullName value 1", function() return val("unitName", 1), val("fullName", 1) end)
    equal("UnitName value 2 vs UnitFullName value 2", function() return val("unitName", 2), val("fullName", 2) end)
    equal("GetUnitName(true) vs UnitName-UnitFullName value 2", function()
        return val("unitNameTrue", 1), joined(val("unitName", 1), val("fullName", 2))
    end)
    equal("GetUnitName(true) vs UnitName-GetNormalizedRealmName()", function()
        return val("unitNameTrue", 1), joined(val("unitName", 1), val("normRealm", 1))
    end)
    equal("GetUnitName(true) vs GetUnitName(false)", function() return val("unitNameTrue", 1), val("unitNameFalse", 1) end)
    equal("GetUnitName(false) vs UnitName value 1", function() return val("unitNameFalse", 1), val("unitName", 1) end)
    equal("GetPlayerInfoByGUID name vs UnitName value 1", function() return val("byGuid", 6), val("unitName", 1) end)
    equal("last word of GetPlayerInfoByGUID name vs UnitFullName value 2", function()
        return lastWord(val("byGuid", 6)), val("fullName", 2)
    end)
    equal("GetPlayerInfoByGUID realm vs UnitFullName value 2", function() return val("byGuid", 7), val("fullName", 2) end)
    -- Does a call put the surname after a space, as "First Last"?
    local function spaced(a, b)
        if describeOne(a) ~= "string" or describeOne(b) ~= "string" then return nil end
        return a .. " " .. b
    end
    for _, src in ipairs({
        { "GetUnitName(true)", "unitNameTrue", 1 }, { "GetUnitName(false)", "unitNameFalse", 1 },
        { "GetPlayerInfoByGUID name", "byGuid", 6 }, { "GetPlayerInfoByGUID realm", "byGuid", 7 },
    }) do
        local label, key, i = src[1], src[2], src[3]
        equal(label .. " vs UnitName value 1 .. space .. UnitFullName value 2", function()
            return val(key, i), spaced(val("unitName", 1), val("fullName", 2))
        end)
        equal(label .. " vs UnitName value 1 .. hyphen .. UnitFullName value 2", function()
            return val(key, i), joined(val("unitName", 1), val("fullName", 2))
        end)
    end
    equal("GetPlayerInfoByGUID realm vs UnitName value 1", function() return val("byGuid", 7), val("unitName", 1) end)
    equal("GetPlayerInfoByGUID name vs GetUnitName(true)", function() return val("byGuid", 6), val("unitNameTrue", 1) end)
    equal("C_PlayerInfo.GetName vs GetUnitName(true)", function() return val("cpiName", 1), val("unitNameTrue", 1) end)
end

-- Shot timer checks. What a shot timer needs, in and out of combat: the cast
-- event for Auto Shot, wand Shoot and Shoot Bow/Gun/Crossbow/Throw, the
-- auto-repeat events, and the ranged weapon speed reads. Event handlers
-- record only kinds and plain values built here; every game value is read
-- inside a pcall'd closure.
local SHOT_SPELLS = {
    [75] = "Auto Shot", [5019] = "Shoot", [2480] = "Shoot Bow", [7918] = "Shoot Gun",
    [7919] = "Shoot Crossbow", [2764] = "Throw",
}
local SHOT_SPELL_ORDER = { 75, 5019, 2480, 7918, 7919, 2764 }

-- The last readable ranged weapon speed (UnitRangedDamage's first return),
-- kept from out of combat, where it is plain; in combat it is secret and the
-- cache is left alone.
local rangedSpeed
local function cacheSpeed()
    pcall(function()
        local speed = UnitRangedDamage("player")
        if describeOne(speed) == "number" then rangedSpeed = speed end
    end)
end

-- C_Spell.IsAutoRepeatSpell and IsCurrentSpell for Auto Shot and Shoot, by
-- ID and by name. Recorded while Auto Shot is on and while it is off, in and
-- out of combat, the lines say whether IsAutoRepeatSpell means "is on right
-- now" or "is an auto-repeat spell". The prefix names the moment.
local STATE_SPELLS = { { 75, "Auto Shot" }, { 5019, "Shoot" } }
local function spellState(prefix)
    for _, spell in ipairs(STATE_SPELLS) do
        for _, fn in ipairs({ "IsAutoRepeatSpell", "IsCurrentSpell" }) do
            for _, arg in ipairs(spell) do
                local text = type(arg) == "string" and ('"' .. arg .. '"') or tostring(arg)
                tryValues(prefix .. "C_Spell." .. fn .. "(" .. text .. ")", function() return C_Spell[fn](arg) end)
            end
        end
    end
end

-- In combat: can a secret ranged speed be a status bar's range? A bar from
-- the widget pool; the speed is only read inside the closure.
local function secretBarRange()
    local ok, out = pcall(function()
        local bar = widget("StatusBar", "speedrange")
        local speed = UnitRangedDamage("player")
        local kind = describeOne(speed)
        bar:SetMinMaxValues(0, speed)
        bar:SetValue(1)
        return kind
    end)
    record("StatusBar:SetMinMaxValues(0, UnitRangedDamage speed), SetValue(1)",
        ok and ("ok (speed was " .. out .. ")") or ("ERROR: " .. errorText(out)))
end

local function shotChecks()
    for _, name in ipairs({ "CombatLogGetCurrentEventInfo", "UnitAttackSpeed", "UnitRangedDamage", "IsCurrentSpell",
        "IsAutoRepeatSpell", "IsAutoRepeatAction", "GetTime" }) do
        record(name .. " exists", tostring(type(_G[name]) == "function"))
    end
    record("C_Spell.IsCurrentSpell exists", tostring(C_Spell ~= nil and type(C_Spell.IsCurrentSpell) == "function"))
    record("C_Spell.IsAutoRepeatSpell exists", tostring(C_Spell ~= nil and type(C_Spell.IsAutoRepeatSpell) == "function"))
    -- The ranged weapon's speed.
    cacheSpeed()
    tryValues("UnitRangedDamage(player)", UnitRangedDamage, "player")
    spellState("")
    if InCombatLockdown() then secretBarRange() end
    -- Whether the id or the name works, for the spells that make a ranged shot.
    for _, id in ipairs(SHOT_SPELL_ORDER) do
        tryValues("C_Spell.GetSpellName(" .. id .. ")", function() return C_Spell.GetSpellName(id) end)
        tryValues("IsPlayerSpell(" .. id .. ") known to this character", function() return IsPlayerSpell(id) end)
    end
    try("GetTime()", GetTime)
end

local shotFrame = CreateFrame("Frame")
local shotRegistered = false
local function registerShotEvents()
    if shotRegistered then return end
    shotRegistered = true
    for _, event in ipairs({ "START_AUTOREPEAT_SPELL", "STOP_AUTOREPEAT_SPELL" }) do
        local ok, err = pcall(shotFrame.RegisterEvent, shotFrame, event)
        record("RegisterEvent(" .. event .. ")", ok and "ok" or ("ERROR: " .. errorText(err)))
    end
    for _, event in ipairs({ "UNIT_SPELLCAST_START", "UNIT_SPELLCAST_STOP", "UNIT_SPELLCAST_FAILED",
        "UNIT_SPELLCAST_INTERRUPTED", "UNIT_SPELLCAST_SUCCEEDED", "UNIT_RANGEDDAMAGE" }) do
        local ok, err = pcall(shotFrame.RegisterUnitEvent, shotFrame, event, "player")
        record("RegisterUnitEvent(" .. event .. ", player)", ok and "ok" or ("ERROR: " .. errorText(err)))
    end
end

-- Ranged shots: the time since the previous one of the same spell, and the
-- other casts that came between. Times are plain numbers from GetTime(),
-- shown to 0.01 s; only the first 12 of each per context.
local CAST_EVENTS = {
    UNIT_SPELLCAST_START = true, UNIT_SPELLCAST_STOP = true, UNIT_SPELLCAST_FAILED = true,
    UNIT_SPELLCAST_INTERRUPTED = true, UNIT_SPELLCAST_SUCCEEDED = true,
}
local MAX_TIMED = 12
local lastShot = {}      -- [spell id text] = GetTime() of its last SUCCEEDED
local lastAutoShot       -- GetTime() of the last Auto Shot SUCCEEDED
local sinceAutoShot = {} -- other casts since the last Auto Shot, as text
local timedCount = {}    -- [context|kind] = lines recorded

local function shortEvent(event) return (event:gsub("^UNIT_SPELLCAST_", "")) end

local function shotTiming(label, now)
    cacheSpeed()
    local previous = lastShot[label]
    lastShot[label] = now
    local between = label == "75" and table.concat(sinceAutoShot, "; ") or ""
    if label == "75" then
        lastAutoShot = now
        wipe(sinceAutoShot)
    end
    if not previous then return end
    local key = context() .. "|shot " .. label
    timedCount[key] = (timedCount[key] or 0) + 1
    if timedCount[key] > MAX_TIMED then return end
    local outcome = ("%.2f s since the previous, cached UnitRangedDamage speed %s"):format(
        now - previous, rangedSpeed and ("%.2f"):format(rangedSpeed) or "none yet")
    if between ~= "" then outcome = outcome .. ", between: " .. between end
    record(("shot interval spell %s #%02d"):format(label, timedCount[key]), outcome)
end

local function otherCast(event, id, now)
    local name
    pcall(function()
        local got = C_Spell.GetSpellName(id)
        if describeOne(got) == "string" then name = got:sub(1, 40) end
    end)
    local after = lastAutoShot and ("%.2f"):format(now - lastAutoShot)
    local key = context() .. "|other"
    timedCount[key] = (timedCount[key] or 0) + 1
    if timedCount[key] <= MAX_TIMED then
        record(("other cast #%02d"):format(timedCount[key]), ("%s %s, %s"):format(shortEvent(event),
            name or "name unreadable", after and (after .. " s after the last Auto Shot") or "no Auto Shot yet"))
    end
    if after and #sinceAutoShot < 4 then
        sinceAutoShot[#sinceAutoShot + 1] = ("%s %s +%s"):format(name or "?", shortEvent(event), after)
    end
end

-- A player cast event: the payload kinds, whether it is a ranged shot spell
-- (the ID is only compared inside a pcall), and the timing.
local function castEvent(event, a1, a2, a3)
    record(event .. " payload (player)", describe(a1, a2, a3))
    local ok, label = pcall(function()
        if SHOT_SPELLS[a3] then return tostring(a3) end -- secret-ok: inside this pcall; an error is the answer
        return false
    end)
    if not ok then return record(event .. " spell id lookup", "ERROR: " .. errorText(label)) end
    local now = safe(GetTime)
    if label then
        record(event .. " spell " .. label .. " (" .. SHOT_SPELLS[tonumber(label)] .. ")", "seen")
        if event == "UNIT_SPELLCAST_SUCCEEDED" and now then shotTiming(label, now) end
    elseif now then
        otherCast(event, a3, now)
    end
end

shotFrame:SetScript("OnEvent", function(_, event, a1, a2, a3)
    if CAST_EVENTS[event] then
        castEvent(event, a1, a2, a3)
    elseif event == "UNIT_RANGEDDAMAGE" then
        record(event, "fired")
        cacheSpeed()
    elseif event == "START_AUTOREPEAT_SPELL" or event == "STOP_AUTOREPEAT_SPELL" then
        record(event, "fired")
        spellState(event .. ": ")
    end
end)

local function runAll()
    pcall(generalChecks)
    local realmOk, realmErr = pcall(realmChecks)
    if not realmOk then record("realmChecks", "PROBE BUG: " .. tostring(realmErr):sub(1, 140)) end
    local calcOk, calcErr = pcall(calculatorChecks)
    if not calcOk then record("calculatorChecks", "PROBE BUG: " .. tostring(calcErr):sub(1, 140)) end
    local acOk, acErr = pcall(auraContainerChecks)
    if not acOk then record("auraContainerChecks", "PROBE BUG: " .. tostring(acErr):sub(1, 140)) end
    local locOk, locErr = pcall(locationChecks)
    if not locOk then record("locationChecks", "PROBE BUG: " .. tostring(locErr):sub(1, 140)) end
    local shOk, shErr = pcall(shotChecks)
    if not shOk then record("shotChecks", "PROBE BUG: " .. tostring(shErr):sub(1, 140)) end
    for _, unit in ipairs(units()) do
        local ok, err = pcall(unitChecks, unit)
        if not ok then record("unitChecks(" .. unit .. ")", "PROBE BUG: " .. tostring(err):sub(1, 140)) end
    end
    local _, _, _, build = GetBuildInfo()
    FathomProbeDB.results = FathomProbeDB.results or {}
    if FathomProbeDB.build ~= build then
        FathomProbeDB.results = {}
        FathomProbeDB.build = build
    end
    for _, line in ipairs(results) do
        FathomProbeDB.results[line] = true
    end
    local total = 0
    for _ in pairs(FathomProbeDB.results) do total = total + 1 end
    print(("|cffff8000Fathom Probe|r: %d lines saved (%s). /probe show to copy them."):format(total, context()))
end

-- Blocked actions are not caught by pcall; record them.
local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:RegisterEvent("PLAYER_REGEN_DISABLED")
events:RegisterEvent("ADDON_ACTION_BLOCKED")
events:RegisterEvent("ADDON_ACTION_FORBIDDEN")
events:RegisterUnitEvent("UNIT_AURA", "player", "target", "party1", "raid1")
events:RegisterUnitEvent("UNIT_IN_RANGE_UPDATE", "party1", "raid1")
events:SetScript("OnEvent", function(_, event, a1, a2)
    if event == "PLAYER_ENTERING_WORLD" then
        -- A /reload in the middle of a run: is Auto Shot still on?
        record(event, ("fired, isInitialLogin=%s, isReloadingUi=%s"):format(shown(a1), shown(a2)))
        cacheSpeed()
        spellState("PLAYER_ENTERING_WORLD: ")
        local ok, err = pcall(realmChecks)
        if not ok then record("realmChecks", "PROBE BUG: " .. tostring(err):sub(1, 140)) end
    elseif event == "ADDON_LOADED" and a1 == "Fathom_Probe" then
        FathomProbeDB = FathomProbeDB or {}
        local _, _, _, build = GetBuildInfo()
        if FathomProbeDB.build ~= build then
            FathomProbeDB.results = {}
            FathomProbeDB.build = build
        end
        FathomProbeDB.results = FathomProbeDB.results or {}
    elseif event == "PLAYER_LOGIN" then
        -- Is the spec known yet at login? (Fathom re-resolves the profile at
        -- the first PLAYER_ENTERING_WORLD in case it isn't.)
        try("GetSpecialization() at PLAYER_LOGIN", GetSpecialization)
        registerShotEvents()
    elseif event == "PLAYER_REGEN_DISABLED" then
        if autoNext or FathomProbeDB.auto then
            autoNext = false
            C_Timer.After(2, runAll)
        end
    elseif event == "ADDON_ACTION_BLOCKED" or event == "ADDON_ACTION_FORBIDDEN" then
        if a1 == "Fathom_Probe" then record(event, tostring(a2)) end
    elseif event == "UNIT_AURA" then
        local key = context() .. "|" .. tostring(a1)
        if auraEventSeen[key] then return end
        auraEventSeen[key] = true
        local info = a2
        record("UNIT_AURA updateInfo (" .. a1 .. ")", describe(info))
        try("UNIT_AURA isFullUpdate (" .. a1 .. ")", function() return info.isFullUpdate end)
        try("UNIT_AURA addedAuras (" .. a1 .. ")", function() return info.addedAuras end)
        try("UNIT_AURA addedAuras[1].auraInstanceID (" .. a1 .. ")", function()
            return info.addedAuras and info.addedAuras[1] and info.addedAuras[1].auraInstanceID
        end)
        try("UNIT_AURA updatedAuraInstanceIDs (" .. a1 .. ")", function() return info.updatedAuraInstanceIDs end)
        try("UNIT_AURA removedAuraInstanceIDs (" .. a1 .. ")", function() return info.removedAuraInstanceIDs end)
    elseif event == "UNIT_IN_RANGE_UPDATE" then
        record("UNIT_IN_RANGE_UPDATE payload", describe(a2))
    end
end)

-- Report window
local window
local function show()
    if not window then
        window = CreateFrame("Frame", "FathomProbeWindow", UIParent, "BackdropTemplate")
        window:SetSize(720, 440)
        window:SetPoint("CENTER")
        window:SetFrameStrata("DIALOG")
        window:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
        window:SetBackdropColor(0.08, 0.06, 0.04, 0.95)
        window:SetBackdropBorderColor(1, 0.5, 0, 1)
        window:EnableMouse(true)
        window:SetMovable(true)
        window:RegisterForDrag("LeftButton")
        window:SetScript("OnDragStart", window.StartMoving)
        window:SetScript("OnDragStop", window.StopMovingOrSizing)
        local close = CreateFrame("Button", nil, window, "UIPanelCloseButton")
        close:SetPoint("TOPRIGHT", 2, 2)
        local scroll = CreateFrame("ScrollFrame", nil, window, "UIPanelScrollFrameTemplate")
        scroll:SetPoint("TOPLEFT", 10, -28)
        scroll:SetPoint("BOTTOMRIGHT", -30, 10)
        local edit = CreateFrame("EditBox", nil, scroll)
        edit:SetMultiLine(true)
        edit:SetAutoFocus(false)
        edit:SetFontObject("ChatFontNormal")
        edit:SetWidth(670)
        edit:SetScript("OnEscapePressed", function() window:Hide() end)
        scroll:SetScrollChild(edit)
        window.edit = edit
        local title = window:CreateFontString(nil, "ARTWORK", "GameFontNormal")
        title:SetPoint("TOPLEFT", 10, -8)
        title:SetText("Fathom Probe: Ctrl+A, Ctrl+C, then paste it to Claude")
        tinsert(UISpecialFrames, "FathomProbeWindow")
    end
    local all = {}
    for line in pairs(FathomProbeDB.results or {}) do all[#all + 1] = line end
    table.sort(all)
    window.edit:SetText(("Fathom Probe report, build %s, %d lines\n%s"):format(tostring(FathomProbeDB.build), #all, table.concat(all, "\n")))
    window:Show()
    window.edit:HighlightText()
    window.edit:SetFocus()
end

SLASH_FATHOMPROBE1 = "/probe"
SlashCmdList.FATHOMPROBE = function(msg)
    msg = (msg or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
    if msg == "show" then
        show()
    elseif msg == "clear" then
        FathomProbeDB.results = {}
        wipe(results)
        wipe(seen)
        wipe(auraEventSeen)
        print("|cffff8000Fathom Probe|r: cleared.")
    elseif msg == "auto" then
        FathomProbeDB.auto = not FathomProbeDB.auto
        print("|cffff8000Fathom Probe|r: run in every fight " .. (FathomProbeDB.auto and "on" or "off") .. ".")
    else
        runAll()
        autoNext = true
        print("|cffff8000Fathom Probe|r: will run again 2 s into your next fight.")
    end
end

ns.run = runAll -- for tests
