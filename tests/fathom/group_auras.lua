-- Buffs, debuffs and the dispel highlight on the party and raid frames
-- (roadmap 3.4), through the core's Fathom.AuraRow and the game's aura
-- container (mocked in tests/lib/wow.lua from the forever source).
local T = dofile("tests/lib/wow.lua")

local function read(path)
    local f = assert(io.open(path))
    local s = f:read("*a")
    f:close()
    return s
end

-- Fathom's own code never calls an aura API: the container does that.
for _, path in ipairs({ "Fathom_Group/Auras.lua", "Fathom_Group/Button.lua", "Fathom_Group/Group.lua" }) do
    local src = read(path):gsub("%-%-[^\n]*", "") -- code only, not comments
    T.check(not src:find("C_UnitAuras", 1, true), path .. " calls no C_UnitAuras function")
    T.check(not src:find("UnitAura", 1, true) and not src:find("UnitBuff", 1, true) and not src:find("UnitDebuff", 1, true),
        path .. " reads no aura")
end
T.check(not read("Fathom_Group/Auras.lua"):find("OnUpdate", 1, true), "Auras.lua has no OnUpdate")
T.check(read("Fathom_Group/Fathom_Group.toc"):find("\nAuras.lua\nGroup.lua", 1, true) ~= nil, "Auras.lua in the TOC, before Group.lua")

-- Every C_UnitAuras call counted, from any code.
local auraCalls = 0
local function countAuraCalls()
    for k, fn in pairs(C_UnitAuras) do
        if type(fn) == "function" then
            C_UnitAuras[k] = function(...) auraCalls = auraCalls + 1 return fn(...) end
        end
    end
end

local function boot(opts)
    opts = opts or {}
    T.reset()
    if opts.sv then T.world.sv = opts.sv end
    if opts.noTemplate then T.world.templates.CustomAuraContainerTemplate = nil end
    countAuraCalls()
    auraCalls = 0
    _G.Settings = {
        RegisterCanvasLayoutCategory = function(frame, name) return { frame = frame, name = name } end,
        RegisterAddOnCategory = function() end,
    }
    _G.GameTooltip = T.newObject("GameTooltip", "GameTooltip")
    T.world.units.player = { name = "Tester", class = "PRIEST", isPlayer = true, health = 800, maxHealth = 1000,
        power = 500, maxPower = 1000, powerType = 0, level = 60, role = "HEALER" }
    T.world.player.role = "HEALER"
    T.addon("Fathom_Options")
    T.addon("Fathom_Group")
    local F = T.loadAddon("Fathom", { modulesOn = true })
    T.login()
    return F, T.world.addons.Fathom_Group.ns
end

local F, ns = boot()
local AuraRow = F.AuraRow
local host = ns.host
local db = host:GetDB()
T.eq(F.Modules.state.Group.status, "loaded", "Group loads")
T.check(AuraRow.Available(), "the aura container is there on Forever")

---------------------------------------------------------------------------
-- Two containers on every party button, each the button's child; raid
-- buttons get theirs once someone is in them
---------------------------------------------------------------------------

