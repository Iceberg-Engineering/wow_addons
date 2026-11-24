-- First run does something (roadmap R3.8; UX R3UX-05, R3UX-06): on the
-- account's first run the wizard's parts page starts with the parts it
-- recommends ticked and the player can untick them; a later run (or an
-- account welcomed before R3.8) ticks only what is on; and a text size
-- step sets the text on Fettle's frames (the Fonts and text page's
-- setting) at Finish, drawing the frames again.
local T = dofile("tests/lib/wow.lua")

local PARTS = { "Fettle_Chat", "Fettle_LFG", "Fettle_Larder", "Fettle_Units", "Fettle_ActionBars" }

local function setup(opts)
    opts = opts or {}
    T.reset()
    _G.GameTooltip = T.newObject("GameTooltip", "GameTooltip")
    T.world.sv = opts.sv or {}
    T.world.layoutName = "Mine"
    T.addon("Fettle_Options")
    for _, name in ipairs(opts.parts or PARTS) do T.addon(name) end
    local F = T.loadAddon("Fettle")
    for _, name in ipairs(opts.running or {}) do T.world.loaded[name] = true end
    T.login()
    return F
end

local function said(pattern)
    for _, line in ipairs(T.world.printed) do
        if line:find(pattern, 1, true) then return true end
    end
    return false
end

local function click(b) b.scripts.OnClick(b, "LeftButton") end
local w
local function page() return w.head.text end
local function open()
    SlashCmdList.FETTLE("wizard")
    w = _G.FettleWizardWindow
    T.check(w and w:IsShown(), "the wizard opens")
end
local function goTo(title)
    for _ = 1, 6 do
        if page() == title then return end
        click(w.next)
    end
    error("no page " .. title)
end
local function rowsOf(name)
    local out = {}
    for _, r in ipairs(w.pages[name].frame.rows) do
        if r:IsShown() then out[r.key] = r end
    end
    return out
end
local function finish()
    for _ = 1, 6 do
        if not w:IsShown() then return end
        click(w.next)
    end
end

---------------------------------------------------------------------------
-- The parts it recommends start ticked on the first run
---------------------------------------------------------------------------

-- A bar addon runs: Fettle's action bars would clash.
local F = setup({ running = { "Bartender4" } })
T.check(not F.Wizard.FirstRun(), "not a first run before the wizard opens")
open()
T.check(F.Wizard.FirstRun(), "opened on an account never welcomed: the first run")
local byKey = {}
for _, row in ipairs(F.Wizard.Modules()) do byKey[row.module.key] = row end
T.check(byKey.Units.recommend and byKey.Units.tick, "Units: recommended, so ticked")
T.check(not byKey.ActionBars.recommend and not byKey.ActionBars.tick, "a part that would clash: not recommended, not ticked")
T.check(not byKey.Chat.recommend and not byKey.Chat.tick, "Chat: the player's to pick")
T.check(not byKey.LFG.recommend and not byKey.LFG.tick, "Huddle: the player's to pick")
T.check(not byKey.Larder.recommend and not byKey.Larder.tick, "Larder: the player's to pick")

goTo("Pick the parts you want")
local rows = rowsOf("modules")
T.check(rows.Units:IsOn(), "the page ticks Unit frames")
T.check(not rows.ActionBars:IsOn(), "not the clashing action bars")
T.check(rows.ActionBars.note.text:find("Bartender4 is running", 1, true), "which say why")
T.check(not rows.Chat:IsOn(), "nor Chat")
T.check(not rows.LFG:IsOn() and not rows.Larder:IsOn(), "nor Huddle and Larder")
T.eq(rows.Units.note.font[2], 12, "each part's note at the welcome notes' size")
T.eq(F.Modules.state.Units.status, "off", "nothing switched on before Finish")

-- Next, Next, Finish: the recommended parts are switched on.
finish()
T.check(not w:IsShown(), "finished")
T.eq(F.Modules.state.Units.status, "loaded", "Finish with the defaults switches the recommended part on")
T.eq(F.Modules.state.ActionBars.status, "off", "the clashing part stays off")
T.eq(F.Modules.state.Chat.status, "off", "Chat stays off")
T.eq(F.Modules.state.LFG.status, "off", "Huddle stays off")
T.check(said("Switched on: Unit frames."), "and says what it switched on")
T.check(F.DB.account.wizardFinished and not F.Wizard.FirstRun(), "the first run is over")

---------------------------------------------------------------------------
-- The player can untick them; later runs tick only what is on
---------------------------------------------------------------------------

