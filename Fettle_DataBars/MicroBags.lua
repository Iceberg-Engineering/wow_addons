-- Fettle_DataBars: the micro menu bar and the bag bar (roadmap 4.4), each
-- the game's own buttons in a bar of Fettle's (Buttons.lua), moved in Edit
-- Mode. Which buttons, in which order, by every name modern and
-- classic-style clients use; only those that exist are touched.

local _, ns = ...
local host = ns.host
local L = ns.L

-- The micro buttons when the client has no MICRO_BUTTONS list, in the
-- game's order (modern names first; a client has one of each pair).
ns.MICRO_NAMES = {
    "CharacterMicroButton", "ProfessionMicroButton", "PlayerSpellsMicroButton", "SpellbookMicroButton",
    "TalentMicroButton", "AchievementMicroButton", "QuestLogMicroButton", "HousingMicroButton",
    "GuildMicroButton", "SocialsMicroButton", "LFDMicroButton", "LFGMicroButton", "PVPMicroButton",
    "CollectionsMicroButton", "EJMicroButton", "WorldMapMicroButton", "StoreMicroButton",
    "MainMenuMicroButton", "HelpMicroButton",
}

-- The bag bar left to right, as the game shows it: the key ring (older
-- clients), the reagent bag, bags 4 to 1, the fold arrow, the backpack.
ns.BAG_NAMES = {
    "KeyRingButton", "CharacterReagentBag0Slot", "CharacterBag3Slot", "CharacterBag2Slot",
    "CharacterBag1Slot", "CharacterBag0Slot", "BagBarExpandToggle", "MainMenuBarBackpackButton",
}

local function isButton(f)
    return type(f) == "table" and type(f.SetParent) == "function" and type(f.GetParent) == "function"
end

