-- Quest XP on Fathom's XP bar (roadmap 5.10): off by default, the reward
-- XP of quests ready to turn in (and, with "all", the rest of the log,
-- darker, solid) past the fill, rested XP after it, everything stopping at the
-- level's end; the text and tooltip; QUEST_LOG_UPDATE coalesced into one
-- read (and again 0.5 s after a level up), heard only while the setting is
-- on and the bar has XP to show and is not hidden in a pet battle; failed
-- quests skipped; end ticks at 3:1 against every part;
-- secret values never used; the settings entry; contrast in every theme.
local T = dofile("tests/lib/wow.lua")
local Secret = T.Secret

T.settingsStub()
T.installTooltip()
T.installDataBars()
local W = T.world
W.player.level = 20
W.xp.cur, W.xp.max, W.xp.rested = 1000, 10000, nil

-- A header, two quests ready (one by IsComplete, one by ReadyForTurnIn),
-- one not ready, and entries that never count.
W.quests = {
    { header = true, title = "Elwynn Forest" },
    { id = 1, xp = 500, complete = true },
    { id = 2, xp = 300, ready = true },
    { id = 3, xp = 900 },
    { id = 4, xp = 5000, complete = true, hidden = true },
    { id = 5, xp = 5000, complete = true, task = true },
    { id = 6, xp = 5000, complete = true, bounty = true },
    { header = true, title = "Westfall" },
    { id = 7, xp = 200 },
}

local function Q(id)
    for _, q in ipairs(W.quests) do if q.id == id then return q end end
end

T.addon("Fathom_Options")
T.addon("Fathom_DataBars")
local F = T.loadAddon("Fathom", { modulesOn = true })
T.login()
local ns = W.addons.Fathom_DataBars.ns
local host = ns.host
local db = host:GetDB()
local xp = ns.xpBar
local tip = T.tooltip

local function tipHas(words)
    for _, l in ipairs(tip.lines) do if l == words then return true end end
    return false
end

---------------------------------------------------------------------------
-- Off by default: nothing read, nothing heard, nothing drawn
---------------------------------------------------------------------------
T.eq(db.xp.quest, "off", "off by default")
T.check(xp:IsShowing(), "the XP bar shows")
T.check(not xp.questDone:IsShown() and not xp.questAll:IsShown(), "no quest XP drawn")
T.eq(W.questCalls, 0, "the quest log is never read while off")
T.check(not ns.questEvents.events.QUEST_LOG_UPDATE, "QUEST_LOG_UPDATE not heard while off")
T.check(not xp.events.events.QUEST_LOG_UPDATE, "nor on the bar's own events")
T.eq(xp.text.text, "10%", "the text unchanged")

---------------------------------------------------------------------------
-- Ready to turn in
---------------------------------------------------------------------------
db.xp.quest = "done"
ns.Apply()
T.check(ns.questEvents.events.QUEST_LOG_UPDATE, "on: QUEST_LOG_UPDATE heard")
T.check(xp.questDone:IsShown(), "quests ready to turn in drawn")
T.eq(xp.questDone.min .. "," .. xp.questDone.max .. "," .. xp.questDone.value, "0,10000,1800",
    "from the bar's start to XP plus the ready quests' 800 (headers, not-ready, hidden, bonus and bounty skipped)")
T.check(not xp.questAll:IsShown(), "no darker part with ready quests only")
T.eq(xp.text.text, "10% +8% quests", "percent text names the quest XP")
local r, g, b = host:Color("good")
T.eq(table.concat({ xp.questDone.barColor[1], xp.questDone.barColor[2], xp.questDone.barColor[3] }, ","),
    table.concat({ r, g, b }, ","), "in the theme's good colour")
-- Stacking: the fill over the quest bars over rested.
T.check(xp.fill:GetFrameLevel() > xp.questDone:GetFrameLevel()
    and xp.questDone:GetFrameLevel() > xp.questAll:GetFrameLevel()
    and xp.questAll:GetFrameLevel() > xp.rested:GetFrameLevel(), "fill, ready, all, rested from the top down")

-- Text modes.
local function textFor(mode)
    db.xp.text = mode
    ns.Apply()
    return xp.text.text
end
T.eq(textFor("value"), "1,000 / 10,000 +800 quest XP", "value")
T.eq(textFor("remaining"), "9,000 to go +800 quest XP", "remaining")
T.eq(textFor("full"), "1,000 / 10,000 (10%) +8% quests", "value and percent")
T.eq(textFor("none"), "", "none")
T.eq(textFor("percent"), "10% +8% quests", "percent")

