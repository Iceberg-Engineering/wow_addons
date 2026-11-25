-- Settings that only work with Fathom's (roadmap R4.1, UX R4-U1, U7, U8):
--   - Kit.Render's enabledWhen: an entry greys out while it is false, takes
--     no change, and its tooltip says why first; checked again after every
--     change on the page and at each Refresh;
--   - Fathom.Which.Needs: the reason, named after the frame's choice;
--   - every module setting that changes only Fathom's frame is marked;
--   - the Skins offer and page say what Skins does, and the error text
--     slider says it moves the text.
local T = dofile("tests/lib/wow.lua")

local MODULES = { "Fathom_Units", "Fathom_Group", "Fathom_ActionBars", "Fathom_Bags", "Fathom_Minimap",
    "Fathom_Tooltip", "Fathom_DataBars", "Fathom_Skins" }
_G.Settings = {
    RegisterCanvasLayoutCategory = function(frame, name) return { frame = frame, name = name } end,
    RegisterAddOnCategory = function() end,
}
T.installGameTooltips()
T.installMinimap()
T.installDataBars()
T.installMicroBags()
T.addon("Fathom_Options")
for _, name in ipairs(MODULES) do T.addon(name) end
local F = T.loadAddon("Fathom", { modulesOn = true })
T.login()
local Kit, Which = F.Kit, F.Which
-- What Kit.ShowTip last put in the game's tooltip.
local shown
local setText = _G.GameTooltip.SetText
_G.GameTooltip.SetText = function(self, words, ...)
    shown = words
    return setText(self, words, ...)
end
local function hover(w)
    shown = ""
    w.scripts.OnEnter(w)
    return shown
end

---------------------------------------------------------------------------
-- Kit.Render: enabledWhen and whyNot
---------------------------------------------------------------------------
local parent = CreateFrame("Frame", nil, UIParent)
parent:SetWidth(500)
local db = { mine = true, flag = false, size = 5, pick = "a" }
local pressed, binds, resets = 0, 0, 0
local function mine() return db.mine end
local WHY = "Only while Mine is on."
local entries = {
    { type = "toggle", label = "Mine", key = "mine" },
    { type = "toggle", label = "Flag", key = "flag", enabledWhen = mine, whyNot = WHY, tip = "The flag." },
    { type = "slider", label = "Size", key = "size", min = 0, max = 10, step = 1, enabledWhen = mine, whyNot = WHY },
    { type = "dropdown", label = "Pick", key = "pick", choices = { { value = "a", text = "A" }, { value = "b", text = "B" } },
        enabledWhen = mine, whyNot = function() return WHY end },
    { type = "button", label = "Press", onClick = function() pressed = pressed + 1 end, enabledWhen = mine, whyNot = WHY },
    { type = "toggle", label = "Free", key = "flag", tip = "Always." },
    { type = "colour", label = "Paint", get = function() return { 1, 0, 0, 1 } end, set = function() end,
        bind = function() binds = binds + 1 return true end, reset = function() resets = resets + 1 end,
        tip = "A colour.", enabledWhen = mine, whyNot = WHY },
}
local _, c = Kit.Render(parent, entries, function() return db end)
local flag, size, pick, press, free, paint = c[2], c[3], c[4], c[5], c[6], c[7]
local function edge(b) return table.concat(b.border[1].color, ",") end

-- On: as before.
T.eq(flag:GetAlpha(), 1, "on: not greyed")
T.check(not flag.off and flag.offWhy == nil, "on: no reason")
T.eq(hover(flag), "The flag.", "on: the tooltip is the tip alone")
flag:Click()
T.eq(db.flag, true, "on: a click changes it")
db.flag = false
flag:Refresh()

-- A swatch on: clicks reach it.
paint:Click()
paint:Click("RightButton")
T.eq(binds .. "," .. resets, "2,1", "on: a swatch's click and right-click work (each asks bind)")
binds, resets = 0, 0
-- A dropdown list opened while on, then greyed before the pick: no change.
pick.button:Click()
local openList = Kit.DropdownPopup()
T.check(openList:IsShown(), "on: the list opens")
db.mine = false
pick:Refresh()
for _, row in ipairs(openList.rows) do
    if row:IsShown() and row.label.text == "B" then row:Click() end
