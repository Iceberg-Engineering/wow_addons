-- Fettle_Bags: opens the window on the game's bag keys, follows bag
-- events, and registers the settings page.
--
-- The bag keys and buttons run the game's own functions (ToggleAllBags,
-- OpenAllBags, ToggleBackpack, ToggleBag, ...). Fettle never replaces them:
-- it hooks each with hooksecurefunc, so they run as before and Fettle's
-- window follows afterwards. One key press can run several of them (the
-- game's ToggleAllBags opens or closes each bag in turn); a hook runs after
-- its function has finished, so the outermost call is heard last and
-- decides, and "toggle" is taken from how the window was before the press
-- (the first hook heard at that moment).
--
-- When another bag addon is running (Bagnon and others, Wizard.OVERLAPS),
-- nothing is hooked and the game's bags are left alone, and the settings
-- page says so.

local _, ns = ...
local host = ns.host
local L = host.L
local Window, Hide, Junk = ns.Window, ns.Hide, ns.Junk

local function db() return host:GetDB() end

-- The running bag addon that does this job, or nil (checked at load and
-- again at login, as other addons may load after Fettle).
local function findOverlap()
    local Wizard = Fettle.Wizard
    ns.overlap = Wizard and Wizard.Overlap and Wizard.Overlap("Bags") or nil
    return ns.overlap
end

-- Does Fettle's window answer the bag keys?
function ns.Active()
    return db().enabled and not ns.overlap
end

local function apply()
    local s = db()
    -- The game's bags hide whether or not Fettle's show (the rule for
    -- every frame Fettle covers), except while another bag addon runs.
    Hide.Apply(s.hideGame and not ns.overlap)
    -- The item buttons are made only while Fettle's bags are in use (not
    -- for the game's, Neither, or another bag addon).
    if ns.Active() then Window.Layout() else Window.SetShown(false) end
end
ns.Apply = apply

---------------------------------------------------------------------------
-- The bag keys
---------------------------------------------------------------------------

local pressAt, wasShown, opener

local function press()
    local now = GetTime()
    if now ~= pressAt then
        pressAt = now
        wasShown = Window.IsShown()
    end
end

local function want(show)
    Window.SetShown(show)
end

local function toggle()
    if not ns.Active() then return end
    press()
    opener = nil
    want(not wasShown)
end

local function open(frame)
    if not ns.Active() then return end
    press()
    -- Who opened the bags (a merchant, the bank, the mailbox): the game
    -- closes them for that one only.
    if not wasShown then opener = frame end
    want(true)
end

local function close(frame)
    if not ns.Active() then return end
    press()
    -- As the game does: a merchant (bank, mailbox) closing closes the bags
    -- only if it opened them; bags you opened stay open.
    if frame ~= nil and frame ~= opener then return end
    opener = nil
    want(false)
end

local hooked = false
local function hookKeys()
    if hooked then return end
    hooked = true
    local function hook(name, fn)
        if type(_G[name]) == "function" then hooksecurefunc(name, fn) end
    end
    hook("ToggleAllBags", toggle)
    hook("ToggleBackpack", toggle)
    hook("OpenAllBags", function(frame) open(frame) end)
    hook("OpenBackpack", function() open() end)
    hook("CloseAllBags", function(frame) close(frame) end)
    hook("ToggleBag", function(id) if ns.IsOurBag(id) then toggle() end end)
    -- The game opens one bag on its own at times (OpenBag, OpenBackpack).
    -- Its single-bag closes (CloseBag, CloseBackpack) are not followed:
    -- they only run inside the calls above, whose own hooks decide, and a
    -- merchant that closes must not shut bags you opened yourself.
    hook("OpenBag", function(id) if ns.IsOurBag(id) then open() end end)
end
ns.HookKeys = hookKeys
function ns.IsHooked() return hooked end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------

local events = CreateFrame("Frame")
for _, e in ipairs({
    "BAG_UPDATE_DELAYED", "BAG_CONTAINER_UPDATE", "ITEM_LOCK_CHANGED", "BAG_UPDATE_COOLDOWN",
    "BAG_NEW_ITEMS_UPDATED", "PLAYER_MONEY", "MERCHANT_SHOW", "MERCHANT_CLOSED", "PLAYER_REGEN_DISABLED",
    "PLAYER_ENTERING_WORLD", "GET_ITEM_INFO_RECEIVED",
}) do
    -- An event this client doesn't have is skipped rather than an error.
    pcall(events.RegisterEvent, events, e)
end
local infoPending = false
events:SetScript("OnEvent", function(_, event, a1, a2)
    if event == "MERCHANT_SHOW" then
        Junk.OnMerchant(true)
    elseif event == "MERCHANT_CLOSED" then
        Junk.OnMerchant(false)
    elseif event == "PLAYER_REGEN_DISABLED" then
        Junk.OnCombat()
    elseif event == "ITEM_LOCK_CHANGED" then
        if a2 then Window.UpdateSlot(a1, a2) end
    elseif event == "BAG_UPDATE_COOLDOWN" then
        Window.UpdateCooldowns()
    elseif event == "PLAYER_MONEY" then
        Window.UpdateFooter()
    elseif event == "GET_ITEM_INFO_RECEIVED" then
        -- Item data arrived (gear's item level): one redraw for a burst.
        if not infoPending and Window.IsShown() then
            infoPending = true
            C_Timer.After(0.2, function()
                infoPending = false
                Window.Refresh()
            end)
        end
    elseif not Window.IsLaidOut() then
        -- Not in use yet: laid out when first opened.
        return
    else
        -- Items moved, bags swapped, new items, entering the world: a bag
        -- that changed size is laid out again (after combat), and the
        -- window redraws (when it next opens, if it is closed).
        if Window.SizesChanged() then Window.Layout() else Window.Refresh() end
    end
end)

---------------------------------------------------------------------------
-- Settings
---------------------------------------------------------------------------

local Which = Fettle.Which
local which = {
    label = L["Bags shown"],
    tip = L["Which bags your bag keys and bag buttons open: Fettle's window, the game's bags, or both at once. With Neither, the bag keys open nothing. The game's bags come back without a reload."],
    settings = db, apply = apply, host = host, noun = L["bags"],
    -- The game's bags come back at once (Hide.lua), so no reload note.
    wasHidden = function() return false end,
}
function ns.Which() return Which.Get(db()) end
function ns.SetWhich(v) Which.Change(which, v) end

-- The page is made at login, once it is known whether another bag addon
-- runs (it says so at the top).
local function addPage()
    local options = {
        { type = "text", text = L["One window for your backpack and bags. Open it with your bag key or the bag buttons, and drag it by its title to move it. Settings are shared by all your characters."] },
    }
    if ns.overlap then
        options[#options + 1] = { type = "text", text = L["%s is running, so Fettle leaves the bag keys and the game's bags to it. Switch one of the two off to use the other."]:format(ns.overlap) }
    end
    for _, e in ipairs({
        Which.Entry(which),
        { type = "tab", text = L["Window"] },
        { type = "slider", label = L["Slots per row"], key = "columns", min = 4, max = 24, step = 1 },
        { type = "slider", label = L["Slot size"], key = "size", min = 24, max = 56, step = 1 },
        { type = "slider", label = L["Spacing"], key = "spacing", min = 0, max = 10, step = 1 },
        { type = "button", label = L["Put the window back"], onClick = function() Window.ResetPosition() end },
        { type = "tab", text = L["Items"] },
        { type = "toggle", label = L["Quality borders"], key = "showQuality",
            tip = L["A border in the item's quality colour, for uncommon items and better."] },
        { type = "toggle", label = L["Item level on gear"], key = "showItemLevel" },
        { type = "toggle", label = L["Coin on junk"], key = "showJunk", tip = L["Grey items that sell get a small coin."] },
        { type = "toggle", label = L["Glow on new items"], key = "showNew",
            tip = L["Items you got since you last closed your bags glow until you point at them or close the bags."] },
        { type = "tab", text = L["Selling"] },
        { type = "text", text = L["At a merchant, the Sell junk button at the bottom of the window sells every grey item that has a price. It never sells in combat."] },
        { type = "toggle", label = L["Sell junk when a merchant opens"], key = "autoSellJunk" },
    }) do options[#options + 1] = e end
    host:AddSettingsPage({
        title = L["Bags"],
        options = options,
        onChange = function() apply() end,
    })
end

---------------------------------------------------------------------------
-- Start
---------------------------------------------------------------------------

findOverlap()
apply()
host:OnReady(function()
    findOverlap()
    if not ns.overlap then hookKeys() end
    apply()
    addPage()
end)
host:On("THEME_CHANGED", function() Window.Restyle() end)
-- A new text size: the title, search and footer rows change height.
host:On("SIZES_CHANGED", function()
    if Window.IsLaidOut() then Window.Layout() end
end)
