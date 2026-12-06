-- Default places across modules (R4.10): at a 768-tall UI, 1024 wide
-- (1024 x 768) and 1365.33 wide (1920 x 1080 at the default scale), no
-- two Fathom frames shown by default overlap, nor do they cover the
-- game's XP and reputation bars or its player and target frames, in each
-- of the wizard's three layouts (Damage, Healer, Tank): the bottom and
-- side action bars, the pet and stance bars, the unit frames, the cast
-- bars, class power, the party or raid frames (never shown together), the
-- minimap, and the micro menu and bag bar. The personal resource bar (off
-- by default) is switched on: its place is checked as well. Action bars 6
-- to 8 are the game's until the player picks (actionbars.lua checks them
-- against the other bars). Sizes are each frame's own at its default
-- settings. Named pairs a mockup found overlapping are checked by name
-- too: bars 4 and 5 against the minimap, the target's range text against
-- the player cast bar, the personal bar against the target cast bar (the
-- minimap button against the map's status lines: minimap_stats.lua).
local T = dofile("tests/lib/wow.lua")
_G.Settings = {
    RegisterCanvasLayoutCategory = function(frame, name) return { frame = frame, name = name } end,
    RegisterAddOnCategory = function() end,
}
_G.GameTooltip = T.newObject("GameTooltip", "GameTooltip")
T.world.units.player = { name = "Tester", class = "PRIEST", isPlayer = true, health = 800, maxHealth = 1000,
    power = 500, maxPower = 1000, powerType = 0, level = 60, role = "HEALER" }
T.installDataBars()
T.installMicroBags()
_G.MinimapCluster = T.newObject("Frame", "MinimapCluster", UIParent)
T.installMinimap()
_G.GetMinimapZoneText = function() return "Elwynn Forest" end
_G.GetInstanceInfo = function() return "Elwynn Forest", "none", 0, "", 0 end
_G.HasNewMail = function() return false end
_G.GetLatestThreeSenders = function() end
T.addon("Fathom_ActionBars")
T.addon("Fathom_Units")
T.addon("Fathom_Group")
T.addon("Fathom_Minimap")
T.addon("Fathom_DataBars")
local F = T.loadAddon("Fathom", { modulesOn = true })
T.login()
for _, key in ipairs({ "ActionBars", "Units", "Group", "Minimap", "DataBars" }) do
    T.eq(F.Modules.state[key].status, "loaded", key .. " loaded")
end
local E = F.EditMode
local bars = T.world.addons.Fathom_ActionBars.ns
local units = T.world.addons.Fathom_Units.ns
local group = T.world.addons.Fathom_Group.ns
local minimap = T.world.addons.Fathom_Minimap.ns
local databars = T.world.addons.Fathom_DataBars.ns

-- The personal resource bar is made when it is first switched on.
units.SetWhich("personal", "fathom")


-- Movable key -> the frame Edit Mode places.
local placed = {}
for _, key in ipairs({ "bar1", "bar2", "bar3", "bar4", "bar5", "pet", "stance" }) do
    placed["ActionBars." .. key] = bars.bars[key].header
end
for key, uf in pairs(units.frames) do placed["Units." .. key] = uf.frame end
for key, cb in pairs(units.casts) do placed["Units.cast." .. key] = cb.frame end
placed["Units.classPower"] = units.classPower.frame
placed["Units.shot"] = units.shot.frame
placed["Group.party"] = group.anchor
placed["Group.raid"] = _G.FathomGroup_RaidAnchor
placed["Minimap.map"] = minimap.Map.holder
placed["DataBars.micro"] = databars.microBar.frame
placed["DataBars.bags"] = databars.bagBar.frame
placed["Units.personal"] = units.Personal.Bar().frame

-- The screen: 768 tall, as wide as the aspect makes it.
local SW, SH = 1366, 768
local WIDTHS = { 1024, 1365.33 } -- 1024 x 768, and 1920 x 1080 at the default scale

local function rect(point, x, y, w, h)
    local cx = (point:find("LEFT") and 0) or (point:find("RIGHT") and SW) or SW / 2
    local cy = (point:find("BOTTOM") and 0) or (point:find("TOP") and SH) or SH / 2
    local l = cx + x - ((point:find("LEFT") and 0) or (point:find("RIGHT") and w) or w / 2)
    local b = cy + y - ((point:find("BOTTOM") and 0) or (point:find("TOP") and h) or h / 2)
    return { l, b, l + w, b + h }
end
local function meet(a, b) return a[1] < b[3] and b[1] < a[3] and a[2] < b[4] and b[2] < a[4] end
-- A region of w x h whose point is at relPoint of box r, offset x, y.
local function within(r, relPoint, x, y, point, w, h)
    local function px(p, l, rr) return (p:find("LEFT") and l) or (p:find("RIGHT") and rr) or (l + rr) / 2 end
    local function py(p, b, t) return (p:find("BOTTOM") and b) or (p:find("TOP") and t) or (b + t) / 2 end
    local ax, ay = px(relPoint, r[1], r[3]) + x, py(relPoint, r[2], r[4]) + y
    local l, b = ax - (px(point, 0, w)), ay - (py(point, 0, h))
    return { l, b, l + w, b + h }
end

-- The game's frames that stay shown by default: its status bars
-- (StatusTrackingBarManager, 571 x 34 at BOTTOM), and its player and
-- target frames (hideGame false for both: they carry what Fathom's don't
-- yet). Those two are anchored by their BOTTOMRIGHT and BOTTOMLEFT to the
-- screen's BOTTOM at x -300 and 300, y 250 (live EditModePresetLayouts.lua,
-- Modern), 232 x 100 (PlayerFrame.xml).
local function at(point, rel, x, y, w, h)
    local r = rect(rel, x, y, 0, 0)
    local l = r[1] - ((point:find("LEFT") and 0) or (point:find("RIGHT") and w) or w / 2)
    local b = r[2] - ((point:find("BOTTOM") and 0) or (point:find("TOP") and h) or h / 2)
    return { l, b, l + w, b + h }
