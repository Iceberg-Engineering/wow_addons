-- Fathom_QoL: one key for dialogues (roadmap 5.12), in place of the
-- DialogKey addon. Space (or the key you pick) presses the first button of
-- the popup on top, accepts, continues or hands in a quest, and picks the
-- first gossip line or greeting quest; with the number keys on, 1 to 9
-- pick the Nth gossip line, greeting quest or reward. Nothing happens in
-- combat, while you type or with Shift, Ctrl or Alt held, and the quest
-- and gossip part stands down while DialogueUI's window shows (it handles
-- its own keys; DialogueUIOwnsKeys, below); with nothing to press,
-- the key goes on to the game as usual (Space still jumps).
--
-- How a key becomes a click: a button of Fathom's (the proxy, made from
-- the game's InsecureActionButtonTemplate, type "click") takes the keyboard
-- at TOOLTIP strata and lets every key go on (SetPropagateKeyboardInput,
-- set once, out of combat). Its OnKeyDown only looks: when there is
-- something to press it sets the proxy's clickbutton attribute and a
-- one-shot priority override binding of that key to the proxy. The key
-- press then reaches that binding, so the game clicks the proxy from a
-- hardware event and the template's own secure code (SecureActionButton_
-- OnClick, "click" type) clicks the target: on the press when
-- ActionButtonUseKeyDown is on, else on the release. So the click comes
-- from the game's secure click handler on a hardware key event, not from
-- Fathom's code (still to be confirmed in the taint log). The binding goes
-- after the edge that acted (PostClick), at the next frame (CVar on) or
-- after 2 s (CVar off) if no click came, and at combat start.
--
-- Taint (docs/fathom/DESIGN.md, "QoL"): the game's popups, quest and
-- gossip frames are only read (fields which, itemChoice, type, titleButtonPool, GreetingPanel,
-- the gossip lines' element data; methods IsShown, IsEnabled, GetID,
-- GetText). Nothing is written on them, no script is set or hooked on
-- them, and nothing of Fathom's calls Click, GetQuestReward, AcceptQuest,
-- CompleteQuest or any C_GossipInfo select:
-- every press is the game's secure click. One shared secure post-hook on
-- StaticPopup_Show (Setup.lua, ns.OnPopupShow) notes when each popup
-- showed, for the 0.3 s rule. The numbers on gossip lines are font
-- strings on frames of Fathom's (children of the lines, kept in a weak
-- table), placed from the ScrollBox's own acquired-frame and data-range
-- callbacks (the game's callback registry, made for addons, which runs
-- each callback protected).

local _, ns = ...
local host = ns.host
local L = ns.L
local number = Fathom.Secret.Number

local DialogKey = {}
ns.DialogKey = DialogKey

DialogKey.PROXY = "FathomDialogKeyProxy"
-- A popup this new is left alone, so one that appears while you press
-- Space to jump isn't accepted by that jump.
DialogKey.GRACE = 0.3
-- With ActionButtonUseKeyDown off the click comes on the release: the
-- binding waits this long for it before it goes anyway.
DialogKey.FAILSAFE = 2

