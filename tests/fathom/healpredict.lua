-- Heal prediction and absorbs (roadmap 3.3): the core's overlays
-- (Fathom.UnitBars.NewPrediction) on the party, raid and unit frames.
-- Secret values, where each piece lines up, the toggles and the events.
local T = dofile("tests/lib/wow.lua")
local Secret = T.Secret

local function setup(opts)
    opts = opts or {}
    _G.Settings = {
        RegisterCanvasLayoutCategory = function(frame, name) return { frame = frame, name = name } end,
        RegisterAddOnCategory = function() end,
    }
    _G.GameTooltip = T.newObject("GameTooltip", "GameTooltip")
    _G.PartyFrame = T.newObject("Frame", "PartyFrame", UIParent)
    _G.CompactRaidFrameManager = T.newObject("Frame", "CompactRaidFrameManager", UIParent)
    _G.CompactRaidFrameContainer = T.newObject("Frame", "CompactRaidFrameContainer", UIParent)
    if opts.oldClient then
        -- A client without the calculator: the plain getters only.
        _G.CreateUnitHealPredictionCalculator = nil
        _G.UnitGetDetailedHealPrediction = nil
    end
    -- A calculator that goes wrong: each given the mock's own to wrap.
    if opts.calculator then
        _G.CreateUnitHealPredictionCalculator = opts.calculator(_G.CreateUnitHealPredictionCalculator)
    end
    if opts.detailed then
        _G.UnitGetDetailedHealPrediction = opts.detailed(_G.UnitGetDetailedHealPrediction)
    end
    T.world.units.player = { name = "Tester", class = "PRIEST", isPlayer = true, health = 800, maxHealth = 1000,
        power = 500, maxPower = 1000, powerType = 0, level = 60, role = "HEALER" }
    T.world.player.role = "HEALER"
    T.addon("Fathom_Options")
    T.addon("Fathom_Group")
    T.addon("Fathom_Units")
end

---------------------------------------------------------------------------
-- The secret mock has teeth: maths and comparisons on a secret raise
---------------------------------------------------------------------------

local s = Secret.new(5)
T.raises(function() return s + 1 end, "arithmetic", "a secret refuses addition")
T.raises(function() return 1 - s end, "arithmetic", "and subtraction from it")
T.raises(function() return s * 2 end, "arithmetic", "and multiplication")
T.raises(function() return s / 2 end, "arithmetic", "and division")
T.raises(function() return -s end, "arithmetic", "and negation")
T.raises(function() return s < 3 end, "compare", "a secret refuses ordering against a number")
T.raises(function() return 3 <= s end, "compare", "from either side")
T.raises(function() return s < Secret.new(3) end, "compare", "and against another secret")
T.raises(function() return s == Secret.new(5) end, "compare", "two secrets refuse equality")
T.raises(function() return "x" .. s end, "concatenate", "a secret refuses concatenation")
T.raises(function() return tostring(s) end, "string", "and tostring")
T.raises(function() return math.min(s, 3) end, nil, "math.min refuses a secret")

setup()
local F = T.loadAddon("Fathom", { modulesOn = true })
T.login()
T.eq(F.Modules.state.Group.status, "loaded", "Group loads")
T.eq(F.Modules.state.Units.status, "loaded", "Units loads")
local ns = T.world.addons.Fathom_Group.ns
local host = ns.host
local db = host:GetDB()
local UnitBars = Fathom.UnitBars

-- A party: you and a tank.
T.world.units.party1 = { name = "Tankard", class = "WARRIOR", isPlayer = true, health = 600, maxHealth = 1000,
    power = 20, maxPower = 100, powerType = 1, level = 60, role = "TANK",
    heals = 200, myHeals = 50, absorbs = 400, healAbsorbs = 100 }
T.world.groupSize = 2
T.fire("GROUP_ROSTER_UPDATE")
T.runStateDrivers()
local function buttonFor(unit, kind)
    for _, b in ipairs(ns.kindButtons[kind or "party"]) do if b.unit == unit then return b end end
end
local tank = buttonFor("party1")
T.check(tank ~= nil and tank.frame:IsVisible(), "the tank's party frame shows")
local p = tank.predict
T.check(p ~= nil, "every button has the overlays")

---------------------------------------------------------------------------
-- Defaults and structure
---------------------------------------------------------------------------

-- One set for party and raid.
T.eq(db.heals, true, "incoming heals on by default")
T.eq(db.splitHeals, false, "one colour for all heals by default")
T.eq(db.absorbs, true, "absorbs on by default")
T.eq(db.healAbsorbs, true, "heal absorbs on by default")
local health = tank.health
local fill = health:GetStatusBarTexture()
T.eq(health:DoesClipChildren(), true, "the health bar clips its children: nothing draws past its ends")
for _, name in ipairs({ "mine", "others", "absorb", "healAbsorb" }) do
    local bar = p[name]
    T.eq(bar:GetObjectType(), "StatusBar", name .. " is a StatusBar (it takes secret values)")
    T.eq(bar:GetParent(), health, name .. " is a child of the health bar (clipped by it)")
    T.eq(bar:GetWidth(), db.party.width - 2, name .. " is as wide as the health bar, from the settings")
    T.check(bar.scripts.OnUpdate == nil, name .. " has no OnUpdate")
end
-- The chain: each from the end of the fill before it.
local function pointOf(region, i)
    local pt = region.points[i or 1]
    return pt and pt[1], pt and pt[2], pt and pt[3]
