-- Fathom_QoL: "Mark the reward that sells for the most" (roadmap 5.11).
-- On the quest turn-in page (QUEST_COMPLETE) with two or more rewards to
-- choose from, a small gold coin marks the choice (or the choices, on a
-- tie) worth the most at a vendor: its sell price times how many the
-- quest gives. A second switch says it once in chat, for quest windows
-- this helper doesn't mark.
--
-- Where the coin goes:
--   - the game's quest frame: its reward buttons are
--     QuestInfoFrame.rewardsFrame.RewardButtons (QuestInfo_GetRewardButton,
--     Blizzard_UIPanels_Game/Mainline/QuestInfo.lua:446). On the turn-in
--     page (not the quest log) choice i is the button with type "choice"
--     and ID i (QuestInfo_ShowRewards, QuestInfo.lua:770-790, and
--     QuestInfo_ShowRewardAsItemCommon's SetID(index), :530).
--   - DialogueUI's window (DUIQuestFrame), when that addon runs: its
--     active buttons from itemButtonPool, with type "choice",
--     objectType "item" and index = the choice index.
--
-- Taint (docs/fathom/DESIGN.md, "QoL"): the game's buttons and frames are
-- only read (fields .type, .Icon, RewardButtons; GetID, IsShown). The coin
-- is a frame of Fathom's, a child of the button, kept in a weak table keyed
-- by the button; nothing is written on the game's frames and no script is
-- set on them. QuestInfo_GetRewardButton is not called: it resets the
-- button it returns (ResetRewardButton), a write from addon code. Two
-- secure post-hooks redraw after the game lays its buttons out:
-- QuestInfo_Display (the turn-in page runs QuestInfo_ShowRewards through
-- the template's own reference, QuestInfo.lua:1180-1185, which a hook on
-- the global can't see) and QuestInfo_ShowRewards (QUEST_ITEM_UPDATE calls
-- it by name, QuestFrame.lua:83).
--
-- Events (only while a switch is on): QUEST_COMPLETE opens the page;
-- QUEST_FINISHED, or another dialogue page (QUEST_DETAIL, QUEST_PROGRESS,
-- QUEST_GREETING, GOSSIP_SHOW: a chained quest may skip QUEST_FINISHED),
-- closes it; QUEST_ITEM_UPDATE redraws. GET_ITEM_INFO_RECEIVED only while
-- the page is open and a price is still unknown. While unsure, every item
-- event and re-layout works it out again, at most MAX_TRIES times per
-- page. Nothing is marked while any choice's price or count is unknown.

local _, ns = ...
local host = ns.host
local L = ns.L
local plain, number = Fathom.Secret.Plain, Fathom.Secret.Number

local Coin = {}
ns.Coin = Coin

-- The game's gold coin (Blizzard_MoneyFrame/Shared/MoneyFrame.lua:350,
-- Blizzard_MailFrame/MailFrame.xml:476).
Coin.ATLAS = "coin-gold"
Coin.SIZE = 14
-- Item data events (and re-layouts) waited for on one page before giving up.
Coin.MAX_TRIES = 20
-- Registered while either switch is on.
Coin.EVENTS = { "QUEST_COMPLETE", "QUEST_FINISHED", "QUEST_DETAIL", "QUEST_PROGRESS", "QUEST_GREETING",
    "GOSSIP_SHOW", "QUEST_ITEM_UPDATE" }

-- [button] = Fathom's coin frame. One table per window, since DialogueUI's
-- pool reuses its buttons.
local gameCoins = setmetatable({}, { __mode = "k" })
local duiCoins = setmetatable({}, { __mode = "k" })

-- The reward page: open between QUEST_COMPLETE and QUEST_FINISHED; best
-- is { [choice index] = link } once known (nil: nothing to mark).
local page = { open = false, best = nil, value = 0, tries = 0, printed = false }
Coin.page = page

local events -- our event frame
local hooked = { game = false, dui = false }
local relayout -- (below)

local function db() return host:GetDB() end
local function markOn() return db().sellCoin and true or false end
local function chatOn() return db().sellChat and true or false end

---------------------------------------------------------------------------
-- Which choice sells for the most
---------------------------------------------------------------------------