F = setup()
open()
goTo("Pick the parts you want")
rows = rowsOf("modules")
T.check(rows.Units:IsOn() and rows.ActionBars:IsOn(), "nothing clashes: both ticked")
click(rows.Units)
T.check(not rows.Units:IsOn(), "unticked")
-- Going Back and on again keeps the choice.
click(w.back); click(w.next)
T.check(not rowsOf("modules").Units:IsOn(), "still unticked after Back")
finish()
T.eq(F.Modules.state.Units.status, "off", "an unticked part stays off")
T.eq(F.Modules.state.ActionBars.status, "loaded", "the one left ticked switches on")
-- Opened again (to change the theme, say): only what is on is ticked,
-- and Next to the end switches nothing on.
T.world.printed = {}
open()
goTo("Pick the parts you want")
T.check(not rowsOf("modules").Units:IsOn(), "an unticked part stays unticked next time")
T.check(rowsOf("modules").ActionBars:IsOn(), "a part that is on shows ticked")
finish()
T.eq(F.Modules.state.Units.status, "off", "a second run switches nothing on")
T.check(not said("Switched on"), "and says nothing was switched on")

-- Unticked, then the page skipped: nothing switched on, and the first run
-- is over all the same.
F = setup()
open()
goTo("Pick the parts you want")
click(rowsOf("modules").Units)
click(w.skip)
finish()
T.eq(F.Modules.state.Units.status, "off", "skipped: stays off")
T.eq(F.Modules.state.ActionBars.status, "off", "skipped: nothing switched on")
open()
goTo("Pick the parts you want")
T.check(not rowsOf("modules").Units:IsOn() and not rowsOf("modules").ActionBars:IsOn(), "finished: nothing ticked next time")
w:Hide()

-- Closed without Finish: nothing changes, and the first run goes on, so
-- /fettle wizard ticks the recommended parts again.
F = setup()
open()
goTo("Pick the parts you want")
click(rowsOf("modules").Units)
w:Hide()
T.check(not F.Modules.IsSwitched("Units") and F.Modules.state.Units.status == "off", "closing changes nothing")
T.check(F.Wizard.FirstRun(), "still the first run")
open()
goTo("Pick the parts you want")
T.check(rowsOf("modules").Units:IsOn(), "so the recommended part is ticked again")
-- A part switched off in the settings meanwhile is the player's no.
w:Hide()
F.Modules.SetEnabled("Units", false)
open()
goTo("Pick the parts you want")
T.check(not rowsOf("modules").Units:IsOn(), "a part switched off in the settings isn't ticked")
T.check(rowsOf("modules").ActionBars:IsOn(), "the others still are")
w:Hide()

-- An account welcomed before R3.8: its parts were never recorded off, so
-- ticking them would switch them all on. It counts as finished.
F = setup({ sv = { FettleDB = { welcomed = true } } })
T.advance(4.1) -- the login timer: no wizard for a welcomed account
open()
T.check(not F.Wizard.FirstRun(), "a welcomed account isn't on its first run")
goTo("Pick the parts you want")
rows = rowsOf("modules")
for key, r in pairs(rows) do T.check(not r:IsOn(), "welcomed before: " .. key .. " not ticked") end
finish()
for _, key in ipairs({ "Units", "ActionBars", "Chat", "LFG", "Larder" }) do
    T.eq(F.Modules.state[key].status, "off", "welcomed before, Next to the end: " .. key .. " stays off")
end
T.check(not said("Switched on"), "nothing switched on")

---------------------------------------------------------------------------
-- The text size step
---------------------------------------------------------------------------

