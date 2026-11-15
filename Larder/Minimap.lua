-- Larder minimap button: left-click opens the options window, right-click
-- prints the status. Drag it around the minimap edge. Hide it with
-- /larder minimap off or in the options window. No libraries needed.

local _, ns = ...

local ICON = "Interface\\AddOns\\Larder\\media\\logo"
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
    b:SetSize(31, 31)
    b:SetFrameStrata("MEDIUM")
    b:SetFrameLevel(8)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:RegisterForDrag("LeftButton")
    b:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

    local background = b:CreateTexture(nil, "BACKGROUND")
    background:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
    background:SetSize(20, 20)
    background:SetPoint("TOPLEFT", b, "TOPLEFT", 7, -5)

    local icon = b:CreateTexture(nil, "ARTWORK")
    icon:SetTexture(ICON)
    icon:SetSize(17, 17)
    icon:SetPoint("TOPLEFT", b, "TOPLEFT", 7, -6)
    icon:SetTexCoord(0.05, 0.95, 0.05, 0.95) -- trim the empty margin so the shelves fill the ring
    b.icon = icon

    local border = b:CreateTexture(nil, "OVERLAY")
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    border:SetSize(53, 53)
    border:SetPoint("TOPLEFT", b, "TOPLEFT", 0, 0)

    b:SetScript("OnClick", function(_, mouse)
        if mouse == "RightButton" then
            SlashCmdList.LARDER("status")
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
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:SetText("Larder")
        GameTooltip:AddLine("Left-click: options", 1, 1, 1)
        GameTooltip:AddLine("Right-click: show what each macro uses", 1, 1, 1)
        GameTooltip:AddLine("Drag to move. Hide with /larder minimap off.", 0.7, 0.7, 0.7, true)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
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
    Settings().hide = not shown or nil
    ns.RefreshMinimap()
    if ns.OnUpdated then ns.OnUpdated() end -- keep the options checkbox in step
end

ns.GetMinimapButton = function() return button end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:SetScript("OnEvent", function()
    ns.RefreshMinimap()
end)
