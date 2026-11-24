-- Fettle_Group: the raid frames (roadmap 3.2), for 1 to 40 players.
--
-- Eight SecureGroupHeaderTemplate headers of up to five buttons each
-- (DESIGN.md, "Group frames"), placed as a grid of blocks inside one
-- Edit Mode mover. The same eight blocks serve both sortings:
--   by group  header i shows raid group i (groupFilter "i"), in raid order
--   by role   every header lists the whole raid sorted tanks, healers,
--             damage (groupBy ASSIGNEDROLE) and shows its own five of that
--             list (startingIndex 1, 6, 11, ... 36)
-- So the layout (groups per line, growth, spacing) is the same for both,
-- and exactly 40 buttons exist, all made out of combat before they are
-- needed. The game's secure code moves people between the buttons as the
-- roster changes, in combat too; a state driver shows the headers in a
-- raid. Everything else that touches them waits until combat ends.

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
local GROWTH = {
    down = { "TOP", 0, -1, corner = "TOPLEFT" },
    up = { "BOTTOM", 0, 1, corner = "BOTTOMLEFT" },
    right = { "LEFT", 1, 0, corner = "TOPLEFT" },
    left = { "RIGHT", -1, 0, corner = "TOPRIGHT" },
}

local anchor = CreateFrame("Frame", "FettleGroup_RaidAnchor", UIParent)
ns.raidAnchor = anchor
ns.raidHeaders = {}
local function initButton(_, name)
    local f = name and _G[name]
    if f then ns.NewButton(f, "raid") end
end
for i = 1, GROUPS do
    local h = CreateFrame("Frame", "FettleGroup_Raid" .. i, anchor, "SecureGroupHeaderTemplate")
    h:SetAttribute("template", "SecureUnitButtonTemplate")
    h:SetAttribute("templateType", "Button")
    h:SetAttribute("initialConfigFunction", ns.INIT)
    h.InitButton = initButton -- CallMethod target (our own frame)
    Fettle.ClickCast.AttachHeader(h) -- for Clique (the INIT snippet)
    ns.raidHeaders[i] = h
end

-- Make a header's five buttons (out of combat, once): shown with everyone
-- allowed in (raid, party or alone, you included, no group filter), a
-- starting index of -3 asks for five whoever is there. The header only
-- works while it can be seen: with the whole UI hidden (Alt+Z) nothing is
-- made, so a header counts as done only once its fifth button exists, and
-- the mover's OnShow tries again (out of combat).
local function spawned(h)
    return h:GetAttribute("child" .. PER_GROUP) ~= nil
end
local function spawn(h)
    h:SetAttribute("groupFilter", nil)
    h:SetAttribute("showRaid", true)
    h:SetAttribute("showParty", true)
    h:SetAttribute("showSolo", true)
    h:SetAttribute("showPlayer", true)
    h:SetAttribute("startingIndex", 2 - PER_GROUP)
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
    return width, height, offset
end

-- The headers' settings, size and place. Out of combat only.
local function configure()
    local s = host:GetDB().raid
    local g = GROWTH[s.growth] or GROWTH.down
    local w, h, gap = s.width, s.height, s.spacing
    local width, height, offset = ns.RaidGrid(s)
    anchor:SetSize(width, height)
    for _, b in ipairs(ns.kindButtons.raid) do b.frame:SetSize(w, h) end
    local byRole = s.sortBy == "role"
    local function attributes(hd, i)
        hd:SetAttribute("showRaid", true)
        hd:SetAttribute("showParty", false)
        hd:SetAttribute("showSolo", false)
        hd:SetAttribute("showPlayer", true) -- in a raid you are one of its members anyway
        hd:SetAttribute("sortMethod", "INDEX")
        if byRole then
            hd:SetAttribute("groupFilter", ALL_GROUPS)
            hd:SetAttribute("groupBy", "ASSIGNEDROLE")
            hd:SetAttribute("groupingOrder", ns.ROLE_ORDER)
            hd:SetAttribute("startingIndex", (i - 1) * PER_GROUP + 1)
        else
            hd:SetAttribute("groupFilter", tostring(i))
            hd:SetAttribute("groupBy", nil)
            hd:SetAttribute("groupingOrder", nil)
            hd:SetAttribute("startingIndex", 1)
        end
        hd:SetAttribute("unitsPerColumn", PER_GROUP)
        hd:SetAttribute("maxColumns", 1)
        hd:SetAttribute("point", g[1])
        hd:SetAttribute("xOffset", g[2] * gap)
        hd:SetAttribute("yOffset", g[3] * gap)
        hd:SetAttribute("buttonWidth", w)
        hd:SetAttribute("buttonHeight", h)
    end
    for i, hd in ipairs(ns.raidHeaders) do
        -- The header updates on each change while shown: hide it meanwhile.
        UnregisterStateDriver(hd, "visibility")
        hd:Hide()
        ns.ClearButtonPoints(hd) -- Group.lua: no old anchors kept
        attributes(hd, i)
        -- Made only once Fettle's raid frames are on.
        if s.enabled and not spawned(hd) then
            spawn(hd)
            attributes(hd, i)
        end
        hd:SetSize(w, h)
        hd:ClearAllPoints()
        local x, y = offset(i)
        hd:SetPoint(g.corner, anchor, g.corner, x, y)
        if s.enabled then RegisterStateDriver(hd, "visibility", ns.RAID_VISIBILITY) end
    end
end
ns.ConfigureRaid = configure

-- Buttons not made yet (the UI was hidden): try again once it shows.
anchor:HookScript("OnShow", function()
    if not host:GetDB().raid.enabled then return end
    for _, hd in ipairs(ns.raidHeaders) do
        if not spawned(hd) then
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