-- Returns best, value, order, counts: best = { [i] = link } for the
-- choices worth the most (more than 0), value their worth in copper, order
-- their indices in order, counts[i] how many choice i gives. nil when there is nothing to mark; false while unsure (an item
-- not in the cache yet, or an answer that isn't readable).
function Coin.Best()
    local n = number(GetNumQuestChoices())
    if not n or n < 2 then return nil end
    local itemInfo = (C_Item and C_Item.GetItemInfo) or _G.GetItemInfo
    if type(itemInfo) ~= "function" then return false end
    local best, top, counts = {}, 0, {}
    for i = 1, n do
        local value = 0
        local loot = 0
        if type(GetQuestItemInfoLootType) == "function" then
            loot = number(GetQuestItemInfoLootType("choice", i)) or 0
        end
        local link
        if loot == 0 then -- an item (1 is a currency, which sells for nothing)
            link = plain(GetQuestItemLink("choice", i))
            if type(link) ~= "string" then return false end
            local price = number((select(11, itemInfo(link))))
            local count = number((select(3, GetQuestItemInfo("choice", i))))
            if not price or not count or count < 1 then return false end
            value = price * count
            counts[i] = count
        end
        if value > top then
            best, top = { [i] = link }, value
        elseif value == top and value > 0 then
            best[i] = link
        end
    end
    if top <= 0 then return nil end
    local order = {}
    for i = 1, n do if best[i] then order[#order + 1] = i end end
    return best, top, order, counts
end

-- Copper as the game writes money (with its coin icons), else "1g 20s".
function Coin.Money(copper)
    if type(GetMoneyString) == "function" then return GetMoneyString(copper) end
    if C_CurrencyInfo and type(C_CurrencyInfo.GetCoinTextureString) == "function" then
        return C_CurrencyInfo.GetCoinTextureString(copper)
    end
    local g, s, c = math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100
    local parts = {}
    if g > 0 then parts[#parts + 1] = g .. "g" end
    if s > 0 then parts[#parts + 1] = s .. "s" end
    if c > 0 or #parts == 0 then parts[#parts + 1] = c .. "c" end
    return table.concat(parts, " ")
end

---------------------------------------------------------------------------
-- The coins
---------------------------------------------------------------------------

-- Fathom's coin for a button, made the first time. corner: where on the
-- button's icon it sits.
local function coinFor(store, button, corner, x, y)
    local f = store[button]
    if f then return f end
    f = CreateFrame("Frame", nil, button)
    f:SetSize(Coin.SIZE, Coin.SIZE)
    local icon = button.Icon -- read only
    if type(icon) ~= "table" then icon = button end
    f:SetPoint("CENTER", icon, corner, x, y)
    f:SetFrameLevel(button:GetFrameLevel() + 3)
    local tex = f:CreateTexture(nil, "OVERLAY")
    tex:SetAllPoints(f)
    tex:SetAtlas(Coin.ATLAS)
    f.tex = tex
    f:Hide()
    store[button] = f
    return f
end

local function hideAll(store)
    for _, f in pairs(store) do f:Hide() end
end

-- The game's quest frame: the buttons laid out for the turn-in page.
local function markGame(best)
    local qi = _G.QuestInfoFrame
    if type(qi) == "table" and (qi.questLog or not qi.chooseItems) then return end
    local rewards = (type(qi) == "table" and qi.rewardsFrame) or _G.QuestInfoRewardsFrame
    local buttons = type(rewards) == "table" and rewards.RewardButtons
    if type(buttons) ~= "table" then return end
    for _, b in ipairs(buttons) do
        if b.type == "choice" and b:IsShown() and best[b:GetID()] then
            coinFor(gameCoins, b, "TOPLEFT", 2, -2):Show()
        end
    end
end

-- DialogueUI's window. Its upgrade arrow sits at the icon's bottom left and
-- a "!" may cover the icon, so the coin goes at the top right.
local function markDUI(best)
    local frame = _G.DUIQuestFrame
    local pool = type(frame) == "table" and frame.itemButtonPool
    if type(pool) ~= "table" or type(pool.ProcessActiveObjects) ~= "function" then return end
    if not frame:IsShown() then return end
    pool:ProcessActiveObjects(function(b)
        if type(b) == "table" and b.type == "choice" and b.objectType == "item" and type(b.index) == "number"
            and b:IsShown() and best[b.index] then
            coinFor(duiCoins, b, "TOPRIGHT", -2, -2):Show()
        end
    end)
end

-- Hide every coin, then mark the best choices on whatever window shows.
function Coin.Mark()
    hideAll(gameCoins)
    hideAll(duiCoins)
    local best = page.open and markOn() and page.best
    if not best then return end
    ns.safe(markGame, best)
    ns.safe(markDUI, best)
end

function Coin.Clear()
    hideAll(gameCoins)
    hideAll(duiCoins)
end

---------------------------------------------------------------------------
-- The page
---------------------------------------------------------------------------

local function waitForData(on)
    if not events or on == (events.waiting or false) then return end
    events.waiting = on
    if on then events:RegisterEvent("GET_ITEM_INFO_RECEIVED") else events:UnregisterEvent("GET_ITEM_INFO_RECEIVED") end
end

-- A choice as said in chat: its link, and " x3" for a stack.
local function named(link, count)
    if count and count > 1 then return L["%s x%d"]:format(link, count) end
    return link
end

local function say(best, value, order, counts)
    local links = {}
    for _, i in ipairs(order) do links[#links + 1] = named(best[i], counts[i]) end
    local money = Coin.Money(value)
    if #links == 1 then
        host:Print(L["%s sells for the most (%s)."]:format(links[1], money))
    else
        host:Print(L["%s tie for the most (%s for each choice)."]:format(table.concat(links, ", "), money))
    end
end

-- Work out the best choice for the open page, mark it and say it once.
function Coin.Update()
    if not page.open or not (markOn() or chatOn()) then
        page.best = nil
        waitForData(false)
        Coin.Clear()
        return
    end
    local best, value, order, counts = Coin.Best()
    page.unsure = best == false
    if best == false then
        page.best = nil
        Coin.Clear()
        waitForData(page.tries < Coin.MAX_TRIES)
        return
    end
    waitForData(false)
    page.best, page.value = best, value or 0
    Coin.Mark()
    if best and chatOn() and not page.printed then
        page.printed = true
        say(best, value, order, counts)
    end
end

local function closed()
    page.open, page.best, page.value, page.unsure = false, nil, 0, false
    waitForData(false)
    Coin.Clear()
end

-- The page laid out again (the game's hooks, DialogueUI's, QUEST_ITEM_UPDATE):
-- mark it again, or, while still unsure, work it out again (counted with
-- the item events, so it stays bounded).
function relayout()
    if not page.open then return end
    if page.unsure and page.tries < Coin.MAX_TRIES then
        page.tries = page.tries + 1
        ns.safe(Coin.Update)
    else
        ns.safe(Coin.Mark)
    end
end

local HANDLERS = {
    QUEST_COMPLETE = function()
        page.open, page.best, page.tries, page.printed, page.unsure = true, nil, 0, false, false
        -- DialogueUI loads before this module, so its ADDON_LOADED may be
        -- long gone: look for its window here too.
        if markOn() then Coin.HookDUI() end
        Coin.Clear()
        Coin.Update()
    end,
    QUEST_FINISHED = closed,
    -- Another page of the quest dialogue (a chained quest's details, its
    -- progress, the NPC's greeting or gossip) replaces the reward page,
    -- sometimes with no QUEST_FINISHED in between.
    QUEST_DETAIL = closed,
    QUEST_PROGRESS = closed,
    QUEST_GREETING = closed,
    GOSSIP_SHOW = closed,
    QUEST_ITEM_UPDATE = function() relayout() end,
    GET_ITEM_INFO_RECEIVED = function()
        if not page.open then return waitForData(false) end
        page.tries = page.tries + 1
        Coin.Update()
    end,
    ADDON_LOADED = function(name)
        if name == "DialogueUI" then Coin.HookDUI() end
    end,
}

---------------------------------------------------------------------------
-- Hooks and events
---------------------------------------------------------------------------

local function hookGame()
    if hooked.game then return end
    if type(_G.QuestInfo_Display) ~= "function" then return end
    hooked.game = true
    hooksecurefunc("QuestInfo_Display", relayout)
    if type(_G.QuestInfo_ShowRewards) == "function" then hooksecurefunc("QuestInfo_ShowRewards", relayout) end
end

-- DialogueUI's window, once it exists. Returns true when hooked.
function Coin.HookDUI()
    if hooked.dui then return true end
    local frame = _G.DUIQuestFrame
    if type(frame) ~= "table" or type(frame.FormatRewards) ~= "function" or type(frame.HookScript) ~= "function" then
        return false
    end
    hooked.dui = true
    hooksecurefunc(frame, "FormatRewards", relayout)
    frame:HookScript("OnHide", function() ns.safe(hideAll, duiCoins) end)
    frame:HookScript("OnShow", relayout)
    if events then
        events.addonWait = false
        events:UnregisterEvent("ADDON_LOADED")
    end
    return true
end

-- Register what the switches need now. Called at load and when a switch
-- changes on the settings page.
function Coin.Listen()
    local on = markOn() or chatOn()
    if on and not events then
        events = CreateFrame("Frame")
        events:SetScript("OnEvent", function(_, event, ...)
            local fn = HANDLERS[event]
            if fn then ns.safe(fn, ...) end
        end)
    end
    if not events then return end
    if on ~= (events.on or false) then
        events.on = on
        for _, e in ipairs(Coin.EVENTS) do
            if on then events:RegisterEvent(e) else events:UnregisterEvent(e) end
        end
        if not on then closed() end
    end
    -- ADDON_LOADED only while DialogueUI may still load: once it has
    -- loaded, QUEST_COMPLETE looks for its window instead.
    local duiLoaded = C_AddOns and C_AddOns.IsAddOnLoaded and C_AddOns.IsAddOnLoaded("DialogueUI")
    if on and markOn() then
        hookGame()
        events.addonWait = not (Coin.HookDUI() or duiLoaded)
    else
        events.addonWait = false
    end
    if events.addonWait then events:RegisterEvent("ADDON_LOADED") else events:UnregisterEvent("ADDON_LOADED") end
    if page.open then Coin.Mark() end
end

-- For the tests: what is registered now (the quest events, the item
-- data event, ADDON_LOADED for DialogueUI), and a button's coin.
function Coin.Listening()
    if not events then return false, false, false end
    return events.on or false, events.waiting or false, events.addonWait or false
end

function Coin.CoinOf(button)
    return gameCoins[button] or duiCoins[button]
end
