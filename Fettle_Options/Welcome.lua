-- Fettle_Options: the first-login prompt (logic in Fettle/Welcome.lua).
-- Lists the parts that change how the game behaves, all unticked; the
-- player ticks what they want. The round 2 wizard (2.12) replaces this.

local _, ns = ...
local F = Fettle
local Kit = ns.Kit

local window, rows = nil, {}
local chosen = {}   -- [module key] = switch this one on
local offered = {}

local function build()
    window = Kit.Window("FettleWelcomeWindow", F.NAME, 460, 220)
    window.rows = rows
    window.intro = Kit.Text(window, "body", 12.5, "text")
    window.intro:SetPoint("TOPLEFT", 16, -42)
    window.intro:SetPoint("RIGHT", -16, 0)
    window.intro:SetText("Welcome to " .. F.NAME .. ". These parts change how the game works, so they start off. Tick the ones you want for all your characters; you can change this any time with /fettle.")
    window.note = Kit.Text(window, "body", 11, "muted")
    window.note:SetPoint("BOTTOMLEFT", 16, 50)
    window.note:SetPoint("RIGHT", -16, 0)
    window.go = Kit.Button(window, "Switch on", function()
        local keys = {}
        for _, m in ipairs(offered) do
            if chosen[m.key] then keys[#keys + 1] = m.key end
        end
        local loaded, later, failed = F.Welcome.Apply(keys)
        local function titles(list)
            local out = {}
            for i, k in ipairs(list) do out[i] = F.Modules.byKey[k].title end
            return table.concat(out, ", ")
        end
        if #loaded > 0 then F.Print("switched on: " .. titles(loaded) .. ".") end
        if #later > 0 then F.Print("switched on after combat: " .. titles(later) .. ".") end
        for _, f in ipairs(failed) do
            F.Print(("couldn't switch on %s: %s."):format(F.Modules.byKey[f.key].title, tostring(f.reason)))
        end
        window:Hide()
    end, { primary = true })
    window.go:SetPoint("BOTTOMRIGHT", -12, 12)
    window.later = Kit.Button(window, "Not now", function() window:Hide() end,
        { tooltip = "Leave them off. /fettle welcome shows this again." })
    window.later:SetPoint("RIGHT", window.go, "LEFT", -8, 0)
    F.bus.On("THEME_CHANGED", function() Kit.Restyle() end)
end

function F.ShowWelcome(list)
    if not window then build() end
    window.note:SetText("Parts load straight away (after combat, if you're fighting).")
    offered = list
    for _, r in ipairs(rows) do r:Hide() end
    for i, m in ipairs(list) do
        chosen[m.key] = false
        local r = rows[i]
        if not r then
            local index = i -- rows are reused; read the key at click time
            r = Kit.Toggle(window, "", function()
                return rows[index] and chosen[rows[index].key] or false
            end, function(on) chosen[rows[index].key] = on end, 420)
            rows[i] = r
        end
        r.key = m.key
        r.label:SetText(m.title .. ": " .. m.optIn)
        r:ClearAllPoints()
        r:SetPoint("TOPLEFT", 16, -104 - (i - 1) * 26)
        r:Refresh()
        r:Show()
    end
    window:SetHeight(176 + #list * 26)
    window:Show()
end