end
T.eq(db.pick, "a", "a pick made after it greyed changes nothing")
db.mine = true
pick:Refresh()

-- Switched off on the page: everything that needs it greys out at once.
local edgeBefore = edge(press)
c[1]:Click()
T.eq(db.mine, false, "the switch is off")
for _, w in ipairs({ flag, size, pick, press, paint }) do
    T.eq(w:GetAlpha(), Kit.GREYED, "greyed: " .. w.label.text)
    T.check(w.off, "takes no change: " .. w.label.text)
    T.eq(w.label.token, "muted", "greyed: the label is muted: " .. w.label.text)
end
T.eq(pick.button.label.token, "muted", "and a dropdown's value")
hover(press)
T.eq(edge(press), edgeBefore, "greyed: no hover highlight")
press.scripts.OnLeave(press)
T.eq(hover(paint), WHY .. "\n\nA colour.", "a greyed swatch says why first")
paint:Click()
paint:Click("RightButton")
T.eq(binds .. "," .. resets, "0,0", "greyed: a swatch's click and right-click do nothing")
T.eq(free:GetAlpha(), 1, "an entry without enabledWhen never greys")
T.eq(hover(flag), WHY .. "\n\nThe flag.", "greyed: the reason first, then the tip")
T.eq(hover(press), WHY, "greyed with no tip: the reason alone")
T.eq(hover(pick.button), WHY, "a dropdown's button says why; whyNot may be a function")
T.eq(hover(size), WHY, "a slider's row says why")
T.eq(hover(size.slider), WHY, "and so does its bar")
T.check(size:IsMouseEnabled(), "a slider's row takes the mouse, for the tooltip")
T.eq(size.slider.mouse, false, "a greyed slider's bar takes no mouse")
flag:Click()
T.eq(db.flag, false, "greyed: a click changes nothing")
press:Click()
T.eq(pressed, 0, "greyed: a button does nothing")
pick.button:Click()
local popup = Kit.DropdownPopup()
T.check(not (popup and popup:IsShown()), "greyed: a dropdown doesn't open")

-- On again: back to normal.
c[1]:Click()
for _, w in ipairs({ flag, size, pick, press, paint }) do
    T.eq(w:GetAlpha(), 1, "back: " .. w.label.text)
    T.check(not w.off, "takes changes again: " .. w.label.text)
    T.eq(w.label.token, "text", "its own label colour back: " .. w.label.text)
end
T.eq(pick.button.label.token, "text", "and the dropdown's value")
hover(press)
T.check(edge(press) ~= edgeBefore, "the hover highlight is back")
press.scripts.OnLeave(press)
T.eq(size.slider.mouse, true, "the slider's bar takes the mouse again")
-- Greyed while the pointer is on it (R4.1 review): the highlight goes at
-- once, and leaving doesn't leave it behind.
hover(press)
T.check(edge(press) ~= edgeBefore, "hovered: highlighted")
c[1]:Click()
T.eq(edge(press), edgeBefore, "greyed under the pointer: the highlight goes")
press.scripts.OnLeave(press)
T.eq(edge(press), edgeBefore, "and stays gone after the pointer leaves")
hover(press)
c[1]:Click()
press.scripts.OnLeave(press)
T.eq(edge(press), edgeBefore, "back on while hovered, then left: at rest")
T.eq(hover(flag), "The flag.", "the reason goes with the grey")
press:Click()
T.eq(pressed, 1, "the button works again")

-- Changed elsewhere (a profile, another page): the next Refresh catches up.
db.mine = false
flag:Refresh()
T.eq(flag:GetAlpha(), Kit.GREYED, "Refresh greys it")
db.mine = true
size:Refresh()
T.eq(size:GetAlpha(), 1, "Refresh brings it back")

-- A broken enabledWhen counts as off and doesn't stop the page.
local errors = 0
local handler = _G.geterrorhandler
_G.geterrorhandler = function() return function() errors = errors + 1 end end
local _, c2 = Kit.Render(CreateFrame("Frame", nil, UIParent),
    { { type = "toggle", label = "Broken", key = "flag", enabledWhen = function() error("boom") end, whyNot = WHY } },
    function() return db end)
