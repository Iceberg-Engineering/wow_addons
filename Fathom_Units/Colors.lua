-- Fathom_Units: health and power colours, from the core's shared unit
-- frame pieces (Fathom/UnitBars.lua), which Fathom_Group uses too. Every
-- identity value is checked with issecretvalue there; a secret falls back
-- to the theme's neutral colours (docs/fathom/DESIGN.md, "Combat and
-- secret values", rule 3).

local _, ns = ...

ns.Colors = {
    Health = Fathom.UnitBars.HealthColor,
    Power = Fathom.UnitBars.PowerColor,
}
