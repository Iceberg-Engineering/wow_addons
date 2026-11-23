-- Fettle_Options: the small panel shown next to a selected frame in Edit
-- Mode (scale, reset, undo, settings). The bridge itself is in the core
-- (Fettle/EditMode.lua); this loads the first time a frame is selected.

local _, ns = ...
local F = Fettle
local Kit = ns.Kit
local Edit = F.EditMode

local panel, current

local function build()
    panel = CreateFrame("Frame", "FettleEditPanel", UIParent)
    panel:SetSize(240, 168)
    panel:SetFrameStrata("DIALOG")
    panel:SetFrameLevel(50)
    panel:SetClampedToScreen(true)
    panel:EnableMouse(true)
    Kit.Fill(panel, "bg"):SetAllPoints()
    Kit.Border(panel, "line2")
    panel.title = Kit.Text(panel, "head", 13, "text")
    panel.title:SetPoint("TOPLEFT", 10, -8)
    panel.close = Kit.Button(panel, "×", function() Edit.Select(nil) end, { width = 24, plain = true })
    panel.close:SetPoint("TOPRIGHT", -2, -2)
    panel.scale = Kit.Slider(panel, "Scale", function()
        return select(4, Edit.Position(current.key))
    end, function(v)
        Edit.SetScale(current.key, v)
    end, { min = 0.5, max = 2, step = 0.05, format = "%.2f", width = 220 })
    panel.scale:SetPoint("TOPLEFT", 10, -32)
    panel.reset = Kit.Button(panel, "Reset position", function()
        Edit.Reset(current.key)
        panel.scale:Refresh()
    end)
    panel.reset:SetPoint("TOPLEFT", 10, -82)
    panel.undo = Kit.Button(panel, "Undo moves", function()
        Edit.Revert()
        panel.scale:Refresh()
    end, { tooltip = "Put every frame you moved since Edit Mode last opened or saved back where it was." })
    panel.undo:SetPoint("LEFT", panel.reset, "RIGHT", 8, 0)
    panel.settings = Kit.Button(panel, "Settings", function()
        F.OpenOptions(current.module)
    end)
    panel.settings:SetPoint("TOPLEFT", 10, -114)
    panel.hint = Kit.Text(panel, "body", 11, "muted")
    panel.hint:SetPoint("BOTTOMLEFT", 10, 8)
    panel.hint:SetText("Drag to move. Saved with Edit Mode.")
    F.bus.On("THEME_CHANGED", function() Kit.Restyle() end)
    F.bus.On("EDIT_MODE", function(_, on) if not on then panel:Hide() end end)
end

function F.ShowEditPanel(m)
    current = m
    if not panel then build() end
    panel.title:SetText(m.label)
    panel.scale:Refresh()
    panel.settings:SetShown(F.settingsPages[m.module] ~= nil)
    panel:ClearAllPoints()
    local o = m.overlay
    if o and (o:GetRight() or 0) + 250 < UIParent:GetWidth() then
        panel:SetPoint("TOPLEFT", o, "TOPRIGHT", 8, 0)
    else
        panel:SetPoint("TOPRIGHT", o or UIParent, o and "TOPLEFT" or "TOPRIGHT", -8, 0)
    end
    panel:Show()
end

function F.HideEditPanel()
    if panel then panel:Hide() end
end
