-- Shared by tests/chinwag.lua and tests/fettle/chat_settings.lua (R2.3):
-- measures where the rows of Chinwag's settings pages really sit, from
-- their anchors and sizes, without using the window's own sums.
--
--   local rows = dofile("tests/lib/chinwag_settings.lua")
--   rows.check(f, n, check)  -- page n: rows in order, gaps kept, inside the window

local M = {}

M.MIN_GAP = 4 -- rows closer than this have lost their gap
M.BOTTOM = 8 -- the least room left under the lowest row

-- The y offset (downward) of a frame's first anchor.
local function offset(w)
    local pt = w.points and w.points[1]
    return pt and -(pt[5] or 0) or 0
end

-- A note takes the taller of its text and its own height.
local function height(w, text)
    local h = tonumber(w:GetHeight()) or 0
    if text then
        local s = w.GetStringHeight and tonumber(w:GetStringHeight())
        if s then h = math.max(h, s) end
    end
    return h
end

-- { { top, bottom, name }, ... } top to bottom, relative to the page.
function M.rows(f, n)
    local out = {}
    if n == 1 then
        local chipsBottom = 0
        for _, chip in ipairs(f.tabChips) do
            if chip:IsShown() then chipsBottom = math.max(chipsBottom, offset(chip) + height(chip)) end
        end
        out[#out + 1] = { 0, chipsBottom, "the tab chips" }
        local nameTop = offset(f.nameBox)
        out[#out + 1] = { nameTop, nameTop + height(f.nameBox), "the name box" }
        local listTop = offset(f.scroll)
        local listBottom = listTop + height(f.scroll)
        out[#out + 1] = { listTop, listBottom, "the list" }
        local buttonsTop = listBottom + offset(f.newTab) -- anchored under the list
        out[#out + 1] = { buttonsTop, buttonsTop + height(f.newTab), "the New tab button" }
        return out
    end
    for i, item in ipairs(f.panels[n].items) do
        local w = item.widget
        if w:IsShown() then
            local top = offset(w)
            out[#out + 1] = { top, top + height(w, item.text), "row " .. i }
        end
    end
    return out
end

-- Every row below the one before it with a gap, the lowest one inside the
-- window with room under it. Returns the lowest row's bottom in the window.
function M.check(f, n, check, what)
    what = what or ("page " .. n)
    local rows = M.rows(f, n)
    for i = 2, #rows do
        local a, b = rows[i - 1], rows[i]
        check(b[1] >= a[2] + M.MIN_GAP, ("%s: %s starts below %s with a gap (%d after %d)"):format(what, b[3], a[3], b[1], a[2]))
    end
    local pageTop = offset(f.panels[n])
    local bottom = pageTop + rows[#rows][2]
    local room = f:GetHeight() - M.BOTTOM
    check(bottom <= room, ("%s: the lowest row ends inside the window (%d of %d)"):format(what, bottom, room))
    return bottom
end

-- The game's largest UI scale makes the 768-high screen 768 / 1.15 units.
M.SCREEN = 768 / 1.15

return M
