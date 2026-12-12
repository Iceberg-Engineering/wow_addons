-- Lint for secret values. Run from the repo root with Lua 5.1:
--
--   lua5.1 tools/check_secrets.lua [files or folders...]
--   (default: Fathom/, Fathom_*/, Standalone/, Hubbub/, Huddle/, Larder/)
--
-- The game returns "secret" values from some APIs in combat (see
-- docs/fathom/DESIGN.md, "Combat and secret values"). The headless secret
-- mock (tests/lib/secret.lua) catches maths, ordering and concatenation, but
-- Lua 5.1 cannot intercept `secret == x`, `secret ~= x`, `if secret then`,
-- `not secret` or `t[secret]`. This lint flags those uses of a variable that
-- was assigned straight from a known secret API in the same file.
--
-- It is a heuristic: it tracks `local a, b = Api(...)` and `a = Api(...)`
-- assignments by name. When a use is safe (for example after an
-- issecretvalue() check), end the line with `-- secret-ok` and say why.

-- API -> which returns are (or can be) secret:
--   true                 every return
--   { [i] = true }       only these positions
--   { except = {...} }   every return except these (the API docs' NeverSecret ones)
--   "struct"             returns a table that may be nil but whose fields are secret
local SECRET_APIS = {
    UnitHealth = true, UnitHealthMax = true, UnitPower = true, UnitPowerMax = true,
    UnitInRange = true, UnitGetIncomingHeals = true, UnitGetTotalAbsorbs = true,
    UnitGetTotalHealAbsorbs = true, UnitHealthPercent = true, UnitPowerPercent = true,
    UnitCastingInfo = { except = { [6] = true, [10] = true, [11] = true } },
    UnitChannelInfo = { except = { [6] = true, [9] = true, [10] = true, [11] = true } },
    UnitCastingDuration = true, UnitChannelDuration = true,
    UnitName = true, UnitFullName = true, GetUnitName = true, UnitClass = { [1] = true, [2] = true }, UnitGroupRolesAssigned = true,
    UnitGUID = true, UnitIsUnit = true, UnitRace = true, GetGuildInfo = true,
    UnitThreatSituation = true, UnitDetailedThreatSituation = true, GetRaidTargetIndex = true,
    UnitPowerType = { [1] = true },
    ["C_UnitAuras.GetAuraDataByIndex"] = "struct", ["C_UnitAuras.GetAuraDataByAuraInstanceID"] = "struct",
    ["C_UnitAuras.GetPlayerAuraBySpellID"] = "struct", ["C_UnitAuras.GetAuraDataBySlot"] = "struct",
    ["C_UnitAuras.GetAuraDispelTypeColor"] = true, ["C_UnitAuras.GetAuraApplicationDisplayCount"] = true,
    ["C_Spell.GetSpellCooldown"] = "struct", ["C_Spell.GetSpellCharges"] = "struct",
    ["C_ActionBar.GetActionCooldown"] = "struct", GetActionCooldown = true,
    ["C_ActionBar.GetActionCharges"] = "struct", GetActionCharges = true,
    -- Action range and usable (2.7): not in the probe; treated as secret.
    ["C_ActionBar.IsActionInRange"] = true, IsActionInRange = true,
    ["C_ActionBar.IsUsableAction"] = true, IsUsableAction = true,
    -- Item cooldowns: not known to be secret, treated like action cooldowns.
    ["C_Container.GetContainerItemCooldown"] = true,
    -- Group finder results come back secret during chat lockdown.
    ["C_LFGList.GetSearchResultInfo"] = "struct", ["C_LFGList.GetSearchResultPlayerInfo"] = "struct",
    ["C_LFGList.GetSearchResultLeaderInfo"] = "struct", ["C_LFGList.GetSearchResultMemberCounts"] = "struct",
    ["C_LFGList.GetActiveEntryInfo"] = "struct", ["C_LFGList.GetApplicantInfo"] = "struct",
    -- Status icons (3.5): phasing is secret when unit identity is
    -- restricted (API docs); the rest are treated the same, as the probe
    -- hasn't seen them in a restricted fight.
    UnitPhaseReason = true, GetReadyCheckStatus = true,
    UnitHasIncomingResurrection = true, UnitDistanceSquared = true,
    ["C_IncomingSummon.HasIncomingSummon"] = true, ["C_IncomingSummon.IncomingSummonStatus"] = true,
    -- Range to the target (5.7): not secret in the API docs; treated as
    -- secret, like the other range answers.
    ["C_Spell.IsSpellInRange"] = true, CheckInteractDistance = true, ["C_Spell.GetSpellInfo"] = "struct",
    ["C_SpellBook.IsSpellKnown"] = true, IsPlayerSpell = true,
    -- The player's position can be restricted (instances).
    ["C_Map.GetPlayerMapPosition"] = true,
    -- The shot timer (Fathom_Units/ShotBar.lua): the ranged speed is secret in
    -- combat, and whether a spell is on auto-repeat is treated the same.
    UnitRangedDamage = true, UnitAttackSpeed = true, ["C_Spell.IsAutoRepeatSpell"] = true,
}

-- Item data, for the bag module only (roadmap 3.8): not secret today, but
-- Fathom_Bags decides things from it (categories, junk) through a secret
-- check, so a raw comparison there is caught here. Other modules (Larder)
-- read it as plain data.
local BAG_APIS = {
    ["C_Container.GetContainerItemInfo"] = "struct", ["C_Container.GetContainerItemQuestInfo"] = "struct",
    ["C_Item.GetItemInfoInstant"] = true, ["C_NewItems.IsNewItem"] = true,
}

-- The APIs checked in this file.
local function apisFor(file)
    if not file:find("Fathom_Bags/", 1, true) then return SECRET_APIS end
    local all = {}
    for k, v in pairs(SECRET_APIS) do all[k] = v end
    for k, v in pairs(BAG_APIS) do all[k] = v end
    return all
end

local function positionSecret(spec, i)
    if spec == true then return true end
    if type(spec) ~= "table" then return false end
    if spec.except then return not spec.except[i] end
    return spec[i] == true
end

-- Calls that check a value for secrecy: issecretvalue, Fathom/Secret.lua's
-- functions called through the table (Secret.X, Fathom.Secret.X,
-- host:Secret().X), a module's alias of one (ns.x = Fathom.Secret.X, then
-- ns.x(...)), and the local names a file gives one (local x =
-- Fathom.Secret.X, or a local alias of an alias). Any other call of the
-- same name (number(...), plain(...)) is scanned like any other code.
local SECRET_FNS = { IsSecret = true, Readable = true, NoneSecret = true, Plain = true, Number = true }

