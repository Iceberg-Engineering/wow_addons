-- Fathom_DataBars: puts it together. The XP, reputation and honor bars,
-- their events (only the game's XP, reputation and honor events, each
-- only while its bar is on; no polling), the
-- tooltips, Edit Mode movers with the wizard's presets, hiding the game's
-- status bars, and the settings page (with tabs for the micro menu and
-- bag bar from MicroBags.lua).

local _, ns = ...
local host = ns.host
local L = ns.L
local Data, Hide = ns.Data, ns.Hide

-- Rested XP in the theme's mana colour (blue, as the game's), solid: at
-- 50% it was 2.0:1 (RaidSage) and 1.8:1 (Neutral) against the empty bar,
-- under the 3:1 a graphic needs (R4.4); solid it is 4.4:1 and 3.6:1.
-- tests/fathom/databars.lua checks every built-in theme.
local XP_COLOUR, RESTED_COLOUR, DONE_COLOUR = "accent", "mana", "dim"
local RESTED_ALPHA = 1
-- Quest XP (5.10) in the theme's good colour (green in both built-in
-- themes, apart from the accent and mana): for the quests ready to turn
-- in as it is, for the rest of the log 60% of it over the empty bar's
-- colour, pre-blended and drawn solid, so rested XP under it never shows
-- through. Each at least 3:1 against the empty bar, and each part's end
-- tick (the empty bar's colour) at least 3:1 against every part
-- (tests/fathom/databars_questxp.lua, every built-in theme).
local QUEST_COLOUR, QUEST_ALL_SHARE = "good", 0.6

local xpBar = ns.NewBar("xp")
local repBar = ns.NewBar("rep")
local honorBar = ns.NewBar("honor")
ns.xpBar, ns.repBar, ns.honorBar = xpBar, repBar, honorBar

---------------------------------------------------------------------------
-- XP
---------------------------------------------------------------------------

-- A tooltip line in a theme colour, wrapped.
local function line(tip, text, token)
    local r, g, b = host:Color(token)
    tip:AddLine(text, r, g, b, true)
end

local XP_EVENTS = {
    { "PLAYER_XP_UPDATE", "player" }, { "UPDATE_EXHAUSTION" }, { "PLAYER_LEVEL_UP" },
    { "ENABLE_XP_GAIN" }, { "DISABLE_XP_GAIN" }, { "PLAYER_UPDATE_RESTING" }, { "PLAYER_ENTERING_WORLD" },
}

---------------------------------------------------------------------------
-- Quest XP (5.10): the reward XP of the quests in the log, past the fill.
-- Only on Fathom's bar (the game's bar is left alone, so an addon drawing
-- quest XP there never doubles up with this). The log is read only while
-- the setting is on and the bar has XP to show, and then only when it
-- changed: QUEST_LOG_UPDATE is heard (often many times a second) and
-- coalesced into one read QUEST_DELAY seconds after the first; a level
-- up (reward XP scales with level), entering the world and turning the
-- setting on read it again at once. An XP update alone uses what was read.
---------------------------------------------------------------------------

local QUEST_DELAY = 0.5
local quest = { listening = false, dirty = true, pending = false, done = 0, all = 0, doneCount = 0, allCount = 0 }
ns.quest = quest
local questEvents = CreateFrame("Frame")
ns.questEvents = questEvents

local function questFlush()
    quest.pending = false
    quest.dirty = true
    ns.UpdateXP()
end
-- One read QUEST_DELAY seconds from the first ask, however many follow.
local function questSoon()
    if quest.pending then return end
    quest.pending = true
    C_Timer.After(QUEST_DELAY, questFlush)
end
questEvents:SetScript("OnEvent", questSoon)

-- Listen for quest log changes only while wanted; when listening starts,
-- what was read before may be old.
local function questListen(on)
    if on == quest.listening then return end
    quest.listening = on
    if on then
        quest.dirty = true
        pcall(questEvents.RegisterEvent, questEvents, "QUEST_LOG_UPDATE")
    else
        questEvents:UnregisterAllEvents()
    end
end

-- The sums, read again if the log changed. mode: "done" or "all".
local function questSums(mode)
    if quest.dirty or (mode == "all") ~= quest.withAll then
        local q = Data.QuestXP(mode == "all")
        quest.done, quest.doneCount, quest.all, quest.allCount = q.done, q.doneCount, q.all, q.allCount
        quest.withAll, quest.dirty = mode == "all", false
    end
    return quest
