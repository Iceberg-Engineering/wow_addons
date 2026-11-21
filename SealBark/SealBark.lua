-- SealBark: barks like a seal when a paladin fights without a Seal (or
-- without an Aura).
-- Settings, events, the alert decision and the sound. The alert box is in
-- Alert.lua, the options window in Config.lua, seal tracking in Core.lua.

local addonName, ns = ...

local Core = ns.Core
local MEDIA = "Interface\\AddOns\\SealBark\\media\\"

ns.VERSION = (C_AddOns and C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata(addonName, "Version")) or "dev"

local DEFAULTS = {
    enabled = true,
    beforePull = true,        -- also warn out of combat when targeting a living enemy
    judgementUsesSeal = true, -- classic rule: Judgement releases the seal
    auraReminder = true,      -- also warn when no paladin Aura is on
    sound = "bark",           -- key in ns.SOUNDS, or "custom"
    customSound = "",         -- file path for "custom"
    channel = "Master",
    repeatSeconds = 8,        -- bark again while unsealed in combat; 0 = once
    locked = true,            -- click-through; unlock to drag it
    scale = 1,
}

ns.SOUNDS = {
    { key = "bark", label = "Seal bark", file = MEDIA .. "bark.ogg" },
    { key = "raid", label = "Raid warning", kit = "RAID_WARNING", id = 8959 },
    { key = "alarm", label = "Alarm", kit = "ALARM_CLOCK_WARNING_3", id = 12889 },
    { key = "none", label = "None" },
}

local MIN_GAP = 3 -- never bark more often than this, in seconds

local db
local knowsSeal, knowsAura -- cached Core.KnowsSeal/KnowsAura, cleared when spells change

function ns.GetDB() return db end

function ns.Print(msg)
    print("|cffff8000SealBark|r: " .. tostring(msg))
end

local function isPaladin()
    local _, class = UnitClass("player")
    return class == "PALADIN"
end
ns.IsPaladin = isPaladin

local function InitDB()
    SealBarkDB = SealBarkDB or {}
    db = SealBarkDB
    for k, v in pairs(DEFAULTS) do
        if db[k] == nil then db[k] = v end
    end
end

-- Plain boolean from a unit API, false if it errors or is secret.
local function check(fn, ...)
    if not fn then return false end
    local ok, v = pcall(fn, ...)
    if not ok or Core.IsSecret(v) then return false end
    return v and true or false
end

local function inCombat()
    return check(InCombatLockdown) or check(UnitAffectingCombat, "player")
end

-- Critters: "minus" mobs (any language) or creature type Critter (English).
local function isCritter()
    if UnitClassification then
        local ok, c = pcall(UnitClassification, "target")
        if ok and not Core.IsSecret(c) and c == "minus" then return true end
    end
    if not UnitCreatureType then return false end
    local ok, kind = pcall(UnitCreatureType, "target")
    return ok and not Core.IsSecret(kind) and kind == "Critter"
end

local function enemyTargeted()
    return check(UnitExists, "target") and check(UnitCanAttack, "player", "target")
        and not check(UnitIsDeadOrGhost, "target") and not isCritter()
end

