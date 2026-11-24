-- Game frames inside other game frames keep their own choice (roadmap
-- R2.4): the game's pet frame and class power bar stay when the game's
-- player frame is hidden, and the game's target and focus cast bars stay
-- when their frames are hidden.
local T = dofile("tests/lib/wow.lua")
-- Every game frame this suite hides is checked against what its code calls
-- on its parent (tests/lib/parents.lua), before each reset and at the end.
T.auditHeld = true
_G.GameTooltip = T.newObject("GameTooltip", "GameTooltip")

-- The game's frames as they hang together on the client: the pet frame and
-- class power bars in the player frame's bottom container, the cast bars
-- (and target of target) in their unit frame. Unit frames are protected.
local function protected(kind, name, parent)
    local f = T.newObject(kind, name, parent)
    f.protected = true
    f.mouse = true
    return f
end
local PlayerFrame = protected("Button", "PlayerFrame", UIParent)
local container = T.newObject("Frame", "PlayerBottomManagedFrameContainer", PlayerFrame)
container:SetPoint("TOP", PlayerFrame, "BOTTOM", 30, 25)
local PetFrame = protected("Button", "PetFrame", container)
PetFrame:RegisterEvent("UNIT_PET")
local combo = T.newObject("Frame", "RogueComboPointBarFrame", container)
combo:RegisterEvent("UNIT_POWER_FREQUENT")
local TotemFrame = T.newObject("Frame", "TotemFrame", container)

local function unitFrame(name)
    local f = protected("Button", name, UIParent)
    f:RegisterEvent("PLAYER_TARGET_CHANGED")
    f.TargetFrameContainer = T.newObject("Frame", nil, f)
    f.TargetFrameContent = T.newObject("Frame", nil, f)
    f.healthbar = T.newObject("StatusBar", nil, f.TargetFrameContent)
    f.healthbar:RegisterEvent("UNIT_HEALTH")
    f.spellbar = T.newObject("StatusBar", name .. "SpellBar", f)
    f.spellbar:RegisterEvent("UNIT_SPELLCAST_START")
    -- The game's code asks the cast bar's parent where to put it.
    f.ShouldAnchorSpellBarToAuraContainer = function() return false end
    protected("Button", name .. "ToT", f)
    -- No target or focus yet, and nothing being cast: the game keeps the
    -- frame and its cast bar hidden (it shows the frame only on
    -- PLAYER_TARGET_CHANGED or PLAYER_FOCUS_CHANGED).
    f.spellbar:Hide()
    f:Hide()
    return f
end
local TargetFrame, FocusFrame = unitFrame("TargetFrame"), unitFrame("FocusFrame")
local spellbar = TargetFrame.spellbar

T.world.units.player = { name = "Tester", class = "ROGUE", isPlayer = true, health = 800, maxHealth = 1000,
    power = 50, maxPower = 100, powerType = 3, level = 60 }
