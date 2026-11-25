-- Fathom_Bags: one item slot. Each slot is the game's own container item
-- button (ContainerFrameItemButtonTemplate), the pattern bag addons such as
-- Bagnon use: its parent is a frame per bag with SetID(bag) and the button
-- has SetID(slot), so the game's own click, drag and tooltip code finds the
-- item, and right-click uses it in and out of combat.
--
-- Fathom never writes a field on these buttons or calls the template's
-- methods that store values on them: the game's click code reads the
-- button's fields, and a value written by addon code would make that click
-- count as the addon's, which the game refuses in combat. What Fathom
-- draws on top (count, item level, quality border, junk coin, new-item
-- glow, upgrade arrow) are its own regions, kept in a table of its own (`parts`); the
-- template's own new-item and store glows are hidden (hideGameGlows).
-- Buttons are made out of combat only (Window.Layout). The bank window's
-- slots are the same buttons under a parent per bank bag or bank tab, so
-- right-click moves an item between the bags and the bank (the template
-- does it, not Fathom). The exception is right-click on a bag slot at a
-- banker while the game's bank is hidden: a frame of Fathom's own over the
-- button takes that click and stores the item (Deposit.lua).

local _, ns = ...
local host = ns.host

local Item = {}
ns.Item = Item

local parts = {} -- [button] = { bag, slot, icon, count, level, border = {4}, junk, glow, cooldown, name, upgrade }
Item.parts = parts

local WHITE = "Interface\\Buttons\\WHITE8X8"
local COIN = "Interface\\Buttons\\UI-GroupLoot-Coin-Up"

-- Quality colours where the client has no C_Item.GetItemQualityColor.
local QUALITY = {
    [0] = { 0.62, 0.62, 0.62 }, [1] = { 1, 1, 1 }, [2] = { 0.12, 1, 0 }, [3] = { 0, 0.44, 0.87 },
    [4] = { 0.64, 0.21, 0.93 }, [5] = { 1, 0.5, 0 }, [6] = { 0.9, 0.8, 0.5 }, [7] = { 0, 0.8, 1 },
}
function Item.QualityColor(q)
    if C_Item and C_Item.GetItemQualityColor then
        local r, g, b = C_Item.GetItemQualityColor(q)
        if r then return r, g, b end
    end
    local c = QUALITY[q] or QUALITY[1]
    return c[1], c[2], c[3]
end

-- Weapons and armour (Enum.ItemClass Weapon = 2, Armor = 4) that are worn.
local GEAR = { [2] = true, [4] = true }
local NOT_WORN = { [""] = true, INVTYPE_NON_EQUIP_IGNORE = true, INVTYPE_BAG = true, INVTYPE_QUIVER = true }

local function itemLevel(link)
    if not (C_Item and C_Item.GetItemInfoInstant and C_Item.GetDetailedItemLevelInfo) then return nil end
    local _, _, _, equipLoc, _, classID = C_Item.GetItemInfoInstant(link)
    if not GEAR[ns.plain(classID) or 0] or NOT_WORN[ns.plain(equipLoc) or ""] then return nil end
    local level = ns.plain(C_Item.GetDetailedItemLevelInfo(link))
    if type(level) == "number" and level > 1 then return level end
    return nil
end

-- The item's name, lower case, for search: from its link (always there),
-- or from the item cache.
local function lowerName(link)
    local name = link:match("%[(.-)%]")
    if not name and C_Item and C_Item.GetItemInfo then name = ns.plain((C_Item.GetItemInfo(link))) end
    return type(name) == "string" and name:lower() or nil
end

-- What sells and is grey: quality 0 (Poor) with a sell price.
function Item.IsJunk(info)
    if not info then return false end
    return ns.plain(info.quality) == 0 and ns.plain(info.hasNoValue) == false
end

local function newRegion(b, layer, sub)
    local t = b:CreateTexture(nil, layer, nil, sub)
    t:SetTexture(WHITE)
    return t
end

-- The game drops the "new" mark when the item is pointed at; follow it.
-- (One function for every button.)
local function onLeave(self)
    local q = parts[self]
    if q and q.bag then Item.UpdateNew(self) end
end

