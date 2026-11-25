-- A text outline for all of Fathom (Fonts and text > Fonts).
local T = dofile("tests/lib/wow.lua")
_G.Settings = {
    RegisterCanvasLayoutCategory = function(frame, name) return { frame = frame, name = name } end,
    RegisterAddOnCategory = function() end,
}
_G.GameTooltip = T.newObject("GameTooltip", "GameTooltip")
T.addon("Fathom_Options")
T.addon("Fathom_Units")
local F = T.loadAddon("Fathom", { modulesOn = true })
T.login()
local Th = F.Themes
local player = T.world.addons.Fathom_Units.ns.frames.player
local kitText = F.Kit.Text(CreateFrame("Frame"), "body", 12, "text")

-- None by default: the look without the setting.
T.eq(Th.OutlineSetting(), "none", "no outline by default")
T.eq(player.name.font[3], "OUTLINE", "unit frame names have their own outline")
T.eq(kitText.font[3], "", "window text without one")
local fs = CreateFrame("Frame"):CreateFontString()
Th.SetFont(fs, "body", 12)
T.eq(fs.font[3], "", "SetFont with no flags: none")
Th.SetFont(fs, "body", 12, "OUTLINE")
T.eq(fs.font[3], "OUTLINE", "flags of its own kept")

-- A change restyles everything at once.
local changed = 0
F.bus.On("THEME_CHANGED", function() changed = changed + 1 end)
T.check(Th.SetOutline("thick"), "an outline chosen")
T.eq(changed, 1, "everything restyles once")
T.eq(player.name.font[3], "THICKOUTLINE", "unit frame names thicken their own outline")
T.eq(kitText.font[3], "THICKOUTLINE", "window text outlined (kit restyle)")
Th.SetFont(fs, "body", 12)
T.eq(fs.font[3], "THICKOUTLINE", "SetFont passes the flags")
Th.SetFont(fs, "body", 12, "")
T.eq(fs.font[3], "THICKOUTLINE", "an empty flags string takes the outline too")
Th.SetFont(fs, "body", 12, "OUTLINE")
T.eq(fs.font[3], "THICKOUTLINE", "text asking for OUTLINE gets a thick one")
Th.SetFont(fs, "body", 12, "THICKOUTLINE")
T.eq(fs.font[3], "THICKOUTLINE", "a thick outline stays as it is")
Th.SetOutline("mono")
T.eq(kitText.font[3], "MONOCHROME", "monochrome")
T.eq(player.name.font[3], "OUTLINE, MONOCHROME", "monochrome added to an outline")
Th.SetFont(fs, "body", 12, "OUTLINE")
T.eq(fs.font[3], "OUTLINE, MONOCHROME", "SetFont adds MONOCHROME to the flags asked for")
Th.SetFont(fs, "body", 12, "monochrome, outline")
T.eq(fs.font[3], "MONOCHROME, OUTLINE", "and not twice")
Th.SetOutline("outline")
T.eq(kitText.font[3], "OUTLINE", "outline")
T.eq(player.name.font[3], "OUTLINE", "Outline leaves an outlined name as it is")
T.check(not Th.SetOutline("bold"), "an unknown outline is refused")
T.eq(Th.OutlineSetting(), "outline", "and changes nothing")
F.DB.account.outline = "bold" -- a hand-edited value
T.eq(Th.OutlineSetting(), "none", "an unknown saved value reads as none")
Th.SetOutline("none")
T.eq(kitText.font[3], "", "back to none: no outline")
T.eq(player.name.font[3], "OUTLINE", "and the names keep theirs")

-- In combat a change waits, then everything changes together.
T.enterCombat()
Th.SetOutline("thick")
T.eq(Th.OutlineSetting(), "thick", "saved at once")
T.eq(Th.Outline(), "none", "in use only after combat")
local host = F.hosts.Units
host:SetFont(fs, "body", 12)
T.eq(fs.font[3], "", "text set in combat keeps the outline in use")
T.leaveCombat()
T.eq(kitText.font[3], "THICKOUTLINE", "after combat: the new outline")
host:SetFont(fs, "body", 12)
T.eq(fs.font[3], "THICKOUTLINE", "host:SetFont passes it to frames in the world")
Th.SetOutline("none")

