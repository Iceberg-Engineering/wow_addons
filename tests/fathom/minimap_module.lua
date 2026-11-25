-- The minimap module (roadmap 4.1): Fathom's map frame, shape and size,
-- the four-way choice for every piece of the game's minimap, clock,
-- coordinates, indicators and the addon button drawer.
local T = dofile("tests/lib/wow.lua")
-- Every game frame this suite hides is checked against what its code calls
-- on its parent (tests/lib/parents.lua), before each reset and at the end.
T.auditHeld = true
local Secret = T.Secret
T.strictFrames = true
local W = T.world
T.installTooltip()
T.recordMenus()

-- The game's minimap, as a modern client builds it: the Minimap inside a
-- container in the cluster, with the cluster's decorations around it.
local new = T.newObject
_G.MinimapCluster = new("Frame", "MinimapCluster", UIParent)
MinimapCluster:EnableMouse(true) -- the game's cluster takes the mouse
local cluster = MinimapCluster
local container = new("Frame", nil, cluster)
local Minimap = T.installMinimap()
Minimap.parent = container
container.children[#container.children + 1] = Minimap
Minimap:SetPoint("CENTER", container, "CENTER", 0, -10)
cluster.ZoneTextButton = new("Button", "MinimapZoneTextButton", cluster)
-- The game's own coordinates, under the map in its container (forever and
-- live Blizzard_Minimap/Mainline/Minimap.xml, PlayerCoords, a frame with a
-- CoordText font string, anchored BOTTOM to the Minimap at 0, -18).
container.PlayerCoords = new("Frame", nil, container)
container.PlayerCoords:SetPoint("BOTTOM", Minimap, "BOTTOM", 0, -18)
container.PlayerCoords.CoordText = new("FontString", nil, container.PlayerCoords)
cluster.MinimapContainer = container
local gameCoords = container.PlayerCoords
cluster.BorderTop = new("Frame", nil, cluster)
cluster.Tracking = new("Frame", nil, cluster)
cluster.IndicatorFrame = new("Frame", nil, cluster)
cluster.IndicatorFrame.MailFrame = new("Frame", nil, cluster.IndicatorFrame)
-- The indicator frame is a HorizontalLayoutFrame, and the mail icon's own
-- handler lays it out through its parent (MiniMapMailFrameMixin:OnEvent,
-- forever and live Blizzard_Minimap/Mainline/Minimap.lua: Show or Hide,
-- then self:GetParent():Layout()). The icon takes the mouse (its XML).
local indicatorLayouts = 0
cluster.IndicatorFrame.Layout = function() indicatorLayouts = indicatorLayouts + 1 end
local gameMail = cluster.IndicatorFrame.MailFrame
gameMail:EnableMouse(true)
gameMail:RegisterEvent("UPDATE_PENDING_MAIL")
T.gameScript(gameMail, "OnEvent", function(self, event)
    if event ~= "UPDATE_PENDING_MAIL" then return end
    if HasNewMail() then self:Show() else self:Hide() end
    self:GetParent():Layout()
end)
cluster.InstanceDifficulty = new("Frame", nil, cluster)
Minimap.ZoomIn = new("Button", nil, Minimap)
Minimap.ZoomOut = new("Button", nil, Minimap)
local compass = new("Texture", "MinimapCompassTexture", Minimap)
new("Button", "GameTimeFrame", cluster)
new("Button", "ExpansionLandingPageMinimapButton", Minimap)
local compartment = new("Button", "AddonCompartmentFrame", cluster)
compartment:SetPoint("TOPRIGHT", cluster.BorderTop, "TOPRIGHT", -2, 0)

-- Other addons' buttons on the minimap (LibDBIcon), and one that isn't.
local function libButton(name, x)
    local b = new("Button", "LibDBIcon10_" .. name, Minimap)
    b:SetSize(31, 31)
    b:SetFrameStrata("MEDIUM")
    b:SetFrameLevel(8)
    b:SetPoint("CENTER", Minimap, "CENTER", x, 70)
    return b
end
local foo, bar = libButton("Foo", -50), libButton("Bar", 50)
local other = new("Button", "SomeOtherAddonButton", Minimap)

