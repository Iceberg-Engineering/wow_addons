-- Fettle core: the Edit Mode bridge (docs/fettle/DESIGN.md, "Edit Mode
-- bridge").
--
-- Fettle frames are not Blizzard Edit Mode systems (registering them
-- taints the Edit Mode manager). The bridge only follows Edit Mode's state:
--
--   EditMode.Enter         show a draggable overlay on every Fettle frame
--   drag                   move the frame at once; the move is pending
--   EditMode.SavedLayouts  write pending moves into the active layout
--   EditMode.Exit          write them too; "Undo moves" in Fettle's panel
--                          throws them away
--
-- Why moves are kept on exit instead of mirroring Blizzard's revert: the
-- only way to make Blizzard's Save button and unsaved-changes prompt cover
-- our moves is to set state on EditModeManagerFrame, which taints it.
-- Blizzard calls RevertAllChanges on every exit, so a revert can't be told
-- apart from a plain close either.
--
-- Positions belong to Blizzard's active Edit Mode layout, not to the
-- profile: FettleDB.layouts[<layout>][<frame key>] = { point, x, y, scale }.
-- A layout seen for the first time starts from the previous one's
-- positions. Nothing here runs per frame except while a drag is held.
--
-- Modules call host:AddMovable(frame, key, { label, point, x, y, scale }).

local _, ns = ...

local Edit = {}
ns.EditMode = Edit

local movables, order = {}, {} -- [key] = { frame, label, default, module, overlay }
local pending = {}              -- [key] = position not saved yet
local layoutKey                 -- the active layout's storage key
local active = false            -- Edit Mode open
local SNAP = 8

local function copy(p)
    return p and { p[1], p[2], p[3], p[4] } or nil
end

---------------------------------------------------------------------------
-- Layouts
---------------------------------------------------------------------------

-- The active Edit Mode layout as a storage key. Presets are prefixed so a
-- player's layout called "Modern" never shares positions with the preset.
function Edit.ActiveLayoutKey()
    local info = EditModeManagerFrame and EditModeManagerFrame.GetActiveLayoutInfo
        and EditModeManagerFrame:GetActiveLayoutInfo()
    if type(info) ~= "table" or type(info.layoutName) ~= "string" then return "Default" end
    local preset = Enum.EditModeLayoutType and info.layoutType == Enum.EditModeLayoutType.Preset
    return (preset and "preset:" or "") .. info.layoutName
end

local function stored(key)
    local layout = rawget(ns.DB.account.layouts, layoutKey)
    return layout and rawget(layout, key)
end

-- Where a frame should be now: pending move, saved position, or default.
function Edit.Position(key)
    local m = movables[key]
    local p = pending[key] or stored(key)
    if p then return p[1], p[2], p[3], p[4] or 1 end
    local d = m.default
    return d[1], d[2], d[3], d[4] or 1
end

local function place(m)
    local point, x, y, scale = Edit.Position(m.key)
    ns.combat.Run(function()
        m.frame:SetScale(scale)
        m.frame:ClearAllPoints()
        m.frame:SetPoint(point, UIParent, point, x / scale, y / scale)
    end, "move:" .. m.key)
    if m.overlay then Edit.SyncOverlay(m) end
end

function Edit.PlaceAll()
    for _, key in ipairs(order) do place(movables[key]) end
end

-- Switch to the layout Edit Mode now uses. A layout with no Fettle
-- positions yet gets a copy of the previous layout's.
function Edit.Refresh()
    local key = Edit.ActiveLayoutKey()
    if key == layoutKey then return end
    local previous = layoutKey and rawget(ns.DB.account.layouts, layoutKey)
    if not rawget(ns.DB.account.layouts, key) and previous then
        local fresh = ns.DB.GetLayout(key)
        for k, p in pairs(previous) do fresh[k] = copy(p) end
    end
    layoutKey = key
    wipe(pending)
    Edit.PlaceAll()
    ns.bus.Fire("LAYOUT_CHANGED", key)
end

---------------------------------------------------------------------------
-- Registering frames
---------------------------------------------------------------------------

-- opts: label, point ("CENTER"), x, y (offsets from that point of the
-- screen), scale.
function Edit.Add(module, frame, key, opts)
    opts = opts or {}
    assert(not movables[key], "movable registered twice: " .. tostring(key))
    local m = {
        key = key, frame = frame, module = module, label = opts.label or key,
        default = { opts.point or "CENTER", opts.x or 0, opts.y or 0, opts.scale or 1 },
    }
    movables[key] = m
    order[#order + 1] = key
    if layoutKey then place(m) end
    if active then Edit.ShowOverlay(m) end
    return m
end

---------------------------------------------------------------------------
-- Moving
---------------------------------------------------------------------------

-- The anchor nearest a box's centre (TOPLEFT, TOP, ... BOTTOMRIGHT) and the
-- offset of that corner/edge from the same point of the screen.
function Edit.AnchorFor(left, bottom, width, height)
    local sw, sh = UIParent:GetWidth(), UIParent:GetHeight()
    local cx, cy = left + width / 2, bottom + height / 2
    local h = cx < sw / 3 and "LEFT" or (cx > sw * 2 / 3 and "RIGHT" or "")
    local v = cy > sh * 2 / 3 and "TOP" or (cy < sh / 3 and "BOTTOM" or "")
    local point = (v .. h) ~= "" and (v .. h) or "CENTER"
    local x = h == "LEFT" and left or (h == "RIGHT" and (left + width - sw) or (cx - sw / 2))
    local y = v == "BOTTOM" and bottom or (v == "TOP" and (bottom + height - sh) or (cy - sh / 2))
    return point, math.floor(x + 0.5), math.floor(y + 0.5)
end

-- Snap a box (screen units) to screen edges, centre lines and other
-- frames' edges within SNAP pixels. Returns the new left, bottom.
function Edit.Snap(key, left, bottom, width, height)
    local sw, sh = UIParent:GetWidth(), UIParent:GetHeight()
    local xs, ys = { 0, sw / 2, sw }, { 0, sh / 2, sh }
    for k, m in pairs(movables) do
        if k ~= key and m.overlay and m.overlay:IsShown() then
            local o = m.overlay
            local l, b = o:GetLeft(), o:GetBottom()
            if l and b then
                xs[#xs + 1], xs[#xs + 2] = l, l + o:GetWidth()
                ys[#ys + 1], ys[#ys + 2] = b, b + o:GetHeight()
            end
        end
    end
    local function best(lo, size, lines)
        local bestD, bestV = SNAP + 1, lo
        for _, line in ipairs(lines) do
            for _, edge in ipairs({ { lo, 0 }, { lo + size / 2, size / 2 }, { lo + size, size } }) do
                local d = math.abs(edge[1] - line)
                if d < bestD then bestD, bestV = d, line - edge[2] end
            end
        end
        return bestV
    end
    return best(left, width, xs), best(bottom, height, ys)
end

-- Record a move (pending until Edit Mode saves) and apply it at once.
function Edit.Move(key, point, x, y, scale)
    local m = movables[key]
    local _, _, _, current = Edit.Position(key)
    pending[key] = { point, x, y, scale or current }
    place(m)
end

function Edit.SetScale(key, scale)
    local point, x, y = Edit.Position(key)
    Edit.Move(key, point, x, y, math.max(0.5, math.min(2, scale)))
end

function Edit.Reset(key)
    local d = movables[key].default
    Edit.Move(key, d[1], d[2], d[3], d[4])
end

local function save()
    if not next(pending) then return end
    local layout = ns.DB.GetLayout(layoutKey)
    for key, p in pairs(pending) do
        local d = movables[key] and movables[key].default
        if d and p[1] == d[1] and p[2] == d[2] and p[3] == d[3] and p[4] == d[4] then
            layout[key] = nil
        else
            layout[key] = copy(p)
        end
    end
    wipe(pending)
end

-- Throw away moves not saved yet (the edit panel's "Undo moves").
function Edit.Revert()
    if not next(pending) then return end
    local keys = {}
    for key in pairs(pending) do keys[#keys + 1] = key end
    wipe(pending)
    for _, key in ipairs(keys) do place(movables[key]) end
end

---------------------------------------------------------------------------
-- Overlays
---------------------------------------------------------------------------

local function locked()
    return InCombatLockdown()
end

function Edit.SyncOverlay(m)
    local o = m.overlay
    local point, x, y, scale = Edit.Position(m.key)
    local w, h = m.frame:GetWidth() or 0, m.frame:GetHeight() or 0
    o:SetSize(math.max(24, w * scale), math.max(16, h * scale))
    o:ClearAllPoints()
    o:SetPoint(point, UIParent, point, x, y)
end

local function styleOverlay(o, selected)
    local t = ns.theme
    local fill = selected and t.accent or t.tint
    o.bg:SetVertexColor(fill[1], fill[2], fill[3], selected and 0.45 or 0.35)
    local line = selected and t.accentHi or t.accent
    for _, s in ipairs(o.edges) do s:SetVertexColor(line[1], line[2], line[3], 1) end
end

local selected
function Edit.Select(key)
    if selected and movables[selected] and movables[selected].overlay then
        styleOverlay(movables[selected].overlay, false)
    end
    selected = key
    local m = key and movables[key]
    if m and m.overlay then styleOverlay(m.overlay, true) end
    ns.bus.Fire("EDIT_SELECT", key, m)
    if m and ns.ShowEditPanel then
        ns.ShowEditPanel(m)
    elseif m then
        -- The panel lives in Fettle_Options (loads once, when first needed).
        local ok = C_AddOns.LoadAddOn("Fettle_Options")
        if ok and ns.ShowEditPanel then ns.ShowEditPanel(m) end
    elseif ns.HideEditPanel then
        ns.HideEditPanel()
    end
end

local function makeOverlay(m)
    local o = CreateFrame("Frame", nil, UIParent)
    o:SetFrameStrata("DIALOG")
    o:SetMovable(true)
    o:SetClampedToScreen(true)
    o:EnableMouse(true)
    o:RegisterForDrag("LeftButton")
    o.bg = o:CreateTexture(nil, "BACKGROUND")
    o.bg:SetTexture(ns.Themes.WHITE)
    o.bg:SetAllPoints()
    o.edges = {}
    for i = 1, 4 do
        local s = o:CreateTexture(nil, "BORDER")
        s:SetTexture(ns.Themes.WHITE)
        o.edges[i] = s
    end
    o.edges[1]:SetPoint("TOPLEFT"); o.edges[1]:SetPoint("TOPRIGHT"); o.edges[1]:SetHeight(1)
    o.edges[2]:SetPoint("BOTTOMLEFT"); o.edges[2]:SetPoint("BOTTOMRIGHT"); o.edges[2]:SetHeight(1)
    o.edges[3]:SetPoint("TOPLEFT"); o.edges[3]:SetPoint("BOTTOMLEFT"); o.edges[3]:SetWidth(1)
    o.edges[4]:SetPoint("TOPRIGHT"); o.edges[4]:SetPoint("BOTTOMRIGHT"); o.edges[4]:SetWidth(1)
    o.label = o:CreateFontString(nil, "OVERLAY")
    ns.Themes.SetFont(o.label, "bodyBold", 12)
    o.label:SetPoint("CENTER")
    o:SetScript("OnMouseDown", function() Edit.Select(m.key) end)
    o:SetScript("OnDragStart", function(self)
        if locked() then return end
        self:StartMoving()
        self.dragging = true
    end)
    o:SetScript("OnDragStop", function(self)
        if not self.dragging then return end
        self.dragging = nil
        self:StopMovingOrSizing()
        local w, h = self:GetWidth(), self:GetHeight()
        local left, bottom = Edit.Snap(m.key, self:GetLeft(), self:GetBottom(), w, h)
        local point, x, y = Edit.AnchorFor(left, bottom, w, h)
        Edit.Move(m.key, point, x, y)
    end)
    m.overlay = o
    return o
end

function Edit.ShowOverlay(m)
    local o = m.overlay or makeOverlay(m)
    styleOverlay(o, selected == m.key)
    o.label:SetText(m.label)
    o.label:SetTextColor(unpack(ns.theme.text))
    Edit.SyncOverlay(m)
    o:EnableMouse(not locked())
    o:Show()
end

local function showOverlays()
    for _, key in ipairs(order) do Edit.ShowOverlay(movables[key]) end
end

local function hideOverlays()
    for _, key in ipairs(order) do
        local o = movables[key].overlay
        if o then
            if o.dragging then o.dragging = nil; o:StopMovingOrSizing() end
            o:Hide()
        end
    end
    Edit.Select(nil)
end

function Edit.IsActive()
    return active
end

---------------------------------------------------------------------------
-- Wiring
---------------------------------------------------------------------------

local function onEnter()
    active = true
    Edit.Refresh()
    showOverlays()
    ns.bus.Fire("EDIT_MODE", true)
end

function Edit.HasPending()
    return next(pending) ~= nil
end

local function onExit()
    active = false
    save()
    hideOverlays()
    Edit.Refresh()
    ns.bus.Fire("EDIT_MODE", false)
end

if EventRegistry then
    EventRegistry:RegisterCallback("EditMode.Enter", onEnter, Edit)
    EventRegistry:RegisterCallback("EditMode.Exit", onExit, Edit)
    EventRegistry:RegisterCallback("EditMode.SavedLayouts", save, Edit)
end

-- Blizzard updates its layout info in its own handler for these events;
-- read it on the next frame so ours never runs first.
local function soon() C_Timer.After(0, Edit.Refresh) end
ns.On("EDIT_MODE_LAYOUTS_UPDATED", soon)
ns.On("PLAYER_SPECIALIZATION_CHANGED", soon)
ns.On("PLAYER_LOGIN", function() Edit.Refresh() end)

-- Overlays lock in combat (Edit Mode can stay open) and say so.
ns.On("PLAYER_REGEN_DISABLED", function()
    if not active then return end
    for _, key in ipairs(order) do
        local o = movables[key].overlay
        if o and o:IsShown() then
            if o.dragging then o.dragging = nil; o:StopMovingOrSizing(); Edit.SyncOverlay(movables[key]) end
            o:EnableMouse(false)
            o.label:SetText(movables[key].label .. " (locked in combat)")
        end
    end
end)
ns.On("PLAYER_REGEN_ENABLED", function()
    if not active then return end
    for _, key in ipairs(order) do
        local o = movables[key].overlay
        if o and o:IsShown() then
            o:EnableMouse(true)
            o.label:SetText(movables[key].label)
        end
    end
end)

ns.bus.On("THEME_CHANGED", function()
    if not active then return end
    for _, key in ipairs(order) do
        local o = movables[key].overlay
        if o and o:IsShown() then
            styleOverlay(o, selected == key)
            ns.Themes.SetFont(o.label, "bodyBold", 12)
            o.label:SetTextColor(unpack(ns.theme.text))
        end
    end
end)
