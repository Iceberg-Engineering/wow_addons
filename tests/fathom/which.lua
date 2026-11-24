-- The core's "which shows" choice (roadmap 2.25), used by every module that
-- replaces a game frame.
local T = dofile("tests/lib/wow.lua")
local F = T.loadAddon("Fathom")
T.login()
local W = F.Which

local s = { enabled = true, hideGame = true }
T.eq(W.Get(s), "fathom", "on, game hidden: Fathom's")
s.hideGame = false
T.eq(W.Get(s), "both", "on, game shown: both")
s.enabled = false
T.eq(W.Get(s), "game", "off, game shown: the game's")
s.hideGame = true
T.eq(W.Get(s), "none", "off, game hidden: neither")
for _, v in ipairs({ "fathom", "game", "both", "none" }) do
    W.Set(s, v)
    T.eq(W.Get(s), v, "round trip: " .. v)
end
T.eq(#W.CHOICES, 4, "four choices")
local texts = {}
for i, ch in ipairs(W.CHOICES) do texts[i] = ch.text end
T.eq(table.concat(texts, "|"), "Fathom's|The game's|Both|Neither (hidden)", "worded for players")
T.eq(W.FATHOM_ONLY[1].text .. "|" .. W.FATHOM_ONLY[2].text, "Fathom's|Not shown", "and the two-way choice")

-- An entry: reads and writes through settings(), applies, and says when a
-- hidden game frame needs a reload.
local host = F.NewHost("Units", {})
local frame = { enabled = true, hideGame = true }
local applied, hidden = 0, true
local o = { label = "Frame shown", tip = "Tip.", settings = function() return frame end,
    apply = function() applied = applied + 1 end, wasHidden = function() return hidden end, host = host, noun = "frame" }
local e = W.Entry(o)
T.eq(e.type, "dropdown", "a dropdown")
T.eq(e.choices, W.CHOICES, "with the four choices")
T.eq(e.get(), "fathom", "reads the settings")
local before = #T.world.printed
e.set("both")
T.check(frame.enabled and not frame.hideGame, "writes both settings")
T.eq(applied, 1, "applies the change")
T.eq(T.world.printed[#T.world.printed], "|cffff8000Fathom|r: The game's frame comes back after a /reload.", "says a reload brings the game's frame back")
before = #T.world.printed
e.set("fathom")
e.set("game")
T.eq(#T.world.printed, before + 1, "only when the game's frame goes from hidden to shown")
hidden = false
e.set("fathom"); e.set("both")
T.eq(#T.world.printed, before + 1, "and only when it really was hidden this session")

-- Fathom's only: on or not shown, the game's setting left alone.
frame = { enabled = true, hideGame = false }
o.fathomOnly = true
e = W.Entry(o)
T.eq(e.choices, W.FATHOM_ONLY, "two choices")
applied = 0
e.set("none")
T.check(not frame.enabled and frame.hideGame == false, "only Fathom's frame changes")
T.eq(applied, 1, "and it's applied")
T.eq(e.get(), "none", "read back")

-- No "both" (Fathom's version moves the game's frame): three choices, and
-- Fathom's whatever the game setting says.
o.fathomOnly = nil
o.noBoth = true
frame = { enabled = false, hideGame = false }
e = W.Entry(o)
T.eq(e.choices, W.NO_BOTH, "three choices")
local words = {}
for i, ch in ipairs(e.choices) do words[i] = ch.value end
T.eq(table.concat(words, ","), "fathom,game,none", "Fathom's, the game's, neither")
T.eq(e.get(), "game", "the game's")
e.set("fathom")
T.eq(e.get(), "fathom", "Fathom's")
frame.hideGame = false
T.eq(e.get(), "fathom", "still Fathom's: there is no both")
e.set("none")
T.check(not frame.enabled and frame.hideGame, "neither: hidden")
T.eq(e.get(), "none", "read back")

-- The game's or hidden (Fathom has no version).
o.noBoth, o.gameOnly = nil, true
frame = { enabled = false, hideGame = false }
e = W.Entry(o)
T.eq(e.choices, W.GAME_ONLY, "two choices")
T.eq(e.choices[1].value .. "," .. e.choices[2].value, "game,none", "the game's or neither")
e.set("none")
T.check(not frame.enabled and frame.hideGame, "hidden")
T.eq(e.get(), "none", "read back")
e.set("game")
T.check(not frame.enabled and not frame.hideGame, "shown again")

T.done("which")
