# AGENTS.md

A guide for coding agents (and people) working in this repository. The player-facing overview is [README.md](README.md); Fathom's design is [docs/fathom/DESIGN.md](docs/fathom/DESIGN.md) and its plan is [docs/fathom/ROADMAP.md](docs/fathom/ROADMAP.md).

## What this is

World of Warcraft addons for **WoW Forever**: vanilla content on the modern Mainline client (TOC `## Interface: 16001, 120105`, CurseForge game version 1.60.1). One addon per top-level folder:

| Addon | Folder(s) | Tag format | What it is |
| --- | --- | --- | --- |
| Fathom | `Fathom/`, `Fathom_*/` | `fathom-vX.Y.Z` | The flagship: a modular UI replacement. Its Chat, LFG and Larder parts are Hubbub, Huddle and Larder |
| Hubbub | `Hubbub/` | `hubbub-vX.Y.Z` | Chat window with account-wide tabs |
| Huddle | `Huddle/` | `huddle-vX.Y.Z` | Filterable, sortable Looking For Group list |
| Larder | `Larder/` | `larder-vX.Y.Z` | Self-updating food, drink, potion and buff food macros |
| SealBark | `SealBark/` | `sealbark-vX.Y.Z` | Paladin alert when fighting without a Seal or an Aura |

The standalone Hubbub, Huddle and Larder are assembled by `tools/build.lua` from Fathom's parts (`tools/standalones.lua`). Don't copy repo folders into an AddOns folder; build them.

## Verification matrix

| What changed | Command |
| --- | --- |
| Anything (run before every push; same as CI) | `lua5.1 tools/check.lua` |
| Larder or Huddle (standalone and Fathom module) | `lua5.1 tests/larder.lua`, `lua5.1 tests/huddle.lua` |
| Hubbub, SealBark | `lua5.1 tests/hubbub.lua`, `lua5.1 tests/sealbark.lua` |
| Fathom core or a part | `lua5.1 tests/fathom/<suite>.lua` |
| Build or rename tooling | `lua5.1 tests/build.lua`, `lua5.1 tests/rename.lua` |
| Release zips | `lua5.1 tools/build.lua [--install <path to Interface/AddOns>]` |
| Behaviour in the game | Only the maintainer can check this. List what needs an in-game look |

`tools/check.lua` runs luacheck, every suite under `tests/`, `tools/check_secrets.lua`, `tools/check_name.lua` and `tools/release_check.lua`. On a fresh Linux box: `apt-get install -y lua5.1 lua-check zip unzip` (`tests/build.lua` needs `unzip`). Without luacheck the local run skips lint, but CI fails; new WoW globals go in `.luacheckrc`. CI pins luacheck 1.2.0; distro packages may be older.

## How work is done

- **One PR per roadmap item.** Conventional Commits with the addon as scope: `feat(fathom):`, `fix(larder):`, `docs:`, `ci:`, `chore(<addon>): release X.Y.Z`; `!` for breaking changes.
- **Every PR gets an independent, context-free review** before it goes to the maintainer. Author and reviewer iterate until both are satisfied.
- **The maintainer tests every PR in game, and a PR merges only after their OK**, with **Rebase and merge** (never squash). Keep branches rebased on `main`; never merge `main` into them. After a rebase, check for leftover conflict markers before pushing.
- **Every user-visible PR adds a plain-language changelog entry** under `## X.Y.Z (unreleased)` at the top of that addon's `CHANGELOG.md`.
- Keep the roadmap's status column, DESIGN's build status table and the README's addon table current as work merges.
- **Keep CI minutes low.** CI runs on pull requests only. A PR that touches only `docs/**`, `README.md`, `CURSEFORGE.md` or `DESCRIPTION.md` files skips CI; anything else (this file, `agents/`, changelogs) runs it. Run `lua5.1 tools/check.lua` locally and push after review, so a PR costs about one CI run.
- After each roadmap round, fresh reviewers do a full project review (security, performance, reliability, code quality, accessibility/UX, cost, ops) that feeds the next roadmap. Incoming feedback (issues, CurseForge comments) is investigated ticket by ticket.
- **This repository is public.** No personal names, e-mail addresses or private paths in tracked files: write "the maintainer", or just the date.

## Releases

Versions follow semver (features bump minor, fixes bump patch, breaking changes bump major) and change only in a release commit. While an addon is 0.x a breaking change bumps minor; Fathom stays 0.x until every roadmap module has shipped once (a 1.0.0 would also switch the CurseForge release type from Beta to Release).

