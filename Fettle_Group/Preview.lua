-- Fettle_Group: the raid frames' preview (R3.6, review finding R3UX-11).
--
-- Width, height, groups per line, growth and spacing for 40 frames can't
-- be judged alone. The preview shows 40 placeholder buttons where the raid
-- frames go, laid out as a full raid would be: eight blocks of five from
-- ns.RaidGrid, each placeholder where the header would put its button.
--
-- It never touches the secure headers. The placeholders are plain frames
-- of Fettle's, inside one plain frame over the raid mover (so Edit Mode
-- moves and scales them with it); none is protected, takes the mouse or
-- calls anything protected. Built the first time the preview turns on, out
-- of combat only, and kept (hidden) after. No OnUpdate: it is drawn when
-- it turns on and again when a setting or the theme changes. While it is
-- on, one events frame listens for combat and roster changes: it turns off
-- when combat starts (so it never stands in a fight) and when you join a
-- raid (the real frames show). It is never saved: every session starts
-- without it.

local _, ns = ...
local host = ns.host
local L = host.L
local UnitBars = Fettle.UnitBars

local Preview = { on = false }
ns.Preview = Preview

local GROUPS, PER_GROUP = ns.RAID_GROUPS, ns.RAID_PER_GROUP
local PAD = 1
-- Each placeholder's class (for "Health in class colours") and how full
-- its health bar is, so the colours and fills read as a raid's.
local CLASSES = { "WARRIOR", "PRIEST", "MAGE", "DRUID", "PALADIN", "ROGUE", "HUNTER", "SHAMAN", "WARLOCK", "MONK",
    "DEATHKNIGHT", "DEMONHUNTER", "EVOKER" }
local FILL = { 1, 0.8, 0.55, 0.9, 0.35, 1, 0.7 }
-- Where the first button of a block sits and the way the next ones go
-- (Raid.lua's GROWTH: corner, x and y direction).
local GROWTH = {
    down = { "TOPLEFT", 0, -1 },
    up = { "BOTTOMLEFT", 0, 1 },
    right = { "TOPLEFT", 1, 0 },
    left = { "TOPRIGHT", -1, 0 },
}

local frame, title, events
local buttons = {}
Preview.buttons = buttons
-- The raid buttons' bar heights (Button:PowerHeight, :HealthHeight), from
-- the raid settings.
local shape = setmetatable({ kind = "raid" }, ns.Button)

-- The settings window's toggle, when it has been drawn (its entry's
-- refresh), so it shows "off" when combat turned the preview off.
local toggle
function Preview.SetToggle(w) toggle = w end
local function redrawToggle()
    if toggle and toggle.Refresh then toggle:Refresh() end
end

