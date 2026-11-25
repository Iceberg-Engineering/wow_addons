-- Fathom core: the game's own text in Fathom's fonts (opt-in, account-wide;
-- the switch is on the Fonts and text page). When on, the game's shared
-- font objects (GameFontNormal and friends, SystemFont_*, NumberFont_*,
-- the quest, tooltip and tracker fonts) take the font in use for a role
-- (Themes.Font: the font chosen on the Fonts and text page, else the
-- theme's). Only the face changes: each object keeps its size and outline.
--
-- Which objects: on clients with GetFonts (Mainline) every font object it
-- lists whose name starts like the game's own (DISCOVER), with the role
-- read from the name (roleOf); elsewhere the fixed list below, which also
-- gives the role for the names it has. Never changed: the chat fonts
-- (Chinwag draws chat lines itself, with every alphabet), nameplate,
-- damage and combat text fonts (SKIP).
--
-- The game's objects are font families (a member per alphabet). SetFont
-- replaces the family with one file, so letters of other alphabets
-- (Cyrillic, Korean, Chinese names) may not show while it is on; the
-- switch says so. SetFont on an object the game copied into others also
-- detaches it from that parent until a /reload.
--
-- Taint: only FontObject:SetFont, a widget method, is called on the
-- game's objects; nothing is written into them or into any game table or
-- global. The originals are kept here, by name, captured from each object
-- before its first change (never one of Fathom's own fonts, which the
-- tracker skin may have set: then the game's STANDARD_TEXT_FONT), and
-- given back when the switch is turned off. Changes run out of combat
-- through the combat queue.
--
-- Not changed: UNIT_NAME_FONT, DAMAGE_TEXT_FONT and the other font globals
-- the client reads once at load. Writing a game global taints it for the
-- game's own code that reads it, so names over heads and damage numbers
-- keep the game's font.
--
--   GameFonts.IsOn()        the saved switch
--   GameFonts.Set(on)       save it; everything restyles (THEME_CHANGED,
--                           after combat), this first
--   GameFonts.Available()   false on Cyrillic and CJK clients: Fathom's
--                           fonts lack their letters, so the switch is not
--                           offered there
--   GameFonts.Apply()       apply what is saved (after combat)
--   GameFonts.Names()       the objects it would change, name -> role

local _, ns = ...

local GameFonts = {}
ns.GameFonts = GameFonts

-- [font object name] = role. Objects a client doesn't have are skipped.
local ROLES = {}
local function add(role, names)
    for _, name in ipairs(names) do ROLES[name] = role end
end
add("body", {
    "GameFontNormal", "GameFontNormalLeft", "GameFontNormalCenter", "GameFontNormalRight",
    "GameFontHighlight", "GameFontHighlightLeft", "GameFontHighlightCenter", "GameFontHighlightRight",
    "GameFontDisable", "GameFontDisableLeft", "GameFontGreen", "GameFontRed", "GameFontWhite", "GameFontBlack",
    "GameFontNormalSmall", "GameFontNormalSmallLeft", "GameFontHighlightSmall", "GameFontHighlightSmallLeft",
    "GameFontHighlightSmallRight", "GameFontDisableSmall", "GameFontDisableSmallLeft", "GameFontGreenSmall",
    "GameFontRedSmall", "GameFontWhiteSmall", "GameFontBlackSmall",
    "GameFontNormalSmall2", "GameFontHighlightSmall2", "GameFontNormalTiny", "GameFontHighlightTiny",
    "GameFontNormalTiny2", "GameFontWhiteTiny", "GameFontWhiteTiny2", "GameFontBlackTiny", "GameFontDisableTiny",
    "GameFontNormalMed1", "GameFontNormalMed2", "GameFontHighlightMed2", "GameFontHighlightMedium",
    "GameFontNormalMedium", "GameFontBlackMedium",
    "SystemFont_Tiny", "SystemFont_Tiny2", "SystemFont_Small", "SystemFont_Small2",
    "SystemFont_Med1", "SystemFont_Med2", "SystemFont_Med3",
    "SystemFont_Shadow_Small", "SystemFont_Shadow_Small2", "SystemFont_Shadow_Med1", "SystemFont_Shadow_Med2",
    "SystemFont_Shadow_Med3", "SystemFont_Outline_Small", "SystemFont_Outline", "SystemFont_InverseShadow_Small",
    "QuestFont", "QuestFontLeft", "QuestFontNormalSmall", "QuestFontHighlight", "QuestFont_Large",
    "QuestFont_Shadow_Small", "QuestFont_Outline_Huge",
    "GameTooltipText", "GameTooltipTextSmall", "Tooltip_Small", "Tooltip_Med",
    "ObjectiveTrackerLineFont", "ObjectiveTrackerFont12", "ObjectiveTrackerFont14", "ObjectiveTrackerFont16",
    "ObjectiveTrackerFont18", "ObjectiveTrackerFont20", "ObjectiveTrackerFont22",
    "FriendsFont_Normal", "FriendsFont_Small", "FriendsFont_Large", "FriendsFont_UserText",
})
add("bodyBold", {
    "GameTooltipHeaderText", "GameFontNormalMed3", "GameFontHighlightMed3",
})
add("head", {
    "GameFontNormalLarge", "GameFontNormalLargeLeft", "GameFontHighlightLarge", "GameFontDisableLarge",
    "GameFontGreenLarge", "GameFontRedLarge", "GameFontNormalLarge2", "GameFontHighlightLarge2",
    "GameFontNormalHuge", "GameFontHighlightHuge", "GameFontNormalHuge2", "GameFontNormalHuge3",
    "SystemFont_Large", "SystemFont_Huge1", "SystemFont_Huge2",
    "SystemFont_Shadow_Large", "SystemFont_Shadow_Large2", "SystemFont_Shadow_Huge1", "SystemFont_Shadow_Huge2",
    "SystemFont_Shadow_Huge3", "SystemFont_OutlineThick_Huge2", "SystemFont_OutlineThick_Huge4",
    "QuestTitleFont", "QuestTitleFontBlackShadow", "QuestFont_Huge", "QuestFont_Shadow_Huge",
    "QuestFont_Super_Huge", "QuestFont_Enormous",
    "ObjectiveTrackerHeaderFont",
})
add("mono", {
    "NumberFontNormal", "NumberFontNormalRight", "NumberFontNormalYellow", "NumberFontNormalSmall",
    "NumberFontNormalSmallGray", "NumberFontNormalLarge", "NumberFontNormalHuge",
    "NumberFont_Small", "NumberFont_Normal_Med", "NumberFont_GameNormal",
    "NumberFont_Shadow_Tiny", "NumberFont_Shadow_Small", "NumberFont_Shadow_Med", "NumberFont_Shadow_Large",
    "NumberFont_Outline_Med", "NumberFont_Outline_Large", "NumberFont_Outline_Huge",
    "NumberFont_OutlineThick_Mono_Small", "TextStatusBarText",
})
GameFonts.ROLES = ROLES

-- Names found through GetFonts that are the game's own (other addons'
-- font objects are theirs).
local DISCOVER = { "^GameFont", "^Game%d", "^SystemFont", "^NumberFont", "^Number%d", "^QuestFont",
    "^QuestTitleFont", "^Fancy%d", "^Tooltip_", "^GameTooltip", "^ObjectiveTracker", "^FriendsFont",
    "^AchievementFont", "^MailFont", "^InvoiceFont", "^ReputationDetailFont", "^SubZoneTextFont",
    "^ZoneTextFont", "^PVPInfoTextFont", "^SplashHeaderFont", "^DestinyFont", "^CoreAbilityFont" }
-- Never: chat (Chinwag's own lines), names over heads, damage and combat
-- text.
local SKIP = { "Chat", "[Nn]ame[Pp]late", "Damage", "Combat" }

local function matchesAny(name, patterns)
    for _, p in ipairs(patterns) do
        if name:find(p) then return true end
    end
    return false
end

-- The role for a name the fixed list doesn't have.
local function roleOf(name)
    if name:find("Number") then return "mono" end
    if name:find("Header") or name:find("Huge") or name:find("Large") or name:find("Fancy")
        or name:find("Title") or name:find("Enormous") then return "head" end
    if name:find("Bold") then return "bodyBold" end
    return "body"
end
GameFonts.RoleOf = roleOf

-- Built once and kept: a game addon loading later (ADDON_LOADED) may add
-- font objects, so that clears it.
local known
function GameFonts.Names()
    if known then return known end
    local out = {}
    if type(GetFonts) == "function" then
        local ok, names = pcall(GetFonts)
        if ok and type(names) == "table" then
            for _, name in ipairs(names) do
                if type(name) == "string" and matchesAny(name, DISCOVER) and not matchesAny(name, SKIP) then
                    out[name] = ROLES[name] or roleOf(name)
                end
            end
        end
    end
    for name, role in pairs(ROLES) do out[name] = role end
    known = out
    return out
end

local NON_LATIN = { ruRU = true, koKR = true, zhCN = true, zhTW = true }
function GameFonts.Available()
    return not NON_LATIN[GetLocale()]
end

function GameFonts.IsOn()
    local a = ns.DB.account
    return a ~= nil and rawget(a, "gameFonts") == true and GameFonts.Available()
end

-- [name] = the object's own font file, from before Fathom first changed it.
local original = {}

-- A game font object by name (only font objects: never a frame or a table
-- an addon put under that name).
local function object(name)
    local o = _G[name]
    if type(o) ~= "table" or type(o.GetFont) ~= "function" or type(o.SetFont) ~= "function" then return nil end
    if type(o.GetObjectType) ~= "function" or o:GetObjectType() ~= "Font" then return nil end
    return o
end

-- One of Fathom's own font files (its bundled fonts and the ones it
-- offers, not the game's own Fonts\ files).
local function fathoms(file)
    local Themes = ns.Themes
    for _, f in pairs(Themes.FONTS) do
        if ns.SameFile(f, file) then return true end
    end
    for _, ch in ipairs(Themes.FONT_CHOICES) do
        local v = ch.value
        if type(v) == "string" and not v:lower():find("^fonts[\\/]") and ns.SameFile(v, file) then return true end
    end
    return false
end

local function applyNow()
    local on = GameFonts.IsOn()
    for name, role in pairs(GameFonts.Names()) do
        local o = object(name)
        local file, size, flags
        if o then file, size, flags = o:GetFont() end
        if file and size then
            local want
            if on then
                if original[name] == nil then original[name] = fathoms(file) and STANDARD_TEXT_FONT or file end
                want = ns.Themes.Font(role)
            else
                want = original[name]
                original[name] = nil
            end
            -- Same size and outline; a file the client refuses changes nothing.
            if want and not ns.SameFile(want, file) then pcall(o.SetFont, o, want, size, flags or "") end
        end
    end
end

function GameFonts.Apply()
    ns.combat.Run(applyNow, "gamefonts")
end

-- Everything restyles: the game's objects first (the THEME_CHANGED
-- handler below is the core's, before any module's), then the skins and
-- chat, which read them.
function GameFonts.Set(on)
    ns.DB.account.gameFonts = on and true or false
    ns.Themes.Apply(true)
end

-- At login (the first THEME_CHANGED) and on every theme or font change.
local ready
ns.bus.On("THEME_CHANGED", function()
    ready = true
    if GameFonts.IsOn() or next(original) ~= nil then GameFonts.Apply() end
end)
-- Font objects a game addon loads later (the quest tracker's), once per
-- frame however many addons load together; not before the first apply.
local queued
ns.On("ADDON_LOADED", function()
    known = nil
    if not ready or queued or not GameFonts.IsOn() then return end
    queued = true
    C_Timer.After(0, function()
        queued = false
        if GameFonts.IsOn() then GameFonts.Apply() end
    end)
end)
