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
        { type = "toggle", label = L["Mark the reward that sells for the most"], key = "sellCoin",
            tip = L["When you turn in a quest that lets you pick one of several rewards, a small gold coin marks the one a vendor pays the most for (its sell price times how many you get). On a tie every one of them is marked. It works on the game's quest window and on DialogueUI's."] },
        { type = "toggle", label = L["Name the best-selling reward in chat"], key = "sellChat",
            tip = L["On the same page, {name} says once in chat which reward sells for the most and for how much. Handy with a quest window that gets no coin."] },
        { type = "toggle", label = L["Show keys on the cooldown manager"], key = "cooldownKeys",
            tip = L["The game's cooldown manager (its Essential and Utility rows of spell icons) shows, in the corner of each icon, the key you press for that spell: the key of the action button it is on, or of a macro that casts it, on {name}'s bars or the game's. A spell on no button with a key shows nothing."] },
    },
    onChange = function(_, key)
        if key == "sellCoin" or key == "sellChat" then ns.Coin.Listen() end
        if key == "cooldownKeys" then ns.CooldownKeys.Listen() end
    end,
})

ns.Delete.Setup()
ns.Coin.Listen()
ns.CooldownKeys.Listen()
