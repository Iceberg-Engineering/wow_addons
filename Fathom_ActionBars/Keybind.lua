-- Fathom_ActionBars: keybind mode (roadmap 2.8). Point at one of Fathom's
-- buttons and press a key (with Shift, Ctrl, Alt or Cmd if you like), a
-- mouse button or the wheel: the key is bound to that button's game binding
-- (ACTIONBUTTON1, MULTIACTIONBAR1BUTTON3, BONUSACTIONBUTTON2, ...), so it is
-- the same key the game's own bar would use and it shows in the game's Key
-- Bindings too. Bars 9 and 10, which have no game bar, use Fathom's own
-- bindings (FATHOM_ACTIONBAR9BUTTON1 and on, Fathom/Bindings.xml), listed
-- under Fathom in the game's Key Bindings. This is the one place Fathom changes the player's own key
-- bindings, on purpose (Fathom's bars otherwise only add override bindings).
-- Right-click a button to clear its keys. Escape ends the mode, over a
-- button or not (players press Escape to leave a mode; it never clears).
-- Out of combat only: key bindings can't change in combat, so the mode
-- ends when combat starts.

local _, ns = ...
local host = ns.host
local L = host.L

local Keybind = {}
ns.Keybind = Keybind

-- Keys that only change another key.
local MODIFIERS = { LSHIFT = true, RSHIFT = true, LCTRL = true, RCTRL = true, LALT = true, RALT = true,
    LMETA = true, RMETA = true, UNKNOWN = true }

local binder, dialog, target, held

-- The key as the game names it, with its modifiers in the game's order.
function Keybind.KeyName(key)
    local out = ""
    if IsAltKeyDown() then out = out .. "ALT-" end
    if IsControlKeyDown() then out = out .. "CTRL-" end
    if IsShiftKeyDown() then out = out .. "SHIFT-" end
    if IsMetaKeyDown and IsMetaKeyDown() then out = out .. "META-" end
    return out .. key
end

-- A key in the player's words ("Mouse Wheel Up", not MOUSEWHEELUP).
local function keyText(key)
    return GetBindingText and GetBindingText(key) or key
end

local function command(btn)
    return btn.bar.def.binding .. btn.index
end

local function buttonName(btn)
    return L["%s button %d"]:format(btn.bar.def.label, btn.index)
end

local function save()
    SaveBindings(GetCurrentBindingSet())
end

-- Bind key to the button's command. The key's old use, if any, loses it
-- (the game allows one use per key), and the message says which.
function Keybind.Bind(btn, key)
    if InCombatLockdown() then return false end
    local cmd = command(btn)
    local before = GetBindingAction and GetBindingAction(key) or ""
    if not SetBinding(key, cmd) then
        host:Print(L["Couldn't bind %s."]:format(keyText(key)))
        return false
    end
    save()
    local line = L["%s now presses %s."]:format(keyText(key), buttonName(btn))
    if before ~= "" and before ~= cmd then
        line = line .. " " .. L["It was used for %s."]:format(GetBindingName and GetBindingName(before) or before)
    end
    host:Print(line)
    return true
end

-- Clear every key of the button's command.
function Keybind.Clear(btn)
    if InCombatLockdown() then return false end
    local keys = { GetBindingKey(command(btn)) }
    if #keys == 0 then
        host:Print(L["%s has no keys to clear."]:format(buttonName(btn)))
        return true
    end
    for _, key in ipairs(keys) do SetBinding(key) end
    save()
    host:Print(L["Keys cleared from %s."]:format(buttonName(btn)))
    return true
end

local function showTip()
    if not target then return end
    local keys = { GetBindingKey(command(target)) }
    for i, k in ipairs(keys) do keys[i] = keyText(k) end
    GameTooltip:SetOwner(binder, "ANCHOR_RIGHT")
    GameTooltip:SetText(buttonName(target), 1, 1, 1)
    GameTooltip:AddLine(#keys > 0 and table.concat(keys, ", ") or L["No key yet."], 0.8, 0.8, 0.8)
    GameTooltip:Show()
end

local function onKey(key)
    -- Escape ends the mode, whatever the pointer is over.
    if key == "ESCAPE" then
        Keybind.Stop()
        return
    end
    if not target or MODIFIERS[key] then return end
    -- The screenshot key keeps taking screenshots, as in the game's window.
    if key == "PRINTSCREEN" or (GetBindingAction and (GetBindingAction(key) == "SCREENSHOT"
        or GetBindingAction(Keybind.KeyName(key)) == "SCREENSHOT")) then
        if Screenshot then Screenshot() end
        return
    end
    local name = Keybind.KeyName(key)
    if held == name then return end -- a held key repeats
    held = name
    Keybind.Bind(target, name)
    showTip()
end

local function makeBinder()
    binder = CreateFrame("Button", nil, UIParent)
    binder:SetFrameStrata("DIALOG")
    binder:EnableMouse(true) -- clicks never reach the button under it
    binder:EnableKeyboard(true)
    binder:EnableMouseWheel(true)
    binder:RegisterForClicks("AnyUp")
    binder.fill = binder:CreateTexture(nil, "OVERLAY")
    binder.fill:SetAllPoints()
    binder.fill:SetTexture("Interface\\Buttons\\WHITE8x8")
    binder:SetScript("OnKeyDown", function(_, key) onKey(key) end)
    binder:SetScript("OnKeyUp", function() held = nil end)
    binder:SetScript("OnMouseWheel", function(_, delta)
        held = nil
        onKey(delta > 0 and "MOUSEWHEELUP" or "MOUSEWHEELDOWN")
    end)
    -- Middle and side buttons bind; right-click clears the button's keys;
    -- a plain left click stays a click.
    binder:SetScript("OnClick", function(_, mouse)
        held = nil
        if mouse == "RightButton" then
            if target and Keybind.Clear(target) then showTip() end
        elseif mouse == "MiddleButton" then
            onKey("BUTTON3")
        else
            local n = tonumber(mouse:match("^Button(%d+)$"))
            if n and n >= 4 then onKey("BUTTON" .. n) end
        end
    end)
    -- The mouse moves onto the binder from the button: the tip is drawn
    -- here (the button's own leave hides any tip it owned).
    binder:SetScript("OnEnter", showTip)
    binder:SetScript("OnLeave", function()
        binder:Hide()
        target, held = nil, nil
        GameTooltip:Hide()
    end)
    binder:Hide()
end

local function makeDialog()
    local Kit = host:Kit()
    dialog = CreateFrame("Frame", "FathomKeybindDialog", UIParent)
    dialog:SetFrameStrata("DIALOG")
    dialog:SetSize(400, 84)
    dialog:SetPoint("TOP", UIParent, "TOP", 0, -120)
    local bg = Kit.Fill(dialog, "surface")
    bg:SetAllPoints()
    Kit.Border(dialog, "line2")
    dialog.text = dialog:CreateFontString(nil, "OVERLAY")
    host:SetFont(dialog.text, "body", 12)
    dialog.text:SetPoint("TOPLEFT", 12, -10)
    dialog.text:SetPoint("TOPRIGHT", -12, -10)
    dialog.text:SetJustifyH("LEFT")
    dialog.text:SetText(L["Keybind mode is on. Point at one of {name}'s buttons and press a key to use for it. Right-click a button to clear its keys. Press Escape or Done to end keybind mode."])
    dialog.done = Kit.Button(dialog, L["Done"], function() Keybind.Stop() end, { primary = true, width = 80 })
    dialog.done:SetPoint("BOTTOMRIGHT", -10, 10)
    -- Tall enough for the wrapped text and the Done button under it.
    dialog.text:SetWidth(376)
    dialog:SetHeight(math.max(84, 10 + (dialog.text:GetStringHeight() or 0) + 8 + (dialog.done:GetHeight() or 24) + 10))
    -- Escape with no button pointed at closes it like any window (over a
    -- button, the binder takes Escape and ends the mode itself).
    table.insert(UISpecialFrames, "FathomKeybindDialog")
    dialog:SetScript("OnHide", function() if Keybind.on then Keybind.Stop() end end)
    dialog:Hide()
end

-- Pointing at a button while the mode is on: the binder covers it.
local function onEnter(btn)
    if not Keybind.on then return end
    target, held = btn, nil
    binder:ClearAllPoints()
    binder:SetAllPoints(btn.frame)
    binder.fill:SetVertexColor(host:Color("accent"))
    binder.fill:SetAlpha(0.35)
    binder:Show()
    showTip()
end

local hooked = {}
local function hookAll()
    for _, bar in pairs(ns.bars) do
        for _, btn in ipairs(bar.buttons) do
            if not hooked[btn] then
                hooked[btn] = true
                btn.frame:HookScript("OnEnter", function() onEnter(btn) end)
            end
        end
    end
end
Keybind.HookAll = hookAll

local function showEmpty(on)
    ns.bindGrid = on -- empty buttons show, so they can get keys too
    for _, bar in pairs(ns.bars) do bar:Each("UpdateShown") end
    -- Bars faded until pointed at show while the mode is on.
    ns.UpdateFades()
end

function Keybind.Start()
    if InCombatLockdown() then
        host:Print(L["Keybind mode can't start in combat."])
        return false
    end
    if not binder then makeBinder() end
    if not dialog then makeDialog() end
    hookAll()
    Keybind.on = true
    showEmpty(true)
    dialog:Show()
    return true
end

function Keybind.Stop()
    Keybind.on = false
    target, held = nil, nil
    if binder then binder:Hide() end
    if dialog and dialog:IsShown() then dialog:Hide() end
    showEmpty(false)
end

function Keybind.Toggle()
    if Keybind.on then Keybind.Stop() else Keybind.Start() end
end

-- Combat ends the mode (bindings can't change in it).
local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_REGEN_DISABLED")
events:SetScript("OnEvent", function()
    if Keybind.on then
        Keybind.Stop()
        host:Print(L["Keybind mode has ended because combat started."])
    end
end)

-- /fathom bind, where the core offers module commands.
if Fathom.AddCommand then
    Fathom.AddCommand("bind", "/fathom bind", "keybind mode: point at an action button and press a key", function()
        Keybind.Toggle()
    end)
end
