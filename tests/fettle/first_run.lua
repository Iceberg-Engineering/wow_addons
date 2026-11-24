-- First run is clear (roadmap R2.9; UX R2UX-05, R2UX-06, R2UX-11, R4-U10):
-- the General page says what each part changes, closing the wizard says
-- how to get it back, a game frame asked back shows the reload bar in the
-- settings window, and the welcome prompt's rows don't overlap.
local T = dofile("tests/lib/wow.lua")

_G.Settings = {
    RegisterCanvasLayoutCategory = function(frame, name) return { frame = frame, name = name } end,
    RegisterAddOnCategory = function() end,
}
_G.GameTooltip = T.newObject("GameTooltip", "GameTooltip")
T.addon("Fettle_Options")
T.addon("Fettle_LFG")
T.addon("Fettle_Larder")
T.addon("Fettle_Units", { enabled = false }) -- installed, never loaded here
T.addon("Fettle_Bags", { enabled = false })
local F = T.loadAddon("Fettle")
T.login()

local function said(pattern)
    for _, line in ipairs(T.world.printed) do
        if line:find(pattern, 1, true) then return true end
    end
    return false
end

---------------------------------------------------------------------------
-- What a part changes, in one sentence
---------------------------------------------------------------------------

local Units = F.Modules.byKey.Units
T.eq(F.Modules.Describe(Units), "Adds player, target, focus and pet frames, and replaces the game's cast bars and focus and pet frames.",
    "a part's offer as a sentence: a capital and a full stop")
T.eq(F.Modules.Describe({ key = "X", title = "X" }), "On unless you switch it off.", "a part that starts on says so")

---------------------------------------------------------------------------
-- The General page: a sentence under each part's switch
---------------------------------------------------------------------------

SlashCmdList.FETTLE("")
local win = _G.FettleOptionsWindow
local opts = T.world.addons.Fettle_Options.ns.Options
local general = opts.pages.general
local described = {}
for i, e in ipairs(general.entries) do
    if e.type == "toggle" and e.module then
        local nextE, w, t = general.entries[i + 1], general.controls[i], general.controls[i + 1]
        T.check(nextE and nextE.type == "text" and nextE.describes == e.module.key,
            e.module.title .. ": its sentence follows its switch")
        if t then
            described[e.module.key] = true
            T.eq(t.text, F.Modules.Describe(e.module), e.module.title .. ": says what it changes")
            local _, _, wy = w:GetPoint(1) -- (the mock: point, x, y)
            local tp, tx, ty = t:GetPoint(1)
            T.eq(tp, "TOPLEFT", e.module.title .. ": placed from its top")
            T.eq(tx, 12 + 38, e.module.title .. ": under the switch's label, not its knob")
            T.check(-ty >= -wy + w:GetHeight(), e.module.title .. ": under the switch, not over it")
        end
    end
end
for _, key in ipairs({ "LFG", "Larder", "Units", "Bags" }) do
    T.check(described[key], "every installed part is described: " .. key)
end
T.check(not described.Chat, "a part that isn't installed gets no sentence (it's on the 'later' line)")

---------------------------------------------------------------------------
-- The reload bar for a game frame asked back
---------------------------------------------------------------------------

local bar = win.reloadBar
T.check(not bar:IsShown(), "no reload bar to start with")
local host = F.NewHost("Units", {})
local frame = { enabled = true, hideGame = true }
local o = { label = "Player frame shown", settings = function() return frame end, apply = function() end,
    wasHidden = function() return true end, host = host, noun = "frame" }
