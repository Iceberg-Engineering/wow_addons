-- Fathom core: click-casting (roadmap 3.6). Every Fathom unit button (the
-- unit frames, party and raid) works with:
--
--   the game's Click Bindings   Blizzard_ClickBindingUI. They run inside
--                               the secure unit button's own click code,
--                               so any SecureUnitButtonTemplate button
--                               gets them as the game's raid frames do;
--                               there is nothing to register.
--   ClickCastFrames             the global table Clique and other click-
--                               casting addons read: ClickCastFrames[frame]
--                               = true. Clique swaps in a table whose
--                               metatable registers each new entry.
--   ClickCastHeader             Clique's secure header (also Clique.header).
--                               A group header's buttons can be made in
--                               combat, when the table can't be used, so
--                               the header's initialConfigFunction hands
--                               each new button to it securely through the
--                               "clickcast_header" frame ref and its
--                               "clickcast_register" snippet.
--
-- Fathom's own clicks are the wildcard "*type1" target and "*type2"
-- togglemenu, set once when a button is made and before it is registered,
-- and never set again: Clique's bindings ("type1", "shift-type1", ...)
-- win over a wildcard, and a frame on Clique's blacklist (by name, so
-- every Fathom button has one) keeps Fathom's. Modules reach this as
-- Fathom.ClickCast. DESIGN.md, "Click-casting".

local _, ns = ...
-- luacheck: globals ClickCastFrames ClickCastHeader Clique C_ClickBindings ToggleClickBindingFrame ClickBindingFrame

local ClickCast = {}
ns.ClickCast = ClickCast

-- Appended to a group header's initialConfigFunction (self is the new
-- button, its parent the header), after the button's own attributes.
-- Runs in the header's restricted environment, in combat too.
ClickCast.HEADER_SNIPPET = [[
    local clickcast = self:GetParent():GetFrameRef("clickcast_header")
    if clickcast then
        clickcast:SetAttribute("clickcast_button", self)
        clickcast:RunAttribute("clickcast_register")
    end
]]

-- The click-casting addon's secure header, if one is loaded.
function ClickCast.Header()
    local h = rawget(_G, "ClickCastHeader")
    if type(h) == "table" then return h end
    local c = rawget(_G, "Clique")
    if type(c) == "table" and type(c.header) == "table" then return c.header end
    return nil
end

-- True when the game has its own Click Bindings (Blizzard_ClickBindingUI).
function ClickCast.GameAvailable()
    return type(rawget(_G, "C_ClickBindings")) == "table"
end

-- Which system sets the clicks on Fathom's frames:
--   "clique"  Clique is loaded
--   "addon"   another click-casting addon (a ClickCastHeader, or a
--             ClickCastFrames table with a metatable)
--   "game"    the game's Click Bindings
--   "none"    neither: Fathom's own target and menu clicks
function ClickCast.Active()
    if type(rawget(_G, "Clique")) == "table" then return "clique" end
    local t = rawget(_G, "ClickCastFrames")
    if ClickCast.Header() or (type(t) == "table" and getmetatable(t) ~= nil) then return "addon" end
    if ClickCast.GameAvailable() then return "game" end
    return "none"
end

-- A unit button: clicks registered, then the button put in ClickCastFrames
-- (in that order, so a click-casting addon's own RegisterForClicks has the
-- last word). Out of combat: now, or once combat ends.
function ClickCast.Register(frame)
    ns.combat.Run(function()
        frame:RegisterForClicks("AnyUp")
        ClickCastFrames = ClickCastFrames or {}
        ClickCastFrames[frame] = true
    end, "clickcast:" .. tostring(frame:GetName() or frame))
end

-- Group headers whose initialConfigFunction uses HEADER_SNIPPET: each gets
-- the "clickcast_header" frame ref (out of combat), now, at login and
-- whenever a click-casting addon loads later. Which addon header each one
-- has been given is kept here, in a table of this file's own, rather than
-- in a field on the header frame.
local headers, attached = {}, {}
local function attach(h)
    local cc = ClickCast.Header()
    if not cc or attached[h] == cc or not SecureHandlerSetFrameRef then return end
    SecureHandlerSetFrameRef(h, "clickcast_header", cc)
    attached[h] = cc
end
function ClickCast.AttachHeader(h)
    headers[#headers + 1] = h
    ns.combat.Run(function() attach(h) end, "clickcast:header:" .. tostring(h:GetName() or h))
end
-- Clique is in Fathom's OptionalDeps, so it normally loads first; another
-- addon may load later, or set its header up only at login.
local function reattach()
    if not ClickCast.Header() then return end
    for _, h in ipairs(headers) do
        if attached[h] ~= ClickCast.Header() then
            ns.combat.Run(function() attach(h) end, "clickcast:header:" .. tostring(h:GetName() or h))
        end
    end
end
ns.On("ADDON_LOADED", reattach)
ns.On("PLAYER_LOGIN", reattach)

-- Open the game's Click Bindings window, out of combat only, through the
-- game's own ToggleClickBindingFrame (what its spellbook button calls),
-- never ShowUIPanel or LoadAddOn from here: those would run the panel
-- manager and the window's loading from addon code. An open window is left
-- open (the toggle would close it). Returns true, or false and why
-- ("combat" or "missing").
function ClickCast.OpenGame()
    if InCombatLockdown() then return false, "combat" end
    if not ClickCast.GameAvailable() then return false, "missing" end
    local f = rawget(_G, "ClickBindingFrame")
    if f and f:IsShown() then return true end
    if type(rawget(_G, "ToggleClickBindingFrame")) ~= "function" then return false, "missing" end
    ToggleClickBindingFrame()
    return true
end
