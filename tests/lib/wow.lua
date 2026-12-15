-- Shared mock of the WoW client for Fathom's headless tests.
--
--   local T = dofile("tests/lib/wow.lua")
--   T.reset()                                 fresh world (globals reinstalled)
--   T.loadAddon("Fathom")                     run every file its TOC lists
--   T.loadStandalone("Larder")                a standalone build, as tools/build.lua makes it
--   T.fire("PLAYER_LOGIN")                    deliver an event to registered frames
--   T.advance(seconds)                        run due timers
--   T.world.combat = true                     enter combat (InCombatLockdown)
--   T.check(cond, msg) / T.eq(a, b, msg)      assertions
--   T.done()                                  print totals, exit non-zero on failure
--
-- The world (T.world) holds what the game would: units, auras, bags and
-- macros, Looking For Group results and your listing, and so on (see
-- T.reset). T.installTooltip, T.installGameTooltips, T.installMinimap and
-- T.recordMenus add game
-- frames only some suites want.
--
-- Frames are permissive: any method the mock doesn't know is a no-op that
-- returns nil, so tests only model the behaviour they care about
-- (T.strictFrames = true allows only real widget methods). Known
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

-- Raw deflate (RFC 1951) of stored blocks, and its inflate (stored blocks
-- only): the C_EncodingUtil mock's compression.
function T.storedDeflate(s)
    local out, i = {}, 1
    repeat
        local chunk = s:sub(i, i + 65534)
        i = i + 65535
        local last = i > #s and 1 or 0
        local n = #chunk
        out[#out + 1] = string.char(last, n % 256, math.floor(n / 256), (65535 - n) % 256, math.floor((65535 - n) / 256)) .. chunk
    until i > #s
    return table.concat(out)
end

function T.storedInflate(s)
    local out, pos = {}, 1
    while true do
        local head, a, b, c, d = s:byte(pos, pos + 4)
        if not d or head > 1 or a + b * 256 + c + d * 256 ~= 65535 then error("bad deflate") end
        local n = a + b * 256
        out[#out + 1] = s:sub(pos + 5, pos + 4 + n)
        pos = pos + 5 + n
        if head == 1 then return table.concat(out) end
    end
end

-- WCAG 2 relative luminance of { r, g, b } (0..1 each), and the contrast
-- ratio of two colours (1 to 21).
function T.luminance(col)
    local sum = 0
    for i, w in ipairs({ 0.2126, 0.7152, 0.0722 }) do
        local x = col[i]
        x = x <= 0.03928 and x / 12.92 or ((x + 0.055) / 1.055) ^ 2.4
        sum = sum + w * x
    end
    return sum
end
function T.contrast(a, b)
    local la, lb = T.luminance(a), T.luminance(b)
    if la < lb then la, lb = lb, la end
    return (la + 0.05) / (lb + 0.05)
end
-- fore drawn at alpha over back, as one opaque colour.
function T.over(fore, alpha, back)
    local out = {}
    for i = 1, 3 do out[i] = fore[i] * alpha + back[i] * (1 - alpha) end
    return out
end

-- Where a region or frame draws, as a comparable number: its frame's
-- level first (a child frame draws over every region of its parent when
-- its level is higher), then the region's layer, then its sublevel.
-- A frame compares as its level, under its own regions but over every
-- region of a frame with a lower level.
local LAYERS = { BACKGROUND = 1, BORDER = 2, ARTWORK = 3, OVERLAY = 4, HIGHLIGHT = 5 }
function T.drawOrder(r)
    local kind = rawget(r, "kind")
    if kind == "Texture" or kind == "FontString" then
        local parent = rawget(r, "parent")
        return parent:GetFrameLevel() * 100 + (LAYERS[rawget(r, "layer") or "ARTWORK"] or 3) * 10 + (rawget(r, "sublevel") or 0)
    end
    return r:GetFrameLevel() * 100
end

function T.done(name)
    if T.auditHeld and T.checkHeldParents then T.checkHeldParents(name) end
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
-- The wrappers of the mock's widget methods (the client's C API): a field
-- one of them writes is the widget's own state (see frameMT.__newindex).
local widgetMethod = setmetatable({}, { __mode = "k" })
local function pass(...) return ... end
-- Runs a script handler (an addon's or the game's): the boundary the
-- stack walk in frameMT.__newindex looks for. Whatever a handler writes is
-- judged by who caused the script to run, not by the widget method that
-- ran it (the game's OnShow runs tainted when an addon called Show).
local function scriptCall(fn, ...) return pass(fn(...)) end
T.scriptCall = scriptCall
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
            -- Not a tail call: the wrapper stays on the stack while the
            -- method runs, so __newindex can see it.
            return pass(fn(self, ...))
        end
        widgetMethod[w] = true
        wrapped[kind][method] = w
    end
    return w
end
local function noop() return nil end

-- Real widget methods the mock has no behaviour for (no-ops in strict mode).
local KNOWN_NOOPS = {}
for name in ([[
    RegisterForClicks RegisterForDrag RegisterForMouse SetAutoFocus SetClampedToScreen SetJustifyV
    SetMask SetMaxLetters SetTexCoord SetTextInsets EnableMouseWheel SetObeyStepOnDrag SetOrientation
    SetThumbTexture SetValueStep SetNonSpaceWrap SetSpacing SetFontObject
    SetHighlightTexture SetNormalTexture SetPushedTexture SetDisabledTexture SetDrawLayer
    SetBlendMode SetSnapToPixelGrid SetTexelSnappingBias SetIgnoreParentScale SetIgnoreParentAlpha SetToplevel
    SetUserPlaced SetResizable SetResizeBounds SetDontSavePosition SetMultiLine SetNumeric SetCursorPosition
    HighlightText SetFixedFrameStrata SetFixedFrameLevel SetHorizontalScroll SetScrollChild
    UpdateScrollChildRect SetClipsChildren Raise Lower SetShadowOffset SetShadowColor SetFlattensRenderLayers
    SetPropagateMouseMotion LockHighlight UnlockHighlight SetButtonState SetRotation
    SetGradient SetHorizTile SetVertTile SetTextHeight SetIndentedWordWrap SetHistoryLines SetCountInvisibleLetters
]]):gmatch("%a+") do KNOWN_NOOPS[name] = true end

-- Methods start with a capital letter; any other missing key is a missing
-- data field and reads as nil. Normally any capitalised key is a method
-- (a no-op when the mock has none). With T.strictFrames on, only methods
-- the mock implements or knows as real widget methods exist: a misspelt
-- or made-up method errors when called, and a missing child frame
-- (frame.OptionsButton) reads as nil, as in the game.
-- The fields the mock itself (or a test) added to a widget, the state
-- the client keeps inside C: T.mockWrote[frame][key] = true, so
-- T.fieldsWritten can tell them from an addon's writes (R4.9). A new field
-- is the mock's when, walking the stack up from the write, every Lua
-- function is under tests/ until either a widget method's wrapper (the
-- client's C code, which the addon may call) or the bottom of the stack.
-- Any addon file on the way (an addon calling the mock's game Lua, such as
-- Mixin or CharacterFrame:ShowSubFrame, or an addon script handler a
-- widget method ran) makes it the addon's write, as the client would
-- taint it. T.cstate(f, k, v) records a field as the widget's own whoever
-- calls it: for the per-area mocks' own C methods (GameTooltip:SetOwner).
local mockWrote = setmetatable({}, { __mode = "k" })
T.mockWrote = mockWrote
local getinfo = debug.getinfo

local function mockWrites()
    local level = 3 -- 1 this function, 2 __newindex, 3 the writer
    local inScript = false
    while true do
        local info = getinfo(level, "Sf")
        if not info then return true end
        -- A widget method ends the walk (its writes are the widget's own)
        -- unless a script handler ran in between: then the handler's write
        -- is judged by who called the widget method, further up.
        if info.func == scriptCall then inScript = true end
        if widgetMethod[info.func] and not inScript then return true end
        local src = info.source
        if src:sub(1, 1) == "@" and not src:find("^@tests/") then return false end
        -- A tail call hides who made it: it may have been an addon.
        if info.what == "tail" then return false end
        level = level + 1
    end
end

local function record(self, k, mine)
    local keys = mockWrote[self]
    if mine then
        if not keys then
            keys = {}
            mockWrote[self] = keys
        end
        keys[k] = true
    elseif keys then
        -- The key was gone (a test set it to nil): a new write is the
        -- addon's, whatever the mock wrote there before.
        keys[k] = nil
    end
end

function T.cstate(self, k, v)
    rawset(self, k, v)
    record(self, k, true)
end

-- A per-area mock's own versions of the client's widget methods (set on
-- one object, like GameTooltip:SetOwner): T.widgetMethods(obj) marks every
-- method obj holds itself (a capitalised name) as the client's C code, so
-- the fields they write are the widget's own state, as for the shared
-- widget methods. Call it once the object's methods are in, before an
-- addon loads.
function T.widgetMethods(obj)
    for k, fn in pairs(obj) do
        if type(k) == "string" and k:find("^%u") and type(fn) == "function" and not widgetMethod[fn] then
            local w = function(...) return pass(fn(...)) end
            widgetMethod[w] = true
            rawset(obj, k, w)
        end
    end
    return obj
end
local SMF = {} -- ScrollingMessageFrame's own methods (filled in below)
local frameMT = {
    __index = function(self, k)
        if type(k) ~= "string" or not k:find("^%u") then return nil end
        local kind = rawget(self, "kind") or "Frame"
        if kind == "ScrollingMessageFrame" and SMF[k] then return guard(kind, k, SMF[k]) end
        if not Frame[k] and (T.strictFrames or rawget(self, "plain")) and not KNOWN_NOOPS[k] then return nil end
        return guard(kind, k, Frame[k] or noop)
    end,
    __newindex = function(self, k, v)
        rawset(self, k, v)
        record(self, k, mockWrites())
    end,
}

local function newObject(kind, name, parent)
    local f = setmetatable({
        kind = kind, name = name, parent = parent, shown = true, scripts = {}, events = {},
        attributes = {}, points = {}, children = {}, alpha = 1, width = 0, height = 0,
        hooks = {}, secretAspects = {},
    }, frameMT)
    local own = {}
    for k in pairs(f) do own[k] = true end
    mockWrote[f] = own -- the mock's own fields, from the start
    if parent and type(parent) == "table" and parent.children then
        parent.children[#parent.children + 1] = f
    end
    allFrames[#allFrames + 1] = f
    if name then _G[name] = f end
    return f
end
T.newObject = newObject

-- ContainerFrameItemButtonTemplate's overlay textures, shown or hidden and
-- at the alpha its XML gives them (live Blizzard_UIPanels_Game/Mainline/
-- ContainerFrame.xml, lines 95-144). BattlepayItemTexture (the store's
-- blue item highlight) has neither hidden="true" nor alpha="0": it shows
-- on every button until ContainerFrameItemButtonMixin:UpdateNewItem (only
-- the game's own ContainerFrameMixin:UpdateItems calls it) or the hover
-- path (OnEnter -> OnUpdate) hides it. NewItemTexture and flash are shown
-- at alpha 0 and only glow through their animations; the game never hides
-- flash (flash is atlas-sized, larger than the button, so /fstack lists
-- it on neighbouring slots too). T.containerItemOwn(b, k) tells the keys
-- the template adds to the button from an addon's writes.
local CONTAINER_ITEM_REGIONS = {
    -- key, file or atlas, shown, alpha
    { "IconQuestTexture", nil, true, 1 },
    { "UpgradeIcon", "bags-greenarrow", false, 1 },
    { "flash", "bags-glow-flash", true, 0 },
    { "NewItemTexture", "bags-glow-green", true, 0 },
    { "BattlepayItemTexture", "Interface\\Store\\store-item-highlight", true, 1 },
    { "BagIndicator", "Interface\\Store\\store-item-highlight", false, 1 },
    { "ExtendedSlot", "Interface\\Buttons\\UI-Quickslot2", false, 0.5 },
    { "JunkIcon", "bags-junkcoin", false, 1 },
}
-- [button] = { [key] = the texture the mock made there }
local containerItemMade = setmetatable({}, { __mode = "k" })
-- Is b[k] still the template's own texture? Only then is the key the
-- game's: the same key holding anything else is an addon's write.
function T.containerItemOwn(b, k)
    local made = containerItemMade[b]
    return made ~= nil and made[k] ~= nil and rawget(b, k) == made[k]
end
function T.containerItemRegions(b)
    local made = {}
    containerItemMade[b] = made
    for _, r in ipairs(CONTAINER_ITEM_REGIONS) do
        local t = newObject("Texture", nil, b)
        made[r[1]] = t
        -- (the template's own keys, as the client sets them from its XML)
        T.cstate(t, "layer", "OVERLAY")
        T.cstate(t, "texture", r[2])
        T.cstate(t, "shown", r[3])
        T.cstate(t, "alpha", r[4])
        T.cstate(b, r[1], t)
    end
end
-- Which of the template's own overlays a viewer sees on b (shown under a
-- visible button, alpha above 0), as "key,key" in the order above.
function T.containerItemGlows(b)
    local out = {}
    for _, r in ipairs(CONTAINER_ITEM_REGIONS) do
        local t = rawget(b, r[1])
        if t and t:IsVisible() and (t.alpha or 1) > 0 and t.texture then out[#out + 1] = r[1] end
    end
    return table.concat(out, ",")
end

-- The game's shared font objects as live defines them (tests/lib/fonts.lua).
T.FONTS = dofile("tests/lib/fonts.lua")
-- What the game's own code calls on each hidden frame's parent
-- (T.checkHeldParents).
dofile("tests/lib/parents.lua")(T)

-- One builder kit for the per-area mocks (tests/lib/*.lua and the worlds
-- here), over made = { frames = {}, keys = {} }:
--   kit.game(f)            f is one of the game's: listed in made.frames
--   kit.sealed(f)          the fields f holds now are the game's own
--                          (made.keys[f]); call it once the game's code
--                          has given f its fields; again adds to them
--   kit.fontObject(name[, own])
--                          the game's font object of that name, made the
--                          first time with live's file, size, outline and
--                          colour (T.FONTS); own = { file, size, flags,
--                          colour } only for an object T.FONTS doesn't
--                          list (another addon's, like the quest
--                          tracker's). The sizes never depend on which mock
--                          loads first.
function T.mockKit(made)
    local kit = {}
    function kit.game(f)
        made.frames[#made.frames + 1] = f
        return f
    end
    function kit.sealed(f)
        local keys = made.keys[f] or {}
        for k in pairs(f) do keys[k] = true end
        made.keys[f] = keys
        return f
    end
    function kit.fontObject(name, own)
        local f = _G[name]
        if type(f) == "table" then return f end
        local spec = T.FONTS[name]
        assert(not (spec and own), name .. " is a shared font object: its size comes from tests/lib/fonts.lua")
        spec = spec or own
        assert(spec, name .. " is not in tests/lib/fonts.lua: add it from the live source")
        f = kit.game(newObject("Font", name))
        local c = spec[4] or { 1, 1, 1, 1 }
        f.font = { spec[1], spec[2], spec[3] or "" }
        f.textColor = { c[1], c[2], c[3], c[4] or 1 }
        return kit.sealed(f)
    end
    return kit
end

-- Protected frames (made from a secure template) refuse these from addon
-- code in combat, as the client does (ADDON_ACTION_BLOCKED): the mock
-- records each such call in T.world.secureCalls and still carries it out.
-- Code the game runs securely (the group header's own updates, state
-- drivers) runs inside T.secure(fn) and is not recorded.
local secureDepth = 0
-- True while the game's own (secure) code runs.
function T.isSecure() return secureDepth > 0 end
function T.secure(fn, ...)
    secureDepth = secureDepth + 1
    local ok, err = pcall(fn, ...)
    secureDepth = secureDepth - 1
    if not ok then error(err, 0) end
end
-- Addon code the secure code calls (script handlers, CallMethod) runs as
-- addon code again: its protected calls in combat are recorded.
function T.insecure(fn, ...)
    local depth = secureDepth
    secureDepth = 0
    local ok, err = pcall(scriptCall, fn, ...)
    secureDepth = depth
    if not ok then error(err, 0) end
end
-- Watches hooksecurefunc from now on (call it after T.reset, before the
-- addon loads). Returns two tables, hooked[tbl][name] = true and
-- hookCount[tbl][name] = how many hooks: the keys a secure hook may add to
-- the game's tables, and how often each was hooked. The hooks themselves
-- run as the mock's hooksecurefunc runs them: as addon code (T.reset).
function T.trackHooks()
    local hooked, hookCount = {}, {}
    local realHook = _G.hooksecurefunc
    _G.hooksecurefunc = function(tbl, name, fn)
        if type(tbl) == "string" then tbl, name, fn = _G, tbl, name end
        hooked[tbl] = hooked[tbl] or {}
        hooked[tbl][name] = true
        hookCount[tbl] = hookCount[tbl] or {}
        hookCount[tbl][name] = (hookCount[tbl][name] or 0) + 1
        return realHook(tbl, name, fn)
    end
    return hooked, hookCount
end

-- The test harness every suite shares (roadmap R4.9). One copy each, so
-- they can't drift apart.

-- The fields each frame holds now: { [frame] = { [key] = true } }, for
-- T.fieldsWritten. Into into (a table), when given.
function T.rememberFields(frames, into)
    into = into or {}
    for _, f in ipairs(frames) do
        local keys = {}
        for k in pairs(f) do keys[k] = true end
        into[f] = keys
    end
    return into
end

-- Fields written on the game's frames since they were remembered, as
-- "Name.key, ..." (sorted), or "" when none. Writing a field on a game
-- frame taints it; only a secure hook may add to it. A field the mock
-- itself added (T.mockWrote: written from code under tests/, the state the
-- client keeps inside C) is not counted; any other new field is.
--   frames  the frames to look at (a list), or nil for every frame known
--           has
--   known   { [frame] = { [key] = true } }: the fields each frame had (its
--           own, the game's), from T.rememberFields or a per-area mock's
--           keys; or a list of such tables (a field in any of them is
--           the frame's own). A frame none of them has is skipped.
--   hooked  T.trackHooks' first table, or nil: keys a secure hook added
function T.fieldsWritten(frames, known, hooked)
    local tables = rawget(known, 1) and known or { known }
    if not frames then
        frames = {}
        for _, t in ipairs(tables) do
            for f in pairs(t) do frames[#frames + 1] = f end
        end
    end
    local bad, seen = {}, {}
    for _, f in ipairs(frames) do
        if not seen[f] then
            seen[f] = true
            local own = {}
            for _, t in ipairs(tables) do
                if t[f] then own[#own + 1] = t[f] end
            end
            if #own > 0 then
                for k in pairs(f) do
                    local mine = (mockWrote[f] and mockWrote[f][k]) or (hooked and hooked[f] and hooked[f][k])
                    for _, keys in ipairs(own) do mine = mine or keys[k] end
                    if not mine then
                        bad[#bad + 1] = tostring(rawget(f, "name") or rawget(f, "kind") or "?") .. "." .. tostring(k)
                    end
                end
            end
        end
    end
    table.sort(bad)
    return table.concat(bad, ", ")
end

-- The game's Settings panel, enough for Fathom to register its page.
function T.settingsStub()
    _G.Settings = {
        RegisterCanvasLayoutCategory = function(frame, name) return { frame = frame, name = name } end,
        RegisterAddOnCategory = function() end,
    }
end

-- Did any printed line contain words (plain text, not a pattern)?
function T.said(words)
    for _, line in ipairs(T.world.printed) do
        if line:find(words, 1, true) then return true end
    end
    return false
end

-- A colour { r, g, b[, a] } as "r,g,b", for comparing.
function T.rgb(c) return table.concat({ c[1], c[2], c[3] }, ",") end
-- Implicit protection (T.implicitProtection = true, for suites that model
-- it): like the client, a frame that holds a protected frame (at any depth)
-- or has one anchored to it is protected too, though not explicitly.
local function protectedAt(f, seen)
    if rawget(f, "protected") then return true end
    if not T.implicitProtection then return false end
    seen = seen or {}
    if seen[f] then return false end
    seen[f] = true
    for _, c in ipairs(rawget(f, "children") or {}) do
        if rawget(c, "kind") ~= "Texture" and rawget(c, "kind") ~= "FontString" and protectedAt(c, seen) then
            return true
        end
    end
    for _, other in ipairs(allFrames) do
        if other ~= f and rawget(other, "protected") then
            for _, pt in ipairs(rawget(other, "points") or {}) do
                if pt[2] == f then return true end
            end
        end
    end
    return false
end
T.protectedAt = protectedAt
local function guarded(self, what)
    if protectedAt(self) and T.world.combat and secureDepth == 0 then
        T.world.secureCalls[#T.world.secureCalls + 1] = what .. "(" .. tostring(rawget(self, "name")) .. ")"
    end
end
T.guarded = guarded

-- Like the client, a frame's shown children that become visible (or stop
-- being visible) with it get OnShow (or OnHide) too.
--
-- A game script (the game's own handler from its template, set with
-- T.gameScript) runs as the client runs it: only when the frame's
-- visibility really changes, and in the security of whoever caused the
-- change. So a game handler run by an addon's Show, Hide or SetParent
-- runs as addon code (tainted), and one run by the game's secure code
-- runs securely. Other handlers keep the mock's older rule: they run as
-- addon code on every Show and Hide of the frame itself.
function T.gameScript(f, script, fn)
    f.scripts[script] = fn
    local own = rawget(f, "gameScripts")
    if not own then
        own = {}
        f.gameScripts = own
    end
    own[script] = true
end
local function isGame(f, script)
    local own = rawget(f, "gameScripts")
    return own ~= nil and own[script] == true
end
local function run(f, script)
    local fn = f.scripts[script]
    if not fn then return end
    if isGame(f, script) then scriptCall(fn, f) else T.insecure(fn, f) end
end
local function toChildren(f, script)
    for _, c in ipairs(f.children) do
        if c.shown then
            run(c, script)
            toChildren(c, script)
        end
    end
end
function Frame:Show()
    guarded(self, "Show")
    if self.shown then return end
    self.shown = true
    local visible = self:IsVisible()
    if rawget(self, "groupHeader") and visible then T.updateHeader(self) end
    -- Addon handlers run as addon code even when the game's secure code
    -- showed the frame (a header's button, a state driver).
    if self.scripts.OnShow and (visible or not isGame(self, "OnShow")) then run(self, "OnShow") end
    if visible then toChildren(self, "OnShow") end
    if T.onVisibility then T.onVisibility() end
end
function Frame:Hide()
    guarded(self, "Hide")
    if not self.shown then return end
    local was = self:IsVisible()
    self.shown = false
    if self.scripts.OnHide and (was or not isGame(self, "OnHide")) then run(self, "OnHide") end
    if was then toChildren(self, "OnHide") end
    if T.onVisibility then T.onVisibility() end
end
T.FrameHide = Frame.Hide -- (tests that count Hide calls wrap it)
-- Like the client: SetShown changes the state itself (OnShow and OnHide
-- run), without going through the Lua Show or Hide, so secure hooks on
-- those don't see it.
function Frame:SetShown(on) if on then Frame.Show(self) else Frame.Hide(self) end end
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
-- Like the client, the old parent loses the child and the new one gains it
-- (GetChildren), and a frame whose visibility changes with it is told
-- (T.onVisibility, for suites that model OnShow and OnHide of game frames).
-- Its OnShow or OnHide and its shown children's run then, as the client
-- runs them when a new parent changes what is visible: game scripts
-- (T.gameScript) in the caller's security, addon handlers as addon code.
function Frame:SetParent(p)
    guarded(self, "SetParent")
    local was = self.shown and self:IsVisible()
    local old = rawget(self, "parent")
    if old ~= p then
        if type(old) == "table" and rawget(old, "children") then
            for i, c in ipairs(old.children) do
                if c == self then table.remove(old.children, i) break end
            end
        end
        if type(p) == "table" and rawget(p, "children") then p.children[#p.children + 1] = self end
    end
    self.parent = p
    local now = self.shown and self:IsVisible()
    if was ~= now then
        local script = now and "OnShow" or "OnHide"
        run(self, script)
        toChildren(self, script)
    end
    if T.onVisibility then T.onVisibility() end
end
function Frame:GetObjectType() return self.kind end
-- As the client: SetPoint adds an anchor (replacing only one on the same
-- point) and they all stay until ClearAllPoints.
function Frame:SetPoint(...)
    guarded(self, "SetPoint")
    local p = { ... }
    for i, q in ipairs(self.points) do
        if q[1] == p[1] then self.points[i] = p return end
    end
    self.points[#self.points + 1] = p
end
function Frame:ClearAllPoints() guarded(self, "ClearAllPoints") self.points = {} end
function Frame:GetPoint(i)
    local p = self.points[i or 1]
    if p then return unpack(p) end
end
function Frame:GetNumPoints() return #self.points end
function Frame:SetAllPoints(rel) self.points = { { "ALL", rel } } end
-- A change of size runs OnSizeChanged (width, height), as the client does.
local function sized(self, w, h)
    if (w ~= self.width or h ~= self.height) then
        self.width, self.height = w, h
        local fn = self.scripts and self.scripts.OnSizeChanged
        if fn then fn(self, w, h) end
    end
end
function Frame:SetSize(w, h) guarded(self, "SetSize") sized(self, w, h) end
function Frame:SetWidth(w) guarded(self, "SetWidth") sized(self, w, self.height) end
function Frame:SetHeight(h) guarded(self, "SetHeight") sized(self, self.width, h) end
-- A frame sized only by SetAllPoints has its anchor's size (as the client).
local function allPoints(self)
    local p = self.points[1]
    if p and p[1] == "ALL" and type(p[2]) == "table" then return p[2] end
end
function Frame:GetWidth()
    local rel = allPoints(self)
    if rel and (self.width or 0) == 0 then return rel:GetWidth() end
    return self.width
end
function Frame:GetHeight()
    local rel = allPoints(self)
    if rel and (self.height or 0) == 0 then return rel:GetHeight() end
    return self.height
end
function Frame:GetSize() return self.width, self.height end
function Frame:SetScale(s) guarded(self, "SetScale") self.scale = s end
function Frame:RegisterForClicks(...) guarded(self, "RegisterForClicks") self.clicks = { ... } end
function Frame:GetScale() return self.scale or 1 end
-- The scale on screen: its own times its parents' (as the client).
function Frame:GetEffectiveScale()
    local p = rawget(self, "parent")
    local up = (type(p) == "table" and p.GetEffectiveScale) and p:GetEffectiveScale() or 1
    return (self.scale or 1) * up
end
-- Screen position: tests set f.left and f.bottom (default 0).
function Frame:GetLeft() return self.left or 0 end
function Frame:GetBottom() return self.bottom or 0 end
function Frame:GetTop() return (self.bottom or 0) + self.height end
function Frame:GetRight() return (self.left or 0) + self.width end
function Frame:GetCenter() return (self.left or 0) + self.width / 2, (self.bottom or 0) + self.height / 2 end
function Frame:SetScript(name, fn) self.scripts[name] = fn end
function Frame:GetScript(name) return self.scripts[name] end
function Frame:HookScript(name, fn)
    self.hooks[name] = self.hooks[name] or {}
    table.insert(self.hooks[name], fn)
    local old = self.scripts[name]
    self.scripts[name] = function(...)
        if old then old(...) end
        return fn(...)
    end
end
-- W.unknownEvents[e] = true: an event this client doesn't have (the
-- client raises on registering one).
function Frame:RegisterEvent(e)
    if T.world and T.world.unknownEvents and T.world.unknownEvents[e] then
        error(("RegisterEvent: unknown event %s"):format(tostring(e)), 2)
    end
    self.events[e] = true
end
-- The same for RegisterUnitEvent.
function Frame:RegisterUnitEvent(e, ...)
    if T.world and T.world.unknownEvents and T.world.unknownEvents[e] then
        error(("RegisterUnitEvent: unknown event %s"):format(tostring(e)), 2)
    end
    self.events[e] = { ... }
end
function Frame:UnregisterEvent(e) self.events[e] = nil end
function Frame:UnregisterAllEvents() self.events = {} end
function Frame:IsEventRegistered(e) return self.events[e] ~= nil end
function Frame:SetID(id) self.id = id end
function Frame:GetID() return self.id or 0 end
-- Like the client: OnAttributeChanged runs after each change, and a group
-- header updates its buttons (T.updateHeader) when it is visible.
function Frame:SetAttribute(k, v)
    guarded(self, "SetAttribute")
    self.attributes[k] = v
    if self.scripts.OnAttributeChanged then T.insecure(self.scripts.OnAttributeChanged, self, k, v) end
    if rawget(self, "groupHeader") and not rawget(self, "configuring") and self:IsVisible() then T.updateHeader(self) end
end
function Frame:CallMethod(name, ...) local fn = rawget(self, name); if fn then T.insecure(fn, self, ...) end end
-- Frame refs (SecureHandlerSetFrameRef) and snippets kept in attributes
-- (RunAttribute): the snippet runs as plain Lua with self as the frame,
-- as a header's initialConfigFunction does here.
function Frame:GetFrameRef(label) return self.attributes["frameref-" .. tostring(label)] end
function Frame:RunAttribute(name, ...)
    local code = self.attributes[name]
    if type(code) ~= "string" then return end
    local fn = assert(loadstring(code))
    setfenv(fn, setmetatable({ self = self }, { __index = _G }))
    return fn(...)
end
function Frame:GetAttribute(k) return self.attributes[k] end
-- Like the client: a font string with no font (none set, no font object,
-- no template) refuses text: "FontString:SetText(): Font not set".
local function fontSet(self)
    if rawget(self, "kind") ~= "FontString" then return end
    if rawget(self, "font") or rawget(self, "fontObject") or rawget(self, "template") then return end
    error("FontString:SetText(): Font not set", 3)
end
function Frame:SetText(t)
    fontSet(self)
    self.secretAspects.Text = Secret.is(t) or nil
    self.text = Secret.reveal(t)
end
function Frame:GetText()
    if self.secretAspects.Text then return Secret.new(self.text) end
    return self.text
end
function Frame:SetFormattedText(fmt, ...)
    fontSet(self)
    local args, secret = {}, false
    for i = 1, select("#", ...) do
        local v = select(i, ...)
        if Secret.is(v) then secret = true end
        args[i] = Secret.reveal(v)
    end
    self.secretAspects.Text = secret or nil
    self.text = fmt:format(unpack(args, 1, select("#", ...)))
end
-- Kept, as the client does, so a test can read which side text is set to.
function Frame:SetJustifyH(j) T.cstate(self, "justifyH", j) end
function Frame:GetJustifyH() return self.justifyH or "CENTER" end
-- About half the font size a character (6 px at 12). A font in
-- T.world.fontWidths (file = factor) is that much wider (a monospace
-- font, say), in the width and in where lines wrap.
local function charWidth(self)
    local size = self.font and self.font[2] or 12
    local file = self.font and self.font[1]
    local wide = file and T.world and T.world.fontWidths and T.world.fontWidths[file] or 1
    return size / 2 * wide
end
-- Like the client: a string given a width (SetWidth, or a left and a
-- right anchor on its parent) measures no wider than that width;
-- GetUnboundedStringWidth is the width it would take on one line.
local LEFTS = { LEFT = true, TOPLEFT = true, BOTTOMLEFT = true }
local RIGHTS = { RIGHT = true, TOPRIGHT = true, BOTTOMRIGHT = true }
local function boundWidth(self)
    if self.width and self.width > 0 then return self.width end
    local l, r
    for _, q in ipairs(self.points or {}) do
        if LEFTS[q[1]] then l = q elseif RIGHTS[q[1]] then r = q end
    end
    if not (l and r) then return nil end
    -- Only anchors on the parent: { point, x, y } or { point }.
    if (l[2] ~= nil and type(l[2]) ~= "number") or (r[2] ~= nil and type(r[2]) ~= "number") then return nil end
    local parent = rawget(self, "parent")
    local pw = type(parent) == "table" and parent.GetWidth and parent:GetWidth()
    if not pw or pw <= 0 then return nil end
    return pw - (l[2] or 0) + (r[2] or 0)
end
-- A Battle.net name ("|K...|k" escape) is shown as the real name: the
-- unbounded width comes back tiny (0.83), GetStringWidth is the real one.
local function isBnetText(self) return tostring(self.text or ""):find("|K", 1, true) ~= nil end
function Frame:GetUnboundedStringWidth()
    if isBnetText(self) then return 0.83 end
    return #(tostring(self.text or "")) * charWidth(self)
end
function Frame:GetStringWidth()
    local raw, bound = #(tostring(self.text or "")) * charWidth(self), boundWidth(self)
    if bound and bound > 0 and raw > bound then return bound end
    return raw
end
-- Wrapped text: about 14 px a line at the width set (6 px a character),
-- lines = ceil(GetStringWidth / width) for each line the text breaks
-- ("\n"). A line grows with fonts over 12.5 (the text size in windows):
-- 14 px up to there, then about 1.12 x the size.
-- SetWordWrap(false) keeps each line on one line (cut with "..." at the
-- width set); SetMaxLines(n) stops after n lines. IsTruncated: the text
-- didn't fit and was cut.
function Frame:SetWordWrap(on) self.wordWrap = on and true or false end
function Frame:SetMaxLines(n) self.maxLines = n end
function Frame:IsTruncated()
    local width = self.width
    if not width or width <= 0 then return false end
    if self.wordWrap ~= false and self.maxLines ~= 1 then return false end
    for part in (tostring(self.text or "") .. "\n"):gmatch("([^\n]*)\n") do
        if #part * charWidth(self) > width then return true end
    end
    return false
end
function Frame:GetStringHeight()
    local size = self.font and self.font[2] or 12
    local lineH = math.max(14, math.ceil(size * 1.12 - 0.001))
    local width = self.width
    if self.wordWrap == false then width = nil end
    local text = tostring(self.text or "")
    local half = charWidth(self)
    local lines = 0
    for part in (text .. "\n"):gmatch("([^\n]*)\n") do
        if not width or width <= 0 then
            lines = lines + 1
        else
            lines = lines + math.max(1, math.ceil(#part * half / width))
        end
    end
    if self.maxLines and self.maxLines > 0 then lines = math.min(lines, self.maxLines) end
    return math.max(1, lines) * lineH
end
-- Like the client: nil until a font is set (so the modules' fallback to
-- the game font can be tested; set self.refuseFont to refuse SetFont).
function Frame:SetFont(font, size, flags)
    if self.refuseFont or T.world.refusedFonts[font] then return false end
    self.font = { font, size, flags }
    return true
end
function Frame:GetFont()
    local f = self.font
    if not f then
        -- A font string following a font object (until given its own).
        local o = rawget(self, "fontObject")
        if o then return o:GetFont() end
        return nil
    end
    return f[1], f[2], f[3]
end
-- Like the client: a font string follows the font object it is given
-- (its own font is dropped); a Font object takes a copy of the other's
-- font. An unknown object (nil) changes nothing.
function Frame:SetFontObject(obj)
    if type(obj) == "string" then obj = _G[obj] end
    if type(obj) ~= "table" then return end
    if rawget(self, "kind") == "Font" then
        local file, size, flags = obj:GetFont()
        self.font = file and { file, size, flags } or nil
        return
    end
    self.fontObject, self.font = obj, nil
end
function Frame:GetFontObject() return rawget(self, "fontObject") end
-- Font:GetFontObjectForAlphabet(alphabet): the family member's Font for
-- that alphabet (a family made by CreateFontFamily, or a test's own font
-- with .alphabets = { [alphabet] = Font }); nil for an alphabet it hasn't.
function Frame:GetFontObjectForAlphabet(alphabet)
    local a = rawget(self, "alphabets")
    return a and a[alphabet] or nil
end
-- On a font string the text colour and the vertex colour are one colour
-- (as in the client: SetVertexColor recolours the text).
function Frame:SetTextColor(r, g, b, a)
    self.textColor = { r, g, b, a }
    if rawget(self, "kind") == "FontString" then self.color = { r, g, b, a } end
end
function Frame:SetColorTexture(r, g, b, a) self.color = { r, g, b, a } end
function Frame:SetVertexColor(r, g, b, a)
    self.color = { r, g, b, a }
    if rawget(self, "kind") == "FontString" then self.textColor = { r, g, b, a } end
end
function Frame:GetVertexColor()
    local c = self.color or { 1, 1, 1, 1 }
    return c[1], c[2], c[3], c[4] or 1
end
-- A font string's text scale (on top of its font's size), as the client.
function Frame:SetTextScale(s) self.textScale = s end
function Frame:GetTextScale() return self.textScale or 1 end
function Frame:SetDesaturated(on) self.desaturated = on end
function Frame:SetTexture(t, wrapH, wrapV) self.texture, self.wrapH, self.wrapV = t, wrapH, wrapV end
function Frame:SetHorizTile(on) self.horizTile = on end
function Frame:SetVertTile(on) self.vertTile = on end
function Frame:GetTexture() return self.texture end
-- As the client, an atlas sets the texture coordinates to its region of
-- the sheet (here a made-up one, never the whole sheet), so a SetTexCoord
-- after it, which would show the whole sheet, shows in the coordinates.
function Frame:SetAtlas(a, _, _, _, wrapH, wrapV)
    self.atlas, self.wrapH, self.wrapV = a, wrapH, wrapV
    self.texCoord = { 0.25, 0.5, 0.125, 0.375 }
end
function Frame:GetAtlas() return self.atlas end
function Frame:SetTexCoord(...) self.texCoord = { ... } end
-- As the client: the eight corners (ULx, ULy, LLx, LLy, URx, URy, LRx,
-- LRy), from either form SetTexCoord was given (left, right, top, bottom,
-- or the eight); the whole texture until set.
function Frame:GetTexCoord()
    local t = self.texCoord
    if not t then return 0, 0, 0, 1, 1, 0, 1, 1 end
    if #t == 4 then return t[1], t[3], t[1], t[4], t[2], t[3], t[2], t[4] end
    return unpack(t, 1, 8)
end
function Frame:SetAlpha(a) self.alpha = a end
function Frame:GetAlpha()
    if self.secretAspects.Alpha then return Secret.new(self.alpha) end
    return self.alpha
end
function Frame:SetAlphaFromBoolean(b, onTrue, onFalse)
    if Secret.is(b) then self.secretAspects.Alpha = true end
    if Secret.reveal(b) then self.alpha = onTrue or 1 else self.alpha = onFalse or 0 end
end
-- colorIfTrue and colorIfFalse are colour objects (CreateColor), as the
-- client's API docs type them; the boolean may be secret.
function Frame:SetVertexColorFromBoolean(b, ifTrue, ifFalse)
    if type(ifTrue) ~= "table" or type(ifFalse) ~= "table" or not ifTrue.GetRGBA or not ifFalse.GetRGBA then
        error("SetVertexColorFromBoolean: colour objects expected", 2)
    end
    if Secret.is(b) then
        self.secretAspects.VertexColor = true
        self.secretAspects.Alpha = true
    end
    local c = Secret.reveal(b) and ifTrue or ifFalse
    self.color = { c:GetRGBA() }
    if rawget(self, "kind") == "FontString" then self.textColor = { c:GetRGBA() } end
end
-- W.barRefusesSecretRange: a StatusBar that raises when its range is a
-- secret (a client that doesn't take one there).
function Frame:SetMinMaxValues(lo, hi)
    if T.world and T.world.barRefusesSecretRange and (Secret.is(lo) or Secret.is(hi)) then
        error("SetMinMaxValues: secret values are not accepted here", 2)
    end
    if Secret.is(lo) or Secret.is(hi) then self.secretAspects.BarValue = true end
    self.min, self.max = Secret.reveal(lo), Secret.reveal(hi)
    -- Also lets go of a timer duration (the game's EncounterTimeline resets
    -- its timer bars with SetMinMaxValues(0, 0) for that).
    self.timerDuration, self.timerDirection, self.timerInterpolation = nil, nil, nil
end
function Frame:GetMinMaxValues()
    if self.secretAspects.BarValue then return Secret.new(self.min), Secret.new(self.max) end
    return self.min, self.max
end
function Frame:SetValue(v)
    -- The game's StatusBar:SetValue takes a number (or a secret), not nil.
    if v == nil then error("SetValue: bad argument #1 (number expected, got nil)", 2) end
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
-- Setters the API docs mark HasRestrictions = true (live,
-- SimpleFrameAPIDocumentation.lua and SimpleScriptRegionAPIDocumentation.lua):
-- on any frame, addon code may call them only out of combat. A call from
-- addon code in combat is recorded in T.world.secureCalls, as the
-- protected-frame calls are.
local function restrictedInCombat(what)
    if T.world.combat and secureDepth == 0 then T.world.secureCalls[#T.world.secureCalls + 1] = what end
end
-- Since 10.1.5 addons may choose where a key goes only out of combat.
function Frame:SetPropagateKeyboardInput(on)
    restrictedInCombat("SetPropagateKeyboardInput")
    if T.world.combat then error("ADDON_ACTION_BLOCKED: SetPropagateKeyboardInput in combat", 2) end
    self.propagate = on
end
function Frame:SetPropagateMouseClicks(on)
    restrictedInCombat("SetPropagateMouseClicks")
    self.propagateClicks = on
end
function Frame:EnableKeyboard(on) self.keyboard = on end
function Frame:SetHitRectInsets(l, r, t, b) self.hitInsets = { l, r, t, b } end
function Frame:GetHitRectInsets()
    local h = self.hitInsets or { 0, 0, 0, 0 }
    return h[1], h[2], h[3], h[4]
end
-- Text box focus (scripts are the caller's to fire, as before).
function Frame:SetFocus() self.focused = true end
function Frame:ClearFocus() self.focused = false end
function Frame:HasFocus() return self.focused == true end
function Frame:SetMotionScriptsWhileDisabled(on) self.motionWhileDisabled = on end
-- Point at a frame as the game would: a greyed-out button gets OnEnter only
-- with motion scripts while disabled switched on.
function T.hover(frame)
    if frame.enabled == false and not frame.motionWhileDisabled then return end
    if frame.scripts.OnEnter then scriptCall(frame.scripts.OnEnter, frame) end
end
function Frame:Enable() self.enabled = true end
function Frame:Disable() self.enabled = false end
function Frame:IsEnabled() return self.enabled ~= false end
function Frame:Click(button)
    if self.scripts.OnClick then scriptCall(self.scripts.OnClick, self, button or "LeftButton", true) end
end
-- Like the client: GetChildren gives the child frames, GetRegions the
-- textures and font strings (animation groups are neither).
local REGION_KINDS = { Texture = true, FontString = true, MaskTexture = true, Line = true }
local function childrenOf(self, regions)
    local out = {}
    for _, c in ipairs(self.children) do
        local kind = rawget(c, "kind")
        if kind ~= "AnimationGroup" and (REGION_KINDS[kind] or false) == regions then out[#out + 1] = c end
    end
    return unpack(out)
end
function Frame:GetChildren() return childrenOf(self, false) end
-- The animation groups made on it (CreateAnimationGroup or XML).
function Frame:GetAnimationGroups()
    local out = {}
    for _, c in ipairs(self.children) do
        if rawget(c, "kind") == "AnimationGroup" then out[#out + 1] = c end
    end
    return unpack(out)
end
function Frame:GetRegions() return childrenOf(self, true) end
function Frame:GetNumChildren() return select("#", childrenOf(self, false)) end
function Frame:GetDrawLayer() return self.layer, self.sublevel or 0 end
function Frame:GetTextColor()
    local c = self.textColor or { 1, 1, 1, 1 }
    return c[1], c[2], c[3], c[4] or 1
end
function Frame:GetStatusBarColor()
    local c = self.barColor or { 1, 1, 1, 1 }
    return c[1], c[2], c[3], c[4] or 1
end
-- Two answers, as the client: protected at all, and explicitly.
function Frame:IsProtected()
    local explicit = rawget(self, "protected") == true
    return explicit or protectedAt(self), explicit
end
function Frame:IsForbidden() return false end
-- Under the cursor: tests set f.mouseOver.
-- A hidden frame is never under the pointer.
function Frame:IsMouseOver() return self.mouseOver == true and self:IsVisible() end
-- Regions keep their draw layer and sublevel (T.drawOrder compares them).
-- A font string keeps its template (a font from it: text allowed).
function Frame:CreateTexture(name, layer, _, sublevel)
    local t = newObject("Texture", name, self)
    t.layer, t.sublevel = layer, sublevel
    return t
end
function Frame:CreateFontString(name, layer, template, sublevel)
    local t = newObject("FontString", name, self)
    t.layer, t.sublevel, t.template = layer, sublevel, template
    return t
end
function Frame:SetDrawLayer(layer, sublevel) self.layer, self.sublevel = layer, sublevel end
function Frame:CreateMaskTexture(name) return newObject("MaskTexture", name, self) end
function Frame:CreateAnimationGroup() return newObject("AnimationGroup", nil, self) end
-- Animation groups and their animations keep what they were given;
-- playing is a flag (the mock draws no animation): T.advance doesn't run
-- them, as the client runs them in C with no Lua.
function Frame:CreateAnimation(kind, name) return newObject(kind or "Animation", name, self) end
function Frame:SetLooping(how) self.looping = how end
function Frame:GetLooping() return self.looping or "NONE" end
function Frame:Play() self.playing = true end
function Frame:Stop() self.playing = false end
function Frame:IsPlaying() return self.playing == true end
function Frame:SetFromAlpha(v) self.fromAlpha = v end
function Frame:SetToAlpha(v) self.toAlpha = v end
function Frame:SetDuration(v) self.duration = v end
function Frame:SetOrder(v) self.order = v end
function Frame:SetSmoothing(v) self.smoothing = v end
function Frame:EnableMouse(on) guarded(self, "EnableMouse") self.mouse = on end
function Frame:IsMouseEnabled() return self.mouse ~= false and self.mouse ~= nil end
-- Clicks and motion apart, as the client: SetMouseClickEnabled and
-- SetMouseMotionEnabled each override half of EnableMouse, and
-- SetPassThroughButtons lets those buttons' clicks reach the frame below.
-- T.mouseClick (tests/lib/containerclick.lua) reads them.
function Frame:SetMouseClickEnabled(on) self.mouseClick = on and true or false end
function Frame:SetMouseMotionEnabled(on) self.mouseMotion = on and true or false end
function Frame:IsMouseClickEnabled()
    if self.mouseClick ~= nil then return self.mouseClick end
    return self.mouse == true
end
function Frame:IsMouseMotionEnabled()
    if self.mouseMotion ~= nil then return self.mouseMotion end
    return self.mouse == true
end
function Frame:SetPassThroughButtons(...)
    restrictedInCombat("SetPassThroughButtons")
    self.passThrough = { ... }
end
function Frame:GetPassThroughButtons() return unpack(self.passThrough or {}) end
function Frame:EnableMouseWheel(on) self.mouseWheel = on end
function Frame:SetMovable(on) self.movable = on end
function Frame:IsMovable() return self.movable end
function Frame:StartMoving() self.moving = true end
function Frame:StopMovingOrSizing() self.moving = false end
function Frame:SetBackdrop(b) self.backdrop = b end
function Frame:SetBackdropColor(...) self.backdropColor = { ... } end
function Frame:SetBackdropBorderColor(...) self.backdropBorderColor = { ... } end
function Frame:SetStatusBarTexture(t)
    self.statusBarTexture = t
    local tex = Frame.GetStatusBarTexture(self)
    tex.texture, tex.atlas = t, nil
end
function Frame:GetStatusBarTexture() self.barTexture = self.barTexture or newObject("Texture", nil, self) return self.barTexture end
function Frame:SetStatusBarColor(...) self.barColor = { ... } end
function Frame:GetStatusBarColor() local c = self.barColor or { 1, 1, 1, 1 } return c[1], c[2], c[3], c[4] or 1 end
-- A reverse-filled bar fills from its right end (heal absorbs).
function Frame:SetReverseFill(on) self.reverseFill = on and true or false end
function Frame:GetReverseFill() return self.reverseFill == true end
-- Children drawn outside the frame are cut off at its edges.
function Frame:SetClipsChildren(on) self.clipsChildren = on and true or false end
function Frame:DoesClipChildren() return self.clipsChildren == true end
function Frame:SetBlendMode(mode) self.blendMode = mode end
-- Cooldown:Clear() empties it (and counts, for assertions).
function Frame:Clear()
    self.cleared = (self.cleared or 0) + 1
    self.cooldown = nil
    if self.kind == "ScrollingMessageFrame" then self.smfLines = {} end
end
-- A ScrollingMessageFrame keeps its lines in v.smfLines ({ text, faded });
-- a new line is fully visible, Clear drops them all, and T.fadeOut(v)
-- fades what is there (the game does that with time, when SetFading is on).
function SMF:AddMessage(text)
    self.smfLines = self.smfLines or {}
    self.smfLines[#self.smfLines + 1] = { text = text, faded = false }
end
function SMF:SetFading(on) self.fading = on and true or false end
function SMF:SetTimeVisible(n) self.timeVisible = n end
function SMF:SetFadeDuration(n) self.fadeDuration = n end
function T.fadeOut(view)
    for _, l in ipairs(view.smfLines or {}) do l.faded = true end
end
function T.fadedLines(view)
    local faded, total = 0, #(view.smfLines or {})
    for _, l in ipairs(view.smfLines or {}) do if l.faded then faded = faded + 1 end end
    return faded, total
end
-- The countdown numbers the Cooldown widget draws itself (2.7).
function Frame:SetHideCountdownNumbers(hide) self.hideCountdownNumbers = hide and true or false end
function Frame:SetMinimumCountdownDuration(ms) self.minimumCountdownDuration = ms end
function Frame:GetCountdownFontString()
    local fs = rawget(self, "countdownFontString")
    if not fs then
        fs = newObject("FontString", nil, self)
        T.cstate(self, "countdownFontString", fs)
    end
    return fs
end
function Frame:SetCooldown(start, duration)
    if Secret.is(start) or Secret.is(duration) then self.secretAspects.Cooldown = true end
    self.cooldown = { Secret.reveal(start), Secret.reveal(duration) }
end
-- Secrets refused by the guard above. A duration object is a plain object
-- (secret times inside it are fine); W.timerRefused makes the bar refuse
-- every duration, for the fallback path.
function Frame:SetTimerDuration(d, interpolation, direction)
    if d == nil then error("SetTimerDuration: bad argument #1 (LuaDurationObject expected, got nil)", 2) end
    if T.world and T.world.timerRefused then error("SetTimerDuration: refused", 2) end
    self.timerDuration, self.timerInterpolation, self.timerDirection = d, interpolation or 0, direction or 0
end
function Frame:GetTimerDuration() return self.timerDuration end
function Frame:SetCooldownFromExpirationTime(expiration, duration)
    if Secret.is(expiration) or Secret.is(duration) then self.secretAspects.Cooldown = true end
    self.cooldown = { Secret.reveal(expiration) - Secret.reveal(duration), Secret.reveal(duration) }
end

---------------------------------------------------------------------------
-- The game's aura container for addons (WoW Forever, Blizzard_AuraContainer)
---------------------------------------------------------------------------
-- CreateFrame("AuraContainer", nil, parent, "CustomAuraContainerTemplate")
-- (roadmap 2.14; built from the forever source, build 16001,
-- Blizzard_AuraContainer: CustomAuraContainer.lua, AuraContainer.lua,
-- AuraContainerFlowLayout.lua, AuraContainerFrameProviders.lua,
-- CustomAuraButton.lua, AuraButton.lua). Its methods are the game's secure
-- code (CustomAuraContainerInboundMixin, secure delegates): every call is
-- recorded in c.acCalls as "Method" (with " (combat)" in combat), and
-- the container never asks for anything protected.
--   AddAuraGroup(key, filter, options)  the filter checked as
--       AuraUtil.IsValidFilterString does (an unknown part errors), a key
--       used twice errors; makes the group's first 10 buttons at once
--       (FrameCreationBatchSize), each a CustomAuraButtonTemplate
--       AuraButton parented to the container, running options.initializeFrame
--       through securecallfunction, then closing it to addon code while
--       auras are secret (DenyTaintedAccessWhenAurasAreSecret: with
--       T.world.aurasSecret any method called on it from addon code
--       errors). c.groups[key] = { filter, max, enabled, layout,
--       candidateFilters, sortMethod, sortDirection, buttons }.
--   Set*/GetAuraGroupFrame(Count), AddAuraSlot, SetUnit/GetUnit,
--   UpdateAllAuras (c.rebuilds counts them), SetEnabled/IsEnabled, the
--   flow layout setters (c.flow), SetAuraProcessingPolicy (c.policy).
-- AddAuraGroup's options are checked as ValidateAddAuraGroupOptions does
-- (layout field types, a valid sort method and direction, candidate
-- filter types).
-- Buttons: SetIcon, SetDurationCooldown, SetApplicationCount,
-- SetDurationText / ClearDurationText, AddDispelTypeTexture,
-- SetDispelTypeText, SetHideTooltipInCombat, SetTooltipAnchorPoint. Each
-- object handed over must be the button's descendant of the right type,
-- else it errors as AuraContainerUtil.ValidateInboundScriptObject does.
-- A handed-over region gets the secret aspects the game gives it
-- (CustomAuraButton.lua): addon code setting one of them (SetText for
-- Text, SetTextColor or SetVertexColor for VertexColor, SetAlpha for
-- Alpha, Show, Hide or SetShown for Shown, SetTexCoord for TexCoords)
-- errors, and while auras are secret any call on it from addon code
-- errors once its button is closed (after initializeFrame), as on the
-- button. ClearDurationText only lets go of the
-- binding: the last text stays (CustomAuraButton.lua:215-218).
-- T.auraTick(c) plays the container's update: every handed-over time
-- text gets "9 s" and every count "2", as the secure code writes them.
-- T.world.auraButtons lists every button made.
local AURA_FILTERS = {
    HELPFUL = true, HARMFUL = true, PLAYER = true, RAID = true, CANCELABLE = true, INCLUDE_NAME_PLATE_ONLY = true,
    MAW = true, EXTERNAL_DEFENSIVE = true, CROWD_CONTROL = true, RAID_IN_COMBAT = true,
    RAID_PLAYER_DISPELLABLE = true, BIG_DEFENSIVE = true, IMPORTANT = true, DISPELLABLE = true,
}
function T.validAuraFilter(s)
    if type(s) ~= "string" then return false end
    for part in s:gmatch("[^| ]+") do
        local name = part:gsub("^!", "")
        if name == "" or not AURA_FILTERS[name] then return false end
    end
    return true
end

local function descendant(obj, owner)
    local p = type(obj) == "table" and rawget(obj, "parent")
    while p do
        if p == owner then return true end
        p = rawget(p, "parent")
    end
    return false
end
local ASPECT_OF = {
    SetText = "Text", SetFormattedText = "Text", SetTextColor = "VertexColor", SetVertexColor = "VertexColor",
    SetAlpha = "Alpha", Show = "Shown", Hide = "Shown", SetShown = "Shown", SetTexCoord = "TexCoords",
}
local handedMT = {
    __index = function(self, k)
        if type(k) ~= "string" or not k:find("^%u") then return nil end
        local fn = frameMT.__index(self, k)
        if fn and not T.isSecure() then
            local aspect = ASPECT_OF[k]
            local owner = rawget(self, "acOwner")
            local closed = T.world.aurasSecret and owner and rawget(owner, "acRestricted")
            if closed or (aspect and rawget(self, "acAspects")[aspect]) then
                return function()
                    T.world.auraButtonRefusals = (T.world.auraButtonRefusals or 0) + 1
                    error("access to this object is denied (" .. k .. ": secret aspect or auras secret)", 2)
                end
            end
        end
        return fn
    end,
    __newindex = frameMT.__newindex,
}
local function inbound(btn, obj, kind, aspects)
    if type(obj) ~= "table" or not descendant(obj, btn) then
        error("bad object in function call (must be the owner or a direct or indirect descendant of owner)", 3)
    end
    if rawget(obj, "kind") ~= kind then
        error(("bad object in function call (expected object type '%s', got '%s')"):format(kind, tostring(rawget(obj, "kind"))), 3)
    end
    T.cstate(obj, "handedOver", true)
    T.cstate(obj, "acOwner", btn)
    local own = rawget(obj, "acAspects") or {}
    for _, a in ipairs(aspects or {}) do own[a] = true end
    T.cstate(obj, "acAspects", own)
    setmetatable(obj, handedMT)
end

local AuraButton = {}
function AuraButton:SetIcon(tex) inbound(self, tex, "Texture") self.acIcon = tex end
function AuraButton:SetDurationCooldown(cd) inbound(self, cd, "Cooldown", { "Cooldown", "Shown" }) self.acCooldown = cd end
function AuraButton:SetApplicationCount(fs, opts) inbound(self, fs, "FontString", { "Text", "Shown" }) self.acCount, self.acCountOptions = fs, opts end
function AuraButton:SetDurationText(fs, opts)
    inbound(self, fs, "FontString", { "Text", "Alpha", "VertexColor" })
    if opts ~= nil and type(opts) ~= "table" then error("options must be a table or nil", 2) end
    if opts and opts.textColor then
        assert(type(opts.textColor.curve) == "table" and type(opts.textColor.property) == "number", "textColor: curve and property")
    end
    self.acTime, self.acTimeOptions = fs, opts
end
function AuraButton:ClearDurationText() self.acTime = nil end -- the text stays
function AuraButton:AddDispelTypeTexture(tex, opts)
    inbound(self, tex, "Texture", { "Alpha", "VertexColor", "TexCoords", "Shown" })
    if opts ~= nil and type(opts) ~= "table" then error("options must be a table or nil", 2) end
    local list = rawget(self, "acDispel") or {}
    list[#list + 1] = { texture = tex, options = opts }
    self.acDispel = list
end
function AuraButton:SetDispelTypeText(fs, opts) inbound(self, fs, "FontString", { "Text", "Shown" }) self.acLetter, self.acLetterOptions = fs, opts end
function AuraButton:SetHideTooltipInCombat(on) self.acHideTooltipInCombat = on == true end
function AuraButton:SetTooltipAnchorPoint(point, x, y) self.acTooltipAnchor = { point, x, y } end
function AuraButton:SetMouseClickEnabled(on) self.mouseClicks = on and true or false end
function AuraButton:SetMouseMotionEnabled(on) self.mouseMotion = on and true or false end
T.widgetMethods(AuraButton)

local auraButtonMT = {
    __index = function(self, k)
        if type(k) ~= "string" or not k:find("^%u") then return nil end
        local fn = AuraButton[k] or frameMT.__index(self, k)
        if fn and rawget(self, "acRestricted") and T.world.aurasSecret and not T.isSecure() then
            return function()
                T.world.auraButtonRefusals = (T.world.auraButtonRefusals or 0) + 1
                error("access to this object is denied while auras are secret (" .. k .. ")", 2)
            end
        end
        return fn
    end,
    __newindex = frameMT.__newindex,
}

local function newAuraButton(container, init, refuse)
    local b = newObject("Button", nil, container)
    setmetatable(b, auraButtonMT)
    -- T.world.auraSlotRefuses = { EnableMouse = true, ... }: those methods
    -- error on slot buttons, as a client refusing them would.
    for name in pairs(refuse or {}) do
        T.cstate(b, name, function() error(name .. " refused on this aura button", 2) end)
    end
    T.cstate(b, "template", "CustomAuraButtonTemplate")
    T.cstate(b, "auraButton", true)
    T.cstate(b, "shown", false)
    T.cstate(b, "mouse", true)
    if init then _G.securecallfunction(init, b) end
    T.cstate(b, "acRestricted", true)
    local list = T.world.auraButtons
    list[#list + 1] = b
    return b
end

local AuraContainer = {}
local function note(c, what)
    local calls = rawget(c, "acCalls")
    calls[#calls + 1] = what .. ((T.world.combat and " (combat)") or "")
end
local function group(c, key)
    local g = rawget(c, "groups")[key]
    if not g then error(("aura group '%s' was not found with this key."):format(tostring(key)), 3) end
    return g
end
function AuraContainer:SetUnit(unit)
    note(self, "SetUnit")
    assert(type(unit) == "string")
    if self.unitToken ~= unit then
        self.unitToken = unit
        self.rebuilds = self.rebuilds + 1
    end
end
function AuraContainer:GetUnit() return self.unitToken end
function AuraContainer:UpdateAllAuras() note(self, "UpdateAllAuras") self.rebuilds = self.rebuilds + 1 end
function AuraContainer:SetEnabled(on) note(self, "SetEnabled") self.acEnabled = on end
function AuraContainer:IsEnabled() return self.acEnabled == true end
function AuraContainer:SetEditModePreviewEnabled(on) self.editModePreview = on == true end
local function validEnum(t, v)
    for _, x in pairs(t or {}) do if x == v then return true end end
    return false
end
local LAYOUT_NUMBERS = { "elementSpacing", "lineSpacing", "groupSpacing", "groupLineSpacing", "layoutIndex" }
local CANDIDATE_BOOLEANS = { "isFromPlayerOrPlayerPet", "isRoleAura", "isPriorityAura", "isStealable", "nameplateShowAll",
    "nameplateShowPersonal", "canApplyAura", "isBossAura", "isBossOrRoleAura" }
local function validCandidateFilters(f)
    assert(f == nil or type(f) == "table", "candidateFilters must be a table or nil.")
    for _, k in ipairs(CANDIDATE_BOOLEANS) do
        if f and f[k] ~= nil then assert(type(f[k]) == "boolean", k .. " must be a boolean or nil.") end
    end
    if f and f.processedAuraType ~= nil then
        -- AuraUtil.AuraUpdateChangedType (EnumUtil.MakeEnum: None 1, Debuff 2,
        -- Buff 3, Dispel 4); None is refused.
        assert(f.processedAuraType == 2 or f.processedAuraType == 3 or f.processedAuraType == 4, "processedAuraType must be a Buff, Debuff, or Dispel.")
    end
end
-- ValidateAddAuraGroupOptions (CustomAuraContainer.lua): defaults merged
-- first, so a missing sort is Default / Normal.
local function validGroupOptions(o)
    assert(validEnum(_G.AuraContainerSortMethod, o.sortMethod == nil and 0 or o.sortMethod), "sortMethod must be a valid AuraContainerSortMethod.")
    assert(validEnum(_G.AuraContainerSortDirection, o.sortDirection == nil and 0 or o.sortDirection), "sortDirection must be a valid AuraContainerSortDirection.")
    validCandidateFilters(o.candidateFilters)
    local l = o.layout
    assert(l == nil or type(l) == "table", "layout must be a table or nil.")
    if l then
        for _, k in ipairs(LAYOUT_NUMBERS) do
            if l[k] ~= nil then assert(type(l[k]) == "number", k .. " must be a number.") end
        end
        if l.forceNewLine ~= nil then assert(type(l.forceNewLine) == "boolean", "forceNewLine must be a boolean.") end
        for _, k in ipairs({ "elementWidth", "elementHeight" }) do
            if l[k] ~= nil then assert(type(l[k]) == "number" and l[k] >= 0, k .. " must be a non-negative number.") end
        end
    end
end
T.validAuraGroupOptions = validGroupOptions

function AuraContainer:AddAuraGroup(key, filter, options)
    note(self, "AddAuraGroup")
    assert(type(key) == "string" and key ~= "", "groupKey must be a non-empty string.")
    assert(T.validAuraFilter(filter), "invalid filter string: " .. tostring(filter))
    assert(not self.groups[key], ("aura group '%s' already exists with this key."):format(key))
    options = options or {}
    validGroupOptions(options)
    local max = options.maxFrameCount or math.huge
    assert(max == math.huge or (type(max) == "number" and max >= 0 and max == math.floor(max)), "maxFrameCount must be a non-negative integer or infinity.")
    if options.initializeFrame ~= nil then assert(type(options.initializeFrame) == "function") end
    local g = { filter = filter, max = max, enabled = true, layout = options.layout, candidateFilters = options.candidateFilters,
        sortMethod = options.sortMethod, sortDirection = options.sortDirection, buttons = {} }
    self.groups[key] = g
    for _ = 1, 10 do g.buttons[#g.buttons + 1] = newAuraButton(self, options.initializeFrame) end
    self.rebuilds = self.rebuilds + 1
end
function AuraContainer:HasAuraGroup(key) return self.groups[key] ~= nil end
function AuraContainer:GetAuraGroupFrame(key, i) local g = self.groups[key] return g and g.buttons[i] end
function AuraContainer:GetAuraGroupFrameCount(key) local g = self.groups[key] return g and #g.buttons or 0 end
function AuraContainer:IsAuraGroupEnabled(key) return group(self, key).enabled end
function AuraContainer:SetAuraGroupEnabled(key, on)
    note(self, "SetAuraGroupEnabled")
    assert(type(on) == "boolean", "enabled must be a boolean.")
    group(self, key).enabled = on
end
function AuraContainer:SetAuraGroupFilterString(key, filter)
    note(self, "SetAuraGroupFilterString")
    local g = group(self, key)
    assert(T.validAuraFilter(filter), "invalid filter string: " .. tostring(filter))
    g.filter = filter
end
function AuraContainer:SetAuraGroupMaxFrameCount(key, n)
    note(self, "SetAuraGroupMaxFrameCount")
    assert(type(n) == "number" and n >= 0, "maxFrameCount must be a non-negative integer or infinity.")
    group(self, key).max = n
end
function AuraContainer:SetAuraGroupCandidateFilters(key, f)
    note(self, "SetAuraGroupCandidateFilters")
    validCandidateFilters(f)
    group(self, key).candidateFilters = f
end
function AuraContainer:SetAuraGroupSortMethod(key, m, d)
    note(self, "SetAuraGroupSortMethod")
    assert(validEnum(_G.AuraContainerSortMethod, m), "sortMethod must be a valid AuraContainerSortMethod.")
    assert(validEnum(_G.AuraContainerSortDirection, d), "sortDirection must be a valid AuraContainerSortDirection.")
    local g = group(self, key)
    g.sortMethod, g.sortDirection = m, d
end
function AuraContainer:SetAuraGroupLayout(key, layout)
    note(self, "SetAuraGroupLayout")
    validGroupOptions({ layout = layout })
    group(self, key).layout = layout
end
function AuraContainer:AddAuraSlot(key, filter, options)
    note(self, "AddAuraSlot")
    assert(T.validAuraFilter(filter), "invalid filter string: " .. tostring(filter))
    assert(not self.slots[key], "aura slot already exists")
    local b = newAuraButton(self, options and options.initializeFrame, T.world.auraSlotRefuses)
    self.slots[key] = { filter = filter, button = b, enabled = true }
    return b
end
function AuraContainer:GetAuraSlotFrame(key) local s = self.slots[key] return s and s.button end
function AuraContainer:SetAuraSlotEnabled(key, on)
    note(self, "SetAuraSlotEnabled")
    assert(type(on) == "boolean", "enabled must be a boolean.")
    assert(self.slots[key], "aura slot was not found with this key.")
    self.slots[key].enabled = on
end
function AuraContainer:SetAuraSlotFilterString(key, filter)
    note(self, "SetAuraSlotFilterString")
    assert(self.slots[key], "aura slot was not found with this key.")
    assert(T.validAuraFilter(filter), "invalid filter string: " .. tostring(filter))
    self.slots[key].filter = filter
end
function AuraContainer:SetAuraProcessingPolicy(policy, opts) note(self, "SetAuraProcessingPolicy") self.policy = { policy, opts } end
function AuraContainer:SetFlowLayoutAxis(a) note(self, "SetFlowLayoutAxis") self.flow.axis = a end
function AuraContainer:SetFlowLayoutAnchorPoint(p)
    note(self, "SetFlowLayoutAnchorPoint")
    assert(type(p) == "string", "anchorPoint must be a string.")
    self.flow.anchorPoint = p
end
function AuraContainer:SetFlowLayoutGrowthDirection(h, v)
    note(self, "SetFlowLayoutGrowthDirection")
    assert((h == 1 or h == -1) and (v == 1 or v == -1), "direction must be valid.")
    self.flow.h, self.flow.v = h, v
end
function AuraContainer:SetFlowLayoutPadding(l, r, t, b) note(self, "SetFlowLayoutPadding") self.flow.padding = { l, r, t, b } end
function AuraContainer:SetFlowLayoutMaximumLineSize(n)
    note(self, "SetFlowLayoutMaximumLineSize")
    assert(n == nil or type(n) == "number", "maximumLineSize must be a number or nil.")
    self.flow.lineSize = n or math.huge
end
T.widgetMethods(AuraContainer)

-- Called by CreateFrame for kind "AuraContainer".
local function newAuraContainer(name, parent, template)
    local c = newObject("AuraContainer", name, parent)
    T.cstate(c, "template", template)
    T.cstate(c, "unitToken", "none")
    T.cstate(c, "acEnabled", true)
    T.cstate(c, "acCalls", {})
    T.cstate(c, "groups", {})
    T.cstate(c, "slots", {})
    T.cstate(c, "flow", { anchorPoint = "TOPLEFT", h = 1, v = -1, lineSize = math.huge })
    T.cstate(c, "rebuilds", 0)
    T.cstate(c, "editModePreview", true)
    if template and tostring(template):find("CustomAuraContainerTemplate", 1, true) then
        for k, fn in pairs(AuraContainer) do rawset(c, k, fn) end
        local own = T.mockWrote[c]
        for k in pairs(AuraContainer) do own[k] = true end
    end
    local list = T.world.auraContainers
    list[#list + 1] = c
    return c
end
T.newAuraContainer = newAuraContainer

-- The container's own update, as its secure code writes the texts.
function T.auraTick(c)
    T.secure(function()
        for _, g in pairs(c.groups) do
            for _, b in ipairs(g.buttons) do
                if b.acTime then b.acTime:SetText("9 s") end
                if b.acCount then b.acCount:SetText("2") end
            end
        end
    end)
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
    -- A suite with T.auditHeld on checks every frame its world hid before
    -- the world goes (tests/lib/parents.lua).
    if T.auditHeld and T.world and T.world.hiders and T.checkHeldParents then T.checkHeldParents("before reset") end
    if not baseGlobals then
        baseGlobals = {}
        for k in pairs(_G) do baseGlobals[k] = true end
    else
        for k in pairs(_G) do
            if not baseGlobals[k] then _G[k] = nil end
        end
    end
    allFrames = {}
    T.onVisibility = nil
    T.frames = allFrames
    local W = {
        combat = false, now = 1000, timers = {}, printed = {}, refusedFonts = {}, fontWidths = {}, cvars = {}, loaded = {}, enabled = {},
        addons = {},          -- [name] = { title=, loadOnDemand=, deps={} , enabled=true }
        player = { name = "Tester", realm = "Realm", class = "PRIEST", level = 60, spec = 3, role = "DAMAGER" },
        aurasSecret = false,  -- C_Secrets.ShouldAurasBeSecret
        castsSecret = false,
        identitySecret = false,
        units = {},           -- [unit] = { health=, maxHealth=, power=, maxPower=, exists=, name=, class= }
                              -- heal prediction: heals= (all incoming), myHeals= (yours),
                              -- absorbs=, healAbsorbs= (nil: none)
        auras = {},           -- [unit] = { {auraInstanceID=, spellId=, name=, icon=, duration=, expirationTime=, isHelpful=, dispelName=, sourceUnit=} }
        sv = {},              -- saved variables to restore on load
        layoutName = "Modern",
        editModeLayouts = { "Modern" },
        editModeSystems = {}, -- game frames ShowSystemSelections runs OnEditModeEnter on (T.enterEditMode)
        editModeSetup = {},   -- EditModeFrameSetup's steps, in order (T.enterEditMode)
        hiders = {},          -- every Fathom.HideGame hider made (T.checkHeldParents)
        loggedIn = false,
        forever = false,      -- WoW Forever's name API (T.installForever)
        secureCalls = {},     -- calls to protected functions while in combat
        auraContainers = {},  -- every AuraContainer made (newAuraContainer)
        auraButtons = {},     -- every button they made
        -- C_XMLUtil.GetTemplateInfo answers for these (WoW Forever ships
        -- the aura container for addons); a test may take one out.
        templates = { CustomAuraContainerTemplate = { type = "AuraContainer" }, CustomAuraButtonTemplate = { type = "AuraButton" } },
    }
    T.world = W

    -- The API docs type issecretvalue's argument Nilable = false: what the
    -- client does with nil is for the probe to say. W.strictIsSecret makes
    -- the mock raise on nil, and counts those calls in W.isSecretNilCalls.
    W.isSecretNilCalls = 0
    _G.issecretvalue = function(...)
        if select("#", ...) == 0 or rawequal((...), nil) then
            W.isSecretNilCalls = W.isSecretNilCalls + 1
            if W.strictIsSecret then error("issecretvalue: bad argument #1 (value expected, got nil)", 2) end
        end
        return Secret.is((...))
    end
    _G.type = Secret.type -- type(secret) is the hidden value's type, as in the client
    _G.C_Secrets = {
        ShouldAurasBeSecret = function() return W.aurasSecret end,
        ShouldUnitAuraIndexBeSecret = function() return W.aurasSecret end,
        GetPowerTypeSecrecy = function() return W.powerSecret and 2 or 0 end,
    }
    _G.InCombatLockdown = function() return W.combat end
    _G.GetTime = function() return W.now end
    _G.time = function() return math.floor(W.now) end
    -- The client's date(): the world's clock unless a time is given.
    _G.date = function(fmt, t) return os.date(fmt, t or math.floor(W.now)) end
    _G.IsLoggedIn = function() return W.loggedIn end
    _G.print = function(...)
        local parts = {}
        for i = 1, select("#", ...) do parts[i] = tostring((select(i, ...))) end
        W.printed[#W.printed + 1] = table.concat(parts, " ")
    end
    _G.geterrorhandler = function() return function(err) error(err, 0) end end
    -- Like the client: an error goes to the error handler (the mock's
    -- raises it again; a test may set its own), and the call returns.
    local function passOn(ok, ...)
        if not ok then _G.geterrorhandler()((...)) return end
        return ...
    end
    _G.securecallfunction = function(fn, ...) return passOn(pcall(fn, ...)) end
    -- Like the client, a secure hook runs as addon code even when the
    -- game's own secure code called the hooked function, so its protected
    -- calls in combat are recorded (T.insecure).
    _G.hooksecurefunc = function(tbl, name, fn)
        if type(tbl) == "string" then tbl, name, fn = _G, tbl, name end
        local old = tbl[name] or function() end
        tbl[name] = function(...)
            local r = { old(...) }
            T.insecure(fn, ...)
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
        if W.combat and template and SECURE[template] and secureDepth == 0 then
            W.secureCalls[#W.secureCalls + 1] = "CreateFrame(" .. template .. ")"
        end
        -- A frame made inside a protected one from addon code in combat
        -- (T.implicitProtection suites).
        if W.combat and T.implicitProtection and secureDepth == 0 and type(parent) == "table"
            and protectedAt(parent) then
            W.secureCalls[#W.secureCalls + 1] = "CreateFrame(in " .. tostring(rawget(parent, "name")) .. ")"
        end
        if kind == "AuraContainer" then return newAuraContainer(name, parent, template) end
        local f = newObject(kind, name, parent)
        f.template = template
        -- A plain frame (CreateFrame("Frame") with no template, as
        -- Fathom's hidden frames are) has only the client's widget
        -- methods: none of the game's mixins (Layout, CheckForLayoutChange,
        -- ConfigureAuraContainer). Game code that calls one on its parent
        -- after Fathom moved it under such a frame fails here as in the
        -- client ("attempt to call a nil value"), strict or not.
        if kind == "Frame" and not template and T.plainFrames ~= false then f.plain = true end
        if template then
            for t in tostring(template):gmatch("[^,%s]+") do
                if SECURE[t] then f.protected = true end
                if t == "ContainerFrameItemButtonTemplate" then T.containerItemRegions(f) end
                if t == "SecureGroupHeaderTemplate" then
                    -- Starts hidden, and follows the roster while shown.
                    f.groupHeader, f.shown = true, false
                    f.events.GROUP_ROSTER_UPDATE = true
                    f.events.UNIT_NAME_UPDATE = true
                    f.scripts.OnEvent = function(self)
                        if self:IsVisible() then T.updateHeader(self) end
                    end
                end
            end
        end
        return f
    end
    -- State drivers are set through the game's secure state driver
    -- manager (a protected SetAttribute), so registering or unregistering
    -- one from addon code in combat is refused whatever the frame.
    local function driverCall(f, what)
        if W.combat and secureDepth == 0 then
            W.secureCalls[#W.secureCalls + 1] = what .. "(" .. tostring(rawget(f, "name")) .. ")"
        end
    end
    _G.RegisterStateDriver = function(f, state, value)
        driverCall(f, "RegisterStateDriver")
        f.stateDrivers = f.stateDrivers or {}
        f.stateDrivers[state] = value
    end
    _G.UnregisterStateDriver = function(f, state)
        driverCall(f, "UnregisterStateDriver")
        if f.stateDrivers then f.stateDrivers[state] = nil end
    end
    _G.RegisterUnitWatch = function(f) guarded(f, "RegisterUnitWatch") f.unitWatch = true end
    _G.UnregisterUnitWatch = function(f) guarded(f, "UnregisterUnitWatch") f.unitWatch = nil end
    _G.RegisterAttributeDriver = _G.RegisterStateDriver
    _G.SecureHandlerWrapScript = function() end
    _G.SecureHandlerSetFrameRef = function(f, label, ref)
        guarded(f, "SetFrameRef")
        f.attributes["frameref-" .. label] = ref
    end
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
    -- the same as this one) unless perChar names them.
    -- Like the 12.x and Forever clients (Blizzard_AddOnList/AddonList.lua,
    -- AddOnUtil.lua), a character is given by its GUID (UnitGUID("player"));
    -- the mock's GUIDs are "Player-1-<name>". Anything else (a bare name, as
    -- older clients took) is not a character: the call acts on every
    -- character, as with none, which is what the client did with Fathom's
    -- name-keyed calls in game (2026-11-24).
    local function bare(character)
        if character == nil then return nil end
        local name = tostring(character):match("^Player%-%d+%-(.+)$")
        if not name then return nil end
        return (name:gsub("%-.*$", ""))
    end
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
        character = bare(character)
        if character then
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
            character = bare(character)
            if character then return stateFor(a, character) and 2 or 0 end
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
            -- No character (or a name): enabled for any character counts,
            -- as in the client (AddonList.lua).
            local on
            character = bare(character)
            if character then on = stateFor(a, character) else on = _G.C_AddOns.GetAddOnEnableState(name) > 0 end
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
    -- damage strings), real deflate made of stored blocks (so Share's size
    -- check reads it), "B" + hex for base64.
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
        CompressString = T.storedDeflate,
        DecompressString = T.storedInflate,
        EncodeBase64 = function(s) return "B" .. s:gsub(".", function(c) return ("%02x"):format(c:byte()) end) end,
        DecodeBase64 = function(s)
            if s:sub(1, 1) ~= "B" or not s:sub(2):match("^%x*$") or #s % 2 == 0 then error("bad base64") end
            return (s:sub(2):gsub("%x%x", function(h) return string.char(tonumber(h, 16)) end))
        end,
    }
    _G.Enum = setmetatable({
        AddOnProfilerMetric = { SessionAverageTime = 0, RecentAverageTime = 1, EncounterAverageTime = 2, LastTime = 3, PeakTime = 4 },
        PowerType = { Mana = 0, Rage = 1, Energy = 3, ComboPoints = 4 },
        CompressionMethod = { Deflate = 0, Zlib = 1 },
        SummonStatus = { None = 0, Pending = 1, Accepted = 2, Declined = 3 },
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
    -- a.spell = spellID makes it a spell action; W.holdSpells[spellID] =
    -- true: a press-and-hold (empowered) spell.
    _G.GetActionInfo = function(slot)
        local a = action(slot)
        if not a then return nil end
        if a.spell then return "spell", a.spell end
        return "item", a.item or 0
    end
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
    -- Range and usable (2.7): a.usable (true when not given), a.noMana and
    -- a.inRange (nil: range not checked, no target), each may be a secret.
    -- W.rangeChecks[slot] = what EnableActionRangeCheck was last given.
    _G.IsUsableAction = function(slot)
        local a = action(slot)
        if not a then return false, false end
        local usable = a.usable
        if usable == nil then usable = true end
        return usable, a.noMana or false
    end
    _G.IsActionInRange = function(slot) return action(slot) and action(slot).inRange end
    W.rangeChecks = {}
    _G.C_ActionBar = {
        EnableActionRangeCheck = function(slot, on)
            if Secret.is(slot) or Secret.is(on) then error("EnableActionRangeCheck: secret argument from addon code", 2) end
            W.rangeChecks[slot] = on
        end,
        IsUsableAction = _G.IsUsableAction,
        IsActionInRange = _G.IsActionInRange,
    }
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
    -- Modifier keys held: W.mods = { alt=, ctrl=, shift=, meta= }, each
    -- true (the left key), "left", "right" or nil. As in the client,
    -- IsModifierKeyDown is Shift, Ctrl or Alt (either side), and each key
    -- also has a left and a right function. Also for keybind mode.
    -- Assumed, not confirmed: the API docs don't say whether
    -- IsModifierKeyDown counts Meta; the mock leaves it out, so no suite
    -- should rely on Meta either way.
    W.mods, W.savedBindings = {}, 0
    local function down(key, side)
        local m = W.mods[key]
        if side == "right" then return m == "right" end
        if side == "left" then return m == true or m == "left" end
        return m == true or m == "left" or m == "right"
    end
    for key, name in pairs({ alt = "Alt", ctrl = "Control", shift = "Shift", meta = "Meta" }) do
        _G["Is" .. name .. "KeyDown"] = function() return down(key) end
        _G["IsLeft" .. name .. "KeyDown"] = function() return down(key, "left") end
        _G["IsRight" .. name .. "KeyDown"] = function() return down(key, "right") end
    end
    _G.IsModifierKeyDown = function() return down("shift") or down("ctrl") or down("alt") end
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
    -- Like the client: a CVar holds a string (SetCVar("x", 1) stores "1").
    -- A change fires CVAR_UPDATE (name, value), as the client does for
    -- every CVar set from Lua or the game's settings.
    _G.SetCVar = function(k, v)
        if type(v) == "number" then v = tostring(v) elseif type(v) == "boolean" then v = v and "1" or "0" end
        local was = W.cvars[k]
        W.cvars[k] = v
        if was ~= v and T.fire then T.fire("CVAR_UPDATE", k, v) end
    end
    -- The same CVars through C_CVar (12.x).
    _G.C_CVar = { GetCVar = _G.GetCVar, GetCVarBool = _G.GetCVarBool, SetCVar = _G.SetCVar }
    _G.ReloadUI = function() W.reloaded = true end
    _G.PlaySound = function() end
    _G.SOUNDKIT = setmetatable({}, { __index = function() return 0 end })
    _G.GetLocale = function() return "enUS" end
    -- CreateFontFamily(name, members) (Font system, every client): a named
    -- Font object whose roman member is what GetFont reports; the members
    -- are kept in .members for assertions. GetFonts (Mainline) lists the
    -- names in W.fontNames.
    _G.CreateFontFamily = function(name, members)
        assert(type(name) == "string" and type(members) == "table", "CreateFontFamily(name, members)")
        local f = newObject("Font", name)
        f.alphabets = {}
        for _, m in ipairs(members) do
            assert(m.alphabet and m.file and m.height and m.flags, "a member needs alphabet, file, height and flags")
            if m.alphabet == "roman" then f.font = { m.file, m.height, m.flags } end
            local member = newObject("Font")
            member.font = { m.file, m.height, m.flags }
            f.alphabets[m.alphabet] = member
        end
        f.members = members
        _G[name] = f
        return f
    end
    _G.GetFonts = nil
    -- W.forever (T.installForever) is the WoW Forever client: read at call time.
    _G.GetBuildInfo = function()
        if W.forever then return "1.60.1", "71309", "Dec  4 2026", 16001 end
        return "12.0.5", "1", "Nov 2026", 120105
    end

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
        -- Forever: value 2 is the surname (nil without one), not a realm.
        if W.forever then
            return Secret.maybe(secret, d.name), d.surname ~= nil and Secret.maybe(secret, d.surname) or nil
        end
        return Secret.maybe(secret, d.name), Secret.maybe(secret, d.realm)
    end
    _G.UnitGUID = function(u)
        local d = unit(u) or (u == "player" and W.player)
        if not d then return nil end
        -- d.guid, or one made from the name.
        if W.forever then
            return Secret.maybe(W.identitySecret and u ~= "player",
                d.guid or ("Player-" .. (d.serverID or 4001) .. "-" .. tostring(d.name)))
        end
        return Secret.maybe(W.identitySecret and u ~= "player", d.guid or ("Player-1-" .. tostring(d.name)))
    end
    _G.UnitFullName = function(u)
        local n, r = _G.UnitName(u)
        if W.forever then return n, r end
        return n, r or W.player.realm
    end
    _G.UnitClass = function(u)
        local d = unit(u) or (u == "player" and W.player)
        if not d then return nil end
        local secret = W.identitySecret and u ~= "player"
        return Secret.maybe(secret, d.className or d.class), Secret.maybe(secret, d.class), 1
    end
    -- d.race, d.guild and d.guildRank (players); d.creatureType and
    -- d.classification ("elite", "rare", ...) for creatures. Secret with
    -- the rest of a unit's identity.
    _G.UnitRace = function(u)
        local d = unit(u) or (u == "player" and W.player)
        if not d or not d.race then return nil end
        return Secret.maybe(W.identitySecret and u ~= "player", d.race), d.race
    end
    _G.GetGuildInfo = function(u)
        local d = unit(u) or (u == "player" and W.player)
        if not d or not d.guild then return nil end
        local secret = W.identitySecret and u ~= "player"
        return Secret.maybe(secret, d.guild), Secret.maybe(secret, d.guildRank or "Member"), 1
    end
    _G.UnitCreatureType = function(u) local d = unit(u) return d and d.creatureType end
    _G.UnitClassification = function(u) local d = unit(u) return d and d.classification or "normal" end
    _G.UnitLevel = function(u) local d = unit(u) or (u == "player" and W.player) return d and d.level or 0 end
    -- Always secret, as in the client; W.healthReadable models a client
    -- without secret health (the heal prediction fallback's maths).
    _G.UnitHealth = function(u) local d = unit(u) return Secret.maybe(not W.healthReadable, d and d.health or 0) end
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
    _G.UnitPower = function(u, pt)
        local d = unit(u) or (u == "player" and W.player)
        return Secret.maybe(W.powerSecret, d and d.power or 0)
    end
    _G.UnitPowerMax = function(u, pt)
        local d = unit(u) or (u == "player" and W.player)
        return Secret.maybe(W.powerSecret, d and d.maxPower or 0)
    end
    _G.UnitPowerType = function(u) local d = unit(u) return d and d.powerType or 0, "MANA" end
    -- Always two secrets, as measured on Forever: in range (d.inRange,
    -- default true) and checked (d.rangeChecked, default true; the game
    -- answers false, false for you).
    _G.UnitInRange = function(u)
        local d = unit(u)
        if u == "player" then return Secret.new(false), Secret.new(false) end
        return Secret.new(not d or d.inRange ~= false), Secret.new(not d or d.rangeChecked ~= false)
    end
    -- Ready checks (W.units[u].ready: "ready", "notready", "waiting"; nil
    -- with no check).
    _G.GetReadyCheckStatus = function(u) local d = unit(u) return d and d.ready or nil end
    _G.GetReadyCheckTimeLeft = function() return W.readyCheckLeft or 0 end
    -- A resurrection on its way (W.units[u].resurrect).
    _G.UnitHasIncomingResurrection = function(u) local d = unit(u) return d and d.resurrect == true or false end
    -- Summons (W.units[u].summon: 1 pending, 2 accepted, 3 declined).
    _G.C_IncomingSummon = {
        HasIncomingSummon = function(u) local d = unit(u) return d ~= nil and (d.summon or 0) > 0 end,
        IncomingSummonStatus = function(u) local d = unit(u) return d and d.summon or 0 end,
    }
    -- Another phase (W.units[u].phase, an Enum.PhaseReason number), secret
    -- when identity is; distance (W.units[u].distance squared, default 100).
    _G.UnitPhaseReason = function(u)
        local d = unit(u)
        return Secret.maybe(W.identitySecret, d and d.phase or nil)
    end
    _G.UnitDistanceSquared = function(u)
        local d = unit(u)
        if not d then return 0, false end
        return d.distance or 100, true
    end
    _G.UnitIsDeadOrGhost = function(u) local d = unit(u) or (u == "player" and W.player) return d and (d.dead or d.ghost) or false end
    _G.UnitOnTaxi = function(u) return u == "player" and W.player.taxi == true end
    _G.UnitIsConnected = function(u) local d = unit(u) return not (d and d.offline) end
    -- d.is names another unit this one also is (a "mouseovertarget" that
    -- is the "player").
    _G.UnitIsUnit = function(a, b)
        local da, db = unit(a), unit(b)
        local same = a == b or (da ~= nil and da.is == b) or (db ~= nil and db.is == a)
        return Secret.maybe(W.identitySecret and a ~= b, same)
    end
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
    -- UnitRangedDamage(unit): speed, minDamage, maxDamage, minOffHand,
    -- maxOffHand, percent, as the probe saw them. Only the player, and only
    -- with W.player.rangedSpeed set (nil returns nothing). Every value is
    -- secret in combat, unless W.rangedReadableInCombat.
    _G.UnitRangedDamage = function(u)
        if u ~= "player" or not W.player.rangedSpeed then return nil end
        local secret = W.combat and not W.rangedReadableInCombat
        local m = function(v) return Secret.maybe(secret, v) end
        return m(W.player.rangedSpeed), m(16.18), m(19.18), m(0), m(0), m(1)
    end
    -- Cast duration objects (12.x): only methods, no fields. Built from
    -- secret times the object is still a plain object that says so
    -- (HasSecretValues); W.castDurationSecret hands it out as a secret
    -- itself, which SetTimerDuration then refuses. UnitCastingDuration is
    -- documented SecretReturns = true, but in game its object is plain, in
    -- combat too (probe, 2026-11-25), as here.
    local function castDuration(c, extraMs)
        if not c then return nil end
        local secret = W.castsSecret
        local startMs, endMs = c.startMs, c.endMs + (extraMs or 0)
        local d = setmetatable({}, { __index = {
            HasSecretValues = function() return secret end,
            GetStartTime = function() return Secret.maybe(secret, startMs / 1000) end,
            GetEndTime = function() return Secret.maybe(secret, endMs / 1000) end,
            GetTotalDuration = function() return Secret.maybe(secret, (endMs - startMs) / 1000) end,
            GetRemainingDuration = function() return Secret.maybe(secret, endMs / 1000 - W.now) end,
        }, __newindex = function() error("duration objects are read-only", 2) end })
        return Secret.maybe(W.castDurationSecret, d)
    end
    _G.UnitCastingDuration = function(u)
        local d = unit(u)
        return castDuration(d and d.cast)
    end
    _G.UnitChannelDuration = function(u)
        local d = unit(u)
        return castDuration(d and d.channel)
    end
    _G.UnitEmpoweredChannelDuration = function(u, includeHold)
        local d = unit(u)
        local c = d and d.channel
        local hold = (includeHold ~= false and _G.GetUnitEmpowerHoldAtMaxTime) and _G.GetUnitEmpowerHoldAtMaxTime(u) or 0
        return castDuration(c, hold)
    end
    _G.Enum.StatusBarTimerDirection = { ElapsedTime = 0, RemainingTime = 1 }
    -- The aura container's enums and globals (Blizzard_AuraContainer:
    -- AuraContainerShared.lua, AuraContainerSharedDocumentation.lua;
    -- Blizzard_SharedXMLBase/AnchorUtil.lua).
    _G.Enum.CustomAuraButtonDispelTypeTextureStyle = { Border = 0, BorderWithIcon = 1, Icon = 2, PreserveAsset = 3, CustomAsset = 4 }
    _G.Enum.CustomAuraButtonDispelTypeStealableFilter = { Stealable = 0, NotStealable = 1 }
    _G.Enum.DurationTextBindingProperty = { RemainingDuration = 0, RemainingPercent = 1, ElapsedDuration = 2, ElapsedPercent = 3,
        TotalDuration = 4, StartTime = 5, EndTime = 6 }
    _G.AuraContainerSortMethod = { Default = 0, BigDefensive = 1, UnitFrameDebuff = 2, ImportantOnly = 3, Expiration = 4,
        ExpirationOnly = 5, Name = 6, NameOnly = 7, AuraInstanceIDOnly = 8 }
    _G.AuraContainerSortDirection = { Normal = 0, Reverse = 1 }
    _G.CustomAuraContainerAuraProcessingPolicy = { None = 0, ProcessAura = 1 }
    -- Blizzard_FrameXMLUtil/AuraUtil.lua: what ProcessAura classes an aura as.
    _G.AuraUtil = { AuraUpdateChangedType = { None = 1, Debuff = 2, Buff = 3, Dispel = 4 } }
    _G.AnchorUtil = { FlowLayoutAxis = { Horizontal = 0, Vertical = 1 }, FlowDirection = { Left = -1, Right = 1, Up = 1, Down = -1 } }
    _G.C_XMLUtil = {
        GetTemplateInfo = function(name)
            local info = W.templates[name]
            if info then return { type = info.type, width = 0, height = 0, keyValues = {}, inherits = "" } end
        end,
    }
    _G.Enum.StatusBarInterpolation = { Immediate = 0, ExponentialEaseOut = 1 }
    _G.IsInInstance = function() return W.instance ~= nil, W.instance or "none" end
    -- Groups: W.groupSize counts everyone, the player too (0 when solo);
    -- W.raid for a raid. Party members are W.units.party1 .. party4.
    -- W.inGroup (when set) wins over W.groupSize, so a test can model a
    -- player alone with a group size of 1.
    _G.IsInGroup = function()
        if W.inGroup ~= nil then return W.inGroup end
        return (W.groupSize or 0) > 0
    end
    -- You lead with W.leader; another unit with W.units[u].leader (secret
    -- when identity is).
    _G.UnitIsGroupLeader = function(u)
        if u == nil or u == "player" then return W.leader == true end
        local d = unit(u)
        return Secret.maybe(W.identitySecret, d and d.leader == true or false)
    end
    -- A raid assistant: W.units[u].assist, secret when identity is; you
    -- with W.assistant.
    _G.UnitIsGroupAssistant = function(u)
        if (u == nil or u == "player") and W.assistant ~= nil then return W.assistant == true end
        local d = unit(u or "player")
        return Secret.maybe(W.identitySecret and u ~= "player", d and d.assist == true or false)
    end
    -- A role check: counted in W.rolePolls.
    _G.InitiateRolePoll = function()
        W.rolePolls = (W.rolePolls or 0) + 1
        return true
    end
    _G.IsInRaid = function() return W.raid == true end
    _G.GetNumGroupMembers = function() return W.groupSize or 0 end
    _G.GetNumSubgroupMembers = function() return math.max(0, (W.groupSize or 0) - 1) end
    _G.UnitInParty = function(u)
        if u == "player" then return (W.groupSize or 0) > 0 end
        return u:find("^party%d") ~= nil and _G.UnitExists(u)
    end
    _G.UnitInRaid = function(u) return W.raid == true and _G.UnitExists(u) and 1 or nil end
    _G.UnitIsGhost = function(u) local d = unit(u) return d and d.ghost or false end
    _G.UnitIsDead = function(u) local d = unit(u) return d and d.dead and not d.ghost or false end
    -- Raid target markers: W.units[u].marker (1 to 8), secret when
    -- identity is.
    _G.GetRaidTargetIndex = function(u)
        local d = unit(u)
        if not d or not d.marker then return nil end
        return Secret.maybe(W.identitySecret and u ~= "player", d.marker)
    end
    _G.UnitThreatSituation = function(u, t) return Secret.maybe(W.combat, 0) end

    -- Heal prediction (roadmap 3.3). The plain getters return secrets in
    -- combat or with W.predictionSecret (the client marks them
    -- SecretReturns); UnitGetIncomingHeals is nil when nothing is coming,
    -- as the client's may be. W.units[u].heals, .myHeals, .absorbs,
    -- .healAbsorbs hold the amounts. Every call is counted in
    -- W.predictionCalls. A test removes CreateUnitHealPredictionCalculator
    -- (before loading Fathom) to model an older client.
    W.predictionCalls = 0
    local function predictionSecret() return W.combat or W.predictionSecret or false end
    local function noSecretArgs(name, ...)
        for i = 1, select("#", ...) do
            if Secret.is((select(i, ...))) then error(name .. ": secret arguments are not allowed from addon code", 3) end
        end
    end
    _G.UnitGetIncomingHeals = function(u, healer)
        noSecretArgs("UnitGetIncomingHeals", u, healer)
        W.predictionCalls = W.predictionCalls + 1
        local d = unit(u)
        if not d then return nil end
        local v = d.heals
        if healer ~= nil then v = d.myHeals end
        if v == nil then return nil end
        return Secret.maybe(predictionSecret(), v)
    end
    _G.UnitGetTotalAbsorbs = function(u)
        noSecretArgs("UnitGetTotalAbsorbs", u)
        W.predictionCalls = W.predictionCalls + 1
        local d = unit(u)
        return Secret.maybe(predictionSecret(), d and d.absorbs or 0)
    end
    _G.UnitGetTotalHealAbsorbs = function(u)
        noSecretArgs("UnitGetTotalHealAbsorbs", u)
        W.predictionCalls = W.predictionCalls + 1
        local d = unit(u)
        return Secret.maybe(predictionSecret(), d and d.healAbsorbs or 0)
    end
    -- The calculator, as UnitHealPredictionCalculatorAPI in the 12.1.5 API
    -- docs: CreateUnitHealPredictionCalculator(), filled by
    -- UnitGetDetailedHealPrediction(unit, healerUnit, calculator), then read:
    -- GetIncomingHeals() -> amount, amountFromHealer, amountFromOthers,
    -- clamped; GetDamageAbsorbs() -> amount, clamped; GetHealAbsorbs() ->
    -- amount, clamped. Amounts and flags are secret like the getters; the
    -- mode getters never are. The clamp modes (Enum.Unit*Mode) are applied
    -- as their names say. The docs give no defaults; the mock's are the
    -- game's (W.calculatorDefaults, probe 2026-11-25: every mode 0), which
    -- are also what Fathom sets, so each setter call is noted
    -- (calculator.set[field]) for a test to see it was set. The overflow
    -- stays 1 (the game's is 1.05) for the tests' sums.
    _G.Enum.UnitDamageAbsorbClampMode = { MissingHealth = 0, MissingHealthWithoutIncomingHeals = 1, MaximumHealth = 2 }
    _G.Enum.UnitHealAbsorbClampMode = { CurrentHealth = 0, MaximumHealth = 1 }
    _G.Enum.UnitHealAbsorbMode = { ReducedByIncomingHeals = 0, Total = 1 }
    _G.Enum.UnitIncomingHealClampMode = { MissingHealth = 0, MaximumHealth = 1 }
    _G.Enum.UnitMaximumHealthMode = { Default = 0, WithAbsorbs = 1 }
    W.calculatorDefaults = { damageAbsorbClamp = 0, healAbsorbClamp = 0, healAbsorbMode = 0, incomingHealClamp = 0,
        incomingHealOverflow = 1, maximumHealth = 0 }
    local Calculator = {}
    Calculator.__index = Calculator
    local function m(v) return Secret.maybe(predictionSecret(), v) end
    local function mode(field, setter, getter, enum)
        Calculator[setter] = function(self, v)
            noSecretArgs(setter, v)
            if enum then
                local ok = false
                for _, n in pairs(enum) do if n == v then ok = true end end
                if not ok then error(setter .. ": bad argument #1", 2) end
            elseif type(v) ~= "number" then
                error(setter .. ": bad argument #1", 2)
            end
            self.modes[field] = v
            self.set[field] = true
        end
        Calculator[getter] = function(self) return self.modes[field] end
    end
    mode("damageAbsorbClamp", "SetDamageAbsorbClampMode", "GetDamageAbsorbClampMode", Enum.UnitDamageAbsorbClampMode)
    mode("healAbsorbClamp", "SetHealAbsorbClampMode", "GetHealAbsorbClampMode", Enum.UnitHealAbsorbClampMode)
    mode("healAbsorbMode", "SetHealAbsorbMode", "GetHealAbsorbMode", Enum.UnitHealAbsorbMode)
    mode("incomingHealClamp", "SetIncomingHealClampMode", "GetIncomingHealClampMode", Enum.UnitIncomingHealClampMode)
    mode("incomingHealOverflow", "SetIncomingHealOverflowPercent", "GetIncomingHealOverflowPercent")
    mode("maximumHealth", "SetMaximumHealthMode", "GetMaximumHealthMode", Enum.UnitMaximumHealthMode)
    -- The amounts after the modes: heals, yours, others', heals clamped,
    -- absorb, absorb clamped, heal absorb, heal absorb clamped.
    local function solve(self)
        local v, md = self.values, self.modes
        if not v then return 0, 0, 0, false, 0, false, 0, false end
        local health, max = v.health, v.maxHealth
        local heals, ha = v.heals, v.healAbsorbs
        if md.healAbsorbMode == 0 then
            -- "Reduce heal absorb values by incoming heals, and vice versa,
            -- clamping to zero" (the 12.1.5 API docs). How the cut to the
            -- heals divides between yours and others' isn't documented;
            -- here yours stay whole up to the new total.
            heals, ha = math.max(0, v.heals - v.healAbsorbs), math.max(0, v.healAbsorbs - v.heals)
        end
        local haLimit = md.healAbsorbClamp == 0 and health or max
        local haAmount = math.min(ha, haLimit)
        local healLimit = max * md.incomingHealOverflow - (md.incomingHealClamp == 0 and health or 0)
        local healAmount = math.max(0, math.min(heals, healLimit))
        local mine = math.min(v.myHeals, healAmount)
        -- The absorb limit, and so the glow, from the heals after both.
        local absorbLimit
        if md.damageAbsorbClamp == 0 then
            absorbLimit = max - health - healAmount
        elseif md.damageAbsorbClamp == 1 then
            absorbLimit = max - health
        else
            absorbLimit = max
        end
        absorbLimit = math.max(0, absorbLimit)
        local absorb = math.min(v.absorbs, absorbLimit)
        return healAmount, mine, healAmount - mine, healAmount < heals, absorb, absorb < v.absorbs, haAmount, haAmount < ha
    end
    function Calculator:GetIncomingHeals()
        local all, mine, others, clamped = solve(self)
        return m(all), m(mine), m(others), m(clamped)
    end
    function Calculator:GetDamageAbsorbs()
        local _, _, _, _, absorb, clamped = solve(self)
        return m(absorb), m(clamped)
    end
    function Calculator:GetHealAbsorbs()
        local _, _, _, _, _, _, ha, clamped = solve(self)
        return m(ha), m(clamped)
    end
    function Calculator:HasSecretValues() return predictionSecret() end
    function Calculator:Reset() self.values = nil end
    function Calculator:SetToDefaults()
        self.modes, self.set = {}, {}
        for k, v in pairs(W.calculatorDefaults) do self.modes[k] = v end
    end
    _G.CreateUnitHealPredictionCalculator = function()
        W.calculatorsMade = (W.calculatorsMade or 0) + 1
        local c = setmetatable({ isCalculator = true }, Calculator)
        c:SetToDefaults()
        W.calculator = c
        return c
    end
    _G.UnitGetDetailedHealPrediction = function(u, healer, calc)
        noSecretArgs("UnitGetDetailedHealPrediction", u, healer)
        if type(calc) ~= "table" or not calc.isCalculator then
            error("UnitGetDetailedHealPrediction: bad argument #3 (UnitHealPredictionCalculator expected)", 2)
        end
        W.predictionCalls = W.predictionCalls + 1
        local d = unit(u) or {}
        calc.values = {
            health = d.health or 0, maxHealth = d.maxHealth or 1, heals = d.heals or 0,
            myHeals = healer ~= nil and (d.myHeals or 0) or 0, absorbs = d.absorbs or 0, healAbsorbs = d.healAbsorbs or 0,
        }
    end
    _G.CreateColor = function(r, g, b, a)
        return { r = r, g = g, b = b, a = a, GetRGBA = function(c) return c.r, c.g, c.b, c.a end, GetRGB = function(c) return c.r, c.g, c.b end }
    end
    _G.C_CurveUtil = { CreateColorCurve = function() return { points = {}, AddPoint = function(c, x, col) c.points[#c.points + 1] = { x, col } end } end }
    -- Like the real call, never nil: 0 while no spec is known.
    _G.GetSpecialization = function() return W.player.spec or 0 end
    -- W.specNames[i] names spec i (default "Spec<i>").
    W.specNames = {}
    local function specInfo(i) return i, W.specNames[i] or ("Spec" .. tostring(i)), "", 0, W.player.role end
    _G.GetSpecializationInfo = specInfo
    _G.C_SpecializationInfo = {
        GetSpecialization = function() return W.player.spec or 0 end,
        GetSpecializationInfo = specInfo,
    }
    -- Classic talent tabs: W.talentTabs = { { name, points }, ... } (nil: none).
    _G.GetNumTalentTabs = function() return W.talentTabs and #W.talentTabs or 0 end
    _G.GetTalentTabInfo = function(i) local t = W.talentTabs[i] return t[1], nil, t[2] end

    -- Auras: every call errors while auras are restricted *and* the caller
    -- reads data for logic; display helpers return secrets instead.
    local function auraList(u) return W.auras[u] or {} end
    -- W.auraReadsRefused: reads error although C_Secrets doesn't say so
    -- (the client refusing a read the addon couldn't foresee).
    local function restricted(fnName)
        if (W.aurasSecret and W.auraCallsError) or W.auraReadsRefused then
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
            W.auraReads = (W.auraReads or 0) + 1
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
        GetPlayerAuraBySpellID = function(id)
            W.auraReads = (W.auraReads or 0) + 1
            restricted("GetPlayerAuraBySpellID")
            for _, a in ipairs(auraList("player")) do if a.spellId == id then return wrapAura(a) end end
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

    -- Bags and items (Larder, Bags): W.bags[bag] = { [slot] = item, size = n };
    -- size is optional (default: the number of items, Larder's lists). An
    -- item is { itemID=, stackCount= } plus, for the bag window, name=,
    -- quality=, icon=, level= (item level), equipLoc=, classID=, sellPrice=,
    -- noValue=, locked=, new=, cooldown={ start, duration, enable }.
    -- Per item ID: W.minLevel, W.unusable, W.cooldowns ({ start, duration }),
    -- W.instant ({ classID, subclassID }; default consumable/other),
    -- W.names, W.spells (its use spell), W.prices, W.uncached (GetItemInfo
    -- returns nil). Per spell ID: W.descs (description), W.spellNames.
    -- W.money is the player's copper; W.merchant, a merchant is open
    -- (T.merchant fires the events); W.bagsSecret and W.cooldownsSecret:
    -- item data and item cooldowns come back secret (the client doesn't do
    -- this today; for the secret-safe checks); W.used lists
    -- UseContainerItem calls ("bag:slot"). An item's quest = true marks a
    -- quest item (GetContainerItemQuestInfo).
    -- The bank (roadmap 3.8), as a 12.x client has it: bank tabs are bags
    -- (Enum.BagIndex.CharacterBankTab_1 to 6 are 6 to 11, AccountBankTab_1
    -- to 5 are 12 to 16) in W.bags like any other; a tab not bought has no
    -- slots. W.bankTabNames[bagID] names a tab (FetchPurchasedBankTabData);
    -- W.bankUnusable[bankType] (CanUseBank false); W.bankLocked[bankType]
    -- (FetchBankLockedReason's reason, nil when not locked);
    -- FetchNumPurchasedBankTabs counts the tabs with slots; W.deposits lists
    -- AutoDepositItemsIntoBank calls (the bank type); W.sorted lists the
    -- sort calls ("bags", "bank", "account"); W.sortRightToLeft is the
    -- game's sort setting. T.banker(open) opens or closes the banker the
    -- way the client does (both events); W.bankOpen while it is open.
    W.bags, W.minLevel, W.unusable, W.cooldowns, W.instant = {}, {}, {}, {}, {}
    W.names, W.spells, W.prices, W.uncached, W.descs, W.spellNames = {}, {}, {}, {}, {}, {}
    W.money, W.used = 0, {}
    W.bankTabNames, W.bankUnusable, W.deposits, W.sorted, W.sortRightToLeft = {}, {}, {}, {}, false
    W.bankLocked = {}
    -- Worn gear (roadmap 5.3): W.equipped[inventory slot] = an item like a
    -- bag item ({ itemID, name, level, equipLoc, classID, subClassID });
    -- GetInventoryItemLink gives its link. W.dualWield for CanDualWield.
    W.equipped, W.dualWield, W.equippedSecret = {}, false, false
    _G.GetInventoryItemLink = function(unit, slot)
        local it = unit == "player" and W.equipped[slot]
        if not it then return nil end
        local link = ("|cffffffff|Hitem:%d::::::::60:::::|h[%s]|h|r"):format(it.itemID, it.name or ("Item" .. it.itemID))
        return Secret.maybe(W.equippedSecret, link) -- (W.equippedSecret: a secret link)
    end
    _G.CanDualWield = function() return W.dualWield == true end
    _G.NUM_BAG_SLOTS, _G.NUM_TOTAL_EQUIPPED_BAG_SLOTS, _G.NUM_CONTAINER_FRAMES = 4, 5, 13
    _G.Enum.BagIndex = { Backpack = 0, Bag_1 = 1, Bag_2 = 2, Bag_3 = 3, Bag_4 = 4, ReagentBag = 5,
        CharacterBankTab_1 = 6, CharacterBankTab_2 = 7, CharacterBankTab_3 = 8, CharacterBankTab_4 = 9,
        CharacterBankTab_5 = 10, CharacterBankTab_6 = 11, AccountBankTab_1 = 12, AccountBankTab_2 = 13,
        AccountBankTab_3 = 14, AccountBankTab_4 = 15, AccountBankTab_5 = 16 }
    _G.Enum.BankType = { Character = 0, Guild = 1, Account = 2 }
    _G.Enum.PlayerInteractionType = { Merchant = 5, Banker = 8, AccountBanker = 68 }
    local function bagSize(bag)
        local b = W.bags[bag]
        return b and (b.size or #b) or 0
    end
    local function bagItem(bag, slot)
        local b = W.bags[bag]
        if not b or slot < 1 or slot > bagSize(bag) then return nil end
        return b[slot]
    end
    local function linkOf(id, it)
        return ("|cffffffff|Hitem:%d::::::::60:::::|h[%s]|h|r"):format(id, it and it.name or ("Item" .. id))
    end
    -- An item ID, or an item link.
    local function idOf(item) return tonumber(item) or tonumber(tostring(item):match("item:(%d+)")) end
    -- The bag item with this ID (for its name, quality, level and price).
    -- Also an equipped item (T.world.equipment, tests/lib/character.lua:
    -- { id=, level=, quality=, equipLoc=, name= }).
    local function bagEntry(id)
        for _, b in pairs(W.bags) do
            for _, it in pairs(b) do
                if type(it) == "table" and it.itemID == id then return it end
            end
        end
        for _, it in pairs(W.equipment or {}) do
            if type(it) == "table" and it.id == id then return it end
        end
        for _, it in pairs(W.equipped or {}) do
            if it.itemID == id then return it end
        end
    end
    local function s(v) return Secret.maybe(W.bagsSecret, v) end
    _G.C_Container = {
        GetContainerNumSlots = bagSize,
        GetContainerNumFreeSlots = function(bag)
            local n = 0
            for slot = 1, bagSize(bag) do if not bagItem(bag, slot) then n = n + 1 end end
            return n, 0
        end,
        GetContainerItemID = function(bag, slot)
            local it = bagItem(bag, slot)
            return it and s(it.itemID) or nil
        end,
        GetContainerItemInfo = function(bag, slot)
            local it = bagItem(bag, slot)
            if not it then return nil end
            return {
                iconFileID = s(it.icon or (1000000 + it.itemID)), stackCount = s(it.stackCount or 1),
                isLocked = s(it.locked == true), quality = s(it.quality or 1), isReadable = false, hasLoot = false,
                hyperlink = s(linkOf(it.itemID, it)), isFiltered = false, hasNoValue = s(it.noValue == true),
                itemID = s(it.itemID), isBound = false,
            }
        end,
        GetContainerItemCooldown = function(bag, slot)
            local it = bagItem(bag, slot)
            local cd = it and it.cooldown
            if not cd then return 0, 0, 1 end
            return Secret.maybe(W.cooldownsSecret, cd[1]), Secret.maybe(W.cooldownsSecret, cd[2]), cd[3] or 1
        end,
        GetItemCooldown = function(id)
            local cd = W.cooldowns[id]
            if cd then return cd[1], cd[2], 1 end
            return 0, 0, 1
        end,
        GetContainerItemQuestInfo = function(bag, slot)
            local it = bagItem(bag, slot)
            return { isQuestItem = s(it ~= nil and it.quest == true), questID = nil, isActive = false }
        end,
        SortBags = function() W.sorted[#W.sorted + 1] = (W.combat and "combat:" or "") .. "bags" end,
        SortBankBags = function() W.sorted[#W.sorted + 1] = (W.combat and "combat:" or "") .. "bank" end,
        SortAccountBankBags = function() W.sorted[#W.sorted + 1] = (W.combat and "combat:" or "") .. "account" end,
        GetSortBagsRightToLeft = function() return W.sortRightToLeft end,
        SetSortBagsRightToLeft = function(v) W.sortRightToLeft = v end,
        -- At a merchant this sells the item; anywhere else it is "used".
        UseContainerItem = function(bag, slot)
            if W.combat and secureDepth == 0 then W.secureCalls[#W.secureCalls + 1] = "UseContainerItem" end
            W.used[#W.used + 1] = bag .. ":" .. slot
            local it = bagItem(bag, slot)
            if it and W.merchant then
                W.money = W.money + (it.sellPrice or W.prices[it.itemID] or 0) * (it.stackCount or 1)
                W.bags[bag][slot] = nil
            end
        end,
    }
    _G.C_Item = {
        -- name, link, quality, level, minLevel, type, subType, stackCount,
        -- equipLoc, texture, sellPrice, classID
        GetItemInfo = function(item)
            local id = idOf(item)
            if not id or W.uncached[id] then return nil end
            local it = bagEntry(id) or {}
            return it.name or ("Item" .. id), linkOf(id, it), it.quality, it.level, W.minLevel[id] or 1, nil, nil, nil,
                it.equipLoc, it.icon, it.sellPrice or W.prices[id] or 0, it.classID
        end,
        GetItemIconByID = function(id) return 1000000 + id end,
        -- Not loaded yet (W.uncached): false, as the client says.
        IsUsableItem = function(id)
            local n = idOf(id)
            if n and W.uncached[n] then return false, false end
            return not W.unusable[n], false
        end,
        IsEquippableItem = function(item)
            local n = idOf(item)
            if n and W.uncached[n] then return false end
            local it = bagEntry(n)
            local loc = it and it.equipLoc
            return loc ~= nil and loc ~= "" and loc ~= "INVTYPE_NON_EQUIP_IGNORE"
        end,
        -- Items in bags always have instant info in the real client.
        -- itemID, type, subType, equipLoc, icon, classID, subClassID
        GetItemInfoInstant = function(item)
            local id = idOf(item)
            if not id then return nil end
            local it = bagEntry(id) or {}
            local i = W.instant[id] or { it.classID or 0, it.subClassID or 8 }
            return id, nil, nil, it.equipLoc, nil, i[1], i[2]
        end,
        GetDetailedItemLevelInfo = function(item)
            local id = idOf(item)
            if not id or W.uncached[id] then return nil end -- not in the item cache yet
            local it = bagEntry(id)
            return it and it.level or nil
        end,
        GetItemQualityColor = function(q)
            local c = ({ [0] = { 0.62, 0.62, 0.62 }, [1] = { 1, 1, 1 }, [2] = { 0.12, 1, 0 }, [3] = { 0, 0.44, 0.87 },
                [4] = { 0.64, 0.21, 0.93 } })[q] or { 1, 1, 1 }
            return c[1], c[2], c[3], "ffffffff"
        end,
        GetItemNameByID = function(id) return W.names[id] or ("Item" .. id) end,
        GetItemSpell = function(id)
            local sp = W.spells[id]
            if sp then return "Spell", sp end
        end,
        RequestLoadItemDataByID = function() end,
    }
    _G.C_NewItems = {
        IsNewItem = function(bag, slot) local it = bagItem(bag, slot) return it ~= nil and it.new == true end,
        ClearAll = function()
            for _, b in pairs(W.bags) do
                for _, it in pairs(b) do if type(it) == "table" then it.new = nil end end
            end
        end,
        RemoveNewItem = function(bag, slot) local it = bagItem(bag, slot) if it then it.new = nil end end,
    }
    _G.GetMoney = function() return W.money end
    _G.C_Bank = {
        CanUseBank = function(kind) return W.bankOpen == true and not W.bankUnusable[kind] end,
        -- BankLockedReason (nil when not locked), from W.bankLocked.
        FetchBankLockedReason = function(kind) return W.bankLocked[kind] end,
        -- The tabs bought: the bank's tab bags that have slots.
        FetchNumPurchasedBankTabs = function(kind)
            local n, first, last = 0, 6, 11
            if kind == 2 then first, last = 12, 16 end
            for id = first, last do if bagSize(id) > 0 then n = n + 1 end end
            return n
        end,
        FetchPurchasedBankTabData = function(kind)
            local out = {}
            local first, last = 6, 11
            if kind == 2 then first, last = 12, 16 end
            for id = first, last do
                if bagSize(id) > 0 then out[#out + 1] = { ID = id, name = W.bankTabNames[id] or "", bankType = kind } end
            end
            return out
        end,
        AutoDepositItemsIntoBank = function(kind)
            if W.combat then W.secureCalls[#W.secureCalls + 1] = "AutoDepositItemsIntoBank" end
            W.deposits[#W.deposits + 1] = kind
        end,
        CloseBankFrame = function() if W.bankOpen then T.banker(false) end end,
    }
    _G.C_Spell = {
        GetSpellDescription = function(spellID) return W.descs[spellID] end,
        GetSpellName = function(spellID) return W.spellNames[spellID] end,
        RequestLoadSpellData = function() end,
        IsPressHoldReleaseSpell = function(spellID) return (W.holdSpells or {})[spellID] == true end,
        -- W.autoRepeat: the spell ID of the auto-repeat spell that is on
        -- (T.autoRepeat). W.autoRepeatError makes the call raise;
        -- W.autoRepeatSecret makes the answer a secret boolean in combat;
        -- T.noAutoRepeatApi() leaves the function out. The game's
        -- IsCurrentSpell and IsAutoRepeatSpell globals are not mocked, and
        -- neither is C_Spell.IsCurrentSpell, though the 2026-12-06 probe found
        -- both C_Spell functions on Forever (DESIGN, "Shot timer"): the shot
        -- timer only needs this one.
        IsAutoRepeatSpell = function(spellID)
            if W.autoRepeatError then error("IsAutoRepeatSpell: restricted", 2) end
            if W.autoRepeatSecret and W.combat then return Secret.new(W.autoRepeat == spellID) end
            return W.autoRepeat == spellID
        end,
    }
    -- Where the player is: W.resting, W.mapID, W.zone; W.player.taxi and
    -- W.player.dead; W.xpDisabled (XP turned off at a vendor).
    _G.IsResting = function() return W.resting == true end
    -- W.mapID: the best map for the player (nil in many instances);
    -- W.mapPos: { x, y } on it (0..1), nil for no position. W.mapRestricted
    -- makes the position call error; W.mapSecret returns secret numbers.
    -- W.mapPositions[mapID] = { x, y }: the player's position on other maps
    -- (a continent holding the zone); W.mapNames[mapID]: GetMapInfo's name.
    _G.C_Map = {
        GetBestMapForUnit = function() return W.mapID end,
        GetPlayerMapPosition = function(mapID, unit)
            if W.mapRestricted then error("position is restricted", 2) end
            if mapID == nil or unit ~= "player" then return nil end
            local at = (mapID == W.mapID and W.mapPos) or (W.mapPositions and W.mapPositions[mapID])
            if not at then return nil end
            local x, y = at[1], at[2]
            return { GetXY = function()
                if W.mapSecret then return Secret.new(x), Secret.new(y) end
                return x, y
            end }
        end,
        GetMapInfo = function(mapID)
            local name = W.mapNames and W.mapNames[mapID]
            if name then return { mapID = mapID, name = name } end
        end,
    }
    -- W.worldPos = { x, y }: UnitPosition("player") (returns y, x, z and
    -- the instance ID, plain numbers; nil without W.worldPos, as in many
    -- instances). W.worldPosSecret returns secret numbers. W.worldInstance:
    -- the instance ID it returns (default 0).
    _G.UnitPosition = function(u)
        if u ~= "player" or not W.worldPos then return nil end
        local x, y = W.worldPos[1], W.worldPos[2]
        local instance = W.worldInstance or 0
        if W.worldPosSecret then return Secret.new(y), Secret.new(x), 0, instance end
        return y, x, 0, instance
    end
    -- GetRealZoneText(instanceMapID): the instance's zone name, W.instanceZones[id]
    -- ("" when unknown); W.instanceZoneError makes it raise; W.instanceZoneIgnoresArg
    -- answers with the player's zone, as a client that ignores the argument would.
    _G.GetRealZoneText = function(id)
        if id ~= nil then
            if W.instanceZoneError then error("bad instance map") end
            if W.instanceZoneIgnoresArg then return W.zone or "Elwynn Forest" end -- a client that reads no argument
            return W.instanceZones and W.instanceZones[id] or ""
        end
        return W.zone or "Elwynn Forest"
    end
    -- Performance and gear: W.framerate (GetFramerate), W.latency { home,
    -- world } in ms (GetNetStats: bandwidth in, out, then the two),
    -- W.durability[slot] = { current, max } for equipped items that have
    -- durability (GetInventoryItemDurability; nil for the rest). W.statsSecret
    -- makes all three return secret numbers.
    _G.GetFramerate = function()
        local v = W.framerate or 60
        if W.statsSecret then return Secret.new(v) end
        return v
    end
    _G.GetNetStats = function()
        local l = W.latency or { 20, 40 }
        if W.statsSecret then return 0, 0, Secret.new(l[1]), Secret.new(l[2]) end
        return 0, 0, l[1], l[2]
    end
    _G.GetInventoryItemDurability = function(slot)
        local d = W.durability and W.durability[slot]
        if not d then return nil end
        if W.statsSecret then return Secret.new(d[1]), Secret.new(d[2]) end
        return d[1], d[2]
    end
    _G.IsXPUserDisabled = function() return W.xpDisabled == true end
    _G.GetMaxLevelForPlayerExpansion = function() return 80 end -- retail's value; Forever's cap is 60

    -- Macros: W.macros = { { name=, icon=, body=, perCharacter= }, ... };
    -- W.editCount counts writes. Writing in combat is refused (and noted in
    -- W.secureCalls), as the client does.
    W.macros, W.editCount = {}, 0
    _G.MAX_ACCOUNT_MACROS, _G.MAX_CHARACTER_MACROS = 120, 18
    _G.GetMacroIndexByName = function(name)
        for i, m in ipairs(W.macros) do if m.name == name then return i end end
        return 0
    end
    _G.GetMacroBody = function(i) return W.macros[i] and W.macros[i].body end
    -- Like the client: a "?" macro (134400) reports the picture it shows now.
    _G.GetMacroInfo = function(i)
        local m = W.macros[i]
        if m then return m.name, m.icon == 134400 and 133950 or m.icon, m.body end
    end
    _G.GetNumMacros = function()
        local a, c = 0, 0
        for _, m in ipairs(W.macros) do if m.perCharacter then c = c + 1 else a = a + 1 end end
        return a, c
    end
    local function macroBlocked(what)
        if W.combat then
            W.secureCalls[#W.secureCalls + 1] = what
            error("ADDON_ACTION_BLOCKED: " .. what .. " in combat", 3)
        end
    end
    _G.CreateMacro = function(name, icon, body, perCharacter)
        macroBlocked("CreateMacro")
        table.insert(W.macros, { name = name, icon = icon, body = body, perCharacter = perCharacter })
        W.editCount = W.editCount + 1
        return #W.macros
    end
    _G.EditMacro = function(i, name, icon, body)
        macroBlocked("EditMacro")
        local m = W.macros[i]
        m.name, m.icon, m.body = name or m.name, icon or m.icon, body
        W.editCount = W.editCount + 1
        return i
    end

    -- The Looking For Group list (Huddle). W.lockdown: chat messaging
    -- lockdown (C_ChatInfo.InChatMessagingLockdown), when search results,
    -- your active entry and applicants come back secret, as in the client
    -- (SecretInChatMessagingLockdown): every plain field, and with
    -- W.lockdownTables every nested table as a whole too.
    --   W.results[id] = { info = {...}, players = { {...}, ... }, counts = {...} }
    --   W.order = { id, ... }      results in the order the game returns them
    --   W.activities[id], W.categories = { id, ... }, W.categoryNames[id]
    --   W.entry                    your active listing (GetActiveEntryInfo)
    --   W.applicants[id] = { info = {...}, members = { {...}, ... } }, W.applicantOrder
    -- Calls are recorded: W.searches, W.invites, W.requests, W.tells,
    -- W.created, W.updated, W.removed, W.copied, W.roles (C_LFGListRoles),
    -- W.resultReads (GetSearchResultInfo calls), W.applicantReads.
    W.lockdown = false
    W.results, W.order, W.searches, W.invites, W.requests, W.tells = {}, {}, {}, {}, {}, {}
    W.created, W.updated, W.removed, W.resultReads, W.applicantReads = {}, {}, 0, 0, 0
    W.applicants, W.applicantOrder = {}, {}
    W.categories = { 114, 2 }
    W.categoryNames = { [2] = "Dungeons", [114] = "Raids" }
    W.activities = {
        [10] = { fullName = "The Deadmines", shortName = "Deadmines", categoryID = 2, orderIndex = 2, maxNumPlayers = 5 },
        [11] = { fullName = "The Drowned City", shortName = "", categoryID = 2, orderIndex = 1, maxNumPlayers = 5 },
        [12] = { fullName = "Wailing Caverns", shortName = "WC", categoryID = 2, orderIndex = 3, maxNumPlayers = 5 },
        [20] = { fullName = "Molten Core", shortName = "MC", categoryID = 114, orderIndex = 1, maxNumPlayers = 40 },
    }
    -- The struct itself stays a table; its fields go secret.
    local function locked(v, nested)
        if not W.lockdown then return v end -- secret-ok: test code
        if type(v) ~= "table" then return Secret.new(v) end
        if nested and W.lockdownTables then return Secret.new(v) end
        local out = {}
        for k, x in pairs(v) do out[k] = locked(x, true) end
        return out
    end
    _G.C_ChatInfo = { InChatMessagingLockdown = function() return W.lockdown end }
    _G.C_PartyInfo = {
        InviteUnit = function(name) W.invites[#W.invites + 1] = name end,
        RequestInviteFromUnit = function(name) W.requests[#W.requests + 1] = name end,
    }
    _G.ChatFrameUtil = { SendTell = function(name) W.tells[#W.tells + 1] = name end }
    _G.HideUIPanel = function(f) W.hidPanels = (W.hidPanels or 0) + 1; f:Hide() end
    _G.LOCALIZED_CLASS_NAMES_MALE = {
        WARRIOR = "Warrior", PALADIN = "Paladin", HUNTER = "Hunter", ROGUE = "Rogue", PRIEST = "Priest",
        SHAMAN = "Shaman", MAGE = "Mage", WARLOCK = "Warlock", DRUID = "Druid",
    }
    -- Only one mood string, so the modules' own fallback texts are tested too.
    _G.GROUP_FINDER_GENERAL_PLAYSTYLE2 = "Relaxed"
    local function resultLeader(r)
        for _, p in ipairs(r.players) do
            if p.isLeader then return p end
        end
    end
    _G.C_LFGList = {
        GetAvailableCategories = function() return W.categories end,
        GetLfgCategoryInfo = function(id) return { name = W.categoryNames[id] or ("Category" .. tostring(id)) } end,
        GetAvailableActivities = function(cat)
            local out = {}
            for id, a in pairs(W.activities) do
                if a.categoryID == cat then out[#out + 1] = id end
            end
            table.sort(out)
            return out
        end,
        GetActivityInfoTable = function(id) return W.activities[id] end,
        Search = function(cat, filter, pref, lang, cross, adv, ids)
            W.searches[#W.searches + 1] = { cat = cat, ids = ids }
        end,
        GetFilteredSearchResults = function() return #W.order, W.order end,
        GetSearchResultInfo = function(id)
            W.resultReads = W.resultReads + 1
            return locked(W.results[id] and W.results[id].info)
        end,
        GetSearchResultPlayerInfo = function(id, i) return locked(W.results[id] and W.results[id].players[i]) end,
        GetSearchResultLeaderInfo = function(id)
            local r = W.results[id]
            return r and locked(resultLeader(r))
        end,
        GetSearchResultMemberCounts = function(id) return W.results[id] and W.results[id].counts end,
        -- Your listing.
        HasActiveEntryInfo = function() return W.entry ~= nil end,
        GetActiveEntryInfo = function() return locked(W.entry) end,
        CreateListing = function(data) W.created[#W.created + 1] = data; return true end,
        UpdateListing = function(data) W.updated[#W.updated + 1] = data; return true end,
        RemoveListing = function() W.removed = W.removed + 1 end,
        CopyActiveEntryInfoToCreationFields = function() W.copied = true end,
        -- People asking to join your listing.
        GetApplicants = function() return W.applicantOrder end,
        GetApplicantInfo = function(id)
            W.applicantReads = W.applicantReads + 1
            return locked(W.applicants[id] and W.applicants[id].info)
        end,
        -- name, class, localizedClass, level, itemLevel, honorLevel, tank,
        -- healer, damage, assignedRole: each one secret in lockdown.
        GetApplicantMemberInfo = function(id, i)
            W.applicantReads = W.applicantReads + 1
            local a = W.applicants[id]
            local m = a and a.members[i]
            if not m then return nil end
            return locked(m.name), locked(m.class), locked(LOCALIZED_CLASS_NAMES_MALE[m.class] or m.class),
                locked(m.level), locked(m.itemLevel or 0), locked(0), locked(m.tank or false),
                locked(m.healer or false), locked(m.dps ~= false), locked(m.role or "DAMAGER")
        end,
    }
    _G.C_LFGListRoles = {
        GetRoles = function() return W.roles or { tank = false, healer = true, dps = false } end,
        SetRoles = function(r) W.roles = r; return true end,
    }

    -- Saved variables are restored by loadAddon from W.sv.
    T.loadedFiles = {}
end

---------------------------------------------------------------------------
-- Events, timers, addons
---------------------------------------------------------------------------

-- Edit Mode opening, as the client runs it
-- (EditModeManagerFrameMixin:EnterEditMode, forever and live
-- Blizzard_EditMode/Shared/EditModeManager.lua): ShowSystemSelections
-- (each registered system frame's OnEditModeEnter, through
-- secureexecuterange), then AccountSettings:OnEditModeEnter
-- (EditModeFrameSetup: its Setup and Refresh steps, such as
-- RefreshStatusTrackingBar2), then EventRegistry's "EditMode.Enter",
-- which Fathom's movers follow. All of it is the game's secure code. A
-- step that errors stops the rest, as in the client, and the error is
-- raised here. Suites list their game frames in W.editModeSystems (each
-- with an OnEditModeEnter) and steps in W.editModeSetup (functions).
function T.enterEditMode()
    local W = T.world
    T.secure(function()
        for _, system in ipairs(W.editModeSystems) do system:OnEditModeEnter() end
        for _, step in ipairs(W.editModeSetup) do step() end
    end)
    EventRegistry:TriggerEvent("EditMode.Enter")
end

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
            if pass then scriptCall(f.scripts.OnEvent, f, event, ...) end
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

-- One drawn frame: the OnUpdate of every visible frame runs once, as the
-- client runs them after the frame's events (same GetTime()), then time
-- moves on by elapsed (due timers run), so events after this call belong
-- to the next frame. The frames are collected first: a script set during
-- the frame runs from the next one. Returns how many OnUpdate scripts ran.
function T.nextFrame(elapsed)
    local due = {}
    for _, f in ipairs(allFrames) do
        if f.scripts.OnUpdate and f:IsVisible() then due[#due + 1] = f end
    end
    for _, f in ipairs(due) do
        local fn = f.scripts.OnUpdate
        if fn then fn(f, elapsed or 0.016) end
    end
    T.advance(elapsed or 0.016)
    return #due
end

-- Auto-repeat spells (Auto Shot 75, wand 5019, ...): T.autoRepeat(id) turns
-- one on and fires START_AUTOREPEAT_SPELL; T.autoRepeat(nil) turns it off and
-- fires STOP_AUTOREPEAT_SPELL (neither event has a payload worth reading).
function T.autoRepeat(id)
    T.world.autoRepeat = id
    T.fire(id and "START_AUTOREPEAT_SPELL" or "STOP_AUTOREPEAT_SPELL")
end
-- A client without C_Spell.IsAutoRepeatSpell, from now on.
function T.noAutoRepeatApi()
    _G.C_Spell.IsAutoRepeatSpell = nil
end
-- A spell of the player's goes off: UNIT_SPELLCAST_SUCCEEDED, for any spell.
-- id may be Secret.new(75).
function T.castSucceeded(id, guid)
    T.world.shotCount = (T.world.shotCount or 0) + 1
    T.fire("UNIT_SPELLCAST_SUCCEEDED", "player", guid or ("Cast-3-1-1-" .. T.world.shotCount), id)
end

function T.enterCombat()
    T.world.combat = true
    T.fire("PLAYER_REGEN_DISABLED")
end

function T.leaveCombat()
    T.world.combat = false
    T.fire("PLAYER_REGEN_ENABLED")
end

---------------------------------------------------------------------------
-- Group headers (SecureGroupHeaderTemplate) and state drivers
---------------------------------------------------------------------------

-- The units a group header shows, as the game's header works them out
-- (SecureGroupHeaders.lua, GetGroupHeaderType and SecureGroupHeader_Update):
-- a raid only with showRaid; a party with showParty; alone with showSolo.
-- Party or alone, the player (index 0) is listed only with showPlayer. In a
-- raid, raid1 .. raidN are listed (you are one of them) for each
-- W.units.raidN that exists (subgroup: its .subgroup, else ceil(N / 5)).
-- groupFilter (default all eight groups) keeps members whose group, class
-- or assigned role it names (the game's non-strict filtering); groupBy
-- GROUP or ASSIGNEDROLE sorts by groupingOrder, then raid or party order
-- (sortMethod INDEX).
local function headerUnits(h)
    local W = T.world
    local a = h.attributes
    local list, info = {}, {}
    if W.raid and a.showRaid then
        for i = 1, W.groupSize or 0 do
            local u = "raid" .. i
            local d = W.units[u]
            if d then
                list[#list + 1] = u
                info[u] = { group = d.subgroup or math.ceil(i / 5), class = d.class, role = d.role or "NONE" }
            end
        end
    else
        local kind
        if _G.IsInGroup() and a.showParty then kind = "PARTY" elseif a.showSolo then kind = "SOLO" end
        if not kind then return list end
        local start = a.showPlayer and 0 or 1
        for i = start, math.max(0, (W.groupSize or 0) - 1) do
            local u = i == 0 and "player" or ("party" .. i)
            list[#list + 1] = u
            local d = W.units[u] or (u == "player" and W.player)
            info[u] = { group = 1, class = d and d.class, role = d and d.role or "NONE" }
        end
    end
    local tokens = {}
    for _, t in ipairs({ strsplit(",", a.groupFilter or "1,2,3,4,5,6,7,8") }) do
        t = t:gsub("^%s+", ""):gsub("%s+$", "")
        tokens[tonumber(t) or t] = true
    end
    local kept = {}
    for _, u in ipairs(list) do
        local x = info[u]
        if tokens[x.group] or (x.class and tokens[x.class]) or tokens[x.role] then kept[#kept + 1] = u end
    end
    list = kept
    local by = a.groupBy == "GROUP" and "group" or a.groupBy == "ASSIGNEDROLE" and "role" or nil
    if by then
        local rank = {}
        local default = by == "role" and "TANK,HEALER,DAMAGER,NONE" or "1,2,3,4,5,6,7,8"
        for i, k in ipairs({ strsplit(",", a.groupingOrder or default) }) do rank[tonumber(k) or k] = i end
        local index = {}
        for i, u in ipairs(list) do index[u] = i end
        local function key(u) return rank[info[u][by]] or 99 end
        table.sort(list, function(x, y)
            if key(x) ~= key(y) then return key(x) < key(y) end
            return index[x] < index[y]
        end)
    end
    return list
end
T.headerUnits = headerUnits

local OPPOSITE = { TOP = "BOTTOM", BOTTOM = "TOP", LEFT = "RIGHT", RIGHT = "LEFT" }

-- Lay out a header's buttons, making new ones from its template and
-- running its initialConfigFunction snippet on them (with self as the
-- button, as the game's restricted code does). startingIndex below 1
-- makes extra, empty buttons (how addons make them all before combat).
function T.updateHeader(h)
    if h.configuring then return end
    h.configuring = true
    T.secure(function()
        local a = h.attributes
        local list = headerUnits(h)
        local first = a.startingIndex or 1
        local count = #list - first + 1
        -- Columns as the game's configureChildren: unitsPerColumn a column,
        -- at most maxColumns, each new column's first button placed at
        -- columnAnchorPoint against the previous column's first, with
        -- columnSpacing between.
        local per, columns = a.unitsPerColumn, 1
        if per and count > per then
            columns = math.min(math.ceil(count / per), a.maxColumns or 1)
        else
            per = math.max(count, 0)
        end
        count = math.max(0, math.min(count, per * columns))
        local colPoint = columns > 1 and a.columnAnchorPoint or nil
        local COLUMN = { LEFT = { "RIGHT", 1, 0 }, RIGHT = { "LEFT", -1, 0 }, TOP = { "BOTTOM", 0, -1 },
            BOTTOM = { "TOP", 0, 1 } }
        local point = a.point or "TOP"
        local prev
        for i = 1, count do
            local b = a["child" .. i]
            if not b then
                local name = h.name and (h.name .. "UnitButton" .. i)
                b = _G.CreateFrame(a.templateType or "Button", name, h, a.template)
                b.shown = false
                local code = a.initialConfigFunction
                if type(code) == "string" then
                    local fn = assert(loadstring(code))
                    setfenv(fn, setmetatable({ self = b }, { __index = _G }))
                    fn()
                end
                h.attributes["child" .. i] = b
                h[i] = nil
            end
            -- The game's configureChildren sets a shown button's point
            -- without ClearAllPoints first (live 12.1.5), so an anchor from
            -- an earlier point attribute stays.
            if i == 1 then
                b:SetPoint(point, h, point, 0, 0)
                if colPoint then b:SetPoint(colPoint, h, colPoint, 0, 0) end
            elseif colPoint and (i - 1) % per == 0 then
                local c, sp = COLUMN[colPoint], a.columnSpacing or 0
                b:SetPoint(colPoint, a["child" .. (i - per)], c[1], c[2] * sp, c[3] * sp)
            else
                b:SetPoint(point, prev, OPPOSITE[point] or "BOTTOM", a.xOffset or 0, a.yOffset or 0)
            end
            b:SetAttribute("unit", list[first + i - 1])
            b:Show()
            prev = b
        end
        local i = count + 1
        while a["child" .. i] do
            local b = a["child" .. i]
            b:Hide()
            b:ClearAllPoints()
            b:SetAttribute("unit", nil)
            i = i + 1
        end
    end)
    h.configuring = nil
end

-- The value a macro-condition state driver gives now, for the conditions
-- Fathom uses: group, group:party, group:raid, nogroup, nogroup:raid,
-- nogroup:party, petbattle, combat, vehicleui, overridebar, possessbar,
-- harm (W.petBattle, W.vehicleUI, W.overrideBar, W.possessBar, W.harm), and
-- exists for the clause's @unit (UnitExists; the target without one).
local clauseUnit
local function condition(c)
    local W = T.world
    if c:sub(1, 1) == "@" then
        clauseUnit = c:sub(2)
        return true
    end
    local negate = c:find("^no") ~= nil
    local name, arg = c:gsub("^no", ""):match("^([%a]+):?(.*)$")
    local on
    if name == "group" then
        if arg == "raid" then on = W.raid == true
        else on = _G.IsInGroup() end
    elseif name == "petbattle" then on = W.petBattle == true
    elseif name == "combat" then on = W.combat == true
    elseif name == "vehicleui" then on = W.vehicleUI == true
    elseif name == "overridebar" then on = W.overrideBar == true
    elseif name == "possessbar" then on = W.possessBar == true
    elseif name == "harm" then on = W.harm == true
    elseif name == "exists" then on = _G.UnitExists(clauseUnit or "target") and true or false
    else error("mock state driver: unknown condition " .. c) end
    if negate then return not on end
    return on
end
function T.evalConditions(text)
    for clause in (text .. ";"):gmatch("%s*([^;]+);") do
        if clause:sub(1, 1) ~= "[" then return (clause:gsub("%s+$", "")) end
        -- Groups of conditions one after another: any group matching will do.
        local any, rest = false, clause
        while rest:sub(1, 1) == "[" do
            local conds, after = rest:match("^%[(.-)%]%s*(.*)$")
            local all = true
            clauseUnit = nil
            for c in conds:gmatch("[^,]+") do
                if not condition(c) then all = false end
            end
            if all then any = true end
            rest = after
        end
        if any then return (rest:gsub("%s+$", "")) end
    end
end

-- Run every visibility state driver, as the game does when its conditions
-- change (securely, so in combat too).
function T.runStateDrivers()
    for _, f in ipairs(allFrames) do
        local d = f.stateDrivers and f.stateDrivers.visibility
        if d then
            local v = T.evalConditions(d)
            T.secure(function()
                if v == "show" then f:Show() else f:Hide() end
            end)
        end
    end
end

-- Items changed in these bags (bag IDs; bank tabs are bags too), as the
-- client tells it: BAG_UPDATE once for each bag, naming it, then
-- BAG_UPDATE_DELAYED once for the burst (it names none). The frame is not
-- drawn: call T.nextFrame() for what runs at the next OnUpdate.
function T.bagUpdate(...)
    for i = 1, select("#", ...) do T.fire("BAG_UPDATE", (select(i, ...))) end
    T.fire("BAG_UPDATE_DELAYED")
end

-- Turn the mock into an older client's bank (call it from setup's `before`):
-- the bank is bag -1, there are no bank tabs, no bank type and no C_Bank.
-- `bags` maps a bag ID to the bag the suite wants there (false: none).
function T.olderBankClient(bags)
    for i = 1, 6 do Enum.BagIndex["CharacterBankTab_" .. i] = nil end
    for i = 1, 5 do Enum.BagIndex["AccountBankTab_" .. i] = nil end
    Enum.BagIndex.Bank = -1
    rawset(Enum, "BankType", nil)
    rawset(Enum, "PlayerInteractionType", nil)
    _G.NUM_BANKBAGSLOTS = 7
    _G.C_Bank = nil
    _G.CloseBankFrame = function() if T.world.bankOpen then T.banker(false) end end
    for id, b in pairs(bags or {}) do T.world.bags[id] = b or nil end
end

-- Turn the mock into WoW Forever's bank (call it from setup's `before`,
-- after T.reset): interface 16001 (T.installForever), the character tabs
-- are bags 6 to 14 (tab 1 the bank itself, tabs 2 to 9 its 8 bag slots), no
-- warband tabs unless o.warband (bags 15 to 19), and C_Bank has the calls
-- WoW Forever has (o.noTabs: nothing bought yet, tab 1 costs 0): FetchPurchasedBankTabIDs, FetchNumPurchasedBankTabs,
-- FetchMaxNumBankTabs (9), CanPurchaseBankTab, HasMaxBankTabs,
-- FetchNextPurchasableBankTabData ({ tabCost, canAfford }),
-- BankBagTypeAndIDToInvSlot (bag 7 -> 69, 8 -> 70, also for tabs not
-- bought; nothing is worn there), ContainerIDToInventoryID (bag 7 -> 65,
-- 8 -> 66: where a bank bag is worn) and PurchaseBankTab. It returns the state S, which the suite
-- changes: S.bought (bag IDs bought, in order), S.cost, S.canPurchase,
-- S.afford (nil: money >= cost), S.delay (PurchaseBankTab answers only when
-- S.answer() is called), S.purchases (calls that bought), S.calls (every
-- call; addon code must make none), S.throw (the call
-- errors) and S.blocked (the call does nothing, as a call blocked for
-- addons). S.answer() buys the next tab and fires BANK_TABS_CHANGED and
-- PLAYERBANKSLOTS_CHANGED. The suite sets the bags' sizes (T.world.bags).
function T.bagSlotBank(o)
    o = o or {}
    local W = T.world
    T.installForever()
    for i = 1, 9 do Enum.BagIndex["CharacterBankTab_" .. i] = 5 + i end
    Enum.BagIndex.Characterbanktab = -2 -- (as the game spells it)
    for i = 1, 5 do Enum.BagIndex["AccountBankTab_" .. i] = o.warband and 14 + i or nil end
    local S = { bought = { 6, 7 }, cost = 10000, canPurchase = true, purchases = 0, calls = 0, delay = false }
    if o.noTabs then S.bought, S.cost = {}, 0 end -- (a character with no bank bought: tab 1 is free)
    function S.answer()
        local nextID = 6 + #S.bought
        S.bought[#S.bought + 1] = nextID
        T.fire("BANK_TABS_CHANGED")
        T.fire("PLAYERBANKSLOTS_CHANGED", nextID)
    end
    local B = _G.C_Bank
    B.FetchPurchasedBankTabIDs = function() return { unpack(S.bought) } end
    B.FetchNumPurchasedBankTabs = function() return #S.bought end
    B.FetchMaxNumBankTabs = function() return 9 end
    B.CanPurchaseBankTab = function() return S.canPurchase end
    B.HasMaxBankTabs = function() return #S.bought >= 9 end
    B.FetchNextPurchasableBankTabData = function()
        if #S.bought >= 9 then return nil end
        local afford = S.afford
        if afford == nil then afford = W.money >= S.cost end
        return { tabCost = S.cost, canAfford = afford }
    end
    -- As in game: the bank call answers 69 for bag 7 (nothing is worn
    -- there), and the bag is worn at ContainerIDToInventoryID(7) = 65.
    B.BankBagTypeAndIDToInvSlot = function(kind, id) if kind == 0 then return 62 + id end end -- (the character bank only)
    local container, own = _G.C_Container, nil
    if container then
        own = container.ContainerIDToInventoryID
        container.ContainerIDToInventoryID = function(id)
            if id >= 7 and id <= 14 then return 58 + id end
            if own then return own(id) end
        end
    end
    -- Container -2, as in game: slot n is character bank tab n (bag n + 5),
    -- and the bag worn in bag b is at inventory slot 58 + b. With a bag on
    -- the cursor PickupContainerItem(-2, n) puts it on, swapping when one is
    -- worn; without one it picks the worn bag up. The suite gives
    -- S.state = { cursor =, worn = { [inv] = bag } } and S.changed(inv),
    -- told after every change. S.log lists the calls made on -2.
    S.log = {}
    S.state = { worn = {} }
    if container then
        local pickup = container.PickupContainerItem
        container.PickupContainerItem = function(bag, n, ...)
            if bag ~= -2 then
                if pickup then return pickup(bag, n, ...) end
                return
            end
            S.log[#S.log + 1] = "PickupContainerItem(-2," .. tostring(n) .. ")"
            local st, inv = S.state, 63 + n
            if n < 1 or n > #S.bought or n == 1 then return end -- (tab 1 is the bank itself; not bought: nothing)
            st.cursor, st.worn[inv] = st.worn[inv], st.cursor
            if S.changed then S.changed(inv) end
        end
    end
    B.PurchaseBankTab = function()
        S.calls = S.calls + 1 -- (every call, even a refused one)
        if S.throw then error("purchase refused") end
        if S.blocked then return end
        S.purchases = S.purchases + 1
        W.money = W.money - S.cost
        if not S.delay then S.answer() end
    end
    W.slotBank = S
    return S
end

-- Open or close the bank, as the 12.x client does: BANKFRAME_OPENED and
-- the interaction manager's event with the banker type (CLOSED and HIDE),
-- then the game shows or hides its BankFrame (when there is one).
function T.banker(open, kind)
    if (open and true or false) == (T.world.bankOpen == true) then return end
    T.world.bankOpen = open and true or false
    kind = kind or 8
    local frame = rawget(_G, "BankFrame")
    if open then
        T.fire("PLAYER_INTERACTION_MANAGER_FRAME_SHOW", kind)
        T.fire("BANKFRAME_OPENED")
        if frame then frame:Show() end
    else
        T.fire("BANKFRAME_CLOSED")
        T.fire("PLAYER_INTERACTION_MANAGER_FRAME_HIDE", kind)
        if frame then frame:Hide() end
    end
end

-- The game's BankFrame, acting as the game's does where Fathom depends on
-- it. Its OnShow opens the bags (OpenAllBags(self)) and its OnHide closes
-- them and ends the talk with the banker; like the client, both run only
-- when the frame really becomes visible or stops being visible, so not
-- under a hidden parent, and moving it under a hidden parent while it
-- shows runs its OnHide. W.bankFrameShows counts its visible OnShows,
-- W.bankEndedByHide its OnHides that ended a banker talk, and
-- W.bankReparentedVisible the SetParent calls made while it was visible.
function T.gameBankFrame()
    local W = T.world
    W.bankFrameShows, W.bankEndedByHide, W.bankReparentedVisible = 0, 0, 0
    local f = newObject("Frame", "BankFrame", _G.UIParent)
    f.shown = false
    local function onHide(self)
        if _G.CloseAllBags then _G.CloseAllBags(self) end
        if W.bankOpen then
            W.bankEndedByHide = W.bankEndedByHide + 1
            T.banker(false)
        end
    end
    f.scripts.OnShow = function(self)
        if not self:IsVisible() then return end
        W.bankFrameShows = W.bankFrameShows + 1
        if _G.OpenAllBags then _G.OpenAllBags(self) end
    end
    f.scripts.OnHide = function(self)
        if self.parent and self.parent.IsVisible and self.parent:IsVisible() then onHide(self) end
    end
    local setParent = f.SetParent
    f.SetParent = function(self, parent)
        local was = self:IsVisible()
        if was then W.bankReparentedVisible = W.bankReparentedVisible + 1 end
        setParent(self, parent)
        if was and not self:IsVisible() then onHide(self) end
    end
    return f
end

-- Open or close a merchant (MERCHANT_SHOW, MERCHANT_CLOSED).
function T.merchant(open)
    T.world.merchant = open and true or false
    T.fire(open and "MERCHANT_SHOW" or "MERCHANT_CLOSED")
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
                local path = opts.resolve and opts.resolve(file) or (folder .. "/" .. file)
                local chunk = assert(loadfile(path))
                chunk(name, ns)
                T.loadedFiles[#T.loadedFiles + 1] = path
                -- Every hider the core makes, for T.checkHeldParents.
                if path == "Fathom/Hide.lua" and type(ns.HideGame) == "table" then
                    local made = ns.HideGame.New
                    ns.HideGame.New = function(...)
                        local h = made(...)
                        local hiders = T.world.hiders
                        hiders[#hiders + 1] = h
                        return h
                    end
                end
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
    -- W.nestedLoadedLost: an addon loaded during another's ADDON_LOADED
    -- doesn't get its own (seen in game with Fathom's modules,
    -- 2026-11-24): code must not rely on that event alone.
    if not (W.nestedLoadedLost and (W.inAddonLoaded or 0) > 0) then
        W.inAddonLoaded = (W.inAddonLoaded or 0) + 1
        local ok, err = pcall(T.fire, "ADDON_LOADED", name)
        W.inAddonLoaded = W.inAddonLoaded - 1
        if not ok then error(err, 0) end
    end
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

-- A standalone build (Hubbub, Huddle, Larder) as tools/build.lua assembles
-- it, loaded from its real TOC: Shared/<file> is the shared file of that
-- name (tools/standalones.lua), a file in the standalone's own folder
-- (Setup.lua) comes from there, and the rest from the module's folder.
-- opts as for T.addon. Returns the addon's namespace once loaded.
function T.loadStandalone(name, opts)
    local spec
    for _, s in ipairs(dofile("tools/standalones.lua")) do
        if s.name == name then spec = s end
    end
    assert(spec and spec.module, "no standalone build called " .. tostring(name))
    local fathomOnly = {}
    for _, f in ipairs(spec.fathomOnly or {}) do fathomOnly[f] = true end
    local o = {}
    for k, v in pairs(opts or {}) do o[k] = v end
    o.resolve = function(file)
        local base = file:match("^Shared/(.+)$")
        if base then
            for _, shared in ipairs(spec.shared or {}) do
                if shared:match("([^/]+)$") == base then return shared end
            end
            error(name .. ".toc lists " .. file .. " but tools/standalones.lua shares no such file")
        end
        assert(not fathomOnly[file], name .. ".toc lists the Fathom-only file " .. file)
        local own = io.open(name .. "/" .. file)
        if own then
            own:close()
            -- tools/build.lua refuses a file in both folders; so do we.
            local both = io.open(spec.module .. "/" .. file)
            if both then both:close() error(file .. " is in both " .. name .. "/ and " .. spec.module .. "/") end
            return name .. "/" .. file
        end
        return spec.module .. "/" .. file
    end
    return T.loadAddon(name, o)
end

-- The WoW Forever client's name API (interface 16001); call it after
-- T.reset. W.forever = true; UnitName and UnitFullName give the name and
-- the surname (W.player.surname, d.surname on a unit; value 2 is not a
-- realm); GetUnitName gives "Name Surname" (or the name) whatever
-- showServer is; GetRealmName and GetNormalizedRealmName give "";
-- GetBuildInfo and UnitGUID answer as Forever's. The next T.reset puts
-- the default client back; the three globals installed here are cleared like
-- any other global a suite sets (T.reset removes every global not in the base).
function T.installForever()
    local W = T.world
    W.forever = true
    _G.GetUnitName = function(u)
        local d = W.units[u] or (u == "player" and W.player)
        if not d then return nil end
        local secret = W.identitySecret and u ~= "player"
        local full = d.name
        if d.surname ~= nil and d.name ~= nil then full = d.name .. " " .. d.surname end
        return Secret.maybe(secret, full)
    end
    _G.GetRealmName = function() return "" end
    _G.GetNormalizedRealmName = function() return "" end
end

-- Game frames a module meets that only some suites need (each one changes
-- what Fathom's core builds, so they are not in every world):
-- A GameTooltip that records its owner and lines (T.tooltip.lines).
function T.installTooltip()
    local tip = newObject("GameTooltip", "GameTooltip", UIParent)
    tip.shown, tip.lines = false, {}
    tip.SetOwner = function(self, owner, anchor) self.owner, self.anchor, self.lines = owner, anchor, {} end
    tip.ClearLines = function(self) self.lines = {} end
    tip.SetText = function(self, text) self.lines = { text } end
    tip.AddLine = function(self, text) self.lines[#self.lines + 1] = text end
    tip.AddDoubleLine = function(self, l, r) self.lines[#self.lines + 1] = tostring(l) .. " | " .. tostring(r) end
    tip.Hide = function(self) self.shown, self.owner = false, nil end
    tip.IsOwned = function(self, f) return self.owner ~= nil and self.owner == f end
    tip.Text = function(self) return table.concat(self.lines, "\n") end
    T.widgetMethods(tip)
    T.tooltip = tip
    return tip
end

-- The game's tooltips as the modern client has them (for Fathom_Tooltip):
-- GameTooltip, ItemRefTooltip, ShoppingTooltip1 and 2, each with lines as
-- font strings named like the game's (GameTooltipTextLeft1, ...Right1),
-- its border (tip.NineSlice), GetUnit, GetItem and GetSpell, SetUnit
-- (as the game's data handler) and FadeOut (T.endFade ends it); the
-- health bar GameTooltipStatusBar (tip.StatusBar), whose own
-- OnValueChanged colours it green as the game's does;
-- GameTooltip_SetDefaultAnchor; TooltipDataProcessor with its post-calls
-- (Enum.TooltipDataType); and inspecting (NotifyInspect, CanInspect,
-- GetInspectSpecialization, C_PaperDollInfo.GetInspectItemLevel; asked
-- units in W.inspects, W.inspectCleared counts ClearInspectPlayer).
-- AddLine and AddDoubleLine refuse secret text from addon code.
--   T.tipUnit(unit, tip, opts)    fill a tooltip for a unit as the game does
--                                 (name, guild, level line; secret with the
--                                 unit's identity), run the post-calls, show
--   T.tipItem(id, tip, opts)      an item (opts.levelLine: the game's own
--                                 "Item Level" line; opts.secret: a secret
--                                 ID), post-calls, show
--   T.tipSpell(id, tip, aura)     a spell, or (aura) an aura's spell
--   T.tipLines(tip)               every line ("left | right"), "\n" between
--   T.tipLine(tip, i)             line i's left font string
--   T.inspectReady(unit)          INSPECT_READY for that unit's GUID
function T.installGameTooltips()
    local W = T.world
    W.inspects, W.inspectCleared = {}, 0
    local TYPES = { Item = 0, Spell = 1, Unit = 2, Corpse = 3, Object = 4, Currency = 5, BattlePet = 6, UnitAura = 7 }
    Enum.TooltipDataType = TYPES
    local post = {}
    _G.TooltipDataProcessor = {
        AllTypes = "ALL",
        AddTooltipPostCall = function(kind, fn)
            post[kind] = post[kind] or {}
            table.insert(post[kind], fn)
        end,
    }
    local function runPost(tip, kind, data)
        for _, fn in ipairs(post[kind] or {}) do fn(tip, data) end
        for _, fn in ipairs(post.ALL or {}) do fn(tip, data) end
    end
    local function make(name)
        local tip = newObject("GameTooltip", name, UIParent)
        tip.shown, tip.numLines = false, 0
        tip.NineSlice = newObject("Frame", nil, tip)
        local function line(i, side)
            local fs = _G[name .. "Text" .. side .. i]
            if not fs then
                -- The game's lines come from its templates (GameTooltipText).
                fs = newObject("FontString", name .. "Text" .. side .. i, tip)
                fs.template = "GameTooltipText"
            end
            return fs
        end
        -- The game's own code writing a line (secrets allowed).
        tip.gameLine = function(self, left, right, r, g, b)
            self.numLines = self.numLines + 1
            local fs = line(self.numLines, "Left")
            fs:SetText(left)
            fs:SetTextColor(r or 1, g or 1, b or 1)
            line(self.numLines, "Right"):SetText(right)
        end
        tip.SetOwner = function(self, owner, anchor)
            self.owner, self.anchor, self.points, self.fading = owner, anchor, {}, nil
            self:ClearLines()
        end
        -- A forbidden tooltip (the game's protected UI) refuses addon code.
        tip.GetOwner = function(self)
            assert(not self.forbidden, "GetOwner() on a forbidden tooltip")
            return self.owner
        end
        -- Changes how the tooltip is anchored without clearing it.
        tip.SetAnchorType = function(self, anchor) self.anchor = anchor end
        tip.ClearLines = function(self)
            for i = 1, self.numLines do
                line(i, "Left"):SetText(nil)
                line(i, "Right"):SetText(nil)
            end
            self.numLines, self.unit, self.item, self.spell = 0, nil, nil, nil
            if self.scripts.OnTooltipCleared then scriptCall(self.scripts.OnTooltipCleared, self) end
        end
        tip.NumLines = function(self) return self.numLines end
        tip.AddLine = function(self, text, r, g, b)
            assert(not Secret.is(text), "GameTooltip:AddLine() given a secret by addon code")
            self:gameLine(text, nil, r, g, b)
        end
        tip.AddDoubleLine = function(self, left, right, lr, lg, lb)
            assert(not Secret.is(left) and not Secret.is(right), "GameTooltip:AddDoubleLine() given a secret by addon code")
            self:gameLine(left, right, lr, lg, lb)
        end
        tip.GetUnit = function(self)
            if not self.unit then return nil end
            return _G.UnitName(self.unit), self.unit
        end
        tip.GetItem = function(self)
            if not self.item then return nil end
            return "Item" .. self.item, ("|cffffffff|Hitem:%d::::::::60:::::|h[Item%d]|h|r"):format(self.item, self.item), self.item
        end
        tip.GetSpell = function(self)
            if not self.spell then return nil end
            return "Spell" .. self.spell, self.spell
        end
        tip.IsForbidden = function(self) return self.forbidden == true end
        -- As the game's data handler (TooltipDataHandlerMixin's
        -- InternalProcessInfo): no data hides the tooltip and answers
        -- false; otherwise the lines, the post-calls, then Show. Counted
        -- in tip.setUnits.
        tip.SetUnit = function(self, u)
            self.setUnits = (self.setUnits or 0) + 1
            if not (W.units[u] or u == "player") then
                self:Hide()
                return false
            end
            T.tipUnit(u, self)
            return true
        end
        -- As the game: FadeOut leaves it shown and owned while it fades
        -- (tip.fading); T.endFade(tip) is the fade ending, which hides it.
        -- SetOwner (a new tooltip) stops the fade.
        tip.FadeOut = function(self) self.fading = true end
        return T.widgetMethods(tip)
    end
    local game = make("GameTooltip")
    make("ItemRefTooltip")
    make("ShoppingTooltip1")
    make("ShoppingTooltip2")
    local bar = newObject("StatusBar", "GameTooltipStatusBar", game)
    game.StatusBar = bar
    bar:GetStatusBarTexture():SetTexture("Interface\\TargetingFrame\\UI-StatusBar")
    bar:SetStatusBarColor(0, 1, 0)
    bar.scripts.OnValueChanged = function(self) self:SetStatusBarColor(0, 1, 0) end
    _G.GameTooltip_SetDefaultAnchor = function(tip, parent)
        tip:SetOwner(parent, "ANCHOR_NONE")
        tip:SetPoint("BOTTOMRIGHT", UIParent, "BOTTOMRIGHT", -95, 110)
    end

    -- Units: d.specID and d.itemLevel (what an inspect tells); d.inRange
    -- false: too far to inspect. W.specNames by spec ID.
    _G.NotifyInspect = function(u) W.inspects[#W.inspects + 1] = u end
    _G.CanInspect = function(u)
        local d = W.units[u]
        return d ~= nil and d.isPlayer == true and d.inRange ~= false
    end
    _G.ClearInspectPlayer = function() W.inspectCleared = W.inspectCleared + 1 end
    _G.GetInspectSpecialization = function(u) local d = W.units[u] return d and d.specID or 0 end
    _G.GetSpecializationInfoByID = function(id) return id, W.specNames[id] or ("Spec" .. tostring(id)) end
    _G.C_PaperDollInfo = { GetInspectItemLevel = function(u) local d = W.units[u] return d and d.itemLevel or 0 end }
    _G.GetAverageItemLevel = function() return W.player.itemLevel or 0, W.player.itemLevel or 0 end
    _G.GetCreatureDifficultyColor = function(level)
        local mine = W.player.level or 60
        if level >= mine + 5 then return { r = 1, g = 0.1, b = 0.1 } end
        if level <= mine - 10 then return { r = 0.5, g = 0.5, b = 0.5 } end
        return { r = 1, g = 1, b = 0 }
    end
    _G.LEVEL, _G.ITEM_LEVEL = "Level", "Item Level %d"

    -- opts.guildLine: the guild line's text as the game writes it (a realm
    -- after a dash); opts.secretLines: the game's lines are secret though
    -- the unit's identity isn't.
    function T.tipUnit(u, tip, opts)
        tip = tip or game
        opts = opts or {}
        tip:ClearLines()
        tip.unit = u
        local d = W.units[u] or (u == "player" and W.player)
        local secret = (W.identitySecret and u ~= "player") or opts.secretLines
        local function s(v) return Secret.maybe(secret, v) end
        tip:gameLine(s(d.name))
        if d.guild then tip:gameLine(s(opts.guildLine or d.guild)) end
        if _G.UnitIsPlayer(u) then
            tip:gameLine(s(("Level %d %s %s (Player)"):format(d.level or 60, d.race or "Human", d.className or d.class or "")))
        else
            tip:gameLine(s(("Level %d %s"):format(d.level or 60, d.creatureType or "")))
        end
        -- With the game's colour-blind mode on, the client adds a
        -- creature's reaction in words (its standing label, in the
        -- client's language; secret with the unit's identity).
        if _G.GetCVarBool("colorblindMode") and not _G.UnitIsPlayer(u) then
            local reaction = d.reaction or 4
            local words = { "Hated", "Hostile", "Unfriendly", "Neutral", "Friendly", "Honored", "Revered", "Exalted" }
            tip:gameLine(s(_G["FACTION_STANDING_LABEL" .. reaction] or words[reaction]))
        end
        -- opts.lines: more lines the game wrote (its own words).
        for _, l in ipairs(opts.lines or {}) do tip:gameLine(s(l)) end
        runPost(tip, TYPES.Unit, { type = TYPES.Unit, guid = _G.UnitGUID(u) })
        tip:Show()
        bar:SetValue(_G.UnitHealth(u))
        scriptCall(bar.scripts.OnValueChanged, bar)
    end
    function T.tipItem(id, tip, opts)
        tip = tip or game
        tip:ClearLines()
        tip.item = id
        tip:gameLine("Item" .. id)
        if opts and opts.levelLine then tip:gameLine(("Item Level %d"):format(opts.levelLine)) end
        runPost(tip, TYPES.Item, { type = TYPES.Item, id = Secret.maybe(opts and opts.secret, id) })
        tip:Show()
    end
    function T.tipSpell(id, tip, aura)
        tip = tip or game
        tip:ClearLines()
        tip.spell = id
        tip:gameLine("Spell" .. id)
        local kind = aura and TYPES.UnitAura or TYPES.Spell
        runPost(tip, kind, { type = kind, id = Secret.maybe(W.aurasSecret and aura, id) })
        tip:Show()
    end
    function T.endFade(tip)
        tip = tip or game
        if tip.fading then
            tip.fading = nil
            tip:Hide()
        end
    end
    function T.tipLine(tip, i) return _G[tip:GetName() .. "TextLeft" .. i] end
    function T.tipLines(tip)
        tip = tip or game
        local out = {}
        for i = 1, tip.numLines do
            local l = Secret.reveal(T.tipLine(tip, i).text)
            local r = Secret.reveal(_G[tip:GetName() .. "TextRight" .. i].text)
            out[#out + 1] = tostring(l) .. (r and (" | " .. tostring(r)) or "")
        end
        return table.concat(out, "\n")
    end
    function T.inspectReady(u)
        T.fire("INSPECT_READY", _G.UnitGUID(u))
    end
    return game
end

-- The minimap: 140 px wide, centred at (1000, 600); the cursor is at
-- W.cursorPos ({ x, y }). It records its mask (m.mask) and zoom (m.zoom,
-- of m.zoomLevels).
function T.installMinimap()
    local m = newObject("Frame", "Minimap", UIParent)
    m:SetSize(140, 140)
    m.left, m.bottom = 930, 530
    m.zoom, m.zoomLevels = 0, 6
    m.SetMaskTexture = function(self, file) self.mask = file end
    m.SetZoom = function(self, z) self.zoom = z end
    m.GetZoom = function(self) return self.zoom end
    m.GetZoomLevels = function(self) return self.zoomLevels end
    T.widgetMethods(m)
    T.world.cursorPos = { 0, 0 }
    _G.GetCursorPosition = function() return T.world.cursorPos[1], T.world.cursorPos[2] end
    return m
end

-- XP and the watched faction (Fathom_DataBars). T.world.xp = { cur, max,
-- rested (nil when none), maxLevel }; the player's level is
-- T.world.player.level, XP gain off is T.world.xpDisabled and resting
-- T.world.resting (as for Larder). T.world.watched is the watched faction
-- (nil when none) as C_Reputation.GetWatchedFactionData gives it:
-- { name, factionID, reaction, currentReactionThreshold,
-- nextReactionThreshold, currentStanding }. T.world.paragon[factionID] =
-- { value, threshold, rewardPending, tooLow } and T.world.renown[factionID] =
-- { renownLevel, renownReputationEarned, renownLevelThreshold, maxed }.
-- T.world.friendship[factionID] = { reaction = "Good Friend", ... } makes
-- it a friendship faction: C_GossipInfo.GetFriendshipReputation gives a
-- FriendshipReputationInfo (live GossipInfoDocumentation.lua) with its
-- friendshipFactionID, and one with friendshipFactionID 0 for any other.
-- Honor: see installDataBars.
-- opts.classic: no C_Reputation, only GetWatchedFactionInfo (older
-- clients); opts.bare: none of the XP or reputation calls (not even
-- IsXPUserDisabled or the level cap).
function T.installDataBars(opts)
    opts = opts or {}
    local W = T.world
    W.xp = { cur = 1200, max = 4000, rested = nil, maxLevel = 60 }
    W.paragon, W.renown, W.friendship = {}, {}, {}
    -- Honor (5.9): W.progression[2800] is WoW Forever's PvP rank
    -- (MajorFactionProgressionInfo: renownLevel, renownReputationEarned,
    -- renownLevelThreshold, maxLevel, currentWeekProgressiveMaxLevel,
    -- previousWeekProgressiveMaxLevel, weekNumber); W.honorLevel = { level,
    -- cur, max } the live honor level; W.faction ("Alliance" or "Horde")
    -- and W.sex (2 male, 3 female) for the rank's title.
    W.progression, W.honorLevel, W.faction, W.sex = {}, nil, "Alliance", 2
    if opts.bare then
        _G.IsXPUserDisabled, _G.GetMaxLevelForPlayerExpansion, _G.IsResting = nil, nil, nil
        return
    end
    _G.UnitXP = function(u) assert(u == "player") return W.xp.cur end
    _G.UnitXPMax = function(u) assert(u == "player") return W.xp.max end
    _G.GetXPExhaustion = function() return W.xp.rested end
    _G.GetMaxLevelForPlayerExpansion = function() return W.xp.maxLevel end
    _G.GetWatchedFactionInfo = function()
        local f = W.watched
        if not f then return nil end
        return f.name, f.reaction, f.currentReactionThreshold, f.nextReactionThreshold, f.currentStanding, f.factionID
    end
    if opts.classic then return end
    -- The quest log (forever QuestLogDocumentation.lua): W.quests holds
    -- entries { header = true } or { id, xp, complete, ready, failed,
    -- hidden, task, bounty }; GetInfo gives a QuestInfo for each, GetQuestLogRewardXP
    -- the total XP (and the base XP) for a quest in the log, else 0.
    -- W.questCalls counts GetInfo calls.
    W.quests, W.questCalls = {}, 0
    local function byID(id)
        for _, q in ipairs(W.quests) do if q.id == id and not q.header then return q end end
    end
    _G.C_QuestLog = {
        GetNumQuestLogEntries = function()
            local n = 0
            for _, q in ipairs(W.quests) do if not q.header then n = n + 1 end end
            return #W.quests, n
        end,
        GetInfo = function(i)
            W.questCalls = W.questCalls + 1
            local q = W.quests[i]
            if not q then return nil end
            return { title = q.title or "Quest", questLogIndex = i, questID = q.header and 0 or q.id, level = 10,
                isHeader = q.header == true, isHidden = q.hidden == true, isTask = q.task == true,
                isBounty = q.bounty == true, isCollapsed = false, isOnMap = false }
        end,
        IsComplete = function(id)
            local q = byID(id)
            return q ~= nil and q.complete == true
        end,
        IsFailed = function(id)
            local q = byID(id)
            return q ~= nil and q.failed == true
        end,
        ReadyForTurnIn = function(id)
            local q = byID(id)
            if not q then return nil end
            return q.ready == true
        end,
    }
    _G.GetQuestLogRewardXP = function(id)
        local q = byID(id)
        local v = q and q.xp or 0
        return v, v
    end
    _G.C_Reputation = {
        GetWatchedFactionData = function() return W.watched end,
        IsFactionParagon = function(id) return W.paragon[id] ~= nil end,
        GetFactionParagonInfo = function(id)
            local p = W.paragon[id]
            if not p then return nil end
            return p.value, p.threshold, 123, p.rewardPending, p.tooLow == true
        end,
        IsMajorFaction = function(id) return W.renown[id] ~= nil end,
    }
    _G.C_GossipInfo = {
        GetFriendshipReputation = function(id)
            local f = W.friendship[id]
            if not f then
                return { friendshipFactionID = 0, standing = 0, maxRep = 0, text = "", texture = 0, reaction = "",
                    reactionThreshold = 0 }
            end
            return { friendshipFactionID = id, standing = f.standing or 0, maxRep = f.maxRep or 0, name = f.name,
                text = f.text or "", texture = 0, reaction = f.reaction, reactionThreshold = f.reactionThreshold or 0,
                nextThreshold = f.nextThreshold }
        end,
    }
    _G.C_MajorFactions = {
        GetMajorFactionData = function(id) return W.renown[id] end,
        HasMaximumRenown = function(id) return W.renown[id] ~= nil and W.renown[id].maxed == true end,
        -- MajorFactionProgressionInfo (forever MajorFactionsDocumentation.lua).
        GetMajorFactionProgressionInfo = function(id)
            assert(type(id) == "number", "GetMajorFactionProgressionInfo needs a faction ID")
            return W.progression[id]
        end,
    }
    _G.UnitHonor = function(u) assert(u == "player") return W.honorLevel and W.honorLevel.cur end
    _G.UnitHonorMax = function(u) assert(u == "player") return W.honorLevel and W.honorLevel.max end
    _G.UnitHonorLevel = function(u) assert(u == "player") return W.honorLevel and W.honorLevel.level end
    _G.UnitFactionGroup = function(u) assert(u == "player") return W.faction, W.faction end
    _G.UnitSex = function(u) assert(u == "player") return W.sex end
    _G.Enum = _G.Enum or {}
    _G.Enum.PvPRanks = { RankNone = 0, Rank_1 = 5, Rank_14 = 18 }
    _G.PVP_RANK_0_NAME = "No Rank"
    -- GetText(token, gender): the gendered string where there is one
    -- (token .. "_FEMALE" for gender 3), else the token's own; nil for a
    -- token with none.
    _G.GetText = function(token, gender)
        if gender == 3 and _G[token .. "_FEMALE"] then return _G[token .. "_FEMALE"] end
        return _G[token]
    end
end

-- The game's quest tracker (Fathom_Skins), built as the game's templates
-- build it on 12.x (live). Modern (the default): ObjectiveTrackerFrame
-- (level 5) with a Header (Background, Text, MinimizeButton, AddAnim,
-- HeaderOpenAnim) and two modules in .modules, QuestObjectiveTracker and
-- BonusObjectiveTracker; each module has a Header and a ContentsFrame.
--
-- Fonts: headers' text follows the font object ObjectiveTrackerHeaderFont,
-- quest titles and lines ObjectiveTrackerLineFont, bar labels the shared
-- GameFontHighlightMedium (SetFontObject; the strings follow their object
-- until given a font of their own). ObjectiveTrackerManager:SetTextSize(n)
-- gives the two tracker objects ObjectiveTrackerFont<n> (and n + 2 for
-- headers), as the game's text size setting does, then UpdateAll().
--
-- Updates, as the game runs them: tracker:Update(dirty) calls each
-- module's own Update through the module (module:Update(height, dirty));
-- a module lays out T.world.quests[key] inside T.secure (the game's own
-- code). T.tracker.dirty() is the container's dirty update: a closure of
-- the tracker's Update made at install (as the container's OnLoad makes
-- with GenerateClosure), so a hook put on ObjectiveTrackerFrame:Update
-- later never sees it. ObjectiveTrackerManager:UpdateAll() goes through
-- tracker:Update. T.tracker.addModule(key, globalName, title) makes a
-- module and adds it with tracker:AddModule.
--
-- Per quest { id, title, objectives = { text, ... }, progress = percent?,
-- timer = true?, item = true? }: a block with HeaderText and a line (Text,
-- Dash) per objective, the lines parented to the block; a progress bar
-- (Bar: BorderLeft, BorderRight, BorderMid, an unnamed dark BACKGROUND
-- backing, Label; in the bonus module the bonus bar's art instead: BarBG,
-- BarFrame, IconBG, an Icon in BACKGROUND, and BarGlow, Sheen and
-- Starburst at alpha 0); a timer bar (Label on the holder, an atlas fill);
-- and a quest item button (placed and shown by the game in combat too; on
-- live QuestObjectiveItemButtonTemplate is a plain Button, neither secure
-- nor protected; opts.secureItem makes it a protected frame, the stricter
-- case the skin's combat checks use). As on live, bars and item buttons come from the module
-- (parented to its ContentsFrame) and are anchored to their block
-- (opts.barsInBlock: bars parented to the block instead). With
-- T.implicitProtection the item button anchored to its block makes the
-- block implicitly protected, and the ContentsFrame holding it, the module
-- and the tracker too. Frames are pooled per quest.
--
-- Where it lives (live: Blizzard_ManagedFrameSystem ManagedFrameSystem.lua
-- and .xml, Blizzard_EditMode EditModeSystemTemplates.lua,
-- Blizzard_ObjectiveTrackerContainer.lua): a right managed frame,
-- parented to RightManagedFrameContainer while in its default Edit Mode
-- position. Its OnShow and OnHide are the game's (T.gameScript: they run
-- only when its visibility changes, in the security of whatever changed
-- it): OnShow adds it to the container (UpdateFrame reparents it there
-- through tracker:SetParent) and runs UpdateHeight; OnHide removes it,
-- and the removal runs UpdateHeight. UpdateHeight in the default position
-- takes its parent's height plus its y offset (at least 20); a new height
-- marks it dirty. T.tracker.tainted lists the game's managed-frame and
-- tracker calls that ran from addon code. T.tracker.manage(): the
-- container's UpdateManagedFrames (only frames in it).
-- T.tracker.applyLayout(default): an Edit Mode layout applied, the
-- tracker in its default place (back into the container) or moved
-- (BreakFromFrameManager: SetParent(UIParent) and the layout's anchor).
-- The tracker shows itself after an update while any module has
-- something and it has room (its height less topModulePadding), and
-- hides otherwise.
--
-- T.tracker.frames lists every frame and region the game made, and
-- T.tracker.keys[f] the fields it gave each one. opts.classic:
-- QuestWatchFrame, QuestWatchLine1 to 30 (following GameFontNormalSmall)
-- and the global QuestWatch_Update instead. opts.noList: the tracker has
-- no .modules (the skin finds the modules by name). opts.secureItem: above.
function T.installObjectiveTracker(opts)
    opts = opts or {}
    local W = T.world
    W.quests = W.quests or { quest = {}, bonus = {} }
    local GAME_FONT = "Fonts\\FRIZQT__.TTF"
    local made = { frames = {}, keys = {} }
    T.tracker = made
    local kit = T.mockKit(made)
    local game, sealed = kit.game, kit.sealed
    -- The tracker's own font objects (Blizzard_ObjectiveTracker, not the
    -- shared fonts), with a size; the rest as live has them.
    local function fontObject(name, size)
        return kit.fontObject(name, not T.FONTS[name] and { GAME_FONT, size, "", { 1, 0.82, 0, 1 } } or nil)
    end
    for _, size in ipairs({ 12, 14, 16, 18 }) do fontObject("ObjectiveTrackerFont" .. size, size) end
    fontObject("GameFontHighlightMedium")
    fontObject("GameFontNormalSmall")
    -- A font string following a font object (or, with size, a font of
    -- its own).
    local function text(parent, object, name, size)
        local fs = game(newObject("FontString", name, parent))
        fs.textColor, fs.layer = { 1, 0.82, 0, 1 }, "ARTWORK"
        if size then fs.font = { GAME_FONT, size, "" } else fs:SetFontObject(object) end
        return sealed(fs)
    end
    local function texture(parent, layer, alpha)
        local t = game(newObject("Texture", nil, parent))
        t.layer = layer
        if alpha then t.alpha = alpha end
        return sealed(t)
    end
    if opts.classic then
        local f = game(newObject("Frame", "QuestWatchFrame", UIParent))
        sealed(f)
        _G.MAX_QUESTWATCH_LINES = 30
        for i = 1, 30 do text(f, _G.GameFontNormalSmall, "QuestWatchLine" .. i) end
        _G.QuestWatch_Update = function()
            T.secure(function()
                local i = 0
                for _, q in ipairs(W.quests.quest) do
                    i = i + 1
                    _G["QuestWatchLine" .. i]:SetText(q.title)
                    for _, o in ipairs(q.objectives or {}) do
                        i = i + 1
                        _G["QuestWatchLine" .. i]:SetText(" - " .. o)
                    end
                end
            end)
        end
        made.tracker = f
        return f
    end

    local lineFont = fontObject("ObjectiveTrackerLineFont")
    local headerFont = fontObject("ObjectiveTrackerHeaderFont")
    lineFont:SetFontObject("ObjectiveTrackerFont12")
    headerFont:SetFontObject("ObjectiveTrackerFont14")

    local function header(parent, level)
        local h = game(newObject("Frame", nil, parent))
        h.level = level
        h.Background = texture(h, "BACKGROUND")
        h.Background.atlas = "ui-questtracker-primary-objective-header"
        h.Text = text(h, headerFont)
        h.MinimizeButton = sealed(game(newObject("Button", nil, h)))
        h.AddAnim = sealed(game(newObject("AnimationGroup", nil, h)))
        return sealed(h)
    end
    -- kind: "plain" (the shared template), "bonus" (bonus and scenario
    -- bars' art) or "timer" (label on the holder, an atlas fill).
    local function newBar(holder, level, kind)
        local b = game(newObject("StatusBar", nil, holder))
        b.level = level
        b:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
        if kind == "timer" then b:GetStatusBarTexture():SetAtlas("UI-Frame-Bar-Fill-Blue") end
        b:SetStatusBarColor(0.26, 0.42, 1)
        game(b:GetStatusBarTexture()).layer = "BACKGROUND"
        sealed(b:GetStatusBarTexture())
        made.backings = made.backings or {}
        if kind == "bonus" then
            b.BarBG = texture(b, "BACKGROUND")
            b.BarBG:SetColorTexture(0.04, 0.07, 0.18)
            made.backings[b] = b.BarBG
            b.Icon = texture(b, "BACKGROUND")
            b.BarFrame = texture(b, "ARTWORK")
            b.IconBG = texture(b, "ARTWORK")
            b.BarFrame2 = texture(b, "ARTWORK", 0)
            b.BarFrame3 = texture(b, "ARTWORK", 0)
            b.BarGlow = texture(b, "OVERLAY", 0)
            b.Sheen = texture(b, "OVERLAY", 0)
            b.Starburst = texture(b, "OVERLAY", 0)
        else
            local backing = texture(b, "BACKGROUND")
            backing:SetColorTexture(0.04, 0.07, 0.18)
            made.backings[b] = backing
            for _, k in ipairs({ "BorderLeft", "BorderRight", "BorderMid" }) do b[k] = texture(b, "ARTWORK") end
        end
        if kind == "timer" then
            holder.Label = text(holder, _G.GameFontHighlightMedium)
        else
            b.Label = text(b, _G.GameFontHighlightMedium)
        end
        holder.Bar = sealed(b)
        return b
    end

    -- What the game's managed-frame and tracker code did while addon code
    -- was running (the client runs a game script in the security of
    -- whatever caused it): each is a tainted write or call, by name.
    made.tainted = {}
    local function touch(what)
        if not T.isSecure() then made.tainted[#made.tainted + 1] = what end
    end

    -- RightManagedFrameContainer (Blizzard_ManagedFrameSystem,
    -- Shared/ManagedFrameSystem.lua, ManagedFrameContainerMixin; the
    -- global RightManagedFrameTemplate's layoutParent names): a frame shown
    -- in its default Edit Mode position is laid out in it. AddManagedFrame
    -- returns at once for a frame with ignoreFramePositionManager, out of
    -- its default position or not shown; else it writes showingFrames and
    -- runs UpdateFrame (ClearAllPoints, SetParent through the frame's own
    -- method, Layout, and the tracker's UpdateHeight for a right managed
    -- frame). RemoveManagedFrame returns at once for a frame not in
    -- showingFrames; else it clears it, runs the tracker's UpdateHeight
    -- and lays the container out.
    local container = _G.RightManagedFrameContainer
    if type(container) ~= "table" then
        container = game(newObject("Frame", "RightManagedFrameContainer", UIParent))
        container.height = 700
        container.showingFrames = {}
        container.UpdateFrame = function(self, frame)
            touch("UpdateFrame")
            frame:ClearAllPoints()
            frame:SetParent(self)
            frame:SetPoint("TOPRIGHT", self, "TOPRIGHT", 0, -10) -- Layout
            if frame.isRightManagedFrame and _G.ObjectiveTrackerFrame then _G.ObjectiveTrackerFrame:UpdateHeight() end
        end
        container.AddManagedFrame = function(self, frame)
            if frame.ignoreFramePositionManager then return end
            if frame.IsInDefaultPosition and not frame:IsInDefaultPosition() then return end
            if not frame:IsShown() then return end
            touch("AddManagedFrame")
            self.showingFrames[frame] = frame
            self:UpdateFrame(frame)
        end
        container.RemoveManagedFrame = function(self, frame)
            if not self.showingFrames[frame] then return end
            touch("RemoveManagedFrame")
            self.showingFrames[frame] = nil
            if _G.ObjectiveTrackerFrame then _G.ObjectiveTrackerFrame:UpdateHeight() end
        end
        -- Run by the game on many changes (action bars, vehicles, the
        -- Edit Mode layout), in combat too: only the frames in it.
        container.UpdateManagedFrames = function(self)
            for _, frame in pairs(self.showingFrames) do self:UpdateFrame(frame) end
        end
        sealed(container)
    end
    made.container = container

    -- ObjectiveTrackerFrame (Blizzard_ObjectiveTracker.xml) inherits
    -- RightManagedFrameTemplate (isRightManagedFrame, layoutParent
    -- RightManagedFrameContainer, ManagedFrameMixin's OnShow and OnHide),
    -- EditModeObjectiveTrackerSystemTemplate and
    -- ObjectiveTrackerContainerTemplate (topModulePadding 38).
    local tracker = game(newObject("Frame", "ObjectiveTrackerFrame", UIParent))
    tracker.level = 5
    tracker.isRightManagedFrame = true
    tracker.layoutParent = container
    tracker.topModulePadding = 38
    tracker.ignoreFramePositionManager = false -- nil in the game; a key here so the game's writes aren't counted as Fathom's
    tracker.systemInfo = { isInDefaultPosition = true }
    tracker.IsInDefaultPosition = function(self) return self.systemInfo.isInDefaultPosition end
    -- ObjectiveTrackerContainerMixin:UpdateHeight: in the default position
    -- its parent's height plus its first point's y offset, at least 20;
    -- moved, Edit Mode's height (800 here). A new height runs
    -- OnSizeChanged, which marks the tracker dirty (made.dirtyMarked; the
    -- game's next frame runs the dirty update).
    made.dirtyMarked = 0
    tracker.UpdateHeight = function(self)
        touch("UpdateHeight")
        local h
        if not self:IsInDefaultPosition() then
            h = 800
        else
            local _, _, _, _, y = self:GetPoint(1)
            if not y then return end
            h = math.max((self:GetParent():GetHeight() or 0) + y, 20)
        end
        if h ~= self:GetHeight() then
            self:SetHeight(h)
            touch("MarkDirty") -- OnSizeChanged
            made.dirtyMarked = made.dirtyMarked + 1
        end
    end
    -- The client's OnShow and OnHide from the templates, as game scripts:
    -- ObjectiveTrackerContainerMixin:OnShow (ManagedFrameMixin.OnShow,
    -- then UpdateHeight) and ManagedFrameMixin:OnHide.
    T.gameScript(tracker, "OnShow", function(self)
        self.layoutParent:AddManagedFrame(self)
        self:UpdateHeight()
    end)
    T.gameScript(tracker, "OnHide", function(self) self.layoutParent:RemoveManagedFrame(self) end)
    -- EditModeSystemMixin:UpdateSystem -> ApplySystemAnchor: in the
    -- default position back into the container (AddManagedFrame); moved,
    -- BreakFromFrameManager: out of it and SetParent(UIParent), then the
    -- saved anchor. Edit Mode can't be opened in combat.
    made.applyLayout = function(default)
        T.secure(function()
            tracker.systemInfo = { isInDefaultPosition = default }
            if default then
                tracker.ignoreFramePositionManager = nil
                container:AddManagedFrame(tracker)
            else
                tracker.ignoreFramePositionManager = true
                container:RemoveManagedFrame(tracker)
                tracker:SetParent(UIParent)
                tracker:ClearAllPoints()
                tracker:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -100, -200)
            end
        end)
    end
    made.manage = function() T.secure(function() container:UpdateManagedFrames() end) end
    tracker.Header = header(tracker, 6)
    tracker.Header.HeaderOpenAnim = sealed(game(newObject("AnimationGroup", nil, tracker.Header)))
    made.keys[tracker.Header].HeaderOpenAnim = true
    tracker.NineSlice = sealed(game(newObject("Frame", nil, tracker)))
    local modules = {}
    local function newModule(key, globalName, title)
        local m = game(newObject("Frame", globalName, tracker))
        m.level = 6
        m.Header = header(m, 7)
        m.Header.Text:SetText(title)
        m.ContentsFrame = game(newObject("Frame", nil, m))
        m.ContentsFrame.level = 7
        sealed(m.ContentsFrame)
        local pool = {} -- [quest id] = { block, lines = {}, bar, timer, item }
        -- What a module acquires (bars, item buttons) is parented to its
        -- ContentsFrame and anchored to the block.
        local function acquire(kind, p)
            local parent = (opts.barsInBlock and kind ~= "Button") and p.block or m.ContentsFrame
            local f = game(newObject(kind, nil, parent))
            f.level = 8
            return f
        end
        local function layout(self)
            for _, p in pairs(pool) do
                p.block:Hide()
                if p.bar then p.bar:Hide() end
                if p.timer then p.timer:Hide() end
                if p.item then p.item:Hide() end
            end
            for _, q in ipairs(W.quests[key] or {}) do
                local p = pool[q.id]
                if not p then
                    local block = game(newObject("Frame", nil, self.ContentsFrame))
                    block.level = 8
                    block.HeaderText = text(block, lineFont)
                    sealed(block)
                    p = { block = block, lines = {} }
                    pool[q.id] = p
                end
                p.block:Show()
                p.block.HeaderText:SetText(q.title)
                for i, o in ipairs(q.objectives or {}) do
                    local line = p.lines[i]
                    if not line then
                        line = game(newObject("Frame", nil, p.block))
                        line.Dash = text(line, lineFont)
                        line.Text = text(line, lineFont)
                        sealed(line)
                        p.lines[i] = line
                    end
                    line.Dash:SetText("-")
                    line.Text:SetText(o)
                end
                if q.progress then
                    if not p.bar then
                        p.bar = acquire("Frame", p)
                        newBar(p.bar, 9, key == "bonus" and "bonus" or "plain")
                        sealed(p.bar)
                    end
                    p.bar:ClearAllPoints()
                    p.bar:SetPoint("TOPLEFT", p.block, "BOTTOMLEFT")
                    p.bar:Show()
                    p.bar.Bar:SetValue(q.progress)
                    p.bar.Bar.Label:SetText(q.progress .. "%")
                end
                if q.timer then
                    if not p.timer then
                        p.timer = acquire("Frame", p)
                        newBar(p.timer, 9, "timer")
                        sealed(p.timer)
                    end
                    p.timer:ClearAllPoints()
                    p.timer:SetPoint("TOPLEFT", p.block, "BOTTOMLEFT")
                    p.timer:Show()
                end
                if q.item then
                    if not p.item then
                        p.item = acquire("Button", p)
                        p.item.protected = opts.secureItem == true
                        p.item.template = "QuestObjectiveItemButtonTemplate"
                        p.item.Text = text(p.item, nil, nil, 10) -- a count, on a protected frame
                        sealed(p.item)
                    end
                    p.item:ClearAllPoints()
                    p.item:SetPoint("TOPRIGHT", p.block, "TOPRIGHT")
                    p.item:Show()
                end
            end
        end
        m.Update = function(self) T.secure(layout, self) end
        sealed(m)
        return m
    end
    for _, spec in ipairs({ { "quest", "QuestObjectiveTracker", "Quests" }, { "bonus", "BonusObjectiveTracker", "Bonus Objectives" } }) do
        modules[#modules + 1] = newModule(spec[1], spec[2], spec[3])
    end
    if not opts.noList then tracker.modules = modules end
    -- The container calls each module's Update through the module.
    -- Then shows itself while any module has something, else hides
    -- (ObjectiveTrackerContainerMixin:Update; shown in Edit Mode too).
    -- With no height left under the header (GetAvailableHeight, its height
    -- less topModulePadding) no module has room, so it hides.
    tracker.Update = function(self, dirtyUpdate)
        local room = self:GetHeight() - self.topModulePadding > 0
        if room then
            for _, m in ipairs(modules) do m:Update(600, dirtyUpdate) end
        end
        local any = false
        for _, list in pairs(W.quests) do if next(list) then any = true end end
        T.secure(function() if any and room then self:Show() else self:Hide() end end)
        return self
    end
    tracker.AddModule = function(_, m)
        for _, have in ipairs(modules) do if have == m then return end end
        modules[#modules + 1] = m
    end
    sealed(tracker)
    -- Shown at load: into the container (its OnShow).
    T.secure(function()
        container:AddManagedFrame(tracker)
        tracker:UpdateHeight()
    end)
    -- The container's dirty method, made at load from its own Update.
    local original = tracker.Update
    made.dirty = function() original(tracker, true) end
    made.addModule = function(key, globalName, title)
        local m = newModule(key, globalName, title)
        tracker:AddModule(m)
        return m
    end
    _G.ObjectiveTrackerManager = {
        UpdateAll = function() tracker:Update() end,
        SetTextSize = function(self, size)
            lineFont:SetFontObject("ObjectiveTrackerFont" .. size)
            headerFont:SetFontObject("ObjectiveTrackerFont" .. (size + 2))
            self:UpdateAll()
        end,
    }
    made.tracker = tracker
    made.modules = modules
    made.lineFont, made.headerFont = lineFont, headerFont
    return tracker
end

-- The game's micro menu and bag bar (Fathom_DataBars, 4.4), as the 12.x
-- client builds them (Gethe/wow-ui-source, live: Blizzard_MicroMenu
-- MicroMenuContainer.lua and MainMenuBarMicroButtons, BagsBar.lua,
-- OverrideActionBar.lua, Blizzard_PetBattleUI, ActionBarController.lua):
--   * MicroMenuContainer holds MicroMenu, a GridLayoutFrame. At load
--     MicroMenu:InitializeButtons adds each micro button whose game rule
--     is off (C_GameRules.IsGameRuleActive): a layoutIndex and
--     SetParent(MicroMenu). A button a rule keeps out has no parent.
--   * MicroMenu:Layout lays out its own children that have a layoutIndex
--     and are shown, in that order, only when they changed (or one has no
--     anchor), and then writes its layout fields; a run from addon code is
--     counted in W.taintedMenuLayouts.
--   * MicroMenuContainer:Layout runs MicroMenu:Layout while MicroMenu is
--     its child. Every micro button's OnShow and OnHide run it, also when
--     a parent's change or a move makes the button show or hide.
--   * MicroMenu:OverrideMicroMenuPosition(parent, ...) moves the whole menu
--     (MicroMenu:SetParent) and lays it out; MicroMenu:ResetMicroMenuPosition
--     moves it back and the container lays it out.
--   * T.enterVehicle / T.leaveVehicle: OverrideActionBar shows and borrows
--     the menu (its OnShow), and on leaving ValidateActionBarTransition
--     resets it while the bar shows, then the bar hides.
--   * T.startPetBattle / T.endPetBattle: the pet battle frame's
--     MicroButtonFrame borrows the menu as it shows; at the end the frame
--     hides and nothing resets the menu (12.x has no reset there);
--     T.endPetBattle({ reset = true }) resets it as the vehicle bar does.
--   * QueueStatusButton (the queue status eye, QueueStatusFrame.xml) is a
--     child of MicroMenuContainer, hidden until a queue.
--   * BagsBar:Layout anchors the backpack to the bar, the fold arrow to the
--     backpack and each shown bag slot to the one before, by name,
--     wherever they are. Game rule BagsUIDisabled hides BagsBar at load.
--     BagsBar and MicroMenuContainer are Edit Mode systems: their boxes
--     show in Edit Mode while they do.
-- opts.rules: game rules on ({ StoreDisabled = true, ... }, by
-- Enum.GameRule name; WoW Forever has several). opts.legacy: a
-- LegacyMicroButton, added before the game menu button.
-- Every button is protected here, so any move from addon code in combat
-- is recorded (W.secureCalls). Game code runs inside T.secure.
-- opts.classic: an older client instead (no grid MicroMenu): the buttons
-- under MainMenuBarArtFrame, moved one by one by UpdateMicroButtonsParent,
-- MoveMicroButtons and ResetMicroMenuPosition, a key ring, and
-- VehicleMenuBar.
local GAME_RULES = {
    "CharacterPanelDisabled", "SpellbookPanelDisabled", "TalentsPanelDisabled", "AchievementsPanelDisabled",
    "QuestLogMicrobuttonDisabled", "HousingDashboardDisabled", "CommunitiesPanelDisabled", "FinderPanelDisabled",
    "CollectionsPanelDisabled", "EncounterJournalDisabled", "HelpPanelDisabled", "StoreDisabled", "BagsUIDisabled",
    "MicrobarScale",
}
function T.installMicroBags(opts)
    opts = opts or {}
    local W = T.world
    W.gameRules = {}
    _G.Enum.GameRule = {}
    for i, name in ipairs(GAME_RULES) do
        _G.Enum.GameRule[name] = i
        if opts.rules and opts.rules[name] then W.gameRules[i] = true end
    end
    _G.C_GameRules = { IsGameRuleActive = function(rule) return W.gameRules[rule] == true end }
    local function button(name, parent, w, h)
        local b = newObject("Button", name, parent)
        b:SetSize(w, h)
        b.protected = true
        return b
    end
    local micro, bags = {}, {}
    local home, bagHome, menu, container
    if opts.classic then
        local bar = newObject("Frame", "MainMenuBar", UIParent)
        home = newObject("Frame", "MainMenuBarArtFrame", bar)
        bagHome = home
        for _, n in ipairs({ "CharacterMicroButton", "SpellbookMicroButton", "TalentMicroButton", "QuestLogMicroButton",
            "SocialsMicroButton", "WorldMapMicroButton", "MainMenuMicroButton", "HelpMicroButton" }) do
            micro[#micro + 1] = button(n, home, 28, 36)
        end
        bags[#bags + 1] = button("KeyRingButton", bagHome, 18, 39)
        for i = 3, 0, -1 do bags[#bags + 1] = button("CharacterBag" .. i .. "Slot", bagHome, 37, 37) end
        bags[#bags + 1] = button("MainMenuBarBackpackButton", bagHome, 37, 37)
        local v = newObject("Frame", "VehicleMenuBar", UIParent)
        v.protected = true
        v.shown = false
        _G.UpdateMicroButtonsParent = function(parent)
            for _, b in ipairs(micro) do b:SetParent(parent) end
        end
        _G.MoveMicroButtons = function(anchor, anchorTo, relAnchor, x, y)
            micro[1]:ClearAllPoints()
            micro[1]:SetPoint(anchor, anchorTo, relAnchor, x, y)
        end
        _G.ResetMicroMenuPosition = function()
            _G.UpdateMicroButtonsParent(home)
            _G.MoveMicroButtons("BOTTOMLEFT", home, "BOTTOMLEFT", 0, 0)
        end
        _G.ActionBarController_ResetToDefault = function() _G.ResetMicroMenuPosition() end
        micro[1]:SetPoint("BOTTOMLEFT", home, "BOTTOMLEFT", 0, 0)
        for i = 2, #micro do micro[i]:SetPoint("LEFT", micro[i - 1], "RIGHT", 0, 0) end
        bags[1]:SetPoint("BOTTOMLEFT", bagHome, "BOTTOMLEFT", 0, 0)
        for i = 2, #bags do bags[i]:SetPoint("LEFT", bags[i - 1], "RIGHT", 2, 0) end
        function T.enterVehicle()
            T.secure(function()
                v:Show()
                _G.UpdateMicroButtonsParent(v)
                _G.MoveMicroButtons("BOTTOMLEFT", v, "BOTTOMLEFT", 10, 5)
            end)
        end
        function T.leaveVehicle()
            T.secure(function()
                v:Hide()
                _G.ActionBarController_ResetToDefault()
            end)
        end
        return { micro = micro, bags = bags, home = home, bagHome = bagHome }
    end

    W.microLayouts, W.taintedMenuLayouts, W.bagsLayouts = 0, 0, 0
    local rule = _G.Enum.GameRule
    -- MicroMenuMixin:GenerateButtonInfos (12.x): button, game rule.
    local infos = {
        { "CharacterMicroButton", rule.CharacterPanelDisabled }, { "ProfessionMicroButton", rule.SpellbookPanelDisabled },
        { "PlayerSpellsMicroButton", rule.TalentsPanelDisabled }, { "AchievementMicroButton", rule.AchievementsPanelDisabled },
        { "QuestLogMicroButton", rule.QuestLogMicrobuttonDisabled }, { "HousingMicroButton", rule.HousingDashboardDisabled },
        { "GuildMicroButton", rule.CommunitiesPanelDisabled }, { "LFDMicroButton", rule.FinderPanelDisabled },
        { "CollectionsMicroButton", rule.CollectionsPanelDisabled }, { "EJMicroButton", rule.EncounterJournalDisabled },
        { "HelpMicroButton", rule.HelpPanelDisabled, hidden = true }, { "StoreMicroButton", rule.StoreDisabled },
    }
    if opts.legacy then infos[#infos + 1] = { "LegacyMicroButton" } end
    infos[#infos + 1] = { "MainMenuMicroButton" }

    container = newObject("Frame", "MicroMenuContainer", UIParent)
    menu = newObject("Frame", "MicroMenu", container)
    -- WoW Forever's MicroMenu art (Camelot MainMenuBarMicroMenu.xml).
    menu.BorderArt = menu:CreateTexture()
    menu.BackgroundArt = menu:CreateTexture()
    home = menu
    local eye = newObject("Button", "QueueStatusButton", container)
    eye:SetSize(45, 45)
    eye.shown = false
    menu.numButtons, menu.stride = 0, 0
    -- GridLayoutFrameMixin.Layout over the children with a layoutIndex.
    function menu.Layout(self)
        local kids = {}
        for _, c in ipairs(self.children) do
            if rawget(c, "layoutIndex") and c:IsShown() then kids[#kids + 1] = c end
        end
        table.sort(kids, function(a, b) return a.layoutIndex < b.layoutIndex end)
        local old = rawget(self, "oldGridSettings")
        local same = old and #old.kids == #kids and old.stride == self.stride
        if same then
            for i, c in ipairs(kids) do
                if old.kids[i] ~= c or c:GetNumPoints() == 0 then same = false end
            end
        end
        if same then return end
        if secureDepth == 0 then W.taintedMenuLayouts = W.taintedMenuLayouts + 1 end
        local stride = math.max(1, self.stride or #kids)
        for i, c in ipairs(kids) do
            local col, row = (i - 1) % stride, math.floor((i - 1) / stride)
            c:ClearAllPoints()
            c:SetPoint("TOPLEFT", self, "TOPLEFT", col * (c:GetWidth() - 5), -row * (c:GetHeight() - 5))
        end
        self:SetSize(math.max(1, math.min(#kids, stride) * 27), math.max(1, math.ceil(#kids / stride) * 35))
        self.oldGridSettings = { kids = kids, stride = self.stride }
        self.dirty = false
        W.microLayouts = W.microLayouts + 1
    end
    function container.Layout(self)
        if menu:GetParent() ~= self then return end
        menu:Layout()
        self:SetSize(menu:GetWidth(), menu:GetHeight())
    end
    function menu.OverrideMicroMenuPosition(self, parent, anchor, anchorTo, relAnchor, x, y, isStacked)
        self:SetParent(parent)
        self.stride = isStacked and math.ceil(self.numButtons / 2) or self.numButtons
        self:Layout()
        self:ClearAllPoints()
        self:SetPoint(anchor, anchorTo, relAnchor, x, y)
    end
    function menu.ResetMicroMenuPosition(self)
        self:SetParent(container)
        self.stride = self.numButtons
        container:Layout() -- EditModeManagerFrame:UpdateSystem(MicroMenuContainer)
    end
    -- Each micro button's OnShow and OnHide: MicroMenuContainer:Layout(),
    -- run by whatever made it show or hide (game code or addon code).
    local watched, was = {}, {}
    local notifying = false
    T.onVisibility = function()
        if notifying then return end
        notifying = true
        local ok, err = pcall(function()
            for _ = 1, 10 do
                local changed = false
                for _, b in ipairs(watched) do
                    local now = b:IsVisible()
                    if now ~= was[b] then
                        was[b], changed = now, true
                        container:Layout()
                    end
                end
                if not changed then break end
            end
        end)
        notifying = false
        if not ok then error(err, 0) end
    end
    T.secure(function()
        for _, info in ipairs(infos) do
            local b = button(info[1], nil, 32, 40)
            if info.hidden then b.shown = false end
            micro[#micro + 1] = b
            watched[#watched + 1] = b
            if not (info[2] and W.gameRules[info[2]]) then
                menu.numButtons = menu.numButtons + 1
                b.layoutIndex = menu.numButtons
                b:SetParent(menu)
            end
        end
        menu.stride = menu.numButtons
        for _, b in ipairs(watched) do was[b] = b:IsVisible() end
        container:Layout()
    end)

    bagHome = newObject("Frame", "BagsBar", UIParent)
    bags[#bags + 1] = button("CharacterReagentBag0Slot", bagHome, 30, 30)
    for i = 3, 0, -1 do bags[#bags + 1] = button("CharacterBag" .. i .. "Slot", bagHome, 30, 30) end
    bags[#bags + 1] = button("BagBarExpandToggle", bagHome, 16, 30)
    bags[#bags + 1] = button("MainMenuBarBackpackButton", bagHome, 40, 40)
    -- BagsBarMixin:Layout (horizontal, growing left), by name.
    function bagHome.Layout(self)
        local backpack, toggle = _G.MainMenuBarBackpackButton, _G.BagBarExpandToggle
        backpack:ClearAllPoints()
        backpack:SetPoint("RIGHT", self, "RIGHT")
        toggle:ClearAllPoints()
        toggle:SetPoint("RIGHT", backpack, "LEFT")
        local prev = toggle
        for _, name in ipairs({ "CharacterBag0Slot", "CharacterBag1Slot", "CharacterBag2Slot", "CharacterBag3Slot",
            "CharacterReagentBag0Slot" }) do
            local b = _G[name]
            if b:IsShown() then
                b:ClearAllPoints()
                b:SetPoint("RIGHT", prev, "LEFT", -2, 0)
                prev = b
            end
        end
        W.bagsLayouts = W.bagsLayouts + 1
        if self.useDividers then self:UpdateDividers() end
    end
    -- WoW Forever's BagsBar (Camelot MainMenuBarBagButtons.xml, Shared
    -- BagsBar.lua): its border art, and dividers (frames from pools, the
    -- bar's children) anchored to the bag buttons wherever they are, made
    -- again on every layout.
    bagHome.BorderArt = bagHome:CreateTexture()
    bagHome.useDividers = true
    function bagHome.UpdateDividers(self)
        if not rawget(self, "HorizontalDividersPool") then
            local function pool()
                local p = { active = {}, free = {} }
                function p.Acquire(pl)
                    local d = table.remove(pl.free) or newObject("Frame", nil, self)
                    pl.active[d] = true
                    d:Show()
                    return d
                end
                function p.ReleaseAll(pl)
                    for d in pairs(pl.active) do d:Hide(); d:ClearAllPoints(); pl.free[#pl.free + 1] = d end
                    pl.active = {}
                end
                function p.EnumerateActive(pl) return pairs(pl.active) end
                return p
            end
            self.HorizontalDividersPool, self.VerticalDividersPool = pool(), pool()
        end
        self.HorizontalDividersPool:ReleaseAll()
        self.VerticalDividersPool:ReleaseAll()
        for _, name in ipairs({ "CharacterBag0Slot", "CharacterBag1Slot", "CharacterBag2Slot", "CharacterBag3Slot" }) do
            local b = _G[name]
            if b:IsShown() then
                local d = self.HorizontalDividersPool:Acquire()
                d:SetPoint("TOP", b, "TOP", 0, 0)
            end
        end
    end
    T.secure(function()
        if W.gameRules[rule.BagsUIDisabled] then bagHome:Hide() else bagHome:Layout() end
    end)

    local o = newObject("Frame", "OverrideActionBar", UIParent)
    o.protected = true
    o.shown = false
    local pb = newObject("Frame", "PetBattleFrame", UIParent)
    pb.shown = false
    pb.BottomFrame = newObject("Frame", nil, pb)
    pb.BottomFrame.MicroButtonFrame = newObject("Frame", nil, pb.BottomFrame)
    function T.enterVehicle()
        T.secure(function()
            o:Show()
            -- OverrideActionBarMixin:OnShow -> UpdateMicroButtons
            menu:OverrideMicroMenuPosition(o, "BOTTOMLEFT", o, "BOTTOMLEFT", 648, 14, true)
        end)
    end
    function T.leaveVehicle()
        T.secure(function()
            -- ValidateActionBarTransition
            if o:IsShown() then menu:ResetMicroMenuPosition() end
            o:Hide()
        end)
    end
    function T.startPetBattle()
        local mbf = pb.BottomFrame.MicroButtonFrame
        T.secure(function()
            pb:Show()
            -- MicroButtonFrameMixin:OnShow
            menu:OverrideMicroMenuPosition(mbf, "TOPLEFT", mbf, "TOPLEFT", -3, 4, true)
        end)
        T.fire("PET_BATTLE_OPENING_START")
    end
    function T.endPetBattle(o2)
        T.fire("PET_BATTLE_CLOSE")
        T.secure(function()
            pb:Hide()
            if o2 and o2.reset then menu:ResetMicroMenuPosition() end
        end)
    end
    return { micro = micro, bags = bags, home = home, bagHome = bagHome, container = container }
end

-- The world map, as Blizzard_WorldMap builds it on live 12.x
-- (Blizzard_WorldMap.xml, Blizzard_WorldMap.lua, QuestLogOwnerMixin.lua,
-- PortraitFrameTemplateMinimizable in SharedUIPanelTemplates.xml):
-- WorldMapFrame (hidden, MEDIUM strata) with ScrollContainer (the canvas;
-- its Child holds the pins, one of them a secure pin, so with
-- T.implicitProtection the canvas and the map are implicitly protected;
-- opts.explicit makes the map itself explicitly protected), the
-- BlackoutFrame (shown while maximized), TitleCanvasSpacerFrame, NavBar,
-- the game's coordinates panel among overlayFrames (CursorCoords.Label and
-- PlayerCoords.Label following GameFontHighlightSmall), and BorderFrame
-- (HIGH strata): NineSlice with its eight pieces (atlases from the layout,
-- set again by SetBorder), Bg (reparented to the map, as SetupTitle
-- does), TopTileStreaks (hidden), InsetBorderTop, Underlay (hidden),
-- PortraitContainer.portrait, TitleContainer.TitleText (following
-- GameFontNormal), CloseButton, Tutorial and MaximizeMinimizeFrame
-- (Minimize and Maximize call the map's HandleUserActionMinimizeSelf and
-- HandleUserActionMaximizeSelf, which write the miniWorldMap CVar).
-- QuestMapFrame is the quest log panel (hidden; questLogOpen CVar).
-- ToggleWorldMap (the map key) goes through HandleUserActionToggleSelf:
-- opening, GetOpenDisplayState reads miniWorldMap and SetDisplayState
-- minimizes or maximizes the map to match. OpenWorldMap(mapID) (a map
-- link, a quest) goes through HandleUserActionOpenSelf, a plain
-- ShowUIPanel, as does ShowUIPanel(WorldMapFrame) from another addon:
-- both keep the size the map had last. OnShow is WorldMapMixin:OnShow:
-- the first opening takes its state from the CVars, and after that its
-- miniWorldMap test only re-applies a state that already matches. The
-- panel code is secure; OnShow and OnHide reach every shown frame inside
-- the map. GetMapID is the map shown (the player's best map when it
-- opens, or OpenWorldMap's). The canvas's Child is 700 x 500 at (0, 0) to (700, 500) on
-- screen at scale 1; the cursor is W.cursorPos, and the canvas is under
-- it while canvas.mouseOver is true.
--
-- T.worldmap.frames lists what the game made and T.worldmap.keys[f] the
-- fields it gave each one. opts.classic: a map with no
-- maximize/minimize button and no miniWorldMap CVar. opts.noCoords: no
-- coordinates panel.
function T.installWorldMap(opts)
    opts = opts or {}
    local W = T.world
    local GAME_FONT = "Fonts\\FRIZQT__.TTF"
    local made = { frames = {}, keys = {} }
    T.worldmap = made
    local kit = T.mockKit(made)
    local game, sealed = kit.game, kit.sealed
    local normal = kit.fontObject("GameFontNormal")
    local small = kit.fontObject("GameFontHighlightSmall")
    local function frame(kind, parent, name)
        return game(newObject(kind, name, parent))
    end
    local function texture(parent, layer, atlas)
        local t = game(newObject("Texture", nil, parent))
        t.layer, t.atlas = layer, atlas
        return sealed(t)
    end
    local function text(parent, object)
        local fs = game(newObject("FontString", nil, parent))
        fs.layer = "OVERLAY"
        fs:SetFontObject(object)
        return sealed(fs)
    end
    if not opts.classic then W.cvars.miniWorldMap = W.cvars.miniWorldMap or "0" end
    W.cursorPos = W.cursorPos or { 0, 0 }
    _G.GetCursorPosition = function() return W.cursorPos[1], W.cursorPos[2] end

    local map = frame("Frame", UIParent, "WorldMapFrame")
    map.shown, map.strata, map.level = false, "MEDIUM", 2
    map.width, map.height = 702, 534
    map.points = { { "TOPLEFT", UIParent, "TOPLEFT", 16, -116 } }
    if opts.explicit then map.protected = true end
    map.minimizedWidth, map.minimizedHeight = 702, 534
    map.TitleCanvasSpacerFrame = sealed(frame("Frame", map))
    local canvas = frame("ScrollFrame", map)
    canvas.level = 3
    local child = frame("Frame", canvas)
    child.left, child.bottom, child.width, child.height = 0, 0, 700, 500
    canvas.Child = sealed(child)
    -- A secure pin on the canvas (12.x).
    local pin = frame("Button", child)
    pin.protected, pin.template = true, "MapCanvasSecurePinTemplate"
    pin.points = { { "CENTER", child, "CENTER" } }
    made.pin = sealed(pin)
    map.ScrollContainer = sealed(canvas)
    local blackout = frame("Frame", map)
    blackout.shown, blackout.strata = false, "LOW"
    blackout.Blackout = texture(blackout, "BACKGROUND")
    map.BlackoutFrame = sealed(blackout)
    map.NavBar = sealed(frame("Frame", map))
    map.overlayFrames = { map.NavBar }
    if not opts.noCoords then
        local panel = frame("Frame", map)
        for _, key in ipairs({ "CursorCoords", "PlayerCoords" }) do
            local line = frame("Frame", panel)
            line.Label = text(line, small)
            panel[key] = sealed(line)
        end
        map.overlayFrames[#map.overlayFrames + 1] = sealed(panel)
        made.coordsPanel = panel
    end

    local border = frame("Frame", map)
    border.strata = "HIGH"
    border.level = 2
    local LAYOUTS = {
        PortraitFrameTemplateMinimizable = "UI-Frame-PortraitMetal-CornerTopLeft",
        ButtonFrameTemplateNoPortraitMinimizable = "UI-Frame-Metal-CornerTopLeft",
    }
    local PIECES = { "TopLeftCorner", "TopRightCorner", "BottomLeftCorner", "BottomRightCorner",
        "TopEdge", "BottomEdge", "LeftEdge", "RightEdge" }
    local nine = frame("Frame", border)
    for _, key in ipairs(PIECES) do nine[key] = texture(nine, "OVERLAY", "_UI-Frame-Metal-" .. key) end
    border.NineSlice = sealed(nine)
    border.Bg = texture(map, "BACKGROUND", nil) -- SetupTitle: self.BorderFrame.Bg:SetParent(self)
    border.Bg.texture = "Interface\\FrameGeneral\\UI-Background-Rock"
    border.TopTileStreaks = texture(border, "BORDER")
    border.TopTileStreaks.shown = false
    border.InsetBorderTop = texture(border, "BACKGROUND", "_UI-Frame-InnerTopTile")
    border.Underlay = texture(border, "ARTWORK")
    border.Underlay.shown = false
    local portrait = frame("Frame", border)
    portrait.level = 400
    portrait.portrait = texture(portrait, "OVERLAY")
    portrait.portrait.texture = "Interface\\QuestFrame\\UI-QuestLog-BookIcon"
    border.PortraitContainer = sealed(portrait)
    local titles = frame("Frame", border)
    titles.level = 510
    titles.TitleText = text(titles, normal)
    titles.TitleText.textColor = { 1, 0.82, 0, 1 }
    border.TitleContainer = sealed(titles)
    border.CloseButton = sealed(frame("Button", border))
    border.Tutorial = sealed(frame("Button", border))
    local maxmin = frame("Frame", border)
    if not opts.classic then border.MaximizeMinimizeFrame = maxmin end
    -- The game's own: PortraitFrameMixin:SetBorder and SetTitle.
    border.SetBorder = function(self, layout)
        made.layout = layout
        self.NineSlice.TopLeftCorner:SetAtlas(LAYOUTS[layout])
        for _, key in ipairs(PIECES) do self.NineSlice[key]:Show() end
    end
    border.SetTitle = function(self, words) self.TitleContainer.TitleText:SetText(words) end
    border.SetPortraitShown = function(self, on) self.PortraitContainer.portrait:SetShown(on) end
    map.BorderFrame = sealed(border)

    -- WorldMapMixin and QuestLogOwnerMixin (live), as far as the skin meets
    -- them: display states, the user actions and OnShow, copied from the
    -- source (the quest log's width and the panel attributes left out).
    local CLOSED, MIN_NO_LOG, MIN_WITH_LOG, MAXIMIZED = 1, 2, 3, 4
    local log = frame("Frame", map, "QuestMapFrame")
    log.shown = false
    map.QuestLog = sealed(log)
    map.mapID = W.mapID or 0
    map.needUpdateDisplayState = true
    map.wasShowingQuestLog = false
    map.IsMaximized = function(self) return self.isMaximized == true end
    map.IsMinimized = function(self) return self.isMaximized == false end
    map.ShouldBeMinimized = function() return GetCVarBool("miniWorldMap") end
    map.ShouldBeMaximized = function(self) return not self:ShouldBeMinimized() end
    map.ShouldShowQuestLogPanel = function() return GetCVarBool("questLogOpen") end
    -- MapCanvasMixin:GetMapID: the map shown.
    map.GetMapID = function(self) return self.mapID end
    map.SetMapID = function(self, mapID) self.mapID = mapID end
    map.SynchronizeDisplayState = function(self)
        if self:IsMaximized() then
            self.BorderFrame:SetTitle("World Map")
            self.BlackoutFrame:Show()
        else
            self.BorderFrame:SetTitle("Map & Quest Log")
            self.BlackoutFrame:Hide()
        end
    end
    map.Minimize = function(self)
        self.isMaximized = false
        self:SetSize(self.minimizedWidth, self.minimizedHeight)
        self.BorderFrame:SetBorder("PortraitFrameTemplateMinimizable")
        self.BorderFrame:SetPortraitShown(true)
        self:SynchronizeDisplayState()
    end
    map.Maximize = function(self)
        self.isMaximized = true
        self.BorderFrame:SetBorder("ButtonFrameTemplateNoPortraitMinimizable")
        self.BorderFrame:SetPortraitShown(false)
        self:SetSize(1424, 1060)
        self:SynchronizeDisplayState()
    end
    map.GetOpenDisplayState = function(self)
        if self:ShouldBeMinimized() then
            return self:ShouldShowQuestLogPanel() and MIN_WITH_LOG or MIN_NO_LOG
        end
        return MAXIMIZED
    end
    map.SetQuestLogPanelShown = function(self, shown)
        if shown ~= self.QuestLog:IsShown() then self.QuestLog:SetShown(shown) end
    end
    map.SetDisplayState = function(self, state)
        local synced = false
        if state == CLOSED then
            made.hide() -- HideUIPanel
        else
            made.show() -- ShowUIPanel
            if not self:IsShown() then return end
            if state == MAXIMIZED then
                if not self:IsMaximized() then
                    self:SetQuestLogPanelShown(false)
                    self:Maximize()
                    synced = true
                end
            elseif state == MIN_NO_LOG then
                if not self:IsMinimized() then
                    self:Minimize()
                    synced = true
                end
                self:SetQuestLogPanelShown(false)
            elseif state == MIN_WITH_LOG then
                if not self:IsMinimized() then
                    self:Minimize()
                    synced = true
                end
                self:SetQuestLogPanelShown(true)
            end
        end
        if not synced then self:SynchronizeDisplayState() end
    end
    map.HandleUserActionToggleSelf = function(self)
        local state
        if self:IsShown() then
            if self:IsMaximized() then
                state = CLOSED
            elseif self:ShouldShowQuestLogPanel() == self.QuestLog:IsShown() then
                state = self:ShouldBeMaximized() and MAXIMIZED or CLOSED
            else
                state = self:ShouldBeMaximized() and MAXIMIZED or MIN_NO_LOG
            end
        else
            self.wasShowingQuestLog = nil
            state = self:GetOpenDisplayState()
        end
        self:SetDisplayState(state)
    end
    -- OpenWorldMap(mapID): any display state is fine for this.
    map.HandleUserActionOpenSelf = function(self, mapID)
        made.show() -- ShowUIPanel
        if mapID then self:SetMapID(mapID) end
    end
    map.HandleUserActionMinimizeSelf = function(self)
        SetCVar("miniWorldMap", 1)
        local state = (self:ShouldShowQuestLogPanel() or self.wasShowingQuestLog) and MIN_WITH_LOG or MIN_NO_LOG
        self:SetDisplayState(state)
    end
    map.HandleUserActionMaximizeSelf = function(self)
        SetCVar("miniWorldMap", 0)
        self.wasShowingQuestLog = self.QuestLog:IsShown()
        self:SetDisplayState(MAXIMIZED)
    end
    maxmin.Minimize = function() T.secure(map.HandleUserActionMinimizeSelf, map) end
    maxmin.Maximize = function() T.secure(map.HandleUserActionMaximizeSelf, map) end
    sealed(maxmin)
    map.BorderFrame:SetBorder("PortraitFrameTemplateMinimizable")
    map.BorderFrame:SetTitle("Map & Quest Log")
    -- WorldMapMixin:OnShow, verbatim where it matters: the first opening
    -- takes the display state from the CVars; after that the miniWorldMap
    -- test only re-applies a state that already matches.
    map.scripts.OnShow = function(self)
        if self.needUpdateDisplayState then
            local displayState = self:GetOpenDisplayState()
            self:SetDisplayState(displayState)
            self.needUpdateDisplayState = nil
        end
        self:SetMapID(W.mapID or 0) -- MapUtil.GetDisplayableMapForPlayer()
        if opts.classic then return end
        local miniWorldMap = GetCVarBool("miniWorldMap")
        local maximized = self:IsMaximized()
        if miniWorldMap ~= maximized then
            if miniWorldMap then
                self.BorderFrame.MaximizeMinimizeFrame:Minimize()
            else
                self.BorderFrame.MaximizeMinimizeFrame:Maximize()
            end
        end
    end
    -- The pin pools (MapCanvasMixin, Blizzard_MapCanvas.lua): one pool per
    -- template in map.pinPools, other addons' (HereBeDragons-Pins) too.
    -- AcquirePin takes a pin from its pool (made the first time), shows it
    -- and returns it; the caller then gives it its fields (as
    -- QuestDataProviderMixin:AddQuest calls SetQuestID after AcquirePin),
    -- so a hook on AcquirePin sees a pooled pin's old quest. RemovePin and
    -- RemoveAllPinsByTemplate hide a pin and put it back in its pool,
    -- leaving its alpha (Pool_HideAndClearAnchors). The secure pin above
    -- is in a pool of its own. OnCanvasScaleChanged gives each active pin
    -- with a zoomAlpha that alpha (MapCanvasPinMixin:ApplyCurrentAlpha).
    local function newPool()
        local pool = { active = {}, free = {} }
        pool.EnumerateActive = function(self) return pairs(self.active) end
        pool.GetNumActive = function(self)
            local n = 0
            for _ in pairs(self.active) do n = n + 1 end
            return n
        end
        return pool
    end
    map.pinPools = { MapCanvasSecurePinTemplate = newPool() }
    map.pinPools.MapCanvasSecurePinTemplate.active[pin] = true
    map.AcquirePin = function(self, template)
        local pool = self.pinPools[template]
        if not pool then
            pool = newPool()
            self.pinPools[template] = pool
        end
        local p = table.remove(pool.free)
        if not p then p = frame("Frame", child) end
        pool.active[p] = true
        made.pinTemplate[p] = template
        p:Show()
        return p
    end
    map.RemovePin = function(self, p)
        local pool = self.pinPools[made.pinTemplate[p]]
        pool.active[p] = nil
        pool.free[#pool.free + 1] = p
        p:Hide()
    end
    map.RemoveAllPinsByTemplate = function(self, template)
        local pool = self.pinPools[template]
        if not pool then return end
        for p in pairs(pool.active) do self:RemovePin(p) end
    end
    map.OnCanvasScaleChanged = function(self)
        for _, pool in pairs(self.pinPools) do
            for p in pool:EnumerateActive() do
                if rawget(p, "zoomAlpha") then p:SetAlpha(p.zoomAlpha) end
            end
        end
    end
    map.RefreshAllDataProviders = function() end
    map.OnMapChanged = function(self) self:RefreshAllDataProviders() end
    -- MapCanvasMixin:SetMapID: a new map runs OnMapChanged.
    map.SetMapID = function(self, mapID)
        if self.mapID ~= mapID then
            self.mapID = mapID
            self:OnMapChanged()
        end
    end
    -- WorldMapMixin: each a TriggerEvent on the map's own callbacks.
    map.SetHighlightedQuestID = function(self, questID) made.highlighted = questID end
    map.ClearHighlightedQuestID = function(self) made.highlighted = nil end
    map.SetFocusedQuestID = function(self, questID) made.focused = questID end
    map.ClearFocusedQuestID = function(self) made.focused = nil end
    made.pinTemplate = {}
    sealed(map)
    made.keys[map].isMaximized = true -- nil until the first opening, as on live

    -- The UI panel code: secure; the frames inside that are shown get
    -- OnShow and OnHide, as the client does.
    local function each(f, script)
        for _, c in ipairs(rawget(f, "children") or {}) do
            if rawget(c, "shown") and rawget(c, "kind") ~= "Texture" and rawget(c, "kind") ~= "FontString" then
                if c.scripts[script] then T.insecure(c.scripts[script], c) end
                each(c, script)
            end
        end
    end
    made.show = function()
        T.secure(function()
            if map.shown then return end
            map.shown = true
            scriptCall(map.scripts.OnShow, map)
            each(map, "OnShow")
        end)
    end
    made.hide = function()
        T.secure(function()
            if not map.shown then return end
            map.shown = false
            each(map, "OnHide")
            -- QuestMapFrame_OnHide: QuestMapFrame_CloseQuestDetails.
            if map.QuestLog.shown then map:ClearFocusedQuestID() end
            -- WorldMapMixin:OnHide.
            EventRegistry:TriggerEvent("WorldMapOnHide")
        end)
    end
    -- The quest log, as the game's own code (QuestMapFrame.lua) drives
    -- the map: a line's OnEnter and OnLeave, its details opened (the
    -- focus, then the quest's map) and closed.
    made.pointAt = function(questID) T.secure(map.SetHighlightedQuestID, map, questID) end
    made.pointOff = function() T.secure(map.ClearHighlightedQuestID, map) end
    made.openQuest = function(questID, mapID)
        T.secure(function()
            map:SetFocusedQuestID(questID)
            if mapID then map:SetMapID(mapID) end
        end)
    end
    made.closeQuest = function() T.secure(map.ClearFocusedQuestID, map) end
    -- A data provider's pin: acquired through the map, then given its
    -- fields (fields: { questID = n, icon = frame, zoomAlpha = a, ... }).
    made.addPin = function(template, fields)
        local p
        T.secure(function()
            p = map:AcquirePin(template)
            for k, v in pairs(fields or {}) do p[k] = v end
        end)
        return sealed(p)
    end
    made.removePin = function(p) T.secure(map.RemovePin, map, p) end
    made.zoom = function() T.secure(map.OnCanvasScaleChanged, map) end
    -- The map key, a map link or quest, and another addon's ShowUIPanel.
    _G.ToggleWorldMap = function() T.secure(map.HandleUserActionToggleSelf, map) end
    _G.OpenWorldMap = function(mapID) T.secure(map.HandleUserActionOpenSelf, map, mapID) end
    _G.ShowUIPanel = function(f) if f == map then made.show() end end
    made.map, made.border, made.canvas, made.child = map, border, canvas, child
    return map
end

-- A MenuUtil that records each menu built, so tests can find entries and
-- click them: T.menu() is the last menu's entries; T.menuEntry(label)
-- finds one by its text (colour codes ignored).
function T.recordMenus()
    local last
    _G.MenuUtil = { CreateContextMenu = function(owner, build)
        local entries, root = {}, {}
        local function add(kind, label, a, b)
            local e = { kind = kind, label = label, enabled = true }
            if kind == "button" then e.click = a end
            if kind == "checkbox" or kind == "radio" then e.isOn, e.click = a, b end
            function e.SetEnabled(self, on) self.enabled = on end
            entries[#entries + 1] = e
            return e
        end
        function root.CreateTitle(_, label) return add("title", label) end
        function root.CreateButton(_, label, fn) return add("button", label, fn) end
        function root.CreateCheckbox(_, label, isOn, fn) return add("checkbox", label, isOn, fn) end
        function root.CreateRadio(_, label, isOn, fn) return add("radio", label, isOn, fn) end
        function root.CreateDivider() return add("divider") end
        build(owner, root)
        last = entries
    end }
    T.menu = function() return last or {} end
    T.menuEntry = function(label)
        for _, e in ipairs(last or {}) do
            local plain = e.label and e.label:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
            if plain == label then return e end
        end
    end
end

-- Fire the login sequence.
-- Switch on the opt-in modules (they start off on a fresh install) in the
-- saved variables Fathom will load.
function T.modulesOn()
    T.world.sv.FathomDB = T.world.sv.FathomDB or {}
    T.world.sv.FathomDB.modules = T.world.sv.FathomDB.modules or {}
    -- The opt-in keys, from Fathom's module list (the file run on a stub).
    local stub = { On = function() end, L = setmetatable({}, { __index = function(_, k) return k end }) }
    assert(loadfile("Fathom/Modules.lua"))("Fathom", stub)
    local keys = {}
    for _, m in ipairs(stub.Modules.list) do
        if m.optIn then keys[#keys + 1] = m.key end
    end
    assert(#keys > 0, "no opt-in modules found in Fathom/Modules.lua")
    for _, key in ipairs(keys) do
        if T.world.sv.FathomDB.modules[key] == nil then T.world.sv.FathomDB.modules[key] = true end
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
