-- Shared mock of the WoW client for Fettle's headless tests.
--
--   local T = dofile("tests/lib/wow.lua")
--   T.reset()                                 fresh world (globals reinstalled)
--   T.loadAddon("Fettle")                     run every file its TOC lists
--   T.fire("PLAYER_LOGIN")                    deliver an event to registered frames
--   T.world.combat = true                     enter combat (InCombatLockdown)
--   T.check(cond, msg) / T.eq(a, b, msg)      assertions
--   T.done()                                  print totals, exit non-zero on failure
--
-- Frames are permissive: any method the mock doesn't know is a no-op that
-- returns nil, so tests only model the behaviour they care about. Known
-- methods record state on the frame (shown, points, size, scripts, events,
-- attributes, text, value, alpha) for assertions.

local Secret = dofile("tests/lib/secret.lua")

local T = { Secret = Secret }
local passes, failures = 0, 0

function T.check(cond, msg)
    if cond then
        passes = passes + 1
    else
        failures = failures + 1
        io.write("FAIL: " .. tostring(msg) .. "\n" .. debug.traceback("", 2) .. "\n")
    end
end

function T.eq(a, b, msg)
    T.check(a == b, ("%s (expected %s, got %s)"):format(msg, tostring(b), tostring(a)))
end

-- Asserts fn raises an error whose message contains `pattern` (plain).
function T.raises(fn, pattern, msg)
    local ok, err = pcall(fn)
    T.check(not ok and (not pattern or tostring(err):find(pattern, 1, true)), msg .. " (got " .. tostring(err) .. ")")
end

function T.done(name)
    io.write(("%s%d passed, %d failed\n"):format(name and (name .. ": ") or "", passes, failures))
    os.exit(failures == 0 and 0 or 1)
end

---------------------------------------------------------------------------
-- Frames
---------------------------------------------------------------------------

local allFrames
local Frame = {}
local frameMT = {
    __index = function(_, k)
        local m = Frame[k]
        if m then return m end
        return function() return nil end
    end,
}