_G.geterrorhandler = handler
T.check(c2[1] ~= nil and errors >= 1, "a broken enabledWhen is reported and the entry still drawn")
T.eq(c2[1]:GetAlpha(), Kit.GREYED, "and shows greyed")

---------------------------------------------------------------------------
-- Which.Needs: the reason names the choice
---------------------------------------------------------------------------
local s = { enabled = true, hideGame = true }
local both = Which.Needs({ label = "Bars shown", settings = function() return s end }, { type = "toggle", key = "x" })
T.eq(both.whyNot, "Set \"Bars shown\" to Fathom's or Both to use this.", "four choices: Fathom's or Both")
local one = Which.Needs({ label = "Tooltip shown", noBoth = true, settings = function() return s end }, { type = "toggle", key = "x" })
T.eq(one.whyNot, "Set \"Tooltip shown\" to Fathom's to use this.", "no both: Fathom's")
local s2 = { enabled = false, hideGame = true }
local any = Which.Needs({ any = { { label = "Bags shown", settings = function() return s end },
    { label = "Bank shown", settings = function() return s2 end } } }, { type = "toggle", key = "x" })
T.eq(any.whyNot, "Set \"Bags shown\" or \"Bank shown\" to Fathom's or Both to use this.", "two frames: both named")
local switch = Which.Needs({ label = "Skin on", toggle = true, settings = function() return s end }, { type = "toggle", key = "x" })
T.eq(switch.whyNot, "Only while \"Skin on\" is on.", "an on/off switch")
for v, want in pairs({ fathom = true, both = true, game = false, none = false }) do
    Which.Set(s, v)
    T.eq(both.enabledWhen(), want, "enabled with " .. v)
end
Which.Set(s, "game")
T.eq(any.enabledWhen(), false, "two frames: greyed while neither is Fathom's")
Which.Set(s2, "both")
T.eq(any.enabledWhen(), true, "and not once one is")
local list = Which.Needs({ label = "X", settings = function() return s end }, { { type = "toggle" }, { type = "slider" } })
T.check(list[1].enabledWhen and list[2].enabledWhen, "a list: each entry")

---------------------------------------------------------------------------
-- Every module setting that changes only Fathom's frame is marked
---------------------------------------------------------------------------
local pages = F.settingsPages
local function find(key, label, n)
    n = n or 1
    for _, e in ipairs(pages[key].options) do
        if e.label == label then
            n = n - 1
            if n == 0 then return e end
        end
    end
end
-- [page] = { { choice, its settings path, { gated labels }, { labels that stay } } }
local function at(key, path)
    local t = F.hosts[key]:GetDB()
    for part in path:gmatch("[^%.]+") do t = t[part] end
    return t
