-- Fathom_Group: buffs, debuffs and the dispel highlight on Fathom's party
-- and raid buttons (roadmap 3.4). Built on the core's Fathom.AuraRow, as
-- the target and focus rows are (2.14): the game's own aura container
-- (Blizzard_AuraContainer, CustomAuraContainerTemplate), which the game's
-- secure code fills from UNIT_AURA, in combat too. This file only
-- configures it; it never calls an aura API (addon code can't read auras
-- in combat on Forever). Plan: AURAS-PLAN.md, "PR 2: 3.4"; design:
-- DESIGN.md, "Party and raid auras".
--
-- Two containers on each button, each the button's child (hidden with it,
-- it does nothing):
--   buffs    your buffs on them, as the game's raid frames pick them: the
--            ProcessAura policy with HELPFUL|PLAYER and the Buff class
--            (AuraUtil.ShouldDisplayBuff: the spell's custom visibility
--            data when it has some (in or out of combat, as first read);
--            else cast by you or your pet, one you can cast on others, not
--            a self buff), so heals over time, shields and long buffs like
--            Fortitude; soonest to end first,
--            so heals over time and shields lead. At the health bar's top
--            right, growing left. Not RAID_IN_COMBAT: on Forever's spells
--            that flag is missing, and the row stayed empty (in game,
--            2026-11-25).
--   debuffs  with the ProcessAura policy (the game's raid frames' rules):
--            "debuffs" (HARMFUL classed Debuff: boss, role, priority and
--            should-show debuffs, in the game's raid-frame order), then
--            "dispel" (debuffs you can dispel, HARMFUL|RAID, or anyone in
--            your group can, HARMFUL|RAID_PLAYER_DISPELLABLE, edged in
--            their dispel colour), at the bottom left, growing right and
--            wrapping upwards inside the frame; and the "highlight" slot:
--            one button over the whole frame, its edges in the dispel
--            colour while such a debuff is up.
-- Only what is wanted is made: a container once one of its rows (or the
-- highlight) is on and the kind's frames are Fathom's (raid buttons: only
-- once you are in a raid, then all 40, RaidReady), a row's 10 buttons once
-- that row is first on (AuraRow), all out of combat. Switched off
-- later, rows and containers are disabled and hidden.
--
-- The header doesn't move the container when it moves a member between
-- buttons: nothing in the container reads the button's "unit" attribute.
-- So Button:SetUnit hands each container the button's unit (Follow), and
-- Button:Update asks for a full rebuild when the person behind the token
-- changed (Update): the game's SetUnit does nothing for the same token.
-- Both are the container's own inbound calls, fine in combat.

local _, ns = ...
local host = ns.host
local AuraRow = Fathom.AuraRow
local L = host.L

local Auras = {}
ns.Auras = Auras

local INSET = 2   -- from the health bar's corners
local SPACING = 1 -- between icons (the frames are small)
local BUFFS = "HELPFUL|PLAYER"
-- dispelBy -> the filter for the dispel row and the highlight: what you
-- can dispel, or anyone in the group.
local DISPEL = { me = "HARMFUL|RAID", anyone = "HARMFUL|RAID_PLAYER_DISPELLABLE" }
Auras.DISPEL = DISPEL

-- [button] = { buffs = handle, debuffs = handle }: false while being
-- made, or when making it failed (never tried twice).
local handles = {}
Auras.handles = handles

local function settings(kind) return host:GetDB()[kind] end

-- Which containers a kind wants: its frames Fathom's, and a row on.
local function wants(kind, which)
    local s = settings(kind)
    if s.enabled ~= true then return false end
    local a = s.auras
    if which == "buffs" then return a.buffs == true end
    return a.debuffs == true or a.dispel == true or a.highlight == true
end
Auras.Wants = wants

-- What a button needs from the theme: no time left (the game's raid frames
-- hide it too). With "Show tooltips on icons" (tooltips: on for party, off
-- for raid frames by default) the icons take the pointer and show the
-- aura's tooltip on hover (not in combat on raid frames); off, they take
-- no pointer at all, so it stays on the unit button under them (@mouseover
-- macros, hover-casting). Clicks always pass through. A change is a
-- restyle: it reaches the icons only while the game lets addon code touch
-- them (out of combat, auras not secret), and waits until then.
local function look(kind)
    return AuraRow.Look({ time = false, tooltipInCombat = kind ~= "raid",
        motion = settings(kind).auras.tooltips == true })
end

local function dispelFilter(a) return DISPEL[a.dispelBy] or DISPEL.me end

-- Icon sizes: the debuffs' from the setting, buffs about 85% of it (party
-- 20 and 17, raid 14 and 12).
local function sizes(a)
    local size = tonumber(a.size) or 20
    return size, math.max(8, math.floor(size * 0.85 + 0.5))
