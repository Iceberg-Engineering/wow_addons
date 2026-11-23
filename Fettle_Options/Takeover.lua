-- Fettle_Options: the takeover prompt. Asks whether Fettle should take over
-- from standalone Huddle or Larder (the logic is in Fettle/Takeover.lua).
-- The full first-run wizard (round 2) reuses this as its last page.

local _, ns = ...
local F = Fettle
local Kit = ns.Kit

local window, rows = nil, {}
local chosen = {}   -- [module key] = take over this one
local offered = {}

local WORDS = {
    LFG = "Huddle (group finder)",
    Larder = "Larder (food and potion macros)",
}

local function selected()
    local out = {}
    for _, m in ipairs(offered) do
        if chosen[m.key] then out[#out + 1] = m end
    end
    return out
end

local function build()
    window = Kit.Window("FettleTakeoverWindow", F.NAME, 440, 220)
    window.intro = Kit.Text(window, "body", 12.5, "text")
    window.intro:SetPoint("TOPLEFT", 16, -42)
    window.intro:SetPoint("RIGHT", -16, 0)
    window.intro:SetText(F.NAME .. " has these built in. Move your settings into " .. F.NAME
        .. " and switch the separate addon off for this character? Your other characters keep it until you say yes there too.")
    window.note = Kit.Text(window, "body", 11, "muted")
    window.note:SetPoint("BOTTOMLEFT", 16, 50)
    window.note:SetPoint("RIGHT", -16, 0)
    window.go = Kit.Button(window, "Move and reload", function()
        local list = selected()
        if #list == 0 then window:Hide() return end
        if InCombatLockdown() then
            window.note:SetText("Not in combat. Try again when combat ends.")
            return
        end
        if F.Takeover.Run(list) > 0 then ReloadUI() end
        window:Hide()
    end, { primary = true })
    window.go:SetPoint("BOTTOMRIGHT", -12, 12)
    window.keep = Kit.Button(window, "Keep them", function()
        F.Takeover.Decline(offered)
        F.Print("keeping your separate addons. /fettle takeover asks again.")
        window:Hide()
    end, { tooltip = "Don't ask again on this character." })
    window.keep:SetPoint("RIGHT", window.go, "LEFT", -8, 0)
    window.later = Kit.Button(window, "Not now", function() window:Hide() end,
        { tooltip = "Ask again after the next reload or login." })
    window.later:SetPoint("RIGHT", window.keep, "LEFT", -8, 0)
    F.bus.On("THEME_CHANGED", function() Kit.Restyle() end)
end

function F.ShowTakeover(list)
    if not window then build() end
    window.note:SetText("Takes effect after a reload. /fettle takeover asks again.")
    offered = list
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
        r.label:SetText(WORDS[m.key] or m.standalone)
        r:ClearAllPoints()
        r:SetPoint("TOPLEFT", 16, -104 - (i - 1) * 26)
        r:Refresh()
        r:Show()
    end
    window:SetHeight(176 + #list * 26)
    window:Show()
end
