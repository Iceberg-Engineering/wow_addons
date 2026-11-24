-- Fettle_Tooltip: tooltips for units (people and creatures), from a
-- TooltipDataProcessor post-call on the main tooltip:
--   * the name in its class colour (players) or reaction colour,
--   * the game's guild line rewritten in the theme's colour, with the rank
--     after it (only when that line is found and readable: never added),
--   * one "Level 60 Human Priest" line in place of the game's, the level
--     coloured by difficulty and the class by its colour,
--   * with the game's colour-blind mode on, a creature's reaction in words
--     ("Hostile") under a name Fettle coloured by it,
--   * who the unit targets,
--   * other players' item level and specialization (Inspect.lua), yours
--     straight from the game,
--   * the health bar's colour (Style.lua).
-- In combat unit identity can be secret: every value is checked with
-- readable() before it is compared, joined into text or used as a key, and
-- a line whose parts aren't readable is left as the game wrote it. Lines
-- are changed with the font strings' own methods; no field is written on
-- the tooltip. Unit tooltips can also be hidden: always (the "Hidden"
-- choice) or in combat (always, or unless Shift is held). Only then does
-- Fettle call Hide() on the tooltip (from the post-call, and from an
-- OnShow hook for code that shows it again); with any other choice the
-- tooltip's visibility is never touched.

local _, ns = ...
local host, L, readable = ns.host, ns.L, ns.readable

local Unit = {}
ns.Unit = Unit

-- What the main tooltip shows now, cleared with it.
local cur = { guid = nil, inspectShown = false }

local LEVEL_WORD = (type(_G.LEVEL) == "string" and _G.LEVEL ~= "") and _G.LEVEL or "Level"

local function unitOf(tip)
    if not tip.GetUnit then return nil end
    local ok, _, unit = pcall(tip.GetUnit, tip)
    if ok and readable(unit) and type(unit) == "string" then return unit end
    return nil
end
Unit.UnitOf = unitOf

-- Hide unit tooltips now? The "Hidden" choice, or the combat setting.
function Unit.ShouldHide(db)
    if ns.UnitsHidden(db) then return true end
    if not db.enabled or not InCombatLockdown() then return false end
    if db.combat == "hide" then return true end
    if db.combat == "shift" then return not IsShiftKeyDown() end
    return false
end

-- Class colour for players, reaction colour for others, as r, g, b; nil
-- when the unit's identity is secret.
local function nameColour(unit)
    local isPlayer = UnitIsPlayer(unit)
    if not readable(isPlayer) then return nil end
    if isPlayer then -- secret-ok (checked)
        local _, class = UnitClass(unit)
        if not readable(class) then return nil end -- secret-ok (the check itself)
        local c = RAID_CLASS_COLORS and RAID_CLASS_COLORS[class] -- secret-ok (checked)
        if c then return c.r, c.g, c.b end
        return nil
    end
    local reaction = UnitReaction(unit, "player")
    if not (readable(reaction) and type(reaction) == "number") then return nil end
    if reaction <= 3 then return host:Color("bad") end -- secret-ok (checked)
    if reaction == 4 then return host:Color("warn") end -- secret-ok (checked)
    return host:Color("good")
end
Unit.NameColour = nameColour

