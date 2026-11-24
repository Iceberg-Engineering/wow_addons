-- Party and raid frames are honest about what they don't do yet (R3.6,
-- review findings R3UX-01 and R3UX-11): the page says what is missing,
-- and the raid frames can be previewed outside a raid with placeholders
-- laid out as the real buttons would be, built lazily, never touching the
-- secure headers, off when combat starts, with no OnUpdate.
local T = dofile("tests/lib/wow.lua")
local W = T.world
_G.Settings = {
    RegisterCanvasLayoutCategory = function(frame, name) return { frame = frame, name = name } end,
    RegisterAddOnCategory = function() end,
}
_G.GameTooltip = T.newObject("GameTooltip", "GameTooltip")
_G.PartyFrame = T.newObject("Frame", "PartyFrame", UIParent)
_G.CompactRaidFrameManager = T.newObject("Frame", "CompactRaidFrameManager", UIParent)
_G.CompactRaidFrameContainer = T.newObject("Frame", "CompactRaidFrameContainer", UIParent)
W.units.player = { name = "Tester", class = "PRIEST", isPlayer = true, health = 800, maxHealth = 1000,
    power = 500, maxPower = 1000, powerType = 0, level = 60, role = "HEALER" }
T.addon("Fathom_Options")
T.addon("Fathom_Group")
local F = T.loadAddon("Fathom", { modulesOn = true })
T.login()
T.eq(F.Modules.state.Group.status, "loaded", "Group module loads")
local ns = T.world.addons.Fathom_Group.ns
local host = ns.host
local db = host:GetDB()
local headers = ns.raidHeaders
local A = ns.raidAnchor
local Preview = ns.Preview
local function apply()
    ns.Apply()
    T.runStateDrivers()
end

---------------------------------------------------------------------------
-- The page says what is missing
---------------------------------------------------------------------------

