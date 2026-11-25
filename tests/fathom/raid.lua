-- Raid frames on eight secure group headers (roadmap 3.2).
local T = dofile("tests/lib/wow.lua")
-- Every game frame this suite hides is checked against what its code calls
-- on its parent (tests/lib/parents.lua), before each reset and at the end.
T.auditHeld = true
local function setup()
    _G.Settings = {
        RegisterCanvasLayoutCategory = function(frame, name) return { frame = frame, name = name } end,
        RegisterAddOnCategory = function() end,
    }
    _G.GameTooltip = T.newObject("GameTooltip", "GameTooltip")
    _G.PartyFrame = T.newObject("Frame", "PartyFrame", UIParent)
    -- The game's raid tools panel and raid frames.
    _G.CompactRaidFrameManager = T.newObject("Frame", "CompactRaidFrameManager", UIParent)
    _G.CompactRaidFrameManager:RegisterEvent("GROUP_ROSTER_UPDATE")
    _G.CompactRaidFrameManager:Show()
    _G.CompactRaidFrameContainer = T.newObject("Frame", "CompactRaidFrameContainer", UIParent)
    _G.CompactRaidFrameContainer:RegisterEvent("GROUP_ROSTER_UPDATE")
    _G.CompactRaidFrameContainer:Show()
    T.world.units.player = { name = "Tester", class = "PRIEST", isPlayer = true, health = 800, maxHealth = 1000,
        power = 500, maxPower = 1000, powerType = 0, level = 60, role = "HEALER" }
    T.world.player.role = "HEALER"
    T.addon("Fathom_Options")
    T.addon("Fathom_Group")
end
setup()
local F = T.loadAddon("Fathom", { modulesOn = true })
T.login()
T.eq(F.Modules.state.Group.status, "loaded", "Group module loads")
local ns = T.world.addons.Fathom_Group.ns
local host = ns.host
local db = host:GetDB()
local headers = ns.raidHeaders
local party = ns.header
-- Apply the settings, and let the state drivers run as the game does at once.
local function apply()
    ns.Apply()
    T.runStateDrivers()
end

---------------------------------------------------------------------------
-- The headers, made before any combat
---------------------------------------------------------------------------