-- The call patterns (Lua patterns, without the argument list) that check a
-- value in this file's source.
local function checksIn(src)
    local out = { "%f[%w_]issecretvalue" }
    for fn in pairs(SECRET_FNS) do
        out[#out + 1] = "%f[%w_]Secret%." .. fn
        out[#out + 1] = "%f[%w_]Secret%(%)%." .. fn
    end
    -- Names bound to a check: "local a, b = X, Y" and "ns.a, ns.b = X, Y",
    -- where each X is Secret.Fn or a name already known. Names bound to the
    -- table itself (local S = ns.host:Secret(), or Fathom.Secret) count
    -- too: S.Plain(...) is a check. Repeated so an alias of an alias (local
    -- readable = ns.readable) is found too.
    local known, tables = {}, {}
    local function secretFn(fn) return fn and SECRET_FNS[fn] end
    local function isCheck(expr)
        expr = expr:gsub("%s", "")
        if secretFn(expr:match("%f[%w_]Secret%(?%)?%.([%w_]+)$")) then return true end
        local tbl, fn = expr:match("^([%w_%.]+)%.([%w_]+)$")
        if tbl and tables[tbl] and secretFn(fn) then return true end
        return known[expr] == true
    end
    local function isTable(expr)
        expr = expr:gsub("%s", "")
        return expr:find("%f[%w_]Secret%(?%)?$") ~= nil or tables[expr] == true
    end
    local changed = true
    while changed do
        changed = false
        for line in src:gmatch("[^\n]+") do
            local code = line:gsub("%-%-.*$", "")
            local lhs, rhs = code:match("^%s*local%s+([%w_,%s]+)=%s*(.-)%s*$")
            if not lhs then lhs, rhs = code:match("^%s*([%w_%.,%s]+)=%s*(.-)%s*$") end
            if lhs then
                local names, exprs = {}, {}
                for n in lhs:gmatch("[%w_%.]+") do names[#names + 1] = n end
                for e in (rhs .. ","):gmatch("([^,]*),") do exprs[#exprs + 1] = e end
                for i, n in ipairs(names) do
                    if exprs[i] and not known[n] and isCheck(exprs[i]) then
                        known[n], changed = true, true
                    elseif exprs[i] and not tables[n] and isTable(exprs[i]) then
                        tables[n], changed = true, true
                    end
                end
            end
        end
    end
    local function add(name)
        local p = name:gsub("[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0")
        out[#out + 1] = (name:find("%.") and "%f[%w_%.]" or "%f[%w_]") .. p .. "%f[^%w_]"
    end
    for name in pairs(known) do add(name) end
    for name in pairs(tables) do
        for fn in pairs(SECRET_FNS) do add(name .. "." .. fn) end
    end
    return out
end

-- Files that may call issecretvalue itself.
local function mayCallIssecretvalue(file)
    file = file:gsub("^%./", "")
    return file == "Fathom/Secret.lua" or file:find("^Fathom_Probe/") ~= nil
end

local KEYWORDS = { "if", "elseif", "while", "until", "and", "or", "not", "return" }

local function lines(cmd)
    local out = {}
    local p = io.popen(cmd)
    for line in p:lines() do out[#out + 1] = line end
    p:close()
    return out
end

local function collectFiles(args)
    -- Fathom, its modules, the standalone host and the standalones' own
    -- folders (their setup files). SealBark is not part of Fathom and keeps
    -- its own check.
    local targets = #args > 0 and args or { "Fathom", "Standalone", "Hubbub", "Huddle", "Larder" }
    if #args == 0 then
        for _, dir in ipairs(lines("find . -maxdepth 1 -type d -name 'Fathom_*' | sort")) do
            targets[#targets + 1] = (dir:gsub("^%./", ""))
        end
    end
    local files = {}
    for _, t in ipairs(targets) do
        if t:find("%.lua$") then
            files[#files + 1] = t
        else
            for _, f in ipairs(lines("find '" .. t .. "' -name '*.lua' 2>/dev/null | sort")) do
                files[#files + 1] = f
            end
        end
    end
    return files
end

local function escape(s)
    return (s:gsub("[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0"))
end

-- Tracked expressions assigned from secret APIs:
--   values[expr]  = api   (the expression itself is secret)
--   structs[expr] = api   (its fields are secret; the table is nil-checkable)
local function tracked(src, apis)
    local values, structs = {}, {}
    for line in src:gmatch("[^\n]+") do
        local lhs, api = line:match("^%s*local%s+([%w_,%s]+)=%s*([%w_%.]+)%s*%(")
        if not lhs then
            lhs, api = line:match("^%s*([%w_%.,%s]+)=%s*([%w_%.]+)%s*%(")
        end
        -- x = API and API(...)  (the call only when the API exists)
        local glhs, gapi, gcall = line:match("^%s*local%s+([%w_,%s]+)=%s*([%w_%.]+)%s+and%s+([%w_%.]+)%s*%(")
        if glhs and gapi == gcall then lhs, api = glhs, gapi end
        -- ok, x = pcall(API, ...): the API's returns start at the second name
        local plhs, papi = line:match("^%s*local%s+([%w_,%s]+)=%s*pcall%s*%(%s*([%w_%.]+)")
        if plhs and apis[papi] then
            lhs, api = plhs:gsub("^%s*[%w_]+%s*,", "", 1), papi
        end
        local spec = api and apis[api]
        if spec then
            local i = 0
            for expr in lhs:gmatch("[%w_%.]+") do
                i = i + 1
                if expr ~= "_" then
                    if spec == "struct" then
                        if i == 1 then structs[expr] = api end
                    elseif positionSecret(spec, i) then
                        values[expr] = api
                    end
                end
            end
        end
    end
    return values, structs
end

-- What a line does with operand pattern p (already escaped, no anchors).
local function misuse(code, p, allowCondition, isCall)
    local tail = isCall and "" or "%f[^%w_]"
    local b = "%f[%w_%.]" .. p .. tail
    if code:find(b .. "%s*[=~]=") or code:find("[=~]=%s*" .. b) or code:find(b .. "%s*[<>]") or code:find("[<>]=?%s*" .. b) then
        return "compared"
    end
    if code:find("%[%s*" .. p .. "%s*%]") then
        return "used as a table key"
    end
    if not allowCondition then
        for _, kw in ipairs(KEYWORDS) do
            if kw ~= "return" and code:find("%f[%w_]" .. kw .. "%s*%(*%s*" .. p .. (isCall and "%s*[%)%s]" or "%f[^%w_%.%(]")) then
                return "used as a condition"
            end
        end
        if code:find(b .. "%s*%)*%s*then%f[^%w_]") or code:find(b .. "%s*%)*%s*do%f[^%w_]")
            or code:find(b .. "%s+and%f[^%w_]") or code:find(b .. "%s+or%f[^%w_]") then
            return "used as a condition"
        end
    end
end

local function check(file)
    local f = assert(io.open(file, "r"))
    local src = f:read("*a")
    f:close()
    local apis = apisFor(file)
    local values, structs = tracked(src, apis)
    local checks = checksIn(src)
    local problems = {}
    local n = 0
    for line in (src .. "\n"):gmatch("([^\n]*)\n") do
        n = n + 1
        -- issecretvalue(x) and the core's checks (Fathom/Secret.lua, and the
        -- names modules give them) are the safe way to test a secret: drop
        -- them first.
        local raw = line:gsub("%-%-.*$", "")
        local code = raw
        for _, p in ipairs(checks) do
            code = code:gsub(p .. "%s*%b()", "true")
        end
        code = code .. " "
        -- One secret check: issecretvalue is called only in Fathom/Secret.lua
        -- (and the probe, which tests the API itself). A secret-ok comment
        -- does not excuse it.
        if raw:find("%f[%w_]issecretvalue%f[^%w_]") and not mayCallIssecretvalue(file) then
            problems[#problems + 1] = ("%s:%d: issecretvalue used directly: use Fathom.Secret (host:Secret())"):format(file, n)
        end
        if not line:find("%-%-%s*secret%-ok") then
            local function flag(what, api, how)
                problems[#problems + 1] = ("%s:%d: %s (from %s) %s"):format(file, n, what, api, how)
            end
            for expr, api in pairs(values) do
                local how = misuse(code, escape(expr), false)
                if how then flag(expr, api, how) end
            end
            for expr, api in pairs(structs) do
                local how = misuse(code, escape(expr) .. "%.[%w_]+", false)
                if how then flag(expr .. ".<field>", api, how) end
            end
            -- Direct calls: `if UnitInRange(u) then`, `UnitHealth(u) == 0`,
            -- `C_Spell.GetSpellCooldown(id).duration > 0`.
            for api, spec in pairs(apis) do
                local p = escape(api) .. "%s*%b()"
                if code:find(escape(api) .. "%s*%(") then
                    local how
                    if spec == "struct" then
                        how = misuse(code, p .. "%.[%w_]+", false)
                    elseif positionSecret(spec, 1) then
                        how = misuse(code, p, false, true)
                    end
                    if how then flag(api .. "(...)", api, how) end
                end
            end
        end
    end
    return problems
end

local all = {}
for _, file in ipairs(collectFiles(arg or {})) do
    for _, p in ipairs(check(file)) do all[#all + 1] = p end
end
for _, p in ipairs(all) do print(p) end
print(("check_secrets: %d problem(s)"):format(#all))
os.exit(#all == 0 and 0 or 1)
