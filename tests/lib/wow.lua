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

local function show(v)
    if Secret.is(v) then return "<secret>" end
    return tostring(v)
end
T.show = show

function T.eq(a, b, msg)
    T.check(a == b, ("%s (expected %s, got %s)"):format(msg, show(b), show(a)))
end

-- Asserts fn raises an error whose message contains `pattern` (plain).
function T.raises(fn, pattern, msg)
    local ok, err = pcall(fn)
    T.check(not ok and (not pattern or show(err):find(pattern, 1, true)), msg .. " (got " .. show(err) .. ")")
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
-- Methods that accept secret arguments from addon (tainted) code, per the
-- client's API docs (SecretArguments = "AllowedWhenTainted"). Every other
-- method errors on a secret argument, as the client does.
local SECRET_OK = {
    any = {
        SetAlpha = true, SetAlphaFromBoolean = true, SetVertexColor = true, SetVertexColorFromBoolean = true,
        SetColorTexture = true, SetDesaturated = true, SetDesaturation = true, SetTexture = true, SetAtlas = true,
        SetTexCoord = true, SetRotation = true,
    },
    FontString = { SetText = true, SetFormattedText = true, SetTextColor = true, SetTextToFit = true },
    StatusBar = { SetValue = true, SetMinMaxValues = true, SetStatusBarColor = true, SetStatusBarDesaturated = true,
        SetStatusBarDesaturation = true },
    Texture = { SetSVG = true, SetSpriteSheetCell = true, SetRadialProgressBarPercent = true },
    -- Cooldown setters that take times (SetCooldown, SetCooldownFromExpirationTime,
    -- SetCooldownFromDurationObject, ...) refuse secrets from addon code.
    Cooldown = { SetDrawSwipe = true, SetDrawEdge = true, SetDrawBling = true },
    Frame = { SetID = true },
}
local function secretAllowed(kind, method)
    return SECRET_OK.any[method] or (SECRET_OK[kind] and SECRET_OK[kind][method]) or false
end

local wrapped = {} -- [kind][method] = function
local function guard(kind, method, fn)
    wrapped[kind] = wrapped[kind] or {}
    local w = wrapped[kind][method]
    if not w then
        w = function(self, ...)
            if not secretAllowed(kind, method) then
                for i = 1, select("#", ...) do
                    if Secret.is((select(i, ...))) then
                        error(("%s:%s() does not accept secret values from addon code"):format(kind, method), 2)
                    end
                end
            end
            return fn(self, ...)
        end
        wrapped[kind][method] = w
    end
    return w
end
local function noop() return nil end