local entry = F.Which.Entry(o)
entry.set("both")
T.check(said("The game's frame comes back after a /reload."), "chat still says it")
T.check(bar:IsShown(), "the settings window shows the reload bar too")
T.eq(bar.words.text, "The game's frame comes back after a /reload.", "saying which frame waits")
T.eq(#F.Which.Waiting(), 1, "one frame waits")
-- The bar's words stop short of the button, on one line.
local _, rel = bar.words:GetPoint(2)
T.check(rel ~= nil and rel ~= bar, "the words end at the button")
-- Hidden again: it never came back, so nothing waits.
entry.set("fettle")
T.check(not bar:IsShown(), "picked hidden again: the bar goes")
T.eq(#F.Which.Waiting(), 0, "and nothing waits")
-- Two frames, or a frame and something else: the general words.
entry.set("game")
local frame2 = { enabled = true, hideGame = true }
F.Which.Change({ settings = function() return frame2 end, apply = function() end, wasHidden = function() return true end,
    host = host, reloadNote = "The game's party frames come back after a /reload." }, "both")
T.check(bar:IsShown(), "two frames waiting: the bar")
T.eq(bar.words.text, "Some changes take effect after a reload.", "with the general words")
T.eq(#F.Which.Waiting(), 2, "both wait")
frame2.hideGame = true -- hidden again elsewhere (another profile's choice, say)
T.eq(#F.Which.Waiting(), 1, "a frame hidden again no longer waits")
opts.Refresh()
T.eq(bar.words.text, "The game's frame comes back after a /reload.", "the bar names the one left")
-- A frame that wasn't hidden this session needs no reload.
local frame3 = { enabled = true, hideGame = true }
F.Which.Change({ settings = function() return frame3 end, apply = function() end, wasHidden = function() return false end,
    host = host, noun = "bar" }, "game")
T.eq(#F.Which.Waiting(), 1, "a frame never hidden this session doesn't wait")
-- Two bars with the same note: said once, so the bar can still name it.
local frame4 = { enabled = true, hideGame = true }
F.Which.Change({ settings = function() return frame4 end, apply = function() end, wasHidden = function() return true end,
    host = host, noun = "frame" }, "both")
T.eq(#F.Which.Waiting(), 1, "the same note once")
T.eq(bar.words.text, "The game's frame comes back after a /reload.", "and the bar still names it")
win:Hide()

---------------------------------------------------------------------------
-- Closing the wizard says how to open it again
---------------------------------------------------------------------------

local CLOSED = "Setup guide closed; nothing was changed. /fettle wizard opens it again."
SlashCmdList.FETTLE("wizard")
local w = _G.FettleWizardWindow
T.check(w:IsShown(), "the wizard is open")
T.check(not said(CLOSED), "nothing said while it is open")
w:Hide() -- Esc (UISpecialFrames) hides it
T.check(said(CLOSED), "Esc says /fettle wizard brings it back")
-- Hidden with the whole interface (Alt+Z): still open, nothing said.
T.world.printed = {}
SlashCmdList.FETTLE("wizard")
w:Hide()
T.world.printed = {}
SlashCmdList.FETTLE("wizard")
w.IsShown = function() return true end -- the OnHide of a hidden parent
w.scripts.OnHide(w)
w.IsShown = nil
T.check(not said(CLOSED), "not when the interface is only hidden")
-- Finish says what it did, not that it was closed.
local function nextPage() w.next.scripts.OnClick(w.next, "LeftButton") end
for _ = 1, 4 do if w:IsShown() then nextPage() end end
T.check(not w:IsShown(), "finished")
T.check(not said(CLOSED), "Finish doesn't say it was closed")

---------------------------------------------------------------------------
-- The welcome prompt: rows as tall as their wrapped text (R4-U10)
---------------------------------------------------------------------------

local list = {}
for _, m in ipairs(F.Modules.list) do
    if m.optIn then list[#list + 1] = m end
end
F.ShowWelcome(list)
local ww = _G.FettleWelcomeWindow
local bottom = ww.rowTop
for i, m in ipairs(list) do
    local r = ww.rows[i]
    T.eq(r.label.text, m.title, m.key .. ": the part's name on its switch")
    T.eq(r.note.text, F.Modules.Describe(m), m.key .. ": what it changes under it")
    local y = -select(3, r:GetPoint(1))
    T.check(y >= bottom, m.key .. ": starts under the row above and its text")
    bottom = y + r:GetHeight() + r.note:GetStringHeight()
end
T.check(ww.rows[#list].note:GetStringHeight() > 14, "the longest texts wrap (the case that overlapped)")
T.check(ww:GetHeight() >= bottom + ww.note:GetStringHeight() + ww.go:GetHeight(), "the window holds every row and text")
-- Fewer parts next time: the spare rows and their texts hide.
F.ShowWelcome({ Units })
T.check(ww.rows[1]:IsShown() and ww.rows[1].note:IsShown(), "one row shown")
T.check(not ww.rows[2]:IsShown() and not ww.rows[2].note:IsShown(), "the rest hidden, texts too")

T.done("first_run")
