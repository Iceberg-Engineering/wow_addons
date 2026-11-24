# Fettle: design

> **Fettle is a working name.** The final name is still open. Everything that carries the name (folder names, TOC titles, SavedVariables, slash command, CurseForge listing) is listed in [Renaming](#renaming) so the switch is one PR.

Fettle is a complete, lightweight UI replacement for WoW Forever (modern client, `## Interface: 16001`). It ships as **one download** made of a small core plus **load-on-demand modules**, one per UI area. A module that is switched off is never loaded, so it costs no memory and no CPU.

It absorbs three existing addons from this repo as modules: **Chinwag** (chat), **Huddle** (Looking For Group) and **Larder** (consumable macros). Those three keep shipping as standalone addons, built from the same source.

## Goals

1. **Replace the whole default UI except nameplates**: unit frames, party and raid frames, cast bars, action bars, buffs and debuffs, bags, minimap, tooltips, quest tracker, world map, XP/reputation bars, micro menu and bag bar, character/talent/spellbook panels, loot and roll frames, error and alert text, chat, LFG.
2. **Minimal memory and CPU.** This is a hard requirement, not a nice-to-have. See [Performance budget](#performance-budget).
3. **Flagship quality for every class and role**, including healers in raids.
4. **Never break in combat.** No taint, no Lua errors from secret values. See [Combat and secret values](#combat-and-secret-values).
5. **Easy to set up and share**: first-run wizard, profiles that follow spec and role, import/export strings.

### Non-goals

- Nameplates (players keep the default or their own nameplate addon).
- Replacing Questie, Attune or OneForAll. Fettle must run cleanly alongside all three.
- Spell-specific aura tracking in combat (not possible on this client, see below).
- Bundling large third-party libraries (Ace3, oUF, LibSharedMedia). Fettle writes the small parts it needs.

## Decisions taken with Linus (2026-11-23)

| Topic | Decision |
| --- | --- |
| Packaging | One CurseForge download: core + toggleable, load-on-demand modules |
| Scope | Everything except nameplates |
| Approach | Mix per area: own frames where it pays off, restyle Blizzard's frames elsewhere |
| Look | Skinnable themes: RaidSage theme by default, plus a neutral theme |
| Moving frames | Plug into Blizzard's Edit Mode |
| Profiles | Account-wide by default, per-character override, per-spec and per-role profiles, import/export strings |
| Healers | Healer tools included (within what the client allows) |
| First run | Install wizard |
| Bags | Replaces Bagnon |
| Other addons | Questie and Attune stay; OneForAll ignored for now |
| Chinwag, Huddle, Larder | Become modules; standalone versions keep shipping, built from one source |
| SealBark | Stays standalone, not part of Fettle |
| Audience | Public flagship |
| Resources | As minimal as possible in RAM and CPU |
| Auras in combat | Display-only: aura data goes straight to icons, timers and colours, never read for logic |

## Architecture


### Package layout

One zip with several addon folders. The core is always loaded; every other folder is its own `LoadOnDemand` addon that depends on the core.

```
Fettle/                 core: profiles, theme, Edit Mode bridge, module loader, callback bus, combat queue
Fettle_Options/         settings window, widget pages, install wizard (loaded only when opened)
Fettle_Chat/            chat (from Chinwag)
Fettle_LFG/             Looking For Group (from Huddle)
Fettle_Larder/          consumable macros (from Larder)
Fettle_Units/           player, target, target-of-target, focus, pet frames, cast bars
Fettle_Group/           party and raid frames, healer tools
Fettle_ActionBars/      action bars, pet/stance bars, keybind mode
Fettle_Auras/           player buffs and debuffs
Fettle_Bags/            bags and bank (replaces Bagnon)
Fettle_Minimap/         minimap
Fettle_Tooltip/         tooltips
Fettle_DataBars/        XP and reputation bars, micro menu, bag bar
Fettle_Skins/           restyles Blizzard panels: quest tracker, world map, character/talent/spellbook, loot and roll, alerts and errors
```

Every TOC uses `## Interface: 16001, 120105` like the existing addons. Module TOCs carry `## LoadOnDemand: 1` and `## Dependencies: Fettle`.

**Loading.** The core loads enabled modules from its own `ADDON_LOADED`, before `PLAYER_LOGIN`, so modules still see the login events their code (from Huddle and Chinwag) already relies on. The host also offers `host:OnReady(fn)`, which runs at once if `IsLoggedIn()` is already true, for modules switched on later in a session. A module marked `onOpen` in `Modules.list` (LFG) is not loaded at login: it is "on, loads when you open it", and the core puts stand-ins in its place (its slash command, its key binding's global and a hook on the game panel it replaces). The first use loads it and passes the use on; the slash stand-in keeps forwarding afterwards because the game caches the function a slash command first ran. Opening `/fettle` loads such modules so their settings pages are listed. An `onOpen` module makes no secure frames, so it may load in combat. If `C_AddOns.LoadAddOn` fails (module disabled in the AddOns list, missing, or out of date), the core marks the module unavailable and says why in settings instead of erroring.

**Which modules are on is decided per account, or per character with an override, never per spec or role.** Spec and role profiles change settings and layout only, so changing spec never needs a reload. Turning a module on loads it at once where safe; turning one off asks for a `/reload` (WoW cannot unload an addon).

Why separate folders rather than one addon with internal switches: WoW only skips the memory and parse cost of code that is never loaded. Internal switches would still load every file. The same reasoning puts the settings window and wizard in `Fettle_Options`, which only loads when the player opens settings.

The `Fettle/` and `Fettle_*/` folders load straight from the repo (copy or symlink into AddOns). Only the standalone Chinwag, Huddle and Larder builds need `tools/build.lua`. A GitHub Actions job runs the build and attaches the zips to each PR and tag, so Linus never needs Lua installed to get a zip.

### Core responsibilities

The core stays small (target under 250 KB of memory). It owns:

- **Module registry and loader** (`Fettle/Modules.lua`): known modules, their enabled state, load order, and conflict checks (see [Coexistence](#coexistence-with-standalone-and-other-addons)).
- **Saved variables and profiles** (`FettleDB`, account-wide; `FettleCharDB`, per character).
- **Theme** (`Fettle/Theme.lua`): one table of colours, fonts, border and backdrop settings that every module reads. Changing theme fires one callback; modules restyle their existing frames.
- **Edit Mode bridge** (`Fettle/EditMode.lua`).
- **Callback bus**: a tiny publish/subscribe table (`ns.bus:Fire("PROFILE_CHANGED")`) so modules don't need each other.
- **Minimap button** (`Fettle/Minimap.lua`): left-click opens settings, right-click opens the game's Edit Mode (out of combat); dragged around the minimap's edge, the angle saved account-wide (`FettleDB.minimap`), hidden from General in `/fettle` or `/fettle minimap off`. Fettle is also in the game's addon compartment (`## AddonCompartmentFunc` in the TOC), which stays when the button is hidden. Until Fettle has its own logo (R1.15) both use a game icon. The default angle (165°, left of centre) keeps clear of the game's expansion button at the bottom left; on a square minimap (`GetMinimapShape() == "SQUARE"`) the button follows the square's edge. Left-click toggles the settings window; right-click checks `EditModeManagerFrame:CanEnterEditMode()` as the game menu does. Inside Fettle, Larder's own minimap button starts hidden (Fettle_Larder/FettleSetup.lua); it can be turned on in Larder's settings.
- **Combat queue**: actions that touch secure frames are queued while `InCombatLockdown()` and run on `PLAYER_REGEN_ENABLED`.
- **Unit frame pieces** (`Fettle/UnitBars.lua`, `Fettle.UnitBars`): what Units and Group share: a bar, health as a percent through `UnitHealthPercent` and a curve, and health (class or reaction) and power colours with the secret checks.
- **Slash command** `/fettle` (loads `Fettle_Options` and opens settings), `/fettle modules`, `/fettle profile <name>`, `/fettle theme <name>`, `/fettle scale <percent>`, `/fettle minimap on|off`, `/fettle perf`, `/fettle takeover`, `/fettle wizard` (and `/fettle welcome`, the same), `/fettle bind` (keybind mode, added by Fettle_ActionBars when it loads) and `/fettle help`, registered with `ns.AddCommand(name, usage, help, fn)` so `/fettle help` and the About page list one line per command. One pattern for every slash command in every part: an unknown one prints "Unknown command 'xyz'. Type /<cmd> help.", a known one with a bad value prints only its usage line, and every message is a whole sentence starting with a capital (`Print` capitalises the first letter; Larder, Huddle and Chinwag keep their own name and a colon in front of their lines and capitalise the same way). Help and usage text never contains `|`, which the game reads as a code. Text a player reads goes through `L` (`ns.L`, `host.L`): the strings 2.17 added do, and older text moves over as each file is next touched. Plus a stub page in Blizzard's AddOns settings list that opens settings.

### Host interface (one source, two builds)

Chinwag, Huddle and Larder code moves into `Fettle_Chat`, `Fettle_LFG` and `Fettle_Larder` and stops reaching for its own globals. Each module talks to a **host** object instead:

```lua
local host = ns.host
host:GetDB()                 -- this module's settings table in the active profile (or global, see module scope)
host:GetCharDB()             -- this module's per-character table
host:Theme()                 -- the theme table
host:AddSettingsPage(spec)   -- settings page as data ({ options = {...}, onChange = fn(host, key, value) }) or { build = fn }
host:On(event, fn)           -- fn(host, ...): READY, PROFILE_CHANGED (name), THEME_CHANGED (theme)
host:Off(event)              -- drop this module's subscriptions to event
host:OnReady(fn)             -- runs after login, or at once if already logged in
host:OnLogout(fn)            -- save at logout (history, positions), before Fettle saves
host:RunOutOfCombat(fn, key) -- combat queue; a repeated key replaces the queued call
host:SetFont(fs, which, size, flags, max) -- for frames in the world: font in use ("body", "bodyBold", "head", "mono"), size times the frame text size, growing no further than max but never below the size asked (window text uses the kit, which scales with the window)
host:FrameTextScale()        -- the frame text size as a factor (1 in a standalone)
host:Color(name)             -- theme colour as r, g, b, a
host.L[text]                 -- text a player reads, by its English (the English until a translation exists); new modules use it
host:AddMovable(frame, key, opts) -- Edit Mode: opts = { label, point, x, y, scale } default position, presets = { Healer = { point, x, y, scale }, ... }
host:Print(...)
host.prefix, host.key        -- prefix for global names; module key
host.title, host.scope       -- display name; "profile", "global" or "character"
host.isFettle                -- true inside Fettle, false in a standalone build
```

Both hosts follow the same rules:
- Every callback the host runs for a module (events, `OnReady`, combat queue, now or later) runs protected: an error goes to the error handler and nothing else stops.
- Fettle fires `READY`, `PROFILE_CHANGED` and `THEME_CHANGED`. A standalone fires only `READY`: it has one profile and one fixed theme. Modules must not depend on the other two to set themselves up.
- The theme table and settings pages handed over are read-only to modules.
- At login `READY` (and `OnReady`) comes before any `PROFILE_CHANGED`. Anything that deletes or renames a profile calls `SetProfileChanged()`.
- `tests/fettle/hosts.lua` runs one contract suite against both hosts for account-wide and per-character modules: READY and `OnReady` order, error isolation now and later, `Off` during an event, the combat queue (key replacement, order, stopping when combat restarts), settings defaults as copies, per-character data, theme tokens and colours, `SetFont`, `AddSettingsPage`, `AddMovable` and `Print`. It also checks that the standalone RaidSage theme (colours, fonts and the game-font switch on non-Latin clients) and the module windows' colour copies match Fettle's.

- In Fettle, the core provides the host.
- For standalone builds there is **one** shared `Standalone/Host.lua`, set up by a few lines per addon (addon name, saved variable names, slash command), plus **one** shared widget kit, `Fettle/Kit.lua` in the core (modules get it from `host:Kit()`), copied into each standalone as `Shared/Kit.lua`. Module windows use it through `Kit.ForModule`, take their colours as theme tokens, and redraw on `THEME_CHANGED`, so Huddle and Larder follow the Fettle theme live. Inside Fettle the kit also applies the account-wide window size (`Themes.WindowScale`, `/fettle scale`, 80 to 125%; UX-08) to every kit window: it scales text, controls and spacing together, so layouts keep their proportions, and on `SIZES_CHANGED` open windows rescale in place (point offsets converted; Huddle saves its scale with its position). A standalone stays at 100%. The text size in windows is set apart from the window size (`Themes.WindowText`, 90 to 130%, account-wide; roadmap 2.20). The kit grows every font it sets in a window (`Kit.sized`, players' text too) and every height that holds text (`Kit.px`, never below the normal height): buttons, toggles, swatches, sliders, dropdowns and their list rows, inputs, text and number boxes, chips and the window title bar. What reflows around that: `Kit.Render` pages (rows and tab rows spaced by those heights); the settings window's nav buttons (a button's height and 4 px apart) and the profile string panel (the box keeps its 100% size, under the label and above a status line that is always kept free, the frame-positions switch and the buttons; the panel grows around it); the welcome and takeover prompts (rows under the intro's wrapped height but never above 104 px, `Kit.px(26)` apart, the window as tall as what it holds, so 100% looks as before); Larder's header (the subtitle under the title, with a width that stops short of the close button, wrapping to two lines at 120 to 130%; the header rule stays at -46 unless the title and subtitle reach past it, and then the rule, the tab bar and the pages move down by as much), its settings tab (each toggle as tall as its wrapped label; Rebuild now stays at the bottom, 12 px up, and the window grows only when the "Currently using" lines would reach it, with room for the waiting note kept whether it shows or not), its Buff food rows and its About cards (title, line and address stacked, each card as tall as its text); Huddle's header (the subtitle under the title, stopping before the buttons; at 130% the rule moves below it and the list and listing pages move down and the window grows by as much); Huddle's filter sidebar (chip rows a chip's height apart, gaps and Near me grown with the text; it is the only thing that makes the window taller than 548 px) and its listing page's sidebar (the same steps, in the window the list page sized); Chinwag's settings column (`place()` reads the measured heights of its notes). Not reflowed: widths (tabs and buttons measure their labels; other long labels wrap or are cut), Larder's tab bar height, and Huddle's list. Chinwag's settings window keeps its fixed height and is too short at 120 to 130%; R2.3 (its settings in tabs) handles that page. Frames in the world (unit frames, cast bars, Larder's No XP buff reminder) don't follow it: they use `Themes.FrameText` or their own size, and `Kit.rawText` (or `Kit.text` with `{ fixed = true }`) keeps a font at the size given. Layouts are worked out when a window is built, so the size in use is the one at login (`Kit.textScale`); a change shows the reload bar and is used after a /reload. A standalone has no core and stays at 100%. Still open: Huddle's fixed-width columns and list header, and its 890 px window, wider than a 4:3 screen at 110% window size and over. Settings pages are lists of entries drawn by `Kit.Render` (header, text, toggle, slider, dropdown, colour, button); a `tab` entry starts a tab, so a long page becomes a tab row with one panel per tab (roadmap 2.22). Entries before the first tab stay above the row, the picked tab stays picked until /reload (a page is built once; `opts.tab` picks the tab when one is rebuilt), the scroll area takes the picked tab's height, and a theme with other fonts re-measures the row. Each Unit frames tab fits the window with about 30 px to spare at the default fonts; notes that made tabs long (what the game's frames also carry) are tooltips on the hide switches. Toggles, sliders and dropdowns take an optional `tip`. The build copies these shared files into each standalone zip, so there is no per-addon copy of the host or UI code. The standalone keeps its existing SavedVariables (`ChinwagDB` and `ChinwagCharDB`, `HuddleDB`, `LarderCharDB`), so existing users keep their settings.

`tools/build.lua` assembles the zips into `dist/`:

- `Fettle-x.y.z.zip`: `Fettle/` plus every `Fettle_*` folder.
- `Chinwag-x.y.z.zip`, `Huddle-x.y.z.zip`, `Larder-x.y.z.zip`: the module's code files, the shared standalone host and widget kit, the standalone TOC, media, README, LICENSE and CHANGELOG, copied into one folder.

WoW cannot load files from outside an addon's folder, so the standalone folders in the repo become build inputs (TOC, a short setup file, docs, media). For in-game testing the build writes straight into an AddOns folder (`lua5.1 tools/build.lua --install <AddOns path>`).

**Globals shared by both builds** (Huddle's key binding `Huddle_Toggle` and `BINDING_*` names, slash commands) are built at run time from `ns.host.prefix` (`Fettle_LFG` or `Huddle`), and each build ships its own `Bindings.xml`, so having both Fettle and a standalone installed never collides.

Version numbers: each standalone keeps its own semantic version and changelog; Fettle has its own. A fix in shared module code gets a changelog entry in both places.

### Saved variables and profiles

```lua
FettleDB = {
  version = 2,                       -- schema version, for migrations
  modules = { Chat = true, Bags = true, ... }, -- which modules are on, account-wide
  global  = { chat = {...}, lfg = {...}, bags = {...} }, -- settings of modules scoped "global"
  profiles = {
    ["Default"] = { theme = "raidsage", units = {...}, group = {...}, ... },
    ["Healer"]  = { ... },
  },
  layouts = { ["<Edit Mode layout name>"] = { [frameKey] = {point, x, y, scale} } },
  assign = {
    account = "Default",             -- used when nothing more specific applies
    role    = { HEALER = "Healer" }, -- optional, by role
    spec    = { ["PRIEST:3"] = "Shadow" }, -- optional, by class and spec index
  },
}
FettleCharDB = { version = 1, modules = nil, override = nil, larder = {...}, chat = { history = {...} }, ... } -- per character
```

**Schema changes.** `DB.SCHEMA` is the saved layout's version. A change of shape bumps it and adds `DB.MIGRATIONS[n] = { account = fn, char = fn }`. At load, each file runs the steps it is missing, in order, before anything (repair included) reads it; the character file has its own version because other characters' files only load on their own login. A version must be a whole number of 1 or more; a file without one counts as 1 if it holds anything, and as current if it is empty, so a step must not rely on running for a new, empty file. Each step runs on a copy that is swapped in only when the step succeeds. If a step errors, it is reported and that file is *held*: the session uses a copy of it, and the saved file stays exactly as loaded (no later steps, no stamp, no prune), so a fixed release can run the step again. A file from a newer version is held the same way, so an older Fettle never rewrites it; the player is told that changes made this session won't be saved. While a file is held, the takeover of a standalone and the first-login welcome are skipped, since what they set couldn't be saved (and a takeover would switch the standalone off for good).

Steps so far: **2** (3.2) keeps each profile's raid choice from 3.1 when Group was on: the raid choice was the game's (the default, nothing saved) or hidden (`raid.hideGame`), and hidden took the raid tools too. Every profile of an account with Group switched on account-wide, and every profile holding Group settings, gets `raid.enabled = false` and keeps `raid.hideGame`; a hidden one also gets `raidTools.hideGame = true`. Other profiles, and profiles made later, get 3.2's defaults (Fettle's raid frames, the game's raid tools). A Group switch made only per character is in that character's file, which the account step can't see, so such a profile without Group settings gets the new defaults too.

**Module scope.** Each module declares whether its settings follow the active profile, are global (account-wide), or are per character. Chat, LFG and Bags are global, so a spec swap never rebuilds chat windows, LFG filters or bag categories. Larder is per character, as it is today (`LarderCharDB`, with spec and stat weights). Units, Group, ActionBars, Auras and the rest follow the profile. Scope is part of the core from round 1 (roadmap 1.5), because the ports need it.

**Which profile is active**, first match wins: character override, then spec, then role, then the account default. The spec comes from `GetSpecialization()` once it is known (it can be nil at login; the profile is resolved again on the first `PLAYER_ENTERING_WORLD` and on every spec event). Role-based switching is opt-in per role; the role is the spec's role, or the assigned group role only when the player ticks "switch on group role", so a queue pop doesn't flip layouts unexpectedly. Reading roles goes through the secret checks below.

**Managing** (`Fettle/Profiles.lua`, `ns.Profiles`; the Profiles page and `/fettle profile ...`): create (all defaults, or a deep copy of another), rename and delete, plus setting each assignment. Names are trimmed, at most 48 characters, and never `?`, `*` or `-`. `Default` can't be renamed or deleted. A rename moves every assignment on this account and this character with it, and keeps the active profile without a `PROFILE_CHANGED`; a delete clears them (the account default goes back to `Default`). Other characters' own choices are in their own saved file, which only loads on their login: one that names a renamed or deleted profile no longer exists, so the next rule applies there until they pick again. On the Profiles page deleting asks for the name to be typed; `/fettle profile delete` deletes at once. The profile in use can't be deleted in combat (modules read it until combat ends). Names are compared without regard to capitals, can't contain `|`, and can't be one of the command words (help, list, new, rename, delete, account, spec, role, grouprole).

**Switching** happens on login, spec or talent group change, and (if opted in) `PLAYER_ROLES_ASSIGNED`. A switch in combat waits for `PLAYER_REGEN_ENABLED`. Because the enabled module set is not part of a profile, switches always apply live.

**Import/export** (`Fettle/Share.lua`) encodes a profile with `C_EncodingUtil.SerializeCBOR`, `CompressString` (deflate) and `EncodeBase64`, prefixed with `!FTL1!`. The payload is `{ v = 1, kind = "profile", name, profile, theme, layout }`: the profile's stored values only (never defaults), the custom theme it uses (if any), and the active Edit Mode layout's positions. Reading a string writes nothing: the pasted text is capped at 16 KB before decoding and 64 KB after inflating (real strings are a few KB), every step runs in `pcall`, and the result is checked: only modules Fettle knows that keep profile settings; their settings against the module's defaults when it is loaded (known keys, same types, a `false` default included; lists as plain data), plain data only (no more than 5000 values, 8 levels, 512-character strings, numbers within ±10^9) for modules not loaded here; theme colours must be 0..1 colours, fonts one of the offered files, the base a built-in; positions a known anchor, numbers within ±5000 and a clamped scale. The Profiles page shows what a string holds (modules, theme, positions), then asks for a new profile name (the usual rules); an imported theme becomes a new custom theme ("Dusk 2" if "Dusk" exists) and never replaces yours, and positions go into the current Edit Mode layout only when ticked. A client without `C_EncodingUtil` says it can't make or read strings.

**Migration from the standalones.** WoW only loads `ChinwagDB`, `ChinwagCharDB`, `HuddleDB` and `LarderCharDB` while that standalone addon is enabled, and while it is enabled Fettle keeps its matching module off. So migration runs while the standalone is still on:

1. At the core's `ADDON_LOADED`, Fettle detects an enabled standalone with `C_AddOns.GetAddOnEnableState` and keeps the matching module off. (Huddle and Larder sort after Fettle and load later, so their saved variables don't exist yet at that point.)
2. At `PLAYER_LOGIN`, when every saved variable is loaded, Fettle offers to take over ("Use Fettle's chat instead of Chinwag?").
3. On yes it copies the standalone's settings (and its per-character data such as Chinwag's history and Larder's settings) into Fettle, calls `C_AddOns.DisableAddOn(standalone, playerName)` for **this character only**, enables the module and asks for a reload.
   Account-wide settings (Huddle, Chinwag) are copied only when Fettle has none yet, so a second character's takeover never overwrites them. Per-character data the standalone host keeps under `data` (Larder) goes to the module's data table; account-wide `data` (Huddle) has no place in Fettle and is left behind (unused today). A module switched off by the player is offered too, and switched on by the takeover, unless the standalone itself was switched off in its own settings (`enabled = false`, as `/chinwag off` sets): then its settings come along and the module stays off. A module with a separate character saved variable (`charVar`, Chat's `ChinwagCharDB`) has that table copied whole into the module's character data, again only when Fettle has none for this character yet. The standalone Chinwag reads that table at its top level through the standalone host's `charRoot` option, so existing files load unchanged.
4. The standalone stays enabled on other characters, so each of them gets the same prompt, with its own per-character saved variables loaded, the next time it logs in. Fettle keeps a per-character "migrated" flag.

"Keep them" stops the prompt on that character (`FettleCharDB.declined`); `/fettle takeover` offers it again. Code: `Fettle/Takeover.lua` (logic) and `Fettle_Options/Takeover.lua` (the prompt, loaded only when there is something to offer). Each module lists its standalone and saved variables in `Modules.list` (`savedVar`, and `charVar` for Chat).

This ships in round 1 with the coexistence checks, so 0.1.0 is useful to existing Chinwag, Huddle and Larder users from day one.

Settings stay small: only values that differ from defaults are stored (defaults live in code and are applied through metatables), so SavedVariables files stay tiny and load fast.

Rules modules follow (from the core review):
- Fetch settings through the host (`GetDB`) each time rather than keeping the table: the active profile can change.
- A default that is a list (has `[1]`) is one value: a changed or emptied list is saved whole, never merged entry by entry.
- Profiles and layouts are named collections: reading a name that does not exist gives nil and never creates it (`DB.GetProfile`, `DB.CreateProfile`), and an empty profile is kept at logout.
- The settings of a module that didn't load this session (switched off, standalone on, out of date) are kept as they are at logout: without its defaults an emptied list can't be told from an unused table. Only a wholly empty table goes.
- `DB.Init` resets saved sections of the wrong type (a damaged file, a hand edit, a downgrade) to their defaults and prints one line naming them, so a bad file never stops Fettle loading. The core's own event handlers run protected, like module callbacks.
- Anything a module saves at logout (positions, history) goes in a `DB.OnShutdown` callback, which runs before the prune. Never write settings from a module's own `PLAYER_LOGOUT` handler.

### Themes

A theme is a plain, flat table of colour tokens (`{ r, g, b, a }`), font files and a few numbers (`Fettle/Theme.lua`):

```lua
{ name = "RaidSage",
  bg, surface, surface2, line, line2, tint,   -- backgrounds and decorative rules
  control,                                    -- edges of things you click or type in
  text, muted, dim,                           -- text
  accent, accentHi, onAccent,                 -- highlights and text on them
  warn, bad, good, health, mana,              -- states and bars
  fonts = { body, bodyBold, head, mono }, fontSize = 12, edge = 1, useClassColours = true }
```

Two themes ship: **RaidSage** (default; dark `#15100B`, cream `#F3E9D8`, orange `#FF8000`, Figtree / Familjen Grotesk / JetBrains Mono, matching the other addons) and **Neutral** (flat dark grey, blue accent, the game's own font). Every theme defines every token, so modules never check. Text tokens (`text`, `muted`, `dim`) are at least 4.5:1 and `control` at least 3:1 against `bg`, `surface` and `surface2` (WCAG AA), checked by `tests/fettle/theme.lua`.

- The active profile stores the theme by name (`profile.theme`); switching profile switches theme. `/fettle theme <name>` switches from chat.
- Players make their own themes in the theme editor (roadmap 2.18): the Themes page in `/fettle` copies a theme, changes each colour token with the game's colour picker (right-click puts one back to the base) and the four font roles from the bundled fonts or the game's, and deletes it; `/fettle theme copy <from> <name>` and `/fettle theme delete <name>` do the same from chat (quote names with spaces). Clicking a colour of a built-in first asks for a name and makes a copy, then opens the picker on it. The game's picker reports a colour as it opens and on every drag: each new colour is stored at once (`Themes.SetValueLive`), only real changes count, and the screen restyles at most every 0.1 s. A picker belongs to the theme it was opened for and closes when the page edits another theme, changes page or closes. Only backgrounds (bg, surface, surface2, tint) may be made see-through. On non-Latin clients only the game's font is offered, and bundled fonts saved in a theme show as the game's font there. Names follow the profile rules: at most 48 characters, no `|`, not a command word (help, list, copy, delete, edit), and unique regardless of capitals, built-ins included. The core does it with `Themes.Copy`, `Themes.SetValue` and `Themes.ResetValue`. Custom themes are account-wide (`FettleDB.themes`) and only store what differs from their base, so palette fixes to a built-in reach copies of it. Deleting a theme in use falls back to RaidSage.
- Any change fires `THEME_CHANGED (theme)`, always out of combat (it waits like a profile switch); modules restyle then. `ns.theme` and `host:Theme()` are one copy shared by every module, so they are read-only to modules.
- The bundled fonts cover Latin scripts; on ruRU, koKR, zhCN and zhTW clients every theme uses the game's font.
- **Fonts and text size for all of Fettle** (roadmap 2.23, account-wide, the Fonts and text page): `FettleDB.fonts[role]` picks a font for a role (body, bodyBold, head, mono) over every theme's, only from the files Fettle offers (`Themes.FONT_CHOICES`; anything else saved is ignored). `FettleDB.frameText` (80 to 150%) scales the sizes modules ask for through `host:SetFont`. Both are taken into `ns.theme` when the theme is applied (`Themes.Snapshot`), so a change made in combat waits and then every frame changes together. `Themes.Font(role)` gives the font in use; `host:SetFont` and the kit use it. `theme.fonts` (and `host:Theme().fonts`) are the theme's own fonts, not necessarily what is shown, so modules set fonts through `host:SetFont` or the kit, never from `theme.fonts`. The kit's "player" text (names people type) stays the game's font on purpose. Standalone builds have neither setting.
- Fonts are bundled (SIL Open Font License, about 140 KB on disk; fonts are not held in Lua memory) and warmed when the core loads, before any module, so the first window draws with them; a refused font file falls back to the game font.
- No textures beyond a 1x1 white texture, so themes cost almost no memory.

### Edit Mode bridge

Fettle frames move inside Blizzard's Edit Mode:

- The bridge listens to `EventRegistry` callbacks `EditMode.Enter` and `EditMode.Exit`. On enter it shows a labelled, draggable overlay on every Fettle frame; on exit it hides them.
- **Positions follow Blizzard's active Edit Mode layout**, not the Fettle profile: they are stored per layout name in `FettleDB.layouts` and swapped on `EDIT_MODE_LAYOUTS_UPDATED`. Players who keep one Edit Mode layout per spec get matching Fettle positions for free. A layout with no entry yet (new, copied or renamed) starts from the last active layout's positions. Profile export (planned with profile import/export) will carry the active layout's positions, and import will write them into the importer's active layout.
- **Saving.** Moves apply at once and are held as pending; they are written when Edit Mode saves (`EditMode.SavedLayouts`) or closes, and into the old layout if the layout changes while Edit Mode is open. Blizzard's **Revert All Changes** button is hooked (`HookScript`) and throws Fettle's pending moves away too. What can't be mirrored without tainting is Blizzard switching that button, its Save button and its unsaved-changes prompt on for Fettle-only moves: they only look at state on `EditModeManagerFrame`. So Fettle's own panel has **Undo moves**, and a plain close keeps Fettle moves.
- **Layout keys.** Account layouts by name, presets as `preset:<name>`, character layouts as `char:<Name-Realm>:<name>`. Before Blizzard has loaded its layouts at login there is no key: frames sit at their defaults and nothing is stored.
- **Overlays** sit at strata MEDIUM (frame level 1000), above Fettle frames and below dialogs, and hide with the Edit Mode window when Blizzard hides it without leaving Edit Mode (another panel open).
- **No dragging in combat.** Edit Mode stays open when combat starts, so overlays lock (and say so) on `PLAYER_REGEN_DISABLED` and unlock after.
- Selecting an overlay opens a small Fettle panel next to it (scale, reset position, undo moves, and a link to the module's settings). The panel lives in `Fettle_Options`, which loads the first time a frame is selected. Positions are stored as the nearest of nine screen anchors plus an offset, so frames stay put when the screen size changes.
- Fettle does **not** register its frames as Blizzard Edit Mode systems (doing so taints the Edit Mode manager). It only follows Edit Mode's state.
- Snap: overlays snap to screen edges, the centre lines and other Fettle frames.

### Hiding the Blizzard frames Fettle replaces

**Every frame can be replaced or just hidden** (Linus, 2026-11-24; roadmap 2.24). For each game frame Fettle covers, the player picks which shows: Fettle's, the game's, both, or neither. Hiding the game's frame never depends on Fettle's being on. Modules store it as two settings, `enabled` (Fettle's frame) and `hideGame` (the game's frame hidden), and show one choice for both in settings through the core's `Fettle.Which` (`Fettle/Which.lua`, roadmap 2.25): its four choices, `Get` and `Set` over the two settings, `Entry` for the settings page and the reload note ("The game's <noun> comes back after a /reload.", each module passing its own noun: frame, bar) when a game frame hidden this session is asked back. Where a game frame can't be hidden on its own (the target of target goes with the game's target frame), the choice is Fettle's or hidden. Where Fettle has no frame of its own (the game's raid tools panel), the choice is the game's or hidden (`gameOnly`). Where Fettle's version is the game's own frame moved (the minimap itself, and the game's addon menu), there is no "both": Fettle's, the game's or hidden (`Which.NO_BOTH`, `noBoth` on the entry). Every module that replaces a frame (action bars, auras, group frames, bags, minimap, data bars) follows the same rule.

This is the biggest taint risk in the project, so every replaced frame is listed with how and when it is hidden. All hiding happens out of combat at load or on `PLAYER_REGEN_ENABLED`, never by writing fields on Blizzard frames or replacing their functions (secure hooks with `hooksecurefunc` only). Each module PR confirms its rows in-game (Edit Mode open/close, combat, vehicle, pet battle, cinematic) and updates this table.

| Blizzard frame | Replaced by | How it is hidden | Notes |
| --- | --- | --- | --- |
| `PlayerFrame`, `TargetFrame`, `FocusFrame`, `PetFrame`, `TargetFrameToT`, `FocusFrameToT` | Units | Reparent to a hidden frame; `UnregisterAllEvents` on the frame and its `healthbar`, `manabar`, `spellbar`, `powerBarAlt` | Per frame, the "Frame shown" choice (Fettle's, the game's, both, neither). Must stay hidden in Edit Mode; Edit Mode settings for them become no-ops. `PlayerFrame` carries `PetFrame`, `ClassPowerBarFrame`, `RuneFrame`, `TotemFrame` and the alternate power bar, and `TargetFrame` carries the target's auras and cast bar, so hiding those two is **off by default** until 2.4 (class power) and 2.14 (target and focus auras) exist. Not yet confirmed in-game (2.1) |
| `PlayerCastingBarFrame`, `TargetFrameSpellBar`, `FocusFrameSpellBar` | Units | `PlayerCastingBarFrame`: reparent and `UnregisterAllEvents`. The target and focus spell bars keep their parent (their frames call `GetParent():ShouldAnchorSpellBarToAuraContainer()` on them) and only get `UnregisterAllEvents` and `Hide` | Per cast bar, the "Cast bar shown" choice; Fettle's by default. Not yet confirmed in-game (2.3) |
| `PartyFrame` (and its member frames), `CompactPartyFrame`, `CompactRaidFrameContainer`, `CompactRaidFrameManager` | Group | Reparent to a hidden frame and `UnregisterAllEvents`, out of combat, as Units does; a secure hook on `SetParent` puts a frame back under the hidden one if the game moves it out (Edit Mode). `CompactPartyFrame` is made later by the game: Group hides it after `CompactPartyFrame_Generate` (secure hook) and when `Blizzard_CompactRaidFrames` loads | Three choices. Party frames shown (Fettle's, the game's, both, neither): Fettle's by default, which hides `PartyFrame` and `CompactPartyFrame`. Raid frames shown (Fettle's, the game's, both, neither; 3.2): Fettle's by default, which hides only `CompactRaidFrameContainer`; as the module is opt-in, the game's raid frames stay for anyone who hasn't switched Group on. Raid tools shown (the game's or hidden, `gameOnly`): the game's by default, hiding `CompactRaidFrameManager`. **Why the raid tools are their own choice (3.2):** the manager holds the leader tools (raid markers, ready check, role check) that Fettle has no replacement for, so replacing the raid frames must not take them away. Of the two ways (keep the manager whenever the choice is Fettle's, or give it its own choice) the second is clearer and also lets a player who doesn't lead hide the panel with either raid frames. While the manager stays and the container is hidden, the manager's own raid frame buttons act on a container under the hidden parent, so nothing should show (to confirm in game). Before 3.2 the one raid choice hid both; schema step 2 keeps what each 3.1 profile showed (hidden stays hidden with the raid tools; the game's stays the game's; see Schema changes). The member frames inside the container, and those inside `CompactPartyFrame`, keep their own events while hidden: a CPU cost only, nothing shows. **A reversed decision:** this table first said the raid frames would be switched off through the game's Edit Mode setting or a CVar, "not by hiding the manager directly". 3.1 reparents and unregisters `CompactRaidFrameManager` on purpose instead (3.2 keeps it: the container and the manager are each reparented and unregistered when their choice hides them): writing Edit Mode settings from addon code may itself taint, a CVar would switch the player's own choice off for every UI, hiding here is opt-in (the whole module is) and only runs out of combat, and other UI replacements (ElvUI) hide the manager the same way. Probe 1.4b should confirm it in game (no taint in Edit Mode or raid tools, the manager staying hidden through roster changes). Not yet confirmed in-game (3.1: Edit Mode open and close with the game's party and raid frames hidden, "raid-style party frames" switched on and off, joining a raid and back, a reload in combat in a party; 3.2: the game's raid frames hidden with its raid tools kept, through a raid's roster changes, the manager's own raid frames toggle and Edit Mode, and the tools panel then still working: markers, ready check, role check; the raid frames' default place and Tank place, top left at x 240, clear of the raid tools panel opened at its widest) |
| `RogueComboPointBarFrame`, `DruidComboPointBarFrame`, `PaladinPowerBarFrame`, `WarlockPowerFrame`, `MonkHarmonyBarFrame`, `MageArcaneChargesFrame`, `EssencePlayerFrame` (whichever exist) | Units | Reparent and `UnregisterAllEvents` (the game's player frame calls `Setup` and `Show` on them again after a loading screen, so only a hidden parent keeps them out of sight) | The "Bar shown" choice on the Class power tab; Fettle's by default. Not yet confirmed in-game (2.4) |
| `MainActionBar` (or `MainMenuBar`) and `MultiBarBottomLeft`, `MultiBarBottomRight`, `MultiBarRight`, `MultiBarLeft`, `MultiBar5` to `7`, `PetActionBar` and `StanceBar` (or `PetActionBarFrame`, `StanceBarFrame`) | ActionBars | Reparent the bar to a hidden frame; its buttons (`ActionButton1`, `MultiBarBottomLeftButton1`, ...) get `UnregisterAllEvents`, `statehidden` and `Hide`. The pet and stance bars are managed frames the game reparents and shows on its own: they are also taken out of the bottom container, unregistered, hidden, and put back under the hidden frame after any `SetParent` (out of combat) | Per bar, the "Bar shown" choice; bars 1 to 5, pet and stance Fettle's by default, 6 to 8 the game's. The game's override and vehicle bars stay the game's: Fettle's bars hide while they show (`[overridebar]`, `[vehicleui]`), and bar 1 pages to the possess, vehicle and shapeshift pages otherwise. Key bindings: override bindings owned by each bar click Fettle's buttons while that bar is on, so showing Fettle's bars never changes the player's own bindings. Keybind mode (2.8, `/fettle bind` or the Action bars page) is the one place that does, on purpose: pointing at a Fettle button and pressing a key (with Alt, Ctrl, Shift or Cmd, the wheel, or the middle or side mouse buttons) binds it to that button's game command (`ACTIONBUTTON1`, `BONUSACTIONBUTTON2`, ...) with `SetBinding` and saves the active binding set; the line says what the key was used for before. Right-click on a button clears its keys (and saves), Escape (over a button or not) or Done ends the mode, the screenshot key keeps taking screenshots, and combat ends the mode. Not yet confirmed in-game (2.5, 2.6: pet cooldown swipe in and out of combat, summon and dismiss a pet, change Edit Mode layout, enter and leave a vehicle with the game's pet and stance bars hidden) |
| `BuffFrame`, `DebuffFrame` | Auras | Reparent; `UnregisterAllEvents` | |
| `MinimapCluster` parts: zone text (`ZoneTextButton`, `MinimapZoneTextButton`), border and compass (`BorderTop`, `MinimapBorder`, `MinimapCompassTexture`, `MinimapNorthTag`), zoom buttons, instance difficulty, tracking, mail (`IndicatorFrame.MailFrame`, `MiniMapMailFrame`), `GameTimeFrame`, `TimeManagerClockButton`, `ExpansionLandingPageMinimapButton`, `MiniMapWorldMapButton`, `AddonCompartmentFrame`; `Minimap` itself | Minimap | Each piece is reparented to a hidden frame of Fettle's, keeping its events, so choosing the game's again puts it back under its old parent without a `/reload`; a secure `SetParent` hook notes where the game moves a hidden piece and hides it again after combat. `Minimap` itself is never reparented or replaced: it is re-anchored into Fettle's frame, sized and masked, and its anchors, size and round mask are put back when the game's is chosen. The addon menu is re-anchored by the drawer button, never reparented. Hiding the whole minimap reparents `MinimapCluster` | Per piece, a "which shows" choice (see [Minimap](#minimap)). All out of combat. Not yet confirmed in-game (4.1): the game's Edit Mode minimap size followed; Edit Mode showing two Minimap frames (the game's selection box over the empty `MinimapCluster` and Fettle's overlay); the game's pieces left behind at the top right when only some are hidden; the empty `MinimapCluster` not taking clicks (`EnableMouse(false)` while the map is Fettle's, put back after); hiding the game's border (`BorderTop`) not taking child pieces with it on clients that parent the zone text or addon menu to it; the expansion button's secure click opening the summary; no ADDON_ACTION_BLOCKED in combat, pet battle or vehicle with Fettle's expansion button shown (its secure button sits on the Minimap, which sits in Fettle's frame, so that chain is sized and anchored only out of combat); other addons moving the Minimap in combat may be blocked; zones with the game's other map; pet battle; vehicle |
| `ContainerFrameCombinedBags`, `ContainerFrame1` to `ContainerFrame13` (`NUM_CONTAINER_FRAMES`) | Bags | Reparented to a hidden frame (out of combat) so they never flash open. Nothing else: their events and functions stay the game's, so they keep their own state, and picking the game's bags puts each back under its old parent at once, with no reload. The bag functions (`ToggleAllBags`, `OpenAllBags`, `CloseAllBags`, `ToggleBackpack`, `OpenBackpack`, `ToggleBag`, `OpenBag`) are hooked with `hooksecurefunc` to open and close Fettle's window | The "Bags shown" choice: Fettle's (the default), the game's, both (one key opens both windows) or neither (the game's hidden and Fettle's never opened by the keys, so the bag keys open nothing). Left alone while another bag addon runs. `BankFrame` waits for the bank window (3.8). Not yet confirmed in-game (3.7: bag key, Shift+B, bag bar buttons, merchant, mailbox, bank, Esc, Esc in combat with Fettle's window open, combat, `/reload` with bags open; right-click use in combat; the template's `GetBagID` falls back to `parent:GetID()` and nothing on the tooltip or click path calls a ContainerFrame method on the plain parent frame) |
| `StatusTrackingBarManager`, `MainStatusTrackingBarContainer`, `SecondaryStatusTrackingBarContainer` (modern); `MainMenuExpBar`, `ReputationWatchBar`, `MainMenuBarMaxLevelBar` (classic-style); whichever exist, by name | DataBars | Each is reparented to a hidden frame of Fettle's, out of combat, keeping its events (the minimap and bags pattern), so choosing the game's again puts each back under its old parent without a `/reload`; a secure `SetParent` hook notes where the game moves a hidden one and hides it again after combat. The managed-frame containers are not touched (no `RemoveManagedFrame` call, which would run the game's layout code as Fettle's) | One "Bars shown" choice (Fettle's, the game's, both, neither) for all of them: on modern clients the two containers carry whichever bars the game tracks (XP, reputation, honor and others), so they can't be hidden one bar at a time. Fettle's by default. On classic-style clients the game's XP and reputation bars are children of `MainMenuBar`, so hiding the game's action bar (ActionBars) hides them too. Not yet confirmed in-game (4.3): the game's bars gone at login and after a `/reload`, in and out of combat; back at once on "The game's" (and after combat when picked in combat); Edit Mode open and close with them hidden (the game's own Edit Mode selection for its status bars hidden with them, no taint or ADDON_ACTION_BLOCKED); a gap left where the game's bar was in its bottom managed stack (`UIParentBottomManagedFrameContainer`), if the client keeps the status bars there; vehicle and pet battle (Fettle's bars hide on the pet battle events and come back after; a `/reload` in a pet battle keeps them hidden); a bar setting changed, "Bars shown" changed and a profile switch in combat (no ADDON_ACTION_BLOCKED); a cinematic; level-up to 60 with Hide at the highest level on |
| `MicroMenu`, `BagsBar` | DataBars (4.4) | **Blizzard's micro and bag buttons are reparented into Fettle's bar, not rebuilt**, so opening talents or the spellbook never runs from addon code | |

### Coexistence with standalone and other addons

- If standalone Chinwag, Huddle or Larder is enabled, Fettle keeps its matching module off and offers the migration above. Two copies of the same feature never run together.
- The Bags module checks `Wizard.Overlap("Bags")` at load and again at login (an addon that loads after Fettle). While one runs it hooks no bag keys and leaves the game's bags alone, and its settings page names the addon and says to switch one of the two off.
- The wizard names a running addon that does a part's job (`Wizard.OVERLAPS`: bag addons such as Bagnon, AdiBags, Baganator, Combuctor and LiteBag, bar, unit frame and raid frame addons, ElvUI) and suggests leaving that part off or switching the other addon off. The list covers parts that are not built yet, so they are flagged as soon as they ship.
- Questie: the tracker skin restyles Blizzard's objective tracker, which Questie writes into, so Questie keeps working. Quest map pins live on Blizzard's world map, which Fettle restyles but does not move or rescale.
- Attune: no overlap.
- Clique works on Fettle's group frames (see click-casting below).

## Combat and secret values

The Forever client has the full set of modern secret values (checked in the `forever` branch of Gethe/wow-ui-source, 2026-11-23). In combat and in restricted content, many values come back as secrets that addon code may display but must not compare, do arithmetic on, or use as table keys. Some calls go further and **raise an error** from addon code when the data is restricted (all aura calls marked `RequiresUnitAuraAccess`), which is what bit Larder 0.1.2.

Known secret sources this design has to live with:

| Data | API | When secret |
| --- | --- | --- |
| Health | `UnitHealth` always; `UnitHealthMax` when restricted | combat, restricted content |
| Power, combo points | `UnitPower`, `UnitPowerMax` | per power type (`C_Secrets.GetPowerTypeSecrecy`); Fettle tests each value with `issecretvalue` |
| Auras | `C_UnitAuras.*`, `UNIT_AURA` payload | when auras are restricted; some calls error instead |
| Casts | `UnitCastingInfo` / `UnitChannelInfo`: every return except the never-secret ones (`isTradeskill`, `castBarID`, `delayTimeMs`, empower info), so "is casting?" is checked with those; `UnitCastingDuration` | when casts are restricted |
| Range | `UnitInRange` | always |
| Identity | `UnitName`, `UnitClass`, `UnitGUID`, `UnitGroupRolesAssigned`, `UnitIsUnit` | when unit identity or comparison is restricted |
| Cooldowns | spell and action cooldown getters | when cooldowns are restricted |

Rules every module follows (enforced in review and by the checks in [Testing](#testing)):

1. **Pass secrets straight to widgets.** `StatusBar:SetMinMaxValues` / `SetValue`, `FontString:SetText` and `Region:SetAlphaFromBoolean` accept secret values from addon code. Health and power bars feed `UnitHealth`/`UnitHealthMax` directly into the bar, never into Lua maths.
2. **Never read geometry or values back from a frame that was given a secret.** Setting a secret attaches a secret "aspect" to the widget, after which `GetValue`, `GetAlpha` and positions of anything anchored to it (for example a heal-prediction overlay on the health bar's fill) come back secret. Layout code works from our own stored numbers only.
3. **Never branch on a value that may be secret.** Check `issecretvalue(v)` before any comparison, string operation or table lookup, and have a display-only fallback. Class colours and role icons check identity first and fall back to a neutral colour and no icon.
4. **Auras: the secrecy check picks the path.** `C_Secrets.ShouldAurasBeSecret()` / `ShouldUnitAuraIndexBeSecret` decide *how* auras are used, not whether: when auras are secret (in combat), aura calls are **display-only** (Linus, 2026-11-23) and only hand icons, durations and dispel colours straight to widgets, never reading spell, name or ID for logic; when they are not secret, normal logic is allowed. When `UNIT_AURA`'s `updateInfo` is secret, fall back to a full redraw instead of diffing instance IDs. The aura probe (roadmap 1.4) proves this in-game before any aura module is built. **If the probe finds the display calls raise errors from addon code** (as `GetAuraDataByIndex` did for Larder), items 2.9, 3.4 and 3.5 fall back to out-of-combat only, or are dropped, and this doc is updated.
5. **Never write fields on Blizzard frames** and never replace Blizzard functions. Use `hooksecurefunc`, our own frames, and reparenting to a hidden frame out of combat.
6. **Secure frames** (unit frames, action buttons, group headers, item buttons) are created and re-anchored only out of combat. Layout changes in combat are queued.
7. **pcall around formatting** of game text that may contain secrets (as Chinwag already does).

### What this means per area

**Range.** `UnitInRange` is always secret, so out-of-range fading uses `SetAlphaFromBoolean(inRange, 1, 0.4)` driven by `UNIT_IN_RANGE_UPDATE`, never `if inRange`. Action buttons use `C_ActionBar.EnableActionRangeCheck` and `ACTION_RANGE_CHECK_UPDATE`.

**Cast bars.** `StatusBar:SetTimerDuration` only takes secrets from Blizzard's own code, so Fettle sets `SetMinMaxValues(startMs, endMs)` from the (possibly secret) cast times and advances `SetValue(GetTime() * 1000)` in an `OnUpdate` that exists only while a cast is showing. Remaining-time text is shown only when the times are not secret. Channels drain only when the times are readable; with secret times a channel bar fills instead, since draining needs maths on the times. The "can't interrupt" shield uses `SetAlphaFromBoolean(notInterruptible, ...)`. An interrupted or failed cast the bar was showing stays up in the `bad` colour with the word for 0.4 s, then fades over 0.4 s (a stop event after it doesn't cut it short; a new cast replaces it at once; a failed attempt with no cast showing, or during another cast, shows nothing). Which cast an interrupt or failure belongs to is decided by its castGUID when both are readable, otherwise by whether the unit is still casting. A channel stop that names an interrupter, and an empower stop with `complete == false`, also count as interrupted when those values are readable (on enemies in combat they may be secret, and the bar then just hides). Empowered casts with readable stage lengths (`GetUnitEmpowerStageDuration`) get a mark at the end of each stage (the last one where the hold begins), placed again when the bar is resized; with secret times there are no marks.

**Class power.** Combo points (rogues, and druids while their power is energy), holy power, soul shards, chi (Windwalker), arcane charges (Arcane) and essence get their own movable frame under the player frame. When `UnitPower` and `UnitPowerMax` for that power type are both readable (`issecretvalue`) they are drawn as pips, one per point, in whole pixels across the stored width; otherwise as one bar given the count and maximum as they are, with dividers only when the maximum is readable. Hidden for classes without one (which register no events), while the maximum is readable and 0, and in a vehicle with its own player frame. Which power shows is worked out again only on form, spec, display-power, vehicle and loading-screen events; `UNIT_POWER_FREQUENT`, `UNIT_MAXPOWER` and `UNIT_POWER_POINT_CHARGE` are acted on only for the power shown, so energy and mana ticks cost nothing. The game's own class power bars (`RogueComboPointBarFrame`, `PaladinPowerBarFrame` and the like) are hidden by default while this frame shows: they stop listening and move to a hidden parent, since the game's player frame calls `Setup` and `Show` on them again after a loading screen or a vehicle (to confirm in game). Not covered yet: death knight runes, stagger, essence regeneration between pips and charged combo points shown differently.

**Healer tools.** Possible in combat, subject to the aura probe:

- Health, absorbs and incoming heals (`CreateUnitHealPredictionCalculator`, `UnitGetDetailedHealPrediction`, `UnitGetTotalAbsorbs`), fed straight to bars that are anchored to our own stored sizes, not to the health bar's fill.
- Dispellable debuffs highlighted and coloured by dispel type (`GetAuraDispelTypeColor` with a colour curve).
- Your own buffs versus others', and Blizzard's raid-relevant aura filters, as icons with durations.
- Range fading, role icons (identity permitting), ready check, raid target markers, dead/offline states, aggro highlight where threat is readable.

Not possible in combat: placing a specific spell (for example your Renew) in a fixed corner, or counting a specific buff, because the aura's spell is secret. A feature that silently stops in combat is worse than not having it, so Fettle doesn't offer it.

**Click-casting.** Blizzard's Click Bindings run inside `SecureUnitButton_OnClick`, so every Fettle unit, party and raid button that inherits `SecureUnitButtonTemplate` gets them with no extra code. Fettle also registers its buttons in `ClickCastFrames` and uses Clique's `ClickCastHeader` snippet in the group header, so Clique works too, including on buttons the header creates in combat.

**Vehicles.** The player and pet buttons set `toggleForVehicle`, so the secure code sends their clicks to the vehicle and the player whenever the player has a vehicle UI (`UnitHasVehicleUI`). What they show follows the game's own frames: while `UnitHasVehiclePlayerFrameUI("player")` is true the player frame shows the vehicle (with no level) and the pet frame the player, otherwise their own units. In the rare seat with a vehicle UI but no vehicle frame, clicks and display can differ, as in the game's frames. Both units' events are registered with `RegisterUnitEvent(event, unit, partner)`, and events for the unit not shown are ignored. `UNIT_ENTERED_VEHICLE`, `UNIT_EXITED_VEHICLE` (player) and `VEHICLE_UPDATE` re-check, and a reload in a vehicle shows it at once. The player cast bar follows the same rule and shows the vehicle's casts. Not yet: hiding the pet frame when `UnitInVehicleHidesPetFrame("player")`, and colours for vehicle power types (they use the mana colour).

**Group frames.** Built on `SecureGroupHeaderTemplate` (`groupBy = "ASSIGNEDROLE"` or `"GROUP"`), with all 40 buttons pre-spawned out of combat and `initialConfigFunction` setting up anything created in combat. The header shows and hides its own buttons as people join and leave, so people joining mid-fight get working frames; the header itself is shown per group type with a state driver. `RegisterUnitWatch` is used only for single unit frames (target, focus, pet).

The party frames (3.1, `Fettle_Group`) are one such header with `showParty` (never `showRaid`), `showPlayer` and `showSolo` from the settings, `groupBy = "ASSIGNEDROLE"` (tanks, healers, damage) or party order, and `point`, `xOffset` and `yOffset` from the growth and spacing settings. Its state driver is `[group:party,nogroup:raid] show; hide`, with `[nogroup] show` added while "show your frame when you are not in a group" is on. Its five buttons are made out of combat when the module loads (shown alone with `startingIndex` -3, then back to 1); the `initialConfigFunction` snippet sizes a button, sets `*type1` target and `*type2` togglemenu and calls the header's `InitButton` (`CallMethod`), which draws it (`Fettle_Group/Button.lua`) and puts it in `ClickCastFrames`; its `RegisterForClicks` waits for combat to end. A button follows its unit through `OnAttributeChanged` ("unit") and registers that unit's events only. The header sits inside a plain mover frame the size of five buttons, which Edit Mode moves (and scales). Each button shows health and power (straight to the bars), name, class colour, a role icon and the raid marker (both only when readable), and Offline, Dead or Ghost. Range fading waits for 3.5. An idea still to try: `PingableUnitFrameTemplate` on the party and raid buttons (the game's template that lets pings target a unit frame), if the client offers it to addon frames.

The raid frames (3.2, `Fettle_Group/Raid.lua`) are **eight headers of five**, one per raid group, inside one Edit Mode mover. Each has `showRaid` only (never party or alone; you are one of the raid's members, so you always show), `unitsPerColumn` 5 and `maxColumns` 1, and the state driver `[group:raid] show; hide` (the party header's `nogroup:raid` keeps the two apart). The two sortings use the same eight headers:

- **By group:** header *i* has `groupFilter` "*i*", no `groupBy`, `sortMethod` INDEX. Group *i* is always block *i*, so an empty group leaves its block empty (a mythic raid in groups 1 to 4 fills the first line).
- **By role:** every header has `groupFilter` "1,...,8", `groupBy = "ASSIGNEDROLE"` with `groupingOrder` TANK,HEALER,DAMAGER,NONE, and its own `startingIndex` (1, 6, 11, ... 36): each lists the whole raid in the same role order and shows its own five of that list, so the blocks fill in order with no gaps.

**Why eight headers rather than one header with `groupBy`:** a single header lays its columns out by count (`unitsPerColumn`), so in group order a group of three is followed straight away by the next group's members in the same column, and its columns can only grow one way, so "groups per line" (wrapping to a new row or column) is impossible. Eight headers with the `startingIndex` slices give real per-group blocks by group, a gap-free list by role, and one grid layout for both, with exactly 40 buttons. The cost is that each header works out the whole roster on each change (eight times 40 entries, in the game's secure code). Switching between the two sortings is a settings change, so it waits for combat to end like any other.

Each header's five buttons are made out of combat when Fettle's raid frames are on (at load, or when they are picked later): with `groupFilter` cleared and `showRaid`, `showParty`, `showSolo` and `showPlayer` on, a `startingIndex` of -3 makes five whoever is there; then its real attributes go back. With the game's raid frames chosen, no raid buttons are made. A hidden header makes no buttons (the game's header only works while it can be seen), so with the whole UI hidden (Alt+Z) a header counts as done only once its fifth button exists, and the mover's `OnShow` tries again out of combat. The same `initialConfigFunction` and `Button.lua` serve party and raid buttons (a button knows its kind and follows `party` or `raid` settings). The layout settings are button width and height (72 by 36 by default, smaller than the party's 120 by 44), space between frames and between groups, which way the frames in a group line up (the party's four directions) and groups per line: frames lining up downwards or upwards put groups side by side in rows that stack the same way, sideways frames stack the groups in columns. Each block is pinned to the mover's corner the frames grow from (top left, bottom left for upwards, top right for leftwards). A raid button shows health (power off by default), a name cut to six letters by default (UTF-8 aware, and only when the name is readable: a secret name shows whole and the button's edge cuts it), class colour (the theme's colour when secret), Offline, Dead or Ghost, a role icon, the raid marker and the leader's crown (`UnitIsGroupLeader`, on `PARTY_LEADER_CHANGED`), each icon only when readable. The mover's default place is top left at x 240, y -200: right of the party frames' place (they never show at once) and clear of the game's raid tools panel (top left at -7, -140, about 200 px wide when open). The Healer preset puts it low in the middle, the Tank preset higher at the top left (240, -120).

**Player buffs.** Built on `SecureAuraHeaderTemplate`, which also makes right-click cancel work in combat. Its internal `OnUpdate` is an accepted exception to the no-polling rule.

**Bags.** Each slot is the game's own container item button (`CreateFrame("ItemButton", name, parent, "ContainerFrameItemButtonTemplate")`), the pattern Bagnon uses on retail: its parent is a frame per bag with `SetID(bag)` and the button has `SetID(slot)`, so the game's own click, drag and tooltip code finds the item and right-click uses it in and out of combat. Fettle writes no field on these buttons and calls none of the template's methods that store values (such as `SetBagID`): the game's click code reads the button's fields, and a value written by addon code would make the click count as the addon's, which the game refuses in combat. What Fettle draws (count, item level, quality border, junk coin, new-item glow, search dimming) are its own regions on an overlay, kept in a table of its own. Buttons are made only while Fettle's bags are in use (not for the game's, Neither, or while another bag addon runs), and made and laid out out of combat only: a bag that changes size in combat, or a window first opened in combat (the module loaded in combat), is laid out when combat ends, and until then the window opens and draws the slots it has. The window itself is a plain kit frame, made whenever it is first needed. Opening and closing the window, and drawing, work in combat (the buttons are not protected frames; to confirm in game). The bag keys are followed with post-hooks: one key press can run several bag functions inside each other, the outermost is heard last and decides, and "toggle" is taken from the window's state before the press (the first hook heard at that `GetTime()`). A merchant, bank or mailbox closes the window only if it opened it, as the game does. When Fettle's window closes (its close button and Esc both just hide it), the game's container frames still marked open under the hidden parent are hidden too, so the game doesn't think its bags are open: they were never visible there, so neither their `OnShow` nor their `OnHide` runs and no game code or field is touched. Calling `CloseAllBags` from addon code instead would run the game's bag code tainted. With both windows shown, Fettle's starts further left so it doesn't cover the game's. The window is a kit window dragged by its title and saved where it was left (`point`, as Huddle saves its window), not an Edit Mode frame: it is opened and moved often, by hand. Item data is not secret today; the module still reads it through an `issecretvalue` check and never compares a secret (junk needs a readable `hasNoValue == false`), and item cooldowns (`C_Container.GetContainerItemCooldown`) are in the secrets lint like action cooldowns. A secret item cooldown is handed to `SetCooldown` as it is, inside `pcall`: on clients that refuse secret times there the swipe is cleared rather than left from an earlier item. Gear not yet in the item cache gets its item level from one redraw 0.2 s after `GET_ITEM_INFO_RECEIVED`. Selling junk uses `C_Container.UseContainerItem` on grey items with a price, four every 0.25 s, out of combat only, stopping if combat starts or the merchant closes. Sorting (3.8) uses `C_Container.SortBags` and `SortBankBags` rather than moving items one at a time.

**Tooltips.** Styling and extra lines go through `TooltipDataProcessor` post-calls; GameTooltip's own backdrop code is not replaced. Item level of other players needs inspection, which only runs out of combat and is throttled.

**Minimap.** See [Minimap](#minimap): every change to the game's `Minimap` frame waits for the end of combat, and the player position is read only through `pcall` and `issecretvalue`.

**World map.** Restyled and given coordinates, but not moved or rescaled by code (a known taint source); a smaller map uses Blizzard's own windowed map mode.

### Probe findings

The secrets probe (`Fettle_Probe`, roadmap 1.4, never shipped) answers what the API docs can't. To run it: install the `Fettle_Probe` folder, `/probe` once out of combat, `/probe auto`, then fight in the open world, a dungeon and a raid; `/probe show` gives a report to copy back. Findings land here.

From the API docs alone (2026-11-23), before any in-game run:

- All `Cooldown` time setters (`SetCooldown`, `SetCooldownDuration`, `SetCooldownFromExpirationTime`, `SetCooldownFromDurationObject`) refuse secrets from addon code; only the draw toggles (`SetDrawSwipe` and friends) take them. Aura timers in combat therefore need a non-secret duration object from `C_UnitAuras.GetAuraDuration`, which only works if `auraInstanceID` itself is readable. Pending probe.
- Textures accept secrets in `SetTexture`, `SetAtlas`, `SetVertexColor`, `SetVertexColorFromBoolean` and `SetAlphaFromBoolean` (`SetAlpha` only on some region types), so aura icons and dispel colours can be drawn from secret data.
- `C_ActionBar.EnableActionRangeCheck` only takes secrets from Blizzard code; it is called with plain slot numbers, which is fine.

In-game results: pending Linus's runs (roadmap 1.4b). Until then, modules that depend on these answers (2.7, 2.9, 2.14, 3.4, 3.5) wait.

## Modules

Each module lists **own** (Fettle builds its own frames) or **skin** (Fettle restyles Blizzard's frames), its settings scope, and its memory budget with everything on.

| Module | Own / skin | Scope | Memory | Contents |
| --- | --- | --- | --- | --- |
| Chat | own | global | 600 KB* | Everything Chinwag does: account-wide windows and tabs, whisper pop-outs, history, copy, links, input box placement |
| LFG | own | global | 200 KB | Everything Huddle does: filterable, sortable LFG list, listing page, note box |
| Larder | own | character | 100 KB | Larder HP/MP/Buff macros, bandage fallback, No XP buff reminder |
| Units | own | profile | 250 KB | Player, target, target-of-target, focus, pet; cast bars; class power; portraits optional |
| Group | own | profile | 400 KB | Party and raid frames (1 to 40), sorting by group or role, healer tools, click-casting |
| ActionBars | own | profile | 300 KB | Up to 8 bars, pet and stance bars, paging (stance, form, vehicle), keybind mode, range and usable colouring, cooldown text |
| Auras | own | profile | 100 KB | Player buffs and debuffs with durations, weapon enchants, right-click cancel |
| Bags | own | global | 400 KB | One combined bag and a bank window, search, item level and quality borders, sorting, categories, sell junk, Larder items highlighted. Replaces Bagnon |
| Minimap | own | profile | 100 KB | Square or round, clock, coordinates, mail and tracking indicators, gathers addon buttons into one drawer |
| Tooltip | skin | profile | 100 KB | Theme, class-coloured names, target-of, guild rank, item level, anchor to cursor or fixed spot, hide in combat option |
| DataBars | own | profile | 100 KB | XP (rested shown), reputation (standing colours, paragon, renown); micro menu and bag bar built from Blizzard's own buttons (4.4) |
| Skins | skin | profile | 150 KB | Quest tracker (Questie-safe), world map, character, talent and spellbook panels, loot and group roll frames, error and alert text |

\* Chat's budget excludes saved chat history, which grows with the history setting (up to 1000 lines per character).

### Minimap

`Fettle_Minimap` (roadmap 4.1, opt-in, load-on-demand, settings follow the profile). The game's `Minimap` frame is the only thing that can draw the map, so Fettle keeps it and gives it a home rather than building its own:

- **Fettle's frame.** `FettleMinimapHolder` moves in Edit Mode (`host:AddMovable`, top right by default). The game's `Minimap` keeps its parent and events; it is anchored to the centre of Fettle's frame (`ns.Anchor`), sized so it fills the frame in screen pixels whatever the scale of Fettle's frame (Edit Mode) or of the game's frames around it (the game's own minimap size), and masked square (`Interface\ChatFrame\ChatFrameBackground`) or round (`Textures\MinimapMask`) with `SetMaskTexture`; the map the game draws in some zones (`HybridMinimap`) is masked too when it loads. Secure hooks on its `ClearAllPoints` and `SetPoint` note where the game moves it and anchor it back after combat. Choosing the game's map puts back the anchors the game last gave it, its size and the round mask. A square shows a 1 px theme border, a round map a disc edge; the border is a piece of its own (Fettle's or the game's round border and compass).
- **Shape for other addons.** A global `GetMinimapShape()` answers `"SQUARE"` while Fettle's map is square and otherwise what answered before (another addon's, or `"ROUND"`). One the game itself defines (`issecurevariable`) is never replaced. Fettle's own minimap button is placed again when the shape changes, and LibDBIcon (through `LibStub`, when present) places again the addon buttons left on the minimap (`Refresh(name)`).
- **Pieces.** `ns.PIECES` lists the game's pieces by every name modern and classic-style clients use (globals or paths such as `MinimapCluster.IndicatorFrame.MailFrame`, read only). Each has a "which shows" choice: border, zoom, zone name, instance difficulty, clock, calendar, tracking, mail, the expansion button and the world map button all four (Fettle's, the game's, both or hidden); the map and the addon menu Fettle's, the game's or hidden (`noBoth`). The map has no "both" because there is only one `Minimap`. The addon menu has none because a copy would mean calling each addon's `registeredAddons` entry ourselves: its `func` is called with different arguments by the game's old and new menu systems, the game wraps the entries it builds from TOC lines, and a wrong guess sends clicks to the wrong place; so Fettle's addon menu is the game's own, moved. The world map button exists only on classic-style clients; where the game has none the piece is left off the page. Fettle's versions are on a frame of its own parented to `Minimap` (so it moves, scales and hides with it, on Fettle's frame or the game's): zone name coloured by `GetZonePVPInfo`, difficulty name from `GetInstanceInfo` in instances, a clock (24 or 12 hour, your computer's or the realm's time; click opens the game's clock settings), a calendar button with today's date that lights up with a pending invitation (`ToggleCalendar`), a tracking button whose menu lists `C_Minimap` tracking (or the older globals) and toggles it with `SetTracking`, a letter while `HasNewMail()` with the senders in its tooltip, the expansion and world map buttons as small secure buttons (`SecureActionButtonTemplate`, `type = "click"`, `clickbutton` = the game's button, which stays under Fettle's hidden frame; attributes and showing them only out of combat), so the game's own button does what it does and Fettle never calls `ToggleExpansionLandingPage` or `ToggleWorldMap`; the expansion button follows the game's button's `Show`, `Hide` and `SetShown` (secure hooks), and mouse-wheel zoom (only where the game's map has no wheel handler of its own; the wheel is given back when the game's zoom is chosen). Game values are read in `pcall` and checked with `issecretvalue`.
- **Coordinates.** `C_Map.GetBestMapForUnit("player")` then `C_Map.GetPlayerMapPosition`, five times a second from a ticker that runs only while the map shows and coordinates are on. No map, no position, a `(0, 0)` position, an error or a secret value all show nothing. The text is set only when it changes. The clock wakes once a minute, also only while shown.
- **Addon button drawer.** Children of `Minimap` named `LibDBIcon10_*` move (out of combat; a scan a second after each addon loads, at login and when the drawer opens) into a drawer that opens from a small button on the map, away from the nearer screen edge, `perRow` wide. A secure `SetPoint` hook puts a button back in its slot when LibDBIcon places it again. The settings page keeps any button on the minimap (`drawer.keep[name]`, profile), which puts it back with its old parent, anchors, strata and level and asks LibDBIcon to place it. Switching the drawer off gives every button back. Only other addons' buttons are ever moved; the game's frames never are. The game's addon menu (addon compartment) is anchored above the drawer button when it is Fettle's, never reparented.
- **Not yet.** In-game confirmation of the rows in the hiding table; buttons from addons that don't use LibDBIcon stay where they are; the drawer's list of buttons on the settings page is read when the page opens.

### Data bars

`Fettle_DataBars` (roadmap 4.3, opt-in, load-on-demand, settings follow the profile). Two bars of Fettle's own; on WoW Forever players level to 60 and buff food can raise XP, so the XP bar matters while levelling.

- **Frames.** Each bar (`FettleDataBars_xp`, `FettleDataBars_rep`) is a plain frame (never protected, so it is laid out and shown at any time, in combat too) that moves in Edit Mode (`host:AddMovable`). Inside it: a background, a lighter status bar behind the fill (rested XP), the fill, a 1 px theme border and centred text (`host:SetFont`, capped at the bar's height). The frame stays while there is nothing to show, so Edit Mode can still move it; only what it holds hides. It hides in pet battles, as the game's bars do, on `PET_BATTLE_OPENING_START` and `PET_BATTLE_CLOSE` (and `C_PetBattles.IsInBattle` when switched on), not with a state driver: registering one goes through the game's secure state driver manager, which is refused in combat, and settings, the "which shows" choice and profile switches can all apply in combat. The mock records `RegisterStateDriver` and `UnregisterStateDriver` called in combat as protected calls for every frame. Width, height and text are settings per bar, and each bar can be switched off on its own.
- **Places.** Side by side under Fettle's action bar 1 by default (the wizard's Damage layout: `BOTTOM` at x -120 and 120, y 1, 236 px wide each, which fills bar 1's 476 px). The Healer and Tank layouts put them at the top centre, XP above reputation (`TOP`, y -6 and -20), leaving the lower middle to the party and unit frames those layouts move there.
- **XP.** `UnitXP`, `UnitXPMax`, `GetXPExhaustion` and `IsXPUserDisabled`, each looked up when used and run in `pcall` (a missing or erroring call reads as nothing), every number checked with `issecretvalue` before maths. Rested XP is the lighter bar up to XP plus rested (stopping at the level's end) and, in the percent texts, "(25% rested)". Text: percent, value out of the total, what is left to go, value and percent, or none. The highest level comes from `IsPlayerAtEffectiveMaxLevel` when the client has it, else `GetMaxLevelForPlayerExpansion`, `GetMaxPlayerLevel` or `MAX_PLAYER_LEVEL`; `PLAYER_LEVEL_UP`'s new level is used for that event, since `UnitLevel` (and `IsPlayerAtEffectiveMaxLevel`) can still give the old answer: reaching the cap with it counts as the highest level on every client. At the cap or with XP gain off the bar hides ("Hide at the highest level", on by default), or shows full in the theme's dim colour saying so. With no readable numbers it hides either way.
- **Reputation.** The watched faction from `C_Reputation.GetWatchedFactionData`, or `GetWatchedFactionInfo` where that is missing or errors (a modern answer of nil means nothing is watched and is final); hidden while none is watched, and a faction ID of 0 counts as none for renown and paragon. The fill is the progress within the standing, in the game's standing colour (`FACTION_BAR_COLORS`, else the same values built in) and with the game's standing word (`FACTION_STANDING_LABEL<n>`, else English through `L`). Renown (`C_Reputation.IsMajorFaction`, `C_MajorFactions.GetMajorFactionData`, `HasMaximumRenown`) shows the level's progress and "Renown 7"; paragon (`IsFactionParagon`, `GetFactionParagonInfo`) takes over only once the standing or renown is capped (a renown faction still levelling stays renown), showing this round's progress, full while a reward waits; a threshold of 0 or `tooLowLevelForParagon` means no paragon. The top standing (`MAX_REPUTATION_REACTION`, else 8) is always capped, even when the client still gives it a range such as 42000 to 42999: without paragon it is a full bar naming the standing. Progress is kept between the standing's ends. Each only where the client has the calls.
- **Events, no polling.** XP: `PLAYER_XP_UPDATE` (player only), `UPDATE_EXHAUSTION`, `PLAYER_LEVEL_UP`, `ENABLE_XP_GAIN`, `DISABLE_XP_GAIN`, `PLAYER_UPDATE_RESTING`, `PLAYER_ENTERING_WORLD`. Reputation: `UPDATE_FACTION`, `PLAYER_ENTERING_WORLD`, and `MAJOR_FACTION_RENOWN_LEVEL_CHANGED` and `MAJOR_FACTION_UNLOCKED` where the client knows them (`C_EventUtils.IsEventValid`; registration in `pcall`). A bar that is off registers nothing. Each reader fills one table it keeps, so an update makes no garbage.
- **Tooltip.** Pointing at a bar shows the details (above a bar in the lower half of the screen, below one in the upper half): level, XP out of the total, what is left, rested XP and whether you are resting, XP gain off or the cap; the faction, its standing in its colour, progress, what is left, renown, a paragon reward waiting, and where to pick the faction. An open tooltip follows updates.
- **The game's bars.** One four-way choice, "Bars shown" (see the hiding table): the game's status bar containers carry every bar it tracks, so they hide together.
- **Not yet.** Noting the Well Fed XP bonus on the XP bar (it needs the buff's spell, which Larder finds from the buff's text); friendship factions show their raw standing; honor, azerite and artifact bars (they stay with the game's bars).

## Performance budget

Measured in-game with `C_AddOnProfiler` and `GetAddOnMemoryUsage` after `/reload`, standing in a city, and during a 5-minute dungeon run. `/fettle perf` prints the numbers per module; it calls `UpdateAddOnMemoryUsage` only when asked, because that call hitches.

| Measure | Budget |
| --- | --- |
| Memory, core only | under 250 KB |
| Memory, each module | see the module table |
| Memory, all modules on, after login | under 3.5 MB (excluding saved chat history; `Fettle_Options` counted separately, under 300 KB while open) |
| CPU while idle (nothing happening) | effectively zero: no `OnUpdate` running except Blizzard's secure aura header and, while a target-of-target exists, its 4-per-second poll |
| CPU in a 5-player dungeon pull | under 1% of frame time on average |
| Garbage | no per-event table allocations in hot paths (unit, aura, combat log events) |

How the code stays inside it:

- **Event-driven only.** No polling, with one exception: the target-of-target frame, for which the game sends no unit events (Blizzard polls it every frame); Fettle polls bars and status four times a second, only while that frame is shown. `OnUpdate` otherwise only for cast bar fill and short animations, removed when idle. Timers via `C_Timer` with throttles.
- **Unit events registered per unit** (`RegisterUnitEvent`) so a raid frame never wakes for other units.
- **Group frames' budget (3.2):** 45 buttons at most (5 party, 40 raid, the raid ones made only while Fettle's raid frames are on). Each button registers 5 unit events for its own unit (health, max health, name, connection, flags), plus 3 power events only while its power bar shows (off by default in a raid). A button that can't be seen (its header hidden, or the whole UI) ignores its unit events and group events and redraws in full on `OnShow`. A roster change redraws each button once: the header sets its buttons' units again on `GROUP_ROSTER_UPDATE`, which redraws them. As a safety net (in case the header doesn't set an unchanged token again when someone else is now behind it), Fettle's own `GROUP_ROSTER_UPDATE` handler redraws a shown button only when its unit's `UnitGUID` differs from the one it last drew, or either is secret (then always). Other group-wide events (roles, markers, `PARTY_LEADER_CHANGED`) walk the shown buttons that have a unit; a marker or leader change touches one icon each. Nothing runs per frame and no table is made per event; the headers' own roster work is the game's secure code. Memory and CPU in a 20 and a 40 player raid are to be measured in game for the PR.
- **Aura updates use `UNIT_AURA`'s `updateInfo`** when it is readable, a full redraw when it isn't.
- **Frame pools** for list rows, aura icons and bag slots; nothing created per event.
- **Reuse tables**, no string building in hot paths, cached globals as locals.
- **No big libraries.** The widget kit and serializer use client APIs; settings UI loads only when opened.
- Each module's PR records its measured memory and CPU in the PR description; a module that breaks its budget does not merge.

## First-run wizard

Pages in `Fettle_Options/Wizard.lua`, logic in `Fettle/Wizard.lua`. Opens on the first login on an account (after the takeover prompt had its turn, as the round 1 welcome did) and with `/fettle wizard` (`/fettle welcome` does the same). Up to five short pages; every page after the first has Skip, which leaves that part as it is. Nothing but the theme changes before Finish, and closing the wizard without Finish puts the theme back. Opening it again while it is open keeps its place. While saved settings are held (see migrations) it doesn't open and says why.

1. Welcome and what Fettle is.
2. Theme: every built-in and custom theme. The pick is used at once, so the wizard itself is the preview; Skip puts the old one back.
3. Parts: every module that is installed and can load, ticked as it is now (opt-in modules start off and say what they change). The list scrolls past 300 px, and each row is as tall as its note. A module a running standalone covers is left for page 5. When another addon that does the same job is running (`Wizard.OVERLAPS`: ElvUI, Bartender4, Dominos, ShadowedUnitFrames, Bagnon and others), the part says so and suggests leaving it off. Switching off a part that is loaded takes effect after a reload, and Finish says so.
4. Layout preset and profiles. Keep the frames where they are (the starting choice), or Damage (where Fettle's frames start), Healer (unit frames out to the sides and up, leaving the middle for group frames) or Tank (unit frames closer in); the party frames go lower centre for Healer, into the middle it leaves for group frames, and left of centre for Tank. A preset belongs to the Edit Mode layout in use (`FettleDB.presets[<layout>]`, like positions): each frame's preset place comes from `host:AddMovable(..., { presets })`, moves saved in that layout are reset, a frame with no saved position sits at its preset place, and Reset in Edit Mode goes back there. A new layout starts with the previous one's preset as it does with its positions. A tick makes a profile per role (Tank, Healer, Damage, copies of the active profile) and uses each for a role that has no profile yet (`Profiles.SetRole`); a role the player already gave a profile keeps it, and Finish says so. Exporting a profile with positions carries the preset, and importing with positions uses it.
5. Take over from Chinwag, Huddle or Larder, shown only when one is running: ticked, except ones the player said to keep before. Finish reads "Finish and reload" while one is ticked, and one left unticked counts as kept (the login prompt stops asking).

The wizard counts as seen once it opened (`FettleDB.welcomed`); closing it early doesn't bring it back. Without `Fettle_Options` it says so once and tries again quietly at later logins. A part no welcome offered yet (it was covered by a standalone on the first character) is offered on its own in a small prompt on a later login (`welcomeOffered`, `Fettle_Options/Welcome.lua`). A part switched off in the game's AddOns list is not offered.

## Testing

- Headless unit tests with `lua5.1` against one mocked WoW client, `tests/lib/wow.lua`, which loads addons from their real TOC files. The Larder and Huddle suites run each case against both builds of the module: the standalone (put together from its TOC as `tools/build.lua` does) and the Fettle module. The mock carries the world those modules need (bags, items, macros, auras, Looking For Group results, your listing, applicants), and their suites turn on strict frames, where only real widget methods exist. It includes a **secret value mock**:
  - Mocked secret APIs (`UnitHealth`, `UnitInRange`, `UnitCastingInfo`, `GetAuraDuration` and the aura getters) return opaque secret objects whose metatables error on arithmetic, concatenation, ordering comparisons and `tostring`.
  - Aura calls **raise errors** when auras are restricted, as the client does.
  - During chat lockdown, Looking For Group search results, your active entry (`GetActiveEntryInfo`) and applicants (`GetApplicantInfo`, `GetApplicantMemberInfo`) come back with secret fields.
  - Lua 5.1 cannot catch everything: `secret == 0` never reaches a metamethod and just returns false, and using a secret as a table key raises nothing. So a **lint step** (`tools/check_secrets.lua`) flags `==`/`~=` and table indexing on values that come straight from the known secret APIs, and review checks the rest.
- `luacheck` on everything.
- In-game test checklist per module PR (login, `/reload`, combat, Edit Mode open/save/revert, profile switch, spec change, group and raid, vehicle).
- Performance numbers recorded per PR (see above).

## Open questions

| Question | Owner | Blocks |
| --- | --- | --- |
| Final name | Linus | Rename (1.15) and the first public release (1.16) |

## Release and process

- One PR per roadmap item, each reviewed by an independent peer-review agent before it reaches Linus; author and reviewer iterate until both are satisfied.
- Fettle stays 0.x (CurseForge release type Beta) until every module in the roadmap has shipped once. Semantic versioning: features bump minor, fixes bump patch. Tags `fettle-vX.Y.Z`; standalone tags unchanged (`chinwag-vX.Y.Z`, `huddle-vX.Y.Z`, `larder-vX.Y.Z`).
- `Fettle/CHANGELOG.md` with headings `## X.Y.Z (date)`; every user-visible PR adds a plain-language entry.
- Every addon (Fettle, Chinwag, Huddle, Larder, SealBark) keeps its own `CHANGELOG.md`. New entries go under a `## X.Y.Z (unreleased)` heading at the top. The TOC `## Version:` is always the newest released version (before an addon's first release, the unreleased one). Version numbers change only in a release commit, `chore(<addon>): release X.Y.Z`, which bumps the TOC (and every `Fettle_*` TOC for Fettle) and dates the heading. `tools/release_check.lua` enforces the changelog rules in CI, and a pull request that changes a TOC version fails unless its title is `chore(<addon>): release X.Y.Z`. A new addon's first TOC is not a change, so the pull request that adds an addon can carry its unreleased version; a renamed TOC still counts. CI zips built for a pull request carry the last released version number while holding unreleased changes; only the release workflow's zips are releases.
- Releasing: after the release commit is on main, push an annotated tag `<addon>-vX.Y.Z` on it. `.github/workflows/release.yml` checks that the tagged commit is on main and that the tag, TOC and dated heading agree, builds that addon's zip and publishes a GitHub Release (a pre-release for 0.x) with the version's changelog section as notes; the CurseForge upload uses that zip. A tag push runs the workflow file of the tagged commit, so a tag on a commit from before the workflow existed is released by running "Release" by hand from the Actions tab with the tag. Tags on commits from before the build script (backfilled old releases) stay plain tags.
- CI is kept to as few minutes as it can: it runs on pull requests only (a branch is rebased onto the current main right before it is merged, so main gets the trees its PR tested), not for changes that only touch docs, READMEs or store texts, and a newer push cancels the older run. Pull requests are opened once their review is done, so most get one run. CI runs with a read-only token that is never stored in the checkout. The release workflow builds in a read-only job; only the publish job, which runs no code from the tagged tree, may write.
- CurseForge: `Fettle/CURSEFORGE.md` and `Fettle/DESCRIPTION.md`, screenshots of every module, MIT plus the "buy us a beer" line, copyright Iceberg Engineering AB, RaidSage-style icon.
- After each roadmap round: fresh, context-free review agents for a full project review (security, performance, reliability, code quality, accessibility/UX, cost, ops) to feed the next round.

## Renaming

Everything that carries the working name, to change in one PR when the final name is picked:

- Folder names `Fettle/`, `Fettle_Options/` and `Fettle_*/`, and the `## Title`, `## Dependencies` lines in every TOC.
- SavedVariables `FettleDB`, `FettleCharDB`. The rename is roadmap item 1.15, before the first public release, so no player settings need migrating.
- Slash command `/fettle`, import string prefix `!FTL1!`.
- `docs/fettle/`, tag prefix, CurseForge files, icon.
- Code uses the addon namespace (`local _, ns = ...`) and a single `ns.NAME` constant for display text, never the name as a literal.

## Build status

One row per part of Fettle, kept as each part's items merge. Item-by-item status lives in [ROADMAP.md](ROADMAP.md), which wins if the two ever disagree.

| Item | Status |
| --- | --- |
| Design doc and roadmap | Merged |
| Build script and CI zips | Merged |
| Secret value test harness | Merged |
| Aura and secrets probe tool | Merged |
| Probe in-game runs (Linus) | Not started |
| Core | Merged |
| Options (settings window, welcome) | Merged |
| Profiles: manage, per spec and role (2.10) | Merged |
| First-run wizard | Merged (2.12) |
| Edit Mode bridge | Merged |
| Chat (from Chinwag) | Merged |
| LFG (from Huddle) | Merged |
| Larder | Merged |
| Units | In progress (2.1 to 2.4, 2.15 and 2.16 merged) |
| Group (party/raid, healer tools) | Building (3.1 party frames and 3.2 raid frames merged) |
| ActionBars | Building (2.5, 2.6, 2.8 merged; 2.7 waits for probe 1.4b) |
| Bags | Building (3.7 merged: one window, search, quality and item level, sell junk, Bagnon detection; bank, sorting and categories are 3.8) |
| Auras | Not started |
| Minimap | Merged (4.1) |
| Tooltip | Not started |
| DataBars | Building (4.3 merged: XP and reputation bars; micro menu and bag bar are 4.4) |
| Skins | Not started |
