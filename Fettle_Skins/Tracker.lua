-- Fettle_Skins: the quest tracker skin (roadmap 4.5). The game's tracker,
-- found by name: ObjectiveTrackerFrame and its modules on modern clients,
-- QuestWatchFrame and its lines on classic-style ones.
--
-- What changes (modern): the tracker's header and each module's header get
-- a themed background (a frame of Fettle's behind them; the game's header
-- art fades out) and the theme's heading face in the accent colour; quest
-- titles and objective lines take the theme's faces at the game's sizes;
-- progress and timer bars get a flat fill in the accent colour on a themed
-- background, their borders and dark backing faded out. Classic-style: the
-- watch lines take the theme's face.
--
-- What never changes: where the tracker is and how big (Edit Mode owns
-- it), what it shows, its colours that mean something (complete, failed,
-- highlighted), the game's Edit Mode background, its buttons, and the
-- secure quest item buttons (protected frames are skipped).
--
-- Taint: restyling happens once out of combat when the skin is switched on
-- (and on theme and profile changes), and after that only from a secure
-- post-hook on the tracker's Update (ObjectiveTrackerFrame:Update, which
-- lays out every module; QuestWatch_Update on classic-style clients). The
-- hook runs after the game's own code has finished, calls nothing of the
-- game's (it only reads parentKeys and asks frames for their children),
-- writes no field, and only calls widget methods that aren't protected on
-- frames that aren't protected, so it may run in combat.
--
-- Questie: its tracker is its own frame, and when it is on Questie hides
-- the game's. The skin never shows, hides, moves or fades the tracker
-- itself, so it keeps whatever Questie set; it never touches a frame
-- whose name starts with "Questie" (even one Questie puts inside the
-- game's tracker); and if Questie replaces the game's update function, the
-- skin simply isn't called.

local _, ns = ...
local L = ns.L
local Skins = ns.Skins

-- Every module the modern tracker has had, by its global name, for
-- clients whose tracker doesn't list them in .modules.
local MODULES = {
    "ScenarioObjectiveTracker", "UIWidgetObjectiveTracker", "CampaignQuestObjectiveTracker",
    "QuestObjectiveTracker", "AdventureObjectiveTracker", "AchievementObjectiveTracker",
    "MonthlyActivitiesObjectiveTracker", "ProfessionsRecipeTracker", "BonusObjectiveTracker",
    "WorldQuestObjectiveTracker", "InitiativeTasksObjectiveTracker",
}
local BAR_BORDERS = { "BorderLeft", "BorderRight", "BorderMid" }

-- The game's tracker on this client, and which kind.
local function modern()
    local f = _G.ObjectiveTrackerFrame
    if type(f) == "table" and type(f.Update) == "function" then return f end
end
local function classic()
    local f = _G.QuestWatchFrame
    if type(f) == "table" and type(f.GetObjectType) == "function" then return f end
end

local skin

---------------------------------------------------------------------------
-- Modern: headers, blocks, lines, bars
---------------------------------------------------------------------------

-- A header (the tracker's or a module's): parent is the frame the header
-- sits in, which carries Fettle's backdrop behind it.
local function header(style, h, parent)
    if not ns.Plain(h) then return end
    style:Dim(h.Background)
    style:Backdrop(h, parent, 0, "surface", "line2")
    style:Font(h.Text, "head")
    style:TextColour(h.Text, "accent")
    -- The header's add animation fades its art back in: out again after.
    if h.AddAnim then
        Skins.HookScript(skin, h.AddAnim, "OnFinished", function() style:Dim(h.Background) end)
    end
end

-- Fade the bar's own dark backing (an unnamed BACKGROUND texture) out,
-- leaving its fill. Walks the regions without making a table.
local function dimBacking(style, fill, region, ...)
    if region == nil then return end
    if region ~= fill and ns.Usable(region) and region:GetObjectType() == "Texture"
        and region:GetDrawLayer() == "BACKGROUND" then
        style:Dim(region)
    end
    return dimBacking(style, fill, ...)
end

-- A progress or timer bar: holder.Bar is the game's StatusBar.
local function bar(style, holder)
    local b = holder.Bar
    if not ns.Plain(b) or b:GetObjectType() ~= "StatusBar" then return end
    for _, key in ipairs(BAR_BORDERS) do style:Dim(b[key]) end
    dimBacking(style, b:GetStatusBarTexture(), b:GetRegions())
    style:Bar(b, "accent")
    style:Backdrop(b, holder, 1, "bg", "line2")
    style:Font(b.Label or holder.Label, "body")
end

-- A line in a block: its text and dash.
local function lines(style, f, ...)
    if f == nil then return end
    if ns.Plain(f) then
        if f.Text then
            style:Font(f.Text, "body")
            style:Font(f.Dash, "body")
        end
        if f.Bar then bar(style, f) end
    end
    return lines(style, ...)
end

-- What a module's contents hold: blocks (a title and lines) and bars.
local function contents(style, f, ...)
    if f == nil then return end
    if ns.Plain(f) then
        if f.HeaderText then
            style:Font(f.HeaderText, "bodyBold")
            lines(style, f:GetChildren())
        elseif f.Bar then
            bar(style, f)
        end
    end
    return contents(style, ...)
end

local function module(style, m)
    if not ns.Plain(m) then return end
    header(style, m.Header, m)
    local c = m.ContentsFrame
    if ns.Plain(c) then contents(style, c:GetChildren()) end
end

-- Each module once: the tracker's list, then the known names.
local seen = {}
local function styleModern(style, tracker)
    header(style, tracker.Header, tracker)
    wipe(seen)
    if type(tracker.modules) == "table" then
        for _, m in ipairs(tracker.modules) do
            if not seen[m] then seen[m] = true; module(style, m) end
        end
    end
    for _, name in ipairs(MODULES) do
        local m = _G[name]
        if type(m) == "table" and not seen[m] then seen[m] = true; module(style, m) end
    end
    wipe(seen)
end

---------------------------------------------------------------------------
-- Classic-style: the watch lines
---------------------------------------------------------------------------

local function styleClassic(style)
    local most = tonumber(_G.MAX_QUESTWATCH_LINES) or 30
    for i = 1, most do
        local fs = _G["QuestWatchLine" .. i]
        if not fs then break end
        style:Font(fs, "body")
    end
end

---------------------------------------------------------------------------
-- The skin
---------------------------------------------------------------------------

local function restyle()
    local style = skin.style
    local tracker = modern()
    if tracker then
        styleModern(style, tracker)
    elseif classic() then
        styleClassic(style)
    end
end
ns.RestyleTracker = restyle

skin = Skins.Register({
    id = "tracker",
    tab = L["Quest tracker"],
    label = L["Quest tracker in your theme"],
    tip = L["Headers, quest titles, objectives and progress bars take your theme's colours and fonts. Untick it for the game's look, with no reload."],
    notes = {
        L["The quest tracker stays where Edit Mode puts it, at the size Edit Mode gives it."],
        L["Questie's own tracker is left as Questie draws it. When Questie hides the game's tracker, Fettle keeps it hidden."],
    },
    -- Loaded with the game's interface on most clients; load on demand on
    -- some.
    addon = "Blizzard_ObjectiveTracker",
    IsLoaded = function() return modern() ~= nil or classic() ~= nil end,
    Apply = function(self)
        local tracker = modern()
        if tracker then
            Skins.Hook(self, tracker, "Update", restyle)
        else
            Skins.HookGlobal(self, "QuestWatch_Update", restyle)
        end
        restyle()
    end,
})
