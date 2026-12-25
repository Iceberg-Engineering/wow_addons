# AGENTS.md

Instructions for coding agents working in this repository. People should start with [README.md](README.md).

## Project Profile

Every team member reads this section. It holds the project-specific facts; the member texts are in `team/members/` (see "Team" below). It was written on 2026-12-01 from the repository as it was then (README, `docs/fathom/DESIGN.md`, the TOC files, `tools/`, `tests/` and `.github/workflows/`). Items marked "unknown — ask user" were not settled by anything in the repository.

This is one git repository (a monorepo) of World of Warcraft addons for the WoW Forever client, written in Lua 5.1. `docs/fathom/DESIGN.md` is the design of record. Where this profile and the design disagree, the design is right and this profile needs fixing.

### Boundaries

A unit is one addon folder, or one supporting area. No unit has its own AGENTS.md.

| Unit | Path | What it is |
| --- | --- | --- |
| Fathom core | `Fathom/` | Always loaded. Profiles, theme, module loader, callback bus, combat queue, host, widget kit, secret-value check. |
| Fathom Options | `Fathom_Options/` | Settings window and first-run wizard. Load-on-demand. |
| Fathom Chat | `Fathom_Chat/` | Chat. Also the code of standalone Hubbub. |
| Fathom LFG | `Fathom_LFG/` | Looking For Group. Also the code of standalone Huddle. |
| Fathom Larder | `Fathom_Larder/` | Consumable macros. Also the code of standalone Larder. |
| Fathom Units | `Fathom_Units/` | Player, target, focus and pet frames, cast bars. |
| Fathom Group | `Fathom_Group/` | Party and raid frames, click-casting. |
| Fathom Action Bars | `Fathom_ActionBars/` | Action, pet and stance bars, keybind mode. |
| Fathom Bags | `Fathom_Bags/` | Bags and bank. |
| Fathom Minimap | `Fathom_Minimap/` | Minimap and the drawer for other addons' buttons. |
| Fathom Tooltip | `Fathom_Tooltip/` | Tooltips. |
| Fathom Data Bars | `Fathom_DataBars/` | XP and reputation bars, micro menu, bag bar. |
| Fathom Skins | `Fathom_Skins/` | Restyles the game's own panels. |
| Fathom Gear | `Fathom_Gear/` | Marks on the character panel's slots. |
| Fathom QoL | `Fathom_QoL/` | Small helpers. |
| Fathom Probe | `Fathom_Probe/` | In-game test tool for the client API. Never shipped (`NOT_SHIPPED` in `tools/build.lua`). |
| Hubbub (standalone) | `Hubbub/` | Build inputs only: TOC, setup file, docs, listing art. Its code is `Fathom_Chat/`. |
| Huddle (standalone) | `Huddle/` | Build inputs only. Its code is `Fathom_LFG/`. |
| Larder (standalone) | `Larder/` | Build inputs only. Its code is `Fathom_Larder/`. |
| SealBark | `SealBark/` | A separate addon with its own code. Not part of Fathom. |
| Standalone host | `Standalone/Host.lua` | The host object every standalone build gets in place of Fathom's core. |
| Tools | `tools/` | Build, checks, release check, rename. `tools/standalones.lua` maps standalones to modules. |
| Tests | `tests/` | Headless suites and the mock client (`tests/lib/`). |
| CI and release | `.github/workflows/` | `ci.yml` and `release.yml`. |
| Docs | `docs/`, `README.md`, per-addon Markdown files | See "Documents to maintain". |

Every `Fathom_*` module has `## Dependencies: Fathom` and `## LoadOnDemand: 1`, except Probe (`## OptionalDeps: Fathom`, loads on its own).

A change to `Fathom_Chat/`, `Fathom_LFG/` or `Fathom_Larder/` changes two products: the Fathom module and the standalone addon. Treat it as a change that spans units.

### Build and verification

All commands run from the repository root. There is no type-check step.

| What | Command | Notes |
| --- | --- | --- |
| Every check CI runs | `lua5.1 tools/check.lua` | luacheck, every suite under `tests/`, `tools/check_secrets.lua`, `tools/check_name.lua`, `tools/release_check.lua`. Exits non-zero on any failure. |
| Lint only | `luacheck .` | Config in `.luacheckrc`. CI installs luacheck 1.2.0. `tools/check.lua` skips it with a note when it is not installed locally; under CI a missing luacheck fails. |
| One suite | `lua5.1 tests/<suite>.lua`, `lua5.1 tests/fathom/<suite>.lua` | For example `lua5.1 tests/huddle.lua`. |
| Build the zips | `lua5.1 tools/build.lua` | Writes `dist/` (gitignored) and `dist/SHA256SUMS`. Needs `zip`. `--only <Addon>` builds one. |
| Build and install | `lua5.1 tools/build.lua --install <path to Interface/AddOns>` | Writes into a game folder. See "Actions requiring user approval". |

