-- Larder's tests on the shared mock client (tests/lib/wow.lua). Run from
-- the repo root:
--   lua5.1 tests/larder.lua
-- WoW uses Lua 5.1, so the tests do too.
-- Every case runs twice: against the standalone build (Larder/Larder.toc:
-- the module code with Standalone/Host.lua) and against the Fathom module
-- (Fathom_Larder under Fathom). Fathom-only behaviour (where the settings
-- are saved, Fathom's theme) is in tests/fathom/larder.lua.

local T = dofile("tests/lib/wow.lua")
-- Only real widget methods exist: a misspelt or made-up one errors.
T.strictFrames = true
local Secret = T.Secret

local BUILDS = {
    {
        name = "standalone", addon = "Larder",
        load = function() return T.loadStandalone("Larder") end,
    },
    {
        name = "Fathom", addon = "Fathom_Larder", isFathom = true,
        load = function()
            T.addon("Fathom_Larder")
            local F = T.loadAddon("Fathom", { modulesOn = true })
            assert(F.Modules.state.Larder.status == "loaded", "Larder module didn't load")
            return T.world.addons.Fathom_Larder.ns
        end,
    },
}

-- The player's buffs, from flags tests flip: Well Fed (W.wellFed, with
-- W.wellFedSpell and its name W.wellFedName), Well-Rested (W.wellRested),
-- one more (W.extraBuff), and a name the client hides (W.secretBuffName).
local function playerBuffs(W)
    local list = {}
    if not W.noFortitude then
        list[1] = { name = W.secretBuffName and Secret.new("Power Word: Fortitude") or "Power Word: Fortitude", spellId = 1243 }
    end
    if W.wellRested then table.insert(list, { name = W.wellRestedName, spellId = 429959 }) end
    if W.wellFed then table.insert(list, { name = W.wellFedName, spellId = W.wellFedSpell }) end
    if W.extraBuff then table.insert(list, W.extraBuff) end
    return list
end

