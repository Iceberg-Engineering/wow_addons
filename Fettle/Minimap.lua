-- Fettle core: the minimap button and the addon compartment entry.
-- Left-click opens the settings, right-click opens the game's Edit Mode
-- (where Fettle's frames move). Drag the button around the minimap's edge.
-- Hide it in /fettle (General) or with /fettle minimap off; the addon
-- compartment (the game's addon menu by the minimap) always lists Fettle.
-- Account-wide: it's about your screen, not your character.

local _, ns = ...

local Minimap_ = {}
ns.MinimapButton = Minimap_

-- Until Fettle has its own logo (it is a working name, R1.15), a game icon.
Minimap_.ICON = "Interface\\Icons\\Trade_Engineering"
-- Degrees: 0 = right, 90 = top. Left of centre, clear of the game's
-- expansion button at the bottom left and Larder's old spot (200).
Minimap_.DEFAULT_ANGLE = 165
local DEFAULT_ANGLE = Minimap_.DEFAULT_ANGLE
local button

local function settings()
    return ns.DB.account.minimap
end

local function place()
    local angle = math.rad(tonumber(settings().angle) or DEFAULT_ANGLE)
    local radius = (Minimap:GetWidth() or 140) / 2 + 5
    local x, y = math.cos(angle) * radius, math.sin(angle) * radius
    -- A square minimap (another addon, or Fettle's own later): follow the
    -- square's edge instead of floating off its corners.
    local shape = GetMinimapShape and GetMinimapShape()
    if shape == "SQUARE" then
        local d = radius * math.sqrt(2)
        x = math.max(-radius, math.min(radius, math.cos(angle) * d))
        y = math.max(-radius, math.min(radius, math.sin(angle) * d))
    end
    button:ClearAllPoints()
    button:SetPoint("CENTER", Minimap, "CENTER", x, y)
end

local function follow()
    local mx, my = Minimap:GetCenter()
    local cx, cy = GetCursorPosition()
    local scale = Minimap:GetEffectiveScale()
    if not (mx and cx and scale and scale > 0) then return end
    cx, cy = cx / scale, cy / scale
    settings().angle = math.floor(math.deg(math.atan2(cy - my, cx - mx)) + 0.5) % 360
    place()
end

local function openEditMode()
    if InCombatLockdown() then
        ns.Print("Edit Mode opens after combat.")
        return
    end
    local em = EditModeManagerFrame
    if not (em and ShowUIPanel) then return end
    -- As the game menu's own button: some characters can't use Edit Mode yet.
    if em.CanEnterEditMode and em:CanEnterEditMode() == false then
        ns.Print("Edit Mode isn't available right now.")
        return
    end
    ShowUIPanel(em)
end

-- What a click does: left settings (again closes them), right Edit Mode.
function Minimap_.Click(mouse)
    if mouse == "RightButton" then return openEditMode() end
    if ns.ToggleOptions then return ns.ToggleOptions() end
    ns.Open()
end

-- inMenu: the game's addon menu, where dragging and hiding don't apply.
local function tooltip(owner, inMenu)
    GameTooltip:SetOwner(owner, "ANCHOR_LEFT")
    GameTooltip:SetText(ns.NAME)
    GameTooltip:AddLine("Left-click: settings", 1, 1, 1)
    GameTooltip:AddLine("Right-click: Edit Mode (move frames)", 1, 1, 1)
    if not inMenu then
        GameTooltip:AddLine("Drag to move. Hide it in the settings or with /fettle minimap off.", 0.7, 0.7, 0.7, true)
    end
    GameTooltip:Show()
end

local function build()
    local Kit = ns.Kit
    local b = CreateFrame("Button", "FettleMinimapButton", Minimap)
    b:SetSize(31, 31)
    b:SetFrameStrata("MEDIUM")
    b:SetFrameLevel(8)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:RegisterForDrag("LeftButton")
    local WHITE_DISC = "Interface\\CharacterFrame\\TempPortraitAlphaMask"
    b.ring = Kit.dot(b, WHITE_DISC, 31, "line2", "BACKGROUND", 0)
    b.ring:SetPoint("CENTER")
    b.back = Kit.dot(b, WHITE_DISC, 27, "bg", "BACKGROUND", 1)
    b.back:SetPoint("CENTER")
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetTexture(Minimap_.ICON)
    b.icon:SetSize(19, 19)
    b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92) -- trim the icon's own border
    b.icon:SetPoint("CENTER")
    if b.icon.SetMask then b.icon:SetMask(WHITE_DISC) end
    b:SetScript("OnClick", function(_, mouse) Minimap_.Click(mouse) end)
    b:SetScript("OnDragStart", function(self)
        self:SetScript("OnUpdate", follow)
        GameTooltip:Hide()
    end)
    b:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
    -- Hidden mid-drag: OnDragStop may never come.
    b:SetScript("OnHide", function(self) self:SetScript("OnUpdate", nil) end)
    b:SetScript("OnEnter", function(self)
        self.ring:SetVertexColor(Kit.color("accent"))
        tooltip(self)
    end)
    b:SetScript("OnLeave", function(self)
        self.ring:SetVertexColor(Kit.color("line2"))
        GameTooltip:Hide()
    end)
    return b
end

-- Show or hide the button to match the setting.
function Minimap_.Refresh()
    if not Minimap then return end
    if settings().hide then
        if button then button:Hide() end
        return
    end
    button = button or build()
    place()
    button:Show()
end

function Minimap_.SetShown(shown)
    settings().hide = not shown
    Minimap_.Refresh()
end

function Minimap_.IsShown()
    return not settings().hide
end

function Minimap_.Button() return button end

-- The addon compartment calls these by name (Fettle.toc).
function Fettle_OnAddonCompartmentClick(_, mouse) Minimap_.Click(mouse) end
function Fettle_OnAddonCompartmentEnter(_, frame) tooltip(frame, true) end
function Fettle_OnAddonCompartmentLeave() GameTooltip:Hide() end

-- /fettle minimap [on|off]
ns.AddCommand("minimap", "/fettle minimap on or off", "show or hide the minimap button", function(arg)
    arg = (arg or ""):lower()
    if arg == "on" or arg == "show" then
        Minimap_.SetShown(true)
    elseif arg == "off" or arg == "hide" then
        Minimap_.SetShown(false)
    elseif arg ~= "" then
        return ns.Usage("minimap")
    else
        Minimap_.SetShown(not Minimap_.IsShown())
    end
    ns.Print(Minimap_.IsShown() and "Minimap button shown." or "Minimap button hidden. /fettle minimap on brings it back; the game's addon menu by the minimap still lists Fettle.")
end)

ns.On("PLAYER_LOGIN", function() Minimap_.Refresh() end)
