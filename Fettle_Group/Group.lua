-- Fettle_Group: the party header, following profile and theme changes,
-- the settings page and the Edit Mode mover.
--
-- The party frames are the buttons of one SecureGroupHeaderTemplate
-- header (DESIGN.md, "Group frames"). The game's secure code shows and
-- hides the buttons and sets their units as people join and leave, so
-- that works in combat. A state driver shows the header in a party (not
-- a raid), or also when alone if the player asks. All five buttons are
-- made before any combat; the initialConfigFunction snippet sets up any
-- button the header makes later. Everything else that touches the header
-- (its settings, its place) waits until combat ends.

local _, ns = ...
local host = ns.host
local L = host.L

local MAX = 5 -- you and four others

-- Shown in a party that isn't a raid (and alone too, for setting up).
ns.VISIBILITY = "[group:party,nogroup:raid] show; hide"
ns.VISIBILITY_SOLO = "[group:party,nogroup:raid] show; [nogroup] show; hide"

-- Growth: which point of the header the first button sits at, and the
-- direction the next ones go.
local GROWTH = {
    down = { "TOP", 0, -1 },
    up = { "BOTTOM", 0, 1 },
    right = { "LEFT", 1, 0 },
    left = { "RIGHT", -1, 0 },
}

-- Run by the game's secure code on each button the header makes, in
-- combat too: size, clicks (left targets, right opens the unit menu),
-- then Fettle's own drawing (Button.lua) through CallMethod.
local INIT = [[
    local header = self:GetParent()
    self:SetWidth(header:GetAttribute("buttonWidth"))
    self:SetHeight(header:GetAttribute("buttonHeight"))
    self:SetAttribute("*type1", "target")
    self:SetAttribute("*type2", "togglemenu")
    header:CallMethod("InitButton", self:GetName())
]]

-- The Edit Mode mover: a plain frame as big as five buttons, with the
-- header inside it (so the Edit Mode scale reaches the buttons), pinned
-- to the side the frames grow from. Moving it waits for combat to end,
-- as the bridge does for every frame.
local anchor = CreateFrame("Frame", "FettleGroup_PartyAnchor", UIParent)
local header = CreateFrame("Frame", "FettleGroup_Party", anchor, "SecureGroupHeaderTemplate")
ns.anchor, ns.header = anchor, header
header:SetAttribute("template", "SecureUnitButtonTemplate")
header:SetAttribute("templateType", "Button")
header:SetAttribute("initialConfigFunction", INIT)
-- CallMethod target (our own frame): set up the button named.
function header.InitButton(_, name)
    local f = name and _G[name]
    if f then ns.NewButton(f) end
end

-- Make all five buttons (out of combat, once), so nothing protected is
-- made in a fight: shown alone with you in it, a starting index of -3
-- asks for five.
local spawned = false
local function spawn()
    spawned = true
    header:SetAttribute("showSolo", true)
    header:SetAttribute("showPlayer", true)
    header:SetAttribute("startingIndex", 2 - MAX)
    header:Show()
    header:SetAttribute("startingIndex", 1)
    header:Hide()
end

-- The header's settings, size and place. Out of combat only.
local function configure()
    local s = host:GetDB().party
    local g = GROWTH[s.growth] or GROWTH.down
    local w, h, gap = s.width, s.height, s.spacing
    -- The header updates on each change while shown: hide it meanwhile.
    UnregisterStateDriver(header, "visibility")
    header:Hide()
    header:SetAttribute("showRaid", false)
    header:SetAttribute("showParty", true)
    -- Alone, the game's header lists you only with showPlayer on, so
    -- "show your frame when you are not in a group" shows you in your
    -- party too while it is on (its tooltip says so).
    local showPlayer = (s.showPlayer or s.showSolo) and true or false
    header:SetAttribute("showPlayer", showPlayer)
    header:SetAttribute("showSolo", s.showSolo and true or false)
    header:SetAttribute("sortMethod", "INDEX")
    header:SetAttribute("groupBy", s.sortByRole and "ASSIGNEDROLE" or nil)
    header:SetAttribute("groupingOrder", "TANK,HEALER,DAMAGER,NONE")
    header:SetAttribute("unitsPerColumn", MAX)
    header:SetAttribute("maxColumns", 1)
    header:SetAttribute("point", g[1])
    header:SetAttribute("xOffset", g[2] * gap)
    header:SetAttribute("yOffset", g[3] * gap)
    header:SetAttribute("buttonWidth", w)
    header:SetAttribute("buttonHeight", h)
    for _, b in ipairs(ns.buttons) do b.frame:SetSize(w, h) end
    if g[2] ~= 0 then
        anchor:SetSize(MAX * w + (MAX - 1) * gap, h)
    else
        anchor:SetSize(w, MAX * h + (MAX - 1) * gap)
    end
    header:SetSize(w, h)
    header:ClearAllPoints()
    header:SetPoint(g[1], anchor, g[1], 0, 0)
    if not spawned then
        spawn()
        header:SetAttribute("showSolo", s.showSolo and true or false)
        header:SetAttribute("showPlayer", showPlayer)
    end
    if s.enabled then
        RegisterStateDriver(header, "visibility", s.showSolo and ns.VISIBILITY_SOLO or ns.VISIBILITY)
    end
