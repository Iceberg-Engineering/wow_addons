-- Fathom_DataBars: reading XP, the watched faction and honor. Every game call is
-- looked up when used and run through ns.call (missing on some clients, or
-- erroring: nothing), and every value through ns.number or ns.readable
-- (never compared or used in maths while secret). Each reader fills one
-- table it keeps, so an update makes no garbage.

local _, ns = ...
local L = ns.L
local call, number, readable = ns.call, ns.number, ns.readable

local Data = {}
ns.Data = Data

---------------------------------------------------------------------------
-- XP
---------------------------------------------------------------------------

-- The highest level on this client: the game's own answer when it has
-- one (IsPlayerAtEffectiveMaxLevel), otherwise the level cap. hinted: the
-- level came from PLAYER_LEVEL_UP, which runs before the game's own
-- answer (and UnitLevel) catch up, so reaching the cap counts then too.
function Data.AtMaxLevel(level, hinted)
    local cap = number(call(_G.GetMaxLevelForPlayerExpansion)) or number(call(_G.GetMaxPlayerLevel))
        or number(_G.MAX_PLAYER_LEVEL)
    local reached = (cap and level and level >= cap) and true or false
    local at = call(_G.IsPlayerAtEffectiveMaxLevel)
    if readable(at) and type(at) == "boolean" then return at or (hinted and reached) or false end
    return reached
end

local xp = {}
Data.xp = xp

-- levelHint: the new level from PLAYER_LEVEL_UP (UnitLevel can still say
-- the old one while that event runs).
--   level, cur, max, rested (0 when none), resting, disabled, atMax
--   earning   true when there is XP to show (not at the cap, XP gain on,
--             readable numbers)
function Data.XP(levelHint)
    local level = number(call(_G.UnitLevel, "player"))
    levelHint = number(levelHint)
    local hinted = false
    if levelHint and (not level or levelHint > level) then level, hinted = levelHint, true end
    xp.level = level
    local disabled = call(_G.IsXPUserDisabled)
    xp.disabled = readable(disabled) and disabled and true or false
    xp.cur = number(call(_G.UnitXP, "player"))
    xp.max = number(call(_G.UnitXPMax, "player"))
    xp.rested = number(call(_G.GetXPExhaustion)) or 0
    local resting = call(_G.IsResting)
    xp.resting = readable(resting) and resting and true or false
    -- A level with nothing to fill counts as the last one.
    xp.atMax = Data.AtMaxLevel(level, hinted) or (xp.max ~= nil and xp.max <= 0)
    xp.earning = not xp.disabled and not xp.atMax and xp.cur ~= nil and xp.max ~= nil
    return xp
end

---------------------------------------------------------------------------
-- Quest XP (5.10)
---------------------------------------------------------------------------

local quests = {}
Data.quests = quests

-- A quest log entry's flag, read only when it is a readable true.
local function flag(v) return readable(v) and v == true end

-- The reward XP of the quests in the log (forever and live source:
-- C_QuestLog.GetNumQuestLogEntries, C_QuestLog.GetInfo(index) giving a
-- QuestInfo, C_QuestLog.IsComplete(questID) and ReadyForTurnIn(questID),
-- C_QuestLog.IsFailed(questID), and the global GetQuestLogRewardXP(questID),
-- whose first answer is the total XP). Headers, hidden quests, bonus
-- objectives (isTask, turned in on their own), bounties and failed quests
-- (they give nothing until taken again) are skipped. withAll: also add up every
-- other quest in the log.
--   done, doneCount   quests ready to turn in
--   all, allCount     every counted quest, ready ones included (0 unless
--                     withAll)
function Data.QuestXP(withAll)
    quests.done, quests.doneCount, quests.all, quests.allCount = 0, 0, 0, 0
    local Q = _G.C_QuestLog
    if not (Q and type(Q.GetInfo) == "function") then return quests end
    local n = number(call(Q.GetNumQuestLogEntries))
    if not n then return quests end
    local rewardXP = _G.GetQuestLogRewardXP
    for i = 1, n do
        local info = call(Q.GetInfo, i)
        if type(info) == "table" and not flag(info.isHeader) and not flag(info.isHidden)
            and not flag(info.isTask) and not flag(info.isBounty) then
            local id = number(info.questID)
            local reward = id and not flag(call(Q.IsFailed, id)) and number(call(rewardXP, id))
            if reward and reward > 0 then
                local ready = flag(call(Q.IsComplete, id)) or flag(call(Q.ReadyForTurnIn, id))
                if ready then
                    quests.done, quests.doneCount = quests.done + reward, quests.doneCount + 1
                end
                if withAll then
                    quests.all, quests.allCount = quests.all + reward, quests.allCount + 1
                end
            end
        end
    end
    return quests
