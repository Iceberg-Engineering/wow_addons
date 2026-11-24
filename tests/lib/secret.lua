-- Secret value mock for headless tests.
--
-- The game hands addon code "secret" values in combat and restricted content:
-- they can be passed to widgets (StatusBar:SetValue, FontString:SetText,
-- Region:SetAlphaFromBoolean) but not compared, used in maths, concatenated
-- or used as table keys. This mock makes every one of those that Lua 5.1 lets
-- us intercept raise an error, so tests fail the way the client would.
--
-- What Lua 5.1 can NOT intercept (see tools/check_secrets.lua for the lint
-- step that covers them):
--   * secret == 0 / secret ~= x     (__eq only runs between two tables)
--   * t[secret]                     (indexing another table with a secret key)
--   * if secret then                (truthiness)
--   * secret == "text" also compares false without error, so a missing
--     check shows up only through what the code does next: tests assert
--     the visible result (a text hidden, a timer not started).
--
-- type(secret) answers like the client: the type of the value behind it
-- ("string", "number", "boolean"), so `type(v) == "string"` is no secrecy
-- check. T.reset installs Secret.type as the global type.
--
-- Test helpers print secrets with T.show(), which never calls tostring.
--
-- secret == nil: whether the client lets addon code compare a secret with
-- nil is not known yet (the probe's "secret == nil" line, roadmap 1.4b,
-- answers it). Lua 5.1 never runs __eq against nil, so Secret.strictNil
-- models the stricter answer with a line hook instead: before each line of
-- a matching source file runs, it raises if a local or parameter that holds
-- a secret is compared with nil on that line (`v == nil`, `nil ~= v`).
-- Line-level: keep the issecretvalue check on an earlier line than the
-- comparison it guards, so the hook sees only comparisons that run.
--
-- Its blind spots (it reads the source line and the running function's
-- locals, nothing more):
--   * same-line assignment: in `local v = f(); if v == nil`, or any line
--     that sets the local and compares it, the hook runs before the line,
--     so it sees the old value (often nil, so nothing raised);
--   * upvalues and fields: `self.v == nil`, `t[k] == nil`, or a closure's
--     upvalue compared with nil are not locals, so they are not checked
--     (pass the value in as a parameter, as the probe does);
--   * call results: `f() == nil` compares a value no local holds;
--   * multi-line comparisons: `v` on one line and `== nil` on the next;
--   * short-circuits: `isSecret(v) or v == nil` on one line raises even
--     though the comparison never runs (a false alarm, not a miss);
--   * coroutines: debug.sethook sets the hook for the running coroutine
--     only, so code run in another coroutine is not checked.
-- The lint (tools/check_secrets.lua) and review cover the rest.

local Secret = {}
local rawtype = type

local mt = {}
local function deny(op)
    return function()
        error("attempt to " .. op .. " a secret value", 2)
    end
end
mt.__add, mt.__sub, mt.__mul, mt.__div = deny("do arithmetic on"), deny("do arithmetic on"), deny("do arithmetic on"), deny("do arithmetic on")
mt.__mod, mt.__pow, mt.__unm = deny("do arithmetic on"), deny("do arithmetic on"), deny("do arithmetic on")
mt.__concat = deny("concatenate")
mt.__lt, mt.__le = deny("compare"), deny("compare")
mt.__eq = deny("compare")
mt.__len = deny("take the length of")
mt.__call = deny("call")
mt.__index = function() error("attempt to index a secret value", 2) end
mt.__newindex = function() error("attempt to index a secret value", 2) end
mt.__tostring = function() error("attempt to convert a secret value to a string", 2) end
mt.__metatable = "secret"

local real = setmetatable({}, { __mode = "k" })

-- Wrap a plain value as a secret. The real value is kept for widget mocks.
function Secret.new(value)
    local s = newproxy and newproxy(true) or {}
    if rawtype(s) == "userdata" then
        local m = getmetatable(s)
        for k, v in pairs(mt) do m[k] = v end
    else
        setmetatable(s, mt)
    end
    real[s] = value
    return s
end

function Secret.is(v)
    return real[v] ~= nil or (rawtype(v) == "userdata" and getmetatable(v) == "secret")
end

-- type() as the client answers it for a secret: the hidden value's type.
function Secret.type(v)
    if real[v] ~= nil then return rawtype(real[v]) end
    return rawtype(v)
end

-- The value behind a secret, for widget mocks and assertions only.
function Secret.reveal(v)
    if Secret.is(v) then return real[v] end
    return v
end

-- Install the strict-nil hook for source files whose chunk name matches
-- the Lua pattern `filePattern` (for example "UnitBars%.lua$"). Returns a
-- function that removes it. A hook on every line: scope it to the checks
-- that need it.
local sources = {}
local function sourceLines(source)
    local lines = sources[source]
    if lines then return lines end
    lines = {}
    local f = source:sub(1, 1) == "@" and io.open(source:sub(2), "r")
    if f then
        for line in f:lines() do lines[#lines + 1] = (line:gsub("%-%-.*$", "")) end
        f:close()
    end
    sources[source] = lines
    return lines
end
local function comparedWithNil(code, name)
    local n = name:gsub("[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0")
    return code:find("%f[%w_]" .. n .. "%s*[=~]=%s*nil%f[^%w_]") ~= nil
        or code:find("%f[%w_]nil%s*[=~]=%s*" .. n .. "%f[^%w_]") ~= nil
end
function Secret.strictNil(filePattern)
    local previous = { debug.gethook() }
    debug.sethook(function(_, line)
        local info = debug.getinfo(2, "S")
        if not info or not info.source:find(filePattern) then return end
        local code = sourceLines(info.source)[line]
        if not code or not code:find("nil", 1, true) then return end
        local i = 1
        while true do
            local name, value = debug.getlocal(2, i)
            if not name then break end
            if Secret.is(value) and comparedWithNil(code, name) then
                error("attempt to compare a secret value with nil (" .. info.short_src .. ":" .. line .. ")", 2)
            end
            i = i + 1
        end
    end, "l")
    return function() debug.sethook(unpack(previous)) end
end

-- Returns v as a secret when `secret` is true, else v itself.
function Secret.maybe(secret, v)
    if secret then return Secret.new(v) end
    return v
end

return Secret
