-- Larder's widgets: the shared kit (Fathom/Kit.lua, Shared/Kit.lua in the
-- standalone) with this module's own media. Colours follow the theme.

local addonName, ns = ...

ns.UI = ns.host:Kit().ForModule("Interface\\AddOns\\" .. addonName .. "\\media\\", ns.host:Theme().fonts)
