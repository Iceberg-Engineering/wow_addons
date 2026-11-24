-- Larder item priority data.
--
-- Each entry is { itemID, amount } where amount is the (average) health or
-- mana the item restores. Higher amount wins. Level requirements are NOT
-- stored here: they are read from the client at runtime, so a table mistake
-- can only affect ranking, never let the macro pick an unusable item.
--
-- Items that are not listed are still picked up by the tooltip fallback in
-- Core.lua (English clients only), which matters for new WoW Forever food.

local _, ns = ...
ns = ns or {}

local Data = {}
ns.Data = Data

-- Food (out of combat, health). Buff food ("Well Fed") is deliberately
-- absent; the tooltip fallback skips it too unless /larder bufffood on.
Data.food = {
    -- Conjured (mage) food: free, preferred on ties.
    { 5349, 61 }, { 1113, 243 }, { 1114, 552 }, { 1487, 874 },
    { 8075, 1392 }, { 8076, 2148 }, { 22895, 3180 },
    -- Level 1
    { 4540, 61 }, { 117, 61 }, { 2070, 61 }, { 4536, 61 }, { 4604, 61 }, { 787, 61 },
    -- Level 5
    { 4541, 243 }, { 2287, 243 }, { 414, 243 }, { 4537, 243 }, { 4605, 243 }, { 4592, 243 },
    -- Level 15
    { 4542, 552 }, { 3770, 552 }, { 422, 552 }, { 4538, 552 }, { 4606, 552 }, { 4593, 552 },
    -- Level 25
    { 4544, 874 }, { 3771, 874 }, { 1707, 874 }, { 4539, 874 }, { 4607, 874 }, { 4594, 874 },
    -- Level 35
    { 4601, 1392 }, { 4599, 1392 }, { 3927, 1392 }, { 4602, 1392 }, { 4608, 1392 }, { 21552, 1392 },
    -- Level 45
    { 8950, 2148 }, { 8952, 2148 }, { 8932, 2148 }, { 8953, 2148 }, { 8948, 2148 }, { 8957, 2148 },
    -- Health + mana biscuits
    { 13724, 2148 }, { 19301, 4410 },
}

-- Drinks (out of combat, mana).
Data.drink = {
    -- Conjured (mage) water
    { 5350, 151 }, { 2288, 436 }, { 2136, 835 }, { 3772, 1344 },
    { 8077, 1992 }, { 8078, 2934 }, { 8079, 4200 },
    -- Vendor water
    { 159, 151 }, { 1179, 436 }, { 1205, 835 }, { 1708, 1344 }, { 1645, 1992 }, { 8766, 2934 },
    -- Health + mana biscuits
    { 13724, 4410 }, { 19301, 4410 },
}

-- Healthstones (in combat, health). Own cooldown, separate from potions.
-- The 190xx IDs are the Improved Healthstone talent variants.
Data.healthstone = {
    { 5512, 100 }, { 19004, 110 }, { 19005, 120 },
    { 5511, 250 }, { 19006, 275 }, { 19007, 300 },
    { 5509, 500 }, { 19008, 550 }, { 19009, 600 },
    { 5510, 800 }, { 19010, 880 }, { 19011, 960 },
    { 9421, 1200 }, { 19012, 1320 }, { 19013, 1440 },
}

-- Healing potions (in combat, health). Shared potion cooldown.
Data.healthPotion = {
    { 118, 80 }, { 858, 160 }, { 4596, 160 }, { 929, 320 }, { 1710, 520 },
    { 3928, 800 }, { 18839, 1200 }, { 13446, 1400 },
    -- Rejuvenation potions restore both
    { 2456, 120 }, { 18253, 1600 },
    -- Battleground draughts (only usable in battlegrounds; filtered at runtime)
    { 17349, 640 }, { 17348, 1120 },
}

-- Mana gems (in combat, mana). Conjured by mages, own cooldown.
Data.manaGem = {
    { 5514, 400 }, { 5513, 600 }, { 8007, 850 }, { 8008, 1100 },
}

-- Mana potions (in combat, mana). Shared potion cooldown.
Data.manaPotion = {
    { 2455, 160 }, { 3385, 320 }, { 3827, 520 }, { 6149, 800 },
    { 13443, 1200 }, { 18841, 1200 }, { 13444, 1800 },
    -- Rejuvenation potions restore both
    { 2456, 120 }, { 18253, 1600 },
    -- Battleground draughts
    { 17352, 640 }, { 17351, 1120 },
}

-- Bandages (Larder HP's last resort, in and out of combat): { itemID,
-- health, First Aid skill needed }.
Data.bandage = {
    { 1251, 66, 1 }, { 2581, 114, 20 }, { 3530, 161, 50 }, { 3531, 301, 75 },
    { 6450, 400, 100 }, { 6451, 640, 125 }, { 8544, 800, 150 }, { 8545, 1104, 175 },
    { 14529, 1360, 200 }, { 14530, 2000, 225 },
}

-- Conjured items win ties against bought items of equal value: they are free
-- and vanish on logout anyway.
Data.conjured = {
    [5349] = true, [1113] = true, [1114] = true, [1487] = true, [8075] = true,
    [8076] = true, [22895] = true,
    [5350] = true, [2288] = true, [2136] = true, [3772] = true, [8077] = true,
    [8078] = true, [8079] = true,
}

-- Never used, even though their tooltips mention health or mana:
-- Dreamless Sleep potions put you to sleep.
Data.exclude = {
    [12190] = true, -- Dreamless Sleep Potion
    [20002] = true, -- Greater Dreamless Sleep Potion
}

return Data