-- Whether to warn right now, why (for /sealbark status), and what is
-- missing: { seal = bool, aura = bool }.
function ns.Evaluate(now)
    if not db then return false, "not loaded yet" end
    if not isPaladin() then return false, "not a paladin" end
    if not db.enabled then return false, "turned off (/sealbark on)" end
    if knowsSeal == nil then knowsSeal = Core.KnowsSeal() end
    if knowsAura == nil then knowsAura = Core.KnowsAura() end
    -- No Seals means retail (or a fresh character): stay quiet, Auras too.
    if not knowsSeal then return false, "no Seal spells known on this character" end
    local wantAura = db.auraReminder and knowsAura
    if check(UnitIsDeadOrGhost, "player") then return false, "dead" end
    if check(UnitOnTaxi, "player") then return false, "on a flight path" end
    local combat = inCombat()
    if not combat then
        if not (db.beforePull and enemyTargeted()) then return false, "not fighting" end
        if check(IsMounted) then return false, "mounted" end
    end
    local noSeal = Core.HasSeal(now) == false
    local noAura = wantAura and Core.HasAura() == false
    if not noSeal and not noAura then
        local parts = {}
        local has = Core.HasSeal(now)
        parts[#parts + 1] = has == nil and "seal unknown until you cast a Seal or leave combat"
            or ("sealed (" .. tostring(Core.seal and Core.seal.name or "a Seal") .. ")")
        if wantAura then
            local hasAura = Core.HasAura()
            parts[#parts + 1] = hasAura == nil and "aura unknown until you cast one or leave combat"
                or (tostring(Core.aura and Core.aura.name or "an Aura") .. " on")
        end
        return false, table.concat(parts, ", ")
    end
    local what = noSeal and noAura and "a Seal or an Aura" or noSeal and "a Seal" or "an Aura"
    return true, (combat and "in combat without " or "targeting an enemy without ") .. what,
        { seal = noSeal, aura = noAura }
end

function ns.SoundByKey(key)
    for _, s in ipairs(ns.SOUNDS) do
        if s.key == key then return s end
    end
end

function ns.PlayBark()
    if not db then return end
    local channel = db.channel or "Master"
    if db.sound == "custom" then
        if db.customSound ~= "" then pcall(PlaySoundFile, db.customSound, channel) end
        return
    end
    local s = ns.SoundByKey(db.sound) or ns.SoundByKey("bark")
    if s.file then
        pcall(PlaySoundFile, s.file, channel)
    elseif s.kit then
        local id = (SOUNDKIT and SOUNDKIT[s.kit]) or s.id
        pcall(PlaySound, id, channel)
    end
end

-- The alert loop: decide 5 times a second; bark when the warning starts
-- and again every repeatSeconds while it lasts in combat.
local alerting, lastBark, lastReason, lastCount = false, -math.huge, nil, 0

function ns.Tick(now)
    local show, reason, missing = ns.Evaluate(now)
    lastReason = reason
    if show then
        if ns.ShowAlert then ns.ShowAlert(missing) end -- also updates the words
        local count = (missing.seal and 1 or 0) + (missing.aura and 1 or 0)
        local worse = alerting and count > lastCount
        lastCount = count
        if not alerting or worse then
            alerting = true
            if now - lastBark >= MIN_GAP then
                lastBark = now
                ns.PlayBark()
            end
        elseif inCombat() and (db.repeatSeconds or 0) > 0
            and now - lastBark >= math.max(MIN_GAP, db.repeatSeconds) then
            lastBark = now
            ns.PlayBark()
        end
    elseif alerting then
        alerting = false
        if ns.HideAlert then ns.HideAlert() end
    end
end

function ns.IsAlerting() return alerting end
function ns.LastReason() return lastReason end

local function rescanSoon()
    C_Timer.After(0.1, function() Core.Rescan() end)
end

local events = CreateFrame("Frame")
local elapsed = 0

local function onUpdate(_, dt)
    elapsed = elapsed + dt
    if elapsed < 0.2 then return end
    elapsed = 0
    ns.Tick(GetTime())
end

local function start()
    if not isPaladin() then return end -- stays loaded but idle on other classes
    for _, event in ipairs({
        "PLAYER_ENTERING_WORLD", "PLAYER_REGEN_ENABLED", "PLAYER_DEAD", "PLAYER_ALIVE", "PLAYER_UNGHOST",
        "SPELLS_CHANGED",
    }) do
        pcall(events.RegisterEvent, events, event)
    end
    if events.RegisterUnitEvent then
        pcall(events.RegisterUnitEvent, events, "UNIT_SPELLCAST_SUCCEEDED", "player")
        pcall(events.RegisterUnitEvent, events, "UNIT_AURA", "player")
    end
    events:SetScript("OnUpdate", onUpdate)
    rescanSoon()
end

local auraQueued = false

events:SetScript("OnEvent", function(_, event, ...)
    if event == "ADDON_LOADED" then
        if ... ~= addonName then return end
        events:UnregisterEvent("ADDON_LOADED")
        InitDB()
        start()
    elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
        local _, _, spellId = ...
        Core.OnCast(spellId, GetTime(), db.judgementUsesSeal)
    elseif event == "UNIT_AURA" then
        -- Buffs are only read out of combat (Core.AurasReadable); in combat
        -- the casts keep the state.
        if auraQueued or not Core.AurasReadable() then return end
        auraQueued = true
        C_Timer.After(0.1, function()
            auraQueued = false
            Core.Rescan()
        end)
    elseif event == "PLAYER_DEAD" then
        Core.OnDeath()
    elseif event == "SPELLS_CHANGED" then
        knowsSeal, knowsAura = nil, nil
    else
        rescanSoon() -- login, leaving combat, coming back to life
    end
end)
events:RegisterEvent("ADDON_LOADED")

-- Settings changes from the options window and slash commands.
function ns.SetOption(key, value)
    db[key] = value
    if ns.OnOptionsChanged then ns.OnOptionsChanged(key) end
end

local function onOff(word)
    if word == "on" then return true elseif word == "off" then return false end
end

local HELP = {
    "/sealbark - open the options",
    "/sealbark test - show the alert and bark",
    "/sealbark status - is a seal up, and why the alert is or isn't showing",
    "/sealbark on | off - turn the alert on or off",
    "/sealbark pull on | off - also warn when you target an enemy out of combat",
    "/sealbark judgement on | off - Judgement uses up the seal (classic rule)",
    "/sealbark aura on | off - also warn when no paladin Aura is on",
    "/sealbark sound bark | raid | alarm | none - pick the sound",
    "/sealbark sound file <path> - use your own sound file",
    "/sealbark repeat <seconds> - bark again while unsealed in combat (0 = once)",
    "/sealbark lock | unlock - lock the alert in place (click-through) or let it be dragged",
    "/sealbark size <50-300> - alert size in percent",
    "/sealbark reset - move the alert back to the top of the screen",
}

SLASH_SEALBARK1 = "/sealbark"
SlashCmdList.SEALBARK = function(msg)
    msg = (msg or ""):gsub("^%s+", ""):gsub("%s+$", "")
    local cmd, rest = msg:match("^(%S*)%s*(.-)$")
    cmd = (cmd or ""):lower()
    local word = rest:lower()
    if not db then return end
    if cmd == "" or cmd == "config" or cmd == "options" then
        if ns.ToggleOptions then ns.ToggleOptions() end
    elseif cmd == "help" then
        for _, line in ipairs(HELP) do ns.Print(line) end
    elseif cmd == "test" then
        if ns.TestAlert then ns.TestAlert() end
        ns.PlayBark()
    elseif cmd == "status" then
        local has = Core.HasSeal(GetTime())
        local seal = has and Core.seal and Core.seal.name or nil
        local hasAura = Core.HasAura()
        local auraName = hasAura and Core.aura and Core.aura.name or nil
        ns.Print(("seal: %s. Aura: %s. Alert: %s (%s)."):format(
            has == nil and "unknown" or has and tostring(seal or "up") or "none",
            hasAura == nil and "unknown" or hasAura and tostring(auraName or "on") or "none",
            alerting and "showing" or "hidden", select(2, ns.Evaluate(GetTime()))))
        if not isPaladin() then ns.Print("this character is not a paladin, so SealBark stays quiet.") end
    elseif cmd == "on" or cmd == "off" then
        ns.SetOption("enabled", cmd == "on")
        ns.Print("alert " .. cmd .. ".")
    elseif cmd == "pull" and onOff(word) ~= nil then
        ns.SetOption("beforePull", onOff(word))
        ns.Print("warn before pulls " .. word .. ".")
    elseif cmd == "judgement" and onOff(word) ~= nil then
        ns.SetOption("judgementUsesSeal", onOff(word))
        ns.Print("Judgement uses up the seal: " .. word .. ".")
    elseif cmd == "aura" and onOff(word) ~= nil then
        ns.SetOption("auraReminder", onOff(word))
        ns.Print("Aura reminder " .. word .. ".")
    elseif cmd == "sound" then
        local fileArg = rest:match("^[Ff][Ii][Ll][Ee]%s+(.+)$")
        if fileArg then
            ns.SetOption("customSound", fileArg)
            ns.SetOption("sound", "custom")
            ns.Print("sound: " .. fileArg)
            ns.PlayBark()
        elseif ns.SoundByKey(word) then
            ns.SetOption("sound", word)
            ns.Print("sound: " .. ns.SoundByKey(word).label .. ".")
            ns.PlayBark()
        else
            ns.Print("sounds: bark, raid, alarm, none, or file <path>.")
        end
    elseif cmd == "repeat" and tonumber(word) then
        local n = math.max(0, math.min(60, math.floor(tonumber(word))))
        ns.SetOption("repeatSeconds", n)
        ns.Print(n == 0 and "barks once per warning." or ("barks every %d seconds in combat."):format(math.max(MIN_GAP, n)))
    elseif cmd == "lock" or cmd == "unlock" then
        ns.SetOption("locked", cmd == "lock")
        ns.Print(cmd == "lock" and "alert locked (click-through)." or "alert unlocked: drag it to move.")
    elseif cmd == "size" and tonumber(word) then
        local s = ns.SetAlertScale and ns.SetAlertScale(tonumber(word) / 100)
        if s then ns.Print(("alert size %d%%."):format(math.floor(s * 100 + 0.5))) end
    elseif cmd == "reset" then
        db.alertPos = nil
        if ns.ResetAlertPosition then ns.ResetAlertPosition() end
        ns.Print("alert moved back to the top of the screen.")
    else
        ns.Print("unknown command. /sealbark help lists them.")
    end
end
