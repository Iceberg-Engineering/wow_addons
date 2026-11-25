-- XP and reputation bars (roadmap 4.3): Fathom's two bars, their events and
-- tooltips, text modes, rested XP, the level cap, standing colours,
-- paragon and renown, Edit Mode presets, the four-way choice for the
-- game's status bars, and the settings page at 100% and 130% text.
local T = dofile("tests/lib/wow.lua")
-- Every game frame this suite hides is checked against what its code calls
-- on its parent (tests/lib/parents.lua), before each reset and at the end.
T.auditHeld = true
local Secret = T.Secret
local W

local settingsStub = T.settingsStub

local function world(opts)
    settingsStub()
    T.installTooltip()
    T.installDataBars(opts)
    W = T.world
    W.player.level = 42
end

world()
T.strictFrames = true

-- The game's status bars, as a modern client builds them (forever
-- Blizzard_StatusTrackingBar, live Blizzard_ActionBar: StatusTrackingBar.xml
-- and StatusTrackingManager.lua). The two containers are children of the
-- manager, and their own code reaches it through their parent:
-- GetStatusTrackingManager is self:GetParent(), and UpdateShownState (run
-- by the main bar's OnEditModeEnter from ShowSystemSelections, by Edit
-- Mode's RefreshStatusTrackingBar2, and by FadeIn as the bars change)
-- calls CheckForLayoutChange on it.
local new = T.newObject
local manager = new("Frame", "StatusTrackingBarManager", UIParent)
local mainBars = new("Frame", "MainStatusTrackingBarContainer", manager)
local secondBars = new("Frame", "SecondaryStatusTrackingBarContainer", manager)
mainBars:RegisterEvent("PLAYER_XP_UPDATE")
local GAME = { manager, mainBars, secondBars }
local layoutChecks = 0
function manager.CheckForLayoutChange() layoutChecks = layoutChecks + 1 end
for _, c in ipairs({ mainBars, secondBars }) do
    function c.GetStatusTrackingManager(self) return self:GetParent() end
    function c.UpdateShownState(self)
        self:SetShown(self.isInEditMode == true)
        self:GetStatusTrackingManager():CheckForLayoutChange()
    end
end
-- EditModeStatusTrackingBar1SystemMixin:OnEditModeEnter (the main bar is
-- a registered system); EditModeAccountSettingsMixin:RefreshStatusTrackingBar2
-- (a step of EditModeFrameSetup).
function mainBars.OnEditModeEnter(self)
    self.isInEditMode = true
    self:UpdateShownState()
end
local function refreshStatusTrackingBar2()
    secondBars.isInEditMode = true
    secondBars:UpdateShownState()
end

-- Writing fields on the game's frames taints them. Remember what each one
-- holds now; only secure hooks (hooksecurefunc) may add to them.
local before = T.rememberFields(GAME)
local hooked = T.trackHooks() -- the hooks run as addon code
local function fieldsWritten() return T.fieldsWritten(GAME, before, hooked) end

W.xp.cur, W.xp.max, W.xp.rested = 1200, 4000, 1000
W.watched = { name = "Stormwind", factionID = 72, reaction = 5, currentReactionThreshold = 3000,
    nextReactionThreshold = 9000, currentStanding = 4800 }

T.addon("Fathom_Options")
T.addon("Fathom_DataBars")
local F = T.loadAddon("Fathom", { modulesOn = true })
T.login()
T.eq(F.Modules.state.DataBars.status, "loaded", "module loaded")
T.check(F.Modules.byKey.DataBars.optIn ~= nil, "opt-in: hiding the game's status bars is the player's choice")
local toc = T.readToc("Fathom_DataBars/Fathom_DataBars.toc")
T.eq(toc.LoadOnDemand, "1", "load on demand")
T.eq(toc.Dependencies, "Fathom", "needs the core")
local ns = W.addons.Fathom_DataBars.ns
local host = ns.host
local db = host:GetDB()
local xp, rep = ns.xpBar, ns.repBar
local hidden = ns.Hide.Parent()
T.eq(manager:GetParent(), UIParent, "at login the game's status bars stay (both by default)")
local tip = T.tooltip

local function colour(fs)
    local c = fs.barColor
    return table.concat({ c[1], c[2], c[3] }, ",")
end

local function tipHas(words)
    for _, l in ipairs(tip.lines) do if l == words then return true end end
    return false
end

---------------------------------------------------------------------------
-- XP
---------------------------------------------------------------------------
T.check(xp:IsShowing(), "the XP bar shows")
T.eq(xp.frame.width .. "x" .. xp.frame.height, "236x10", "at its default size")
T.eq(xp.fill.min .. "," .. xp.fill.max .. "," .. xp.fill.value, "0,4000,1200", "XP out of the level's total")
T.eq(xp.text.text, "30% (25% rested)", "percent, with rested XP")
T.check(xp.rested:IsShown(), "rested XP shows past the fill")
T.eq(xp.rested.value .. "/" .. xp.rested.max, "2200/4000", "as far as XP plus rested")
-- Rested XP stands out from the empty bar by at least 3:1 (WCAG, for
-- graphics; R4.4) in every built-in theme: the colours and alpha the bar
-- really got, drawn over the empty bar's colour.
local checked = 0
for key in pairs(F.Themes.builtin) do
    checked = checked + 1
    F.Themes.Set(key)
    T.eq(ns.host:Theme().key, key, key .. " in use")
    local c = xp.rested.barColor
    local alpha = (c[4] or 1) * (xp.rested.alpha or 1)
    local empty = xp.body.bg.color
    T.eq(empty[4] or 1, 1, key .. ": the empty bar is opaque")
    local ratio = T.contrast(T.over(c, alpha, empty), empty)
    T.check(ratio >= 3, ("%s: rested XP %.2f:1 against the empty bar, at least 3:1"):format(key, ratio))
end
T.check(checked >= 2, "every built-in theme checked")
F.Themes.Set("raidsage")
local r, g, b = host:Color("accent")
T.eq(colour(xp.fill), table.concat({ r, g, b }, ","), "XP in the theme's accent")
-- Rested past the level's end stops at its end.
W.xp.rested = 9000
T.fire("UPDATE_EXHAUSTION")
T.eq(xp.rested.value, 4000, "rested stops at the end of the level")
T.eq(xp.text.text, "30% (225% rested)", "and says how much there is")
W.xp.rested = 1000
T.fire("UPDATE_EXHAUSTION")

-- Events: only the XP ones, nothing polling.
local ev = xp.events.events
T.check(ev.PLAYER_XP_UPDATE and ev.UPDATE_EXHAUSTION and ev.PLAYER_LEVEL_UP and ev.DISABLE_XP_GAIN
    and ev.ENABLE_XP_GAIN and ev.PLAYER_UPDATE_RESTING, "listens for the XP events")
T.eq(type(ev.PLAYER_XP_UPDATE) == "table" and ev.PLAYER_XP_UPDATE[1], "player", "PLAYER_XP_UPDATE for the player only")
T.check(rep.events.events.UPDATE_FACTION and not rep.events.events.PLAYER_XP_UPDATE, "the reputation bar only for reputation")
for _, f in ipairs(T.frames) do
    T.check(f.scripts.OnUpdate == nil, "no OnUpdate on any frame (" .. tostring(f.name) .. ")")
end
W.xp.cur = 2000
T.fire("PLAYER_XP_UPDATE", "target")
T.eq(xp.fill.value, 1200, "another unit's XP event is not heard")
T.fire("PLAYER_XP_UPDATE", "player")
T.eq(xp.fill.value, 2000, "the player's is")
T.eq(xp.text.text, "50% (25% rested)", "text follows")

-- Text modes.
local function textFor(mode)
    db.xp.text = mode
    ns.Apply()
    return xp.text.text
end
T.eq(textFor("value"), "2,000 / 4,000", "value")
T.eq(textFor("remaining"), "2,000 to go", "remaining")
T.eq(textFor("full"), "2,000 / 4,000 (50%) (25% rested)", "value and percent")
T.eq(textFor("none"), "", "none")
T.eq(textFor("percent"), "50% (25% rested)", "percent")
W.xp.cur, W.xp.max = 1234567, 2000000
T.fire("PLAYER_XP_UPDATE", "player")
T.eq(textFor("value"), "1,234,567 / 2,000,000", "large numbers grouped")
_G.BreakUpLargeNumbers = function(n) return "<" .. n .. ">" end
T.eq(textFor("value"), "<1234567> / <2000000>", "the game's own grouping when it has one")
_G.BreakUpLargeNumbers = nil
W.xp.cur, W.xp.max = 2000, 4000
textFor("percent")
-- Rested off.
db.xp.rested = false
ns.Apply()
T.check(not xp.rested:IsShown(), "rested XP off: no lighter part")
T.eq(xp.text.text, "50%", "and none in the text")
db.xp.rested = true
ns.Apply()
W.xp.rested = nil
T.fire("UPDATE_EXHAUSTION")
T.check(not xp.rested:IsShown(), "not rested: no lighter part")
T.eq(xp.text.text, "50%", "nothing rested in the text")
W.xp.rested = 1000
T.fire("UPDATE_EXHAUSTION")

-- The tooltip.
W.resting = true
T.hover(xp.body)
T.eq(tip.owner, xp.body, "pointing at the bar shows a tooltip")
T.eq(tip.anchor, "ANCHOR_TOP", "above a bar low on the screen")
T.eq(tip.lines[1], "Experience", "titled")
T.check(tipHas("Level 42"), "the level")
T.check(tipHas("2,000 / 4,000 (50%)"), "the XP")
T.check(tipHas("2,000 to the next level"), "what is left")
T.check(tipHas("Rested: 1,000 (25% of a level)"), "rested XP")
T.check(tipHas("You are resting, so rested XP builds up."), "resting")
W.xp.cur = 3000
T.fire("PLAYER_XP_UPDATE", "player")
T.check(tipHas("3,000 / 4,000 (75%)"), "an open tooltip follows an update")
xp.body.scripts.OnLeave(xp.body)
T.eq(tip.owner, nil, "and goes when the mouse leaves")
W.resting = false

-- The level cap: hidden by default, or a full bar.
W.player.level = 59
W.xp.cur = 3900
T.fire("PLAYER_XP_UPDATE", "player")
T.check(xp:IsShowing(), "level 59 shows")
T.fire("PLAYER_LEVEL_UP", 60)
T.check(not xp:IsShowing(), "hidden at the cap, from the level the event gives (UnitLevel may lag)")
T.check(xp.frame:IsShown(), "the frame stays, so Edit Mode can still move it")
W.player.level = 60
db.xp.hideAtMax = false
ns.Apply()
T.check(xp:IsShowing(), "kept at the cap when asked")
T.eq(xp.text.text, "Highest level", "says so")
T.eq(xp.fill.value .. "/" .. xp.fill.max, "1/1", "a full bar")
r, g, b = host:Color("dim")
T.eq(colour(xp.fill), table.concat({ r, g, b }, ","), "in a dim colour")
T.check(not xp.rested:IsShown(), "no rested part")
T.hover(xp.body)
T.check(tipHas("You are at the highest level."), "the tooltip says so")
xp.body.scripts.OnLeave(xp.body)
-- The game's own answer wins when it has one.
_G.IsPlayerAtEffectiveMaxLevel = function() return false end
ns.Apply()
T.eq(xp.text.text, "97% (25% rested)", "IsPlayerAtEffectiveMaxLevel: not at the cap")
-- On a client with that answer, PLAYER_LEVEL_UP still comes before it
-- (and UnitLevel) catch up: the event's level reaching the cap counts.
db.xp.hideAtMax = true
W.player.level = 59
T.fire("PLAYER_XP_UPDATE", "player")
T.check(xp:IsShowing(), "level 59, the game's answer false: shows")
T.fire("PLAYER_LEVEL_UP", 60)
T.check(not xp:IsShowing(), "the level-up to the cap hides it before the game's answer catches up")
T.fire("PLAYER_LEVEL_UP", 59)
T.check(xp:IsShowing(), "a level-up below the cap: the game's answer stands")
db.xp.hideAtMax = false
_G.IsPlayerAtEffectiveMaxLevel = function() return true end
W.player.level = 42
ns.Apply()
T.eq(xp.text.text, "Highest level", "the game's answer true: at the cap whatever the level")
_G.IsPlayerAtEffectiveMaxLevel = nil
W.player.level = 60
W.player.level = 42
-- A level with nothing to fill counts as the last one.
W.xp.max = 0
ns.Apply()
T.eq(xp.text.text, "Highest level", "no XP to the next level: the highest level")
W.xp.max = 4000
T.eq(ns.Data.Percent(5, 0), 0, "a percent of nothing is 0, not an error")
T.eq(ns.Data.Percent(5, -1), 0, "nor of less")
db.xp.hideAtMax = true
W.xp.cur = 2000
-- XP gain off.
W.xpDisabled = true
T.fire("DISABLE_XP_GAIN")
T.check(not xp:IsShowing(), "XP gain off: hidden")
db.xp.hideAtMax = false
ns.Apply()
T.eq(xp.text.text, "XP gain is off", "or says so")
T.hover(xp.body)
T.check(tipHas("XP gain is turned off."), "the tooltip too")
xp.body.scripts.OnLeave(xp.body)
db.xp.hideAtMax = true
W.xpDisabled = false
T.fire("ENABLE_XP_GAIN")
T.check(xp:IsShowing(), "back when XP gain is on")
-- Secret XP: never used in maths; the bar hides rather than guessing.
local realXP = _G.UnitXP
_G.UnitXP = function() return Secret.new(2000) end
local ok, err = pcall(T.fire, "PLAYER_XP_UPDATE", "player")
T.check(ok, "secret XP doesn't error: " .. tostring(err))
T.check(not xp:IsShowing(), "and hides the bar")
_G.UnitXP = function() error("not on this client") end
ok, err = pcall(T.fire, "PLAYER_XP_UPDATE", "player")
T.check(ok and not xp:IsShowing(), "an XP call that errors: hidden, no error " .. tostring(err))
_G.UnitXP = realXP
T.fire("PLAYER_XP_UPDATE", "player")
T.check(xp:IsShowing(), "back")

---------------------------------------------------------------------------
-- Reputation
---------------------------------------------------------------------------
T.check(rep:IsShowing(), "the reputation bar shows the watched faction")
T.eq(rep.fill.value .. "/" .. rep.fill.max, "1800/6000", "progress within the standing")
T.eq(rep.text.text, "Stormwind: Friendly 30%", "name, standing in words and percent")
T.eq(colour(rep.fill), "0,0.6,0.1", "Friendly in green")
-- The game's standing colours and labels when it has them.
_G.FACTION_BAR_COLORS = { [5] = { r = 0.1, g = 0.2, b = 0.3 } }
_G.FACTION_STANDING_LABEL5 = "Amical"
T.fire("UPDATE_FACTION")
T.eq(colour(rep.fill), "0.1,0.2,0.3", "the game's colour for the standing")
T.hover(rep.body)
T.eq(tip.lines[1], "Stormwind", "tooltip titled with the faction")
T.check(tipHas("Amical"), "the game's word for the standing")
T.check(tipHas("1,800 / 6,000 (30%)"), "progress")
T.check(tipHas("4,200 to go"), "what is left")
T.check(tipHas("Pick the faction to watch in the game's reputation panel."), "how to change it")
rep.body.scripts.OnLeave(rep.body)
_G.FACTION_BAR_COLORS, _G.FACTION_STANDING_LABEL5 = nil, nil
-- Standings and their colours.
W.watched.reaction = 2
T.fire("UPDATE_FACTION")
T.eq(colour(rep.fill), "0.8,0.3,0.22", "Hostile in red")
T.eq(rep.text.text, "Stormwind: Hostile 30%", "and in words (R4.4)")
W.watched.reaction = 4
T.fire("UPDATE_FACTION")
T.eq(colour(rep.fill), "0.9,0.7,0", "Neutral in yellow")
T.eq(rep.text.text, "Stormwind: Neutral 30%", "and in words")
W.watched.reaction = 5
-- A friendship faction: its rank in words (C_GossipInfo), never the
-- reaction's word, and no word when the rank can't be read.
W.friendship[72] = { reaction = "Good Friend" }
T.fire("UPDATE_FACTION")
T.eq(rep.text.text, "Stormwind: Good Friend 30%", "a friendship: its rank")
W.friendship[72].reaction = Secret.new("Good Friend")
T.fire("UPDATE_FACTION")
T.eq(rep.text.text, "Stormwind: 30%", "a secret rank: no word, not the reaction's")
local gossip = C_GossipInfo.GetFriendshipReputation
C_GossipInfo.GetFriendshipReputation = function() error("no") end
T.fire("UPDATE_FACTION")
T.eq(rep.text.text, "Stormwind: Friendly 30%", "the call failing: read as no friendship")
C_GossipInfo.GetFriendshipReputation = gossip
W.friendship[72] = nil
T.fire("UPDATE_FACTION")
T.eq(rep.text.text, "Stormwind: Friendly 30%", "not a friendship: the standing")
-- Text modes and the name.
db.rep.text = "remaining"
ns.Apply()
T.eq(rep.text.text, "Stormwind: Friendly 4,200 to go", "remaining")
db.rep.showName = false
ns.Apply()
T.eq(rep.text.text, "Friendly 4,200 to go", "without the name: the standing still in words")
db.rep.text = "none"
ns.Apply()
T.eq(rep.text.text, "", "none")
db.rep.text, db.rep.showName = "percent", true
ns.Apply()
-- Nothing watched: hidden.
local watched = W.watched
W.watched = nil
T.fire("UPDATE_FACTION")
T.check(not rep:IsShowing(), "hidden while no faction is watched")
T.check(rep.frame:IsShown(), "the frame stays for Edit Mode")
W.watched = { name = "", factionID = 0 }
T.fire("UPDATE_FACTION")
T.check(not rep:IsShowing(), "an empty answer is nothing watched too")
W.watched = watched
T.fire("UPDATE_FACTION")
T.check(rep:IsShowing(), "back when one is")
-- The bar hiding while pointed at takes its tooltip with it.
T.hover(rep.body)
T.eq(tip.owner, rep.body, "tooltip up")
W.watched = nil
T.fire("UPDATE_FACTION")
T.eq(tip.owner, nil, "the bar hides while pointed at: the tooltip goes too")
T.check(not rep.hovered, "and it is no longer counted as pointed at")
W.watched = watched
T.fire("UPDATE_FACTION")
-- Progress beyond the standing's ends is kept inside the bar.
W.watched = { name = "Stormwind", factionID = 72, reaction = 5, currentReactionThreshold = 3000,
    nextReactionThreshold = 9000, currentStanding = 9500 }
T.fire("UPDATE_FACTION")
T.eq(rep.fill.value .. "/" .. rep.fill.max, "6000/6000", "past the top: full, not over")
W.watched.currentStanding = 2000
T.fire("UPDATE_FACTION")
T.eq(rep.fill.value .. "/" .. rep.fill.max, "0/6000", "below the bottom: empty, not under")
W.watched = watched
T.fire("UPDATE_FACTION")
-- The modern call saying nothing is watched is final: the older call is
-- only for clients without the modern one (or when it errors).
local realInfo = _G.GetWatchedFactionInfo
_G.GetWatchedFactionInfo = function() return "Ironforge", 6, 9000, 21000, 12000, 47 end
W.watched = nil
T.fire("UPDATE_FACTION")
T.check(not rep:IsShowing(), "a modern nil is nothing watched, not a reason to ask the older call")
_G.GetWatchedFactionInfo = realInfo
W.watched = watched
T.fire("UPDATE_FACTION")
-- Exalted, no paragon: a full bar naming the standing.
W.watched = { name = "Darnassus", factionID = 69, reaction = 8, currentReactionThreshold = 42000,
    nextReactionThreshold = 42000, currentStanding = 42000 }
T.fire("UPDATE_FACTION")
T.eq(rep.text.text, "Darnassus: Exalted", "exalted: the standing")
T.eq(rep.fill.value .. "/" .. rep.fill.max, "1/1", "a full bar")
-- Exalted with a range left (42000 to 42999 on some clients): still the
-- top standing, full.
W.watched = { name = "Darnassus", factionID = 69, reaction = 8, currentReactionThreshold = 42000,
    nextReactionThreshold = 42999, currentStanding = 42500 }
T.fire("UPDATE_FACTION")
T.eq(rep.text.text, "Darnassus: Exalted", "exalted with a range: the standing")
T.eq(rep.fill.value .. "/" .. rep.fill.max, "1/1", "full")
-- No faction ID (0): no paragon or renown is looked up for it.
W.paragon[0] = { value = 500, threshold = 1000 }
W.watched = { name = "Darnassus", factionID = 0, reaction = 8, currentReactionThreshold = 42000,
    nextReactionThreshold = 42000, currentStanding = 42000 }
T.fire("UPDATE_FACTION")
T.eq(rep.text.text, "Darnassus: Exalted", "faction ID 0: no paragon looked up")
W.paragon[0] = nil
W.watched = { name = "Darnassus", factionID = 69, reaction = 8, currentReactionThreshold = 42000,
    nextReactionThreshold = 42000, currentStanding = 42000 }
-- Paragon that doesn't apply: a threshold of 0, or too low a level.
W.paragon[69] = { value = 500, threshold = 0 }
T.fire("UPDATE_FACTION")
T.eq(rep.text.text, "Darnassus: Exalted", "a paragon threshold of 0: plain Exalted")
W.paragon[69] = { value = 500, threshold = 1000, tooLow = true }
T.fire("UPDATE_FACTION")
T.eq(rep.text.text, "Darnassus: Exalted", "too low a level for paragon: plain Exalted")
-- Paragon.
W.paragon[69] = { value = 12500, threshold = 10000, rewardPending = false }
T.fire("UPDATE_FACTION")
T.eq(rep.fill.value .. "/" .. rep.fill.max, "2500/10000", "paragon: this round's progress")
T.eq(rep.text.text, "Darnassus: Paragon 25%", "as a percent")
T.hover(rep.body)
T.check(tipHas("Paragon"), "the tooltip says paragon")
rep.body.scripts.OnLeave(rep.body)
W.paragon[69].rewardPending = true
T.fire("UPDATE_FACTION")
T.eq(rep.fill.value .. "/" .. rep.fill.max, "10000/10000", "a reward waiting: a full round")
T.hover(rep.body)
T.check(tipHas("A paragon reward is waiting for you."), "and the tooltip says so")
rep.body.scripts.OnLeave(rep.body)
-- Renown.
W.watched = { name = "Maruuk Centaur", factionID = 2503, reaction = 8, currentReactionThreshold = 0,
    nextReactionThreshold = 2500, currentStanding = 1250 }
W.renown[2503] = { renownLevel = 7, renownReputationEarned = 1000, renownLevelThreshold = 2500 }
T.fire("MAJOR_FACTION_RENOWN_LEVEL_CHANGED")
T.eq(rep.fill.value .. "/" .. rep.fill.max, "1000/2500", "renown: progress to the next level")
T.eq(rep.text.text, "Maruuk Centaur: Renown 7 40%", "as a percent")
T.hover(rep.body)
T.check(tipHas("Renown 7"), "the renown level")
rep.body.scripts.OnLeave(rep.body)
-- A renown faction still levelling isn't paragon, even if the game has
-- paragon numbers for it and calls its standing the top one.
W.paragon[2503] = { value = 500, threshold = 1000 }
T.fire("UPDATE_FACTION")
T.eq(rep.fill.value .. "/" .. rep.fill.max, "1000/2500", "renown still levelling: renown, not paragon")
T.eq(rep.text.text, "Maruuk Centaur: Renown 7 40%", "its own progress")
W.paragon[2503] = nil
W.renown[2503].maxed = true
T.fire("UPDATE_FACTION")
T.eq(rep.text.text, "Maruuk Centaur: Renown 7", "the top renown: the level")
T.eq(rep.fill.value .. "/" .. rep.fill.max, "1/1", "a full bar")
W.paragon[2503] = { value = 500, threshold = 1000 }
T.fire("UPDATE_FACTION")
T.eq(rep.fill.value .. "/" .. rep.fill.max, "500/1000", "paragon past the top renown")
-- The modern call erroring: the older one answers.
W.watched = watched
local realData = C_Reputation.GetWatchedFactionData
C_Reputation.GetWatchedFactionData = function() error("broken") end
T.fire("UPDATE_FACTION")
T.eq(rep.text.text, "Stormwind: Friendly 30%", "GetWatchedFactionInfo when the modern call fails")
C_Reputation.GetWatchedFactionData = realData
-- Secret numbers: the bar shows full rather than doing maths.
W.watched = { name = "Stormwind", factionID = 72, reaction = 5, currentReactionThreshold = Secret.new(3000),
    nextReactionThreshold = 9000, currentStanding = 4800 }
ok, err = pcall(T.fire, "UPDATE_FACTION")
T.check(ok, "secret reputation numbers don't error: " .. tostring(err))
T.eq(rep.fill.value .. "/" .. rep.fill.max, "1/1", "a full bar")
W.watched = watched
T.fire("UPDATE_FACTION")

---------------------------------------------------------------------------
-- Pet battles, Edit Mode and presets
---------------------------------------------------------------------------
T.fire("PET_BATTLE_OPENING_START")
T.check(not xp.frame:IsShown() and not rep.frame:IsShown(), "hidden in a pet battle")
T.fire("PET_BATTLE_CLOSE")
T.check(xp.frame:IsShown() and rep.frame:IsShown(), "back after")
-- Switched on during a pet battle (a profile switch): stays hidden.
_G.C_PetBattles = { IsInBattle = function() return true end }
ns.Apply()
T.check(not xp.frame:IsShown(), "applied during a pet battle: hidden")
T.fire("PET_BATTLE_CLOSE")
_G.C_PetBattles = nil
T.check(xp.frame:IsShown(), "shown when it ends")
for _, f in ipairs(T.frames) do
    T.check(not (f.stateDrivers and next(f.stateDrivers)), "no state drivers (protected in combat)")
end
-- Settings, the choice and profiles apply in combat: nothing protected.
T.enterCombat()
W.secureCalls = {}
ns.Apply()
ns.SetWhich("game")
ns.SetWhich("both") -- back to the default
T.fire("PET_BATTLE_OPENING_START")
T.fire("PET_BATTLE_CLOSE")
T.eq(table.concat(W.secureCalls, ", "), "", "no protected calls applying in combat")
T.check(xp:IsShowing(), "and the bars still show")
T.leaveCombat()

local E = F.EditMode
local function pos(key)
    local point, x, y = E.Position("DataBars." .. key)
    return table.concat({ point, x, y }, ",")
end
-- Where the bars sit (roadmap R4.3): with the game's status bars on by
-- default, Fathom's must not cover them. The game's, from the live
-- source: StatusTrackingBarManager is 571 x 34 at UIParent's BOTTOM
-- (StatusTrackingBar.xml), its containers 17 px each, stacked inside it
-- (EditModePresetLayouts.lua). Fathom's action bar 1 sits above them (BOTTOM, y 45, R4.10). At
-- the top, the game's zone widgets (UIWidgetTopCenterContainerFrame, TOP
-- at y -15, growing down: Blizzard_UIWidgetTopCenterFrame.xml) show in
-- delves, battlegrounds, arenas, scenarios and zone events; taken here
-- as wide as a battleground's score and 200 px deep.
local function rect(point, x, y, w, h, sw, sh)
    local cx = (point:find("LEFT") and 0) or (point:find("RIGHT") and sw) or sw / 2
    local cy = (point:find("BOTTOM") and 0) or (point:find("TOP") and sh) or sh / 2
    local l = cx + x - ((point:find("LEFT") and 0) or (point:find("RIGHT") and w) or w / 2)
    local b = cy + y - ((point:find("BOTTOM") and 0) or (point:find("TOP") and h) or h / 2)
    return { l, b, l + w, b + h }
