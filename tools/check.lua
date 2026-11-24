-- Every check CI runs, in one command. Run from the repo root:
--
--   lua5.1 tools/check.lua
--
-- Runs luacheck (when installed), every test suite (each tests/**/*.lua
-- that isn't under tests/lib), the secrets lint and the release checks.
-- Prints one line per step and exits 1 if any failed; a failing step's
-- output is shown in full. New suites are picked up without editing this
-- file or CI.

local LUA = arg and arg[-1] or "lua5.1"

local function succeeded(a, _, c)
    if type(a) == "number" then return a == 0 end -- Lua 5.1
    return a == true and (c == nil or c == 0)
end

local function lines(cmd)
    local out = {}
    local p = io.popen(cmd)
    for line in p:lines() do out[#out + 1] = line end
    p:close()
    return out
end

local function quote(s)
    return "'" .. tostring(s):gsub("'", "'\\''") .. "'"
end

-- Runs cmd, keeping its output; returns ok, output.
local function run(cmd)
    local file = os.tmpname()
    local ok = succeeded(os.execute(cmd .. " > " .. quote(file) .. " 2>&1"))
    local f = io.open(file, "rb")
    local out = f and f:read("*a") or ""
    if f then f:close() end
    os.remove(file)
    return ok, out
end

local steps = {}
local function step(name, cmd) steps[#steps + 1] = { name = name, cmd = cmd } end

if succeeded(os.execute("command -v luacheck > /dev/null 2>&1")) then
    step("luacheck", "luacheck . --no-color -q")
elseif os.getenv("CI") then
    step("luacheck", "luacheck") -- CI must have it: fail rather than skip
else
    print("skip  luacheck (not installed)")
end
for _, path in ipairs(lines("find tests -name '*.lua' -not -path 'tests/lib/*' | LC_ALL=C sort")) do
    step(path, LUA .. " " .. quote(path))
end
step("tools/check_secrets.lua", LUA .. " tools/check_secrets.lua")
step("tools/release_check.lua", LUA .. " tools/release_check.lua")

local failed = {}
for _, s in ipairs(steps) do
    local ok, out = run(s.cmd)
    local last = out:gsub("%s+$", ""):match("([^\n]*)$") or ""
    print(("%s  %s%s"):format(ok and "ok  " or "FAIL", s.name, last ~= "" and ("  (" .. last .. ")") or ""))
    if not ok then
        failed[#failed + 1] = s.name
        io.write(out, "\n")
    end
end
if #failed > 0 then
    print(("%d of %d checks failed: %s"):format(#failed, #steps, table.concat(failed, ", ")))
    os.exit(1)
end
print(("all %d checks passed"):format(#steps))
