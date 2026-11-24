-- Fettle core: the first-run wizard's logic (roadmap 2.12; the pages are in
-- Fettle_Options/Wizard.lua). Short pages, each skippable: welcome, theme,
-- text size, modules, layout preset and profiles, takeover. Nothing but the
-- theme changes until Finish; the theme changes at once so the wizard
-- itself shows it.

local _, ns = ...
local L = ns.L

local Wizard = {}
ns.Wizard = Wizard

-- Other addons that do a module's job. When one is running, the wizard
-- suggests leaving that part off (two of the same thing fight over the
-- screen and the game's frames).
Wizard.OVERLAPS = {
    Chat = { "Prat-3.0", "Chatter" },
    Units = { "ElvUI", "ShadowedUnitFrames", "PitBull4", "UnhaltedUnitFrames" },
    ActionBars = { "ElvUI", "Bartender4", "Dominos" },
    Group = { "ElvUI", "Grid2", "VuhDo", "Cell" },
    Auras = { "ElvUI" },
    Bags = { "ElvUI", "Bagnon", "AdiBags", "ArkInventory", "BetterBags", "Baganator", "Combuctor", "LiteBag" },
    Minimap = { "ElvUI", "SexyMap", "BasicMinimap", "MinimapButtonButton", "MBB" },
    Tooltip = { "ElvUI", "TipTac", "TinyTooltip", "Tooltipster" },
}

-- The first running addon that does this module's job, or nil.
function Wizard.Overlap(key)
    for _, name in ipairs(Wizard.OVERLAPS[key] or {}) do
        if C_AddOns.IsAddOnLoaded(name) then return name end
    end
    return nil
end

-- The modules page: every part that is installed and can load, except
-- those a running standalone covers (the takeover page offers those).
-- Each row: { module, on (now), recommend, overlap (addon name or nil),
-- tick }. recommend: no running addon does its job and it isn't one the
-- player should pick for themselves (notSuggested). tick: what the page
-- starts with (R3.8, UX R3UX-05): on now, or, on the account's first run
-- only, recommended and never switched on or off, so a first run that is
-- only Next, Next, Finish switches the recommended parts on. Later runs
-- (/fettle wizard to change the theme, say) start from what is on now.
function Wizard.Modules()
    local first = Wizard.FirstRun()
    local out = {}
    for _, m in ipairs(ns.Modules.list) do
        if ns.Modules.IsInstalled(m) and ns.Welcome.CanLoad(m) and not ns.Modules.IsStandaloneEnabled(m) then
            local overlap = Wizard.Overlap(m.key)
            local on = ns.Modules.IsEnabled(m.key)
            local recommend = overlap == nil and not m.notSuggested
            out[#out + 1] = {
                module = m, on = on,
                recommend = recommend, overlap = overlap,
                tick = on or (first and recommend and not ns.Modules.IsSwitched(m.key)),
            }
        end
    end
    return out
end

-- The account's first run: the wizard opened on an account never welcomed
-- (Welcome.Show sets wizardFirstRun) and hasn't been finished since. An
-- account welcomed before R3.8 has no wizardFirstRun, so it counts as
-- finished: its opt-in parts were never recorded off, and ticking them
-- would switch every one on.
function Wizard.FirstRun()
    local a = ns.DB.account
    return a.wizardFirstRun == true and a.wizardFinished ~= true
end

-- Layout presets: where Fettle's frames sit. DPS is where they start;
-- Healer moves the unit frames out and up to leave the middle for group
-- frames; Tank pulls them in closer. Modules give each frame's preset
-- positions to host:AddMovable (opts.presets); see EditMode.lua.
Wizard.PRESETS = {
    { key = "DPS", text = L["Damage"], help = L["Fettle's frames where they start."] },
    { key = "Healer", text = L["Healer"], help = L["Unit frames out to the sides and up, leaving the middle of the screen for group frames."] },
    { key = "Tank", text = L["Tank"], help = L["Unit frames closer to the middle, near your character."] },
}

-- Profiles named after each role, used by that role (Profiles.SetRole).
Wizard.ROLE_PROFILES = { TANK = "Tank", HEALER = "Healer", DAMAGER = "Damage" }

-- Make a profile for each role (a copy of the active one, unless one of
-- that name exists) and use it for that role, for roles that have no
-- profile yet. Returns how many were made, and the roles that kept the
-- profile they had (by profile name).
function Wizard.MakeRoleProfiles()
    local made, kept = 0, {}
    local from = ns.DB.ActiveProfileName()
    for _, role in ipairs(ns.Profiles.ROLES) do
        local had = rawget(ns.DB.account.assign.role, role)
        if had and ns.DB.ProfileExists(had) then
            kept[#kept + 1] = had
        else
            local name = Wizard.ROLE_PROFILES[role]
            if not ns.DB.ProfileExists(name) and ns.Profiles.Create(name, from) then made = made + 1 end
            if ns.DB.ProfileExists(name) then ns.Profiles.SetRole(role, name) end
        end
    end
    return made, kept
end

-- Apply the wizard's choices:
--   frameText the text size on Fettle's frames (Themes.SetFrameText, the
--             Fonts and text page's setting) the player picked, or nil to
--             leave it (a size changed elsewhere meanwhile stays)
--   modules   [key] = on, for the modules page (only changes are applied)
--   preset    a Wizard.PRESETS key, or nil to leave the frames where they are
--   roles     true: make and use a profile per role
--   takeover  list of modules to take over from their standalone
-- Returns a result: loaded, later, failed (as Welcome.Apply), off (keys
-- that need a reload to go), reload (true when one is needed), presetLater
-- (the Edit Mode layout wasn't known yet), took (how many taken over).
function Wizard.Finish(choices)
    local r = { loaded = {}, later = {}, failed = {}, off = {}, reload = false, took = 0, made = 0, rolesKept = {} }
    -- The text size first, so parts switched on below draw at it once.
    -- Every frame of Fettle's is drawn again (THEME_CHANGED; after combat
    -- if in it).
    if type(choices.frameText) == "number" and choices.frameText ~= ns.Themes.FrameTextSetting() then
        ns.Themes.SetFrameText(choices.frameText)
        r.frameText = ns.Themes.FrameTextSetting()
    end
    local on = {}
    for _, m in ipairs(ns.Modules.list) do
        local want = choices.modules and choices.modules[m.key]
        if want ~= nil and want ~= ns.Modules.IsEnabled(m.key) then
            if want then
                on[#on + 1] = m.key
            elseif ns.Modules.SetEnabled(m.key, false) == "reload" then
                r.off[#r.off + 1] = m.key
                r.reload = true
            end
        end
    end
    r.loaded, r.later, r.failed = ns.Welcome.Apply(on)
    if choices.preset then
        if not ns.EditMode.ApplyPreset(choices.preset) then r.presetLater = true end
    end
    if choices.roles then r.made, r.rolesKept = Wizard.MakeRoleProfiles() end
    if choices.takeover and #choices.takeover > 0 then
        r.took = ns.Takeover.Run(choices.takeover)
        if r.took > 0 then r.reload = true end
    end
    ns.DB.account.welcomed = true
    ns.DB.account.wizardFinished = true -- no more ticking recommended parts
    return r
end
