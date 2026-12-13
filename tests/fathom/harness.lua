-- Tests for the shared mock (tests/lib/wow.lua, tests/lib/secret.lua) and
-- the secrets lint (tools/check_secrets.lua).
local T = dofile("tests/lib/wow.lua")
local S = T.Secret

-- Secret values refuse everything Lua lets us intercept.
local s = S.new(42)
T.check(S.is(s) and issecretvalue(s), "secret is recognised")
T.check(not issecretvalue(42), "plain value is not secret")
T.raises(function() return s + 1 end, "arithmetic", "arithmetic on a secret errors")
T.raises(function() return s < 1 end, "compare", "ordering a secret errors")
T.raises(function() return "x" .. s end, "concatenate", "concatenating a secret errors")
T.raises(function() return s.field end, "index", "indexing a secret errors")
T.eq(S.reveal(s), 42, "reveal returns the real value")
T.raises(function() return tostring(s) end, "string", "tostring of a secret errors")
T.eq(T.show(s), "<secret>", "T.show prints secrets for messages")

-- Widgets accept secrets and then report them back as secret.
local bar = CreateFrame("StatusBar")
bar:SetMinMaxValues(0, UnitHealthMax("player"))
T.world.units.player = { health = 50, maxHealth = 100 }
bar:SetValue(UnitHealth("player"))
T.check(issecretvalue(bar:GetValue()), "bar value is secret after a secret SetValue")
T.eq(bar.value, 50, "bar stores the real value for assertions")
local tex = bar:CreateTexture()
tex:SetAlphaFromBoolean(UnitInRange("player"), 1, 0.4)
T.check(issecretvalue(tex:GetAlpha()), "alpha is secret after SetAlphaFromBoolean with a secret")
T.raises(function() bar:SetTimerDuration(UnitHealth("player")) end, "does not accept secret", "SetTimerDuration refuses addon secrets")
bar:SetTimerDuration(5)
T.eq(bar.timerDuration, 5, "SetTimerDuration takes plain values")

-- Only methods the client allows take secrets; everything else errors.
local frame = CreateFrame("Frame")
T.raises(function() frame:SetShown(UnitInRange("player")) end, "does not accept secret", "SetShown refuses secrets")
T.raises(function() frame:SetWidth(UnitHealth("player")) end, "does not accept secret", "SetWidth refuses secrets")
local templated = CreateFrame("Frame", nil, nil, "SomeTemplate")
T.raises(function() templated:SomeUnknownMethod(UnitHealth("player")) end, "does not accept secret", "unknown methods refuse secrets")
local slider = CreateFrame("Slider")
T.raises(function() slider:SetValue(UnitHealth("player")) end, "does not accept secret", "Slider:SetValue refuses secrets")
local bare = frame:CreateFontString()
T.raises(function() bare:SetText("x") end, "Font not set", "a font string with no font refuses text, as the client")
T.raises(function() bare:SetFormattedText("%d", 1) end, "Font not set", "and formatted text")
local fs = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
fs:SetFormattedText("%d / %d", UnitHealth("player"), 100)
T.eq(fs.text, "50 / 100", "SetFormattedText accepts secrets")
T.check(issecretvalue(fs:GetText()), "text is secret afterwards")
local cdf = CreateFrame("Cooldown")
T.raises(function() cdf:SetCooldownFromExpirationTime(T.Secret.new(1015), T.Secret.new(15)) end, "does not accept secret", "cooldown times refuse secrets")
cdf:SetDrawSwipe(T.Secret.new(true))
bar:SetStatusBarColor(T.Secret.new(1), 0, 0)
T.check(bar.missingField == nil, "missing data fields read as nil")

