-- Smoke tests for the secrets probe (Fettle_Probe, roadmap 1.4).
local T = dofile("tests/lib/wow.lua")

T.world.units.player = { health = 80, maxHealth = 100, power = 50, maxPower = 100, name = "Tester" }
T.world.units.target = { health = 10, maxHealth = 20, cast = { name = "Frostbolt", startMs = 1000, endMs = 3000, notInterruptible = false } }
T.world.auras.player = { { auraInstanceID = 3, spellId = 139, name = "Renew", icon = 1, duration = 15, expirationTime = 1015 } }
local ns = T.loadAddon("Fettle_Probe")
T.check(type(ns.run) == "function", "probe loads")
T.check(SlashCmdList.FETTLEPROBE ~= nil, "slash command registered")

-- Out of combat run records plain results.
SlashCmdList.FETTLEPROBE("")
T.check(next(FettleProbeDB.results) ~= nil, "results saved")
local text = ""
for line in pairs(FettleProbeDB.results) do text = text .. line .. "\n" end
T.check(text:find("nocombat/none | UnitHealth(player) | ok: SECRET", 1, true), "UnitHealth recorded as secret: " .. text:sub(1, 300))
T.check(text:find("aura field spellId (player,HELPFUL) | ok: number", 1, true), "aura fields readable out of combat")
T.check(text:find("Frame:SetShown(UnitInRange) (expected to fail) | ERROR", 1, true), "SetShown with a secret recorded as an error")
T.check(not text:find("PROBE BUG", 1, true), "no probe bugs out of combat")
-- Cast bar assumptions (CastBar.lua): a cast's duration object is secret
-- and refused by SetTimerDuration with an error.
T.check(text:find("UnitCastingDuration while casting | ok: SECRET", 1, true), "cast duration secrecy recorded")
T.check(text:find("StatusBar:SetTimerDuration(UnitCastingDuration) | ERROR", 1, true), "a refused timer recorded as an error")
-- The heal prediction calculator (3.3): methods, default modes, enums and
-- what each read returns.
T.check(text:find("calculator:GetDamageAbsorbs exists | true", 1, true), "calculator methods recorded")
T.check(text:find("calculator:GetDamageAbsorbClampMode() default | 2", 1, true), "a fresh calculator's clamp mode recorded")
T.check(text:find("Enum.UnitDamageAbsorbClampMode | MaximumHealth=2,MissingHealth=0,MissingHealthWithoutIncomingHeals=1", 1, true),
    "the clamp mode enum recorded")
T.check(text:find("calculator:GetIncomingHeals() after (player,player) | ok: number,number,number,boolean", 1, true),
    "the incoming heals' four values recorded")
T.check(text:find("calculator:GetDamageAbsorbs() after (player,player) | ok: number,boolean", 1, true),
    "the absorbs' two values recorded")
-- R3.4 (for 1.4b): whether the client lets addon code compare a secret
-- with nil. Lua 5.1 (and so the mock) allows it; a real client may raise,
-- which the probe records as an error instead.
T.check(text:find("nocombat/none | secret == nil (number, UnitHealth(player)) | allowed: == nil gives false, ~= nil gives true", 1, true),
    "secret == nil recorded for a secret number")
T.check(text:find("nocombat/none | secret == nil (number, UnitHealth(target)) | allowed:", 1, true),
    "the target's health tried too")
T.check(text:find("nocombat/none | secret == nil (number, UnitHealth(party1)) |", 1, true), "and party1's")
T.check(text:find("nocombat/none | issecretvalue(nil) | ok: boolean", 1, true), "issecretvalue(nil) recorded")
T.check(text:find("nocombat/none | secret == nil (boolean, calculator clamped) | not secret here", 1, true),
    "a value that isn't secret is not taken for an answer")
T.check(text:find("Fettle heal prediction calculator last error", 1, true) == nil, "no Fettle loaded: no Fettle lines")

