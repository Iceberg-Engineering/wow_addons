# Huddle changelog

All notable changes to Huddle. Versions follow [Semantic Versioning](https://semver.org/).

## 0.4.0 (unreleased)

- A **Zone** column shows the zone the group's leader (or the player) is in, as the game reports it. A tag in front of it says how near they are: **[in]** when the leader is already inside the dungeon, **[D]** when they are in the dungeon's entrance zone or the zone next to it, and **[here]** when they are in your own zone. Sort by Zone to get in the dungeon first, then near it, then your zone, then the rest. Dungeons Huddle has no zone data for (a new one, say) show the zone and no tag. The window is a little wider to fit the column. Zone changes update the list.
- A **Near the dungeon only** filter hides groups whose leader is neither in nor near their dungeon. It is off by default and saved with the other filters.

## 0.3.0 (2026-11-25)

- A **Role Check** button, like the one on the game's own listing tab. It shows at the bottom left of Huddle's window while you're in a group, on the list and on your listing page. The group leader or an assistant presses it to ask everyone to pick their role; for anyone else it is greyed out and says why.
- The game's popups (the role check, ready checks, group invites) now show on top of Huddle's window instead of behind it.
- A fourth way to meet the game's Looking For Group panel: **Options > Close it and open nothing** (or `/huddle mode hide`) closes the panel as it opens, so its key opens nothing. `/huddle` and Huddle's key binding still open Huddle, and the Who list from `/who` still shows.
- A damaged or hand-edited settings file no longer stops Huddle loading: a setting of the wrong kind goes back to its default, a saved window position that doesn't make sense puts the window at its default place, and one line in chat names what was reset.
- A mistyped command now says so ("Unknown command 'xyz'. Type /huddle help.") instead of a shorter note.
- The group list stays smooth with many listings: scrolling and clicking no longer re-read every listing, and the window no longer runs code every frame.
- Player names and the search box now show Cyrillic, Greek and other alphabets on every game language.
- Fixed a possible error in the group list or a member tooltip when the game hides some group details.
- Small grey text is a little brighter and easier to read, and buttons light up more clearly under the mouse.
- A smaller download: an unused font and the listing artwork are no longer in the zip. Each release now lists its checksum, so you can check the zip you downloaded.
- Buttons and boxes have clearer borders, and a greyed-out button tells you why when you point at it (for example "Only the group leader or an assistant can invite").
- Opening the game's Looking For Group panel no longer flashes it up for a moment before Huddle's list takes its place.

## 0.2.1 (2026-11-24)

- On Russian, Korean and Chinese game clients Huddle's window now uses the game's own font, so text no longer shows as empty boxes.

## 0.2.0 (2026-11-23)

- List yourself, or your group as its leader, right from Huddle. Press **List yourself** in the title bar, pick dungeons, a mood and your roles, add a note, and you're listed. The same page updates or removes your listing. `/huddle list` opens it too.
- Opens whenever you open the Looking For Group panel, on any tab (except the Who list from `/who`), not only the browse tab. Don't want that? Pick **Options > Leave it alone** in Huddle's title bar, or type `/huddle mode off`.

## 0.1.1 (2026-11-22)

- The AddOns list shows the flag icon again, the same one as on CurseForge.

## 0.1.0 (2026-11-22)

- New addon **Huddle**: a better Looking For Group list. It opens in place of the browse tab of the game's Looking For Group panel (or next to it, or only with `/huddle`; pick in Options). Filter by level range, role, mood, class, dungeon, players or groups, and search names, notes and dungeons. Click any column to sort. Send Message, Group Invite and Ask to join (for groups) work from the selected row; double-click whispers. Your filters, sort and window position are saved.
