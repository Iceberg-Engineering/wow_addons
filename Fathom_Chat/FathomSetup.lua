-- Hubbub inside Fathom (the Chat module): the core's host. (The standalone
-- build ships Hubbub/Setup.lua instead; this file is left out of it.)

local _, ns = ...

ns.host = Fathom.NewHost("Chat", { defaults = ns.DEFAULTS })
local L = ns.host.L
local Which = Fathom.Which

-- Which chat shows (Linus, 2026-11-24: every frame can be replaced or just
-- hidden; roadmap R2.4): Hubbub's, the game's, both, or neither. The
-- game's switches the module off (it unloads after a /reload); the other
-- three keep it on and set Hubbub's showWindows and hideGame
-- (Hubbub.lua, ns.ApplyShow).
local function chatDB() return ns.host:GetDB() end

function ns.Which()
    if not Fathom.Modules.IsEnabled("Chat") then return "game" end
    local db = chatDB()
    return Which.Get({ enabled = db.showWindows ~= false, hideGame = db.hideGame ~= false })
end

function ns.SetWhich(v)
    if v == "game" then
        -- From "both" the game's chat is already showing: only Hubbub's
        -- windows change, at the reload.
        local gameHidden = ns.Capture and ns.Capture.GameHidden()
        Fathom.Modules.SetEnabled("Chat", false)
        ns.host:Print(gameHidden and L["The game's chat window comes back after a /reload."]
            or L["Hubbub's chat windows close after a /reload."])
        ns.host:Print(L["To use Hubbub again, switch Chat back on under Modules on {name}'s General page."])
        return
    end
    local wasOff = not Fathom.Modules.IsEnabled("Chat")
    if wasOff then Fathom.Modules.SetEnabled("Chat", true) end
    local s = {}
    Which.Set(s, v)
    local db = chatDB()
    db.showWindows, db.hideGame = s.enabled, s.hideGame
    if ns.ApplyShow and ns.ApplyShow() then
        ns.host:Print(L["The game's chat window comes back after a /reload."])
    end
    if v == "none" then
        ns.host:Print(L["Neither hides every chat message. You can still type in the input box."])
    end
end

-- Fathom's settings page for Chat: the choice, then a pointer to Hubbub's
-- own settings window (the gear on its tabs, or /hubbub). They move onto
-- a Fathom page with the restyle.
ns.host:AddSettingsPage({
    title = "Chat",
    options = {
        { type = "dropdown", label = L["Chat shown"], choices = Which.CHOICES,
            tip = L["{name}'s is Hubbub's chat windows in place of the game's. Both shows the two side by side, with the input box staying the game's. The game's chat window comes back only after a /reload. The game's switches Chat off; to use Hubbub again, switch Chat back on under Modules on {name}'s General page."],
            get = function() return ns.Which() end,
            set = function(v) ns.SetWhich(v) end },
        { type = "text", text = L["Neither hides every chat message: you see no chat at all until you pick another choice."] },
        { type = "text", text = L["Chat (Hubbub) has its own settings window: the gear on its tabs, or /hubbub from chat. Its tabs and settings are shared by all your characters unless one keeps its own."] },
        { type = "button", label = L["Open chat settings"], primary = true, onClick = function()
            if _G.FathomOptionsWindow then _G.FathomOptionsWindow:Hide() end
            if ns.Options and ns.Options.Open then ns.Options.Open() end
        end },
    },
})
