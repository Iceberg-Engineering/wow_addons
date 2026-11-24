-- Fettle_Tooltip: puts it together. Registers the post-calls, applies the
-- settings (now, and on profile and theme changes) and registers the
-- settings page.

local _, ns = ...
local host = ns.host
local L = ns.L

local Style, Unit, Item = ns.Style, ns.Unit, ns.Item

local function apply()
    Style.Apply(host:GetDB())
end
ns.Apply = apply

-- TooltipDataProcessor post-calls, by tooltip data type. Each runs
-- protected so a bad line never breaks the game's tooltip.
local function protected(fn)
    return function(tip, data)
        local ok, err = pcall(fn, tip, data)
        if not ok then geterrorhandler()(err) end
    end
end

local TDP = _G.TooltipDataProcessor
local TYPES = Enum and rawget(Enum, "TooltipDataType")
if TDP and TDP.AddTooltipPostCall and TYPES then
    local function add(kind, fn)
        local t = rawget(TYPES, kind)
        if t ~= nil then TDP.AddTooltipPostCall(t, protected(fn)) end
    end
    add("Unit", Unit.OnTooltip)
    add("Item", Item.OnItem)
    add("Spell", Item.OnSpell)
    add("UnitAura", Item.OnAura)
end
ns.hasDataProcessor = TDP ~= nil and TYPES ~= nil

Unit.Hook()
apply()
host:On("PROFILE_CHANGED", apply)
host:On("THEME_CHANGED", function() Style.Restyle() end)

---------------------------------------------------------------------------
-- Settings
---------------------------------------------------------------------------

local Which = Fettle.Which

local WHICH = {
    label = L["Tooltip shown"], host = host, apply = apply, noun = L["tooltip"], noBoth = true,
    tip = L["Fettle's: the game's tooltip in your theme, where you choose, with Fettle's extra lines. The game's: Fettle changes nothing. Hidden: tooltips for people and creatures don't show; item, spell and other tooltips still show as the game's, because you need them to play."],
    settings = function() return host:GetDB() end,
    -- Fettle puts the game's look back without a reload.
    wasHidden = function() return false end,
}
local function which() return Which.Entry(WHICH) end
function ns.Which() return Which.Get(host:GetDB()) end
function ns.SetWhich(v)
    Which.Change({ settings = function() return host:GetDB() end, apply = apply, host = host, noun = L["tooltip"],
        wasHidden = function() return false end }, v)
end

local options = {
    { type = "text", text = L["Tooltips are the game's own, so Fettle restyles them rather than replacing them: Fettle's, the game's or hidden, but not both. Move Fettle's tooltip spot in Edit Mode (Esc, then Edit Mode). Settings follow your profile."] },
    { type = "tab", text = L["Look"] },
    which(),
    { type = "dropdown", label = L["Where it shows"], key = "anchor",
        choices = { { value = "mover", text = L["Fettle's spot"] }, { value = "cursor", text = L["The mouse pointer"] } },
        tip = L["Tooltips for people and creatures, in the world and on unit frames, show at Fettle's spot, which you move in Edit Mode, or at the mouse pointer. Every other tooltip stays where the game puts it."] },
    { type = "dropdown", label = L["In combat"], key = "combat",
        choices = { { value = "show", text = L["Shown"] }, { value = "hide", text = L["Hidden"] },
            { value = "shift", text = L["Shown while you hold Shift"] } },
        tip = L["Tooltips for people and creatures while you are in combat. Item and spell tooltips always show."] },
    { type = "dropdown", label = L["Health bar"], key = "healthBar",
        choices = { { value = "class", text = L["Class or reaction colour"] }, { value = "theme", text = L["Theme colour"] },
            { value = "game", text = L["The game's"] }, { value = "none", text = L["Hidden"] } },
        tip = L["The health bar under tooltips for people and creatures."] },
    { type = "tab", text = L["People"] },
    { type = "toggle", label = L["Names in class or reaction colour"], key = "classNames",
        tip = L["Players' names in their class colour; creatures' in red, yellow or green by how friendly they are."] },
    { type = "toggle", label = L["Guild in the theme's colour"], key = "guild" },
    { type = "toggle", label = L["Guild rank after the guild"], key = "guildRank" },
    { type = "toggle", label = L["Level, race and class on one line"], key = "levelLine",
        tip = L["The level coloured by how hard the unit is for you, and the class in its colour."] },
    { type = "toggle", label = L["Who they are targeting"], key = "target" },
    { type = "toggle", label = L["Item level and specialization of other players"], key = "inspect",
        tip = L["Fettle asks the game for them out of combat, one player at a time, and remembers each for five minutes. Nothing is asked while you fight or while the game's inspect window is open, so they can take a moment to show."] },
    { type = "tab", text = L["Items and spells"] },
    { type = "toggle", label = L["Item level on gear"], key = "itemLevel",
        tip = L["Added only when the game's tooltip doesn't already show it."] },
    { type = "toggle", label = L["Item ID"], key = "itemID" },
    { type = "toggle", label = L["Spell ID"], key = "spellID",
        tip = L["On spells, and on buffs and debuffs out of combat."] },
    { type = "toggle", label = L["Item border in the item's quality colour"], key = "qualityBorder",
        tip = L["Uncommon items and better."] },
}
-- Every setting after the choice changes only Fettle's tooltip: greyed
-- out, saying so, with the game's or hidden.
for i = 4, #options do
    if options[i].type ~= "tab" then Which.Needs(WHICH, options[i]) end
end
ns.OPTIONS = options

host:AddSettingsPage({
    title = L["Tooltips"],
    options = options,
    onChange = function() apply() end,
})