The checks apply to the whole repository, not to one unit. Which suites cover which unit:

| Unit | Suites |
| --- | --- |
| Fathom core and every `Fathom_*` module | `tests/fathom/*.lua` |
| Both hosts (the host contract) | `tests/fathom/hosts.lua`, `tests/fathom/host.lua` |
| Larder (standalone build and Fathom module) | `tests/larder.lua`, `tests/fathom/larder.lua` |
| Huddle (standalone build and Fathom module) | `tests/huddle.lua`, `tests/fathom/lfg.lua` |
| Hubbub | `tests/hubbub.lua`, `tests/fathom/chat*.lua` |
| SealBark | `tests/sealbark.lua` |
| Build script | `tests/build.lua` |
| Rename tool | `tests/rename.lua` |

What cannot run locally, or not without something extra:

- **In the game.** Anything a player sees or does needs the WoW Forever client and a person. The design lists a checklist per module change: login, `/reload`, combat, Edit Mode open/save/revert, profile switch, spec change, group and raid, vehicle. Agents cannot run it.
- **CurseForge upload.** Needs the repository secret `CF_API_KEY`. It runs only in `release.yml`.
- **GitHub Release and the pull-request title check.** They run only in GitHub Actions.
- **The maintainer's machine (checked 2026-12-12).** `lua5.1` and `luacheck` 1.2.0 are installed, the same as CI, and `lua5.1 tools/check.lua` passes every check. Run the checks with `lua5.1`, not `luajit`.

### Verification matrix

Status: **proposed — confirm with user.** The tools, suites and rules below exist in the repository; this mapping from kind of change to required checks was put together from them and nobody has confirmed it.

"Full check" means `lua5.1 tools/check.lua`. "In-game pass" is manual, by the user, with the design's checklist.

| Kind of change | Unit tests | Other automated checks | Manual |
| --- | --- | --- | --- |
| Logic in one Fathom module | Its suites in `tests/fathom/`; add or change cases for the behaviour | Full check | In-game pass for that module |
| Fathom core (`Fathom/`) | Its suites, and every module suite, since modules depend on it | Full check | In-game pass: login, `/reload`, profile switch |
| A module that is also a standalone (`Fathom_Chat`, `Fathom_LFG`, `Fathom_Larder`) | The standalone suite and the Fathom suite; Larder and Huddle cases run against both builds | Full check, `lua5.1 tools/build.lua` | In-game pass in both builds |
| Host interface, `Standalone/Host.lua`, `Fathom/Kit.lua`, `Fathom/Secret.lua` | `tests/fathom/hosts.lua` and every suite of the three standalones | Full check, build | In-game pass in Fathom and in one standalone |
| Anything reading a value the game may hide (health, power, auras, casts, range, identity, cooldowns, attack and ranged speed) | Cases using the secret mock, in and out of combat | `tools/check_secrets.lua` (in the full check) | In-game pass in combat |
| Anything reading a character's name, realm or GUID | Cases on the default client and on WoW Forever (`T.installForever()` after `T.reset`: interface 16001, the surname as `UnitName`'s second value, no realm name, the server id in the GUID) | Full check | In-game pass on WoW Forever |
| Secure frames, combat lockdown, hiding a game frame | Cases using `T.secure`, `T.insecure` and the combat queue | Full check | In-game pass in combat, with Edit Mode |
| Saved variables, profiles, migrations | `tests/fathom/migrations.lua`, `profiles.lua`, `takeover.lua`; for `FathomInventoryDB` and `Fathom.Inventory`, `inventory.lua`, `inventory_bags.lua`, `tooltip_counts.lua`, `counts_e2e.lua`, `gold_tooltip.lua` | Full check | In-game pass with real saved settings from the previous version |
| The mock client (`tests/lib/`) | `tests/fathom/harness.lua`; for the WoW Forever mode (`T.installForever()`), `tests/fathom/mock_forever.lua`; and every suite, since all of them use the mock | Full check | None |
| Profile export and import | `tests/fathom/share.lua`, `limits.lua` | Full check | Import a string in game |
| Settings pages and text | `tests/fathom/page_budget.lua`, `settings_pages.lua`, `first_run.lua` | Full check | Look at the page at 90%, 100% and 130% text |
| SealBark | `tests/sealbark.lua` | Full check | In-game pass on a paladin |
| `tools/build.lua`, `tools/standalones.lua` | `tests/build.lua` | Full check; build twice and compare `dist/SHA256SUMS` | Install a built zip in game |
| `tools/rename.lua`, `tools/name.lua`, `tools/renaming.lua` | `tests/rename.lua` | Full check | None |
| TOC files, versions, changelogs | `tests/fathom/release.lua` | `tools/release_check.lua` (in the full check) | None |
| `.github/workflows/` | None exist | Review only; the workflow runs on the pull request | Read the run's result on GitHub |
| Docs, READMEs, store texts only | None | `tools/check_name.lua` (in the full check); CI does not run for these | Read the rendered page |

