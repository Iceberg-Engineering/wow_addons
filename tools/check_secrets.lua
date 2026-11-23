-- Lint for secret values. Run from the repo root with Lua 5.1:
--
--   lua5.1 tools/check_secrets.lua [files or folders...]   (default: Fettle/ and Fettle_*/)
--
-- The game returns "secret" values from some APIs in combat (see
-- docs/fettle/DESIGN.md, "Combat and secret values"). The headless secret
-- mock (tests/lib/secret.lua) catches maths, ordering and concatenation, but
-- Lua 5.1 cannot intercept `secret == x`, `secret ~= x`, `if secret then`,
-- `not secret` or `t[secret]`. This lint flags those uses of a variable that
-- was assigned straight from a known secret API in the same file.
--
-- It is a heuristic: it tracks `local a, b = Api(...)` and `a = Api(...)`
-- assignments by name. When a use is safe (for example after an
-- issecretvalue() check), end the line with `-- secret-ok` and say why.

-- API -> which return positions are (or can be) secret. true = all.
local SECRET_APIS = {
    UnitHealth = true, UnitHealthMax = true, UnitPower = true, UnitPowerMax = true,
    UnitInRange = true, UnitGetIncomingHeals = true, UnitGetTotalAbsorbs = true,
    UnitGetTotalHealAbsorbs = true, UnitHealthPercent = true, UnitPowerPercent = true,
    UnitCastingInfo = { [4] = true, [5] = true, [8] = true },
    UnitChannelInfo = { [4] = true, [5] = true, [7] = true },
    UnitCastingDuration = true, UnitChannelDuration = true,
    UnitName = { [1] = true }, UnitClass = { [1] = true, [2] = true }, UnitGroupRolesAssigned = true,
    UnitThreatSituation = true, UnitDetailedThreatSituation = true,
    ["C_UnitAuras.GetAuraDataByIndex"] = true, ["C_UnitAuras.GetAuraDataByAuraInstanceID"] = true,
    ["C_UnitAuras.GetAuraDuration"] = true, ["C_UnitAuras.GetAuraDispelTypeColor"] = true,
    ["C_UnitAuras.GetAuraApplicationDisplayCount"] = true, ["C_UnitAuras.GetPlayerAuraBySpellID"] = true,
    ["C_Spell.GetSpellCooldown"] = true, ["C_ActionBar.GetActionCooldown"] = true,
    GetActionCooldown = true, ["C_Spell.GetSpellCharges"] = true,
}

local function lines(cmd)
    local out = {}
    local p = io.popen(cmd)
    for line in p:lines() do out[#out + 1] = line end
    p:close()
    return out
end

local function collectFiles(args)
    local targets = #args > 0 and args or { "Fettle" }
    if #args == 0 then
        for _, dir in ipairs(lines("find . -maxdepth 1 -type d -name 'Fettle_*' | sort")) do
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

-- Names assigned from secret APIs: `local a, b = Api(` or `a, b = Api(`.
local function secretNames(src)
    local names = {}
    for line in src:gmatch("[^\n]+") do
        local lhs, api = line:match("^%s*local%s+([%w_,%s]+)=%s*([%w_%.]+)%s*%(")
        if not lhs then
            lhs, api = line:match("^%s*([%w_,%s]+)=%s*([%w_%.]+)%s*%(")
        end
        local spec = api and SECRET_APIS[api]
        if spec then
            local i = 0
            for name in lhs:gmatch("[%w_]+") do
                i = i + 1
                if name ~= "local" and name ~= "_" and (spec == true or spec[i]) then
                    names[name] = api
                end
            end
        end
    end
    return names
end

local function check(file)
    local f = assert(io.open(file, "r"))
    local src = f:read("*a")
    f:close()
    local names = secretNames(src)
    local problems = {}
    local n = 0
    for line in (src .. "\n"):gmatch("([^\n]*)\n") do
        n = n + 1
        local code = line:gsub("%-%-.*$", "")
        if not line:find("%-%-%s*secret%-ok") then
            for name, api in pairs(names) do
                local e = escape(name)
                local b = "%f[%w_]" .. e .. "%f[^%w_]"
                local hit
                if code:find(b .. "%s*[=~]=") or code:find("[=~]=%s*" .. b) then
                    hit = "compared with == or ~="
                elseif code:find("%f[%w_]if%s+" .. e .. "%s+then") or code:find("%f[%w_]if%s+not%s+" .. e .. "%s+then")
                    or code:find("%f[%w_]and%s+" .. e .. "%f[^%w_]") or code:find(b .. "%s+and%f[^%w_]")
                    or code:find("%f[%w_]or%s+" .. e .. "%f[^%w_]") or code:find(b .. "%s+or%f[^%w_]")
                    or code:find("%f[%w_]not%s+" .. e .. "%f[^%w_]") then
                    hit = "used as a condition"
                elseif code:find("%[%s*" .. e .. "%s*%]") then
                    hit = "used as a table key"
                end
                if hit then
                    problems[#problems + 1] = ("%s:%d: %s (from %s) %s"):format(file, n, name, api, hit)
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
