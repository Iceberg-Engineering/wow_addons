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
-- The window around the book is the talent skin's mock
-- (tests/lib/playerspells.lua, loaded here): T.installSpellBook calls
-- T.installPlayerSpells and builds the SpellBookFrame page on it, so
-- T.talents holds the window (its frame art, title, TabSystem, pages,
-- open) and T.spellBook the book.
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
--   A spell (SpellBookItemTemplate; OUTFIT items, Forever's transmog
--   outfits, are the same template in a pool of their own): Backplate
--   (0.25 after OnLoad),
--   TextContainer with Name (SystemFont_Large), SubName and RequiredLevel
--   (SystemFont_Med1), all in SPELLBOOK_FONT_COLOR, aliased as Name,
--   SubName and RequiredLevel on the frame (its OnLoad); Button: the
--   spell's button, a plain FlyoutButtonTemplate button (nothing in
--   Blizzard_PlayerSpells is secure; a click casts through
--   C_SpellBook.CastSpellBookItem), with Icon, Border, IconHighlight,
--   Cooldown and its scripts. Fillers ({ filler = true }, Forever's
--   fillerTemplate) are empty frames.
--   ApplyLayout is the condensed grid's: it shows the view's frames, then
--   lays the view out (viewFrame:Layout), before they are filled in. Init fills the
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
-- minimise(on), measured, openFlyout(i): a flyout opened from the i-th
-- spell frame shown. The shared SpellFlyout is a SecureFrameTemplate
-- frame, and FlyoutPopupMixin:AttachToButton reparents it to the spell's
-- button, while DetatchFromButton only hides it: from then on the spell
-- frame, the view, the paged frame, the book and the window are
-- implicitly protected (with T.implicitProtection), even with the flyout
-- closed. Before that, nothing in the book is protected.
--
-- opts.forever: WoW Forever's game type (Camelot): the category tabs are
-- icon tabs, made again (RemoveAllTabs, then AddTab from the pool) on
-- every refresh before one is picked; the book's art uses the C60 page
-- atlases, its TopBar has no art and no height, and its page corner is
-- hidden on show. Otherwise live: text tabs made once, then shown or
-- hidden per category on every refresh.
return function(T)
    if not T.installPlayerSpells then dofile("tests/lib/playerspells.lua")(T) end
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
                    -- SetSquareMode(true)
                    b.squareMode = true
                    b.Left:Hide(); b.Middle:Hide(); b.Right:Hide()
                    b.LeftActive:Hide(); b.MiddleActive:Hide(); b.RightActive:Hide()
                    b.LeftHighlight:Hide(); b.MiddleHighlight:Hide(); b.RightHighlight:Hide()
                    b.SquareBackground:SetAtlas("spellbook-Tab-Frame-C60")
                    b.SquareBackgroundActive:SetAtlas("spellbook-Tab-Frame-Glow-C60")
                    b.SquareBackgroundActiveGlow:SetAtlas("spellbook-Tab-Frame-glow-gradient-C60")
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

        -------------------------------------------------------------------
        -- The book: the SpellBookFrame page of the window the talent
        -- skin's mock makes (tests/lib/playerspells.lua).
        -------------------------------------------------------------------
        local book
        local window = T.installPlayerSpells({ forever = opts.forever, spellBook = function(w)
            book = frame("Frame", w, 5100)
            book.shown = false
            return book
        end })
        made.window = window
        made.book = book
        book.activeTab = false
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
            OUTFIT = { initFunc = _G.SpellBookItemMixin.Init },
            FILLER = {},
        }
        local pools = { HEADER = { free = {}, all = {} }, SPELL = { free = {}, all = {} },
            OUTFIT = { free = {}, all = {} }, FILLER = { free = {}, all = {} } }
        local function kindOf(data)
            return data.header and "HEADER" or data.filler and "FILLER" or data.outfit and "OUTFIT" or "SPELL"
        end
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
                if kind == "HEADER" then f = newHeader()
                elseif kind == "FILLER" then f = sealed(frame("Frame", paged.View1, 5103))
                else f = newSpell() end
                pool.all[#pool.all + 1] = f
            end
            return f
        end

        -- PagedContentFrameBaseMixin, copied onto the paged frame.
        local mixin = _G.PagedContentFrameBaseMixin
        -- PagedCondensedVerticalGridContentFrameMixin:ApplyLayout: the
        -- frames shown first, then the view lays them out (Layout).
        function mixin.ApplyLayout(_, layoutFrames, viewFrame)
            for _, f in ipairs(layoutFrames) do f:Show() end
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
                    local f = acquire(kindOf(data))
                    f:SetParent(view)
                    layoutFrames[#layoutFrames + 1] = f
                    made.data[f] = data
                end
                self:ApplyLayout(layoutFrames, view)
                for _, f in ipairs(layoutFrames) do
                    local data = made.data[f]
                    local init = Templates[kindOf(data)].initFunc
                    if init then init(f, data) end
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
        -- UpdateAllSpellData. Forever (Camelot): CreateCategoryMixins makes
        -- the tabs again, then SetTab(GetTab()) picks the active one. Live:
        -- each category's tab shown or hidden (SetTabShown), a new tab
        -- picked only when the active one went away (or none was picked
        -- yet: OnShow's ResetToFirstAvailableTab), else the page shown
        -- again as it is.
        local function refresh()
            if opts.forever then
                sys:RemoveAllTabs()
                for _, c in ipairs(categories()) do
                    if c.available ~= false then sys:AddTab(nil, c.icon or 136243) end
                end
                local id = book.activeTab or 1
                if not sys.tabs[id] then id = 1 end
                sys:SetTab(id)
                return
            end
            for i, c in ipairs(categories()) do
                if not sys.tabs[i] then sys:AddTab(c.name) end
                sys:SetTabShown(i, c.available ~= false)
            end
            local id = book.activeTab
            local c = id and categories()[id]
            if not c or c.available == false then
                sys:SetTab(1)
            else
                paged:DisplayViewsForCurrentPage()
            end
        end
        -- OnLoad: the categories' tabs (live; Forever makes them on show).
        if not opts.forever then
            for _, c in ipairs(categories()) do sys:AddTab(c.name) end
        end
        sealed(sys)
        sealed(book)

        -- The window opened on the spellbook page (its SetTab shows the
        -- page), then the book's OnShow.
        made.open = function()
            T.talents.open(T.talents.TAB.SPELLBOOK)
            T.secure(function()
                if opts.forever then book.BookCornerFlipbook:Hide() end
                refresh()
            end)
        end
        made.close = T.talents.close
        made.openFlyout = function(i)
            local s = {}
            for _, f in ipairs(pools.SPELL.all) do if f:IsShown() then s[#s + 1] = f end end
            local button = s[i or 1].Button
            local fly = _G.SpellFlyout
            if not fly then
                fly = frame("Frame", UIParent, 5, "SpellFlyout")
                fly.protected = true
                fly.template = "SecureFrameTemplate"
                fly.shown = false
                sealed(fly)
            end
            T.secure(function()
                fly:SetParent(button) -- AttachToButton
                fly:Show()
                fly:Hide() -- DetatchFromButton: hidden, still parented
            end)
            made.flyout = fly
            return fly
        end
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
        made.outfits = function() return pools.OUTFIT.all end
        made.fillers = function() return pools.FILLER.all end
        made.headers = function() return pools.HEADER.all end
        return window
    end
end
