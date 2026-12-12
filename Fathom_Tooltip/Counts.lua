-- Fathom_Tooltip: how many of an item each of your characters has, on
-- item tooltips (after the item ID). The counts come from the core's
-- Fathom.Inventory, which Fathom_Bags fills; this file never reads
-- FathomInventoryDB. No source (Bags off) gives no lines. The lines show
-- whichever tooltip is chosen, so the setting (itemCounts) is not one of
-- the "Fathom's only" ones; none are added while Bagnon,
-- Baganator/Syndicator or ElvUI is loaded, as they show these counts.
--
--   Linus                         12 · bank 40
--   Anna-Argent Dawn                    bank 8   ("-Argent Dawn" in dim)
--   Warband bank                            12
--   Total                                   72

local _, ns = ...
local host, L, readable = ns.host, ns.L, ns.readable
local Plain = Fathom.Secret.Plain

local Counts = {}
ns.Counts = Counts

Counts.MAX_CHARACTERS = 8

-- Addons that show these counts themselves.
Counts.OVERLAPS = { "Bagnon", "Baganator", "Syndicator", "ElvUI" }

local function loaded(name)
    local api = _G.C_AddOns
    local fn = (api and api.IsAddOnLoaded) or _G.IsAddOnLoaded
    if not fn then return false end
    local ok, on = pcall(fn, name)
    return ok and readable(on) and on and true or false
end

