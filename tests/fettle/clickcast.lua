-- Click-casting (roadmap 3.6): the core's ClickCast, Fettle's unit, party
-- and raid buttons with a mock Clique (its ClickCastFrames metatable and
-- its secure header), and the game's Click Bindings.
local T = dofile("tests/lib/wow.lua")

local function setup()
    _G.Settings = {
        RegisterCanvasLayoutCategory = function(frame, name) return { frame = frame, name = name } end,
        RegisterAddOnCategory = function() end,
    }
    _G.GameTooltip = T.newObject("GameTooltip", "GameTooltip")
    for _, name in ipairs({ "PartyFrame", "CompactRaidFrameManager", "CompactRaidFrameContainer", "PlayerFrame",
        "TargetFrame", "TargetFrameToT", "FocusFrame", "PetFrame" }) do
        _G[name] = T.newObject("Frame", name, UIParent)
    end
    T.world.units.player = { name = "Tester", class = "PRIEST", isPlayer = true, health = 800, maxHealth = 1000,
        power = 500, maxPower = 1000, powerType = 0, level = 60, role = "HEALER" }
    T.addon("Fettle_Options")
    T.addon("Fettle_Units")
    T.addon("Fettle_Group")
end

-- The game's Click Bindings: the API table and the window's way in.
local opened
local function installGameBindings()
    opened = 0
    _G.C_ClickBindings = {}
    _G.ToggleClickBindingFrame = function() opened = opened + 1 end
end