end
local CASES = {
    { "Tooltip", "", { "Where it shows", "In combat", "Health bar", "Names in class or reaction colour", "Guild in the theme's colour",
        "Guild rank after the guild", "Level, race and class on one line", "Who they are targeting",
        "Item level and specialization of other players", "Item level on gear", "Item ID", "Spell ID",
        "Item border in the item's quality colour" }, { "Tooltip shown" } },
    { "Minimap", "map", { "Shape", "Size" }, { "Coordinates", "Gather addon buttons into a drawer" } },
    { "Minimap", "clock", { "24-hour clock", "Realm time instead of your computer's" }, {} },
    { "DataBars", "", { "XP bar", "Width", "Height", "Text", "Rested XP", "Hide at the highest level", "Reputation bar",
        "Faction name in the text" }, { "Status bars shown" } },
    { "DataBars", "micro", { "Buttons per row", "Spacing", "Fade until you point at it" }, {} },
    { "Units", "player", { "Width", "Height", "Power bar", "Name", "Level", "Health text" }, { "Class and reaction colours", "Incoming heals" } },
    { "Group", "party", { "Show yourself too", "Show your frame when you are not in a group", "The frames line up" }, {} },
    { "Group", "raid", { "Sort the raid", "Raid leader's crown and assistants' flags", "Groups per line", "Letters of the name" }, {} },
    { "ActionBars", "bar1", { "Buttons", "Buttons per row", "Button size", "Key bindings", "Macro names" }, { "Show empty buttons" } },
    { "Bags", "", { "Slots per row", "Put the window back", "Group items by kind" }, { "Quality borders", "Sell junk when a merchant opens" } },
    { "Bags", "bank", { "Bank slots per row", "Put the bank window back" }, {} },
    { "Skins", "alerts.errors", { "Error text position (up/down)" }, { "Error text" } },
}
for _, case in ipairs(CASES) do
    local key, path, gated, stays = case[1], case[2], case[3], case[4]
    local settings = path == "" and F.hosts[key]:GetDB() or at(key, path)
    local was = { settings.enabled, settings.hideGame }
    for _, label in ipairs(gated) do
        local e = find(key, label)
        T.check(e and e.enabledWhen and type(e.whyNot) == "string" and e.whyNot:find("^Set \".-\" to Fathom's"),
            key .. ": " .. label .. " is marked, with a reason")
        if e and e.enabledWhen then
            settings.enabled, settings.hideGame = true, true
            T.eq(e.enabledWhen(), true, key .. ": " .. label .. " with Fathom's")
            settings.enabled, settings.hideGame = false, false
            T.eq(e.enabledWhen(), false, key .. ": " .. label .. " with the game's")
            settings.enabled, settings.hideGame = false, true
            T.eq(e.enabledWhen(), false, key .. ": " .. label .. " hidden")
        end
    end
    for _, label in ipairs(stays) do
        local e = find(key, label)
        T.check(e and not e.enabledWhen, key .. ": " .. label .. " works with every choice")
    end
    settings.enabled, settings.hideGame = was[1], was[2]
end
-- Settings two frames share grey only while neither is Fathom's: the
-- bag and bank windows' slot size and spacing, and the party and raid
-- frames' class colours, heals and absorbs.
local SHARED = {
    { "Bags", "", "bank", { "Slot size", "Spacing" }, "Set \"Bags shown\" or \"Bank shown\" to Fathom's or Both to use this." },
    { "Group", "party", "raid", { "Health in class colours", "Incoming heals", "Your heals apart from others'", "Absorb shields", "Heal absorbs" },
        "Set \"Party frames shown\" or \"Raid frames shown\" to Fathom's or Both to use this." },
}
for _, case in ipairs(SHARED) do
    local key, a, b = case[1], case[2], case[3]
    local first = a == "" and F.hosts[key]:GetDB() or at(key, a)
    local second = at(key, b)
    local was = { first.enabled, first.hideGame, second.enabled, second.hideGame }
    for _, label in ipairs(case[4]) do
        local e = find(key, label)
        T.eq(e and e.whyNot, case[5], key .. ": " .. label .. " names both choices")
        if e and e.enabledWhen then
            Which.Set(first, "game"); Which.Set(second, "none")
            T.eq(e.enabledWhen(), false, key .. ": " .. label .. " greyed with neither Fathom's")
            Which.Set(second, "fathom")
            T.eq(e.enabledWhen(), true, key .. ": " .. label .. " with the second")
            Which.Set(first, "both"); Which.Set(second, "game")
            T.eq(e.enabledWhen(), true, key .. ": " .. label .. " with the first")
        end
    end
    first.enabled, first.hideGame, second.enabled, second.hideGame = was[1], was[2], was[3], was[4]
end
-- Coordinate decimals need the coordinates on.
local decimals = find("Minimap", "Coordinate decimals")
T.eq(decimals.whyNot, "Set \"Coordinates\" to Fathom's or Both to use this.", "coordinate decimals need Fathom's coordinates")
F.hosts.Minimap:GetDB().coords.enabled = false
T.eq(decimals.enabledWhen(), false, "greyed with coordinates off")
F.hosts.Minimap:GetDB().coords.enabled = true
T.eq(decimals.enabledWhen(), true, "and not with them on")

-- A skin's option that needs the skin says so; the world map's work alone.
local quality = find("Skins", "Item slot borders in the item's quality colour")
T.eq(quality.whyNot, "Only while \"Character panel in your theme\" is on.", "the character skin's option needs the skin")
F.hosts.Skins:GetDB().character.enabled = false
T.eq(quality.enabledWhen(), false, "greyed with the skin off")
F.hosts.Skins:GetDB().character.enabled = true
T.eq(quality.enabledWhen(), true, "and not with it on")
T.check(not find("Skins", "Coordinates on the map").enabledWhen, "the world map's coordinates work with the skin off")

