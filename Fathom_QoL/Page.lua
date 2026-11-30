-- Fathom_QoL: the settings page and the hooks.

local _, ns = ...
local host = ns.host
local L = ns.L

local function cooldownKeysOn() return host:GetDB().cooldownKeys and true or false end
local function dialogOn() return host:GetDB().dialogKey and true or false end
local function fishingOn() return host:GetDB().fishing and true or false end
local FISHING_FIRST = L["Tick Fishing first."]

-- The popup groups the dialogue key skips, one switch each (on: skipped).
local skipToggles = {}
for _, g in ipairs(ns.DialogKey.SKIP) do
    skipToggles[#skipToggles + 1] = { type = "toggle", label = g.label, key = "dialogSkip." .. g.key, indent = 32,
        enabledWhen = dialogOn, whyNot = L["Tick One key for dialogues first."] }
end

local fishingEntries = {
    { type = "toggle", label = L["Fishing"], key = "fishing",
        tip = L["With a fishing pole on and out of combat, one key (Space, or the key you pick below) casts Fishing, and while the bobber is out the same key reels in. While you fish, the bobber is easier to reach and loot is taken at once; both go back to your own settings after. Mounted, swimming, dead or in combat, the key does what it always does. With a pole on and out of combat Space doesn't jump (it still swims up). A small bar, shown only with a pole on, holds the best lure in your bags, a button that puts back your weapons, a campfire and your sessions."] },
    { type = "key", label = L["The fishing key"], key = "fishingBind", indent = 16,
        prompt = L["Press a key (Esc cancels)"], none = L["None"],
        tip = L["Click, then press the key to use. It can be the same key as One key for dialogues: with a window to answer open, that one goes first."],
        enabledWhen = fishingOn, whyNot = FISHING_FIRST },
    { type = "toggle", label = L["Double right-click to cast"], key = "fishingDoubleClick", indent = 16,
        tip = L["With a pole on and out of combat, a quick second right-click on the world casts Fishing."],
        enabledWhen = fishingOn, whyNot = FISHING_FIRST },
    { type = "toggle", label = L["Hear the splash"], key = "fishingSound", indent = 16,
        tip = L["While you fish, sound effects are turned up (never down) and music and ambience are off, so the bobber's splash is easy to hear. All put back when you stop."],
        enabledWhen = fishingOn, whyNot = FISHING_FIRST },
    { type = "toggle", label = L["Keep catch sessions"], key = "fishingSessions", indent = 16,
        tip = L["A session starts at your first cast with a pole on and ends when you take it off. Each keeps its casts and catches, with where and when. Up to 100 sessions and 10,000 catches are kept for your account, the oldest dropped first."],
        enabledWhen = fishingOn, whyNot = FISHING_FIRST },
    { type = "button", label = L["Open your fishing sessions"], indent = 16,
        onClick = function() ns.FishingList.Open() end },
}

local options = {
    { type = "text", text = L["Small helpers. Each one does one thing and has its own switch. With every helper off, this part doesn't load at login. Settings are for your whole account."] },
    { type = "toggle", label = L["Type DELETE for me"], key = "deleteWord",
        tip = L["When you destroy a rare or better item, the game asks you to type DELETE (in your game's language) before Yes works. {name} types it for you, so one click on Yes or Enter destroys the item. Check the item's name in the popup first: No or Esc still cancels."] },
    { type = "toggle", label = L["Mark the reward that sells for the most"], key = "sellCoin",
        tip = L["When you turn in a quest that lets you pick one of several rewards, a small gold coin marks the one a vendor pays the most for (its sell price times how many you get). On a tie every one of them is marked. It works on the game's quest window and on DialogueUI's."] },
    { type = "toggle", label = L["Name the best-selling reward in chat"], key = "sellChat",
        tip = L["On the same page, {name} says once in chat which reward sells for the most and for how much. Handy with a quest window that gets no coin."] },
    { type = "toggle", label = L["Show keys on the cooldown manager"], key = "cooldownKeys",
        tip = L["The game's cooldown manager (its Essential and Utility rows of spell icons) shows, in the corner of each icon, the key you press for that spell: the key of the action button it is on, or of a macro that casts it, on {name}'s bars or the game's. A spell on no button with a key shows nothing."] },
    { type = "slider", label = L["Key text size, Essential row"], key = "cooldownKeysSize.essential", indent = 16,
        step = 10, format = "%d%%",
        tip = L["How big the key text is on the Essential row's icons. 100% is the usual size."],
        enabledWhen = cooldownKeysOn, whyNot = L["Tick Show keys on the cooldown manager first."] },
    { type = "slider", label = L["Key text size, Utility row"], key = "cooldownKeysSize.utility", indent = 16,
        step = 10, format = "%d%%",
        tip = L["How big the key text is on the Utility row's icons. 100% is the usual size."],
        enabledWhen = cooldownKeysOn, whyNot = L["Tick Show keys on the cooldown manager first."] },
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
}
for _, e in ipairs(skipToggles) do options[#options + 1] = e end
for _, e in ipairs(fishingEntries) do options[#options + 1] = e end

host:AddSettingsPage({
    title = L["Quality of life"],
    options = options,
    onChange = function(_, key)
        if key == "sellCoin" or key == "sellChat" then ns.Coin.Listen() end
        if key == "cooldownKeys" then ns.CooldownKeys.Listen() end
        -- A row's key text size: drawn again at the next frame.
        if type(key) == "string" and key:find("^cooldownKeysSize%.") and host:GetDB().cooldownKeys then
            ns.CooldownKeys.Queue()
        end
        if type(key) == "string" and key:find("^dialog") then ns.DialogKey.Listen() end
        if type(key) == "string" and key:find("^fishing") then ns.Fishing.Listen() end
    end,
})

ns.Delete.Setup()
ns.Coin.Listen()
ns.CooldownKeys.Listen()
ns.DialogKey.Listen()
ns.Fishing.Listen()