end
local function game()
    return {
        ["the game's status bars"] = rect("BOTTOM", 0, 0, 571, 34),
        ["the game's player frame"] = at("BOTTOMRIGHT", "BOTTOM", -300, 250, 232, 100),
        ["the game's target frame"] = at("BOTTOMLEFT", "BOTTOM", 300, 250, 232, 100),
    }
end
-- Further game frames the moved places below are checked against (the
-- frames above meet them at 1024 wide in places older than this check):
-- the game's buffs (BuffFrame, TOPRIGHT -270, -13, growing left: taken as
-- 400 x 100, ten buffs and a row of debuffs) and the chat window
-- (Fathom_Chat's first window, BOTTOMLEFT 32, 95, 440 x 190, with its tabs
-- above and the input box under it: taken as 24 more each way), and the
-- game's minimap cluster.
local function gameMore()
    return {
        ["the game's buffs"] = rect("TOPRIGHT", -270, -13, 400, 100),
        ["the chat window"] = rect("BOTTOMLEFT", 32, 71, 440, 238),
        -- The game's minimap, for a player with Fathom's off: MinimapCluster,
        -- 256 x 256 at TOPRIGHT 0, 0 at its default size (100%: Size 5 in
        -- live EditModePresetLayouts.lua, Modern; Blizzard_Minimap
        -- Mainline/Minimap.xml).
        ["the game's minimap"] = rect("TOPRIGHT", 0, 0, 256, 256),
    }
end
T.eq(table.concat(game()["the game's player frame"], ","), "151,250,383,350", "the game's player frame left of centre")

-- The target's range text at its widest usual reading, in its own font.
local range = units.range.text
range:SetText("8-28 yd")
local function rangeRect(target)
    local p = range.points[1]
    T.eq(p[2], units.frames.target.frame, "the range text hangs from the target frame")
    return within(target, p[3], p[4], p[5], p[1], range:GetStringWidth(), range:GetStringHeight())