---------------------------------------------------------------------------
-- Skins says what it does
---------------------------------------------------------------------------
local offer = F.Modules.byKey.Skins.optIn
for _, words in ipairs({ "quest tracker", "world map", "character panel", "talent window", "spellbook", "loot window",
    "error text", "raid warnings", "toasts", "hidden", "moved up or down" }) do
    T.check(offer:find(words, 1, true), "the offer names " .. words)
end
local intro = pages.Skins.options[1].text
T.check(intro:find("Fathom's, the game's or hidden", 1, true), "the page intro names the three choices")
T.check(intro:find("Errors and alerts", 1, true), "and the section that has them")
T.check(intro:find("The quest tracker", 1, true), "and the quest tracker, which has them too (R4.2)")
T.check(offer:find("The quest tracker, your buffs and debuffs and those three can also be hidden", 1, true), "the offer says the tracker and your buffs and debuffs can be hidden (R4.2, 2.9)")
T.check(intro:find("your buffs and debuffs", 1, true), "the page intro names your buffs and debuffs, which have the three choices too (2.9)")
local slider = find("Skins", "Error text position (up/down)")
T.check(slider and slider.type == "slider", "the error text slider says it is a position")
T.check(not find("Skins", "Error text height"), "the old name is gone")
T.check(slider.tip:find("up (more) or down (less), in pixels", 1, true), "its tooltip says which way and in what")

-- In the settings window: the slider greys when the error text is the
-- game's, and says why.
SlashCmdList.FATHOM("")
local Options = T.world.addons.Fathom_Options.ns.Options
local skinsPage = Options.pages.Skins
local alertsTab
for n, e in ipairs(skinsPage.entries) do
    if e.type == "tab" and e.text == "Errors and alerts" then alertsTab = n end
end
local tabNo = 0
for n = 1, alertsTab do if skinsPage.entries[n].type == "tab" then tabNo = tabNo + 1 end end
Options.Show("Skins", tabNo)
skinsPage = Options.pages.Skins -- (made again as the window collects pages)
local errorChoice, moveRow
for i, e in pairs(skinsPage.entries) do
    if e.label == "Error text" then errorChoice = skinsPage.controls[i] end
    if e.label == "Error text position (up/down)" then moveRow = skinsPage.controls[i] end
end
T.check(errorChoice and moveRow, "both drawn")
local function choose(dropdown, text)
    dropdown.button:Click()
    local p = Kit.DropdownPopup()
    for _, row in ipairs(p.rows) do
        if row:IsShown() and row.label.text == text then return row:Click() end
    end
    error("no choice " .. text)
end
choose(errorChoice, "Fathom's")
T.eq(moveRow:GetAlpha(), 1, "Fathom's error text: the slider works")
choose(errorChoice, "The game's")
T.eq(moveRow:GetAlpha(), Kit.GREYED, "the game's error text: the slider greys out")
T.check(hover(moveRow):find("^Set \"Error text\" to Fathom's to use this%."), "and its tooltip says why first")
choose(errorChoice, "Neither (hidden)")
T.eq(moveRow:GetAlpha(), Kit.GREYED, "hidden: greyed too")
choose(errorChoice, "Fathom's")
T.eq(moveRow:GetAlpha(), 1, "Fathom's again: back")

-- A change made outside the page (a slash command, the wizard) greys the
-- open page too, and closes a colour picker left open.
local errorsChoice = { label = "Error text", noBoth = true, host = F.hosts.Skins, noun = "error text",
    settings = function() return F.hosts.Skins:GetDB().alerts.errors end,
    apply = function() end, wasHidden = function() return false end }
Kit.pickerOwner = moveRow
Which.Change(errorsChoice, "game")
T.eq(moveRow:GetAlpha(), Kit.GREYED, "changed from outside: the open page greys at once")
T.eq(Kit.pickerOwner, nil, "and a colour picker left open is closed")
Which.Change(errorsChoice, "fathom")
T.eq(moveRow:GetAlpha(), 1, "and comes back")

T.done("greyed")
