-- Smoke tests for the secrets probe (Fathom_Probe, roadmap 1.4).
local T = dofile("tests/lib/wow.lua")

T.world.units.player = { health = 80, maxHealth = 100, power = 50, maxPower = 100, name = "Tester" }
T.world.units.target = { health = 10, maxHealth = 20, cast = { name = "Frostbolt", startMs = 1000, endMs = 3000, notInterruptible = false } }
T.world.auras.player = { { auraInstanceID = 3, spellId = 139, name = "Renew", icon = 1, duration = 15, expirationTime = 1015 } }
local ns = T.loadAddon("Fathom_Probe")
T.check(type(ns.run) == "function", "probe loads")
T.check(SlashCmdList.FATHOMPROBE ~= nil, "slash command registered")

-- Out of combat run records plain results.
SlashCmdList.FATHOMPROBE("")
T.check(next(FathomProbeDB.results) ~= nil, "results saved")
local text = ""
for line in pairs(FathomProbeDB.results) do text = text .. line .. "\n" end
T.check(text:find("nocombat/none | UnitHealth(player) | ok: SECRET", 1, true), "UnitHealth recorded as secret: " .. text:sub(1, 300))
T.check(text:find("aura field spellId (player,HELPFUL) | ok: number", 1, true), "aura fields readable out of combat")
T.check(text:find("Frame:SetShown(UnitInRange) (expected to fail) | ERROR", 1, true), "SetShown with a secret recorded as an error")
T.check(not text:find("PROBE BUG", 1, true), "no probe bugs out of combat")
-- Cast bar assumptions (CastBar.lua): a cast's duration object, plain in
-- game (2026-11-25) and in the mock, and taken by SetTimerDuration; the
-- unit is in the label.
T.check(text:find("UnitCastingDuration(target) while casting | ok: table", 1, true), "cast duration recorded, with the unit")
T.check(text:find("StatusBar:SetTimerDuration(UnitCastingDuration(target)) | ok: taken", 1, true), "a timer taken recorded as taken")
T.check(text:find("StatusBar:SetTimerDuration(UnitCastingDuration(player)) | ok: not casting", 1, true),
    "and no cast told apart from a taken timer")
-- Values, not only kinds, and "|" doubled so filters read as written.
T.check(text:find("nocombat/none | C_Secrets.ShouldAurasBeSecret() | ok: false", 1, true), "whether auras are secret, as a value")
T.check(text:find("(player,HARMFUL||RAID)", 1, true) and not text:find("HARMFUL|RAID)", 1, true), "filters with | doubled")
-- The heal prediction calculator (3.3): methods, default modes, enums and
-- what each read returns.
T.check(text:find("calculator:GetDamageAbsorbs exists | true", 1, true), "calculator methods recorded")
T.check(text:find("calculator:GetDamageAbsorbClampMode() default | 0", 1, true), "a fresh calculator's clamp mode recorded")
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
T.check(text:find("Fathom heal prediction calculator last error", 1, true) == nil, "no Fathom loaded: no Fathom lines")

-- The aura container for addons (2.14): made once, pointed at the target,
-- rebuilt; said in chat, out of combat and in it.
T.check(text:find("nocombat/none | CreateFrame(AuraContainer, CustomAuraContainerTemplate) | ok", 1, true), "container made")
T.check(text:find("nocombat/none | AuraContainer:SetUnit(player then target) | ok: string", 1, true), "SetUnit recorded")
T.check(text:find("nocombat/none | AuraContainer:UpdateAllAuras() | ok", 1, true), "UpdateAllAuras recorded")
T.check(text:find("nocombat/none | AuraContainer button:SetAlpha (refused while auras are secret) | ok", 1, true),
    "a button open to addon code out of combat")
T.check(T.said("aura container (out of combat, made nocombat): create ok, SetUnit(target) ok, UpdateAllAuras ok."),
    "the result said in chat")
