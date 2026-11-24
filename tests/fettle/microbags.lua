-- The micro menu bar and the bag bar (roadmap 4.4): the game's own buttons
-- moved into bars of Fettle's, laid out from the settings, put back when
-- the game re-lays them out, lent to the game's vehicle bar and pet battle
-- frame and taken back after, given back to the game without a reload,
-- never moved in combat, and no fields written on the game's frames.
local T = dofile("tests/lib/wow.lua")
local W

local function settingsStub()
    _G.Settings = {
        RegisterCanvasLayoutCategory = function(frame, name) return { frame = frame, name = name } end,
        RegisterAddOnCategory = function() end,
    }
end

-- Secure hooks run as addon code, even when the game's secure code made
-- the call they follow (the mock's own hooksecurefunc would run them at
-- the caller's secure depth). The keys they add are remembered: they are
-- the only keys addon code may add to the game's frames.
local hooked = {}
local function insecureHooks()
    local realHook = _G.hooksecurefunc
    _G.hooksecurefunc = function(tbl, name, fn)
        if type(tbl) == "string" then tbl, name, fn = _G, tbl, name end
        if type(tbl) == "table" then hooked[tbl] = hooked[tbl] or {}; hooked[tbl][name] = true end
        return realHook(tbl, name, function(...) T.insecure(fn, ...) end)
    end
end

local game
local function world(opts)
    settingsStub()
    T.installTooltip()
    T.installDataBars()
    game = T.installMicroBags(opts)
    insecureHooks()
    W = T.world
end

-- What each of the game's frames holds before Fettle loads.
local MOCK = { shown = true, points = true, parent = true, width = true, height = true, scripts = true, hooks = true,
    events = true, children = true }
local before = {}
local function remember(frames)
    for _, f in ipairs(frames) do
        local keys = {}
        for k in pairs(f) do keys[k] = true end
        before[f] = keys
    end
end
local function fieldsWritten()
    local bad = {}
    for f, keys in pairs(before) do
        for k in pairs(f) do
            if not keys[k] and not MOCK[k] and not (hooked[f] and hooked[f][k]) then
                bad[#bad + 1] = tostring(f.name or "?") .. "." .. tostring(k)
            end
        end
    end
    table.sort(bad)
    return table.concat(bad, ", ")
end

local function load()
    T.addon("Fettle_Options")
    T.addon("Fettle_DataBars")
    local F = T.loadAddon("Fettle", { modulesOn = true })
    T.login()
    return F, W.addons.Fettle_DataBars.ns
end

world()
T.strictFrames = true
local all = { MicroMenu, MicroMenuContainer, BagsBar, OverrideActionBar, PetBattleFrame }
for _, b in ipairs(game.micro) do all[#all + 1] = b end
for _, b in ipairs(game.bags) do all[#all + 1] = b end
remember(all)

local F, ns = load()
T.eq(F.Modules.state.DataBars.status, "loaded", "module loaded")
local _, tocFiles = T.readToc("Fettle_DataBars/Fettle_DataBars.toc")
local files = table.concat(tocFiles, ",")
local host = ns.host
local db = host:GetDB()
local micro, bags = ns.microBar, ns.bagBar
local Hidden = ns.ButtonBar.Hidden()
local store = _G.StoreMicroButton

local function allIn(list, parent)
    for _, b in ipairs(list) do
        if b:GetParent() ~= parent then return false, b.name end
    end
    return true
end
-- A button's place in Fettle's bar: its centre from the bar's top left.
local function at(b)
    local p = b.points[1]
    if not p or #b.points ~= 1 then return "?" end
    return ("%s %s %s %g,%g"):format(p[1], p[2] == micro.inner and "micro" or (p[2] == bags.inner and "bags" or tostring(p[2] and p[2].name)), p[3], p[4], p[5])
end
local function size(bar)
    return bar.frame.width .. "x" .. bar.frame.height
end

---------------------------------------------------------------------------
-- Fettle's by default: the game's buttons in Fettle's bars
---------------------------------------------------------------------------
T.check(files:find("Buttons.lua,MicroBags.lua,DataBars.lua", 1, true) ~= nil, "the button bars load before the page that uses them")
T.eq(ns.MicroWhich(), "fettle", "micro menu: Fettle's by default")
T.eq(ns.BagsWhich(), "fettle", "bag bar: Fettle's by default")
T.check(allIn(game.micro, micro.inner), "every micro button is in Fettle's bar")
T.check(allIn(game.bags, bags.inner), "every bag button is in Fettle's bar")
T.check(micro.frame:IsShown() and bags.frame:IsShown(), "both bars show")
T.eq(micro:Count(), 11, "eleven micro buttons held")
T.eq(_G.FettleDataBars_micro, micro.frame, "the micro bar is a named frame")
-- One row, in the game's order, each centred in its place.
T.eq(at(game.micro[1]), "CENTER micro TOPLEFT 16,-20", "the character button first")
T.eq(at(game.micro[2]), "CENTER micro TOPLEFT 48,-20", "the next beside it")
T.eq(at(game.micro[11]), "CENTER micro TOPLEFT 336,-20", "the game menu last")
T.eq(size(micro), "352x40", "the micro bar fits its eleven buttons")
-- Bags: reagent bag, bags 4 to 1, the fold arrow, the backpack; 4 px apart.
T.eq(game.bags[1].name, "CharacterReagentBag0Slot", "the mock's order")
T.eq(at(game.bags[1]), "CENTER bags TOPLEFT 15,-20", "reagent bag first, centred in the row's height")
T.eq(at(game.bags[2]), "CENTER bags TOPLEFT 49,-20", "then bag 4, 4 px on")
T.eq(at(game.bags[7]), "CENTER bags TOPLEFT 210,-20", "the backpack last")
T.eq(size(bags), "230x40", "the bag bar fits them")
-- Nothing is done to the buttons beyond moving them.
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
T.eq(size(micro), "32x440", "a column of eleven")
db.micro.perRow = 14
db.micro.spacing = 2
ns.Apply()
T.eq(at(game.micro[2]), "CENTER micro TOPLEFT 50,-20", "spacing between buttons")
T.eq(size(micro), "372x40", "and the bar grows with it")
db.micro.scale = 150
ns.Apply()
T.eq(micro.inner.scale, 1.5, "size scales Fettle's inner frame")
T.eq(size(micro), "558x60", "the bar is the scaled size, for Edit Mode")
T.eq(game.micro[1].scale, nil, "the game's buttons keep their own scale")
db.micro.scale, db.micro.spacing = 100, 0
ns.Apply()
T.eq(size(micro), "352x40", "back to one plain row")

-- The game hides a button: the row closes up; shown again, it opens.
store:Hide()
T.eq(size(micro), "320x40", "a button the game hides takes no place")
T.eq(at(game.micro[11]), "CENTER micro TOPLEFT 304,-20", "the rest close up")
store:Show()
T.eq(size(micro), "352x40", "shown again, it is back")
store:SetShown(false)
T.eq(size(micro), "320x40", "SetShown is followed too")
store:SetShown(true)

-- Fade until pointed at: Fettle's frame fades, never the buttons.
db.micro.fade = true
ns.Apply()
T.eq(micro.frame.alpha, 0.25, "faint")
game.micro[3].scripts.OnEnter(game.micro[3])
T.eq(micro.frame.alpha, 1, "pointing at a button shows the bar")
game.micro[3].scripts.OnLeave(game.micro[3])
T.eq(micro.frame.alpha, 0.25, "faint again after")
T.eq(game.micro[3].alpha, 1, "the button's own alpha is never set")
T.eq(bags.frame.alpha, 1, "the bag bar fades only when asked")
db.micro.fade = false
ns.Apply()
T.eq(micro.frame.alpha, 1, "fade off: solid")

---------------------------------------------------------------------------
-- The game re-lays them out: they come back
---------------------------------------------------------------------------
local layouts = W.microLayouts or 0
T.secure(function() MicroMenu:Layout() end)
T.eq(W.microLayouts, layouts + 1, "the game's layout ran")
T.check(allIn(game.micro, micro.inner), "still in Fettle's bar")
T.eq(at(game.micro[2]), "CENTER micro TOPLEFT 48,-20", "and back in their places")
T.secure(function() BagsBar:Layout() end)
T.eq(at(game.bags[7]), "CENTER bags TOPLEFT 210,-20", "the bag bar's layout too")
T.secure(function() ResetMicroMenuPosition() end)
T.check(allIn(game.micro, micro.inner), "the game putting them home: taken back")
T.eq(at(game.micro[1]), "CENTER micro TOPLEFT 16,-20", "in place")
T.secure(function() UpdateMicroButtonsParent(MicroMenu) end)
T.check(allIn(game.micro, micro.inner), "UpdateMicroButtonsParent to its home: taken back")
-- One button moved alone (another bit of the game's code).
T.secure(function()
    game.micro[4]:ClearAllPoints()
    game.micro[4]:SetPoint("TOP", UIParent, "TOP", 0, -100)
end)
T.eq(at(game.micro[4]), "CENTER micro TOPLEFT 112,-20", "a single button moved: put back")

---------------------------------------------------------------------------
-- Vehicles and pet battles: lent to the game, taken back after
---------------------------------------------------------------------------
T.enterVehicle()
T.check(allIn(game.micro, OverrideActionBar), "in a vehicle the game's vehicle bar has the micro buttons")
T.eq(micro:Count(), 0, "Fettle holds none of them meanwhile")
T.eq(game.micro[1].points[1][2], MicroMenu, "placed by the game, not by Fettle")
T.check(allIn(game.bags, bags.inner), "the bag buttons stay")
T.leaveVehicle()
T.check(allIn(game.micro, micro.inner), "out of the vehicle they come back")
T.eq(at(game.micro[1]), "CENTER micro TOPLEFT 16,-20", "to their places")

-- In combat: the game's moves stand; Fettle's wait for the end of combat.
T.enterCombat()
W.secureCalls = {}
T.enterVehicle()
T.check(allIn(game.micro, OverrideActionBar), "entering a vehicle in combat: the game's bar has them")
T.leaveVehicle()
T.check(allIn(game.micro, MicroMenu), "leaving it in combat: the game puts them home")
T.eq(table.concat(W.secureCalls, ", "), "", "Fettle moves nothing in combat")
T.leaveCombat()
T.check(allIn(game.micro, micro.inner), "after combat they are Fettle's again")
T.eq(at(game.micro[11]), "CENTER micro TOPLEFT 336,-20", "in place")

-- Pet battles: the game's pet battle frame has them, Fettle's bars hide.
T.startPetBattle()
T.check(allIn(game.micro, PetBattleFrame.BottomFrame.MicroButtonFrame), "a pet battle: in the game's pet battle frame")
T.check(not micro.frame:IsShown() and not bags.frame:IsShown(), "Fettle's bars hide in a pet battle")
T.check(allIn(game.bags, bags.inner), "the bag buttons stay in Fettle's (hidden) bar")
T.endPetBattle()
T.check(allIn(game.micro, micro.inner), "after the battle they come back")
T.check(micro.frame:IsShown() and bags.frame:IsShown(), "and the bars show")
-- A client that leaves them in its hidden pet battle frame: taken back as
-- the frame hides.
T.startPetBattle()
T.endPetBattle({ reset = false })
T.check(allIn(game.micro, micro.inner), "taken back from the pet battle frame once it hides")
T.eq(at(game.micro[1]), "CENTER micro TOPLEFT 16,-20", "in place")
-- The battle frame showing again does not let go of them early.
T.startPetBattle()
T.fire("PET_BATTLE_CLOSE")
T.check(allIn(game.micro, PetBattleFrame.BottomFrame.MicroButtonFrame), "while the battle frame still shows, it keeps them")
T.secure(function() PetBattleFrame:Hide() end)
T.check(allIn(game.micro, micro.inner), "then they come back")

---------------------------------------------------------------------------
-- The game's, hidden, and back: no reload
---------------------------------------------------------------------------
local printed = #W.printed
ns.SetMicroWhich("game")
T.check(allIn(game.micro, MicroMenu), "the game's: every micro button back in MicroMenu")
T.eq(game.micro[2].points[1][1] .. " " .. game.micro[2].points[1][2].name .. " " .. game.micro[2].points[1][4],
    "BOTTOMLEFT MicroMenu 32", "where the game last placed it")
T.check(not micro.frame:IsShown(), "Fettle's micro bar goes")
T.eq(#W.printed, printed, "no reload needed, so no reload note")
T.eq(micro:Count(), 0, "Fettle holds none")
-- The game's layout now is the game's business.
T.secure(function() MicroMenu:Layout() end)
T.check(allIn(game.micro, MicroMenu), "the game's layout leaves them with the game")
T.enterVehicle()
T.leaveVehicle()
T.check(allIn(game.micro, MicroMenu), "so does a vehicle")
ns.SetBagsWhich("game")
T.check(allIn(game.bags, BagsBar), "the game's bag bar back in BagsBar")
T.eq(game.bags[7].points[1][1] .. " " .. game.bags[7].points[1][2].name, "BOTTOMRIGHT BagsBar", "at the game's last anchors")
ns.SetMicroWhich("none")
T.check(allIn(game.micro, Hidden), "hidden: under Fettle's hidden frame")
T.check(not micro.frame:IsShown(), "and no bar")
T.enterVehicle()
T.check(allIn(game.micro, OverrideActionBar), "a vehicle still shows them in its bar")
T.leaveVehicle()
T.check(allIn(game.micro, Hidden), "hidden again after")
ns.SetMicroWhich("fettle")
ns.SetBagsWhich("fettle")
T.check(allIn(game.micro, micro.inner) and allIn(game.bags, bags.inner), "Fettle's again")
T.eq(at(game.micro[1]), "CENTER micro TOPLEFT 16,-20", "laid out")

---------------------------------------------------------------------------
-- Nothing protected in combat
---------------------------------------------------------------------------
T.enterCombat()
W.secureCalls = {}
ns.SetMicroWhich("game")
T.check(allIn(game.micro, micro.inner), "picked in combat: nothing moves yet")
db.bags.perRow = 2
ns.Apply()
T.eq(size(bags), "230x40", "a layout change waits too")
T.secure(function() MicroMenu:Layout() end)
T.secure(function() BagsBar:Layout() end)
T.secure(function() UpdateMicroButtonsParent(MicroMenu) end)
T.secure(function() store:Hide() end) -- the game hides its shop button
F.EditMode.ApplyPreset("Healer")
F.EditMode.ApplyPreset("DPS")
T.fire("PET_BATTLE_OPENING_START")
T.fire("PET_BATTLE_CLOSE")
game.micro[1].scripts.OnEnter(game.micro[1])
game.micro[1].scripts.OnLeave(game.micro[1])
T.eq(table.concat(W.secureCalls, ", "), "", "no protected calls in combat")
T.leaveCombat()
T.check(allIn(game.micro, MicroMenu), "after combat the game's choice applies")
T.eq(size(bags), "74x142", "and the bag layout: two to a row")
T.secure(function() store:Show() end)
ns.SetMicroWhich("fettle")
db.bags.perRow = 8
ns.Apply()
T.check(allIn(game.micro, micro.inner), "and Fettle's again")
T.eq(size(micro), "352x40", "all eleven")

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
T.eq(micro.frame.points[1][1], "BOTTOMRIGHT", "the frame is placed")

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
T.eq(table.concat(tabs, ","), "XP,Reputation,Micro menu,Bag bar", "a tab each")
local mw, bw = entry("Micro menu shown"), entry("Bag bar shown")
T.eq(mw.choices, F.Which.NO_BOTH, "the micro menu: Fettle's, the game's or hidden (no both)")
T.eq(bw.choices, F.Which.NO_BOTH, "the bag bar too")
mw.set("game")
T.check(allIn(game.micro, MicroMenu), "the page's choice applies")
T.eq(mw.get(), "game", "and reads back")
mw.set("none")
T.eq(mw.get(), "none", "hidden reads back")
mw.set("fettle")
T.eq(mw.get(), "fettle", "Fettle's reads back")
-- A setting changed on the page lays the bar out again.
db.bags.perRow = 4
page.onChange(host, "bags.perRow", 4)
T.eq(size(bags), "142x74", "four to a row from the page")
db.bags.perRow = 8
page.onChange(host, "bags.perRow", 8)

-- A profile with the game's buttons gives them back; switching back
-- takes them again.
F.DB.CreateProfile("Plain")
F.DB.GetProfile("Plain").DataBars = { micro = { enabled = false, hideGame = false }, bags = { enabled = false, hideGame = false } }
F.DB.char.override = "Plain"
F.SetProfileChanged()
T.check(allIn(game.micro, MicroMenu) and allIn(game.bags, BagsBar), "a profile with the game's buttons")
F.DB.char.override = nil
F.SetProfileChanged()
T.check(allIn(game.micro, ns.microBar.inner) and allIn(game.bags, ns.bagBar.inner), "and back")

-- The page in the settings window: every tab fits.
local function fitsAll(label)
    SlashCmdList.FETTLE("")
    local Options = W.addons.Fettle_Options.ns.Options
    Options.Show("DataBars")
    local shown = Options.pages.DataBars
    T.check(shown and shown.controls.tabs ~= nil, label .. ": page shown with tabs")
    local view = Options.HEIGHT - 29 - 8 - 36
    for _, bt in ipairs(shown.controls.tabs.buttons) do
        bt:Click()
        T.check(shown.content.height <= view - 30,
            ("%s: %s fits (%d of %d px)"):format(label, bt.label.text, shown.content.height, view))
    end
end
fitsAll("100% text")

T.eq(fieldsWritten(), "", "no fields written on the game's frames (secure hooks only)")
for _, f in ipairs(T.frames) do
    T.check(f.scripts.OnUpdate == nil, "no OnUpdate on any frame (" .. tostring(f.name) .. ")")
end

-- Logout keeps settings small.
T.fire("PLAYER_LOGOUT")
T.saveVariables("FettleDB")
T.eq(W.sv.FettleDB.profiles.Default.DataBars, nil, "nothing changed from the defaults is saved")

---------------------------------------------------------------------------
-- 130% text in windows: every tab still fits.
---------------------------------------------------------------------------
T.reset()
hooked = {}
world()
W.sv = { FettleDB = { windowText = 1.3 } }
F = load()
T.eq(F.Kit.textScale(), 1.3, "text in windows at 130%")
fitsAll("130% text")

---------------------------------------------------------------------------
-- A /reload in a vehicle: the vehicle bar keeps them until it goes.
---------------------------------------------------------------------------
T.reset()
hooked = {}
world()
T.strictFrames = true
T.enterVehicle()
F, ns = load()
T.check(allIn(game.micro, OverrideActionBar), "loaded in a vehicle: the vehicle bar keeps them")
T.check(allIn(game.bags, ns.bagBar.inner), "the bag buttons are Fettle's")
T.leaveVehicle()
T.check(allIn(game.micro, ns.microBar.inner), "out of the vehicle: Fettle's")
ns.SetMicroWhich("game")
T.check(allIn(game.micro, MicroMenu), "and given back to MicroMenu")

-- Loaded in combat: nothing moves until it ends.
T.reset()
hooked = {}
world()
T.strictFrames = true
W.combat = true
F, ns = load()
T.check(allIn(game.micro, MicroMenu), "loaded in combat: the game's buttons wait")
T.eq(table.concat(W.secureCalls, ", "), "", "no protected calls")
T.leaveCombat()
T.check(allIn(game.micro, ns.microBar.inner), "then move")

---------------------------------------------------------------------------
-- A classic-style client: the buttons by their older names (no
-- MICRO_BUTTONS), the key ring, and VehicleMenuBar.
---------------------------------------------------------------------------
T.reset()
hooked = {}
before = {}
world({ classic = true })
T.strictFrames = true
remember(game.micro)
remember(game.bags)
F, ns = load()
local art = MainMenuBarArtFrame
T.eq(#ns.MicroButtons(), 8, "the eight classic micro buttons by name")
T.check(allIn(game.micro, ns.microBar.inner), "in Fettle's bar")
T.eq(ns.BagButtons()[1].name, "KeyRingButton", "the key ring first")
T.check(allIn(game.bags, ns.bagBar.inner), "the bag buttons in Fettle's bar")
T.enterVehicle()
T.check(allIn(game.micro, VehicleMenuBar), "the vehicle bar borrows them")
T.leaveVehicle()
T.check(allIn(game.micro, ns.microBar.inner), "and they come back")
ns.SetMicroWhich("game")
T.check(allIn(game.micro, art), "the game's: back on the main menu bar")
T.eq(game.micro[2].points[1][1] .. " " .. game.micro[2].points[1][2].name, "LEFT CharacterMicroButton",
    "each after the one before, as the game placed them")
ns.SetBagsWhich("game")
T.check(allIn(game.bags, art), "the bag buttons too")
T.eq(fieldsWritten(), "", "no fields written (classic)")

T.done("microbags")
