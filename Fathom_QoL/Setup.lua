-- Fathom_QoL: small quality-of-life helpers (roadmap round 5), each with
-- its own switch. Off until the player switches the part on; at login it
-- loads only while at least one helper is ticked (Fathom/Modules.lua,
-- helpers), so with every helper off it costs nothing until its settings
-- page is opened. Settings are account-wide.
--
-- Files:
--   Setup.lua   the host and the settings
--   Delete.lua  "Type DELETE for me" in the game's delete-item popup (5.4)
--   Coin.lua    a gold coin on the quest reward that sells for the most,
--               and the same said in chat (5.11)
--   CooldownKeys.lua  the key of each spell's action button on the game's
--               cooldown manager (5.14)
--   DialogKey.lua  one key for dialogues: Space presses the popup's first
--               button, the quest button or the first gossip line, and 1
--               to 9 pick a line or a reward (5.12)
--   FishingSessions.lua  catch sessions: casts and catches kept per
--               character, with where and when (5.13)
--   Fishing.lua  fishing: one key casts and reels in with a pole on, the
--               bobber in reach and auto loot while fishing, a double
--               right-click casts, and the fishing bar (5.13)
--   FishingList.lua  the fishing sessions window and /fathom fishing (5.13)
--   Page.lua    the settings page

local _, ns = ...

-- The helpers' switches and their defaults come from the core's module
-- list, so the core can tell whether any is on before this module loads.
ns.DEFAULTS = {}
for key, on in pairs(Fathom.Modules.byKey.QoL.helpers) do ns.DEFAULTS[key] = on end
-- Settings within a helper (not helpers: they don't make the module load).
-- One key for dialogues: the key, the number keys, and the groups of
-- popups the key leaves alone (DialogKey.lua, SKIP).
ns.DEFAULTS.dialogKeyBind = "SPACE"
ns.DEFAULTS.dialogNumbers = true
ns.DEFAULTS.dialogSkip = { summons = true, duels = true, death = true, invites = true, votes = true, loot = true,
    travel = true, purchases = true }
-- Fishing: its key, the louder splash, the double right-click, the
-- sessions, and the list window's character filter.
ns.DEFAULTS.fishingBind = "SPACE"
ns.DEFAULTS.fishingSound = false
ns.DEFAULTS.fishingDoubleClick = true
ns.DEFAULTS.fishingSessions = true
ns.DEFAULTS.fishingListAll = false

-- Show keys on the cooldown manager: the key text's size, in points, on
-- each row (viewer) it draws on (CooldownKeys.lua). 14 and 8: the sizes
-- it had before the setting (0.28 of the game's fixed 50 and 30 px icons).
ns.DEFAULTS.cooldownKeysSize = { essential = 14, utility = 8 }

-- Number limits: the ranges of the settings page's sliders (they take them
-- from here). Key text caps that keep a three-character key ("CS1",
-- "SM4") on the icon with room to spare: JetBrains Mono's glyphs are 0.6
-- of the size wide, so three and the outline take 1.8 x size + 2 px,
-- within the icon less 2 px each side (46 of 50, 26 of 30). That allows
-- 24 and 13; 20 and 12 leave a margin for the frame text size setting
-- and other mono fonts.
ns.LIMITS = {
    ["cooldownKeysSize.essential"] = { 6, 20, true },
    ["cooldownKeysSize.utility"] = { 6, 12, true },
}

ns.host = Fathom.NewHost("QoL", { defaults = ns.DEFAULTS, limits = ns.LIMITS })
ns.L = ns.host.L

-- Run fn(...) protected: an error goes to the error handler and nothing
-- else stops. Hooks here run right after the game's own code, which must
-- never see an error of ours.
function ns.safe(fn, ...)
    local ok, err = pcall(fn, ...)
    if not ok then
        local handler = geterrorhandler()
        if handler then handler(err) end
    end
    return ok
end

-- One secure post-hook on the game's StaticPopup_Show, shared by the
-- helpers that need to know a popup has just shown (Delete.lua types the
-- word; DialogKey.lua notes the time, for its 0.3 s rule). Each listener
-- gets the hook's arguments (which, text1, text2, data) and runs
-- protected. Returns false when the client has no StaticPopup_Show.
local popupListeners = {}
local popupHooked = false
function ns.OnPopupShow(fn)
    if type(StaticPopup_Show) ~= "function" then return false end
    popupListeners[#popupListeners + 1] = fn
    if popupHooked then return true end
    popupHooked = true
    hooksecurefunc("StaticPopup_Show", function(...)
        for i = 1, #popupListeners do ns.safe(popupListeners[i], ...) end
    end)
    return true
end
