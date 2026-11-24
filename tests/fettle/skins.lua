-- Skins (roadmap 4.5): the skin framework and the quest tracker skin.
-- Themed headers, fonts and progress bars on the game's tracker; nothing
-- moved, scaled or written on the game's frames; protected quest item
-- buttons left alone, in combat too; the game's look back without a
-- reload; theme and profile changes; a load-on-demand tracker; the
-- classic-style QuestWatchFrame; Questie's tracker loaded next to it; and
-- the settings page at 100% and 130% text.
local T = dofile("tests/lib/wow.lua")
local W, F, ns, skin, style, tracker, host, Themes

local GAME_FONT = "Fonts\\FRIZQT__.TTF"
local WHITE = "Interface\\Buttons\\WHITE8x8"
local GAME_BAR = "Interface\\TargetingFrame\\UI-StatusBar"

local function settingsStub()
    _G.Settings = {
        RegisterCanvasLayoutCategory = function(frame, name) return { frame = frame, name = name } end,
        RegisterAddOnCategory = function() end,
    }
end

-- Secure hooks may add to the game's tables; nothing else may.
local hooked, hookCount
local function trackHooks()
    hooked, hookCount = {}, {}
    local realHook = _G.hooksecurefunc
    _G.hooksecurefunc = function(tbl, name, fn)
        if type(tbl) == "string" then tbl, name, fn = _G, tbl, name end
        hooked[tbl] = hooked[tbl] or {}
        hooked[tbl][name] = true
        hookCount[tbl] = hookCount[tbl] or {}
        hookCount[tbl][name] = (hookCount[tbl][name] or 0) + 1
        return realHook(tbl, name, fn)
    end
end

-- The mock's own state on a widget (what the client keeps in C), not
-- Lua fields.
local MOCK = {}
for k in ([[shown parent points width height scale clicks scripts hooks events id attributes secretAspects
    text font textColor color desaturated texture atlas texCoord alpha min max value vscroll level strata checked
    enabled mouse statusBarTexture barTexture barColor layer children kind name protected template]]):gmatch("%S+") do
    MOCK[k] = true
