std = "lua51"
max_line_length = false
exclude_files = { "tests/**" }
globals = { "LarderCharDB", "SLASH_LARDER1", "SlashCmdList" }
read_globals = {
    "C_Container", "C_Item", "C_Spell", "C_Timer", "CreateFrame", "UnitLevel", "GetTime",
    "InCombatLockdown", "UnitPowerMax", "C_UnitAuras", "IsXPUserDisabled", "GetMacroIndexByName", "GetMacroBody", "GetMacroInfo",
    "GetNumMacros", "CreateMacro", "EditMacro", "MacroFrame", "NUM_BAG_SLOTS",
    "NUM_TOTAL_EQUIPPED_BAG_SLOTS", "MAX_ACCOUNT_MACROS", "MAX_CHARACTER_MACROS",
    "UIParent", "UISpecialFrames", "UnitClass", "GetSpecialization", "GetSpecializationInfo",
    "GetTalentTabInfo", "GetNumTalentTabs", "IsResting", "UnitIsDeadOrGhost", "UnitOnTaxi", "GetProfessions", "GetProfessionInfo", "GetNumSkillLines", "GetSkillLineInfo", "issecretvalue", "C_Secrets", "GameTooltip", "Minimap", "GetCursorPosition", "C_Map", "UnitBuff", "STANDARD_TEXT_FONT", "C_AddOns", "GetAddOnMetadata", "GetAddOnInfo", "GetRealZoneText",
}
