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
--   cleared and its points cleared; its font is left as it was.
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
-- hideToast(toast) (the toast hides and goes back to its pool), toasts
-- (every toast made). Game code runs inside T.secure.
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
        local function game(f)
            made.frames[#made.frames + 1] = f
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
            end
            return f
        end
        local function sealed(f)
            local keys = {}
            for k in pairs(f) do keys[k] = true end
            made.keys[f] = keys
            return f
        end
        local function fontObject(name, size, colour)
            local f = _G[name]
            if type(f) == "table" then return f end
            f = game(newObject("Font", name))
            f.font = { GAME_FONT, size, "" }
            f.textColor = colour or { 1, 0.82, 0, 1 }
            return sealed(f)
        end
        fontObject("GameFontNormalLarge", 16)
        fontObject("ErrorFont", 16)
        fontObject("GameFontNormalHuge", 20)
        fontObject("GameFontNormal", 12)
        fontObject("GameFontHighlight", 12, { 1, 1, 1, 1 })
        fontObject("GameFontBlackTiny", 10, { 0, 0, 0, 1 })
        fontObject("GameFontNormalMed3", 14)
        fontObject("GameFontGreen", 12, { 0.1, 1, 0.1, 1 })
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
            rw.ClearMessages = function(self)
                while active[1] do release(active[1]) end
                self:Hide()
                layout(self)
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

        -----------------------------------------------------------------
        -- Alert toasts
        -----------------------------------------------------------------
        local container = frame("Frame", UIParent, "AlertFrame")
        container.alertFrameSubSystems = {}
        made.container = sealed(container)
        -- The fields the game gives a toast at set up.
        local TOAST_KEYS = { "queue", "id", "hyperlink", "type", "payloadID" }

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
        function setups.EntitlementDeliveredAlertFrameTemplate(f, name, long)
            f.Icon:SetTexture(1000)
            f.Title:SetFontObject(_G.GameFontNormalLarge)
            f.Title:SetText(name)
            f.type, f.payloadID = 1, 2
            if long then f.Title:SetFontObject(_G.GameFontNormal) end
        end

        _G.AlertFrame_ShowNewAlert = function(f)
            f:Show()
            -- AlertFrame_PlayAnimations: animIn, glow and shine.
            if f.glow then f.glow:Show() end
            if f.shine then f.shine:Show() end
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
                    sealed(f)
                    for _, k in ipairs(TOAST_KEYS) do made.keys[f][k] = true end
                    f.queue = self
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
                -- Pool_HideAndClearAnchors
                f:Hide()
                f:ClearAllPoints()
                for i, a in ipairs(pool.active) do if a == f then table.remove(pool.active, i) break end end
                pool.free[#pool.free + 1] = f
            end
            return s
        end
        made.achievementSystem = system("AchievementAlertFrameTemplate")
        made.lootSystem = system("LootWonAlertFrameTemplate")
        made.entitlementSystem = system("EntitlementDeliveredAlertFrameTemplate")
        local function show(s, ...)
            local args = { n = select("#", ...), ... }
            local f
            T.secure(function() f = s:ShowAlert(unpack(args, 1, args.n)) end)
            return f
        end
        made.achievement = function(name) return show(made.achievementSystem, text(name)) end
        made.loot = function(name, roll) return show(made.lootSystem, text(name), roll) end
        made.entitlement = function(name, long) return show(made.entitlementSystem, text(name), long) end
        made.hideToast = function(f) T.secure(function() f.queue:Release(f) end) end

        return made
    end
end