T.eq(#T.world.auraContainers, 1, "one container")
-- Values, not kinds: the icon count, whether auras are secret, and when the
-- container was made.
T.check(text:find("nocombat/none | AuraContainer:GetAuraGroupFrameCount(d) | ok: 10", 1, true), "the icon count as a number")
T.check(text:find("nocombat/none | C_Secrets.ShouldAurasBeSecret() (container run) | ok: false", 1, true),
    "auras not secret on the container run, as a value")
T.check(text:find("nocombat/none | aura container made in | nocombat", 1, true), "where the container was made")

-- In combat with restricted auras that error, the probe records errors and
-- never throws itself.
T.world.aurasSecret, T.world.auraCallsError = true, true
T.enterCombat()
T.advance(2)
text = ""
for line in pairs(FathomProbeDB.results) do text = text .. line .. "\n" end
T.check(text:find("combat/none | GetAuraDataByIndex(player,HELPFUL) | ERROR", 1, true), "aura error recorded in combat")
T.check(text:find("combat/none | cast bar from UnitCastingInfo times | ok", 1, true), "cast bar check recorded")
T.check(text:find("combat/none | secret == nil (boolean, calculator clamped) | allowed: == nil gives false, ~= nil gives true", 1, true),
    "in combat the calculator's clamped answer is secret: recorded")
T.check(not text:find("PROBE BUG", 1, true), "no probe bugs in combat: " .. (text:match("[^\n]*PROBE BUG[^\n]*") or ""))
T.check(text:find("combat/none | AuraContainer:UpdateAllAuras() | ok", 1, true), "the container rebuilt in combat")
T.check(text:find("combat/none | AuraContainer button:SetAlpha (refused while auras are secret) | ERROR", 1, true),
    "a button refused while auras are secret")
T.check(T.said("aura container (in combat, made nocombat): SetUnit(target) ok, UpdateAllAuras ok."), "said in combat too")
T.check(text:find("combat/none | C_Secrets.ShouldAurasBeSecret() (container run) | ok: true", 1, true), "auras secret in combat, as a value")
T.check(text:find("combat/none | aura container made in | nocombat", 1, true), "made out of combat, recorded in combat")
T.eq(#T.world.auraContainers, 1, "still one container")

-- Secret aura payloads never break the event handler.
T.world.auraCallsError = false
T.fire("UNIT_AURA", "player", T.Secret.new({ addedAuras = {} }))
text = ""
for line in pairs(FathomProbeDB.results) do text = text .. line .. "\n" end
T.check(text:find("UNIT_AURA updateInfo (player) | SECRET", 1, true), "secret updateInfo recorded")

-- A client that refuses secret == nil: recorded as an error, no probe bug.
T.reset()
T.world.units.player = { health = 80, maxHealth = 100, power = 50, maxPower = 100, name = "Tester" }
ns = T.loadAddon("Fathom_Probe")
-- The hook reads the probe's own source to see its comparisons.
local unhook = T.Secret.strictNil("Probe%.lua$")
FathomProbeDB.results = {}
-- And a client whose issecretvalue refuses nil, and whose UnitHealth
-- fails for the target.
T.world.strictIsSecret = true
local realHealth = _G.UnitHealth
_G.UnitHealth = function(u) if u == "target" then error("no target") end return realHealth(u) end
SlashCmdList.FATHOMPROBE("")
_G.UnitHealth = realHealth
T.world.strictIsSecret = false
unhook()
text = ""
for line in pairs(FathomProbeDB.results) do text = text .. line .. "\n" end
T.check(text:find("secret == nil (number, UnitHealth(player)) | ERROR: attempt to compare a secret value with nil", 1, true),
    "a client that refuses it: recorded as an error (" .. (text:match("[^\n]*secret == nil %(number[^\n]*") or "none") .. ")")
T.check(text:find("| issecretvalue(nil) | ERROR: issecretvalue: bad argument #1", 1, true),
    "issecretvalue refusing nil recorded as an error")
T.check(text:find("| secret == nil (number, UnitHealth(target)) | setup failed: no target", 1, true),
    "a failed setup recorded apart from the answer")
T.check(not text:find("PROBE BUG", 1, true), "no probe bugs on a strict client: " .. (text:match("[^\n]*PROBE BUG[^\n]*") or ""))

-- With Fathom loaded: why its calculator isn't in use, and the last
-- errors from it and from the getters (R3.4: a failed call no longer
-- drops it, so the error is kept apart).
_G.Fathom = { UnitBars = { calculatorError = "UnitBars.lua:1: refused party1" } }
SlashCmdList.FATHOMPROBE("")
_G.Fathom = nil
text = ""
for line in pairs(FathomProbeDB.results) do text = text .. line .. "\n" end
T.check(text:find("| Fathom heal prediction calculator dropped | no", 1, true), "in use: not dropped")
T.check(text:find("| Fathom heal prediction calculator last error | UnitBars.lua:1: refused party1", 1, true),
    "the calculator's last error recorded")
T.check(text:find("| Fathom heal prediction getters last error | none", 1, true), "the getters never failed")

-- The report window builds.
SlashCmdList.FATHOMPROBE("show")
T.check(FathomProbeWindow and FathomProbeWindow.edit.text:find("Fathom Probe report", 1, true), "report window shows text")

-- The probe is never shipped in the Fathom zip.
local f = io.open("tools/build.lua"); local src = f:read("*a"); f:close()
T.check(src:find("Fathom_Probe = true", 1, true), "build excludes the probe")


-- With Fathom loaded, the probe makes its container the way Fathom does
-- (Fathom.AuraRow.New) and lists the steps the game refused inside its
-- initializeFrame (which securecallfunction would otherwise hide).
T.reset()
T.world.units.player = { name = "Tester", class = "PRIEST", isPlayer = true, health = 80, maxHealth = 100, power = 50, maxPower = 100 }
T.world.units.target = { name = "Boar", isPlayer = false, reaction = 2, health = 10, maxHealth = 10, level = 10 }
local F = T.loadAddon("Fathom")
ns = T.loadAddon("Fathom_Probe")
T.login()
FathomProbeDB.results = {}
-- A client whose button refuses SetDispelTypeText.
local realNew = CreateFrame
local refused = 0
_G.CreateFrame = function(kind, ...)
    local f = realNew(kind, ...)
    if kind == "AuraContainer" then
        local add = f.AddAuraGroup
        f.AddAuraGroup = function(c, key, filter, o)
            local init = o.initializeFrame
            o.initializeFrame = function(b)
                b.SetDispelTypeText = function() refused = refused + 1 error("refused") end
                return init(b)
            end
            return add(c, key, filter, o)
        end
    end
    return f
end
SlashCmdList.FATHOMPROBE("")
_G.CreateFrame = realNew
text = ""
for line in pairs(FathomProbeDB.results) do text = text .. line .. "\n" end
T.check(text:find("nocombat/none | Fathom.AuraRow.New(target, 3 rows) | ok", 1, true), "made through Fathom.AuraRow")
T.eq(#T.world.auraContainers, 1, "one container, Fathom's way")
local pc = T.world.auraContainers[1]
T.check(pc.groups.d and pc.groups.o and pc.groups.b, "mine, others' and buffs rows")
T.eq(pc.groups.o.candidateFilters and pc.groups.o.candidateFilters.isFromPlayerOrPlayerPet, false, "others' row: creatures' debuffs only")
T.check(refused > 0, "the refusing step ran")
T.check(text:find("Fathom.AuraRow refused steps | SetDispelTypeText: ", 1, true),
    "the refused step listed: " .. (text:match("[^\n]*refused steps[^\n]*") or "none"))
T.check(T.said("button steps FAILED: SetDispelTypeText"), "and said in chat")
T.check(T.said("put a DoT on it and fight"), "the DoT hint printed out of combat")
-- In combat: Fathom's Apply, SetShown and Refresh, without errors.
T.world.aurasSecret = true
T.enterCombat()
SlashCmdList.FATHOMPROBE("")
text = ""
for line in pairs(FathomProbeDB.results) do text = text .. line .. "\n" end
T.check(text:find("combat/none | AuraRow handle:Apply (group setters) in combat | ok", 1, true), "Apply in combat")
T.check(text:find("combat/none | AuraRow handle:SetShown(false then true) in combat | ok", 1, true), "SetShown in combat")
T.check(text:find("combat/none | AuraRow handle:Refresh() in combat | ok", 1, true), "Refresh in combat")
T.check(T.said("Apply ok, SetShown ok, Refresh ok"), "said in combat")
T.check(not text:find("PROBE BUG", 1, true), "no probe bugs with Fathom: " .. (text:match("[^\n]*PROBE BUG[^\n]*") or ""))
T.eq(#T.world.auraContainers, 1, "still one container")
T.leaveCombat()
T.world.aurasSecret = false
_G.Fathom = nil
F = nil

T.done("probe")
