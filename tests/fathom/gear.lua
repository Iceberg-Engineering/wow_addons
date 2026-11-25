-- Gear (roadmap 5.2): item level, durability and a missing-enchant mark on
-- the character panel's item slots, on the mock of the live CharacterFrame
-- (tests/lib/character.lua). Off by default, loads the first time the
-- panel opens, each mark switches on and off on its own, nothing written
-- on the game's frames, events only while the paper doll shows, a slot
-- drawn again only when its item link changes, uncached items drawn when
-- their data comes, secret values show nothing.
local T = dofile("tests/lib/wow.lua")
dofile("tests/lib/character.lua")(T)
local W, F, C, ns, Gear, host, hooked

local function data()
    W.equipment = {
        [1] = { id = 100, quality = 4, icon = "helm", level = 66, dur = { 80, 80 } },                   -- head: never marked
        [5] = { id = 101, quality = 3, icon = "chest", level = 63, dur = { 30, 100 } },                -- chest, no enchant
        [4] = { id = 103, quality = 1, icon = "shirt", level = 1 },                                    -- shirt: no durability
        [15] = { id = 104, quality = 3, icon = "cloak", level = 60, enchant = 1889, dur = { 5, 50 } },  -- back, enchanted
        [11] = { id = 105, quality = 4, icon = "ring", level = 70 },                                   -- ring: never marked
        [16] = { id = 102, quality = 2, icon = "sword", level = 58, equipLoc = "INVTYPE_2HWEAPON", dur = { 0, 100 } },
        [17] = { id = 106, quality = 2, icon = "orb", level = 55, equipLoc = "INVTYPE_HOLDABLE" },     -- held in off-hand
    }
end

-- A fresh world: the character panel, then Fathom with Gear switched on
-- (on = true) or as a fresh install (on = false).
local function world(on)
    T.reset()
    T.settingsStub()
    T.installTooltip()
    hooked = T.trackHooks()
    W = T.world
    data()
    if on then W.sv = { FathomDB = { modules = { Gear = true } } } end
    C = T.installCharacterFrame({ ranged = true })
    T.addon("Fathom_Options")
    T.addon("Fathom_Gear")
    F = T.loadAddon("Fathom")
    T.login()
    host = F.hosts and F.hosts.Gear
end
local function loaded()
    ns = W.addons.Fathom_Gear.ns
    Gear = ns.Gear
    host = ns.host
end
local function rec(name) return Gear.Record(C.slots[name]) end
local function shown(fs) return fs:IsShown() and fs:GetText() or nil end
local function rgb(fs) return T.rgb(fs.textColor) end
local function theme(token)
    local r, g, b = host:Color(token)
    return table.concat({ r, g, b }, ",")
end
local function quality(q)
    local r, g, b = C_Item.GetItemQualityColor(q)
    return table.concat({ r, g, b }, ",")
end

---------------------------------------------------------------------------
-- Off by default
---------------------------------------------------------------------------
world(false)
T.eq(F.Modules.state.Gear.status, "off", "a fresh install has Gear off")
T.check(not F.Modules.IsEnabled("Gear"), "it is opt-in")
T.check(F.Modules.byKey.Gear.notSuggested, "and the first-run wizard doesn't tick it")
C.toggle("PaperDollFrame")
T.check(CharacterFrame:IsShown(), "the panel opens")
T.check(not W.loaded.Fathom_Gear, "and Gear stays unloaded")
T.eq(next(CharacterFrame.hooks), nil, "nothing hooks the panel while Gear is off")

