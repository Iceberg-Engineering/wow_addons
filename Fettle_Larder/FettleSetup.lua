-- Larder inside Fettle: the core's host. (The standalone build ships
-- Larder/Setup.lua instead; this file is left out of it.)

local _, ns = ...

ns.host = Fettle.NewHost("Larder", { defaults = ns.DEFAULTS })
