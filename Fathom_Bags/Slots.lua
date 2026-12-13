-- Fathom_Bags: the bag slot rows, shared by the bag window (Window.lua: your
-- backpack and bags) and the bank window (BankSlots.lua: the bank's bag
-- slots), so the two can't drift apart.
--
-- A row is a plain frame of Fathom's own with one plain button per slot (not
-- the game's bag button, whose fields Fathom may not write): a click or a
-- drop with an item on the cursor puts it there (PutItemInBag,
-- PutItemInBackpack), a click or a drag with none picks the bag up
-- (PickupBagFromSlot); a bank bag slot on WoW Forever does all three with
-- PickupContainerItem on container -2 (bankTab). None of these is protected,
-- so the slots work in combat; only placing the row waits for the end of combat (the window's
-- Layout). A bag's inventory slot, a bank bag's too (on a bag-slot bank,
-- Bank.BagSlotBank), is found with ContainerIDToInventoryID.
--
-- The row's buttons are described by specs, { bag = id, bank = n }: bank is
-- the bank bag slot's number (1 for the first, character tab 2), for a bank
-- bag only.
-- opts, all optional, let the bank window add what it needs without this file
-- knowing about it:
--   events    the events the row listens to while it shows
--   state(b)  called when drawing a button: set b.locked (a slot not bought)
--   enter(b)  the tooltip of a button; return true when it showed one
--   click(b)  the click of a locked button
--   after(row) after every draw
local _, ns = ...
local host = ns.host
local L = host.L
local Kit = host:Kit()

local Slots = {}
ns.Slots = Slots

local api = ns.api -- C_Container first, then the old global (Setup.lua)

local BACKPACK_ICON = "Interface\\Buttons\\Button-Backpack-Up"
Slots.BACKPACK_ICON = BACKPACK_ICON

-- The inventory slot a bag is worn in (nil for the backpack), from
-- ContainerIDToInventoryID alone. bankIndex: set for a bank bag slot, whose
-- slot counts only past the equipment slots (above 19). C_Bank's
-- BankBagTypeAndIDToInvSlot is not used: on WoW Forever it points at another
-- bank bag's slot (69 for bag 7, worn at 65).
function Slots.InvSlot(bag, bankIndex)
    if bag == 0 then return nil end
    local f = api("ContainerIDToInventoryID")
    local id = f and ns.plain(f(bag))
    if type(id) ~= "number" then return nil end
    if bankIndex and id <= 19 then return nil end
    return id
end

local function cursorHasItem()
    local f = api("CursorHasItem")
    return f ~= nil and f() and true or false
end

-- A bank bag slot on WoW Forever is character bank tab n of container
-- Enum.BagIndex.Characterbanktab (-2): slot n = bag - CharacterBankTab_1 + 1
-- (bag 7 is slot 2; slot 1 is the bank itself). There PutItemInBag refuses a
-- swap into an occupied slot (the game drops the dragged bag back into the
-- bags), and the game's own bank window puts on, swaps and picks up with
-- C_Container.PickupContainerItem(-2, n): with an item on the cursor it drops
-- or swaps, without one it picks up. Returns container, n and the pickup
-- function; nil for a slot of the bag window's row, and on a client without
-- the container or the call (those keep PutItemInBag and PickupBagFromSlot).
local function bankTab(self)
    if not self.bank then return nil end
    local f = api("PickupContainerItem")
    local container = ns.EnumValue("BagIndex", "Characterbanktab") or ns.EnumValue("BagIndex", "CharacterBankTab")
    local first = ns.EnumValue("BagIndex", "CharacterBankTab_1")
    if not (f and container and first) then return nil end
    return container, self.bag - first + 1, f
end

-- One put per slot per frame, as a guard against a double event: a drop
-- might reach a button as OnReceiveDrag and as OnClick both, and a second put
-- on a slot that was just swapped would swap the old bag straight back (it
-- didn't cause the failed swap on WoW Forever: that was PutItemInBag itself,
-- see bankTab).
local function putOnce(self)
    local now = type(GetTime) == "function" and GetTime() or nil
    if now and self.putAt == now then return false end
    self.putAt = now
    return true
end

