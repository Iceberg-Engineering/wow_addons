-- Chinwag inside Fettle (the Chat module): the core's host. (The standalone
-- build ships Chinwag/Setup.lua instead; this file is left out of it.)

local _, ns = ...

ns.host = Fettle.NewHost("Chat", { defaults = ns.DEFAULTS })

-- A page in Fettle's settings window that points at Chinwag's own settings
-- window (the gear on its tabs, or /chinwag). They move onto a Fettle page
-- with the restyle.
ns.host:AddSettingsPage({
    title = "Chat",
    build = function(content, Kit)
        local words = Kit.Text(content, "body", 12, "muted")
        words:SetPoint("TOPLEFT", 12, -4)
        words:SetWidth(content:GetWidth() - 24)
        words:SetText("Chat (Chinwag) has its own settings window: the gear on its tabs, or /chinwag from chat. Its tabs and settings are shared by all your characters unless one keeps its own.")
        local open = Kit.Button(content, "Open chat settings", function()
            if _G.FettleOptionsWindow then _G.FettleOptionsWindow:Hide() end
            if ns.Options and ns.Options.Open then ns.Options.Open() end
        end, { primary = true })
        open:SetPoint("TOPLEFT", words, "BOTTOMLEFT", 0, -12)
        return (words:GetStringHeight() or 32) + 50
    end,
})