-- The template's own new-item and store glows, hidden once when the button
-- is made. In ContainerFrame.xml BattlepayItemTexture (the store's blue
-- item highlight) is shown by default; only the game's UpdateNewItem
-- (called by its own bag windows' UpdateItems) or pointing at the slot
-- (OnEnter -> OnUpdate) hides it. NewItemTexture is shown at alpha 0, and
-- UpdateNewItem and OnUpdate hide or show it. The game never hides
-- `flash`: it stays shown at alpha 0, and only flashAnim (played by
-- UpdateNewItem) changes its alpha. Fathom doesn't call UpdateNewItem (it
-- shows its own glow, p.glow). The glow players saw on every slot was
-- BattlepayItemTexture (gone once pointed at, as OnUpdate hides it). All
-- three stay hidden: a hidden texture draws at no alpha and under any
-- animation, and, as a guard only (no game code shows them on Fathom's
-- buttons), a secure hook on each texture's Show and SetShown hides it
-- again. Hiding a texture writes no field on the button
-- and calls nothing of the template's; the hooks are on the textures, and
-- hiding a texture is allowed in combat.
local GAME_GLOWS = { "BattlepayItemTexture", "NewItemTexture", "flash" }
local function keepHidden(t)
    if t:IsShown() then t:Hide() end
end
local function hideGameGlows(b)
    for _, key in ipairs(GAME_GLOWS) do
        local t = b[key]
        if type(t) == "table" and t.Hide then
            t:Hide()
            hooksecurefunc(t, "Show", keepHidden)
            hooksecurefunc(t, "SetShown", keepHidden)
        end
    end
end

