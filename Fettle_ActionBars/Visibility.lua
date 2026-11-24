-- Fettle_ActionBars: when each bar shows (Linus, 2026-11-24). Per bar, the
-- setting `visibility`:
--   always      shown (the default)
--   combat      in combat only
--   nocombat    out of combat only
--   mouseover   shown, but faded until the pointer is over the bar
--   hidden      never shown (its keys still work)
--   custom      the macro conditions the player wrote (visibilityCustom),
--               such as "[combat][harm] show; hide"
-- All of it is the bar's secure visibility driver, so it follows combat in
-- combat. The bar's own hides come first (def.hides, or HIDES: pet battles
-- and the game's vehicle and override bars), so no choice can bring the
-- bar over those. The driver changes out of combat only (a setting changed
-- in combat lands when it ends). While Edit Mode is open every bar that is
-- on shows, whatever its choice.
-- The mouseover fade is alpha only, on Fettle's own header (SetAlpha is
-- allowed in combat): hooks on the header's and its buttons' OnEnter and
-- OnLeave, no polling. The header takes the mouse while the bar fades, so
-- the gaps between buttons count as the bar, and the bar fades once the
-- pointer is over neither.

local _, ns = ...
local host = ns.host
local L = host.L
local Bar = ns.Bar

ns.HIDES = "[petbattle] hide; [overridebar] hide; [vehicleui] hide; "

ns.VISIBILITY = {
    { value = "always", text = L["Always"] },
    { value = "combat", text = L["In combat only"] },
    { value = "nocombat", text = L["Out of combat only"] },
    { value = "mouseover", text = L["On mouseover"] },
    { value = "hidden", text = L["Hidden"] },
    { value = "custom", text = L["Custom"] },
}

-- What each choice adds after the bar's own hides. Mouseover shows the
-- bar: the fade is alpha.
local WHEN = {
    always = "show", combat = "[combat] show; hide", nocombat = "[combat] hide; show",
    mouseover = "show", hidden = "hide",
}
ns.VISIBILITY_WHEN = WHEN

-- The faded bar's alpha.
ns.FADED = 0

local function trim(s)
    return (s:gsub("^%s+", ""):gsub("%s+$", ""))
end

-- A custom string, checked: clauses split by ";", each any number of
-- [conditions] and then "show" or "hide". Returns the string to use (with
-- a plain "show" at the end when no clause is plain, so the driver always
-- picks one), or nil when it is empty or not the right shape. The game's
-- own parser (SecureCmdOptionParse) reads it too, in a pcall, and an
-- error or an answer other than show or hide also makes it not valid; but
-- the game reads most mistakes without complaint (a misspelt condition
-- most likely just never matches), so only the shape check is sure.
-- Answers are kept per string: the fade asks on every hover, and the
-- game's parser runs once per string a player writes.
local checked = {} -- [text] = the string to use, or false
local check
function ns.CheckVisibility(text)
    if type(text) ~= "string" then return nil end
    local known = checked[text]
    if known == nil then
        known = check(text) or false
        checked[text] = known
    end
    return known or nil
end
function check(text)
    text = trim(text)
    if text == "" or #text > 255 then return nil end
    local clauses, plain = {}, false
    for part in (text .. ";"):gmatch("([^;]*);") do
        part = trim(part)
        if part ~= "" then
            local rest, conds = part, false
            while rest:sub(1, 1) == "[" do
                local close = rest:find("]", 2, true)
                if not close or rest:sub(2, close - 1):find("[", 1, true) then return nil end
                rest = trim(rest:sub(close + 1))
                conds = true
            end
            if rest ~= "show" and rest ~= "hide" then return nil end
            if not conds then plain = true end
            clauses[#clauses + 1] = part
        end
    end
    if #clauses == 0 then return nil end
    if not plain then clauses[#clauses + 1] = "show" end
    local out = table.concat(clauses, "; ")
    if SecureCmdOptionParse then
        local ok, v = pcall(SecureCmdOptionParse, out)
        if not ok or (v ~= nil and v ~= "show" and v ~= "hide") then return nil end
    end
    return out
end

-- Edit Mode open (the core's EDIT_MODE): every bar shows. It may already
-- be open when this loads on demand.
local editing = Fettle.EditMode and Fettle.EditMode.IsActive and Fettle.EditMode.IsActive() == true or false

-- The bar's choice in use: a custom string that is empty or not valid is
-- Always.
function Bar:Visibility()
    local s = self:Settings()
    local v = s.visibility
    if v == "custom" then return ns.CheckVisibility(s.visibilityCustom) and "custom" or "always" end
    return WHEN[v] and v or "always"
end

function Bar:VisibilityDriver()
    local hides = self.def.hides or ns.HIDES
    if editing then return hides .. "show" end
    local v = self:Visibility()
    if v == "custom" then return hides .. ns.CheckVisibility(self:Settings().visibilityCustom) end
    return hides .. WHEN[v]
end

-- The driver and whether the header takes the mouse (for the fade). Out
-- of combat only: called from Bar:Enable's and ApplyVisibility's
-- out-of-combat calls.
function Bar:RegisterVisibility()
    RegisterStateDriver(self.header, "visibility", self:VisibilityDriver())
    self.header:EnableMouse(self:Visibility() == "mouseover" and not editing)
end

-- A visibility setting changed, or Edit Mode opened or closed.
function Bar:ApplyVisibility()
    host:RunOutOfCombat(function()
        if self.on then self:RegisterVisibility() end
    end, "visibility." .. self.key)
    self:UpdateFade()
end

-- Whether the pointer is over the bar or one of its shown buttons.
function Bar:MouseIsOver()
    if self.header:IsMouseOver() then return true end
    for _, btn in ipairs(self.buttons) do
        if btn.frame:IsShown() and btn.frame:IsMouseOver() then return true end
    end
    return false
end

-- Faded only with mouseover chosen, Edit Mode and keybind mode closed, and
-- the pointer away from the bar.
function Bar:UpdateFade()
    local faded = self.on and not editing and not (ns.Keybind and ns.Keybind.on)
        and self:Visibility() == "mouseover" and not self:MouseIsOver()
    self.header:SetAlpha(faded and ns.FADED or 1)
end

-- Hooks on one of the bar's own frames (its header or a button).
function Bar:HookFade(frame)
    frame:HookScript("OnEnter", function() self.header:SetAlpha(1) end)
    frame:HookScript("OnLeave", function() self:UpdateFade() end)
    -- Hidden while pointed at (a driver), the bar gets no OnLeave: it
    -- fades or not again when it shows.
    if frame == self.header then frame:HookScript("OnShow", function() self:UpdateFade() end) end
end

function ns.UpdateFades()
    for _, bar in pairs(ns.bars or {}) do bar:UpdateFade() end
end

host:On("EDIT_MODE", function(_, on)
    editing = on == true
    for _, bar in pairs(ns.bars or {}) do bar:ApplyVisibility() end
end)
