-- The minimap's frame rate, latency and durability lines (roadmap 5.1):
-- each its own setting, off by default; frame rate and latency on a
-- once-a-second ticker only while the map shows and one of them is on;
-- durability on the game's durability event, blinking below a threshold.
local T = dofile("tests/lib/wow.lua")
local Secret = T.Secret
T.strictFrames = true
local W = T.world
T.installTooltip()
T.recordMenus()

local new = T.newObject
_G.MinimapCluster = new("Frame", "MinimapCluster", UIParent)
local Minimap = T.installMinimap()
Minimap.parent = MinimapCluster
MinimapCluster.children[#MinimapCluster.children + 1] = Minimap
_G.GetMinimapZoneText = function() return "Elwynn Forest" end
_G.GetInstanceInfo = function() return "Elwynn Forest", "none", 0, "", 0 end
_G.HasNewMail = function() return false end
_G.GetLatestThreeSenders = function() end

-- Gear: head 90%, chest 50%; a shirt has no durability.
W.durability = { [1] = { 90, 100 }, [5] = { 40, 80 } }
W.framerate, W.latency = 59.6, { 31, 87 }

-- Writing fields on the game's frames taints them.
local GAME = { MinimapCluster, Minimap }
local before = T.rememberFields(GAME)
local hooked = T.trackHooks()

T.addon("Fathom_Minimap")
local F = T.loadAddon("Fathom", { modulesOn = true })
T.login()
T.eq(F.Modules.state.Minimap.status, "loaded", "module loaded")
local ns = T.world.addons.Fathom_Minimap.ns
local host = ns.host
local db = host:GetDB()
local Info = ns.Info

local function timers()
    local n = 0
    for _, t in ipairs(W.timers) do if not t.cancelled and t.every == 1 then n = n + 1 end end
    return n
end
local function gearEvents() return Info.gearEvents.events.UPDATE_INVENTORY_DURABILITY == true end

---------------------------------------------------------------------------
-- Off by default: nothing shows, nothing runs, no event is heard
---------------------------------------------------------------------------
T.eq(db.stats.fps, false, "frame rate off by default")
T.eq(db.stats.latency, false, "latency off by default")
T.eq(db.stats.durability, false, "durability off by default")
T.eq(db.stats.warn, 20, "blinks below 20% by default")
T.eq(db.stats.latencyShow, "world", "world latency by default")
T.check(not Info.fps:IsShown() and not Info.latency:IsShown() and not Info.durability:IsShown(), "no line shows")
T.check(not Info.StatsRunning(), "no ticker")
T.eq(timers(), 0, "no once-a-second timer at all")
T.check(not gearEvents(), "the durability event isn't registered")

---------------------------------------------------------------------------
-- Frame rate and latency
---------------------------------------------------------------------------
db.stats.fps = true
ns.Apply()
T.check(Info.fps:IsShown(), "frame rate shows")
T.eq(Info.fps.text, "60 fps", "rounded frame rate, at once")
T.check(Info.StatsRunning(), "ticker runs while the map shows")
T.check(not Info.latency:IsShown(), "latency still off")
W.framerate = 30.2
T.advance(0.9)
T.eq(Info.fps.text, "60 fps", "not before a second")
T.advance(0.15)
T.eq(Info.fps.text, "30 fps", "once a second")
db.stats.latency = true
ns.Apply()
T.eq(timers(), 1, "one ticker for both")
T.eq(Info.latency.text, "87 ms", "world latency")
db.stats.latencyShow = "home"
ns.Apply()
T.eq(Info.latency.text, "31 ms", "home latency")
db.stats.latencyShow = "both"
ns.Apply()
T.eq(Info.latency.text, "31 / 87 ms", "both, home first")
W.latency = { 40, 120 }
T.advance(1)
T.eq(Info.latency.text, "40 / 120 ms", "updated by the ticker")
db.stats.latencyShow = "world"
ns.Apply()
-- Stacked down the left, frame rate first, no gap.
local fpsY, latY = Info.fps.points[1][5], Info.latency.points[1][5]
T.eq(Info.fps.points[1][1], "TOPLEFT", "on the left")
T.check(latY < fpsY, "latency under frame rate")

-- Unchanged values aren't set again.
local sets = 0
local realSet = Info.fps.SetText
Info.fps.SetText = function(self, t) sets = sets + 1 return realSet(self, t) end
T.advance(3)
T.eq(sets, 0, "the same frame rate isn't set again")
W.framerate = 45
T.advance(1)
T.eq(sets, 1, "a new one is")
Info.fps.SetText = nil

-- Secret or missing numbers: nothing, and no error.
W.statsSecret = true
T.enterCombat()
T.advance(1)
T.eq(Info.fps.text, "", "a secret frame rate isn't shown")
T.eq(Info.latency.text, "", "nor a secret latency")
T.leaveCombat()
W.statsSecret = nil
local realNet = _G.GetNetStats
_G.GetNetStats = function() error("not now") end
T.advance(1)
T.eq(Info.latency.text, "", "an error reading latency: nothing")
_G.GetNetStats = realNet
T.advance(1)
T.eq(Info.fps.text, "45 fps", "back")

-- Only while the map shows.
Info.overlay:Hide()
T.check(not Info.StatsRunning(), "ticker stops when the map hides")
T.eq(timers(), 0, "no timer left")
W.framerate = 20
T.advance(3)
T.eq(Info.fps.text, "45 fps", "no updates while hidden")
ns.Apply()
T.check(not Info.StatsRunning(), "settings applied while hidden don't start it")
Info.overlay:Show()
T.check(Info.StatsRunning(), "starts again when the map shows")
T.eq(Info.fps.text, "20 fps", "and updates at once")
-- Off: the ticker stops.
db.stats.fps, db.stats.latency = false, false
ns.Apply()
T.check(not Info.StatsRunning() and timers() == 0, "both off: no ticker")
T.check(not Info.fps:IsShown() and not Info.latency:IsShown(), "and no lines")
db.stats.latency = true
ns.Apply()
T.check(Info.StatsRunning(), "latency alone runs it")
T.eq(Info.latency.points[1][5], fpsY, "and takes the top place: no gap")
db.stats.latency = false
ns.Apply()

---------------------------------------------------------------------------
-- Durability
---------------------------------------------------------------------------
db.stats.durability = true
ns.Apply()
T.check(gearEvents(), "durability on: the event is registered")
T.check(Info.durability:IsShown(), "shows")
T.eq(Info.durability.text.text, "50%", "the lowest piece")
T.check(not Info.StatsRunning(), "durability needs no ticker")
T.eq(Info.durability.icon.texture, Info.REPAIR_FILE, "the repair icon (file without the atlas)")
T.eq(Info.durability.icon.texCoord[2], 0.28125, "the single-item half of the sheet")
T.check(not Info.Blinking(), "50% doesn't blink")
local r = Info.durability.text.textColor[1]
T.eq(r, (host:Color("text")), "plain colour")
-- Worn down.
W.durability[5] = { 12, 80 }
T.fire("UPDATE_INVENTORY_DURABILITY")
T.eq(Info.durability.text.text, "15%", "updated on the event")
T.check(Info.Blinking(), "below 20%: blinks")
T.eq(Info.durability.text.textColor[1], (host:Color("bad")), "and turns the warning colour")
local group = Info.blink
T.eq(group:GetLooping(), "BOUNCE", "an animation group that loops (no OnUpdate)")
-- The threshold is a setting.
db.stats.warn = 10
ns.Apply()
T.check(not Info.Blinking(), "threshold 10%: 15% doesn't blink")
db.stats.warn = 20
ns.Apply()
T.check(Info.Blinking(), "back at 20%")
-- Repaired.
W.durability[5] = { 80, 80 }
T.fire("UPDATE_INVENTORY_DURABILITY")
T.eq(Info.durability.text.text, "90%", "repaired")
T.check(not Info.Blinking(), "stops blinking")
-- Gear changed.
W.durability[1] = nil
T.fire("PLAYER_EQUIPMENT_CHANGED", 1)
T.eq(Info.durability.text.text, "100%", "a piece taken off")
-- No gear with durability: nothing.
W.durability = {}
T.fire("UPDATE_INVENTORY_DURABILITY")
T.check(not Info.durability:IsShown(), "no gear that wears: no line")
-- A secret durability is not read.
W.durability = { [5] = { 5, 80 } }
W.statsSecret = true
T.fire("UPDATE_INVENTORY_DURABILITY")
T.check(not Info.durability:IsShown() and not Info.Blinking(), "secret durability: nothing")
W.statsSecret = nil
T.fire("UPDATE_INVENTORY_DURABILITY")
T.eq(Info.durability.text.text, "6%", "readable again")
T.check(Info.Blinking(), "blinks")
-- Only while the map shows: hidden, the events are unregistered and
-- durability isn't read; showing it reads it again.
Info.overlay:Hide()
T.check(not gearEvents(), "map hidden: the durability event is unregistered")
T.check(not Info.gearEvents.events.PLAYER_EQUIPMENT_CHANGED, "and the gear event")
W.durability = { [5] = { 70, 80 } }
T.fire("UPDATE_INVENTORY_DURABILITY")
T.eq(Info.durability.text.text, "6%", "not read while hidden")
ns.Apply()
T.check(not gearEvents(), "settings applied while hidden don't register it")
Info.overlay:Show()
T.check(gearEvents(), "registered again when the map shows")
T.eq(Info.durability.text.text, "87%", "and read at once")
T.check(not Info.Blinking(), "above the threshold: no blink")
-- Off: hidden, quiet, no event.
db.stats.durability = false
ns.Apply()
T.check(not Info.durability:IsShown() and not Info.Blinking(), "off: hidden, not blinking")
T.check(not gearEvents(), "and the event is unregistered")

-- The atlas, where the client has it (the forever client's merchant frame).
_G.C_Texture = { GetAtlasInfo = function(name) if name == "SpellIcon-256x256-Repair" then return {} end end }
Info.SetRepairIcon()
T.eq(Info.durability.icon.atlas, "SpellIcon-256x256-Repair", "the game's repair atlas where the client has it")
T.eq(table.concat(Info.durability.icon.texCoord, ","), "0.25,0.5,0.125,0.375",
    "the atlas's own region of the sheet: no texture coordinates set after it")
_G.C_Texture = nil

-- Every font is set before its text.
for _, fs in ipairs({ Info.fps, Info.latency, Info.durability.text }) do
    T.check(fs.font ~= nil, "font set")
end
-- The frame text size reaches the lines.
db.stats.fps, db.stats.durability = true, true
W.durability = { [5] = { 40, 80 } }
ns.Apply()
F.Themes.SetFrameText(1.5)
T.eq(Info.fps.font[2], 15, "frame rate 10 -> 15")
T.eq(Info.durability.text.font[2], 15, "durability 10 -> 15")
F.Themes.SetFrameText(1)

-- A small map with big text: the lines never reach the drawer button and
-- the addon menu above it in the bottom left corner; the lowest that
-- would is left out.
local menu = new("Button", "AddonCompartmentFrame", MinimapCluster)
menu:SetSize(20, 20)
db.stats.fps, db.stats.latency, db.stats.durability = true, true, true
W.durability = { [5] = { 8, 80 } }
db.size = 120
ns.Apply()
F.Themes.SetFrameText(1.25)
local h = Info.overlay:GetHeight()
T.check(h > 0 and h <= 130, "a small map")
T.check(ns.Drawer.toggle:IsShown(), "the drawer button shows")
local reserved = Info.BottomReserved()
T.eq(reserved, 4 + math.ceil(18 * 1.25) + 4 + 20, "the corner: drawer button and addon menu")
local scale = 1.25
local step = math.ceil(12 * scale)
local lowest = 0
for _, f in ipairs({ Info.fps, Info.latency, Info.durability }) do
    if f:IsShown() then lowest = math.max(lowest, -f.points[1][5] + step) end
end
T.check(lowest > 0 and lowest <= h - reserved, "no line reaches the addon menu (" .. lowest .. " of " .. (h - reserved) .. ")")
T.check(Info.fps:IsShown(), "frame rate still shows (map " .. h .. ")")
T.check(not Info.durability:IsShown(), "durability, the lowest, is left out")
T.check(not Info.Blinking(), "and doesn't blink while left out")
F.Themes.SetFrameText(1)
T.check(Info.durability:IsShown() and Info.Blinking(), "back at 100%: shows and blinks")
db.size = 180
ns.Apply()

---------------------------------------------------------------------------
-- Fathom's minimap button, at its default angle, clear of the lines down
-- the top left and of the drawer button and addon menu in the bottom left
-- (at 165 degrees it sat on the frame rate and latency lines), on the
-- square map (the default) and the round one, at the default text size and
-- every map size from the default (180) to the largest (300). Below about
-- 160 the lines reach down to the button. In the map's own units from its
-- centre.
---------------------------------------------------------------------------
do
    local button = _G.FathomMinimapButton
    T.check(button ~= nil and button:IsShown(), "Fathom's minimap button is on the map")
    T.eq(F.DB.account.minimap.angle, F.MinimapButton.DEFAULT_ANGLE, "at its default angle")
    local function meet(a, b) return a[1] < b[3] and b[1] < a[3] and a[2] < b[4] and b[2] < a[4] end
    local step = 12
    for size = 180, 300, 10 do
    for _, shape in ipairs({ "square", "round" }) do
        shape = shape .. " " .. size
        db.size = size
        db.shape = shape:match("^%a+")
        db.stats.fps, db.stats.latency, db.stats.durability = true, true, true
        W.durability = { [5] = { 40, 80 } }
        ns.Apply()
        F.MinimapButton.Refresh()
        local w, h = Minimap:GetWidth(), Minimap:GetHeight()
        T.eq(w .. "x" .. h, size .. "x" .. size, shape .. ": the map at that size")
        local p = button.points[1]
        T.check(p[1] == "CENTER" and p[2] == Minimap and p[3] == "CENTER", shape .. ": the button on the map's centre")
        local bw, bh = button:GetWidth(), button:GetHeight()
        local b = { p[4] - bw / 2, p[5] - bh / 2, p[4] + bw / 2, p[5] + bh / 2 }
        local n = 0
        for _, f in ipairs({ Info.fps, Info.latency, Info.durability }) do
            T.check(f:IsShown(), shape .. ": every status line shows")
            local q = f.points[1]
            local fw = f.GetStringWidth and f:GetStringWidth() or f:GetWidth()
            local l, t = -w / 2 + q[4], h / 2 + q[5]
            local line = { l, t - step, l + math.max(fw, 1), t }
            n = n + 1
            T.check(not meet(b, line), ("%s: the button clear of status line %d (button %d,%d to %d,%d)"):format(shape, n,
                b[1], b[2], b[3], b[4]))
        end
        local corner = -h / 2 + Info.BottomReserved()
        T.check(b[2] > corner, shape .. ": the button clear of the drawer button and addon menu")
    end
    end
    db.shape, db.size = "square", 180
    W.durability = { [5] = { 8, 80 } }
    ns.Apply()
end

---------------------------------------------------------------------------
-- Settings page
---------------------------------------------------------------------------
local page = F.settingsPages.Minimap
local function entry(label)
    for _, e in ipairs(page.options) do if e.label == label then return e end end
end
T.check(entry("Frame rate") and entry("Frame rate").key == "stats.fps", "frame rate toggle")
T.check(entry("Latency") and entry("Latency").key == "stats.latency", "latency toggle")
T.check(entry("Durability") and entry("Durability").key == "stats.durability", "durability toggle")
local shownAs = entry("Latency shown")
db.stats.latency = false
T.check(not shownAs.enabledWhen(), "latency choice greyed while latency is off")
T.check(shownAs.whyNot:find("Latency", 1, true), "and says why")
db.stats.latency = true
T.check(shownAs.enabledWhen(), "usable with latency on")
local warn = entry("Blink below this durability (%)")
T.check(warn.enabledWhen(), "threshold usable with durability on")
T.eq(ns.LIMITS["stats.warn"][1] .. "-" .. ns.LIMITS["stats.warn"][2], "5-50", "threshold range")

T.eq(T.fieldsWritten(GAME, before, hooked), "", "no field written on the game's frames")

T.done("minimap_stats")
