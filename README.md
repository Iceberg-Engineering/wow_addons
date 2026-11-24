# wow_addons

A collection of World of Warcraft addons. Each addon lives in its own top-level folder; copy that folder into your `Interface/AddOns` directory to install it.

## Addons

| Addon | What it does |
| --- | --- |
| [Larder](Larder/README.md) | Two self-updating macros for your best food/healthstone/healing potion and water/mana gem/mana potion. |
| [Huddle](Huddle/README.md) | A better Looking For Group list: filter by level, role, dungeon, mood and class, and sort by any column. |

**In development:** Fettle (working name), a complete, lightweight UI replacement made of load-on-demand parts, not released yet. Today it has the core (settings window, themes, Edit Mode positions, profiles per character, `/fettle perf`), Huddle and Larder built in with a switch-over from the separate addons, and unit frames and cast bars. The separate Larder and Huddle downloads are built from the same code. See the [design](docs/fettle/DESIGN.md) and the [roadmap](docs/fettle/ROADMAP.md) for what comes next.

Each addon keeps its own changelog next to its code: [Fettle](Fettle/CHANGELOG.md), [Larder](Larder/CHANGELOG.md), [Huddle](Huddle/CHANGELOG.md).

## Development

Lint and unit tests run headless against a mocked WoW API. CI runs all of these on every pull request:

```sh
luacheck .
lua5.1 tests/run.lua        # Larder
lua5.1 tests/huddle.lua     # Huddle
lua5.1 tests/build.lua      # the build script
(for f in tests/fettle/*.lua; do lua5.1 "$f" || exit 1; done)   # Fettle: core, modules, both hosts
lua5.1 tools/check_secrets.lua   # no comparisons or maths on values the game may hide
lua5.1 tools/release_check.lua   # TOC versions and changelogs agree
```

Changelogs use `## X.Y.Z (YYYY-MM-DD)` headings, or `## X.Y.Z (unreleased)` at the top for changes not released yet. Version numbers change only in release commits (`chore(<addon>): release X.Y.Z`). Pushing a tag such as `larder-v0.2.2` builds that addon's zip and publishes a GitHub Release with its changelog section.

Build the release zips into `dist/` (and optionally copy them into your AddOns folder):

```sh
lua5.1 tools/build.lua [--install <path to Interface/AddOns>]
```

The build is reproducible: the same commit always gives the same zip bytes, and `dist/SHA256SUMS` lists the checksum of each zip built. CI attaches the zips and checksums to every pull request as the `addon-zips` artifact; a release tag attaches its zip and checksum to the GitHub Release.

## License

MIT. See [LICENSE](LICENSE). The bundled fonts (`Fettle/media/fonts`, copied into each standalone zip as `media/fonts`) keep their own SIL Open Font License, included next to them.
