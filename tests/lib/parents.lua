-- What the game's own code calls on the parent of each frame Fathom hides
-- (Fathom/Hide.lua: Hold, Kill, Veil), read from the source: Gethe/
-- wow-ui-source, branches forever (WoW Forever, 12.x) and live. Paths are
-- for forever unless said; on live the status bars are in
-- Blizzard_ActionBar instead of Blizzard_StatusTrackingBar.
--
-- Fathom's hidden frames are plain frames (CreateFrame("Frame"), no
-- template): they have the client's widget methods and none of the
-- game's mixins. So a frame whose code calls a mixin's method on
-- GetParent() must never be moved under one: the game's code then fails
-- with "attempt to call a nil value" (the owner's two errors: the status
-- bar containers' CheckForLayoutChange, the mail icon's Layout).
--
-- Each entry:
--   path   the frame, as a global name or a path from one
--   calls  methods its code (or its children's, through it) calls on its
--          parent whenever it runs, shown or not
--   shown  methods it calls on its parent only from OnShow or OnHide,
--          which the client never runs under a hidden parent (it is never
--          visible there)
--   src    where, in the source
-- A frame with nothing listed only reads fields of its parent or calls
-- widget methods every frame has (GetHeight, GetFrameLevel), or never
-- reaches its parent at all.
--
-- T.checkHeldParents(label) walks every frame every hider holds, veils or
-- has killed (the mock records each hider the core makes) and checks:
-- the frame is in this list (so a new hide gets audited here first), and
-- each method listed still resolves on the parent it has now. In the mock
-- a game frame stands for the game's parent, mixins and all; a plain frame
-- (Fathom's hidden frames) has only widget methods (tests/lib/wow.lua).

local ENTRIES = {
    -- Fathom_DataBars (Hide.lua: the topmost listed frame only)
    { path = "StatusTrackingBarManager", src = "Blizzard_StatusTrackingBar/Shared/StatusTrackingManager.lua: StatusTrackingManagerMixin never calls GetParent" },
    { path = "MainStatusTrackingBarContainer", calls = { "CheckForLayoutChange" },
        src = "StatusTrackingManager.lua:222-228, GetStatusTrackingManager is self:GetParent(); UpdateShownState calls CheckForLayoutChange on it (OnEditModeEnter, FadeIn, RefreshStatusTrackingBar2)" },
    { path = "SecondaryStatusTrackingBarContainer", calls = { "CheckForLayoutChange" }, src = "as the main container" },
    { path = "MainMenuExpBar", src = "classic-style clients only; not on 12.x" },
    { path = "ReputationWatchBar", src = "classic-style clients only; not on 12.x" },
    { path = "MainMenuBarMaxLevelBar", src = "classic-style clients only; not on 12.x" },
    { path = "BagsBar", src = "Blizzard_MainMenuBarBagButtons/Shared/BagsBar.lua: no GetParent (bag buttons re-anchored by name)" },

    -- Fathom_Minimap (Setup.lua PIECES)
    { path = "MinimapCluster", src = "Blizzard_Minimap/Mainline/Minimap.lua: MinimapClusterMixin never calls GetParent" },
    { path = "MinimapCluster.BorderTop", src = "Minimap.xml: a plain frame with no script" },
    { path = "MinimapCluster.MinimapContainer.PlayerCoords",
        src = "Minimap.xml:287-300 (live :397-410), Minimap.lua:1420-1457 (live :1296-1333) MinimapPlayerCoordsMixin: cvar callbacks and an OnUpdate on its own CoordText, no GetParent" },
    { path = "MinimapCluster.ZoneTextButton", src = "MinimapZoneTextButton.xml, Minimap.lua: no GetParent" },
    { path = "MinimapCluster.InstanceDifficulty", src = "Blizzard_FrameXML/InstanceDifficulty.lua: no GetParent" },
    { path = "MinimapCluster.Tracking", src = "Minimap.xml, MinimapTrackingButton.xml: no GetParent" },
    { path = "MinimapCluster.IndicatorFrame.MailFrame", calls = { "Layout" },
        src = "Minimap.lua:509-521 (live :484-496), MiniMapMailFrameMixin:OnEvent(UPDATE_PENDING_MAIL): self:GetParent():Layout()" },
    { path = "Minimap.ZoomIn", src = "Minimap.lua MinimapZoomInButtonMixin: Minimap by name" },
    { path = "Minimap.ZoomOut", src = "Minimap.lua MinimapZoomOutButtonMixin: Minimap by name" },
    { path = "GameTimeFrame", src = "Blizzard_Minimap/Mainline/GameTime.lua: no GetParent" },
    { path = "TimeManagerClockButton", src = "Blizzard_TimeManager/Mainline: no GetParent" },
    { path = "AddonCompartmentFrame", src = "Blizzard_Minimap/Mainline/AddonCompartment.lua: no GetParent" },
    { path = "ExpansionLandingPageMinimapButton", src = "Minimap.xml:190-256, its animations call GetParent() on themselves (the button), not on its parent" },
    { path = "MinimapBorder", src = "classic-style texture" },
    { path = "MinimapBorderTop", src = "classic-style texture" },
    { path = "MinimapCompassTexture", src = "a texture" },
    { path = "MinimapNorthTag", src = "a texture" },
    { path = "MinimapZoomIn", src = "classic-style" },
    { path = "MinimapZoomOut", src = "classic-style" },
    { path = "MinimapZoneTextButton", src = "classic-style" },
    { path = "MiniMapInstanceDifficulty", src = "classic-style" },
    { path = "GuildInstanceDifficulty", src = "classic-style" },
    { path = "MiniMapChallengeMode", src = "classic-style" },
    { path = "MiniMapTracking", src = "classic-style" },
    { path = "MiniMapTrackingFrame", src = "classic-style" },
    { path = "MiniMapTrackingButton", src = "classic-style" },
    { path = "MiniMapMailFrame", calls = { "Layout" }, src = "classic-style mail icon (assumed, not checked against its source): veiled like the modern one" },
    { path = "MiniMapWorldMapButton", src = "classic-style" },

    -- Fathom_Units (Kill)
    { path = "PlayerFrame", src = "Blizzard_UnitFrame/Mainline/PlayerFrame.lua: GetParent only on its own children (frameFlash)" },
    { path = "TargetFrame", src = "TargetFrame.lua: TargetFrameMixin never calls GetParent (its children do, on it)" },
    { path = "FocusFrame", src = "as TargetFrame" },
    { path = "TargetFrameToT", shown = { "ConfigureAuraContainer" },
        src = "TargetFrame.lua:896-904, TargetOfTargetMixin OnShow/OnHide; Update (:906) reads parent.unit only, and shows nothing without it" },
    { path = "FocusFrameToT", shown = { "ConfigureAuraContainer" }, src = "as TargetFrameToT" },
    { path = "PetFrame", src = "PetFrame.lua: GetParent only on its health bar's own (:227)" },
    { path = "PlayerCastingBarFrame", src = "Blizzard_UIPanels_Game/Shared/CastingBarFrame.lua:670, only its animation's GetParent (the bar itself)" },
    { path = "TargetFrameSpellBar", calls = { "ShouldAnchorSpellBarToAuraContainer", "GetAuraContainer" },
        src = "TargetFrame.lua:830-833, TargetSpellBarMixin:AdjustPosition; Kill with keepParent, never moved" },
    { path = "FocusFrameSpellBar", calls = { "ShouldAnchorSpellBarToAuraContainer", "GetAuraContainer" }, src = "as TargetFrameSpellBar" },
    { path = "RogueComboPointBarFrame", calls = { "GetFrameLevel" },
        src = "ClassResourceBarTemplate.lua:84 GetFrameLevel (a widget method); :61, :115, :138 and ClassPowerBar.lua:11 read .unit with a fallback" },
    { path = "DruidComboPointBarFrame", calls = { "GetFrameLevel" }, src = "as RogueComboPointBarFrame" },
    { path = "PaladinPowerBarFrame", calls = { "GetFrameLevel" }, src = "as RogueComboPointBarFrame" },
    { path = "WarlockPowerFrame", calls = { "GetFrameLevel" }, src = "as RogueComboPointBarFrame" },
    { path = "MonkHarmonyBarFrame", calls = { "GetFrameLevel" }, src = "as RogueComboPointBarFrame" },
    { path = "MageArcaneChargesFrame", calls = { "GetFrameLevel" }, src = "as RogueComboPointBarFrame" },
    { path = "EssencePlayerFrame", calls = { "GetFrameLevel" }, src = "as RogueComboPointBarFrame; EssenceFramePlayer.lua:8 reads .unit" },

    -- Fathom_Group (Kill)
    { path = "PartyFrame", src = "Blizzard_UnitFrame/Shared/PartyFrame.lua:282, only its background child calls it, on PartyFrame" },
    { path = "CompactPartyFrame", src = "Blizzard_UnitFrame/Shared/CompactPartyFrame.lua: no GetParent" },
    { path = "CompactRaidFrameContainer", src = "Blizzard_CompactRaidFrames/Blizzard_CompactRaidFrameContainer.lua:170 compares its children's parent with itself" },
    { path = "CompactRaidFrameManager", src = "Mainline/Blizzard_CompactRaidFrameManager.lua:1327, a tab calling the manager" },
    { path = "PartyMemberFrame1", src = "older clients; quieted, never moved" },
    { path = "PartyMemberFrame2", src = "older clients; quieted, never moved" },
    { path = "PartyMemberFrame3", src = "older clients; quieted, never moved" },
    { path = "PartyMemberFrame4", src = "older clients; quieted, never moved" },

    -- Fathom_Bags (Hold)
    { path = "ContainerFrameCombinedBags", calls = { "GetWidth" },
        src = "Blizzard_UIPanels_Game/Mainline/ContainerFrame.lua:1395 anchors the first bag to frame:GetParent() (any frame)" },
    { path = "BankFrame", src = "BankFrameTemplates.lua:1115, BankPanel sizes its parent, BankFrame itself" },

    -- Fathom_ActionBars (Hold)
    { path = "MainActionBar", src = "Blizzard_ActionBar/Shared/MainActionBar.lua, ActionBar.lua: no GetParent; the buttons' calls reach the bar" },
    { path = "MainMenuBar", src = "older name of the main bar" },
    { path = "MultiBarBottomLeft", src = "MultiActionBars.lua: no GetParent" },
    { path = "MultiBarBottomRight", src = "as MultiBarBottomLeft" },
    { path = "MultiBarRight", src = "as MultiBarBottomLeft" },
    { path = "MultiBarLeft", src = "as MultiBarBottomLeft" },
    { path = "MultiBar5", src = "as MultiBarBottomLeft" },
    { path = "MultiBar6", src = "as MultiBarBottomLeft" },
    { path = "MultiBar7", src = "as MultiBarBottomLeft" },
    { path = "PetActionBar", src = "PetActionBar.lua: no GetParent; a managed frame (layoutParent, not GetParent)" },
    { path = "StanceBar", src = "StanceBar.lua: as PetActionBar" },
    { path = "PetActionBarFrame", src = "older name" },
    { path = "StanceBarFrame", src = "older name" },

    -- Fathom_Skins (your buffs and debuffs, Auras.lua: Hold)
    { path = "BuffFrame", src = "Blizzard_BuffFrame/BuffFrame.lua: BuffFrameMixin, AuraFrameMixin and EditModeAuraFrameSystemMixin never call GetParent on the frame (its buttons call it on their AuraContainer, a child; the collapse button on the frame)" },
    { path = "DebuffFrame", src = "as BuffFrame; DebuffFrameMixin never calls GetParent" },
    -- Fathom_Skins (the quest tracker: Hold with fill)
    { path = "ObjectiveTrackerFrame", calls = { "GetHeight" },
        src = "Blizzard_ObjectiveTracker/Blizzard_ObjectiveTrackerContainer.lua:223, UpdateHeight (a widget method: the hidden frame covers UIParent)" },
    { path = "QuestWatchFrame", src = "classic-style" },
}
-- ContainerFrame1 to 13: as the combined bag.
for i = 1, 13 do
    ENTRIES[#ENTRIES + 1] = { path = "ContainerFrame" .. i, calls = { "GetWidth" }, src = "as ContainerFrameCombinedBags" }
end

return function(T)
    T.PARENT_CALLS = ENTRIES

    local function resolve(path)
        local obj
        for part in path:gmatch("[^%.]+") do
            if obj == nil then obj = rawget(_G, part) else obj = rawget(obj, part) end
            if type(obj) ~= "table" then return nil end
        end
        return obj
    end

    local function each(h, fn)
        local seen = {}
        for _, set in ipairs({ h.holding or {}, h.veiled or {}, h.killed or {} }) do
            for f in pairs(set) do
                if not seen[f] then
                    seen[f] = true
                    fn(f)
                end
            end
        end
    end

    -- Every frame held, veiled or killed by any hider: audited, and what
    -- its code calls on its parent still there. Returns how many frames
    -- were checked.
    function T.checkHeldParents(label)
        label = label and (label .. ": ") or ""
        local byFrame = {}
        for _, e in ipairs(ENTRIES) do
            local f = resolve(e.path)
            if f then byFrame[f] = e end
        end
        local hiddenFrames = {}
        for _, h in ipairs(T.world.hiders) do
            if h.hidden then hiddenFrames[h.hidden] = true end
        end
        local function has(parent, m)
            if type(parent) ~= "table" then return false end
            if type(parent[m]) == "function" then return true end
            -- A game frame in the mock stands for the game's parent with its
            -- mixins; only a plain frame lacks them.
            return not rawget(parent, "plain") and not hiddenFrames[parent]
        end
        local checked = 0
        for _, h in ipairs(T.world.hiders) do
            each(h, function(f)
                checked = checked + 1
                local name = tostring(rawget(f, "name") or f)
                local e = byFrame[f]
                T.check(e ~= nil, label .. name .. " is hidden by Fathom and listed in tests/lib/parents.lua")
                if not e then return end
                local parent = f:GetParent()
                for _, m in ipairs(e.calls or {}) do
                    T.check(has(parent, m), ("%s%s: its code calls GetParent():%s(), still there (%s)"):format(label, name, m, e.src))
                end
                -- OnShow and OnHide never run under a hidden parent.
                local canShow = type(parent) == "table" and not hiddenFrames[parent]
                if canShow then
                    for _, m in ipairs(e.shown or {}) do
                        T.check(has(parent, m), ("%s%s: its OnShow/OnHide call GetParent():%s(), still there (%s)"):format(label, name, m, e.src))
                    end
                end
            end)
        end
        return checked
    end
end
