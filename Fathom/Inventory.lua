-- Fathom core: item counts on all characters. Fathom_Bags keeps them and
-- sets itself as the source after its check on load; Fathom_Tooltip reads
-- them through here, so neither module needs the other loaded. Without a
-- source, or when the source errors, there is nothing to show.

local _, ns = ...

local Inventory = {}
ns.Inventory = Inventory

-- src.Counts(itemID): a new list of { name, realm, realmDisplay, realmKey,
-- sameRealm, realmLabel, realmNamed, class, bags, bank, isCurrent } per
-- character with a count above 0, and the warband count (a number or nil).
-- name is the character name (on the WoW Forever client the full name, first
-- name and surname). realm is optional: nil on a client without realm names
-- (Forever). Readers do not compare it. realmDisplay, optional, is the
-- readable form ("Argent Dawn").
-- realmKey is an opaque string for grouping and sorting. sameRealm is true
-- or false, or nil when the current character is not known. realmLabel is
-- the text to show for the realm. realmNamed is true when the label is a
-- real realm name, false or nil when it is a stand-in ("This realm",
-- "Realm 4002", "Another realm"). An older source may leave the new fields
-- out; a reader then shows no realm.
-- A source gives cleaned text: name, realmDisplay, realmLabel and the like
-- hold no "|" and no control characters and are capped in length, because
-- Fathom_Tooltip joins them into colour-coded tooltip text.
-- src.Generation(): a whole number that goes up on every write. A later
-- call replaces an earlier source; nil clears it.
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