end
local function meet(a, b) return a[1] < b[3] and b[1] < a[3] and a[2] < b[4] and b[2] < a[4] end
for _, preset in ipairs({ "DPS", "Healer", "Tank" }) do
    T.check(E.ApplyPreset(preset), preset .. " applies")
    for _, screen in ipairs({ { 1920, 1080 }, { 1024, 768 } }) do
        local sw, sh = screen[1], screen[2]
        local game = rect("BOTTOM", 0, 0, 571, 34, sw, sh)
        local bar1 = rect("BOTTOM", 0, 45, 476, 36, sw, sh) -- its default place (Fathom_ActionBars)
        local widgets = rect("TOP", 0, -15, 600, 200, sw, sh)
        -- The game's minimap cluster (TOPRIGHT, about 256 square with the
        -- zone text) and buffs (BuffFrame, TOPRIGHT -255, -10, growing
        -- left: taken as 400 x 100, ten buffs and a row of debuffs).
        local cluster = rect("TOPRIGHT", 0, 0, 256, 256, sw, sh)
        local buffs = rect("TOPRIGHT", -255, -10, 400, 100, sw, sh)
        local mine = {}
        for _, key in ipairs({ "xp", "rep", "honor" }) do
            local point, x, y = E.Position("DataBars." .. key)
            local s = db[key]
            mine[key] = rect(point, x, y, s.width, s.height, sw, sh)
            local where = ("%s, %s at %dx%d"):format(preset, key, sw, sh)
            T.check(not meet(mine[key], game), where .. ": clear of the game's status bars")
            T.check(not meet(mine[key], bar1), where .. ": clear of Fathom's action bar 1")
            T.check(not meet(mine[key], widgets), where .. ": clear of the game's top centre widgets")
            T.check(not meet(mine[key], cluster), where .. ": clear of the game's minimap cluster")
            -- At 1024 wide the game's buffs reach the middle: XP and
            -- reputation (from before 5.9) meet them there; honor doesn't.
            if key == "honor" or sw >= 1920 then
                T.check(not meet(mine[key], buffs), where .. ": clear of the game's buffs")
            end
            T.check(mine[key][1] >= 0 and mine[key][3] <= sw and mine[key][2] >= 0 and mine[key][4] <= sh, where .. ": on screen")
        end
        T.check(not meet(mine.xp, mine.rep) and not meet(mine.honor, mine.xp) and not meet(mine.honor, mine.rep),
            preset .. ": the three bars don't overlap")
    end
