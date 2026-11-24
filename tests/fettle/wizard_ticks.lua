-- First run does something (roadmap R3.8; UX R3UX-05, R3UX-06): the
-- wizard's parts page starts with the parts it recommends ticked, the
-- player can untick them (and an unticked one stays unticked next time),
-- and a text size step sets the text on Fettle's frames (the Fonts and
-- text page's setting) at Finish, drawing the frames again.
local T = dofile("tests/lib/wow.lua")

local function setup(opts)
    opts = opts or {}
    T.reset()
    _G.GameTooltip = T.newObject("GameTooltip", "GameTooltip")
    T.world.sv = opts.sv or {}
    T.world.layoutName = "Mine"
    T.addon("Fettle_Options")
    T.addon("Fettle_LFG")
    T.addon("Fettle_Larder")
    T.addon("Fettle_Units")
    T.addon("Fettle_ActionBars")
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
-- The parts it recommends start ticked
---------------------------------------------------------------------------

-- A bar addon runs: Fettle's action bars would clash.
local F = setup({ running = { "Bartender4" } })
local byKey = {}
for _, row in ipairs(F.Wizard.Modules()) do byKey[row.module.key] = row end
T.check(byKey.Units.recommend and byKey.Units.tick, "Units: recommended, so ticked")
T.check(not byKey.ActionBars.recommend and not byKey.ActionBars.tick, "a part that would clash: not recommended, not ticked")
T.check(not byKey.LFG.recommend and not byKey.LFG.tick, "Huddle: the player's to pick")
T.check(not byKey.Larder.recommend and not byKey.Larder.tick, "Larder: the player's to pick")

open()
goTo("Pick the parts you want")
local rows = rowsOf("modules")
T.check(rows.Units:IsOn(), "the page ticks Unit frames")
T.check(not rows.ActionBars:IsOn(), "not the clashing action bars")
T.check(rows.ActionBars.note.text:find("Bartender4 is running", 1, true), "which say why")
T.check(not rows.LFG:IsOn() and not rows.Larder:IsOn(), "nor Huddle and Larder")
T.eq(rows.Units.note.font[2], 12, "each part's note at the welcome notes' size")
T.eq(F.Modules.state.Units.status, "off", "nothing switched on before Finish")

-- Next, Next, Finish: the recommended parts are switched on.
finish()
T.check(not w:IsShown(), "finished")
T.eq(F.Modules.state.Units.status, "loaded", "Finish with the defaults switches the recommended part on")
T.eq(F.Modules.state.ActionBars.status, "off", "the clashing part stays off")
T.eq(F.Modules.state.LFG.status, "off", "Huddle stays off")
T.check(said("Switched on: Unit frames."), "and says what it switched on")

---------------------------------------------------------------------------
-- The player can untick them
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
T.check(F.Modules.IsSwitched("Units"), "the no is recorded")
T.check(not F.Modules.IsEnabled("Units"), "as off")
-- Opened again: the part said no to isn't ticked again.
open()
goTo("Pick the parts you want")
T.check(not rowsOf("modules").Units:IsOn(), "an unticked part stays unticked next time")
T.check(rowsOf("modules").ActionBars:IsOn(), "a part that is on shows ticked")
w:Hide()

-- Unticked, then the page skipped: nothing was said no to.
F = setup()
open()
goTo("Pick the parts you want")
click(rowsOf("modules").Units)
click(w.skip)
finish()
T.eq(F.Modules.state.Units.status, "off", "skipped: stays off")
T.eq(F.Modules.state.ActionBars.status, "off", "skipped: nothing switched on")
T.check(not F.Modules.IsSwitched("Units"), "and nothing recorded")
open()
goTo("Pick the parts you want")
T.check(rowsOf("modules").Units:IsOn(), "so it is ticked again next time")
w:Hide()

-- Closed without Finish: nothing switched on or recorded.
T.check(not F.Modules.IsSwitched("Units") and F.Modules.state.Units.status == "off", "closing changes nothing")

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

T.done("wizard_ticks")
