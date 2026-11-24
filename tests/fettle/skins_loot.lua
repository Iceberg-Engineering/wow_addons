-- Skins (roadmap 4.10): the loot window and the group loot roll frames.
-- The loot window's frame art faded behind a backdrop of Fettle's, its
-- title in the heading face; each pooled loot element's card art faded
-- behind a card of Fettle's with an edge in the item's quality colour;
-- the roll frames and the bonus roll prompt the same, with flat timers.
-- The item buttons and the need, greed, transmog and pass buttons never
-- touched; no protected calls in combat; no fields written on the game's
-- frames; the game's look back without a reload; the load-on-demand
-- timing; pooled elements and roll frames reused with nothing leaked;
-- a secret quality never read; WoW Forever's layout; and the settings
-- tab at 100% and 130% text.
local T = dofile("tests/lib/wow.lua")
dofile("tests/lib/loot.lua")(T)
local Secret = T.Secret
local W, F, ns, skin, style, lf, host, Themes

local GAME_FONT = "Fonts\\FRIZQT__.TTF"
local SKILLS_BAR = "Interface\\PaperDollInfoFrame\\UI-Character-Skills-Bar"
local PURPLE, BLUE = "0.64,0.21,0.93", "0,0.44,0.87"

local function settingsStub()
    _G.Settings = {
        RegisterCanvasLayoutCategory = function(frame, name) return { frame = frame, name = name } end,
        RegisterAddOnCategory = function() end,
    }
end

-- Secure hooks may add to the game's tables; nothing else may. The hooks
-- run as addon code (T.trackHooks), so their protected calls in combat count.
local hooked, hookCount

-- The mock's own state on a widget (what the client keeps in C).
local MOCK = {}
for k in ([[shown parent points width height scale clicks scripts hooks events id attributes secretAspects
    text font textColor color desaturated texture atlas texCoord alpha min max value vscroll level strata checked
    enabled mouse statusBarTexture barTexture barColor layer children kind name protected template fontObject
    motionWhileDisabled]]):gmatch("%S+") do
    MOCK[k] = true