-- The first loaded addon that shows these counts, or nil. One found stays
-- found (addons don't unload).
local overlap
function Counts.Overlap()
    if overlap then return overlap end
    for _, name in ipairs(Counts.OVERLAPS) do
        if loaded(name) then
            overlap = name
            return name
        end
    end
    return nil
end

local function count(v)
    v = Plain(v)
    if type(v) == "number" and v > 0 and v < math.huge then return math.floor(v) end
    return 0
end

-- The rows for an item, as plain data (no colours, so a theme change needs
-- no new rows): { kind = "character", name, realmKey (the source's grouping
-- key, for sorting), realmLabel (the suffix text), realmNamed (true when the
-- label is a real realm name), class, bags, bank, total }; the three realm
-- fields are nil when there is no suffix. Also { kind = "more", n, total },
-- { kind = "warband", total }, { kind = "total", total }. Kept by item and
-- the source's generation: a write to the counts empties the cache.
local cache, cached, cacheGen = {}, 0, nil
local CACHE_MAX = 256
function Counts.Forget() cache, cached, cacheGen = {}, 0, nil end

local function before(a, b)
    if a.isCurrent ~= b.isCurrent then return a.isCurrent end
    if a.total ~= b.total then return a.total > b.total end
    if a.name ~= b.name then return a.name < b.name end
    return (a.realmKey or "") < (b.realmKey or "")
end

local function build(itemID)
    local list, warband = Fathom.Inventory.Counts(itemID)
    if list == nil then return nil end
    local chars = {}
    for _, c in ipairs(list) do
        local name = type(c) == "table" and Plain(c.name)
        if type(name) == "string" and name ~= "" then
            local bags, bank = count(c.bags), count(c.bank)
            if bags + bank > 0 then
                local isCurrent = c.isCurrent == true
                -- A suffix only when the source says the realm differs and
                -- gave a label to show; the source decides, not this file.
                local key, label, named
                if not isCurrent and Plain(c.sameRealm) == false then
                    label = Plain(c.realmLabel)
                    if type(label) == "string" and label ~= "" then
                        named = Plain(c.realmNamed) == true
                        key = Plain(c.realmKey)
                        if type(key) ~= "string" or key == "" then key = nil end
                    else
                        label = nil
                    end
                end
                local class = Plain(c.class)
                chars[#chars + 1] = {
                    kind = "character", name = name, realmKey = key, realmLabel = label, realmNamed = label and named or nil,
                    class = type(class) == "string" and class or nil,
                    bags = bags, bank = bank, total = bags + bank, isCurrent = isCurrent,
                }
            end
        end
    end
    table.sort(chars, before)
    local rows, sum = {}, 0
    local more = { kind = "more", n = 0, total = 0 }
    for i, c in ipairs(chars) do
        sum = sum + c.total
        if i <= Counts.MAX_CHARACTERS then
            c.isCurrent = nil
            rows[#rows + 1] = c
        else
            more.n, more.total = more.n + 1, more.total + c.total
        end
    end
    if more.n > 0 then rows[#rows + 1] = more end
    warband = count(warband)
    if warband > 0 then
        sum = sum + warband
        rows[#rows + 1] = { kind = "warband", total = warband }
    end
    if #rows >= 2 then rows[#rows + 1] = { kind = "total", total = sum } end
    return rows
end

local function rowsFor(itemID)
    local gen = Fathom.Inventory.Generation()
    if gen ~= cacheGen or cached >= CACHE_MAX then
        cache, cached, cacheGen = {}, 0, gen
    end
    local hit = cache[itemID]
    if hit == nil then
        hit = build(itemID) or false
        cache[itemID] = hit
        cached = cached + 1
    end
    return hit or nil
end

local function rgb(name) local r, g, b = host:Color(name) return { r, g, b } end

local function classColour(class)
    if class and host:Theme().useClassColours ~= false then
        local c = RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
        if c and c.r then return { c.r, c.g, c.b } end
    end
    return rgb("text")
end

-- "12", "bank 40" or "12 · bank 40".
local function where(bags, bank)
    if bank <= 0 then return tostring(bags) end
    local b = L["bank %d"]:format(bank)
    if bags <= 0 then return b end
    return L["%d · %s"]:format(bags, b)
end

-- The lines the tooltip would get for itemID, in order, or nil for none:
-- each { kind, left, right, leftColour = { r, g, b }, rightColour,
-- bold (the total) }. Nil when the item ID isn't a readable number, when
-- there is no source, nothing to show, or an addon that shows these counts
-- is loaded. The setting is checked by the caller (Item.OnItem).
function Counts.Lines(itemID)
    if not (readable(itemID) and type(itemID) == "number") then return nil end
    if Counts.Overlap() then return nil end
    local rows = rowsFor(itemID)
    if not rows or #rows == 0 then return nil end
    local text, muted, dim = rgb("text"), rgb("muted"), rgb("dim")
    local out = {}
    for i, r in ipairs(rows) do
        local line
        if r.kind == "character" then
            local left = r.name
            if r.realmLabel then
                local suffix = r.realmNamed and ("-" .. r.realmLabel) or (" (" .. r.realmLabel .. ")")
                left = left .. ns.Code(dim[1], dim[2], dim[3]) .. suffix .. "|r"
            end
            line = { left = left, right = where(r.bags, r.bank), leftColour = classColour(r.class), rightColour = text }
        elseif r.kind == "more" then
            local label = r.n == 1 and L["+1 more character"] or L["+%d more characters"]:format(r.n)
            line = { left = label, right = tostring(r.total), leftColour = dim, rightColour = dim }
        elseif r.kind == "warband" then
            line = { left = L["Warband bank"], right = tostring(r.total), leftColour = muted, rightColour = text }
        else
            line = { left = L["Total"], right = tostring(r.total), leftColour = muted, rightColour = text, bold = true }
        end
        line.kind = r.kind
        out[i] = line
    end
    return out
end

-- Lines whose font was set to bodyBold, by tooltip: { fs, object, file,
-- size, flags }. The game reuses a tooltip's line font strings, so each
-- goes back to its own font when the tooltip is cleared.
local bolded = setmetatable({}, { __mode = "k" })
local hooked = setmetatable({}, { __mode = "k" })

local function restore(tip)
    local list = bolded[tip]
    if not list then return end
    bolded[tip] = nil
    for _, b in ipairs(list) do
        if b.object then b.fs:SetFontObject(b.object)
        elseif b.file then b.fs:SetFont(b.file, b.size, b.flags) end
    end
end

local function bold(tip, i, side)
    local fs = ns.Line(tip, i, side)
    if not (fs and fs.GetFont and fs.SetFont) then return end
    local file, size, flags = fs:GetFont()
    if not (readable(size) and type(size) == "number" and size > 0) then return end
    local bodyBold = host:FontFile("bodyBold")
    if not bodyBold then return end
    if not hooked[tip] then
        hooked[tip] = true
        tip:HookScript("OnTooltipCleared", restore)
    end
    local list = bolded[tip] or {}
    bolded[tip] = list
    list[#list + 1] = { fs = fs, object = fs.GetFontObject and fs:GetFontObject() or nil,
        file = file, size = size, flags = flags }
    fs:SetFont(bodyBold, size, flags)
end

-- Adds the lines for itemID to tip (Item.OnItem has checked the tooltip,
-- the setting and the ID).
function Counts.Add(tip, itemID)
    local lines = Counts.Lines(itemID)
    if not lines then return end
    for _, line in ipairs(lines) do
        local l, r = line.leftColour, line.rightColour
        tip:AddDoubleLine(line.left, line.right, l[1], l[2], l[3], r[1], r[2], r[3])
        if line.bold then
            local n = ns.NumLines(tip)
            bold(tip, n, "Left")
        end
    end
end
