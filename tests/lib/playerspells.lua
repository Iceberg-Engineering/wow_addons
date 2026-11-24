-- A mock of the game's talent window, for the talent panel skin (roadmap
-- 4.8). Load it after tests/lib/wow.lua:
--
--   local T = dofile("tests/lib/wow.lua")
--   dofile("tests/lib/playerspells.lua")(T)
--   T.installPlayerSpells(opts)
--
-- Built from the live UI source (Gethe/wow-ui-source, branches live and
-- forever, 2026-11-24): Blizzard_PlayerSpells/Blizzard_PlayerSpellsFrame
-- .xml and .lua, Camelot/Blizzard_PlayerSpellsFrame.xml and .lua (WoW
-- Forever's game type), ClassTalents/Blizzard_ClassTalentsFrame.xml,
-- Blizzard_SharedXML/Mainline/SharedUIPanelTemplates.xml
-- (PortraitFrameTemplate, ButtonFrameTemplate) and
-- Shared/TabSystem/TabSystemTemplates.xml and .lua, TabSystemOwner.lua.
--
-- PlayerSpellsFrame (PortraitFrameTemplate, TabSystemOwnerTemplate), hidden
-- at load, frame levels from base 5000:
--   NineSlice (a frame), Bg (the rock texture, BACKGROUND),
--   TopTileStreaks (BORDER), PortraitContainer.portrait,
--   TitleContainer.TitleText (following the shared GameFontNormal), the
--   CloseButton and MaximizeMinimizeButton (at base + 500, 400, 510 and
--   510, the pages at base + 100, as SetFrameLevelsFromBaseLevel sets
--   them);
--   TabSystem: tabs[] of TabSystemButtonTemplate buttons, each with Left,
--   Middle, Right, LeftActive, MiddleActive and RightActive (BACKGROUND;
--   the game shows and hides them as a tab is picked, never fades them),
--   LeftHighlight, MiddleHighlight and RightHighlight (HIGHLIGHT, alpha 0.4)
--   and a Text label that follows GameFontNormalSmall, or
--   GameFontHighlightSmall while picked (the button's SetNormalFontObject);
--   isSelected, tabID. SetTabVisuallySelected(id), SetTabShown(id, shown),
--   SetTab(id) (through the owner's callback);
--   SpecFrame, TalentsFrame and SpellBookFrame: the pages, one shown at a
--   time by the owner's SetTab, which then calls the tab system's
--   SetTabVisuallySelected and sets the title.
--
-- TalentsFrame (ClassTalentsFrameTemplate), the talent tree canvas: its
-- BlackBG, BottomBar and spec Background art, ButtonsParent with pooled
-- talent buttons (Icon, Border, SpendText) and edges (Line objects),
-- refreshed by the game; ClassCurrencyDisplay.CurrencyLabel; LoadSystem
-- with its Dropdown; ApplyButton, UndoButton, ResetButton (each with a
-- Text); SearchBox; HeroTalentsContainer; PvPTalentSlotTray. All of it
-- the game's own code changes, inside T.secure.
--
-- T.talents: frames (every frame and region the game made), keys[f] (the
-- fields the game gave each one), window, pages, tree (TalentsFrame),
-- open(tab) (ShowUIPanel: shows the window, UpdateTabs, then SetTab),
-- close(), refreshTree(n) (the tree releases and acquires n buttons and
-- their edges), changeTalent(i) (spends a point on button i: the apply
-- and undo buttons turn on), applyLoadout(name) (the protected commit:
-- the tree is refreshed and the loadout's name shown), available[tab]
-- (UpdateTabs shows a tab when true), and TAB ids SPEC, TALENTS,
-- SPELLBOOK.
--
-- opts.forever: WoW Forever's game type (Camelot): the tab system is
-- hidden at every UpdateTabs (IsTabSystemAvailable is false there) and
-- the window takes the size of the page shown. opts.name: the window's
-- global name ("ClassTalentFrame" for 10.x). opts.flyout: a flyout has
-- been opened from the spellbook page. Nothing in Blizzard_PlayerSpells
-- is secure (spellbook items are plain FlyoutButtonTemplate buttons that
-- cast through C_SpellBook.CastSpellBookItem), but the shared SpellFlyout
-- is a SecureFrameTemplate frame, and FlyoutPopupMixin:AttachToButton
-- (Blizzard_Flyout/Flyout.lua) reparents it to the spellbook item's
-- button, while DetatchFromButton only hides it: so once a flyout has been
-- opened from the spellbook, the window holds a protected frame and is
-- implicitly protected (with T.implicitProtection), even with the flyout
-- closed. T.talents.flyout is that SpellFlyout, T.talents.flyoutButton the
-- spellbook item it was opened from. opts.classic: a classic-style
-- PlayerTalentFrame (ButtonFrameTemplate: NineSlice, Bg, TopTileStreaks,
-- TitleContainer.TitleText, Inset, PlayerTalentFrameTab1 to 3);
-- opts.vanilla: the oldest PlayerTalentFrame, drawn by fixed textures
-- (PlayerTalentFrameTopLeft and the rest) with PlayerTalentFrameTitleText
-- and no NineSlice. opts.spellBook(window): a function that makes the
-- spellbook page (a frame, returned) in place of the small one here, for
-- the spellbook skin's suite (tests/lib/spellbook.lua).
return function(T)
    local newObject = T.newObject
    local GAME_FONT = "Fonts\\FRIZQT__.TTF"

    function T.installPlayerSpells(opts)
        opts = opts or {}
        local made = { frames = {}, keys = {}, available = { true, true, true } }
        T.talents = made
        local TAB = { SPEC = 1, TALENTS = 2, SPELLBOOK = 3 }
        made.TAB = TAB
        local function game(f)
            made.frames[#made.frames + 1] = f
            return f
        end
        -- Call once the game's code has given f its fields.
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
        fontObject("GameFontNormal", 12)
        fontObject("GameFontHighlight", 12, { 1, 1, 1, 1 })
        fontObject("GameFontNormalSmall", 10)
        fontObject("GameFontHighlightSmall", 10, { 1, 1, 1, 1 })
        fontObject("SystemFont_Shadow_Large2", 16)
        fontObject("SystemFont_Shadow_Med1", 12, { 1, 1, 1, 1 })
        local function text(parent, object, name)
            local fs = game(newObject("FontString", name, parent))
            fs.layer = "OVERLAY"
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
            return sealed(t)
        end
        local function frame(kind, parent, level, name)
            local f = game(newObject(kind, name, parent))
            f.level = level
            return f
        end
        -- A button with a label (UIPanelButtonTemplate and the like).
        local function button(parent, level, label)
            local b = frame("Button", parent, level)
            b.Text = text(b, _G.GameFontNormal)
            b.Text:SetText(label)
            return sealed(b)
        end

        -----------------------------------------------------------------
        -- Classic-style windows
        -----------------------------------------------------------------
        if opts.vanilla then
            local f = frame("Frame", UIParent, 5, "PlayerTalentFrame")
            f.shown = false
            for _, piece in ipairs({ "TopLeft", "TopRight", "BottomLeft", "BottomRight" }) do
                texture(f, "BORDER", { name = "PlayerTalentFrame" .. piece, file = "Interface\\TalentFrame\\UI-TalentFrame-" .. piece })
            end
            texture(f, "BACKGROUND", { name = "PlayerTalentFramePortrait" })
            text(f, _G.GameFontNormal, "PlayerTalentFrameTitleText"):SetText("Talents")
            button(f, 6, "Close")
            made.window = sealed(f)
            made.open = function() T.secure(function() f:Show() end) end
            made.close = function() T.secure(function() f:Hide() end) end
            return f
        end

        -- A portrait frame (PortraitFrameTemplate; ButtonFrameTemplate adds
        -- an Inset).
        local function portraitFrame(name, base)
            local f = frame("Frame", UIParent, base, name)
            f.shown = false
            f.width, f.height = 1618, 883
            f.points = { { "TOP", UIParent, "TOP", 0, -41 } }
            -- PlayerSpellsFrame:SetFrameLevelsFromBaseLevel(5000) puts each
            -- child at the base plus its template frame level: the
            -- NineSlice at 500, the portrait at 400, the title and close
            -- button at 510, the pages at 100.
            f.NineSlice = sealed(frame("Frame", f, base + 500))
            f.Bg = texture(f, "BACKGROUND", { name = name .. "Bg", file = "Interface\\FrameGeneral\\UI-Background-Rock" })
            f.TopTileStreaks = texture(f, "BORDER", { atlas = "_UI-Frame-TopTileStreaks" })
            f.PortraitContainer = frame("Frame", f, base + 400)
            f.PortraitContainer.portrait = texture(f.PortraitContainer, "OVERLAY", { name = name .. "Portrait" })
            sealed(f.PortraitContainer)
            f.TitleContainer = frame("Frame", f, base + 510)
            f.TitleContainer.TitleText = text(f.TitleContainer, _G.GameFontNormal, name .. "TitleText")
            sealed(f.TitleContainer)
            f.CloseButton = sealed(frame("Button", f, base + 510, name .. "CloseButton"))
            f.SetTitle = function(self, t) self.TitleContainer.TitleText:SetText(t) end
            return f
        end

        if opts.classic then
            local f = portraitFrame("PlayerTalentFrame", 5)
            f.Inset = frame("Frame", f, 5)
            f.Inset.NineSlice = sealed(frame("Frame", f.Inset, 6))
            f.Inset.Bg = texture(f.Inset, "BACKGROUND", { atlas = "background" })
            sealed(f.Inset)
            made.tabs = {}
            for i, label in ipairs({ "Specialization", "Talents", "Glyphs" }) do
                local b = frame("Button", f, 6, "PlayerTalentFrameTab" .. i)
                for _, k in ipairs({ "Left", "Middle", "Right", "LeftActive", "MiddleActive", "RightActive" }) do
                    b[k] = texture(b, "BACKGROUND", { atlas = "uiframe-tab-" .. k:lower() })
                end
                b.Text = text(b, _G.GameFontNormalSmall)
                b.Text:SetText(label)
                made.tabs[i] = sealed(b)
            end
            f:SetTitle("Talents")
            made.window = sealed(f)
            made.open = function() T.secure(function() f:Show() end) end
            made.close = function() T.secure(function() f:Hide() end) end
            return f
        end

        -----------------------------------------------------------------
        -- PlayerSpellsFrame (and the 10.x ClassTalentFrame)
        -----------------------------------------------------------------
        local name = opts.name or "PlayerSpellsFrame"
        local f = portraitFrame(name, 5000)
        f.MaximizeMinimizeButton = sealed(frame("Frame", f, 5510))

        -- The pages.
        local spec = frame("Frame", f, 5100)
        spec.shown = false
        spec.Title = text(spec, _G.SystemFont_Shadow_Large2)
        spec.Title:SetText("Specialization")
        spec.Background = texture(spec, "BACKGROUND", { atlas = "spec-background" })
        sealed(spec)

        local tree = frame("Frame", f, 5100)
        tree.shown = false
        tree.BlackBG = texture(tree, "BACKGROUND")
        tree.BlackBG:SetColorTexture(0, 0, 0)
        tree.BottomBar = texture(tree, "BACKGROUND", { atlas = "talents-background-bottombar" })
        tree.Background = texture(tree, "BACKGROUND", { atlas = "talents-background-priest-shadow" })
        tree.ButtonsParent = sealed(frame("Frame", tree, 5101))
        tree.ClassCurrencyDisplay = frame("Frame", tree, 5101)
        tree.ClassCurrencyDisplay.CurrencyLabel = text(tree.ClassCurrencyDisplay, _G.SystemFont_Shadow_Large2)
        tree.ClassCurrencyDisplay.CurrencyLabel:SetText("Priest points available")
        sealed(tree.ClassCurrencyDisplay)
        tree.LoadSystem = frame("Frame", tree, 5101)
        tree.LoadSystem.Dropdown = button(tree.LoadSystem, 5102, "Default loadout")
        sealed(tree.LoadSystem)
        tree.ApplyButton = button(tree, 5101, "Apply Changes")
        tree.ApplyButton.enabled = false
        tree.UndoButton = button(tree, 5101, "")
        tree.ResetButton = button(tree, 5101, "")
        tree.SearchBox = sealed(frame("EditBox", tree, 5101))
        tree.HeroTalentsContainer = frame("Frame", tree, 6010)
        tree.HeroTalentsContainer.HeroSpecLabel = text(tree.HeroTalentsContainer, _G.GameFontNormal)
        sealed(tree.HeroTalentsContainer)
        tree.PvPTalentSlotTray = sealed(frame("Frame", tree, 5101))
        sealed(tree)

        -- The tree's pools: talent buttons and edges, released and
        -- acquired again on each refresh (the game's own code).
        local pool, edges = {}, {}
        made.buttons, made.edges = pool, edges
        local function refreshTree(n)
            T.secure(function()
                for _, b in ipairs(pool) do b:Hide() end
                for _, e in ipairs(edges) do e:Hide() end
                for i = 1, n do
                    local b = pool[i]
                    if not b then
                        b = frame("Button", tree.ButtonsParent, 5102)
                        b.Icon = texture(b, "ARTWORK")
                        b.Border = texture(b, "OVERLAY", { atlas = "talents-node-circle-gray" })
                        b.SpendText = text(b, _G.SystemFont_Shadow_Med1)
                        b.nodeID = 1000 + i
                        sealed(b)
                        pool[i] = b
                    end
                    b:ClearAllPoints()
                    b:SetPoint("TOPLEFT", tree.ButtonsParent, "TOPLEFT", 40 * i, -40 * i)
                    b.SpendText:SetText("0")
                    b:Show()
                    if i > 1 then
                        local e = edges[i - 1]
                        if not e then
                            e = game(newObject("Line", nil, tree.ButtonsParent))
                            e.layer = "BACKGROUND"
                            e.atlas = "talents-arrow-line-gray"
                            sealed(e)
                            edges[i - 1] = e
                        end
                        e:Show()
                    end
                end
            end)
        end
        made.refreshTree = refreshTree
        made.changeTalent = function(i)
            T.secure(function()
                pool[i].SpendText:SetText("1")
                pool[i].Border:SetAtlas("talents-node-circle-yellow")
                tree.ApplyButton:Enable()
                tree.UndoButton:Enable()
            end)
        end
        made.applyLoadout = function(loadout)
            T.secure(function()
                tree.LoadSystem.Dropdown.Text:SetText(loadout)
                tree.ApplyButton:Disable()
                tree.UndoButton:Disable()
            end)
            refreshTree(#pool)
            made.applied = loadout
        end

        -- opts.spellBook(window): makes the spellbook page instead
        -- (tests/lib/spellbook.lua builds the whole book on it).
        local book
        if opts.spellBook then
            book = opts.spellBook(f)
        else
            book = frame("Frame", f, 5100)
            book.shown = false
            book.PagedSpellsFrame = frame("Frame", book, 5101)
            -- A spellbook item: a plain button (FlyoutButtonTemplate), not secure.
            local item = frame("Button", book.PagedSpellsFrame, 5102)
            item.Button = sealed(frame("Button", item, 5103))
            sealed(item)
            made.flyoutButton = item.Button
            if opts.flyout then
                -- The shared SpellFlyout (SecureFrameTemplate), attached to the
                -- item when its flyout opened (SetParent, Show), then detached
                -- (Hide only): it stays parented under the spellbook page.
                local fly = _G.SpellFlyout or frame("Frame", nil, 5, "SpellFlyout")
                fly.protected = true
                fly.template = "SecureFrameTemplate"
                sealed(fly)
                T.secure(function()
                    fly:SetParent(item.Button)
                    item.Button.children[#item.Button.children + 1] = fly
                    fly:Show()
                    fly:Hide()
                end)
                made.flyout = fly
            end
            sealed(book.PagedSpellsFrame)
        end
        sealed(book)
        f.SpecFrame, f.TalentsFrame, f.SpellBookFrame = spec, tree, book
        made.pages = { spec, tree, book }
        made.tree = tree

        -- The tab system and its tabs.
        local sys = frame("Frame", f, 5001)
        sys.points = { { "TOPLEFT", f, "BOTTOMLEFT", 22, 2 } }
        sys.tabs = {}
        sys.selectedTabID = false
        local ART = { "LeftActive", "RightActive", "MiddleActive", "Left", "Right", "Middle" }
        local function addTab(id, label)
            local b = frame("Button", sys, 5002)
            b.width, b.height = 100, 32
            for _, k in ipairs(ART) do
                b[k] = texture(b, "BACKGROUND", { atlas = "uiframe-tab-" .. k:lower() })
            end
            for _, k in ipairs({ "LeftHighlight", "MiddleHighlight", "RightHighlight" }) do
                b[k] = texture(b, "HIGHLIGHT", { atlas = "uiframe-tab-" .. k:lower(), alpha = 0.4 })
            end
            b.Text = text(b, _G.GameFontNormalSmall)
            b.tabID, b.tabText, b.layoutIndex, b.isSelected = id, label, id, false
            -- The button's widget method: its label follows the object.
            b.SetNormalFontObject = function(self, obj) self.Text:SetFontObject(obj) end
            -- TabSystemButtonArtMixin:SetTabSelected
            b.SetTabSelected = function(self, isSelected)
                self.isSelected = isSelected
                self.Left:SetShown(not isSelected)
                self.Middle:SetShown(not isSelected)
                self.Right:SetShown(not isSelected)
                self.LeftActive:SetShown(isSelected)
                self.MiddleActive:SetShown(isSelected)
                self.RightActive:SetShown(isSelected)
                self:SetNormalFontObject(isSelected and _G.GameFontHighlightSmall or _G.GameFontNormalSmall)
                self:SetEnabled(not isSelected)
            end
            b.Text:SetText(label)
            sealed(b)
            b:SetTabSelected(false)
            sys.tabs[id] = b
        end
        addTab(TAB.SPEC, "Specialization")
        addTab(TAB.TALENTS, "Talents")
        addTab(TAB.SPELLBOOK, "Spellbook")
        -- TabSystemMixin
        sys.SetTabVisuallySelected = function(self, tabID)
            T.secure(function()
                self.selectedTabID = tabID
                for _, b in ipairs(self.tabs) do b:SetTabSelected(b.tabID == tabID) end
            end)
        end
        sys.SetTabShown = function(self, tabID, isShown)
            T.secure(function() self.tabs[tabID]:SetShown(isShown) end)
        end
        sys.SetTab = function(self, tabID, isUserAction)
            if not self.tabSelectedCallback(tabID, isUserAction) then self:SetTabVisuallySelected(tabID) end
        end
        -- TabSystemOwnerMixin:SetTabSystem: GenerateClosure(self.SetTab, self)
        sys.tabSelectedCallback = function(tabID, isUserAction) return f:SetTab(tabID, isUserAction) end
        sealed(sys)
        f.TabSystem = sys

        -- The window's methods (PlayerSpellsFrameMixin, TabSystemOwnerMixin).
        local TITLES = { "Specialization", "Talents", "Spellbook" }
        local SIZES = { { 1218, 708 }, { 1218, 708 }, { 1154, 720 } }
        f.tabID = false
        f.SetTab = function(self, tabID)
            -- TabSystemOwnerMixin.SetTab: the tracker shows the page, then
            -- the tab system shows it as picked.
            T.secure(function()
                self.tabID = tabID
                for i, page in ipairs(made.pages) do page:SetShown(i == tabID) end
                if opts.forever then self:SetSize(SIZES[tabID][1], SIZES[tabID][2]) end
            end)
            self.TabSystem:SetTabVisuallySelected(tabID)
            T.secure(function() self:SetTitle(TITLES[tabID]) end)
            return true
        end
        f.UpdateTabs = function(self)
            T.secure(function()
                -- Camelot: IsTabSystemAvailable() is false.
                if opts.forever then self.TabSystem:SetShown(false) end
            end)
            for id = 1, 3 do self.TabSystem:SetTabShown(id, made.available[id] and true or false) end
            if not self.tabID or not made.available[self.tabID] then
                self:SetTab(made.available[TAB.TALENTS] and TAB.TALENTS or TAB.SPELLBOOK)
            end
        end
        sealed(f)
        made.window = f

        -- ShowUIPanel(PlayerSpellsFrame), then the tab asked for
        -- (PlayerSpellsUtil.TogglePlayerSpellsFrame).
        made.open = function(tab)
            T.secure(function() f:Show() end)
            f:UpdateTabs() -- OnShow
            if tab then f:SetTab(tab) end
            if f.tabID == TAB.TALENTS and #pool == 0 then refreshTree(6) end
        end
        made.close = function() T.secure(function() f:Hide() end) end
        return f
    end
end
