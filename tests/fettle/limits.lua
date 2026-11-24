-- Roadmap R3.1 (round 3 review R3-1): number limits hold before a module
-- draws anything. Each module declares its limits with its defaults
-- (NewHost's opts.limits), so a huge number in a profile (an import, a
-- hand-edited file) is clamped before the first frame is drawn, even in
-- the session the profile arrives. A limit found later clamps what is
-- stored and redraws the module, after combat for secure frames. The
-- standalone host does the same.
local T = dofile("tests/lib/wow.lua")
dofile("tests/lib/alerts.lua")(T)

local function settingsStub()
    _G.Settings = {
        RegisterCanvasLayoutCategory = function(frame, name) return { frame = frame, name = name } end,
        RegisterAddOnCategory = function() end,
    }
end

local function boot(sv, on, addons, prep)
    T.reset()
    settingsStub()
    if prep then prep() end
    _G.GameTooltip = T.newObject("GameTooltip", "GameTooltip")
    T.world.units.player = { name = "Tester", class = "PRIEST", isPlayer = true, health = 10, maxHealth = 10 }
    T.world.sv = sv
    for _, name in ipairs(addons) do T.addon(name) end
    local F = T.loadAddon("Fettle", { modulesOn = on })
    T.login()
    return F
end

local enc
local function make(payload)
    return "!FTL1!" .. enc.EncodeBase64(enc.CompressString("CBOR" .. T.cbor(payload)))
end

local function size(frame)
    return frame:GetWidth(), frame:GetHeight()
end

---------------------------------------------------------------------------
-- The review's case: Group off, an import with huge party frames, then
-- Group switched on. The first draw already uses the clamped sizes.
---------------------------------------------------------------------------

local F = boot({ FettleDB = { modules = { Group = false, ActionBars = false } } }, false,
    { "Fettle_Group", "Fettle_ActionBars" })
