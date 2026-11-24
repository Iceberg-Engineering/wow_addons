-- Fathom_Options: the takeover prompt. Asks whether Fathom should take over
-- from standalone Chinwag, Huddle or Larder (the logic is in Fathom/Takeover.lua).
-- The first-run wizard (Wizard.lua) has the same choice as its last page.

local F = Fathom
local Kit = Fathom.Kit

local window, rows = nil, {}
local chosen = {}   -- [module key] = take over this one
local offered = {}


local function selected()
    local out = {}
    for _, m in ipairs(offered) do
        if chosen[m.key] then out[#out + 1] = m end
    end
    return out
end

local function build()
    window = Kit.Window("FathomTakeoverWindow", F.NAME, 440, 220)
    window.intro = Kit.Text(window, "body", 12.5, "text")
    window.intro:SetPoint("TOPLEFT", 16, -42)
    window.intro:SetWidth(408) -- wraps; the rows go under it
    window.intro:SetText(F.NAME .. " has these built in. Move your settings into " .. F.NAME
        .. " and switch the separate addon off for this character? Your other characters keep it until you say yes there too.")
    window.note = Kit.Text(window, "body", 11, "muted")
    window.note:SetWidth(408)
    window.go = Kit.Button(window, "Move and reload", function()
        local list = selected()
        if #list == 0 then window:Hide() return end
        if InCombatLockdown() then
            window.note:SetText("Can't do this in combat. Try again when combat ends.")
            return
        end
        if F.Takeover.Run(list) > 0 then ReloadUI() end
        window:Hide()
    end, { primary = true })
    window.go:SetPoint("BOTTOMRIGHT", -12, 12)
    window.note:SetPoint("BOTTOMLEFT", 16, 12 + window.go:GetHeight() + 14)
    window.keep = Kit.Button(window, "Keep them", function()
        F.Takeover.Decline(offered)
        F.Print("keeping your separate addons. /fathom takeover asks again.")
        window:Hide()
    end, { tooltip = "Don't ask again on this character." })
    window.keep:SetPoint("RIGHT", window.go, "LEFT", -8, 0)
    window.later = Kit.Button(window, "Not now", function() window:Hide() end,
        { tooltip = "Ask again after the next reload or login." })
    window.later:SetPoint("RIGHT", window.keep, "LEFT", -8, 0)
end

function F.ShowTakeover(list)
    if not window then build() end
    window.note:SetText("Takes effect after a reload. /fathom takeover asks again.")
    offered = list
    -- The first row under the intro, however many lines it wraps to.
    local top = math.max(104, 42 + math.ceil(window.intro:GetStringHeight() or 42) + 14)
    local step = Kit.px(26)
    window.rowTop, window.rowStep = top, step -- (tests)
    for _, r in ipairs(rows) do r:Hide() end
    for i, m in ipairs(list) do
        chosen[m.key] = true
        local r = rows[i]
        if not r then
            local index = i -- rows are reused; read the key at click time
            r = Kit.Toggle(window, "", function()
                return rows[index] and chosen[rows[index].key] or false
            end, function(on) chosen[rows[index].key] = on end, 400)
            rows[i] = r
        end
        r.key = m.key
        r.label:SetText(m.title)
        r:ClearAllPoints()
        r:SetPoint("TOPLEFT", 16, -top - (i - 1) * step)
        r:Refresh()
        r:Show()
    end
    -- As tall as what it holds: the intro, the rows, the note and the buttons.
    local noteH = math.ceil(window.note:GetStringHeight() or 14)
    -- (72 under the rows at 100%, as before.)
    window:SetHeight(top + #list * step + math.max(72, 8 + noteH + 14 + window.go:GetHeight() + 12))
    window:Show()
end