local function suite(build)
    local W, ns, Core, frame, hp, mp

    local function check(cond, msg) T.check(cond, "[" .. build.name .. "] " .. msg) end
    local function eq(a, b, msg) T.eq(a, b, "[" .. build.name .. "] " .. msg) end
    local advance = T.advance

    -- A fresh world with this build loaded (before login, as at a /reload).
    local function start()
        -- No macro write in combat in the world this one replaces.
        if T.world and T.world.secureCalls then
            check(#T.world.secureCalls == 0, "no macro touched in combat before reset")
        end
        T.reset()
        W = T.world
        W.player.spec = 0 -- no specialization: Larder falls back to talents or the class
        W.player.maxPower = 1000
        W.wellFedName, W.wellRestedName = "Well Fed", "Well-Rested" -- in the client's language
        W.auras = setmetatable({}, { __index = function(_, unit)
            if unit == "player" then return playerBuffs(W) end
        end })
        T.installTooltip()
        T.installMinimap()
        _G.MacroFrame = T.newObject("Frame", "MacroFrame", UIParent) -- the game's macro window, closed
        MacroFrame.shown = false
        ns = build.load()
        -- In the client every food and drink in Data.lua has a use spell
        -- whose text names its amount. A case that wants one missing or
        -- different sets W.spells / W.descs itself.
        local amounts = {}
        for _, kind in ipairs({ "food", "drink" }) do
            for _, e in ipairs(ns.Data[kind]) do
                amounts[e[1]] = amounts[e[1]] or {}
                amounts[e[1]][kind] = e[2]
            end
        end
        for id, a in pairs(amounts) do
            local spell = 800000 + id
            W.spells[id] = spell
            if a.food and a.drink then
                W.descs[spell] = ("Restores %d health and %d mana over 30 sec. Must remain seated while eating."):format(a.food, a.drink)
            elseif a.food then
                W.descs[spell] = ("Restores %d health over 30 sec. Must remain seated while eating."):format(a.food)
            else
                W.descs[spell] = ("Restores %d mana over 30 sec. Must remain seated while drinking."):format(a.drink)
            end
        end
        Core, frame = ns.Core, ns.frame
        hp, mp = Core.MACROS[1], Core.MACROS[2]
    end

    -- Like the client: the first PLAYER_ENTERING_WORLD after a load comes
    -- after PLAYER_LOGIN (T.login fires both).
    local function fire(event, ...)
        if event == "PLAYER_ENTERING_WORLD" and not W.loggedIn then return T.login() end
        T.fire(event, ...)
    end
    local function slash(msg) SlashCmdList[ns.host.prefix:upper()](msg) end
    local function db() return ns.GetDB() end
    -- The anchor a frame was last given.
    local function point(f) return f.points[#f.points] end
    local function macro(name) return W.macros[GetMacroIndexByName(name)] end

    local function bag(items)
        W.bags[0] = {}
        for _, it in ipairs(items) do
            table.insert(W.bags[0], { itemID = it[1], stackCount = it[2] or 1 })
        end
        Core.BagsChanged() -- as BAG_UPDATE_DELAYED does in the game
    end

    local function body(spec, settings)
        local ranked = Core.Rank(Core.ScanBags(), settings or {})
        return (Core.BuildBody(spec, ranked, settings or {}, W.now))
    end

    start()

    ---------------------------------------------------------------------------
    -- Core tests
    ---------------------------------------------------------------------------

    do -- best of each category, combat sequence stone -> potion
        bag({ { 4540, 5 }, { 8950, 3 }, { 13446, 2 }, { 929, 4 }, { 19013 }, { 5509 } })
        eq(body(hp), "#showtooltip\n/castsequence [combat] reset=combat item:19013, item:13446, item:13446, item:13446, item:13446\n/use [nocombat] item:8950",
            "HP picks best stone, potion and food")
    end

    do -- potion-first order
        eq(body(hp, { order = "potion" }),
            "#showtooltip\n/castsequence [combat] reset=combat item:13446, item:19013, item:13446, item:13446, item:13446\n/use [nocombat] item:8950",
            "order=potion swaps sequence")
    end

    do -- level requirement filters
        W.player.level = 40
        W.minLevel[8950] = 45; W.minLevel[13446] = 45
        eq(body(hp), "#showtooltip\n/castsequence [combat] reset=combat item:19013, item:929, item:929, item:929, item:929\n/use [nocombat] item:4540",
            "items above player level are skipped")
        W.player.level = 60; W.minLevel = {}
    end

    do -- single combat item uses /use
        bag({ { 13446 }, { 8079, 20 } })
        eq(body(hp), "#showtooltip\n/use [combat] item:13446", "single potion, no food")
        eq(body(mp), "#showtooltip\n/use [nocombat] item:8079", "only water")
    end

    do -- empty bags
        bag({})
        eq(body(hp), '#showtooltip\n/run print("Larder: no food, healthstones, healing potions or bandages in your bags.")',
            "empty HP macro explains itself")
    end

    do -- conjured wins ties, then smaller stack
        bag({ { 8766, 5 }, { 8078, 20 } })
        eq(body(mp), "#showtooltip\n/use [nocombat] item:8078", "conjured water wins tie")
        bag({ { 4599, 20 }, { 4601, 3 } })
        eq(body(hp), "#showtooltip\n/use [nocombat] item:4601", "smaller stack wins tie")
    end

    do -- cooling-down stone is left out of the sequence and a retry is scheduled
        bag({ { 19013 }, { 13446 } })
        W.cooldowns[19013] = { W.now - 30, 120 }
        local ranked = Core.Rank(Core.ScanBags(), {})
        local b, _, retry = Core.BuildBody(hp, ranked, {}, W.now)
        eq(b, "#showtooltip\n/use [combat] item:13446", "stone on cooldown is skipped")
        eq(retry, 90, "retry scheduled for when the stone is ready")
        -- potion (last in sequence) on cooldown is kept
        W.cooldowns = { [13446] = { W.now - 30, 120 } }
        b, _, retry = Core.BuildBody(hp, Core.Rank(Core.ScanBags(), {}), {}, W.now)
        eq(b, "#showtooltip\n/castsequence [combat] reset=combat item:19013, item:13446, item:13446, item:13446, item:13446", "last item kept on cooldown")
        eq(retry, nil, "no retry needed for last item")
        -- GCD is ignored
        W.cooldowns = { [19013] = { W.now, 1.5 } }
        b = body(hp)
        eq(b, "#showtooltip\n/castsequence [combat] reset=combat item:19013, item:13446, item:13446, item:13446, item:13446", "GCD does not count")
        W.cooldowns = {}
    end

    do -- MP macro full
        bag({ { 8008 }, { 5514 }, { 13444 }, { 8079, 10 }, { 13724, 2 } })
        eq(body(mp), "#showtooltip\n/castsequence [combat] reset=combat item:8008, item:13444, item:13444, item:13444, item:13444\n/use [nocombat] item:13724",
            "MP: best gem, potion, biscuit beats crystal water")
    end

    do -- ignore list and unusable items
        eq(body(mp, { ignore = { [13724] = true } }),
            "#showtooltip\n/castsequence [combat] reset=combat item:8008, item:13444, item:13444, item:13444, item:13444\n/use [nocombat] item:8079",
            "ignored item skipped")
        W.unusable[8008] = true
        eq(body(mp, { ignore = { [13724] = true } }),
            "#showtooltip\n/castsequence [combat] reset=combat item:5514, item:13444, item:13444, item:13444, item:13444\n/use [nocombat] item:8079",
            "unusable item skipped")
        W.unusable = {}
    end

    do -- amount parsing
        eq(Core.ParseAmount("restores 1,050 to 1,750 health.", "health"), 1400, "range with commas")
        eq(Core.ParseAmount("restores 2148 health and 4410 mana over 30 sec.", "mana"), 4410, "mana in combo")
        eq(Core.ParseAmount("restores 4% of your health per second", "health"), nil, "percent ignored")
    end

    do -- tooltip fallback: unknown Forever food, drink, potion, buff food
        W.instant[900001] = { 0, 5 }; W.spells[900001] = 1; W.names[900001] = "Campfire Stew"
        W.descs[1] = "Restores 3,600 health over 30 sec. Must remain seated while eating."
        W.instant[900002] = { 0, 5 }; W.spells[900002] = 2; W.names[900002] = "Hyjal Spring Water"
        W.descs[2] = "Restores 5000 mana over 30 sec. Must remain seated while drinking."
        W.instant[900003] = { 0, 1 }; W.spells[900003] = 3; W.names[900003] = "Elixir of Something"
        W.descs[3] = "Restores 2000 to 3000 health."
        W.instant[900004] = { 0, 5 }; W.spells[900004] = 4; W.names[900004] = "Spicy Feast"
        W.descs[4] = "Restores 9000 health over 30 sec. If you spend at least 10 seconds eating you will become well fed."
        W.instant[900005] = { 2, 0 } -- a weapon
        bag({ { 900001 }, { 900002 }, { 900003 }, { 900004 }, { 900005 }, { 8076 }, { 13446 } })
        eq(body(hp), "#showtooltip\n/use [combat] item:900003\n/use [nocombat] item:900001",
            "fallback finds new food and potion, skips buff food")
        eq(body(hp, { buffFood = true }), "#showtooltip\n/use [combat] item:900003\n/use [nocombat] item:900004",
            "buff food allowed when enabled")
        eq(body(mp), "#showtooltip\n/use [nocombat] item:900002", "fallback finds new water")
    end

    do -- fallback retries when data is not loaded yet
        W.instant[900010] = { 0, 1 }; W.spells[900010] = 10; W.names[900010] = "Late Potion"
        bag({ { 900010 } })
        local _, retry = Core.Rank(Core.ScanBags(), {})
        eq(retry, true, "missing description requests a retry")
        W.descs[10] = "Restores 500 mana."
        eq(body(mp), "#showtooltip\n/use [combat] item:900010", "classified once data arrives")
    end

    do -- review fixes: unsafe potions, rejuvenation, retry cap, uncached items, lengths
        W.instant[12190] = { 0, 1 }; W.spells[12190] = 20; W.names[12190] = "Dreamless Sleep Potion"
        W.descs[20] = "Puts the imbiber in a dreamless sleep for 12 sec. During that time the imbiber heals 1200 health and 1200 mana."
        W.instant[900020] = { 0, 1 }; W.spells[900020] = 21; W.names[900020] = "Sleepy Draught"
        W.descs[21] = "You fall asleep and restore 5000 health."
        bag({ { 12190 }, { 900020 }, { 929 } })
        eq(body(hp), "#showtooltip\n/use [combat] item:929", "sleep potions are never used")

        bag({ { 18253 }, { 13444 } })
        eq(body(hp), "#showtooltip\n/use [combat] item:18253", "rejuvenation potion counts for health")
        eq(body(mp), "#showtooltip\n/use [combat] item:13444", "major mana beats rejuvenation for mana")

        -- Healthstone on cooldown with no potion stays (it is the only item).
        bag({ { 19013 } })
        W.cooldowns[19013] = { W.now, 120 }
        local b, _, retry = Core.BuildBody(hp, Core.Rank(Core.ScanBags(), {}), {}, W.now)
        eq(b, "#showtooltip\n/use [combat] item:19013", "lone stone kept while cooling down")
        eq(retry, nil, "no retry for lone stone")
        W.cooldowns = {}

        -- An item whose description never loads stops asking after a few scans.
        W.instant[900030] = { 0, 1 }; W.spells[900030] = 30; W.names[900030] = "Broken Potion"
        bag({ { 900030 } })
        local _, again = Core.Rank(Core.ScanBags(), {})
        for _ = 1, 50 do again = select(2, Core.Rank(Core.ScanBags(), {})) end
        eq(again, true, "many quick rescans do not give up early")
        W.now = W.now + 31
        again = select(2, Core.Rank(Core.ScanBags(), {}))
        eq(again, false, "gives up after 30 seconds")

        -- Known item whose data is not cached: skipped for now and retried.
        W.uncached[13446] = true
        bag({ { 13446 }, { 929 } })
        local ranked, again = Core.Rank(Core.ScanBags(), {})
        eq(again, true, "uncached known item asks for a retry")
        eq(Core.BuildBody(hp, ranked, {}, W.now), "#showtooltip\n/use [combat] item:929", "uncached item skipped meanwhile")
        W.uncached = {}

        -- Level passed explicitly (PLAYER_LEVEL_UP) wins over UnitLevel.
        W.player.level = 44; W.minLevel[13446] = 45
        eq(body(hp, { level = 45 }), "#showtooltip\n/use [combat] item:13446", "level override")
        W.player.level = 60; W.minLevel = {}

        -- Worst-case body stays under the 255-character macro limit.
        bag({ { 19013 }, { 13446 }, { 22895 } })
        check(#body(hp) <= 255, "body within 255 characters")
        bag({ { 8008 }, { 13444 }, { 8079 } })
        check(#body(mp) <= 255, "MP body within 255 characters")
    end

    do -- Forever changed some classic food: the live tooltip wins over Data.lua
        W.instant[4594] = { 0, 5 }; W.spells[4594] = 40; W.names[4594] = "Rockscale Cod"
        W.descs[40] = "Restores 841 health over 27 sec. Must remain seated while eating. If you spend at least 10 sec eating, you will become well fed and gain 12 Fishing Skill for 15 min. Additionally, experience gained from kills is increased by 5%."
        bag({ { 4594, 6 }, { 4542, 5 } })
        eq(body(hp), "#showtooltip\n/use [nocombat] item:4542", "known food that is Well Fed in Forever is skipped")
        local ranked = Core.Rank(Core.ScanBags(), { buffFood = true })
        eq(ranked.food[1].id, 4594, "allowed with buff food on")
        eq(ranked.food[1].amount, 841, "tooltip amount overrides table")

        -- Known food whose tooltip has not loaded yet is held back and retried.
        W.instant[8952] = { 0, 5 }; W.spells[8952] = 41
        bag({ { 8952 }, { 4542 } })
        local _, again = Core.Rank(Core.ScanBags(), {})
        eq(again, true, "known food waits for its tooltip")
        eq(body(hp), "#showtooltip\n/use [nocombat] item:4542", "unverified food not used yet")
        W.descs[41] = "Restores 2148 health over 30 sec. Must remain seated while eating."
        eq(body(hp), "#showtooltip\n/use [nocombat] item:8952", "used once tooltip confirms plain food")
    end

    do -- XP buff food while levelling
        local cod = "Restores 841 health over 27 sec. Must remain seated while eating. If you spend at least 10 sec eating, you will become well fed and gain 12 Fishing Skill for 15 min. Additionally, experience gained from kills is increased by 5%."
        W.descs[40] = cod -- Rockscale Cod (4594), set up above
        W.instant[8953] = { 0, 5 }; W.spells[8953] = 42
        W.descs[42] = "Restores 2148 health over 27 sec. Must remain seated while eating."
        W.instant[900040] = { 0, 5 }; W.spells[900040] = 43; W.names[900040] = "Stamina Stew"
        W.descs[43] = "Restores 3000 health over 30 sec. Must remain seated while eating. If you spend at least 10 sec eating you will become well fed and gain 12 Stamina for 15 min."
        bag({ { 4594 }, { 8953 }, { 900040 } })
        local function rest(settings)
            local ranked = Core.Rank(Core.ScanBags(), settings)
            local _, chosen = Core.BuildBody(hp, ranked, settings, W.now)
            return chosen.rest, chosen.restXp
        end
        local id, xp = rest({ leveling = true })
        eq(id, 4594, "levelling: XP food preferred over better plain food")
        eq(xp, true, "flagged as XP pick")
        eq(rest({ leveling = true, wellFed = true }), 8953, "already Well Fed: plain food")
        eq(rest({ leveling = false }), 8953, "at cap: XP food skipped")
        eq(rest({ leveling = true, xpFood = false }), 8953, "xpfood off")
        eq(rest({ buffFood = true }), 900040, "bufffood on: ranked by health")
        eq(rest({ buffFood = true, wellFed = true }), 8953, "bufffood on but Well Fed: plain first")

        -- Dual item: tooltip amounts for both food and drink.
        W.instant[19301] = { 0, 5 }; W.spells[19301] = 44
        W.descs[44] = "Restores 4410 health and 4410 mana over 30 sec. Must remain seated while eating."
        bag({ { 19301 } })
        local ranked = Core.Rank(Core.ScanBags(), {})
        eq(ranked.food and ranked.food[1].id, 19301, "biscuit counts as food")
        eq(ranked.drink and ranked.drink[1].id, 19301, "biscuit counts as drink")

        -- Well Fed drink is skipped like food.
        W.instant[1645] = { 0, 5 }; W.spells[1645] = 45
        W.descs[45] = "Restores 1992 mana over 30 sec. Must remain seated while drinking. If you spend at least 10 seconds drinking you will become well fed and gain 8 Spirit."
        bag({ { 1645 }, { 1708 } })
        eq(body(mp), "#showtooltip\n/use [nocombat] item:1708", "Well Fed drink skipped")

        -- Non-English tooltip: no parse, Data.lua amount is trusted.
        W.instant[8932] = { 0, 5 }; W.spells[8932] = 46
        W.descs[46] = "Stellt im Verlauf von 27 Sek. 2148 Gesundheit wieder her."
        bag({ { 8932 } })
        ranked = Core.Rank(Core.ScanBags(), {})
        eq(ranked.food and ranked.food[1].amount, 2148, "non-English tooltip falls back to Data.lua")

        -- Known food whose tooltip never loads is used after the 30 s give-up.
        W.instant[8957] = { 0, 5 }; W.spells[8957] = 47
        bag({ { 8957 } })
        local _, again = Core.Rank(Core.ScanBags(), {})
        eq(again, true, "known food waits for tooltip")
        W.now = W.now + 31
        ranked, again = Core.Rank(Core.ScanBags(), {})
        eq(again, false, "stops waiting after 30 s")
        eq(ranked.food and ranked.food[1].id, 8957, "then trusts Data.lua")
    end

    ---------------------------------------------------------------------------
    -- Event / macro layer tests
    ---------------------------------------------------------------------------

    do
        bag({ { 8950, 3 }, { 13446 }, { 19013 }, { 8079, 10 } })
        fire("PLAYER_ENTERING_WORLD")
        advance(2)
        eq(#W.macros, 0, "no macros created before macro data is loaded")
        fire("UPDATE_MACROS")
        advance(1)
        eq(#W.macros, 3, "three macros created on login")
        eq(W.macros[GetMacroIndexByName("Larder HP")].perCharacter, true, "macros are per character")
        eq(W.macros[GetMacroIndexByName("Larder MP")].body, "#showtooltip\n/use [nocombat] item:8079", "MP macro body")

        -- No rewrite when nothing changed.
        local edits = W.editCount
        fire("BAG_UPDATE_DELAYED"); advance(1)
        eq(W.editCount, edits, "unchanged bags do not rewrite macros")

        -- Combat: changes are queued, not applied.
        W.combat = true
        bag({ { 4540, 3 }, { 13446 }, { 19013 }, { 8079, 10 } })
        fire("BAG_UPDATE_DELAYED"); advance(1)
        eq(W.editCount, edits, "no macro edits in combat")
        eq(#W.secureCalls, 0, "no macro API calls in combat")
        W.combat = false
        fire("PLAYER_REGEN_ENABLED"); advance(1)
        eq(W.macros[GetMacroIndexByName("Larder HP")].body,
            "#showtooltip\n/castsequence [combat] reset=combat item:19013, item:13446, item:13446, item:13446, item:13446\n/use [nocombat] item:4540",
            "queued update applied after combat")

        -- Burst of bag events is throttled into one rebuild.
        local before = W.editCount
        bag({ { 4541, 3 }, { 13446 }, { 19013 }, { 8079, 10 } })
        for _ = 1, 10 do fire("BAG_UPDATE_DELAYED") end
        eq(#W.timers >= 1, true, "update scheduled")
        advance(1)
        eq(W.editCount, before + 1, "burst collapses to one edit")

        -- Healthstone cooldown: dropped, then re-added when ready.
        W.cooldowns[19013] = { W.now, 120 }
        fire("BAG_UPDATE_COOLDOWN"); advance(3)
        eq(W.macros[GetMacroIndexByName("Larder HP")].body,
            "#showtooltip\n/use [combat] item:13446\n/use [nocombat] item:4541", "stone dropped while on cooldown")
        advance(125)
        eq(W.macros[GetMacroIndexByName("Larder HP")].body,
            "#showtooltip\n/castsequence [combat] reset=combat item:19013, item:13446, item:13446, item:13446, item:13446\n/use [nocombat] item:4541",
            "stone re-added when cooldown ends")

        -- Bag scans only after the bags changed: cooldown events (all the
        -- time while items and spells are used) and the rebuilds they bring
        -- reuse the last scan, which made a table per occupied slot.
        local scans = Core.scans
        for _ = 1, 5 do
            W.cooldowns[19013] = { W.now, 120 }
            fire("BAG_UPDATE_COOLDOWN"); advance(3)
            W.cooldowns = {}
            fire("BAG_UPDATE_COOLDOWN"); advance(3)
        end
        eq(Core.scans, scans, "cooldown updates scan no bag")
        eq(W.macros[GetMacroIndexByName("Larder HP")].body,
            "#showtooltip\n/castsequence [combat] reset=combat item:19013, item:13446, item:13446, item:13446, item:13446\n/use [nocombat] item:4541",
            "and still follow the cooldown")
        collectgarbage("collect")
        collectgarbage("stop")
        local kb = collectgarbage("count")
        for _ = 1, 100 do Core.ScanBags() end
        kb = collectgarbage("count") - kb
        collectgarbage("restart")
        check(kb < 1, ("100 reads of unchanged bags make next to no garbage (%.2f KB)"):format(kb))
        -- A change the game reports (BAG_UPDATE_DELAYED): scanned again.
        table.insert(W.bags[0], { itemID = 8950, stackCount = 2 })
        fire("BAG_UPDATE_DELAYED"); advance(1)
        eq(Core.scans, scans + 1, "a bag change: one new scan")
        eq(W.macros[GetMacroIndexByName("Larder HP")].body,
            "#showtooltip\n/castsequence [combat] reset=combat item:19013, item:13446, item:13446, item:13446, item:13446\n/use [nocombat] item:8950",
            "the new food picked up")
        table.remove(W.bags[0])
        fire("BAG_UPDATE_DELAYED"); advance(1)
        -- A loading screen: the bags are read afresh after it.
        scans = Core.scans
        fire("PLAYER_ENTERING_WORLD"); advance(2)
        eq(Core.scans, scans + 1, "after a loading screen: one new scan")
        -- A change the game didn't report: kept until /larder rebuild,
        -- which reads the bags again.
        table.insert(W.bags[0], { itemID = 8950, stackCount = 2 })
        fire("BAG_UPDATE_COOLDOWN"); advance(3)
        check(not W.macros[GetMacroIndexByName("Larder HP")].body:find("8950"), "an unreported change: the last scan kept")
        slash("rebuild"); advance(1)
        check(W.macros[GetMacroIndexByName("Larder HP")].body:find("item:8950"), "/larder rebuild reads the bags again")
        table.remove(W.bags[0])
        slash("rebuild"); advance(1)
        check(not W.macros[GetMacroIndexByName("Larder HP")].body:find("8950"), "and again")
        -- Empty slots (a bag bigger than what's in it) are skipped without
        -- asking for their item info.
        do
            local filled = #W.bags[0]
            local before = {}
            for id, n in pairs(Core.ScanBags()) do before[id] = n end
            W.bags[0].size = filled + 4
            local realInfo, infos = C_Container.GetContainerItemInfo, 0
            C_Container.GetContainerItemInfo = function(...) infos = infos + 1 return realInfo(...) end
            Core.BagsChanged()
            local counts = Core.ScanBags()
            C_Container.GetContainerItemInfo = realInfo
            eq(infos, filled, "empty slots: no item info asked for")
            for id, n in pairs(before) do eq(counts[id], n, "empty slots: the same count of " .. id) end
            W.bags[0].size = nil
            Core.BagsChanged()
        end

        -- Slash commands
        slash("order potion"); advance(1)
        eq(W.macros[GetMacroIndexByName("Larder HP")].body,
            "#showtooltip\n/castsequence [combat] reset=combat item:13446, item:19013, item:13446, item:13446, item:13446\n/use [nocombat] item:4541",
            "/larder order potion")
        slash("off")
        bag({})
        fire("BAG_UPDATE_DELAYED"); advance(1)
        check(W.macros[GetMacroIndexByName("Larder HP")].body:find("4541"), "/larder off stops updates")
        slash("rebuild")
        check(W.printed[#W.printed]:find("/larder on"), "rebuild while off explains")
        slash("status")
        slash("help")

        -- Macro window open: updates wait for it to close.
        slash("on"); advance(1)
        bag({ { 8950 } })
        MacroFrame:Show()
        local edits = W.editCount
        fire("BAG_UPDATE_DELAYED"); advance(1)
        eq(W.editCount, edits, "no edits while macro window is open")
        MacroFrame:Hide(); advance(1)
        eq(W.macros[GetMacroIndexByName("Larder HP")].body, "#showtooltip\n/use [nocombat] item:8950",
            "update applied when macro window closes")
    end

    do -- full character macro slots fall back to account
        start()
        for i = 1, 18 do table.insert(W.macros, { name = "m" .. i, body = "", perCharacter = true }) end
        fire("PLAYER_ENTERING_WORLD"); fire("UPDATE_MACROS"); advance(2)
        eq(W.macros[GetMacroIndexByName("Larder HP")].perCharacter, false, "falls back to account macro")
    end

    do -- both macro pools full: one warning, nothing created
        start()
        for i = 1, 18 do table.insert(W.macros, { name = "c" .. i, body = "", perCharacter = true }) end
        for i = 1, 120 do table.insert(W.macros, { name = "a" .. i, body = "", perCharacter = false }) end
        fire("PLAYER_ENTERING_WORLD"); fire("UPDATE_MACROS"); advance(2)
        eq(GetMacroIndexByName("Larder HP"), 0, "nothing created when full")
        local warnings = 0
        for _, line in ipairs(W.printed) do if line:find("slots are full") then warnings = warnings + 1 end end
        eq(warnings, 1, "full warning shown once")
    end

    do -- no-mana class gets no MP macro; level-up uses the new level
        start()
        W.player.maxPower = 0
        W.player.level = 44; W.minLevel[13446] = 45
        bag({ { 13446 }, { 8079 } })
        fire("PLAYER_ENTERING_WORLD"); advance(6)
        eq(GetMacroIndexByName("Larder MP"), 0, "no MP macro without mana")
        eq(W.macros[GetMacroIndexByName("Larder HP")].body,
            '#showtooltip\n/run print("Larder: no food, healthstones, healing potions or bandages in your bags.")', "potion above level")
        local before = #W.printed
        slash("status")
        local found = false
        for i = before + 1, #W.printed do
            if W.printed[i]:find("Larder MP: not used on this character") then found = true end
        end
        check(found, "status works without an MP macro")
        fire("PLAYER_LEVEL_UP", 45); advance(1)
        eq(db().level, nil, "level override not saved")
        eq(W.macros[GetMacroIndexByName("Larder HP")].body, "#showtooltip\n/use [combat] item:13446", "level-up applies new level")
    end

    do -- combat: stone cooldown timer firing mid-combat defers, applied after
        start()
        bag({ { 19013 }, { 13446 } })
        W.cooldowns[19013] = { W.now, 10 }
        fire("PLAYER_ENTERING_WORLD"); advance(6)
        eq(W.macros[GetMacroIndexByName("Larder HP")].body, "#showtooltip\n/use [combat] item:13446", "stone left out")
        W.combat = true
        advance(20)
        eq(W.macros[GetMacroIndexByName("Larder HP")].body, "#showtooltip\n/use [combat] item:13446", "no edit in combat")
        W.combat = false
        fire("PLAYER_REGEN_ENABLED"); advance(1)
        check(W.macros[GetMacroIndexByName("Larder HP")].body:find("19013"), "stone added after combat")
    end

    do -- levelling: XP food in the macro, tip once, Well Fed aura flips it
        start()
        W.player.level = 30
        W.instant[4594] = { 0, 5 }; W.spells[4594] = 40
        W.instant[8953] = { 0, 5 }; W.spells[8953] = 42
        W.descs[40] = "Restores 841 health over 27 sec. Must remain seated while eating. If you spend at least 10 sec eating, you will become well fed and gain 12 Fishing Skill for 15 min. Additionally, experience gained from kills is increased by 5%."
        W.descs[42] = "Restores 2148 health over 27 sec. Must remain seated while eating."
        bag({ { 4594 }, { 8953 } })
        fire("PLAYER_ENTERING_WORLD"); fire("UPDATE_MACROS"); advance(1)
        eq(W.macros[GetMacroIndexByName("Larder HP")].body, "#showtooltip\n/use [nocombat] item:4594", "macro eats XP food")
        local tips = 0
        for _, line in ipairs(W.printed) do if line:find("bonus%-XP") then tips = tips + 1 end end
        eq(tips, 1, "XP tip shown")
        W.wellFed = true
        fire("UNIT_AURA", "player"); advance(1)
        eq(W.macros[GetMacroIndexByName("Larder HP")].body, "#showtooltip\n/use [nocombat] item:8953", "Well Fed: plain food")
        local edits = W.editCount
        fire("UNIT_AURA", "player"); fire("UNIT_AURA", "target"); advance(1)
        eq(W.editCount, edits, "unrelated aura changes do nothing")
        W.wellFed = false
        fire("UNIT_AURA", "player"); advance(1)
        tips = 0
        for _, line in ipairs(W.printed) do if line:find("bonus%-XP") then tips = tips + 1 end end
        eq(tips, 1, "tip only once per session")
        local unitAura = frame.events.UNIT_AURA
        check(type(unitAura) == "table" and #unitAura == 1 and unitAura[1] == "player", "UNIT_AURA registered for the player only")

        -- A German client: Well Fed is "Satt" and still flips the food choice.
        W.spellNames[19705], W.wellFedName = "Satt", "Satt"
        W.wellFed = true
        fire("UNIT_AURA", "player"); advance(1)
        eq(W.macros[GetMacroIndexByName("Larder HP")].body, "#showtooltip\n/use [nocombat] item:8953", "German Well Fed: plain food")
        W.wellFed = false
        fire("UNIT_AURA", "player"); advance(1)
        eq(W.macros[GetMacroIndexByName("Larder HP")].body, "#showtooltip\n/use [nocombat] item:4594", "German, no buff: XP food")
        W.spellNames[19705], W.wellFedName = nil, "Well Fed"
        for k in pairs(ns.Core.auraNames) do ns.Core.auraNames[k] = nil end

        -- Aura change in combat waits for combat to end.
        W.combat = true; W.wellFed = true
        fire("UNIT_AURA", "player"); advance(1)
        eq(W.macros[GetMacroIndexByName("Larder HP")].body, "#showtooltip\n/use [nocombat] item:4594", "no change in combat")
        W.combat = false
        fire("PLAYER_REGEN_ENABLED"); advance(1)
        eq(W.macros[GetMacroIndexByName("Larder HP")].body, "#showtooltip\n/use [nocombat] item:8953", "applied after combat")
        W.wellFed = false
        fire("UNIT_AURA", "player"); advance(1)

        -- Secret auras: never read in combat, and a refused read changes nothing.
        W.auraReads = 0; W.combat = true; W.wellFed = true
        fire("UNIT_AURA", "player"); advance(1)
        eq(W.auraReads, 0, "auras are not read in combat")
        W.combat = false; W.auraReadsRefused = true
        fire("PLAYER_REGEN_ENABLED"); advance(1)
        fire("UNIT_AURA", "player"); advance(1)
        eq(W.macros[GetMacroIndexByName("Larder HP")].body, "#showtooltip\n/use [nocombat] item:4594", "secret auras: last known state kept")
        W.auraReadsRefused = false
        advance(11)
        eq(W.macros[GetMacroIndexByName("Larder HP")].body, "#showtooltip\n/use [nocombat] item:8953", "readable again: rechecked without an aura event")
        W.aurasSecret = true -- C_Secrets.ShouldAurasBeSecret() says so
        W.wellFed = false; W.auraReads = 0
        fire("UNIT_AURA", "player"); advance(1)
        eq(W.auraReads, 0, "C_Secrets says secret: no reads")
        eq(W.macros[GetMacroIndexByName("Larder HP")].body, "#showtooltip\n/use [nocombat] item:8953", "C_Secrets: last known state kept")
        W.aurasSecret = false
        -- A buff's name comes back secret although nothing said so.
        W.secretBuffName = true
        W.wellFed = false
        fire("UNIT_AURA", "player"); advance(1)
        eq(W.macros[GetMacroIndexByName("Larder HP")].body, "#showtooltip\n/use [nocombat] item:8953", "secret values: last known state kept")
        W.secretBuffName = false
        fire("UNIT_AURA", "player"); advance(1)
        eq(W.macros[GetMacroIndexByName("Larder HP")].body, "#showtooltip\n/use [nocombat] item:4594", "and updated once readable")

        -- /larder xpfood off|on
        slash("xpfood off"); advance(1)
        eq(W.macros[GetMacroIndexByName("Larder HP")].body, "#showtooltip\n/use [nocombat] item:8953", "xpfood off")
        slash("xpfood on"); advance(1)
        eq(W.macros[GetMacroIndexByName("Larder HP")].body, "#showtooltip\n/use [nocombat] item:4594", "xpfood on")

        -- XP turned off at an XP vendor: not levelling.
        W.xpDisabled = true
        fire("BAG_UPDATE_DELAYED"); advance(1)
        eq(W.macros[GetMacroIndexByName("Larder HP")].body, "#showtooltip\n/use [nocombat] item:8953", "XP disabled: plain food")
        W.xpDisabled = false
        fire("BAG_UPDATE_DELAYED"); advance(1)

        -- Reaching level 60 (cap is 60 even though the client reports 80).
        fire("PLAYER_LEVEL_UP", 60); advance(1)
        eq(W.macros[GetMacroIndexByName("Larder HP")].body, "#showtooltip\n/use [nocombat] item:8953", "at 60: plain food")
    end

    do -- XP drink in the MP macro, with "drink" wording in the tip
        start()
        W.player.level = 30
        W.instant[900050] = { 0, 5 }; W.spells[900050] = 50; W.names[900050] = "Riverglade Tea"
        W.descs[50] = "Restores 1500 mana over 24 sec. Must remain seated while drinking. If you spend at least 10 sec drinking you will become well fed and experience gained from kills is increased by 5%."
        W.instant[1708] = { 0, 5 }; W.spells[1708] = 51
        W.descs[51] = "Restores 1344 mana over 27 sec. Must remain seated while drinking."
        bag({ { 900050 }, { 1708 } })
        fire("PLAYER_ENTERING_WORLD"); fire("UPDATE_MACROS"); advance(1)
        eq(W.macros[GetMacroIndexByName("Larder MP")].body, "#showtooltip\n/use [nocombat] item:900050", "MP drinks XP drink")
        local found = false
        for _, line in ipairs(W.printed) do if line:find("Larder MP will drink Riverglade Tea") then found = true end end
        check(found, "tip says drink for MP")
    end

    do -- options window
        start()
        bag({ { 8950, 3 }, { 13446 }, { 8079, 10 } })
        fire("PLAYER_ENTERING_WORLD"); fire("UPDATE_MACROS"); advance(2)

        slash("config")
        local f = ns.GetConfigFrame()
        check(f ~= nil, "config window built")
        eq(f:IsShown(), true, "config window shown")
        eq(_G[UISpecialFrames[#UISpecialFrames]], f, "Esc closes the window")
        eq(#f.checks, 10, "ten toggles")
        eq(f.checks[1].IsOn(), true, "updates toggle reflects db")
        eq(f.checks[5].IsOn(), false, "order toggle reflects db")
        check(f.hp:GetText():find("Larder HP") and f.hp:GetText():find("8950"), "HP pick line shows resting food")
        check(f.mp:GetText():find("8079"), "MP pick line shows water")

        local function click(i)
            local cb = f.checks[i]
            cb.scripts.OnClick(cb)
        end

        -- Potion first: db changes and the macro is rebuilt.
        click(5)
        eq(db().order, "potion", "order toggle sets db.order")
        advance(1)
        eq(W.macros[GetMacroIndexByName("Larder HP")].body,
            "#showtooltip\n/use [combat] item:13446\n/use [nocombat] item:8950", "rebuild after toggle")

        click(4); eq(db().buffFood, true, "buff food toggle")
        click(2); eq(db().xpFood, false, "xp food toggle")
        click(10); eq(db().perCharacter, false, "per character toggle")

        -- Turning updates off stops rebuilds; Rebuild now after turning on works.
        click(1); eq(db().enabled, false, "updates toggle")
        bag({ { 4540 } })
        fire("BAG_UPDATE_DELAYED"); advance(1)
        check(W.macros[GetMacroIndexByName("Larder HP")].body:find("8950"), "no rebuild while off")
        click(1); eq(db().enabled, true, "updates back on")
        f.rebuild.scripts.OnClick(f.rebuild)
        eq(W.macros[GetMacroIndexByName("Larder HP")].body, "#showtooltip\n/use [nocombat] item:4540", "rebuild now")
        check(f.hp:GetText():find("4540"), "pick line refreshed after rebuild")
        -- Rebuild now reads the bags again, even after a change the game
        -- didn't report.
        W.bags[0] = { { itemID = 4541, stackCount = 1 } }
        f.rebuild.scripts.OnClick(f.rebuild)
        eq(W.macros[GetMacroIndexByName("Larder HP")].body, "#showtooltip\n/use [nocombat] item:4541",
            "rebuild now reads the bags again")
        bag({ { 4540 } })
        f.rebuild.scripts.OnClick(f.rebuild)

        -- Pick lines refresh after a rebuild triggered by bags.
        bag({ { 8950 } })
        fire("BAG_UPDATE_DELAYED"); advance(1)
        check(f.hp:GetText():find("8950"), "pick line refreshed on bag change")

        -- Combat: note shows a pending update.
        W.combat = true
        bag({ { 4540 } })
        fire("BAG_UPDATE_DELAYED"); advance(1)
        check(f.note:GetText():find("waiting"), "pending note shown")
        W.combat = false
        fire("PLAYER_REGEN_ENABLED"); advance(1)
        eq(f.note:GetText(), "", "pending note cleared")

        -- Rebuild clicked in combat explains it will happen afterwards.
        W.combat = true
        f.rebuild.scripts.OnClick(f.rebuild)
        check(W.printed[#W.printed]:find("will rebuild afterwards"), "rebuild in combat explains")
        -- Turning updates off while an update is owed clears the note.
        check(f.note:GetText():find("waiting"), "pending before turning off")
        click(1)
        eq(f.note:GetText(), "", "turning updates off clears the pending note")
        W.combat = false
        click(1)
        advance(1)

        -- Character-macro toggle explains how to move existing macros.
        click(10)
        check(W.printed[#W.printed]:find("Delete the existing Larder macros"), "per-character toggle explains")
        eq(f.word:GetText(), "larder", "wordmark in the header")
        eq(f.checks[1].label:GetText(), "Keep the macros updated automatically", "toggle label")
        -- Tabs: Settings shown first; About shows the version and other addons.
        eq(f.pages.settings:IsShown(), true, "settings tab shown first")
        f.tabs.about.scripts.OnClick(f.tabs.about)
        eq(f.pages.about:IsShown(), true, "about tab opens")
        eq(f.pages.settings:IsShown(), false, "settings tab hidden")
        local version = T.world.addons[build.addon].meta.Version
        eq(f.version:GetText(), build.isFathom and ("v" .. version .. " (in Fathom)") or ("v" .. version),
            "about shows the version from the TOC")
        eq(f.others[1].title:GetText(), "RaidSage Bridge", "about lists RaidSage Bridge")
        eq(f.others[1].state:GetText(), "not installed", "and whether it is installed")
        f.tabs.settings.scripts.OnClick(f.tabs.settings)

        slash("config")
        eq(f:IsShown(), false, "second /larder config closes it")
        slash("config")
        eq(f:IsShown(), true, "and opens it again")
    end

    do -- icon: always the "?" so #showtooltip can follow [combat]
        start()
        bag({ { 8950 }, { 13446 } })
        -- A macro saved by an older version with the food's picture frozen in,
        -- and the same body Larder would write now.
        table.insert(W.macros, { name = "Larder HP", icon = 133950, perCharacter = true,
            body = "#showtooltip\n/use [combat] item:13446\n/use [nocombat] item:8950" })
        fire("PLAYER_ENTERING_WORLD"); fire("UPDATE_MACROS"); advance(1)
        eq(W.macros[1].icon, 134400, "frozen icon repaired on first update")
        eq(W.macros[1].body, "#showtooltip\n/use [combat] item:13446\n/use [nocombat] item:8950", "body unchanged by repair")
        local edits = W.editCount
        fire("BAG_UPDATE_DELAYED"); advance(1)
        eq(W.editCount, edits, "no further writes once repaired")
        bag({ { 4540 }, { 13446 } })
        fire("BAG_UPDATE_DELAYED"); advance(1)
        eq(W.macros[1].icon, 134400, "edits keep the ? icon")
        eq(W.macros[GetMacroIndexByName("Larder MP")].icon, 134400, "created macros use the ? icon")
    end

    ---------------------------------------------------------------------------
    -- Buff food: parsing, spec weights, Larder Buff macro, XP reminder
    ---------------------------------------------------------------------------

    local SAGEFISH = "Restores 234 health over 21 sec. Must remain seated while eating. If you spend at least 10 sec eating, you will become well fed and gain 4 Spell Damage for 15 min. Additionally, experience gained from kills is increased by 5%."
    local WOLF = "Restores 58 health over 18 sec. Must remain seated while eating. If you spend at least 10 sec eating, you will become well fed and gain 1 Agility for 15 min. Additionally, experience gained from kills is increased by 5%."
    local COD = "Restores 841 health over 27 sec. Must remain seated while eating. If you spend at least 10 sec eating, you will become well fed and gain 12 Fishing Skill for 15 min. Additionally, experience gained from kills is increased by 5%."

    local function setupBuffFood()
        W.instant[21072] = { 0, 5 }; W.spells[21072] = 60; W.descs[60] = SAGEFISH; W.names[21072] = "Smoked Sagefish"
        W.instant[2680] = { 0, 5 }; W.spells[2680] = 61; W.descs[61] = WOLF; W.names[2680] = "Spiced Wolf Meat"
        W.instant[4594] = { 0, 5 }; W.spells[4594] = 62; W.descs[62] = COD; W.names[4594] = "Rockscale Cod"
    end

    do -- tooltip parsing (exact WoW Forever texts)
        local B = ns.Buff
        local function parsed(text)
            local t = B.Parse(text:lower())
            local keys = {}
            for k, v in pairs(t) do table.insert(keys, k .. "=" .. v) end
            table.sort(keys)
            return table.concat(keys, ",")
        end
        eq(parsed(SAGEFISH), "sp=4,xp=5", "Smoked Sagefish: spell damage and XP")
        eq(parsed(WOLF), "agi=1,xp=5", "Spiced Wolf Meat: agility and XP")
        eq(parsed(COD), "xp=5", "Rockscale Cod: fishing is not a weighted stat")
        eq(parsed("you will become well fed and gain 12 Stamina and Spirit for 15 min."), "spi=12,sta=12", "stamina and spirit")
        eq(parsed("you will become well fed and restore 8 mana every 5 seconds for 15 min."), "mp5=8", "mana per 5")
        eq(parsed("well fed: increases spell damage done by up to 22 for 10 min."), "sp=22", "classic spell damage wording")
        eq(parsed("restores 100 health. no buff."), "", "plain food has no stats")
        eq(parsed("well fed: increases stamina and spirit by 12 for 15 min."), "spi=12,sta=12", "stamina and spirit by N")
        eq(parsed("well fed: increases stamina by 10 and spirit by 6 for 15 min."), "spi=6,sta=10", "two stats, two amounts")
        eq(parsed("you will become well fed and gain 10 agility and 6 spirit."), "agi=10,spi=6", "number-first pairs")
        eq(B.Describe({ sp = 4, xp = 5 }), "+4 Spell, +5% XP", "describe")
    end

    do -- per-spec choice between XP buff foods
        start()
        setupBuffFood()
        local function pick(specKey, level, overrides)
            W.player.level = level or 30
            local leveling = W.player.level < 60
            local best = Core.PickBuff(Core.ScanBags(), { leveling = leveling, xpFood = true,
                weights = ns.Buff.Weights(specKey, overrides) })
            return best and best.id
        end
        bag({ { 2680, 5 }, { 21072, 5 }, { 4594, 5 } })
        eq(pick("PRIEST:shadow"), 21072, "shadow priest levelling: Sagefish")
        eq(pick("ROGUE:combat"), 2680, "rogue levelling: Wolf Meat")
        eq(pick("PRIEST:shadow", 30, { ["PRIEST:shadow"] = { agi = 10 } }), 2680, "player weights override defaults")
        bag({ { 4594, 5 } })
        eq(pick("WARRIOR:arms"), 4594, "warrior with only Cod: XP still counts")
        eq(pick("WARRIOR:arms", 60), nil, "at the cap, no-stat Cod is not buff food")
        bag({ { 2680, 5 }, { 21072, 5 } })
        eq(pick("PRIEST:shadow", 60), 21072, "at the cap: still by stats")
        eq(Core.BuffBody({ id = 21072 }), "#showtooltip\n/use [nocombat] item:21072", "buff macro body")
        W.player.level = 60
    end

    do -- HP macro: between XP foods, the spec's stats win over heal amount
        start()
        setupBuffFood()
        W.instant[3729] = { 0, 5 }; W.spells[3729] = 63; W.names[3729] = "Soothing Turtle Bisque"
        W.descs[63] = "Restores 552 health over 21 sec. Must remain seated while eating. If you spend at least 10 sec eating, you will become well fed and gain 5 Stamina for 15 min. Additionally, experience gained from kills is increased by 5%."
        W.player.level = 30
        bag({ { 4594, 5 }, { 3729, 5 } })
        local settings = { leveling = true, weights = ns.Buff.Weights("PRIEST:shadow") }
        local _, chosen = Core.BuildBody(hp, Core.Rank(Core.ScanBags(), settings), settings, W.now)
        eq(chosen.rest, 3729, "Stamina XP food beats Rockscale Cod's Fishing for a shadow priest")
        eq(chosen.restXp, true, "still flagged as the XP pick")
        settings.xpBySpec = false
        _, chosen = Core.BuildBody(hp, Core.Rank(Core.ScanBags(), settings), settings, W.now)
        eq(chosen.rest, 4594, "xpchoice health: the XP food that heals most")
        W.player.level = 60
    end

    do -- bandages: Larder HP's last resort
        start()
        local function build(settings)
            return Core.BuildBody(hp, Core.Rank(Core.ScanBags(), settings), settings, W.now)
        end
        W.instant[8953] = { 0, 5 }; W.spells[8953] = 42
        W.descs[42] = "Restores 2148 health over 27 sec. Must remain seated while eating."
        bag({ { 8953, 5 }, { 1251, 10 }, { 6450, 3 } })
        local body, chosen = build({ firstAid = 150 })
        eq(chosen.rest, 8953, "food still wins out of combat")
        eq(body, "#showtooltip\n/use [combat,@player] item:6450\n/use [nocombat] item:8953", "no stone or potion: best bandage in combat")
        bag({ { 5512 }, { 118, 2 }, { 1251, 10 } })
        body = build({ firstAid = 150 })
        eq(body, "#showtooltip\n/use [combat,mod:shift,@player] item:1251\n/castsequence [combat,nomod:shift] reset=combat item:5512, item:118, item:118, item:118, item:118\n/use [nocombat,@player] item:1251",
            "stone and potion in combat, shift-click bandages; bandage out of combat when there's no food")
        bag({ { 118, 2 }, { 1251, 10 } })
        body, chosen = build({ firstAid = 150 })
        eq(body, "#showtooltip\n/use [combat,mod:shift,@player] item:1251\n/use [combat,nomod:shift] item:118\n/use [nocombat,@player] item:1251",
            "potion only: shift-click bandages")
        eq(chosen.shiftBandage, 1251, "status knows the shift-click bandage")
        body = build({ firstAid = 150, bandage = false })
        eq(body, "#showtooltip\n/use [combat] item:118", "bandage off: no shift line")
        bag({ { 1251, 10 }, { 6450, 3 } })
        body, chosen = build({ firstAid = 50 })
        eq(chosen.bandage, 1251, "Silk Bandage needs First Aid 100: Linen instead")
        eq(body, "#showtooltip\n/use [combat,@player] item:1251\n/use [nocombat,@player] item:1251", "bandage both ways when it's all you have")
        W.unusable[1251] = true; W.unusable[6450] = true
        body = build({})
        eq(body:find("item:", 1, true), nil, "no First Aid (client says unusable): no bandage")
        W.unusable[1251] = nil; W.unusable[6450] = nil
        body = build({ firstAid = 150, bandage = false })
        eq(body:find("item:", 1, true), nil, "/larder bandage off")
        _, chosen = build({})
        eq(chosen.bandage, 6450, "skill unknown to the client: trust IsUsableItem")

        -- First Aid skill from the client.
        GetNumSkillLines = function() return 2 end
        GetSkillLineInfo = function(i)
            if i == 1 then return "Secondary Skills", true end
            return "First Aid", false, nil, 120
        end
        eq(Core.FirstAidSkill(), 120, "classic skill lines")
        GetSkillLineInfo = function() return "Cooking", false, nil, 50 end
        eq(Core.FirstAidSkill(), nil, "First Aid not listed: unknown, IsUsableItem decides")
        GetNumSkillLines, GetSkillLineInfo = nil, nil
        GetProfessions = function() return nil, nil, nil, nil, nil, 7 end
        GetProfessionInfo = function(i) if i == 7 then return "First Aid", 0, 225, 300, 0, 0, 129 end end
        eq(Core.FirstAidSkill(), 225, "profession API")
        GetProfessions, GetProfessionInfo = nil, nil
        eq(Core.FirstAidSkill(), nil, "no API: unknown")
    end

    do -- spec detection
        local B = ns.Buff
        W.player.level = 30
        W.player.spec = 3; W.specNames = { [3] = "Shadow" }
        eq(B.DetectSpec("PRIEST"), "shadow", "specialization API")
        W.player.spec = nil
        W.talentTabs = { { "Discipline", 2 }, { "Holy", 0 }, { "Shadow", 14 } }
        eq(B.DetectSpec("PRIEST"), "shadow", "classic talent tabs: most points")
        W.talentTabs = { { "Arms", 2 }, { "Fury", 1 }, { "Protection", 0 } }
        eq(B.DetectSpec("WARRIOR"), "arms", "under 5 points: class default")
        W.talentTabs = { { "Assassination", 10 }, { "Outlaw", 10 }, { "Subtlety", 0 } }
        eq(B.DetectSpec("ROGUE"), "combat", "tie: class default")
        W.talentTabs = { { "Balance", 0 }, { "Feral Combat", 20 }, { "Restoration", 0 } }
        eq(B.DetectSpec("DRUID"), "feral", "feral combat tab")
        W.talentTabs = nil
        W.player.level = 60
    end

    do -- Larder Buff macro, slash commands and settings
        start()
        setupBuffFood()
        W.player.level = 30
        W.player.spec = 3; W.specNames = { [3] = "Shadow" }
        bag({ { 2680, 5 }, { 21072, 5 }, { 4594, 5 }, { 8950, 5 } })
        fire("PLAYER_ENTERING_WORLD"); fire("UPDATE_MACROS"); advance(2)
        local function buffBody() return W.macros[GetMacroIndexByName("Larder Buff")].body end
        eq(buffBody(), "#showtooltip\n/use [nocombat] item:21072", "Larder Buff on Sagefish for shadow")

        slash("spec discipline"); advance(1)
        eq(db().spec, "discipline", "spec set")
        slash("spec warrior")
        eq(db().spec, "discipline", "invalid spec rejected")
        check(W.printed[#W.printed]:find("discipline, holy, shadow"), "invalid spec lists choices")
        slash("spec auto"); advance(1)

        slash("weight agi 5"); advance(1)
        eq(db().weights["PRIEST:shadow"].agi, 5, "weight stored for the active spec")
        eq(buffBody(), "#showtooltip\n/use [nocombat] item:2680", "edited weight changes the pick")
        slash("weight agi default"); advance(1)
        eq(db().weights["PRIEST:shadow"], nil, "default removes the edit")
        eq(buffBody(), "#showtooltip\n/use [nocombat] item:21072", "back to the default pick")
        slash("weight luck 3")
        check(W.printed[#W.printed]:find("Usage: /larder weight"), "unknown stat explains usage")
        slash("weights")
        check(W.printed[#W.printed]:find("Shadow %(detected%)") and W.printed[#W.printed]:find("sp 1"), "weights listed")
        slash("status")

        -- Config window: spec button and weight boxes.
        slash("config")
        local f = ns.GetConfigFrame()
        eq(f.spec.label:GetText(), "Shadow (auto)", "spec button shows detected spec")
        eq(f.weights.sp:GetText(), "1", "weight box shows default")
        check(f.buff:GetText():find("21072") and f.buff:GetText():find("Spell"), "buff pick line")
        f.weights.agi:SetText("5")
        f.weights.agi.scripts.OnEnterPressed(f.weights.agi); advance(1)
        eq(db().weights["PRIEST:shadow"].agi, 5, "weight edited in the window")
        eq(buffBody(), "#showtooltip\n/use [nocombat] item:2680", "window edit rebuilds the macro")
        f.weights.agi:SetText("abc")
        f.weights.agi.scripts.OnEnterPressed(f.weights.agi)
        eq(db().weights["PRIEST:shadow"].agi, 5, "invalid input ignored")
        eq(f.weights.agi:GetText(), "5", "box restored after invalid input")
        f.reset.scripts.OnClick(f.reset); advance(1)
        eq(db().weights["PRIEST:shadow"], nil, "Defaults button resets the spec")
        f.spec.scripts.OnClick(f.spec)
        eq(db().spec, "discipline", "spec button cycles from auto to the first spec")
        eq(f.spec.label:GetText(), "Discipline", "spec button label")
        f.spec.scripts.OnClick(f.spec); f.spec.scripts.OnClick(f.spec); f.spec.scripts.OnClick(f.spec)
        eq(db().spec, "auto", "and back to auto")
        slash("config")

        -- Turning the buff macro off stops writing it.
        slash("buffmacro off"); advance(1)
        bag({ { 2680, 5 }, { 8950, 5 } })
        fire("BAG_UPDATE_DELAYED"); advance(1)
        eq(buffBody(), "#showtooltip\n/use [nocombat] item:21072", "buff macro left alone when off")
        W.player.level = 60
    end

    do -- missing-XP-buff reminder
        start()
        setupBuffFood()
        W.player.level = 30
        bag({ { 21072, 5 } })
        fire("PLAYER_ENTERING_WORLD"); fire("UPDATE_MACROS"); advance(2)
        local r = ns.GetReminderFrame()
        -- The buffs the test changes reach the reminder as in game: through
        -- an aura event, which drops the shared buff list.
        local function refresh()
            fire("UNIT_AURA", "player")
            ns.RefreshReminder()
        end
        check(r and r:IsShown(), "shown while levelling outside a city without an XP buff")
        eq(r.icon.texture, 1000000 + 21072, "shows the buff food it would eat")
        -- The box fits its text (2026-11-25: a wider font ran past
        -- the right edge): icon, gap, the wider line and padding.
        local function fits(box)
            local need = 9 + 26 + 8 + math.max(box.text:GetStringWidth(), box.sub:GetStringWidth()) + 12
            return box:GetWidth() >= need and box:GetHeight() >= box.text:GetStringHeight() + box.sub:GetStringHeight() + 2
        end
        eq(r.text:GetText(), "No XP buff", "the title")
        eq(r.sub:GetText(), "Eat your Larder Buff food", "the line under it")
        check(fits(r), "the box holds both lines")
        eq(r:GetWidth(), 190, "never narrower than before")
        -- Dropped after a drag: anchored by its centre again, so a later
        -- resize grows around where it was put.
        r.scripts.OnDragStop(r)
        eq(point(r)[1], "CENTER", "anchored by its centre after a drag")
        if build.isFathom then
            -- Fathom's text size for frames in the world, applied live:
            -- larger text, and the box grows to hold it.
            local Themes = T.world.addons.Fathom.ns.Themes
            local w, h = r:GetWidth(), r:GetHeight()
            Themes.SetFrameText(1.5)
            eq(r.sub.font[2], math.floor(10.5 * 1.5 + 0.5), "the line follows the frame text size")
            check(r:GetWidth() > w and r:GetHeight() > h, "the box grows with its text")
            check(fits(r), "and still holds both lines")
            Themes.SetFrameText(1)
            eq(r:GetWidth(), w, "and shrinks back")
            -- Another font chosen and applied: the reminder's text in it.
            local mono
            for _, ch in ipairs(Themes.FONT_CHOICES) do
                if ch.text == "JetBrains Mono" then mono = ch.value end
            end
            Themes.SetChosenFont("body", mono)
            eq(r.sub.font[1], mono, "a chosen font reaches the reminder's text")
            check(fits(r), "and the box holds it")
            Themes.SetChosenFont("body", nil)
            check(r.sub.font[1] ~= mono, "and the theme's font comes back")
        end

        W.resting = true; refresh()
        eq(r:IsShown(), false, "hidden in a city or inn")
        slash("status")
        local said = false
        for _, line in ipairs(W.printed) do if line:find("reminder: hidden, resting") then said = true end end
        check(said, "status says why the reminder is hidden")
        -- Sleeping bag: Well-Rested turns resting on outside towns too.
        W.wellRested = true
        refresh()
        eq(r:IsShown(), true, "Well-Rested in the wild: resting is ignored")
        W.mapID = 84; refresh()
        eq(r:IsShown(), false, "Well-Rested in Stormwind: hidden")
        W.mapID = nil; W.zone = "Orgrimmar"; refresh()
        eq(r:IsShown(), false, "Well-Rested in a capital by zone name: hidden")
        W.zone = nil; W.wellRested = false
        W.resting = false; W.player.dead = true; refresh()
        eq(r:IsShown(), false, "hidden while dead")
        W.player.dead = false
        W.player.taxi = true; refresh()
        eq(r:IsShown(), false, "hidden on a flight path")
        W.player.taxi = false; refresh()
        eq(r:IsShown(), true, "back after landing")
        W.wellFed = true; W.wellFedSpell = 70; W.descs[70] = "Spell damage increased by 4. Experience gained from kills increased by 5%."
        refresh()
        eq(r:IsShown(), false, "hidden with an XP Well Fed buff")
        W.descs[70] = "Stamina increased by 5."
        refresh()
        eq(r:IsShown(), false, "Forever: Well Fed text lists only the stat, still counts")
        W.descs[70] = nil
        refresh()
        eq(r:IsShown(), false, "buff text not loaded yet: still counts")
        -- A German client: the buff is "Satt", found by its spell ID's name.
        W.spellNames[19705], W.wellFedName = "Satt", "Satt"
        refresh()
        eq(r:IsShown(), false, "German client: Well Fed found by spell ID")
        eq(ns.Core.AuraName("wellFed"), "Satt", "the client's own name is used")
        W.wellFed = false; refresh()
        eq(r:IsShown(), true, "German client: shows again without the buff")
        W.wellFed = true
        W.spellNames[19705], W.wellFedName = nil, "Well Fed"
        for k in pairs(ns.Core.auraNames) do ns.Core.auraNames[k] = nil end
        -- No spell name yet: English, not cached, so a name arriving later wins.
        eq(ns.Core.AuraName("wellFed"), "Well Fed", "English fallback while the spell name is unknown")
        W.spellNames[19705] = "Rassasié"
        eq(ns.Core.AuraName("wellFed"), "Rassasié", "a name arriving later is used")
        W.spellNames[19705] = nil
        for k in pairs(ns.Core.auraNames) do ns.Core.auraNames[k] = nil end
        local getName = C_Spell.GetSpellName
        C_Spell.GetSpellName = nil
        eq(ns.Core.AuraName("wellFed"), "Well Fed", "English when the API is missing")
        C_Spell.GetSpellName = getName
        W.wellFed = false; refresh()
        W.combat = true; W.wellFed = true; refresh()
        eq(r:IsShown(), true, "kept as it is in combat")
        W.combat = false; W.wellFed = false
        W.auraReadsRefused = true; refresh()
        eq(r:IsShown(), false, "secret auras: reminder hidden, no error")
        local said2 = false
        slash("status")
        for _, line in ipairs(W.printed) do if line:find("can't be read right now", 1, true) then said2 = true end end
        check(said2, "status explains unreadable buffs")
        W.auraReadsRefused = false; refresh()
        eq(r:IsShown(), true, "back once readable")
        slash("xpreminder off")
        eq(r:IsShown(), false, "turned off with /larder xpreminder off")
        slash("xpreminder on")
        eq(r:IsShown(), true, "and back on")
        -- Size: slash command, mouse wheel, limits, position kept.
        slash("xpreminder size 150")
        eq(r.scale, 1.5, "size 150%")
        eq(db().reminderScale, 1.5, "size saved")
        slash("xpreminder size 900")
        eq(r.scale, 3, "capped at 300%")
        eq(r.scripts.OnMouseWheel, nil, "mouse wheel does not resize it")
        slash("xpreminder size 100")
        eq(db().reminderScale, nil, "100% clears the setting")
        -- Dropped with its centre at (500, 700) on the screen.
        r.GetCenter = function(self) return 500 / self:GetScale(), 700 / self:GetScale() end
        r.scripts.OnDragStop(r)
        ns.SetReminderScale(2)
        eq(point(r)[4] * r.scale, 500, "centre stays put when resized (x)")
        eq(point(r)[5] * r.scale, 700, "centre stays put when resized (y)")
        slash("xpreminder size big")
        check(W.printed[#W.printed]:find("Usage: /larder xpreminder size"), "bad size explains usage")
        slash("config")
        local cf = ns.GetConfigFrame()
        eq(cf.size:GetText(), "200%", "options window shows the size")
        cf.sizeDown.scripts.OnClick(cf.sizeDown)
        eq(r.scale, 1.9, "minus button shrinks it")
        eq(cf.size:GetText(), "190%", "label follows")
        slash("config")
        W.player.level = 60; refresh()
        eq(r:IsShown(), false, "hidden at the level cap")
    end

    do -- the shared host's OnReady queue runs at login (font warm-up)
        start()
        local ran = false
        ns.host:OnReady(function() ran = true end)
        check(not ran, "OnReady waits for login")
        fire("PLAYER_ENTERING_WORLD")
        check(ran, "the shared host runs queued OnReady callbacks at login")
    end

    do -- minimap button
        start()
        fire("PLAYER_ENTERING_WORLD"); fire("UPDATE_MACROS"); advance(2)
        local b = ns.GetMinimapButton()
        if build.isFathom then
            -- Fathom has its own minimap button: Larder's starts hidden.
            check(b == nil or not b:IsShown(), "minimap button hidden by default in Fathom")
            slash("minimap on")
            b = ns.GetMinimapButton()
        end
        check(b and b:IsShown(), "minimap button shown")
        eq(b.icon.texture, "Interface\\AddOns\\" .. build.addon .. "\\media\\logo", "uses the Larder icon")
        local x, y = point(b)[4], point(b)[5]
        check(math.abs(math.sqrt(x * x + y * y) - 75) < 0.01, "sits on the minimap edge")

        b.scripts.OnClick(b, "LeftButton")
        eq(ns.GetConfigFrame():IsShown(), true, "left-click opens the options")
        b.scripts.OnClick(b, "LeftButton")
        eq(ns.GetConfigFrame():IsShown(), false, "and closes them")
        local printed = #W.printed
        b.scripts.OnClick(b, "RightButton")
        check(#W.printed > printed, "right-click prints the status")

        -- Dragging moves it around the edge and saves the angle.
        b.scripts.OnDragStart(b)
        W.cursorPos = { 1000, 700 } -- straight above the centre
        b.scripts.OnUpdate(b)
        b.scripts.OnDragStop(b)
        eq(db().minimap.angle, 90, "angle saved")
        check(math.abs(point(b)[4]) < 0.01 and math.abs(point(b)[5] - 75) < 0.01, "moved to the top")
        eq(b.scripts.OnUpdate, nil, "stops following the cursor")

        b.scripts.OnDragStart(b) -- hidden mid-drag
        slash("minimap off")
        eq(b:IsShown(), false, "/larder minimap off hides it")
        eq(db().minimap.hide, true, "hidden state saved")
        eq(b.scripts.OnUpdate, nil, "not following the cursor while hidden")
        slash("minimap on")
        eq(b:IsShown(), true, "/larder minimap on shows it")

        slash("config")
        local f = ns.GetConfigFrame()
        eq(f.checks[9].IsOn(), true, "options checkbox reflects it")
        f.checks[9].scripts.OnClick(f.checks[9])
        eq(b:IsShown(), false, "options checkbox hides it")
        f.checks[9].scripts.OnClick(f.checks[9])
        eq(b:IsShown(), true, "and shows it again")
        slash("minimap off")
        eq(f.checks[9].IsOn(), false, "slash command updates the open window")
        slash("minimap on")
        slash("config")
    end

    do -- R1.13: gear costs nothing, aura and spell-data events are filtered
        start()
        fire("PLAYER_ENTERING_WORLD"); advance(2)
        -- Gear in the bags: never asked about usability, never cached, no rescans.
        W.instant[7001] = { 4, 0 } -- armour
        W.uncached[7001] = true    -- its item info not loaded yet
        bag({ { 4540, 5 }, { 7001, 1 } })
        local usableAsked = {}
        local realInfo = C_Item.GetItemInfo
        C_Item.GetItemInfo = function(id, ...) usableAsked[id] = true return realInfo(id, ...) end
        local ranked, retry = Core.Rank(Core.ScanBags(), {})
        C_Item.GetItemInfo = realInfo
        check(not usableAsked[7001], "gear never reaches the usable check")
        check(ranked.food and ranked.food[1] and ranked.food[1].id == 4540, "consumables still ranked")
        eq(retry, false, "uncached gear doesn't cause a rescan")
        eq(Core.fallbackCache[7001], nil, "gear is not cached")
        check(Core.Classify(7001) == Core.EMPTY, "gear classifies as the shared empty answer")
        check(not pcall(function() Core.EMPTY.food = 1 end), "the shared empty answer is read-only")

        -- The XP-buff check reads each spell's text once.
        local reads = 0
        local realDesc = C_Spell.GetSpellDescription
        C_Spell.GetSpellDescription = function(id) reads = reads + 1 return realDesc(id) end
        W.player.level = 20
        W.descs[1243] = "Increases Stamina."
        ns.FindXpBuff(); ns.FindXpBuff(); ns.FindXpBuff()
        eq(reads, 1, "a buff's text is read once per session")
        -- A buff whose text hasn't loaded: only its own data event matters.
        ns.xpSpells[1243] = nil
        W.descs[1243] = nil
        ns.FindXpBuff()
        check(ns.xpPending[1243], "waiting for the buff's text")
        C_Spell.GetSpellDescription = realDesc
        local indicator
        for _, f in ipairs(T.frames) do
            if f ~= frame and f.events.SPELL_DATA_LOAD_RESULT and f.events.PLAYER_UPDATE_RESTING then indicator = f end
        end
        check(indicator ~= nil, "found the reminder's event frame")
        local timers = #W.timers
        for id = 1, 50 do indicator.scripts.OnEvent(indicator, "SPELL_DATA_LOAD_RESULT", 5000 + id, true) end
        eq(#W.timers, timers, "unrelated spell data loads are ignored")
        indicator.scripts.OnEvent(indicator, "SPELL_DATA_LOAD_RESULT", 1243, true)
        eq(#W.timers, timers + 1, "the awaited spell's data load refreshes the reminder")
        check(not ns.xpPending[1243], "no longer waiting")
        advance(1)

        -- UNIT_AURA: one handler (Larder.lua's) for Larder and its reminders;
        -- duration and stack refreshes are ignored.
        eq(indicator.events.UNIT_AURA, nil, "the reminder has no UNIT_AURA of its own")
        timers = #W.timers
        fire("UNIT_AURA", "player", { updatedAuraInstanceIDs = { 7 } })
        eq(#W.timers, timers, "reminder: a refreshed aura is ignored")
        local refreshes = 0
        local realRefresh = ns.RefreshReminder
        ns.RefreshReminder = function(...) refreshes = refreshes + 1 return realRefresh(...) end
        fire("UNIT_AURA", "player", { addedAuras = { {} } })
        advance(1)
        ns.RefreshReminder = realRefresh
        check(refreshes >= 1, "reminder: an added aura refreshes")
        W.auraReads = 0
        fire("UNIT_AURA", "player", { updatedAuraInstanceIDs = { 7 } })
        eq(W.auraReads, 0, "Larder: a refreshed aura reads nothing")
        fire("UNIT_AURA", "player", { removedAuraInstanceIDs = { 7 } })
        check(W.auraReads > 0, "Larder: a removed aura is checked")
        W.auraReads = 0
        fire("UNIT_AURA", "player", { isFullUpdate = true })
        check(W.auraReads > 0, "Larder: a full update is checked")
        W.auraReads = 0
        fire("UNIT_AURA", "player")
        check(W.auraReads > 0, "Larder: no update info is checked")
        W.player.level = 60
    end

    do -- R1.13 review: no refresh loop, end-to-end aura filtering, combat
        start()
        W.player.level = 30
        W.instant[4594] = { 0, 5 }; W.spells[4594] = 40
        W.instant[8953] = { 0, 5 }; W.spells[8953] = 42
        W.descs[40] = "Restores 841 health over 27 sec. Must remain seated while eating. If you spend at least 10 sec eating, you will become well fed and gain 12 Fishing Skill for 15 min. Additionally, experience gained from kills is increased by 5%."
        W.descs[42] = "Restores 2148 health over 27 sec. Must remain seated while eating."
        bag({ { 4594 }, { 8953 } })
        -- The client answers each spell-data request with its load result.
        local requests = {}
        C_Spell.RequestLoadSpellData = function(id)
            requests[#requests + 1] = id
            C_Timer.After(0.01, function()
                if W.deliver then W.deliver("SPELL_DATA_LOAD_RESULT", id, W.loadOk ~= false) end
            end)
        end
        -- fire() reaches every frame registered for the event, the
        -- reminder's own included, as in game.
        fire("PLAYER_ENTERING_WORLD"); fire("UPDATE_MACROS"); advance(1)
        W.deliver = fire
        local HP = function() return W.macros[GetMacroIndexByName("Larder HP")].body end
        eq(HP(), "#showtooltip\n/use [nocombat] item:4594", "starts on XP food")
        local r = ns.GetReminderFrame()

        -- A buff whose text never loads (load fails, or loads empty): asked for
        -- once, then counted as no XP; no endless refreshes.
        for _, ok in ipairs({ false, true }) do
            W.loadOk = ok
            local id = ok and 9002 or 9001
            W.extraBuff = { name = "Odd Buff " .. id, spellId = id }
            local before = #requests
            local calls = 0
            local realRefresh = ns.RefreshReminder
            ns.RefreshReminder = function(...) calls = calls + 1 return realRefresh(...) end
            fire("UNIT_AURA", "player", { addedAuras = { {} } })
            advance(60)
            ns.RefreshReminder = realRefresh
            local mine = 0
            for i = before + 1, #requests do if requests[i] == id then mine = mine + 1 end end
            eq(mine, 1, ("spell text asked for once (load %s)"):format(tostring(ok)))
            check(calls <= 2, ("no refresh loop (load %s): %d refreshes"):format(tostring(ok), calls))
            eq(ns.xpSpells[id], false, ("counts as no XP (load %s)"):format(tostring(ok)))
            check(not ns.xpPending[id], "not waiting any more")
        end
        W.extraBuff, W.loadOk = nil, nil

        -- Gaining and losing Well Fed through added/removed lists, end to end.
        W.wellFed = true
        fire("UNIT_AURA", "player", { addedAuras = { { auraInstanceID = 5 } } }); advance(1)
        eq(HP(), "#showtooltip\n/use [nocombat] item:8953", "added Well Fed: plain food")
        eq(r:IsShown(), false, "added Well Fed: reminder hidden")
        W.wellFed = false
        fire("UNIT_AURA", "player", { removedAuraInstanceIDs = { 5 } }); advance(1)
        eq(HP(), "#showtooltip\n/use [nocombat] item:4594", "removed Well Fed: XP food")
        eq(r:IsShown(), true, "removed Well Fed: reminder back")

        -- A secret isFullUpdate counts as a change.
        W.wellFed = true
        fire("UNIT_AURA", "player", { isFullUpdate = Secret.new(true) }); advance(1)
        eq(HP(), "#showtooltip\n/use [nocombat] item:8953", "secret full update is checked")
        W.wellFed = false
        fire("UNIT_AURA", "player", { isFullUpdate = true }); advance(1)

        -- In combat: a refresh-only event owes nothing; an added aura owes an
        -- update, made when combat ends.
        W.combat = true
        fire("UNIT_AURA", "player", { updatedAuraInstanceIDs = { 5 } }); advance(1)
        local _, owed = ns.GetState()
        eq(owed, false, "combat: a refreshed aura owes no update")
        W.wellFed = true
        fire("UNIT_AURA", "player", { addedAuras = { {} } }); advance(1)
        _, owed = ns.GetState()
        eq(owed, true, "combat: an added aura owes an update")
        eq(HP(), "#showtooltip\n/use [nocombat] item:4594", "nothing changed in combat")
        W.combat = false
        fire("PLAYER_REGEN_ENABLED"); advance(1)
        eq(HP(), "#showtooltip\n/use [nocombat] item:8953", "caught up after combat")
        W.wellFed = false
        C_Spell.RequestLoadSpellData = function() end
    end

    do -- R1.13 review: the localised Well Fed name is picked up when it loads
        start()
        W.player.level = 30
        for k in pairs(ns.Core.auraNames) do ns.Core.auraNames[k] = nil end
        local requested = {}
        C_Spell.RequestLoadSpellData = function(id) requested[id] = true end
        fire("PLAYER_ENTERING_WORLD"); advance(2)
        ns.FindXpBuff()
        check(requested[19705], "Well Fed's spell data asked for while its name is unknown")
        check(ns.xpPending[19705], "and waited for")
        W.spellNames[19705], W.wellFedName, W.wellFed, W.wellFedSpell = "Satt", "Satt", true, 70
        W.descs[70] = "Stamina increased by 5."
        local timers = #W.timers
        for _, f in ipairs(T.frames) do
            if f.events.SPELL_DATA_LOAD_RESULT and f.events.PLAYER_UPDATE_RESTING then
                f.scripts.OnEvent(f, "SPELL_DATA_LOAD_RESULT", 19705, true)
            end
        end
        check(#W.timers > timers, "its load result refreshes the reminder")
        fire("UNIT_AURA", "player") -- Well Fed came with an aura event
        advance(1)
        eq(ns.FindXpBuff() and true, true, "the localised name is found")
        W.spellNames[19705], W.wellFedName, W.wellFed = nil, "Well Fed", false
        for k in pairs(ns.Core.auraNames) do ns.Core.auraNames[k] = nil end
        C_Spell.RequestLoadSpellData = function() end
    end

    do -- R1.13 review: an item whose info arrives clears its give-up clock
        start()
        fire("PLAYER_ENTERING_WORLD"); advance(2)
        W.uncached[4540] = true
        bag({ { 4540, 5 } })
        Core.Rank(Core.ScanBags(), {})
        advance(100)
        W.uncached[4540] = nil
        Core.Rank(Core.ScanBags(), {})
        W.uncached[4540] = true
        local _, retry = Core.Rank(Core.ScanBags(), {})
        eq(retry, true, "info gone again: waits afresh instead of giving up at once")
        W.uncached[4540] = nil
    end

    do -- R2.16: one aura walk per change, shared by Larder and its reminders
        start()
        W.player.level = 30
        fire("PLAYER_ENTERING_WORLD"); fire("UPDATE_MACROS"); advance(2)
        W.auraReads = 0
        local walks = Core.walks
        W.wellFed = true
        fire("UNIT_AURA", "player", { addedAuras = { {} } })
        advance(2) -- Larder's check, its rebuild, the No XP buff reminder
        eq(Core.walks - walks, 1, "one walk of the player's buffs for one change")
        eq(W.auraReads, 3, "the walk reads each buff once (two buffs and the end)")
        eq(ns.GetReminderFrame() and ns.GetReminderFrame():IsShown() or false, false, "the reminder saw the change")
        -- A refresh-only event walks nothing; nor does an unrelated rebuild.
        walks = Core.walks
        fire("UNIT_AURA", "player", { updatedAuraInstanceIDs = { 3 } })
        fire("BAG_UPDATE_DELAYED"); advance(2)
        eq(Core.walks - walks, 0, "no new walk without a change")
        -- Combat drops the list: nothing read before it is trusted after.
        W.combat = true
        eq(Core.PlayerBuffs(), nil, "unreadable in combat")
        W.combat = false
        walks = Core.walks
        Core.PlayerBuffs()
        eq(Core.walks - walks, 1, "walked again after combat")
        -- Combat ends with nothing read during it: the list is not trusted.
        Core.PlayerBuffs()
        W.combat = true; fire("PLAYER_REGEN_DISABLED")
        W.combat = false; fire("PLAYER_REGEN_ENABLED")
        walks = Core.walks
        Core.PlayerBuffs()
        eq(Core.walks - walks, 1, "a fresh walk after combat ends")
        -- A listener that errors doesn't stop Larder's own handling.
        Core.OnBuffsChanged(function() error("boom") end)
        local errors = Core.listenerErrors
        W.wellFed = false
        fire("UNIT_AURA", "player", { removedAuraInstanceIDs = { 1 } }); advance(2)
        eq(Core.listenerErrors - errors, 1, "the listener's error is caught")
        eq(W.macros[GetMacroIndexByName("Larder HP")] ~= nil, true, "macros still there")
        local _, owed = ns.GetState()
        eq(owed, false, "Larder's handling still ran")
        W.combat = true; W.wellFed = true
        fire("UNIT_AURA", "player", { addedAuras = { {} } })
        _, owed = ns.GetState()
        eq(owed, true, "in combat an update is still owed despite the listener")
        W.combat = false; fire("PLAYER_REGEN_ENABLED"); advance(2)
        -- A secret update payload counts as a change.
        check(Core.AurasChanged(Secret.new({ addedAuras = {} })), "a secret payload is a change")
        -- In combat the payload's lists themselves can be secret (probe,
        -- 2026-11-25): a change, never a next() on them.
        check(Core.AurasChanged({ isFullUpdate = false, addedAuras = Secret.new({}) }), "a secret added list is a change")
        check(Core.AurasChanged({ isFullUpdate = false, removedAuraInstanceIDs = Secret.new({}) }),
            "a secret removed list is a change")
        check(not Core.AurasChanged({ isFullUpdate = false, addedAuras = {}, removedAuraInstanceIDs = {} }), "empty lists are no change")
        W.wellFed = false
    end

    ---------------------------------------------------------------------------
    -- Group buff reminder (roadmap 5.6)
    ---------------------------------------------------------------------------

    -- A world for the group buff reminder: the player's class, the spells
    -- known, a form, party members (W.units, W.auras) and visibility.
    local known = {}
    local function groupWorld(class, spells)
        start()
        W.noFortitude = true -- (the other cases' player has Fortitude)
        W.player.class = class
        for k in pairs(known) do known[k] = nil end
        for _, id in ipairs(spells or {}) do known[id] = true end
        _G.C_SpellBook = { IsSpellKnown = function(id) return known[id] == true end }
        W.form = 0
        _G.GetShapeshiftForm = function() return W.form end
        _G.UnitIsVisible = function(u) local d = W.units[u] return d ~= nil and not d.far end
        W.spellTextures = {}
        C_Spell.GetSpellTexture = function(id) return 2000000 + id end
        -- The click's reads (the mock client has none of these). Range per
        -- unit: W.range[u] true (the default), false, or "unknown" (the
        -- client returns nil); CheckInteractDistance from W.interact[u];
        -- W.unusable[id] makes a spell unusable; a raid member's subgroup
        -- is W.units[u].subgroup (1 when not set).
        W.range, W.interact, W.unusable, W.rangeAsks = {}, {}, {}, 0
        C_Spell.IsSpellInRange = function(_, u)
            W.rangeAsks = W.rangeAsks + 1
            local r = W.range[u]
            if r == "unknown" then return nil end
            return r ~= false
        end
        C_Spell.IsSpellUsable = function(id) return not W.unusable[id] end
        _G.CheckInteractDistance = function(u) return W.interact[u] == true end
        _G.GetRaidRosterInfo = function(i)
            local d = W.units["raid" .. i]
            if not d then return nil end
            return d.name, 0, d.subgroup or 1, d.level
        end
        -- The tooltip: who owns it, and each line's colour.
        GameTooltip.IsOwned = function(self, f) return self.owner == f end
        GameTooltip.colors = {}
        GameTooltip.SetText = function(self, text) self.lines, self.colors = { text }, {} end
        GameTooltip.AddLine = function(self, text, r, g, b)
            self.lines[#self.lines + 1] = text
            self.colors[#self.lines] = { r, g, b }
        end
        fire("PLAYER_ENTERING_WORLD"); fire("UPDATE_MACROS"); advance(2)
    end
    local function groupDone()
        _G.C_SpellBook, _G.GetShapeshiftForm, _G.UnitIsVisible = nil, nil, nil
        C_Spell.GetSpellTexture = nil
        C_Spell.IsSpellInRange, C_Spell.IsSpellUsable = nil, nil
        _G.CheckInteractDistance, _G.GetRaidRosterInfo, _G.IsSpellInRange = nil, nil, nil
        GameTooltip.IsOwned = nil
        T.implicitProtection = nil
    end
    -- The box's secure button (nil before it, or on code without one).
    local function button()
        local get = ns.GroupBuffs.GetButton
        return get and get() or nil
    end
    -- The button's type now, from its type driver as the client resolves
    -- it (the mock keeps the driver's text but does not evaluate it): the
    -- first clause whose condition holds. Only [combat] and [nocombat].
    local function driverType(b)
        local d = b.stateDrivers and b.stateDrivers.type
        if not d then return b.attributes.type end
        for clause in d:gmatch("[^;]+") do
            local cond, value = clause:match("^%s*%[(.-)%]%s*(.-)%s*$")
            if not cond then return (clause:match("^%s*(.-)%s*$")) end
            if cond == "combat" then
                if W.combat then return value end
            elseif cond == "nocombat" then
                if not W.combat then return value end
            else
                check(false, "a type driver condition the test knows: " .. cond)
            end
        end
        return nil
    end
    -- One half of a left click as the client runs it: PreClick (addon
    -- code, with down true or false), the action when this half casts
    -- (by the type the driver gives), then PostClick. Returns the spell
    -- and unit cast (nil: nothing cast).
    local function half(b, down, casts)
        if b.scripts.PreClick then T.insecure(b.scripts.PreClick, b, "LeftButton", down) end
        local spell, unit
        if casts and driverType(b) == "spell" and b.attributes.spell ~= nil then
            spell, unit = b.attributes.spell, b.attributes.unit
        end
        if b.scripts.PostClick then T.insecure(b.scripts.PostClick, b, "LeftButton", down) end
        return spell, unit
    end
    -- A left click: the down half, then the up half (the button takes
    -- both); the action on the up half, or on the down half when onDown.
    -- Returns the spell and unit cast (nil: nothing cast), and what the
    -- last PostClick left armed.
    local function click(onDown)
        local b = button()
        if not b then check(false, "the box has a button to click") return nil end
        local s1, u1 = half(b, true, onDown == true)
        local s2, u2 = half(b, false, onDown ~= true)
        local spell, unit = s1 or s2, u1 or u2
        return spell, unit, b.attributes.spell, b.attributes.unit
    end
    -- The game's answer to the player's cast.
    local casts = 0
    local function castResult(event, spell)
        casts = casts + 1
        fire(event, "player", "Cast-" .. casts, spell)
    end
    local function hover()
        local b = button()
        if not b then check(false, "the box has a button to point at") return end
        b.mouseOver = true
        T.hover(b)
    end
    local function leave()
        local b = button()
        if not b then return end
        b.mouseOver = false
        if b.scripts.OnLeave then b.scripts.OnLeave(b) end
    end
    local function tipLine(i) return GameTooltip.lines and GameTooltip.lines[i] end
    local function tipColor(i) return GameTooltip.colors and GameTooltip.colors[i] and T.rgb(GameTooltip.colors[i]) end
    local function tipHas(text)
        for _, l in ipairs(GameTooltip.lines or {}) do
            if l:find(text, 1, true) then return true end
        end
        return false
    end
    local function rgb(token) return T.rgb({ ns.UI.color(token) }) end
    local function party(n)
        W.groupSize = n + 1
        for i = 1, n do
            W.units["party" .. i] = { name = "Member" .. i, class = "PRIEST", level = 60, maxPower = 1000 }
            W.auras["party" .. i] = {}
        end
    end
    local function lines()
        local f = ns.GroupBuffs.GetFrame()
        local out = {}
        if not (f and f:IsShown()) then return out end
        for _, row in ipairs(f.rows) do
            if row.text:IsShown() then out[#out + 1] = row.text:GetText() end
        end
        return out
    end
    local function has(text)
        for _, l in ipairs(lines()) do if l == text then return true end end
        return false
    end

    do -- off by default, events only while on
        groupWorld("PRIEST", { 1243 })
        W.noFortitude = false; fire("UNIT_AURA", "player") -- the player has it
        eq(db().groupBuffs, false, "off by default")
        eq(next(ns.GroupBuffs.events.events), nil, "no events while off")
        party(1)
        fire("GROUP_ROSTER_UPDATE"); advance(2)
        eq(ns.GroupBuffs.GetFrame(), nil, "nothing built while off")
        slash("groupbuffs on")
        eq(db().groupBuffs, true, "/larder groupbuffs on")
        check(ns.GroupBuffs.events.events.GROUP_ROSTER_UPDATE ~= nil, "roster events while on")
        check(ns.GroupBuffs.events.events.READY_CHECK ~= nil, "ready checks while on")
        check(ns.GroupBuffs.events.events.PLAYER_REGEN_ENABLED ~= nil, "leaving combat while on")
        eq(ns.GroupBuffs.events.events.UNIT_SPELLCAST_SUCCEEDED[1], "player", "the player's casts only")
        local failed = ns.GroupBuffs.events.events.UNIT_SPELLCAST_FAILED
        eq(type(failed) == "table" and failed[1], "player", "the player's failed casts only")
        advance(1)
        check(has("Power Word: Fortitude (1 missing)"), "a party member without Fortitude")
        -- The box fits its rows (2026-11-25): as wide as the widest
        -- line, never narrower than before.
        do
            local g = ns.GroupBuffs.GetFrame()
            local row = g.rows[1]
            check(g:GetWidth() >= 9 + 16 + 6 + row.text:GetStringWidth() + 12, "the group box holds its line")
            check(g:GetWidth() >= 230, "never narrower than before")
            check(g:GetWidth() > 230, "a line longer than the old width widens it (it used to wrap or run over)")
            local b = button()
            check(b ~= nil, "the box has its button")
            if b then b.scripts.OnDragStop(b) end
            eq(point(g)[1], "CENTER", "the group box anchored by its centre after a drag")
            if build.isFathom then
                local Themes = T.world.addons.Fathom.ns.Themes
                local w, h = g:GetWidth(), g:GetHeight()
                Themes.SetFrameText(1.5)
                eq(row.text.font[2], 18, "rows follow the frame text size")
                check(g:GetHeight() > h, "rows grow taller with their text")
                check(g:GetWidth() >= 9 + 16 + 6 + row.text:GetStringWidth() + 12, "and the box still holds the line")
                Themes.SetFrameText(1)
                eq(g:GetWidth(), w, "back")
            end
        end
        -- The member gets it: the player's cast refreshes the box.
        W.auras.party1 = { { name = "Power Word: Fortitude", spellId = 10938 } }
        -- Another spell's cast queues nothing; Fortitude's does.
        local refreshes = ns.GroupBuffs.refreshes
        fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-1", 133); advance(1.1)
        eq(ns.GroupBuffs.refreshes, refreshes, "an unrelated cast refreshes nothing")
        fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-2", Secret.new(10938)); advance(1.1)
        eq(ns.GroupBuffs.refreshes, refreshes, "a secret spell ID refreshes nothing")
        eq(ns.GroupBuffs.events.events.BAG_UPDATE_DELAYED, nil, "no bag events for a priest")
        fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-3", 10938); advance(1.1)
        eq(ns.GroupBuffs.GetFrame():IsShown(), false, "hidden when nobody misses anything")
        slash("groupbuffs off")
        eq(next(ns.GroupBuffs.events.events), nil, "events dropped when off")
        slash("groupbuffs maybe")
        check(W.printed[#W.printed]:find("Usage: /larder groupbuffs on or off", 1, true), "bad value explains usage")
        -- The options window's switch.
        slash("config")
        local f = ns.GetConfigFrame()
        eq(f.checks[8].IsOn(), false, "options switch reflects it")
        local function holds(fr, text)
            for _, r in ipairs(fr.children or {}) do
                if r.kind == "FontString" and r:GetText() == text then return true end
                if holds(r, text) then return true end
            end
            return false
        end
        check(holds(f.checks[8], "Show buffs I can cast that my group or I are missing; click the box to cast them out of combat"),
            "the switch says clicking the box casts them out of combat")
        f.checks[8].scripts.OnClick(f.checks[8])
        eq(db().groupBuffs, true, "options switch turns it on")
        f.checks[8].scripts.OnClick(f.checks[8])
        eq(db().groupBuffs, false, "and off")
        slash("config")
        groupDone()
    end

    -- Every class entry: shown when the player knows the spell and it is
    -- missing, gone once it is there, never for a spell not known.
    for class, entries in pairs(ns.GroupBuffs.CLASSES) do
        for _, entry in ipairs(entries) do
            local spell = (entry.known or entry.ids)[1]
            local tag = class .. " " .. entry.key
            groupWorld(class, {})
            if entry.specs then ns.SetSpec(next(entry.specs)) end
            party(2)
            slash("groupbuffs on"); advance(1)
            local label = ns.GroupBuffs.Label(entry)
            local text = entry.kind == "group" and (label .. " (3 missing)")
                or entry.kind == "item" and "No healthstone in your bags" or (label .. " is not on")
            check(not has(text), tag .. ": not asked for while the spell isn't known")
            known[spell] = true
            fire("SPELLS_CHANGED"); advance(1.1)
            check(has(text), tag .. ": shown when missing (" .. table.concat(lines(), "; ") .. ")")
            if entry.kind == "group" then
                -- The highest rank on the player, a group version on one member.
                local top = entry.ids[#entry.ids]
                W.extraBuff = { name = "Something else", spellId = top }
                fire("UNIT_AURA", "player", { addedAuras = { {} } }); advance(1.1)
                check(has(label .. " (2 missing)"), tag .. ": any rank on the player counts")
                W.auras.party1 = { { name = "x", spellId = (entry.also or entry.ids)[1] } }
                fire("GROUP_ROSTER_UPDATE"); advance(1.1)
                check(has(label .. " (1 missing)"), tag .. ": the group version counts")
                W.auras.party2 = { { name = entry.english[1], spellId = 1 } }
                fire("READY_CHECK"); advance(1.1)
                check(not has(label .. " (1 missing)") and not has(text), tag .. ": matched by name too")
            elseif entry.kind == "self" then
                W.extraBuff = { name = "x", spellId = entry.ids[#entry.ids] }
                fire("UNIT_AURA", "player", { addedAuras = { {} } }); advance(1.1)
                check(not has(text), tag .. ": gone once up")
            elseif entry.kind == "form" then
                W.form = 1
                fire("UPDATE_SHAPESHIFT_FORM"); advance(1.1)
                check(not has(text), tag .. ": gone in a form")
            elseif entry.kind == "item" then
                check(ns.GroupBuffs.events.events.BAG_UPDATE_DELAYED ~= nil, tag .. ": bag events for an item entry")
                bag({ { 19013 } })
                fire("BAG_UPDATE_DELAYED"); advance(1.1)
                check(not has(text), tag .. ": gone with a healthstone in the bags")
            end
            W.extraBuff = nil
            groupDone()
        end
    end

    do -- specs: a feral druid's form, not a restoration druid's
        groupWorld("DRUID", { 768 })
        ns.SetSpec("restoration")
        slash("groupbuffs on"); advance(1.1)
        check(not has("Bear or Cat Form is not on"), "restoration: no form asked for")
        ns.SetSpec("feral")
        fire("PLAYER_SPECIALIZATION_CHANGED"); advance(1.1)
        check(has("Bear or Cat Form is not on"), "feral: form asked for")
        groupDone()
    end

    do -- a paladin aura on the stance bar counts as on
        groupWorld("PALADIN", { 465 })
        slash("groupbuffs on"); advance(1.1)
        check(has("A paladin aura is not on"), "no aura")
        W.form = 2
        fire("UPDATE_SHAPESHIFT_FORM"); advance(1.1)
        check(not has("A paladin aura is not on"), "an aura on the stance bar")
        groupDone()
    end

    do -- members: dead, offline, far away and unreadable ones aren't counted
        groupWorld("MAGE", { 1459 })
        W.extraBuff = { name = "Arcane Intellect", spellId = 1459 }
        fire("UNIT_AURA", "player")
        party(4)
        W.units.party1.dead = true
        W.units.party2.offline = true
        W.units.party3.far = true
        slash("groupbuffs on"); advance(1.1)
        check(has("Arcane Intellect (1 missing)"), "only the one that counts: " .. table.concat(lines(), "; "))
        local f = ns.GroupBuffs.GetFrame()
        hover()
        check(GameTooltip:Text():find("Arcane Intellect: Member4", 1, true), "the tooltip names who misses it")
        leave()
        -- A member whose buffs come back secret is skipped, not counted.
        W.auras.party4 = { { name = Secret.new("Mark of the Wild"), spellId = Secret.new(1126) } }
        fire("GROUP_ROSTER_UPDATE"); advance(1.1)
        eq(f:IsShown(), false, "a secret member is skipped")
        -- /larder status says what is missing.
        W.auras.party4 = {}
        fire("GROUP_ROSTER_UPDATE"); advance(1.1)
        slash("status")
        local said = false
        for _, line in ipairs(W.printed) do
            if line:find("Group buff reminder: Arcane Intellect (1 missing)", 1, true) then said = true end
        end
        check(said, "status lists what is missing")
        -- Dragging saves its own place.
        f.GetCenter = function() return 300, 400 end
        local b = button()
        if b then b.scripts.OnDragStop(b) end
        eq(db().groupBuffsPos and db().groupBuffsPos[3], 300, "its own position saved")
        W.extraBuff = nil
        groupDone()
    end

    -- The hover tint: a texture on the box (f.tint), not on the button.
    local function tint()
        local f = ns.GroupBuffs.GetFrame and ns.GroupBuffs.GetFrame()
        return f and f.tint or nil
    end
    -- After Build only SetAlpha (and the theme's SetColorTexture) may touch
    -- the tint: record any other call that would place, show or re-layer it.
    local TINT_FORBIDDEN = { "Show", "Hide", "SetShown", "SetPoint", "SetAllPoints", "ClearAllPoints", "SetSize",
        "SetWidth", "SetHeight", "SetParent", "SetDrawLayer" }
    local function watchTint(t)
        local calls = {}
        for _, name in ipairs(TINT_FORBIDDEN) do
            local orig = t[name]
            t[name] = function(self, ...)
                calls[#calls + 1] = name
                return orig(self, ...)
            end
        end
        return calls
    end
    -- The box in its combat colours (rows dim, icons grey, the bar LINE2)
    -- or, on = false, its normal ones.
    local function greyed(f, on, what)
        local UI = ns.UI
        for i = 1, f.rowsShown or 0 do
            local row = f.rows[i]
            eq(T.rgb({ row.text:GetTextColor() }), rgb(on and UI.DIM or UI.INK), what .. ": row " .. i .. " text colour")
            eq(row.icon.desaturated == true, on, what .. ": row " .. i .. " icon desaturated")
        end
        eq(f.bar and f.bar.color and T.rgb(f.bar.color), rgb(on and UI.LINE2 or UI.ACCENT), what .. ": the accent bar")
    end

    do -- combat: nothing read, the box stays (greyed), nothing protected touched, checked again after
        -- The box holds a secure button anchored to it: protected too.
        T.implicitProtection = true
        groupWorld("PRIEST", { 1243 })
        party(2)
        slash("groupbuffs on"); advance(1.1)
        local f, b = ns.GroupBuffs.GetFrame(), button()
        eq(f:IsShown(), true, "shown out of combat")
        check(b and T.protectedAt(f), "the box is protected through its secure button")
        greyed(f, false, "out of combat")
        local tintCalls = tint() and watchTint(tint()) or {}
        hover()
        eq(tint() and tint():GetAlpha(), 0.6, "the hover tint out of combat")
        local h = f:GetHeight()
        local Themes = build.isFathom and T.world.addons.Fathom.ns.Themes
        local reads, nextCast = 0, ns.GroupBuffs.NextCast
        ns.GroupBuffs.NextCast = function(...) reads = reads + 1 return nextCast(...) end
        W.combat = true
        fire("PLAYER_REGEN_DISABLED")
        eq(f:IsShown(), true, "still shown in combat")
        greyed(f, true, "in combat")
        eq(tint() and tint():GetAlpha(), 0, "no hover tint in combat, though pointed at")
        W.auraReads = 0
        for _ = 1, 5 do fire("GROUP_ROSTER_UPDATE"); fire("UNIT_AURA", "player"); fire("READY_CHECK") end
        advance(5)
        ns.GroupBuffs.Refresh()
        eq(W.auraReads, 0, "no aura read in combat")
        eq(f:IsShown(), true, "still shown after roster events in combat")
        greyed(f, true, "after roster events in combat")
        if Themes then
            -- THEME_CHANGED in combat: the new font now, the combat colours
            -- kept, the size later. (Fathom's core applies themes only out
            -- of combat, so the test gives the theme a larger frame text
            -- size and fires the event itself.)
            local F = T.world.addons.Fathom.ns
            F.theme.frameText = 1.5
            F.bus.Fire("THEME_CHANGED", F.theme)
            eq(f.rows[1].text.font[2], 18, "the new font in combat")
            greyed(f, true, "a theme change in combat")
            eq(f:GetHeight(), h, "the box's size waits for the end of combat")
        end
        -- Pointing at it: the combat note, no next click read, no tint.
        leave(); hover()
        eq(tipLine(1), "Larder: missing buffs", "the tooltip's title in combat")
        eq(tipLine(2), "Clicks are off in combat. The list is from before combat.", "the combat note")
        eq(tipColor(2), rgb(ns.UI.WARN), "the combat note's colour")
        check(not tipHas("Next click"), "no next click line in combat")
        eq(reads, 0, "the tooltip reads no next cast in combat")
        eq(tint() and tint():GetAlpha(), 0, "the tint stays off when pointed at in combat")
        -- A click: PreClick arms nothing, the driver's "none" casts nothing.
        local spell, _, armed, armedUnit = click()
        eq(spell, nil, "a click in combat casts nothing")
        eq(armed, nil, "PreClick in combat sets no spell")
        eq(armedUnit, nil, "PreClick in combat sets no unit")
        eq(reads, 0, "a click in combat reads no next cast")
        -- A right-drag: the box doesn't move; the drop waits for the end of combat.
        f.GetCenter = function() return 500, 600 end
        if b then
            b.scripts.OnDragStart(b, "RightButton")
            eq(f.moving == true, false, "no move in combat")
            b.scripts.OnDragStop(b)
        end
        check(not (db().groupBuffsPos and db().groupBuffsPos[3] == 500), "the drop not saved in combat")
        eq(#W.secureCalls, 0, "nothing protected touched in combat: " .. table.concat(W.secureCalls, ", "))
        -- Leaving combat: the colours back at once, the queued drop and fit run.
        W.combat = false
        fire("PLAYER_REGEN_ENABLED")
        greyed(f, false, "on leaving combat")
        eq(tint() and tint():GetAlpha(), 0.6, "the hover tint back when still pointed at")
        eq(db().groupBuffsPos and db().groupBuffsPos[3], 500, "the drop saved after combat")
        if Themes then
            check(f:GetHeight() > h, "the queued fit ran after combat")
            Themes.SetFrameText(1)
        end
        advance(1.1)
        eq(f:IsShown(), true, "back after combat")
        ns.GroupBuffs.NextCast = nextCast
        leave()
        eq(tint() and tint():GetAlpha(), 0, "the tint off on leaving")
        -- Out of combat, not pointed at: entering and leaving combat leave it off.
        W.combat = true; fire("PLAYER_REGEN_DISABLED")
        eq(tint() and tint():GetAlpha(), 0, "the tint off entering combat, not pointed at")
        W.combat = false; fire("PLAYER_REGEN_ENABLED")
        eq(tint() and tint():GetAlpha(), 0, "the tint off leaving combat, not pointed at")
        -- Greyed but not yet locked down (PLAYER_REGEN_DISABLED comes just
        -- before the lockdown): pointing at it still gives no tint.
        fire("PLAYER_REGEN_DISABLED")
        greyed(f, true, "greyed before the lockdown")
        hover()
        eq(tint() and tint():GetAlpha(), 0, "no hover tint while greyed")
        fire("PLAYER_REGEN_ENABLED")
        eq(tint() and tint():GetAlpha(), 0.6, "the hover tint back when greying ends, still pointed at")
        leave()
        eq(tint() and tint():GetAlpha(), 0, "the tint off on leaving after greying")
        eq(#tintCalls, 0, "only alpha touches the tint through combat: " .. table.concat(tintCalls, ", "))
        -- Death in combat: the box stays until combat ends, then hides.
        W.combat = true; fire("PLAYER_REGEN_DISABLED")
        W.player.dead = true
        fire("UNIT_AURA", "player"); fire("GROUP_ROSTER_UPDATE"); advance(1.1)
        eq(f:IsShown(), true, "dead in combat: still shown")
        W.combat = false; fire("PLAYER_REGEN_ENABLED"); advance(1.1)
        eq(f:IsShown(), false, "dead after combat: hidden")
        W.player.dead = false; fire("PLAYER_ALIVE"); advance(1.1)
        eq(f:IsShown(), true, "alive again: shown")
        -- Turned off in combat: events at once, the box hidden after combat.
        W.combat = true; fire("PLAYER_REGEN_DISABLED")
        slash("groupbuffs off")
        eq(next(ns.GroupBuffs.events.events), nil, "events dropped at once in combat")
        eq(f:IsShown(), true, "off in combat: still shown")
        greyed(f, true, "off in combat")
        eq(#W.secureCalls, 0, "nothing protected touched in combat (death, off): " .. table.concat(W.secureCalls, ", "))
        W.combat = false; fire("PLAYER_REGEN_ENABLED")
        eq(f:IsShown(), false, "off: the queued hide ran after combat")
        slash("groupbuffs on"); advance(1.1)
        eq(f:IsShown(), true, "on again")
        greyed(f, false, "on again after combat")
        T.implicitProtection = nil
        -- Restricted content: C_Secrets says auras are secret.
        W.aurasSecret = true; W.auraReads = 0
        fire("GROUP_ROSTER_UPDATE"); advance(1.1)
        eq(W.auraReads, 0, "no read while auras are secret")
        eq(f:IsShown(), false, "hidden rather than stale")
        W.aurasSecret = false
        fire("GROUP_ROSTER_UPDATE"); advance(1.1)
        eq(f:IsShown(), true, "back once readable")
        -- The game refusing a read: no error, the box hidden.
        W.auraReadsRefused = true
        fire("UNIT_AURA", "player"); advance(1.1)
        eq(f:IsShown(), false, "a refused read hides the box")
        W.auraReadsRefused = false
        groupDone()
    end

    do -- mana buffs skip members without mana; Shadow Protection and stances gone
        groupWorld("MAGE", { 1459 })
        W.extraBuff = { name = "Arcane Intellect", spellId = 1459 }
        fire("UNIT_AURA", "player")
        party(3)
        W.units.party1.class = "WARRIOR"
        W.units.party2.class = "PALADIN"; W.units.party2.maxPower = 0 -- (a mana class reporting none)
        slash("groupbuffs on"); advance(1.1)
        check(has("Arcane Intellect (1 missing)"), "a warrior and a member with no mana skipped: " .. table.concat(lines(), "; "))
        for _, e in ipairs(ns.GroupBuffs.CLASSES.PRIEST) do
            check(e.key ~= "shadowProtection", "no Shadow Protection by default")
        end
        eq(ns.GroupBuffs.CLASSES.WARRIOR, nil, "no warrior stance entry")
        W.extraBuff = nil
        groupDone()
    end

    do -- talent and spec changes refresh it
        groupWorld("DRUID", { 768 })
        ns.SetSpec("balance")
        slash("groupbuffs on"); advance(1.1)
        check(ns.GroupBuffs.events.events.CHARACTER_POINTS_CHANGED ~= nil, "talent points")
        check(ns.GroupBuffs.events.events.PLAYER_TALENT_UPDATE ~= nil, "talent updates")
        check(not has("Bear or Cat Form is not on"), "balance: no form")
        slash("spec feral"); advance(1.1)
        check(has("Bear or Cat Form is not on"), "/larder spec feral refreshes the box")
        groupDone()
    end

    do -- a 40-player raid's roster storm: one walk a second
        groupWorld("DRUID", { 1126 })
        W.raid = true; W.groupSize = 40
        for i = 1, 40 do
            W.units["raid" .. i] = { name = "Raider" .. i, class = "MAGE", level = 60 }
            W.auras["raid" .. i] = { { name = "Mark of the Wild", spellId = 9885 }, { name = "Other", spellId = 5 } }
        end
        W.units.raid40.is = "player" -- the player's own raid unit
        W.units.raid7.dead = true; W.auras.raid7 = {}
        slash("groupbuffs on"); advance(1.1)
        check(has("Mark of the Wild (1 missing)"), "the player alone misses it in the raid")
        local refreshes = ns.GroupBuffs.refreshes
        W.auraReads = 0
        for _ = 1, 100 do fire("GROUP_ROSTER_UPDATE") end
        advance(0.5)
        for _ = 1, 100 do fire("GROUP_ROSTER_UPDATE") end
        advance(0.6)
        eq(ns.GroupBuffs.refreshes - refreshes, 1, "200 roster events, one refresh")
        -- 38 members walked (not the player's raid unit, not the dead one),
        -- each to its Mark (1 read); the player from the shared list.
        eq(W.auraReads, 38, "each member's buffs read once, up to the match")
        groupDone()
    end

    ---------------------------------------------------------------------------
    -- Clicking the group buff box casts the next missing buff (secure
    -- button; one cast a click; out of combat only)
    ---------------------------------------------------------------------------

    local FORT = { 1243, 1244, 1245, 2791, 10937, 10938 }
    local function with(list, ...)
        local out = {}
        for _, id in ipairs(list) do out[#out + 1] = id end
        for _, id in ipairs({ ... }) do out[#out + 1] = id end
        return out
    end
    -- What the next click casts, from a fresh read of what is missing.
    local function nextCast(class)
        local G = ns.GroupBuffs
        if not G.NextCast then check(false, "G.NextCast exists") return nil end
        return G.NextCast(G.Missing(class))
    end
    local function names()
        W.spellNames[10938] = "Power Word: Fortitude"
        W.spellNames[21562] = "Prayer of Fortitude"
    end
    local function refresh() fire("GROUP_ROSTER_UPDATE"); advance(1.1) end

    do -- the button: secure, nameless, over the whole box, off in combat by its driver
        groupWorld("PRIEST", FORT)
        party(1)
        -- The mock's RegisterForDrag keeps nothing: watch it on frames made now.
        local create = _G.CreateFrame
        _G.CreateFrame = function(...)
            local fr = create(...)
            fr.RegisterForDrag = function(self, ...) self.drag = { ... } end
            return fr
        end
        slash("groupbuffs on"); advance(1.1)
        _G.CreateFrame = create
        local f, b = ns.GroupBuffs.GetFrame(), button()
        check(b ~= nil, "G.GetButton() gives the button")
        if b then
            eq(f.button, b, "box.button is the same button")
            eq(b:GetObjectType(), "Button", "a button")
            eq(b.template, "SecureActionButtonTemplate", "from the secure action template")
            eq(b:GetName(), nil, "no global name")
            eq(b:GetParent(), f, "a child of the box")
            eq(#b.points, 1, "one anchor")
            eq(b.points[1][1], "ALL", "covers the whole box")
            eq(b.points[1][2], f, "covers the box")
            eq(b.stateDrivers and b.stateDrivers.type, "[combat] none; spell", "its type driver")
            eq(table.concat(b.clicks or {}, ","), "LeftButtonUp,LeftButtonDown", "left clicks, up and down")
            eq(table.concat(b.drag or {}, ","), "RightButton", "dragged with the right button only")
            eq(b.mouse, true, "takes the mouse")
            eq(b.attributes.spell, nil, "nothing armed before a click")
            -- The hover tint: a texture on the box, over all of it, just
            -- above the box's fill and under its bar, icons and text.
            local t = tint()
            check(t ~= nil and t.kind == "Texture", "a tint texture on the box")
            if t then
                eq(t:GetParent(), f, "the tint's parent is the box")
                check(t:GetParent() ~= b, "the tint is not on the button")
                for _, r in ipairs({ b:GetRegions() }) do
                    check(r ~= t, "the tint is not among the button's regions")
                end
                eq(#t.points, 1, "the tint has one anchor")
                eq(t.points[1] and t.points[1][1], "ALL", "the tint covers all of it")
                eq(t.points[1] and t.points[1][2], f, "the tint covers the box")
                local layer, sublevel = t:GetDrawLayer()
                eq(layer, "BACKGROUND", "the tint's layer")
                eq(sublevel, 1, "the tint's sublevel")
                local fill = (f:GetRegions())
                check(fill ~= t and T.drawOrder(fill) < T.drawOrder(t), "the tint over the box's fill")
                local above = { ARTWORK = true, OVERLAY = true, HIGHLIGHT = true }
                local function overTint(r, what)
                    eq(r:GetParent(), f, what .. " on the box")
                    check(above[(r:GetDrawLayer())] == true, what .. " in ARTWORK or above")
                    check(T.drawOrder(r) > T.drawOrder(t), what .. " drawn over the tint")
                end
                overTint(f.bar, "the accent bar")
                for i, row in ipairs(f.rows) do
                    overTint(row.icon, "row " .. i .. " icon")
                    overTint(row.text, "row " .. i .. " text")
                end
                eq(t.color and T.rgb(t.color), rgb(ns.UI.TINT), "the tint's colour")
                eq(t:GetAlpha(), 0, "the tint off until pointed at")
                local tintCalls = watchTint(t)
                local nPoints, w, h = #f.points, f:GetWidth(), f:GetHeight()
                hover()
                eq(t:GetAlpha(), 0.6, "the tint on when pointed at")
                eq(GameTooltip.owner, b, "the tooltip on the button")
                eq(tipLine(1), "Larder: missing buffs", "the tooltip's title")
                local n = #GameTooltip.lines
                eq(tipLine(n), "Left-click: cast the next buff. Right-drag: move. In combat it is greyed and clicks go through it. Turn off with /larder groupbuffs off.",
                    "the tooltip's footer")
                eq(tipColor(n), rgb(ns.UI.MUTED), "the footer's colour")
                leave()
                eq(t:GetAlpha(), 0, "the tint off on leaving")
                eq(#f.points, nPoints, "hovering moves nothing on the box")
                eq(f:GetWidth(), w, "hovering sizes nothing on the box (width)")
                eq(f:GetHeight(), h, "hovering sizes nothing on the box (height)")
                eq(#tintCalls, 0, "only alpha touches the tint on hover: " .. table.concat(tintCalls, ", "))
            end
        end
        groupDone()
    end

    do -- one cast a click: the player first, then the next member missing it who is in range
        groupWorld("PRIEST", FORT)
        names()
        party(3)
        slash("groupbuffs on"); advance(1.1)
        local spell, unit, armed, armedUnit = click()
        eq(spell, 10938, "the highest rank for a level 60 player")
        eq(unit, "player", "the player first")
        eq(armed, nil, "PostClick clears the spell")
        eq(armedUnit, nil, "PostClick clears the unit")
        hover()
        eq(tipLine(2), "Next click: Power Word: Fortitude (Rank 6) on you.", "the tooltip names the next cast")
        eq(tipColor(2), rgb(ns.UI.ACCENT_HI), "the next click line's colour")
        leave()
        -- The game says it landed: that person is left out for a while.
        castResult("UNIT_SPELLCAST_SUCCEEDED", 10938)
        W.noFortitude = false; fire("UNIT_AURA", "player", { addedAuras = { {} } })
        spell, unit = click()
        eq(unit, "party1", "just buffed: the next person")
        eq(spell, 10938, "the same spell for them")
        hover()
        eq(tipLine(2), "Next click: Power Word: Fortitude (Rank 6) on Member1", "the tooltip names the member")
        leave()
        -- Failed (line of sight): that person is skipped for a while.
        castResult("UNIT_SPELLCAST_FAILED", 10938)
        spell, unit = click()
        eq(unit, "party2", "a failed cast: the next person")
        -- Another spell's failure marks nobody.
        castResult("UNIT_SPELLCAST_FAILED", 133)
        spell, unit = click()
        eq(unit, "party2", "another spell's failure: the same person again")
        -- Out of range: the next person.
        W.range.party2 = false
        spell, unit = click()
        eq(unit, "party3", "out of range: the next person")
        -- The client can't say: the interact distance decides.
        W.range.party3 = "unknown"; W.interact.party3 = true
        spell, unit = click()
        eq(unit, "party3", "range unknown, within interact distance: cast")
        W.interact.party3 = false
        -- Only the failed one (party1) is in reach: they come back at once.
        spell, unit = click()
        eq(unit, "party1", "range unknown and too far: only the failed member left, offered again")
        W.range.party1 = false -- (now nobody is in reach)
        spell, unit = click()
        eq(spell, nil, "nobody in reach: nothing cast")
        hover()
        eq(tipLine(2), "Next click: nothing. Everyone missing a buff is out of range, too far below the spell's level, or was just tried.",
            "the tooltip says nothing is next")
        eq(tipColor(2), rgb(ns.UI.MUTED), "the nothing line's colour")
        leave()
        W.range.party1 = true
        -- A secret range answer counts as unknown.
        W.range.party3 = "secret"
        local inRange = C_Spell.IsSpellInRange
        C_Spell.IsSpellInRange = function(id, u)
            if W.range[u] == "secret" then return Secret.new(true) end
            return inRange(id, u)
        end
        W.interact.party3 = true
        spell, unit = click()
        eq(unit, "party3", "a secret range: the interact distance decides")
        W.interact.party3 = false
        W.range.party1 = false
        spell = click()
        eq(spell, nil, "a secret range and too far: nothing cast")
        W.range.party1 = true
        C_Spell.IsSpellInRange = inRange
        -- A failure's mark lasts 30 seconds: at 29.9 the failed one is still
        -- skipped (party3 is in range again: "secret" is true to the plain mock).
        advance(29.9)
        spell, unit = click()
        eq(unit, "party3", "29.9 s after the failure: the failed member still skipped")
        -- The marks wear off: the failed one is tried again.
        advance(0.2)
        spell, unit = click()
        eq(unit, "party1", "after a while the failed member again")
        -- Only C_Spell's range missing: the older IsSpellInRange, by name.
        C_Spell.IsSpellInRange = nil
        _G.IsSpellInRange = function(name, u)
            if name ~= "Power Word: Fortitude" then return nil end
            return u == "party1" and 0 or 1
        end
        W.range.party2 = true
        spell, unit = click()
        eq(unit, "party2", "IsSpellInRange by name: party1 out (0), party2 in (1)")
        -- An unusable spell (no mana): nothing cast.
        W.unusable[10938] = true
        spell = click()
        eq(spell, nil, "an unusable spell is not armed")
        groupDone()
    end

    do -- the group spell: 3 or more of a subgroup missing it, with its reagent
        groupWorld("PRIEST", with(FORT, 21562))
        names()
        bag({ { 17028, 5 } }) -- Holy Candle
        party(1)
        slash("groupbuffs on"); advance(1.1)
        local spell, unit = click()
        eq(spell, 10938, "2 missing: the single spell")
        eq(unit, "player", "on the player")
        party(2); refresh()
        spell, unit = click()
        eq(spell, 21562, "3 missing: Prayer of Fortitude")
        eq(unit, "player", "cast with one of them as the target")
        local id, u, line, rank, subgroup, count = nextCast("PRIEST")
        eq(id, 21562, "NextCast: the group spell")
        eq(u, "player", "NextCast: its unit")
        eq(line and line.entry.key, "fortitude", "NextCast: its line")
        eq(rank, 1, "NextCast: the group spell's rank")
        eq(subgroup, 1, "NextCast: a party is subgroup 1")
        eq(count, 3, "NextCast: 3 counted")
        hover()
        eq(tipLine(2), "Next click: Prayer of Fortitude (Rank 1) on group 1 (3 missing).", "the tooltip names the group")
        leave()
        -- Without the candle: single casts.
        bag({})
        spell, unit = click()
        eq(spell, 10938, "no reagent: the single spell")
        eq(unit, "player", "no reagent: on the player first")
        bag({ { 17028, 5 } })
        spell = click()
        eq(spell, 21562, "the reagent back: the group spell")
        -- It landed: the whole subgroup counts as buffed.
        castResult("UNIT_SPELLCAST_SUCCEEDED", 21562)
        spell = click()
        eq(spell, nil, "the group spell marks the whole subgroup")
        groupDone()
    end

    do -- rank by the target's level; the group spell falls back to single casts for a low member
        groupWorld("PRIEST", with(FORT, 21562))
        W.noFortitude = false; fire("UNIT_AURA", "player", { addedAuras = { {} } }) -- the player has it
        party(1)
        W.units.party1.level = 15
        slash("groupbuffs on"); advance(1.1)
        local spell, unit = click()
        eq(spell, 1245, "a level 15 target: rank 3 (1245, level 24)")
        eq(unit, "party1", "on the member")
        local _, _, _, rank, subgroup, count = nextCast("PRIEST")
        eq(rank, 3, "NextCast: rank 3")
        eq(subgroup, nil, "NextCast: no subgroup for a single cast")
        eq(count, nil, "NextCast: no count for a single cast")
        for _, c in ipairs({ { 13, 1244 }, { 14, 1245 }, { 25, 1245 }, { 26, 2791 }, { 60, 10938 } }) do
            W.units.party1.level = c[1]; refresh()
            eq((click()), c[2], "a level " .. c[1] .. " target")
        end
        -- Three members missing it, one of them level 30: Prayer (level 48)
        -- doesn't fit, so single casts.
        bag({ { 17028, 5 } })
        party(3)
        W.units.party3.level = 30
        refresh()
        spell, unit = click()
        eq(spell, 10938, "a low member: single casts")
        eq(unit, "party1", "the first member")
        W.units.party3.level = 38; refresh()
        eq((click()), 21562, "the lowest at 38: Prayer fits")
        groupDone()
    end

    do -- a member whose level is unknown: counted and named, skipped by clicks
        groupWorld("PRIEST", with(FORT, 21562))
        W.noFortitude = false; fire("UNIT_AURA", "player", { addedAuras = { {} } })
        bag({ { 17028, 5 } })
        party(3)
        W.units.party1.level = 0 -- unknown to the client
        slash("groupbuffs on"); advance(1.1)
        check(has("Power Word: Fortitude (3 missing)"), "still counted: " .. table.concat(lines(), "; "))
        local missing = ns.GroupBuffs.Missing("PRIEST")
        local line = missing[1]
        eq(line and line.units and line.units[1], "party1", "the unknown member listed")
        eq(line and line.levelUnknown and line.levelUnknown[1], true, "marked level unknown")
        eq(line and line.levelUnknown and line.levelUnknown[2], nil, "a known level not marked")
        eq(line and line.levelUnknown and line.levelUnknown[3], nil, "nor the next")
        local spell, unit = click()
        eq(spell, 10938, "only 2 with a known level: no group spell")
        eq(unit, "party2", "the unknown member skipped")
        hover()
        check(tipHas("Member1 (level unknown)"), "the tooltip marks them")
        check(not tipHas("Member2 (level unknown)"), "and nobody else")
        local note
        for i, l in ipairs(GameTooltip.lines) do if l == "Clicks skip members whose level is unknown." then note = i end end
        check(note ~= nil, "the tooltip explains the skip")
        eq(note and tipColor(note), rgb(ns.UI.MUTED), "the skip note's colour")
        leave()
        -- A secret level counts as unknown too.
        local unitLevel = _G.UnitLevel
        _G.UnitLevel = function(u)
            if u == "party2" then return Secret.new(60) end
            return unitLevel(u)
        end
        refresh()
        spell, unit = click()
        eq(unit, "party3", "a secret level: skipped")
        line = ns.GroupBuffs.Missing("PRIEST")[1]
        eq(line and line.levelUnknown and line.levelUnknown[2], true, "a secret level marked unknown")
        _G.UnitLevel = unitLevel
        groupDone()
    end

    do -- a raid: the group spell for a subgroup with 3 or more missing
        groupWorld("PRIEST", with(FORT, 21562))
        W.noFortitude = false; fire("UNIT_AURA", "player", { addedAuras = { {} } })
        bag({ { 17028, 5 } })
        W.raid = true; W.groupSize = 10
        for i = 1, 10 do
            W.units["raid" .. i] = { name = "Raider" .. i, class = "MAGE", level = 60, maxPower = 1000, subgroup = i <= 5 and 1 or 2 }
            W.auras["raid" .. i] = i <= 5 and { { name = "Power Word: Fortitude", spellId = 10938 } } or {}
        end
        W.units.raid1.is = "player"
        -- raid10's subgroup comes back secret: it counts for single casts only.
        local roster = _G.GetRaidRosterInfo
        _G.GetRaidRosterInfo = function(i)
            if i == 10 then return "Raider10", 0, Secret.new(2), 60 end
            return roster(i)
        end
        slash("groupbuffs on"); advance(1.1)
        check(has("Power Word: Fortitude (5 missing)"), "5 missing in the raid: " .. table.concat(lines(), "; "))
        local id, u, _, rank, subgroup, count = nextCast("PRIEST")
        eq(id, 21562, "raid: the group spell")
        eq(u, "raid6", "raid: on the first of the subgroup")
        eq(rank, 1, "raid: its rank")
        eq(subgroup, 2, "raid: subgroup 2")
        eq(count, 4, "raid: 4 counted (not the one with a secret subgroup)")
        W.range.raid6 = false
        local spell, unit = click()
        eq(spell, 21562, "raid click: the group spell")
        eq(unit, "raid7", "raid click: the first one in range")
        castResult("UNIT_SPELLCAST_SUCCEEDED", 21562)
        spell, unit = click()
        eq(spell, 10938, "subgroup 2 done: the one left gets a single cast")
        eq(unit, "raid10", "raid10, whose subgroup is unknown")
        groupDone()
    end

    do -- blessings: Kings, else Wisdom on mana users and Might on the rest
        groupWorld("PALADIN", { 20217, 19742, 19740 })
        W.extraBuff = { name = "Blessing of Kings", spellId = 20217 } -- the player has one
        fire("UNIT_AURA", "player")
        party(2)
        W.units.party2.class = "WARRIOR"; W.units.party2.maxPower = 0
        slash("groupbuffs on"); advance(1.1)
        local id, u = nextCast("PALADIN")
        eq(id, 20217, "Kings first")
        eq(u, "party1", "on the first member")
        W.units.party1.level = 9; W.units.party2.level = 9
        refresh()
        id, u = nextCast("PALADIN")
        eq(id, 19742, "below level 10: no Kings, Wisdom for a mana user")
        eq(u, "party1", "Wisdom on the priest")
        local spell = click()
        eq(spell, 19742, "the click casts Wisdom")
        W.auras.party1 = { { name = "Blessing of Wisdom", spellId = 19742 } }
        refresh()
        id, u = nextCast("PALADIN")
        eq(id, 19740, "Might for the rest")
        eq(u, "party2", "Might on the warrior")
        W.units.party2.level = 10; refresh()
        eq((nextCast("PALADIN")), 20217, "at level 10 Kings fits")
        W.extraBuff = nil
        groupDone()
    end

    ---------------------------------------------------------------------------
    -- Paladin blessings that follow PallyPower (read only), and the Greater
    -- Blessing rule.
    ---------------------------------------------------------------------------
    -- A PallyPower as the Forever build exposes it: this paladin's key, the
    -- class numbers, its two assignment tables and GetSpellID, which reads
    -- them (the test's own, short). assign[classId] = blessing;
    -- normal[classId][name] = blessing.
    local CLASS_IDS = { WARRIOR = 1, ROGUE = 2, PRIEST = 3, DRUID = 4, PALADIN = 5, HUNTER = 6, MAGE = 7, WARLOCK = 8, SHAMAN = 9 }
    local pp
    local function pallyPower(assign, normal)
        pp = { calls = 0, player = "Pally", ClassToID = CLASS_IDS }
        _G.PallyPower_Assignments = { Pally = assign or {} }
        _G.PallyPower_NormalAssignments = { Pally = normal or {} }
        function pp:GetSpellID(classId, name)
            pp.calls = pp.calls + 1
            local n = _G.PallyPower_NormalAssignments[self.player]
            n = n and n[classId] and name and n[classId][name] or 0
            local g = _G.PallyPower_Assignments[self.player]
            g = g and g[classId] or 0
            if n == 0 then n = g end
            return n, g
        end
        _G.PallyPower = pp
        return pp
    end
    local function ppDone()
        _G.PallyPower, _G.PallyPower_Assignments, _G.PallyPower_NormalAssignments = nil, nil, nil
    end
    -- A paladin's party: Member1 a priest, Member2 and 3 warriors; the
    -- player has Kings.
    -- Another paladin (with Kings) follows the members: PallyPower is only
    -- followed while one is in the group (`alone`: none).
    local function paladinWorld(known, members, alone)
        groupWorld("PALADIN", known or { 20217, 19742, 19740 })
        W.extraBuff = { name = "Blessing of Kings", spellId = 20217 }
        fire("UNIT_AURA", "player")
        members = members or 3
        party(alone and members or members + 1)
        for i = 2, members do W.units["party" .. i].class = "WARRIOR"; W.units["party" .. i].maxPower = 0 end
        W.units.party1.class = "PRIEST"
        if not alone then
            W.units["party" .. members + 1].class = "PALADIN"
            W.auras["party" .. members + 1] = { { name = "Blessing of Kings", spellId = 20217 } }
        end
        slash("groupbuffs on")
        advance(1.1)
    end
    local function paladinDone()
        ppDone()
        W.extraBuff = nil
        groupDone()
    end
    local function triedCount()
        local n = 0
        for _, t in pairs(ns.GroupBuffs.marks.tried) do
            for _ in pairs(t) do n = n + 1 end
        end
        return n
    end
    local function symbols(n)
        W.bags[0] = n > 0 and { { itemID = 21177, stackCount = n } } or {}
        fire("BAG_UPDATE_DELAYED"); advance(1)
    end

    do -- PallyPower present without any assignment: today's rule, and the tooltip says so
        paladinWorld()
        pallyPower()
        refresh()
        local id, u = nextCast("PALADIN")
        eq(id, 20217, "no assignment: Kings")
        eq(u, "party1", "no assignment: on the first member")
        hover()
        eq(tipLine(3), "The blessing is Larder's default (no other paladin, or no PallyPower assignment).", "the tooltip names the default")
        eq(tipColor(3), rgb(ns.UI.MUTED), "the source line's colour")
        leave()
        check(pp.calls > 0, "PallyPower was asked")
        paladinDone()
    end

    do -- a class assignment, what counts as buffed, and a per-player one over it
        paladinWorld()
        pallyPower({ [1] = 2 }) -- Might on warriors
        W.auras.party1 = { { name = "Blessing of Kings", spellId = 20217 } } -- the priest has one
        refresh()
        local id, u, line = nextCast("PALADIN")
        eq(id, 19740, "Might on a warrior")
        eq(u, "party2", "on the first warrior")
        eq(line.assigned[1], 2, "the first one listed has Might assigned")
        eq(line.perPlayer[1], false, "by class")
        hover()
        eq(tipLine(3), "The blessing is assigned by PallyPower.", "the tooltip names PallyPower")
        leave()
        -- Kings isn't what was assigned: the warrior is still missing Might.
        W.auras.party2 = { { name = "Blessing of Kings", spellId = 20217 } }
        refresh()
        id, u = nextCast("PALADIN")
        eq(id, 19740, "another blessing doesn't count")
        eq(u, "party2", "the same warrior")
        -- The assigned one, normal or Greater, from anyone, does.
        W.auras.party2 = { { name = "Blessing of Might", spellId = 19835 } }
        W.auras.party3 = { { name = "Greater Blessing of Might", spellId = 25782 } }
        refresh()
        eq((nextCast("PALADIN")), nil, "Might of any rank, and Greater Might, count as buffed")
        -- A per-player assignment wins for that player: Kings for Member3.
        W.auras.party3 = {}
        pallyPower({ [1] = 2 }, { [1] = { Member3 = 3 } })
        refresh()
        id, u = nextCast("PALADIN")
        eq(id, 20217, "per player: Kings on Member3")
        eq(u, "party3", "on Member3")
        hover()
        eq(tipLine(3), "The blessing is assigned to this player by PallyPower.", "the tooltip says per player")
        leave()
        local spell = click()
        eq(spell, 20217, "the click casts it")
        -- It is applied per member in the class too: Member2's Might is still Might.
        W.auras.party2 = {}
        W.auras.party3 = { { name = "Blessing of Kings", spellId = 20217 } }
        refresh()
        eq((nextCast("PALADIN")), 19740, "the other warrior keeps the class assignment")
        -- An assignment of a blessing the paladin doesn't know: nothing for Larder to cast.
        pallyPower({ [1] = 6 })
        refresh()
        eq((nextCast("PALADIN")), nil, "a blessing this paladin can't cast: left alone")
        paladinDone()
    end

    do -- PallyPower manages this paladin: whoever it gave them nothing for is left alone
        paladinWorld({ 20217, 19742, 19740 })
        pallyPower({ [1] = 2 }) -- only Might on warriors
        -- The priest has no blessing at all; the player has none either.
        W.extraBuff = nil; fire("UNIT_AURA", "player")
        refresh()
        local line = ns.GroupBuffs.Missing("PALADIN")[1]
        eq(line and table.concat(line.names, ","), "Member2,Member3", "only the warriors are listed: the priest and the player are left alone")
        local id, u = nextCast("PALADIN")
        eq(id, 19740, "Might")
        eq(u, "party2", "on the first warrior")
        -- Per-player entries alone also mean PallyPower manages this paladin.
        pallyPower({}, { [1] = { Member3 = 3 } })
        refresh()
        line = ns.GroupBuffs.Missing("PALADIN")[1]
        eq(line and table.concat(line.names, ","), "Member3", "a per-player assignment alone: only that player")
        id, u = nextCast("PALADIN")
        eq(id, 20217, "Kings on Member3")
        -- Sacrifice (7) and Horn of Lordaeron (8): assigned, but nothing for Larder to cast.
        for _, n in ipairs({ 7, 8 }) do
            pallyPower({ [1] = n })
            refresh()
            eq((nextCast("PALADIN")), nil, "blessing " .. n .. ": assigned, nothing to cast")
            eq(#ns.GroupBuffs.Missing("PALADIN"), 0, "blessing " .. n .. ": nobody listed")
        end
        -- Another class's assignment: the warriors are alone now.
        pallyPower({ [3] = 3 })
        refresh()
        line = ns.GroupBuffs.Missing("PALADIN")[1]
        eq(line and table.concat(line.names, ","), "Member1", "Kings on priests only")
        -- The paladin's own class, assigned: the player is listed.
        pallyPower({ [5] = 3 })
        refresh()
        line = ns.GroupBuffs.Missing("PALADIN")[1]
        eq(line and table.concat(line.names, ","), "Tester", "an assignment for paladins: the player")
        -- Without an assignment at all, or when PallyPower can't be read, today's rule for everyone.
        pallyPower()
        refresh()
        line = ns.GroupBuffs.Missing("PALADIN")[1]
        eq(line and #line.names, 4, "no assignment at all: everyone, by the default")
        paladinDone()
    end

    do -- PallyPower is followed only while another paladin is about
        paladinWorld({ 20217, 19742, 19740 })
        pallyPower({ [1] = 2 }) -- Might on warriors, kept from an old raid
        W.auras.party1 = { { name = "Blessing of Kings", spellId = 20217 } }
        refresh()
        local line = ns.GroupBuffs.Missing("PALADIN")[1]
        eq(line and table.concat(line.names, ","), "Member2,Member3", "a second paladin: PallyPower decides")
        eq((nextCast("PALADIN")), 19740, "Might, as assigned")
        hover()
        eq(tipLine(4), "Following PallyPower (2 paladins).", "the tooltip says so, counting the player")
        eq(tipColor(4), rgb(ns.UI.MUTED), "its colour")
        leave()
        -- The other paladin leaves: the stored assignment is ignored.
        W.units.party4 = nil; W.auras.party4 = nil; W.groupSize = 4
        refresh()
        line = ns.GroupBuffs.Missing("PALADIN")[1]
        eq(line and table.concat(line.names, ","), "Member2,Member3", "(the priest has Kings)")
        eq((nextCast("PALADIN")), 20217, "alone: Larder's own rule, Kings")
        W.auras.party2, W.auras.party3 = { { name = "Blessing of Kings", spellId = 20217 } }, { { name = "Blessing of Kings", spellId = 20217 } }
        W.auras.party1 = {}
        refresh()
        eq((nextCast("PALADIN")), 20217, "alone: even the class PallyPower gave nobody gets the default")
        hover()
        check(not tipHas("Following PallyPower"), "no 'following' line when alone")
        leave()
        -- Back again.
        W.units.party4 = { name = "Other", class = "PALADIN", level = 60, maxPower = 1000 }
        W.auras.party4 = { { name = "Blessing of Kings", spellId = 20217 } }
        W.groupSize = 5
        refresh()
        eq((nextCast("PALADIN")), 19740, "a second paladin again: the warriors have Kings, not the Might assigned; the priest is left alone")
        paladinDone()
    end

    do -- only a paladin whose class can be read counts
        paladinWorld({ 20217, 19742, 19740 })
        pallyPower({ [1] = 2 })
        W.auras.party1 = { { name = "Blessing of Kings", spellId = 20217 } }
        W.identitySecret = true
        refresh()
        eq((nextCast("PALADIN")), 20217, "the other paladin's class is hidden: not counted, the default")
        W.identitySecret = false
        W.units.party4.class = nil
        refresh()
        eq((nextCast("PALADIN")), 20217, "a class that is unknown: not a paladin")
        W.units.party4.class = "PALADIN"
        refresh()
        eq((nextCast("PALADIN")), 19740, "readable again: PallyPower")
        paladinDone()
    end

    do -- a cast long after the click is not the click's
        paladinWorld({ 20217, 19742, 19740, 25782 })
        pallyPower({ [1] = 2 })
        W.auras.party1 = { { name = "Blessing of Kings", spellId = 20217 } }
        symbols(1)
        refresh()
        local s1 = click()
        eq(s1, 25782, "a Greater Blessing")
        fire("UI_ERROR_MESSAGE", 51, "Out of range.")
        eq(triedCount(), 1, "the error line marks the target")
        advance(6)
        castResult("UNIT_SPELLCAST_SUCCEEDED", 25782) -- cast from an action bar
        local noDone = true
        for _, t in pairs(ns.GroupBuffs.marks.done) do for _ in pairs(t) do noDone = false end end
        check(noDone, "6 s after the click: not the click's cast, nobody marked done")
        paladinDone()
    end

    do -- numbers Larder doesn't know, and things that aren't numbers: today's rule
        paladinWorld({ 20217, 19742, 19740, 1038 })
        W.auras.party1 = { { name = "Blessing of Kings", spellId = 20217 } }
        local bad = { 9, 99, 0, -1, 2.5, "2", true, false, {}, 0 / 0, math.huge }
        for i, v in ipairs(bad) do
            pallyPower({ [1] = v })
            refresh()
            local id, u = nextCast("PALADIN")
            eq(id, 20217, "a bad number " .. i .. " (" .. tostring(v) .. "): Kings, the default")
            eq(u, "party2", "a bad number " .. i .. ": on the first warrior")
        end
        pallyPower({ [1] = 4 }) -- Salvation: known, so it is followed
        refresh()
        eq((nextCast("PALADIN")), 1038, "Salvation, when known and assigned")
        paladinDone()
    end

    do -- a PallyPower that isn't what Larder expects: no error, today's rule
        paladinWorld()
        W.auras.party1 = { { name = "Blessing of Kings", spellId = 20217 } }
        local printed = #W.printed
        local boom = function() error("boom") end
        local hostile = setmetatable({}, { __index = boom })
        local cases = {
            { "a string", function() _G.PallyPower = "PallyPower" end },
            { "a number", function() _G.PallyPower = 5 end },
            { "no class numbers", function() pallyPower({ [1] = 2 }); pp.ClassToID = nil end },
            { "class numbers of the wrong kind", function() pallyPower({ [1] = 2 }); pp.ClassToID = 5 end },
            { "class numbers that raise", function() pallyPower({ [1] = 2 }); pp.ClassToID = hostile end },
            { "a class number of the wrong kind", function() pallyPower({ [1] = 2 }); pp.ClassToID = { WARRIOR = "1" } end },
            { "GetSpellID raising", function() pallyPower({ [1] = 2 }); pp.GetSpellID = boom end },
            { "GetSpellID giving a table", function() pallyPower({ [1] = 2 }); pp.GetSpellID = function() return {}, {} end end },
            { "GetSpellID giving nothing", function() pallyPower({ [1] = 2 }); pp.GetSpellID = function() end end },
            { "a PallyPower that raises on every read", function() _G.PallyPower = hostile end },
            { "tables that raise", function()
                pallyPower({ [1] = 2 }); pp.GetSpellID = nil
                _G.PallyPower_Assignments = hostile; _G.PallyPower_NormalAssignments = hostile
            end },
            { "tables of the wrong kind", function()
                pallyPower({ [1] = 2 }); pp.GetSpellID = nil
                _G.PallyPower_Assignments = { Pally = 5 }; _G.PallyPower_NormalAssignments = "x"
            end },
            { "no key for this paladin", function() pallyPower({ [1] = 2 }); pp.GetSpellID = nil; pp.player = 5 end },
        }
        for _, c in ipairs(cases) do
            ppDone(); c[2]()
            local ok = pcall(refresh)
            check(ok, c[1] .. ": no error")
            local id, u = nextCast("PALADIN")
            eq(id, 20217, c[1] .. ": Kings, the default")
            eq(u, "party2", c[1] .. ": on the first warrior")
        end
        local errors = 0
        for i = printed + 1, #W.printed do
            if W.printed[i]:find("hit an error", 1, true) then errors = errors + 1 end
        end
        eq(errors, 0, "none of it printed an error")
        -- GetSpellID not a function: the tables are read instead.
        pallyPower({ [1] = 2 }); pp.GetSpellID = "x"
        refresh()
        eq((nextCast("PALADIN")), 19740, "GetSpellID not a function: the tables")
        -- Without GetSpellID the two tables are read the same way.
        pallyPower({ [1] = 2 }, { [1] = { Member3 = 3 } }); pp.GetSpellID = nil
        refresh()
        eq((nextCast("PALADIN")), 19740, "tables only: the class assignment")
        W.auras.party2 = { { name = "Blessing of Might", spellId = 19740 } }
        refresh()
        local id, u = nextCast("PALADIN")
        eq(id, 20217, "tables only: the per-player assignment")
        eq(u, "party3", "tables only: on Member3")
        paladinDone()
    end

    do -- combat: nothing of PallyPower's is read or called
        paladinWorld()
        pallyPower({ [1] = 2 })
        refresh()
        local reader = ns.PallyPowerReader
        eq(reader.Assignment("WARRIOR", "Member2"), 2, "out of combat: the assignment")
        local calls = pp.calls
        W.combat = true
        eq(reader.Assignment("WARRIOR", "Member2"), nil, "in combat: nothing")
        eq(reader.Present(), false, "in combat: not present")
        eq(ns.GroupBuffs.Missing("PALADIN"), nil, "in combat the reminder reads nothing")
        fire("GROUP_ROSTER_UPDATE"); advance(2)
        eq(pp.calls, calls, "PallyPower's function was not called in combat")
        W.combat = false
        paladinDone()
    end

    do -- Greater Blessings: known, a Symbol of Kings and two of the class missing it
        paladinWorld({ 20217, 19742, 19740, 25782, 25898 })
        W.spellNames[25782], W.spellNames[19740] = "Greater Blessing of Might", "Blessing of Might"
        pallyPower({ [1] = 2 }) -- Might on warriors
        W.auras.party1 = { { name = "Blessing of Kings", spellId = 20217 } }
        symbols(1)
        refresh()
        local id, u, _, rank, _, _, members = nextCast("PALADIN")
        eq(id, 25782, "two warriors missing Might: the Greater Blessing")
        eq(u, "party2", "on the first of them")
        eq(rank, 1, "its rank")
        eq(table.concat(members, ","), "party2,party3", "it covers both")
        hover()
        eq(tipLine(2), "Next click: Greater Blessing of Might (Rank 1) on Member2, covering their class (2 missing).", "the tooltip")
        leave()
        local spell, unit = click()
        eq(spell, 25782, "the click casts it")
        eq(unit, "party2", "on Member2")
        castResult("UNIT_SPELLCAST_SUCCEEDED", 25782)
        eq((nextCast("PALADIN")), nil, "both warriors were covered: nobody left")
        -- A failure moves on to the other warrior, still a Greater Blessing.
        for k in pairs(ns.GroupBuffs.marks.done) do ns.GroupBuffs.marks.done[k] = nil end
        click()
        castResult("UNIT_SPELLCAST_FAILED", 25782)
        id, u = nextCast("PALADIN")
        eq(id, 25782, "after a failure: still the Greater Blessing")
        eq(u, "party3", "on the other warrior")
        for k in pairs(ns.GroupBuffs.marks.tried) do ns.GroupBuffs.marks.tried[k] = nil end
        -- No Symbol of Kings: the normal blessing, one member at a time.
        symbols(0)
        refresh()
        id, u = nextCast("PALADIN")
        eq(id, 19740, "no Symbol of Kings: the normal blessing")
        eq(u, "party2", "on the first warrior")
        symbols(1)
        refresh()
        eq((nextCast("PALADIN")), 25782, "a Symbol of Kings again")
        -- The paladin doesn't know the Greater Blessing.
        known[25782] = nil
        refresh()
        eq((nextCast("PALADIN")), 19740, "Greater Might not known: the normal blessing")
        known[25782] = true
        -- Only one warrior missing it.
        W.auras.party3 = { { name = "Blessing of Might", spellId = 19740 } }
        refresh()
        eq((nextCast("PALADIN")), 19740, "one warrior missing it: the normal blessing")
        W.auras.party3 = {}
        -- A per-player assignment is always the normal blessing, and doesn't count toward the class.
        pallyPower({ [1] = 2 }, { [1] = { Member2 = 2 } })
        refresh()
        id, u = nextCast("PALADIN")
        eq(id, 19740, "a per-player assignment: the normal blessing")
        eq(u, "party2", "on that player")
        click(); castResult("UNIT_SPELLCAST_SUCCEEDED", 19740)
        id, u = nextCast("PALADIN")
        eq(id, 19740, "the other warrior is alone in the class now: the normal blessing")
        eq(u, "party3", "on Member3")
        -- A member too low for the Greater rank: the normal blessing.
        pallyPower({ [1] = 2 })
        for k in pairs(ns.GroupBuffs.marks.done) do ns.GroupBuffs.marks.done[k] = nil end
        W.units.party2.level = 40
        refresh()
        eq((nextCast("PALADIN")), 19740, "a level 40 member: below Greater Might's rank")
        W.units.party2.level = 60
        refresh()
        -- Another class's members don't count: a priest and a warrior missing the same blessing.
        pallyPower({ [1] = 2, [3] = 2 })
        W.auras.party1 = {}
        W.auras.party3 = { { name = "Blessing of Might", spellId = 19740 } }
        refresh()
        eq((nextCast("PALADIN")), 19740, "a priest and a warrior: one of each class, the normal blessing")
        paladinDone()
    end

    do -- without PallyPower: the same Greater rule on today's choice (Kings)
        paladinWorld({ 20217, 19742, 19740, 25898 })
        W.auras.party1 = { { name = "Blessing of Kings", spellId = 20217 } }
        symbols(1)
        refresh()
        local id, u, _, _, _, _, members = nextCast("PALADIN")
        eq(id, 25898, "two warriors missing a blessing: Greater Kings")
        eq(u, "party2", "on the first")
        eq(#members, 2, "covering both")
        hover()
        check(not tipHas("The blessing is"), "without PallyPower the tooltip names no source")
        leave()
        symbols(0)
        refresh()
        eq((nextCast("PALADIN")), 20217, "no Symbol of Kings: Kings")
        -- The priest alone in its class: the normal one.
        symbols(1)
        W.auras.party1, W.auras.party2, W.auras.party3 = {}, { { name = "Blessing of Might", spellId = 19740 } }, {}
        W.units.party3.class = "PRIEST"
        refresh()
        id, u = nextCast("PALADIN")
        eq(id, 25898, "two priests missing a blessing: Greater Kings")
        eq(u, "party1", "on the first priest")
        W.units.party3.class = "WARRIOR"
        refresh()
        id, u = nextCast("PALADIN")
        eq(id, 20217, "a priest and a warrior: Kings on one at a time")
        eq(u, "party1", "the priest first")
        paladinDone()
    end

    do -- WoW Forever: full names ("First Last") key the per-player assignments
        paladinWorld()
        T.installForever()
        W.units.party1.surname = "Ashvale"
        W.units.party2.name, W.units.party2.surname = "Aria", "Stone"
        W.units.party3.name, W.units.party3.surname = "Bram", "Reed"
        W.auras.party1 = { { name = "Blessing of Kings", spellId = 20217 } }
        pallyPower({ [1] = 2 }, { [1] = { ["Aria Stone"] = 3 } })
        refresh()
        local id, u = nextCast("PALADIN")
        eq(id, 20217, "Forever: Kings for 'Aria Stone', by full name")
        eq(u, "party2", "Forever: on Aria")
        hover()
        eq(tipLine(3), "The blessing is assigned to this player by PallyPower.", "Forever: per player")
        leave()
        -- The first name alone is not the key.
        pallyPower({ [1] = 2 }, { [1] = { Aria = 3 } })
        refresh()
        id, u = nextCast("PALADIN")
        eq(id, 19740, "Forever: a first name alone is no key")
        eq(u, "party2", "Forever: the class assignment on Aria")
        -- The class assignment without Greater Blessings known.
        pallyPower({ [1] = 2 })
        refresh()
        eq((nextCast("PALADIN")), 19740, "Forever: the class assignment")
        paladinDone()
    end

    do -- WoW Forever: Greater Blessings, with full names and a per-player exception
        paladinWorld({ 20217, 19742, 19740, 25782 })
        T.installForever()
        W.units.party1.class, W.units.party1.maxPower = "WARRIOR", 0
        W.units.party1.name, W.units.party1.surname = "Cato", "Vale"
        W.units.party2.name, W.units.party2.surname = "Aria", "Stone"
        W.units.party3.name, W.units.party3.surname = "Bram", "Reed"
        W.units.party4.name, W.units.party4.surname = "Dara", "Holt"
        W.auras.party1 = {}
        symbols(1)
        pallyPower({ [1] = 2 })
        refresh()
        local id, u, _, _, _, _, members = nextCast("PALADIN")
        eq(id, 25782, "Forever: Greater Might for three warriors")
        eq(#members, 3, "Forever: covering all three")
        pallyPower({ [1] = 2 }, { [1] = { ["Aria Stone"] = 2 } })
        refresh()
        id, u, _, _, _, _, members = nextCast("PALADIN")
        eq(id, 25782, "Forever: the two others get a Greater Blessing")
        eq(u, "party1", "Forever: on Cato")
        eq(#members, 2, "Forever: covering those two, not Aria (full name, per player)")
        click(); castResult("UNIT_SPELLCAST_SUCCEEDED", 25782)
        id, u = nextCast("PALADIN")
        eq(id, 19740, "Forever: Aria's per-player assignment: the normal blessing")
        eq(u, "party2", "Forever: on Aria")
        paladinDone()
    end

    do -- secret names and classes (Forever): no error, nothing guessed
        paladinWorld()
        T.installForever()
        local undo = Secret.strictNil("Larder")
        W.units.party2.surname = "Stone"
        W.auras.party1 = { { name = "Blessing of Kings", spellId = 20217 } }
        pallyPower({ [1] = 2 }, { [1] = { ["Member2 Stone"] = 3 } })
        W.identitySecret = true
        local printed = #W.printed
        local ok = pcall(refresh)
        check(ok, "secret names and classes: refresh raises nothing")
        local okc, id = pcall(nextCast, "PALADIN")
        check(okc, "secret names and classes: the next cast raises nothing")
        eq(id, 20217, "classes hidden: no other paladin seen, so Larder's own rule (Kings)")
        -- Without an assignment the default rule still works.
        pallyPower()
        local ok2 = pcall(refresh)
        check(ok2, "secret names, no assignment: no error")
        -- A secret spell ID on a failure marks nothing and raises nothing.
        W.identitySecret = false
        pallyPower({ [1] = 2 })
        refresh()
        local spell = click()
        local ok3 = pcall(fire, "UNIT_SPELLCAST_FAILED", "player", "Cast-x", Secret.new(spell or 0))
        check(ok3, "a secret spell ID on a failure: no error")
        eq(triedCount(), 0, "and it marks nobody")
        local errors = 0
        for i = printed + 1, #W.printed do
            if W.printed[i]:find("hit an error", 1, true) then errors = errors + 1 end
        end
        eq(errors, 0, "no error printed")
        undo()
        paladinDone()
    end

    do -- the events: the player's failed casts and the click's error line
        paladinWorld()
        local events = ns.GroupBuffs.events.events
        for _, e in ipairs({ "UNIT_SPELLCAST_FAILED", "UNIT_SPELLCAST_FAILED_QUIET", "UNIT_SPELLCAST_INTERRUPTED" }) do
            eq(type(events[e]) == "table" and events[e][1], "player", e .. " for the player only")
        end
        check(events.UI_ERROR_MESSAGE, "the red error lines")
        paladinDone()
        -- A client without one of the events keeps the others.
        groupWorld("PRIEST", { 1243 })
        W.unknownEvents = { UNIT_SPELLCAST_FAILED_QUIET = true }
        local ok = pcall(slash, "groupbuffs on")
        check(ok, "an event the client doesn't have: no error")
        events = ns.GroupBuffs.events.events
        check(events.UNIT_SPELLCAST_FAILED and events.UNIT_SPELLCAST_INTERRUPTED and events.UI_ERROR_MESSAGE, "the others are still registered")
        groupDone()
    end

    -- Failed casts move on to the next person, for every class.
    local function failWorld(members)
        groupWorld("PRIEST", FORT)
        names()
        party(members or 2)
        slash("groupbuffs on"); advance(1.1)
    end
    for _, event in ipairs({ "UNIT_SPELLCAST_FAILED", "UNIT_SPELLCAST_FAILED_QUIET", "UNIT_SPELLCAST_INTERRUPTED" }) do
        do
            failWorld()
            local _, unit = click()
            eq(unit, "player", event .. ": the player first")
            castResult(event, 133)
            _, unit = click()
            eq(unit, "player", event .. ": another spell's failure marks nobody")
            castResult(event, 10938)
            _, unit = click()
            eq(unit, "party1", event .. ": the next one")
            fire(event, "party1", "Cast-9", 10938) -- (not registered for others: the handler still ignores it)
            groupDone()
        end
    end

    do -- the red error line right after a click counts as the click's failure, once
        failWorld()
        local _, unit = click()
        eq(unit, "player", "the player first")
        fire("UI_ERROR_MESSAGE", 51, "Out of range.")
        eq(triedCount(), 1, "an error line right after the click: the target is tried")
        _, unit = click()
        eq(unit, "party1", "the next click moves on")
        -- With the cast's own failure event too: marked once, no more.
        castResult("UNIT_SPELLCAST_FAILED", 10938)
        eq(triedCount(), 2, "the event after an error line marks nothing more for that click")
        -- No click, no mark.
        for k in pairs(ns.GroupBuffs.marks.tried) do ns.GroupBuffs.marks.tried[k] = nil end
        fire("UI_ERROR_MESSAGE", 51, "Out of range.")
        eq(triedCount(), 0, "an error line with no click pending marks nobody")
        -- Too late after the click.
        click()
        advance(2)
        fire("UI_ERROR_MESSAGE", 51, "Out of range.")
        eq(triedCount(), 0, "an error line long after the click marks nobody")
        -- A landed cast is no failure.
        for k in pairs(ns.GroupBuffs.marks.tried) do ns.GroupBuffs.marks.tried[k] = nil end
        click()
        castResult("UNIT_SPELLCAST_SUCCEEDED", 10938)
        fire("UI_ERROR_MESSAGE", 51, "Out of range.")
        eq(triedCount(), 0, "an error line after the cast landed marks nobody")
        groupDone()
    end

    do -- a failed member goes behind the others; the round starts again once all were tried
        failWorld()
        local order = {}
        for i = 1, 6 do
            local _, unit = click()
            order[i] = unit
            castResult("UNIT_SPELLCAST_FAILED", 10938)
        end
        eq(table.concat(order, ","), "player,party1,party2,player,party1,party2", "each is offered once, then the round starts again")
        groupDone()
    end

    do -- a failed member who is the only one in reach is offered again at once
        failWorld()
        click()
        castResult("UNIT_SPELLCAST_FAILED", 10938)
        W.range.party1, W.range.party2 = false, false -- the others can't be reached
        local _, unit = click()
        eq(unit, "player", "the others out of range: the failed one comes back right away")
        castResult("UNIT_SPELLCAST_FAILED", 10938)
        W.range.party1 = true
        _, unit = click()
        eq(unit, "party1", "party1 in reach: before the failed one")
        groupDone()
    end

    do -- a failure lasts 30 seconds at most
        failWorld()
        local _, unit = click()
        eq(unit, "player", "the player first")
        castResult("UNIT_SPELLCAST_FAILED", 10938)
        _, unit = click()
        eq(unit, "party1", "right after: another member before the failed one")
        advance(29)
        _, unit = click()
        eq(unit, "party1", "29 s later: still behind the others")
        advance(1.2)
        _, unit = click()
        eq(unit, "player", "after 30 s: the player first again")
        groupDone()
    end

    do -- the last one left in a line fails: the next line comes next, not the same member again
        groupWorld("PRIEST", with(FORT, 14752, 14818, 14819, 27841))
        names(); W.spellNames[27841] = "Divine Spirit"
        W.noFortitude = false
        W.extraBuff = { name = "Divine Spirit", spellId = 27841 }
        fire("UNIT_AURA", "player")
        party(2)
        W.auras.party1 = { { name = "Divine Spirit", spellId = 27841 } } -- misses Fortitude
        W.auras.party2 = { { name = "Power Word: Fortitude", spellId = 10938 } } -- misses Divine Spirit
        slash("groupbuffs on"); advance(1.1)
        local order = {}
        for i = 1, 4 do
            local spell, unit = click()
            order[i] = tostring(spell) .. "@" .. tostring(unit)
            castResult("UNIT_SPELLCAST_FAILED", spell)
        end
        eq(table.concat(order, " "), "10938@party1 27841@party2 10938@party1 27841@party2", "Fortitude fails: Divine Spirit next, then round again")
        W.extraBuff = nil
        groupDone()
    end

    do -- a self buff that fails: the group line comes next
        groupWorld("PRIEST", with(FORT, 588))
        names(); W.spellNames[588] = "Inner Fire"
        party(1)
        slash("groupbuffs on"); advance(1.1)
        local s1, u1 = click()
        eq(s1, 588, "Inner Fire first")
        eq(u1, "player", "on the player")
        castResult("UNIT_SPELLCAST_FAILED", 588)
        local s2, u2 = click()
        eq(s2, 10938, "after the failure: the group line")
        eq(u2, "player", "Fortitude on the player")
        castResult("UNIT_SPELLCAST_FAILED", 10938)
        local s3, u3 = click()
        eq(u3, "party1", "and then the next member")
        groupDone()
    end

    do -- an error line then the landed cast: the cast's members are done, no second Greater Blessing
        paladinWorld({ 20217, 19742, 19740, 25782, 25898 })
        pallyPower({ [1] = 2 })
        W.auras.party1 = { { name = "Blessing of Kings", spellId = 20217 } }
        symbols(2)
        refresh()
        local s1, u1 = click()
        eq(s1, 25782, "a Greater Blessing")
        fire("UI_ERROR_MESSAGE", 51, "Inventory is full.")
        castResult("UNIT_SPELLCAST_SUCCEEDED", s1)
        eq(triedCount(), 0, "the landed cast clears the error line's mark")
        local s2 = click()
        eq(s2, nil, "no second Greater Blessing before the refresh (the class is done)")
        -- An error line, then the failure: the target is tried and the other warrior comes next.
        refresh()
        W.auras.party2, W.auras.party3 = {}, {}
        for k in pairs(ns.GroupBuffs.marks.done) do ns.GroupBuffs.marks.done[k] = nil end
        refresh()
        local _, u3 = click()
        eq(u3, "party2", "the first warrior")
        fire("UI_ERROR_MESSAGE", 51, "Out of range.")
        castResult("UNIT_SPELLCAST_FAILED", 25782)
        _, u3 = click()
        eq(u3, "party3", "after the failure: the other warrior")
        paladinDone()
    end

    do -- a click during the global cooldown arms nothing, so its failure marks nobody
        failWorld()
        local cd = { startTime = 0, duration = 0, isEnabled = true }
        C_Spell.GetSpellCooldown = function(id) if id == 61304 then return cd end end
        cd.startTime, cd.duration = GetTime() - 0.5, 1.5
        local spell = click()
        eq(spell, nil, "during the global cooldown: nothing cast")
        castResult("UNIT_SPELLCAST_FAILED", 10938) -- "not ready"
        eq(triedCount(), 0, "so the failure marks nobody")
        fire("UI_ERROR_MESSAGE", 51, "Ability is not ready yet.")
        eq(triedCount(), 0, "nor does the error line")
        cd.startTime = GetTime() - 2
        local _, unit = click()
        eq(unit, "player", "after it: the same person, nobody skipped")
        -- A secret answer counts as not running.
        cd.startTime, cd.duration = Secret.new(GetTime()), Secret.new(1.5)
        spell = click()
        eq(spell, 10938, "a secret cooldown: the click goes through")
        C_Spell.GetSpellCooldown = nil
        groupDone()
    end

    do -- a landed cast clears the mark; so does a roster change
        failWorld(0)
        click()
        castResult("UNIT_SPELLCAST_FAILED", 10938)
        -- (only the player missing it: offered again at once)
        eq(triedCount(), 1, "the only one left: tried, and offered again")
        eq(select(2, click()), "player", "the only one left comes back")
        failWorld(2)
        click()
        castResult("UNIT_SPELLCAST_FAILED", 10938)
        eq(triedCount(), 1, "a failure: the target is tried")
        fire("GROUP_ROSTER_UPDATE"); advance(1.1)
        eq(triedCount(), 0, "someone left or joined: the marks are cleared")
        click()
        castResult("UNIT_SPELLCAST_FAILED", 10938)
        local _, unit = click()
        eq(unit, "party1", "the next one")
        castResult("UNIT_SPELLCAST_SUCCEEDED", 10938)
        W.auras.party1 = { { name = "Power Word: Fortitude", spellId = 10938 } }
        local G = ns.GroupBuffs
        local entry = G.CLASSES.PRIEST[1]
        eq(G.marks.tried[entry] and G.marks.tried[entry].party1, nil, "a landed cast clears the member's mark")
        groupDone()
    end

    do -- a group spell that is interrupted moves to the next member of the subgroup
        groupWorld("MAGE", { 1459, 10157, 23028 })
        W.bags[0] = { { itemID = 17020, stackCount = 5 } } -- Arcane Powder
        fire("BAG_UPDATE_DELAYED"); advance(1)
        party(3)
        W.noFortitude = false
        W.units.party1.class, W.units.party2.class, W.units.party3.class = "MAGE", "MAGE", "MAGE"
        slash("groupbuffs on"); advance(1.1)
        local spell, unit = click()
        eq(spell, 23028, "a group spell when 3 or more miss it")
        eq(unit, "player", "the player first")
        castResult("UNIT_SPELLCAST_INTERRUPTED", 23028)
        spell, unit = click()
        eq(unit, "party1", "an interrupted group spell: the next member of the subgroup")
        groupDone()
    end

    do -- combat: nothing is marked by a failure in combat
        failWorld()
        click()
        W.combat = true
        castResult("UNIT_SPELLCAST_FAILED", 10938)
        fire("UI_ERROR_MESSAGE", 51, "Out of range.")
        eq(triedCount(), 0, "in combat nothing is marked")
        W.combat = false
        groupDone()
    end

    -- Self buffs, forms and the healthstone: the best known spell on the
    -- player, no level check.
    for _, c in ipairs({
        { "MAGE", { 168, 7300, 7302, 7320, 6117 }, 6117, "Mage Armor before Ice and Frost" },
        { "MAGE", { 168, 7300, 7302 }, 7302, "Ice Armor before Frost" },
        { "MAGE", { 168, 7300 }, 7300, "Frost Armor, its highest rank" },
        { "WARLOCK", { 687, 696, 706 }, 706, "Demon Armor before Demon Skin" },
        { "WARLOCK", { 687, 696 }, 696, "Demon Skin, its highest rank" },
        { "HUNTER", { 13165, 14318, 13163 }, 14318, "Aspect of the Hawk" },
        { "PALADIN", { 465, 10290 }, 10290, "Devotion Aura" },
        { "DRUID", { 768, 5487, 9634 }, 768, "feral: Cat Form", spec = "feral", tip = "Next click: Cat Form" },
        { "DRUID", { 768, 5487, 9634 }, 9634, "guardian: Dire Bear Form", spec = "guardian" },
        { "DRUID", { 768, 5487 }, 5487, "guardian: Bear Form", spec = "guardian" },
        { "WARLOCK", { 6201, 6202 }, 6202, "a healthstone with a soul shard", bags = { { 6265 } } },
        { "WARLOCK", { 6201, 6202 }, nil, "no soul shard: no healthstone cast", bags = {} },
    }) do
        local class, spells, want, what = c[1], c[2], c[3], c[4]
        groupWorld(class, spells)
        W.spellNames[768] = "Cat Form"
        if c.spec then ns.SetSpec(c.spec) end
        if c.bags then bag(c.bags) end
        slash("groupbuffs on"); advance(1.1)
        check(#lines() > 0, what .. ": the box shows it")
        local spell, unit = click()
        eq(spell, want, what)
        if want then eq(unit, "player", what .. ": on the player") end
        if c.tip then
            hover()
            eq(tipLine(2), c.tip, what .. ": the tooltip")
            leave()
        end
        groupDone()
    end

    do -- NextCast only reads; the tooltip's next click follows each result while it is up
        groupWorld("PRIEST", FORT)
        names()
        party(2)
        slash("groupbuffs on"); advance(1.1)
        local f, b, G = ns.GroupBuffs.GetFrame(), button(), ns.GroupBuffs
        check(G.NextCast ~= nil and b ~= nil, "G.NextCast and the button exist")
        if G.NextCast and b then
            local missing = G.Missing("PRIEST")
            local timers, calls, nPoints, w, h = #W.timers, #W.secureCalls, #f.points, f:GetWidth(), f:GetHeight()
            local alpha = tint() and tint():GetAlpha()
            local a = { G.NextCast(missing) }
            local again = { G.NextCast(missing) }
            eq(again[1], a[1], "the same spell twice: no mark set")
            eq(again[2], a[2], "the same unit twice: no mark set")
            eq(b and b.attributes.spell, nil, "NextCast sets no spell attribute")
            eq(b and b.attributes.unit, nil, "NextCast sets no unit attribute")
            eq(#W.timers, timers, "NextCast starts no timer")
            eq(#W.secureCalls, calls, "NextCast makes no protected call")
            eq(#f.points, nPoints, "NextCast moves nothing")
            eq(f:GetWidth(), w, "NextCast sizes nothing (width)")
            eq(f:GetHeight(), h, "NextCast sizes nothing (height)")
            eq(tint() and tint():GetAlpha(), alpha, "NextCast leaves the tint")
            -- Reads per click: PreClick only (PostClick only clears the attributes).
            local nextCastFn, reads = G.NextCast, 0
            G.NextCast = function(...) reads = reads + 1 return nextCastFn(...) end
            local spell, unit = click()
            eq(spell, a[1], "the click casts what NextCast said")
            eq(unit, a[2], "on whom NextCast said")
            eq(reads, 1, "one read a click (PreClick)")
            -- With the tooltip up, each result moves its next click line on.
            hover()
            eq(tipLine(2), "Next click: Power Word: Fortitude (Rank 6) on you.", "the tooltip before the result")
            castResult("UNIT_SPELLCAST_SUCCEEDED", 10938)
            eq(tipLine(2), "Next click: Power Word: Fortitude (Rank 6) on Member1", "landed on the player: the tooltip names Member1")
            click()
            castResult("UNIT_SPELLCAST_SUCCEEDED", 10938)
            eq(tipLine(2), "Next click: Power Word: Fortitude (Rank 6) on Member2", "landed on Member1: the tooltip names Member2")
            click()
            castResult("UNIT_SPELLCAST_FAILED", 10938)
            eq(tipLine(2), "Next click: Power Word: Fortitude (Rank 6) on Member2",
                "failed on Member2, the last one left: the round starts again with them")
            -- With the tooltip down, a result reads nothing.
            leave()
            advance(3.1)
            click()
            local before = reads
            castResult("UNIT_SPELLCAST_FAILED", 10938)
            eq(reads, before, "no read on a result while the tooltip is down")
            G.NextCast = nextCastFn
        end
        groupDone()
    end

    do -- a raid's members by subgroup, then by index within a subgroup
        groupWorld("PRIEST", FORT) -- no Prayer: single casts only
        W.noFortitude = false; fire("UNIT_AURA", "player", { addedAuras = { {} } })
        W.raid = true; W.groupSize = 8
        for i = 1, 8 do
            W.units["raid" .. i] = { name = "Raider" .. i, class = "MAGE", level = 60, maxPower = 1000, subgroup = 1 }
            W.auras["raid" .. i] = { { name = "Power Word: Fortitude", spellId = 10938 } }
        end
        W.units.raid1.is = "player"
        -- Missing it: raid2 in subgroup 2, raid5 and raid8 in subgroup 1.
        W.units.raid2.subgroup = 2
        W.auras.raid2, W.auras.raid5, W.auras.raid8 = {}, {}, {}
        slash("groupbuffs on"); advance(1.1)
        local line = ns.GroupBuffs.Missing("PRIEST")[1]
        eq(line and table.concat(line.units, ","), "raid5,raid8,raid2", "listed by subgroup, then by index")
        local spell, unit = click()
        eq(unit, "raid5", "subgroup 1 first, the lower index first")
        castResult("UNIT_SPELLCAST_SUCCEEDED", spell)
        spell, unit = click()
        eq(unit, "raid8", "raid8 (subgroup 1) before raid2 (subgroup 2)")
        castResult("UNIT_SPELLCAST_SUCCEEDED", spell)
        spell, unit = click()
        eq(unit, "raid2", "subgroup 2 last")
        groupDone()
    end

    do -- no range polling: with the tooltip down nothing asks for range
        groupWorld("PRIEST", FORT)
        -- The player has it, so the next cast is on a member (a range read).
        W.noFortitude = false; fire("UNIT_AURA", "player", { addedAuras = { {} } })
        party(3)
        slash("groupbuffs on"); advance(1.1)
        check(#lines() > 0, "the box is shown")
        hover(); leave()
        check(W.rangeAsks > 0, "the tooltip asked for range (the counter works)")
        W.rangeAsks = 0
        advance(10)
        for _ = 1, 3 do fire("GROUP_ROSTER_UPDATE") end
        fire("READY_CHECK"); fire("UNIT_AURA", "player")
        advance(1.1)
        check(#lines() > 0, "still shown after the refresh")
        eq(W.rangeAsks, 0, "no range asked without a click or the tooltip")
        groupDone()
    end

    do -- usable unknown or secret: the click tries it
        for _, c in ipairs({
            { function() return Secret.new(false) end, "a secret usable" },
            { function() return nil end, "a nil usable" },
        }) do
            groupWorld("PRIEST", FORT)
            party(1)
            C_Spell.IsSpellUsable = c[1]
            slash("groupbuffs on"); advance(1.1)
            local spell, unit = click()
            eq(spell, 10938, c[2] .. ": Fortitude armed")
            eq(unit, "player", c[2] .. ": on the player")
            groupDone()
        end
    end

    do -- a right-drag that combat interrupts: stopped before the lockdown, saved after
        T.implicitProtection = true
        groupWorld("PRIEST", FORT)
        party(1)
        slash("groupbuffs on"); advance(1.1)
        local f, b = ns.GroupBuffs.GetFrame(), button()
        check(b and T.protectedAt(f), "the box is protected through its secure button")
        if b then
            f.GetCenter = function() return 500, 600 end
            b.scripts.OnDragStart(b, "RightButton")
            eq(f.moving, true, "a right-drag out of combat moves the box")
            -- Combat starts mid-drag: PLAYER_REGEN_DISABLED comes just before the lockdown.
            fire("PLAYER_REGEN_DISABLED")
            eq(f.moving == true, false, "the move stopped on PLAYER_REGEN_DISABLED, before the lockdown")
            W.combat = true
            local pts = {}
            for i, p in ipairs(f.points) do pts[i] = table.concat({ tostring(p[1]), tostring(p[2]), tostring(p[3]), tostring(p[4]), tostring(p[5]) }, " ") end
            local ok, err = pcall(b.scripts.OnDragStop, b)
            check(ok, "the drop in combat does not throw: " .. tostring(err))
            eq(f.moving == true, false, "still not moving")
            local same = #f.points == #pts
            for i, p in ipairs(f.points) do
                same = same and pts[i] == table.concat({ tostring(p[1]), tostring(p[2]), tostring(p[3]), tostring(p[4]), tostring(p[5]) }, " ")
            end
            check(same, "the drop in combat changes no points")
            eq(#W.secureCalls, 0, "nothing protected touched in combat: " .. table.concat(W.secureCalls, ", "))
            W.combat = false
            fire("PLAYER_REGEN_ENABLED")
            eq(db().groupBuffsPos and db().groupBuffsPos[3], 500, "the position saved after combat")
            eq(point(f)[1], "CENTER", "anchored by its centre after combat")
            -- No move starts while greyed (before the lockdown) or in combat.
            fire("PLAYER_REGEN_DISABLED")
            b.scripts.OnDragStart(b, "RightButton")
            eq(f.moving == true, false, "no move while greyed")
            W.combat = true
            b.scripts.OnDragStart(b, "RightButton")
            eq(f.moving == true, false, "no move in combat")
            eq(#W.secureCalls, 0, "nothing protected touched (drag starts): " .. table.concat(W.secureCalls, ", "))
            W.combat = false; fire("PLAYER_REGEN_ENABLED")
        end
        groupDone()
    end

    do -- in combat the greyed box is click-through: only its button's mouse, and only out of lockdown
        -- The mock's T.enterCombat sets combat before the event (the
        -- lockdown already on); the client's normal order is the event
        -- first, then the lockdown: fired here with W.combat still false.
        T.implicitProtection = true
        groupWorld("PRIEST", FORT)
        names()
        party(2)
        slash("groupbuffs on"); advance(1.1)
        local f, b = ns.GroupBuffs.GetFrame(), button()
        check(b ~= nil, "the box has a button")
        if b then
            -- Every EnableMouse on the button or the box, and whether it
            -- came in combat (the lockdown on).
            local mouseCalls, inCombat = {}, {}
            for _, fr in ipairs({ { b, "button" }, { f, "box" } }) do
                local orig = fr[1].EnableMouse
                fr[1].EnableMouse = function(self, on)
                    mouseCalls[#mouseCalls + 1] = fr[2] .. "(" .. tostring(on) .. ")"
                    if W.combat then inCombat[#inCombat + 1] = fr[2] .. "(" .. tostring(on) .. ")" end
                    return orig(self, on)
                end
            end
            local function shape()
                local out = { f:IsShown() and "shown" or "hidden", tostring(f:GetWidth()), tostring(f:GetHeight()) }
                for _, p in ipairs(f.points) do
                    out[#out + 1] = table.concat({ tostring(p[1]), tostring(p[2]), tostring(p[3]), tostring(p[4]), tostring(p[5]) }, " ")
                end
                return table.concat(out, "; ")
            end
            eq(b:IsMouseEnabled(), true, "the button takes the mouse out of combat")

            -- 1. Normal order: PLAYER_REGEN_DISABLED before the lockdown.
            local before = shape()
            fire("PLAYER_REGEN_DISABLED")
            eq(b:IsMouseEnabled(), false, "normal order: the button lets clicks through")
            check(f:IsMouseEnabled() ~= true, "the box itself never takes the mouse")
            W.combat = true
            eq(f:IsShown(), true, "normal order: the box still shown")
            eq(shape(), before, "normal order: the box's size and points unchanged")
            greyed(f, true, "click-through")
            advance(5)
            eq(b:IsMouseEnabled(), false, "still click-through in combat")

            -- 3. PLAYER_REGEN_ENABLED: the mouse back; pointed at, the tint at HOVER.
            b.mouseOver = true
            W.combat = false; fire("PLAYER_REGEN_ENABLED")
            eq(b:IsMouseEnabled(), true, "leaving combat: the button takes the mouse again")
            eq(tint() and tint():GetAlpha(), 0.6, "leaving combat under the cursor: the hover tint")
            greyed(f, false, "leaving combat")
            b.mouseOver = false
            leave()
            eq(tint() and tint():GetAlpha(), 0, "the tint off on leaving")

            -- 4. A tooltip owned by the button is hidden at PLAYER_REGEN_DISABLED.
            advance(1.1)
            hover()
            eq(GameTooltip.owner, b, "the tooltip on the button")
            eq(GameTooltip:IsShown(), true, "the tooltip shown")
            fire("PLAYER_REGEN_DISABLED")
            eq(GameTooltip:IsShown(), false, "normal order: the button's tooltip hidden")
            check(GameTooltip.owner ~= b, "normal order: the tooltip no longer the button's")
            W.combat = true
            W.combat = false; fire("PLAYER_REGEN_ENABLED")
            b.mouseOver = false
            leave()
            -- Someone else's tooltip is left alone.
            local other = CreateFrame("Frame", nil, UIParent)
            GameTooltip:SetOwner(other, "ANCHOR_TOP"); GameTooltip:Show()
            fire("PLAYER_REGEN_DISABLED")
            eq(GameTooltip:IsShown(), true, "another frame's tooltip stays")
            eq(GameTooltip.owner, other, "and stays that frame's")
            GameTooltip:Hide()
            W.combat = true
            W.combat = false; fire("PLAYER_REGEN_ENABLED")
            eq(b:IsMouseEnabled(), true, "mouse back after the other tooltip's combat")

            -- 2. The lockdown already on at PLAYER_REGEN_DISABLED (T.enterCombat's order).
            advance(1.1)
            hover()
            eq(GameTooltip.owner, b, "the tooltip on the button again")
            before = shape()
            local secureBefore = #W.secureCalls
            local ok, err = pcall(T.enterCombat)
            check(ok, "lockdown already on: PLAYER_REGEN_DISABLED does not throw: " .. tostring(err))
            eq(#W.secureCalls, secureBefore, "lockdown already on: nothing protected touched: " .. table.concat(W.secureCalls, ", "))
            eq(b:IsMouseEnabled(), true, "lockdown already on: the button keeps the mouse")
            eq(GameTooltip:IsShown(), false, "lockdown already on: the button's tooltip hidden")
            check(GameTooltip.owner ~= b, "lockdown already on: the tooltip no longer the button's")
            greyed(f, true, "lockdown already on: the colours")
            eq(shape(), before, "lockdown already on: the box's size and points unchanged")
            hover()
            eq(tipLine(2), "Clicks are off in combat. The list is from before combat.",
                "lockdown already on: the combat note on pointing at it")
            eq(tipColor(2), rgb(ns.UI.WARN), "the combat note's colour")
            local n = #GameTooltip.lines
            -- In combat the footer drops the greyed and click-through
            -- sentence: here the button keeps the mouse, so it is not true.
            eq(tipLine(n), "Left-click: cast the next buff. Right-drag: move. Turn off with /larder groupbuffs off.",
                "lockdown already on: the footer in combat")
            eq(tipColor(n), rgb(ns.UI.MUTED), "lockdown already on: the footer's colour in combat")
            leave()
            T.leaveCombat()
            eq(b:IsMouseEnabled(), true, "after the lockdown-first combat: the mouse on")
            advance(1.1)

            -- 5. Turned off in combat, combat ends, turned on: the mouse on after Refresh.
            fire("PLAYER_REGEN_DISABLED"); W.combat = true
            eq(b:IsMouseEnabled(), false, "click-through before turning off")
            ns.GroupBuffs.SetEnabled(false)
            W.combat = false; fire("PLAYER_REGEN_ENABLED") -- (not registered while off)
            eq(f:IsShown(), false, "off: hidden after combat")
            ns.GroupBuffs.SetEnabled(true); advance(1.1)
            eq(f:IsShown(), true, "on again: shown")
            eq(b:IsMouseEnabled(), true, "turned on again after combat: the mouse on after Refresh")
            greyed(f, false, "turned on again after combat")

            -- 6. Hidden during combat: nothing missing any more, then dead.
            fire("PLAYER_REGEN_DISABLED"); W.combat = true
            eq(b:IsMouseEnabled(), false, "click-through (before nothing missing)")
            W.noFortitude = false
            for i = 1, 2 do W.auras["party" .. i] = { { name = "Power Word: Fortitude", spellId = 10938 } } end
            fire("UNIT_AURA", "player"); fire("GROUP_ROSTER_UPDATE"); advance(1.1)
            W.combat = false; fire("PLAYER_REGEN_ENABLED"); advance(1.1)
            eq(f:IsShown(), false, "nothing missing after combat: hidden")
            eq(b:IsMouseEnabled(), true, "nothing missing after combat: the mouse on, hidden")
            W.noFortitude = true
            for i = 1, 2 do W.auras["party" .. i] = {} end
            fire("UNIT_AURA", "player"); fire("GROUP_ROSTER_UPDATE"); advance(1.1)
            eq(f:IsShown(), true, "missing again: shown")
            fire("PLAYER_REGEN_DISABLED"); W.combat = true
            eq(b:IsMouseEnabled(), false, "click-through (before death)")
            W.player.dead = true
            fire("UNIT_AURA", "player"); advance(1.1)
            W.combat = false; fire("PLAYER_REGEN_ENABLED"); advance(1.1)
            eq(f:IsShown(), false, "dead after combat: hidden")
            eq(b:IsMouseEnabled(), true, "dead after combat: the mouse on, hidden")
            W.player.dead = false; fire("PLAYER_ALIVE"); advance(1.1)
            eq(f:IsShown(), true, "alive again: shown")
            eq(b:IsMouseEnabled(), true, "alive again: the mouse on")

            -- 7. No EnableMouse on the button or the box while the lockdown is on.
            eq(#inCombat, 0, "no EnableMouse in combat: " .. table.concat(inCombat, ", "))
            check(#mouseCalls > 0, "EnableMouse was called out of combat: " .. table.concat(mouseCalls, ", "))
            for _, c in ipairs(mouseCalls) do
                check(c:find("^button") ~= nil, "EnableMouse only on the button, never the box: " .. c)
            end
            eq(#W.secureCalls, 0, "nothing protected touched in combat: " .. table.concat(W.secureCalls, ", "))
        end
        T.implicitProtection = nil
        groupDone()
    end

    do -- a failed cast of the armed spell refreshes once; another spell's failure doesn't
        groupWorld("PRIEST", FORT)
        party(2)
        slash("groupbuffs on"); advance(1.1)
        local G = ns.GroupBuffs
        local refreshes = G.refreshes
        click()
        castResult("UNIT_SPELLCAST_FAILED", 10938); advance(1.1)
        eq(G.refreshes - refreshes, 1, "the armed spell's failure: one refresh")
        refreshes = G.refreshes
        click()
        castResult("UNIT_SPELLCAST_FAILED", 133); advance(1.1)
        eq(G.refreshes - refreshes, 0, "another spell's failure: no refresh")
        refreshes = G.refreshes
        for _ = 1, 3 do
            click()
            castResult("UNIT_SPELLCAST_FAILED", 10938)
            advance(0.2)
        end
        advance(1.1)
        eq(G.refreshes - refreshes, 1, "three failures within a second: one refresh")
        groupDone()
    end

    do -- the roster just changed: clicks arm nothing until the refresh has run
        groupWorld("PRIEST", FORT)
        names()
        party(2)
        slash("groupbuffs on"); advance(1.1)
        local b = button()
        fire("GROUP_ROSTER_UPDATE")
        if b then
            T.insecure(b.scripts.PreClick, b, "LeftButton", true)
            eq(b.attributes.spell, nil, "after a roster change PreClick sets no spell")
            eq(b.attributes.unit, nil, "after a roster change PreClick sets no unit")
            T.insecure(b.scripts.PostClick, b, "LeftButton", true)
            T.insecure(b.scripts.PreClick, b, "LeftButton", false)
            eq(b.attributes.spell, nil, "nor the up half")
            T.insecure(b.scripts.PostClick, b, "LeftButton", false)
        end
        eq((click()), nil, "a click right after a roster change casts nothing")
        -- The tooltip while the roster just changed.
        hover()
        eq(tipLine(2), "Next click: nothing. The group just changed.", "the tooltip says the group just changed")
        check(not tipHas("Member1") and not tipHas("Member2"), "the tooltip names nobody: " .. table.concat(GameTooltip.lines or {}, " | "))
        leave()
        advance(1.1)
        local spell, unit = click()
        eq(spell, 10938, "after the refresh a click arms again")
        eq(unit, "player", "on the player")
        hover()
        check(tipLine(2) ~= "Next click: nothing. The group just changed.", "the tooltip's usual line after the refresh")
        leave()
        -- A roster change in combat, then leaving combat: nothing until the refresh.
        W.combat = true; fire("PLAYER_REGEN_DISABLED")
        fire("GROUP_ROSTER_UPDATE")
        W.combat = false; fire("PLAYER_REGEN_ENABLED")
        eq((click()), nil, "a roster change in combat: no arming on leaving combat before the refresh")
        advance(1.1)
        eq((click()), 10938, "after the refresh that followed combat a click arms again")
        groupDone()
    end

    do -- the two halves of a click: the down half arms, the up half repeats it
        groupWorld("PRIEST", FORT)
        names()
        party(2)
        slash("groupbuffs on"); advance(1.1)
        local b, G = button(), ns.GroupBuffs
        if b then
            local nextCastFn, reads = G.NextCast, 0
            G.NextCast = function(...) reads = reads + 1 return nextCastFn(...) end
            local function pre(down) T.insecure(b.scripts.PreClick, b, "LeftButton", down) end
            local function post(down)
                T.insecure(b.scripts.PostClick, b, "LeftButton", down)
                eq(b.attributes.spell, nil, "PostClick (" .. (down and "down" or "up") .. ") clears the spell")
                eq(b.attributes.unit, nil, "PostClick (" .. (down and "down" or "up") .. ") clears the unit")
            end
            -- Down, the cast lands, then up.
            pre(true)
            eq(b.attributes.spell, 10938, "down: Fortitude armed")
            eq(b.attributes.unit, "player", "down: on the player")
            eq(reads, 1, "down: one NextCast")
            post(true)
            castResult("UNIT_SPELLCAST_SUCCEEDED", 10938)
            pre(false)
            eq(b.attributes.spell, 10938, "up: the same spell again")
            eq(b.attributes.unit, "player", "up: the same unit again, not the next member")
            eq(reads, 1, "up after a down: no NextCast")
            post(false)
            -- The up half left nothing pending: another success marks nobody.
            castResult("UNIT_SPELLCAST_SUCCEEDED", 10938)
            local spell, unit = click()
            eq(spell, 10938, "the next click: Fortitude")
            eq(unit, "party1", "party1 was not marked by the extra success")
            castResult("UNIT_SPELLCAST_SUCCEEDED", 10938) -- party1 done
            -- An up with no down before it: armed fresh.
            reads = 0
            pre(false)
            eq(b.attributes.spell, 10938, "an up alone: armed")
            eq(b.attributes.unit, "party2", "an up alone: the next member")
            eq(reads, 1, "an up alone: one NextCast")
            post(false)
            advance(3.1) -- the marks wear off
            -- Two downs in a row: the second arms fresh.
            reads = 0
            pre(true)
            eq(b.attributes.unit, "player", "the first down: the player")
            post(true)
            castResult("UNIT_SPELLCAST_SUCCEEDED", 10938) -- the player done
            pre(true)
            eq(b.attributes.unit, "party1", "the second down: armed fresh, party1")
            eq(reads, 2, "two downs: two NextCasts")
            post(true)
            pre(false)
            eq(b.attributes.unit, "party1", "the up after two downs: the second down's target")
            eq(reads, 2, "the up: no NextCast")
            post(false)
            -- In combat neither half sets anything, even after a down out of combat.
            advance(3.1)
            pre(true); post(true)
            reads = 0
            W.combat = true; fire("PLAYER_REGEN_DISABLED")
            pre(false)
            eq(b.attributes.spell, nil, "in combat the up half sets no spell")
            eq(b.attributes.unit, nil, "in combat the up half sets no unit")
            T.insecure(b.scripts.PostClick, b, "LeftButton", false)
            pre(true)
            eq(b.attributes.spell, nil, "in combat the down half sets no spell")
            eq(b.attributes.unit, nil, "in combat the down half sets no unit")
            T.insecure(b.scripts.PostClick, b, "LeftButton", true)
            eq(reads, 0, "in combat no NextCast")
            W.combat = false; fire("PLAYER_REGEN_ENABLED")
            G.NextCast = nextCastFn
        end
        -- A whole click with the action on the down half casts the same.
        advance(3.1)
        local spell, unit, armed = click(true)
        eq(spell, 10938, "a click cast on the down half: Fortitude")
        eq(unit, "player", "a click cast on the down half: on the player")
        eq(armed, nil, "nothing left armed")
        groupDone()
    end

    ---------------------------------------------------------------------------
    -- WoW Forever XP food whose use spell loads late (17222, 5527). Before
    -- the fix, a nil GetItemSpell with a known item name was cached as "no
    -- use effect" for the session, so Larder kept 4608 / 16971 after login.
    ---------------------------------------------------------------------------

    -- The in-game texts, word for word (double spaces included).
    local FOREVER = {
        [17222] = { 1248394, "Restores 1,673 health over 30 sec.  Must remain seated while eating. If you spend at least 10 sec eating, you will become well fed and gain 15 Stamina for 15 min. Additionally, experience gained from kills is increased by 5%." },
        [16971] = { 10256, "Restores 1,673 health over 30 sec.  Must remain seated while eating.  If you spend at least 10 seconds eating you will become well fed and gain 12 Stamina and Spirit for 15 min." },
        [5527] = { 1248386, "Restores 664 health over 24 sec.  Must remain seated while eating. If you spend at least 10 sec eating, you will become well fed and gain 5 Stamina for 15 min. Additionally, experience gained from kills is increased by 5%." },
        [4601] = { 1129, "Restores 1,673 health over 30 sec.  Must remain seated while eating." },
        [4608] = { 4608, "Restores 1,673 health over 30 sec.  Must remain seated while eating." }, -- Raw Black Truffle
    }
    local requests, computes -- RequestLoadItemDataByID calls per item; Core.Compute calls

    -- A level 46 Shadow priest, Well-Rested, not Well Fed, logging in with
    -- the five foods. `late` lists items whose use spell is not loaded yet;
    -- `noDesc` lists items whose spell is there but whose text is not;
    -- `setup`, if given, runs just before login.
    local function foreverLogin(late, noDesc, setup)
        start()
        W.player.level = 46; W.player.class = "PRIEST"
        W.player.spec = 3; W.specNames = { [3] = "Shadow" }
        W.noFortitude = true; W.wellRested = true
        W.bags[0] = {}
        for _, id in ipairs({ 17222, 16971, 5527, 4608, 4601 }) do
            local d = FOREVER[id]
            W.instant[id] = { 0, 5 }
            W.spells[id] = d[1]; W.descs[d[1]] = d[2]
            table.insert(W.bags[0], { itemID = id, stackCount = id == 4608 and 1 or 3 })
        end
        for _, id in ipairs(late or {}) do W.spells[id] = nil end
        for _, id in ipairs(noDesc or {}) do W.descs[FOREVER[id][1]] = nil end
        requests, computes = {}, 0
        C_Item.RequestLoadItemDataByID = function(id) requests[id] = (requests[id] or 0) + 1 end
        local compute = Core.Compute
        Core.Compute = function(...) computes = computes + 1; return compute(...) end
        if setup then setup() end
        fire("PLAYER_ENTERING_WORLD"); fire("UPDATE_MACROS"); advance(1)
    end
    local function loadSpell(id) W.spells[id] = FOREVER[id][1]; W.descs[FOREVER[id][1]] = FOREVER[id][2] end
    local function picks() return macro("Larder HP").body, macro("Larder Buff").body end
    local HP_TRUFFLE, HP_XP = "#showtooltip\n/use [nocombat] item:4608", "#showtooltip\n/use [nocombat] item:17222"
    local BUFF_16971, BUFF_XP = "#showtooltip\n/use [nocombat] item:16971", "#showtooltip\n/use [nocombat] item:17222"

    do -- all data loaded at login: the XP food is picked (the target state)
        foreverLogin()
        local h, b = picks()
        eq(h, HP_XP, "Forever: loaded XP food in the HP macro")
        eq(b, BUFF_XP, "Forever: loaded XP food in the Buff macro")
    end

    do -- spell nil at login: interim picks, then the XP food once it loads
        foreverLogin({ 17222, 5527 })
        local h, b = picks()
        eq(h, HP_TRUFFLE, "Forever late spell: HP macro uses plain food meanwhile")
        eq(b, BUFF_16971, "Forever late spell: Buff macro uses 16971 meanwhile")
        -- Before this test's own Classify, which requests item data itself.
        check((requests[17222] or 0) > 0, "Forever late spell: item data requested")
        eq(Core.Classify(17222), nil, "Forever late spell: nil spell with a known name is 'not loaded'")
        eq(Core.fallbackCache[17222], nil, "Forever late spell: nothing cached while waiting")
        advance(3)
        loadSpell(17222); loadSpell(5527)
        local before = computes
        fire("GET_ITEM_INFO_RECEIVED", 17222, true); advance(0.5)
        check(computes > before, "Forever late spell: GET_ITEM_INFO_RECEIVED rebuilds while waiting")
        h, b = picks()
        eq(h, HP_XP, "Forever late spell: HP macro picks 17222 once its spell loads")
        eq(b, BUFF_XP, "Forever late spell: Buff macro picks 17222 once its spell loads")
    end

    do -- retry stays on while a spell is missing: the 2-second timer rebuilds
        foreverLogin({ 17222, 5527 })
        -- Past the 5-second PLAYER_ENTERING_WORLD fallback (it also rebuilds),
        -- so only the retry timer can account for the next rebuild.
        advance(5)
        local before = computes
        advance(3)
        check(computes > before, "Forever late spell: the retry timer rebuilds without any event")
        loadSpell(17222); loadSpell(5527)
        advance(3)
        eq((picks()), HP_XP, "Forever late spell: picked up by the retry timer alone")
    end

    do -- spell never loads: EMPTY after 30 s, then quiet
        foreverLogin({ 17222, 5527 })
        -- 1 s after login: the first rebuild was at 0.5 s and the next timer
        -- is the retry at 2.6 s (the macro fallback at 5 s), so nothing but
        -- the event can rebuild in the next 0.5 s.
        local before = computes
        fire("GET_ITEM_INFO_RECEIVED", 17222, true); advance(0.5)
        check(computes > before, "Forever no spell: data events rebuild before the give-up")
        advance(24.5)
        eq(Core.fallbackCache[17222], nil, "Forever no spell: not given up before 30 s")
        advance(8.5) -- 34.5 s after login: the retry timer has run past the 30 s mark
        check(Core.fallbackCache[17222] == Core.EMPTY, "Forever no spell: cached EMPTY after the give-up")
        check(Core.Classify(17222) == Core.EMPTY, "Forever no spell: Classify answers EMPTY after the give-up")
        local h, b = picks()
        eq(h, HP_TRUFFLE, "Forever no spell: HP macro keeps plain food")
        eq(b, BUFF_16971, "Forever no spell: Buff macro keeps 16971")
        advance(5) -- let any timer armed by the last scan run out
        local c, r, r2, timers = computes, requests[17222] or 0, requests[5527] or 0, #W.timers
        for _ = 1, 20 do
            fire("GET_ITEM_INFO_RECEIVED", 17222, true)
            fire("GET_ITEM_INFO_RECEIVED", 5527, true)
        end
        advance(1)
        eq(computes, c, "Forever no spell: data events for a given-up item cause no rebuild")
        eq(#W.timers, timers, "Forever no spell: and no new timer")
        advance(60)
        eq(computes, c, "Forever no spell: no retry timer keeps running")
        fire("BAG_UPDATE_DELAYED"); advance(1)
        check(computes > c, "Forever no spell: a bag change still rebuilds")
        eq(requests[17222] or 0, r, "Forever no spell: given-up item data no longer requested")
        eq(requests[5527] or 0, r2, "Forever no spell: nor for the other given-up item")
    end

    do -- the spell arrives after the give-up: used without a /reload
        foreverLogin({ 17222, 5527 })
        advance(40)
        check(Core.fallbackCache[17222] == Core.EMPTY, "Forever spell after give-up: given up first")
        eq((picks()), HP_TRUFFLE, "Forever spell after give-up: plain food meanwhile")
        -- An event while the spell is still missing changes nothing.
        local c = computes
        fire("GET_ITEM_INFO_RECEIVED", 17222, true); advance(1)
        eq(computes, c, "Forever spell after give-up: event without a spell is ignored")
        check(Core.fallbackCache[17222] == Core.EMPTY, "Forever spell after give-up: still EMPTY")
        loadSpell(17222); loadSpell(5527)
        fire("GET_ITEM_INFO_RECEIVED", 17222, true); advance(1)
        check(computes > c, "Forever spell after give-up: event with the spell rebuilds")
        check(Core.Classify(17222) ~= Core.EMPTY and Core.Classify(17222).xpFood,
            "Forever spell after give-up: cached answer dropped, XP food recognised")
        local h, b = picks()
        eq(h, HP_XP, "Forever spell after give-up: HP macro picks 17222")
        eq(b, BUFF_XP, "Forever spell after give-up: Buff macro picks 17222")
    end

    do -- the description never loads: give-up, then SPELL_DATA_LOAD_RESULT
        foreverLogin(nil, { 17222, 5527 })
        local h, b = picks()
        eq(h, HP_TRUFFLE, "Forever late text: HP macro uses plain food meanwhile")
        eq(b, BUFF_16971, "Forever late text: Buff macro uses 16971 meanwhile")
        eq(Core.Classify(17222), nil, "Forever late text: not loaded before 30 s")
        advance(40)
        check(Core.fallbackCache[17222] == Core.EMPTY, "Forever late text: EMPTY after the give-up")
        local c = computes
        fire("SPELL_DATA_LOAD_RESULT", 1248394, true); advance(1)
        eq(computes, c, "Forever late text: load result with the text still missing is ignored")
        W.descs[1248394] = ""
        fire("SPELL_DATA_LOAD_RESULT", 1248394, true); advance(1)
        eq(computes, c, "Forever late text: load result with an empty text is ignored")
        check(Core.fallbackCache[17222] == Core.EMPTY, "Forever late text: still EMPTY")
        -- The text is there, but the client says the load failed: ignored.
        W.descs[1248394] = FOREVER[17222][2]
        fire("SPELL_DATA_LOAD_RESULT", 1248394, false); advance(1)
        eq(computes, c, "Forever late text: a failed load result is ignored")
        check(Core.fallbackCache[17222] == Core.EMPTY, "Forever late text: still EMPTY after a failed load result")
        fire("SPELL_DATA_LOAD_RESULT", 1248394, true); advance(1)
        check(computes > c, "Forever late text: load result with the text rebuilds")
        h, b = picks()
        eq(h, HP_XP, "Forever late text: HP macro picks 17222")
        eq(b, BUFF_XP, "Forever late text: Buff macro picks 17222")
    end

    do -- the description loads while still waiting: SPELL_DATA_LOAD_RESULT rebuilds
        foreverLogin(nil, { 17222, 5527 })
        -- 4 s after login: the rebuilds ran at 0.5 s and 3.1 s; the next
        -- retry (about 5.1 s) and the macro fallback (5 s) rebuild 0.5 s
        -- later, so nothing but the event can rebuild in the next 0.5 s.
        advance(3)
        eq(Core.fallbackCache[17222], nil, "Forever text while waiting: not given up yet")
        W.descs[1248394] = FOREVER[17222][2]
        local before = computes
        fire("SPELL_DATA_LOAD_RESULT", 1248394, true); advance(0.5)
        check(computes > before, "Forever text while waiting: SPELL_DATA_LOAD_RESULT rebuilds while waiting")
        eq((picks()), HP_XP, "Forever text while waiting: HP macro picks 17222")
    end

    do -- non-consumables and excluded items are still EMPTY at once
        foreverLogin()
        W.instant[900060] = { 2, 0 } -- a weapon, no use spell
        check(Core.Classify(900060) == Core.EMPTY, "a non-consumable is EMPTY at once")
        eq(Core.fallbackCache[900060], nil, "a non-consumable is not cached")
        W.instant[12190] = { 0, 1 } -- Dreamless Sleep Potion, in Data.exclude
        check(Core.Classify(12190) == Core.EMPTY, "an excluded item is EMPTY at once")
        eq(Core.fallbackCache[12190], nil, "an excluded item is not cached")
    end

    -- An item that waits, gives up and is not looked at again: no rebuild,
    -- no timer and no item request over `seconds`.
    local function quiet(seconds, ids, what)
        advance(5) -- let any timer armed by the last scan run out
        local c, timers, r = computes, #W.timers, {}
        for _, id in ipairs(ids) do r[id] = requests[id] or 0 end
        advance(seconds)
        eq(computes, c, what .. ": no rebuild")
        eq(#W.timers, timers, what .. ": no new timer")
        for _, id in ipairs(ids) do eq(requests[id] or 0, r[id], what .. ": item " .. id .. " no longer requested") end
    end

    do -- Data.lua potion and healthstone with no use spell, Buff macro on: never waited for
        foreverLogin()
        check(db().buffMacro, "Data.lua no spell: the Buff macro is on (the default)")
        -- Names known, no use spell (start() gives spells to food and drink only).
        table.insert(W.bags[0], { itemID = 13446, stackCount = 2 })
        table.insert(W.bags[0], { itemID = 19013, stackCount = 1 })
        fire("BAG_UPDATE_DELAYED"); advance(1)
        quiet(120, { 13446, 19013 }, "Data.lua no spell: not waited for")
        eq(requests[13446] or 0, 0, "Data.lua no spell: the potion's item data is never requested")
        eq(requests[19013] or 0, 0, "Data.lua no spell: nor the stone's")
        eq(Core.fallbackCache[13446], nil, "Data.lua no spell: the potion is never classified")
        eq(Core.fallbackCache[19013], nil, "Data.lua no spell: nor the stone")
        check(macro("Larder HP").body:find("/castsequence [combat] reset=combat item:19013, item:13446", 1, true) ~= nil,
            "Data.lua no spell: the HP macro still uses the stone and the potion from Data.lua")
    end

    do -- two foods with one use spell whose text never loads, then it does
        foreverLogin()
        for _, id in ipairs({ 900101, 900102 }) do
            W.instant[id] = { 0, 5 }
            W.spells[id] = 900900
            table.insert(W.bags[0], { itemID = id, stackCount = 2 })
        end
        W.descs[900900] = nil
        fire("BAG_UPDATE_DELAYED"); advance(1)
        advance(40)
        check(Core.fallbackCache[900101] == Core.EMPTY, "shared spell: the first food gave up")
        check(Core.fallbackCache[900102] == Core.EMPTY, "shared spell: the second food gave up")
        W.descs[900900] = "Restores 500 health over 30 sec. Must remain seated while eating."
        fire("SPELL_DATA_LOAD_RESULT", 900900, true); advance(1)
        for _, id in ipairs({ 900101, 900102 }) do
            local cats = Core.fallbackCache[id]
            check(cats ~= nil and cats ~= Core.EMPTY and cats.food == 500,
                "shared spell: item " .. id .. " classified again from the text")
        end
        local ranked = Core.Rank(Core.ScanBags(), {})
        local found = {}
        for _, e in ipairs(ranked.food or {}) do found[e.id] = e.amount end
        eq(found[900101], 500, "shared spell: the first food is usable")
        eq(found[900102], 500, "shared spell: the second food is usable")
    end

    do -- a given-up item's spell arrives without its text: no new 30-second window
        foreverLogin({ 17222, 5527 })
        advance(40)
        W.spells[17222] = 1248394; W.descs[1248394] = nil
        fire("GET_ITEM_INFO_RECEIVED", 17222, true); advance(1)
        check(Core.fallbackCache[17222] == Core.EMPTY, "no new window: EMPTY again straight away")
        local c, timers = computes, #W.timers
        advance(10)
        eq(computes, c, "no new window: no rebuild while the text is missing")
        eq(#W.timers, timers, "no new window: no retry timer")
        W.descs[1248394] = FOREVER[17222][2]
        fire("SPELL_DATA_LOAD_RESULT", 1248394, true); advance(1)
        eq((picks()), HP_XP, "no new window: the HP macro picks 17222 once the text loads")
    end

    do -- item A given up, item B still waiting: A's late spell still brings A back
        foreverLogin({ 17222 })
        advance(40)
        check(Core.fallbackCache[17222] == Core.EMPTY, "A given up, B waiting: A given up first")
        W.instant[900201] = { 0, 5 } -- a food whose use spell has not loaded
        table.insert(W.bags[0], { itemID = 900201, stackCount = 2 })
        fire("BAG_UPDATE_DELAYED"); advance(1)
        eq(Core.Classify(900201), nil, "A given up, B waiting: B is still waiting")
        eq(Core.fallbackCache[900201], nil, "A given up, B waiting: B not given up")
        loadSpell(17222)
        fire("GET_ITEM_INFO_RECEIVED", 17222, true); advance(1)
        check(Core.Classify(17222) ~= Core.EMPTY, "A given up, B waiting: A's given-up answer dropped")
        local h, b = picks()
        eq(h, HP_XP, "A given up, B waiting: the HP macro picks A")
        eq(b, BUFF_XP, "A given up, B waiting: the Buff macro picks A")
    end

    do -- a long cooldown retry does not push back the 2-second retry for a missing spell
        foreverLogin({ 17222, 5527 }, nil, function()
            -- A healthstone on cooldown before a potion: a cooldown retry 90 s out.
            table.insert(W.bags[0], { itemID = 19013, stackCount = 1 })
            table.insert(W.bags[0], { itemID = 13446, stackCount = 2 })
            W.cooldowns[19013] = { W.now - 30, 120 }
        end)
        local h, b = picks()
        check(h:find("/use [combat] item:13446", 1, true) ~= nil, "cooldown retry: the stone on cooldown is left out")
        eq(b, BUFF_16971, "cooldown retry: Buff macro uses 16971 meanwhile")
        -- Past the 5-second PLAYER_ENTERING_WORLD fallback, which also rebuilds.
        advance(5)
        loadSpell(17222); loadSpell(5527) -- no GET_ITEM_INFO_RECEIVED: only the retry timer can notice
        advance(3)
        h, b = picks()
        eq(b, BUFF_XP, "cooldown retry: Buff macro picks 17222 within seconds, not after the cooldown")
        check(h:find("/use [nocombat] item:17222", 1, true) ~= nil, "cooldown retry: HP macro picks 17222 within seconds")
        W.cooldowns = {}
    end

    do -- Data.lua food whose use spell is missing: held back, then Data.lua, then its text
        start()
        bag({ { 8957, 4 } })
        W.instant[8957] = { 0, 5 } -- food and drink, so its text is read
        W.spells[8957] = nil
        local function food()
            local ranked, retry = Core.Rank(Core.ScanBags(), {})
            local first = ranked.food and ranked.food[1]
            return first and first.id, first and first.amount, retry
        end
        local id, _, retry = food()
        eq(retry, true, "Data.lua food no spell: retry while waiting")
        eq(id, nil, "Data.lua food no spell: not used while waiting")
        W.now = W.now + 31
        local amount
        id, amount, retry = food()
        eq(retry, false, "Data.lua food no spell: no retry after the give-up")
        eq(id, 8957, "Data.lua food no spell: used after the give-up")
        eq(amount, 2148, "Data.lua food no spell: at its Data.lua amount")
        W.spells[8957] = 808957
        W.descs[808957] = "Restores 2500 health over 30 sec. Must remain seated while eating."
        fire("GET_ITEM_INFO_RECEIVED", 8957, true)
        id, amount, retry = food()
        eq(id, 8957, "Data.lua food late spell: still used")
        eq(amount, 2500, "Data.lua food late spell: classified again from its text")
        eq(retry, false, "Data.lua food late spell: no retry")
    end

    eq(#W.secureCalls, 0, "never touched macros in combat (last world)")
end

for _, build in ipairs(BUILDS) do suite(build) end
T.done("larder")
