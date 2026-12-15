-- Huddle's zone data: where each Classic dungeon's entrance is, and which
-- zones lie next to which. IDs only; names are asked of the game when they
-- are needed (C_Map.GetMapInfo), so every client language works.
--
-- The data is the Classic Era set, uiMapIDs as the game's map list has them.
-- A dungeon that is not listed here (for example a new Forever dungeon) is
-- simply "unknown": its groups get no tag, and the row still shows the zone.

local _, ns = ...

local Zones = {}
ns.Zones = Zones

-- Instance map ID (the `mapID` of C_LFGList.GetActivityInfoTable) -> the
-- uiMapID(s) of the zone(s) holding the entrance.
local ENTRANCES = {
    -- Dungeons
    [36] = { 1436 },         -- The Deadmines: Westfall
    [43] = { 1413 },         -- Wailing Caverns: The Barrens
    [33] = { 1421 },         -- Shadowfang Keep: Silverpine Forest
    [48] = { 1440 },         -- Blackfathom Deeps: Ashenvale
    [34] = { 1453 },         -- The Stockade: Stormwind City
    [90] = { 1426 },         -- Gnomeregan: Dun Morogh
    [47] = { 1413 },         -- Razorfen Kraul: The Barrens
    [189] = { 1420 },        -- Scarlet Monastery: Tirisfal Glades
    [129] = { 1413 },        -- Razorfen Downs: The Barrens
    [70] = { 1418 },         -- Uldaman: Badlands
    [209] = { 1446 },        -- Zul'Farrak: Tanaris
    [349] = { 1443 },        -- Maraudon: Desolace
    [109] = { 1435 },        -- The Temple of Atal'Hakkar: Swamp of Sorrows
    [230] = { 1427, 1428 },  -- Blackrock Depths: Searing Gorge, Burning Steppes
    [229] = { 1427, 1428 },  -- Blackrock Spire: Searing Gorge, Burning Steppes
    [429] = { 1444 },        -- Dire Maul: Feralas
    [289] = { 1422 },        -- Scholomance: Western Plaguelands
    [329] = { 1423 },        -- Stratholme: Eastern Plaguelands
    [389] = { 1454 },        -- Ragefire Chasm: Orgrimmar
    -- Raids
    [309] = { 1434 },        -- Zul'Gurub: Stranglethorn Vale
    [409] = { 1428 },        -- Molten Core: Burning Steppes
    [469] = { 1428 },        -- Blackwing Lair: Burning Steppes
    [249] = { 1445 },        -- Onyxia's Lair: Dustwallow Marsh
    [509] = { 1451 },        -- Ruins of Ahn'Qiraj: Silithus
    [531] = { 1451 },        -- Temple of Ahn'Qiraj: Silithus
    [533] = { 1423 },        -- Naxxramas: Eastern Plaguelands
}

-- Zones that border each other, one pair listed once; both directions are
-- built below. Only zones that hold an entrance above need an entry.
local BORDERS = {
    { 1436, 1429 }, { 1436, 1431 }, { 1436, 1434 },                  -- Westfall: Elwynn Forest, Duskwood, Stranglethorn Vale
    { 1413, 1411 }, { 1413, 1412 }, { 1413, 1440 }, { 1413, 1442 },  -- The Barrens: Durotar, Mulgore, Ashenvale, Stonetalon
    { 1413, 1441 }, { 1413, 1445 },                                  -- The Barrens: Thousand Needles, Dustwallow Marsh
    { 1421, 1420 }, { 1421, 1424 },                                  -- Silverpine Forest: Tirisfal Glades, Hillsbrad Foothills
    { 1440, 1439 }, { 1440, 1442 }, { 1440, 1447 }, { 1440, 1448 },  -- Ashenvale: Darkshore, Stonetalon, Azshara, Felwood
    { 1453, 1429 },                                                  -- Stormwind City: Elwynn Forest
    { 1426, 1432 }, { 1426, 1455 },                                  -- Dun Morogh: Loch Modan, Ironforge
    { 1420, 1422 }, { 1420, 1458 },                                  -- Tirisfal Glades: Western Plaguelands, Undercity
    { 1418, 1432 }, { 1418, 1427 },                                  -- Badlands: Loch Modan, Searing Gorge
    { 1446, 1441 }, { 1446, 1449 },                                  -- Tanaris: Thousand Needles, Un'Goro Crater
    { 1451, 1449 },                                                  -- Silithus: Un'Goro Crater
    { 1443, 1442 }, { 1443, 1444 },                                  -- Desolace: Stonetalon, Feralas
    { 1435, 1419 }, { 1435, 1430 },                                  -- Swamp of Sorrows: Blasted Lands, Deadwind Pass
    { 1427, 1428 },                                                  -- Searing Gorge: Burning Steppes
    { 1428, 1433 },                                                  -- Burning Steppes: Redridge Mountains
    { 1444, 1441 },                                                  -- Feralas: Thousand Needles
    { 1422, 1423 }, { 1422, 1424 },                                  -- Western Plaguelands: Eastern Plaguelands, Hillsbrad Foothills
    { 1434, 1431 },                                                  -- Stranglethorn Vale: Duskwood
    { 1454, 1411 },                                                  -- Orgrimmar: Durotar
}

