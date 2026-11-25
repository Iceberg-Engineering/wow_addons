-- Party frames on the secure group header (roadmap 3.1).
local T = dofile("tests/lib/wow.lua")
-- Every game frame this suite hides is checked against what its code calls
-- on its parent (tests/lib/parents.lua), before each reset and at the end.
T.auditHeld = true
_G.Settings = {
    RegisterCanvasLayoutCategory = function(frame, name) return { frame = frame, name = name } end,
    RegisterAddOnCategory = function() end,
}
_G.GameTooltip = T.newObject("GameTooltip", "GameTooltip")
-- The game's party frame (with a member frame) and raid frames.
_G.PartyFrame = T.newObject("Frame", "PartyFrame", UIParent)
_G.PartyFrame:RegisterEvent("GROUP_ROSTER_UPDATE")
_G.PartyMemberFrame1 = T.newObject("Frame", "PartyMemberFrame1", _G.PartyFrame)
_G.PartyMemberFrame1:RegisterEvent("UNIT_HEALTH")
_G.CompactRaidFrameManager = T.newObject("Frame", "CompactRaidFrameManager", UIParent)
_G.CompactRaidFrameManager:RegisterEvent("GROUP_ROSTER_UPDATE")
_G.CompactRaidFrameContainer = T.newObject("Frame", "CompactRaidFrameContainer", UIParent)
-- The raid-style party frames are made later, when the game wants them.
_G.CompactPartyFrame_Generate = function()
    _G.CompactPartyFrame = T.newObject("Frame", "CompactPartyFrame", UIParent)
    _G.CompactPartyFrame:RegisterEvent("GROUP_ROSTER_UPDATE")
end

T.world.units.player = { name = "Tester", class = "PRIEST", isPlayer = true, health = 800, maxHealth = 1000,
    power = 500, maxPower = 1000, powerType = 0, level = 60, role = "HEALER" }
T.world.player.role = "HEALER"
T.addon("Fathom_Options")
T.addon("Fathom_Group")
local F = T.loadAddon("Fathom", { modulesOn = true })
T.login()
T.eq(F.Modules.state.Group.status, "loaded", "Group module loads")
T.check(F.Modules.byKey.Group.optIn ~= nil, "opt-in: replacing the party frames is the player's choice")
local ns = T.world.addons.Fathom_Group.ns
local host = ns.host
local db = host:GetDB()
local header = ns.header

---------------------------------------------------------------------------
-- The header and its buttons
---------------------------------------------------------------------------

