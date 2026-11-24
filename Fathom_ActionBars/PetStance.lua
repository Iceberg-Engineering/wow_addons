-- Fathom_ActionBars: pet and stance buttons (roadmap 2.6). Same frames as
-- the action buttons (Button.Create), with their own secure type and what
-- they show:
--   - pet: type "pet" on pet action 1..10; right-click toggles autocast
--   - stance: type "spell" with the form's spell, set out of combat when
--     the forms change (forms never change in combat)
-- Cooldowns: plain times when they can be read; while they are secret,
-- the spell's duration object where the client has one.

local _, ns = ...
local Button = ns.Button

local function setCooldown(cd, spellID, start, duration)
    -- Plain times whenever they can be read (pet spells' cooldowns are the
    -- pet's, which the spell duration object may not cover).
    if Fathom.Secret.NoneSecret(start, duration) then
        cd:SetCooldown(start or 0, duration or 0) -- secret-ok: checked just above
        return
    end
    -- Secret (in combat): the spell's duration object, where the client has one.
    if spellID and C_Spell and C_Spell.GetSpellCooldownDuration and cd.SetCooldownFromDurationObject then
        local ok, d = pcall(C_Spell.GetSpellCooldownDuration, spellID)
        if ok and d then pcall(cd.SetCooldownFromDurationObject, cd, d) end
    end
end
local function nothing() end

---------------------------------------------------------------------------
-- Pet
---------------------------------------------------------------------------

local PetButton = setmetatable({}, { __index = Button })
PetButton.__index = PetButton
ns.PetButton = PetButton

function ns.NewPetButton(bar, index)
    local self, b = Button.Create(PetButton, bar, index)
    b:SetAttribute("type", "pet")
    b:SetAttribute("action", index)
    -- Right-click toggles autocast, as on the game's pet bar, instead of
    -- casting (an empty type does nothing; "*" covers modified clicks).
    -- Buttons take both the press and the release (Button:RegisterClicks),
    -- so the toggle runs on the release only.
    b:SetAttribute("*type2", "")
    b:HookScript("PostClick", function(_, mouse, down)
        if mouse == "RightButton" and not down then TogglePetAutocast(index) end
    end)
    self.autocast = b:CreateTexture(nil, "OVERLAY")
    self.autocast:SetTexture("Interface\\Buttons\\WHITE8x8")
    self.autocast:SetPoint("BOTTOMLEFT", b.icon, "BOTTOMLEFT")
    self.autocast:SetPoint("BOTTOMRIGHT", b.icon, "BOTTOMRIGHT")
    self.autocast:SetHeight(3)
    b:SetScript("OnDragStart", function()
        if InCombatLockdown() then return end
        if GetCVarBool("lockActionBars") and not IsModifiedClick("PICKUPACTION") then return end
        PickupPetAction(index)
    end)
    b:SetScript("OnReceiveDrag", function()
        if InCombatLockdown() then return end
        if GetCursorInfo() == "petaction" then PickupPetAction(index) end
    end)
    b:HookScript("OnEnter", function()
        if not GetPetActionInfo(index) then return end
        GameTooltip:SetOwner(b, "ANCHOR_RIGHT")
        GameTooltip:SetPetAction(index)
        GameTooltip:Show()
    end)
    self:Style()
    return self
end

function PetButton:Style()
    Button.Style(self)
    if self.autocast then self.autocast:SetVertexColor(ns.host:Color("accent")) end
end

function PetButton:Update()
    local b, i = self.frame, self.index
    local name, texture, isToken, isActive, _, autoCastEnabled, spellID = GetPetActionInfo(i)
    if texture then
        b.icon:SetTexture(isToken and _G[texture] or texture)
        b.icon:Show()
    else
        b.icon:Hide()
    end
    b:SetAlpha((name or ns.grid or ns.petGrid or ns.bindGrid or ns.host:GetDB().showEmpty) and 1 or 0)
    b:SetChecked(isActive and true or false)
    self.autocast:SetShown(autoCastEnabled and true or false)
    b.count:SetText("")
    b.macro:SetText("")
    if name then setCooldown(b.cooldown, spellID, GetPetActionCooldown(i)) else b.cooldown:Clear() end
end
-- PET_BAR_UPDATE_COOLDOWN: the cooldown only (R2.12).
function PetButton:UpdatePetCooldown()
    local b, i = self.frame, self.index
    local name, _, _, _, _, _, spellID = GetPetActionInfo(i)
    if name then setCooldown(b.cooldown, spellID, GetPetActionCooldown(i)) else b.cooldown:Clear() end
end
-- The action bars' busiest events (every global cooldown, every state
-- change) are not about pet or stance buttons, which have their own.
PetButton.UpdateState = nothing
PetButton.UpdateCooldown = nothing
-- Range and usable colouring are the action buttons' (2.7).
PetButton.UpdateRange = nothing
PetButton.UpdateUsable = nothing
PetButton.UpdateShown = PetButton.Update