end

function ns.UpdateXP(levelHint)
    local s = host:GetDB().xp
    local mode = s.quest == "done" and "done" or s.quest == "all" and "all" or nil
    if not xpBar.on then
        questListen(false)
        return
    end
    local d = Data.XP(levelHint)
    -- Not in a pet battle (the frame hides; Bar.lua).
    questListen(mode ~= nil and d.earning and xpBar.frame:IsShown())
    if not d.earning then
        -- Nothing to earn (the highest level, or XP gain turned off), or
        -- nothing known (no readable numbers): a full bar only for the
        -- first two, when asked.
        if s.hideAtMax or not (d.atMax or d.disabled) then
            xpBar:SetShown(false)
            return
        end
        xpBar:SetColour(DONE_COLOUR)
        xpBar:Set(1, 1, s.text ~= "none" and (d.disabled and L["XP gain is off"] or L["Highest level"]) or "")
        xpBar:SetRested(nil)
        xpBar:SetQuest(nil)
        xpBar:SetShown(true)
        xpBar:RefreshTip()
        return
    end
    local text = Data.Text(s.text, d.cur, d.max)
    local rested = s.rested and d.rested > 0
    local percent = s.text == "percent" or s.text == "full"
    if rested and percent then
        text = L["%s (%d%% rested)"]:format(text, Data.Percent(d.rested, d.max))
    end
    -- Past the fill, in this order: quests ready to turn in, the rest of
    -- the log (with "all"), then rested XP (it is spent on kills, not on
    -- quests, so it starts where turning them in would leave the bar).
    -- Each stops at the level's end.
    local done, all, ahead = nil, nil, 0
    if mode then
        local q = questSums(mode)
        if q.done > 0 then
            done = math.min(d.cur + q.done, d.max)
            if percent then
                text = L["%s +%d%% quests"]:format(text, Data.Percent(q.done, d.max))
            elseif s.text ~= "none" then
                text = L["%s +%s quest XP"]:format(text, Data.Number(q.done))
            end
        end
        ahead = q.done
        if mode == "all" and q.all > q.done then
            all, ahead = math.min(d.cur + q.all, d.max), q.all
        end
    end
    xpBar:SetColour(XP_COLOUR)
    xpBar:Set(d.cur, d.max, text)
    xpBar:SetQuest(done, all, d.max, QUEST_COLOUR, QUEST_ALL_SHARE)
    xpBar:SetRested(rested and math.min(d.cur + ahead + d.rested, d.max) or nil, d.max, RESTED_COLOUR, RESTED_ALPHA)
    xpBar:SetShown(true)
    xpBar:RefreshTip()
end

-- A pet battle hides the bar: stop (and on its end start) listening.
function xpBar.OnPetBattle()
    ns.UpdateXP()
end

function xpBar.OnEvent(_, event, ...)
    if event == "PLAYER_LEVEL_UP" or event == "PLAYER_ENTERING_WORLD" then quest.dirty = true end
    -- The new level's rewards may not be in yet: read again once it settles.
    if event == "PLAYER_LEVEL_UP" and quest.listening then questSoon() end
    if event == "PLAYER_LEVEL_UP" then
        ns.UpdateXP((...))
    else
        ns.UpdateXP()
    end
end

xpBar.Tip = function(tip)
    local d = Data.XP()
    tip:SetText(L["Experience"])
    if d.level then tip:AddLine(L["Level %d"]:format(d.level), 1, 1, 1) end
    if d.earning then
        tip:AddLine(L["%s / %s (%d%%)"]:format(Data.Number(d.cur), Data.Number(d.max), Data.Percent(d.cur, d.max)), 1, 1, 1)
        tip:AddLine(L["%s to the next level"]:format(Data.Number(d.max - d.cur)), 1, 1, 1)
        if d.rested > 0 then
            line(tip, L["Rested: %s (%d%% of a level)"]:format(Data.Number(d.rested), Data.Percent(d.rested, d.max)), RESTED_COLOUR)
        end
        local mode = host:GetDB().xp.quest
        if quest.listening and (mode == "done" or mode == "all") then
            local q = questSums(mode)
            line(tip, L["Quests ready to turn in: %s XP (%d%% of a level)"]:format(Data.Number(q.done), Data.Percent(q.done, d.max)), QUEST_COLOUR)
            if mode == "all" then
                line(tip, L["All quests in your log: %s XP (%d%% of a level)"]:format(Data.Number(q.all), Data.Percent(q.all, d.max)), QUEST_COLOUR)
            end
        end
    end
    if d.resting then line(tip, L["You are resting, so rested XP builds up."], "muted") end
    if d.disabled then
        line(tip, L["XP gain is turned off."], "muted")
    elseif d.atMax then
        line(tip, L["You are at the highest level."], "muted")
    end
