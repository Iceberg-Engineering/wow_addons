-- Fettle_Units: builds the frames, follows profile and theme changes, and
-- registers the settings page and Edit Mode movers.

local _, ns = ...
local host = ns.host

local frames, casts = {}, {}
ns.frames, ns.casts = frames, casts

local LIST = {
    { key = "player", unit = "player", label = "Player", x = -260, y = -180 },
    { key = "target", unit = "target", label = "Target", x = 260, y = -180 },
    { key = "targettarget", unit = "targettarget", label = "Target of target", x = 440, y = -180 },
    { key = "focus", unit = "focus", label = "Focus", x = 260, y = -60 },
    { key = "pet", unit = "pet", label = "Pet", x = -340, y = -230 },
}

local CASTS = {
    { key = "player", unit = "player", label = "Player cast bar", x = 0, y = -260 },
    { key = "target", unit = "target", label = "Target cast bar", x = 260, y = -230 },
    { key = "focus", unit = "focus", label = "Focus cast bar", x = 260, y = -100 },
}

local function apply()
    local db = host:GetDB()
    local shown = {}
    for _, def in ipairs(LIST) do
        local uf = frames[def.key]
        local on = db[def.key].enabled
        uf:Layout()
        uf:Enable(on)
        shown[def.key] = on and db[def.key].hideGame
    end
    for _, def in ipairs(CASTS) do
        local cb = casts[def.key]
        local s = db.cast[def.key]
        cb:Layout()
        cb:Enable(s.enabled)
        shown["cast." .. def.key] = s.enabled and s.hideGame
    end
    local cp = ns.classPower
    cp:Layout()
    cp:Enable(db.classPower.enabled)
    shown.classPower = db.classPower.enabled and db.classPower.hideGame
    ns.Hide.Apply(shown)
end
ns.Apply = apply

for _, def in ipairs(LIST) do
    local uf = ns.NewUnitFrame(def.key, def.unit, def.label)
    frames[def.key] = uf
    host:AddMovable(uf.frame, def.key, { label = def.label, point = "CENTER", x = def.x, y = def.y })
end

for _, def in ipairs(CASTS) do
    local cb = ns.NewCastBar(def.key, def.unit, def.label)
    casts[def.key] = cb
    host:AddMovable(cb.frame, "cast." .. def.key, { label = def.label, point = "CENTER", x = def.x, y = def.y })
end

ns.classPower = ns.NewClassPower()
host:AddMovable(ns.classPower.frame, "classPower", { label = "Class power", point = "CENTER", x = -260, y = -212 })

apply()
host:On("PROFILE_CHANGED", apply)
host:On("THEME_CHANGED", function()
    for _, uf in pairs(frames) do uf:Style() end
    for _, cb in pairs(casts) do cb:Style() end
    ns.classPower:Style()
end)

---------------------------------------------------------------------------
-- Settings
---------------------------------------------------------------------------

local HEALTH_TEXT = {
    { value = "none", text = "None" },
    { value = "percent", text = "Percent" },
    { value = "current", text = "Current health" },
    { value = "both", text = "Current and percent" },
}

-- What else the game's frame carries, said on its hide switch's tooltip.
local CARRIES = {
    player = "The game's player frame also carries your totem and pet bars, death knight runes and stagger; Fettle doesn't have all of those yet.",
    target = "The game's target frame also carries the target's buffs and debuffs (not in Fettle yet), its cast bar and its target of target (Fettle has its own: see their tabs).",
}
local RELOAD = " A game frame you hide comes back only after a reload."

-- One tab per frame (roadmap 2.22: tabs instead of one long page).
local function frameEntries(key, title)
    local list = {
        { type = "tab", text = title },
        { type = "toggle", label = "Show", key = key .. ".enabled" },
    }
    if ns.Hide.CanHide(key) then
        list[#list + 1] = { type = "toggle", label = "Hide the game's own " .. title:lower() .. " frame", key = key .. ".hideGame",
            tip = (CARRIES[key] or "") .. RELOAD }
    end
    for _, e in ipairs({
        { type = "slider", label = "Width", key = key .. ".width", min = 100, max = 400, step = 2 },
        { type = "slider", label = "Height", key = key .. ".height", min = 20, max = 100, step = 1 },
        { type = "toggle", label = "Power bar", key = key .. ".showPower" },
        { type = "slider", label = "Power bar height", key = key .. ".powerHeight", min = 2, max = 30, step = 1 },
        { type = "toggle", label = "Name", key = key .. ".showName" },
        { type = "toggle", label = "Level", key = key .. ".showLevel" },
        { type = "dropdown", label = "Health text", key = key .. ".healthText", choices = HEALTH_TEXT },
    }) do list[#list + 1] = e end
    return list
end

local options = {
    { type = "text", text = "Move the frames in Edit Mode (Esc > Edit Mode). Settings follow your profile." },
    { type = "toggle", label = "Class and reaction colours", key = "classColours" },
}
for _, def in ipairs(LIST) do
    for _, e in ipairs(frameEntries(def.key, def.label)) do options[#options + 1] = e end
end
for _, def in ipairs(CASTS) do
    local key = "cast." .. def.key
    for _, e in ipairs({
        { type = "tab", text = def.label },
        { type = "toggle", label = "Show", key = key .. ".enabled" },
        { type = "toggle", label = "Hide the game's own cast bar", key = key .. ".hideGame",
            tip = "A game cast bar you hide comes back only after a reload." },
        { type = "slider", label = "Width", key = key .. ".width", min = 80, max = 400, step = 2 },
        { type = "slider", label = "Height", key = key .. ".height", min = 8, max = 40, step = 1 },
        { type = "toggle", label = "Spell icon", key = key .. ".showIcon" },
        { type = "toggle", label = "Time left (when the game shares it)", key = key .. ".showTime" },
    }) do options[#options + 1] = e end
end

for _, e in ipairs({
    { type = "tab", text = "Class power" },
    { type = "text", text = "Combo points, holy power, soul shards, chi, arcane charges and essence, for the classes and specs that have them." },
    { type = "toggle", label = "Show", key = "classPower.enabled" },
    { type = "toggle", label = "Hide the game's own class power bar", key = "classPower.hideGame",
        tip = "A game bar you hide comes back only after a reload." },
    { type = "slider", label = "Width", key = "classPower.width", min = 60, max = 400, step = 2 },
    { type = "slider", label = "Height", key = "classPower.height", min = 4, max = 30, step = 1 },
}) do options[#options + 1] = e end

host:AddSettingsPage({
    title = "Unit frames",
    options = options,
    onChange = function() apply() end,
})
