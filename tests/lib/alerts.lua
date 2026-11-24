-- A mock of the game's error text, raid warnings and alert toasts, for the
-- error and alert text skin (roadmap 4.11). Load it after tests/lib/wow.lua:
--
--   local T = dofile("tests/lib/wow.lua")
--   dofile("tests/lib/alerts.lua")(T)
--   T.installAlerts(opts)
--
-- Built from the live UI source (Gethe/wow-ui-source, branches live and
-- forever, 2026-11-24; the files below are the same on both but for the
-- toasts' per-system ignore functions on forever):
-- Blizzard_UIErrorsFrame/Mainline/UIErrorsFrame.xml and .lua,
-- Blizzard_RaidWarning/RaidWarning.xml and .lua, RaidWarningUtil.lua,
-- Blizzard_FrameXMLUtil/FadingFrame.lua, Blizzard_FrameXML/Mainline/
-- AlertFrames.lua and .xml, AlertFrameSystems.lua and .xml, and
-- Blizzard_Fonts_Shared (ErrorFont inherits GameFontNormalLarge, 16;
-- GameFontNormalHuge is SystemFont_Shadow_Huge1, 20).
--
-- UIErrorsFrame: a MessageFrame (UIErrorsMixin), parent UIParent, strata
--   DIALOG, 512 x 60, anchored TOP of UIParent at 0, -122, its own font
--   from ErrorFont. OnLoad registers SYSMSG, UI_INFO_MESSAGE and
--   UI_ERROR_MESSAGE; OnEvent adds the message (red errors, yellow
--   information) with AddMessage. Nothing in it is secure. The mock keeps
--   each message as a font string under the frame, in the frame's font at
--   the time, with the message (secret with opts.secret) as its text.
-- RaidWarningFrame: a frame (GlobalRaidWarningFrameMixin, an Edit Mode
--   system), parent UIParent, strata HIGH, anchored TOP at 0, -182. Its
--   lines come from a font string pool on the frame (GameFontNormalHuge);
--   AddMessage(text, colorInfo, displayTime, messageType) acquires one (a
--   released one first), sets its text and colour, SetTextHeight(20),
--   shows it, and lays the lines out (ClearAllPoints, SetPoint), then
--   anchors DeadlyDebuffFrame and PrivateRaidBossEmoteFrameAnchor under
--   them. Its OnEvent calls self:AddMessage for CHAT_MSG_RAID_WARNING,
--   RAID_BOSS_EMOTE and RAID_BOSS_WHISPER; RaidWarningUtil.AddMessage
--   calls RaidWarningFrame:AddMessage. A released line is hidden, its text
--   cleared and its points cleared; its font is left as it was. Its Edit
--   Mode box is a child (Selection, EditModeSystemSelectionTemplate) that
--   ignores its parent's alpha (EditModeSystemSelectionBaseTemplate,
--   ignoreParentAlpha). The raid system has defaultHideSelection
--   (EditModeRaidWarningSystemTemplate), so entering Edit Mode shows the
--   frame (SetIsInEditMode, UpdateShownState: shown in Edit Mode or while
--   it has a line) but not the box; the box shows when the player turns
--   it on in the system's Edit Mode settings (showSelection()), and can
--   then be dragged (dragSelection(x, y): the frame moves). editMode(on)
--   enters or leaves Edit Mode and fires EditMode.Enter or Exit; seen(f)
--   is what shows of f (0 unless visible, else its alpha times its
--   parents', up to one that ignores its parent's alpha).
-- AlertFrame: the alert container. Each system has a pool of toasts made
--   from its template, handed out again with what was left on them; a
--   toast is set up by the system's SetUp function and shown through the
--   global AlertFrame_ShowNewAlert(frame) (looked up when called).
--   Modelled: AchievementAlertFrameTemplate (Background, Unlocked
--   GameFontBlackTiny, Name GameFontHighlight, GuildName GameFontNormal,
--   glow, shine; Icon frame with Texture and Overlay; Shield frame with
--   Points GameFontNormal and Icon), LootWonAlertFrameTemplate
--   (Background, BGAtlas, Label GameFontNormal, ItemName
--   GameFontNormalMed3, RollValue GameFontGreen, glow; lootItem frame
--   with Icon and Count) and EntitlementDeliveredAlertFrameTemplate
--   (Title, given GameFontNormalLarge at each set up and GameFontNormal
--   when the name doesn't fit).
--
-- T.alerts: frames (every frame and region the game made), keys[f] (the
-- fields the game gave each one), reads (calls that read text: GetText,
-- GetStringWidth, GetStringHeight, GetNumLines, IsTruncated,
-- GetNumMessages, on any of them), errors, raid, container, messages
-- (UIErrorsFrame's lines), error(text), info(text), raidWarning(text),
-- bossEmote(text), clearRaid() (every line faded out and released),
-- achievement(name), loot(name, roll), entitlement(name, long),
-- dungeon(name, rewards) (a toast with that many reward buttons, each
-- with a tooltip of its own; hoverReward(toast, i) points at one, tips
-- counts the tooltips shown),
-- hideToast(toast) (the toast hides and goes back to its pool), toasts
-- (every toast made). Each toast has the XML's animIn and waitAndAnimOut
-- (Alpha animations on the toast itself) and plays them as the game does;
-- drawnAlpha(region) is what shows while they play, leave(toast) the
-- cursor leaving it (OnLeave: the global AlertFrame_ResumeOutAnimation,
-- as the source has it), click(toast, button) a click on it (only with
-- its mouse on and the cursor over it: a right-click dismisses it, a
-- left-click opens its window, counted in opened; cursorOverNew: a toast
-- made now appears under the cursor), addAlpha(group, how) another Alpha (how.target: a
-- part), animState(alpha) an animation's from, to and target. A toast
-- hides itself when waitAndAnimOut finishes, and its OnHide gives it back
-- to its pool. A font of a string's own detaches it from its font object. Game code runs inside T.secure.
--
-- barber(open): the barbershop opened or closed (it moves the error text
-- itself); barberShop, deadly (DeadlyDebuffFrame), active (the raid lines
-- in use, in the game's order). The raid frame keeps four lines at most,
-- evicting as FindSlotToEvict does, and lays them out by priority.
--
-- opts.secret: message and toast text is secret. opts.protectedErrors:
-- UIErrorsFrame is explicitly protected (a client that made it secure).
-- opts.anchoredErrors: a secure button of another addon's is anchored to
-- UIErrorsFrame, so it is implicitly protected (T.implicitProtection).
-- opts.protectedToast: the loot toast holds an explicitly protected part.
-- opts.noFontObject: UIErrorsFrame reports a font of its own and no font
-- object (restore then gives back the file at its own size). opts.legacy: an older client's fixed raid warning and boss emote lines
-- (RaidWarningFrameSlot1 and 2, RaidBossEmoteFrameSlot1 and 2) instead of
-- the 12.x pooled frame.
return function(T)
    local newObject = T.newObject
    local GAME_FONT = "Fonts\\FRIZQT__.TTF"
    local READS = { "GetText", "GetStringWidth", "GetStringHeight", "GetNumLines", "IsTruncated", "GetNumMessages" }

    function T.installAlerts(opts)
        opts = opts or {}
        local made = { frames = {}, keys = {}, reads = {}, messages = {}, toasts = {} }
        T.alerts = made
        local Secret = T.Secret
        local function text(s) return opts.secret and Secret.new(s) or s end
        local kit = T.mockKit(made)
        local function game(f)
            kit.game(f)
            -- Reading text counts (the skin must never): methods of the
            -- object's own, given before it is sealed.
            if f.kind == "FontString" or f.kind == "MessageFrame" then
                for _, m in ipairs(READS) do
                    f[m] = function(self, ...)
                        made.reads[#made.reads + 1] = m .. "(" .. tostring(rawget(self, "name") or rawget(self, "kind")) .. ")"
                        if m == "GetText" then
                            if self.secretAspects.Text then return Secret.new(self.text) end
                            return self.text
                        end
                        return nil
                    end
                end
                -- Like the client: a font of its own stops it following its
                -- font object (GetFontObject then gives nil).
                local setFont = f.SetFont
                f.SetFont = function(self, ...)
                    local ok = setFont(self, ...)
                    if ok then self.fontObject = nil end
                    return ok
                end
            end
            return f
        end
        local sealed = kit.sealed
        for _, name in ipairs({ "GameFontNormalLarge", "ErrorFont", "GameFontNormalHuge", "GameFontNormal",
            "GameFontHighlight", "GameFontBlackTiny", "GameFontNormalMed3", "GameFontGreen" }) do
            kit.fontObject(name)
        end
        local function str(parent, object, name, layer)
            local fs = game(newObject("FontString", name, parent))
            fs.layer = layer or "ARTWORK"
            fs:SetFontObject(object)
            local c = object.textColor
            fs.textColor = { c[1], c[2], c[3], c[4] }
            return sealed(fs)
        end
        local function texture(parent, layer, how)
            how = how or {}
            local t = game(newObject("Texture", how.name, parent))
            t.layer = layer
            if how.atlas then t.atlas = how.atlas end
            if how.file then t.texture = how.file end
            if how.alpha then t.alpha = how.alpha end
            if how.hidden then t.shown = false end
            return sealed(t)
        end
        local function frame(kind, parent, name)
            return game(newObject(kind, name, parent))
        end

        -----------------------------------------------------------------
        -- UIErrorsFrame
        -----------------------------------------------------------------
        local ef = frame("MessageFrame", UIParent, "UIErrorsFrame")
        ef.strata = "DIALOG"
        ef.width, ef.height = 512, 60
        ef.points = { { "TOP", UIParent, "TOP", 0, -122 } }
        if opts.noFontObject then
            ef.font = { GAME_FONT, 16, "" } -- a client that reports no font object for it
        else
            ef.fontObject = _G.ErrorFont
        end
        ef.protected = opts.protectedErrors or nil
        ef.flashingFontStrings = {}
        ef.AddMessage = function(self, message, r, g, b)
            -- A line in the frame's font as it is now (the client draws
            -- each message with the frame's own font).
            local fs = game(newObject("FontString", nil, self))
            fs.layer = "OVERLAY"
            local file, size, flags = self:GetFont()
            fs.font = { file, size, flags }
            fs:SetText(message)
            fs:SetTextColor(r, g, b, 1)
            sealed(fs)
            made.messages[#made.messages + 1] = fs
        end
        ef.TryDisplayMessage = function(self, _, message, r, g, b)
            if not self.messagesSuppressed then self:AddMessage(message, r, g, b, 1.0) end
        end
        ef.events.SYSMSG, ef.events.UI_INFO_MESSAGE, ef.events.UI_ERROR_MESSAGE = true, true, true
        ef.scripts.OnEvent = function(self, event, a, b)
            T.secure(function()
                if event == "UI_ERROR_MESSAGE" then
                    self:TryDisplayMessage(a, b, 1, 0.1, 0.1)
                elseif event == "UI_INFO_MESSAGE" then
                    self:TryDisplayMessage(a, b, 1, 1, 0)
                end
            end)
        end
        made.errors = sealed(ef)
        made.error = function(s) T.fire("UI_ERROR_MESSAGE", 51, text(s)) end
        made.info = function(s) T.fire("UI_INFO_MESSAGE", 280, text(s)) end
        -- The game's top-level parent (Blizzard_SharedXMLBase/FrameUtil.lua):
        -- UIErrorsFrame follows it (RegisterForTopLevelParentChanged).
        local alternate
        _G.GetAppropriateTopLevelParent = function()
            if alternate and alternate:IsShown() then return alternate end
            return UIParent
        end
        local function updateTop()
            local top = _G.GetAppropriateTopLevelParent()
            if top ~= ef:GetParent() then ef:SetParent(top) end
        end
        _G.SetAlternateTopLevelParent = function(f) alternate = f updateTop() end
        _G.ClearAlternateTopLevelParent = function() alternate = nil updateTop() end
        -- The barbershop (BarberShopMixin:OnShow and OnHide): saves the
        -- error frame's first point, becomes the top-level parent and
        -- anchors the error text under its body type buttons; on hide it
        -- clears the top-level parent (by its global name), then puts the
        -- saved point back.
        local barber = frame("Frame", UIParent, "BarberShopFrame")
        barber.shown = false
        barber.BodyTypes = sealed(frame("Frame", barber))
        sealed(barber)
        made.barberShop = barber
        local saved
        made.barber = function(open)
            T.secure(function()
                if open then
                    barber:Show()
                    saved = { ef:GetPoint(1) }
                    _G.SetAlternateTopLevelParent(barber)
                    ef:ClearAllPoints()
                    ef:SetPoint("TOP", barber.BodyTypes, "BOTTOM", 0, 0)
                else
                    barber:Hide()
                    _G.ClearAlternateTopLevelParent()
                    ef:ClearAllPoints()
                    ef:SetPoint(unpack(saved))
                end
            end)
        end
        if opts.anchoredErrors then
            -- Another addon's secure button, anchored under the error text.
            local b = newObject("Button", "SomeAddonSecureButton", UIParent)
            b.protected = true
            b.points = { { "TOP", ef, "BOTTOM", 0, -4 } }
            made.foreignButton = b
        end

        -----------------------------------------------------------------
        -- Raid warnings and boss emotes
        -----------------------------------------------------------------
        if opts.legacy then
            local rw = frame("Frame", UIParent, "RaidWarningFrame")
            rw.points = { { "TOP", UIParent, "TOP", 0, -182 } }
            local slots = {}
            for _, n in ipairs({ "RaidWarningFrameSlot1", "RaidWarningFrameSlot2" }) do
                slots[#slots + 1] = str(rw, _G.GameFontNormalHuge, n)
            end
            sealed(rw)
            local be = frame("Frame", UIParent, "RaidBossEmoteFrame")
            for _, n in ipairs({ "RaidBossEmoteFrameSlot1", "RaidBossEmoteFrameSlot2" }) do
                slots[#slots + 1] = str(be, _G.GameFontNormalHuge, n)
            end
            sealed(be)
            made.raid, made.slots = rw, slots
            made.raidWarning = function(s) T.secure(function() slots[1]:SetText(text(s)) end) end
            made.bossEmote = function(s) T.secure(function() slots[3]:SetText(text(s)) end) end
            made.clearRaid = function() end
        else
            -- BuffFrame.xml: anchored under the error text until the raid
            -- warnings' first layout anchors it under them.
            local deadly = frame("Frame", UIParent, "DeadlyDebuffFrame")
            deadly.shown = false
            deadly.points = { { "TOP", ef, "BOTTOM" } }
            made.deadly = sealed(deadly)
            local private = frame("Frame", UIParent, "PrivateRaidBossEmoteFrameAnchor")
            private.width, private.height = 800, 80
            sealed(private)
            made.private = private
            local rw = frame("Frame", UIParent, "RaidWarningFrame")
            rw.strata = "HIGH"
            rw.width, rw.height = 800, 100
            rw.points = { { "TOP", UIParent, "TOP", 0, -182 } }
            rw.shown = false
            rw.messageCounter = 0
            rw.system = 15 -- Enum.EditModeSystem.RaidWarning (an Edit Mode system frame)
            rw.isInEditMode = false -- nil in the game until Edit Mode; a key here so its writes aren't counted as Fettle's
            rw.defaultHideSelection = true -- EditModeRaidWarningSystemTemplate
            -- EditModeSystemSelectionTemplate (parentKey Selection): the
            -- box Edit Mode shows on the frame to select and drag it, a
            -- child that ignores its parent's alpha (the client's state,
            -- from the base template's ignoreParentAlpha).
            rw.Selection = frame("Frame", rw)
            rw.Selection.ignoreParentAlpha = true
            rw.Selection.mouse = true
            sealed(rw.Selection)
            rw.Selection.shown = false
            local active, free = {}, {}
            made.active = active
            rw.lines = { active = active, free = free } -- the pool (the game's own table)
            local function release(fs)
                fs:Hide()
                fs:SetText(nil) -- ClearText
                fs:ClearAllPoints()
                fs.messageType, fs.messageOrder = nil, nil
                for i, a in ipairs(active) do if a == fs then table.remove(active, i) break end end
                free[#free + 1] = fs
            end
            -- RaidWarningUtil.MessageTypePriority: raid warnings, then boss
            -- emotes, then battleground lines; oldest first within a type.
            local PRIORITY = { 1, 2, 3 }
            local function sorted(a, b)
                if PRIORITY[a.messageType] ~= PRIORITY[b.messageType] then
                    return PRIORITY[a.messageType] < PRIORITY[b.messageType]
                end
                return a.messageOrder < b.messageOrder
            end
            -- FindSlotToEvict (maxMessageSlots 4, minReservedSlots 2): the
            -- oldest line whose type keeps its two reserved slots.
            local function evict(incoming)
                local counts = {}
                for _, fs in ipairs(active) do counts[fs.messageType] = (counts[fs.messageType] or 0) + 1 end
                local oldest
                for _, fs in ipairs(active) do
                    local need = fs.messageType == incoming and 2 or 3
                    if counts[fs.messageType] >= need and (not oldest or fs.messageOrder < oldest.messageOrder) then
                        oldest = fs
                    end
                end
                return oldest
            end
            local function layout(self)
                table.sort(active, sorted)
                for i, fs in ipairs(active) do
                    fs:ClearAllPoints()
                    if i == 1 then fs:SetPoint("TOP", self, "TOP") else fs:SetPoint("TOP", active[i - 1], "BOTTOM") end
                end
                deadly:ClearAllPoints()
                deadly:SetPoint("TOP", active[#active] or self, active[#active] and "BOTTOM" or "TOP")
                private:ClearAllPoints()
                private:SetPoint("TOP", active[#active] or self, active[#active] and "BOTTOM" or "TOP")
            end
            rw.AddMessage = function(self, message, colorInfo, _, messageType)
                if #active >= 4 then release(evict(messageType or 1)) end
                local fs = table.remove(free)
                if not fs then
                    -- CreateFontStringPool(self, "ARTWORK", 0, "GameFontNormalHuge", ResetString)
                    fs = game(newObject("FontString", nil, self))
                    fs.layer = "ARTWORK"
                    fs:SetFontObject(_G.GameFontNormalHuge)
                    fs:SetWidth(self:GetWidth())
                    fs.fadeInTime, fs.holdTime, fs.fadeOutTime = 0.2, 0.2, 3
                    fs.textScalingMinHeight, fs.textScalingMaxHeight = 20, 30
                    sealed(fs)
                    -- The fields the game gives a line on each use (FadingFrame).
                    made.keys[fs].messageType, made.keys[fs].messageOrder = true, true
                    made.keys[fs].startTime, made.keys[fs].textScalingTime = true, true
                end
                active[#active + 1] = fs
                fs:SetText(message)
                fs:SetTextColor(colorInfo.r, colorInfo.g, colorInfo.b, 1.0)
                fs:SetTextHeight(20)
                fs.messageType = messageType or 1
                self.messageCounter = self.messageCounter + 1
                fs.messageOrder = self.messageCounter
                fs.startTime = T.world.now
                fs:Show()
                fs.textScalingTime = 0
                self:Show()
                layout(self)
            end
            -- RaidWarningFrameMixin:UpdateShownState: shown in Edit Mode or
            -- while it has a line.
            local function updateShown(self) self:SetShown(self.isInEditMode or #active > 0) end
            rw.SetIsInEditMode = function(self, on)
                self.isInEditMode = on
                updateShown(self)
            end
            rw.ClearMessages = function(self)
                while active[1] do release(active[1]) end
                updateShown(self)
                layout(self)
            end
            -- Edit Mode entered or left (EditModeManagerFrameMixin): each
            -- system's OnEditModeEnter (HighlightSystem shows its Selection
            -- unless defaultHideSelection; the raid frame's SetIsInEditMode
            -- shows the frame with no line), then the EditMode.Enter event
            -- addons listen to; on leaving, ClearHighlight hides the box.
            made.editMode = function(on)
                T.secure(function()
                    if not on then rw.Selection:Hide()
                    elseif not rw.defaultHideSelection then rw.Selection:Show() end
                    rw:SetIsInEditMode(on)
                end)
                _G.EventRegistry:TriggerEvent(on and "EditMode.Enter" or "EditMode.Exit")
            end
            -- The system's Edit Mode setting that shows its box.
            made.showSelection = function()
                T.secure(function() rw.Selection:Show() end)
            end
            -- The box dragged (the selection's OnDragStart and OnDragStop
            -- move the system frame), only while it is shown and takes the
            -- mouse.
            made.dragSelection = function(x, y)
                local sel = rw.Selection
                if not (sel:IsVisible() and sel.mouse) then return false end
                T.secure(function()
                    rw:ClearAllPoints()
                    rw:SetPoint("TOP", UIParent, "TOP", x, y)
                end)
                return true
            end
            rw.events.CHAT_MSG_RAID_WARNING, rw.events.RAID_BOSS_EMOTE, rw.events.RAID_BOSS_WHISPER = true, true, true
            rw.scripts.OnEvent = function(self, event, message)
                T.secure(function()
                    if event == "CHAT_MSG_RAID_WARNING" then
                        self:AddMessage(message, { r = 1, g = 0.28, b = 0 })
                    else
                        self:AddMessage(message, { r = 1, g = 1, b = 0 }, 0, 2)
                    end
                end)
            end
            made.raid = sealed(rw)
            _G.RaidWarningUtil = {
                AddMessage = function(...) _G.RaidWarningFrame:AddMessage(...) end,
            }
            made.raidWarning = function(s) T.fire("CHAT_MSG_RAID_WARNING", text(s)) end
            made.bossEmote = function(s) T.fire("RAID_BOSS_EMOTE", text(s), "Boss", 5, true) end
            made.utilMessage = function(s)
                T.secure(function() _G.RaidWarningUtil.AddMessage(text(s), { r = 1, g = 1, b = 1 }) end)
            end
            made.clearRaid = function() T.secure(function() rw:ClearMessages() end) end
        end
        -- What shows of f on screen: 0 unless it and its parents are shown,
        -- else its alpha times its parents' (as the client draws it).
        made.seen = function(f)
            if not f:IsVisible() then return 0 end
            local a = 1
            while f do
                a = a * (rawget(f, "alpha") or 1)
                if rawget(f, "ignoreParentAlpha") then break end
                f = rawget(f, "parent")
            end
            return a
        end

        -----------------------------------------------------------------
        -- Alert toasts
        -----------------------------------------------------------------
        local container = frame("Frame", UIParent, "AlertFrame")
        container.alertFrameSubSystems = {}
        made.container = sealed(container)
        -- The fields the game gives a toast at set up.
        local TOAST_KEYS = { "queue", "id", "hyperlink", "type", "payloadID", "numUsedRewardFrames" }

        -- Animations (AlertFrameSystems.xml, every toast template): animIn,
        -- Alpha 1 to 0 at once (order 1), then 0 to 1 over 0.2 s (order 2);
        -- waitAndAnimOut, its animOut Alpha 1 to 0 over 1.5 s after a start
        -- delay (4.05 in the XML, set again by AlertFrame_PlayOutAnimation),
        -- whose OnFinished hides the toast (and so gives it back to its pool:
        -- the alert frame's OnHide). Neither has a childKey, so both animate
        -- the toast itself. While a group plays, the alpha of the animation
        -- in progress (or the last one finished) is drawn instead of the
        -- region's own; during a start delay the region's own shows. The
        -- animations' state is the client's (kept here, not on them).
        local anim = {}
        local function groupLength(st)
            local orders, len = {}, 0
            for _, a in ipairs(st.list) do
                local o = anim[a]
                orders[o.order] = math.max(orders[o.order] or 0, o.delay + o.duration)
            end
            for _, l in pairs(orders) do len = len + l end
            return len
        end
        -- The alpha a playing group draws on region r now, or nil.
        local function drawn(st, r)
            local t = T.world.now - st.at
            local value
            local seen, keys = {}, {}
            for _, a in ipairs(st.list) do
                local o = anim[a].order
                if not seen[o] then seen[o] = true keys[#keys + 1] = o end
            end
            table.sort(keys)
            local start = 0
            for _, o in ipairs(keys) do
                local len = 0
                for _, a in ipairs(st.list) do
                    local x = anim[a]
                    if x.order == o then
                        len = math.max(len, x.delay + x.duration)
                        if x.target == r and t >= start + x.delay then
                            local p = x.duration > 0 and math.min(1, (t - start - x.delay) / x.duration) or 1
                            value = x.from + (x.to - x.from) * p
                        end
                    end
                end
                start = start + len
            end
            return value
        end
        local function alpha(group, how)
            local a = game(newObject("Alpha", nil, group))
            local st = {
                from = how.from, to = how.to, delay = how.delay or 0, duration = how.duration or 0,
                order = how.order or 1, target = how.target or anim[group].owner, finished = how.finished,
            }
            anim[a] = st
            a.GetFromAlpha = function(self) return anim[self].from end
            a.SetFromAlpha = function(self, v) anim[self].from = v end
            a.GetToAlpha = function(self) return anim[self].to end
            a.SetToAlpha = function(self, v) anim[self].to = v end
            a.GetStartDelay = function(self) return anim[self].delay end
            a.SetStartDelay = function(self, v) anim[self].delay = v end
            a.GetTarget = function(self) return anim[self].target end
            a.GetRegionParent = function(self) return anim[group].owner end
            local list = anim[group].list
            list[#list + 1] = a
            return sealed(a)
        end
        local function group(owner)
            local g = game(newObject("AnimationGroup", nil, owner))
            anim[g] = { owner = owner, list = {}, playing = false, at = 0, token = 0 }
            g.Play = function(self)
                local st = anim[self]
                st.token = st.token + 1
                st.playing, st.at = true, T.world.now
                local token = st.token
                C_Timer.After(groupLength(st), function()
                    if not st.playing or st.token ~= token then return end
                    st.playing = false
                    for _, a in ipairs(st.list) do
                        if anim[a].finished then T.secure(anim[a].finished, a) end
                    end
                end)
            end
            g.Stop = function(self) anim[self].playing = false end
            g.IsPlaying = function(self) return anim[self].playing end
            g.GetAnimations = function(self) return unpack(anim[self].list) end
            return g
        end
        -- The toast's animIn and waitAndAnimOut, as in the XML.
        local function toastAnimations(f)
            f.animIn = group(f)
            alpha(f.animIn, { from = 1, to = 0, duration = 0, order = 1 })
            alpha(f.animIn, { from = 0, to = 1, duration = 0.2, order = 2 })
            f.waitAndAnimOut = group(f)
            f.waitAndAnimOut.animOut = alpha(f.waitAndAnimOut, {
                from = 1, to = 0, delay = 4.05, duration = 1.5,
                finished = function(a) a:GetRegionParent():Hide() end,
            })
            sealed(f.animIn)
            sealed(f.waitAndAnimOut)
        end
        -- What shows of a region now: a playing animation's alpha, or its own.
        made.drawnAlpha = function(r)
            local value
            for _, st in pairs(anim) do
                if st.list and st.playing then
                    local v = drawn(st, r)
                    if v ~= nil then value = v end
                end
            end
            if value == nil then value = r.alpha end
            return value
        end
        -- Another Alpha in a toast's group, for templates that animate a
        -- part by childKey (LootUpgradeFrameTemplate, LegendaryItemAlert...).
        made.addAlpha = function(g, how) return alpha(g, how) end
        made.animState = function(a) return anim[a] end

        local templates = {}
        function templates.AchievementAlertFrameTemplate(f)
            f.Background = texture(f, "BACKGROUND", { atlas = "ui-achievement-alert-background" })
            f.Unlocked = str(f, _G.GameFontBlackTiny)
            f.Name = str(f, _G.GameFontHighlight)
            f.GuildName = str(f, _G.GameFontNormal)
            f.GuildName.shown = false
            f.glow = texture(f, "OVERLAY", { atlas = "ui-achievement-alert-glow-glow", hidden = true })
            f.shine = texture(f, "OVERLAY", { atlas = "ui-achievement-alert-glow-shine", hidden = true })
            f.Icon = frame("Frame", f)
            f.Icon.Texture = texture(f.Icon, "ARTWORK")
            f.Icon.Overlay = texture(f.Icon, "OVERLAY", { atlas = "ui-achievement-iconframe" })
            sealed(f.Icon)
            f.Shield = frame("Frame", f)
            f.Shield.Icon = texture(f.Shield, "BACKGROUND", { atlas = "ui-achievement-shield-2" })
            f.Shield.Points = str(f.Shield, _G.GameFontNormal)
            sealed(f.Shield)
        end
        function templates.LootWonAlertFrameTemplate(f)
            f.lootItem = frame("Frame", f)
            f.lootItem.Icon = texture(f.lootItem, "BORDER")
            f.lootItem.Count = str(f.lootItem, _G.GameFontHighlight)
            if opts.protectedToast then
                f.lootItem.protected = true
            end
            sealed(f.lootItem)
            f.Background = texture(f, "BACKGROUND", { file = "Interface\\LootFrame\\LootToast" })
            f.BGAtlas = texture(f, "BACKGROUND", { hidden = true })
            f.Label = str(f, _G.GameFontNormal)
            f.ItemName = str(f, _G.GameFontNormalMed3)
            f.RollTypeIcon = texture(f, "ARTWORK", { file = "Interface\\Buttons\\UI-GroupLoot-Dice-Up" })
            f.RollValue = str(f, _G.GameFontGreen)
            f.glow = texture(f, "OVERLAY", { atlas = "loottoast-glow", hidden = true })
        end
        -- DungeonCompletionAlertFrameTemplate: reward buttons
        -- (DungeonCompletionAlertFrameRewardTemplate, parentArray
        -- RewardFrames) made by its set up with CreateFrame("BUTTON", nil,
        -- frame, ...) as needed and reused (AlertFrameSystems.lua's
        -- reward frame helpers); each has its own OnEnter (a tooltip), so
        -- its mouse is on whatever the toast's is.
        function templates.DungeonCompletionAlertFrameTemplate(f)
            f.dungeonTexture = texture(f, "BACKGROUND")
            f.instanceName = str(f, _G.GameFontHighlight)
        end
        function templates.EntitlementDeliveredAlertFrameTemplate(f)
            f.Icon = texture(f, "ARTWORK")
            f.Title = str(f, _G.GameFontNormalLarge)
        end

        local setups = {}
        function setups.AchievementAlertFrameTemplate(f, name)
            f.Unlocked:SetText("Achievement Earned")
            f.Name:SetText(name)
            f.Shield.Points:SetText(text("10"))
            f.Icon.Texture:SetTexture(236376)
            f.id = 1234
        end
        function setups.LootWonAlertFrameTemplate(f, name, roll)
            f.Label:SetText("You Won!")
            f.ItemName:SetText(name)
            f.ItemName:SetVertexColor(0.64, 0.21, 0.93)
            f.lootItem.Icon:SetTexture(135225)
            f.lootItem.Count:SetText(text("1"))
            if roll then
                f.RollValue:SetText(text(tostring(roll)))
                f.RollValue:Show()
            else
                f.RollValue:Hide()
            end
            f.hyperlink = "item:19019"
        end
        -- EntitlementDeliveredAlertFrame_SetUp: GameFontNormalLarge, then
        -- GameFontNormal when the name is truncated (the mock is told).
        function setups.DungeonCompletionAlertFrameTemplate(f, name, rewards)
            f.instanceName:SetText(name)
            f.dungeonTexture:SetTexture(1001)
            -- ResetRewardFrames, then one reward frame per reward.
            for _, r in ipairs(f.RewardFrames or {}) do r:Hide() end
            f.numUsedRewardFrames = 0
            for i = 1, rewards or 0 do
                f.numUsedRewardFrames = i
                local r = f.RewardFrames and f.RewardFrames[i]
                if not r then
                    r = frame("Button", f)
                    r.mouse = true -- it has an OnEnter
                    r.texture = texture(r, "BORDER")
                    r.scripts.OnEnter = function()
                        made.tips = (made.tips or 0) + 1 -- the reward's tooltip
                    end
                    sealed(r)
                    f.RewardFrames = f.RewardFrames or {}
                    f.RewardFrames[i] = r
                    made.keys[f].RewardFrames = true
                end
                r:Show()
            end
        end
        function setups.EntitlementDeliveredAlertFrameTemplate(f, name, long)
            f.Icon:SetTexture(1000)
            f.Title:SetFontObject(_G.GameFontNormalLarge)
            f.Title:SetText(name)
            f.type, f.payloadID = 1, 2
            if long then f.Title:SetFontObject(_G.GameFontNormal) end
        end

        -- AlertFrame_ShowNewAlert: show, then AlertFrame_PlayAnimations: animIn,
        -- glow and shine (their own animations, on the regions, are not
        -- modelled: they draw under the toast's alpha), then the outro:
        -- waitAndAnimOut stopped, and played after frame.duration or 4 s
        -- unless the cursor is over the toast (then OnLeave plays it).
        _G.AlertFrame_ShowNewAlert = function(f)
            f:Show()
            f.animIn:Play()
            if f.glow then f.glow:Show() end
            if f.shine then f.shine:Show() end
            -- (AlertFrame_PlayAnimations: the outro only for a toast that
            -- manages its own.)
            if f:ManagesOwnOutroAnimation() then
                f.waitAndAnimOut:Stop()
                if not f:IsMouseOver() then
                    f.waitAndAnimOut.animOut:SetStartDelay(4)
                    f.waitAndAnimOut:Play()
                end
            end
        end
        -- AlertFrame_ResumeOutAnimation: the outro after 1 s, for a toast
        -- that manages its own outro (ContainedAlertFrame's
        -- ManagesOwnOutroAnimation, true for the modelled templates).
        _G.AlertFrame_ResumeOutAnimation = function(f)
            if f:ManagesOwnOutroAnimation() then
                f.waitAndAnimOut.animOut:SetStartDelay(1)
                f.waitAndAnimOut:Play()
            end
        end
        -- The cursor leaves a toast: AlertFrameTemplate's OnLeave
        -- (AlertFrame_ResumeOutAnimation); a toast with its mouse off gets
        -- no OnLeave.
        made.leave = function(f)
            f.mouseOver = false
            if not f:IsMouseEnabled() then return end
            T.secure(function() _G.AlertFrame_ResumeOutAnimation(f) end)
        end
        -- A click on a toast (registerForClicks LeftButtonUp,
        -- RightButtonUp), only if it takes the mouse: AlertFrame_OnClick
        -- hides it on a right-click (outros stopped); a left-click runs the
        -- system's own OnClick, which opens its window (counted in
        -- made.opened). Returns "none" when the click doesn't reach it.
        made.opened = 0
        made.click = function(f, button)
            if not (f:IsVisible() and f:IsMouseEnabled() and f:IsMouseOver()) then return "none" end
            T.secure(function()
                if button == "RightButton" then
                    f.animIn:Stop()
                    f.waitAndAnimOut:Stop()
                    f:Hide()
                else
                    made.opened = made.opened + 1
                end
            end)
            return button == "RightButton" and "dismissed" or "opened"
        end

        local function system(template)
            local pool = { active = {}, free = {} }
            local s = { template = template, alertFramePool = pool }
            container.alertFrameSubSystems[#container.alertFrameSubSystems + 1] = s
            s.ShowAlert = function(self, ...)
                local f = table.remove(pool.free)
                if not f then
                    f = frame("Button", UIParent)
                    f.shown = false
                    f.template = template
                    templates[template](f)
                    toastAnimations(f)
                    f.mouse = true -- AlertFrameTemplate: registerForClicks
                    -- ContainedAlertFrame (C): its queue plays the outro.
                    f.ManagesOwnOutroAnimation = function() return true end
                    f.mouseOver = made.cursorOverNew -- where the cursor is
                    sealed(f)
                    for _, k in ipairs(TOAST_KEYS) do made.keys[f][k] = true end
                    f.queue = self
                    -- AlertFrame_OnHide: back to its queue's pool.
                    f.scripts.OnHide = function(me) T.secure(function() me.queue:Release(me) end) end
                    made.toasts[#made.toasts + 1] = f
                end
                pool.active[#pool.active + 1] = f
                setups[template](f, ...)
                -- AlertContainerMixin:AddAlertFrame: anchors, parent and
                -- strata, then the global (looked up now).
                f:ClearAllPoints()
                f:SetPoint("BOTTOM", container, "BOTTOM", 0, 10 * #pool.active)
                f:SetParent(UIParent)
                f:SetFrameStrata("FULLSCREEN_DIALOG")
                _G.AlertFrame_ShowNewAlert(f)
                return f
            end
            s.Release = function(_, f)
                local i
                for n, a in ipairs(pool.active) do if a == f then i = n break end end
                if not i then return end
                table.remove(pool.active, i)
                -- Pool_HideAndClearAnchors
                f:Hide()
                f:ClearAllPoints()
                pool.free[#pool.free + 1] = f
            end
            return s
        end
        made.achievementSystem = system("AchievementAlertFrameTemplate")
        made.lootSystem = system("LootWonAlertFrameTemplate")
        made.entitlementSystem = system("EntitlementDeliveredAlertFrameTemplate")
        made.dungeonSystem = system("DungeonCompletionAlertFrameTemplate")
        local function show(s, ...)
            local args = { n = select("#", ...), ... }
            local f
            T.secure(function() f = s:ShowAlert(unpack(args, 1, args.n)) end)
            return f
        end
        made.achievement = function(name) return show(made.achievementSystem, text(name)) end
        made.loot = function(name, roll) return show(made.lootSystem, text(name), roll) end
        made.entitlement = function(name, long) return show(made.entitlementSystem, text(name), long) end
        made.dungeon = function(name, rewards) return show(made.dungeonSystem, text(name), rewards) end
        -- The cursor over a toast's reward i: its OnEnter runs (the
        -- tooltip, counted in made.tips) only if it takes the mouse and
        -- can be seen. Returns true when a tooltip showed.
        made.hoverReward = function(f, i)
            local r = f.RewardFrames and f.RewardFrames[i]
            if not (r and r:IsVisible() and r:IsMouseEnabled()) then return false end
            T.secure(function() r.scripts.OnEnter(r) end)
            return true
        end
        made.hideToast = function(f) T.secure(function() f.queue:Release(f) end) end

        return made
    end
end
