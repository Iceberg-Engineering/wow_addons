-- Fathom_Bags: the bank window (roadmap 3.8). It opens when you talk to a
-- banker (BANKFRAME_OPENED, or PLAYER_INTERACTION_MANAGER_FRAME_SHOW with a
-- banker type) and closes when the banker does; closing it yourself ends
-- the talk with the banker, as closing the game's bank does.
--
-- What it shows depends on the client, read from its constants:
--   - bank tabs (Enum.BagIndex.CharacterBankTab_1 and on): one tab at a
--     time, with a row of tab buttons, and the warband bank's tabs
--     (AccountBankTab_1 and on) after them where this character can use it.
--     The setting bank.layout ("one" or "tabs") can instead put every
--     bought character tab in one grid, in one view, with no tab buttons
--     for the character bank (the warband bank stays its own view). WoW
--     Forever's bank is a "bag-slot bank" (Bank.BagSlotBank): tab 1 is
--     the bank itself and tabs 2 to 9 are its bank bag slots, so there
--     "one" is the default (BankSlots.lua has the row of bag slots);
--   - an older bank: the bank itself (-1) and the bank bag slots after your
--     bags, in one grid, and the reagent bank as a second view where it is
--     unlocked.
-- Each slot is the same item button as in the bag window, under a parent
-- per bank bag or tab with SetID, so right-click moves an item between the
-- bags and the bank: the game's template does it, not Fathom. With the
-- game's bank showing too ("both"), right-click deposits into the bank the
-- game's own bank window has picked, not the tab shown in Fathom's. With
-- the game's bank hidden, the game's click has no bank type (its BankFrame
-- picks one only in OnShow, which never runs there), so on a bag slot a
-- frame of Fathom's own takes the right-click and stores the item into the
-- bank of the tab Fathom's window shows (Deposit.lua, R3.2). The game's
-- bank is hidden only while the game's bags are hidden too: their slots
-- have no catcher, and their right-click would use the item. Hiding the
-- game's bank is not yet confirmed in game, so the bank starts as "both":
-- the game's bank and Fathom's side by side. Buying bank tabs and changing
-- a tab's settings stay in the game's bank window (a bag-slot bank's slots
-- are bought in Fathom's window, BankSlots.lua).
--
-- The game's BankFrame is never moved under the hidden frame while it
-- shows at a banker: its OnHide ends the talk with the banker. Picked
-- then, it is hidden when the banker closes.
--
-- The deposit buttons (C_Bank.AutoDepositItemsIntoBank, or the older
-- DepositReagentBank) run only from a click, out of combat. The bank's
-- buttons are made the first time the bank opens, out of combat, and are
-- shared by every tab (R3.10, as the game's own bank pools its buttons):
-- one set, as many as the largest tab has slots, moved under the tab you
-- pick when it is laid out, out of combat.

local _, ns = ...
local host = ns.host
local L = host.L
local Kit = host:Kit()

local Bank = {}
ns.Bank = Bank

Bank.atBanker = false
Bank.MAX_TABS = 12      -- CharacterBankTab_N and AccountBankTab_N looked for
Bank.BESIDE_GAME = 760  -- how far right Fathom's bank starts when the game's shows too
Bank.THROTTLE = 0.1     -- seconds: one redraw for a burst of bank slot events
Bank.OPENER = {}        -- who opened the bags when the bank did (Bags.lua)

local PAD = 10
local views = {}        -- { kind, label, bags = { ... } }
local current = 1
local tabButtons = {}
local deposit, emptyNote
local closing = false   -- the window is closing because the banker closed

local function db() return host:GetDB() end

local bankType = ns.BankType

-- Is the game's bank hidden (Fathom's alone, or Neither)? Only while the
-- game's bags are hidden too, and where right-click can be caught
-- (Deposit.lua): otherwise a right-click on a bag item at the banker would
-- use or equip it.
function ns.BankHidesGame()
    local s = db()
    if not (s.bank.hideGame and s.hideGame and not ns.overlap) then return false end
    if Bank.IsModern() and not ns.Deposit.Supported() then return false end
    return true
end

function Bank.IsModern() return ns.EnumValue("BagIndex", "CharacterBankTab_1") ~= nil end

-- WoW Forever's bank: the client has C_Bank.BankBagTypeAndIDToInvSlot and
-- an interface below 20000 (as InvStore's SurnameClient reads it). There
-- character tab 1 is the bank itself and the other character tabs are the
-- bank's bag slots: buying a "tab" buys a slot, and the bag worn in it
-- gives that bag ID its size. Every other client is unchanged.
function Bank.BagSlotBank()
    if not (C_Bank and type(C_Bank.BankBagTypeAndIDToInvSlot) == "function" and Bank.IsModern()) then return false end
    local get = _G.GetBuildInfo
    if type(get) ~= "function" then return false end
    local _, _, _, iface = get()
    iface = ns.plain(iface)
    return type(iface) == "number" and iface < 20000
end

-- How the character bank is laid out: "one" (every bought tab's bag in
-- one grid) or "tabs" (a view per tab). Only a bag-slot bank has the
-- choice: on another client one grid would be far too tall, so a stored
-- "one" (say from a shared profile) is ignored there. The setting
-- bank.layout is "auto" (the default; "one" on a bag-slot bank), "one" or
-- "tabs".
function Bank.Layout()
    if not Bank.BagSlotBank() then return "tabs" end
    local v = db().bank.layout
    if v == "one" or v == "tabs" then return v end
    return "one"
end

local function canUse(kind)
    if not (C_Bank and C_Bank.CanUseBank) then return true end
    return ns.plain(C_Bank.CanUseBank(bankType(kind))) ~= false
end
Bank.CanUse = canUse

-- The names the player gave their tabs, by bag ID, where the client has them.
local function tabNames(kind)
    local names = {}
    if C_Bank and C_Bank.FetchPurchasedBankTabData then
        local ok, data = pcall(C_Bank.FetchPurchasedBankTabData, bankType(kind))
        if ok and type(data) == "table" then
            for _, t in ipairs(data) do
                local id, name = type(t) == "table" and ns.plain(t.ID), type(t) == "table" and ns.plain(t.name)
                if type(id) == "number" and type(name) == "string" and name ~= "" then names[id] = name end
            end
        end
    end
    return names
end

local function numSlots(bag) return tonumber(C_Container.GetContainerNumSlots(bag)) or 0 end

-- The bag IDs of the tabs the client names with this prefix, in order.
local function tabIDs(prefix)
    local ids = {}
    for i = 1, Bank.MAX_TABS do
        local id = ns.EnumValue("BagIndex", prefix .. i)
        if not id then break end
        ids[i] = id
    end
    return ids
end

local function addTabs(out, prefix, kind, label)
    if not canUse(kind) then return end
    local names = tabNames(kind)
    for i, id in ipairs(tabIDs(prefix)) do
        -- A tab not bought yet has no slots.
        if numSlots(id) > 0 then
            out[#out + 1] = { kind = kind, bags = { id }, label = names[id] or label:format(i) }
        end
    end
end

-- The bag IDs of the character tabs that are bought, as a set; nil when the
-- client can't say.
function Bank.PurchasedIDs()
    if not (C_Bank and C_Bank.FetchPurchasedBankTabIDs) then return nil end
    local ok, ids = pcall(C_Bank.FetchPurchasedBankTabIDs, bankType("character"))
    if not (ok and type(ids) == "table") then return nil end
    local set = {}
    for _, id in ipairs(ids) do
        id = ns.plain(id)
        if type(id) == "number" then set[id] = true end
    end
    return set
end

-- "one": every bought character tab's bag in one view, in order (the bank
-- itself, then the bank bags), and no tab buttons. A bag with no slots (a
-- slot bought, no bag in it yet) adds none.
local function addOne(out)
    if not canUse("character") then return end
    local bought, ids = Bank.PurchasedIDs(), {}
    for _, id in ipairs(tabIDs("CharacterBankTab_")) do
        if (bought and bought[id]) or numSlots(id) > 0 then ids[#ids + 1] = id end
    end
    if #ids > 0 then out[#out + 1] = { kind = "character", bags = ids, label = L["Bank"] } end
end

-- An older client's bank: the bank (-1), then NUM_BANKBAGSLOTS bank bag
-- slots after your own bags (NUM_TOTAL_EQUIPPED_BAG_SLOTS, which counts a
-- reagent bag, or NUM_BAG_SLOTS where there is none).
function Bank.ClassicBags()
    local ids = { ns.EnumValue("BagIndex", "Bank") or tonumber(BANK_CONTAINER) or -1 }
    local first = (tonumber(NUM_TOTAL_EQUIPPED_BAG_SLOTS) or tonumber(NUM_BAG_SLOTS) or 4) + 1
    local count = tonumber(NUM_BANKBAGSLOTS) or 7
    for bag = first, first + count - 1 do ids[#ids + 1] = bag end
    return ids
end

-- An older client's reagent bank, when it has one and it is unlocked.
function Bank.ReagentBank()
    local id = ns.EnumValue("BagIndex", "Reagentbank") or tonumber(REAGENTBANK_CONTAINER)
    if not id then return nil end
    if type(IsReagentBankUnlocked) == "function" and not IsReagentBankUnlocked() then return nil end
    if numSlots(id) == 0 then return nil end
    return id
end

-- The bag IDs a bank kind is made of on this client, all tabs the client
-- names (bought or not), in order: "character" (the character bank tabs,
-- or on an older client the bank, its bag slots and the reagent bank),
-- "account" (the warband tabs; none where the client has none).
function Bank.BagIDs(kind)
    local ids
    if kind == "account" then
        ids = tabIDs("AccountBankTab_")
    elseif Bank.IsModern() then
        ids = tabIDs("CharacterBankTab_")
    else
        ids = Bank.ClassicBags()
        local reagent = Bank.ReagentBank()
        if reagent then ids[#ids + 1] = reagent end
    end
    return ids
end

-- What the bank window can show, in order.
function Bank.Views()
    local out = {}
    if Bank.IsModern() then
        if Bank.Layout() == "one" then
            addOne(out)
        else
            addTabs(out, "CharacterBankTab_", "character", L["Tab %d"])
        end
        -- A bag-slot bank not bought yet: its own empty view comes first,
        -- whatever the warband bank adds (it holds the Purchase line).
        if #out == 0 and Bank.BagSlotBank() and ns.BankSlots.OpenWanted() then
            out[1] = { kind = "character", bags = {}, label = L["Bank"], empty = true }
        end
        addTabs(out, "AccountBankTab_", "account", L["Warband tab %d"])
    else
        out[1] = { kind = "bank", bags = Bank.ClassicBags(), label = L["Bank"] }
        local reagent = Bank.ReagentBank()
        if reagent then out[2] = { kind = "reagent", bags = { reagent }, label = L["Reagents"] } end
    end
    return out
end

local function viewKey(v) return v and (v.kind .. ":" .. table.concat(v.bags, ",")) or "" end

-- Read the views again (a tab bought, the reagent bank unlocked), keeping
-- the one you look at. Returns true when they changed.
function Bank.UpdateViews()
    local was, before = viewKey(views[current]), {}
    for i, v in ipairs(views) do before[i] = viewKey(v) .. "=" .. v.label end
    views = Bank.Views()
    current = 1
    local after = {}
    for i, v in ipairs(views) do
        after[i] = viewKey(v) .. "=" .. v.label
        if viewKey(v) == was then current = i end
    end
    return table.concat(before, ";") ~= table.concat(after, ";")
end

function Bank.GetViews() return views end
function Bank.Current() return views[current], current end

local function currentBags()
    local v = views[current]
    if not v then return {} end
    return v.bags
end

---------------------------------------------------------------------------
-- Deposit
---------------------------------------------------------------------------

-- What the deposit button does for the view you look at: "character"
-- (reagents into the bank), "account" (warbound items into the warband
-- bank), "reagent" (an older reagent bank), or nil (no button).
function Bank.DepositKind()
    local v = views[current]
    if not v or v.empty then return nil end
    if (v.kind == "character" or v.kind == "account") and C_Bank and C_Bank.AutoDepositItemsIntoBank then
        return v.kind
    end
    if (v.kind == "bank" or v.kind == "reagent") and type(DepositReagentBank) == "function" and Bank.ReagentBank() then
        return "reagent"
    end
    return nil
end

-- From the deposit button only, at the banker. Returns true when the game
-- was asked.
function Bank.Deposit()
    if InCombatLockdown() then
        host:Print(L["You can't move items into the bank in combat. Try again when combat ends."])
        return false
    end
    if not Bank.atBanker then return false end
    local kind = Bank.DepositKind()
    if kind == "reagent" then
        DepositReagentBank()
    elseif kind then
        C_Bank.AutoDepositItemsIntoBank(bankType(kind))
    else
        return false
    end
    return true
end

local function depositLabel(kind)
    if kind == "account" then return L["Deposit warbound items"] end
    return L["Deposit reagents"]
end

---------------------------------------------------------------------------
-- The window
---------------------------------------------------------------------------

local BankWindow, SORT_TIPS

-- The picked tab's button in the accent colour, the rest in text colour.
local function highlightTabs()
    for i, b in ipairs(tabButtons) do
        b.label:SetTextColor(host:Color(i == current and "accent" or "text"))
    end
end
Bank.TabButtons = function() return tabButtons end

-- The tab row: one button per view, wrapped to the window's width. Shown
-- only when there is more than one view. Returns its height.
local function anchorTabs(win, y, width)
    if #views < 2 then
        for _, b in ipairs(tabButtons) do b:Hide() end
        return 0
    end
    local h = Kit.px(24)
    local x, row = 0, 0
    for i, v in ipairs(views) do
        local b = tabButtons[i]
        if not b then
            b = Kit.button(win, v.label, function(self) Bank.ShowView(self.view) end)
            tabButtons[i] = b
        end
        b.view = i
        b:setLabel(v.label)
        local w = b:GetWidth() or 60
        if x > 0 and x + w > width then
            x, row = 0, row + 1
        end
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", win, "TOPLEFT", PAD + x, -(y + row * (h + 4)))
        b:Show()
        x = x + w + 4
    end
    for i = #views + 1, #tabButtons do tabButtons[i]:Hide() end
    highlightTabs()
    return (row + 1) * (h + 4) + 2
end

local function endInteraction()
    local close = (C_Bank and C_Bank.CloseBankFrame) or CloseBankFrame
    if type(close) == "function" then
        close()
        return
    end
    local pim = C_PlayerInteractionManager
    local banker = ns.EnumValue("PlayerInteractionType", "Banker")
    if pim and pim.ClearInteraction and banker then pim.ClearInteraction(banker) end
end

SORT_TIPS = {
    character = L["Sorts your character bank, as the game's own clean-up button does. Not in combat."],
    bank = L["Sorts your character bank, as the game's own clean-up button does. Not in combat."],
    account = L["Sorts your warband bank, as the game's own clean-up button does. Not in combat."],
    reagent = L["Sorts your reagent bank, as the game's own clean-up button does. Not in combat."],
}

BankWindow = ns.NewWindow({
    key = "bankLayout",
    name = "FathomBankWindow",
    title = L["Bank"],
    pointKey = "bankPoint",
    defaultPoint = function(win)
        -- Both banks show: start clear of the game's, on the left.
        local x = ns.BankHidesGame() and 40 or Bank.BESIDE_GAME
        win:SetPoint("TOPLEFT", UIParent, "TOPLEFT", x, -100)
    end,
    bags = currentBags,
    columns = function() return db().bankColumns end,
    passive = true,
    shared = true,
    minWidth = 320,
    anchorExtra = function(win, y, width, size)
        local h = anchorTabs(win, y, width)
        return h + ns.BankSlots.Anchor(win, y + h, width, size)
    end,
    -- The bank bag slots icon (older bank only; BankSlots.lua).
    rowButtons = function() return ns.BankSlots.RowButtons() end,
    sort = function()
        local v = views[current]
        if v then ns.Sort.Run(v.kind) end
    end,
    canSort = function()
        local v = views[current]
        return v ~= nil and not v.empty and ns.Sort.For(v.kind) ~= nil
    end,
    sortTip = L["Sorts your character bank, as the game's own clean-up button does. Not in combat."],
    onBuild = function(win)
        ns.BankSlots.Build(win)
        deposit = Kit.button(win, L["Deposit reagents"], function() Bank.Deposit() end)
        deposit:SetPoint("BOTTOMRIGHT", -PAD, 6)
        deposit:Hide()
        emptyNote = Kit.text(win, "body", 12, Kit.MUTED)
        emptyNote:SetPoint("TOPLEFT", BankWindow.Grid(), "TOPLEFT", 0, -4)
        emptyNote:SetWidth(300)
        emptyNote:SetJustifyH("LEFT")
        emptyNote:Hide()
    end,
    -- The note in an empty bank, as wide as the window, sets a least
    -- height for the grid so it fits at any text size.
    -- On a bag-slot bank with nothing bought yet, the note is one line and
    -- the cost and Purchase button go under it (BankSlots.AnchorEmpty; the
    -- first tab is free but has to be "bought"); elsewhere the old note.
    minGridHeight = function(width)
        if not emptyNote then return 0 end
        emptyNote:SetWidth(width)
        local extra = ns.BankSlots.AnchorEmpty(emptyNote)
        if #views > 0 and not (views[current] and views[current].empty) then return 0 end
        if extra > 0 then
            emptyNote:SetText(L["Your bank isn't open yet."])
        else
            emptyNote:SetText(L["You have no bank tabs yet. Buy one in the game's bank, which shows next to this window unless you picked {name}'s bank alone under Bags in /fathom."])
        end
        return (emptyNote:GetStringHeight() or 16) + 8 + extra
    end,
    onFooter = function()
        local sortButton = BankWindow.SortButton()
        local v = views[current]
        if sortButton and v then sortButton:SetTip(SORT_TIPS[v.kind] or SORT_TIPS.character) end
        local kind = Bank.DepositKind()
        if kind then
            deposit:setLabel(depositLabel(kind))
            deposit:SetTip(kind == "account"
                and L["Moves every warbound item in your bags into the warband bank. Not in combat."]
                or L["Moves every reagent in your bags into the bank. Not in combat."])
        end
        deposit:SetShown(kind ~= nil)
        emptyNote:SetShown(#views == 0 or (views[current] and views[current].empty) == true)
    end,
    onHide = function()
        -- Closed with its close button or Esc: end the talk with the
        -- banker, as the game's bank does. (The banker closing closes
        -- the window too; nothing more to do then.)
        ns.BankSlots.Sync()
        if Bank.atBanker and not closing then endInteraction() end
    end,
})
ns.BankWindow = BankWindow

-- Look at another view (a bank tab). The shared buttons move to it, out
-- of combat. In combat the tab shows at once only if the buttons are still
-- under it (their parents are plain frames); any other tab shows them when
-- combat ends, and says so.
function Bank.ShowView(i)
    if not views[i] then return end
    current = i
    highlightTabs()
    ns.BankSlots.SyncView()
    if InCombatLockdown() then
        BankWindow.ShowViewBags()
        local v = views[i]
        if v.bags[1] and not BankWindow.Button(v.bags[1], 1) then
            host:Print(L["This bank tab shows its items when combat ends."])
        end
    end
    BankWindow.Layout()
end

-- Does Fathom's bank window open at a banker?
function ns.BankActive()
    return db().bank.enabled and not ns.overlap and true or false
end

local pendingHide = false -- the game's bank is to hide when the banker closes

local function show()
    if Bank.UpdateViews() then BankWindow.MarkStale() end
    BankWindow.SetShown(true)
    ns.BankSlots.Update() -- (the empty view's Purchase line shows with the window)
    -- The game's bank, hidden, never opens the bags (its OnShow doesn't
    -- run), so Fathom's bank opens Fathom's bags, and closes them again
    -- with the banker if it opened them.
    if ns.BankHidesGame() then ns.OpenBagsFor(Bank.OPENER) end
end

local function hide()
    closing = true
    BankWindow.SetShown(false)
    closing = false
end

function Bank.OnOpen()
    if Bank.atBanker then return end -- (both events for one banker)
    Bank.atBanker = true
    -- (The game's BankFrame may have been made since the last apply.)
    Bank.ApplyHide()
    ns.Deposit.Update()
    if ns.BankActive() then show() end
    -- What the bank holds, for the All characters window (InvStore.lua),
    -- whichever bank window shows.
    ns.InvStore.OnBankOpen()
end

function Bank.OnClose()
    if not Bank.atBanker then return end
    Bank.atBanker = false
    ns.Deposit.Update()
    hide()
    ns.BankSlots.Sync() -- (the Purchase button goes with the window)
    ns.CloseBagsFor(Bank.OPENER)
    -- (BANKFRAME_CLOSED comes before the game hides its bank: a pending
    -- hide waits for that, through the OnHide hook below.)
end

-- Hide the game's bank, or put it back. Never while it is visible:
-- moving it under the hidden frame would run its OnHide (which ends the
-- talk with the banker and closes the bags) inside Fathom's call, so as
-- Fathom's code. Then it waits until the game hides its bank itself (the
-- banker closes; BANKFRAME_CLOSED comes before that, so atBanker is no
-- guide), and a line in chat says so. A hook on its OnHide (HookScript:
-- the game's handler runs untouched, first) tries again on the next
-- frame, outside the game's call.
local hooked = false
local function applyHide()
    local want = ns.BankHidesGame()
    local f = _G.BankFrame
    if want and not ns.Hide.IsBankHidden() and type(f) == "table" and f.IsVisible and f:IsVisible() then
        if not hooked and f.HookScript then
            hooked = true
            f:HookScript("OnHide", function()
                if pendingHide then C_Timer.After(0, Bank.ApplyHide) end
            end)
        end
        if not pendingHide then
            pendingHide = true
            host:Print(L["The game's bank hides when you leave the banker."])
        end
        return
    end
    pendingHide = false
    ns.Hide.ApplyBank(want)
end
function Bank.ApplyHide()
    -- Checked when it runs: a change in combat waits, and the banker may
    -- have opened by then.
    host:RunOutOfCombat(applyHide, "bankHide")
end
function Bank.IsHidePending() return pendingHide end

-- After a settings change: the game's bank hidden or back, and Fathom's
-- open (at a banker) or closed. Laid out again on its next open.
function Bank.Apply()
    Bank.ApplyHide()
    if ns.BankActive() then
        -- The views follow the layout setting (one grid or tabs). Not in
        -- combat: the buttons move under their bags out of combat only,
        -- and the views must not change before they do.
        local function refresh()
            -- The Purchase line follows the views.
            if Bank.UpdateViews() then ns.BankSlots.SyncView() end
            if BankWindow.IsLaidOut() then
                BankWindow.MarkStale()
                if BankWindow.IsShown() then BankWindow.Layout() end
            end
        end
        if BankWindow.IsLaidOut() and InCombatLockdown() then
            host:RunOutOfCombat(refresh, "bankViews")
        else
            refresh()
        end
        if Bank.atBanker and not BankWindow.IsShown() then show() end
    else
        hide()
    end
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------

local function isBanker(kind)
    kind = ns.plain(kind)
    if type(kind) ~= "number" then return false end
    for _, name in ipairs({ "Banker", "AccountBanker", "CharacterBanker" }) do
        if ns.EnumValue("PlayerInteractionType", name) == kind then return true end
    end
    return false
end
Bank.IsBanker = isBanker

-- Slot and tab events come in bursts, and an item moved into the bank tab
-- in view also sends BAG_UPDATE for that tab (Bags.lua marks it and passes
-- it here): one redraw after a short wait for all of them, of the bags
-- marked (the bank's own events name no tab, so they mark the whole view).
local pending = false
local function changed()
    pending = false
    if not Bank.atBanker or not BankWindow.IsShown() then
        BankWindow.OnBagsChanged() -- (closed: only marked for a redraw on the next open)
        return
    end
    if Bank.UpdateViews() then
        BankWindow.Layout()
    else
        BankWindow.OnBagsChanged()
    end
    ns.BankSlots.Draw() -- (a bank bag put on or taken off: its icon)
end
function Bank.Changed()
    if pending then return end
    pending = true
    C_Timer.After(Bank.THROTTLE, changed)
end

local events = CreateFrame("Frame")
for _, e in ipairs({
    "BANKFRAME_OPENED", "BANKFRAME_CLOSED", "PLAYER_INTERACTION_MANAGER_FRAME_SHOW",
    "PLAYER_INTERACTION_MANAGER_FRAME_HIDE", "PLAYERBANKSLOTS_CHANGED", "PLAYERREAGENTBANKSLOTS_CHANGED",
    "PLAYERBANKBAGSLOTS_CHANGED", "BANK_TABS_CHANGED", "BANK_TAB_SETTINGS_UPDATED",
    "PLAYER_ACCOUNT_BANK_TAB_SLOTS_CHANGED", "REAGENTBANK_PURCHASED",
}) do
    -- An event this client doesn't have is skipped rather than an error.
    pcall(events.RegisterEvent, events, e)
end
events:SetScript("OnEvent", function(_, event, a1)
    if event == "BANKFRAME_OPENED" then
        Bank.OnOpen()
    elseif event == "BANKFRAME_CLOSED" then
        Bank.OnClose()
    elseif event == "PLAYER_INTERACTION_MANAGER_FRAME_SHOW" then
        if isBanker(a1) then Bank.OnOpen() end
    elseif event == "PLAYER_INTERACTION_MANAGER_FRAME_HIDE" then
        if isBanker(a1) then Bank.OnClose() end
    else
        -- A bank slot bought, by the game's own Purchase button.
        if event == "PLAYERBANKBAGSLOTS_CHANGED" or event == "BANK_TABS_CHANGED"
            or event == "PLAYERBANKSLOTS_CHANGED" then
            -- The first tab bought: the empty view gives way to the bank
            -- (the views are read again here, so the line's layout and the
            -- bank's are one).
            local first = #views == 0 or (views[current] and views[current].empty)
            if first and Bank.UpdateViews() then BankWindow.MarkStale() end
            ns.BankSlots.Draw() -- (a slot bought: the row, the price and the Purchase button)
        end
        BankWindow.MarkAll()
        Bank.Changed()
        ns.InvStore.OnBankChanged()
    end
end)
