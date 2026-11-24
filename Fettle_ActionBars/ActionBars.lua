-- Fettle_ActionBars: builds the bars, follows profile and theme changes,
-- updates the buttons from the game's events, and registers the settings
-- page and Edit Mode movers.

local _, ns = ...
local host = ns.host

local bars = {}
ns.bars = bars

local function apply()
    local db = host:GetDB()
    local hide = {}
    for _, def in ipairs(ns.BARS) do
        local bar = bars[def.key]
        local s = db[def.key]
        bar:Layout()
        bar:Enable(s.enabled)
        hide[def.key] = s.hideGame -- hidden with or without Fettle's
    end
    ns.Hide.Apply(hide)
end
ns.Apply = apply

for _, def in ipairs(ns.BARS) do
    local bar = ns.NewBar(def)
    bars[def.key] = bar
    host:AddMovable(bar.header, def.key, { label = def.label, point = def.point, x = def.x, y = def.y })
end

apply()
host:On("PROFILE_CHANGED", apply)
host:On("LIMITS_CHANGED", apply) -- a limit clamped a setting (Host:SetLimits)
host:On("THEME_CHANGED", function()
    for _, bar in pairs(bars) do bar:Style() end
end)

local function each(method)
    for _, def in ipairs(ns.BARS) do bars[def.key]:Each(method) end
end

-- Which buttons show a slot: all the slots of a bar that doesn't page,
-- and on bar 1 whatever its page is now.
local function updateSlot(slot)
    for _, def in ipairs(ns.BARS) do
        local bar = bars[def.key]
        if bar.on and not def.kind then
            for _, btn in ipairs(bar.buttons) do
                if btn.slot == slot then btn:Update() end
            end
        end
    end
end

local events = CreateFrame("Frame")
for _, e in ipairs({
    "PLAYER_ENTERING_WORLD", "ACTIONBAR_SLOT_CHANGED", "ACTIONBAR_PAGE_CHANGED", "UPDATE_BONUS_ACTIONBAR",
    "UPDATE_VEHICLE_ACTIONBAR", "UPDATE_OVERRIDE_ACTIONBAR", "UPDATE_SHAPESHIFT_FORM", "ACTIONBAR_UPDATE_COOLDOWN",
    "ACTIONBAR_UPDATE_STATE", "SPELL_UPDATE_CHARGES", "UPDATE_BINDINGS",
    "ACTIONBAR_SHOWGRID", "ACTIONBAR_HIDEGRID", "START_AUTOREPEAT_SPELL", "STOP_AUTOREPEAT_SPELL",
    "BAG_UPDATE_DELAYED", "PET_BATTLE_OPENING_START", "PET_BATTLE_CLOSE",
    -- Pet and stance bars.
    "PET_BAR_UPDATE", "PET_BAR_UPDATE_COOLDOWN", "PET_BAR_UPDATE_USABLE", "PET_UI_UPDATE", "PLAYER_CONTROL_LOST",
    "PLAYER_CONTROL_GAINED", "PET_BAR_SHOWGRID", "PET_BAR_HIDEGRID", "UPDATE_SHAPESHIFT_FORMS", "UPDATE_SHAPESHIFT_COOLDOWN", "UPDATE_SHAPESHIFT_USABLE",
}) do
    -- An event this client doesn't have is skipped rather than an error.
    pcall(events.RegisterEvent, events, e)
end
-- Events that only change what bar 1 shows (its page).
local PAGE = { ACTIONBAR_PAGE_CHANGED = true, UPDATE_BONUS_ACTIONBAR = true, UPDATE_VEHICLE_ACTIONBAR = true,
    UPDATE_OVERRIDE_ACTIONBAR = true, UPDATE_SHAPESHIFT_FORM = true }
pcall(events.RegisterUnitEvent, events, "UNIT_PET", "player")
pcall(events.RegisterUnitEvent, events, "UNIT_FLAGS", "pet")
local PET = { PET_BAR_UPDATE = true, PET_BAR_UPDATE_COOLDOWN = true, PET_BAR_UPDATE_USABLE = true, PET_UI_UPDATE = true,
    PLAYER_CONTROL_LOST = true, PLAYER_CONTROL_GAINED = true, UNIT_PET = true, UNIT_FLAGS = true }
