-- Buffs and debuffs on the target and focus frames (roadmap 2.14), through
-- the core's Fathom.AuraRow and the game's aura container (mocked in
-- tests/lib/wow.lua from the forever source).
local T = dofile("tests/lib/wow.lua")

local function read(path)
    local f = assert(io.open(path))
    local s = f:read("*a")
    f:close()
    return s
end

-- Fathom's own code never calls an aura API: the container does that.
for _, path in ipairs({ "Fathom/AuraRow.lua", "Fathom_Units/Auras.lua" }) do
    local src = read(path):gsub("%-%-[^\n]*", "") -- code only, not comments
    T.check(not src:find("C_UnitAuras", 1, true), path .. " calls no C_UnitAuras function")
    T.check(not src:find("UnitAura", 1, true) and not src:find("UnitBuff", 1, true) and not src:find("UnitDebuff", 1, true),
        path .. " reads no aura")
    T.check(not src:find("OnUpdate", 1, true), path .. " has no OnUpdate")
end

-- Every C_UnitAuras call counted, from any code.
local auraCalls = 0
local function countAuraCalls()
    for k, fn in pairs(C_UnitAuras) do
        if type(fn) == "function" then
            C_UnitAuras[k] = function(...) auraCalls = auraCalls + 1 return fn(...) end
        end
    end
end

local function boot(opts)
    opts = opts or {}
    T.reset()
    if opts.sv then T.world.sv = opts.sv end
    if opts.noTemplate then T.world.templates.CustomAuraContainerTemplate = nil end
    countAuraCalls()
    auraCalls = 0
    T.world.units.player = { name = "Tester", class = "PRIEST", isPlayer = true, health = 800, maxHealth = 1000,
        power = 500, maxPower = 1000, powerType = 0, level = 60 }
    T.world.units.target = { name = "Boar", isPlayer = false, reaction = 2, health = 10, maxHealth = 10, level = 10 }
    T.addon("Fathom_Units")
    local F = T.loadAddon("Fathom", { modulesOn = true })
    T.login()
    return F, T.world.addons.Fathom_Units.ns
end

local F, ns = boot()
local AuraRow = F.AuraRow
T.eq(F.Modules.state.Units.status, "loaded", "Units loads")
T.check(AuraRow.Available(), "the aura container is there on Forever")

