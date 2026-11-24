-- The tooltip module (roadmap 4.2): the game's tooltip in Fettle's theme,
-- anchored to Fettle's spot or the mouse pointer; unit lines (class
-- colours, guild, level line, target, health bar); other players' item
-- level and specialization from a throttled, out-of-combat inspect queue;
-- item level, item ID and spell ID; the "which shows" choice; secret
-- values; the settings page at 100% and 130% text.
local T = dofile("tests/lib/wow.lua")
local Secret = T.Secret
local W = T.world

_G.Settings = {
    RegisterCanvasLayoutCategory = function(frame, name) return { frame = frame, name = name } end,
    RegisterAddOnCategory = function() end,
}
local tip = T.installGameTooltips()
local bar = _G.GameTooltipStatusBar
local itemRef = _G.ItemRefTooltip
rawset(RAID_CLASS_COLORS, "MAGE", { r = 0.25, g = 0.78, b = 0.92, colorStr = "ff3fc7eb" })
rawset(RAID_CLASS_COLORS, "ROGUE", { r = 1, g = 0.96, b = 0.41, colorStr = "fffff569" })
W.specNames[64] = "Frost"
W.specNames[259] = "Assassination"

-- Writing fields on the game's tooltips taints them: remember what each
-- holds now; only secure hooks (hooksecurefunc, HookScript) may add to them.
local GAME = { tip, bar, tip.NineSlice, itemRef, itemRef.NineSlice, _G.ShoppingTooltip1, _G.ShoppingTooltip2 }
local before = {}
for _, f in ipairs(GAME) do
    local keys = {}
    for k in pairs(f) do keys[k] = true end
    before[f] = keys
end
-- The mock's own bookkeeping (state a real frame keeps inside the client).
local MOCK = { shown = true, points = true, owner = true, anchor = true, numLines = true, unit = true, item = true,
    spell = true, alpha = true, barColor = true, statusBarTexture = true, barTexture = true, value = true,
    secretAspects = true, scripts = true, hooks = true, children = true, level = true, strata = true }
