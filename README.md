# wow_addons

A collection of World of Warcraft addons for WoW Forever.

To install one, download its zip from the repository's [Releases](../../releases) (or CurseForge) and unzip it into your `Interface/AddOns` folder. Don't copy the folders in this repository: Fathom's parts and the standalone Chinwag, Huddle and Larder are put together from several folders by the build (`tools/build.lua`, below).

## Addons

| Addon | What it does |
| --- | --- |
| [Larder](Larder/README.md) | Three self-updating macros: your best food, healthstone or healing potion; your best water, mana gem or mana potion; and the right buff food for your spec. |
| [Huddle](Huddle/README.md) | A better Looking For Group list: filter by level, role, dungeon, mood and class, and sort by any column. |
| [SealBark](SealBark/README.md) | Paladins: an alert, and a seal's bark, when you fight without a Seal or an Aura. |
| [Chinwag](Chinwag/README.md) | A chat window whose tabs, channels, colours and positions are the same on every character of your account. |

**Coming soon:** Fathom, a complete, lightweight UI replacement made of load-on-demand parts. A part you switch off is never loaded and costs nothing. Its first release, 0.1.0 (Beta), comes after an in-game test pass. Chinwag, Huddle and Larder are built into it, and their separate downloads are built from the same code.

| Part of Fathom | What it does |
| --- | --- |
| Core | Settings window (`/fathom`), a first-run setup guide, themes and a theme editor, fonts and text sizes, window size, profiles per character, spec and role with import and export, Edit Mode positions, a minimap button, `/fathom perf`, and a switch-over from the separate Chinwag, Huddle and Larder |
| Unit frames | Player, target, target-of-target, focus and pet frames, cast bars and class power, with heal prediction and absorbs |
| Party and raid frames | Party and raid frames for up to 40, sorting by group or role, click-casting (the game's Click Bindings and Clique) and heal prediction |
| Action bars | Bars 1 to 8, pet and stance bars, and keybind mode |
| Bags | One bag window with search, item level and sell junk, a bank window, sorting and categories |
| Minimap | Square or round minimap with clock, coordinates and indicators, and a drawer for other addons' buttons |
| Tooltips | Themed tooltips with class colours, target, health, and item level and spec of other players |
| Data bars | XP and reputation bars, the micro menu and the bag bar |
| Skins | The game's quest tracker, world map, character panel, talent window and spellbook in your theme |
| Chat, Huddle, Larder | Chinwag's chat, Huddle's group finder and Larder's macros, built in |

Every frame Fathom replaces can be Fathom's, the game's, or hidden (both where two can show). See the [design](docs/fathom/DESIGN.md) and the [roadmap](docs/fathom/ROADMAP.md) for what comes next.

Each addon keeps its own changelog next to its code: [Fathom](Fathom/CHANGELOG.md), [Larder](Larder/CHANGELOG.md), [Huddle](Huddle/CHANGELOG.md), [Chinwag](Chinwag/CHANGELOG.md), [SealBark](SealBark/CHANGELOG.md).

## Development

Lint and unit tests run headless against a mocked WoW API. One command runs every check CI runs, and exits non-zero if any fails:

```sh
lua5.1 tools/check.lua
```

It works from any folder. It runs `luacheck .` (skipped with a note when luacheck isn't installed; under CI a missing luacheck fails), every test suite under `tests/` (a new suite is picked up on its own), `tools/check_secrets.lua` (no comparisons or maths on values the game may hide), `tools/check_name.lua` (no old name left after a rename, and text uses the name constant; see [Renaming](docs/fathom/DESIGN.md#renaming)) and `tools/release_check.lua` (TOC versions and changelogs agree). Each suite also runs on its own, for example `lua5.1 tests/huddle.lua`. The suites: `tests/larder.lua` (Larder) and `tests/huddle.lua` (Huddle), which run every case against both the standalone build and the Fathom module; `tests/chinwag.lua` (Chinwag); `tests/build.lua` (the build script); `tests/rename.lua` (the rename tool, on a copy of the tree); and `tests/fathom/*.lua` (Fathom's core, modules and both hosts). All but the Chinwag and build suites run on the one mock client in `tests/lib/wow.lua`, which loads each addon from its real TOC (`T.loadAddon`, and `T.loadStandalone` for a standalone build put together as `tools/build.lua` does).

Changelogs use `## X.Y.Z (YYYY-MM-DD)` headings, or `## X.Y.Z (unreleased)` at the top for changes not released yet. Version numbers change only in release commits (`chore(<addon>): release X.Y.Z`). Pushing a tag such as `larder-v0.2.2` builds that addon's zip and publishes a GitHub Release with its changelog section. When the addon's TOC has `## X-Curse-Project-ID: <number>`, the same zip and notes also go to that CurseForge project (needs the repository secret `CF_API_KEY`; see `.github/workflows/release.yml`).

Build the release zips into `dist/` (and optionally copy them into your AddOns folder):

```sh
lua5.1 tools/build.lua [--install <path to Interface/AddOns>]
```

The build is reproducible: the same commit always gives the same zip bytes, and `dist/SHA256SUMS` lists the checksum of each zip built. CI attaches the zips and checksums to every pull request as the `addon-zips` artifact; a release tag attaches its zip and checksum to the GitHub Release.

## License

MIT. See [LICENSE](LICENSE). The bundled fonts (`Fathom/media/fonts`, copied into each standalone zip as `media/fonts`) keep their own SIL Open Font License, included next to them. SealBark's bark sound is synthesised by `tools/make_seal_bark.py`, so it is ours and MIT too.
