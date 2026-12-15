-- Huddle: saved settings, events, the /huddle command, the key binding and
-- the hook on the game's Looking For Group panel.

local addonName, ns = ...

ns.VERSION = (C_AddOns and C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata(addonName, "Version"))
    or (GetAddOnMetadata and GetAddOnMetadata(addonName, "Version")) or "dev"

local Core = ns.Core
local CHAT_PREFIX = "|cffff8000Huddle|r: "

-- Whole sentences, starting with a capital (roadmap 2.17).
function ns.Print(msg)
    print(CHAT_PREFIX .. msg:gsub("^%l", string.upper))
end

---------------------------------------------------------------------------
-- Saved settings (account-wide)
---------------------------------------------------------------------------

-- How Huddle meets the game's Looking For Group panel (any tab):
--   replace: opening the panel opens Huddle instead (default)
--   beside:  Huddle opens next to the panel
--   off:     only /huddle, the key binding, or the Huddle flag on the game's browse tab
--   hide:    opening the panel opens nothing (it closes again); /huddle, the
--            key binding and /huddle blizzard still work (roadmap R2.4)
ns.MODES = { "replace", "beside", "off", "hide" }

local defaultFilters = ns.DefaultFilters
local DEFAULTS = ns.DEFAULTS

-- The anchor points a saved position may name.
local POINTS = {
    CENTER = true, TOP = true, BOTTOM = true, LEFT = true, RIGHT = true,
    TOPLEFT = true, TOPRIGHT = true, BOTTOMLEFT = true, BOTTOMRIGHT = true,
}
local function finite(v)
    return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end

local db

function ns.GetDB()
    if not db then
        db = ns.host:GetDB()
        for k, v in pairs(DEFAULTS) do
            if db[k] == nil then db[k] = v end
        end
        local valid = false
        for _, m in ipairs(ns.MODES) do
            if db.mode == m then valid = true end
        end
        if not valid then db.mode = DEFAULTS.mode end
        if not Core.SORT_KEYS[db.sortKey] then db.sortKey = DEFAULTS.sortKey end
        if db.categoryID ~= nil and type(db.categoryID) ~= "number" then db.categoryID = nil end
        local m = db.listMood
        if m ~= nil and not (type(m) == "number" and m >= 1 and m <= 4 and m % 1 == 0) then db.listMood = nil end
        local p = db.point
        if p ~= nil and not (type(p) == "table" and POINTS[p[1]] and POINTS[p[2]]
            and finite(p[3]) and finite(p[4])) then
            db.point = nil
        end
        local f = type(db.filters) == "table" and db.filters or {}
        local fresh = defaultFilters()
        for k, v in pairs(fresh) do
            if f[k] == nil or (type(v) == "table" and type(f[k]) ~= "table") then f[k] = v end
        end
        for _, k in ipairs({ "minLevel", "maxLevel" }) do
            if f[k] ~= nil and type(f[k]) ~= "number" then f[k] = nil end
        end
        if type(f.nearDungeon) ~= "boolean" then f.nearDungeon = false end
        if type(f.text) ~= "string" then f.text = "" end
        if f.show ~= "all" and f.show ~= "players" and f.show ~= "groups" then f.show = "all" end
        db.filters = f
    end
    return db
end

function ns.ResetFilters()
    local d = ns.GetDB()
    d.filters = defaultFilters()
    ns.Refresh()
end

---------------------------------------------------------------------------
-- Refreshing the list (results change a lot while searching; batch them)
---------------------------------------------------------------------------

local pending = false

function ns.Refresh()
    if ns.Browser and ns.Browser.IsShown() then ns.Browser.Render() end
end

function ns.RequestRefresh()
    if pending then return end
    pending = true
    C_Timer.After(0.1, function()
        pending = false
        ns.Refresh()
    end)
end

---------------------------------------------------------------------------
-- The game's Looking For Group panel (Blizzard_GroupFinder_VanillaStyle)
---------------------------------------------------------------------------

local hooked = false
ns.showBlizzard = false -- true while the player asked for the game's own panel

local function blizzardReady()
    return LFGBrowseFrame ~= nil and LFGParentFrame ~= nil
