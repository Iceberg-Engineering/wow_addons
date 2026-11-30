-- Fathom_ActionBars: one action button. A SecureActionButton (type
-- "action"), so it casts in combat; its "action" attribute is the slot,
-- set by the bar (and, on bar 1, by the secure page snippet). Everything
-- drawn here only reads the slot and passes the game's values straight to
-- widgets. Cooldown times can be secret in combat, and Cooldown setters
-- refuse secrets from addon code (DESIGN.md, "Probe findings"), so a
-- cooldown is drawn from a duration object where the client has one (and
-- left as it is if the client refuses it) and skipped when its times are
-- secret. Until probe 1.4b says more, cooldowns may not draw in combat.
-- The countdown numbers on the swipe are the game's own (the Cooldown
-- widget draws them in C from whatever times it was given), so nothing
-- here works out the time left.
--
-- Range and usable colouring (2.7), as the game's own buttons on WoW
-- Forever (Blizzard_ActionBar/Shared/ActionButton.lua), event-driven only:
-- ACTION_RANGE_CHECK_UPDATE for the slots range checks are switched on
-- for (C_ActionBar.EnableActionRangeCheck), ACTION_USABLE_CHANGED for
-- usable and out of mana. Any of those booleans may be secret, so each one
-- is drawn with a FromBoolean setter unless the secret check shows it is
-- plain:
--   - not usable: the icon's vertex colour (SetVertexColorFromBoolean,
--     white or grey)
--   - out of mana: a blue copy of the icon over it, shown by its alpha
--     (SetAlphaFromBoolean), so two secrets never need combining in Lua
--   - out of range: a red copy of the icon (or of the key text) on the
--     button itself, its alpha 1 when not in range and its vertex colour's
--     alpha 1 when range is checked at all (no target: not checked). The
--     game multiplies the two alphas, so "checked and out of range" needs
--     no `and` on secrets. On the button, the red icon draws under the key
--     text, count, macro name and the hover, pushed and checked textures
--     (all OVERLAY; the red icon is ARTWORK), and under the cooldown swipe
--     and its numbers (a child frame, above every region of the button).

local _, ns = ...

local Button = {}
Button.__index = Button
ns.Button = Button

local WHITE = "Interface\\Buttons\\WHITE8x8"

-- The red key text's colours (2.7): the theme's "bad", opaque while range
-- is checked and clear while it isn't. On a font string the vertex colour
-- IS the text colour (SetTextColor and SetVertexColor set the same one),
-- so these carry the red themselves; made again when the theme's colour
-- changes (Button:Style).
local KEY_ON, KEY_OFF
local keyR, keyG, keyB
local function keyColours(r, g, b)
    if r ~= keyR or g ~= keyG or b ~= keyB then
        keyR, keyG, keyB = r, g, b
        KEY_ON, KEY_OFF = CreateColor(r, g, b, 1), CreateColor(r, g, b, 0)
    end
end

-- Short key names for the hotkey text ("SHIFT-MOUSEWHEELUP" -> "SWU"): the
-- core's, shared with the cooldown manager's keys (QoL, roadmap 5.14).
ns.ShortKey = Fathom.ShortKey

local function text(parent, which, size, point, x, y)
    local fs = parent:CreateFontString(nil, "OVERLAY")
    ns.host:SetFont(fs, which, size, "OUTLINE")
    fs:SetPoint(point, parent, point, x, y)
    fs:SetJustifyH(point:find("LEFT") and "LEFT" or "RIGHT")
    return fs
end

