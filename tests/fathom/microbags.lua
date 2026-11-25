-- The micro menu bar and the bag bar (roadmap 4.4) against a mock of the
-- 12.x client's micro menu (tests/lib/wow.lua, T.installMicroBags): the
-- game's own buttons moved into bars of Fathom's, laid out from the
-- settings, put back when the game re-lays them out (one pass, never
-- nested), lent to the game's vehicle bar and pet battle frame and taken
-- back after, given back to the game without a reload, game rules
-- (WoW Forever) followed, never moved in combat, the game's layout never
-- run from Fathom's code, and no fields written on the game's frames.
local T = dofile("tests/lib/wow.lua")
-- Every game frame this suite hides is checked against what its code calls
-- on its parent (tests/lib/parents.lua), before each reset and at the end.
T.auditHeld = true
local W

local settingsStub = T.settingsStub

-- Secure hooks run as addon code (T.trackHooks). The keys they add are
-- remembered: they are the only keys addon code may add to the game's
-- frames.
local hooked, hookCount

local game
local function world(opts)
    settingsStub()
    T.installTooltip()
    T.installDataBars()
    game = T.installMicroBags(opts)
    hooked, hookCount = T.trackHooks()
    W = T.world
end

local before = {}
local function remember(frames)
    for _, f in ipairs(frames) do
        local keys = {}
        for k in pairs(f) do keys[k] = true end
        before[f] = keys
    end
end
local function fieldsWritten() return T.fieldsWritten(nil, before, hooked) end

local function load()
    T.addon("Fathom_Options")
    T.addon("Fathom_DataBars")
    local F = T.loadAddon("Fathom", { modulesOn = true })
    T.login()
    return F, W.addons.Fathom_DataBars.ns
end

local function allIn(list, parent)
    for _, b in ipairs(list) do
        if b:GetParent() ~= parent then return false, b.name end
    end
    return true
