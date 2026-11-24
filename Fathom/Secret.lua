-- The one secret-value check (docs/fathom/DESIGN.md, "Combat and secret
-- values"). Every Fathom module, and the standalone builds (the build copies
-- this file into each as Shared/Secret.lua), check a value the game hands
-- over through these, never through issecretvalue directly
-- (tools/check_secrets.lua fails on any other call).
--
-- Two rules hold in every function here:
--   - nil is tested with type(v) == "nil", never v == nil: type() answers
--     for a secret too (the hidden value's type, never "nil") and compares
--     nothing (R3.4);
--   - issecretvalue is never given nil: the API docs type its argument
--     Nilable = false.
-- On a client without issecretvalue nothing is secret.
--
-- Inside Fathom: Fathom.Secret, or host:Secret(). In a standalone build:
-- ns.Secret, or host:Secret(). Modules shared with a standalone (Chat, LFG,
-- Larder) use host:Secret().
--
-- Call it on the API's result, so the raw value is never named before it is
-- checked:
--   local n = Secret.Plain(C_Bank.FetchNumPurchasedBankTabs(t))
--   if n == 0 then ... end

local _, ns = ...

local Secret = {}
ns.Secret = Secret

-- True for a secret value; false for nil and for anything readable.
function Secret.IsSecret(v)
    if type(v) == "nil" or not issecretvalue then return false end
    return issecretvalue(v) and true or false -- secret-ok: the check itself
end
local isSecret = Secret.IsSecret

-- True for a value addon code may compare or use as a key: not nil, and
-- not secret.
function Secret.Readable(v)
    if type(v) == "nil" then return false end
    return not isSecret(v)
end

-- True when none of the values is secret. Nil is not secret, so nil passes
-- (unlike Readable): for callers that test nil themselves afterwards.
function Secret.NoneSecret(...)
    for i = 1, select("#", ...) do
        if isSecret((select(i, ...))) then return false end
    end
    return true
end

-- The value itself when it is readable, nil when it is secret (or nil).
function Secret.Plain(v)
    if isSecret(v) then return nil end
    return v
end

-- A readable number, or nil.
function Secret.Number(v)
    if isSecret(v) or type(v) ~= "number" then return nil end
    return v
end