end

---------------------------------------------------------------------------
-- Reputation
---------------------------------------------------------------------------

-- The game's standing colours (FACTION_BAR_COLORS) when it has them,
-- else these (the same values).
local STANDING_COLOURS = {
    { 0.80, 0.30, 0.22 }, { 0.80, 0.30, 0.22 }, { 0.75, 0.27, 0.00 }, { 0.90, 0.70, 0.00 },
    { 0.00, 0.60, 0.10 }, { 0.00, 0.60, 0.10 }, { 0.00, 0.60, 0.10 }, { 0.00, 0.60, 0.10 },
}
local PARAGON_COLOUR = { 0.00, 0.60, 0.10 }
local RENOWN_COLOUR = { 0.00, 0.74, 0.95 }
-- r, g, b for a standing (1 Hated to 8 Exalted).
function Data.StandingColour(reaction)
    reaction = number(reaction)
    local c = reaction and _G.FACTION_BAR_COLORS and _G.FACTION_BAR_COLORS[reaction]
    if type(c) == "table" and number(c.r) and number(c.g) and number(c.b) then return c.r, c.g, c.b end
    c = reaction and STANDING_COLOURS[reaction] or STANDING_COLOURS[4]
    return c[1], c[2], c[3]
end

-- A standing in words: the game's own label (its language), else English
-- through L.
function Data.StandingLabel(reaction)
    return Fathom.ColourBlind.StandingWord(number(reaction))
end

local rep = {}
Data.rep = rep

-- The watched faction from C_Reputation.GetWatchedFactionData (modern) or
-- GetWatchedFactionInfo (older clients): name, reaction, bottom and top of
-- the standing, current value and faction ID; nil when none is watched.
-- The older call answers only when the modern one is missing or errors:
-- a modern answer of nil means nothing is watched, and is final.
local function watched()
    local C = _G.C_Reputation
    if C and type(C.GetWatchedFactionData) == "function" then
        local ok, d = pcall(C.GetWatchedFactionData)
        if ok then
            if type(d) ~= "table" then return nil end
            return d.name, d.reaction, d.currentReactionThreshold, d.nextReactionThreshold, d.currentStanding, d.factionID
        end
    end
    return call(_G.GetWatchedFactionInfo)
end

-- Paragon progress past Exalted, where the client has it: value and top
-- of the current round, and whether a reward waits.
local function paragon(id)
    local C = _G.C_Reputation
    if not (C and id) then return nil end
    local is = call(C.IsFactionParagon, id)
    if not (readable(is) and is) then return nil end
    local cur, threshold, _, pending, tooLow = call(C.GetFactionParagonInfo, id)
    cur, threshold = number(cur), number(threshold)
    if not cur or not threshold or threshold <= 0 or (readable(tooLow) and tooLow) then return nil end
    local reward = readable(pending) and pending and true or false
    -- With a reward waiting the round is full, as the game shows it.
    return reward and threshold or (cur % threshold), threshold, reward
end

-- Renown (major factions), where the client has it: level, value and top
-- of the level, and whether the top renown is reached.
local function renown(id)
    local C, M = _G.C_Reputation, _G.C_MajorFactions
    if not (C and M and id) then return nil end
    local is = call(C.IsMajorFaction, id)
    if not (readable(is) and is) then return nil end
    local d = call(M.GetMajorFactionData, id)
    if type(d) ~= "table" then return nil end
    local level = number(d.renownLevel)
    if not level then return nil end
    local maxed = call(M.HasMaximumRenown, id)
    return level, number(d.renownReputationEarned), number(d.renownLevelThreshold), readable(maxed) and maxed and true or false
end