-- The reaction in words, for a name coloured by it (not players: their
-- names take their class colour), while the game's colour-blind mode is on
-- (R4.4). The game's colour-blind mode is for exactly this, and a line on
-- every creature's tooltip would only lengthen it for everyone else. Not
-- added when the tooltip already has the word (the game's own line).
-- The word for a creature's reaction while the mode is on, else "".
local function reactionWord(unit)
    if not Fettle.ColourBlind.On() then return "" end
    local isPlayer = UnitIsPlayer(unit)
    if not readable(isPlayer) or isPlayer then return "" end -- secret-ok (checked)
    local reaction = UnitReaction(unit, "player")
    if not (readable(reaction) and type(reaction) == "number") then return "" end -- secret-ok (the check itself)
    return Fettle.ColourBlind.StandingWord(reaction) -- secret-ok (checked)
end

local function reactionLine(tip, unit, r, g, b)
    local word = reactionWord(unit)
    if word == "" then return end
    for i = 2, ns.NumLines(tip) do
        if ns.LineText(tip, i) == word then return end
    end
    tip:AddLine(word, r, g, b)
end

local CLASSIFICATION = {
    elite = "Elite", rareelite = "Rare elite", rare = "Rare", worldboss = "Boss",
}

-- "Level 60 Human Priest" (players) or "Level 62 Elite Beast", or nil when
-- a part isn't readable.
local function levelText(unit, isPlayer)
    local level = UnitLevel(unit)
    if not (readable(level) and type(level) == "number") then return nil end
    local levelPart
    if level > 0 then
        levelPart = tostring(level)
        local c = _G.GetCreatureDifficultyColor and GetCreatureDifficultyColor(level)
        if type(c) == "table" and c.r then levelPart = ns.Code(c.r, c.g, c.b) .. levelPart .. "|r" end
    else
        levelPart = ns.Code(host:Color("bad")) .. "??|r"
    end
    if isPlayer then
        local race = UnitRace(unit)
        local className, classToken = UnitClass(unit)
        if not (readable(race) and readable(className) and readable(classToken)) then return nil end -- secret-ok (the check itself)
        if type(race) ~= "string" or type(className) ~= "string" then return nil end -- secret-ok (checked)
        local c = RAID_CLASS_COLORS and RAID_CLASS_COLORS[classToken] -- secret-ok (checked)
        local classPart = c and (ns.Code(c.r, c.g, c.b) .. className .. "|r") or className -- secret-ok (checked above)
        return L["Level %s %s %s"]:format(levelPart, race, classPart)
    end
    local kind = _G.UnitCreatureType and UnitCreatureType(unit)
    local rank = _G.UnitClassification and UnitClassification(unit)
    local words = {}
    if readable(rank) and CLASSIFICATION[rank] then words[#words + 1] = L[CLASSIFICATION[rank]] end -- secret-ok (checked)
    if readable(kind) and type(kind) == "string" and kind ~= "" then words[#words + 1] = kind end
    if #words == 0 then return L["Level %s"]:format(levelPart) end
    return L["Level %s %s"]:format(levelPart, table.concat(words, " "))
end
Unit.LevelText = levelText

-- The first line after the name whose text starts with the word, or nil.
local function lineStarting(tip, word)
    for i = 2, ns.NumLines(tip) do
        local text = ns.LineText(tip, i)
        if text and text:sub(1, #word) == word then return i end
    end
    return nil
end

-- The first line after the name that is a or b, or a or b with a realm
-- after a dash ("Knights-Realm").
local function lineIs(tip, a, b)
    for i = 2, ns.NumLines(tip) do
        local text = ns.LineText(tip, i)
        if text then
            local bare = text:match("^(.-)%-[^%-]+$")
            if text == a or text == b or bare == a or bare == b then return i, text end
        end
    end
    return nil
end

local function guildLine(tip, unit, db)
    if not _G.GetGuildInfo then return end
    local guildName, rankName = GetGuildInfo(unit)
    if not (readable(guildName) and type(guildName) == "string") then return end -- secret-ok (the check itself)
    if guildName == "" then return end -- secret-ok (checked)
    -- The game's line: "Knights", "<Knights>", or "Knights-Realm" for a
    -- guild from another realm (kept as the game wrote it). Not found, or
    -- secret: left alone.
    local i, shown = lineIs(tip, guildName, "<" .. guildName .. ">")
    local fs = i and ns.Line(tip, i)
    if not fs then return end
    local text = "<" .. (shown:match("^<(.*)>$") or shown) .. ">"
    if db.guildRank and readable(rankName) and type(rankName) == "string" and rankName ~= "" then -- secret-ok (checked)
        text = text .. " " .. ns.Code(host:Color("muted")) .. rankName .. "|r"
    end
    fs:SetText(text)
    fs:SetTextColor(host:Color("good"))
end

local function targetLine(tip, unit)
    local target = unit .. "target"
    local exists = UnitExists(target)
    if not (readable(exists) and exists) then return end
    local who
    local isMe = UnitIsUnit(target, "player")
    if readable(isMe) and isMe then -- secret-ok (checked)
        who = ns.Code(host:Color("accent")) .. L["You"] .. "|r"
    else
        local targetName = UnitName(target)
        if not (readable(targetName) and type(targetName) == "string") then return end -- secret-ok (checked)
        local r, g, b = nameColour(target)
        who = r and (ns.Code(r, g, b) .. targetName .. "|r") or targetName -- secret-ok (checked above)
        -- A creature's reaction in words too, with colour-blind mode on.
        local word = r and reactionWord(target) or ""
        if word ~= "" then who = L["%s (%s)"]:format(who, word) end
    end
    local r, g, b = host:Color("muted")
    tip:AddLine(L["Target: %s"]:format(who), r, g, b)
end

local function addInspect(tip, level, spec)
    local lr, lg, lb = host:Color("muted")
    local r, g, b = host:Color("text")
    if spec then tip:AddDoubleLine(L["Specialization"], spec, lr, lg, lb, r, g, b) end
    if level then tip:AddDoubleLine(L["Item level"], tostring(level), lr, lg, lb, r, g, b) end
    cur.inspectShown = (spec or level) and true or false
end

-- Your own item level and specialization: the game knows them.
local function ownInspect(tip)
    local level
    if _G.GetAverageItemLevel then
        local _, equipped = GetAverageItemLevel()
        if readable(equipped) and type(equipped) == "number" and equipped > 0 then level = math.floor(equipped + 0.5) end -- secret-ok (checked)
    end
    local spec
    local index = GetSpecialization and GetSpecialization()
    if readable(index) and type(index) == "number" and index > 0 and GetSpecializationInfo then -- secret-ok (checked)
        local _, name = GetSpecializationInfo(index)
        if readable(name) and type(name) == "string" and name ~= "" then spec = name end
    end
    addInspect(tip, level, spec)
end

local function inspectLines(tip, unit)
    local isMe = UnitIsUnit(unit, "player")
    if not readable(isMe) then return end -- secret-ok (the check itself)
    if isMe then return ownInspect(tip) end -- secret-ok (checked)
    local guid = UnitGUID(unit)
    if not readable(guid) then return end -- secret-ok (the check itself)
    cur.guid = guid
    local e = ns.Inspect.Get(guid)
    if e then
        addInspect(tip, e.level, e.spec)
    else
        ns.Inspect.Request(guid, unit)
    end
end

-- The post-call for unit tooltips.
function Unit.OnTooltip(tip)
    if tip ~= _G.GameTooltip or not ns.IsOurs(tip) then return end
    local db = host:GetDB()
    if Unit.ShouldHide(db) then
        tip:Hide()
        return
    end
    if not db.enabled then return end
    local unit = unitOf(tip)
    if not unit then return end
    local isPlayer = UnitIsPlayer(unit)
    if not readable(isPlayer) then isPlayer = nil end
    local r, g, b = nameColour(unit)
    if db.classNames and r then
        local name = ns.Line(tip, 1)
        if name then name:SetTextColor(r, g, b) end
    end
    if db.classNames and r and isPlayer == false then reactionLine(tip, unit, r, g, b) end
    if isPlayer and db.guild then guildLine(tip, unit, db) end
    if db.levelLine and isPlayer ~= nil then
        local text = levelText(unit, isPlayer)
        local i = text and lineStarting(tip, LEVEL_WORD)
        local fs = i and ns.Line(tip, i)
        if fs then fs:SetText(text) end
    end
    if db.target then targetLine(tip, unit) end
    if db.inspect and isPlayer then inspectLines(tip, unit) end
    local mode = ns.Style.BarMode()
    if mode == "class" then
        if not r then r, g, b = host:Color("health") end
        ns.Style.BarColour(r, g, b)
    elseif mode == "theme" then
        ns.Style.BarColour(host:Color("health"))
    end
end

-- An answer from the inspect queue: added to the tooltip if it still shows
-- that player and hasn't got the lines yet.
function ns.OnInspected(answered)
    local tip = _G.GameTooltip
    if not (tip and tip:IsShown() and cur.guid == answered and not cur.inspectShown) then return end
    local db = host:GetDB()
    if not (db.enabled and db.inspect) or InCombatLockdown() then return end
    local e = ns.Inspect.Get(answered)
    if not e then return end
    addInspect(tip, e.level, e.spec)
    tip:Show() -- fits the tooltip to the new lines
end

function Unit.Hook()
    local tip = _G.GameTooltip
    if not tip or Unit.hooked then return end
    Unit.hooked = true
    tip:HookScript("OnTooltipCleared", function()
        cur.guid, cur.inspectShown = nil, false
    end)
    -- Code that shows the tooltip again after the post-call hid it.
    tip:HookScript("OnShow", function(self)
        if Unit.ShouldHide(host:GetDB()) and unitOf(self) then self:Hide() end
    end)
end
