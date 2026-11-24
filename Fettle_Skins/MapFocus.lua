-- Fettle_Skins: one quest on the world map (roadmap R4.11). While a quest
-- is highlighted in the map's quest log (the mouse over its line) or
-- focused there (its details open), every map icon that isn't that
-- quest's fades out; when the highlight ends, each comes back exactly as
-- it was. A setting of the world map's tab, on by default; it works
-- whether the map's theme is on or off.
--
-- From the live 12.x source (Gethe/wow-ui-source, live; the forever
-- branch has the same calls):
--   - QuestMapLogTitleButton_OnEnter and _OnLeave (Blizzard_UIPanels_Game/
--     Mainline/QuestMapFrame.lua) call QuestMapFrame:GetParent():
--     SetHighlightedQuestID(questID) and ClearHighlightedQuestID();
--     QuestMapFrame_ShowQuestDetails calls SetFocusedQuestID(questID) and
--     QuestMapFrame_CloseQuestDetails (also run by QuestMapFrame_OnHide,
--     so when the map closes) ClearFocusedQuestID. All four are
--     WorldMapMixin methods (Blizzard_WorldMap.lua), copied onto
--     WorldMapFrame and called through it, each a TriggerEvent on the
--     map's own callback registry. Fettle post-hooks the four on
--     WorldMapFrame (hooksecurefunc), so its hook runs after the game's
--     data providers have answered the same event (QuestDataProvider
--     refreshes its pins on SetFocusedQuestID, QuestBlobDataProvider
--     draws the quest's area).
--   - Pins live in WorldMapFrame.pinPools, one pool per template
--     (MapCanvasMixin:AcquirePin, Blizzard_MapCanvas.lua), and other
--     addons' pins too: HereBeDragons-Pins (Questie, GatherLite and the
--     rest) puts its pool there, keyed by its own template name, and
--     acquires through WorldMapFrame:AcquirePin. Fettle reads the pools
--     (EnumerateActive) and never writes them.
--   - Pins are made again on refreshes: MapCanvasMixin:SetMapID calls
--     self:OnMapChanged() (every data provider's RefreshAllData), OnShow
--     goes through RefreshAll and self:RefreshAllDataProviders, and a
--     provider may acquire a pin on its own at any time (an event). The
--     first two are post-hooked on WorldMapFrame and look again at once;
--     a pin acquired any other way is looked at once on the next frame
--     (C_Timer.After(0), one per frame however many pins came): a data
--     provider sets a pooled pin's quest after AcquirePin returns
--     (QuestDataProviderMixin:AddQuest: AcquirePin, then SetQuestID).
--   - MapCanvasPinMixin:ApplyCurrentAlpha, run for every pin from the
--     map's OnCanvasScaleChanged when you zoom, sets the alpha of pins
--     that fade with the zoom. OnCanvasScaleChanged is post-hooked too: a
--     faded pin the game gave an alpha again is faded again, and the
--     game's new alpha is the one given back. A smooth zoom calls it on
--     every frame of the animation, so while a quest is highlighted
--     each of those frames looks at every pin (only then).
--   - Moving down the quest log crosses headers, gaps and the POI
--     buttons, which fire the line's OnLeave before the next line's
--     OnEnter. So a highlight ends only 0.1 s after
--     ClearHighlightedQuestID with no new SetHighlightedQuestID; the
--     icons don't flicker back in between.
--   - A pin given back whose alpha is no longer 0 had it set by the
--     game since (a pooled pin acquired again, a zoom): that alpha
--     stands, and Fettle's record is dropped.
--
-- What shows while a quest is highlighted: the quest's own pins (any pin
-- whose questID is the quest: its POI button, its waypoint, a world
-- quest or bonus objective pin), Questie's icons for it, and the map's
-- own layers (KEEP below: explored areas, the zone highlight, fog of war,
-- the player arrow and party members, the quest area blob, your corpse).
-- Everything else in the pools fades: other quests, flight points,
-- vignettes, dig sites, area POIs, other addons' pins. The map's
-- overlay frames (navigation, buttons, the quest log) are not pins and
-- are never touched.
--
-- Questie: an HBD pin holds Questie's icon frame (pin.icon, set in HBD's
-- worldmapProviderPin:OnAcquired), a frame named QuestieFrame<n> whose
-- data.Id is the quest (QuestieMap:DrawWorldIcon; townsfolk and other
-- manual icons have isManualIcon and an NPC or object id instead). All
-- read defensively: anything missing or of another shape means "not
-- that quest", so with Questie gone or changed its icons just fade with
-- the rest.
--
-- Taint rules: only SetAlpha on pins, never Show, Hide or a field; a pin
-- that is protected at all (IsProtected: secure itself or holding a
-- secure frame) is never touched; the alpha given back is kept in
-- Fettle's own weak-keyed table; quest IDs and alphas are checked for
-- secret values before any comparison. No OnUpdate: work happens only
-- when the highlight changes and when pins are made or zoomed while a
-- quest is highlighted. The hooks cost one test while nothing is
-- highlighted, and queue no timer.