F = setup()
open()
goTo("Pick a look")
click(w.next)
T.eq(page(), "Pick a text size", "the step after the look")
T.check(w.pages.text.frame.intro.text:find("Fettle's frames", 1, true), "it says what it sizes")
local text = w.pages.text.frame
local sizes = {}
for _, r in ipairs(text.rows) do if r:IsShown() then sizes[#sizes + 1] = r end end
T.eq(#sizes, #F.Themes.FRAME_TEXT_SCALES, "every size the Fonts and text page offers")
local normal, big
for _, r in ipairs(sizes) do
    if r.key == 1 then normal = r end
    if r.key == 1.25 then big = r end
end
T.check(normal:IsOn(), "the size in use is picked")
T.eq(normal.label.text, "100% (normal)", "named as on the Fonts and text page")
T.eq(text.sample.font[2], 12, "the sample at 100%")
T.eq(text.note.font[2], 12, "its note at the welcome notes' size")
click(big)
T.check(big:IsOn() and not normal:IsOn(), "one size at a time")
T.eq(text.sample.font[2], 15, "the sample shows the size picked")
T.eq(F.Themes.FrameTextSetting(), 1, "not saved before Finish")
click(w.skip)
T.eq(page(), "Pick the parts you want", "skip moves on")
click(w.back)
T.check(normal:IsOn(), "skip leaves the size as it is")
click(big)
-- Units ticked too: it loads drawn at the new size.
finish()
T.eq(F.Themes.FrameTextSetting(), 1.25, "Finish saves the size, in the Fonts and text page's setting")
T.eq(F.DB.account.frameText, 1.25, "the one setting (FettleDB.frameText)")
T.eq(F.Themes.FrameText(), 1.25, "and uses it")
local units = T.world.addons.Fettle_Units.ns
T.eq(units.frames.player.name.font[2], 15, "a part switched on at Finish draws at the new size")
T.check(said("Text on Fettle's frames: 125%."), "and says so")

-- A part already on is drawn again at once.
T.world.printed = {}
local redrawn = 0
F.bus.On("THEME_CHANGED", function() redrawn = redrawn + 1 end)
open()
goTo("Pick a text size")
for _, r in ipairs(text.rows) do if r.key == 1.5 then click(r) end end
T.eq(units.frames.player.name.font[2], 15, "nothing changes before Finish")
T.eq(redrawn, 0, "nothing drawn again before Finish")
finish()
T.eq(F.Themes.FrameTextSetting(), 1.5, "the new size saved")
T.eq(redrawn, 1, "Fettle's frames drawn again once")
T.eq(units.frames.player.name.font[2], 18, "the player frame's name 12 -> 18")
T.eq(units.casts.player.name.font[2], 16, "the cast bar's text too (11 -> 16)")

-- The same size again, or the page skipped: nothing saved or redrawn.
redrawn = 0
T.world.printed = {}
open()
goTo("Pick a text size")
click(w.skip)
finish()
T.eq(F.Themes.FrameTextSetting(), 1.5, "skipped: kept")
T.eq(redrawn, 0, "skipped: nothing drawn again")
T.check(not said("Text on Fettle's frames"), "skipped: nothing said")
-- Closed without Finish: the size stays.
open()
goTo("Pick a text size")
for _, r in ipairs(text.rows) do if r.key == 0.8 then click(r) end end
w:Hide()
T.eq(F.Themes.FrameTextSetting(), 1.5, "closed: the size stays")
T.eq(redrawn, 0, "closed: nothing drawn again")

-- A size changed elsewhere (the Fonts and text page) while the wizard is
-- open stays when the step was passed without a pick.
open()
goTo("Pick a text size")
click(w.next) -- on, without picking
F.Themes.SetFrameText(1.1)
redrawn = 0
finish()
T.eq(F.Themes.FrameTextSetting(), 1.1, "not picked: the size set elsewhere stays")
T.eq(redrawn, 0, "and nothing is drawn again")
-- Picked, then skipped: the same.
open()
goTo("Pick a text size")
for _, r in ipairs(text.rows) do if r.key == 0.9 then click(r) end end
click(w.skip)
F.Themes.SetFrameText(1.5)
finish()
T.eq(F.Themes.FrameTextSetting(), 1.5, "picked then skipped: the size set elsewhere stays")

-- In combat the size waits, like a change on the Fonts and text page.
open()
goTo("Pick a text size")
for _, r in ipairs(text.rows) do if r.key == 1 then click(r) end end
T.enterCombat()
finish()
T.eq(F.Themes.FrameTextSetting(), 1, "saved in combat")
T.eq(units.frames.player.name.font[2], 18, "the frames wait for the end of combat")
T.leaveCombat()
T.eq(units.frames.player.name.font[2], 12, "then are drawn at it")

---------------------------------------------------------------------------
-- Every part installed, 130% text, a 768 px screen: the tallest pages
-- (parts, text size, layout) keep the wizard on screen
---------------------------------------------------------------------------

local ALL = {}
for _, m in ipairs(F.Modules.list) do
    local toc = io.open(m.addon .. "/" .. m.addon .. ".toc") -- the parts that ship
    if toc then
        toc:close()
        ALL[#ALL + 1] = m.addon
    end
end
F = setup({ sv = { FettleDB = { windowText = 1.3 } }, parts = ALL })
UIParent.height = 768 -- UI scale 1
T.eq(F.Themes.WindowText(), 1.3, "130% text in windows")
open()
local screen = UIParent:GetHeight()
local partsShown = 0
for _, title in ipairs({ "Pick a text size", "Pick the parts you want", "Where the frames sit" }) do
    goTo(title)
    T.check(w:GetHeight() * w:GetScale() <= screen - 80,
        ("%s: the window stays 80 px inside the screen (%d of %d)"):format(title, w:GetHeight(), screen))
    if title == "Pick the parts you want" then
        for _ in pairs(rowsOf("modules")) do partsShown = partsShown + 1 end
        local list, scroll = w.pages.modules.frame.list, w.pages.modules.frame.scroll
        T.check(list:GetHeight() > scroll:GetHeight(), "the parts scroll inside it")
    end
    if title == "Where the frames sit" then
        local lp = w.pages.layout.frame
        T.eq(lp.help.font[2], 12 * 1.3, "the presets' note at the welcome notes' size (12, at 130%)")
        T.eq(lp.rolesNote.font[2], 12 * 1.3, "and the role profiles' note")
    end
end
T.check(partsShown >= 11, "every part listed (" .. partsShown .. ")")
w:Hide()

T.done("wizard_ticks")