end

---------------------------------------------------------------------------
-- Reputation
---------------------------------------------------------------------------

local REP_EVENTS = {
    { "UPDATE_FACTION" }, { "PLAYER_ENTERING_WORLD" },
    -- Renown and paragon, on clients that have them (skipped elsewhere).
    { "MAJOR_FACTION_RENOWN_LEVEL_CHANGED" }, { "MAJOR_FACTION_UNLOCKED" },
}

local repColour = {}

function ns.UpdateRep()
    if not repBar.on then return end
    local s = host:GetDB().rep
    local d = Data.Rep()
    if not d then
        -- No faction watched.
        repBar:SetShown(false)
        return
    end
    local text = ""
    if s.text ~= "none" then
        -- The standing in words before the numbers ("Friendly 27%"), so
        -- the colour is never the only sign of it (R4.4).
        local numbers = Data.Text(s.text, d.value, d.max)
        if d.full then
            text = d.standing
        elseif d.standing ~= "" then
            text = L["%s %s"]:format(d.standing, numbers)
        else
            text = numbers
        end
        if s.showName then text = L["%s: %s"]:format(d.name, text) end
    end
    repColour[1], repColour[2], repColour[3] = d.r, d.g, d.b
    repBar:SetColour(repColour)
    repBar:Set(d.value, d.max, text)
    repBar:SetShown(true)
    repBar:RefreshTip()
end

function repBar.OnEvent()
    ns.UpdateRep()
end

repBar.Tip = function(tip)
    local d = Data.Rep()
    if not d then return end
    tip:SetText(d.name)
    if d.standing ~= "" then tip:AddLine(d.standing, d.r, d.g, d.b) end
    if not d.full then
        tip:AddLine(L["%s / %s (%d%%)"]:format(Data.Number(d.value), Data.Number(d.max), Data.Percent(d.value, d.max)), 1, 1, 1)
        tip:AddLine(L["%s to go"]:format(Data.Number(d.max - d.value)), 1, 1, 1)
    end
    if d.reward then line(tip, L["A paragon reward is waiting for you."], "good") end
    line(tip, L["Pick the faction to watch in the game's reputation panel."], "muted")
end

---------------------------------------------------------------------------
-- Honor (roadmap 5.9)
---------------------------------------------------------------------------

-- WoW Forever's rank points come with the reputation events (its rank
-- panel listens to these two); the honor level (live) with its own.
local HONOR_EVENTS = {
    { "UPDATE_FACTION" }, { "MAJOR_FACTION_RENOWN_LEVEL_CHANGED" }, { "PLAYER_ENTERING_WORLD" },
    { "HONOR_XP_UPDATE", "player" }, { "HONOR_LEVEL_UPDATE" },
}
-- The game's honor orange, fixed (the words say the rank too).
local HONOR_COLOUR = { 0.90, 0.45, 0.10 }

function ns.UpdateHonor()
    if not honorBar.on then return end
    local s = host:GetDB().honor
    local d = Data.Honor()
    if not d then
        honorBar:SetShown(false)
        return
    end
    local text = ""
    if s.text ~= "none" then
        -- The rank in words before the numbers ("Knight 27%").
        text = (d.full or d.unknown) and d.title or L["%s %s"]:format(d.title, Data.Text(s.text, d.value, d.max))
        if d.capped then text = L["%s (this week's cap)"]:format(text) end
    end
    honorBar:SetColour(d.full and DONE_COLOUR or HONOR_COLOUR)
    honorBar:Set(d.value, d.max, text)
    honorBar:SetShown(true)
    honorBar:RefreshTip()
end

function honorBar.OnEvent()
    ns.UpdateHonor()
end

