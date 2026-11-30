-- QoL (roadmap 5.13): fishing, on the mocks of the secure state handler,
-- state drivers, priority bindings, action buttons, gear and loot
-- (tests/lib/fishing.lua). Off by default with nothing made or registered;
-- switched on, a pole equipped out of combat binds the key to Fathom's
-- cast button, the cast turns it into the game's interact key until the
-- loot closes (or the cast ends with none), and combat, a mount, swimming,
-- a vehicle or death hand the key back, from the restricted snippet alone.
-- The bobber's CVars and auto loot while fishing, put back only while
-- still Fathom's, and leftovers put back at the next login; the louder
-- splash; the double right-click; the bar; the dialogue key sharing the
-- key; catch sessions (catches on their slot's clear, coins skipped,
-- combat catches, caps, Name-Realm keys, carrying on after a reload); and
-- the list window and /fathom fishing.
local T = dofile("tests/lib/wow.lua")
local makeR = dofile("tests/lib/fishing.lua")
dofile("tests/lib/staticpopup.lua")(T)
dofile("tests/lib/questinfo.lua")(T)
dofile("tests/lib/dialogs.lua")(T)
local W, F, ns, FI, LOG, R, D, hooked, hookCount

local START_CVARS = {
    SoftTargetInteract = "1", SoftTargetInteractArc = "0", SoftTargetInteractRange = "10", autoLootDefault = "0",
    Sound_SFXVolume = "0.3", Sound_MasterVolume = "0.9", Sound_EnableSFX = "1", Sound_EnableMusic = "1",
    Sound_EnableAmbience = "1", ActionButtonUseKeyDown = "1",
}

-- A fresh world. qol: the saved QoL settings; opts.sv: saved variables
-- as a whole (a reload); opts.cvars: the CVars as the client keeps them;
-- opts.pole: a pole already on at login; opts.dialogs: the dialogue mocks.
local function world(qol, opts)
    opts = opts or {}
    T.reset()
    T.settingsStub()
    T.installTooltip()
    hooked, hookCount = T.trackHooks()
    W = T.world
    R = makeR(T)
    R.install()
    if opts.dialogs then
        local P = T.installStaticPopup()
        local Q = T.installQuestInfo()
        D = T.installDialogs(Q)
        D.P = P
    end
    for k, v in pairs(opts.cvars or START_CVARS) do W.cvars[k] = v end
    W.mapID, W.mapPos, W.zone, W.subzone = 1429, { 0.41234, 0.6549 }, "Elwynn Forest", "Crystal Lake"
    W.bags[0] = { size = 16 }
    if opts.pole then W.equipped[16] = { itemID = 6256, name = "Fishing Pole", classID = 2, subClassID = 20 } end
    if opts.sv then
        W.sv = opts.sv
    else
        local sv = { FathomDB = { modules = { QoL = true }, global = {} } }
        if qol then sv.FathomDB.global.QoL = qol end
        W.sv = sv
    end
    if opts.now then W.now = opts.now end
    T.addon("Fathom_Options")
    T.addon("Fathom_QoL")
    F = T.loadAddon("Fathom")
    T.login()
    ns = W.loaded.Fathom_QoL and W.addons.Fathom_QoL.ns or nil
    FI = ns and ns.Fishing
    LOG = ns and ns.FishLog
    R.drive()
end
local function db() return ns.host:GetDB() end
local function change(key, value)
    db()[key] = value
    F.settingsPages.QoL.onChange(ns.host, key, value)
    R.drive()
end
local function bound(key) return W.overrideBindings[key or "SPACE"] end
local function boundTo(key)
    local b = bound(key)
    if not b then return "nothing" end
    return b.click or b.action
end
local function owner() return FI.Owner() end
local function combatStarts()
    T.fire("PLAYER_REGEN_DISABLED")
    W.combat = true
    R.drive()
end
local function combatEnds()
    W.combat = false
    T.fire("PLAYER_REGEN_ENABLED")
    R.drive()
end
-- Log out (or /reload) and keep what would be saved.
local function logout()
    T.fire("PLAYER_LOGOUT")
    T.saveVariables("FathomDB", "FathomCharDB")
    return T.world.sv
end
local function cvars()
    local out = {}
    for k in pairs(START_CVARS) do out[k] = W.cvars[k] end
    return out
end
local function sessions(char) return LOG.Store()[char or "Tester-Realm"] or {} end
local FISH = 6291 -- Raw Brilliant Smallfish

---------------------------------------------------------------------------
-- Off by default
---------------------------------------------------------------------------
world()
T.eq(F.Modules.byKey.QoL.helpers.fishing, false, "fishing is a helper, off by default")
T.check(not db().fishing, "off in a fresh install")
T.eq(db().fishingBind, "SPACE", "its key is Space by default")
T.check(db().fishingDoubleClick and db().fishingSessions and not db().fishingSound, "double-click and sessions on, sound off")
for _, k in ipairs({ "fishingBind", "fishingSound", "fishingDoubleClick", "fishingSessions" }) do
    T.eq(F.Modules.byKey.QoL.helpers[k], nil, k .. " is a setting within the helper, not a helper")
