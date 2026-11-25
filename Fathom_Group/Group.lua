-- Fathom_Group: the party header, following profile and theme changes,
-- group events for every button (party and raid), the settings page and
-- the party frames' Edit Mode mover. The raid headers are in Raid.lua.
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

-- The Edit Mode mover: a plain frame as big as five buttons, with the
-- header inside it (so the Edit Mode scale reaches the buttons), pinned
-- to the side the frames grow from. Moving it waits for combat to end,
-- as the bridge does for every frame.
local anchor = CreateFrame("Frame", "FathomGroup_PartyAnchor", UIParent)
local header = CreateFrame("Frame", "FathomGroup_Party", anchor, "SecureGroupHeaderTemplate")
ns.anchor, ns.header = anchor, header
header:SetAttribute("template", "SecureUnitButtonTemplate")
header:SetAttribute("templateType", "Button")
header:SetAttribute("initialConfigFunction", ns.INIT) -- Button.lua
-- Buttons the header makes go to Clique's header too (the INIT snippet).
Fathom.ClickCast.AttachHeader(header)
-- CallMethod target (our own frame): set up the button named.
function header.InitButton(_, name)
    local f = name and _G[name]
    if f then ns.NewButton(f, "party") end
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
    ns.ClearButtonPoints(header)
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
    for _, b in ipairs(ns.kindButtons.party) do b.frame:SetSize(w, h) end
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

-- Settings for party and raid alike that change only the buttons.
local SHARED_KEYS = {
    classColours = true, heals = true, splitHeals = true, absorbs = true, healAbsorbs = true,
    rangeFade = true, rangeAlpha = true, readyCheck = true, statusIcons = true,
}

local function apply()
    local db = host:GetDB()
    for _, b in ipairs(ns.buttons) do b:Layout() end
    host:RunOutOfCombat(configure, "party")
    host:RunOutOfCombat(ns.ConfigureRaid, "raid")
    ns.Preview.Refresh() -- plain frames of Fathom's: no need to wait
    ns.Auras.Apply(nil, true) -- buffs and debuffs (3.4): made only once wanted
    -- The game's frames hide with or without Fathom's.
    ns.Hide.Apply({ party = db.party.hideGame, raid = db.raid.hideGame, raidTools = db.raidTools.hideGame })
end
ns.Apply = apply

