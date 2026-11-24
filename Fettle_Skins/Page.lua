-- Fettle_Skins: the settings page (a tab per skin, each with its on/off
-- switch) and the first refresh, once every skin is registered.

local _, ns = ...
local host = ns.host
local L = ns.L
local Skins = ns.Skins

local options = {
    { type = "text", text = L["Skins give parts of the game's own interface your theme's colours and fonts. Each one is on or off on its own, and switching one off brings back the game's look with no reload. Settings follow your profile."] },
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
    for _, e in ipairs(skin.options or {}) do options[#options + 1] = e end
end

host:AddSettingsPage({
    title = L["Skins"],
    options = options,
    onChange = function() Skins.RefreshAll() end,
})

Skins.RefreshAll()