-- Aura calls error when restricted and the client would refuse them.
T.world.auras.player = { { auraInstanceID = 7, spellId = 139, name = "Renew", duration = 15, expirationTime = 1015 } }
T.check(C_UnitAuras.GetAuraDataByIndex("player", 1, "HELPFUL").spellId == 139, "auras readable out of combat")
T.world.aurasSecret = true
T.check(issecretvalue(C_UnitAuras.GetAuraDataByIndex("player", 1, "HELPFUL").spellId), "aura fields secret when restricted")
local dur = C_UnitAuras.GetAuraDuration("player", 7)
T.check(issecretvalue(dur:GetTotalDuration()), "duration object returns secrets when restricted")
T.check(dur[1] == nil and dur.duration == nil, "duration object has no fields")
T.world.auraCallsError = true
T.raises(function() C_UnitAuras.GetAuraApplicationDisplayCount("player", 7) end, "cannot be accessed", "display count errors when restricted")
T.raises(function() C_UnitAuras.GetAuraDataByIndex("player", 1) end, "cannot be accessed", "aura call errors when restricted")

-- Unit identity and casts.
T.world.units.party1 = { name = "Friend", realm = "R", cast = { name = "Heal", startMs = 1, endMs = 2, spellID = 2050 } }
T.world.identitySecret, T.world.castsSecret = true, true
local n, realm = UnitName("party1")
T.check(issecretvalue(n) and issecretvalue(realm), "UnitName returns secrets when identity is restricted")
T.check(issecretvalue(UnitGUID("party1")), "UnitGUID secret when restricted")
local cname, _, _, _, _, tradeskill, _, _, spellID = UnitCastingInfo("party1")
T.check(issecretvalue(cname) and issecretvalue(spellID) and tradeskill == false, "cast returns secret except never-secret ones")
T.world.identitySecret, T.world.castsSecret = false, false

-- Addon loading follows the client: files, then saved variables, then ADDON_LOADED;
-- dependencies first; LoadAddOn only for load-on-demand addons.
local dir = os.tmpname(); os.remove(dir)
local function write(path, text) os.execute("mkdir -p '" .. path:match("^(.*)/") .. "'"); local h = io.open(path, "w"); h:write(text); h:close() end
write(dir .. "/Core/Core.toc", "## SavedVariables: CoreDB\nCore.lua\n")
write(dir .. "/Core/Core.lua", "local _, ns = ...\nns.dbAtLoad = CoreDB\nCoreLoaded = true\n")
write(dir .. "/Mod/Mod.toc", "## LoadOnDemand: 1\n## Dependencies: Core\nMod.lua\n")
write(dir .. "/Mod/Mod.lua", "ModLoaded = CoreLoaded\n")
T.world.sv.CoreDB = { x = 1 }
local core = T.loadAddon("Core", { folder = dir .. "/Core" })
T.check(core.dbAtLoad == nil and CoreDB.x == 1, "saved variables arrive after the files run")
T.addon("Mod", { folder = dir .. "/Mod" })
local ok = C_AddOns.LoadAddOn("Mod")
T.check(ok and ModLoaded == true, "load-on-demand addon loads after its dependency")
T.addon("Plain", { folder = dir .. "/Core", toc = "Core.toc" })
local ok2, why = C_AddOns.LoadAddOn("Plain")
T.check(not ok2 and why == "NOT_DEMAND_LOADED", "LoadAddOn refuses normal addons")
CoreDB.later = { fn = print, n = 2 }
T.saveVariables("CoreDB")
CoreDB.later.n = 3
T.eq(T.world.sv.CoreDB.later.n, 2, "saved variables are copied at save time")
T.check(T.world.sv.CoreDB.later.fn == nil, "functions are not saved")
os.execute("rm -rf '" .. dir .. "'")

-- Unit events honour their unit filter.
local uf = CreateFrame("Frame")
local hits = 0
uf:RegisterUnitEvent("UNIT_HEALTH", "player")
uf:SetScript("OnEvent", function() hits = hits + 1 end)
T.fire("UNIT_HEALTH", "party1")
T.fire("UNIT_HEALTH", "player")
T.eq(hits, 1, "unit filter applies")

-- Reset clears globals made by tests.
T.reset()
T.check(CoreLoaded == nil and CoreDB == nil, "reset clears addon globals")

