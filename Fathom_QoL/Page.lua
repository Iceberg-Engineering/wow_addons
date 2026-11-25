-- Fathom_QoL: the settings page and the hooks.

local _, ns = ...
local host = ns.host
local L = ns.L

host:AddSettingsPage({
    title = L["Quality of life"],
    options = {
        { type = "text", text = L["Small helpers. Each one does one thing and has its own switch. With every helper off, this part doesn't load at login. Settings are for your whole account."] },
        { type = "toggle", label = L["Type DELETE for me"], key = "deleteWord",
            tip = L["When you destroy a rare or better item, the game asks you to type DELETE (in your game's language) before Yes works. {name} types it for you, so one click on Yes or Enter destroys the item. Check the item's name in the popup first: No or Esc still cancels."] },
    },
})

ns.Delete.Setup()
