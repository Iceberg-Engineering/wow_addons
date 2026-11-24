-- Fathom_Minimap: the addon button drawer. Addon buttons made with
-- LibDBIcon (children of the Minimap named "LibDBIcon10_...") move into a
-- pop-out drawer that opens from a small button on the map. Only other
-- addons' buttons are moved, only out of combat, and each one can be kept
-- on the minimap instead (the "keep" setting). The game's own frames are
-- never collected or reparented. The game's addon menu (the addon
-- compartment) can sit next to the drawer button: it is anchored there,
-- never reparented (ns.Anchor).

local _, ns = ...
local host = ns.host
local L = ns.L
local Kit = host:Kit()

local Drawer = {}
ns.Drawer = Drawer

local PREFIX = "LibDBIcon10_"
local SLOT, PAD = 32, 6
Drawer.PREFIX = PREFIX

local overlay = ns.Info.overlay

-- The button on the map that opens the drawer.
local toggle = CreateFrame("Button", "FathomMinimapDrawerButton", overlay)
toggle:SetSize(18, 18)
toggle:SetPoint("BOTTOMLEFT", overlay, "BOTTOMLEFT", 4, 4)
toggle.bg = Kit.Fill(toggle, "bg", "BACKGROUND", 0.8)
toggle.bg:SetAllPoints()
toggle.edge = Kit.Border(toggle, "line2")
toggle.text = toggle:CreateFontString(nil, "OVERLAY")
toggle.text:SetPoint("CENTER", 0, 0)
Drawer.toggle = toggle

-- The drawer itself. On UIParent, above the map; kept on screen.
local panel = CreateFrame("Frame", "FathomMinimapDrawer", UIParent)
panel:SetFrameStrata("HIGH")
panel:SetClampedToScreen(true)
panel:SetSize(SLOT + PAD * 2, SLOT + PAD * 2)
panel.bg = Kit.Fill(panel, "bg", "BACKGROUND", 0.95)
panel.bg:SetAllPoints()
panel.edge = Kit.Border(panel, "line2")
panel.empty = panel:CreateFontString(nil, "OVERLAY")
panel.empty:SetPoint("CENTER")
panel:Hide()
Drawer.panel = panel

local held = {}  -- [button] = { parent, points, strata, level }
local hooked = {} -- [button] = true once its hooks are in
local laying = false

local function db() return host:GetDB().drawer end

