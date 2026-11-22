# Rallypoint

A better **Looking For Group** list for WoW Forever. Rallypoint shows the same people and groups as the game's Looking For Group panel, in a bigger window with filters and sortable columns.

## What it does

- **Filters** on the left:
  - **Show:** everyone, only solo players, or only groups.
  - **Level:** a range, or **Near me** for five levels either side of yours.
  - **Roles:** Tank, Healer, Damage. For a player, the roles they can play. For a group, the roles it still needs.
  - **Mood:** Learning, Relaxed, Competitive, Carry Offered (the mood people pick when they list).
  - **Class:** any mix of classes. A group matches if anyone in it is of that class.
  - **Hide unlisted:** hides listings that were taken down since the search (on by default).
  - A search box for names, notes and dungeon names.
- **Category and dungeons** at the top choose what to search for. Leave dungeons on "Any dungeon" to get everything in the category, then narrow it down.
- **Sorting:** click a column (Name, Lvl, Class, Roles, Dungeon, Mood, Size, Listed). Click it again to flip the order. Your own listing stays at the top and unlisted ones at the bottom.
- **Send Message** and **Group Invite** work like the game's buttons. For a group, the invite button becomes **Ask to join**. Double-click a row to whisper, right-click for a menu, hover for the details (all dungeons, note, members).
- Filters, sorting and the window position are saved.

## How it meets the game's panel

By default, opening the browse tab of the game's Looking For Group panel opens Rallypoint instead. Change it with **Options** in Rallypoint's title bar, or `/rallypoint mode`:

| Mode | What happens |
| --- | --- |
| `replace` (default) | Rallypoint opens in place of the browse tab. |
| `beside` | Rallypoint opens next to the game's panel, and closes with it. |
| `off` | The game's panel is left alone. Open Rallypoint with `/rallypoint`, its key binding, or the **Rallypoint** button on the game's panel. |

**List yourself** (title bar) opens the game's own listing tab, since listing works best there. **Options > Open the game's panel** shows the game's browse tab. After either, the game's panel stays as it is (browse tab included) until you close it; the next time you open it, Rallypoint takes over again.

In `beside` mode, a Rallypoint window you already had open on its own stays where it is.

In combat Rallypoint never closes the game's panel for you.

## Commands

| Command | Effect |
| --- | --- |
| `/rallypoint` or `/rally` | Open or close the window |
| `/rallypoint mode replace` / `beside` / `off` | How Rallypoint meets the game's panel |
| `/rallypoint blizzard` | Open the game's own panel |
| `/rallypoint clear` | Clear all filters |
| `/rallypoint reset` | Move the window back to the middle of the screen |
| `/rallypoint help` | List the commands |

There is also a key binding, **Open or close Rallypoint**, under Key Bindings > AddOns.

## Under the hood (and why it stays out of trouble)

The panel in WoW Forever is the game's "vanilla style" group finder (`Blizzard_GroupFinder_VanillaStyle`), built on `C_LFGList`. Rallypoint reads the same search results the panel reads.

- **Searching** (`C_LFGList.Search`) needs a mouse click or key press, so Rallypoint only searches when you press **Search** or pick a category in its menu. Results the game's panel fetched show up in Rallypoint too.
- **Secret values:** during boss fights and rated content the game hides search results from addons. Rallypoint doesn't read them then (it says so in the list), and skips any field that comes back hidden.
- **Invites and whispers** use the same calls as the game's buttons (`C_PartyInfo.InviteUnit`, `ChatFrameUtil.SendTell`), from your click. **Ask to join** is Rallypoint's own addition (the game's panel can't do it) and uses `C_PartyInfo.RequestInviteFromUnit`.
- Rallypoint never touches the game's panel in combat and doesn't replace any of its code. It hooks the browse tab's show and hide.

## License

MIT, by Iceberg Engineering AB (see [LICENSE](LICENSE)). The bundled fonts keep their own SIL Open Font License.

If Rallypoint finds you a group and we meet some day, you can buy us a beer.
