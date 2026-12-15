-- Huddle's settings defaults, shared by the Fathom module (Fathom_LFG) and
-- the standalone build. Huddle.lua also repairs bad saved values.

local _, ns = ...

local function defaultFilters()
    return {
        show = "all",
        minLevel = nil,
        maxLevel = nil,
        roles = {},
        moods = {},
        classes = {},
        activities = {},
        text = "",
        hideDelisted = true,
        nearDungeon = false,
    }
end
ns.DefaultFilters = defaultFilters

ns.DEFAULTS = {
    mode = "replace",
    sortKey = "age",
    sortDesc = false,
    categoryID = nil,
}