-- Popups the key leaves alone, in groups you can tick on the page (all on
-- by default; names from Blizzard_StaticPopup_Game, forever branch). Some
-- are skipped always: they turn an addon off, leave the error list, or
-- destroy a good item (Delete.lua types the word; Enter confirms).
DialogKey.SKIP = {
    { key = "summons", label = L["Summons"],
        which = { "CONFIRM_SUMMON", "CONFIRM_SUMMON_STARTING_AREA", "CONFIRM_SUMMON_SCENARIO" } },
    { key = "duels", label = L["Duels"], which = { "DUEL_REQUESTED" } },
    { key = "death", label = L["Resurrections and release spirit"],
        which = { "RESURRECT", "RESURRECT_NO_SICKNESS", "RESURRECT_NO_TIMER", "RECOVER_CORPSE", "DEATH",
            "AREA_SPIRIT_HEAL", "SKINNED_REPOP" } },
    { key = "invites", label = L["Invites"],
        which = { "PARTY_INVITE", "GROUP_INVITE_CONFIRMATION", "CHANNEL_INVITE", "BFMGR_INVITED_TO_ENTER",
            "CONFIRM_BATTLEFIELD_ENTRY" } },
    { key = "votes", label = L["Votes to kick"], which = { "VOTE_BOOT_PLAYER" } },
    { key = "loot", label = L["Loot, binding and trade"],
        which = { "CONFIRM_LOOT_ROLL", "LOOT_BIND", "TRADE", "END_BOUND_TRADEABLE", "EQUIP_BIND_TRADEABLE",
            "REPLACE_ENCHANT", "CONFIRM_LOOT_DISTRIBUTION" } },
    { key = "travel", label = L["Instance locks and shard moves"],
        which = { "INSTANCE_LOCK", "SHARD_TRANSFER_IMMINENT_EVENT", "SHARD_TRANSFER_IMMEDIATE" } },
    -- Gold-spending confirmations. Only names read in game are listed;
    -- add others here once seen in Blizzard_StaticPopup_Game (forever).
    { key = "purchases", label = L["Purchases"], which = { "CONFIRM_BUY_BANK_TAB" } },
}
DialogKey.ALWAYS_SKIP = { TOO_MANY_LUA_ERRORS = true, ADDON_ACTION_FORBIDDEN = true, DELETE_GOOD_ITEM = true,
    DELETE_GOOD_QUEST_ITEM = true }
local groupOf = {} -- [which] = the group's key
for _, g in ipairs(DialogKey.SKIP) do
    for _, which in ipairs(g.which) do groupOf[which] = g.key end
end

-- The number keys, and the numpad's.
local NUMBER_KEYS = {}
for i = 1, 9 do
    NUMBER_KEYS[tostring(i)] = i
    NUMBER_KEYS["NUMPAD" .. i] = i
end
DialogKey.NUMBER_KEYS = NUMBER_KEYS

-- The gossip list's line kinds (Blizzard_UIPanels_Game/Shared/
-- GossipFrameShared.lua; the fallbacks are the same numbers).
local function gossipTypes()
    return _G.GOSSIP_BUTTON_TYPE_OPTION or 3, _G.GOSSIP_BUTTON_TYPE_ACTIVE_QUEST or 4,
        _G.GOSSIP_BUTTON_TYPE_AVAILABLE_QUEST or 5
end

local proxy, events
local listening = false     -- events and the popup listener on
local armed = nil           -- the key bound now, or nil
local failsafe              -- its timer
local shownAt = setmetatable({}, { __mode = "k" }) -- [popup] = GetTime() it showed
local labels = setmetatable({}, { __mode = "k" })  -- [gossip line] = Fathom's number frame
local hooked = { popup = false, gossip = false }
local sharers = {}

local function db() return host:GetDB() end
local function on() return db().dialogKey and true or false end
local function numbersOn() return on() and db().dialogNumbers and true or false end

---------------------------------------------------------------------------
-- Another helper on the same key
---------------------------------------------------------------------------