1. Release PR titled and committed as `chore(<addon>): release X.Y.Z`: sets `## Version` in every TOC of that addon, dates the changelog heading `## X.Y.Z (YYYY-MM-DD)`, updates the README table (and for Fathom the roadmap, DESIGN and the pinned version in `tests/fathom/core.lua`). CI's "Versions change only in release PRs" step fails a PR that changes a TOC version unless its title is `chore(<addon>): release X.Y.Z` (the local check can't catch this); `tools/release_check.lua` checks that TOC versions and changelogs agree.
2. After merge, the maintainer pushes an annotated tag on the release commit: `git tag -a <addon>-vX.Y.Z <sha> -m "<Addon> X.Y.Z"`. Hand them the tag, the full SHA and that version's changelog section, ready to paste.
3. `.github/workflows/release.yml` builds the zip, makes the GitHub Release with the changelog section, and uploads to CurseForge when the TOC has `## X-Curse-Project-ID` (repository secret `CF_API_KEY`; game version name from the first Interface number, override with the repository variable `CURSEFORGE_GAME_VERSIONS`). Release type is Beta while the version is 0.x.
4. A manual run (Actions, Release, Run workflow) uploads to CurseForge only with "Also upload to CurseForge" ticked. Use "Re-run failed jobs" only: re-running all jobs uploads a duplicate file.

Listings: `<Addon>/DESCRIPTION.md` should be the paste-ready CurseForge description and `<Addon>/CURSEFORGE.md` the summary, categories and shot list (today Larder keeps its description inside `CURSEFORGE.md`). Every addon with a UI should show screenshots in its listing and README, with repo copies in `docs/<addon>/` (today only Hubbub and Huddle have copies there and only Huddle's README shows them; Fathom has no README of its own). Icons: 400×400 PNG at `<Addon>/media/icon-400.png`, in-game 64×64 TGA at `media/logo.tga`. Before proposing a new addon name, check CurseForge, Wago and WoWInterface.

Licence: MIT, copyright Iceberg Engineering AB, with the "buy us a beer" line. Look: RaidSage's design language (single line-drawn mark on a 48-unit grid, round caps, no fills, cream `#F3E9D8`, orange `#FF8000`, dark `#15100B`); Fathom's porthole icon is the one exception.

## Game rules

The Forever client has the modern secret-value restrictions.

- **Never read auras in combat or from tainted code.** In combat the aura APIs error for addon code and `UNIT_AURA` payloads are secret. Fathom shows auras through the game's `CustomAuraContainerTemplate` (only `CustomAuraContainerSharedMixin` is public).
- Never compare, do maths on or concatenate without `pcall` a value that may be secret (`issecretvalue`); pass health, absorbs and range to StatusBar and `*FromBoolean` setters. `tools/check_secrets.lua` enforces part of this.
- Never write fields on Blizzard frames (taint). Hook with `hooksecurefunc`; reparent rather than modify.
- Event-driven code only, no `OnUpdate` polling; minimal memory and CPU. A Fathom part that is switched off is never loaded.
- Every game frame Fathom covers offers Fathom's, the game's, both (where two can show) or hidden.
- Use `C_Container`, `C_Item`, `C_Spell` and friends, not Classic-era globals. Check changes against the Blizzard UI source (`Gethe/wow-ui-source`, branches `forever` and `live`).
- Secure buttons with `ActionButtonUseKeyDown` act on key-down; register for both. Set a font before `FontString:SetText`.
- Scope: Fathom does not do nameplates and does not duplicate OneForAll; it steps aside for Bagnon and stays out of DialogueUI's window. In Fathom's settings window a page's sections are its tab entries in the side list, and each section fits the smallest window at 100% text without scrolling (`tests/fathom/page_budget.lua`); Action bars, with one scrolling tab per bar, is the only exception.
- While levelling (below 60, XP gain on) and not already Well Fed, Larder's food and water macros pick bonus-XP items first (some Well Fed food also gives bonus XP in Forever); other Well Fed food stays out of the food and water macros unless the player allows it. The Larder Buff macro eats buff food by design.

## Standing permissions

- Installing a test build of the addon under test into the maintainer's own AddOns folder is pre-approved when an agent runs on the maintainer's machine: `lua5.1 tools/build.lua --only <addon> --install <AddOns path>`, only for addons already installed there (it replaces their folders; without `--only` it installs every addon, and an enabled standalone Hubbub, Huddle or Larder switches off Fathom's matching part). Say that you did it and ask them to `/reload`.
- Every commit, push, tag, merge, release and upload needs the maintainer's approval.

## Agent Names

This repository defines a small agent team: a leader who delegates and never writes code, a developer, a tester, an independent reviewer, a security reviewer, an architect for the documents, and an integration owner for every contract with the game client, other addons and CurseForge. The definitions live in [`agents/`](agents/) (one file per role, the single source of truth), and [`agent-names.md`](agent-names.md) maps each role to its name, model tier and concrete model, and lists the generated copies for specific tools (`.claude/agents/`).
