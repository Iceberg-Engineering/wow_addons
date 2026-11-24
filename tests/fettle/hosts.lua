-- The host contract (docs/fettle/DESIGN.md, "Host interface"), run against
-- both hosts: Fettle's (Fettle/Host.lua) and the standalone builds'
-- (Standalone/Host.lua). One module source runs on either, so anything a
-- module may rely on is checked here for both. Also checks that the
-- standalone RaidSage theme matches Fettle's (roadmap R1.7).
local T = dofile("tests/lib/wow.lua")

local DEFAULTS = { tabs = 3, list = { 1, 2 }, nested = { on = true } }
local DATA = { history = {} }

-- Each factory starts a fresh world and returns a host for a global-scope
-- module plus a way to make a second host of the same kind.
local HOSTS = {
    {
        name = "Fettle",
        make = function()
            T.reset()
            local ns = T.loadAddon("Fettle")
            return ns.NewHost("Chat", { defaults = DEFAULTS, dataDefaults = DATA }), ns
        end,
    },
    {
        name = "standalone",
        make = function()
            T.reset()
            local ns = {}
            assert(loadfile("Standalone/Host.lua"))("Chinwag", ns)
            local host = ns.NewStandaloneHost({ key = "Chat", title = "Chinwag", scope = "global",
                savedVar = "ChinwagTestDB", defaults = DEFAULTS, dataDefaults = DATA })
            return host, ns
        end,
    },
}

