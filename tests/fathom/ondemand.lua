-- R1.14: Huddle (the LFG module) costs nothing until first opened. At login
-- only stand-ins wait: /huddle, the key binding and the game's own panel
-- each load it on first use and pass the use on.
local T = dofile("tests/lib/wow.lua")

local said = T.said

-- Enough of the group finder API for Huddle's window to open.
local function stubLFG()
    _G.C_LFGList = setmetatable({}, { __index = function() return function() return nil end end })
    _G.C_LFGList.GetAvailableCategories = function() return { 2 } end
    _G.C_LFGList.GetLfgCategoryInfo = function() return { name = "Dungeons" } end
    _G.C_LFGList.GetAvailableActivities = function() return {} end
    _G.C_LFGList.GetSearchResults = function() return 0, {} end
    _G.GameTooltip = T.newObject("GameTooltip", "GameTooltip")
    _G.HideUIPanel = function(f) f:Hide() end
end
stubLFG()

-- The key binding loads it and opens the window.
T.addon("Fathom_LFG")
local F = T.loadAddon("Fathom", { modulesOn = true })
T.login()
T.eq(F.Modules.state.LFG.status, "ready", "waits at login")
local toggleStub = _G.Fathom_LFG_Toggle
toggleStub()
T.eq(F.Modules.state.LFG.status, "loaded", "the key binding loads it")
local ns = T.world.addons.Fathom_LFG.ns
T.check(ns.Browser.IsShown(), "and opens the window")
toggleStub()
T.check(not ns.Browser.IsShown(), "the stand-in keeps toggling after it loaded")

-- Opening the game's panel loads it, and it takes over as if it was there.
T.reset()
stubLFG()
T.addon("Fathom_LFG")
F = T.loadAddon("Fathom", { modulesOn = true })
T.login()
_G.LFGParentFrame = CreateFrame("Frame", "LFGParentFrame", UIParent)
_G.LFGBrowseFrame = CreateFrame("Frame", "LFGBrowseFrame", LFGParentFrame)
LFGParentFrame:Hide()
T.fire("ADDON_LOADED", "Blizzard_GroupFinder_VanillaStyle")
T.check(not T.world.loaded.Fathom_LFG, "the panel loading doesn't load Huddle")
T.enterCombat()
LFGParentFrame:Show()
T.eq(F.Modules.state.LFG.status, "loaded", "opening the panel loads it, even in combat")
T.leaveCombat()
ns = T.world.addons.Fathom_LFG.ns
T.check(ns.blizzardButton ~= nil, "and it hooks the panel as it loads")
LFGParentFrame:Hide()
LFGParentFrame.selectedTab = 2
LFGParentFrame:Show()
T.advance(0.1)
T.check(ns.Browser.IsShown(), "the next opening shows Huddle in place of the panel")
T.check(not LFGParentFrame:IsShown(), "and closes the game's panel")

-- Opening the panel out of combat as the first use takes over at once.
T.reset()
stubLFG()
T.addon("Fathom_LFG")
F = T.loadAddon("Fathom", { modulesOn = true })
T.login()
_G.LFGParentFrame = CreateFrame("Frame", "LFGParentFrame", UIParent)
_G.LFGBrowseFrame = CreateFrame("Frame", "LFGBrowseFrame", LFGParentFrame)
LFGParentFrame:Hide()
T.fire("ADDON_LOADED", "Blizzard_GroupFinder_VanillaStyle")
LFGParentFrame.selectedTab = 2
LFGParentFrame:Show()
T.advance(0.1)
ns = T.world.addons.Fathom_LFG.ns
T.check(ns.Browser.IsShown(), "the first opening of the panel shows Huddle")
T.check(not LFGParentFrame:IsShown(), "in place of the game's panel")

-- Switched off: the stand-ins say how to switch it on and load nothing.
T.reset()
stubLFG()
T.addon("Fathom_LFG")
F = T.loadAddon("Fathom", { modulesOn = true })
T.login()
T.eq(F.Modules.SetEnabled("LFG", false), "unchanged", "switching off before it loaded needs no reload")
T.eq(F.Modules.state.LFG.status, "off", "now off")
SlashCmdList.FATHOM_LFG("")
T.check(not T.world.loaded.Fathom_LFG, "/huddle doesn't load it")
T.check(said("Switch it on in /fathom"), "and says how to switch it on")
T.eq(F.Modules.SetEnabled("LFG", true), "ready", "switching on again: waits to be opened")
T.check(not T.world.loaded.Fathom_LFG, "still not loaded")
_G.Fathom_LFG_Toggle()
T.check(T.world.loaded.Fathom_LFG, "the key binding loads it")

