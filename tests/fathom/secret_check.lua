-- The one secret-value check (roadmap R4.9, Fathom/Secret.lua): what each
-- function answers for a plain value, a secret and nil; that nil is never
-- handed to issecretvalue (the mock raises on it under strictIsSecret);
-- that both hosts give the same functions; and that every module's local
-- name for a check is the core's function, not a copy of its own.
local T = dofile("tests/lib/wow.lua")
local Secret = T.Secret

T.reset()
T.world.strictIsSecret = true
local F = T.loadAddon("Fathom")
local S = F.Secret
T.check(type(S) == "table", "Fathom.Secret is there")

local s1, sFalse, sNil = Secret.new(1), Secret.new(false), Secret.new("x")
local nilCalls = T.world.isSecretNilCalls

-- IsSecret
T.eq(S.IsSecret(s1), true, "IsSecret: a secret")
T.eq(S.IsSecret(sFalse), true, "IsSecret: a secret false")
T.eq(S.IsSecret(1), false, "IsSecret: a number")
T.eq(S.IsSecret(false), false, "IsSecret: false")
T.eq(S.IsSecret(nil), false, "IsSecret: nil is not secret")
-- Readable: not nil and not secret
T.eq(S.Readable(1), true, "Readable: a number")
T.eq(S.Readable(false), true, "Readable: false is a value")
T.eq(S.Readable(nil), false, "Readable: nil is not")
T.eq(S.Readable(s1), false, "Readable: a secret is not")
-- NoneSecret: nil passes
T.eq(S.NoneSecret(), true, "NoneSecret: no values")
T.eq(S.NoneSecret(1, nil, "a"), true, "NoneSecret: nil among plain values passes")
T.eq(S.NoneSecret(nil, nil), true, "NoneSecret: only nils pass")
T.eq(S.NoneSecret(1, nil, s1), false, "NoneSecret: a secret after a nil is found")
-- Plain: the value, or nil for a secret
T.eq(S.Plain(5), 5, "Plain: a number is itself")
T.eq(S.Plain(false), false, "Plain: false is itself")
T.eq(S.Plain(nil), nil, "Plain: nil stays nil")
T.eq(S.Plain(sFalse), nil, "Plain: a secret gives nil")
T.eq(select("#", S.Plain(nil)), 1, "Plain: one value back")
-- Number: a readable number, or nil
T.eq(S.Number(3), 3, "Number: a number")
T.eq(S.Number("3"), nil, "Number: a string is not")
T.eq(S.Number(nil), nil, "Number: nil")
T.eq(S.Number(s1), nil, "Number: a secret number gives nil")
T.eq(T.world.isSecretNilCalls, nilCalls, "issecretvalue never given nil")

-- A client without issecretvalue: nothing is secret.
local iss = _G.issecretvalue
_G.issecretvalue = nil
T.eq(S.IsSecret(1), false, "no issecretvalue: nothing is secret")
T.eq(S.Readable(1), true, "no issecretvalue: a value is readable")
T.eq(S.NoneSecret(1, nil), true, "no issecretvalue: none secret")
T.eq(S.Plain(2), 2, "no issecretvalue: Plain gives the value")
_G.issecretvalue = iss
T.world.strictIsSecret = false

-- Every module's local names are the core's functions (no copies), and
-- Fathom's host gives the same table.
T.reset()
_G.Settings = {
    RegisterCanvasLayoutCategory = function(frame, name) return { frame = frame, name = name } end,
    RegisterAddOnCategory = function() end,
}
T.installMinimap()
T.installDataBars()
T.installGameTooltips()
for _, m in ipairs({ "Fathom_Options", "Fathom_Bags", "Fathom_DataBars", "Fathom_Minimap", "Fathom_Skins",
    "Fathom_Tooltip", "Fathom_Units", "Fathom_LFG", "Fathom_Chat", "Fathom_Larder", "Fathom_Gear" }) do
    T.addon(m)
end
F = T.loadAddon("Fathom", { modulesOn = true })
T.login()
S = F.Secret
local A = T.world.addons
-- Load-on-demand modules, loaded as the game would.
for _, m in ipairs({ "Fathom_LFG", "Fathom_Chat", "Fathom_Larder", "Fathom_Gear" }) do
    if not T.world.loaded[m] then T.doLoad(m) end
    T.check(T.world.loaded[m], m .. " loaded")
end
T.eq(A.Fathom_Bags.ns.plain, S.Plain, "Bags' ns.plain is Fathom.Secret.Plain")
T.eq(A.Fathom_DataBars.ns.readable, S.Readable, "DataBars' ns.readable is Fathom.Secret.Readable")
T.eq(A.Fathom_DataBars.ns.number, S.Number, "DataBars' ns.number is Fathom.Secret.Number")
for _, m in ipairs({ "Fathom_Minimap", "Fathom_Skins", "Fathom_Tooltip", "Fathom_Gear" }) do
    T.eq(A[m].ns.readable, S.Readable, m .. "'s ns.readable is Fathom.Secret.Readable")
end
T.eq(F.UnitBars.IsSecret, S.IsSecret, "UnitBars.IsSecret is Fathom.Secret.IsSecret")
T.eq(F.UnitBars.Readable, S.Readable, "UnitBars.Readable is Fathom.Secret.Readable")
T.eq(A.Fathom_LFG.ns.Core.IsSecret, S.IsSecret, "LFG's Core.IsSecret is the core's")
T.eq(A.Fathom_Chat.ns.Capture.IsSecret, S.IsSecret, "Chat's Capture.IsSecret is the core's")
T.eq(A.Fathom_Chat.ns.host:Secret(), S, "Fathom's host gives Fathom.Secret")

-- The standalone builds ship the same file as Shared/Secret.lua.
for _, name in ipairs({ "Chinwag", "Huddle", "Larder" }) do
    T.reset()
    local ns = T.loadStandalone(name)
    T.check(type(ns.Secret) == "table" and type(ns.Secret.Plain) == "function", name .. ": Shared/Secret.lua is loaded")
    T.eq(ns.host:Secret(), ns.Secret, name .. ": its host gives it")
    T.eq(ns.Secret.Plain(Secret.new(1)), nil, name .. ": the same checks")
end
T.reset()
local hns = T.loadStandalone("Huddle")
T.eq(hns.Core.IsSecret, hns.Secret.IsSecret, "Huddle's Core.IsSecret is the shared one")

T.done("secret_check")
