-- Chinwag's widgets: the shared kit (Fettle/Kit.lua, Shared/Kit.lua in the
-- standalone) with this module's own media. Colours follow the theme. Both
-- hosts load the theme fonts once at login, so text never comes up blank.

local addonName, ns = ...

ns.UI = ns.host:Kit().ForModule("Interface\\AddOns\\" .. addonName .. "\\media\\", ns.host:Theme().fonts)
