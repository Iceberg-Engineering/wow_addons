-- The font menus: the game's own fonts, and fonts other addons share
-- through LibSharedMedia-3.0 (optional; Fathom carries no copy).
local T = dofile("tests/lib/wow.lua")
_G.Settings = {
    RegisterCanvasLayoutCategory = function(frame, name) return { frame = frame, name = name } end,
    RegisterAddOnCategory = function() end,
}
_G.GameTooltip = T.newObject("GameTooltip", "GameTooltip")

-- A minimal LibStub and LibSharedMedia-3.0: Register, List (sorted
-- names), Fetch, and the registration callback (CallbackHandler calls a
-- function as fn(event, ...)).
local function newLSM()
    local lsm = { fonts = {}, callbacks = {}, lists = 0 }
    function lsm:Register(kind, name, file)
        if kind ~= "font" or self.fonts[name] then return false end
        self.fonts[name] = file
        for _, fn in pairs(self.callbacks) do fn("LibSharedMedia_Registered", kind, name) end
        return true
    end
    function lsm:List(kind)
        assert(kind == "font")
        self.lists = self.lists + 1
        local out = {}
        for name in pairs(self.fonts) do out[#out + 1] = name end
        table.sort(out)
        return out
    end
    function lsm:Fetch(kind, name) return kind == "font" and self.fonts[name] or nil end
    function lsm.RegisterCallback(owner, event, fn)
        assert(event == "LibSharedMedia_Registered")
        lsm.callbacks[owner] = fn
    end
    return lsm
end
local function stub(lsm)
    return function(name, silent)
        if name == "LibSharedMedia-3.0" then return lsm end
        assert(silent, "no library " .. tostring(name))
    end
end

local ZETA = "Interface\\AddOns\\SharedMedia\\fonts\\Zeta.ttf"
local ALPHA = "Interface\\AddOns\\SharedMedia\\fonts\\alpha.ttf"
local OMEGA = "Interface\\AddOns\\SharedMedia\\fonts\\omega.ttf"

local function texts(Th)
    local out = {}
    for _, ch in ipairs(Th.FontChoices()) do out[#out + 1] = ch.text end
    return table.concat(out, ", ")
end

-- Without the library: the fixed list, the game's fonts included.
_G.LibStub = nil
T.addon("Fathom_Options")
local F = T.loadAddon("Fathom")
T.login()
local Th = F.Themes
T.eq(texts(Th), "The game's font, Figtree, Figtree SemiBold, Familjen Grotesk, JetBrains Mono, Arial Narrow, Morpheus, Skurri",
    "the game's fonts are offered (Friz Quadrata is the game's font here, listed once)")
for _, ch in ipairs(Th.FONT_CHOICES) do
    T.eq(ch.font, ch.value, ch.text .. " is shown in itself")
end
T.check(Th.SetChosenFont("head", "Fonts\\MORPHEUS.ttf"), "a game font can be chosen")
T.eq(Th.Font("head"), "Fonts\\MORPHEUS.ttf", "and is used")
T.check(Th.SetChosenFont("head", "fonts/morpheus.TTF"), "the same file spelled another way")
T.eq(F.DB.account.fonts.head, "Fonts\\MORPHEUS.ttf", "is saved as the offered file")
Th.ResetFonts()

-- The library arrives with a later addon: its fonts are offered after the
-- fixed ones, by name, each file once; Fathom shares its own.
local lsm = newLSM()
lsm:Register("font", "Zeta", ZETA)
lsm:Register("font", "alpha", ALPHA)
lsm:Register("font", "Friz Quadrata TT", "Fonts\\FRIZQT__.TTF")
lsm:Register("font", "Arial Narrow (copy)", "fonts/arialn.ttf")
_G.LibStub = stub(lsm)
T.fire("ADDON_LOADED", "SharedMedia")
T.eq(texts(Th), "The game's font, Figtree, Figtree SemiBold, Familjen Grotesk, JetBrains Mono, Arial Narrow, Morpheus, Skurri, alpha, Zeta",
    "shared fonts listed by name, files already offered left out")
T.eq(lsm.fonts[F.NAME .. ": Figtree"], Th.FONTS.body, "Fathom's fonts are shared")
T.eq(lsm.fonts[F.NAME .. ": JetBrains Mono"], Th.FONTS.mono, "all four")
T.check(not texts(Th):find(F.NAME .. ":", 1, true), "and not listed twice")
T.check(Th.SetChosenFont("body", ZETA), "a shared font can be chosen")
T.eq(Th.Font("body"), ZETA, "and is used")

-- A font shared after that is offered at once.
lsm:Register("font", "Omega", OMEGA)
T.check(texts(Th):find("Skurri, alpha, Omega, Zeta", 1, true) ~= nil, "a late font joins the list in order")

-- A pack of many fonts is one rebuild, on the next frame or when the list
-- is next read.
do
    local before = lsm.lists
    for i = 1, 300 do lsm:Register("font", ("Pack %03d"):format(i), ("Interface\\AddOns\\Pack\\%d.ttf"):format(i)) end
    T.eq(lsm.lists, before, "nothing rebuilt while the fonts are shared")
    T.advance(0)
    T.eq(lsm.lists, before + 1, "300 fonts shared: one rebuild")
    T.eq(#Th.FontChoices(), 11 + 300, "all of them offered")
    T.eq(lsm.lists, before + 1, "and not rebuilt again when read")
    lsm:Register("font", "Pack extra", "Interface\\AddOns\\Pack\\extra.ttf")
    T.eq(Th.Offered("Interface\\AddOns\\Pack\\extra.ttf"), "Interface\\AddOns\\Pack\\extra.ttf", "a font is offered as soon as it is read")
    T.advance(0)
    for k in pairs(lsm.fonts) do if k:find("^Pack") then lsm.fonts[k] = nil end end
    lsm:Register("font", "Trigger", OMEGA) -- (a file already shared: changes nothing but the pack's removal)
    T.advance(0)
end

-- The menu shows a long list ten rows at a time, with a scroll bar, each
-- font in itself.
Th.SetChosenFont("body", "")
SlashCmdList.FATHOM("")
local Options = T.world.addons.Fathom_Options.ns.Options
Options.Show("text")
local page = Options.pages.text
local dd
for i, e in ipairs(page.entries) do
    if e.label == "Text" then dd = page.controls[i] end
end
dd.button:Click()
local popup = F.Kit.DropdownPopup()
T.check(popup:IsShown(), "the list opens")
local shownRows = 0
for _, row in ipairs(popup.rows) do if row:IsShown() then shownRows = shownRows + 1 end end
T.eq(shownRows, 10, "ten rows at a time")
T.check(popup.thumb:IsShown(), "a scroll bar says there is more")
T.eq(popup.rows[2].label.text, "The game's font", "From the theme first, then the fonts")
T.eq(popup.rows[2].label.font[1], STANDARD_TEXT_FONT, "a font shown in itself")
T.eq(popup.rows[1].label.font[1], Th.Font("bodyBold"), "From the theme in the window's own font")
popup:GetScript("OnMouseWheel")(popup, -5)
T.eq(popup.rows[10].label.text, "Zeta", "the wheel scrolls to the end")
T.eq(popup.rows[10].label.font[1], ZETA, "in its own font")
F.Kit.Restyle()
T.eq(popup.rows[10].label.font[1], ZETA, "a restyle while open keeps each font in itself")
popup.rows[10]:Click()
T.eq(Th.ChosenFont("body"), ZETA, "picked from the list")
dd.button:Click()
T.eq(popup.offset, #Th.FONT_CHOICES + 1 - 10, "reopened at the chosen font")
popup:Hide()

-- Import: a shared font this player has travels; files elsewhere, or not
-- offered here, are dropped and the role keeps the base's font.
local S = F.Share
local function make(payload)
    local enc = C_EncodingUtil
    return "!FTL1!" .. enc.EncodeBase64(enc.CompressString("CBOR" .. T.cbor(payload)))
end
local d = assert(S.Decode(make({ v = 1, kind = "profile", name = "T", profile = { theme = "Mine" }, theme = { base = "neutral", fonts = {
    body = ZETA, head = "Fonts\\MORPHEUS.ttf", mono = "Interface\\AddOns\\Gone\\x.ttf", bodyBold = "Fonts\\..\\..\\x.ttf" } } })))
T.eq(d.theme.fonts.body, ZETA, "a shared font this player has travels")
T.eq(d.theme.fonts.head, "Fonts\\MORPHEUS.ttf", "a game font travels")
T.eq(d.theme.fonts.mono, nil, "an addon's font that isn't here doesn't")
T.eq(d.theme.fonts.bodyBold, nil, "nor a path out of the fonts folder")
d = assert(S.Decode(make({ v = 1, kind = "profile", name = "T", profile = { theme = "Mine" }, theme = { base = "neutral", fonts = {
    body = "C:\\Windows\\Fonts\\arial.ttf", head = "Interface\\x.ttf" } } })))
T.eq(d.theme.fonts, nil, "files outside the game's and addons' folders are dropped")
-- Even when another addon shares such a file here.
lsm:Register("font", "Outside", "C:\\Fonts\\outside.ttf")
lsm:Register("font", "Climbing", "Interface\\AddOns\\..\\..\\up.ttf")
T.advance(0)
T.check(Th.Offered("C:\\Fonts\\outside.ttf") ~= nil and Th.Offered("Interface\\AddOns\\..\\..\\up.ttf") ~= nil, "(both offered in the menus here)")
d = assert(S.Decode(make({ v = 1, kind = "profile", name = "T", profile = { theme = "Mine" }, theme = { base = "neutral", fonts = {
    body = "C:\\Fonts\\outside.ttf", head = "Interface\\AddOns\\..\\..\\up.ttf" } } })))
T.eq(d.theme.fonts, nil, "a shared file outside those folders, or climbing out, is not imported")
-- The game's font of another client language reads as this client's.
d = assert(S.Decode(make({ v = 1, kind = "profile", name = "T", profile = { theme = "Mine" }, theme = { base = "neutral", fonts = {
    body = "Fonts\\2002.TTF", head = "Fonts\\FRIZQT___CYR.TTF" } } })))
T.eq(d.theme.fonts.body, STANDARD_TEXT_FONT, "the Korean game font imports as the game's font")
T.eq(d.theme.fonts.head, STANDARD_TEXT_FONT, "the Russian one too")

-- Next session, the addon sharing Zeta is off: the role follows the theme,
-- nothing else is lost, and the choice comes back with the addon.
Th.Copy("raidsage", "Mine")
Th.SetValue("Mine", "fonts", { head = ZETA })
Th.Set("Mine")
T.eq(Th.Resolve("Mine").fonts.head, ZETA, "a theme can use a shared font")
Th.SetFrameText(1.25)
T.fire("PLAYER_LOGOUT")
T.saveVariables("FathomDB", "FathomCharDB")
local sv = T.world.sv
T.reset()
T.world.sv = sv
_G.LibStub = nil
F = T.loadAddon("Fathom")
T.login()
Th = F.Themes
T.eq(Th.Font("body"), Th.builtin.raidsage.fonts.body, "a missing shared font: the role follows the theme")
T.eq(Th.ChosenFont("body"), nil, "and the menu shows From the theme")
T.eq(F.DB.account.fonts.body, ZETA, "the choice stays saved")
T.eq(F.theme.key, "Mine", "the theme still in use")
T.eq(Th.Font("head"), Th.builtin.raidsage.fonts.head, "a theme's missing shared font: the base's font")
T.eq(F.DB.account.themes.Mine.fonts.head, ZETA, "and it stays saved")
T.eq(Th.FrameText(), 1.25, "other settings kept")
local fs = CreateFrame("Frame"):CreateFontString()
Th.SetFont(fs, "body", 12)
T.eq(fs.font[1], Th.builtin.raidsage.fonts.body, "text gets the theme's font")

-- The addon loads after Fathom and shares Zeta: in use again, everything
-- restyled once.
local changed = 0
F.bus.On("THEME_CHANGED", function() changed = changed + 1 end)
lsm = newLSM()
_G.LibStub = stub(lsm)
lsm:Register("font", "Zeta", ZETA)
T.fire("ADDON_LOADED", "SharedMedia")
T.eq(Th.Font("body"), ZETA, "the shared font is back in use")
T.eq(Th.Font("head"), ZETA, "the theme's too")
T.eq(changed, 1, "one restyle")
changed = 0
lsm:Register("font", "Omega", OMEGA)
T.advance(0)
T.eq(changed, 0, "a font nobody chose restyles nothing")

-- In combat, a shared font that turns up waits for combat to end.
Th.SetChosenFont("mono", OMEGA)
F.DB.account.fonts.mono = "Interface\\AddOns\\Later\\late.ttf"
Th.Apply(true)
changed = 0
T.enterCombat()
lsm:Register("font", "Late", "Interface\\AddOns\\Later\\late.ttf")
T.advance(0)
T.eq(changed, 0, "nothing restyles in combat")
T.leaveCombat()
T.eq(changed, 1, "after combat it does")
T.eq(Th.Font("mono"), "Interface\\AddOns\\Later\\late.ttf", "with the late font")

-- A theme or choice saved on another client language with its game font
-- keeps the game's font here.
F.DB.account.themes.Kor = { base = "raidsage", fonts = { head = "Fonts\\ARKai_T.ttf", body = "fonts/blei00d.ttf" } }
T.eq(Th.Resolve("Kor").fonts.head, STANDARD_TEXT_FONT, "zhCN's game font: the game's font here")
T.eq(Th.Resolve("Kor").fonts.body, STANDARD_TEXT_FONT, "zhTW's too")
F.DB.account.fonts.bodyBold = "Fonts\\2002.TTF"
T.eq(Th.ChosenFont("bodyBold"), STANDARD_TEXT_FONT, "a chosen koKR game font: the game's font here")
F.DB.account.fonts.bodyBold = nil

-- A file the client refuses falls back to the theme's font, then the game's.
T.world.refusedFonts["Interface\\AddOns\\Later\\late.ttf"] = true
fs = CreateFrame("Frame"):CreateFontString()
Th.SetFont(fs, "mono", 12)
T.eq(fs.font[1], Th.builtin.raidsage.fonts.mono, "a refused file: the theme's font for the role")
T.world.refusedFonts[Th.builtin.raidsage.fonts.mono] = true
Th.SetFont(fs, "mono", 12)
T.eq(fs.font[1], STANDARD_TEXT_FONT, "then the game's font")
T.done("fonts_shared")