-- Names (or frames) to frames, each once, skipping what this client lacks.
local function resolve(names, out)
    local seen = {}
    for i = #out, 1, -1 do out[i] = nil end
    for _, n in ipairs(names) do
        local f = type(n) == "string" and _G[n] or n
        if isButton(f) and not seen[f] then
            seen[f] = true
            out[#out + 1] = f
        end
    end
    return out
end

local function children(frame, out)
    if not (type(frame) == "table" and type(frame.GetChildren) == "function") then return out end
    for _, c in ipairs({ frame:GetChildren() }) do
        if isButton(c) then out[#out + 1] = c end
    end
    return out
end

local microList, bagList = {}, {}

-- The game's micro buttons: its MICRO_BUTTONS list when it has one, else
-- the names above, else MicroMenu's children.
function ns.MicroButtons()
    local names = type(_G.MICRO_BUTTONS) == "table" and _G.MICRO_BUTTONS or ns.MICRO_NAMES
    resolve(names, microList)
    if #microList == 0 then children(_G.MicroMenu, microList) end
    return microList
end

-- The game's bag buttons: the names above, else BagsBar's children.
function ns.BagButtons()
    resolve(ns.BAG_NAMES, bagList)
    if #bagList == 0 then children(_G.BagsBar, bagList) end
    return bagList
end

local function microHome()
    return _G.MicroMenu or _G.MainMenuBarArtFrame or UIParent
end
local function bagHome()
    return _G.BagsBar or _G.MainMenuBarArtFrame or UIParent
end

local micro = ns.NewButtonBar("micro", ns.MicroButtons, microHome)
local bags = ns.NewButtonBar("bags", ns.BagButtons, bagHome)
ns.microBar, ns.bagBar = micro, bags

-- The game's calls that move or lay out the micro buttons: putting them in
-- its vehicle or pet battle bar (UpdateMicroButtonsParent, then
-- MoveMicroButtons) and back home (ResetMicroMenuPosition, or
-- ActionBarController_ResetToDefault as the vehicle bar goes), and its own
-- layout (MicroMenu:Layout). Each only where the client has it.
micro:HookGame({
    { nil, "UpdateMicroButtonsParent" },
    { nil, "MoveMicroButtons" },
    { nil, "ResetMicroMenuPosition", reclaim = true },
    { nil, "ActionBarController_ResetToDefault", reclaim = true },
    { _G.MicroMenu, "Layout" },
    { _G.MicroMenu, "ResetMicroMenuPosition", reclaim = true },
})
bags:HookGame({
    { _G.BagsBar, "Layout" },
})

-- Where the bars go: the bottom right corner, where the game keeps them,
-- the bag bar over the micro menu. None of the wizard's layouts uses that
-- corner, so each layout keeps them there.
local CORNER = { micro = { "BOTTOMRIGHT", -4, 4 }, bags = { "BOTTOMRIGHT", -4, 46 } }
ns.PRESETS = ns.PRESETS or {}
ns.PRESETS.micro = { Healer = CORNER.micro, Tank = CORNER.micro }
ns.PRESETS.bags = { Healer = CORNER.bags, Tank = CORNER.bags }
host:AddMovable(micro.frame, "micro", { label = L["Micro menu"], point = CORNER.micro[1], x = CORNER.micro[2],
    y = CORNER.micro[3], presets = ns.PRESETS.micro })
host:AddMovable(bags.frame, "bags", { label = L["Bag bar"], point = CORNER.bags[1], x = CORNER.bags[2],
    y = CORNER.bags[3], presets = ns.PRESETS.bags })

function ns.ApplyButtons(db)
    micro:Apply(db.micro)
    bags:Apply(db.bags)
end

---------------------------------------------------------------------------
-- Settings: one tab each
---------------------------------------------------------------------------

local Which = Fettle.Which

local function which(key, label, noun, tip)
    return {
        label = label, host = host, noun = noun, tip = tip, noBoth = true,
        settings = function() return host:GetDB()[key] end,
        apply = function() ns.Apply() end,
        -- Fettle gives the game's buttons back without a reload.
        wasHidden = function() return false end,
    }
end
local MICRO = which("micro", L["Micro menu shown"], L["micro menu"],
    L["Fettle's: the game's own micro menu buttons, moved into a bar you place in Edit Mode. The game's: left where the game puts them. Hidden: not shown. In a vehicle or a pet battle the game's own bar shows them, as it always does."])
local BAGS = which("bags", L["Bag bar shown"], L["bag bar"],
    L["Fettle's: the game's own backpack and bag buttons, moved into a bar you place in Edit Mode. The game's: left where the game puts them. Hidden: not shown."])

function ns.MicroWhich()
    local s = host:GetDB().micro
    if s.enabled then return "fettle" end
    return s.hideGame and "none" or "game"
end
function ns.SetMicroWhich(v) Which.Change(MICRO, v) end
function ns.BagsWhich()
    local s = host:GetDB().bags
    if s.enabled then return "fettle" end
    return s.hideGame and "none" or "game"
end
function ns.SetBagsWhich(v) Which.Change(BAGS, v) end

local function layout(key, most)
    return {
        { type = "slider", label = L["Buttons per row"], key = key .. ".perRow", min = 1, max = most, step = 1,
            tip = L["How many buttons sit side by side. One makes a column."] },
        { type = "slider", label = L["Size"], key = key .. ".scale", min = 50, max = 200, step = 5, format = "%d%%" },
        { type = "slider", label = L["Spacing"], key = key .. ".spacing", min = 0, max = 12, step = 1 },
        { type = "toggle", label = L["Fade until you point at it"], key = key .. ".fade",
            tip = L["The bar stays faint until the mouse is over one of its buttons."] },
    }
end

-- The page's entries for the two tabs (DataBars.lua adds them).
function ns.ButtonOptions()
    local out = {
        { type = "tab", text = L["Micro menu"] },
        Which.Entry(MICRO),
    }
    for _, e in ipairs(layout("micro", 14)) do out[#out + 1] = e end
    out[#out + 1] = { type = "tab", text = L["Bag bar"] }
    out[#out + 1] = Which.Entry(BAGS)
    for _, e in ipairs(layout("bags", 8)) do out[#out + 1] = e end
    return out
end
