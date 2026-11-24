-- The first-run wizard (roadmap 2.12): theme, parts, layout preset and role
-- profiles, takeover; each page skippable, nothing but the theme changed
-- before Finish.
local T = dofile("tests/lib/wow.lua")

local function setup(opts)
    opts = opts or {}
    T.reset()
    _G.GameTooltip = T.newObject("GameTooltip", "GameTooltip")
    T.world.sv = opts.sv or {}
    T.world.layoutName = opts.layout
    T.addon("Fettle_Options")
    T.addon("Fettle_LFG")
    T.addon("Fettle_Larder")
    T.addon("Fettle_Units")
    if opts.huddle then T.world.addons.Huddle = { meta = {}, enabled = true } end
    local F = T.loadAddon("Fettle")
    if opts.huddle then
        T.world.loaded.Huddle = true
        _G.HuddleDB = { mode = "beside" }
    end
    T.login()
    return F
end

local function said(pattern)
    for _, line in ipairs(T.world.printed) do
        if line:find(pattern, 1, true) then return true end
    end
    return false
end

local F = setup({ layout = "Mine" })
SlashCmdList.FETTLE("wizard")
local w = _G.FettleWizardWindow
T.check(w and w:IsShown(), "/fettle wizard opens it")
T.check(not said("Welcome!"), "without the welcome line")
local function click(b) b.scripts.OnClick(b, "LeftButton") end
local function page() return w.head.text end
T.eq(w.step.text, "Step 1 of 4", "four steps when there is nothing to take over")
T.check(not w.back:IsShown() and not w.skip:IsShown(), "the welcome page has neither Back nor Skip")
click(w.next)

-- Theme: changes at once (the wizard shows it); Skip puts it back.
T.eq(page(), "Pick a look", "theme page")
local rows = w.pages.theme.frame.rows
T.check(#rows >= 2, "every theme listed")
local start = F.DB.ActiveProfile().theme
local other
for _, r in ipairs(rows) do if r.key ~= start then other = r end end
click(other)
T.eq(F.DB.ActiveProfile().theme, other.key, "picked theme used at once")
T.check(other:IsOn(), "and shown as picked")
for _, r in ipairs(rows) do if r ~= other then T.check(not r:IsOn(), "one theme at a time") end end
click(w.skip)
T.eq(F.DB.ActiveProfile().theme, start, "Skip puts the theme back")
T.eq(page(), "Pick the parts you want", "and moves on")
click(w.back)
T.eq(page(), "Pick a look", "Back goes back")
click(other)
click(w.next)

-- Parts: what is on now; another addon doing the same job is named.
T.world.loaded.Bartender4 = true
T.eq(F.Wizard.Overlap("ActionBars"), "Bartender4", "a running bar addon is found")
T.eq(F.Wizard.Overlap("Units"), nil, "nothing found where nothing runs")
T.world.loaded.ShadowedUnitFrames = true
click(w.back); click(w.next) -- the page reads it again
local units
for _, r in ipairs(w.pages.modules.frame.rows) do if r:IsShown() and r.key == "Units" then units = r end end
T.check(units.note.text:find("ShadowedUnitFrames is running", 1, true), "the clash is said under the part")
T.check(units.note.text:find("^Adds player"), "with what the part changes")
click(units)
T.eq(F.Modules.state.Units.status, "off", "not switched on before Finish")
click(w.next)

-- Layout and profiles.
T.eq(page(), "Where the frames sit", "layout page")
local lrows = w.pages.layout.frame.rows
T.eq(#lrows, 4, "keep, and three presets")
T.check(lrows[1]:IsOn(), "keeping them where they are is the starting choice")
local healer
for _, r in ipairs(lrows) do if r.key == "Healer" then healer = r end end
click(healer)
T.check(healer:IsOn() and not lrows[1]:IsOn(), "one preset at a time")
click(w.pages.layout.frame.roles)
T.eq(w.next.label.text, "Finish", "the last step finishes")
click(w.next)
T.check(not w:IsShown(), "closed")
T.eq(F.Modules.state.Units.status, "loaded", "the ticked part switched on")
T.check(said("Switched on: Unit frames."), "and said so")
T.eq(F.DB.ActiveProfile().theme, other.key, "the picked theme kept")

-- The preset placed the unit frames (they load before Finish places them).
T.eq(F.EditMode.Preset(), "Healer", "the layout uses the Healer preset")
local px, py = select(2, F.EditMode.Position("Units.player"))
T.check(px == -340 and py == -120, "player frame at its Healer place")
-- A moved frame keeps its move; Reset goes back to the preset place.
F.EditMode.Move("Units.player", "CENTER", 10, 10)
F.EditMode.Reset("Units.player")
px, py = select(2, F.EditMode.Position("Units.player"))
T.check(px == -340 and py == -120, "Reset goes to the preset place, not the old default")

-- Role profiles: made from the active profile and used per role.
for role, name in pairs(F.Wizard.ROLE_PROFILES) do
    T.check(F.DB.ProfileExists(name), "profile " .. name .. " made")
    T.eq(F.DB.account.assign.role[role], name, name .. " used for its role")
end
T.eq(F.Wizard.MakeRoleProfiles(), 0, "made once; the next time they're only assigned")

-- Back to the defaults: DPS drops the preset and saved moves.
F.EditMode.ApplyPreset("DPS")
px, py = select(2, F.EditMode.Position("Units.player"))
T.check(px == -260 and py == -180, "DPS is where the frames start")
T.eq(rawget(F.DB.account.presets, "Mine"), nil, "nothing stored for it")

-- Switching parts off in the wizard: a loaded part goes after a reload.
SlashCmdList.FETTLE("wizard")
click(w.next); click(w.next)
for _, r in ipairs(w.pages.modules.frame.rows) do if r:IsShown() and r.key == "Units" then click(r) end end
click(w.next); click(w.next)
T.check(said("Switched off from the next /reload: Unit frames."), "switching a loaded part off needs a reload")

-- Every page skipped: nothing changes.
local before = F.DB.ActiveProfile().theme
SlashCmdList.FETTLE("wizard")
click(w.next)
for _ = 1, 3 do click(w.skip) end
T.check(not w:IsShown(), "skipping the last step finishes")
T.eq(F.DB.ActiveProfile().theme, before, "theme unchanged")
T.eq(F.EditMode.Preset(), "DPS", "layout unchanged")

-- Edit Mode not loaded yet: the preset says so and waits.
F = setup({ layout = false })
local r = F.Wizard.Finish({ preset = "Tank" })
T.check(r.presetLater, "no layout yet: preset not placed")
T.check(F.DB.account.welcomed, "Finish counts as the welcome")

-- A standalone running: a fifth step offers the takeover, and Finish reloads.
F = setup({ layout = "Mine", huddle = true })
SlashCmdList.FETTLE("wizard")
w = _G.FettleWizardWindow
T.eq(w.step.text, "Step 1 of 5", "five steps with something to take over")
for _ = 1, 4 do click(w.next) end
T.eq(page(), "Move your separate addons into Fettle", "takeover page")
T.eq(w.next.label.text, "Finish and reload", "it reloads when moving an addon")
local trow = w.pages.takeover.frame.rows[1]
T.eq(trow.key, "LFG", "Huddle offered")
click(trow)
T.eq(w.next.label.text, "Finish", "unticked: no reload")
click(trow)
click(w.next)
T.check(T.world.reloaded, "reloaded after the takeover")
T.eq(F.DB.char.migrated.Huddle, true, "Huddle taken over")

T.done("wizard")
