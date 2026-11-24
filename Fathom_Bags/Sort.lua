-- Fathom_Bags: sorting (roadmap 3.8). The Sort buttons call the game's own
-- sort (C_Container.SortBags; for the bank C_Container.SortBank(bankType)
-- where the client has it, else SortBankBags or SortAccountBankBags;
-- SortReagentBankBags; or the old global names), which moves the items
-- itself, rather than moving them one at a time. Only from a click and out
-- of combat; a client without the call shows no Sort button. Which bags
-- the game leaves out of sorting is set in the game's own bag menus.

local _, ns = ...
local host = ns.host
local L = host.L

local Sort = {}
ns.Sort = Sort

-- The client's function by its C_Container name or its old global name.
local function api(name)
    local fn = C_Container and C_Container[name]
    if type(fn) ~= "function" then fn = _G[name] end
    return type(fn) == "function" and fn or nil
end
Sort.api = api

-- The game's sort for the bags or a kind of bank view: "bags",
-- "character" (bank tabs), "bank" (an older client's bank and bank bags),
-- "account" (the warband bank) or "reagent" (an older reagent bank).
local NAMES = {
    bags = "SortBags", character = "SortBankBags", bank = "SortBankBags",
    account = "SortAccountBankBags", reagent = "SortReagentBankBags",
}
function Sort.For(kind)
    -- Newer clients sort a bank by its type in one call.
    local byType = (kind == "character" or kind == "account") and api("SortBank")
    if byType then
        local t = ns.BankType(kind)
        return function() byType(t) end
    end
    return api(NAMES[kind] or "")
end

function Sort.CanSortBags() return Sort.For("bags") ~= nil end

-- Sort one kind (above). Returns true when the game was asked to sort.
function Sort.Run(kind)
    if InCombatLockdown() then
        host:Print(L["You can't sort your items in combat. Try again when combat ends."])
        return false
    end
    local fn = Sort.For(kind)
    if not fn then
        host:Print(L["This game client can't sort these items."])
        return false
    end
    fn()
    return true
end

function Sort.Bags() return Sort.Run("bags") end

-- The game's own setting for which end sorting fills first, where the
-- client has it: nil when it doesn't.
function Sort.RightToLeftAPI()
    local get, set = api("GetSortBagsRightToLeft"), api("SetSortBagsRightToLeft")
    if get and set then return get, set end
    return nil
end
