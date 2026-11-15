-- Larder options window: /larder config. Plain frames only (no Settings
-- API), built on first open so it costs nothing until it is used.

local _, ns = ...

local WIDTH, PAD = 340, 14
local panel

local OPTIONS = {
    {
        label = "Keep the macros updated automatically",
        get = function(db) return db.enabled end,
        set = function(v) ns.SetOption("enabled", v) end,
    },
    {
        label = "While levelling, eat bonus-XP food first",
        get = function(db) return db.xpFood end,
        set = function(v) ns.SetOption("xpFood", v) end,
    },
    {
        label = "Allow any Well Fed food (raid buff food)",
        get = function(db) return db.buffFood end,
        set = function(v) ns.SetOption("buffFood", v) end,
    },
    {
        label = "In combat, use the potion before the healthstone / mana gem",
        get = function(db) return db.order == "potion" end,
        set = function(v) ns.SetOption("order", v and "potion" or "stone") end,
    },
    {
        label = "Create new macros for this character only",
        get = function(db) return db.perCharacter end,
        set = function(v) ns.SetOption("perCharacter", v) end,
    },
}

local function PickLine(key)
    local name = ns.MACRO_NAMES[key]
    local result = ns.GetState()
    local chosen = result and result[key] and result[key].chosen
    if not result then
        return name .. ": not scanned yet"
    elseif not chosen then
        return name .. ": not used on this character"
    end
    local combat = {}
    for i, id in ipairs(chosen.combat) do combat[i] = ns.ItemLabel(id) end
    return ("%s\n  resting: %s\n  combat: %s"):format(name, ns.ItemLabel(chosen.rest),
        #combat > 0 and table.concat(combat, " then ") or "none")
end

local function Refresh()
    if not panel or not panel:IsShown() then return end
    local db = ns.GetDB()
    for i, opt in ipairs(OPTIONS) do
        panel.checks[i]:SetChecked(opt.get(db) and true or false)
    end
    local _, pending = ns.GetState()
    panel.hp:SetText(PickLine("hp"))
    panel.mp:SetText(PickLine("mp"))
    panel.note:SetText(pending and "Update waiting for combat to end (or the macro window to close)." or "")
end
ns.OnUpdated = Refresh

local function Build()
    local f = CreateFrame("Frame", "LarderConfigFrame", UIParent, "BasicFrameTemplateWithInset")
    f:SetSize(WIDTH, 380)
    f:SetPoint("CENTER")
    f:SetFrameStrata("DIALOG")
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    f:SetScript("OnShow", Refresh)
    f:Hide()
    -- Esc closes it.
    table.insert(UISpecialFrames, "LarderConfigFrame")

    -- BasicFrameTemplateWithInset provides TitleText; fall back just in case.
    local title = f.TitleText
    if not title then
        title = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        title:SetPoint("TOP", f, "TOP", 0, -5)
    end
    title:SetText("Larder")

    f.checks = {}
    local y = -32
    for i, opt in ipairs(OPTIONS) do
        local cb = CreateFrame("CheckButton", nil, f, "UICheckButtonTemplate")
        cb:SetSize(24, 24)
        cb:SetPoint("TOPLEFT", f, "TOPLEFT", PAD, y)
        cb:SetScript("OnClick", function(self)
            opt.set(self:GetChecked() and true or false)
            Refresh()
        end)
        -- Use the template's own label (.Text on modern clients, .text on
        -- older ones) so clicking the text toggles the box too.
        local label = cb.Text or cb.text
        if not label then
            label = cb:CreateFontString(nil, "OVERLAY")
        end
        label:SetFontObject("GameFontHighlightSmall")
        label:ClearAllPoints()
        label:SetPoint("LEFT", cb, "RIGHT", 2, 0)
        label:SetWidth(WIDTH - PAD * 2 - 30)
        label:SetJustifyH("LEFT")
        label:SetText(opt.label)
        cb:SetHitRectInsets(0, -(WIDTH - PAD * 2 - 30), 0, 0)
        f.checks[i] = cb
        y = y - 26
    end

    local header = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    header:SetPoint("TOPLEFT", f, "TOPLEFT", PAD, y - 8)
    header:SetText("Currently using")

    local function Line(anchor, offset)
        local fs = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        fs:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, offset)
        fs:SetWidth(WIDTH - PAD * 2)
        fs:SetJustifyH("LEFT")
        return fs
    end
    f.hp = Line(header, -6)
    f.mp = Line(f.hp, -8)
    f.note = Line(f.mp, -8)
    f.note:SetTextColor(1, 0.82, 0)

    local rebuild = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    rebuild:SetSize(110, 22)
    rebuild:SetPoint("BOTTOM", f, "BOTTOM", 0, 12)
    rebuild:SetText("Rebuild now")
    rebuild:SetScript("OnClick", function()
        if not ns.GetDB().enabled then
            ns.Print("automatic updates are off; tick the first box to turn them on.")
            return
        end
        ns.Update()
        local _, pending = ns.GetState()
        if pending then
            ns.Print("in combat or macro window open; will rebuild afterwards.")
        end
        Refresh()
    end)
    f.rebuild = rebuild

    return f
end

function ns.ToggleConfig()
    panel = panel or Build()
    if panel:IsShown() then
        panel:Hide()
    else
        panel:Show()
    end
end

ns.GetConfigFrame = function() return panel end
