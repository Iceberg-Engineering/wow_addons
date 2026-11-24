-- Fettle core: the minimap button. Left-click opens or closes the settings
-- window; drag it around the minimap edge. Hidden with /fettle minimap off
-- or on the General settings page. Account-wide (DB.account.minimap). No
-- libraries; the same approach as Larder's button.

local _, ns = ...

local DOT = "Interface\\AddOns\\" .. ns.ADDON .. "\\media\\dot"
local DEFAULT_ANGLE = 235 -- fallback; the default lives in DB.ACCOUNT (0 = right, 90 = top)
local MB = {}
ns.MinimapButton = MB

local button

local function settings()
    return ns.DB.account.minimap
end

local function place()
    local angle = math.rad(settings().angle or DEFAULT_ANGLE)
    -- On the edge of the minimap, whatever its size.
    local radius = (Minimap:GetWidth() / 2) + 5
    button:ClearAllPoints()
    button:SetPoint("CENTER", Minimap, "CENTER", math.cos(angle) * radius, math.sin(angle) * radius)
end

-- While dragging, follow the cursor around the minimap's centre.
local function onDragUpdate()
    local mx, my = Minimap:GetCenter()
    local cx, cy = GetCursorPosition()
    local scale = Minimap:GetEffectiveScale()
    cx, cy = cx / scale, cy / scale
    settings().angle = math.floor(math.deg(math.atan2(cy - my, cx - mx)) + 0.5) % 360
    place()
end

local function color(token)
    return ns.Kit.color(token)
end

local function restyle()
    if not button then return end
    button.ring:SetVertexColor(color(button.hover and "accent" or "line2"))
    button.back:SetVertexColor(color("bg"))
    button.letter:SetTextColor(color("accent"))
    ns.Themes.SetFont(button.letter, "head", 16)
end

local function dot(parent, size, layer, sub)
    local t = parent:CreateTexture(nil, layer, nil, sub)
    t:SetTexture(DOT)
    t:SetSize(size, size)
    t:SetPoint("CENTER")
    return t
end

local function toggleOptions()
    if ns.ToggleOptions then
        ns.ToggleOptions()
    else
        ns.Open()
    end
end

local function build()
    local b = CreateFrame("Button", "FettleMinimapButton", Minimap)
    b:SetSize(30, 30)
    b:SetFrameStrata("MEDIUM")
    b:SetFrameLevel(8)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:RegisterForDrag("LeftButton")
    b.ring = dot(b, 30, "BACKGROUND", 0)
    b.back = dot(b, 27, "BACKGROUND", 1)
    b.letter = b:CreateFontString(nil, "OVERLAY")
    b.letter:SetPoint("CENTER", 0, 0)
    b.letter:SetText("F")

    b:SetScript("OnClick", function() toggleOptions() end)
    b:SetScript("OnDragStart", function(self)
        self:SetScript("OnUpdate", onDragUpdate)
        GameTooltip:Hide()
    end)
    b:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
    -- Hidden mid-drag: OnDragStop may never come, so stop following here.
    b:SetScript("OnHide", function(self) self:SetScript("OnUpdate", nil) end)
    b:SetScript("OnEnter", function(self)
        self.hover = true
        restyle()
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:SetText(ns.NAME)
        GameTooltip:AddLine("Click: settings", 1, 1, 1)
        GameTooltip:AddLine("Drag to move. Hide with /fettle minimap off.", 0.7, 0.7, 0.7, true)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function(self)
        self.hover = nil
        restyle()
        GameTooltip:Hide()
    end)
    button = b
    restyle()
    return b
end

-- Shows or hides the button to match the saved setting.
function MB.Refresh()
    if not (ns.DB.account and Minimap) then return end
    if settings().hide then
        if button then button:Hide() end
        return
    end
    if not button then build() end
    place()
    button:Show()
end

function MB.IsShown()
    return not (ns.DB.account and settings().hide)
end

function MB.SetShown(shown)
    settings().hide = not shown
    MB.Refresh()
end

function MB.Get()
    return button
end

ns.On("PLAYER_LOGIN", function() MB.Refresh() end)
ns.bus.On("THEME_CHANGED", function() restyle() end)

-- /fettle minimap on|off
ns.commands = ns.commands or {}
ns.commands.minimap = function(arg)
    arg = strtrim(arg or ""):lower()
    if arg == "on" or arg == "off" then
        MB.SetShown(arg == "on")
        ns.Print("minimap button " .. (arg == "on" and "shown." or "hidden."))
    else
        ns.Print("/fettle minimap on or off.")
    end
end
