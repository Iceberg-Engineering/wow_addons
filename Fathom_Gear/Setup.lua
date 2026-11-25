-- Fathom_Gear: item level, durability and a missing-enchant mark on the
-- item slots of the game's character panel (roadmap 5.2). Loads the first
-- time the character panel opens (Fathom/Modules.lua, onOpen); off until
-- the player switches it on. Each of the three marks has its own switch.
-- Settings follow the active profile.
--
-- Files:
--   Setup.lua  the host, the settings and the slot data
--   Gear.lua   the marks on the slots: the hook, the events, the drawing
--   Page.lua   the settings page and the first draw

local _, ns = ...

ns.DEFAULTS = {
    itemLevel = true,  -- the item level, in the item's quality colour
    durability = true, -- durability as a percentage, coloured good, warn or bad
    enchant = true,    -- a mark on an enchantable slot with no enchant
}

ns.host = Fathom.NewHost("Gear", { defaults = ns.DEFAULTS })
ns.L = ns.host.L

-- Not secret, and not nil.
ns.readable = Fathom.Secret.Readable

-- The character panel's item slots by global name (Blizzard_UIPanels_Game/
-- Mainline/PaperDollFrame.xml) and their inventory slot IDs
-- (INVSLOT_*). The ranged slot exists on WoW Forever (vanilla content);
-- whichever exist are used. The ammo slot has no item level or durability
-- worth showing and is left out.
ns.SLOTS = {
    { "CharacterHeadSlot", 1 }, { "CharacterNeckSlot", 2 }, { "CharacterShoulderSlot", 3 },
    { "CharacterShirtSlot", 4 }, { "CharacterChestSlot", 5 }, { "CharacterWaistSlot", 6 },
    { "CharacterLegsSlot", 7 }, { "CharacterFeetSlot", 8 }, { "CharacterWristSlot", 9 },
    { "CharacterHandsSlot", 10 }, { "CharacterFinger0Slot", 11 }, { "CharacterFinger1Slot", 12 },
    { "CharacterTrinket0Slot", 13 }, { "CharacterTrinket1Slot", 14 }, { "CharacterBackSlot", 15 },
    { "CharacterMainHandSlot", 16 }, { "CharacterSecondaryHandSlot", 17 }, { "CharacterRangedSlot", 18 },
    { "CharacterTabardSlot", 19 },
}

-- Which slots take an enchant on vanilla content, by inventory slot ID
-- (DESIGN.md, "Gear"): true for any item there, or a set of the item's
-- equip locations. Head and legs (librams and arcanums: reputation
-- items, not enchants) are left out, as are the shirt, tabard, neck,
-- rings, trinkets and the ranged slot (scopes are an engineer's item).
-- The off hand takes a shield enchant or a weapon enchant; an off-hand
-- item that isn't a weapon or a shield ("held in off-hand") takes none.
ns.ENCHANTABLE = {
    [15] = true, -- back
    [5] = true,  -- chest
    [9] = true,  -- wrist
    [10] = true, -- hands
    [8] = true,  -- feet
    [16] = true, -- main hand, one-handed or two-handed
    [17] = { INVTYPE_SHIELD = true, INVTYPE_WEAPON = true, INVTYPE_WEAPONOFFHAND = true },
}

-- Slots that can hold a stack (thrown weapons in the ranged slot): the
-- game shows the count at the bottom of the slot, so the item level is
-- left out while there is more than one.
ns.STACKS = { [18] = true }

-- Durability at or below these percentages shows in the theme's bad or
-- warn colour; above, in good.
ns.DURABILITY = { bad = 20, warn = 50 }

-- Run fn(...) protected: an error goes to the error handler and nothing
-- else stops. The hook runs right after the game's own slot update, which
-- must never see an error of ours.
function ns.safe(fn, ...)
    local ok, err = pcall(fn, ...)
    if not ok then
        local handler = geterrorhandler()
        if handler then handler(err) end
    end
    return ok
end
