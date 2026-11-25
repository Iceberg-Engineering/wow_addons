-- A mock of the game's character panel for the character panel skin's
-- tests (roadmap 4.7), built from the live 12.x UI source
-- (Gethe/wow-ui-source, branch live): Blizzard_UIPanels_Game/Mainline/
-- CharacterFrame.xml/.lua, PaperDollFrame.xml/.lua, ReputationFrame.xml/
-- .lua; Blizzard_TokenUI/Blizzard_TokenUI.xml/.lua; Blizzard_SharedXML's
-- SharedUIPanelTemplates.xml (ButtonFrameTemplate, PanelTabButtonTemplate,
-- InsetFrameTemplate), ListTemplates.xml (ListHeaderThreeSliceTemplate)
-- and Scroll/ScrollUtil.lua; Blizzard_ItemButton's ItemButtonTemplate.xml
-- and .lua.
--
--   local T = dofile("tests/lib/wow.lua")
--   dofile("tests/lib/character.lua")(T)
--   local C = T.installCharacterFrame(opts)
--
-- What the game does, as it does it:
--   - CharacterFrame (ButtonFrameTemplate with CharacterFrameMixin copied
--     onto it, as XML mixins are): NineSlice, PortraitContainer.portrait,
--     TitleContainer.TitleText, Bg, TopTileStreaks, Background, Inset and
--     InsetRight (Bg and NineSlice each), CharacterFrameTab1 to 3 (Left,
--     Middle, Right, the Active pieces, the Highlight pieces at 0.4, Text)
--     in .Tabs. C.toggle(name) is ToggleCharacter: PanelTemplates_SetTab,
--     ShowSubFrame, show the panel, then CharacterFrame:RefreshDisplay()
--     through the instance. Showing the paper doll runs its OnShow:
--     PaperDollFrame_UpdateStats() by name and CharacterFrame:Expand()
--     (which calls self:RefreshDisplay()), and the client's OnShow on each
--     item slot.
--   - Item slots (ItemButton with ItemButtonMixin copied on): icon
--     (BORDER), IconBorder (OVERLAY, hidden), NormalTexture, the slot frame
--     <name>Frame (BACKGROUND) and, on the weapon slots, an unnamed
--     BACKGROUND end piece. Their OnEvent and OnShow are the functions the
--     XML captured at load (PaperDollItemSlotButton_OnEvent, _OnShow);
--     those call the global PaperDollItemSlotButton_Update by name, which
--     calls the global SetItemButtonQuality(button, quality, itemID, ...),
--     which calls button:SetItemButtonQuality(...) through the instance.
--     Slots listen for PLAYER_EQUIPMENT_CHANGED while shown. C.equip(slot,
--     item) changes T.world.equipment and fires the event; an item's
--     quality may be a secret. GetInventoryItemLink and
--     GetInventoryItemDurability read the same table (Fathom_Gear), and
--     C_Item's item level and instant info find equipped items too.
--   - CharacterStatsPane: ClassBackground, the three categories
--     (Background, Title), ItemLevelFrame (Background at 0.3, Value), and
--     a frame pool of CharacterStatFrameTemplate lines (Background at 0.3,
--     Label, Value). PaperDollFrame_UpdateStats (global) releases the
--     pool and acquires a line per T.world.stats entry. C.stats() is the
--     paper doll's own update (UNIT_STATS), which calls it by name.
--   - ReputationFrame.ScrollBox and TokenFrame.ScrollBox: ScrollBoxes
--     whose element factory picks a template per element and the
--     initializer function(button, data) button:Initialize(data) end
--     (the row mixins are copied onto each row when it is made). Rows are
--     pooled per template and parented to the ScrollBox's ScrollTarget;
--     after the initializers the ScrollBox triggers OnInitializedFrame
--     through its callback registry (ScrollUtil.AddInitializedFrameCallback
--     is the source's). C.reputation() and C.tokens() lay the lists out
--     from T.world.factions and T.world.currencies.
--
-- Game code runs inside T.secure. C.frames lists every frame and region
-- the game made and C.keys[f] the fields it gave each one.
-- opts.noTokens: no TokenFrame (Blizzard_TokenUI not loaded yet);
-- C.installTokens() adds it later.

return function(T)
    local newObject = T.newObject

    function T.installCharacterFrame(opts)
        opts = opts or {}
        local W = T.world
        local C = { frames = {}, keys = {}, slots = {}, rowState = setmetatable({}, { __mode = "k" }) }
        T.character = C
        local kit = T.mockKit(C)
        local game, sealed = kit.game, kit.sealed
        local function frame(kind, name, parent)
            return game(newObject(kind, name, parent))
        end
        local function text(parent, object, name, layer)
            local fs = frame("FontString", name, parent)
            fs.layer = layer or "ARTWORK"
            fs.textColor = { 1, 0.82, 0, 1 }
            fs:SetFontObject(object)
            return sealed(fs)
        end
        local function texture(parent, layer, name, o)
            o = o or {}
            local t = frame("Texture", name, parent)
            t.layer = layer
            if o.alpha then t.alpha = o.alpha end
            t.atlas, t.texture = o.atlas, o.file
            if o.hidden then t.shown = false end
            return sealed(t)
        end

        for _, name in ipairs({ "GameFontNormal", "GameFontNormalSmall", "GameFontNormalSmall2", "GameFontHighlight",
            "GameFontHighlightSmall", "GameFontNormalLeft", "GameFontHighlightLeft", "GameFontHighlightRight",
            "Game15Font_o1" }) do
            kit.fontObject(name)
        end

        W.equipment = W.equipment or {}
        W.stats = W.stats or { { "Intellect", "1200" }, { "Stamina", "3400" }, { "Critical Strike", "12%" } }
        W.factions = W.factions or {}
        W.currencies = W.currencies or {}

        -------------------------------------------------------------------
        -- Item buttons (Blizzard_ItemButton)
        -------------------------------------------------------------------
        local BAG_QUALITY = { [2] = { 0.12, 1, 0 }, [3] = { 0, 0.44, 0.87 }, [4] = { 0.64, 0.21, 0.93 } }
        _G.ItemButtonMixin = {
            -- SetItemButtonQuality_Base: the game's own border, shown for
            -- the qualities the bag colours have (Uncommon and up).
            SetItemButtonQuality = function(self, quality)
                local c = BAG_QUALITY[T.Secret.reveal(quality)]
                self.IconBorder:SetShown(c ~= nil)
                if c then self.IconBorder:SetVertexColor(c[1], c[2], c[3]) end
            end,
            UpdateItemContextMatching = function() end,
        }
        _G.SetItemButtonQuality = function(button, ...)
            if button then
                if button.SetItemButtonQuality then
                    button:SetItemButtonQuality(...)
                end
            end
        end
        _G.GetInventoryItemQuality = function(_, id)
            local it = W.equipment[id]
            return it and it.quality
        end
        _G.GetInventoryItemTexture = function(_, id)
            local it = W.equipment[id]
            return it and it.icon
        end
        _G.GetInventoryItemID = function(_, id)
            local it = W.equipment[id]
            return it and it.id
        end
        -- An equipped item's link carries its enchant ID (field 2 of
        -- "item:"; it.enchant, empty for none), its durability is it.dur
        -- = { current, max } (nil: it can't wear out). W.gearSecret: links
        -- and durability come back secret (the client doesn't do this
        -- today; for the secret-safe checks). W.linkReads counts the link
        -- reads.
        -- it.count: a stack in the slot (thrown weapons); 1 otherwise.
        _G.GetInventoryItemCount = function(_, id)
            local it = W.equipment[id]
            return it and (it.count or 1) or 0
        end
        W.linkReads = 0
        _G.GetInventoryItemLink = function(_, id)
            local it = W.equipment[id]
            if not it then return nil end
            W.linkReads = W.linkReads + 1
            local link = ("|cffa335ee|Hitem:%d:%s::::::::60:::::|h[%s]|h|r"):format(it.id, it.enchant and tostring(it.enchant) or "",
                it.name or ("Item" .. it.id))
            return T.Secret.maybe(W.gearSecret, link)
        end
        _G.GetInventoryItemDurability = function(id)
            local it = W.equipment[id]
            if not (it and it.dur) then return nil end
            return T.Secret.maybe(W.gearSecret, it.dur[1]), T.Secret.maybe(W.gearSecret, it.dur[2])
        end

        -- PaperDollFrame.lua
        local EMPTY = {} -- [slot] = backgroundTextureName (a field in the game; kept here)
        _G.PaperDollItemSlotButton_Update = function(self)
            local id = self:GetID()
            local tex = _G.GetInventoryItemTexture("player", id)
            self.icon:SetTexture(tex or EMPTY[self])
            self:UpdateItemContextMatching()
            _G.SetItemButtonQuality(self, _G.GetInventoryItemQuality("player", id), _G.GetInventoryItemID("player", id), false)
        end
        _G.PaperDollItemSlotButton_OnShow = function(self)
            self:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
            _G.PaperDollItemSlotButton_Update(self)
        end
        _G.PaperDollItemSlotButton_OnHide = function(self)
            self:UnregisterEvent("PLAYER_EQUIPMENT_CHANGED")
        end
        _G.PaperDollItemSlotButton_OnEvent = function(self, event, slot)
            if event == "PLAYER_EQUIPMENT_CHANGED" and self:GetID() == slot then
                _G.PaperDollItemSlotButton_Update(self)
            end
        end
        _G.PaperDollItemSlotButton_OnClick = function(self)
            C.clicked = self:GetID()
        end
        _G.PaperDollItemSlotButtonMixin = { GetItemContextMatchResult = function() return 0 end }

        -------------------------------------------------------------------
        -- CharacterFrame (ButtonFrameTemplate, CharacterFrameMixin)
        -------------------------------------------------------------------
        local cf = frame("Frame", "CharacterFrame", UIParent)
        cf.shown = false
        cf.level = 10
        cf.width, cf.height = 338, 424
        cf.activeSubframe, cf.Expanded = false, false
        cf.NineSlice = sealed(frame("Frame", nil, cf))
        cf.NineSlice.level = 10
        local pc = frame("Frame", nil, cf)
        pc.level = 400
        pc.portrait = texture(pc, "OVERLAY", "CharacterFramePortrait")
        cf.PortraitContainer = sealed(pc)
        local tc = frame("Frame", nil, cf)
        tc.level = 510
        tc.TitleText = text(tc, _G.GameFontNormal, "CharacterFrameTitleText", "OVERLAY")
        cf.TitleContainer = sealed(tc)
        cf.Bg = texture(cf, "BACKGROUND", "CharacterFrameBg", { file = "Interface\\FrameGeneral\\UI-Background-Rock" })
        cf.TopTileStreaks = texture(cf, "BORDER", nil, { atlas = "_UI-Frame-TopTileStreaks" })
        cf.Background = texture(cf, "BACKGROUND", nil, { atlas = "character-panel-background" })
        local function inset(name, hidden)
            local f = frame("Frame", name, cf)
            f.level = 10
            f.Bg = texture(f, "BACKGROUND", nil, { file = "Interface\\FrameGeneral\\UI-Background-Marble" })
            f.NineSlice = sealed(frame("Frame", nil, f))
            if hidden then f.shown = false end
            return sealed(f)
        end
        cf.Inset = inset("CharacterFrameInset")
        cf.InsetRight = inset("CharacterFrameInsetRight", true)
        cf.CloseButton = sealed(frame("Button", "CharacterFrameCloseButton", cf))
        cf.Tabs = {}
        for i = 1, 3 do
            local t = frame("Button", "CharacterFrameTab" .. i, cf)
            t:SetID(i)
            t.level = 11
            for _, k in ipairs({ "LeftActive", "RightActive", "MiddleActive", "Left", "Right", "Middle" }) do
                t[k] = texture(t, "BACKGROUND", nil, { atlas = "uiframe-tab-" .. k })
            end
            for _, k in ipairs({ "LeftHighlight", "MiddleHighlight", "RightHighlight" }) do
                t[k] = texture(t, "HIGHLIGHT", nil, { atlas = "uiframe-tab-" .. k, alpha = 0.4 })
            end
            t.Text = text(t, _G.GameFontNormalSmall, nil, "ARTWORK")
            t.Text:SetText(({ "Character", "Reputation", "Currency" })[i])
            t.scripts.OnClick = function(self) _G.ToggleCharacter(({ "PaperDollFrame", "ReputationFrame", "TokenFrame" })[self:GetID()]) end
            cf.Tabs[i] = sealed(t)
        end

        -- PanelTemplates_SetTab: the chosen tab shows its Active pieces.
        _G.PanelTemplates_SetTab = function(f, id)
            for i, t in ipairs(f.Tabs) do
                local on = i == id
                for _, k in ipairs({ "LeftActive", "RightActive", "MiddleActive" }) do t[k]:SetShown(on) end
                for _, k in ipairs({ "Left", "Right", "Middle" }) do t[k]:SetShown(not on) end
            end
        end

        local SUBFRAMES = { "PaperDollFrame", "ReputationFrame", "TokenFrame" }
        _G.CharacterFrameMixin = {
            ShowSubFrame = function(self, name)
                for _, v in ipairs(SUBFRAMES) do
                    if v ~= name and _G[v] then _G[v]:Hide() end
                end
                if _G[name] then _G[name]:Show() end
                self.activeSubframe = name
            end,
            UpdateSize = function(self)
                local width = self.activeSubframe == "PaperDollFrame" and (self.Expanded and 540 or 338) or 400
                self:SetWidth(width)
            end,
            UpdateTabBounds = function() end,
            UpdatePortrait = function(self)
                self.PortraitContainer.portrait:SetTexture(self.activeSubframe == "PaperDollFrame" and "spec" or "player")
            end,
            UpdateTitle = function(self)
                self.TitleContainer.TitleText:SetText(self.activeSubframe == "PaperDollFrame" and "Tester" or "Reputation")
            end,
            -- Called through CharacterFrame (ToggleCharacter) and self
            -- (Expand, Collapse).
            RefreshDisplay = function()
                _G.CharacterFrame:UpdateSize()
                _G.CharacterFrame:UpdateTabBounds()
                _G.CharacterFrame:UpdatePortrait()
                _G.CharacterFrame:UpdateTitle()
            end,
            Expand = function(self)
                self.Expanded = true
                _G.CharacterStatsPane:Show()
                self.InsetRight:Show()
                self:RefreshDisplay()
            end,
            Collapse = function(self)
                self.Expanded = false
                self.InsetRight:Hide()
                self:RefreshDisplay()
            end,
        }
        _G.Mixin(cf, _G.CharacterFrameMixin)

        -- ToggleCharacter (CharacterFrame.lua), with ShowUIPanel as a Show.
        _G.ToggleCharacter = function(name)
            T.secure(function()
                local sub = _G[name]
                if not sub then return end
                _G.PanelTemplates_SetTab(cf, sub:GetID())
                if cf:IsShown() then
                    if sub:IsShown() then
                        cf:Hide()
                    else
                        cf:ShowSubFrame(name)
                    end
                else
                    cf:ShowSubFrame(name)
                    cf:Show()
                end
                cf:RefreshDisplay()
            end)
        end
        C.toggle = _G.ToggleCharacter

        -------------------------------------------------------------------
        -- CharacterStatsPane
        -------------------------------------------------------------------
        local pane = frame("Frame", "CharacterStatsPane", cf)
        pane.shown = false
        pane.ClassBackground = texture(pane, "BACKGROUND", nil, { atlas = "UI-Character-Info-PRIEST-BG" })
        local function category(title)
            local f = frame("Frame", nil, pane)
            f.Background = texture(f, "BACKGROUND", nil, { atlas = "UI-Character-Info-Title" })
            f.Title = text(f, _G.GameFontHighlight)
            f.Title:SetText(title)
            f.Title.textColor = { 1, 1, 1, 1 }
            return sealed(f)
        end
        pane.ItemLevelCategory = category("Item Level")
        local il = frame("Frame", nil, pane)
        il.Background = texture(il, "BORDER", nil, { atlas = "UI-Character-Info-ItemLevel-Bounce", alpha = 0.3 })
        il.Value = text(il, _G.Game15Font_o1)
        pane.ItemLevelFrame = sealed(il)
        pane.AttributesCategory = category("Attributes")
        pane.EnhancementsCategory = category("Enhancements")
        local active, free = {}, {}
        C.statLines = active
        pane.statsFramePool = {
            Acquire = function()
                local f = table.remove(free)
                if not f then
                    f = frame("Frame", nil, pane)
                    f.Background = texture(f, "BACKGROUND", nil, { atlas = "UI-Character-Info-Line-Bounce", alpha = 0.3 })
                    f.Label = text(f, _G.GameFontNormalSmall)
                    f.Value = text(f, _G.GameFontHighlightSmall)
                    f.onEnterFunc, f.UpdateTooltip, f.tooltip3, f.numericValue = false, false, false, false
                    sealed(f)
                end
                f:Show()
                active[#active + 1] = f
                return f
            end,
            Release = function(_, f)
                for i, a in ipairs(active) do
                    if a == f then table.remove(active, i) break end
                end
                f:Hide()
                free[#free + 1] = f
            end,
            ReleaseAll = function()
                for i = #active, 1, -1 do
                    active[i]:Hide()
                    free[#free + 1] = active[i]
                    active[i] = nil
                end
            end,
        }
        sealed(pane)
        _G.PaperDollFrame_UpdateStats = function()
            T.secure(function()
                pane.ItemLevelFrame.Value:SetText("610")
                pane.ItemLevelFrame.Value:SetTextColor(0.64, 0.21, 0.93)
                local pool = pane.statsFramePool
                pool:ReleaseAll()
                local f = pool:Acquire()
                for i, s in ipairs(W.stats) do
                    f.Label:SetText(s[1] .. ":")
                    f.Value:SetText(s[2])
                    f.Background:SetShown(i % 2 == 0)
                    f = pool:Acquire()
                end
                pool:Release(f)
            end)
        end

        -------------------------------------------------------------------
        -- PaperDollFrame, the model's frame art and the item slots
        -------------------------------------------------------------------
        local pd = frame("Frame", "PaperDollFrame", cf)
        pd:SetID(1)
        pd.shown = false
        local level = text(pd, _G.GameFontNormalSmall2, "CharacterLevelText")
        level:SetText("Level 80 Priest")
        local model = frame("Frame", "CharacterModelScene", pd)
        model.level = 50
        for _, k in ipairs({ "TopLeft", "TopRight", "BotLeft", "BotRight", "Overlay" }) do
            model["Background" .. k] = texture(model, "BACKGROUND", "CharacterModelFrameBackground" .. k, { file = "race-" .. k })
        end
        C.innerBorder = {}
        for _, k in ipairs({ "TopLeft", "TopRight", "BottomLeft", "BottomRight", "Left", "Right", "Top", "Bottom", "Bottom2" }) do
            C.innerBorder[#C.innerBorder + 1] = texture(model, "BACKGROUND", "PaperDollInnerBorder" .. k,
                { file = "Interface\\CharacterFrame\\Char-Paperdoll-Parts" })
        end
        sealed(model)
        local items = frame("Frame", "PaperDollItemsFrame", pd)
        items.level = 100
        sealed(items)
        local SLOT_IDS = {
            { "CharacterHeadSlot", 1 }, { "CharacterNeckSlot", 2 }, { "CharacterShoulderSlot", 3 },
            { "CharacterBackSlot", 15 }, { "CharacterChestSlot", 5 }, { "CharacterShirtSlot", 4 },
            { "CharacterTabardSlot", 19 }, { "CharacterWristSlot", 9 }, { "CharacterHandsSlot", 10 },
            { "CharacterWaistSlot", 6 }, { "CharacterLegsSlot", 7 }, { "CharacterFeetSlot", 8 },
            { "CharacterFinger0Slot", 11 }, { "CharacterFinger1Slot", 12 }, { "CharacterTrinket0Slot", 13 },
            { "CharacterTrinket1Slot", 14 }, { "CharacterMainHandSlot", 16, true }, { "CharacterSecondaryHandSlot", 17, true },
        }
        -- opts.ranged: the ranged slot WoW Forever has (vanilla content).
        if opts.ranged then SLOT_IDS[#SLOT_IDS + 1] = { "CharacterRangedSlot", 18, true } end
        -- The scripts as the XML captured them at load, run as the game's
        -- code.
        local onEvent, onShow, onHide, onClick = _G.PaperDollItemSlotButton_OnEvent, _G.PaperDollItemSlotButton_OnShow,
            _G.PaperDollItemSlotButton_OnHide, _G.PaperDollItemSlotButton_OnClick
        for _, s in ipairs(SLOT_IDS) do
            local name, id, weapon = s[1], s[2], s[3]
            local b = frame("Button", name, items)
            b.level = 101
            _G.Mixin(b, _G.ItemButtonMixin, _G.PaperDollItemSlotButtonMixin)
            b:SetID(id)
            b.icon = texture(b, "BORDER", name .. "IconTexture")
            b.IconBorder = texture(b, "OVERLAY", nil, { file = "Interface\\Common\\WhiteIconFrame", hidden = true })
            b.NormalTexture = texture(b, "ARTWORK", name .. "NormalTexture", { file = "Interface\\Buttons\\UI-Quickslot2" })
            texture(b, "BACKGROUND", name .. "Frame", { file = "Interface\\CharacterFrame\\Char-Paperdoll-Parts" })
            if weapon then texture(b, "BACKGROUND", nil, { file = "Interface\\CharacterFrame\\Char-Paperdoll-Parts" }) end
            b.ignoreTexture = texture(b, "OVERLAY", nil, { hidden = true })
            b.Cooldown = sealed(frame("Cooldown", name .. "Cooldown", b))
            b.popoutButton = sealed(frame("Button", name .. "PopoutButton", b))
            b.SocketDisplay = sealed(frame("Frame", nil, b))
            b.scripts.OnEvent = function(...) T.secure(onEvent, ...) end
            b.scripts.OnShow = function(...) T.secure(onShow, ...) end
            b.scripts.OnHide = function(...) T.secure(onHide, ...) end
            b.scripts.OnClick = function(...) T.secure(onClick, ...) end
            EMPTY[b] = "Interface\\Paperdoll\\UI-PaperDoll-Slot-" .. name
            C.slots[#C.slots + 1] = sealed(b)
            C.slots[name] = b
        end
        -- PaperDollFrame_OnShow: the stats by name, the panel expanded,
        -- and (the client) each slot's OnShow.
        pd.scripts.OnShow = function()
            T.secure(function()
                _G.PaperDollFrame_UpdateStats()
                cf:Expand()
            end)
            for _, b in ipairs(C.slots) do T.scriptCall(b.scripts.OnShow, b) end
        end
        pd.scripts.OnHide = function()
            T.secure(function() cf:Collapse() end)
            for _, b in ipairs(C.slots) do T.scriptCall(b.scripts.OnHide, b) end
        end
        pd.events.UNIT_STATS = true
        pd.scripts.OnEvent = function(self)
            if self:IsVisible() then _G.PaperDollFrame_UpdateStats() end
        end
        sealed(pd)
        C.stats = function() T.fire("UNIT_STATS", "player") end
        C.equip = function(slot, item)
            W.equipment[slot] = item
            T.fire("PLAYER_EQUIPMENT_CHANGED", slot, item ~= nil)
        end

        -------------------------------------------------------------------
        -- ScrollBoxes (ScrollBox.lua, ScrollBoxListView.lua, ScrollUtil.lua)
        -------------------------------------------------------------------
        _G.ScrollBoxListMixin = { Event = { OnAcquiredFrame = "OnAcquiredFrame", OnInitializedFrame = "OnInitializedFrame",
            OnReleasedFrame = "OnReleasedFrame" } }
        _G.ScrollUtil = {
            AddInitializedFrameCallback = function(scrollBox, callback, owner, iterateExisting)
                if iterateExisting then scrollBox:ForEachFrame(callback) end
                local function OnInitialized(o, f, elementData) callback(o, f, elementData) end
                scrollBox:RegisterCallback(_G.ScrollBoxListMixin.Event.OnInitializedFrame, OnInitialized, owner)
            end,
        }
        C.callbacks = setmetatable({}, { __mode = "k" }) -- [box] = { [event] = { [owner] = fn } } (the registry's own tables)
        local function scrollBox(parent, factory)
            local box = frame("Frame", nil, parent)
            box.strata = "HIGH"
            box.ScrollTarget = sealed(frame("Frame", nil, box))
            local pools, shown = {}, {}
            C.callbacks[box] = {}
            box.RegisterCallback = function(self, event, fn, owner)
                local byEvent = C.callbacks[self]
                byEvent[event] = byEvent[event] or {}
                byEvent[event][owner or fn] = fn
            end
            box.ForEachFrame = function(_, fn)
                for _, f in ipairs(shown) do fn(f, C.rowState[f]) end
            end
            local function trigger(event, ...)
                for owner, fn in pairs(C.callbacks[box][event] or {}) do
                    -- securecallfunction: an error goes to the handler.
                    local ok, err = pcall(T.insecure, fn, owner, ...)
                    if not ok then geterrorhandler()(err) end
                end
            end
            -- SetDataProvider: release every row, acquire one per element
            -- (from its template's pool, or new), lay out, then run the
            -- initializers and signal OnInitializedFrame.
            box.SetDataProvider = function(_, list)
                T.secure(function()
                    for i = #shown, 1, -1 do
                        local f = shown[i]
                        f:Hide()
                        trigger("OnReleasedFrame", f, C.rowState[f])
                        local p = pools[C.rowState[f].template]
                        p[#p + 1] = f
                        shown[i] = nil
                    end
                    local inits = {}
                    for _, e in ipairs(list) do
                        local template, init = factory(e)
                        pools[template] = pools[template] or {}
                        local f = table.remove(pools[template])
                        local new = f == nil
                        if new then f = C.templates[template](box.ScrollTarget) end
                        C.rowState[f] = { template = template, data = e }
                        f:Show()
                        shown[#shown + 1] = f
                        trigger("OnAcquiredFrame", f, e, new)
                        inits[#inits + 1] = { f, init, e }
                    end
                    for _, x in ipairs(inits) do
                        x[2](x[1], x[3])
                        trigger("OnInitializedFrame", x[1], x[3])
                    end
                end)
            end
            box.rows = shown -- (the test's view of the shown rows)
            return sealed(box)
        end

        -------------------------------------------------------------------
        -- Row templates
        -------------------------------------------------------------------
        C.templates = {}
        C.made = {} -- every row made, in order
        local function rowFrame(kind, target)
            local f = frame(kind, nil, target)
            C.made[#C.made + 1] = f
            if C.protectNewHeaders then
                -- (A test's way to make a row implicitly protected.)
                local secure = frame("Button", nil, f)
                secure.protected = true
                sealed(secure)
            end
            return f
        end
        -- ReputationHeaderTemplate and ListHeaderThreeSliceTemplate (the
        -- currency header): the same three-slice bar art and Name.
        local function threeSlice(target, mixin)
            local f = rowFrame("Button", target)
            f.Left = texture(f, "BACKGROUND", nil, { atlas = "Options_ListExpand_Left" })
            f.Right = texture(f, "BACKGROUND", nil, { atlas = "Options_ListExpand_Right" })
            f.Middle = texture(f, "BACKGROUND", nil, { atlas = "_Options_ListExpand_Middle" })
            for _, k in ipairs({ "HighlightLeft", "HighlightRight", "HighlightMiddle" }) do
                f[k] = texture(f, "HIGHLIGHT", nil, { atlas = "Options_ListExpand", alpha = 0.4 })
            end
            f.Name = text(f, _G.GameFontNormalLeft, nil, "OVERLAY")
            f.elementData, f.factionIndex, f.factionID = false, false, false
            _G.Mixin(f, mixin)
            return sealed(f)
        end
        _G.ReputationHeaderMixin = {
            Initialize = function(self, e)
                self.elementData = e
                self.Name:SetText(e.name or "")
                self.Right:SetAtlas(e.collapsed and "Options_ListExpand_Right" or "Options_ListExpand_Right_Expanded")
            end,
        }
        _G.ReputationEntryMixin = {
            Initialize = function(self, e)
                self.elementData = e
                self.Content.Name:SetText(e.name or "")
                local bar = self.Content.ReputationBar
                bar:SetMinMaxValues(0, e.max or 3000)
                bar:SetValue(e.value or 0)
                bar:SetStatusBarColor(e.colour[1], e.colour[2], e.colour[3])
                bar.BarText:SetText(e.standing or "")
                self.Content.BackgroundHighlight:SetAlpha(e.atWar and 0.5 or 0)
            end,
        }
        _G.ReputationSubHeaderMixin = _G.Mixin({}, _G.ReputationEntryMixin)
        local function reputationEntry(target, sub)
            local f = rowFrame("Button", target)
            local c = frame("Frame", nil, f)
            local bar = frame("StatusBar", nil, c)
            bar.Background = texture(bar, "BACKGROUND")
            bar.Background:SetColorTexture(0, 0, 0)
            bar.LeftTexture = texture(bar, "ARTWORK", nil, { file = "Interface\\PaperDollInfoFrame\\UI-Character-ReputationBar" })
            bar.RightTexture = texture(bar, "ARTWORK", nil, { file = "Interface\\PaperDollInfoFrame\\UI-Character-ReputationBar" })
            bar.BarText = text(bar, _G.GameFontHighlightSmall)
            bar:SetStatusBarTexture("Interface\\PaperDollInfoFrame\\UI-Character-Skills-Bar")
            game(bar:GetStatusBarTexture()).layer = "BORDER"
            sealed(bar:GetStatusBarTexture())
            bar:SetStatusBarColor(0.25, 0.25, 0.75)
            bar.BonusIcon = sealed(frame("Frame", nil, bar))
            c.ReputationBar = sealed(bar)
            c.Name = text(c, _G.GameFontHighlight, nil, "OVERLAY")
            c.BackgroundHighlight = frame("Frame", nil, c)
            c.BackgroundHighlight.alpha = 0
            sealed(c.BackgroundHighlight)
            c.AccountWideIcon = sealed(frame("Frame", nil, c))
            f.Content = sealed(c)
            if sub then f.ToggleCollapseButton = sealed(frame("Button", nil, f)) end
            f.elementData, f.factionIndex, f.factionID, f.reputationType = false, false, false, false
            _G.Mixin(f, sub and _G.ReputationSubHeaderMixin or _G.ReputationEntryMixin)
            return sealed(f)
        end
        C.templates.ReputationHeaderTemplate = function(target) return threeSlice(target, _G.ReputationHeaderMixin) end
        C.templates.ReputationEntryTemplate = function(target) return reputationEntry(target) end
        C.templates.ReputationSubHeaderTemplate = function(target) return reputationEntry(target, true) end

        _G.TokenHeaderMixin = {
            Initialize = function(self, e)
                self.elementData = e
                self.Name:SetText(e.name or "")
                self.Right:SetAtlas(e.collapsed and "Options_ListExpand_Right" or "Options_ListExpand_Right_Expanded")
            end,
        }
        _G.TokenEntryMixin = {
            Initialize = function(self, e)
                self.elementData = e
                self.Content.Count:SetText(tostring(e.quantity))
                self.Content.Name:SetText(e.name)
                local c = e.quantity > 0 and { 1, 1, 1, 1 } or { 0.5, 0.5, 0.5, 1 }
                self.Content.Count:SetTextColor(c[1], c[2], c[3], c[4])
                self.Content.Name:SetTextColor(c[1], c[2], c[3], c[4])
                self.Content.CurrencyIcon:SetTexture(e.icon)
            end,
        }
        _G.TokenSubHeaderMixin = {
            Initialize = function(self, e)
                self.elementData = e
                self.Text:SetText(e.name)
            end,
        }
        C.templates.TokenHeaderTemplate = function(target) return threeSlice(target, _G.TokenHeaderMixin) end
        C.templates.TokenEntryTemplate = function(target)
            local f = rowFrame("Button", target)
            local c = frame("Frame", nil, f)
            c.CurrencyIcon = texture(c, "BORDER")
            c.Count = text(c, _G.GameFontHighlightRight)
            c.Name = text(c, _G.GameFontHighlightLeft)
            c.WatchedCurrencyCheck = texture(c, "ARTWORK", nil, { hidden = true })
            c.BackgroundHighlight = frame("Frame", nil, c)
            c.BackgroundHighlight.alpha = 0
            sealed(c.BackgroundHighlight)
            c.AccountWideIcon = sealed(frame("Frame", nil, c))
            f.Content = sealed(c)
            f.elementData, f.currencyIndex = false, false
            _G.Mixin(f, _G.TokenEntryMixin)
            return sealed(f)
        end
        C.templates.TokenSubHeaderTemplate = function(target)
            local f = rowFrame("Frame", target)
            f.Text = text(f, _G.GameFontHighlightLeft)
            f.ToggleCollapseButton = sealed(frame("Button", nil, f))
            f.elementData = false
            _G.Mixin(f, _G.TokenSubHeaderMixin)
            return sealed(f)
        end

        -- The lists (ReputationFrameMixin:OnLoad, TokenFrameMixin:OnLoad):
        -- the element initializer calls Initialize through the row.
        local function Initializer(button, elementData) button:Initialize(elementData) end
        local rep = frame("Frame", "ReputationFrame", cf)
        rep:SetID(2)
        rep.shown = false
        rep.ScrollBox = scrollBox(rep, function(e)
            if e.header then return "ReputationHeaderTemplate", Initializer end
            if e.sub then return "ReputationSubHeaderTemplate", Initializer end
            return "ReputationEntryTemplate", Initializer
        end)
        rep.ScrollBar = sealed(frame("Frame", nil, rep))
        sealed(rep)
        C.reputation = function() rep.ScrollBox:SetDataProvider(W.factions) end

        C.installTokens = function()
            local tok = frame("Frame", "TokenFrame", cf)
            tok:SetID(3)
            tok.shown = false
            tok.ScrollBox = scrollBox(tok, function(e)
                if e.header then return "TokenHeaderTemplate", Initializer end
                if e.sub then return "TokenSubHeaderTemplate", Initializer end
                return "TokenEntryTemplate", Initializer
            end)
            tok.ScrollBar = sealed(frame("Frame", nil, tok))
            sealed(tok)
            C.tokens = function() tok.ScrollBox:SetDataProvider(W.currencies) end
            return tok
        end
        if not opts.noTokens then C.installTokens() end

        sealed(cf)
        C.frame = cf
        return C
    end
end
