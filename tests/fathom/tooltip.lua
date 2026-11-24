-- The tooltip module (roadmap 4.2): the game's tooltip in Fathom's theme,
-- anchored to Fathom's spot or the mouse pointer; unit lines (class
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
-- The hooks the module puts on the game's tooltips and functions run as
-- Fathom's code (the mock's hooksecurefunc); hookCount says which.
local _, hookCount = T.trackHooks()
local bar = _G.GameTooltipStatusBar
local itemRef = _G.ItemRefTooltip
rawset(RAID_CLASS_COLORS, "MAGE", { r = 0.25, g = 0.78, b = 0.92, colorStr = "ff3fc7eb" })
rawset(RAID_CLASS_COLORS, "ROGUE", { r = 1, g = 0.96, b = 0.41, colorStr = "fffff569" })
W.specNames[64] = "Frost"
W.specNames[259] = "Assassination"

-- Writing fields on the game's tooltips taints them: remember what each
-- holds now; only secure hooks (hooksecurefunc, HookScript) may add to them.
local GAME = { tip, bar, tip.NineSlice, itemRef, itemRef.NineSlice, _G.ShoppingTooltip1, _G.ShoppingTooltip2 }
local before = T.rememberFields(GAME)
local function fieldsWritten() return T.fieldsWritten(GAME, before) end

T.addon("Fathom_Options")
T.addon("Fathom_Tooltip")
local F = T.loadAddon("Fathom", { modulesOn = true })
T.login()
T.eq(F.Modules.state.Tooltip.status, "loaded", "module loaded")
T.check(F.Modules.byKey.Tooltip.optIn ~= nil, "opt-in: restyling and moving the game's tooltip is the player's choice")
local toc = T.readToc("Fathom_Tooltip/Fathom_Tooltip.toc")
T.eq(toc.LoadOnDemand, "1", "load on demand")
T.eq(toc.Dependencies, "Fathom", "needs the core")
local ns = T.world.addons.Fathom_Tooltip.ns
local host = ns.host
local db = host:GetDB()
local function color(token) return F.theme[token] end