-- In combat with restricted auras that error, the probe records errors and
-- never throws itself.
T.world.aurasSecret, T.world.auraCallsError = true, true
T.enterCombat()
T.advance(2)
text = ""
for line in pairs(FettleProbeDB.results) do text = text .. line .. "\n" end
T.check(text:find("combat/none | GetAuraDataByIndex(player,HELPFUL) | ERROR", 1, true), "aura error recorded in combat")
T.check(text:find("combat/none | cast bar from UnitCastingInfo times | ok", 1, true), "cast bar check recorded")
T.check(text:find("combat/none | secret == nil (boolean, calculator clamped) | allowed: == nil gives false, ~= nil gives true", 1, true),
    "in combat the calculator's clamped answer is secret: recorded")
T.check(not text:find("PROBE BUG", 1, true), "no probe bugs in combat: " .. (text:match("[^\n]*PROBE BUG[^\n]*") or ""))

-- Secret aura payloads never break the event handler.
T.world.auraCallsError = false
T.fire("UNIT_AURA", "player", T.Secret.new({ addedAuras = {} }))
text = ""
for line in pairs(FettleProbeDB.results) do text = text .. line .. "\n" end
T.check(text:find("UNIT_AURA updateInfo (player) | SECRET", 1, true), "secret updateInfo recorded")

-- A client that refuses secret == nil: recorded as an error, no probe bug.
T.reset()
T.world.units.player = { health = 80, maxHealth = 100, power = 50, maxPower = 100, name = "Tester" }
ns = T.loadAddon("Fettle_Probe")
-- The hook reads the probe's own source to see its comparisons.
local unhook = T.Secret.strictNil("Probe%.lua$")
FettleProbeDB.results = {}
-- And a client whose issecretvalue refuses nil, and whose UnitHealth
-- fails for the target.
T.world.strictIsSecret = true
local realHealth = _G.UnitHealth
_G.UnitHealth = function(u) if u == "target" then error("no target") end return realHealth(u) end
SlashCmdList.FETTLEPROBE("")
_G.UnitHealth = realHealth
T.world.strictIsSecret = false
unhook()
text = ""
for line in pairs(FettleProbeDB.results) do text = text .. line .. "\n" end
T.check(text:find("secret == nil (number, UnitHealth(player)) | ERROR: attempt to compare a secret value with nil", 1, true),
    "a client that refuses it: recorded as an error (" .. (text:match("[^\n]*secret == nil %(number[^\n]*") or "none") .. ")")
T.check(text:find("| issecretvalue(nil) | ERROR: issecretvalue: bad argument #1", 1, true),
    "issecretvalue refusing nil recorded as an error")
T.check(text:find("| secret == nil (number, UnitHealth(target)) | setup failed: no target", 1, true),
    "a failed setup recorded apart from the answer")
T.check(not text:find("PROBE BUG", 1, true), "no probe bugs on a strict client: " .. (text:match("[^\n]*PROBE BUG[^\n]*") or ""))

-- With Fettle loaded: why its calculator isn't in use, and the last
-- errors from it and from the getters (R3.4: a failed call no longer
-- drops it, so the error is kept apart).
_G.Fettle = { UnitBars = { calculatorError = "UnitBars.lua:1: refused party1" } }
SlashCmdList.FETTLEPROBE("")
_G.Fettle = nil
text = ""
for line in pairs(FettleProbeDB.results) do text = text .. line .. "\n" end
T.check(text:find("| Fettle heal prediction calculator dropped | no", 1, true), "in use: not dropped")
T.check(text:find("| Fettle heal prediction calculator last error | UnitBars.lua:1: refused party1", 1, true),
    "the calculator's last error recorded")
T.check(text:find("| Fettle heal prediction getters last error | none", 1, true), "the getters never failed")

-- The report window builds.
SlashCmdList.FETTLEPROBE("show")
T.check(FettleProbeWindow and FettleProbeWindow.edit.text:find("Fettle Probe report", 1, true), "report window shows text")

-- The probe is never shipped in the Fettle zip.
local f = io.open("tools/build.lua"); local src = f:read("*a"); f:close()
T.check(src:find("Fettle_Probe = true", 1, true), "build excludes the probe")

T.done("probe")