end
local function fieldsWritten()
    local bad = {}
    for _, f in ipairs(T.loot.frames) do
        local keys = T.loot.keys[f]
        if keys then
            for k in pairs(f) do
                if not keys[k] and not MOCK[k] and not (hooked[f] and hooked[f][k]) then
                    bad[#bad + 1] = tostring(f.name or f.kind) .. "." .. tostring(k)
                end
            end
        end
    end
    return table.concat(bad, ", ")
end

-- C_Item.GetItemQualityColor never asked about a secret.
local secretAsked
local function watchQualityColour()
    secretAsked = 0
    local real = C_Item.GetItemQualityColor
    C_Item.GetItemQualityColor = function(q)
        if Secret.is(q) then secretAsked = secretAsked + 1 end
        return real(q)
    end
end

-- A fresh world. opts: as for T.installLoot, plus sv, late (the loot
-- frames come after Fettle), combatLoad, off (the skin off in the profile).
local function world(opts)
    opts = opts or {}
    T.reset()
    settingsStub()
    T.installTooltip()
    hooked, hookCount = T.trackHooks()
    watchQualityColour()
    W = T.world
    T.implicitProtection = true
    if opts.sv then W.sv = opts.sv end
    if opts.off then
        W.sv = { FettleDB = { profiles = { Default = { Skins = { loot = { enabled = false } } } } } }
    end
    if not opts.late then lf = T.installLoot(opts) end
    T.addon("Fettle_Options")
    T.addon("Fettle_Skins")
    F = T.loadAddon("Fettle", { modulesOn = true })
    Themes = F.Themes
    T.login()
    T.strictFrames = true
    ns = W.addons.Fettle_Skins.ns
    host = ns.host
    skin = ns.Skins.byId.loot
    style = skin and skin.style
end

local function font(fs) return (fs:GetFont()) end
local function rgb(c) return table.concat({ c[1], c[2], c[3] }, ",") end
local function theme(token)
    local r, g, b = host:Color(token)
    return table.concat({ r, g, b }, ",")
end
-- A card: the style kit's Fill on the game frame (and its Edges).
local function card(f) return style.fills[f] and style.fills[f].BACKGROUND end
local function edge(f) return rgb(style.edges[f][1].color) end
local function backdropOf(f) return style.backdrops[f] end
-- How far up from the frame's bottom edge a card stops.
local function bottomInset(c)
    for _, pt in ipairs(c.points) do
        if pt[1] == "BOTTOMRIGHT" then return pt[5] end
    end
end
local function setSkin(on)
    host:GetDB().loot.enabled = on
    F.settingsPages.Skins.onChange(host, "loot.enabled", on)
end
local function countCards()
    local n = 0
    for _ in pairs(style.fills) do n = n + 1 end
    for _ in pairs(style.edges) do n = n + 1 end
    return n
end

local SLOTS = {
    { name = "Thunderfury", quality = 4 },
    { name = "Linen Cloth", quality = 1, count = 5 },
    { name = "12 Gold", quality = 1, money = true },
}
local function many(n)
    local s = {}
    for i = 1, n do s[i] = { name = "Item " .. i, quality = (i % 2 == 0) and 4 or 1 } end
    return s
end

-- Everything of the game's that must stay its own: the loot elements'
-- item buttons, every roll button, the roll frames' item icons, the bonus
-- roll's buttons. As text, with the game's own changes in it.
local function state(o)
    local f = o.font and table.concat({ tostring(o.font[1]), tostring(o.font[2]) }, "/") or "-"
    local keys = {}
    for k, v in pairs(o) do
        if type(k) == "string" and type(v) ~= "function" and type(v) ~= "table" then keys[#keys + 1] = k .. "=" .. tostring(v) end
    end
    table.sort(keys)
    local scripts = {}
    for k in pairs(o.scripts or {}) do scripts[#scripts + 1] = k end
    table.sort(scripts)
    local n = 0
    for _ in pairs(o.children or {}) do n = n + 1 end
    return table.concat({ f, tostring(o.fontObject and o.fontObject.name), tostring(o.alpha), tostring(o.atlas),
        tostring(o.shown), tostring(o.level), n, table.concat(scripts, ","), table.concat(keys, " ") }, "|")
end
local function subtree(o, out)
    out[#out + 1] = o
    for _, c in ipairs(o.children or {}) do subtree(c, out) end
    return out
end
local function gameButtons()
    local out = {}
    for _, e in ipairs(T.loot.elements) do if e.Item then subtree(e.Item, out) end end
    for _, f in ipairs(T.loot.rollFrames) do
        subtree(f.IconFrame, out)
        for _, b in ipairs(f.LootButtons) do subtree(b, out) end
        subtree(f.NeedRollAnim, out)
    end
    local p = T.loot.bonus.PromptFrame
    for _, b in ipairs({ p.RollButton, p.PassButton, p.EncounterJournalLinkButton }) do subtree(b, out) end
    return out
end
local function buttonsUntouched(label)
    local bad = {}
    local mine = {}
    for _, bd in pairs(style.backdrops) do mine[bd] = true end
    for _, m in pairs(style.fills) do for _, t in pairs(m) do mine[t] = true end end
    for _, e in pairs(style.edges) do for i = 1, 4 do mine[e[i]] = true end end
    for _, o in ipairs(gameButtons()) do
        if style.alphas[o] or style.fonts[o] or style.colours[o] or style.bars[o] or style.backdrops[o]
            or style.fills[o] or style.edges[o] then
            bad[#bad + 1] = "styled " .. tostring(o.name or o.kind)
        end
        if mine[o] then bad[#bad + 1] = "a card of Fettle's under " .. tostring(o.parent and o.parent.kind) end
        if hooked[o] then bad[#bad + 1] = "hook on " .. tostring(o.name or o.kind) end
        for script in pairs(o.hooks or {}) do bad[#bad + 1] = "script hook " .. script end
    end
    T.eq(table.concat(bad, ", "), "", label .. ": the item and roll buttons untouched")
end
local function buttonStates()
    local out = {}
    for _, o in ipairs(gameButtons()) do out[#out + 1] = state(o) end
    return out
end

-- The same play with the skin off and on: what the game's buttons end up
-- as must be the same.
local function play()
    T.loot.open(SLOTS)
    T.loot.changeSlot(1)
    T.loot.lootSlot(2)
    T.loot.close()
    T.loot.open(many(9))
    T.loot.scroll(3)
    T.loot.lootSlot(5, true)
    T.loot.close()
    T.loot.startRoll(1, { name = "Thunderfury", quality = 4 })
    T.loot.startRoll(2, { name = "Shiny Hat", quality = 3, canTransmog = true, canNeed = false })
    T.loot.rollOn(1, "NeedButton")
    T.loot.cancelRoll(1)
    T.loot.startRoll(3, { name = "Rag", quality = 1 })
    T.loot.bonusRoll()
    T.loot.bonusDone()
    T.loot.cancelAll()
end

---------------------------------------------------------------------------
-- Registered; the load-on-demand timing
---------------------------------------------------------------------------
world({ late = true })
T.check(skin ~= nil, "a loot skin is registered")
T.eq(host:GetDB().loot.enabled, true, "on by default (the Skins module itself is opt-in)")
T.check(not skin.active, "no loot frames yet: the skin waits")
T.eq(skin.addon, "Blizzard_UIPanels_Game", "it waits for the addon the loot frames come in")
T.fire("ADDON_LOADED", "Blizzard_SomethingElse")
T.check(not skin.active, "another addon loading changes nothing")
T.strictFrames = false
lf = T.installLoot()
T.strictFrames = true
T.check(not skin.active, "the frames are there, but nothing is done before their addon's ADDON_LOADED")
T.eq(lf.NineSlice.alpha, 1, "the game's art untouched until then")
T.fire("ADDON_LOADED", "Blizzard_UIPanels_Game")
T.check(skin.active, "applied when the addon loads")
T.eq(lf.NineSlice.alpha, 0, "the frame art faded at once")
T.eq(T.loot.rollFrames[1].Background.alpha, 0, "and the roll frames' art (made at load, hidden)")
T.fire("ADDON_LOADED", "Blizzard_UIPanels_Game")
T.eq(hookCount[lf.ScrollBox].Update, 1, "loading twice hooks the scroll box once")
T.eq(hookCount[_G].GroupLootContainer_AddFrame, 1, "and the container once")
T.eq(fieldsWritten(), "", "no fields written")

-- Loaded in combat: applied when combat ends, never during it.
world({ late = true })
T.enterCombat()
T.strictFrames = false
lf = T.installLoot({ secureChild = true })
T.strictFrames = true
T.fire("ADDON_LOADED", "Blizzard_UIPanels_Game")
T.check(not skin.active, "frames that load in combat wait")
T.eq(lf.NineSlice.alpha, 1, "nothing faded in combat")
T.eq(backdropOf(lf), nil, "no backdrop made inside the (implicitly protected) window in combat")
T.eq(#W.secureCalls, 0, "no protected calls")
T.leaveCombat()
T.check(skin.active and backdropOf(lf) ~= nil, "styled after combat")

-- Fettle_Skins loading after the frames (the usual case: they come with
-- the game's interface).
world()
T.check(skin.active, "frames already there are styled at once")

---------------------------------------------------------------------------
-- The loot window
---------------------------------------------------------------------------
world()
T.loot.open(SLOTS)
local head, body = Themes.Font("head"), Themes.Font("body")
T.check(head ~= GAME_FONT and body ~= GAME_FONT, "the theme has its own fonts (RaidSage)")
T.eq(lf.NineSlice.alpha .. lf.Bg.alpha, "00", "the window's NineSlice and Bg fade out")
local bd = backdropOf(lf)
T.check(bd and bd:IsShown() and bd:IsVisible(), "a themed backdrop shows with the window")
T.eq(bd:GetParent(), lf, "inside the window (it shows, hides and fades with it)")
T.eq(bd:GetFrameLevel(), lf:GetFrameLevel(), "at the window's own level, under its scroll box and title")
T.eq(rgb(bd.fill.color), theme("bg"), "in the theme's background colour")
local title = lf.TitleContainer.TitleText
T.eq(font(title), head, "the title in the heading face")
T.eq(select(2, title:GetFont()), 12, "at the game's size")
T.eq(rgb(title.textColor), theme("accent"), "in the accent colour")
T.eq(font(_G.GameFontNormal), GAME_FONT, "the shared GameFontNormal is unchanged")
T.eq(#lf.points .. "/" .. lf.width .. "x" .. lf.height, "1/220x290", "the window isn't moved or sized")
T.eq(lf.ClosePanelButton.alpha .. lf.ScrollBar.alpha, "11", "the close button and scroll bar are left alone")

local shown = T.loot.shownElements()
T.eq(#shown, 3, "three elements")
for i, e in ipairs(shown) do
    local slot = e:GetElementData().slotIndex
    T.eq(e.NameFrame.alpha .. e.BorderFrame.alpha, "00", "element " .. i .. ": the card art fades out")
    local c = card(e)
    T.check(c and c:IsShown() and c:IsVisible(), "element " .. i .. ": a card of Fettle's")
    T.eq(c:GetParent(), e, "a region of the element (so it hides, fades and slides with it)")
    T.eq(c.layer, "BACKGROUND", "under the element's art, text and item button")
    T.eq(rgb(c.color), theme("surface"), "in surface")
    T.eq(style.edges[e][1].points[1][2], c, "its edges round the card")
    T.eq(font(e.Text), body, "element " .. i .. ": the name in the body face")
    T.eq(select(2, e.Text:GetFont()), 12, "at the game's size")
    T.eq(rgb(e.Text.color), slot == 1 and PURPLE or "1,1,1", "the game's quality tint on the name is kept")
    if e.QualityText then
        T.eq(font(e.QualityText), body, "the quality label in the body face")
        T.eq(select(2, e.QualityText:GetFont()), 9, "at the game's tiny size")
        T.eq(e.QualityStripe.alpha, 1, "the quality stripe is left alone")
    end
    T.eq(e.HighlightNameFrame.alpha .. "/" .. e.PushedNameFrame.alpha, "0.7/1", "the hover and pushed highlights are the game's")
end
local epic, cloth, coins = T.loot.elementFor(1), T.loot.elementFor(2), T.loot.elementFor(3)
T.eq(edge(epic), PURPLE, "an epic item's edge in its quality colour")
T.eq(edge(cloth), theme("line2"), "a common item's edge in line2")
T.eq(edge(coins), theme("line2"), "money in line2")
T.eq(coins.template, "LootFrameMoneyElementTemplate", "(money comes from its own template and pool)")
buttonsUntouched("opened")

-- Hover, loot one, auto loot another, a slot changed.
T.hover(epic.Item)
T.eq(epic.HighlightNameFrame.shown, true, "the game's hover highlight works")
T.loot.lootSlot(2)
T.eq(T.loot.looted[1], 2, "the game's click looted the slot")
T.check(not cloth:IsShown() and not card(cloth):IsVisible(), "a looted element hides, and its card with it (a region)")
T.loot.lootSlot(3, true)
T.eq(coins.alpha, 0, "auto loot slides the element out (alpha 0)")
T.eq(card(coins):GetParent(), coins, "its card fades with it")
T.loot.changeSlot(1)
T.eq(edge(epic) .. "/" .. epic.NameFrame.alpha .. "/" .. font(epic.Text), PURPLE .. "/0/" .. body, "LOOT_SLOT_CHANGED: still themed")
T.loot.close()
T.check(not bd:IsVisible(), "closed: the backdrop hides with the window")
buttonsUntouched("looted and closed")

---------------------------------------------------------------------------
-- Pooled elements: scrolling and reopening reuse them; nothing leaks
---------------------------------------------------------------------------
T.loot.open(many(12))
local made = #T.loot.elements
local function checkShown(label)
    for _, e in ipairs(T.loot.shownElements()) do
        local q = e:GetElementData().quality
        T.eq(edge(e), q == 4 and PURPLE or theme("line2"),
            label .. ": slot " .. e:GetElementData().slotIndex .. "'s edge follows its own quality")
        T.check(card(e):IsShown(), label .. ": its card shows")
        T.eq(e.NameFrame.alpha, 0, label .. ": its art faded")
        T.eq(font(e.Text), body, label .. ": its name themed")
    end
end
checkShown("12 items")
for offset = 1, 7 do
    T.loot.scroll(offset)
    checkShown("scrolled to " .. offset)
end
local cards = countCards()
for _ = 1, 20 do
    T.loot.close()
    T.loot.open(many(12))
    T.loot.scroll(4)
    T.loot.scroll(0)
end
T.loot.open(SLOTS)
T.loot.close()
T.loot.open(many(12))
checkShown("after 20 reopenings")
T.check(#T.loot.elements <= made + 1, "the pools reuse their elements (" .. #T.loot.elements .. ")")
T.eq(countCards(), cards + 2 * (#T.loot.elements - made), "one card (a fill and its edges) per element ever made, no more")
local recorded = 0
for _ in pairs(style.alphas) do recorded = recorded + 1 end
T.check(recorded <= 2 + 2 * #T.loot.elements + 2 * 4 + 1, "what the style remembers is bounded by the frames (" .. recorded .. ")")
-- An element that showed an epic item, reused for a common one.
T.loot.close()
T.loot.open({ { name = "Epic", quality = 4 } })
local reused = T.loot.shownElements()[1]
T.eq(edge(reused), PURPLE, "an element shows an epic")
T.loot.close()
T.loot.open({ { name = "Cloth", quality = 1 } })
T.eq(T.loot.shownElements()[1], reused, "the pool gives the same frame back")
T.eq(edge(reused), theme("line2"), "reused for a common item: its edge back to line2")
T.loot.close()

-- An empty slot (LootFrameBaseElementTemplate: no art, no text) is left
-- alone.
T.loot.open({ { name = "Epic", quality = 4 }, { none = true }, { name = "Cloth", quality = 1 } })
local empty = T.loot.elementFor(2)
T.eq(empty.template, "LootFrameBaseElementTemplate", "(an empty slot's element)")
T.eq(card(empty), nil, "an empty slot gets no card")
T.eq(style.edges[empty], nil, "and no edges")
T.check(card(T.loot.elementFor(3)) ~= nil, "the elements round it do")
T.loot.close()

-- The scroll box's Update runs on every smooth-scroll step: an element
-- whose data hasn't changed isn't restyled again.
T.loot.open(many(12))
local realFill, fills = style.Fill, 0
style.Fill = function(...) fills = fills + 1 return realFill(...) end
for _ = 1, 10 do T.loot.scroll(0) end
T.eq(fills, 0, "Update with nothing changed restyles nothing")
T.loot.scroll(1)
T.eq(fills, 1, "a step that brings one new item in restyles that one")
style.Fill = nil -- the kit's own again
-- A theme change while elements wait in the pool: they are restyled in
-- the new theme when the game hands them out again, data unchanged.
T.loot.scroll(7)
Themes.Set("neutral")
T.loot.scroll(0)
for _, e in ipairs(T.loot.shownElements()) do
    T.eq(rgb(card(e).color), theme("surface"), "a pooled element shown again after a theme change: the new theme's surface")
    T.eq(edge(e), e:GetElementData().quality == 4 and PURPLE or theme("line2"), "and its edge")
end
Themes.Set("raidsage")
T.loot.close()

---------------------------------------------------------------------------
-- The roll frames and the bonus roll prompt
---------------------------------------------------------------------------
local r1 = T.loot.startRoll(1, { name = "Thunderfury", quality = 4 })
local r2 = T.loot.startRoll(2, { name = "Shiny Hat", quality = 3, canTransmog = true, canNeed = false })
T.check(r1 and r2 and r1 ~= r2, "two roll frames shown")
for _, r in ipairs({ r1, r2 }) do
    T.eq(r.Background.alpha .. r.Border.alpha, "00", r.name .. ": the toast art fades out")
    local c = card(r)
    T.check(c and c:IsVisible(), r.name .. ": a card of Fettle's")
    T.eq(c:GetParent(), r, "a region of the roll frame")
    T.eq(r:GetFrameLevel() .. "/" .. r.Timer:GetFrameLevel(), "1/0",
        "(the real levels: the template sets none, and OnShow puts the timer one under the frame)")
    T.check(bottomInset(c) >= 2 + 8, "the card stops above the timer strip (2 px up, 8 px high), which draws under the frame's regions")
    T.eq(style.edges[r][1].points[1][2], c, "its edges round the card")
    T.eq(font(r.Name), body, r.name .. ": the item name in the body face")
    T.eq(r.Timer.statusBarTexture, "Interface\\Buttons\\WHITE8x8", "a flat timer")
    T.eq(rgb(r.Timer.barColor), theme("accent"), "in accent")
    T.eq(r.Timer.Background.alpha, 1, "on the game's black backing")
    T.eq(r.IconFrame.Border.alpha, 1, "the item's own quality border is the game's")
end
T.eq(edge(r1), PURPLE, "an epic roll's edge")
T.eq(edge(r2), BLUE, "a rare roll's edge")
T.eq(r2.TransmogButton.shown and not r2.GreedButton.shown, true, "the game shows transmog in place of greed")
T.eq(r2.NeedButton.alpha, 0.35, "and greys need, as it does")
buttonsUntouched("rolls shown")
T.loot.rollOn(1, "NeedButton")
T.eq(T.loot.rolled[1], "1:1", "the game's need button rolled")
T.loot.cancelRoll(1)
T.check(not r1:IsShown() and not card(r1):IsVisible(), "the roll ends: frame and card hidden")
-- Roll frames are reused: five rolls with four frames, one waits.
local rolls = {}
for id = 3, 6 do rolls[id] = T.loot.startRoll(id, { name = "Roll " .. id, quality = id == 6 and 4 or 1 }) end
T.eq(#T.loot.container.waitingRolls, 1, "a fifth roll waits")
T.eq(edge(rolls[3]), theme("line2"), "a reused roll frame (it showed an epic) gives a common roll line2")
T.eq(rolls[3], r1, "(the same frame)")
T.loot.cancelRoll(3)
local waited = T.loot.frameForRoll(6)
T.check(waited ~= nil, "the waiting roll is shown by the game")
T.eq(edge(waited), PURPLE, "and styled through the same hook")
T.loot.cancelAll()
T.loot.bonusRoll()
local bf = T.loot.bonus
T.eq(bf.Background.alpha, 0, "the bonus roll's toast art fades out")
T.eq(card(bf):GetParent(), bf, "its card a region of the prompt")
T.check(bf.PromptFrame.Timer:GetFrameLevel() < bf:GetFrameLevel(), "(the game puts its timer under the prompt)")
T.check(bottomInset(card(bf)) >= 6 + 9, "the card stops above the timer strip and its black backing (6 px up, 9 px high)")
T.eq(edge(bf), theme("line2"), "with a line2 edge (no item quality)")
T.eq(font(bf.PromptFrame.InfoFrame.Label) .. "|" .. font(bf.PromptFrame.InfoFrame.Cost), head .. "|" .. body, "its label and cost themed")
T.eq(font(bf.RollingFrame.Label) .. "|" .. font(bf.CurrentCountFrame.Text), head .. "|" .. body, "its rolling label and count themed")
T.eq(bf.PromptFrame.Timer.statusBarTexture, "Interface\\Buttons\\WHITE8x8", "its timer flat")
T.eq(bf.WhiteFade.alpha .. "/" .. bf.RollingFrame.DieIcon.alpha .. "/" .. bf.RollingFrame.LootSpinnerFinalText.alpha,
    "0/0.5/0", "its animated pieces are the game's")
T.loot.bonusDone()
buttonsUntouched("after rolls and a bonus roll")

---------------------------------------------------------------------------
-- In combat: loot, scroll, roll and bonus roll; nothing protected
---------------------------------------------------------------------------
T.enterCombat()
T.loot.open(many(8))
T.loot.scroll(2)
T.loot.lootSlot(3)
T.loot.changeSlot(4)
T.loot.close()
T.loot.startRoll(10, { name = "Combat drop", quality = 4 })
T.loot.rollOn(10, "GreedButton")
T.loot.cancelAll()
T.loot.bonusRoll()
T.loot.bonusDone()
T.eq(#W.secureCalls, 0, "no protected calls in combat from the hooks: " .. table.concat(W.secureCalls, ", "))
T.leaveCombat()

-- The hooks are the only ones, set once; no script hooks, no OnUpdate.
local hookedTables = {}
for tbl, names in pairs(hooked) do
    for name in pairs(names) do hookedTables[#hookedTables + 1] = (tbl == _G and "_G" or tbl == lf.ScrollBox and "ScrollBox" or "?") .. "." .. name end
end
table.sort(hookedTables)
T.eq(table.concat(hookedTables, ","), "ScrollBox.Update,_G.GroupLootContainer_AddFrame",
    "only the scroll box's Update and GroupLootContainer_AddFrame are hooked")
for _, o in ipairs(T.loot.frames) do
    for script in pairs(o.hooks or {}) do T.check(false, "a script hooked on the game's " .. tostring(o.name or o.kind) .. ": " .. script) end
end
T.eq(_G.GroupLootFrame1.scripts.OnShow, _G.GroupLootFrame_OnShow, "the roll frame's captured OnShow is the game's own")
for _, f in ipairs(T.frames) do
    T.check(f.scripts.OnUpdate == nil, "no OnUpdate on any frame (" .. tostring(f.name) .. ")")
end
T.eq(fieldsWritten(), "", "no fields written on the game's frames (secure hooks only)")
T.eq(secretAsked, 0, "no secret quality asked about")

---------------------------------------------------------------------------
-- Theme change
---------------------------------------------------------------------------
T.loot.open(SLOTS)
local r = T.loot.startRoll(20, { name = "Glaive", quality = 4 })
Themes.Set("neutral")
T.eq(font(title), Themes.Font("head"), "a theme change restyles the title")
T.eq(rgb(bd.fill.color), theme("bg"), "and the window's backdrop")
T.eq(rgb(card(T.loot.elementFor(1)).color), theme("surface"), "and the cards")
T.eq(edge(T.loot.elementFor(1)), PURPLE, "the quality edges are given again after the theme's restyle")
T.eq(edge(r), PURPLE, "on the roll frames too")
T.eq(edge(T.loot.elementFor(2)), theme("line2"), "a common item's edge in the new theme's line2")
Themes.Set("raidsage")
T.eq(font(title), head, "and back")

---------------------------------------------------------------------------
-- The game's look, with no reload
---------------------------------------------------------------------------
local printed = #W.printed
setSkin(false)
T.check(not skin.active, "switched off")
T.eq(#W.printed, printed, "no reload note")
T.eq(lf.NineSlice.alpha .. lf.Bg.alpha, "11", "the window's art is back")
T.check(not bd:IsShown(), "its backdrop hidden")
T.eq(title:GetFontObject(), _G.GameFontNormal, "the title follows the game's font object again")
T.eq(font(title) .. "/" .. rgb(title.textColor), GAME_FONT .. "/1,0.82,0", "the game's font and colour")
for _, e in ipairs(T.loot.elements) do if e.NameFrame then
    T.eq(e.NameFrame.alpha .. e.BorderFrame.alpha, "11", "every element's card art back, shown or pooled")
    if card(e) then T.check(not card(e):IsShown() and not style.edges[e][1]:IsShown(), "and no card") end
    T.eq(e.Text:GetFontObject(), _G.GameFontNormal, "its name follows GameFontNormal again")
    if e.QualityText then T.eq(e.QualityText:GetFontObject(), _G.GameFontWhiteTiny2, "its quality label too") end
end end
T.eq(rgb(T.loot.elementFor(1).Text.color), PURPLE, "the game's quality tint is untouched throughout")
for _, f in ipairs(T.loot.rollFrames) do
    T.eq(f.Background.alpha .. f.Border.alpha, "11", "the roll frames' toast art back")
    T.eq(f.Timer.statusBarTexture .. "/" .. rgb(f.Timer.barColor), SKILLS_BAR .. "/1,1,0", "and their timers")
    T.eq(f.Name:GetFontObject(), _G.GameFontNormal, "and their name font")
    T.check(not card(f):IsShown(), "no card")
end
T.eq(bf.Background.alpha .. "/" .. bf.PromptFrame.Timer.statusBarTexture, "1/" .. SKILLS_BAR, "the bonus roll's art and timer back")
T.check(style:IsEmpty(), "nothing left restyled")
-- While off, the hooks do nothing: new and reused elements, new rolls.
T.loot.close()
T.loot.open(many(14))
T.loot.scroll(9)
for _, e in ipairs(T.loot.shownElements()) do
    T.eq(e.NameFrame.alpha, 1, "off: an element shown keeps the game's art")
    T.check(card(e) == nil or not card(e):IsShown(), "and no card")
end
local r9 = T.loot.startRoll(30, { name = "Off roll", quality = 4 })
T.eq(r9.Background.alpha, 1, "off: a roll keeps the game's art")
T.check(style:IsEmpty(), "still nothing restyled")
-- On again, with the window and a roll open.
setSkin(true)
T.check(skin.active, "on again")
checkShown("on again")
T.eq(r9.Background.alpha .. "/" .. edge(r9), "0/" .. PURPLE, "the open roll themed again")
-- Art recorded at an alpha other than the template's: restore gives the
-- template's back.
setSkin(false)
local e1 = T.loot.shownElements()[1]
e1.NameFrame:SetAlpha(0.5)
lf.NineSlice:SetAlpha(0.6)
r9.Border:SetAlpha(0.3)
setSkin(true)
setSkin(false)
T.eq(e1.NameFrame.alpha .. "/" .. lf.NineSlice.alpha .. "/" .. r9.Border.alpha, "1/1/1",
    "restore gives the template's alphas, not the ones read")
setSkin(true)

-- Switching off in combat waits for the end of combat.
T.enterCombat()
setSkin(false)
T.check(skin.active and lf.NineSlice.alpha == 0, "still on in combat")
T.leaveCombat()
T.check(not skin.active and lf.NineSlice.alpha == 1, "off when combat ends")
setSkin(true)

-- A profile with the skin off.
F.DB.CreateProfile("Plain")
F.DB.GetProfile("Plain").Skins = { loot = { enabled = false } }
F.DB.char.override = "Plain"
F.SetProfileChanged()
T.check(not skin.active and lf.NineSlice.alpha == 1, "a profile with the skin off gives the game's look")
F.DB.char.override = nil
F.SetProfileChanged()
T.check(skin.active and lf.NineSlice.alpha == 0, "and back")

-- An error in the skin's hook never reaches the game's code.
local errors = {}
local realHandler = _G.geterrorhandler
_G.geterrorhandler = function() return function(e) errors[#errors + 1] = tostring(e) end end
style.Edges = function() error("skin trouble") end
local ok, err = pcall(T.loot.startRoll, 40, { name = "Trouble", quality = 2 })
local ok2, err2 = pcall(T.loot.scroll, 1)
style.Edges = nil -- the kit's own again
T.check(ok and ok2, "an error in the skin never reaches the game's roll or scroll: " .. tostring(err) .. tostring(err2))
T.check(#errors >= 2 and errors[1]:find("skin trouble"), "it goes to the error handler")
T.check(T.loot.frameForRoll(40) ~= nil, "the game's roll was shown")
_G.geterrorhandler = realHandler
T.eq(fieldsWritten(), "", "no fields written")
T.eq(hookCount[lf.ScrollBox].Update .. hookCount[_G].GroupLootContainer_AddFrame, "11", "each hook set once, through every apply")

---------------------------------------------------------------------------
-- The game's buttons end up exactly as they would with the skin off
---------------------------------------------------------------------------
world({ off = true })
T.check(not skin.active, "(a world with the skin off)")
play()
local offStates = buttonStates()
world()
T.check(skin.active, "(and one with it on)")
play()
local onStates = buttonStates()
T.eq(#onStates, #offStates, "the same buttons")
for i = 1, #offStates do T.eq(onStates[i], offStates[i], "button " .. i .. " as the game left it") end
T.eq(table.concat(T.loot.rolled, ","), "1:1", "the game's roll went through")
buttonsUntouched("after play")

---------------------------------------------------------------------------
-- Secret qualities: never compared, indexed or asked about
---------------------------------------------------------------------------
world()
W.lootSecret = true
ok, err = pcall(T.loot.open, SLOTS)
T.check(ok, "a secret quality in the loot window raises nothing: " .. tostring(err))
T.check(Secret.is(T.loot.elementFor(1):GetElementData().quality), "(the element's quality is a secret)")
for _, e in ipairs(T.loot.shownElements()) do
    T.eq(edge(e), theme("line2"), "a secret quality: the neutral edge")
    T.eq(e.NameFrame.alpha .. "/" .. font(e.Text), "0/" .. body, "and the rest themed as usual")
end
ok, err = pcall(T.loot.startRoll, 1, { name = "Secret epic", quality = 4 })
T.check(ok, "a secret quality on a roll raises nothing: " .. tostring(err))
T.eq(edge(T.loot.frameForRoll(1)), theme("line2"), "a secret roll quality: the neutral edge")
T.eq(secretAsked, 0, "C_Item.GetItemQualityColor never given a secret")
-- Readable again: the same pooled frames take the quality edge.
W.lootSecret = false
T.loot.close()
T.loot.open(SLOTS)
T.eq(edge(T.loot.elementFor(1)), PURPLE, "readable again: the quality edge")

-- No C_Item.GetItemQualityColor (or one that answers nothing): the
-- skin's own quality colours.
world()
C_Item.GetItemQualityColor = nil
T.loot.open(SLOTS)
T.eq(edge(T.loot.elementFor(1)), PURPLE, "no C_Item.GetItemQualityColor: the fallback epic colour")
T.loot.close()
C_Item.GetItemQualityColor = function() return nil end
T.loot.open({ { name = "Hat", quality = 3 } })
T.eq(edge(T.loot.shownElements()[1]), BLUE, "an answer of nil: the fallback rare colour")
T.loot.close()

---------------------------------------------------------------------------
-- A window implicitly protected by another addon's secure frame: looting
-- and rolling in combat make nothing inside it
---------------------------------------------------------------------------
world({ secureChild = true })
T.check((lf:IsProtected()), "the window holds a secure frame: implicitly protected")
T.check(not select(2, lf:IsProtected()), "not explicitly")
T.check(backdropOf(lf) ~= nil, "it was styled out of combat")
T.enterCombat()
T.loot.open(many(7))
T.loot.scroll(2)
T.loot.startRoll(1, { name = "Protected roll", quality = 4 })
T.loot.bonusRoll()
T.eq(#W.secureCalls, 0, "no protected calls: " .. table.concat(W.secureCalls, ", "))
T.check(card(T.loot.shownElements()[1]) ~= nil, "an element (not protected itself) gets its card in combat")
T.leaveCombat()

---------------------------------------------------------------------------
-- WoW Forever's layout
---------------------------------------------------------------------------
world({ forever = true })
T.loot.open(SLOTS)
T.loot.lootSlot(3, true)
T.check(not T.loot.elementFor(3):IsShown() and not card(T.loot.elementFor(3)):IsVisible(),
    "Forever: the slide-out hides the element, and its card with it")
local fr = T.loot.startRoll(1, { name = "Forever epic", quality = 4 })
T.eq(fr.Background.alpha .. "/" .. edge(fr), "0/" .. PURPLE, "Forever: the roll frame themed")
T.check(fr.LootButtonContainer.NeedButton ~= nil, "(its buttons in a container)")
T.loot.rollOn(1, "PassButton")
T.eq(T.loot.rolled[1], "1:0", "Forever: the pass button rolled")
buttonsUntouched("Forever")
T.eq(fieldsWritten(), "", "no fields written")

---------------------------------------------------------------------------
-- The settings tab, at 100% and 130% text
---------------------------------------------------------------------------
local function settingsChecks(label)
    local page = F.settingsPages.Skins
    local tabsSeen, inLoot = {}, false
    local toggle
    for _, e in ipairs(page.options) do
        if e.type == "tab" then
            tabsSeen[#tabsSeen + 1] = e.text
            inLoot = e.text == "Loot"
        elseif inLoot and e.type == "toggle" then
            toggle = e
        end
        if e.tip then T.check(e.tip:find("%.$"), "tip is a sentence: " .. e.tip) end
        if e.type == "text" then T.check(e.text:find("^%u") and e.text:find("%.$"), "text is a sentence: " .. e.text) end
    end
    T.check(table.concat(tabsSeen, ","):find("Loot", 1, true), label .. ": a Loot tab on the Skins page")
    T.eq(toggle and toggle.key, "loot.enabled", label .. ": its on/off switch")
    SlashCmdList.FETTLE("")
    local Options = W.addons.Fettle_Options.ns.Options
    Options.Show("Skins")
    local page2 = Options.pages.Skins
    T.check(page2 and page2.controls.tabs ~= nil, label .. ": page shown with tabs")
    -- Each section opens from the side list (tests/fettle/page_budget.lua
    -- checks that each fits).
    local found = false
    for n, words in ipairs(page2.controls.tabs.labels) do
        Options.subButtons[n]:Click()
        T.eq(page2.controls.tabs.selected, n, ("%s: %s opens"):format(label, words))
        if words == "Loot" then found = true end
    end
    T.check(found, label .. ": the Loot tab is clickable")
end
world()
settingsChecks("100% text")
T.fire("PLAYER_LOGOUT")
T.saveVariables("FettleDB")
T.eq(W.sv.FettleDB.profiles.Default.Skins, nil, "defaults aren't saved")
world({ sv = { FettleDB = { windowText = 1.3 } } })
T.eq(F.Kit.textScale(), 1.3, "text in windows at 130%")
settingsChecks("130% text")

-- A game type or patch without one of the parts the skin looks up
-- (R4-S5): no error, and the rest is styled (the window, its elements,
-- the roll frames and the bonus roll), at apply and at every restyle.
for _, missing in ipairs({ { "TitleContainer" }, { "InfoFrame" }, { "PromptFrame" }, { "RollingFrame" }, { "CurrentCountFrame" } }) do
    local what = missing[1]
    world({ late = true })
    local errs = {}
    local handler = _G.geterrorhandler
    _G.geterrorhandler = function() return function(e) errs[#errs + 1] = tostring(e) end end
    T.strictFrames = false
    lf = T.installLoot({ missing = missing })
    T.strictFrames = true
    T.fire("ADDON_LOADED", "Blizzard_UIPanels_Game")
    T.loot.open(SLOTS)
    Themes.Set("neutral")
    _G.geterrorhandler = handler
    local face = Themes.Font("head")
    T.eq(#errs, 0, "no " .. what .. ": no error (" .. tostring(errs[1]) .. ")")
    T.check(skin.active and lf.NineSlice.alpha == 0 and backdropOf(lf) ~= nil, "no " .. what .. ": the window styled")
    T.check(card(T.loot.elementFor(1)) ~= nil, "no " .. what .. ": its elements get cards")
    T.check(card(T.loot.rollFrames[4]) ~= nil, "no " .. what .. ": the roll frames too")
    T.check(card(T.loot.bonus) ~= nil and T.loot.bonus.Background.alpha == 0, "no " .. what .. ": and the bonus roll")
    if what ~= "TitleContainer" then
        T.eq(font(lf.TitleContainer.TitleText), face, "no " .. what .. ": the title in the heading face")
    end
    if what ~= "RollingFrame" then
        T.eq(font(T.loot.bonus.RollingFrame.Label), face, "no " .. what .. ": the bonus roll's other labels")
    end
end

-- An error the lookups don't foresee, in the window's styling: it goes to
-- the error handler, and the roll frames and the bonus roll are still
-- styled (each frame is styled in a protected call of its own).
world()
do
    local errs = {}
    local handler = _G.geterrorhandler
    _G.geterrorhandler = function() return function(e) errs[#errs + 1] = tostring(e) end end
    style.TextColour = function() error("window trouble") end
    Themes.Set("neutral")
    style.TextColour = nil -- the kit's own again
    _G.geterrorhandler = handler
    local face = Themes.Font("head")
    T.check(#errs >= 1 and errs[1]:find("window trouble", 1, true), "the window's error goes to the error handler")
    T.eq(font(T.loot.rollFrames[1].Name) .. " " .. font(T.loot.bonus.RollingFrame.Label), Themes.Font("body") .. " " .. face,
        "the roll frames and the bonus roll still take the new theme")
end

-- The same for an error in each of the other frames: the loot elements,
-- a roll frame and the bonus roll. Each goes to the error handler,
-- restyling never raises (ns.RestyleLoot called directly), and every
-- other frame takes the new theme.
local function failIn(label, broken)
    world()
    T.loot.open(SLOTS)
    local errs = {}
    local handler = _G.geterrorhandler
    _G.geterrorhandler = function() return function(e) errs[#errs + 1] = tostring(e) end end
    local kitFont = style.Font
    style.Font = function(self, fs, ...)
        if fs == broken() then error(label .. " trouble") end
        return kitFont(self, fs, ...)
    end
    Themes.Set("neutral")
    local ok, err = pcall(ns.RestyleLoot)
    style.Font = nil -- the kit's own again
    _G.geterrorhandler = handler
    local head, body = Themes.Font("head"), Themes.Font("body")
    T.check(ok, label .. ": restyling never raises: " .. tostring(err))
    T.check(#errs >= 1 and errs[1]:find(label .. " trouble", 1, true), label .. ": the error goes to the error handler")
    local parts = {
        { "the title", lf.TitleContainer.TitleText, head },
        { "an element", T.loot.elementFor(1).Text, body },
        { "roll frame 1", T.loot.rollFrames[1].Name, body },
        { "roll frame 2", T.loot.rollFrames[2].Name, body },
        { "the bonus roll", T.loot.bonus.PromptFrame.InfoFrame.Label, head },
    }
    for _, part in ipairs(parts) do
        if part[2] ~= broken() then T.eq(font(part[2]), part[3], label .. ": " .. part[1] .. " still takes the new theme") end
    end
end
failIn("elements", function() return T.loot.elementFor(1).Text end)
failIn("roll", function() return T.loot.rollFrames[1].Name end)
failIn("bonus", function() return T.loot.bonus.RollingFrame.Label end)

-- A client with no loot frames at all: loads, waits, never errors.
world({ late = true })
T.check(not skin.active, "no frames: nothing applied")
ok, err = pcall(Themes.Set, "neutral")
T.check(ok, "a theme change without the frames doesn't error: " .. tostring(err))

T.done("skins_loot")