-- Methods start with a capital letter; any other missing key is a missing
-- data field and reads as nil.
local frameMT = {
    __index = function(self, k)
        if type(k) ~= "string" or not k:find("^%u") then return nil end
        local kind = rawget(self, "kind") or "Frame"
        return guard(kind, k, Frame[k] or noop)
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

function Frame:Show()
    if self.shown then return end
    self.shown = true
    if self.scripts.OnShow then self.scripts.OnShow(self) end
end
function Frame:Hide()
    if not self.shown then return end
    self.shown = false
    if self.scripts.OnHide then self.scripts.OnHide(self) end
end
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
-- Screen position: tests set f.left and f.bottom (default 0).
function Frame:GetLeft() return self.left or 0 end
function Frame:GetBottom() return self.bottom or 0 end
function Frame:GetTop() return (self.bottom or 0) + self.height end
function Frame:GetRight() return (self.left or 0) + self.width end
function Frame:GetCenter() return (self.left or 0) + self.width / 2, (self.bottom or 0) + self.height / 2 end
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
function Frame:CallMethod(name, ...) local fn = rawget(self, name); if fn then return fn(self, ...) end end
function Frame:GetAttribute(k) return self.attributes[k] end
function Frame:SetText(t)
    self.secretAspects.Text = Secret.is(t) or nil
    self.text = Secret.reveal(t)
end
function Frame:GetText()
    if self.secretAspects.Text then return Secret.new(self.text) end
    return self.text
end
function Frame:SetFormattedText(fmt, ...)
    local args, secret = {}, false
    for i = 1, select("#", ...) do
        local v = select(i, ...)
        if Secret.is(v) then secret = true end
        args[i] = Secret.reveal(v)
    end
    self.secretAspects.Text = secret or nil
    self.text = fmt:format(unpack(args, 1, select("#", ...)))
end
-- About half the font size a character (6 px at 12).
function Frame:GetStringWidth() return #(tostring(self.text or "")) * ((self.font and self.font[2] or 12) / 2) end
-- Wrapped text: about 14 px a line at the width set (6 px a character).
function Frame:GetStringHeight()
    local width = self.width
    if not width or width <= 0 then return 14 end
    return math.max(1, math.ceil(self:GetStringWidth() / width)) * 14
end
-- Like the client: nil until a font is set (so the modules' fallback to
-- the game font can be tested; set self.refuseFont to refuse SetFont).
function Frame:SetFont(font, size, flags)
    if self.refuseFont or T.world.refusedFonts[font] then return false end
    self.font = { font, size, flags }
    return true
end
function Frame:GetFont() local f = self.font if not f then return nil end return f[1], f[2], f[3] end
function Frame:SetTextColor(r, g, b, a) self.textColor = { r, g, b, a } end
function Frame:SetColorTexture(r, g, b, a) self.color = { r, g, b, a } end
function Frame:SetVertexColor(r, g, b, a) self.color = { r, g, b, a } end
function Frame:SetDesaturated(on) self.desaturated = on end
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
function Frame:SetVerticalScroll(v) self.vscroll = v end
function Frame:GetVerticalScroll() return self.vscroll or 0 end
function Frame:SetFrameLevel(l) self.level = l end
function Frame:GetFrameLevel() return self.level or 1 end
function Frame:SetFrameStrata(s) self.strata = s end
function Frame:GetFrameStrata() return self.strata or "MEDIUM" end
function Frame:SetChecked(on) self.checked = on end
function Frame:GetChecked() return self.checked end
function Frame:SetEnabled(on) self.enabled = on end
-- Since 10.1.5 addons may choose where a key goes only out of combat.
function Frame:SetPropagateKeyboardInput(on)
    if T.world.combat then error("ADDON_ACTION_BLOCKED: SetPropagateKeyboardInput in combat", 2) end
    self.propagate = on
end
function Frame:EnableKeyboard(on) self.keyboard = on end
-- Text box focus (scripts are the caller's to fire, as before).
function Frame:SetFocus() self.focused = true end
function Frame:ClearFocus() self.focused = false end
function Frame:HasFocus() return self.focused == true end
function Frame:SetMotionScriptsWhileDisabled(on) self.motionWhileDisabled = on end
-- Point at a frame as the game would: a greyed-out button gets OnEnter only
-- with motion scripts while disabled switched on.
function T.hover(frame)
    if frame.enabled == false and not frame.motionWhileDisabled then return end
    if frame.scripts.OnEnter then frame.scripts.OnEnter(frame) end
end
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
function Frame:SetCooldown(start, duration)
    if Secret.is(start) or Secret.is(duration) then self.secretAspects.Cooldown = true end
    self.cooldown = { Secret.reveal(start), Secret.reveal(duration) }
end
function Frame:SetTimerDuration(d) self.timerDuration = d end -- secrets refused by the guard above
function Frame:SetCooldownFromExpirationTime(expiration, duration)
    if Secret.is(expiration) or Secret.is(duration) then self.secretAspects.Cooldown = true end
    self.cooldown = { Secret.reveal(expiration) - Secret.reveal(duration), Secret.reveal(duration) }
end

-- Build a frame from a template name: SecureUnitButtonTemplate and friends
-- are marked protected so tests can assert combat rules.
local SECURE = {
    SecureUnitButtonTemplate = true, SecureActionButtonTemplate = true, SecureGroupHeaderTemplate = true,
    SecureAuraHeaderTemplate = true, SecureHandlerStateTemplate = true, SecureHandlerBaseTemplate = true,
}

---------------------------------------------------------------------------
-- World and globals
---------------------------------------------------------------------------

local baseGlobals -- globals that existed before any test code ran

function T.reset()
    if not baseGlobals then
        baseGlobals = {}
        for k in pairs(_G) do baseGlobals[k] = true end
    else
        for k in pairs(_G) do
            if not baseGlobals[k] then _G[k] = nil end
        end
    end
    allFrames = {}
    T.frames = allFrames
    local W = {
        combat = false, now = 1000, timers = {}, printed = {}, refusedFonts = {}, cvars = {}, loaded = {}, enabled = {},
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

    -- Per-character AddOns state, like the AddOns list. a.enabled is always
    -- this character's state (the loader and IsAddOnLoadable read it, and
    -- tests may set it directly). Other characters follow a.others (nil:
    -- the same as this one) unless perChar names them. A character is its
    -- bare name; "Name-Realm" is the same character.
    local function bare(character) return (tostring(character):gsub("%-.*$", "")) end
    local function stateFor(a, character)
        if character == W.player.name then return a.enabled ~= false end
        local on = a.perChar and a.perChar[character]
        if on == nil then
            if a.others ~= nil then on = a.others else on = a.enabled ~= false end
        end
        return on
    end
    local function setEnabled(name, character, on)
        local a = W.addons[name]
        if not a then return end
        if character then
            character = bare(character)
            if character == W.player.name then
                if a.others == nil then a.others = a.enabled ~= false end
                a.enabled = on
            else
                a.perChar = a.perChar or {}
                a.perChar[character] = on
            end
            if on then a.enabledFor = character else a.disabledFor = character end
        else
            a.enabled, a.others, a.perChar = on, nil, nil
        end
    end
    _G.C_AddOns = {
        LoadAddOn = function(name)
            local a = W.addons[name]
            if not a then return false, "MISSING" end
            if W.loaded[name] then return true end
            if not a.loadOnDemand then return false, "NOT_DEMAND_LOADED" end
            return T.doLoad(name)
        end,
        IsAddOnLoaded = function(name) return W.loaded[name] == true, W.loaded[name] == true end,
        IsAddOnLoadOnDemand = function(name) local a = W.addons[name] return a and a.loadOnDemand or false end,
        -- With a character: 0 (off) or 2 (on) for that character. Without
        -- one: 0 (off for all), 1 (on for some) or 2 (on for all).
        GetAddOnEnableState = function(name, character)
            local a = W.addons[name]
            if not a then return 0 end
            if character then return stateFor(a, bare(character)) and 2 or 0 end
            local here = a.enabled ~= false
            local mixed = a.others ~= nil and a.others ~= here
            for _, on in pairs(a.perChar or {}) do
                if on ~= here then mixed = true end
            end
            if mixed then return 1 end
            return here and 2 or 0
        end,
        -- a.loadable = false (with a.why) models an addon that is enabled
        -- but can't load (out of date, missing dependency).
        -- Like the client: a load-on-demand addon that isn't loaded yet is
        -- "DEMAND_LOADED" unless demandLoaded (the third argument) is true.
        IsAddOnLoadable = function(name, character, demandLoaded)
            local a = W.addons[name]
            if not a then return false, "MISSING" end
            local on = a.enabled ~= false
            if character then on = stateFor(a, bare(character)) end
            if not on then return false, "DISABLED" end
            if a.loadable == false then return false, a.why or "INTERFACE_VERSION" end
            if a.loadOnDemand and not demandLoaded and not W.loaded[name] then return false, "DEMAND_LOADED" end
            return true
        end,
        EnableAddOn = function(name, character) setEnabled(name, character, true) end,
        DisableAddOn = function(name, character) setEnabled(name, character, false) end,
        GetAddOnMetadata = function(name, key)
            local a = W.addons[name]
            return a and a.meta and a.meta[key] or nil
        end,
        DoesAddOnExist = function(name) return W.addons[name] ~= nil end,
    }
    _G.GetAddOnMemoryUsage = function(name) return (W.memory or {})[name] or 0 end
    _G.UpdateAddOnMemoryUsage = function() W.memoryUpdates = (W.memoryUpdates or 0) + 1 end
    _G.C_AddOnProfiler = {
        -- W.cpu[name] is a number (every metric) or { [metric id] = ms }.
        GetAddOnMetric = function(name, metric)
            local v = (W.cpu or {})[name] or 0
            if type(v) == "table" then return v[metric] or 0 end
            return v
        end,
        GetApplicationMetric = function(metric) return (W.appCpu or {})[metric] or 0 end,
        IsEnabled = function() return true end,
    }
    -- C_EncodingUtil: CBOR as a readable Lua dump (so tests can build or
    -- damage strings), "Z" + text for deflate, "B" + text for base64.
    local function dump(v)
        local t = type(v)
        if t == "string" then return ("%q"):format(v) end
        if t == "number" or t == "boolean" then return tostring(v) end
        if t ~= "table" then error("can't serialize " .. t) end
        local keys = {}
        for k in pairs(v) do keys[#keys + 1] = k end
        table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
        local parts = {}
        for _, k in ipairs(keys) do parts[#parts + 1] = "[" .. dump(k) .. "]=" .. dump(v[k]) end
        return "{" .. table.concat(parts, ",") .. "}"
    end
    T.cbor = dump
    _G.C_EncodingUtil = W.noEncoding and nil or {
        SerializeCBOR = function(v) return "CBOR" .. dump(v) end,
        DeserializeCBOR = function(s)
            if s:sub(1, 4) ~= "CBOR" then error("bad cbor") end
            local fn = assert(loadstring("return " .. s:sub(5)))
            setfenv(fn, {})
            return fn()
        end,
        CompressString = function(s) return "Z" .. s end,
        DecompressString = function(s) if s:sub(1, 1) ~= "Z" then error("bad deflate") end return s:sub(2) end,
        EncodeBase64 = function(s) return "B" .. s:gsub("%s", "~") end,
        DecodeBase64 = function(s) if s:sub(1, 1) ~= "B" then error("bad base64") end return (s:sub(2):gsub("~", " ")) end,
    }
    _G.Enum = setmetatable({
        AddOnProfilerMetric = { SessionAverageTime = 0, RecentAverageTime = 1, EncounterAverageTime = 2, LastTime = 3, PeakTime = 4 },
        PowerType = { Mana = 0, Rage = 1, Energy = 3, ComboPoints = 4 },
        CompressionMethod = { Deflate = 0, Zlib = 1 },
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
    _G.EditModeManagerFrame.RevertAllChangesButton = newObject("Button")
    _G.EditModeManagerFrame.GetActiveLayoutInfo = function()
        if W.layoutName == false then return nil end -- layouts not loaded yet
        return { layoutName = W.layoutName or "Modern", layoutType = W.layoutPreset and 0 or (W.layoutCharacter and 2 or 1) }
    end
    _G.C_EditMode = {
        GetLayouts = function()
            local layouts = {}
            for i, n in ipairs(W.editModeLayouts) do layouts[i] = { layoutName = n, layoutType = 1 } end
            local active = 1
            for i, n in ipairs(W.editModeLayouts) do if n == W.layoutName then active = i end end
            return { layouts = layouts, activeLayout = active }
        end,
    }

    -- Action bars: W.actions[slot] = { texture=, count=, text=, consumable=,
    -- current=, cooldown={start, duration} }; W.bindings[command] = { keys };
    -- W.overrideBindings[key] = { owner=, click= }.
    W.actions, W.bindings, W.overrideBindings, W.picked = {}, {}, {}, {}
    local function action(slot) return W.actions[slot] end
    _G.HasAction = function(slot) return action(slot) ~= nil end
    _G.GetActionTexture = function(slot) return action(slot) and action(slot).texture end
    _G.GetActionCount = function(slot) return action(slot) and action(slot).count or 0 end
    _G.GetActionText = function(slot) return action(slot) and action(slot).text end
    _G.IsConsumableAction = function(slot) return action(slot) ~= nil and action(slot).consumable == true end
    _G.IsStackableAction = function() return false end
    _G.IsCurrentAction = function(slot) return action(slot) ~= nil and action(slot).current == true end
    _G.IsAutoRepeatAction = function() return false end
    _G.GetActionCooldown = function(slot)
        local cd = action(slot) and action(slot).cooldown
        if cd then return cd[1], cd[2], 1, 1 end
        return 0, 0, 1, 1
    end
    _G.GetBindingKey = function(command) return unpack(W.bindings[command] or {}) end
    _G.SetOverrideBindingClick = function(owner, _, key, click)
        if W.combat then W.secureCalls[#W.secureCalls + 1] = "SetOverrideBindingClick" end
        W.overrideBindings[key] = { owner = owner, click = click }
    end
    _G.ClearOverrideBindings = function(owner)
        if W.combat then W.secureCalls[#W.secureCalls + 1] = "ClearOverrideBindings" end
        for key, b in pairs(W.overrideBindings) do
            if b.owner == owner then W.overrideBindings[key] = nil end
        end
    end
    _G.PickupAction = function(slot) W.picked[#W.picked + 1] = "pickup:" .. slot end
    _G.PlaceAction = function(slot) W.picked[#W.picked + 1] = "place:" .. slot end
    _G.IsModifiedClick = function() return false end
    -- Key bindings the player sets (keybind mode): W.mods = { alt=, ctrl=, shift= }.
    W.mods, W.savedBindings = {}, 0
    _G.IsAltKeyDown = function() return W.mods.alt == true end
    _G.IsControlKeyDown = function() return W.mods.ctrl == true end
    _G.IsShiftKeyDown = function() return W.mods.shift == true end
    _G.IsMetaKeyDown = function() return W.mods.meta == true end
    _G.GetCurrentBindingSet = function() return 2 end
    _G.SaveBindings = function(set) W.savedBindings = W.savedBindings + 1; W.savedSet = set end
    _G.GetBindingAction = function(key)
        for command, keys in pairs(W.bindings) do
            for _, k in ipairs(keys) do if k == key then return command end end
        end
        return ""
    end
    _G.GetBindingName = function(command) return (W.bindingNames or {})[command] or command end
    _G.GetBindingText = function(key) return (key:gsub("MOUSEWHEELUP", "Mouse Wheel Up"):gsub("BUTTON(%d)", "Mouse Button %1")) end
    _G.Screenshot = function() W.screenshots = (W.screenshots or 0) + 1 end
    _G.SetBinding = function(key, command)
        if W.combat then W.secureCalls[#W.secureCalls + 1] = "SetBinding" end
        if W.bindFails then return false end -- the game refused the key
        for _, keys in pairs(W.bindings) do
            for i = #keys, 1, -1 do if keys[i] == key then table.remove(keys, i) end end
        end
        if command then
            W.bindings[command] = W.bindings[command] or {}
            table.insert(W.bindings[command], key)
        end
        return true
    end
    -- Pet actions: W.petActions[i] = { name=, texture=, isToken=, active=,
    -- autocast=, cooldown={start, duration} }. Forms: W.forms[i] = {
    -- texture=, active=, castable=, spellID=, cooldown= }.
    W.petActions, W.forms, W.autocastToggled = {}, {}, {}
    _G.GetPetActionInfo = function(i)
        local a = W.petActions[i]
        if not a then return nil end
        return a.name, a.texture, a.isToken == true, a.active == true, true, a.autocast == true, a.spellID
    end
    _G.GetPetActionCooldown = function(i)
        local cd = W.petActions[i] and W.petActions[i].cooldown
        if cd then return cd[1], cd[2], 1 end
        return 0, 0, 1
    end
    _G.TogglePetAutocast = function(i) W.autocastToggled[#W.autocastToggled + 1] = i end
    _G.PickupPetAction = function(i) W.picked[#W.picked + 1] = "pet:" .. i end
    _G.GetCursorInfo = function() return W.cursor end
    _G.GetNumShapeshiftForms = function() return #W.forms end
    _G.GetShapeshiftFormInfo = function(i)
        local f = W.forms[i]
        if not f then return nil end
        return f.texture, f.active == true, f.castable ~= false, f.spellID
    end
    _G.GetShapeshiftFormCooldown = function(i)
        local cd = W.forms[i] and W.forms[i].cooldown
        if cd then return cd[1], cd[2], 1 end
        return 0, 0, 1
    end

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
    -- In a vehicle with its own player frame (W.inVehicle).
    _G.UnitHasVehiclePlayerFrameUI = function(u) return u == "player" and W.inVehicle == true end
    -- Any vehicle UI (W.vehicleUI; defaults to W.inVehicle): what secure
    -- clicks follow.
    _G.UnitHasVehicleUI = function(u)
        if W.vehicleUI ~= nil then return u == "player" and W.vehicleUI end
        return u == "player" and W.inVehicle == true
    end
    _G.UnitName = function(u)
        local d = unit(u) or (u == "player" and W.player)
        if not d then return nil end
        local secret = W.identitySecret and u ~= "player"
        return Secret.maybe(secret, d.name), Secret.maybe(secret, d.realm)
    end
    _G.UnitGUID = function(u)
        local d = unit(u) or (u == "player" and W.player)
        if not d then return nil end
        return Secret.maybe(W.identitySecret and u ~= "player", "Player-1-" .. tostring(d.name))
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
    -- 0..1, or 0..100 with CurveConstants.ScaleTo100; always secret.
    _G.CurveConstants = { ScaleTo100 = { scaleTo100 = true } }
    _G.UnitHealthPercent = function(u, predicted, curve)
        local d = unit(u)
        local pct = d and (d.health or 0) / (d.maxHealth or 1) or 0
        if curve and curve.scaleTo100 then pct = pct * 100 end
        return Secret.new(pct)
    end
    -- Accepts secrets and returns a secret string, like the client's.
    _G.AbbreviateNumbers = function(v)
        local n = Secret.reveal(v)
        local text = n >= 1000 and ("%.1fK"):format(n / 1000) or tostring(n)
        return Secret.is(v) and Secret.new(text) or text
    end
    _G.UnitReaction = function(u) local d = unit(u) return Secret.maybe(W.identitySecret, d and d.reaction or 4) end
    _G.UnitHealthMax = function(u) local d = unit(u) return Secret.maybe(W.combat, d and d.maxHealth or 1) end
    _G.UnitPower = function(u, pt) local d = unit(u) return Secret.maybe(W.powerSecret, d and d.power or 0) end
    _G.UnitPowerMax = function(u, pt) local d = unit(u) return Secret.maybe(W.powerSecret, d and d.maxPower or 0) end
    _G.UnitPowerType = function(u) local d = unit(u) return d and d.powerType or 0, "MANA" end
    _G.UnitInRange = function(u) local d = unit(u) return Secret.new(not d or d.inRange ~= false), Secret.new(true) end
    _G.UnitIsDeadOrGhost = function(u) local d = unit(u) return d and d.dead or false end
    _G.UnitIsConnected = function(u) local d = unit(u) return not (d and d.offline) end
    _G.UnitIsUnit = function(a, b) return Secret.maybe(W.identitySecret and a ~= b, a == b) end
    _G.UnitIsPlayer = function(u) return u == "player" or (unit(u) and unit(u).isPlayer) or false end
    _G.UnitGroupRolesAssigned = function(u)
        local d = unit(u) or (u == "player" and W.player)
        return Secret.maybe(W.identitySecret and u ~= "player", d and d.role or "NONE")
    end
    _G.UnitCastingInfo = function(u)
        local d = unit(u)
        local c = d and d.cast
        if not c then return nil end
        local m = function(v) return Secret.maybe(W.castsSecret, v) end
        -- name, displayName, textureID, startTimeMs, endTimeMs, isTradeskill (never secret),
        -- castID, notInterruptible, spellID, castBarID (never secret), delayTimeMs (never secret)
        return m(c.name), m(c.name), m(c.icon), m(c.startMs), m(c.endMs), false, m(c.id or 1),
            m(c.notInterruptible or false), m(c.spellID or 1), 1, 0
    end
    _G.UnitChannelInfo = function(u)
        local d = unit(u)
        local c = d and d.channel
        if not c then return nil end
        local m = function(v) return Secret.maybe(W.castsSecret, v) end
        -- name, displayName, textureID, startTimeMs, endTimeMs, isTradeskill (never secret),
        -- notInterruptible, spellID, isEmpowered (never secret), numEmpowerStages (never secret), castBarID (never secret)
        return m(c.name), m(c.name), m(c.icon), m(c.startMs), m(c.endMs), false,
            m(c.notInterruptible or false), m(c.spellID or 1), c.empowered or false, c.stages or 0, 1
    end
    _G.IsInInstance = function() return W.instance ~= nil, W.instance or "none" end
    _G.IsInGroup = function() return (W.groupSize or 0) > 0 end
    _G.IsInRaid = function() return W.raid == true end
    _G.GetNumGroupMembers = function() return W.groupSize or 0 end
    _G.UnitThreatSituation = function(u, t) return Secret.maybe(W.combat, 0) end
    _G.CreateColor = function(r, g, b, a)
        return { r = r, g = g, b = b, a = a, GetRGBA = function(c) return c.r, c.g, c.b, c.a end, GetRGB = function(c) return c.r, c.g, c.b end }
    end
    _G.C_CurveUtil = { CreateColorCurve = function() return { points = {}, AddPoint = function(c, x, col) c.points[#c.points + 1] = { x, col } end } end }
    -- Like the real call, never nil: 0 while no spec is known.
    _G.GetSpecialization = function() return W.player.spec or 0 end
    _G.GetSpecializationInfo = function(i) return i, "Spec" .. tostring(i), "", 0, W.player.role end
    _G.C_SpecializationInfo = {
        GetSpecialization = function() return W.player.spec or 0 end,
        GetSpecializationInfo = function(i) return i, "Spec" .. tostring(i), "", 0, W.player.role end,
    }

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
                if a.auraInstanceID == id then
                    -- A LuaDurationObject: only methods, no fields.
                    local secret = W.aurasSecret
                    return setmetatable({}, { __index = {
                        GetTotalDuration = function() return Secret.maybe(secret, a.duration) end,
                        GetRemainingDuration = function() return Secret.maybe(secret, a.expirationTime - W.now) end,
                        GetEndTime = function() return Secret.maybe(secret, a.expirationTime) end,
                    }, __newindex = function() error("duration objects are read-only", 2) end })
                end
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
        GetAuraApplicationDisplayCount = function(u, id)
            restricted("GetAuraApplicationDisplayCount")
            return Secret.maybe(W.aurasSecret, "")
        end,
    }

    -- Saved variables are restored by loadAddon from W.sv.
    T.loadedFiles = {}
end

---------------------------------------------------------------------------
-- Events, timers, addons
---------------------------------------------------------------------------

function T.fire(event, ...)
    local unit = ...
    for _, f in ipairs(allFrames) do
        local reg = f.events and f.events[event]
        if reg and f.scripts.OnEvent then
            local pass = true
            if type(reg) == "table" and #reg > 0 then
                pass = false
                for _, u in ipairs(reg) do if u == unit then pass = true end end
            end
            if pass then f.scripts.OnEvent(f, event, ...) end
        end
    end
end

-- Move time forward, running due timers in due-time order with GetTime()
-- set to each timer's due time.
function T.advance(seconds)
    local W = T.world
    local target = W.now + seconds
    for _ = 1, 10000 do
        local best, bestIndex
        for i, t in ipairs(W.timers) do
            if not t.cancelled and t.at <= target and (not best or t.at < best.at) then best, bestIndex = t, i end
        end
        if not best then break end
        W.now = math.max(W.now, best.at)
        if best.every and (not best.left or best.left > 1) then
            best.at = best.at + math.max(best.every, 0.001)
            if best.left then best.left = best.left - 1 end
        else
            table.remove(W.timers, bestIndex)
        end
        best.fn(best)
    end
    W.now = target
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
    a.deps = {}
    for _, key in ipairs({ "Dependencies", "RequiredDeps", "Dep" }) do
        for dep in tostring(meta[key] or ""):gmatch("[%w_]+") do a.deps[#a.deps + 1] = dep end
    end
    -- Like the client: run the files, then restore saved variables, then
    -- the caller fires ADDON_LOADED.
    a.load = function()
        for _, file in ipairs(files) do
            if file:match("%.lua$") then
                local chunk = assert(loadfile(folder .. "/" .. file))
                chunk(name, ns)
                T.loadedFiles[#T.loadedFiles + 1] = folder .. "/" .. file
            end
        end
        for _, sv in pairs({ meta.SavedVariables or "", meta.SavedVariablesPerCharacter or "" }) do
            for var in tostring(sv or ""):gmatch("[%w_]+") do
                if T.world.sv[var] ~= nil then _G[var] = T.world.sv[var] end
            end
        end
    end
    T.world.addons[name] = a
    return a
end

-- Load an addon the way the client does: dependencies first, fail when one
-- is missing or disabled, then its files, saved variables and ADDON_LOADED.
function T.doLoad(name)
    local W = T.world
    local a = W.addons[name]
    if not a then return false, "MISSING" end
    if W.loaded[name] then return true end
    if a.enabled == false then return false, "DISABLED" end
    if a.outOfDate then return false, "INTERFACE_VERSION" end
    for _, dep in ipairs(a.deps or {}) do
        local d = W.addons[dep]
        if not d then return false, "DEP_MISSING" end
        if d.enabled == false then return false, "DEP_DISABLED" end
        local ok = W.loaded[dep] or T.doLoad(dep)
        if not ok then return false, "DEP_MISSING" end
    end
    if a.loading then return false, "DEP_MISSING" end -- dependency cycle
    a.loading = true
    a.load()
    a.loading = nil
    W.loaded[name] = true
    T.fire("ADDON_LOADED", name)
    return true
end

-- Register and load a normal (not load-on-demand) addon at startup.
-- opts.modulesOn: switch the opt-in modules on first (T.modulesOn).
function T.loadAddon(name, opts)
    if opts and opts.modulesOn then T.modulesOn() end
    local a = T.addon(name, opts)
    local ok, why = T.doLoad(name)
    assert(ok, "could not load " .. name .. ": " .. tostring(why))
    return a.ns
end

-- Fire the login sequence.
-- Switch on the opt-in modules (they start off on a fresh install) in the
-- saved variables Fettle will load.
function T.modulesOn()
    T.world.sv.FettleDB = T.world.sv.FettleDB or {}
    T.world.sv.FettleDB.modules = T.world.sv.FettleDB.modules or {}
    -- The opt-in keys, from Fettle's module list (the file run on a stub).
    local stub = { On = function() end }
    assert(loadfile("Fettle/Modules.lua"))("Fettle", stub)
    local keys = {}
    for _, m in ipairs(stub.Modules.list) do
        if m.optIn then keys[#keys + 1] = m.key end
    end
    assert(#keys > 0, "no opt-in modules found in Fettle/Modules.lua")
    for _, key in ipairs(keys) do
        if T.world.sv.FettleDB.modules[key] == nil then T.world.sv.FettleDB.modules[key] = true end
    end
end

function T.login()
    T.world.loggedIn = true
    T.fire("PLAYER_LOGIN")
    T.fire("PLAYER_ENTERING_WORLD", true, false)
end

-- Snapshot saved variables as the client would write them at logout: a deep
-- copy of strings, numbers, booleans and tables only.
local function serialise(v, seen)
    local t = type(v)
    if t == "string" or t == "number" or t == "boolean" then return v end
    if t ~= "table" or Secret.is(v) then return nil end
    seen = seen or {}
    if seen[v] then error("saved variable has a cycle") end
    seen[v] = true
    local out = {}
    for k, val in pairs(v) do
        local kt = type(k)
        if kt == "string" or kt == "number" or kt == "boolean" then out[k] = serialise(val, seen) end
    end
    seen[v] = nil
    return out
end
T.serialise = serialise

function T.saveVariables(...)
    for i = 1, select("#", ...) do
        local var = select(i, ...)
        T.world.sv[var] = serialise(_G[var])
    end
end

T.reset()
return T
