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

-- Returns v as a secret when `secret` is true, else v itself.
function Secret.maybe(secret, v)
    if secret then return Secret.new(v) end
    return v
end

return Secret