-- Put the item on the cursor into this slot, or pick its bag up.
function Slots.Put(self)
    if self.bag == 0 then
        local put = api("PutItemInBackpack")
        if put and cursorHasItem() and putOnce(self) then put() end
        return
    end
    local container, n, pickupItem = bankTab(self)
    if container then
        -- (the same call drops, swaps or picks up, as the cursor has an item)
        if cursorHasItem() then
            if putOnce(self) then pickupItem(container, n) end
        else
            local now = type(GetTime) == "function" and GetTime() or nil
            if not (now and self.putAt == now) then pickupItem(container, n) end
        end
        return
    end
    local inv = Slots.InvSlot(self.bag, self.bank)
    if not inv then return end
    if cursorHasItem() then
        local put = api("PutItemInBag")
        if put and putOnce(self) then put(inv) end
    else
        local pickup = api("PickupBagFromSlot")
        local now = type(GetTime) == "function" and GetTime() or nil
        if pickup and not (now and self.putAt == now) then pickup(inv) end
    end
end

-- A drag with an item on the cursor does nothing.
function Slots.Pickup(self)
    if self.locked or cursorHasItem() then return end
    local container, n, pickupItem = bankTab(self)
    if container then
        pickupItem(container, n)
        return
    end
    local inv = Slots.InvSlot(self.bag, self.bank)
    local f = api("PickupBagFromSlot")
    if inv and f then f(inv) end
end

-- The icon of the bag worn in inventory slot inv, or nil.
function Slots.WornIcon(inv)
    local tex = api("GetInventoryItemTexture")
    if not (inv and tex) then return nil end
    return ns.plain(tex("player", inv)) or nil
end

function Slots.Leave(self)
    if self and self.row then self.row.hover = nil end
    GameTooltip:Hide()
end

---------------------------------------------------------------------------
-- A row
---------------------------------------------------------------------------

-- Each slot's icon from the bag worn there (dimmed while picked up).
local function draw(row)
    local locked = api("IsInventoryItemLocked")
    for _, b in ipairs(row.buttons) do
        local icon, dim = nil, false
        b.locked = false
        if row.opts.state then row.opts.state(b) end
        if b.locked then
            icon = row.opts.lockedIcon
        elseif b.bag == 0 then
            icon = BACKPACK_ICON
        else
            local inv = Slots.InvSlot(b.bag, b.bank)
            if inv then
                icon = Slots.WornIcon(inv)
                dim = locked and ns.plain(locked(inv)) == true or false
            end
        end
        b.icon:SetTexture(icon)
        b.icon:SetDesaturated(dim)
        b:SetAlpha(b.locked and not b.next and 0.5 or 1)
    end
    if row.opts.after then row.opts.after(row) end
end

