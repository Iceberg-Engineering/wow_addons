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

-- In combat with restricted auras that error, the probe records errors and
-- never throws itself.
T.world.aurasSecret, T.world.auraCallsError = true, true
T.enterCombat()
T.advance(2)
text = ""
for line in pairs(FettleProbeDB.results) do text = text .. line .. "\n" end
T.check(text:find("combat/none | GetAuraDataByIndex(player,HELPFUL) | ERROR", 1, true), "aura error recorded in combat")
T.check(text:find("combat/none | cast bar from UnitCastingInfo times | ok", 1, true), "cast bar check recorded")
T.check(not text:find("PROBE BUG", 1, true), "no probe bugs in combat: " .. (text:match("[^\n]*PROBE BUG[^\n]*") or ""))

-- Secret aura payloads never break the event handler.
T.world.auraCallsError = false
T.fire("UNIT_AURA", "player", T.Secret.new({ addedAuras = {} }))
text = ""
for line in pairs(FettleProbeDB.results) do text = text .. line .. "\n" end
T.check(text:find("UNIT_AURA updateInfo (player) | SECRET", 1, true), "secret updateInfo recorded")

-- The report window builds.
SlashCmdList.FETTLEPROBE("show")
T.check(FettleProbeWindow and FettleProbeWindow.edit.text:find("Fettle Probe report", 1, true), "report window shows text")

-- The probe is never shipped in the Fettle zip.
local f = io.open("tools/build.lua"); local src = f:read("*a"); f:close()
T.check(src:find("Fettle_Probe = true", 1, true), "build excludes the probe")

T.done("probe")
