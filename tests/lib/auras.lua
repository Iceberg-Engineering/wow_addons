-- A mock of the game's player buff and debuff frames, for the buffs and
-- debuffs skin (roadmap 2.9). Load it after tests/lib/wow.lua:
--
--   local T = dofile("tests/lib/wow.lua")
--   dofile("tests/lib/auras.lua")(T)
--   T.installAuras(opts)
--
-- Built from Gethe/wow-ui-source, branch forever (WoW Forever, 12.x;
-- live's is the same in every part used here), 2026-11-24:
-- Blizzard_BuffFrame/BuffFrame.xml, BuffFrameTemplates.xml and
-- BuffFrame.lua, and Blizzard_EditMode/Shared/EditModeSystemTemplates.
--
-- BuffFrame and DebuffFrame (BaseAuraFrameTemplate: an
--   AuraFrameEditModeTemplate, so an Edit Mode system, parent UIParent,
--   strata LOW; DebuffFrame anchored under BuffFrame): AuraContainer (a
--   child frame, AuraContainerTemplate); auraFrames, the buttons
--   AuraFrame_OnLoad makes all at once (32 for buffs, BUFF_MAX_DISPLAY;
--   16 for debuffs), followed on the debuff frame by its six private aura
--   anchors (BuffFramePrivateAuraAnchorTemplate, isAuraAnchor = true,
--   also in PrivateAuraAnchors); BuffFrame's CollapseAndExpandButton and
--   ConsolidatedBuffs (its own icon coordinates, set at load). Methods as
--   the mixins give them (copied onto the frame): Update, UpdateAuras,
--   UpdateAuraButtons (AuraFrameEditModeMixin: TryEditModeUpdateAuraButtons
--   first), TryEditModeUpdateAuraButtons (in Edit Mode, once: example
--   icons whose Duration gets DEFAULT_AURA_DURATION_FONT, GameFontNormal-
--   Small, and a time), SetIsEditing, IsEditing, UpdateShownState. Its
--   OnHide is EditModeSystemMixin:OnSystemHide (a game script).
-- Each aura button (AuraButtonTemplate, a plain Button, hidden): Icon
--   (BACKGROUND, 30 x 30), Duration (GameFontNormalSmall, hidden), Count
--   (NumberFontNormal), Symbol (TextStatusBarText), DebuffBorder and
--   TempEnchantBorder (OVERLAY); AuraButtonMixin's methods copied onto it
--   (Update, UpdateAuraType, UpdateExpirationTime, UpdateDuration,
--   OnUpdate, OnClick, GetFilter); OnClick a game script: right-click on a
--   buff calls CancelUnitBuff("player", index, "HELPFUL"), on a weapon
--   enchant its OnCancel. Update sets the icon's file, the count's text
--   and the borders; UpdateExpirationTime starts the button's OnUpdate
--   while the aura has a duration. OnUpdate (T.auras.tick) works out the
--   time left and calls securecall(self.UpdateDuration, self, timeLeft),
--   which writes it with SecondsToTimeAbbrev ("5 m") and colours it.
--
-- All of it the game's own code changes, inside T.secure. T.auras:
-- frames, keys, buff (BuffFrame), debuff (DebuffFrame), buttons(frame)
-- (its aura buttons, not the anchors), set(buffs, debuffs) (each a list
-- of { icon, count, duration (0: none), left (seconds), dispel, enchant };
-- the game's UNIT_AURA update), tick(elapsed) (every shown button's
-- OnUpdate), editMode(on) (W.editModeActive, the frames' SetIsEditing,
-- then EventRegistry's EditMode.Enter or .Exit), cancelled (CancelUnitBuff
-- calls), fontObjectSets (the zhTW OnUpdate's SetFontObject calls).
-- opts.zhTW: the zhTW globals, so each OnUpdate gives Duration a font
-- object (BuffFrame.lua:1275-1284).
-- T.world.aurasSecret: the time left the game hands UpdateDuration is a
-- secret (WoW Forever in combat).
return function(T)
    local newObject, Secret = T.newObject, T.Secret
    local QUESTION = "Interface\\ICONS\\INV_Misc_QuestionMark.blp"

    function T.installAuras(opts)
        opts = opts or {}
        local W = T.world
        local made = { frames = {}, keys = {}, cancelled = {}, fontObjectSets = 0 }
        T.auras = made
        local kit = T.mockKit(made)
        local game, sealed = kit.game, kit.sealed
        for _, name in ipairs({ "GameFontNormalSmall", "GameFontHighlightSmall2", "NumberFontNormal", "TextStatusBarText" }) do
            kit.fontObject(name)
        end
        _G.BUFF_MAX_DISPLAY, _G.DEBUFF_MAX_DISPLAY = 32, 16
        _G.DEFAULT_AURA_DURATION_FONT = "GameFontNormalSmall"
        _G.BUFF_DURATION_WARNING_TIME = 90
        _G.DAY_ONELETTER_ABBR, _G.HOUR_ONELETTER_ABBR = "%d d", "%d h"
        _G.MINUTE_ONELETTER_ABBR, _G.SECOND_ONELETTER_ABBR = "%d m", "%d s"
        _G.PlayerFrame = _G.PlayerFrame or { unit = "player" }
        -- zhTW (Blizzard_FrameXMLUtil/Localization.lua): the time left
        -- between an hour and a day takes a smaller font object, set by
        -- the button's OnUpdate on every frame.
        if opts.zhTW then
            _G.SMALLER_AURA_DURATION_FONT_MIN_THRESHOLD = 60 * 60
            _G.SMALLER_AURA_DURATION_FONT_MAX_THRESHOLD = 24 * 60 * 60
            _G.SMALLER_AURA_DURATION_FONT = "GameFontHighlightSmall2"
            _G.SMALLER_AURA_DURATION_OFFSET_Y = -2
        else
            _G.SMALLER_AURA_DURATION_FONT_MIN_THRESHOLD = nil
        end
        -- EditModeManagerFrameMixin:IsEditModeActive (its editModeActive,
        -- set first by EnterEditMode and cleared first by ExitEditMode).
        T.cstate(_G.EditModeManagerFrame, "IsEditModeActive", function() return W.editModeActive == true end)
        -- Blizzard_SharedXML/TimeUtil.lua
        _G.SecondsToTimeAbbrev = function(seconds)
            if seconds >= 86400 * 1.5 then return _G.DAY_ONELETTER_ABBR, math.ceil(seconds / 86400) end
            if seconds >= 3600 * 1.5 then return _G.HOUR_ONELETTER_ABBR, math.ceil(seconds / 3600) end
            if seconds >= 60 * 1.5 then return _G.MINUTE_ONELETTER_ABBR, math.ceil(seconds / 60) end
            return _G.SECOND_ONELETTER_ABBR, seconds
        end
        _G.securecall = function(fn, ...) return fn(...) end
        _G.CancelUnitBuff = function(unit, index, filter)
            made.cancelled[#made.cancelled + 1] = unit .. ":" .. index .. ":" .. tostring(filter)
            if W.combat and not T.isSecure() then W.secureCalls[#W.secureCalls + 1] = "CancelUnitBuff" end
        end

        local function text(parent, object, layer)
            local fs = game(newObject("FontString", nil, parent))
            fs.layer = layer
            fs:SetFontObject(_G[object])
            return sealed(fs)
        end
        local function texture(parent, layer, file)
            local t = game(newObject("Texture", nil, parent))
            t.layer = layer
            if file then t.texture = file end
            return sealed(t)
        end

        -----------------------------------------------------------------
        -- AuraButtonMixin
        -----------------------------------------------------------------
        local Button = {}
        function Button:UpdateAuraType(auraType)
            self.auraType = auraType
            self.Symbol:Hide()
            if auraType == "Buff" then
                self.DebuffBorder:Hide()
                self.TempEnchantBorder:Hide()
            elseif auraType == "Debuff" then
                self.DebuffBorder.atlas = "ui-debuff-border-default-noicon"
                self.DebuffBorder:Show()
                self.TempEnchantBorder:Hide()
            elseif auraType == "TempEnchant" then
                self.DebuffBorder:Hide()
                self.TempEnchantBorder:Show()
            end
        end
        function Button:GetFilter()
            if self.isExample then return nil end
            if self.auraType == "Buff" or self.auraType == "TempEnchant" then return "HELPFUL" end
            if self.auraType == "Debuff" then return "HARMFUL" end
        end
        function Button:UpdateExpirationTime(info)
            if self.isExample then return end
            if info.expirationTime and info.expirationTime > 0 then
                self.Duration:SetShown(true) -- the buffDurations CVar, on by default
                self.timeLeft = info.expirationTime - W.now
                self:SetScript("OnUpdate", self.OnUpdate)
            else
                self.Duration:Hide()
                self:SetScript("OnUpdate", nil)
                self.timeLeft = nil
                self:SetAlpha(1)
            end
        end
        function Button:Update(info)
            if self.isExample then return end
            self:UpdateAuraType(info.auraType)
            self.buttonInfo = info
            self.unit = _G.PlayerFrame.unit
            if self:GetFilter() == "HARMFUL" then
                self.DebuffBorder.atlas = "ui-debuff-border-" .. (info.debuffType or "none") .. "-noicon"
                if info.debuffType then
                    self.Symbol:SetText(info.debuffType:sub(1, 1))
                    self.Symbol:Show()
                end
            end
            self:UpdateExpirationTime(info)
            self.Icon:SetTexture(info.texture)
            if info.count > 1 then
                self.Count:SetText(info.count)
                self.Count:Show()
            else
                self.Count:Hide()
            end
        end
        function Button:UpdateDuration(timeLeft)
            if self.isExample then return end
            local show = timeLeft ~= nil
            self.Duration:SetShown(show)
            if show then
                if Secret.is(timeLeft) then
                    -- The game's code may use it; addon code may only show it.
                    self.Duration:SetText(timeLeft)
                    return
                end
                self.Duration:SetFormattedText(_G.SecondsToTimeAbbrev(timeLeft))
                if timeLeft < _G.BUFF_DURATION_WARNING_TIME then
                    self.Duration:SetVertexColor(1, 1, 1)
                else
                    self.Duration:SetVertexColor(1, 0.82, 0)
                end
            end
        end
        function Button:OnUpdate()
            if self.isExample or not self.buttonInfo then return end
            local left = math.max((self.buttonInfo.expirationTime or 0) - W.now, 0)
            self.timeLeft = left
            _G.securecall(self.UpdateDuration, self, Secret.maybe(W.aurasSecret, left))
            -- BuffFrame.lua:1275-1284 (forever): zhTW only, every frame.
            if _G.SMALLER_AURA_DURATION_FONT_MIN_THRESHOLD then
                made.fontObjectSets = made.fontObjectSets + 1
                local above = left > _G.SMALLER_AURA_DURATION_FONT_MIN_THRESHOLD
                local below = not _G.SMALLER_AURA_DURATION_FONT_MAX_THRESHOLD or left < _G.SMALLER_AURA_DURATION_FONT_MAX_THRESHOLD
                if above and below then
                    self.Duration:SetFontObject(_G[_G.SMALLER_AURA_DURATION_FONT])
                    self.Duration:SetPoint("TOP", self, "BOTTOM", 0, _G.SMALLER_AURA_DURATION_OFFSET_Y)
                else
                    self.Duration:SetFontObject(_G[_G.DEFAULT_AURA_DURATION_FONT])
                    self.Duration:SetPoint("TOP", self, "BOTTOM")
                end
            end
        end
        function Button:OnClick(mouse)
            if self.isExample then return end
            if self.auraType == "Buff" and mouse == "RightButton" then
                _G.CancelUnitBuff(_G.PlayerFrame.unit, self.buttonInfo.index, self:GetFilter())
            elseif self.auraType == "TempEnchant" and mouse == "RightButton" and self.buttonInfo.OnCancel then
                self.buttonInfo.OnCancel()
            end
        end

        local function auraButton(container)
            local b = game(newObject("Button", nil, container))
            b.shown = false
            b.width, b.height = 30, 40
            b.buttonContext = "ButtonContext_AuraButton"
            b.Icon = texture(b, "BACKGROUND", QUESTION)
            b.Icon.width, b.Icon.height = 30, 30
            b.Duration = text(b, "GameFontNormalSmall", "BACKGROUND")
            b.Duration.shown = false
            b.DebuffBorder = texture(b, "OVERLAY")
            b.TempEnchantBorder = texture(b, "OVERLAY", "Interface\\Buttons\\UI-TempEnchant-Border")
            b.Symbol = text(b, "TextStatusBarText", "OVERLAY")
            b.Count = text(b, "NumberFontNormal", "OVERLAY")
            _G.Mixin(b, Button)
            T.gameScript(b, "OnClick", b.OnClick)
            -- OnLoad
            b:UpdateAuraType(nil)
            return sealed(b)
        end

        -----------------------------------------------------------------
        -- BuffFrame and DebuffFrame
        -----------------------------------------------------------------
        local Aura = {}
        function Aura:IsEditing() return self.isInEditMode end
        function Aura:SetIsEditing(on)
            if self.isInEditMode ~= on then
                self.isInEditMode = on
                self:Update()
            end
        end
        function Aura:Update()
            self:UpdateAuras()
            self:UpdateAuraButtons()
        end
        function Aura:UpdateAuras()
            self.auraInfo = {}
            for i, a in ipairs(self.source or {}) do
                self.auraInfo[i] = {
                    auraType = a.enchant and "TempEnchant" or self.exampleAuraType, index = i,
                    texture = a.icon or 136000 + i, count = a.count or 0, debuffType = a.dispel,
                    expirationTime = (a.duration or 0) > 0 and W.now + (a.left or a.duration) or 0,
                    OnCancel = a.enchant and function() made.cancelled[#made.cancelled + 1] = "enchant:" .. i end or nil,
                }
            end
        end
        function Aura:TryEditModeUpdateAuraButtons()
            if self:IsEditing() then
                if not self.hasInitializedForEditMode then
                    for index, b in ipairs(self.auraFrames) do
                        if b.isAuraAnchor then
                            b:Hide()
                        else
                            b.isExample = true
                            b:UpdateAuraType(self.exampleAuraType)
                            b.Duration:SetFontObject(_G[_G.DEFAULT_AURA_DURATION_FONT])
                            b.Duration:SetFormattedText(_G.SecondsToTimeAbbrev(index * 60))
                            b.Duration:Show()
                            b.Icon:SetTexture(135000 + index)
                            b:Show()
                        end
                    end
                    self.hasInitializedForEditMode = true
                end
            else
                if self.hasInitializedForEditMode then
                    for _, b in ipairs(self.PrivateAuraAnchors or {}) do b:Show() end
                end
                self.hasInitializedForEditMode = false
            end
            return self.hasInitializedForEditMode
        end
        function Aura:UpdateAuraButtons()
            if self:TryEditModeUpdateAuraButtons() then return end
            local nextIndex = 1
            for _, b in ipairs(self.auraFrames) do
                if not b.isAuraAnchor then
                    b.isExample = false
                    local info = self.auraInfo and self.auraInfo[nextIndex]
                    nextIndex = nextIndex + 1
                    b:SetShown(info ~= nil)
                    if info then b:Update(info) end
                end
            end
        end

        local function auraFrame(name, kind, count, anchors)
            local f = game(newObject("Frame", name, UIParent))
            f.strata = "LOW"
            f.system = 3 -- Enum.EditModeSystem.AuraFrame
            f.exampleAuraType = kind
            f.maxAuras = count
            f.isInEditMode = false -- nil in the game until Edit Mode; a key here so its writes aren't counted as Fathom's
            f.hasInitializedForEditMode = false
            f.AuraContainer = game(newObject("Frame", nil, f))
            sealed(f.AuraContainer)
            f.auraFrames = {}
            for i = 1, count do f.auraFrames[i] = auraButton(f.AuraContainer) end
            if anchors then
                f.PrivateAuraAnchors = {}
                for i = 1, anchors do
                    local a = game(newObject("Frame", nil, f))
                    a.isAuraAnchor = true
                    a.auraIndex = i
                    f.PrivateAuraAnchors[i] = sealed(a)
                    f.auraFrames[#f.auraFrames + 1] = a
                end
            end
            _G.Mixin(f, Aura)
            -- EditModeSystemMixin:OnSystemHide.
            T.gameScript(f, "OnHide", function(self)
                if self.isSelected then self.isSelected = false end
            end)
            return f
        end
        local buff = auraFrame("BuffFrame", "Buff", 32)
        buff.points = { { "TOPRIGHT", UIParent, "TOPRIGHT", -205, -13 } }
        buff.CollapseAndExpandButton = sealed(game(newObject("CheckButton", nil, buff)))
        local cons = game(newObject("Button", nil, buff))
        cons.Icon = texture(cons, "BACKGROUND", "Interface\\Buttons\\BuffConsolidation")
        cons.Icon:SetTexCoord(0.109375, 0.390625, 0.21875, 0.78125)
        cons.Count = text(cons, "NumberFontNormal", "OVERLAY")
        cons.shown = false
        buff.ConsolidatedBuffs = sealed(cons)
        local debuff = auraFrame("DebuffFrame", "Debuff", 16, 6)
        debuff.points = { { "TOPRIGHT", buff, "BOTTOMRIGHT", -13, -5 } }
        sealed(buff)
        sealed(debuff)
        made.buff, made.debuff = buff, debuff
        -- The mixin's own fields it writes at run time.
        for _, f in ipairs({ buff, debuff }) do
            made.keys[f].auraInfo, made.keys[f].source = true, true
            for _, b in ipairs(f.auraFrames) do
                local k = made.keys[b]
                for _, key in ipairs({ "auraType", "buttonInfo", "unit", "timeLeft", "isExample" }) do k[key] = true end
            end
        end

        function made.buttons(f)
            local out = {}
            for _, b in ipairs(f.auraFrames) do
                if not b.isAuraAnchor then out[#out + 1] = b end
            end
            return out
        end
        -- The game's UNIT_AURA update, for the player.
        function made.set(buffs, debuffs)
            T.secure(function()
                if buffs then buff.source = buffs; buff:Update() end
                if debuffs then debuff.source = debuffs; debuff:Update() end
            end)
        end
        -- Every shown button's OnUpdate, after elapsed seconds.
        function made.tick(elapsed)
            W.now = W.now + (elapsed or 0)
            T.secure(function()
                for _, f in ipairs({ buff, debuff }) do
                    for _, b in ipairs(made.buttons(f)) do
                        local fn = b.scripts.OnUpdate
                        if fn and b:IsShown() then fn(b, elapsed or 0) end
                    end
                end
            end)
        end
        -- EditModeManagerFrameMixin:EnterEditMode and ExitEditMode: the
        -- flag first, the systems, then EventRegistry's "EditMode.Enter"
        -- or "EditMode.Exit" last.
        function made.editMode(on)
            T.secure(function()
                W.editModeActive = on
                buff:SetIsEditing(on)
                debuff:SetIsEditing(on)
            end)
            _G.EventRegistry:TriggerEvent(on and "EditMode.Enter" or "EditMode.Exit")
        end
        return made
    end
end
