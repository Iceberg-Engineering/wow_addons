-- Fettle_Skins: the quest tracker skin (roadmap 4.5). The game's tracker,
-- found by name: ObjectiveTrackerFrame and its modules on modern clients,
-- QuestWatchFrame and its lines on classic-style ones.
--
-- What changes (modern): the tracker's header and each module's header get
-- a themed background (a frame of Fettle's behind them; the game's header
-- art fades out) and the accent colour; the tracker's own font objects
-- (ObjectiveTrackerHeaderFont, ObjectiveTrackerLineFont) take the theme's
-- heading and body faces at the size the game gives them, so headers,
-- quest titles and objectives follow, and so does the game's text size
-- setting; progress and timer bars get a flat fill in the accent colour on
-- a themed background, their borders, frame art and dark backing faded
-- out. Classic-style: the watch lines take the theme's face.
--
-- What never changes: where the tracker is and how big (Edit Mode owns
-- it), what it shows, its colours that mean something (complete, failed,
-- highlighted), the game's Edit Mode background, its buttons, the bars'
-- icons and glow animations, and the secure quest item buttons (explicitly
-- protected frames are skipped).
--
-- Taint and hooks: restyling happens once out of combat when the skin is
-- switched on (and on theme and profile changes), and after that only
-- from secure post-hooks. Each module's own Update (the container calls
-- module:Update(availableHeight, dirtyUpdate) on the module, so a hook on
-- each module sees every layout, including the dirty updates the
-- container runs next frame through a closure it made of its own Update
-- at load, which a hook on ObjectiveTrackerFrame:Update would never see);
-- ObjectiveTrackerFrame:Update and AddModule for the tracker's header and
-- for modules added later; SetFontObject on the two font objects (the
-- game's text size setting), which gives them the theme's face again at
-- the new size before the game lays the tracker out; QuestWatch_Update on
-- classic-style clients. The hooks run after the game's own code has
-- finished, call nothing of the game's (they only read parentKeys and ask
-- frames for their children and regions), write no field, and only call
-- widget methods that aren't protected, so they may run in combat.
--
-- Questie: its tracker is its own frame, and when it is on Questie hides
-- the game's. The skin never shows, hides, moves or fades the tracker
-- itself, so it keeps whatever Questie set; it never touches a frame
-- whose name starts with "Questie" (even one Questie puts inside the
-- game's tracker); and if Questie replaces the game's update function, the
-- skin simply isn't called.
--
-- Hidden (R4.2): the one choice on the tab is Fettle's look, the game's,
-- or hidden (Which.NO_BOTH over enabled and hideGame). Hidden works with
-- the skin off: Sync moves the tracker (ObjectiveTrackerFrame, or
-- QuestWatchFrame) under a hidden frame of Fettle's that covers UIParent,
-- out of combat, and never calls Hide or SetAlpha on it: the game shows
-- and hides it itself after every update (ObjectiveTrackerContainerMixin:
-- Update), and a faded tracker would still take clicks.
--
-- Taint, from the live source: ObjectiveTrackerFrame inherits
-- RightManagedFrameTemplate, whose OnShow and OnHide are
-- ManagedFrameMixin's (RightManagedFrameContainer:AddManagedFrame and
-- RemoveManagedFrame); its own OnShow also runs UpdateHeight. The client
-- runs those, and every shown child's OnShow and OnHide, in the security
-- of whatever changed the tracker's visibility. So when Fettle's
-- SetParent takes a shown tracker off the screen, the game's
-- RemoveManagedFrame (showingFrames, the container's Layout), UpdateHeight
-- (SetHeight, then OnSizeChanged marks the tracker dirty) and its
-- children's OnHide run as Fettle's code: tainted. There is no hide of a
-- shown tracker that avoids it (Hide, SetShown and SetParent all change
-- its visibility; a tracker Edit Mode has moved is out of showingFrames,
-- so RemoveManagedFrame returns at once, but its children's OnHide still
-- run). Only a tracker that isn't shown at the time moves with no script
-- run. So the taint is kept to the hide itself: hidden is applied once,
-- out of combat, and picking another choice never moves it back (that
-- would run AddManagedFrame and write showingFrames as Fettle's, which the
-- container then reads on every update): it comes back after a /reload,
-- and the page says so. The hidden frame covers UIParent because
-- UpdateHeight, in the default position, sizes the tracker from its
-- parent's height: under a frame with no size it would be 20 px tall,
-- leave its modules no room and hide itself for good.
--
-- The game moves the tracker itself through its own SetParent: Edit Mode's
-- ApplySystemAnchor (AddManagedFrame, whose UpdateFrame reparents it into
-- the container, for the default position; BreakFromFrameManager,
-- SetParent(UIParent), for a moved one). Once out of showingFrames (its
-- OnHide removed it) UpdateManagedFrames no longer touches it. A secure
-- post-hook on the tracker's SetParent (set once, the first time it is
-- hidden) moves it back under the hidden frame out of combat, while the
-- choice is hidden; each such move is the same tainted hide again. Its
-- Edit Mode selection is a child, so a hidden tracker can't be moved in
-- Edit Mode.