-- The key text spans the button less 2 px each side (a second anchor, so
-- it follows the button's size) on one line: a large "Key text size" is
-- cut rather than running past the button.
local function keyWidth(fs)
    fs:ClearAllPoints()
    fs:SetPoint("TOPRIGHT", -2, -2)
    fs:SetPoint("TOPLEFT", 2, -2)
    fs:SetWordWrap(false)
end

-- The frame and everything drawn on it, for every kind of button (action,
-- pet, stance). Named so key bindings can click it.
function Button.Create(class, bar, index)
    local b = CreateFrame("CheckButton", "FathomActionBars_" .. bar.def.key .. "_" .. index, bar.header,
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
    keyWidth(b.hotkey)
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

    -- Out of mana: a blue copy of the icon over it (2.7).
    self.mana = b:CreateTexture(nil, "ARTWORK", nil, 1)
    self.mana:SetAllPoints(b.icon)
    self.mana:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    self.mana:SetVertexColor(0.5, 0.5, 1)
    self.mana:SetAlpha(0)
    -- Out of range: a red copy of the icon over the blue one, still in
    -- ARTWORK (under the text and the hover, pushed and checked textures),
    -- and a red copy of the key text just over the key text. Both on the
    -- button, so both under the cooldown swipe and its numbers.
    self.rangeIcon = b:CreateTexture(nil, "ARTWORK", nil, 2)
    self.rangeIcon:SetAllPoints(b.icon)
    self.rangeIcon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    self.rangeIcon:SetVertexColor(0.9, 0.2, 0.2, 1)
    self.rangeIcon:SetAlpha(0)
    self.rangeKey = text(b, "mono", 10, "TOPRIGHT", -2, -2)
    self.rangeKey:SetDrawLayer("OVERLAY", 1)
    keyWidth(self.rangeKey)
    self.rangeKey:SetAlpha(0)
    -- The swipe and its numbers over all of it.
    b.cooldown:SetFrameLevel(b:GetFrameLevel() + 1)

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
    host:SetFont(b.count, "bodyBold", 11, "OUTLINE")
    host:SetFont(b.macro, "body", 9, "OUTLINE")
    b.hotkey:SetTextColor(host:Color("muted"))
    b.count:SetTextColor(host:Color("text"))
    b.macro:SetTextColor(host:Color("text"))
    self:StyleHotkey()
    if self.rangeKey then
        keyColours(host:Color("bad"))
        self.rangeKey:SetVertexColor(KEY_ON:GetRGBA())
        -- Drawn again in the new red (nothing for a button not drawn yet).
        self:UpdateRange()
    end
    self:StyleCooldown()
end

-- The key text's size: the bar's "Key text size" (10 by default), on the
-- key text and its red copy. Font calls on Fathom's own font strings only,
-- so it is drawn at once, in combat too.
function Button:StyleHotkey()
    local host = ns.host
    local s = self.bar:Settings()
    local size = s and s.hotkeySize or 10
    host:SetFont(self.frame.hotkey, "mono", size, "OUTLINE")
    if self.rangeKey then host:SetFont(self.rangeKey, "mono", size, "OUTLINE") end
end

-- The cooldown's countdown numbers (2.7): the game's own, drawn by the
-- Cooldown widget from the times it already has, secret or not. Fathom
-- only switches them on or off ("Cooldown numbers", over the game's
-- countdownForCooldowns setting, which only the game's buttons follow) and
-- gives them Fathom's font, sized from the bar's button size. The global
-- cooldown (1.5 s at most) gets none. Each call only where the client has
-- it.
function Button:StyleCooldown()
    local cd, host = self.frame.cooldown, ns.host
    if cd.SetHideCountdownNumbers then cd:SetHideCountdownNumbers(not host:GetDB().cooldownNumbers) end
    if cd.SetMinimumCountdownDuration then cd:SetMinimumCountdownDuration(1500) end
    local fs = cd.GetCountdownFontString and cd:GetCountdownFontString()
    if fs then
        local bar = self.bar:Settings()
        local size = bar and bar.size or 36
        host:SetFont(fs, "bodyBold", math.max(8, math.floor(size * 0.4 + 0.5)), "OUTLINE")
        fs:SetTextColor(host:Color("text"))
    end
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
    if not Fathom.Secret.NoneSecret(start, duration) then return end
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
    ns.TrackSlot(self, slot)
    if has then
        self:SetIcon(GetActionTexture(slot))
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
    self:UpdateUsable()
    self:UpdateRange()
    if has then setCooldown(b.cooldown, slot) else b.cooldown:Clear() end
    if self.holdable then self:UpdatePressAndHold() end
end

-- The icon and its blue and red copies. The texture may be secret:
-- SetTexture takes it.
function Button:SetIcon(texture)
    self.frame.icon:SetTexture(texture)
    if self.mana then
        self.mana:SetTexture(texture)
        self.rangeIcon:SetTexture(texture)
    end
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
    if self.has then self:SetIcon(GetActionTexture(self.slot)) end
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
    local shown = s.showHotkeys and ns.ShortKey(key) or ""
    self.frame.hotkey:SetText(shown)
    if self.rangeKey then self.rangeKey:SetText(shown) end
end

---------------------------------------------------------------------------
-- Range and usable colouring (2.7)
---------------------------------------------------------------------------

local Secret = Fathom.Secret
local isSecret = Secret.IsSecret

-- A region's alpha from a boolean that may be secret: the game picks
-- between the two for a secret, Lua for a plain value.
local function alphaFrom(region, value, ifTrue, ifFalse)
    if isSecret(value) then
        region:SetAlphaFromBoolean(value, ifTrue, ifFalse)
    else
        region:SetAlpha(value and ifTrue or ifFalse)
    end
end

-- Which buttons show each slot, for the per-slot events, and the slots
-- range checks have been switched on for.
local bySlot = {}  -- [slot] = { [button] = true }
local checked = {} -- [slot] = true
function ns.TrackSlot(btn, slot)
    local old = btn.tracked
    if old == slot then return end
    if old and bySlot[old] then bySlot[old][btn] = nil end
    btn.tracked = slot
    if slot then
        bySlot[slot] = bySlot[slot] or {}
        bySlot[slot][btn] = true
        -- A new slot on the button (a page change, a bar made): its range
        -- check is switched on again, whatever was done before (a game
        -- button that showed the slot may have switched it off).
        checked[slot] = nil
    end
end
function ns.ButtonsFor(slot) return bySlot[slot] end

-- Range checks for a slot, switched on and left on: switching one off
-- here could stop the game's checks for a bar shown too ("Both"). The
-- game's own buttons switch a slot's check off when they hide or leave
-- the slot (ActionBarButtonRangeCheckFrameMixin:UnregisterFrame, from
-- OnHide), so `checked` only saves repeat calls from the busy events: a
-- new slot on a button clears it (TrackSlot), and so does a game action
-- button hiding (ns.RangeLost, hooked on them in Hide.lua), after which
-- every shown button switches its slot on again.
-- EnableActionRangeCheck takes plain slot numbers only, which these are.
local function checkRange(slot)
    if checked[slot] then return end
    if not (C_ActionBar and C_ActionBar.EnableActionRangeCheck) then return end
    checked[slot] = true
    C_ActionBar.EnableActionRangeCheck(slot, true)
end
ns.RangeChecked = checked
function ns.ForgetRangeChecks()
    for k in pairs(checked) do checked[k] = nil end
end

local function usableNow(slot)
    if C_ActionBar and C_ActionBar.IsUsableAction then return C_ActionBar.IsUsableAction(slot) end
    if IsUsableAction then return IsUsableAction(slot) end
    return true, false
end
local function inRangeNow(slot)
    if C_ActionBar and C_ActionBar.IsActionInRange then return C_ActionBar.IsActionInRange(slot) end
    if IsActionInRange then return IsActionInRange(slot) end
    return nil
end

local WHITE_C, GREY_C
-- The red icon's colour, opaque while range is checked and clear while it
-- isn't. The red key text's (KEY_ON, KEY_OFF, at the top) likewise.
local RED_ON = CreateColor(0.9, 0.2, 0.2, 1)
local RED_OFF = CreateColor(0.9, 0.2, 0.2, 0)
-- Usable: the icon white; not usable: grey; out of mana (or another
-- resource): blue, the game's own colours (ActionButton.lua, UpdateUsable).
-- With no values given (a full redraw, or a usable change the event could
-- not say which slots it was for), they are read now.
function Button:UpdateUsable(usable, noMana)
    local icon = self.frame.icon
    if not ns.host:GetDB().usable or not self.has then
        icon:SetVertexColor(1, 1, 1)
        self.mana:SetAlpha(0)
        return
    end
    if type(usable) == "nil" then usable, noMana = usableNow(self.slot) end
    -- Plain and usable: white, whatever noMana says (the game's order).
    if not isSecret(usable) and usable then
        icon:SetVertexColor(1, 1, 1)
        self.mana:SetAlpha(0)
        return
    end
    if isSecret(usable) then
        WHITE_C = WHITE_C or CreateColor(1, 1, 1, 1)
        GREY_C = GREY_C or CreateColor(0.4, 0.4, 0.4, 1)
        icon:SetVertexColorFromBoolean(usable, WHITE_C, GREY_C)
    else
        icon:SetVertexColor(0.4, 0.4, 0.4)
    end
    -- Out of mana covers the grey icon with the blue copy. The game only
    -- says "out of mana" of an action it also calls unusable; both secret,
    -- they can't be checked against each other, so a usable action with
    -- noMana would show blue (the game never sends that).
    alphaFrom(self.mana, noMana, 1, 0)
end

-- Out of range: red on the icon or on the key text ("Out of range"
-- setting), only while range is checked. inRange and checksRange come
-- from ACTION_RANGE_CHECK_UPDATE (either may be secret); with none given
-- they are read now, where nil means range can't be checked (no target).
function Button:UpdateRange(inRange, checks)
    local mode = ns.host:GetDB().range
    local icon, key = self.rangeIcon, self.rangeKey
    if mode ~= "icon" and mode ~= "hotkey" or not self.has then
        icon:SetAlpha(0)
        key:SetAlpha(0)
        return
    end
    checkRange(self.slot)
    if type(checks) == "nil" then
        inRange = inRangeNow(self.slot)
        checks = type(inRange) ~= "nil"
    end
    -- Plainly not checked: nothing red, and inRange means nothing.
    if not isSecret(checks) and not checks then
        icon:SetAlpha(0)
        key:SetAlpha(0)
        return
    end
    local shown, other, on, off = icon, key, RED_ON, RED_OFF
    if mode == "hotkey" then shown, other, on, off = key, icon, KEY_ON, KEY_OFF end
    other:SetAlpha(0)
    -- Checked: the vertex colour's alpha (1 checked, 0 not).
    if isSecret(checks) then
        shown:SetVertexColorFromBoolean(checks, on, off)
    else
        shown:SetVertexColor(on:GetRGBA())
    end
    if isSecret(inRange) then
        shown:SetAlphaFromBoolean(inRange, 0, 1)
    else
        -- Older clients answer 1 or 0.
        shown:SetAlpha((inRange == true or inRange == 1) and 0 or 1)
    end
end
