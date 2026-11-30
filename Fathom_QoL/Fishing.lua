-- Fathom_QoL: fishing (roadmap 5.13), in place of the parts of the
-- FishFry addon in daily use. With a fishing pole equipped and out of
-- combat, one key (Space by default) casts Fishing and, while the bobber
-- is out, reels in; a wider soft-interact reach and auto loot only while
-- fishing; optionally the splash made louder; a double right-click casts;
-- a small bar for a lure, swapping the pole and back, and a campfire; and
-- catch sessions (FishingSessions.lua) with their list window
-- (FishingList.lua).
--
-- The key. A secure state handler of Fathom's (the owner) follows a state
-- driver that says "on" only with a pole equipped and none of combat,
-- mount, vehicle, swimming or flying; its restricted snippet (BIND) clears
-- the owner's bindings and, while on, binds the key as a priority override
-- to Fathom's cast button, or to the game's INTERACTTARGET while the
-- owner's reel attribute is set. So in combat, mounted or swimming the key
-- is the player's own (Space jumps and swims up), whatever Fathom's own
-- code does or doesn't get to run. Insecure code only sets attributes
-- (reel, yield, away, key) out of combat and asks the snippet to bind
-- again (owner:Execute); every timer that touches a binding checks
-- InCombatLockdown first.
--
-- One key, two helpers: the dialogue key (DialogKey.lua) may set its
-- one-shot binding on the same key. It asks first (ShareKey's yield): the
-- owner's yield attribute makes the snippet clear the fishing binding, and
-- reclaim gives it back, so only one priority binding is on the key.
--
-- CVars go through the core's KeepCVar: the player's value and Fathom's are
-- kept in saved settings, a value goes back only while it is still
-- Fathom's, and one left over from a crash goes back at the next login.
--
-- Nothing is written on the game's frames. The one hook is a HookScript on
-- WorldFrame's OnMouseDown (the double right-click), made the first time
-- the helper and that setting are on, and idle while either is off.

local _, ns = ...
local host = ns.host
local L = ns.L
local Secret = Fathom.Secret
local Keep = Fathom.KeepCVar

local Fishing = {}
ns.Fishing = Fishing

Fishing.CAST = "FathomFishingCast"
Fishing.CAST_CLICK = "FathomFishingCastClick"
-- Fishing's ranks on the vanilla world.
Fishing.SPELLS = { [7620] = true, [7731] = true, [7732] = true, [18248] = true }
Fishing.CAMPFIRE = 818
-- After the loot window closes the key casts again only this much later,
-- so a key held down doesn't cast at once.
Fishing.AFTER_LOOT = 0.2
-- A cast that ended with no loot (a fish that got away, a moved or
-- interrupted cast): the key goes back to casting this much later.
Fishing.AFTER_MISS = 0.5
-- Fishing ends (the CVars go back) this long after the last cast.
Fishing.IDLE = 10 * 60
-- Two right presses this close make a double click, and the cast binding
-- on the mouse waits this long for the release.
Fishing.DOUBLE = 0.4
Fishing.CLICK_HOLD = 0.3

-- Lures by their fishing bonus (best first), and poles likewise. A pole
-- not listed still counts as a pole (its item type), with no bonus.
Fishing.LURES = {
    { 6533, 100 }, { 34861, 100 }, { 6532, 75 }, { 7307, 75 }, { 6530, 50 }, { 6811, 50 }, { 6529, 25 },
}
Fishing.POLES = { [19970] = 35, [19022] = 25, [6367] = 20, [6366] = 15, [6365] = 5, [12225] = 3, [6256] = 0 }

-- While fishing: the bobber within reach of the interact key, and auto
-- loot (that one only until the loot window closes).
Fishing.REACH = { SoftTargetInteract = "3", SoftTargetInteractArc = "2", SoftTargetInteractRange = "40" }
-- Hear the splash: effects and master volume raised to at least these
-- (never lowered), effects switched on, music and ambience off.
Fishing.LOUDER = { Sound_SFXVolume = 1, Sound_MasterVolume = 0.75 }
Fishing.QUIET = { Sound_EnableSFX = "1", Sound_EnableMusic = "0", Sound_EnableAmbience = "0" }
Fishing.MODULE = "QoL"

-- The owner's snippet: runs on each change of the driver's state and when
-- insecure code asks (owner:Execute, out of combat only).
Fishing.BIND = [[
    self:ClearBindings()
    local key = self:GetAttribute("key")
    if not key or self:GetAttribute("state-fishing") ~= "on" then return end
    if self:GetAttribute("yield") or self:GetAttribute("away") then return end
    if self:GetAttribute("reel") then
        self:SetBinding(true, key, "INTERACTTARGET")
    else
        self:SetBindingClick(true, key, "FathomFishingCast")
    end
]]

local owner, castButton, clickButton, clicker, events
local listening = false
local hooked = { world = false }
local fishing = false     -- the CVars are Fathom's now (from a cast until it ends)
local channeling = false  -- a Fishing channel is running
local looted = false      -- loot opened since the last cast
local endAfterCast = false -- the pole came off mid-cast: the session ends after it
local poleWasOn = false
local reelTimer, idleTimer, clickTimer
local lastRight = 0
local weapons = {}        -- the last main and off hand seen without a pole: [16], [17] = link
local pending = {}        -- [loot slot] = { itemID, count } read at loot open
local read = {}           -- [loot slot] = true once read in this loot window

local function db() return host:GetDB() end
local function on() return db().fishing and true or false end
local function sessionsOn() return on() and db().fishingSessions and true or false end
Fishing.On = on

local function cvarsKept()
    local list = {}
    for k in pairs(Fishing.REACH) do list[#list + 1] = k end
    list[#list + 1] = "autoLootDefault"
    for k in pairs(Fishing.LOUDER) do list[#list + 1] = k end
    for k in pairs(Fishing.QUIET) do list[#list + 1] = k end
    return list
end
Fishing.CVARS = cvarsKept()

---------------------------------------------------------------------------
-- The pole
---------------------------------------------------------------------------

-- The game's name for fishing poles in this language (the item type the
-- state driver and IsEquippedItemType take).
function Fishing.PoleType()
    local weapon = Enum and Enum.ItemClass and Enum.ItemClass.Weapon or 2
    local sub = Enum and Enum.ItemWeaponSubclass and Enum.ItemWeaponSubclass.Fishingpole or 20
    local name = C_Item and C_Item.GetItemSubClassInfo and Secret.Plain((C_Item.GetItemSubClassInfo(weapon, sub)))
    if type(name) ~= "string" or name == "" then name = "Fishing Poles" end
    return name
end

function Fishing.PoleOn()
    local isType = (C_Item and C_Item.IsEquippedItemType) or _G.IsEquippedItemType
    if not isType then return false end
    return Secret.Plain(isType(Fishing.PoleType())) == true
end

function Fishing.Driver()
    return "[combat] off; [mounted] off; [vehicleui] off; [swimming] off; [flying] off; [@player,dead] off; [equipped:"
        .. Fishing.PoleType() .. "] on; off"
end

function Fishing.BarDriver()
    return "[combat] hide; [equipped:" .. Fishing.PoleType() .. "] show; hide"
end

local function isFishing(spellID)
    local id = Secret.Number(spellID)
    return id ~= nil and Fishing.SPELLS[id] == true
end

local function itemIDOf(link)
    link = Secret.Plain(link)
    if type(link) ~= "string" then return nil end
    return tonumber(link:match("item:(%d+)"))
end

-- The best pole in the bags: its item ID, or nil.
function Fishing.BestPole()
    if not C_Container then return nil end
    local best, bonus
    for bag = 0, (NUM_BAG_SLOTS or 4) do
        for slot = 1, (Secret.Number(C_Container.GetContainerNumSlots(bag)) or 0) do
            local id = Secret.Number(C_Container.GetContainerItemID(bag, slot))
            if id then
                local b = Fishing.POLES[id]
                if b == nil and C_Item and C_Item.GetItemInfoInstant then
                    local _, _, _, _, _, class, sub = C_Item.GetItemInfoInstant(id)
                    if Secret.Number(class) == 2 and Secret.Number(sub) == 20 then b = 0 end
                end
                if b and (not bonus or b > bonus) then best, bonus = id, b end
            end
        end
    end
    return best
end

-- The best lure in the bags: its item ID, or nil.
function Fishing.BestLure()
    local countOf = C_Item and C_Item.GetItemCount
    if not countOf then return nil end
    for _, l in ipairs(Fishing.LURES) do
        if (Secret.Number(countOf(l[1])) or 0) > 0 then return l[1] end
    end
    return nil
end

-- A lure on the pole now (a temporary enchant on the main hand).
function Fishing.LureOn()
    if C_Item and C_Item.GetWeaponEnchantInfo and Enum and Enum.WeaponSlot then
        local list = C_Item.GetWeaponEnchantInfo(Enum.WeaponSlot.MainHand)
        if type(list) == "table" then
            -- A lure is a temporary enchant; a permanent one on the pole
            -- isn't (an enchant type the client doesn't give counts).
            local temporary = Enum.ItemEnchantType and Enum.ItemEnchantType.Temporary or 2
            for _, e in pairs(list) do
                if type(e) == "table" and Secret.Plain(e.hasEnchant) == true then
                    local kind = Secret.Number(e.enchantType)
                    if kind == nil or kind == temporary then return true end
                end
            end
        end
        return false
    end
    if _G.GetWeaponEnchantInfo then return Secret.Plain((_G.GetWeaponEnchantInfo())) == true end
    return false
end

-- The weapons in the hands now, kept while no pole is on, so the swap
-- button can put them back.
local function noteWeapons()
    if Fishing.PoleOn() then return end
    weapons[16] = Secret.Plain(GetInventoryItemLink("player", 16))
    weapons[17] = Secret.Plain(GetInventoryItemLink("player", 17))
end

-- Equip the best pole, or put back the weapons from before it. Out of
-- combat only.
function Fishing.SwapPole()
    if InCombatLockdown() then
        host:Print(L["The pole can't be swapped in combat."])
        return false
    end
    local equip = C_Item and C_Item.EquipItemByName or _G.EquipItemByName
    if not equip then return false end
    if Fishing.PoleOn() then
        local main, off = weapons[16], weapons[17]
        if not main and not off then
            host:Print(L["No weapons to put back: none were seen before the pole."])
            return false
        end
        if main then equip(main, 16) end
        if off then
            -- After the main hand, which frees the off hand from a
            -- two-handed pole.
            C_Timer.After(0.5, function()
                if not InCombatLockdown() then ns.safe(equip, off, 17) end
            end)
        end
        return true
    end
    noteWeapons()
    local pole = Fishing.BestPole()
    if not pole then
        host:Print(L["No fishing pole in your bags."])
        return false
    end
    equip(pole)
    return true
end

---------------------------------------------------------------------------
-- The key
---------------------------------------------------------------------------

local function bind()
    if owner and not InCombatLockdown() then owner:Execute(Fishing.BIND) end
end

local function setReel(v)
    if not owner or InCombatLockdown() then return end
    v = v and true or nil
    if owner:GetAttribute("reel") == v then return end
    owner:SetAttribute("reel", v)
    bind()
end

local function cancelReel()
    if reelTimer then
        reelTimer:Cancel()
        reelTimer = nil
    end
end

-- The key back to casting, after delay.
local function castAgainIn(delay)
    cancelReel()
    reelTimer = C_Timer.NewTimer(delay, function()
        reelTimer = nil
        if InCombatLockdown() then return end -- combat end sets it again
        ns.safe(setReel, false)
    end)
end

local function makeButtons()
    if castButton or InCombatLockdown() then return castButton end
    local spell = Secret.Plain(C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(7620)) or 7620
    castButton = CreateFrame("Button", Fishing.CAST, UIParent, "SecureActionButtonTemplate")
    castButton:SetAttribute("type", "spell")
    castButton:SetAttribute("spell", spell)
    castButton:RegisterForClicks("AnyDown", "AnyUp")
    castButton:SetSize(1, 1)
    castButton:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 0, 0)
    castButton:EnableMouse(false)
    castButton:Hide()
    -- The double right-click's: casts on the release whatever
    -- ActionButtonUseKeyDown says (the press already went to the world).
    clickButton = CreateFrame("Button", Fishing.CAST_CLICK, UIParent, "SecureActionButtonTemplate")
    clickButton:SetAttribute("type", "spell")
    clickButton:SetAttribute("spell", spell)
    clickButton:SetAttribute("useOnKeyDown", false)
    clickButton:RegisterForClicks("AnyDown", "AnyUp")
    clickButton:SetSize(1, 1)
    clickButton:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 0, 0)
    clickButton:EnableMouse(false)
    clickButton:Hide()
    -- Its own binding owner, apart from the key's (whose snippet clears
    -- every binding of its owner).
    clicker = CreateFrame("Frame", nil, UIParent)
    clickButton:SetScript("PostClick", function(_, _, down)
        if not down then ns.safe(Fishing.Unclick) end
    end)

    owner = CreateFrame("Frame", "FathomFishingKey", UIParent, "SecureHandlerStateTemplate")
    owner:SetAttribute("_onstate-fishing", Fishing.BIND)
    return castButton
