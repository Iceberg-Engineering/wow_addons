-- Item counts, end to end: Fathom_Bags (the store, FathomInventoryDB) and
-- Fathom_Tooltip (the lines) loaded together, with Fathom.Inventory between
-- them (tooltip_counts.lua uses a fake source; inventory_bags.lua never
-- loads the tooltip). The same character name on two servers:
--   - WoW Forever (T.installForever()): full names, no realm names, the
--     server in the GUID: "Aria Surname" and "Aria Surname (Realm 4002)";
--   - the default client: "Aria" and "Aria-Firemaw".
-- Also: a hand-edited name with a line break or a colour code cannot fake a
-- tooltip line.
local T = dofile("tests/lib/wow.lua")

local function item(id, count)
    return { itemID = id, name = "Linen Cloth", quality = 1, stackCount = count, icon = 1000 + id, sellPrice = 0 }
end

local LINEN = 2589

local function boot(forever, chars)
    T.reset()
    if forever then
        T.installForever()
        T.world.player.surname = "Surname"
    end
    local tip = T.installGameTooltips()
    for _ = 1, 20 do tip:gameLine("x") end
    for i = 1, 20 do
        _G["GameTooltipTextLeft" .. i]:SetFont(STANDARD_TEXT_FONT, 12, "")
        _G["GameTooltipTextRight" .. i]:SetFont(STANDARD_TEXT_FONT, 12, "")
    end
    tip:ClearLines()
    rawset(RAID_CLASS_COLORS, "PRIEST", { r = 1, g = 1, b = 1, colorStr = "ffffffff" })
    _G.GameTooltip.SetItemByID = nil
    _G.MerchantFrame = T.newObject("Frame", "MerchantFrame", UIParent)
    T.gameBankFrame()
    _G.ContainerFrameCombinedBags = T.newObject("Frame", "ContainerFrameCombinedBags", UIParent)
    for i = 1, 13 do T.newObject("Frame", "ContainerFrame" .. i, UIParent) end
    for _, name in ipairs({ "OpenBackpack", "CloseBackpack", "OpenBag", "CloseBag", "OpenAllBags", "CloseAllBags",
        "ToggleAllBags", "ToggleBackpack", "ToggleBag" }) do
        _G[name] = function() end
    end
    T.world.player.name, T.world.player.class = "Aria", "PRIEST"
    if forever then
        T.world.player.realm = nil
    else
        T.world.player.realm = "Argent Dawn"
        _G.GetRealmName = function() return "Argent Dawn" end
        _G.GetNormalizedRealmName = function() return "ArgentDawn" end
    end
    T.world.faction = "Alliance"
    T.world.bags = {
        [0] = { size = 16, [1] = item(LINEN, 2) },
        [1] = { size = 0 }, [2] = { size = 0 }, [3] = { size = 0 }, [4] = { size = 0 },
    }
    T.world.money = 1
    T.world.sv.FathomInventoryDB = { version = 1, chars = chars }
    _G.Settings = {
        RegisterCanvasLayoutCategory = function(frame, name) return { frame = frame, name = name } end,
        RegisterAddOnCategory = function() end,
    }
    T.addon("Fathom_Options")
    T.addon("Fathom_Bags")
    T.addon("Fathom_Tooltip")
    local F = T.loadAddon("Fathom", { modulesOn = true })
    T.login()
    T.eq(F.Modules.state.Bags.status, "loaded", "Bags loaded")
    T.eq(F.Modules.state.Tooltip.status, "loaded", "Tooltip loaded")
    return F, tip
end

local function strip(s)
    return (tostring(s or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))
end

-- The count lines on an item tooltip as "left | right".
local function lines(tip)
    local calls = {}
    local addDouble = tip.AddDoubleLine
    rawset(tip, "AddDoubleLine", function(self, left, right, ...)
        calls[#calls + 1] = strip(left) .. " | " .. strip(right)
        return addDouble(self, left, right, ...)
    end)
    local addLine = tip.AddLine
    rawset(tip, "AddLine", function(self, text, ...)
        calls[#calls + 1] = strip(text)
        return addLine(self, text, ...)
    end)
    T.tipItem(LINEN, tip)
    rawset(tip, "AddDoubleLine", addDouble)
    rawset(tip, "AddLine", addLine)
    return calls
end

local function chr(name, realm, bags)
    return { name = name, realm = realm, class = "PRIEST", faction = "Alliance", money = 5, updated = time(),
        bags = { [LINEN] = bags } }
end

local function same(got, want, msg)
    local ok = #got == #want
    for i = 1, #want do ok = ok and got[i] == want[i] end
    T.check(ok, msg .. ": expected\n  " .. table.concat(want, "\n  ") .. "\ngot\n  " .. table.concat(got, "\n  "))
end

-- WoW Forever: the same full name on server 4001 (you) and 4002.
do
    local F, tip = boot(true, {
        ["Player-4002-Aria"] = { name = "Aria Surname", class = "PRIEST", faction = "Alliance", money = 5, updated = time(),
            bags = { [LINEN] = 3 } },
    })
    T.eq(_G.FathomInventoryDB.chars[F.AddonCharacter()].name, "Aria Surname", "(you are stored, by your GUID)")
    same(lines(tip), {
        "Aria Surname | 2",
        "Aria Surname (Realm 4002) | 3",
        "Total | 5",
    }, "Forever: one name on two servers")
end

-- The default client: the same name on two realms.
do
    local _, tip = boot(false, {
        ["Player-3-Aria"] = chr("Aria", "Firemaw", 3),
        ["Player-4-Aria"] = chr("Aria", "ArgentDawn", 4),
    })
    -- (the entry for Player-4-Aria is on your realm; yours is stored at login)
    same(lines(tip), {
        "Aria | 2",
        "Aria | 4",
        "Aria-Firemaw | 3",
        "Total | 9",
    }, "default client: one name on two realms")
end

-- A hand-edited name cannot fake a line, on Forever.
do
    local _, tip = boot(true, {
        ["Player-4002-Evil"] = { name = "Bob\nTotal | 999", class = "PRIEST", faction = "Alliance", money = 5, updated = time(),
            bags = { [LINEN] = 3 } },
        ["Player-4003-Pipe"] = { name = "Pip|cffff0000e", class = "PRIEST", faction = "Alliance", money = 5, updated = time(),
            bags = { [LINEN] = 1 } },
    })
    local got = lines(tip)
    for _, l in ipairs(got) do
        T.check(not l:find("\n", 1, true) and not l:find("|c", 1, true), "no line break or colour code in a line: " .. l)
    end
    T.eq(got[#got], "Total | 6", "the real total is last")
end

T.done("counts_e2e")