---------------------------------------------------------------------------
-- The look
---------------------------------------------------------------------------
local skin = ns.Style.Skin(tip)
T.check(skin ~= nil and skin:IsShown(), "Fathom's backdrop behind the tooltip")
T.eq(skin:GetParent(), tip, "a frame of Fathom's on the tooltip")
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
T.eq(F.EditMode.Position("Tooltip.anchor"), "BOTTOMRIGHT", "Fathom's spot moves in Edit Mode, bottom right by default")
mover.left, mover.bottom, mover.width, mover.height = 1700, 200, 180, 64
GameTooltip_SetDefaultAnchor(tip, UIParent)
T.eq(tip.points[1][1], "BOTTOMRIGHT", "the tooltip grows from the spot's corner nearest the screen's")
T.eq(tip.points[1][2], mover, "at Fathom's spot")
mover.left, mover.bottom = 100, 900
GameTooltip_SetDefaultAnchor(tip, UIParent)
T.eq(tip.points[1][1], "TOPLEFT", "top left on the other side of the screen")
db.anchor = "cursor"
GameTooltip_SetDefaultAnchor(tip, UIParent)
T.eq(tip.anchor, "ANCHOR_CURSOR", "or at the mouse pointer")
db.anchor = "mover"
GameTooltip_SetDefaultAnchor(itemRef, UIParent)
T.eq(itemRef.points[1][2], UIParent, "only the main tooltip is moved")
-- Only tooltips for units are moved: an action button's (the game calls
-- the anchor function every 0.2 s for it) stays where the game put it.
local actionButton = T.newObject("CheckButton", "ActionButton1", UIParent)
actionButton.action = 1
GameTooltip_SetDefaultAnchor(tip, actionButton)
T.eq(tip.points[1][2], UIParent, "an action button's tooltip is left where the game puts it")
T.eq(tip.anchor, "ANCHOR_NONE", "and how")
local unitFrame = T.newObject("Button", "SomeUnitFrame", UIParent)
unitFrame:SetAttribute("unit", "target")
GameTooltip_SetDefaultAnchor(tip, unitFrame)
T.eq(tip.points[1][2], mover, "a unit frame's tooltip moves to Fathom's spot")
-- The pointer: the anchor type changes, the tooltip is never cleared
-- (SetOwner would clear it and run the game's OnTooltipCleared as addon code).
db.anchor = "cursor"
GameTooltip_SetDefaultAnchor(tip, UIParent)
tip:AddLine("Kept")
ns.Anchor.Place(tip, UIParent)
T.eq(tip:NumLines(), 1, "moving to the pointer doesn't clear the tooltip")
T.eq(tip:GetOwner(), UIParent, "nor change its owner")
db.anchor = "mover"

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
-- Reaction colours: 3 and below hostile, 4 neutral, 5 and above friendly.
for reaction, token in pairs({ [3] = "bad", [4] = "warn", [5] = "good" }) do
    W.units.mouseover = { name = "Npc", level = 60, reaction = reaction, creatureType = "Beast" }
    T.tipUnit("mouseover")
    T.eq(line(1).textColor[2], color(token)[2], "reaction " .. reaction .. " in the " .. token .. " colour")
end
-- Colour-blind mode (R4.4): the game's tooltip adds the reaction line
-- itself, so Fathom adds none (it couldn't tell a secret or translated
-- one was there); a creature target's name gets the word after it.
local function count(words)
    local n = 0
    for i = 1, tip:NumLines() do if line(i).text == words then n = n + 1 end end
    return n
end
db.inspect = false
W.units.mouseover = { name = "Hogger", level = 66, reaction = 2, creatureType = "Humanoid" }
T.tipUnit("mouseover")
T.eq(count("Hostile"), 0, "mode off: no reaction line")
local plain = tip:NumLines()
SetCVar("colorblindMode", "1")
T.tipUnit("mouseover")
T.eq(count("Hostile"), 1, "mode on: the game's one line, no second from Fathom")
T.eq(tip:NumLines(), plain + 1, "and nothing else added")
_G.FACTION_STANDING_LABEL2 = "Feindselig"
T.tipUnit("mouseover")
T.eq(count("Feindselig") + count("Hostile"), 1, "in another language: still one")
_G.FACTION_STANDING_LABEL2 = nil
T.tipUnit("mouseover", nil, { secretLines = true })
T.eq(tip:NumLines(), plain + 1, "the game's line secret, the reaction readable: still the game's alone")
W.units.mouseovertarget = { name = "Rat", reaction = 2, creatureType = "Critter" }
T.tipUnit("mouseover")
T.check(T.tipLines():find("Rat|r (Hostile)", 1, true), "the target's reaction in words on Fathom's line")
W.units.mouseovertarget = { name = "Bob", isPlayer = true, class = "MAGE", reaction = 2 }
T.tipUnit("mouseover")
T.check(T.tipLines():find("Bob|r", 1, true) and not T.tipLines():find("(Hostile)", 1, true),
    "a player target: class colour, no word")
W.units.mouseovertarget = { name = "Rat", reaction = 2, creatureType = "Critter" }
SetCVar("colorblindMode", "0")
T.tipUnit("mouseover")
T.check(not T.tipLines():find("(Hostile)", 1, true), "mode off: no word after the target")
W.units.mouseovertarget = nil
-- Unit lines go on the main tooltip only.
db.inspect = false
W.units.mouseover = { name = "Bob", class = "MAGE", className = "Mage", race = "Gnome", level = 60, isPlayer = true,
    guild = "Knights", health = 500, maxHealth = 1000 }
W.units.mouseovertarget = { name = "Tester", is = "player", isPlayer = true, class = "PRIEST" }
T.tipUnit("mouseover", itemRef)
T.eq(T.tipLine(itemRef, 1).textColor[1], 1, "no class colour on another tooltip")
T.check(not T.tipLines(itemRef):find("Target", 1, true), "nor a target line")
-- The guild line is only ever rewritten, never added.
T.tipUnit("mouseover", nil, { guildLine = "Knights-Realm" })
T.check(line(2).text:find("^<Knights%-Realm> "), "a guild from another realm keeps its realm")
T.tipUnit("mouseover", nil, { guildLine = "Someone else's line" })
T.check(not T.tipLines():find("<Knights>", 1, true), "no guild line added when the game's isn't found")
T.tipUnit("mouseover", nil, { secretLines = true })
T.check(not T.tipLines():find("<Knights>", 1, true), "nor when the game's lines are secret")
T.check(Secret.is(line(2):GetText()), "which are left as they are")
W.units.mouseovertarget = nil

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
T.eq(T.tipLines(), lines, "an answer Fathom didn't ask for changes nothing")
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
T.eq(#W.inspects, n, "another addon's inspect delays Fathom's")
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
-- Someone else inspects while Fathom waits: Fathom's request is dropped,
-- its answer not read, and the other's inspect not cleared.
T.advance(10)
W.units.party6 = { name = "Gus", class = "ROGUE", isPlayer = true, specID = 259, itemLevel = 190 }
Inspect.Request(UnitGUID("party6"), "party6")
T.eq(W.inspects[#W.inspects], "party6", "asked")
cleared = W.inspectCleared
NotifyInspect("party6") -- the game's inspect window, or another addon
T.check(not Inspect.Busy(), "someone else's inspect drops Fathom's waiting request")
T.inspectReady("party6")
T.eq(Inspect.Get(UnitGUID("party6")), nil, "its answer isn't read")
T.eq(W.inspectCleared, cleared, "and Fathom doesn't clear the other's inspect")
-- An answer for another player.
T.advance(10)
W.units.party7 = { name = "Hal", class = "ROGUE", isPlayer = true, specID = 259, itemLevel = 180 }
local hal = UnitGUID("party7")
Inspect.Request(hal, "party7")
T.fire("INSPECT_READY", UnitGUID("party6"))
T.check(Inspect.Busy(), "an answer for another player doesn't end Fathom's request")
T.eq(Inspect.Get(UnitGUID("party6")), nil, "and isn't read")
-- The unit shows someone else by the time the answer comes.
W.units.party7 = { name = "Ivy", class = "ROGUE", isPlayer = true, specID = 259, itemLevel = 170 }
T.fire("INSPECT_READY", hal)
T.eq(Inspect.Get(hal), nil, "an answer is not read once the unit is someone else")
T.check(not Inspect.Busy(), "but the request is over")
-- An answered request's timer never ends the next one, even if it still
-- fires (Cancel made a no-op here).
T.advance(10)
local realNewTimer = C_Timer.NewTimer
C_Timer.NewTimer = function(...)
    local t = realNewTimer(...)
    t.Cancel = function() end
    return t
end
W.units.party8 = { name = "Jo", class = "ROGUE", isPlayer = true, specID = 259, itemLevel = 160 }
W.units.party9 = { name = "Kim", class = "ROGUE", isPlayer = true, specID = 259, itemLevel = 150 }
Inspect.Request(UnitGUID("party8"), "party8")
T.advance(1)
T.inspectReady("party8")
Inspect.Request(UnitGUID("party9"), "party9")
T.advance(Inspect.GAP)
T.eq(W.inspects[#W.inspects], "party9", "the next asked after the gap")
T.advance(Inspect.WAIT - Inspect.GAP)
T.check(Inspect.Busy(), "the earlier request's timer doesn't end it")
T.inspectReady("party9")
C_Timer.NewTimer = realNewTimer
-- The game's inspect window opens while players wait.
T.advance(10)
W.units.party10 = { name = "Lee", class = "ROGUE", isPlayer = true, specID = 259, itemLevel = 140 }
W.units.party11 = { name = "Max", class = "ROGUE", isPlayer = true, specID = 259, itemLevel = 130 }
Inspect.Request(UnitGUID("party10"), "party10")
Inspect.Request(UnitGUID("party11"), "party11")
T.eq(Inspect.Waiting(), 1, "one waiting")
InspectFrame:Show()
cleared, n = W.inspectCleared, #W.inspects
T.inspectReady("party10")
T.eq(W.inspectCleared, cleared, "the window opened meanwhile: Fathom doesn't clear the inspect")
T.advance(Inspect.GAP + Inspect.WAIT)
T.eq(#W.inspects, n, "and the waiting player isn't asked")
T.eq(Inspect.Waiting(), 0, "the queue is emptied")
InspectFrame:Hide()
-- Queued by a unit token that lasts: the hovered player is also the focus.
T.advance(10)
W.units.mouseover = { name = "Lou", class = "MAGE", isPlayer = true, specID = 64, itemLevel = 250 }
W.units.focus = W.units.mouseover
T.tipUnit("mouseover")
T.eq(W.inspects[#W.inspects], "focus", "asked by a lasting token, not mouseover")
-- The answer reaches the tooltip only if it still shows that player, only
-- once, and not in combat.
local lou = UnitGUID("mouseover")
local function itemLevelLines() return select(2, T.tipLines():gsub("Item level", "")) end
Inspect.Remember("Player-1-Someone", 100, "Holy")
ns.OnInspected("Player-1-Someone")
T.eq(itemLevelLines(), 0, "an answer for someone else isn't added")
Inspect.Remember(lou, 250, "Frost")
T.enterCombat()
ns.OnInspected(lou)
T.eq(itemLevelLines(), 0, "nor in combat")
T.leaveCombat()
ns.OnInspected(lou)
T.eq(itemLevelLines(), 1, "added once out of combat")
ns.OnInspected(lou)
T.eq(itemLevelLines(), 1, "and never twice")
T.inspectReady("focus")
T.eq(itemLevelLines(), 1, "nor when the answer comes too")
W.units.focus = nil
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
-- Hide() is called only when hiding is chosen.
local hides = 0
rawset(tip, "Hide", function(self) hides = hides + 1 return T.FrameHide(self) end)
T.enterCombat()
T.tipUnit("mouseover")
T.eq(hides, 0, "with unit tooltips shown in combat, Fathom never hides the tooltip")
-- The combat setting applies with Fathom's tooltip only.
db.combat = "hide"
ns.SetWhich("game")
T.tipUnit("mouseover")
T.check(tip:IsShown(), "with the game's tooltip, the combat setting does nothing")
T.eq(hides, 0, "and nothing is hidden")
ns.SetWhich("fathom")
db.combat = "show"
T.leaveCombat()
rawset(tip, "Hide", nil)

---------------------------------------------------------------------------
-- Items and spells
---------------------------------------------------------------------------
W.instant[19019] = { 2, 7 }
W.instant[6948] = { 15, 0 }
local levels = { [19019] = 80, [6948] = 50 } -- 6948 is not gear, though it has a level
C_Item.GetDetailedItemLevelInfo = function(item) return levels[tonumber(tostring(item):match("item:(%d+)") or item)] end
C_Item.GetItemInfo = function(item)
    local id = tonumber(tostring(item):match("item:(%d+)") or item)
    return "Item" .. id, nil, id == 19019 and 5 or 1
end
C_Item.GetItemQualityColor = function(q) if q == 5 then return 1, 0.5, 0 end return 1, 1, 1 end
ns.Item.Forget() -- the items' data changed under Fathom above
T.tipItem(19019)
T.check(T.tipLines():find("Item level 80", 1, true), "item level on gear")
-- The game refreshes a hovered item's tooltip every 0.2 s (R4-P4): the
-- same item is answered from what Fathom was told, and no line's name is
-- built again.
do
    local asked, named = 0, 0
    local realInfo, realInstant, realLevel = C_Item.GetItemInfo, C_Item.GetItemInfoInstant, C_Item.GetDetailedItemLevelInfo
    C_Item.GetItemInfo = function(...) asked = asked + 1 return realInfo(...) end
    C_Item.GetItemInfoInstant = function(...) asked = asked + 1 return realInstant(...) end
    C_Item.GetDetailedItemLevelInfo = function(...) asked = asked + 1 return realLevel(...) end
    T.tipItem(19019)
    T.check(T.tipLines():find("Item level 80", 1, true), "a refresh still shows the item level")
    T.eq(skin.top.color[2], 0.5, "and the quality border")
    T.eq(asked, 0, "a refresh of the same item asks the game nothing more")
    C_Item.GetItemInfo, C_Item.GetItemInfoInstant, C_Item.GetDetailedItemLevelInfo = realInfo, realInstant, realLevel
    -- A long item tooltip, read twice for the game's own item level line.
    tip:ClearLines()
    for i = 1, 6 do tip:gameLine("Line " .. i) end
    ns.Item.OnItem(tip, { id = 19019 })
    rawset(tip, "GetName", function(self) named = named + 1 return self.name end)
    tip:ClearLines()
    for i = 1, 6 do tip:gameLine("Line " .. i) end
    ns.Item.OnItem(tip, { id = 19019 })
    rawset(tip, "GetName", nil)
    T.check(T.tipLines():find("Item level 80", 1, true), "the item level on a long tooltip")
    T.eq(named, 0, "the second read builds no line names")
    -- An item whose data isn't loaded yet: no level now, and the line
    -- once GET_ITEM_INFO_RECEIVED has filled it in (the game refreshes).
    ns.Item.Forget()
    levels[19019] = nil
    T.tipItem(19019)
    T.check(not T.tipLines():find("Item level", 1, true), "not loaded yet: no item level line")
    levels[19019] = 80
    T.tipItem(19019)
    T.check(T.tipLines():find("Item level 80", 1, true), "loaded: the item level line appears")
    -- The item's class unknown (secret, then not there): nothing kept, so
    -- the line appears once the class can be read.
    ns.Item.Forget()
    W.instant[19019] = { Secret.new(2), 7 }
    T.tipItem(19019)
    T.check(not T.tipLines():find("Item level", 1, true), "secret class: no item level line")
    W.instant[19019] = { nil, 7 }
    T.tipItem(19019)
    T.check(not T.tipLines():find("Item level", 1, true), "no class: no item level line")
    W.instant[19019] = { 2, 7 }
    T.tipItem(19019)
    T.check(T.tipLines():find("Item level 80", 1, true), "class readable: the item level line appears")
    -- A comparison tooltip beside it, refreshed with it: each keeps its own
    -- item, so neither asks the game again.
    local shop = _G.ShoppingTooltip1
    T.tipItem(6948, shop)
    asked = 0
    C_Item.GetItemInfo = function(...) asked = asked + 1 return realInfo(...) end
    C_Item.GetItemInfoInstant = function(...) asked = asked + 1 return realInstant(...) end
    C_Item.GetDetailedItemLevelInfo = function(...) asked = asked + 1 return realLevel(...) end
    T.tipItem(19019)
    T.tipItem(6948, shop)
    C_Item.GetItemInfo, C_Item.GetItemInfoInstant, C_Item.GetDetailedItemLevelInfo = realInfo, realInstant, realLevel
    T.eq(asked, 0, "the hovered and the comparison tooltip refresh with no new questions")
    T.check(T.tipLines():find("Item level 80", 1, true), "the hovered item keeps its level")
    T.tipItem(19019)
end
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
tip.forbidden = true
T.tipUnit("mouseover")
T.eq(line(1).textColor[1], 1, "a forbidden main tooltip gets no unit lines")
tip.forbidden = nil
-- A post-call that errors goes to the error handler; the tooltip still shows.
local errors = {}
local realHandler = _G.geterrorhandler
_G.geterrorhandler = function() return function(e) errors[#errors + 1] = e end end
local realInstant = C_Item.GetItemInfoInstant
C_Item.GetItemInfoInstant = function() error("item data broke") end
local okItem = pcall(T.tipItem, 19019)
T.check(okItem, "an error in a post-call never reaches the game's tooltip code")
T.eq(#errors, 1, "it goes to the error handler")
T.check(tip:IsShown(), "and the tooltip shows")
C_Item.GetItemInfoInstant = realInstant
_G.geterrorhandler = realHandler

---------------------------------------------------------------------------
-- Which shows
---------------------------------------------------------------------------
ns.SetWhich("game")
T.check(not skin:IsShown(), "the game's: no backdrop of Fathom's")
T.eq(tip.NineSlice.alpha, 1, "the game's border back")
T.eq(bar.statusBarTexture, "Interface\\TargetingFrame\\UI-StatusBar", "the game's health bar back")
T.eq(bar.barColor[1] .. "," .. bar.barColor[2], "0,1", "with the game's colour put back")
T.eq(bar.alpha, 1, "and shown")
T.tipUnit("mouseover")
T.eq(line(1).textColor[1], 1, "no class colour")
T.check(not T.tipLines():find("Item level", 1, true), "no lines of Fathom's")
T.tipItem(6948)
T.check(not T.tipLines():find("Item ID", 1, true), "none on items either")
GameTooltip_SetDefaultAnchor(tip, UIParent)
T.eq(tip.points[1][2], UIParent, "where the game puts it")
ns.SetWhich("none")
T.tipUnit("mouseover")
T.check(not tip:IsShown(), "hidden: unit tooltips don't show")
T.tipItem(6948)
T.check(tip:IsShown(), "item tooltips do, as the game's")
T.check(not skin:IsShown(), "without Fathom's look")
ns.SetWhich("fathom")
T.check(skin:IsShown(), "Fathom's again")
T.eq(tip.NineSlice.alpha, 0, "the game's border faded again")
-- Another addon's alpha on the game's border (a fader): given back as it
-- was, not 1 (R4-S4).
ns.SetWhich("game")
tip.NineSlice:SetAlpha(0.5)
ns.SetWhich("fathom")
T.eq(tip.NineSlice.alpha, 0, "faded under Fathom's")
ns.SetWhich("game")
T.eq(tip.NineSlice.alpha, 0.5, "the game's: the other addon's alpha back, not 1")
tip.NineSlice:SetAlpha(1)
ns.SetWhich("fathom")
T.eq(tip.NineSlice.alpha, 0, "and faded again")
-- Another addon's alpha set while Fathom's shows stays (only Fathom's 0
-- is given back over).
tip.NineSlice:SetAlpha(0.7)
ns.SetWhich("game")
T.eq(tip.NineSlice.alpha, 0.7, "an alpha set while faded stays")
-- A secret alpha is never recorded, compared or given back.
tip.NineSlice.GetAlpha = function() return T.Secret.new(0.5) end
ns.SetWhich("fathom")
T.eq(tip.NineSlice.alpha, 0, "a secret alpha: faded all the same")
tip.NineSlice.GetAlpha = nil
ns.SetWhich("game")
T.check(not T.Secret.is(tip.NineSlice.alpha) and tip.NineSlice.alpha == 1, "a secret alpha is never recorded: 1 back")
ns.SetWhich("fathom")
tip.NineSlice.GetAlpha = function() return T.Secret.new(0) end
ns.SetWhich("game")
tip.NineSlice.GetAlpha = nil
T.eq(tip.NineSlice.alpha, 0, "a secret alpha now: left alone")
tip.NineSlice:SetAlpha(1)
ns.SetWhich("fathom")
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
-- In combat (R4.10): every hook runs as Fathom's code and makes no
-- protected call, even with a protected unit button owning the tooltip.
---------------------------------------------------------------------------
T.eq(hookCount[_G] and hookCount[_G].GameTooltip_SetDefaultAnchor, 1, "the game's default anchor hooked once")
T.eq(hookCount[_G] and hookCount[_G].NotifyInspect, 1, "NotifyInspect hooked once")
do
    local button = T.newObject("Button", "FathomTestUnitButton", UIParent)
    button.protected = true
    button:SetAttribute("unit", "mouseover")
    local callsBefore = #W.secureCalls
    T.enterCombat()
    for _, anchor in ipairs({ "mover", "cursor" }) do
        db.anchor = anchor
        T.secure(function() GameTooltip_SetDefaultAnchor(tip, button) end) -- the game's unit frame code
        T.tipUnit("mouseover")
        T.tipItem(19019)
        T.tipSpell(589)
        T.tipSpell(589, nil, true)
        T.secure(function() NotifyInspect("target") end) -- the game's inspect window
        tip:Hide()
    end
    T.leaveCombat()
    T.eq(#W.secureCalls, callsBefore, "no hook makes a protected call in combat")
    db.anchor = "mover"
end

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
T.eq(entry("Tooltip shown").choices, F.Which.NO_BOTH, "Fathom's, the game's or hidden: one tooltip, so no both")
entry("Tooltip shown").set("game")
T.eq(entry("Tooltip shown").get(), "game", "the choice reads back")
T.check(not skin:IsShown(), "and applies")
entry("Tooltip shown").set("fathom")
-- The game's tooltip comes back without a reload: no reload note.
entry("Tooltip shown").set("none")
local printed = #W.printed
entry("Tooltip shown").set("game")
T.eq(#W.printed, printed, "no reload note when the game's tooltip is asked back")
entry("Tooltip shown").set("fathom")
T.check(entry("In combat").whyNot:find("Set \"Tooltip shown\" to Fathom's", 1, true), "the combat setting says it is for Fathom's tooltip only")
for _, e in ipairs(page.options) do
    if e.tip then T.check(e.tip:find("%.$"), "tip is a sentence: " .. e.tip) end
    if e.type == "text" then T.check(e.text:find("%.$"), "text is a sentence") end
end

-- Every section of the page opens in the settings window.
local function opens(label)
    SlashCmdList.FATHOM("")
    local Options = T.world.addons.Fathom_Options.ns.Options
    Options.Show("Tooltip")
    local shown = Options.pages.Tooltip
    T.check(shown and shown.controls.tabs ~= nil, label .. ": page shown with tabs")
    -- Each section opens from the side list (tests/fathom/page_budget.lua
    -- checks that each fits).
    for n, words in ipairs(shown.controls.tabs.labels) do
        Options.subButtons[n]:Click()
        T.eq(shown.controls.tabs.selected, n, ("%s: %s opens"):format(label, words))
    end
end
opens("100%")

-- Nothing written on the game's tooltips; nothing protected in combat.
T.eq(fieldsWritten(), "", "no fields written on the game's tooltips (secure hooks only)")
T.eq(#W.secureCalls, 0, "no protected calls in combat")

-- Logout keeps settings small.
db.anchor = "cursor"
T.fire("PLAYER_LOGOUT")
T.saveVariables("FathomDB")
local saved = W.sv.FathomDB.profiles.Default.Tooltip
T.eq(saved.anchor, "cursor", "a changed setting is saved")
T.eq(saved.healthBar, nil, "defaults aren't")

---------------------------------------------------------------------------
-- 130% text in windows: every section still opens.
---------------------------------------------------------------------------
T.reset()
_G.Settings = {
    RegisterCanvasLayoutCategory = function(frame, name) return { frame = frame, name = name } end,
    RegisterAddOnCategory = function() end,
}
T.installGameTooltips()
T.world.sv = { FathomDB = { windowText = 1.3, profiles = { Default = { Tooltip = { enabled = false, hideGame = false } } } } }
_G.ShoppingTooltip2.forbidden = true
T.addon("Fathom_Options")
T.addon("Fathom_Tooltip")
F = T.loadAddon("Fathom", { modulesOn = true })
T.login()
T.eq(F.Kit.textScale(), 1.3, "130% in use")
opens("130%")
-- The game's tooltip chosen from the start: the health bar isn't touched.
ns = T.world.addons.Fathom_Tooltip.ns
bar = _G.GameTooltipStatusBar
local frames = 0
for _, c in ipairs(bar.children) do if c.kind == "Frame" then frames = frames + 1 end end
T.eq(frames, 0, "the game's tooltip: no frame of Fathom's on the health bar")
T.eq(bar.hooks.OnValueChanged, nil, "no hook on it")
T.eq(bar.statusBarTexture, nil, "its texture untouched")
T.eq(ns.Style.Skin(_G.GameTooltip), nil, "nor a backdrop made")
ns.SetWhich("fathom")
T.check(ns.Style.Skin(_G.GameTooltip) ~= nil, "Fathom's: the backdrop")
T.eq(ns.Style.Skin(_G.ShoppingTooltip2), nil, "never on a forbidden tooltip")

---------------------------------------------------------------------------
-- A client without TooltipDataProcessor or the game's tooltips: loads, no errors.
---------------------------------------------------------------------------
T.reset()
T.addon("Fathom_Tooltip")
F = T.loadAddon("Fathom", { modulesOn = true })
T.login()
T.eq(F.Modules.state.Tooltip.status, "loaded", "loads on a client with none of the game's tooltip parts")

T.done("tooltip")