local _, ns = ...
local L = ns.L
local host = ns.host
local Skins = ns.Skins
local Which = Fettle.Which

-- Every module the modern tracker has had, by its global name, for
-- clients whose tracker doesn't list them in .modules.
local MODULES = {
    "ScenarioObjectiveTracker", "UIWidgetObjectiveTracker", "CampaignQuestObjectiveTracker",
    "QuestObjectiveTracker", "AdventureObjectiveTracker", "AchievementObjectiveTracker",
    "MonthlyActivitiesObjectiveTracker", "ProfessionsRecipeTracker", "BonusObjectiveTracker",
    "WorldQuestObjectiveTracker", "InitiativeTasksObjectiveTracker",
}
-- The tracker's own font objects and the theme role for each. Strings
-- that follow one of them are styled through it, never one by one.
local FONT_OBJECTS = { { "ObjectiveTrackerHeaderFont", "head" }, { "ObjectiveTrackerLineFont", "body" } }
-- The bars' frame art: the plain bar's borders, and the bonus and
-- scenario bars' frame and the ring behind their icon. Their glow, sheen
-- and starburst animations (alpha 0 until they play) are left alone.
local BAR_ART = { "BorderLeft", "BorderRight", "BorderMid", "BarFrame", "IconBG" }
-- The animations a header has that fade its art in: a module header's
-- AddAnim, and HeaderOpenAnim where a client's header has one (each only
-- when it exists).
local HEADER_ANIMS = { "AddAnim", "HeaderOpenAnim" }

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
-- Modern: font objects, headers, blocks, lines, bars
---------------------------------------------------------------------------

local function fontObjects(style)
    for _, fo in ipairs(FONT_OBJECTS) do
        local obj = _G[fo[1]]
        if type(obj) == "table" then style:Font(obj, fo[2]) end
    end
end

-- Is this font string following one of the tracker's font objects (and so
-- styled through it)?
local function followsTracker(fs)
    if type(fs) ~= "table" or type(fs.GetFontObject) ~= "function" then return false end
    local obj = fs:GetFontObject()
    if obj == nil then return false end
    for _, fo in ipairs(FONT_OBJECTS) do
        if obj == _G[fo[1]] then return true end
    end
    return false
end

-- A string's face: through the tracker's font object when it follows one,
-- else its own.
local function text(style, fs, role)
    if fs and not followsTracker(fs) then style:Font(fs, role) end
end

-- A header (the tracker's or a module's): parent is the frame the header
-- sits in, which carries Fettle's backdrop behind it.
-- The header's art (Background) fades in with the game's animations, so
-- what is given back on restore is the template's alpha (1), never one
-- read half way through. The animations' glow and shine pieces are left
-- alone.
local HEADER_ART_ALPHA = 1
local function header(style, h, parent)
    if not ns.Plain(h) then return end
    style:Dim(h.Background, HEADER_ART_ALPHA)
    style:Backdrop(h, parent, 0, "surface", "line2")
    text(style, h.Text, "head")
    style:TextColour(h.Text, "accent")
    -- The header's animations fade its art back in: out again after.
    for _, key in ipairs(HEADER_ANIMS) do
        local anim = h[key]
        if type(anim) == "table" then
            Skins.HookScript(skin, anim, "OnFinished", function() style:Dim(h.Background, HEADER_ART_ALPHA) end)
        end
    end
