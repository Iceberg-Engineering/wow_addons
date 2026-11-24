-- Fettle_ActionBars: one action button. A SecureActionButton (type
-- "action"), so it casts in combat; its "action" attribute is the slot,
-- set by the bar (and, on bar 1, by the secure page snippet). Everything
-- drawn here only reads the slot and passes the game's values straight to
-- widgets. Cooldown times can be secret in combat, and Cooldown setters
-- refuse secrets from addon code (DESIGN.md, "Probe findings"), so a
-- cooldown is drawn from a duration object where the client has one (and
-- left as it is if the client refuses it) and skipped when its times are
-- secret. Until probe 1.4b says more, cooldowns may not draw in combat.

local _, ns = ...

local Button = {}
Button.__index = Button
ns.Button = Button

local WHITE = "Interface\\Buttons\\WHITE8x8"

-- Short key names for the hotkey text: "SHIFT-MOUSEWHEELUP" -> "SWU".
local SHORT = {
    { "ALT%-", "A" }, { "CTRL%-", "C" }, { "SHIFT%-", "S" }, { "META%-", "M" },
    { "MOUSEWHEELUP", "WU" }, { "MOUSEWHEELDOWN", "WD" }, { "MIDDLEBUTTON", "M3" },
    { "BUTTON", "M" }, { "NUMPAD", "N" }, { "PAGEUP", "PU" }, { "PAGEDOWN", "PD" },
    { "BACKSPACE", "BS" }, { "SPACE", "Sp" }, { "INSERT", "Ins" }, { "DELETE", "Del" }, { "HOME", "Hm" }, { "END", "End" },
    { "CAPSLOCK", "Caps" },
}
function ns.ShortKey(key)
    if not key then return "" end
    for _, r in ipairs(SHORT) do key = key:gsub(r[1], r[2]) end
    return key
end

local function text(parent, which, size, point, x, y)
    local fs = parent:CreateFontString(nil, "OVERLAY")
    ns.host:SetFont(fs, which, size, "OUTLINE")
    fs:SetPoint(point, parent, point, x, y)
    fs:SetJustifyH(point:find("LEFT") and "LEFT" or "RIGHT")
    return fs
end

-- The frame and everything drawn on it, for every kind of button (action,
-- pet, stance). Named so key bindings can click it.
function Button.Create(class, bar, index)
    local b = CreateFrame("CheckButton", "FettleActionBars_" .. bar.def.key .. "_" .. index, bar.header,
        "SecureActionButtonTemplate")
    local self = setmetatable({ bar = bar, index = index, frame = b }, class)
    b:SetAttribute("index", index)
    b:RegisterForDrag("LeftButton", "RightButton")

    b.bg = b:CreateTexture(nil, "BACKGROUND")
    b.bg:SetTexture(WHITE)
    b.bg:SetAllPoints()
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetPoint("TOPLEFT", 1, -1)
    b.icon:SetPoint("BOTTOMRIGHT", -1, 1)
    b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    b.cooldown = CreateFrame("Cooldown", nil, b, "CooldownFrameTemplate")
    b.cooldown:SetAllPoints(b.icon)
    b.hotkey = text(b, "mono", 10, "TOPRIGHT", -2, -2)
    b.count = text(b, "bodyBold", 11, "BOTTOMRIGHT", -2, 2)
    b.macro = text(b, "body", 9, "BOTTOMLEFT", 2, 2)
    b.macro:SetPoint("RIGHT", b, "RIGHT", -2, 0)
    for _, which in ipairs({ "Highlight", "Pushed", "Checked" }) do
        local t = b:CreateTexture(nil, "OVERLAY")
        t:SetTexture(WHITE)
        t:SetAllPoints(b.icon)
        b["Set" .. which .. "Texture"](b, t)
        self[which:lower()] = t
    end
    -- Only a tip this button owns (keybind mode draws its own over it).
    b:HookScript("OnLeave", function()
        if not GameTooltip.IsOwned or GameTooltip:IsOwned(b) then GameTooltip:Hide() end
    end)
    return self, b
