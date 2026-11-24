-- Fathom_Group: the raid frames (roadmap 3.2), for 1 to 40 players.
--
-- Eight SecureGroupHeaderTemplate headers (DESIGN.md, "Group frames"),
-- placed as a grid of blocks of five inside one Edit Mode mover. The two
-- sortings use them differently, for the same layout:
--   by group  header i shows raid group i (groupFilter "i"), in raid order,
--             as block i
--   by role   one header per line of blocks (R3.15, review P3-09): it lists
--             the whole raid sorted tanks, healers, damage (groupBy
--             ASSIGNEDROLE) and lays out that line's blocks itself, five a
--             column (unitsPerColumn 5, maxColumns the groups per line,
--             columnSpacing the space between groups), from its place in
--             the list (startingIndex 1, 21, ... with four a line). With
--             all eight on one line that is one header: one roster walk and
--             one sort per roster or name event, not eight. Headers past
--             the last line stay hidden, their buttons without units.
-- Every button a header can need is made out of combat before it is
-- needed (a header for a whole line of five-a-block columns gets them when
-- the role sort or the groups per line asks for it). The game's secure
-- code moves people between the buttons as the roster changes, in combat
-- too; a state driver shows the headers in a raid. Everything else that
-- touches them waits until combat ends.

local _, ns = ...
local host = ns.host
local L = host.L

local GROUPS, PER_GROUP = 8, 5
ns.RAID_GROUPS, ns.RAID_PER_GROUP = GROUPS, PER_GROUP

