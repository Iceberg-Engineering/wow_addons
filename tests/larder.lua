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
        -- The box fits its text (Linus, 2026-11-25: a wider font ran past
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
        fire("PLAYER_ENTERING_WORLD"); fire("UPDATE_MACROS"); advance(2)
    end
    local function groupDone()
        _G.C_SpellBook, _G.GetShapeshiftForm, _G.UnitIsVisible = nil, nil, nil
        C_Spell.GetSpellTexture = nil
    end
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
        advance(1)
        check(has("Power Word: Fortitude (1 missing)"), "a party member without Fortitude")
        -- The box fits its rows (Linus, 2026-11-25): as wide as the widest
        -- line, never narrower than before.
        do
            local g = ns.GroupBuffs.GetFrame()
            local row = g.rows[1]
            check(g:GetWidth() >= 9 + 16 + 6 + row.text:GetStringWidth() + 12, "the group box holds its line")
            check(g:GetWidth() >= 230, "never narrower than before")
            check(g:GetWidth() > 230, "a line longer than the old width widens it (it used to wrap or run over)")
            g.scripts.OnDragStop(g)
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
        f.scripts.OnEnter(f)
        check(GameTooltip:Text():find("Arcane Intellect: Member4", 1, true), "the tooltip names who misses it")
        f.scripts.OnLeave(f)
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
        f.scripts.OnDragStop(f)
        eq(db().groupBuffsPos[3], 300, "its own position saved")
        W.extraBuff = nil
        groupDone()
    end

    do -- combat: nothing read, the box hidden, checked again after
        groupWorld("PRIEST", { 1243 })
        party(2)
        slash("groupbuffs on"); advance(1.1)
        local f = ns.GroupBuffs.GetFrame()
        eq(f:IsShown(), true, "shown out of combat")
        W.combat = true
        fire("PLAYER_REGEN_DISABLED")
        eq(f:IsShown(), false, "hidden in combat")
        W.auraReads = 0
        for _ = 1, 5 do fire("GROUP_ROSTER_UPDATE"); fire("UNIT_AURA", "player"); fire("READY_CHECK") end
        advance(5)
        ns.GroupBuffs.Refresh()
        eq(W.auraReads, 0, "no aura read in combat")
        eq(f:IsShown(), false, "still hidden in combat")
        W.combat = false
        fire("PLAYER_REGEN_ENABLED"); advance(1.1)
        eq(f:IsShown(), true, "back after combat")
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

    eq(#W.secureCalls, 0, "never touched macros in combat (last world)")
end

for _, build in ipairs(BUILDS) do suite(build) end
T.done("larder")