honorBar.Tip = function(tip)
    local d = Data.Honor()
    if not d then return end
    if d.kind == "rank" then
        tip:SetText(L["PvP rank"])
        local both = _G.PVP_RANK_NUMBER_AND_TITLE
        if type(both) ~= "string" then both = L["Rank %d: %s"] end
        tip:AddLine(d.level > 0 and both:format(d.level, d.title) or d.title, 1, 1, 1)
    else
        tip:SetText(L["Honor"])
        tip:AddLine(d.title, 1, 1, 1)
    end
    if d.full then
        line(tip, L["You are at the highest rank this season."], "muted")
    elseif not d.unknown then
        tip:AddLine(L["%s / %s (%d%%)"]:format(Data.Number(d.value), Data.Number(d.max), Data.Percent(d.value, d.max)), 1, 1, 1)
        tip:AddLine(L["%s to go"]:format(Data.Number(d.max - d.value)), 1, 1, 1)
    end
    if d.kind == "rank" and d.weekCap > 0 and not d.full then
        line(tip, d.capped and L["You have reached the highest rank this week allows (rank %d)."]:format(d.weekCap)
            or L["This week you can reach rank %d."]:format(d.weekCap), "muted")
    end
end

---------------------------------------------------------------------------
-- Applying the settings
---------------------------------------------------------------------------

local function apply()
    local db = host:GetDB()
    xpBar:Layout(db.xp)
    repBar:Layout(db.rep)
    honorBar:Layout(db.honor)
    xpBar:Enable(db.enabled and db.xp.show, XP_EVENTS)
    repBar:Enable(db.enabled and db.rep.show, REP_EVENTS)
    honorBar:Enable(db.enabled and db.honor.show, HONOR_EVENTS)
    ns.UpdateXP()
    ns.UpdateRep()
    ns.UpdateHonor()
    -- The game's bars hide with or without Fathom's.
    Hide.Apply(db.hideGame)
    -- The micro menu and bag bar (MicroBags.lua).
    ns.ApplyButtons(db)
end
ns.Apply = apply

-- Where the bars go, in every layout: side by side at the very top of the
-- screen, XP left, reputation right (roadmap R4.3). The game's status
-- bars stay by default ("both"), and they fill the bottom middle:
-- StatusTrackingBarManager is 571 x 34 at BOTTOM, its two 17 px
-- containers stacked inside it (live StatusTrackingBar.xml and
-- EditModePresetLayouts.lua). Just above them sit the game's main action
-- bar or Fathom's action bar 1 (BOTTOM, 12 px up), so the bottom middle
-- has no free row. At the top, the game's zone widgets
-- (UIWidgetTopCenterContainerFrame: TOP, y -15, growing down; live
-- Blizzard_UIWidgetTopCenterFrame.xml) show in delves, battlegrounds,
-- arenas, scenarios and zone events, so the bars end above it, at y -12.
-- Honor goes left of XP, mirroring reputation (5.9): right of reputation
-- it met the game's buffs (BuffFrame, TOPRIGHT -255, -10) at 1920 wide and
-- the minimap cluster at 1024. Fathom's own frames up there (the raid
-- frames, TOPLEFT 240, -24 or lower) start below its 12 px.
ns.PLACES = { xp = { "TOP", -120, -2 }, rep = { "TOP", 120, -2 }, honor = { "TOP", -360, -2 } }
local function movable(bar, key, label)
    local p = ns.PLACES[key]
    host:AddMovable(bar.frame, key, { label = label, point = p[1], x = p[2], y = p[3] })
end
movable(xpBar, "xp", L["XP bar"])
movable(repBar, "rep", L["Reputation bar"])
movable(honorBar, "honor", L["Honor bar"])

apply()
host:On("PROFILE_CHANGED", apply)
host:On("LIMITS_CHANGED", apply) -- a limit clamped a setting (Host:SetLimits)
host:On("THEME_CHANGED", function()
    xpBar:Style()
    repBar:Style()
    honorBar:Style()
end)

---------------------------------------------------------------------------
-- Settings
---------------------------------------------------------------------------

local Which = Fathom.Which
local WHICH = {
    label = L["Status bars shown"], host = host, apply = apply, noun = L["status bars"], plural = true,
    tip = L["{name}'s: its own XP, reputation and honor bars, which move in Edit Mode. The game's: its status bars at the bottom of the screen, which also carry artifact and other bars {name} doesn't have. Both, or neither."],
    settings = function() return host:GetDB() end,
    -- Fathom puts the game's bars back without a reload.
    wasHidden = function() return false end,
}
function ns.Which() return Which.Get(host:GetDB()) end
function ns.SetWhich(v) Which.Change(WHICH, v) end