end
T.check(owner() == nil and FI.Bar() == nil, "off: no key owner, no bar")
T.check(_G.FathomFishingCast == nil, "no cast button")
T.eq(FI.Listening(), false, "no events")
T.check(not (hooked[_G.WorldFrame] or {}).OnMouseDown and not _G.WorldFrame.hooks.OnMouseDown, "WorldFrame not hooked")
R.pole()
R.cast()
T.eq(boundTo(), "nothing", "off: a pole on binds nothing")
T.eq(W.cvars.SoftTargetInteractRange, "10", "and no CVar changes")
T.eq(#sessions(), 0, "and no session")
world({ deleteWord = false, fishing = true })
T.eq(F.Modules.state.QoL.status, "loaded", "fishing alone loads QoL at login")

---------------------------------------------------------------------------
-- Switched on: the key
---------------------------------------------------------------------------
world({ fishing = true })
T.check(owner() ~= nil, "on: the key's owner is made")
T.eq(owner().template, "SecureHandlerStateTemplate", "a secure state handler")
T.eq(owner():GetAttribute("_onstate-fishing"), FI.BIND, "its snippet binds on each state change")
local driver = owner().stateDrivers.fishing
T.eq(driver, "[combat] off; [mounted] off; [vehicleui] off; [swimming] off; [flying] off; [@player,dead] off; [equipped:Fishing Poles] on; off",
    "the state driver")
local cast = _G.FathomFishingCast
T.eq(cast.template, "SecureActionButtonTemplate", "the cast button is the game's secure action button")
T.eq(cast:GetAttribute("type") .. ":" .. cast:GetAttribute("spell"), "spell:Fishing", "it casts Fishing by name (the best rank)")
T.eq(table.concat(cast.clicks, ","), "AnyDown,AnyUp", "registered for both edges")
T.eq(owner():GetAttribute("state-fishing"), "off", "no pole: off")
T.eq(boundTo(), "nothing", "no pole: Space is the game's (jumps)")
T.eq(R.press("SPACE"), "game", "and jumps")
R.pole()
T.eq(owner():GetAttribute("state-fishing"), "on", "pole on: on")
T.eq(boundTo(), "FathomFishingCast", "Space casts")
T.check(bound().priority, "as a priority binding")
T.eq(R.press("SPACE"), "click:FathomFishingCast", "the press reaches the cast button")
T.eq(W.casts[#W.casts], "Fishing", "and Fishing is cast")
-- Other pole types' names (another language).
local runs = R.snippetRuns
T.check(runs and runs > 0, "the snippet ran in an environment with no globals")

-- Each condition hands the key back.
for _, c in ipairs({ { "combat", true }, { "mounted", true }, { "vehicleUI", true }, { "swimming", true },
    { "flying", true }, { "dead", true } }) do
    R.set(c[1], c[2])
    T.eq(boundTo(), "nothing", c[1] .. ": nothing bound, the key is the player's")
    R.set(c[1], false)
    T.eq(boundTo(), "FathomFishingCast", "after " .. c[1] .. ": casting again")
end
R.set("targetDead", true)
T.eq(boundTo(), "FathomFishingCast", "a dead target doesn't switch fishing off")
R.set("targetDead", false)
-- A ghost (the driver can't tell): the helper's away attribute.
W.player.ghost = true
T.fire("PLAYER_DEAD")
T.eq(boundTo(), "nothing", "a ghost: the key is the player's (swim, jump)")
W.player.ghost = false
T.fire("PLAYER_UNGHOST")
T.eq(boundTo(), "FathomFishingCast", "alive again: casting")
R.unequip()
T.eq(boundTo(), "nothing", "pole off: nothing bound")
R.weapon()
T.eq(boundTo(), "nothing", "a sword: nothing bound")
R.pole()
T.eq(#W.secureCalls, 0, "no protected call from addon code in combat")

---------------------------------------------------------------------------
-- Reel in
---------------------------------------------------------------------------
R.cast()
T.eq(owner():GetAttribute("reel"), true, "the cast sets reel")
T.eq(boundTo(), "INTERACTTARGET", "Space reels in (the game's interact key)")
T.eq(R.press("SPACE"), "INTERACTTARGET", "the press interacts with the bobber")
R.stopCast()
R.loot({ { id = FISH } })
T.advance(1)
T.eq(boundTo(), "INTERACTTARGET", "loot open: still the interact key, however long")
R.take(1)
R.closeLoot()
T.eq(boundTo(), "INTERACTTARGET", "just closed: not casting yet (a held key)")
T.advance(0.1)
T.eq(boundTo(), "INTERACTTARGET", "0.1 s later still not")
T.advance(0.15)
T.eq(boundTo(), "FathomFishingCast", "0.2 s after the loot closed: casting again")
-- A miss: the cast ends with no loot.
R.cast()
R.stopCast()
T.advance(0.4)
T.eq(boundTo(), "INTERACTTARGET", "a miss: reel until 0.5 s")
T.advance(0.15)
T.eq(boundTo(), "FathomFishingCast", "then casting again")
-- Combat mid-cast: the driver clears it; the timer leaves the bindings alone.
R.cast()
combatStarts()
T.eq(boundTo(), "nothing", "combat mid-cast: nothing bound")
R.stopCast()
T.advance(1)
T.eq(owner():GetAttribute("reel"), true, "in combat the reel attribute isn't touched")
T.eq(#W.secureCalls, 0, "and nothing protected was called")
combatEnds()
T.eq(boundTo(), "FathomFishingCast", "after combat: casting (the cast is over)")
-- Combat ends while still channeling: reel.
R.cast()
combatStarts()
combatEnds()
T.eq(boundTo(), "INTERACTTARGET", "after combat mid-channel: reel")
R.stopCast()
T.advance(0.6)
-- A cast that starts in combat (cast from the game's own bar): nothing of
-- Fathom's touches the owner then.
combatStarts()
R.cast()
R.stopCast()
R.loot({ { id = FISH } })
R.take(1)
R.closeLoot()
T.advance(1)
T.eq(#W.secureCalls, 0, "a whole catch in combat: no protected call")
combatEnds()
T.eq(boundTo(), "FathomFishingCast", "after it: casting")
-- Another spell's channel is not fishing.
R.cast(12051)
T.eq(boundTo(), "FathomFishingCast", "another channel doesn't reel")
T.eq(#W.secureCalls, 0, "no protected call from addon code")

---------------------------------------------------------------------------
-- The bobber's CVars
---------------------------------------------------------------------------
world({ fishing = true })
R.pole()
T.eq(W.cvars.SoftTargetInteractRange, "10", "a pole alone changes no CVar")
R.cast()
T.eq(W.cvars.SoftTargetInteract .. "/" .. W.cvars.SoftTargetInteractArc .. "/" .. W.cvars.SoftTargetInteractRange, "3/2/40",
    "fishing: the bobber in reach")
T.eq(W.cvars.autoLootDefault, "1", "and auto loot on")
local kept = F.KeepCVar.Kept("SoftTargetInteractRange")
T.eq(kept, "10", "the player's value is kept in saved settings")
T.eq(W.sv and F.DB.account.keptCVars.SoftTargetInteractRange.set, "40", "with Fathom's value")
T.eq(W.cvars.Sound_EnableMusic, "1", "sound left alone by default")
R.stopCast()
R.loot({ { id = FISH } })
R.take(1)
R.closeLoot()
T.eq(W.cvars.autoLootDefault, "0", "auto loot back after the loot window")
T.eq(W.cvars.SoftTargetInteractRange, "40", "the reach stays while fishing")
-- The player changes one while fishing: theirs wins.
W.cvars.SoftTargetInteractArc = "1"
R.unequip()
T.eq(W.cvars.SoftTargetInteract, "1", "pole off: the reach back")
T.eq(W.cvars.SoftTargetInteractRange, "10", "each of them")
T.eq(W.cvars.SoftTargetInteractArc, "1", "but a value the player changed since stays theirs")
T.eq(F.KeepCVar.Kept("SoftTargetInteractArc"), nil, "and is forgotten")
-- Changed by the player, then set again by the next cast: the player's
-- value is the one kept.
R.pole()
R.cast()
W.cvars.SoftTargetInteractRange = "30"
R.stopCast()
T.advance(0.6)
R.cast()
T.eq(W.cvars.SoftTargetInteractRange, "40", "the next cast sets the reach again")
T.eq(F.KeepCVar.Kept("SoftTargetInteractRange"), "30", "keeping the player's new value")
R.unequip()
T.eq(W.cvars.SoftTargetInteractRange, "30", "which is what goes back")
W.cvars.SoftTargetInteractRange = "10"
-- Ten idle minutes.
R.pole()
R.cast()
R.stopCast()
T.advance(0.6)
T.advance(9 * 60)
T.eq(W.cvars.SoftTargetInteractRange, "40", "nine idle minutes: still fishing")
T.advance(61)
T.eq(W.cvars.SoftTargetInteractRange, "10", "ten idle minutes: put back")
-- In combat the CVars wait.
R.cast()
combatStarts()
R.unequip()
T.eq(W.cvars.SoftTargetInteractRange, "40", "pole off in combat: put back only after it")
combatEnds()
T.eq(W.cvars.SoftTargetInteractRange, "10", "after combat")
-- Switched off while fishing.
R.pole()
R.cast()
change("fishing", false)
T.eq(W.cvars.SoftTargetInteractRange .. "/" .. W.cvars.autoLootDefault, "10/0", "switched off: all put back")
T.eq(boundTo(), "nothing", "and nothing bound")

-- A reload while fishing puts them back; the next cast sets them again.
world({ fishing = true })
R.pole()
R.cast()
local saved = logout()
T.eq(W.cvars.SoftTargetInteractRange, "10", "reload: put back on the way out")
-- A logout in combat (no restore then) leaves them for the next login.
world({ fishing = true })
R.pole()
R.cast()
W.combat = true
saved = logout()
local left = cvars()
T.eq(left.SoftTargetInteractRange .. "/" .. left.autoLootDefault, "40/1", "logged out in combat: still Fathom's")
world(nil, { sv = saved, cvars = left })
T.eq(W.cvars.SoftTargetInteractRange .. "/" .. W.cvars.autoLootDefault .. "/" .. W.cvars.SoftTargetInteract, "10/0/1",
    "the next login puts them back")
T.eq(F.KeepCVar.Kept("SoftTargetInteractRange"), nil, "and forgets them")
-- The same with QoL not loading at all next time (every helper off).
world({ fishing = true })
R.pole()
R.cast()
W.combat = true
db().fishing = false
db().deleteWord = false
saved = logout()
left = cvars()
world(nil, { sv = saved, cvars = left })
T.eq(F.Modules.state.QoL.status, "ready", "QoL doesn't load")
T.eq(W.cvars.SoftTargetInteractRange, "10", "the core puts them back at login")
-- The player's own change survives a leftover.
world({ fishing = true })
R.pole()
R.cast()
W.combat = true
saved = logout()
left = cvars()
left.SoftTargetInteractRange = "25"
world(nil, { sv = saved, cvars = left })
T.eq(W.cvars.SoftTargetInteractRange, "25", "a value changed since (another addon, the player) is left alone")
T.eq(W.cvars.SoftTargetInteract, "1", "the others still go back")

---------------------------------------------------------------------------
-- Hear the splash
---------------------------------------------------------------------------
world({ fishing = true, fishingSound = true })
R.pole()
R.cast()
T.eq(W.cvars.Sound_SFXVolume, "1", "effects turned up")
T.eq(W.cvars.Sound_MasterVolume, "0.9", "master never lowered")
T.eq(W.cvars.Sound_EnableMusic .. "/" .. W.cvars.Sound_EnableAmbience, "0/0", "music and ambience off")
R.unequip()
T.eq(W.cvars.Sound_SFXVolume .. "/" .. W.cvars.Sound_EnableMusic .. "/" .. W.cvars.Sound_EnableAmbience, "0.3/1/1",
    "all put back")
-- Unticked while fishing: back at once.
R.pole()
R.cast()
T.eq(W.cvars.Sound_EnableMusic, "0", "music off while fishing")
change("fishingSound", false)
T.eq(W.cvars.Sound_SFXVolume .. "/" .. W.cvars.Sound_EnableMusic .. "/" .. W.cvars.Sound_EnableAmbience, "0.3/1/1",
    "the splash unticked mid-fishing: sound put back at once")
T.eq(W.cvars.SoftTargetInteractRange, "40", "the reach stays")
R.unequip()
change("fishingSound", true)
W.cvars.Sound_MasterVolume = "0.2"
R.pole()
R.cast()
T.eq(W.cvars.Sound_MasterVolume, "0.75", "a low master raised")
R.unequip()
T.eq(W.cvars.Sound_MasterVolume, "0.2", "and put back")

---------------------------------------------------------------------------
-- Double right-click
---------------------------------------------------------------------------
world({ fishing = true })
T.eq(#(_G.WorldFrame.hooks.OnMouseDown or {}), 1, "one hook on WorldFrame's OnMouseDown")
T.eq(_G.FathomFishingCastClick:GetAttribute("useOnKeyDown"), false, "its cast button acts on the release")
R.pole()
T.eq(R.mouse("RightButton", "BUTTON2"), "game", "one right press: the game's (turn the camera)")
T.advance(0.2)
T.eq(R.mouse("RightButton", "BUTTON2"), "click:FathomFishingCastClick", "a second within 0.4 s: the release casts")
T.eq(W.casts[#W.casts], "Fishing", "Fishing")
T.eq(boundTo("BUTTON2"), "nothing", "the mouse binding goes after its click")
R.mouse("RightButton", "BUTTON2")
T.advance(0.5)
T.eq(R.mouse("RightButton", "BUTTON2"), "game", "presses 0.5 s apart: no cast")
T.advance(0.5)
R.mouse("RightButton", "BUTTON2")
T.advance(0.1)
local n = #W.casts
_G.WorldFrame.scripts.OnMouseDown(_G.WorldFrame, "RightButton")
T.eq(boundTo("BUTTON2"), "FathomFishingCastClick", "bound for the release")
T.advance(0.35)
T.eq(boundTo("BUTTON2"), "nothing", "and cleared after 0.3 s with no release")
T.eq(#W.casts, n, "nothing cast")
R.mouse("RightButton", "BUTTON2")
T.advance(0.1)
combatStarts()
T.eq(R.mouse("RightButton", "BUTTON2"), "game", "in combat: no cast")
combatEnds()
R.set("mounted", true)
R.mouse("RightButton", "BUTTON2")
T.eq(R.mouse("RightButton", "BUTTON2"), "game", "mounted: no cast")
R.set("mounted", false)
change("fishingDoubleClick", false)
R.mouse("RightButton", "BUTTON2")
T.eq(R.mouse("RightButton", "BUTTON2"), "game", "the setting off: no cast")
change("fishingDoubleClick", true)
R.unequip()
R.mouse("RightButton", "BUTTON2")
T.eq(R.mouse("RightButton", "BUTTON2"), "game", "no pole: no cast")
T.eq(#W.secureCalls, 0, "no protected call from addon code")

---------------------------------------------------------------------------
-- One key, two helpers
---------------------------------------------------------------------------
world({ fishing = true, dialogKey = true }, { dialogs = true })
R.pole()
T.eq(boundTo(), "FathomFishingCast", "both on, a pole on: Space casts")
D.gossip({ options = { { "Hello" } } })
local down = R.press("SPACE")
T.eq(down, "click:FathomDialogKeyProxy", "gossip open: the press goes to the dialogue key")
T.eq(D.calls[#D.calls].call, "C_GossipInfo.SelectOptionByIndex", "the line is picked")
T.eq(W.clashes, 0, "never two priority bindings on the key at once")
T.eq(boundTo(), "FathomFishingCast", "after its click the key casts again")
T.eq(#W.casts, 0, "and that press cast nothing")
D.closeGossip()
-- The dialogue key's failsafe path (the CVar off: it waits for the release).
W.cvars.ActionButtonUseKeyDown = "0"
D.gossip({ options = { { "Hello" } } })
local dk = ns.DialogKey
T.insecure(dk.Proxy().scripts.OnKeyDown, dk.Proxy(), "SPACE")
T.eq(boundTo(), "FathomDialogKeyProxy", "armed: the dialogue key holds Space")
T.eq(owner():GetAttribute("yield"), true, "fishing yielded it")
T.advance(2.1)
T.eq(boundTo(), "FathomFishingCast", "the failsafe gives it back")
T.eq(W.clashes, 0, "still never two")
-- Combat start clears the one-shot: given back, then the driver clears it.
T.insecure(dk.Proxy().scripts.OnKeyDown, dk.Proxy(), "SPACE")
combatStarts()
T.eq(boundTo(), "nothing", "combat: nothing bound")
combatEnds()
T.eq(boundTo(), "FathomFishingCast", "after combat: casting")
W.cvars.ActionButtonUseKeyDown = "1"
D.closeGossip()
-- A yield is given back even when the fishing key changed meanwhile.
FI.sharer.yield("SPACE")
T.eq(owner():GetAttribute("yield"), true, "yielded")
db().fishingBind = "G"
FI.sharer.reclaim("SPACE")
T.eq(owner():GetAttribute("yield"), nil, "reclaim clears it whatever the key is now")
db().fishingBind = "SPACE"
FI.sharer.yield("SPACE")
change("fishingBind", "SPACE")
T.eq(owner():GetAttribute("yield"), nil, "and binding again from the settings clears it too")
T.eq(boundTo(), "FathomFishingCast", "casting")
-- Other keys: fishing doesn't yield.
change("fishingBind", "F")
T.eq(boundTo("F"), "FathomFishingCast", "a new fishing key")
T.eq(boundTo("SPACE"), "nothing", "Space let go")
D.gossip({ options = { { "Hello" } } })
T.insecure(dk.Proxy().scripts.OnKeyDown, dk.Proxy(), "SPACE")
T.eq(owner():GetAttribute("yield"), nil, "the dialogue key on another key: no yield")
T.eq(boundTo("F"), "FathomFishingCast", "fishing keeps F")
D.closeGossip()
T.eq(#W.secureCalls, 0, "no protected call from addon code")

---------------------------------------------------------------------------
-- The bar
---------------------------------------------------------------------------
world({ fishing = true })
local bar = FI.Bar()
T.check(bar ~= nil, "the bar is made")
T.eq(bar.stateDrivers.visibility, "[combat] hide; [equipped:Fishing Poles] show; hide", "shown by a driver")
T.check(not bar:IsShown(), "hidden with no pole")
W.bags[0][1] = { itemID = 6530, name = "Nightcrawlers", stackCount = 5 }
W.bags[0][2] = { itemID = 6529, name = "Shiny Bauble", stackCount = 2 }
R.pole()
T.check(bar:IsShown(), "shown with a pole")
T.eq(bar.lure:GetAttribute("macrotext"), "/use item:6530\n/use 16", "the best lure in the bags, then the pole")
combatStarts()
T.check(not bar:IsShown(), "hidden in combat, by the driver")
combatEnds()
T.check(bar:IsShown(), "back after")
T.check(not bar.lure.icon.desaturated, "not greyed with no lure on")
W.permanentEnchant = true
T.fire("UNIT_INVENTORY_CHANGED", "player")
T.check(not bar.lure.icon.desaturated, "a permanent enchant on the pole isn't a lure")
W.permanentEnchant = nil
W.lureOn = true
T.fire("UNIT_INVENTORY_CHANGED", "player")
T.check(bar.lure.icon.desaturated, "greyed while a lure is on")
W.bags[0][1] = nil
T.fire("BAG_UPDATE_DELAYED")
T.eq(bar.lure:GetAttribute("macrotext"), "/use item:6529\n/use 16", "the next best lure once the first is used up")
T.check(not bar.fire:IsShown(), "no campfire while not known")
W.known = { [818] = true }
T.fire("BAG_UPDATE_DELAYED")
T.check(bar.fire:IsShown(), "the campfire once known")
T.eq(bar.fire:GetAttribute("spell"), "Basic Campfire", "by its name")
T.eq(table.concat(bar.lure.clicks, ","), "AnyDown,AnyUp", "the lure button hears the press too (ActionButtonUseKeyDown)")
T.eq(table.concat(bar.fire.clicks, ","), "AnyDown,AnyUp", "and the campfire button")
T.eq(table.concat(bar.pole.clicks, ","), "AnyUp", "the plain buttons click once, on the release")
T.check(bar:GetFrameLevel() >= 20, "drawn above the action bars, so they don't take its mouse")
local eb = F.EditMode.Position("QoL.fishing")
T.check(eb ~= nil, "movable in Fathom's edit mode")
-- Pole swap.
world({ fishing = true })
bar = FI.Bar()
R.weapon(2000, 16)
R.weapon(2001, 17)
W.bags[0][3] = { itemID = 6256, name = "Fishing Pole", classID = 2, subClassID = 20 }
W.bags[0][4] = { itemID = 6365, name = "Strong Fishing Pole", classID = 2, subClassID = 20 }
T.check(FI.SwapPole(), "no pole on: swaps")
T.eq(W.equips[#W.equips], "6365", "the best pole in the bags")
T.check(FI.PoleOn(), "is on")
T.advance(1)
R.clickButton(bar.pole, false)
T.eq(table.concat(W.equips, ","), "6365,2000@16", "the bar's button puts the sword back")
T.advance(0.6)
T.eq(table.concat(W.equips, ","), "6365,2000@16,2001@17", "and the off hand after it")
T.check(not FI.PoleOn(), "no pole now")
W.combat = true
T.check(not FI.SwapPole(), "refused in combat")
W.combat = false
T.check(T.said("can't be swapped in combat"), "and says so")
T.eq(#W.secureCalls, 0, "no protected call from addon code")

---------------------------------------------------------------------------
-- Catch sessions
---------------------------------------------------------------------------
world({ fishing = true })
R.pole()
R.unequip()
T.eq(#sessions(), 0, "a pole on and off without a cast: no session")
R.pole()
T.check(LOG.Current() == nil, "a pole alone opens none")
R.cast()
local s = LOG.Current()
T.check(s ~= nil, "the first cast opens a session")
T.eq(#sessions(), 1, "kept under Name-Realm")
T.eq(s.casts, 1, "one cast")
R.stopCast()
R.loot({ { id = FISH, count = 2 }, { id = 0, kind = 2 }, { id = 7080, kind = 3 } })
T.eq(#s.catches, 0, "nothing counted until a slot clears")
R.take(1)
T.eq(#s.catches, 1, "the fish counted on its slot's clear")
T.eq(s.catches[1][1] .. "x" .. s.catches[1][2], FISH .. "x2", "item ID and count")
R.take(2)
R.take(3)
T.eq(#s.catches, 1, "coins and currency skipped")
R.closeLoot()
T.eq(s.catches[1][5] .. "," .. s.catches[1][6], "0.412,0.655", "the map position, rounded to 3 decimals")
T.eq(s.places[s.catches[1][4]][3], "Crystal Lake", "the place, with its subzone")
-- A slot read at LOOT_READY and cleared before LOOT_OPENED (auto loot),
-- with the client still listing it then: counted once.
R.cast()
R.stopCast()
W.loot, W.fishingLoot = { { id = FISH } }, true
T.fire("LOOT_READY", true)
R.take(1)
W.loot[1].gone = false
T.fire("LOOT_OPENED", true, false)
R.take(1)
R.closeLoot()
T.eq(#s.catches, 2, "a slot is read once per loot window")
table.remove(s.catches)
s.casts = s.casts - 1
-- An item left behind (full bags) isn't counted.
R.cast()
R.stopCast()
R.loot({ { id = FISH }, { id = 6299 } })
R.take(1)
R.closeLoot()
T.eq(#s.catches, 2, "a fish left in the loot window isn't counted")
T.eq(s.casts, 2, "two casts")
-- A miss counts only as a cast.
R.cast()
R.stopCast()
T.advance(0.6)
T.eq(s.casts .. "/" .. #s.catches, "3/2", "a miss: a cast, no catch")
-- Other loot (a mob) is not a catch.
R.loot({ { id = 2589 } }, false)
R.take(1)
R.closeLoot()
T.eq(#s.catches, 2, "loot that isn't fishing loot isn't a catch")
-- In combat.
R.cast()
combatStarts()
R.stopCast()
R.loot({ { id = FISH } })
R.take(1)
R.closeLoot()
T.eq(#s.catches, 3, "a catch looted in combat counts")
combatEnds()
-- Secret loot answers: nothing read, nothing broken.
R.cast()
R.stopCast()
W.lootSecret = true
R.loot({ { id = FISH } })
R.take(1)
R.closeLoot()
W.lootSecret = false
T.eq(#s.catches, 3, "secret slot answers: no catch, no error")
-- An instance: no position.
W.mapPos = nil
W.subzone = ""
R.catch({ { id = FISH } })
local c = s.catches[#s.catches]
T.check(c[5] == nil and c[6] == nil, "no position where the game gives none")
T.eq(#s.places, 2, "a new place, kept once")
R.catch({ { id = FISH } })
T.eq(#s.places, 2, "the same place again isn't added")
T.eq(s.last, time(), "each catch stamps last")
-- The pole comes off mid-cast: the session ends after it.
R.cast()
R.unequip()
T.check(LOG.Current() == s, "pole off mid-cast: the session waits for the cast")
R.stopCast()
R.loot({ { id = FISH } })
R.take(1)
R.closeLoot()
T.check(LOG.Current() == nil and s.stop ~= nil, "and ends after it")
T.eq(#s.catches, 6, "with that catch")
-- Pole to pole keeps it; off then on with a cast is a new one.
R.pole()
R.cast()
local s2 = LOG.Current()
T.check(s2 ~= s, "a new session")
R.stopCast()
T.advance(0.6)
R.pole(6365)
T.check(LOG.Current() == s2, "pole to pole: the same session")
-- Sessions off.
change("fishingSessions", false)
T.check(LOG.Current() == nil, "sessions switched off: the open one ends")
R.cast()
T.check(LOG.Current() == nil, "and no new one")
R.stopCast()
change("fishingSessions", true)

-- Carrying on after a reload.
world({ fishing = true }, { pole = true })
R.cast()
s = LOG.Current()
R.stopCast()
T.advance(0.6)
saved = logout()
world(nil, { sv = saved, pole = true, now = W.now + 20 * 60 })
s = LOG.Current()
T.check(s ~= nil, "a reload under 30 minutes with the pole on: carries on")
R.cast()
T.eq(LOG.Current().casts, 2, "the next cast counts in the same session")
T.eq(#sessions(), 1, "still one session")
R.stopCast()
T.advance(0.6)
local last = LOG.Current().last
saved = logout()
world(nil, { sv = saved, pole = true, now = W.now + 31 * 60 })
T.check(LOG.Current() == nil, "over 30 minutes: it ended")
T.eq(sessions()[1].stop, last, "at its last time")
saved = logout()
-- Without the pole.
world({ fishing = true }, { pole = true })
R.cast()
saved = logout()
world(nil, { sv = saved, now = W.now + 60 })
T.check(LOG.Current() == nil, "a reload without the pole: ended")
T.eq(sessions()[1].stop, sessions()[1].last, "at its last time")

-- Caps: 100 sessions, 10,000 catches, oldest first; other characters kept.
local function preset(nSessions, catchesEach, char)
    local list = {}
    for i = 1, nSessions do
        local cs = {}
        for j = 1, catchesEach do cs[j] = { FISH, 1, 100 + i, 1 } end
        list[i] = { start = 100 + i, last = 100 + i, stop = 100 + i, casts = catchesEach, places = { { 1429, "Elwynn Forest", "" } },
            catches = cs }
    end
    return list
end
world({ fishing = true, fishLog = { ["Tester-Realm"] = preset(60, 1), ["Alt-Realm"] = preset(40, 1) } }, { pole = true })
T.eq(#sessions() + #sessions("Alt-Realm"), 100, "100 sessions kept")
R.cast()
T.eq(#sessions() + #sessions("Alt-Realm"), 100, "a new one: still 100")
T.eq(sessions()[1].start, 102, "the oldest dropped (this character's 101 was older than the alt's)")
T.eq(#sessions("Alt-Realm"), 40, "the other character's untouched")
T.eq(LOG.List()[1].session, LOG.Current(), "newest first")
T.eq(#LOG.List("Alt-Realm"), 40, "one character's list")
world({ fishing = true, fishLog = { ["Tester-Realm"] = preset(2, 4999), ["Alt-Realm"] = preset(1, 1) } }, { pole = true })
T.eq(LOG.Total(), 9999, "9,999 catches")
R.catch({ { id = FISH } })
T.eq(LOG.Total(), 10000, "10,000")
R.catch({ { id = FISH } })
T.eq(LOG.Total(), 10001 - 4999, "one more: the oldest session goes")
T.eq(#sessions(), 2, "this character's oldest gone, the open one kept")

---------------------------------------------------------------------------
-- The list window and /fathom fishing
---------------------------------------------------------------------------
world({ deleteWord = true, fishLog = { ["Tester-Realm"] = preset(3, 2), ["Alt-Realm"] = preset(2, 1) } })
T.eq(owner(), nil, "fishing off: nothing of the key made")
T.eq(ns.FishingList.Frame(), nil, "the window is built only when first opened")
SlashCmdList.FATHOM("fishing")
local win = ns.FishingList.Frame()
T.check(win and win:IsShown(), "/fathom fishing opens it, with the helper off")
local rows = ns.FishingList.Rows()
local shown = 0
for _, r in ipairs(rows) do if r:IsShown() and r.session then shown = shown + 1 end end
T.eq(shown, 3, "one row per session of this character")
T.eq(rows[2].session.start, 103, "newest first")
T.eq(rows[2].cols[5]:GetText(), "2", "its catches")
db().fishingListAll = true
ns.FishingList.Paint()
shown = 0
for _, r in ipairs(rows) do if r:IsShown() and r.session then shown = shown + 1 end end
T.eq(shown, 5, "all characters")
db().fishingListAll = false
ns.FishingList.Paint()
R.clickButton(rows[2], false)
T.eq(ns.FishingList.Frame().heading:GetText():sub(1, 4), date("%Y", 103), "a click shows that session")
T.eq(rows[1].cols[2]:GetText(), "2", "its totals per item first")
ns.FishingList.Show(nil)
local victim = rows[2].session
ns.FishingList.DeleteRow(rows[2])
T.eq(#sessions(), 3, "the first click on delete only asks")
ns.FishingList.DeleteRow(rows[2])
T.eq(#sessions(), 2, "the second deletes")
T.check(sessions()[1] ~= victim and sessions()[2] ~= victim, "that one")
SlashCmdList.FATHOM("fishing")
T.check(not win:IsShown(), "/fathom fishing again closes it")
SlashCmdList.FATHOM("fishing nonsense")
T.check(T.said("Usage: /fathom fishing [pole]"), "a bad word: its usage")
-- A session with thousands of catches: only the rows in view exist.
world({ deleteWord = true, fishLog = { ["Tester-Realm"] = preset(1, 5000) } })
ns.FishingList.Open()
R.clickButton(ns.FishingList.Rows()[2], false)
rows = ns.FishingList.Rows()
T.check(#rows > 5 and #rows <= 20, "a 5,000-catch session makes few rows (" .. #rows .. ")")
local frames = #T.frames
ns.FishingList.Scroll(4000)
T.eq(#T.frames, frames, "scrolling makes no new frames")
T.eq(rows[1].cols[1]:GetText(), date("%H:%M", 101), "the rows show the catches at the offset")
T.check(rows[1].del == nil, "no delete button on a catch row")
ns.FishingList.Scroll(100000)
T.check(rows[#rows]:IsShown(), "scrolled to the end: the last row holds the last catch")
-- With QoL not loaded yet (every helper off), the command loads it.
world({ deleteWord = false })
T.eq(F.Modules.state.QoL.status, "ready", "QoL waiting")
SlashCmdList.FATHOM("fishing")
T.eq(F.Modules.state.QoL.status, "loaded", "/fathom fishing loads it")
ns = W.addons.Fathom_QoL.ns
T.check(ns.FishingList.Frame():IsShown(), "and opens the window")

---------------------------------------------------------------------------
-- Off again: nothing left
---------------------------------------------------------------------------
world({ fishing = true })
R.pole()
R.cast()
local ev = FI.Listening()
T.check(ev, "on: listening")
change("fishing", false)
T.eq(FI.Listening(), false, "off: events unregistered")
T.eq(boundTo(), "nothing", "no binding")
T.eq(owner().stateDrivers.fishing, nil, "the key's driver unregistered")
T.eq(FI.Bar().stateDrivers.visibility, nil, "the bar's too")
T.check(not FI.Bar():IsShown(), "the bar hidden")
T.eq(W.cvars.SoftTargetInteractRange, "10", "the CVars back")
local evFrames = 0
for _, f in ipairs(T.frames) do
    for e in pairs(f.events or {}) do
        if e:find("^LOOT_") or e:find("CHANNEL") or e == "PLAYER_EQUIPMENT_CHANGED" then evFrames = evFrames + 1 end
    end
end
T.eq(evFrames, 0, "no loot, channel or equipment event left registered")
R.mouse("RightButton", "BUTTON2")
T.eq(R.mouse("RightButton", "BUTTON2"), "game", "the WorldFrame hook does nothing")
-- Switched off in combat: the key and the bar go when it ends.
world({ fishing = true })
R.pole()
combatStarts()
change("fishing", false)
combatEnds()
T.eq(boundTo(), "nothing", "switched off in combat: nothing bound after it")
T.eq(owner().stateDrivers.fishing, nil, "the key's driver unregistered after combat")
T.check(not FI.Bar():IsShown() and FI.Bar().stateDrivers.visibility == nil, "the bar gone after combat")
T.eq(#W.secureCalls, 0, "no protected call from addon code")
-- Switched on in combat: made after it.
world({ deleteWord = true })
W.combat = true
change("fishing", true)
T.eq(owner(), nil, "switched on in combat: nothing secure made yet")
combatEnds()
T.check(owner() ~= nil, "made when combat ends")
T.eq(#W.secureCalls, 0, "no protected call from addon code")

T.done("qol_fishing")
