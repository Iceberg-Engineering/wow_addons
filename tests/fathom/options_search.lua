-- The settings search (Fathom_Options/Search.lua): the box over the side
-- list finds settings on every page and section from their entries,
-- without building pages; a result opens its page and section, scrolls
-- it into view and flashes it; Esc or clearing goes back.
local T = dofile("tests/lib/wow.lua")

local MODULES = { "Fathom_Units", "Fathom_Group", "Fathom_ActionBars", "Fathom_Bags", "Fathom_Minimap",
    "Fathom_Tooltip", "Fathom_DataBars", "Fathom_Skins", "Fathom_Chat", "Fathom_LFG", "Fathom_Larder", "Fathom_Gear", "Fathom_QoL" }

_G.Settings = {
    RegisterCanvasLayoutCategory = function(frame, name) return { frame = frame, name = name } end,
    RegisterAddOnCategory = function() end,
}
T.installGameTooltips()
T.installMinimap()
T.installDataBars()
T.installMicroBags()
_G.C_LFGList = setmetatable({}, { __index = function() return function() return nil end end })
_G.C_LFGList.GetAvailableCategories = function() return { 2 } end
_G.C_LFGList.GetLfgCategoryInfo = function() return { name = "Dungeons" } end
_G.C_LFGList.GetAvailableActivities = function() return {} end
_G.C_LFGList.GetSearchResults = function() return 0, {} end
T.addon("Fathom_Options")
for _, name in ipairs(MODULES) do T.addon(name) end
local F = T.loadAddon("Fathom", { modulesOn = true })
T.login()
SlashCmdList.FATHOM("")
local Options = T.world.addons.Fathom_Options.ns.Options
local Search = Options.Search
local box = Search.Box()
T.check(box ~= nil, "a search box over the side list")
T.eq(Options.Current(), "general", "the General page open")

-- Typing: searched after a short pause, for the last text only.
local function typeText(words)
    box:SetText(words)
    box.scripts.OnTextChanged(box, true)
end
local function search(words)
    typeText(words)
    T.advance(Search.DELAY + 0.01)
    return Search.found