enc = C_EncodingUtil
T.eq(F.Modules.state.Group.status, "off", "Group starts off")
local d = assert(F.Share.Decode(make({ v = 1, kind = "profile", name = "Huge", profile = {
    Group = { party = { width = 999999999, height = 999999999, spacing = 999999999 },
        raid = { width = 999999999, height = 999999999 } },
} })))
T.eq(d.profile.Group.party.width, 999999999, "an unloaded module's numbers are plain data at import")
assert(F.Share.Import(d, "Huge"))
assert(F.Profiles.SetCharacter("Huge"))
-- Every size Group draws, recorded as it is set.
local drawn = {}
local realCreate = _G.CreateFrame
_G.CreateFrame = function(...)
    local f = realCreate(...)
    local realSetSize = f.SetSize
    f.SetSize = function(self, w, h)
        drawn[#drawn + 1] = math.max(tonumber(w) or 0, tonumber(h) or 0)
        return realSetSize(self, w, h)
    end
    return f
end
T.eq(F.Modules.SetEnabled("Group", true), "loaded", "switching Group on loads it")
_G.CreateFrame = realCreate
local party = F.hosts.Group:GetDB().party
T.eq(party.width, 300, "the stored width is clamped")
local anchor = _G.FettleGroup_PartyAnchor
local w, h = size(anchor)
T.eq(w, 300, "the party anchor's first width is the clamped one")
T.eq(h, 5 * 100 + 4 * 20, "and its height: five clamped buttons and clamped spacing")
local biggest = 0
for _, v in ipairs(drawn) do biggest = math.max(biggest, v) end
T.check(biggest < 2000 and biggest > 0, "nothing Group made (party or raid) was ever drawn at the imported size: " .. biggest)
for _, b in ipairs(T.world.addons.Fettle_Group.ns.kindButtons.party) do
    local bw, bh = size(b.frame)
    T.check(bw == 300 and bh == 100, "a party button is 300 by 100")
end

-- ActionBars from a hand-edited file: bar 1 at 999999999 px.
F = boot({ FettleDB = { modules = { ActionBars = false }, profiles = { Default = {
    ActionBars = { bar1 = { size = 999999999, spacing = 999999999, perRow = 999999999, buttons = 999999999 },
        pet = { buttons = 999999999 } },
} } } }, false, { "Fettle_ActionBars" })
T.eq(F.Modules.SetEnabled("ActionBars", true), "loaded", "switching ActionBars on loads it")
local bar1 = _G.FettleActionBars_bar1
w, h = size(bar1)
T.eq(w, 12 * 64 + 11 * 12, "bar 1 is first drawn at the clamped size, spacing and count")
T.eq(h, 64, "one row of clamped buttons")
T.eq(F.hosts.ActionBars:GetDB().pet.buttons, 10, "the pet bar's buttons clamp to its own count")

-- The same at login, the module already on: the first apply is clamped.
F = boot({ FettleDB = { profiles = { Default = {
    Group = { party = { width = 1e9 } }, ActionBars = { bar2 = { size = -1e9, perRow = 11.5, buttons = 11 } },
} } } }, true, { "Fettle_Group", "Fettle_ActionBars" })
T.eq(F.Modules.state.Group.status, "loaded", "Group loads at login")
T.eq((size(_G.FettleGroup_PartyAnchor)), 300, "the party anchor is clamped at login")
T.eq(select(2, size(_G.FettleActionBars_bar2)), 20, "a negative size is clamped to the bottom")
T.eq(F.hosts.ActionBars:GetDB().bar2.perRow, 11, "a count is held to a whole number")

-- Skins: the error text's height from a hand-edited file is clamped as
-- Skins declares its limits (NewHost), before its settings page registers
-- (a late limit, Host:SetLimits, would clamp only then), and the error
-- text is first placed at the clamped height.
local placed, atPage
F = boot({ FettleDB = { profiles = { Default = { Skins = { alerts = { errorsY = 1e9 } } } } } }, true, { "Fettle_Skins" },
    function()
        T.installAlerts()
        local realSetPoint = UIErrorsFrame.SetPoint
        UIErrorsFrame.SetPoint = function(self, ...)
            if placed == nil and select(5, ...) ~= -122 then placed = select(5, ...) end
            return realSetPoint(self, ...)
        end
        -- As Fettle loads Fettle_Skins: what is stored when its page registers.
        local realLoad = C_AddOns.LoadAddOn
        C_AddOns.LoadAddOn = function(name, ...)
            if name == "Fettle_Skins" and not atPage then
                local api = _G.Fettle
                local realNewHost = api.NewHost
                api.NewHost = function(key, ...)
                    local h = realNewHost(key, ...)
                    if key == "Skins" then
                        local realAdd = h.AddSettingsPage
                        h.AddSettingsPage = function(self, ...)
                            atPage = self:GetDB().alerts.errorsY
                            return realAdd(self, ...)
                        end
                    end
                    return h
                end
            end
            return realLoad(name, ...)
        end
    end)
T.eq(F.Modules.state.Skins.status, "loaded", "Skins loads at login")
T.eq(atPage, 110, "the error text's height is clamped before the settings page registers")
T.eq(F.hosts.Skins:GetDB().alerts.errorsY, 110, "and stays clamped")
T.eq(placed, -122 + 110, "the error text is first placed at the clamped height")
-- A pixel offset: held to whole numbers.
F = boot({ FettleDB = { profiles = { Default = { Skins = { alerts = { errorsY = -30.5 } } } } } }, true, { "Fettle_Skins" },
    function() T.installAlerts() end)
T.eq(F.hosts.Skins:GetDB().alerts.errorsY, -31, "the error text's height is held to a whole number")

---------------------------------------------------------------------------
-- Every module declares its limits up front, and every slider's range is
-- its declared limit.
---------------------------------------------------------------------------

F = boot({}, true, { "Fettle_Units", "Fettle_Group", "Fettle_ActionBars", "Fettle_DataBars", "Fettle_Bags", "Fettle_Minimap",
    "Fettle_Skins" },
    function()
        T.installDataBars()
        T.installAlerts()
        _G.MinimapCluster = T.newObject("Frame", "MinimapCluster", UIParent)
        T.installMinimap()
        _G.date = function(fmt) return os.date(fmt, 0) end
    end)
local checked = 0
for _, key in ipairs({ "Units", "Group", "ActionBars", "DataBars", "Bags", "Minimap", "Skins" }) do
    T.eq(F.Modules.state[key].status, "loaded", key .. " loads")
    local host, page = F.hosts[key], F.settingsPages[key]
    T.check(page ~= nil, key .. " has its settings page")
    T.eq(host.lateLimits, nil, key .. " declares every slider's limit in NewHost")
    local limits = F.DB.limits[key]
    for _, o in ipairs(page and page.options or {}) do
        if type(o) == "table" and o.type == "slider" and o.key then
            local lim = limits[o.key]
            T.check(lim and o.min == lim[1] and o.max == lim[2], key .. "." .. o.key .. "'s slider shows its limit")
            checked = checked + 1
        end
    end
end
T.check(checked >= 40, "every slider checked (" .. checked .. ")")

-- Bags is account-wide, but it too redraws when a limit clamps.
local Bags = T.world.addons.Fettle_Bags.ns
local layouts, realLayout = 0, Bags.Window.Layout
Bags.Window.Layout = function(...) layouts = layouts + 1 return realLayout(...) end
F.hosts.Bags:GetDB().columns = 10
F.hosts.Bags:SetLimits({ columns = { 4, 6 } })
T.eq(F.hosts.Bags:GetDB().columns, 6, "a Bags limit clamps")
T.eq(layouts, 1, "and the bag window is laid out again")
Bags.Window.Layout = realLayout

-- Each module with limits redraws when one clamps (its LIMITS_CHANGED
-- subscription): the stored value is set past the new limit without a
-- redraw, so the frame changes only if the module draws again.
local function setAt(t, path, v)
    local parts = {}
    for part in path:gmatch("[^.]+") do parts[#parts + 1] = part end
    for i = 1, #parts - 1 do t = t[parts[i]] end
    t[parts[#parts]] = v
end
for _, c in ipairs({
    { "Units", "player.width", 300, { 100, 250 }, "FettleUnits_player", 1 },
    { "Group", "party.width", 200, { 60, 150 }, "FettleGroup_PartyAnchor", 1 },
    { "ActionBars", "bar1.size", 40, { 20, 30 }, "FettleActionBars_bar1", 2 },
    { "DataBars", "xp.width", 500, { 80, 300 }, "FettleDataBars_xp", 1 },
    { "Minimap", "size", 250, { 120, 200 }, "FettleMinimapHolder", 1 },
}) do
    local key, path, stored, lim, frameName, side = c[1], c[2], c[3], c[4], c[5], c[6]
    setAt(F.hosts[key]:GetDB(), path, stored)
    local before = select(side, size(_G[frameName]))
    F.hosts[key]:SetLimits({ [path] = lim })
    T.check(before ~= lim[2], key .. ": the frame wasn't drawn at the new limit before")
    T.eq(select(side, size(_G[frameName])), lim[2], key .. " redraws when a limit clamps " .. path)
end

---------------------------------------------------------------------------
-- A limit found later (a page slider with no declared limit, or SetLimits)
-- clamps what is stored and redraws the module; in combat the redraw
-- waits for combat to end. Only that module redraws.
---------------------------------------------------------------------------

F = boot({}, true, { "Fettle_Group" })
local G = F.hosts.Group
anchor = _G.FettleGroup_PartyAnchor
G:GetDB().party.width = 120
T.eq((size(anchor)), 120, "the party frames start at their default width")
local others, redraws = 0, 0
F.bus.On("LIMITS_CHANGED", function() others = others + 1 end, {})
F.bus.On("PROFILE_CHANGED", function() others = others + 1 end)
G:On("LIMITS_CHANGED", function() redraws = redraws + 1 end)
G:SetLimits({ ["party.width"] = { 60, 100 } })
T.eq(G:GetDB().party.width, 100, "a tighter limit clamps the stored width")
T.eq((size(anchor)), 100, "and the party frames are drawn again at once out of combat")
T.eq(redraws, 1, "through the module's LIMITS_CHANGED handlers")
T.eq(others, 0, "no other module redraws, and the profile hasn't changed")
G:SetLimits({ ["party.width"] = { 60, 100 } })
T.eq(redraws, 1, "a limit that changes nothing redraws nothing")
T.eq(F.DB.limits.Group["party.height"][2], 100, "a limit added later keeps the declared ones")

T.enterCombat()
G:SetLimits({ ["party.width"] = { 60, 80 } })
T.eq(G:GetDB().party.width, 80, "in combat the stored value is clamped at once")
T.eq(redraws, 1, "but the redraw waits")
T.eq((size(anchor)), 100, "so the secure frames keep their size")
T.eq(#T.world.secureCalls, 0, "with no protected call in combat")
T.leaveCombat()
T.eq(redraws, 2, "until combat ends")
T.eq((size(anchor)), 80, "and are drawn again then")

-- A slider whose key has no declared limit becomes that setting's limit.
local page = F.settingsPages.Group
local opts = { { type = "slider", key = "party.width", min = 1, max = 2, step = 1 },
    { type = "slider", key = "party.powerHeight", min = 2, max = 3, step = 1 } }
F.hosts.Group:AddSettingsPage({ title = "Test", options = { opts[1] } })
T.eq(opts[1].min, 60, "a declared limit wins over a slider's own range")
T.eq(G.lateLimits, nil, "and is not a late one")
F.DB.limits.Group["party.powerHeight"] = nil
G:GetDB().party.powerHeight = 20
F.hosts.Group:AddSettingsPage({ title = "Test", options = opts })
T.eq(G.lateLimits and G.lateLimits["party.powerHeight"][2], 3, "an undeclared slider's range is a late limit")
T.eq(G:GetDB().party.powerHeight, 3, "which clamps the stored value")
T.eq(redraws, 3, "and redraws the module")
F.hosts.Group:AddSettingsPage(page)
T.eq(redraws, 3, "the real page again changes nothing and redraws nothing")

---------------------------------------------------------------------------
-- The standalone host: limits from NewStandaloneHost hold before the first
-- read, and SetLimits redraws after combat.
---------------------------------------------------------------------------

T.reset()
local sns = {}
assert(loadfile("Standalone/Host.lua"))("TestAddon", sns)
_G.TestDB = { size = 999999999, nested = { width = -5, keep = 3 }, other = 1e9 }
local shost = sns.NewStandaloneHost({ key = "Test", title = "Test", savedVar = "TestDB",
    defaults = { size = 10, nested = { width = 50, keep = 1 }, other = 1 },
    limits = { size = { 1, 64 }, ["nested.width"] = { 20, 400 }, ["nested.keep"] = { 5, 1 } } })
local sdb = shost:GetDB()
T.eq(sdb.size, 64, "a standalone clamps before the first read")
T.eq(sdb.nested.width, 20, "nested paths too")
T.eq(sdb.nested.keep, 3, "a limit whose min is above its max is ignored")
T.eq(sdb.other, 1e9, "even a big one")
local sredraws = 0
shost:On("LIMITS_CHANGED", function() sredraws = sredraws + 1 end)
shost:SetLimits({ other = { 0, 200 } })
shost:SetLimits({ other = { 0, 100 } })
T.eq(sdb.other, 100, "a later limit clamps")
T.eq(sredraws, 0, "before login the redraw waits for READY")
T.login()
T.eq(sredraws, 1, "and runs once at login, however many clamps came before")
shost:SetLimits({ other = { 0, 100 } })
T.eq(sredraws, 1, "a limit that changes nothing redraws nothing")
T.world.combat = true
shost:SetLimits({ size = { 1, 32 } })
T.eq(sdb.size, 32, "in combat the stored value is clamped")
T.eq(sredraws, 1, "but the redraw waits")
T.leaveCombat()
T.eq(sredraws, 2, "for combat to end")

-- Chinwag's windows (both builds): a saved size that isn't a number, or is
-- outside 220..8192 by 90..8192, goes back to its default; other numbers
-- are fixed, and the window count, tab count, text size and fading held.
local cns = {}
assert(loadfile("Fettle_Chat/Core.lua"))("Chinwag", cns)
local Core = cns.Core
local p = Core.DefaultProfile()
p.windows[1].width, p.windows[1].height = 999999999, 0 / 0
p.fontSize, p.fadeAfter = 0 / 0, 1e9
p.windows[1].selected = 1.5
p = Core.Sanitize(p)
T.eq(p.windows[1].width, 440, "a huge chat window width goes back to its default")
T.eq(p.windows[1].height, 190, "a size that isn't a number too")
T.eq(p.fontSize, 13, "a text size that isn't a number goes back to its default")
T.eq(p.fadeAfter, 3600, "fading is held to an hour")
T.eq(p.windows[1].selected, 1, "the picked tab is a whole number")
p.windows[1].width, p.windows[1].height = 5, "4000"
p = Core.Sanitize(p)
T.eq(p.windows[1].width, 440, "a width under the least goes back to its default")
T.eq(p.windows[1].height, 4000, "a big window from a big screen stays")
for i = 2, 30 do p.windows[i] = { tabs = { Core.NewTab("T" .. i) }, point = { "CENTER", "CENTER", 0, 0 } } end
for i = 1, 70 do p.windows[2].tabs[i] = Core.NewTab("T" .. i) end
p = Core.Sanitize(p)
T.eq(#p.windows, Core.MAX_WINDOWS, "at most 20 windows")
T.eq(#p.windows[2].tabs, Core.MAX_TABS, "at most 50 tabs in a window")

T.done("limits")
