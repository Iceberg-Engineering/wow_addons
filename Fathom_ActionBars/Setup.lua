-- Fathom_ActionBars: Fathom's own action bars (roadmap 2.5). Settings
-- follow the active profile; positions follow the Edit Mode layout (core
-- bridge). Pet and stance bars are 2.6; range and usable colouring and
-- cooldown text 2.7; keybind mode 2.8.

local _, ns = ...

-- The game's eight action bars and Fathom's bars 9 and 10: their first action slot, the key binding
-- names their buttons answer to, the game's own bar and buttons, and the
-- default position (Edit Mode moves it). The bottom bars start at y 45,
-- where the game puts its own main bar (MAIN_ACTION_BAR_DEFAULT_OFFSET_Y
-- in the live Blizzard_EditMode): under it are the game's XP and
-- reputation bars (StatusTrackingBarManager, its two bars at y 0 and 17),
-- which stay by default (Fathom_DataBars; its own bars are at the top of
-- the screen). Each bar 42 px above the last; the pet and stance bars
-- side by side over bar 3, apart from each other (R4.10). Bars 4 and 5
-- are the game's right-edge columns, in the gap between the bag bar
-- (Fathom_DataBars, BOTTOMRIGHT -4, 46, 40 tall: up to y 86) and the
-- minimap: Fathom's (TOPRIGHT -24, -24, 180 tall: down to y 564) or the
-- game's (MinimapCluster, TOPRIGHT 0, 0, 256 square at its default 100%
-- size: down to y 512; live Blizzard_Minimap Minimap.xml and
-- EditModePresetLayouts.lua). With 32 px buttons 2 apart the 12 fit (406
-- tall, y 96 to 502 of 768, 10 clear of each): at 36 px 4 apart they were
-- 476 tall and ran 58 into Fathom's minimap.
-- Bar 1 pages (bar 1 to 6 with Shift+wheel, stance, form, possess); the
-- others always show their own slots, as the game's do.
-- Bars 9 and 10 (2026-11-24) are Fathom's only: action pages 9 and
-- 10 (slots 97 to 108 and 109 to 120), druid Bear Form and Moonkin Form:
-- bar 1 switches to them in those forms (rogue stealth is page 7), while
-- bars 9 and 10 always show their fixed slots. The game shows them on no
-- bar of its own on WoW Forever. Plain slot bars, no game bar to hide (game is
-- empty, no gameButton) and no game key binding: their keys are Fathom's
-- own bindings (FATHOM_ACTIONBAR9BUTTON1 and on, Fathom/Bindings.xml),
-- which Bar:Bind and keybind mode use as they use the game's.
ns.BARS = {
    { key = "bar1", point = "BOTTOM", x = 0, y = 45, label = "Action bar 1", slot = 1, binding = "ACTIONBUTTON", paging = true,
        game = { "MainActionBar", "MainMenuBar" }, gameButton = "ActionButton" },
    { key = "bar2", point = "BOTTOM", x = 0, y = 87, label = "Action bar 2", slot = 61, binding = "MULTIACTIONBAR1BUTTON",
        game = { "MultiBarBottomLeft" }, gameButton = "MultiBarBottomLeftButton" },
    { key = "bar3", point = "BOTTOM", x = 0, y = 129, label = "Action bar 3", slot = 49, binding = "MULTIACTIONBAR2BUTTON",
        game = { "MultiBarBottomRight" }, gameButton = "MultiBarBottomRightButton" },
    { key = "bar4", point = "RIGHT", x = -8, y = -85, label = "Action bar 4", slot = 25, binding = "MULTIACTIONBAR3BUTTON",
        game = { "MultiBarRight" }, gameButton = "MultiBarRightButton" },
    { key = "bar5", point = "RIGHT", x = -46, y = -85, label = "Action bar 5", slot = 37, binding = "MULTIACTIONBAR4BUTTON",
        game = { "MultiBarLeft" }, gameButton = "MultiBarLeftButton" },
    { key = "bar6", point = "BOTTOM", x = 0, y = 207, label = "Action bar 6", slot = 145, binding = "MULTIACTIONBAR5BUTTON",
        game = { "MultiBar5" }, gameButton = "MultiBar5Button" },
    { key = "bar7", point = "BOTTOM", x = 0, y = 249, label = "Action bar 7", slot = 157, binding = "MULTIACTIONBAR6BUTTON",
        game = { "MultiBar6" }, gameButton = "MultiBar6Button" },
    { key = "bar8", point = "BOTTOM", x = 0, y = 291, label = "Action bar 8", slot = 169, binding = "MULTIACTIONBAR7BUTTON",
        game = { "MultiBar7" }, gameButton = "MultiBar7Button" },
    { key = "bar9", point = "BOTTOM", x = 0, y = 333, label = "Action bar 9", slot = 97, binding = "FATHOM_ACTIONBAR9BUTTON",
        game = {}, note = "Druids: these slots are your Bear Form (bar 9) and Moonkin Form (bar 10) actions. What you place here also shows on bar 1 in that form." },
    { key = "bar10", point = "BOTTOM", x = 0, y = 375, label = "Action bar 10", slot = 109, binding = "FATHOM_ACTIONBAR10BUTTON",
        game = {}, note = "Druids: these slots are your Bear Form (bar 9) and Moonkin Form (bar 10) actions. What you place here also shows on bar 1 in that form." },
    -- Pet and stance bars (2.6): ten buttons each, their own kind of button.
    { key = "pet", point = "BOTTOM", x = -170, y = 171, label = "Pet bar", kind = "pet", count = 10,
        binding = "BONUSACTIONBUTTON", game = { "PetActionBar", "PetActionBarFrame" }, gameButton = "PetActionButton",
        hides = "[petbattle] hide; [overridebar] hide; [vehicleui] hide; [possessbar] hide; [@pet,noexists] hide; " },
    { key = "stance", point = "BOTTOM", x = 170, y = 171, label = "Stance bar", kind = "stance", count = 10,
        binding = "SHAPESHIFTBUTTON", game = { "StanceBar", "StanceBarFrame" }, gameButton = "StanceButton",
        hides = "[petbattle] hide; [overridebar] hide; [vehicleui] hide; [possessbar] hide; " },
}