end
Auras.Sizes = sizes

-- A ProcessAura class (AuraUtil.AuraUpdateChangedType.Buff, .Debuff or .Dispel);
-- nil where the client has no such enum.
local function class(name)
    local u = _G.AuraUtil
    local t = u and u.AuraUpdateChangedType
    return t and t[name]
end

-- The rows' candidate filters. The policy classes a debuff you can dispel
-- as Dispel, any other it shows as Debuff, and drops the rest (None). The
-- game's raid frames list both classes in their debuffs. So:
--   dispel row on, by you: it takes the Dispel class, and the debuffs row
--     the Debuff class only: each debuff in one row, none dropped (past
--     the dispel row's count, the extra ones you can dispel don't show)
--   otherwise: the debuffs row takes both (no filter); with "anyone" the
--     dispel row is unfiltered too, so a debuff you can dispel shows in
--     both rows (RAID_PLAYER_DISPELLABLE has no class of its own)
local function candidates(a)
    if a.dispel == true and a.dispelBy ~= "anyone" then
        local debuff, dispel = class("Debuff"), class("Dispel")
        if debuff and dispel then
            return { processedAuraType = debuff }, { processedAuraType = dispel }
        end
    end
    return nil, nil
end
Auras.Candidates = candidates

-- The two containers' specs from the settings (fresh copies each time).
function Auras.Spec(b, which)
    local s = settings(b.kind)
    local a = s.auras
    local size, small = sizes(a)
    if which == "buffs" then
        local buff = class("Buff")
        return {
            unit = b.unit or "none",
            point = { "TOPRIGHT", b.health, "TOPRIGHT", -INSET, -INSET },
            growth = { h = "LEFT", v = "DOWN" },
            width = s.width - 2 * (INSET + 1),
            spacing = SPACING,
            processAura = true, -- drops what ProcessAura classes None
            groups = {
                { key = "buffs", filter = BUFFS, kind = "helpful", max = a.buffCount, size = small,
                    sort = "Expiration", candidateFilters = buff and { processedAuraType = buff } or nil,
                    enabled = a.buffs == true },
            },
        }
    end
    local forDebuffs, forDispel = candidates(a)
    return {
        unit = b.unit or "none",
        point = { "BOTTOMLEFT", b.health, "BOTTOMLEFT", INSET, INSET },
        growth = { h = "RIGHT", v = "UP" },
        width = s.width - 2 * (INSET + 1),
        spacing = SPACING,
        processAura = true,
        groups = {
            { key = "debuffs", filter = "HARMFUL", kind = "harmful", max = a.debuffCount, size = size,
                sort = "UnitFrameDebuff", candidateFilters = forDebuffs, enabled = a.debuffs == true },
            { key = "dispel", filter = dispelFilter(a), kind = "harmful", max = a.dispelCount, size = size,
                sort = "UnitFrameDebuff", candidateFilters = forDispel, enabled = a.dispel == true },
        },
    }
end

-- The highlight on the debuffs container: made the first time it is on
-- (queued out of combat by AuraRow), then switched and re-filtered.
local function highlight(b, h)
    local a = settings(b.kind).auras
    if a.highlight == true and not h.slots.highlight then
        h:AddDispelSlot("highlight", dispelFilter(a), b.frame)
    else
        h:SetSlot("highlight", a.highlight == true, dispelFilter(a))
    end
end

local WHICH = { "buffs", "debuffs" }