-- One container each on the target and focus frames, nothing elsewhere.
local target, focus = ns.frames.target, ns.frames.focus
local cs = T.world.auraContainers
T.eq(#cs, 2, "two containers: target and focus")
local tc, fc = target.auras.container, focus.auras.container
T.check(tc.parent == _G.FathomUnits_target and fc.parent == _G.FathomUnits_focus, "each the child of its secure unit button")
T.eq(tc.template, "CustomAuraContainerTemplate", "from the template made for addons")
T.eq(tc.kind, "AuraContainer", "the AuraContainer intrinsic")
T.eq(tc:GetUnit(), "target", "target container follows target")
T.eq(fc:GetUnit(), "focus", "focus container follows focus")
T.check(ns.frames.player.auras == nil and ns.frames.pet.auras == nil, "no container on the other frames")

-- Groups: the plan's defaults.
local g = tc.groups
T.eq(g.mine.filter, "HARMFUL|PLAYER|INCLUDE_NAME_PLATE_ONLY", "your debuffs, nameplate-only ones too")
T.eq(g.debuffs.filter, "HARMFUL|!PLAYER|INCLUDE_NAME_PLATE_ONLY", "others' debuffs")
T.eq(g.debuffs.candidateFilters.isFromPlayerOrPlayerPet, false, "creatures' only: a raid's DoTs never flood a boss")
T.eq(g.buffs.filter, "HELPFUL", "buffs")
T.eq(g.mine.max, 8, "at most 8 of each")
T.check(g.mine.enabled and g.debuffs.enabled and g.buffs.enabled, "all three on for the target")
T.eq(g.mine.layout.elementWidth, 24, "your debuffs larger")
T.eq(g.debuffs.layout.elementWidth, 18, "others' smaller")
T.eq(g.mine.layout.layoutIndex, 1, "yours first")
T.eq(g.buffs.layout.layoutIndex, 3, "buffs last")
T.check(g.debuffs.layout.forceNewLine and g.buffs.layout.forceNewLine, "each row on a line of its own")
T.eq(g.mine.layout.elementSpacing, 2, "spacing 2")
T.eq(#g.mine.buttons, 10, "the container makes its first 10 buttons")
-- Focus: only your debuffs by default; nothing made for the rows that are off.
T.check(fc.groups.mine ~= nil, "focus: your debuffs")
T.check(fc.groups.debuffs == nil and fc.groups.buffs == nil, "focus: no buttons made for rows that are off")
T.eq(fc.groups.mine.max, 6, "focus: at most 6")
T.eq(fc.groups.mine.layout.elementWidth, 22, "focus: size 22")

-- Placement: under the frame, left to right, as wide as the frame.
local function point(f)
    local p = f.points[1]
    return table.concat({ p[1], tostring(p[2] == _G.FathomUnits_target or p[2] == _G.FathomUnits_focus), p[3], p[4], p[5] }, ",")
end
T.eq(point(tc), "TOPLEFT,true,BOTTOMLEFT,0,-3", "container under the frame's left edge")
T.eq(tc.flow.anchorPoint, "TOPLEFT", "icons start top left")
T.eq(tc.flow.h .. "," .. tc.flow.v, "1,-1", "growing right, then down")
T.eq(tc.flow.lineSize, 220, "rows as wide as the frame")
T.check(tc.level > _G.FathomUnits_target:GetFrameLevel(), "above the frame")

-- The time text's colour from the binding options' one-point curve.
local function colourOf(opts)
    local c = opts.textColor.curve.points[1][2]
    return T.rgb({ c.r, c.g, c.b })
end

-- Each button drawn once, by Fathom, handed to the container.
local buttons = {}
for _, key in ipairs({ "mine", "debuffs", "buffs" }) do
    for _, b in ipairs(g[key].buttons) do buttons[#buttons + 1] = { b = b, key = key } end
end
local allDrawn, harmfulLetters, buffEdges, fontsFirst, clicksOff = true, true, true, true, true
for _, e in ipairs(buttons) do
    local b, p = e.b, AuraRow.parts[e.b]
    if not (p and b.acIcon == p.icon and b.acCooldown == p.cd and b.acCount == p.count and b.acTime == p.time) then allDrawn = false end
    local d = b.acDispel and b.acDispel[1]
    if e.key == "buffs" then
        if not (d and d.options.style == 3 and d.options.showWhenHelpful == true and d.options.showWhenHarmful == false
            and d.options.stealableFilter == 0) then buffEdges = false end
        if b.acLetter then harmfulLetters = false end
    else
        if not (d and d.options.style == 3 and d.options.showWhenHelpful == nil) then buffEdges = false end
        if b.acLetter ~= p.letter then harmfulLetters = false end
    end
    for _, fs in ipairs({ p.count, p.time, p.letter or p.count }) do
        if not fs.font then fontsFirst = false end
    end
    if e.key == "buffs" and p.letter then harmfulLetters = false end -- no letter made for buffs
    if b.mouseClicks ~= false then clicksOff = false end
end
T.check(allDrawn, "every button: icon, cooldown, count and time left handed over")
T.check(buffEdges, "dispel edges: PreserveAsset; on buffs only for one you can steal")
T.check(harmfulLetters, "the dispel letter on debuffs (the game's colour-blind symbol)")
T.check(fontsFirst, "every font string has its font before the container sets text")
T.check(clicksOff, "clicks pass through the icons")
local b1 = g.mine.buttons[1]
local p1 = AuraRow.parts[b1]
T.eq(b1.width, 24, "button sized")
T.eq(p1.icon.texCoord[1], 0.08, "icon trimmed")
T.eq(T.rgb(p1.back.color or { p1.back:GetVertexColor() }), T.rgb(F.theme.line2), "the theme line around it")
T.eq(#p1.icon.points, 2, "icon inset by the edge")
T.eq(p1.icon.points[1][2], 1, "by the theme's edge (1)")
-- The time left sits inside the icon, at its bottom: rows are 2 px apart.
T.eq(table.concat({ p1.time.points[1][1], tostring(p1.time.points[1][2] == p1.icon), p1.time.points[1][3], p1.time.points[1][4], p1.time.points[1][5] }, ","),
    "BOTTOM,true,BOTTOM,0,1", "time left inside the icon")
T.check(p1.time.parent == p1.cd and p1.count.parent == p1.cd, "texts on the cooldown, above its swipe (no frame of their own)")
T.eq(b1.acTimeOptions.textColor.property, 0, "the time's colour through the binding's options")
T.eq(colourOf(b1.acTimeOptions), T.rgb(F.theme.text), "in the theme's text colour")
T.check(p1.cd.reverse ~= false, "cooldown swipe")

-- No Lua fields written on the container or its buttons: everything on
-- them is the client's own state.
local function addonFields(list)
    local bad = {}
    for _, f in ipairs(list) do
        for k in pairs(f) do
            if not (T.mockWrote[f] and T.mockWrote[f][k]) then bad[#bad + 1] = tostring(k) end
        end
    end
    return table.concat(bad, ",")
end
T.eq(addonFields(T.world.auraContainers), "", "no fields written on the containers")
T.eq(addonFields(T.world.auraButtons), "", "no fields written on the buttons")

-- A new target: a full rebuild (no UNIT_AURA comes for it), in combat too,
-- through the container's own calls only.
local before = tc.rebuilds
T.fire("PLAYER_TARGET_CHANGED")
T.check(tc.rebuilds > before, "new target: the container rebuilds")
T.world.combat = true
T.world.aurasSecret = true
local calls = #tc.acCalls
T.fire("PLAYER_TARGET_CHANGED")
T.fire("PLAYER_FOCUS_CHANGED")
T.eq(tc.acCalls[calls + 1], "UpdateAllAuras (combat)", "in combat: UpdateAllAuras, the container's inbound call")
T.eq(#T.world.secureCalls, 0, "nothing protected called in combat")
T.eq(auraCalls, 0, "no aura API called by Fathom, ever")
T.eq(T.world.auraButtonRefusals or 0, 0, "no button touched while auras are secret")

-- (The mock closes the buttons as the game does: touching one now errors.)
T.raises(function() b1:SetAlpha(0.5) end, "denied", "a button refuses addon code while auras are secret")
T.world.auraButtonRefusals = 0

-- Settings in combat: filters and counts at once; looks wait.
local db = ns.host:GetDB()
db.target.auras.onlyMine = true
db.target.auras.count = 5
db.target.auras.size = 30
ns.Apply()
T.eq(g.debuffs.enabled, false, "only mine: others' debuffs off at once, in combat")
T.eq(g.mine.max, 5, "count at once")
T.eq(g.mine.layout.elementWidth, 30, "row spacing follows the new size at once")
T.eq(b1.width, 24, "but the buttons aren't touched while closed")
T.check(AuraRow.Waiting(target.auras), "their redraw waits")
T.eq(T.world.auraButtonRefusals or 0, 0, "without trying")
-- Focus buffs switched on in combat: its buttons are made after combat.
db.focus.auras.buffs = true
ns.Apply()
T.check(fc.groups.buffs == nil, "no buttons made in combat")
T.eq(#T.world.secureCalls, 0, "still nothing protected in combat")
T.world.combat = false
T.fire("PLAYER_REGEN_ENABLED")
T.check(fc.groups.buffs ~= nil and #fc.groups.buffs.buttons == 10, "made after combat")
T.eq(b1.width, 24, "combat over, auras still secret (a dungeon): still waiting")
T.check(AuraRow.Waiting(target.auras), "still waiting")
T.world.aurasSecret = false
T.fire("ADDON_RESTRICTION_STATE_CHANGED", 4, 0)
T.eq(b1.width, 30, "once the game opens the buttons: redrawn")
T.check(not AuraRow.Waiting(target.auras), "nothing waits")
local waiter
for _, f in ipairs(T.frames) do
    if f.events and f.events.ADDON_RESTRICTION_STATE_CHANGED and f.scripts.OnEvent == AuraRow.TryWaiting then waiter = f end
end
T.check(waiter == nil, "and it stops listening")

-- Time left off: the container's duration text let go, and the last text
-- it wrote hidden (ClearDurationText leaves it behind).
T.auraTick(tc)
T.eq(p1.time.text, "9 s", "the container writes the time")
db.target.auras.time = false
ns.Apply()
T.check(b1.acTime == nil, "time left off")
T.check(not p1.time:IsShown(), "no frozen text left")
db.target.auras.time = true
ns.Apply()
T.check(b1.acTime == p1.time and p1.time:IsShown(), "and on again")
-- Never a colour set on the handed-over time text (a secret aspect): the
-- mock refuses it, and nothing was refused.
T.raises(function() p1.time:SetTextColor(1, 1, 1) end, "secret aspect", "the mock refuses a colour on the time text")
T.world.auraButtonRefusals = 0

-- Theme: the line and the time's colour follow.
F.Themes.Set("neutral")
T.eq(T.rgb(p1.back.color or { p1.back:GetVertexColor() }), T.rgb(F.Themes.builtin.neutral.line2), "theme line follows the theme")
T.eq(colourOf(b1.acTimeOptions), T.rgb(F.Themes.builtin.neutral.text), "time colour through the binding again")
T.eq(T.world.auraButtonRefusals or 0, 0, "no secret aspect set")
-- A restyle that keeps failing is given up after three tries and said once.
do
    local real = b1.SetSize
    rawset(b1, "SetSize", function() error("refused") end)
    T.world.aurasSecret = true
    target.auras:Restyle()
    T.world.aurasSecret = false
    for _ = 1, 4 do T.fire("PLAYER_REGEN_ENABLED") end
    T.check(not AuraRow.Waiting(target.auras), "given up, not retried forever")
    T.check(AuraRow.Problems()["a new look for the buff and debuff icons"] ~= nil, "the error kept")
    T.check(T.said("Buffs and debuffs: the game refused a new look"), "and said once")
    rawset(b1, "SetSize", real)
    T.mockWrote[b1].SetSize = true
end

-- Growth.
db.target.auras.growth = "left"
ns.Apply()
T.eq(point(tc), "TOPRIGHT,true,BOTTOMRIGHT,0,-3", "right to left: under the frame's right edge")
T.eq(tc.flow.h .. "," .. tc.flow.v .. "," .. tc.flow.anchorPoint, "-1,-1,TOPRIGHT", "growing left")
db.target.auras.growth = "up"
ns.Apply()
T.eq(point(tc), "BOTTOMLEFT,true,TOPLEFT,0,3", "above the frame")
T.eq(tc.flow.h .. "," .. tc.flow.v .. "," .. tc.flow.anchorPoint, "1,1,BOTTOMLEFT", "growing up")
-- Width follows the frame.
db.target.width = 260
ns.Apply()
T.eq(tc.flow.lineSize, 260, "row width follows the frame's")
-- Never more than 10 a row: no button made in combat later.
T.eq(ns.LIMITS["target.auras.count"][2], 10, "the count slider stops at 10")
db.target.auras.count = 25
ns.Apply()
T.check(g.mine.max <= 10, "a count over 10 is kept to 10")

-- Off: disabled and hidden, no group left on; on again.
db.target.auras.buffs, db.target.auras.debuffs = false, false
ns.Apply()
T.check(not tc:IsEnabled() and not tc:IsShown(), "both rows off: the container off and hidden")
T.check(not g.mine.enabled and not g.buffs.enabled, "every group off")
db.target.auras.buffs, db.target.auras.debuffs = true, true
ns.Apply()
T.check(tc:IsEnabled() and tc:IsShown() and g.mine.enabled and g.buffs.enabled, "on again")
db.target.enabled = false
ns.Apply()
T.check(not tc:IsEnabled(), "Fathom's target frame off: its auras off")
db.target.enabled = true
ns.Apply()
T.eq(#T.world.auraContainers, 2, "never a second container")

-- Settings: a tab each, greyed with the frame.
local tabs, entries = {}, {}
for _, e in ipairs(F.settingsPages.Units.options) do
    if e.type == "tab" then tabs[#tabs + 1] = e.text end
    if e.key and e.key:find("%.auras%.") then entries[#entries + 1] = e end
end
T.eq(#entries, 16, "eight settings each for target and focus")
local greyed, byKey = true, {}
for _, e in ipairs(entries) do
    if not e.enabledWhen then greyed = false end
    byKey[e.key] = e
end
T.check(greyed, "each greyed while the frame shown isn't Fathom's")
T.eq(byKey["target.auras.count"].label, "Most icons of each kind", "count's label")
T.check(byKey["target.auras.size"].tip:find("the change shows once that ends", 1, true), "the wait explained")
db.target.auras.debuffs = false
T.check(not byKey["target.auras.onlyMine"].enabledWhen(), "only mine greyed with debuffs off")
T.check(byKey["target.auras.smallSize"].enabledWhen(), "others' size still on: buffs use it")
T.check(byKey["target.auras.onlyMine"].whyNot():find("Debuffs", 1, true), "and says why")
db.target.auras.buffs = false
T.check(not byKey["target.auras.smallSize"].enabledWhen(), "others' size greyed with both rows it sizes off")
db.target.auras.debuffs, db.target.auras.buffs = true, true
T.check(byKey["target.auras.onlyMine"].enabledWhen() and byKey["target.auras.smallSize"].enabledWhen(), "on again")

T.eq(auraCalls, 0, "still no aura API called")
T.eq(T.world.auraButtonRefusals or 0, 0, "and no button touched while closed")

T.check(tabs[3] == "Target buffs and debuffs" and tabs[6] == "Focus buffs and debuffs", "a tab after each frame's")

-- The helper for party and raid (3.4): any unit, the ProcessAura policy,
-- candidate filters, a sort, and a dispel highlight over a whole frame.
do
    local holder = CreateFrame("Button", nil, UIParent, "SecureUnitButtonTemplate")
    holder:SetSize(80, 40)
    local h = AuraRow.New(holder, {
        unit = "party1", point = { "TOPRIGHT", holder, "TOPRIGHT", -2, -2 }, growth = { h = "LEFT", v = "DOWN" },
        spacing = 1, processAura = true,
        groups = {
            { key = "buffs", filter = "HELPFUL|PLAYER", kind = "helpful", max = 3, size = 14, sort = "Expiration",
                candidateFilters = { processedAuraType = 3 } },
            { key = "debuffs", filter = "HARMFUL", kind = "harmful", max = 3, size = 16, sort = "UnitFrameDebuff",
                candidateFilters = { processedAuraType = 2 } },
        },
        look = AuraRow.Look({ time = false, tooltipInCombat = false }),
    })
    local c = h.container
    T.eq(c:GetUnit(), "party1", "any unit")
    T.eq(c.policy[1], 1, "ProcessAura policy")
    T.eq(c.groups.buffs.sortMethod, 4, "sorted by expiration")
    T.eq(c.groups.debuffs.candidateFilters.processedAuraType, 2, "candidate filters passed")
    T.eq(c.flow.anchorPoint .. "," .. c.flow.h, "TOPRIGHT,-1", "top right, growing left")
    local bb = c.groups.buffs.buttons[1]
    T.check(bb.acTime == nil, "time left off from the look")
    T.check(bb.acHideTooltipInCombat == true, "tooltip hidden in combat (raid frames)")
    T.check(bb.acDispel == nil, "a helpful row without steal edges")
    h:AddDispelSlot("highlight", "HARMFUL|RAID", holder)
    h:AddDispelSlot("highlight", "HARMFUL|RAID", holder)
    local slot = c.slots.highlight
    T.eq(slot.filter, "HARMFUL|RAID", "highlight: dispellable by you")
    T.check(slot.button.points[1][1] == "ALL" and slot.button.points[1][2] == holder, "covers the whole frame")
    T.eq(slot.button.mouse, false, "takes no mouse")
    T.eq(#slot.button.acDispel, 4, "four edges in the dispel colour")
    T.eq(slot.button.acDispel[1].options.style, 3, "the game's dispel colours on Fathom's texture")
    h:SetShown(false)
    T.check(not c.groups.buffs.enabled and not c.groups.debuffs.enabled and not c:IsEnabled(), "hidden: every group and the container off")
    T.eq(slot.enabled, false, "and the slot")
    h:SetShown(true)
    T.check(c.groups.buffs.enabled and c.groups.debuffs.enabled and c:IsEnabled(), "shown again: back on, no Apply needed")
    T.eq(slot.enabled, true, "slot on again")
    -- The look for 3.4's memory: no time text made with time left off,
    -- no letter on buffs.
    local pb = AuraRow.parts[bb]
    T.check(pb.time == nil and pb.letter == nil, "no time text or letter made where the look has none")
    -- A restyle reaches the slot too.
    local look = AuraRow.Look()
    look.edge = 2
    h:Restyle(look)
    T.eq(AuraRow.parts[slot.button][1].height, 4, "slot edges follow the theme's edge")
    h:SetUnit("party2")
    T.eq(c:GetUnit(), "party2", "follows a new unit")
    local n = c.rebuilds
    h:Refresh()
    T.eq(c.rebuilds, n + 1, "refresh: a full rebuild")
    T.raises(function() c:AddAuraGroup("bad", "HARMFUL|NOPE") end, "invalid filter", "the mock checks filters as the game")
    T.raises(function() c:AddAuraGroup("bad2", "HARMFUL", { sortMethod = 99 }) end, "sortMethod", "and sort methods")
    T.raises(function() c:AddAuraGroup("bad3", "HARMFUL", { layout = { forceNewLine = 1 } }) end, "forceNewLine", "and layouts")

    -- A slot-only container (a raid button's highlight alone) stays on.
    local h2 = AuraRow.New(holder, { unit = "raid1", groups = {} })
    h2:AddDispelSlot("highlight", "HARMFUL|RAID_PLAYER_DISPELLABLE", holder)
    T.check(h2.container:IsEnabled() and h2.container.slots.highlight.enabled, "a slot alone keeps the container on")
    -- Made in combat: queued until it ends.
    T.world.combat = true
    local h3 = AuraRow.New(holder, { unit = "raid2", groups = {} })
    h3:AddDispelSlot("highlight", "HARMFUL|RAID", holder)
    T.check(h3.container.slots.highlight == nil, "no slot made in combat")
    T.world.combat = false
    T.fire("PLAYER_REGEN_ENABLED")
    T.check(h3.container.slots.highlight ~= nil, "made after combat")
end

-- Nothing is made while the rows are off: a login with them off.
F, ns = boot()
db = ns.host:GetDB()
db.target.auras.buffs, db.target.auras.debuffs = false, false
db.focus.auras.debuffs = false
T.saveVariables("FathomDB", "FathomCharDB")
F, ns = boot({ sv = T.world.sv })
T.eq(#T.world.auraContainers, 0, "rows off at login: no container made")
T.check(ns.frames.target.auras == nil, "nothing on the frame")
ns.host:GetDB().target.auras.debuffs = true
ns.Apply()
T.eq(#T.world.auraContainers, 1, "switched on: made then")
T.eq(ns.frames.target.auras.container:GetUnit(), "target", "for the target")

-- A client without the container: the feature stays off and says why.
F, ns = boot({ noTemplate = true })
T.check(not F.AuraRow.Available(), "no template: not available")
T.eq(#T.world.auraContainers, 0, "nothing made")
local said
for _, e in ipairs(F.settingsPages.Units.options) do
    if e.type == "text" and e.text:find("Not available", 1, true) then said = true end
end
T.check(said, "the settings say why")

T.done("units_auras")