local errors
local function catchErrors()
    errors = {}
    _G.geterrorhandler = function() return function(e) errors[#errors + 1] = e end end
end

for _, kind in ipairs(HOSTS) do
    local function name(words) return kind.name .. " host: " .. words end

    -- Fields a module reads.
    local host = kind.make()
    T.eq(host.key, "Chat", name("key"))
    T.check(type(host.prefix) == "string" and host.prefix ~= "", name("prefix for global names"))
    T.check(type(host.title) == "string", name("title"))
    T.eq(host.isFettle, kind.name == "Fettle", name("isFettle"))
    for _, method in ipairs({ "GetDB", "GetCharDB", "Theme", "SetFont", "Color", "AddSettingsPage", "AddMovable",
        "On", "Off", "OnReady", "RunOutOfCombat", "Print" }) do
        T.check(type(host[method]) == "function", name("has " .. method))
    end

    -- READY and OnReady: callbacks queued before login run at login, in
    -- order, before READY; an error in one doesn't stop the rest.
    catchErrors()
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
    host:OnReady(function() ran[#ran + 1] = "late" end)
    T.eq(ran[#ran], "late", name("OnReady after login runs at once"))
    T.login() -- a second PLAYER_LOGIN (never happens, but must not rerun)
    T.eq(#ran, 5, name("queued callbacks run once"))

    -- Handlers: an error in one doesn't stop the next; Off during the event
    -- stops this host's remaining handlers for it.
    host = kind.make()
    catchErrors()
    ran = {}
    host:On("READY", function() error("first") end)
    host:On("READY", function() ran[#ran + 1] = "second" end)
    T.login()
    T.eq(table.concat(ran, ","), "second", name("an erroring handler doesn't stop the next"))
    T.eq(#errors, 1, name("handler error reported"))
    host = kind.make()
    ran = {}
    host:On("READY", function(self)
        ran[#ran + 1] = "one"
        self:Off("READY")
    end)
    host:On("READY", function() ran[#ran + 1] = "two" end)
    T.login()
    T.eq(table.concat(ran, ","), "one", name("Off during the event skips the remaining handlers"))

    -- The combat queue.
    host = kind.make()
    catchErrors()
    T.login()
    ran = {}
    T.eq(host:RunOutOfCombat(function() ran[#ran + 1] = "now" end), true, name("runs at once out of combat"))
    T.enterCombat()
    T.eq(host:RunOutOfCombat(function() ran[#ran + 1] = "a" end), false, name("queued in combat"))
    host:RunOutOfCombat(function() ran[#ran + 1] = "k-old" end, "k")
    host:RunOutOfCombat(function() error("queued error") end)
    host:RunOutOfCombat(function() ran[#ran + 1] = "b" end)
    host:RunOutOfCombat(function() ran[#ran + 1] = "k-new" end, "k")
    T.eq(table.concat(ran, ","), "now", name("nothing runs in combat"))
    T.leaveCombat()
    T.eq(table.concat(ran, ","), "now,a,k-new,b", name("flush in order; a repeated key replaces the call and keeps its place"))
    T.eq(#errors, 1, name("an erroring queued call doesn't stop the flush"))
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
    -- Per-character data.
    local data = host:GetCharDB()
    T.check(type(data.history) == "table", name("data defaults filled in"))
    data.history[1] = "hi"
    T.eq(host:GetCharDB().history[1], "hi", name("data kept"))
    T.eq(#DATA.history, 0, name("data defaults not shared"))

    -- Theme: every token, colours as r, g, b, a, white for unknown names.
    local theme = host:Theme()
    for _, token in ipairs({ "bg", "surface", "surface2", "line", "line2", "tint", "text", "muted", "dim",
        "accent", "accentHi", "onAccent", "warn", "bad", "good", "health", "mana" }) do
        T.check(type(theme[token]) == "table" and #theme[token] == 4, name("theme has " .. token))
    end
    T.check(theme.fonts and theme.fonts.body and theme.fonts.head and theme.fonts.mono, name("theme fonts"))
    local r, g, b, a = host:Color("nope")
    T.check(r == 1 and g == 1 and b == 1 and a == 1, name("unknown colour is white"))
    r, g, b, a = host:Color("accent")
    T.check(r == theme.accent[1] and g == theme.accent[2] and b == theme.accent[3] and a == theme.accent[4], name("Color reads the theme"))
    local fs = CreateFrame("Frame"):CreateFontString()
    T.check(pcall(host.SetFont, host, fs, "head", 14), name("SetFont"))

    -- Pages and movables can be registered at file load.
    T.check(pcall(host.AddSettingsPage, host, { options = {} }), name("AddSettingsPage"))
    local f = CreateFrame("Frame", nil, UIParent)
    T.check(pcall(host.AddMovable, host, f, "main", { point = "CENTER", x = 10, y = 0 }), name("AddMovable"))
end

-- Theme parity: the standalone builds' RaidSage is Fettle's RaidSage.
T.reset()
local F = T.loadAddon("Fettle")
local sns = {}
assert(loadfile("Standalone/Host.lua"))("Huddle", sns)
local standalone = sns.NewStandaloneHost({ key = "LFG", scope = "global", savedVar = "HuddleTestDB" }):Theme()
local fettle = F.Themes.builtin.raidsage
local function same(x, y)
    for i = 1, 4 do
        if math.abs((x[i] or 1) - (y[i] or 1)) > 1e-9 then return false end
    end
    return true
end
for _, token in ipairs(F.Themes.TOKENS) do
    T.check(type(standalone[token]) == "table" and same(standalone[token], fettle[token]),
        "standalone RaidSage " .. token .. " matches Fettle's")
end
for _, key in ipairs({ "fontSize", "edge", "useClassColours" }) do
    T.eq(standalone[key], fettle[key], "standalone RaidSage " .. key .. " matches Fettle's")
end
T.eq(standalone.name, fettle.name, "same theme name")

-- The module UI kits' hex copies (until the restyle retires them) match too.
local function hexOf(col)
    return ("%02X%02X%02X"):format(math.floor(col[1] * 255 + 0.5), math.floor(col[2] * 255 + 0.5), math.floor(col[3] * 255 + 0.5))
end
for _, file in ipairs({ "Fettle_LFG/UI.lua", "Fettle_Larder/UI.lua" }) do
    local src = assert(io.open(file)):read("*a")
    local pairsToCheck = {
        { "UI.BG, UI.SURFACE, UI.SURFACE2", { "bg", "surface", "surface2" } },
        { "UI.LINE, UI.LINE2, UI.TINT", { "line", "line2", "tint" } },
        { "UI.INK, UI.MUTED, UI.DIM", { "text", "muted", "dim" } },
        { "UI.ACCENT, UI.ACCENT_HI, UI.ON_ACCENT", { "accent", "accentHi", "onAccent" } },
        { "UI.WARN, UI.BAD", { "warn", "bad" } },
    }
    for _, entry in ipairs(pairsToCheck) do
        local names, tokens = entry[1], entry[2]
        local line = src:match(names:gsub("%.", "%%.") .. " = ([^\n]+)")
        T.check(line ~= nil, file .. " defines " .. names)
        local i = 0
        for hex in (line or ""):gmatch('"(%x%x%x%x%x%x)"') do
            i = i + 1
            T.eq(hex:upper(), hexOf(fettle[tokens[i]]), file .. " " .. tokens[i] .. " matches Fettle's RaidSage")
        end
        T.eq(i, #tokens, file .. " " .. names .. " all checked")
    end
end

T.done("hosts")