-- Shown in a raid only (the party frames show in a party that isn't one).
ns.RAID_VISIBILITY = "[group:raid] show; hide"
ns.ROLE_ORDER = "TANK,HEALER,DAMAGER,NONE"
local ALL_GROUPS = "1,2,3,4,5,6,7,8"

-- Growth: the header's point (where its first button sits) and the
-- direction the next go; corner is where each block is pinned in the
-- mover, so blocks line up from the side the frames grow from.
-- column is where the next block of a role-sort header goes (the
-- header's columnAnchorPoint): beside it for frames that line up down or
-- up, below it for frames that line up sideways, as RaidGrid places them.
local GROWTH = {
    down = { "TOP", 0, -1, corner = "TOPLEFT", column = "LEFT" },
    up = { "BOTTOM", 0, 1, corner = "BOTTOMLEFT", column = "LEFT" },
    right = { "LEFT", 1, 0, corner = "TOPLEFT", column = "TOP" },
    left = { "RIGHT", -1, 0, corner = "TOPRIGHT", column = "TOP" },
}

local anchor = CreateFrame("Frame", "FathomGroup_RaidAnchor", UIParent)
ns.raidAnchor = anchor
ns.raidHeaders = {}
local function initButton(_, name)
    local f = name and _G[name]
    if f then ns.NewButton(f, "raid") end
end
for i = 1, GROUPS do
    local h = CreateFrame("Frame", "FathomGroup_Raid" .. i, anchor, "SecureGroupHeaderTemplate")
    h:SetAttribute("template", "SecureUnitButtonTemplate")
    h:SetAttribute("templateType", "Button")
    h:SetAttribute("initialConfigFunction", ns.INIT)
    h.InitButton = initButton -- CallMethod target (our own frame)
    Fathom.ClickCast.AttachHeader(h) -- for Clique (the INIT snippet)
    ns.raidHeaders[i] = h
end

-- Make a header's buttons (out of combat): n of them, PER_GROUP by
-- default. Shown with everyone allowed in (raid, party or alone, you
-- included, no group filter), a starting index of 2 - n asks for n
-- whoever is there. The header only works while it can be seen: with the
-- whole UI hidden (Alt+Z) nothing is made, so a header counts as done only
-- once its last button exists, and the mover's OnShow tries again (out of
-- combat). The caller sets every attribute again afterwards.
local function spawned(h, n)
    return h:GetAttribute("child" .. (n or PER_GROUP)) ~= nil
end
local function spawn(h, n)
    n = n or PER_GROUP
    h:SetAttribute("groupFilter", nil)
    h:SetAttribute("groupBy", nil)
    h:SetAttribute("showRaid", true)
    h:SetAttribute("showParty", true)
    h:SetAttribute("showSolo", true)
    h:SetAttribute("showPlayer", true)
    h:SetAttribute("unitsPerColumn", PER_GROUP)
    h:SetAttribute("maxColumns", math.ceil(n / PER_GROUP))
    h:SetAttribute("startingIndex", 2 - n)
    h:Show()
    h:SetAttribute("startingIndex", 1)
    h:Hide()
end

-- The size of the whole grid and each block's offset in it, from the
-- settings (plain numbers). Returns width, height and a function giving
-- block i's x, y from the pinned corner.
function ns.RaidGrid(s)
    local g = GROWTH[s.growth] or GROWTH.down
    local w, h, gap, gg = s.width, s.height, s.spacing, s.groupSpacing
    local per = math.max(1, math.min(GROUPS, math.floor(s.groupsPerLine or GROUPS)))
    local lines = math.ceil(GROUPS / per)
    local vertical = g[2] == 0
    local blockW = vertical and w or (PER_GROUP * w + (PER_GROUP - 1) * gap)
    local blockH = vertical and (PER_GROUP * h + (PER_GROUP - 1) * gap) or h
    local width, height
    if vertical then -- groups side by side in rows; rows stack the way the frames grow
        width = per * blockW + (per - 1) * gg
        height = lines * blockH + (lines - 1) * gg
    else -- groups stacked in columns; columns go the way the frames grow
        width = lines * blockW + (lines - 1) * gg
        height = per * blockH + (per - 1) * gg
    end
    local function offset(i)
        local b = i - 1
        local along, line = b % per, math.floor(b / per)
        local x, y
        if vertical then
            x, y = along * (blockW + gg), line * (blockH + gg)
        else
            x, y = line * (blockW + gg), along * (blockH + gg)
        end
        -- Away from the pinned corner: right and down, or up, or left.
        if s.growth == "up" then return x, y end
        if s.growth == "left" then return 0 - x, 0 - y end -- (0 - v: never -0)
        return x, 0 - y
    end
    return width, height, offset, per
end

-- Which blocks header i shows: how many, the first one's number, and its
-- first place in the sorted list. By group, one each (block i); by role,
-- one header per line of per blocks, and none (0) past the last line.
function ns.RaidHeaderBlocks(s, i, per)
    if s.sortBy ~= "role" then return 1, i, 1 end
    local first = (i - 1) * per + 1
    if first > GROUPS then return 0, first, 1 end
    return math.min(per, GROUPS - first + 1), first, (first - 1) * PER_GROUP + 1
end

-- The headers' settings, size and place. Out of combat only.
local function configure()
    local s = host:GetDB().raid
    local g = GROWTH[s.growth] or GROWTH.down
    local w, h, gap = s.width, s.height, s.spacing
    local width, height, offset, per = ns.RaidGrid(s)
    anchor:SetSize(width, height)
    for _, b in ipairs(ns.kindButtons.raid) do b.frame:SetSize(w, h) end
    local byRole = s.sortBy == "role"
    local function attributes(hd, i, blocks, start)
        hd:SetAttribute("showRaid", true)
        hd:SetAttribute("showParty", false)
        hd:SetAttribute("showSolo", false)
        hd:SetAttribute("showPlayer", true) -- in a raid you are one of its members anyway
        hd:SetAttribute("sortMethod", "INDEX")
        if byRole then
            hd:SetAttribute("groupFilter", ALL_GROUPS)
            hd:SetAttribute("groupBy", "ASSIGNEDROLE")
            hd:SetAttribute("groupingOrder", ns.ROLE_ORDER)
        else
            hd:SetAttribute("groupFilter", tostring(i))
            hd:SetAttribute("groupBy", nil)
            hd:SetAttribute("groupingOrder", nil)
        end
        hd:SetAttribute("startingIndex", start)
        hd:SetAttribute("unitsPerColumn", PER_GROUP)
        hd:SetAttribute("maxColumns", math.max(1, blocks))
        hd:SetAttribute("columnAnchorPoint", g.column)
        hd:SetAttribute("columnSpacing", s.groupSpacing)
        hd:SetAttribute("point", g[1])
        hd:SetAttribute("xOffset", g[2] * gap)
        hd:SetAttribute("yOffset", g[3] * gap)
        hd:SetAttribute("buttonWidth", w)
        hd:SetAttribute("buttonHeight", h)
    end
    for i, hd in ipairs(ns.raidHeaders) do
        local blocks, block, start = ns.RaidHeaderBlocks(s, i, per)
        -- The header updates on each change while shown: hide it meanwhile.
        UnregisterStateDriver(hd, "visibility")
        hd:Hide()
        ns.ClearButtonPoints(hd) -- Group.lua: no old anchors kept
        attributes(hd, i, blocks, start)
        local used = s.enabled and blocks > 0
        -- Made only once Fathom's raid frames are on, as many as it shows.
        if used and not spawned(hd, blocks * PER_GROUP) then
            spawn(hd, blocks * PER_GROUP)
            attributes(hd, i, blocks, start)
        end
        if blocks == 0 then
            -- Not needed with this many groups a line: its buttons let go
            -- of their units (and their events) until it is used again.
            local c, b = 1, hd:GetAttribute("child1")
            while b do
                b:SetAttribute("unit", nil)
                c = c + 1
                b = hd:GetAttribute("child" .. c)
            end
        end
        hd:SetSize(w, h)
        hd:ClearAllPoints()
        local x, y = offset(math.min(block, GROUPS))
        hd:SetPoint(g.corner, anchor, g.corner, x, y)
        if used then RegisterStateDriver(hd, "visibility", ns.RAID_VISIBILITY) end
    end
end
ns.ConfigureRaid = configure

-- Buttons not made yet (the UI was hidden): try again once it shows.
anchor:HookScript("OnShow", function()
    local s = host:GetDB().raid
    if not s.enabled then return end
    local per = select(4, ns.RaidGrid(s))
    for i, hd in ipairs(ns.raidHeaders) do
        local blocks = ns.RaidHeaderBlocks(s, i, per)
        if blocks > 0 and not spawned(hd, blocks * PER_GROUP) then
            host:RunOutOfCombat(configure, "raid")
            return
        end
    end
end)

-- Where the raid frames go: top left by default (the wizard's Damage
-- layout), right of the party frames and clear of the game's raid tools
-- panel (top left, about 200 px wide when open), high enough that all
-- eight groups clear the game's player frame at a 768-tall UI (R4.10); low in the
-- middle for healers (the middle the Healer layout leaves to group
-- frames), just above the pet and stance bars; higher up at the top left
-- for tanks, out of the way of the fight.
ns.RAID_PRESETS = {
    Healer = { "BOTTOM", 0, 207 },
    Tank = { "TOPLEFT", 240, -24 },
}
host:AddMovable(anchor, "raid", { label = L["Raid frames"], point = "TOPLEFT", x = 240, y = -32, presets = ns.RAID_PRESETS })
