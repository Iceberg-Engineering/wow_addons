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

-- The Huddle location check: what the client tells addon code about where a
-- listed Looking-For-Group player is. Field names and kinds only, never values.
local HL = "Huddle location: "
local L1, L2 = HL .. "search results", HL .. "C_LFGList.GetSearchResultInfo fields"
local L3 = HL .. "C_LFGList.GetSearchResultPlayerInfo(result, 1) fields"
local L4 = HL .. "C_LFGList.GetSearchResultLeaderInfo fields"
local L5 = HL .. "C_LFGList.GetActivityInfoTable(listed activity) fields"
local L6 = HL .. "C_LFGList place-sounding functions"
local L7, L8, L9 = HL .. "C_FriendList.SendWho exists", HL .. "C_FriendList.GetWhoInfo exists", HL .. "C_FriendList.SetWhoToUi exists"
local L10 = HL .. "C_EncounterJournal.GetDungeonEntrancesForMap(player's map)"

local function freshProbe()
    T.reset()
    T.world.units.player = { health = 80, maxHealth = 100, power = 50, maxPower = 100, name = "Tester" }
    T.loadAddon("Fathom_Probe")
    SlashCmdList.FATHOMPROBE("clear")
end

-- The outcome of one check under a context prefix, or nil.
local function outcome(label, ctx)
    local head = (ctx or "nocombat/none") .. " | " .. label .. " | "
    for line in pairs(FathomProbeDB.results) do
        if line:sub(1, #head) == head then return line:sub(#head + 1) end
    end
end
-- The failure message always names the check (label) and what was recorded.
local function expect(label, want, ctx, why)
    local got = outcome(label, ctx)
    T.check(got == want, (why or "") .. " [" .. (ctx or "nocombat/none") .. " | " .. label .. "]: expected ["
        .. tostring(want) .. "] got [" .. tostring(got) .. "]")
end
local function allText()
    local t = {}
    for line in pairs(FathomProbeDB.results) do t[#t + 1] = line end
    table.sort(t)
    return table.concat(t, "\n")
end
local function noHuddleErrors(why)
    for line in pairs(FathomProbeDB.results) do
        if line:find(HL, 1, true) and line:find("ERROR", 1, true) then
            T.check(false, why .. ": error in a Huddle location line: " .. line)
        end
    end
    T.check(not allText():find("PROBE BUG", 1, true), why .. ": probe bug: " .. (allText():match("[^\n]*PROBE BUG[^\n]*") or ""))
end

-- o: name, isLeader (default true), area (areaName), activity (activity ID,
-- default 10), comment, friendly (newPlayerFriendly), level, class, role.
local function addResult(id, o)
    local W = T.world
    o = o or {}
    local player = { name = o.name or "Alpha", level = o.level or 36, classFilename = o.class or "WARRIOR", isLeader = o.isLeader ~= false,
        lfgRoles = { tank = false, healer = false, dps = true }, assignedRole = o.role or "DAMAGER" }
    if o.area ~= nil then player.areaName = o.area end
    W.results[id] = {
        info = { searchResultID = id, leaderName = o.name or "Alpha", numMembers = 1, activityIDs = { o.activity or 10 },
            generalPlaystyle = 2, comment = o.comment or "", age = 60, isDelisted = false, hasSelf = false,
            newPlayerFriendly = o.friendly },
        players = { player },
        counts = {},
    }
    W.order[#W.order + 1] = id
end
-- The world with two results listed: 101, whose leader stands in "Westfall"
-- (newPlayerFriendly = false), and 102, a member list without a leader entry
-- (areaName ""); both list activity 10, which has map 37.
local function twoSoloResults()
    addResult(101, { area = "Westfall", friendly = false })
    addResult(102, { isLeader = false, area = "" })
    T.world.activities[10].mapID = 37
end
-- What the check records for that world and for the cases that change little of it.
local L2two = "table x2: activityIDs:table,age:number,comment:string,generalPlaystyle:number,hasSelf:boolean,isDelisted:boolean,leaderName:string,newPlayerFriendly:boolean/nil,numMembers:number,searchResultID:number"
local L3two = "table x2: areaName:string(empty)/string(non-empty),assignedRole:string,classFilename:string,isLeader:boolean,level:number,lfgRoles:table,name:string"
local L4two = "nil x1, table x1: areaName:string(non-empty),assignedRole:string,classFilename:string,isLeader:boolean,level:number,lfgRoles:table,name:string"
local L5map = "table x1: categoryID:number,fullName:string,mapID:number(non-zero),maxNumPlayers:number,orderIndex:number,shortName:string"
local L5nomap = "table x1: categoryID:number,fullName:string,maxNumPlayers:number,orderIndex:number,shortName:string"
local function checkTwoSoloResults(ctx, why)
    expect(L1, "2 sampled (GetFilteredSearchResults)", ctx, why)
    expect(L2, L2two, ctx, why)
    expect(L3, L3two, ctx, why)
    expect(L4, L4two, ctx, why)
    expect(L5, L5map, ctx, why)
end

-- 1. The default world: no results, no C_FriendList, no C_EncounterJournal.
freshProbe()
SlashCmdList.FATHOMPROBE("")
expect(L1, "none: search in Huddle first, then /probe again", nil, "case 1")
for _, l in ipairs({ L2, L3, L4, L5 }) do expect(l, "no search results", nil, "case 1") end
expect(L6, "none", nil, "case 1")
for _, l in ipairs({ L7, L8, L9 }) do expect(l, "false", nil, "case 1") end
expect(L10, "missing", nil, "case 1")
T.check(not allText():find("PROBE BUG", 1, true), "case 1: no probe bug")
-- Nothing was said in chat about the check.
T.check(not T.said("Huddle location"), "case 1: the check prints nothing to chat")

-- 2. Two results.
freshProbe()
twoSoloResults()
SlashCmdList.FATHOMPROBE("")
checkTwoSoloResults(nil, "case 2")
noHuddleErrors("case 2")
expect(L6, "none", nil, "case 2 L6")

-- 6. The rerun in combat.
T.enterCombat()
T.advance(2)
checkTwoSoloResults("combat/none", "case 6")
T.leaveCombat()

-- 3. Seven results: five sampled, each call once per sampled ID.
freshProbe()
for i = 1, 7 do addResult(200 + i, { name = "P" .. i }) end
SlashCmdList.FATHOMPROBE("")
expect(L1, "5 sampled (GetFilteredSearchResults)", nil, "case 3")
T.eq(T.world.resultReads, 7, "case 3: GetSearchResultInfo called once per listed result (the zone lines scan the list for your own)")
expect(L2, "table x5: activityIDs:table,age:number,comment:string,generalPlaystyle:number,hasSelf:boolean,isDelisted:boolean,leaderName:string,numMembers:number,searchResultID:number", nil, "case 3 L2")

-- 4. Lockdown (every field secret), then nested tables secret too.
local function lockedCase(nested)
    freshProbe()
    addResult(101, { area = "Westfall", friendly = false })
    T.world.activities[10].mapID = 37
    T.world.lockdown = true
    T.world.lockdownTables = nested
end
local L2lock = "table(secret fields) x1: activityIDs:table(secret fields),age:SECRET,comment:SECRET,generalPlaystyle:SECRET,hasSelf:SECRET,isDelisted:SECRET,leaderName:SECRET,newPlayerFriendly:SECRET,numMembers:SECRET,searchResultID:SECRET"
local L3lock = "table(secret fields) x1: areaName:SECRET,assignedRole:SECRET,classFilename:SECRET,isLeader:SECRET,level:SECRET,lfgRoles:table(secret fields),name:SECRET"
lockedCase(false)
SlashCmdList.FATHOMPROBE("")
expect(L2, L2lock, nil, "case 4 L2")
expect(L3, L3lock, nil, "case 4 L3")
expect(L5, "no readable activity ID", nil, "case 4 L5")
noHuddleErrors("case 4")
lockedCase(true)
SlashCmdList.FATHOMPROBE("")
expect(L2, (L2lock:gsub("activityIDs:table%(secret fields%)", "activityIDs:SECRET")), nil, "case 4 nested L2")
expect(L3, (L3lock:gsub("lfgRoles:table%(secret fields%)", "lfgRoles:SECRET")), nil, "case 4 nested L3")
expect(L5, "no readable activity ID", nil, "case 4 nested L5")
noHuddleErrors("case 4 nested")

-- 5. The same under a client that refuses secret == nil and issecretvalue(nil).
lockedCase(false)
local unhookStrict = T.Secret.strictNil("Probe%.lua$")
T.world.strictIsSecret = true
SlashCmdList.FATHOMPROBE("")
T.world.strictIsSecret = false
unhookStrict()
expect(L2, L2lock, nil, "case 5 L2")
expect(L3, L3lock, nil, "case 5 L3")
expect(L5, "no readable activity ID", nil, "case 5 L5")
noHuddleErrors("case 5")

-- 7a. No leader getter.
freshProbe()
twoSoloResults()
C_LFGList.GetSearchResultLeaderInfo = nil
SlashCmdList.FATHOMPROBE("")
expect(L4, "missing", nil, "case 7a")
expect(L2, L2two, nil, "case 7a L2")
expect(L5, L5map, nil, "case 7a L5")
noHuddleErrors("case 7a")

-- 7b. Only GetSearchResults.
freshProbe()
twoSoloResults()
C_LFGList.GetSearchResults = C_LFGList.GetFilteredSearchResults
C_LFGList.GetFilteredSearchResults = nil
SlashCmdList.FATHOMPROBE("")
expect(L1, "2 sampled (GetSearchResults)", nil, "case 7b")
-- A non-function filtered getter falls back too.
freshProbe()
twoSoloResults()
C_LFGList.GetSearchResults = C_LFGList.GetFilteredSearchResults
C_LFGList.GetFilteredSearchResults = "nope"
SlashCmdList.FATHOMPROBE("")
expect(L1, "2 sampled (GetSearchResults)", nil, "case 7b (getter not a function)")

-- 7c. No getter at all.
freshProbe()
twoSoloResults()
C_LFGList.GetFilteredSearchResults = nil
SlashCmdList.FATHOMPROBE("")
expect(L1, "missing", nil, "case 7c")
for _, l in ipairs({ L2, L3, L4, L5 }) do expect(l, "no search results", nil, "case 7c") end
-- A getter that raises, and one whose list is not a table.
freshProbe()
C_LFGList.GetFilteredSearchResults = function() error("no search") end
SlashCmdList.FATHOMPROBE("")
expect(L1, "ERROR: no search", nil, "case 7c getter raises")
freshProbe()
C_LFGList.GetFilteredSearchResults = function() return 0, "text" end
SlashCmdList.FATHOMPROBE("")
expect(L1, "none (list is string)", nil, "case 7c list not a table")

-- 7d. No C_LFGList at all.
freshProbe()
_G.C_LFGList = nil
SlashCmdList.FATHOMPROBE("")
expect(HL .. "C_LFGList", "missing", nil, "case 7d")
for _, l in ipairs({ L1, L2, L3, L4, L5, L6 }) do
    T.check(outcome(l) == nil, "case 7d: " .. l .. " not recorded")
end
for _, l in ipairs({ L7, L8, L9 }) do expect(l, "false", nil, "case 7d") end
expect(L10, "missing", nil, "case 7d")
T.check(not allText():find("PROBE BUG", 1, true), "case 7d: no probe bug")

-- 7e. A missing function is reported before "no search results".
for _, f in ipairs({
    { "GetSearchResultInfo", L2 }, { "GetSearchResultPlayerInfo", L3 },
    { "GetSearchResultLeaderInfo", L4 }, { "GetActivityInfoTable", L5 },
}) do
    freshProbe()
    C_LFGList[f[1]] = nil
    SlashCmdList.FATHOMPROBE("")
    expect(f[2], "missing", nil, "case 7e (no results, no " .. f[1] .. ")")
    for _, l in ipairs({ L2, L3, L4, L5 }) do
        if l ~= f[2] then expect(l, "no search results", nil, "case 7e (no results, no " .. f[1] .. ")") end
    end
end

-- 8. One getter raising does not stop the others.
freshProbe()
twoSoloResults()
C_LFGList.GetSearchResultPlayerInfo = function() error("refused") end
SlashCmdList.FATHOMPROBE("")
expect(L3, "ERROR x2; first error: refused", nil, "case 8 L3")
expect(L2, L2two, nil, "case 8 L2")
expect(L4, L4two, nil, "case 8 L4")

-- 8b. Digits in an error text are masked: IDs never reach a saved line.
freshProbe()
addResult(8675309)
addResult(8675310)
C_LFGList.GetSearchResultPlayerInfo = function(id) error("no result " .. id) end
SlashCmdList.FATHOMPROBE("")
expect(L3, "ERROR x2; first error: no result #", nil, "case 8b L3")
do
    local saved = allText()
    for _, p in ipairs({ "8675309", "8675310" }) do
        T.check(not saved:find(p, 1, true), "case 8b: " .. p .. " in a saved line: " .. (saved:match("[^\n]*" .. p .. "[^\n]*") or ""))
    end
end
freshProbe()
T.world.mapID = 1234
_G.C_EncounterJournal = { GetDungeonEntrancesForMap = function(mapID) error("bad map " .. mapID) end }
SlashCmdList.FATHOMPROBE("")
expect(L10, "ERROR: bad map #", nil, "case 8b L10")
T.check(not allText():find("1234", 1, true), "case 8b: the map ID in a saved line: " .. (allText():match("[^\n]*1234[^\n]*") or ""))

-- 8c. A line whose own code raises is recorded; the other lines go on.
freshProbe()
_G.C_FriendList = setmetatable({}, { __index = function() error("locked") end })
SlashCmdList.FATHOMPROBE("")
for _, l in ipairs({ L7, L8, L9 }) do expect(l, "ERROR: locked", nil, "case 8c") end
expect(L10, "missing", nil, "case 8c L10 still recorded")
freshProbe()
_G.C_FriendList = setmetatable({}, { __index = function() error("locked 4711") end })
SlashCmdList.FATHOMPROBE("")
for _, l in ipairs({ L7, L8, L9 }) do expect(l, "ERROR: locked #", nil, "case 8c digits") end
T.check(not allText():find("4711", 1, true), "case 8c: the digits in a saved line: " .. (allText():match("[^\n]*4711[^\n]*") or ""))
expect(L1, "none: search in Huddle first, then /probe again", nil, "case 8c L1 still recorded")

-- 9. Place-sounding functions: all nine words; only real names with a function value.
freshProbe()
C_LFGList.GetSearchResultZone = function() end
C_LFGList.RequestMapInfo = function() end
C_LFGList.areaTable = {}
C_LFGList["zone list"] = function() end
C_LFGList.GetLocation = function() end
C_LFGList.GetPosition = function() end
C_LFGList.GetDistance = function() end
C_LFGList.GetCoord = function() end
C_LFGList.GetContinent = function() end
C_LFGList.GetInstance = function() end
C_LFGList.GetAreaInfo = function() end
SlashCmdList.FATHOMPROBE("")
expect(L6, "GetAreaInfo,GetContinent,GetCoord,GetDistance,GetInstance,GetLocation,GetPosition,GetSearchResultZone,RequestMapInfo", nil, "case 9")
T.check(not allText():find("zone list", 1, true), "case 9: the key text with a space is not written")

-- 10. C_FriendList: existence only, never called.
freshProbe()
local whoCalls = 0
_G.C_FriendList = { SendWho = function() whoCalls = whoCalls + 1 end, GetWhoInfo = function() whoCalls = whoCalls + 1 end }
SlashCmdList.FATHOMPROBE("")
expect(L7, "true", nil, "case 10 SendWho")
expect(L8, "true", nil, "case 10 GetWhoInfo")
expect(L9, "false", nil, "case 10 SetWhoToUi")
T.eq(whoCalls, 0, "case 10: no who function was called")
T.eq(#T.world.searches, 0, "case 10: no search was started")

-- 11. Dungeon entrances for the player's map.
freshProbe()
T.world.mapID = 1234
do
    local seen, seenUnit
    local realBest = C_Map.GetBestMapForUnit
    C_Map.GetBestMapForUnit = function(unit) seenUnit = unit return realBest(unit) end
    _G.C_EncounterJournal = { GetDungeonEntrancesForMap = function(id)
        seen = id
        return { { areaPoiID = 7, position = { x = 1 }, name = "Entrance", description = "", atlasName = "atlas", journalInstanceID = 9 }, {} }
    end }
    SlashCmdList.FATHOMPROBE("")
    C_Map.GetBestMapForUnit = realBest
    expect(L10, "count 2, first: areaPoiID:number(non-zero),atlasName:string,description:string,journalInstanceID:number(non-zero),name:string,position:table", nil, "case 11")
    T.eq(seen, 1234, "case 11: the stub received the player's map")
    T.eq(seenUnit, "player", "case 11: the map was asked for the unit \"player\"")
end
local function entrance(why, mapID, fn, want)
    freshProbe()
    T.world.mapID = mapID
    _G.C_EncounterJournal = { GetDungeonEntrancesForMap = fn }
    SlashCmdList.FATHOMPROBE("")
    expect(L10, want, nil, why)
end
entrance("case 11 no map", nil, function() return {} end, "no map (nil)")
entrance("case 11 empty", 5, function() return end, "returned nil")
entrance("case 11 empty table", 5, function() return {} end, "count 0")
entrance("case 11 raises", 5, function() error("boom") end, "ERROR: boom")
entrance("case 11 not a table", 5, function() return "text" end, "returned string")
entrance("case 11 entry without fields", 5, function() return { {} } end, "count 1, first: (no fields)")
entrance("case 11 entry not a table", 5, function() return { 3 } end, "count 1, first: (number)")
-- Zero under a place-sounding name; non-zero next to it.
entrance("case 11 zero", 5, function() return { { areaPoiID = 0, mapID = 3 } } end,
    "count 1, first: areaPoiID:number(zero),mapID:number(non-zero)")
-- Keys that are not plain identifiers are written as their kind, never as text.
entrance("case 11 odd keys", 5, function()
    return { { [1] = 5, ["Zorblax-Realm"] = true, [("k"):rep(41)] = "v" } }
end, "count 1, first: [number]:number,[string]:boolean/string")
do
    local saved = allText()
    T.check(not saved:find("Zorblax", 1, true), "case 11 odd keys: a key text in a saved line")
    T.check(not saved:find("kkkkkkkkkk", 1, true), "case 11 odd keys: a long key text in a saved line")
end
entrance("case 11 key with a space, boolean key", 5, function()
    return { { ["two words"] = 1, [true] = 2 } }
end, "count 1, first: [boolean]:number,[string]:number")
T.check(not allText():find("two words", 1, true), "case 11 key with a space: the key text in a saved line")
-- A key of exactly 40 characters is still a name.
entrance("case 11 key of 40 characters", 5, function()
    return { { [("k"):rep(40)] = true } }
end, "count 1, first: " .. ("k"):rep(40) .. ":boolean")
freshProbe()
T.world.mapID = 5
_G.C_EncounterJournal = {}
SlashCmdList.FATHOMPROBE("")
expect(L10, "missing", nil, "case 11 no function")
freshProbe()
_G.C_EncounterJournal = { GetDungeonEntrancesForMap = function() return {} end }
local realMap = _G.C_Map
_G.C_Map = {}
SlashCmdList.FATHOMPROBE("")
_G.C_Map = realMap
expect(L10, "no map (missing)", nil, "case 11 no map function")
freshProbe()
_G.C_EncounterJournal = { GetDungeonEntrancesForMap = function() return {} end }
_G.C_Map = { GetBestMapForUnit = function() error("no map today") end }
SlashCmdList.FATHOMPROBE("")
_G.C_Map = realMap
expect(L10, "no map (ERROR: no map today)", nil, "case 11 map raises")
freshProbe()
_G.C_EncounterJournal = { GetDungeonEntrancesForMap = function() return {} end }
_G.C_Map = { GetBestMapForUnit = function() return "x" end }
SlashCmdList.FATHOMPROBE("")
_G.C_Map = realMap
expect(L10, "no map (string)", nil, "case 11 map not a number")

-- 12. No value ever reaches a saved line or the chat.
freshProbe()
local planted = { "Zorblax", "Qwertyuiop", "Mmmcomment", "Snowdonia", "Gatehouse", "Entranceword", "Atlasword", "8675309", "4242424", "9191919", "5551212",
    "Zorblax-Realm", "Vexillum", "Quuxrole", "6173" }
addResult(8675309, { name = "Zorblax", comment = "Mmmcomment", area = "Snowdonia", activity = 4242424,
    level = 6173, class = "Vexillum", role = "Quuxrole" })
T.world.results[8675309].info["Zorblax-Realm"] = true
T.world.results[8675309].info[8675309] = true
T.world.activities[4242424] = { fullName = "Qwertyuiop", shortName = "Q", categoryID = 2, orderIndex = 1, maxNumPlayers = 5, mapID = 9191919 }
T.world.mapID = 5551212
_G.C_EncounterJournal = { GetDungeonEntrancesForMap = function()
    return { { areaPoiID = 9191919, name = "Gatehouse", description = "Entranceword", atlasName = "Atlasword", journalInstanceID = 4242424,
        position = { x = 5551212 }, ["Zorblax-Realm"] = true, [8675309] = true } }
end }
SlashCmdList.FATHOMPROBE("")
local planted1 = "table x1: "
expect(L1, "1 sampled (GetFilteredSearchResults)", nil, "case 12")
expect(L2, planted1 .. "[number]:boolean,[string]:boolean,activityIDs:table,age:number,comment:string,generalPlaystyle:number,hasSelf:boolean,isDelisted:boolean,leaderName:string,numMembers:number,searchResultID:number", nil, "case 12 L2")
local plantedPlayer = "areaName:string(non-empty),assignedRole:string,classFilename:string,isLeader:boolean,level:number,lfgRoles:table,name:string"
expect(L3, planted1 .. plantedPlayer, nil, "case 12 L3")
expect(L4, planted1 .. plantedPlayer, nil, "case 12 L4")
expect(L5, L5map, nil, "case 12 L5")
expect(L10, "count 1, first: [number]:boolean,[string]:boolean,areaPoiID:number(non-zero),atlasName:string,description:string,journalInstanceID:number(non-zero),name:string,position:table", nil, "case 12 L10")
local saved, said = allText(), table.concat(T.world.printed, "\n")
for _, p in ipairs(planted) do
    T.check(not saved:find(p, 1, true), "case 12: " .. p .. " in a saved line: " .. (saved:match("[^\n]*" .. p .. "[^\n]*") or ""))
    T.check(not said:find(p, 1, true), "case 12: " .. p .. " printed")
end
T.check(not saved:find("PROBE BUG", 1, true), "case 12: no probe bug")

-- 13. The activity the check looks up: the first listed result with a readable activity ID.
-- (1) The first result's activity is used, not a later one's.
freshProbe()
addResult(101, { activity = 12 })
addResult(102, { activity = 10 })
T.world.activities[10].mapID = 37
SlashCmdList.FATHOMPROBE("")
expect(L5, L5nomap, nil, "case 13 first result's activity (12, no map)")
-- (2) A result whose activityIDs[1] is not a number is passed over.
freshProbe()
addResult(101, { activity = 12 })
addResult(102, { activity = 10 })
T.world.activities[10].mapID = 37
do
    local realInfo = C_LFGList.GetSearchResultInfo
    C_LFGList.GetSearchResultInfo = function(id)
        if id == 101 then return { activityIDs = { "x" } } end
        return realInfo(id)
    end
end
SlashCmdList.FATHOMPROBE("")
expect(L5, L5map, nil, "case 13 moves on to the second result")
-- (3) A table with secret fields is still read.
freshProbe()
addResult(101, { activity = 12 })
T.world.activities[10].mapID = 37
C_LFGList.GetSearchResultInfo = function() return { comment = T.Secret.new("c"), activityIDs = { 10 } } end
SlashCmdList.FATHOMPROBE("")
expect(L2, "table(secret fields) x1: activityIDs:table,comment:SECRET", nil, "case 13 secret field L2")
expect(L5, L5map, nil, "case 13 table with secret fields still gives activity 10")
-- (4) No activity getter.
freshProbe()
twoSoloResults()
C_LFGList.GetActivityInfoTable = nil
SlashCmdList.FATHOMPROBE("")
expect(L5, "missing", nil, "case 13 no GetActivityInfoTable")
noHuddleErrors("case 13")

-- 14. Sampling stops at the first hole in the list.
freshProbe()
addResult(301)
addResult(303)
T.world.order = { 301, nil, 303 }
SlashCmdList.FATHOMPROBE("")
expect(L1, "1 sampled (GetFilteredSearchResults)", nil, "case 14")
T.eq(T.world.resultReads, 1, "case 14: only the result before the hole was read")

-- 15. Realm checks: shapes only, never the player's name or realm text.
freshProbe()
T.world.player = { name = "Qzxvname", realm = "Wvbnrealm", class = "PRIEST", level = 60 }
T.world.units.player = { health = 80, maxHealth = 100, power = 50, maxPower = 100, name = "Qzxvname" }
SlashCmdList.FATHOMPROBE("")
local RC = "realmChecks: "
expect(RC .. 'UnitName("player")', "2 values: string(words=1,hyphen=no,space=no,len=6-10),nil", nil, "case 15 UnitName")
expect(RC .. 'UnitFullName("player")', "2 values: string(words=1,hyphen=no,space=no,len=6-10),string(words=1,hyphen=no,space=no,len=6-10)", nil, "case 15 UnitFullName")
expect(RC .. "GetRealmName()", "missing", nil, "case 15 GetRealmName")
expect(RC .. "equal: UnitName value 1 vs UnitFullName value 1", "same", nil, "case 15 same")
expect(RC .. "equal: UnitName value 2 vs UnitFullName value 2", "n/a (nil vs string)", nil, "case 15 different")
expect(RC .. "equal: UnitFullName value 2 vs GetNormalizedRealmName()", "n/a (string vs nil)", nil, "case 15 normalized")
expect(RC .. "UnitGUID(\"player\") parts", "3 parts: Player,digits/1,letters/8", nil, "case 15 guid")
expect(RC .. "C_RealmInfo keys that are functions", "missing", nil, "case 15 C_RealmInfo")
expect(RC .. "GetServerType()", "missing", nil, "case 15 server type")
expect(RC .. "GetBuildInfo()", '4 values: "12.0.5","1","Nov 2026",120105', nil, "case 15 build from the mock")
expect(RC .. "Forever hint: C_Seasons", "nil", nil, "case 15 hint absent")
expect(RC .. "C_ServerInfo keys that are functions", "missing", nil, "case 15 C_ServerInfo")
expect(RC .. "FACTION_HORDE / FACTION_ALLIANCE exist", "nil,nil", nil, "case 15 faction globals")
T.check(outcome(RC .. "global functions named *realm*") ~= nil, "case 15: realm function names listed")
-- In combat the scans over every global are left out (the game stops a
-- script that runs too long in a boss fight); the other realm lines stay.
freshProbe()
T.enterCombat()
SlashCmdList.FATHOMPROBE("")
T.eq(outcome(RC .. "global functions named *realm*", "combat/none"), nil, "case 15: in combat, no scan of every global (realm)")
T.eq(outcome(RC .. "global functions named *server*", "combat/none"), nil, "case 15: in combat, no scan of every global (server)")
T.eq(outcome(RC .. "global REALM_TYPE_*/server type strings", "combat/none"), nil, "case 15: in combat, no scan of every global (types)")
T.check(outcome(RC .. 'UnitFullName("player")', "combat/none") ~= nil, "case 15: in combat, the other realm lines still recorded")
T.leaveCombat()
-- A client with a two-word name and a realm: the answers as shapes, and again at PLAYER_ENTERING_WORLD.
freshProbe()
T.world.player = { name = "Qzxvname", realm = "Wvbnrealm", class = "PRIEST", level = 60 }
T.world.units.player = { name = "Qzxvname", health = 80, maxHealth = 100, power = 50, maxPower = 100 }
_G.GetRealmName = function() return "Wvbnrealm" end
_G.GetNormalizedRealmName = function() return "Wvbnrealm" end
_G.GetUnitName = function(_, full) return full and "Qzxvname-Wvbnrealm" or "Qzxvname" end
_G.GetPlayerInfoByGUID = function() return "Priest", "PRIEST", "Human", "Human", 2, "Qzxvname Wvbnrealm", "" end
_G.GetServerType = function() return "RPPVP" end
_G.C_RealmInfo = { GetRealmID = function() return 1 end, GetCurrentRealmInfo = function() return { realmName = "Wvbnrealm", isPvP = true } end }
_G.GetBuildInfo = function() return "1.15.8", "65432", "Dec 1 2026", 16001 end
_G.UnitFactionGroup = function() return "Horde", "Horde" end
_G.FACTION_HORDE = "Horde"
_G.C_Seasons = {}
_G.C_ServerInfo = { GetServerKind = function() return "RP-PvP" end, Reload = function() error("must not be called") end, mode = 3 }
_G.GetRealmID = function() return 4711 end
T.fire("PLAYER_ENTERING_WORLD", true, false)
expect(RC .. "equal: UnitFullName value 2 vs GetNormalizedRealmName()", "same", nil, "case 15 at PLAYER_ENTERING_WORLD")
expect(RC .. "equal: GetUnitName(true) vs UnitName-UnitFullName value 2", "same", nil, "case 15 hyphen join")
expect(RC .. "equal: last word of GetPlayerInfoByGUID name vs UnitFullName value 2", "same", nil, "case 15 last word")
expect(RC .. "GetServerType()", "1 values: string(known:rppvp)", nil, "case 15 known server type")
expect(RC .. "C_RealmInfo.GetCurrentRealmInfo()", "table isPvP:boolean(true),realmName:string(words=1,hyphen=no,space=no,len=6-10)", nil, "case 15 realm info")
expect(RC .. "C_RealmInfo keys that are functions", "GetCurrentRealmInfo,GetRealmID", nil, "case 15 realm keys")
expect(RC .. "GetBuildInfo()", '4 values: "1.15.8","65432","Dec 1 2026",16001', nil, "case 15 build")
expect(RC .. 'UnitFactionGroup("player")', '2 values: "Horde","Horde"', nil, "case 15 faction")
expect(RC .. "FACTION_HORDE / FACTION_ALLIANCE exist", "string,nil", nil, "case 15 faction globals present")
expect(RC .. "Forever hint: C_Seasons", "table", nil, "case 15 hint present")
expect(RC .. "GetRealmID()", "1 values: number", nil, "case 15 realm ID is a type only")
expect(RC .. "C_ServerInfo keys that are functions", "GetServerKind,Reload", nil, "case 15 server keys")
expect(RC .. "C_ServerInfo other keys", "mode:number", nil, "case 15 server other keys")
expect(RC .. "C_ServerInfo.GetServerKind() with no arguments", "1 values: string(known:rppvp)", nil, "case 15 server getter")
expect(RC .. "C_RealmInfo.GetRealmID() with no arguments", "1 values: number", nil, "case 15 realm getter")
expect(RC .. "equal: GetUnitName(true) vs UnitName value 1 .. hyphen .. UnitFullName value 2", "same", nil, "case 15 hyphen")
expect(RC .. "equal: GetPlayerInfoByGUID name vs UnitName value 1 .. space .. UnitFullName value 2", "same", nil, "case 15 space")
expect(RC .. "equal: GetUnitName(false) vs UnitName value 1", "same", nil, "case 15 false")
T.check(outcome(RC .. "C_ServerInfo.Reload() with no arguments") == nil, "case 15: a function not named Get, Is or Has is not called")
SlashCmdList.FATHOMPROBE("")
do
    local saved = allText()
    for _, p in ipairs({ "Qzxvname", "Wvbnrealm", "4711" }) do
        T.check(not saved:find(p, 1, true), "case 15: " .. p .. " in a saved line: " .. (saved:match("[^\n]*" .. p .. "[^\n]*") or ""))
    end
    T.check(not saved:find("PROBE BUG", 1, true), "case 15: no probe bug: " .. (saved:match("[^\n]*PROBE BUG[^\n]*") or ""))
    T.check(not saved:find("ERROR", 1, true) or not saved:find(RC .. "[^\n]*ERROR"), "case 15: no realm check raised")
end

-- 16. Realm checks again: only listed getters are called, an unknown key in a
--     table never reaches the saved lines, and hex runs in errors are masked.
freshProbe()
T.world.player = { name = "Qzxvname", realm = "Wvbnrealm", class = "PRIEST", level = 60 }
_G.C_RealmInfo = {
    GetRealmID = function() return 1 end,
    GetRealmNames = function() error("must not be called") end,
    GetCurrentRealmInfo = function() return { realmName = "Wvbnrealm", Kzqrealm = true, [7] = "Wvbnrealm" } end,
}
_G.C_ServerInfo = { GetServerKind = function() return "RP" end, IsSomething = function() error("must not be called") end }
_G.UnitGUID = function() return "Player-4002-0A1B2C3D" end
_G.GetPlayerInfoByGUID = function() error("bad guid Player-4002-0A1B2C3D end") end
SlashCmdList.FATHOMPROBE("")
expect(RC .. "C_RealmInfo.GetRealmID() with no arguments", "1 values: number", nil, "case 16 listed getter")
expect(RC .. "C_ServerInfo.GetServerKind() with no arguments", "1 values: string(known:rp)", nil, "case 16 listed server getter")
T.check(outcome(RC .. "C_RealmInfo.GetRealmNames() with no arguments") == nil, "case 16: an unlisted Get function is not called")
T.check(outcome(RC .. "C_ServerInfo.IsSomething() with no arguments") == nil, "case 16: an unlisted Is function is not called")
expect(RC .. "C_RealmInfo.GetCurrentRealmInfo()", "table [number]:string(words=1,hyphen=no,space=no,len=6-10),[string]:boolean(true),realmName:string(words=1,hyphen=no,space=no,len=6-10)", nil, "case 16 unknown keys masked")
do
    local saved = allText()
    for _, p in ipairs({ "Kzqrealm", "Wvbnrealm", "0A1B2C3D" }) do
        T.check(not saved:find(p, 1, true), "case 16: " .. p .. " in a saved line: " .. (saved:match("[^\n]*" .. p .. "[^\n]*") or ""))
    end
    T.check(saved:find("bad guid Player-#-# end", 1, true) ~= nil, "case 16: the hex run in an error is masked")
end
-- 17. The shot timer's checks: a secret ranged speed as a bar's range, the
-- shot intervals, and events with a secret spell ID.
local function lineWith(part)
    for line in allText():gmatch("[^\n]+") do
        if line:find(part, 1, true) then return line end
    end
end
freshProbe()
T.fire("PLAYER_LOGIN")
T.world.player.rangedSpeed = 2.091
T.enterCombat()
SlashCmdList.FATHOMPROBE("")
local rangeLine = lineWith("StatusBar:SetMinMaxValues(0, UnitRangedDamage speed), SetValue(1) | ")
T.check(rangeLine and rangeLine:find("| ok (speed was SECRET)", 1, true),
    "17a: a secret speed as a bar's range recorded: " .. tostring(rangeLine))
T.check(not allText():find("PROBE BUG", 1, true), "17a: no probe bug: " .. (allText():match("[^\n]*PROBE BUG[^\n]*") or ""))

-- Two Auto Shots 1.8 s apart with an Aimed Shot between: the interval and
-- what came between.
freshProbe()
T.fire("PLAYER_LOGIN")
T.world.player.rangedSpeed = 2.091
T.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "G1", 75)
T.advance(0.5)
T.fire("UNIT_SPELLCAST_START", "player", "G2", 19434)
T.advance(0.1)
T.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "G2", 19434)
T.advance(1.2)
T.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "G3", 75)
local shotLine = lineWith("shot interval spell 75 #01")
T.check(shotLine ~= nil, "17b: a shot interval line for Auto Shot: " .. allText():sub(1, 400))
T.check(shotLine and shotLine:find("1.80 s since the previous", 1, true), "17b: the interval is 1.80 s: " .. tostring(shotLine))
T.check(shotLine and shotLine:find("between:", 1, true), "17b: and says what came between: " .. tostring(shotLine))
T.check(shotLine and shotLine:find("START", 1, true) and shotLine:find("SUCCEEDED", 1, true),
    "17b: both of the Aimed Shot's events are named: " .. tostring(shotLine))
T.check(not allText():find("PROBE BUG", 1, true), "17b: no probe bug")

-- A cast with a secret spell ID, and a loading screen: no error.
freshProbe()
T.fire("PLAYER_LOGIN")
T.world.player.rangedSpeed = 2.091
T.enterCombat()
local okSecret, errSecret = pcall(function()
    T.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "G4", T.Secret.new(75))
    T.fire("UNIT_SPELLCAST_START", "player", "G5", T.Secret.new(19434))
    T.fire("PLAYER_ENTERING_WORLD", false, false)
end)
T.check(okSecret, "17c: no error with a secret spell ID and a loading screen: " .. tostring(errSecret))
T.check(not allText():find("PROBE BUG", 1, true), "17c: no probe bug: " .. (allText():match("[^\n]*PROBE BUG[^\n]*") or ""))
T.check(lineWith("UNIT_SPELLCAST_SUCCEEDED payload (player)") ~= nil, "17c: the cast was still recorded")
T.check(lineWith("PLAYER_ENTERING_WORLD | fired") ~= nil, "17c: the loading screen was recorded")

