-- A mock of the dialogue windows the dialogue key presses (Fathom_QoL,
-- roadmap 5.12), and of a key press going through the client. Load it
-- after tests/lib/wow.lua, tests/lib/staticpopup.lua and
-- tests/lib/questinfo.lua, and install it after both of those:
--
--   local D = T.installDialogs(Q)   -- Q from T.installQuestInfo()
--
-- Built from the forever UI source (2026-11-28):
-- Blizzard_FrameXML/SecureTemplates.xml and .lua: InsecureActionButtonTemplate's
--   OnClick is "if not InCombatLockdown() then SecureActionButton_OnClick
--   (self, button, down) end"; SecureActionButton_OnClick acts on the
--   press when SecureActionButton_ShouldUseOnKeyDown (the useOnKeyDown
--   attribute, else the ActionButtonUseKeyDown CVar) and on the release
--   otherwise; its "click" type clicks the clickbutton attribute.
-- Blizzard_UIPanels_Game/Mainline/QuestFrame.xml and .lua: QuestFrame's
--   panels QuestFrameRewardPanel (QuestFrameCompleteQuestButton:
--   QuestRewardCompleteButton_OnClick, which takes choice 1 when there is
--   one, says QuestChooseRewardError with a choice to make and none
--   picked, else GetQuestReward(QuestInfoFrame.itemChoice)),
--   QuestFrameProgressPanel (QuestFrameCompleteButton: CompleteQuest,
--   greyed when the quest can't be handed in), QuestFrameDetailPanel
--   (QuestFrameAcceptButton: AcceptQuest, greyed while the text fades in)
--   and QuestFrameGreetingPanel (titleButtonPool of QuestTitleButtonTemplate:
--   isActive 1 with ID i for GetActiveTitle(i), else 0 with the offered
--   quest's index; QuestTitleButton_OnClick selects it).
-- Blizzard_UIPanels_Game/Mainline/QuestInfo.lua: a reward button's click
--   (QuestInfoRewardItemMixin:OnClick) picks its choice while chooseItems
--   (QuestInfoFrame.itemChoice = its ID); QuestInfo_ShowRewards sets
--   itemChoice back to 0.
-- Blizzard_UIPanels_Game/Shared/GossipFrameShared.lua and Mainline/
--   GossipFrame.xml: GossipFrame.GreetingPanel.ScrollBox, a ScrollBox list
--   whose data is, in order, the greeting text, two dividers, the quests
--   on offer, a divider, the quests you have, a divider and the options,
--   each line { buttonType, info, index } with index counting quests and
--   options from 1; lines are frames from a pool per kind, only for what
--   is in view, each with GetElementData and ElementDataMatches; the
--   option's OnClick is C_GossipInfo.SelectOptionByIndex(its ID), a
--   quest's SelectAvailableQuest or SelectActiveQuest(its quest ID).
-- Blizzard_SharedXML/Shared/Scroll: the box's callbacks (RegisterCallback,
--   ScrollBoxListMixin.Event.OnAcquiredFrame before a line's initializer,
--   OnDataRangeChanged after the lines in view change) and
--   ScrollUtil.AddAcquiredFrameCallback; ForEachElementData, FindFrame,
--   ForEachFrame.
--
-- D.calls: every quest or gossip call the game's buttons made, as
--   { call, arg, secure }, secure true when the game's own code ran it (a
--   hardware click) and false when addon code did.
-- D.press(key, opts): the player presses and lets go of key. The press
--   goes to each shown frame that takes the keyboard (its OnKeyDown, as
--   addon code) and on to the key's binding unless one of them kept it
--   (SetPropagateKeyboardInput false). A priority override click binding
--   clicks its button securely, with its mouse button and down true
--   (then PostClick); otherwise the game's own binding gets it, counted
--   in D.gameKeys. The release does the same with OnKeyUp and down false,
--   with whatever binding the key has then. opts.held: the release
--   isn't sent (D.release(key) sends it). Returns what the press and the
--   release reached: "click" or "game".
-- D.rewardPage(choices, opts), D.progress(completable), D.detail(ready),
--   D.greeting(active, available), D.closeQuest(): the quest window's pages.
-- D.gossip({ available = { {title, questID} }, active = { {title, questID,
--   isComplete} }, options = { {name} } }, opts): GOSSIP_SHOW with the
--   window filled as the game fills it; opts.rows: how many lines fit in
--   view (default 12, counting the greeting and dividers).
-- D.scroll(first): the gossip list scrolled so line `first` is at the top.
-- D.closeGossip().
-- D.frames, D.keys: the game's frames here and their fields (T.fieldsWritten).
return function(T)
    function T.installDialogs(Q)
        local W = T.world
        local D = { calls = {}, gameKeys = {}, frames = {}, keys = {} }
        T.dialogs = D
        W.cvars.ActionButtonUseKeyDown = "1"
        local function log(call, arg)
            D.calls[#D.calls + 1] = { call = call, arg = arg, secure = T.isSecure() }
        end
        -- A game frame here, with the fields it has now (later fields the
        -- mock writes are the mock's own: T.mockWrote).
        local function remember(f)
            D.frames[#D.frames + 1] = f
            T.rememberFields({ f }, D.keys)
            return f
        end

        -- The binding mock in wow.lua keeps owner and button name; the
        -- mouse button too, here.
        local setClick = _G.SetOverrideBindingClick
        _G.SetOverrideBindingClick = function(owner, priority, key, name, mouse)
            setClick(owner, priority, key, name, mouse)
            local b = W.overrideBindings[key]
            if b then b.priority, b.mouse = priority, mouse end
        end

        -- Secure action buttons.
        function _G.SecureActionButton_ShouldUseOnKeyDown(self)
            local use = self:GetAttribute("useOnKeyDown")
            if use == nil then use = _G.GetCVarBool("ActionButtonUseKeyDown") end
            return use
        end
        function _G.SecureActionButton_OnClick(self, button, down)
            local use = _G.SecureActionButton_ShouldUseOnKeyDown(self)
            local act = (down and use) or (not down and not use)
            if not act then return false end
            if self:GetAttribute("type") == "click" then
                local target = self:GetAttribute("clickbutton")
                -- The client's Click does nothing on a greyed button.
                if target and target:IsEnabled() then target:Click(button) end
            end
            return true
        end
        local create = _G.CreateFrame
        _G.CreateFrame = function(kind, name, parent, template)
            local f = create(kind, name, parent, template)
            if template and tostring(template):find("InsecureActionButtonTemplate", 1, true) then
                T.gameScript(f, "OnClick", function(self, button, down)
                    if not _G.InCombatLockdown() then _G.SecureActionButton_OnClick(self, button, down) end
                end)
            end
            if name then _G[name] = f end
            return f
        end
        -- The edit box with the keyboard: the shown one with focus.
        function _G.GetCurrentKeyBoardFocus()
            for _, f in ipairs(T.frames) do
                if rawget(f, "focused") and f:IsVisible() then return f end
            end
            return nil
        end

        -- A key press.
        local function toFrames(script, key)
            local kept = false
            local list = {}
            for _, f in ipairs(T.frames) do
                if rawget(f, "keyboard") and f:IsVisible() and f.scripts[script] then list[#list + 1] = f end
            end
            for _, f in ipairs(list) do
                T.insecure(f.scripts[script], f, key)
                if rawget(f, "propagate") == false then kept = true end
            end
            return kept
        end
        local function toBinding(key, down)
            local b = W.overrideBindings[key]
            local button = b and b.click and _G[b.click]
            if button then
                local registered = false
                for _, c in ipairs(rawget(button, "clicks") or {}) do
                    if c == "AnyDown" and down or c == "AnyUp" and not down then registered = true end
                end
                if registered then
                    T.secure(function()
                        local fn = button.scripts.OnClick
                        if fn then T.scriptCall(fn, button, b.mouse or "LeftButton", down) end
                        local post = button.scripts.PostClick
                        if post then T.insecure(post, button, b.mouse or "LeftButton", down) end
                    end)
                    return "click"
                end
            end
            D.gameKeys[#D.gameKeys + 1] = { key = key, down = down }
            return "game"
        end
        function D.release(key)
            if toFrames("OnKeyUp", key) then return "kept" end
            return toBinding(key, false)
        end
        function D.press(key, opts)
            local down = toFrames("OnKeyDown", key) and "kept" or toBinding(key, true)
            if opts and opts.held then return down end
            return down, D.release(key)
        end

        -- The quest window's pages.
        local questFrame = Q.questFrame
        local function panel(name)
            local p = remember(_G.CreateFrame("Frame", name, questFrame))
            p:Hide()
            return p
        end
        local reward, progress = panel("QuestFrameRewardPanel"), panel("QuestFrameProgressPanel")
        local detail, greeting = panel("QuestFrameDetailPanel"), panel("QuestFrameGreetingPanel")
        local panels = { reward, progress, detail, greeting }
        local function button(name, parent, onClick)
            local b = remember(_G.CreateFrame("Button", name, parent, "UIPanelButtonTemplate"))
            T.gameScript(b, "OnClick", onClick)
            return b
        end
        button("QuestFrameCompleteQuestButton", reward, function()
            local n = _G.GetNumQuestChoices()
            if n == 1 then Q.info.itemChoice = 1 end
            if (Q.info.itemChoice or 0) == 0 and n > 0 then
                log("QuestChooseRewardError")
            else
                log("GetQuestReward", Q.info.itemChoice)
            end
        end)
        button("QuestFrameCompleteButton", progress, function() log("CompleteQuest") end)
        button("QuestFrameAcceptButton", detail, function() log("AcceptQuest") end)
        -- The reward buttons pick their choice when clicked.
        for _, b in ipairs(Q.rewardsFrame.RewardButtons) do
            T.gameScript(b, "OnClick", function(self)
                if Q.info.chooseItems and self.type == "choice" then Q.info.itemChoice = self:GetID() end
            end)
        end
        local showRewards = _G.QuestInfo_ShowRewards
        local function resetChoice(...)
            Q.info.itemChoice = 0
            showRewards(...) -- (not a tail call: the mock judges writes by the stack)
        end
        _G.QuestInfo_ShowRewards = resetChoice
        _G.QUEST_TEMPLATE_REWARD.elements = { resetChoice }

        local function showPanel(p)
            T.secure(function()
                questFrame:Show()
                for _, other in ipairs(panels) do if other ~= p then other:Hide() end end
                p:Show()
            end)
        end
        function D.rewardPage(choices, opts)
            showPanel(reward)
            Q.complete(choices, opts)
        end
        function D.progress(completable)
            showPanel(progress)
            T.secure(function() _G.QuestFrameCompleteButton:SetEnabled(completable ~= false) end)
            T.fire("QUEST_PROGRESS")
        end
        function D.detail(ready)
            showPanel(detail)
            T.secure(function() _G.QuestFrameAcceptButton:SetEnabled(ready ~= false) end)
            T.fire("QUEST_DETAIL")
        end

        -- The greeting page's pool of quest buttons (keyed by button, in
        -- no set order, as the game's).
        local pool = { active = {}, free = {} }
        function pool:Acquire()
            local b = table.remove(self.free)
            if not b then
                b = remember(_G.CreateFrame("Button", nil, greeting, "QuestTitleButtonTemplate"))
                T.gameScript(b, "OnClick", function(self)
                    if self.isActive == 1 then log("SelectActiveQuest", self:GetID()) else log("SelectAvailableQuest", self:GetID()) end
                end)
            end
            self.active[b] = true
            return b
        end
        function pool:ReleaseAll()
            for b in pairs(self.active) do
                b:Hide()
                self.free[#self.free + 1] = b
            end
            self.active = {}
        end
        function pool:EnumerateActive() return pairs(self.active) end
        greeting.titleButtonPool = pool
        D.activeQuests = {}
        _G.GetNumActiveQuests = function() return #D.activeQuests end
        _G.GetActiveTitle = function(i)
            local q = D.activeQuests[i]
            if q then return q.title, q.isComplete and true or false end
        end
        -- active = { { title, isComplete } }, available = { { title } }.
        function D.greeting(active, available)
            D.activeQuests = active or {}
            showPanel(greeting)
            T.secure(function()
                pool:ReleaseAll()
                -- Offered quests first into the pool, so the pool's order
                -- isn't the order shown.
                for i = 1, #(available or {}) do
                    local b = pool:Acquire()
                    b:SetID(i)
                    b.isActive = 0
                    b:Show()
                end
                for i = 1, #D.activeQuests do
                    local b = pool:Acquire()
                    b:SetID(i)
                    b.isActive = 1
                    b:Show()
                end
            end)
            T.fire("QUEST_GREETING")
        end
        function D.closeQuest()
            T.secure(function() questFrame:Hide() end)
            T.fire("QUEST_FINISHED")
        end

        -- The gossip window.
        _G.GOSSIP_BUTTON_TYPE_TITLE, _G.GOSSIP_BUTTON_TYPE_DIVIDER = 1, 2
        _G.GOSSIP_BUTTON_TYPE_OPTION, _G.GOSSIP_BUTTON_TYPE_ACTIVE_QUEST, _G.GOSSIP_BUTTON_TYPE_AVAILABLE_QUEST = 3, 4, 5
        _G.ScrollBoxListMixin = { Event = { OnAcquiredFrame = "OnAcquiredFrame", OnInitializedFrame = "OnInitializedFrame",
            OnReleasedFrame = "OnReleasedFrame", OnDataRangeChanged = "OnDataRangeChanged" } }
        local gossip = remember(_G.CreateFrame("Frame", "GossipFrame", _G.UIParent))
        gossip:Hide()
        gossip.GreetingPanel = remember(_G.CreateFrame("Frame", nil, gossip))
        local box = remember(_G.CreateFrame("Frame", nil, gossip.GreetingPanel))
        gossip.GreetingPanel.ScrollBox = box
        local data, frames, first, rows = {}, {}, 1, 12
        local callbacks = {}
        local linePools = {}
        D.box = box
        D.resizes, D.layouts = 0, 0
        -- ScrollBoxBaseMixin:Layout: places the lines by their heights.
        box.Layout = function() D.layouts = D.layouts + 1 end
        box.RegisterCallback = function(_, event, fn, owner)
            callbacks[event] = callbacks[event] or {}
            callbacks[event][owner or fn] = fn
        end
        box.UnregisterCallback = function(_, event, owner)
            if callbacks[event] then callbacks[event][owner] = nil end
        end
        local function trigger(event, ...)
            -- The game's registry runs each callback protected
            -- (secureexecuterange, securecallfunction).
            for owner, fn in pairs(callbacks[event] or {}) do
                local ok, err = pcall(T.insecure, fn, owner, ...)
                if not ok then error(err, 0) end
            end
        end
        box.ForEachElementData = function(_, fn) for _, e in ipairs(data) do fn(e) end end
        box.ForEachFrame = function(_, fn)
            for _, f in ipairs(frames) do
                local r = fn(f, f:GetElementData())
                if r then return r end
            end
        end
        box.GetFrames = function() return frames end
        box.FindFrame = function(_, e)
            for _, f in ipairs(frames) do if f:ElementDataMatches(e) then return f end end
        end
        T.widgetMethods(box)
        _G.ScrollUtil = {
            AddAcquiredFrameCallback = function(scrollBox, callback, owner, iterateExisting)
                if iterateExisting then scrollBox:ForEachFrame(callback) end
                scrollBox:RegisterCallback("OnAcquiredFrame", function(o, frame, elementData, new)
                    callback(o, frame, elementData, new)
                end, owner)
            end,
        }
        local TEMPLATES = { [1] = "GossipGreetingTextTemplate", [2] = "GossipSpacerFrameTemplate",
            [3] = "GossipTitleOptionButtonTemplate", [4] = "GossipTitleActiveQuestButtonTemplate",
            [5] = "GossipTitleAvailableQuestButtonTemplate" }
        local function acquire(e)
            local kind = e.buttonType
            linePools[kind] = linePools[kind] or {}
            local f = table.remove(linePools[kind])
            local new = false
            if not f then
                new = true
                f = remember(_G.CreateFrame(kind >= 3 and "Button" or "Frame", nil, box, TEMPLATES[kind]))
                f.kindOfLine = kind
                if kind >= 3 then
                    -- GossipTitleButtonArtTemplate: a 16 px bullet at x 3,
                    -- y 1 and the button text at x 20, 275 wide.
                    f:SetSize(300, 16)
                    f.Icon = f:CreateTexture(nil, "BACKGROUND")
                    f.Icon:SetSize(16, 16)
                    f.Icon:SetPoint("TOPLEFT", f, "TOPLEFT", 3, 1)
                    local text = f:CreateFontString(nil, "OVERLAY")
                    text:SetSize(275, 0)
                    text:SetPoint("LEFT", f, "LEFT", 20, 0)
                    f.GetFontString = function() return text end
                    -- GossipSharedTitleButtonMixin:Resize, counted.
                    f.Resize = function(self) D.resizes = D.resizes + 1; self:SetHeight(16) end
                    T.gameScript(f, "OnClick", function(self)
                        local k = self.kindOfLine
                        if k == 3 then log("C_GossipInfo.SelectOptionByIndex", self:GetID())
                        elseif k == 4 then log("C_GossipInfo.SelectActiveQuest", self:GetID())
                        else log("C_GossipInfo.SelectAvailableQuest", self:GetID()) end
                    end)
                end
            end
            -- The view's accessors (ScrollBoxListView.lua AssignAccessors).
            f.GetElementData = function() return e end
            f.ElementDataMatches = function(_, other) return other == e end
            frames[#frames + 1] = f
            trigger("OnAcquiredFrame", f, e, new)
            -- The initializer (Setup).
            if kind == 3 then f:SetID(e.info.orderIndex) elseif kind >= 4 then f:SetID(e.info.questID) end
            f:Show()
        end
        local function layout()
            for _, f in ipairs(frames) do
                f:Hide()
                trigger("OnReleasedFrame", f, f:GetElementData())
                f.GetElementData, f.ElementDataMatches = nil, nil
                table.insert(linePools[f.kindOfLine], f)
            end
            frames = {}
            for i = first, math.min(#data, first + rows - 1) do acquire(data[i]) end
            trigger("OnDataRangeChanged", first, math.min(#data, first + rows - 1))
        end
        function D.gossip(spec, opts)
            spec = spec or {}
            rows = (opts and opts.rows) or 12
            first = 1
            data = {
                { buttonType = 1, text = "Greetings." }, { buttonType = 2 }, { buttonType = 2 },
            }
            local index = 1
            for _, q in ipairs(spec.available or {}) do
                data[#data + 1] = { buttonType = 5, info = { title = q[1], questID = q[2] }, index = index }
                index = index + 1
            end
            if #(spec.available or {}) > 0 then data[#data + 1] = { buttonType = 2 } end
            for _, q in ipairs(spec.active or {}) do
                data[#data + 1] = { buttonType = 4, info = { title = q[1], questID = q[2], isComplete = q[3] }, index = index }
                index = index + 1
            end
            if #(spec.active or {}) > 0 then data[#data + 1] = { buttonType = 2 } end
            for i, o in ipairs(spec.options or {}) do
                data[#data + 1] = { buttonType = 3, info = { name = o[1], orderIndex = i - 1 }, index = index }
                index = index + 1
            end
            D.data = data
            T.secure(function()
                gossip:Show()
                layout()
            end)
            T.fire("GOSSIP_SHOW")
        end
        function D.scroll(top)
            first = top
            T.secure(layout)
        end
        function D.closeGossip()
            T.secure(function() gossip:Hide() end)
            T.fire("GOSSIP_CLOSED")
        end
        -- The shown line for gossip data entry e (or nil).
        function D.lineFor(e) return box:FindFrame(e) end
        function D.callbacks(event)
            local n = 0
            for _ in pairs(callbacks[event] or {}) do n = n + 1 end
            return n
        end
        return D
    end
end
