-- The minimap module (roadmap 4.1): Fettle's map frame, shape and size,
-- the four-way choice for every piece of the game's minimap, clock,
-- coordinates, indicators and the addon button drawer.
local T = dofile("tests/lib/wow.lua")
local Secret = T.Secret
T.strictFrames = true
local W = T.world
T.installTooltip()
T.recordMenus()

-- The game's minimap, as a modern client builds it: the Minimap inside a
-- container in the cluster, with the cluster's decorations around it.
local new = T.newObject
_G.MinimapCluster = new("Frame", "MinimapCluster", UIParent)
local cluster = MinimapCluster
local container = new("Frame", nil, cluster)
local Minimap = T.installMinimap()
Minimap.parent = container
container.children[#container.children + 1] = Minimap
Minimap:SetPoint("CENTER", container, "CENTER", 0, -10)
cluster.ZoneTextButton = new("Button", "MinimapZoneTextButton", cluster)
cluster.BorderTop = new("Frame", nil, cluster)
cluster.Tracking = new("Frame", nil, cluster)
cluster.IndicatorFrame = new("Frame", nil, cluster)
cluster.IndicatorFrame.MailFrame = new("Frame", nil, cluster.IndicatorFrame)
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
-- Another addon's answer before Fettle's.
_G.GetMinimapShape = function() return "CORNER-TOPRIGHT" end

-- Writing fields on the game's frames taints them. Remember what each one
-- holds now; only secure hooks (hooksecurefunc) may add to them.
local GAME = { cluster, container, Minimap, cluster.ZoneTextButton, cluster.BorderTop, cluster.Tracking,
    cluster.IndicatorFrame, cluster.IndicatorFrame.MailFrame, cluster.InstanceDifficulty, Minimap.ZoomIn,
    Minimap.ZoomOut, compass, _G.GameTimeFrame, _G.ExpansionLandingPageMinimapButton, compartment }
local before = {}
for _, f in ipairs(GAME) do
    local keys = {}
    for k in pairs(f) do keys[k] = true end
    before[f] = keys
end
local hooked = {}
local realHook = _G.hooksecurefunc
_G.hooksecurefunc = function(tbl, name, fn)
    if type(tbl) == "table" then hooked[tbl] = hooked[tbl] or {}; hooked[tbl][name] = true end
    return realHook(tbl, name, fn)
end
-- The mock's own bookkeeping (state a real frame keeps inside the client).
local MOCK = { shown = true, points = true, parent = true, width = true, height = true, scripts = true, hooks = true,
    mouseWheel = true, mask = true, zoom = true, level = true, strata = true, children = true, scale = true }
local function fieldsWritten()
    local bad = {}
    for _, f in ipairs(GAME) do
        for k in pairs(f) do
            if not before[f][k] and not MOCK[k] and not (hooked[f] and hooked[f][k]) then
                bad[#bad + 1] = tostring(f.name or "?") .. "." .. tostring(k)
            end
        end
    end
    return table.concat(bad, ", ")
end

T.addon("Fettle_Minimap")
local F = T.loadAddon("Fettle", { modulesOn = true })
T.login()
T.eq(F.Modules.state.Minimap.status, "loaded", "module loaded")
T.check(F.Modules.byKey.Minimap.optIn ~= nil, "opt-in: moving the minimap is the player's choice")
local toc = T.readToc("Fettle_Minimap/Fettle_Minimap.toc")
T.eq(toc.LoadOnDemand, "1", "load on demand")
T.eq(toc.Dependencies, "Fettle", "needs the core")
local ns = T.world.addons.Fettle_Minimap.ns
local host = ns.host
local db = host:GetDB()
local holder = ns.Map.holder
local hidden = ns.Hide.Parent()

local function anchoredTo(f, rel)
    local p = f.points[1]
    return #f.points == 1 and p and p[2] == rel
end

---------------------------------------------------------------------------
-- The map in Fettle's frame
---------------------------------------------------------------------------
T.check(holder:IsShown(), "Fettle's frame shows")
T.check(anchoredTo(Minimap, holder), "the game's map sits in Fettle's frame")
T.eq(Minimap:GetParent(), container, "and keeps its own parent")
T.eq(Minimap.width, 180, "at Fettle's size")
T.eq(holder.width, 180, "Fettle's frame too")
T.eq(Minimap.mask, ns.Map.SQUARE_MASK, "square by default")
T.eq(GetMinimapShape(), "SQUARE", "other addons are told it is square")
T.eq(F.EditMode.Position("Minimap.map"), "TOPRIGHT", "moves in Edit Mode, top right by default")

-- The game moves its map (an Edit Mode layout, a resize): Fettle keeps it,
-- and notes where the game wanted it.
Minimap:ClearAllPoints()
Minimap:SetPoint("TOP", container, "TOP", 0, -5)
T.check(anchoredTo(Minimap, holder), "kept in Fettle's frame when the game moves it")

-- Edit Mode scales Fettle's frame: the map grows with it.
holder:SetScale(1.5)
T.eq(Minimap.width, 270, "map sized to the scaled frame")
holder:SetScale(1)
T.eq(Minimap.width, 180, "and back")
-- The game's frames around the map are scaled (its own size setting).
container:SetScale(2)
db.size = 200
ns.Apply()
T.eq(Minimap.width, 100, "sized in screen pixels, whatever the game's scale")
T.eq(holder.width, 200, "the frame is the size asked")
container:SetScale(1)
ns.Apply()
T.eq(Minimap.width, 200, "new size")

-- Round.
db.shape = "round"
ns.Apply()
T.eq(Minimap.mask, ns.Map.ROUND_MASK, "round mask")
T.eq(GetMinimapShape(), "CORNER-TOPRIGHT", "round: the answer from before Fettle")
T.check(holder.ring:IsShown() and not holder.edge[1]:IsShown(), "a round edge, no square border")
db.shape = "square"
ns.Apply()
T.check(holder.edge[1]:IsShown() and not holder.ring:IsShown(), "square border back")
-- Fettle's minimap button follows the shape.
local button = _G.FettleMinimapButton
T.check(button ~= nil, "Fettle's own button is on the map")
F.DB.account.minimap.angle = 45
db.shape = "round"
ns.Apply()
db.shape = "square"
ns.Apply()
T.check(math.abs(button.points[1][4] - button.points[1][5]) < 0.001 and button.points[1][4] > 90, "Fettle's button moved into the square's corner")
F.DB.account.minimap.angle = 165

-- The game's map back: its own anchors (where the game last put it), size
-- and a round mask.
ns.SetWhich("map", "game")
T.check(not holder:IsShown(), "Fettle's frame hides")
T.check(anchoredTo(Minimap, container) and Minimap.points[1][1] == "TOP", "the map is where the game last put it")
T.eq(Minimap.width, 140, "at the game's size")
T.eq(Minimap.mask, ns.Map.ROUND_MASK, "round again")
T.eq(GetMinimapShape(), "CORNER-TOPRIGHT", "shape answer handed back")
Minimap:ClearAllPoints()
Minimap:SetPoint("CENTER", container, "CENTER", 0, 0)
T.check(anchoredTo(Minimap, container), "the game moves its own map freely")
T.eq(cluster:GetParent(), UIParent, "the game's minimap shows")

-- In combat the map waits.
T.enterCombat()
ns.SetWhich("map", "fettle")
T.check(anchoredTo(Minimap, container), "not moved in combat")
T.leaveCombat()
T.check(anchoredTo(Minimap, holder), "moved after combat")
-- The game moving it in combat: put back after combat.
T.enterCombat()
Minimap:ClearAllPoints()
Minimap:SetPoint("TOPLEFT", container, "TOPLEFT", 1, 1)
T.check(anchoredTo(Minimap, container), "the game's move stands during combat")
T.leaveCombat()
T.check(anchoredTo(Minimap, holder), "back in Fettle's frame after combat")

-- Hidden: the whole game minimap goes, and comes back without a reload.
ns.SetWhich("map", "none")
T.eq(cluster:GetParent(), hidden, "the minimap is hidden")
T.check(not holder:IsShown(), "and Fettle's frame")
T.check(not Minimap:IsVisible(), "nothing shows")
local printed = #W.printed
ns.SetWhich("map", "fettle")
T.eq(cluster:GetParent(), UIParent, "back")
T.check(anchoredTo(Minimap, holder), "in Fettle's frame")
T.eq(#W.printed, printed, "no reload needed, so no reload note")

---------------------------------------------------------------------------
-- The game's pieces: Fettle's, the game's, both or hidden
---------------------------------------------------------------------------
local zoneButton = cluster.ZoneTextButton
T.eq(zoneButton:GetParent(), hidden, "the game's zone name hidden by default")
T.eq(cluster.Tracking:GetParent(), hidden, "tracking")
T.eq(cluster.IndicatorFrame.MailFrame:GetParent(), hidden, "mail")
T.eq(cluster.InstanceDifficulty:GetParent(), hidden, "difficulty")
T.eq(Minimap.ZoomIn:GetParent(), hidden, "zoom in")
T.eq(Minimap.ZoomOut:GetParent(), hidden, "zoom out")
T.eq(compass:GetParent(), hidden, "the round compass border")
T.eq(_G.GameTimeFrame:GetParent(), hidden, "the calendar")
T.eq(_G.ExpansionLandingPageMinimapButton:GetParent(), Minimap, "the expansion button stays the game's")
T.eq(compartment:GetParent(), cluster, "the addon menu is never reparented")
local Info = ns.Info
T.check(Info.zone:IsShown() and Info.zone.text == "Elwynn Forest", "Fettle's zone name")

ns.SetWhich("zone", "both")
T.eq(zoneButton:GetParent(), cluster, "both: the game's is back")
T.check(Info.zone:IsShown(), "and Fettle's shows")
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
ns.SetWhich("zone", "fettle")
-- In combat, the game's pieces wait.
T.enterCombat()
ns.SetWhich("tracking", "game")
T.eq(cluster.Tracking:GetParent(), hidden, "not shown in combat")
T.leaveCombat()
T.eq(cluster.Tracking:GetParent(), cluster, "shown after combat")
ns.SetWhich("tracking", "fettle")
-- A piece Fettle has no version of: the game's or hidden.
ns.SetWhich("landing", "none")
T.eq(_G.ExpansionLandingPageMinimapButton:GetParent(), hidden, "expansion button hidden")
ns.SetWhich("landing", "game")
T.eq(_G.ExpansionLandingPageMinimapButton:GetParent(), Minimap, "and back")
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
T.check(not Info.clock:IsShown() and not Info.ClockRunning(), "the game's clock only: Fettle's stops")
T.eq(clockButton:GetParent(), cluster, "and the game's shows")
ns.SetWhich("clock", "fettle")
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
Info.overlay:Show()
T.check(Info.CoordsRunning() and Info.ClockRunning(), "and start when it shows")
T.eq(Info.coords.text, "10.0, 10.0", "updated at once")
db.coords.enabled = false
ns.Apply()
T.check(not Info.CoordsRunning() and not Info.coords:IsShown(), "coordinates off: no timer")
db.coords.enabled = true
ns.Apply()

---------------------------------------------------------------------------
-- Calendar, tracking, mail, zoom
---------------------------------------------------------------------------
T.eq(Info.calendar.text.text, "24", "calendar shows today's date")
T.check(Info.calendar.edge[1].color[1] == select(1, host:Color("line2")), "no invitation: plain")
invites = 2
T.fire("CALENDAR_UPDATE_PENDING_INVITES")
T.check(Info.calendar.edge[1].color[1] == select(1, host:Color("accent")), "an invitation lights it up")
Info.calendar:Click()
T.eq(calendarOpened, 1, "click opens the calendar")

T.check(Info.tracking:IsShown(), "tracking button")
T.eq(Info.tracking.icon.texture, "herbs", "showing what is tracked")
Info.tracking:Click()
local herbs = T.menuEntry("Find Herbs")
T.check(herbs and herbs.kind == "checkbox" and herbs.isOn(), "the menu lists tracking, ticked as it is")
T.check(not T.menuEntry("Find Minerals").isOn(), "and unticked")
T.menuEntry("Find Minerals").click()
T.eq(trackingSets[1], 2, "ticking sets that tracking")
T.check(tracking[2].active, "now on")

T.check(not Info.mail:IsShown(), "no mail, no letter")
mail = true
T.fire("UPDATE_PENDING_MAIL")
T.check(Info.mail:IsShown(), "new mail shows a letter")
T.hover(Info.mail)
T.check(T.tooltip:Text():find("From Bob", 1, true) and T.tooltip:Text():find("From Alice", 1, true), "tooltip names the senders")
mail = Secret.new(true)
T.fire("UPDATE_PENDING_MAIL")
T.check(not Info.mail:IsShown(), "a secret answer isn't read")
mail = false
T.fire("UPDATE_PENDING_MAIL")

T.eq(Minimap.mouseWheel, true, "the map takes the mouse wheel for Fettle's zoom")
Minimap.scripts.OnMouseWheel(Minimap, 1)
T.eq(Minimap.zoom, 1, "wheel up zooms in")
for _ = 1, 10 do Minimap.scripts.OnMouseWheel(Minimap, 1) end
T.eq(Minimap.zoom, 5, "no further than the last level")
for _ = 1, 10 do Minimap.scripts.OnMouseWheel(Minimap, -1) end
T.eq(Minimap.zoom, 0, "and out to the first")
ns.SetWhich("zoom", "game")
T.eq(Minimap.mouseWheel, false, "the game's zoom: the wheel is the camera's again")
Minimap.scripts.OnMouseWheel(Minimap, 1)
T.eq(Minimap.zoom, 0, "and Fettle doesn't zoom")
T.eq(Minimap.ZoomIn:GetParent(), Minimap, "the game's buttons are back")
ns.SetWhich("zoom", "fettle")

---------------------------------------------------------------------------
-- The addon button drawer
---------------------------------------------------------------------------
local Drawer = ns.Drawer
local panel = Drawer.panel
T.eq(foo:GetParent(), panel, "an addon's button moved into the drawer")
T.eq(bar:GetParent(), panel, "and another")
T.eq(other:GetParent(), Minimap, "a button that isn't LibDBIcon's stays")
T.eq(Minimap.ZoomIn:GetParent(), hidden, "the game's frames are never collected (only hidden by their choice)")
T.eq(_G.ExpansionLandingPageMinimapButton:GetParent(), Minimap, "the game's button stays on the minimap")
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
keepOut.set("LibDBIcon10_Foo")
T.eq(foo:GetParent(), Minimap, "kept on the minimap")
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
ns.SetWhich("compartment", "none")
T.eq(compartment:GetParent(), hidden, "hidden")
ns.SetWhich("compartment", "fettle")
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
T.eq(tabs, 4, "four tabs")
T.eq(table.concat(choices, ","), "Border,Zoom,Zone name,Instance difficulty,Clock,Calendar,Tracking,New mail",
    "every piece Fettle has a version of has the four choices")
T.eq(entry("Minimap shown").choices, F.Which.NO_BOTH, "the map: Fettle's, the game's or hidden")
T.eq(entry("Addon menu").choices, F.Which.NO_BOTH, "the addon menu too")
T.eq(entry("Expansion button").choices, F.Which.GAME_ONLY, "a game-only piece: shown or hidden")
T.eq(entry("World map button").choices, F.Which.GAME_ONLY, "the world map button too")
entry("Zone name").set("none")
T.eq(zoneButton:GetParent(), hidden, "the page's choice hides the game's")
T.eq(entry("Zone name").get(), "none", "and reads back")
entry("Zone name").set("fettle")
entry("Minimap shown").set("game")
T.check(not holder:IsShown(), "the page's map choice applies")
entry("Minimap shown").set("fettle")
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
T.saveVariables("FettleDB")
local saved = W.sv.FettleDB.profiles.Default.Minimap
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
T.addon("Fettle_Minimap")
F = T.loadAddon("Fettle", { modulesOn = true })
T.login()
T.eq(F.Modules.state.Minimap.status, "loaded", "loads on a client without most minimap pieces")
T.eq(_G.GetMinimapShape, gameShape, "the game's own GetMinimapShape is left alone")
ns = T.world.addons.Fettle_Minimap.ns
T.check(anchoredTo(bare, ns.Map.holder), "the map still moves into Fettle's frame")
T.check(not ns.Info.tracking:IsShown(), "no tracking calls: no tracking button")
T.eq(ns.Info.coords.text, "", "no map position: no coordinates")
ns.SetWhich("map", "none")
T.check(true, "hiding a minimap the client has no cluster for doesn't error")

T.done("minimap_module")
