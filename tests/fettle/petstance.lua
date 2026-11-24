-- Pet and stance bars (roadmap 2.6).
local T = dofile("tests/lib/wow.lua")
_G.GameTooltip = T.newObject("GameTooltip", "GameTooltip")
_G.PetActionBar = T.newObject("Frame", "PetActionBar", UIParent)
_G.StanceBar = T.newObject("Frame", "StanceBar", UIParent)
for i = 1, 10 do
    T.newObject("CheckButton", "PetActionButton" .. i, _G.PetActionBar):RegisterEvent("PET_BAR_UPDATE")
    T.newObject("CheckButton", "StanceButton" .. i, _G.StanceBar)
end
T.world.petActions[1] = { name = "Attack", texture = "PET_ATTACK_TEXTURE", isToken = true, active = true }
T.world.petActions[4] = { name = "Shadow Bite", texture = 1001, autocast = true, cooldown = { 10, 6 } }
_G.PET_ATTACK_TEXTURE = 132152
T.world.forms[1] = { texture = 2001, active = true, spellID = 768 }
T.world.forms[2] = { texture = 2002, castable = false, spellID = 5487 }
T.world.bindings.BONUSACTIONBUTTON1 = { "CTRL-F1" }
T.world.bindings.SHAPESHIFTBUTTON2 = { "F2" }
T.addon("Fettle_ActionBars")
local F = T.loadAddon("Fettle", { modulesOn = true })
T.login()
local ns = T.world.addons.Fettle_ActionBars.ns
local pet, stance = ns.bars.pet, ns.bars.stance
T.eq(#pet.buttons, 10, "ten pet buttons")
T.eq(#stance.buttons, 10, "ten stance buttons")

-- Pet bar.
local p1, p4 = pet.buttons[1].frame, pet.buttons[4].frame
T.eq(p1:GetAttribute("type"), "pet", "pet action type")
T.eq(p4:GetAttribute("action"), 4, "pet action index")
T.eq(p1:GetAttribute("type2"), "", "right-click doesn't cast")
T.eq(p1.icon.texture, 132152, "token icon resolved")
T.check(p1.checked, "active pet action checked")
T.check(pet.buttons[4].autocast:IsShown(), "autocast shown")
T.check(not pet.buttons[1].autocast:IsShown(), "and only where it's on")
T.eq(p4.cooldown.cooldown[2], 6, "pet cooldown")
T.eq(pet.buttons[2].frame.alpha, 0, "empty pet slot see-through")
p4.scripts.PostClick(p4, "RightButton")
T.eq(T.world.autocastToggled[1], 4, "right-click toggles autocast")
p4.scripts.PostClick(p4, "LeftButton")
T.eq(#T.world.autocastToggled, 1, "left-click doesn't")
T.check(pet.header.stateDrivers.visibility:find("[@pet,exists] show", 1, true), "pet bar shows with a pet")
T.eq(T.world.overrideBindings["CTRL-F1"].click, p1:GetName(), "pet binding")
T.world.petActions[2] = { name = "Follow", texture = 1002 }
T.fire("PET_BAR_UPDATE")
T.eq(pet.buttons[2].frame.alpha, 1, "pet bar updates")
local Secret = dofile("tests/lib/secret.lua")
T.world.petActions[4].cooldown = { Secret.new(20), Secret.new(6) }
T.fire("PET_BAR_UPDATE_COOLDOWN")
T.eq(p4.cooldown.cooldown[1], 10, "secret pet cooldown left alone")
p1.scripts.OnDragStart(p1)
T.eq(T.world.picked[1], "pet:1", "pick up a pet action")
T.world.cursor = "petaction"
p4.scripts.OnReceiveDrag(p4)
T.eq(T.world.picked[2], "pet:4", "drop a pet action")

-- Stance bar.
local s1, s2 = stance.buttons[1].frame, stance.buttons[2].frame
T.eq(s1:GetAttribute("type"), "spell", "stance casts the form's spell")
T.eq(s1:GetAttribute("spell"), 768, "its spell")
T.eq(s2:GetAttribute("spell"), 5487, "second form")
T.check(s1.checked, "active form checked")
T.check(s2.icon.desaturated, "a form that can't be cast is grey")
T.check(s1:IsShown() and s2:IsShown() and not stance.buttons[3].frame:IsShown(), "as many buttons as forms")
T.eq(T.world.overrideBindings.F2.click, s2:GetName(), "stance binding")
-- Changing form checks the new one.
T.world.forms[1].active, T.world.forms[2].active = false, true
T.fire("UPDATE_SHAPESHIFT_FORM")
T.check(not s1.checked and s2.checked, "the active form follows a form change")
-- A new form, learned in combat, lands after it.
T.enterCombat()
T.world.forms[3] = { texture = 2003, spellID = 783 }
T.fire("UPDATE_SHAPESHIFT_FORMS")
T.eq(#T.world.secureCalls, 0, "nothing secure in combat")
T.eq(stance.buttons[3].frame:GetAttribute("spell"), nil, "spell waits")
T.leaveCombat()
T.eq(stance.buttons[3].frame:GetAttribute("spell"), 783, "set after combat")
T.check(stance.buttons[3].frame:IsShown(), "and its button shown")

-- The game's pet and stance bars hidden by default.
T.check(_G.PetActionBar.parent ~= UIParent and _G.StanceBar.parent ~= UIParent, "game pet and stance bars hidden")
T.check(not _G.PetActionButton1:IsEventRegistered("PET_BAR_UPDATE"), "game pet buttons stop listening")
T.eq(ns.Which("pet"), "fettle", "pet bar: Fettle's")
ns.SetWhich("stance", "game")
T.check(not stance.on, "stance bar can be the game's")
T.done("petstance")
