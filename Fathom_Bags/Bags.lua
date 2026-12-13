-- Fathom_Bags: opens the bag window on the game's bag keys, follows bag
-- events for the bag and bank windows, and registers the settings page.
--
-- The bag keys and buttons run the game's own functions (ToggleAllBags,
-- OpenAllBags, ToggleBackpack, ToggleBag, ...). Fathom never replaces them:
-- it hooks each with hooksecurefunc, so they run as before and Fathom's
-- window follows afterwards. One key press can run several of them (the
-- game's ToggleAllBags opens or closes each bag in turn); a hook runs after
-- its function has finished, so the outermost call is heard last and
-- decides, and "toggle" is taken from how the window was before the press
-- (the first hook heard at that moment).
--
-- When another bag addon is running (Bagnon and others, Wizard.OVERLAPS),
-- nothing is hooked and the game's bags and bank are left alone, and the
-- settings page says so.

local _, ns = ...
local host = ns.host
local L = host.L
local Window, Hide, Junk, Bank, BankWindow, Sort = ns.Window, ns.Hide, ns.Junk, ns.Bank, ns.BankWindow, ns.Sort
local Upgrade = ns.Upgrade

local function db() return host:GetDB() end

-- The running bag addon that does this job, or nil (checked at load and
-- again at login, as other addons may load after Fathom).
local function findOverlap()
    local Wizard = Fathom.Wizard
    ns.overlap = Wizard and Wizard.Overlap and Wizard.Overlap("Bags") or nil
    return ns.overlap
end

-- Does Fathom's window answer the bag keys?
function ns.Active()
    return db().enabled and not ns.overlap
end

local function apply()
    local s = db()
    -- The game's bags hide whether or not Fathom's show (the rule for
    -- every frame Fathom covers), except while another bag addon runs.
    Hide.Apply(s.hideGame and not ns.overlap)
    -- Upgrade arrows: their events only while the setting is on and one
    -- of Fathom's windows is in use (not with another bag addon or both
    -- windows off); a change also forgets every verdict.
    Upgrade.Apply(s.showUpgrades and (ns.Active() or ns.BankActive()))
    -- The item buttons are made only while Fathom's bags are in use (not
    -- for the game's, Neither, or another bag addon).
    if ns.Active() then Window.Layout() else Window.SetShown(false) end
    -- The bank: the same choice for the game's BankFrame. Its buttons are
    -- made when the bank first opens.
    Bank.Apply()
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

-- The bank opens and closes the bags as a merchant does (Bank.lua): only
-- bags it opened close with it.
-- Not through press(): the bank's events are not a key press, and may come
-- in the same frame as one.
function ns.OpenBagsFor(who)
    if not ns.Active() then return end
    if not Window.IsShown() then opener = who end
    want(true)
end
function ns.CloseBagsFor(who)
    if not ns.Active() or opener ~= who then return end
    opener = nil
    want(false)
end
function ns.IsHooked() return hooked end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------

-- Bag events are drawn once per frame (R3.10, the game's own pattern for
-- its bags: BagUpdaterFrame:MarkBagUpdateDirty): BAG_UPDATE names its bag
-- and only marks it; at the next frame an OnUpdate on this frame, set only
-- while something is marked, redraws the marked bags once (Window.lua).
-- BAG_UPDATE_DELAYED, which the game sends after a burst of BAG_UPDATEs,
-- is not needed for that and not registered.
local events = CreateFrame("Frame") -- (no parent: runs with the UI hidden too)
local function flush(self)
    self:SetScript("OnUpdate", nil)
    Window.OnBagsChanged()
end
local function queue()
    if not events:GetScript("OnUpdate") then events:SetScript("OnUpdate", flush) end
end
function ns.FlushPending() return events:GetScript("OnUpdate") ~= nil end

-- Worn gear or the player's level changed (only heard while upgrade
-- arrows are on, Upgrade.lua): the slots in view are redrawn once at the
-- next frame however many slots changed, the bank's with its throttle; a
-- closed window redraws when it next opens.
Upgrade.onChange = function()
    if Window.IsLaidOut() then
        Window.MarkAll()
        queue()
    end
    if BankWindow.IsShown() then
        BankWindow.MarkAll()
        Bank.Changed()
    elseif BankWindow.IsLaidOut() then
        BankWindow.MarkAll()
    end
