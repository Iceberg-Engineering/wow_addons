std = "lua51"
max_line_length = false
exclude_files = { "tests/**", "dist/**", ".claude/**" }
globals = { "LarderCharDB", "SlashCmdList" }
read_globals = {
    "C_Container", "C_Item", "C_Spell", "C_Timer", "CreateFrame", "UnitLevel", "GetTime",
    "InCombatLockdown", "UnitPowerMax", "C_UnitAuras", "IsXPUserDisabled", "GetMacroIndexByName", "GetMacroBody", "GetMacroInfo",
    "GetNumMacros", "CreateMacro", "EditMacro", "MacroFrame", "NUM_BAG_SLOTS",
    "NUM_TOTAL_EQUIPPED_BAG_SLOTS", "MAX_ACCOUNT_MACROS", "MAX_CHARACTER_MACROS",
    "UIParent", "UISpecialFrames", "UnitClass", "GetSpecialization", "C_SpecializationInfo", "Settings", "SettingsPanel", "HideUIPanel", "ShowUIPanel", "GetMinimapShape", "GetSpecializationInfo",
    "GetTalentTabInfo", "GetNumTalentTabs", "IsResting", "UnitIsDeadOrGhost", "UnitOnTaxi", "GetProfessions", "GetProfessionInfo", "GetNumSkillLines", "GetSkillLineInfo", "issecretvalue", "C_Secrets", "GameTooltip", "ColorPickerFrame", "Minimap", "GetCursorPosition", "C_Map", "UnitBuff", "STANDARD_TEXT_FONT", "C_AddOns", "GetAddOnMetadata", "GetAddOnInfo", "GetRealZoneText",
}
files["Huddle/**"] = { globals = { "HuddleDB" } }