-- Raid buttons get no containers outside a raid (solo or in a party, the
-- 40 sit unused; their header hands them units for a moment while making
-- them at load, which must not count). In a raid, every raid button gets
-- them out of combat (RaidReady), so someone shown first in a fight (a
-- battleground's reinforcements, a join during trash) has them already.
local function empty(b)
    return b.kind == "raid" and not IsInRaid()
end

-- One button's containers from the settings. style: redraw the buttons'
-- look too (sizes, theme), which waits while they are closed to addon code.
local function applyButton(b, style)
    local mine = handles[b]
    for _, which in ipairs(WHICH) do
        local h = mine and mine[which]
        if wants(b.kind, which) then
            if h == nil and not empty(b) then
                local name = b.frame:GetName() or tostring(b)
                host:RunOutOfCombat(function()
                    local now = handles[b] or {}
                    handles[b] = now
                    if now[which] ~= nil or not wants(b.kind, which) then return end
                    if empty(b) then return end -- left the raid meanwhile: next time
                    -- Marked first: a New that fails (reported) is never
                    -- tried again this session, so no second container.
                    now[which] = false
                    local spec = Auras.Spec(b, which)
                    spec.look = look(b.kind)
                    local made = AuraRow.New(b.frame, spec)
                    now[which] = made
                    if which == "debuffs" then highlight(b, made) end
                    -- The unit may have changed while this waited.
                    made:SetUnit(b.unit)
                end, "auras:" .. name .. ":" .. which)
            elseif h then
                -- The look first, so a row added now draws with it. Also
                -- for a container shown again: while it was off it took
                -- no restyle of its own wanting, and its icons must not
                -- keep an old look (an icon taking the pointer with
                -- tooltips off would break @mouseover).
                if style or h.wanted == false then h:Restyle(look(b.kind)) end
                h:Apply(Auras.Spec(b, which))
                if which == "debuffs" then highlight(b, h) end
                h:SetShown(true)
            end
        elseif h then
            h:SetShown(false)
            -- Off, but kept up to date: shown again, it is already right.
            if style then h:Restyle(look(b.kind)) end
        end
    end
end

-- Settings, profile and limit changes. kind: only that kind's buttons
-- (nil: both). style: the buttons' look too.
local complete = false -- every raid button has what it wants (RaidReady)

function Auras.Apply(kind, style)
    if not AuraRow.Available() then return end
    complete = false
    for _, b in ipairs(kind and ns.kindButtons[kind] or ns.buttons) do applyButton(b, style) end
end

-- A button just made (Button.lua's NewButton): its containers, if wanted.
function Auras.Attach(b)
    if AuraRow.Available() then applyButton(b, false) end
end

-- Theme or text size changes: every container's look, shown or not
-- (waits while the icons are closed).
function Auras.Style()
    for b, mine in pairs(handles) do
        for _, which in ipairs(WHICH) do
            local h = mine[which]
            if h then h:Restyle(look(b.kind)) end
        end
    end
end

-- In a raid and out of combat: every raid button's containers, made
-- once (a cheap check after that). On roster changes, loading screens and
-- combat ending; all 40, not the raid's size, so a battleground filling
-- up or someone joining mid-fight needs nothing made in combat.
function Auras.RaidReady()
    if complete or not IsInRaid() or InCombatLockdown() or not AuraRow.Available() then return end
    for _, b in ipairs(ns.kindButtons.raid) do
        local mine = handles[b]
        for _, which in ipairs(WHICH) do
            if (not mine or mine[which] == nil) and wants("raid", which) then
                applyButton(b, false)
                break
            end
        end
    end
    complete = true
end
if AuraRow.Available() then
    local events = CreateFrame("Frame")
    for _, e in ipairs({ "GROUP_ROSTER_UPDATE", "PLAYER_ENTERING_WORLD", "PLAYER_REGEN_ENABLED" }) do events:RegisterEvent(e) end
    events:SetScript("OnEvent", function() Auras.RaidReady() end)
end

-- A raid button without its containers yet (a raid joined in combat, or
-- buttons made after RaidReady): made now (queued until combat ends; with
-- the unit it has then). Returns its handles.
local function lazy(b)
    local mine = handles[b]
    if b.kind ~= "raid" or empty(b) or not AuraRow.Available() then return mine end
    for _, which in ipairs(WHICH) do
        if (not mine or mine[which] == nil) and wants(b.kind, which) then
            applyButton(b, false)
            break
        end
    end
    return handles[b]
end

-- The button's unit changed (Button:SetUnit): each container follows.
function Auras.Follow(b)
    local mine = lazy(b)
    if not mine then return end
    for _, which in ipairs(WHICH) do
        local h = mine[which]
        if h then h:SetUnit(b.unit) end
    end
end

-- The button drawn in full (Button:Update): a raid button's containers
-- made if still missing (queued); changed (someone else
-- behind the same token, or shown again): a full rebuild at each
-- container's next frame.
function Auras.Update(b, changed)
    local mine = lazy(b)
    if not mine or not changed then return end
    for _, which in ipairs(WHICH) do
        local h = mine[which]
        if h then h:Refresh() end
    end
end

---------------------------------------------------------------------------
-- Settings: a "buffs and debuffs" tab each for party and raid frames
---------------------------------------------------------------------------

-- Said on the settings that redraw the icons themselves.
local LATER = L["While the game keeps buffs and debuffs hidden from addons (in combat, and in some dungeons and raids), the change shows once that ends."]
-- On each count slider.
local SPILL = L["Large counts on small frames can spill outside the frame."]
local TOOLTIPS = L["On: point at an icon to see what it is. Off lets mouseover macros and hover-casting work over the icons, as the pointer stays on the frame under them. Clicks always reach the frame."]
local DISPEL_CHOICES = {
    { value = "me", text = L["You"] },
    { value = "anyone", text = L["Anyone in your group"] },
}
local TABS = { party = L["Party buffs and debuffs"], raid = L["Raid buffs and debuffs"] }
local FRAMES = { party = L["Party frames shown"], raid = L["Raid frames shown"] }

-- The entries for one kind's tab. Group.lua greys them with the kind's
-- choice (Which.Needs, on every party.* or raid.* key); here each is also
-- greyed while the row it sizes is off (Auras.Grey, after that).
function Auras.Entries(kind)
    local ok, why = AuraRow.Available()
    local list = { { type = "tab", text = TABS[kind] } }
    if not ok then
        list[#list + 1] = { type = "text", text = L["Not available: %s"]:format(why or "") .. " "
            .. L["The game's frames have them: set \"%s\" to Both or The game's to keep them."]:format(FRAMES[kind]) }
        return list
    end
    local p = kind .. ".auras."
    local entries = {
        { type = "toggle", label = L["Buffs"], key = p .. "buffs",
            tip = L["Your buffs on each member, as the game's raid frames show them: heals over time, shields and buffs like Fortitude, at the top right, the soonest to end first. The game updates them in combat too."] },
        { type = "slider", label = L["Most buffs"], key = p .. "buffCount", step = 1, tip = SPILL },
        { type = "toggle", label = L["Debuffs"], key = p .. "debuffs",
            tip = L["The debuffs that matter on each member, at the bottom left, picked and ordered as the game's raid frames do: boss and important debuffs first."] },
        { type = "slider", label = L["Most debuffs"], key = p .. "debuffCount", step = 1, tip = SPILL },
        { type = "toggle", label = L["Debuffs that can be dispelled"], key = p .. "dispel",
            tip = L["After the other debuffs, the ones that can be dispelled, each edged in its colour: blue for magic, purple for a curse, brown for a disease, green for poison."] },
        { type = "slider", label = L["Most debuffs that can be dispelled"], key = p .. "dispelCount", step = 1, tip = SPILL },
        { type = "slider", label = L["Icon size"], key = p .. "size", step = 1,
            tip = L["The debuffs' size; buffs are a little smaller."] .. " " .. LATER },
        { type = "toggle", label = L["Highlight the frame"], key = p .. "highlight",
            tip = L["The frame's edge lights up in the debuff's colour while someone has a debuff that can be dispelled. With the game's colour-blind mode on, its letter shows too."] },
        { type = "dropdown", label = L["Debuffs that can be dispelled by"], key = p .. "dispelBy", choices = DISPEL_CHOICES,
            tip = L["For the row and the highlight. You: only what your own spells can dispel. Anyone in your group: what any of you can dispel."] },
        { type = "toggle", label = L["Show tooltips on icons"], key = p .. "tooltips", tip = TOOLTIPS .. " " .. LATER },
    }
    for _, e in ipairs(entries) do list[#list + 1] = e end
    return list
end

-- Each entry greyed while the rows it changes are off too (after the
-- kind's Which.Needs set its enabledWhen).
function Auras.Grey(list)
    for _, e in ipairs(list) do
        local kind, sub
        if type(e.key) == "string" then kind, sub = e.key:match("^(%a+)%.auras%.(%a+)$") end
        if kind then
            local function a() return settings(kind).auras end
            local also = ({
                buffCount = { function() return a().buffs == true end, L["Buffs"] },
                debuffCount = { function() return a().debuffs == true end, L["Debuffs"] },
                dispelCount = { function() return a().dispel == true end, L["Debuffs that can be dispelled"] },
                size = { function() return a().buffs == true or a().debuffs == true or a().dispel == true end,
                    L["Buffs"] .. " / " .. L["Debuffs"] .. " / " .. L["Debuffs that can be dispelled"] },
                tooltips = { function() return a().buffs == true or a().debuffs == true or a().dispel == true end,
                    L["Buffs"] .. " / " .. L["Debuffs"] .. " / " .. L["Debuffs that can be dispelled"] },
                dispelBy = { function() return a().dispel == true or a().highlight == true end,
                    L["Debuffs that can be dispelled"] .. " / " .. L["Highlight the frame"] },
            })[sub]
            if also then
                local frameOn, frameWhy = e.enabledWhen or function() return true end, e.whyNot
                e.enabledWhen = function() return frameOn() and also[1]() end
                e.whyNot = function()
                    if not frameOn() then return type(frameWhy) == "function" and frameWhy() or frameWhy end
                    return L["Only while \"%s\" is on."]:format(also[2])
                end
            end
        end
    end
    return list
end
