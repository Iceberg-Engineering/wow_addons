-- The host contract (docs/fathom/DESIGN.md, "Host interface"), run against
-- both hosts: Fathom's (Fathom/Host.lua) and the standalone builds'
-- (Standalone/Host.lua), each for an account-wide and a per-character
-- module. One module source runs on either, so anything a module may rely
-- on is checked here for both. Also checks that the standalone RaidSage
-- theme (colours, fonts, the non-Latin font switch) matches Fathom's
-- (roadmap R1.7).
local T = dofile("tests/lib/wow.lua")

local DEFAULTS = { tabs = 3, list = { 1, 2 }, nested = { on = true }, size = 10 }
local DATA = { history = {} }

-- Each kind: make(limits, stored) starts a fresh world (stored: the
-- module's saved settings) and returns the host and its addon's ns; fire(ns, host, event) sends a host event; pages(ns, host)
-- is where AddSettingsPage records pages.
local function fathom(key)
    return {
        name = "Fathom (" .. key .. ")",
        make = function(limits, stored)
            T.reset()
            if stored then
                T.world.sv = key == "Larder" and { FathomCharDB = { char = { [key] = stored } } }
                    or { FathomDB = { global = { [key] = stored } } }
            end
            local ns = T.loadAddon("Fathom")
            return ns.NewHost(key, { defaults = DEFAULTS, dataDefaults = DATA, limits = limits }), ns
        end,
        fire = function(ns, _, event, ...) ns.bus.Fire(event, ...) end,
        pages = function(ns) return ns.settingsPages end,
    }
end
local function standalone(scope)
    return {
        name = "standalone (" .. scope .. ")",
        make = function(limits, stored)
            T.reset()
            local ns = {}
            assert(loadfile("Standalone/Host.lua"))("Chinwag", ns)
            if stored then _G[scope == "character" and "ChinwagTestCharDB" or "ChinwagTestDB"] = stored end
            local host = ns.NewStandaloneHost({ key = "Chat", title = "Chinwag", scope = scope,
                savedVar = "ChinwagTestDB", charVar = "ChinwagTestCharDB",
                defaults = DEFAULTS, dataDefaults = DATA, limits = limits })
            return host, ns
        end,
        fire = function(_, host, event, ...) host:Fire(event, ...) end,
        pages = function(_, host) return host.pages end,
        -- The saved tables: settings by scope, data always per character.
        tables = function()
            return scope == "character" and _G.ChinwagTestCharDB or _G.ChinwagTestDB, _G.ChinwagTestCharDB
        end,
    }
end
local HOSTS = { fathom("Chat"), fathom("Larder"), standalone("global"), standalone("character") }

local errors
local function catchErrors()
    errors = {}
    _G.geterrorhandler = function() return function(e) errors[#errors + 1] = e end end
end

for _, kind in ipairs(HOSTS) do
    local function name(words) return kind.name .. " host: " .. words end

    -- Fields a module reads.
    local host = kind.make()
    T.check(type(host.key) == "string", name("key"))
    T.check(type(host.prefix) == "string" and host.prefix ~= "", name("prefix for global names"))
    T.check(type(host.title) == "string", name("title"))
    T.eq(host.isFathom, kind.name:find("Fathom", 1, true) == 1, name("isFathom"))
    for _, method in ipairs({ "GetDB", "GetCharDB", "Theme", "SetFont", "Color", "AddSettingsPage", "AddMovable",
        "FrameTextScale", "FontFile", "On", "Off", "OnReady", "OnLogout", "RunOutOfCombat", "Print", "SetLimits" }) do
        T.check(type(host[method]) == "function", name("has " .. method))
    end
    T.eq(host.L["Some text"], "Some text", name("L gives the English until a translation exists"))
    local named = host.L["Open {name}, {name}'s"]
    T.check(not named:find("{", 1, true) and named:match("^Open (%w+), %1's$") ~= nil,
        name("L fills {name} with the addon's name"))
    T.eq(rawget(host.L, "Open {name}, {name}'s"), named, name("L keeps the filled text"))

    -- READY and OnReady: callbacks queued before login run at login, in
    -- order, before READY; an error in one doesn't stop the rest.
    host = kind.make()
    catchErrors()
    local ran = {}
    host:OnReady(function() ran[#ran + 1] = "a" end)
    host:OnReady(function() error("boom") end)
    host:OnReady(function() ran[#ran + 1] = "b" end)
    host:On("READY", function(self) ran[#ran + 1] = self == host and "READY" or "READY(wrong self)" end)
    T.eq(#ran, 0, name("OnReady waits for login"))
    T.login()
    T.eq(table.concat(ran, ","), "a,b,READY", name("queued callbacks run at login, then READY"))
    T.eq(#errors, 1, name("a failing callback is reported, not thrown"))
    T.login() -- a second PLAYER_LOGIN (never happens, but mustn't rerun the queue)
    local queuedRuns = 0
    for _, v in ipairs(ran) do if v == "a" or v == "b" then queuedRuns = queuedRuns + 1 end end
    T.eq(queuedRuns, 2, name("queued callbacks run once"))
    ran = {}
    host:OnReady(function() ran[#ran + 1] = "late" end)
    T.eq(ran[1], "late", name("OnReady after login runs at once"))
    T.check(pcall(host.OnReady, host, function() error("late boom") end), name("an erroring OnReady after login doesn't throw"))
    T.eq(#errors, 2, name("and is reported"))

    -- Handlers: an error in one doesn't stop the next; Off during the event
    -- stops this host's remaining handlers for that event only.
    host = kind.make()
    catchErrors()
    ran = {}
    host:On("READY", function() error("first") end)
    host:On("READY", function() ran[#ran + 1] = "second" end)
    T.login()
    T.eq(table.concat(ran, ","), "second", name("an erroring handler doesn't stop the next"))
    T.eq(#errors, 1, name("handler error reported"))
    local ns
    host, ns = kind.make()
    ran = {}
    host:On("THEME_CHANGED", function(self, theme)
        ran[#ran + 1] = (self == host and theme == host:Theme()) and "theme" or "theme(wrong args)"
    end)
    host:On("READY", function(self)
        ran[#ran + 1] = "one"
        self:Off("READY")
    end)
    host:On("READY", function() ran[#ran + 1] = "two" end)
    T.login()
    T.eq(table.concat(ran, ","), "one", name("Off during the event skips the remaining handlers"))
    kind.fire(ns, host, "READY")
    T.eq(table.concat(ran, ","), "one", name("Off removed the event's handlers"))
    kind.fire(ns, host, "THEME_CHANGED", host:Theme())
    T.eq(table.concat(ran, ","), "one,theme", name("Off leaves other events' handlers"))

    -- The combat queue.
    host = kind.make()
    catchErrors()
    T.login()
    ran = {}
    T.eq(host:RunOutOfCombat(function() ran[#ran + 1] = "now" end), true, name("runs at once out of combat"))
    T.check(pcall(host.RunOutOfCombat, host, function() error("now boom") end), name("an erroring call out of combat doesn't throw"))
    T.eq(#errors, 1, name("and is reported"))
    T.enterCombat()
    T.eq(host:RunOutOfCombat(function() ran[#ran + 1] = "a" end), false, name("queued in combat"))
    T.eq(host:RunOutOfCombat(function() ran[#ran + 1] = "k-old" end, "k"), false, name("keyed call queued"))
    host:RunOutOfCombat(function() error("queued error") end)
    host:RunOutOfCombat(function() ran[#ran + 1] = "b" end)
    T.eq(host:RunOutOfCombat(function() ran[#ran + 1] = "k-new" end, "k"), false, name("a repeated key is still queued"))
    T.eq(table.concat(ran, ","), "now", name("nothing runs in combat"))
    T.leaveCombat()
    T.eq(table.concat(ran, ","), "now,a,k-new,b", name("flush in order; a repeated key replaces the call and keeps its place"))
    T.eq(#errors, 2, name("an erroring queued call doesn't stop the flush"))
    T.leaveCombat()
    T.eq(#ran, 4, name("each queued call runs once"))
    -- Running a key out of combat drops the stale queued call.
    ran = {}
    T.enterCombat()
    host:RunOutOfCombat(function() ran[#ran + 1] = "stale" end, "s")
    T.world.combat = false -- combat over, the event not yet delivered
    host:RunOutOfCombat(function() ran[#ran + 1] = "fresh" end, "s")
    T.leaveCombat()
    T.eq(table.concat(ran, ","), "fresh", name("running a key out of combat drops the queued one"))
    -- A call queued during the flush (out of combat) runs at once.
    ran = {}
    T.enterCombat()
    host:RunOutOfCombat(function()
        ran[#ran + 1] = "outer"
        host:RunOutOfCombat(function() ran[#ran + 1] = "inner" end)
    end)
    T.leaveCombat()
    T.eq(table.concat(ran, ","), "outer,inner", name("a call made while flushing runs straight away"))
    -- Combat starting again mid-flush stops the flush; the rest wait, in
    -- order, for the next end of combat.
    ran = {}
    T.enterCombat()
    host:RunOutOfCombat(function() ran[#ran + 1] = "1" end)
    host:RunOutOfCombat(function()
        ran[#ran + 1] = "2"
        T.world.combat = true -- pulled again
    end)
    host:RunOutOfCombat(function() ran[#ran + 1] = "3" end)
    host:RunOutOfCombat(function() ran[#ran + 1] = "4" end, "late")
    T.leaveCombat()
    -- leaveCombat cleared the flag before the flush; the second call set it.
    T.eq(table.concat(ran, ","), "1,2", name("a flush stops when combat starts again"))
    T.leaveCombat()
    T.eq(table.concat(ran, ","), "1,2,3,4", name("the rest run, in order, when combat ends again"))

    -- Settings: defaults filled in as copies, never shared with the
    -- defaults table or between reads.
    host = kind.make()
    local db = host:GetDB()
    T.eq(db.tabs, 3, name("defaults filled in"))
    db.list[1] = 9
    db.nested.on = false
    T.eq(DEFAULTS.list[1], 1, name("changing a setting never changes the defaults"))
    T.eq(DEFAULTS.nested.on, true, name("nested defaults not shared"))
    T.eq(host:GetDB().list[1], 9, name("a change is kept"))
    db.tabs = 5
    T.eq(host:GetDB().tabs, 5, name("GetDB returns the same settings each time"))
    -- Per-character data, separate from the settings.
    local data = host:GetCharDB()
    T.check(type(data.history) == "table", name("data defaults filled in"))
    data.history[1] = "hi"
    T.eq(host:GetCharDB().history[1], "hi", name("data kept"))
    T.eq(#DATA.history, 0, name("data defaults not shared"))
    T.check(host:GetDB().history == nil, name("data is not in the settings"))
    if kind.tables then
        local settings, charTable = kind.tables()
        T.check(settings and settings.tabs == 5, name("settings saved in the scope's table"))
        T.check(charTable and charTable.data and charTable.data.history[1] == "hi", name("data saved in the character table"))
        local other = settings == _G.ChinwagTestDB and _G.ChinwagTestCharDB or _G.ChinwagTestDB
        T.check(not (other and other.tabs), name("settings not in the other table"))
        T.check(not (_G.ChinwagTestDB and _G.ChinwagTestDB.data), name("data never in the account table"))
    end

    -- Theme: every token; colours as r, g, b, a (alpha too); white for
    -- unknown names.
    local theme = host:Theme()
    for _, token in ipairs({ "bg", "surface", "surface2", "line", "line2", "control", "tint", "text", "muted", "dim",
        "accent", "accentHi", "onAccent", "warn", "bad", "good", "health", "mana" }) do
        local col = theme[token]
        T.check(type(col) == "table" and #col == 4, name("theme has " .. token))
        local r, g, b, a = host:Color(token)
        T.check(col and r == col[1] and g == col[2] and b == col[3] and a == col[4], name("Color(" .. token .. ") with alpha"))
    end
    T.check(theme.fonts and theme.fonts.body and theme.fonts.bodyBold and theme.fonts.head and theme.fonts.mono, name("theme fonts"))
    local r, g, b, a = host:Color("nope")
    T.check(r == 1 and g == 1 and b == 1 and a == 1, name("unknown colour is white"))
    -- SetFont: the theme's file for the kind, the size asked for or the
    -- theme's.
    local fs = CreateFrame("Frame"):CreateFontString()
    host:SetFont(fs, "head", 14)
    local file, size = fs:GetFont()
    T.eq(file, theme.fonts.head, name("SetFont uses the theme's font for the kind"))
    T.eq(size, 14, name("SetFont uses the size asked for"))
    host:SetFont(fs)
    file, size = fs:GetFont()
    T.eq(file, theme.fonts.body, name("SetFont defaults to body"))
    T.eq(size, theme.fontSize, name("SetFont defaults to the theme size"))
    -- max only caps growth from the text size: at 100% the size asked for
    -- stands even above max, on every host.
    T.eq(host:FontFile("head"), theme.fonts.head, name("FontFile gives the font in use for a role"))
    T.eq(host:FontFile(), theme.fonts.body, name("FontFile defaults to body"))
    T.eq(host:FrameTextScale(), 1, name("frame text size starts at 100%"))
    host:SetFont(fs, "body", 12, nil, 8)
    file, size = fs:GetFont()
    T.eq(size, 12, name("SetFont with max keeps the size asked for at 100%"))
    host:SetFont(fs, "body", 12.5)
    file, size = fs:GetFont()
    T.eq(size, 12.5, name("SetFont keeps a fractional size at 100%"))

    -- Number limits (roadmap R3.1): declared at creation, they hold before
    -- the first read; a limit whose min is above its max is ignored; a
    -- count is held to whole numbers.
    host = kind.make({ tabs = { 1, 5, true }, size = { 50, 5 } }, { tabs = 99.5, size = 99 })
    T.eq(host:GetDB().tabs, 5, name("a declared limit clamps before the first read"))
    T.eq(host:GetDB().size, 99, name("a limit with min above max is ignored"))
    host = kind.make({ tabs = { 1, 5, true } }, { tabs = 2.7 })
    T.eq(host:GetDB().tabs, 2, name("a count is held to whole numbers"))
    -- A keyed slider takes its range from the limits; an undeclared one's
    -- range becomes a late limit, which clamps, is said, and redraws the
    -- module once, after READY and out of combat (LIMITS_CHANGED).
    host, ns = kind.make({ tabs = { 1, 5, true } }, { size = 99 })
    host:GetDB()
    local redraws = 0
    host:On("LIMITS_CHANGED", function() redraws = redraws + 1 end)
    local slider = { type = "slider", key = "tabs", min = 0, max = 100, step = 1 }
    local late = { type = "slider", key = "size", min = 1, max = 20, step = 1 }
    host:AddSettingsPage({ options = { slider, late } })
    T.eq(slider.min, 1, name("a declared limit gives the slider its min"))
    T.eq(slider.max, 5, name("and its max"))
    T.eq(host:GetDB().size, 20, name("an undeclared slider's range clamps the stored value"))
    host:SetLimits({ size = { 1, 15 } })
    T.eq(redraws, 0, name("the redraw waits for READY"))
    T.login()
    T.eq(redraws, 1, name("then runs once"))
    T.enterCombat()
    host:SetLimits({ size = { 1, 12 } })
    T.eq(host:GetDB().size, 12, name("in combat the stored value is clamped"))
    T.eq(redraws, 1, name("but the redraw waits"))
    T.leaveCombat()
    T.eq(redraws, 2, name("for combat to end"))
    host:SetLimits({ size = { 1, 12 } })
    T.eq(redraws, 2, name("a limit that changes nothing redraws nothing"))
    if kind.tables then
        local said = 0
        for _, l in ipairs(T.world.printed) do
            if l:find("damaged", 1, true) and l:find("size", 1, true) then said = said + 1 end
        end
        T.eq(said, 1, name("a standalone says the clamps in its one line"))
    else
        T.check(ns.DB.repairCount > 0, name("Fathom notes the clamps as repairs"))
    end

    -- Pages and movables can be registered at file load.
    host, ns = kind.make()
    host:AddSettingsPage({ options = {} })
    local page = kind.pages(ns, host)[host.key]
    T.check(page and page.key == host.key and page.title == host.title, name("AddSettingsPage records the page, title filled in"))
    host:AddSettingsPage({ title = "Mine", options = {} })
    T.eq(kind.pages(ns, host)[host.key].title, "Mine", name("a page's own title kept"))
    local f = CreateFrame("Frame", nil, UIParent)
    host:AddMovable(f, "main", { point = "CENTER", x = 10, y = -5, scale = 0.8 })
    T.eq(f:GetScale(), 0.8, name("AddMovable sets the default scale"))
    local p1, _, p3, px, py = f:GetPoint(1)
    -- Offsets are in screen units whatever the scale (SetPoint offsets are
    -- in the frame's own, scaled units).
    T.check(p1 == "CENTER" and p3 == "CENTER" and math.abs(px * 0.8 - 10) < 1e-9 and math.abs(py * 0.8 + 5) < 1e-9,
        name("AddMovable places the frame at its default, offsets in screen units"))
    -- Print says something in chat.
    local before = #T.world.printed
    host:Print("hello")
    T.check(#T.world.printed > before and T.world.printed[#T.world.printed]:find("Hello", 1, true), name("Print"))
    host:Print(42)
    T.check(T.world.printed[#T.world.printed]:find(": 42", 1, true), name("Print with a number"))
end

-- Fathom namespaces combat-queue keys by module: two modules using the same
-- key don't replace each other's calls.
do
    T.reset()
    local ns = T.loadAddon("Fathom")
    T.login()
    local one, two = ns.NewHost("Chat", {}), ns.NewHost("Units", {})
    local ran = {}
    T.enterCombat()
    one:RunOutOfCombat(function() ran[#ran + 1] = "chat" end, "layout")
    two:RunOutOfCombat(function() ran[#ran + 1] = "units" end, "layout")
    T.leaveCombat()
    T.eq(table.concat(ran, ","), "chat,units", "Fathom: the same key in two modules are separate calls")
end

-- Theme parity: the standalone builds' RaidSage is Fathom's RaidSage, on
-- every client language (the bundled fonts switch to the game's font on
-- non-Latin clients in both).
local function hexOf(col)
    return ("%02X%02X%02X"):format(math.floor(col[1] * 255 + 0.5), math.floor(col[2] * 255 + 0.5), math.floor(col[3] * 255 + 0.5))
end
local function same(x, y)
    for i = 1, 4 do
        if math.abs((x[i] or 1) - (y[i] or 1)) > 1e-9 then return false end
    end
    return true
end
local function basename(path) return tostring(path):match("([^\\/]+)$") end

local fathomTheme
for _, locale in ipairs({ "enUS", "deDE", "frFR", "ruRU", "koKR", "zhCN", "zhTW" }) do
    T.reset()
    _G.GetLocale = function() return locale end
    local F = T.loadAddon("Fathom")
    local sns = {}
    assert(loadfile("Standalone/Host.lua"))("Huddle", sns)
    local standalone = sns.NewStandaloneHost({ key = "LFG", scope = "global", savedVar = "HuddleTestDB" }):Theme()
    local theme = F.Themes.builtin.raidsage
    fathomTheme = fathomTheme or theme
    for which, file in pairs(theme.fonts) do
        local mine = standalone.fonts[which]
        T.check(mine ~= nil, locale .. ": standalone has the " .. which .. " font")
        T.eq(mine == STANDARD_TEXT_FONT, file == STANDARD_TEXT_FONT, locale .. ": both use the game font for " .. which .. ", or neither")
        if mine ~= STANDARD_TEXT_FONT then
            T.eq(basename(mine), basename(file), locale .. ": same " .. which .. " font file")
        end
    end
    for which in pairs(standalone.fonts) do
        T.check(theme.fonts[which] ~= nil, locale .. ": Fathom has the standalone's " .. which .. " font")
    end
    if locale == "enUS" then
        for _, token in ipairs(F.Themes.TOKENS) do
            T.check(type(standalone[token]) == "table" and same(standalone[token], theme[token]),
                "standalone RaidSage " .. token .. " matches Fathom's")
        end
        for _, key in ipairs({ "fontSize", "edge", "useClassColours", "name" }) do
            T.eq(standalone[key], theme[key], "standalone RaidSage " .. key .. " matches Fathom's")
        end
    end
end

-- The modules' widgets come from the one kit, whose colour names are
-- theme tokens (no copies of the palette left to drift).
local kit = Fathom.Kit
local tokenSet = {}
for _, token in ipairs(Fathom.Themes.TOKENS) do tokenSet[token] = true end
for _, name in ipairs({ "BG", "SURFACE", "SURFACE2", "LINE", "LINE2", "CONTROL", "TINT", "INK", "MUTED", "DIM",
    "ACCENT", "ACCENT_HI", "ON_ACCENT", "WARN", "BAD", "GOOD" }) do
    T.check(tokenSet[kit[name]], "Kit." .. name .. " is a theme token")
end
for _, file in ipairs({ "Fathom_LFG/UI.lua", "Fathom_Larder/UI.lua" }) do
    local src = assert(io.open(file)):read("*a")
    T.check(not src:find('"%x%x%x%x%x%x"'), file .. " has no palette copy")
end

-- Each standalone TOC loads the shared files first, in order, then the
-- module's own files in the module's order, and every file it names ships.
local function tocFiles(path)
    local out = {}
    for line in io.lines(path) do
        line = line:gsub("\r", ""):gsub("%s+$", "")
        if line ~= "" and not line:find("^#") then out[#out + 1] = (line:gsub("\\", "/")) end
    end
    return out
end
local function exists(path) local f = io.open(path) if f then f:close() return true end return false end
for _, sa in ipairs(dofile("tools/standalones.lua")) do
    if sa.module then
        local files = tocFiles(sa.name .. "/" .. sa.name .. ".toc")
        for i, shared in ipairs(sa.shared) do
            T.eq(files[i], "Shared/" .. shared:match("[^/]+$"), sa.name .. ": shared file " .. i .. " loads first")
        end
        local skip = {}
        for _, f in ipairs(sa.fathomOnly or {}) do skip[f] = true end
        local want = {}
        for _, f in ipairs(tocFiles(sa.module .. "/" .. sa.module .. ".toc")) do
            if not skip[f] then want[#want + 1] = f end
        end
        local got, at = {}, 0
        for i = #sa.shared + 1, #files do
            local f = files[i]
            T.check(exists(sa.module .. "/" .. f) or exists(sa.name .. "/" .. f), sa.name .. ": " .. f .. " ships")
            if exists(sa.module .. "/" .. f) then got[#got + 1] = f end
            at = i
        end
        T.eq(table.concat(got, ","), table.concat(want, ","), sa.name .. ": the module's files in the module's order")
        T.check(at > 0, sa.name .. ": TOC read")
    end
end

T.done("hosts")