### Contract surfaces

Between units:

- **The host interface.** Modules talk to `ns.host` and never to their own globals. Two implementations must behave the same: Fathom's (`Fathom/Host.lua`) and the standalone one (`Standalone/Host.lua`). The method list and the rules are in `docs/fathom/DESIGN.md`, "Host interface". `tests/fathom/hosts.lua` is the contract suite.
- **Files copied into every standalone.** `Fathom/Kit.lua`, `Fathom/Secret.lua`, `Standalone/Host.lua` and `Fathom/media/fonts`, as listed in `tools/standalones.lua`. A change to any of them ships in Hubbub, Huddle and Larder too.
- **The callback bus** (`Fathom/Bus.lua`) and its events. The core fires `READY`, `PROFILE_CHANGED`, `THEME_CHANGED`, `LIMITS_CHANGED` (to one module), `COLOURBLIND_CHANGED`, `LAYOUT_CHANGED`, `EDIT_MODE`, `EDIT_SELECT`, `SETTINGS_PAGE_ADDED`, `MODULE_LOADED`, `TAKEOVER`, `SIZES_CHANGED` and `WHICH_CHANGED` (from the `Fire` calls in `Fathom/`, checked 2026-12-06). Modules subscribe with `host:On`; besides the events the design's host interface lists, ActionBars, DataBars and Units use `EDIT_MODE`, and Bags uses `SIZES_CHANGED`. `Fathom_Options` subscribes on the bus directly. A standalone fires only `READY` and `LIMITS_CHANGED`.
- **Core APIs modules use:** the module registry (`Fathom/Modules.lua`), theme tokens (`Fathom/Theme.lua`), the combat queue, `Fathom.HideGame`, `Fathom.UnitBars`, `Fathom.Inventory` (`SetSource`, `Counts`, `Generation`; Fathom Bags is the source, Fathom Tooltip the reader; the fields of a `Counts` entry, `name`, `realm`, `realmDisplay`, `realmKey`, `sameRealm`, `realmLabel`, `realmNamed`, `class`, `bags`, `bank`, `isCurrent`, are listed in the comment at the top of `Fathom/Inventory.lua`), `Fathom.AddonCharacter` (`Fathom/Init.lua`: the GUID of the character being played, the key of `FathomInventoryDB.chars` and of the game's AddOns list), `ns.AddCommand`, Edit Mode movables (`host:AddMovable`; a movable with a `visible` option must call `Fathom.EditMode.UpdateOverlay("<module key>.<key>")` when it is switched on or off).
- **Saved variables.** `FathomDB` (account; has a schema `version` and migrations), `FathomCharDB`, `FathomInventoryDB` (account; owned by Fathom Bags, declared in `Fathom_Bags.toc`; its own `version`, and a file with a newer version is read but never written; `tools/rename.lua --migrate` does not carry it; no released version has written it yet, as Fathom 0.4.0 is unreleased), `FathomProbeDB`, `HubbubDB`, `HubbubCharDB`, `HuddleDB`, `LarderCharDB`, `SealBarkDB`. Players' existing files must keep loading. Fathom also takes over the standalones' saved variables (`Fathom/Takeover.lua`).
- **Global names built from `ns.host.prefix`:** slash commands, key binding names, frame names. Both builds can be installed together, so the names must never collide.
- **TOC files.** `## Interface: 16001, 120105`, `## Dependencies`, `## LoadOnDemand`, `## SavedVariables`, `## Version`, `## X-Curse-Project-ID`. The build, the release check and the release workflow all read them.
- **The build and release pipeline's formats.** Tag names `<addon>-vX.Y.Z`; changelog headings `## X.Y.Z (YYYY-MM-DD)` or `## X.Y.Z (unreleased)`; zip names `<Addon>-<version>.zip`; `dist/SHA256SUMS`; the pull-request title `chore(<addon>): release X.Y.Z`. The same commit must always give the same zip bytes.
- **The mock client** (`tests/lib/wow.lua` and the other files in `tests/lib/`), which every suite depends on.

With external products:

- **The WoW client API**, for the Forever client (interface 16001) and 120105. This includes the secret-value rules in the design's "Combat and secret values", protected functions and combat lockdown.
  - **Names and realms on Forever.** A character has a first name and a surname: the second value of `UnitName` and `UnitFullName` is the surname, not a realm. `GetRealmName` and `GetNormalizedRealmName` return "". The GUID is `Player-<server id>-<hex>`, and the server id is what tells realms apart; no API gives the server type (PvE, PvP, RP). `Fathom_Bags/InvStore.lua` tells such a client by `Store.SurnameClient()` (interface below 20000 and no realm name); the design's "Item counts on all characters (`FathomInventoryDB`)" has the rules.
  - **Known gaps, not fixed.** `Fathom/EditMode.lua` (the `char:` keys of `FathomDB.layouts`, around lines 68 to 75) and `Fathom_QoL/FishingSessions.lua` (`Log.Me()`, around lines 52 to 58, the key of the fishing sessions) also take `UnitFullName`'s second value as a realm, so on Forever they key on "Name-Surname". Changing that changes saved keys and needs its own contract.
- **The profile share string** (`Fathom/Share.lua`: `Export`, `Decode`, `Import`). Players pass these strings to each other, so old strings must keep importing.
- **Other addons.** Clique (`## OptionalDeps: Clique`, click-casting on group frames); the addons named in `Wizard.OVERLAPS` (bag, bar, unit frame and raid frame addons, ElvUI); Questie; other addons' minimap buttons in the Minimap drawer.
- **The game's Edit Mode**, which stores layout names that `FathomDB.layouts` is keyed by.
- **CurseForge.** The upload API in `release.yml`; project IDs in the TOCs (Huddle 1824975, Larder 1807119); game version names; the store texts in each addon's `CURSEFORGE.md` and `DESCRIPTION.md`.
- **GitHub.** Releases, Actions, and the `addon-zips` artifact on pull requests.

No addon sends addon messages to other players, as far as a search on 2026-12-01 found (no `SendAddonMessage` in addon code).

### Security hotspots

- **Profile import** (`Fathom/Share.lua` and the import box in `Fathom_Options/Options.lua`). It parses text from other players: a decompressor, size limits, and cleaning against defaults and number limits. Look for unbounded memory or time, values that escape the limits, and anything from the string that ends up run as code or written outside the new profile.
- **Protected actions and taint.** Secure frames, `hooksecurefunc`, writing fields on the game's frames (forbidden by the design), and the combat queue. A mistake here blocks the player's own actions in combat.
- **Secret values.** `Fathom/Secret.lua` is the only code that may call `issecretvalue`. `tools/check_secrets.lua` and the secret mock catch part of the misuse; the design lists what they cannot catch.
- **Macros Larder writes** (`Fathom_Larder/Larder.lua`: `CreateMacro`, `EditMacro`). Item names and IDs go into text the game runs when the player presses a button.
- **Chat** (`Fathom_Chat/`). It handles text from other players, including links, and saves chat history and windows to saved variables. That history can hold private messages and is stored unencrypted in the player's saved variables file.
- **Item counts on all characters** (`Fathom_Bags/InvStore.lua`, `Fathom_Tooltip/Counts.lua`). The store keeps every character's full name (first name and surname on the Forever client), realm (on Forever none; the server number is in the GUID each entry is keyed by), faction, gold and items in `FathomInventoryDB`, checked on load with caps; faction is checked like the other text fields (at most 64 characters, `|` and control characters removed); gold is clamped to 10^13 copper. The tooltip lines are on by default and show alts' full names and realm names or server numbers ("Realm 4002") on item tooltips, the game's own included (for example on a stream); the `itemCounts` setting turns them off. The bag window's gold tooltip (`Fathom_Bags/Window.lua`, `ns.GoldTooltip`) also shows alts' full names, realms or server numbers, factions and gold, but only while you point at your own gold in Fathom's bag window; it has no setting.
- **Looking For Group data** (`Fathom_LFG/`). Listings, applicants and names come from other players.
- **The release chain.** `.github/workflows/release.yml` and `ci.yml`: token permissions, actions pinned by commit SHA, the secret `CF_API_KEY` (only the CurseForge job may see it), and the rule that the jobs which can write run no code from the tagged tree.
- **The tools' shell use.** `tools/*.lua` build shell commands (`io.popen`, `os.execute`) from file names and arguments; quoting matters. `tools/build.lua --install` and `tools/rename.lua` write outside or across the tree.
- **Dependencies.** No third-party Lua library is bundled. The bundled fonts (`Fathom/media/fonts`) are under the SIL Open Font License. CI installs `lua5.1`, `luarocks`, `zip`, `unzip` and luacheck 1.2.0.
- **Secrets in the repository.** There should be none. The only secret the project uses is `CF_API_KEY`, kept in GitHub.

### Documents to maintain

| Document | Path | Keep in step with |
| --- | --- | --- |
| Design | `docs/fathom/DESIGN.md` | Architecture, host interface, saved variables, rules, testing, release process |
| Roadmap | GitHub issues and milestones; `docs/fathom/ROADMAP.md` says how they are used, `docs/fathom/ROADMAP-archive.md` is the frozen old roadmap (history, don't update) | Open and upcoming work: one issue per item, one PR per issue (`Closes #<n>`). Close the issue with the PR; don't add rows to the archive |
| Root README | `README.md` | The addon list, the parts of Fathom, the development commands |
| Addon READMEs | `Hubbub/README.md`, `Huddle/README.md`, `Larder/README.md`, `SealBark/README.md` | What a player sees |
| Changelogs | `Fathom/CHANGELOG.md`, `Hubbub/CHANGELOG.md`, `Huddle/CHANGELOG.md`, `Larder/CHANGELOG.md`, `SealBark/CHANGELOG.md` | Every change a player can notice. New entries go under `## X.Y.Z (unreleased)` at the top. A fix in shared module code gets an entry in Fathom's changelog and in the standalone's. |
| Store texts | `*/CURSEFORGE.md`, `*/DESCRIPTION.md` | The CurseForge pages |
| Screenshots | `docs/huddle/*.png` | The UI they show |
| Agent instructions | `AGENTS.md`; the team in `team/` (`.claude/agents/` and `.github/agents/` are generated from it) | The code and the checks |

Rules that apply to these documents:

- `tools/release_check.lua` reads the changelogs' `## ` headings, and `tools/check_name.lua` reads every file for the old project name. An edit to a document can fail the full check.
- An addon with a UI shows screenshots of it in its description and README (asked for by the user on 2026-11-22). Agents cannot take in-game screenshots; ask the user.
- When a release is handed to the user to publish, the hand-over includes that version's changelog entry (asked for by the user on 2026-11-22).
- There is no wiki, ADR folder or diagram model in the repository. Whether any exists elsewhere: unknown — ask user.

### Actions requiring user approval

Every one of these needs the user's explicit approval, every time:

- Merging a pull request. Committing, pushing a branch and opening a pull request need no approval (2026-12-12).
- Releases and tags: changing a TOC `## Version:`, dating a changelog heading, pushing a tag `<addon>-vX.Y.Z`, or running the Release workflow by hand.
- Deploys: anything that uploads to CurseForge or publishes a GitHub Release.
- Changing repository settings, secrets or variables (`CF_API_KEY`, `CURSEFORGE_GAME_VERSIONS`).
- Deleting data: files outside `dist/` and temporary folders, branches, tags, releases, and anything in a player's `WTF` or saved variables folders.
- Database migrations against shared environments: there are none. A change to a saved-variables schema or migration is the nearest thing; treat it as a contract change (it goes through Torsten, the integration member), and it needs an in-game pass by the user before release.
- Running `tools/rename.lua` without `--dry-run`. It rewrites the whole tree.
- Writing into a game installation's `Interface/AddOns` folder (`tools/build.lua --install`, or copying by hand). The user has told Claude Code that installing or replacing addons in their own Forever AddOns folder needs no confirmation (2026-11-22). Whether that standing approval also covers the agents in this team: unknown — ask user. Until confirmed, ask.

## Team

This project has an agent team led by Börje.

- Start with plain `claude`. Börje is the default agent here. With Copilot, start with `copilot --agent borje`.
- The team is defined in `team/`: `team/team.toml` has the roster, the checks and the finish mode, and `team/members/<id>.md` has each member's text.
- The files under `.claude/agents/` and `.github/agents/` are generated from `team/`. Do not edit them by hand.
- Plans are written to `docs/plans/<date>-<topic>.md`.
- Routines run as `general-purpose` on purpose.
- Finish is `pr`. The team may commit, push branches and open pull requests without asking. The user merges (rebase-merge only).
- Members: Börje (leader), Algot (developer), Gudrun (reviewer), Ester (tester), Torsten (integration), Barbro (security reviewer).
