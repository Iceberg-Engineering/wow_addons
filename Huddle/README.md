# Huddle

A better **Looking For Group** list for WoW Forever. Huddle shows the same people and groups as the game's Looking For Group panel, in a bigger window with filters and sortable columns.

![Huddle showing the dungeon list, newest first, with the filters on the left](../docs/huddle/huddle-list.png)

## What it does

- **Filters** on the left:
  - **Show:** everyone, only solo players, or only groups.
  - **Level:** a range, or **Near me** for five levels either side of yours.
  - **Roles:** Tank, Healer, Damage. For a player, the roles they can play. For a group, the roles it still needs.
  - **Mood:** Learning, Relaxed, Competitive, Carry Offered (the mood people pick when they list).
  - **Class:** any mix of classes. A group matches if anyone in it is of that class.
  - **Near the dungeon only:** hides groups whose leader is not inside the dungeon, in its entrance zone or in the zone next to it (off by default).
  - **Hide unlisted:** hides listings that were taken down since the search (on by default).
  - A search box for names, notes and dungeon names.
- **Category and dungeons** at the top choose what to search for. Leave dungeons on "Any dungeon" to get everything in the category, then narrow it down.
- **Sorting:** click a column (Name, Lvl, Class, Roles, Dungeon, Zone, Mood, Size, Listed). Click it again to flip the order. Your own listing stays at the top and unlisted ones at the bottom.
- **Zone:** the zone the leader is in, tagged **[in]** when they are inside the dungeon, **[D]** when they are near its entrance and **[here]** when it is your own zone. Sorting by Zone puts inside the dungeon first, then near it, then your zone. A dungeon Huddle has no zone data for shows the zone and no tag.

![Huddle sorted by Zone: leaders inside the dungeon first, then near its entrance](../docs/huddle/huddle-zone.png)

- **Send Message** and **Group Invite** work like the game's buttons. For a group, the invite button becomes **Ask to join**. Double-click a row to whisper, right-click for a menu, hover for the details (all dungeons, note, members).
- **Role Check** at the bottom left while you're in a group: as leader or assistant, ask everyone to pick their role, like the button on the game's own listing tab.
- Filters, sorting and the window position are saved.
- **List yourself** (or **List your group** as its leader) from the title bar, without leaving Huddle. Pick the dungeons, a mood, your roles and "new player friendly", write a note, and press the button. Your search's dungeons are picked to start with. Once you're listed the button says **Your listing**, where you can update or remove it.

![Huddle narrowed to one dungeon: two matches, 65 hidden by the filters](../docs/huddle/huddle-one-dungeon.png)

![Huddle's listing page: pick dungeons, a mood and your roles, add a note, and list yourself](../docs/huddle/huddle-listing.png)

## How it meets the game's panel

By default, opening the game's Looking For Group panel (on any tab except the Who list from `/who`) opens Huddle instead. To turn that off, pick **Options > Leave it alone** in Huddle's title bar, or type `/huddle mode off`:

| Mode | What happens |
| --- | --- |
| `replace` (default) | Huddle opens in place of the game's panel. |
| `beside` | Huddle opens next to the game's panel, and closes with it. |
| `off` | The game's panel is left alone. Open Huddle with `/huddle`, its key binding, or the Huddle flag next to the gear on the game's browse tab. |
| `hide` | The game's panel closes as it opens, so its key opens nothing (the Who list from `/who` still shows). Open Huddle with `/huddle` or its key binding, and the game's panel with **Options > Open the game's panel** or `/huddle blizzard`. |

**Options > Open the game's panel** shows the game's own panel. After that, it stays as it is until you close it; the next time you open it, Huddle takes over again.

In `beside` mode, a Huddle window you already had open on its own stays where it is.

In combat Huddle never closes the game's panel for you.

## Commands

| Command | Effect |
| --- | --- |
| `/huddle` | Open or close the window |
| `/huddle mode replace` / `beside` / `off` / `hide` | How Huddle meets the game's panel |
| `/huddle list` | List yourself (or your group) |
| `/huddle blizzard` | Open the game's own panel |
| `/huddle clear` | Clear all filters |
| `/huddle reset` | Move the window back to the middle of the screen |
| `/huddle help` | List the commands |

There is also a key binding, **Open or close Huddle**, under Key Bindings > AddOns.

## Under the hood (and why it stays out of trouble)

The panel in WoW Forever is the game's "vanilla style" group finder (`Blizzard_GroupFinder_VanillaStyle`), built on `C_LFGList`. Huddle reads the same search results the panel reads.

- **Searching** (`C_LFGList.Search`) needs a mouse click or key press, so Huddle only searches when you press **Search** or pick a category in its menu. Results the game's panel fetched show up in Huddle too.
- **Secret values:** during boss fights and rated content the game hides search results from addons. Huddle doesn't read them then (it says so in the list), and skips any field that comes back hidden.
- **Invites and whispers** use the same calls as the game's buttons (`C_PartyInfo.InviteUnit`, `ChatFrameUtil.SendTell`), from your click. **Ask to join** is Huddle's own addition (the game's panel can't do it) and uses `C_PartyInfo.RequestInviteFromUnit`.
- **Listing** uses the game's own calls (`C_LFGList.CreateListing`, `UpdateListing`, `RemoveListing`, and `C_LFGListRoles.SetRoles` for your roles), only from your click. The note box is the game's own: the game reads your note straight from it and won't take one from an addon, so Huddle borrows that box while its listing page is open (out of combat; if the game's own listing tab is open, Huddle closes the game's panel first) and hands it back after. Categories where the game picks the activities itself and requires a note are left to the game's panel.
- Huddle never touches the game's panel in combat and doesn't replace any of its code. It hooks the panel's show and hide.

## License

MIT, by Iceberg Engineering AB (see [LICENSE](LICENSE)). The bundled fonts keep their own SIL Open Font License.

If Huddle finds you a group and we meet some day, you can buy us a beer.