end
T.eq(pos("xp") .. "|" .. pos("rep") .. "|" .. pos("honor"), "TOP,-120,-2|TOP,120,-2|TOP,-360,-2",
    "side by side at the very top: honor, XP, reputation")
T.eq(xp.frame.points[1][1], "TOP", "the bar is there")
E.ApplyPreset("DPS")

-- Width, height and text from the settings.
local page = F.settingsPages.DataBars
db.xp.width, db.xp.height = 400, 14
page.onChange(host, "xp.width", 400)
T.eq(xp.frame.width .. "x" .. xp.frame.height, "400x14", "resized from the settings")
T.eq(xp.text.font[2], 10, "text at its size")
db.xp.width, db.xp.height = 236, 10
page.onChange(host, "xp.width", 236)

-- The account's frame text size reaches the bar text all the way (R4.4;
-- it stopped at the bar's height), and the bar grows down by as much.
F.Themes.SetFrameText(1.5)
T.eq(xp.text.font[2], 15, "150%: text 10 -> 15")
T.eq(xp.frame.width .. "x" .. xp.frame.height, "236x15", "the bar grows with it")
T.eq(rep.text.font[2] .. "," .. rep.frame.height, "15,15", "the reputation bar too")
T.eq(xp.frame.points[1][1] .. "," .. xp.frame.points[1][5], "TOP,-2", "from the same top")
F.Themes.SetFrameText(0.8)
T.eq(xp.text.font[2], 8, "80%: smaller text")
T.eq(xp.frame.height, 10, "the bar keeps the height set")
db.xp.height = 20
ns.Apply()
F.Themes.SetFrameText(1.5)
T.eq(xp.frame.height, 20, "a bar taller than the text keeps its height")
F.Themes.SetFrameText(1)
db.xp.height = 4
ns.Apply()
T.eq(xp.frame.height, 10, "a bar thinner than the text is as tall as it")
db.xp.height = 10
ns.Apply()
-- The text is as wide as the bar, on one line, cut where it doesn't fit,
-- so a long faction name never runs onto the XP bar beside it.
T.eq(rep.text:GetWidth(), 232, "the text as wide as the bar")
T.eq(rep.text.wordWrap, false, "on one line")
T.eq(rep.text.maxLines, 1, "one line at most")
W.watched.name = "The Very Long Name Of A Faction Somewhere Far Away"
T.fire("UPDATE_FACTION")
T.check(rep.text:IsTruncated(), "a long name is cut, not spilled")
W.watched.name = "Stormwind"
T.fire("UPDATE_FACTION")
T.check(not rep.text:IsTruncated(), "a short one is whole")
F.Themes.SetFrameText(1)
T.eq(xp.text.font[2] .. "," .. xp.frame.height, "10,10", "100%: as set")
-- Resizing in combat is fine: the bars are not protected.
T.enterCombat()
db.rep.width = 300
ns.Apply()
T.eq(rep.frame.width, 300, "resized in combat")
db.rep.width = 236
ns.Apply()
T.leaveCombat()

