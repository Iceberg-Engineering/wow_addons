-- Fettle core: the "which shows" choice every frame Fettle replaces has
-- (roadmap 2.24, 2.25): Fettle's, the game's, both, or neither. One choice
-- over the two settings it stands for: enabled (Fettle's frame shows) and
-- hideGame (the game's frame is hidden). Modules use this instead of their
-- own copy: the choices, reading and writing the two settings, the
-- settings entry and the reload note.

local _, ns = ...
local L = ns.L

local Which = {}
ns.Which = Which

Which.CHOICES = {
    { value = "fettle", text = L["{name}'s"] },
    { value = "game", text = L["The game's"] },
    { value = "both", text = L["Both"] },
    { value = "none", text = L["Neither (hidden)"] },
}
-- For a frame whose game version can't be hidden on its own: on or off.
Which.FETTLE_ONLY = { Which.CHOICES[1], { value = "none", text = L["Not shown"] } }
-- For a game frame Fettle's version moves rather than copies (the
-- minimap): there is only one, so no "both".
Which.NO_BOTH = { Which.CHOICES[1], Which.CHOICES[2], Which.CHOICES[4] }
-- For a game frame Fettle has no frame for (the game's raid tools panel):
-- the game's or hidden.
Which.GAME_ONLY = { Which.CHOICES[2], Which.CHOICES[4] }

-- s: the frame's settings table ({ enabled, hideGame }).
function Which.Get(s)
    if s.enabled then return s.hideGame and "fettle" or "both" end
    return s.hideGame and "none" or "game"
end

-- Returns true when the game's frame was hidden and is now asked back.
function Which.Set(s, v)
    local wasHidden = s.hideGame
    s.enabled = v == "fettle" or v == "both"
    s.hideGame = v == "fettle" or v == "none"
    return (wasHidden and not s.hideGame) and true or false
end

-- A settings entry (Kit.Render dropdown) for one frame:
--   label, tip     what the entry says
--   settings()     the frame's settings table, read at use (profiles change)
--   apply()        run after a change
--   wasHidden()    true when the game's frame was hidden this session
--   host, noun     for the reload note: "The game's <noun> comes back after a /reload."
--                  Name the frame ("player frame", "action bar 1"): the
--                  settings window's reload bar shows the note.
--   plural         the noun is plural: "The game's <noun> come back ..."
--   fettleOnly     only Fettle's or nothing (the game's can't be hidden alone)
--   noBoth         Fettle's, the game's or neither (Which.NO_BOTH)
--   gameOnly       only the game's or hidden (Fettle has no frame for it)
--   reloadNote     the whole reload sentence, in place of the one made from
--                  noun (for a noun that reads as plural: "party frames")
function Which.Entry(o)
    if o.fettleOnly then
        return { type = "dropdown", label = o.label, choices = Which.FETTLE_ONLY, tip = o.tip,
            get = function() return o.settings().enabled and "fettle" or "none" end,
            set = function(v)
                o.settings().enabled = v == "fettle"
                o.apply()
            end }
    end
    if o.noBoth or o.gameOnly then
        return { type = "dropdown", label = o.label, choices = o.noBoth and Which.NO_BOTH or Which.GAME_ONLY, tip = o.tip,
            get = function()
                local s = o.settings()
                if o.gameOnly then return s.hideGame and "none" or "game" end
                if s.enabled then return "fettle" end -- Fettle's moves the game's
                return s.hideGame and "none" or "game"
            end,
            set = function(v) Which.Change(o, v) end }
    end
    return { type = "dropdown", label = o.label, choices = Which.CHOICES, tip = o.tip,
        get = function() return Which.Get(o.settings()) end,
        set = function(v) Which.Change(o, v) end }
end

-- Make the change an entry makes (also for modules' own callers): set,
-- apply, and say when a hidden game frame needs a reload to come back.
-- Game frames asked back this session: [host key and note] = { note,
-- settings }. The frame waits for a /reload while its settings, read now
-- (the active profile's), show the game's frame. Kept for the session
-- only, so a reload clears it; the settings window shows the note in its
-- reload bar (R2.9, UX R2UX-11). At most one entry per frame.
local waiting = {}

local function noteFor(o)
    if o.reloadNote then return o.reloadNote end
    local fmt = o.plural and L["The game's %s come back after a /reload."] or L["The game's %s comes back after a /reload."]
    return fmt:format(o.noun)
end

function Which.Change(o, v)
    local s = o.settings()
    local back = Which.Set(s, v)
    o.apply()
    if back and o.wasHidden() then
        local note = noteFor(o)
        waiting[tostring(o.host and o.host.key) .. "\n" .. note] = { note = note, settings = o.settings }
        o.host:Print(note)
    end
    -- Settings windows grey or bring back what depends on it, wherever
    -- the change was made (a slash command, the wizard).
    if ns.bus then ns.bus.Fire("WHICH_CHANGED") end
end

-- The reload notes of game frames asked back and still waiting for a
-- /reload, in no set order. A frame whose choice now hides it (changed
-- again, or another profile's) doesn't wait; it waits again if a later
-- choice shows it.
function Which.Waiting()
    local notes = {}
    for _, w in pairs(waiting) do
        local ok, s = pcall(w.settings)
        if ok and type(s) == "table" and not s.hideGame then notes[#notes + 1] = w.note end
    end
    table.sort(notes)
    return notes
end

-- A settings entry (or a list of them) that changes only Fettle's frame:
-- Kit.Render greys it out, and says why in its tooltip, while the frame's
-- choice is the game's or hidden. o: the frame, as for Which.Entry (its
-- settings() and label, and noBoth or fettleOnly); { any = { o1, o2 } }
-- for a setting two frames share (greyed only while neither is Fettle's);
-- or { label, settings, toggle = true } for an on/off switch (a skin):
-- greyed while it is off. Returns what it was given.
local function reason(o)
    if o.toggle then return L["Only while \"%s\" is on."]:format(o.label) end
    local list, both = o.any or { o }, false
    local names = {}
    for i, one in ipairs(list) do
        names[i] = "\"" .. one.label .. "\""
        if not (one.noBoth or one.fettleOnly) then both = true end
    end
    local name = table.concat(names, " " .. L["or"] .. " ")
    if both then return L["Set %s to {name}'s or Both to use this."]:format(name) end
    return L["Set %s to {name}'s to use this."]:format(name)
end

-- Which.Needs for every entry of list after choice (the frame's own
-- Which.Entry, found by identity, so entries can move): tabs and text
-- are left alone. Returns list.
function Which.NeedsAfter(o, list, choice)
    local after = false
    for _, e in ipairs(list) do
        if after and e.type ~= "tab" and e.type ~= "text" then Which.Needs(o, e) end
        if e == choice then after = true end
    end
    assert(after, "Which.NeedsAfter: the choice is not in the list")
    return list
end

function Which.Needs(o, e)
    if not e.type then
        for _, one in ipairs(e) do Which.Needs(o, one) end
        return e
    end
    local list = o.any or { o }
    e.enabledWhen = function()
        for i = 1, #list do
            local s = list[i].settings()
            if type(s) == "table" and s.enabled == true then return true end
        end
        return false
    end
    e.whyNot = reason(o)
    return e
end