---------------------------------------------------------------------------
-- Switched on: waits for the panel, loads when it first opens
---------------------------------------------------------------------------
world(true)
T.eq(F.Modules.state.Gear.status, "ready", "switched on, it waits at login")
T.check(not W.loaded.Fathom_Gear, "not loaded at login")
T.eq(SlashCmdList.FATHOM_GEAR, nil, "a panel-only module adds no slash command")
T.enterCombat()
C.toggle("PaperDollFrame")
T.eq(F.Modules.state.Gear.status, "loaded", "opening the character panel loads it, in combat too")
T.leaveCombat()
T.eq(#W.secureCalls, 0, "no protected calls: " .. table.concat(W.secureCalls, ", "))
loaded()
T.check(Gear.ready, "it found the slots")
T.eq((hooked[_G] or {}).PaperDollItemSlotButton_Update, true, "it post-hooks the game's slot update")

-- Item level: the number, in the item's quality colour.
local head, chest, shirt, back, ring = rec("CharacterHeadSlot"), rec("CharacterChestSlot"), rec("CharacterShirtSlot"),
    rec("CharacterBackSlot"), rec("CharacterFinger0Slot")
local main, off = rec("CharacterMainHandSlot"), rec("CharacterSecondaryHandSlot")
T.eq(shown(head.ilvl), "66", "the head's item level shows on the first opening")
T.eq(rgb(head.ilvl), quality(4), "in its quality colour")
T.eq(shown(chest.ilvl), "63", "the chest's")
T.eq(shown(ring.ilvl), "70", "a ring's")
T.eq(shown(rec("CharacterNeckSlot").ilvl), nil, "an empty slot shows nothing")
T.check(head.ilvl.font ~= nil, "the text has a font")

-- Durability: a percentage and a colour.
T.eq(shown(head.dur), "100%", "full durability as 100%")
T.eq(rgb(head.dur), theme("good"), "in the good colour")
T.eq(shown(chest.dur), "30%", "30 of 100")
T.eq(rgb(chest.dur), theme("warn"), "in the warn colour")
T.eq(shown(back.dur), "10%", "5 of 50")
T.eq(rgb(back.dur), theme("bad"), "in the bad colour")
T.eq(shown(main.dur), "0%", "a broken weapon at 0%")
T.eq(rgb(main.dur), theme("bad"), "in the bad colour")
T.eq(shown(shirt.dur), nil, "an item that can't wear out shows none")
T.eq(Gear.DurabilityColour(51) .. Gear.DurabilityColour(50) .. Gear.DurabilityColour(21) .. Gear.DurabilityColour(20),
    "goodwarnwarnbad", "the thresholds: warn at half or less, bad at a fifth or less")

-- Missing enchant: a sign on enchantable slots only.
T.eq(shown(chest.mark), "!", "an unenchanted chest is marked")
T.eq(rgb(chest.mark), theme("bad"), "in the bad colour")
T.eq(shown(main.mark), "!", "an unenchanted two-hander is marked")
T.eq(shown(back.mark), nil, "an enchanted back isn't")
T.eq(shown(head.mark), nil, "the head never is (librams are reputation items)")
T.eq(shown(ring.mark) or shown(shirt.mark), nil, "nor a ring or the shirt")
T.eq(shown(off.mark), nil, "nor an off-hand item that is neither weapon nor shield")
T.eq(Gear.EnchantID("|Hitem:1:2564:::|h"), 2564, "the enchant is field 2 of the link")
T.eq(Gear.EnchantID("|Hitem:1::::|h"), 0, "an empty field is no enchant")
T.eq(Gear.EnchantID("|Hitem:1:0:::|h"), 0, "and 0 is none")

-- Nothing written on the game's frames; overlays are children of our own.
T.eq(T.fieldsWritten(C.frames, C.keys, hooked), "", "no field written on the game's frames")
T.check(head.frame:GetParent() == C.slots.CharacterHeadSlot, "each slot's marks sit on a frame of Fathom's in the slot")
T.eq(next(CharacterFrame.hooks), "OnShow", "the panel has only the core's loader hook")
T.eq(next(CharacterFrame.hooks, "OnShow"), nil, "and nothing else")

---------------------------------------------------------------------------
-- Changes: equipment, durability, the cache
---------------------------------------------------------------------------
C.equip(17, { id = 107, quality = 3, icon = "shield", level = 62, equipLoc = "INVTYPE_SHIELD", dur = { 100, 100 } })
T.eq(shown(off.ilvl), "62", "equipping a shield draws its item level")
T.eq(shown(off.mark), "!", "and marks it for a shield enchant")
C.equip(17, { id = 108, quality = 2, icon = "dagger", level = 61, equipLoc = "INVTYPE_WEAPON", enchant = 1900 })
T.eq(shown(off.mark), nil, "an enchanted off-hand weapon isn't marked")
C.equip(17, { id = 108, quality = 2, icon = "dagger", level = 61, equipLoc = "INVTYPE_WEAPON" })
T.eq(shown(off.mark), "!", "an off-hand weapon with no enchant is")
C.equip(5, nil)
T.eq(shown(chest.ilvl) or shown(chest.dur) or shown(chest.mark), nil, "taking the chest off clears its slot")

local ilvlReads = 0
local detailed = C_Item.GetDetailedItemLevelInfo
C_Item.GetDetailedItemLevelInfo = function(...)
    ilvlReads = ilvlReads + 1
    return detailed(...)
end
for _, b in ipairs(C.slots) do PaperDollItemSlotButton_Update(b) end
T.eq(ilvlReads, 0, "the game's slot updates (every bag change) redraw nothing while the links are the same")

W.equipment[1].dur = { 20, 80 }
T.fire("UPDATE_INVENTORY_DURABILITY")
T.eq(shown(head.dur), "25%", "durability follows UPDATE_INVENTORY_DURABILITY while the panel shows")
T.eq(rgb(head.dur), theme("warn"), "with its colour")
T.eq(ilvlReads, 0, "without reading item levels")
T.check(Gear.Listening(), "listening while the paper doll shows")

C.toggle("PaperDollFrame")
T.check(not CharacterFrame:IsShown(), "the panel closes")
T.check(not Gear.Listening(), "no events while it is closed")
W.equipment[1].dur = { 0, 80 }
T.fire("UPDATE_INVENTORY_DURABILITY")
T.eq(shown(head.dur), "25%", "durability isn't followed while closed")
C.toggle("PaperDollFrame")
T.check(Gear.Listening(), "listening again when it opens")
T.eq(shown(head.dur), "0%", "durability is read again as the panel opens, with no event")

-- The ranged slot: a stack of thrown weapons shows the game's count at
-- the bottom, so no item level there.
local ranged = rec("CharacterRangedSlot")
C.equip(18, { id = 110, quality = 2, icon = "bow", level = 57, equipLoc = "INVTYPE_RANGED", dur = { 50, 50 } })
T.eq(shown(ranged.ilvl), "57", "a bow in the ranged slot shows its item level")
T.eq(shown(ranged.mark), nil, "and no enchant mark (scopes are engineering items)")
C.equip(18, { id = 111, quality = 2, icon = "axe", level = 50, equipLoc = "INVTYPE_THROWN", count = 200 })
T.eq(shown(ranged.ilvl), nil, "a stack of thrown weapons leaves the bottom to the game's count")
W.equipment[18].count = 1
PaperDollItemSlotButton_Update(C.slots.CharacterRangedSlot)
T.eq(shown(ranged.ilvl), "50", "down to one, with the same link, its item level shows")

-- An item not yet cached: drawn when its data comes.
W.uncached[109] = true
C.equip(5, { id = 109, quality = 4, icon = "robe", level = 65, dur = { 100, 100 } })
T.eq(shown(chest.ilvl), nil, "an uncached item has no item level yet")
T.eq(shown(chest.dur), "100%", "its durability shows")
local _, waiting = Gear.Listening()
T.check(waiting, "GET_ITEM_INFO_RECEIVED is registered while it waits")
W.uncached[109] = nil
T.fire("GET_ITEM_INFO_RECEIVED", 109, true)
T.eq(shown(chest.ilvl), "65", "drawn when its data comes")
_, waiting = Gear.Listening()
T.check(not waiting, "and the event is unregistered again")

---------------------------------------------------------------------------
-- Settings: each mark on its own
---------------------------------------------------------------------------
local page = F.settingsPages.Gear
T.check(page ~= nil, "Gear has a settings page")
local db = host:GetDB()
db.itemLevel = false
page.onChange()
T.eq(shown(head.ilvl), nil, "item level off hides the numbers")
T.eq(shown(head.dur), "0%", "durability stays")
T.eq(shown(main.mark), "!", "and the enchant mark")
db.durability, db.enchant = false, false
page.onChange()
T.eq(shown(head.dur) or shown(main.mark), nil, "each of the others switches off too")
db.itemLevel, db.durability, db.enchant = true, true, true
page.onChange()
T.eq(shown(head.ilvl) .. shown(head.dur) .. shown(main.mark), "660%!", "and back on")

-- A theme change redraws the colours.
F.Themes.Set("neutral")
T.eq(rgb(main.dur), theme("bad"), "colours follow the theme")

---------------------------------------------------------------------------
-- Secret values show nothing
---------------------------------------------------------------------------
W.gearSecret = true
Gear.RefreshAll()
T.eq(shown(head.ilvl) or shown(head.dur) or shown(main.mark), nil, "a secret link shows nothing")
W.gearSecret = false
Gear.RefreshAll()
T.eq(shown(head.ilvl), "66", "readable again, it shows")

T.eq(T.fieldsWritten(C.frames, C.keys, hooked), "", "still no field written on the game's frames")

---------------------------------------------------------------------------
-- Switched on from settings while the panel is open
---------------------------------------------------------------------------
world(false)
C.toggle("PaperDollFrame")
T.eq(F.Modules.SetEnabled("Gear", true), "ready", "switching it on arms it")
C.toggle("PaperDollFrame")
C.toggle("PaperDollFrame")
T.eq(F.Modules.state.Gear.status, "loaded", "the next opening loads it")
loaded()
T.eq(shown(rec("CharacterChestSlot").mark), "!", "and draws the slots")

T.done("gear")
