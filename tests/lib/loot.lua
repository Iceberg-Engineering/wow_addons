-- A mock of the game's loot window, group loot roll frames and bonus roll
-- prompt, for the loot skin (roadmap 4.10). Load it after tests/lib/wow.lua:
--
--   local T = dofile("tests/lib/wow.lua")
--   dofile("tests/lib/loot.lua")(T)
--   T.installLoot(opts)
--
-- Built from the live UI source (Gethe/wow-ui-source, branches live and
-- forever, 2026-11-24): Blizzard_UIPanels_Game/Mainline/LootFrame.xml and
-- .lua, ScrollingFlatPanel.xml and .lua, GroupLootFrame.xml and .lua (both
-- branches), Blizzard_SharedXML/Mainline/SharedUIPanelTemplates.xml
-- (DefaultPanelBaseTemplate, DefaultPanelFlatTemplate,
-- FlatPanelBackgroundTemplate) and Blizzard_SharedXML/Shared/Scroll/
-- ScrollBox.lua and ScrollBoxListView.lua.
--
-- LootFrame (ScrollingFlatPanelTemplate, HIGH strata, hidden at load):
--   NineSlice (a frame), Bg (FlatPanelBackgroundTemplate, a frame at level
--   0 with four BACKGROUND textures), TitleContainer.TitleText (following
--   the shared GameFontNormal, "Items"), ClosePanelButton, ScrollBox (a
--   WowScrollBoxList whose methods the mixin copied onto it) with its
--   ScrollTarget, and ScrollBar. Open() (LOOT_OPENED) builds a data
--   provider of { slotIndex, group, quality } (quality from
--   GetLootSlotInfo, Common when nil) and gives it to the scroll box, then
--   shows the window; Hide runs OnHide, which removes the data provider.
-- The scroll box: SetDataProvider, RemoveDataProvider and scrolling all
--   call self:Update() (ScrollBoxListMixin:Update), which releases the
--   elements no longer in view (Hide, accessors taken away, back to their
--   template's pool), acquires the ones now in view (from the pool, or a
--   new frame from the template; the view's AssignAccessors gives each a
--   GetElementData closure; Show), then runs the initialisers (the
--   element's Init, and the Item's OnClick script set again), all inside
--   Update. Five elements fit in view.
-- An empty slot ({ none = true }, Enum.LootSlotType.None) gets a
--   LootFrameBaseElementTemplate element: a size, no art, no initialiser.
-- A loot element (LootFrameItemElementTemplate, or
--   LootFrameMoneyElementTemplate for money): NameFrame (BACKGROUND, atlas
--   looting_itemcard_bg), BorderFrame (BORDER, looting_itemcard_stroke_
--   normal), IconQuestTexture, HighlightNameFrame (alpha 0.7, hidden) and
--   PushedNameFrame (hidden), Text (GameFontNormal), and for items
--   QualityStripe (looting_raritytag_frame) and QualityText
--   (GameFontWhiteTiny2); Item, the item button (useParentLevel, with
--   icon, Count and IconBorder), whose OnClick calls LootSlot. Init
--   (LootFrameElementMixin:Init, copied onto the frame) tints Text and
--   NameFrame in the quality colour, sets the icon and count and plays
--   ShowAnim (alpha to 1). LOOT_SLOT_CLEARED hides the element, or with
--   auto loot plays SlideOutRightAnim (alpha to 0; on WoW Forever the
--   element is then hidden by the animation's OnFinished).
--
-- GroupLootFrame1 to GroupLootFrame4 (GroupLootFrameTemplate, DIALOG, at
--   frame level 1: the template sets none, so they take UIParent's child
--   level, and OnShow puts the Timer at 0):
--   Background and Border (LootToast textures), Name (GameFontNormal),
--   IconFrame (Icon, Count, Border atlas), NeedButton, PassButton,
--   GreedButton and TransmogButton (LootRollButtonTemplate: OnClick calls
--   RollOnLoot(parent.rollID, id); on WoW Forever they sit in a
--   LootButtonContainer), Timer (a StatusBar with a black Background and
--   the skills bar file, yellow) and NeedRollAnim. OnShow is the XML's
--   captured GroupLootFrame_OnShow: it reads GetLootRollItemInfo, sets the
--   icon, its quality border atlas, the name and its quality tint, enables
--   or greys the buttons (alpha 0.35, desaturated), shows transmog or
--   greed, and puts the Timer one level below the frame.
-- GroupLootContainer and the globals GroupLootContainer_AddRoll,
--   _OpenNewFrame, _AddFrame (which ends with frame:Show()), _RemoveFrame
--   and _Update, called by name as in the source.
-- BonusRollFrame (BonusRollFrameTemplate, level 5): Background,
--   LootSpinnerBG, IconBorder, SpecIcon, SpecRing, WhiteFade (alpha 0),
--   RollingFrame (Label, LootSpinner, LootSpinnerFinal,
--   LootSpinnerFinalText at alpha 0, DieIcon at 0.5), PromptFrame (Icon,
--   EncounterJournalLinkButton, InfoFrame.Label and .Cost, Timer,
--   RollButton, PassButton), BlackBackgroundHoist.Background and
--   CurrentCountFrame.Text. OnShow puts the prompt's Timer one level below
--   the frame and the black backing one below that.
--
-- All of it the game's own code changes, inside T.secure. T.loot: frames
-- (every frame and region the game made), keys[f] (the fields the game
-- gave each one), window, box, elements (every element made, in order),
-- rollFrames, bonus, slots (what GetLootSlotInfo reports: { name,
-- quality, count, money }), looted (LootSlot calls), rolled (RollOnLoot
-- calls), open(slots), close(), scroll(offset), shownElements(),
-- elementFor(slot), lootSlot(slot), clearSlot(slot, auto),
-- changeSlot(slot), startRoll(rollID, info), rollOn(rollID, button),
-- cancelRoll(rollID), cancelAll(), bonusRoll(), bonusDone().
-- T.world.lootSecret: the quality GetLootSlotInfo and GetLootRollItemInfo
-- report is a secret.
--
-- opts.forever: WoW Forever's layout (the roll buttons in a
-- LootButtonContainer; the slide-out animation hides the element).
-- opts.missing: template parts left out (listed at the end of
-- installLoot), as on a game type or patch without them.
-- opts.secureChild: a secure frame of another addon's parented inside the
-- loot window and the first roll frame, which makes them implicitly
-- protected (with T.implicitProtection).
return function(T)
    local newObject, Secret = T.newObject, T.Secret
    local GAME_FONT = "Fonts\\FRIZQT__.TTF"
    local TOAST = "Interface\\LootFrame\\LootToast"
    local SKILLS_BAR = "Interface\\PaperDollInfoFrame\\UI-Character-Skills-Bar"
    local QCOLOUR = {
        [0] = { 0.62, 0.62, 0.62 }, [1] = { 1, 1, 1 }, [2] = { 0.12, 1, 0 }, [3] = { 0, 0.44, 0.87 },
        [4] = { 0.64, 0.21, 0.93 }, [5] = { 1, 0.5, 0 },
    }
    local QNAME = { [0] = "gray", [1] = "white", [2] = "green", [3] = "blue", [4] = "purple", [5] = "orange" }
    local VISIBLE = 5

    function T.installLoot(opts)
        opts = opts or {}
        local W = T.world
        local made = { frames = {}, keys = {}, elements = {}, slots = {}, rolls = {}, looted = {}, rolled = {} }
        T.loot = made
        local function game(f)
            made.frames[#made.frames + 1] = f
            return f
        end
        local function sealed(f)
            local keys = made.keys[f] or {}
            for k in pairs(f) do keys[k] = true end
            made.keys[f] = keys
            return f
        end
        -- The game's own code writing a field (its own, allowed).
        local function set(f, k, v)
            f[k] = v
            made.keys[f] = made.keys[f] or {}
            made.keys[f][k] = true
        end
        local function fontObject(name, size, colour)
            local f = _G[name]
            if type(f) == "table" then return f end
            f = game(newObject("Font", name))
            f.font = { GAME_FONT, size, "" }
            f.textColor = colour or { 1, 0.82, 0, 1 }
            return sealed(f)
        end
        fontObject("GameFontNormal", 12)
        fontObject("GameFontHighlight", 12, { 1, 1, 1, 1 })
        fontObject("GameFontNormalLarge", 16)
        fontObject("GameFontWhiteTiny2", 9, { 1, 1, 1, 1 })
        fontObject("NumberFontNormal", 12, { 1, 1, 1, 1 })
        fontObject("Game32Font", 32, { 1, 1, 1, 1 })
        local function text(parent, object, name)
            local fs = game(newObject("FontString", name, parent))
            fs.layer = "ARTWORK"
            fs:SetFontObject(object)
            fs.textColor = { 1, 0.82, 0, 1 }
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
        local function frame(kind, parent, level, name)
            local f = game(newObject(kind, name, parent))
            f.level = level
            return f
        end
        local function bar(parent, level)
            local b = frame("StatusBar", parent, level)
            b.Background = texture(b, "BACKGROUND")
            b.Background:SetColorTexture(0, 0, 0)
            b:SetStatusBarTexture(SKILLS_BAR)
            b:SetStatusBarColor(1, 1, 0)
            b:SetMinMaxValues(0, 60000)
            b:SetValue(0)
            return sealed(b)
        end
        local function secure()
            local s = frame("Button", nil, 1)
            s.protected = true
            s.template = "SecureActionButtonTemplate"
            return sealed(s)
        end

        -- The game's quality as GetLootSlotInfo and GetLootRollItemInfo
        -- report it (a secret with W.lootSecret).
        local function reported(q)
            if q == nil then return nil end
            return Secret.maybe(W.lootSecret, q)
        end

        _G.GetLootSlotInfo = function(slot)
            local s = made.slots[slot]
            if not s then return nil end
            return s.icon or 134400, s.name, s.count or 1, nil, reported(s.quality), false, false, nil, true, s.money
        end
        _G.GetLootSlotLink = function(slot) return made.slots[slot] and ("|Hitem:" .. slot .. "|h") end
        _G.GetNumLootItems = function() return #made.slots end
        _G.LootSlot = function(slot) made.looted[#made.looted + 1] = slot end
        _G.GetLootRollItemInfo = function(rollID)
            local r = made.rolls[rollID]
            if not r then return nil end
            return r.icon or 134400, r.name, r.count or 1, reported(r.quality), true, r.canNeed ~= false,
                r.canGreed ~= false, false, 1, 1, 1, 0, r.canTransmog == true
        end
        _G.RollOnLoot = function(rollID, kind) made.rolled[#made.rolled + 1] = rollID .. ":" .. kind end
        _G.ConfirmLootRoll = function(rollID, kind) made.rolled[#made.rolled + 1] = "confirm " .. rollID .. ":" .. kind end

        -----------------------------------------------------------------
        -- LootFrame
        -----------------------------------------------------------------
        local lf = frame("Frame", UIParent, 10, "LootFrame")
        lf.shown = false
        lf.strata = "HIGH"
        lf.width, lf.height = 220, 290
        lf.points = { { "TOPLEFT", UIParent, "TOPLEFT", 20, -200 } }
        lf.panelMaxHeight, lf.panelWidth = 290, 220
        lf.NineSlice = sealed(frame("Frame", lf, 11))
        lf.Bg = frame("Frame", lf, 0, "LootFrameBg")
        for _, k in ipairs({ "BottomLeft", "BottomRight", "BottomEdge", "TopSection" }) do
            lf.Bg[k] = texture(lf.Bg, "BACKGROUND")
        end
        sealed(lf.Bg)
        lf.TitleContainer = frame("Frame", lf, 510)
        lf.TitleContainer.TitleText = text(lf.TitleContainer, _G.GameFontNormal, "LootFrameTitleText")
        lf.TitleContainer.TitleText:SetText("Items")
        sealed(lf.TitleContainer)
        lf.ClosePanelButton = sealed(frame("Button", lf, 11))
        local box = frame("Frame", lf, 11)
        box.ScrollTarget = sealed(frame("Frame", box, 12))
        lf.ScrollBox = box
        lf.ScrollBar = sealed(frame("Frame", lf, 11))
        if opts.secureChild then
            local s = secure()
            T.secure(function() s:SetParent(lf) end)
            made.secureChild = s
        end

        -- A loot element, from its template (pooled by the scroll box).
        local pools = { item = {}, money = {}, none = {} }
        local function newElement(kind)
            local e = frame("Frame", box.ScrollTarget, 13)
            e.width, e.height = 157, 46
            if kind == "none" then
                -- LootFrameBaseElementTemplate: a size, no art, no Init.
                e.template = "LootFrameBaseElementTemplate"
                e.GetSlotIndex = function(self) return self:GetElementData().slotIndex end
                sealed(e)
                made.elements[#made.elements + 1] = e
                return e
            end
            e.template = kind == "money" and "LootFrameMoneyElementTemplate" or "LootFrameItemElementTemplate"
            local item = frame("Button", e, 13) -- useParentLevel
            item.icon = texture(item, "BORDER")
            item.Count = text(item, _G.NumberFontNormal)
            item.IconBorder = texture(item, "OVERLAY", { atlas = "loottoast-itemborder-green" })
            sealed(item)
            e.Item = item
            e.NameFrame = texture(e, "BACKGROUND", { atlas = "looting_itemcard_bg" })
            e.BorderFrame = texture(e, "BORDER", { atlas = "looting_itemcard_stroke_normal" })
            e.IconQuestTexture = texture(e, "OVERLAY", { hidden = true })
            e.HighlightNameFrame = texture(e, "OVERLAY", { atlas = "looting_itemcard_stroke_clickstate", alpha = 0.7, hidden = true })
            e.PushedNameFrame = texture(e, "OVERLAY", { atlas = "looting_itemcard_stroke_clickstate", hidden = true })
            if kind == "item" then
                e.QualityStripe = texture(e, "BACKGROUND", { atlas = "looting_raritytag_frame" })
                e.QualityText = text(e, _G.GameFontWhiteTiny2)
            else
                e.ignoreColorOverrides = true
            end
            e.Text = text(e, _G.GameFontNormal)
            -- LootFrameElementMixin (copied onto the frame by Mixin).
            e.GetSlotIndex = function(self) return self:GetElementData().slotIndex end
            e.Init = function(self)
                local slot = self:GetSlotIndex()
                local icon, name, count, _, quality = GetLootSlotInfo(slot)
                self.Text:SetText(name)
                local q = Secret.reveal(quality) or 1
                local c = QCOLOUR[q] or QCOLOUR[1]
                self.Text:SetVertexColor(c[1], c[2], c[3])
                self.NameFrame:SetVertexColor(c[1], c[2], c[3])
                self.Item.IconBorder:SetAtlas("loottoast-itemborder-" .. (QNAME[q] or "white"))
                self.Item.icon:SetTexture(icon)
                if count > 1 then
                    self.Item.Count:SetText(count)
                    self.Item.Count:Show()
                else
                    self.Item.Count:Hide()
                end
                self.Item:Enable()
                self:SetAlpha(1) -- ShowAnim (setToFinalAlpha)
                if self.QualityText then self.QualityText:SetText("Quality " .. q) end
            end
            -- LootFrameElementMixin:OnLoad: the Item's own scripts.
            item.scripts.OnEnter = function() e.HighlightNameFrame:Show() end
            item.scripts.OnLeave = function() e.HighlightNameFrame:Hide() end
            item.scripts.OnMouseDown = function() e.PushedNameFrame:Show() end
            item.scripts.OnMouseUp = function() e.PushedNameFrame:Hide() end
            sealed(e)
            made.elements[#made.elements + 1] = e
            return e
        end

        -- ScrollBoxListView: acquire, release, initialise.
        box.frames = {}
        box.offset = 0
        local function frameFor(data)
            for _, fr in ipairs(box.frames) do
                if fr.GetElementData and fr:GetElementData() == data then return fr end
            end
        end
        local function release(fr)
            fr:Hide()
            for i, x in ipairs(box.frames) do
                if x == fr then table.remove(box.frames, i) break end
            end
            set(fr, "GetElementData", nil) -- UnassignAccessors
            local pool = pools[fr.template == "LootFrameMoneyElementTemplate" and "money"
                or fr.template == "LootFrameBaseElementTemplate" and "none" or "item"]
            pool[#pool + 1] = fr
        end
        local function acquire(data, index)
            local s = made.slots[data.slotIndex]
            local kind = s.money and "money" or s.none and "none" or "item"
            local fr = table.remove(pools[kind]) or newElement(kind)
            box.frames[#box.frames + 1] = fr
            set(fr, "GetElementData", function() return data end) -- AssignAccessors
            fr:ClearAllPoints()
            fr:SetPoint("TOPLEFT", box.ScrollTarget, "TOPLEFT", 6, -6 - 48 * (index - box.offset - 1))
            fr:SetFrameLevel(13)
            fr:Show()
            return fr
        end
        -- ScrollBoxListMixin:Update, the method copied onto the scroll box.
        box.Update = function(self)
            T.secure(function()
                local dp = self.dataProvider
                local first, last = self.offset + 1, dp and math.min(#dp, self.offset + VISIBLE) or 0
                for i = #self.frames, 1, -1 do
                    local fr = self.frames[i]
                    local d = fr:GetElementData()
                    local keep = false
                    for n = first, last do if dp[n] == d then keep = true end end
                    if not keep then release(fr) end
                end
                local inits = {}
                for n = first, last do
                    if not frameFor(dp[n]) then inits[#inits + 1] = acquire(dp[n], n) end
                end
                -- InvokeInitializers: the LootFrame's initializer.
                for _, fr in ipairs(inits) do
                    if fr.Init then fr:Init() end
                    if fr.Item then fr.Item.scripts.OnClick = function()
                        if not IsModifiedClick or not IsModifiedClick() then LootSlot(fr:GetSlotIndex()) end
                    end end
                end
            end)
        end
        box.SetDataProvider = function(self, dp)
            set(self, "dataProvider", dp)
            self.offset = 0
            self:Update()
        end
        box.RemoveDataProvider = function(self)
            set(self, "dataProvider", nil)
            self:Update()
        end
        box.FullUpdate = function(self) self:Update() end

        -- LootFrameMixin
        lf.Open = function(self)
            local dp = {}
            for slot = 1, GetNumLootItems() do
                local _, _, _, _, quality, _, _, _, _, isCoin = GetLootSlotInfo(slot)
                dp[#dp + 1] = { slotIndex = slot, group = isCoin and 1 or 0, quality = quality or 1 }
            end
            self.ScrollBox:SetDataProvider(dp)
            self:Show()
            set(self, "isOpen", true)
            self:SetAlpha(1) -- ShowAnim, reversed
        end
        lf.scripts.OnHide = function(self)
            self.ScrollBox:RemoveDataProvider()
        end
        sealed(box)
        sealed(lf)
        made.window, made.box = lf, box

        made.open = function(slots)
            made.slots = slots
            T.secure(function() lf:Open() end)
        end
        made.close = function()
            T.secure(function()
                set(lf, "isOpen", false)
                lf:Hide()
            end)
        end
        made.scroll = function(offset)
            T.secure(function()
                box.offset = offset
                box:Update()
            end)
        end
        made.shownElements = function()
            local out = {}
            for _, fr in ipairs(box.frames) do if fr:IsShown() then out[#out + 1] = fr end end
            return out
        end
        made.elementFor = function(slot)
            for _, fr in ipairs(box.frames) do
                if fr.GetElementData and fr:GetElementData().slotIndex == slot then return fr end
            end
        end
        -- A click on the item: LootSlot, then the game clears the slot.
        made.lootSlot = function(slot, auto)
            local fr = made.elementFor(slot)
            T.secure(function() fr.Item:Click() end)
            made.clearSlot(slot, auto)
        end
        -- LOOT_SLOT_CLEARED
        made.clearSlot = function(slot, auto)
            local fr = made.elementFor(slot)
            T.secure(function()
                if auto then
                    fr:SetAlpha(0) -- SlideOutRightAnim (setToFinalAlpha)
                    if opts.forever then fr:Hide() end -- its OnFinished on Forever
                else
                    fr:Hide()
                end
            end)
        end
        -- LOOT_SLOT_CHANGED
        made.changeSlot = function(slot)
            local fr = made.elementFor(slot)
            T.secure(function() fr:Init() end)
        end

        -----------------------------------------------------------------
        -- Group loot
        -----------------------------------------------------------------
        local container = frame("Frame", UIParent, 5, "GroupLootContainer")
        container.shown = false
        container.rollFrames, container.waitingRolls, container.maxIndex, container.reservedSize = {}, {}, 0, 100
        sealed(container)

        local function enable(b)
            b:Enable()
            b:SetAlpha(1)
            b:GetNormalTexture():SetDesaturated(false)
        end
        local function disable(b)
            b:Disable()
            b:SetAlpha(0.35)
            b:GetNormalTexture():SetDesaturated(true)
        end
        local function buttonsOf(f) return f.LootButtonContainer or f end
        -- GroupLootFrame_OnShow, captured by the template's OnShow.
        local function onShow(self)
            local icon, name, count, quality, _, canNeed, canGreed, _, _, _, _, _, canTransmog = GetLootRollItemInfo(self.rollID)
            if name == nil then
                _G.GroupLootContainer_RemoveFrame(container, self)
                return
            end
            local q = Secret.reveal(quality)
            self.IconFrame.Icon:SetTexture(icon)
            self.IconFrame.Border:SetAtlas("loottoast-itemborder-" .. (QNAME[q] or "green"))
            self.Name:SetText(name)
            local c = QCOLOUR[q]
            if c then
                self.Name:SetVertexColor(c[1], c[2], c[3])
                self.Border:SetVertexColor(c[1], c[2], c[3])
            end
            if count > 1 then self.IconFrame.Count:SetText(count) self.IconFrame.Count:Show() else self.IconFrame.Count:Hide() end
            local h = buttonsOf(self)
            if canNeed then enable(h.NeedButton) else disable(h.NeedButton) end
            if canTransmog then
                h.TransmogButton:Show()
                h.GreedButton:Hide()
            else
                h.TransmogButton:Hide()
                h.GreedButton:Show()
                if canGreed then enable(h.GreedButton) else disable(h.GreedButton) end
            end
            self.Timer:SetFrameLevel(self:GetFrameLevel() - 1)
        end
        _G.GroupLootFrame_OnShow = onShow
        local BUTTONS = { { "NeedButton", 1, "need" }, { "PassButton", 0, "pass" }, { "GreedButton", 2, "greed" }, { "TransmogButton", 4, "transmog" } }
        made.rollFrames = {}
        for i = 1, 4 do
            local f = frame("Frame", UIParent, 1, "GroupLootFrame" .. i) -- no frameLevel in the template: UIParent's child level
            f.shown = false
            f.strata = "DIALOG"
            f.width, f.height = 277, 67
            f.id = i
            f.Background = texture(f, "BACKGROUND", { file = TOAST })
            f.Border = texture(f, "BORDER", { file = TOAST })
            f.Name = text(f, _G.GameFontNormal)
            f.Name:SetText("Item Name")
            f.IconFrame = frame("Button", f, 2)
            f.IconFrame.Icon = texture(f.IconFrame, "ARTWORK")
            f.IconFrame.Count = text(f.IconFrame, _G.NumberFontNormal)
            f.IconFrame.Border = texture(f.IconFrame, "OVERLAY", { atlas = "loottoast-itemborder-green" })
            f.IconFrame.hasItem = 1
            sealed(f.IconFrame)
            local holder = f
            if opts.forever then
                f.LootButtonContainer = frame("Frame", f, 1) -- useParentLevel
                holder = f.LootButtonContainer
            end
            f.LootButtons = {}
            for _, spec in ipairs(BUTTONS) do
                local b = frame("Button", holder, 2)
                b:SetID(spec[2])
                b.tooltipText = spec[3]
                b.normal = texture(b, "ARTWORK", { atlas = "lootroll-toast-icon-" .. spec[3] .. "-up" })
                b.GetNormalTexture = function(self) return self.normal end
                b.motionWhileDisabled = true
                b.scripts.OnClick = function(self) RollOnLoot(f.rollID, self:GetID()) end
                holder[spec[1]] = sealed(b)
                f.LootButtons[#f.LootButtons + 1] = b
            end
            if opts.forever then sealed(f.LootButtonContainer) end
            f.Timer = bar(f, 2) -- OnShow puts it at the frame's level - 1: 0
            f.NeedRollAnim = frame("Frame", f, 2)
            f.NeedRollAnim.shown = false
            f.NeedRollAnim.RollNumber = text(f.NeedRollAnim, _G.Game32Font)
            f.NeedRollAnim.DiceGlow = texture(f.NeedRollAnim, "ARTWORK", { atlas = "lootroll-animdiceglow" })
            sealed(f.NeedRollAnim)
            f.scripts.OnShow = onShow -- captured when the XML loaded
            if i == 1 and opts.secureChild then
                local s = secure()
                T.secure(function() s:SetParent(f) end)
            end
            made.rollFrames[i] = sealed(f)
        end

        -- BonusRollFrame
        local bf = frame("Frame", UIParent, 5, "BonusRollFrame")
        bf.shown = false
        bf.strata = "DIALOG"
        bf.width, bf.height = 286, 76
        bf.Background = texture(bf, "BACKGROUND", { file = TOAST })
        bf.LootSpinnerBG = texture(bf, "BORDER", { file = TOAST, hidden = true })
        bf.IconBorder = texture(bf, "OVERLAY", { file = TOAST, hidden = true })
        bf.SpecIcon = texture(bf, "OVERLAY")
        bf.SpecRing = texture(bf, "OVERLAY", { file = "Interface/Minimap/MiniMap-TrackingBorder" })
        bf.WhiteFade = texture(bf, "OVERLAY", { alpha = 0 })
        local rolling = frame("Frame", bf, 5)
        rolling.shown = false
        rolling.Label = text(rolling, _G.GameFontNormalLarge)
        rolling.Label:SetText("Rolling...")
        rolling.LootSpinner = texture(rolling, "ARTWORK")
        rolling.LootSpinnerFinal = texture(rolling, "ARTWORK", { hidden = true })
        rolling.LootSpinnerFinalText = text(rolling, _G.GameFontNormalLarge)
        rolling.LootSpinnerFinalText.alpha = 0
        rolling.DieIcon = texture(rolling, "ARTWORK", { alpha = 0.5 })
        bf.RollingFrame = sealed(rolling)
        local prompt = frame("Frame", bf, 5)
        prompt.shown = false
        prompt.Icon = texture(prompt, "ARTWORK")
        prompt.EncounterJournalLinkButton = sealed(frame("Button", prompt, 6))
        prompt.InfoFrame = frame("Frame", prompt, 6)
        prompt.InfoFrame.Label = text(prompt.InfoFrame, _G.GameFontNormalLarge)
        prompt.InfoFrame.Label:SetText("Bonus Loot")
        prompt.InfoFrame.Cost = text(prompt.InfoFrame, _G.GameFontHighlight)
        sealed(prompt.InfoFrame)
        prompt.Timer = bar(prompt, 6)
        prompt.RollButton = sealed(frame("Button", prompt, 6))
        prompt.PassButton = sealed(frame("Button", prompt, 6))
        bf.PromptFrame = sealed(prompt)
        bf.BlackBackgroundHoist = frame("Frame", bf, 6)
        bf.BlackBackgroundHoist.Background = texture(bf.BlackBackgroundHoist, "BACKGROUND")
        sealed(bf.BlackBackgroundHoist)
        bf.CurrentCountFrame = frame("Frame", bf, 5)
        bf.CurrentCountFrame.Text = text(bf.CurrentCountFrame, _G.GameFontHighlight)
        sealed(bf.CurrentCountFrame)
        bf.scripts.OnShow = function(self) -- BonusRollFrame_OnShow
            self.LootSpinnerBG:Hide()
            self.IconBorder:Hide()
            self.PromptFrame.Timer:SetFrameLevel(self:GetFrameLevel() - 1)
            self.BlackBackgroundHoist:SetFrameLevel(self.PromptFrame.Timer:GetFrameLevel() - 1)
        end
        made.bonus = sealed(bf)

        -- The container's globals, called by name.
        local function calcMax(self)
            local m = 0
            for k in pairs(self.rollFrames) do if k > m then m = k end end
            self.maxIndex = m
        end
        _G.GroupLootContainer_Update = function(self)
            local lastIdx
            for i = 1, self.maxIndex do
                local f = self.rollFrames[i]
                if f then
                    f:ClearAllPoints()
                    f:SetPoint("CENTER", self, "BOTTOM", 0, self.reservedSize * (i - 1 + 0.5))
                    lastIdx = i
                end
            end
            if lastIdx then
                self:SetHeight(self.reservedSize * lastIdx)
                self:Show()
            else
                self:Hide()
            end
        end
        _G.GroupLootContainer_AddFrame = function(self, f)
            local idx = self.maxIndex + 1
            for i = 1, self.maxIndex do
                if not self.rollFrames[i] then idx = i break end
            end
            self.rollFrames[idx] = f
            if idx > self.maxIndex then self.maxIndex = idx end
            _G.GroupLootContainer_Update(self)
            f:Show()
        end
        _G.GroupLootContainer_RemoveFrame = function(self, f)
            local idx
            for k, v in pairs(self.rollFrames) do if v == f then idx = k break end end
            f:Hide()
            if idx then
                self.rollFrames[idx] = nil
                if idx == self.maxIndex then calcMax(self) end
                if #self.waitingRolls > 0 then
                    local new = table.remove(self.waitingRolls, 1)
                    _G.GroupLootContainer_AddRoll(new.rollID, new.rollTime)
                end
            end
            _G.GroupLootContainer_Update(self)
        end
        _G.GroupLootContainer_OpenNewFrame = function(rollID, rollTime)
            for i = 1, 4 do
                local f = _G["GroupLootFrame" .. i]
                if not f:IsShown() then
                    set(f, "rollID", rollID)
                    set(f, "rollTime", rollTime)
                    f.Timer:SetMinMaxValues(0, rollTime)
                    _G.GroupLootContainer_AddFrame(container, f)
                    return true
                end
            end
            return false
        end
        _G.GroupLootContainer_AddRoll = function(rollID, rollTime)
            if not _G.GroupLootContainer_OpenNewFrame(rollID, rollTime) then
                table.insert(container.waitingRolls, { rollID = rollID, rollTime = rollTime })
            end
        end
        made.container = container

        local function frameForRoll(rollID)
            for _, f in ipairs(made.rollFrames) do
                if f:IsShown() and f.rollID == rollID then return f end
            end
        end
        made.frameForRoll = frameForRoll
        -- START_LOOT_ROLL
        made.startRoll = function(rollID, info)
            made.rolls[rollID] = info
            T.secure(function() _G.GroupLootContainer_AddRoll(rollID, 60000) end)
            return frameForRoll(rollID)
        end
        -- A click on a roll button (a hardware click: the game's path).
        made.rollOn = function(rollID, which)
            local f = frameForRoll(rollID)
            T.secure(function() buttonsOf(f)[which]:Click() end)
        end
        -- CANCEL_LOOT_ROLL: GroupLootFrame_Remove
        made.cancelRoll = function(rollID)
            local f = frameForRoll(rollID)
            if f then T.secure(function() _G.GroupLootContainer_RemoveFrame(container, f) end) end
        end
        made.cancelAll = function()
            T.secure(function()
                container.waitingRolls = {}
                for _, f in ipairs(made.rollFrames) do
                    if f:IsShown() then _G.GroupLootContainer_RemoveFrame(container, f) end
                end
            end)
        end
        -- BonusRollFrame_StartBonusRoll and BonusRollFrame_CloseBonusRoll
        made.bonusRoll = function()
            T.secure(function()
                set(bf, "state", "prompt")
                bf.PromptFrame.InfoFrame.Cost:SetText("Cost: 1")
                bf.CurrentCountFrame.Text:SetText("You have 3")
                bf.PromptFrame.Timer:SetMinMaxValues(0, 180)
                bf.PromptFrame.Timer:SetValue(180)
                bf.PromptFrame:Show()
                bf.PromptFrame:SetAlpha(1)
                bf.RollingFrame:Hide()
                _G.GroupLootContainer_AddFrame(container, bf)
            end)
        end
        made.bonusDone = function()
            T.secure(function() _G.GroupLootContainer_RemoveFrame(container, bf) end)
        end
        -- opts.missing: template parts a game type or patch might not have
        -- ("TitleContainer" on the loot window; "PromptFrame",
        -- "RollingFrame", "CurrentCountFrame" on the bonus roll, and
        -- "InfoFrame" on its prompt). The mock's own bonus roll play needs
        -- them, so a suite that leaves them out only applies the skin.
        for _, part in ipairs(opts.missing or {}) do
            if part == "TitleContainer" then lf.TitleContainer = nil
            elseif part == "InfoFrame" then prompt.InfoFrame = nil
            else bf[part] = nil end
        end
        return lf
    end
end