---------------------------------------------------------------------------
-- Stance
---------------------------------------------------------------------------

local StanceButton = setmetatable({}, { __index = Button })
StanceButton.__index = StanceButton
ns.StanceButton = StanceButton

function ns.NewStanceButton(bar, index)
    local self, b = Button.Create(StanceButton, bar, index)
    b:SetAttribute("type", "spell")
    b:HookScript("OnEnter", function()
        if index > GetNumShapeshiftForms() then return end
        GameTooltip:SetOwner(b, "ANCHOR_RIGHT")
        GameTooltip:SetShapeshift(index)
        GameTooltip:Show()
    end)
    self:Style()
    return self
end

function StanceButton:Update()
    local b, i = self.frame, self.index
    local texture, isActive, isCastable, spellID
    if i <= GetNumShapeshiftForms() then
        texture, isActive, isCastable, spellID = GetShapeshiftFormInfo(i)
    end
    if texture then
        b.icon:SetTexture(texture)
        b.icon:SetDesaturated(not isCastable)
        b.icon:Show()
    else
        b.icon:Hide()
    end
    b:SetAlpha(texture and 1 or 0)
    b:SetChecked(isActive and true or false)
    b.count:SetText("")
    b.macro:SetText("")
    if texture then setCooldown(b.cooldown, spellID, GetShapeshiftFormCooldown(i)) else b.cooldown:Clear() end
    -- The spell the button casts: set out of combat (forms don't change in
    -- combat; a change queued then lands when it ends).
    -- A button past the last form casts nothing (its key still clicks it).
    if not texture then spellID = false end
    if spellID ~= nil and spellID ~= self.spell then
        self.spell = spellID
        ns.host:RunOutOfCombat(function() b:SetAttribute("spell", spellID or nil) end, "stance." .. i)
    end
end
-- UPDATE_SHAPESHIFT_COOLDOWN (every global cooldown for classes with
-- forms): the cooldown only; UPDATE_SHAPESHIFT_USABLE: the grey only
-- (R2.12). Icon, check and spell follow UPDATE_SHAPESHIFT_FORM(S).
function StanceButton:UpdateFormCooldown()
    local b, i = self.frame, self.index
    if i > GetNumShapeshiftForms() then return end
    local texture, _, _, spellID = GetShapeshiftFormInfo(i)
    if texture then setCooldown(b.cooldown, spellID, GetShapeshiftFormCooldown(i)) else b.cooldown:Clear() end
end
function StanceButton:UpdateFormUsable()
    local i = self.index
    if i > GetNumShapeshiftForms() then return end
    local texture, _, isCastable = GetShapeshiftFormInfo(i)
    if texture then self.frame.icon:SetDesaturated(not isCastable) end
end
StanceButton.UpdateState = nothing
StanceButton.UpdateCooldown = nothing
StanceButton.UpdateRange = nothing
StanceButton.UpdateUsable = nothing
StanceButton.UpdateShown = StanceButton.Update