T.eq(#headers, 8, "eight headers, one per raid group")
for i, h in ipairs(headers) do
    T.eq(h.template, "SecureGroupHeaderTemplate", "header " .. i .. " is a secure group header")
    T.eq(h:GetAttribute("template"), "SecureUnitButtonTemplate", "its buttons are secure unit buttons")
    T.eq(h:GetAttribute("showRaid"), true, "shows a raid")
    T.eq(h:GetAttribute("showParty"), false, "never a party (the party frames do)")
    T.eq(h:GetAttribute("showSolo"), false, "never alone")
    T.eq(h:GetAttribute("groupFilter"), tostring(i), "by group: header " .. i .. " is group " .. i)
    T.eq(h:GetAttribute("groupBy"), nil, "no grouping within a group")
    T.eq(h:GetAttribute("sortMethod"), "INDEX", "in raid order")
    T.eq(h:GetAttribute("startingIndex"), 1, "starting index back to 1 after making the buttons")
    T.eq(h:GetAttribute("unitsPerColumn"), 5, "five a group")
    T.eq(h:GetAttribute("maxColumns"), 1, "one column")
    T.eq(h:GetAttribute("point"), "TOP", "grows down by default")
    T.eq(h:GetAttribute("yOffset"), -2, "with the spacing between")
    T.eq(h:GetAttribute("buttonWidth"), 72, "smaller buttons than the party's")
    T.eq(h:GetAttribute("buttonHeight"), 36, "and shorter")
    T.check(not h:IsShown(), "hidden until the state driver shows it")
    T.eq(h.stateDrivers.visibility, "[group:raid] show; hide", "shown in a raid only")
    for c = 1, 5 do
        T.check(h:GetAttribute("child" .. c) ~= nil, ("header %d: button %d made up front"):format(i, c))
    end
    T.eq(h:GetAttribute("child6"), nil, "no more than five a header")
end
T.eq(#ns.kindButtons.raid, 40, "forty raid buttons made before any combat")
T.eq(#ns.kindButtons.party, 5, "five party buttons")
T.eq(#ns.buttons, 45, "every button in one list for group events")
local r1 = ns.kindButtons.raid[1]
T.eq(r1.frame:GetName(), "FathomGroup_Raid1UnitButton1", "named after its header")
T.eq(r1.frame:GetAttribute("*type1"), "target", "left click targets")
T.eq(r1.frame:GetAttribute("*type2"), "togglemenu", "right click opens the unit menu")
T.check(ClickCastFrames[r1.frame], "registered for click-casting")
T.eq(r1.frame.width, 72, "button width from the raid settings")
T.eq(r1.frame.height, 36, "button height too")
T.eq(r1.kind, "raid", "follows the raid settings")
T.check(not r1.power:IsShown(), "no power bar by default in a raid")

---------------------------------------------------------------------------
-- Visibility: solo, party, raid
---------------------------------------------------------------------------

local function anyShown()
    for _, h in ipairs(headers) do if h:IsShown() then return true end end
    return false
end
T.runStateDrivers()
T.check(not anyShown(), "solo: no raid frames")
T.check(not party:IsShown(), "solo: no party frames")
T.world.units.party1 = { name = "Tankard", class = "WARRIOR", isPlayer = true, health = 900, maxHealth = 1000, role = "TANK" }
T.world.groupSize = 2
T.fire("GROUP_ROSTER_UPDATE")
T.runStateDrivers()
T.check(not anyShown(), "party: no raid frames")
T.check(party:IsShown(), "party: the party frames")
T.world.units.party1 = nil

-- A raid of 23: groups 1 to 4 full, three in group 5. You are raid1.
local CLASSES = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID", "MONK" }
local function makeRaid(n)
    for i = 1, 40 do T.world.units["raid" .. i] = nil end
    for i = 1, n do
        T.world.units["raid" .. i] = {
            name = i == 1 and "Tester" or ("Member" .. i), class = CLASSES[(i - 1) % #CLASSES + 1], isPlayer = true,
            health = 100 * i, maxHealth = 5000, power = 10, maxPower = 100, powerType = 0, level = 60,
            role = i == 1 and "HEALER" or "DAMAGER",
        }
    end
    T.world.raid, T.world.groupSize = true, n
    T.fire("GROUP_ROSTER_UPDATE")
    T.runStateDrivers()
end
makeRaid(23)
-- Roles: two tanks in groups 3 and 5, healers spread out.
T.world.units.raid12.role = "TANK"
T.world.units.raid22.role = "TANK"
T.world.units.raid7.role = "HEALER"
T.world.units.raid17.role = "HEALER"
T.fire("GROUP_ROSTER_UPDATE")
T.check(anyShown(), "raid: the raid frames show")
T.check(not party:IsShown(), "raid: the party frames hide")
local function headerList(h)
    local out = {}
    for c = 1, 5 do
        local b = h:GetAttribute("child" .. c)
        if b and b:IsShown() then out[#out + 1] = b:GetAttribute("unit") end
    end
    return table.concat(out, ",")
end
local function allLists()
    local out = {}
    for i, h in ipairs(headers) do out[i] = headerList(h) end
    return out
end
local lists = allLists()
T.eq(lists[1], "raid1,raid2,raid3,raid4,raid5", "group 1")
T.eq(lists[3], "raid11,raid12,raid13,raid14,raid15", "group 3")
T.eq(lists[5], "raid21,raid22,raid23", "group 5: three")
T.eq(lists[6], "", "group 6: empty")
local function buttonFor(unit)
    for _, b in ipairs(ns.kindButtons.raid) do if b.unit == unit then return b end end
end
T.check(buttonFor("raid1") ~= nil, "you are in your raid frames")
T.eq(buttonFor("raid1").name.text, "Tester", "your name")
-- Someone moved to another group.
T.world.units.raid2.subgroup = 6
T.fire("GROUP_ROSTER_UPDATE")
lists = allLists()
T.eq(lists[1], "raid1,raid3,raid4,raid5", "moved out of group 1")
T.eq(lists[6], "raid2", "into group 6")
T.world.units.raid2.subgroup = nil
T.fire("GROUP_ROSTER_UPDATE")

-- By role: the whole raid sorted, five a block, from one header per line
-- of blocks (R3.15, review P3-09): four groups a line by default, so two
-- headers sort the raid, not eight.
db.raid.sortBy = "role"
apply()
T.runStateDrivers()
-- The units in each block of five, whichever header shows it.
local function blockLists()
    local out = {}
    for i = 1, 8 do out[i] = "" end
    local per = select(4, ns.RaidGrid(db.raid))
    for i, h in ipairs(headers) do
        local blocks, first = ns.RaidHeaderBlocks(db.raid, i, per)
        for j = 0, blocks - 1 do
            local l = {}
            for c = j * 5 + 1, j * 5 + 5 do
                local bt = h:GetAttribute("child" .. c)
                if bt and bt:IsShown() then l[#l + 1] = bt:GetAttribute("unit") end
            end
            out[first + j] = table.concat(l, ",")
        end
    end
    return out
end
for i, h in ipairs(headers) do
    if i <= 2 then
        T.eq(h:GetAttribute("groupFilter"), "1,2,3,4,5,6,7,8", "by role: header " .. i .. " sees every group")
        T.eq(h:GetAttribute("groupBy"), "ASSIGNEDROLE", "grouped by role")
        T.eq(h:GetAttribute("groupingOrder"), "TANK,HEALER,DAMAGER,NONE", "tanks, healers, damage")
        T.eq(h:GetAttribute("startingIndex"), (i - 1) * 20 + 1, "and shows its own line of the list")
        T.eq(h:GetAttribute("unitsPerColumn"), 5, "five a block")
        T.eq(h:GetAttribute("maxColumns"), 4, "four blocks a line")
        T.eq(h:GetAttribute("columnAnchorPoint"), "LEFT", "the next block to the right")
        T.eq(h:GetAttribute("columnSpacing"), 6, "with the space between groups")
        T.eq(h.stateDrivers.visibility, "[group:raid] show; hide", "shown in a raid")
        T.check(h:GetAttribute("child20") ~= nil, "a whole line's buttons made out of combat")
    else
        T.eq(h.stateDrivers.visibility, nil, "header " .. i .. " not needed by role")
        T.check(not h:IsShown(), "and hidden")
        for c = 1, 5 do
            T.eq(h:GetAttribute("child" .. c):GetAttribute("unit"), nil, "its buttons without units")
        end
    end
end
lists = blockLists()
T.eq(lists[1], "raid12,raid22,raid1,raid7,raid17", "tanks then healers in the first block")
T.eq(lists[2], "raid2,raid3,raid4,raid5,raid6", "then damage, in raid order")
T.eq(lists[5], "raid20,raid21,raid23", "the last three in block five")
T.eq(lists[6], "", "nothing after")
local seen, count = {}, 0
for _, l in ipairs(lists) do
    for u in l:gmatch("[^,]+") do
        T.check(not seen[u], u .. " shown once")
        seen[u] = true
        count = count + 1
    end
end
T.eq(count, 23, "everyone once")
-- A full raid fills all eight.
makeRaid(40)
lists = blockLists()
T.eq(lists[8], "raid36,raid37,raid38,raid39,raid40", "forty: the last block full")
T.eq(lists[1], "raid1,raid2,raid3,raid4,raid5", "your healer role first (no tanks), then damage")
-- One sort a line, not eight: a roster event updates two headers by role
-- (four groups a line) and one with all eight on one line.
do
    local realUpdate, updated = T.updateHeader, 0
    local isRaid = {}
    for _, h in ipairs(headers) do isRaid[h] = true end
    T.updateHeader = function(h) if isRaid[h] then updated = updated + 1 end return realUpdate(h) end
    T.fire("GROUP_ROSTER_UPDATE")
    T.eq(updated, 2, "by role, four groups a line: two headers sort the raid")
    db.raid.groupsPerLine = 8
    apply()
    T.runStateDrivers()
    T.check(headers[1]:GetAttribute("child40") ~= nil, "eight a line: one header with all forty buttons")
    updated = 0
    T.fire("GROUP_ROSTER_UPDATE")
    T.eq(updated, 1, "eight groups a line: one header, one sort")
    lists = blockLists()
    T.eq(lists[8], "raid36,raid37,raid38,raid39,raid40", "and every block still filled")
    db.raid.sortBy = "group"
    apply()
    T.runStateDrivers()
    updated = 0
    T.fire("GROUP_ROSTER_UPDATE")
    T.eq(updated, 8, "by group: a header per group, as before")
    T.updateHeader = realUpdate
    db.raid.sortBy, db.raid.groupsPerLine = "role", 4
    apply()
    T.runStateDrivers()
end
-- The same places by role as by group: each button's spot on screen worked
-- out from its anchors, for every growth and a few groups a line.
do
    local A = ns.raidAnchor
    local function rect(f)
        if f == A then return 0, 0, A.width, A.height end
        local w, h = f:GetWidth() or 0, f:GetHeight() or 0
        local left, top, softLeft, softTop
        for _, p in ipairs(f.points) do
            local P, R, dx, dy = p[1], p[3] or p[1], p[4] or 0, p[5] or 0
            local rl, rt, rw, rh = rect(p[2])
            local rx = R:find("LEFT") and rl or R:find("RIGHT") and rl + rw or rl + rw / 2
            local ry = R:find("TOP") and rt or R:find("BOTTOM") and rt - rh or rt - rh / 2
            if P:find("LEFT") then left = rx + dx
            elseif P:find("RIGHT") then left = rx + dx - w
            else softLeft = rx + dx - w / 2 end
            if P:find("TOP") then top = ry + dy
            elseif P:find("BOTTOM") then top = ry + dy + h
            else softTop = ry + dy + h / 2 end
        end
        return left or softLeft, top or softTop, w, h
    end
    -- [block * 10 + slot] = "left,top" of the button there.
    local function places()
        local out = {}
        local per = select(4, ns.RaidGrid(db.raid))
        for i, h in ipairs(headers) do
            local blocks, first = ns.RaidHeaderBlocks(db.raid, i, per)
            for j = 0, blocks - 1 do
                for c = 1, 5 do
                    local bt = h:GetAttribute("child" .. (j * 5 + c))
                    if bt and bt:IsShown() then
                        local l, t = rect(bt)
                        out[(first + j) * 10 + c] = ("%g,%g"):format(l, t)
                    end
                end
            end
        end
        return out
    end
    for _, growth in ipairs({ "down", "up", "right", "left" }) do
        for _, per in ipairs({ 1, 3, 4, 8 }) do
            db.raid.growth, db.raid.groupsPerLine = growth, per
            db.raid.sortBy = "group"
            apply()
            T.runStateDrivers()
            local byGroup = places()
            db.raid.sortBy = "role"
            apply()
            T.runStateDrivers()
            local byRole = places()
            local n, same = 0, true
            for k, v in pairs(byGroup) do
                n = n + 1
                if byRole[k] ~= v then
                    same = false
                    T.check(false, ("%s, %d a line: block %d button %d at %s by group, %s by role"):format(
                        growth, per, math.floor(k / 10), k % 10, v, tostring(byRole[k])))
                    break
                end
            end
            T.eq(n, 40, growth .. ", " .. per .. " a line: forty buttons placed")
            T.check(same, growth .. ", " .. per .. " a line: every button where it is by group")
        end
    end
    db.raid.growth, db.raid.groupsPerLine = "down", 4
end
-- Back by group.
db.raid.sortBy = "group"
apply()
T.runStateDrivers()
lists = allLists()
T.eq(lists[8], "raid36,raid37,raid38,raid39,raid40", "group 8")
T.eq(headers[8]:GetAttribute("groupFilter"), "8", "header 8 is group 8 again")
T.eq(headers[8]:GetAttribute("startingIndex"), 1, "from its first member")
-- Leaving the raid.
T.world.raid, T.world.groupSize = nil, 0
for i = 1, 40 do T.world.units["raid" .. i] = nil end
T.fire("GROUP_ROSTER_UPDATE")
T.runStateDrivers()
T.check(not anyShown(), "out of the raid: hidden")
T.eq(r1.unit, nil, "buttons forget their units")
T.check(not r1.events.events.UNIT_HEALTH, "and stop listening")

---------------------------------------------------------------------------
-- Layout: growth, groups per line, sizes
---------------------------------------------------------------------------

local A = ns.raidAnchor
-- Default: down, four groups a line, 72 x 36, 2 between frames, 6 between groups.
T.eq(A.width, 4 * 72 + 3 * 6, "four groups side by side")
T.eq(A.height, 2 * (5 * 36 + 4 * 2) + 6, "two lines of groups")
local function pin(i) local p = headers[i].points[1]; return table.concat({ p[1], p[3], p[4], p[5] }, ",") end
T.eq(pin(1), "TOPLEFT,TOPLEFT,0,0", "group 1 at the top left")
T.eq(pin(2), "TOPLEFT,TOPLEFT,78,0", "group 2 next to it")
T.eq(pin(5), "TOPLEFT,TOPLEFT,0,-194", "group 5 starts the second line")
db.raid.growth = "up"
apply()
T.eq(headers[1]:GetAttribute("point"), "BOTTOM", "up: first frame at the bottom")
T.eq(headers[1]:GetAttribute("yOffset"), 2, "the next above")
T.eq(pin(5), "BOTTOMLEFT,BOTTOMLEFT,0,194", "lines stack upwards")
db.raid.growth = "right"
db.raid.groupsPerLine = 8
apply()
T.eq(headers[1]:GetAttribute("point"), "LEFT", "right: first frame on the left")
T.eq(headers[1]:GetAttribute("xOffset"), 2, "the next to the right")
T.eq(headers[1]:GetAttribute("yOffset"), 0, "on one line")
T.eq(A.width, 5 * 72 + 4 * 2, "one column of groups, five frames wide")
T.eq(A.height, 8 * 36 + 7 * 6, "eight groups stacked")
T.eq(pin(3), "TOPLEFT,TOPLEFT,0,-84", "group 3 third from the top")
db.raid.growth = "left"
db.raid.groupsPerLine = 4
apply()
T.eq(headers[1]:GetAttribute("point"), "RIGHT", "left: first frame on the right")
T.eq(headers[1]:GetAttribute("xOffset"), -2, "the next to the left")
T.eq(pin(5), "TOPRIGHT,TOPRIGHT,-374,0", "the second column of groups to the left")
T.eq(A.width, 2 * (5 * 72 + 4 * 2) + 6, "two columns of groups")
-- Growth changed in a raid (headers shown): the game's header sets each
-- shown button's point without clearing old ones, so Fathom clears them;
-- each button keeps only the anchor for the growth now.
makeRaid(10)
for _, growth in ipairs({ "down", "right", "up", "left" }) do
    db.raid.growth = growth
    apply()
    T.runStateDrivers()
    local point = headers[1]:GetAttribute("point")
    for g = 1, 2 do
        for i = 1, 5 do
            local b = headers[g]:GetAttribute("child" .. i)
            T.check(b:IsShown(), growth .. ": group " .. g .. " button " .. i .. " shown")
            T.eq(b:GetNumPoints(), 1, growth .. ": group " .. g .. " button " .. i .. " has one anchor")
            T.eq((b:GetPoint(1)), point, growth .. ": group " .. g .. " button " .. i .. " at " .. point)
        end
    end
end
T.world.raid, T.world.groupSize = nil, 0
T.fire("GROUP_ROSTER_UPDATE")
T.runStateDrivers()
-- Groups per line out of range (an old or hand-edited profile): 1 to 8.
db.raid.growth, db.raid.groupsPerLine = "down", 0
apply()
T.eq(A.width, 72, "0 per line: one group a line")
T.eq(A.height, 8 * (5 * 36 + 4 * 2) + 7 * 6, "eight lines")
db.raid.groupsPerLine = 99
apply()
T.eq(A.width, 8 * 72 + 7 * 6, "99 per line: all eight side by side")
T.eq(pin(8), "TOPLEFT,TOPLEFT,546,0", "group 8 on the first line")
db.raid.groupsPerLine = 2.5
apply()
T.eq(A.width, 2 * 72 + 6, "2.5 per line: two")
db.raid.growth, db.raid.groupsPerLine = "down", 4
db.raid.width, db.raid.height = 90, 40
apply()
T.eq(r1.frame.width, 90, "a new width reaches the buttons")
T.eq(headers[4]:GetAttribute("buttonWidth"), 90, "and buttons made later")
T.eq(r1:HealthHeight(), 38, "no power bar: health fills the button")
db.raid.showPower = true
apply()
T.check(r1.power:IsShown(), "power bar on")
db.raid.width, db.raid.height, db.raid.showPower = 72, 36, false
apply()

---------------------------------------------------------------------------
-- What each button shows
---------------------------------------------------------------------------

makeRaid(10)
T.world.units.raid1.leader = true
T.world.units.raid2.name = "Tankardsonovich"
T.world.units.raid2.role = "TANK"
T.world.units.raid2.marker = 8
T.world.units.raid3.name = "Åsaßjörnäll" -- letters of more than one byte
T.fire("GROUP_ROSTER_UPDATE")
T.fire("PARTY_LEADER_CHANGED") -- as the game does: raid1 is the same person, now leading
local me, tank, nordic = buttonFor("raid1"), buttonFor("raid2"), buttonFor("raid3")
T.eq(tank.name.text, "Tankar", "a short name: six letters by default")
T.eq(nordic.name.text, "Åsaßjö", "six letters, not six bytes")
T.eq(ns.Shorten("Bob", 6), "Bob", "a short name stays whole")
T.eq(ns.Shorten("Tankardsonovich", 0), "Tankardsonovich", "0: the whole name")
-- A secret name may report itself as a string: only readable() keeps it
-- from being cut (gmatch or sub on it would error).
do
    local realType = _G.type
    local secretName = T.Secret.new("Secretname")
    _G.type = function(v)
        if T.Secret.is(v) then return "string" end
        return realType(v)
    end
    local ok, out = pcall(ns.Shorten, secretName, 6)
    _G.type = realType
    T.check(ok, "a secret name that says it is a string: no error")
    T.check(out == secretName, "and it comes back whole")
end
-- Where things sit and how big (raid buttons are smaller than the party's).
T.eq(tank.leader.points[1][1], "BOTTOMRIGHT", "the crown in the bottom right corner")
T.eq(tank.leader.points[1][2], tank.health, "of the health bar")
T.eq(tank.marker.points[1][1], "TOPRIGHT", "the marker top right")
T.eq(tank.role.points[1][1], "TOPLEFT", "the role icon top left")
T.eq(tank.role.width, 12, "raid icons 12 px")
T.eq(tank.leader.width, 12, "the crown too")
T.eq(tank.marker.height, 12, "and the marker")
local pb = ns.kindButtons.party[1]
T.eq(pb.role.width, 14, "party icons stay 14 px")
T.eq(tank.name.font[2], 10, "raid names at 10")
T.eq(tank.status.font[2], 9, "raid status words at 9")
T.eq(pb.name.font[2], 11, "party names stay 11")
T.eq(tank.health.value, 200, "health")
T.eq(tank.health.max, 5000, "max health")
local hr, hg, hb = host:Color("health")
T.check(tank.health.barColor ~= nil and not (tank.health.barColor[1] == hr and tank.health.barColor[2] == hg
    and tank.health.barColor[3] == hb), "class coloured")
T.eq(tank.role.atlas, "roleicon-tiny-tank", "role icon")
T.check(tank.marker:IsShown(), "raid marker")
T.eq(table.concat(tank.marker.texCoord, ","), "0.75,1,0.25,0.5", "the skull")
T.check(me.leader:IsShown(), "the leader's crown")
T.check(not tank.leader:IsShown(), "no crown for others")
T.world.units.raid1.leader, T.world.units.raid2.leader = nil, true
T.fire("PARTY_LEADER_CHANGED")
T.check(not me.leader:IsShown() and tank.leader:IsShown(), "the crown moves on PARTY_LEADER_CHANGED")
db.raid.showLeader = false
apply()
T.check(not tank.leader:IsShown(), "crown off in settings")
db.raid.showLeader = true
apply()
db.raid.nameLength = 0
apply()
T.eq(tank.name.text, "Tankardsonovich", "name length 0: the whole name (the button cuts it)")
db.raid.nameLength = 6
apply()
-- Offline, ghost, dead.
T.world.units.raid3.offline = true
T.fire("UNIT_CONNECTION", "raid3")
T.nextFrame()
T.eq(nordic.status.text, "Offline", "offline")
T.eq(nordic.health.barColor[1], host:Color("dim"), "dimmed")
T.world.units.raid3.offline, T.world.units.raid3.ghost = nil, true
T.fire("UNIT_FLAGS", "raid3")
T.nextFrame()
T.eq(nordic.status.text, "Ghost", "ghost")
T.world.units.raid3.ghost, T.world.units.raid3.dead = nil, true
T.fire("UNIT_HEALTH", "raid3")
T.nextFrame()
T.eq(nordic.status.text, "Dead", "dead")
T.world.units.raid3.dead = nil
T.fire("UNIT_HEALTH", "raid3")
T.nextFrame()
T.eq(nordic.status.text, "", "alive again")
-- Unit events per unit only, and no power events without a power bar.
T.eq(tank.events.events.UNIT_HEALTH[1], "raid2", "health events for its own unit")
T.check(not tank.events.events.UNIT_POWER_FREQUENT, "no power events without a power bar")
T.world.units.raid2.health = 50
T.fire("UNIT_HEALTH", "raid2")
T.nextFrame()
T.eq(tank.health.value, 50, "its health event updates it")
T.eq(me.health.value, 100, "and no other")
db.raid.showPower = true
apply()
T.eq(tank.events.events.UNIT_POWER_FREQUENT and tank.events.events.UNIT_POWER_FREQUENT[1], "raid2",
    "power events once the power bar shows")
db.raid.showPower = false
apply()
T.check(not tank.events.events.UNIT_POWER_FREQUENT, "and gone again without it")

-- The safety net (R3.3): the same token now someone else, and the header
-- doesn't set the unit again (no OnAttributeChanged; the client may skip
-- an unchanged value). Group.lua's roster check, at the next frame,
-- redraws it.
local draws = 0
tank.Update = function(self)
    draws = draws + 1
    return ns.Button.Update(self)
end
local headerEvents = {}
for i, h in ipairs(headers) do
    headerEvents[i] = h.scripts.OnEvent
    h.scripts.OnEvent = function() end
end
T.nextFrame() -- a later frame than the last full redraw
local oldName = T.world.units.raid2.name
T.world.units.raid2.name = "Newcomer"
T.fire("GROUP_ROSTER_UPDATE")
T.eq(draws, 0, "the roster check waits for the next frame")
T.nextFrame()
T.eq(draws, 1, "a new person behind the same token: redrawn")
T.eq(tank.name.text, "Newcom", "with the new name")
draws = 0
T.fire("GROUP_ROSTER_UPDATE")
T.fire("GROUP_ROSTER_UPDATE")
T.nextFrame()
T.eq(draws, 0, "the same person: no redraw from the safety net")
-- A secret GUID can't be compared: redrawn anyway, once for a burst.
T.world.identitySecret = true
T.fire("GROUP_ROSTER_UPDATE")
T.fire("GROUP_ROSTER_UPDATE")
T.nextFrame()
T.eq(draws, 1, "secret GUID: redrawn, once for two roster events in a frame")
T.world.identitySecret = false
for i, h in ipairs(headers) do h.scripts.OnEvent = headerEvents[i] end
T.world.units.raid2.name = oldName
T.fire("GROUP_ROSTER_UPDATE")
T.nextFrame()
-- A hidden button draws nothing, and catches up in full when it shows.
T.secure(function() tank.frame:Hide() end)
draws = 0
T.world.units.raid2.health = 4000
T.world.units.raid2.marker = 1
T.fire("UNIT_HEALTH", "raid2")
T.nextFrame()
T.fire("RAID_TARGET_UPDATE")
T.fire("PLAYER_ROLES_ASSIGNED")
T.eq(tank.health.value, 50, "hidden: no health update")
T.eq(table.concat(tank.marker.texCoord, ","), "0.75,1,0.25,0.5", "hidden: no marker update")
T.eq(draws, 0, "hidden: no redraws")
T.secure(function() tank.frame:Show() end)
T.eq(draws, 1, "shown: one full redraw")
T.eq(tank.health.value, 4000, "with the health it missed")
T.eq(table.concat(tank.marker.texCoord, ","), "0,0.25,0,0.25", "and the marker")
tank.Update = nil
T.world.units.raid2.marker = 8

-- Secret values: identity secret in combat. Everything still draws.
T.enterCombat()
T.world.identitySecret = true
T.world.units.raid2.health = 75
T.fire("UNIT_HEALTH", "raid2")
T.nextFrame()
T.check(tank.health.secretAspects.BarValue, "secret health fed to the bar")
T.fire("GROUP_ROSTER_UPDATE")
T.nextFrame() -- secret GUIDs: the roster check at the next frame redraws
T.check(tank.name.secretAspects.Text, "a secret name shows (whole: it can't be cut)")
T.check(tank.health.barColor[1] == hr and tank.health.barColor[2] == hg and tank.health.barColor[3] == hb,
    "secret class: the theme's health colour")
T.check(not tank.role:IsShown(), "secret role: no icon")
T.check(not tank.marker:IsShown(), "secret marker: no icon")
T.check(not tank.leader:IsShown(), "secret leader: no crown")
T.fire("PARTY_LEADER_CHANGED")
T.check(not tank.leader:IsShown(), "still none after the leader event")
T.world.identitySecret = false
T.leaveCombat()
T.fire("GROUP_ROSTER_UPDATE")
T.nextFrame()
T.check(tank.leader:IsShown() and tank.role:IsShown(), "back once readable")

---------------------------------------------------------------------------
-- Combat safety
---------------------------------------------------------------------------

T.enterCombat()
T.world.secureCalls = {}
-- People join, move and leave mid-fight: the headers (secure) move units;
-- Fathom only draws.
makeRaid(30)
T.eq(buttonFor("raid30").name.text, "Member", "someone joining mid-fight gets a working frame")
T.world.units.raid30.subgroup = 8
T.fire("GROUP_ROSTER_UPDATE")
T.eq(headerList(headers[8]), "raid30", "moved to group 8 mid-fight")
T.fire("RAID_TARGET_UPDATE")
T.fire("PLAYER_ROLES_ASSIGNED")
T.fire("PARTY_LEADER_CHANGED")
-- Settings changed in combat wait.
db.raid.sortBy = "role"
db.raid.width = 100
db.raid.growth = "right"
apply()
SlashCmdList.FATHOM("")
T.eq(#T.world.secureCalls, 0, "no protected calls in combat: " .. table.concat(T.world.secureCalls, ", "))
T.eq(headers[2]:GetAttribute("groupFilter"), "2", "sorting waits for combat to end")
T.eq(r1.frame.width, 72, "no resize in combat")
T.leaveCombat()
T.eq(headers[2]:GetAttribute("groupBy"), "ASSIGNEDROLE", "sorted by role after combat")
T.eq(r1.frame.width, 100, "resized after combat")
T.eq(headers[1]:GetAttribute("point"), "LEFT", "growth after combat")
db.raid.sortBy, db.raid.width, db.raid.growth = "group", 72, "down"
apply()

---------------------------------------------------------------------------
-- Nothing changed, nothing drawn (R3.3): same-unit early return and the
-- once-per-frame flush (review P3-01, P3-03)
---------------------------------------------------------------------------

local UnitBars = F.UnitBars
local Button = ns.Button
makeRaid(40)
T.nextFrame()
T.check(not UnitBars.FlushPending(), "idle: nothing waits")
T.eq(UnitBars.flusher.scripts.OnUpdate, nil, "idle: the flush frame has no OnUpdate")
-- Count full redraws (UpdateRole runs only in a full Update that draws),
-- health draws, header unit sets and the game's prediction calls.
local counts = { full = 0, health = 0, setUnit = 0 }
local realRole, realHealth, realSetUnit = Button.UpdateRole, Button.UpdateHealth, Button.SetUnit
local drawn = {}
Button.UpdateRole = function(self) counts.full = counts.full + 1; drawn[self.unit] = true; return realRole(self) end
Button.UpdateHealth = function(self, ...) counts.health = counts.health + 1; return realHealth(self, ...) end
Button.SetUnit = function(self, ...) counts.setUnit = counts.setUnit + 1; return realSetUnit(self, ...) end
local function zero()
    counts.full, counts.health, counts.setUnit = 0, 0, 0
    for k in pairs(drawn) do drawn[k] = nil end
end
local function drawnList()
    local out = {}
    for u in pairs(drawn) do out[#out + 1] = u end
    table.sort(out)
    return table.concat(out, ",")
end

-- A roster update where nobody changed: every header sets "unit" on its
-- five buttons again, and nothing is redrawn, now or at the next frame.
zero()
T.fire("GROUP_ROSTER_UPDATE")
-- (Buttons past a header's five, made for the role sort, are set to no
-- unit each time too, as the game's header does.)
T.eq(counts.setUnit, #ns.kindButtons.raid, "the headers set the unit on all their buttons again")
T.nextFrame()
T.eq(counts.full, 0, "roster update, nobody changed: no full redraw")
T.eq(counts.health, 0, "and no health draw either")
-- A nameplate's name arriving: the headers update again (they listen to
-- UNIT_NAME_UPDATE for every unit), and nothing is redrawn.
zero()
T.fire("UNIT_NAME_UPDATE", "nameplate1")
T.nextFrame()
T.eq(counts.setUnit, #ns.kindButtons.raid, "a nameplate's UNIT_NAME_UPDATE: the headers set every unit again")
T.eq(counts.full, 0, "and no button redraws")
T.eq(counts.health, 0, "not even its health")
-- A group member's name: only that button's name and health are drawn.
zero()
T.world.units.raid7.guid = "Player-1-Member7" -- a new name, the same person
T.world.units.raid7.name = "Renamed"
T.fire("UNIT_NAME_UPDATE", "raid7")
T.nextFrame()
T.eq(buttonFor("raid7").name.text, "Rename", "a member's UNIT_NAME_UPDATE draws its new name")
T.eq(counts.health, 1, "on its own button only")
T.world.units.raid7.name, T.world.units.raid7.guid = "Member7", nil
T.fire("UNIT_NAME_UPDATE", "raid7")
T.nextFrame()

-- A real roster change: two people swap places (raid5 and raid6 now
-- someone else each), one leaves. Only those buttons change.
zero()
local u5, u6 = T.world.units.raid5, T.world.units.raid6
T.world.units.raid5, T.world.units.raid6 = u6, u5
T.world.units.raid40 = nil
T.world.groupSize = 39
T.fire("GROUP_ROSTER_UPDATE")
T.nextFrame()
T.eq(counts.full, 2, "a swap: two full redraws")
T.eq(drawnList(), "raid5,raid6", "only the two buttons whose person changed")
T.eq(buttonFor("raid5").name.text, "Member", "raid5 shows its new person")
T.eq(buttonFor("raid5").health.value, 600, "with their health")
T.eq(buttonFor("raid40"), nil, "the one who left: no button has the unit")
-- Someone joins: one redraw, for the button that shows them.
zero()
makeRaid(40) -- everyone as at first: raid5 and raid6 back too
T.nextFrame()
T.eq(drawnList(), "raid40,raid5,raid6", "a join and the swap back: just those three redrawn")
-- A unit token that changes on a button (the role sort moves people
-- around): a new token always redraws.
zero()
local b9 = buttonFor("raid9")
T.secure(function() b9.frame:SetAttribute("unit", "raid10") end)
T.eq(counts.full, 1, "a new token on a button: redrawn at once")
T.secure(function() b9.frame:SetAttribute("unit", "raid9") end)
zero()

-- Health: ten UNIT_HEALTH events for one unit in one frame are one draw,
-- at the next frame, and one fill of the heal prediction.
local b3 = buttonFor("raid3")
local calls = T.world.predictionCalls
local flushes = 0
b3.Flush = function(self) flushes = flushes + 1 return Button.Flush(self) end
for i = 1, 10 do
    T.world.units.raid3.health = 1000 + i
    T.fire("UNIT_HEALTH", "raid3")
end
T.eq(counts.health, 0, "no draw while the events come in")
T.eq(b3.health.value, 300, "the bar waits for the next frame")
T.check(UnitBars.FlushPending(), "the button is queued")
T.check(UnitBars.flusher.scripts.OnUpdate ~= nil, "the flush frame has an OnUpdate while something waits")
T.nextFrame()
T.eq(counts.health, 1, "ten health events in one frame: one draw")
T.eq(flushes, 1, "queued once, flushed once")
b3.Flush = nil
T.eq(b3.health.value, 1010, "with the last value")
T.eq(T.world.predictionCalls - calls, 1, "and one fill of the heal prediction")
T.eq(UnitBars.flusher.scripts.OnUpdate, nil, "flushed: the OnUpdate is gone")
T.check(not UnitBars.FlushPending(), "and nothing waits")
zero()
T.nextFrame()
T.eq(counts.health, 0, "an idle frame draws nothing")
-- A heal landing: health, heal prediction and absorb in the same frame.
calls = T.world.predictionCalls
T.fire("UNIT_HEALTH", "raid3")
T.fire("UNIT_HEAL_PREDICTION", "raid3")
T.fire("UNIT_ABSORB_AMOUNT_CHANGED", "raid3")
T.nextFrame()
T.eq(T.world.predictionCalls - calls, 1, "health, heals and absorb in one frame: one prediction fill")
-- A full redraw in the same frame draws what was marked: the flush has
-- nothing left to do for it.
zero()
T.fire("UNIT_HEALTH", "raid3")
T.fire("PLAYER_ROLES_ASSIGNED") -- every shown button redrawn in full
T.nextFrame()
T.eq(counts.health, 40, "a health mark then a full redraw: no second draw at the flush")
-- Several units in one frame: each drawn once.
zero()
for i = 1, 40 do
    T.fire("UNIT_HEALTH", "raid" .. i)
    T.fire("UNIT_HEALTH", "raid" .. i)
end
T.nextFrame()
T.eq(counts.health, 40, "forty units, two events each: forty draws")
-- The maximum health only on UNIT_MAXHEALTH (as the game's frames).
T.world.units.raid3.maxHealth = 8000
T.fire("UNIT_HEALTH", "raid3")
T.nextFrame()
T.eq(b3.health.max, 5000, "UNIT_HEALTH leaves the range alone")
T.fire("UNIT_MAXHEALTH", "raid3")
T.nextFrame()
T.eq(b3.health.max, 8000, "UNIT_MAXHEALTH sets it")
T.eq(b3.predict.absorb.max, 8000, "and the overlays' range")
T.world.units.raid3.maxHealth = 5000
T.fire("UNIT_MAXHEALTH", "raid3")
T.nextFrame()
-- A button hidden while it waits: nothing drawn; OnShow catches up.
zero()
T.fire("UNIT_HEALTH", "raid3")
T.secure(function() b3.frame:Hide() end)
T.nextFrame()
T.eq(counts.health, 0, "hidden before the flush: nothing drawn")
T.secure(function() b3.frame:Show() end)
T.eq(counts.full, 1, "shown: one full redraw")

-- The flush itself, with plain objects: an object that errors goes to
-- the error handler and the rest of the pass still draws; an object
-- queued during a flush goes to the next frame.
do
    local log = {}
    local function obj(name, fn)
        return { Flush = function(self) log[#log + 1] = name; if fn then fn(self) end end }
    end
    local errors = {}
    local realHandler = _G.geterrorhandler
    _G.geterrorhandler = function() return function(err) errors[#errors + 1] = err end end
    local a = obj("a")
    local bad = obj("bad", function() error("boom") end)
    local c = obj("c")
    UnitBars.Queue(a)
    UnitBars.Queue(bad)
    UnitBars.Queue(c)
    T.nextFrame()
    _G.geterrorhandler = realHandler
    T.eq(table.concat(log, ","), "a,bad,c", "every queued object flushed, in order")
    T.eq(#errors, 1, "the error went to the error handler")
    T.check(tostring(errors[1]):find("boom", 1, true) ~= nil, "with its message")
    T.check(not UnitBars.FlushPending() and UnitBars.flusher.scripts.OnUpdate == nil, "and the flush is idle after it")
    UnitBars.Queue(bad) -- not stranded: it queues again
    T.check(UnitBars.FlushPending(), "the failed object can be queued again")
    bad.Flush = function() log[#log + 1] = "bad again" end
    T.nextFrame()
    T.eq(log[#log], "bad again", "and is flushed")
    -- Queued during a flush: itself and another, both for the next frame.
    for k in pairs(log) do log[k] = nil end
    local later = obj("later")
    local again = 0
    local first = obj("first", function(self)
        again = again + 1
        if again == 1 then UnitBars.Queue(self) UnitBars.Queue(later) end
    end)
    UnitBars.Queue(first)
    T.nextFrame()
    T.eq(table.concat(log, ","), "first", "queued during the flush: not drawn in the same pass")
    T.check(UnitBars.FlushPending(), "they wait")
    T.check(UnitBars.flusher.scripts.OnUpdate ~= nil, "with the OnUpdate set again")
    T.nextFrame()
    T.eq(table.concat(log, ","), "first,first,later", "drawn at the next frame, once each")
    T.eq(UnitBars.flusher.scripts.OnUpdate, nil, "then idle")
end

-- Garbage: a burst of unit events, and roster updates where nobody
-- changed, make next to none. The mock's own allocations are taken out:
-- readable health (a mock secret is a table), a prediction fill that
-- reuses its table, and each part measured against the same work without
-- Fathom's share (empty frames; the headers with SetUnit stubbed).
local function garbage(fn)
    collectgarbage("collect")
    collectgarbage("stop")
    local before = collectgarbage("count")
    fn()
    local kb = collectgarbage("count") - before
    collectgarbage("restart")
    return kb
end
T.world.healthReadable = true
local realDetailed = _G.UnitGetDetailedHealPrediction
local filled = {}
_G.UnitGetDetailedHealPrediction = function(u, healer, calc)
    local d = T.world.units[u] or {}
    filled.health, filled.maxHealth, filled.heals = d.health or 0, d.maxHealth or 1, d.heals or 0
    filled.myHeals = healer ~= nil and (d.myHeals or 0) or 0
    filled.absorbs, filled.healAbsorbs = d.absorbs or 0, d.healAbsorbs or 0
    calc.values = filled
end
local function frames(n) for _ = 1, n do T.nextFrame() end end
local burst = garbage(function()
    for _ = 1, 50 do
        for i = 1, 40 do
            T.fire("UNIT_HEALTH", "raid" .. i)
            T.fire("UNIT_HEAL_PREDICTION", "raid" .. i)
        end
        T.nextFrame()
    end
end) - garbage(function() frames(50) end)
T.check(burst < 8, ("4,000 health and prediction events in 50 frames: %.1f KB of garbage"):format(burst))
local function rosterBurst() for _ = 1, 20 do T.fire("GROUP_ROSTER_UPDATE") T.nextFrame() end end
-- Fathom's part measured inside it: what the buttons' SetUnit allocates
-- (the header calls it on every button each update), with the collector
-- stopped. A difference of two whole bursts swung by a resize of the
-- interpreter's own tables (the string table) landing in one window and
-- not the other.
local countingSetUnit = Button.SetUnit
local inside, setUnits = 0, 0
Button.SetUnit = function(self, unit)
    local before = collectgarbage("count")
    countingSetUnit(self, unit)
    inside = inside + collectgarbage("count") - before
    setUnits = setUnits + 1
end
garbage(rosterBurst)
Button.SetUnit = countingSetUnit
T.check(setUnits > 0, ("the header set units %d times (the measurement saw them)"):format(setUnits))
T.check(inside < 8, ("20 unchanged roster updates: %.1f KB of garbage from Fathom"):format(inside))
_G.UnitGetDetailedHealPrediction = realDetailed
T.world.healthReadable = false

-- In combat with every identity secret: the GUID can't be compared, so a
-- roster update redraws (as before R3.3), with no error, no protected
-- call and the secrets straight to the widgets; health still flushes once.
T.enterCombat()
T.world.secureCalls = {}
T.world.identitySecret = true
zero()
T.fire("GROUP_ROSTER_UPDATE")
T.nextFrame()
T.eq(counts.full, 40, "secret GUIDs: each button redrawn once (not twice with the roster check)")
T.check(b3.name.secretAspects.Text, "a secret name drawn")
-- A nameplate's name arriving in combat: the headers set every unit again,
-- the GUIDs can't be read, and nothing is redrawn (a real change of person
-- comes with GROUP_ROSTER_UPDATE, whose roster check redraws).
zero()
T.fire("UNIT_NAME_UPDATE", "nameplate1")
T.nextFrame()
T.eq(counts.setUnit, #ns.kindButtons.raid, "secret GUIDs, a nameplate's name: the headers set every unit again")
T.eq(counts.full, 0, "and no button redraws")
zero()
T.fire("GROUP_ROSTER_UPDATE")
T.nextFrame()
T.eq(counts.full, 40, "a roster update with secret GUIDs still redraws, once per button")
-- Someone else behind a token, GUID secret: the roster check draws them.
T.world.units.raid4.name = "Swapped"
zero()
T.fire("GROUP_ROSTER_UPDATE")
T.eq(counts.full, 0, "secret GUID: SetUnit leaves it to the roster check")
T.nextFrame()
T.eq(drawn.raid4, true, "which redraws it at the next frame")
T.world.units.raid4.name = "Member4"
-- A button that drew nobody (its unit not there yet) isn't left alone on
-- a secret GUID: the next unit set draws it.
local b5 = buttonFor("raid5")
T.world.units.raid5.exists = false
b5:Update()
T.check(not b5.drawn, "no unit: nothing drawn")
T.world.units.raid5.exists = nil
zero()
T.fire("UNIT_NAME_UPDATE", "nameplate1")
T.eq(drawn.raid5, true, "the unit there now, GUID secret: drawn at the next unit set")
T.world.units.raid3.health = 42
zero()
T.fire("UNIT_HEALTH", "raid3")
T.fire("UNIT_HEALTH", "raid3")
T.nextFrame()
T.eq(counts.health, 1, "in combat: one draw for two events")
T.check(b3.health.secretAspects.BarValue, "secret health straight to the bar")
T.eq(#T.world.secureCalls, 0, "no protected calls: " .. table.concat(T.world.secureCalls, ", "))
T.world.identitySecret = false
T.leaveCombat()
Button.UpdateRole, Button.UpdateHealth, Button.SetUnit = realRole, realHealth, realSetUnit
makeRaid(30)
T.nextFrame()

---------------------------------------------------------------------------
-- Which shows: Fathom's, the game's, both or neither; the raid tools
---------------------------------------------------------------------------

local C, M = _G.CompactRaidFrameContainer, _G.CompactRaidFrameManager
T.eq(ns.Which("raid"), "fathom", "Fathom's raid frames by default")
T.check(C.parent ~= UIParent and not C:IsVisible(), "the game's raid frames hidden by default")
T.check(not C:IsEventRegistered("GROUP_ROSTER_UPDATE"), "and stop listening")
T.eq(ns.Which("raidTools"), "game", "the game's raid tools by default")
T.check(M.parent == UIParent and M:IsShown(), "the raid tools stay with Fathom's raid frames")
T.check(M:IsEventRegistered("GROUP_ROSTER_UPDATE"), "and keep listening")
local asked
local realApply = ns.Hide.Apply
ns.Hide.Apply = function(keys) asked = keys end
ns.SetWhich("raid", "both")
T.check(db.raid.enabled and not asked.raid, "both: Fathom's on, the game's kept")
T.eq(headers[1].stateDrivers.visibility, "[group:raid] show; hide", "Fathom's headers on")
ns.SetWhich("raid", "game")
T.check(not db.raid.enabled and not asked.raid, "the game's: Fathom's off")
for i, h in ipairs(headers) do
    T.check(h.stateDrivers.visibility == nil and not h:IsShown(), "header " .. i .. " off")
end
ns.SetWhich("raid", "none")
T.check(not db.raid.enabled and asked.raid, "neither: the game's hidden without Fathom's")
T.check(not asked.raidTools, "the raid tools are their own choice")
ns.SetWhich("raid", "fathom")
T.check(db.raid.enabled and asked.raid and not asked.raidTools, "Fathom's: on, the game's raid frames hidden, tools kept")
ns.SetWhich("raidTools", "none")
T.check(asked.raidTools, "raid tools hidden when asked")
ns.Hide.Apply = realApply
apply()
T.check(M.parent ~= UIParent and not M:IsVisible(), "the raid tools panel hidden for real")
T.check(not M:IsEventRegistered("GROUP_ROSTER_UPDATE"), "and stops listening")
local printed
local realPrint = host.Print
host.Print = function(_, msg) printed = msg end
ns.SetWhich("raidTools", "game")
T.eq(printed, "The game's raid tools come back after a /reload.", "raid tools reload note")
ns.SetWhich("raid", "both")
T.eq(printed, "The game's raid frames come back after a /reload.", "raid frames reload note")
host.Print = realPrint
ns.SetWhich("raid", "fathom")
-- The game moving its raid frames back (Edit Mode) puts them back after combat.
local hiddenParent = C.parent
T.enterCombat()
C:SetParent(UIParent)
T.leaveCombat()
T.check(C.parent == hiddenParent, "the game's raid frames hidden again after combat")

---------------------------------------------------------------------------
-- Settings page
---------------------------------------------------------------------------

local page = F.settingsPages.Group
local tabs, byLabel = {}, {}
for _, e in ipairs(page.options) do
    if e.type == "tab" then tabs[#tabs + 1] = e.text end
    if e.label then byLabel[e.label] = e end
end
T.eq(page.title, "Party and raid frames", "one page for both")
T.eq(table.concat(tabs, ","), "Party,Party size,Raid,Raid layout,Raid size,Party buffs and debuffs,Raid buffs and debuffs,Healing,Range and status,Click-casting", "party and raid tabs")
local raidWhich, toolsWhich = byLabel["Raid frames shown"], byLabel["Raid tools shown"]
T.eq(#raidWhich.choices, 4, "raid frames: Fathom's, the game's, both, neither")
T.eq(raidWhich.get(), "fathom", "reads back")
raidWhich.set("both")
T.eq(raidWhich.get(), "both", "round-trips")
raidWhich.set("fathom")
T.eq(#toolsWhich.choices, 2, "raid tools: the game's or hidden")
T.eq(toolsWhich.choices[1].value .. "," .. toolsWhich.choices[2].value, "game,none", "those two")
T.check(toolsWhich.tip:find("ready check", 1, true), "says what the raid tools are")
T.eq(byLabel["Sort the raid"].key, "raid.sortBy", "sorting")
T.eq(#byLabel["Sort the raid"].choices, 2, "by group or by role")
T.eq(byLabel["Groups per line"].key, "raid.groupsPerLine", "groups per line")
T.eq(byLabel["Letters of the name"].key, "raid.nameLength", "name length")
T.eq(byLabel["Raid leader's crown and assistants' flags"].key, "raid.showLeader", "leader crown")
for _, e in ipairs(page.options) do
    for _, field in ipairs({ "text", "tip" }) do
        local s = e[field]
        if s and e.type ~= "tab" and #s > 30 then
            T.check(s:match("^%u") and s:match("[%.%)]$"), "a whole sentence: " .. s:sub(1, 40))
        end
    end
end
-- Rendered in the settings window: a section in the side list for each
-- tab, and each opens (tests/fathom/page_budget.lua checks that each fits).
local Options = T.world.addons.Fathom_Options.ns.Options
Options.Show("Group")
local shown = Options.pages.Group
local listed = 0
for _, s in ipairs(Options.subButtons) do if s:IsShown() then listed = listed + 1 end end
T.eq(listed, #tabs, "a section listed for each tab")
for n, words in ipairs(shown.controls.tabs.labels) do
    Options.subButtons[n]:Click()
    T.eq(shown.controls.tabs.selected, n, words .. " opens")
end
-- A change from the page reaches the raid frames.
db.raid.height = 40
page.onChange(host, "raid.height", 40)
T.eq(r1.frame.height, 40, "a change from the page applies")
db.raid.height = 36
apply()
-- Only what moved is redone (R3.15, review P3-08): count each kind's
-- button layouts and the attributes set on each kind's headers.
do
    local layouts = { party = 0, raid = 0 }
    local attrs = { party = 0, raid = 0 }
    local realLayout = Button.Layout
    Button.Layout = function(self) layouts[self.kind] = layouts[self.kind] + 1 return realLayout(self) end
    local function watch(h, kind)
        local real = h.SetAttribute
        h.SetAttribute = function(self, k, ...)
            if not tostring(k):find("^child") and k ~= "unit" then attrs[kind] = attrs[kind] + 1 end
            return real(self, k, ...)
        end
        return function() h.SetAttribute = nil end
    end
    local undo = { watch(ns.header, "party") }
    for _, h in ipairs(headers) do undo[#undo + 1] = watch(h, "raid") end
    local function step(key, value)
        layouts.party, layouts.raid, attrs.party, attrs.raid = 0, 0, 0, 0
        local t, k = db, key
        local kind, sub = key:match("^(%a+)%.(.+)$")
        if kind then t, k = db[kind], sub end
        t[k] = value
        page.onChange(host, key, value)
    end
    step("raid.width", 80)
    T.eq(layouts.party, 0, "a raid width step: no party button redone")
    T.eq(layouts.raid, #ns.kindButtons.raid, "the raid buttons are")
    T.eq(attrs.party, 0, "and the party header is left alone")
    T.check(attrs.raid > 0, "the raid headers take the new size")
    T.eq(r1.frame.width, 80, "which reaches the buttons")
    step("party.width", 130)
    T.eq(layouts.raid, 0, "a party width step: no raid button redone")
    T.eq(layouts.party, #ns.kindButtons.party, "the party buttons are")
    T.eq(attrs.raid, 0, "and no raid header touched")
    T.check(attrs.party > 0, "the party header takes the new size")
    step("raid.showName", false)
    T.eq(attrs.raid + attrs.party, 0, "names off: no header touched")
    T.eq(layouts.party, 0, "nor a party button")
    T.eq(layouts.raid, #ns.kindButtons.raid, "only the raid buttons redone")
    T.check(not r1.name:IsShown(), "and the names go")
    step("raid.groupSpacing", 10)
    T.eq(layouts.raid + layouts.party, 0, "space between groups: no button layout redone")
    T.eq(attrs.party, 0, "nor the party header")
    T.check(attrs.raid > 0, "the raid headers move")
    step("classColours", false)
    T.eq(attrs.raid + attrs.party, 0, "class colours: no header touched")
    T.eq(layouts.raid + layouts.party, #ns.buttons, "every button redrawn, party and raid")
    -- In combat the header part waits, as every header change does.
    T.enterCombat()
    T.world.secureCalls = {}
    step("raid.height", 30)
    T.eq(#T.world.secureCalls, 0, "a step in combat makes no protected call")
    T.eq(r1.frame.height, 36, "the size waits")
    T.leaveCombat()
    T.eq(r1.frame.height, 30, "and comes after combat")
    Button.Layout = realLayout
    for _, u in ipairs(undo) do u() end
    db.raid.width, db.raid.height, db.raid.showName, db.raid.groupSpacing = 72, 36, true, 6
    db.party.width, db.classColours = 120, true
    apply()
end

---------------------------------------------------------------------------
-- Edit Mode and presets
---------------------------------------------------------------------------

local E = F.EditMode
local point, x, y = E.Position("Group.raid")
T.eq(table.concat({ point, x, y }, ","), "TOPLEFT,240,-32", "default (Damage): top left, right of the party frames and the game's raid tools")
T.eq(A.points[1][1], "TOPLEFT", "placed there")
T.check(E.ApplyPreset("Healer"), "the Healer layout applies")
point, x, y = E.Position("Group.raid")
T.eq(table.concat({ point, x, y }, ","), "BOTTOM,0,207", "healer: low in the middle")
T.eq(A.points[1][1], "BOTTOM", "the raid frames moved")
E.ApplyPreset("Tank")
point, x, y = E.Position("Group.raid")
T.eq(table.concat({ point, x, y }, ","), "TOPLEFT,240,-24", "tank: higher at the top left, clear of the raid tools")
T.enterCombat()
T.world.secureCalls = {}
E.ApplyPreset("DPS")
T.eq(#T.world.secureCalls, 0, "no protected calls placing in combat")
T.eq(A.points[1][1], "TOPLEFT", "not moved in combat")
T.eq(A.points[1][5], -24, "still the tank place")
T.leaveCombat()
T.eq(A.points[1][5], -32, "moved after combat")
-- The game's raid tools panel sits at TOPLEFT -7, -140, about 200 px wide
-- when open: Fathom's top-left places stay clear of it.
for _, p in ipairs({ { "TOPLEFT", 240, -32 }, ns.RAID_PRESETS.Tank }) do
    if p[1] == "TOPLEFT" then T.check(p[2] >= 230, ("TOPLEFT %d, %d clear of the raid tools"):format(p[2], p[3])) end
end
for _, key in ipairs({ "Healer", "Tank" }) do
    local p = ns.RAID_PRESETS[key]
    T.check(type(p[1]) == "string" and type(p[2]) == "number" and type(p[3]) == "number", key .. " preset as { point, x, y }")
end

---------------------------------------------------------------------------
-- Profiles
---------------------------------------------------------------------------

db.raid.width = 140
apply()
F.DB.CreateProfile("Raider")
F.DB.char.override = "Raider"
F.SetProfileChanged()
T.eq(r1.frame.width, 72, "a new profile's raid defaults applied")

---------------------------------------------------------------------------
-- Raid frames off from the start: no raid buttons are made
---------------------------------------------------------------------------

-- The game's raid frames chosen (in the profile now in use), then a reload.
ns.SetWhich("raid", "game")
T.fire("PLAYER_LOGOUT")
T.saveVariables("FathomDB", "FathomCharDB")
local sv = T.world.sv
sv.FathomDB.windowText = 1.3 -- and the biggest text size in windows (2.20)
T.reset()
setup()
T.world.sv = sv
F = T.loadAddon("Fathom", { modulesOn = true })
T.login()
ns = T.world.addons.Fathom_Group.ns
T.eq(F.Modules.state.Group.status, "loaded", "loads again")
T.eq(ns.Which("raid"), "game", "the choice was kept")
T.eq(#ns.kindButtons.raid, 0, "the game's raid frames chosen: no raid buttons made")
T.check(_G.CompactRaidFrameContainer.parent == UIParent, "and the game's raid frames stay")
T.enterCombat()
ns.SetWhich("raid", "fathom")
T.eq(#ns.kindButtons.raid, 0, "picking Fathom's in combat makes nothing yet")
T.leaveCombat()
T.eq(#ns.kindButtons.raid, 40, "all forty made once combat ends")
-- Every section still opens at 130% text.
T.eq(F.Kit.textScale(), 1.3, "130% text in windows")
SlashCmdList.FATHOM("")
Options = T.world.addons.Fathom_Options.ns.Options
Options.Show("Group")
shown = Options.pages.Group
for n, words in ipairs(shown.controls.tabs.labels) do
    Options.subButtons[n]:Click()
    T.eq(shown.controls.tabs.selected, n, words .. " opens at 130%")
end

---------------------------------------------------------------------------
-- Saved settings from 3.1 (schema 1): each keeps what it showed
---------------------------------------------------------------------------

-- Load with this saved account file (and the opt-in modules on).
local function boot(file)
    T.reset()
    setup()
    T.world.sv = { FathomDB = file }
    F = T.loadAddon("Fathom", { modulesOn = true })
    T.login()
    ns = T.world.addons.Fathom_Group.ns
end
-- A 3.1 tester who hid the game's raid frames (and with them the tools).
boot({ version = 1, modules = { Group = true },
    profiles = { Default = { Group = { raid = { hideGame = true } } }, Healing = {} } })
T.eq(F.DB.account.version, F.DB.SCHEMA, "migrated to the current schema")
T.eq(ns.Which("raid"), "none", "3.1 hidden: still hidden, no Fathom raid frames")
T.eq(ns.Which("raidTools"), "none", "and the raid tools still hidden with them")
T.eq(#ns.kindButtons.raid, 0, "no raid buttons made")
T.check(_G.CompactRaidFrameContainer.parent ~= UIParent, "the game's raid frames hidden")
T.check(_G.CompactRaidFrameManager.parent ~= UIParent, "the game's raid tools hidden")
T.eq(ns.Which("party"), "fathom", "the party choice untouched")
local healing = rawget(F.DB.account.profiles, "Healing")
T.eq(healing.Group.raid.enabled, false, "another profile of a Group player keeps the game's raid frames")
T.eq(healing.Group.raid.hideGame, false, "(shown)")
-- Saved as it is now: the same at the next login.
T.fire("PLAYER_LOGOUT")
T.saveVariables("FathomDB", "FathomCharDB")
local again = T.world.sv
T.eq(again.FathomDB.version, F.DB.SCHEMA, "saved at the current schema")
T.reset()
setup()
T.world.sv = again
F = T.loadAddon("Fathom")
T.login()
ns = T.world.addons.Fathom_Group.ns
T.eq(ns.Which("raid") .. "," .. ns.Which("raidTools"), "none,none", "kept over the next login")

-- A 3.1 tester who left the default, the game's raid frames: nothing of
-- Group's saved, the module on account-wide.
boot({ version = 1, modules = { Group = true }, profiles = { Default = {} } })
T.eq(ns.Which("raid"), "game", "3.1 default: the game's raid frames stay")
T.eq(ns.Which("raidTools"), "game", "and the raid tools")
T.eq(#ns.kindButtons.raid, 0, "no raid buttons made")
T.check(_G.CompactRaidFrameContainer.parent == UIParent, "the game's raid frames not hidden")
-- A profile made after the update gets the new defaults; picked while the
-- whole UI is hidden (Alt+Z), its buttons are made once it shows again.
UIParent:Hide()
F.DB.CreateProfile("Fresh")
F.DB.char.override = "Fresh"
F.SetProfileChanged()
T.eq(ns.Which("raid"), "fathom", "a new profile: Fathom's raid frames")
T.eq(ns.Which("raidTools"), "game", "with the game's raid tools")
T.eq(#ns.kindButtons.raid, 0, "UI hidden: the headers make nothing yet")
T.eq(ns.raidHeaders[1].stateDrivers.visibility, "[group:raid] show; hide", "but are set up")
T.enterCombat()
UIParent:Show() -- the game runs OnShow on children shown with UIParent
T.eq(#ns.kindButtons.raid, 0, "shown in combat: waits")
T.leaveCombat()
T.eq(#ns.kindButtons.raid, 40, "made once the UI shows, out of combat")
ns.raidAnchor.scripts.OnShow(ns.raidAnchor)
T.eq(#ns.kindButtons.raid, 40, "and only once")

-- Group never on in 3.1: its profiles get the new defaults.
T.reset()
setup()
T.world.sv = { FathomDB = { version = 1, modules = { Units = true }, profiles = { Default = {} } } }
F = T.loadAddon("Fathom")
T.login()
T.eq(F.DB.account.version, F.DB.SCHEMA, "migrated")
T.eq(rawget(rawget(F.DB.account.profiles, "Default"), "Group"), nil,
    "Group off in 3.1: nothing kept, so the new defaults apply once it is switched on")

-- A brand-new install: Fathom's raid frames.
T.reset()
setup()
F = T.loadAddon("Fathom", { modulesOn = true })
T.login()
ns = T.world.addons.Fathom_Group.ns
T.eq(ns.Which("raid"), "fathom", "a new install: Fathom's raid frames")
T.eq(#ns.kindButtons.raid, 40, "made at load")
T.done("raid")
