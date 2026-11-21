-- SealBark alert: a small box with a pulsing orange edge that says
-- "No Seal!" (or "No Aura!") while you fight without one. Display only. Drag it while
-- unlocked; when locked it lets clicks through.

local _, ns = ...

local ICON = "Interface\\Icons\\Ability_ThunderBolt" -- Seal of Righteousness
local AURA_ICON = "Interface\\Icons\\Spell_Holy_DevotionAura"
local MIN_SCALE, MAX_SCALE = 0.5, 3
local box, testTimer

local function clampScale(scale)
    scale = tonumber(scale) or 1
    return math.max(MIN_SCALE, math.min(MAX_SCALE, math.floor(scale * 10 + 0.5) / 10))
end

-- Position in screen terms (centre, unscaled), so it stays put when resized.
local function savePosition(f)
    local x, y = f:GetCenter()
    if not x then return end
    local s = f:GetScale()
    ns.GetDB().alertPos = { x * s, y * s }
end

local function applyPosition(f)
    local pos = ns.GetDB().alertPos
    local s = f:GetScale()
    f:ClearAllPoints()
    if pos then
        f:SetPoint("CENTER", UIParent, "BOTTOMLEFT", pos[1] / s, pos[2] / s)
    else
        f:SetPoint("TOP", UIParent, "TOP", 0, -160 / s)
    end
end

local function applyLock(f)
    f:EnableMouse(not ns.GetDB().locked)
end

local function build()
    local UI = ns.UI
    local f = CreateFrame("Frame", "SealBarkAlert", UIParent)
    f:SetSize(220, 44)
    f:SetFrameStrata("HIGH")
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        savePosition(self)
    end)
    f:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:SetText("SealBark: " .. (self.text:GetText() or "No Seal!"))
        if self.kind ~= "aura" then
            GameTooltip:AddLine(ns.GetDB().judgementUsesSeal
                and "Cast a Seal. Judgement uses it up, so seal again after you judge."
                or "Cast a Seal.", 1, 1, 1, true)
        end
        if self.kind ~= "seal" then
            GameTooltip:AddLine("Turn on one of your Auras (Devotion, Retribution, ...).", 1, 1, 1, true)
        end
        GameTooltip:AddLine("Drag to move. /sealbark lock makes it click-through again.", 0.7, 0.7, 0.7, true)
        GameTooltip:Show()
    end)
    f:SetScript("OnLeave", function() GameTooltip:Hide() end)

    UI.fill(f, "BACKGROUND", UI.BG, 0.92):SetAllPoints()
    UI.border(f, UI.LINE2)

    -- Orange edge that pulses while the alert is up.
    local glow = CreateFrame("Frame", nil, f)
    glow:SetAllPoints()
    UI.border(glow, UI.ACCENT)
    local bar = UI.fill(glow, "ARTWORK", UI.ACCENT)
    bar:SetPoint("TOPLEFT", 1, -1); bar:SetPoint("BOTTOMLEFT", 1, 1); bar:SetWidth(3)
    local pulse = glow:CreateAnimationGroup()
    pulse:SetLooping("BOUNCE")
    local fade = pulse:CreateAnimation("Alpha")
    fade:SetFromAlpha(1)
    fade:SetToAlpha(0.25)
    fade:SetDuration(0.5)
    f.pulse = pulse

    local icon = f:CreateTexture(nil, "ARTWORK")
    icon:SetSize(28, 28)
    icon:SetPoint("LEFT", f, "LEFT", 10, 0)
    icon:SetTexture(ICON)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    f.icon = icon

    f.text = UI.text(f, "bodyBold", 14, UI.INK)
    f.text:SetPoint("TOPLEFT", icon, "TOPRIGHT", 9, 0)
    f.text:SetText("No Seal!")
    f.sub = UI.text(f, "body", 10.5, UI.MUTED)
    f.sub:SetPoint("BOTTOMLEFT", icon, "BOTTOMRIGHT", 9, 0)
    f.sub:SetText("Seal up before you swing")

    f:SetScale(clampScale(ns.GetDB().scale))
    applyPosition(f)
    applyLock(f)
    f:Hide()
    return f
end

local WORDS = {
    seal = { "No Seal!", "Seal up before you swing" },
    aura = { "No Aura!", "Turn on Devotion or another Aura" },
    both = { "No Seal or Aura!", "Pick an Aura and seal up" },
}

local function setWords(kind)
    local w = WORDS[kind] or WORDS.seal
    box.kind = kind
    box.text:SetText(""); box.text:SetText(w[1])
    box.sub:SetText(""); box.sub:SetText(w[2])
    box.icon:SetTexture(kind == "aura" and AURA_ICON or ICON)
end

local function show(kind)
    box = box or build()
    if box.kind ~= kind then setWords(kind) end
    if box:IsShown() then return end
    box:Show()
    box.pulse:Play()
    -- Set the words again in case the font was still loading.
    C_Timer.After(0.3, function() setWords(box.kind) end)
end

local function hide()
    if box then
        box.pulse:Stop()
        box:Hide()
    end
end

-- missing: { seal = bool, aura = bool } from ns.Evaluate.
function ns.ShowAlert(missing)
    if testTimer then testTimer:Cancel(); testTimer = nil end
    missing = missing or { seal = true }
    show(missing.seal and missing.aura and "both" or missing.aura and "aura" or "seal")
end

function ns.HideAlert()
    if not testTimer then hide() end
end

-- Shows the alert for a few seconds (and leaves it alone if a real alert
-- takes over).
function ns.TestAlert()
    show("seal")
    if testTimer then testTimer:Cancel() end
    testTimer = C_Timer.NewTimer(5, function()
        testTimer = nil
        if not ns.IsAlerting() then hide() end
    end)
end

function ns.SetAlertScale(scale)
    scale = clampScale(scale)
    ns.GetDB().scale = scale
    if box then
        if ns.GetDB().alertPos then savePosition(box) end
        box:SetScale(scale)
        applyPosition(box)
    end
    return scale
end

function ns.ResetAlertPosition()
    if box then applyPosition(box) end
end

ns.GetAlertFrame = function() return box end

local previous = ns.OnOptionsChanged
function ns.OnOptionsChanged(key)
    if previous then previous(key) end
    if box and key == "locked" then applyLock(box) end
end