end
local a, rel, b = pointOf(p.mine)
T.check(a == "TOPLEFT" and rel == fill and b == "TOPRIGHT", "your heals start at the end of the health fill")
a, rel, b = pointOf(p.mine, 2)
T.check(a == "BOTTOMLEFT" and rel == fill and b == "BOTTOMRIGHT", "and run its full height")
a, rel, b = pointOf(p.others)
T.check(a == "TOPLEFT" and rel == p.mine:GetStatusBarTexture() and b == "TOPRIGHT", "others' heals after yours")
a, rel, b = pointOf(p.absorb)
T.check(a == "TOPLEFT" and rel == p.others:GetStatusBarTexture() and b == "TOPRIGHT", "absorbs after the heals")
a, rel, b = pointOf(p.healAbsorb)
T.check(a == "TOPRIGHT" and rel == fill and b == "TOPRIGHT", "heal absorbs end where the health fill ends")
T.eq(p.healAbsorb:GetReverseFill(), true, "and fill back over it")
a, rel, b = pointOf(p.glow)
T.check(a == "TOPRIGHT" and rel == health and b == "TOPRIGHT", "the glow sits at the health bar's right end")
T.eq(p.glow:GetWidth(), UnitBars.GLOW_WIDTH, "a thin line")
T.eq(p.glow:GetParent(), p.absorb, "on the absorb bar, so it hides with it")
-- R3.7: shapes as well as colours. A 1 px line ends the health fill (on
-- your heals' bar, so it hides with the overlays), another ends yours
-- when split; absorbs and heal absorbs are patterned with the game's
-- textures, tiled, over their own fill only.
a, rel, b = pointOf(p.healthEdge)
T.check(a == "TOPRIGHT" and rel == fill and b == "TOPRIGHT", "the health edge ends the health fill")
a, rel, b = pointOf(p.healthEdge, 2)
T.check(a == "BOTTOMRIGHT" and rel == fill and b == "BOTTOMRIGHT", "over its full height")
T.eq(p.healthEdge:GetParent(), p.mine, "on your heals' bar, so it hides with the overlays")
T.eq(p.healthEdge:GetWidth(), F.theme.edge, "as wide as the theme's edge")
a, rel = pointOf(p.splitEdge)
T.check(a == "TOPRIGHT" and rel == p.mine:GetStatusBarTexture(), "the split edge ends your heals")
T.eq(p.splitEdge:GetParent(), p.others, "on others' bar")
T.eq(p.splitEdge:IsShown(), false, "hidden while heals are not split")
a, rel, b = pointOf(p.healsEdge)
T.check(a == "TOPRIGHT" and rel == p.others:GetStatusBarTexture() and b == "TOPRIGHT", "the heals edge ends all heals")
T.eq(p.healsEdge:GetParent(), p.absorb, "on the absorb bar, so it hides with it")
T.eq(p.healsEdge:GetWidth(), F.theme.edge, "as wide as the theme's edge")
for _, pair in ipairs({ { "absorbHatch", "absorb" }, { "healAbsorbHatch", "healAbsorb" } }) do
    local tex, bar = p[pair[1]], p[pair[2]]
    T.eq(tex:GetParent(), bar, pair[1] .. " on its bar")
    a, rel = pointOf(tex)
    T.check(a == "ALL" and rel == bar:GetStatusBarTexture(), pair[1] .. " covers its fill only")
    T.eq(tex.texture, UnitBars.SHIELD_FILE, pair[1] .. ": the game's shield overlay where the atlas isn't known")
    T.check(tex.wrapH == "REPEAT" and tex.wrapV == "REPEAT" and tex.horizTile and tex.vertTile, pair[1] .. " tiled")
    T.eq(tex.layer, "OVERLAY", pair[1] .. " over the fill")
end
T.eq(p.healthEdge.color[1], F.theme.bg[1], "the edge in the theme's bg")
T.eq(p.healthEdge.color[4], 1, "opaque")
T.eq(p.splitEdge.color[1], F.theme.bg[1], "the split edge in bg")
T.eq(p.healsEdge.color[1], F.theme.bg[1], "the heals edge in bg")
T.eq(p.absorbHatch.color[1], F.theme.bg[1], "absorb stripes in bg")
T.eq(p.healAbsorbHatch.color[1], F.theme.text[1], "heal absorb hatching in text")
-- The overlays draw under the texts.
T.check(tank.name:GetParent():GetFrameLevel() > health:GetFrameLevel() + 1, "names stay above the overlays")
-- Events for its own unit only.
for _, e in ipairs(UnitBars.PREDICTION_EVENTS) do
    local reg = tank.events.events[e]
    T.check(type(reg) == "table" and reg[1] == "party1" and reg[2] == nil, e .. " registered for party1 only")
end
T.check(type(tank.events.events.UNIT_MAXHEALTH) == "table", "UNIT_MAXHEALTH too")
T.eq(T.world.calculatorsMade, 1, "one calculator shared by every bar")
T.eq(UnitBars.calculatorDropped, nil, "and in use: no reason to drop it")
-- Its modes set to draw as the game's own frames do. The game's defaults
-- (the mock's) are those same choices, so the setter calls are checked too.
local calc = T.world.calculator
for _, field in ipairs({ "damageAbsorbClamp", "healAbsorbClamp", "healAbsorbMode", "incomingHealClamp" }) do
    T.check(calc.set[field], "mode set by Fathom, not left to the default: " .. field)
end
T.check(not calc.set.maximumHealth, "the maximum health mode not set")
T.eq(calc:GetDamageAbsorbClampMode(), Enum.UnitDamageAbsorbClampMode.MissingHealth,
    "absorbs clamped to the health missing after incoming heals")
T.eq(calc:GetHealAbsorbClampMode(), Enum.UnitHealAbsorbClampMode.CurrentHealth, "heal absorbs to the health there is")
T.eq(calc:GetHealAbsorbMode(), Enum.UnitHealAbsorbMode.ReducedByIncomingHeals,
    "heal absorbs less incoming heals (hidden once heals cover them)")
T.eq(calc:GetIncomingHealClampMode(), Enum.UnitIncomingHealClampMode.MissingHealth, "heals clamped to the missing health")
T.eq(calc:GetMaximumHealthMode(), T.world.calculatorDefaults.maximumHealth, "the maximum health mode left alone")

---------------------------------------------------------------------------
-- Where things land: a small layout resolver over the mock's anchors
---------------------------------------------------------------------------

-- Horizontal extents in health bar pixels (0 is its left edge). A bar's
-- fill is width * value / max, from the left, or from the right when it
-- fills in reverse.
local W = db.party.width - 2
local function frac(bar)
    local lo, hi, v = bar.min or 0, bar.max or 1, bar.value or 0
    if hi <= lo then return 0 end
    return math.max(0, math.min(1, (v - lo) / (hi - lo)))
end
local range
local function fillRange(bar)
    local l, r = range(bar)
    local w = (r - l) * frac(bar)
    if bar.reverseFill then return r - w, r end
    return l, l + w
end
function range(region)
    if region == health then return 0, W end
    if region.kind == "Texture" and region.parent and region.parent:GetObjectType() == "StatusBar"
        and region.parent.barTexture == region then
        return fillRange(region.parent)
    end
    local pt = region.points[1]
    if pt[1] == "ALL" then return range(pt[2]) end
    local _, rl = range(pt[2])
    if pt[1] == "TOPRIGHT" then return rl - region.width, rl end -- right edge on its anchor's right
    return rl, rl + region.width -- left edge on its anchor's right
end
local function visible(region)
    local l, r = fillRange(region)
    l, r = math.max(l, 0), math.min(r, W)
    if r < l then r = l end
    return l, r
end
local function near(x, y) return math.abs(x - y) < 0.001 end
local function at(px) return W * px / 1000 end

-- Out of combat, split off: health 600 of 1000, heals 200 (50 yours),
-- absorbs 400, heal absorbs 100. The game reduces heals and heal absorbs
-- by each other (ReducedByIncomingHeals): 100 of heals, no heal absorb.
local hl, hr = fillRange(health)
T.check(near(hl, 0) and near(hr, at(600)), "health fill: 0 to 600")
local l, r = visible(p.mine)
T.check(near(l, at(600)) and near(r, at(600)), "split off: your bar empty")
l, r = visible(p.others)
T.check(near(l, at(600)) and near(r, at(700)), ("heals less the heal absorb, 600 to 700 (got %.1f to %.1f)"):format(l, r))
T.eq(p.others.barColor[1], F.theme.heal[1], "in the heal colour")
l, r = visible(p.absorb)
T.check(near(l, at(700)) and near(r, W), ("the absorb from 700 to the bar's end (got %.1f to %.1f)"):format(l, r))
T.eq(p.absorb.value, 300, "the calculator gives only the 300 missing after heals (as the game's frames draw it)")
T.eq(p.glow:GetAlpha(), 1, "the absorb doesn't fit: the glow lights up")
l, r = visible(p.healAbsorb)
T.check(near(l, r), ("200 of heals cover the heal absorb of 100: none drawn (got %.1f to %.1f)"):format(l, r))
T.check(p.mine:IsShown() and p.others:IsShown() and p.absorb:IsShown() and p.healAbsorb:IsShown(), "all shown")

-- Split on.
db.splitHeals = true
ns.Apply(); T.runStateDrivers()
-- How the game divides the heal absorb's cut between yours and others'
-- isn't documented: only that yours are no more than all, and that both
-- together end where all heals end.
l = visible(p.mine)
T.check(near(l, at(600)), "split: yours from the health's end")
_, r = visible(p.others)
T.check(near(r, at(700)), "others' after yours, ending at 700 with all heals")
T.check(p.mine.value <= 100, "yours no more than all heals (100)")
T.eq(p.others.barColor[1], F.theme.healOther[1], "others' in their own colour")
T.eq(p.mine.barColor[1], F.theme.heal[1], "yours in the heal colour")
l = visible(p.absorb)
T.check(near(l, at(700)), "the absorb still after all heals")
-- R3.7: the edges land where the pieces meet.
local el, er = range(p.healthEdge)
T.check(near(er, at(600)) and near(el, at(600) - F.theme.edge), "the health edge: the last pixel of the health fill")
T.eq(p.splitEdge:IsShown(), true, "split: the split edge shows")
local _, mr = visible(p.mine)
_, er = range(p.splitEdge)
T.check(near(er, mr), "at the end of your heals")
local _, or_ = visible(p.others)
el, er = range(p.healsEdge)
T.check(near(er, or_) and near(el, or_ - F.theme.edge), "the heals edge: the last pixel of all heals, where the absorb starts")
el, er = range(p.absorbHatch)
l, r = visible(p.absorb)
T.check(near(el, l) and near(er, r), "the absorb stripes cover exactly the absorb")
-- Textures and colours are set on theme changes, never per update.
local touched = 0
local regions = { p.healthEdge, p.splitEdge, p.healsEdge, p.absorbHatch, p.healAbsorbHatch }
local saved = {}
local STUBBED = { "SetTexture", "SetAtlas", "SetVertexColor", "SetWidth", "SetHorizTile", "SetVertTile", "SetPoint",
    "SetAllPoints", "Show", "Hide" }
for i, region in ipairs(regions) do
    saved[i] = {}
    for _, m in ipairs(STUBBED) do
        saved[i][m] = rawget(region, m) -- nil: the mock's own method
        region[m] = function() touched = touched + 1 end
    end
end
for _, e in ipairs({ "UNIT_HEALTH", "UNIT_HEAL_PREDICTION", "UNIT_ABSORB_AMOUNT_CHANGED", "UNIT_HEAL_ABSORB_AMOUNT_CHANGED", "UNIT_MAXHEALTH" }) do
    T.fire(e, "party1")
    T.nextFrame()
end
T.eq(touched, 0, "no edge or pattern touched on health and prediction updates")
for i, region in ipairs(regions) do
    for _, m in ipairs(STUBBED) do region[m] = saved[i][m] end
end
-- Where the client knows the game's atlases, they are used (as
-- SetTextureWithAddressModeOptions does), wrapped and tiled.
_G.C_Texture = { GetAtlasInfo = function(name)
    if name == UnitBars.SHIELD_ATLAS or name == UnitBars.HEAL_ABSORB_ATLAS then return { width = 32, height = 32 } end
end }
local q = UnitBars.NewPrediction(UnitBars.NewBar(UIParent))
T.eq(q.absorbHatch.atlas, UnitBars.SHIELD_ATLAS, "the shield atlas where the client has it")
T.eq(q.healAbsorbHatch.atlas, UnitBars.HEAL_ABSORB_ATLAS, "the heal absorb atlas")
T.check(q.healAbsorbHatch.wrapH == "REPEAT" and q.healAbsorbHatch.wrapV == "REPEAT" and q.healAbsorbHatch.horizTile,
    "wrapped and tiled")
_G.C_Texture = nil

-- A shield that fits: no glow.
T.world.units.party1.absorbs = 100
T.fire("UNIT_ABSORB_AMOUNT_CHANGED", "party1")
T.nextFrame()
l, r = visible(p.absorb)
T.check(near(l, at(700)) and near(r, at(800)), "a shield of 100: 700 to 800")
T.eq(p.glow:GetAlpha(), 0, "fits: no glow")
-- Health changes: the overlays follow the fill with no update of their own
-- (they are anchored to it); the glow is checked again.
T.world.units.party1.health = 850
T.fire("UNIT_HEALTH", "party1")
T.nextFrame()
l = visible(p.mine)
_, r = visible(p.others)
T.check(near(l, at(850)) and near(r, at(950)), "healed to 850: the heals move along")
T.eq(p.glow:GetAlpha(), 1, "and now the shield doesn't fit: glow")
T.world.units.party1.health = 600
T.fire("UNIT_HEALTH", "party1")
T.nextFrame()
T.eq(p.glow:GetAlpha(), 0, "back to 600: no glow")
-- Max health changes: every overlay's range follows.
T.world.units.party1.maxHealth = 2000
T.fire("UNIT_MAXHEALTH", "party1")
T.nextFrame()
for _, name in ipairs({ "mine", "others", "absorb", "healAbsorb" }) do
    T.eq(p[name].max, 2000, name .. " range follows max health")
end
T.world.units.party1.maxHealth = 1000
T.fire("UNIT_MAXHEALTH", "party1")
T.nextFrame()
-- Heals change.
T.world.units.party1.heals, T.world.units.party1.myHeals = 0, 0
T.fire("UNIT_HEAL_PREDICTION", "party1")
T.nextFrame()
l, r = visible(p.others)
T.check(near(l, r), "no heals: nothing drawn")
l = visible(p.absorb)
T.check(near(l, at(600)), "the absorb starts at the health fill's end")
T.world.units.party1.heals, T.world.units.party1.myHeals = 200, 50
T.fire("UNIT_HEAL_PREDICTION", "party1")
T.nextFrame()
T.world.units.party1.healAbsorbs = 300
T.fire("UNIT_HEAL_ABSORB_AMOUNT_CHANGED", "party1")
T.nextFrame()
l, r = visible(p.healAbsorb)
T.check(near(l, at(500)) and near(r, at(600)), "heal absorb 300 less 200 of heals: 500 to 600")
_, r = visible(p.others)
T.check(near(r, at(600)), "and the heals all used up by it: none drawn")
T.world.units.party1.heals, T.world.units.party1.myHeals = 0, 0
T.fire("UNIT_HEAL_PREDICTION", "party1")
T.nextFrame()
l, r = visible(p.healAbsorb)
T.check(near(l, at(300)) and near(r, at(600)), "no heals coming: the whole 300, 300 to 600")
T.world.units.party1.heals, T.world.units.party1.myHeals = 200, 50
T.fire("UNIT_HEAL_PREDICTION", "party1")
T.nextFrame()
T.world.units.party1.healAbsorbs = 100
T.fire("UNIT_HEAL_ABSORB_AMOUNT_CHANGED", "party1")
T.nextFrame()

---------------------------------------------------------------------------
-- In combat: every amount secret, straight to the bars
---------------------------------------------------------------------------

T.enterCombat()
T.world.units.party1.absorbs = 400
T.fire("UNIT_ABSORB_AMOUNT_CHANGED", "party1")
T.fire("UNIT_HEAL_PREDICTION", "party1")
T.fire("UNIT_HEAL_ABSORB_AMOUNT_CHANGED", "party1")
T.fire("UNIT_HEALTH", "party1")
T.fire("UNIT_MAXHEALTH", "party1")
T.nextFrame()
for _, name in ipairs({ "mine", "others", "absorb", "healAbsorb" }) do
    T.check(p[name].secretAspects.BarValue, name .. " was given secret values (and no error)")
end
T.check(Secret.is(p.absorb:GetValue()), "reading the absorb bar back gives a secret")
T.check(p.glow.secretAspects.Alpha, "the glow's alpha comes from the game's secret answer")
T.eq(p.glow.alpha, 1, "which says the shield doesn't fit")
l = visible(p.mine)
_, r = visible(p.others)
T.check(near(l, at(600)) and near(r, at(700)), "split in combat, by the game's calculator: 600 to 700 in all")
l = visible(p.absorb)
T.check(near(l, at(700)), "the absorb lines up the same in combat")
T.eq(#T.world.secureCalls, 0, "no protected calls")
T.leaveCombat()

---------------------------------------------------------------------------
-- R3.4: no secret compared with nil, on a client that refuses it
---------------------------------------------------------------------------

-- The strict-nil hook has teeth: a file that compares a secret with nil
-- raises, one that checks issecretvalue first doesn't.
local strictPath = os.tmpname() .. "_strictnil.lua"
local sf = assert(io.open(strictPath, "w"))
sf:write("local bad, good = {}, {}\n",
    "function bad.eq(v) return v == nil end\n",
    "function bad.ne(v) return nil ~= v end\n",
    "function good.eq(v)\n",
    "    if issecretvalue(v) then return false end\n",
    "    return v == nil\n",
    "end\n",
    "return bad, good\n")
sf:close()
local bad, good = assert(loadfile(strictPath))()
local unhook = Secret.strictNil("_strictnil%.lua$")
T.raises(function() return bad.eq(Secret.new(1)) end, "compare a secret value with nil", "strict: secret == nil raises")
T.raises(function() return bad.ne(Secret.new(false)) end, "compare a secret value with nil", "strict: nil ~= secret raises")
T.eq(bad.eq(nil), true, "strict: a plain nil still compares")
T.eq(good.eq(Secret.new(1)), false, "strict: checked first, no error")
unhook()
os.remove(strictPath)
T.eq(bad.eq(Secret.new(1)), false, "the hook removed: Lua 5.1 compares a secret with nil quietly")

-- Fathom's own checks, with the hook on.
unhook = Secret.strictNil("UnitBars%.lua$")
T.eq(UnitBars.Readable(Secret.new(1)), false, "Readable: a secret number is not readable, and no error")
T.eq(UnitBars.Readable(Secret.new(false)), false, "nor a secret boolean")
T.eq(UnitBars.Readable(nil), false, "nil is not readable")
T.eq(UnitBars.Readable(0), true, "a plain number is")
T.eq(UnitBars.IsSecret(Secret.new(1)), true, "IsSecret: a secret")
T.eq(UnitBars.IsSecret(nil), false, "IsSecret: nil is not")
-- In combat every amount and the glow's answer are secret.
UnitBars.calculatorError, UnitBars.gettersError = nil, nil
T.enterCombat()
T.fire("UNIT_HEAL_PREDICTION", "party1")
T.fire("UNIT_ABSORB_AMOUNT_CHANGED", "party1")
T.fire("UNIT_HEAL_ABSORB_AMOUNT_CHANGED", "party1")
T.fire("UNIT_HEALTH", "party1")
local drew, drawErr = pcall(T.nextFrame)
T.check(drew, "strict: a redraw in combat raises nothing (" .. T.show(drawErr) .. ")")
T.eq(UnitBars.calculatorError, nil, "strict: the calculator's read never failed")
T.eq(UnitBars.gettersError, nil, "and the getters were never needed")
T.eq(UnitBars.calculatorFailures, 0, "no failed calls counted")
l = visible(p.mine)
_, r = visible(p.others)
T.check(near(l, at(600)) and near(r, at(700)), "strict: split in combat by the calculator, 600 to 700")
T.check(p.mine.secretAspects.BarValue and p.others.secretAspects.BarValue, "yours and others' given as secrets")
T.check(p.glow.secretAspects.Alpha, "strict: the glow's secret answer goes straight to SetAlphaFromBoolean")
T.eq(p.glow.alpha, 1, "which lights it")
-- Directly, a full redraw.
drew, drawErr = pcall(p.Update, p, "party1", db, true)
T.check(drew, "strict: a full redraw in combat raises nothing (" .. T.show(drawErr) .. ")")
T.eq(UnitBars.calculatorError, nil, "strict: still no failed read")
T.leaveCombat()
unhook()

-- issecretvalue is never given nil (the API docs type its argument
-- Nilable = false): the mock raises on nil while strictIsSecret is set.
T.world.strictIsSecret = true
T.raises(function() return issecretvalue(nil) end, "bad argument #1", "the strict mock refuses issecretvalue(nil)")
local nilCalls = T.world.isSecretNilCalls
T.eq(UnitBars.IsSecret(nil), false, "IsSecret(nil) answers without asking issecretvalue")
T.eq(UnitBars.Readable(nil), false, "Readable(nil) too")
drew, drawErr = pcall(p.Update, p, "party1", db, true)
T.check(drew, "strict issecretvalue: a redraw out of combat raises nothing (" .. T.show(drawErr) .. ")")
T.enterCombat()
drew, drawErr = pcall(p.Update, p, "party1", db, true)
T.check(drew, "strict issecretvalue: a redraw in combat raises nothing (" .. T.show(drawErr) .. ")")
T.leaveCombat()
T.eq(T.world.isSecretNilCalls, nilCalls, "the prediction path never gave issecretvalue nil")
T.world.strictIsSecret = false

---------------------------------------------------------------------------
-- Hidden buttons skip their events (3.2); OnShow catches up
---------------------------------------------------------------------------

ns.header:Hide()
T.check(not tank.frame:IsVisible(), "party frames hidden")
local calls = T.world.predictionCalls
T.world.units.party1.absorbs = 50
T.fire("UNIT_ABSORB_AMOUNT_CHANGED", "party1")
T.fire("UNIT_HEAL_PREDICTION", "party1")
T.fire("UNIT_HEALTH", "party1")
T.nextFrame()
T.eq(T.world.predictionCalls, calls, "a hidden button asks the game for nothing")
ns.header:Show()
T.check(T.world.predictionCalls > calls, "shown again: it catches up")
l, r = visible(p.absorb)
T.check(near(l, at(700)) and near(r, at(750)), "with the new absorb")

-- Event cost: one call to the game per prediction event, and only for its
-- own unit.
T.world.units.party2 = { name = "Stabby", class = "ROGUE", isPlayer = true, health = 400, maxHealth = 800, role = "DAMAGER" }
T.world.groupSize = 3
T.fire("GROUP_ROSTER_UPDATE")
calls = T.world.predictionCalls
T.fire("UNIT_HEAL_PREDICTION", "party1")
T.nextFrame()
T.eq(T.world.predictionCalls - calls, 1, "one event for one unit: one call to the game")

---------------------------------------------------------------------------
-- Toggles
---------------------------------------------------------------------------

db.heals = false
ns.Apply(); T.runStateDrivers()
l, r = visible(p.others)
T.check(near(l, r), "incoming heals off: none drawn")
l = visible(p.absorb)
T.check(near(l, at(600)), "absorbs then start at the health fill's end")
db.heals = true
db.absorbs = false
ns.Apply(); T.runStateDrivers()
T.check(not p.absorb:IsShown(), "absorbs off: hidden, glow with them")
-- Heals are clamped to the missing health: a health change redraws them
-- with absorbs off too. (No heal absorb here: all 200 heals count.)
T.world.units.party1.healAbsorbs = 0
T.fire("UNIT_HEAL_ABSORB_AMOUNT_CHANGED", "party1")
T.nextFrame()
T.world.units.party1.health = 900
T.fire("UNIT_HEALTH", "party1")
T.nextFrame()
l = visible(p.mine)
_, r = visible(p.others)
T.check(near(l, at(900)) and near(r, W), ("at 900, 100 of the 200 heals fit (got %.1f to %.1f)"):format(l, r))
T.eq(p.mine.value + p.others.value, 100, "the game's answer worked out again: 100 of heals fit")
T.world.units.party1.health = 700
T.fire("UNIT_HEALTH", "party1")
T.nextFrame()
l = visible(p.mine)
_, r = visible(p.others)
T.check(near(l, at(700)) and near(r, at(900)), ("damage to 700: the heal bar grows to all 200 (got %.1f to %.1f)"):format(l, r))
T.eq(p.mine.value + p.others.value, 200, "all 200 again")
T.world.units.party1.health = 600
T.fire("UNIT_HEALTH", "party1")
T.nextFrame()
T.world.units.party1.healAbsorbs = 100
T.fire("UNIT_HEAL_ABSORB_AMOUNT_CHANGED", "party1")
T.nextFrame()
db.absorbs = true
db.healAbsorbs = false
ns.Apply(); T.runStateDrivers()
T.check(not p.healAbsorb:IsShown(), "heal absorbs off: hidden")
T.check(p.absorb:IsShown(), "absorbs back")
-- Everything off: no overlays and no prediction events.
db.heals, db.absorbs = false, false
ns.Apply(); T.runStateDrivers()
for _, name in ipairs({ "mine", "others", "absorb", "healAbsorb" }) do
    T.check(not p[name]:IsShown(), name .. " hidden with everything off")
end
for _, e in ipairs(UnitBars.PREDICTION_EVENTS) do
    T.check(tank.events.events[e] == nil, e .. " not registered with everything off")
end
T.check(tank.events.events.UNIT_HEALTH ~= nil, "health events stay")
calls = T.world.predictionCalls
T.fire("UNIT_MAXHEALTH", "party1")
T.nextFrame()
T.eq(T.world.predictionCalls, calls, "and nothing asked of the game")
db.heals, db.absorbs, db.healAbsorbs, db.splitHeals = true, true, true, false
ns.Apply(); T.runStateDrivers()
T.check(type(tank.events.events.UNIT_HEAL_PREDICTION) == "table", "back on: registered again")
T.check(p.absorb:IsShown(), "and shown")

-- Theme: the colours follow it.
F.Themes.Set("neutral")
T.eq(p.others.barColor[1], F.theme.heal[1], "a new theme: heal colour")
T.eq(p.absorb.barColor[1], F.theme.absorb[1], "absorb colour")
T.eq(p.healAbsorb.barColor[1], F.theme.healAbsorb[1], "heal absorb colour")
T.eq(p.glow.color[1], F.theme.absorb[1], "glow in the absorb colour")
T.eq(p.glow.color[4], 1, "at full strength")
T.eq(p.healthEdge.color[1], F.theme.bg[1], "a new theme: the edge in its bg")
T.eq(p.splitEdge.color[1], F.theme.bg[1], "the split edge too")
T.eq(p.healsEdge.color[1], F.theme.bg[1], "and the heals edge")
T.eq(p.healAbsorbHatch.color[1], F.theme.text[1], "the heal absorb hatching in its text")
F.Themes.Set("raidsage")
for _, token in ipairs({ "heal", "healOther", "absorb", "healAbsorb" }) do
    T.check(type(F.Themes.builtin.raidsage[token]) == "table" and type(F.Themes.builtin.neutral[token]) == "table",
        token .. " in both built-in themes")
end

-- Width follows the size settings.
db.party.width = 200
ns.Apply(); T.runStateDrivers()
T.eq(p.absorb:GetWidth(), 198, "a wider frame: wider overlays")
db.party.width = 120
ns.Apply(); T.runStateDrivers()

-- No unit: overlays cleared.
T.world.units.party2 = nil
T.world.groupSize = 2
T.fire("GROUP_ROSTER_UPDATE")
local spare
for _, bt in ipairs(ns.kindButtons.party) do if bt.unit == nil and bt.predict.absorb.value ~= nil then spare = bt end end
if spare then T.check(not spare.predict.absorb:IsShown(), "a button with no unit shows no overlays") end

---------------------------------------------------------------------------
-- Raid buttons follow the same settings
---------------------------------------------------------------------------

T.world.units.party1 = nil
for i = 1, 10 do
    T.world.units["raid" .. i] = { name = i == 1 and "Tester" or ("Member" .. i), class = "MAGE", isPlayer = true,
        health = 500, maxHealth = 1000, role = "DAMAGER", heals = 100, myHeals = 100, absorbs = 50, healAbsorbs = 0 }
end
T.world.raid, T.world.groupSize = true, 10
T.fire("GROUP_ROSTER_UPDATE")
T.runStateDrivers()
local r3 = buttonFor("raid3", "raid")
T.check(r3 ~= nil and r3.frame:IsVisible(), "a raid button shows")
T.eq(r3.predict.absorb:GetWidth(), db.raid.width - 2, "raid overlays as wide as the raid health bar")
T.eq(r3.predict.absorb.value, 50, "the raid button's absorb")
db.absorbs = false
ns.Apply(); T.runStateDrivers()
T.check(not r3.predict.absorb:IsShown(), "absorbs off on the raid frames too")
db.absorbs = true
ns.Apply(); T.runStateDrivers()

---------------------------------------------------------------------------
-- Unit frames: player, target and focus share the overlays
---------------------------------------------------------------------------

local uns = T.world.addons.Fathom_Units.ns
local udb = uns.host:GetDB()
local pf = uns.frames.player
T.check(pf.predict ~= nil, "the player frame has the overlays")
T.check(uns.frames.target.predict ~= nil and uns.frames.focus.predict ~= nil, "target and focus too")
T.check(uns.frames.targettarget.predict == nil and uns.frames.pet.predict == nil, "target of target and pet don't")
T.eq(pf.predict.absorb:GetWidth(), udb.player.width - 2, "as wide as the player's health bar")
T.eq(pf.health:DoesClipChildren(), true, "the player's health bar clips them")
local reg = pf.events.events.UNIT_HEAL_PREDICTION
T.check(type(reg) == "table" and reg[1] == "player" and reg[2] == "vehicle", "player prediction events, the vehicle too")
T.world.units.player.absorbs = 150
T.fire("UNIT_ABSORB_AMOUNT_CHANGED", "player")
T.nextFrame()
T.eq(pf.predict.absorb.value, 150, "the player's absorb")
T.eq(pf.predict.absorb.max, 1000, "out of the player's max health")
T.eq(pf.predict.glow:GetAlpha(), 0, "it fits in the 200 missing: no glow")
-- A health change alone redraws the glow on a unit frame too.
T.world.units.player.health = 900
T.fire("UNIT_HEALTH", "player")
T.nextFrame()
T.eq(pf.predict.glow:GetAlpha(), 1, "healed to 900: the shield no longer fits, glow")
T.world.units.player.health = 800
T.fire("UNIT_HEALTH", "player")
T.nextFrame()
T.eq(pf.predict.glow:GetAlpha(), 0, "back to 800: no glow")
-- A new maximum: the overlays' range follows on a unit frame too.
T.world.units.player.maxHealth = 2000
T.fire("UNIT_MAXHEALTH", "player")
T.nextFrame()
T.eq(pf.predict.absorb.max, 2000, "the player's max health up: the overlays' range follows")
T.eq(pf.predict.healAbsorb.max, 2000, "every overlay's")
T.world.units.player.maxHealth = 1000
T.fire("UNIT_MAXHEALTH", "player")
T.nextFrame()
-- Out of a vehicle, the player frame ignores the vehicle's prediction
-- events (it registers both units, and shows only one).
local pcalls = T.world.predictionCalls
for _, e in ipairs(UnitBars.PREDICTION_EVENTS) do T.fire(e, "vehicle") end
T.eq(T.world.predictionCalls, pcalls, "the vehicle's prediction events, out of a vehicle: nothing asked")
T.fire("UNIT_ABSORB_AMOUNT_CHANGED", "player")
T.nextFrame()
T.check(T.world.predictionCalls > pcalls, "the player's own: redrawn")
T.check(uns.frames.target.events.events.UNIT_HEAL_PREDICTION[1] == "target", "target's for the target")
udb.absorbs = false
uns.Apply()
T.check(not pf.predict.absorb:IsShown(), "unit frames: absorbs off")
-- Heals clamped to the missing health: with absorbs off, damage still
-- redraws them.
T.world.units.player.heals, T.world.units.player.health = 200, 900
T.fire("UNIT_HEAL_PREDICTION", "player")
T.nextFrame()
T.eq(pf.predict.others.value, 100, "the player at 900: 100 of the 200 heals fit")
T.world.units.player.health = 700
T.fire("UNIT_HEALTH", "player")
T.nextFrame()
T.eq(pf.predict.others.value, 200, "damage to 700: the heal bar grows to all 200")
T.world.units.player.heals, T.world.units.player.health = nil, 800
T.fire("UNIT_HEALTH", "player")
T.nextFrame()
udb.heals, udb.healAbsorbs = false, false
uns.Apply()
T.check(pf.events.events.UNIT_HEAL_PREDICTION == nil, "everything off: no prediction events")
udb.heals, udb.absorbs, udb.healAbsorbs = true, true, true
uns.Apply()
T.check(pf.predict.absorb:IsShown(), "back on")
T.enterCombat()
T.fire("UNIT_ABSORB_AMOUNT_CHANGED", "player")
T.nextFrame()
T.check(pf.predict.absorb.secretAspects.BarValue, "the player's absorb secret in combat, no error")
T.leaveCombat()

---------------------------------------------------------------------------
-- Settings pages
---------------------------------------------------------------------------

-- The keys on a tab, checking its texts and tips are whole sentences.
local function tabKeys(options, tabName)
    local inTab, keys = false, {}
    for _, e in ipairs(options) do
        if e.type == "tab" then inTab = e.text == tabName end
        if inTab and e.type ~= "tab" then
            if e.key then keys[#keys + 1] = e.key end
            for _, field in ipairs({ "text", "tip" }) do
                local str = e[field]
                if type(str) == "string" and str ~= "" and e.type ~= "header" then -- (a note filled in when shown is empty here)
                    T.check(str:match("^%u") and str:match("[%.%)]$"), tabName .. ": a whole sentence: " .. str:sub(1, 40))
                end
            end
            if e.type == "toggle" then
                T.check(type(e.tip) == "string", tabName .. ": " .. e.label .. " says what it does")
            end
        end
    end
    return table.concat(keys, ",")
end
local page = F.settingsPages.Group
T.eq(tabKeys(page.options, "Healing"),
    "heals,splitHeals,absorbs,healAbsorbs",
    "the Healing tab: four toggles for party and raid")
T.eq(tabKeys(page.options, "Click-casting"), "", "click-casting in a section of its own")
local upage = F.settingsPages.Units
T.eq(tabKeys(upage.options, "Heals and absorbs"), "heals,splitHeals,absorbs,healAbsorbs",
    "the unit frames' Heals and absorbs tab")
-- Every word on those tabs goes through L: the source has no bare string
-- in a healing entry.
for _, file in ipairs({ "Fathom_Group/Group.lua", "Fathom_Units/Units.lua" }) do
    local src = assert(io.open(file)):read("*a")
    for line in src:gmatch("[^\n]+") do
        if line:find("heals\"") or line:find("bsorbs\"") or line:find("Heals and absorbs") or line:find("Heals and clicks") then
            for field, str in line:gmatch("(%a+) = (\"[^\"]*\")") do
                if field == "label" or field == "text" or field == "tip" then
                    T.check(false, file .. ": " .. field .. " " .. str .. " is not through L")
                end
            end
        end
    end
end

-- Rendered: each section opens from the side list at 100% and at 130%
-- (tests/fathom/page_budget.lua checks that each fits).
local function opens(pageKey, tabName, label)
    SlashCmdList.FATHOM("")
    local Options = T.world.addons.Fathom_Options.ns.Options
    Options.Show(pageKey)
    local shown = Options.pages[pageKey]
    local found
    for n, words in ipairs(shown.controls.tabs.labels) do
        if words == tabName then found = n end
    end
    T.check(found ~= nil, label .. ": the " .. tabName .. " section is listed")
    if not found then return end
    Options.subButtons[found]:Click()
    T.eq(shown.controls.tabs.selected, found, label .. ": " .. tabName .. " opens")
    return shown
end
-- Every section of the party and raid page.
local GROUP_TABS = { "Party", "Party size", "Raid", "Raid layout", "Raid size", "Healing", "Click-casting" }
for _, tab in ipairs(GROUP_TABS) do opens("Group", tab, "100%") end
opens("Units", "Heals and absorbs", "100%")
-- Toggling from the page reaches the frames.
db.absorbs = false
page.onChange(host, "absorbs", false)
T.runStateDrivers()
T.eq(r3.predict.absorb:IsShown(), false, "a toggle on the page applies")
db.absorbs = true
page.onChange(host, "absorbs", true)

---------------------------------------------------------------------------
-- At 130% text, after a reload
---------------------------------------------------------------------------

T.fire("PLAYER_LOGOUT")
T.saveVariables("FathomDB", "FathomCharDB")
local sv = T.world.sv
sv.FathomDB.windowText = 1.3
T.reset()
setup()
T.world.sv = sv
F = T.loadAddon("Fathom", { modulesOn = true })
T.login()
T.eq(F.Kit.textScale(), 1.3, "130% text in windows")
for _, tab in ipairs(GROUP_TABS) do opens("Group", tab, "130%") end
opens("Units", "Heals and absorbs", "130%")

---------------------------------------------------------------------------
-- An older client: no calculator, the plain getters
---------------------------------------------------------------------------

T.reset()
setup({ oldClient = true })
F = T.loadAddon("Fathom", { modulesOn = true })
T.login()
ns = T.world.addons.Fathom_Group.ns
db = ns.host:GetDB()
T.eq(Fathom.UnitBars.PredictionCalculator(), nil, "no calculator on this client")
T.eq(Fathom.UnitBars.calculatorDropped, "not on this client", "and the probe is told why")
T.world.healthReadable = true -- a client without secret health
T.world.units.party1 = { name = "Tankard", class = "WARRIOR", isPlayer = true, health = 600, maxHealth = 1000,
    role = "TANK", heals = 200, myHeals = 50, absorbs = 300, healAbsorbs = 100 }
T.world.groupSize = 2
db.splitHeals = true
ns.Apply(); T.runStateDrivers()
T.fire("GROUP_ROSTER_UPDATE")
T.runStateDrivers()
tank = buttonFor("party1")
p = tank.predict
health = tank.health
fill = health:GetStatusBarTexture()
W = db.party.width - 2
l, r = visible(p.mine)
T.check(near(l, at(600)) and near(r, at(650)), "readable values: yours worked out (600 to 650)")
l, r = visible(p.others)
T.check(near(l, at(650)) and near(r, at(800)), "others' = all less yours (650 to 800)")
T.eq(p.glow:GetAlpha(), 1, "the glow worked out from readable values")
local _, ar = fillRange(p.absorb)
T.check(ar > W, "the getters' absorb would run on past the end: the clipping cuts it")
-- No absorb at all: no glow, however full the heals.
T.world.units.party1.absorbs = 0
T.world.units.party1.health = 900
T.fire("UNIT_ABSORB_AMOUNT_CHANGED", "party1")
T.nextFrame()
T.eq(p.glow:GetAlpha(), 0, "no absorb: no glow, though health and heals pass the maximum")
T.world.units.party1.absorbs = 300
T.world.units.party1.health = 600
T.fire("UNIT_ABSORB_AMOUNT_CHANGED", "party1")
T.nextFrame()
T.eq(p.glow:GetAlpha(), 1, "the absorb back: glow")
l, r = visible(p.healAbsorb)
T.check(near(l, at(500)) and near(r, at(600)), "heal absorb")
-- More of yours than all (a stale event): yours capped at all.
T.world.units.party1.myHeals = 500
T.fire("UNIT_HEAL_PREDICTION", "party1")
T.nextFrame()
l, r = visible(p.mine)
T.check(near(r, at(800)), "yours never more than all heals")
l, r = visible(p.others)
T.check(near(l, r), "and others' none")
T.world.units.party1.myHeals = 50
-- Nothing coming: UnitGetIncomingHeals answers nil.
T.world.units.party1.heals, T.world.units.party1.myHeals = nil, nil
T.fire("UNIT_HEAL_PREDICTION", "party1")
T.nextFrame()
l, r = visible(p.others)
T.check(near(l, r), "nil heals draw nothing")
T.world.units.party1.heals, T.world.units.party1.myHeals = 200, 50
-- Secret amounts: no maths, all heals together, no glow, and no error
-- (the secrets raise on any maths or comparison, and the strict-nil hook
-- on a comparison with nil: R3.4).
T.world.healthReadable = false
Fathom.UnitBars.gettersError = nil
unhook = Secret.strictNil("UnitBars%.lua$")
T.enterCombat()
T.fire("UNIT_HEAL_PREDICTION", "party1")
T.fire("UNIT_ABSORB_AMOUNT_CHANGED", "party1")
T.fire("UNIT_HEAL_ABSORB_AMOUNT_CHANGED", "party1")
T.fire("UNIT_HEALTH", "party1")
T.nextFrame()
unhook()
T.eq(Fathom.UnitBars.gettersError, nil, "strict: the getters' secrets never compared with nil")
-- The getters' nils (nothing coming, the glow unknown) never reach
-- issecretvalue either.
T.world.strictIsSecret = true
local nilCallsOld = T.world.isSecretNilCalls
T.world.units.party1.heals, T.world.units.party1.myHeals = nil, nil
local okOld, errOld = pcall(p.Update, p, "party1", db, true)
T.check(okOld, "strict issecretvalue: getters with nil heals in combat raise nothing (" .. T.show(errOld) .. ")")
T.world.units.party1.heals, T.world.units.party1.myHeals = 200, 50
okOld, errOld = pcall(p.Update, p, "party1", db, true)
T.check(okOld, "strict issecretvalue: and with heals (" .. T.show(errOld) .. ")")
T.eq(T.world.isSecretNilCalls, nilCallsOld, "the getters' path never gave issecretvalue nil")
T.eq(p.glow:GetAlpha(), 0, "the glow unknown (nil): off")
T.world.strictIsSecret = false
l, r = visible(p.mine)
T.check(near(l, r), "secret: no split, your bar empty")
l, r = visible(p.others)
T.check(near(l, at(600)) and near(r, at(800)), "all heals together, straight to the bar")
T.check(p.others.secretAspects.BarValue, "given as secrets")
T.eq(p.glow:GetAlpha(), 0, "the glow can't be known: off")
l, r = visible(p.absorb)
T.check(near(l, at(800)) and near(r, W), "the absorb still lines up")
T.leaveCombat()
-- Readable again out of combat (health still secret here): split back,
-- glow unknown.
T.fire("UNIT_HEAL_PREDICTION", "party1")
T.nextFrame()
l, r = visible(p.mine)
T.check(near(r, at(650)), "out of combat: split again")
T.eq(p.glow:GetAlpha(), 0, "secret health: no glow")

---------------------------------------------------------------------------
-- A calculator that goes wrong: dropped, the plain getters take over, and
-- the rest of each frame still draws
---------------------------------------------------------------------------

local boom = function() error("boom") end
local function brokenCalculator(label, opts)
    T.reset()
    setup(opts)
    F = T.loadAddon("Fathom", { modulesOn = true })
    T.login()
    ns = T.world.addons.Fathom_Group.ns
    db = ns.host:GetDB()
    T.world.healthReadable = true
    T.world.units.party1 = { name = "Tankard", class = "WARRIOR", isPlayer = true, health = 600, maxHealth = 1000,
        power = 20, maxPower = 100, powerType = 1, level = 60, role = "TANK",
        heals = 200, myHeals = 50, absorbs = 300, healAbsorbs = 100 }
    T.world.groupSize = 2
    T.fire("GROUP_ROSTER_UPDATE")
    T.runStateDrivers()
    tank = buttonFor("party1")
    T.check(tank ~= nil and tank.frame:IsVisible(), label .. ": the tank's frame shows")
    if not tank then return end
    p, health = tank.predict, tank.health
    W = db.party.width - 2
    T.eq(Fathom.UnitBars.PredictionCalculator(), nil, label .. ": the calculator is not used")
    local why = Fathom.UnitBars.calculatorDropped
    T.check(type(why) == "string" and why:find(opts.why, 1, true) ~= nil,
        label .. ": the reason kept for the probe (" .. tostring(why) .. ")")
    l, r = visible(p.others)
    T.check(near(l, at(600)) and near(r, at(800)), label .. ": heals from the getters, 600 to 800")
    T.eq(p.absorb.value, 300, label .. ": the absorb from the getters")
    T.eq(p.healAbsorb.value, 100, label .. ": the heal absorb too")
    T.eq(tank.power.value, 20, label .. ": the power bar still drawn")
    T.check(tank.role:IsShown(), label .. ": and the role icon")
    T.world.units.party1.absorbs = 50
    T.fire("UNIT_ABSORB_AMOUNT_CHANGED", "party1")
    T.nextFrame()
    T.eq(p.absorb.value, 50, label .. ": later events draw from the getters")
    local pf = T.world.addons.Fathom_Units.ns.frames.player
    T.eq(pf.health.value, 800, label .. ": the player frame's health still drawn")
end
brokenCalculator("a calculator missing a method", { why = "no method GetHealAbsorbs", calculator = function()
    return function()
        T.world.calculatorsMade = (T.world.calculatorsMade or 0) + 1
        return { isCalculator = true,
            GetIncomingHeals = function() T.world.brokenReads = (T.world.brokenReads or 0) + 1; return 0, 0, 0, false end,
            GetDamageAbsorbs = function() return 0, false end }
    end
end })
T.eq(T.world.calculatorsMade, 1, "made once, not again for every bar")
T.eq(T.world.brokenReads, nil, "checked before use: never read")
brokenCalculator("a calculator whose method errors", { why = "paused after 5 failed calls in a row: ", calculator = function(make)
    return function()
        local c = make()
        c.GetDamageAbsorbs = boom
        return c
    end
end })
T.eq(T.world.calculatorsMade, 1, "paused after its errors, not made again")
brokenCalculator("a calculator that can't be made", { why = "making it failed: ", calculator = function() return boom end })
brokenCalculator("a calculator whose setter errors", { why = "setting its modes failed: ", calculator = function(make)
    return function()
        local c = make()
        c.SetDamageAbsorbClampMode = boom
        return c
    end
end })
local errorsBefore
brokenCalculator("UnitGetDetailedHealPrediction erroring", { why = "paused after 5 failed calls in a row: ", detailed = function()
    return function(...) T.world.detailedCalls = (T.world.detailedCalls or 0) + 1; error("boom") end
end })
errorsBefore = T.world.detailedCalls
T.fire("UNIT_HEAL_PREDICTION", "party1")
T.nextFrame()
T.eq(T.world.detailedCalls, errorsBefore, "not asked again while paused")
T.eq(Fathom.UnitBars.calculatorFailures, Fathom.UnitBars.CALCULATOR_FAILURE_LIMIT, "paused at the limit, not counting on")
T.check(type(Fathom.UnitBars.calculatorError) == "string" and Fathom.UnitBars.calculatorError:find("boom", 1, true),
    "the last error kept as it came, for the probe")
T.check(Fathom.UnitBars.calculatorResumer.events.PLAYER_ENTERING_WORLD ~= nil, "paused: waits for the next loading screen")
-- A loading screen tries it again: still failing, it pauses again after
-- the same number of calls (the frames' own redraws on that event
-- included); the getters draw meanwhile.
T.fire("PLAYER_ENTERING_WORLD")
for i = 1, Fathom.UnitBars.CALCULATOR_FAILURE_LIMIT + 2 do
    T.world.units.party1.absorbs = 60 + i
    T.fire("UNIT_ABSORB_AMOUNT_CHANGED", "party1")
    T.nextFrame()
end
T.eq(T.world.detailedCalls, errorsBefore + Fathom.UnitBars.CALCULATOR_FAILURE_LIMIT,
    "a loading screen: asked again, up to the limit")
T.check((Fathom.UnitBars.calculatorDropped or ""):find("paused after", 1, true), "then paused again")
T.check(Fathom.UnitBars.calculatorResumer.events.PLAYER_ENTERING_WORLD ~= nil, "waiting for the next one")
T.eq(p.absorb.value, 60 + Fathom.UnitBars.CALCULATOR_FAILURE_LIMIT + 2, "the getters drew every update")

---------------------------------------------------------------------------
-- R3.4: one failed call is one update from the getters, not the session
---------------------------------------------------------------------------

-- UnitGetDetailedHealPrediction refuses the units in T.world.refuse (say
-- tokens the game refuses in an arena); the rest work.
local function refusing(real)
    return function(u, ...)
        T.world.detailedCalls = (T.world.detailedCalls or 0) + 1
        if T.world.refuse and T.world.refuse[u] then error("refused " .. u) end
        return real(u, ...)
    end
end
T.reset()
setup({ detailed = refusing })
F = T.loadAddon("Fathom", { modulesOn = true })
T.login()
ns = T.world.addons.Fathom_Group.ns
db = ns.host:GetDB()
local UB = Fathom.UnitBars
db.splitHeals = true
T.world.units.party1 = { name = "Tankard", class = "WARRIOR", isPlayer = true, health = 600, maxHealth = 1000,
    power = 20, maxPower = 100, powerType = 1, level = 60, role = "TANK",
    heals = 200, myHeals = 50, absorbs = 300, healAbsorbs = 100 }
T.world.units.party2 = { name = "Mender", class = "DRUID", isPlayer = true, health = 500, maxHealth = 1000,
    power = 20, maxPower = 100, powerType = 0, level = 60, role = "HEALER",
    heals = 100, myHeals = 0, absorbs = 0, healAbsorbs = 0 }
T.world.groupSize = 3
ns.Apply(); T.runStateDrivers()
T.fire("GROUP_ROSTER_UPDATE")
T.runStateDrivers()
tank = buttonFor("party1")
p, health = tank.predict, tank.health
W = db.party.width - 2
T.eq(UB.calculatorDropped, nil, "the calculator in use")
-- One failed call, in combat: that update from the getters (secret, so
-- all heals in one), and the next from the calculator again (split).
T.enterCombat()
T.world.refuse = { party1 = true }
T.fire("UNIT_HEAL_PREDICTION", "party1")
T.nextFrame()
T.eq(UB.calculatorFailures, 1, "one failed call counted")
T.check(type(UB.calculatorError) == "string" and UB.calculatorError:find("refused party1", 1, true),
    "its error kept for the probe")
T.eq(UB.calculatorDropped, nil, "one failed call doesn't drop the calculator")
l, r = visible(p.mine)
T.check(near(l, r), "that update from the getters: secret, so no split")
l, r = visible(p.others)
T.check(near(l, at(600)) and near(r, at(800)), "all heals in one from the getters, 600 to 800")
T.world.refuse = nil
T.fire("UNIT_HEAL_PREDICTION", "party1")
T.nextFrame()
T.eq(UB.calculatorFailures, 0, "a success clears the count")
l = visible(p.mine)
_, r = visible(p.others)
T.check(near(l, at(600)) and near(r, at(700)), "the next update from the calculator: split in combat, 600 to 700")
T.check(p.mine.secretAspects.BarValue, "yours given its own secret amount")
-- One unit refused all the time, the others fine: never paused, as each
-- success between clears the count.
T.world.refuse = { party1 = true }
for _ = 1, UB.CALCULATOR_FAILURE_LIMIT * 2 do
    T.fire("UNIT_HEAL_PREDICTION", "party1")
    T.fire("UNIT_HEAL_PREDICTION", "party2")
    T.nextFrame()
end
T.eq(UB.calculatorDropped, nil, "a refused unit among working ones never pauses it")
T.check(UB.PredictionCalculator() ~= nil, "still in use for the others")
-- Every call failing pauses it at the limit.
T.world.refuse = { party1 = true, party2 = true, player = true }
for _ = 1, UB.CALCULATOR_FAILURE_LIMIT do
    T.fire("UNIT_HEAL_PREDICTION", "party1")
    T.nextFrame()
end
T.check((UB.calculatorDropped or ""):find("paused after 5 failed calls in a row: ", 1, true),
    "every call failing: paused (" .. tostring(UB.calculatorDropped) .. ")")
T.eq(UB.PredictionCalculator(), nil, "not used while paused")
-- The next loading screen: tried again, and working, it stays.
T.world.refuse = nil
T.fire("PLAYER_ENTERING_WORLD")
T.fire("UNIT_HEAL_PREDICTION", "party1")
T.nextFrame()
T.eq(UB.calculatorDropped, nil, "after a loading screen: in use again")
T.check(UB.calculatorResumer.events.PLAYER_ENTERING_WORLD == nil, "the event let go once in use")
T.check(UB.PredictionCalculator() ~= nil, "the calculator back")
l = visible(p.mine)
_, r = visible(p.others)
T.check(near(l, at(600)) and near(r, at(700)), "split again in combat")
T.eq(T.world.calculatorsMade, 1, "never made twice")
T.leaveCombat()

---------------------------------------------------------------------------
-- R3.4: the getters guarded too
---------------------------------------------------------------------------

-- Nothing skipped or paused: no event registered for it.
local recover = UB.calculatorResumer
T.check(recover.events.PLAYER_ENTERING_WORLD == nil and recover.events.GROUP_ROSTER_UPDATE == nil,
    "nothing skipped: no event cost")
-- The calculator and the getters both refuse the unit: no error, the
-- overlays hidden rather than stale, the rest of the frame drawn.
local realAbsorbs = _G.UnitGetTotalAbsorbs
T.world.getterCalls = 0
_G.UnitGetTotalAbsorbs = function(u, ...)
    T.world.getterCalls = T.world.getterCalls + 1
    if T.world.refuseGetters and T.world.refuseGetters[u] then error("getter refused " .. u) end
    return realAbsorbs(u, ...)
end
local mender = buttonFor("party2")
T.world.refuse = { party1 = true }
T.world.refuseGetters = { party1 = true }
T.world.units.party1.power = 40
T.fire("UNIT_HEAL_PREDICTION", "party1")
T.fire("UNIT_POWER_FREQUENT", "party1")
local ran, runErr = pcall(T.nextFrame)
T.check(ran, "both failing raises nothing (" .. T.show(runErr) .. ")")
T.check(type(UB.gettersError) == "string" and UB.gettersError:find("getter refused party1", 1, true),
    "the getters' error kept for the probe")
T.check(not p.mine:IsShown() and not p.others:IsShown() and not p.absorb:IsShown() and not p.healAbsorb:IsShown(),
    "the overlays hidden, nothing stale")
T.eq(tank.power.value, 40, "the power bar still drawn")
T.eq(UB.skippedUnits.party1, true, "the unit skipped")
T.check(recover.events.PLAYER_ENTERING_WORLD ~= nil and recover.events.GROUP_ROSTER_UPDATE ~= nil,
    "skipped: waits for a loading screen or a roster change")
-- Skipped: no call at all, however many updates, and still hidden.
local detailedBefore, gettersBefore = T.world.detailedCalls, T.world.getterCalls
for _ = 1, 10 do
    T.fire("UNIT_HEAL_PREDICTION", "party1")
    T.fire("UNIT_ABSORB_AMOUNT_CHANGED", "party1")
    T.nextFrame()
end
T.eq(T.world.detailedCalls, detailedBefore, "skipped: the calculator not asked on unit events")
T.eq(T.world.getterCalls, gettersBefore, "nor the getters")
T.check(not p.others:IsShown() and not p.absorb:IsShown(), "and the overlays stay hidden")
-- A full redraw still tries (the token may be someone else now): still
-- refused, still skipped and hidden, and no error.
ran, runErr = pcall(tank.UpdatePrediction, tank, true)
T.check(ran, "a full redraw outside the flush raises nothing too (" .. T.show(runErr) .. ")")
T.eq(T.world.detailedCalls, detailedBefore + 1, "a full redraw asks the calculator once")
T.eq(T.world.getterCalls, gettersBefore + 1, "and the getters once")
T.eq(UB.skippedUnits.party1, true, "still refused: still skipped")
T.check(not p.others:IsShown() and not p.absorb:IsShown(), "and still hidden")
-- Others are not skipped.
T.fire("UNIT_HEAL_PREDICTION", "party2")
T.nextFrame()
T.check(mender.predict.others:IsShown(), "another unit still drawn")
T.eq(UB.skippedUnits.party2, nil, "and not skipped")
-- The getters back; a roster change tries the unit again, at the next
-- frame, with no prediction event after it (the frames handle the roster
-- change before the core hears of it).
T.world.refuseGetters = nil
T.fire("GROUP_ROSTER_UPDATE")
T.runStateDrivers()
T.eq(UB.skippedUnits.party1, nil, "a roster change: no longer skipped")
T.eq(UB.waitingPredictions[p], nil, "the hidden overlays taken off the waiting list")
T.check(p.queued, "and queued on the shared flush")
T.nextFrame()
T.check(recover.events.PLAYER_ENTERING_WORLD == nil and recover.events.GROUP_ROSTER_UPDATE == nil,
    "and the events let go")
T.check(p.others:IsShown() and p.absorb:IsShown(), "the getters back: the overlays show again")
T.eq(p.absorb.value, 300, "with the getters' absorb")
-- Skipped again; a loading screen tries it again too.
T.world.refuseGetters = { party1 = true }
T.fire("UNIT_HEAL_PREDICTION", "party1")
T.nextFrame()
T.eq(UB.skippedUnits.party1, true, "skipped again")
T.world.refuseGetters = nil
T.fire("PLAYER_ENTERING_WORLD")
T.nextFrame()
T.eq(UB.skippedUnits.party1, nil, "a loading screen: no longer skipped")
T.check(p.absorb:IsShown(), "drawn again")
T.check(recover.events.PLAYER_ENTERING_WORLD == nil and recover.events.GROUP_ROSTER_UPDATE == nil,
    "no event left registered")
-- One token on two frames (you: the player frame and your party
-- button): the second finds it skipped and hides too, and both come back
-- after the roster change.
local mine = buttonFor("player")
local pframe = T.world.addons.Fathom_Units.ns.frames.player
T.check(mine ~= nil, "your own party button")
T.world.units.player.absorbs = 120
T.world.refuse = { player = true }
T.world.refuseGetters = { player = true }
T.fire("UNIT_ABSORB_AMOUNT_CHANGED", "player")
T.nextFrame()
T.eq(UB.skippedUnits.player, true, "you, refused: skipped")
T.check(mine and not mine.predict.absorb:IsShown() and not pframe.predict.absorb:IsShown(), "both frames hidden")
T.check(mine and UB.waitingPredictions[mine.predict] and UB.waitingPredictions[pframe.predict], "both waiting")
T.world.refuse, T.world.refuseGetters = nil, nil
T.fire("GROUP_ROSTER_UPDATE")
T.runStateDrivers()
T.nextFrame()
T.check(mine and mine.predict.absorb:IsShown() and pframe.predict.absorb:IsShown(), "a roster change: both shown again")
T.eq(pframe.predict.absorb.value, 120, "the player frame's absorb")

-- A skipped target: the token stays "target" when you target someone
-- else, with no roster change, so the new target's full redraw tries it.
local tf = T.world.addons.Fathom_Units.ns.frames.target
T.world.units.target = { name = "Foe", class = "ROGUE", isPlayer = true, health = 500, maxHealth = 1000,
    power = 20, maxPower = 100, powerType = 3, level = 60, heals = 0, myHeals = 0, absorbs = 200, healAbsorbs = 0 }
T.world.refuse = { target = true }
T.world.refuseGetters = { target = true }
T.fire("PLAYER_TARGET_CHANGED")
T.nextFrame()
T.eq(UB.skippedUnits.target, true, "a refused target: skipped")
T.check(not tf.predict.absorb:IsShown(), "its overlays hidden")
T.world.units.target.absorbs = 150
T.fire("UNIT_ABSORB_AMOUNT_CHANGED", "target")
T.nextFrame()
T.check(not tf.predict.absorb:IsShown(), "unit events don't try it again")
-- A new target, one the game doesn't refuse.
T.world.refuse, T.world.refuseGetters = nil, nil
T.world.units.target = { name = "Friend", class = "MAGE", isPlayer = true, health = 400, maxHealth = 1000,
    power = 20, maxPower = 100, powerType = 0, level = 60, heals = 0, myHeals = 0, absorbs = 100, healAbsorbs = 0 }
T.fire("PLAYER_TARGET_CHANGED")
T.nextFrame()
T.check(tf.predict.absorb:IsShown(), "a new target: its prediction shows")
T.eq(tf.predict.absorb.value, 100, "with its own absorb")
T.eq(UB.skippedUnits.target, nil, "and the skip cleared")
T.check(recover.events.PLAYER_ENTERING_WORLD == nil and recover.events.GROUP_ROSTER_UPDATE == nil,
    "no event left registered")
T.eq(next(UB.waitingPredictions), nil, "nothing left waiting")
T.world.refuse = nil

-- R3.4 review: a flush after a skip is cleared draws with the settings in
-- use now (another table after a profile switch), and never a unit the
-- button no longer has.
T.eq(p.settings(), T.world.addons.Fathom_Group.ns.host:GetDB(), "a party button's flush reads its host's settings now")
T.eq(tf.predict.settings(), T.world.addons.Fathom_Units.ns.host:GetDB(), "and a unit frame's")
do
    local current = { heals = true, absorbs = true, healAbsorbs = true }
    local r = UB.NewPrediction(UB.NewBar(UIParent), function() return current end)
    T.world.refuse, T.world.refuseGetters = { party1 = true }, { party1 = true }
    r:Update("party1", current, true)
    T.check(UB.waitingPredictions[r], "refused: waiting")
    current = { heals = false, absorbs = false, healAbsorbs = false } -- a profile switch
    T.world.refuse, T.world.refuseGetters = nil, nil
    T.fire("PLAYER_ENTERING_WORLD")
    T.nextFrame()
    T.check(not r.absorb:IsShown() and not r.others:IsShown(), "the flush follows the new profile: nothing shown")
end
-- A button that lost its unit while it waited.
T.world.refuse, T.world.refuseGetters = { party1 = true }, { party1 = true }
T.fire("UNIT_HEAL_PREDICTION", "party1")
T.nextFrame()
T.check(UB.waitingPredictions[p], "the tank's overlays wait")
tank:SetUnit(nil)
T.eq(UB.waitingPredictions[p], nil, "its unit gone: no longer waiting")
T.world.refuse, T.world.refuseGetters = nil, nil
T.fire("PLAYER_ENTERING_WORLD")
T.nextFrame()
T.check(not p.absorb:IsShown() and not p.others:IsShown(), "no unit: the old unit's prediction never drawn")
tank:SetUnit("party1")
T.nextFrame()
T.check(p.absorb:IsShown(), "a unit again: drawn")
_G.UnitGetTotalAbsorbs = realAbsorbs

T.done("healpredict")
