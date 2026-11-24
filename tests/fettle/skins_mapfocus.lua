-- Skins (roadmap R4.11): one quest on the world map. While a quest is
-- highlighted in the map's quest log (pointed at, or its details open),
-- every map pin that isn't that quest's fades out (alpha 0), and comes
-- back exactly as it was after. The mock map follows the live 12.x
-- source (T.installWorldMap: the pin pools, AcquirePin, and the four
-- WorldMapMixin calls QuestMapFrame.lua makes). Covered: the quest's own
-- pins, the map's own layers and Questie's icons for it kept, Questie's
-- icons for other quests and its townsfolk faded; everything back after;
-- pins acquired, released and re-acquired, and zoomed, during the
-- highlight; the focus and the highlight together; the map closing; the
-- setting off; protected pins never touched, in combat or out; secret
-- values; no fields written on the game's frames and only secure hooks.
local T = dofile("tests/lib/wow.lua")
local W, F, ns, host, Focus, map, made, page

local hooked, hookCount

local function world(opts)
    opts = opts or {}
    T.reset()
    T.settingsStub()
    T.installTooltip()
    hooked, hookCount = T.trackHooks()
    W = T.world
    T.implicitProtection = true
    W.mapID, W.mapPos = 1429, { 0.4231, 0.6512 }
    if opts.settings then
        W.sv.FettleDB = { profiles = { Default = { Skins = { worldmap = opts.settings } } } }
    end
    map = T.installWorldMap(opts)
    made = T.worldmap
    T.addon("Fettle_Options")
    T.addon("Fettle_Skins")
    F = T.loadAddon("Fettle", { modulesOn = true })
    ns = W.addons.Fettle_Skins.ns
    host = ns.host
    T.login()
    T.strictFrames = true
    Focus = ns.MapFocus
    page = F.settingsPages.Skins
end

local function set(key, value)
    host:GetDB().worldmap[key] = value
    page.onChange(host, "worldmap." .. key, value)
end
local function fieldsWritten() return T.fieldsWritten(made.frames, made.keys, hooked) end
local function nextFrame() T.advance(0) end
-- A line's OnLeave, and the delay after it with no new line.
local function pointOff()
    made.pointOff()
    T.advance(Focus.CLEAR_DELAY)
end

-- Questie's icon frame, as QuestieMap:DrawWorldIcon makes it (a frame of
-- Questie's, QuestieFrame<n>, with data.Id the quest), on its HBD pin.
local questieN = 0
local function questieIcon(data, manual)
    questieN = questieN + 1
    local icon = T.newObject("Button", "QuestieFrame" .. questieN)
    icon.data = data
    icon.isManualIcon = manual
    return icon
end
local HBD = "HereBeDragonsPins-Questie-WorldMapPin"

---------------------------------------------------------------------------
world()
T.check(Focus ~= nil, "the quest focus is part of the world map's tab")
T.eq(host:GetDB().worldmap.questFocus, true, "on by default")
ToggleWorldMap()

-- The map's pins, as its data providers and other addons make them.
local QUEST, OTHER = 1001, 2002
local own = made.addPin("QuestPinTemplate", { questID = QUEST })
local other = made.addPin("QuestPinTemplate", { questID = OTHER })
local flight = made.addPin("FlightPointPinTemplate")
local vignette = made.addPin("VignettePinTemplate")
local dig = made.addPin("DigSitePinTemplate")
local poi = made.addPin("AreaPOIPinTemplate")
local zoomer = made.addPin("AreaPOIPinTemplate", { zoomAlpha = 0.6 })
zoomer:SetAlpha(0.6)
local arrow = made.addPin("GroupMembersPinTemplate")
local explored = made.addPin("MapExplorationPinTemplate")
local blob = made.addPin("QuestBlobPinTemplate")
local qOwn = made.addPin(HBD, { icon = questieIcon({ Id = QUEST, Icon = 1 }) })
local qOther = made.addPin(HBD, { icon = questieIcon({ Id = OTHER, Icon = 1 }) })
-- A townsfolk icon whose NPC id happens to be the quest's number.
local qTown = made.addPin(HBD, { icon = questieIcon({ Id = QUEST, id = QUEST }, true) })
-- GatherLite (HBD too, its own icon frames, data of another shape).
local gather = made.addPin("HereBeDragonsPins-GatherLite-WorldMapPin",
    { icon = (function() local g = T.newObject("Frame", "GatherLiteNode1"); g.data = { Id = QUEST } return g end)() })