end

-- Start or stop following the driver. Out of combat only; in combat the
-- driver already says off.
local function drive(want)
    if InCombatLockdown() or not owner then return end
    if want then
        owner:SetAttribute("key", db().fishingBind ~= "" and db().fishingBind or nil)
        owner:SetAttribute("away", UnitIsDeadOrGhost("player") and true or nil)
        owner:SetAttribute("yield", nil)
        RegisterStateDriver(owner, "fishing", Fishing.Driver())
        bind()
    else
        UnregisterStateDriver(owner, "fishing")
        owner:SetAttribute("state-fishing", "off")
        owner:SetAttribute("reel", nil)
        owner:SetAttribute("yield", nil)
        ClearOverrideBindings(owner)
    end
end

-- The dialogue key's hook on a shared key (DialogKey.ShareKey).
local function sharesKey(key) return on() and owner and key == db().fishingBind end
local sharer = {
    yield = function(key)
        if not sharesKey(key) or InCombatLockdown() then return end
        owner:SetAttribute("yield", true)
        bind()
    end,
    -- Any yield is given back, whatever the key is now (the fishing key
    -- may have changed while the dialogue key held the old one).
    reclaim = function()
        if not owner or InCombatLockdown() or not owner:GetAttribute("yield") then return end
        owner:SetAttribute("yield", nil)
        bind()
    end,
}
Fishing.sharer = sharer

