-- Huddle inside Fettle (the LFG module): the core's host. (The standalone
-- build ships Huddle/Setup.lua instead; this file is left out of it.)

local _, ns = ...

local defaults = {}
for k, v in pairs(ns.DEFAULTS) do defaults[k] = v end
defaults.filters = ns.DefaultFilters() -- so unchanged filters are not saved
ns.host = Fettle.NewHost("LFG", { defaults = defaults })
local L = ns.host.L
local Which = Fettle.Which

-- Which Looking For Group window shows (Linus, 2026-11-24: every frame can
-- be replaced or just hidden; roadmap R2.4), as Huddle's own modes, which
-- its window's Options menu and /huddle mode set too: Fettle's is Huddle
-- in place of the game's panel (replace), both is Huddle next to it
-- (beside), the game's leaves the panel alone (off) and neither closes it
-- (hide). Nothing needs a reload.
local TO_MODE = { fettle = "replace", both = "beside", game = "off", none = "hide" }
local FROM_MODE = { replace = "fettle", beside = "both", off = "game", hide = "none" }
ns.TO_MODE, ns.FROM_MODE = TO_MODE, FROM_MODE

-- A page in Fettle's settings window: the choice, then a pointer to
-- Huddle's own options (its Options button). They move onto a Fettle page
-- with the restyle.
ns.host:AddSettingsPage({
    title = "Huddle",
    options = {
        { type = "dropdown", label = L["Looking For Group shown"], choices = Which.CHOICES,
            tip = L["When the game's Looking For Group panel opens. Fettle's opens Huddle in its place, both opens Huddle next to it, the game's leaves the panel alone, and neither closes it so it opens nothing. /huddle and its key binding always open Huddle."],
            get = function() return FROM_MODE[ns.GetDB().mode] or "fettle" end,
            set = function(v) if TO_MODE[v] then ns.SetMode(TO_MODE[v]) end end },
        { type = "text", text = L["Huddle's filters and options are in its own window: open it, then use Options in its title bar. /huddle opens it from chat, and you can bind a key to it under Key Bindings, %s."]:format(Fettle.NAME) },
        { type = "button", label = L["Open Huddle"], primary = true, onClick = function()
            -- Open (never toggle) and close the settings window, which
            -- would otherwise cover it.
            if _G.FettleOptionsWindow then _G.FettleOptionsWindow:Hide() end
            ns.Browser.Show()
        end },
    },
})