-- Rested XP comes after the quest XP.
W.xp.rested = 1000
T.fire("UPDATE_EXHAUSTION")
T.eq(xp.rested.value, 2800, "rested starts where turning the quests in leaves the bar")
T.eq(xp.text.text, "10% (10% rested) +8% quests", "both in the text")
db.xp.quest = "off"
ns.Apply()
T.eq(xp.rested.value, 2000, "quest XP off: rested right after the fill, as before")
db.xp.quest = "done"
ns.Apply()

---------------------------------------------------------------------------
-- Coalescing: QUEST_LOG_UPDATE is chatty
---------------------------------------------------------------------------
local calls = W.questCalls
Q(4).hidden = false -- now counts: 5000 more ready
for _ = 1, 25 do T.fire("QUEST_LOG_UPDATE") end
T.eq(W.questCalls, calls, "no read at the event itself")
T.eq(xp.questDone.value, 1800, "the bar waits")
T.advance(0.5)
T.eq(W.questCalls - calls, #W.quests, "25 events: the log read once, one GetInfo per entry")
T.eq(xp.questDone.value, 6800, "the new quest counted")
calls = W.questCalls
T.advance(2)
T.eq(W.questCalls, calls, "nothing more once the burst is read")
-- An XP update alone reuses what was read.
W.xp.cur = 2000
T.fire("PLAYER_XP_UPDATE", "player")
T.eq(W.questCalls, calls, "an XP update doesn't read the log")
T.eq(xp.questDone.value, 7800, "but moves the quest part with the fill")
-- A level up reads it again at once (reward XP scales with level).
Q(4).xp = 4000
T.fire("PLAYER_LEVEL_UP", 21)
T.eq(W.questCalls - calls, #W.quests, "a level up reads the log at once")
T.eq(xp.questDone.value, 6800, "with the new rewards")
-- And again once the level has settled (its rewards may come late).
calls = W.questCalls
Q(4).xp = 3000
T.advance(0.5)
T.eq(W.questCalls - calls, #W.quests, "a level up reads the log again 0.5 s later")
T.eq(xp.questDone.value, 5800, "with the settled rewards")

-- Clamped to the level's end.
Q(4).xp = 50000
T.fire("PLAYER_LEVEL_UP", 21)
T.eq(xp.questDone.value, 10000, "quest XP stops at the level's end")
T.eq(xp.rested.value, 10000, "and so does rested after it")
T.eq(xp.text.text, "20% (10% rested) +508% quests", "the text still says how much")
Q(4).hidden = true
T.fire("PLAYER_LEVEL_UP", 21)
W.xp.rested = nil
T.fire("UPDATE_EXHAUSTION")

---------------------------------------------------------------------------
-- All quests in the log
---------------------------------------------------------------------------
db.xp.quest = "all"
ns.Apply()
T.check(xp.questDone:IsShown() and xp.questAll:IsShown(), "both parts drawn")
T.eq(xp.questDone.value, 2800, "ready ones: 800")
T.eq(xp.questAll.value, 3900, "every counted quest: 1900")
local br = ns.Blend("good", 0.6)
T.eq(xp.questAll.barColor[1], br, "darker: green blended with the empty bar")
T.eq(xp.text.text, "20% +8% quests", "the text names only the ready ones")
-- Nothing ready: only the faint part.
Q(1).complete, Q(2).ready = false, false
T.fire("QUEST_LOG_UPDATE")
T.advance(0.5)
T.check(not xp.questDone:IsShown(), "nothing ready: no solid part")
T.eq(xp.questAll.value, 3900, "the faint part stays")
T.eq(xp.text.text, "20%", "and no quest XP in the text")
Q(1).complete, Q(2).ready = true, true

-- Contrast, with rested XP on too: every part past the fill side by side.
T.fire("QUEST_LOG_UPDATE")
T.advance(0.5)
W.xp.rested = 1000
T.fire("UPDATE_EXHAUSTION")
T.check(xp.questDone:IsShown() and xp.questAll:IsShown() and xp.rested:IsShown(), "ready, all and rested drawn")
T.eq(xp.rested.value, 4900, "rested after the whole log")
T.eq(xp.questAll.alpha or 1, 1, "the darker part is solid: rested never shows through it")
-- Each quest part ends in a 1 px tick in the empty bar's colour, at the
-- part's last pixel column (234 px inside the 236 px bar).
local t1, t2 = xp.ticks[1], xp.ticks[2]
T.check(t1:IsShown() and t2:IsShown(), "both parts' ends ticked")
T.eq(t1.points[1][4], 66, "the ready part's end: 2800 of 10000")
T.eq(t2.points[1][4], 91, "the whole log's end: 3900 of 10000")
T.eq(t1.width, 1, "1 px wide")
-- 3:1 for every part against the empty bar, and for the tick against
-- every part. Two parts side by side need not reach 3:1 (green and its
-- darker blend, green and rested blue can't, at 3:1 to the empty bar
-- too): the tick between them does.
local checked = 0
for key in pairs(F.Themes.builtin) do
    checked = checked + 1
    F.Themes.Set(key)
    local empty = xp.body.bg.color
    local function solid(bar) return T.over(bar.barColor, (bar.barColor[4] or 1) * (bar.alpha or 1), empty) end
    local ready, all, rested = solid(xp.questDone), solid(xp.questAll), solid(xp.rested)
    local tick = t1.color
    T.eq(table.concat({ tick[1], tick[2], tick[3] }, ","), table.concat({ empty[1], empty[2], empty[3] }, ","),
        key .. ": the tick is the empty bar's colour")
    for name, c in pairs({ ready = ready, all = all }) do
        local ratio = T.contrast(c, empty)
        T.check(ratio >= 3, ("%s: %s quest XP %.2f:1 against the empty bar, at least 3:1"):format(key, name, ratio))
    end
    for name, c in pairs({ ready = ready, all = all, rested = rested }) do
        local ratio = T.contrast(tick, c)
        T.check(ratio >= 3, ("%s: the tick %.2f:1 against %s, at least 3:1"):format(key, ratio, name))
    end
    local r, g, b = ns.Blend("good", 0.6)
    T.eq(xp.questAll.barColor[1], r, key .. ": a theme change recolours the darker part")
    T.eq(xp.questDone.barColor[1], host:Color("good"), key .. ": and the ready part")
end
T.check(checked >= 2, "every built-in theme checked")
F.Themes.Set("raidsage")
-- A part reaching the bar's end has no tick.
W.xp.cur = 9000
T.fire("PLAYER_XP_UPDATE", "player")
T.check(t1:IsShown() and not t2:IsShown(), "the whole log past the end: no tick there")
W.xp.cur, W.xp.rested = 2000, nil
T.fire("PLAYER_XP_UPDATE", "player")
T.fire("UPDATE_EXHAUSTION")
db.xp.quest = "done"
ns.Apply()
T.check(not t2:IsShown(), "ready only: one tick")
db.xp.quest = "all"
ns.Apply()

-- Failed quests count as nothing.
W.quests[#W.quests + 1] = { id = 8, xp = 700, failed = true }
W.quests[#W.quests + 1] = { id = 9, xp = 400, failed = true, complete = true }
T.fire("QUEST_LOG_UPDATE")
T.advance(0.5)
T.eq(ns.quest.all, 1900, "failed quests are not in the whole log")
T.eq(ns.quest.done, 800, "nor ready")
table.remove(W.quests)
table.remove(W.quests)
T.fire("QUEST_LOG_UPDATE")
T.advance(0.5)

---------------------------------------------------------------------------
-- The tooltip
---------------------------------------------------------------------------
T.fire("QUEST_LOG_UPDATE")
T.advance(0.5)
T.hover(xp.body)
T.check(tipHas("Quests ready to turn in: 800 XP (8% of a level)"), "ready quests in the tooltip")
T.check(tipHas("All quests in your log: 1,900 XP (19% of a level)"), "and the whole log with all")
xp.body.scripts.OnLeave(xp.body)
db.xp.quest = "done"
ns.Apply()
T.hover(xp.body)
T.check(tipHas("Quests ready to turn in: 800 XP (8% of a level)"), "ready only")
T.check(not tipHas("All quests in your log: 1,900 XP (19% of a level)"), "no whole log line")
xp.body.scripts.OnLeave(xp.body)

---------------------------------------------------------------------------
-- Off when the bar isn't shown or has no XP to show
---------------------------------------------------------------------------
db.xp.show = false
ns.Apply()
T.check(not ns.questEvents.events.QUEST_LOG_UPDATE, "Fathom's XP bar off: QUEST_LOG_UPDATE not heard")
calls = W.questCalls
T.fire("QUEST_LOG_UPDATE")
T.advance(1)
T.eq(W.questCalls, calls, "and the log not read")
db.xp.show = true
ns.Apply()
T.check(ns.questEvents.events.QUEST_LOG_UPDATE, "back on: heard again")
T.check(W.questCalls > calls, "and read again at once (it may have changed meanwhile)")

-- A pet battle hides the bar: nothing heard until it ends.
T.fire("PET_BATTLE_OPENING_START")
T.check(not xp.frame:IsShown(), "the bar hides in a pet battle")
T.check(not ns.questEvents.events.QUEST_LOG_UPDATE, "and stops listening")
calls = W.questCalls
T.fire("QUEST_LOG_UPDATE")
T.advance(1)
T.eq(W.questCalls, calls, "the log not read in the battle")
T.fire("PET_BATTLE_CLOSE")
T.check(ns.questEvents.events.QUEST_LOG_UPDATE, "listening again after it")
T.check(W.questCalls > calls, "and the log read again at once")

-- The game's bars only (Fathom's off).
ns.SetWhich("game")
T.check(not ns.questEvents.events.QUEST_LOG_UPDATE, "the game's bars only: nothing heard")
T.check(not xp:IsShowing(), "Fathom's bar gone")
ns.SetWhich("both")
T.check(ns.questEvents.events.QUEST_LOG_UPDATE, "both: heard again")

-- The highest level: no XP to show.
W.xp.maxLevel = 20
T.fire("PLAYER_LEVEL_UP", 20)
T.check(not ns.questEvents.events.QUEST_LOG_UPDATE, "at the highest level: nothing heard")
db.xp.hideAtMax = false
ns.Apply()
T.check(xp:IsShowing() and not xp.questDone:IsShown() and not xp.questAll:IsShown(), "a full bar has no quest XP")
db.xp.hideAtMax = true
W.xp.maxLevel = 60
T.fire("PLAYER_LEVEL_UP", 21)
T.check(ns.questEvents.events.QUEST_LOG_UPDATE, "levelling again: heard")

---------------------------------------------------------------------------
-- Secret and missing values
---------------------------------------------------------------------------
W.quests = {
    { id = 1, xp = Secret.new(500), complete = true },
    { id = 2, xp = 300, complete = true },
}
local isComplete = _G.C_QuestLog.IsComplete
_G.C_QuestLog.IsComplete = function(id)
    if id == 2 then return Secret.new(true) end
    return isComplete(id)
end
T.fire("QUEST_LOG_UPDATE")
T.advance(0.5)
T.eq(ns.quest.done, 0, "a secret reward or a secret answer counts as nothing")
_G.C_QuestLog.IsComplete = isComplete
_G.C_QuestLog.GetInfo = function() error("boom") end
T.fire("QUEST_LOG_UPDATE")
T.advance(0.5)
T.eq(ns.quest.done, 0, "an erroring call reads as nothing")
_G.C_QuestLog = nil
T.fire("QUEST_LOG_UPDATE")
T.advance(0.5)
T.check(not xp.questDone:IsShown() and xp:IsShowing(), "no quest log API: no quest XP, the bar still shows")

---------------------------------------------------------------------------
-- The settings entry
---------------------------------------------------------------------------
local page = F.settingsPages.DataBars
local entry
for _, e in ipairs(page.options) do if e.key == "xp.quest" then entry = e end end
T.check(entry ~= nil and entry.type == "dropdown", "a Quest XP dropdown")
T.eq(entry.label, "Quest XP", "plainly named")
local values = {}
for _, c in ipairs(entry.choices) do values[#values + 1] = c.value .. "=" .. c.text end
T.eq(table.concat(values, "|"), "off=Off|done=Quests ready to turn in|all=All quests in your log", "off, ready, all")
T.check(entry.tip:find("Fathom's XP bar", 1, true) and entry.tip:find("%.$"), "the tip names Fathom's bar and is a sentence")
T.check(type(entry.enabledWhen) == "function", "greyed out with the game's bars only, like the other XP settings")
local inXP, current = false, nil
for _, e in ipairs(page.options) do
    if e.type == "tab" then current = e.text end
    if e == entry then inXP = current == "XP" end
end
T.check(inXP, "on the XP tab")

T.done("databars_questxp")
