-- Skins (roadmap 4.5): the skin framework and the quest tracker skin.
-- Themed headers, fonts and progress bars on the game's tracker; nothing
-- moved, scaled or written on the game's frames; protected quest item
-- buttons left alone, in combat too; the game's look back without a
-- reload; theme and profile changes; a load-on-demand tracker; the
-- classic-style QuestWatchFrame; Questie's tracker loaded next to it; and
-- the settings page at 100% and 130% text.
local T = dofile("tests/lib/wow.lua")
-- Every game frame this suite hides is checked against what its code calls
-- on its parent (tests/lib/parents.lua), before each reset and at the end.
T.auditHeld = true
local W, F, ns, skin, style, tracker, host, Themes

local GAME_FONT = "Fonts\\FRIZQT__.TTF"
local WHITE = "Interface\\Buttons\\WHITE8x8"
local GAME_BAR = "Interface\\TargetingFrame\\UI-StatusBar"

local settingsStub = T.settingsStub

-- Secure hooks may add to the game's tables; nothing else may. The hooks
-- run as addon code (T.trackHooks), so their protected calls in combat count.
local hooked, hookCount

local function fieldsWritten() return T.fieldsWritten(T.tracker.frames, T.tracker.keys, hooked) end

local function quests()
    W.quests = {
        quest = {
            { id = 1, title = "A Threat Within", objectives = { "Kobold Vermin slain: 4/10" }, item = true },
            { id = 2, title = "Wolves Across the Border", objectives = { "Tough Wolf Meat: 2/8", "Talk to Eagan" } },
        },
        bonus = {
            { id = 9, title = "Clear the Mine", objectives = { "Clear the mine" }, progress = 40, timer = true },
        },
    }
end

-- A fresh world with the tracker installed before Fathom loads (opts as
-- for T.installObjectiveTracker; opts.late installs it after).
local function world(opts)
    opts = opts or {}
    T.reset()
    settingsStub()
    T.installTooltip()
    hooked, hookCount = T.trackHooks()
    W = T.world
    -- Like the client: a protected frame anchored to a block makes the
    -- block, the module's contents, the module and the tracker implicitly
    -- protected. The live quest item button is a plain Button; the skin's
    -- own checks use a protected one (opts.secureItem, the stricter case)
    -- unless opts.liveItem.
    T.implicitProtection = true
    quests()
    if opts.sv then W.sv = opts.sv end
    if opts.secureItem == nil and not opts.liveItem then opts.secureItem = true end
    if not opts.late then tracker = T.installObjectiveTracker(opts) end
    if opts.before then opts.before() end
    T.addon("Fathom_Options")
    T.addon("Fathom_Skins")
    F = T.loadAddon("Fathom", { modulesOn = true })
    Themes = F.Themes
    T.login()
    T.strictFrames = true
    ns = W.addons.Fathom_Skins.ns
    host = ns.host
    skin = ns.Skins.byId.tracker
    style = skin.style
end

local function font(fs) return (fs:GetFont()) end
local function size(fs) return select(2, fs:GetFont()) end
local rgb = T.rgb
local function theme(token)
    local r, g, b = host:Color(token)
    return table.concat({ r, g, b }, ",")
