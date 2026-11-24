-- Fettle_ActionBars: keybind mode (roadmap 2.8). Point at one of Fettle's
-- buttons and press a key (with Shift, Ctrl or Alt if you like), a mouse
-- button or the wheel: the key is bound to that button's game binding
-- (ACTIONBUTTON1, MULTIACTIONBAR1BUTTON3, BONUSACTIONBUTTON2, ...), so it is
-- the same key the game's own bar would use and it shows in the game's Key
-- Bindings too. Escape clears the button's keys. Out of combat only: key
-- bindings can't change in combat, so the mode ends when combat starts.

local _, ns = ...
local host = ns.host

local Keybind = {}
ns.Keybind = Keybind

-- Keys that only change another key.
local MODIFIERS = { LSHIFT = true, RSHIFT = true, LCTRL = true, RCTRL = true, LALT = true, RALT = true,
    LMETA = true, RMETA = true, UNKNOWN = true }
-- Mouse buttons that stay clicks (binding them would take over clicking).
local MOUSE = { MiddleButton = "BUTTON3", Button4 = "BUTTON4", Button5 = "BUTTON5" }

local binder, dialog, target

-- The key as the game names it, with its modifiers.
function Keybind.KeyName(key)
    local out = ""
    if IsAltKeyDown() then out = out .. "ALT-" end
    if IsControlKeyDown() then out = out .. "CTRL-" end
    if IsShiftKeyDown() then out = out .. "SHIFT-" end
    return out .. key
end

local function command(btn)
    return btn.bar.def.binding .. btn.index
end

local function save()
    SaveBindings(GetCurrentBindingSet())
end

-- Bind key to the button's command (dropping the key's old use).
function Keybind.Bind(btn, key)
    if InCombatLockdown() then return false end
    SetBinding(key, command(btn))
    save()
    host:Print(host.L["%s bound to %s."]:format(key, host.L["%s button %d"]:format(btn.bar.def.label, btn.index)))
    return true
end

-- Clear every key of the button's command.
function Keybind.Clear(btn)
    if InCombatLockdown() then return false end
    for _, key in ipairs({ GetBindingKey(command(btn)) }) do SetBinding(key) end
    save()
    host:Print(host.L["Keys cleared from %s."]:format(host.L["%s button %d"]:format(btn.bar.def.label, btn.index)))
    return true
end

local function onKey(key)
    if not target or MODIFIERS[key] then return end
    if key == "ESCAPE" then
        Keybind.Clear(target)
    else
        Keybind.Bind(target, Keybind.KeyName(key))
    end
end

local function makeBinder()
    binder = CreateFrame("Button", nil, UIParent)
    binder:SetFrameStrata("DIALOG")
    binder:EnableKeyboard(true)
    binder:EnableMouseWheel(true)
    binder:RegisterForClicks("AnyUp")
    binder.fill = binder:CreateTexture(nil, "OVERLAY")
    binder.fill:SetAllPoints()
    binder.fill:SetTexture("Interface\\Buttons\\WHITE8x8")
    binder:SetScript("OnKeyDown", function(_, key) onKey(key) end)
    binder:SetScript("OnMouseWheel", function(_, delta) onKey(delta > 0 and "MOUSEWHEELUP" or "MOUSEWHEELDOWN") end)
    binder:SetScript("OnClick", function(_, mouse) if MOUSE[mouse] then onKey(MOUSE[mouse]) end end)
    binder:SetScript("OnLeave", function()
        binder:Hide()
        target = nil
        GameTooltip:Hide()
    end)
    binder:Hide()
end

local function makeDialog()
    local Kit = host:Kit()
    dialog = CreateFrame("Frame", nil, UIParent)
    dialog:SetFrameStrata("DIALOG")
    dialog:SetSize(380, 74)
    dialog:SetPoint("TOP", UIParent, "TOP", 0, -120)
    local bg = Kit.Fill(dialog, "surface")
    bg:SetAllPoints()
    Kit.Border(dialog, "line2")
    dialog.text = dialog:CreateFontString(nil, "OVERLAY")
    host:SetFont(dialog.text, "body", 12)
    dialog.text:SetPoint("TOPLEFT", 12, -10)
    dialog.text:SetPoint("TOPRIGHT", -12, -10)
    dialog.text:SetJustifyH("LEFT")
    dialog.text:SetText("Keybind mode: point at a button and press a key. Escape clears its keys.")
    dialog.done = Kit.Button(dialog, "Done", function() Keybind.Stop() end, { primary = true, width = 80 })
    dialog.done:SetPoint("BOTTOMRIGHT", -10, 10)
    dialog:Hide()
end

-- Pointing at a button while the mode is on: the binder covers it.
local function onEnter(btn)
    if not Keybind.on then return end
    target = btn
    binder:ClearAllPoints()
    binder:SetAllPoints(btn.frame)
    binder.fill:SetVertexColor(host:Color("accent"))
    binder.fill:SetAlpha(0.35)
    binder:Show()
    local keys = { GetBindingKey(command(btn)) }
    GameTooltip:SetOwner(binder, "ANCHOR_RIGHT")
    GameTooltip:SetText(host.L["%s button %d"]:format(btn.bar.def.label, btn.index), 1, 1, 1)
    GameTooltip:AddLine(#keys > 0 and table.concat(keys, ", ") or "No key", 0.8, 0.8, 0.8)
    GameTooltip:Show()
end

local hooked = {}
function Keybind.Start()
    if InCombatLockdown() then
        host:Print(host.L["Keybind mode can't start in combat."])
        return false
    end
    if not binder then makeBinder() end
    if not dialog then makeDialog() end
    for _, bar in pairs(ns.bars) do
        for _, btn in ipairs(bar.buttons) do
            if not hooked[btn] then
                hooked[btn] = true
                btn.frame:HookScript("OnEnter", function() onEnter(btn) end)
            end
        end
    end
    Keybind.on = true
    ns.grid = true -- empty buttons show, so they can get keys too
    for _, bar in pairs(ns.bars) do bar:Each("UpdateShown") end
    dialog:Show()
    return true
end

function Keybind.Stop()
    Keybind.on = false
    target = nil
    if binder then binder:Hide() end
    if dialog then dialog:Hide() end
    ns.grid = false
    for _, bar in pairs(ns.bars) do bar:Each("UpdateShown") end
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
        host:Print(host.L["Keybind mode ended: combat started."])
    end
end)

-- /fettle bind, where the core offers module commands.
if Fettle.AddCommand then
    Fettle.AddCommand("bind", "/fettle bind", "keybind mode: point at an action button and press a key", function()
        Keybind.Toggle()
    end)
end
