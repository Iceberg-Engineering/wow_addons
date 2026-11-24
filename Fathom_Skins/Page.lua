-- Fathom_Skins: the settings page (a tab per skin, each with its on/off
-- switch) and the first refresh, once every skin is registered.

local _, ns = ...
local host = ns.host
local L = ns.L
local Skins = ns.Skins

local Which = Fathom.Which

-- The page intro names every choice a section can have (R4-U1).
local options = {
    { type = "text", text = L["Skins give parts of the game's own interface your theme's colours and fonts. Most skins are on or off: off brings back the game's look with no reload. The quest tracker, your buffs and debuffs, and each text under Errors and alerts have three choices instead: {name}'s, the game's or hidden. Settings follow your profile."] },
}
for _, skin in ipairs(Skins.list) do
    options[#options + 1] = { type = "tab", text = skin.tab }
    -- A skin whose frames each have their own choice (switch = false) keeps
    -- enabled in step with them itself.
    if skin.switch ~= false then
        options[#options + 1] = { type = "toggle", label = skin.label, key = skin.id .. ".enabled", tip = skin.tip }
    end
    for _, note in ipairs(skin.notes or {}) do
        options[#options + 1] = { type = "text", text = note }
    end
    -- An option marked needsSkin changes only the skinned look: greyed out,
    -- saying so, while the skin is off (Which.Needs).
    local switch = { label = skin.label, toggle = true, settings = function() return Skins.Settings(skin) end }
    for _, e in ipairs(skin.options or {}) do
        if e.needsSkin then Which.Needs(switch, e) end
        options[#options + 1] = e
    end
end

host:AddSettingsPage({
    title = L["Skins"],
    options = options,
    onChange = function() Skins.RefreshAll() end,
})

Skins.RefreshAll()