-- The world: a clock, a map position, mail, tracking and the calendar.
local clock = os.time({ year = 2026, month = 11, day = 24, hour = 14, min = 5, sec = 30 })
_G.date = function(fmt) return os.date(fmt, clock) end
_G.GetGameTime = function() return 21, 7 end
W.mapID, W.mapPos = 1429, { 0.4567, 0.1234 }
local zoneText, pvp = "Elwynn Forest", "friendly"
_G.GetMinimapZoneText = function() return zoneText end
_G.C_PvP = { GetZonePVPInfo = function() return pvp end }
local instance = { "Elwynn Forest", "none", 0, "", 0 }
_G.GetInstanceInfo = function() return unpack(instance) end
local mail = false
_G.HasNewMail = function() return mail end
_G.GetLatestThreeSenders = function() return "Bob", "Alice" end
local tracking = { { name = "Find Herbs", texture = "herbs", active = true }, { name = "Find Minerals", texture = "ore", active = false } }
local trackingSets = {}
_G.C_Minimap = {
    GetNumTrackingTypes = function() return #tracking end,
    GetTrackingInfo = function(i) return tracking[i] end,
    SetTracking = function(i, on) tracking[i].active = on; trackingSets[#trackingSets + 1] = i end,
}
local invites = 0
_G.C_Calendar = { GetNumPendingInvites = function() return invites end }
local calendarOpened, clockOpened = 0, 0
_G.ToggleCalendar = function() calendarOpened = calendarOpened + 1 end
_G.TimeManager_Toggle = function() clockOpened = clockOpened + 1 end
-- Another addon's answer before Fathom's.
_G.GetMinimapShape = function() return "CORNER-TOPRIGHT" end

-- Writing fields on the game's frames taints them. Remember what each one
-- holds now; only secure hooks (hooksecurefunc) may add to them.
local GAME = { cluster, container, Minimap, cluster.ZoneTextButton, cluster.BorderTop, cluster.Tracking,
    cluster.IndicatorFrame, cluster.IndicatorFrame.MailFrame, cluster.InstanceDifficulty, Minimap.ZoomIn,
    Minimap.ZoomOut, compass, _G.GameTimeFrame, _G.ExpansionLandingPageMinimapButton, compartment, gameCoords,
    gameCoords.CoordText }
local before = T.rememberFields(GAME)
local hooked = T.trackHooks() -- the hooks run as addon code
local function fieldsWritten() return T.fieldsWritten(GAME, before, hooked) end

T.addon("Fathom_Minimap")
local F = T.loadAddon("Fathom", { modulesOn = true })
T.login()
T.eq(F.Modules.state.Minimap.status, "loaded", "module loaded")
T.check(F.Modules.byKey.Minimap.optIn ~= nil, "opt-in: moving the minimap is the player's choice")
local toc = T.readToc("Fathom_Minimap/Fathom_Minimap.toc")
T.eq(toc.LoadOnDemand, "1", "load on demand")
T.eq(toc.Dependencies, "Fathom", "needs the core")
local ns = T.world.addons.Fathom_Minimap.ns
local host = ns.host
local db = host:GetDB()
local holder = ns.Map.holder
local hidden = ns.Hide.Parent()

local function anchoredTo(f, rel)
    local p = f.points[1]
    return #f.points == 1 and p and p[2] == rel
end

---------------------------------------------------------------------------
-- The map in Fathom's frame
---------------------------------------------------------------------------
T.check(holder:IsShown(), "Fathom's frame shows")
T.check(anchoredTo(Minimap, holder), "the game's map sits in Fathom's frame")
T.eq(Minimap:GetParent(), container, "and keeps its own parent")
T.eq(Minimap.width, 180, "at Fathom's size")
T.eq(holder.width, 180, "Fathom's frame too")
T.eq(Minimap.mask, ns.Map.SQUARE_MASK, "square by default")
T.eq(GetMinimapShape(), "SQUARE", "other addons are told it is square")
T.eq(F.EditMode.Position("Minimap.map"), "TOPRIGHT", "moves in Edit Mode, top right by default")
T.eq(cluster.mouse, false, "the empty game minimap area doesn't block clicks")

-- The game moves its map (an Edit Mode layout, a resize): Fathom keeps it,
-- and notes where the game wanted it.
Minimap:ClearAllPoints()
Minimap:SetPoint("TOP", container, "TOP", 0, -5)
T.check(anchoredTo(Minimap, holder), "kept in Fathom's frame when the game moves it")

-- Edit Mode scales Fathom's frame: the map grows with it.
holder:SetScale(1.5)
T.eq(Minimap.width, 270, "map sized to the scaled frame")
holder:SetScale(1)
T.eq(Minimap.width, 180, "and back")
-- The game's Edit Mode minimap size scales the frames around the map:
-- followed at once, with no apply from Fathom.
container:SetScale(2)
T.eq(Minimap.width, 90, "sized in screen pixels when the game's container is scaled")
container:SetScale(1)
T.eq(Minimap.width, 180, "and back")
cluster:SetScale(1.5)
T.eq(Minimap.width, 120, "the cluster's scale too")
cluster:SetScale(1)
T.eq(Minimap.width, 180, "and back")
db.size = 200
ns.Apply()
T.eq(holder.width, 200, "the frame is the size asked")
T.eq(Minimap.width, 200, "new size")
-- The game's anchor list stays bounded however often the game moves it.
for i = 1, 50 do Minimap:SetPoint("TOP", container, "TOP", 0, i) end
T.check(anchoredTo(Minimap, holder), "still in Fathom's frame")

-- Round. LibDBIcon places the buttons left on the minimap for the shape
-- (those in the drawer don't need it).
local refreshed = {}
_G.LibStub = function(name, silent)
    if name == "LibDBIcon-1.0" then
        return { Refresh = function(_, button) refreshed[#refreshed + 1] = button end }
    end
    assert(silent, "no library " .. tostring(name))
end
db.drawer.keep.LibDBIcon10_Foo = true
ns.Apply()
refreshed = {}
db.shape = "round"
ns.Apply()
T.eq(table.concat(refreshed, ","), "Foo", "a shape change asks LibDBIcon to place the kept button")
db.drawer.keep.LibDBIcon10_Foo = nil
ns.Apply()
T.eq(Minimap.mask, ns.Map.ROUND_MASK, "round mask")
T.eq(GetMinimapShape(), "CORNER-TOPRIGHT", "round: the answer from before Fathom")
T.check(holder.ring:IsShown() and not holder.edge[1]:IsShown(), "a round edge, no square border")
db.shape = "square"
ns.Apply()
T.check(holder.edge[1]:IsShown() and not holder.ring:IsShown(), "square border back")
-- Fathom's minimap button follows the shape.
local button = _G.FathomMinimapButton
T.check(button ~= nil, "Fathom's own button is on the map")
F.DB.account.minimap.angle = 45
db.shape = "round"
ns.Apply()
db.shape = "square"
ns.Apply()
T.check(math.abs(button.points[1][4] - button.points[1][5]) < 0.001 and button.points[1][4] > 90, "Fathom's button moved into the square's corner")
F.DB.account.minimap.angle = 185

-- The game's map back: its own anchors (where the game last put it), size
-- and a round mask.
ns.SetWhich("map", "game")
T.check(not holder:IsShown(), "Fathom's frame hides")
T.check(anchoredTo(Minimap, container) and Minimap.points[1][1] == "TOP", "the map is where the game last put it")
T.eq(Minimap.width, 140, "at the game's size")
T.eq(Minimap.mask, ns.Map.ROUND_MASK, "round again")
T.eq(GetMinimapShape(), "CORNER-TOPRIGHT", "shape answer handed back")
T.eq(cluster.mouse, true, "the game's minimap area takes the mouse again")
Minimap:ClearAllPoints()
Minimap:SetPoint("CENTER", container, "CENTER", 0, 0)
T.check(anchoredTo(Minimap, container), "the game moves its own map freely")
T.eq(cluster:GetParent(), UIParent, "the game's minimap shows")

-- In combat Fathom's frame keeps its size (it holds secure buttons, via
-- the map); the textures change at once.
T.enterCombat()
db.size = 240
ns.Apply()
T.eq(holder.width, 200, "the frame isn't resized in combat")
T.eq(holder.disc.width, 240, "its textures are")
T.leaveCombat()
T.eq(holder.width, 240, "resized after combat")
db.size = 200
ns.Apply()
-- In combat the map waits, and so does Fathom's frame.
T.enterCombat()
ns.SetWhich("map", "fathom")
T.check(anchoredTo(Minimap, container), "not moved in combat")
T.check(not holder:IsShown(), "Fathom's frame not shown in combat")
T.eq(cluster.mouse, true, "nor the mouse taken")
T.leaveCombat()
T.check(anchoredTo(Minimap, holder), "moved after combat")
T.check(holder:IsShown(), "and shown")
-- The game moving it in combat: put back after combat.
T.enterCombat()
Minimap:ClearAllPoints()
Minimap:SetPoint("TOPLEFT", container, "TOPLEFT", 1, 1)
T.check(anchoredTo(Minimap, container), "the game's move stands during combat")
T.leaveCombat()
T.check(anchoredTo(Minimap, holder), "back in Fathom's frame after combat")

-- Hidden: the whole game minimap goes, and comes back without a reload.
local wayBefore = #W.printed
ns.SetWhich("map", "none")
T.eq(cluster:GetParent(), hidden, "the minimap is hidden")
T.check(not holder:IsShown(), "and Fathom's frame")
T.check(not Minimap:IsVisible(), "nothing shows")
-- Fathom's button (on the Minimap) and the addon menu (in the cluster)
-- went with it: Fathom says how to reach its settings (roadmap R4.3).
local fathomButton = _G.FathomMinimapButton
T.check(fathomButton and not fathomButton:IsVisible(), "Fathom's button went with the map")
T.check(not compartment:IsVisible(), "and the addon menu")
T.eq(#W.printed, wayBefore + 1, "one line")
T.check(W.printed[#W.printed]:find("/fathom opens the settings, as does Esc, then Options, AddOns, Fathom.", 1, true),
    "naming /fathom and the game's AddOns settings")
local printed = #W.printed
ns.SetWhich("map", "fathom")
T.eq(cluster:GetParent(), UIParent, "back")
T.check(anchoredTo(Minimap, holder), "in Fathom's frame")
T.eq(#W.printed, printed, "no reload needed, so no reload note")

---------------------------------------------------------------------------
-- The game's pieces: Fathom's, the game's, both or hidden
---------------------------------------------------------------------------
local zoneButton = cluster.ZoneTextButton
T.eq(zoneButton:GetParent(), hidden, "the game's zone name hidden by default")
T.eq(cluster.Tracking:GetParent(), hidden, "tracking")
-- The mail icon is never moved (its handler calls Layout on its parent):
-- the core's Veil hides it where it is.
T.eq(gameMail:GetParent(), cluster.IndicatorFrame, "mail: left with its parent")
T.check(gameMail:GetAlpha() == 0 and not gameMail:IsMouseEnabled(), "mail: hidden in place, no mouse")
T.check(ns.Hide.IsHidden(gameMail), "and reported hidden")
T.eq(cluster.InstanceDifficulty:GetParent(), hidden, "difficulty")
T.eq(Minimap.ZoomIn:GetParent(), hidden, "zoom in")
T.eq(Minimap.ZoomOut:GetParent(), hidden, "zoom out")
T.eq(compass:GetParent(), hidden, "the round compass border")
T.eq(_G.GameTimeFrame:GetParent(), hidden, "the calendar")
T.eq(_G.ExpansionLandingPageMinimapButton:GetParent(), hidden, "the expansion button")
T.eq(compartment:GetParent(), cluster, "the addon menu is never reparented")
local Info = ns.Info
T.check(Info.zone:IsShown() and Info.zone.text == "Elwynn Forest", "Fathom's zone name")

ns.SetWhich("zone", "both")
T.eq(zoneButton:GetParent(), cluster, "both: the game's is back")
T.check(Info.zone:IsShown(), "and Fathom's shows")
ns.SetWhich("zone", "game")
T.check(not Info.zone:IsShown(), "the game's only")
T.eq(zoneButton:GetParent(), cluster, "still the game's")
ns.SetWhich("zone", "none")
T.check(not Info.zone:IsShown() and zoneButton:GetParent() == hidden, "neither")
-- The game moves a hidden piece: still hidden, and it returns there.
local elsewhere = new("Frame", nil, UIParent)
zoneButton:SetParent(elsewhere)
T.eq(zoneButton:GetParent(), hidden, "a hidden piece the game moves stays hidden")
ns.SetWhich("zone", "game")
T.eq(zoneButton:GetParent(), elsewhere, "and comes back where the game put it")
zoneButton:SetParent(cluster)
ns.SetWhich("zone", "fathom")
-- In combat, the game's pieces wait.
T.enterCombat()
ns.SetWhich("tracking", "game")
T.eq(cluster.Tracking:GetParent(), hidden, "not shown in combat")
T.leaveCombat()
T.eq(cluster.Tracking:GetParent(), cluster, "shown after combat")
ns.SetWhich("tracking", "fathom")
-- The mail icon, veiled: the game's again gives back its alpha and mouse,
-- with no reload; in combat it waits.
ns.SetWhich("mail", "game")
T.check(gameMail:GetAlpha() == 1 and gameMail:IsMouseEnabled(), "mail: the game's again, seen and clickable")
T.eq(gameMail:GetParent(), cluster.IndicatorFrame, "never having moved")
T.enterCombat()
ns.SetWhich("mail", "none")
T.eq(gameMail:GetAlpha(), 1, "mail: not hidden in combat")
T.leaveCombat()
T.check(gameMail:GetAlpha() == 0 and not gameMail:IsMouseEnabled(), "hidden after combat")
-- The game sets its alpha: 0 again (after combat when in it).
T.secure(function() gameMail:SetAlpha(1) end)
T.eq(gameMail:GetAlpha(), 0, "the game's alpha undone at once out of combat")
T.enterCombat()
T.secure(function() gameMail:SetAlpha(1) end)
T.eq(gameMail:GetAlpha(), 1, "in combat the game's alpha stands")
T.leaveCombat()
T.eq(gameMail:GetAlpha(), 0, "and is undone after combat")
ns.SetWhich("mail", "fathom")
T.check(gameMail:GetAlpha() == 0 and ns.Hide.IsHidden(gameMail), "Fathom's again: still hidden")
-- The expansion button: Fathom's is a secure button that clicks the
-- game's (hidden) one, shown only while the game's would be.
local landing = _G.ExpansionLandingPageMinimapButton
local proxy = Info.proxies.landing.button
T.eq(proxy.template, "SecureActionButtonTemplate", "a secure button")
T.eq(table.concat(proxy.clicks, ","), "AnyUp,AnyDown", "clicks on down and up, for cast on key down")
T.eq(proxy:GetAttribute("type"), "click", "that clicks")
T.eq(proxy:GetAttribute("clickbutton"), landing, "the game's expansion button")
T.check(proxy:IsShown(), "shown while the game's would be")
landing:Hide()
T.check(not proxy:IsShown(), "hidden with the game's")
T.enterCombat()
landing:Show()
T.check(not proxy:IsShown(), "not shown in combat")
T.leaveCombat()
T.check(proxy:IsShown(), "shown after combat")
landing:SetShown(false)
T.check(not proxy:IsShown(), "SetShown followed too")
landing:SetShown(true)
ns.SetWhich("landing", "both")
T.check(proxy:IsShown() and landing:GetParent() == Minimap, "both")
ns.SetWhich("landing", "game")
T.check(not proxy:IsShown() and landing:GetParent() == Minimap, "the game's")
ns.SetWhich("landing", "none")
T.check(not proxy:IsShown() and landing:GetParent() == hidden, "neither")
ns.SetWhich("landing", "fathom")
T.check(proxy:IsShown() and landing:GetParent() == hidden, "Fathom's")
-- This client has no world map button: no Fathom button, no setting.
T.eq(Info.proxies.worldmap, nil, "no world map button without the game's")
-- The game's clock loads later: hidden as it arrives.
local clockButton = new("Button", "TimeManagerClockButton", cluster)
T.fire("ADDON_LOADED", "Blizzard_TimeManager")
T.eq(clockButton:GetParent(), hidden, "the game's clock, loaded later, is hidden")
GAME[#GAME + 1] = clockButton
before[clockButton] = { kind = true, name = true, parent = true, shown = true, scripts = true, events = true,
    attributes = true, points = true, children = true, alpha = true, width = true, height = true, hooks = true,
    secretAspects = true }

---------------------------------------------------------------------------
-- Zone name and difficulty
---------------------------------------------------------------------------
T.eq(Info.zone.textColor[1], select(1, host:Color("good")), "friendly zone in the good colour")
zoneText, pvp = "Stranglethorn Vale", "contested"
T.fire("ZONE_CHANGED_NEW_AREA")
T.eq(Info.zone.text, "Stranglethorn Vale", "zone name follows the zone")
T.eq(Info.zone.textColor[1], select(1, host:Color("warn")), "contested colour")
-- The game's colour-blind mode adds the state in words (R4.4), at once.
SetCVar("colorblindMode", "1")
T.eq(Info.zone.text, "Stranglethorn Vale (Contested)", "colour-blind mode: the state in words")
pvp = "hostile"
T.fire("ZONE_CHANGED")
T.eq(Info.zone.text, "Stranglethorn Vale (Hostile)", "hostile")
pvp = "sanctuary"
T.fire("ZONE_CHANGED")
T.eq(Info.zone.text, "Stranglethorn Vale (Sanctuary)", "sanctuary")
-- The game's own (translated) words where it has them (live ZoneText.lua).
_G.SANCTUARY_TERRITORY, _G.CONTESTED_TERRITORY = "(Sanktuarium)", "(Umkämpftes Gebiet)"
_G.FREE_FOR_ALL_TERRITORY, _G.COMBAT_ZONE = "(PvP-Gebiet)", "(Kampfgebiet)"
T.fire("ZONE_CHANGED")
T.eq(Info.zone.text, "Stranglethorn Vale (Sanktuarium)", "the game's word for a sanctuary")
for kind, words in pairs({ contested = "(Umkämpftes Gebiet)", arena = "(PvP-Gebiet)", combat = "(Kampfgebiet)",
    hostile = "(Hostile)" }) do
    pvp = kind
    T.fire("ZONE_CHANGED")
    T.eq(Info.zone.text, "Stranglethorn Vale " .. words, kind .. ": " .. words)
end
-- Friendly and hostile in the game's translated reaction words
-- (FACTION_STANDING_LABEL5 and 2), not English ones of Fathom's.
_G.FACTION_STANDING_LABEL5, _G.FACTION_STANDING_LABEL2 = "Freundlich", "Feindselig"
for kind, words in pairs({ friendly = "(Freundlich)", hostile = "(Feindselig)" }) do
    pvp = kind
    T.fire("ZONE_CHANGED")
    T.eq(Info.zone.text, "Stranglethorn Vale " .. words, kind .. ": the game's word, " .. words)
end
_G.FACTION_STANDING_LABEL5, _G.FACTION_STANDING_LABEL2 = nil, nil
_G.SANCTUARY_TERRITORY, _G.CONTESTED_TERRITORY, _G.FREE_FOR_ALL_TERRITORY, _G.COMBAT_ZONE = nil, nil, nil, nil
T.eq(tostring(Info.zone.wordWrap) .. "," .. tostring(Info.zone.maxLines), "false,1", "the zone name on one line")
db.size = 140
ns.Apply()
pvp = "contested"
zoneText = "A Zone With A Name Far Too Long For The Map"
T.fire("ZONE_CHANGED")
T.check(Info.zone:IsTruncated(), "a long name is cut at the map's width, not wrapped")
zoneText = "Stranglethorn Vale"
db.size = 180
ns.Apply()
pvp = Secret.new("hostile")
T.fire("ZONE_CHANGED")
T.eq(Info.zone.text, "Stranglethorn Vale", "a secret state adds nothing")
pvp = "contested"
SetCVar("colorblindMode", "0")
T.eq(Info.zone.text, "Stranglethorn Vale", "off again: the name alone")
zoneText = Secret.new("Hidden")
T.fire("ZONE_CHANGED")
T.eq(Info.zone.text, "", "a secret zone name isn't shown")
zoneText = "Stranglethorn Vale"
T.check(not Info.difficulty:IsShown(), "no difficulty outside instances")
instance = { "Deadmines", "party", 2, "Heroic", 5 }
T.fire("PLAYER_DIFFICULTY_CHANGED")
T.check(Info.difficulty:IsShown() and Info.difficulty.text == "Heroic", "difficulty in an instance")
instance = { "Elwynn Forest", "none", 0, "", 0 }
T.fire("ZONE_CHANGED_NEW_AREA")
T.check(not Info.difficulty:IsShown(), "gone outside")

-- Secret answers. Where a missed check would show, the test looks at what
-- shows; where a secret would just compare false (the mock can't catch
-- `secret == x`), it checks the code asked issecretvalue about it.
local asked = {}
local realIsSecret = _G.issecretvalue
_G.issecretvalue = function(v)
    if Secret.is(v) then asked[Secret.reveal(v)] = true end
    return realIsSecret(v)
end
instance = { "Deadmines", Secret.new("party"), 2, "Heroic", 5 }
T.fire("PLAYER_DIFFICULTY_CHANGED")
T.check(not Info.difficulty:IsShown(), "a secret instance type: no difficulty")
instance = { "Deadmines", "party", 2, Secret.new("Mythic"), 5 }
T.fire("PLAYER_DIFFICULTY_CHANGED")
T.check(not Info.difficulty:IsShown(), "a secret difficulty name isn't shown")
instance = { "Elwynn Forest", "none", 0, "", 0 }
T.fire("PLAYER_DIFFICULTY_CHANGED")
pvp = Secret.new("hostile")
T.fire("ZONE_CHANGED")
T.check(asked.hostile, "a secret PvP type is checked before use")
T.eq(Info.zone.textColor[1], select(1, host:Color("text")), "and coloured plainly")
pvp = "contested"
T.fire("ZONE_CHANGED")

---------------------------------------------------------------------------
-- Clock
---------------------------------------------------------------------------
T.eq(Info.clock.text.text, "14:05", "24-hour clock")
db.clock24 = false
ns.Apply()
T.eq(Info.clock.text.text, "2:05 " .. host.L["PM"], "12-hour clock")
db.realmTime = true
ns.Apply()
T.eq(Info.clock.text.text, "9:07 " .. host.L["PM"], "realm time")
db.clock24, db.realmTime = true, false
ns.Apply()
T.check(Info.ClockRunning(), "the clock runs while the map shows")
clock = clock + 30
T.advance(29)
T.eq(Info.clock.text.text, "14:05", "not before the minute")
T.advance(1.1)
T.eq(Info.clock.text.text, "14:06", "wakes at the next minute")
Info.clock:Click()
T.eq(clockOpened, 1, "clicking opens the game's clock settings")
T.hover(Info.clock)
T.check(T.tooltip:Text():find("Realm time: 21:07", 1, true), "tooltip has realm time")
ns.SetWhich("clock", "game")
T.check(not Info.clock:IsShown() and not Info.ClockRunning(), "the game's clock only: Fathom's stops")
T.eq(clockButton:GetParent(), cluster, "and the game's shows")
ns.SetWhich("clock", "fathom")
T.check(Info.ClockRunning(), "runs again")

---------------------------------------------------------------------------
-- Coordinates
---------------------------------------------------------------------------
T.eq(Info.coords.text, "45.7, 12.3", "coordinates")
T.check(Info.CoordsRunning(), "updating while the map shows")
Info.overlay:Hide()
Info.overlay:Show() -- (a fresh ticker, so the timing below is exact)
W.mapPos = { 0.5, 0.25 }
T.advance(0.1)
T.eq(Info.coords.text, "45.7, 12.3", "not more than five times a second")
T.advance(0.11)
T.eq(Info.coords.text, "50.0, 25.0", "updated within 0.2 s")
db.coords.decimals = 2
T.advance(0.2)
T.eq(Info.coords.text, "50.00, 25.00", "two decimals")
db.coords.decimals = 1
-- In instances: no map, no position, a restricted or secret one.
W.mapID = nil
T.advance(0.2)
T.eq(Info.coords.text, "", "no map: nothing shown")
W.mapID = 1429
W.mapPos = nil
T.advance(0.2)
T.eq(Info.coords.text, "", "no position: nothing shown")
W.mapPos = { 0.5, 0.25 }
W.mapRestricted = true
T.advance(0.2)
T.eq(Info.coords.text, "", "a restricted position: nothing, and no error")
W.mapRestricted = nil
W.mapSecret = true
T.enterCombat()
T.advance(0.2)
T.eq(Info.coords.text, "", "a secret position isn't read")
T.leaveCombat()
W.mapSecret = nil
W.mapPos = { 0, 0 }
T.advance(0.2)
T.eq(Info.coords.text, "", "the game's 'nowhere' isn't shown")
W.mapPos = { 0.5, 0.25 }
T.advance(0.2)
T.eq(Info.coords.text, "50.0, 25.0", "back")
-- Stop when hidden.
Info.overlay:Hide()
T.check(not Info.CoordsRunning() and not Info.ClockRunning(), "timers stop when the map hides")
W.mapPos = { 0.1, 0.1 }
T.advance(1)
T.eq(Info.coords.text, "50.0, 25.0", "no updates while hidden")
-- Settings applied while the map is hidden don't start them either.
ns.Apply()
T.fire("PLAYER_ENTERING_WORLD")
T.check(not Info.CoordsRunning(), "coordinates don't start while the map is hidden")
T.check(not Info.ClockRunning(), "nor the clock")
Info.overlay:Show()
T.check(Info.CoordsRunning() and Info.ClockRunning(), "and start when it shows")
T.eq(Info.coords.text, "10.0, 10.0", "updated at once")
-- Standing still: the text isn't set again.
local sets = 0
local realSet = Info.coords.SetText
Info.coords.SetText = function(self, t) sets = sets + 1 return realSet(self, t) end
T.advance(1)
T.eq(sets, 0, "an unchanged position isn't set again")
W.mapPos = { 0.2, 0.2 }
T.advance(0.21)
T.eq(sets, 1, "a new one is")
Info.coords.SetText = nil
-- Standing still with a world position (UnitPosition, plain numbers): the
-- map position, a new table on every call in the game, isn't asked for
-- again.
do
    local realPos = C_Map.GetPlayerMapPosition
    local asks = 0
    C_Map.GetPlayerMapPosition = function(...) asks = asks + 1 return realPos(...) end
    W.worldPos = { -9000.5, 120.25 }
    T.advance(0.21)
    local before = asks
    T.eq(Info.coords.text, "20.0, 20.0", "the same text with a world position")
    T.advance(10)
    T.eq(asks, before, "standing still: the map position isn't read again")
    collectgarbage("collect")
    collectgarbage("stop")
    local kb = collectgarbage("count")
    T.advance(10)
    kb = collectgarbage("count") - kb
    collectgarbage("restart")
    T.check(kb < 1, ("standing still for 10 s makes next to no garbage (%.2f KB)"):format(kb))
    W.mapPos, W.worldPos = { 0.3, 0.4 }, { -9001, 120.25 }
    T.advance(0.21)
    T.eq(Info.coords.text, "30.0, 40.0", "moving: read again")
    T.eq(asks, before + 1, "once")
    db.coords.decimals = 2
    T.advance(0.21)
    T.eq(Info.coords.text, "30.00, 40.00", "a new decimals setting shows standing still too")
    db.coords.decimals = 1
    -- The same world spot on another map (a floor, a subzone map).
    W.mapID, W.mapPos = 1453, { 0.6, 0.7 }
    T.advance(0.21)
    T.eq(Info.coords.text, "60.0, 70.0", "another map at the same spot: read again")
    W.mapID, W.mapPos = 1429, { 0.3, 0.4 }
    -- No world position (many instances) or a secret one: every time, as before.
    W.worldPos = nil
    before = asks
    T.advance(1)
    T.check(asks >= before + 4, "no world position: the map position read on every tick")
    W.worldPos, W.worldPosSecret = { -9001, 120.25 }, true
    before = asks
    T.advance(1)
    T.check(asks >= before + 4, "a secret world position: the same")
    W.worldPosSecret = nil
    -- An empty read (restricted while moving) isn't kept: once it lifts,
    -- the text comes back standing still.
    W.mapRestricted = true
    W.mapPos, W.worldPos = { 0.5, 0.5 }, { -9002, 120.25 }
    T.advance(0.21)
    W.mapRestricted = nil
    T.advance(2)
    T.eq(Info.coords.text, "50.0, 50.0", "comes back standing still after an empty read")
    -- Hidden and shown again: read afresh.
    Info.overlay:Hide()
    W.mapPos = { 0.5, 0.5 }
    Info.overlay:Show()
    T.eq(Info.coords.text, "50.0, 50.0", "shown again: read afresh, even without moving")
    W.worldPos = nil
    C_Map.GetPlayerMapPosition = realPos
end
db.coords.enabled = false
ns.Apply()
T.check(not Info.CoordsRunning() and not Info.coords:IsShown(), "coordinates off: no timer")
db.coords.enabled = true
ns.Apply()

-- The game's own coordinates under the map (its Options > Interface checkbox): a
-- piece like the others, hidden while Fathom's show, so they never show
-- twice.
T.eq(F.Which.Get(db.coords), "fathom", "coordinates: Fathom's by default")
T.eq(gameCoords:GetParent(), hidden, "the game's coordinates hidden by default")
T.check(ns.Hide.IsHidden(gameCoords), "and reported hidden")
ns.SetWhich("coords", "both")
T.eq(gameCoords:GetParent(), container, "both: the game's back in its container")
T.check(Info.coords:IsShown() and Info.CoordsRunning(), "and Fathom's still show")
local gp = gameCoords.points[1]
T.check(gp[1] == "BOTTOM" and gp[2] == Minimap and gp[5] < 0, "the game's keep their place under the map, clear of Fathom's on it")
ns.SetWhich("coords", "game")
T.check(not Info.coords:IsShown() and not Info.CoordsRunning(), "the game's only: Fathom's off, no timer")
T.eq(gameCoords:GetParent(), container, "the game's show")
ns.SetWhich("coords", "none")
T.check(not Info.coords:IsShown() and gameCoords:GetParent() == hidden, "neither")
T.enterCombat()
ns.SetWhich("coords", "game")
T.eq(gameCoords:GetParent(), hidden, "in combat the game's wait")
T.leaveCombat()
T.eq(gameCoords:GetParent(), container, "and come back after it")
ns.SetWhich("coords", "fathom")
T.check(Info.coords:IsShown() and Info.CoordsRunning() and gameCoords:GetParent() == hidden, "Fathom's again, the game's hidden")
T.eq(db.coords.decimals, 1, "the decimals kept")
T.eq(fieldsWritten(), "", "no field written on the game's frames")

---------------------------------------------------------------------------
-- Calendar, tracking, mail, zoom
---------------------------------------------------------------------------
T.eq(Info.calendar.text.text, "24", "calendar shows today's date")
T.check(Info.calendar.edge[1].color[1] == select(1, host:Color("line2")), "no invitation: plain")
invites = 2
T.fire("CALENDAR_UPDATE_PENDING_INVITES")
T.check(Info.calendar.edge[1].color[1] == select(1, host:Color("accent")), "an invitation lights it up")
T.eq(Info.calendar.text.text, "24!", "and marks the date (R4.4): not by colour alone")
T.check(Info.calendar:GetWidth() >= Info.calendar.text:GetStringWidth() + 6, "the button holds the mark")
Info.calendar:Click()
T.eq(calendarOpened, 1, "click opens the calendar")
invites = Secret.new(3)
T.fire("CALENDAR_UPDATE_PENDING_INVITES")
T.check(Info.calendar.edge[1].color[1] == select(1, host:Color("line2")), "a secret invitation count isn't read")
T.eq(Info.calendar.text.text, "24", "nor marked")
invites = 0

-- The account's frame text size reaches every text on the map, all the
-- way (R4.4), and what holds it grows with it.
local function px(fs) return fs.font[2] end
T.eq(px(Info.calendar.text) .. "," .. px(Info.zone) .. "," .. px(ns.Drawer.toggle.text), "9,11,10", "at 100%: as asked")
T.eq(Info.calendar:GetWidth(), 18, "the calendar button at its size")
F.Themes.SetFrameText(1.5)
T.eq(px(Info.zone), 17, "zone name 11 -> 17")
T.eq(px(Info.difficulty), 15, "difficulty 10 -> 15")
T.eq(px(Info.clock.text), 17, "clock 11 -> 17")
T.eq(px(Info.coords), 15, "coordinates 10 -> 15")
T.eq(px(Info.calendar.text), 14, "calendar date 9 -> 14")
T.eq(px(ns.Drawer.toggle.text), 15, "drawer button 10 -> 15")
T.check(Info.calendar:GetWidth() >= Info.calendar.text:GetStringWidth() + 6, "the calendar button holds the bigger date")
T.eq(Info.calendar:GetHeight(), 18, "and keeps its height: the tracking button sits under it")
T.eq(Info.difficulty.points[1][5], -26, "the difficulty line moves under the taller zone name")
T.eq(ns.Drawer.toggle:GetWidth() .. "x" .. ns.Drawer.toggle:GetHeight(), "27x27", "the drawer button grows")
F.Themes.SetFrameText(1)
T.eq(px(Info.calendar.text) .. "," .. px(Info.zone), "9,11", "back to 100%")
T.eq(Info.difficulty.points[1][5], -20, "the difficulty line back in its place")

T.check(Info.tracking:IsShown(), "tracking button")
T.eq(Info.tracking.icon.texture, "herbs", "showing what is tracked")
Info.tracking:Click()
local herbs = T.menuEntry("Find Herbs")
T.check(herbs and herbs.kind == "checkbox" and herbs.isOn(), "the menu lists tracking, ticked as it is")
T.check(not T.menuEntry("Find Minerals").isOn(), "and unticked")
T.menuEntry("Find Minerals").click()
T.eq(trackingSets[1], 2, "ticking sets that tracking")
T.check(tracking[2].active, "now on")
-- Secret tracking answers: a secret name isn't listed, a secret "on" reads
-- as off.
tracking[3] = { name = Secret.new("Find Fish"), texture = "fish", active = false }
tracking[1].active = Secret.new(true)
tracking[2].active = false
T.fire("MINIMAP_UPDATE_TRACKING")
Info.tracking:Click()
T.eq(#T.menu(), 3, "the secret name left out (title and two kinds)")
T.check(asked[true], "a secret 'on' is checked before use")
T.check(not T.menuEntry("Find Herbs").isOn(), "and reads as off")
T.eq(Info.tracking.icon.texture, "Interface\\Minimap\\Tracking\\None", "no active kind to show")
tracking[3] = nil
tracking[1].active = true
T.fire("MINIMAP_UPDATE_TRACKING")

T.check(not Info.mail:IsShown(), "no mail, no letter")
mail = true
local layoutsBefore = indicatorLayouts
local okMail, errMail = pcall(T.fire, "UPDATE_PENDING_MAIL")
T.check(okMail, "the game's mail handler runs with its icon hidden (" .. tostring(errMail) .. ")")
T.eq(indicatorLayouts, layoutsBefore + 1, "and lays out its own parent, the indicator frame")
T.check(gameMail:IsShown() and gameMail:GetAlpha() == 0, "the game's icon shown by the game, still unseen")
T.check(Info.mail:IsShown(), "new mail shows a letter")
T.hover(Info.mail)
T.check(T.tooltip:Text():find("From Bob", 1, true) and T.tooltip:Text():find("From Alice", 1, true), "tooltip names the senders")
asked[true] = nil
mail = Secret.new(true)
T.fire("UPDATE_PENDING_MAIL")
T.check(not Info.mail:IsShown(), "a secret answer isn't read")
T.check(asked[true], "it is checked before use")
mail = true
T.fire("UPDATE_PENDING_MAIL")
_G.GetLatestThreeSenders = function() return Secret.new("Eve"), "Alice" end
T.hover(Info.mail)
T.check(T.tooltip:Text():find("From Alice", 1, true) and not T.tooltip:Text():find("Eve", 1, true), "a secret sender isn't named")
mail = false
T.fire("UPDATE_PENDING_MAIL")

T.eq(Minimap.mouseWheel, true, "the map takes the mouse wheel for Fathom's zoom")
Minimap.scripts.OnMouseWheel(Minimap, 1)
T.eq(Minimap.zoom, 1, "wheel up zooms in")
for _ = 1, 10 do Minimap.scripts.OnMouseWheel(Minimap, 1) end
T.eq(Minimap.zoom, 5, "no further than the last level")
for _ = 1, 10 do Minimap.scripts.OnMouseWheel(Minimap, -1) end
T.eq(Minimap.zoom, 0, "and out to the first")
T.enterCombat()
ns.SetWhich("zoom", "game")
T.eq(Minimap.mouseWheel, true, "the wheel isn't changed in combat")
T.leaveCombat()
T.eq(Minimap.mouseWheel, false, "the game's zoom: the wheel is the camera's again")
Minimap.scripts.OnMouseWheel(Minimap, 1)
T.eq(Minimap.zoom, 0, "and Fathom doesn't zoom")
T.eq(Minimap.ZoomIn:GetParent(), Minimap, "the game's buttons are back")
ns.SetWhich("zoom", "fathom")

---------------------------------------------------------------------------
-- The addon button drawer
---------------------------------------------------------------------------
local Drawer = ns.Drawer
local panel = Drawer.panel
T.eq(foo:GetParent(), panel, "an addon's button moved into the drawer")
T.eq(bar:GetParent(), panel, "and another")
T.eq(other:GetParent(), Minimap, "a button that isn't LibDBIcon's stays")
T.eq(Minimap.ZoomIn:GetParent(), hidden, "the game's frames are never collected (only hidden by their choice)")
T.eq(_G.ExpansionLandingPageMinimapButton:GetParent(), hidden, "the game's button is never collected, only hidden by its own choice")
T.eq(Drawer.Count(), 2, "two buttons")
T.eq(Drawer.toggle.text.text, "2", "the drawer button counts them")
-- Laid out in a grid, sorted by name: Bar, then Foo.
T.eq(bar.points[1][2], panel, "laid out in the drawer")
T.eq(bar.points[1][4], 6, "Bar first")
T.eq(foo.points[1][4], 38, "Foo next")
T.check(not panel:IsShown(), "the drawer starts closed")
Drawer.toggle:Click()
T.check(panel:IsShown(), "opens")
Drawer.toggle:Click()
T.check(not panel:IsShown(), "and closes")
-- LibDBIcon places its button again (a drag or a refresh): back in its slot.
foo:ClearAllPoints()
foo:SetPoint("CENTER", Minimap, "CENTER", 10, 10)
T.eq(foo.points[1][2], panel, "kept in the drawer")
-- LibDBIcon hides and shows a button (its own "hide" setting): the grid
-- closes up and opens again.
foo:Hide()
T.eq(bar.points[1][4], 6, "Bar still first")
T.eq(foo.points[1][2], panel, "a hidden button stays in the drawer")
foo:Show()
T.eq(foo.points[1][4], 38, "shown again: back in its slot")
foo:Hide()
T.eq(panel.width, 44, "one button showing: one slot wide")
foo:Show()
T.eq(panel.width, 76, "two showing: two slots wide")
-- A button made later, in combat: moved after combat.
T.enterCombat()
local baz = libButton("Baz", 0)
T.fire("ADDON_LOADED", "Baz")
T.advance(1.5)
T.eq(baz:GetParent(), Minimap, "not moved in combat")
Drawer.toggle:Click()
T.check(panel:IsShown(), "the drawer still opens in combat")
Drawer.toggle:Click()
T.leaveCombat()
T.eq(baz:GetParent(), panel, "moved after combat")
T.eq(Drawer.Count(), 3, "three now")
-- Kept on the minimap, from the settings page.
local page = F.settingsPages.Minimap
local function entry(label)
    for _, e in ipairs(page.options) do if e.label == label then return e end end
end
local keepOut = entry("Keep a button on the minimap")
local names = {}
for _, ch in ipairs(keepOut.choices()) do names[#names + 1] = ch.text end
T.eq(table.concat(names, ","), "Pick a button,Bar,Baz,Foo", "the settings list the drawer's buttons")
refreshed = {}
keepOut.set("LibDBIcon10_Foo")
T.eq(foo:GetParent(), Minimap, "kept on the minimap")
T.eq(refreshed[1], "Foo", "LibDBIcon places it for the minimap's shape")
T.eq(foo.points[1][2], Minimap, "where it was")
T.eq(foo:GetFrameStrata(), "MEDIUM", "as it was")
T.eq(db.drawer.keep.LibDBIcon10_Foo, true, "saved")
T.eq(Drawer.Count(), 2, "two in the drawer")
local putBack = entry("Put a kept button back in the drawer")
T.eq(putBack.choices()[2].text, "Foo", "kept buttons listed to put back")
putBack.set("LibDBIcon10_Foo")
T.eq(foo:GetParent(), panel, "back in the drawer")
putBack.set("")
T.eq(Drawer.Count(), 3, "picking nothing changes nothing")
-- Drawer off: every button goes back.
db.drawer.enabled = false
ns.Apply()
T.check(foo:GetParent() == Minimap and bar:GetParent() == Minimap and baz:GetParent() == Minimap, "drawer off: all back on the minimap")
T.check(not Drawer.toggle:IsShown(), "and no drawer button")
db.drawer.enabled = true
ns.Apply()
T.eq(Drawer.Count(), 3, "drawer on again")

-- The game's addon menu: next to the drawer button, never reparented.
T.check(anchoredTo(compartment, Drawer.toggle), "the addon menu sits by the drawer button")
T.eq(compartment:GetParent(), cluster, "keeping its parent")
ns.SetWhich("compartment", "game")
T.check(anchoredTo(compartment, cluster.BorderTop), "the game's place again")
local said = #W.printed
ns.SetWhich("compartment", "none")
T.eq(compartment:GetParent(), hidden, "hidden")
T.eq(#W.printed, said, "Fathom's button still shows: nothing to say")
-- The button hidden as well: no way back on screen, so Fathom says so,
-- from the slash command and from the page's choice.
SlashCmdList.FATHOM("minimap button off")
T.check(W.printed[#W.printed]:find("/fathom opens the settings, as does Esc", 1, true), "the button's line checks the addon menu")
ns.SetWhich("compartment", "game")
said = #W.printed
local compartmentEntry
for _, e in ipairs(F.settingsPages.Minimap.options) do if e.label == "Addon menu" then compartmentEntry = e end end
compartmentEntry.set("none")
T.eq(#W.printed, said + 1, "hidden from the page: one line")
T.check(W.printed[#W.printed]:find("/fathom opens the settings", 1, true), "naming /fathom")
-- Already no way back: hiding the map as well says nothing again.
local mapWas = ns.Which("map")
said = #W.printed
ns.SetWhich("map", "none")
compartmentEntry.set("none")
T.eq(#W.printed, said, "no way before, none after: no line")
ns.SetWhich("map", mapWas)
SlashCmdList.FATHOM("minimap button on")
-- /fathom minimap opens this page (roadmap R4.3).
local realOpen, openedPage = F.Open, nil
F.Open = function(pageKey) openedPage = pageKey end
SlashCmdList.FATHOM("minimap")
T.eq(openedPage, "Minimap", "/fathom minimap opens the Minimap page")
T.check(_G.FathomMinimapButton:IsShown(), "and leaves the button alone")
F.Open = realOpen
ns.SetWhich("compartment", "fathom")
T.eq(compartment:GetParent(), cluster, "shown again")
T.check(anchoredTo(compartment, Drawer.toggle), "by the drawer")

---------------------------------------------------------------------------
-- Profiles, theme, settings page
---------------------------------------------------------------------------
db.size = 220
ns.Apply()
F.DB.CreateProfile("Plain")
F.DB.GetProfile("Plain").Minimap = { map = { enabled = false, hideGame = false }, zone = { enabled = false, hideGame = false } }
F.DB.char.override = "Plain"
F.SetProfileChanged()
T.check(not holder:IsShown() and anchoredTo(Minimap, container), "a profile with the game's map gives it back")
T.eq(zoneButton:GetParent(), cluster, "and the game's zone name")
F.DB.char.override = nil
F.SetProfileChanged()
T.check(anchoredTo(Minimap, holder) and Minimap.width == 220, "and back")
db = host:GetDB()

F.Themes.Set("neutral")
T.eq(Info.clock.text.textColor[1], F.Themes.builtin.neutral.text[1], "text follows the theme")
F.Themes.Set("raidsage")

local tabs, choices = 0, {}
for _, e in ipairs(page.options) do
    if e.type == "tab" then tabs = tabs + 1 end
    if e.type == "dropdown" and e.choices == F.Which.CHOICES then choices[#choices + 1] = e.label end
end
T.eq(tabs, 5, "five tabs (Status, 5.1)")
T.eq(table.concat(choices, ","), "Border,Zoom,Zone name,Instance difficulty,Clock,Coordinates,Calendar,Tracking,New mail,Expansion button",
    "every piece but the map and the addon menu has the four choices")
T.eq(entry("Minimap shown").choices, F.Which.NO_BOTH, "the map: Fathom's, the game's or hidden")
T.eq(entry("Addon menu").choices, F.Which.NO_BOTH, "the addon menu too")
T.eq(entry("World map button"), nil, "no world map setting on a client without the game's button")
entry("Zone name").set("none")
T.eq(zoneButton:GetParent(), hidden, "the page's choice hides the game's")
T.eq(entry("Zone name").get(), "none", "and reads back")
entry("Zone name").set("fathom")
entry("Minimap shown").set("game")
T.check(not holder:IsShown(), "the page's map choice applies")
entry("Minimap shown").set("fathom")
-- Every page string goes through L, as whole sentences.
for _, e in ipairs(page.options) do
    if e.tip then T.check(e.tip:find("%.$"), "tip is a sentence: " .. e.tip) end
    if e.type == "text" then T.check(e.text:find("%.$"), "text is a sentence") end
end

-- The whole page renders.
local Kit = F.Kit
local parent = CreateFrame("Frame", nil, UIParent)
parent:SetWidth(600)
local ok, h = pcall(Kit.Render, parent, page.options, function() return host:GetDB() end, function() ns.Apply() end)
T.check(ok and type(h) == "number" and h > 0, "the settings page renders (" .. tostring(h) .. ")")

-- Nothing written on the game's frames.
T.eq(fieldsWritten(), "", "no fields written on the game's frames (secure hooks only)")
T.check(hooked[Minimap] and hooked[Minimap].SetPoint, "the map is followed with a secure hook")
T.eq(#W.secureCalls, 0, "no protected calls in combat")

-- Logout keeps settings small.
T.fire("PLAYER_LOGOUT")
T.saveVariables("FathomDB")
local saved = W.sv.FathomDB.profiles.Default.Minimap
T.eq(saved.size, 220, "a changed size is saved")
T.eq(saved.shape, nil, "defaults aren't")

---------------------------------------------------------------------------
-- A client whose own code defines GetMinimapShape: never replaced. A
-- client with few of the game's pieces: nothing breaks.
---------------------------------------------------------------------------
T.reset()
T.strictFrames = true
T.installTooltip()
local gameShape = function() return "ROUND" end
_G.GetMinimapShape = gameShape
_G.issecurevariable = function(name) return name == "GetMinimapShape" end
local bare = T.installMinimap()
_G.date = function(fmt) return os.date(fmt, clock) end
T.addon("Fathom_Minimap")
F = T.loadAddon("Fathom", { modulesOn = true })
T.login()
T.eq(F.Modules.state.Minimap.status, "loaded", "loads on a client without most minimap pieces")
T.eq(_G.GetMinimapShape, gameShape, "the game's own GetMinimapShape is left alone")
ns = T.world.addons.Fathom_Minimap.ns
T.check(anchoredTo(bare, ns.Map.holder), "the map still moves into Fathom's frame")
T.check(not ns.Info.tracking:IsShown(), "no tracking calls: no tracking button")
T.eq(ns.Info.coords.text, "", "no map position: no coordinates")
ns.SetWhich("map", "none")
T.check(true, "hiding a minimap the client has no cluster for doesn't error")

---------------------------------------------------------------------------
-- A classic-style client: a world map button, and the map some zones use
-- loading later.
---------------------------------------------------------------------------
T.reset()
T.strictFrames = true
T.installTooltip()
local classic = T.installMinimap()
local worldButton = T.newObject("Button", "MiniMapWorldMapButton", classic)
_G.date = function(fmt) return os.date(fmt, clock) end
T.addon("Fathom_Minimap")
F = T.loadAddon("Fathom", { modulesOn = true })
T.login()
ns = T.world.addons.Fathom_Minimap.ns
local wm = ns.Info.proxies.worldmap
T.check(wm ~= nil, "Fathom's world map button")
T.eq(wm.button:GetAttribute("type"), "click", "clicks")
T.eq(wm.button:GetAttribute("clickbutton"), worldButton, "the game's button")
T.check(wm.button:IsShown(), "shown")
T.eq(worldButton:GetParent(), ns.Hide.Parent(), "the game's hidden")
local wmEntry
for _, e in ipairs(F.settingsPages.Minimap.options) do if e.label == "World map button" then wmEntry = e end end
T.check(wmEntry ~= nil and #wmEntry.choices == 4, "a setting with the four choices")
wmEntry.set("both")
T.check(wm.button:IsShown() and worldButton:GetParent() == classic, "both")
wmEntry.set("fathom")
T.eq(ns.Info.proxies.landing, nil, "no expansion button on this client")
-- The game's other map loads in a zone: masked square too.
local masks = {}
_G.HybridMinimap = {
    MapCanvas = { SetUseMaskTexture = function(_, on) masks[#masks + 1] = on end },
    CircleMask = { SetTexture = function(_, file) masks.file = file end },
}
T.fire("ADDON_LOADED", "Blizzard_HybridMinimap")
T.eq(masks.file, "Interface\\Buttons\\WHITE8x8", "the other map is masked square")
T.eq(masks[1], false, "mask switched off")
T.eq(masks[2], true, "and on again")
ns.SetWhich("map", "game")
T.eq(masks.file, ns.Map.ROUND_MASK, "round again with the game's map")

T.done("minimap_module")