local page = F.settingsPages.Group
local sections, section = {}, nil
for _, e in ipairs(page.options) do
    if e.type == "tab" then
        section = { name = e.text }
        sections[e.text] = section
    elseif section then
        section[#section + 1] = e
    end
end
for _, name in ipairs({ "Party", "Raid" }) do
    local first = sections[name][1]
    T.eq(first.type, "text", name .. ": a note first")
    local text = first.text
    for _, word in ipairs({ "debuffs", "dispel", "later version", "the game's frames have them" }) do
        T.check(text:find(word, 1, true) ~= nil, name .. ": the note says " .. word)
    end
    -- Range fading and status icons are there now (3.5).
    T.check(not text:find("range fading", 1, true) and not text:find("status icons", 1, true),
        name .. ": the note no longer says range fading or status icons are missing")
    T.check(text:match("^%u") and text:match("%.$"), name .. ": in whole sentences")
end

---------------------------------------------------------------------------
-- The preview: built lazily, only out of combat
---------------------------------------------------------------------------

local toggle
for _, e in ipairs(sections["Raid layout"]) do
    if e.label == "Preview the raid frames" then toggle = e end
end
T.check(toggle ~= nil and toggle.type == "toggle", "a preview toggle on the Raid layout section")
T.eq(toggle.key, nil, "not a saved setting")
T.check(toggle.tip:find("combat", 1, true) ~= nil, "its tip says combat turns it off")
T.eq(toggle.get(), false, "off at first")
T.eq(_G.FathomGroup_RaidPreview, nil, "nothing built before it is asked for")
T.eq(#Preview.buttons, 0, "no placeholders yet")

-- What the headers are now: the preview must leave them exactly so.
local function headerState()
    local out = {}
    for i, h in ipairs(headers) do
        local keys = {}
        for k, v in pairs(h.attributes) do
            if type(v) ~= "table" then keys[#keys + 1] = k .. "=" .. tostring(v) end
        end
        table.sort(keys)
        local pts = {}
        for _, p in ipairs(h.points) do pts[#pts + 1] = table.concat({ tostring(p[1]), tostring(p[3]), tostring(p[4]), tostring(p[5]) }, ",") end
        out[i] = table.concat(keys, ";") .. "|" .. table.concat(pts, ";") .. "|" .. tostring(h:IsShown())
            .. "|" .. tostring(h.stateDrivers.visibility)
    end
    return table.concat(out, "\n")
end
local function count(t) local n = 0 for _ in pairs(t) do n = n + 1 end return n end

-- In combat it can't start, and nothing is made.
T.enterCombat()
local printed
local realPrint = host.Print
host.Print = function(_, msg) printed = msg end
toggle.set(true)
T.eq(toggle.get(), false, "in combat: not turned on")
T.check(printed and printed:find("combat", 1, true), "and it says why")
T.eq(_G.FathomGroup_RaidPreview, nil, "nothing made in combat")
host.Print = realPrint
T.leaveCombat()

local before = headerState()
W.secureCalls = {}
toggle.set(true)
T.eq(toggle.get(), true, "on out of combat")
local P = _G.FathomGroup_RaidPreview
T.check(P ~= nil and P:IsShown(), "the preview shows")
T.eq(P:GetParent(), A, "over the raid mover, so Edit Mode moves and scales it")
-- The Healer layout puts the party frames over the raid frames' place:
-- the preview draws under them.
T.eq(P:GetFrameStrata(), "LOW", "the preview draws under the frames' usual strata")
T.eq(ns.anchor:GetFrameStrata(), "MEDIUM", "so the party frames stay on top")
T.check(toggle.tip:find("party frames stay on top", 1, true) ~= nil, "and its tip says so")
T.eq(#Preview.buttons, 40, "40 placeholders: a full raid")
for _, b in ipairs(Preview.buttons) do
    T.check(not rawget(b, "protected") and not b.template, "a plain frame of Fathom's")
    T.check(not b:IsMouseEnabled(), "takes no clicks")
end
T.eq(headerState(), before, "the secure headers untouched")
for _, h in ipairs(headers) do T.check(not h:IsShown(), "alone: the real raid frames stay hidden") end
T.eq(#W.secureCalls, 0, "no protected call")

-- No OnUpdate anywhere in it.
local function noUpdate(f)
    if f.scripts.OnUpdate then return false end
    for _, c in ipairs(f.children) do
        if c.scripts and not noUpdate(c) then return false end
    end
    return true
end
T.check(noUpdate(P), "no OnUpdate on the preview or its placeholders")

---------------------------------------------------------------------------
-- Laid out as the raid would be
---------------------------------------------------------------------------

-- Where a frame sits, from its first point, in the raid mover's own
-- coordinates (its top left is 0, 0; y grows upwards).
local FX = { TOPLEFT = 0, LEFT = 0, BOTTOMLEFT = 0, TOP = 0.5, CENTER = 0.5, BOTTOM = 0.5, TOPRIGHT = 1, RIGHT = 1, BOTTOMRIGHT = 1 }
local FY = { TOPLEFT = 0, TOP = 0, TOPRIGHT = 0, LEFT = 0.5, CENTER = 0.5, RIGHT = 0.5, BOTTOMLEFT = 1, BOTTOM = 1, BOTTOMRIGHT = 1 }
local function rect(f)
    if f == A then return 0, 0, A.width, A.height end
    local p = f.points[1]
    if p[1] == "ALL" then return rect(p[2]) end
    local rl, rt, rw, rh = rect(p[2])
    local ax, ay = rl + FX[p[3]] * rw + p[4], rt - FY[p[3]] * rh + p[5]
    return ax - FX[p[1]] * f.width, ay + FY[p[1]] * f.height, f.width, f.height
end

-- A full raid, all eight groups, so every real button shows.
for i = 1, 40 do
    W.units["raid" .. i] = { name = "Member" .. i, class = "MAGE", isPlayer = true, health = 100, maxHealth = 100,
        level = 60, subgroup = math.floor((i - 1) / 5) + 1 }
end
local function compare(what)
    -- The real raid shows: placeholders must sit on the real buttons.
    W.raid, W.groupSize = true, 40
    apply()
    for _, h in ipairs(headers) do T.updateHeader(h) end
    local bad = {}
    for i, b in ipairs(Preview.buttons) do
        local real = headers[math.floor((i - 1) / 5) + 1]:GetAttribute("child" .. ((i - 1) % 5 + 1))
        local l1, t1, w1, h1 = rect(b)
        local l2, t2, w2, h2 = rect(real)
        if l1 ~= l2 or t1 ~= t2 or w1 ~= w2 or h1 ~= h2 then
            bad[#bad + 1] = ("%d: %s,%s %sx%s vs %s,%s %sx%s"):format(i, l1, t1, w1, h1, l2, t2, w2, h2)
        end
    end
    T.eq(table.concat(bad, "; "), "", what .. ": each placeholder where its real button is")
    W.raid, W.groupSize = false, 0
end
-- Every growth, and groups per line from one to all eight.
local function layouts()
    for _, growth in ipairs({ "down", "up", "right", "left" }) do
        for _, per in ipairs({ 1, 3, 4, 8 }) do
            db.raid.growth, db.raid.groupsPerLine = growth, per
            db.raid.spacing, db.raid.groupSpacing, db.raid.width, db.raid.height = 3, 9, 60, 30
            compare(growth .. ", " .. per .. " groups per line")
        end
    end
end
-- (apply() fires no roster event; only T.fire does.)
layouts()
T.check(Preview.IsOn(), "settings changes keep it on and redraw it")
db.raid.growth, db.raid.groupsPerLine, db.raid.spacing, db.raid.groupSpacing = "down", 4, 2, 6
db.raid.width, db.raid.height = 72, 36
apply()
for i = 1, 40 do W.units["raid" .. i] = nil end

-- What a raid button shows: name length and the power bar follow the settings.
local p1 = Preview.buttons[1]
T.eq(p1.name.text, "Player", "the name cut to the raid's name length (6)")
T.check(not p1.power:IsShown(), "no power bar, as the raid default")
db.raid.showPower, db.raid.nameLength = true, 0
apply()
T.check(p1.power:IsShown(), "a power bar once the raid frames have one")
T.eq(p1.name.text, "Player 1", "the whole name at 0")
db.raid.showPower, db.raid.nameLength = false, 6
apply()

---------------------------------------------------------------------------
-- Combat and raids turn it off
---------------------------------------------------------------------------

T.check(P:IsShown(), "still on")
local E = Preview.events
T.check(E:IsEventRegistered("PLAYER_REGEN_DISABLED") and E:IsEventRegistered("GROUP_ROSTER_UPDATE"),
    "while on it listens for combat and the roster")
W.secureCalls = {}
before = headerState()
T.enterCombat()
T.eq(toggle.get(), false, "combat start turns it off")
T.check(not P:IsShown(), "the placeholders hide")
T.eq(#W.secureCalls, 0, "with no protected call")
T.eq(headerState(), before, "and the headers untouched")
toggle.set(true)
T.eq(toggle.get(), false, "it can't come back on in combat")
T.leaveCombat()
T.check(not P:IsShown(), "it stays off after combat")

-- Built once: on again reuses the same frames.
local first = Preview.buttons[1]
toggle.set(true)
T.eq(Preview.buttons[1], first, "the same placeholders again, not new ones")
T.eq(#Preview.buttons, 40, "still 40")
-- Joining a party leaves it; joining a raid turns it off.
W.units.party1 = { name = "Tankard", class = "WARRIOR", isPlayer = true, health = 900, maxHealth = 1000 }
W.groupSize = 2
T.fire("GROUP_ROSTER_UPDATE")
T.check(Preview.IsOn(), "a party: still on")
W.units.party1 = nil
W.units.raid1, W.units.raid2 = W.units.player, { name = "Raider", class = "MAGE", isPlayer = true, health = 1, maxHealth = 1 }
W.raid, W.groupSize = true, 2
T.fire("GROUP_ROSTER_UPDATE")
T.check(not Preview.IsOn() and not P:IsShown(), "a raid: off, the real frames show")
-- In a raid it can't be turned on: greyed, saying why, and refused.
T.eq(toggle.enabledWhen(), false, "in a raid: the toggle is greyed out")
T.check(toggle.whyNot():find("raid", 1, true) ~= nil, "saying you are in a raid")
printed = nil
host.Print = function(_, msg) printed = msg end
toggle.set(true)
host.Print = realPrint
T.check(not Preview.IsOn() and not P:IsShown(), "in a raid: not turned on")
T.check(printed and printed:find("outside a raid", 1, true), "and a chat line says why")
W.units.raid1, W.units.raid2 = nil, nil
W.raid, W.groupSize = false, 0
T.fire("GROUP_ROSTER_UPDATE")
T.runStateDrivers()

-- While off it listens to nothing.
toggle.set(true)
toggle.set(false)
T.eq(count(E.events), 0, "no events while off")

-- Fathom's raid frames switched off: the toggle greys out, and a preview
-- that was on turns off.
toggle.set(true)
ns.SetWhich("raid", "game")
T.check(not Preview.IsOn() and not P:IsShown(), "the game's raid frames chosen: the preview turns off")
T.eq(toggle.enabledWhen(), false, "and its toggle is greyed out")
T.check(toggle.whyNot():find("Raid frames shown", 1, true) ~= nil, "saying which choice to change")
toggle.set(true)
T.check(not Preview.IsOn(), "it can't be turned on then")
ns.SetWhich("raid", "fathom")
T.eq(toggle.enabledWhen(), true, "Fathom's again: the toggle comes back")

-- The settings window's toggle follows when combat turns it off.
SlashCmdList.FATHOM("")
local Options = T.world.addons.Fathom_Options.ns.Options
Options.Show("Group", 4)
toggle.set(true)
local widget
for i, e in ipairs(Options.pages.Group.entries) do
    if e == toggle then widget = Options.pages.Group.controls[i] end
end
T.check(widget ~= nil and widget:IsOn(), "the window's toggle shows it on")
local redrawn = 0
local realRefresh = widget.Refresh
widget.Refresh = function(self) redrawn = redrawn + 1 return realRefresh(self) end
T.enterCombat()
T.check(redrawn > 0 and not widget:IsOn(), "combat turning it off redraws the window's toggle")
T.leaveCombat()

T.done("raid_preview")