local function build()
    frame = CreateFrame("Frame", "FettleGroup_RaidPreview", ns.raidAnchor)
    frame:SetAllPoints(ns.raidAnchor)
    -- Under the party frames (MEDIUM), which may sit in the same place
    -- (the Healer layout puts both low in the middle).
    frame:SetFrameStrata("LOW")
    frame:Hide()
    title = frame:CreateFontString(nil, "OVERLAY")
    title:SetPoint("BOTTOMLEFT", frame, "TOPLEFT", 0, 4)
    title:SetText(L["Raid frames preview: placeholders, not real players"])
    for i = 1, GROUPS * PER_GROUP do
        local b = CreateFrame("Frame", nil, frame)
        b.bg = b:CreateTexture(nil, "BACKGROUND")
        b.bg:SetTexture(UnitBars.WHITE)
        b.bg:SetAllPoints()
        b.health = UnitBars.NewBar(b)
        b.health:SetMinMaxValues(0, 1)
        b.health:SetValue(FILL[(i - 1) % #FILL + 1])
        b.power = UnitBars.NewBar(b)
        b.power:SetMinMaxValues(0, 1)
        b.power:SetValue(0.6)
        -- The name over the bars (child frames draw over their parent's
        -- own text), as on the real buttons.
        local over = CreateFrame("Frame", nil, b)
        over:SetAllPoints()
        over:SetFrameLevel(b.health:GetFrameLevel() + 2)
        b.name = over:CreateFontString(nil, "OVERLAY")
        b.name:SetJustifyH("LEFT")
        b.name:SetWordWrap(false)
        b.class = CLASSES[(i - 1) % #CLASSES + 1]
        buttons[i] = b
    end
    events = CreateFrame("Frame")
    Preview.events = events
    events:SetScript("OnEvent", function(_, event)
        if event == "PLAYER_REGEN_DISABLED" or IsInRaid() then Preview.Set(false) end
    end)
end

-- Place and draw every placeholder from the raid settings.
local function draw()
    local db = host:GetDB()
    local s = db.raid
    local w, h, gap = s.width, s.height, s.spacing
    local _, _, offset = ns.RaidGrid(s)
    local g = GROWTH[s.growth] or GROWTH.down
    local powerH, healthH = shape:PowerHeight(), shape:HealthHeight()
    local max = math.max(6, math.floor((healthH - 4) / 2)) -- as Button:Style
    host:SetFont(title, "bodyBold", 11, "OUTLINE")
    title:SetTextColor(host:Color("text"))
    for i, b in ipairs(buttons) do
        local block, n = math.floor((i - 1) / PER_GROUP) + 1, (i - 1) % PER_GROUP
        local x, y = offset(block)
        b:SetSize(w, h)
        b:ClearAllPoints()
        b:SetPoint(g[1], frame, g[1], x + g[2] * n * (w + gap), y + g[3] * n * (h + gap))
        b.bg:SetVertexColor(host:Color("line"))
        b.health:ClearAllPoints()
        b.health:SetPoint("TOPLEFT", PAD, -PAD)
        b.health:SetPoint("TOPRIGHT", -PAD, -PAD)
        b.health:SetHeight(healthH)
        b.health.bg:SetVertexColor(host:Color("surface"))
        local c = db.classColours and RAID_CLASS_COLORS and RAID_CLASS_COLORS[b.class]
        if c then
            b.health:SetStatusBarColor(c.r, c.g, c.b)
        else
            b.health:SetStatusBarColor(host:Color("health"))
        end
        b.power:ClearAllPoints()
        b.power:SetPoint("BOTTOMLEFT", PAD, PAD)
        b.power:SetPoint("BOTTOMRIGHT", -PAD, PAD)
        b.power:SetHeight(math.max(1, powerH))
        b.power:SetShown(powerH > 0)
        b.power.bg:SetVertexColor(host:Color("surface"))
        b.power:SetStatusBarColor(host:Color("mana"))
        b.name:ClearAllPoints()
        b.name:SetPoint("TOPLEFT", b.health, "TOPLEFT", 3, -2)
        b.name:SetPoint("RIGHT", b.health, "RIGHT", -3, 0)
        host:SetFont(b.name, "bodyBold", 10, "OUTLINE", max)
        b.name:SetTextColor(host:Color("text"))
        b.name:SetText(ns.Shorten(L["Player %d"]:format(i), s.nameLength))
        b.name:SetShown(s.showName)
    end
end

-- Turn the preview on or off. Turning it on needs Fettle's raid frames,
-- no combat and no raid (it says why); returns whether it is now as asked.
function Preview.Set(on)
    on = on and true or false
    if on == Preview.on then return true end
    if on then
        if InCombatLockdown() then
            host:Print(L["The raid frames preview can't start in combat. Try again once the fight is over."])
            return false
        end
        if IsInRaid() then
            host:Print(L["The raid frames preview is for outside a raid: in one, your real raid frames show."])
            return false
        end
        if not host:GetDB().raid.enabled then return false end
        if not frame then build() end
        Preview.on = true
        draw()
        frame:Show()
        events:RegisterEvent("PLAYER_REGEN_DISABLED")
        events:RegisterEvent("GROUP_ROSTER_UPDATE")
    else
        Preview.on = false
        frame:Hide()
        events:UnregisterAllEvents()
    end
    redrawToggle()
    return true
end

function Preview.IsOn() return Preview.on end

-- A setting, the profile or the theme changed: drawn again while on; off
-- once Fettle's raid frames are.
function Preview.Refresh()
    if not Preview.on then return end
    if not host:GetDB().raid.enabled then return Preview.Set(false) end
    draw()
end
