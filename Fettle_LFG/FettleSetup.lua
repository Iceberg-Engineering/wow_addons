-- Huddle inside Fettle (the LFG module): the core's host. (The standalone
-- build ships Huddle/Setup.lua instead; this file is left out of it.)

local _, ns = ...

local defaults = {}
for k, v in pairs(ns.DEFAULTS) do defaults[k] = v end
defaults.filters = ns.DefaultFilters() -- so unchanged filters are not saved
ns.host = Fettle.NewHost("LFG", { defaults = defaults })

-- A page in Fettle's settings window that points at Huddle's own options
-- (its Options button). They move onto a Fettle page with the restyle.
ns.host:AddSettingsPage({
    title = "Huddle",
    build = function(content, Kit)
        local words = Kit.Text(content, "body", 12, "muted")
        words:SetPoint("TOPLEFT", 12, -4)
        words:SetWidth(content:GetWidth() - 24)
        words:SetText("Huddle's filters and options are in its own window: open it, then use Options in its title bar. /huddle opens it from chat, and you can bind a key to it under Key Bindings, " .. Fettle.NAME .. ".")
        local open = Kit.Button(content, "Open Huddle", function()
            -- Open (never toggle) and close the settings window, which
            -- would otherwise cover it.
            if _G.FettleOptionsWindow then _G.FettleOptionsWindow:Hide() end
            ns.Browser.Show()
        end, { primary = true })
        open:SetPoint("TOPLEFT", words, "BOTTOMLEFT", 0, -12)
        return (words:GetStringHeight() or 32) + 50
    end,
})