---------------------------------------------------------------------------
-- Double right-click
---------------------------------------------------------------------------

function Fishing.Unclick()
    if clickTimer then
        clickTimer:Cancel()
        clickTimer = nil
    end
    if clicker and not InCombatLockdown() then ClearOverrideBindings(clicker) end
end

local function onWorldMouseDown(_, button)
    if button ~= "RightButton" then return end
    if not (on() and db().fishingDoubleClick) or InCombatLockdown() or not owner
        or owner:GetAttribute("state-fishing") ~= "on" or owner:GetAttribute("away") then
        lastRight = 0
        return
    end
    local now = GetTime()
    if now - lastRight > Fishing.DOUBLE then
        lastRight = now
        return
    end
    lastRight = 0
    SetOverrideBindingClick(clicker, true, "BUTTON2", Fishing.CAST_CLICK)
    if clickTimer then clickTimer:Cancel() end
    clickTimer = C_Timer.NewTimer(Fishing.CLICK_HOLD, function()
        clickTimer = nil
        if InCombatLockdown() then return end -- combat start cleared it
        ns.safe(Fishing.Unclick)
    end)
end

local function hookWorld()
    if hooked.world or not db().fishingDoubleClick or not WorldFrame then return end
    hooked.world = true
    WorldFrame:HookScript("OnMouseDown", function(...) ns.safe(onWorldMouseDown, ...) end)
