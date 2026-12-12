-- Fathom_Units: builds the frames, follows profile and theme changes, and
-- registers the settings page and Edit Mode movers.

local _, ns = ...
local host = ns.host

local frames, casts = {}, {}
ns.frames, ns.casts = frames, casts

-- Default places (R4.10): at a 768-tall widescreen UI (1366 wide) nothing
-- here overlaps another Fathom frame shown by default, the game's XP and
-- reputation bars, or the game's player and target frames (which stay by
-- default: BOTTOMRIGHT and BOTTOMLEFT of the screen's bottom centre at x
-- -300 and 300, y 250, 232 x 100, live EditModePresetLayouts.lua), in any
-- of the three layouts (tests/fathom/layout.lua). The bottom of the screen
-- up to y 201 is the action bars'. Damage and Tank: the frames, cast bars
-- and class power in the middle, between the game's two frames; focus and
-- its cast bar above the game's target frame. Healer: everything above the
-- game's frames, out to the sides of the group frames.
local LIST = {
    { key = "player", unit = "player", label = "Player", x = -180, y = -144, healer = { -340, 8 }, tank = { -160, -144 } },
    { key = "target", unit = "target", label = "Target", x = 180, y = -144, healer = { 340, 8 }, tank = { 160, -144 } },
    { key = "targettarget", unit = "targettarget", label = "Target of target", x = 230, y = -108, healer = { 520, 8 }, tank = { 210, -108 } },
    { key = "focus", unit = "focus", label = "Focus", x = 416, y = 8, healer = { 340, 72 }, tank = { 380, 8 } },
    { key = "pet", unit = "pet", label = "Pet", x = -230, y = -108, healer = { -520, 8 }, tank = { -210, -108 } },
}

-- Layout presets (the wizard): Healer moves the frames out and up, leaving
-- the middle for group frames; Tank pulls them in. Offsets from the centre.
local function presets(def)
    if not def.healer then return nil end
    return {
        Healer = { "CENTER", def.healer[1], def.healer[2] },
        Tank = { "CENTER", def.tank[1], def.tank[2] },
    }
end

local CASTS = {
    { key = "player", unit = "player", label = "Player cast bar", x = 0, y = -110, healer = { -340, 42 }, tank = { 0, -110 } },
    { key = "target", unit = "target", label = "Target cast bar", x = 180, y = -83, healer = { 340, -22 }, tank = { 160, -83 } },
    { key = "focus", unit = "focus", label = "Focus cast bar", x = 416, y = -20, healer = { 340, 44 }, tank = { 380, -20 } },
}

local function apply()
    local db = host:GetDB()
    local shown = {}
    for _, def in ipairs(LIST) do
        local uf = frames[def.key]
        local on = db[def.key].enabled
        uf:Layout()
        uf:Enable(on)
        shown[def.key] = db[def.key].hideGame -- hidden with or without Fathom's
    end
    for _, def in ipairs(CASTS) do
        local cb = casts[def.key]
        local s = db.cast[def.key]
        cb:Layout()
        cb:Enable(s.enabled)
        shown["cast." .. def.key] = s.hideGame
    end
    local cp = ns.classPower
    cp:Layout()
    cp:Enable(db.classPower.enabled)
    ns.shot:Layout()
    ns.shot:Enable(db.shot.enabled)
    if Fathom.EditMode.UpdateOverlay then Fathom.EditMode.UpdateOverlay("Units.shot") end
    shown.classPower = db.classPower.hideGame
    if ns.range then ns.range:Enable() end
    ns.Hide.Apply(shown)
    -- The personal resource bar (5.8): made only once switched on; the
    -- game's display is a CVar, not a frame (Personal.lua).
    ns.Personal.Apply()
    -- Buffs and debuffs on the target and focus frames (2.14): made only
    -- once wanted.
    ns.Auras.Apply()
end
ns.Apply = apply

for _, def in ipairs(LIST) do
    local uf = ns.NewUnitFrame(def.key, def.unit, def.label)
    frames[def.key] = uf
    host:AddMovable(uf.frame, def.key, { label = def.label, point = "CENTER", x = def.x, y = def.y, presets = presets(def) })
end

for _, def in ipairs(CASTS) do
    local cb = ns.NewCastBar(def.key, def.unit, def.label)
    casts[def.key] = cb
    host:AddMovable(cb.frame, "cast." .. def.key, { label = def.label, point = "CENTER", x = def.x, y = def.y, presets = presets(def) })
end

-- Range to the target (roadmap 5.7), left of the target frame.
ns.range = ns.NewRange(frames.target)

