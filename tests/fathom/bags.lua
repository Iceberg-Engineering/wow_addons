-- Bags (roadmap 3.7): one window for the backpack and bags, the game's item
-- buttons, search, item level and quality, selling junk, hiding the game's
-- bags and leaving the bags to Bagnon when it runs.
local T = dofile("tests/lib/wow.lua")
-- Every game frame this suite hides is checked against what its code calls
-- on its parent (tests/lib/parents.lua), before each reset and at the end.
T.auditHeld = true

-- The game's side: its container frames and bag functions. The functions
-- call each other as the game's do (ToggleAllBags opens bag by bag), so the
-- hooks are heard nested, outermost last.
local game
local function gameWorld()
    game = { open = false, calls = 0 }
    _G.GameTooltip = T.newObject("GameTooltip", "GameTooltip")
    _G.MerchantFrame = T.newObject("Frame", "MerchantFrame", UIParent)
    _G.ContainerFrameCombinedBags = T.newObject("Frame", "ContainerFrameCombinedBags", UIParent)
    for i = 1, 13 do T.newObject("Frame", "ContainerFrame" .. i, UIParent) end
    _G.OpenBackpack = function() game.calls = game.calls + 1 end
    _G.CloseBackpack = function() game.calls = game.calls + 1 end
    _G.OpenBag = function() game.calls = game.calls + 1 end
    _G.CloseBag = function() game.calls = game.calls + 1 end
    -- As the game's: bags already open stay as they are, and only the frame
    -- that opened them closes them.
    _G.OpenAllBags = function(frame)
        if game.open then return end
        game.opener = frame
        OpenBackpack()
        for i = 1, 4 do OpenBag(i) end
        game.open = true
    end
    _G.CloseAllBags = function(frame)
        if frame and frame ~= game.opener then return end
        game.opener = nil
        CloseBackpack()
        for i = 1, 4 do CloseBag(i) end
        game.open = false
    end
    _G.ToggleAllBags = function()
        if game.open then
            CloseAllBags()
        else
            OpenBackpack()
            for i = 1, 4 do OpenBag(i) end
            game.open = true
        end
    end
    _G.ToggleBackpack = function() if game.open then CloseBackpack() else OpenBackpack() end end
    _G.ToggleBag = function(id) if game.open then CloseBag(id) else OpenBag(id) end end
end

local function item(id, name, quality, extra)
    local it = { itemID = id, name = name, quality = quality, stackCount = 1, icon = 1000 + id, sellPrice = 0 }
    for k, v in pairs(extra or {}) do it[k == "count" and "stackCount" or k] = v end
    return it
end

-- A bag of size slots (W.bags[bag] in the mock).
local function bag(size, items)
    items = items or {}
    items.size = size
    return items
end

local function bagsWorld()
    T.world.bags = {
        [0] = bag(16, {
            [1] = item(6948, "Hearthstone", 1),
            [2] = item(2589, "Linen Cloth", 1, { count = 20, sellPrice = 13 }),
            [3] = item(3300, "Broken Fang", 0, { count = 3, sellPrice = 5 }),
            [4] = item(2488, "Gladius", 2, { level = 25, classID = 2, equipLoc = "INVTYPE_WEAPON", sellPrice = 100 }),
            [5] = item(4000, "Grey Keepsake", 0, { noValue = true }),
        }),
        [1] = bag(10, {
            [1] = item(5000, "New Ring", 3, { new = true, level = 30, classID = 4, equipLoc = "INVTYPE_FINGER" }),
            [2] = item(118, "Minor Healing Potion", 1, { cooldown = { 1000, 60, 1 }, count = 5 }),
            [3] = item(2589, "Linen Cloth", 1, { count = 7, locked = true }),
        }),
        [2] = { size = 0 },
        [3] = bag(12),
        [4] = { size = 0 },
        [5] = bag(8),
    }
end

gameWorld()
bagsWorld()
_G.Settings = {
    RegisterCanvasLayoutCategory = function(frame, name) return { frame = frame, name = name } end,
    RegisterAddOnCategory = function() end,
}
T.addon("Fathom_Options")
T.addon("Fathom_Bags")
local F = T.loadAddon("Fathom", { modulesOn = true })
T.login()
T.eq(F.Modules.state.Bags.status, "loaded", "module loaded")
T.check(F.Modules.byKey.Bags.optIn ~= nil, "opt-in: replacing the bags is the player's choice")
local ns = T.world.addons.Fathom_Bags.ns
local W = ns.Window
local win = W.Frame()
local db = ns.host:GetDB()
T.check(win ~= nil, "window made at load, out of combat")
T.check(not win:IsShown(), "closed until a bag key")
T.eq(ns.overlap, nil, "no other bag addon")
T.check(ns.IsHooked(), "the bag keys are hooked")

