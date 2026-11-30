-- Fathom_ActionBars: builds the bars, follows profile and theme changes,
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
        -- A bar switched on for the first time is made first (out of
        -- combat; one made after combat lays itself out and binds itself,
        -- Bar:Build).
        if s.enabled then bar:Build() end
        bar:Layout()
        -- The key text's size is the profile's too (no theme change need
        -- come with a profile switch).
        bar:StyleHotkeys()
        bar:Enable(s.enabled)
        bar.customSeen = s.visibilityCustom -- (the invalid-text note's last text)
        hide[def.key] = s.hideGame -- hidden with or without Fathom's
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

---------------------------------------------------------------------------
-- Redraws (R2.12): only what an event changes, once per frame
---------------------------------------------------------------------------

-- The busy events only mark what they change; the core's once-per-frame
-- flush (Fathom.UnitBars.Queue, the game's own dirty-frame pattern) draws
-- it at the next frame. A global cooldown that sends
-- ACTIONBAR_UPDATE_COOLDOWN and SPELL_UPDATE_CHARGES in one frame reads
-- each cooldown once; a slot named three times is drawn once.
--   - a slot changed: the buttons showing it, everything (Button:Update)
--   - bar 1's page: only buttons whose slot is not the one drawn (the
--     secure page snippet has already redrawn them, Button:UpdatePage)
--   - bags: the counts of buttons that show one, nothing else
--   - cooldowns, state: those alone, on buttons with an action
--   - a form change: the icons (as the game's buttons), the stance bar;
--     SPELL_UPDATE_ICON: the icons
--   - the stance bar's cooldown and grey, the pet bar's cooldown: alone
--   - usable and range (2.7): the colouring alone, read again; the
--     per-slot events (ACTION_USABLE_CHANGED, ACTION_RANGE_CHECK_UPDATE)
--     carry their values and are drawn at once on that slot's buttons
local UnitBars = Fathom.UnitBars
local redraw = { queued = false }
local dirty = {}   -- [what] = true
local changed = {} -- [button] = true: a full redraw
local pass = 0     -- this flush; btn.pass == pass once fully drawn in it

local function mark(what)
    dirty[what] = true
    UnitBars.Queue(redraw)
end

-- The action buttons on bars that are on, up to each bar's button count
-- (Bar:Each's), skipping those already fully drawn in this pass.
local function eachShown(method)
    for _, def in ipairs(ns.BARS) do
        local bar = bars[def.key]
        if bar.on and not def.kind then
            local n = bar:Settings().buttons
            for i, btn in ipairs(bar.buttons) do
                if i > n then break end
                if btn.pass ~= pass then btn[method](btn) end
            end
        end
    end
end

function redraw.Flush()
    pass = pass + 1
    -- A game action button hid and switched its slot's range check off:
    -- every shown button switches its slot on again (before the redraws
    -- below, which then do it too).
    if dirty.recheck then
        ns.ForgetRangeChecks()
        eachShown("UpdateRange")
    end
    for btn in pairs(changed) do
        changed[btn] = nil
        if btn.bar.on then
            btn:Update()
            btn.pass = pass
        end
    end
    if dirty.page and bars.bar1.on then
        for _, btn in ipairs(bars.bar1.buttons) do
            if btn.pass ~= pass then btn:UpdatePage() end
        end
    end
    if dirty.icon then eachShown("UpdateIcon") end
    if dirty.count then eachShown("UpdateCount") end
    if dirty.cooldown then eachShown("UpdateCooldown") end
    if dirty.state then eachShown("UpdateState") end
    if dirty.usable then eachShown("UpdateUsable") end
    if dirty.range then eachShown("UpdateRange") end
    if dirty.pet then
        bars.pet:Update()
    elseif dirty.petCooldown then
        bars.pet:Each("UpdatePetCooldown")
    end
    if dirty.stance then
        bars.stance:Update()
    else
        if dirty.stanceCooldown then bars.stance:Each("UpdateFormCooldown") end
        if dirty.stanceUsable then bars.stance:Each("UpdateFormUsable") end
    end
    for k in pairs(dirty) do dirty[k] = nil end
end
-- Hide.lua's hook on the game's action buttons' OnHide.
function ns.RangeLost() mark("recheck") end
-- For tests: is a redraw waiting for the next frame?
function ns.RedrawPending() return redraw.queued end

-- Which buttons show a slot: all the slots of a bar that doesn't page,
-- and on bar 1 whatever its page is now. No slot: every button.
local function slotChanged(slot)
    for _, def in ipairs(ns.BARS) do
        local bar = bars[def.key]
        if bar.on and not def.kind then
            for _, btn in ipairs(bar.buttons) do
                if not slot or btn.slot == slot then changed[btn] = true end
            end
        end
    end
    UnitBars.Queue(redraw)
end

local events = CreateFrame("Frame")
for _, e in ipairs({
    "PLAYER_ENTERING_WORLD", "ACTIONBAR_SLOT_CHANGED", "ACTIONBAR_PAGE_CHANGED", "UPDATE_BONUS_ACTIONBAR",
    "UPDATE_VEHICLE_ACTIONBAR", "UPDATE_OVERRIDE_ACTIONBAR", "UPDATE_SHAPESHIFT_FORM", "ACTIONBAR_UPDATE_COOLDOWN",
    "ACTIONBAR_UPDATE_STATE", "SPELL_UPDATE_CHARGES", "UPDATE_BINDINGS",
    "ACTIONBAR_SHOWGRID", "ACTIONBAR_HIDEGRID", "START_AUTOREPEAT_SPELL", "STOP_AUTOREPEAT_SPELL",
    "BAG_UPDATE_DELAYED", "PET_BATTLE_OPENING_START", "PET_BATTLE_CLOSE", "SPELL_UPDATE_ICON",
    -- Pet and stance bars.
    "PET_BAR_UPDATE", "PET_BAR_UPDATE_COOLDOWN", "PET_BAR_UPDATE_USABLE", "PET_UI_UPDATE", "PLAYER_CONTROL_LOST",
    "PLAYER_CONTROL_GAINED", "PET_BAR_SHOWGRID", "PET_BAR_HIDEGRID", "UPDATE_SHAPESHIFT_FORMS", "UPDATE_SHAPESHIFT_COOLDOWN", "UPDATE_SHAPESHIFT_USABLE",
}) do
    -- An event this client doesn't have is skipped rather than an error.
    pcall(events.RegisterEvent, events, e)
end
-- Range and usable colouring (2.7), as the game's own buttons on WoW
-- Forever: ACTION_USABLE_CHANGED replaces ACTIONBAR_UPDATE_USABLE there
-- (registered only where it is missing), and ACTION_RANGE_CHECK_UPDATE
-- comes for the slots Button.lua switched range checks on for. No polling.
if not pcall(events.RegisterEvent, events, "ACTION_USABLE_CHANGED") then
    pcall(events.RegisterEvent, events, "ACTIONBAR_UPDATE_USABLE")
end
-- A new target reads range again only where there is no range event.
if not pcall(events.RegisterEvent, events, "ACTION_RANGE_CHECK_UPDATE") then
    pcall(events.RegisterEvent, events, "PLAYER_TARGET_CHANGED")
end
pcall(events.RegisterEvent, events, "PLAYER_MOUNT_DISPLAY_CHANGED")
-- Events that only change what bar 1 shows (its page).
local PAGE = { ACTIONBAR_PAGE_CHANGED = true, UPDATE_BONUS_ACTIONBAR = true, UPDATE_VEHICLE_ACTIONBAR = true,
    UPDATE_OVERRIDE_ACTIONBAR = true, UPDATE_SHAPESHIFT_FORM = true }
pcall(events.RegisterUnitEvent, events, "UNIT_PET", "player")
pcall(events.RegisterUnitEvent, events, "UNIT_FLAGS", "pet")
local PET = { PET_BAR_UPDATE = true, PET_BAR_UPDATE_USABLE = true, PET_UI_UPDATE = true,
    PLAYER_CONTROL_LOST = true, PLAYER_CONTROL_GAINED = true, UNIT_PET = true, UNIT_FLAGS = true }
-- What each busy event marks (above).
local MARKS = {
    ACTIONBAR_UPDATE_COOLDOWN = "cooldown", SPELL_UPDATE_CHARGES = "cooldown",
    ACTIONBAR_UPDATE_STATE = "state", START_AUTOREPEAT_SPELL = "state", STOP_AUTOREPEAT_SPELL = "state",
    -- Item counts are all a bag change changes on a button.
    BAG_UPDATE_DELAYED = "count",
    -- A spell's icon changed (a talent, a proc that swaps the spell).
    SPELL_UPDATE_ICON = "icon",
    PET_BAR_UPDATE_COOLDOWN = "petCooldown",
    UPDATE_SHAPESHIFT_COOLDOWN = "stanceCooldown", UPDATE_SHAPESHIFT_USABLE = "stanceUsable",
    -- Usable and range read again on every button (2.7): older clients'
    -- usable event, mounting (the game's buttons redo usable on it), a new
    -- target (range is per target), registered only on clients without
    -- ACTION_RANGE_CHECK_UPDATE.
    ACTIONBAR_UPDATE_USABLE = "usable", PLAYER_MOUNT_DISPLAY_CHANGED = "usable",
    PLAYER_TARGET_CHANGED = "range",
}

-- The buttons on bars that are on showing a slot from an event's payload.
-- The slot is checked first: a secret one can't be a table key, so then
-- every button is read again instead (what = "range" or "usable").
local Secret = Fathom.Secret
local function onSlot(slot, what, method, a, b)
    local s = Secret.Number(slot)
    if not s then
        mark(what)
        return
    end
    local set = ns.ButtonsFor(s)
    if not set then return end
    for btn in pairs(set) do
        if btn.bar.on then btn[method](btn, a, b) end
    end
end

-- ACTION_USABLE_CHANGED: a list of { slot, usable, noMana }. A secret list
-- (or entry) can't be read at all: every button is read again.
local function usableChanged(changes)
    if type(changes) ~= "table" or Secret.IsSecret(changes) then
        mark("usable")
        return
    end
    for _, c in ipairs(changes) do
        if type(c) ~= "table" or Secret.IsSecret(c) then
            mark("usable")
            return
        end
        onSlot(c.slot, "usable", "UpdateUsable", c.usable, c.noMana)
    end
end

events:SetScript("OnEvent", function(_, event, arg1, arg2, arg3)
    if MARKS[event] then
        mark(MARKS[event])
    elseif event == "ACTION_RANGE_CHECK_UPDATE" then
        -- slot, isInRange, checksRange: the last two may be secret and go
        -- straight to the FromBoolean setters.
        onSlot(arg1, "range", "UpdateRange", arg2, arg3)
    elseif event == "ACTION_USABLE_CHANGED" then
        usableChanged(arg1)
    elseif event == "PET_BAR_SHOWGRID" or event == "PET_BAR_HIDEGRID" then
        -- Dragging a pet spell: show the empty pet slots to drop it on.
        ns.petGrid = event == "PET_BAR_SHOWGRID"
        bars.pet:Each("UpdateShown")
    elseif PET[event] then
        mark("pet")
    elseif event == "UPDATE_SHAPESHIFT_FORMS" then
        -- Forms learned or lost: as many stance buttons as forms (out of combat).
        bars.stance:Layout()
        bars.stance:Update()
        bars.bar1:Update()
    elseif event == "ACTIONBAR_SLOT_CHANGED" then
        -- The slot is the event's own number; 0 (or none) is every slot.
        slotChanged(type(arg1) == "number" and arg1 > 0 and arg1 or nil)
    elseif event == "UPDATE_BINDINGS" or event == "PET_BATTLE_OPENING_START" or event == "PET_BATTLE_CLOSE" then
        -- Our own flag: the game fires PET_BATTLE_CLOSE twice, and may still
        -- say "in battle" at the first.
        if event == "PET_BATTLE_OPENING_START" then ns.inPetBattle = true end
        if event == "PET_BATTLE_CLOSE" then ns.inPetBattle = false end
        -- In a pet battle the game's keys 1 to 6 drive the battle, so Fathom
        -- gives them back for its length (Bar:Bind).
        for _, bar in pairs(bars) do bar:Bind() end
        -- The hotkey text changes with the bindings only.
        if event == "UPDATE_BINDINGS" then
            for _, bar in pairs(bars) do bar:UpdateHotkeys() end
        end
    elseif PAGE[event] then
        mark("page")
        if event == "UPDATE_SHAPESHIFT_FORM" then
            mark("icon")
            mark("stance") -- the active form
        end
    elseif event == "ACTIONBAR_SHOWGRID" or event == "ACTIONBAR_HIDEGRID" then
        ns.grid = event == "ACTIONBAR_SHOWGRID"
        each("UpdateShown")
    else
        -- Entering the world: everything.
        for _, bar in pairs(bars) do bar:Redraw() end
    end
end)

---------------------------------------------------------------------------
-- Settings
---------------------------------------------------------------------------

-- A settings change redoes only what it changes, on its own bar (R2.12): a
-- slider drag sends a change per step. Size, buttons per row and spacing
-- are a layout; the button count is a layout, bindings and a redraw; the
-- two text toggles redraw that text; the key text size sets that font
-- (no secure call, so in combat too). Anything else applies everything.
local function settingChanged(_, key)
    local barKey, field = tostring(key):match("^([^.]+)%.(.+)$")
    local bar = barKey and bars[barKey]
    if key == "showEmpty" then
        each("UpdateShown")
    elseif key == "usable" then
        each("UpdateUsable")
    elseif key == "range" then
        each("UpdateRange")
    elseif key == "cooldownNumbers" then
        for _, b in pairs(bars) do b:Style() end
    elseif not bar then
        apply()
    elseif field == "size" or field == "perRow" or field == "spacing" then
        bar:Layout()
    elseif field == "buttons" then
        bar:Layout()
        bar:Bind()
        bar:Redraw()
    elseif field == "showHotkeys" then
        bar:UpdateHotkeys()
    elseif field == "hotkeySize" then
        bar:StyleHotkeys()
    elseif field == "showMacroText" then
        bar:Update()
    elseif field == "visibility" or field == "visibilityCustom" then
        -- The driver out of combat, the fade at once. A custom string
        -- that can't be used says so (the bar shows always meanwhile),
        -- once per text written, not each time the box loses focus.
        local s = bar:Settings()
        local fresh = field == "visibility" or s.visibilityCustom ~= bar.customSeen
        bar.customSeen = s.visibilityCustom
        if fresh and s.visibility == "custom" and not ns.CheckVisibility(s.visibilityCustom) then
            host:Print(host.L["%s shows always: its custom visibility is empty or not valid. Write conditions in brackets, each followed by show or hide, such as: [combat] show; hide"]:format(bar.def.label))
        end
        bar:ApplyVisibility()
    else
        apply()
    end
end

-- Which bar shows: the core's choice (Fathom/Which.lua, roadmap 2.24's
-- rule for every replaced frame) over enabled and hideGame.
local Which = Fathom.Which
-- The game's bar each choice is for, named in the reload note (the
-- settings window's reload bar shows it): "action bar 1", "pet bar".
local NOUN = {}
for _, def in ipairs(ns.BARS) do NOUN[def.key] = def.label:lower() end
-- Bars 9 and 10 have no game bar: Fathom's or not shown.
local GAMELESS = {}
for _, def in ipairs(ns.BARS) do GAMELESS[def.key] = #def.game == 0 end
local function which(key, label, tip)
    return {
        label = label, tip = tip, settings = function() return host:GetDB()[key] end, apply = apply,
        wasHidden = function() return ns.Hide.WasHidden(key) end, host = host, noun = NOUN[key] or "bar",
        fathomOnly = GAMELESS[key],
    }
end
function ns.Which(key) return Which.Get(host:GetDB()[key]) end
function ns.SetWhich(key, v) Which.Change(which(key), v) end

local options = {
    { type = "text", text = host.L["Move the bars in Edit Mode (Esc > Edit Mode). Settings follow your profile. Your key bindings for the game's bars work on {name}'s."] },
    { type = "button", label = "Keybind mode", onClick = function() ns.Keybind.Toggle() end,
        tip = "Point at a button and press a key to bind it. Right-click a button to clear its keys. Escape ends the mode. Also /fathom bind." },
    -- What every action button shows, whichever bar it is on (2.7: range,
    -- usable and cooldown numbers): a section of its own, so each bar's
    -- section stays short.
    { type = "tab", text = "All bars" },
    { type = "toggle", label = "Show empty buttons", key = "showEmpty",
        tip = "Empty buttons always show while you drag a spell or item." },
    { type = "dropdown", label = "Out of range", key = "range", choices = {
        { value = "icon", text = "Red icon" },
        { value = "hotkey", text = "Red key text" },
        { value = "off", text = "Not shown" },
    }, tip = "How a button shows that your target is out of its range. Red key text needs Key bindings shown on that bar." },
    { type = "toggle", label = "Grey when unusable", key = "usable",
        tip = "A button you can't use now is grey; one you lack mana or another resource for is blue." },
    { type = "toggle", label = "Cooldown numbers", key = "cooldownNumbers",
        tip = "The time left on a cooldown, on the button. Not shown for the global cooldown." },
}
for _, def in ipairs(ns.BARS) do
    local key = def.key
    local tab = def.label:gsub("Action bar ", "Bar ")
    local bar = which(key, "Bar shown",
        "A game bar you hide comes back only after a reload. With Neither, the bar's keys still work the game's hidden bar. The game's vehicle and override bars always stay the game's.")
    if GAMELESS[key] then
        bar = which(key, "Bar shown", host.L["The game has no bar for these slots, so this bar is only {name}'s."])
    end
    -- The bar's settings change only Fathom's bar: greyed out, saying so,
    -- with the game's or hidden (Which.Needs).
    -- Ranges: ns.LIMITS (Setup.lua).
    local layout = Which.Needs(bar, {
        { type = "slider", label = def.kind == "stance" and "Buttons (at most your number of forms)" or "Buttons", key = key .. ".buttons",
            step = 1 },
        { type = "slider", label = "Buttons per row", key = key .. ".perRow", step = 1 },
        { type = "slider", label = "Button size", key = key .. ".size", step = 1 },
        { type = "slider", label = "Spacing", key = key .. ".spacing", step = 1 },
    })
    local keySize = { type = "slider", label = "Key text size", key = key .. ".hotkeySize", step = 1,
        tip = "How big the key text on this bar's buttons is." }
    local texts = Which.Needs(bar, {
        { type = "toggle", label = "Key bindings", key = key .. ".showHotkeys" },
        keySize,
        not def.kind and { type = "toggle", label = "Macro names", key = key .. ".showMacroText" } or nil,
    })
    -- When the bar shows (Visibility.lua). The custom conditions only
    -- with Custom picked.
    local shows = Which.Needs(bar, { type = "dropdown", label = "Shows", key = key .. ".visibility", choices = ns.VISIBILITY,
        tip = "Faded bars come back when you point at them. Every bar shows while Edit Mode is open. Vehicles and pet battles still hide it. Keybind mode can't reach a hidden or combat-only bar: set its keys in the game's Key Bindings." })
    local custom = Which.Needs(bar, { type = "input", label = "Custom conditions", key = key .. ".visibilityCustom",
        tip = "Macro conditions, each followed by show or hide, such as: [combat][harm] show; hide. With no plain show or hide at the end, the bar shows when nothing matches. Empty or not valid: the bar shows always. A misspelt condition may just never match." })
    local fathom, needsWhy = custom.enabledWhen, custom.whyNot
    custom.enabledWhen = function() return fathom() and host:GetDB()[key].visibility == "custom" end
    custom.whyNot = function() return fathom() and "Only while \"Shows\" is Custom." or needsWhy end
    -- The key text size only with the key text shown.
    local keyFathom, keyWhy = keySize.enabledWhen, keySize.whyNot
    keySize.enabledWhen = function() return keyFathom() and host:GetDB()[key].showHotkeys end
    keySize.whyNot = function() return keyFathom() and "Only while \"Key bindings\" is on." or keyWhy end
    local function add(list)
        for _, e in ipairs(list) do options[#options + 1] = e end
    end
    -- One tab per bar, in two sections: what shows (which bar, when, its
    -- text), then its layout. Bars 9 and 10 first say what their slots
    -- are. Taller than the smallest window, so the tab scrolls there
    -- (scrolls: the page budget's exception, tests/fathom/page_budget.lua).
    options[#options + 1] = { type = "tab", text = tab, scrolls = true }
    if def.note then options[#options + 1] = { type = "text", text = host.L[def.note] } end
    options[#options + 1] = { type = "header", text = host.L["Showing"] }
    options[#options + 1] = Which.Entry(bar)
    add({ shows, custom })
    add(texts)
    options[#options + 1] = { type = "header", text = host.L["Layout"] }
    add(layout)
end

host:AddSettingsPage({
    title = "Action bars",
    options = options,
    onChange = settingChanged,
})