-- One setting changed on the settings page (R3.15, review P3-08): only
-- what it moved is redone, so a slider dragged through 30 steps a second
-- costs one kind's buttons, not all 45 buttons and nine headers.
--   header keys    the headers of that kind (party or raid) only, out of
--                  combat; buttons are sized there too
--   button keys    the inner layout of that kind's buttons only
--   shared keys    (class colours, heals and absorbs) every button's
--                  layout, no header
--   aura keys      (party.auras.*, raid.auras.*) that kind's buffs and
--                  debuffs only (Auras.lua); width also sets their rows' width
-- Anything else (a key this doesn't know) applies everything, as a
-- profile change does.
local HEADER_KEYS = {
    enabled = true, showPlayer = true, showSolo = true, sortByRole = true, sortBy = true,
    growth = true, spacing = true, groupsPerLine = true, groupSpacing = true,
}
local BOTH_KEYS = { width = true, height = true } -- the header's size and the buttons' layout
local BUTTON_KEYS = {
    showPower = true, powerHeight = true, showName = true, showRole = true, showRaidIcon = true,
    showLeader = true, nameLength = true,
}
local function applyKey(key)
    local kind, sub = tostring(key):match("^(%a+)%.(.+)$")
    if (kind == "party" or kind == "raid") and sub:find("^auras%.") then
        -- Only the icon size and the icons' tooltips redraw the icons
        -- themselves (the rest are container calls; a row switched on
        -- draws its new icons anyway).
        ns.Auras.Apply(kind, sub == "auras.size" or sub == "auras.tooltips")
        return
    end
    if (kind == "party" or kind == "raid") and (HEADER_KEYS[sub] or BOTH_KEYS[sub] or BUTTON_KEYS[sub]) then
        if BUTTON_KEYS[sub] or BOTH_KEYS[sub] then
            for _, b in ipairs(ns.kindButtons[kind]) do b:Layout() end
        end
        if HEADER_KEYS[sub] or BOTH_KEYS[sub] then
            host:RunOutOfCombat(kind == "party" and configure or ns.ConfigureRaid, kind)
        end
        if sub == "width" or sub == "enabled" then ns.Auras.Apply(kind) end
        if kind == "raid" then ns.Preview.Refresh() end
        return
    end
    if SHARED_KEYS[key] then
        for _, b in ipairs(ns.buttons) do b:Layout() end
        ns.Preview.Refresh()
        return
    end
    apply()
end
ns.ApplyKey = applyKey

-- Where the party frames go: top left by default (the wizard's Damage
-- layout); in its other layout presets (Fathom/Wizard.lua, the core's
-- EditMode.ApplyPreset) lower centre for healers, in the middle the
-- Healer layout leaves to group frames, and left of centre for tanks,
-- near the fight, above the game's player frame.
ns.PRESETS = {
    Healer = { "BOTTOM", 0, 207 }, -- just above the pet and stance bars (R4.10)
    Tank = { "CENTER", -416, 88 }, -- above the game's player frame (R4.10)
}
host:AddMovable(anchor, "party", { label = L["Party frames"], point = "TOPLEFT", x = 20, y = -200, presets = ns.PRESETS })

apply()
host:On("PROFILE_CHANGED", apply)
host:On("LIMITS_CHANGED", apply) -- a limit clamped a setting (Host:SetLimits)
host:On("THEME_CHANGED", function()
    for _, b in ipairs(ns.buttons) do b:Style() end
    ns.Preview.Refresh()
    ns.Auras.Style()
end)

-- Group changes: roles, markers and the leader change. These are rare
-- group-wide events, so every shown button with a unit updates (at most
-- 45; hidden ones catch up on OnShow). Per-unit changes come through each
-- button's own unit events.
--
-- Roster changes (the same unit token now someone else): each header sets
-- its buttons' unit again on GROUP_ROSTER_UPDATE, and Button:SetUnit
-- redraws only a button whose person changed. As a safety net in case the
-- client skips OnAttributeChanged for an unchanged value, each shown
-- button is also checked once at the next frame (Button:MarkRoster, so a
-- burst of roster events is one check): redrawn only when its unit's GUID
-- differs from the one it drew, or either is secret or unknown. A roster
-- event where nobody changed redraws nothing.
--
-- Range fading and status icons (3.5), as the game's CompactUnitFrame:
-- each button listens for its own UNIT_IN_RANGE_UPDATE (Button.lua); here,
-- a light range refresh on roster changes and when your target changes,
-- and the group-wide events the game's frames take with RegisterEvent and
-- match by unit: ready checks, incoming summons and resurrections. An
-- event this client doesn't know is not registered (C_EventUtils), and
-- one whose API is missing isn't either.
local events = CreateFrame("Frame")
local function known(e)
    local C = _G.C_EventUtils
    if C and C.IsEventValid then return C.IsEventValid(e) and true or false end
    return true
end
local EVENTS = { "GROUP_ROSTER_UPDATE", "PLAYER_ROLES_ASSIGNED", "RAID_TARGET_UPDATE", "PARTY_LEADER_CHANGED",
    "PLAYER_ENTERING_WORLD", "PLAYER_TARGET_CHANGED" }
if _G.GetReadyCheckStatus then
    for _, e in ipairs({ "READY_CHECK", "READY_CHECK_CONFIRM", "READY_CHECK_FINISHED" }) do EVENTS[#EVENTS + 1] = e end
end
if _G.UnitHasIncomingResurrection then EVENTS[#EVENTS + 1] = "INCOMING_RESURRECT_CHANGED" end
if _G.C_IncomingSummon then EVENTS[#EVENTS + 1] = "INCOMING_SUMMON_CHANGED" end
for _, e in ipairs(EVENTS) do
    if known(e) then events:RegisterEvent(e) end
end

-- Events about one unit: only the button showing that token.
local FOR_UNIT = {
    READY_CHECK_CONFIRM = "UpdateReadyCheck",
    INCOMING_RESURRECT_CHANGED = "MarkStatus",
    INCOMING_SUMMON_CHANGED = "MarkStatus",
}

-- After a ready check ends, the answers stay for as long as the game's
-- frames keep them (CUF_READY_CHECK_DECAY_TIME, 11 seconds), then go. A
-- new check meanwhile starts afresh (the generation counter drops the
-- old timer).
ns.READY_CHECK_LINGER = 11
local readyGen = 0
local function readyCheckGone(gen)
    if gen ~= readyGen then return end
    ns.readyCheckOver = nil
    for _, b in ipairs(ns.buttons) do
        if b.ready then
            b.ready = nil
            b:UpdateReadyCheck()
        end
    end
end

events:SetScript("OnEvent", function(_, event, unit)
    local method = FOR_UNIT[event]
    if method then
        if type(unit) ~= "string" then return end
        for _, b in ipairs(ns.buttons) do
            if b.unit == unit and b.frame:IsVisible() then b[method](b) end
        end
        return
    end
    if event == "READY_CHECK" then
        readyGen = readyGen + 1
        ns.readyCheckOver = nil
    elseif event == "READY_CHECK_FINISHED" then
        readyGen = readyGen + 1
        ns.readyCheckOver = true
        -- No answer is not ready, on hidden buttons too (they show it if
        -- they appear during the linger).
        for _, b in ipairs(ns.buttons) do
            if b.ready == "waiting" then b.ready = "notready" end
        end
        local gen = readyGen
        C_Timer.After(ns.READY_CHECK_LINGER, function() readyCheckGone(gen) end)
    end
    for _, b in ipairs(ns.buttons) do
        if b.unit and b.frame:IsVisible() then
            if event == "GROUP_ROSTER_UPDATE" then
                b:MarkRoster()
            elseif event == "RAID_TARGET_UPDATE" then
                b:UpdateMarker()
            elseif event == "PARTY_LEADER_CHANGED" then
                b:UpdateLeader()
            elseif event == "PLAYER_TARGET_CHANGED" then
                b:MarkRange()
            elseif event == "READY_CHECK" then
                b:UpdateReadyCheck()
            elseif event == "READY_CHECK_FINISHED" then
                b:FinishReadyCheck()
            else
                b:Update()
            end
        end
    end
end)

---------------------------------------------------------------------------
-- Settings
---------------------------------------------------------------------------

-- Which shows (the core's choice, Fathom/Which.lua): Fathom's party and
-- raid frames, the game's, both or neither; the game's raid tools (Fathom
-- has no panel of its own for them) or none.
local Which = Fathom.Which
local WHICH = {
    party = {
        tip = L["The game's party frames include its raid-style party frames. A game frame you hide comes back only after a reload."],
        reloadNote = L["The game's party frames come back after a /reload."],
    },
    raid = {
        tip = L["Hiding the game's raid frames keeps its raid tools at the left edge of the screen; you choose those below. A game frame you hide comes back only after a reload."],
        reloadNote = L["The game's raid frames come back after a /reload."],
    },
    raidTools = {
        gameOnly = true,
        tip = L["The game's raid tools sit at the left edge of the screen in a group: raid markers, ready check and role check. {name} has none of its own yet, so hiding them leaves you without them. They come back only after a reload."],
        reloadNote = L["The game's raid tools come back after a /reload."],
    },
}
local function which(key, label)
    local w = WHICH[key]
    return {
        label = label, tip = w.tip, gameOnly = w.gameOnly, reloadNote = w.reloadNote,
        settings = function() return host:GetDB()[key] end, apply = apply,
        wasHidden = function() return ns.Hide.WasHidden(key) end, host = host, noun = "frames", plural = true,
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
-- Heal prediction and absorbs (3.3): one set for party and raid, in the
-- Healing section. Click-casting has a section of its own after it (R3.5:
-- sections are listed in the settings window's side list, so a seventh one
-- costs no room on the page).
local HEALING = {
    { type = "header", text = L["Heals and absorbs"] },
    { type = "toggle", label = L["Incoming heals"], key = "heals",
        tip = L["Heals on their way to someone show after their health, so you can see what will land. The colours come from your theme, and you can change them on the Themes page."] },
    { type = "toggle", label = L["Your heals apart from others'"], key = "splitHeals",
        tip = L["Your own incoming heals show in one colour and everyone else's in another. If the game keeps the amounts secret and can't split them itself, they show together."] },
    { type = "toggle", label = L["Absorb shields"], key = "absorbs",
        tip = L["Shields that soak up damage show after the health and incoming heals. A shield bigger than the missing health lights up the end of the bar."] },
    { type = "toggle", label = L["Heal absorbs"], key = "healAbsorbs",
        tip = L["Effects that soak up healing show over the end of the health, so you can see how much healing they will take."] },
}

local SORT_CHOICES = {
    { value = "group", text = L["By raid group"] },
    { value = "role", text = L["Tanks, then healers, then damage"] },
}

-- Click-casting (3.6): which system sets the clicks, and a way into the
-- game's Click Bindings. The note is worked out when the page is drawn and
-- again each time it shows (a click-casting addon may load after this
-- module); the page keeps room for the longest of the notes (variants).
local ClickCast = Fathom.ClickCast
local CLICK_ORDER = { "clique", "addon", "game", "none" }
local CLICK_NOTES = {
    clique = L["Clique is loaded, so it sets the clicks on {name}'s unit, party and raid frames. Change them in Clique's settings. A frame on Clique's blacklist keeps {name}'s own clicks."],
    addon = L["A click-casting addon is loaded, so it sets the clicks on {name}'s unit, party and raid frames. Change them in that addon's settings."],
    game = L["The game's Click Bindings work on {name}'s unit, party and raid frames, as on the game's own frames. The button below opens them."],
    none = L["This game has no Click Bindings of its own. A click-casting addon such as Clique works on {name}'s unit, party and raid frames."],
}
function ns.ClickNote() return CLICK_NOTES[ClickCast.Active()] or CLICK_NOTES.none end
local clickVariants = {}
for i, k in ipairs(CLICK_ORDER) do clickVariants[i] = CLICK_NOTES[k] end
local clickNote = { type = "text", text = "", variants = clickVariants, refresh = function(w) w:SetText(ns.ClickNote()) end }
function ns.OpenClickBindings()
    local ok, why = ClickCast.OpenGame()
    if ok then return true end
    if why == "combat" then
        host:Print(L["The game's Click Bindings open only out of combat. Try again once the fight is over."])
    else
        host:Print(L["The game's Click Bindings window could not be opened."])
    end
    return false
end

-- Range fading and status icons (3.5): one set for party and raid.
local RANGE = {
    { type = "header", text = L["Out of range"] },
    { type = "toggle", label = L["Fade people who are out of range"], key = "rangeFade",
        tip = L["Party and raid members too far away for most healing spells (about 40 yards) fade, as on the game's raid frames. Your own frame never fades."] },
    { type = "slider", label = L["How much they show when out of range"], key = "rangeAlpha", step = 5, format = "%d%%",
        tip = L["Lower is fainter. At 40% they are easy to tell apart and still readable."] },
    { type = "header", text = L["Status icons"] },
    { type = "toggle", label = L["Ready check answers"], key = "readyCheck",
        tip = L["During a ready check, a tick, a cross or a question mark in the middle of each frame. They stay a few seconds after the check ends."] },
    { type = "toggle", label = L["Summons, resurrections and phasing"], key = "statusIcons",
        tip = L["An icon in the middle of a frame when someone is being summoned or resurrected, or is nearby but in another phase. If the game keeps this hidden in a fight, no icon shows."] },
}

-- The raid frames' preview (Preview.lua): not a saved setting.
local PREVIEW = { type = "toggle", label = L["Preview the raid frames"],
    get = function() return ns.Preview.IsOn() end, set = function(v) ns.Preview.Set(v) end,
    refresh = function(w) ns.Preview.SetToggle(w) end,
    tip = L["Shows 40 placeholder frames where your raid frames go, laid out as a full raid, so you can set them up outside a raid. Your party frames stay on top where the two overlap. It turns off when combat starts or you join a raid, and is never saved."] }

-- The sliders' ranges are ns.LIMITS (Setup.lua).
local options = {
    { type = "text", text = L["Move the party and raid frames in Edit Mode (Esc > Edit Mode), or pick a Damage, Healer or Tank layout for all of {name}'s frames with /fathom wizard. Settings follow your profile."] },
    { type = "tab", text = L["Party"] },
    Which.Entry(which("party", L["Party frames shown"])),
    { type = "toggle", label = L["Show yourself too"], key = "party.showPlayer" },
    { type = "toggle", label = L["Show your frame when you are not in a group"], key = "party.showSolo",
        tip = L["Useful for setting the frames up. While this is on, you also see yourself in your party frames."] },
    { type = "toggle", label = L["Tanks first, then healers, then damage"], key = "party.sortByRole" },
    { type = "dropdown", label = L["The frames line up"], key = "party.growth", choices = GROWTH_CHOICES },
    { type = "slider", label = L["Space between frames"], key = "party.spacing", step = 1 },
    { type = "tab", text = L["Party size"] },
    { type = "slider", label = L["Width"], key = "party.width", step = 2 },
    { type = "slider", label = L["Height"], key = "party.height", step = 1 },
    { type = "toggle", label = L["Power bar"], key = "party.showPower" },
    { type = "slider", label = L["Power bar height"], key = "party.powerHeight", step = 1 },
    { type = "toggle", label = L["Name"], key = "party.showName" },
    { type = "toggle", label = L["Role icon"], key = "party.showRole" },
    { type = "toggle", label = L["Raid target marker"], key = "party.showRaidIcon" },
    { type = "toggle", label = L["Party leader's crown"], key = "party.showLeader" },
    { type = "toggle", label = L["Health in class colours"], key = "classColours" },
    { type = "tab", text = L["Raid"] },
    Which.Entry(which("raid", L["Raid frames shown"])),
    Which.Entry(which("raidTools", L["Raid tools shown"])),
    { type = "dropdown", label = L["Sort the raid"], key = "raid.sortBy", choices = SORT_CHOICES,
        tip = L["By raid group, each group has its own block. By role, the whole raid is sorted and filled into blocks of five."] },
    { type = "toggle", label = L["Role icon"], key = "raid.showRole" },
    { type = "toggle", label = L["Raid target marker"], key = "raid.showRaidIcon" },
    { type = "toggle", label = L["Raid leader's crown and assistants' flags"], key = "raid.showLeader" },
    { type = "tab", text = L["Raid layout"] },
    PREVIEW,
    { type = "dropdown", label = L["The frames in a group line up"], key = "raid.growth", choices = GROWTH_CHOICES },
    { type = "slider", label = L["Groups per line"], key = "raid.groupsPerLine", step = 1,
        tip = L["How many groups sit next to each other before the next line starts. Frames that line up downwards or upwards put the groups side by side; frames that line up sideways stack them."] },
    { type = "slider", label = L["Space between frames"], key = "raid.spacing", step = 1 },
    { type = "slider", label = L["Space between groups"], key = "raid.groupSpacing", step = 1 },
    { type = "tab", text = L["Raid size"] },
    { type = "slider", label = L["Width"], key = "raid.width", step = 2 },
    { type = "slider", label = L["Height"], key = "raid.height", step = 1 },
    { type = "toggle", label = L["Power bar"], key = "raid.showPower" },
    { type = "slider", label = L["Power bar height"], key = "raid.powerHeight", step = 1 },
    { type = "toggle", label = L["Name"], key = "raid.showName" },
    { type = "slider", label = L["Letters of the name"], key = "raid.nameLength", step = 1,
        tip = L["At 0 the name shows as far as it fits. In combat the game may keep names secret, and then they show whole."] },
}
-- Buffs, debuffs and the dispel highlight (3.4, Auras.lua): a tab each.
for _, kind in ipairs({ "party", "raid" }) do
    for _, e in ipairs(ns.Auras.Entries(kind)) do options[#options + 1] = e end
end
options[#options + 1] = { type = "tab", text = L["Healing"] }
for _, e in ipairs(HEALING) do options[#options + 1] = e end
options[#options + 1] = { type = "tab", text = L["Range and status"] }
for _, e in ipairs(RANGE) do options[#options + 1] = e end
options[#options + 1] = { type = "tab", text = L["Click-casting"] }
options[#options + 1] = clickNote
options[#options + 1] = { type = "text", text = L["Without a binding, left-click targets and right-click opens the unit menu. A click-casting binding on the same click takes its place."] }
-- The button only where the game has Click Bindings.
if ClickCast.GameAvailable() then
    options[#options + 1] = { type = "button", label = L["Open the game's Click Bindings"], onClick = function() ns.OpenClickBindings() end }
end
-- The party and raid settings change only Fathom's frames: greyed out,
-- saying so, with the game's or hidden (Which.Needs). Health in class
-- colours and the heals and absorbs are for both, so they grey only while
-- neither is Fathom's.
local SHARED = SHARED_KEYS
do
    local party, raid = which("party", L["Party frames shown"]), which("raid", L["Raid frames shown"])
    local either = { any = { party, raid } }
    for _, e in ipairs(options) do
        local k = type(e.key) == "string" and e.key:match("^(%a+)%.")
        if k == "party" then Which.Needs(party, e)
        elseif k == "raid" then Which.Needs(raid, e)
        elseif SHARED[e.key] then Which.Needs(either, e) end
    end
    -- ... and the buffs and debuffs settings with the rows they change.
    ns.Auras.Grey(options)
    Which.Needs(raid, PREVIEW) -- placeholders for Fathom's raid frames
    -- ... and only outside a raid, where the real ones show.
    local needs, why = PREVIEW.enabledWhen, PREVIEW.whyNot
    PREVIEW.enabledWhen = function() return needs() and not IsInRaid() end
    PREVIEW.whyNot = function()
        if not needs() then return why end
        return L["You are in a raid, so your real raid frames show."]
    end
end
host:AddSettingsPage({
    title = L["Party and raid frames"],
    options = options,
    onChange = function(_, key) applyKey(key) end,
})