local _, ns = ...
local host = ns.host

local readable = ns.readable
local number = Fettle.Secret.Number

local Focus = {}
ns.MapFocus = Focus

-- The map's own layers: shown whatever is highlighted.
local KEEP = {
    MapExplorationPinTemplate = true, -- the explored map art
    MapHighlightPinTemplate = true, -- the zone under the cursor
    FogOfWarPinTemplate = true,
    GroupMembersPinTemplate = true, -- the player arrow and the party
    QuestBlobPinTemplate = true, -- draws the highlighted quest's area
    CorpsePinTemplate = true,
    DeathReleasePinTemplate = true,
}
Focus.KEEP = KEEP

local hidden = setmetatable({}, { __mode = "k" }) -- [pin] = the alpha to give back
local hover, focused -- quest IDs: the highlighted line, the focused quest
local enabled = false -- the setting
local hooked = false
local waiting = false -- a look on the next frame is queued
local clearing = false -- a highlight end is waiting out the delay
local timers = 0 -- delay timers still to fire
-- Moving down the quest log crosses headers, gaps and the POI buttons,
-- each firing the line's OnLeave before the next line's OnEnter: the
-- highlight ends only after this long with no new one.
local CLEAR_DELAY = 0.1
Focus.hidden = hidden -- (tests)
Focus.passes = 0 -- looks at the pins so far (tests: the idle cost)
Focus.CLEAR_DELAY = CLEAR_DELAY

local function theMap()
    local map = _G.WorldMapFrame
    if type(map) == "table" and type(map.pinPools) == "table" then return map end
end

-- A quest ID we may compare, or nil.
local function questID(v)
    v = number(v)
    if v and v > 0 then return v end
end

-- The quest whose icons show now, or nil.
local function current()
    if not enabled then return nil end
    return hover or focused
end
Focus.Current = current

-- Protected at all: never touched.
local function protected(pin)
    if type(pin.IsProtected) ~= "function" then return true end
    local ok, any = pcall(pin.IsProtected, pin)
    return not ok or any and true or false
end

-- Questie's quest on an HBD pin, or nil.
local function questieQuest(pin)
    local icon = pin.icon
    if type(icon) ~= "table" or type(icon.GetName) ~= "function" then return nil end
    local ok, name = pcall(icon.GetName, icon)
    if not (ok and readable(name) and type(name) == "string" and name:find("^QuestieFrame")) then return nil end
    if icon.isManualIcon then return nil end
    local data = icon.data
    if type(data) ~= "table" then return nil end
    return questID(data.Id)
end

-- The quest a pin belongs to, or nil.
local function pinQuest(template, pin)
    local id = questID(pin.questID)
    if id then return id end
    if type(template) == "string" and template:find("^HereBeDragons") then return questieQuest(pin) end
end
Focus.PinQuest = pinQuest -- (tests)

local function wanted(template, pin, quest)
    if KEEP[template] then return true end
    return pinQuest(template, pin) == quest
end

local changed -- (below)
local KEY = "skin.worldmap.focus"