end
local function labels(found)
    local out = {}
    for _, r in ipairs(found or {}) do out[#out + 1] = r.label end
    return out
end
local function has(found, label, page)
    for _, r in ipairs(found or {}) do
        if r.label == label and (not page or r.page == page) then return r end
    end
end

-- The box keeps out of the way: no keys until it has focus.
T.check(not box.keyboard, "no keyboard while not focused")
box.scripts.OnMouseDown(box)
T.check(box.keyboard and box:HasFocus(), "a click focuses it and takes keys")
box.scripts.OnEditFocusLost(box)
T.check(not box.keyboard, "keys let go when focus leaves")

-- Pages are not built to search them.
T.check(not Options.pages.Group.frame, "Party and raid frames page not built yet")
typeText("spa")
T.check(not Search.IsActive(), "nothing until the pause")
typeText("space between")
T.advance(Search.DELAY + 0.01)
local found = Search.found
T.check(Search.IsActive(), "results shown after the pause")
T.check(Search.results:IsShown(), "the results take the page's place")
T.check(not Options.pages.general.frame:IsShown(), "the page is hidden")
T.check(not Options.pages.Group.frame, "and still no page built for it")
local spacing = has(found, "Space between frames", "Group")
T.check(spacing ~= nil, "found a setting by its label on an unbuilt page")
T.eq(spacing.tabTitle, "Party", "with its section")
T.check(Search.Rows()[1]:IsShown(), "listed as rows")
T.check(tostring(Search.Rows()[1].label:GetText()):find(" > ", 1, true), "as Page > Section > Setting")

-- Any case, accents, and every word must match (in any order).
T.check(has(search("SPACE BETWEEN"), "Space between frames", "Group"), "any case")
T.check(has(search("spàce betwéen"), "Space between frames", "Group"), "accents ignored")
T.check(has(search("between party space"), "Space between frames", "Group"), "words in any order")
T.check(not has(search("space between banana"), "Space between frames"), "every word must match")
T.eq(#search("zzzqqq"), 0, "nothing found")
T.check(tostring(Search.heading:GetText()):find("No settings match", 1, true), "and says so")

-- Tooltip words, page and section names, and dropdown choices are found.
T.check(has(search("placeholder frames"), "Preview the raid frames", "Group"), "a tooltip's words")
T.check(#search("party size width") > 0 and has(search("party size width"), "Width", "Group"), "a section's name")
T.check(has(search("theme fonts"), "Use the theme's fonts", "text"), "a built-in page (Fonts and text)")
local mono = has(search("jetbrains"), "Numbers", "text")
T.check(mono ~= nil, "a dropdown's choices")
T.check(has(search("account default"), "Account default", "profiles"), "the Profiles page")
T.check(has(search("larder"), "Larder", "Larder"), "a page drawn by its own code, by its name")
T.check(has(search("about"), "About", "about"), "a page with only words (About), by its name")
-- Every module's page is reachable.
local pagesFound = {}
for _, r in ipairs(Search.Index()) do pagesFound[r.page] = true end
for _, key in ipairs({ "general", "profiles", "themes", "text", "Units", "Group", "ActionBars", "Bags", "Minimap",
    "Tooltip", "DataBars", "Skins", "Chat", "LFG", "Larder", "Gear", "QoL" }) do
    T.check(pagesFound[key], "settings on the " .. key .. " page are searchable")
end

-- A long list stops at the cap and counts the rest.
local all = search("a")
T.check(#all > Search.MAX, "many results")
local shownRows = 0
for _, r in ipairs(Search.Rows()) do if r:IsShown() then shownRows = shownRows + 1 end end
T.eq(shownRows, Search.MAX, "only the first " .. Search.MAX .. " listed")

-- Dynamic lists are asked on each search.
local extra = { type = "toggle", label = "Brand new switch", get = function() return false end, set = function() end }
local entries = Options.pages.QoL.entries
entries[#entries + 1] = extra
T.check(has(search("brand new"), "Brand new switch", "QoL"), "an entry added later is found")
entries[#entries] = nil

-- A greyed setting is still found, dimmed.
local greyEntry = { type = "toggle", label = "Greyed thing here", enabledWhen = function() return false end,
    get = function() return false end, set = function() end }
entries[#entries + 1] = greyEntry
search("greyed thing")
T.eq(Search.Rows()[1].result.label, "Greyed thing here", "a greyed setting is found")
T.eq(Search.Rows()[1]:GetAlpha(), F.Kit.GREYED, "shown dimmed")
entries[#entries] = nil

-- Esc goes back to the page that was open, and the box lets go.
search("space between")
box:SetFocus()
box.scripts.OnEscapePressed(box)
T.check(not Search.IsActive(), "Esc leaves the results")
T.check(not Search.results:IsShown(), "results hidden")
T.eq(Options.Current(), "general", "back on the page that was open")
T.check(Options.pages.general.frame:IsShown(), "and it shows")
T.eq(box:GetText(), "", "the box cleared")
T.check(not box:HasFocus(), "and unfocused")

-- Clearing the text goes back too.
search("space between")
box.scripts.OnMouseDown(box)
typeText("")
T.check(not Search.IsActive(), "emptied: back to the page")
T.check(Options.pages.general.frame:IsShown(), "General shows again")
T.check(box:HasFocus(), "emptying the box keeps its focus")
search("space between")
T.check(Search.IsActive(), "typing again searches again")
search("   ")
T.check(not Search.IsActive(), "only spaces: back to the page")
T.check(box:HasFocus(), "and the box keeps its focus")
box:ClearFocus()
Search.Leave(true)

-- A result opens its page and section, scrolls to it and flashes it.
UIParent.height = 300 -- a short window, so the page scrolls
Options.Fit()
local r = has(search("health class colours"), "Health in class colours", "Group")
T.check(r ~= nil, "found at the foot of the Party size section")
Search.Open(r)
local page = Options.pages.Group
T.check(not Search.IsActive(), "the results close")
T.eq(Options.Current(), "Group", "its page opened")
T.check(page.frame:IsShown(), "and shows")
T.eq(page.controls.tabs.selected, r.tab, "on its section")
local w = page.controls[r.index]
T.check(w:IsVisible(), "the setting shows")
local p = { w:GetPoint(1) }
local panel = { p[2]:GetPoint(1) }
local top = -p[#p] - panel[#panel]
local scroll = page.frame:GetVerticalScroll()
T.check(scroll > 0, "the page scrolled down to it")
T.check(top >= scroll and top + w:GetHeight() <= scroll + page.frame:GetHeight(), "scrolled into view")
T.check(page.searchFlash and page.searchFlash:IsShown(), "lit up")
T.check(page.searchFlash:GetFrameLevel() > w:GetFrameLevel(), "above the control, so its background can't hide it")
-- The page was built just now and is measured again on the next frame:
-- the setting is scrolled to again then.
T.advance(0.001)
scroll = page.frame:GetVerticalScroll()
p = { w:GetPoint(1) }
panel = { p[2]:GetPoint(1) }
top = -p[#p] - panel[#panel]
T.check(top >= scroll and top + w:GetHeight() <= scroll + page.frame:GetHeight(), "still in view after the next frame")
T.advance(Search.FLASH + 0.5)
T.check(not page.searchFlash:IsShown(), "only for a moment")
-- Enter opens the first result.
search("account default")
box.scripts.OnEnterPressed(box)
T.eq(Options.Current(), "profiles", "Enter opens the first result")

-- Keys pressed before the pause is over: the waiting search is dropped.
Options.Show("general")
typeText("space between")
box:SetFocus()
box.scripts.OnEscapePressed(box)
T.eq(box:GetText(), "", "Esc empties the box at once")
T.advance(Search.DELAY + 0.01)
T.check(not Search.IsActive(), "and no results pop up after it")
T.eq(Options.Current(), "general", "still on the page")
typeText("account default")
box.scripts.OnEnterPressed(box)
T.eq(Options.Current(), "profiles", "Enter searches at once and opens the first result")
T.advance(Search.DELAY + 0.01)
T.check(not Search.IsActive(), "no results pop up after Enter")
typeText("space between")
_G.FathomOptionsWindow:Hide()
T.advance(Search.DELAY + 0.01)
T.check(not Search.IsActive() and not Search.results:IsShown(), "nor after the window closed")
T.eq(box:GetText(), "", "the box emptied with it")
SlashCmdList.FATHOM("")

-- Picking a page in the side list leaves the results.
search("space between")
Options.navButtons[1]:Click()
T.check(not Search.IsActive(), "a page picked leaves the search")
T.eq(box:GetText(), "", "and clears the box")

-- Closing the window drops the search and the focus.
search("space between")
box:SetFocus()
_G.FathomOptionsWindow:Hide()
T.check(not box:HasFocus(), "closing lets go of the keys")
T.check(not Search.IsActive(), "and leaves the search")
SlashCmdList.FATHOM("")
T.check(not Search.results:IsShown(), "reopened on a page, not old results")

-- In combat: nothing protected.
T.world.combat = true
local ok = pcall(function()
    search("width")
    Search.Open(Search.found[1])
end)
T.check(ok, "searching and opening work in combat")
T.world.combat = false

T.done("options_search")