-- Another addon's pin with a broken icon.
local odd = made.addPin("HereBeDragonsPinsTemplate", { icon = { data = "nonsense" } })
local secure = made.pin
local others = { other = other, flight = flight, vignette = vignette, dig = dig, poi = poi, zoomer = zoomer,
    qOther = qOther, qTown = qTown, gather = gather, odd = odd }
local kept = { own = own, arrow = arrow, explored = explored, blob = blob, qOwn = qOwn }
nextFrame()
for name, p in pairs(others) do T.eq(p.alpha, name == "zoomer" and 0.6 or 1, "nothing highlighted: " .. name .. " shows") end
T.eq(next(Focus.hidden), nil, "and nothing is faded")

T.eq(Focus.PinQuest(HBD, qOwn), QUEST, "Questie's icon knows its quest (data.Id)")
T.eq(Focus.PinQuest(HBD, qTown), nil, "a townsfolk icon has no quest")
T.eq(Focus.PinQuest("HereBeDragonsPins-GatherLite-WorldMapPin", gather), nil, "another addon's icon frame isn't Questie's")

---------------------------------------------------------------------------
-- Pointing at a quest in the log
---------------------------------------------------------------------------
made.pointAt(QUEST)
for name, p in pairs(others) do T.eq(p.alpha, 0, "a quest pointed at: " .. name .. " fades") end
for name, p in pairs(kept) do T.eq(p.alpha, 1, "and " .. name .. " stays") end
T.eq(secure.alpha, 1, "the secure pin is never touched")
T.eq(Focus.hidden[secure], nil, "or remembered")
T.check(flight:IsShown() and other:IsShown(), "faded, not hidden: the pools keep their own shown state")
T.eq(#W.secureCalls, 0, "no protected calls")

pointOff()
for name, p in pairs(others) do T.eq(p.alpha, name == "zoomer" and 0.6 or 1, "pointed off: " .. name .. " back as it was") end
T.eq(next(Focus.hidden), nil, "nothing left faded")

---------------------------------------------------------------------------
-- Pins made during the highlight
---------------------------------------------------------------------------
made.pointAt(QUEST)
local late = made.addPin("VignettePinTemplate")
T.eq(late.alpha, 1, "a pin acquired during the highlight shows until the next frame")
nextFrame()
T.eq(late.alpha, 0, "then fades")
-- A pooled pin re-acquired for the quest: AcquirePin runs before the
-- provider gives it its quest, so the look on the next frame sees it.
made.removePin(other)
T.check(not other:IsShown(), "a faded pin goes back to its pool")
local again = made.addPin("QuestPinTemplate", { questID = QUEST })
T.eq(again, other, "the pool hands the same pin out again, now for the quest")
nextFrame()
T.eq(again.alpha, 1, "and it shows: it is the quest's now")
T.eq(Focus.hidden[again], nil, "and is no longer remembered as faded")
-- Released while faded, not acquired again: given back on restore.
made.removePin(vignette)
-- Many pins in one refresh: one look on the next frame.
local timersBefore = #W.timers
for _ = 1, 20 do made.addPin("DigSitePinTemplate") end
T.eq(#W.timers - timersBefore, 1, "twenty pins acquired, one look queued")
nextFrame()
for p in map.pinPools.DigSitePinTemplate:EnumerateActive() do T.eq(p.alpha, 0, "each faded") end

-- Zooming: the game gives zoom-faded pins an alpha again.
made.zoom()
T.eq(zoomer.alpha, 0, "zoomed: a pin the game re-faded is faded again at once")
zoomer.zoomAlpha = 0.3
made.zoom()
pointOff()
T.eq(zoomer.alpha, 0.3, "and gets the game's new alpha back, not the old one")
T.eq(vignette.alpha, 1, "a pin back in its pool gets its alpha back too")
T.eq(late.alpha, 1, "a pin made during the highlight comes back")
for p in map.pinPools.DigSitePinTemplate:EnumerateActive() do T.eq(p.alpha, 1, "every one") end
T.eq(next(Focus.hidden), nil, "nothing left faded")

-- A refresh during the highlight (a new map) looks at once.
made.pointAt(QUEST)
local fresh
map.RefreshAllDataProviders = function() fresh = made.addPin("FlightPointPinTemplate") end
made.openQuest(QUEST, 1430)
T.eq(fresh.alpha, 0, "pins made by a map change fade at once, with no frame showing them")
map.RefreshAllDataProviders = function() end

---------------------------------------------------------------------------
-- The focus (details open) and the highlight together
---------------------------------------------------------------------------
pointOff()
T.eq(flight.alpha, 0, "details open: still only the quest's pins")
T.eq(own.alpha, 1, "with the quest's")
made.pointAt(OTHER)
T.eq(own.alpha, 0, "pointing at another quest shows that one instead")
T.eq(other.alpha, 0, "(the old quest-pin, now the first quest's, fades)")
T.eq(qOther.alpha, 1, "and Questie's icon for it")
pointOff()
T.eq(own.alpha, 1, "pointed off: back to the focused quest")
T.eq(qOther.alpha, 0, "and the other's icons fade again")
made.closeQuest()
for name, p in pairs(others) do
    local want = name == "zoomer" and 0.3 or 1
    T.eq(p.alpha, want, "details closed: " .. name .. " back")
end

-- Closing the map ends it (the quest log's OnHide clears the focus).
made.openQuest(QUEST)
T.eq(flight.alpha, 0, "focused")
map.QuestLog.shown = true
ToggleWorldMap()
T.eq(flight.alpha, 1, "the map closed: everything back")
T.eq(Focus.Current(), nil, "nothing highlighted")
-- Even when the log wasn't shown, the map's own hide event clears it.
map.QuestLog.shown = false
ToggleWorldMap()
made.pointAt(QUEST)
T.eq(flight.alpha, 0, "pointed at")
ToggleWorldMap()
T.eq(flight.alpha, 1, "map closed: back (WorldMapOnHide)")
ToggleWorldMap()

---------------------------------------------------------------------------
-- The setting
---------------------------------------------------------------------------
local found
for _, e in ipairs(page.options) do
    if e.key == "worldmap.questFocus" then found = e end
end
T.check(found and found.type == "toggle", "a switch on the world map's tab")
T.check(found and not found.enabledWhen, "that works with the map's theme off too")
made.pointAt(QUEST)
T.eq(flight.alpha, 0, "pointed at")
set("questFocus", false)
T.eq(flight.alpha, 1, "switched off while a quest is highlighted: everything back at once")
pointOff()
made.pointAt(QUEST)
T.eq(flight.alpha, 1, "switched off: pointing at a quest changes nothing")
local timersOff, passesOff = #W.timers, Focus.passes
made.addPin("VignettePinTemplate")
made.zoom()
T.eq(#W.timers, timersOff, "switched off: acquiring pins queues no timer")
T.eq(Focus.passes, passesOff, "and a zoom looks at no pin")
nextFrame()
T.eq(next(Focus.hidden), nil, "and nothing is faded")
set("questFocus", true)
T.eq(flight.alpha, 0, "switched on with the quest still pointed at: it applies at once")
pointOff()
T.eq(flight.alpha, 1, "and ends")
-- Theme off: the focus still works.
set("enabled", false)
made.pointAt(QUEST)
T.eq(flight.alpha, 0, "with the map's theme off too")
pointOff()
set("enabled", true)

---------------------------------------------------------------------------
-- Protected pins, combat and secret values
---------------------------------------------------------------------------
-- A pin that holds a secure frame is protected (implicitly): left alone.
local holder = made.addPin("ScenarioPinTemplate")
local secureChild = T.newObject("Button", nil, holder)
secureChild.protected = true
T.enterCombat()
made.pointAt(QUEST)
T.eq(holder.alpha, 1, "in combat, a pin holding a secure frame isn't faded")
T.eq(Focus.hidden[holder], nil, "or remembered")
T.eq(secure.alpha, 1, "nor the secure pin")
T.eq(flight.alpha, 0, "plain pins fade in combat (alpha on a frame that isn't protected)")
pointOff()
T.eq(flight.alpha, 1, "and come back in combat")
T.leaveCombat()
T.eq(#W.secureCalls, 0, "no protected calls")

-- A pin faded, then made protected (a secure frame put in it), in combat:
-- given back once combat ends.
made.pointAt(QUEST)
local turned = poi
T.eq(turned.alpha, 0, "faded")
local lock = T.newObject("Button", nil, turned)
lock.protected = true
T.enterCombat()
pointOff()
T.eq(turned.alpha, 0, "protected now, in combat: not touched")
T.leaveCombat()
T.eq(turned.alpha, 1, "given back when combat ends")
lock:SetParent(UIParent)

-- Secret values are never compared.
local S = dofile("tests/lib/secret.lua")
local secretQuest = made.addPin("QuestPinTemplate", { questID = S.new(QUEST) })
made.pointAt(QUEST)
T.eq(secretQuest.alpha, 0, "a pin with a secret quest ID isn't taken for the quest")
pointOff()
made.pointAt(S.new(QUEST))
T.eq(flight.alpha, 1, "a secret quest pointed at: nothing fades")
pointOff()
local secretAlpha = made.addPin("VignettePinTemplate")
secretAlpha.secretAspects.Alpha = true
made.pointAt(QUEST)
T.eq(secretAlpha.alpha, 1, "a pin whose alpha is secret is left alone")
pointOff()

---------------------------------------------------------------------------
-- Review follow-ups
---------------------------------------------------------------------------
-- Moving down the log: OnLeave, then the next line's OnEnter (headers,
-- gaps and POI buttons in between). No flicker.
made.pointAt(QUEST)
T.eq(flight.alpha, 0, "pointed at")
made.pointOff()
T.eq(flight.alpha, 0, "OnLeave: the icons stay faded for now")
T.advance(Focus.CLEAR_DELAY / 2)
made.pointAt(OTHER)
T.eq(flight.alpha, 0, "the next line within the delay: no icon came back in between")
T.eq(qOther.alpha, 1, "and that quest's icons show")
T.advance(Focus.CLEAR_DELAY * 2)
T.eq(Focus.Current(), OTHER, "the first OnLeave's timer doesn't end the new highlight")
T.eq(flight.alpha, 0, "still faded")
-- OnLeave, OnEnter, OnLeave: only the last OnLeave's timer ends it.
made.pointOff()
T.advance(Focus.CLEAR_DELAY / 2)
made.pointAt(OTHER)
made.pointOff()
T.advance(Focus.CLEAR_DELAY * 0.6)
T.eq(flight.alpha, 0, "an earlier OnLeave's timer doesn't end a later one early")
T.advance(Focus.CLEAR_DELAY * 0.6)
T.eq(flight.alpha, 1, "the last one does")
T.eq(Focus.Current(), nil, "nothing highlighted")

-- A pin the game gave a new alpha while faded keeps it.
made.pointAt(QUEST)
T.eq(flight.alpha, 0, "faded")
T.secure(function() flight:SetAlpha(0.4) end)
pointOff()
T.eq(flight.alpha, 0.4, "the game's 0.4 stands, not the old alpha")
T.eq(Focus.hidden[flight], nil, "and the record is dropped")
T.secure(function() flight:SetAlpha(1) end)

-- The combat guard in giving back: a faded pin made protected, then
-- wanted in combat, stays faded until combat ends.
made.pointAt(QUEST)
T.eq(qOther.alpha, 0, "the other quest's Questie icon faded")
local guard = T.newObject("Button", nil, qOther)
guard.protected = true
T.enterCombat()
made.pointAt(OTHER)
T.eq(qOther.alpha, 0, "wanted now, but protected in combat: not touched")
T.leaveCombat()
T.eq(qOther.alpha, 1, "given back when combat ends")
guard:SetParent(UIParent)
pointOff()

-- The after-combat look follows the highlight of the moment: a pin given
-- back in combat, then faded for another quest, stays faded after.
local held = T.newObject("Button", nil, poi)
held.protected = true
made.pointAt(QUEST)
T.eq(poi.alpha, 1, "a protected pin isn't faded")
held:SetParent(UIParent)
nextFrame()
made.addPin("VignettePinTemplate")
nextFrame()
T.eq(poi.alpha, 0, "plain again: faded on the next look")
held:SetParent(poi)
T.enterCombat()
pointOff()
T.eq(poi.alpha, 0, "pointed off in combat: the protected pin waits")
T.eq(flight.alpha, 1, "the others come back")
made.pointAt(OTHER)
T.eq(flight.alpha, 0, "another quest pointed at, still in combat")
T.leaveCombat()
T.eq(flight.alpha, 0, "combat ends: nothing comes back while that quest is highlighted")
T.eq(poi.alpha, 0, "nor the protected pin")
pointOff()
T.eq(poi.alpha, 1, "all back when the highlight ends")
T.eq(flight.alpha, 1, "every one")
held:SetParent(UIParent)

-- The idle cost: nothing highlighted, no timer and no look.
local timersIdle, passesIdle = #W.timers, Focus.passes
made.addPin("VignettePinTemplate")
made.addPin(HBD, { icon = questieIcon({ Id = QUEST }) })
made.zoom()
T.secure(map.RefreshAllDataProviders, map)
made.openQuest(nil, 1431)
T.eq(#W.timers, timersIdle, "nothing highlighted: acquiring pins queues no timer")
T.eq(Focus.passes, passesIdle, "and a refresh, map change or zoom looks at no pin")

---------------------------------------------------------------------------
-- Taint rules
---------------------------------------------------------------------------
T.eq(fieldsWritten(), "", "no fields written on the game's frames or pins")
for _, method in ipairs({ "SetHighlightedQuestID", "ClearHighlightedQuestID", "SetFocusedQuestID",
    "ClearFocusedQuestID", "AcquirePin", "OnMapChanged", "RefreshAllDataProviders", "OnCanvasScaleChanged" }) do
    T.eq(hookCount[map] and hookCount[map][method], 1, "one secure hook on WorldMapFrame:" .. method)
end
T.eq(#W.secureCalls, 0, "no protected calls")
T.check(not Focus.hidden[secure] and secure.alpha == 1, "the secure pin never touched")

-- The setting off from the start: no hooks at all.
world({ settings = { questFocus = false } })
T.eq(hookCount[map], nil, "off at login: nothing hooked on the map")
ToggleWorldMap()
local f2 = made.addPin("FlightPointPinTemplate")
made.pointAt(1)
T.eq(f2.alpha, 1, "and nothing fades")

-- No Questie, no HBD: Blizzard's pins still work.
world()
ToggleWorldMap()
local a = made.addPin("QuestPinTemplate", { questID = 7 })
local b = made.addPin("FlightPointPinTemplate")
made.pointAt(7)
T.eq(a.alpha .. "," .. b.alpha, "1,0", "without Questie: the quest's pin shows, the rest fade")
pointOff()
T.eq(b.alpha, 1, "and come back")

T.done("skins_mapfocus")