-- Give one faded pin its alpha back. A pin whose alpha is no longer 0
-- had it set by the game since (a pooled pin acquired again, a zoom):
-- that alpha stands, and the record is dropped. A pin protected in
-- combat waits for the combat queue, which looks again (changed).
local function giveBack(pin)
    local alpha = hidden[pin]
    if alpha == nil then return end
    if protected(pin) and InCombatLockdown() then
        host:RunOutOfCombat(changed, KEY)
        return
    end
    hidden[pin] = nil
    local now = number(pin:GetAlpha())
    if now ~= nil and now ~= 0 then return end
    pin:SetAlpha(alpha)
end

-- Fade one pin; a pin the game gave an alpha again since is faded again,
-- and that alpha is the one given back.
local function fade(pin)
    if protected(pin) then return end
    local alpha = number(pin:GetAlpha())
    if alpha == nil then return end -- secret or odd: left alone
    if hidden[pin] ~= nil and alpha == 0 then return end
    hidden[pin] = alpha
    pin:SetAlpha(0)
end

local function visit(template, pin, quest)
    if type(pin) ~= "table" or type(pin.SetAlpha) ~= "function" then return end
    if wanted(template, pin, quest) then giveBack(pin) else fade(pin) end
end

-- Every faded pin back, active or back in its pool.
local function restore()
    for pin in pairs(hidden) do giveBack(pin) end
end
Focus.Restore = restore

-- Look at every active pin.
local function apply()
    waiting = false
    Focus.passes = Focus.passes + 1
    local quest = current()
    if not quest then
        restore()
        return
    end
    local map = theMap()
    if not map then return end
    for template, pool in pairs(map.pinPools) do
        if type(pool) == "table" and type(pool.EnumerateActive) == "function" then
            local ok, iter, state, start = pcall(pool.EnumerateActive, pool)
            if ok and type(iter) == "function" then
                for pin in iter, state, start do
                    ns.safe(visit, template, pin, quest)
                end
            end
        end
    end
end
Focus.Apply = apply

local function applySafe() ns.safe(apply) end

-- A pin acquired: one look on the next frame, however many came.
local function later()
    if waiting or not current() then return end
    waiting = true
    C_Timer.After(0, applySafe)
end

-- A refresh or zoom: look now.
local function now()
    if current() then apply() end
end

-- The highlight changed.
changed = function()
    if current() then apply() else restore() end
end

-- The delayed end of a highlight (one function for every hover: no
-- closure each time). Timers of the same delay fire in order, so only the
-- last one queued ends it; a new highlight in between cancelled it.
local function clearDue()
    timers = timers - 1
    if timers > 0 or not clearing then return end
    clearing = false
    hover = nil
    changed()
end
local function clearDueSafe() ns.safe(clearDue) end

local function hook(map)
    if hooked then return end
    hooked = true
    local function on(method, fn)
        if type(map[method]) == "function" then
            hooksecurefunc(map, method, function(...) ns.safe(fn, ...) end)
        end
    end
    on("SetHighlightedQuestID", function(_, id)
        clearing = false
        hover = questID(id)
        changed()
    end)
    on("ClearHighlightedQuestID", function()
        if hover == nil then return end
        if not enabled then
            hover = nil
            return
        end
        clearing = true
        timers = timers + 1
        C_Timer.After(CLEAR_DELAY, clearDueSafe)
    end)
    on("SetFocusedQuestID", function(_, id)
        focused = questID(id)
        changed()
    end)
    on("ClearFocusedQuestID", function()
        focused = nil
        changed()
    end)
    on("OnMapChanged", now)
    on("RefreshAllDataProviders", now)
    on("OnCanvasScaleChanged", now)
    on("AcquirePin", later)
    -- The map closed: nothing stays highlighted (the quest log's own
    -- OnHide clears the focus; a line's OnLeave the highlight).
    if EventRegistry and EventRegistry.RegisterCallback then
        EventRegistry:RegisterCallback("WorldMapOnHide", function()
            ns.safe(function()
                hover, focused, clearing = nil, nil, false
                restore()
            end)
        end, Focus)
    end
end

-- From the world map skin's Sync (out of combat, map loaded): the
-- setting on or off.
function Focus.Sync(settings)
    local map = theMap()
    if not map then return end
    local on = type(settings) == "table" and settings.questFocus == true
    if on then hook(map) end
    if on == enabled then return end
    enabled = on
    changed()
end