local STANCE = { UPDATE_SHAPESHIFT_COOLDOWN = true, UPDATE_SHAPESHIFT_USABLE = true }
events:SetScript("OnEvent", function(_, event, arg1)
    if event == "PET_BAR_SHOWGRID" or event == "PET_BAR_HIDEGRID" then
        -- Dragging a pet spell: show the empty pet slots to drop it on.
        ns.petGrid = event == "PET_BAR_SHOWGRID"
        bars.pet:Each("UpdateShown")
    elseif PET[event] then
        bars.pet:Update()
    elseif STANCE[event] then
        bars.stance:Update()
    elseif event == "UPDATE_SHAPESHIFT_FORMS" then
        -- Forms learned or lost: as many stance buttons as forms (out of combat).
        bars.stance:Layout()
        bars.stance:Update()
        bars.bar1:Update()
    elseif event == "ACTIONBAR_SLOT_CHANGED" then
        if arg1 and arg1 > 0 then updateSlot(arg1) else each("Update") end
    elseif event == "ACTIONBAR_UPDATE_COOLDOWN" or event == "SPELL_UPDATE_CHARGES" then
        each("UpdateCooldown")
    elseif event == "ACTIONBAR_UPDATE_STATE" or event == "START_AUTOREPEAT_SPELL" or event == "STOP_AUTOREPEAT_SPELL" then
        each("UpdateState")
    elseif event == "UPDATE_BINDINGS" or event == "PET_BATTLE_OPENING_START" or event == "PET_BATTLE_CLOSE" then
        -- Our own flag: the game fires PET_BATTLE_CLOSE twice, and may still
        -- say "in battle" at the first.
        if event == "PET_BATTLE_OPENING_START" then ns.inPetBattle = true end
        if event == "PET_BATTLE_CLOSE" then ns.inPetBattle = false end
        -- In a pet battle the game's keys 1 to 6 drive the battle, so Fettle
        -- gives them back for its length (Bar:Bind).
        for _, bar in pairs(bars) do bar:Bind() end
        each("UpdateHotkey")
    elseif PAGE[event] then
        bars.bar1:Update()
        if event == "UPDATE_SHAPESHIFT_FORM" then bars.stance:Update() end -- the active form
    elseif event == "ACTIONBAR_SHOWGRID" or event == "ACTIONBAR_HIDEGRID" then
        ns.grid = event == "ACTIONBAR_SHOWGRID"
        each("UpdateShown")
    else
        -- Bags (item counts), entering the world.
        each("Update")
    end
end)

---------------------------------------------------------------------------
-- Settings
---------------------------------------------------------------------------

-- Which bar shows: the core's choice (Fettle/Which.lua, roadmap 2.24's
-- rule for every replaced frame) over enabled and hideGame.
local Which = Fettle.Which
-- The game's bar each choice is for, named in the reload note (the
-- settings window's reload bar shows it): "action bar 1", "pet bar".
local NOUN = {}
for _, def in ipairs(ns.BARS) do NOUN[def.key] = def.label:lower() end
local function which(key, label, tip)
    return {
        label = label, tip = tip, settings = function() return host:GetDB()[key] end, apply = apply,
        wasHidden = function() return ns.Hide.WasHidden(key) end, host = host, noun = NOUN[key] or "bar",
    }
end
function ns.Which(key) return Which.Get(host:GetDB()[key]) end
function ns.SetWhich(key, v) Which.Change(which(key), v) end

local options = {
    { type = "text", text = host.L["Move the bars in Edit Mode (Esc > Edit Mode). Settings follow your profile. Your key bindings for the game's bars work on {name}'s."] },
    { type = "button", label = "Keybind mode", onClick = function() ns.Keybind.Toggle() end,
        tip = "Point at a button and press a key to bind it. Right-click a button to clear its keys. Escape ends the mode. Also /fettle bind." },
    { type = "toggle", label = "Show empty buttons", key = "showEmpty",
        tip = "Empty buttons always show while you drag a spell or item." },
}
for _, def in ipairs(ns.BARS) do
    local key = def.key
    local tab = def.label:gsub("Action bar ", "Bar ")
    local bar = which(key, "Bar shown",
        "A game bar you hide comes back only after a reload. With Neither, the bar's keys still work the game's hidden bar. The game's vehicle and override bars always stay the game's.")
    options[#options + 1] = { type = "tab", text = tab }
    options[#options + 1] = Which.Entry(bar)
    -- The bar's settings change only Fettle's bar: greyed out, saying so,
    -- with the game's or hidden (Which.Needs).
    for _, e in ipairs(Which.Needs(bar, {
        -- Ranges: ns.LIMITS (Setup.lua).
        { type = "slider", label = def.kind == "stance" and "Buttons (at most your number of forms)" or "Buttons", key = key .. ".buttons",
            step = 1 },
        { type = "slider", label = "Buttons per row", key = key .. ".perRow", step = 1 },
        { type = "slider", label = "Button size", key = key .. ".size", step = 1 },
        { type = "slider", label = "Spacing", key = key .. ".spacing", step = 1 },
        { type = "toggle", label = "Key bindings", key = key .. ".showHotkeys" },
        not def.kind and { type = "toggle", label = "Macro names", key = key .. ".showMacroText" } or nil,
    })) do options[#options + 1] = e end
end

host:AddSettingsPage({
    title = "Action bars",
    options = options,
    onChange = function() apply() end,
})
