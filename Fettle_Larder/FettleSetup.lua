-- Larder inside Fettle: the core's host. (The standalone build ships
-- Larder/Setup.lua instead; this file is left out of it.)

local _, ns = ...

-- Fettle has its own minimap button (its settings link to Larder): Larder's
-- starts hidden here. Turn it on in Larder's options or /larder minimap on.
ns.DEFAULTS.minimap = { hide = true }
ns.host = Fettle.NewHost("Larder", { defaults = ns.DEFAULTS })

-- A page in Fettle's settings window that points at Larder's own options
-- window. They move onto a Fettle page with the restyle.
ns.host:AddSettingsPage({
    title = "Larder",
    build = function(content, Kit)
        local words = Kit.Text(content, "body", 12, "muted")
        words:SetPoint("TOPLEFT", 12, -4)
        words:SetWidth(content:GetWidth() - 24)
        words:SetText("Larder's options are in its own window. /larder config, or its minimap button if shown, opens it too.")
        local open = Kit.Button(content, "Open Larder options", function()
            -- Open (never toggle) and close the settings window, which
            -- would otherwise cover it.
            if _G.FettleOptionsWindow then _G.FettleOptionsWindow:Hide() end
            ns.ShowConfig()
        end, { primary = true })
        open:SetPoint("TOPLEFT", words, "BOTTOMLEFT", 0, -12)
        return (words:GetStringHeight() or 32) + 50
    end,
})
