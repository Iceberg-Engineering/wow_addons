-- A mock of the game's spellbook, for the spellbook skin (roadmap 4.9).
-- Load it after tests/lib/wow.lua:
--
--   local T = dofile("tests/lib/wow.lua")
--   dofile("tests/lib/spellbook.lua")(T)
--   T.installSpellBook(opts)
--
-- Built from the UI source (Gethe/wow-ui-source, branches live and
-- forever, 2026-11-24): Blizzard_PlayerSpells/Blizzard_PlayerSpellsFrame
-- .xml, SpellBook/Blizzard_SpellBookFrame.xml and .lua,
-- SpellBook/Blizzard_SpellBookTemplates.xml (live, Mainline and Camelot),
-- SpellBook/Blizzard_SpellBookItem.xml and .lua, Blizzard_PagedContent
-- (Blizzard_PagedContentFrame.lua, Blizzard_PagingControls.lua and .xml)
-- and Blizzard_SharedXML/Shared/TabSystem (TabSystemTemplates.xml and .lua,
-- TabSystemOwner.lua).
--
-- PlayerSpellsFrame (hidden at load, frame levels from base 5000), only as
-- much of it as shows the spellbook skin leaves it alone: NineSlice, Bg,
-- TopTileStreaks, TitleContainer.TitleText (GameFontNormal) and its
-- TabSystem with three text tabs. (The talent skin's suite has the full
-- window in tests/lib/playerspells.lua.)
--
-- PlayerSpellsFrame.SpellBookFrame (SpellBookFrameTemplate, level 5100):
--   TopBar, BookBGHalved (hidden, minimizedArt), BookBGLeft, BookBGRight,
--   BookCornerFlipbook, Bookmark (maximizedArt): BACKGROUND textures with
--   their atlases; HelpPlateButton, SettingsDropdown, SearchBox,
--   AssistedCombatRotationSpellFrame (left alone by the skin);
--   CategoryTabSystem (TabSystemTemplate): tabs[] from a pool of
--   TabSystemButtonTemplate buttons (Left, Middle, Right, LeftActive,
--   MiddleActive, RightActive; LeftHighlight, MiddleHighlight and
--   RightHighlight at 0.4; SquareBackground, SquareBackgroundActive and
--   SquareBackgroundActiveGlow for icon tabs; Icon; Text following
--   GameFontNormalSmall, or GameFontHighlightSmall while picked), with
--   AddTab, RemoveAllTabs, SetTab, SetTabVisuallySelected, SetTabShown,
--   each copied onto the frame from the global TabSystemMixin (as Mixin
--   does) and called through it;
--   PagedSpellsFrame: View1, View2 (ViewFrames), PagingControls.PageText
--   (SystemFont_Med3 in SPELLBOOK_FONT_COLOR), DisplayViewsForCurrentPage
--   and ApplyLayout copied from the global PagedContentFrameBaseMixin. A
--   page is shown as the game does it: every frame is released to its pool
--   (hidden, unanchored), then per view the headings and spells are
--   acquired, parented to the view, laid out with self:ApplyLayout(
--   layoutFrames, viewFrame), then filled in through the template's
--   initFunc (closures of SpellBookHeaderMixin.Init and
--   SpellBookItemMixin.Init taken at install, as the game's Templates
--   table does) and shown.
--   A heading (SpellBookHeaderTemplate): Text (SystemFont_Huge2, in
--   SPELLBOOK_FONT_COLOR), Backplate (alpha 0.65), Border.
--   A spell (SpellBookItemTemplate): Backplate (0.25 after OnLoad),
--   TextContainer with Name (SystemFont_Large), SubName and RequiredLevel
--   (SystemFont_Med1), all in SPELLBOOK_FONT_COLOR, aliased as Name,
--   SubName and RequiredLevel on the frame (its OnLoad); Button: the
--   spell's button, protected here (the brief: secure, action-like), with
--   Icon, Border, IconHighlight, Cooldown and its scripts. Init fills the
--   strings in, sets the unlearned alpha (0.6) and sizes each string to
--   its text (TrimTextSpace), noting the face it was measured in
--   (T.spellBook.measured[fs]).
--
-- The world: T.world.spellBook = { { name, icon, available, elements = {
-- { header = "text" } or { name, sub, unlearned, level } } }, ... }, one
-- per category. T.spellBook: frames, keys[f] (the fields the game gave
-- each), window, book, paged, tabSystem, buttons (every spell Button),
-- open() (the window shown on the spellbook page: OnShow refreshes the
-- categories and shows page 1), close(), pick(i) (a category tab
-- clicked), page(n), spellsChanged() (SPELLS_CHANGED while shown),
-- minimise(on), measured.
--
-- opts.forever: WoW Forever's game type (Camelot): the category tabs are
-- icon tabs, made again (RemoveAllTabs, then AddTab from the pool) on
-- every refresh before one is picked; the book's art uses the C60 page
-- atlases, its TopBar has no art and no height, and its page corner is
-- hidden on show. Otherwise live: text tabs made once, then shown or
-- hidden per category on every refresh.
return function(T)
    local newObject = T.newObject
    local GAME_FONT = "Fonts\\FRIZQT__.TTF"
    local INK = { 0.2, 0.1, 0.04, 1 } -- SPELLBOOK_FONT_COLOR
    local PER_VIEW = 6

    function T.installSpellBook(opts)
        opts = opts or {}
        local W = T.world
        local made = { frames = {}, keys = {}, buttons = {}, measured = {}, data = {} }
        T.spellBook = made
        local function game(f)
            made.frames[#made.frames + 1] = f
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
        fontObject("GameFontNormal", 12)
        fontObject("GameFontNormalSmall", 10)
        fontObject("GameFontHighlightSmall", 10, { 1, 1, 1, 1 })
        fontObject("SystemFont_Huge2", 24)
        fontObject("SystemFont_Large", 16)
        fontObject("SystemFont_Med1", 12)
        fontObject("SystemFont_Med3", 14)
        local function text(parent, object, colour)
            local fs = game(newObject("FontString", nil, parent))
            fs.layer = "ARTWORK"
            fs:SetFontObject(object)
            fs.textColor = { unpack(colour or { 1, 0.82, 0, 1 }) }
            return sealed(fs)
        end
        local function texture(parent, layer, atlas, alpha)
            local t = game(newObject("Texture", nil, parent))
            t.layer = layer
            t.atlas = atlas
            if alpha then t.alpha = alpha end
            return sealed(t)
        end
        local function frame(kind, parent, level, name)
            local f = game(newObject(kind, name, parent))
            f.level = level
            return f
        end

        -------------------------------------------------------------------
        -- The window around the book (the talent skin's).
        -------------------------------------------------------------------
        local window = frame("Frame", UIParent, 5000, "PlayerSpellsFrame")
        window.shown = false
        window.NineSlice = sealed(frame("Frame", window, 5001))
        window.Bg = texture(window, "BACKGROUND")
        window.Bg.texture = "Interface\\FrameGeneral\\UI-Background-Rock"
        window.TopTileStreaks = texture(window, "BORDER")
        window.TitleContainer = frame("Frame", window, 5510)
        window.TitleContainer.TitleText = text(window.TitleContainer, _G.GameFontNormal)
        sealed(window.TitleContainer)
        made.window = window

        -------------------------------------------------------------------
        -- Tab systems (TabSystemTemplate) and their tabs.
        -------------------------------------------------------------------
        local tabArt = {
            { "Left", "BACKGROUND", "uiframe-tab-left" }, { "Middle", "BACKGROUND", "_uiframe-tab-center" },
            { "Right", "BACKGROUND", "uiframe-tab-right" }, { "LeftActive", "BACKGROUND", "uiframe-activetab-left" },
            { "MiddleActive", "BACKGROUND", "_uiframe-activetab-center" }, { "RightActive", "BACKGROUND", "uiframe-activetab-right" },
            { "SquareBackground", "ARTWORK" }, { "SquareBackgroundActive", "ARTWORK" }, { "SquareBackgroundActiveGlow", "ARTWORK" },
            { "LeftHighlight", "HIGHLIGHT", "uiframe-tab-left", 0.4 }, { "MiddleHighlight", "HIGHLIGHT", "_uiframe-tab-center", 0.4 },
            { "RightHighlight", "HIGHLIGHT", "uiframe-tab-right", 0.4 },
        }
        -- TabSystemButtonArtMixin.SetTabSelected and friends.
        local function setTabSelected(self, isSelected)
            self.isSelected = isSelected
            if self.squareMode then
                self.SquareBackground:SetShown(not isSelected)
                self.SquareBackgroundActive:SetShown(isSelected)
                self.SquareBackgroundActiveGlow:SetShown(isSelected)
            else
                self.Left:SetShown(not isSelected)
                self.Middle:SetShown(not isSelected)
                self.Right:SetShown(not isSelected)
                self.LeftActive:SetShown(isSelected)
                self.MiddleActive:SetShown(isSelected)
                self.RightActive:SetShown(isSelected)
            end
            -- SetNormalFontObject: the label follows the new object.
            self.Text:SetFontObject(isSelected and _G.GameFontHighlightSmall or _G.GameFontNormalSmall)
            self:SetEnabled(not isSelected)
        end
        local function newTab(sys)
            local b = frame("Button", sys, sys.level + 1)
            for _, a in ipairs(tabArt) do
                b[a[1]] = texture(b, a[2], a[3], a[4])
                if a[2] == "ARTWORK" then b[a[1]].shown = false end
            end
            b.Icon = texture(b, "ARTWORK")
            b.Icon.shown = false
            b.Text = text(b, _G.GameFontNormalSmall)
            b.SetTabSelected = setTabSelected
            b.isSelected, b.squareMode = false, false
            b.tabID = 0
            return sealed(b)
        end
        -- TabSystemMixin, copied onto each tab system (Mixin).
        _G.TabSystemMixin = {
            AddTab = function(self, tabText, tabIcon)
                local id = #self.tabs + 1
                local b = table.remove(self.pool)
                if not b then
                    b = newTab(self)
                    self.all[#self.all + 1] = b
                end
                self.tabs[id] = b
                b.tabID = id
                if tabIcon then
                    b.Icon:SetTexture(tabIcon)
                    b.Icon:Show()
                    b.squareMode = true
                    b.Left:Hide(); b.Middle:Hide(); b.Right:Hide()
                    b.LeftActive:Hide(); b.MiddleActive:Hide(); b.RightActive:Hide()
                end
                if tabText then b.Text:SetText(tabText) end
                b:SetTabSelected(false)
                b:Show()
                return id
            end,
            RemoveAllTabs = function(self)
                for _, b in ipairs(self.tabs) do
                    b:Hide()
                    b:ClearAllPoints()
                    self.pool[#self.pool + 1] = b
                end
                wipe(self.tabs)
            end,
            SetTab = function(self, id, isUserAction)
                if not self.tabSelectedCallback(id, isUserAction) then self:SetTabVisuallySelected(id) end
            end,
            SetTabVisuallySelected = function(self, id)
                self.selectedTabID = id
                for _, b in ipairs(self.tabs) do b:SetTabSelected(b.tabID == id) end
            end,
            SetTabShown = function(self, id, shown)
                self.tabs[id]:SetShown(shown)
            end,
        }
        local function tabSystem(parent, level)
            local sys = frame("Frame", parent, level)
            sys.tabs, sys.pool, sys.all = {}, {}, {}
            sys.selectedTabID = 0
            for k, v in pairs(_G.TabSystemMixin) do sys[k] = v end
            return sys
        end

        window.TabSystem = tabSystem(window, 5001)
        window.TabSystem.tabSelectedCallback = function() return false end
        for _, name in ipairs({ "Specialization", "Talents", "Spellbook" }) do window.TabSystem:AddTab(name) end
        window.TabSystem:SetTabVisuallySelected(3)
        sealed(window.TabSystem)

        -------------------------------------------------------------------
        -- The book.
        -------------------------------------------------------------------
        local book = frame("Frame", window, 5100)
        book.shown = false
        book.activeTab = 1
        window.SpellBookFrame = book
        sealed(window)
        made.book = book
        local pageArt = opts.forever and "spellbook-Page-%s-C60" or "spellbook-background-evergreen-%s"
        book.TopBar = texture(book, "BACKGROUND", not opts.forever and "spellbook-background-evergreen-header" or nil)
        book.TopBar.width, book.TopBar.height = opts.forever and 1148 or 1612, opts.forever and 0 or 54
        book.BookBGHalved = texture(book, "BACKGROUND", pageArt:format(opts.forever and "Right" or "right"))
        book.BookBGHalved.shown = false
        book.BookBGLeft = texture(book, "BACKGROUND", pageArt:format(opts.forever and "Left" or "left"))
        book.BookBGRight = texture(book, "BACKGROUND", pageArt:format(opts.forever and "Right" or "right"))
        book.BookCornerFlipbook = texture(book, "BACKGROUND", "spellbook-corner-flipbook-evergreen")
        book.Bookmark = texture(book, "BACKGROUND", not opts.forever and "spellbook-background-evergreen-ribbon" or nil)
        book.minimizedArt = { book.BookBGHalved }
        book.maximizedArt = { book.BookBGLeft, book.BookBGRight, book.Bookmark }
        book.HelpPlateButton = sealed(frame("Button", book, 5101))
        book.SettingsDropdown = sealed(frame("Button", book, 5101))
        book.SearchBox = frame("EditBox", book, 5101)
        book.SearchBox.Instructions = text(book.SearchBox, _G.GameFontNormalSmall)
        sealed(book.SearchBox)
        book.AssistedCombatRotationSpellFrame = sealed(frame("Frame", book, 5101))

        local sys = tabSystem(book, 5101)
        book.CategoryTabSystem = sys
        made.tabSystem = sys

        -- The paged frame.
        _G.PagedContentFrameBaseMixin = {}
        local paged = frame("Frame", book, 5101)
        book.PagedSpellsFrame = paged
        made.paged = paged
        paged.View1 = sealed(frame("Frame", paged, 5102))
        paged.View2 = sealed(frame("Frame", paged, 5102))
        paged.ViewFrames = { paged.View1, paged.View2 }
        paged.viewsPerPage = 2
        paged.elements = {}
        paged.PagingControls = frame("Frame", paged, 5102)
        paged.PagingControls.PageText = text(paged.PagingControls, _G.SystemFont_Med3, INK)
        paged.PagingControls.currentPage = 1
        sealed(paged.PagingControls)

        -- Spell button scripts (SpellBookItemButtonMixin): the click casts
        -- through the protected C_SpellBook.CastSpellBookItem.
        made.casts = 0
        local function onClick() made.casts = made.casts + 1 end

        -- The two templates and their mixins.
        local function trim(fs)
            made.measured[fs] = (fs:GetFont())
            fs:SetHeight(fs:GetStringHeight())
        end
        _G.SpellBookHeaderMixin = {
            Init = function(self, data) self.Text:SetText(data.header) end,
        }
        _G.SpellBookItemMixin = {
            Init = function(self, data)
                self.Name:SetText(data.name)
                self.SubName:SetText(data.sub or "")
                self.RequiredLevel:SetText(data.level and ("Available at level " .. data.level) or "")
                local a = data.unlearned and 0.6 or 1
                self.Name:SetAlpha(a); self.SubName:SetAlpha(a); self.RequiredLevel:SetAlpha(a)
                self.Button.Icon:SetAlpha(a)
                self.Button.Icon:SetTexture(data.icon or 136243)
                self.Button.Border:SetAtlas(data.unlearned and "spellbook-item-iconframe-inactive" or "spellbook-item-iconframe")
                trim(self.Name); trim(self.SubName); trim(self.RequiredLevel)
            end,
            Reset = function(_, self) self:Hide(); self:ClearAllPoints() end,
        }
        local Templates = {
            HEADER = { initFunc = _G.SpellBookHeaderMixin.Init },
            SPELL = { initFunc = _G.SpellBookItemMixin.Init },
        }
        local pools = { HEADER = { free = {}, all = {} }, SPELL = { free = {}, all = {} } }
        local function newHeader()
            local h = frame("Frame", paged.View1, 5103)
            h.Backplate = texture(h, "BACKGROUND", "spellbook-list-backplate", 0.65)
            h.Text = text(h, _G.SystemFont_Huge2, INK)
            h.Border = texture(h, "ARTWORK", "spellbook-divider")
            return sealed(h)
        end
        local function newSpell()
            local s = frame("Frame", paged.View1, 5103)
            s.Backplate = texture(s, "BACKGROUND", "spellbook-item-backplate", 0.25)
            s.TextContainer = frame("Frame", s, 5104)
            s.TextContainer.Name = text(s.TextContainer, _G.SystemFont_Large, INK)
            s.TextContainer.SubName = text(s.TextContainer, _G.SystemFont_Med1, INK)
            s.TextContainer.RequiredLevel = text(s.TextContainer, _G.SystemFont_Med1, INK)
            sealed(s.TextContainer)
            s.Name, s.SubName, s.RequiredLevel = s.TextContainer.Name, s.TextContainer.SubName, s.TextContainer.RequiredLevel
            local b = frame("Button", s, 5105)
            b.protected = true
            b.template = "FlyoutButtonTemplate"
            b.Icon = texture(b, "ARTWORK")
            b.Border = texture(b, "OVERLAY", "spellbook-item-iconframe")
            b.IconHighlight = texture(b, "OVERLAY", "spellbook-item-iconframe-hover", 0.35)
            b.Cooldown = sealed(frame("Cooldown", b, 5105))
            b.scripts.OnClick = onClick
            s.Button = sealed(b)
            made.buttons[#made.buttons + 1] = b
            for k, v in pairs(_G.SpellBookItemMixin) do s[k] = v end
            return sealed(s)
        end
        local function acquire(kind)
            local pool = pools[kind]
            local f = table.remove(pool.free)
            if not f then
                f = kind == "HEADER" and newHeader() or newSpell()
                pool.all[#pool.all + 1] = f
            end
            return f
        end

        -- PagedContentFrameBaseMixin, copied onto the paged frame.
        local mixin = _G.PagedContentFrameBaseMixin
        function mixin.ApplyLayout(_, layoutFrames, viewFrame)
            local y = 0
            for _, f in ipairs(layoutFrames) do
                f:ClearAllPoints()
                f:SetPoint("TOPLEFT", viewFrame, "TOPLEFT", 0, y)
                y = y - 60
            end
        end
        function mixin.DisplayViewsForCurrentPage(self)
            for _, pool in pairs(pools) do
                for _, f in ipairs(pool.all) do
                    if f:IsShown() or #f.points > 0 then
                        f:Hide()
                        f:ClearAllPoints()
                    end
                end
                wipe(pool.free)
                for _, f in ipairs(pool.all) do pool.free[#pool.free + 1] = f end
            end
            local list = self.elements or {}
            local page = self.PagingControls.currentPage
            for v = 1, self.viewsPerPage do
                local first = ((page - 1) * self.viewsPerPage + (v - 1)) * PER_VIEW + 1
                local view = self.ViewFrames[v]
                local layoutFrames = {}
                for i = first, math.min(first + PER_VIEW - 1, #list) do
                    local data = list[i]
                    local kind = data.header and "HEADER" or "SPELL"
                    local f = acquire(kind)
                    f:SetParent(view)
                    layoutFrames[#layoutFrames + 1] = f
                    made.data[f] = data
                end
                self:ApplyLayout(layoutFrames, view)
                for _, f in ipairs(layoutFrames) do
                    local data = made.data[f]
                    Templates[data.header and "HEADER" or "SPELL"].initFunc(f, data)
                    f:Show()
                end
            end
            self.PagingControls.PageText:SetText("Page " .. page)
        end
        for k, v in pairs(mixin) do paged[k] = v end
        sealed(paged)

        -- The book's own methods (SpellBookFrameMixin).
        local function categories() return W.spellBook or {} end
        local function show(i)
            local c = categories()[i]
            paged.elements = c and c.elements or {}
            paged.PagingControls.currentPage = 1
            paged:DisplayViewsForCurrentPage()
        end
        sys.tabSelectedCallback = function(id)
            book.activeTab = id
            sys:SetTabVisuallySelected(id)
            show(id)
            return true
        end
        local function refresh()
            if opts.forever then
                -- CreateCategoryMixins: the tabs made again, then one picked.
                sys:RemoveAllTabs()
                for _, c in ipairs(categories()) do
                    if c.available ~= false then sys:AddTab(nil, c.icon or 136243) end
                end
            else
                for i, c in ipairs(categories()) do
                    if not sys.tabs[i] then sys:AddTab(c.name) end
                    sys:SetTabShown(i, c.available ~= false)
                end
            end
            local id = book.activeTab or 1
            if not sys.tabs[id] then id = 1 end
            sys:SetTab(id)
        end
        -- OnLoad: the categories' tabs (live; Forever makes them on show).
        if not opts.forever then
            for _, c in ipairs(categories()) do sys:AddTab(c.name) end
        end
        sealed(sys)
        sealed(book)

        made.open = function()
            T.secure(function()
                window:Show()
                book:Show()
                if opts.forever then book.BookCornerFlipbook:Hide() end
                refresh()
            end)
        end
        made.close = function() T.secure(function() window:Hide() end) end
        made.pick = function(i) T.secure(function() sys:SetTab(i, true) end) end
        made.page = function(n)
            T.secure(function()
                paged.PagingControls.currentPage = n
                paged:DisplayViewsForCurrentPage()
            end)
        end
        made.spellsChanged = function() T.secure(refresh) end
        made.minimise = function(on)
            T.secure(function()
                book.TopBar:SetWidth(on and 806 or 1612)
                book.TopBar:SetTexCoord(0, (on and 806 or 1612) / 1614, 0, 1)
                for _, a in ipairs(book.minimizedArt) do a:SetShown(on) end
                for _, a in ipairs(book.maximizedArt) do a:SetShown(not on) end
                paged.viewsPerPage = on and 1 or 2
                paged.View2:SetShown(not on)
                paged:DisplayViewsForCurrentPage()
            end)
        end
        -- Every spell frame and heading made so far.
        made.spells = function() return pools.SPELL.all end
        made.headers = function() return pools.HEADER.all end
        return window
    end
end