-- The settings window loads it so its page is listed.
T.reset()
stubLFG()
T.addon("Fathom_LFG")
T.addon("Fathom_Options")
_G.Settings = {
    RegisterCanvasLayoutCategory = function(frame, name) return { frame = frame, name = name } end,
    RegisterAddOnCategory = function() end,
}
F = T.loadAddon("Fathom", { modulesOn = true })
T.login()
SlashCmdList.FATHOM("")
T.eq(F.Modules.state.LFG.status, "loaded", "opening /fathom loads it")
T.check(F.settingsPages.LFG ~= nil, "so its settings page is there")

-- Switched on while the settings window is open: it loads once (its page
-- reopening the window must not load it again) and its page is listed.
T.reset()
stubLFG()
T.addon("Fathom_LFG")
T.addon("Fathom_Options")
T.world.sv.FathomDB = { modules = { LFG = false } }
F = T.loadAddon("Fathom", { modulesOn = true })
T.login()
SlashCmdList.FATHOM("")
local realLoad = C_AddOns.LoadAddOn
local depth, deepest, loads = 0, 0, 0
C_AddOns.LoadAddOn = function(name)
    if name ~= "Fathom_LFG" then return realLoad(name) end
    loads, depth = loads + 1, depth + 1
    deepest = math.max(deepest, depth)
    local ok, why = realLoad(name)
    depth = depth - 1
    return ok, why
end
local statuses = {}
F.bus.On("MODULE_LOADED", function(_, key, status) if key == "LFG" then statuses[#statuses + 1] = status end end)
local Options = T.world.addons.Fathom_Options.ns.Options
local lfgSwitch
for _, e in ipairs(Options.pages.general.entries) do if e.module and e.module.key == "LFG" then lfgSwitch = e end end
lfgSwitch.set(true)
T.check(F.settingsPages.LFG ~= nil, "switching it on in the window lists its page at once")
Options.Show("about")
SlashCmdList.FATHOM_LFG("help")
C_AddOns.LoadAddOn = realLoad
T.eq(deepest, 1, "never loaded while already loading")
T.eq(table.concat(statuses, ","), "loaded", "loaded once, never shown as failed")
T.check(F.settingsPages.LFG ~= nil, "its page is listed at once")

-- Switched off in the game's AddOns list: says so at login, not "on".
T.reset()
stubLFG()
T.addon("Fathom_LFG", { enabled = false })
F = T.loadAddon("Fathom", { modulesOn = true })
T.login()
T.eq(F.Modules.state.LFG.status, "failed", "a module that can't load isn't shown as waiting")
T.eq((F.Modules.StatusText("LFG")), "can't load: switched off in the game's AddOns list", "and says why")
T.check(SlashCmdList.FATHOM_LFG == nil, "no stand-in /huddle for it")

-- Switched on in Fathom with the standalone Huddle enabled: the standalone
-- keeps /huddle and the panel.
T.reset()
stubLFG()
T.addon("Fathom_LFG")
T.addon("Huddle", { loadOnDemand = false })
F = T.loadAddon("Fathom", { modulesOn = true })
T.login()
T.eq(F.Modules.state.LFG.status, "standalone", "switched on, the standalone still keeps it off")
T.check(SlashCmdList.FATHOM_LFG == nil, "no stand-in /huddle next to the standalone's")

-- With the standalone Huddle enabled nothing waits.
T.reset()
stubLFG()
T.addon("Fathom_LFG")
T.addon("Huddle", { loadOnDemand = false })
F = T.loadAddon("Fathom")
T.login()
T.eq(F.Modules.state.LFG.status, "standalone", "the standalone keeps it off")
T.check(SlashCmdList.FATHOM_LFG == nil, "no stand-in /huddle")

T.done("ondemand")