local function fieldsWritten()
    local bad = {}
    for _, f in ipairs(GAME) do
        for k in pairs(f) do
            if not before[f][k] and not MOCK[k] then bad[#bad + 1] = tostring(f.name or "?") .. "." .. tostring(k) end
        end
    end
    return table.concat(bad, ", ")
end

T.addon("Fettle_Options")
T.addon("Fettle_Tooltip")
local F = T.loadAddon("Fettle", { modulesOn = true })
T.login()
T.eq(F.Modules.state.Tooltip.status, "loaded", "module loaded")
T.check(F.Modules.byKey.Tooltip.optIn ~= nil, "opt-in: restyling and moving the game's tooltip is the player's choice")
local toc = T.readToc("Fettle_Tooltip/Fettle_Tooltip.toc")
T.eq(toc.LoadOnDemand, "1", "load on demand")
T.eq(toc.Dependencies, "Fettle", "needs the core")
local ns = T.world.addons.Fettle_Tooltip.ns
local host = ns.host
local db = host:GetDB()
local function color(token) return F.theme[token] end

---------------------------------------------------------------------------
-- The look
---------------------------------------------------------------------------
local skin = ns.Style.Skin(tip)
T.check(skin ~= nil and skin:IsShown(), "Fettle's backdrop behind the tooltip")
T.eq(skin:GetParent(), tip, "a frame of Fettle's on the tooltip")
T.eq(skin.bg.color[1], color("bg")[1], "the theme's background")
T.eq(skin.top.color[1], color("line2")[1], "and border")
T.eq(tip.NineSlice.alpha, 0, "the game's border faded")
T.check(ns.Style.Skin(itemRef) ~= nil, "the item link tooltip too")
T.eq(bar.statusBarTexture, "Interface\\Buttons\\WHITE8x8", "a flat health bar")
F.Themes.Set("neutral")
T.eq(skin.bg.color[1], F.Themes.builtin.neutral.bg[1], "follows the theme")
F.Themes.Set("raidsage")

---------------------------------------------------------------------------
-- Where it shows
---------------------------------------------------------------------------
local mover = ns.Anchor.mover
T.eq(F.EditMode.Position("Tooltip.anchor"), "BOTTOMRIGHT", "Fettle's spot moves in Edit Mode, bottom right by default")
mover.left, mover.bottom, mover.width, mover.height = 1700, 200, 180, 64
GameTooltip_SetDefaultAnchor(tip, UIParent)
T.eq(tip.points[1][1], "BOTTOMRIGHT", "the tooltip grows from the spot's corner nearest the screen's")
T.eq(tip.points[1][2], mover, "at Fettle's spot")
mover.left, mover.bottom = 100, 900
GameTooltip_SetDefaultAnchor(tip, UIParent)
T.eq(tip.points[1][1], "TOPLEFT", "top left on the other side of the screen")
db.anchor = "cursor"
GameTooltip_SetDefaultAnchor(tip, UIParent)
T.eq(tip.anchor, "ANCHOR_CURSOR", "or at the mouse pointer")
db.anchor = "mover"
GameTooltip_SetDefaultAnchor(itemRef, UIParent)
T.eq(itemRef.points[1][2], UIParent, "only the main tooltip is moved")

---------------------------------------------------------------------------
-- Unit tooltips
---------------------------------------------------------------------------
W.units.mouseover = { name = "Bob", class = "MAGE", className = "Mage", race = "Gnome", level = 60, isPlayer = true,
    guild = "Knights", guildRank = "Officer", health = 500, maxHealth = 1000, specID = 64, itemLevel = 245 }
db.inspect = false -- (inspecting is tested below)
W.units.mouseovertarget = { name = "Tester", is = "player", isPlayer = true, class = "PRIEST" }
T.tipUnit("mouseover")
local function line(i) return T.tipLine(tip, i) end
T.eq(line(1).textColor[1], 0.25, "name in its class colour")
T.eq(line(2).text, "<Knights> " .. ns.Code(F.Themes.builtin.raidsage.muted[1], F.Themes.builtin.raidsage.muted[2],
    F.Themes.builtin.raidsage.muted[3]) .. "Officer|r", "guild with its rank")
T.eq(line(2).textColor[1], color("good")[1], "in the theme's colour")
T.eq(line(3).text, "Level |cffffff0060|r Gnome |cff40c7ebMage|r", "one level, race and class line, coloured")
T.check(T.tipLines():find("Target: " .. ns.Code(F.Themes.builtin.raidsage.accent[1], F.Themes.builtin.raidsage.accent[2],
    F.Themes.builtin.raidsage.accent[3]) .. "You|r", 1, true), "targeting you")
T.eq(bar.barColor[1], 0.25, "health bar in the class colour, after the game's own colouring")
-- Someone else as the target.
W.units.mouseovertarget = { name = "Rat", reaction = 2, creatureType = "Critter" }
T.tipUnit("mouseover")
T.check(T.tipLines():find("Target: " .. ns.Code(F.Themes.builtin.raidsage.bad[1], F.Themes.builtin.raidsage.bad[2],
    F.Themes.builtin.raidsage.bad[3]) .. "Rat|r", 1, true), "target in its reaction colour")
W.units.mouseovertarget = nil
-- A creature.
db.inspect = true
W.units.mouseover = { name = "Hogger", level = 66, reaction = 2, creatureType = "Humanoid", classification = "elite",
    health = 100, maxHealth = 100 }
T.tipUnit("mouseover")
T.eq(line(1).textColor[1], color("bad")[1], "hostile creature's name in the bad colour")
T.eq(line(2).text, "Level |cffff1a1a66|r Elite Humanoid", "level, classification and type")
T.eq(#W.inspects, 0, "creatures are never inspected")
local boss = { name = "Boss", level = -1, reaction = 2, creatureType = "Dragonkin", classification = "worldboss" }
W.units.mouseover = boss
T.tipUnit("mouseover")
T.check(line(2).text:find("??", 1, true) and line(2).text:find("Boss Dragonkin", 1, true), "?? for a skull level")

-- Health bar styles.
db.inspect = false
W.units.mouseover = { name = "Bob", class = "MAGE", className = "Mage", race = "Gnome", level = 60, isPlayer = true,
    health = 500, maxHealth = 1000, specID = 64, itemLevel = 245 }
db.healthBar = "theme"
ns.Apply()
T.tipUnit("mouseover")
T.eq(bar.barColor[1], color("health")[1], "theme colour")
db.healthBar = "game"
ns.Apply()
T.tipUnit("mouseover")
T.eq(bar.statusBarTexture, "Interface\\TargetingFrame\\UI-StatusBar", "the game's texture back")
T.eq(bar.barColor[2], 1, "and the game's colour")
db.healthBar = "none"
ns.Apply()
T.eq(bar.alpha, 0, "hidden")
db.healthBar = "class"
ns.Apply()
T.eq(bar.alpha, 1, "shown again")

-- Your own tooltip: item level and spec from the game, no inspect.
W.player.itemLevel, W.player.race = 230.4, "Human"
W.specNames[3] = "Shadow"
db.inspect = true
T.tipUnit("player")
T.check(T.tipLines():find("Specialization | Shadow", 1, true), "your spec")
T.check(T.tipLines():find("Item level | 230", 1, true), "your item level")
T.eq(#W.inspects, 0, "without an inspect")

---------------------------------------------------------------------------
-- Inspecting other players
---------------------------------------------------------------------------
local Inspect = ns.Inspect
db.inspect = true
W.now = W.now + 10
T.tipUnit("mouseover")
T.eq(#W.inspects, 1, "hovering a player asks the game once")
T.eq(W.inspects[1], "mouseover", "for that player")
T.check(not T.tipLines():find("Item level", 1, true), "nothing to show yet")
T.check(Inspect.Busy(), "one in flight")
T.tipUnit("mouseover")
T.eq(#W.inspects, 1, "hovering again doesn't ask again")
T.inspectReady("mouseover")
T.check(T.tipLines():find("Specialization | Frost", 1, true), "the answer is added to the tooltip still showing")
T.check(T.tipLines():find("Item level | 245", 1, true), "with the item level")
T.eq(W.inspectCleared, 1, "the game's inspect is cleared after")
T.check(not Inspect.Busy(), "nothing in flight")
local lines = T.tipLines()
T.inspectReady("mouseover")
T.eq(T.tipLines(), lines, "an answer Fettle didn't ask for changes nothing")
tip:Hide()
T.tipUnit("mouseover")
T.check(T.tipLines():find("Item level | 245", 1, true), "remembered")
T.eq(#W.inspects, 1, "no new inspect")
-- Remembered for TTL seconds.
W.now = W.now + Inspect.TTL + 1
T.tipUnit("mouseover")
T.eq(#W.inspects, 2, "asked again once the answer is old")
T.inspectReady("mouseover")

-- At most one in flight, GAP seconds apart.
W.now = W.now + 10
W.units.party1 = { name = "Ann", class = "ROGUE", isPlayer = true, specID = 259, itemLevel = 200 }
W.units.party2 = { name = "Cid", class = "ROGUE", isPlayer = true, specID = 259, itemLevel = 210 }
local before2 = #W.inspects
Inspect.Request(UnitGUID("party1"), "party1")
T.eq(#W.inspects, before2 + 1, "asked at once after the gap")
Inspect.Request(UnitGUID("party2"), "party2")
T.eq(#W.inspects, before2 + 1, "the next waits while one is in flight")
T.eq(Inspect.Waiting(), 1, "queued")
T.inspectReady("party1")
T.eq(#W.inspects, before2 + 1, "and still waits for the gap")
T.advance(Inspect.GAP)
T.eq(#W.inspects, before2 + 2, "asked once the gap has passed")
T.eq(W.inspects[#W.inspects], "party2", "the queued player")
-- No answer: the next goes after WAIT seconds.
W.units.party3 = { name = "Dee", class = "ROGUE", isPlayer = true, specID = 259 }
Inspect.Request(UnitGUID("party3"), "party3")
T.advance(Inspect.WAIT - 0.1)
T.eq(W.inspects[#W.inspects], "party2", "waits for an answer")
T.advance(0.1)
T.eq(W.inspects[#W.inspects], "party3", "an unanswered inspect is given up after WAIT seconds and the next asked")
T.inspectReady("party3")
T.eq(Inspect.Get(UnitGUID("party3")).spec, "Assassination", "a spec with no item level is kept")
T.eq(Inspect.Get(UnitGUID("party3")).level, nil, "with no item level")
-- Someone else's inspect counts towards the gap.
T.advance(10)
NotifyInspect("target")
local n = #W.inspects
Inspect.Request(UnitGUID("party1"), "party1")
T.eq(#W.inspects, n, "another addon's inspect delays Fettle's")
T.advance(Inspect.GAP)
T.eq(W.inspects[#W.inspects], "party1", "until the gap has passed")
T.inspectReady("party1")
-- A queued player who is no longer that unit is dropped.
T.advance(10)
n = #W.inspects
Inspect.Request(UnitGUID("party2") .. "x", "party2")
T.eq(#W.inspects, n, "a stale queued player is dropped")
T.eq(Inspect.Waiting(), 0, "and not kept")
-- Never too many waiting.
T.advance(10)
for i = 1, Inspect.MAX_QUEUE + 3 do
    W.units["raid" .. i] = { name = "R" .. i, class = "ROGUE", isPlayer = true, specID = 259 }
    Inspect.Request(UnitGUID("raid" .. i), "raid" .. i)
end
T.eq(Inspect.Waiting(), Inspect.MAX_QUEUE, "the queue is capped")
-- Combat empties the queue and stops asking.
T.enterCombat()
T.eq(Inspect.Waiting(), 0, "combat empties the queue")
n = #W.inspects
T.advance(Inspect.WAIT + Inspect.GAP)
T.eq(#W.inspects, n, "nothing asked in combat")
W.units.party4 = { name = "Eve", class = "ROGUE", isPlayer = true, specID = 259 }
T.eq(Inspect.Request(UnitGUID("party4"), "party4"), false, "nothing queued in combat")
T.leaveCombat()
T.advance(10)
-- The game's inspect window open: nothing asked, and its inspect not cleared.
_G.InspectFrame = T.newObject("Frame", "InspectFrame", UIParent)
T.eq(Inspect.Request(UnitGUID("party4"), "party4"), false, "nothing asked while the game's inspect window is open")
InspectFrame:Hide()
Inspect.Request(UnitGUID("party4"), "party4")
T.eq(W.inspects[#W.inspects], "party4", "asked once it closes")
InspectFrame:Show()
local cleared = W.inspectCleared
T.inspectReady("party4")
T.eq(W.inspectCleared, cleared, "the game's inspect window keeps its inspect")
InspectFrame:Hide()
-- Out of range: not asked.
T.advance(10)
W.units.party5 = { name = "Fay", class = "ROGUE", isPlayer = true, specID = 259, inRange = false }
n = #W.inspects
Inspect.Request(UnitGUID("party5"), "party5")
T.eq(#W.inspects, n, "a player too far to inspect is skipped")
-- The cache stays bounded.
for i = 1, Inspect.MAX_CACHE + 5 do Inspect.Remember("Player-x-" .. i, 100, nil) end
local count = 0
for i = 1, Inspect.MAX_CACHE + 5 do if Inspect.Get("Player-x-" .. i) then count = count + 1 end end
T.check(count <= Inspect.MAX_CACHE, "the cache is bounded (" .. count .. ")")

---------------------------------------------------------------------------
-- Secret values and combat
---------------------------------------------------------------------------
T.advance(10)
W.units.mouseover = { name = "Bob", class = "MAGE", className = "Mage", race = "Gnome", level = 60, isPlayer = true,
    guild = "Knights", health = 500, maxHealth = 1000, specID = 64, itemLevel = 245 }
W.units.mouseovertarget = { name = "Zed", isPlayer = true, class = "MAGE" }
T.enterCombat()
W.identitySecret = true
n = #W.inspects
local ok, err = pcall(T.tipUnit, "mouseover")
T.check(ok, "a unit with a secret identity raises nothing (" .. tostring(err) .. ")")
T.check(tip:IsShown(), "and shows")
T.check(Secret.is(line(1):GetText()), "the game's name line is left as it is")
T.check(Secret.is(line(3):GetText()), "and its level line")
T.check(not T.tipLines():find("Target:", 1, true), "no target line from a secret name")
T.eq(#W.inspects, n, "no inspect in combat")
W.identitySecret = false
-- Hidden in combat.
db.combat = "hide"
T.tipUnit("mouseover")
T.check(not tip:IsShown(), "unit tooltips hidden in combat")
T.tipItem(19019)
T.check(tip:IsShown(), "item tooltips still show")
db.combat = "shift"
T.tipUnit("mouseover")
T.check(not tip:IsShown(), "hidden unless Shift is held")
W.mods.shift = true
T.tipUnit("mouseover")
T.check(tip:IsShown(), "shown while Shift is held")
W.mods.shift = false
db.combat = "show"
T.leaveCombat()
T.tipUnit("mouseover")
T.check(tip:IsShown(), "shown out of combat")

---------------------------------------------------------------------------
-- Items and spells
---------------------------------------------------------------------------
W.instant[19019] = { 2, 7 }
W.instant[6948] = { 15, 0 }
local levels = { [19019] = 80, [6948] = 1 }
C_Item.GetDetailedItemLevelInfo = function(item) return levels[tonumber(tostring(item):match("item:(%d+)") or item)] end
C_Item.GetItemInfo = function(item)
    local id = tonumber(tostring(item):match("item:(%d+)") or item)
    return "Item" .. id, nil, id == 19019 and 5 or 1
end
C_Item.GetItemQualityColor = function(q) if q == 5 then return 1, 0.5, 0 end return 1, 1, 1 end
T.tipItem(19019)
T.check(T.tipLines():find("Item level 80", 1, true), "item level on gear")
T.check(not T.tipLines():find("Item ID", 1, true), "item ID off by default")
T.eq(skin.top.color[1], 1, "border in the quality colour")
T.eq(skin.top.color[2], 0.5, "orange for legendary")
T.tipItem(19019, nil, { levelLine = 80 })
local _, count2 = T.tipLines():gsub("Item [Ll]evel", "")
T.eq(count2, 1, "not twice when the game already says it")
T.tipItem(6948)
T.check(not T.tipLines():find("Item level", 1, true), "none on things that aren't gear")
T.eq(skin.top.color[1], color("line2")[1], "the theme's border back after the tooltip is cleared")
db.itemID, db.spellID = true, true
T.tipItem(6948)
T.check(T.tipLines():find("Item ID | 6948", 1, true), "item ID")
T.tipItem(6948, nil, { secret = true })
T.check(not T.tipLines():find("Item ID", 1, true), "no ID from a secret")
T.tipItem(6948, itemRef)
T.check(T.tipLines(itemRef):find("Item ID | 6948", 1, true), "on the item link tooltip too")
T.tipSpell(589)
T.check(T.tipLines():find("Spell ID | 589", 1, true), "spell ID")
T.tipSpell(589, nil, true)
T.check(T.tipLines():find("Spell ID | 589", 1, true), "an aura's spell ID out of combat")
T.enterCombat()
W.aurasSecret = true
T.tipSpell(589, nil, true)
T.check(not T.tipLines():find("Spell ID", 1, true), "auras are not read in combat")
W.aurasSecret = false
T.tipSpell(589)
T.check(T.tipLines():find("Spell ID | 589", 1, true), "spells still are")
T.leaveCombat()
-- A forbidden tooltip is left alone.
local shopping = _G.ShoppingTooltip1
shopping.forbidden = true
T.tipItem(6948, shopping)
T.check(not T.tipLines(shopping):find("Item ID", 1, true), "a forbidden tooltip is never touched")
shopping.forbidden = nil

---------------------------------------------------------------------------
-- Which shows
---------------------------------------------------------------------------
ns.SetWhich("game")
T.check(not skin:IsShown(), "the game's: no backdrop of Fettle's")
T.eq(tip.NineSlice.alpha, 1, "the game's border back")
T.eq(bar.statusBarTexture, "Interface\\TargetingFrame\\UI-StatusBar", "the game's health bar back")
T.tipUnit("mouseover")
T.eq(line(1).textColor[1], 1, "no class colour")
T.check(not T.tipLines():find("Item level", 1, true), "no lines of Fettle's")
T.tipItem(6948)
T.check(not T.tipLines():find("Item ID", 1, true), "none on items either")
GameTooltip_SetDefaultAnchor(tip, UIParent)
T.eq(tip.points[1][2], UIParent, "where the game puts it")
ns.SetWhich("none")
T.tipUnit("mouseover")
T.check(not tip:IsShown(), "hidden: unit tooltips don't show")
T.tipItem(6948)
T.check(tip:IsShown(), "item tooltips do, as the game's")
T.check(not skin:IsShown(), "without Fettle's look")
ns.SetWhich("fettle")
T.check(skin:IsShown(), "Fettle's again")
T.eq(tip.NineSlice.alpha, 0, "the game's border faded again")
T.tipUnit("mouseover")
T.check(tip:IsShown(), "unit tooltips show")

-- A profile with the game's tooltip.
F.DB.CreateProfile("Plain")
F.DB.GetProfile("Plain").Tooltip = { enabled = false, hideGame = false }
F.DB.char.override = "Plain"
F.SetProfileChanged()
T.check(not skin:IsShown(), "a profile with the game's tooltip")
F.DB.char.override = nil
F.SetProfileChanged()
T.check(skin:IsShown(), "and back")
db = host:GetDB()

---------------------------------------------------------------------------
-- Settings page
---------------------------------------------------------------------------
local page = F.settingsPages.Tooltip
local function entry(label)
    for _, e in ipairs(page.options) do if e.label == label then return e end end
end
local tabs = {}
for _, e in ipairs(page.options) do if e.type == "tab" then tabs[#tabs + 1] = e.text end end
T.eq(table.concat(tabs, ","), "Look,People,Items and spells", "three tabs")
T.eq(entry("Tooltip shown").choices, F.Which.NO_BOTH, "Fettle's, the game's or hidden: one tooltip, so no both")
entry("Tooltip shown").set("game")
T.eq(entry("Tooltip shown").get(), "game", "the choice reads back")
T.check(not skin:IsShown(), "and applies")
entry("Tooltip shown").set("fettle")
for _, e in ipairs(page.options) do
    if e.tip then T.check(e.tip:find("%.$"), "tip is a sentence: " .. e.tip) end
    if e.type == "text" then T.check(e.text:find("%.$"), "text is a sentence") end
end

-- Every tab fits the settings window.
local function fits(label)
    SlashCmdList.FETTLE("")
    local Options = T.world.addons.Fettle_Options.ns.Options
    Options.Show("Tooltip")
    local shown = Options.pages.Tooltip
    T.check(shown and shown.controls.tabs ~= nil, label .. ": page shown with tabs")
    local view = Options.HEIGHT - 29 - 8 - 36
    for _, b in ipairs(shown.controls.tabs.buttons) do
        b:Click()
        T.check(shown.content.height <= view - 30, ("%s: %s fits (%d of %d px)"):format(label, b.label.text, shown.content.height, view))
    end
end
fits("100%")

-- Nothing written on the game's tooltips; nothing protected in combat.
T.eq(fieldsWritten(), "", "no fields written on the game's tooltips (secure hooks only)")
T.eq(#W.secureCalls, 0, "no protected calls in combat")

-- Logout keeps settings small.
db.anchor = "cursor"
T.fire("PLAYER_LOGOUT")
T.saveVariables("FettleDB")
local saved = W.sv.FettleDB.profiles.Default.Tooltip
T.eq(saved.anchor, "cursor", "a changed setting is saved")
T.eq(saved.healthBar, nil, "defaults aren't")

---------------------------------------------------------------------------
-- 130% text in windows: every tab still fits.
---------------------------------------------------------------------------
T.reset()
_G.Settings = {
    RegisterCanvasLayoutCategory = function(frame, name) return { frame = frame, name = name } end,
    RegisterAddOnCategory = function() end,
}
T.installGameTooltips()
T.world.sv = { FettleDB = { windowText = 1.3 } }
T.addon("Fettle_Options")
T.addon("Fettle_Tooltip")
F = T.loadAddon("Fettle", { modulesOn = true })
T.login()
T.eq(F.Kit.textScale(), 1.3, "130% in use")
fits("130%")

---------------------------------------------------------------------------
-- A client without TooltipDataProcessor or the game's tooltips: loads, no errors.
---------------------------------------------------------------------------
T.reset()
T.addon("Fettle_Tooltip")
F = T.loadAddon("Fettle", { modulesOn = true })
T.login()
T.eq(F.Modules.state.Tooltip.status, "loaded", "loads on a client with none of the game's tooltip parts")

T.done("tooltip")