local function isAddonButton(f)
    local ok, name = pcall(f.GetName, f)
    return ok and type(name) == "string" and name:sub(1, #PREFIX) == PREFIX, name
end

-- Buttons in the drawer, by name.
local function sorted()
    local list = {}
    for b in pairs(held) do list[#list + 1] = b end
    table.sort(list, function(a, b) return (a:GetName() or "") < (b:GetName() or "") end)
    return list
end

-- Lay the drawer out (out of combat): a grid of the buttons that are
-- shown, perRow wide.
function Drawer.Layout()
    laying = true
    local perRow = math.max(1, math.floor(tonumber(db().perRow) or 4))
    local n = 0
    for _, b in ipairs(sorted()) do
        if b:IsShown() then
            local col, row = n % perRow, math.floor(n / perRow)
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", panel, "TOPLEFT", PAD + col * SLOT, -(PAD + row * SLOT))
            n = n + 1
        end
    end
    laying = false
    local cols = math.max(1, math.min(n, perRow))
    local rows = math.max(1, math.ceil(n / perRow))
    -- Empty: wide enough to say so.
    panel:SetSize(n == 0 and math.ceil(160 * host:FrameTextScale()) or (cols * SLOT + PAD * 2), rows * SLOT + PAD * 2)
    panel.empty:SetShown(n == 0)
    Drawer.Place()
end

-- Where the drawer opens: away from the screen edge the map is near.
function Drawer.Place()
    panel:ClearAllPoints()
    local x = overlay:GetCenter()
    local width = UIParent:GetWidth() or 0
    if x and width > 0 and x > width / 2 then
        panel:SetPoint("TOPRIGHT", toggle, "TOPLEFT", -4, 0)
    else
        panel:SetPoint("TOPLEFT", toggle, "TOPRIGHT", 4, 0)
    end
    Drawer.UpdateToggle()
end

local function queueLayout()
    host:RunOutOfCombat(Drawer.Layout, "drawer.layout")
end

local function collect(b)
    if held[b] then return end
    local points = {}
    for i = 1, (b:GetNumPoints() or 0) do points[i] = { b:GetPoint(i) } end
    held[b] = { parent = b:GetParent(), points = points, strata = b:GetFrameStrata(), level = b:GetFrameLevel() }
    if not hooked[b] then
        hooked[b] = true
        -- LibDBIcon places its buttons again (a drag, a shape change, a
        -- refresh): keep them in their slot.
        hooksecurefunc(b, "SetPoint", function()
            if held[b] and not laying then queueLayout() end
        end)
        hooksecurefunc(b, "Show", function() if held[b] then queueLayout() end end)
        hooksecurefunc(b, "Hide", function() if held[b] then queueLayout() end end)
    end
    b:SetParent(panel)
    b:SetFrameStrata("HIGH")
    b:SetFrameLevel((panel:GetFrameLevel() or 1) + 2)
end

local function release(b)
    local info = held[b]
    if not info then return end
    held[b] = nil
    b:SetParent(info.parent or Minimap)
    if info.strata then b:SetFrameStrata(info.strata) end
    if info.level then b:SetFrameLevel(info.level) end
    b:ClearAllPoints()
    for _, p in ipairs(info.points) do b:SetPoint(unpack(p)) end
    -- Let LibDBIcon place it for the minimap's shape, when it is there.
    local lib = LibStub and LibStub("LibDBIcon-1.0", true)
    local name = b:GetName()
    if lib and lib.Refresh and name then pcall(lib.Refresh, lib, name:sub(#PREFIX + 1)) end
end

-- Gather the addon buttons on the minimap (and give back the ones the
-- player keeps there, or all of them with the drawer off). Out of combat.
function Drawer.Scan()
    host:RunOutOfCombat(function()
        local s = db()
        local on = s.enabled
        for b in pairs(held) do
            if not on or s.keep[b:GetName() or ""] then release(b) end
        end
        if on then
            for _, f in ipairs({ Minimap:GetChildren() }) do
                local mine, name = isAddonButton(f)
                if mine and not held[f] and not s.keep[name] then collect(f) end
            end
        end
        Drawer.Layout()
    end, "drawer.scan")
end

-- Scan a moment after addons load (they make their buttons as they load).
local pending = false
function Drawer.ScanSoon()
    if pending then return end
    pending = true
    C_Timer.After(1, function()
        pending = false
        Drawer.Scan()
    end)
end

-- The minimap changed shape: LibDBIcon places the buttons still on the
-- minimap (kept, or the drawer off) for the new shape.
function Drawer.ShapeChanged()
    local lib = LibStub and LibStub("LibDBIcon-1.0", true)
    if not (lib and lib.Refresh) then return end
    for _, f in ipairs({ Minimap:GetChildren() }) do
        local mine, name = isAddonButton(f)
        if mine and not held[f] then pcall(lib.Refresh, lib, name:sub(#PREFIX + 1)) end
    end
end

function Drawer.Count()
    local n = 0
    for _ in pairs(held) do n = n + 1 end
    return n
end

function Drawer.Held(b) return held[b] ~= nil end

-- Names for the settings page: buttons in the drawer, and ones kept out.
local function pretty(name) return (name:gsub("^" .. PREFIX, "")) end
Drawer.Pretty = pretty

function Drawer.InDrawer()
    local out = {}
    for _, b in ipairs(sorted()) do out[#out + 1] = b:GetName() end
    return out
end

function Drawer.Kept()
    local out = {}
    for name, keep in pairs(db().keep) do
        if keep == true then out[#out + 1] = name end
    end
    table.sort(out)
    return out
end

-- Keep a button on the minimap (true) or put it in the drawer (false).
function Drawer.Keep(name, keep)
    if type(name) ~= "string" or name == "" then return end
    db().keep[name] = keep and true or nil
    Drawer.Scan()
end

function Drawer.UpdateToggle()
    local s = db()
    local n = Drawer.Count()
    toggle.text:SetText(n > 0 and tostring(n) or "+")
    toggle:SetShown(s.enabled)
    if not s.enabled and panel:IsShown() then panel:Hide() end
end

function Drawer.Toggle()
    if panel:IsShown() then
        panel:Hide()
        return
    end
    -- Opening is a good moment to look for buttons made since (after
    -- combat, if it is on).
    Drawer.Scan()
    Drawer.Place()
    panel:Show()
end

toggle:RegisterForClicks("LeftButtonUp")
toggle:SetScript("OnClick", function() Drawer.Toggle() end)
toggle:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:SetText(L["Addon buttons"])
    GameTooltip:AddLine(L["Click to open or close the drawer."], 1, 1, 1, true)
    GameTooltip:AddLine(L["To keep a button on the minimap, pick it on the Minimap page in /fathom."], 0.7, 0.7, 0.7, true)
    GameTooltip:Show()
end)
toggle:SetScript("OnLeave", function() GameTooltip:Hide() end)
overlay:HookScript("OnHide", function() panel:Hide() end)

---------------------------------------------------------------------------
-- The game's addon menu next to the drawer button
---------------------------------------------------------------------------

local function compartment() return ns.Resolve("AddonCompartmentFrame") end

local function placeCompartment(f)
    f:ClearAllPoints()
    f:SetPoint("BOTTOMLEFT", toggle, "TOPLEFT", 0, 4)
end

-- Fathom's addon menu: the game's, moved next to the drawer button.
function Drawer.ApplyCompartment(fathom)
    local f = compartment()
    if not f then return end
    if fathom then
        ns.Anchor.Take(f, "compartment", placeCompartment)
    else
        ns.Anchor.Give(f)
    end
end

-- The text follows the account's frame text size all the way (R4.4), and
-- the button and the empty drawer grow with it.
function Drawer.Style()
    local scale = host:FrameTextScale()
    toggle:SetSize(math.ceil(18 * scale), math.ceil(18 * scale))
    host:SetFont(toggle.text, "bodyBold", 10, "")
    toggle.text:SetTextColor(host:Color("text"))
    host:SetFont(panel.empty, "body", 10, "")
    panel.empty:SetTextColor(host:Color("muted"))
    panel.empty:SetText(L["No addon buttons yet."])
end

function Drawer.Apply(dbAll)
    Drawer.Style()
    Drawer.ApplyCompartment(dbAll.compartment.enabled)
    Drawer.UpdateToggle()
    Drawer.Scan()
end
