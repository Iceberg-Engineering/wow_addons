-- A mock of the game's damage meter, for the damage meter skin (roadmap
-- 5.5). Load it after tests/lib/wow.lua:
--
--   local T = dofile("tests/lib/wow.lua")
--   dofile("tests/lib/damagemeter.lua")(T)
--   T.installDamageMeter(opts)
--
-- Built from the forever client's own Blizzard_DamageMeter (2026-11-25):
-- DamageMeter.xml and .lua, DamageMeterSessionWindow.xml and .lua,
-- DamageMeterSourceWindow.xml and .lua, DamageMeterEntry.xml and .lua (the
-- Camelot override only turns off classification marks), with
-- Blizzard_SharedXML's ScrollBox.lua and ScrollBoxListView.lua for the
-- pools.
--
-- DamageMeter (an Edit Mode system under UIParent): windowDataList (the
--   game's { damageMeterType, sessionWindow, ... } per window index, 1 to
--   3), SetupSessionWindow(index, windowData) (makes the window the first
--   time, named DamageMeterSessionWindow<index>, then sets its class
--   colour, bar height, text scale, alpha, icons, background alpha and
--   style, and shows it), ShowNewSecondarySessionWindow, HideSessionWindow,
--   ForEachSessionWindow, and the Edit Mode setters SetStyle,
--   SetBackgroundAlpha, SetTextScale and SetUseClassColor, which pass the
--   setting to every window.
-- A session window: Header (BACKGROUND texture, atlas ui-damagemeters-
--   header-bar), SessionTimer (GameFontNormalMed1), MinimizeButton,
--   SettingsDropdown (with Icon), SessionDropdown.SessionName and
--   DamageMeterTypeDropdown.TypeName (GameFontNormalMed1, with Arrow), and
--   MinimizeContainer: Background (atlas damagemeters-background, alpha 0
--   until UpdateBackground), NotActive, ScrollBox (ScrollTarget, the bars'
--   parent), LocalPlayerEntry (a bar, hidden), ScrollBar, ResizeButton,
--   SourceWindow. Methods: SetupEntry (on acquire when not set up), InitEntry
--   (Init and the bar's OnClick, which opens the breakdown), Refresh (a new
--   data provider when the count changed, else InitEntry on each bar shown,
--   as UpdateExistingDataProvider), SetStyle, SetBackgroundAlpha,
--   UpdateBackground (the Background's alpha), SetTextScale,
--   SetUseClassColor, SetMinimized, SetSessionDuration (the timer's text),
--   ShowSourceWindow.
-- The source window (strata HIGH, hidden): Background (atlas common-
--   dropdown-bg), ScrollBox with its own pool of spell bars, whose
--   initializer calls Init, SetUseClassColor, SetBarHeight, SetTextScale,
--   SetShowBarIcons, SetStyle and SetBackgroundAlpha on every acquire.
-- A bar (DamageMeterEntryTemplate, a Button): Icon (a frame) with Icon.Icon,
--   StatusBar (fill atlas UI-HUD-CoolDownManager-Bar) with Background,
--   BackgroundEdge (BackgroundRegions), Value and Name (NumberFontNormal).
--   Init sets the name and amount text (secrets with W.damageSecret), the
--   bar's min, max and value (secrets too) and its colour through the
--   fill texture's vertex colour (RAID_CLASS_COLORS, set only when it
--   changes: DamageMeterEntryMixin:SetStatusBarColor); SetStyle calls
--   UpdateBackground (alpha 1 on BackgroundRegions) then UpdateStyle (the
--   Background's atlas per style, BackgroundEdge shown or not).
-- The ScrollBox's Update (ScrollBoxListMixin:Update, copied onto the
--   frame): releases bars out of view to the pool (hidden), acquires the
--   ones in view (the acquired callback first, then the initializers), as
--   AcquireInternal and InvokeInitializers do.
-- Textures here act as the client's: SetColorTexture, SetTexture and
--   SetAtlas each replace what the texture shows (flat, file or atlas),
--   and none of them changes the vertex colour. A bar's
--   SetStatusBarTexture replaces its fill (atlas or file) and puts the
--   bar's own colour (white) back on it, so a skin that calls it without
--   setting the colour again loses the game's class colour.
--
-- All of it the game's own code changes, inside T.secure. T.damageMeter:
-- frames, keys, meter, window(i), bars(i) (the bars window i shows, in
-- order), sourceBars(i), set(i, sources) (each { name, class, amount };
-- the game's DAMAGE_METER_COMBAT_SESSION_UPDATED), scroll(i, offset),
-- openSource(i, n, spells) (a click on bar n: the breakdown, with spells
-- as sources), refreshSource(i) (the breakdown's Refresh), newWindow() (the meter's settings: show a new window),
-- style(s), bgAlpha(a), textScale(s), minimize(i, on), timer(i, seconds).
-- T.world.damageSecret: amounts, names and bar values are secrets (WoW
-- Forever in combat).
return function(T)
    local newObject, Secret = T.newObject, T.Secret
    local VISIBLE = 6
    local STYLE = { Default = 0, Bordered = 1, Thin = 2, FullBackground = 3 }

    function T.installDamageMeter()
        local W = T.world
        local made = { frames = {}, keys = {}, windows = {}, statusBarTextureCalls = 0 }
        T.damageMeter = made
        local kit = T.mockKit(made)
        local game, sealed = kit.game, kit.sealed
        -- The game's own code writing a field (its own, allowed).
        local function set(f, k, v)
            f[k] = v
            made.keys[f] = made.keys[f] or {}
            made.keys[f][k] = true
        end
        for _, name in ipairs({ "NumberFontNormal", "GameFontNormalMed1" }) do kit.fontObject(name) end
        _G.Enum = _G.Enum or {}
        _G.Enum.DamageMeterStyle = STYLE
        _G.RAID_CLASS_COLORS = _G.RAID_CLASS_COLORS or {}
        for class, c in pairs({ WARRIOR = { 0.78, 0.61, 0.43 }, MAGE = { 0.25, 0.78, 0.92 }, PRIEST = { 1, 1, 1 } }) do
            if not rawget(_G.RAID_CLASS_COLORS, class) then
                rawset(_G.RAID_CLASS_COLORS, class, { r = c[1], g = c[2], b = c[3], GetRGB = function(self) return self.r, self.g, self.b end })
            end
        end
        local DEFAULT_COLOUR = { r = 0.5, g = 0.5, b = 0.5, GetRGB = function(self) return self.r, self.g, self.b end }

        local function text(parent, object)
            local fs = game(newObject("FontString", nil, parent))
            fs.layer = "OVERLAY"
            fs:SetFontObject(_G[object])
            local c = _G[object].textColor -- the font object's Color
            fs.textColor = { c[1], c[2], c[3], c[4] }
            return sealed(fs)
        end
        -- A texture as the client's: one of flat colour, file or atlas.
        local function texture(parent, layer, atlas)
            local t = game(newObject("Texture", nil, parent))
            t.layer = layer
            t.atlas = atlas
            t.SetColorTexture = function(self, r, g, b, a) self.flat, self.atlas, self.texture = { r, g, b, a }, nil, nil end
            t.SetTexture = function(self, file) self.texture, self.atlas, self.flat = file, nil, nil end
            t.SetAtlas = function(self, a) self.atlas, self.texture, self.flat = a, nil, nil end
            T.widgetMethods(t)
            return sealed(t)
        end
        local function frame(kind, parent, name)
            return game(newObject(kind, name, parent))
        end
        local function scrollBox(parent)
            local box = frame("Frame", parent)
            box.ScrollTarget = sealed(frame("Frame", box))
            return box
        end

        -----------------------------------------------------------------
        -- DamageMeterEntryMixin (with the source and spell mixins' Init)
        -----------------------------------------------------------------
        local Entry = {}
        function Entry:UpdateBackground()
            for _, r in ipairs(self.StatusBar.BackgroundRegions) do r:SetAlpha(1) end
        end
        function Entry:UpdateStyle()
            local bordered = self.style == STYLE.Bordered
            self.StatusBar.Background:SetAtlas(bordered and "UI-HUD-CoolDownManager-Bar-BG" or "ui-damagemeters-bar-shadowbg")
            self.StatusBar.BackgroundEdge:SetShown(not bordered)
            self.Icon:SetShown(self.showBarIcons == true)
        end
        function Entry:SetStyle(style)
            set(self, "style", style)
            self:UpdateBackground()
            self:UpdateStyle()
        end
        function Entry:SetBackgroundAlpha(a)
            set(self, "backgroundAlpha", a)
            self:UpdateBackground()
        end
        function Entry:SetTextScale(s)
            self.StatusBar.Name:SetTextScale(s)
            self.StatusBar.Value:SetTextScale(s)
        end
        function Entry:SetBarHeight(h) self:SetHeight(h) end
        function Entry:SetShowBarIcons(on)
            set(self, "showBarIcons", on == true)
            self:UpdateStyle()
        end
        function Entry:SetStatusBarColor(color)
            if color ~= self.statusBarColor then
                set(self, "statusBarColor", color)
                self.StatusBar:GetStatusBarTexture():SetVertexColor(color:GetRGB())
            end
        end
        -- GetDesiredBarColor: the class colour, else the default.
        local function desired(self, class)
            return self.isClassColorDesired and class and rawget(_G.RAID_CLASS_COLORS, class) or DEFAULT_COLOUR
        end
        function Entry:SetUseClassColor(on)
            set(self, "isClassColorDesired", on)
            self:SetStatusBarColor(desired(self, self.classFilename))
        end
        function Entry:Init(source)
            set(self, "classFilename", source.class)
            set(self, "index", source.index)
            local amount, name = source.amount, source.name
            if W.damageSecret then amount, name = Secret.new(amount), Secret.new(name) end
            -- UpdateIcon, UpdateName, UpdateValue, UpdateStatusBar,
            -- UpdateStatusBarColor.
            self.Icon.Icon:SetAtlas("classicon-" .. tostring(source.class):lower())
            self.StatusBar.Name:SetText(name)
            self.StatusBar.Value:SetText(amount)
            self.StatusBar:SetMinMaxValues(0, W.damageSecret and Secret.new(source.max or 100) or (source.max or 100))
            self.StatusBar:SetValue(amount)
            self:SetStatusBarColor(desired(self, source.class))
        end

        local function entry(parent, template)
            local e = frame("Button", parent)
            e.template = template
            e.height = 24
            local icon = frame("Frame", e)
            icon.width, icon.height = 24, 24
            icon.Icon = texture(icon, "ARTWORK")
            icon.Icon:SetTexCoord(0.0625, 0.9, 0.0626, 0.9)
            e.Icon = sealed(icon)
            local bar = frame("StatusBar", e)
            local fill = texture(bar, "ARTWORK", "UI-HUD-CoolDownManager-Bar")
            bar.barTexture = fill
            bar.Background = texture(bar, "BACKGROUND", "ui-damagemeters-bar-shadowbg")
            bar.BackgroundEdge = texture(bar, "OVERLAY", "ui-damagemeters-bar-shadowedge")
            bar.BackgroundRegions = { bar.Background, bar.BackgroundEdge }
            bar.Value = text(bar, "NumberFontNormal")
            bar.Name = text(bar, "NumberFontNormal")
            -- The client: the fill replaced (an atlas name or a file path),
            -- and the bar's own colour (white: the game never calls
            -- SetStatusBarColor) put on it.
            bar.SetStatusBarTexture = function(self, art)
                made.statusBarTextureCalls = made.statusBarTextureCalls + 1
                local t = self.barTexture
                if type(art) == "string" and not art:find("\\", 1, true) then
                    t.atlas, t.texture = art, nil
                else
                    t.texture, t.atlas = art, nil
                end
                t.flat = nil
                t.color = { 1, 1, 1, 1 }
            end
            T.widgetMethods(bar)
            e.StatusBar = sealed(bar)
            _G.Mixin(e, Entry)
            -- Fields the mixin sets at run time.
            sealed(e)
            for _, k in ipairs({ "hasBeenSetup", "style", "backgroundAlpha", "showBarIcons", "statusBarColor",
                "isClassColorDesired", "classFilename", "index" }) do
                made.keys[e][k] = true
            end
            return e
        end

        -----------------------------------------------------------------
        -- ScrollBoxListMixin:Update with a ScrollBoxListView pool
        -----------------------------------------------------------------
        -- acquired(frame, new): the box's OnAcquiredFrame callbacks;
        -- init(frame, data): the view's element initializer.
        local function pooled(box, template, acquired, init)
            local pool, shown = {}, {}
            box.offset = 0
            box.Update = function(self)
                T.secure(function()
                    local dp = self.dataProvider or {}
                    local first, last = self.offset + 1, math.min(#dp, self.offset + VISIBLE)
                    for i = #shown, 1, -1 do
                        local fr = shown[i]
                        if not (fr.data and fr.data.index >= first and fr.data.index <= last and dp[fr.data.index] == fr.data) then
                            fr:Hide()
                            table.remove(shown, i)
                            pool[#pool + 1] = fr
                            set(fr, "hasBeenSetup", false) -- the released callback
                        end
                    end
                    local inits = {}
                    for n = first, last do
                        local have = false
                        for _, fr in ipairs(shown) do if fr.data == dp[n] then have = true end end
                        if not have then
                            local fr = table.remove(pool)
                            local new = fr == nil
                            fr = fr or entry(self.ScrollTarget, template)
                            made.keys[fr].data = true
                            fr.data = dp[n]
                            fr:Show()
                            shown[#shown + 1] = fr
                            acquired(fr, new)
                            inits[#inits + 1] = fr
                        end
                    end
                    for _, fr in ipairs(inits) do init(fr, fr.data) end
                end)
            end
            box.SetDataProvider = function(self, dp)
                set(self, "dataProvider", dp)
                self:Update()
            end
            -- Shown bars, in order.
            box.Shown = function()
                local out = {}
                for _, fr in ipairs(shown) do out[#out + 1] = fr end
                table.sort(out, function(a, b) return a.data.index < b.data.index end)
                return out
            end
            made.keys[box] = made.keys[box] or {}
            made.keys[box].dataProvider, made.keys[box].offset = true, true
        end

        -----------------------------------------------------------------
        -- DamageMeterSourceWindowMixin
        -----------------------------------------------------------------
        local function sourceWindow(parent, owner)
            local s = frame("Frame", parent)
            s.shown = false
            s.strata = "HIGH"
            s.Background = texture(s, "BACKGROUND", "common-dropdown-bg")
            s.ScrollBox = scrollBox(s)
            s.ScrollBar = sealed(frame("Frame", s))
            s.ResizeButton = sealed(frame("Button", s))
            s.ResizeButton.alpha = 0
            s.CloseButton = sealed(frame("Button", s))
            pooled(s.ScrollBox, "DamageMeterSpellEntryTemplate", function() end, function(fr, data)
                fr:Init(data)
                fr:SetUseClassColor(owner.useClassColor)
                fr:SetBarHeight(owner.barHeight)
                fr:SetTextScale(owner.textScale)
                fr:SetShowBarIcons(true)
                fr:SetStyle(owner.style)
                fr:SetBackgroundAlpha(owner.backgroundAlpha)
            end)
            sealed(s.ScrollBox)
            return sealed(s)
        end

        -----------------------------------------------------------------
        -- DamageMeterSessionWindowMixin
        -----------------------------------------------------------------
        local Window = {}
        function Window:SetupEntry(fr)
            set(fr, "hasBeenSetup", true)
            fr:SetUseClassColor(self.useClassColor)
            fr:SetBarHeight(self.barHeight)
            fr:SetTextScale(self.textScale)
            fr:SetShowBarIcons(true)
            fr:SetStyle(self.style)
            fr:SetBackgroundAlpha(self.backgroundAlpha)
            fr:EnableMouse(true)
        end
        function Window:InitEntry(fr, data)
            fr:Init(data)
            fr:SetScript("OnClick", function() self:ShowSourceWindow(data) end)
        end
        function Window:Refresh()
            local box = self.MinimizeContainer.ScrollBox
            local dp = {}
            for i, src in ipairs(self.sources or {}) do
                dp[i] = { index = i, name = src.name, class = src.class, amount = src.amount, max = self.sources[1].amount }
            end
            local current = box.dataProvider
            if current and #current == #dp and #dp > 0 then
                -- UpdateExistingDataProvider: the same tables, new values.
                for i, d in ipairs(dp) do
                    for k, v in pairs(d) do current[i][k] = v end
                end
                for _, fr in ipairs(box.Shown()) do self:InitEntry(fr, fr.data) end
            else
                box:SetDataProvider(dp)
            end
            self.MinimizeContainer.NotActive:SetText(#dp == 0 and "No avoidable damage yet." or nil)
        end
        function Window:ShowSourceWindow(data)
            local s = self.MinimizeContainer.SourceWindow
            set(s, "source", data)
            s:Show()
            s.ScrollBox:SetDataProvider(made.spells or {})
        end
        function Window:UpdateBackground()
            self.MinimizeContainer.Background:SetAlpha(self.backgroundAlpha)
        end
        function Window:SetStyle(style)
            set(self, "style", style)
            for _, fr in ipairs(self.MinimizeContainer.ScrollBox.Shown()) do fr:SetStyle(style) end
            for _, fr in ipairs(self.MinimizeContainer.SourceWindow.ScrollBox.Shown()) do fr:SetStyle(style) end
            self:UpdateBackground()
        end
        function Window:SetBackgroundAlpha(a)
            set(self, "backgroundAlpha", a)
            for _, fr in ipairs(self.MinimizeContainer.ScrollBox.Shown()) do fr:SetBackgroundAlpha(a) end
            self:UpdateBackground()
        end
        function Window:SetTextScale(s)
            set(self, "textScale", s)
            for _, fr in ipairs(self.MinimizeContainer.ScrollBox.Shown()) do fr:SetTextScale(s) end
        end
        function Window:SetUseClassColor(on)
            set(self, "useClassColor", on)
            for _, fr in ipairs(self.MinimizeContainer.ScrollBox.Shown()) do fr:SetUseClassColor(on) end
        end
        function Window:SetMinimized(on)
            set(self, "isMinimized", on)
            self.MinimizeContainer:SetShown(not on)
        end
        function Window:SetSessionDuration(seconds)
            self.SessionTimer:SetText(seconds and seconds ~= 0 and ("[%d:%02d] "):format(math.floor(seconds / 60), seconds % 60) or "")
        end

        local function sessionWindow(owner, index)
            local w = frame("Frame", owner, "DamageMeterSessionWindow" .. index)
            w.Header = texture(w, "BACKGROUND", "ui-damagemeters-header-bar")
            w.Header.height = 32
            w.SessionTimer = text(w, "GameFontNormalMed1")
            w.MinimizeButton = sealed(frame("Button", w))
            local settings = frame("Button", w)
            settings.Icon = texture(settings, "ARTWORK", "common-dropdown-a-button-settings-shadowless")
            w.SettingsDropdown = sealed(settings)
            local session = frame("Button", w)
            session.SessionName = text(session, "GameFontNormalMed1")
            w.SessionDropdown = sealed(session)
            local kind = frame("Button", w)
            kind.Arrow = texture(kind, "ARTWORK", "common-dropdown-a-arrow")
            kind.TypeName = text(kind, "GameFontNormalMed1")
            w.DamageMeterTypeDropdown = sealed(kind)
            local box = frame("Frame", w)
            box.Background = texture(box, "BACKGROUND", "damagemeters-background")
            box.Background.alpha = 0
            box.NotActive = text(box, "GameFontNormalMed1")
            box.ScrollBox = scrollBox(box)
            box.LocalPlayerEntry = entry(box, "DamageMeterSourceEntryTemplate")
            box.LocalPlayerEntry.shown = false
            box.ScrollBar = sealed(frame("Frame", box))
            box.ScrollBar.alpha = 0.3
            box.ResizeButton = sealed(frame("Button", box))
            box.SourceWindow = sourceWindow(box, w)
            w.MinimizeContainer = box
            _G.Mixin(w, Window)
            pooled(box.ScrollBox, "DamageMeterSourceEntryTemplate", function(fr)
                if not fr.hasBeenSetup then w:SetupEntry(fr) end
            end, function(fr, data) w:InitEntry(fr, data) end)
            sealed(box.ScrollBox)
            sealed(box)
            sealed(w)
            for _, k in ipairs({ "style", "backgroundAlpha", "textScale", "useClassColor", "barHeight", "isMinimized",
                "sources", "owner", "index" }) do
                made.keys[w][k] = true
            end
            T.gameScript(w, "OnShow", function(self) self:Refresh() end)
            made.windows[index] = w
            return w
        end

        -----------------------------------------------------------------
        -- DamageMeterMixin
        -----------------------------------------------------------------
        local m = frame("Frame", UIParent, "DamageMeter")
        m.width, m.height = 400, 200
        m.windowDataList = {}
        m.style, m.backgroundAlpha, m.textScale, m.useClassColor, m.barHeight = STYLE.Default, 1, 1, true, 25
        function m:SetupSessionWindow(index, data)
            local w = data.sessionWindow or sessionWindow(self, index)
            if not data.sessionWindow then data.sessionWindow = w end
            set(w, "owner", self)
            set(w, "index", index)
            w:SetUseClassColor(self.useClassColor)
            set(w, "barHeight", self.barHeight)
            w:SetTextScale(self.textScale)
            w:SetBackgroundAlpha(self.backgroundAlpha)
            w:SetStyle(self.style)
            w:SetFrameLevel(index)
            w:Show()
            w:Refresh()
        end
        function m:ForEachSessionWindow(fn)
            for _, d in pairs(self.windowDataList) do
                if d.sessionWindow then fn(d.sessionWindow) end
            end
        end
        function m:ShowNewSecondarySessionWindow()
            for i = 2, 3 do
                local d = self.windowDataList[i]
                if not d then
                    d = { damageMeterType = 0 }
                    self.windowDataList[i] = d
                end
                if not d.sessionWindow or not d.sessionWindow:IsShown() then
                    self:SetupSessionWindow(i, d)
                    return
                end
            end
        end
        function m:SetStyle(s)
            set(self, "style", s)
            self:ForEachSessionWindow(function(w) w:SetStyle(s) end)
        end
        function m:SetBackgroundAlpha(a)
            set(self, "backgroundAlpha", a)
            self:ForEachSessionWindow(function(w) w:SetBackgroundAlpha(a) end)
        end
        function m:SetTextScale(s)
            set(self, "textScale", s)
            self:ForEachSessionWindow(function(w) w:SetTextScale(s) end)
        end
        function m:SetUseClassColor(on)
            set(self, "useClassColor", on)
            self:ForEachSessionWindow(function(w) w:SetUseClassColor(on) end)
        end
        sealed(m)
        made.keys[m].isEditing = true
        made.meter = m
        -- OnLoad: InitializeWindowDataList, the primary window.
        T.secure(function()
            m.windowDataList[1] = { damageMeterType = 0 }
            m:SetupSessionWindow(1, m.windowDataList[1])
        end)

        function made.window(i) return made.windows[i or 1] end
        function made.bars(i) return made.windows[i or 1].MinimizeContainer.ScrollBox.Shown() end
        function made.sourceBars(i) return made.windows[i or 1].MinimizeContainer.SourceWindow.ScrollBox.Shown() end
        -- DAMAGE_METER_COMBAT_SESSION_UPDATED for window i.
        function made.set(i, sources)
            T.secure(function()
                local w = made.windows[i or 1]
                set(w, "sources", sources)
                w:Refresh()
            end)
        end
        function made.scroll(i, offset)
            T.secure(function()
                local box = made.windows[i or 1].MinimizeContainer.ScrollBox
                box.offset = offset
                box:Update()
            end)
        end
        -- A click on bar n of window i: the breakdown, with spells.
        function made.openSource(i, n, spells)
            made.spells = {}
            for k, s in ipairs(spells) do
                made.spells[k] = { index = k, name = s.name, class = s.class or "MAGE", amount = s.amount, max = spells[1].amount }
            end
            T.secure(function()
                local fr = made.bars(i)[n]
                fr.scripts.OnClick(fr, "LeftButton")
            end)
        end
        -- The breakdown's Refresh (DamageMeterSourceWindowMixin:Refresh, on
        -- every session update while it is open): a new data provider, so
        -- the pool's bars are released and initialised again (SetStyle,
        -- UpdateBackground).
        function made.refreshSource(i)
            local fresh = {}
            for k, d in ipairs(made.spells or {}) do
                fresh[k] = {}
                for key, v in pairs(d) do fresh[k][key] = v end
            end
            made.spells = fresh
            T.secure(function() made.windows[i or 1].MinimizeContainer.SourceWindow.ScrollBox:SetDataProvider(fresh) end)
        end
        function made.newWindow() T.secure(function() m:ShowNewSecondarySessionWindow() end) end
        function made.style(s) T.secure(function() m:SetStyle(STYLE[s]) end) end
        function made.bgAlpha(a) T.secure(function() m:SetBackgroundAlpha(a) end) end
        function made.textScale(s) T.secure(function() m:SetTextScale(s) end) end
        function made.classColours(on) T.secure(function() m:SetUseClassColor(on) end) end
        function made.minimize(i, on) T.secure(function() made.windows[i or 1]:SetMinimized(on) end) end
        function made.timer(i, seconds) T.secure(function() made.windows[i or 1]:SetSessionDuration(seconds) end) end
        return made
    end
end