-- A mock Clique, as Clique sets itself up: a secure header (also the
-- ClickCastHeader global) whose "clickcast_register" snippet takes the
-- button in "clickcast_button", and a ClickCastFrames table whose
-- metatable registers each new entry (taking over frames already in the
-- table). Registering sets Clique's own clicks (here AnyDown) and skips
-- frames on its blacklist (by name). Each registration is logged with
-- what the frame looked like at that moment.
local clique
local function installClique()
    clique = { viaHeader = {}, viaTable = {}, frames = {}, blacklist = {} }
    local header = T.newObject("Frame", "CliqueHeader", UIParent)
    _G.CliqueMock = {
        register = function(b)
            clique.viaHeader[#clique.viaHeader + 1] = { frame = b, type1 = b:GetAttribute("*type1"),
                type2 = b:GetAttribute("*type2"), combat = T.world.combat }
        end,
    }
    header:SetAttribute("clickcast_register", [[ CliqueMock.register(self:GetAttribute("clickcast_button")) ]])
    header:SetAttribute("clickcast_unregister", [[ ]])
    _G.Clique = { header = header }
    _G.ClickCastHeader = header
    clique.header = header
    local pending = {}
    local function register(frame)
        if clique.blacklist[frame:GetName()] then return end
        if T.world.combat then pending[#pending + 1] = frame return end -- as Clique: after combat
        clique.viaTable[#clique.viaTable + 1] = { frame = frame, clicks = frame.clicks and frame.clicks[1],
            combat = T.world.combat }
        clique.frames[frame] = true
        frame:RegisterForClicks("AnyDown")
    end
    local events = CreateFrame("Frame")
    events:RegisterEvent("PLAYER_REGEN_ENABLED")
    events:SetScript("OnEvent", function()
        local list = pending
        pending = {}
        for _, frame in ipairs(list) do register(frame) end
    end)
    local old = rawget(_G, "ClickCastFrames")
    _G.ClickCastFrames = setmetatable({}, {
        __index = clique.frames,
        __newindex = function(_, frame, v)
            if v then register(frame) else clique.frames[frame] = nil end
        end,
    })
    if old then
        for frame in pairs(old) do register(frame) end
    end
end
local function count(list, frame)
    local n = 0
    for _, e in ipairs(list) do if e.frame == frame then n = n + 1 end end
    return n
end
local function find(list, frame)
    for _, e in ipairs(list) do if e.frame == frame then return e end end
end

---------------------------------------------------------------------------
-- Clique loaded before Fettle, the game's Click Bindings there too
---------------------------------------------------------------------------

setup()
installGameBindings()
installClique()
clique.blacklist.FettleGroup_PartyUnitButton2 = true
local F = T.loadAddon("Fettle", { modulesOn = true })
T.login()
local CC = F.ClickCast
T.check(CC ~= nil and Fettle.ClickCast == CC, "the core's ClickCast, reached as Fettle.ClickCast")
local ns = T.world.addons.Fettle_Group.ns
local units = T.world.addons.Fettle_Units.ns
T.eq(F.Modules.state.Group.status, "loaded", "Group loads")
T.eq(F.Modules.state.Units.status, "loaded", "Units loads")
T.eq(CC.Active(), "clique", "Clique found")
T.eq(CC.Header(), clique.header, "its header found")

-- Every header carries Clique's header as the "clickcast_header" frame
-- ref, and its snippet hands new buttons over.
local headers = { ns.header }
for _, h in ipairs(ns.raidHeaders) do headers[#headers + 1] = h end
T.eq(#headers, 9, "the party header and eight raid headers")
for i, h in ipairs(headers) do
    T.eq(h:GetFrameRef("clickcast_header"), clique.header, "header " .. i .. " has the clickcast_header ref")
end
local init = ns.header:GetAttribute("initialConfigFunction")
T.check(init:find('GetFrameRef("clickcast_header")', 1, true) and init:find('RunAttribute("clickcast_register")', 1, true),
    "the initialConfigFunction calls clickcast_register")
T.check(init:find("*type2", 1, true) < init:find("clickcast_register", 1, true), "after the button's own clicks are set")

-- Every party and raid button: registered through the header once (with
-- Fettle's wildcard clicks already set), and through ClickCastFrames once
-- out of combat, after Fettle's own RegisterForClicks.
T.eq(#ns.kindButtons.party, 5, "five party buttons")
T.eq(#ns.kindButtons.raid, 40, "forty raid buttons")
local bad = {}
for _, b in ipairs(ns.buttons) do
    local f = b.frame
    local name = f:GetName()
    local h = find(clique.viaHeader, f)
    if count(clique.viaHeader, f) ~= 1 then bad[#bad + 1] = tostring(name) .. " header x" .. count(clique.viaHeader, f) end
    if not h or h.type1 ~= "target" or h.type2 ~= "togglemenu" then bad[#bad + 1] = tostring(name) .. " clicks not set first" end
    if not name then bad[#bad + 1] = "a button with no name (Clique's blacklist is by name)" end
    if f:GetAttribute("type1") ~= nil or f:GetAttribute("type2") ~= nil then bad[#bad + 1] = tostring(name) .. " sets a plain type1/type2" end
    if name ~= "FettleGroup_PartyUnitButton2" then
        local t = find(clique.viaTable, f)
        if count(clique.viaTable, f) ~= 1 then bad[#bad + 1] = tostring(name) .. " table x" .. count(clique.viaTable, f) end
        if not t or t.clicks ~= "AnyUp" then bad[#bad + 1] = tostring(name) .. " put in ClickCastFrames before its clicks" end
        if f.clicks[1] ~= "AnyDown" then bad[#bad + 1] = tostring(name) .. " clicks not Clique's" end
    end
end
T.eq(table.concat(bad, "; "), "", "every group button registered both ways, in order")
-- A button on Clique's blacklist keeps Fettle's clicks.
local listed = _G.FettleGroup_PartyUnitButton2
T.check(listed ~= nil and not ClickCastFrames[listed], "a blacklisted button isn't Clique's")
T.eq(listed:GetAttribute("*type1"), "target", "and keeps left-click target")
T.eq(listed:GetAttribute("*type2"), "togglemenu", "and right-click menu")
T.eq(listed.clicks[1], "AnyUp", "and Fettle's clicks")

-- The unit frames (player, target, target of target, focus, pet).
for _, key in ipairs({ "player", "target", "targettarget", "focus", "pet" }) do
    local f = units.frames[key].frame
    T.eq(count(clique.viaTable, f), 1, key .. " frame in ClickCastFrames")
    T.eq(find(clique.viaTable, f).clicks, "AnyUp", key .. ": clicks registered first")
    T.eq(f:GetAttribute("*type1") .. "," .. f:GetAttribute("*type2"), "target,togglemenu", key .. ": wildcard clicks")
    T.check(f:GetAttribute("type1") == nil, key .. ": no plain type1 to override Clique")
end
T.check(not find(clique.viaTable, nil) and #T.world.secureCalls == 0, "nothing protected out of place")
for _, e in ipairs(clique.viaTable) do
    T.check(not e.combat, "ClickCastFrames only out of combat")
end

-- Buttons the header makes in combat: the header's snippet registers each
-- securely at once; ClickCastFrames and its clicks wait for combat to end.
T.enterCombat()
T.world.secureCalls = {}
local function makeInCombat(name)
    local b
    T.secure(function()
        b = CreateFrame("Button", name, ns.header, "SecureUnitButtonTemplate")
        local fn = assert(loadstring(init))
        setfenv(fn, setmetatable({ self = b }, { __index = _G }))
        fn()
    end)
    return b
end
local late = makeInCombat("FettleGroup_PartyUnitButton6")
local late2 = makeInCombat("FettleGroup_PartyUnitButton7")
T.eq(#T.world.secureCalls, 0, "no protected calls in combat: " .. table.concat(T.world.secureCalls, ", "))
local e = find(clique.viaHeader, late)
T.check(e ~= nil and e.combat, "Clique's header registered it in combat")
T.eq(e and e.type1, "target", "with Fettle's clicks already set")
T.eq(count(clique.viaTable, late), 0, "ClickCastFrames waits")
T.check(late.clicks == nil, "and so do its clicks")
T.leaveCombat()
T.eq(count(clique.viaTable, late), 1, "in ClickCastFrames after combat")
T.eq(find(clique.viaTable, late).clicks, "AnyUp", "after its clicks")
T.eq(late.clicks[1], "AnyDown", "and Clique has the last word on clicks")
-- Each button its own queued call: the second doesn't replace the first.
T.eq(count(clique.viaTable, late2), 1, "a second button made in the same fight reaches ClickCastFrames too")
T.check(find(clique.viaHeader, late2) ~= nil, "and Clique's header")

-- The settings page: a Click-casting tab saying Clique is in charge, and
-- the game's Click Bindings button.
SlashCmdList.FETTLE("")
local Options = T.world.addons.Fettle_Options.ns.Options
Options.Show("Group")
local shown = Options.pages.Group
local tabs = shown.controls.tabs
local names = {}
for _, b in ipairs(tabs.buttons) do names[#names + 1] = b.label.text end
T.eq(names[#names], "Healing", "a Healing tab (heals and click-casting), last")
tabs.buttons[#tabs.buttons]:Click()
local note, button
for i, entry in ipairs(shown.entries) do
    local w = shown.controls[i]
    if entry.refresh and w and w:IsVisible() then note = w end
    if entry.type == "button" then button = { entry = entry, widget = w } end
end
T.check(note and note.text:find("Clique is loaded", 1, true), "the note says Clique sets the clicks")
T.check(note.text:find("blacklist", 1, true), "and mentions its blacklist")
T.check(button and button.widget:IsVisible(), "a button for the game's Click Bindings, on the tab")
T.eq(button.entry.label, "Open the game's Click Bindings", "named for what it does")
for _, entry in ipairs(shown.entries) do
    for _, field in ipairs({ "text", "tip" }) do
        local s = entry[field]
        if s and entry.type ~= "tab" and #s > 30 then
            T.check(s:match("^%u") and s:match("[%.%)]$"), "a whole sentence: " .. s:sub(1, 40))
        end
    end
end
-- The button opens the game's window, out of combat only.
button.entry.onClick()
T.eq(opened, 1, "opens the game's Click Bindings")
T.enterCombat()
local printed = #T.world.printed
button.entry.onClick()
T.eq(opened, 1, "not in combat")
T.check(#T.world.printed > printed and T.world.printed[#T.world.printed]:find("out of combat", 1, true), "and says why")
T.leaveCombat()
T.eq(opened, 1, "and doesn't open by itself after combat")
-- Already loaded and shown: left alone (the toggle would close it).
_G.ClickBindingFrame = T.newObject("Frame", "ClickBindingFrame", UIParent)
_G.ClickBindingFrame:Show()
T.eq(CC.OpenGame(), true, "already open: fine")
T.eq(opened, 1, "and not toggled shut")
-- Loaded but closed: the game's own toggle opens it again; Fettle never
-- shows the panel or loads the window itself.
_G.ShowUIPanel = function() error("ShowUIPanel called from Fettle") end
_G.C_AddOns.LoadAddOn = function(name) error("LoadAddOn(" .. tostring(name) .. ") called from Fettle") end
_G.ClickBindingFrame:Hide()
T.eq(CC.OpenGame(), true, "loaded and closed: opened")
T.eq(opened, 2, "through the game's toggle")
-- No toggle in this client: nothing else is tried.
_G.ToggleClickBindingFrame = nil
local ok2, why2 = CC.OpenGame()
T.check(not ok2 and why2 == "missing", "without the game's toggle, it says it couldn't")

---------------------------------------------------------------------------
-- No Clique at first (the game's Click Bindings), then Clique loads in
-- combat
---------------------------------------------------------------------------

T.reset()
setup()
installGameBindings()
F = T.loadAddon("Fettle", { modulesOn = true })
T.login()
CC = F.ClickCast
ns = T.world.addons.Fettle_Group.ns
units = T.world.addons.Fettle_Units.ns
T.eq(CC.Active(), "game", "the game's Click Bindings")
T.check(CC.GameAvailable(), "found")
T.eq(getmetatable(ClickCastFrames), nil, "ClickCastFrames is Fettle's plain table")
local f1 = ns.kindButtons.party[1].frame
T.check(ClickCastFrames[f1] and ClickCastFrames[units.frames.player.frame], "Fettle's frames listed in it")
T.check(ns.header:GetFrameRef("clickcast_header") == nil, "no clickcast_header without an addon")
T.check(ns.ClickNote():find("game's Click Bindings work", 1, true), "the note says the game's Click Bindings")
-- The page drawn before Clique loads: room kept for the longest note.
SlashCmdList.FETTLE("")
Options = T.world.addons.Fettle_Options.ns.Options
Options.Show("Group")
shown = Options.pages.Group
shown.controls.tabs.buttons[#shown.controls.tabs.buttons]:Click()
local noteIndex
for i, entry in ipairs(shown.entries) do
    if entry.refresh and entry.type == "text" then noteIndex = i end
end
note = shown.controls[noteIndex]
T.check(note.text:find("game's Click Bindings work", 1, true), "the drawn note: the game's Click Bindings")
local below = shown.controls[noteIndex + 1]
local room = note.points[1][5] - below.points[1][5]
local probe = F.Kit.Text(UIParent, "body", 12, "muted")
probe:SetWidth(note:GetWidth())
local need = 0
for _, v in ipairs({ "Clique is loaded, so it sets the clicks on Fettle's unit, party and raid frames. Change them in Clique's settings. A frame on Clique's blacklist keeps Fettle's own clicks.", ns.ClickNote() }) do
    probe:SetText(v)
    need = math.max(need, probe:GetStringHeight())
end
T.check(room >= need + 6, ("room for the longest note (%d of %d px)"):format(room, need + 6))
probe:SetText("Clique is loaded, so it sets the clicks on Fettle's unit, party and raid frames. Change them in Clique's settings. A frame on Clique's blacklist keeps Fettle's own clicks.")
T.check(probe:GetStringHeight() > (function() probe:SetText(ns.ClickNote()) return probe:GetStringHeight() end)(),
    "the Clique note is taller than the one drawn (the room matters)")
-- Clique loads (in combat): the refs wait for combat to end.
T.enterCombat()
T.world.secureCalls = {}
installClique()
T.fire("ADDON_LOADED", "Clique")
T.eq(#T.world.secureCalls, 0, "nothing protected in combat")
T.check(ns.header:GetFrameRef("clickcast_header") == nil, "no ref yet")
T.eq(count(clique.viaTable, f1), 0, "Clique waits for combat to end too")
T.leaveCombat()
T.eq(count(clique.viaTable, f1), 1, "then takes the frames already listed")
T.eq(ns.header:GetFrameRef("clickcast_header"), clique.header, "the party header gets the ref after combat")
for i, h in ipairs(ns.raidHeaders) do
    T.eq(h:GetFrameRef("clickcast_header"), clique.header, "raid header " .. i .. " too")
end
T.eq(CC.Active(), "clique", "now Clique")
T.check(ns.ClickNote():find("Clique is loaded", 1, true), "and the note follows")
Options.Show("Group")
T.check(note.text:find("Clique is loaded", 1, true), "the drawn note now says Clique")
-- Another addon loading changes nothing.
local before = ns.header.attributes["frameref-clickcast_header"]
T.fire("ADDON_LOADED", "Other")
T.eq(ns.header.attributes["frameref-clickcast_header"], before, "the ref stays")

---------------------------------------------------------------------------
-- An old client with no Click Bindings, and another click-casting addon
---------------------------------------------------------------------------

T.reset()
setup()
F = T.loadAddon("Fettle", { modulesOn = true })
T.login()
CC = F.ClickCast
ns = T.world.addons.Fettle_Group.ns
T.eq(CC.Active(), "none", "no Click Bindings, no addon")
T.check(not CC.GameAvailable(), "the game has none")
local ok, why = CC.OpenGame()
T.check(not ok and why == "missing", "nothing to open")
T.check(ns.ClickNote():find("Clique", 1, true), "the note suggests a click-casting addon")
T.check(not ns.OpenClickBindings(), "the page's action reports it")
SlashCmdList.FETTLE("")
Options = T.world.addons.Fettle_Options.ns.Options
Options.Show("Group")
for _, entry in ipairs(Options.pages.Group.entries) do
    T.check(entry.type ~= "button", "no Click Bindings button where the game has none")
end
-- An addon that takes over ClickCastFrames with a metatable (not Clique).
local old = ClickCastFrames
_G.ClickCastFrames = setmetatable({}, { __newindex = function() end })
T.eq(CC.Active(), "addon", "another click-casting addon")
T.check(ns.ClickNote():find("that addon's settings", 1, true), "the note points to it")
_G.ClickCastFrames = old
-- A click-casting header set up only at login, with ClickCastHeader and
-- Clique.header different frames: ClickCastHeader is the one used.
local generic = T.newObject("Frame", "GenericClickCastHeader", UIParent)
local other = T.newObject("Frame", "OtherCliqueHeader", UIParent)
_G.ClickCastHeader = generic
_G.Clique = { header = other }
T.eq(CC.Header(), generic, "ClickCastHeader before Clique.header")
T.check(ns.header:GetFrameRef("clickcast_header") == nil, "no ref before login")
T.fire("PLAYER_LOGIN")
T.eq(ns.header:GetFrameRef("clickcast_header"), generic, "given at login: ClickCastHeader")
T.eq(ns.raidHeaders[8]:GetFrameRef("clickcast_header"), generic, "on the raid headers too")
-- Only Clique.header (no ClickCastHeader global): that one.
_G.ClickCastHeader = nil
T.eq(CC.Header(), other, "Clique.header when there is no ClickCastHeader")
T.fire("ADDON_LOADED", "Clique")
T.eq(ns.header:GetFrameRef("clickcast_header"), other, "and the headers follow")

T.done("clickcast")