-- Layout: backpack 16, bag 1 10, bag 3 12, the reagent bag 8 on its own row.
T.eq(W.slots, 16 + 10 + 12 + 2 + 8, "every slot, the reagent bag starting a row")
local function pos(bag, slot)
    local b = W.Button(bag, slot)
    local p = b.points[1]
    return p[4], p[5]
end
local x, y = pos(0, 1)
T.check(x == 0 and y == 0, "backpack slot 1 top left")
x, y = pos(0, 11)
T.check(x == 0 and y == -41, "slot 11 starts row 2 (37 px slots, 4 px apart)")
x, y = pos(1, 1)
T.check(x == 6 * 41 and y == -41, "bag 1 follows the backpack")
x, y = pos(3, 12)
T.check(x == 7 * 41 and y == -3 * 41, "bag 3 after bag 1 (no empty bag slots)")
x, y = pos(5, 1)
T.check(x == 0 and y == -4 * 41, "reagent bag on a new row")
T.eq(W.Button(2, 1), nil, "no buttons for an empty bag slot")
T.eq(win.width, 10 * 37 + 9 * 4 + 20, "window as wide as ten slots")

-- The game's item buttons, in the pattern its click code expects.
local b1 = W.Button(0, 1)
T.eq(b1.kind, "ItemButton", "an item button")
T.eq(b1.template, "ContainerFrameItemButtonTemplate", "the game's container item button")
T.eq(b1:GetID(), 1, "button ID is the slot")
T.eq(b1:GetParent():GetID(), 0, "parent ID is the bag")
T.eq(W.Button(3, 2):GetParent():GetID(), 3, "one parent per bag")
T.eq(W.Button(3, 2):GetID(), 2, "slot 2")
-- Fathom writes no fields on them (the game's click code reads them): only
-- the mock's own bookkeeping is there.
local MOCK = { kind = 1, name = 1, parent = 1, shown = 1, scripts = 1, events = 1, attributes = 1, points = 1,
    children = 1, alpha = 1, width = 1, height = 1, hooks = 1, secretAspects = 1, template = 1, id = 1, level = 1 }
local extra = {}
for k in pairs(b1) do if not MOCK[k] and not T.containerItemOwn(b1, k) then extra[#extra + 1] = tostring(k) end end
T.eq(table.concat(extra, ","), "", "no fields written on the item buttons")

-- Opening: the game's bag keys, heard through hooks.
ToggleAllBags()
T.check(win:IsShown(), "the bag key opens it")
T.check(game.open, "and the game's own function still ran")
T.advance(0.1)
ToggleAllBags()
T.check(not win:IsShown(), "and closes it")
T.advance(0.1)
ToggleBackpack()
T.check(win:IsShown(), "the backpack key opens it")
T.advance(0.1)
ToggleBackpack()
T.check(not win:IsShown(), "and closes it")
T.advance(0.1)
ToggleBag(3)
T.check(win:IsShown(), "a bag button opens it")
T.advance(0.1)
ToggleBag(3)
T.check(not win:IsShown(), "and closes it")
T.advance(0.1)
ToggleBag(7)
T.check(not win:IsShown(), "bank bags are not this window's")
-- Closed with its own close button while the game thinks its bags are open:
-- the next press still opens.
game.open = false
T.advance(0.1)
ToggleAllBags()
T.check(win:IsShown() and game.open, "open")
win:Hide()
T.advance(0.1)
ToggleAllBags()
T.check(win:IsShown(), "after closing with the cross, the bag key opens it again")
win:Hide()
-- Closing Fathom's window closes the game's hidden bag windows with it, so
-- the game doesn't think its bags are still open (they were never visible,
-- so no game code runs).
ContainerFrame1:Show()
ContainerFrameCombinedBags:Show()
T.advance(0.1)
ToggleAllBags()
T.check(win:IsShown(), "open")
win.close:Click()
T.check(not win:IsShown(), "the close button closes it")
T.check(not ContainerFrame1:IsShown() and not ContainerFrameCombinedBags:IsShown(), "and the game's hidden bag windows")
-- A merchant opens the bags and closes them again, but leaves bags you
-- opened yourself open.
T.advance(0.1)
OpenAllBags(MerchantFrame)
T.check(win:IsShown(), "a merchant opens the bags")
T.advance(0.1)
CloseAllBags(MerchantFrame)
T.check(not win:IsShown(), "and closes them")
T.advance(0.1)
ToggleAllBags()
T.advance(0.1)
OpenAllBags(MerchantFrame)
T.advance(0.1)
CloseAllBags(MerchantFrame)
T.check(win:IsShown(), "bags you opened stay open when the merchant closes")
T.advance(0.1)
CloseAllBags()
T.check(not win:IsShown(), "closing all bags closes it")

-- Items: count, item level, quality, junk, new, cooldown, locked.
T.world.bags[1][1].new = true -- (closing the bags above cleared it)
T.advance(0.1)
ToggleAllBags()
local P = ns.Item.parts
local function part(bag, slot) return P[W.Button(bag, slot)] end
T.eq(part(0, 1).icon.texture, 1000 + 6948, "icon")
T.eq(part(0, 1).count.text, "", "no count for one")
T.eq(part(0, 2).count.text, "20", "stack count")
T.eq(part(0, 4).level.text, "25", "item level on a weapon")
T.eq(part(1, 1).level.text, "30", "and on a ring")
T.eq(part(0, 2).level.text, "", "none on cloth")
T.check(part(0, 4).border[1]:IsShown(), "quality border on an uncommon item")
T.eq(part(0, 4).border[1].color[2], 1, "in the uncommon colour")
T.check(not part(0, 2).border[1]:IsShown(), "none on a common item")
T.check(part(0, 3).junk:IsShown(), "coin on grey junk")
T.check(not part(0, 5).junk:IsShown(), "none on a grey item that doesn't sell")
T.check(not part(0, 2).junk:IsShown(), "none on other items")
T.check(part(1, 1).glow:IsShown(), "new items glow")
T.check(not part(0, 1).glow:IsShown(), "others don't")
-- Only Fathom's glow: the template's BattlepayItemTexture shows by default
-- (no hidden="true" in ContainerFrame.xml) and only the game's
-- UpdateNewItem, which Fathom never calls, or pointing at the slot hides
-- it, so every slot, empty ones too, glowed blue on opening.
for _, at in ipairs({ { 1, 1 }, { 0, 1 }, { 0, 7 } }) do
    local b = W.Button(at[1], at[2])
    T.check(b:IsVisible(), "slot " .. at[1] .. "," .. at[2] .. " shown")
    T.eq(T.containerItemGlows(b), "", "none of the game's glows on slot " .. at[1] .. "," .. at[2])
end
-- However the client lights them (shown again, faded in by flashAnim or
-- newitemglowAnim), they stay out of sight: the owner's /fstack had
-- `flash` shown on every slot.
local empty = W.Button(0, 7)
for _, key in ipairs({ "flash", "NewItemTexture", "BattlepayItemTexture" }) do
    T.secure(function()
        empty[key]:SetAlpha(1)
        empty[key]:Show()
    end)
    T.check(not empty[key]:IsShown(), key .. " hidden again after the game shows it")
    T.secure(function() empty[key]:SetShown(true) end)
    T.check(not empty[key]:IsShown(), key .. " hidden again after SetShown(true)")
end
T.eq(T.containerItemGlows(empty), "", "the empty slot stays dark")
T.check(part(1, 1).glow:IsShown(), "Fathom's own glow still on the new item")
T.eq(part(1, 2).cooldown.cooldown[2], 60, "item cooldown")
T.check(part(1, 3).icon.desaturated, "a locked item is greyed")
T.check(not part(0, 7).icon.texture, "empty slot")
-- Settings switch the extras off.
db.showItemLevel, db.showQuality, db.showJunk, db.showNew = false, false, false, false
W.Refresh()
T.eq(part(0, 4).level.text, "", "item level off")
T.check(not part(0, 4).border[1]:IsShown(), "borders off")
T.check(not part(0, 3).junk:IsShown(), "junk coin off")
T.check(not part(1, 1).glow:IsShown(), "glow off")
db.showItemLevel, db.showQuality, db.showJunk, db.showNew = true, true, true, true
-- Worn gear only: armour that isn't worn shows no item level.
T.world.bags[3][2] = item(7000, "Odd Trinket Box", 2, { level = 10, classID = 4, equipLoc = "" })
W.Refresh()
T.eq(part(3, 2).level.text, "", "no item level on armour that isn't worn")
-- Gear not in the item cache yet gets its item level when the data arrives.
T.world.bags[3][2] = item(7100, "Uncached Helm", 2, { level = 40, classID = 4, equipLoc = "INVTYPE_HEAD" })
T.world.uncached[7100] = true
W.Refresh()
T.eq(part(3, 2).level.text, "", "no item level while uncached")
T.world.uncached[7100] = nil
local realRefresh, redraws = W.Refresh, 0
W.Refresh = function(...) redraws = redraws + 1 return realRefresh(...) end
for _ = 1, 5 do T.fire("GET_ITEM_INFO_RECEIVED", 7100, true) end
T.eq(part(3, 2).level.text, "", "redrawn after a short wait")
T.eq(redraws, 0, "not straight away")
T.advance(0.2)
T.eq(redraws, 1, "once for a burst of five")
T.eq(part(3, 2).level.text, "40", "item level once the data arrived")
T.fire("GET_ITEM_INFO_RECEIVED", 7100, true)
T.advance(0.2)
T.eq(redraws, 2, "and once for the next")
W.Refresh = realRefresh
T.world.bags[3][2] = nil
W.Refresh()
-- An item lock changes one slot.
T.world.bags[0][2].locked = true
T.fire("ITEM_LOCK_CHANGED", 0, 2)
T.check(part(0, 2).icon.desaturated, "a lock redraws the slot")
T.world.bags[0][2].locked = nil
T.fire("ITEM_LOCK_CHANGED", 0, 2)
-- Closing clears "new", as the game does.
win:Hide()
T.check(not T.world.bags[1][1].new, "closing the bags clears new items")
-- Changes while closed wait for the next open.
T.world.bags[3][1] = item(2589, "Linen Cloth", 1, { count = 4 })
T.bagUpdate(3)
T.nextFrame()
T.check(W.IsDirty(), "nothing redrawn while closed")
T.world.bags[0][2].stackCount = 19
T.fire("ITEM_LOCK_CHANGED", 0, 2)
T.eq(part(0, 2).count.text, "20", "a lock change while closed waits too")
T.world.bags[0][2].stackCount = 20
T.advance(0.1)
ToggleAllBags()
T.eq(part(3, 1).count.text, "4", "redrawn on open")
-- A bag that changed size while closed is laid out on open, event or not.
win:Hide()
T.world.bags[2] = bag(4)
T.advance(0.1)
ToggleAllBags()
T.check(W.Button(2, 1) ~= nil and W.Button(2, 1):IsShown(), "laid out on open")
T.world.bags[2] = { size = 0 }
T.bagUpdate(2)
T.nextFrame()
T.check(not W.Button(2, 1):IsShown(), "and again when it goes")

-- Money and free slots.
T.world.money = 123456
T.fire("PLAYER_MONEY")
local footer = {}
for _, child in ipairs(win.children) do if child.kind == "FontString" then footer[#footer + 1] = child.text end end
local footerText = table.concat(footer, " ")
T.check(footerText:find("12g 34s 56c", 1, true), "money: " .. footerText)
T.eq(W.free, 16 - 5 + 10 - 3 + 12 - 1 + 8, "free slots")
T.check(footerText:find(W.free .. " free", 1, true), "free slots shown: " .. footerText)

-- Search: name match, any case, dims the rest.
T.eq(W.SetSearch("CLOTH"), 3, "three stacks of cloth")
T.eq(W.Button(0, 2).alpha, 1, "a match stays bright")
T.eq(W.Button(1, 3).alpha, 1, "every match")
T.eq(W.Button(0, 1).alpha, 0.25, "others dim")
T.eq(W.Button(0, 9).alpha, 0.25, "empty slots dim")
T.eq(W.SetSearch("heal"), 1, "part of a name")
T.eq(W.Button(1, 2).alpha, 1, "the potion")
T.eq(W.SetSearch("zzz"), 0, "nothing")
local okFind, found = pcall(W.SetSearch, "(broken")
T.check(okFind and found == 0, "search text is plain text, not a pattern: " .. tostring(found))
T.eq(W.SetSearch("[%a"), 0, "brackets and percent signs too")
W.SetSearch("")
T.eq(W.Button(0, 1).alpha, 1, "an empty search shows everything")
-- A new item drawn while a search is on is dimmed or not straight away.
W.SetSearch("fang")
W.Refresh()
T.eq(W.Button(0, 3).alpha, 1, "search kept through a redraw")
T.eq(W.Button(0, 2).alpha, 0.25, "and still dims the rest")
W.SetSearch("")

-- Position: dragged and kept.
win.points = { { "TOPLEFT", UIParent, "TOPLEFT", 100, -50 } }
win.scripts.OnDragStop(win)
T.eq(db.point[1], "TOPLEFT", "position saved")
T.eq(db.point[3], 100, "with its offset")
win:Hide()
win:Show()
T.eq(win.points[1][4], 100, "and put back on open")
W.ResetPosition()
T.eq(db.point, nil, "reset")
T.eq(win.points[1][1], "BOTTOMRIGHT", "back at the bottom right")
-- A saved position that isn't one (R2.5) gives the default place.
for _, bad in ipairs({ { "NOWHERE", "TOPLEFT", 1, 2 }, { "TOPLEFT", "SIDEWAYS", 1, 2 }, { "TOPLEFT", "TOPLEFT", "x", 0 },
    { "TOPLEFT", "TOPLEFT", 1, math.huge } }) do
    db.point = bad
    win:Hide()
    win:Show()
    T.eq(win.points[1][1], "BOTTOMRIGHT", "a bad saved position gives the bottom right")
end
db.point = { "TOPLEFT", "TOPLEFT", 100, -50, 1 }
win:Hide()
win:Show()
T.eq(win.points[1][4], 100, "a good one is still used")
W.ResetPosition()
-- The whole saved shape, { point, relPoint, x, y, scale }, comes from a drag.
win.points = { { "BOTTOMLEFT", UIParent, "TOPRIGHT", 30, 40 } }
win.scripts.OnDragStop(win)
T.eq(db.point[1], "BOTTOMLEFT", "a drag saves the point")
T.eq(db.point[2], "TOPRIGHT", "and the point it is anchored to")
T.eq(db.point[3], 30, "and x")
T.eq(db.point[4], 40, "and y")
T.eq(db.point[5], win:GetScale(), "and the window's scale")
T.eq(db.charsPoint, nil, "not the All characters window's place")
T.eq(db.bankPoint, nil, "nor the bank window's")
-- A position saved before the scale was kept (four values) still loads.
db.point = { "TOPLEFT", "TOPLEFT", 100, -50 }
win:Hide()
win:Show()
T.check(win.points[1][1] == "TOPLEFT" and win.points[1][4] == 100 and win.points[1][5] == -50,
    "an old four-value position still loads")
-- (And one with no anchor-to point: it anchors to itself.)
db.point = { "TOPRIGHT", nil, -20, -30, 1 }
win:Hide()
win:Show()
T.check(win.points[1][1] == "TOPRIGHT" and win.points[1][3] == "TOPRIGHT" and win.points[1][4] == -20,
    "a position with no relPoint loads")
-- A scale out of range is passed over for 1 (hand-edited).
db.point = { "TOPLEFT", "TOPLEFT", 100, -50, 9 }
win:Hide()
win:Show()
T.eq(win.points[1][4], 100, "a scale out of range is taken as 1")
-- "Put the window back" clears it and puts the open window at its default place.
local putBackBags
for _, e in ipairs(F.settingsPages.Bags.options) do
    if e.label == "Put the window back" then putBackBags = e end
end
T.check(putBackBags and putBackBags.type == "button" and type(putBackBags.onClick) == "function",
    "the Bags settings have \"Put the window back\"")
if putBackBags then
    db.point = { "TOPLEFT", "TOPLEFT", 100, -50, 1 }
    win:Hide()
    win:Show()
    T.eq(win.points[1][1], "TOPLEFT", "(moved off its default)")
    putBackBags.onClick()
    T.eq(db.point, nil, "clicking it clears the saved position")
    T.eq(win.points[1][1], "BOTTOMRIGHT", "and the open window goes to the bottom right at once")
end

-- Selling junk.
local function printed() return T.world.printed[#T.world.printed] or "" end
T.check(not ns.Junk.Sell(false), "no merchant, no selling")
T.check(printed():find("Talk to a merchant to sell junk.", 1, true), "says why: " .. printed())
T.enterCombat()
T.merchant(true)
T.check(not ns.Junk.Sell(false), "in combat: refused")
T.check(printed():find("You can't sell junk in combat.", 1, true), "says why: " .. printed())
T.eq(#T.world.used, 0, "nothing used in combat")
T.leaveCombat()
local sellButton
for _, child in ipairs(win.children) do
    if child.label and child.label.text == "Sell junk" then sellButton = child end
end
T.check(sellButton and sellButton:IsShown(), "Sell junk shows at a merchant")
sellButton.scripts.OnClick(sellButton)
T.eq(table.concat(T.world.used, ","), "0:3", "only the grey item that sells")
T.eq(T.world.money, 123456 + 15, "sold for its price")
T.check(printed():find("Sold 1 junk item for 15c.", 1, true), "says how much: " .. printed())
T.check(not ns.Junk.Sell(false), "nothing left")
T.check(printed():find("You have no junk to sell.", 1, true), "says so")
-- Throttled: four at a time.
for slot = 9, 14 do T.world.bags[0][slot] = item(3300 + slot, "Scrap " .. slot, 0, { sellPrice = 100 }) end
T.world.used = {}
T.check(ns.Junk.Sell(false), "selling six")
T.eq(#T.world.used, 4, "four at once")
T.check(ns.Junk.IsSelling(), "still selling")
T.advance(ns.Junk.TICK)
T.eq(#T.world.used, 6, "the rest on the next step")
T.check(not ns.Junk.IsSelling(), "done")
T.check(printed():find("Sold 6 junk items for 6s 0c.", 1, true), "says how much: " .. printed())
-- An item that changed in its slot between steps is left alone.
for slot = 9, 14 do T.world.bags[0][slot] = item(3300 + slot, "Scrap " .. slot, 0, { sellPrice = 100 }) end
T.world.used = {}
ns.Junk.Sell(false)
T.world.bags[0][13] = item(5100, "Green Blade", 2, { sellPrice = 500 })
T.advance(ns.Junk.TICK)
T.eq(table.concat(T.world.used, ","), "0:9,0:10,0:11,0:12,0:14", "a green item swapped into a queued slot is not sold")
T.world.bags[0][13] = nil
-- A locked grey item (being moved) is not sold.
T.world.bags[0][9] = item(3309, "Scrap", 0, { sellPrice = 1, locked = true })
T.world.used = {}
T.check(not ns.Junk.Sell(false), "nothing to sell")
T.eq(#T.world.used, 0, "a locked grey item is left alone")
T.world.bags[0][9] = nil
-- Combat stops it part way.
for slot = 9, 14 do T.world.bags[0][slot] = item(3300 + slot, "Scrap " .. slot, 0, { sellPrice = 100 }) end
T.world.used = {}
ns.Junk.Sell(false)
T.enterCombat()
T.advance(1)
T.eq(#T.world.used, 4, "nothing sold once combat started")
T.eq(#T.world.secureCalls, 0, "no protected calls in combat")
T.check(not ns.Junk.IsSelling(), "stopped")
local lines = table.concat(T.world.printed, "\n", #T.world.printed - 1)
T.check(lines:find("Sold 4 junk items", 1, true) and lines:find("because combat started", 1, true), "says so: " .. lines)
T.leaveCombat()
-- The merchant closing stops it too.
for slot = 9, 14 do T.world.bags[0][slot] = item(3300 + slot, "Scrap " .. slot, 0, { sellPrice = 100 }) end
T.world.used = {}
ns.Junk.Sell(false)
T.merchant(false)
T.advance(1)
T.eq(#T.world.used, 4, "only what sold before the merchant closed")
T.check(table.concat(T.world.printed, "\n"):find("because the merchant closed", 1, true), "says so")
T.check(not sellButton:IsShown(), "Sell junk gone with the merchant")
-- Automatic selling, when switched on.
T.world.bags[0][13], T.world.bags[0][14] = nil, nil
T.world.bags[0][9] = item(3309, "Scrap", 0, { sellPrice = 1 })
T.world.used = {}
T.merchant(true)
T.eq(#T.world.used, 0, "off by default")
T.merchant(false)
db.autoSellJunk = true
T.merchant(true)
T.eq(table.concat(T.world.used, ","), "0:9", "sold when the merchant opens")
T.merchant(false)
db.autoSellJunk = false

-- Hiding the game's bags: under a hidden parent while Fathom's are picked.
local hiddenParent = ContainerFrameCombinedBags:GetParent()
T.check(hiddenParent ~= UIParent and not hiddenParent:IsShown(), "the game's combined bag is hidden")
T.eq(ContainerFrame13:GetParent(), hiddenParent, "and its single bags")
T.eq(ns.Which(), "fathom", "Fathom's bags")
local page = F.settingsPages.Bags
local whichEntry
for _, e in ipairs(page.options) do if e.type == "dropdown" and e.label == "Bags shown" then whichEntry = e end end
T.eq(whichEntry.choices, F.Which.CHOICES, "the four choices every frame has")
T.check(whichEntry.tip:find("With Neither, the bag keys open nothing.", 1, true), "the tip says what Neither does")
for _, e in ipairs(page.options) do
    T.check(not (e.text or ""):find("is running", 1, true), "no note about another bag addon")
end
local before = #T.world.printed
whichEntry.set("game")
T.eq(ContainerFrameCombinedBags:GetParent(), UIParent, "the game's bags back at once")
T.eq(ContainerFrame1:GetParent(), UIParent, "all of them")
T.eq(#T.world.printed, before, "no reload needed, so no reload note")
T.check(not win:IsShown(), "Fathom's window closed")
T.advance(0.1)
ToggleAllBags()
T.check(not win:IsShown(), "the bag key opens the game's bags only")
T.enterCombat()
whichEntry.set("fathom")
T.eq(ContainerFrameCombinedBags:GetParent(), UIParent, "not moved in combat")
T.leaveCombat()
T.eq(ContainerFrameCombinedBags:GetParent(), hiddenParent, "hidden when combat ends")
-- The game moves its bag windows itself (ReparentContainerFrames, for a
-- full-screen frame): the core's SetParent guard (R2.10) hides them again,
-- after combat, and the game's pick is where they go back.
local fullscreen = CreateFrame("Frame", nil, UIParent)
T.enterCombat()
T.secure(function() ContainerFrame1:SetParent(fullscreen) end)
T.eq(ContainerFrame1:GetParent(), fullscreen, "the game's move stands in combat")
T.leaveCombat()
T.eq(ContainerFrame1:GetParent(), hiddenParent, "hidden again once combat ends")
whichEntry.set("game")
T.eq(ContainerFrame1:GetParent(), fullscreen, "the game's pick is where it goes back")
T.secure(function() ContainerFrame1:SetParent(UIParent) end)
whichEntry.set("fathom")
T.eq(ContainerFrame1:GetParent(), hiddenParent, "hidden again")
T.advance(0.1)
ToggleAllBags()
T.check(win:IsShown(), "Fathom's opens again")
-- Both: one key opens Fathom's window and the game's bags together.
win:Hide()
game.open = false
whichEntry.set("both")
T.eq(ns.Which(), "both", "both")
T.eq(ContainerFrameCombinedBags:GetParent(), UIParent, "the game's bags shown")
T.check(not table.concat(T.world.printed, "\n"):find("reload", 1, true), "no reload note")
T.advance(0.1)
ToggleAllBags()
T.check(win:IsShown() and game.open, "one key opens both")
T.eq(win.points[1][4], -W.BESIDE_GAME, "Fathom's window starts clear of the game's bags")
T.advance(0.1)
ToggleAllBags()
T.check(not win:IsShown() and not game.open, "and closes both")
-- Neither: the game's hidden, and the keys never open Fathom's.
whichEntry.set("none")
T.eq(ns.Which(), "none", "neither")
T.eq(ContainerFrameCombinedBags:GetParent(), hiddenParent, "the game's bags hidden")
T.advance(0.1)
ToggleAllBags()
T.check(not win:IsShown(), "the bag key opens nothing")
T.advance(0.1)
ToggleBackpack()
T.check(not win:IsShown(), "nor the backpack key")
whichEntry.set("fathom")
T.advance(0.1)
ToggleAllBags()
T.check(win:IsShown(), "Fathom's again")
T.eq(win.points[1][4], -60, "at the bottom right again")

-- A bag that grows in combat is laid out after combat; the window still
-- opens and draws in combat.
win:Hide()
T.enterCombat()
T.world.bags[4] = bag(6, { [1] = item(2589, "Linen Cloth", 1, { count = 2 }) })
T.fire("BAG_CONTAINER_UPDATE")
T.bagUpdate(4)
T.nextFrame()
T.eq(W.Button(4, 1), nil, "no buttons made in combat")
T.advance(0.1)
ToggleAllBags()
T.check(win:IsShown(), "opens in combat")
T.eq(part(0, 2).count.text, "20", "and draws")
T.world.bags[0][2].stackCount = 21
T.world.bags[4].size = 7
T.bagUpdate(0, 4)
T.nextFrame()
T.eq(part(0, 2).count.text, "21", "items still redraw in combat while a bag waits for its layout")
T.world.bags[4].size = 6
T.leaveCombat()
T.check(W.Button(4, 1) ~= nil and W.Button(4, 1):IsShown(), "made when combat ends")
T.eq(P[W.Button(4, 1)].count.text, "2", "and drawn")
-- A bag taken away hides its slots (after combat).
T.world.bags[4] = { size = 0 }
T.bagUpdate(4)
T.nextFrame()
T.check(not W.Button(4, 1):IsShown(), "slots of a removed bag hide")
T.eq(#T.world.secureCalls, 0, "no protected calls in combat")

-- A larger text size: the rows that hold text grow, and the window with them.
local heightBefore = win.height
local realScale = F.Kit.textScale
F.Kit.textScale = function() return 1.3 end
F.bus.Fire("SIZES_CHANGED", 1)
T.check(win.height > heightBefore, ("taller with larger text (%d to %d)"):format(heightBefore, win.height))
F.Kit.textScale = realScale
F.bus.Fire("SIZES_CHANGED", 1)
T.eq(win.height, heightBefore, "and back")

-- Settings: a layout change applies at once.
db.columns = 8
page.onChange(ns.host, "columns", 8)
x, y = pos(0, 9)
T.check(x == 0 and y == -41, "eight per row")
db.columns = 10
page.onChange(ns.host, "columns", 10)
-- The page renders in the settings window: a choice, three tabs.
local function findText(frame, words)
    for _, child in ipairs(frame.children) do
        if child.text == words then return child end
        local found = findText(child, words)
        if found then return found end
    end
end
F.OpenOptions("Bags")
local optionsWin = _G.FathomOptionsWindow
T.check(optionsWin and optionsWin:IsShown(), "settings window open on Bags")
for _, words in ipairs({ "Bags shown", "Window", "Items", "Selling", "Slots per row", "Sell junk when a merchant opens" }) do
    T.check(findText(optionsWin, words) ~= nil, "settings show: " .. words)
end
optionsWin:Hide()

-- Secret-safe: item data that came back secret is drawn without logic on it.
T.eq(part(1, 2).cooldown.cooldown[2], 60, "the potion's cooldown shows")
local clearedBefore = part(1, 2).cooldown.cleared or 0
T.world.bagsSecret, T.world.cooldownsSecret = true, true
local ok, err = pcall(W.Refresh)
T.check(ok, "secret item data draws: " .. tostring(err))
T.eq(part(0, 2).count.text, "", "no count from a secret")
T.check(not part(0, 4).border[1]:IsShown(), "no border from a secret quality")
T.eq(#ns.Junk.List(), 0, "secret items are never sold")
T.eq(W.SetSearch("cloth"), 0, "nor matched")
W.SetSearch("")
ok, err = pcall(W.UpdateCooldowns)
T.check(ok, "a secret cooldown the client refuses doesn't error: " .. tostring(err))
T.eq(part(1, 2).cooldown.cooldown, nil, "and its swipe is cleared, not left stale")
T.check((part(1, 2).cooldown.cleared or 0) > clearedBefore, "through Clear")
T.eq(ns.plain(T.Secret.new(3)), nil, "a secret value reads as nothing")
T.eq(ns.plain(3), 3, "a plain one as itself")
T.check(not ns.Item.IsJunk({ quality = 0, hasNoValue = T.Secret.new(false) }), "junk only when its price flag is readable")
T.check(ns.Item.IsJunk({ quality = 0, hasNoValue = false }), "and readable junk is junk")
T.world.bagsSecret, T.world.cooldownsSecret = false, false

---------------------------------------------------------------------------
-- Bagnon running: the bag keys and the game's bags are left to it.
---------------------------------------------------------------------------
T.reset()
gameWorld()
bagsWorld()
T.world.addons.Bagnon = {}
T.world.loaded.Bagnon = true
T.addon("Fathom_Bags")
F = T.loadAddon("Fathom", { modulesOn = true })
T.login()
ns = T.world.addons.Fathom_Bags.ns
T.eq(ns.overlap, "Bagnon", "Bagnon found")
T.check(not ns.IsHooked(), "bag keys not hooked")
ToggleAllBags()
T.check(not ns.Window.IsShown(), "the bag key leaves Fathom's window shut")
T.eq(ContainerFrameCombinedBags:GetParent(), UIParent, "the game's bags left alone")
T.eq(ns.Window.Button(0, 1), nil, "no item buttons made while Bagnon runs")
-- The page's texts, joined.
local function pageText()
    local out = {}
    for _, e in ipairs(F.settingsPages.Bags.options) do
        if e.type == "text" then out[#out + 1] = e.text end
    end
    return table.concat(out, " ")
end
local note = pageText()
T.check(note:find("Bagnon is running, so Fathom leaves the bag keys and the game's bags to it.", 1, true), "the settings page says so: " .. note)

-- Bagnon that loads after Fathom is found at login, and the game's bags go back.
T.reset()
gameWorld()
bagsWorld()
T.addon("Fathom_Bags")
F = T.loadAddon("Fathom", { modulesOn = true })
ns = T.world.addons.Fathom_Bags.ns
T.check(ContainerFrameCombinedBags:GetParent() ~= UIParent, "hidden at load")
T.world.addons.AdiBags = {}
T.world.loaded.AdiBags = true
T.login()
T.eq(ns.overlap, "AdiBags", "found at login")
T.check(not ns.IsHooked(), "not hooked")
T.eq(ContainerFrameCombinedBags:GetParent(), UIParent, "the game's bags back")
T.check(pageText():find("AdiBags is running", 1, true), "named on the page")

-- Baganator is one of the bag addons too.
T.reset()
gameWorld()
bagsWorld()
T.world.addons.Baganator = {}
T.world.loaded.Baganator = true
T.addon("Fathom_Bags")
F = T.loadAddon("Fathom", { modulesOn = true })
T.login()
ns = T.world.addons.Fathom_Bags.ns
T.eq(ns.overlap, "Baganator", "Baganator found")
T.check(not ns.IsHooked(), "not hooked")

-- The game's bags picked: no item buttons are made until Fathom's are.
T.reset()
gameWorld()
bagsWorld()
T.world.sv.FathomDB = { global = { Bags = { enabled = false, hideGame = false } } }
T.addon("Fathom_Bags")
F = T.loadAddon("Fathom", { modulesOn = true })
T.login()
ns = T.world.addons.Fathom_Bags.ns
T.eq(ns.Which(), "game", "the game's bags")
T.eq(ns.Window.Button(0, 1), nil, "no item buttons for the game's bags")
T.eq(ContainerFrameCombinedBags:GetParent(), UIParent, "the game's bags shown")
for _, e in ipairs(F.settingsPages.Bags.options) do
    if e.type == "dropdown" and e.label == "Bags shown" then e.set("none") end
end
T.eq(ns.Window.Button(0, 1), nil, "nor with Neither")
for _, e in ipairs(F.settingsPages.Bags.options) do
    if e.type == "dropdown" and e.label == "Bags shown" then e.set("fathom") end
end
T.check(ns.Window.Button(0, 1) ~= nil, "made once Fathom's are picked")

-- Loaded in combat: the window opens at once; its slots come when combat ends.
T.reset()
gameWorld()
bagsWorld()
T.addon("Fathom_Bags")
T.enterCombat()
F = T.loadAddon("Fathom", { modulesOn = true })
T.login()
ns = T.world.addons.Fathom_Bags.ns
T.check(ns.Window.Frame() ~= nil, "the window is made in combat")
T.eq(ns.Window.Button(0, 1), nil, "its item buttons wait")
ToggleAllBags()
T.check(ns.Window.IsShown(), "and it opens in combat")
T.eq(#T.world.secureCalls, 0, "no protected calls in combat")
T.leaveCombat()
T.check(ns.Window.Button(0, 1) ~= nil and ns.Window.Button(0, 1):IsShown(), "slots laid out when combat ends")
T.eq(ns.Item.parts[ns.Window.Button(0, 2)].count.text, "20", "and drawn")

-- Without the reagent bag (older clients): five bags.
T.reset()
gameWorld()
bagsWorld()
Enum.BagIndex.ReagentBag = nil
T.addon("Fathom_Bags")
T.loadAddon("Fathom", { modulesOn = true })
T.login()
ns = T.world.addons.Fathom_Bags.ns
T.eq(ns.Window.slots, 16 + 10 + 12, "no reagent bag")

T.done("bags")
