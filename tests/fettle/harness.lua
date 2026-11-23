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
T.eq(tostring(s), "<secret>", "tostring stays printable for messages")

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
T.raises(function() bar:SetTimerDuration(1) end, "Blizzard", "SetTimerDuration refuses addon secrets")

-- Aura calls error when restricted and the client would refuse them.
T.world.auras.player = { { auraInstanceID = 7, spellId = 139, name = "Renew", duration = 15, expirationTime = 1015 } }
T.check(C_UnitAuras.GetAuraDataByIndex("player", 1, "HELPFUL").spellId == 139, "auras readable out of combat")
T.world.aurasSecret = true
T.check(issecretvalue(C_UnitAuras.GetAuraDataByIndex("player", 1, "HELPFUL").spellId), "aura fields secret when restricted")
T.world.auraCallsError = true
T.raises(function() C_UnitAuras.GetAuraDataByIndex("player", 1) end, "cannot be accessed", "aura call errors when restricted")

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
out, code = lint("local name, _, _, startMs = UnitCastingInfo(u)\nlocal x = cache[startMs]\nif name then end\n")
T.check(code == 1 and out:find("table key", 1, true) and not out:find("name (from", 1, true), "flags keys, ignores non-secret returns: " .. out)
out, code = lint("local hp = UnitHealth(u)\nbar:SetValue(hp)\nif hp == 0 then end -- secret-ok: test\n")
T.check(code == 0, "passes widget use and secret-ok lines: " .. out)
os.execute("rm -rf '" .. dir .. "'")

T.done("harness")