-- Combat bookkeeping for secure frames.
T.enterCombat()
CreateFrame("Button", nil, UIParent, "SecureUnitButtonTemplate")
T.eq(#T.world.secureCalls, 1, "secure frame created in combat is recorded")
T.leaveCombat()

-- Events and timers.
local f = CreateFrame("Frame")
local got
f:RegisterEvent("PLAYER_LOGIN")
f:SetScript("OnEvent", function(_, e) got = e end)
T.login()
T.eq(got, "PLAYER_LOGIN", "events reach registered frames")
local ran = false
C_Timer.After(2, function() ran = true end)
T.advance(1)
T.check(not ran, "timer waits")
T.advance(1)
T.check(ran, "timer fires")

-- The secrets lint flags the uses Lua cannot intercept.
local dir = os.tmpname(); os.remove(dir); os.execute("mkdir -p '" .. dir .. "'")
local function lint(src)
    local file = dir .. "/x.lua"
    local h = io.open(file, "w"); h:write(src); h:close()
    local p = io.popen("lua5.1 tools/check_secrets.lua '" .. file .. "' 2>&1; echo \"exit=$?\"")
    local out = p:read("*a"); p:close()
    return out, tonumber(out:match("exit=(%d+)"))
end
local out, code = lint("local hp = UnitHealth(u)\nif hp == 0 then end\n")
T.check(code == 1 and out:find("compared", 1, true), "flags == on a secret: " .. out)
out, code = lint("local inRange = UnitInRange(u)\nif inRange then end\n")
T.check(code == 1 and out:find("condition", 1, true), "flags if on a secret")
out, code = lint("local name, _, _, startMs, _, isTradeskill = UnitCastingInfo(u)\nlocal x = cache[startMs]\nif isTradeskill ~= nil then end\n")
T.check(code == 1 and out:find("table key", 1, true) and not out:find("isTradeskill (from", 1, true), "flags keys, ignores never-secret returns: " .. out)
local cases = {
    { "local hp = UnitHealth(u)\nif x then elseif hp then end\n", "elseif" },
    { "local hp = UnitHealth(u)\nwhile hp do end\n", "while" },
    { "local r = UnitInRange(u)\nif (r) then end\n", "parenthesised" },
    { "if UnitInRange(u) then end\n", "direct call condition" },
    { "if UnitHealth(u) == 0 then end\n", "direct call compare" },
    { "local aura = C_UnitAuras.GetAuraDataByIndex(u, i)\nif aura.spellId == 139 then end\n", "struct field compare" },
    { "local cd = C_Spell.GetSpellCooldown(id)\nif cd.duration > 0 then end\n", "struct field ordering" },
    { "self.hp = UnitHealth(u)\nif self.hp then end\n", "field-prefixed name" },
    { "local n = UnitName(u)\nlocal c = colours[n]\n", "name as key" },
    { "return not UnitIsUnit(a, b)\n", "not call at end of line" },
}
for _, c in ipairs(cases) do
    out, code = lint(c[1])
    T.check(code == 1, "lint flags " .. c[2] .. ": " .. out)
end
out, code = lint("local readable = Fathom.Secret.Readable\nns.plain = ns.host:Secret().Plain\nlocal plain = ns.plain\n"
    .. "local r = UnitGroupRolesAssigned(u)\nif not Secret.IsSecret(r) then return r end\nif readable(r) then end\n"
    .. "if ns.plain(r) then end\nif plain(r) then end\n")
T.check(code == 0, "Fathom.Secret checks and the names a file gives them are not flagged: " .. out)
-- Only those: a call of the same name the file doesn't bind to Secret is
-- scanned as any other code.
out, code = lint("local hp = UnitHealth(u)\nif number(hp) then end\n")
T.check(code == 1 and out:find("hp (from UnitHealth) used as a condition", 1, true) ~= nil,
    "a number(...) not bound to Fathom.Secret is no check: " .. out)
out, code = lint("local function plain(v) return v end\nlocal hp = UnitHealth(u)\nif plain(hp) then end\n")
T.check(code == 1, "a file's own plain(...) is no check: " .. out)
out, code = lint("local hp = UnitHealth(u)\nif NotSecret.Number(hp) then end\n")
T.check(code == 1, "NotSecret.Number(...) is no check: " .. out)
out, code = lint("local readable = NotSecret.Readable\nlocal hp = UnitHealth(u)\nif readable(hp) then end\n")
T.check(code == 1, "a name bound to NotSecret.Readable is no check: " .. out)
out, code = lint("local S = ns.host:Secret()\nlocal F = Fathom.Secret\nlocal hp = UnitHealth(u)\nif S.Plain(hp) then end\nif F.Readable(hp) then end\n")
T.check(code == 0, "a local bound to the Secret table: its functions are checks: " .. out)
out, code = lint("local S = ns.host:NotSecret()\nlocal hp = UnitHealth(u)\nif S.Plain(hp) then end\n")
T.check(code == 1, "a local bound to another table is not: " .. out)
-- One secret check (R4.9): issecretvalue only in Fathom/Secret.lua, even
-- with a secret-ok comment.
out, code = lint("local function isSecret(v) return issecretvalue and issecretvalue(v) end -- secret-ok\n")
T.check(code == 1 and out:find("issecretvalue used directly", 1, true) ~= nil, "a copy of the secret check is flagged: " .. out)
out, code = lint("-- issecretvalue in a comment\nlocal x = 1\n")
T.check(code == 0, "issecretvalue named in a comment is fine: " .. out)
out, code = lint("local aura = C_UnitAuras.GetAuraDataByIndex(u, i)\nif aura then icon:SetTexture(aura.icon) end\nwhile aura do aura = nil end\n")
T.check(code == 0, "nil check on an aura table is fine: " .. out)
out, code = lint("local hp = UnitHealth(u)\nbar:SetValue(hp)\nif hp == 0 then end -- secret-ok: test\n")
T.check(code == 0, "passes widget use and secret-ok lines: " .. out)
os.execute("rm -rf '" .. dir .. "'")

-- The mock client behaves like the real one where modules depend on it.
T.reset()
local fs = CreateFrame("Frame"):CreateFontString()
T.eq(fs:GetFont(), nil, "GetFont is nil until a font is set")
T.check(fs:SetFont("a.ttf", 12, ""), "SetFont accepts a font")
T.eq((fs:GetFont()), "a.ttf", "and GetFont returns it")
T.world.refusedFonts["bad.ttf"] = true
T.check(not fs:SetFont("bad.ttf", 12, ""), "a refused font is refused")
T.eq((fs:GetFont()), "a.ttf", "and the old font stays")
T.world.addons.Demo = {}
T.eq(C_AddOns.GetAddOnEnableState("Demo", "Player-1-Tester"), 2, "on for this character")
C_AddOns.DisableAddOn("Demo", "Player-1-Tester")
T.eq(C_AddOns.GetAddOnEnableState("Demo", "Player-1-Tester"), 0, "off for this character")
T.eq(C_AddOns.GetAddOnEnableState("Demo", "Player-1-Other"), 2, "still on for another character")
T.eq(C_AddOns.GetAddOnEnableState("Demo"), 1, "on for some characters")
-- Like the 12.x and Forever clients, a name is not a character there: it
-- reads (and sets) the state for all of them.
T.eq(C_AddOns.GetAddOnEnableState("Demo", "Tester"), 1, "a name reads the whole account")
C_AddOns.EnableAddOn("Demo")
T.eq(C_AddOns.GetAddOnEnableState("Demo"), 2, "on for all again")
C_AddOns.DisableAddOn("Demo")
T.eq(C_AddOns.GetAddOnEnableState("Demo", "Player-1-Tester"), 0, "off for all")

-- Strict frames (the Larder and Huddle suites): only real widget methods.
T.reset()
local loose = CreateFrame("Button")
T.check(type(loose.NotAMethod) == "function", "by default any method is a no-op")
-- A plain frame (no template, as Fathom's hidden frames are) has only the
-- client's widget methods, never a mixin's: game code that calls one on
-- its parent after an addon moved it under such a frame fails as in the
-- client.
local plain = CreateFrame("Frame")
T.eq(plain.Layout, nil, "a plain frame has no Layout")
T.raises(function() plain:CheckForLayoutChange() end, "nil value", "a mixin's method on a plain frame errors")
plain:SetSize(4, 4)
T.eq(plain.width, 4, "its real methods still work")
T.check(type(CreateFrame("Frame", nil, nil, "SomeTemplate").Layout) == "function",
    "a templated frame keeps the loose rule")
T.strictFrames = true
local strict = CreateFrame("Button")
T.raises(function() strict:SetTexxture("x") end, "nil value", "strict: a misspelt method errors")
T.eq(strict.OptionsButton, nil, "strict: a missing child frame reads as nil")
strict:RegisterForClicks("LeftButtonUp")
strict:SetSize(4, 4)
T.eq(strict.width, 4, "strict: mocked and known methods still work")
T.strictFrames = false

-- The shared harness (R4.9): fields written on game frames. A write from
-- an addon's file counts; the mock's own writes (and a test's, from code
-- under tests/) don't.
T.reset()
local function addonWrites(f, ...)
    local keys = { ... }
    assert(loadstring("local f, keys = ...; for _, k in ipairs(keys) do f[k] = true end", "@Fathom_Test/Write.lua"))(f, keys)
end
local ga, gb = CreateFrame("Frame", "GameA"), CreateFrame("Frame", "GameB")
ga.own = 1
local known = T.rememberFields({ ga })
local other = { [gb] = { extra = true } }
ga:SetAlpha(0.5)
ga:SetID(3) -- the mock's own state (id), written by its method
ga.fromTest = true -- a test standing in for the game
T.eq(T.fieldsWritten({ ga, gb }, known), "", "nothing written; mock state and frames with no record are skipped")
T.check(T.mockWrote[ga] and T.mockWrote[ga].fromTest, "a field a test adds is recorded as the mock's")
addonWrites(ga, "written")
addonWrites(gb, "extra", "bad")
T.eq(T.fieldsWritten({ ga, gb }, known), "GameA.written", "a field an addon writes is named")
T.eq(T.fieldsWritten(nil, { known, other }), "GameA.written, GameB.bad", "several records; every frame they know, sorted")
T.eq(T.fieldsWritten({ ga }, known, { [ga] = { written = true } }), "", "a key a secure hook added is allowed")
-- Common names are not excused because the mock uses them elsewhere.
local gc = CreateFrame("Frame", "GameC")
local knownC = T.rememberFields({ gc })
addonWrites(gc, "unit", "text", "id", "value", "enabled")
T.eq(T.fieldsWritten({ gc }, knownC), "GameC.enabled, GameC.id, GameC.text, GameC.unit, GameC.value",
    "an addon writing a name the mock uses on other frames is caught")
-- Whose write it is goes by the whole stack, not the function writing.
local function addonRuns(fn, ...)
    -- Not a tail call: the addon's file stays on the stack.
    return assert(loadstring("local fn = ...; local r = fn(select(2, ...)); return r", "@Fathom_Test/Call.lua"))(fn, ...)
end
local function addonTailCalls(fn, ...)
    return assert(loadstring("local fn = ...; return fn(select(2, ...))", "@Fathom_Test/TailCall.lua"))(fn, ...)
end
local gd = CreateFrame("Frame", "GameD")
local knownD = T.rememberFields({ gd })
-- The mock's game Lua called by an addon: tainted in the client.
local function gameLua(f) f.activeSubframe = 1 end -- defined under tests/, like CharacterFrame:ShowSubFrame
addonRuns(gameLua, gd)
addonRuns(Mixin, gd, { mixedIn = true })
addonTailCalls(function(f) f.tailWritten = 1 end, gd) -- a tail call hides its caller: counted as the addon's
-- A widget method (the client's C code) the addon calls: the widget's own.
addonRuns(gd.SetID, gd, 4)
-- An addon script handler a widget method runs: the addon's write.
assert(loadstring("local f = ...; f:SetScript('OnShow', function(self) self.shownBy = true end)", "@Fathom_Test/Handler.lua"))(gd)
gd:Hide()
addonRuns(gd.Show, gd)
T.eq(T.fieldsWritten({ gd }, knownD), "GameD.activeSubframe, GameD.mixedIn, GameD.shownBy, GameD.tailWritten",
    "an addon calling the mock's game code, Mixin, or a handler run by a widget method: the addon's writes")
-- The game's own script handler, run by a widget method: judged by who
-- called the widget method. The test calling Show() stands for the game
-- (not reported); an addon calling Show() taints the game's OnShow
-- (reported). A widget method the handler calls is still the widget's own.
local gs = CreateFrame("Frame", "GameS")
T.gameScript(gs, "OnShow", function(self)
    self.gameOnShowField = (self.gameOnShowField or 0) + 1
    self:SetID(7)
end)
gs:Hide()
local knownS = T.rememberFields({ gs })
gs:Show()
T.eq(T.fieldsWritten({ gs }, knownS), "", "the game's OnShow run by the test's Show(): the game's own write")
gs:Hide()
gs.gameOnShowField, gs.id = nil, nil
addonRuns(gs.Show, gs)
T.eq(T.fieldsWritten({ gs }, knownS), "GameS.gameOnShowField",
    "the game's OnShow run by an addon's Show(): tainted, reported (its SetID still the widget's own)")
-- A per-area mock's own widget method (T.widgetMethods): the widget's own.
local ge = CreateFrame("Frame", "GameE")
ge.SetThing = function(self, v) self.thing = v end
T.widgetMethods(ge)
local knownE = T.rememberFields({ ge })
addonRuns(ge.SetThing, ge, 1)
T.eq(T.fieldsWritten({ ge }, knownE), "", "a per-area mock's widget method writes the widget's own state")
-- A key the mock wrote, cleared by a test, then written by an addon.
local gf = CreateFrame("Frame", "GameF")
local knownF = T.rememberFields({ gf })
gf:SetID(5)
T.check(T.mockWrote[gf].id, "(the mock wrote id)")
gf.id = nil
addonWrites(gf, "id")
T.eq(T.fieldsWritten({ gf }, knownF), "GameF.id", "a key gone and written again by an addon is the addon's")
T.cstate(gf, "id", 6)
T.eq(T.fieldsWritten({ gf }, knownF), "", "T.cstate writes the widget's own state")
print("said this")
T.check(T.said("said th") and not T.said("said."), "T.said finds plain text")
T.eq(T.rgb({ 1, 0.5, 0, 1 }), "1,0.5,0", "T.rgb")
T.settingsStub()
T.eq(Settings.RegisterCanvasLayoutCategory("f", "Fathom").name, "Fathom", "T.settingsStub registers a page")

-- Hooks are listed per script, and still run after the script.
local order = {}
loose:SetScript("OnShow", function() order[#order + 1] = "script" end)
loose:HookScript("OnShow", function() order[#order + 1] = "hook" end)
loose:Hide(); loose:Show()
T.eq(#loose.hooks.OnShow, 1, "a hook is listed")
T.eq(table.concat(order, ","), "script,hook", "and runs after the script")

-- Secure hooks: like the client, a hook runs as addon code even when the
-- game's secure code called the hooked function, so a protected call it
-- makes in combat is recorded; the game's own call is not. The same with
-- T.trackHooks, which also lists and counts the hooks.
local function hookedShow(tracked)
    T.reset()
    local hooked, hookCount = {}, {}
    if tracked then hooked, hookCount = T.trackHooks() end
    local secureBtn = CreateFrame("Button", "FathomTestSecure", UIParent, "SecureUnitButtonTemplate")
    secureBtn:Hide()
    local game = { Update = function() secureBtn:Show() end }
    _G.FathomTestUpdate = function() end
    hooksecurefunc(game, "Update", function() secureBtn:Show() end)
    hooksecurefunc(game, "Update", function() end)
    hooksecurefunc("FathomTestUpdate", function() end)
    T.world.combat = true
    T.secure(game.Update)
    T.world.combat = false
    return table.concat(T.world.secureCalls, ","), hooked, hookCount, game
end
T.eq((hookedShow(false)), "Show(FathomTestSecure)", "a hook's protected call in combat is recorded, the game's own is not")
local calls, hooked, hookCount, game = hookedShow(true)
T.eq(calls, "Show(FathomTestSecure)", "the same with T.trackHooks")
T.check(hooked[game] and hooked[game].Update, "the hooked table and key are listed")
T.eq(hookCount[game].Update, 2, "each hook is counted")
T.check(hooked[_G].FathomTestUpdate, "a global hooked by name is listed under _G")
T.reset()

-- Macros can't be written in combat.
T.world.combat = true
T.raises(function() CreateMacro("M", 134400, "/dance", true) end, "ADDON_ACTION_BLOCKED", "CreateMacro refused in combat")
T.eq(T.world.secureCalls[1], "CreateMacro", "and noted")
T.world.combat = false
T.eq(CreateMacro("M", 134400, "/dance", true), 1, "out of combat it works")
T.eq((select(2, GetMacroInfo(1))), 133950, "a ? macro reports the picture it shows")

-- Chat lockdown: search results, your listing and applicants go secret.
T.world.results[1] = { info = { leaderName = "Lead", activityIDs = { 10 } }, players = {}, counts = {} }
T.world.entry = { activityIDs = { 10 }, generalPlaystyle = 2 }
T.world.applicants[7] = { info = { applicantID = 7, comment = "hi" }, members = { { name = "Asker", class = "MAGE", level = 30 } } }
T.eq(C_LFGList.GetActiveEntryInfo().generalPlaystyle, 2, "readable out of lockdown")
T.world.lockdown = true
T.check(C_ChatInfo.InChatMessagingLockdown(), "lockdown reported")
local entry = C_LFGList.GetActiveEntryInfo()
T.check(type(entry) == "table" and S.is(entry.generalPlaystyle) and S.is(entry.activityIDs[1]), "the active entry's fields are secret")
T.check(S.is(C_LFGList.GetApplicantInfo(7).comment), "an applicant's fields are secret")
local name, class = C_LFGList.GetApplicantMemberInfo(7, 1)
T.check(S.is(name) and S.is(class), "applicant member info is secret")
T.check(S.is(C_LFGList.GetSearchResultInfo(1).leaderName), "search results are secret")
T.world.lockdownTables = true
entry = C_LFGList.GetActiveEntryInfo()
T.check(type(entry) == "table" and S.is(entry.activityIDs), "W.lockdownTables: nested tables secret as a whole")

-- A standalone build loads from its real TOC: Shared/ files from the
-- build's shared list, Setup.lua from its own folder, the rest from the
-- module.
T.reset()
local lns = T.loadStandalone("Larder")
local loaded = table.concat(T.loadedFiles, " ")
T.check(loaded:find("Fathom/Kit.lua", 1, true) and loaded:find("Standalone/Host.lua", 1, true), "shared files from tools/standalones.lua")
T.check(loaded:find("Larder/Setup.lua", 1, true) and loaded:find("Fathom_Larder/Core.lua", 1, true), "setup and module code")
T.check(not loaded:find("FathomSetup.lua", 1, true), "never the Fathom-only setup")
T.check(lns.host and not lns.host.isFathom, "with the standalone host")
T.eq(C_AddOns.GetAddOnMetadata("Larder", "Version"), T.readToc("Larder/Larder.toc").Version, "metadata from its TOC")

-- The mocks' font objects (R4.9): one table taken from the live source
-- (tests/lib/fonts.lua), so every per-area mock makes the same object,
-- whichever loads first.
for _, lib in ipairs({ "alerts", "auras", "character", "damagemeter", "loot", "spellbook" }) do dofile("tests/lib/" .. lib .. ".lua")(T) end
local function fontsAfter(order)
    T.reset()
    for _, install in ipairs(order) do T[install]() end
    local out = {}
    for name in pairs(T.FONTS) do
        local f = rawget(_G, name)
        if type(f) == "table" then
            local c = f.textColor
            out[#out + 1] = name .. "=" .. table.concat(f.font, ",") .. "/" .. T.rgb(c)
        end
    end
    table.sort(out)
    return table.concat(out, " ")
end
local ORDER = { "installAlerts", "installAuras", "installDamageMeter", "installLoot", "installCharacterFrame", "installSpellBook", "installObjectiveTracker",
    "installWorldMap" }
local forwards = fontsAfter(ORDER)
local backwards = {}
for i = #ORDER, 1, -1 do backwards[#backwards + 1] = ORDER[i] end
T.eq(fontsAfter(backwards), forwards, "the font objects don't depend on which mock loads first")
local made, listed = 0, 0
for name, spec in pairs(T.FONTS) do
    listed = listed + 1
    local f = rawget(_G, name)
    if type(f) == "table" then
        made = made + 1
        T.eq(table.concat(f.font, ","), table.concat({ spec[1], spec[2], spec[3] }, ","), name .. ": live's font, size and outline")
    end
end
T.eq(made, listed, "every listed font object is used by a mock")
T.eq(_G.GameFontNormalSmall.font[2], 10, "GameFontNormalSmall is 10, as live (the tracker world said 12)")
T.eq(table.concat(_G.NumberFontNormal.font, ","), "Fonts\\ARIALN.TTF,14,OUTLINE", "NumberFontNormal: ARIALN 14, outlined")
T.raises(function() T.mockKit({ frames = {}, keys = {} }).fontObject("NoSuchFont") end, "not in tests/lib/fonts.lua",
    "a font object live doesn't list needs its own size")

-- The bag-slot bank mode (T.bagSlotBank): WoW Forever's bank.
do
    T.reset()
    local B = T.bagSlotBank()
    T.world.money = 50000
    T.check(Enum.BagIndex.CharacterBankTab_9 == 14 and Enum.BagIndex.AccountBankTab_1 == nil, "tabs 1 to 9 are bags 6 to 14, no warband")
    T.eq(C_Bank.FetchNumPurchasedBankTabs(0), 2, "two tabs bought")
    T.eq(C_Bank.BankBagTypeAndIDToInvSlot(0, 7), 69, "bag 7 is inventory slot 69")
    T.eq(C_Bank.BankBagTypeAndIDToInvSlot(2, 7), nil, "the call answers for the character bank only")
    T.eq(C_Bank.FetchNextPurchasableBankTabData(0).tabCost, 10000, "the next tab's price")
    -- Answered at once.
    C_Bank.PurchaseBankTab(0)
    T.check(B.purchases == 1 and #B.bought == 3 and T.world.money == 40000, "a purchase answered at once: bought, paid")
    -- Answered late.
    B.delay = true
    C_Bank.PurchaseBankTab(0)
    T.check(B.purchases == 2 and #B.bought == 3 and T.world.money == 30000, "a delayed purchase: paid, not bought yet")
    B.answer()
    T.eq(#B.bought, 4, "and bought when answered")
    B.delay = false
    -- Blocked: no gold, no tab, no error.
    B.blocked = true
    local ok = pcall(C_Bank.PurchaseBankTab, 0)
    T.check(ok and B.purchases == 2 and #B.bought == 4 and T.world.money == 30000, "a blocked purchase does nothing")
    B.blocked = false
    -- Throwing.
    B.throw = true
    T.check(not pcall(C_Bank.PurchaseBankTab, 0) and #B.bought == 4, "a throwing purchase errors and buys nothing")
    B.throw = false
    B.cost, B.afford = 99999, nil
    T.eq(C_Bank.FetchNextPurchasableBankTabData(0).canAfford, false, "canAfford follows the gold")
end

T.done("harness")
