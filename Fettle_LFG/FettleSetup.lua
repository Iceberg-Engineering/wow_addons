-- Huddle inside Fettle (the LFG module): the core's host. (The standalone
-- build ships Huddle/Setup.lua instead; this file is left out of it.)

local _, ns = ...

local defaults = {}
for k, v in pairs(ns.DEFAULTS) do defaults[k] = v end
defaults.filters = ns.DefaultFilters() -- so unchanged filters are not saved
ns.host = Fettle.NewHost("LFG", { defaults = defaults })
