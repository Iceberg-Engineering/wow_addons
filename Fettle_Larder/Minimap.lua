-- Larder minimap button: left-click opens the options window, right-click
-- prints the status. Drag it around the minimap edge. Hide it with
-- /larder minimap off or in the options window. No libraries needed.

local _, ns = ...

local ICON = "Interface\\AddOns\\" .. (...) .. "\\media\\logo"
local DEFAULT_ANGLE = 200 -- degrees, measured like the clock: 0 = right, 90 = top
local button

local function Settings()
    local db = ns.GetDB()
    db.minimap = db.minimap or {}
    return db.minimap
end

local function Place()
    local angle = math.rad(Settings().angle or DEFAULT_ANGLE)
    -- Sit on the edge of the minimap, whatever its size.
    local radius = (Minimap:GetWidth() / 2) + 5
    button:ClearAllPoints()
    button:SetPoint("CENTER", Minimap, "CENTER", math.cos(angle) * radius, math.sin(angle) * radius)
end

-- While dragging, follow the cursor around the minimap's centre.
local function OnDragUpdate()
    local mx, my = Minimap:GetCenter()
    local cx, cy = GetCursorPosition()
    local scale = Minimap:GetEffectiveScale()
    cx, cy = cx / scale, cy / scale
    Settings().angle = math.floor(math.deg(math.atan2(cy - my, cx - mx)) + 0.5) % 360
    Place()
end

local function Build()
    local b = CreateFrame("Button", "LarderMinimapButton", Minimap)
    b:SetSize(30, 30)
    b:SetFrameStrata("MEDIUM")
    b:SetFrameLevel(8)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:RegisterForDrag("LeftButton")
    -- The RaidSage look: a dark disc with a thin ring, like RaidSage Bridge.
    local UI = ns.UI
    local ring = UI.dot(b, 30, UI.LINE2, "BACKGROUND", 0)
    ring:SetPoint("CENTER")
    local back = UI.dot(b, 27, UI.BG, "BACKGROUND", 1)
    back:SetPoint("CENTER")
    b.ring = ring

    local icon = b:CreateTexture(nil, "ARTWORK")
    icon:SetTexture(ICON)
    icon:SetSize(20, 20)
    icon:SetPoint("CENTER")
    b.icon = icon

    b:SetScript("OnClick", function(_, mouse)
        if mouse == "RightButton" then
            ns.Slash("status")
        else
            ns.ToggleConfig()
        end
    end)
    b:SetScript("OnDragStart", function(self)
        self:SetScript("OnUpdate", OnDragUpdate)
        GameTooltip:Hide()
    end)
    b:SetScript("OnDragStop", function(self)
        self:SetScript("OnUpdate", nil)
    end)
    -- Hidden mid-drag: OnDragStop may never come, so stop following here.
    b:SetScript("OnHide", function(self)
        self:SetScript("OnUpdate", nil)
    end)
    b:SetScript("OnEnter", function(self)
        ring:SetVertexColor(UI.color(UI.ACCENT))
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:SetText("Larder")
        GameTooltip:AddLine("Left-click: options", 1, 1, 1)
        GameTooltip:AddLine("Right-click: show what each macro uses", 1, 1, 1)
        GameTooltip:AddLine("Drag to move. Hide with /larder minimap off.", 0.7, 0.7, 0.7, true)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function()
        ring:SetVertexColor(UI.color(UI.LINE2))
        GameTooltip:Hide()
    end)
    return b
end

-- Shows or hides the button to match the saved setting.
function ns.RefreshMinimap()
    if not (ns.GetDB and ns.GetDB()) or not Minimap then return end
    if Settings().hide then
        if button then button:Hide() end
        return
    end
    button = button or Build()
    Place()
    button:Show()
end

function ns.SetMinimapShown(shown)
    Settings().hide = not shown -- false, not nil: inside Fettle the default is hidden
    ns.RefreshMinimap()
    if ns.OnUpdated then ns.OnUpdated() end -- keep the options checkbox in step
end

ns.GetMinimapButton = function() return button end

-- At login; when switched on later in the session, Larder.lua's
-- ADDON_LOADED calls it once the settings are there.
local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:SetScript("OnEvent", function()
    ns.RefreshMinimap()
end)
