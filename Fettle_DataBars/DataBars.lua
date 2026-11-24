-- Fettle_DataBars: puts it together. The XP and reputation bars, their
-- events (only the game's XP and reputation events; no polling), the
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
-- tests/fettle/databars.lua checks every built-in theme.
local XP_COLOUR, RESTED_COLOUR, DONE_COLOUR = "accent", "mana", "dim"
local RESTED_ALPHA = 1

local xpBar = ns.NewBar("xp")
local repBar = ns.NewBar("rep")
ns.xpBar, ns.repBar = xpBar, repBar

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

function ns.UpdateXP(levelHint)
    if not xpBar.on then return end
    local s = host:GetDB().xp
    local d = Data.XP(levelHint)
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
        xpBar:SetShown(true)
        xpBar:RefreshTip()
        return
    end
    local text = Data.Text(s.text, d.cur, d.max)
    local rested = s.rested and d.rested > 0
    if rested and (s.text == "percent" or s.text == "full") then
        text = L["%s (%d%% rested)"]:format(text, Data.Percent(d.rested, d.max))
    end
    xpBar:SetColour(XP_COLOUR)
    xpBar:Set(d.cur, d.max, text)
    xpBar:SetRested(rested and math.min(d.cur + d.rested, d.max) or nil, d.max, RESTED_COLOUR, RESTED_ALPHA)
    xpBar:SetShown(true)
    xpBar:RefreshTip()
end

function xpBar.OnEvent(_, event, ...)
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
-- Applying the settings
---------------------------------------------------------------------------

local function apply()
    local db = host:GetDB()
    xpBar:Layout(db.xp)
    repBar:Layout(db.rep)
    xpBar:Enable(db.enabled and db.xp.show, XP_EVENTS)
    repBar:Enable(db.enabled and db.rep.show, REP_EVENTS)
    ns.UpdateXP()
    ns.UpdateRep()
    -- The game's bars hide with or without Fettle's.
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
-- bar or Fettle's action bar 1 (BOTTOM, 12 px up), so the bottom middle
-- has no free row. At the top, the game's zone widgets
-- (UIWidgetTopCenterContainerFrame: TOP, y -15, growing down; live
-- Blizzard_UIWidgetTopCenterFrame.xml) show in delves, battlegrounds,
-- arenas, scenarios and zone events, so the bars end above it, at y -12.
ns.PLACES = { xp = { "TOP", -120, -2 }, rep = { "TOP", 120, -2 } }
local function movable(bar, key, label)
    local p = ns.PLACES[key]
    host:AddMovable(bar.frame, key, { label = label, point = p[1], x = p[2], y = p[3] })
end
movable(xpBar, "xp", L["XP bar"])
movable(repBar, "rep", L["Reputation bar"])

apply()
host:On("PROFILE_CHANGED", apply)
host:On("LIMITS_CHANGED", apply) -- a limit clamped a setting (Host:SetLimits)
host:On("THEME_CHANGED", function()
    xpBar:Style()
    repBar:Style()
end)

---------------------------------------------------------------------------
-- Settings
---------------------------------------------------------------------------

local Which = Fettle.Which
local WHICH = {
    label = L["XP and reputation bars shown"], host = host, apply = apply, noun = L["status bars"], plural = true,
    tip = L["{name}'s: its own XP and reputation bars, which move in Edit Mode. The game's: its status bars at the bottom of the screen, which also carry honor and other bars {name} doesn't have. Both, or neither."],
    settings = function() return host:GetDB() end,
    -- Fettle puts the game's bars back without a reload.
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
-- tab above every tab, so the XP and reputation choice there showed on the
-- micro menu and bag bar tabs too. It opens the XP tab and the Reputation
-- tab instead (one setting, two dropdowns). One tab for both would be
-- taller than a section may be (tests/fettle/page_budget.lua).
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
-- The XP and reputation settings change only Fettle's bars: greyed out,
-- saying so, with the game's bars or hidden (Which.Needs).
Which.NeedsAfter(WHICH, xp, CHOICE)
Which.NeedsAfter(WHICH, rep, REP_CHOICE)
local options = {
    { type = "text", text = L["This page sets up the XP and reputation bars, the micro menu and the bag bar. Move them in Edit Mode. Settings follow your profile."] },
}
for _, e in ipairs(xp) do options[#options + 1] = e end
for _, e in ipairs(rep) do options[#options + 1] = e end
for _, e in ipairs(ns.ButtonOptions()) do options[#options + 1] = e end

host:AddSettingsPage({
    title = L["Data bars"],
    options = options,
    onChange = function() apply() end,
})