-- The fishing helper (5.13, Fishing.lua) binds the same key while a pole is on.
-- Only one priority binding may hold a key, so a helper sharing it
-- registers { yield = function(key) end, reclaim = function(key) end }:
-- yield(key) runs before the one-shot binding is set (out of combat), so
-- it can clear its own; reclaim(key) runs on every path that clears the
-- one-shot again (after its click, the failsafe, combat start), so it can
-- bind again. Both run protected.
function DialogKey.ShareKey(sharer)
    if type(sharer) == "table" then sharers[#sharers + 1] = sharer end
end

local function tellSharers(what, key)
    for i = 1, #sharers do
        local fn = sharers[i][what]
        if type(fn) == "function" then ns.safe(fn, key) end
    end
end

---------------------------------------------------------------------------
-- What the key would press now
---------------------------------------------------------------------------

local function shown(f) return type(f) == "table" and f.IsVisible and f:IsVisible() end
local function pressable(b) return type(b) == "table" and b:IsShown() and b:IsEnabled() and b or nil end

function DialogKey.Skipped(which)
    if DialogKey.ALWAYS_SKIP[which] then return true end
    local g = groupOf[which]
    return g ~= nil and db().dialogSkip[g] ~= false
end

local function textOf(dialog)
    local fs = type(dialog.GetTextFontString) == "function" and dialog:GetTextFontString() or dialog.Text
    local text = type(fs) == "table" and fs.GetText and fs:GetText()
    return type(text) == "string" and text or ""
end

-- The popup on top that isn't skipped: its first button when that can be
-- pressed now, false when it can't (the key then passes through), nil
-- when no popup is in the way.
local function popupTarget()
    local found
    local function look(dialog)
        if found ~= nil or type(dialog) ~= "table" or not dialog:IsShown() then return end
        local which = dialog.which
        if type(which) ~= "string" or DialogKey.Skipped(which) then return end
        local at = shownAt[dialog]
        if at and GetTime() - at < DialogKey.GRACE then found = false return end
        if textOf(dialog) == "" then found = false return end
        local b = type(dialog.GetButton1) == "function" and dialog:GetButton1() or dialog.button1
        found = pressable(b) or false
    end
    if type(StaticPopup_ForEachShownDialog) == "function" then
        StaticPopup_ForEachShownDialog(look)
    else
        for i = 1, 4 do look(_G["StaticPopup" .. i]) end
    end
    return found
end

-- The reward page's choices: how many, and the one picked (0: none).
local function choices()
    return number(GetNumQuestChoices()) or 0, (type(QuestInfoFrame) == "table" and QuestInfoFrame.itemChoice) or 0
end

-- The game's reward button for choice n on the turn-in page.
local function choiceButton(n)
    local rewards = type(QuestInfoFrame) == "table" and QuestInfoFrame.rewardsFrame or _G.QuestInfoRewardsFrame
    local buttons = type(rewards) == "table" and rewards.RewardButtons
    if type(buttons) ~= "table" then return nil end
    for _, b in ipairs(buttons) do
        if b.type == "choice" and b:GetID() == n then return pressable(b) end
    end
    return nil
end

-- The quest frame's page: its button for the main key, or for number n.
local function questTarget(n)
    if not shown(QuestFrame) then return nil end
    if shown(QuestFrameRewardPanel) then
        local count, picked = choices()
        if n then return count >= 2 and n <= count and choiceButton(n) or nil end
        -- Never picks a reward for you: with a choice to make, nothing
        -- until you pick one (a click or its number).
        if count <= 1 or picked > 0 then return pressable(QuestFrameCompleteQuestButton) end
        return nil
    end
    if n then return nil end
    if shown(QuestFrameProgressPanel) then return pressable(QuestFrameCompleteButton) end
    if shown(QuestFrameDetailPanel) then return pressable(QuestFrameAcceptButton) end
    return nil
end

-- The gossip window's lines in the order shown, from the list's own data:
-- { data, frame } with frame nil for a line scrolled out of view.
local function gossipBox()
    local g = _G.GossipFrame
    local panel = shown(g) and g.GreetingPanel
    local box = type(panel) == "table" and panel.ScrollBox
    if type(box) ~= "table" or type(box.ForEachElementData) ~= "function" then return nil end
    return box
end

local function gossipLine(box, wanted)
    local OPTION, ACTIVE, AVAILABLE = gossipTypes()
    local found
    box:ForEachElementData(function(data)
        if found or type(data) ~= "table" or type(data.index) ~= "number" then return end
        local kind = data.buttonType
        if kind ~= OPTION and kind ~= ACTIVE and kind ~= AVAILABLE then return end
        if wanted then
            if data.index == wanted then found = data end
        else
            -- The main key skips quests still in progress.
            local info = data.info
            local inProgress = kind == ACTIVE and not (type(info) == "table" and info.isComplete)
            if not inProgress then found = data end
        end
    end)
    if not found then return nil end
    -- A line out of view has no frame: nothing to click (scrolling it in
    -- would write the list's scroll state from addon code).
    return pressable(box:FindFrame(found))
end

local function gossipTarget(n)
    local box = gossipBox()
    return box and gossipLine(box, n) or nil
end

-- The quest greeting page's quests, in the order shown: the ones you
-- have first (isActive 1), then the ones on offer, each by its ID.
local function greetingTarget(n)
    local panel = _G.QuestFrameGreetingPanel
    if not shown(QuestFrame) or not shown(panel) then return nil end
    local pool = panel.titleButtonPool
    if type(pool) ~= "table" or type(pool.EnumerateActive) ~= "function" then return nil end
    local list = {}
    for b in pool:EnumerateActive() do
        if type(b) == "table" and b:IsShown() then list[#list + 1] = b end
    end
    table.sort(list, function(a, b)
        local aa, ba = a.isActive == 1, b.isActive == 1
        if aa ~= ba then return aa end
        return a:GetID() < b:GetID()
    end)
    if n then return pressable(list[n]) end
    for _, b in ipairs(list) do
        -- A quest you have that isn't done yet is skipped, as on gossip.
        local done = true
        if b.isActive == 1 and type(GetActiveTitle) == "function" then
            done = select(2, GetActiveTitle(b:GetID())) and true or false
        end
        if done then return pressable(b) end
    end
    return nil
end

-- DialogueUI (an addon) replaces the quest and gossip windows with its
-- own (DUIQuestFrame) and handles that window's keys itself (a keyboard
-- frame of its own while the window is open: Space confirms, 1 to 9
-- pick; Code/Dialogue/KeyboardControl.lua, Code/Utility/Keybindings.lua).
-- It doesn't touch the game's popups, so those are still this helper's.
-- While its window shows, the quest, gossip and number parts stand down;
-- nothing in its window is ever read or pressed. Kept to this one
-- function so the rule lives in one place.
function DialogKey.DialogueUIOwnsKeys()
    return shown(_G.DUIQuestFrame) and true or false
end

-- What the main key presses now, first match wins (nil: nothing).
function DialogKey.MainTarget()
    local popup = popupTarget()
    if popup ~= nil then return popup or nil end
    if DialogKey.DialogueUIOwnsKeys() then return nil end
    return questTarget() or gossipTarget() or greetingTarget()
end

-- What number n (1 to 9) picks now.
function DialogKey.NumberTarget(n)
    if DialogKey.DialogueUIOwnsKeys() then return nil end
    return questTarget(n) or gossipTarget(n) or greetingTarget(n)
end

---------------------------------------------------------------------------
-- The one-shot binding
---------------------------------------------------------------------------

local function useOnKeyDown()
    if type(SecureActionButton_ShouldUseOnKeyDown) == "function" then
        return SecureActionButton_ShouldUseOnKeyDown(proxy) and true or false
    end
    return GetCVarBool("ActionButtonUseKeyDown") and true or false
end

function DialogKey.Disarm()
    if not armed or InCombatLockdown() then return end
    local key = armed
    armed = nil
    if failsafe then
        failsafe:Cancel()
        failsafe = nil
    end
    ClearOverrideBindings(proxy)
    proxy:SetAttribute("clickbutton", nil)
    tellSharers("reclaim", key)
end

local function arm(key, target)
    if InCombatLockdown() then return end
    tellSharers("yield", key)
    armed = key
    proxy:SetAttribute("clickbutton", target)
    SetOverrideBindingClick(proxy, true, key, DialogKey.PROXY, "LeftButton")
    failsafe = C_Timer.NewTimer(useOnKeyDown() and 0 or DialogKey.FAILSAFE, function()
        failsafe = nil
        ns.safe(DialogKey.Disarm)
    end)
end

local function onKeyDown(_, key)
    if armed or InCombatLockdown() or not on() then return end
    if GetCurrentKeyBoardFocus() or IsModifierKeyDown() then return end
    local target
    if key == db().dialogKeyBind then
        target = DialogKey.MainTarget()
    elseif NUMBER_KEYS[key] and db().dialogNumbers then
        target = DialogKey.NumberTarget(NUMBER_KEYS[key])
    end
    if target then arm(key, target) end
end

-- The click came: the binding goes after the edge that acted (the press
-- with ActionButtonUseKeyDown on, else the release), so the other edge
-- reaches the game's own binding and does nothing there.
local function postClick(_, _, down)
    if (down and true or false) == useOnKeyDown() then ns.safe(DialogKey.Disarm) end
end

local function makeProxy()
    if proxy or InCombatLockdown() then return proxy end
    proxy = CreateFrame("Button", DialogKey.PROXY, UIParent, "InsecureActionButtonTemplate")
    proxy:SetAttribute("type", "click")
    proxy:RegisterForClicks("AnyDown", "AnyUp")
    proxy:SetFrameStrata("TOOLTIP")
    proxy:SetSize(1, 1)
    proxy:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 0, 0)
    proxy:EnableMouse(false)
    proxy:EnableKeyboard(true)
    -- Every key goes on to the game: OnKeyDown only looks.
    proxy:SetPropagateKeyboardInput(true)
    proxy:SetScript("OnKeyDown", function(self, key) ns.safe(onKeyDown, self, key) end)
    proxy:SetScript("PostClick", postClick)
    proxy:Hide()
    return proxy
end

---------------------------------------------------------------------------
-- Numbers on the gossip lines
---------------------------------------------------------------------------

-- A numbered line moves its bullet icon and text right by INDENT, and its
-- number sits in the gutter that leaves, so the number stands in front of
-- the icon instead of over it. The text gets INDENT px narrower so it
-- still ends at the line's 300 px edge (the list clips anything past it).
-- Narrower text can wrap onto one more line than the list measured with
-- its own hidden buttons (GossipFrameShared.lua), and the list places its
-- lines by those measured heights before Setup sizes each line; so once a
-- range of lines is set up (OnDataRangeChanged, after the initializers)
-- the list is laid out again, which places lines by their real heights
-- (ScrollBoxViewUtil.SetPoint reads GetHeight). Only widget methods on the
-- game's line and the list's own Layout; where each region went first is
-- kept here, never on the line.
local INDENT, GAP = 18, 3
local homes = setmetatable({}, { __mode = "k" })  -- [gossip line] = its icon's and text's own anchors and width
local moved = false  -- a line moved or came back since the list was last laid out

local function lineText(line)
    return type(line.GetFontString) == "function" and line:GetFontString() or nil
end

local function moveBy(region, home, dx)
    region:ClearAllPoints()
    region:SetPoint(home[1], home[2], home[3], home[4] + dx, home[5])
end

-- Indent a line (or put it back). Returns the icon's own x and y. resize:
-- the line already has its text (not mid-acquire), so size it again with
-- the game's own rule.
local function indent(line, want, resize)
    local h = homes[line]
    if not h then
        if not want then return end
        local icon, text = line.Icon, lineText(line)
        h = { x = 3, y = 1 }
        if type(icon) == "table" and icon.GetPoint and icon:GetPoint(1) then
            h.icon = { icon:GetPoint(1) }
            h.x, h.y = h.icon[4], h.icon[5]
        end
        if text and text:GetPoint(1) then
            h.text = { text:GetPoint(1) }
            h.width = text:GetWidth()
        end
        homes[line] = h
    end
    if h.on ~= want then
        local dx = want and INDENT or 0
        if h.icon then moveBy(line.Icon, h.icon, dx) end
        local text = lineText(line)
        if h.text and text then
            moveBy(text, h.text, dx)
            if h.width and h.width > 0 then text:SetWidth(h.width - dx) end
        end
        h.on = want
        moved = true
        if resize and type(line.Resize) == "function" then line:Resize() end
    end
    return h.x, h.y
end

local function labelFor(line)
    local f = labels[line]
    if f then return f end
    -- Inside the line (the list clips what lies outside its lines:
    -- ScrollBoxBaseTemplate, clipChildren), in the gutter.
    f = CreateFrame("Frame", nil, line)
    f:SetSize(INDENT, 16)
    f:SetFrameLevel(line:GetFrameLevel() + 3)
    f.text = host:Kit().Text(f, "bodyBold", 13, "accent", "RIGHT")
    -- No width: the text sizes to its digit (a fixed box narrower than a
    -- digit is cut to dots).
    f.text:SetPoint("RIGHT", f, "RIGHT", 0, 0)
    f.text:SetWordWrap(false)
    f:Hide()
    labels[line] = f
    return f
end

-- Number one line (or take its number off): only options and quests up
-- to 9, while the helper and its number keys are on.
local function label(line, data, resize)
    if type(line) ~= "table" then return end
    local OPTION, ACTIVE, AVAILABLE = gossipTypes()
    local kind = type(data) == "table" and data.buttonType
    local n = type(data) == "table" and data.index
    -- Every option and quest line moves over while numbers are on, so the
    -- lines past 9 stay in line with the numbered ones.
    local lined = numbersOn() and (kind == OPTION or kind == ACTIVE or kind == AVAILABLE)
    local x, y = indent(line, lined and true or false, resize)
    local want = lined and type(n) == "number" and n >= 1 and n <= 9
    if not want then
        if labels[line] then labels[line]:Hide() end
        return
    end
    local f = labelFor(line)
    f:ClearAllPoints()
    -- Right-aligned, GAP px before the moved icon, so it stands clear of
    -- the icon and of the frame's edge.
    f:SetPoint("TOPRIGHT", line, "TOPLEFT", (x or 3) + INDENT - GAP, y or 1)
    f.text:SetText(tostring(n))
    f:Show()
end

local function listBox()
    local g = _G.GossipFrame
    local box = type(g) == "table" and type(g.GreetingPanel) == "table" and g.GreetingPanel.ScrollBox
    if type(box) == "table" and type(box.ForEachFrame) == "function" then return box end
end

-- Number the shown lines again, then have the list place them by their
-- real heights.
function DialogKey.Relabel()
    local box = listBox()
    if not box then
        for _, f in pairs(labels) do f:Hide() end
        for line in pairs(homes) do indent(line, false) end
        return
    end
    box:ForEachFrame(function(line, data) label(line, data, true) end)
    -- Only when lines are (or were just) moved: the list's own layout is
    -- right for the game's own lines. Layout writes no Lua field while the
    -- view keeps the default frame-level policy (GossipFrameShared sets
    -- none); with one set, it would write view.frameLevelCounter.
    if (moved or numbersOn()) and type(box.Layout) == "function" then box:Layout() end
    moved = false
end

local function hookGossip()
    if hooked.gossip then return end
    local g = _G.GossipFrame
    local box = type(g) == "table" and type(g.GreetingPanel) == "table" and g.GreetingPanel.ScrollBox
    if type(box) ~= "table" or type(box.RegisterCallback) ~= "function" or type(ScrollUtil) ~= "table"
        or type(ScrollUtil.AddAcquiredFrameCallback) ~= "function" then
        return
    end
    hooked.gossip = true
    ScrollUtil.AddAcquiredFrameCallback(box, function(_, line, data) ns.safe(label, line, data) end, DialogKey)
    local event = type(ScrollBoxListMixin) == "table" and ScrollBoxListMixin.Event
        and ScrollBoxListMixin.Event.OnDataRangeChanged
    if event then box:RegisterCallback(event, function() ns.safe(DialogKey.Relabel) end, DialogKey) end
end

---------------------------------------------------------------------------
-- Switching on and off
---------------------------------------------------------------------------

local function notePopup(which, _, _, data)
    if not listening or type(StaticPopup_FindVisible) ~= "function" then return end
    local dialog = StaticPopup_FindVisible(which, data)
    if dialog then shownAt[dialog] = GetTime() end
end

local HANDLERS = {
    -- Fires just before lockdown, so the binding can still go.
    PLAYER_REGEN_DISABLED = function()
        DialogKey.Disarm()
        if proxy then proxy:Hide() end
    end,
    PLAYER_REGEN_ENABLED = function()
        DialogKey.Disarm()
        DialogKey.Listen()
    end,
}

-- Register what the switch needs now. Called at load and when a setting
-- changes on the settings page.
function DialogKey.Listen()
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
        if want then
            events:RegisterEvent("PLAYER_REGEN_DISABLED")
            events:RegisterEvent("PLAYER_REGEN_ENABLED")
        else
            events:UnregisterEvent("PLAYER_REGEN_DISABLED")
            events:UnregisterEvent("PLAYER_REGEN_ENABLED")
        end
    end
    if want then
        if not hooked.popup then hooked.popup = ns.OnPopupShow(notePopup) end
        hookGossip()
        -- Out of combat only (the proxy is made and shown then; combat end
        -- calls this again).
        if not InCombatLockdown() and makeProxy() then proxy:Show() end
    else
        DialogKey.Disarm()
        if proxy and not InCombatLockdown() then proxy:Hide() end
    end
    DialogKey.Relabel()
end

-- For the tests: whether the events are registered, the key bound now,
-- the proxy, and a gossip line's number frame.
function DialogKey.Listening() return listening, armed end
function DialogKey.Proxy() return proxy end
function DialogKey.LabelOf(line) return labels[line] end