-- Fathom: the core defines the global Fathom table; modules only read it.
-- Client APIs every Fathom folder may use. Extend this list as modules need
-- more; module-specific globals go in that module's own files[] entry.
local FATHOM_API = {
    "Fathom", "CreateFrame", "UIParent", "WorldFrame", "C_Timer", "C_AddOns", "C_AddOnProfiler", "C_Secrets",
    "C_EncodingUtil", "C_EditMode", "C_UnitAuras", "C_Spell", "C_Item", "C_Container", "C_ActionBar", "C_Map", "UnitPosition",
    "EventRegistry", "EditModeManagerFrame", "Enum", "Mixin", "CreateFromMixins", "hooksecurefunc",
    "issecretvalue", "InCombatLockdown", "IsLoggedIn", "GetTime", "GetBuildInfo", "GetLocale", "GetFonts", "CreateFontFamily", "ReloadUI",
    "GetAddOnMemoryUsage", "UpdateAddOnMemoryUsage", "UISpecialFrames", "STANDARD_TEXT_FONT",
    "RAID_CLASS_COLORS", "GameTooltip", "PlaySound", "SOUNDKIT", "GetCVar", "GetCVarBool", "SetCVar",
    "RegisterStateDriver", "SecureCmdOptionParse", "UnregisterStateDriver", "RegisterUnitWatch", "UnregisterUnitWatch",
    "RegisterAttributeDriver", "SecureHandlerWrapScript", "SecureHandlerSetFrameRef",
    "UnitExists", "UnitName", "UnitFullName", "GetNormalizedRealmName", "UnitClass", "UnitLevel", "UnitHealth", "UnitHealthMax", "UnitPower",
    "UnitPowerMax", "UnitPowerType", "UnitInRange", "CheckInteractDistance", "C_SpellBook", "IsPlayerSpell", "UnitIsDeadOrGhost", "UnitIsConnected", "UnitIsUnit", "UnitHasVehicleUI", "UnitHasVehiclePlayerFrameUI",
    "UnitIsPlayer", "UnitGroupRolesAssigned", "UnitCastingInfo", "UnitChannelInfo", "UnitReaction",
    "UnitIsEnemy", "UnitIsFriend", "UnitCanAttack", "UnitAffectingCombat", "UnitGUID", "UnitRace", "UnitSex", "UnitRangedDamage",
    "GetSpecialization", "C_SpecializationInfo", "GetSpecializationInfo", "GetSpecializationRole", "IsInGroup", "IsInRaid",
    "GetNumGroupMembers", "wipe", "strsplit", "strtrim", "tinsert", "tremove", "date", "time", "securecallfunction",
    "geterrorhandler", "debugstack", "CopyTable", "format", "C_ChatInfo", "C_CurveUtil", "ClickCastFrames", "CreateColor",
    "CreateUnitHealPredictionCalculator", "UnitGetIncomingHeals", "UnitGetTotalAbsorbs", "UnitGetTotalHealAbsorbs",
    "UnitThreatSituation", "IsInInstance", "IsEncounterInProgress", "C_ChallengeMode", "issecrettable",
    -- The aura container for addons (Blizzard_AuraContainer; Fathom/AuraRow.lua, roadmap 2.14).
    "C_XMLUtil", "AuraContainerSortMethod", "AuraContainerSortDirection", "CustomAuraContainerAuraProcessingPolicy", "AnchorUtil",
    "canaccesstable", "C_ClickBindings", "ToggleClickBindingFrame", "AbbreviateNumbers", "Ambiguate", "UnitHealthPercent", "CurveConstants", "GetUnitEmpowerHoldAtMaxTime", "GetUnitEmpowerStageDuration", "UnitCastingDuration", "UnitChannelDuration", "UnitEmpoweredChannelDuration", "UnitGetDetailedHealPrediction",
}
files["Fathom/**"] = { globals = { "Fathom", "FathomDB", "FathomCharDB", "SlashCmdList", "SLASH_FATHOM1", "BINDING_HEADER_FATHOM", "BINDING_NAME_FATHOM_LFG_TOGGLE", "Fathom_OnAddonCompartmentClick", "Fathom_OnAddonCompartmentEnter", "Fathom_OnAddonCompartmentLeave" }, read_globals = FATHOM_API }
files["Fathom_*/**"] = { globals = { "SlashCmdList" }, read_globals = FATHOM_API }
-- Larder's group buff reminder (Fathom_Larder/Group.lua).
local LARDER_API = { "GetShapeshiftForm", "UnitIsVisible", "GetRaidRosterInfo", "IsSpellInRange" }
for _, name in ipairs(FATHOM_API) do LARDER_API[#LARDER_API + 1] = name end
files["Fathom_Larder/**"] = { globals = { "SlashCmdList" }, read_globals = LARDER_API }
local LFG_API = {
        "C_LFGList", "C_ChatInfo", "C_PartyInfo", "C_Timer", "C_AddOns", "GetAddOnMetadata", "CreateFrame", "UIParent",
        "UISpecialFrames", "GameTooltip", "STANDARD_TEXT_FONT", "InCombatLockdown", "IsInGroup", "UnitIsGroupLeader",
        "UnitIsGroupAssistant", "InitiateRolePoll", "UnitLevel", "InviteUnit", "ChatFrameUtil", "ChatFrame_SendTell", "MenuUtil",
        "RAID_CLASS_COLORS", "LOCALIZED_CLASS_NAMES_MALE", "LFGUtil_GetFilteredActivities", "LFGBrowseFrame",
        "LFGParentFrame", "LFGVanilla_ShowFrame", "HideUIPanel", "GetCVarBool", "SetCVar", "issecretvalue",
        "C_LFGListRoles", "Constants", "Enum", "GetNumGroupMembers", "LFGListingComment", "LFGListingFrame",
        "LE_PARTY_CATEGORY_HOME"
}
for _, name in ipairs(FATHOM_API) do LFG_API[#LFG_API + 1] = name end
files["Fathom_LFG/**"] = { globals = { "SlashCmdList" }, read_globals = LFG_API }
-- Both Fathom_* and this entry match Fathom_Options; which applies last
-- depends on table order, so the write to Fathom is allowed by code too.
files["Fathom_Options/**"] = { globals = { "SlashCmdList", "Fathom" }, read_globals = FATHOM_API, ignore = { "212", "122" } }
local BARS_API = {
    "HasAction", "GetActionInfo", "GetActionTexture", "GetActionCount", "GetActionText", "IsConsumableAction", "IsStackableAction",
    "IsCurrentAction", "IsAutoRepeatAction", "GetActionCooldown", "IsUsableAction", "IsActionInRange", "GetBindingKey", "SetOverrideBindingClick",
    "ClearOverrideBindings", "PickupAction", "PlaceAction", "IsModifiedClick",
    "GetPetActionInfo", "GetPetActionCooldown", "TogglePetAutocast", "PickupPetAction", "GetCursorInfo",
    "GetNumShapeshiftForms", "GetShapeshiftFormInfo", "GetShapeshiftFormCooldown",
    "IsAltKeyDown", "IsControlKeyDown", "IsShiftKeyDown", "SaveBindings", "GetBindingAction", "GetBindingName", "GetBindingText", "IsMetaKeyDown", "Screenshot", "GetCurrentBindingSet", "SetBinding",
}
for _, name in ipairs(FATHOM_API) do BARS_API[#BARS_API + 1] = name end
files["Fathom_ActionBars/**"] = { read_globals = BARS_API }
local GROUP_API = { "GetRaidTargetIndex", "UnitIsGhost", "UnitIsGroupLeader", "UnitIsGroupAssistant",
    "GetReadyCheckStatus", "UnitHasIncomingResurrection", "UnitDistanceSquared", "UnitPhaseReason" }
for _, name in ipairs(FATHOM_API) do GROUP_API[#GROUP_API + 1] = name end
files["Fathom_Group/**"] = { read_globals = GROUP_API }
local BAGS_API = { "NUM_BAG_SLOTS", "NUM_CONTAINER_FRAMES", "C_NewItems", "GetMoney", "GetCoinTextureString",
    "NUM_TOTAL_EQUIPPED_BAG_SLOTS", "NUM_BANKBAGSLOTS", "BANK_CONTAINER", "REAGENTBANK_CONTAINER", "C_Bank",
    "IsReagentBankUnlocked", "DepositReagentBank", "CloseBankFrame", "C_PlayerInteractionManager", "IsModifiedClick",
    "ItemLocation", "IsModifierKeyDown", "IsShiftKeyDown", "IsControlKeyDown", "IsAltKeyDown",
    "GetInventoryItemLink", "CanDualWield", "C_Texture" }
for _, name in ipairs(FATHOM_API) do BAGS_API[#BAGS_API + 1] = name end
files["Fathom_Bags/**"] = { read_globals = BAGS_API }
local MINIMAP_API = {
    "Minimap", "MinimapCluster", "HybridMinimap", "LibStub", "issecurevariable", "GetMinimapZoneText", "GetInstanceInfo",
    "HasNewMail", "GetLatestThreeSenders", "C_PvP", "GetZonePVPInfo", "GetGameTime", "TimeManager_Toggle",
    "ToggleCalendar", "C_Calendar", "C_Minimap", "GetNumTrackingTypes", "GetTrackingInfo", "SetTracking", "MenuUtil",
    "GetFramerate", "GetNetStats", "GetInventoryItemDurability",
}
for _, name in ipairs(FATHOM_API) do MINIMAP_API[#MINIMAP_API + 1] = name end
-- GetMinimapShape: the global other addons read for the minimap's shape.
files["Fathom_Minimap/**"] = { globals = { "GetMinimapShape" }, read_globals = MINIMAP_API }
local TOOLTIP_API = {
    "TooltipDataProcessor", "GameTooltip_SetDefaultAnchor", "GameTooltipStatusBar", "ItemRefTooltip", "ShoppingTooltip1",
    "ShoppingTooltip2", "NotifyInspect", "ClearInspectPlayer", "CanInspect", "InspectFrame", "GetInspectSpecialization",
    "GetSpecializationInfoByID", "C_PaperDollInfo", "GetInventoryItemLink", "GetGuildInfo", "GetCreatureDifficultyColor",
    "UnitCreatureType", "UnitClassification", "GetAverageItemLevel", "IsShiftKeyDown", "LEVEL", "ITEM_LEVEL",
    "UnitTokenFromGUID", "GetCursorPosition",
}
for _, name in ipairs(FATHOM_API) do TOOLTIP_API[#TOOLTIP_API + 1] = name end
files["Fathom_Tooltip/**"] = { read_globals = TOOLTIP_API }
local GEAR_API = { "GetInventoryItemLink", "GetInventoryItemDurability", "GetInventoryItemQuality", "GetItemInfo",
    "PaperDollItemSlotButton_Update", "PaperDollFrame", "CharacterFrame" }
for _, name in ipairs(FATHOM_API) do GEAR_API[#GEAR_API + 1] = name end
files["Fathom_Gear/**"] = { read_globals = GEAR_API }
local QOL_API = { "StaticPopup_Show", "StaticPopup_FindVisible", "DELETE_ITEM_CONFIRM_STRING",
    "GetNumQuestChoices", "GetQuestItemLink", "GetQuestItemInfo", "GetQuestItemInfoLootType", "GetItemInfo",
    "GetMoneyString", "C_CurrencyInfo", "QuestInfo_Display", "QuestInfo_ShowRewards", "QuestInfoFrame",
    "QuestInfoRewardsFrame", "DUIQuestFrame",
    -- Keys on the cooldown manager (5.14).
    "EssentialCooldownViewer", "UtilityCooldownViewer", "GetActionInfo", "GetBindingKey", "GetMacroSpell",
    "FindBaseSpellByID", "NUM_ACTIONBAR_PAGES",
    -- One key for dialogues (Fathom_QoL/DialogKey.lua, roadmap 5.12).
    "StaticPopup_ForEachShownDialog", "QuestFrame", "QuestFrameRewardPanel", "QuestFrameProgressPanel",
    "QuestFrameDetailPanel", "QuestFrameGreetingPanel", "QuestFrameCompleteQuestButton", "QuestFrameCompleteButton",
    "QuestFrameAcceptButton", "GetActiveTitle", "GossipFrame", "ScrollUtil", "ScrollBoxListMixin",
    "SecureActionButton_ShouldUseOnKeyDown", "SetOverrideBindingClick", "ClearOverrideBindings",
    "GetCurrentKeyBoardFocus", "IsModifierKeyDown", "GOSSIP_BUTTON_TYPE_OPTION", "GOSSIP_BUTTON_TYPE_ACTIVE_QUEST",
    "GOSSIP_BUTTON_TYPE_AVAILABLE_QUEST",
    -- Fishing (Fathom_QoL/Fishing.lua, FishingSessions.lua, roadmap 5.13).
    "GetInventoryItemLink", "GetLootSlotType", "IsFishingLoot", "GetNumLootItems", "GetLootSlotLink",
    "GetLootSlotInfo", "GetSubZoneText" }
for _, name in ipairs(FATHOM_API) do QOL_API[#QOL_API + 1] = name end
files["Fathom_QoL/**"] = { read_globals = QOL_API }
local PROBE_API = { "C_LFGList", "C_FriendList", "C_EncounterJournal" }
for _, name in ipairs(FATHOM_API) do PROBE_API[#PROBE_API + 1] = name end
files["Fathom_Probe/**"] = { globals = { "FathomProbeDB", "SLASH_FATHOMPROBE1", "SlashCmdList" }, read_globals = PROBE_API }
files["tools/**"] = { globals = { "arg" } }
files["Standalone/**"] = { read_globals = { "GetLocale", "geterrorhandler", "IsLoggedIn" } }
-- The widget kit (in the core, copied into standalones): methods on frames
-- keep their self argument.
files["Fathom/Kit.lua"] = { globals = { "Fathom" }, read_globals = FATHOM_API, ignore = { "212" } }
local CHAT_API = {
        "CreateFrame", "UIParent", "UISpecialFrames", "GameTooltip", "STANDARD_TEXT_FONT", "C_Timer", "C_ChatInfo",
        "ChatTypeGroup", "ChatTypeInfo", "ChatFrameMixin", "CHAT_FRAMES", "DEFAULT_CHAT_FRAME", "COMBATLOG",
        "IsCombatLog", "Constants", "NUM_CHAT_WINDOWS", "FCF_OpenTemporaryWindow", "FCF_OpenNewWindow",
        "hooksecurefunc", "issecretvalue", "GetCVar", "SetCVar", "GetTime", "GetDefaultLanguage",
        "GetAlternativeDefaultLanguage", "SetItemRef", "IsShiftKeyDown", "IsControlKeyDown", "MenuUtil",
        "ChatFontNormal", "ColorPickerFrame", "ChangeChatColor", "GetChannelList", "GetChatWindowInfo",
        "GetChatWindowMessages", "GetChatWindowChannels", "JoinPermanentChannel", "GetChannelName",
        "EnumerateServerChannels", "date", "time", "geterrorhandler", "IsLoggedIn", "Fathom",
}
for _, name in ipairs(FATHOM_API) do CHAT_API[#CHAT_API + 1] = name end
files["Fathom_Chat/**"] = { globals = { "SlashCmdList" }, read_globals = CHAT_API }
files["SealBark/**"] = {
    globals = { "SealBarkDB", "SLASH_SEALBARK1", "SlashCmdList" },
    read_globals = {
        "CreateFrame", "UIParent", "UISpecialFrames", "GameTooltip", "STANDARD_TEXT_FONT", "C_Timer", "C_AddOns",
        "C_Spell", "C_UnitAuras", "C_Secrets", "issecretvalue", "GetTime", "InCombatLockdown", "UnitClass",
        "UnitAffectingCombat", "UnitExists", "UnitCanAttack", "UnitIsDeadOrGhost", "UnitOnTaxi", "IsMounted",
        "PlaySound", "PlaySoundFile", "SOUNDKIT", "IsPlayerSpell", "UnitCreatureType", "UnitClassification",
    },
}
