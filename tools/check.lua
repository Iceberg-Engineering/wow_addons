-- Every check CI runs, in one command. Run from the repo root:
--
--   lua5.1 tools/check.lua
--
-- Runs luacheck (when installed), every test suite (each tests/**/*.lua
-- that isn't under tests/lib), the secrets lint, the name check and the
-- release checks.
-- Prints one line per step and exits 1 if any failed; a failing step's
-- output is shown in full. New suites are picked up without editing this
-- file or CI.

local function quote(s)
    return "'" .. tostring(s):gsub("'", "'\\''") .. "'"
end

-- The interpreter this runs under (the lowest arg index), quoted.
local LUA = "lua5.1"
if arg then
    local i = -1
    while arg[i - 1] do i = i - 1 end
    if arg[i] then LUA = arg[i] end
end
LUA = quote(LUA)

local function succeeded(a, _, c)
    if type(a) == "number" then return a == 0 end -- Lua 5.1
    return a == true and (c == nil or c == 0)
end

local function lines(cmd)
    local out = {}
    local p = io.popen(cmd .. "; echo \"exit=$?\"")
    for line in p:lines() do out[#out + 1] = line end
    p:close()
    local status = table.remove(out)
    if status ~= "exit=0" then error("command failed: " .. cmd, 2) end
    return out
end

-- Run from the repo root wherever it was started from (tools/check.lua's
-- folder's parent).
local script = arg and arg[0] or "tools/check.lua"
local root = script:match("^(.*)/tools/[^/]+$") or (script:match("^tools/") and ".") or ".."
local here = io.open(root .. "/tools/check.lua")
if not here then
    io.stderr:write("run tools/check.lua from the repo (can't find the repo root)\n")
    os.exit(1)
end
here:close()
local CD = "cd " .. quote(root) .. " && "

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
local skipped = false
local function step(name, cmd) steps[#steps + 1] = { name = name, cmd = cmd } end

if succeeded(os.execute("command -v luacheck > /dev/null 2>&1")) then
    step("luacheck", CD .. "luacheck . --no-color -q")
elseif os.getenv("CI") then
    step("luacheck", "luacheck") -- CI must have it: fail rather than skip
else
    print("skip  luacheck (not installed)")
    skipped = true
end
local suites = lines(CD .. "find tests -name '*.lua' -not -path 'tests/lib/*' | LC_ALL=C sort")
if #suites == 0 then
    io.stderr:write("no test suites found under tests/\n")
    os.exit(1)
end
for _, path in ipairs(suites) do
    step(path, CD .. LUA .. " " .. quote(path))
end
step("tools/check_secrets.lua", CD .. LUA .. " tools/check_secrets.lua")
step("tools/check_name.lua", CD .. LUA .. " tools/check_name.lua")
step("tools/release_check.lua", CD .. LUA .. " tools/release_check.lua")

local failed = {}
for _, s in ipairs(steps) do
    local ok, out = run(s.cmd)
    -- A one-line summary: the last line, or for a Lua error its message
    -- (not the traceback's last line).
    local last = out:gsub("%s+$", ""):match("([^\n]*)$") or ""
    if not ok then
        for line in out:gmatch("[^\n]+") do
            if line:find(":") and not line:find("^%s") and not line:find("^stack traceback") then last = line break end
        end
    end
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
print(("all %d checks passed%s"):format(#steps, skipped and " (luacheck skipped: not installed)" or ""))
