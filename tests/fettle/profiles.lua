-- Roadmap 2.10: managing profiles (new, copy, rename, delete) and choosing
-- which one applies: this character, a spec, a role, the account default.
local T = dofile("tests/lib/wow.lua")

local F = T.loadAddon("Fettle")
T.login()
local P, DB = F.Profiles, F.DB
local changes = {}
F.bus.On("PROFILE_CHANGED", function(_, name) changes[#changes + 1] = name end)
local function said(words)
    for _, line in ipairs(T.world.printed) do if line:find(words, 1, true) then return true end end
    return false
end

-- Creating.
T.eq(table.concat(P.List(), ","), "Default", "starts with Default")
T.eq(select(2, P.Create("  ")), "a profile needs a name", "a name is needed")
T.eq(select(2, P.Create(("x"):rep(49))), "that name is too long", "names are kept short")
T.eq(select(2, P.Create("?")), "pick another name", "the wildcard key can't be a name")
T.eq(select(2, P.Create("Default")), "a profile called Default already exists", "no duplicates")
T.eq(select(2, P.Create("Raid", "Nope")), "no profile called Nope", "copy needs a source")
T.check(P.Create(" Raid "), "created")
T.check(DB.ProfileExists("Raid"), "with the name trimmed")
DB.GetProfile("Raid").theme = "neutral"
DB.GetProfile("Raid").Units = { scale = 1.3, show = { player = false } }
T.check(P.Create("Raid 2", "Raid"), "copied")
local copyP = DB.GetProfile("Raid 2")
T.eq(copyP.theme, "neutral", "the copy has the settings")
copyP.Units.show.player = true
T.eq(DB.GetProfile("Raid").Units.show.player, false, "a deep copy: changing it leaves the original")

-- Assigning.
T.eq(select(2, P.SetCharacter("Nope")), "no profile called Nope", "unknown names refused")
T.check(P.SetCharacter("Raid"), "this character uses Raid")
T.eq(DB.activeName, "Raid", "switched")
T.eq(changes[#changes], "Raid", "PROFILE_CHANGED fired")
T.world.player.spec = nil
T.eq(select(2, P.SetSpec("Raid")), "your spec isn't known yet", "no spec, no spec profile")
T.world.player.spec = 3
T.check(P.SetSpec("Raid 2"), "spec profile set")
local specKey = DB.SpecKey()
T.eq(DB.account.assign.spec[specKey], "Raid 2", "for the current spec")
T.eq(select(2, P.SetRole("HEALS", "Raid")), "the roles are tank, healer and damager", "unknown role refused")
T.check(P.SetRole("DAMAGER", "Raid"), "role profile set")
T.check(P.SetAccount("Raid 2"), "account default set")
P.SetUseGroupRole(true)
T.eq(DB.account.assign.useGroupRole, true, "group role switch")
P.SetUseGroupRole(false)
P.SetCharacter(nil)
T.eq(DB.char.override, false, "character choice cleared")
T.eq(DB.activeName, "Raid 2", "the spec's profile applies next")

-- Renaming follows every assignment; the active profile keeps going.
local before = #changes
T.eq(select(2, P.Rename("Default", "Base")), "the Default profile keeps its name", "Default keeps its name")
T.eq(select(2, P.Rename("Raid 2", "Raid")), "a profile called Raid already exists", "no clash")
T.check(P.Rename("Raid 2", "Mythic"), "renamed")
T.eq(DB.account.assign.spec[specKey], "Mythic", "spec assignment follows")
T.eq(DB.account.assign.account, "Mythic", "account default follows")
T.eq(DB.activeName, "Mythic", "active under its new name")
T.eq(#changes, before, "same profile: no PROFILE_CHANGED")
T.eq(DB.GetProfile("Mythic").theme, "neutral", "settings kept")

-- Deleting clears what pointed at it.
T.eq(select(2, P.Delete("Default")), "the Default profile can't be deleted", "Default stays")
P.SetCharacter("Mythic")
T.check(P.Delete("Mythic"), "deleted")
T.check(not DB.ProfileExists("Mythic"), "gone")
T.eq(DB.account.assign.spec[specKey], nil, "spec assignment cleared")
T.eq(DB.account.assign.account, "Default", "account default back to Default")
T.eq(DB.char.override, false, "character choice cleared")
T.eq(DB.activeName, "Raid", "the role's profile applies now")
T.eq(changes[#changes], "Raid", "and PROFILE_CHANGED said so")

-- In combat the switch waits; management still works.
T.enterCombat()
P.SetCharacter("Default")
T.eq(DB.activeName, "Raid", "no switch in combat")
T.leaveCombat()
T.eq(DB.activeName, "Default", "switched when combat ended")
P.SetCharacter(nil)

-- /fettle profile.
T.world.printed = {}
SlashCmdList.FETTLE('profile new "Arena team" from Raid')
T.check(DB.ProfileExists("Arena team") and DB.GetProfile("Arena team").theme == "neutral", "new ... from, quoted name")
T.check(said("profile Arena team created from Raid."), "says so")
SlashCmdList.FETTLE('profile rename "Arena team" Arena')
T.check(DB.ProfileExists("Arena"), "rename")
SlashCmdList.FETTLE("profile list")
T.check(said("profiles: Arena, Default, Raid"), "list")
SlashCmdList.FETTLE("profile role tank Arena")
T.eq(DB.account.assign.role.TANK, "Arena", "role")
SlashCmdList.FETTLE("profile role tank -")
T.eq(DB.account.assign.role.TANK, nil, "role cleared")
SlashCmdList.FETTLE("profile spec Arena")
T.eq(DB.account.assign.spec[specKey], "Arena", "spec")
T.check(said("active profile: Arena (chosen for your spec)"), "says which and why")
SlashCmdList.FETTLE("profile spec -")
SlashCmdList.FETTLE("profile account Arena")
T.eq(DB.account.assign.account, "Arena", "account")
SlashCmdList.FETTLE("profile grouprole on")
T.eq(DB.account.assign.useGroupRole, true, "grouprole on")
SlashCmdList.FETTLE("profile grouprole maybe")
T.check(said("/fettle profile grouprole on or off."), "grouprole needs on or off")
SlashCmdList.FETTLE("profile delete Arena")
T.check(not DB.ProfileExists("Arena"), "delete")
SlashCmdList.FETTLE("profile delete Default")
T.check(said("the Default profile can't be deleted."), "refusals are said")
SlashCmdList.FETTLE("profile help")
T.check(said("/fettle profile rename <old> <new>"), "help")

-- Saved across a reload.
T.fire("PLAYER_LOGOUT")
T.saveVariables("FettleDB", "FettleCharDB")
T.check(T.world.sv.FettleDB.profiles.Raid ~= nil, "profiles saved")
T.eq(T.world.sv.FettleDB.assign.role.DAMAGER, "Raid", "assignments saved")

T.done("profiles")