---------------------------------------------------------------------------
-- The game's status bars: Fathom's, the game's, both or hidden
---------------------------------------------------------------------------
-- Both by default (roadmap R4.3): the game's bars carry honor and other
-- bars Fathom doesn't draw, so they stay until the player hides them.
T.eq(ns.Which(), "both", "both by default")
T.eq(F.DB.ACCOUNT.profiles["?"].DataBars.hideGame, false, "the default keeps the game's bars")
for _, f in ipairs(GAME) do T.check(f:GetParent() ~= hidden, "the game's " .. f.name .. " stays by default") end
T.check(xp:IsShowing() and rep:IsShowing(), "beside Fathom's")
ns.SetWhich("fathom")
-- Only the manager moves: the containers stay under it, so their own
-- code still finds it through GetParent().
T.eq(manager:GetParent(), hidden, "Fathom's: the game's manager is hidden")
T.check(mainBars:GetParent() == manager and secondBars:GetParent() == manager,
    "its containers stay under it, out of sight with it")
T.check(not mainBars:IsVisible() and not secondBars:IsVisible(), "so neither shows")
T.check(ns.Hide.IsHidden(manager) and not ns.Hide.IsHidden(mainBars), "only the manager is held")
T.check(mainBars:IsEventRegistered("PLAYER_XP_UPDATE"), "keeping its events")
-- Edit Mode opens with the game's bars hidden (the owner's error on 12.x:
-- StatusTrackingManager.lua:228, attempt to call a nil value, which
-- stopped EditModeFrameSetup and so Fathom's movers).
W.editModeSystems = { mainBars }
W.editModeSetup = { refreshStatusTrackingBar2 }
local checksBefore = layoutChecks
local okEdit, errEdit = pcall(T.enterEditMode)
T.check(okEdit, "Edit Mode opens with the game's status bars hidden (" .. tostring(errEdit) .. ")")
T.eq(layoutChecks, checksBefore + 2, "both containers' UpdateShownState reached the manager")
T.check(F.EditMode.IsActive(), "and Fathom's movers show (EditMode.Enter ran)")
T.check(not mainBars:IsVisible() and not secondBars:IsVisible(), "the game's bars still unseen in Edit Mode")
EventRegistry:TriggerEvent("EditMode.Exit")
mainBars.isInEditMode, secondBars.isInEditMode = nil, nil
W.editModeSystems, W.editModeSetup = {}, {}
-- A bar fading in (FadeIn runs UpdateShownState) while hidden.
T.check(pcall(T.secure, function() mainBars:UpdateShownState() end), "a bar change while hidden doesn't error")
local printed = #W.printed
ns.SetWhich("game")
T.check(not xp.frame:IsShown() and not rep.frame:IsShown(), "the game's: Fathom's bars go")
T.check(not xp.events.events.PLAYER_XP_UPDATE, "and stop listening")
T.eq(manager:GetParent(), UIParent, "the game's manager is back")
T.check(mainBars:GetParent() == manager and secondBars:GetParent() == manager, "with its containers")
T.check(mainBars:IsVisible() or not mainBars:IsShown(), "seen again when shown")
T.eq(#W.printed, printed, "with no reload, so no reload note")
ns.SetWhich("both")
T.check(xp:IsShowing() and rep:IsShowing(), "both: Fathom's show")
T.eq(manager:GetParent(), UIParent, "and the game's")
ns.SetWhich("none")
T.check(not xp.frame:IsShown() and manager:GetParent() == hidden, "neither")
ns.SetWhich("fathom")
T.check(xp:IsShowing() and manager:GetParent() == hidden, "Fathom's again")
-- In combat the game's frames wait.
T.enterCombat()
ns.SetWhich("both")
T.eq(manager:GetParent(), hidden, "not shown in combat")
T.check(xp:IsShowing(), "Fathom's bars carry on")
T.leaveCombat()
T.eq(manager:GetParent(), UIParent, "shown after combat")
ns.SetWhich("fathom")
-- The game moves a hidden frame: hidden again, and it returns there.
local elsewhere = new("Frame", nil, UIParent)
manager:SetParent(elsewhere)
T.eq(manager:GetParent(), hidden, "a hidden frame the game moves stays hidden")
local moved = new("Frame", nil, UIParent)
T.enterCombat()
manager:SetParent(moved)
T.eq(manager:GetParent(), moved, "in combat the game's move stands")
T.leaveCombat()
T.eq(manager:GetParent(), hidden, "hidden again after combat")
ns.SetWhich("game")
T.eq(manager:GetParent(), moved, "back where the game last put it, not where it first was")
manager:SetParent(UIParent)
ns.SetWhich("fathom")
-- Fathom's bars off, the game's hidden: just the XP bar off.
db.xp.show = false
ns.Apply()
T.check(not xp.frame:IsShown() and rep:IsShowing(), "the XP bar alone can be switched off")
T.check(not next(xp.events.events), "and stops listening")
db.xp.show = true
ns.Apply()

---------------------------------------------------------------------------
-- Profiles, theme, settings page
---------------------------------------------------------------------------
F.DB.CreateProfile("Plain")
F.DB.GetProfile("Plain").DataBars = { enabled = false, hideGame = false }
F.DB.char.override = "Plain"
F.SetProfileChanged()
T.check(not xp.frame:IsShown() and manager:GetParent() == UIParent, "a profile with the game's bars gives them back")
F.DB.char.override = nil
F.SetProfileChanged()
T.check(xp:IsShowing() and manager:GetParent() == hidden, "and back")
db = host:GetDB()

F.Themes.Set("neutral")
T.eq(xp.text.textColor[1], F.Themes.builtin.neutral.text[1], "text follows the theme")
T.eq(xp.fill.barColor[1], F.Themes.builtin.neutral.accent[1], "so does the XP colour")
F.Themes.Set("raidsage")

local function entry(label)
    for _, e in ipairs(page.options) do if e.label == label then return e end end
end
local tabs = {}
for _, e in ipairs(page.options) do
    if e.type == "tab" then tabs[#tabs + 1] = e.text end
    if e.tip then T.check(e.tip:find("%.$"), "tip is a sentence: " .. e.tip) end
    if e.type == "text" then T.check(e.text:find("%.$"), "text is a sentence") end
end
T.eq(table.concat(tabs, ","), "XP,Reputation,Honor,Micro menu,Bag bar", "five tabs")
-- Each tab's entries; "" holds those before the first tab, which Kit
-- shows above every tab: only the intro.
local inTab, current = { [""] = {} }, ""
for _, e in ipairs(page.options) do
    if e.type == "tab" then
        current = e.text
        inTab[current] = {}
    else
        local t = inTab[current]
        t[#t + 1] = e.label or (e.type .. ":" .. tostring(e.text))
    end
end
T.eq(#inTab[""], 1, "only the intro above the tabs")
T.eq(page.options[1].type, "text", "the intro")
T.check(page.options[1].text:find("micro menu", 1, true) and page.options[1].text:find("bag bar", 1, true),
    "the intro names all four bars")
local function tabList(name) return table.concat(inTab[name] or {}, "|") end
-- The XP and reputation choice opens the XP tab and the Reputation tab
-- (one tab for both is too tall: tests/fathom/page_budget.lua).
T.eq(tabList(""), "text:" .. page.options[1].text, "no choice above the tabs")
T.check(tabList("XP"):find("^Status bars shown|XP bar|") ~= nil, "the XP tab opens with the choice")
T.check(tabList("Reputation"):find("^Status bars shown|Reputation bar|") ~= nil, "so does the Reputation tab")
T.check(tabList("Honor"):find("^Status bars shown|Honor bar|") ~= nil, "and the Honor tab")
for _, name in ipairs({ "Micro menu", "Bag bar" }) do
    T.check(not tabList(name):find("Status bars shown", 1, true), name .. ": no XP and reputation choice")
end
T.check(tabList("Micro menu"):find("^Micro menu shown") ~= nil, "the micro menu tab opens with its own choice")
T.check(tabList("Bag bar"):find("^Bag bar shown") ~= nil, "the bag bar tab with its own")
-- The two dropdowns are one setting; neither is greyed by the other.
local choices = {}
for _, e in ipairs(page.options) do
    if e.label == "Status bars shown" then choices[#choices + 1] = e end
end
T.eq(#choices, 3, "the choice on the XP, Reputation and Honor tabs")
T.check(not choices[1].enabledWhen and not choices[2].enabledWhen, "never greyed")
choices[2].set("game")
T.eq(choices[1].get(), "game", "set on the Reputation tab, read on the XP tab")
choices[1].set("fathom")
T.eq(choices[2].get(), "fathom", "and back")
local which = entry("Status bars shown")
T.eq(which.choices, F.Which.CHOICES, "the four choices")
which.set("game")
T.eq(manager:GetParent(), UIParent, "the page's choice applies")
T.eq(which.get(), "game", "and reads back")
which.set("fathom")

-- The page in the settings window: every section opens.
local function opensAll(Fx, label)
    SlashCmdList.FATHOM("")
    local Options = W.addons.Fathom_Options.ns.Options
    Options.Show("DataBars")
    local shown = Options.pages.DataBars
    T.check(shown and shown.controls.tabs ~= nil, label .. ": page shown with tabs")
    -- Each section opens from the side list (tests/fathom/page_budget.lua
    -- checks that each fits).
    for n, words in ipairs(shown.controls.tabs.labels) do
        Options.subButtons[n]:Click()
        T.eq(shown.controls.tabs.selected, n, ("%s: %s opens"):format(label, words))
    end
    return Fx
end
opensAll(F, "100% text")

-- Nothing written on the game's frames.
T.eq(fieldsWritten(), "", "no fields written on the game's frames (secure hooks only)")
T.eq(#W.secureCalls, 0, "no protected calls in combat")

-- Exports carry the choice in full while the module is loaded, even for a
-- profile with no data bar settings (roadmap R4.3): an older Fathom's
-- default was "Fathom's".
F.DB.CreateProfile("Untouched")
local realSerialize, sent = C_EncodingUtil.SerializeCBOR, nil
C_EncodingUtil.SerializeCBOR = function(v) sent = v; return realSerialize(v) end
F.Share.Export("Untouched")
C_EncodingUtil.SerializeCBOR = realSerialize
T.check(sent.profile.DataBars.enabled == true and sent.profile.DataBars.hideGame == false, "both: written out in full")
T.eq(rawget(F.DB.GetProfile("Untouched"), "DataBars"), nil, "the profile itself untouched")

-- Logout keeps settings small.
db.xp.width = 300
T.fire("PLAYER_LOGOUT")
T.saveVariables("FathomDB")
local saved = W.sv.FathomDB.profiles.Default.DataBars
T.eq(saved.xp.width, 300, "a changed width is saved")
T.eq(saved.xp.text, nil, "defaults aren't")

---------------------------------------------------------------------------
-- 130% text in windows (set before loading, as after a /reload): every
-- section still opens.
---------------------------------------------------------------------------
T.reset()
world()
T.world.sv = { FathomDB = { windowText = 1.3 } }
W.watched = watched
T.addon("Fathom_Options")
T.addon("Fathom_DataBars")
F = T.loadAddon("Fathom", { modulesOn = true })
T.login()
T.eq(F.Kit.textScale(), 1.3, "text in windows at 130%")
opensAll(F, "130% text")

---------------------------------------------------------------------------
-- A classic-style client: the game's XP and reputation bars by their
-- older names, and only GetWatchedFactionInfo.
---------------------------------------------------------------------------
T.reset()
world({ classic = true })
T.strictFrames = true
local mainMenuBar = new("Frame", "MainMenuBar", UIParent)
local expBar = new("StatusBar", "MainMenuExpBar", mainMenuBar)
local watchBar = new("Frame", "ReputationWatchBar", mainMenuBar)
W.watched = { name = "Ironforge", factionID = 47, reaction = 6, currentReactionThreshold = 9000,
    nextReactionThreshold = 21000, currentStanding = 12000 }
T.addon("Fathom_DataBars")
F = T.loadAddon("Fathom", { modulesOn = true })
T.login()
ns = W.addons.Fathom_DataBars.ns
T.check(expBar:GetParent() == mainMenuBar and watchBar:GetParent() == mainMenuBar, "the game's bars kept by default")
ns.SetWhich("fathom")
T.eq(expBar:GetParent(), ns.Hide.Parent(), "the game's XP bar hidden")
T.eq(watchBar:GetParent(), ns.Hide.Parent(), "the game's reputation bar hidden")
T.eq(ns.repBar.text.text, "Ironforge: Honored 25%", "the watched faction from GetWatchedFactionInfo")
T.eq(colour(ns.repBar.fill), "0,0.6,0.1", "Honored in green")
ns.SetWhich("game")
T.check(expBar:GetParent() == mainMenuBar and watchBar:GetParent() == mainMenuBar, "both back under the game's bar")
W.watched = nil
T.fire("UPDATE_FACTION")
ns.SetWhich("fathom")
T.check(not ns.repBar:IsShowing(), "nothing watched: hidden")

---------------------------------------------------------------------------
-- A client with none of the XP or reputation calls: loads, shows nothing,
-- never errors.
---------------------------------------------------------------------------
T.reset()
world({ bare = true })
T.strictFrames = true
T.addon("Fathom_DataBars")
F = T.loadAddon("Fathom", { modulesOn = true })
T.login()
T.eq(F.Modules.state.DataBars.status, "loaded", "loads on a client without the XP calls")
ns = W.addons.Fathom_DataBars.ns
T.check(not ns.xpBar:IsShowing(), "no XP bar without XP numbers")
host = ns.host
host:GetDB().xp.hideAtMax = false
ns.Apply()
T.check(not ns.xpBar:IsShowing(), "not even a full one: nothing is known")
T.check(not ns.repBar:IsShowing(), "no reputation bar")
ok, err = pcall(T.fire, "PLAYER_XP_UPDATE", "player")
T.check(ok, "events don't error: " .. tostring(err))
ns.SetWhich("none")
T.check(true, "hiding with none of the game's bars on this client doesn't error")

T.done("databars")
