-- Fathom_QoL: the settings page and the hooks.

local _, ns = ...
local host = ns.host
local L = ns.L

local function dialogOn() return host:GetDB().dialogKey and true or false end

-- The popup groups the dialogue key skips, one switch each (on: skipped).
local skipToggles = {}
for _, g in ipairs(ns.DialogKey.SKIP) do
    skipToggles[#skipToggles + 1] = { type = "toggle", label = g.label, key = "dialogSkip." .. g.key, indent = 32,
        enabledWhen = dialogOn, whyNot = L["Tick One key for dialogues first."] }
end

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
        { type = "toggle", label = L["One key for dialogues"], key = "dialogKey",
            tip = L["Space (or the key you pick below) presses the first button of a popup, accepts, continues or hands in a quest, and picks the first line when you talk to someone (quests you haven't finished are passed over). It never picks a reward for you when there is a choice. Nothing happens in combat, while you type, with Shift, Ctrl or Alt held, or while DialogueUI's window is open; with nothing to press, the key does what it always does (Space still jumps). With DialogueUI's window open, its own keys may take Space first, so a popup shown over it may not be pressed and DialogueUI confirms its window instead."] },
        { type = "key", label = L["The key"], key = "dialogKeyBind", indent = 16,
            prompt = L["Press a key (Esc cancels)"], none = L["None"],
            tip = L["Click, then press the key to use. Shift, Ctrl and Alt can't be part of it: with one of them held, the key does what it always does."],
            enabledWhen = dialogOn, whyNot = L["Tick One key for dialogues first."] },
        { type = "toggle", label = L["Number keys pick a line or a reward"], key = "dialogNumbers", indent = 16,
            tip = L["While you talk to someone, 1 to 9 pick that line (each line shows its number), a quest on a greeting page or a reward on the turn-in page (then the main key hands it in). While one of those is open, 1 to 9 do this instead of using your action buttons."],
            enabledWhen = dialogOn, whyNot = L["Tick One key for dialogues first."] },
        { type = "text", indent = 16, text = L["The key leaves the popups in the ticked groups below alone; untick a group to have it press those too. It never presses a popup that has only just appeared, so a jump can't accept one, and never one that turns an addon off or destroys a good item."] },
        unpack(skipToggles)
    },
    onChange = function(_, key)
        if key == "sellCoin" or key == "sellChat" then ns.Coin.Listen() end
        if key == "cooldownKeys" then ns.CooldownKeys.Listen() end
        if type(key) == "string" and key:find("^dialog") then ns.DialogKey.Listen() end
    end,
})

ns.Delete.Setup()
ns.Coin.Listen()
ns.CooldownKeys.Listen()
ns.DialogKey.Listen()
