-- Fettle_Units: health and power colours, from the core's shared unit
-- frame pieces (Fettle/UnitBars.lua), which Fettle_Group uses too. Every
-- identity value is checked with issecretvalue there; a secret falls back
-- to the theme's neutral colours (docs/fettle/DESIGN.md, "Combat and
-- secret values", rule 3).

local _, ns = ...

ns.Colors = {
    Health = Fettle.UnitBars.HealthColor,
    Power = Fettle.UnitBars.PowerColor,
}
