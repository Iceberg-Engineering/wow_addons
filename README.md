# WoW Forever addons by Iceberg Engineering

World of Warcraft addons made for **WoW Forever**: the vanilla world on the modern game client. They are not for Classic Era, and they don't load there.

The flagship is **Fathom**, a complete, lightweight replacement for the game's interface. The smaller addons below each do one job. Hubbub, Huddle and Larder are also built into Fathom, so you don't need them separately if you use Fathom.

## Get them

- **CurseForge app or website:** search for Fathom, Hubbub, Larder or Huddle.
- **GitHub:** download the addon's zip from [Releases](../../releases) and unzip it into `World of Warcraft/_forever_/Interface/AddOns`.

Don't copy the folders in this repository into your AddOns folder. Fathom's parts and the standalone Hubbub, Huddle and Larder are put together from several folders by the build (see [Development](#development)).

## The addons

| Addon | Version | What it does | Get it |
| --- | --- | --- | --- |
| [Fathom](Fathom/CHANGELOG.md) | 0.4.0 | A complete, lightweight UI replacement in parts you switch on one by one. A part you switch off is never loaded and costs nothing. | [CurseForge](https://www.curseforge.com/projects/1831377), [Releases](../../releases) |
| [Larder](Larder/README.md) | 0.4.0 | Three self-updating macros: your best food, healthstone or healing potion; your best water, mana gem or mana potion; and the right buff food for your spec. Also a reminder when you're levelling without a bonus-XP buff, and a group buff reminder. | [CurseForge](https://www.curseforge.com/wow/addons/larder), [Releases](../../releases) |
| [Huddle](Huddle/README.md) | 0.3.0 | A better Looking For Group list: filter by level, role, dungeon, mood and class, see whether a leader is in or near the dungeon, or in your zone, sort by any column, list yourself, and start a role check. | [CurseForge](https://www.curseforge.com/projects/1824975), [Releases](../../releases) |
| [SealBark](SealBark/README.md) | 0.1.0 | Paladins: an alert, and a seal's bark, when you fight without a Seal or an Aura. | [Releases](../../releases) |
| [Hubbub](Hubbub/README.md) | 0.1.1 | A chat window whose tabs, channels, colours and positions are the same on every character of your account. Also built into Fathom (its Chat part). | [CurseForge](https://www.curseforge.com/projects/1837637), [Releases](../../releases) |

![Huddle's group list, newest first, with the filters on the left](docs/huddle/huddle-list.png)

## Fathom

Every frame Fathom can replace gives you one choice: **Fathom's**, **the game's**, or **hidden** (and **both** where two can show). So you can, for example, use Fathom's raid frames with the game's party frames, or just hide a game frame you don't want. On your first login a short setup guide helps you pick a look, the parts you want and where the frames sit.

| Part | What it gives you |
| --- | --- |
| Core | The settings window (`/fathom`) with search, a first-run setup guide, two looks plus your own themes, fonts and text sizes, window size, profiles per character, spec and role with import and export, Edit Mode positions, a minimap button, `/fathom perf`, and moving your settings over from the separate Hubbub, Huddle and Larder |
| Unit frames | Player, target, target-of-target, focus and pet frames, cast bars, class power, a shot timer for ranged attacks, a personal resource bar, heal prediction and absorbs, and the target's and focus's buffs and debuffs |
| Party and raid frames | Party, and raid for up to 40 sorted by group or role, with your heals over time, the debuffs that matter, a dispel outline, range fading, ready check and status icons, heal prediction, and click-casting (the game's Click Bindings or Clique) |
| Action bars | Bars 1 to 10, pet and stance bars, show rules (combat, mouseover, your own macro conditions), range and mana colours, cooldown numbers, and a keybind mode |
| Bags | One bag window with search, item level, upgrade arrows, sell junk, sorting and categories, a bank window, and an All characters window with every character's bags and bank and your warband bank. It steps aside for Bagnon and other bag addons |
| Minimap | Square or round, any size, with clock, coordinates, zone, calendar, mail, frame rate, latency and durability, and a drawer for other addons' buttons |
| Tooltips | In your theme, with class colours, guild, target, a health bar, other players' item level and spec, and how many of an item you have on all your characters |
| Data bars | XP (with rested and quest XP), reputation and honor bars, and the game's micro menu and bag buttons in bars you can size and fade |
| Skins | The game's quest tracker, world map, character panel, talent window, spellbook, loot and roll frames, your buffs and debuffs, error messages and toasts, and the damage meter, in your theme |
| Gear | Item level, durability and a missing-enchant mark on your character panel |
| Quality of life | Small helpers you tick one by one: typing DELETE for you when you destroy an item, and a gold coin on the quest reward that sells for the most (on the game's quest window and DialogueUI's) |
| Chat, Huddle, Larder | Hubbub's chat, Huddle's group finder and Larder's macros, built in |

See the [design](docs/fathom/DESIGN.md) for how it works and the [issues](https://github.com/Iceberg-Engineering/wow_addons/issues) and [milestones](https://github.com/Iceberg-Engineering/wow_addons/milestones) for what comes next (the [roadmap page](docs/fathom/ROADMAP.md) explains how they are used).

## Changelogs

Each addon keeps its own changelog next to its code: [Fathom](Fathom/CHANGELOG.md), [Larder](Larder/CHANGELOG.md), [Huddle](Huddle/CHANGELOG.md), [Hubbub](Hubbub/CHANGELOG.md), [SealBark](SealBark/CHANGELOG.md). Each GitHub release has that version's notes.

## Bugs and ideas

Open an [issue](../../issues). For an error, paste the full error text (from BugGrabber or the game's error window), and say which addon and version you're on and what you were doing.

## Development

Lint and unit tests run headless against a mocked WoW API. One command runs every check CI runs, and exits non-zero if any fails:

```sh
lua5.1 tools/check.lua
```

It works from any folder. It runs `luacheck .` (skipped with a note when luacheck isn't installed; under CI a missing luacheck fails), every test suite under `tests/` (a new suite is picked up on its own), `tools/check_secrets.lua` (no comparisons or maths on values the game may hide), `tools/check_name.lua` (no old name left after a rename, and text uses the name constant; see [Renaming](docs/fathom/DESIGN.md#renaming)) and `tools/release_check.lua` (TOC versions and changelogs agree). Each suite also runs on its own, for example `lua5.1 tests/huddle.lua`. The suites: `tests/larder.lua` (Larder) and `tests/huddle.lua` (Huddle), which run every case against both the standalone build and the Fathom module; `tests/hubbub.lua` (Hubbub); `tests/sealbark.lua` (SealBark); `tests/build.lua` (the build script); `tests/rename.lua` (the rename tool, on a copy of the tree); and `tests/fathom/*.lua` (Fathom's core, modules and both hosts). All but the Hubbub, SealBark and build suites run on the one mock client in `tests/lib/wow.lua`, which loads each addon from its real TOC (`T.loadAddon`, and `T.loadStandalone` for a standalone build put together as `tools/build.lua` does).

Changelogs use `## X.Y.Z (YYYY-MM-DD)` headings, or `## X.Y.Z (unreleased)` at the top for changes not released yet. Version numbers change only in release commits (`chore(<addon>): release X.Y.Z`). Pushing a tag such as `larder-v0.3.0` builds that addon's zip and publishes a GitHub Release with its changelog section. When the addon's TOC has `## X-Curse-Project-ID: <number>`, the same zip and notes also go to that CurseForge project (needs the repository secret `CF_API_KEY`; see `.github/workflows/release.yml`).

Build the release zips into `dist/` (and optionally copy them into your AddOns folder):

```sh
lua5.1 tools/build.lua [--install <path to Interface/AddOns>]
```

The build is reproducible: the same commit always gives the same zip bytes, and `dist/SHA256SUMS` lists the checksum of each zip built. CI attaches the zips and checksums to every pull request as the `addon-zips` artifact; a release tag attaches its zip and checksum to the GitHub Release.

## License

MIT, copyright Iceberg Engineering AB, the makers of RaidSage. See [LICENSE](LICENSE). If our addons make your evenings in Azeroth better and we meet some day, you can buy us a beer. The bundled fonts (`Fathom/media/fonts`, copied into each standalone zip as `media/fonts`) keep their own SIL Open Font License, included next to them. SealBark's bark sound is synthesised by `tools/make_seal_bark.py`, so it is ours and MIT too.
