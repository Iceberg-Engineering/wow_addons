-- The core's "which shows" choice (roadmap 2.25), used by every module that
-- replaces a game frame.
local T = dofile("tests/lib/wow.lua")
local F = T.loadAddon("Fettle")
T.login()
local W = F.Which

local s = { enabled = true, hideGame = true }
T.eq(W.Get(s), "fettle", "on, game hidden: Fettle's")
s.hideGame = false
T.eq(W.Get(s), "both", "on, game shown: both")
s.enabled = false
T.eq(W.Get(s), "game", "off, game shown: the game's")
s.hideGame = true
T.eq(W.Get(s), "none", "off, game hidden: neither")
for _, v in ipairs({ "fettle", "game", "both", "none" }) do
    W.Set(s, v)
    T.eq(W.Get(s), v, "round trip: " .. v)
end
T.eq(#W.CHOICES, 4, "four choices")
local texts = {}
for i, ch in ipairs(W.CHOICES) do texts[i] = ch.text end
T.eq(table.concat(texts, "|"), "Fettle's|The game's|Both|Neither (hidden)", "worded for players")
T.eq(W.FETTLE_ONLY[1].text .. "|" .. W.FETTLE_ONLY[2].text, "Fettle's|Not shown", "and the two-way choice")
T.eq(W.ONE_OF_TWO[1].value .. "|" .. W.ONE_OF_TWO[2].value, "fettle|game", "one of the two (bags)")
local two = W.Entry({ label = "Bags shown", choices = W.ONE_OF_TWO, settings = function() return s end,
    apply = function() end, wasHidden = function() return false end })
T.eq(two.choices, W.ONE_OF_TWO, "an entry with fewer choices")
two.set("game")
T.check(not s.enabled and not s.hideGame, "the game's: Fettle's off, the game's shown")
two.set("fettle")
T.check(s.enabled and s.hideGame, "Fettle's: on, the game's hidden")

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
T.eq(e.get(), "fettle", "reads the settings")
local before = #T.world.printed
e.set("both")
T.check(frame.enabled and not frame.hideGame, "writes both settings")
T.eq(applied, 1, "applies the change")
T.eq(T.world.printed[#T.world.printed], "|cffff8000Fettle|r: The game's frame comes back after a /reload.", "says a reload brings the game's frame back")
before = #T.world.printed
e.set("fettle")
e.set("game")
T.eq(#T.world.printed, before + 1, "only when the game's frame goes from hidden to shown")
hidden = false
e.set("fettle"); e.set("both")
T.eq(#T.world.printed, before + 1, "and only when it really was hidden this session")

-- Fettle's only: on or not shown, the game's setting left alone.
frame = { enabled = true, hideGame = false }
o.fettleOnly = true
e = W.Entry(o)
T.eq(e.choices, W.FETTLE_ONLY, "two choices")
applied = 0
e.set("none")
T.check(not frame.enabled and frame.hideGame == false, "only Fettle's frame changes")
T.eq(applied, 1, "and it's applied")
T.eq(e.get(), "none", "read back")

T.done("which")
