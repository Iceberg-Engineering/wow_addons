-- Tests for the Edit Mode bridge (roadmap 1.9).
local T = dofile("tests/lib/wow.lua")
_G.GameTooltip = T.newObject("GameTooltip", "GameTooltip")
T.addon("Fettle_Options")
T.world.layoutName = "Mine"
local F = T.loadAddon("Fettle")
local E = F.EditMode
local host = F.NewHost("Units", {})
local frame = CreateFrame("Frame", nil, UIParent)
frame:SetSize(200, 50)
host:AddMovable(frame, "player", { label = "Player", point = "CENTER", x = -300, y = -200 })
T.login()

local function pos(f)
    local p = f.points[#f.points]
    return p[1], p[4], p[5]
end
T.eq(select(2, pos(frame)), -300, "default position applied at login")
T.eq(E.ActiveLayoutKey(), "Mine", "layout key from Edit Mode")

-- Anchors: nearest of nine, offsets from that screen point.
T.eq(E.AnchorFor(10, 1000, 100, 50), "TOPLEFT", "top left corner")
local p, x, y = E.AnchorFor(10, 1000, 100, 50)
T.check(x == 10 and y == -30, "offsets from the corner")
p, x, y = E.AnchorFor(910, 515, 100, 50)
T.check(p == "CENTER" and x == 0 and y == 0, "centre")
p, x, y = E.AnchorFor(1800, 10, 100, 50)
T.check(p == "BOTTOMRIGHT" and x == -20 and y == 10, "bottom right")

-- Entering Edit Mode shows overlays; dragging moves the frame at once.
EventRegistry:TriggerEvent("EditMode.Enter")
local m = E.Position and select(1, E.Position("Units.player"))
T.check(m ~= nil, "position known")
local overlay
for _, child in ipairs(UIParent.children) do
    if child.label and child.label.text == "Player" then overlay = child end
end
T.check(overlay and overlay:IsShown(), "overlay shown in Edit Mode")
overlay.scripts.OnDragStart(overlay)
overlay.left, overlay.bottom = 5, 1025 -- dropped near the top-left corner
overlay.scripts.OnDragStop(overlay)
p, x, y = pos(frame)
T.check(p == "TOPLEFT" and x == 0 and y == 0, "snapped to the screen corner")
T.check(rawget(FettleDB.layouts, "Mine") == nil or rawget(FettleDB.layouts.Mine, "Units.player") == nil, "pending until saved")

-- The outline follows the frame's size while it shows (the party frames
-- turned from a column to a row in Edit Mode).
frame:SetSize(400, 30)
T.eq(overlay.width, 400, "outline follows a new width")
T.eq(overlay.height, 30, "outline follows a new height")
frame:SetSize(200, 50)
T.eq(overlay.width, 200, "outline follows back")

-- Selecting loads the panel from Fettle_Options.
overlay.scripts.OnMouseDown(overlay)
T.check(T.world.loaded.Fettle_Options, "panel loads Fettle_Options")
T.check(_G.FettleEditPanel:IsShown(), "panel shown")
_G.FettleEditPanel.scale.slider.scripts.OnValueChanged(_G.FettleEditPanel.scale.slider, 1.5)
T.eq(frame.scale, 1.5, "scale applied")

-- Undo throws away moves since Edit Mode opened.
E.Revert()
T.eq(select(2, pos(frame)), -300, "undo puts the frame back")
T.eq(frame.scale, 1, "undo resets scale")

-- Save writes into the active layout.
overlay.scripts.OnDragStart(overlay)
overlay.left, overlay.bottom = 5, 1025
overlay.scripts.OnDragStop(overlay)
EventRegistry:TriggerEvent("EditMode.SavedLayouts")
T.eq(FettleDB.layouts.Mine["Units.player"][1], "TOPLEFT", "saved in the layout")

-- Combat locks overlays.
T.enterCombat()
T.eq(overlay.mouse, false, "overlay locked in combat")
T.check(overlay.label.text:find("locked in combat", 1, true), "says locked")
overlay.scripts.OnDragStart(overlay)
T.check(not overlay.moving, "no dragging in combat")
T.leaveCombat()
T.eq(overlay.mouse, true, "unlocked after combat")

-- Exiting keeps a move made after the last save and hides overlays.
overlay.scripts.OnDragStart(overlay)
overlay.left, overlay.bottom = 1700, 10
overlay.scripts.OnDragStop(overlay)
EventRegistry:TriggerEvent("EditMode.Exit")
T.check(not overlay:IsShown(), "overlays hidden on exit")
T.eq(FettleDB.layouts.Mine["Units.player"][1], "BOTTOMRIGHT", "move kept on exit")
T.check(not _G.FettleEditPanel:IsShown(), "panel hidden on exit")