-- Auto Shot on and off: the game's answer is recorded at each event, by ID
-- and by name, and at a loading screen; UNIT_RANGEDDAMAGE is recorded.
-- (The mock has no C_Spell.IsCurrentSpell: those lines are errors.)
freshProbe()
T.fire("PLAYER_LOGIN")
T.autoRepeat(75)
T.autoRepeat(nil)
local function tail(prefix)
    for line in allText():gmatch("[^\n]+") do
        local at = line:find(prefix, 1, true)
        if at then return line:sub(at + #prefix) end
    end
end
local onLine = tail("START_AUTOREPEAT_SPELL: C_Spell.IsAutoRepeatSpell(75) | ")
local offLine = tail("STOP_AUTOREPEAT_SPELL: C_Spell.IsAutoRepeatSpell(75) | ")
T.check(onLine ~= nil, "18a: the START line by ID: " .. allText():sub(1, 300))
T.check(offLine ~= nil, "18a: the STOP line by ID")
T.check(onLine ~= offLine, "18a: on and off differ: " .. tostring(onLine) .. " / " .. tostring(offLine))
T.eq(onLine, "ok: true", "18a: on while Auto Shot is on")
T.eq(offLine, "ok: false", "18a: off after the STOP")
T.check(tail("C_Spell.IsAutoRepeatSpell(\"Auto Shot\") | ") ~= nil, "18a: Auto Shot by name recorded")
T.check(tail("START_AUTOREPEAT_SPELL | ") == "fired" or lineWith("START_AUTOREPEAT_SPELL | fired"), "18a: the START event recorded")
T.autoRepeat(75)
T.fire("PLAYER_ENTERING_WORLD", false, false)
T.check(tail("PLAYER_ENTERING_WORLD: C_Spell.IsAutoRepeatSpell(75) | ") ~= nil, "18b: a loading screen records the state")
T.fire("UNIT_RANGEDDAMAGE", "player")
T.check(lineWith("UNIT_RANGEDDAMAGE | fired") ~= nil, "18c: UNIT_RANGEDDAMAGE recorded")
T.check(not allText():find("PROBE BUG", 1, true), "18: no probe bug")

-- 19. The zone-versus-subzone lines: counts only, never a name.
local L11 = HL .. "leader areaName vs zone map names"
local L12 = HL .. "own listing areaName vs real zone and subzone"
local L13 = HL .. "activity mapID known to C_Map"
local deepCalls, shallowCalls
local function zoneWorld(cosmic)
    twoSoloResults()
    addResult(103, { area = "Goldshire", name = "Zyxwvu", comment = "Meet at the bridge" })
    T.world.results[103].info.hasSelf = true
    addResult(104, { area = "" })
    T.world.zone, T.world.subzone = "Elwynn Forest", "Goldshire"
    T.world.mapNames = { [37] = "Elwynn Forest" }
    _G.Enum.UIMapType = { Cosmic = 0, World = 1, Continent = 2, Zone = 3, Dungeon = 4 }
    _G.GetSubZoneText = function() return T.world.subzone end
    deepCalls, shallowCalls = 0, 0
    local top = cosmic or 946
    C_Map.GetMapChildrenInfo = function(parent, wanted, deep)
        if deep == true then deepCalls = deepCalls + 1 else shallowCalls = shallowCalls + 1 end
        if deep ~= true then return {} end
        if parent == top and wanted == 2 then return { { mapID = 13, name = "Kalimdor", mapType = 2 } } end
        if parent == 13 and wanted == 3 then
            return { { mapID = 37, name = "Westfall", mapType = 3 }, { mapID = 38, name = "Hidden Cave", mapType = 4 } }
        end
        return {}
    end
end
local function leakCheck(why)
    for _, word in ipairs({ "Westfall", "Goldshire", "Elwynn", "Kalimdor", "Hidden Cave", "Zyxwvu", "bridge" }) do
        T.check(not allText():find(word, 1, true), why .. ": no name leaks into the records: " .. word)
    end
end
local L11match = "zone-name match 1 of 2 (zone maps 1); not a zone name 1; areaName empty 1"
freshProbe()
zoneWorld()
SlashCmdList.FATHOMPROBE("")
expect(L11, L11match, nil, "case 19 L11")
expect(L12, "own listing 1: equals GetRealZoneText 0, equals GetSubZoneText 1; areaName empty 0; GetRealZoneText empty no, GetSubZoneText empty no, subzone same as zone no", nil, "case 19 L12")
expect(L13, "activities: C_Map knows the mapID 1, does not 0, no mapID 0", nil, "case 19 L13")
T.check(deepCalls > 0 and shallowCalls == 0, "case 19: every children walk asks for all descendants")
noHuddleErrors("case 19")
leakCheck("case 19")
-- Continents under 947 when 946 has none.
freshProbe()
zoneWorld(947)
SlashCmdList.FATHOMPROBE("")
expect(L11, L11match, nil, "case 19 fallback 947")
-- Neither: the continent above the player's own map.
freshProbe()
zoneWorld(1)
T.world.mapID = 37
C_Map.GetMapInfo = function(id)
    if id == 37 then return { mapID = 37, name = "Westfall", mapType = 3, parentMapID = 13 } end
    if id == 13 then return { mapID = 13, name = "Kalimdor", mapType = 2, parentMapID = 1 } end
end
SlashCmdList.FATHOMPROBE("")
expect(L11, L11match, nil, "case 19 parent walk")
leakCheck("case 19 parent walk")
-- C_Map does not know the activity's map: counted as unknown.
freshProbe()
zoneWorld()
T.world.mapNames = {}
SlashCmdList.FATHOMPROBE("")
expect(L13, "activities: C_Map knows the mapID 0, does not 1, no mapID 0", nil, "case 19 unknown map")
-- Empty strings never count as a match.
freshProbe()
zoneWorld()
T.world.results[103].players[1].areaName = ""
T.world.zone, T.world.subzone = "", ""
SlashCmdList.FATHOMPROBE("")
expect(L12, "own listing 1: equals GetRealZoneText 0, equals GetSubZoneText 0; areaName empty 1; GetRealZoneText empty yes, GetSubZoneText empty yes, subzone same as zone yes", nil, "case 19 empties")
-- Your listing is the seventh result, outside the sample.
freshProbe()
for i = 1, 7 do addResult(300 + i, { name = "P" .. i, area = "Westfall" }) end
T.world.results[307].info.hasSelf = true
T.world.zone, T.world.subzone = "Westfall", ""
SlashCmdList.FATHOMPROBE("")
expect(L12, "own listing 1: equals GetRealZoneText 1, equals GetSubZoneText 0; areaName empty 0; GetRealZoneText empty no, GetSubZoneText empty yes, subzone same as zone no", nil, "case 19 own listing past the sample")
-- No own listing, C_Map calls that raise, no zone map type, no getter, lockdown.
freshProbe()
zoneWorld()
T.world.results[103].info.hasSelf = false
C_Map.GetMapChildrenInfo = function() error("no map 946") end
SlashCmdList.FATHOMPROBE("")
expect(L12, "no own listing", nil, "case 19 no own")
expect(L11, "no zone maps (continents 0)", nil, "case 19 children raise")
noHuddleErrors("case 19 no own")
freshProbe()
zoneWorld()
_G.Enum.UIMapType = {}
SlashCmdList.FATHOMPROBE("")
expect(L11, "no zone map type", nil, "case 19 no type")
freshProbe()
zoneWorld()
C_Map.GetMapChildrenInfo = nil
SlashCmdList.FATHOMPROBE("")
expect(L11, "missing", nil, "case 19 no children getter")
freshProbe()
zoneWorld()
T.world.lockdown = true
SlashCmdList.FATHOMPROBE("")
noHuddleErrors("case 19 lockdown")
leakCheck("case 19 lockdown")
-- The Classic instance IDs: activity 10 has map 37 (not one); 33 (Shadowfang Keep) is.
local L14 = HL .. "activity mapID is a known Classic instance ID"
freshProbe()
zoneWorld()
SlashCmdList.FATHOMPROBE("")
expect(L14, "known 0 of 1", nil, "case 19 L14 not classic")
freshProbe()
zoneWorld()
T.world.activities[10].mapID = 33
SlashCmdList.FATHOMPROBE("")
expect(L14, "known 1 of 1", nil, "case 19 L14 classic")
noHuddleErrors("case 19 L14")
-- No results: all four say so.
freshProbe()
SlashCmdList.FATHOMPROBE("")
for _, l in ipairs({ L11, L12, L13, L14 }) do expect(l, "no search results", nil, "case 19 no results") end
_G.GetSubZoneText = nil
_G.Enum.UIMapType = nil
C_Map.GetMapChildrenInfo = nil

T.done("probe")
