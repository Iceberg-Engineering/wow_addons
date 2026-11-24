-- Fettle_Options: the small prompt for parts no welcome offered yet (logic
-- in Fettle/Welcome.lua): a part a standalone covered on the first
-- character, say. Lists them unticked; the player ticks what they want.
-- The first login gets the wizard (Wizard.lua) instead.


local F = Fettle
local Kit = Fettle.Kit

local window, rows = nil, {}
local chosen = {}   -- [module key] = switch this one on
local offered = {}

local function build()
    window = Kit.Window("FettleWelcomeWindow", F.NAME, 460, 220)
    window.rows = rows
    window.intro = Kit.Text(window, "body", 12.5, "text")
    window.intro:SetPoint("TOPLEFT", 16, -42)
    window.intro:SetWidth(428) -- wraps; the rows go under it
    window.intro:SetText("Welcome to " .. F.NAME .. ". These parts change how the game works, so they start off. Tick the ones you want for all your characters; you can change this any time with /fettle.")
    window.note = Kit.Text(window, "body", 11, "muted")
    window.note:SetWidth(428)
    -- The rows scroll when they would make the window taller than the
    -- screen (11 parts at 130% text are about 1170 px).
    window.scroll, window.list = Kit.Scroll(window)
    window.list:SetWidth(460 - 8)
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
    window.note:SetPoint("BOTTOMLEFT", 16, 12 + window.go:GetHeight() + 14)
    window.later = Kit.Button(window, "Not now", function() window:Hide() end,
        { tooltip = "Leave them off. /fettle welcome shows this again." })
    window.later:SetPoint("RIGHT", window.go, "LEFT", -8, 0)
end

function F.ShowWelcome(parts)
    if not window then build() end
    window.note:SetText("Parts load straight away (after combat, if you're fighting).")
    offered = parts
    -- The first row under the intro, however many lines it wraps to.
    local top = math.max(104, 42 + math.ceil(window.intro:GetStringHeight() or 42) + 14)
    window.rowTop = top -- (tests)
    -- Each row as the wizard's: the part's name on its switch, what it
    -- changes in a muted note under it, the next row under the note
    -- (UX R4-U10: the texts wrap to two or three lines).
    local y = 0
    for _, r in ipairs(rows) do
        r:Hide()
        r.note:Hide()
    end
    local list = window.list
    for i, m in ipairs(parts) do
        chosen[m.key] = false
        local r = rows[i]
        if not r then
            local index = i -- rows are reused; read the key at click time
            r = Kit.Toggle(list, "", function()
                return rows[index] and chosen[rows[index].key] or false
            end, function(on) chosen[rows[index].key] = on end, 420)
            -- The same size as the General page's sentences (Kit.Render text).
            r.note = Kit.Text(list, "body", 12, "muted")
            r.note:SetPoint("TOPLEFT", r, "BOTTOMLEFT", 38, 0)
            r.note:SetWidth(428 - 38)
            r.note:SetJustifyH("LEFT")
            rows[i] = r
        end
        r.key = m.key
        r.label:SetText(m.title)
        r.note:SetText(F.Modules.Describe(m))
        r:ClearAllPoints()
        r:SetPoint("TOPLEFT", 16, -y)
        r:Refresh()
        r:Show()
        r.note:Show()
        y = y + r:GetHeight() + math.ceil(r.note:GetStringHeight() or 14) + 10
    end
    -- Under the rows: the note and the buttons (72 at 100%, as before).
    local noteH = math.ceil(window.note:GetStringHeight() or 14)
    local under = math.max(72, 8 + noteH + 14 + window.go:GetHeight() + 12)
    -- At most the screen's height less 80 px, in the window's own units.
    local screen = UIParent:GetHeight() or 0
    if screen <= 0 then screen = 768 end
    local room = math.floor(screen / (Kit.windowScale() or 1)) - 80
    local view = math.max(60, math.min(y, room - top - under))
    list:SetHeight(math.max(1, y))
    window.scroll:ClearAllPoints()
    window.scroll:SetPoint("TOPLEFT", 0, -top)
    window.scroll:SetSize(460 - 8, view)
    window.scroll:Update()
    window.listHeight, window.view = y, view -- (tests)
    window:SetHeight(top + view + under)
    window:Show()
end
