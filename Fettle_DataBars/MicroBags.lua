-- Fettle_DataBars: the micro menu bar and the bag bar (roadmap 4.4), each
-- the game's own buttons in a bar of Fettle's (Buttons.lua), moved in Edit
-- Mode. Which buttons, in which order, and how the game borrows them, for
-- 12.x (mainline, WoW Forever) and older classic-style clients; only what
-- exists is touched.
--
-- 12.x (Blizzard_MicroMenu, MicroMenuContainer.lua): MicroMenu (a
-- GridLayoutFrame in MicroMenuContainer) adds each micro button whose game
-- rule allows it at load (InitializeButtons: SetParent(MicroMenu) and a
-- layoutIndex). The vehicle bar (OverrideActionBar:UpdateMicroButtons) and
-- the pet battle frame (its MicroButtonFrame's OnShow) borrow the whole
-- menu with MicroMenu:OverrideMicroMenuPosition(parent, ...), which calls
-- MicroMenu:SetParent(parent) and then lays the menu out; the vehicle bar
-- gives it back with MicroMenu:ResetMicroMenuPosition(), which calls
-- MicroMenu:SetParent(MicroMenuContainer). There is no MICRO_BUTTONS,
-- UpdateMicroButtonsParent or MoveMicroButtons there.
--
-- Older clients move each button with UpdateMicroButtonsParent(parent) and
-- MoveMicroButtons(...) and put them back with ResetMicroMenuPosition();
-- the per-button SetParent hooks (Buttons.lua) follow those.

local _, ns = ...
local host = ns.host
local L = ns.L

-- The micro buttons on a client without a MicroMenu that lays them out,
-- in the game's order (a client has one of each pair). LegacyMicroButton:
-- where a client has one.
ns.MICRO_NAMES = {
    "CharacterMicroButton", "ProfessionMicroButton", "PlayerSpellsMicroButton", "SpellbookMicroButton",
    "TalentMicroButton", "AchievementMicroButton", "QuestLogMicroButton", "HousingMicroButton",
    "GuildMicroButton", "SocialsMicroButton", "LFDMicroButton", "LFGMicroButton", "PVPMicroButton",
    "CollectionsMicroButton", "EJMicroButton", "WorldMapMicroButton", "LegacyMicroButton", "HelpMicroButton",
    "StoreMicroButton", "MainMenuMicroButton",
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

local microList, bagList = {}, {}
local menuButtons, menuKnown = {}, {} -- 12.x: buttons met in MicroMenu, in layoutIndex order

local function byLayoutIndex(a, b)
    return (ns.number(a.layoutIndex) or 0) < (ns.number(b.layoutIndex) or 0)
end

-- 12.x: MicroMenu lays its buttons out (a GridLayoutFrame).
local function gridMenu()
    local m = _G.MicroMenu
    return type(m) == "table" and type(m.OverrideMicroMenuPosition) == "function" and type(m.GetChildren) == "function"
        and m or nil
end
ns.GridMenu = gridMenu

-- The game's micro buttons.
--   12.x: the buttons the game put in MicroMenu: its children with a
--   layoutIndex, in that order, remembered once met (they leave MicroMenu
--   for Fettle's bar). A button a game rule kept out (WoW Forever: the
--   shop, housing, achievements and others) was never put there and is
--   never touched.
--   Older clients: the game's MICRO_BUTTONS list, else the names above;
--   a button with no parent is left out (Buttons.lua never takes one).
function ns.MicroButtons()
    local menu = gridMenu()
    if menu then
        local added = false
        for _, c in ipairs({ menu:GetChildren() }) do
            if isButton(c) and not menuKnown[c] and ns.number(c.layoutIndex) then
                menuKnown[c] = true
                menuButtons[#menuButtons + 1] = c
                added = true
            end
        end
        if added then table.sort(menuButtons, byLayoutIndex) end
        return menuButtons
    end
    local names = type(_G.MICRO_BUTTONS) == "table" and _G.MICRO_BUTTONS or ns.MICRO_NAMES
    return resolve(names, microList)
end

-- True when the game has switched its bag bar off (a game rule: BagsBar
-- hides itself at load, WoW Forever may).
function ns.BagsUIDisabled()
    local rules, enum = _G.C_GameRules, _G.Enum and _G.Enum.GameRule
    local rule = enum and enum.BagsUIDisabled
    if not (rules and rule ~= nil) then return false end
    local v = ns.call(rules.IsGameRuleActive, rule)
    return ns.readable(v) and v == true
end

-- The game's bag buttons (none while the game's bag bar is switched off).
function ns.BagButtons()
    if ns.BagsUIDisabled() then
        for i = #bagList, 1, -1 do bagList[i] = nil end
        return bagList
    end
    return resolve(ns.BAG_NAMES, bagList)
end

local function microHome()
    return _G.MicroMenu or _G.MainMenuBarArtFrame or UIParent
end
local function bagHome()
    return _G.BagsBar or _G.MainMenuBarArtFrame or UIParent
end

-- The game's own bars in Edit Mode (live source, 12.x).
--   BagsBar (Blizzard_MainMenuBarBagButtons, MainMenuBarBagButtons.xml,
--   BagsBar.lua) is the "Bags" Edit Mode system. BagsBarMixin:Layout
--   sizes it from the bag buttons' widths wherever they are, so with them
--   in Fettle's bar it stays full size, empty, above the micro menu: a
--   second "Bags" box in Edit Mode. So while the choice isn't the game's
--   and Edit Mode is open (the core's EDIT_MODE; Edit Mode can't open in
--   combat), it is held (Hide.lua: under a hidden frame of Fettle's),
--   after its buttons have left it; it is released when Edit Mode closes
--   (after combat, if it closes in one). Only then, because the game
--   parents more than its buttons to it: the housing tutorial's micro
--   button help tip (Blizzard_HousingTutorialsMisc.lua) and BagsGlowFrame
--   (Blizzard_CovenantSanctumUpgrades.lua) would be hidden with it. While
--   held: it isn't a managed frame (Edit Mode moves it with SetPoint
--   only, never SetParent), the game only reads its orientation fields,
--   and its OnHide (EditModeSystemMixin.OnSystemHide) only clears an Edit
--   Mode selection, through the game's secure delegate.
--   ContainerFrame_SetFullScreenFrame (ContainerFrame.lua) reparents it:
--   the hider's guard notes that and hides it again.
--   MicroMenuContainer is the "Micro Menu" system, and is not held: the
--   queue status eye (QueueStatusButton, QueueStatusFrame.xml) is its
--   child and must stay, and MicroMenu stays in it for the vehicle bar
--   and pet battle frame to borrow. Its Layout sizes it from MicroMenu and
--   the eye, counted even while hidden (about 61 x 45 once the game lays
--   the empty menu out again; until then it keeps its old size), and it
--   stays at the game's default spot, the corner Fettle's micro bar
--   starts in.
local function bagBox() return _G.BagsBar end
-- Edit Mode may already be open when this loads on demand.
local editing = Fettle.EditMode and Fettle.EditMode.IsActive and Fettle.EditMode.IsActive() == true or false
local function inEditMode() return editing end

-- The same for the micro menu (Linus, 2026-11-24): WoW Forever's MicroMenu
-- (Camelot MainMenuBarMicroMenu.xml) has a border (BorderArt) and a
-- background (BackgroundArt). MicroMenu stays shown in its container (see
-- above), so with its buttons away it would be an empty box. Drawn again
-- while the vehicle bar or pet battle frame borrows the menu with its
-- buttons. SetAlpha on the two textures only.
local function microArt(away)
    local m = _G.MicroMenu
    if type(m) ~= "table" then return end
    local a = away and 0 or 1
    for _, key in ipairs({ "BorderArt", "BackgroundArt" }) do
        local t = rawget(m, key)
        if type(t) == "table" and type(t.SetAlpha) == "function" then t:SetAlpha(a) end
    end
end
local micro = ns.NewButtonBar("micro", ns.MicroButtons, microHome, { petBattle = "empty", art = microArt })
-- The game's bag bar's own art, left behind when its buttons leave it
-- (Linus, 2026-11-24, /fstack: BagsBar.BorderArt): WoW Forever's bag bar
-- (Camelot MainMenuBarBagButtons.xml) has a border (BorderArt) and
-- dividers between the bags (Shared BagsBar.lua, UpdateDividers: frames
-- from two pools, children of BagsBar anchored to the bag buttons wherever
-- they are, made again on every layout). They are made see-through while
-- the buttons are away (the whole bar can't be held then: the game parents
-- more than its buttons to it). SetAlpha only, on art and plain frames;
-- after every UpdateDividers (a secure post-hook) again.
local artAway = false
local function dividersAlpha(box, a)
    for _, key in ipairs({ "HorizontalDividersPool", "VerticalDividersPool" }) do
        local pool = rawget(box, key)
        if type(pool) == "table" and type(pool.EnumerateActive) == "function" then
            for d in pool:EnumerateActive() do
                if type(d) == "table" and type(d.SetAlpha) == "function" then d:SetAlpha(a) end
            end
        end
    end
end
local artHooked = false
local function boxArt(box, away)
    artAway = away
    local a = away and 0 or 1
    local border = rawget(box, "BorderArt")
    if type(border) == "table" and type(border.SetAlpha) == "function" then border:SetAlpha(a) end
    dividersAlpha(box, a)
    if not artHooked and type(box.UpdateDividers) == "function" then
        artHooked = true
        -- Every time, either way: a pooled divider keeps the alpha it had
        -- when it went back (the pool's resetter hides it and clears its
        -- anchors only).
        hooksecurefunc(box, "UpdateDividers", function(self)
            local ok, err = pcall(dividersAlpha, self, artAway and 0 or 1)
            if not ok then geterrorhandler()(err) end
        end)
    end
end
local bags = ns.NewButtonBar("bags", ns.BagButtons, bagHome, { box = bagBox, boxWhen = inEditMode, boxArt = boxArt })
ns.microBar, ns.bagBar = micro, bags
-- Edit Mode opening or closing: one pass holds or releases BagsBar.
host:On("EDIT_MODE", function(_, on)
    editing = on == true
    bags:Request()
end)

local menu = gridMenu()
if menu then
    -- 12.x. MicroMenu:SetParent runs inside OverrideMicroMenuPosition just
    -- before the game lays the menu out, so lending the buttons back into
    -- MicroMenu there gets them laid out by the game's own code (Fettle
    -- never calls the game's layout: from addon code it would write the
    -- menu's layout fields tainted). Out of combat only; in combat they
    -- stay in Fettle's bar. Back in MicroMenuContainer: take them back.
    hooksecurefunc(menu, "SetParent", function(_, parent)
        if parent == _G.MicroMenuContainer then
            micro:Reclaim()
        elseif ns.ButtonBar.Borrower(parent) then
            micro:Lend(menu)
        end
    end)
end
-- Older clients move each button (UpdateMicroButtonsParent,
-- MoveMicroButtons, ResetMicroMenuPosition): the per-button hooks follow.
micro:HookBorrowers()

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
    L["{name}'s: the game's own micro menu buttons, moved into a bar you place in Edit Mode. The game's: left where the game puts them. Hidden: not shown. In a vehicle or a pet battle the game's own bar shows them, unless you got in during combat: then they stay in {name}'s bar."])
local BAGS = which("bags", L["Bag bar shown"], L["bag bar"],
    L["{name}'s: the game's own backpack and bag buttons, moved into a bar you place in Edit Mode. The game's: left where the game puts them. Hidden: not shown."])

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

-- The sliders' ranges are ns.LIMITS (Setup.lua).
local function layout(key)
    return {
        { type = "slider", label = L["Buttons per row"], key = key .. ".perRow", step = 1,
            tip = L["How many buttons sit side by side. One makes a column."] },
        { type = "slider", label = L["Size"], key = key .. ".scale", step = 5, format = "%d%%" },
        { type = "slider", label = L["Spacing"], key = key .. ".spacing", step = 1 },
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
    -- The layout changes only Fettle's bar: greyed out, saying so, with
    -- the game's buttons or hidden (Which.Needs).
    for _, e in ipairs(Which.Needs(MICRO, layout("micro"))) do out[#out + 1] = e end
    out[#out + 1] = { type = "tab", text = L["Bag bar"] }
    out[#out + 1] = Which.Entry(BAGS)
    for _, e in ipairs(Which.Needs(BAGS, layout("bags"))) do out[#out + 1] = e end
    return out
end
