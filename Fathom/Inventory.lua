-- Fathom core: item counts on all characters. Fathom_Bags keeps them and
-- sets itself as the source after its check on load; Fathom_Tooltip reads
-- them through here, so neither module needs the other loaded. Without a
-- source, or when the source errors, there is nothing to show.

local _, ns = ...

local Inventory = {}
ns.Inventory = Inventory

-- src.Counts(itemID): a new list of { name, realm, realmDisplay, class,
-- bags, bank, isCurrent } per character with a count above 0, and the
-- warband count (a number or nil). realm is the normalized form used for
-- comparing ("ArgentDawn"); realmDisplay, optional, is the readable form
-- with spaces ("Argent Dawn"). src.Generation(): a whole number that goes up on
-- every write. A later call replaces an earlier source; nil clears it.
local source
function Inventory.SetSource(src) source = src end

-- The list and the warband count, or nil, nil. Never raises.
function Inventory.Counts(itemID)
    if not source then return nil, nil end
    local ok, list, warband = pcall(source.Counts, itemID)
    if not ok or type(list) ~= "table" then return nil, nil end
    return list, type(warband) == "number" and warband or nil
end

-- The source's generation, for keying a cache: 0 without a source or when
-- it errors.
function Inventory.Generation()
    if not source then return 0 end
    local ok, gen = pcall(source.Generation)
    if not ok or type(gen) ~= "number" then return 0 end
    return gen
end
