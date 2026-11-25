-- Fathom core: the minimap button and the addon compartment entry.
-- Left-click opens the settings, right-click opens the game's Edit Mode
-- (where Fathom's frames move). Drag the button around the minimap's edge.
-- Hide it in /fathom (General) or with /fathom minimap button off; the
-- addon compartment (the game's addon menu by the minimap) lists Fathom
-- while the Minimap part doesn't hide it. /fathom minimap opens the
-- Minimap page.
-- Account-wide: it's about your screen, not your character.

local _, ns = ...

local Minimap_ = {}
ns.MinimapButton = Minimap_

-- Fathom's logo: the porthole (media/logo.tga, 64x64, transparent outside the ring).
Minimap_.ICON = "Interface\\AddOns\\" .. (...) .. "\\media\\logo"
-- Degrees: 0 = right, 90 = top. Just below the middle of the left edge:
-- clear of the game's expansion button at the bottom left, and on
-- Fathom's square map of the frame rate, latency and durability lines
-- down its top left (Fathom_Minimap Info.lua: at 165 the button sat on
-- them) and of the drawer button and addon menu in its bottom left corner.
-- That clearance holds from the map's default size (180) up to its largest
-- (300), at the default text size, but not below about 160, where the
-- lines reach down to the button (tests/fathom/minimap_stats.lua).
Minimap_.DEFAULT_ANGLE = 185
local DEFAULT_ANGLE = Minimap_.DEFAULT_ANGLE
local button

local function settings()
    return ns.DB.account.minimap
end

local function place()
    local angle = math.rad(tonumber(settings().angle) or DEFAULT_ANGLE)
    local radius = (Minimap:GetWidth() or 140) / 2 + 5
    local x, y = math.cos(angle) * radius, math.sin(angle) * radius
    -- A square minimap (another addon, or Fathom's own later): follow the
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
        GameTooltip:AddLine("Drag to move. Hide it in the settings or with /fathom minimap button off.", 0.7, 0.7, 0.7, true)
    end
    GameTooltip:Show()
end

local function build()
    local Kit = ns.Kit
    local b = CreateFrame("Button", "FathomMinimapButton", Minimap)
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
    b.icon:SetSize(21, 21)
    b.icon:SetPoint("CENTER")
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

---------------------------------------------------------------------------
-- A way back (roadmap R4.3). Fathom's button sits on the game's Minimap
-- and the addon menu (AddonCompartmentFrame) in MinimapCluster, so hiding
-- the minimap or the addon menu (Fathom_Minimap) can take both away. Then
-- Fathom says, at that change, that /fathom and the game's AddOns settings
-- (AddOnsList.lua) still open it. Nothing new goes on screen, so a hidden
-- minimap stays hidden.
---------------------------------------------------------------------------

-- Set by Fathom_Minimap: a function returning mapHidden, menuHidden.
local cover
function Minimap_.SetCover(fn) cover = fn end

-- Can the player see Fathom's button, and Fathom in the addon menu? The
-- menu counts only while the game shows it (it can hide it itself).
function Minimap_.WaysBack()
    local mapHidden, menuHidden = false, false
    if cover then mapHidden, menuHidden = cover() end
    local shown = not settings().hide and not mapHidden
    local f = _G.AddonCompartmentFrame
    local menu = type(f) == "table" and type(f.IsShown) == "function" and f:IsShown() and not mapHidden
        and not menuHidden and true or false
    return shown, menu
end

-- Either way back.
function Minimap_.AnyWayBack()
    local shown, menu = Minimap_.WaysBack()
    return shown or menu
end

local function noWay()
    ns.Print(ns.L["{name}'s minimap button and the game's addon menu are hidden. /fathom opens the settings, as does Esc, then Options, AddOns, {name}."])
end

-- After a change that may have hidden the button or the addon menu: say
-- how to get back, only when a way back was there before (had, from
-- AnyWayBack before the change) and none is left, so a change that leaves
-- things as hidden as they were says nothing again. Returns true when it
-- spoke.
function Minimap_.SayWayBack(had)
    if not had or Minimap_.AnyWayBack() then return false end
    noWay()
    return true
end

-- After the button was asked back: say so when it still can't be seen
-- (the minimap is hidden) and nothing else is left.
function Minimap_.SayIfUnseen()
    if Minimap_.AnyWayBack() then return false end
    noWay()
    return true
end

-- After the button was hidden: where Fathom is still reached.
function Minimap_.SayHidden()
    local _, menu = Minimap_.WaysBack()
    if menu then
        ns.Print(ns.L["The game's addon menu by the minimap still lists {name}, and /fathom opens the settings."])
    else
        noWay()
    end
end

-- The addon compartment calls these by name (Fathom.toc).
function Fathom_OnAddonCompartmentClick(_, mouse) Minimap_.Click(mouse) end
function Fathom_OnAddonCompartmentEnter(_, frame) tooltip(frame, true) end
function Fathom_OnAddonCompartmentLeave() GameTooltip:Hide() end

-- /fathom minimap: the Minimap page (roadmap R4.3), or General while the
-- Minimap part is off (its switch and the button's are there).
local function openPage()
    if ns.settingsPages.Minimap then return ns.Open("Minimap") end
    ns.Open()
    -- Why there is no page: off, kept off, not installed or can't load.
    ns.Print(("%s: %s."):format(ns.Modules.byKey.Minimap.title, (ns.Modules.StatusText("Minimap"))))
end

-- /fathom minimap button [on|off]: Fathom's minimap button (no word
-- toggles it).
local function setButton(word)
    local had = Minimap_.AnyWayBack()
    if word == "on" or word == "show" then
        Minimap_.SetShown(true)
    elseif word == "off" or word == "hide" then
        Minimap_.SetShown(false)
    elseif word == "" then
        Minimap_.SetShown(not Minimap_.IsShown())
    else
        return ns.Usage("minimap")
    end
    if Minimap_.IsShown() then
        ns.Print(ns.L["Minimap button shown."])
        Minimap_.SayIfUnseen() -- on, but on a hidden minimap
    else
        ns.Print(ns.L["Minimap button hidden. /fathom minimap button on brings it back."])
        if had then Minimap_.SayHidden() end
    end
end

-- A bare on or off still sets the button: older versions told players to
-- type /fathom minimap on to get it back.
local OLD = { on = true, off = true, show = true, hide = true }
ns.AddCommand("minimap", "/fathom minimap [button on or off]",
    "open the Minimap settings, or show or hide {name}'s minimap button", function(arg)
    local words = ns.SplitWords((arg or ""):lower())
    if #words == 0 then return openPage() end
    if words[1] == "button" and #words <= 2 then return setButton(words[2] or "") end
    if #words == 1 and OLD[words[1]] then return setButton(words[1]) end
    return ns.Usage("minimap")
end)

ns.On("PLAYER_LOGIN", function() Minimap_.Refresh() end)