-- A new layout starts from the previous one's positions; switching back
-- restores each layout's own.
T.world.layoutName = "Healer"
T.fire("EDIT_MODE_LAYOUTS_UPDATED")
T.advance(0.01)
T.eq(E.ActiveLayoutKey(), "Healer", "layout switched")
T.eq(FettleDB.layouts.Healer["Units.player"][1], "BOTTOMRIGHT", "new layout copies the previous")
FettleDB.layouts.Healer["Units.player"] = { "CENTER", 1, 2, 1 }
T.world.layoutName = "Mine"
T.fire("EDIT_MODE_LAYOUTS_UPDATED")
T.advance(0.01)
T.eq(select(1, pos(frame)), "BOTTOMRIGHT", "back to Mine's position")
T.world.layoutName = "Healer"
T.fire("PLAYER_SPECIALIZATION_CHANGED", "player")
T.advance(0.01)
T.eq(select(2, pos(frame)), 1, "spec change follows the layout")

-- Presets get their own key.
T.world.layoutName, T.world.layoutPreset = "Modern", true
_G.Enum.EditModeLayoutType = { Preset = 0, Account = 1, Character = 2 }
T.eq(E.ActiveLayoutKey(), "preset:Modern", "preset layouts prefixed")
T.world.layoutPreset = nil

-- Moving in combat (a layout switch) waits.
T.enterCombat()
T.world.layoutName = "Mine"
T.fire("EDIT_MODE_LAYOUTS_UPDATED")
T.advance(0.01)
T.eq(select(1, pos(frame)), "CENTER", "no repositioning in combat")
T.leaveCombat()
T.eq(select(1, pos(frame)), "BOTTOMRIGHT", "repositioned after combat")

-- Reset puts the default back; saving the default stores nothing.
EventRegistry:TriggerEvent("EditMode.Enter")
E.Reset("Units.player")
EventRegistry:TriggerEvent("EditMode.SavedLayouts")
T.check(rawget(FettleDB.layouts.Mine, "Units.player") == nil, "default position not stored")
EventRegistry:TriggerEvent("EditMode.Exit")

-- Moves made in Edit Mode stay with the layout they were made in when the
-- layout changes while Edit Mode is open.
T.world.layoutName = "Mine"
T.fire("EDIT_MODE_LAYOUTS_UPDATED"); T.advance(0.01)
EventRegistry:TriggerEvent("EditMode.Enter")
E.Move("Units.player", "TOPLEFT", 40, -40)
T.world.layoutName = "Healer"
T.fire("EDIT_MODE_LAYOUTS_UPDATED"); T.advance(0.01)
T.eq(FettleDB.layouts.Mine["Units.player"][2], 40, "pending move saved into the old layout")
T.check(FettleDB.layouts.Healer["Units.player"][2] ~= 40, "not into the new one")
T.check(not E.HasPending(), "nothing pending after the switch")

-- Blizzard's Revert All Changes undoes Fettle moves too.
E.Move("Units.player", "TOPLEFT", 77, -77)
EditModeManagerFrame.RevertAllChangesButton.scripts.OnClick(EditModeManagerFrame.RevertAllChangesButton)
T.check(not E.HasPending(), "revert button drops pending moves")
T.check(select(2, pos(frame)) ~= 77, "frame back where it was")

-- Edit Mode window hidden while locked: overlays hide and come back.
EditModeManagerFrame.scripts.OnHide(EditModeManagerFrame)
T.check(not overlay:IsShown(), "overlay hidden with the Edit Mode window")
EditModeManagerFrame.scripts.OnShow(EditModeManagerFrame)
T.check(overlay:IsShown(), "overlay back with the window")
EventRegistry:TriggerEvent("EditMode.Exit")

-- Character layouts carry the character.
T.world.layoutCharacter = true
T.check(E.ActiveLayoutKey():find("^char:") ~= nil, "character layouts prefixed")
T.world.layoutCharacter = nil

-- Scale is clamped and rounded.
T.eq(E.ClampScale(3), 2, "scale clamped")
T.eq(E.ClampScale(1.234), 1.23, "scale rounded")

-- No layout info yet: no key, nothing stored under a made-up name.
local saved = EditModeManagerFrame.GetActiveLayoutInfo
EditModeManagerFrame.GetActiveLayoutInfo = function() return nil end
T.eq(E.ActiveLayoutKey(), nil, "no key before Blizzard loads layouts")
E.Refresh()
T.check(rawget(FettleDB.layouts, "Default") == nil, "no Default layout invented")
EditModeManagerFrame.GetActiveLayoutInfo = saved

T.check(not pcall(host.AddMovable, host, frame, "player"), "duplicate key refused")
T.done("editmode")