end

---------------------------------------------------------------------------
-- CVars while fishing
---------------------------------------------------------------------------

local function set(cvar, value)
    if InCombatLockdown() then return end
    Keep.Set(Fishing.MODULE, cvar, tostring(value))
end

local function restore(cvar)
    if Keep.Kept(cvar) ~= nil then Keep.Restore(cvar) end
end

-- Every CVar of the helper back (each only if still Fathom's). Out of
-- combat: queued until combat ends otherwise.
-- The louder splash's CVars back (unticked while fishing).
function Fishing.RestoreSound()
    host:RunOutOfCombat(function()
        for cvar in pairs(Fishing.LOUDER) do restore(cvar) end
        for cvar in pairs(Fishing.QUIET) do restore(cvar) end
    end, "fishing:sound")
end

function Fishing.RestoreAll()
    host:RunOutOfCombat(function()
        for _, cvar in ipairs(Fishing.CVARS) do restore(cvar) end
    end, "fishing:cvars")
end

local function restoreLoot()
    host:RunOutOfCombat(function() restore("autoLootDefault") end, "fishing:loot")
end

local function startFishing()
    if InCombatLockdown() then return end
    fishing = true
    for cvar, value in pairs(Fishing.REACH) do set(cvar, value) end
    set("autoLootDefault", "1")
    if db().fishingSound then
        for cvar, least in pairs(Fishing.LOUDER) do
            local now = tonumber(Secret.Plain(GetCVar(cvar)))
            if now and now < least then set(cvar, least) end
        end
        for cvar, value in pairs(Fishing.QUIET) do set(cvar, value) end
    end
    if idleTimer then idleTimer:Cancel() end
    idleTimer = C_Timer.NewTimer(Fishing.IDLE, function()
        idleTimer = nil
        ns.safe(Fishing.Stop)
    end)
end

-- Fishing is over (the pole came off, ten idle minutes, switched off).
function Fishing.Stop()
    fishing = false
    if idleTimer then
        idleTimer:Cancel()
        idleTimer = nil
    end
    Fishing.RestoreAll()
end

---------------------------------------------------------------------------
-- Catches
---------------------------------------------------------------------------

local function slotType(slot)
    local item = Enum and Enum.LootSlotType and Enum.LootSlotType.Item or 1
    return Secret.Number(GetLootSlotType(slot)) == item
end

-- Read the loot window's items (coins and currencies left out); each is
-- counted when its slot clears (LOOT_SLOT_CLEARED), so an item left behind
-- isn't. Readable in combat too.
local function readLoot()
    if not sessionsOn() or not ns.FishLog.Current() then return end
    if Secret.Plain(IsFishingLoot()) ~= true then return end
    for slot = 1, Secret.Number(GetNumLootItems()) or 0 do
        -- Each slot once per loot window: LOOT_READY and LOOT_OPENED both
        -- read, and a slot already cleared between them stays counted once.
        if not read[slot] and slotType(slot) then
            local id = itemIDOf(GetLootSlotLink(slot))
            local count = Secret.Number(select(3, GetLootSlotInfo(slot)))
            if id then
                read[slot] = true
                pending[slot] = { id, count or 1 }
            end
        end
    end
end

local function endSession()
    endAfterCast = false
    ns.FishLog.Stop()
end

---------------------------------------------------------------------------
-- The bar
---------------------------------------------------------------------------

local bar
local SIZE, GAP = 30, 4

local function barButton(template, icon, tip)
    local b = CreateFrame("Button", nil, bar, template)
    b:SetSize(SIZE, SIZE)
    local K = host:Kit()
    K.fill(b, "BACKGROUND", "surface2"):SetAllPoints()
    K.border(b, "line2")
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetPoint("TOPLEFT", 2, -2)
    b.icon:SetPoint("BOTTOMRIGHT", -2, 2)
    b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    if icon then b.icon:SetTexture(icon) end
    if K.SetTip then K.SetTip(b, tip) end
    -- A secure button acts on the edge ActionButtonUseKeyDown says, so it
    -- must hear both: registered for the release only, a client acting on
    -- the press never uses the lure or lights the fire. The plain buttons
    -- run their own OnClick, once, on the release.
    if template then b:RegisterForClicks("AnyDown", "AnyUp") else b:RegisterForClicks("AnyUp") end
    return b
end

-- Place the shown buttons in a row. Out of combat (secure children).
local function layout()
    if not bar or InCombatLockdown() then return end
    local x = GAP
    for _, b in ipairs(bar.buttons) do
        if b:IsShown() then
            b:ClearAllPoints()
            b:SetPoint("LEFT", bar, "LEFT", x, 0)
            x = x + SIZE + GAP
        end
    end
    bar:SetSize(math.max(x, SIZE + 2 * GAP), SIZE + 2 * GAP)
end

-- The lure button's item and grey, and the campfire shown only when known.
function Fishing.RefreshBar()
    if not bar then return end
    local lure = Fishing.BestLure()
    bar.lure.icon:SetTexture(lure and C_Item.GetItemIconByID and C_Item.GetItemIconByID(lure) or 134335)
    local grey = not lure or Fishing.LureOn()
    bar.lure.icon:SetDesaturated(grey)
    bar.lure.icon:SetAlpha(grey and 0.5 or 1)
    if InCombatLockdown() then return end
    if lure ~= bar.lureID then
        bar.lureID = lure
        bar.lure:SetAttribute("macrotext", lure and ("/use item:" .. lure .. "\n/use 16") or nil)
    end
    local known = C_SpellBook and C_SpellBook.IsSpellKnown and Secret.Plain(C_SpellBook.IsSpellKnown(Fishing.CAMPFIRE))
    if known == true then bar.fire:Show() else bar.fire:Hide() end
    layout()
end

local function makeBar()
    if bar or InCombatLockdown() then return bar end
    bar = CreateFrame("Frame", "FathomFishingBar", UIParent, "SecureHandlerStateTemplate")
    -- Above the action bars: an action bar (even an empty, faded one) at
    -- the same strata and level under the fishing bar took the mouse at
    -- the buttons' edges, so their tooltips showed only in the middle.
    bar:SetFrameLevel(20)
    local K = host:Kit()
    K.fill(bar, "BACKGROUND", "bg", 0.9):SetAllPoints()
    K.border(bar, "line")
    bar.buttons = {}
    bar.lure = barButton("SecureActionButtonTemplate", 134335,
        L["Put the best lure in your bags on your pole. Greyed while a lure is on it."])
    bar.lure:SetAttribute("type", "macro")
    bar.pole = barButton(nil, 132932, L["Put back the weapons you had before the pole (out of combat). /fathom fishing pole equips your best pole."])
    bar.pole:SetScript("OnClick", function() ns.safe(Fishing.SwapPole) end)
    local fireName = Secret.Plain(C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(Fishing.CAMPFIRE))
    bar.fire = barButton("SecureActionButtonTemplate",
        C_Spell and C_Spell.GetSpellTexture and Secret.Plain(C_Spell.GetSpellTexture(Fishing.CAMPFIRE)) or 135805,
        L["Build a campfire."])
    bar.fire:SetAttribute("type", "spell")
    bar.fire:SetAttribute("spell", fireName or Fishing.CAMPFIRE)
    bar.list = barButton(nil, 133734, L["Your fishing sessions."])
    bar.list:SetScript("OnClick", function() ns.safe(ns.FishingList.Toggle) end)
    bar.buttons = { bar.lure, bar.pole, bar.fire, bar.list }
    bar:Hide()
    host:AddMovable(bar, "fishing", { label = L["Fishing bar"], point = "BOTTOM", x = 0, y = 220, visible = on })
    layout()
    return bar
end

local function showBar(want)
    if InCombatLockdown() then return end
    if want then
        if not makeBar() then return end
        RegisterStateDriver(bar, "visibility", Fishing.BarDriver())
        Fishing.RefreshBar()
    elseif bar then
        UnregisterStateDriver(bar, "visibility")
        bar:Hide()
    end
    if Fathom.EditMode and Fathom.EditMode.UpdateOverlay then Fathom.EditMode.UpdateOverlay("QoL.fishing") end
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------

local function poleEvents(want)
    if not events then return end
    if want then
        events:RegisterEvent("BAG_UPDATE_DELAYED")
        events:RegisterUnitEvent("UNIT_INVENTORY_CHANGED", "player")
    else
        events:UnregisterEvent("BAG_UPDATE_DELAYED")
        events:UnregisterEvent("UNIT_INVENTORY_CHANGED")
    end
end

local function setAway()
    if not owner or InCombatLockdown() then return end
    owner:SetAttribute("away", UnitIsDeadOrGhost("player") and true or nil)
    bind()
end

local HANDLERS = {
    UNIT_SPELLCAST_CHANNEL_START = function(unit, _, spellID)
        if unit ~= "player" or not isFishing(spellID) then return end
        channeling, looted, endAfterCast = true, false, false
        cancelReel()
        wipe(pending)
        wipe(read)
        setReel(true)
        startFishing()
        if sessionsOn() and Fishing.PoleOn() then ns.FishLog.Cast() end
    end,
    UNIT_SPELLCAST_CHANNEL_STOP = function(unit, _, spellID)
        if unit ~= "player" or not isFishing(spellID) then return end
        channeling = false
        C_Timer.After(Fishing.AFTER_MISS, function()
            if looted or channeling then return end
            if not InCombatLockdown() then ns.safe(setReel, false) end
            if endAfterCast then ns.safe(endSession) end
        end)
    end,
    LOOT_READY = function()
        if Secret.Plain(IsFishingLoot()) == true then looted = true end
        readLoot()
    end,
    LOOT_OPENED = function()
        if Secret.Plain(IsFishingLoot()) == true then looted = true end
        readLoot()
    end,
    LOOT_SLOT_CLEARED = function(slot)
        slot = Secret.Number(slot)
        local p = slot and pending[slot]
        if not p then return end
        pending[slot] = nil
        ns.FishLog.Catch(p[1], p[2])
    end,
    LOOT_CLOSED = function()
        wipe(pending)
        wipe(read)
        restoreLoot()
        if looted then castAgainIn(Fishing.AFTER_LOOT) end
        looted = false
        if endAfterCast and not channeling then endSession() end
    end,
    PLAYER_EQUIPMENT_CHANGED = function(slot)
        local now = Fishing.PoleOn()
        if not now then
            local s = Secret.Number(slot)
            if s == 16 or s == 17 or s == nil then noteWeapons() end
        end
        if now == poleWasOn then return end
        poleWasOn = now
        poleEvents(now)
        if now then
            Fishing.RefreshBar()
            return
        end
        -- The pole came off: fishing ends; the session too, after a cast
        -- still running or its loot.
        Fishing.Stop()
        if channeling or looted then endAfterCast = true else endSession() end
    end,
    BAG_UPDATE_DELAYED = function() Fishing.RefreshBar() end,
    UNIT_INVENTORY_CHANGED = function() Fishing.RefreshBar() end,
    PLAYER_DEAD = setAway,
    PLAYER_ALIVE = setAway,
    PLAYER_UNGHOST = setAway,
    -- Fires just before lockdown: the mouse binding can still go.
    PLAYER_REGEN_DISABLED = function() Fishing.Unclick() end,
    PLAYER_REGEN_ENABLED = function()
        Fishing.Listen()
        if not owner then return end
        -- The reel state as it is now (a cast may have ended in combat).
        setReel(channeling)
        setAway()
        Fishing.RefreshBar()
    end,
}
local EVENTS = { "UNIT_SPELLCAST_CHANNEL_START", "UNIT_SPELLCAST_CHANNEL_STOP", "LOOT_READY", "LOOT_OPENED",
    "LOOT_SLOT_CLEARED", "LOOT_CLOSED", "PLAYER_EQUIPMENT_CHANGED", "PLAYER_DEAD", "PLAYER_ALIVE", "PLAYER_UNGHOST",
    "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED" }
local UNIT_EVENTS = { UNIT_SPELLCAST_CHANNEL_START = true, UNIT_SPELLCAST_CHANNEL_STOP = true }

local registeredDialog = false

-- Register what the switch needs now. Called at load, when a setting
-- changes on the settings page, and after combat.
function Fishing.Listen()
    local want = on()
    if want and not events then
        events = CreateFrame("Frame")
        events:SetScript("OnEvent", function(_, event, ...)
            local fn = HANDLERS[event]
            if fn then ns.safe(fn, ...) end
        end)
    end
    if events and want ~= listening then
        listening = want
        for _, e in ipairs(EVENTS) do
            if not want then
                events:UnregisterEvent(e)
            elseif UNIT_EVENTS[e] then
                events:RegisterUnitEvent(e, "player")
            else
                events:RegisterEvent(e)
            end
        end
        poleWasOn = want and Fishing.PoleOn() or false
        poleEvents(want and poleWasOn)
        if want then
            noteWeapons()
        else
            -- Off: fishing ends now, the session with it.
            channeling, looted = false, false
            cancelReel()
            Fishing.Stop()
            endSession()
        end
    end
    if want and not registeredDialog and ns.DialogKey and ns.DialogKey.ShareKey then
        registeredDialog = true
        ns.DialogKey.ShareKey(sharer)
    end
    if want then hookWorld() end
    if not sessionsOn() then endSession() end
    if not (want and db().fishingSound) then Fishing.RestoreSound() end
    if InCombatLockdown() then
        -- The secure part waits for combat to end. Queued, not left to
        -- PLAYER_REGEN_ENABLED: switched off, that event is gone already.
        host:RunOutOfCombat(Fishing.Listen, "fishing:listen")
        return
    end
    if want then makeButtons() end
    drive(want)
    showBar(want)
    if not want then Fishing.Unclick() end
end

-- At load, once logged in: CVars left over from a crash or a disconnect go
-- back (each only if still Fathom's), and this character's session carries
-- on or ends.
host:OnReady(function()
    if not fishing then Fishing.RestoreAll() end
    ns.FishLog.Resume(on() and db().fishingSessions and Fishing.PoleOn())
end)
-- Leaving the game: the CVars go back now (the next login would anyway).
host:OnLogout(function()
    if not InCombatLockdown() then
        for _, cvar in ipairs(Fishing.CVARS) do restore(cvar) end
    end
end)

-- For the tests.
function Fishing.Listening() return listening end
function Fishing.Owner() return owner end
function Fishing.Bar() return bar end
function Fishing.Clicker() return clicker end
function Fishing.Fishing() return fishing end
function Fishing.Pending() return pending end
function Fishing.Weapons() return weapons end
