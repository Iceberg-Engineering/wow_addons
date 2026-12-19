# Fathom: roadmap

See [DESIGN.md](DESIGN.md). One PR per item. Each PR is peer-reviewed by an independent agent before it reaches the maintainer, records its in-game memory/CPU numbers (modules only), and adds a changelog entry when it is user-visible. After each round: a full project review by fresh agents (security, performance, reliability, code quality, accessibility/UX, cost, ops) feeds the next round.

Status values: Not started, In progress, In review, Merged, Released, and Folded (the item's work moved into the item it names). Items marked **(maintainer)** need something from the maintainer.

## Release 0.1.0 (Beta)

Fathom ships as one first release: **0.1.0, CurseForge release type Beta**, holding everything in rounds 1 to 4 (2026-11-24). It replaces the four planned releases 1.16 (0.1.0), 2.13 (0.2.0), 3.9 (0.3.0) and 4.12 (0.4.0), which are kept below, marked Folded. Later releases (0.1.1 and on) get a row in the table below. Releases after it get their version when they are planned; until then the round headings carry no version.

| # | Item | Depends on | Status |
| --- | --- | --- | --- |
| 0.1.0 | Release Fathom 0.1.0 under the final name, CurseForge release type Beta. A release commit `chore(fathom): release 0.1.0` dates the changelog heading (the TOCs already say 0.1.0), then **(maintainer)** pushes the annotated tag `fathom-v0.1.0` on it, which builds `Fathom-0.1.0.zip` and a GitHub pre-release; CurseForge listing from `Fathom/CURSEFORGE.md` and `Fathom/DESCRIPTION.md`, with the icon and the screenshots listed there. Happens after the maintainer's in-game pass. Items that wait for the probe runs (1.4b: 2.7, 2.9, 2.14, 3.4, 3.5) are in it if they are merged by then; **(maintainer)** decides whether the release waits for them | Rounds 1 to 4 (1.2 to 1.15, 2.1 to 2.25 except 2.13, 3.1 to 3.8, 4.1 to 4.11; the probe-bound items as above), every "Before the first release" follow-up (R1.1 to R1.10, R2.1 to R2.11, R3.1 to R3.13), and the in-game pass (R2.8, R3.12) | Released 2026-11-25 (tag `fathom-v0.1.0` on #180, uploaded to CurseForge); screenshots (R1.10) follow later |
| 0.1.1 | Release Fathom 0.1.1 (CurseForge Beta): dark text on accent fills without the outline (#181), and the chat channel list cut to the channels Forever has, with rejected channel names no longer retried (#182). A release commit `chore(fathom): release 0.1.1` sets the TOC and dates the changelog heading, then **(maintainer)** pushes the annotated tag `fathom-v0.1.1` on it | 0.1.0 | Released 2026-11-26 (tag `fathom-v0.1.1` on #183) |
| 0.2.0 | Release Fathom 0.2.0 (CurseForge Beta): a minor release, since it adds a feature (5.11, the gold coin on the quest reward that sells for the most). Also holds the settings search keeping focus (#184), the dispel highlight error at login (#185) and chat lines keeping their channel and sender in a boss fight (#186). A release commit `chore(fathom): release 0.2.0` sets the TOCs and dates the changelog heading, then **(maintainer)** pushes the annotated tag `fathom-v0.2.0` on it | 0.1.1 | Released 2026-11-28 |
| 0.3.0 | Release Fathom 0.3.0 (CurseForge Beta): a minor release, since it adds features: three Quality of life helpers (5.12 one key for dialogues, 5.13 fishing with catch sessions, 5.14 keys on the cooldown manager, with a key text size per row), a key text size for each action bar, the chat part's standalone named Hubbub, and part names in the same style. A release commit `chore(fathom): release 0.3.0` sets the TOCs and dates the changelog heading, then **(maintainer)** pushes the annotated tag `fathom-v0.3.0` on it | 0.2.0 | Released 2026-11-30 |
| 0.4.0 | Release Fathom 0.4.0 (CurseForge Beta): a minor release, since it adds features: in Bags, the bank as one grid and bank bag slots on WoW Forever (5.15), bag slots in the bag window, the All characters window and the gold tooltip; item counts on all characters in tooltips; the shot timer in Units; the Purchases switch of one key for dialogues; Larder's clickable group buff reminder; and, as fixes, chat tab names held inside their tabs and faded lines kept faded when a whisper tab is added. A release commit `chore(fathom): release 0.4.0` sets the TOCs and dates the changelog heading, then **(maintainer)** pushes the annotated tag `fathom-v0.4.0` on it | 0.3.0 | Released 2026-12-14 |

## Round 1: foundation and ports

Goal: the core exists, the three addons we already have run as modules, existing users can switch over with their settings, and the standalone versions are built from the same source.

| # | Item | Depends on | Status |
| --- | --- | --- | --- |
| 1.1 | Design doc and roadmap | | Merged |
| 1.2 | Build script `tools/build.lua` (Fathom zip, standalone zips, `--install`) and a GitHub Actions job that attaches the zips to PRs and tags | | Merged |
| 1.3 | Test harness: secret value mock (opaque values, erroring aura calls), `tools/check_secrets.lua` lint, luacheck rules for Fathom folders | | Merged |
| 1.4 | Aura and secrets probe: a ready-made test addon with a `/probe` command that records which aura, range, cast, identity and Edit Mode calls error or return secrets, and dumps the results for pasting back. Not shipped. (The in-game runs are 1.4b.) | 1.3 | Merged |
| 1.4b | **(maintainer)** runs the probe in open-world combat, a dungeon and a raid and pastes the report back; the findings go into DESIGN.md (Probe findings) | 1.4 | Open world done (auras closed to addon code in combat); dungeon and raid runs still wanted |
| 1.5 | Core: module registry, load-on-demand loader (from `ADDON_LOADED`, failure reasons), `FathomDB`/`FathomCharDB` with defaults via metatables, module scope (profile / global / character) | 1.2 | Merged |
| 1.6 | Core: callback bus, combat queue, `/fathom`, host interface including `OnReady` | 1.5 | Merged |
| 1.7 | Core: theme system with RaidSage and Neutral themes | 1.6 | Merged |
| 1.8 | `Fathom_Options`: settings window and widget kit, module pages, AddOns-list stub | 1.7 | Merged |
| 1.9 | Core: Edit Mode bridge (overlays, positions per Edit Mode layout, saved on Edit Mode save or close, Blizzard's Revert also reverts, own Undo, combat lock, snapping) | 1.7, 1.8 | Merged |
| 1.10 | Shared standalone host; Larder as `Fathom_Larder`, standalone Larder built from it with `LarderCharDB` kept | 1.6, 1.8 | Merged |
| 1.11 | Huddle as `Fathom_LFG`; standalone Huddle built from it with `HuddleDB` kept, per-build binding names | 1.10 | Merged |
| 1.12 | Hubbub as `Fathom_Chat` (on the shared widget kit); standalone Hubbub built from it with `HubbubDB`/`HubbubCharDB` kept | 1.10, R1.1, R1.11, Hubbub PR #12 merged | Merged |
| 1.13 | Coexistence and takeover: detect enabled standalones, keep overlapping modules off, offer migration (copy settings, disable standalone, reload) | 1.11 (Chat joins with 1.12) | Merged |
| 1.14 | `/fathom perf`: per-module memory and CPU readout | 1.5 | Merged |
| 1.15 | Rename to the final name with `lua5.1 tools/rename.lua` (see [Renaming](DESIGN.md#renaming)), before the first public release. Settings aren't kept by default (the maintainer is the only tester): with `--migrate` and the saved files copied to the new folder name by hand, they move to the new names at the first login | **(maintainer)** final name picked, R4.7 | Merged |
| 1.16 | Release 0.1.0 under the final name (CurseForge Beta: icon, description, screenshots). Folded into [Release 0.1.0 (Beta)](#release-010-beta) | 1.2 to 1.15 (not 1.4b), R1.1 to R1.10 | Folded |

## Round 1 review follow-ups

From the round 1 project review (2026-11-24; it covered security and reliability, performance and cost, code quality and ops, accessibility and UX). Ids in brackets are the review's finding ids. Each item opens with what players or the maintainer get; the technical list follows. <!-- rename: keep -->

Items in the first table block the first release, [0.1.0](#release-010-beta). The second table can follow the release; its items are tied to 1.12 or round 2. Low findings not listed here (SR-8, PERF-09, PERF-11, PERF-13, Q13) are deferred; SR-8 goes with 2.11.

**Before the first release**

| # | Item | Depends on | Status |
| --- | --- | --- | --- |
| R1.1 | Fathom keeps working if its saved settings get damaged or one part of it breaks. Core event handlers run protected; `DB.Init` repairs saved sections of the wrong shape; logout keeps the settings of modules that didn't load this session; the spec is read again when it becomes known after login [SR-1, SR-2, SR-3, SR-7] | | Merged |
| R1.2 | The switch-over offer only offers what Fathom can really load, and the group finder never trips over hidden values. Takeover checks the module is loadable; LFG secret checks on search results, and the secrets lint learns `C_LFGList` [SR-4, SR-5, Q10] | | Merged |
| R1.3 | A new player isn't surprised. A one-line welcome pointing at `/fathom`; modules that change how the game behaves (LFG replacing the game's panel, Larder's macros, and unit frames, which goes beyond the finding now that 2.1 and 2.2 are in) start off and are switched on from a prompt, until the wizard (2.12) exists. Players who take over from standalone Huddle or Larder keep those on [UX-01] | | Merged |
| R1.4 | The settings window lists only what you have and says plainly what each thing does. Only installed modules listed, status words fixed, Huddle and Larder pages in Fathom's window, one name for the group finder, clearer combat messages, and the contrast and wording fixes. With only installed modules listed, the General page fits the window, so the scrollbar can wait for R1.11 [UX-04, UX-06, UX-11, UX-14 to UX-18, UX-23] | | Merged |
| R1.5 | Larder finds the XP buff on every client language and shows the right version. XP buff by spell ID; About shows Fathom's version inside Fathom, and the build checks that every `Fathom_*` TOC version equals Fathom's [UX-02, Q7, UX-10] | | Merged |
| R1.6 | The group finder list stays smooth with many groups and shows non-Latin names. Cache rows and repaint only what is visible; a ticker instead of a per-frame `OnUpdate`; the game font for player-written text (Cyrillic, Greek and others) [PERF-01, PERF-10, UX-09] | | Merged |
| R1.7 | The standalone Huddle and Larder can't drift from Fathom without a test failing. One host contract suite, run against both the Fathom and the standalone hosts, including theme token and combat queue parity [Q1, Q9 tests] | | Merged |
| R1.8 | Releases are one step and always match their changelog. A tag builds a GitHub Release with the zip after checking that tag, TOC version and changelog heading agree; Larder tags `larder-v0.1.0` to `larder-v0.2.0` backfilled; unreleased changelog headings say "(unreleased)"; version numbers only change in release commits; CI permissions narrowed [Q2, Q3, SR-9] | R1.5 | Merged |
| R1.9 | The docs promise only what ships. Changelog pass, DESIGN host interface and status tables, README, probe status (1.4 needs the maintainer's in-game runs), string table plan moved to round 2, with consistent slash-command help and chat message style planned for that string pass [UX-03, Q4, Q5, Q6, UX-12, UX-20, UX-21] | R1.1 to R1.8 | Merged |
| R1.10 | **(maintainer)** Screenshots for the CurseForge pages: Larder's and Hubbub's (shot lists in `Larder/CURSEFORGE.md` and `Hubbub/CURSEFORGE.md`), with the Fathom screenshots in [the 0.1.0 release](#release-010-beta) (shot list in `Fathom/CURSEFORGE.md`) [UX-13] | | Not started |

**After the first release**

| # | Item | Depends on | Status |
| --- | --- | --- | --- |
| R1.11 | One look everywhere. One widget kit shared by Options, Larder, LFG (and Chat next), following the theme in Huddle and Larder too, with a visible scrollbar, dropdowns with an arrow that Esc closes on their own, and button tooltips. Huddle and Larder windows get the `control` borders and accent hover that R1.4 gave the settings window [PERF-07, PERF-12, Q9, UX-05, UX-07, UX-15, UX-16, UX-19, UX-24] | R1.6 | Merged |
| R1.12 | Text you can read. One window and text size setting that scales whole windows, so layouts keep their proportions; a separate text size is 2.20 [UX-08] | R1.11 | Merged |
| R1.13 | Larder uses less memory and time. Usable check only for consumables, aura events that only refresh a duration ignored, each buff's text read once, spell-data events filtered, item cache bounded [PERF-04 to PERF-08; one shared aura walk for Larder and its reminder moved to R1.15] | R1.5 | Merged |
| R1.14 | The group finder costs nothing until you open it. LFG loads when first opened instead of at login [PERF-03] | R1.6, R1.11 | Merged |
| R1.15 | Memory stays inside budget. **(maintainer)** records `/fathom perf` in game; Larder (about 245 KB against 100 KB) and LFG (about 213 KB against 200 KB) are brought inside budget, or the budget in DESIGN.md is raised on purpose; if Larder's aura reads still show up, Larder and its reminder share one aura walk per change (rest of PERF-05; done with 5.6); then a headless budget test per module [PERF-02] | R1.13, R1.14 | Not started |
| R1.16 | One way to check everything. `tools/check.lua` used by CI and by hand, README developer section; the shared mock client acts like the game where modules depend on it (fonts, per-character AddOns state); Huddle's suite uses opaque secrets, with search results secret during lockdown as in the game, and exercises its menus and list tooltips. Moving the Larder and Huddle suites wholly onto the shared mock is 2.19, with the rest of the lockdown APIs (active entry, applicants) and the flag tooltip on the game's panel [Q8, Q14] | | Merged |
| R1.17 | Saved settings can change shape safely. A schema migration hook in `DB.Init` (needed before 2.10 changes the saved layout) [SR-6] | R1.1 | Merged |
| R1.18 | Smaller, repeatable downloads. Reproducible zips without unused files; CI tools pinned [Q11, Q12, Q15] | R1.8 | Merged |

## Round 2: unit frames, action bars, auras, profiles

| # | Item | Depends on | Status |
| --- | --- | --- | --- |
| 2.1 | `Fathom_Units`: player and target frames (secret-safe bars), hiding Blizzard's | 1.3, 1.4, 1.9 | Merged |
| 2.2 | Units: target-of-target, focus, pet | 2.1 | Merged |
| 2.3 | Cast bars (player, target, focus) | 2.1 | Merged |
| 2.4 | Class power and combo points (pips or segmented bar by secrecy) | 2.1 | Merged |
| 2.5 | `Fathom_ActionBars`: main and extra bars, paging (stance, form, vehicle), hiding Blizzard's | 1.3, 1.9 | Merged |
| 2.6 | ActionBars: pet and stance bars | 2.5 | Merged |
| 2.7 | ActionBars: range and usable colouring, cooldown text (taking secrets: `FromBoolean` setters, no comparison) | 2.5 | Merged |
| 2.8 | ActionBars: keybind mode | 2.5 | Merged |
| 2.9 | Player buffs and debuffs: the game's own `BuffFrame` and `DebuffFrame` in Fathom's look (2026-11-24: Forever has no secure aura header and addon code can't read auras in combat, Probe findings). A skin in `Fathom_Skins` (`Auras.lua`): icons trimmed with a thin theme line, the count, time left and dispel letter in Fathom's fonts (the time's text stays the game's: a format of Fathom's was dropped in review, as it would stop in combat); one secure post-hook per frame on its Edit Mode pass, nothing per frame, no fields written; right-click cancel untouched. Each frame: Fathom's look, the game's look or hidden (Hold, put off while Edit Mode is open, back with no `/reload`). Where they sit and their size stay Edit Mode's. In-game checks pending (DESIGN, Skins) | 1.9, R2.10 | Merged |
| 2.10 | Profiles: per-character override, per-spec and opt-in per-role switching; new, copy, rename and delete [UX-22] | 1.8, R1.17 | Merged |
| 2.11 | Profiles: import/export strings with preview, validation and size cap | 2.10 | Merged |
| 2.12 | Full first-run wizard (theme, modules, layout preset, profiles, takeover) | 1.13, 2.10 | Merged |
| 2.13 | Release 0.2.0. Folded into [Release 0.1.0 (Beta)](#release-010-beta): round 2 ships in the first release | 2.1 to 2.12, 2.14, 2.15, 2.17 | Folded |
| 2.14 | Units: target and focus buffs and debuffs on Fathom's own frames, through the game's aura container for addons (WoW Forever ships `Blizzard_AuraContainer`; addon code makes `CreateFrame("AuraContainer", nil, parent, "CustomAuraContainerTemplate")`). The game's secure code reads the auras from `UNIT_AURA` and lays out the icons, in combat too; Fathom only configures each container (`SetUnit`, `AddAuraGroup` with filter strings, the flow layout, `initializeFrame` to draw each button once) and calls `UpdateAllAuras` on a target or focus change, and never calls an aura API itself (addon code can't read auras in combat on Forever, Probe findings). Replaces the earlier plan to restyle the game's own aura rows: the maintainer asked on 2026-11-25 for buffs, debuffs and dispel highlights in 0.1.0, and the container gives them on Fathom's frames. Rows under the frame: your debuffs (larger), creatures' debuffs (other players' are left out, as the game's target frame does on bosses), buffs (stealable edged), time left inside each icon; settings on a Target and a Focus "buffs and debuffs" tab. The shared core helper `Fathom/AuraRow.lua` (`Fathom.AuraRow`) is what 3.4 builds on. Plan: `AURAS-PLAN.md`; design: DESIGN.md, "Target and focus auras". Not yet confirmed in game (the in-game checks there, and `/probe`, which builds its container through `Fathom.AuraRow` and lists any step the game refused) | 2.1, 2.4, 2.9 | Merged |
| 2.15 | Units: vehicle swap (player frame shows the vehicle, `toggleForVehicle`), pet frame follows vehicle changes | 2.2 | Merged |
| 2.16 | Cast bars: "Interrupted" and "Failed" with a short fade, empower stage markers | 2.3 | Merged |
| 2.17 | One voice in every part. A small string table (`ns.L`) in the core and the standalone host that new modules must use, with core, Options, LFG and Larder text moved over as each is next touched; whole-sentence messages in sentence case through `host:Print` ("Fathom: Theme set to RaidSage."); one slash-command pattern everywhere: "Unknown command 'xyz'. Type /<cmd> help.", one help line per command saying what it does, only the usage line for a known command with a bad value, and every `/fathom` command on the About page [UX-12, UX-20, UX-21] | 1.8 | Merged |
| 2.18 | Your own look. A theme editor: copy a theme, change its colours and fonts, delete it (`/fathom theme copy <from> <name>` and a page in the settings window) [UX-03] | 1.8 | Merged |
| 2.19 | One mock client for every suite. The Larder and Huddle suites move onto `tests/lib/wow.lua` (load lists from the real TOCs), so the standalone and Fathom builds of each module run the same cases; lockdown secrets for `GetActiveEntryInfo` and `GetApplicantInfo`, and a test for the flag tooltip on the game's panel [Q8, Q14] | R1.16 | Merged |
| 2.20 | Text size on its own. Layouts that reflow (settings pages, Larder's toggles and About card, Huddle's chips and columns, tabs) so a text size from 90 to 130% can be set apart from the window size, including player names and text boxes. Also from that review: Huddle (890 px wide) is wider than a 4:3 screen at 110% and over, so it may need a narrower layout [UX-08, from the R1.12 review] | R1.12 | Merged |
| 2.21 | Minimap button (settings, Edit Mode, drag, hide) and the addon compartment entry [2026-11-24] | 1.1 | Merged |
| 2.22 | Tabs instead of long settings pages. Kit.Render takes `tab` entries (a tab row, one panel per tab, the picked tab kept until /reload); the Unit frames page gets a tab per frame, per cast bar and for class power, each fitting the window at the default fonts | 1.8 | Merged |
| 2.23 | Fonts and text size for all of Fathom. A Fonts and text page: a font for text, bold text, headings and numbers used over every theme's (or "From the theme"), and a size for the text on Fathom's frames in the world (unit frames, cast bars) apart from the window size. Account-wide [2026-11-24] | 2.18 | Merged |
| 2.24 | Every frame can be replaced or just hidden: one choice per frame (Fathom's, the game's, both, hidden) for the unit frames, cast bars and class power, and the rule for every later module [2026-11-24] | 2.1 | Merged |
| 2.25 | One core helper for the "which shows" choice (Fathom's, the game's, both, neither): the settings entry, the reload note and the read and write of `enabled` and `hideGame`, used by Units and ActionBars and every later module instead of a copy each [from the 2.5 review] | 2.24 | Merged |

## Round 2 review follow-ups

From the round 2 project review (2026-11-24, at `b28d4a1`; it covered security and reliability, performance and cost, code quality and ops, accessibility and UX). Ordered by priority. The first block comes before Fathom's first release; the rest can follow it. <!-- rename: keep -->

**Before the first release**

| # | Item | Depends on | Status |
| --- | --- | --- | --- |
| R2.1 | Decide what Fathom's first release is, and make the docs match it. Fathom's `0.1.0 (unreleased)` changelog already holds all of round 2, while this roadmap still says round 1 is 0.1.0 and round 2 is 0.2.0; 1.16 and 2.13 are planned again (one release, or the heading split) so the release checks allow it. README (its install line still says to copy the Hubbub, Huddle or Larder folders, which are build inputs now) and DESIGN brought in step with the code [quality H1, M5]. Done as one release, [0.1.0 (Beta)](#release-010-beta), holding rounds 1 to 4 | | Merged |
| R2.2 | Keybind mode's Escape ends the mode instead of clearing the button under the pointer (clearing moves to right-click, with a line in chat) [UX High] | 2.8 | Merged |
| R2.3 | Hubbub's settings fit the screen at every window size, text size and the game's largest UI scale (tabs, height from the content) [UX High] | 2.22 | Merged |
| R2.4 | The four-choice rule everywhere (2026-11-24: every frame can be hidden as well as replaced, which goes further than the review's suggestion to explain the missing choices). The game's pet frame, class power bar and target and focus cast bars get their own choice instead of going with their parent frame; Chat offers both and neither, with a plain warning that neither hides every chat message; Huddle's modes, four with the new hide mode, live in Fathom's settings too [UX Medium] | 2.25 | Merged |
| R2.5 | Imported and saved settings can't break a module. Module settings checked against their defaults (`DB.RegisterDefaults` and the standalone host), numbers clamped to the settings' own limits, positions and theme tokens validated where they are read, imported theme names held to the naming rules, the 64 KB cap applied before decompressing [R2-1, R2-2, R2-5, R2-6, R2-7, R2-8] | | Merged |
| R2.6 | Chat on the shared mock client, with tests for its first-run import, colour changes, channel joins, tab menu and colour swatches [quality H2] | 2.19 | Not started |
| R2.7 | Memory inside budget, with a gate. A budget test in CI; options-only code (theme editor, wizard, Share, the settings half of the kit) moves out of the core into Fathom_Options, and the standalones ship only the runtime part of the kit [P2-01, P2-02] | R1.15 | Not started |
| R2.8 | **(maintainer)** One in-game pass: the Units and ActionBars hide rows still marked "not yet confirmed in-game" in DESIGN, and a taint check (`/console taintLog 1`) of opening Edit Mode from the minimap button and the addon compartment and of hiding the pet and stance bars (`RemoveManagedFrame`) [R2-3, R2-4, quality] | 1.4b | Not started |
| R2.9 | First run is clear. The General page says what each part changes; closing the wizard with Escape says `/fathom wizard` brings it back; the reload note for a game frame asked back shows in the settings window, not only in chat. The welcome prompt's rows sit under their wrapped text (R4-U10). [UX Medium] | 2.12 | Merged |
| R2.10 | One way to hide a game frame. A core helper used by Units, ActionBars, Group and Bags, with the SetParent guard everywhere; before Auras (2.9) adds another copy [quality M6] | | Merged |
| R2.11 | Releases you can trust: the release checks that the tagged commit passed CI, a dry run, and CurseForge and Wago uploads with their project IDs; **(maintainer)** pushes the missing Larder and 0.2.1 tags [quality M1 to M3]. The CurseForge upload is in (release workflow); it runs for an addon once its TOC has `## X-Curse-Project-ID` (Larder, Huddle, Fathom and Hubbub have theirs; SealBark gets its own when its CurseForge page exists). The CI check, dry run and Wago upload are still open | R1.8 | In progress |

**After the first release**

| # | Item | Depends on | Status |
| --- | --- | --- | --- |
| R2.12 | Action bars redraw only what changed: by event instead of every button on every bag update or global cooldown, bar 1 once per page change, bars 6 to 8 built when first switched on, settings sliders that redo only the changed bar [P2-04, P2-05, P2-06, P2-09] | 2.5 | Merged |
| R2.13 | `/fathom perf` checks each module against its budget, charges settings and kit use to the right module, and watches garbage [P2-03] | R2.7 | Not started |
| R2.14 | Every player-facing string through `L`, with a lint; one Print, help and settings-stub helper on the host for every module [quality M4, M7; UX] | | Not started |
| R2.15 | Unit frames show a tooltip on mouseover; sliders get bigger hit areas and arrow keys; "can't be interrupted" also shown by a shape, not only a grey wash [UX Medium]. The tooltip came with R3.6 | | Merged |
| R2.16 | Smaller things: one shared aura walk for Larder and its reminder (done with 5.6), LFG keeps its row cache on roster changes, Edit Mode layouts pruned and other players' spec changes ignored, chat history capped, `OnDBReady` errors kept apart from module loading, Chat's `whisperMode` restored when it unloads, dead code and duplicate copy helpers removed [P2-07, P2-08 to P2-16, R2-9, R2-10, quality Low, UX Low] | | Not started |

## Round 4 review follow-ups

From the round 4 project review (2026-11-24, at `d1b71e0`; it covered security and reliability, performance and cost, code quality and ops, accessibility and UX). Ordered by priority. Security found no high or medium problems. <!-- rename: keep -->

**Before the first release**

| # | Item | Depends on | Status |
| --- | --- | --- | --- |
| R4.1 | Skins says what it does: the module offer lists every window and text it themes, can move or can hide; the page intro names the three choices; "Error text height" says it moves the text; settings that only work with "Fathom's" grey out and say why [UX R4-U1, U7, U8] | | Merged |
| R4.2 | Every covered frame can be hidden, by the owner's rule: the quest tracker gets "hidden"; hiding raid warnings keeps their Edit Mode box so they can still be moved [UX R4-U11; R4-S3] | | Merged |
| R4.3 | Defaults don't take things away: data bars leave the game's status bars on while Fathom has no honor or other tracks; hiding the minimap or the addon menu keeps a way back to Fathom; `/fathom minimap` opens the Minimap page [UX R4-U2, U6, U9] | | Merged |
| R4.4 | Readable for everyone: the account text size reaches data bars and the calendar, and its label says so; meaning shown only by red, yellow or green also gets a word or mark, and follows the game's colour-blind mode; rested XP at least 3:1 against the empty bar [UX R4-U3, U4, U5] | | Merged |
| R4.5 | Skins inside its memory budget: panel skins move to a load-on-demand add-on that loads only when its skin is on and the game's panel loads; DataBars back under budget; Skins, DataBars and Tooltip join R2.7's budget gate [P4-1, P4-2] | R2.7 | Not started |
| R4.6 | Tests that can fail: the mock's `hooksecurefunc` runs every hook as Fathom's code, and one shared `T.trackHooks` replaces 10 copies, five of which ran hooks as secure code and hid protected calls; the bank deposit suite strict, with `IsModifierKeyDown` in the mock; the limits test covers Skins and the error text height limit is declared before the first draw [quality R4-Q1, Q7; R4-S6] | | Merged |
| R4.7 | Renaming in one step: `tools/rename.lua` and a check that fails on any leftover old name; player-facing strings use `ns.NAME`; DESIGN's renaming list covers tools and tests; needed before the rename (1.15) [quality R4-Q2] | | Merged |
| R4.8 | Safe edges: bank deposit checks a bank can be used and says so instead of sending the item; a hidden toast under the cursor doesn't open windows on click; restores put alpha back to what was there, not 1; loot skin lookups guarded so one missing part doesn't stop the rest [R4-S1, S2, S4, S5] | | Merged |
| R4.9 | One of each helper: one secret-value check (nine copies today, disagreeing on nil); shared mock helpers and test harness; mock font sizes match the live source [quality R4-Q3, Q4, Q5] | R2.10 | Merged |
| R4.10 | Smaller things: item tooltip string work on each 0.2 s refresh (P4-4); world map coordinate garbage (P4-5); CI artifacts kept 7 days, not 90 (P4-6); deposit buttons made only for the "Fathom's alone" bank (P4-3, done with R3.10); the quest tracker skin's cost raised from Low (P3-12); the minimap coordinates ticker listed in the idle budget; overlapping rows in the welcome prompt (R4-U10, done with R2.9); target and focus frames drawing twice when they appear (R3.3 review); reward icons on hidden toasts still showing tooltips (4.11 review). Also: default places for the action bars, unit frames, cast bar and group presets with nothing overlapping each other or the game's player and target frames at a 768-tall widescreen UI; heal prediction's flush after a profile switch or a lost unit (R3.4 review); a button greyed mid-hover keeps no highlight (R4.1 review); the minimap's friendly and hostile words in the game's language (R4.4 review); combat checks for the Units, ActionBars, Tooltip and Chat hooks | | Merged |
| R4.11 | **(maintainer)** One quest on the world map: while a quest is pointed at or open in the map's quest log, every other map icon (other quests, flight points, vignettes, dig sites, other addons' pins) fades and only that quest's icons show, Questie's for it included, with the player arrow; everything comes back as it was after. A switch on the world map's tab, on by default (DESIGN, "One quest on the map") | 4.6 | Merged |

## Round 3 review follow-ups

From the round 3 project review (2026-11-24, at `c0434f5`; it covered security and reliability, performance and cost, code quality and ops, accessibility and UX). Ordered by priority. Items that overlap a round 2 follow-up say so; that item's scope grows instead of being done twice. <!-- rename: keep -->

**Before the first release**

| # | Item | Depends on | Status |
| --- | --- | --- | --- |
| R3.1 | Imported numbers can't cover the screen, even for one session: slider limits are registered before a module's first draw, and anything clamped is drawn again [R3-1] | R2.5 | Merged |
| R3.2 | The bank alone in Fathom's window stores items on right-click instead of using or equipping them (the game sets the bank type only in `BankFrame`'s `OnShow`, which never runs once it is hidden). Fix it, or stop offering "Fathom's alone" for the bank until it is confirmed in game [R3-2] | 3.8 | Merged |
| R3.3 | Raid frames do nothing when nothing changed: `SetUnit` returns early for the same unit and GUID, and health and heal prediction redraw once per frame from one shared flush frame, as the game's own raid frames do [P3-01, P3-03] | 3.2 | Merged |
| R3.4 | Heal prediction safe with secret values: no comparison of a value that may be secret, one failed call no longer drops the calculator for the session, the fallback guarded too; the probe gains a "secret == nil" line for 1.4b [R3-3, R3-4] | 3.3 | Merged |
| R3.5 | One settings layout that fits at any text size: a page's tabs become entries in the left list, which scrolls; a page may scroll; the window's height comes from the screen; one `page_budget` suite checks every page at 90%, 100% and 130% text and replaces the copied "fits" checks. Before it, 7 of 10 module pages overflowed at 130% and the Group page had no room for 3.4 and 3.5; now every section fits the smallest window at 100% with room to spare, scrolls at larger text, and click-casting has its own section [UX R3UX-03, R3UX-04; quality] | | Merged |
| R3.6 | Party and raid frames are honest about what they don't do yet: the Group page says that range fading, debuffs, dispel and status icons come with 3.4 and 3.5; unit and group frames show a tooltip on mouseover (the tooltip half of R2.15); raid frames can be previewed outside a raid [UX R3UX-01, R3UX-08, R3UX-11] | 3.2 | Merged |
| R3.7 | Heal prediction you can see, for every eye: incoming heals stand apart from health by texture or edge, not only by colour; no green-on-green or red-green pairs; contrast tests for the theme colours; the colour-blind setting of the game read where colours mean something (dispel types in 3.4) [UX R3UX-02, R3UX-12] | 3.3 | Merged (dispel marks shown with 3.4; in-game checks pending) |
| R3.8 | First run does something: the wizard ticks the parts it recommends (the code already works the flag out) and gets a text size step. Joins R2.9 [UX R3UX-05, R3UX-06] | R2.9 | Merged |
| R3.9 | The four choices look the same everywhere: the same labels, the same word for hidden, the same place on every page; Edit Mode shows boxes only for Fathom frames that are on, named so they can't be mistaken for the game's. Built on R2.10's helper (`Fathom.HideGame`), which every module that hides a game frame uses, except Chat, whose code is shared with standalone Hubbub [UX R3UX-07, R3UX-09; quality H; R3-5] | R2.10 | Not started |
| R3.10 | Bags redraw only the bags an update names; with categories on, one layout per update; bank buttons shared across bank tabs instead of one set per tab [P3-04, P3-05] | 3.8 | Merged |
| R3.11 | Memory back inside budget: heal prediction (`UnitBars`) and click-casting (`ClickCast`) move out of the core into the modules that use them; Minimap back under its budget. Joins R2.7 and its CI budget test [P3-02] | R2.7 | Not started |
| R3.12 | **(maintainer)** The R2.8 in-game pass also covers: the micro menu with its hook (R3-6), the minimap's secure buttons on the game's `Minimap` (R3-7), `ClickCast.OpenGame` (R3-8), whether the `HasAction`, `GetActionTexture` and `GetActionCooldown` globals still exist next to `C_ActionBar`, and the game's party member frames after Group hides them (P3-06) | R2.8 | Not started |
| R3.13 | Release copy that matches the addon: README features and Larder's three macros, a Fathom CurseForge description with screenshots planned, Hubbub's placeholders filled. Joins R2.1. The screenshots themselves are **(maintainer)**, listed in `Fathom/CURSEFORGE.md` and `Hubbub/CURSEFORGE.md` [UX R3UX-13; quality] | R2.1 | Merged |

**After the first release**

| # | Item | Depends on | Status |
| --- | --- | --- | --- |
| R3.14 | ActionBars read `C_ActionBar` first, with range and out-of-mana colours [quality; UX R3UX-10] | R3.12 | Not started |
| R3.15 | Group settings change only what moved: a slider step redoes one header, not all 45 buttons; role sorting with one header instead of eight sorts [P3-08, P3-09] | 3.2 | Merged |
| R3.16 | The game's party member frames quiet once Group hides them [P3-06] | R3.12 | Merged |
| R3.17 | The mock split by area, strict frames by default, and a drift check against the live UI source; Chat moves onto it with R2.6 [quality] | R2.6 | Not started |
| R3.18 | Smaller things: the schema 2 migration for Group switched on per character (R3-9); unused layout keys pruned on import (R3-10); `CompactPartyFrame`'s parent in the mock (R3-11); settings looked up once per event and party power off `UNIT_POWER_FREQUENT` (P3-10); minimap coordinates' poll (P3-11: done, the map position is read only after the player moved, 2026-11-25); bank timer, drawer layout and tracker walks (P3-12); CI toolchain cache and the `sleep` in `tests/build.lua` (P3-13); kit names that differ only in case; DESIGN split into files; dead functions [Low findings] | | Not started |

## Round 3: group frames and bags

| # | Item | Depends on | Status |
| --- | --- | --- | --- |
| 3.1 | `Fathom_Group`: party frames on the secure group header, hiding Blizzard's party and raid frames | 2.1 | Merged |
| 3.2 | Raid frames 1 to 40 (pre-spawned), sorting by group or role | 3.1 | Merged |
| 3.3 | Healer tools: heal prediction and absorbs | 3.2 | Merged |
| 3.4 | Healer tools: buffs, debuffs and the dispel highlight on Fathom's own party and raid frames, through the game's aura container for addons, on the core's `Fathom/AuraRow.lua` that 2.14 built (`Fathom_Group/Auras.lua`). Replaces the earlier plan to restyle the game's compact frames' aura icons: the container gives them on Fathom's buttons, filled by the game's secure code from `UNIT_AURA`, in combat too; Fathom never calls an aura API. Two containers on each button, its children: **buffs** (`HELPFUL\|PLAYER` with the `ProcessAura` policy and the Buff class: your buffs as the game's raid frames pick them, heals over time, shields and long buffs, soonest to end first, top right growing left; first built on `RAID_IN_COMBAT`, which showed nothing in game on Forever, 2026-11-25: its spell flags are missing there) and **debuffs** with the `ProcessAura` policy (the game's raid frames' rules): the debuffs they would show (`HARMFUL`, Debuff and Dispel classes, `UnitFrameDebuff` order; split by class with the dispel row when it shows what you can dispel, so none shows twice), then the ones that can be dispelled (`HARMFUL\|RAID` by you, or `HARMFUL\|RAID_PLAYER_DISPELLABLE` by anyone, edged in the dispel colour), bottom left growing right and wrapping up; and the **highlight**, one aura slot over the whole button, its edges in the dispel colour (the colour-blind letter too), no mouse (if the game won't turn its mouse off, it never covers the frame and stays off). Defaults from AURAS-PLAN.md: party 3 buffs, 3 debuffs, 2 dispellable, 20 px (buffs 17), raid 2, 2, 1 at 14 px (buffs 12); no time text; icons let clicks through; icons show their tooltip on hover (not in combat on raid frames); a "Show tooltips on icons" toggle per kind switches this (on for both by default: on party frames in game the icons don't take `@mouseover` from the frame, 2026-11-25; applied as a restyle, so only out of combat while auras aren't secret). Unit tracking: `Button:SetUnit` hands each container the unit (the container doesn't read the button's `unit` attribute), `Button:Update` asks for a full rebuild when the person behind the token changed. Only what is on is made, out of combat (a party button's containers once a row of them is on and the frames are Fathom's, all 40 raid buttons' once you are in a raid, out of combat, so someone joining mid-fight has them; a row's 10 buttons once it is first on); off, rows and containers are disabled and hidden. Settings on a Party and a Raid "buffs and debuffs" tab (each row on/off and its count, the icon size, the highlight, dispellable by you or anyone); the "not there yet" note (R3.6) is gone. Without the container (`AuraRow.Available()` false) nothing is made and the tabs say why and how to keep the game's frames. Plan: `AURAS-PLAN.md`, "PR 2: 3.4"; design: DESIGN.md, "Party and raid auras". Not yet confirmed in game (the checks there) | 3.2, 2.14 | Merged |
| 3.5 | Healer tools: range fading (`FromBoolean` setters) and status icons; your own buffs go with 3.4 (the buffs row on Fathom's party and raid frames) | 3.2 | Merged |
| 3.6 | Click-casting: Blizzard Click Bindings check, `ClickCastFrames` and Clique header support | 3.1 | Merged |
| 3.7 | `Fathom_Bags`: combined bag window, the game's own item buttons (right-click use in combat), search, quality and item level, sell junk, Bagnon detection | 1.8 | Merged |
| 3.8 | Bags: bank window, sorting (`C_Container.SortBags`) and categories | 3.7 | Merged |
| 3.9 | Release 0.3.0. Folded into [Release 0.1.0 (Beta)](#release-010-beta): round 3 ships in the first release | 3.1 to 3.8 | Folded |

## Round 4: everything else

| # | Item | Depends on | Status |
| --- | --- | --- | --- |
| 4.1 | `Fathom_Minimap`: shape, clock, coordinates, indicators, addon button drawer | 1.9 | Merged |
| 4.2 | `Fathom_Tooltip` (TooltipDataProcessor, throttled out-of-combat inspect) | 1.7 | Merged |
| 4.3 | `Fathom_DataBars`: XP and reputation bars | 1.9 | Merged |
| 4.4 | DataBars: micro menu and bag bar from Blizzard's own buttons | 4.3 | Merged |
| 4.5 | `Fathom_Skins`: quest tracker (Questie-safe) | 1.7 | Merged |
| 4.6 | Skins: world map (theme, coordinates, windowed mode; no moving or scaling) | 4.5 | Merged |
| 4.7 | Skins: character panel | 4.5 | Merged |
| 4.8 | Skins: talent panel | 4.5 | Merged |
| 4.9 | Skins: spellbook | 4.5 | Merged |
| 4.10 | Skins: loot and group roll frames | 4.5 | Merged |
| 4.11 | Skins: error and alert text | 4.5 | Merged |
| 4.12 | Release 0.4.0. Folded into [Release 0.1.0 (Beta)](#release-010-beta): round 4 ships in the first release | 4.1 to 4.11 | Folded |

## Round 5: replacing Enhance QoL

Round 5 lets Fathom stand in for Enhance QoL next to OneForAll (2026-11-25), so nothing here repeats OneForAll. Nameplates are out of scope (another nameplate addon covers them). Ordered by how often each is used; every helper is off by default unless noted and registers its events only while on. `Fathom_Gear` (new) loads when the character panel or Blizzard_InspectUI first opens; `Fathom_QoL` (new) loads at login only if one of its helpers is on.

| # | Item | Depends on | Status |
| --- | --- | --- | --- |
| 5.1 | Minimap: FPS, latency and durability (with an icon) on the info overlay; durability blinks below a threshold. FPS and latency on a once-a-second timer only while the map shows; durability on `UPDATE_INVENTORY_DURABILITY` | 4.1 | Merged |
| 5.2 | Gear (new module): missing-enchant mark on enchantable character-panel slots, item level and durability per slot (a number and colour, not colour alone) | 1.8 | Merged |
| 5.3 | Bags: upgrade arrows on wearable items whose item level beats the equipped one in that slot, cached per link, in the per-item redraw only | 3.7 | Merged |
| 5.4 | QoL (new module): fill in DELETE in the delete-item popup. Check the taint log; drop it if it taints the shared popups. `Fathom_QoL`, off by default, loads at login only while a helper is ticked; one secure post-hook on `StaticPopup_Show` types `DELETE_ITEM_CONFIRM_STRING` into `DELETE_GOOD_ITEM` and `DELETE_GOOD_QUEST_ITEM`; the source reading finds no taint path (DESIGN, QoL). In-game taint log check pending | 1.8 | Merged |
| 5.5 | Skins: the game's damage meter (Blizzard_DamageMeter) in Fathom's look: windows, bars, fonts and the header, restyled in place like the other skins | 4.5 | Merged |
| 5.6 | Larder: group buff reminder out of combat (missing class buffs, a healthstone in bags, stance, paladin aura or form), in party and raid on roster changes, leaving combat and ready checks, reusing Larder's one aura walk (so it waits for that part of R2.16) | R2.16 | Merged |
| 5.7 | Units: range to target as text on the target frame ("8-20 yd") from a short ladder of spell and interact checks, a few times a second only while a target exists; nothing when the answers are secret | 2.1 | Merged |
| 5.8 | Units: a personal resource bar (detached player health and power) on `Fathom.UnitBars` | 2.1 | Merged |
| 5.9 | DataBars: an honor track (check the Forever honor API first). Forever has no vanilla rank calls (`GetPVPRankInfo`, `UnitPVPRank`, `GetPVPThisWeekStats` are not in its API docs): its PvP rank is a renown faction (ID 2800, `C_MajorFactions.GetMajorFactionProgressionInfo`, with a weekly rank cap; Camelot `PVPRankFrame.lua`). It also keeps the retail honor level (`UnitHonor`, `UnitHonorMax`, `UnitHonorLevel`; the game's `HonorBar`, shown only in battlegrounds and world PvP). The bar shows the rank, else the honor level; off by default (DESIGN, Data bars). In-game checks pending | 4.3 | Merged |
| 5.10 | DataBars: quest-XP overlay on Fathom's XP bar (completed quests' reward XP); off when Fathom's bar isn't shown | 4.3 | Merged |
| 5.11 | QoL: a gold coin on the quest reward that sells for the most at a vendor (sell price times count; ties all marked; nothing while item data is missing or secret; cleared on the next dialogue page), on the game's quest frame and on DialogueUI's window, plus an optional chat line naming it once per page (2026-11-28). Two helpers, both off by default; the quest dialogue events (`QUEST_COMPLETE`, `QUEST_FINISHED`, `QUEST_DETAIL`, `QUEST_PROGRESS`, `QUEST_GREETING`, `GOSSIP_SHOW`, `QUEST_ITEM_UPDATE`) only while one is on, `GET_ITEM_INFO_RECEIVED` only while a price is missing (DESIGN, QoL). Seen working in game with DialogueUI (2026-11-28); the game's own quest window still to check | 5.4 | Merged |
| 5.12 | QoL: one key for dialogues, replacing DialogKey (asked 2026-11-28). Space (your choice of key) presses the first button of a popup, accepts, completes or hands in a quest and picks the first gossip option; number keys 1 to 9 pick a gossip option, a quest on a greeting page or a reward. Never in combat, while you type, or with a modifier held; the key works as normal when nothing is open. Skips summons, duels, resurrections, release spirit, invites, kick votes, Forever's shard popups and bank slot purchases (#214) by default; never picks a reward for you when there's a choice. Leaves DialogueUI's window alone (it has its own keys). While gossip or a reward page is open, 1 to 9 pick instead of using their action buttons. A one-shot override binding to a click proxy, as DialogKey does, so popups click without taint; DialogueUI's window keeps its own keys, popups are still pressed over it (DESIGN, QoL) | 5.4 | Merged |
| 5.13 | QoL: fishing, replacing FishFry's everyday part (asked 2026-11-28). With a pole equipped and out of combat, one key (Space by default) casts and then reels in; auto loot and a wider soft-interact range only while fishing, put back after; optional louder effects and muted music while fishing; double right-click to cast. With a pole equipped and out of combat that key doesn't jump (it still swims up). A small bar, shown only with a pole, for the best lure in your bags, swapping to your pole and back, and a campfire. Catch sessions with history (asked 2026-11-28): a session starts at the first cast after you equip a pole and ends when you take it off; each keeps its catches, with where and when, in a list you can look back on. FishFry's journal totals, guide and milestones are not ported (DESIGN, QoL) | 5.4 | Merged |
| 5.14 | QoL: key bindings on the game's cooldown manager (asked 2026-11-28). Each Essential and Utility icon shows the key of the action button that casts it (directly, or through a macro), in the same short form as Fathom's bars ("S1", "M4"), on Fathom's bars or the game's; nothing when the spell isn't on a bound button. Redrawn on binding, slot, page and layout changes only (DESIGN, QoL) | 5.4 | Merged |
| 5.15 | Bags: the bank's bag slots in Fathom's bank window on WoW Forever's bank (asked 2026-12-13; reworked the same day for the real bank: `C_Bank`, tab 1 the bank and tabs 2 to 9 the 8 bag slots). A bag icon in the bank's top row shows or hides a row of the bank bag slots, like the bag window's; put a bag on, swap it or take it off; slots not bought yet are locked, and the next one shows its price. Under the row are the cost and a Purchase button: the button is made from `InsecureActionButtonTemplate` and clicks the game's own purchase button (`BankPanel.PurchaseButton`), so the game asks its own confirmation; Fathom never calls `C_Bank.PurchaseBankTab`, which the game refuses from addons. The slot code is shared with the bag window. Part 2: setting `bank.layout` ("auto", "one" or "tabs"; the choice exists on this bank only, where one grid is the default; tabs elsewhere). Other banks are unchanged | 3.8 | Merged |
| 5.16 | Larder: paladin blessings follow PallyPower when it is loaded (read only: its `GetSpellID` or assignment tables, never written, no addon messages, nothing read in combat, any surprise falls back to Larder's own rule), Greater Blessings chosen at run time (known, a Symbol of Kings, two of the class missing), and for every class a failed cast (`UNIT_SPELLCAST_FAILED`, `_FAILED_QUIET`, `_INTERRUPTED`, a click-tied `UI_ERROR_MESSAGE`) moves the next click on to the next person for 30 s or until the others were tried. Plan: `docs/plans/2026-12-19-larder-pallypower.md`. Ships in Fathom and standalone Larder; in-game pass on a paladin with and without PallyPower is the maintainer's | 5.6 | In review |

Later, for other players switching from Enhance QoL: Gear on the inspect frame, bind type and gear marks in bags, bag search keywords, BoP confirms, a CVar page, tooltip IDs and filters, whisper sound, unit frame fading, micro menu and bag bar on mouseover, `/way`, sound muting, a cursor ring, a teleport menu, declining strangers' invites, auto-unwrapping mounts. Planned when a player asks.

Built since 0.3.0, in 0.4.0: gold across characters and item counts in tooltips, as Bags' All characters window (every character's bags and bank, and the warband bank), the gold tooltip on the bag window's gold (per realm and faction, and in total; on WoW Forever full names and realms by server number) and Tooltip's count lines, through `FathomInventoryDB` and `Fathom.Inventory` (DESIGN, Bags and Tooltip).

Built since 0.3.0, in 0.4.0: a shot timer (merged, #208; in-game pass on a priest's wand, 2026-12-14) in Units, for ranged attacks and wands only (Auto Shot, Shoot, Throw), with the Auto Shot clip mark on WoW Forever (DESIGN, "Shot timer"). Its wand probe run was done on 2026-12-13 (DESIGN, Probe findings): `C_Spell.IsAutoRepeatSpell` means "on now", so the release is no longer blocked; a hunter's run (Auto Shot, and how other shots move it) and Shoot Bow, Gun or Throw are still open. A melee swing timer is not possible on Forever: addons get no combat log, and the attack speed is secret in combat.

## Huddle: where listed players are

Linus wants Huddle (`Fathom_LFG`, and the standalone Huddle built from it) to show where each listed player is and how far they are from the dungeon (2026-12-01). He decided to find out first what the WoW Forever client tells addon code, so the feature is not designed yet: what it can show depends on what the probe finds.

| # | Item | Depends on | Status |
| --- | --- | --- | --- |
| H1 | **(Linus)** runs the probe's Huddle location check after a search in Huddle, in a zone with a dungeon entrance, and pastes the "Huddle location:" lines back; the findings go into DESIGN.md (Probe findings, "Huddle location check"). The check is built in `Fathom_Probe` | 1.4 | Done 2026-12-15: each member's zone (`areaName`) is readable, no position or distance; see DESIGN |
| H2 | Huddle shows where each listed player is and the distance to the dungeon, sortable and filterable. Scope and design follow from H1's findings: the zone is there, a distance is not. Built: a Zone column with [in], [D] (near the dungeon) and [here] (your zone) tags, sort by it, and a "Near the dungeon only" filter, from zone names and a table of Classic dungeon entrances (`Fathom_LFG/Zones.lua`). In-game pass 2026-12-19: the three tags, sorting and filtering work on WoW Forever | H1 | In review (#222) |

## Round 6: towards 1.0

Filled in from the project review after round 4 and from player feedback. Expected: translations on top of the round 2 string table (2.17), an accessibility pass (font scaling, colour-blind friendly dispel colours), and 1.0.0 once every module has run a full release cycle without open bugs.
