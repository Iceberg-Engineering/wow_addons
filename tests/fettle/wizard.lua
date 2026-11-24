-- The first-run wizard (roadmap 2.12): theme, text size, parts, layout
-- preset and role profiles, takeover; each page skippable, nothing but the
-- theme changed before Finish. (What R3.8 added, the ticked parts and the
-- text size step: tests/fettle/wizard_ticks.lua.)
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
T.eq(w.step.text, "Step 1 of 5", "five steps when there is nothing to take over")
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
T.eq(page(), "Pick a text size", "and moves on")
click(w.back)
T.eq(page(), "Pick a look", "Back goes back")
click(other)
click(w.next)
click(w.next) -- the text size as it is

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
-- Ticked when the wizard opened (nothing clashed then): what the page
-- starts with is worked out once, so choices are kept going Back.
T.check(units:IsOn(), "recommended when the wizard opened, so ticked")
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
local made, kept = F.Wizard.MakeRoleProfiles()
T.eq(made, 0, "made once")
T.eq(#kept, 3, "roles with a profile keep it")
-- A role the player set up before keeps its profile.
F.DB.CreateProfile("MyTank")
F.Profiles.SetRole("TANK", "MyTank")
F.DB.account.assign.role.HEALER = nil
made, kept = F.Wizard.MakeRoleProfiles()
T.eq(F.DB.account.assign.role.TANK, "MyTank", "the player's own tank profile kept")
T.eq(F.DB.account.assign.role.HEALER, "Healer", "an empty role gets its profile")

-- Presets and Edit Mode: a move saved under a preset, a new layout.
EventRegistry:TriggerEvent("EditMode.Enter")
F.EditMode.Move("Units.player", "CENTER", -340, -120)
EventRegistry:TriggerEvent("EditMode.Exit")
T.eq(rawget(F.DB.account.layouts.Mine, "Units.player"), nil, "a frame left at its preset place stores nothing")
EventRegistry:TriggerEvent("EditMode.Enter")
F.EditMode.Move("Units.player", "CENTER", 5, 5)
EventRegistry:TriggerEvent("EditMode.Exit")
T.check(rawget(F.DB.account.layouts.Mine, "Units.player") ~= nil, "a real move is saved")
T.world.layoutName = "Other"
F.EditMode.Refresh()
T.eq(F.EditMode.Preset(), "Healer", "a new layout starts with the previous one's preset")
px, py = select(2, F.EditMode.Position("Units.target"))
T.check(px == 340 and py == -120, "so unmoved frames sit at their preset places there")
F.EditMode.ApplyPreset("Tank")
T.eq(rawget(F.DB.account.layouts.Other, "Units.player"), nil, "a preset wipes the moves saved in that layout")
px = select(2, F.EditMode.Position("Units.player"))
T.eq(px, -200, "and places the frame at the Tank place")
T.world.layoutName = "Mine"
F.EditMode.Refresh()

-- Sharing a profile carries the preset.
if F.Share.Available() then
    F.EditMode.ApplyPreset("Healer")
    local str = F.Share.Export("Default", { layout = true })
    local d = F.Share.Decode(str)
    T.eq(d.preset, "Healer", "the export names the layout preset")
    T.check(F.Share.Describe(d):find("the Healer layout", 1, true), "and says so")
    T.world.layoutName = "Third"
    F.EditMode.Refresh()
    F.EditMode.ApplyPreset("DPS")
    F.Share.Import(d, "Shared", { layout = true })
    T.eq(F.EditMode.Preset(), "Healer", "importing with positions uses the preset")
    -- A preset Fettle doesn't know is dropped.
    local enc = C_EncodingUtil
    local raw = enc.DeserializeCBOR(enc.DecompressString(enc.DecodeBase64(str:sub(#F.Share.PREFIX + 1))))
    raw.preset = "Bogus"
    local bogus = F.Share.PREFIX .. enc.EncodeBase64(enc.CompressString(enc.SerializeCBOR(raw)))
    T.eq(F.Share.Decode(bogus).preset, nil, "an unknown preset is dropped")
    T.world.layoutName = "Mine"
    F.EditMode.Refresh()
end

-- Back to the defaults: DPS drops the preset and saved moves.
F.EditMode.ApplyPreset("DPS")
px, py = select(2, F.EditMode.Position("Units.player"))
T.check(px == -260 and py == -180, "DPS is where the frames start")
T.eq(rawget(F.DB.account.presets, "Mine"), nil, "nothing stored for it")

-- Switching parts off in the wizard: a loaded part goes after a reload.
SlashCmdList.FETTLE("wizard")
click(w.next); click(w.next); click(w.next)
for _, r in ipairs(w.pages.modules.frame.rows) do if r:IsShown() and r.key == "Units" then click(r) end end
click(w.next); click(w.next)
T.check(said("These switch off after a reload (type /reload): Unit frames."), "switching a loaded part off needs a reload")

-- Every page skipped: nothing changes.
local before = F.DB.ActiveProfile().theme
SlashCmdList.FETTLE("wizard")
click(w.next)
for _ = 1, 4 do click(w.skip) end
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
T.eq(w.step.text, "Step 1 of 6", "six steps with something to take over")
for _ = 1, 5 do click(w.next) end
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

-- Left unticked at Finish: kept, so the login prompt stops asking.
F = setup({ layout = "Mine", huddle = true })
SlashCmdList.FETTLE("wizard")
w = _G.FettleWizardWindow
for _ = 1, 5 do click(w.next) end
click(w.pages.takeover.frame.rows[1])
click(w.next)
T.eq(F.DB.char.declined.Huddle, true, "an unticked addon counts as kept")
T.eq(#F.Takeover.Candidates(false), 0, "and isn't offered at login again")

-- Declined before: offered unticked; left unticked, it stays declined.
F = setup({ layout = "Mine", huddle = true })
F.Takeover.Decline(F.Takeover.Candidates(true))
SlashCmdList.FETTLE("wizard")
w = _G.FettleWizardWindow
for _ = 1, 5 do click(w.next) end
T.check(not w.pages.takeover.frame.rows[1]:IsOn(), "a separate addon kept before starts unticked")
T.eq(w.next.label.text, "Finish", "so Finish doesn't reload")
-- Combat: moving waits.
click(w.pages.takeover.frame.rows[1])
T.enterCombat()
click(w.next)
T.check(w:IsShown() and w.note.text:find("in combat", 1, true), "no moving addons in combat")
T.leaveCombat()
click(w.pages.takeover.frame.rows[1]) -- untick again
click(w.next)
T.check(not T.world.reloaded, "no reload")
T.eq(F.DB.char.declined.Huddle, true, "still kept")

-- Skip after changing a page leaves it as it was.
F = setup({ layout = "Mine" })
SlashCmdList.FETTLE("wizard")
w = _G.FettleWizardWindow
click(w.next); click(w.next); click(w.next)
for _, r in ipairs(w.pages.modules.frame.rows) do if r:IsShown() and r.key == "Larder" then click(r) end end
click(w.skip)
click(w.pages.layout.frame.rows[3]); click(w.pages.layout.frame.roles)
click(w.skip)
T.eq(F.Modules.state.Larder.status, "off", "a part ticked then skipped stays off")
T.eq(F.EditMode.Preset(), "DPS", "a preset picked then skipped isn't used")
T.check(not F.DB.ProfileExists("Tank"), "and no role profiles")

-- Closing without Finish puts the theme back.
start = F.DB.ActiveProfile().theme
SlashCmdList.FETTLE("wizard")
click(w.next)
for _, row in ipairs(w.pages.theme.frame.rows) do if row:IsShown() and row.key ~= start then click(row) break end end
T.check(F.DB.ActiveProfile().theme ~= start, "picked")
SlashCmdList.FETTLE("wizard")
T.eq(page(), "Pick a look", "opening it again while open keeps its place")
w:Hide()
T.eq(F.DB.ActiveProfile().theme, start, "closed: the theme goes back")

-- Settings that can't be saved: no wizard.
F = setup({ layout = "Mine" })
F.DB.Held = function() return true end
SlashCmdList.FETTLE("wizard")
T.check(said("Can't open the setup guide this session"), "says why")
T.check(_G.FettleWizardWindow == nil or not _G.FettleWizardWindow:IsShown(), "and doesn't open")

T.done("wizard")
