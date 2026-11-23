-- Fettle Probe: a throwaway test addon (roadmap 1.4, not shipped).
--
-- It calls the game APIs Fettle's design depends on, from addon (tainted)
-- code, and records for each one whether it worked with plain values,
-- returned secret values, or raised an error. Run it out of combat, in
-- open-world combat, in a dungeon and in a raid, then paste the report back.
--
--   /probe          run the checks now (and again 2 s into your next fight)
--   /probe auto     also run them 2 s into every fight (toggle)
--   /probe show     open the report window (Ctrl+A, Ctrl+C to copy)
--   /probe clear    forget saved results

local _, ns = ...

local results = {}        -- lines for this session
local seen = {}           -- [context .. check] = true, to keep the report short
local autoNext = false
local auraEventSeen = {}  -- [context] = true

local function context()
    local inInstance, kind = IsInInstance()
    local where = inInstance and kind or "world"
    return (InCombatLockdown() and "combat" or "nocombat") .. "/" .. where
end

local function describe(...)
    local n = select("#", ...)
    if n == 0 then return "nothing" end
    local parts = {}
    for i = 1, math.min(n, 9) do
        local v = select(i, ...)
        if issecretvalue and issecretvalue(v) then
            parts[#parts + 1] = "SECRET"
        elseif type(v) == "table" then
            local anySecret = false
            for _, fv in pairs(v) do
                if issecretvalue and issecretvalue(fv) then anySecret = true break end
            end
            parts[#parts + 1] = anySecret and "table(secret fields)" or "table"
        else
            parts[#parts + 1] = type(v)
        end
    end
    return table.concat(parts, ",")
end

local function record(check, outcome)
    local ctx = context()
    local key = ctx .. "|" .. check
    if seen[key] then return end
    seen[key] = true
    results[#results + 1] = ("%s | %s | %s"):format(ctx, check, outcome)
end

-- Run fn in protected mode; record "ok: <types>" or "ERROR: msg".
local function try(check, fn, ...)
    local packed = { pcall(fn, ...) }
    if packed[1] then
        record(check, "ok: " .. describe(select(2, unpack(packed))))
        return true, select(2, unpack(packed))
    end
    local msg = tostring(packed[2]):gsub("^.-:%d+: ", "")
    record(check, "ERROR: " .. msg:sub(1, 120))
    return false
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

local probeFrame = CreateFrame("Frame", nil, UIParent)
probeFrame:SetSize(1, 1)
probeFrame:SetPoint("TOPLEFT", UIParent, "BOTTOMRIGHT", 100, -100) -- off screen
local bar = CreateFrame("StatusBar", nil, probeFrame)
bar:SetSize(10, 10)
local tex = probeFrame:CreateTexture()
local text = probeFrame:CreateFontString(nil, "ARTWORK", "GameFontNormal")
local cd = CreateFrame("Cooldown", nil, probeFrame, "CooldownFrameTemplate")

local function widgetChecks(label, value)
    if value == nil then return end
    try("StatusBar:SetMinMaxValues(0, " .. label .. ")", function() bar:SetMinMaxValues(0, value) end)
    try("StatusBar:SetValue(" .. label .. ")", function() bar:SetValue(value) end)
    try("StatusBar:GetValue() after " .. label, function() return bar:GetValue() end)
    try("FontString:SetText(" .. label .. ")", function() text:SetText(value) end)
end

local curve
local function dispelCurve()
    if curve or not C_CurveUtil or not C_CurveUtil.CreateColorCurve then return curve end
    local ok, c = pcall(C_CurveUtil.CreateColorCurve)
    if ok and c then
        curve = c
        pcall(function()
            c:AddPoint(0, CreateColor(0, 0, 0, 0))
            c:AddPoint(1, CreateColor(0.2, 0.6, 1, 1))
        end)
    end
    return curve
end

local function auraChecks(unit)
    try("C_Secrets.ShouldAurasBeSecret()", C_Secrets.ShouldAurasBeSecret)
    if C_Secrets.ShouldUnitAuraIndexBeSecret then
        try("C_Secrets.ShouldUnitAuraIndexBeSecret(" .. unit .. ",1,HELPFUL)", C_Secrets.ShouldUnitAuraIndexBeSecret, unit, 1, "HELPFUL")
    end
    for _, filter in ipairs({ "HELPFUL", "HARMFUL", "HELPFUL|PLAYER", "HARMFUL|RAID" }) do
        local ok, aura = try("GetAuraDataByIndex(" .. unit .. ",1," .. filter .. ")", C_UnitAuras.GetAuraDataByIndex, unit, 1, filter)
        if ok and type(aura) == "table" then
            for _, field in ipairs({ "auraInstanceID", "spellId", "name", "icon", "duration", "expirationTime", "applications", "dispelName", "sourceUnit", "isFromPlayerOrPlayerPet" }) do
                local v = aura[field]
                record(("aura field %s (%s,%s)"):format(field, unit, filter), (issecretvalue(v) and "SECRET") or (v == nil and "nil") or type(v))
            end
            local id = aura.auraInstanceID
            if id ~= nil then
                try("GetAuraDataByAuraInstanceID(" .. unit .. ")", C_UnitAuras.GetAuraDataByAuraInstanceID, unit, id)
                try("GetAuraDuration(" .. unit .. ")", C_UnitAuras.GetAuraDuration, unit, id)
                try("GetAuraApplicationDisplayCount(" .. unit .. ")", C_UnitAuras.GetAuraApplicationDisplayCount, unit, id, 2, 99)
                try("IsAuraFilteredOutByInstanceID(" .. unit .. ",HELPFUL|RAID)", C_UnitAuras.IsAuraFilteredOutByInstanceID, unit, id, "HELPFUL|RAID")
                local c = dispelCurve()
                if c then
                    local okc, color = try("GetAuraDispelTypeColor(" .. unit .. ")", C_UnitAuras.GetAuraDispelTypeColor, unit, id, c)
                    if okc and color then
                        try("Texture:SetVertexColor(dispel colour)", function() tex:SetVertexColor(color:GetRGBA()) end)
                    end
                end
                try("Texture:SetTexture(aura.icon)", function() tex:SetTexture(aura.icon) end)
                try("Cooldown:SetCooldown(aura times)", function() cd:SetCooldown(aura.expirationTime - aura.duration, aura.duration) end)
                try("Cooldown:SetCooldownFromExpirationTime(aura)", function() cd:SetCooldownFromExpirationTime(aura.expirationTime, aura.duration) end)
                local okd, dur = pcall(C_UnitAuras.GetAuraDuration, unit, id)
                if okd and dur then
                    try("Cooldown:SetCooldownFromDurationObject(GetAuraDuration)", function() cd:SetCooldownFromDurationObject(dur) end)
                end
            end
        end
    end
    if C_UnitAuras.GetUnitAuraInstanceIDs then
        try("GetUnitAuraInstanceIDs(" .. unit .. ",HELPFUL)", C_UnitAuras.GetUnitAuraInstanceIDs, unit, "HELPFUL")
    end
end

local function unitChecks(unit)
    if not UnitExists(unit) then return end
    local _, hp = try("UnitHealth(" .. unit .. ")", UnitHealth, unit)
    local _, hpMax = try("UnitHealthMax(" .. unit .. ")", UnitHealthMax, unit)
    widgetChecks("UnitHealthMax", hpMax)
    widgetChecks("UnitHealth", hp)
    try("UnitPower(" .. unit .. ")", UnitPower, unit)
    try("UnitPower(" .. unit .. ", combo points)", UnitPower, unit, Enum.PowerType.ComboPoints)
    try("UnitName(" .. unit .. ")", UnitName, unit)
    try("UnitClass(" .. unit .. ")", UnitClass, unit)
    try("UnitGroupRolesAssigned(" .. unit .. ")", UnitGroupRolesAssigned, unit)
    local okR, inRange = try("UnitInRange(" .. unit .. ")", UnitInRange, unit)
    if okR then
        try("Texture:SetAlphaFromBoolean(UnitInRange)", function() tex:SetAlphaFromBoolean(inRange, 1, 0.4) end)
    end
    try("UnitThreatSituation(player," .. unit .. ")", UnitThreatSituation, "player", unit)
    if UnitGetIncomingHeals then try("UnitGetIncomingHeals(" .. unit .. ")", UnitGetIncomingHeals, unit) end
    if UnitGetTotalAbsorbs then try("UnitGetTotalAbsorbs(" .. unit .. ")", UnitGetTotalAbsorbs, unit) end
    if CreateUnitHealPredictionCalculator then
        try("CreateUnitHealPredictionCalculator()", CreateUnitHealPredictionCalculator)
    end
    local okc, name, _, _, startMs, endMs, _, _, notInterruptible = try("UnitCastingInfo(" .. unit .. ")", UnitCastingInfo, unit)
    if okc and name then
        try("StatusBar:SetMinMaxValues(cast times)", function() bar:SetMinMaxValues(startMs, endMs) end)
        try("StatusBar:SetValue(GetTime ms) on cast bar", function() bar:SetValue(GetTime() * 1000) end)
        try("Texture:SetAlphaFromBoolean(notInterruptible)", function() tex:SetAlphaFromBoolean(notInterruptible, 1, 0) end)
    end
    try("UnitChannelInfo(" .. unit .. ")", UnitChannelInfo, unit)
    auraChecks(unit)
end

local function generalChecks()
    try("C_Secrets.GetPowerTypeSecrecy(ComboPoints)", function() return C_Secrets.GetPowerTypeSecrecy(Enum.PowerType.ComboPoints) end)
    try("GetSpecialization()", GetSpecialization)
    if C_EditMode and C_EditMode.GetLayouts then
        try("C_EditMode.GetLayouts()", C_EditMode.GetLayouts)
    end
    record("EditModeManagerFrame exists", tostring(EditModeManagerFrame ~= nil))
    record("ClickCastFrames exists", tostring(ClickCastFrames ~= nil))
    record("C_CurveUtil.CreateColorCurve exists", tostring(C_CurveUtil ~= nil and C_CurveUtil.CreateColorCurve ~= nil))
    if C_ActionBar and C_ActionBar.EnableActionRangeCheck then
        try("C_ActionBar.EnableActionRangeCheck(1,true)", C_ActionBar.EnableActionRangeCheck, 1, true)
    end
    if C_Spell and C_Spell.GetSpellCooldown then
        try("C_Spell.GetSpellCooldown(61304 GCD)", C_Spell.GetSpellCooldown, 61304)
    end
    if C_ChatInfo and C_ChatInfo.InChatMessagingLockdown then
        try("C_ChatInfo.InChatMessagingLockdown()", C_ChatInfo.InChatMessagingLockdown)
    end
end

local function runAll()
    generalChecks()
    for _, unit in ipairs(units()) do
        unitChecks(unit)
    end
    FettleProbeDB.results = FettleProbeDB.results or {}
    for _, line in ipairs(results) do
        FettleProbeDB.results[line] = true
    end
    print(("|cffff8000Fettle Probe|r: %d results so far (%s). /probe show to copy them."):format(#results, context()))
end

-- UNIT_AURA payload: is updateInfo itself secret, and are its lists readable?
local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("PLAYER_REGEN_DISABLED")
events:RegisterUnitEvent("UNIT_AURA", "player", "target")
events:RegisterUnitEvent("UNIT_IN_RANGE_UPDATE", "party1", "raid1")
events:SetScript("OnEvent", function(_, event, a1, a2)
    if event == "ADDON_LOADED" and a1 == "Fettle_Probe" then
        FettleProbeDB = FettleProbeDB or {}
        autoNext = FettleProbeDB.auto or false
    elseif event == "PLAYER_REGEN_DISABLED" then
        if autoNext or (FettleProbeDB and FettleProbeDB.auto) then
            autoNext = false
            C_Timer.After(2, runAll)
        end
    elseif event == "UNIT_AURA" then
        local ctx = context()
        if auraEventSeen[ctx .. a1] then return end
        auraEventSeen[ctx .. a1] = true
        record("UNIT_AURA updateInfo (" .. a1 .. ")", describe(a2))
        if type(a2) == "table" then
            pcall(function()
                record("UNIT_AURA isFullUpdate (" .. a1 .. ")", describe(a2.isFullUpdate))
                record("UNIT_AURA addedAuras (" .. a1 .. ")", describe(a2.addedAuras))
                record("UNIT_AURA updatedAuraInstanceIDs (" .. a1 .. ")", describe(a2.updatedAuraInstanceIDs))
            end)
        end
    elseif event == "UNIT_IN_RANGE_UPDATE" then
        record("UNIT_IN_RANGE_UPDATE payload", describe(a2))
    end
end)

-- Report window
local window
local function show()
    if not window then
        window = CreateFrame("Frame", "FettleProbeWindow", UIParent, "BackdropTemplate")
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
        title:SetText("Fettle Probe: Ctrl+A, Ctrl+C, then paste it to Claude")
        tinsert(UISpecialFrames, "FettleProbeWindow")
    end
    local all = {}
    for line in pairs(FettleProbeDB.results or {}) do all[#all + 1] = line end
    table.sort(all)
    local _, _, _, build = GetBuildInfo()
    window.edit:SetText(("Fettle Probe report, build %s, %d lines\n%s"):format(tostring(build), #all, table.concat(all, "\n")))
    window:Show()
    window.edit:HighlightText()
    window.edit:SetFocus()
end

SLASH_FETTLEPROBE1 = "/probe"
SlashCmdList.FETTLEPROBE = function(msg)
    msg = (msg or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
    if msg == "show" then
        show()
    elseif msg == "clear" then
        FettleProbeDB.results = {}
        wipe(results)
        wipe(seen)
        print("|cffff8000Fettle Probe|r: cleared.")
    elseif msg == "auto" then
        FettleProbeDB.auto = not FettleProbeDB.auto
        print("|cffff8000Fettle Probe|r: run in every fight " .. (FettleProbeDB.auto and "on" or "off") .. ".")
    else
        runAll()
        autoNext = true
        print("|cffff8000Fettle Probe|r: will run again 2 s into your next fight.")
    end
end

ns.run = runAll -- for tests