-- Every zone uiMapID used above (the tests check the two tables against it).
local KNOWN = {
    [1411] = true, -- Durotar
    [1412] = true, -- Mulgore
    [1413] = true, -- The Barrens
    [1418] = true, -- Badlands
    [1419] = true, -- Blasted Lands
    [1420] = true, -- Tirisfal Glades
    [1421] = true, -- Silverpine Forest
    [1422] = true, -- Western Plaguelands
    [1423] = true, -- Eastern Plaguelands
    [1424] = true, -- Hillsbrad Foothills
    [1426] = true, -- Dun Morogh
    [1427] = true, -- Searing Gorge
    [1428] = true, -- Burning Steppes
    [1429] = true, -- Elwynn Forest
    [1430] = true, -- Deadwind Pass
    [1431] = true, -- Duskwood
    [1432] = true, -- Loch Modan
    [1433] = true, -- Redridge Mountains
    [1434] = true, -- Stranglethorn Vale
    [1435] = true, -- Swamp of Sorrows
    [1436] = true, -- Westfall
    [1439] = true, -- Darkshore
    [1440] = true, -- Ashenvale
    [1441] = true, -- Thousand Needles
    [1442] = true, -- Stonetalon Mountains
    [1443] = true, -- Desolace
    [1444] = true, -- Feralas
    [1445] = true, -- Dustwallow Marsh
    [1446] = true, -- Tanaris
    [1447] = true, -- Azshara
    [1448] = true, -- Felwood
    [1449] = true, -- Un'Goro Crater
    [1451] = true, -- Silithus
    [1453] = true, -- Stormwind City
    [1454] = true, -- Orgrimmar
    [1455] = true, -- Ironforge
    [1458] = true, -- Undercity
}

local NEIGHBOURS = {}
for _, pair in ipairs(BORDERS) do
    local a, b = pair[1], pair[2]
    NEIGHBOURS[a] = NEIGHBOURS[a] or {}
    NEIGHBOURS[b] = NEIGHBOURS[b] or {}
    NEIGHBOURS[a][#NEIGHBOURS[a] + 1] = b
    NEIGHBOURS[b][#NEIGHBOURS[b] + 1] = a
end

Zones.ENTRANCES, Zones.BORDERS, Zones.NEIGHBOURS, Zones.KNOWN = ENTRANCES, BORDERS, NEIGHBOURS, KNOWN

-- A zone's name in the player's language, looked up once. A name the game
-- doesn't give is remembered as missing too, until Zones.Reset (Core calls it
-- with each new search), so a gap in the map data costs one call per search.
local names = {}
function Zones.Name(uiMapID)
    local n = names[uiMapID]
    if n ~= nil then return n or nil end
    names[uiMapID] = false
    if not (C_Map and C_Map.GetMapInfo) then return nil end
    local ok, info = pcall(C_Map.GetMapInfo, uiMapID)
    if ok and type(info) == "table" and type(info.name) == "string" and info.name ~= "" then
        names[uiMapID] = info.name:lower()
        return names[uiMapID]
    end
    return nil
end

-- The lower-case zone names near a dungeon (its entrance zones and their
-- neighbours), or nil if the dungeon is not in the table.
local near = {}
function Zones.NearDungeon(instanceMapID)
    local entrances = instanceMapID and ENTRANCES[instanceMapID]
    if not entrances then return nil end
    local set = near[instanceMapID]
    if set then return set end
    set = {}
    local function add(id)
        local n = Zones.Name(id)
        if n then set[n] = true end
    end
    for _, z in ipairs(entrances) do
        add(z)
        for _, nb in ipairs(NEIGHBOURS[z] or {}) do add(nb) end
    end
    near[instanceMapID] = set
    return set
end

-- Forget the looked-up names (a new search; the tests).
function Zones.Reset()
    names, near = {}, {}
end