local function newObject(kind, name, parent)
    local f = setmetatable({
        kind = kind, name = name, parent = parent, shown = true, scripts = {}, events = {},
        attributes = {}, points = {}, children = {}, alpha = 1, width = 0, height = 0,
        hooks = {}, secretAspects = {},
    }, frameMT)
    if parent and type(parent) == "table" and parent.children then
        parent.children[#parent.children + 1] = f
    end
    allFrames[#allFrames + 1] = f
    if name then _G[name] = f end
    return f
end
T.newObject = newObject

function Frame:Show() self.shown = true; if self.scripts.OnShow then self.scripts.OnShow(self) end end
function Frame:Hide() self.shown = false; if self.scripts.OnHide then self.scripts.OnHide(self) end end
function Frame:SetShown(on) if on then self:Show() else self:Hide() end end
function Frame:IsShown() return self.shown end
function Frame:IsVisible()
    local f = self
    while f do
        if not f.shown then return false end
        f = f.parent
    end
    return true
end
function Frame:GetName() return self.name end
function Frame:GetParent() return self.parent end
function Frame:SetParent(p) self.parent = p end
function Frame:GetObjectType() return self.kind end
function Frame:SetPoint(...) self.points[#self.points + 1] = { ... } end
function Frame:ClearAllPoints() self.points = {} end
function Frame:GetPoint(i)
    local p = self.points[i or 1]
    if p then return unpack(p) end
end
function Frame:GetNumPoints() return #self.points end
function Frame:SetAllPoints(rel) self.points = { { "ALL", rel } } end
function Frame:SetSize(w, h) self.width, self.height = w, h end
function Frame:SetWidth(w) self.width = w end
function Frame:SetHeight(h) self.height = h end
function Frame:GetWidth() return self.width end
function Frame:GetHeight() return self.height end
function Frame:GetSize() return self.width, self.height end
function Frame:SetScale(s) self.scale = s end
function Frame:GetScale() return self.scale or 1 end
function Frame:GetEffectiveScale() return self.scale or 1 end
function Frame:GetLeft() return 0 end
function Frame:GetBottom() return 0 end
function Frame:GetTop() return self.height end
function Frame:GetRight() return self.width end
function Frame:GetCenter() return self.width / 2, self.height / 2 end
function Frame:SetScript(name, fn) self.scripts[name] = fn end
function Frame:GetScript(name) return self.scripts[name] end
function Frame:HookScript(name, fn)
    local old = self.scripts[name]
    self.scripts[name] = function(...)
        if old then old(...) end
        return fn(...)
    end
end
function Frame:RegisterEvent(e) self.events[e] = true end
function Frame:RegisterUnitEvent(e, ...) self.events[e] = { ... } end
function Frame:UnregisterEvent(e) self.events[e] = nil end
function Frame:UnregisterAllEvents() self.events = {} end
function Frame:IsEventRegistered(e) return self.events[e] ~= nil end
function Frame:SetAttribute(k, v) self.attributes[k] = v end
function Frame:GetAttribute(k) return self.attributes[k] end
function Frame:SetText(t) self.text = t end
function Frame:GetText() return self.text end
function Frame:SetFormattedText(fmt, ...) self.text = fmt:format(...) end
function Frame:GetStringWidth() return #(tostring(self.text or "")) * 6 end
function Frame:SetFont(font, size, flags) self.font = { font, size, flags } end
function Frame:GetFont() local f = self.font or {} return f[1] or "font", f[2] or 12, f[3] end
function Frame:SetTextColor(r, g, b, a) self.textColor = { r, g, b, a } end
function Frame:SetColorTexture(r, g, b, a) self.color = { r, g, b, a } end
function Frame:SetVertexColor(r, g, b, a) self.color = { r, g, b, a } end
function Frame:SetTexture(t) self.texture = t end
function Frame:GetTexture() return self.texture end
function Frame:SetAtlas(a) self.atlas = a end
function Frame:SetAlpha(a) self.alpha = a end
function Frame:GetAlpha()
    if self.secretAspects.Alpha then return Secret.new(self.alpha) end
    return self.alpha
end
function Frame:SetAlphaFromBoolean(b, onTrue, onFalse)
    if Secret.is(b) then self.secretAspects.Alpha = true end
    if Secret.reveal(b) then self.alpha = onTrue or 1 else self.alpha = onFalse or 0 end
end
function Frame:SetMinMaxValues(lo, hi)
    if Secret.is(lo) or Secret.is(hi) then self.secretAspects.BarValue = true end
    self.min, self.max = Secret.reveal(lo), Secret.reveal(hi)
end
function Frame:GetMinMaxValues()
    if self.secretAspects.BarValue then return Secret.new(self.min), Secret.new(self.max) end
    return self.min, self.max
end
function Frame:SetValue(v)
    if Secret.is(v) then self.secretAspects.BarValue = true end
    self.value = Secret.reveal(v)
end
function Frame:GetValue()
    if self.secretAspects.BarValue then return Secret.new(self.value) end
    return self.value
end
function Frame:SetFrameLevel(l) self.level = l end
function Frame:GetFrameLevel() return self.level or 1 end
function Frame:SetFrameStrata(s) self.strata = s end
function Frame:GetFrameStrata() return self.strata or "MEDIUM" end
function Frame:SetChecked(on) self.checked = on end
function Frame:GetChecked() return self.checked end
function Frame:SetEnabled(on) self.enabled = on end
function Frame:Enable() self.enabled = true end
function Frame:Disable() self.enabled = false end
function Frame:IsEnabled() return self.enabled ~= false end
function Frame:Click(button)
    if self.scripts.OnClick then self.scripts.OnClick(self, button or "LeftButton", true) end
end
function Frame:GetChildren() return unpack(self.children) end
function Frame:GetRegions() return end
function Frame:IsProtected() return self.protected == true end
function Frame:IsForbidden() return false end
function Frame:CreateTexture(name, layer) local t = newObject("Texture", name, self); t.layer = layer; return t end
function Frame:CreateFontString(name, layer) local t = newObject("FontString", name, self); t.layer = layer; return t end
function Frame:CreateMaskTexture(name) return newObject("MaskTexture", name, self) end
function Frame:CreateAnimationGroup() return newObject("AnimationGroup", nil, self) end
function Frame:EnableMouse(on) self.mouse = on end
function Frame:SetMovable(on) self.movable = on end
function Frame:IsMovable() return self.movable end
function Frame:StartMoving() self.moving = true end
function Frame:StopMovingOrSizing() self.moving = false end
function Frame:SetBackdrop(b) self.backdrop = b end
function Frame:SetBackdropColor(...) self.backdropColor = { ... } end
function Frame:SetBackdropBorderColor(...) self.backdropBorderColor = { ... } end
function Frame:SetStatusBarTexture(t) self.statusBarTexture = t end
function Frame:GetStatusBarTexture() self.barTexture = self.barTexture or newObject("Texture", nil, self) return self.barTexture end
function Frame:SetStatusBarColor(...) self.barColor = { ... } end
function Frame:SetCooldown(start, duration) self.cooldown = { start, duration } end
function Frame:SetTimerDuration() error("SetTimerDuration only accepts secrets from Blizzard code", 2) end

-- Build a frame from a template name: SecureUnitButtonTemplate and friends
-- are marked protected so tests can assert combat rules.
local SECURE = {
    SecureUnitButtonTemplate = true, SecureActionButtonTemplate = true, SecureGroupHeaderTemplate = true,
    SecureAuraHeaderTemplate = true, SecureHandlerStateTemplate = true, SecureHandlerBaseTemplate = true,
}

---------------------------------------------------------------------------
-- World and globals
---------------------------------------------------------------------------

function T.reset()
    allFrames = {}
    T.frames = allFrames
    local W = {
        combat = false, now = 1000, timers = {}, printed = {}, cvars = {}, loaded = {}, enabled = {},
        addons = {},          -- [name] = { title=, loadOnDemand=, deps={} , enabled=true }
        player = { name = "Tester", realm = "Realm", class = "PRIEST", level = 60, spec = 3, role = "DAMAGER" },
        aurasSecret = false,  -- C_Secrets.ShouldAurasBeSecret
        castsSecret = false,
        identitySecret = false,
        units = {},           -- [unit] = { health=, maxHealth=, power=, maxPower=, exists=, name=, class= }
        auras = {},           -- [unit] = { {auraInstanceID=, spellId=, name=, icon=, duration=, expirationTime=, isHelpful=, dispelName=, sourceUnit=} }
        sv = {},              -- saved variables to restore on load
        layoutName = "Modern",
        editModeLayouts = { "Modern" },
        loggedIn = false,
        secureCalls = {},     -- calls to protected functions while in combat
    }
    T.world = W

    _G.issecretvalue = Secret.is
    _G.C_Secrets = {
        ShouldAurasBeSecret = function() return W.aurasSecret end,
        ShouldUnitAuraIndexBeSecret = function() return W.aurasSecret end,
        GetPowerTypeSecrecy = function() return W.powerSecret and 2 or 0 end,
    }
    _G.InCombatLockdown = function() return W.combat end
    _G.GetTime = function() return W.now end
    _G.time = function() return math.floor(W.now) end
    _G.IsLoggedIn = function() return W.loggedIn end
    _G.print = function(...)
        local parts = {}
        for i = 1, select("#", ...) do parts[i] = tostring((select(i, ...))) end
        W.printed[#W.printed + 1] = table.concat(parts, " ")
    end
    _G.geterrorhandler = function() return function(err) error(err, 0) end end
    _G.securecallfunction = function(fn, ...) return fn(...) end
    _G.hooksecurefunc = function(tbl, name, fn)
        if type(tbl) == "string" then tbl, name, fn = _G, tbl, name end
        local old = tbl[name] or function() end
        tbl[name] = function(...)
            local r = { old(...) }
            fn(...)
            return unpack(r)
        end
    end
    _G.wipe = function(t) for k in pairs(t) do t[k] = nil end return t end
    _G.tinsert, _G.tremove = table.insert, table.remove
    _G.strsplit = function(sep, s, limit)
        local out, pattern = {}, "([^" .. sep .. "]*)"
        for part in (s .. sep):gmatch(pattern .. sep) do
            out[#out + 1] = part
            if limit and #out == limit - 1 then
                local rest = s:sub(#table.concat(out, sep) + #sep + 1)
                out[#out + 1] = rest
                break
            end
        end
        return unpack(out)
    end
    _G.strtrim = function(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
    _G.Mixin = function(obj, ...)
        for i = 1, select("#", ...) do for k, v in pairs((select(i, ...))) do obj[k] = v end end
        return obj
    end
    _G.CreateFromMixins = function(...) return _G.Mixin({}, ...) end

    _G.UIParent = newObject("Frame", "UIParent")
    _G.UIParent.width, _G.UIParent.height = 1920, 1080
    _G.WorldFrame = newObject("Frame", "WorldFrame")
    _G.UISpecialFrames = {}
    _G.STANDARD_TEXT_FONT = "Fonts\\FRIZQT__.TTF"
    _G.RAID_CLASS_COLORS = setmetatable({}, { __index = function() return { r = 1, g = 1, b = 1, colorStr = "ffffffff" } end })

    _G.CreateFrame = function(kind, name, parent, template)
        if W.combat and template and SECURE[template] then
            W.secureCalls[#W.secureCalls + 1] = "CreateFrame(" .. template .. ")"
        end
        local f = newObject(kind, name, parent)
        f.template = template
        if template then
            for t in tostring(template):gmatch("[^,%s]+") do
                if SECURE[t] then f.protected = true end
            end
        end
        return f
    end
    _G.RegisterStateDriver = function(f, state, value) f.stateDrivers = f.stateDrivers or {}; f.stateDrivers[state] = value end
    _G.UnregisterStateDriver = function(f, state) if f.stateDrivers then f.stateDrivers[state] = nil end end
    _G.RegisterUnitWatch = function(f) f.unitWatch = true end
    _G.UnregisterUnitWatch = function(f) f.unitWatch = nil end
    _G.RegisterAttributeDriver = _G.RegisterStateDriver
    _G.SecureHandlerWrapScript = function() end
    _G.SecureHandlerSetFrameRef = function() end
    _G.ClickCastFrames = nil

    _G.C_Timer = {
        After = function(delay, fn) W.timers[#W.timers + 1] = { at = W.now + delay, fn = fn } end,
        NewTimer = function(delay, fn)
            local t = { at = W.now + delay, fn = fn }
            t.Cancel = function(self) self.cancelled = true end
            W.timers[#W.timers + 1] = t
            return t
        end,
        NewTicker = function(delay, fn, n)
            local t = { at = W.now + delay, fn = fn, every = delay, left = n }
            t.Cancel = function(self) self.cancelled = true end
            W.timers[#W.timers + 1] = t
            return t
        end,
    }

    _G.C_AddOns = {
        LoadAddOn = function(name)
            local a = W.addons[name]
            if not a then return false, "MISSING" end
            if a.enabled == false then return false, "DISABLED" end
            if a.outOfDate then return false, "INTERFACE_VERSION" end
            if not W.loaded[name] then
                W.loaded[name] = true
                if a.load then a.load() end
                T.fire("ADDON_LOADED", name)
            end
            return true
        end,
        IsAddOnLoaded = function(name) return W.loaded[name] == true, W.loaded[name] == true end,
        IsAddOnLoadOnDemand = function(name) local a = W.addons[name] return a and a.loadOnDemand or false end,
        GetAddOnEnableState = function(name)
            local a = W.addons[name]
            if not a or a.enabled == false then return 0 end
            return 2
        end,
        EnableAddOn = function(name) if W.addons[name] then W.addons[name].enabled = true end end,
        DisableAddOn = function(name, character)
            if W.addons[name] then W.addons[name].enabled = false; W.addons[name].disabledFor = character end
        end,
        GetAddOnMetadata = function(name, key)
            local a = W.addons[name]
            return a and a.meta and a.meta[key] or nil
        end,
        DoesAddOnExist = function(name) return W.addons[name] ~= nil end,
    }
    _G.GetAddOnMemoryUsage = function(name) return (W.memory or {})[name] or 0 end
    _G.UpdateAddOnMemoryUsage = function() W.memoryUpdates = (W.memoryUpdates or 0) + 1 end
    _G.C_AddOnProfiler = {
        GetAddOnMetric = function(name) return (W.cpu or {})[name] or 0 end,
        IsEnabled = function() return true end,
    }
    _G.Enum = setmetatable({
        AddOnProfilerMetric = { RecentAverageTime = 1, SessionAverageTime = 2, PeakTime = 3, EncounterAverageTime = 4 },
        PowerType = { Mana = 0, Rage = 1, Energy = 3, ComboPoints = 4 },
    }, { __index = function() return setmetatable({}, { __index = function() return 0 end }) end })

    _G.EventRegistry = {
        callbacks = {},
        RegisterCallback = function(self, event, fn, owner)
            self.callbacks[event] = self.callbacks[event] or {}
            table.insert(self.callbacks[event], { fn = fn, owner = owner })
        end,
        TriggerEvent = function(self, event, ...)
            for _, cb in ipairs(self.callbacks[event] or {}) do
                if cb.owner ~= nil then cb.fn(cb.owner, ...) else cb.fn(...) end
            end
        end,
    }
    _G.EditModeManagerFrame = newObject("Frame", "EditModeManagerFrame")
    _G.EditModeManagerFrame.shown = false
    _G.C_EditMode = {
        GetLayouts = function()
            local layouts = {}
            for i, n in ipairs(W.editModeLayouts) do layouts[i] = { layoutName = n, layoutType = 1 } end
            local active = 1
            for i, n in ipairs(W.editModeLayouts) do if n == W.layoutName then active = i end end
            return { layouts = layouts, activeLayout = active }
        end,
    }

    _G.SlashCmdList = {}
    _G.GetCVar = function(k) return W.cvars[k] end
    _G.GetCVarBool = function(k) return W.cvars[k] == "1" or W.cvars[k] == true end
    _G.SetCVar = function(k, v) W.cvars[k] = v end
    _G.ReloadUI = function() W.reloaded = true end
    _G.PlaySound = function() end
    _G.SOUNDKIT = setmetatable({}, { __index = function() return 0 end })
    _G.GetLocale = function() return "enUS" end
    _G.GetBuildInfo = function() return "12.0.5", "1", "Nov 2026", 120105 end

    -- Units
    local function unit(u) return W.units[u] end
    _G.UnitExists = function(u) return unit(u) ~= nil and unit(u).exists ~= false end
    _G.UnitName = function(u)
        local d = unit(u) or (u == "player" and W.player)
        if not d then return nil end
        return Secret.maybe(W.identitySecret and u ~= "player", d.name), d.realm
    end
    _G.UnitFullName = function(u) local n, r = _G.UnitName(u) return n, r or W.player.realm end
    _G.UnitClass = function(u)
        local d = unit(u) or (u == "player" and W.player)
        if not d then return nil end
        local secret = W.identitySecret and u ~= "player"
        return Secret.maybe(secret, d.class), Secret.maybe(secret, d.class), 1
    end
    _G.UnitLevel = function(u) local d = unit(u) or (u == "player" and W.player) return d and d.level or 0 end
    _G.UnitHealth = function(u) local d = unit(u) return Secret.new(d and d.health or 0) end
    _G.UnitHealthMax = function(u) local d = unit(u) return Secret.maybe(W.combat, d and d.maxHealth or 1) end
    _G.UnitPower = function(u, pt) local d = unit(u) return Secret.maybe(W.powerSecret, d and d.power or 0) end
    _G.UnitPowerMax = function(u, pt) local d = unit(u) return Secret.maybe(W.powerSecret, d and d.maxPower or 0) end
    _G.UnitPowerType = function(u) local d = unit(u) return d and d.powerType or 0, "MANA" end
    _G.UnitInRange = function(u) local d = unit(u) return Secret.new(not d or d.inRange ~= false), true end
    _G.UnitIsDeadOrGhost = function(u) local d = unit(u) return d and d.dead or false end
    _G.UnitIsConnected = function(u) local d = unit(u) return not (d and d.offline) end
    _G.UnitIsUnit = function(a, b) return a == b end
    _G.UnitIsPlayer = function(u) return u == "player" or (unit(u) and unit(u).isPlayer) or false end
    _G.UnitGroupRolesAssigned = function(u)
        local d = unit(u) or (u == "player" and W.player)
        return Secret.maybe(W.identitySecret and u ~= "player", d and d.role or "NONE")
    end
    _G.UnitCastingInfo = function(u)
        local d = unit(u)
        local c = d and d.cast
        if not c then return nil end
        local s = W.castsSecret
        return c.name, c.name, c.icon, Secret.maybe(s, c.startMs), Secret.maybe(s, c.endMs), false, c.id, Secret.maybe(s, c.notInterruptible), c.spellID
    end
    _G.UnitChannelInfo = function(u)
        local d = unit(u)
        local c = d and d.channel
        if not c then return nil end
        local s = W.castsSecret
        return c.name, c.name, c.icon, Secret.maybe(s, c.startMs), Secret.maybe(s, c.endMs), false, Secret.maybe(s, c.notInterruptible), c.spellID
    end
    _G.GetSpecialization = function() return W.player.spec end
    _G.GetSpecializationInfo = function(i) return i, "Spec" .. tostring(i), "", 0, W.player.role end
    _G.GetSpecializationRole = function() return W.player.role end

    -- Auras: every call errors while auras are restricted *and* the caller
    -- reads data for logic; display helpers return secrets instead.
    local function auraList(u) return W.auras[u] or {} end
    local function restricted(fnName)
        if W.aurasSecret and W.auraCallsError then
            error(fnName .. ": Auras cannot be accessed when secret while tainted", 3)
        end
    end
    local function wrapAura(a)
        if not a then return nil end
        if not W.aurasSecret then return a end
        local copy = {}
        for k, v in pairs(a) do copy[k] = (k == "auraInstanceID") and v or Secret.new(v) end
        return copy
    end
    _G.C_UnitAuras = {
        GetAuraDataByIndex = function(u, i, filter)
            restricted("GetAuraDataByIndex")
            local n = 0
            for _, a in ipairs(auraList(u)) do
                local helpful = a.isHelpful ~= false
                if not filter or (filter:find("HELPFUL") and helpful) or (filter:find("HARMFUL") and not helpful) then
                    n = n + 1
                    if n == i then return wrapAura(a) end
                end
            end
        end,
        GetAuraDataByAuraInstanceID = function(u, id)
            restricted("GetAuraDataByAuraInstanceID")
            for _, a in ipairs(auraList(u)) do if a.auraInstanceID == id then return wrapAura(a) end end
        end,
        GetUnitAuraInstanceIDs = function(u, filter)
            restricted("GetUnitAuraInstanceIDs")
            local out = {}
            for _, a in ipairs(auraList(u)) do
                local helpful = a.isHelpful ~= false
                if not filter or (filter:find("HELPFUL") and helpful) or (filter:find("HARMFUL") and not helpful) then
                    out[#out + 1] = a.auraInstanceID
                end
            end
            return out
        end,
        GetAuraDuration = function(u, id)
            restricted("GetAuraDuration")
            for _, a in ipairs(auraList(u)) do
                if a.auraInstanceID == id then return Secret.maybe(W.aurasSecret, { a.duration, a.expirationTime }) end
            end
        end,
        GetAuraDispelTypeColor = function(u, id, curve)
            restricted("GetAuraDispelTypeColor")
            for _, a in ipairs(auraList(u)) do
                if a.auraInstanceID == id then
                    local c = curve and curve[a.dispelName or "none"] or { r = 0, g = 0, b = 0 }
                    return Secret.maybe(W.aurasSecret, c)
                end
            end
        end,
        IsAuraFilteredOutByInstanceID = function(u, id, filter)
            restricted("IsAuraFilteredOutByInstanceID")
            return false
        end,
        GetAuraApplicationDisplayCount = function(u, id) return Secret.maybe(W.aurasSecret, "") end,
    }

    -- Saved variables are restored by loadAddon from W.sv.
    T.loadedFiles = {}
end

---------------------------------------------------------------------------
-- Events, timers, addons
---------------------------------------------------------------------------

function T.fire(event, ...)
    for _, f in ipairs(allFrames) do
        if f.events and f.events[event] and f.scripts.OnEvent then
            f.scripts.OnEvent(f, event, ...)
        end
    end
end

function T.advance(seconds)
    local W = T.world
    W.now = W.now + seconds
    local ran = true
    while ran do
        ran = false
        for i, t in ipairs(W.timers) do
            if t.at <= W.now and not t.cancelled then
                if t.every and (not t.left or t.left > 1) then
                    t.at = t.at + t.every
                    if t.left then t.left = t.left - 1 end
                else
                    table.remove(W.timers, i)
                end
                t.fn(t)
                ran = true
                break
            end
        end
    end
end

function T.enterCombat()
    T.world.combat = true
    T.fire("PLAYER_REGEN_DISABLED")
end

function T.leaveCombat()
    T.world.combat = false
    T.fire("PLAYER_REGEN_ENABLED")
end

local function readToc(path)
    local f = assert(io.open(path, "r"), "no TOC at " .. path)
    local meta, files = {}, {}
    for line in f:lines() do
        line = line:gsub("\r$", "")
        local k, v = line:match("^##%s*([%w%-_]+)%s*:%s*(.-)%s*$")
        if k then
            meta[k] = v
        elseif line:match("%S") and not line:match("^#") then
            files[#files + 1] = (line:gsub("\\", "/"):gsub("^%s+", ""):gsub("%s+$", ""))
        end
    end
    f:close()
    return meta, files
end
T.readToc = readToc

-- Register an addon folder so C_AddOns knows it, and (unless it is
-- load-on-demand or `register` only) run its files like the client does.
-- opts: { folder=, toc=, enabled=, register=true (don't load) }
function T.addon(name, opts)
    opts = opts or {}
    local folder = opts.folder or name
    local meta, files = readToc(folder .. "/" .. (opts.toc or (name .. ".toc")))
    local ns = {}
    local a = {
        meta = meta, files = files, ns = ns, enabled = opts.enabled ~= false,
        loadOnDemand = meta.LoadOnDemand == "1", folder = folder, outOfDate = opts.outOfDate,
    }
    a.load = function()
        for _, sv in ipairs({ meta.SavedVariables, meta.SavedVariablesPerCharacter }) do
            for var in tostring(sv or ""):gmatch("[%w_]+") do
                _G[var] = T.world.sv[var]
            end
        end
        for _, file in ipairs(files) do
            if file:match("%.lua$") then
                local chunk = assert(loadfile(folder .. "/" .. file))
                chunk(name, ns)
                T.loadedFiles[#T.loadedFiles + 1] = folder .. "/" .. file
            end
        end
    end
    T.world.addons[name] = a
    return a
end

-- Register and load a normal (not load-on-demand) addon, then fire its ADDON_LOADED.
function T.loadAddon(name, opts)
    local a = T.addon(name, opts)
    C_AddOns.LoadAddOn(name)
    return a.ns
end

-- Fire the login sequence.
function T.login()
    T.world.loggedIn = true
    T.fire("PLAYER_LOGIN")
    T.fire("PLAYER_ENTERING_WORLD", true, false)
end

-- Snapshot saved variables as the client would write them at logout.
function T.saveVariables(...)
    for i = 1, select("#", ...) do
        local var = select(i, ...)
        T.world.sv[var] = _G[var]
    end
end

T.reset()
return T