ns.classPower = ns.NewClassPower()
host:AddMovable(ns.classPower.frame, "classPower", { label = "Class power", point = "CENTER", x = -180, y = -172,
    presets = presets({ healer = { -340, -25 }, tank = { -160, -172 } }) })

-- The shot timer, below the middle of the screen; Healer moves it up to the
-- left, out of the group frames' way. Shown in Edit Mode only while on.
ns.shot = ns.NewShotBar()
host:AddMovable(ns.shot.frame, "shot", { label = host.L["Shot timer"], point = "CENTER", x = 0, y = -164,
    presets = { Healer = { "CENTER", -240, -46 } },
    visible = function() return host:GetDB().shot.enabled == true end })

apply()
host:On("PROFILE_CHANGED", apply)
host:On("LIMITS_CHANGED", apply) -- a limit clamped a setting (Host:SetLimits)
host:On("THEME_CHANGED", function()
    for _, uf in pairs(frames) do uf:Style() end
    for _, cb in pairs(casts) do cb:Style() end
    ns.classPower:Style()
    ns.shot:Style()
    ns.range:Style()
    ns.Personal.Style()
    ns.Auras.Style()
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

-- What else the game's frame carries, said on its choice's tooltip. The
-- pet frame, class power bar and cast bars inside a game frame have their
-- own choices and stay when that frame is hidden (roadmap R2.4).
local L = host.L
local CARRIES = {
    player = L["The game's player frame also carries your totem bar, death knight runes and stagger, which {name} doesn't have yet. Its pet frame and class power bar have their own choices on their tabs. If you keep either of those, the totem bar, runes and stagger stay too."],
    -- Without the game's aura container for addons (Fathom.AuraRow) Fathom's
    -- frame has no buffs and debuffs: the old note.
    target = Fathom.AuraRow.Available()
        and L["The game's target frame also carries its target of target. Its cast bar has its own choice on the Target cast bar tab. {name}'s target frame shows the target's buffs and debuffs itself (the Target buffs and debuffs tab)."]
        or L["The game's target frame also carries the target's buffs and debuffs, which {name} doesn't have yet, and its target of target. Its cast bar has its own choice on the Target cast bar tab."],
    focus = L["The game's focus frame also carries its target of target. Its cast bar has its own choice on the Focus cast bar tab."],
    pet = L["The game's pet frame stays when you hide the game's player frame."],
}
local RELOAD = " " .. L["A game frame you hide comes back only after a reload."]

-- Which frame shows (2026-11-24: every frame can be replaced or
-- just hidden): the core's choice (Fathom/Which.lua) over enabled and
-- hideGame.
local Which = Fathom.Which
local TOT_TIP = L["The game's target of target shows and hides with the game's target frame, so here you only choose {name}'s."]
ns.WHICH = Which.CHOICES
-- A dotted path's parts, split once per path (the settings page asks at
-- every change, to grey out what needs Fathom's frame).
local PARTS = {}
local function settingsAt(path)
    local parts = PARTS[path]
    if not parts then
        parts = {}
        for part in path:gmatch("[^%.]+") do parts[#parts + 1] = part end
        PARTS[path] = parts
    end
    local t = host:GetDB()
    for i = 1, #parts do t = t[parts[i]] end
    return t
end
-- The game's frame each choice is for, named in the reload note (the
-- settings window's reload bar shows it).
local NOUN = {
    player = L["player frame"], target = L["target frame"], targettarget = L["target of target frame"],
    focus = L["focus frame"], pet = L["pet frame"], classPower = L["class power bar"],
    personal = L["personal resource display"],
    ["cast.player"] = L["player cast bar"], ["cast.target"] = L["target cast bar"], ["cast.focus"] = L["focus cast bar"],
}
local function which(path, label, tip, canHide)
    return {
        label = label, tip = canHide and tip or TOT_TIP, fathomOnly = not canHide,
        settings = function() return settingsAt(path) end, apply = function() ns.Apply() end,
        wasHidden = function() return ns.Hide.WasHidden(path) end, host = host, noun = NOUN[path] or L["frame"],
    }
end
function ns.Which(path) return Which.Get(settingsAt(path)) end
function ns.SetWhich(path, v) Which.Change(which(path, nil, nil, true), v) end
-- which(): canHide false means the game's frame can't be hidden on its own
-- (target of target goes with the game's target frame), so only on or off.

-- One tab per frame (roadmap 2.22: tabs instead of one long page). The
-- sliders' ranges are ns.LIMITS (Setup.lua).
-- The settings after a frame's choice change only Fathom's frame: greyed
-- out, saying so, with the game's or hidden (Which.Needs).
local function frameEntries(key, title)
    local frame = which(key, "Frame shown", (CARRIES[key] or "") .. RELOAD, ns.Hide.CanHide(key))
    local list = {
        { type = "tab", text = title },
        Which.Entry(frame),
    }
    for _, e in ipairs(Which.Needs(frame, {
        { type = "slider", label = "Width", key = key .. ".width", step = 2 },
        { type = "slider", label = "Height", key = key .. ".height", step = 1 },
        { type = "toggle", label = "Power bar", key = key .. ".showPower" },
        { type = "slider", label = "Power bar height", key = key .. ".powerHeight", step = 1 },
        { type = "toggle", label = "Name", key = key .. ".showName" },
        { type = "toggle", label = "Level", key = key .. ".showLevel" },
        { type = "dropdown", label = "Health text", key = key .. ".healthText", choices = HEALTH_TEXT },
        key == "target" and { type = "toggle", label = L["Distance to your target"], key = "target.range",
            tip = L["Shows about how far away your target is, such as \"8-20 yd\", left of the target frame. In combat it can be less exact, and it shows nothing when the game keeps the answer hidden."] } or nil,
    })) do list[#list + 1] = e end
    -- Buffs and debuffs (2.14): a tab of their own after the target and
    -- focus tabs, greyed with the frame's choice.
    if key == "target" or key == "focus" then
        for _, e in ipairs(ns.Auras.Entries(key, title, function(e) Which.Needs(frame, e) end)) do list[#list + 1] = e end
    end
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
    local bar = which(key, "Cast bar shown", L["The game's cast bar stays when you hide the game's frame it belongs to. A game cast bar you hide comes back only after a reload."], true)
    options[#options + 1] = { type = "tab", text = def.label }
    options[#options + 1] = Which.Entry(bar)
    for _, e in ipairs(Which.Needs(bar, {
        { type = "slider", label = "Width", key = key .. ".width", step = 2 },
        { type = "slider", label = "Height", key = key .. ".height", step = 1 },
        { type = "toggle", label = "Spell icon", key = key .. ".showIcon" },
        { type = "toggle", label = "Time left (when the game shares it)", key = key .. ".showTime" },
    })) do options[#options + 1] = e end
end

-- The shot timer: its settings after the bar's own are greyed out while it
-- is off.
local function shotNeeds(e)
    e.enabledWhen = function() return host:GetDB().shot.enabled == true end
    e.whyNot = L["Only while \"%s\" is on."]:format(L["Bar shown"])
    return e
end
for _, e in ipairs({
    { type = "tab", text = L["Shot timer"] },
    { type = "text", text = L["Times your repeating ranged attacks: Auto Shot, wands, and Shoot or Throw. The bar shows while one of them is on and fades out when it stops. Move it in Edit Mode."] },
    { type = "text", text = L["Melee swings are not shown. The game doesn't tell addons when you swing, and in combat it hides your attack speed, so a melee timer could only guess. Ranged shots are reported one by one, so this bar times real shots."] },
    { type = "toggle", label = L["Bar shown"], key = "shot.enabled",
        tip = L["The bar fills from one shot to the next. When a shot is late (you are moving, casting or out of range), the bar stays full and dims until the shot goes. Ranged only: the game doesn't let addons time melee swings."] },
    shotNeeds({ type = "slider", label = L["Width"], key = "shot.width", step = 2 }),
    shotNeeds({ type = "slider", label = L["Height"], key = "shot.height", step = 1 }),
}) do options[#options + 1] = e end
-- The clip window is for WoW Forever only: on other clients the option is not shown.
if ns.ShotBar.ClipAvailable() then
    options[#options + 1] = shotNeeds({ type = "toggle", label = L["Auto Shot clip window"], key = "shot.clipMark",
        tip = L["Hunters only. Marks the last half second before each Auto Shot with a band and a line where it starts. Moving in that part delays the shot, so be standing still by the time the bar reaches the line. It needs your shot speed, which is known out of combat. After a reload in combat it may take a few shots before it shows."] })
end
options[#options + 1] = shotNeeds({ type = "toggle", label = L["Time left (when known)"], key = "shot.showTime",
    tip = L["Seconds to your next shot, at the right end of the bar. It shows only when your shot speed is known."] })

local CLASS_POWER = which("classPower", "Bar shown", L["The game's class power bar stays when you hide the game's player frame. A game bar you hide comes back only after a reload."], true)
for _, e in ipairs({
    { type = "tab", text = "Class power" },
    { type = "text", text = "Combo points, holy power, soul shards, chi, arcane charges and essence, for the classes and specs that have them." },
    Which.Entry(CLASS_POWER),
    Which.Needs(CLASS_POWER, { type = "slider", label = "Width", key = "classPower.width", step = 2 }),
    Which.Needs(CLASS_POWER, { type = "slider", label = "Height", key = "classPower.height", step = 1 }),
    -- Heal prediction and absorbs (roadmap 3.3), one set for the player,
    -- target and focus frames.
    { type = "tab", text = L["Heals and absorbs"] },
    { type = "text", text = L["These show on the player, target and focus frames. The colours come from your theme, and you can change them on the Themes page."] },
    { type = "toggle", label = L["Incoming heals"], key = "heals",
        tip = L["Heals on their way to someone show after their health, so you can see what will land."] },
    { type = "toggle", label = L["Your heals apart from others'"], key = "splitHeals",
        tip = L["Your own incoming heals show in one colour and everyone else's in another. If the game keeps the amounts secret and can't split them itself, they show together."] },
    { type = "toggle", label = L["Absorb shields"], key = "absorbs",
        tip = L["Shields that soak up damage show after the health and incoming heals. A shield bigger than the missing health lights up the end of the bar."] },
    { type = "toggle", label = L["Heal absorbs"], key = "healAbsorbs",
        tip = L["Effects that soak up healing show over the end of the health, so you can see how much healing they will take."] },
}) do options[#options + 1] = e end

-- The personal resource bar (roadmap 5.8). Its "which shows" choice: the
-- game's display is hidden by turning off its own setting, which comes back
-- at once (no reload), so wasHidden stays false. On a client without the
-- game's display, only on or off.
local SHOW_WHEN = {
    { value = "always", text = L["Always"] },
    { value = "combat", text = L["In combat only"] },
    { value = "target", text = L["With a target or in combat"] },
}
local hasGameDisplay = ns.Personal.GameHasDisplay()
local PERSONAL = which("personal", L["Resource bar shown"],
    L["A small bar of your own health and power, apart from the player frame, below the middle of the screen. The game's own is the Personal Resource Display (Options > Combat). To hide it, {name} turns that option off, and turns it back on when you pick the game's or Both again. While {name} hides it, ticking that option again is undone the next time you log in or change this choice."],
    hasGameDisplay)
if not hasGameDisplay then PERSONAL.tip = L["A small bar of your own health and power, apart from the player frame, below the middle of the screen."] end
-- With the game's display chosen (the game's or Both) while its own option
-- is off, say where to switch it on.
local GAME_OFF = L["The game's display is off in Options > Combat (Personal Resource Display)."]
local PERSONAL_NOTE = { type = "text", text = "", variants = { GAME_OFF }, refresh = function(w)
    local s = host:GetDB().personal
    w:SetText((hasGameDisplay and not s.hideGame and not ns.Personal.GameShown()) and GAME_OFF or "")
end }
-- Greyed out with Fathom's bar off, or with its power bar off.
local POWER_HEIGHT = Which.Needs(PERSONAL, { type = "slider", label = L["Power bar height"], key = "personal.powerHeight", step = 1 })
do
    local needs, why = POWER_HEIGHT.enabledWhen, POWER_HEIGHT.whyNot
    POWER_HEIGHT.enabledWhen = function() return needs() and host:GetDB().personal.showPower == true end
    POWER_HEIGHT.whyNot = function()
        if not needs() then return why end
        return L["Only while \"%s\" is on."]:format(L["Power bar"])
    end
end
for _, e in ipairs({
    { type = "tab", text = L["Personal resource bar"] },
    { type = "text", text = L["Your health and power in a small bar of their own. Move it in Edit Mode."] },
    Which.Entry(PERSONAL),
    PERSONAL_NOTE,
    Which.Needs(PERSONAL, { type = "dropdown", label = L["Show"], key = "personal.show", choices = SHOW_WHEN,
        tip = L["\"With a target or in combat\" hides it when you are out of combat with nothing targeted."] }),
    Which.Needs(PERSONAL, { type = "slider", label = L["Width"], key = "personal.width", step = 2 }),
    Which.Needs(PERSONAL, { type = "slider", label = L["Health bar height"], key = "personal.height", step = 1 }),
    Which.Needs(PERSONAL, { type = "toggle", label = L["Power bar"], key = "personal.showPower" }),
    POWER_HEIGHT,
}) do options[#options + 1] = e end

host:AddSettingsPage({
    title = "Unit frames",
    options = options,
    onChange = function() apply() end,
})