T.eq(#ns.kindButtons.party, 5, "five party buttons")
T.eq(#ns.kindButtons.raid, 40, "forty raid buttons")
T.eq(#T.world.auraContainers, 10, "solo: two containers on each party button, none on the empty raid buttons")
local function handles(b) return ns.Auras.handles[b] end
T.eq(handles(ns.kindButtons.raid[1]), nil, "an empty raid button has none")
local p1 = ns.kindButtons.party[1]
local pb, pd = handles(p1).buffs.container, handles(p1).debuffs.container
T.check(pb.parent == p1.frame and pd.parent == p1.frame, "children of the secure unit button")
T.eq(pb.template, "CustomAuraContainerTemplate", "from the template made for addons")
T.check(pb.level > p1.over:GetFrameLevel(), "above the bars and texts")

-- Buffs: yours, as the game's raid frames pick them (ProcessAura's Buff
-- class: heals over time, shields, long buffs), top right, growing left.
-- Not RAID_IN_COMBAT: Forever's spells lack that flag and the row stayed
-- empty in game (2026-11-25).
local g = pb.groups.buffs
T.eq(g.filter, "HELPFUL|PLAYER", "your buffs on them")
T.check(not g.filter:find("RAID_IN_COMBAT", 1, true), "not only the ones flagged for raid frames in combat")
T.eq(g.candidateFilters.processedAuraType, AuraUtil.AuraUpdateChangedType.Buff, "the ones the game's raid frames show as buffs")
T.eq(g.sortMethod, AuraContainerSortMethod.Expiration, "soonest to end first")
T.eq(g.max, 3, "three on a party frame")
T.eq(g.layout.elementWidth, 17, "a little smaller than the debuffs")
T.eq(g.layout.elementSpacing, 1, "spacing 1")
T.eq(pb.policy[1], CustomAuraContainerAuraProcessingPolicy.ProcessAura, "ProcessAura policy on the buffs container")
T.eq(pb.policy[2], nil, "with its default options (buffs not ignored)")
T.eq(pb.flow.anchorPoint .. "," .. pb.flow.h .. "," .. pb.flow.v, "TOPRIGHT,-1,-1", "top right, growing left")
local pt = pb.points[1]
T.check(pt[1] == "TOPRIGHT" and pt[2] == p1.health and pt[3] == "TOPRIGHT" and pt[4] == -2 and pt[5] == -2,
    "inside the health bar's top right corner")
T.eq(pb.flow.lineSize, 120 - 6, "no wider than the frame")

-- Debuffs: the game's raid frames' rules (ProcessAura), then the ones you
-- can dispel, bottom left, growing right and wrapping up.
T.eq(pd.policy[1], CustomAuraContainerAuraProcessingPolicy.ProcessAura, "ProcessAura policy")
local d, x = pd.groups.debuffs, pd.groups.dispel
T.eq(d.filter, "HARMFUL", "debuffs")
-- The policy classes a debuff you can dispel as Dispel, others it shows as
-- Debuff: with the dispel row on (by you) each row takes one class, so
-- none shows twice and none is dropped.
T.eq(d.candidateFilters.processedAuraType, AuraUtil.AuraUpdateChangedType.Debuff, "debuffs: those you can't dispel")
T.eq(pd.groups.dispel.candidateFilters.processedAuraType, AuraUtil.AuraUpdateChangedType.Dispel, "dispel: those you can")
-- The dispel row off: the debuffs row shows both classes, as the game's
-- raid frames' debuff list does (none dropped).
local deb, dis = ns.Auras.Candidates({ dispel = false, dispelBy = "me" })
T.check(deb == nil and dis == nil, "dispel row off: debuffs row unfiltered (Debuff and Dispel)")
deb, dis = ns.Auras.Candidates({ dispel = true, dispelBy = "anyone" })
T.check(deb == nil and dis == nil, "anyone: both unfiltered (a debuff you can dispel shows in both)")
T.eq(d.sortMethod, AuraContainerSortMethod.UnitFrameDebuff, "in their order")
T.eq(d.max, 3, "three")
T.eq(d.layout.elementWidth, 20, "20 px")
T.eq(x.filter, "HARMFUL|RAID", "then the ones you can dispel")
T.eq(x.max, 2, "two")
T.eq(x.layout.elementWidth, 20, "as large")
T.check(d.layout.layoutIndex < x.layout.layoutIndex, "after the others")
T.eq(pd.flow.anchorPoint .. "," .. pd.flow.h .. "," .. pd.flow.v, "BOTTOMLEFT,1,1", "bottom left, growing right, then up")
pt = pd.points[1]
T.check(pt[1] == "BOTTOMLEFT" and pt[2] == p1.health and pt[4] == 2 and pt[5] == 2, "inside the health bar's bottom left corner")

-- The highlight: one slot over the whole button.
local slot = pd.slots.highlight
T.eq(slot.filter, "HARMFUL|RAID", "highlight: a debuff you can dispel")
T.check(slot.enabled, "on")
T.check(slot.button.points[1][1] == "ALL" and slot.button.points[1][2] == p1.frame, "covers the whole frame")
T.eq(slot.button.mouse, false, "takes no mouse: clicks and the unit tooltip stay the frame's")
T.eq(#slot.button.acDispel, 4, "four edges in the dispel colour")
T.check(slot.button.acLetter ~= nil, "and the colour-blind letter")

-- Each button drawn once: no time left (the game's raid frames hide it),
-- the dispel edge on debuffs, clicks through to the frame.
local b1 = d.buttons[1]
local parts = AuraRow.parts[b1]
T.check(b1.acIcon == parts.icon and b1.acCooldown == parts.cd, "icon and cooldown handed over")
T.check(b1.acTime == nil and parts.time == nil, "no time left on party and raid icons")
T.eq(b1.mouseClicks, false, "clicks pass through to the frame (click-casting, targeting)")
T.check(b1.acHideTooltipInCombat ~= true, "party: the aura tooltip in combat too")
T.eq(b1.width, 20, "drawn at its size")
T.eq(#g.buttons, 10, "the container's first 10 buttons")

-- Party icons take the pointer for their tooltip.
T.check(b1.mouseMotion ~= false, "party: hover shows the aura's tooltip")

-- Raid: made the first time a button has someone in it.
local function makeRaid(n)
    for i = 1, 40 do T.world.units["raid" .. i] = nil end
    for i = 1, n do
        T.world.units["raid" .. i] = { name = i == 1 and "Tester" or ("Member" .. i), class = "MAGE", isPlayer = true,
            health = 100, maxHealth = 100, level = 60, role = "DAMAGER" }
    end
    T.world.raid, T.world.groupSize = n > 0 or nil, n > 0 and n or 1
    T.fire("GROUP_ROSTER_UPDATE")
    T.runStateDrivers()
end
makeRaid(10)
T.eq(#T.world.auraContainers, 90, "joining a raid out of combat: containers on all 40 raid buttons")
local r1
for _, b in ipairs(ns.kindButtons.raid) do if b.unit == "raid1" then r1 = b end end
local rb, rd = handles(r1).buffs.container, handles(r1).debuffs.container
T.eq(rd:GetUnit(), "raid1", "on its unit")
-- Someone shown first in combat (reinforcements, a join during trash):
-- their button already has its containers, and they follow at once.
T.enterCombat()
makeRaid(11)
T.eq(#T.world.auraContainers, 90, "none made in combat")
local r11
for _, b in ipairs(ns.kindButtons.raid) do if b.unit == "raid11" then r11 = b end end
T.eq(handles(r11).debuffs.container:GetUnit(), "raid11", "the newcomer's icons follow them in combat")
T.eq(handles(r11).buffs.container:GetUnit(), "raid11", "buffs too")
T.leaveCombat()
makeRaid(0)
T.eq(rd:GetUnit(), "none", "the raid gone: no unit")
-- The same, smaller, and no pointer on raid icons at all.
T.eq(rb.groups.buffs.max, 2, "raid: two buffs")
T.eq(rb.groups.buffs.filter, "HELPFUL|PLAYER", "raid: your buffs on them")
T.eq(rb.policy[1], CustomAuraContainerAuraProcessingPolicy.ProcessAura, "raid: ProcessAura policy on the buffs")
T.eq(rb.groups.buffs.candidateFilters.processedAuraType, AuraUtil.AuraUpdateChangedType.Buff, "raid: the Buff class")
T.eq(rb.groups.buffs.layout.elementWidth, 12, "raid: 12 px buffs")
T.eq(rd.groups.debuffs.max, 2, "raid: two debuffs")
T.eq(rd.groups.debuffs.layout.elementWidth, 14, "raid: 14 px debuffs")
T.eq(rd.groups.dispel.max, 1, "raid: one you can dispel")
T.check(rd.slots.highlight ~= nil, "raid: the highlight")
T.eq(rd.groups.debuffs.buttons[1].acHideTooltipInCombat, true, "raid: no aura tooltip in combat")
T.check(rd.groups.debuffs.buttons[1].mouseMotion ~= false, "raid: icons take the pointer for their tooltip")
T.eq(rd.groups.debuffs.buttons[1].mouseClicks, false, "nor clicks")
T.eq(rd.flow.lineSize, 72 - 6, "raid: rows no wider than the frame")

-- No Lua fields written on the containers, their buttons or the secure
-- unit buttons.
local function addonFields(list)
    local bad = {}
    for _, f in ipairs(list) do
        for k in pairs(f) do
            if not (T.mockWrote[f] and T.mockWrote[f][k]) then bad[#bad + 1] = tostring(k) end
        end
    end
    return table.concat(bad, ",")
end
T.eq(addonFields(T.world.auraContainers), "", "no fields written on the containers")
T.eq(addonFields(T.world.auraButtons), "", "no fields written on the aura buttons")
local secure = {}
for _, b in ipairs(ns.buttons) do secure[#secure + 1] = b.frame end
T.eq(addonFields(secure), "", "no fields written on the unit buttons")

---------------------------------------------------------------------------
-- Units: the containers follow the header's buttons
---------------------------------------------------------------------------

local function buttonFor(unit)
    for _, b in ipairs(ns.kindButtons.party) do if b.unit == unit then return b end end
end
local function containersOf(b) return handles(b).buffs.container, handles(b).debuffs.container end
T.world.units.party1 = { name = "Tankard", class = "WARRIOR", isPlayer = true, health = 900, maxHealth = 1000,
    level = 60, role = "TANK" }
T.world.units.party2 = { name = "Stabby", class = "ROGUE", isPlayer = true, health = 400, maxHealth = 800,
    level = 60, role = "DAMAGER" }
T.world.groupSize = 3
T.fire("GROUP_ROSTER_UPDATE")
T.runStateDrivers()
local tank = buttonFor("party1")
local tb, td = containersOf(tank)
T.eq(tb:GetUnit() .. "," .. td:GetUnit(), "party1,party1", "each container on its button's unit")
local me = buttonFor("player")
T.eq(select(2, containersOf(me)):GetUnit(), "player", "you too")

-- The same token, someone else: a full rebuild (no UNIT_AURA comes).
local before = td.rebuilds
T.fire("GROUP_ROSTER_UPDATE")
T.nextFrame()
T.eq(td.rebuilds, before, "a roster event where nobody changed rebuilds nothing")
T.world.units.party1 = { name = "Newcomer", class = "MAGE", isPlayer = true, health = 900, maxHealth = 1000,
    level = 60, role = "TANK" }
T.fire("GROUP_ROSTER_UPDATE")
T.nextFrame()
T.eq(tank.name.text, "Newcomer", "someone else on the tank's button")
T.check(td.rebuilds > before and tb.rebuilds > 0, "both its containers rebuild")

-- In combat: someone joins, units move between buttons; the containers
-- follow through their own calls, nothing protected, no aura read.
T.enterCombat()
T.world.aurasSecret = true
T.world.secureCalls = {}
T.world.units.party3 = { name = "Latecomer", class = "DRUID", isPlayer = true, health = 900, maxHealth = 1000,
    level = 60, role = "DAMAGER" }
T.world.groupSize = 4
T.fire("GROUP_ROSTER_UPDATE")
T.runStateDrivers()
T.nextFrame()
local late = buttonFor("party3")
T.check(late ~= nil, "the latecomer has a button")
T.eq(select(2, containersOf(late)):GetUnit(), "party3", "its containers follow, in combat")
local inCombat = false
for i = 1, #T.world.auraContainers do
    for _, c in ipairs(T.world.auraContainers[i].acCalls) do
        if c == "SetUnit (combat)" then inCombat = true end
    end
end
T.check(inCombat, "SetUnit, the container's inbound call, in combat")
T.eq(#T.world.secureCalls, 0, "nothing protected called in combat")
T.eq(auraCalls, 0, "no aura API called by Fathom, ever")
T.eq(T.world.auraButtonRefusals or 0, 0, "no aura button touched while auras are secret")

-- Settings in combat: filters, counts and on/off at once; looks wait.
db.party.auras.dispelBy = "anyone"
db.party.auras.debuffCount = 5
db.party.auras.size = 26
local page = F.settingsPages.Group
page.onChange(host, "party.auras.debuffCount", 5)
T.check(not AuraRow.Waiting(handles(tank).debuffs), "a count change redraws no icon (container calls only)")
page.onChange(host, "party.auras.size", 26)
T.eq(td.groups.dispel.filter, "HARMFUL|RAID_PLAYER_DISPELLABLE", "anyone: the dispel row, at once")
T.eq(td.slots.highlight.filter, "HARMFUL|RAID_PLAYER_DISPELLABLE", "and the highlight")
T.eq(td.groups.debuffs.max, 5, "count at once")
T.eq(td.groups.debuffs.layout.elementWidth, 26, "row spacing follows the new size at once")
T.eq(td.groups.debuffs.buttons[1].width, 20, "but the buttons aren't touched while closed")
T.check(AuraRow.Waiting(handles(tank).debuffs), "their redraw waits")
T.eq(rd.groups.debuffs.max, 2, "a party setting leaves the raid frames alone")
db.party.auras.highlight = false
page.onChange(host, "party.auras.highlight", false)
T.eq(td.slots.highlight.enabled, false, "highlight off at once, in combat")
T.eq(#T.world.secureCalls, 0, "still nothing protected")
T.leaveCombat()
T.world.aurasSecret = false
T.fire("ADDON_RESTRICTION_STATE_CHANGED", 4, 0)
T.eq(td.groups.debuffs.buttons[1].width, 26, "redrawn once the game opens the buttons")
db.party.auras.highlight, db.party.auras.dispelBy, db.party.auras.debuffCount, db.party.auras.size = true, "me", 3, 20
page.onChange(host, "party.auras.highlight", true)
T.eq(td.slots.highlight.enabled, true, "highlight on again")
T.eq(td.slots.highlight.filter, "HARMFUL|RAID", "by you again")

-- Rows off: their groups off; every row off: the container off and hidden.
db.party.auras.buffs = false
page.onChange(host, "party.auras.buffs", false)
T.check(not tb:IsEnabled() and not tb:IsShown(), "buffs off: that container off and hidden")
T.check(td:IsEnabled(), "the debuffs stay")
db.party.auras.debuffs, db.party.auras.dispel = false, false
page.onChange(host, "party.auras.dispel", false)
T.check(td:IsEnabled() and td.slots.highlight.enabled, "the highlight alone keeps its container on")
T.check(not td.groups.debuffs.enabled and not td.groups.dispel.enabled, "with its rows off")
db.party.auras.highlight = false
page.onChange(host, "party.auras.highlight", false)
T.check(not td:IsEnabled() and not td:IsShown(), "nothing on: off and hidden")
for _, k in ipairs({ "buffs", "debuffs", "dispel", "highlight" }) do db.party.auras[k] = true end
ns.Apply()
T.check(tb:IsEnabled() and td:IsEnabled() and td.groups.debuffs.enabled and td.slots.highlight.enabled, "all on again")

-- Fathom's raid frames off: their containers off.
ns.SetWhich("raid", "game")
T.check(not rd:IsEnabled() and not rb:IsEnabled(), "the game's raid frames: Fathom's containers off")
ns.SetWhich("raid", "fathom")
T.check(rd:IsEnabled() and rb:IsEnabled(), "back on")
T.eq(#T.world.auraContainers, 90, "never a second container")

-- Theme changes reach the icons.
F.Themes.Set("neutral")
local back = AuraRow.parts[td.groups.debuffs.buttons[1]].back
T.eq(T.rgb(back.color or { back:GetVertexColor() }), T.rgb(F.Themes.builtin.neutral.line2), "theme line follows the theme")

---------------------------------------------------------------------------
-- Settings: a tab each, greyed with the frames and the rows
---------------------------------------------------------------------------

local tabs, byKey = {}, {}
for _, e in ipairs(page.options) do
    if e.type == "tab" then tabs[#tabs + 1] = e.text end
    if type(e.key) == "string" and e.key:find("%.auras%.") then byKey[e.key] = e end
    T.check(not (e.text and e.text:find("Not there yet", 1, true)), "no \"not there yet\" note")
end
T.check(table.concat(tabs, ","):find("Raid size,Party buffs and debuffs,Raid buffs and debuffs,Healing", 1, true) ~= nil,
    "a buffs and debuffs tab each, after the sizes")
local n = 0
for k, e in pairs(byKey) do
    n = n + 1
    T.check(e.enabledWhen ~= nil, k .. " greyed while the frames aren't Fathom's")
    if e.type == "slider" then T.check(ns.LIMITS[k] ~= nil, k .. " has its limits") end
end
T.eq(n, 20, "ten settings each")
T.eq(ns.LIMITS["party.auras.buffCount"][2], 10, "counts stop at 10: no button made in combat later")
T.eq(byKey["raid.auras.dispelBy"].type, "dropdown", "dispellable by you or anyone")
T.check(byKey["party.auras.size"].tip:find("the change shows once that ends", 1, true), "the wait explained")
db.party.auras.buffs = false
T.check(not byKey["party.auras.buffCount"].enabledWhen(), "buff count greyed with buffs off")
T.check(byKey["party.auras.buffCount"].whyNot():find("Buffs", 1, true), "and says why")
T.check(byKey["party.auras.size"].enabledWhen(), "size still on: debuffs use it")
db.party.auras.dispel, db.party.auras.highlight = false, false
T.check(not byKey["party.auras.dispelBy"].enabledWhen(), "dispelled by greyed with the row and highlight off")
db.party.auras.buffs, db.party.auras.dispel, db.party.auras.highlight = true, true, true
ns.SetWhich("party", "game")
T.check(not byKey["party.auras.buffs"].enabledWhen(), "greyed with the game's party frames")
ns.SetWhich("party", "fathom")

-- "Show tooltips on icons": on by default for both; off, the icons take
-- no pointer (no tooltips); clicks always pass through. A restyle: never while the buttons are closed.
local tt = byKey["party.auras.tooltips"]
T.eq(tt.label, "Show tooltips on icons", "the tooltips toggle")
T.check(tt.tip:find("Off: no tooltips on the icons.", 1, true), "its tip says what off does")
T.check(not tt.tip:find("mouseover", 1, true), "and no longer that off is needed for mouseover casting")
T.check(tt.tip:find("the change shows once that ends", 1, true), "and that a change can wait")
T.eq(db.party.auras.tooltips, true, "party: on by default")
T.eq(db.raid.auras.tooltips, true, "raid: on by default too (Linus, 2026-11-25)")
db.party.auras.buffs, db.party.auras.debuffs, db.party.auras.dispel = false, false, false
T.check(not tt.enabledWhen(), "greyed with every icon row off")
db.party.auras.buffs, db.party.auras.debuffs, db.party.auras.dispel = true, true, true
local pdb = handles(ns.kindButtons.party[1]).debuffs
local pIcon = pdb.container.groups.debuffs.buttons[1]
local rIcon = rd.groups.debuffs.buttons[1]
T.check(pIcon.mouseMotion ~= false, "party icon: takes the pointer")
-- The raid's setting changed in the database but not applied: a party
-- change must not apply it.
db.raid.auras.tooltips = false
db.party.auras.tooltips = false
page.onChange(host, "party.auras.tooltips", false)
T.eq(pIcon.mouseMotion, false, "off, out of combat: at once")
T.eq(pIcon.mouseClicks, false, "clicks still pass through")
T.eq(rIcon.mouseMotion, true, "a party setting leaves the raid icons alone (their pending change not applied)")
db.raid.auras.tooltips = true
-- A row off while tooltips change: shown again, its icons have the new look.
local pBuffs = handles(ns.kindButtons.party[1]).buffs
local buffIcon = pBuffs.container.groups.buffs.buttons[1]
db.party.auras.tooltips = true
page.onChange(host, "party.auras.tooltips", true)
T.eq(buffIcon.mouseMotion, true, "buff icons take the pointer with tooltips on")
db.party.auras.buffs = false
page.onChange(host, "party.auras.buffs", false)
db.party.auras.tooltips = false
page.onChange(host, "party.auras.tooltips", false)
db.party.auras.buffs = true
page.onChange(host, "party.auras.buffs", true)
T.check(pBuffs.container:IsEnabled(), "buffs on again")
T.eq(buffIcon.mouseMotion, false, "with tooltips off now: no pointer on them")
-- Raid tooltips switched off in combat: waits until the game opens the icons.
T.enterCombat()
T.world.aurasSecret = true
local refusedBefore = T.world.auraButtonRefusals or 0
db.raid.auras.tooltips = false
page.onChange(host, "raid.auras.tooltips", false)
T.eq(rIcon.mouseMotion, true, "in combat: not touched")
T.eq(T.world.auraButtonRefusals or 0, refusedBefore, "without trying")
T.eq(#T.world.secureCalls, 0, "nothing protected")
T.leaveCombat()
T.eq(rIcon.mouseMotion, true, "combat over, auras still secret: still waiting")
T.world.aurasSecret = false
T.fire("ADDON_RESTRICTION_STATE_CHANGED", 4, 0)
T.eq(rIcon.mouseMotion, false, "once open: raid icons take no pointer")
T.eq(rIcon.mouseClicks, false, "and clicks still pass through")
T.eq(rIcon.acHideTooltipInCombat, true, "raid: still no tooltip in combat")
db.party.auras.tooltips, db.raid.auras.tooltips = true, true
ns.Apply()
T.check(pIcon.mouseMotion == true and rIcon.mouseMotion == true, "back to the defaults")
-- A profile with other choices, while the party frames are the game's
-- (their containers off): switched back, the icons have the profile's look.
F.DB.CreateProfile("NoTips")
F.DB.char.override = "NoTips"
F.SetProfileChanged()
db = host:GetDB()
db.party.auras.tooltips = false
ns.SetWhich("party", "game")
F.SetProfileChanged()
T.check(not pdb.container:IsEnabled(), "the game's party frames: Fathom's containers off")
T.eq(pIcon.mouseMotion, false, "an off container's icons follow the profile too")
ns.SetWhich("party", "fathom")
T.check(pdb.container:IsEnabled() and pIcon.mouseMotion == false, "shown again with the profile's look")
F.DB.char.override = nil
F.SetProfileChanged()
db = host:GetDB()
ns.SetWhich("party", "fathom")
T.eq(pIcon.mouseMotion, true, "the first profile's look back")

-- Rendered: each tab opens.
SlashCmdList.FATHOM("")
local Options = T.world.addons.Fathom_Options.ns.Options
Options.Show("Group")
local shown = Options.pages.Group
for i, words in ipairs(shown.controls.tabs.labels) do
    Options.subButtons[i]:Click()
    T.eq(shown.controls.tabs.selected, i, words .. " opens")
end

T.eq(auraCalls, 0, "still no aura API called")
T.eq(T.world.auraButtonRefusals or 0, 0, "and no button touched while closed")

---------------------------------------------------------------------------
-- Only what is on is made
---------------------------------------------------------------------------

db.raid.auras.buffs = false
db.party.auras.dispel = false
T.saveVariables("FathomDB", "FathomCharDB")
F, ns = boot({ sv = T.world.sv })
host, db = ns.host, ns.host:GetDB()
T.eq(#T.world.auraContainers, 10, "solo at login: the party's only")
-- A raid joined in combat: made once combat ends.
T.enterCombat()
makeRaid(5)
T.eq(#T.world.auraContainers, 10, "a raid joined in combat: nothing made in it")
T.leaveCombat()
T.eq(#T.world.auraContainers, 50, "made when it ends; raid buffs off: only the debuffs containers")
for _, b in ipairs(ns.kindButtons.raid) do if b.unit == "raid1" then r1 = b end end
T.eq(handles(r1).buffs, nil, "no buffs container on a raid button")
pd = handles(ns.kindButtons.party[1]).debuffs.container
T.check(pd.groups.dispel == nil, "a row off at login: its buttons never made")
T.check(pd.groups.debuffs ~= nil, "the rows on are")
-- Switched on in combat: made after it.
T.enterCombat()
db.party.auras.dispel = true
db.raid.auras.buffs = true
ns.Apply()
T.check(pd.groups.dispel == nil, "no buttons made in combat")
T.eq(#T.world.auraContainers, 50, "no container made in combat")
T.leaveCombat()
T.runStateDrivers() -- the raid headers set up again after combat show again
T.check(pd.groups.dispel ~= nil and #pd.groups.dispel.buttons == 10, "made after combat")
T.eq(#T.world.auraContainers, 90, "the raid buttons' buffs containers too")
T.eq(handles(r1).buffs.container:GetUnit(), "raid1", "on the button's unit")
makeRaid(0)

-- Only the container's public methods: the game's has no HasAuraSlot
-- (AuraRow.lua:528 called it and errored at login, 2026-11-28).
do
    T.strictFrames = true
    local holder = CreateFrame("Button", nil, UIParent, "SecureUnitButtonTemplate")
    local h = AuraRow.New(holder, { unit = "party1", groups = {} })
    local ok, err = pcall(h.AddDispelSlot, h, "highlight", "HARMFUL|RAID", holder)
    T.check(ok, "a dispel slot is added with public methods only: " .. tostring(err))
    T.check(h.container.slots.highlight ~= nil, "and the container has it")
    -- A slot the container already has (made outside the handle) is taken
    -- as added, not made again.
    local h2 = AuraRow.New(holder, { unit = "party1", groups = {} })
    h2.container:AddAuraSlot("highlight", "HARMFUL|RAID", {})
    T.check(pcall(h2.AddDispelSlot, h2, "highlight", "HARMFUL|RAID", holder), "a slot the container has already: no error")
    T.check(h2.slots.highlight.added, "and counted as added")
    T.strictFrames = false
end

-- The game refusing to take the mouse off the highlight: it never covers
-- the frame (it would block clicks and click-casting on it) and stays off.
T.world.auraSlotRefuses = { EnableMouse = true }
do
    local holder = CreateFrame("Button", nil, UIParent, "SecureUnitButtonTemplate")
    local h = AuraRow.New(holder, { unit = "party1", groups = {} })
    h:AddDispelSlot("highlight", "HARMFUL|RAID", holder)
    local s = h.container.slots.highlight
    T.check(s.button.points[1] and s.button.points[1][2] == holder, "EnableMouse refused: clicks and motion off instead, then it covers")
    T.eq(s.button.mouseClicks, false, "clicks off")
    T.eq(s.button.mouseMotion, false, "motion off")
    T.check(s.enabled, "and it works")
    T.world.auraSlotRefuses = { EnableMouse = true, SetMouseClickEnabled = true }
    local h2 = AuraRow.New(holder, { unit = "party1", groups = {} })
    h2:AddDispelSlot("highlight", "HARMFUL|RAID", holder)
    local s2 = h2.container.slots.highlight
    T.eq(#s2.button.points, 0, "all refused: it covers nothing")
    T.eq(s2.enabled, false, "and is switched off")
    T.check(not h2.container:IsEnabled(), "a container with only that slot is off")
    h2:SetSlot("highlight", true, "HARMFUL|RAID_PLAYER_DISPELLABLE")
    T.eq(s2.enabled, false, "and stays off whatever the settings say")
    T.check(AuraRow.Problems()["a dispel highlight without the mouse"] ~= nil, "the refusal is reported")
    T.world.auraSlotRefuses = nil
end

-- A login in combat (a /reload mid-fight): the containers wait for it to end.
T.saveVariables("FathomDB", "FathomCharDB")
do
    local sv = T.world.sv
    T.reset()
    T.world.sv = sv
    T.world.combat = true
    _G.Settings = {
        RegisterCanvasLayoutCategory = function(frame, name) return { frame = frame, name = name } end,
        RegisterAddOnCategory = function() end,
    }
    _G.GameTooltip = T.newObject("GameTooltip", "GameTooltip")
    T.world.units.player = { name = "Tester", class = "PRIEST", isPlayer = true, health = 800, maxHealth = 1000, level = 60 }
    T.addon("Fathom_Group")
    T.loadAddon("Fathom", { modulesOn = true })
    T.login()
    T.eq(#T.world.auraContainers, 0, "nothing made in combat")
    T.leaveCombat()
    T.check(#T.world.auraContainers > 0, "made once combat ends")
end

-- A client without the container: the feature stays off and says why.
F, ns = boot({ noTemplate = true })
T.check(not F.AuraRow.Available(), "no template: not available")
T.eq(#T.world.auraContainers, 0, "nothing made")
local said = 0
for _, e in ipairs(F.settingsPages.Group.options) do
    if e.type == "text" and e.text:find("Not available", 1, true) and e.text:find("Both or The game's", 1, true) then said = said + 1 end
    T.check(not (type(e.key) == "string" and e.key:find("%.auras%.")), "no aura setting offered")
end
T.eq(said, 2, "each tab says why, and how to keep the game's")
T.world.units.party1 = { name = "Tankard", class = "WARRIOR", isPlayer = true, health = 900, maxHealth = 1000, level = 60 }
T.world.groupSize = 2
T.fire("GROUP_ROSTER_UPDATE")
T.runStateDrivers()
T.check(ns.kindButtons.party[1].unit ~= nil, "the frames work without it")

T.done("group_auras")
