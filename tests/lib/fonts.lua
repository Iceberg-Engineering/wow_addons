-- The game's shared font objects, as the live client defines them, for the
-- mocks (T.mockKit's fontObject). Taken from Blizzard_Fonts_Shared in
-- Gethe/wow-ui-source, branch live, on 2026-11-24 (roadmap R4.9): every
-- file its TOC loads in game, in its order, which are Mainline/ and
-- Shared/ Fonts.xml, GameFonts.xml, FontStyles.xml and GameFontStyles.xml.
-- Each style is resolved through its inherits chain to the roman member's
-- file, height and outline, and its Color. The entries below come from
-- Shared/FontStyles.xml (the GameFont* styles, NumberFontNormal,
-- ErrorFont), Shared/GameFonts.xml (Game32Font, Game15Font_o1),
-- Shared/Fonts.xml (the SystemFont_* families) and Mainline/Fonts.xml
-- (NumberFont_Outline_Med, which NumberFontNormal inherits).
--
--   [name] = { file, height, flags, colour }
--
-- flags as GetFont gives them ("" for none, "OUTLINE" for outline="NORMAL").
-- A style without a Color is white, as the client draws it. Only the
-- objects the mocks use are listed; add one from the source, never a guess.
-- Font objects defined outside Blizzard_Fonts_Shared (the quest tracker's)
-- stay with their own mock, which gives them a size.

local FRIZ = "Fonts\\FRIZQT__.TTF" -- Game32Font spells it FRIZQT__.ttf; the client ignores case
local ARIALN = "Fonts\\ARIALN.TTF"

local NORMAL = { 1, 0.82, 0, 1 }  -- NORMAL_FONT_COLOR, and r="1.0" g="0.82" b="0"
local WHITE = { 1, 1, 1, 1 }      -- HIGHLIGHT_FONT_COLOR, WHITE_FONT_COLOR, no Color
local BLACK = { 0, 0, 0, 1 }
local GREEN = { 0.1, 1, 0.1, 1 }  -- GREEN_FONT_COLOR

return {
    -- Shared/FontStyles.xml
    GameFontNormal = { FRIZ, 12, "", NORMAL },          -- SystemFont_Shadow_Med1
    GameFontNormalLeft = { FRIZ, 12, "", NORMAL },      -- GameFontNormal
    GameFontHighlight = { FRIZ, 12, "", WHITE },        -- GameFontNormal
    GameFontHighlightLeft = { FRIZ, 12, "", WHITE },
    GameFontHighlightRight = { FRIZ, 12, "", WHITE },
    GameFontNormalSmall = { FRIZ, 10, "", NORMAL },     -- SystemFont_Shadow_Small
    GameFontHighlightSmall = { FRIZ, 10, "", WHITE },
    GameFontNormalSmall2 = { FRIZ, 11, "", NORMAL },    -- SystemFont_Shadow_Small2
    GameFontHighlightSmall2 = { FRIZ, 11, "", WHITE },  -- SystemFont_Small2
    GameFontNormalMed3 = { FRIZ, 14, "", NORMAL },      -- SystemFont_Shadow_Med3
    GameFontNormalMed1 = { FRIZ, 13, "", NORMAL },      -- SystemFont_Med2 (the damage meter's header)
    GameFontHighlightMedium = { FRIZ, 14, "", WHITE },
    GameFontNormalLarge = { FRIZ, 16, "", NORMAL },     -- SystemFont_Shadow_Large
    GameFontNormalHuge = { FRIZ, 20, "", NORMAL },      -- SystemFont_Shadow_Huge1
    GameFontGreen = { FRIZ, 12, "", GREEN },
    GameFontBlackTiny = { FRIZ, 9, "", BLACK },         -- SystemFont_Tiny
    GameFontWhiteTiny2 = { FRIZ, 8, "", WHITE },        -- SystemFont_Tiny2
    NumberFontNormal = { ARIALN, 14, "OUTLINE", WHITE }, -- NumberFont_Outline_Med (Mainline/Fonts.xml)
    ErrorFont = { FRIZ, 16, "", NORMAL },               -- GameFontNormalLarge
    TextStatusBarText = { FRIZ, 10, "OUTLINE", WHITE },  -- SystemFont_Outline_Small (Mainline/GameFontStyles.xml)
    -- Shared/GameFonts.xml
    Game32Font = { FRIZ, 32, "", WHITE },
    Game15Font_o1 = { FRIZ, 15, "OUTLINE", WHITE },
    -- Shared/Fonts.xml (the families the styles above inherit)
    SystemFont_Med1 = { FRIZ, 12, "", WHITE },
    SystemFont_Med3 = { FRIZ, 14, "", WHITE },
    SystemFont_Large = { FRIZ, 16, "", WHITE },
    SystemFont_Huge2 = { FRIZ, 24, "", WHITE },
    SystemFont_Shadow_Med1 = { FRIZ, 12, "", WHITE },
    SystemFont_Shadow_Large2 = { FRIZ, 18, "", WHITE },
}
