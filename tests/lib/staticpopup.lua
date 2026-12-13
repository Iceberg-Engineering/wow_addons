-- A mock of the game's popups (StaticPopup) as the delete-item confirmation
-- uses them, for Fathom_QoL (roadmap 5.4). Load it after tests/lib/wow.lua:
--
--   local T = dofile("tests/lib/wow.lua")
--   dofile("tests/lib/staticpopup.lua")(T)
--   local P = T.installStaticPopup()
--
-- Built from the forever UI source (Gethe/wow-ui-source, branch forever,
-- 2026-11-25): Blizzard_StaticPopup/StaticPopup.lua (StaticPopup_Show,
-- StaticPopup_FindVisible, StaticPopup_StandardConfirmationTextHandler),
-- Blizzard_StaticPopup/SharedTemplates.lua (StaticPopupEditBoxMixin:
-- OnTextChanged and OnEnterPressed), Blizzard_StaticPopup_Game/
-- GameDialog.xml and GameDialog.lua (the dialog's EditBox, GetEditBox,
-- GetButton1), Blizzard_StaticPopup_Game/Mainline/GameDialogDefs.lua
-- (DELETE_GOOD_ITEM, DELETE_GOOD_QUEST_ITEM and their gamepad versions)
-- and Blizzard_Game/Mainline/EventImplementation.lua
-- (GameEvent.HandleDeleteItemConfirm).
--
-- StaticPopup1 to StaticPopup4: each with EditBox (hidden unless the
--   popup has one), Button1 (Yes) and Button2 (No). StaticPopup_Show
--   (which, text1, text2, data) takes the shown dialog of that kind or a
--   free one, writes which, dialogInfo and data on it (the game's own
--   fields), shows the edit box when hasEditBox, then shows the dialog:
--   its OnShow (the definition's) greys Yes and focuses the box. It
--   returns the dialog. Hiding runs OnHide, which empties the box.
-- The edit box's SetText is the client's (a widget method) and runs the
--   box's OnTextChanged (userInput false) in the caller's security, as
--   the client does: the game's handler calls the definition's
--   EditBoxOnTextChanged, which enables Yes when the text matches
--   DELETE_ITEM_CONFIRM_STRING (case-insensitive, ConfirmationStringMatches).
-- P.deleteItem(quality, quest, name, guid): DELETE_ITEM_CONFIRM as WoW
--   Forever handles it (Blizzard_Game/Camelot/EventImplementation.lua,
--   GameEvent.HandleDeleteItemConfirm, routed from Camelot/
--   EventRouting.lua), run securely: StaticPopup_Show("DELETE_GOOD_ITEM"
--   or "DELETE_GOOD_QUEST_ITEM", name, nil, { itemGUID = guid }) for rare
--   (3) or better, else "DELETE_ITEM" or "DELETE_QUEST_ITEM" (no edit box).
-- P.clickYes(dialog) and P.pressEnter(dialog): the player's click or Enter,
--   run securely (a hardware event starts clean). With Yes enabled, the
--   definition's OnAccept (or EditBoxOnEnterPressed) calls
--   C_Item.DeleteItem(data.itemGUID), or DeleteCursorItem when the popup
--   has no itemGUID (the Mainline handler). Each records into P.deleted
--   { secure, call, guid }: whether it ran securely (both are restricted:
--   from addon code the client blocks them), which one ran, and the GUID.
-- P.typed(dialog, text): the player typing (OnTextChanged, userInput true).
-- P.frames, P.keys: every popup frame and the fields each had at install
--   (for T.fieldsWritten); P.defKeys: each definition's fields at install,
--   P.defsWritten() the ones changed since.
--
-- For the dialogue key (roadmap 5.12), also from the forever source:
-- each dialog has its ID (GameDialog.xml, id 1 to 4) and its Text font
-- string (GetTextFontString), set from the definition's text formatted
-- with text1 and text2 (GameDialogMixin:SetupText); Button1 shows only
-- when the definition has button1 (ShouldHideButtonFromDialogData; CAMP
-- has only button2) and is greyed while acceptDelay counts down
-- (GameDialogMixin:SetupStartDelay). StaticPopup_ForEachShownDialog walks
-- the shown dialogs top first (shownDialogFrames, sorted by ID in
-- StaticPopup_SetUpPosition). Each button's OnClick is the game's
-- (StaticPopup_OnClick): Button1 runs OnAccept and hides the popup, and
-- records { which, index, secure } into P.clicked. A few more
-- definitions with the game's names (CONFIRM_BINDER, CONFIRM_SUMMON,
-- DUEL_REQUESTED, RESURRECT, PARTY_INVITE, ADDON_ACTION_FORBIDDEN,
-- SHARD_TRANSFER_IMMEDIATE, CONFIRM_LOOT_ROLL, CAMP, BATTLEFIELD_DELAYED
-- for a popup with an acceptDelay) accept into P.clicked only.
-- P.setText(dialog, text): the game filling in a popup's text later (as
-- a summon's OnUpdate does). P.endDelay(dialog): an acceptDelay runs out.
return function(T)
    function T.installStaticPopup()
        local P = { frames = {}, deleted = {}, textChanged = {}, clicked = {} }
        T.staticPopup = P
        _G.DELETE_ITEM_CONFIRM_STRING = "DELETE"
        local function upper(s) return tostring(s or ""):upper() end

        local function confirmHandler(box, expected)
            local dialog = box:GetParent()
            dialog:GetButton1():SetEnabled(upper(box:GetText()) == upper(expected))
        end
        _G.StaticPopup_StandardConfirmationTextHandler = confirmHandler
        _G.DeleteCursorItem = function()
            P.deleted[#P.deleted + 1] = { secure = T.isSecure(), call = "DeleteCursorItem" }
        end
        _G.C_Item = _G.C_Item or {}
        _G.C_Item.DeleteItem = function(guid)
            P.deleted[#P.deleted + 1] = { secure = T.isSecure(), call = "C_Item.DeleteItem", guid = guid }
        end
        -- The definitions' OnAccept and EditBoxOnEnterPressed (GameDialogDefs.lua).
        local function destroy(data)
            if data and data.itemGUID then
                _G.C_Item.DeleteItem(data.itemGUID)
            else
                _G.DeleteCursorItem()
            end
        end
        _G.ClearCursor = function() end

        local function deleteDef(hasEditBox)
            local def = {
                button1 = "Yes", button2 = "No", timeout = 0, whileDead = 1, exclusive = 1, showAlert = 1,
                hideOnEscape = 1, hasEditBox = hasEditBox, maxLetters = hasEditBox and 32 or nil,
                OnAccept = function(_, data) destroy(data) end,
                OnShow = function(dialog)
                    dialog:GetButton1():Disable()
                    dialog:GetButton2():Enable()
                    if hasEditBox then dialog:GetEditBox():SetFocus() end
                end,
                OnHide = function(dialog)
                    dialog:GetEditBox():SetText("")
                end,
            }
            if hasEditBox then
                def.EditBoxOnTextChanged = function(box)
                    confirmHandler(box, _G.DELETE_ITEM_CONFIRM_STRING)
                end
                def.EditBoxOnEnterPressed = function(box, data)
                    if box:GetParent():GetButton1():IsEnabled() then
                        destroy(data)
                        box:GetParent():Hide()
                    end
                end
            end
            return def
        end
        _G.StaticPopupDialogs = {
            DELETE_GOOD_ITEM = deleteDef(1),
            DELETE_GOOD_QUEST_ITEM = deleteDef(1),
            DELETE_ITEM = deleteDef(nil),
            DELETE_QUEST_ITEM = deleteDef(nil),
            DELETE_GOOD_ITEM_GAMEPAD = deleteDef(nil),
            -- Another popup with an edit box, which the helper must leave alone.
            ADD_FRIEND = { button1 = "Accept", button2 = "Cancel", hasEditBox = 1, timeout = 0,
                OnShow = function(dialog) dialog:GetEditBox():SetFocus() end,
                OnHide = function(dialog) dialog:GetEditBox():SetText("") end,
                OnAccept = function() end },
        }
        -- Popups the dialogue key (5.12) presses or skips: Yes accepts.
        local function plain(text, extra)
            local def = { text = text, button1 = "Accept", button2 = "Cancel", timeout = 0, OnAccept = function() end }
            for k, v in pairs(extra or {}) do def[k] = v end
            return def
        end
        local defs = _G.StaticPopupDialogs
        defs.CONFIRM_BINDER = plain("Do you want to make %s your new home?")
        defs.CONFIRM_SUMMON = plain("%s")
        defs.DUEL_REQUESTED = plain("%s has challenged you to a duel.")
        defs.RESURRECT = plain("%s wants to resurrect you.")
        defs.PARTY_INVITE = plain("%s has invited you to join a group.")
        defs.ADDON_ACTION_FORBIDDEN = plain("%s has been blocked from an action only available to the Blizzard UI.")
        defs.SHARD_TRANSFER_IMMEDIATE = plain("You are being moved to another shard.")
        defs.CONFIRM_BUY_BANK_TAB = plain("Buy a bank tab for %s?")
        defs.CONFIRM_LOOT_ROLL = plain("Rolling on %s will bind it to you.")
        defs.CAMP = { text = "%d seconds until logout.", button2 = "Cancel", timeout = 20, OnAccept = function() end }
        defs.BATTLEFIELD_DELAYED = plain("Enter the battle?", { acceptDelay = 5 })
        P.defKeys = {}
        for which, def in pairs(_G.StaticPopupDialogs) do
            local keys = {}
            for k, v in pairs(def) do keys[k] = v end
            P.defKeys[which] = keys
        end

        local shown = {}
        P.dialogs = {}
        for i = 1, 4 do
            local d = _G.CreateFrame("Frame", "StaticPopup" .. i, _G.UIParent)
            d:Hide()
            local box = _G.CreateFrame("EditBox", "StaticPopup" .. i .. "EditBox", d)
            box:Hide()
            box.text = ""
            local yes = _G.CreateFrame("Button", "StaticPopup" .. i .. "Button1", d)
            local no = _G.CreateFrame("Button", "StaticPopup" .. i .. "Button2", d)
            d.EditBox, d.Button1, d.Button2 = box, yes, no
            d:SetID(i)
            d.Text = d:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
            -- GameDialogMixin (Lua, not the client's).
            d.GetEditBox = function(self) return self.EditBox end
            d.GetButton1 = function(self) return self.Button1 end
            d.GetButton2 = function(self) return self.Button2 end
            d.GetTextFontString = function(self) return self.Text end
            -- StaticPopup_OnClick: button 1 accepts, button 2 cancels.
            for index, button in ipairs({ yes, no }) do
                T.gameScript(button, "OnClick", function(self)
                    local dialog = self:GetParent()
                    P.clicked[#P.clicked + 1] = { which = dialog.which, index = index, secure = T.isSecure() }
                    local def = _G.StaticPopupDialogs[dialog.which]
                    local fn = def and (index == 1 and def.OnAccept or def.OnCancel)
                    if fn then fn(dialog, dialog.data) end
                    dialog:Hide()
                end)
            end
            -- The client's SetText runs OnTextChanged in the caller's security.
            local setText = box.SetText
            box.SetText = function(self, text)
                setText(self, text)
                local fn = self:GetScript("OnTextChanged")
                if fn then T.scriptCall(fn, self, false) end
            end
            T.widgetMethods(box)
            -- StaticPopupEditBoxMixin:OnTextChanged, the game's script.
            T.gameScript(box, "OnTextChanged", function(self, userInput)
                local dialog = self:GetParent()
                P.textChanged[#P.textChanged + 1] = { which = dialog.which, secure = T.isSecure(), user = userInput }
                local def = _G.StaticPopupDialogs[dialog.which]
                if def and def.EditBoxOnTextChanged then def.EditBoxOnTextChanged(self, dialog.data) end
            end)
            T.gameScript(d, "OnShow", function(self)
                local def = _G.StaticPopupDialogs[self.which]
                if def and def.OnShow then def.OnShow(self, self.data) end
            end)
            T.gameScript(d, "OnHide", function(self)
                local def = _G.StaticPopupDialogs[self.which]
                if def and def.OnHide then def.OnHide(self, self.data) end
                for j = #shown, 1, -1 do
                    if shown[j] == self then table.remove(shown, j) end
                end
            end)
            P.dialogs[i] = d
            for _, f in ipairs({ d, box, yes, no }) do P.frames[#P.frames + 1] = f end
        end
        P.keys = T.rememberFields(P.frames)

        function _G.StaticPopup_FindVisible(which, data)
            local def = _G.StaticPopupDialogs[which]
            if not def then return nil end
            for _, d in ipairs(shown) do
                if d.which == which and (not def.multiple or d.data == data) then return d end
            end
            return nil
        end
        function _G.StaticPopup_Show(which, text1, text2, data)
            local def = _G.StaticPopupDialogs[which]
            if not def then error("Dialog " .. which .. " does not exist.") end
            local dialog = _G.StaticPopup_FindVisible(which, data)
            if dialog then
                dialog:Hide()
            else
                for _, d in ipairs(P.dialogs) do
                    if not d:IsShown() then dialog = d break end
                end
            end
            if not dialog then return nil end
            dialog.which, dialog.dialogInfo, dialog.data = which, def, data
            dialog.text1, dialog.text2 = text1, text2
            local ok, text = pcall(string.format, def.text or "%s", text1 or "", text2 or "")
            dialog.Text:SetText(ok and text or (text1 or ""))
            dialog.EditBox:SetShown(def.hasEditBox and true or false)
            dialog.Button1:SetShown(def.button1 ~= nil)
            dialog.Button2:SetShown(def.button2 ~= nil)
            if def.acceptDelay then dialog.Button1:Disable() else dialog.Button1:Enable() end
            shown[#shown + 1] = dialog
            table.sort(shown, function(a, b) return a:GetID() < b:GetID() end)
            dialog:Show()
            return dialog
        end
        function _G.StaticPopup_ForEachShownDialog(func)
            for _, d in ipairs(shown) do func(d) end
        end
        function P.setText(dialog, text)
            T.secure(function() dialog.Text:SetText(text) end)
        end
        function P.endDelay(dialog)
            T.secure(function() dialog.Button1:Enable() end)
        end

        -- DELETE_ITEM_CONFIRM, as GameEvent.HandleDeleteItemConfirm (Camelot).
        function P.deleteItem(quality, quest, name, guid)
            local which
            if quality >= 3 then
                which = quest and "DELETE_GOOD_QUEST_ITEM" or "DELETE_GOOD_ITEM"
            else
                which = quest and "DELETE_QUEST_ITEM" or "DELETE_ITEM"
            end
            local dialog
            local data = { itemGUID = guid or "Item-1-0-0000000000000001" }
            T.secure(function() dialog = _G.StaticPopup_Show(which, name or "Thunderfury", nil, data) end)
            return dialog
        end
        function P.show(which, ...)
            local args, dialog = { ... }, nil
            T.secure(function() dialog = _G.StaticPopup_Show(which, unpack(args)) end)
            return dialog
        end
        function P.clickYes(dialog)
            T.secure(function()
                if not dialog:GetButton1():IsEnabled() then return end
                local def = _G.StaticPopupDialogs[dialog.which]
                if def.OnAccept then def.OnAccept(dialog, dialog.data) end
                dialog:Hide()
            end)
        end
        function P.pressEnter(dialog)
            T.secure(function()
                local def = _G.StaticPopupDialogs[dialog.which]
                if def.EditBoxOnEnterPressed then def.EditBoxOnEnterPressed(dialog:GetEditBox(), dialog.data) end
            end)
        end
        function P.typed(dialog, text)
            T.secure(function()
                local box = dialog:GetEditBox()
                rawset(box, "text", text)
                T.scriptCall(box:GetScript("OnTextChanged"), box, true)
            end)
        end
        function P.cancel(dialog)
            T.secure(function() dialog:Hide() end)
        end
        -- A definition's keys added, changed or removed since install, as "WHICH.key".
        function P.defsWritten()
            local bad = {}
            for which, def in pairs(_G.StaticPopupDialogs) do
                local keys = P.defKeys[which]
                if not keys then
                    bad[#bad + 1] = which
                else
                    for k, v in pairs(def) do
                        if keys[k] ~= v then bad[#bad + 1] = which .. "." .. tostring(k) end
                    end
                    for k in pairs(keys) do
                        if def[k] == nil then bad[#bad + 1] = which .. "." .. tostring(k) end
                    end
                end
            end
            table.sort(bad)
            return table.concat(bad, ", ")
        end
        return P
    end
end