-- Edit Mode labels: set when shown, so a change made while hidden shows.
do
    local frame = CreateFrame("Frame", nil, UIParent)
    frame:SetSize(100, 20)
    F.hosts.Units:AddMovable(frame, "probe", { label = "Probe frame", point = "CENTER" })
    EventRegistry:TriggerEvent("EditMode.Enter")
    local overlay
    for _, child in ipairs(UIParent.children) do
        if child.label and child.label.text == "Probe frame" then overlay = child end
    end
    T.check(overlay and overlay:IsShown(), "an Edit Mode overlay")
    T.eq(overlay.label.font[3], "", "its label without an outline")
    EventRegistry:TriggerEvent("EditMode.Exit")
    T.check(not overlay:IsShown(), "hidden after Edit Mode")
    Th.SetOutline("thick")
    EventRegistry:TriggerEvent("EditMode.Enter")
    T.eq(overlay.label.font[3], "THICKOUTLINE", "reopened: the label has the outline chosen meanwhile")
    EventRegistry:TriggerEvent("EditMode.Exit")
    Th.SetOutline("none")
end

-- Dark text on an accent fill (primary buttons, a selected chip) never
-- gets the outline: a black outline buries its letters. Unselected, a chip
-- takes the outline again.
do
    local Kit = F.Kit
    local parent = CreateFrame("Frame")
    local Primary = Kit.Button(parent, "Save", function() end, { primary = true })
    local Plain = Kit.Button(parent, "Cancel", function() end)
    local primary = Kit.button(parent, "Open", function() end, true)
    local selected = false
    local chip = Kit.chip(parent, "General", function() return selected end, function(v) selected = v end)
    for _, o in ipairs({ { "outline", "OUTLINE" }, { "thick", "THICKOUTLINE" }, { "mono", "MONOCHROME" }, { "none", "" } }) do
        Th.SetOutline(o[1])
        T.eq(Primary.label.font[3], o[1] == "mono" and "MONOCHROME" or "", o[1] .. ": a primary button's label has no outline")
        T.eq(primary.label.font[3], o[1] == "mono" and "MONOCHROME" or "", o[1] .. ": nor a primary kit button's")
        T.eq(Plain.label.font[3], o[2], o[1] .. ": a plain button's label has the outline")
        T.eq(chip.label.font[3], o[2], o[1] .. ": an unselected chip has the outline")
    end
    Th.SetOutline("outline")
    chip.scripts.OnClick(chip)
    T.eq(selected, true, "the chip is selected")
    T.eq(chip.label.font[3], "", "selected (accent fill): no outline")
    -- A selection moved by other code (a chat tab picker): refresh follows it.
    selected = false
    chip.refresh()
    T.eq(chip.label.font[3], "OUTLINE", "unselected again: the outline is back")
    selected = true
    chip.refresh()
    F.Kit.Refont()
    T.eq(chip.label.font[3], "", "and stays off through a refont while selected")
    Th.SetOutline("thick")
    T.eq(chip.label.font[3], "", "and through a new outline")
    Th.SetOutline("none")
end

-- The settings page.
SlashCmdList.FATHOM("")
local Options = T.world.addons.Fathom_Options.ns.Options
Options.Show("text")
local entry
for _, e in ipairs(Options.pages.text.entries) do
    if e.label == "Text outline" then entry = e end
end
T.check(entry ~= nil, "a Text outline menu on the Fonts and text page")
local texts = {}
for _, ch in ipairs(entry.choices) do texts[#texts + 1] = ch.text end
T.eq(table.concat(texts, ", "), "None, Outline, Thick outline, Monochrome", "its choices")
T.eq(entry.get(), "none", "shows None")
entry.set("outline")
T.eq(Th.Outline(), "outline", "the page sets it")
T.eq(entry.get(), "outline", "and shows it")

-- Account-wide and kept; None isn't saved; damage repaired.
T.fire("PLAYER_LOGOUT")
T.saveVariables("FathomDB", "FathomCharDB")
local sv = T.world.sv
T.eq(sv.FathomDB.outline, "outline", "the outline is saved")
T.reset()
T.world.sv = sv
F = T.loadAddon("Fathom")
T.login()
T.eq(F.Themes.Outline(), "outline", "and used after a reload")
F.Themes.SetOutline("none")
T.fire("PLAYER_LOGOUT")
T.saveVariables("FathomDB", "FathomCharDB")
T.eq(T.world.sv.FathomDB.outline, nil, "None is not saved")
sv = T.world.sv
sv.FathomDB.outline = { 1 }
T.reset()
T.world.sv = sv
F = T.loadAddon("Fathom")
T.login()
T.eq(F.Themes.OutlineSetting(), "none", "a damaged value: none")
T.eq(rawget(F.DB.account, "outline"), nil, "and it is cleared")
T.done("outline")