end

-- An action button: index 1..12 on its bar.
function ns.NewButton(bar, index)
    local self, b = Button.Create(Button, bar, index)
    b:SetAttribute("type", "action")
    b:SetAttribute("action", bar.def.slot + index - 1)
    -- The game's own self cast, focus cast and mouseover cast settings, as
    -- its action buttons (Blizzard_ActionBar/Shared/ActionButton.lua): the
    -- secure click code honours them only where these are set.
    b:SetAttribute("checkselfcast", true)
    b:SetAttribute("checkfocuscast", true)
    b:SetAttribute("checkmouseovercast", true)
    -- Press and Hold Casting (and empowered spells): the release of the key
    -- runs "typerelease", as on the game's buttons (SecureTemplates.lua,
    -- SecureActionButton_OnClick); pressAndHoldAction is kept per slot
    -- (UpdatePressAndHold).
    b:SetAttribute("typerelease", "actionrelease")
    self.holdable = true

    -- Drag spells on and off, out of combat, as the game's bars do (the
    -- "Lock action bars" option needs the pick-up modifier).
    b:SetScript("OnDragStart", function()
        if InCombatLockdown() then return end
        if GetCVarBool("lockActionBars") and not IsModifiedClick("PICKUPACTION") then return end
        PickupAction(self.slot)
        self:Update()
    end)
    b:SetScript("OnReceiveDrag", function()
        if InCombatLockdown() then return end
        PlaceAction(self.slot)
        self:Update()
    end)
    b:HookScript("OnEnter", function()
        if not HasAction(self.slot) then return end
        GameTooltip:SetOwner(b, "ANCHOR_RIGHT")
        GameTooltip:SetAction(self.slot)
        GameTooltip:Show()
    end)
    -- Called from the secure page snippet when bar 1 changes page: the one
    -- redraw a page change gets (R2.12). A state change that lands on the
    -- page already drawn redraws nothing.
    b.Refresh = function() self:UpdatePage() end
    self:Style()
    return self
end

-- Clicks: both down and up, as the game's own buttons. The secure template
-- reads "cast on key down" itself, and needs the up click to release
-- press-and-hold and empowered casts.
function Button:RegisterClicks()
    self.frame:RegisterForClicks("AnyUp", "AnyDown")
end

function Button:Style()
    local b, host = self.frame, ns.host
    b.bg:SetVertexColor(host:Color("surface"))
    local r, g, bl = host:Color("accent")
    self.highlight:SetVertexColor(1, 1, 1, 0.15)
    self.pushed:SetVertexColor(r, g, bl, 0.35)
    self.checked:SetVertexColor(r, g, bl, 0.3)
    host:SetFont(b.hotkey, "mono", 10, "OUTLINE")
    host:SetFont(b.count, "bodyBold", 11, "OUTLINE")
    host:SetFont(b.macro, "body", 9, "OUTLINE")
    b.hotkey:SetTextColor(host:Color("muted"))
    b.count:SetTextColor(host:Color("text"))
    b.macro:SetTextColor(host:Color("text"))
end

local function setCooldown(cd, slot)
    if C_ActionBar and C_ActionBar.GetActionCooldownDuration and cd.SetCooldownFromDurationObject then
        local d = C_ActionBar.GetActionCooldownDuration(slot)
        if not d then cd:Clear() return end
        -- A duration built from secret times may be refused (probe 1.4b
        -- will tell): then the swipe is left as it is, as for secret times.
        pcall(cd.SetCooldownFromDurationObject, cd, d)
        return
    end
    local start, duration
    if GetActionCooldown then
        start, duration = GetActionCooldown(slot)
    elseif C_ActionBar and C_ActionBar.GetActionCooldown then
        local info = C_ActionBar.GetActionCooldown(slot)
        if not info then cd:Clear() return end
        start, duration = info.startTime, info.duration
    else
        return
    end
    -- Secret in combat: Cooldown setters refuse them; leave the swipe as it is.
    if not Fettle.Secret.NoneSecret(start, duration) then return end
    cd:SetCooldown(start or 0, duration or 0) -- secret-ok: checked just above
