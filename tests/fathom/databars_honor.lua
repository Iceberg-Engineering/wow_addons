-- The honor bar (roadmap 5.9): WoW Forever's PvP rank (a renown faction,
-- ID 2800, read with C_MajorFactions.GetMajorFactionProgressionInfo, as
-- forever Blizzard_UIPanels_Game/Camelot/PVPRankFrame.lua reads it), the
-- honor level where the client has that instead (live: UnitHonor,
-- UnitHonorMax, UnitHonorLevel, as the game's HonorBar), off by default,
-- its events only while on, the rank's title, the week's cap, the tooltip,
-- secret values, the settings tab and its place on screen.
local T = dofile("tests/lib/wow.lua")
local Secret = T.Secret
local W

local function world(opts)
    T.settingsStub()
    T.installTooltip()
    T.installDataBars(opts)
    W = T.world
    W.player.level = 42
end

world()
T.strictFrames = true
-- The rank titles, as the game's global strings have them.
_G.PVP_RANK_10_1 = "Knight"
_G.PVP_RANK_10_0 = "Stone Guard"
_G.PVP_RANK_5_1 = "Private"
_G.PVP_RANK_5_1_FEMALE = "Private (f)"
W.xp.cur, W.xp.max = 1200, 4000
W.progression[2800] = { renownLevel = 6, renownReputationEarned = 250, renownLevelThreshold = 1000, maxLevel = 14,
    currentWeekProgressiveMaxLevel = 8, previousWeekProgressiveMaxLevel = 7, weekNumber = 3 }

T.addon("Fathom_Options")
T.addon("Fathom_DataBars")
local F = T.loadAddon("Fathom", { modulesOn = true })
T.login()
local ns = W.addons.Fathom_DataBars.ns
local host = ns.host
local db = host:GetDB()
local honor = ns.honorBar
local tip = T.tooltip

local function tipHas(words)
    for _, l in ipairs(tip.lines) do if l == words then return true end end
    return false
end

---------------------------------------------------------------------------
-- Off by default: nothing shown, nothing listened to.
---------------------------------------------------------------------------
T.eq(db.honor.show, false, "off by default")
T.check(not honor.frame:IsShown() and not honor:IsShowing(), "no honor bar")
T.eq(next(honor.events.events), nil, "no events while off")
T.check(ns.xpBar:IsShowing(), "the XP bar is unaffected")

---------------------------------------------------------------------------
-- On: WoW Forever's rank.
---------------------------------------------------------------------------
local page = F.settingsPages.DataBars
db.honor.show = true
page.onChange(host, "honor.show", true)
T.check(honor:IsShowing(), "ticked: the honor bar shows")
local ev = honor.events.events
T.check(ev.UPDATE_FACTION and ev.MAJOR_FACTION_RENOWN_LEVEL_CHANGED and ev.PLAYER_ENTERING_WORLD
    and ev.HONOR_XP_UPDATE and ev.HONOR_LEVEL_UPDATE, "listens for the rank and honor events")
T.eq(type(ev.HONOR_XP_UPDATE) == "table" and ev.HONOR_XP_UPDATE[1], "player", "HONOR_XP_UPDATE for the player only")
T.check(not ev.PLAYER_XP_UPDATE, "no XP events")
for _, f in ipairs(T.frames) do
    T.check(f.scripts.OnUpdate == nil, "no OnUpdate on any frame (" .. tostring(f.name) .. ")")
end
T.eq(honor.fill.min .. "," .. honor.fill.max .. "," .. honor.fill.value, "0,1000,250", "rank points out of the next rank's")
T.eq(honor.text.text, "Knight 25%", "the rank's title before the numbers")
T.eq(table.concat({ honor.fill.barColor[1], honor.fill.barColor[2], honor.fill.barColor[3] }, ","), "0.9,0.45,0.1",
    "in the honor orange")
T.eq(honor.text.font ~= nil, true, "the text has its font")

-- Points come with UPDATE_FACTION.
W.progression[2800].renownReputationEarned = 600
T.fire("UPDATE_FACTION")
T.eq(honor.text.text, "Knight 60%", "updates on UPDATE_FACTION")
W.progression[2800].renownLevel, W.progression[2800].renownReputationEarned = 7, 100
T.fire("MAJOR_FACTION_RENOWN_LEVEL_CHANGED", 2800)
T.eq(honor.text.text, "Rank 7 10%", "a rank without a title string: its number")

-- Horde, and the player's sex.
W.progression[2800].renownLevel = 6
W.faction = "Horde"
T.fire("UPDATE_FACTION")
T.eq(honor.text.text, "Stone Guard 10%", "the Horde title")
W.faction, W.sex = "Alliance", 3
W.progression[2800].renownLevel = 1
T.fire("UPDATE_FACTION")
T.eq(honor.text.text, "Private (f) 10%", "the title for the player's sex (GetText)")
W.sex = 2
W.progression[2800].renownLevel = 0
T.fire("UPDATE_FACTION")
T.eq(honor.text.text, "No Rank 10%", "unranked: PVP_RANK_0_NAME")
_G.PVP_RANK_0_NAME = nil
T.fire("UPDATE_FACTION")
T.eq(honor.text.text, "No rank 10%", "or our own words")
_G.PVP_RANK_0_NAME = "No Rank"

-- Text modes.
W.progression[2800].renownLevel, W.progression[2800].renownReputationEarned = 6, 250
for mode, want in pairs({ value = "Knight 250 / 1,000", remaining = "Knight 750 to go",
    full = "Knight 250 / 1,000 (25%)", none = "" }) do
    db.honor.text = mode
    page.onChange(host, "honor.text", mode)
    T.eq(honor.text.text, want, "text: " .. mode)
end
db.honor.text = "percent"
page.onChange(host, "honor.text", "percent")

-- The week's cap.
W.progression[2800].renownLevel = 8
T.fire("UPDATE_FACTION")
T.eq(honor.text.text, "Rank 8 25% (this week's cap)", "the week's cap reached: said in the text")
honor.body:GetScript("OnEnter")(honor.body)
T.check(tipHas("You have reached the highest rank this week allows (rank 8)."), "and in the tooltip")
honor.body:GetScript("OnLeave")(honor.body)
W.progression[2800].renownLevel = 6
T.fire("UPDATE_FACTION")
honor.body:GetScript("OnEnter")(honor.body)
T.eq(tip.title or tip.lines[1], "PvP rank", "tooltip title")
T.check(tipHas("Rank 6: Knight"), "the rank and its title")
T.check(tipHas("250 / 1,000 (25%)"), "progress")
T.check(tipHas("750 to go"), "what is left")
T.check(tipHas("This week you can reach rank 8."), "this week's cap")
-- An open tooltip follows updates.
W.progression[2800].renownReputationEarned = 500
T.fire("UPDATE_FACTION")
T.check(tipHas("500 to go"), "the open tooltip follows")
honor.body:GetScript("OnLeave")(honor.body)

-- The season's top rank: full, in the dim colour, the title alone.
W.progression[2800].renownLevel = 14
_G.PVP_RANK_18_1 = "Grand Marshal"
T.fire("UPDATE_FACTION")
T.eq(honor.text.text, "Grand Marshal", "the top rank: its title")
T.eq(honor.fill.value .. "/" .. honor.fill.max, "1/1", "a full bar")
local r, g, b = host:Color("dim")
T.eq(table.concat({ honor.fill.barColor[1], honor.fill.barColor[2], honor.fill.barColor[3] }, ","),
    table.concat({ r, g, b }, ","), "in the dim colour")
honor.body:GetScript("OnEnter")(honor.body)
T.check(tipHas("You are at the highest rank this season."), "the tooltip says so")
honor.body:GetScript("OnLeave")(honor.body)

-- Unknown points (secret, or a threshold of 0): never used in maths, and
-- never called the top rank: the title alone, in the honor colour, and no
-- highest-rank line.
local orange = "0.9,0.45,0.1"
local function fillColour()
    return table.concat({ honor.fill.barColor[1], honor.fill.barColor[2], honor.fill.barColor[3] }, ",")
end
for what, p in pairs({
    ["secret points"] = { renownLevel = 6, renownReputationEarned = Secret.new(250), renownLevelThreshold = 1000 },
    ["a secret threshold"] = { renownLevel = 6, renownReputationEarned = 250, renownLevelThreshold = Secret.new(1000) },
    ["a threshold of 0"] = { renownLevel = 6, renownReputationEarned = 0, renownLevelThreshold = 0 },
}) do
    p.maxLevel, p.currentWeekProgressiveMaxLevel = 14, 8
    W.progression[2800] = p
    local ok, err = pcall(T.fire, "UPDATE_FACTION")
    T.check(ok, what .. ": no error: " .. tostring(err))
    T.check(honor:IsShowing(), what .. ": shown")
    T.eq(honor.text.text, "Knight", what .. ": the title alone")
    T.eq(fillColour(), orange, what .. ": in the honor colour, not the top rank's")
    honor.body:GetScript("OnEnter")(honor.body)
    T.check(tipHas("Rank 6: Knight"), what .. ": the tooltip names the rank")
    T.check(not tipHas("You are at the highest rank this season."), what .. ": not called the top rank")
    T.check(not tipHas("0 / 0 (0%)"), what .. ": no numbers")
    honor.body:GetScript("OnLeave")(honor.body)
end
-- The top rank needs a known top: maxLevel 0 is not the top.
W.progression[2800] = { renownLevel = 6, renownReputationEarned = 250, renownLevelThreshold = 1000, maxLevel = 0,
    currentWeekProgressiveMaxLevel = 0 }
T.fire("UPDATE_FACTION")
T.eq(honor.text.text, "Knight 25%", "no known top: progress as usual")
-- The game's own "rank and title" string in the tooltip when it has one.
_G.PVP_RANK_NUMBER_AND_TITLE = "Rank %d - %s"
honor.body:GetScript("OnEnter")(honor.body)
T.check(tipHas("Rank 6 - Knight"), "the game's PVP_RANK_NUMBER_AND_TITLE")
honor.body:GetScript("OnLeave")(honor.body)
_G.PVP_RANK_NUMBER_AND_TITLE = nil
W.progression[2800].renownLevel = Secret.new(6)
local ok, err = pcall(T.fire, "UPDATE_FACTION")
T.check(ok, "a secret rank doesn't error: " .. tostring(err))
T.check(not honor:IsShowing(), "a secret rank: nothing to show")

-- Forever with no rank answer (its rank panel says
-- PVP_RANK_DETAIL_UNAVAILABLE): hidden, never the honor level instead.
W.progression[2800] = nil
W.honorLevel = { level = 12, cur = 300, max = 1200 }
T.fire("UPDATE_FACTION")
T.check(not honor:IsShowing(), "the rank call answers nil: hidden, no honor level")

---------------------------------------------------------------------------
-- The honor level (live): no rank call on this client.
---------------------------------------------------------------------------
local progressionInfo = C_MajorFactions.GetMajorFactionProgressionInfo
C_MajorFactions.GetMajorFactionProgressionInfo = nil
T.fire("HONOR_XP_UPDATE", "player")
T.check(honor:IsShowing(), "the honor level shows")
T.eq(honor.text.text, "Honor level 12 25%", "the honor level and its progress")
W.honorLevel.cur = 600
T.fire("HONOR_XP_UPDATE", "player")
T.eq(honor.text.text, "Honor level 12 50%", "updates on HONOR_XP_UPDATE")
W.honorLevel.level, W.honorLevel.cur = 13, 0
T.fire("HONOR_LEVEL_UPDATE", true)
T.eq(honor.text.text, "Honor level 13 0%", "and on HONOR_LEVEL_UPDATE")
honor.body:GetScript("OnEnter")(honor.body)
T.eq(tip.title or tip.lines[1], "Honor", "tooltip title")
T.check(not tipHas("This week you can reach rank 8."), "no weekly cap for honor levels")
honor.body:GetScript("OnLeave")(honor.body)
W.honorLevel.max = 0
T.fire("HONOR_XP_UPDATE", "player")
T.check(not honor:IsShowing(), "nothing to fill: hidden")
W.honorLevel = nil
T.fire("HONOR_XP_UPDATE", "player")
T.check(not honor:IsShowing(), "neither: hidden")

C_MajorFactions.GetMajorFactionProgressionInfo = progressionInfo

---------------------------------------------------------------------------
-- The four-way choice and switching off.
---------------------------------------------------------------------------
W.progression[2800] = { renownLevel = 6, renownReputationEarned = 250, renownLevelThreshold = 1000, maxLevel = 14,
    currentWeekProgressiveMaxLevel = 8 }
T.fire("UPDATE_FACTION")
T.check(honor:IsShowing(), "back")
ns.SetWhich("game")
T.check(not honor.frame:IsShown(), "the game's bars only: Fathom's honor bar hidden")
T.eq(next(honor.events.events), nil, "and its events dropped")
ns.SetWhich("both")
T.check(honor:IsShowing(), "both: shown")
db.honor.show = false
page.onChange(host, "honor.show", false)
T.check(not honor.frame:IsShown(), "unticked: hidden")
T.eq(next(honor.events.events), nil, "unticked: no events")
W.progression[2800].renownReputationEarned = 900
T.fire("UPDATE_FACTION")
T.check(not honor:IsShowing(), "events while off change nothing")
db.honor.show = true
page.onChange(host, "honor.show", true)
T.eq(honor.text.text, "Knight 90%", "ticked again: up to date")

-- In combat: applying is not protected.
T.enterCombat()
W.secureCalls = {}
ns.Apply()
T.eq(table.concat(W.secureCalls, ", "), "", "no protected calls applying in combat")
T.leaveCombat()

---------------------------------------------------------------------------
-- The settings tab.
---------------------------------------------------------------------------
local inHonor, current = {}, nil
for _, e in ipairs(page.options) do
    if e.type == "tab" then
        current = e.text
    elseif current == "Honor" then
        inHonor[#inHonor + 1] = e.label or e.type
    end
end
T.eq(table.concat(inHonor, "|"), "Status bars shown|Honor bar|Width|Height|Text", "the Honor tab")
for _, e in ipairs(page.options) do
    if e.key == "honor.show" then T.check(e.tip:find("Off until you tick it%.$"), "its tip says it starts off") end
end

---------------------------------------------------------------------------
-- Place: left of the XP bar, mirroring reputation, clear of the game's
-- top centre widgets (TOP, y -15, 600 px wide) and on screen at 1024 wide
-- (tests/fathom/databars.lua checks the minimap cluster and buffs).
---------------------------------------------------------------------------
local E = F.EditMode
local point, x, y = E.Position("DataBars.honor")
T.eq(table.concat({ point, x, y }, ","), "TOP,-360,-2", "left of XP at the very top")
for _, sw in ipairs({ 1920, 1024 }) do
    local left = sw / 2 + x - db.honor.width / 2
    local right = left + db.honor.width
    T.check(right < sw / 2 - 120 - db.xp.width / 2, sw .. ": clear of the XP bar")
    T.check(right < sw / 2 - 300 or y - db.honor.height > -15, sw .. ": clear of the widgets")
    T.check(left >= 0, sw .. ": on screen")
end

-- Logout: the default isn't saved.
T.fire("PLAYER_LOGOUT")
T.saveVariables("FathomDB")
local saved = W.sv.FathomDB.profiles.Default.DataBars
T.eq(saved.honor.show, true, "ticked is saved")
T.eq(saved.honor.text, nil, "defaults aren't")

---------------------------------------------------------------------------
-- A classic-style client: none of the honor calls. Ticked, it shows
-- nothing and never errors.
---------------------------------------------------------------------------
T.reset()
world({ classic = true })
T.addon("Fathom_DataBars")
F = T.loadAddon("Fathom", { modulesOn = true })
T.login()
ns = W.addons.Fathom_DataBars.ns
ns.host:GetDB().honor.show = true
ok, err = pcall(ns.Apply)
T.check(ok, "ticked on a client without the honor calls: " .. tostring(err))
T.check(not ns.honorBar:IsShowing(), "nothing to show")

T.done("databars_honor")