end
local function backdropOf(target) return style.backdrops[target] end
-- A module's blocks, in order.
local function block(m, i)
    local found = {}
    for _, c in ipairs({ m.ContentsFrame:GetChildren() }) do
        if rawget(c, "HeaderText") then found[#found + 1] = c end
    end
    return found[i]
end
-- Every bar holder of a module: in its contents (live) or in its blocks
-- (opts.barsInBlock).
local function holders(m)
    local out = {}
    local function scan(f)
        for _, c in ipairs({ f:GetChildren() }) do
            if rawget(c, "Bar") then out[#out + 1] = c end
        end
    end
    scan(m.ContentsFrame)
    for _, c in ipairs({ m.ContentsFrame:GetChildren() }) do
        if rawget(c, "HeaderText") then scan(c) end
    end
    return out
end
-- The game's dirty update: the container's closure of its own Update.
local function dirty() T.tracker.dirty() end

world()
T.eq(F.Modules.state.Skins.status, "loaded", "module loaded")
T.check(F.Modules.byKey.Skins.optIn ~= nil, "opt-in: restyling the game's frames is the player's choice")
local toc = T.readToc("Fathom_Skins/Fathom_Skins.toc")
T.eq(toc.LoadOnDemand, "1", "load on demand")
T.eq(toc.Dependencies, "Fathom", "needs the core")
T.check(skin ~= nil and skin.active, "the quest tracker skin is on by default and active")
T.eq(type(skin.IsLoaded), "function", "a skin says whether its target is loaded")
T.eq(skin.addon, "Blizzard_ObjectiveTracker", "and names the addon it waits for")

---------------------------------------------------------------------------
-- The modern tracker, themed through the game's dirty updates (which never
-- go through ObjectiveTrackerFrame:Update)
---------------------------------------------------------------------------
local head, body = Themes.Font("head"), Themes.Font("body")
T.check(head ~= GAME_FONT and body ~= GAME_FONT, "the theme has its own fonts (RaidSage)")
local pointsBefore = #tracker.points
local lineFont, headerFont = T.tracker.lineFont, T.tracker.headerFont
-- New quests, laid out only by the container's dirty closure.
table.insert(W.quests.quest, { id = 6, title = "Collecting Kelp", objectives = { "Crystal Kelp Frond: 0/4" }, progress = 50 })
dirty()
local qm, bm = T.tracker.modules[1], T.tracker.modules[2]
-- With a quest item in it, the whole tracker is implicitly protected; it
-- is themed all the same (only explicitly protected frames are skipped).
for _, f in ipairs({ tracker, qm, qm.ContentsFrame, block(qm, 1) }) do
    local any, explicit = f:IsProtected()
    T.check(any and not explicit, "implicitly protected by the quest item button: " .. tostring(f.name or f.kind))
end

-- The tracker's font objects take the theme's faces at the game's sizes.
T.eq(font(headerFont), head, "the tracker's header font object in the theme's heading face")
T.eq(size(headerFont), 14, "at the game's size")
T.eq(font(lineFont), body, "its line font object in the body face")
T.eq(size(lineFont), 12, "at the game's size")

-- Headers: the game's art faded, Fathom's backdrop behind, theme text.
for _, h in ipairs({ tracker.Header, qm.Header, bm.Header }) do
    T.eq(h.Background.alpha, 0, "the game's header art fades out")
    local bd = backdropOf(h)
    T.check(bd and bd:IsShown(), "a themed backdrop behind the header")
    T.eq(bd:GetParent(), h:GetParent(), "a child of the header's parent, not of the game's header")
    T.eq(bd:GetFrameLevel(), h:GetParent():GetFrameLevel(), "under the header")
    T.eq(bd.points[1][2], h, "anchored to the header")
    T.eq(rgb(bd.fill.color), theme("surface"), "in the theme's surface colour")
    T.eq(font(h.Text), head, "header text in the theme's heading face")
    T.eq(h.Text:GetFontObject(), headerFont, "still following the game's font object")
    T.eq(rgb(h.Text.textColor), theme("accent"), "in the accent colour")
end
-- Blocks and lines follow the line font object.
local b1 = block(qm, 1)
T.eq(font(b1.HeaderText), body, "quest titles in the theme's face")
T.eq(b1.HeaderText:GetFontObject(), lineFont, "through the line font object, never a font of their own")
T.eq(rgb(b1.HeaderText.textColor), "1,0.82,0", "keeping the game's colour (it means something)")
local lineCount = 0
for _, c in ipairs({ b1:GetChildren() }) do
    if rawget(c, "Text") then
        lineCount = lineCount + 1
        T.eq(font(c.Text), body, "objective text in the theme's face")
        T.eq(c.Text:GetFontObject(), lineFont, "following the line font object")
    end
end
T.eq(lineCount, 1, "the block's line found (only lines are parented to a block)")
-- The protected quest item button: parented to the module's contents,
-- anchored to its block, and left alone.
local item
for _, c in ipairs({ qm.ContentsFrame:GetChildren() }) do if c.protected then item = c end end
T.check(item ~= nil and item.points[1][2] == b1, "the quest's item button, anchored to its block")
T.eq(font(item.Text), GAME_FONT, "nothing on the protected item button is restyled")
T.eq(backdropOf(item), nil, "and no backdrop goes behind it")
-- Bars, as on live: parented to the contents, anchored to their block.
local plain = holders(qm)[1]
T.check(plain and plain:GetParent() == qm.ContentsFrame and plain.points[1][2] == block(qm, 3),
    "a progress bar in the module's contents, anchored to its block")
local bar = plain.Bar
T.eq(bar.BorderLeft.alpha .. bar.BorderRight.alpha .. bar.BorderMid.alpha, "000", "the bar's borders fade out")
T.eq(T.tracker.backings[bar].alpha, 0, "and its dark backing")
T.eq(bar:GetStatusBarTexture().alpha, 1, "but not its fill")
T.eq(bar.statusBarTexture, WHITE, "a flat fill")
T.eq(rgb(bar.barColor), theme("accent"), "in the accent colour")
local bbd = backdropOf(bar)
T.check(bbd and bbd:IsShown() and bbd:GetParent() == plain, "a themed backdrop behind the bar, on the bar's holder")
T.eq(bbd:GetFrameLevel(), plain:GetFrameLevel(), "under the bar")
T.eq(rgb(bbd.fill.color), theme("bg"), "in the theme's background colour")
T.eq(font(bar.Label), body, "the bar's label in the theme's face")
-- The bonus bar's own art.
local bonus, timer
for _, c in ipairs(holders(bm)) do
    if rawget(c, "Label") then timer = c else bonus = c end
end
local bb = bonus.Bar
T.eq(bb.BarFrame.alpha .. bb.IconBG.alpha .. bb.BarBG.alpha, "000", "a bonus bar's frame, icon ring and backing fade out")
T.eq(bb.Icon.alpha, 1, "its icon stays")
T.eq(bb.BarGlow.alpha .. bb.Sheen.alpha .. bb.Starburst.alpha .. bb.BarFrame2.alpha, "0000", "its glow pieces keep their own alpha")
T.check(style.alphas[bb.BarGlow] == nil and style.alphas[bb.Sheen] == nil and style.alphas[bb.Starburst] == nil,
    "and are never touched")
T.eq(bb.statusBarTexture, WHITE, "a flat fill")
T.eq(font(timer.Label), body, "a timer bar's label in the theme's face")
T.eq(timer.Bar.statusBarTexture, WHITE, "and its bar")
T.eq(timer.Bar:GetStatusBarTexture().atlas, nil, "its atlas fill replaced")

-- The walk after each module's Update runs on every quest update, in
-- combat too (P3-12): a block, line or bar seen before is not asked its
-- name again (whether a frame is usable is kept per frame).
do
    local named = 0
    local function counted(self) named = named + 1 return rawget(self, "name") end
    for _, f in ipairs(T.tracker.frames) do rawset(f, "GetName", counted) end
    dirty()
    for _, f in ipairs(T.tracker.frames) do rawset(f, "GetName", nil) end
    T.eq(named, 0, "an update of blocks already seen asks no frame its name")
    T.eq(font(bar.Label), body, "and the bars are still themed")
end

-- Nothing moved, sized or scaled; the tracker stays where Edit Mode put it.
T.eq(#tracker.points, pointsBefore, "the tracker isn't moved")
T.eq(tracker.scale, nil, "or scaled")
T.eq(tracker:GetParent(), T.tracker.container, "or reparented (it stays in the game's right managed container)")
T.eq(tracker.NineSlice.alpha, 1, "the game's Edit Mode background is left to Edit Mode")

-- The header's animations fade the game's art back in: out again.
qm.Header.Background:SetAlpha(1)
qm.Header.AddAnim.scripts.OnFinished(qm.Header.AddAnim)
T.eq(qm.Header.Background.alpha, 0, "faded out again after the add animation")
tracker.Header.Background:SetAlpha(0.6)
tracker.Header.HeaderOpenAnim.scripts.OnFinished(tracker.Header.HeaderOpenAnim)
T.eq(tracker.Header.Background.alpha, 0, "and after the header's open animation")

-- The backdrop follows its header's Show and Hide at the next update; no
-- script is hooked on the game's header for it.
qm.Header:Hide()
dirty()
T.check(not backdropOf(qm.Header):IsShown(), "a hidden header's backdrop hides at the next update")
qm.Header:Show()
dirty()
T.check(backdropOf(qm.Header):IsShown(), "and shows again")
T.eq(qm.Header.hooks.OnShow, nil, "no OnShow hooked on the game's header")
T.eq(bar.hooks.OnHide, nil, "no OnHide hooked on the game's bar")

-- The game's text size (Edit Mode): the font objects take another
-- object's font; the theme's face again, at the new size, before the
-- tracker is laid out.
local faceDuringLayout
local realUpdate = qm.Update
local spyKeys = T.tracker.keys[qm]
qm.Update = function(self, ...)
    faceDuringLayout = font(lineFont)
    return realUpdate(self, ...)
end
spyKeys.Update = true
ObjectiveTrackerManager:SetTextSize(16)
qm.Update = realUpdate
T.eq(faceDuringLayout, body, "the tracker is laid out with the theme's face after a text size change")
T.eq(size(lineFont), 16, "at the size the game chose")
T.eq(size(b1.HeaderText), 16, "and its lines follow it")
T.eq(font(b1.HeaderText), body, "in the theme's face")
T.eq(size(qm.Header.Text), 18, "headers too")
T.eq(font(qm.Header.Text), head, "in the heading face")
ObjectiveTrackerManager:SetTextSize(12)
T.eq(size(b1.HeaderText), 12, "and back")

---------------------------------------------------------------------------
-- In combat: the game updates the tracker, the hooks restyle what is new
-- and never touch the protected item buttons
---------------------------------------------------------------------------
T.enterCombat()
table.insert(W.quests.quest, { id = 3, title = "Bounty on Murlocs", objectives = { "Torn Murloc Fin: 0/8" }, item = true })
table.insert(W.quests.bonus, { id = 10, title = "Rescue the Miners", objectives = { "Miners freed" }, progress = 10 })
dirty()
local themedBars = 0
for _, c in ipairs(holders(bm)) do
    if c.Bar.statusBarTexture == WHITE then themedBars = themedBars + 1 end
end
T.eq(themedBars, 3, "a bar added in combat is themed by the module's hook")
T.eq(#W.secureCalls, 0, "no protected calls from addon code in combat")
-- A module added in combat, already holding a quest item: its header's
-- backdrop would go inside a protected frame, so it waits for the end of
-- combat, and then the skin makes it.
W.quests.campaign = { { id = 20, title = "The Campaign", objectives = { "Speak to Anduin" }, item = true } }
local cm = T.tracker.addModule("campaign", "CampaignQuestObjectiveTracker", "Campaign")
dirty()
T.check(select(1, cm:IsProtected()), "the new module is implicitly protected")
T.eq(font(block(cm, 1).HeaderText), body, "its lines are themed (the font object)")
T.eq(cm.Header.Background.alpha, 0, "its header art faded at once")
T.eq(backdropOf(cm.Header), nil, "its backdrop waits: nothing is made inside a protected frame in combat")
T.eq(#W.secureCalls, 0, "no protected call")
T.leaveCombat()
T.check(backdropOf(cm.Header) and backdropOf(cm.Header):IsShown(), "made when combat ends")
-- A module whose header is hidden when its backdrop is first made.
W.quests.world = { { id = 30, title = "World Quest", objectives = { "Do it" } } }
local wm = T.tracker.addModule("world", "WorldQuestObjectiveTracker", "World Quests")
wm.Header:Hide()
dirty()
T.check(backdropOf(wm.Header) ~= nil and not backdropOf(wm.Header):IsShown(), "a backdrop made for a hidden header starts hidden")
wm.Header:Show()
dirty()
T.check(backdropOf(wm.Header):IsShown(), "and shows with it")

-- Each font string's font is changed once, then left: an update with
-- nothing new sets nothing.
local changed = 0
local realSetFont = bar.Label.SetFont
bar.Label.SetFont = function(self, ...) changed = changed + 1 return realSetFont(self, ...) end
T.tracker.keys[bar.Label].SetFont = true -- the test's own spy
dirty()
T.eq(changed, 0, "a themed font isn't set again on every update")
bar.Label.SetFont = nil
T.tracker.keys[bar.Label].SetFont = nil
-- The game gives a label its font object again: themed again.
bar.Label:SetFontObject(_G.GameFontHighlightMedium)
dirty()
T.eq(font(bar.Label), body, "a font the game put back is themed again")
-- A font the client refuses: the game's stays, and isn't tried on every update.
W.refusedFonts[body] = true
local label2 = bb.Label
label2:SetFontObject(_G.GameFontHighlightMedium)
dirty()
T.eq(font(label2), GAME_FONT, "a refused font leaves the game's")
W.refusedFonts[body] = nil

---------------------------------------------------------------------------
-- Theme change
---------------------------------------------------------------------------
Themes.Set("neutral")
T.eq(font(b1.HeaderText), Themes.Font("body"), "a theme change restyles the fonts")
T.eq(rgb(qm.Header.Text.textColor), theme("accent"), "and the colours")
T.eq(rgb(backdropOf(qm.Header).fill.color), theme("surface"), "and the backdrops")
T.eq(rgb(bar.barColor), theme("accent"), "and the bars")
Themes.Set("raidsage")
T.eq(font(b1.HeaderText), body, "and back")

---------------------------------------------------------------------------
-- The game's look, with no reload
---------------------------------------------------------------------------
local page = F.settingsPages.Skins
local db = host:GetDB()
local printed = #W.printed
db.tracker.enabled = false
page.onChange(host, "tracker.enabled", false)
T.check(not skin.active, "switched off")
T.eq(#W.printed, printed, "no reload note: the game's look is back at once")
T.eq(font(headerFont) .. "/" .. size(headerFont), GAME_FONT .. "/14", "the game's header font object back")
T.eq(font(lineFont) .. "/" .. size(lineFont), GAME_FONT .. "/12", "and line font object")
for _, h in ipairs({ tracker.Header, qm.Header, bm.Header }) do
    T.eq(h.Background.alpha, 1, "the game's header art is back")
    T.check(not backdropOf(h):IsShown(), "Fathom's backdrop hidden")
    T.eq(font(h.Text), GAME_FONT, "the game's header font")
    T.eq(rgb(h.Text.textColor), "1,0.82,0", "and colour")
end
T.eq(font(b1.HeaderText), GAME_FONT, "quest titles in the game's font")
T.eq(bar.Label:GetFontObject(), _G.GameFontHighlightMedium, "a label given a font of its own follows its font object again")
T.eq(font(bar.Label), GAME_FONT, "the game's font")
_G.GameFontHighlightMedium:SetFontObject("ObjectiveTrackerFont16")
T.eq(size(bar.Label), 16, "and follows a change to its font object")
_G.GameFontHighlightMedium:SetFontObject("ObjectiveTrackerFont14")
T.eq(bar.statusBarTexture, GAME_BAR, "the game's bar texture")
T.eq(rgb(bar.barColor), "0.26,0.42,1", "and colour")
T.eq(bar.BorderMid.alpha, 1, "its borders")
T.eq(T.tracker.backings[bar].alpha, 1, "and backing")
T.eq(bb.BarFrame.alpha .. bb.IconBG.alpha .. bb.BarBG.alpha, "111", "a bonus bar's art is back")
T.check(not bbd:IsShown(), "no backdrop behind the bar")
T.eq(timer.Bar:GetStatusBarTexture().atlas, "UI-Frame-Bar-Fill-Blue", "a bar's atlas fill is given back as an atlas")
T.eq(tracker.Header.Background.alpha, 1, "header art back at its own alpha")
qm.Header:Hide()
qm.Header:Show()
dirty()
T.check(not backdropOf(qm.Header):IsShown(), "while the skin is off, no backdrop shows")
T.check(style:IsEmpty(), "nothing left restyled")
-- The game's text size still works on the game's look.
ObjectiveTrackerManager:SetTextSize(14)
T.eq(font(lineFont) .. "/" .. size(b1.HeaderText), GAME_FONT .. "/14", "the game's text size, in the game's font")
ObjectiveTrackerManager:SetTextSize(12)
-- While off, the hooks do nothing.
table.insert(W.quests.bonus, { id = 11, title = "Gather Ore", objectives = { "Ore: 0/5" }, progress = 0 })
dirty()
local offBar = holders(bm)[#holders(bm)].Bar
T.eq(offBar.statusBarTexture, GAME_BAR, "the hooks leave the tracker alone while the skin is off")
-- On again, with the header art caught half way through its fade-in: the
-- alpha given back later is the template's, not the half-way one.
qm.Header.Background:SetAlpha(0.4)
db.tracker.enabled = true
page.onChange(host, "tracker.enabled", true)
T.eq(offBar.statusBarTexture, WHITE, "switched on again: restyled at once")
T.eq(font(lineFont), body, "font objects too")
T.eq(qm.Header.Background.alpha, 0, "headers too")
T.check(backdropOf(qm.Header):IsShown(), "the backdrop reused")

-- Switching off in combat waits for the end of combat.
T.enterCombat()
db.tracker.enabled = false
page.onChange(host, "tracker.enabled", false)
T.check(skin.active, "still on in combat")
T.leaveCombat()
T.check(not skin.active and font(b1.HeaderText) == GAME_FONT, "off when combat ends")
db.tracker.enabled = true
page.onChange(host, "tracker.enabled", true)

-- A profile with the skin off gives the game's look; back again.
F.DB.CreateProfile("Plain")
F.DB.GetProfile("Plain").Skins = { tracker = { enabled = false } }
F.DB.char.override = "Plain"
F.SetProfileChanged()
T.check(not skin.active and font(b1.HeaderText) == GAME_FONT, "a profile with the skin off gives the game's look")
F.DB.char.override = nil
F.SetProfileChanged()
T.check(skin.active and font(b1.HeaderText) == body, "and back")
db = host:GetDB()
db.tracker.enabled = false
page.onChange(host, "tracker.enabled", false)
T.eq(qm.Header.Background.alpha, 1, "art recorded mid-animation comes back at 1, not 0.4")
db.tracker.enabled = true
page.onChange(host, "tracker.enabled", true)

-- Two fonts of Fathom's in turn, then the game's look: the game's font
-- comes back, not the first of Fathom's.
local mono = Themes.Font("mono")
Themes.SetChosenFont("body", mono)
T.eq(font(b1.HeaderText), mono, "a chosen font restyles the quest titles")
T.eq(font(bar.Label), mono, "and the bar labels")
db.tracker.enabled = false
page.onChange(host, "tracker.enabled", false)
T.eq(font(b1.HeaderText), GAME_FONT, "after two of Fathom's fonts, the game's font comes back")
T.eq(font(bar.Label), GAME_FONT, "on labels too")
db.tracker.enabled = true
page.onChange(host, "tracker.enabled", true)
T.eq(font(b1.HeaderText), mono, "on again with the chosen font")
-- A font the client refuses: the game's font, not the last of Fathom's.
W.refusedFonts[head] = true
Themes.SetChosenFont("body", head)
T.eq(font(bar.Label), GAME_FONT, "a refused font falls back to the game's on a font string")
T.eq(font(lineFont), GAME_FONT, "and on a font object")
W.refusedFonts[head] = nil
Themes.ResetFonts()
T.eq(font(b1.HeaderText), body, "and the theme's again when it can")

-- An error in the skin's hook is caught (ns.safe, to the error handler)
-- and the game's own update has still done its work.
local errors = {}
local realHandler = _G.geterrorhandler
_G.geterrorhandler = function() return function(e) errors[#errors + 1] = tostring(e) end end
local realFont = Themes.Font
Themes.Font = function() error("skin trouble") end
table.insert(W.quests.quest, { id = 5, title = "Shipment to Stormwind", objectives = { "Deliver the crate" } })
local okUpdate, updateErr = pcall(dirty)
Themes.Font = realFont
T.check(okUpdate, "an error in the skin never reaches the game's update: " .. tostring(updateErr))
T.check(#errors >= 1 and errors[1]:find("skin trouble"), "it goes to the error handler")
local b5 = block(qm, 5)
T.check(b5 ~= nil and b5.HeaderText.text == "Shipment to Stormwind", "the game's update did its work")
-- Forbidden frames and secret values are skipped, quietly.
errors = {}
local forbidden = T.newObject("Frame", nil, qm.ContentsFrame)
forbidden.IsForbidden = function() return true end
forbidden.HeaderText = T.newObject("FontString", nil, forbidden)
forbidden.HeaderText.font = { GAME_FONT, 12, "" }
local forbiddenText = T.newObject("FontString", nil, block(qm, 2))
local secretLine = T.newObject("Frame", nil, block(qm, 2))
secretLine.Text = T.newObject("FontString", nil, secretLine)
secretLine.Text.font = { GAME_FONT, 12, "" }
secretLine.Text.GetFont = function() return GAME_FONT, T.Secret.new(12), "" end
local lineOfForbidden = T.newObject("Frame", nil, block(qm, 2))
lineOfForbidden.Text = forbiddenText
forbiddenText.font = { GAME_FONT, 12, "" }
forbiddenText.IsForbidden = function() return true end
dirty()
T.eq(font(forbidden.HeaderText), GAME_FONT, "a forbidden frame is left alone")
T.eq(font(forbiddenText), GAME_FONT, "a forbidden font string is left alone")
T.eq(font(secretLine.Text), GAME_FONT, "a font string whose size is secret is left alone")
T.eq(#errors, 0, "without an error")
T.eq(ns.readable(T.Secret.new(1)), false, "a secret value isn't readable")
T.eq(ns.readable(nil), false, "nor is nil")
T.eq(ns.readable(0), true, "a plain value is")
_G.geterrorhandler = realHandler

-- Nothing written on the game's frames, nothing protected in combat.
T.eq(fieldsWritten(), "", "no fields written on the game's frames (secure hooks only)")
T.eq(#W.secureCalls, 0, "no protected calls in combat")
for _, f in ipairs(T.frames) do
    T.check(f.scripts.OnUpdate == nil, "no OnUpdate on any frame (" .. tostring(f.name) .. ")")
end
-- The hooks: each module's own Update, the tracker's Update and AddModule,
-- the font objects' SetFontObject; each once, through every apply.
for _, m in ipairs({ qm, bm, cm, wm }) do
    T.eq(hookCount[m] and hookCount[m].Update, 1, "one secure hook on each module's Update: " .. m.name)
end
T.eq(hookCount[tracker].Update, 1, "one on the tracker's Update (its header)")
T.eq(hookCount[tracker].AddModule, 1, "one on AddModule (modules added later)")
T.eq(hookCount[lineFont].SetFontObject, 1, "one on each font object's SetFontObject")
T.eq(#qm.Header.AddAnim.hooks.OnFinished, 1, "one script hook on a header's animation, through every apply")
-- Churn: the header walk runs on every tracker
-- and module update, in combat too. It hands the animations one shared
-- handler, so an update builds no new function; and a skin refresh asked
-- for again (in combat, each addon loading) builds nothing new.
do
    local realHookScript, handed = ns.Skins.HookScript, {}
    ns.Skins.HookScript = function(sk, obj, script, fn)
        handed[fn] = true
        return realHookScript(sk, obj, script, fn)
    end
    for _ = 1, 20 do
        tracker:Update()
        qm:Update()
    end
    ns.Skins.HookScript = realHookScript
    local n = 0
    for _ in pairs(handed) do n = n + 1 end
    T.eq(n, 1, "40 header updates hand the animations one function, not a new one each")
    qm.Header.Background:SetAlpha(1)
    qm.Header.AddAnim.scripts.OnFinished(qm.Header.AddAnim)
    T.eq(qm.Header.Background.alpha, 0, "and it still fades the art out after the animation")
    tracker.Header.Background:SetAlpha(1)
    tracker.Header.HeaderOpenAnim.scripts.OnFinished(tracker.Header.HeaderOpenAnim)
    T.eq(tracker.Header.Background.alpha, 0, "and the tracker's own header art too")
    local trackerSkin
    for _, sk in ipairs(ns.Skins.list) do if sk.id == "tracker" then trackerSkin = sk end end
    T.enterCombat()
    ns.Skins.Refresh(trackerSkin)
    collectgarbage("collect")
    collectgarbage("stop")
    local kb = collectgarbage("count")
    for _ = 1, 100 do ns.Skins.Refresh(trackerSkin) end
    kb = collectgarbage("count") - kb
    collectgarbage("restart")
    T.check(kb < 1, ("100 refreshes asked for in combat make next to no garbage (%.2f KB)"):format(kb))
    T.leaveCombat()
end

---------------------------------------------------------------------------
-- The settings page
---------------------------------------------------------------------------
T.eq(page.title, "Skins", "the page is called Skins")
local tabs = {}
for _, e in ipairs(page.options) do
    if e.type == "tab" then tabs[#tabs + 1] = e.text end
    if e.tip then T.check(e.tip:find("%.$"), "tip is a sentence: " .. e.tip) end
    if e.type == "text" then T.check(e.text:find("^%u") and e.text:find("%.$"), "text is a sentence: " .. e.text) end
end
T.eq(tabs[1], "Quest tracker", "the quest tracker's tab first")
T.eq(#tabs, #ns.Skins.list, "a tab per skin")
-- The tracker's tab: one choice (Fathom's look, the game's or hidden), no
-- on/off switch.
local trackerChoice, trackerToggle
for _, e in ipairs(page.options) do
    if e.type == "dropdown" and e.label == "Quest tracker" then trackerChoice = e end
    if e.type == "toggle" and e.key == "tracker.enabled" then trackerToggle = e end
end
T.check(trackerChoice ~= nil, "the quest tracker has a choice")
T.eq(trackerToggle, nil, "and no separate switch")
local values = {}
for _, c in ipairs(trackerChoice.choices) do values[#values + 1] = c.value end
T.eq(table.concat(values, ","), "fathom,game,none", "Fathom's look, the game's or hidden")

local function opensAll(label)
    SlashCmdList.FATHOM("")
    local Options = W.addons.Fathom_Options.ns.Options
    Options.Show("Skins")
    local shown = Options.pages.Skins
    T.check(shown and shown.controls.tabs ~= nil, label .. ": page shown with tabs")
    -- Each section opens from the side list (tests/fathom/page_budget.lua
    -- checks that each fits).
    for n, words in ipairs(shown.controls.tabs.labels) do
        Options.subButtons[n]:Click()
        T.eq(shown.controls.tabs.selected, n, ("%s: %s opens"):format(label, words))
    end
end
opensAll("100% text")

-- Logout keeps settings small.
T.fire("PLAYER_LOGOUT")
T.saveVariables("FathomDB")
T.eq(W.sv.FathomDB.profiles.Default.Skins, nil, "defaults aren't saved")

---------------------------------------------------------------------------
-- 130% text in windows: the sections still open.
---------------------------------------------------------------------------
world({ sv = { FathomDB = { windowText = 1.3 } } })
T.eq(F.Kit.textScale(), 1.3, "text in windows at 130%")
opensAll("130% text")

---------------------------------------------------------------------------
-- A load-on-demand tracker: the skin waits for its ADDON_LOADED.
---------------------------------------------------------------------------
world({ late = true })
T.check(not skin.active, "no tracker yet: the skin waits")
T.strictFrames = false
tracker = T.installObjectiveTracker()
T.strictFrames = true
T.fire("ADDON_LOADED", "Blizzard_ObjectiveTracker")
T.check(skin.active, "applied when the tracker's addon loads")
dirty()
T.eq(font(T.tracker.modules[1].Header.Text), Themes.Font("head"), "and restyles it")
T.fire("ADDON_LOADED", "Blizzard_ObjectiveTracker")
dirty()
T.eq(fieldsWritten(), "", "loading twice hooks once")
T.eq(hookCount[T.tracker.modules[1]].Update, 1, "a module hooked once")
-- Arriving in combat: applied after.
world({ late = true })
T.enterCombat()
T.strictFrames = false
tracker = T.installObjectiveTracker()
T.strictFrames = true
T.fire("ADDON_LOADED", "Blizzard_ObjectiveTracker")
T.check(not skin.active, "a tracker that loads in combat waits")
T.leaveCombat()
T.check(skin.active, "and is styled after combat")

-- Clients that parent bars to their block: themed through the block.
world({ barsInBlock = true })
dirty()
local inBlock = holders(T.tracker.modules[2])[1]
T.eq(inBlock:GetParent(), block(T.tracker.modules[2], 1), "a bar parented to its block")
T.eq(inBlock.Bar.statusBarTexture, WHITE, "themed through the block's lines")

-- A tracker without a modules list: the modules by their names.
world({ noList = true })
dirty()
T.eq(font(T.tracker.modules[2].Header.Text), Themes.Font("head"), "modules found by name")
T.eq(T.tracker.modules[2].Header.Background.alpha, 0, "and their headers themed")

---------------------------------------------------------------------------
-- Hidden (R4.2): the tracker goes under a hidden frame of Fathom's that
-- covers UIParent, out of combat. The game's managed-frame scripts run
-- from that move as Fathom's code (the client runs OnShow and OnHide in
-- the security of whoever changed the visibility), so the hide is done
-- once and never undone: another choice brings it back after a /reload.
-- The game's own Edit Mode moves are hidden again after them.
---------------------------------------------------------------------------
local function trackerEntry()
    for _, e in ipairs(F.settingsPages.Skins.options) do
        if e.type == "dropdown" and e.label == "Quest tracker" then return e end
    end
end
local function choose(v) trackerEntry().set(v) end
local HIDDEN_SV = { FathomDB = { profiles = { Default = { Skins = { tracker = { enabled = false, hideGame = true } } } } } }
local RELOAD = "The game's quest tracker comes back after a /reload."
local function printedReload(from)
    for i = from + 1, #W.printed do
        if tostring(W.printed[i]):find(RELOAD, 1, true) then return true end
    end
    return false
end

world({ liveItem = true })
dirty()
local container = T.tracker.container
T.eq(container.name, "RightManagedFrameContainer", "the live container's global name")
T.eq(tracker:GetParent(), container, "the game's tracker starts in its managed container")
T.eq(container.showingFrames[tracker], tracker, "laid out by it")
T.check(tracker:IsVisible(), "and shows")
T.eq(tracker:GetHeight(), 690, "sized from the container by UpdateHeight")
T.check(not select(1, tracker:IsProtected()), "the live quest item button is a plain Button: the tracker isn't protected")
T.eq(#T.tracker.tainted, 0, "nothing of the game's has run as addon code yet")
local printedWere = #W.printed
-- Hidden picked and taken back in combat: Fathom never moved the tracker
-- (the hide waited for the end of combat), so there is no reload note.
T.enterCombat()
choose("none")
choose("game")
T.eq(#W.printed, printedWere, "hidden asked back before Fathom moved it: no reload note")
T.leaveCombat()
T.eq(tracker:GetParent(), container, "never moved")
choose("fathom")
T.eq(#W.printed, printedWere, "and none after combat either")
T.eq(trackerEntry().get(), "fathom", "Fathom's look by default")
choose("none")
T.eq(trackerEntry().get(), "none", "hidden picked")
T.check(not tracker:IsVisible(), "hidden: the tracker is off the screen")
T.check(tracker:IsShown(), "never Hide: the game's own shown state is left alone")
local holder = tracker:GetParent()
T.check(holder ~= container and holder ~= UIParent, "under a frame of Fathom's")
T.check(not holder:IsShown(), "which is hidden")
T.eq(holder:GetHeight(), UIParent:GetHeight(), "and covers UIParent")
T.eq(tracker.alpha, 1, "never faded (a faded tracker would still take clicks)")
T.check(ns.TrackerHidden(), "Fathom keeps it hidden")
T.check(not skin.active, "hidden doesn't need Fathom's look")
T.eq(font(T.tracker.modules[1].Header.Text), GAME_FONT, "the game's look while hidden")
T.eq(#W.printed, printedWere, "no reload note for hiding")
-- The taint path, as on the client: Fathom's SetParent takes a shown
-- tracker off the screen, so its OnHide (ManagedFrameMixin) runs as
-- Fathom's code: the container's RemoveManagedFrame and the tracker's
-- UpdateHeight.
T.eq(table.concat(T.tracker.tainted, ","), "RemoveManagedFrame,UpdateHeight,MarkDirty",
    "hiding a shown, managed tracker runs the game's managed-frame code as Fathom's (no taint-free hide exists)")
T.eq(container.showingFrames[tracker], nil, "the OnHide took it out of the container")
-- H2: UpdateHeight sized it from the hidden frame's height, so it still
-- has room for its modules and keeps its own shown state.
T.check(tracker:GetHeight() > tracker.topModulePadding, "still tall enough for its modules (not 20 px)")
dirty()
tracker:Update()
T.check(tracker:IsShown(), "the game's update keeps it shown under the hidden frame")

-- Quest updates and the game's own show and hide: still hidden, and no
-- more of the game's code runs as Fathom's.
local taintedAfterHide = #T.tracker.tainted
table.insert(W.quests.quest, { id = 7, title = "Report to Goldshire", objectives = { "Talk to Marshal Dughan" } })
dirty()
ObjectiveTrackerManager:UpdateAll()
T.check(not tracker:IsVisible(), "quest updates don't bring it back")
local savedQuests = W.quests
W.quests = { quest = {}, bonus = {} }
tracker:Update()
T.check(not tracker:IsShown(), "the game hides an empty tracker itself")
W.quests = savedQuests
tracker:Update()
T.check(tracker:IsShown() and not tracker:IsVisible(), "and shows it again, still under the hidden frame")
T.tracker.manage()
T.check(not tracker:IsVisible(), "the container's updates no longer touch it (it left showingFrames)")
T.eq(#T.tracker.tainted, taintedAfterHide, "none of that runs the game's code as Fathom's")
T.eq(hookCount[tracker].SetParent, 1, "one secure hook on the tracker's SetParent")

-- Edit Mode moves it (BreakFromFrameManager: SetParent(UIParent)): hidden
-- again at once; out of the manager, its OnHide does nothing of the
-- container's.
T.tracker.applyLayout(false)
T.check(not tracker:IsVisible(), "a layout that moves it doesn't bring it back")
T.eq(#T.tracker.tainted, taintedAfterHide, "hidden again with no managed-frame code run (out of the manager)")
-- A layout in the default position puts it back in the container: hidden
-- again, which is the same tainted hide as the first.
T.tracker.applyLayout(true)
T.check(not tracker:IsVisible(), "a layout in the default position doesn't bring it back")
T.eq(container.showingFrames[tracker], nil, "and it is out of the container again")
T.check(#T.tracker.tainted > taintedAfterHide, "that re-hide runs RemoveManagedFrame as Fathom's again (documented)")
T.check(tracker:GetHeight() > tracker.topModulePadding, "still with room for its modules")

-- Another choice: never moved back by Fathom (that would run
-- AddManagedFrame as Fathom's and leave a tainted entry in showingFrames);
-- the page says it comes back after a /reload.
local taintedBefore = #T.tracker.tainted
printedWere = #W.printed
choose("game")
T.eq(trackerEntry().get(), "game", "the game's picked")
T.check(printedReload(printedWere), "the reload note: " .. RELOAD)
T.check(not tracker:IsVisible(), "still hidden until the /reload")
T.eq(tracker:GetParent(), holder, "not moved back by Fathom")
T.eq(#T.tracker.tainted, taintedBefore, "so no managed-frame code runs as Fathom's")
T.check(not ns.TrackerHidden(), "no longer kept hidden")
T.check(not skin.active, "the game's look")
-- The game's own Edit Mode layout now brings it back, securely.
T.tracker.applyLayout(true)
T.eq(tracker:GetParent(), container, "an Edit Mode layout gives it back to the game")
T.check(tracker:IsVisible(), "shown")
T.eq(#T.tracker.tainted, taintedBefore, "with no code of the game's run as Fathom's")
-- Fathom's look and hidden again: the note again only after Fathom hid it.
printedWere = #W.printed
choose("fathom")
T.check(not printedReload(printedWere), "no note when the tracker is showing")
T.check(skin.active, "Fathom's look")
choose("none")
T.check(not tracker:IsVisible(), "hidden again")
printedWere = #W.printed
choose("fathom")
T.check(printedReload(printedWere), "the note from hidden to Fathom's look too")

-- In combat (the live tracker isn't protected, but the game's managed
-- frame code it would run is): a choice waits for the end of combat.
world({ liveItem = true })
-- Fathom's look picked from the page stores hideGame too (Which.Set): it
-- is not hidden.
choose("fathom")
T.eq(tostring(host:GetDB().tracker.hideGame), "true", "Fathom's look stores hideGame")
T.check(tracker:IsVisible() and not ns.TrackerHidden(), "and the tracker shows")
T.enterCombat()
choose("none")
T.check(tracker:IsVisible(), "hidden picked in combat: waits")
T.eq(#T.tracker.tainted, 0, "nothing run in combat")
T.leaveCombat()
T.check(not tracker:IsVisible(), "and hides after combat")
-- Any move of the game's in combat (its SetParent): hidden again only
-- after combat, so none of the game's managed-frame code runs as Fathom's
-- in combat.
T.enterCombat()
T.secure(function() tracker:SetParent(T.tracker.container) end)
T.check(tracker:IsVisible(), "a move of the game's in combat stands until combat ends")
T.leaveCombat()
T.check(not tracker:IsVisible(), "then it is hidden again")
T.eq(#W.secureCalls, 0, "no protected calls")
-- Many changes: one hook, nothing written.
for _ = 1, 3 do
    choose("game")
    choose("none")
    choose("fathom")
    choose("none")
end
T.eq(hookCount[tracker].SetParent, 1, "still one hook on SetParent")
T.eq(fieldsWritten(), "", "no fields written on the game's frames")
for _, f in ipairs(T.frames) do
    T.check(f.scripts.OnUpdate == nil, "no OnUpdate polling (" .. tostring(f.name) .. ")")
end

-- A tracker that isn't shown when it is hidden (nothing tracked): moved
-- with no script run, so nothing runs as Fathom's.
world({ liveItem = true, before = function() W.quests = { quest = {}, bonus = {} }; tracker:Update() end })
T.check(not tracker:IsShown(), "an empty tracker is hidden by the game")
choose("none")
T.eq(#T.tracker.tainted, 0, "hiding a tracker that isn't shown runs nothing of the game's")
quests()
tracker:Update()
T.check(tracker:IsShown() and not tracker:IsVisible(), "it shows under the hidden frame, unseen")
T.eq(#T.tracker.tainted, 0, "and its OnShow doesn't run (it isn't visible)")

-- Hidden at login: never shown, with the game's look.
world({ liveItem = true, sv = HIDDEN_SV })
T.check(not tracker:IsVisible(), "hidden from login")
T.check(not skin.active, "with the game's look")
-- A load-on-demand tracker: hidden as it loads.
world({ late = true, liveItem = true, sv = HIDDEN_SV })
T.strictFrames = false
tracker = T.installObjectiveTracker({ liveItem = true })
T.strictFrames = true
T.check(tracker:IsVisible(), "a tracker that loads later shows until its addon has loaded")
T.fire("ADDON_LOADED", "Blizzard_ObjectiveTracker")
T.check(not tracker:IsVisible(), "and is hidden as it loads")

---------------------------------------------------------------------------
-- Classic-style: QuestWatchFrame and its lines.
---------------------------------------------------------------------------
world({ classic = true })
T.check(skin.active, "the skin finds QuestWatchFrame")
QuestWatch_Update()
T.eq(font(_G.QuestWatchLine1), Themes.Font("body"), "watch lines in the theme's face")
T.eq(size(_G.QuestWatchLine1), 10, "at the game's size (GameFontNormalSmall, 10 on live)")
T.eq(_G.QuestWatchLine1.text, "A Threat Within", "showing what the game wrote")
T.eq(hooked[_G] and hooked[_G].QuestWatch_Update, true, "through a secure hook on QuestWatch_Update")
Themes.Set("neutral")
Themes.Set("raidsage")
T.eq(hookCount[_G].QuestWatch_Update, 1, "hooked once, through every apply")
db = host:GetDB()
db.tracker.enabled = false
F.settingsPages.Skins.onChange(host, "tracker.enabled", false)
T.eq(font(_G.QuestWatchLine1), GAME_FONT, "the game's look back")
T.eq(_G.QuestWatchLine1:GetFontObject(), _G.GameFontNormalSmall, "following its font object again")
T.eq(fieldsWritten(), "", "no fields written on the game's frames")
-- Hidden: QuestWatchFrame under the hidden frame (never Hide); back after
-- a /reload, as on modern clients.
choose("none")
T.check(not _G.QuestWatchFrame:IsVisible() and _G.QuestWatchFrame:IsShown(), "QuestWatchFrame hidden, not with Hide")
choose("game")
T.check(not _G.QuestWatchFrame:IsVisible(), "the game's picked: back after a /reload")

---------------------------------------------------------------------------
-- Questie loaded next to the game's tracker (modern). Questie draws its
-- own tracker, hides the game's and keeps it hidden with its own hooks,
-- and puts a frame of its own inside the game's tracker. The skin must
-- not break, must keep the game's tracker hidden, and must leave every
-- Questie frame as Questie made it.
---------------------------------------------------------------------------
local Q
local function questie()
    T.implicitProtection = true
    Q = {}
    local new = T.newObject
    Q.base = new("Frame", "Questie_BaseFrame", UIParent)
    Q.header = new("FontString", "Questie_TrackerHeader", Q.base)
    Q.header.font = { "Interface\\AddOns\\Questie\\Fonts\\questie.ttf", 13, "" }
    Q.lines = {}
    for i = 1, 3 do
        local l = new("Frame", "Questie_TrackerLine" .. i, Q.base)
        l.Text = new("FontString", nil, l)
        l.Text.font = { "Interface\\AddOns\\Questie\\Fonts\\questie.ttf", 12, "" }
        Q.lines[i] = l
    end
    -- A frame of Questie's inside the game's tracker, shaped like a block
    -- with a bar.
    Q.proxy = new("Frame", "Questie_TrackerProxy", T.tracker.modules[1].ContentsFrame)
    Q.proxy.HeaderText = new("FontString", nil, Q.proxy)
    Q.proxy.HeaderText.font = { GAME_FONT, 12, "" }
    Q.proxy.Bar = new("StatusBar", nil, Q.proxy)
    Q.proxy.Bar:SetStatusBarTexture("Interface\\AddOns\\Questie\\bar")
    Q.snapshot = {}
    for _, f in ipairs({ Q.base, Q.header, Q.proxy, Q.proxy.HeaderText, Q.proxy.Bar, Q.lines[1], Q.lines[1].Text }) do
        local keys, n = {}, 0
        for k in pairs(f) do keys[k] = true end
        for _ in pairs(f.children) do n = n + 1 end
        Q.snapshot[f] = { keys = keys, children = n, font = f.font and f.font[1], alpha = f.alpha }
    end
    -- Questie hides the game's tracker and keeps it hidden.
    T.tracker.tracker:Hide()
    hooksecurefunc(T.tracker.tracker, "Show", function(self) self:Hide() end)
    W.loaded.Questie = true -- loaded before Fathom, as its name sorts first
end
local function questieUntouched(label)
    for f, snap in pairs(Q.snapshot) do
        local name = tostring(f.name or f.kind)
        local n = 0
        for _ in pairs(f.children) do n = n + 1 end
        T.eq(n, snap.children, label .. ": nothing added to Questie's " .. name)
        if snap.font then T.eq(f.font[1], snap.font, label .. ": Questie's font kept on " .. name) end
        T.eq(f.alpha, snap.alpha, label .. ": Questie's alpha kept on " .. name)
        local written = T.fieldsWritten({ f }, { [f] = snap.keys })
        if written ~= "" then T.check(false, label .. ": field written on Questie's frames: " .. written) end
    end
    T.eq(Q.proxy.Bar.statusBarTexture, "Interface\\AddOns\\Questie\\bar", label .. ": Questie's bar keeps its texture")
end

world({ before = questie, liveItem = true })
T.check(skin.active, "the skin runs with Questie loaded")
local ok, err = pcall(function() tracker:Update() end)
T.check(ok, "the tracker's update doesn't break with Questie's hooks on it: " .. tostring(err))
T.check(not tracker:IsShown(), "the game's tracker stays hidden, as Questie wants")
tracker:Show()
T.check(not tracker:IsShown(), "Questie's own hook keeps hiding it")
T.eq(font(T.tracker.modules[1].Header.Text), Themes.Font("head"), "the hidden game tracker is still themed, ready if Questie gives it back")
questieUntouched("skin on")
T.eq(backdropOf(Q.proxy.Bar), nil, "no backdrop behind Questie's bar")
-- Off and on again, a theme change: still nothing of Questie's touched,
-- and the game's tracker still hidden.
db = host:GetDB()
db.tracker.enabled = false
F.settingsPages.Skins.onChange(host, "tracker.enabled", false)
questieUntouched("skin off")
T.check(not tracker:IsShown(), "switching the skin off doesn't show the game's tracker")
db.tracker.enabled = true
F.settingsPages.Skins.onChange(host, "tracker.enabled", true)
Themes.Set("neutral")
questieUntouched("theme change")
T.check(not tracker:IsShown(), "nor does a theme change")
T.eq(tracker.alpha, 1, "the tracker's own alpha is never changed")
-- In combat with Questie's tracker: no protected calls.
T.enterCombat()
tracker:Update()
T.leaveCombat()
T.eq(#W.secureCalls, 0, "no protected calls in combat with Questie loaded")
T.eq(fieldsWritten(), "", "no fields written on the game's frames with Questie loaded")
-- Hidden with Questie, which hides the game's tracker itself: hidden and
-- back leave it hidden, and nothing of Questie's is touched.
local questieTaint = #T.tracker.tainted -- Questie's own Hide, as addon code
choose("none")
T.check(not tracker:IsVisible(), "hidden with Questie")
T.eq(#T.tracker.tainted, questieTaint, "Questie had hidden it, so Fathom's move runs none of the game's scripts")
choose("game")
T.check(not tracker:IsShown(), "the game's again: still hidden by Questie")
questieUntouched("hidden and back")

-- Classic-style with Questie: Questie replaces QuestWatch_Update with its
-- own after the skin hooked it (so the skin is no longer called) and
-- hides QuestWatchFrame.
world({ classic = true })
local questieCalls = 0
_G.QuestWatch_Update = function() questieCalls = questieCalls + 1 end
_G.QuestWatchFrame:Hide()
ok, err = pcall(QuestWatch_Update)
T.check(ok and questieCalls == 1, "Questie's replacement runs and nothing breaks: " .. tostring(err))
Themes.Set("neutral")
T.check(not _G.QuestWatchFrame:IsShown(), "QuestWatchFrame stays hidden")
T.eq(font(_G.QuestWatchLine1), Themes.Font("body"), "a theme change still themes the lines")

---------------------------------------------------------------------------
-- With "Use these fonts for the game's text too" (Fathom/GameFonts.lua):
-- both set the tracker's font objects; neither takes Fathom's font for the
-- game's, whichever goes first, and each switch gives the game's back.
---------------------------------------------------------------------------
world()
local hf, lf = T.tracker.headerFont, T.tracker.lineFont
T.eq(font(hf), Themes.Font("head"), "skin on: the header font object in the heading face")
F.GameFonts.Set(true) -- skin first, then the game's text
T.eq(font(hf), Themes.Font("head"), "both on: still the heading face")
F.GameFonts.Set(false)
T.eq(font(hf), Themes.Font("head"), "game's text off, skin on: the skin's face again (it re-runs)")
local sdb = host:GetDB()
sdb.tracker.enabled = false
F.settingsPages.Skins.onChange(host, "tracker.enabled", false)
T.eq(font(hf), GAME_FONT, "both off: the game's font")
T.eq(font(lf), GAME_FONT, "line font too")
-- Skin on, then the game's text; the skin off while it is on keeps
-- Fathom's face; then off gives the game's (never Fathom's, which the skin
-- had set when the game's text first took it).
sdb.tracker.enabled = true
F.settingsPages.Skins.onChange(host, "tracker.enabled", true)
F.GameFonts.Set(true)
sdb.tracker.enabled = false
F.settingsPages.Skins.onChange(host, "tracker.enabled", false)
T.eq(font(hf), Themes.Font("head"), "skin off while the game's text is on: Fathom's face kept")
F.GameFonts.Set(false)
T.eq(font(hf), GAME_FONT, "then off: the game's font")
F.GameFonts.Set(true) -- the game's text first, then the skin
sdb.tracker.enabled = true
F.settingsPages.Skins.onChange(host, "tracker.enabled", true)
T.eq(font(hf), Themes.Font("head"), "both on the other way round")
sdb.tracker.enabled = false
F.settingsPages.Skins.onChange(host, "tracker.enabled", false)
T.eq(font(hf), Themes.Font("head"), "skin off, game's text on: Fathom's face kept")
F.GameFonts.Set(false)
T.eq(font(hf), GAME_FONT, "then off: the game's font, never Fathom's")
T.eq(font(lf), GAME_FONT, "line font too")

---------------------------------------------------------------------------
-- A client with no tracker at all: loads, waits, never errors.
---------------------------------------------------------------------------
world({ late = true })
T.check(not skin.active, "no tracker: nothing applied")
ok, err = pcall(Themes.Set, "neutral")
T.check(ok, "a theme change without a tracker doesn't error: " .. tostring(err))

T.done("skins")
