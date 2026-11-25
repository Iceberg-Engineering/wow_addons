-- Fathom core: the Edit Mode bridge (docs/fathom/DESIGN.md, "Edit Mode
-- bridge").
--
-- Fathom frames are not Blizzard Edit Mode systems (registering them
-- taints the Edit Mode manager). The bridge only follows Edit Mode's state:
--
--   EditMode.Enter         show a draggable overlay on every Fathom frame
--   drag                   move the frame at once; the move is pending
--   EditMode.SavedLayouts  write pending moves into the active layout
--   EditMode.Exit          write them too
--   Revert All Changes     Blizzard's button (hooked) throws them away, as
--                          does "Undo moves" in Fathom's panel
--
-- Why moves are kept on exit: Blizzard's Save and Revert buttons and its
-- unsaved-changes prompt only switch on for its own changes. Making them
-- switch on for Fathom-only moves means setting state on
-- EditModeManagerFrame, which taints it. So a plain close keeps our moves,
-- and Fathom's panel has its own Undo.
--
-- Positions belong to Blizzard's active Edit Mode layout, not to the
-- profile: FathomDB.layouts[<layout>][<frame key>] = { point, x, y, scale }.
-- Offsets are from the same point of UIParent; frames are anchored to
-- UIParent whatever their parent.
-- A layout seen for the first time starts from the previous one's
-- positions. Nothing here runs per frame except while a drag is held.
--
-- Modules call host:AddMovable(frame, key, { label, point, x, y, scale,
-- presets, visible }). visible() (optional): false while the frame is
-- switched off, so Edit Mode shows no outline for it; after a change the
-- module calls Edit.UpdateOverlay(key). presets: [preset] = { point, x, y } for the wizard's layout
-- presets (Wizard.PRESETS); a layout using a preset
-- (FathomDB.presets[<layout>]) places a frame with no saved position there
-- instead of at its default.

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

-- The active Edit Mode layout as a storage key, or nil while Blizzard has
-- not loaded its layouts yet (early at login). Presets are prefixed so a
-- player's layout called "Modern" never shares positions with the preset;
-- character layouts carry the character, since two characters can each
-- have a layout of the same name.
function Edit.ActiveLayoutKey()
    local info = EditModeManagerFrame and EditModeManagerFrame.GetActiveLayoutInfo
        and EditModeManagerFrame:GetActiveLayoutInfo()
    if type(info) ~= "table" or type(info.layoutName) ~= "string" then return nil end
    local types = Enum.EditModeLayoutType or {}
    if types.Preset ~= nil and info.layoutType == types.Preset then
        return "preset:" .. info.layoutName
    end
    if types.Character ~= nil and info.layoutType == types.Character then
        local name, realm = UnitFullName("player")
        if not ns.Secret.NoneSecret(name, realm) then
            name, realm = nil, nil
        end
        if type(realm) ~= "string" or #realm == 0 then -- secret-ok (checked above)
            realm = ns.Secret.Plain(GetNormalizedRealmName and GetNormalizedRealmName())
        end
        return "char:" .. (name or "?") .. "-" .. (realm or "?") .. ":" .. info.layoutName -- secret-ok (checked above)
    end
    return info.layoutName
end

local function stored(key)
    if not layoutKey then return nil end
    local layout = rawget(ns.DB.account.layouts, layoutKey)
    local p = type(layout) == "table" and rawget(layout, key)
    return type(p) == "table" and p or nil
end

-- Where a frame should be now: pending move, saved position, or default.
-- Where a frame sits with no saved position: its preset place in this
-- layout's preset, else its default.
local function base(m)
    local preset = layoutKey and rawget(ns.DB.account.presets, layoutKey)
    local p = preset and m.presets and m.presets[preset]
    if p then return { p[1], p[2], p[3], m.default[4] } end
    return m.default
end

-- A saved position that isn't one (a hand edit, a damaged file) is passed
-- over for the default, so a frame is never left without an anchor; the
-- scale is held to 0.5 to 2.
function Edit.Position(key)
    local m = movables[key]
    local p = pending[key] or stored(key)
    if p and ns.DB.ValidPosition(p) then
        local scale = p[4] or 1
        return p[1], p[2], p[3], math.max(0.5, math.min(2, scale))
    end
    local d = base(m)
    return d[1], d[2], d[3], d[4] or 1
end

local function place(m)
    local point, x, y, scale = Edit.Position(m.key)
    ns.combat.Run(function()
        m.frame:SetScale(scale)
        m.frame:ClearAllPoints()
        m.frame:SetPoint(point, UIParent, point, x / scale, y / scale)
    end, "move:" .. m.key)
    if m.overlay and m.overlay:IsShown() then Edit.SyncOverlay(m) end
end

function Edit.PlaceAll()
    for _, key in ipairs(order) do place(movables[key]) end
end

-- Switch to the layout Edit Mode now uses. A layout with no Fathom
-- positions yet gets a copy of the previous layout's.
local save
function Edit.Refresh()
    local key = Edit.ActiveLayoutKey()
    if not key or key == layoutKey then return end
    -- Moves made in Edit Mode belong to the layout they were made in.
    if layoutKey then save() end
    local previous = layoutKey and rawget(ns.DB.account.layouts, layoutKey)
    if not rawget(ns.DB.account.layouts, key) and previous then
        local fresh = ns.DB.GetLayout(key)
        for k, p in pairs(previous) do fresh[k] = copy(p) end
        ns.DB.account.presets[key] = rawget(ns.DB.account.presets, layoutKey)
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
-- screen), scale (0.5 to 2), visible (see the top of this file).
function Edit.Add(module, frame, key, opts)
    opts = opts or {}
    assert(not movables[key], "movable registered twice: " .. tostring(key))
    local m = {
        key = key, frame = frame, module = module, label = opts.label or key,
        default = { opts.point or "CENTER", opts.x or 0, opts.y or 0, Edit.ClampScale(opts.scale or 1) },
        presets = opts.presets, visible = opts.visible,
    }
    movables[key] = m
    order[#order + 1] = key
    place(m) -- the default until the layout is known
    if active then Edit.UpdateOverlay(key) end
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

-- Scales are 0.5 to 2 in steps of 0.01.
function Edit.ClampScale(scale)
    scale = math.max(0.5, math.min(2, tonumber(scale) or 1))
    return math.floor(scale * 100 + 0.5) / 100
end

function Edit.SetScale(key, scale)
    local point, x, y = Edit.Position(key)
    Edit.Move(key, point, x, y, Edit.ClampScale(scale))
end

function Edit.Reset(key)
    local d = base(movables[key])
    Edit.Move(key, d[1], d[2], d[3], d[4])
end

-- Use a layout preset in the active Edit Mode layout (the wizard): every
-- Fathom frame goes to its place in that preset, moves saved in this
-- layout before are dropped. "DPS" (or nil) is the defaults. Returns false
-- while the layout isn't known yet (early at login).
function Edit.ApplyPreset(preset)
    if not layoutKey then return false end
    ns.DB.account.presets[layoutKey] = (preset ~= "DPS" and preset) or nil
    wipe(ns.DB.GetLayout(layoutKey))
    wipe(pending)
    Edit.PlaceAll()
    ns.bus.Fire("LAYOUT_CHANGED", layoutKey)
    return true
end

-- The preset the active layout uses ("DPS" when none).
function Edit.Preset()
    return layoutKey and rawget(ns.DB.account.presets, layoutKey) or "DPS"
end

function save()
    if not next(pending) or not layoutKey then return end
    local layout = ns.DB.GetLayout(layoutKey)
    for key, p in pairs(pending) do
        local d = movables[key] and base(movables[key])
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
        -- The panel lives in Fathom_Options (loads once, when first needed).
        local ok = C_AddOns.LoadAddOn("Fathom_Options")
        if ok and ns.ShowEditPanel then ns.ShowEditPanel(m) end
    elseif ns.HideEditPanel then
        ns.HideEditPanel()
    end
end

local function makeOverlay(m)
    local o = CreateFrame("Frame", nil, UIParent)
    -- Blizzard's own Edit Mode selections sit at MEDIUM; above the frames,
    -- below dialogs and the Edit Mode window.
    o:SetFrameStrata("MEDIUM")
    o:SetFrameLevel(1000)
    o:SetToplevel(true)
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
    -- The frame changes size on its own (the party frames turned from a
    -- column to a row): the outline follows while it shows. Every movable
    -- is a frame of Fathom's own, so the hook is on Fathom's frame.
    m.frame:HookScript("OnSizeChanged", function()
        if o:IsShown() and not o.dragging then Edit.SyncOverlay(m) end
    end)
    m.overlay = o
    return o
end

function Edit.ShowOverlay(m)
    local o = m.overlay or makeOverlay(m)
    styleOverlay(o, selected == m.key)
    -- The font in use now (fonts or outline may have changed while hidden).
    ns.Themes.SetFont(o.label, "bodyBold", 12)
    o.label:SetText(locked() and (m.label .. " (locked in combat)") or m.label)
    o.label:SetTextColor(unpack(ns.theme.text))
    Edit.SyncOverlay(m)
    o:EnableMouse(not locked())
    o:Show()
end

-- A movable whose visible() says it is off gets no outline.
local function wanted(m)
    return not m.visible or m.visible() and true or false
end

-- While Edit Mode is open: the outline shown or hidden as the frame's
-- visible() now says (a module switched it on or off).
-- A movable's outline (nil before Edit Mode first showed it). For tests.
function Edit.Overlay(key)
    return movables[key] and movables[key].overlay
end

function Edit.UpdateOverlay(key)
    local m = movables[key]
    if not (m and active) then return end
    if wanted(m) then
        Edit.ShowOverlay(m)
    elseif m.overlay then
        if m.overlay.dragging then m.overlay.dragging = nil; m.overlay:StopMovingOrSizing() end
        m.overlay:Hide()
        if selected == key then Edit.Select(nil) end
    end
end

local function showOverlays()
    for _, key in ipairs(order) do
        local m = movables[key]
        if wanted(m) then Edit.ShowOverlay(m) end
    end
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
    EventRegistry:RegisterCallback("EditMode.SavedLayouts", function() save() end, Edit)
end

-- Hooks only (HookScript runs after Blizzard's handler and never taints).
if EditModeManagerFrame and EditModeManagerFrame.HookScript then
    -- Blizzard hides the Edit Mode window without leaving Edit Mode while
    -- another panel is open ("locked"); our overlays hide and come back
    -- with it.
    EditModeManagerFrame:HookScript("OnHide", function()
        if active then
            for _, key in ipairs(order) do
                local o = movables[key].overlay
                if o then
                    if o.dragging then o.dragging = nil; o:StopMovingOrSizing(); Edit.SyncOverlay(movables[key]) end
                    o:Hide()
                end
            end
            if ns.HideEditPanel then ns.HideEditPanel() end
        end
    end)
    EditModeManagerFrame:HookScript("OnShow", function()
        if active then showOverlays() end
    end)
    -- Blizzard's Revert All Changes also undoes Fathom moves. (It is only
    -- clickable when Blizzard has changes of its own; Fathom's panel has
    -- Undo moves for the rest.)
    local revert = EditModeManagerFrame.RevertAllChangesButton
    if revert and revert.HookScript then
        revert:HookScript("OnClick", function() if active then Edit.Revert() end end)
    end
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