end

for _, e in ipairs({
    "BAG_UPDATE", "BAG_CONTAINER_UPDATE", "ITEM_LOCK_CHANGED", "BAG_UPDATE_COOLDOWN",
    "BAG_NEW_ITEMS_UPDATED", "PLAYER_MONEY", "MERCHANT_SHOW", "MERCHANT_CLOSED", "PLAYER_REGEN_DISABLED",
    "PLAYER_ENTERING_WORLD", "GET_ITEM_INFO_RECEIVED",
}) do
    -- An event this client doesn't have is skipped rather than an error.
    pcall(events.RegisterEvent, events, e)
end
-- Quest status (an item that starts or belongs to a quest, the Quest
-- group): the game's own bags redraw on these two, the second for the
-- player only (ContainerFrame_OnEvent).
pcall(events.RegisterEvent, events, "QUEST_ACCEPTED")
pcall(events.RegisterUnitEvent, events, "UNIT_QUEST_LOG_CHANGED", "player")
local infoPending = false
events:SetScript("OnEvent", function(_, event, a1, a2)
    if event == "BAG_UPDATE" then
        -- Only the bag it names: the bag window's at the next frame, the
        -- bank's (when that bag is the tab in view) with the bank's own
        -- slot events (Bank.lua).
        if Window.IsLaidOut() then -- (not in use: laid out and drawn when first opened)
            Window.MarkBag(a1)
            queue()
        end
        BankWindow.MarkBag(a1)
        if BankWindow.IsShown() and (type(a1) ~= "number" or BankWindow.InView(a1)) then Bank.Changed() end
    elseif event == "BAG_NEW_ITEMS_UPDATED" then
        -- Names no bag: the slots whose new-item flag changed are found
        -- then (one flag read each) and only their bags redrawn.
        if Window.IsLaidOut() then
            Window.MarkNew()
            queue()
        end
        if BankWindow.IsShown() then
            BankWindow.MarkNew()
            Bank.Changed()
        end
    elseif event == "QUEST_ACCEPTED" or event == "UNIT_QUEST_LOG_CHANGED" then
        -- Names no bag: every bag of the bag window, once, at the next
        -- frame (closed: on the next open).
        if Window.IsLaidOut() and (event == "QUEST_ACCEPTED" or a1 == "player") then
            Window.MarkAll()
            queue()
        end
    elseif event == "ITEM_LOCK_CHANGED" then
        if a2 then
            Window.UpdateSlot(a1, a2)
            BankWindow.UpdateSlot(a1, a2)
        end
    elseif event == "BAG_UPDATE_COOLDOWN" then
        Window.UpdateCooldowns()
        BankWindow.UpdateCooldowns()
    elseif event == "MERCHANT_SHOW" then
        Junk.OnMerchant(true)
    elseif event == "MERCHANT_CLOSED" then
        Junk.OnMerchant(false)
    elseif event == "PLAYER_REGEN_DISABLED" then
        Junk.OnCombat()
    elseif event == "PLAYER_MONEY" then
        Window.UpdateFooter()
    elseif event == "GET_ITEM_INFO_RECEIVED" then
        -- Item data arrived (gear's item level): one redraw for a burst.
        if not infoPending and (Window.IsShown() or BankWindow.IsShown()) then
            infoPending = true
            C_Timer.After(0.2, function()
                infoPending = false
                Window.Refresh()
                BankWindow.Refresh()
            end)
        end
    else
        -- Bags swapped, entering the world: every bag. A bag that changed
        -- size (or, with categories, an item that changed group) is laid
        -- out again (after combat), and the window redraws (when it next
        -- opens, if it is closed). Not laid out yet: laid out when first
        -- opened. The bank too, with its own slot events (Bank.lua): one
        -- throttled redraw for both, not two.
        Window.MarkAll()
        queue()
        BankWindow.MarkAll()
        Bank.Changed()
    end
end)

---------------------------------------------------------------------------
-- Settings
---------------------------------------------------------------------------

local Which = Fathom.Which
local which = {
    label = L["Bags shown"],
    tip = L["Which bags your bag keys and bag buttons open: {name}'s window, the game's bags, or both at once. With Neither, the bag keys open nothing. The game's bags come back without a reload."],
    settings = db, apply = apply, host = host, noun = L["bags"], plural = true,
    -- The game's bags come back at once (Hide.lua), so no reload note.
    wasHidden = function() return false end,
}
function ns.Which() return Which.Get(db()) end
function ns.SetWhich(v) Which.Change(which, v) end

local bankWhich = {
    label = L["Bank shown"],
    tip = L["Which bank opens when you talk to a banker: {name}'s window, the game's bank, or both at once (the default). {name}'s alone hides the game's bank while the game's bags are hidden too. With Neither, talking to a banker opens nothing. The game's bank comes back without a reload."],
    settings = function() return db().bank end, apply = apply, host = host, noun = L["bank"],
    wasHidden = function() return false end,
}
function ns.BankWhich() return Which.Get(db().bank) end
-- The character bank as one grid or as tabs (Bank.Layout): "one", "tabs"
-- or "auto" (the default; anything else is "auto"). Not in combat: the views change when combat ends.
function ns.SetBankLayout(v)
    db().bank.layout = (v == "one" or v == "tabs") and v or "auto"
    apply()
end
local eitherWindow = { any = { which, bankWhich } }
function ns.SetBankWhich(v) Which.Change(bankWhich, v) end

-- The page is made at login, once it is known whether another bag addon
-- runs (it says so at the top). The sliders' ranges are ns.LIMITS
-- (Setup.lua).
local function addPage()
    local options = {
        { type = "text", text = L["One window for your backpack and bags. Open it with your bag key or the bag buttons, and drag it by its title to move it. Settings are shared by all your characters."] },
    }
    if ns.overlap then
        options[#options + 1] = { type = "text", text = L["%s is running, so {name} leaves the bag keys and the game's bags to it. Switch one of the two off to use the other."]:format(ns.overlap) }
    end
    for _, e in ipairs({
        Which.Entry(which),
        { type = "tab", text = L["Window"] },
        -- The window's settings change only Fathom's bags: greyed out,
        -- saying so, with the game's or hidden (Which.Needs). Slot size
        -- and spacing are for Fathom's bank window too, so they grey only
        -- while neither window is Fathom's; the Items settings always stay.
        Which.Needs(which, { type = "slider", label = L["Slots per row"], key = "columns", step = 1 }),
        Which.Needs(eitherWindow, { type = "slider", label = L["Slot size"], key = "size", step = 1 }),
        Which.Needs(eitherWindow, { type = "slider", label = L["Spacing"], key = "spacing", step = 1 }),
        Which.Needs(which, { type = "button", label = L["Put the window back"], onClick = function() Window.ResetPosition() end }),
        Which.Needs(which, { type = "button", label = L["Put the All characters window back"], onClick = function() ns.InvWindow.ResetPosition() end }),
        { type = "tab", text = L["Categories"] },
        { type = "text", text = L["Group the items in the bag window under headings: new items, junk, quest items, equipment, consumables, trade goods and the rest, with the empty slots last. Items that change group in combat move when combat ends."] },
        Which.Needs(which, { type = "toggle", label = L["Group items by kind"], key = "categories" }),
        { type = "tab", text = L["Items"] },
        { type = "toggle", label = L["Quality borders"], key = "showQuality",
            tip = L["A border in the item's quality colour, for uncommon items and better."] },
        { type = "toggle", label = L["Item level on gear"], key = "showItemLevel" },
        { type = "toggle", label = L["Arrow on upgrades"], key = "showUpgrades",
            tip = L["A small green arrow on gear you can wear whose item level is higher than what you wear in that slot (for rings, trinkets and one-hand weapons, the lower of the two). Only where {name} is sure: no arrow while item data is still loading."] },
        { type = "toggle", label = L["Coin on junk"], key = "showJunk", tip = L["Grey items that sell get a small coin."] },
        { type = "toggle", label = L["Glow on new items"], key = "showNew",
            tip = L["Items you got since you last closed your bags glow until you point at them or close the bags."] },
        { type = "tab", text = L["Selling"] },
        { type = "text", text = L["At a merchant, the Sell junk button at the bottom of the window sells every grey item that has a price. It never sells in combat."] },
        { type = "toggle", label = L["Sell junk when a merchant opens"], key = "autoSellJunk" },
        { type = "tab", text = L["Bank"] },
        { type = "text", text = ns.Bank.BagSlotBank()
            and L["When you talk to a banker, {name}'s bank window opens beside the game's bank. Right-click an item to move it between your bags and the bank. With both banks shown, right-click puts it into the bank that the game's bank window has picked, not the tab shown in {name}'s window. Buy the bank itself (it's free) and its bag slots with the Purchase button in {name}'s bank window; the game asks you to confirm. Change other bank settings in the game's bank."]
            or L["When you talk to a banker, {name}'s bank window opens beside the game's bank. Right-click an item to move it between your bags and the bank. With both banks shown, right-click puts it into the bank that the game's bank window has picked, not the tab shown in {name}'s window. Buy bank tabs and change their settings in the game's bank."] },
        { type = "text", text = L["{name}'s alone hides the game's bank. Right-click on an item in {name}'s bags then stores it in the bank of the tab shown in {name}'s bank window, never uses or equips it, and does nothing in combat. With Shift, Ctrl or Alt held, right-click does what it does in the game's bags. The game's bank hides only while the game's bags are hidden too (Bags shown: {name}'s or Neither), because right-click in the game's bags would use the item. Picked while you are at a banker, the game's bank hides when you leave."] },
        Which.Entry(bankWhich),
        Which.Needs(bankWhich, { type = "slider", label = L["Bank slots per row"], key = "bankColumns", step = 1 }),
        Which.Needs(bankWhich, { type = "button", label = L["Put the bank window back"], onClick = function() BankWindow.ResetPosition() end }),
        { type = "tab", text = L["Sorting"] },
    }) do options[#options + 1] = e end
    -- The bank layout: only WoW Forever's bank has the choice (Bank.Layout),
    -- after the Window tab's last button.
    if Bank.BagSlotBank() then
        for i, e in ipairs(options) do
            if e.label == L["Put the All characters window back"] then
                table.insert(options, i + 1, Which.Needs(bankWhich, { type = "dropdown", label = L["Bank layout"],
                    choices = {
                        { value = "one", text = L["All in one"] },
                        { value = "tabs", text = L["Tabs"] },
                    },
                    tip = L["How {name}'s bank window shows your character bank. All in one puts the bank and every bank bag in one grid. Tabs shows one tab at a time, with a button for each. All in one is the default. The warband bank, where there is one, is always a view of its own."],
                    get = function() return Bank.Layout() end,
                    set = function(v) ns.SetBankLayout(v) end }))
                break
            end
        end
    end
    if Sort.CanSortBags() then
        options[#options + 1] = { type = "text", text = L["The Sort button at the top of the bag and bank windows tidies your items, as the game's own clean-up button does. It never sorts in combat. To leave a bag out of sorting, use the game's own menu for that bag."] }
    else
        options[#options + 1] = { type = "text", text = L["This game client has no sorting, so the bag and bank windows have no Sort button."] }
    end
    local get, set = Sort.RightToLeftAPI()
    if get then
        options[#options + 1] = { type = "toggle", label = L["Sort from right to left"],
            tip = L["The game's own setting, shared with its bags: sorting fills your last bag first instead of your backpack."],
            get = function() return ns.plain(get()) == true end,
            set = function(v) set(v and true or false) end }
    end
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
host:On("LIMITS_CHANGED", apply) -- a limit clamped a setting (Host:SetLimits)
host:OnReady(function()
    findOverlap()
    if not ns.overlap then hookKeys() end
    apply()
    addPage()
end)
host:On("THEME_CHANGED", function()
    Window.Restyle()
    BankWindow.Restyle()
end)
-- A new text size: the title, search, tab, heading and footer rows change
-- height.
host:On("SIZES_CHANGED", function()
    if Window.IsLaidOut() then Window.Layout() end
    if BankWindow.IsShown() then BankWindow.Layout() elseif BankWindow.IsLaidOut() then BankWindow.MarkStale() end
end)