-- Saved: the game's pet frame, class power bar and target and focus cast
-- bars kept (the defaults hide them).
local function keep() return { hideGame = false } end
T.world.sv.FettleDB = { profiles = { Default = { Units = {
    pet = keep(), classPower = { enabled = false, hideGame = false },
    cast = { target = keep(), focus = keep() },
} } } }
-- The hooks Units puts on the game's frames run as Fettle's code (the
-- mock's hooksecurefunc); hookCount says which and how often.
local _, hookCount = T.trackHooks()
T.addon("Fettle_Units")
local F = T.loadAddon("Fettle", { modulesOn = true })
T.login()
local ns = T.world.addons.Fettle_Units.ns

T.check(PlayerFrame:IsVisible() and TargetFrame.parent == UIParent, "the game's player and target frames kept by default")
T.check(not TargetFrame:IsShown(), "the game's target frame hidden while there is no target")
T.check(PetFrame:IsVisible() and combo:IsVisible(), "the kept game frames shown")
T.check(not ns.Hide.Lifted(), "nothing lifted while the player frame shows")
T.eq(ns.Which("pet"), "both", "pet: both")
T.eq(ns.Which("classPower"), "game", "class power: the game's")

-- Hiding the game's player frame with its pet frame and class power kept
-- (the game's or both): they stay shown and usable.
-- An Edit Mode frame size of 150%, and a container with a scale of its own.
container:SetScale(0.8)
PlayerFrame:SetScale(1.5)
local function near(a, b) return math.abs(a - b) < 1e-9 end
T.enterCombat()
ns.SetWhich("player", "fettle")
T.check(PlayerFrame:IsVisible(), "nothing changes in combat")
T.leaveCombat()
T.eq(#T.world.secureCalls, 0, "no protected calls in combat")
T.check(not PlayerFrame:IsVisible(), "the game's player frame hidden after combat")
T.check(PetFrame:IsVisible(), "the game's pet frame stays shown")
T.check(PetFrame:IsEventRegistered("UNIT_PET"), "and keeps its events")
T.check(PetFrame.mouse ~= false, "and still takes clicks")
T.check(combo:IsVisible() and combo:IsEventRegistered("UNIT_POWER_FREQUENT"), "the game's class power bar stays, listening")
T.check(container.parent == UIParent, "their container lifted out to UIParent")
local p = container.points[1]
T.check(p and p[1] == "TOP" and p[2] == PlayerFrame and p[3] == "BOTTOM", "keeping its anchor under the player frame")
T.check(PetFrame.parent == container and combo.parent == container, "the frames themselves keep their parent")
-- The game puts a frame back in its container when it shows again (a pet
-- summoned): it stays visible.
PetFrame:Hide()
PetFrame:SetParent(container)
PetFrame:Show()
T.check(PetFrame:IsVisible(), "the pet frame shows again inside the lifted container")
-- The player frame's scale (Edit Mode frame size) is followed.
T.check(near(container:GetScale(), 1.2), "container at its own scale times the player frame's")
PlayerFrame:SetScale(1.2)
T.check(near(container:GetScale(), 0.96), "and follows a new frame size")
T.eq(hookCount[PlayerFrame] and hookCount[PlayerFrame].SetScale, 1, "the player frame's SetScale hooked once")
-- A new frame size in combat (the game's code): the hook makes no
-- protected call; the container, which holds the protected pet frame,
-- follows after combat.
rawset(container, "protected", true)
T.enterCombat()
T.secure(function() PlayerFrame:SetScale(1.0) end)
T.check(near(container:GetScale(), 0.96), "in combat: waits")
T.leaveCombat()
T.eq(#T.world.secureCalls, 0, "the SetScale hook makes no protected call in combat")
T.check(near(container:GetScale(), 0.8), "followed after combat")
rawset(container, "protected", nil)
PlayerFrame:SetScale(1.2)

-- Class power hidden, pet kept: only class power goes.
ns.SetWhich("classPower", "fettle")
T.check(not combo:IsVisible() and PetFrame:IsVisible(), "class power hidden on its own, the pet frame stays")
T.check(not combo:IsEventRegistered("UNIT_POWER_FREQUENT"), "the hidden bar stops listening")
-- Pet hidden too: nothing left to keep, the container goes back with the
-- hidden player frame (the totem bar with it).
ns.SetWhich("pet", "fettle")
T.check(not ns.Hide.Lifted() and container.parent == PlayerFrame, "container back in the hidden player frame")
T.check(near(container:GetScale(), 0.8), "with its own scale back")
T.check(not PetFrame:IsVisible() and not TotemFrame:IsVisible(), "pet frame and totem bar hidden with it")
-- The game moving a hidden pet frame back into its container (Edit Mode
-- applying a layout) doesn't show it: it goes back under the hidden frame.
PetFrame:SetParent(container)
T.check(PetFrame.parent ~= container and not PetFrame:IsVisible(), "a hidden pet frame put back under the hidden frame")
-- Asking for the pet frame back needs a reload (its events are gone), and
-- says so; the player frame showing it is lifted again at once.
local printed
local realPrint = ns.host.Print
ns.host.Print = function(_, msg) printed = msg end
ns.SetWhich("pet", "game")
T.eq(printed, "The game's pet frame comes back after a /reload.", "pet frame asked back: reload note")
T.check(ns.Hide.Lifted(), "the container lifted again for it")
-- Asking the player frame back keeps the container lifted (the player
-- frame stays hidden until the reload).
printed = nil
ns.SetWhich("player", "both")
T.eq(printed, "The game's player frame comes back after a /reload.", "player frame asked back: reload note")
T.check(ns.Hide.Lifted(), "the container stays lifted until the reload")
ns.host.Print = realPrint

-- The game's target frame hidden with its cast bar kept: the frame stays
-- as the cast bar's parent but is emptied.
ns.SetWhich("cast.target", "both")
ns.SetWhich("target", "fettle")
T.check(spellbar.parent == TargetFrame, "the cast bar keeps its parent")
-- The frame was hidden (no target) and its events are gone, so it is shown
-- and kept shown; the cast bar's own events show the bar.
T.check(TargetFrame:IsVisible(), "the emptied target frame is shown, though there was no target")
spellbar:Show() -- UNIT_SPELLCAST_START on the cast bar itself
T.check(spellbar:IsVisible(), "the game's target cast bar shows")
T.check(spellbar:IsEventRegistered("UNIT_SPELLCAST_START"), "and keeps its events")
T.check(spellbar:GetParent().ShouldAnchorSpellBarToAuraContainer() == false, "its parent still answers the game's code")
T.check(not TargetFrame.TargetFrameContainer:IsVisible() and not TargetFrame.TargetFrameContent:IsVisible(),
    "the target frame's art and bars hidden")
T.check(not TargetFrame:IsEventRegistered("PLAYER_TARGET_CHANGED") and not TargetFrame.healthbar:IsEventRegistered("UNIT_HEALTH"),
    "the target frame stops listening")
T.eq(TargetFrame.mouse, false, "and takes no clicks")
T.check(not _G.TargetFrameToT:IsVisible(), "its target of target goes with it")
T.check(ns.Hide.Emptied("TargetFrame"), "emptied, not moved")
-- The game's code hiding it again (its Update with no target, from Edit
-- Mode) is undone, after combat when in combat.
TargetFrame:Hide()
T.check(TargetFrame:IsShown(), "shown again when the game hides it")
T.enterCombat()
T.secure(function() TargetFrame:Hide() end) -- the game's own code
T.check(not TargetFrame:IsShown(), "not in combat")
T.leaveCombat()
T.check(TargetFrame:IsShown(), "after combat")
T.eq(#T.world.secureCalls, 0, "with no protected calls in combat")
T.eq(hookCount[TargetFrame] and hookCount[TargetFrame].Hide, 1, "its Hide hooked once")
-- Then the cast bar hidden too: the whole frame goes.
ns.SetWhich("cast.target", "fettle")
T.check(not spellbar:IsVisible() and not spellbar:IsEventRegistered("UNIT_SPELLCAST_START"), "cast bar hidden")
T.check(TargetFrame.parent ~= UIParent and not ns.Hide.Emptied("TargetFrame"), "the target frame now hidden whole")
local hiddenParent = TargetFrame.parent
TargetFrame:SetParent(UIParent)
T.check(TargetFrame.parent == hiddenParent, "and put back under the hidden frame if the game moves it")
T.eq(hookCount[TargetFrame] and hookCount[TargetFrame].SetParent, 1, "its SetParent hooked once")
-- The game moving it in combat: the hook makes no protected call; it goes
-- back under the hidden frame after combat.
T.enterCombat()
T.secure(function() TargetFrame:SetParent(UIParent) end)
T.check(TargetFrame.parent == UIParent, "moved by the game in combat: left until combat ends")
T.leaveCombat()
T.eq(#T.world.secureCalls, 0, "the SetParent hook makes no protected call in combat")
T.check(TargetFrame.parent == hiddenParent, "then put back under the hidden frame")
TargetFrame:Hide()
T.check(not TargetFrame:IsShown(), "no longer shown again once hidden whole")
-- Focus: its game frame is hidden by default, so with its cast bar kept it
-- was emptied at login, and shown though there was no focus.
FocusFrame.spellbar:Show()
T.check(FocusFrame:IsShown() and FocusFrame.spellbar:IsVisible() and not FocusFrame.TargetFrameContent:IsVisible(),
    "at login: the game's focus cast bar kept, the focus frame emptied")
T.check(ns.Hide.Emptied("FocusFrame") and FocusFrame.parent == UIParent, "the focus frame stays in place")
-- Its cast bar hidden in combat: waits, then no protected calls.
T.enterCombat()
ns.SetWhich("cast.focus", "none")
T.check(FocusFrame.spellbar:IsVisible(), "nothing in combat")
T.leaveCombat()
T.eq(#T.world.secureCalls, 0, "still no protected calls in combat")
T.check(not FocusFrame.spellbar:IsVisible() and FocusFrame.parent ~= UIParent, "then cast bar and focus frame hidden")

-- The settings page says so on the choices.
local tips = {}
for _, e in ipairs(F.settingsPages.Units.options) do
    if e.tip then tips[#tips + 1] = e.tip end
end
local all = table.concat(tips, "\n")
T.check(all:find("pet frame stays when you hide the game's player frame", 1, true), "pet tip")
T.check(all:find("class power bar stays when you hide the game's player frame", 1, true), "class power tip")
T.check(all:find("cast bar stays when you hide the game's frame", 1, true), "cast bar tip")
T.done("units_children")
