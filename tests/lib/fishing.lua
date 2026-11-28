-- A mock of what the fishing helper (Fathom_QoL/Fishing.lua, roadmap 5.13)
-- reads and drives, on top of tests/lib/wow.lua. Load after it:
--
--   local T = dofile("tests/lib/wow.lua")
--   local R = dofile("tests/lib/fishing.lua")(T)
--   R.install()            after T.reset, before the addon loads
--
-- Built from the forever branch of the game's UI source:
--   - Blizzard_RestrictedAddOnEnvironment: SecureHandlerStateTemplate's
--     OnAttributeChanged (SecureHandler_StateOnAttributeChanged) runs the
--     "_onstate-<id>" snippet with self, stateid, newstate; frame:Execute
--     (SecureHandlerMethod_Execute) runs a snippet as the frame; a snippet
--     reaches only its handle's methods (RestrictedFrames.lua: GetAttribute,
--     SetAttribute, ClearBindings, ClearBinding, SetBindingClick, SetBinding).
--     Here a snippet runs in an environment with no globals at all, so a
--     snippet that reaches for one fails the test.
--   - SecureStateDriver.lua: a driver sets "state-<id>" only when the
--     value changes, and "visibility" shows or hides the frame, from secure
--     code. Conditions are evaluated from the world: combat (W.combat),
--     mounted (W.mounted), vehicleui (W.vehicleUI), swimming (W.swimming),
--     flying (W.flying), dead (the target's, W.targetDead; with @player,
--     W.player.dead) and equipped:<type> (IsEquippedItemType). Any other
--     condition raises. R.drive() runs every driver, as the manager's
--     throttled update does; R.set(field, value) changes the world and
--     drives.
--   - Priority override bindings: one per owner and key; the key goes to
--     the newest; clearing it gives the key to the one under it. W.clashes
--     counts priority bindings set on a key another owner's priority
--     binding already holds. W.overrideBindings[key] is the one in force.
--   - SecureActionButtonTemplate buttons act on one edge
--     (SecureActionButton_OnClick: the press when useOnKeyDown, else
--     ActionButtonUseKeyDown, says so): type "spell" adds to W.casts,
--     "macro" adds its macrotext to W.macros. A press of a key bound to a
--     command (INTERACTTARGET) adds to W.commands.
--   - Loot (Blizzard_UIPanels_Game/Mainline/LootFrame.lua order): R.loot
--     fires LOOT_READY then LOOT_OPENED; R.take(slot) empties the slot and
--     fires LOOT_SLOT_CLEARED; R.closeLoot fires LOOT_CLOSED. Slot types
--     from Enum.LootSlotType (Item 1, Money 2, Currency 3).
--   - Fishing's channel: R.cast() fires UNIT_SPELLCAST_CHANNEL_START for
--     "player" with spell 7620, R.stopCast() the STOP.
--   - Gear: R.pole(id) equips a pole (item class 2, subclass 20) in the main
--     hand, R.weapon(id) a sword; both fire PLAYER_EQUIPMENT_CHANGED.
--     C_Item.EquipItemByName from a bag (W.equips lists the calls).
--     W.lureOn: a temporary enchant on the main hand.
return function(T)
    local R = {}
    local W

    local handles = setmetatable({}, { __mode = "k" })
    local function handleOf(f)
        local h = handles[f]
        if h then return h end
        h = {}
        function h:GetAttribute(name) return f:GetAttribute(name) end
        function h:SetAttribute(name, value)
            if type(name) ~= "string" or name:match("^_") then error("Invalid attribute name") end
            f:SetAttribute(name, value)
        end
        function h:ClearBindings() _G.ClearOverrideBindings(f) end
        function h:ClearBinding(key) _G.SetOverrideBinding(f, true, key, nil) end
        function h:SetBindingClick(priority, key, name, button)
            if type(name) ~= "string" or name:match(":") then error("Invalid click target name") end
            _G.SetOverrideBindingClick(f, priority, key, name, button)
        end
        function h:SetBinding(priority, key, action)
            if action ~= nil and type(action) ~= "string" then error("Invalid binding action") end
            _G.SetOverrideBinding(f, priority, key, action)
        end
        handles[f] = h
        return h
    end
    R.handleOf = handleOf

    -- Run a snippet as the game does: secure, with only its arguments.
    function R.run(f, body, ...)
        R.snippetRuns = (R.snippetRuns or 0) + 1
        local fn = assert(loadstring("local self, stateid, newstate = ...\n" .. body))
        setfenv(fn, setmetatable({}, { __index = function(_, k) error("snippet reached global " .. tostring(k), 2) end }))
        local args = { ... }
        T.secure(function() fn(handleOf(f), unpack(args)) end)
    end

    -- Macro conditions, as far as the helper uses them.
    local function holds(cond)
        local target
        cond = cond:gsub("^@(%w+),?", function(t) target = t return "" end)
        if cond == "" then return true end
        for part in cond:gmatch("[^,]+") do
            local name, arg = part:match("^%s*(%w+)%s*:?%s*(.-)%s*$")
            local v
            if name == "combat" then v = W.combat
            elseif name == "mounted" then v = W.mounted
            elseif name == "vehicleui" then v = W.vehicleUI
            elseif name == "swimming" then v = W.swimming
            elseif name == "flying" then v = W.flying
            elseif name == "dead" then
                if target == "player" then v = W.player.dead else v = W.targetDead end
            elseif name == "equipped" then v = _G.C_Item.IsEquippedItemType(arg)
            else error("unknown macro condition " .. tostring(part)) end
            if not v then return false end
        end
        return true
    end
    function R.parse(text)
        for clause in text:gmatch("[^;]+") do
            local conds, value = clause:match("^%s*(.-)%s*([^%]]-)%s*$")
            local all = true
            for c in conds:gmatch("%[(.-)%]") do
                if not holds(c) then all = false break end
            end
            if all then return (value:gsub("^%s+", "")) end
        end
        return nil
    end
    local function driveFrame(f)
        for state, text in pairs(rawget(f, "stateDrivers") or {}) do
            local v = R.parse(text)
            if state == "visibility" then
                T.secure(function() if v == "show" then f:Show() elseif v == "hide" then f:Hide() end end)
            elseif f:GetAttribute("state-" .. state) ~= v then
                T.secure(function() f:SetAttribute("state-" .. state, v) end)
            end
        end
    end
    function R.drive()
        for _, f in ipairs(T.frames) do
            if rawget(f, "stateDrivers") then driveFrame(f) end
        end
    end
    function R.set(field, value)
        if field == "dead" then W.player.dead = value else W[field] = value end
        R.drive()
    end

    -- Key presses. A key bound to a click acts on the button's edge.
    local function clickButton(b, down, mouse)
        local fn = b.scripts.OnClick
        T.secure(function()
            if fn then T.scriptCall(fn, b, mouse or "LeftButton", down) end
            local post = b.scripts.PostClick
            if post then T.insecure(post, b, mouse or "LeftButton", down) end
        end)
    end
    R.clickButton = clickButton
    local function toFrames(key)
        local kept = false
        for _, f in ipairs(T.frames) do
            if rawget(f, "keyboard") and f:IsVisible() and f.scripts.OnKeyDown then
                T.insecure(f.scripts.OnKeyDown, f, key)
                if rawget(f, "propagate") == false then kept = true end
            end
        end
        return kept
    end
    local function toBinding(key, down)
        local b = W.overrideBindings[key]
        if b and b.action then
            if down then W.commands[#W.commands + 1] = b.action end
            return b.action
        end
        local button = b and b.click and _G[b.click]
        if button then
            clickButton(button, down, b.mouse)
            return "click:" .. b.click
        end
        if down then W.gameKeys[#W.gameKeys + 1] = key end
        return "game"
    end
    -- What the press did ("click:<button>", the command, or "game"), and
    -- the release.
    function R.press(key)
        local down = toFrames(key) and "kept" or toBinding(key, true)
        return down, toBinding(key, false)
    end
    -- A mouse button's press on the world, then its release (through a
    -- binding of that button, if any).
    function R.mouse(button, binding)
        local f = _G.WorldFrame
        if f.scripts.OnMouseDown then T.insecure(f.scripts.OnMouseDown, f, button) end
        return toBinding(binding, false)
    end

    function R.install()
        W = T.world
        W.casts, W.macros, W.commands, W.gameKeys, W.equips, W.clashes = {}, {}, {}, {}, {}, 0
        W.loot, W.fishingLoot = {}, false
        W.stack = {} -- [key] = { { owner, priority, click | action, mouse }, ... } newest last
        local function top(key)
            local s = W.stack[key]
            local e = s and s[#s]
            if e then
                W.overrideBindings[key] = { owner = e.owner, click = e.click, action = e.action, priority = e.priority,
                    mouse = e.mouse }
            else
                W.overrideBindings[key] = nil
            end
        end
        local function guardedCall(what)
            if W.combat and not T.isSecure() then W.secureCalls[#W.secureCalls + 1] = what end
        end
        local function put(owner, priority, key, entry)
            local s = W.stack[key] or {}
            W.stack[key] = s
            for i = #s, 1, -1 do
                if s[i].owner == owner then table.remove(s, i) end
            end
            if entry then
                if priority then
                    for _, e in ipairs(s) do if e.priority then W.clashes = W.clashes + 1 end end
                end
                entry.owner, entry.priority = owner, priority and true or false
                s[#s + 1] = entry
            end
            top(key)
        end
        _G.SetOverrideBindingClick = function(owner, priority, key, name, mouse)
            guardedCall("SetOverrideBindingClick")
            put(owner, priority, key, { click = name, mouse = mouse })
        end
        _G.SetOverrideBinding = function(owner, priority, key, action)
            guardedCall("SetOverrideBinding")
            put(owner, priority, key, action and { action = action } or nil)
        end
        _G.ClearOverrideBindings = function(owner)
            guardedCall("ClearOverrideBindings")
            for key in pairs(W.stack) do put(owner, false, key, nil) end
        end

        -- Templates: the state handler and the action button.
        local create = _G.CreateFrame
        _G.CreateFrame = function(kind, name, parent, template)
            local f = create(kind, name, parent, template)
            local t = tostring(template or "")
            if t:find("SecureHandlerStateTemplate", 1, true) then
                f.scripts.OnAttributeChanged = function(self, attr, value)
                    local id = type(attr) == "string" and attr:match("^state%-(.+)")
                    local body = id and self:GetAttribute("_onstate-" .. id)
                    if body then R.run(self, body, id, value) end
                end
                rawset(f, "Execute", function(self, body)
                    if W.combat and not T.isSecure() then W.secureCalls[#W.secureCalls + 1] = "Execute" end
                    R.run(self, body)
                end)
            end
            if t:find("SecureActionButtonTemplate", 1, true) then
                T.gameScript(f, "OnClick", function(self, _, down)
                    if _G.InCombatLockdown() and not T.isSecure() then return end
                    local use = self:GetAttribute("useOnKeyDown")
                    if use == nil then use = _G.GetCVarBool("ActionButtonUseKeyDown") end
                    if (down and true or false) ~= (use and true or false) then return end
                    local kind2 = self:GetAttribute("type")
                    if kind2 == "spell" then W.casts[#W.casts + 1] = self:GetAttribute("spell")
                    elseif kind2 == "macro" then W.macros[#W.macros + 1] = self:GetAttribute("macrotext") end
                end)
            end
            if name then _G[name] = f end
            return f
        end
        _G.SecureActionButton_ShouldUseOnKeyDown = function(self)
            local use = self:GetAttribute("useOnKeyDown")
            if use == nil then use = _G.GetCVarBool("ActionButtonUseKeyDown") end
            return use
        end
        local register = _G.RegisterStateDriver
        _G.RegisterStateDriver = function(f, state, value)
            register(f, state, value)
            driveFrame(f)
        end
        _G.RegisterAttributeDriver = _G.RegisterStateDriver
        W.cvars.ActionButtonUseKeyDown = "1"

        -- Items.
        _G.Enum.ItemClass = { Weapon = 2 }
        _G.Enum.ItemWeaponSubclass = { Fishingpole = 20 }
        _G.Enum.WeaponSlot = { MainHand = 0, OffHand = 1, Ranged = 2 }
        _G.Enum.ItemEnchantType = { None = 0, Permanent = 1, Temporary = 2, Imbue = 3 }
        _G.Enum.LootSlotType = { None = 0, Item = 1, Money = 2, Currency = 3 }
        _G.C_Item.GetItemSubClassInfo = function(class, sub)
            if class == 2 and sub == 20 then return W.poleName or "Fishing Poles", false end
        end
        _G.C_Item.IsEquippedItemType = function(kind)
            local it = W.equipped[16]
            return it ~= nil and it.classID == 2 and it.subClassID == 20 and kind == (W.poleName or "Fishing Poles")
        end
        _G.C_Item.GetItemCount = function(id)
            local n = 0
            for _, b in pairs(W.bags) do
                for _, it in pairs(b) do
                    if type(it) == "table" and it.itemID == id then n = n + (it.stackCount or 1) end
                end
            end
            return n
        end
        _G.C_Item.GetWeaponEnchantInfo = function(slot)
            -- W.lureOn: a temporary enchant (a lure); W.permanentEnchant:
            -- a permanent one (Enum.ItemEnchantType Permanent 1, Temporary 2).
            if slot == 0 then
                if W.lureOn then return { { hasEnchant = true, enchantType = 2 } } end
                if W.permanentEnchant then return { { hasEnchant = true, enchantType = 1 } } end
                return { { hasEnchant = false, enchantType = 0 } }
            end
            return {}
        end
        local fromBags = function(id)
            for bag, b in pairs(W.bags) do
                for slot, it in pairs(b) do
                    if type(it) == "table" and it.itemID == id then return bag, slot, it end
                end
            end
        end
        _G.C_Item.EquipItemByName = function(item, slot)
            if W.combat then W.secureCalls[#W.secureCalls + 1] = "EquipItemByName" end
            local id = tonumber(item) or tonumber(tostring(item):match("item:(%d+)"))
            W.equips[#W.equips + 1] = tostring(id) .. (slot and ("@" .. slot) or "")
            local bag, bslot, it = fromBags(id)
            if not it then return end
            slot = slot or 16
            W.bags[bag][bslot] = W.equipped[slot]
            W.equipped[slot] = it
            if it.subClassID == 20 and slot == 16 and W.equipped[17] then
                -- A two-handed pole frees the off hand.
                W.bags[bag][bslot + 1] = W.equipped[17]
                W.equipped[17] = nil
            end
            T.fire("PLAYER_EQUIPMENT_CHANGED", slot, true)
        end
        _G.C_SpellBook = _G.C_SpellBook or {}
        _G.C_SpellBook.IsSpellKnown = function(id) return (W.known or {})[id] == true end
        W.spellNames[7620] = "Fishing"
        W.spellNames[818] = "Basic Campfire"
        _G.C_Spell.GetSpellTexture = function(id) return 100000 + id end
        _G.GetSubZoneText = function() return W.subzone or "" end

        -- Loot.
        _G.GetNumLootItems = function() return #W.loot end
        _G.IsFishingLoot = function() return W.fishingLoot == true end
        _G.GetLootSlotType = function(slot)
            local it = W.loot[slot]
            if not it or it.gone then return 0 end
            return T.Secret.maybe(W.lootSecret, it.kind or 1)
        end
        _G.GetLootSlotLink = function(slot)
            local it = W.loot[slot]
            if not it or it.gone or (it.kind or 1) ~= 1 then return nil end
            return T.Secret.maybe(W.lootSecret, ("|cffffffff|Hitem:%d::::::::60:::::|h[%s]|h|r"):format(it.id, it.name or "Fish"))
        end
        _G.GetLootSlotInfo = function(slot)
            local it = W.loot[slot]
            if not it or it.gone then return nil end
            local m = function(v) return T.Secret.maybe(W.lootSecret, v) end
            return m(1000 + (it.id or 0)), m(it.name or "Fish"), m(it.count or 1), nil, m(1), false, false, nil, false,
                (it.kind == 2)
        end
        return R
    end

    -- Gear.
    function R.pole(id)
        W.equipped[16] = { itemID = id or 6256, name = "Fishing Pole", classID = 2, subClassID = 20, equipLoc = "INVTYPE_2HWEAPON" }
        T.fire("PLAYER_EQUIPMENT_CHANGED", 16, true)
        R.drive()
    end
    function R.weapon(id, slot)
        W.equipped[slot or 16] = { itemID = id or 2000, name = "Sword", classID = 2, subClassID = 7, equipLoc = "INVTYPE_WEAPON" }
        T.fire("PLAYER_EQUIPMENT_CHANGED", slot or 16, true)
        R.drive()
    end
    function R.unequip(slot)
        W.equipped[slot or 16] = nil
        T.fire("PLAYER_EQUIPMENT_CHANGED", slot or 16, false)
        R.drive()
    end

    -- Fishing's channel.
    function R.cast(spellID)
        T.fire("UNIT_SPELLCAST_CHANNEL_START", "player", "Cast-1", spellID or 7620)
    end
    function R.stopCast(spellID)
        T.fire("UNIT_SPELLCAST_CHANNEL_STOP", "player", "Cast-1", spellID or 7620)
    end

    -- Loot: items { id=, count=, kind= (1 item, 2 money, 3 currency) }.
    function R.loot(items, fishingLoot)
        W.loot = items
        W.fishingLoot = fishingLoot ~= false
        T.fire("LOOT_READY", false)
        T.fire("LOOT_OPENED", false, false)
    end
    function R.take(slot)
        local it = W.loot[slot]
        if it then it.gone = true end
        T.fire("LOOT_SLOT_CLEARED", slot)
    end
    function R.closeLoot()
        W.loot, W.fishingLoot = {}, false
        T.fire("LOOT_CLOSED")
    end
    -- A whole catch: cast, the bobber clicked, every slot taken, closed.
    function R.catch(items)
        R.cast()
        R.stopCast()
        R.loot(items)
        for i = 1, #items do R.take(i) end
        R.closeLoot()
    end

    return R
end
