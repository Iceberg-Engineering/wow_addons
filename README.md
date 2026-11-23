# wow_addons

A collection of World of Warcraft addons. Each addon lives in its own top-level folder; copy that folder into your `Interface/AddOns` directory to install it.

## Addons

| Addon | What it does |
| --- | --- |
| [Larder](Larder/README.md) | Two self-updating macros for your best food/healthstone/healing potion and water/mana gem/mana potion. |
| [Huddle](Huddle/README.md) | A better Looking For Group list: filter by level, role, dungeon, mood and class, and sort by any column. |

**In planning:** Fettle (working name), a complete, lightweight UI replacement made of load-on-demand modules. See the [design](docs/fettle/DESIGN.md) and [roadmap](docs/fettle/ROADMAP.md).

Each addon keeps its own changelog next to its code: [Larder](Larder/CHANGELOG.md), [Huddle](Huddle/CHANGELOG.md).

## Development

Lint and unit tests run headless against a mocked WoW API:

```sh
luacheck .
lua5.1 tests/run.lua
lua5.1 tests/huddle.lua
lua5.1 tests/build.lua
```

Build the release zips into `dist/` (and optionally copy them into your AddOns folder):

```sh
lua5.1 tools/build.lua [--install <path to Interface/AddOns>]
```

CI attaches the zips to every pull request and tag build as the `addon-zips` artifact.

## License

MIT. See [LICENSE](LICENSE). Fonts bundled with an addon (for example `Larder/media/fonts`) keep their own SIL Open Font License, included next to them.
