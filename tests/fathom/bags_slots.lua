-- Bags: the bag slots row. A square bag icon in the bag window's search
-- row, between the search box and Sort, shows or hides a row of the
-- equipped bags under the search box, so a bag can be swapped: an item on
-- the cursor goes into the slot clicked or dropped on, a click or drag
-- with none picks the bag up. Shown or not is kept for the session only.
local T = dofile("tests/lib/wow.lua")
T.auditHeld = true

local function gameWorld()
    _G.GameTooltip = T.installTooltip()
    -- The bag tooltip (the game's C method), recorded.
    GameTooltip.SetInventoryItem = function(self, unit, inv)
        self.lines = { "inventory " .. tostring(unit) .. " " .. tostring(inv) }
    end
    GameTooltip.Show = function(self) self.shown = true end
    T.widgetMethods(GameTooltip)
    _G.MerchantFrame = T.newObject("Frame", "MerchantFrame", UIParent)
    _G.ContainerFrameCombinedBags = T.newObject("Frame", "ContainerFrameCombinedBags", UIParent)
    for i = 1, 13 do T.newObject("Frame", "ContainerFrame" .. i, UIParent) end
    for _, name in ipairs({ "OpenBackpack", "CloseBackpack", "OpenBag", "CloseBag", "OpenAllBags", "CloseAllBags",
        "ToggleAllBags", "ToggleBackpack", "ToggleBag" }) do
        _G[name] = function() end
    end
end

-- The bag API the slots use: inventory slot = bag + 30, as the client's
-- CONTAINER_BAG_OFFSET. Bags 1, 3 and the reagent bag (5) are worn; 2 and 4
-- are empty bag slots. Every call is recorded in G.calls.
local G
local function bagAPI()
    G = { cursor = false, calls = {}, locked = {},
        worn = { [31] = 5001, [33] = 5003, [35] = 5005 } }
    local function call(what) G.calls[#G.calls + 1] = what end
    C_Container.ContainerIDToInventoryID = function(bag) return bag + 30 end
    _G.ContainerIDToInventoryID = nil
    _G.CursorHasItem = function() return G.cursor end
    _G.PutItemInBag = function(inv)
        call("PutItemInBag(" .. tostring(inv) .. ")")
        G.cursor = false
    end
    _G.PutItemInBackpack = function()
        call("PutItemInBackpack")
        G.cursor = false
    end
    _G.PickupBagFromSlot = function(inv)
        call("PickupBagFromSlot(" .. tostring(inv) .. ")")
        G.cursor = true
    end
    _G.GetInventoryItemTexture = function(unit, inv)
        if unit ~= "player" then return nil end
        return G.worn[inv]
    end
    _G.IsInventoryItemLocked = function(inv) return G.locked[inv] == true end
end
local function calls()
    local s = table.concat(G.calls, ",")
    G.calls = {}
    T.advance(0.1) -- (the next action is another frame: one put per slot per frame)
    return s
end

local function bag(size) return { size = size } end
local function bagsWorld()
    T.world.bags = { [0] = bag(16), [1] = bag(10), [2] = { size = 0 }, [3] = bag(12), [4] = { size = 0 }, [5] = bag(8) }
end

local function load()
    gameWorld()
    bagsWorld()
    _G.Settings = {
        RegisterCanvasLayoutCategory = function(frame, name) return { frame = frame, name = name } end,
        RegisterAddOnCategory = function() end,
    }
    T.addon("Fathom_Bags")
    local F = T.loadAddon("Fathom", { modulesOn = true })
    bagAPI()
    T.login()
    return F, T.world.addons.Fathom_Bags.ns
end

local _, ns = load()
local W = ns.Window
local win = W.Frame()
local db = ns.host:GetDB()
-- The saved settings' keys now (the row adds none).
local function keys(t)
    local out = {}
    for k in pairs(t) do out[#out + 1] = tostring(k) end
    table.sort(out)
    return table.concat(out, ",")
end
local dbKeys = keys(db)
-- Every key path in the account and character saved variables (values
-- aside): the row adds none anywhere.
local function paths(t, prefix, out, seen)
    out, seen = out or {}, seen or {}
    if type(t) ~= "table" or seen[t] then return out end
    seen[t] = true
    for k, v in pairs(t) do
        local p = (prefix or "") .. "/" .. tostring(k)
        out[#out + 1] = p
        paths(v, p, out, seen)
    end
    return out
end
local function svPaths()
    local out = {}
    for _, name in ipairs({ "FathomDB", "FathomCharDB" }) do
        out[#out + 1] = name .. "=" .. type(_G[name])
        for _, p in ipairs(paths(_G[name], name)) do out[#out + 1] = p end
    end
    table.sort(out)
    return table.concat(out, "\n")
end
local svKeys0 = svPaths()

-- Watch the game's frames for fields Fathom writes on them (the design
-- forbids it): checked at the end of this part.
local GAME = { GameTooltip, UIParent, MerchantFrame, ContainerFrameCombinedBags }
for i = 1, 13 do GAME[#GAME + 1] = _G["ContainerFrame" .. i] end
local gameFields = T.rememberFields(GAME)

---------------------------------------------------------------------------
-- 1. The button: a square icon in the search row, between the search box
-- and Sort (not in the title bar), with a tooltip that says what a click
-- does.
---------------------------------------------------------------------------
local Kit = ns.host:Kit()
local BACKPACK = "Interface\\Buttons\\Button-Backpack-Up"
local toggle = W.BagSlotToggle()
T.check(toggle ~= nil, "a bag slots button")
T.eq(toggle:GetParent(), win, "on the bag window")

-- A frame's anchors, each as point, relative frame, relative point, x, y
-- (the short forms of SetPoint filled in as the client does).
local function anchors(f)
    local out = {}
    for _, p in ipairs(f.points) do
        local rel, relPt, x, y
        if p[2] == nil or type(p[2]) == "number" then
            rel, relPt, x, y = f:GetParent(), p[1], p[2], p[3]
        elseif type(p[3]) == "string" then
            rel, relPt, x, y = p[2], p[3], p[4], p[5]
        else
            rel, relPt, x, y = p[2], p[1], p[3], p[4]
        end
        out[#out + 1] = { point = p[1], rel = rel, relPoint = relPt, x = x or 0, y = y or 0 }
    end
    return out
end
-- A frame's right and left edges and its top, in the window's own
-- coordinates: x from the window's right edge, y from its top (both
-- negative inwards). Follows anchors to other frames.
local function box(f)
    local a
    for _, q in ipairs(anchors(f)) do
        if q.point:find("RIGHT") then a = q break end
    end
    a = a or anchors(f)[1]
    assert(a, "no anchor")
    local relX, relY
    if a.rel == win then
        relX = a.relPoint:find("RIGHT") and 0 or a.relPoint:find("LEFT") and -win.width or -win.width / 2
        relY = a.relPoint:find("TOP") and 0 or a.relPoint:find("BOTTOM") and -win.height or -win.height / 2
    else
        local r = box(a.rel)
        relX = a.relPoint:find("RIGHT") and r.right or a.relPoint:find("LEFT") and r.left or (r.left + r.right) / 2
        relY = a.relPoint:find("TOP") and r.top or a.relPoint:find("BOTTOM") and r.top - r.height
            or r.top - r.height / 2
    end
    local w, h = f:GetWidth() or 0, f.height or 0
    local right
    if a.point:find("RIGHT") then right = relX + a.x
    elseif a.point:find("LEFT") then right = relX + a.x + w
    else right = relX + a.x + w / 2 end
    local top
    if a.point:find("TOP") then top = relY + a.y
    elseif a.point:find("BOTTOM") then top = relY + a.y + h
    else top = relY + a.y + h / 2 end
    return { right = right, left = right - w, top = top, height = h }
end
local function searchBox()
    for _, child in ipairs(win.children) do
        if child.kind == "EditBox" then return child end
    end
end
-- The toggle's icon, fill and border textures.
local function parts(b)
    local icon, fill, edges = nil, nil, {}
    for _, t in ipairs(b.children or {}) do
        if t.kind == "Texture" then
            if t.texture == BACKPACK then icon = t
            elseif t.layer == "BACKGROUND" then fill = t
            elseif t.layer == "BORDER" then edges[#edges + 1] = t end
        end
    end
    return icon, fill, edges
end
local function same(col, token)
    local r, g, b = Kit.color(token)
    return type(col) == "table" and math.abs(col[1] - r) < 1e-6 and math.abs(col[2] - g) < 1e-6
        and math.abs(col[3] - b) < 1e-6
end
local function borderIs(b, token)
    local _, _, edges = parts(b)
    if #edges ~= 4 then return false end
    for _, e in ipairs(edges) do if not same(e.color, token) then return false end end
    return true
end
local function fillIs(b, token)
    local _, fill = parts(b)
    return fill ~= nil and same(fill.color, token)
end

win:Show()
local search, sortB = searchBox(), W.SortButton()
T.check(search ~= nil and sortB ~= nil and sortB:IsShown(), "the window has a search box and a Sort button")
-- Not in the title bar: nothing ties it to the close button, and it is
-- no text button.
for i, a in ipairs(anchors(toggle)) do
    T.check(a.rel ~= win.close, "anchor " .. i .. " is not on the close button")
end
T.check(not (toggle.label and toggle.label.text == "Bag slots"), "no \"Bag slots\" text in the title bar")
-- And no old text button left anywhere on the window beside the icon:
-- no "Bag slots" text, and no button tied to the close button.
T.check(win.close ~= nil, "(the window has a close button)")
local function walk(f, visit, seen)
    seen = seen or {}
    if seen[f] then return end
    seen[f] = true
    visit(f)
    for _, c in ipairs(f.children or {}) do walk(c, visit, seen) end
end
local bagSlotsText, onClose = {}, {}
walk(win, function(f)
    if f.kind == "FontString" and f.text == "Bag slots" then bagSlotsText[#bagSlotsText + 1] = f end
    if f.kind == "Button" and f ~= win.close then
        for _, a in ipairs(anchors(f)) do
            if a.rel == win.close then onClose[#onClose + 1] = f break end
        end
    end
end)
T.eq(#bagSlotsText, 0, "no \"Bag slots\" text anywhere on the bag window")
T.eq(#onClose, 0, "no button on the bag window anchored to its close button")
-- Square, as tall as Sort and level with it.
local tb, sb, qb = box(toggle), box(sortB), nil
T.eq(toggle:GetWidth(), Kit.px(24), "as wide as Kit.px(24)")
T.eq(toggle.height, Kit.px(24), "as tall as Kit.px(24)")
T.eq(toggle.height, sortB.height, "as tall as Sort")
T.eq(tb.top, sb.top, "at Sort's top")
-- Between the search box and Sort, 6 px from each.
local PADX = -sb.right -- (Sort sits PAD from the window's right edge)
T.check(PADX > 0, "Sort is inset from the window's right edge")
T.eq(tb.right, -(PADX + sortB:GetWidth() + 6), "its right edge 6 px left of Sort")
T.check(tb.right < sb.left, "Sort is right of the icon")
qb = box(search)
-- Left of the icon, 6 px away, the All characters icon (tests/fathom/
-- inventory_bags.lua); the search box ends 6 px left of that one.
local chars = W.InventoryToggle()
T.check(chars ~= nil, "(an All characters icon left of this one)")
local cb = box(chars)
T.eq(cb.right, tb.left - 6, "the All characters icon ends 6 px left of the icon")
T.eq(qb.right, cb.left - 6, "the search box ends 6 px left of the All characters icon")
T.eq(qb.right, tb.left - 6 - chars:GetWidth() - 6, "so 6 px, one icon and 6 px left of the bag slots icon")
T.check(tb.left > qb.right, "the icon is right of the search box")
T.check(tb.top < 0 and tb.top >= qb.top - 1 and tb.top <= qb.top + 1,
    ("in the search row, under the title bar (top %s, search %s)"):format(tostring(tb.top), tostring(qb.top)))
-- The icon: the backpack, inset 3 px.
local icon, fill = parts(toggle)
T.check(icon ~= nil, "a backpack icon")
T.check(fill ~= nil, "a fill")
if icon then
    local ia = {}
    for _, a in ipairs(anchors(icon)) do ia[a.point] = a end
    T.check(ia.TOPLEFT and ia.TOPLEFT.x == 3 and ia.TOPLEFT.y == -3, "the icon inset 3 px at the top left")
    T.check(ia.BOTTOMRIGHT and ia.BOTTOMRIGHT.x == -3 and ia.BOTTOMRIGHT.y == 3, "and at the bottom right")
end
-- Off: dimmed icon, surface2 fill, control border.
local function state(what, on)
    T.eq(icon and icon.desaturated and true or false, not on, what .. ": icon " .. (on and "in colour" or "desaturated"))
    T.check(borderIs(toggle, on and "accent" or "control"), what .. ": border " .. (on and "accent" or "control"))
    T.check(fillIs(toggle, "surface2"), what .. ": fill surface2")
end
T.eq(W.BagSlotsWanted(), false, "off at the start")
state("off", false)
-- The tooltip: what a click does, then what the row is for.
local function tipFor(what, title)
    toggle.scripts.OnEnter(toggle)
    T.eq(GameTooltip.lines[1], title, what .. ": tooltip title")
    T.check(GameTooltip:Text():find("Shows or hides your bags, so you can swap one:", 1, true),
        what .. ": the line about swapping: " .. GameTooltip:Text())
    T.check(GameTooltip.lines[2] ~= nil, what .. ": the line after the title")
    -- Hover: line2 fill, accent border.
    T.check(fillIs(toggle, "line2"), what .. ": hover fill line2")
    T.check(borderIs(toggle, "accent"), what .. ": hover border accent")
    toggle.scripts.OnLeave(toggle)
    T.check(not GameTooltip.shown, what .. ": the tooltip goes on leave")
end
tipFor("off", "Show bag slots")
state("off, after hover", false)
-- On (a click, as before): full colour, accent border.
toggle:Click()
T.eq(W.BagSlotsWanted(), true, "a click turns it on")
state("on", true)
tipFor("on", "Hide bag slots")
state("on, after hover", true)
toggle:Click()
T.eq(W.BagSlotsWanted(), false, "a second click turns it off")
state("off again", false)
-- In combat the icon follows the choice, while the row waits.
local hOff = win.height
T.enterCombat()
toggle:Click()
T.eq(W.BagSlotsWanted(), true, "turned on in combat")
T.check(not W.BagSlotButtons()[1]:GetParent():IsShown(), "the row waits for combat to end")
state("on in combat, row waiting", true)
tipFor("on in combat", "Hide bag slots")
toggle:Click()
state("off in combat", false)
T.leaveCombat()
T.eq(win.height, hOff, "off after combat: the window as it was")
state("off after combat", false)
-- Clicked while the pointer is on it: the tooltip's title follows the
-- click at once, and the border stays the hover accent until the pointer
-- leaves; then the off look comes back.
toggle.scripts.OnEnter(toggle)
T.eq(GameTooltip.lines[1], "Show bag slots", "hovering, off: tooltip title")
toggle:Click()
T.eq(W.BagSlotsWanted(), true, "hovering: a click turns it on")
T.eq(GameTooltip.lines[1], "Hide bag slots", "hovering, clicked on: the tooltip title follows")
T.check(borderIs(toggle, "accent"), "hovering, clicked on: border accent")
T.check(fillIs(toggle, "line2"), "hovering, clicked on: hover fill line2")
toggle:Click()
T.eq(W.BagSlotsWanted(), false, "hovering: a second click turns it off")
T.eq(GameTooltip.lines[1], "Show bag slots", "hovering, clicked off: the tooltip title follows")
T.check(borderIs(toggle, "accent"), "hovering, clicked off: border still the hover accent")
T.check(fillIs(toggle, "line2"), "hovering, clicked off: hover fill line2")
toggle.scripts.OnLeave(toggle)
T.check(not GameTooltip.shown, "hovering, clicked off: the tooltip goes on leave")
state("hovering, clicked off, then left", false)

-- Sort hidden: the icon takes Sort's place at the right edge.
local canSort = ns.Sort.CanSortBags
ns.Sort.CanSortBags = function() return false end
win:Hide()
win:Show()
T.check(not sortB:IsShown(), "Sort hidden")
tb = box(toggle)
T.eq(tb.right, -PADX, "with Sort hidden the icon sits at -PAD")
T.eq(box(W.InventoryToggle()).right, tb.left - 6, "the All characters icon 6 px left of it")
T.eq(box(search).right, box(W.InventoryToggle()).left - 6, "and the search box ends 6 px left of that one")
ns.Sort.CanSortBags = canSort
win:Hide()
win:Show()
T.check(sortB:IsShown(), "Sort back")
T.eq(box(toggle).right, -(PADX + sortB:GetWidth() + 6), "and the icon back left of it")

-- The bank window gets no icon: no backpack texture anywhere on it, and
-- its search box still runs up to its Sort button.
local function hasBackpack(f, seen)
    seen = seen or {}
    if seen[f] then return false end
    seen[f] = true
    if f.kind == "Texture" and f.texture == BACKPACK then return true end
    for _, c in ipairs(f.children or {}) do
        if hasBackpack(c, seen) then return true end
    end
    return false
end
local bwin = ns.BankWindow.Build() -- (made on the first banker visit)
T.check(bwin ~= nil, "the bank window is built")
if bwin then
    T.check(not hasBackpack(bwin), "the bank window has no bag slots icon")
    T.check(hasBackpack(toggle), "(the probe finds the bag window's)")
    local bsort = ns.BankWindow.SortButton()
    local bsearch
    for _, child in ipairs(bwin.children) do
        if child.kind == "EditBox" then bsearch = child end
    end
    local bright
    for _, a in ipairs(anchors(bsearch)) do
        if a.point == "TOPRIGHT" then bright = a end
    end
    T.check(bright and bright.rel == bwin, "the bank's search box is anchored to its window")
    if bsort and bsort:IsShown() then
        T.eq(bright and bright.x, -(PADX + bsort:GetWidth() + 6), "and ends 6 px left of the bank's Sort")
    else
        T.eq(bright and bright.x, -PADX, "and ends at -PAD")
    end
end

---------------------------------------------------------------------------
-- 2. The row: hidden by default; the bags in the window's order; the
-- button shows and hides it; the window grows and shrinks with it.
---------------------------------------------------------------------------
T.eq(W.BagSlotsWanted(), false, "hidden by default")
local slots = W.BagSlotButtons()
local order = {}
for _, b in ipairs(slots) do order[#order + 1] = tostring(b.bag) end
local want = {}
for _, id in ipairs((ns.BagIDs())) do want[#want + 1] = tostring(id) end
T.eq(table.concat(order, ","), table.concat(want, ","), "a slot per bag, in the window's bag order")
T.eq(table.concat(order, ","), "0,1,2,3,4,5", "backpack, bags 1-4 and the reagent bag")
local row = slots[1]:GetParent()
T.check(not row:IsShown(), "the row is hidden")
local h0 = win.height
local function gridY()
    -- The grid: the frame the bag frames (with IDs) hang on.
    for _, child in ipairs(win.children) do
        for _, c in ipairs(child.children or {}) do
            if c.kind == "Frame" and c:GetID() == 0 and c.points[1] and c.points[1][1] == "ALL" then
                return child.points[1][3]
            end
        end
    end
end
local gridY0 = gridY()
T.check(gridY0 ~= nil, "found the grid")

toggle:Click()
T.eq(W.BagSlotsWanted(), true, "a click shows it")
T.check(row:IsShown() and row:IsVisible(), "the row shows")
local grown = win.height - h0
T.check(grown >= slots[1].height, ("the window grows by the row (%d, slot %d)"):format(grown, slots[1].height))
T.eq(gridY() - gridY0, -grown, "the slots of the bags move down by as much")
-- Under the search box, above the grid.
local rp = row.points[1]
T.eq(rp[1], "TOPLEFT", "row anchored top left")
T.eq(rp[2], win, "to the window")
local searchY, searchBottom
for _, child in ipairs(win.children) do
    if child.kind == "EditBox" then
        searchY = child.points[1][3]
        searchBottom = searchY - (child.height or 0)
    end
end
T.check(searchY and rp[5] < searchY, ("under the search box (%s, search at %s)"):format(tostring(rp[5]), tostring(searchY)))
T.check(searchBottom and searchBottom < searchY, "the search box has a height")
T.check(searchBottom and rp[5] <= searchBottom,
    ("below the search box's bottom edge (row top %s, search bottom %s)"):format(tostring(rp[5]), tostring(searchBottom)))
T.check(rp[5] > gridY(), "above the grid")
-- Slots one after another, left to right, inside the window.
for i, b in ipairs(slots) do
    T.check(b:IsVisible(), "slot " .. i .. " shows")
    T.eq(b.points[1][2], row, "slot " .. i .. " on the row")
    if i > 1 then T.check(b.points[1][4] > slots[i - 1].points[1][4], "slot " .. i .. " right of the one before") end
end
local last = slots[#slots]
T.check(last.points[1][4] + last.width <= row.width, "every slot fits in the window's width")
-- A narrow window (4 columns, the largest slots, no spacing): the row
-- does not fit at the slot size, so its slots shrink to fit, not below 16.
-- (Saved raw, so the defaults read through are not written back.)
local saved = { rawget(db, "columns"), rawget(db, "size"), rawget(db, "spacing") }
db.columns, db.size, db.spacing = 4, 56, 0
W.Layout()
T.check(row:IsShown(), "the row shows in a narrow window")
T.check(last.points[1][4] + last.width <= row.width,
    ("every slot fits a narrow window (last ends at %s, row %s)"):format(
        tostring(last.points[1][4] + last.width), tostring(row.width)))
T.check(last.width < 56, "the slots shrank: " .. tostring(last.width))
-- As large as fits: all the same size, and less than a pixel per slot
-- left over at the row's right edge (the rounding down).
-- (The code also keeps slots at 16 px or more; no window reaches that
-- floor, as a window is never narrower than 240 px, so it is a guard
-- this suite cannot exercise.)
local leftover = row.width - (last.points[1][4] + last.width)
T.check(leftover >= 0 and leftover < #slots,
    ("the slots fill the narrow row (%s px left over, %d slots)"):format(tostring(leftover), #slots))
for i, b in ipairs(slots) do
    T.eq(b.width, slots[1].width, "slot " .. i .. " as wide as the first")
end
db.columns, db.size, db.spacing = saved[1], saved[2], saved[3]
W.Layout()

toggle:Click()
T.eq(W.BagSlotsWanted(), false, "a second click hides it")
T.check(not row:IsShown(), "the row hides")
T.eq(win.height, h0, "and the window shrinks back")
T.eq(gridY(), gridY0, "the grid back where it was")
W.ToggleBagSlots()
T.eq(W.BagSlotsWanted(), true, "ToggleBagSlots shows it")
W.SetBagSlotsWanted(false)
T.eq(W.BagSlotsWanted(), false, "SetBagSlotsWanted(false) hides it")
T.eq(win.height, h0, "same height again")
-- Kept through closing and opening the window (the session).
W.SetBagSlotsWanted(true)
win:Hide()
win:Show()
T.check(W.BagSlotsWanted() and row:IsVisible(), "still shown after closing and opening the window")
T.eq(win.height, h0 + grown, "still the taller window")
-- No saved variable for it.
T.eq(keys(db), dbKeys, "no saved setting added for the row")
T.check(svKeys0:find("FathomDB=table", 1, true) and svKeys0:find("FathomCharDB=table", 1, true),
    "FathomDB and FathomCharDB are there to compare")
T.eq(svPaths(), svKeys0, "no key added to or taken from FathomDB or FathomCharDB by toggling the row")

---------------------------------------------------------------------------
-- 3. Putting a bag on and taking one off.
---------------------------------------------------------------------------
local function slotOf(id)
    for _, b in ipairs(slots) do if b.bag == id then return b end end
end
local back, bag1, bag2, reagent = slotOf(0), slotOf(1), slotOf(2), slotOf(5)
-- An item on the cursor: a click or a drop puts it there.
G.cursor = true
bag1:Click()
T.eq(calls(), "PutItemInBag(31)", "a click with an item puts it in bag 1's inventory slot")
G.cursor = true
bag2.scripts.OnReceiveDrag(bag2)
T.eq(calls(), "PutItemInBag(32)", "a drop on an empty bag slot puts the bag on")
G.cursor = true
reagent.scripts.OnReceiveDrag(reagent)
T.eq(calls(), "PutItemInBag(35)", "the reagent bag's slot too")
G.cursor = true
back:Click()
T.eq(calls(), "PutItemInBackpack", "a click on the backpack with an item puts it in the backpack")
G.cursor = true
back.scripts.OnReceiveDrag(back)
T.eq(calls(), "PutItemInBackpack", "and a drop")
-- A drop that arrives as a receive-drag and a click both puts once (a second
-- put would swap the old bag straight back).
G.cursor = true
bag1.scripts.OnReceiveDrag(bag1)
G.cursor = true -- (a swap leaves the old bag on the cursor)
bag1.scripts.OnClick(bag1, "LeftButton")
T.eq(calls(), "PutItemInBag(31)", "a drop and a click in one frame put once")
-- Nothing on the cursor: a click or a drag picks the bag up.
G.cursor = false
bag1:Click()
T.eq(calls(), "PickupBagFromSlot(31)", "a click with nothing picks the bag up")
G.cursor = false
slotOf(3).scripts.OnDragStart(slotOf(3))
T.eq(calls(), "PickupBagFromSlot(33)", "a drag picks the bag up")
G.cursor = false
back:Click()
T.eq(calls(), "", "the backpack does nothing with an empty cursor (click)")
back.scripts.OnDragStart(back)
T.eq(calls(), "", "nor on a drag")
back.scripts.OnReceiveDrag(back)
T.eq(calls(), "", "nor on a drop with nothing")
-- An item on the cursor: a drag never picks the bag up (nor does
-- anything else).
for _, b in ipairs({ bag1, slotOf(3), reagent, bag2, back }) do
    G.cursor = true
    b.scripts.OnDragStart(b)
    T.eq(calls(), "", "a drag with an item on the cursor does nothing (bag " .. b.bag .. ")")
    T.eq(G.cursor, true, "the item stays on the cursor (drag, bag " .. b.bag .. ")")
end
G.cursor = false
-- C_Container first: both set, C_Container's answer is used.
local cid0 = C_Container.ContainerIDToInventoryID
C_Container.ContainerIDToInventoryID = function(b) return b + 30 end
_G.ContainerIDToInventoryID = function(b) return b + 100 end
G.cursor = false
bag1:Click()
T.eq(calls(), "PickupBagFromSlot(31)", "a click uses C_Container.ContainerIDToInventoryID over the global")
G.cursor = false
bag1.scripts.OnDragStart(bag1)
T.eq(calls(), "PickupBagFromSlot(31)", "a drag uses C_Container.ContainerIDToInventoryID over the global")
C_Container.ContainerIDToInventoryID, _G.ContainerIDToInventoryID = cid0, nil
G.cursor = false
-- The global ContainerIDToInventoryID where C_Container has none.
local cid = C_Container.ContainerIDToInventoryID
C_Container.ContainerIDToInventoryID = nil
_G.ContainerIDToInventoryID = function(b) return b + 100 end
G.cursor = false
bag1:Click()
T.eq(calls(), "PickupBagFromSlot(101)", "the global ContainerIDToInventoryID is used when C_Container has none")
C_Container.ContainerIDToInventoryID, _G.ContainerIDToInventoryID = cid, nil
G.cursor = false
-- An item on the cursor and no PutItemInBag on this client: nothing
-- happens, and the bag is never picked up instead.
local put = _G.PutItemInBag
_G.PutItemInBag = nil
for _, how in ipairs({ "OnClick", "OnReceiveDrag" }) do
    G.cursor = true
    local ok, err = pcall(bag1.scripts[how], bag1, "LeftButton")
    T.check(ok, how .. " with an item and no PutItemInBag: " .. tostring(err))
    T.eq(calls(), "", how .. " with an item and no PutItemInBag does not pick the bag up")
    T.eq(G.cursor, true, "the item stays on the cursor (" .. how .. ")")
end
_G.PutItemInBag = put
G.cursor = false

---------------------------------------------------------------------------
-- 4. Tooltips.
---------------------------------------------------------------------------
bag1.scripts.OnEnter(bag1)
T.eq(GameTooltip.owner, bag1, "the tooltip is the slot's")
T.eq(GameTooltip:Text(), "inventory player 31", "a worn bag's own tooltip")
T.check(GameTooltip.shown, "shown")
bag1.scripts.OnLeave(bag1)
T.check(not GameTooltip.shown, "hidden on leave")
back.scripts.OnEnter(back)
T.eq(GameTooltip:Text(), "Backpack", "the backpack says Backpack")
back.scripts.OnLeave(back)
bag2.scripts.OnEnter(bag2)
T.eq(GameTooltip:Text(), "Empty bag slot. Drop a bag here to put it on.", "an empty slot says so")
bag2.scripts.OnLeave(bag2)

---------------------------------------------------------------------------
-- 5. Icons, dimmed while locked, redrawn on the bag events while shown.
---------------------------------------------------------------------------
T.check(back.icon.texture ~= nil, "the backpack has an icon")
T.eq(bag1.icon.texture, 5001, "bag 1's icon from GetInventoryItemTexture")
T.eq(reagent.icon.texture, 5005, "the reagent bag's")
T.eq(bag2.icon.texture, nil, "an empty slot has none")
T.check(not bag1.icon.desaturated, "not dimmed")
for _, event in ipairs({ "ITEM_LOCK_CHANGED", "BAG_CONTAINER_UPDATE", "PLAYER_EQUIPMENT_CHANGED" }) do
    T.check(row:IsEventRegistered(event), "listens for " .. event .. " while shown")
end
-- Picked up: locked, dimmed.
G.locked[31] = true
T.fire("ITEM_LOCK_CHANGED", 31)
T.check(bag1.icon.desaturated, "dimmed while locked (ITEM_LOCK_CHANGED)")
G.locked[31] = nil
T.fire("ITEM_LOCK_CHANGED", 31)
T.check(not bag1.icon.desaturated, "bright again")
-- Put on: BAG_CONTAINER_UPDATE.
G.worn[32] = 5002
T.fire("BAG_CONTAINER_UPDATE")
T.eq(bag2.icon.texture, 5002, "a bag put on shows (BAG_CONTAINER_UPDATE)")
-- Taken off: PLAYER_EQUIPMENT_CHANGED.
G.worn[32] = nil
T.fire("PLAYER_EQUIPMENT_CHANGED", 32, true)
T.eq(bag2.icon.texture, nil, "a bag taken off goes (PLAYER_EQUIPMENT_CHANGED)")
-- Hidden: no listening and no redraw; drawn again when shown.
W.SetBagSlotsWanted(false)
for _, event in ipairs({ "ITEM_LOCK_CHANGED", "BAG_CONTAINER_UPDATE", "PLAYER_EQUIPMENT_CHANGED" }) do
    T.check(not row:IsEventRegistered(event), "no " .. event .. " while hidden")
end
G.worn[32] = 5002
G.locked[33] = true
T.fire("BAG_CONTAINER_UPDATE")
T.fire("ITEM_LOCK_CHANGED", 33)
T.fire("PLAYER_EQUIPMENT_CHANGED", 32, false)
T.eq(bag2.icon.texture, nil, "not redrawn while hidden")
T.check(not slotOf(3).icon.desaturated, "nor dimmed")
W.SetBagSlotsWanted(true)
T.eq(bag2.icon.texture, 5002, "drawn when shown again")
T.check(slotOf(3).icon.desaturated, "with the lock")
G.locked[33] = nil
-- The window closed with the row on: no listening until it opens.
win:Hide()
T.check(not row:IsEventRegistered("BAG_CONTAINER_UPDATE"), "no events while the window is closed")
G.worn[32] = nil
win:Show()
T.check(row:IsEventRegistered("BAG_CONTAINER_UPDATE"), "listening again when it opens")
T.eq(bag2.icon.texture, nil, "and drawn")
-- Secret values from the client (in and out of combat): never drawn,
-- compared or used as an inventory slot. Bag 1's texture and bag 3's
-- lock come back secret, and so does the reagent bag's inventory slot.
local slot3 = slotOf(3)
for _, inCombat in ipairs({ false, true }) do
    local when = inCombat and " (in combat)" or " (out of combat)"
    if inCombat then T.enterCombat() end
    local lockedFn, cidFn = _G.IsInventoryItemLocked, C_Container.ContainerIDToInventoryID
    G.worn[31] = T.Secret.new(5001)
    _G.IsInventoryItemLocked = function(inv)
        if inv == 33 then return T.Secret.new(true) end
        return lockedFn(inv)
    end
    C_Container.ContainerIDToInventoryID = function(b)
        if b == 5 then return T.Secret.new(35) end
        return cidFn(b)
    end
    local ok, err = pcall(T.fire, "BAG_CONTAINER_UPDATE")
    T.check(ok, "secret slot values draw" .. when .. ": " .. tostring(err))
    T.eq(bag1.icon.texture, nil, "no icon from a secret texture" .. when)
    T.eq(slot3.icon.desaturated, false, "not dimmed by a secret lock" .. when)
    T.eq(reagent.icon.texture, nil, "no icon where the inventory slot is secret" .. when)
    ok, err = pcall(bag1.scripts.OnEnter, bag1)
    T.check(ok, "a tooltip over a secret texture" .. when .. ": " .. tostring(err))
    T.eq(GameTooltip:Text(), "Empty bag slot. Drop a bag here to put it on.",
        "a secret texture reads as an empty slot" .. when)
    bag1.scripts.OnLeave(bag1)
    G.cursor = false
    ok, err = pcall(reagent.scripts.OnClick, reagent, "LeftButton")
    T.check(ok, "a click with a secret inventory slot" .. when .. ": " .. tostring(err))
    T.eq(calls(), "", "a secret inventory slot is never picked up" .. when)
    -- The plain values back.
    G.worn[31] = 5001
    _G.IsInventoryItemLocked, C_Container.ContainerIDToInventoryID = lockedFn, cidFn
    T.fire("BAG_CONTAINER_UPDATE")
    T.eq(bag1.icon.texture, 5001, "bag 1's icon back" .. when)
    T.eq(reagent.icon.texture, 5005, "the reagent bag's back" .. when)
    if inCombat then T.leaveCombat() end
end

---------------------------------------------------------------------------
-- 6. Combat: the slots work; showing or hiding the row waits.
---------------------------------------------------------------------------
local function printed() return T.world.printed[#T.world.printed] or "" end
T.world.secureCalls = {}
T.enterCombat()
G.cursor = true
bag1:Click()
T.eq(calls(), "PutItemInBag(31)", "a slot takes a bag in combat")
G.cursor = false
slotOf(3).scripts.OnDragStart(slotOf(3))
T.eq(calls(), "PickupBagFromSlot(33)", "and gives one up")
G.cursor = false
bag1.scripts.OnEnter(bag1)
T.eq(GameTooltip:Text(), "inventory player 31", "tooltips in combat")
bag1.scripts.OnLeave(bag1)
local hShown = win.height
toggle:Click()
T.eq(W.BagSlotsWanted(), false, "the choice is taken in combat")
T.check(row:IsShown(), "but the row stays until combat ends")
T.eq(win.height, hShown, "and the window keeps its size")
T.check(printed():find("Your bag slots show or hide when combat ends.", 1, true), "says so: " .. printed())
T.leaveCombat()
T.check(not row:IsShown(), "hidden once combat ends")
T.eq(win.height, h0, "the window shrinks then")
T.enterCombat()
local nPrinted = #T.world.printed
W.SetBagSlotsWanted(true)
T.check(not row:IsShown(), "shown in combat: waits")
T.eq(win.height, h0, "no layout in combat")
T.eq(#T.world.printed, nPrinted + 1, "said once")
T.check(printed():find("combat ends", 1, true), "says so")
T.leaveCombat()
T.check(row:IsShown(), "shown once combat ends")
T.eq(win.height, h0 + grown, "the window grows then")
T.eq(#T.world.secureCalls, 0, "no protected calls in combat: " .. table.concat(T.world.secureCalls, ","))
-- Out of combat, nothing is printed.
nPrinted = #T.world.printed
W.ToggleBagSlots()
W.ToggleBagSlots()
T.eq(#T.world.printed, nPrinted, "nothing printed out of combat")

---------------------------------------------------------------------------
-- 8. No fields on the game's frames.
---------------------------------------------------------------------------
T.eq(T.fieldsWritten(GAME, gameFields), "", "no fields written on the game's frames")

---------------------------------------------------------------------------
-- 7. A client without the bag API: nothing errors.
---------------------------------------------------------------------------
T.reset()
_, ns = load()
C_Container.ContainerIDToInventoryID = nil
for _, name in ipairs({ "ContainerIDToInventoryID", "CursorHasItem", "PutItemInBag", "PutItemInBackpack",
    "PickupBagFromSlot", "GetInventoryItemTexture", "IsInventoryItemLocked" }) do
    _G[name] = nil
end
W = ns.Window
win = W.Frame()
win:Show()
local function try(what, fn, ...)
    local ok, err = pcall(fn, ...)
    T.check(ok, what .. " without the API: " .. tostring(err))
end
try("showing the row", W.SetBagSlotsWanted, true)
T.check(W.BagSlotsWanted(), "shown")
for _, b in ipairs(W.BagSlotButtons()) do
    for _, script in ipairs({ "OnClick", "OnReceiveDrag", "OnDragStart", "OnEnter", "OnLeave" }) do
        try(script .. " on slot " .. b.bag, b.scripts[script], b, "LeftButton")
    end
end
try("an event", T.fire, "BAG_CONTAINER_UPDATE")
try("a lock", T.fire, "ITEM_LOCK_CHANGED", 31)
T.eq(W.BagSlotButtons()[2].icon.texture, nil, "no icon without the API")
local slot2 = W.BagSlotButtons()[2]
slot2.scripts.OnEnter(slot2)
T.eq(GameTooltip:Text(), "Empty bag slot. Drop a bag here to put it on.", "the empty-slot text without the API")
-- Only some missing: a slot API that is there but its partner missing.
C_Container.ContainerIDToInventoryID = function(b) return b + 30 end
try("a click with no CursorHasItem", W.BagSlotButtons()[2].scripts.OnClick, W.BagSlotButtons()[2])
T.enterCombat()
try("hiding in combat", W.SetBagSlotsWanted, false)
T.leaveCombat()
T.check(not W.BagSlotButtons()[1]:GetParent():IsShown(), "hidden after combat")

-- An older client without the reagent bag: five slots.
T.reset()
gameWorld()
bagsWorld()
Enum.BagIndex.ReagentBag = nil
T.addon("Fathom_Bags")
T.loadAddon("Fathom", { modulesOn = true })
bagAPI()
T.login()
ns = T.world.addons.Fathom_Bags.ns
order = {}
for _, b in ipairs(ns.Window.BagSlotButtons()) do order[#order + 1] = tostring(b.bag) end
T.eq(table.concat(order, ","), "0,1,2,3,4", "no reagent bag slot without the reagent bag")

T.done("bags_slots")