end

-- Everything the button shows for its current slot. Not the hotkey text,
-- which depends on the key bindings only (UpdateHotkey, on UPDATE_BINDINGS
-- and settings changes). Remembers the slot drawn (self.slot), whether it
-- holds an action (self.has) and whether it shows a count (self.counted),
-- so the busy events redraw only what they change (R2.12).
function Button:Update()
    local b = self.frame
    local slot = b:GetAttribute("action")
    self.slot = slot
    local s = self.bar:Settings()
    local has = HasAction(slot)
    self.has = has
    if has then
        b.icon:SetTexture(GetActionTexture(slot))
        b.icon:Show()
    else
        b.icon:Hide()
    end
    self:UpdateShown(has)
    self.counted = has and (IsConsumableAction(slot) or IsStackableAction(slot)) or false
    if self.counted then
        b.count:SetText(GetActionCount(slot))
        b.macro:SetText("")
    else
        b.count:SetText("")
        b.macro:SetText(has and s.showMacroText and GetActionText(slot) or "")
    end
    self:UpdateState()
    if has then setCooldown(b.cooldown, slot) else b.cooldown:Clear() end
    if self.holdable then self:UpdatePressAndHold() end
end

-- Whether the slot holds a press-and-hold spell (an empowered spell), as the
-- game's buttons keep it (ActionButton.lua, UpdatePressAndHoldAction): the
-- secure click code then casts on key down and releases on key up. An
-- attribute of a secure button: set out of combat only (after combat if
-- the slot changed during it).
function Button:UpdatePressAndHold()
    if InCombatLockdown() then
        ns.host:RunOutOfCombat(function() self:UpdatePressAndHold() end, "hold." .. self.frame:GetName())
        return
    end
    local slot = self.frame:GetAttribute("action")
    local hold = false
    if slot and HasAction(slot) and C_Spell and C_Spell.IsPressHoldReleaseSpell then
        local kind, id = GetActionInfo(slot)
        if kind == "spell" and id then hold = C_Spell.IsPressHoldReleaseSpell(id) and true or false end
    end
    if (self.frame:GetAttribute("pressAndHoldAction") or false) ~= hold then
        self.frame:SetAttribute("pressAndHoldAction", hold)
    end
end

-- Bar 1 only: redraw if its page put another slot on the button.
function Button:UpdatePage()
    if self.frame:GetAttribute("action") ~= self.slot then self:Update() end
end

-- The item count of a consumable or stackable action (bag changes). The
-- count may be secret in combat: passed straight to the font string.
function Button:UpdateCount()
    if self.counted then self.frame.count:SetText(GetActionCount(self.slot)) end
end

-- The icon only: some spells show another icon in another form (the
-- game's buttons redo it on UPDATE_SHAPESHIFT_FORM).
function Button:UpdateIcon()
    if self.has then self.frame.icon:SetTexture(GetActionTexture(self.slot)) end
end

-- Empty buttons are see-through (not hidden: hiding a secure button needs
-- out of combat), except while dragging or with "show empty buttons".
function Button:UpdateShown(has)
    if has == nil then has = HasAction(self.slot) end
    self.frame:SetAlpha((has or ns.grid or ns.bindGrid or ns.host:GetDB().showEmpty) and 1 or 0)
end

function Button:UpdateState()
    local slot = self.slot
    self.frame:SetChecked(IsCurrentAction(slot) or IsAutoRepeatAction(slot) or false)
end

-- self.has is from the last Update: a slot only gains or loses its action
-- with ACTIONBAR_SLOT_CHANGED or a page change, both of which redraw it.
function Button:UpdateCooldown()
    if self.has then setCooldown(self.frame.cooldown, self.slot) end
end

function Button:UpdateHotkey()
    local s = self.bar:Settings()
    local key = GetBindingKey(self.bar.def.binding .. self.index)
    self.frame.hotkey:SetText(s.showHotkeys and ns.ShortKey(key) or "")
end