end
local function fieldsWritten()
    local bad = {}
    for _, f in ipairs(T.tracker.frames) do
        local keys = T.tracker.keys[f]
        if keys then
            for k in pairs(f) do
                if not keys[k] and not MOCK[k] and not (hooked[f] and hooked[f][k]) then
                    bad[#bad + 1] = tostring(f.name or f.kind) .. "." .. tostring(k)
                end
            end
        end
    end
    return table.concat(bad, ", ")
end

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

-- A fresh world with the tracker installed before Fettle loads (opts as
-- for T.installObjectiveTracker; opts.late installs it after).
local function world(opts)
    opts = opts or {}
    T.reset()
    settingsStub()
    T.installTooltip()
    trackHooks()
    W = T.world
    -- Like the client: the quest item button anchored to its block makes
    -- the block, the module's contents, the module and the tracker
    -- implicitly protected.
    T.implicitProtection = true
    quests()
    if opts.sv then W.sv = opts.sv end
    if not opts.late then tracker = T.installObjectiveTracker(opts) end
    if opts.before then opts.before() end
    T.addon("Fettle_Options")
    T.addon("Fettle_Skins")
    F = T.loadAddon("Fettle", { modulesOn = true })
    Themes = F.Themes
    T.login()
    T.strictFrames = true
    ns = W.addons.Fettle_Skins.ns
    host = ns.host
    skin = ns.Skins.byId.tracker
    style = skin.style
end

local function font(fs) return fs.font[1] end
local function size(fs) return fs.font[2] end
local function rgb(c) return table.concat({ c[1], c[2], c[3] }, ",") end
local function theme(token)
    local r, g, b = host:Color(token)
    return table.concat({ r, g, b }, ",")
end
local function backdropOf(target) return style.backdrops[target] end
-- Every bar holder of a module: in its blocks (10.x and later) and in its
-- contents (older clients).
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

world()
T.eq(F.Modules.state.Skins.status, "loaded", "module loaded")
T.check(F.Modules.byKey.Skins.optIn ~= nil, "opt-in: restyling the game's frames is the player's choice")
local toc = T.readToc("Fettle_Skins/Fettle_Skins.toc")
T.eq(toc.LoadOnDemand, "1", "load on demand")
T.eq(toc.Dependencies, "Fettle", "needs the core")
T.check(skin ~= nil and skin.active, "the quest tracker skin is on by default and active")
T.eq(type(skin.IsLoaded), "function", "a skin says whether its target is loaded")
T.eq(skin.addon, "Blizzard_ObjectiveTracker", "and names the addon it waits for")

---------------------------------------------------------------------------
-- The modern tracker, themed
---------------------------------------------------------------------------
local head, body, bold = Themes.Font("head"), Themes.Font("body"), Themes.Font("bodyBold")
T.check(head ~= GAME_FONT and body ~= GAME_FONT, "the theme has its own fonts (RaidSage)")
local pointsBefore = #tracker.points
tracker:Update()
local qm, bm = T.tracker.modules[1], T.tracker.modules[2]
-- With a quest item in it, the whole tracker is implicitly protected; it
-- is themed all the same (only explicitly protected frames are skipped).
for _, f in ipairs({ tracker, qm, qm.ContentsFrame }) do
    local any, explicit = f:IsProtected()
    T.check(any and not explicit, "implicitly protected by the quest item button: " .. tostring(f.name or f.kind))
end

-- Headers: the game's art faded, Fettle's backdrop behind, theme text.
for _, h in ipairs({ tracker.Header, qm.Header, bm.Header }) do
    T.eq(h.Background.alpha, 0, "the game's header art fades out")
    local bd = backdropOf(h)
    T.check(bd and bd:IsShown(), "a themed backdrop behind the header")
    T.eq(bd:GetParent(), h:GetParent(), "a child of the header's parent, not of the game's header")
    T.eq(bd:GetFrameLevel(), h:GetParent():GetFrameLevel(), "under the header")
    T.eq(bd.points[1][2], h, "anchored to the header")
    T.eq(rgb(bd.fill.color), theme("surface"), "in the theme's surface colour")
    T.eq(font(h.Text), head, "header text in the theme's heading face")
    T.eq(size(h.Text), 14, "at the game's size")
    T.eq(rgb(h.Text.textColor), theme("accent"), "in the accent colour")
end
-- Blocks and lines.
local function block(m, i)
    local found = {}
    for _, c in ipairs({ m.ContentsFrame:GetChildren() }) do
        if rawget(c, "HeaderText") then found[#found + 1] = c end
    end
    return found[i]
end
local b1 = block(qm, 1)
T.eq(font(b1.HeaderText), bold, "quest titles in the theme's bold face")
T.eq(size(b1.HeaderText), 12, "at the game's size")
T.eq(rgb(b1.HeaderText.textColor), "1,0.82,0", "keeping the game's colour (it means something)")
local lineCount = 0
for _, c in ipairs({ b1:GetChildren() }) do
    if rawget(c, "Text") and not c.protected then
        lineCount = lineCount + 1
        T.eq(font(c.Text), body, "objective text in the theme's face")
        T.eq(font(c.Dash), body, "and its dash")
    end
end
T.eq(lineCount, 1, "the block's line found")
-- The protected quest item button is left alone.
local item
for _, c in ipairs({ b1:GetChildren() }) do if c.protected then item = c end end
T.check(item ~= nil, "the quest has an item button")
T.eq(font(item.Text), GAME_FONT, "nothing on the protected item button is restyled")
T.eq(backdropOf(item), nil, "and no backdrop goes behind it")
-- Progress and timer bars.
local holder, timer
for _, c in ipairs(holders(bm)) do
    if rawget(c, "Label") then timer = c else holder = c end
end
T.check(holder and holder:GetParent() == block(bm, 1), "progress bars sit in their block (10.x and later)")
local bar = holder.Bar
T.eq(bar.BorderLeft.alpha .. bar.BorderRight.alpha .. bar.BorderMid.alpha, "000", "the bar's borders fade out")
T.eq(T.tracker.backings[bar].alpha, 0, "and its dark backing")
T.eq(bar:GetStatusBarTexture().alpha, 1, "but not its fill")
T.eq(bar.statusBarTexture, WHITE, "a flat fill")
T.eq(rgb(bar.barColor), theme("accent"), "in the accent colour")
local bbd = backdropOf(bar)
T.check(bbd and bbd:IsShown() and bbd:GetParent() == holder, "a themed backdrop behind the bar, on the bar's holder")
T.eq(bbd:GetFrameLevel(), holder:GetFrameLevel(), "under the bar")
T.eq(rgb(bbd.fill.color), theme("bg"), "in the theme's background colour")
T.eq(font(bar.Label), body, "the bar's label in the theme's face")
T.eq(font(timer.Label), body, "a timer bar's label too")
T.eq(timer.Bar.statusBarTexture, WHITE, "and its bar")
T.eq(timer.Bar:GetStatusBarTexture().atlas, nil, "its atlas fill replaced")

-- Nothing moved, sized or scaled; the tracker stays where Edit Mode put it.
T.eq(#tracker.points, pointsBefore, "the tracker isn't moved")
T.eq(tracker.scale, nil, "or scaled")
T.eq(tracker:GetParent(), UIParent, "or reparented")
T.eq(tracker.NineSlice.alpha, 1, "the game's Edit Mode background is left to Edit Mode")

-- The header's add animation fades the game's art back in: out again.
qm.Header.Background:SetAlpha(1)
qm.Header.AddAnim.scripts.OnFinished(qm.Header.AddAnim)
T.eq(qm.Header.Background.alpha, 0, "faded out again after the add animation")
tracker.Header.Background:SetAlpha(0.6)
tracker.Header.HeaderOpenAnim.scripts.OnFinished(tracker.Header.HeaderOpenAnim)
T.eq(tracker.Header.Background.alpha, 0, "and after the header's open animation")

-- The backdrop follows its header's own Show and Hide.
qm.Header:Hide()
T.check(not backdropOf(qm.Header):IsShown(), "a hidden header hides its backdrop")
qm.Header:Show()
T.check(backdropOf(qm.Header):IsShown(), "and shows it again")

---------------------------------------------------------------------------
-- In combat: the game updates the tracker, the hook restyles new lines
-- and never touches the protected item buttons
---------------------------------------------------------------------------
T.enterCombat()
table.insert(W.quests.quest, { id = 3, title = "Bounty on Murlocs", objectives = { "Torn Murloc Fin: 0/8" }, item = true })
table.insert(W.quests.bonus, { id = 10, title = "Rescue the Miners", objectives = { "Miners freed" }, progress = 10 })
tracker:Update()
local b3 = block(qm, 3)
T.eq(font(b3.HeaderText), bold, "a quest added in combat is themed by the hook")
local bars = 0
for _, c in ipairs(holders(bm)) do
    if c.Bar.statusBarTexture == WHITE then bars = bars + 1 end
end
T.eq(bars, 3, "and its progress bar")
T.eq(#W.secureCalls, 0, "no protected calls from addon code in combat")
for _, c in ipairs({ b3:GetChildren() }) do
    if c.protected then T.eq(font(c.Text), GAME_FONT, "the new item button is left alone") end
end
-- A backdrop that would go inside an implicitly protected frame in combat
-- waits for the end of combat.
local waited = 0
local probe = ns.NewStyle("probe", nil, function() waited = waited + 1 end)
T.eq(probe:Backdrop(qm.Header, qm, 0, "surface", "line2"), nil, "not made inside the protected module in combat")
T.eq(waited, 1, "asked for again after combat")
T.eq(#W.secureCalls, 0, "nothing made inside a protected frame in combat")
T.leaveCombat()
T.check(probe:Backdrop(qm.Header, qm, 0, "surface", "line2") ~= nil, "made out of combat")
probe:RestoreAll()

-- Each region's font is changed once, then left: an update with nothing
-- new restyles nothing.
local changed = 0
local realSetFont = b1.HeaderText.SetFont
b1.HeaderText.SetFont = function(self, ...) changed = changed + 1 return realSetFont(self, ...) end
T.tracker.keys[b1.HeaderText].SetFont = true -- the test's own spy
tracker:Update()
T.eq(changed, 0, "a themed font isn't set again on every update")
b1.HeaderText.SetFont = nil
T.tracker.keys[b1.HeaderText].SetFont = nil
-- The game gives a line its own font again (a font object reset): the
-- next update themes it again.
b1.HeaderText.font = { GAME_FONT, 12, "" }
tracker:Update()
T.eq(font(b1.HeaderText), bold, "a font the game put back is themed again")
-- A font the client refuses: the game's stays, and isn't tried on every update.
W.refusedFonts[bold] = true
local b2 = block(qm, 2)
b2.HeaderText.font = { GAME_FONT, 12, "" }
tracker:Update()
T.eq(font(b2.HeaderText), GAME_FONT, "a refused font leaves the game's")
W.refusedFonts[bold] = nil

---------------------------------------------------------------------------
-- Theme change
---------------------------------------------------------------------------
Themes.Set("neutral")
T.eq(font(b1.HeaderText), Themes.Font("bodyBold"), "a theme change restyles the fonts")
T.eq(rgb(qm.Header.Text.textColor), theme("accent"), "and the colours")
T.eq(rgb(backdropOf(qm.Header).fill.color), theme("surface"), "and the backdrops")
T.eq(rgb(bar.barColor), theme("accent"), "and the bars")
Themes.Set("raidsage")
T.eq(font(b1.HeaderText), bold, "and back")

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
for _, h in ipairs({ tracker.Header, qm.Header, bm.Header }) do
    T.eq(h.Background.alpha, 1, "the game's header art is back")
    T.check(not backdropOf(h):IsShown(), "Fettle's backdrop hidden")
    T.eq(font(h.Text), GAME_FONT, "the game's header font")
    T.eq(size(h.Text), 14, "at its size")
    T.eq(rgb(h.Text.textColor), "1,0.82,0", "and colour")
end
T.eq(font(b1.HeaderText), GAME_FONT, "quest titles in the game's font")
T.eq(font(b3.HeaderText), GAME_FONT, "including those styled in combat")
T.eq(bar.statusBarTexture, GAME_BAR, "the game's bar texture")
T.eq(rgb(bar.barColor), "0.26,0.42,1", "and colour")
T.eq(bar.BorderMid.alpha, 1, "its borders")
T.eq(T.tracker.backings[bar].alpha, 1, "and backing")
T.check(not bbd:IsShown(), "no backdrop behind the bar")
T.eq(timer.Bar:GetStatusBarTexture().atlas, "UI-Frame-Bar-Fill-Blue", "a bar's atlas fill is given back as an atlas")
T.eq(tracker.Header.Background.alpha, 1, "header art back at its own alpha")
qm.Header:Hide()
qm.Header:Show()
T.check(not backdropOf(qm.Header):IsShown(), "a header shown while the skin is off shows no backdrop")
T.check(style:IsEmpty(), "nothing left restyled")
-- While off, the hook does nothing.
table.insert(W.quests.quest, { id = 4, title = "Report to Goldshire", objectives = { "Talk to Marshal Dughan" } })
tracker:Update()
T.eq(font(block(qm, 4).HeaderText), GAME_FONT, "the hook leaves the tracker alone while the skin is off")
-- On again, with the header art caught half way through its fade-in: the
-- alpha given back later is the template's, not the half-way one.
qm.Header.Background:SetAlpha(0.4)
db.tracker.enabled = true
page.onChange(host, "tracker.enabled", true)
T.eq(font(block(qm, 4).HeaderText), bold, "switched on again: restyled at once")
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
T.check(skin.active and font(b1.HeaderText) == bold, "and back")
db = host:GetDB()
db.tracker.enabled = false
page.onChange(host, "tracker.enabled", false)
T.eq(qm.Header.Background.alpha, 1, "art recorded mid-animation comes back at 1, not 0.4")
db.tracker.enabled = true
page.onChange(host, "tracker.enabled", true)

-- Two fonts of Fettle's in turn, then the game's look: the game's font
-- comes back, not the first of Fettle's.
local mono = Themes.Font("mono")
Themes.SetChosenFont("bodyBold", mono)
T.eq(font(b1.HeaderText), mono, "a chosen font restyles the quest titles")
db.tracker.enabled = false
page.onChange(host, "tracker.enabled", false)
T.eq(font(b1.HeaderText), GAME_FONT, "after two of Fettle's fonts, the game's font comes back")
db.tracker.enabled = true
page.onChange(host, "tracker.enabled", true)
T.eq(font(b1.HeaderText), mono, "on again with the chosen font")
-- A font the client refuses: the game's font, not the last of Fettle's.
W.refusedFonts[head] = true
Themes.SetChosenFont("bodyBold", head)
T.eq(font(b1.HeaderText), GAME_FONT, "a refused font falls back to the game's")
W.refusedFonts[head] = nil
Themes.ResetFonts()
T.eq(font(b1.HeaderText), bold, "and the theme's again when it can")

-- An error in the skin's hook is caught (ns.safe, to the error handler)
-- and the game's own update has still done its work.
local errors = {}
local realHandler = _G.geterrorhandler
_G.geterrorhandler = function() return function(e) errors[#errors + 1] = tostring(e) end end
local realFont = Themes.Font
Themes.Font = function() error("skin trouble") end
table.insert(W.quests.quest, { id = 5, title = "Shipment to Stormwind", objectives = { "Deliver the crate" } })
local okUpdate, updateErr = pcall(function() tracker:Update() end)
Themes.Font = realFont
T.check(okUpdate, "an error in the skin never reaches the game's update: " .. tostring(updateErr))
T.check(#errors >= 1 and errors[1]:find("skin trouble"), "it goes to the error handler")
T.check(block(qm, 5) ~= nil and block(qm, 5).HeaderText.text == "Shipment to Stormwind", "the game's update did its work")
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
tracker:Update()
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
T.eq(hooked[tracker] and hooked[tracker].Update, true, "restyling goes through a secure hook on the tracker's Update")
T.eq(hookCount[tracker].Update, 1, "hooked once, through every apply (theme, profile, off and on)")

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
T.eq(table.concat(tabs, ","), "Quest tracker", "a tab per skin")
local toggle
for _, e in ipairs(page.options) do if e.type == "toggle" then toggle = e end end
T.eq(toggle.key, "tracker.enabled", "its on/off switch")

local function fitsAll(label)
    SlashCmdList.FETTLE("")
    local Options = W.addons.Fettle_Options.ns.Options
    Options.Show("Skins")
    local shown = Options.pages.Skins
    T.check(shown and shown.controls.tabs ~= nil, label .. ": page shown with tabs")
    local view = Options.HEIGHT - 29 - 8 - 36
    for _, bt in ipairs(shown.controls.tabs.buttons) do
        bt:Click()
        T.check(shown.content.height <= view - 30,
            ("%s: %s fits (%d of %d px)"):format(label, bt.label.text, shown.content.height, view))
    end
end
fitsAll("100% text")

-- Logout keeps settings small.
T.fire("PLAYER_LOGOUT")
T.saveVariables("FettleDB")
T.eq(W.sv.FettleDB.profiles.Default.Skins, nil, "defaults aren't saved")

---------------------------------------------------------------------------
-- 130% text in windows: the tabs still fit.
---------------------------------------------------------------------------
world({ sv = { FettleDB = { windowText = 1.3 } } })
T.eq(F.Kit.textScale(), 1.3, "text in windows at 130%")
fitsAll("130% text")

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
tracker:Update()
T.eq(font(T.tracker.modules[1].Header.Text), Themes.Font("head"), "and restyles it")
T.fire("ADDON_LOADED", "Blizzard_ObjectiveTracker")
tracker:Update()
T.eq(fieldsWritten(), "", "loading twice hooks once")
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

-- Older clients: bars in the module's contents.
world({ barsInContents = true })
tracker:Update()
local oldHolder = holders(T.tracker.modules[2])[1]
T.eq(oldHolder:GetParent(), T.tracker.modules[2].ContentsFrame, "a bar in the module's contents")
T.eq(oldHolder.Bar.statusBarTexture, WHITE, "themed through the contents path")

-- A tracker without a modules list: the modules by their names.
world({ noList = true })
tracker:Update()
T.eq(font(T.tracker.modules[2].Header.Text), Themes.Font("head"), "modules found by name")

---------------------------------------------------------------------------
-- Classic-style: QuestWatchFrame and its lines.
---------------------------------------------------------------------------
world({ classic = true })
T.check(skin.active, "the skin finds QuestWatchFrame")
QuestWatch_Update()
T.eq(font(_G.QuestWatchLine1), Themes.Font("body"), "watch lines in the theme's face")
T.eq(size(_G.QuestWatchLine1), 12, "at the game's size")
T.eq(_G.QuestWatchLine1.text, "A Threat Within", "showing what the game wrote")
T.eq(hooked[_G] and hooked[_G].QuestWatch_Update, true, "through a secure hook on QuestWatch_Update")
db = host:GetDB()
db.tracker.enabled = false
F.settingsPages.Skins.onChange(host, "tracker.enabled", false)
T.eq(font(_G.QuestWatchLine1), GAME_FONT, "the game's look back")
T.eq(fieldsWritten(), "", "no fields written on the game's frames")

---------------------------------------------------------------------------
-- Questie loaded next to the game's tracker (modern). Questie draws its
-- own tracker, hides the game's and keeps it hidden with its own hooks,
-- and puts a frame of its own inside the game's tracker. The skin must
-- not break, must keep the game's tracker hidden, and must leave every
-- Questie frame as Questie made it.
---------------------------------------------------------------------------
local Q
local function questie()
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
    W.loaded.Questie = true -- loaded before Fettle, as its name sorts first
end
local function questieUntouched(label)
    for f, snap in pairs(Q.snapshot) do
        local name = tostring(f.name or f.kind)
        local n = 0
        for _ in pairs(f.children) do n = n + 1 end
        T.eq(n, snap.children, label .. ": nothing added to Questie's " .. name)
        if snap.font then T.eq(f.font[1], snap.font, label .. ": Questie's font kept on " .. name) end
        T.eq(f.alpha, snap.alpha, label .. ": Questie's alpha kept on " .. name)
        for k in pairs(f) do
            if not snap.keys[k] and not MOCK[k] then T.check(false, label .. ": field written on Questie's " .. name .. "." .. k) end
        end
    end
    T.eq(Q.proxy.Bar.statusBarTexture, "Interface\\AddOns\\Questie\\bar", label .. ": Questie's bar keeps its texture")
end

world({ before = questie })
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
-- A client with no tracker at all: loads, waits, never errors.
---------------------------------------------------------------------------
world({ late = true })
T.check(not skin.active, "no tracker: nothing applied")
ok, err = pcall(Themes.Set, "neutral")
T.check(ok, "a theme change without a tracker doesn't error: " .. tostring(err))

T.done("skins")
