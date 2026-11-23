-- Fettle core: a small page in the game's AddOns settings list with one
-- button that opens Fettle's own settings window (which loads only then).

local _, ns = ...

ns.On("PLAYER_LOGIN", function()
    if not (Settings and Settings.RegisterCanvasLayoutCategory) then return end
    local panel = CreateFrame("Frame")
    local title = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 16, -16)
    title:SetText(ns.NAME)
    local note = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    note:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -8)
    note:SetText(ns.NAME .. " has its own settings window (also /fettle).")
    local button = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    button:SetSize(200, 26)
    button:SetPoint("TOPLEFT", note, "BOTTOMLEFT", 0, -12)
    button:SetText("Open " .. ns.NAME .. " settings")
    -- Our window opens above the game's settings (DIALOG strata), which
    -- stays open: closing it from addon code would skip its own save path.
    button:SetScript("OnClick", function() ns.Open() end)
    local category = Settings.RegisterCanvasLayoutCategory(panel, ns.NAME)
    Settings.RegisterAddOnCategory(category)
    ns.settingsCategory = category
end)
