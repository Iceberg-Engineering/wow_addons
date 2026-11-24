-- Skins (roadmap 4.7): the character panel skin, on a mock of the live
-- 12.x CharacterFrame (tests/lib/character.lua). A themed panel and tabs,
-- the game's frame art faded, item slots with a thin quality border that
-- follows the game's own slot updates (secret qualities included), stats
-- fonts, the reputation and currency lists restyled through their
-- ScrollBox's initialized-frame callback on every reuse; nothing moved,
-- scaled or written on the game's frames, nothing protected in combat,
-- the slot buttons' behaviour untouched, and the game's look back without
-- a reload. Also: the quality option, a late Blizzard_TokenUI, theme and
-- profile changes, and the settings tab at 100% and 130% text.
local T = dofile("tests/lib/wow.lua")
dofile("tests/lib/character.lua")(T)
local W, F, ns, skin, style, host, Themes, C, cf

local GAME_FONT = "Fonts\\FRIZQT__.TTF"
local WHITE = "Interface\\Buttons\\WHITE8x8"
local REP_BAR = "Interface\\PaperDollInfoFrame\\UI-Character-Skills-Bar"

local function settingsStub()
    _G.Settings = {
        RegisterCanvasLayoutCategory = function(frame, name) return { frame = frame, name = name } end,
        RegisterAddOnCategory = function() end,
    }
end

-- Secure hooks may add to the game's tables; nothing else may. The hook
-- runs as addon code (its protected calls in combat are recorded), after
-- the game's own secure code.
local hooked, hookCount
local function trackHooks()
    hooked, hookCount = {}, {}
    local realHook = _G.hooksecurefunc
    _G.hooksecurefunc = function(tbl, name, fn)
        if type(tbl) == "string" then tbl, name, fn = _G, tbl, name end
        hooked[tbl] = hooked[tbl] or {}
        hooked[tbl][name] = true
        hookCount[tbl] = hookCount[tbl] or {}
        hookCount[tbl][name] = (hookCount[tbl][name] or 0) + 1
        return realHook(tbl, name, function(...) return T.insecure(fn, ...) end)
    end
end

-- The mock's own state on a widget (what the client keeps in C).
local MOCK = {}
for k in ([[shown parent points width height scale clicks scripts hooks events id attributes secretAspects
    text font textColor color desaturated texture atlas texCoord alpha min max value vscroll level strata checked
    enabled mouse statusBarTexture barTexture barColor layer children kind name protected template fontObject]]):gmatch("%S+") do
    MOCK[k] = true
end
local function fieldsWritten()
    local bad = {}
    for _, f in ipairs(C.frames) do
        local keys = C.keys[f]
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

local function data()
    W.equipment = {
        [1] = { id = 100, quality = 4, icon = "helm" },
        [5] = { id = 101, quality = 3, icon = "chest" },
        [4] = { id = 103, quality = 1, icon = "shirt" },
        [16] = { id = 102, quality = 2, icon = "sword" },
    }
    W.factions = {
        { header = true, name = "The War Within" },
        { name = "Council of Dornogal", standing = "Friendly", colour = { 0, 0.6, 0.1 }, value = 1500 },
        { sub = true, name = "The Severed Threads", standing = "Neutral", colour = { 0.75, 0.75, 0 } },
        { name = "The Assembly of the Deeps", standing = "Honored", colour = { 0, 0.6, 0.1 } },
        { header = true, name = "Guild", collapsed = true },
    }
    W.currencies = {
        { header = true, name = "Dungeon and Raid" },
        { name = "Valorstones", quantity = 500, icon = 1 },
        { name = "Ancient Coins", quantity = 0, icon = 2 },
        { sub = true, name = "Season 3" },
        { name = "Flightstones", quantity = 10, icon = 3 },
    }
end

-- A fresh world with the character panel installed before Fettle loads.
-- opts: as for T.installCharacterFrame; opts.secureChild: an addon's
-- secure button on the panel (the panel is then implicitly protected).
local function world(opts)
    opts = opts or {}
    T.reset()
    settingsStub()
    T.installTooltip()
    trackHooks()
    W = T.world
    T.implicitProtection = true
    data()
    if opts.sv then W.sv = opts.sv end
    C = T.installCharacterFrame(opts)
    cf = C.frame
    if opts.secureChild then
        local b = T.newObject("Button", "SomeAddonSecureButton", cf)
        b.protected = true
    end
    if opts.before then opts.before() end
    T.addon("Fettle_Options")
    T.addon("Fettle_Skins")
    F = T.loadAddon("Fettle", { modulesOn = true })
    Themes = F.Themes
    T.login()
    T.strictFrames = true
    ns = W.addons.Fettle_Skins.ns
    host = ns.host
    skin = ns.Skins.byId.character
    style = skin.style