-- Per bar: enabled (Fathom's bar shows) and hideGame (the game's bar is
-- hidden), the four-way choice every replaced frame has (DESIGN.md,
-- "Hiding the Blizzard frames Fathom replaces"). Bars 1 to 5 are Fathom's
-- by default; 6 to 8 stay the game's until the player picks; 9 and 10,
-- which have no game bar, are off until the player switches them on. The pet and
-- stance bars are Fathom's by default, smaller.
local function bar(on, perRow, buttons, size, spacing)
    return {
        enabled = on, hideGame = on, buttons = buttons or 12, perRow = perRow, size = size or 36, spacing = spacing or 4,
        showHotkeys = true, showMacroText = true,
        -- The key text's size on the bar's buttons (and its red copy).
        hotkeySize = 10,
        -- When the bar shows (Visibility.lua): "always", "combat",
        -- "nocombat", "mouseover", "hidden" or "custom" (the macro
        -- conditions in visibilityCustom).
        visibility = "always", visibilityCustom = "",
    }
end

ns.DEFAULTS = {
    bar1 = bar(true, 12), bar2 = bar(true, 12), bar3 = bar(true, 12),
    bar4 = bar(true, 1, nil, 32, 2), bar5 = bar(true, 1, nil, 32, 2), -- the side columns: under the minimap (above)
    bar6 = bar(false, 12), bar7 = bar(false, 12), bar8 = bar(false, 12),
    bar9 = bar(false, 12), bar10 = bar(false, 12),
    pet = bar(true, 10, 10, 30), stance = bar(true, 10, 10, 30),
    showEmpty = false, -- empty buttons stay visible (they always show while dragging)
    -- 2.7: out of range in red on the icon ("icon"), on the key text
    -- ("hotkey") or not at all ("off"); unusable grey and out of mana blue;
    -- the game's countdown numbers on cooldowns.
    range = "icon", usable = true, cooldownNumbers = true,
}

-- Number limits per bar: the ranges of the settings page's sliders (they
-- take them from here), known before the first bar is drawn (roadmap
-- R3.1).
ns.LIMITS = {}
for _, def in ipairs(ns.BARS) do
    local most = def.count or 12
    ns.LIMITS[def.key .. ".buttons"] = { 1, most, true } -- true: a count, whole numbers
    ns.LIMITS[def.key .. ".perRow"] = { 1, most, true }
    ns.LIMITS[def.key .. ".size"] = { 20, 64 }
    ns.LIMITS[def.key .. ".spacing"] = { 0, 12 }
    ns.LIMITS[def.key .. ".hotkeySize"] = { 6, 20, true }
end

ns.host = Fathom.NewHost("ActionBars", { defaults = ns.DEFAULTS, limits = ns.LIMITS })