end

-- Fade the bar's own dark backing (BarBG, or an unnamed BACKGROUND
-- texture) out, leaving its fill and its icon. Walks the regions without
-- making a table.
local function dimBacking(style, fill, icon, region, ...)
    if region == nil then return end
    if region ~= fill and region ~= icon and ns.Usable(region) and region:GetObjectType() == "Texture"
        and region:GetDrawLayer() == "BACKGROUND" then
        style:Dim(region)
    end
    return dimBacking(style, fill, icon, ...)
end

-- A progress or timer bar: holder.Bar is the game's StatusBar.
local function bar(style, holder)
    local b = holder.Bar
    if not ns.Plain(b) or b:GetObjectType() ~= "StatusBar" then return end
    for _, key in ipairs(BAR_ART) do style:Dim(b[key]) end
    dimBacking(style, b:GetStatusBarTexture(), b.Icon, b:GetRegions())
    style:Bar(b, "accent")
    style:Backdrop(b, holder, 1, "bg", "line2")
    text(style, b.Label or holder.Label, "body")
end

-- What a block holds: its lines (text and dash), the only frames the game
-- parents to a block. (Bars and right-edge frames such as quest item
-- buttons are parented to the module's ContentsFrame and only anchored to
-- the block or line; a bar found here, on a client that does parent it to
-- the block, is styled the same.)
local function lines(style, f, ...)
    if f == nil then return end
    if ns.Plain(f) then
        if f.Text then
            text(style, f.Text, "body")
            text(style, f.Dash, "body")
        end
        if f.Bar then bar(style, f) end
    end
    return lines(style, ...)
end

-- What a module's contents hold: blocks (a title and lines) and the bars
-- the module acquired for them.
local function contents(style, f, ...)
    if f == nil then return end
    if ns.Plain(f) then
        if f.HeaderText then
            text(style, f.HeaderText, "bodyBold")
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

-- After one module's own Update.
local function moduleUpdated(m)
    module(skin.style, m)
end

-- A module's Update hooked, once.
local function hookModule(m)
    if type(m) == "table" then Skins.Hook(skin, m, "Update", moduleUpdated) end
end

-- Each module once: the tracker's list, then the known names. fn(m).
local seen = {}
local function eachModule(tracker, fn)
    wipe(seen)
    if type(tracker.modules) == "table" then
        for _, m in ipairs(tracker.modules) do
            if type(m) == "table" and not seen[m] then seen[m] = true; fn(m) end
        end
    end
    for _, name in ipairs(MODULES) do
        local m = _G[name]
        if type(m) == "table" and not seen[m] then seen[m] = true; fn(m) end
    end
    wipe(seen)
end

local function styleAll(style, tracker)
    fontObjects(style)
    header(style, tracker.Header, tracker)
    eachModule(tracker, function(m) module(style, m) end)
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
-- Hidden: under a hidden frame of Fettle's
---------------------------------------------------------------------------

local hiddenParent
local hidden = {} -- [tracker] = true while the choice keeps it hidden
local hooked = {} -- [tracker] = true once its SetParent hook is in
local hidHere = false -- Fettle moved it this session: back after a /reload

-- Covers UIParent, so the tracker's UpdateHeight sizes it as in the game.
local function holder()
    if not hiddenParent then
        hiddenParent = CreateFrame("Frame", nil, UIParent)
        hiddenParent:SetAllPoints(UIParent)
        hiddenParent:Hide()
    end
    return hiddenParent
end

local function rehide(f)
    if hidden[f] and f:GetParent() ~= hiddenParent then
        hidHere = true
        f:SetParent(holder())
    end
end