end

local function font(fs) return (fs:GetFont()) end
local function size(fs) return select(2, fs:GetFont()) end
local function rgb(c) return table.concat({ c[1], c[2], c[3] }, ",") end
local function theme(token)
    local r, g, b = host:Color(token)
    return table.concat({ r, g, b }, ",")
end
local function quality(q)
    local r, g, b = C_Item.GetItemQualityColor(q)
    return table.concat({ r, g, b }, ",")
end
-- Textures another addon made (not Fettle's, not the game's).
local foreign = {}
-- The textures of Fettle's on a game frame (any region the game didn't make).
local function ours(f)
    local out = {}
    for _, r in ipairs({ f:GetRegions() }) do
        if not C.keys[r] and not foreign[r] then out[#out + 1] = r end
    end
    return out
end
local function oursIn(f, layer)
    local out = {}
    for _, r in ipairs(ours(f)) do
        if r.layer == layer then out[#out + 1] = r end
    end
    return out
end
-- All of Fettle's textures on f show, in one colour.
local function edgeColour(f)
    local list = ours(f)
    if #list == 0 then return "none" end
    local first
    for _, t in ipairs(list) do
        if not t:IsShown() then return "hidden" end
        local c = rgb(t.color)
        if first and c ~= first then return "mixed" end
        first = c
    end
    return first
end
local function slot(name) return C.slots[name] end
local function rows(box)
    local out = {}
    for _, r in ipairs(box.rows) do out[#out + 1] = r end
    return out
end
local function rowOf(box, kind)
    for _, r in ipairs(box.rows) do
        local s = C.rowState[r]
        if s and s.data and ((kind == "header" and s.data.header) or (kind == "sub" and s.data.sub)
            or (kind == "entry" and not s.data.header and not s.data.sub)) then
            return r
        end
    end
end
local function countOurs()
    local n = 0
    for _, f in ipairs(T.frames) do
        if (f.kind == "Texture" or f.kind == "Frame") and not C.keys[f] then n = n + 1 end
    end
    return n
end

-- Another addon's textures on two slots' BACKGROUND layer, made before
-- the skin applies.
local addonTex = {}
world({ secureChild = true, before = function()
    addonTex.head = C.slots.CharacterHeadSlot:CreateTexture(nil, "BACKGROUND")
    addonTex.head.alpha = 0.7
    addonTex.weapon = C.slots.CharacterMainHandSlot:CreateTexture(nil, "BACKGROUND")
    addonTex.weapon.alpha = 0.7
    foreign[addonTex.head], foreign[addonTex.weapon] = true, true
end })
T.eq(F.Modules.state.Skins.status, "loaded", "module loaded")
T.check(skin ~= nil and skin.active, "the character panel skin is on by default and active")
T.eq(table.concat(skin.addon, ","), "Blizzard_UIPanels_Game,Blizzard_TokenUI", "it waits for the panel's and the currency list's addons")
local any, explicit = cf:IsProtected()
T.check(any and not explicit, "an addon's secure button on it makes the panel implicitly protected; it is themed all the same")

---------------------------------------------------------------------------
-- The panel: themed backdrop and border, the game's art faded
---------------------------------------------------------------------------
local pointsBefore, widthBefore = #cf.points, cf.width
local bg = oursIn(cf, "BACKGROUND")
T.eq(#bg, 1, "one themed fill on the panel")
T.eq(rgb(bg[1].color), theme("bg"), "in the theme's background colour")
local p1, p2 = bg[1].points[1], bg[1].points[2]
T.check(p1[1] == "TOPLEFT" and p1[2] == cf and p1[4] == 0 and p1[5] == 0 and p2[1] == "BOTTOMRIGHT" and p2[2] == cf
    and p2[4] == 0 and p2[5] == 0, "covering the panel")
T.eq(#oursIn(cf, "OVERLAY"), 4, "and a 1 px border")
T.eq(rgb(oursIn(cf, "OVERLAY")[1].color), theme("line2"), "in the line colour")
T.eq(next(cf.hooks), nil, "no script hooked on the panel")
for _, key in ipairs({ "NineSlice", "Bg", "TopTileStreaks", "Background", "PortraitContainer" }) do
    T.eq(cf[key].alpha, 0, "the game's " .. key .. " fades out")
end
T.eq(cf.Inset.Bg.alpha .. cf.Inset.NineSlice.alpha .. cf.InsetRight.Bg.alpha .. cf.InsetRight.NineSlice.alpha, "0000",
    "and the insets' backgrounds and borders")
T.eq(font(cf.TitleContainer.TitleText), Themes.Font("head"), "the title in the theme's heading face")
T.eq(size(cf.TitleContainer.TitleText), 12, "at the game's size")
T.eq(cf.CloseButton.alpha, 1, "the close button is left alone")

---------------------------------------------------------------------------
-- The paper doll: opened through the game's ToggleCharacter
---------------------------------------------------------------------------
C.toggle("PaperDollFrame")
T.check(cf:IsShown() and PaperDollFrame:IsShown(), "the game opened its panel")
T.eq(cf.width, 540, "the game sized it (expanded with the stats pane)")
T.eq(#cf.points, pointsBefore, "the panel isn't moved")
T.eq(cf.scale, nil, "or scaled")
T.eq(cf:GetParent(), UIParent, "or reparented")
T.check(widthBefore ~= cf.width, "(its width is the game's to change)")

-- Tabs: the game's art faded, Fettle's fill; the shown tab stands out.
local tab1, tab2, tab3 = CharacterFrameTab1, CharacterFrameTab2, CharacterFrameTab3
for _, t in ipairs({ tab1, tab2, tab3 }) do
    for _, k in ipairs({ "Left", "Middle", "Right", "LeftActive", "MiddleActive", "RightActive", "LeftHighlight" }) do
        T.eq(t[k].alpha, 0, "the tab's " .. k .. " fades out")
    end
    T.eq(font(t.Text), GAME_FONT, "the tab text keeps the game's font (the client swaps it on hover)")
end
local function tabFill(t) return oursIn(t, "BACKGROUND")[1] end
T.eq(rgb(tabFill(tab1).color), theme("surface"), "the shown tab in the surface colour")
T.eq(rgb(tabFill(tab2).color), theme("bg"), "the others in the background colour")
T.eq(#ours(tab1), 6, "a fill, four border lines and a hover glow per tab")
local glow = oursIn(tab1, "HIGHLIGHT")[1]
T.check(glow and glow.color[4] < 0.5 and rgb(glow.color) == theme("text"), "a faint hover glow on the tab's highlight layer")

-- The model's frame art; the model and its race background stay.
for _, t in ipairs(C.innerBorder) do T.eq(t.alpha, 0, "the inner border fades out: " .. t.name) end
T.eq(CharacterModelFrameBackgroundTopLeft.alpha, 1, "the race background stays")
T.eq(font(CharacterLevelText), Themes.Font("body"), "the level line in the body face")

-- The stats pane, as the game's PaperDollFrame_UpdateStats laid it out.
T.eq(#C.statLines, 3, "the game made a line per stat")
for _, line in ipairs(C.statLines) do
    T.eq(font(line.Label), Themes.Font("body"), "stat label in the body face")
    T.eq(font(line.Value), Themes.Font("body"), "stat value in the body face")
    T.eq(line.Label:GetFontObject(), GameFontNormalSmall, "the font object remembered")
    T.eq(line.Background.alpha, 0, "the stripe fades out")
end
T.eq(rgb(C.statLines[2].Label.textColor), "1,0.82,0", "stat labels keep the game's colour")
local pane = CharacterStatsPane
for _, key in ipairs({ "ItemLevelCategory", "AttributesCategory", "EnhancementsCategory" }) do
    T.eq(font(pane[key].Title), Themes.Font("bodyBold"), "category title in the bold face: " .. key)
    T.eq(rgb(pane[key].Title.textColor), theme("accent"), "in the accent colour")
    T.eq(pane[key].Background.alpha, 0, "its title art fades out")
end
T.eq(font(pane.ItemLevelFrame.Value) .. "/" .. size(pane.ItemLevelFrame.Value), Themes.Font("head") .. "/15",
    "item level in the heading face at the game's size")
T.eq(rgb(pane.ItemLevelFrame.Value.textColor), "0.64,0.21,0.93", "in the game's item level colour")
T.eq(pane.ClassBackground.alpha, 0, "the class background fades out")

-- Item slots: the slot frame faded, a thin border in the quality colour.
local head, shirt, neck, mainHand = slot("CharacterHeadSlot"), slot("CharacterShirtSlot"), slot("CharacterNeckSlot"),
    slot("CharacterMainHandSlot")
T.eq(_G.CharacterHeadSlotFrame.alpha, 0, "the slot frame fades out")
T.eq(head.NormalTexture.alpha, 0, "and the button's rim")
T.eq(head.icon.alpha, 1, "the icon stays")
T.eq(head.icon.texture, "helm", "showing what the game set")
local ends = 0
for _, r in ipairs({ mainHand:GetRegions() }) do
    if r.layer == "BACKGROUND" and C.keys[r] then
        ends = ends + 1
        T.eq(r.alpha, 0, "a weapon slot's end piece fades out")
    end
end
T.eq(ends, 2, "(a weapon slot's frame and end piece)")
T.eq(addonTex.head.alpha, 0.7, "another addon's texture on a slot is left alone")
T.eq(#ours(head), 4, "four border lines on the slot")
T.eq(edgeColour(head), quality(4), "an epic helm: a purple border")
T.eq(edgeColour(mainHand), quality(2), "an uncommon weapon: green")
T.eq(edgeColour(shirt), theme("line2"), "a common shirt: the plain line colour")
T.eq(edgeColour(neck), theme("line2"), "an empty slot: the plain line colour")
T.eq(head.IconBorder.alpha, 0, "the game's own quality border fades out")
T.check(head.IconBorder:IsShown(), "(the game still shows and colours it)")

-- The game updates a slot (equipment changed): the border follows, from
-- the hook on the slot's own SetItemButtonQuality.
C.equip(1, { id = 200, quality = 3, icon = "helm2" })
T.eq(edgeColour(head), quality(3), "a new rare helm: blue at once")
C.equip(1, nil)
T.eq(edgeColour(head), theme("line2"), "taken off: the plain line colour")
T.eq(head.icon.texture, "Interface\\Paperdoll\\UI-PaperDoll-Slot-CharacterHeadSlot", "the game's empty slot art")
C.equip(1, { id = 201, quality = 4, icon = "helm3" })
T.eq(edgeColour(head), quality(4), "put on again: purple")
-- A secret quality (item data the client hides): never read, compared or
-- used as a key; the plain line colour, no error.
C.equip(1, { id = 202, quality = T.Secret.new(4), icon = "helm4" })
T.eq(edgeColour(head), theme("line2"), "a secret quality: the plain line colour, without an error")
T.check(head.IconBorder:IsShown(), "the game still shows its own border for it")
T.eq(hookCount[head].SetItemButtonQuality, 1, "one secure hook on the slot's own SetItemButtonQuality")
T.eq(hooked[ItemButtonMixin], nil, "never on the mixin table (copied onto each button when it was made)")

-- The slot buttons' behaviour is the game's.
for _, b in ipairs(C.slots) do
    T.eq(next(b.hooks), nil, "no script hooked on " .. b.name)
    T.eq(next(b.attributes), nil, "no attribute set on " .. b.name)
    T.eq(b.protected, nil, "not made protected: " .. b.name)
end
head:Click()
T.eq(C.clicked, 1, "a click on a slot reaches the game's own handler")

---------------------------------------------------------------------------
-- The reputation and currency lists, through their ScrollBoxes
---------------------------------------------------------------------------
C.toggle("ReputationFrame")
T.eq(rgb(tabFill(tab2).color), theme("surface"), "switching tab: the reputation tab is now the shown one")
T.eq(rgb(tabFill(tab1).color), theme("bg"), "and the character tab not")
C.reputation()
local repBox = ReputationFrame.ScrollBox
local rh, re, rs = rowOf(repBox, "header"), rowOf(repBox, "entry"), rowOf(repBox, "sub")
T.eq(rh.Left.alpha .. rh.Middle.alpha, "00", "a header's bar art fades out")
T.eq(rh.Right.alpha, 1, "but not its right end, which carries the collapse arrow")
T.eq(rh.Right.atlas, "Options_ListExpand_Right_Expanded", "as the game set it")
T.eq(font(rh.Name), Themes.Font("bodyBold"), "header text in the bold face")
T.eq(rgb(oursIn(rh, "BACKGROUND")[1].color), theme("surface"), "a flat fill behind the header")
T.eq(font(re.Content.Name), Themes.Font("body"), "a faction's name in the body face")
local bar = re.Content.ReputationBar
T.eq(bar.LeftTexture.alpha .. bar.RightTexture.alpha, "00", "the bar's frame art fades out")
T.eq(bar.statusBarTexture, WHITE, "a flat fill")
T.eq(rgb(bar.barColor), "0,0.6,0.1", "in the game's standing colour")
T.eq(font(bar.BarText), Themes.Font("body"), "the standing in the body face")
T.eq(font(rs.Content.Name), Themes.Font("body"), "a subheader (an entry template) too")
T.eq(edgeColour(re), "none", "no textures added to entries")

-- Reuse: the list laid out again with other data; the pooled rows are
-- initialized again and restyled; new rows from the callback alone.
local reused = re
reused.Content.Name:SetFontObject(GameFontHighlight) -- the game gives it back its font object
W.factions = {
    { name = "The Assembly of the Deeps", standing = "Hated", colour = { 0.8, 0.13, 0.13 } },
    { header = true, name = "Classic" },
    { header = true, name = "Burning Crusade" },
    { header = true, name = "Wrath" },
    { name = "Argent Crusade", standing = "Revered", colour = { 0, 0.6, 0.1 } },
    { name = "Kirin Tor", standing = "Exalted", colour = { 0, 0.6, 0.1 } },
    { name = "Ebon Blade", standing = "Honored", colour = { 0, 0.6, 0.1 } },
}
local madeBefore = #C.made
C.reputation()
T.check(#C.made > madeBefore, "the game made new rows for the longer list")
local reusedFor = C.rowState[reused].data
T.check(reused:IsShown() and reusedFor.name ~= "Council of Dornogal", "a pooled row reused for another faction")
T.eq(font(reused.Content.Name), Themes.Font("body"), "restyled on reuse (its font object given back by the game)")
T.eq(rgb(reused.Content.ReputationBar.barColor), rgb(reusedFor.colour), "with the new faction's standing colour")
T.eq(reused.Content.ReputationBar.statusBarTexture, WHITE, "and the flat fill")
for i = madeBefore + 1, #C.made do
    local r = C.made[i]
    if rawget(r, "Name") then
        T.eq(font(r.Name), Themes.Font("bodyBold"), "a new header styled by the list's callback")
        T.check(oursIn(r, "BACKGROUND")[1] and oursIn(r, "BACKGROUND")[1]:IsShown(), "with its fill")
    else
        T.eq(r.Content.ReputationBar.statusBarTexture, WHITE, "a new faction's bar styled by the list's callback")
    end
end
for _, r in ipairs(rows(repBox)) do
    if C.rowState[r].data.standing == "Hated" then
        T.eq(rgb(r.Content.ReputationBar.barColor), "0.8,0.13,0.13", "a hated faction's bar keeps the game's red")
    end
end
T.eq(table.concat((function()
    local n = {}
    for owner in pairs(C.callbacks[repBox].OnInitializedFrame) do n[#n + 1] = type(owner) end
    return n
end)(), ","), "table", "one initialized-frame callback on the list, with an owner of Fettle's")

C.toggle("TokenFrame")
C.tokens()
local tokBox = TokenFrame.ScrollBox
local th, te, ts = rowOf(tokBox, "header"), rowOf(tokBox, "entry"), rowOf(tokBox, "sub")
T.eq(th.Left.alpha .. th.Middle.alpha .. th.Right.alpha, "001", "the currency header's art fades out, its arrow end stays")
T.eq(font(th.Name), Themes.Font("bodyBold"), "its text in the bold face")
T.eq(font(te.Content.Name) .. "|" .. font(te.Content.Count), Themes.Font("body") .. "|" .. Themes.Font("body"),
    "a currency's name and count in the body face")
T.eq(font(ts.Text), Themes.Font("bodyBold"), "a currency subheader in the bold face")
for _, r in ipairs(rows(tokBox)) do
    local d = C.rowState[r].data
    if d.quantity == 0 then T.eq(rgb(r.Content.Name.textColor), "0.5,0.5,0.5", "none held: the game's grey stays") end
end

---------------------------------------------------------------------------
-- In combat: the game's updates go through the hooks; nothing protected,
-- nothing made inside a protected frame
---------------------------------------------------------------------------
T.enterCombat()
C.toggle("PaperDollFrame")
T.eq(rgb(tabFill(tab1).color), theme("surface"), "a tab switched in combat")
C.equip(16, { id = 300, quality = 4, icon = "sword2" })
T.eq(edgeColour(mainHand), quality(4), "a weapon swapped in combat: its border follows")
W.stats[#W.stats + 1] = { "Haste", "20%" }
C.stats()
T.eq(#C.statLines, 4, "a stat line added by the game in combat")
T.eq(font(C.statLines[4].Label), Themes.Font("body"), "is themed by the stats hook")
C.toggle("ReputationFrame")
-- New headers that hold a protected frame (implicitly protected): their
-- fill waits for the end of combat.
C.protectNewHeaders = true
local before = #C.made
for i = 1, 3 do table.insert(W.factions, 1, { header = true, name = "Combat header " .. i }) end
C.reputation()
C.protectNewHeaders = false
local lockedRow
for i = before + 1, #C.made do
    if rawget(C.made[i], "Name") then lockedRow = C.made[i] end
end
T.check(lockedRow and select(1, lockedRow:IsProtected()), "a new header row is implicitly protected")
T.eq(font(lockedRow.Name), Themes.Font("bodyBold"), "its text is themed at once")
T.eq(lockedRow.Left.alpha, 0, "and its art faded")
T.eq(#ours(lockedRow), 0, "but nothing is made inside it in combat")
T.eq(#W.secureCalls, 0, "no protected calls in combat: " .. table.concat(W.secureCalls, ", "))
T.leaveCombat()
T.eq(#oursIn(lockedRow, "BACKGROUND"), 1, "its fill is made when combat ends")
T.check(oursIn(lockedRow, "BACKGROUND")[1]:IsShown(), "and shown")

---------------------------------------------------------------------------
-- The quality option
---------------------------------------------------------------------------
local page = F.settingsPages.Skins
local db = host:GetDB()
C.toggle("PaperDollFrame")
C.equip(1, { id = 400, quality = 4, icon = "helm5" })
db.character.quality = false
page.onChange(host, "character.quality", false)
T.eq(edgeColour(head), theme("line2"), "quality borders off: the plain line colour")
T.eq(head.IconBorder.alpha, 1, "and the game's own quality border back")
C.equip(1, { id = 401, quality = 3, icon = "helm6" })
T.eq(head.IconBorder.alpha, 1, "staying back through the game's updates")
T.eq(edgeColour(head), theme("line2"), "with the plain border")
db.character.quality = true
page.onChange(host, "character.quality", true)
T.eq(edgeColour(head), quality(3), "on again: the quality colour, from what the game shows now")
T.eq(head.IconBorder.alpha, 0, "and the game's border faded again")

---------------------------------------------------------------------------
-- Theme change
---------------------------------------------------------------------------
Themes.Set("neutral")
T.eq(rgb(oursIn(cf, "BACKGROUND")[1].color), theme("bg"), "a theme change recolours the panel")
T.eq(rgb(tabFill(tab1).color), theme("surface"), "and the tabs")
T.eq(font(C.statLines[1].Label), Themes.Font("body"), "and the fonts")
T.eq(rgb(oursIn(rh, "BACKGROUND")[1].color), theme("surface"), "and the list headers")
Themes.Set("raidsage")

---------------------------------------------------------------------------
-- The game's look, with no reload
---------------------------------------------------------------------------
local printed = #W.printed
local textures = countOurs()
db.character.enabled = false
page.onChange(host, "character.enabled", false)
T.check(not skin.active, "switched off")
T.eq(#W.printed, printed, "no reload note")
for _, key in ipairs({ "NineSlice", "Bg", "TopTileStreaks", "Background", "PortraitContainer" }) do
    T.eq(cf[key].alpha, 1, "the game's " .. key .. " is back")
end
T.eq(cf.Inset.Bg.alpha .. cf.Inset.NineSlice.alpha, "11", "the inset's art back")
T.eq(edgeColour(cf), "hidden", "Fettle's panel fill and border hidden")
T.eq(cf.TitleContainer.TitleText:GetFontObject(), GameFontNormal, "the title follows its font object again")
T.eq(font(cf.TitleContainer.TitleText), GAME_FONT, "in the game's font")
for _, t in ipairs({ tab1, tab2, tab3 }) do
    T.eq(t.Left.alpha .. t.LeftActive.alpha, "11", "a tab's art back")
    T.eq(t.LeftHighlight.alpha, 0.4, "its hover art at the template's 0.4")
    T.eq(edgeColour(t), "hidden", "Fettle's tab fill hidden")
end
for _, b in ipairs(C.slots) do
    T.eq(_G[b.name .. "Frame"].alpha .. b.NormalTexture.alpha .. b.IconBorder.alpha, "111", "a slot's art back: " .. b.name)
    T.eq(edgeColour(b), "hidden", "its border hidden")
end
for _, t in ipairs(C.innerBorder) do T.eq(t.alpha, 1, "the inner border back") end
T.eq(addonTex.weapon.alpha, 0.7, "a texture faded on a weapon slot gets the alpha it had, not 1")
for _, line in ipairs(C.statLines) do
    T.eq(font(line.Label), GAME_FONT, "stat labels in the game's font")
    T.eq(line.Label:GetFontObject(), GameFontNormalSmall, "following their font object")
    T.eq(line.Background.alpha, 0.3, "stripes at the template's 0.3")
end
T.eq(pane.ItemLevelFrame.Background.alpha, 0.3, "the item level stripe at 0.3")
T.eq(rgb(pane.AttributesCategory.Title.textColor), "1,1,1", "category titles in the game's colour")
for _, r in ipairs(C.made) do
    if rawget(r, "Content") then
        T.eq(font(r.Content.Name), GAME_FONT, "list rows in the game's font")
        local b = rawget(r.Content, "ReputationBar")
        if b then
            T.eq(b.statusBarTexture, REP_BAR, "a reputation bar's own fill back")
            T.eq(b.LeftTexture.alpha, 1, "and its frame art")
        end
    elseif rawget(r, "Left") then
        T.eq(r.Left.alpha .. r.Middle.alpha, "11", "a header's art back")
        T.eq(edgeColour(r) == "hidden" or edgeColour(r) == "none", true, "its fill hidden")
    end
end
T.eq(rgb(reused.Content.ReputationBar.barColor), rgb(C.rowState[reused].data.colour), "the bars keep the game's current colour (never recorded)")
T.check(style:IsEmpty(), "nothing left restyled")
-- While off the hooks do nothing.
C.equip(1, { id = 402, quality = 4, icon = "helm7" })
T.eq(edgeColour(head), "hidden", "the slot hook leaves the game's look while off")
T.eq(head.IconBorder.alpha, 1, "and its border")
C.toggle("ReputationFrame")
C.reputation()
T.eq(font(rowOf(repBox, "entry").Content.Name), GAME_FONT, "the list callback leaves rows alone while off")
-- On again: everything back, Fettle's textures reused.
db.character.enabled = true
page.onChange(host, "character.enabled", true)
T.eq(countOurs(), textures, "switched on again: Fettle's textures reused, none made")
T.eq(cf.NineSlice.alpha, 0, "the game's art faded again")
T.eq(edgeColour(head), quality(4), "slot borders from what the game shows now")
T.eq(font(rowOf(repBox, "entry").Content.Name), Themes.Font("body"), "list rows themed again")
T.eq(rowOf(repBox, "entry").Content.ReputationBar.statusBarTexture, WHITE, "and their bars")

-- Switching off in combat waits for the end of combat.
T.enterCombat()
db.character.enabled = false
page.onChange(host, "character.enabled", false)
T.check(skin.active, "still on in combat")
T.leaveCombat()
T.check(not skin.active and cf.NineSlice.alpha == 1, "off when combat ends")
db.character.enabled = true
page.onChange(host, "character.enabled", true)

-- A profile with the skin off gives the game's look; back again.
F.DB.CreateProfile("Plain")
F.DB.GetProfile("Plain").Skins = { character = { enabled = false } }
F.DB.char.override = "Plain"
F.SetProfileChanged()
T.check(not skin.active and cf.NineSlice.alpha == 1, "a profile with the skin off gives the game's look")
F.DB.char.override = nil
F.SetProfileChanged()
T.check(skin.active and cf.NineSlice.alpha == 0, "and back")

-- An error in a hook is caught; the game's update has done its work.
local errors = {}
local realHandler = _G.geterrorhandler
_G.geterrorhandler = function() return function(e) errors[#errors + 1] = tostring(e) end end
local realColour = host.Color
host.Color = function() error("skin trouble") end
C.toggle("PaperDollFrame")
local ok, err = pcall(C.equip, 1, { id = 500, quality = 2, icon = "helm8" })
host.Color = realColour
_G.geterrorhandler = realHandler
T.check(ok, "an error in the skin never reaches the game's update: " .. tostring(err))
T.check(#errors >= 1 and errors[1]:find("skin trouble"), "it goes to the error handler")
T.eq(head.icon.texture, "helm8", "the game's update did its work")

-- Nothing written on the game's frames; hooks once each.
T.eq(fieldsWritten(), "", "no fields written on the game's frames (secure hooks only)")
T.eq(#W.secureCalls, 0, "no protected calls")
T.eq(hookCount[cf].RefreshDisplay, 1, "one secure hook on CharacterFrame:RefreshDisplay, through every apply")
T.eq(hookCount[_G].PaperDollFrame_UpdateStats, 1, "one on PaperDollFrame_UpdateStats")
for _, b in ipairs(C.slots) do
    T.eq(hookCount[b].SetItemButtonQuality, 1, "one on each slot's SetItemButtonQuality: " .. b.name)
end
local n = 0
for _ in pairs(C.callbacks[repBox].OnInitializedFrame) do n = n + 1 end
T.eq(n, 1, "one callback on the reputation list, through every apply")
for _, f in ipairs(T.frames) do
    T.check(f.scripts.OnUpdate == nil, "no OnUpdate on any frame (" .. tostring(f.name) .. ")")
end

---------------------------------------------------------------------------
-- The settings tab
---------------------------------------------------------------------------
local tabs, toggles = {}, {}
for _, e in ipairs(page.options) do
    if e.type == "tab" then tabs[#tabs + 1] = e.text end
    if e.type == "toggle" then toggles[#toggles + 1] = e.key end
    if e.tip then T.check(e.tip:find("^%u") and e.tip:find("%.$"), "tip is a sentence: " .. e.tip) end
    if e.type == "text" then T.check(e.text:find("^%u") and e.text:find("%.$"), "text is a sentence: " .. e.text) end
end
local has = {}
for _, t in ipairs(tabs) do has[t] = true end
T.check(has["Character panel"], "the skin has its own tab")
local keys = table.concat(toggles, ",")
T.check(keys:find("character.enabled", 1, true) and keys:find("character.quality", 1, true), "with its switch and the quality option")

local function opensAll(label)
    SlashCmdList.FETTLE("")
    local Options = W.addons.Fettle_Options.ns.Options
    Options.Show("Skins")
    local shown = Options.pages.Skins
    T.check(shown and shown.controls.tabs ~= nil, label .. ": page shown with tabs")
    -- Each section opens from the side list (tests/fettle/page_budget.lua
    -- checks that each fits).
    local seen = false
    for n, words in ipairs(shown.controls.tabs.labels) do
        Options.subButtons[n]:Click()
        T.eq(shown.controls.tabs.selected, n, ("%s: %s opens"):format(label, words))
        if words == "Character panel" then seen = true end
    end
    T.check(seen, label .. ": the Character panel tab shown")
end
opensAll("100% text")

T.fire("PLAYER_LOGOUT")
T.saveVariables("FettleDB")
T.eq(W.sv.FettleDB.profiles.Default.Skins, nil, "defaults aren't saved")

world({ sv = { FettleDB = { windowText = 1.3 } } })
T.eq(F.Kit.textScale(), 1.3, "text in windows at 130%")
opensAll("130% text")

---------------------------------------------------------------------------
-- Blizzard_TokenUI loaded after the panel: its list is hooked when it loads
---------------------------------------------------------------------------
world({ noTokens = true })
T.check(skin.active, "applied without the currency list")
local tok = C.installTokens()
T.fire("ADDON_LOADED", "Blizzard_TokenUI")
C.toggle("TokenFrame")
C.tokens()
T.eq(font(rowOf(tok.ScrollBox, "entry").Content.Name), Themes.Font("body"), "the late currency list is themed")
T.eq(hookCount[cf].RefreshDisplay, 1, "the panel's hook not doubled by the second apply")
T.eq(fieldsWritten(), "", "no fields written")

---------------------------------------------------------------------------
-- No character panel at all: loads, waits, never errors
---------------------------------------------------------------------------
T.reset()
settingsStub()
T.installTooltip()
W = T.world
T.addon("Fettle_Options")
T.addon("Fettle_Skins")
F = T.loadAddon("Fettle", { modulesOn = true })
T.login()
skin = W.addons.Fettle_Skins.ns.Skins.byId.character
T.check(not skin.active, "no panel: nothing applied")
ok, err = pcall(F.Themes.Set, "neutral")
T.check(ok, "a theme change without a panel doesn't error: " .. tostring(err))

T.done("skins_character")