-- A friendship faction's rank in words ("Good Friend"), from
-- C_GossipInfo.GetFriendshipReputation (live: a FriendshipReputationInfo
-- whose friendshipFactionID is above 0 for a friendship, and whose
-- reaction is the rank's text, as the game's reputation panel shows it).
-- Returns nil for a faction that isn't one, "" for one whose rank can't be
-- read (so no wrong word shows), else the text.
local function friendshipWord(id)
    local G = _G.C_GossipInfo
    if not (G and id) then return nil end
    local info = call(G.GetFriendshipReputation, id)
    if type(info) ~= "table" then return nil end
    local fid = number(info.friendshipFactionID)
    if not fid or fid <= 0 then return nil end
    local word = info.reaction
    if readable(word) and type(word) == "string" then return word end
    return ""
end

--   name, id, reaction, standing (words; "" when none can be read), kind ("standing", "paragon",
--   "renown"), value and max (the bar: 0 to max), full (the top reached:
--   no more to earn), reward (a paragon reward waits), renownLevel,
--   r, g, b (the bar's colour)
-- Returns nil when no faction is watched.
function Data.Rep()
    local name, reaction, low, high, value, id = watched()
    if not (readable(name) and type(name) == "string" and name ~= "") then return nil end
    id = number(id)
    if id == 0 then id = nil end
    reaction = number(reaction)
    low, high, value = number(low), number(high), number(value)
    rep.name, rep.id, rep.reaction = name, id, reaction
    -- A friendship faction's standing is its rank, not the reaction
    -- (R4.4): its own word, or none.
    rep.standing = friendshipWord(id) or Data.StandingLabel(reaction)
    rep.kind, rep.reward, rep.renownLevel, rep.full = "standing", false, nil, false
    rep.r, rep.g, rep.b = Data.StandingColour(reaction)
    -- The top standing is capped even when the client still gives it a
    -- range (42000 to 42999 on some): it shows the standing, full.
    local top = number(_G.MAX_REPUTATION_REACTION) or 8
    if low and high and value and high > low and reaction ~= top then
        rep.value, rep.max = math.max(0, math.min(value - low, high - low)), high - low
    else
        -- The top standing (or numbers the game didn't give): a full bar.
        rep.value, rep.max, rep.full = 1, 1, true
    end

    local level, earned, threshold, maxed = renown(id)
    if level then
        rep.kind, rep.renownLevel = "renown", level
        rep.standing = L["Renown %d"]:format(level)
        rep.r, rep.g, rep.b = RENOWN_COLOUR[1], RENOWN_COLOUR[2], RENOWN_COLOUR[3]
        if maxed or not (earned and threshold and threshold > 0) then
            rep.value, rep.max, rep.full = 1, 1, true
        else
            rep.value, rep.max, rep.full = math.min(earned, threshold), threshold, false
        end
    end
    -- Paragon goes on past the top standing or renown.
    if rep.full then
        local pv, pmax, reward = paragon(id)
        if pv then
            rep.kind, rep.value, rep.max, rep.full, rep.reward = "paragon", pv, pmax, false, reward
            rep.standing = L["Paragon"]
            rep.r, rep.g, rep.b = PARAGON_COLOUR[1], PARAGON_COLOUR[2], PARAGON_COLOUR[3]
        end
    end
    return rep
end

---------------------------------------------------------------------------
-- Honor (roadmap 5.9)
---------------------------------------------------------------------------

-- WoW Forever's PvP rank is a renown faction of its own (forever
-- Blizzard_UIPanels_Game/Camelot/PVPRankFrame.lua: PVP_RANK_POINTS_FACTION_ID
-- 2800, read with C_MajorFactions.GetMajorFactionProgressionInfo). The
-- vanilla rank calls (GetPVPRankInfo, GetPVPThisWeekStats) are not in its
-- API. Elsewhere (live) the honor level: UnitHonor, UnitHonorMax and
-- UnitHonorLevel, as the game's HonorBar reads them.
local RANK_FACTION = 2800
Data.RANK_FACTION = RANK_FACTION

-- A rank's title ("Knight"), as the game's rank panel builds it:
-- PVP_RANK_<Rank_1 + rank - 1>_<1 Alliance, 0 Horde> through GetText with
-- the player's sex; "" when it can't be read. Rank 0 is PVP_RANK_0_NAME.
function Data.RankTitle(rank)
    rank = number(rank)
    if not rank or rank <= 0 then
        local none = _G.PVP_RANK_0_NAME
        return type(none) == "string" and none or ""
    end
    local enum = _G.Enum and _G.Enum.PvPRanks
    local first = number(enum and enum.Rank_1) or 5
    local faction = call(_G.UnitFactionGroup, "player")
    local key = ("PVP_RANK_%d_%d"):format(first + rank - 1, (readable(faction) and faction == "Alliance") and 1 or 0)
    local title = call(_G.GetText, key, number(call(_G.UnitSex, "player")))
    if readable(title) and type(title) == "string" and title ~= "" and title ~= key then return title end
    title = _G[key]
    return type(title) == "string" and title or ""
end

local honor = {}
Data.honor = honor

--   kind ("rank" or "level"), level (the rank or honor level), title
--   (words: "Knight", "Rank 6", "Honor level 12"), value and max (the
--   bar: 0 to max), full (the season's top rank reached), unknown (the
--   rank is known but its points can't be read: the title alone), weekCap (the highest rank
--   this week allows, 0 when unknown; ranks only), capped (that cap is
--   reached), maxLevel (the season's top rank; ranks only)
-- Returns nil when nothing can be read. A client with the rank call
-- (Forever) never falls back to the honor level: a nil answer there is
-- what the game's rank panel shows as PVP_RANK_DETAIL_UNAVAILABLE, so the
-- bar hides. Only a client without the call (live) reads the honor level.
function Data.Honor()
    local M = _G.C_MajorFactions
    if M and type(M.GetMajorFactionProgressionInfo) == "function" then
        local d = call(M.GetMajorFactionProgressionInfo, RANK_FACTION)
        local level = type(d) == "table" and number(d.renownLevel)
        if not level then return nil end
        local earned, threshold = number(d.renownReputationEarned), number(d.renownLevelThreshold)
        local top, cap = number(d.maxLevel) or 0, number(d.currentWeekProgressiveMaxLevel) or 0
        honor.kind, honor.level, honor.maxLevel, honor.weekCap = "rank", level, top, cap
        local title = Data.RankTitle(level)
        if level > 0 then
            honor.title = title ~= "" and title or L["Rank %d"]:format(level)
        else
            honor.title = title ~= "" and title or L["No rank"]
        end
        honor.full = top > 0 and level >= top
        honor.unknown = not honor.full and not (earned and threshold and threshold > 0)
        honor.capped = not honor.full and cap > 0 and level >= cap
        if honor.full or honor.unknown then
            honor.value, honor.max = 1, 1
        else
            honor.value, honor.max = math.max(0, math.min(earned, threshold)), threshold
        end
        return honor
    end
    local level = number(call(_G.UnitHonorLevel, "player"))
    local cur, max = number(call(_G.UnitHonor, "player")), number(call(_G.UnitHonorMax, "player"))
    if not (level and cur and max and max > 0) then return nil end
    honor.kind, honor.level, honor.maxLevel, honor.weekCap = "level", level, 0, 0
    honor.title = L["Honor level %d"]:format(level)
    honor.full, honor.capped, honor.unknown = false, false, false
    honor.value, honor.max = math.max(0, math.min(cur, max)), max
    return honor
end

---------------------------------------------------------------------------
-- Text
---------------------------------------------------------------------------

-- 12345 as "12,345": the game's BreakUpLargeNumbers when it has it.
function Data.Number(n)
    n = number(n)
    if not n then return "" end
    local game = call(_G.BreakUpLargeNumbers, n)
    if type(game) == "string" then return game end
    local s = tostring(math.floor(n + 0.5))
    local sign, digits = s:match("^(%-?)(%d+)$")
    if not digits then return s end
    digits = digits:reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", "")
    return sign .. digits
end

-- Whole percent, rounded down (99% until the last point).
function Data.Percent(cur, max)
    cur, max = number(cur), number(max)
    if not cur or not max or max <= 0 then return 0 end
    return math.floor(cur / max * 100)
end

-- The text for a mode (see Setup.lua) from a value out of max.
function Data.Text(mode, cur, max)
    if mode == "percent" then
        return L["%d%%"]:format(Data.Percent(cur, max))
    elseif mode == "value" then
        return L["%s / %s"]:format(Data.Number(cur), Data.Number(max))
    elseif mode == "remaining" then
        return L["%s to go"]:format(Data.Number(math.max(0, (number(max) or 0) - (number(cur) or 0))))
    elseif mode == "full" then
        return L["%s / %s (%d%%)"]:format(Data.Number(cur), Data.Number(max), Data.Percent(cur, max))
    end
    return ""
end