end

local function apply()
    local db = host:GetDB()
    for _, b in ipairs(ns.buttons) do b:Layout() end
    host:RunOutOfCombat(configure, "party")
    -- The game's frames hide with or without Fettle's.
    ns.Hide.Apply({ party = db.party.hideGame, raid = db.raid.hideGame })
end
ns.Apply = apply

-- Where the party frames go: top left by default (the wizard's Damage
-- layout); in its other layout presets (Fettle/Wizard.lua, the core's
-- EditMode.ApplyPreset) lower centre for healers, in the middle the
-- Healer layout leaves to group frames, and left of centre for tanks,
-- near the fight.
ns.PRESETS = {
    Healer = { "BOTTOM", 0, 200 },
    Tank = { "CENTER", -480, 0 },
}
host:AddMovable(anchor, "party", { label = L["Party frames"], point = "TOPLEFT", x = 20, y = -200, presets = ns.PRESETS })

apply()
host:On("PROFILE_CHANGED", apply)
host:On("THEME_CHANGED", function()
    for _, b in ipairs(ns.buttons) do b:Style() end
end)

-- Group changes: the same unit token can now be someone else, roles and
-- markers change. At most five buttons, so all of them update.
local events = CreateFrame("Frame")
for _, e in ipairs({ "GROUP_ROSTER_UPDATE", "PLAYER_ROLES_ASSIGNED", "RAID_TARGET_UPDATE", "PLAYER_ENTERING_WORLD" }) do
    events:RegisterEvent(e)
end
events:SetScript("OnEvent", function(_, event)
    for _, b in ipairs(ns.buttons) do
        if event == "RAID_TARGET_UPDATE" then b:UpdateMarker() else b:Update() end
    end
end)

---------------------------------------------------------------------------
-- Settings
---------------------------------------------------------------------------

-- Which shows (the core's choice, Fettle/Which.lua): Fettle's party
-- frames, the game's, both or neither; the game's raid frames or none
-- until Fettle has its own (3.2).
local Which = Fettle.Which
local WHICH = {
    party = {
        tip = L["The game's party frames include its raid-style party frames. A game frame you hide comes back only after a reload."],
        reloadNote = L["The game's party frames come back after a /reload."],
    },
    raid = {
        gameOnly = true,
        tip = L["Hiding the game's raid frames also hides its raid tools at the left edge of the screen (markers and ready check). They come back only after a reload."],
        reloadNote = L["The game's raid frames come back after a /reload."],
    },
}
local function which(key, label)
    local w = WHICH[key]
    return {
        label = label, tip = w.tip, gameOnly = w.gameOnly, reloadNote = w.reloadNote,
        settings = function() return host:GetDB()[key] end, apply = apply,
        wasHidden = function() return ns.Hide.WasHidden(key) end, host = host, noun = "frames",
    }
end
function ns.Which(key) return Which.Get(host:GetDB()[key]) end
function ns.SetWhich(key, v) Which.Change(which(key), v) end

local GROWTH_CHOICES = {
    { value = "down", text = L["Downwards"] },
    { value = "up", text = L["Upwards"] },
    { value = "right", text = L["To the right"] },
    { value = "left", text = L["To the left"] },
}

host:AddSettingsPage({
    title = L["Party frames"],
    options = {
        { type = "text", text = L["Move the party frames in Edit Mode (Esc > Edit Mode), or pick a Damage, Healer or Tank layout for all of Fettle's frames with /fettle wizard. Settings follow your profile."] },
        { type = "tab", text = L["Party"] },
        Which.Entry(which("party", L["Party frames shown"])),
        { type = "toggle", label = L["Show yourself too"], key = "party.showPlayer" },
        { type = "toggle", label = L["Show your frame when you are not in a group"], key = "party.showSolo",
            tip = L["Useful for setting the frames up. While this is on, you also see yourself in your party frames."] },
        { type = "toggle", label = L["Tanks first, then healers, then damage"], key = "party.sortByRole" },
        { type = "dropdown", label = L["The frames line up"], key = "party.growth", choices = GROWTH_CHOICES },
        { type = "slider", label = L["Space between frames"], key = "party.spacing", min = 0, max = 20, step = 1 },
        { type = "tab", text = L["Size and bars"] },
        { type = "slider", label = L["Width"], key = "party.width", min = 60, max = 300, step = 2 },
        { type = "slider", label = L["Height"], key = "party.height", min = 20, max = 100, step = 1 },
        { type = "toggle", label = L["Power bar"], key = "party.showPower" },
        { type = "slider", label = L["Power bar height"], key = "party.powerHeight", min = 2, max = 20, step = 1 },
        { type = "toggle", label = L["Name"], key = "party.showName" },
        { type = "toggle", label = L["Role icon"], key = "party.showRole" },
        { type = "toggle", label = L["Raid target marker"], key = "party.showRaidIcon" },
        { type = "toggle", label = L["Health in class colours"], key = "classColours" },
        { type = "tab", text = L["Raid frames"] },
        { type = "text", text = L["Fettle's own raid frames come later. Until then you can keep the game's raid frames or hide them."] },
        Which.Entry(which("raid", L["Raid frames shown"])),
    },
    onChange = function() apply() end,
})
