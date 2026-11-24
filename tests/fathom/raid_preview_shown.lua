-- The raid frames preview turned on from the settings window shows on
-- screen (bug: the switch read "on" while nothing showed). The client
-- refuses text on a font string with no font ("Font not set"), and the
-- preview set its title's text before its font, so its first build
-- stopped half way (the error hidden, as the game hides Lua errors by
-- default) and a second click showed an empty frame while the switch read
-- "on". Now: a font before any text, "on" only once built, drawn and shown,
-- a failed build finished on the same frame, and a chat line (once a
-- session) saying where the preview is.
local T = dofile("tests/lib/wow.lua")
local W = T.world
_G.Settings = {
    RegisterCanvasLayoutCategory = function(frame, name) return { frame = frame, name = name } end,
    RegisterAddOnCategory = function() end,
}
_G.GameTooltip = T.newObject("GameTooltip", "GameTooltip")
_G.PartyFrame = T.newObject("Frame", "PartyFrame", UIParent)
_G.CompactRaidFrameManager = T.newObject("Frame", "CompactRaidFrameManager", UIParent)
_G.CompactRaidFrameContainer = T.newObject("Frame", "CompactRaidFrameContainer", UIParent)
W.units.player = { name = "Tester", class = "PRIEST", isPlayer = true, health = 800, maxHealth = 1000,
    power = 500, maxPower = 1000, powerType = 0, level = 60, role = "HEALER" }
-- In a party, as the player who found it.
W.units.party1 = { name = "Tankard", class = "WARRIOR", isPlayer = true, health = 900, maxHealth = 1000 }
W.groupSize = 2
T.addon("Fathom_Options")
T.addon("Fathom_Group")
local F = T.loadAddon("Fathom", { modulesOn = true })
T.login()
local ns = T.world.addons.Fathom_Group.ns
local host = ns.host
local core = T.world.addons.Fathom.ns
local A = ns.raidAnchor
local Preview = ns.Preview
T.eq(host:GetDB().raid.enabled, true, "the raid frames are Fathom's (the default)")

-- The game shows no Lua errors by default: an error in a click is caught
-- and the player sees nothing.
local errors = {}
local realHandler = _G.geterrorhandler
_G.geterrorhandler = function() return function(err) errors[#errors + 1] = tostring(err) end end

SlashCmdList.FATHOM("")
local Options = T.world.addons.Fathom_Options.ns.Options
Options.Show("Group", 4)
local widget
for i, e in ipairs(Options.pages.Group.entries) do
    if e.label == "Preview the raid frames" then widget = Options.pages.Group.controls[i] end
end
T.check(widget ~= nil, "the window has the preview switch")

---------------------------------------------------------------------------
-- A build that fails never leaves the switch on
---------------------------------------------------------------------------

local realSetFont = host.SetFont
host.SetFont = function() error("no font today") end
widget:Click()
host.SetFont = realSetFont
T.check(#errors > 0, "the failure is reported to the error handler")
T.check(not widget:IsOn() and not Preview.IsOn(), "a failed build: the switch stays off")
local half = _G.FathomGroup_RaidPreview
T.check(half == nil or not half:IsShown(), "and nothing half made shows")
local function regions(f)
    local n = 0
    for _, r in ipairs({ f:GetRegions() }) do if r:GetObjectType() == "FontString" then n = n + 1 end end
    return n
end
errors = {}

---------------------------------------------------------------------------
-- One click: on, and on screen
---------------------------------------------------------------------------

W.printed = {}
widget:Click()
T.eq(table.concat(errors, "; "), "", "no error in the click")
T.check(widget:IsOn(), "one click turns the switch on")
local P = _G.FathomGroup_RaidPreview
T.check(P ~= nil and P:IsShown() and P:IsVisible(), "the preview is on screen")
T.eq(#Preview.buttons, 40, "with its 40 placeholders")
local shown = 0
for _, b in ipairs(Preview.buttons) do
    if b:GetParent() == P and b:IsVisible() and b:GetWidth() > 0 and b:GetHeight() > 0 then shown = shown + 1 end
end
T.eq(shown, 40, "every placeholder on the preview, sized and visible")
T.eq(Preview.buttons[1].name.text, "Player", "the placeholders have their names")
local titled
for _, r in ipairs({ P:GetRegions() }) do
    if r:GetObjectType() == "FontString" and r.text and r.text:find("placeholders", 1, true) then titled = r end
end
T.check(titled ~= nil and titled:GetFont() ~= nil, "the title has its font and its text")
T.check(half == nil or P == half, "the rebuild reuses the frame the failed build made")
T.eq(regions(P), 1, "with one title, not two")
T.check(A:GetWidth() > 0 and A:GetHeight() > 0 and A:GetNumPoints() > 0 and A:IsShown(), "over a sized, placed, shown raid mover")
T.check(T.said("Raid frames preview shown at the top left; move it in Edit Mode."), "a chat line says where it is")

---------------------------------------------------------------------------
-- The chat line once a session; it follows the Edit Mode place
---------------------------------------------------------------------------

widget:Click()
T.check(not widget:IsOn() and not P:IsShown(), "a second click turns it off")
W.printed = {}
widget:Click()
T.check(widget:IsOn() and P:IsVisible(), "and a third on again")
T.check(not T.said("Raid frames preview shown"), "the chat line only the first time a session")
widget:Click()
core.EditMode.Move("Group.raid", "BOTTOM", 0, 207)
T.eq(Preview.Where(), "at the bottom", "moved to the bottom: it says so")

_G.geterrorhandler = realHandler
T.done("raid_preview_shown")