local function enter(self)
    local row = self.row
    row.hover = self -- (drawn again by the row's events, so the tooltip follows)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    if row.opts.enter and row.opts.enter(self) then
        GameTooltip:Show()
        return
    end
    local inv = Slots.InvSlot(self.bag, self.bank)
    if self.bag == 0 then
        GameTooltip:SetText(L["Backpack"], 1, 1, 1, 1, true)
    elseif Slots.WornIcon(inv) then
        GameTooltip:SetInventoryItem("player", inv)
    else
        GameTooltip:SetText(L["Empty bag slot. Drop a bag here to put it on."], 1, 1, 1, 1, true)
    end
    GameTooltip:Show()
end

local function click(self)
    if self.locked then
        local f = self.row.opts.click
        if f then f(self) end
        return
    end
    Slots.Put(self)
end

local function receive(self)
    if self.locked then return end
    Slots.Put(self)
end

-- A hidden row under win with a button per spec.
function Slots.NewRow(win, specs, opts)
    local row = { opts = opts or {}, buttons = {} }
    local frame = CreateFrame("Frame", nil, win)
    frame:Hide()
    row.frame = frame
    for _, spec in ipairs(specs) do
        local b = CreateFrame("Button", nil, frame)
        b.bag, b.bank, b.row = spec.bag, spec.bank, row
        Kit.fill(b, "BACKGROUND", Kit.SURFACE2):SetAllPoints()
        Kit.border(b, Kit.CONTROL)
        b.icon = b:CreateTexture(nil, "ARTWORK")
        b.icon:SetPoint("TOPLEFT", 2, -2)
        b.icon:SetPoint("BOTTOMRIGHT", -2, 2)
        b:RegisterForDrag("LeftButton")
        b:SetScript("OnClick", click)
        b:SetScript("OnReceiveDrag", receive)
        b:SetScript("OnDragStart", Slots.Pickup)
        b:SetScript("OnEnter", enter)
        b:SetScript("OnLeave", Slots.Leave)
        row.buttons[#row.buttons + 1] = b
    end
    local events = row.opts.events or { "BAG_CONTAINER_UPDATE", "ITEM_LOCK_CHANGED", "PLAYER_EQUIPMENT_CHANGED" }
    -- A bag put on, taken off or picked up: the icons are drawn again, only
    -- while the row shows.
    frame:SetScript("OnShow", function(self)
        for _, e in ipairs(events) do pcall(self.RegisterEvent, self, e) end
        draw(row)
    end)
    frame:SetScript("OnHide", function(self) self:UnregisterAllEvents() end)
    -- Drawn again, and the tooltip under the pointer follows the change
    -- (gold spent, a slot bought): only while the tooltip is still this
    -- slot's, so a slot the pointer left without a leave doesn't reopen it.
    local function redraw()
        draw(row)
        local h = row.hover
        if h and type(GameTooltip.IsOwned) == "function" and GameTooltip:IsOwned(h) then enter(h) end
    end
    frame:SetScript("OnEvent", redraw)
    row.Draw = redraw
    return row
end

Slots.GAP = 4 -- between the slots (the Purchase line measures with it too)

-- Place the row under y (out of combat, from the window's Layout); returns
-- its height, 0 while not wanted.
function Slots.Place(row, win, y, width, size, wanted)
    if not wanted then
        row.frame:Hide()
        return 0
    end
    local n, gap, pad = #row.buttons, Slots.GAP, 10
    size = math.max(16, math.min(size, math.floor((width - gap * (n - 1)) / math.max(1, n))))
    row.frame:ClearAllPoints()
    row.frame:SetPoint("TOPLEFT", win, "TOPLEFT", pad, -y)
    row.frame:SetSize(width, size)
    for i, b in ipairs(row.buttons) do
        b:ClearAllPoints()
        b:SetSize(size, size)
        b:SetPoint("TOPLEFT", row.frame, "TOPLEFT", (i - 1) * (size + gap), 0)
    end
    row.frame:Show()
    draw(row)
    return size + 6
end

---------------------------------------------------------------------------
-- The icon that shows or hides a row
---------------------------------------------------------------------------

-- A toggle's look: on (the player's choice, so in combat too, while the row
-- waits for combat to end; or the All characters window open) is the icon in
-- colour with an accent border; off is the icon greyed with the control
-- border. Only our own frame's textures; the border's token survives a theme
-- change.
function Slots.Paint(b, on)
    if not b then return end
    b.icon:SetDesaturated(not on)
    if not b.hover then
        Kit.SetBorder(b.edge, on and Kit.ACCENT or Kit.CONTROL)
    end
end

function Slots.ToggleEnter(self)
    self.hover = true
    self.bg:SetColorTexture(Kit.color(Kit.LINE2))
    Kit.SetBorder(self.edge, Kit.ACCENT)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:SetText(self.title(), 1, 1, 1, 1, true)
    GameTooltip:AddLine(self.tip, nil, nil, nil, true)
    GameTooltip:Show()
end

-- (onLeave: what paints the toggles again, the window's own.)
function Slots.ToggleLeave(repaint)
    return function(self)
        self.hover = false
        self.bg:SetColorTexture(Kit.color(Kit.SURFACE2))
        repaint()
        GameTooltip:Hide()
    end
end

-- A square icon in the search row, left of Sort: the same height and top as
-- Sort, so they line up (the window's anchorRows places it). icons: the
-- texture files to try, in order (the first this client has).
function Slots.Toggle(win, icons, title, tip, onClick, onLeave)
    local b = CreateFrame("Button", nil, win)
    local size = Kit.px(24)
    b:SetSize(size, size)
    b.bg = Kit.fill(b, "BACKGROUND", Kit.SURFACE2)
    b.bg:SetAllPoints()
    b.edge = Kit.border(b, Kit.CONTROL)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetPoint("TOPLEFT", 3, -3)
    b.icon:SetPoint("BOTTOMRIGHT", -3, 3)
    for _, file in ipairs(icons) do
        -- (SetTexture says false for a file the client doesn't have.)
        if b.icon:SetTexture(file) ~= false and b.icon:GetTexture() ~= nil then break end
    end
    b.title, b.tip = title, tip
    b:SetScript("OnClick", onClick)
    b:SetScript("OnEnter", Slots.ToggleEnter)
    b:SetScript("OnLeave", onLeave)
    return b
end
