-- A mock of the game's cooldown manager (Blizzard_CooldownViewer) and the
-- action bar lookups the cooldown manager's keys use, for Fathom_QoL
-- (roadmap 5.14). Load it after tests/lib/wow.lua:
--
--   local T = dofile("tests/lib/wow.lua")
--   dofile("tests/lib/cooldownviewer.lua")(T)
--   local V = T.installCooldownViewer()
--
-- Built from the forever UI source (Gethe/wow-ui-source, branch forever,
-- 2026-11-28): Blizzard_CooldownViewer/CooldownViewer.lua
-- (CooldownViewerMixin:RefreshLayout, which releases and acquires the
-- pool's item frames and then calls RefreshData; RefreshData, which gives
-- each item its cooldownID by layoutIndex; OnCooldownDataChanged, which
-- calls RefreshData alone when the count stays the same; the pool's
-- EnumerateActive), CooldownViewer.xml (EssentialCooldownViewer and
-- UtilityCooldownViewer, items 50 and 30 px, with Icon, Cooldown and
-- ChargeCount), CooldownViewerItemData.lua (GetCooldownID, GetBaseSpellID
-- = cooldownInfo.spellID), Blizzard_APIDocumentationGenerated/
-- ActionBarFrameDocumentation.lua (FindSpellActionButtons, the bar page
-- and bonus bar functions, Enum.ActionBarSet) and
-- Blizzard_ActionBarController/ActionBarController.lua (bar 1's page).
--
-- V.viewers.Essential, V.viewers.Utility, V.viewers.BuffIcon: the viewers
--   (globals EssentialCooldownViewer and so on). Their methods are the
--   game's: hooking them with hooksecurefunc replaces the method.
-- V.set(which, list): the cooldowns a viewer shows, list = { { id =
--   cooldownID, spell = base spell ID, secret = true (GetBaseSpellID
--   reads as secret) }, ... }; runs the viewer's RefreshLayout securely
--   (a new count) or RefreshData (the same count), as the game's
--   OnCooldownDataChanged. V.items(which): the active items by layoutIndex.
-- V.secret(which, i, on): item i's spell reads as secret (or not), with
--   nothing redrawn.
-- Action bars: W.actions[slot] = { spell = id } (wow.lua) or { macro =
--   index } (GetActionInfo "macro", index; V.macroSpells[index] = spell)
--   or { macro = index, macroSpell = id } (GetActionInfo "macro", id,
--   "spell", as newer clients answer). V.baseSpells[id]: FindBaseSpellByID
--   (else id). FindSpellActionButtons finds only slots with exactly that
--   spell (not its other ranks, not macros). V.page, V.bonusOffset: the
--   game's bar 1 (GetActionBarPage, GetBonusBarOffset); V.vehicle = index.
-- V.frames, V.keys: every viewer and item frame and the fields each had
--   when made (for T.fieldsWritten).
return function(T)
    function T.installCooldownViewer()
        local W = T.world
        local V = { viewers = {}, frames = {}, keys = {}, macroSpells = {}, baseSpells = {}, page = 1, bonusOffset = 0 }
        T.cooldownViewer = V

        -- The action bar lookups.
        local realInfo = _G.GetActionInfo
        _G.GetActionInfo = function(slot)
            local a = W.actions[slot]
            if a and a.macro then
                if a.macroSpell then return "macro", a.macroSpell, "spell" end
                return "macro", a.macro
            end
            return realInfo(slot)
        end
        _G.GetMacroSpell = function(index) return V.macroSpells[index] end
        _G.FindBaseSpellByID = function(id)
            if T.Secret.is(id) then error("FindBaseSpellByID: secret argument from addon code", 2) end
            return V.baseSpells[id] or id
        end
        _G.NUM_ACTIONBAR_PAGES = 6
        _G.Enum.ActionBarSet = { None = 0, Mkb = 1, Gamepad = 2, All = 3 }
        local AB = _G.C_ActionBar
        AB.FindSpellActionButtons = function(spell, set)
            V.findCalls = (V.findCalls or 0) + 1
            V.lastSet = set
            local out = {}
            for slot = 1, 180 do
                local a = W.actions[slot]
                if a and a.spell == spell then out[#out + 1] = slot end
            end
            return out
        end
        AB.GetActionBarPage = function() return V.page end
        AB.GetBonusBarOffset = function() return V.bonusOffset end
        AB.HasBonusActionBar = function() return V.bonusOffset > 0 end
        AB.GetBonusBarIndex = function() return 6 + V.bonusOffset end
        AB.HasVehicleActionBar = function() return V.vehicle ~= nil end
        AB.GetVehicleBarIndex = function() return V.vehicle end
        AB.HasOverrideActionBar = function() return false end
        AB.HasTempShapeshiftActionBar = function() return false end

        -- The viewers.
        local function remember(f)
            V.frames[#V.frames + 1] = f
            T.rememberFields({ f }, V.keys)
        end
        local function newItem(viewer, size)
            local item = CreateFrame("Frame", nil, viewer)
            item:SetSize(size, size)
            item.Icon = item:CreateTexture(nil, "ARTWORK")
            item.Cooldown = CreateFrame("Cooldown", nil, item)
            item.GetCooldownID = function(self) return self.cooldownID end
            item.GetCooldownInfo = function(self) return self.cooldownInfo end
            item.GetBaseSpellID = function(self)
                local info = self.cooldownInfo
                if not info then return nil end
                if info.secret then return T.Secret.new(info.spellID) end
                return info.spellID
            end
            item.SetCooldownID = function(self, id)
                self.cooldownID = id
                self.cooldownInfo = V.info[id]
            end
            item.ClearCooldownID = function(self)
                self.cooldownID = nil
                self.cooldownInfo = nil
            end
            remember(item)
            return item
        end
        local function newViewer(name, size)
            local v = CreateFrame("Frame", name, UIParent)
            v.cooldownIDs = {}
            local pool = { active = {}, free = {} }
            function pool.EnumerateActive(p) return pairs(p.active) end
            function pool.GetNumActive(p)
                local n = 0
                for _ in pairs(p.active) do n = n + 1 end
                return n
            end
            function pool.ReleaseAll(p)
                for item in pairs(p.active) do
                    item:Hide()
                    item.layoutIndex = nil
                    item:ClearCooldownID()
                    p.free[#p.free + 1] = item
                end
                p.active = {}
            end
            function pool.Acquire(p)
                local item = table.remove(p.free) or newItem(v, size)
                p.active[item] = true
                item:Show()
                return item
            end
            v.itemFramePool = pool
            function v.RefreshLayout(self)
                self.itemFramePool:ReleaseAll()
                for i = 1, math.max(#self.cooldownIDs, 2) do
                    local item = self.itemFramePool:Acquire()
                    item.layoutIndex = i
                end
                if self:IsShown() then self:RefreshData() end
            end
            function v.RefreshData(self)
                for item in self.itemFramePool:EnumerateActive() do
                    local id = self.cooldownIDs[item.layoutIndex]
                    if id then item:SetCooldownID(id) else item:ClearCooldownID() end
                end
            end
            remember(v)
            return v
        end
        V.info = {}
        V.viewers.Essential = newViewer("EssentialCooldownViewer", 50)
        V.viewers.Utility = newViewer("UtilityCooldownViewer", 30)
        V.viewers.BuffIcon = newViewer("BuffIconCooldownViewer", 40)

        function V.set(which, list)
            local v = V.viewers[which]
            local ids = {}
            for i, c in ipairs(list) do
                ids[i] = c.id
                V.info[c.id] = { spellID = c.spell, secret = c.secret }
            end
            local sameCount = v.itemFramePool:GetNumActive() == math.max(#ids, 2) and #v.cooldownIDs > 0
            v.cooldownIDs = ids
            T.secure(function()
                if sameCount then v:RefreshData() else v:RefreshLayout() end
            end)
        end
        function V.items(which)
            local out = {}
            for item in V.viewers[which].itemFramePool:EnumerateActive() do out[item.layoutIndex] = item end
            return out
        end
        function V.secret(which, i, on)
            local item = V.items(which)[i]
            rawset(item.cooldownInfo, "secret", on or nil)
        end
        return V
    end
end