end
local function names(list)
    local out = {}
    for _, b in ipairs(list) do out[#out + 1] = (b.name:gsub("MicroButton$", ""):gsub("BagSlot$", "")) end
    return table.concat(out, ",")
end

world()
T.strictFrames = true
local all = { MicroMenu, MicroMenuContainer, BagsBar, OverrideActionBar, PetBattleFrame }
for _, b in ipairs(game.micro) do all[#all + 1] = b end
for _, b in ipairs(game.bags) do all[#all + 1] = b end
remember(all)

local F, ns = load()
T.eq(F.Modules.state.DataBars.status, "loaded", "module loaded")
local _, tocFiles = T.readToc("Fathom_DataBars/Fathom_DataBars.toc")
T.check(table.concat(tocFiles, ","):find("Buttons.lua,MicroBags.lua,DataBars.lua", 1, true) ~= nil,
    "the button bars load before the page that uses them")
local host = ns.host
local db = host:GetDB()
local micro, bags = ns.microBar, ns.bagBar
local Hidden = ns.ButtonBar.Hidden()
local store, help = _G.StoreMicroButton, _G.HelpMicroButton

-- A button's place in Fathom's bar: its centre from the bar's top left.
local function at(b)
    local p = b.points[1]
    if not p or #b.points ~= 1 then return "?" end
    local rel = p[2] == micro.inner and "micro" or (p[2] == bags.inner and "bags" or tostring(p[2] and p[2].name))
    return ("%s %s %s %g,%g"):format(p[1], rel, p[3], p[4], p[5])
end
local function size(bar)
    return bar.frame.width .. "x" .. bar.frame.height
end
local function anchoredTo(list, frame)
    for _, b in ipairs(list) do
        for _, p in ipairs(b.points) do
            if p[2] ~= frame and p[2] ~= nil and type(p[2]) == "table" and p[2] ~= MicroMenu
                and p[2] ~= BagsBar and not p[2].layoutIndex and p[2].kind ~= "Button" then
                return false, b.name
            end
        end
        if frame and b.points[1] and b.points[1][2] ~= frame then return false, b.name end
    end
    return true
end

---------------------------------------------------------------------------
-- Fathom's by default: the buttons the game put in MicroMenu
---------------------------------------------------------------------------
T.eq(ns.MicroWhich(), "fathom", "micro menu: Fathom's by default")
T.eq(ns.BagsWhich(), "fathom", "bag bar: Fathom's by default")
T.eq(names(ns.MicroButtons()), "Character,Profession,PlayerSpells,Achievement,QuestLog,Housing,Guild,LFD,Collections,EJ,Help,Store,MainMenu",
    "MicroMenu's buttons, in their layoutIndex order")
T.check(allIn(game.micro, micro.inner), "every micro button is in Fathom's bar")
T.check(allIn(game.bags, bags.inner), "every bag button is in Fathom's bar")
T.check(micro.frame:IsShown() and bags.frame:IsShown(), "both bars show")
T.eq(micro:Count(), 13, "thirteen micro buttons held")
T.eq(W.taintedMenuLayouts, 0, "taking them ran none of the game's layout from Fathom's code")
-- One row of the twelve shown (the help button is hidden by the game).
T.eq(at(game.micro[1]), "CENTER micro TOPLEFT 16,-20", "the character button first")
T.eq(at(game.micro[2]), "CENTER micro TOPLEFT 48,-20", "the next beside it")
T.eq(at(game.micro[13]), "CENTER micro TOPLEFT 368,-20", "the game menu last")
T.eq(size(micro), "384x40", "the bar fits the twelve shown buttons")
T.check(not help:IsShown() and help:GetParent() == micro.inner, "the hidden help button is held but takes no place")
-- Bags: reagent bag, bags 4 to 1, the fold arrow, the backpack; 4 px apart.
T.eq(at(game.bags[1]), "CENTER bags TOPLEFT 15,-20", "reagent bag first")
T.eq(at(game.bags[7]), "CENTER bags TOPLEFT 210,-20", "the backpack last")
T.eq(size(bags), "230x40", "the bag bar fits them")
for _, b in ipairs(game.micro) do
    T.eq(b.scale, nil, "no scale set on " .. b.name)
    T.eq(b.alpha, 1, "no alpha set on " .. b.name)
end

---------------------------------------------------------------------------
-- Layout settings
---------------------------------------------------------------------------
db.micro.perRow = 4
ns.Apply()
T.eq(at(game.micro[5]), "CENTER micro TOPLEFT 16,-60", "four to a row: the fifth starts the second row")
T.eq(size(micro), "128x120", "three rows of four")
db.micro.perRow = 1
ns.Apply()
T.eq(at(game.micro[2]), "CENTER micro TOPLEFT 16,-60", "one to a row makes a column")
T.eq(size(micro), "32x480", "a column of twelve")
db.micro.perRow = 14
db.micro.spacing = 2
ns.Apply()
T.eq(at(game.micro[2]), "CENTER micro TOPLEFT 50,-20", "spacing between buttons")
T.eq(size(micro), "406x40", "and the bar grows with it")
db.micro.scale = 150
ns.Apply()
T.eq(micro.inner.scale, 1.5, "size scales Fathom's inner frame")
T.eq(size(micro), "609x60", "the bar is the scaled size, for Edit Mode")
T.eq(game.micro[1].scale, nil, "the game's buttons keep their own scale")
db.micro.scale = 500
ns.Apply()
T.eq(micro.inner.scale, 2, "size is kept at 200% at most")
db.micro.scale = 10
ns.Apply()
T.eq(micro.inner.scale, 0.5, "and 50% at least")
db.micro.scale, db.micro.spacing = 100, 0
ns.Apply()
T.eq(size(micro), "384x40", "back to one plain row")

-- The game hides a button: one pass on the next frame closes up the row.
local passes = micro.passes
T.secure(function() store:Hide() end)
T.eq(micro.passes, passes, "nothing runs inside the game's call")
T.advance(0)
T.eq(micro.passes, passes + 1, "one pass after it")
T.eq(size(micro), "352x40", "a button the game hides takes no place")
T.secure(function() store:Show() end)
T.advance(0)
T.eq(size(micro), "384x40", "shown again, it is back")
T.secure(function() store:SetShown(false) end)
T.advance(0)
T.eq(size(micro), "352x40", "SetShown is followed too")
T.secure(function() store:SetShown(true) end)
T.advance(0)
T.eq(W.taintedMenuLayouts, 0, "still none of the game's layout from Fathom's code")

-- Fade until pointed at: Fathom's frame fades, never the buttons.
db.micro.fade = true
ns.Apply()
T.eq(micro.frame.alpha, 0.25, "faint")
game.micro[3].scripts.OnEnter(game.micro[3])
T.eq(micro.frame.alpha, 1, "pointing at a button shows the bar")
game.micro[3].scripts.OnLeave(game.micro[3])
T.eq(micro.frame.alpha, 0.25, "faint again after")
T.eq(game.micro[3].alpha, 1, "the button's own alpha is never set")
T.eq(bags.frame.alpha, 1, "the bag bar fades only when asked")

---------------------------------------------------------------------------
-- The game re-lays them out: one pass puts them back
---------------------------------------------------------------------------
passes = bags.passes
local layouts = W.bagsLayouts
T.secure(function() BagsBar:Layout() end)
T.eq(W.bagsLayouts, layouts + 1, "the game's bag layout ran")
T.eq(game.bags[7].points[1][1], "RIGHT", "and moved the backpack")
T.advance(0)
T.eq(bags.passes, passes + 1, "fourteen anchor calls, one pass")
T.eq(at(game.bags[7]), "CENTER bags TOPLEFT 210,-20", "the backpack back in its place")
T.eq(at(game.bags[1]), "CENTER bags TOPLEFT 15,-20", "the reagent bag too")
-- One button moved alone by the game.
T.secure(function()
    game.micro[4]:ClearAllPoints()
    game.micro[4]:SetPoint("TOP", UIParent, "TOP", 0, -100)
end)
T.advance(0)
T.eq(at(game.micro[4]), "CENTER micro TOPLEFT 112,-20", "a single button moved: put back")
T.secure(function() game.micro[5]:SetPoint("TOP", UIParent, "TOP", 0, -100) end)
T.advance(0)
T.eq(at(game.micro[5]), "CENTER micro TOPLEFT 144,-20", "an anchor added without clearing: put back too")
-- Anchors the game sets are recorded as the client keeps them: the same
-- point replaces, another point adds.
local pts = {}
ns.ButtonBar.AddPoint(pts, "LEFT", UIParent, "LEFT", 1, 0)
ns.ButtonBar.AddPoint(pts, "TOP", UIParent, "TOP", 0, 2)
ns.ButtonBar.AddPoint(pts, "LEFT", UIParent, "LEFT", 5, 0)
T.eq(#pts .. " " .. pts[1][4] .. " " .. pts[2][1], "2 5 TOP", "a second LEFT replaces the first")

---------------------------------------------------------------------------
-- Re-entrancy: a pass asked for during a pass runs after it
---------------------------------------------------------------------------
-- Another hook on a button that asks for a pass whenever the button moves
-- (as the game's OnShow and OnHide would through Fathom's hooks).
local nested, depth, deepest = 0, 0, 0
local realSync = micro.Sync
micro.Sync = function(self)
    depth = depth + 1
    deepest = math.max(deepest, depth)
    local ok, err = pcall(realSync, self)
    depth = depth - 1
    if not ok then error(err, 0) end
end
local hookOn = true
hooksecurefunc(game.micro[1], "SetParent", function()
    if not hookOn then return end
    nested = nested + 1
    micro:Request()
end)
passes = micro.passes
ns.SetMicroWhich("none")
T.check(nested > 0, "a pass was asked for inside a pass")
T.eq(deepest, 1, "passes never nest")
T.check(micro.passes >= passes + 2, "the one asked for ran after")
-- Even a pass that does run inside another (any path the game may have)
-- leaves the outer one ignoring its own moves.
hooksecurefunc(game.micro[2], "SetParent", function()
    if hookOn then realSync(micro) end
end)
T.check(allIn(game.micro, Hidden), "hidden: under Fathom's hidden frame")
ns.SetMicroWhich("fathom")
ns.SetMicroWhich("game")
T.check(allIn(game.micro, MicroMenu), "the game's: back in MicroMenu")
T.eq(MicroMenu.BorderArt:GetAlpha(), 1, "the game's: its border drawn")
T.eq(MicroMenu.BackgroundArt:GetAlpha(), 1, "and its background")
for _, b in ipairs(game.micro) do
    for _, p in ipairs(b.points) do
        T.check(p[2] ~= micro.inner and p[2] ~= Hidden, b.name .. " anchored where the game put it, not to Fathom's frames")
    end
end
T.eq(game.micro[2].points[1][2], MicroMenu, "in MicroMenu's grid")
T.eq(game.micro[4].points[1][2], UIParent, "the one the game moved alone, where it moved it")
T.eq(W.taintedMenuLayouts, 0, "and no game layout ran from Fathom's code on the way")
hookOn = false
micro.Sync = realSync
T.eq(W.taintedMenuLayouts, 0, "and no game layout ran from Fathom's code on the way")

---------------------------------------------------------------------------
-- Hidden: a shown frame off the screen, so nothing fires OnHide
---------------------------------------------------------------------------
ns.SetMicroWhich("none")
T.check(allIn(game.micro, Hidden), "hidden again")
T.eq(MicroMenu.BorderArt:GetAlpha(), 0, "hidden: the game's empty micro menu border not drawn")
T.eq(MicroMenu.BackgroundArt:GetAlpha(), 0, "nor its background")
T.check(Hidden:IsVisible() and Hidden.alpha == 0, "the hidden frame is shown, at zero alpha")
T.eq(Hidden.points[1][1] .. " " .. Hidden.points[1][4], "TOPRIGHT -10000", "and off the screen")
T.eq(Hidden.mouse, false, "taking no mouse")
T.eq(W.taintedMenuLayouts, 0, "hiding ran no game layout from Fathom's code")
T.check(not micro.frame:IsShown(), "no micro bar")
ns.SetMicroWhich("fathom")
T.check(allIn(game.micro, micro.inner), "Fathom's again")
T.eq(size(micro), "384x40", "laid out")

---------------------------------------------------------------------------
-- Vehicles (12.x): the game borrows its whole MicroMenu
---------------------------------------------------------------------------
T.enterVehicle()
T.check(allIn(game.micro, MicroMenu), "in a vehicle the buttons are lent back to MicroMenu")
T.eq(MicroMenu.BorderArt:GetAlpha(), 1, "in a vehicle the menu's art shows with its buttons")
T.eq(MicroMenu:GetParent(), OverrideActionBar, "which the vehicle bar has")
T.eq(game.micro[2].points[1][2], MicroMenu, "laid out by the game's own code")
T.eq(game.micro[2].points[1][4], 27, "in the game's grid")
T.eq(W.taintedMenuLayouts, 0, "run as the game's code")
T.eq(micro:Count(), 0, "Fathom holds none of them meanwhile")
T.check(allIn(game.bags, bags.inner), "the bag buttons stay")
-- Pointing at a lent button doesn't touch Fathom's (faded) bar.
game.micro[3].scripts.OnEnter(game.micro[3])
T.eq(micro.frame.alpha, 0.25, "a lent button doesn't light Fathom's bar")
game.micro[3].scripts.OnLeave(game.micro[3])
db.micro.fade = false
ns.Apply()
T.eq(MicroMenu.BorderArt:GetAlpha(), 1, "still drawn after a pass while lent")
T.leaveVehicle()
T.check(allIn(game.micro, micro.inner), "out of the vehicle they come back")
T.eq(MicroMenu.BorderArt:GetAlpha(), 0, "and the empty menu's art goes again")
T.eq(at(game.micro[1]), "CENTER micro TOPLEFT 16,-20", "to their places")
T.eq(W.taintedMenuLayouts, 0, "still none of the game's layout from Fathom's code")

-- Into a vehicle in combat: nothing moves; the buttons stay in Fathom's
-- bar, so the player still has them.
T.enterCombat()
W.secureCalls = {}
T.enterVehicle()
T.check(allIn(game.micro, micro.inner), "a vehicle in combat: the buttons stay in Fathom's bar")
T.check(micro.frame:IsShown(), "which still shows")
T.eq(table.concat(W.secureCalls, ", "), "", "Fathom moves nothing in combat")
T.leaveCombat()
T.check(allIn(game.micro, micro.inner), "after combat, still in the vehicle: they stay")
T.leaveVehicle()
T.check(allIn(game.micro, micro.inner), "and after the vehicle")
-- Out of the vehicle in combat: the game takes its menu home with the
-- buttons; Fathom takes them back after combat.
T.enterVehicle()
T.enterCombat()
W.secureCalls = {}
local pending = F.combat.Pending()
T.leaveVehicle()
T.check(allIn(game.micro, MicroMenu) and MicroMenu:GetParent() == MicroMenuContainer, "leaving in combat: the game's menu has them, at home")
T.eq(table.concat(W.secureCalls, ", "), "", "Fathom moves nothing in combat")
T.eq(F.combat.Pending(), pending + 1, "one pass waits for the end of combat")
T.leaveCombat()
T.check(allIn(game.micro, micro.inner), "after combat they are Fathom's again")
T.eq(at(game.micro[13]), "CENTER micro TOPLEFT 368,-20", "in place")

-- The menu put home by a bare SetParent (no reset call): taken back too.
T.enterVehicle()
T.secure(function() MicroMenu:SetParent(MicroMenuContainer) end)
T.check(allIn(game.micro, micro.inner), "the menu home again: the buttons are Fathom's")
T.secure(function() OverrideActionBar:Hide() end)

-- Given back while lent: the game keeps them.
T.enterVehicle()
ns.SetMicroWhich("game")
T.check(allIn(game.micro, MicroMenu) and MicroMenu:GetParent() == OverrideActionBar, "the game's while lent: left with the vehicle bar")
T.eq(game.micro[8].points[1][4] .. "," .. game.micro[8].points[1][5], "0,-35", "where the vehicle bar's layout put them (second row)")
T.eq(micro:Count(), 0, "Fathom holds none")
T.leaveVehicle()
T.check(allIn(game.micro, MicroMenu) and MicroMenu:GetParent() == MicroMenuContainer, "and the game takes them home")
ns.SetMicroWhich("fathom")
T.check(allIn(game.micro, micro.inner), "Fathom's again")

---------------------------------------------------------------------------
-- Pet battles
---------------------------------------------------------------------------
T.startPetBattle()
local mbf = PetBattleFrame.BottomFrame.MicroButtonFrame
T.check(allIn(game.micro, MicroMenu) and MicroMenu:GetParent() == mbf, "a pet battle: lent to the pet battle frame")
T.check(not micro.frame:IsShown() and not bags.frame:IsShown(), "Fathom's bars hide (the micro bar holds nothing)")
T.check(allIn(game.bags, bags.inner), "the bag buttons stay in Fathom's (hidden) bar")
-- 12.x doesn't reset the menu after a pet battle: the frame hiding does.
T.fire("PET_BATTLE_CLOSE")
T.check(allIn(game.micro, MicroMenu), "while the battle frame still shows, it keeps them")
T.secure(function() PetBattleFrame:Hide() end)
T.check(allIn(game.micro, micro.inner), "the frame gone, they come back")
T.check(micro.frame:IsShown() and bags.frame:IsShown(), "and the bars show")
-- A client that does reset: back too.
T.startPetBattle()
T.endPetBattle({ reset = true })
T.check(allIn(game.micro, micro.inner), "reset at the end: back")
-- Only PET_BATTLE_CLOSE: the frame already gone.
T.startPetBattle()
T.secure(function() PetBattleFrame.shown = false end) -- hidden without its OnHide (a reload-time state)
T.fire("PET_BATTLE_CLOSE")
T.check(allIn(game.micro, micro.inner), "PET_BATTLE_CLOSE alone takes them back once the frame is gone")
T.secure(function() PetBattleFrame.shown = true; PetBattleFrame:Hide() end)
-- A pet battle that starts while lending can't happen (in combat): the
-- micro bar keeps its buttons and stays shown; only the bag bar hides.
T.enterCombat()
T.startPetBattle()
T.leaveCombat()
T.check(allIn(game.micro, micro.inner), "not lent: the buttons stay in Fathom's bar")
T.check(micro.frame:IsShown(), "and the micro bar stays, so the player has a menu")
T.check(not bags.frame:IsShown(), "the bag bar hides")
T.endPetBattle()
T.check(micro.frame:IsShown() and bags.frame:IsShown(), "both back after")

---------------------------------------------------------------------------
-- The game's, and back: no reload
---------------------------------------------------------------------------
local printed = #W.printed
ns.SetMicroWhich("game")
T.check(allIn(game.micro, MicroMenu), "the game's: every micro button back in MicroMenu")
T.eq(game.micro[2].points[1][1] .. " " .. game.micro[2].points[1][2].name .. " " .. game.micro[2].points[1][4],
    "TOPLEFT MicroMenu 27", "where the game last placed it")
T.check(not micro.frame:IsShown(), "Fathom's micro bar goes")
T.eq(#W.printed, printed, "no reload needed, so no reload note")
T.secure(function() MicroMenuContainer:Layout() end)
T.check(allIn(game.micro, MicroMenu), "the game's layout leaves them with the game")
T.enterVehicle()
T.leaveVehicle()
T.check(allIn(game.micro, MicroMenu), "so does a vehicle")
ns.SetBagsWhich("game")
T.check(allIn(game.bags, BagsBar), "the game's bag bar back in BagsBar")
T.eq(game.bags[7].points[1][1] .. " " .. game.bags[7].points[1][2].name, "RIGHT BagsBar", "at the game's last anchors")
ns.SetMicroWhich("fathom")
ns.SetBagsWhich("fathom")
T.check(allIn(game.micro, micro.inner) and allIn(game.bags, bags.inner), "Fathom's again")
T.eq(W.taintedMenuLayouts, 0, "and through all of it, no game layout from Fathom's code")

---------------------------------------------------------------------------
-- The game's own bag bar in Edit Mode: held while Edit Mode is open and
-- the choice isn't the game's (else its empty "Bags" box shows beside
-- Fathom's bag bar); never outside Edit Mode, since the game parents more
-- than its buttons to it (a housing help tip, BagsGlowFrame)
---------------------------------------------------------------------------
local Hide = ns.Hide
local function bagsBarHeld()
    return Hide.IsHidden(BagsBar) and BagsBar:GetParent() == Hide.Parent() and not BagsBar:IsVisible()
end
local function bagsBarFree()
    return not Hide.IsHidden(BagsBar) and BagsBar:GetParent() == UIParent and BagsBar:IsVisible()
end
local function editMode(on) EventRegistry:TriggerEvent(on and "EditMode.Enter" or "EditMode.Exit") end
-- Every OnShow and OnHide of the game's bag buttons: holding or releasing
-- BagsBar must change no button's visibility (held after they leave it,
-- released before they return).
local flips = 0
for _, b in ipairs(game.bags) do
    T.gameScript(b, "OnShow", function() flips = flips + 1 end)
    T.gameScript(b, "OnHide", function() flips = flips + 1 end)
end
T.check(bagsBarFree(), "Fathom's, Edit Mode closed: the game's BagsBar left where it is")
-- Its own art (WoW Forever: border and dividers) isn't left behind.
local function dividersAlpha()
    local out
    for d in BagsBar.HorizontalDividersPool:EnumerateActive() do out = out or d:GetAlpha(); if d:GetAlpha() ~= out then return "mixed" end end
    return out
end
T.eq(BagsBar.BorderArt:GetAlpha(), 0, "Fathom's: the game's bag bar border not drawn")
T.eq(dividersAlpha(), 0, "nor its dividers")
-- A divider the pool hasn't made yet (one more bag shown) while away.
-- (These shows and hides are the test's own, not counted below.)
local flips0 = flips
CharacterBag3Slot:Hide()
T.secure(function() BagsBar:Layout() end)
CharacterBag3Slot:Show()
BagsBar.HorizontalDividersPool.free = {}
T.secure(function() BagsBar:Layout() end)
T.eq(dividersAlpha(), 0, "nor dividers the game makes again")
-- One back in the pool while away (a bag hidden), for the return below.
CharacterBag3Slot:Hide()
T.secure(function() BagsBar:Layout() end)
flips = flips0
T.check(allIn(game.bags, bags.inner), "its buttons in Fathom's bar")
editMode(true)
T.check(bagsBarHeld(), "Edit Mode open: the game's empty BagsBar held, out of sight (and its Edit Mode box)")
T.check(BagsBar:IsShown(), "only moved: BagsBar itself is never hidden or shown")
ns.Apply()
ns.Apply()
T.check(bagsBarHeld(), "applied again: still held")
T.eq(hookCount[BagsBar] and hookCount[BagsBar].SetParent, 1, "held once: one SetParent guard")
ns.SetBagsWhich("game")
T.check(bagsBarFree(), "the game's: BagsBar back under UIParent, shown, no reload")
T.check(allIn(game.bags, BagsBar), "with its buttons")
T.eq(BagsBar.BorderArt:GetAlpha(), 1, "the game's: its border drawn again")
flips0 = flips
CharacterBag3Slot:Show()
flips = flips0
T.secure(function() BagsBar:Layout() end)
T.eq(dividersAlpha(), 1, "and its dividers, also one taken back from the pool")
ns.SetBagsWhich("none")
editMode(false)
T.eq(BagsBar.BorderArt:GetAlpha(), 0, "hidden, Edit Mode closed: the shown, empty BagsBar draws no border")
T.eq(dividersAlpha(), 0, "nor dividers")
editMode(true)
ns.SetBagsWhich("game")
ns.SetBagsWhich("none")
T.check(bagsBarHeld(), "hidden: held again")
T.check(allIn(game.bags, Hidden), "its buttons in Fathom's off-screen frame")
ns.SetBagsWhich("game")
T.check(bagsBarFree(), "and released again")
ns.SetBagsWhich("fathom")
T.check(bagsBarHeld(), "Fathom's: held")
T.eq(hookCount[BagsBar].SetParent, 1, "still one guard after three holds")
-- The game moves it (ContainerFrame_SetFullScreenFrame): hidden again.
T.secure(function() BagsBar:SetParent(UIParent) end)
T.check(bagsBarHeld(), "the game reparenting it: the guard puts it back")
editMode(false)
T.check(bagsBarFree(), "Edit Mode closed: released")
T.check(allIn(game.bags, bags.inner), "the buttons stay in Fathom's bar")
ns.SetBagsWhich("none")
T.check(bagsBarFree(), "hidden, Edit Mode closed: not held")
ns.SetBagsWhich("fathom")
-- In combat (Edit Mode can stay open): the change waits, BagsBar with it.
editMode(true)
T.enterCombat()
ns.SetBagsWhich("game")
T.check(bagsBarHeld(), "picked in combat: still held")
T.leaveCombat()
T.check(bagsBarFree() and allIn(game.bags, BagsBar), "after combat: the game's bar and buttons")
ns.SetBagsWhich("fathom")
T.check(bagsBarHeld(), "and held again")
T.enterCombat()
editMode(false)
T.check(bagsBarHeld(), "Edit Mode closed in combat: held until it ends")
T.leaveCombat()
T.check(bagsBarFree(), "then released")
T.eq(flips, 0, "no bag button shown or hidden by holding or releasing BagsBar")
for _, b in ipairs(game.bags) do b.scripts.OnShow, b.scripts.OnHide = nil, nil end
-- The micro menu's container stays: the queue status eye is its child.
editMode(true)
for _, v in ipairs({ "fathom", "none", "game", "fathom" }) do
    ns.SetMicroWhich(v)
    T.check(not Hide.IsHidden(MicroMenuContainer) and MicroMenuContainer:GetParent() == UIParent
        and MicroMenuContainer:IsVisible(), v .. ": MicroMenuContainer never held")
end
editMode(false)
T.check(QueueStatusButton:GetParent() == MicroMenuContainer, "so the queue eye stays where the game put it")
T.secure(function() QueueStatusButton:Show() end)
T.check(QueueStatusButton:IsVisible(), "and shows when the game shows it")
T.secure(function() QueueStatusButton:Hide() end)
T.eq(W.taintedMenuLayouts, 0, "no game layout from Fathom's code")

---------------------------------------------------------------------------
-- Nothing protected in combat; one queued pass per bar
---------------------------------------------------------------------------
T.enterCombat()
W.secureCalls = {}
ns.SetMicroWhich("game")
pending = F.combat.Pending()
ns.Apply()
ns.Apply()
db.bags.perRow = 2
ns.Apply()
T.eq(F.combat.Pending(), pending, "however many changes, one waiting pass per bar")
T.check(allIn(game.micro, micro.inner), "picked in combat: nothing moves yet")
T.eq(size(bags), "230x40", "a layout change waits too")
T.secure(function() BagsBar:Layout() end)
T.secure(function() store:Hide() end)
T.advance(0)
F.EditMode.ApplyPreset("Healer")
F.EditMode.ApplyPreset("DPS")
game.micro[1].scripts.OnEnter(game.micro[1])
game.micro[1].scripts.OnLeave(game.micro[1])
T.eq(table.concat(W.secureCalls, ", "), "", "no protected calls in combat")
T.leaveCombat()
T.check(allIn(game.micro, MicroMenu), "after combat the game's choice applies")
T.eq(size(bags), "74x142", "and the bag layout: two to a row")
T.secure(function() store:Show() end)
ns.SetMicroWhich("fathom")
db.bags.perRow = 8
ns.Apply()
T.check(allIn(game.micro, micro.inner), "and Fathom's again")
T.eq(size(micro), "384x40", "all twelve")

---------------------------------------------------------------------------
-- Edit Mode, settings page, profiles
---------------------------------------------------------------------------
local E = F.EditMode
local function pos(key)
    local point, x, y = E.Position("DataBars." .. key)
    return table.concat({ point, x, y }, ",")
end
T.eq(pos("micro"), "BOTTOMRIGHT,-4,4", "the micro bar in the bottom right corner")
T.eq(pos("bags"), "BOTTOMRIGHT,-4,46", "the bag bar over it")
for _, preset in ipairs({ "Healer", "Tank", "DPS" }) do
    E.ApplyPreset(preset)
    T.eq(pos("micro") .. "|" .. pos("bags"), "BOTTOMRIGHT,-4,4|BOTTOMRIGHT,-4,46", preset .. ": the same corner")
end

local page = F.settingsPages.DataBars
T.eq(page.title, "Data bars", "the page")
local function entry(label)
    for _, e in ipairs(page.options) do if e.label == label then return e end end
end
local tabs = {}
for _, e in ipairs(page.options) do
    if e.type == "tab" then tabs[#tabs + 1] = e.text end
    if e.tip then T.check(e.tip:find("%.$"), "tip is a sentence: " .. e.tip) end
end
T.eq(table.concat(tabs, ","), "XP,Reputation,Honor,Micro menu,Bag bar", "a tab each")
local mw, bw = entry("Micro menu shown"), entry("Bag bar shown")
T.eq(mw.choices, F.Which.NO_BOTH, "the micro menu: Fathom's, the game's or hidden (no both)")
T.eq(bw.choices, F.Which.NO_BOTH, "the bag bar too")
mw.set("game")
T.check(allIn(game.micro, MicroMenu), "the page's choice applies")
T.eq(mw.get(), "game", "and reads back")
mw.set("none")
T.eq(mw.get(), "none", "hidden reads back")
mw.set("fathom")
T.eq(mw.get(), "fathom", "Fathom's reads back")
db.bags.perRow = 4
page.onChange(host, "bags.perRow", 4)
T.eq(size(bags), "142x74", "four to a row from the page")
db.bags.perRow = 8
page.onChange(host, "bags.perRow", 8)

F.DB.CreateProfile("Plain")
F.DB.GetProfile("Plain").DataBars = { micro = { enabled = false, hideGame = false }, bags = { enabled = false, hideGame = false } }
F.DB.char.override = "Plain"
F.SetProfileChanged()
T.check(allIn(game.micro, MicroMenu) and allIn(game.bags, BagsBar), "a profile with the game's buttons")
F.DB.char.override = nil
F.SetProfileChanged()
T.check(allIn(game.micro, ns.microBar.inner) and allIn(game.bags, ns.bagBar.inner), "and back")

local function opensAll(label)
    SlashCmdList.FATHOM("")
    local Options = W.addons.Fathom_Options.ns.Options
    Options.Show("DataBars")
    local shown = Options.pages.DataBars
    T.check(shown and shown.controls.tabs ~= nil, label .. ": page shown with tabs")
    -- Each section opens from the side list (tests/fathom/page_budget.lua
    -- checks that each fits).
    for n, words in ipairs(shown.controls.tabs.labels) do
        Options.subButtons[n]:Click()
        T.eq(shown.controls.tabs.selected, n, ("%s: %s opens"):format(label, words))
    end
end
opensAll("100% text")

T.eq(W.taintedMenuLayouts, 0, "no game layout from Fathom's code in the whole session")
T.eq(fieldsWritten(), "", "no fields written on the game's frames (secure hooks only)")
for _, f in ipairs(T.frames) do
    T.check(f.scripts.OnUpdate == nil, "no OnUpdate on any frame (" .. tostring(f.name) .. ")")
end
T.fire("PLAYER_LOGOUT")
T.saveVariables("FathomDB")
T.eq(W.sv.FathomDB.profiles.Default.DataBars, nil, "nothing changed from the defaults is saved")

---------------------------------------------------------------------------
-- 130% text in windows: every section still opens.
---------------------------------------------------------------------------
T.reset()
world()
W.sv = { FathomDB = { windowText = 1.3 } }
F = load()
T.eq(F.Kit.textScale(), 1.3, "text in windows at 130%")
opensAll("130% text")

---------------------------------------------------------------------------
-- A /reload in a vehicle and in a pet battle: lent until it ends.
---------------------------------------------------------------------------
T.reset()
world()
T.strictFrames = true
T.enterVehicle()
F, ns = load()
T.check(allIn(game.micro, MicroMenu) and MicroMenu:GetParent() == OverrideActionBar, "loaded in a vehicle: the vehicle bar keeps them")
T.check(allIn(game.bags, ns.bagBar.inner), "the bag buttons are Fathom's")
T.leaveVehicle()
T.check(allIn(game.micro, ns.microBar.inner), "out of the vehicle: Fathom's")
ns.SetMicroWhich("game")
T.check(allIn(game.micro, MicroMenu), "and given back to MicroMenu")

T.reset()
world()
T.strictFrames = true
T.startPetBattle()
_G.C_PetBattles = { IsInBattle = function() return true end }
F, ns = load()
T.check(allIn(game.micro, MicroMenu) and MicroMenu:GetParent() == PetBattleFrame.BottomFrame.MicroButtonFrame,
    "loaded in a pet battle: the battle frame keeps them")
T.check(not ns.microBar.frame:IsShown() and not ns.bagBar.frame:IsShown(), "Fathom's bars hidden")
_G.C_PetBattles = nil
T.endPetBattle()
T.check(allIn(game.micro, ns.microBar.inner), "after the battle: Fathom's")
T.check(ns.microBar.frame:IsShown(), "shown")
ns.SetMicroWhich("game")
T.check(allIn(game.micro, MicroMenu), "first met lent, given back to MicroMenu, their home")
T.eq(W.taintedMenuLayouts, 0, "no game layout from Fathom's code")

-- Loaded in combat: nothing moves until it ends.
T.reset()
world()
T.strictFrames = true
W.combat = true
F, ns = load()
T.check(allIn(game.micro, MicroMenu), "loaded in combat: the game's buttons wait")
T.eq(table.concat(W.secureCalls, ", "), "", "no protected calls")
T.leaveCombat()
T.check(allIn(game.micro, ns.microBar.inner), "then move")

---------------------------------------------------------------------------
-- WoW Forever: game rules keep some buttons out of MicroMenu, and can
-- switch the bag bar off. A legacy button where the client has one.
---------------------------------------------------------------------------
T.reset()
before = {}
world({ legacy = true, rules = { StoreDisabled = true, HousingDashboardDisabled = true, AchievementsPanelDisabled = true,
    BagsUIDisabled = true } })
T.strictFrames = true
remember(game.micro)
remember(game.bags)
F, ns = load()
T.eq(names(ns.MicroButtons()), "Character,Profession,PlayerSpells,QuestLog,Guild,LFD,Collections,EJ,Help,Legacy,MainMenu",
    "only the buttons the game put in MicroMenu, the legacy one included")
for _, n in ipairs({ "StoreMicroButton", "HousingMicroButton", "AchievementMicroButton" }) do
    T.eq(_G[n]:GetParent(), nil, n .. ": kept out by a game rule, never taken")
end
T.check(allIn(ns.MicroButtons(), ns.microBar.inner), "the others in Fathom's bar")
ns.SetMicroWhich("game")
T.eq(StoreMicroButton:GetParent(), nil, "nor given back to MicroMenu")
T.check(allIn(ns.MicroButtons(), MicroMenu), "the others back in MicroMenu")
T.eq(#ns.BagButtons(), 0, "the bag bar switched off by a game rule: no bag buttons")
T.check(allIn(game.bags, BagsBar) and not BagsBar:IsShown(), "the game's bag buttons left in its hidden bar")
T.check(not ns.bagBar.frame:IsShown() or ns.bagBar:Count() == 0, "Fathom's bag bar holds nothing")
T.eq(fieldsWritten(), "", "no fields written (Forever)")

---------------------------------------------------------------------------
-- Loaded while Edit Mode is already open (on demand, after login): the
-- game's empty BagsBar held at once, released when Edit Mode closes.
---------------------------------------------------------------------------
T.reset()
world()
T.strictFrames = true
T.addon("Fathom_Options")
T.addon("Fathom_DataBars")
F = T.loadAddon("Fathom", { modulesOn = false })
T.login()
T.check(W.addons.Fathom_DataBars.ns.bagBar == nil, "the module not loaded at login")
EventRegistry:TriggerEvent("EditMode.Enter")
T.eq(F.Modules.Load("DataBars"), true, "loaded with Edit Mode open")
ns = W.addons.Fathom_DataBars.ns
T.check(allIn(game.bags, ns.bagBar.inner), "the bag buttons in Fathom's bar")
T.check(ns.Hide.IsHidden(BagsBar) and BagsBar:GetParent() == ns.Hide.Parent() and not BagsBar:IsVisible(),
    "BagsBar held at once")
EventRegistry:TriggerEvent("EditMode.Exit")
T.check(not ns.Hide.IsHidden(BagsBar) and BagsBar:GetParent() == UIParent and BagsBar:IsVisible(),
    "and released when Edit Mode closes")

---------------------------------------------------------------------------
-- An older client: the buttons by name (no MICRO_BUTTONS), moved one by
-- one by the game, the key ring, and VehicleMenuBar.
---------------------------------------------------------------------------
T.reset()
before = {}
world({ classic = true })
T.strictFrames = true
remember(game.micro)
remember(game.bags)
-- The help button with no parent, as a game rule would leave it.
local help8 = game.micro[8]
T.secure(function() help8:SetParent(nil) end)
local seven = { unpack(game.micro, 1, 7) }
F, ns = load()
local art = MainMenuBarArtFrame
T.eq(#ns.MicroButtons(), 8, "the eight classic micro buttons by name")
T.check(allIn(seven, ns.microBar.inner), "in Fathom's bar")
T.eq(help8:GetParent(), nil, "a button with no parent is never taken")
T.eq(ns.BagButtons()[1].name, "KeyRingButton", "the key ring first")
T.check(allIn(game.bags, ns.bagBar.inner), "the bag buttons in Fathom's bar")
T.enterVehicle()
T.check(allIn(seven, VehicleMenuBar), "the vehicle bar borrows them")
T.secure(function() help8:SetParent(nil) end)
T.leaveVehicle()
T.secure(function() help8:SetParent(nil) end)
T.advance(0)
T.check(allIn(seven, ns.microBar.inner), "and they come back (the next frame)")
-- The game moves them somewhere new: noted, taken back, and that is
-- where they go back to.
local elsewhere = T.newObject("Frame", "SomeGameFrame", UIParent)
T.secure(function() UpdateMicroButtonsParent(elsewhere) end)
T.advance(0)
T.check(help8:GetParent() == ns.microBar.inner, "(the game gave the help button a parent: Fathom's now)")
T.secure(function() help8:SetParent(nil) end)
T.eq(ns.microBar.held[help8], nil, "the game taking it out of every bar: Fathom forgets it")
T.check(allIn(seven, ns.microBar.inner), "moved by the game: taken back")
ns.SetMicroWhich("game")
T.check(allIn(seven, elsewhere), "the game's: where the game last put them")
T.eq(help8:GetParent(), nil, "and the parentless one is not given anywhere")
T.secure(function() UpdateMicroButtonsParent(art) help8:SetParent(nil) end)
ns.SetMicroWhich("fathom")
ns.SetMicroWhich("game")
T.check(allIn(seven, art), "back on the main menu bar")
T.eq(help8:GetParent(), nil, "the parentless one still has none")
T.eq(game.micro[2].points[1][1] .. " " .. game.micro[2].points[1][2].name, "LEFT CharacterMicroButton",
    "each after the one before, as the game placed them")
ns.SetBagsWhich("game")
T.check(allIn(game.bags, art), "the bag buttons too")
T.eq(fieldsWritten(), "", "no fields written (classic)")

T.done("microbags")