T.eq(header.template, "SecureGroupHeaderTemplate", "a secure group header")
T.eq(header:GetAttribute("template"), "SecureUnitButtonTemplate", "its buttons are secure unit buttons")
T.eq(header:GetAttribute("showParty"), true, "shows the party")
T.eq(header:GetAttribute("showRaid"), false, "never a raid (raid frames are 3.2)")
T.eq(header:GetAttribute("showPlayer"), true, "you too, by default")
T.eq(header:GetAttribute("showSolo"), false, "not alone, by default")
T.eq(header:GetAttribute("groupBy"), "ASSIGNEDROLE", "sorted by role")
T.eq(header:GetAttribute("point"), "TOP", "grows down")
T.eq(header:GetAttribute("yOffset"), -4, "with the spacing between")
-- All five buttons made before any combat.
T.eq(#ns.kindButtons.party, 5, "five party buttons made up front")
local b1 = ns.kindButtons.party[1]
local f1 = b1.frame
T.eq(f1.template, "SecureUnitButtonTemplate", "button template")
T.eq(f1:GetName(), "FathomGroup_PartyUnitButton1", "named after the header")
T.eq(f1:GetAttribute("*type1"), "target", "left click targets")
T.eq(f1:GetAttribute("*type2"), "togglemenu", "right click opens the unit menu")
T.check(ClickCastFrames[f1], "registered for click-casting")
T.eq(f1.clicks and f1.clicks[1], "AnyUp", "clicks registered")
T.eq(f1.width, 120, "width from settings")
T.eq(f1.height, 44, "height from settings")
T.eq(header:GetAttribute("startingIndex"), 1, "starting index back to normal after making them")
T.check(not header:IsShown(), "the header hides again after making them (the state driver shows it)")
T.eq(header:GetAttribute("unitsPerColumn"), 5, "one column of five")
T.eq(header:GetAttribute("maxColumns"), 1, "one column")

-- Visibility: a party that isn't a raid.
T.eq(header.stateDrivers.visibility, "[group:party,nogroup:raid] show; hide", "party only")
T.runStateDrivers()
T.check(not header:IsShown(), "hidden alone")
T.world.units.party1 = { name = "Tankard", class = "WARRIOR", isPlayer = true, health = 900, maxHealth = 1000,
    power = 20, maxPower = 100, powerType = 1, level = 60, role = "TANK" }
T.world.units.party2 = { name = "Stabby", class = "ROGUE", isPlayer = true, health = 400, maxHealth = 800,
    power = 50, maxPower = 100, powerType = 3, level = 60, role = "DAMAGER", marker = 8 }
T.world.groupSize = 3
T.fire("GROUP_ROSTER_UPDATE")
T.runStateDrivers()
T.check(header:IsShown(), "shown in a party")
local function units()
    local out = {}
    for i = 1, 5 do
        local b = header:GetAttribute("child" .. i)
        if b and b:IsShown() then out[#out + 1] = b:GetAttribute("unit") end
    end
    return table.concat(out, ",")
end
T.eq(units(), "party1,player,party2", "tank, healer (you), damage")
local function buttonFor(unit)
    for _, b in ipairs(ns.kindButtons.party) do if b.unit == unit then return b end end
end
local tank, rogue, me = buttonFor("party1"), buttonFor("party2"), buttonFor("player")
T.eq(tank.name.text, "Tankard", "name")
T.eq(tank.health.value, 900, "health")
T.eq(tank.health.max, 1000, "max health")
T.eq(tank.power.value, 20, "power")
local cr = tank.health.barColor
T.check(cr ~= nil, "class coloured")
T.eq(tank.role.atlas, "roleicon-tiny-tank", "tank role icon")
T.check(tank.role:IsShown(), "role shown")
T.check(not tank.marker:IsShown(), "no marker")
T.check(rogue.marker:IsShown(), "skull shown")
T.check(me.role.atlas == "roleicon-tiny-healer", "your healer icon")
-- Unit events per unit only.
T.check(type(tank.events.events.UNIT_HEALTH) == "table" and tank.events.events.UNIT_HEALTH[1] == "party1",
    "unit events registered for its unit")
T.world.units.party1.health = 300
T.fire("UNIT_HEALTH", "party1")
T.nextFrame()
T.eq(tank.health.value, 300, "health event updates the bar")
T.eq(rogue.health.value, 400, "and no other")
-- A raid: the party frames hide (the game's raid frames show).
T.world.raid, T.world.groupSize = true, 10
T.runStateDrivers()
T.check(not header:IsShown(), "hidden in a raid")
T.world.raid, T.world.groupSize = nil, 3
T.runStateDrivers()
T.check(header:IsShown(), "back in a party")
-- Sorting by party order instead.
db.party.sortByRole = false
ns.Apply()
T.runStateDrivers()
T.eq(units(), "player,party1,party2", "party order")
db.party.showPlayer = false
ns.Apply()
T.runStateDrivers()
T.eq(units(), "party1,party2", "without you")
db.party.sortByRole, db.party.showPlayer = true, true
ns.Apply()
T.runStateDrivers()
-- Someone leaves: the header hides the spare button and clears its unit.
T.world.units.party2 = nil
T.world.groupSize = 2
T.fire("GROUP_ROSTER_UPDATE")
T.eq(units(), "party1,player", "two left")
T.eq(rogue.unit, nil, "the spare button forgets its unit")
T.check(not rogue.events.events.UNIT_HEALTH, "and stops listening")

-- Show while solo, for setting up.
T.world.groupSize = 0
db.party.showSolo = true
ns.Apply()
T.eq(header.stateDrivers.visibility, "[group:party,nogroup:raid] show; [nogroup] show; hide", "solo too")
T.runStateDrivers()
T.check(header:IsShown(), "shown alone")
T.eq(units(), "player", "just you")
-- The game's header lists you alone only with showPlayer, so showing
-- your frame alone shows you even with "show yourself too" off.
db.party.showPlayer = false
ns.Apply()
T.runStateDrivers()
T.eq(header:GetAttribute("showPlayer"), true, "alone needs you listed: showPlayer on while solo is on")
T.eq(units(), "player", "you alone with show yourself off")
db.party.showSolo = false
ns.Apply()
T.eq(header:GetAttribute("showPlayer"), false, "show yourself off again once solo is off")
db.party.showPlayer = true
ns.Apply()
T.runStateDrivers()
T.check(not header:IsShown(), "hidden alone again")
-- The mock follows the game: alone without showPlayer lists nobody.
header:SetAttribute("showSolo", true)
header:SetAttribute("showPlayer", false)
T.eq(#T.headerUnits(header), 0, "alone without showPlayer the game's header lists nobody")
ns.Apply()

-- Growth to the right.
db.party.growth = "right"
ns.Apply()
T.eq(header:GetAttribute("point"), "LEFT", "first button on the left")
T.eq(header:GetAttribute("xOffset"), 4, "the next to the right")
T.eq(ns.anchor.width, 5 * 120 + 4 * 4, "the mover is five buttons wide")
T.eq(header.points[1][1], "LEFT", "header pinned to the mover's left")
db.party.growth = "left"
ns.Apply()
T.eq(header:GetAttribute("point"), "RIGHT", "growing left: first button on the right")
T.eq(header:GetAttribute("xOffset"), -4, "the next to the left")
T.eq(header:GetAttribute("yOffset"), 0, "on one line")
T.eq(header.points[1][1], "RIGHT", "header pinned to the mover's right")
db.party.growth = "up"
ns.Apply()
T.eq(header:GetAttribute("point"), "BOTTOM", "growing up: first button at the bottom")
T.eq(header:GetAttribute("yOffset"), 4, "the next above")
T.eq(header:GetAttribute("xOffset"), 0, "in one column")
T.eq(header.points[1][1], "BOTTOM", "header pinned to the mover's bottom")
db.party.growth = "down"
ns.Apply()
T.eq(ns.anchor.height, 5 * 44 + 4 * 4, "five buttons tall")

-- Changing growth in a party (the header shown): the game's header sets
-- each shown button's point without clearing the old ones, so Fathom
-- clears them first. Each button keeps only the anchor for the growth
-- now, or the first one would stretch (TOP and LEFT, TOP and BOTTOM).
T.world.groupSize = 3
T.fire("GROUP_ROSTER_UPDATE")
T.runStateDrivers()
T.check(header:IsShown(), "shown in a party")
local REL = { TOP = "BOTTOM", BOTTOM = "TOP", LEFT = "RIGHT", RIGHT = "LEFT" }
for _, growth in ipairs({ "down", "right", "up", "left" }) do
    db.party.growth = growth
    ns.Apply()
    T.runStateDrivers()
    local point = header:GetAttribute("point")
    local shown = 0
    for i = 1, 5 do
        local b = header:GetAttribute("child" .. i)
        if b:IsShown() then
            shown = shown + 1
            T.eq(b:GetNumPoints(), 1, growth .. ": button " .. i .. " has one anchor")
            local p, rel, relPoint = b:GetPoint(1)
            T.eq(p, point, growth .. ": button " .. i .. " anchored at " .. point)
            if i == 1 then
                T.eq(rel, header, growth .. ": first button on the header")
                T.eq(relPoint, point, growth .. ": at the header's " .. point)
            else
                T.eq(rel, header:GetAttribute("child" .. (i - 1)), growth .. ": button " .. i .. " on the one before")
                T.eq(relPoint, REL[point], growth .. ": on its " .. REL[point])
            end
        else
            T.eq(b:GetNumPoints(), 0, growth .. ": hidden button " .. i .. " has no anchor")
        end
    end
    T.eq(shown, 3, growth .. ": you and two others shown")
end
db.party.growth = "down"
ns.Apply()
T.runStateDrivers()
T.world.groupSize = 0
T.fire("GROUP_ROSTER_UPDATE")
T.runStateDrivers()

---------------------------------------------------------------------------
-- States and secret values
---------------------------------------------------------------------------

T.world.groupSize = 3
T.world.units.party2 = { name = "Stabby", class = "ROGUE", isPlayer = true, health = 400, maxHealth = 800,
    power = 50, maxPower = 100, powerType = 3, level = 60, role = "DAMAGER", marker = 8 }
T.fire("GROUP_ROSTER_UPDATE")
T.runStateDrivers()
rogue = buttonFor("party2")
T.eq(rogue.marker.texCoord and table.concat(rogue.marker.texCoord, ","), "0.75,1,0.25,0.5", "skull cut from the marker sheet")
-- Offline, ghost, dead.
T.world.units.party2.offline = true
T.fire("UNIT_CONNECTION", "party2")
T.nextFrame()
T.eq(rogue.status.text, "Offline", "offline")
local dr = host:Color("dim")
T.eq(rogue.health.barColor[1], dr, "dimmed")
T.world.units.party2.offline = nil
T.world.units.party2.ghost = true
T.fire("UNIT_FLAGS", "party2")
T.nextFrame()
T.eq(rogue.status.text, "Ghost", "ghost")
T.world.units.party2.ghost = nil
T.world.units.party2.dead = true
T.fire("UNIT_HEALTH", "party2")
T.nextFrame()
T.eq(rogue.status.text, "Dead", "dead")
T.world.units.party2.dead = nil
T.fire("UNIT_HEALTH", "party2")
T.nextFrame()
T.eq(rogue.status.text, "", "alive again")
T.check(rogue.health.barColor[1] ~= dr or rogue.health.barColor[2] ~= host:Color("dim"), "class colour back")
-- Group events: markers, roles and names change.
T.world.units.party2.marker = 1
T.fire("RAID_TARGET_UPDATE")
T.eq(table.concat(rogue.marker.texCoord, ","), "0,0.25,0,0.25", "a new marker after RAID_TARGET_UPDATE (star)")
T.world.units.party2.marker = nil
T.fire("RAID_TARGET_UPDATE")
T.check(not rogue.marker:IsShown(), "marker gone after RAID_TARGET_UPDATE")
T.world.units.party2.role = "HEALER"
T.fire("PLAYER_ROLES_ASSIGNED")
T.eq(rogue.role.atlas, "roleicon-tiny-healer", "new role after PLAYER_ROLES_ASSIGNED")
T.world.units.party2.role = "DAMAGER"
T.fire("PLAYER_ROLES_ASSIGNED")
T.world.units.party2.name = "Shanky"
-- (The button's own handler: the header also redraws on name changes.)
rogue.events.scripts.OnEvent(rogue.events, "UNIT_NAME_UPDATE", "party2")
T.nextFrame()
T.eq(rogue.name.text, "Shanky", "new name after UNIT_NAME_UPDATE")
-- A power type change recolours the power bar.
local energy = rogue.power.barColor[1]
T.world.units.party2.powerType = 1
T.fire("UNIT_DISPLAYPOWER", "party2")
T.nextFrame()
T.check(rogue.power.barColor[1] ~= energy, "UNIT_DISPLAYPOWER recolours the power bar")
T.eq(rogue.power.barColor[1], 0.85, "in the rage colour")
T.world.units.party2.powerType = 3
T.fire("UNIT_DISPLAYPOWER", "party2")
T.nextFrame()
-- A secret power type: no lookup, the theme's mana colour.
local realPowerType = _G.UnitPowerType
_G.UnitPowerType = function() return T.Secret.new(1), "RAGE" end
T.fire("UNIT_DISPLAYPOWER", "party2")
T.nextFrame()
local mr, mg = host:Color("mana")
T.check(rogue.power.barColor[1] == mr and rogue.power.barColor[2] == mg, "secret power type: the mana colour")
_G.UnitPowerType = realPowerType
T.fire("UNIT_DISPLAYPOWER", "party2")
T.nextFrame()

-- In combat: health secret, identity secret. Everything still draws.
T.enterCombat()
T.world.identitySecret = true
T.world.powerSecret = true
T.world.units.party1.health = 250
T.fire("UNIT_HEALTH", "party1")
T.nextFrame()
T.check(tank.health.secretAspects.BarValue, "health bar fed the secret value")
T.eq(tank.health.value, 250, "secret health shown")
T.fire("GROUP_ROSTER_UPDATE")
T.nextFrame() -- secret GUIDs: the roster check at the next frame redraws
T.check(tank.name.secretAspects.Text, "secret name still shown")
local hr, hg, hb = host:Color("health")
T.check(tank.health.barColor[1] == hr and tank.health.barColor[2] == hg and tank.health.barColor[3] == hb,
    "secret class falls back to the theme's health colour")
T.check(not tank.role:IsShown(), "secret role: no icon")
T.check(not rogue.marker:IsShown(), "secret marker: no icon")
T.check(tank.power.secretAspects.BarValue, "secret power fed to the bar")
T.world.units.party2.offline = true
T.fire("UNIT_CONNECTION", "party2")
T.nextFrame()
T.eq(rogue.status.text, "Offline", "offline still shown")
T.world.units.party2.offline = nil
T.world.identitySecret, T.world.powerSecret = false, false

---------------------------------------------------------------------------
-- Combat safety
---------------------------------------------------------------------------

T.world.secureCalls = {}
-- A roster change in combat: the header (secure) moves units; Fathom only
-- draws.
T.world.units.party3 = { name = "Newbie", class = "MAGE", isPlayer = true, health = 10, maxHealth = 10, level = 60, role = "DAMAGER" }
T.world.groupSize = 4
T.fire("GROUP_ROSTER_UPDATE")
T.eq(buttonFor("party3").name.text, "Newbie", "someone joining mid-fight gets a working frame")
-- Settings changed in combat wait.
db.party.width = 150
db.party.showSolo = true
ns.Apply()
T.fire("RAID_TARGET_UPDATE")
T.fire("PLAYER_ROLES_ASSIGNED")
-- A button the header makes in combat is set up without protected calls.
local late
T.secure(function() late = CreateFrame("Button", "FathomGroupLate", header, "SecureUnitButtonTemplate") end)
header:CallMethod("InitButton", "FathomGroupLate")
T.eq(#T.world.secureCalls, 0, "no protected calls in combat: " .. table.concat(T.world.secureCalls, ", "))
-- (The mock catches addon code the header runs: an OnShow handler that
-- made a protected call would be recorded.)
do
    local probe = header:GetAttribute("child5")
    local old, was = probe.scripts.OnShow, probe:IsShown()
    probe.scripts.OnShow = function(self) self:SetAttribute("probe", true) end
    T.secure(function() probe:Hide(); probe:Show() end)
    T.eq(#T.world.secureCalls, 1, "a protected call from an OnShow the header ran is recorded")
    probe.scripts.OnShow = old
    T.secure(function() probe:SetShown(was) end)
    T.world.secureCalls = {}
end
T.eq(f1.width, 120, "no resize in combat")
T.check(late.clicks == nil, "clicks wait for combat to end")
T.check(not (ClickCastFrames and ClickCastFrames[late]), "ClickCastFrames waits too (Clique's header takes it in combat: clickcast.lua)")
T.leaveCombat()
T.eq(f1.width, 150, "resized after combat")
T.eq(late.clicks and late.clicks[1], "AnyUp", "clicks registered after combat")
T.check(ClickCastFrames[late], "and ClickCastFrames knows it")
T.eq(header.stateDrivers.visibility, "[group:party,nogroup:raid] show; [nogroup] show; hide", "visibility changed after combat")
db.party.width, db.party.showSolo = 120, false
ns.Apply()

---------------------------------------------------------------------------
-- Hiding the game's frames
---------------------------------------------------------------------------

T.check(_G.PartyFrame.parent ~= UIParent and not _G.PartyFrame:IsShown(), "the game's party frame hidden by default")
T.check(not _G.PartyFrame:IsEventRegistered("GROUP_ROSTER_UPDATE"), "and stops listening")
T.check(not _G.PartyMemberFrame1:IsEventRegistered("UNIT_HEALTH"), "its member frames too")
T.check(_G.CompactRaidFrameManager.parent == UIParent, "the game's raid tools stay by default")
T.check(_G.CompactRaidFrameManager:IsEventRegistered("GROUP_ROSTER_UPDATE"), "and keep listening")
-- The raid-style party frames, made later, hide too.
_G.CompactPartyFrame_Generate()
T.check(_G.CompactPartyFrame.parent ~= UIParent and not _G.CompactPartyFrame:IsEventRegistered("GROUP_ROSTER_UPDATE"),
    "raid-style party frames made later are hidden too")
-- The game moving a hidden frame back (Edit Mode) puts it back under the
-- hidden frame, after combat.
local hiddenParent = _G.PartyFrame.parent
T.enterCombat()
_G.PartyFrame:SetParent(UIParent)
T.check(_G.PartyFrame.parent == UIParent, "not touched in combat")
T.leaveCombat()
T.check(_G.PartyFrame.parent == hiddenParent, "hidden again after combat")

---------------------------------------------------------------------------
-- Which shows: Fathom's, the game's, both or neither
---------------------------------------------------------------------------

T.eq(ns.Which("party"), "fathom", "Fathom's party frames by default")
T.eq(ns.Which("raid"), "fathom", "Fathom's raid frames by default (raid.lua tests them)")
local asked
local realApply = ns.Hide.Apply
ns.Hide.Apply = function(keys) asked = keys end
ns.SetWhich("party", "both")
T.check(db.party.enabled and not asked.party, "both: Fathom's on, the game's kept")
ns.SetWhich("party", "game")
T.check(not db.party.enabled and not asked.party, "the game's: Fathom's off")
T.check(header.stateDrivers.visibility == nil and not header:IsShown(), "Fathom's header off")
ns.SetWhich("party", "none")
T.check(not db.party.enabled and asked.party, "neither: the game's hidden without Fathom's")
ns.SetWhich("party", "fathom")
T.check(db.party.enabled and asked.party, "Fathom's: on, the game's hidden")
T.eq(header.stateDrivers.visibility, "[group:party,nogroup:raid] show; hide", "header back on")
ns.Hide.Apply = realApply
-- Asking the game's party frames back says a reload is needed.
local printed
local realPrint = host.Print
host.Print = function(_, msg) printed = msg end
ns.SetWhich("party", "both")
T.eq(printed, "The game's party frames come back after a /reload.", "reload note")
printed = nil
-- Raid frames and raid tools: tests/fathom/raid.lua covers them.
host.Print = realPrint
ns.SetWhich("party", "fathom")

---------------------------------------------------------------------------
-- Settings page
---------------------------------------------------------------------------

local page = F.settingsPages.Group
T.check(page ~= nil, "settings page registered")
local tabs, partyWhich, raidWhich = {}, nil, nil
for _, e in ipairs(page.options) do
    if e.type == "tab" then tabs[#tabs + 1] = e.text end
    if e.label == "Party frames shown" then partyWhich = e end
    if e.label == "Raid frames shown" then raidWhich = e end
end
T.eq(table.concat(tabs, ","), "Party,Party size,Raid,Raid layout,Raid size,Party buffs and debuffs,Raid buffs and debuffs,Healing,Range and status,Click-casting", "tabs")
T.eq(#partyWhich.choices, 4, "party frames: four choices")
T.eq(#raidWhich.choices, 4, "raid frames: four choices too, now Fathom has its own")
partyWhich.set("both")
T.eq(partyWhich.get(), "both", "party choice round-trips")
partyWhich.set("fathom")
-- Rendered in the settings window: every section opens from the side list
-- (tests/fathom/page_budget.lua checks that each fits).
SlashCmdList.FATHOM("")
local Options = T.world.addons.Fathom_Options.ns.Options
Options.Show("Group")
local shown = Options.pages.Group
T.check(shown and shown.controls.tabs ~= nil, "page shown with tabs")
for n, words in ipairs(shown.controls.tabs.labels) do
    Options.subButtons[n]:Click()
    T.eq(shown.controls.tabs.selected, n, words .. " opens")
end
-- A setting from the page reaches the frames.
for i, e in ipairs(shown.entries) do
    if e.key == "party.height" then T.check(shown.controls[i] ~= nil, "height slider drawn") end
end
db.party.height = 50
page.onChange(host, "party.height", 50)
T.eq(f1.height, 50, "a change from the page applies")
db.party.height = 44
ns.Apply()

---------------------------------------------------------------------------
-- Edit Mode and presets
---------------------------------------------------------------------------

local E = F.EditMode
local point, x, y = E.Position("Group.party")
T.eq(table.concat({ point, x, y }, ","), "TOPLEFT,20,-200", "default (Damage) place: top left")
T.check(E.ApplyPreset("Healer"), "the wizard's Healer layout applies")
point, x, y = E.Position("Group.party")
T.eq(table.concat({ point, x, y }, ","), "BOTTOM,0,207", "healer: lower centre")
T.eq(ns.anchor.points[1][1], "BOTTOM", "the frames moved")
E.ApplyPreset("Tank")
point, x = E.Position("Group.party")
T.eq(point .. "," .. x, "CENTER,-416", "tank: left of centre")
E.ApplyPreset("DPS")
point = E.Position("Group.party")
T.eq(point, "TOPLEFT", "damage: back to the default")
-- A preset picked in combat: the frames move after.
T.enterCombat()
T.world.secureCalls = {}
E.ApplyPreset("Healer")
T.eq(#T.world.secureCalls, 0, "no protected calls placing in combat")
T.eq(ns.anchor.points[1][1], "TOPLEFT", "not moved in combat")
T.leaveCombat()
T.eq(ns.anchor.points[1][1], "BOTTOM", "moved after combat")
E.ApplyPreset("DPS")

---------------------------------------------------------------------------
-- Profiles
---------------------------------------------------------------------------

db.party.width = 200
ns.Apply()
F.DB.CreateProfile("Raider")
F.DB.char.override = "Raider"
F.SetProfileChanged()
T.eq(f1.width, 120, "new profile's defaults applied")
T.done("group")