local TEXT = {
    { value = "percent", text = L["Percent"] },
    { value = "value", text = L["Value out of the total"] },
    { value = "remaining", text = L["What is left to go"] },
    { value = "full", text = L["Value and percent"] },
    { value = "none", text = L["None"] },
}

-- The sliders' ranges are ns.LIMITS (Setup.lua).
local function size(key)
    return {
        { type = "slider", label = L["Width"], key = key .. ".width", step = 2 },
        { type = "slider", label = L["Height"], key = key .. ".height", step = 1 },
        { type = "dropdown", label = L["Text"], key = key .. ".text", choices = TEXT },
    }
end

-- Only the intro sits above the tabs: Kit shows entries before the first
-- tab above every tab, so the status bars choice there showed on the
-- micro menu and bag bar tabs too. It opens the XP tab and the Reputation
-- tab instead (one setting, two dropdowns). One tab for both would be
-- taller than a section may be (tests/fathom/page_budget.lua).
local CHOICE = Which.Entry(WHICH)
local xp = {
    { type = "tab", text = L["XP"] },
    CHOICE,
    { type = "toggle", label = L["XP bar"], key = "xp.show",
        tip = L["Your progress to the next level, with rested XP as a blue part past it (the theme's mana colour)."] },
}
for _, e in ipairs(size("xp")) do xp[#xp + 1] = e end
xp[#xp + 1] = { type = "toggle", label = L["Rested XP"], key = "xp.rested",
    tip = L["Rested XP shows as a blue part past your XP (the theme's mana colour), and as a percent in the text."] }
xp[#xp + 1] = { type = "dropdown", label = L["Quest XP"], key = "xp.quest", choices = {
        { value = "off", text = L["Off"] },
        { value = "done", text = L["Quests ready to turn in"] },
        { value = "all", text = L["All quests in your log"] },
    },
    tip = L["The XP your quests will give, as a green part past your XP: quests ready to turn in, or all quests in your log (the ones not ready yet darker). Only on {name}'s XP bar, not the game's."] }
xp[#xp + 1] = { type = "toggle", label = L["Hide at the highest level"], key = "xp.hideAtMax",
    tip = L["The XP bar goes away at the level cap and while you have turned XP gain off. Untick it to keep a full bar there."] }
local REP_CHOICE = Which.Entry(WHICH)
local rep = {
    { type = "tab", text = L["Reputation"] },
    REP_CHOICE,
    { type = "toggle", label = L["Reputation bar"], key = "rep.show",
        tip = L["The faction you watch, with its standing in words and in its colour. It goes away while you watch none."] },
}
for _, e in ipairs(size("rep")) do rep[#rep + 1] = e end
rep[#rep + 1] = { type = "toggle", label = L["Faction name in the text"], key = "rep.showName" }
local HONOR_CHOICE = Which.Entry(WHICH)
local honor = {
    { type = "tab", text = L["Honor"] },
    HONOR_CHOICE,
    { type = "toggle", label = L["Honor bar"], key = "honor.show",
        tip = L["Your PvP rank and the rank points to the next one, with the rank's title in the text. Where the game has honor levels instead, your honor level. Off until you tick it."] },
}
for _, e in ipairs(size("honor")) do honor[#honor + 1] = e end
-- The XP and reputation settings change only Fathom's bars: greyed out,
-- saying so, with the game's bars or hidden (Which.Needs).
Which.NeedsAfter(WHICH, xp, CHOICE)
Which.NeedsAfter(WHICH, rep, REP_CHOICE)
Which.NeedsAfter(WHICH, honor, HONOR_CHOICE)
local options = {
    { type = "text", text = L["This page sets up the XP, reputation and honor bars, the micro menu and the bag bar. Move them in Edit Mode. Settings follow your profile."] },
}
for _, e in ipairs(xp) do options[#options + 1] = e end
for _, e in ipairs(rep) do options[#options + 1] = e end
for _, e in ipairs(honor) do options[#options + 1] = e end
for _, e in ipairs(ns.ButtonOptions()) do options[#options + 1] = e end

host:AddSettingsPage({
    title = L["Data bars"],
    options = options,
    onChange = function() apply() end,
})
