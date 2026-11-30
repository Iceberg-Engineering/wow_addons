-- Fathom_ActionBars: one bar (action, pet or stance). A secure state header holds the buttons:
--   - visibility: hidden in pet battles and while the game shows its
--     override or vehicle bar (those stay the game's, DESIGN.md); the pet
--     bar only with a pet, the stance bar also with a possess bar hidden
--     (def.hides); else the player's choice (Visibility.lua)
--   - bar 1 only: a page driver, as the game's main bar pages: possess,
--     vehicle and override pages, the skyriding bar, bars 2 to 6 picked with
--     Shift+number or the page arrows, then stance and form pages
-- Page changes run in the secure snippet, so they work in combat. Layout,
-- showing the bar and key bindings are out of combat only.

local _, ns = ...
local host = ns.host

local Bar = {}
Bar.__index = Bar
ns.Bar = Bar

-- "possess" is resolved in the snippet to whichever special bar is up.
ns.PAGING = "[overridebar] possess; [vehicleui] possess; [possessbar] possess; [shapeshift] possess; "
    .. "[bonusbar:5] 11; [bar:2] 2; [bar:3] 3; [bar:4] 4; [bar:5] 5; [bar:6] 6; "
    .. "[bonusbar:1] 7; [bonusbar:2] 8; [bonusbar:3] 9; [bonusbar:4] 10; 1"

local ON_PAGE = [[
    local page = newstate
    if page == "possess" then
        if HasVehicleActionBar() then
            page = GetVehicleBarIndex()
        elseif HasOverrideActionBar() then
            page = GetOverrideBarIndex()
        elseif HasTempShapeshiftActionBar() then
            page = GetTempShapeshiftBarIndex()
        elseif HasBonusActionBar() then
            page = GetBonusBarIndex()
        else
            page = 12
        end
    end
    page = tonumber(page) or 1
    self:SetAttribute("page", page)
    control:ChildUpdate("page", page)
]]

-- Also keeps pressAndHoldAction for the new slot (Button:UpdatePressAndHold),
-- here because the page can change in combat, when only secure code may set
-- it; both calls are in the restricted environment (RestrictedEnvironment.lua).
local ON_CHILD_PAGE = [[
    local slot = (message - 1) * 12 + self:GetAttribute("index")
    self:SetAttribute("action", slot)
    local kind, id = GetActionInfo(slot)
    self:SetAttribute("pressAndHoldAction", (kind == "spell" and id and IsPressHoldReleaseSpell(id)) and true or false)
    self:CallMethod("Refresh")
]]

-- The header only: its buttons are made the first time the bar is switched
-- on (Bar:Build), so bars 6 to 10, off by default, cost nothing until a
-- player picks them (R2.12). The header is the Edit Mode mover either way.
function ns.NewBar(def)
    local header = CreateFrame("Frame", "FathomActionBars_" .. def.key, UIParent, "SecureHandlerStateTemplate")
    local self = setmetatable({ def = def, key = def.key, header = header, buttons = {} }, Bar)
    if def.paging then
        header:SetAttribute("_onstate-page", ON_PAGE)
    end
    header:Hide()
    self:HookFade(header)
    return self
end

-- Make the buttons, once. Secure frames and their attributes: out of
-- combat only, so a bar switched on in combat is made when it ends. The
-- combat queue keeps a repeated key's first place, so this bar's layout,
-- drivers or bindings queued earlier in that combat (another bar switched
-- on, UPDATE_BINDINGS) have run on no buttons by then: a late build lays
-- out, binds and draws the bar itself. A paging bar's new buttons start on
-- the page its driver has already picked.
function Bar:Build()
    if self.built then return end
    local queued = false
    local ran = host:RunOutOfCombat(function()
        if self.built then return end
        self.built = true
        local def = self.def
        local new = def.kind == "pet" and ns.NewPetButton or def.kind == "stance" and ns.NewStanceButton or ns.NewButton
        local page = def.paging and tonumber(self.header:GetAttribute("page"))
        for i = 1, def.count or 12 do
            local btn = new(self, i)
            self.buttons[i] = btn
            self:HookFade(btn.frame)
            if def.paging then
                btn.frame:SetAttribute("_childupdate-page", ON_CHILD_PAGE)
                if page then btn.frame:SetAttribute("action", (page - 1) * 12 + i) end
            end
        end
        -- Made after combat: what was queued for this bar before it ran on
        -- no buttons, so lay out, bind and draw now (out of combat here).
        if queued then
            self:Layout()
            self:Bind()
            self:Redraw()
        end
        if ns.Keybind and ns.Keybind.on then ns.Keybind.HookAll() end
    end, "build." .. self.key)
    queued = not ran
end

function Bar:Settings()
    return host:GetDB()[self.key]
end

-- Size, button grid and which buttons show. Out of combat only (secure).
function Bar:Layout()
    host:RunOutOfCombat(function()
        local s = self:Settings()
        local n = math.max(1, math.min(self.def.count or 12, s.buttons))
        -- The stance bar shows as many buttons as the character has forms.
        if self.def.kind == "stance" then n = math.max(1, math.min(n, GetNumShapeshiftForms())) end
        local perRow = math.max(1, math.min(n, s.perRow))
        local size, gap = s.size, s.spacing
        local rows = math.ceil(n / perRow)
        self.header:SetSize(perRow * size + (perRow - 1) * gap, rows * size + (rows - 1) * gap)
        for i, btn in ipairs(self.buttons) do
            local b = btn.frame
            b:SetSize(size, size)
            b:ClearAllPoints()
            local col, row = (i - 1) % perRow, math.floor((i - 1) / perRow)
            b:SetPoint("TOPLEFT", self.header, "TOPLEFT", col * (size + gap), -row * (size + gap))
            b:SetShown(i <= n)
            btn:RegisterClicks()
            -- The countdown numbers are sized from the button (2.7).
            btn:StyleCooldown()
        end
    end, "layout." .. self.key)
end

-- Fathom's bar on or off: the visibility and page drivers run only while
-- it is on. Out of combat only.
function Bar:Enable(on)
    self.on = on
    if on then self:Build() end
    host:RunOutOfCombat(function()
        if on then
            -- The game's buttons for these slots switch range checks off
            -- when they hide: watched (Hide.Watch), out of combat, once.
            ns.Hide.Watch(self.def)
            if self.def.paging then RegisterStateDriver(self.header, "page", ns.PAGING) end
            self:RegisterVisibility()
        else
            if self.def.paging then UnregisterStateDriver(self.header, "page") end
            UnregisterStateDriver(self.header, "visibility")
            self.header:Hide()
        end
    end, "enable." .. self.key)
    self:UpdateFade()
    self:Bind()
    self:Redraw()
end

-- The game's key bindings for this bar's buttons click Fathom's buttons
-- while Fathom's bar is on (override bindings, owned by the header, so
-- these never change the player's bindings; keybind mode, Keybind.lua,
-- does, on purpose). Out of combat only.
function Bar:Bind()
    host:RunOutOfCombat(function()
        ClearOverrideBindings(self.header)
        if not self.on then return end
        if ns.inPetBattle then return end
        local n = math.max(1, math.min(#self.buttons, self:Settings().buttons))
        for i, btn in ipairs(self.buttons) do
            if i > n then break end
            local keys = { GetBindingKey(self.def.binding .. i) }
            for _, key in ipairs(keys) do
                SetOverrideBindingClick(self.header, false, key, btn.frame:GetName())
            end
        end
    end, "bind." .. self.key)
end

function Bar:Update()
    if not self.on then return end
    for _, btn in ipairs(self.buttons) do btn:Update() end
end

-- The hotkey text of every button: only key bindings and the bar's
-- "Key bindings" setting change it, so it is not part of Update.
function Bar:UpdateHotkeys()
    for _, btn in ipairs(self.buttons) do btn:UpdateHotkey() end
end

-- Everything, hotkeys too: the bar switched on, a profile, a button count.
function Bar:Redraw()
    if not self.on then return end
    self:Update()
    self:UpdateHotkeys()
end

-- Buttons past the bar's button count are hidden: skipped.
function Bar:Each(method)
    if not self.on then return end
    local n = self:Settings().buttons
    for i, btn in ipairs(self.buttons) do
        if i > n then break end
        btn[method](btn)
    end
end

-- The key text's size on every button (not only those shown, so a button
-- count raised later shows it too).
function Bar:StyleHotkeys()
    for _, btn in ipairs(self.buttons) do btn:StyleHotkey() end
end

function Bar:Style()
    for _, btn in ipairs(self.buttons) do btn:Style() end
end
