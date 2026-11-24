# wow_addons

A collection of World of Warcraft addons. Each addon lives in its own top-level folder; copy that folder into your `Interface/AddOns` directory to install it.

## Addons

| Addon | What it does |
| --- | --- |
| [Larder](Larder/README.md) | Two self-updating macros for your best food/healthstone/healing potion and water/mana gem/mana potion. |
| [Huddle](Huddle/README.md) | A better Looking For Group list: filter by level, role, dungeon, mood and class, and sort by any column. |
| [Chinwag](Chinwag/README.md) | A chat window whose tabs, channels, colours and positions are the same on every character of your account. |

**In development:** Fettle (working name), a complete, lightweight UI replacement made of load-on-demand parts, not released yet. Today it has the core (settings window, themes, Edit Mode positions, profiles per character, `/fettle perf`), Huddle and Larder built in with a switch-over from the separate addons, and unit frames and cast bars. The separate Larder and Huddle downloads are built from the same code. See the [design](docs/fettle/DESIGN.md) and the [roadmap](docs/fettle/ROADMAP.md) for what comes next.

Each addon keeps its own changelog next to its code: [Fettle](Fettle/CHANGELOG.md), [Larder](Larder/CHANGELOG.md), [Huddle](Huddle/CHANGELOG.md), [Chinwag](Chinwag/CHANGELOG.md).

## Development

Lint and unit tests run headless against a mocked WoW API. One command runs every check CI runs, and exits non-zero if any fails:

```sh
lua5.1 tools/check.lua
```

It works from any folder. It runs `luacheck .` (skipped with a note when luacheck isn't installed; under CI a missing luacheck fails), every test suite under `tests/` (a new suite is picked up on its own), `tools/check_secrets.lua` (no comparisons or maths on values the game may hide) and `tools/release_check.lua` (TOC versions and changelogs agree). Each suite also runs on its own, for example `lua5.1 tests/huddle.lua`. The suites: `tests/larder.lua` (Larder) and `tests/huddle.lua` (Huddle), which run every case against both the standalone build and the Fettle module; `tests/chinwag.lua` (Chinwag); `tests/build.lua` (the build script); and `tests/fettle/*.lua` (Fettle's core, modules and both hosts). All but the Chinwag and build suites run on the one mock client in `tests/lib/wow.lua`, which loads each addon from its real TOC (`T.loadAddon`, and `T.loadStandalone` for a standalone build put together as `tools/build.lua` does).

Changelogs use `## X.Y.Z (YYYY-MM-DD)` headings, or `## X.Y.Z (unreleased)` at the top for changes not released yet. Version numbers change only in release commits (`chore(<addon>): release X.Y.Z`). Pushing a tag such as `larder-v0.2.2` builds that addon's zip and publishes a GitHub Release with its changelog section.

Build the release zips into `dist/` (and optionally copy them into your AddOns folder):

```sh
lua5.1 tools/build.lua [--install <path to Interface/AddOns>]
```

The build is reproducible: the same commit always gives the same zip bytes, and `dist/SHA256SUMS` lists the checksum of each zip built. CI attaches the zips and checksums to every pull request as the `addon-zips` artifact; a release tag attaches its zip and checksum to the GitHub Release.

## License

MIT. See [LICENSE](LICENSE). The bundled fonts (`Fettle/media/fonts`, copied into each standalone zip as `media/fonts`) keep their own SIL Open Font License, included next to them.
