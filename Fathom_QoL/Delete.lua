-- Fathom_QoL: "Type DELETE for me" (roadmap 5.4). Destroying a good item
-- (rare or better) opens the game's popup DELETE_GOOD_ITEM, or
-- DELETE_GOOD_QUEST_ITEM for a quest item, which keeps its Yes button
-- greyed until you type the word in DELETE_ITEM_CONFIRM_STRING ("DELETE"
-- in English, translated on other clients). This helper types it for you,
-- so one click on Yes (or Enter) destroys the item.
--
-- Taint (docs/fathom/DESIGN.md, "QoL"): the popups are shared with
-- protected confirmations, so this file only reads the game's tables and
-- calls methods on the popup's edit box. One secure post-hook on the
-- global StaticPopup_Show (shared with DialogKey.lua, ns.OnPopupShow);
-- nothing written to StaticPopupDialogs or to any field of a popup frame;
-- no script replaced or hooked on them.
-- Setting the text runs the game's OnTextChanged as addon code, which only
-- calls Button1:SetEnabled (a widget method, no Lua write). The Yes click
-- (or Enter) that destroys the item is the player's own and runs the
-- game's code from a clean start. On WoW Forever the popup's data is
-- { itemGUID = ... } (Blizzard_Game/Camelot/EventImplementation.lua), so
-- that code calls C_Item.DeleteItem(data.itemGUID) (restricted), securely;
-- DeleteCursorItem only where a popup has no GUID (the Mainline handler).

local _, ns = ...

local Delete = {}
ns.Delete = Delete

-- The game's popups that ask for the word, by name
-- (Blizzard_StaticPopup_Game/Mainline/GameDialogDefs.lua, forever branch).
-- The gamepad versions have no edit box (they ask for a held button).
Delete.WHICH = { DELETE_GOOD_ITEM = true, DELETE_GOOD_QUEST_ITEM = true }

-- The popup's edit box: GetEditBox() on the 12.x dialogs (GameDialogMixin),
-- the editBox key on older ones. Read only.
local function editBoxOf(dialog)
    if type(dialog.GetEditBox) == "function" then return dialog:GetEditBox() end
    return dialog.editBox
end

-- Fill the word into the popup now showing for `which`, if it is one of
-- ours and the helper is on. Returns true when it typed the word.
function Delete.Fill(which)
    if not Delete.WHICH[which] then return false end
    if not ns.host:GetDB().deleteWord then return false end
    local word = DELETE_ITEM_CONFIRM_STRING
    if type(word) ~= "string" or word == "" then return false end
    if type(StaticPopup_FindVisible) ~= "function" then return false end
    local dialog = StaticPopup_FindVisible(which)
    if not dialog then return false end
    local box = editBoxOf(dialog)
    if not box or not box:IsShown() then return false end
    -- Leave alone whatever is already there (another addon's, the player's).
    if (box:GetText() or "") ~= "" then return false end
    box:SetText(word)
    return true
end

-- Listen once: the shared post-hook (Setup.lua, ns.OnPopupShow) runs
-- after the game has shown the popup (its OnShow has greyed Yes and
-- focused the box); this reads only `which`.
function Delete.Setup()
    if Delete.hooked then return true end
    Delete.hooked = ns.OnPopupShow(function(which)
        if Delete.WHICH[which] then Delete.Fill(which) end
    end)
    return Delete.hooked
end