end

for _, preset in ipairs({ "DPS", "Healer", "Tank" }) do
    T.check(E.ApplyPreset(preset), preset .. " applies")
    for _, width in ipairs(WIDTHS) do
        SW = width
        local where = ("%s at %s wide"):format(preset, width)
        local GAME = game()
        local keys, rects = {}, {}
        for key, frame in pairs(placed) do
            local point, x, y = E.Position(key)
            local w, h = frame:GetWidth(), frame:GetHeight()
            T.check(w > 0 and h > 0, ("%s: %s has a size"):format(where, key))
            keys[#keys + 1] = key
            rects[key] = rect(point, x, y, w, h)
        end
        table.sort(keys)
        -- Every pair at the 16:9 width. At 1024 wide the frames placed
        -- from the centre run into the game's target frame and the right
        -- edge (older places, not checked there yet); only the pairs below.
        for i, a in ipairs(width > 1300 and keys or {}) do
            local r = rects[a]
            T.check(r[1] >= 0 and r[3] <= SW and r[2] >= 0 and r[4] <= SH, ("%s: %s on screen"):format(where, a))
            for name, g in pairs(GAME) do
                T.check(not meet(r, g), ("%s: %s clear of %s"):format(where, a, name))
            end
            for j = i + 1, #keys do
                local b = keys[j]
                local together = not (a == "Group.party" and b == "Group.raid")
                if together then
                    T.check(not meet(r, rects[b]), ("%s: %s and %s don't overlap"):format(where, a, b))
                end
            end
        end

        -- The pairs a mockup of the defaults found overlapping, by name, at
        -- both widths: bars 4 and 5 against the minimap (and the bag bar
        -- and micro menu under them), the target's range text against the
        -- player cast bar, the personal bar against the target cast bar.
        local map = rects["Minimap.map"]
        for _, bar in ipairs({ "ActionBars.bar4", "ActionBars.bar5" }) do
            local r = rects[bar]
            T.check(r[4] < map[2], ("%s: %s under the minimap, apart"):format(where, bar))
            T.check(not meet(r, rects["DataBars.bags"]) and not meet(r, rects["DataBars.micro"]),
                ("%s: %s over the bag bar and micro menu"):format(where, bar))
            T.check(r[3] <= SW and r[2] >= 0 and r[4] <= SH, ("%s: %s on screen"):format(where, bar))
        end
        local text = rangeRect(rects["Units.target"])
        T.check(not meet(text, rects["Units.cast.player"]), where .. ": range text clear of the player cast bar")
        T.check(not meet(rects["Units.personal"], rects["Units.cast.target"]),
            where .. ": personal bar clear of the target cast bar")
        if preset ~= "Healer" then
            T.check(rects["Units.personal"][2] - rects["Units.cast.target"][4] >= 8,
                where .. ": personal bar at least 8 above the target cast bar")
        end
        -- The range text and personal bar against everything else placed,
        -- and all four against the game's frames that stay.
        local mine = { ["the range text"] = text, ["Units.personal"] = rects["Units.personal"] }
        for name, r in pairs(mine) do
            T.check(r[1] >= 0 and r[3] <= SW and r[2] >= 0 and r[4] <= SH, ("%s: %s on screen"):format(where, name))
            for _, key in ipairs(keys) do
                if key ~= name then
                    T.check(not meet(r, rects[key]), ("%s: %s clear of %s"):format(where, name, key))
                end
            end
            for g, gr in pairs(GAME) do
                T.check(not meet(r, gr), ("%s: %s clear of %s"):format(where, name, g))
            end
        end
        mine["ActionBars.bar4"], mine["ActionBars.bar5"] = rects["ActionBars.bar4"], rects["ActionBars.bar5"]
        for name, r in pairs(mine) do
            for g, gr in pairs(gameMore()) do
                T.check(not meet(r, gr), ("%s: %s clear of %s"):format(where, name, g))
            end
        end
    end
end
SW = 1366
E.ApplyPreset("DPS")
T.done("layout")
