# Fettle: roadmap

Working name, see [DESIGN.md](DESIGN.md). One PR per item. Each PR is peer-reviewed by an independent agent before it reaches Linus, records its in-game memory/CPU numbers (modules only), and adds a changelog entry when it is user-visible. After each round: a full project review by fresh agents (security, performance, reliability, code quality, accessibility/UX, cost, ops) feeds the next round.

Status values: Not started, In progress, In review, Merged, Released. Items marked **(Linus)** need something from Linus.

## Round 1: foundation and ports (Fettle 0.1.0)

Goal: the core exists, the three addons we already have run as modules, existing users can switch over with their settings, and the standalone versions are built from the same source.

| # | Item | Depends on | Status |
| --- | --- | --- | --- |
| 1.1 | Design doc and roadmap | | Merged |
| 1.2 | Build script `tools/build.lua` (Fettle zip, standalone zips, `--install`) and a GitHub Actions job that attaches the zips to PRs and tags | | Merged |
| 1.3 | Test harness: secret value mock (opaque values, erroring aura calls), `tools/check_secrets.lua` lint, luacheck rules for Fettle folders | | Merged |
| 1.4 | Aura and secrets probe: a ready-made test addon with a `/probe` command that records which aura, range, cast, identity and Edit Mode calls error or return secrets, and dumps the results for pasting back. Linus runs it in open-world combat, a dungeon and a raid. Findings go into DESIGN.md. Not shipped | 1.3, **(Linus)** in-game runs | Merged |
| 1.5 | Core: module registry, load-on-demand loader (from `ADDON_LOADED`, failure reasons), `FettleDB`/`FettleCharDB` with defaults via metatables, module scope (profile / global / character) | 1.2 | Merged |
| 1.6 | Core: callback bus, combat queue, `/fettle`, host interface including `OnReady` | 1.5 | Merged |
| 1.7 | Core: theme system with RaidSage and Neutral themes | 1.6 | Merged |
| 1.8 | `Fettle_Options`: settings window and widget kit, module pages, AddOns-list stub | 1.7 | Merged |
| 1.9 | Core: Edit Mode bridge (overlays, positions per Edit Mode layout, saved on Edit Mode save or close, Blizzard's Revert also reverts, own Undo, combat lock, snapping) | 1.7, 1.8 | Merged |
| 1.10 | Shared standalone host; Larder as `Fettle_Larder`, standalone Larder built from it with `LarderCharDB` kept | 1.6, 1.8 | Merged |
| 1.11 | Huddle as `Fettle_LFG`; standalone Huddle built from it with `HuddleDB` kept, per-build binding names | 1.10 | Merged |
| 1.12 | Chinwag as `Fettle_Chat` (first standalone to ship the widget kit as `Shared/Kit.lua`); standalone Chinwag built from it with `ChinwagDB`/`ChinwagCharDB` kept | 1.10, Chinwag PR #12 merged | Not started |
| 1.13 | Coexistence and takeover: detect enabled standalones, keep overlapping modules off, offer migration (copy settings, disable standalone, reload) | 1.11 (Chat joins with 1.12) | Merged |
| 1.14 | `/fettle perf`: per-module memory and CPU readout | 1.5 | Merged |
| 1.15 | Rename to the final name (see [Renaming](DESIGN.md#renaming)), before the first public release so no player settings need migrating | **(Linus)** final name picked | Not started |
| 1.16 | Release 0.1.0 under the final name (CurseForge Beta: icon, description, screenshots) | 1.2 to 1.15 | Not started |

## Round 2: unit frames, action bars, auras, profiles (Fettle 0.2.0)

| # | Item | Depends on | Status |
| --- | --- | --- | --- |
| 2.1 | `Fettle_Units`: player and target frames (secret-safe bars), hiding Blizzard's | 1.3, 1.4, 1.9 | Merged |
| 2.2 | Units: target-of-target, focus, pet | 2.1 | Merged |
| 2.3 | Cast bars (player, target, focus) | 2.1 | In review |
| 2.4 | Class power and combo points (pips or segmented bar by secrecy) | 2.1 | Not started |
| 2.5 | `Fettle_ActionBars`: main and extra bars, paging (stance, form, vehicle), hiding Blizzard's | 1.3, 1.9 | Not started |
| 2.6 | ActionBars: pet and stance bars | 2.5 | Not started |
| 2.7 | ActionBars: range and usable colouring, cooldown text | 2.5, 1.4 | Not started |
| 2.8 | ActionBars: keybind mode | 2.5 | Not started |
| 2.9 | `Fettle_Auras`: player buffs and debuffs on the secure aura header, weapon enchants | 1.4, 1.9 | Not started |
| 2.10 | Profiles: per-character override, per-spec and opt-in per-role switching | 1.8 | Not started |
| 2.11 | Profiles: import/export strings with preview, validation and size cap | 2.10 | Not started |
| 2.12 | Full first-run wizard (theme, modules, layout preset, profiles, takeover) | 1.13, 2.10 | Not started |
| 2.13 | Release 0.2.0 | 2.1 to 2.12, 2.14, 2.15 | Not started |
| 2.14 | Units: target and focus buffs and debuffs (display-only in combat); then hiding the game's player and target frames can default to on | 2.1, 2.4, 1.4 | Not started |
| 2.15 | Units: vehicle swap (player frame shows the vehicle, `toggleForVehicle`), pet frame follows vehicle changes | 2.2 | Not started |
| 2.16 | Cast bars: "Interrupted" and "Failed" with a short fade, empower stage markers | 2.3 | Not started |

## Round 3: group frames and bags (Fettle 0.3.0)

| # | Item | Depends on | Status |
| --- | --- | --- | --- |
| 3.1 | `Fettle_Group`: party frames on the secure group header, hiding Blizzard's party and raid frames | 2.1 | Not started |
| 3.2 | Raid frames 1 to 40 (pre-spawned), sorting by group or role | 3.1 | Not started |
| 3.3 | Healer tools: heal prediction and absorbs | 3.2 | Not started |
| 3.4 | Healer tools: dispel highlight by type | 3.2, 1.4 | Not started |
| 3.5 | Healer tools: own-vs-others buffs, range fading, status icons | 3.2, 1.4 | Not started |
| 3.6 | Click-casting: Blizzard Click Bindings check, `ClickCastFrames` and Clique header support | 3.1 | Not started |
| 3.7 | `Fettle_Bags`: combined bag window, secure item buttons, search, quality and item level, sell junk, Bagnon detection | 1.8 | Not started |
| 3.8 | Bags: bank window, sorting (`C_Container.SortBags`) and categories | 3.7 | Not started |
| 3.9 | Release 0.3.0 | 3.1 to 3.8 | Not started |

## Round 4: everything else (Fettle 0.4.0)

| # | Item | Depends on | Status |
| --- | --- | --- | --- |
| 4.1 | `Fettle_Minimap`: shape, clock, coordinates, indicators, addon button drawer | 1.9 | Not started |
| 4.2 | `Fettle_Tooltip` (TooltipDataProcessor, throttled out-of-combat inspect) | 1.7 | Not started |
| 4.3 | `Fettle_DataBars`: XP and reputation bars | 1.9 | Not started |
| 4.4 | DataBars: micro menu and bag bar from Blizzard's own buttons | 4.3 | Not started |
| 4.5 | `Fettle_Skins`: quest tracker (Questie-safe) | 1.7 | Not started |
| 4.6 | Skins: world map (theme, coordinates, windowed mode; no moving or scaling) | 4.5 | Not started |
| 4.7 | Skins: character panel | 4.5 | Not started |
| 4.8 | Skins: talent panel | 4.5 | Not started |
| 4.9 | Skins: spellbook | 4.5 | Not started |
| 4.10 | Skins: loot and group roll frames | 4.5 | Not started |
| 4.11 | Skins: error and alert text | 4.5 | Not started |
| 4.12 | Release 0.4.0 | 4.1 to 4.11 | Not started |

## Round 5: towards 1.0

Filled in from the project review after round 4 and from player feedback. Expected: localisation-ready strings, an accessibility pass (font scaling, colour-blind friendly dispel colours), and 1.0.0 once every module has run a full release cycle without open bugs.
