-- A mock of the game's quest turn-in page (QuestFrame and QuestInfo) and of
-- DialogueUI's quest window, for Fathom_QoL's reward coin (roadmap 5.11).
-- Load it after tests/lib/wow.lua:
--
--   local T = dofile("tests/lib/wow.lua")
--   dofile("tests/lib/questinfo.lua")(T)
--   local Q = T.installQuestInfo()
--
-- Built from the forever UI source (Blizzard_UIPanels_Game/Mainline/
-- QuestInfo.lua and QuestFrame.lua):
-- QuestInfoFrame { questLog, chooseItems, rewardsFrame }; QuestInfoRewardsFrame
--   with RewardButtons (QuestInfo_GetRewardButton makes more on demand and
--   resets the one it returns). QuestInfo_ShowRewards lays out the choices
--   first (type "choice", ID = the choice index), then the fixed rewards
--   (type "reward"), and hides the unused buttons. QuestInfo_Display
--   (template) sets questLog and chooseItems from the template and runs the
--   template's elements through its own reference to QuestInfo_ShowRewards
--   (so a hook on the global misses it, as in the game).
-- Quest data: Q.choices = { { id=, name=, count=, currency=, noLink= } }
--   (noLink: GetQuestItemLink has no link for it yet), Q.rewards
--   (how many fixed rewards). Prices are T.world.prices[id]; an item in
--   T.world.uncached has no GetItemInfo yet.
-- Q.complete(choices, opts): QUEST_COMPLETE. The game's QuestFrame shows
--   the reward panel (QuestInfo_Display, securely) and then addons get the
--   event; opts.eventFirst: the other way round. opts.rewards: fixed
--   rewards. With Q.dui installed, DialogueUI shows and formats its
--   buttons too.
-- Q.nextPage(event, choices): a chained quest's next page with no
--   QUEST_FINISHED first (QUEST_DETAIL and the like).
-- Q.secret.num, .link, .count: GetNumQuestChoices, GetQuestItemLink or
--   GetQuestItemInfo's count come back secret.
-- Q.itemUpdate(): QUEST_ITEM_UPDATE (the game calls QuestInfo_ShowRewards).
-- Q.received(id): the item's data arrives (GET_ITEM_INFO_RECEIVED).
-- Q.finish(): QUEST_FINISHED (the frames hide).
-- Q.questLog(choices): the quest log shows a quest's details in the same
--   reward buttons.
-- Q.choiceButtons(): the shown game buttons of type "choice", by ID.
-- Q.installDUI(): DUIQuestFrame with itemButtonPool (Acquire, ReleaseAll,
--   ProcessActiveObjects) and FormatRewards, which reuses its buttons:
--   type, index, objectType, Icon. Q.duiChoices(): its active choice
--   buttons by index.
-- Q.frames, Q.keys: the game's frames and their fields (T.fieldsWritten).
return function(T)
    function T.installQuestInfo()
        local W = T.world
        local Q = { choices = {}, logChoices = {}, rewards = 0, frames = {}, secret = {} }
        T.questInfo = Q

        local function choice(kind, i)
            if kind == "choice" then return Q.choices[i] end
        end
        -- Q.secret.num, .link, .count: those answers come back secret.
        local maybe = T.Secret.maybe
        _G.GetNumQuestChoices = function() return maybe(Q.secret.num, #Q.choices) end
        _G.GetQuestItemLink = function(kind, i)
            local c = choice(kind, i)
            if not c or c.currency or c.noLink then return nil end
            return maybe(Q.secret.link, ("|cff1eff00|Hitem:%d::::::::60:::::|h[%s]|h|r"):format(c.id, c.name))
        end
        -- name, texture, count, quality, isUsable, itemID
        _G.GetQuestItemInfo = function(kind, i)
            local c = choice(kind, i)
            if not c then return nil end
            return c.name, 1000000 + c.id, maybe(Q.secret.count, c.count or 1), 2, true, c.id
        end
        _G.GetQuestItemInfoLootType = function(kind, i)
            local c = choice(kind, i)
            return (c and c.currency) and 1 or 0
        end

        local questFrame = _G.CreateFrame("Frame", "QuestFrame", _G.UIParent)
        questFrame:Hide()
        local info = _G.CreateFrame("Frame", "QuestInfoFrame", questFrame)
        local rewards = _G.CreateFrame("Frame", "QuestInfoRewardsFrame", info)
        rewards.RewardButtons = {}
        rewards.buttonTemplate = "LargeQuestRewardItemButtonTemplate"
        info.rewardsFrame = rewards
        Q.questFrame, Q.info, Q.rewardsFrame = questFrame, info, rewards

        local function newButton(i)
            local b = _G.CreateFrame("Button", "QuestInfoRewardsFrameQuestInfoItem" .. i, rewards,
                rewards.buttonTemplate)
            b.Icon = b:CreateTexture(nil, "BACKGROUND")
            b:Hide()
            rewards.RewardButtons[i] = b
            Q.frames[#Q.frames + 1] = b
            return b
        end
        function _G.QuestInfo_GetRewardButton(rf, index)
            local b = rf.RewardButtons[index] or newButton(index)
            b.currencyInfo = nil -- ResetRewardButton
            return b
        end
        for i = 1, 6 do newButton(i) end

        local function showRewards()
            local rf = info.rewardsFrame
            local list = info.questLog and Q.logChoices or Q.choices
            local total = #list + Q.rewards
            for i = total + 1, #rf.RewardButtons do rf.RewardButtons[i]:Hide() end
            for i = 1, #list do
                local b = _G.QuestInfo_GetRewardButton(rf, i)
                b.type = "choice"
                b.objectType = list[i].currency and "currency" or "item"
                b:SetID(i)
                b:Show()
            end
            for j = 1, Q.rewards do
                local b = _G.QuestInfo_GetRewardButton(rf, #list + j)
                b.type = "reward"
                b.objectType = "item"
                b:SetID(j)
                b:Show()
            end
        end
        _G.QuestInfo_ShowRewards = showRewards
        _G.QUEST_TEMPLATE_REWARD = { chooseItems = true, elements = { showRewards } }
        _G.QUEST_TEMPLATE_LOG = { questLog = true, elements = { showRewards } }
        _G.QUEST_TEMPLATE_DETAIL = { elements = { showRewards } }
        function _G.QuestInfo_Display(template)
            info.questLog = template.questLog
            info.chooseItems = template.chooseItems
            for _, fn in ipairs(template.elements) do fn() end
        end
        for _, f in ipairs({ questFrame, info, rewards }) do Q.frames[#Q.frames + 1] = f end
        Q.keys = T.rememberFields(Q.frames)

        local function gamePage()
            T.secure(function()
                questFrame:Show()
                _G.QuestInfo_Display(_G.QUEST_TEMPLATE_REWARD)
            end)
            if Q.dui then
                Q.dui:Show()
                Q.dui:FormatRewards()
            end
        end
        function Q.complete(choices, opts)
            opts = opts or {}
            Q.choices = choices
            Q.rewards = opts.rewards or 0
            if opts.eventFirst then
                T.fire("QUEST_COMPLETE")
                gamePage()
            else
                gamePage()
                T.fire("QUEST_COMPLETE")
            end
        end
        -- Another page of the dialogue straight after (a chained quest):
        -- event is QUEST_DETAIL, QUEST_PROGRESS, QUEST_GREETING or
        -- GOSSIP_SHOW; no QUEST_FINISHED. The game shows the detail
        -- template; DialogueUI formats the new page's rewards (choices).
        function Q.nextPage(event, choices)
            Q.choices = choices or {}
            Q.rewards = 0
            T.secure(function() _G.QuestInfo_Display(_G.QUEST_TEMPLATE_DETAIL) end)
            if Q.dui then Q.dui:FormatRewards() end
            T.fire(event)
        end
        function Q.itemUpdate()
            T.secure(function() _G.QuestInfo_ShowRewards() end)
            T.fire("QUEST_ITEM_UPDATE")
        end
        function Q.received(id)
            W.uncached[id] = nil
            T.fire("GET_ITEM_INFO_RECEIVED", id, true)
        end
        function Q.finish()
            T.secure(function() questFrame:Hide() end)
            if Q.dui then Q.dui:Hide() end
            T.fire("QUEST_FINISHED")
        end
        function Q.questLog(choices)
            Q.logChoices = choices
            T.secure(function() _G.QuestInfo_Display(_G.QUEST_TEMPLATE_LOG) end)
        end
        function Q.choiceButtons()
            local out = {}
            for _, b in ipairs(rewards.RewardButtons) do
                if b.type == "choice" and b:IsShown() then out[b:GetID()] = b end
            end
            return out
        end

        -- DialogueUI (an addon, not the game): its quest window and pool.
        function Q.installDUI()
            local frame = _G.CreateFrame("Frame", "DUIQuestFrame", _G.UIParent)
            frame:Hide()
            frame.ContentFrame = _G.CreateFrame("Frame", nil, frame)
            local pool = { active = {}, free = {}, made = 0 }
            function pool:Acquire()
                local b = table.remove(self.free)
                if not b then
                    b = _G.CreateFrame("Button", nil, frame.ContentFrame)
                    b.Icon = b:CreateTexture(nil, "ARTWORK")
                    self.made = self.made + 1
                end
                self.active[#self.active + 1] = b
                b:Show()
                return b
            end
            function pool:ReleaseAll()
                for _, b in ipairs(self.active) do
                    b:Hide()
                    b.type, b.index, b.objectType = nil, nil, nil
                    self.free[#self.free + 1] = b
                end
                self.active = {}
            end
            function pool:ProcessActiveObjects(fn)
                for _, b in ipairs(self.active) do fn(b) end
            end
            frame.itemButtonPool = pool
            -- The fixed rewards first, then the choices, so a reused
            -- button changes role between pages.
            function frame:FormatRewards()
                pool:ReleaseAll()
                for j = 1, Q.rewards do
                    local b = pool:Acquire()
                    b.type, b.index, b.objectType = "reward", j, "item"
                end
                for i, c in ipairs(Q.choices) do
                    local b = pool:Acquire()
                    b.type, b.index, b.objectType = "choice", i, c.currency and "currency" or "item"
                    b.itemID = c.id
                end
            end
            Q.dui = frame
            return frame
        end
        function Q.duiChoices()
            local out = {}
            if not Q.dui then return out end
            for _, b in ipairs(Q.dui.itemButtonPool.active) do
                if b.type == "choice" then out[b.index] = b end
            end
            return out
        end
        return Q
    end
end