-- A new slot button under a bag's parent frame. Its global name carries a
-- running number shared by the bag and bank windows (the template's
-- children are named after it).
local made = 0
function Item.Count() return made end
-- deposit: a bag slot (not a bank slot), which gets a catcher for
-- right-click at a banker while the game's bank is hidden (Deposit.lua).
function Item.New(parent, deposit)
    made = made + 1
    local name = "FathomBagsItem" .. made
    local b = CreateFrame("ItemButton", name, parent, "ContainerFrameItemButtonTemplate")
    local p = {}
    parts[b] = p
    hideGameGlows(b)
    -- The template's own icon and cooldown, read (never written).
    local function region(v) return type(v) == "table" and v or nil end
    p.icon = region(b.icon) or region(_G[name .. "IconTexture"])
    if not p.icon then
        p.icon = b:CreateTexture(nil, "ARTWORK")
        p.icon:SetAllPoints()
    end
    p.cooldown = region(b.Cooldown) or region(_G[name .. "Cooldown"])
    if not p.cooldown then
        p.cooldown = CreateFrame("Cooldown", nil, b, "CooldownFrameTemplate")
        p.cooldown:SetAllPoints()
    end
    local over = CreateFrame("Frame", nil, b)
    over:SetAllPoints()
    over:SetFrameLevel((b:GetFrameLevel() or 1) + 3)
    p.over = over
    p.glow = newRegion(over, "OVERLAY", 1)
    p.glow:SetAllPoints()
    p.glow:SetBlendMode("ADD")
    p.glow:Hide()
    p.border = {}
    for i = 1, 4 do p.border[i] = newRegion(over, "OVERLAY", 2) end
    p.border[1]:SetPoint("TOPLEFT"); p.border[1]:SetPoint("TOPRIGHT"); p.border[1]:SetHeight(2)
    p.border[2]:SetPoint("BOTTOMLEFT"); p.border[2]:SetPoint("BOTTOMRIGHT"); p.border[2]:SetHeight(2)
    p.border[3]:SetPoint("TOPLEFT"); p.border[3]:SetPoint("BOTTOMLEFT"); p.border[3]:SetWidth(2)
    p.border[4]:SetPoint("TOPRIGHT"); p.border[4]:SetPoint("BOTTOMRIGHT"); p.border[4]:SetWidth(2)
    p.junk = over:CreateTexture(nil, "OVERLAY", nil, 3)
    p.junk:SetTexture(COIN)
    p.junk:SetSize(13, 13)
    p.junk:SetPoint("TOPLEFT", 2, -2)
    p.junk:Hide()
    p.count = over:CreateFontString(nil, "OVERLAY")
    p.count:SetPoint("BOTTOMRIGHT", -2, 2)
    p.count:SetJustifyH("RIGHT")
    p.level = over:CreateFontString(nil, "OVERLAY")
    p.level:SetPoint("TOPRIGHT", -2, -2)
    p.level:SetJustifyH("RIGHT")
    -- A bag slot gets its catcher only once catchers are in use (the
    -- game's bank hidden at a banker; Deposit.lua makes them then).
    p.deposit = deposit and true or nil
    if deposit then ns.Deposit.Attach(b) end
    Item.Style(b)
    b:HookScript("OnLeave", onLeave)
    return b
end

-- Fonts from the theme (count and item level in the number font). Window
-- text: it grows with the window size, like the rest of the kit window.
function Item.Style(b)
    local p = parts[b]
    local Kit = host:Kit()
    Kit.setFont(p.count, "mono", 11, "OUTLINE")
    Kit.setFont(p.level, "mono", 10, "OUTLINE")
    p.count:SetTextColor(1, 1, 1, 1)
    local r, g, bl = host:Color("accent")
    p.glow:SetVertexColor(r, g, bl, 0.35)
end

-- Which slot the button stands for (set by the layout). The game reads
-- the same through the parent's and the button's IDs.
function Item.Place(b, bag, slot)
    local p = parts[b]
    p.bag, p.slot = bag, slot
    b:SetID(slot)
end

local function showBorder(p, on, r, g, b)
    for i = 1, 4 do
        if on then p.border[i]:SetVertexColor(r, g, b, 1) end
        p.border[i]:SetShown(on)
    end
end

-- Is the item in the slot new now (the game's flag, read through
-- ns.plain)?
local function isNew(p)
    if not (C_NewItems and C_NewItems.IsNewItem) then return false end
    return ns.plain(C_NewItems.IsNewItem(p.bag, p.slot)) == true
end

local function showNew(p, new)
    p.glow:SetShown(new and p.hasItem and host:GetDB().showNew and true or false)
end

-- The new-item glow, read again (pointing at the item clears the flag).
-- p.new keeps what the last draw read, for the group: a new item pointed
-- at stays under New until the next new-items check (Item.NewChanged
-- finds the flag changed) or its bag's next redraw places it again.
function Item.UpdateNew(b)
    local p = parts[b]
    showNew(p, p.hasItem and isNew(p))
end

-- Has the slot's new-item flag changed since it was last drawn? One read
-- of a flag per slot (BAG_NEW_ITEMS_UPDATED names no bag).
function Item.NewChanged(b)
    local p = parts[b]
    if not p.hasItem then return p.new == true end
    return isNew(p) ~= (p.new == true)
end

function Item.UpdateCooldown(b)
    local p = parts[b]
    local cd = p.cooldown
    if not p.hasItem or not C_Container.GetContainerItemCooldown then
        if cd.Clear then cd:Clear() end
        return
    end
    local start, duration, enable = C_Container.GetContainerItemCooldown(p.bag, p.slot)
    -- A secret cooldown can't be checked here: hand it to the cooldown as it
    -- is. Clients that refuse secret times there raise an error, caught, and
    -- the swipe is cleared rather than left from an earlier item.
    if not Fathom.Secret.NoneSecret(start, duration, enable) then
        if not pcall(cd.SetCooldown, cd, start, duration) and cd.Clear then cd:Clear() end
        return
    end
    if start and duration and duration > 0 and enable ~= 0 and enable ~= false then -- secret-ok: checked above
        cd:SetCooldown(start, duration)
    elseif cd.Clear then
        cd:Clear()
    end
end

-- Dim the slot when a search is on and the item doesn't match.
function Item.UpdateSearch(b, query)
    local p = parts[b]
    local match = true
    if query and query ~= "" then
        match = p.name ~= nil and p.name:find(query, 1, true) ~= nil
    end
    b:SetAlpha(match and 1 or 0.25)
    return match
end

-- Draw the button from the game's item data.
function Item.Update(b, query)
    local p = parts[b]
    local s = host:GetDB()
    local info = C_Container.GetContainerItemInfo(p.bag, p.slot)
    p.info = info
    p.hasItem = info ~= nil
    p.new = info ~= nil and isNew(p) or false
    if not info then
        p.icon:SetTexture(nil)
        p.count:SetText("")
        p.level:SetText("")
        if p.upgrade then p.upgrade:Hide() end
        p.junk:Hide()
        p.glow:Hide()
        showBorder(p, false)
        p.name = nil
        Item.UpdateCooldown(b)
        Item.UpdateSearch(b, query)
        return
    end
    p.icon:SetTexture(info.iconFileID)
    p.icon:SetDesaturated(ns.plain(info.isLocked) and true or false)
    local count = ns.plain(info.stackCount)
    p.count:SetText((type(count) == "number" and count > 1) and tostring(count) or "")
    local link = ns.plain(info.hyperlink)
    local quality = ns.plain(info.quality)
    p.name = type(link) == "string" and lowerName(link) or nil
    local level = s.showItemLevel and type(link) == "string" and itemLevel(link) or nil
    if level then
        p.level:SetText(tostring(level))
        p.level:SetTextColor(Item.QualityColor(quality or 1))
    else
        p.level:SetText("")
    end
    local border = s.showQuality and type(quality) == "number" and quality >= 2
    if border then showBorder(p, true, Item.QualityColor(quality)) else showBorder(p, false) end
    p.junk:SetShown(s.showJunk and Item.IsJunk(info) or false)
    ns.Upgrade.Draw(p, type(link) == "string" and link or nil, s.showUpgrades)
    showNew(p, p.new)
    Item.UpdateCooldown(b)
    Item.UpdateSearch(b, query)
end