end

-- Opens the game's own panel on the browse tab, leaving Huddle out of it
-- until the panel closes again.
function ns.OpenBlizzardPanel(tab)
    if not blizzardReady() or not LFGVanilla_ShowFrame then
        ns.Print("The game's Looking For Group panel isn't loaded.")
        return
    end
    if InCombatLockdown() then
        ns.Print("Can't open the game's panel in combat.")
        return
    end
    ns.showBlizzard = true
    if ns.Browser then ns.Browser.Hide() end
    LFGVanilla_ShowFrame(tab or 2)
end

local WHO_TAB = 3

-- The game panel's alpha before Huddle made it see-through (nil: Huddle
-- hasn't); put back by UnveilPanel.
local veiledAlpha
function ns.UnveilPanel()
    if veiledAlpha == nil then return end
    LFGParentFrame:SetAlpha(veiledAlpha)
    veiledAlpha = nil
end

-- The game's Looking For Group panel just opened (any tab). Its tab is set
-- just after it shows, so we look a frame later. The Who tab (/who results)
-- is left alone. Every other tab opens Huddle's list: the panel reopens on
-- whichever tab it was last on, so the tab says little about what you want,
-- and your listing is one click away (the title bar's listing button).
function ns.OnBlizzardPanelShown()
    local d = ns.GetDB()
    if ns.showBlizzard or d.mode == "off" then return end
    -- Never in combat (panels are touchy then).
    if (d.mode == "replace" or d.mode == "hide") and InCombatLockdown() then return end
    local wasOpen = ns.Browser.IsShown() and not ns.Browser.IsDocked()
    -- Replacing it: draw it see-through until we know its tab, so it doesn't
    -- flash up for a frame. Every way out below makes it solid again (and
    -- OnHide does too); only an alpha Huddle set is ever put back.
    if d.mode == "replace" or d.mode == "hide" then
        if not veiledAlpha then veiledAlpha = LFGParentFrame:GetAlpha() end
        LFGParentFrame:SetAlpha(0)
    end
    C_Timer.After(0, function()
        local solid = ns.UnveilPanel
        if ns.showBlizzard or d.mode == "off" or not LFGParentFrame:IsShown() then return solid() end
        local tab = LFGParentFrame.selectedTab
        if tab == WHO_TAB then return solid() end
        if d.mode == "beside" then
            solid()
            ns.Browser.Show("beside")
            return
        end
        if InCombatLockdown() then return solid() end
        solid() -- (nothing is drawn before the hide)
        HideUIPanel(LFGParentFrame)
        if d.mode == "hide" then return end
        if wasOpen then
            -- The panel's key or button pressed while Huddle was open: close it.
            ns.Browser.Hide()
        else
            ns.Browser.Show()
        end
    end)
end

function ns.OnBlizzardPanelHidden()
    ns.showBlizzard = false
    ns.UnveilPanel()
    if ns.Browser and ns.Browser.IsDocked() then ns.Browser.Hide() end
end

function ns.HookBlizzard()
    if hooked or not blizzardReady() then return false end
    hooked = true
    LFGParentFrame:HookScript("OnShow", function() ns.OnBlizzardPanelShown() end)
    LFGParentFrame:HookScript("OnHide", function() ns.OnBlizzardPanelHidden() end)
    -- The game's own listing tab wants its note box back from Huddle.
    if LFGListingFrame then
        LFGListingFrame:HookScript("OnShow", function() ns.Listing.OnGameListingShown() end)
        LFGListingFrame:HookScript("OnHide", function() ns.RequestRefresh() end)
    end
    -- A way back into Huddle from the game's panel: Huddle's flag, next to
    -- the browse tab's gear (the other tabs have controls up there).
    local b = CreateFrame("Button", nil, LFGBrowseFrame)
    b:SetSize(22, 22)
    local gear = LFGBrowseFrame.OptionsButton
    if gear then
        b:SetPoint("RIGHT", gear, "LEFT", -4, 0)
    else
        b:SetPoint("TOPRIGHT", LFGBrowseFrame, "TOPRIGHT", -38, -31)
    end
    local icon = b:CreateTexture(nil, "ARTWORK")
    icon:SetTexture(ns.UI.LOGO)
    icon:SetAllPoints()
    icon:SetAlpha(0.8)
    b:SetScript("OnEnter", function(self)
        icon:SetAlpha(1)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:AddLine("Huddle")
        GameTooltip:AddLine("Open the Looking For Group list with filters and sorting.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function()
        icon:SetAlpha(0.8)
        GameTooltip:Hide()
    end)
    b:SetScript("OnClick", function()
        ns.showBlizzard = false
        if not InCombatLockdown() then HideUIPanel(LFGParentFrame) end
        ns.Browser.Show()
    end)
    ns.blizzardButton = b
    return true
end

---------------------------------------------------------------------------
-- Opening and closing
---------------------------------------------------------------------------

-- Global names come from the build's prefix (Huddle or Fathom_LFG), so the
-- two builds never share a global: <prefix>_Toggle for the key binding
-- (each build's Bindings.xml calls its own), SLASH_<PREFIX>1 for /huddle.
local PREFIX = ns.host.prefix
local function Toggle()
    if ns.Browser.IsShown() then
        ns.Browser.Hide()
    else
        ns.Browser.Show()
    end
end
ns.Toggle = Toggle
_G[PREFIX .. "_Toggle"] = Toggle
-- Fathom's core names its own binding (Fathom/Init.lua).
if not ns.host.isFathom then
    _G["BINDING_HEADER_" .. PREFIX:upper()] = "Huddle"
    _G["BINDING_NAME_" .. PREFIX:upper() .. "_TOGGLE"] = "Open or close Huddle"
end

---------------------------------------------------------------------------
-- /huddle
---------------------------------------------------------------------------

local MODE_TEXT = {
    replace = ns.host.L["Huddle opens in place of the game's Looking For Group panel."],
    beside = ns.host.L["Huddle opens next to the game's Looking For Group panel."],
    off = ns.host.L["Huddle opens only with /huddle, its key binding or the Huddle flag on the game's browse tab."],
    hide = ns.host.L["Opening the game's Looking For Group panel opens nothing. Huddle opens only with /huddle or its key binding."],
}
ns.MODE_TEXT = MODE_TEXT

function ns.SetMode(mode)
    ns.GetDB().mode = mode
    ns.Print(MODE_TEXT[mode])
end

local HELP = {
    "/huddle - open or close the window",
    "/huddle mode replace, beside, off or hide - how Huddle meets the game's Looking For Group panel",
    "/huddle list - list yourself (or your group)",
    "/huddle blizzard - open the game's own panel",
    "/huddle clear - clear all filters",
    "/huddle reset - move the window back to the middle of the screen",
}

_G["SLASH_" .. PREFIX:upper() .. "1"] = "/huddle"
SlashCmdList[PREFIX:upper()] = function(msg)
    local cmd, arg = (msg or ""):lower():match("^%s*(%S*)%s*(.-)%s*$")
    if cmd == "" or cmd == "show" or cmd == "toggle" then
        Toggle()
    elseif cmd == "help" then
        for _, line in ipairs(HELP) do ns.Print(line) end
    elseif cmd == "mode" then
        if MODE_TEXT[arg] then
            ns.SetMode(arg)
        else
            -- No value: say the mode; a wrong one: only the usage.
            if arg == "" then
                ns.Print(MODE_TEXT[ns.GetDB().mode] .. " Change it with /huddle mode replace, beside, off or hide.")
            else
                ns.Print(ns.host.L["Usage: %s."]:format("/huddle mode replace, beside, off or hide"))
            end
        end
    elseif cmd == "list" then
        ns.Browser.Show()
        if not ns.Listing.IsOpen() then ns.Listing.Open() end
    elseif cmd == "blizzard" or cmd == "blizz" then
        ns.OpenBlizzardPanel(2)
    elseif cmd == "clear" then
        ns.ResetFilters()
        ns.Print("Filters cleared.")
    elseif cmd == "reset" then
        ns.GetDB().point = nil
        ns.Browser.ResetPosition()
        ns.Print("Window moved back to the middle of the screen.")
    else
        ns.Print(ns.host.L["Unknown command '%s'. Type /huddle help."]:format(cmd))
    end
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------

-- This addon's files have loaded: set up. From its own ADDON_LOADED, or
-- (inside Fathom) from the core right after it loads the module, as the
-- client may not pass a load-on-demand addon its own ADDON_LOADED when it
-- is loaded during another addon's (2026-11-24). The event, when it
-- comes, is during the load and so first; the core's call then does nothing.
-- Inside Fathom a late event does nothing either; a standalone sets up again
-- on every ADDON_LOADED of its own, as before.
local loaded = false
local function onLoaded(fromEvent)
    if loaded and (not fromEvent or ns.host.OnLoaded) then return end
    loaded = true
    ns.setups = (ns.setups or 0) + 1 -- (the tests count them)
    ns.GetDB()
    -- Switched on in Fathom after login: PLAYER_LOGIN has been.
    if IsLoggedIn() then
        ns.HookBlizzard()
        -- Loaded by opening the game's panel (Fathom loads Huddle
        -- when first opened): take over as if it opened now. (If the
        -- hook just added also runs for this opening, the second
        -- takeover finds the panel hidden and does nothing.)
        if LFGParentFrame and LFGParentFrame:IsShown() then ns.OnBlizzardPanelShown() end
    end
end
if ns.host.OnLoaded then ns.host:OnLoaded(function() onLoaded(false) end) end

local events = CreateFrame("Frame")
ns.events = events
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("LFG_LIST_SEARCH_RESULTS_RECEIVED")
events:RegisterEvent("LFG_LIST_SEARCH_RESULT_UPDATED")
events:RegisterEvent("LFG_LIST_SEARCH_FAILED")
events:RegisterEvent("LFG_LIST_AVAILABILITY_UPDATE")
events:RegisterEvent("LFG_LIST_ACTIVE_ENTRY_UPDATE")
events:RegisterEvent("GROUP_ROSTER_UPDATE")
events:RegisterEvent("PARTY_LEADER_CHANGED") -- who may start a role check
events:RegisterEvent("PLAYER_LEVEL_UP")
events:RegisterEvent("CVAR_UPDATE")
events:RegisterEvent("ZONE_CHANGED_NEW_AREA") -- your zone is part of "in your zone"
events:RegisterEvent("PLAYER_REGEN_ENABLED") -- the listing page can borrow the note box again
events:SetScript("OnEvent", function(_, event, arg1)
    if event == "ADDON_LOADED" then
        if arg1 == addonName then
            onLoaded(true)
        elseif arg1 == "Blizzard_GroupFinder_VanillaStyle" then
            Core.ClearCache() -- its level-filtered activity list is there now
            ns.HookBlizzard()
        end
    elseif event == "PLAYER_LOGIN" then
        ns.HookBlizzard()
    elseif event == "LFG_LIST_SEARCH_RESULTS_RECEIVED" then
        ns.searching = false
        ns.searchFailed = false
        Core.Invalidate()
        ns.RequestRefresh()
    elseif event == "LFG_LIST_SEARCH_RESULT_UPDATED" then
        Core.Invalidate(arg1) -- just that result is read again
        ns.RequestRefresh()
    elseif event == "LFG_LIST_AVAILABILITY_UPDATE" or event == "PLAYER_LEVEL_UP"
        or (event == "CVAR_UPDATE" and arg1 == "disableSuggestedLevelActivityFilter") then
        Core.ClearCache()
        Core.Invalidate()
        ns.RequestRefresh()
    elseif event == "CVAR_UPDATE" then
        return
    elseif event == "LFG_LIST_ACTIVE_ENTRY_UPDATE" then
        ns.Listing.OnEntryUpdate()
        Core.Invalidate() -- "your listing" may have changed
        ns.RequestRefresh()
    elseif event == "LFG_LIST_SEARCH_FAILED" then
        ns.searching = false
        ns.searchFailed = true
        Core.Invalidate()
        ns.RequestRefresh()
    else
        if event == "GROUP_ROSTER_UPDATE" then Core.Invalidate() end
        ns.RequestRefresh()
    end
end)
