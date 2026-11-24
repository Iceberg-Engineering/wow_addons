-- Fettle_Bags: selling junk. At a merchant, "Sell junk" (or the automatic
-- sell, if switched on) sells every grey item that has a price, a few at a
-- time, with C_Container.UseContainerItem: what right-clicking each one
-- would do. Out of combat only; it stops if combat starts or the merchant
-- closes, and then says what it sold and for how much.

local _, ns = ...
local host = ns.host
local L = host.L

local Junk = {}
ns.Junk = Junk

Junk.PER_TICK = 4      -- items sold per step
Junk.TICK = 0.25       -- seconds between steps
Junk.merchantOpen = false

local queue, ticker
local sold, earned = 0, 0

-- Every grey item that sells, as { bag, slot, itemID, value }.
function Junk.List()
    local out = {}
    for _, bag in ipairs((ns.BagIDs())) do
        local n = tonumber(C_Container.GetContainerNumSlots(bag)) or 0
        for slot = 1, n do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            if ns.Item.IsJunk(info) and not ns.plain(info.isLocked) then -- secret-ok: read through ns.plain
                local price = 0
                local link = ns.plain(info.hyperlink)
                if link and C_Item and C_Item.GetItemInfo then
                    price = tonumber(ns.plain((select(11, C_Item.GetItemInfo(link))))) or 0
                end
                local count = tonumber(ns.plain(info.stackCount)) or 1
                out[#out + 1] = { bag = bag, slot = slot, itemID = ns.plain(info.itemID), value = price * count }
            end
        end
    end
    return out
end

function Junk.IsSelling() return ticker ~= nil end

local function finish(why)
    if ticker then ticker:Cancel() end
    ticker, queue = nil, nil
    if sold > 0 then
        if sold == 1 then
            host:Print(L["Sold 1 junk item for %s."]:format(ns.Window.Money(earned)))
        else
            host:Print(L["Sold %d junk items for %s."]:format(sold, ns.Window.Money(earned)))
        end
    end
    if why == "combat" then
        host:Print(L["Stopped selling junk because combat started."])
    elseif why == "closed" then
        host:Print(L["Stopped selling junk because the merchant closed."])
    end
    sold, earned = 0, 0
end

local function step()
    if InCombatLockdown() then return finish("combat") end
    if not Junk.merchantOpen then return finish("closed") end
    for _ = 1, Junk.PER_TICK do
        local item = table.remove(queue, 1)
        if not item then return finish() end
        -- Still the same grey item in that slot?
        local info = C_Container.GetContainerItemInfo(item.bag, item.slot)
        if ns.Item.IsJunk(info) and not ns.plain(info.isLocked) and ns.plain(info.itemID) == item.itemID then
            C_Container.UseContainerItem(item.bag, item.slot)
            sold = sold + 1
            earned = earned + item.value
        end
    end
    if #queue == 0 then finish() end
end

-- Sell the junk. auto: from the automatic sell (says nothing when there is
-- none). Returns true when selling started.
function Junk.Sell(auto)
    if InCombatLockdown() then
        if not auto then host:Print(L["You can't sell junk in combat. Try again when combat ends."]) end
        return false
    end
    if not Junk.merchantOpen then
        if not auto then host:Print(L["Talk to a merchant to sell junk."]) end
        return false
    end
    if ticker then return false end
    queue = Junk.List()
    if #queue == 0 then
        queue = nil
        if not auto then host:Print(L["You have no junk to sell."]) end
        return false
    end
    sold, earned = 0, 0
    ticker = C_Timer.NewTicker(Junk.TICK, step)
    step()
    return true
end

function Junk.OnMerchant(open)
    Junk.merchantOpen = open
    ns.Window.ShowSell(open)
    if open then
        if host:GetDB().autoSellJunk then Junk.Sell(true) end
    elseif ticker then
        finish("closed")
    end
end

function Junk.OnCombat()
    if ticker then finish("combat") end
end