-- After the game has reparented the tracker (Edit Mode's layouts): under
-- the hidden frame again once out of combat, while the choice is hidden.
local function reparented(f, parent)
    if hidden[f] and parent ~= hiddenParent then
        host:RunOutOfCombat(function() rehide(f) end, "skin.tracker.rehide")
    end
end

local function hideTracker(f)
    hidden[f] = true
    if not hooked[f] then
        hooked[f] = true
        hooksecurefunc(f, "SetParent", function(self, parent) ns.safe(reparented, self, parent) end)
    end
    rehide(f)
end

-- Never moved back by Fettle (see the top of the file): the game's
-- tracker comes back after a /reload, or when the game moves it itself.
local function showTracker(f)
    hidden[f] = nil
end

-- True while the choice keeps the game's tracker hidden (for tests).
function ns.TrackerHidden()
    local f = modern() or classic()
    return f ~= nil and hidden[f] == true
end

---------------------------------------------------------------------------
-- The skin
---------------------------------------------------------------------------

local function restyle()
    local style = skin.style
    local tracker = modern()
    if tracker then
        styleAll(style, tracker)
    elseif classic() then
        styleClassic(style)
    end
end
ns.RestyleTracker = restyle

-- The tab's choice. Fettle's look stores hideGame too (Which.Set), so the
-- reload note is said here, whenever a tracker Fettle hid this session is
-- asked back.
local function trackerEntry()
    local e = Which.Entry({
        label = L["Quest tracker"], noBoth = true, host = host, noun = L["quest tracker"],
        tip = L["Fettle's gives headers, quest titles, objectives and progress bars your theme's colours and fonts. Hidden takes the whole tracker off the screen; once hidden, it comes back after a /reload when you pick another choice. Edit Mode can't show or move it while it is hidden."],
        settings = function() return Skins.Settings(skin) end,
        apply = function() Skins.Refresh(skin) end,
        wasHidden = function() return false end,
    })
    e.set = function(v)
        local s = Skins.Settings(skin)
        local was = not s.enabled and s.hideGame
        Which.Set(s, v)
        Skins.Refresh(skin)
        if was and v ~= "none" and hidHere then
            host:Print(L["The game's %s comes back after a /reload."]:format(L["quest tracker"]))
        end
    end
    return e
end

skin = Skins.Register({
    id = "tracker",
    tab = L["Quest tracker"],
    switch = false, -- its one choice below sets enabled
    options = {
        trackerEntry(),
        { type = "text", text = L["The quest tracker stays where Edit Mode puts it, at the size Edit Mode gives it."] },
        { type = "text", text = L["Questie's own tracker is left as Questie draws it. When Questie hides the game's tracker, Fettle leaves it hidden."] },
    },
    -- Loaded with the game's interface on most clients; load on demand on
    -- some.
    addon = "Blizzard_ObjectiveTracker",
    IsLoaded = function() return modern() ~= nil or classic() ~= nil end,
    Apply = function(self)
        local tracker = modern()
        if tracker then
            -- Each module's own layouts.
            eachModule(tracker, hookModule)
            -- The tracker's header, on its full updates; modules the game
            -- adds later.
            Skins.Hook(self, tracker, "Update", function(t)
                fontObjects(self.style)
                header(self.style, t.Header, t)
            end)
            Skins.Hook(self, tracker, "AddModule", function(_, m) hookModule(m) end)
            -- The game's text size: the font objects are given another
            -- font object's font; the theme's face again, at that size.
            for _, fo in ipairs(FONT_OBJECTS) do
                local obj = _G[fo[1]]
                Skins.Hook(self, obj, "SetFontObject", function() self.style:Font(obj, fo[2]) end)
            end
        else
            Skins.HookGlobal(self, "QuestWatch_Update", restyle)
        end
        restyle()
    end,
    -- At every refresh, the skin on or off: hidden is "none" (not Fettle's
    -- look, the game's hidden).
    Sync = function(self)
        local s = Skins.Settings(self)
        local f = modern() or classic()
        if not f then return end
        if type(s) == "table" and not s.enabled and s.hideGame then
            hideTracker(f)
        else
            showTracker(f)
        end
    end,
})
