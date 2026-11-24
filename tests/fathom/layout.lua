-- Default places across modules (R4.10): at a 768-tall UI (16:9, so 1366
-- wide), no two Fathom frames shown by default overlap, nor do they cover
-- the game's XP and reputation bars or its player and target frames, in
-- each of the wizard's three
-- layouts (Damage, Healer, Tank): the bottom action bars, the side bars,
-- the pet and stance bars, the unit frames, the cast bars, class power and
-- the party or raid frames (never shown together). Action bars 6 to 8 are
-- the game's until the player picks (actionbars.lua checks them against
-- the other bars). Sizes are each frame's own at its default settings.
local T = dofile("tests/lib/wow.lua")
_G.Settings = {
    RegisterCanvasLayoutCategory = function(frame, name) return { frame = frame, name = name } end,
    RegisterAddOnCategory = function() end,
}
_G.GameTooltip = T.newObject("GameTooltip", "GameTooltip")
T.world.units.player = { name = "Tester", class = "PRIEST", isPlayer = true, health = 800, maxHealth = 1000,
    power = 500, maxPower = 1000, powerType = 0, level = 60, role = "HEALER" }
T.addon("Fathom_ActionBars")
T.addon("Fathom_Units")
T.addon("Fathom_Group")
local F = T.loadAddon("Fathom", { modulesOn = true })
T.login()
for _, key in ipairs({ "ActionBars", "Units", "Group" }) do
    T.eq(F.Modules.state[key].status, "loaded", key .. " loaded")
end
local E = F.EditMode
local bars = T.world.addons.Fathom_ActionBars.ns
local units = T.world.addons.Fathom_Units.ns
local group = T.world.addons.Fathom_Group.ns

local SW, SH = 1366, 768

-- Movable key -> the frame Edit Mode places.
local placed = {}
for _, key in ipairs({ "bar1", "bar2", "bar3", "bar4", "bar5", "pet", "stance" }) do
    placed["ActionBars." .. key] = bars.bars[key].header
end
for key, uf in pairs(units.frames) do placed["Units." .. key] = uf.frame end
for key, cb in pairs(units.casts) do placed["Units.cast." .. key] = cb.frame end
placed["Units.classPower"] = units.classPower.frame
placed["Group.party"] = group.anchor
placed["Group.raid"] = _G.FathomGroup_RaidAnchor

local function rect(point, x, y, w, h)
    local cx = (point:find("LEFT") and 0) or (point:find("RIGHT") and SW) or SW / 2
    local cy = (point:find("BOTTOM") and 0) or (point:find("TOP") and SH) or SH / 2
    local l = cx + x - ((point:find("LEFT") and 0) or (point:find("RIGHT") and w) or w / 2)
    local b = cy + y - ((point:find("BOTTOM") and 0) or (point:find("TOP") and h) or h / 2)
    return { l, b, l + w, b + h }
end
local function meet(a, b) return a[1] < b[3] and b[1] < a[3] and a[2] < b[4] and b[2] < a[4] end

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
local GAME = {
    ["the game's status bars"] = rect("BOTTOM", 0, 0, 571, 34),
    ["the game's player frame"] = at("BOTTOMRIGHT", "BOTTOM", -300, 250, 232, 100),
    ["the game's target frame"] = at("BOTTOMLEFT", "BOTTOM", 300, 250, 232, 100),
}
T.eq(table.concat(GAME["the game's player frame"], ","), "151,250,383,350", "the game's player frame left of centre")

for _, preset in ipairs({ "DPS", "Healer", "Tank" }) do
    T.check(E.ApplyPreset(preset), preset .. " applies")
    local keys, rects = {}, {}
    for key, frame in pairs(placed) do
        local point, x, y = E.Position(key)
        local w, h = frame:GetWidth(), frame:GetHeight()
        T.check(w > 0 and h > 0, ("%s: %s has a size"):format(preset, key))
        keys[#keys + 1] = key
        rects[key] = rect(point, x, y, w, h)
    end
    table.sort(keys)
    for i, a in ipairs(keys) do
        local r = rects[a]
        T.check(r[1] >= 0 and r[3] <= SW and r[2] >= 0 and r[4] <= SH, ("%s: %s on screen"):format(preset, a))
        for name, g in pairs(GAME) do
            T.check(not meet(r, g), ("%s: %s clear of %s"):format(preset, a, name))
        end
        for j = i + 1, #keys do
            local b = keys[j]
            local together = not (a == "Group.party" and b == "Group.raid")
            if together then
                T.check(not meet(r, rects[b]), ("%s: %s and %s don't overlap"):format(preset, a, b))
            end
        end
    end
end
E.ApplyPreset("DPS")
T.done("layout")
