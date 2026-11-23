std = "lua51"
max_line_length = false
exclude_files = { "tests/**", "dist/**" }
globals = { "LarderCharDB", "SLASH_LARDER1", "SlashCmdList" }
read_globals = {
    "C_Container", "C_Item", "C_Spell", "C_Timer", "CreateFrame", "UnitLevel", "GetTime",
    "InCombatLockdown", "UnitPowerMax", "C_UnitAuras", "IsXPUserDisabled", "GetMacroIndexByName", "GetMacroBody", "GetMacroInfo",
    "GetNumMacros", "CreateMacro", "EditMacro", "MacroFrame", "NUM_BAG_SLOTS",
    "NUM_TOTAL_EQUIPPED_BAG_SLOTS", "MAX_ACCOUNT_MACROS", "MAX_CHARACTER_MACROS",
    "UIParent", "UISpecialFrames", "UnitClass", "GetSpecialization", "GetSpecializationInfo",
    "GetTalentTabInfo", "GetNumTalentTabs", "IsResting", "UnitIsDeadOrGhost", "UnitOnTaxi", "GetProfessions", "GetProfessionInfo", "GetNumSkillLines", "GetSkillLineInfo", "issecretvalue", "C_Secrets", "GameTooltip", "Minimap", "GetCursorPosition", "C_Map", "UnitBuff", "STANDARD_TEXT_FONT", "C_AddOns", "GetAddOnMetadata", "GetAddOnInfo", "GetRealZoneText",
}
files["Huddle/**"] = {
    globals = { "HuddleDB", "SLASH_HUDDLE1", "SlashCmdList", "Huddle_Toggle", "BINDING_HEADER_HUDDLE", "BINDING_NAME_HUDDLE_TOGGLE" },
    read_globals = {
        "C_LFGList", "C_ChatInfo", "C_PartyInfo", "C_Timer", "C_AddOns", "GetAddOnMetadata", "CreateFrame", "UIParent",
        "UISpecialFrames", "GameTooltip", "STANDARD_TEXT_FONT", "InCombatLockdown", "IsInGroup", "UnitIsGroupLeader",
        "UnitIsGroupAssistant", "UnitLevel", "InviteUnit", "ChatFrameUtil", "ChatFrame_SendTell", "MenuUtil",
        "RAID_CLASS_COLORS", "LOCALIZED_CLASS_NAMES_MALE", "LFGUtil_GetFilteredActivities", "LFGBrowseFrame",
        "LFGParentFrame", "LFGVanilla_ShowFrame", "HideUIPanel", "GetCVarBool", "SetCVar", "issecretvalue",
        "C_LFGListRoles", "Constants", "Enum", "GetNumGroupMembers", "LFGListingComment", "LFGListingFrame",
        "LE_PARTY_CATEGORY_HOME",
    },
}
