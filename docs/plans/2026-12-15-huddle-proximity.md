---
feature: huddle-proximity
phase: done
parts_total: 2
parts_done: 2
checks: check=pass build=pass review=pass tests=pass integration=pass security=pass ingame=pass
needs_you:
finish: pr
outcome: pr #222
---

# Huddle: where listed players are (roadmap H2)

## Goal

Huddle (`Fathom_LFG`, and the standalone Huddle built from it) shows where each listed group's leader is. It marks the group when the leader is near the dungeon or in your own zone. The player can sort by nearness and hide groups that are not near.

## What the game gives (H1, 2026-12-15)

The probe's findings are in DESIGN, Probe findings, "Huddle location check":

- `GetSearchResultLeaderInfo(id).areaName` and `GetSearchResultPlayerInfo(id, i).areaName` give each member's zone as a localized string.
- No position, coordinates or distance.
- `GetActivityInfoTable(activityID).mapID` gives the dungeon's instance map.
- `C_EncounterJournal.GetDungeonEntrancesForMap` returned no entrances in a zone with a new Forever dungeon. Huddle can't rely on it.

So "near" comes from zone names, compared against a table Huddle carries.

## Decided with the maintainer

- Each row shows the leader's zone.
- **Near the dungeon:** the leader is in the dungeon's entrance zone or in a zone next to it.
- **Near me:** the leader is in your own zone.
- A sort by nearness: near the dungeon, then near me, then the rest.
- A filter checkbox, "Near the dungeon only".

## Parts

### Part 1: probe follow-up (Algot, then the maintainer in game)

Files: `Fathom_Probe/Probe.lua`, `tests/fathom/probe.lua` and the DESIGN probe paragraph.

The check extends "Huddle location". As before, it records only counts and true or false, never a name or an ID.

- Over the sampled results, how many leader `areaName` values equal:
  - the name of a zone map (`C_Map.GetMapInfo(uiMapID).name`, where `mapType` is Zone, from the continents' children);
  - `GetRealZoneText()` and `GetSubZoneText()`, for results where `hasSelf` is true.

  This tells us whether `areaName` is a zone or a subzone, and whether it matches the map names Huddle would compare against.
- For each sampled activity, whether `C_Map` knows the activity's `mapID`, as true or false.

The maintainer then runs it:
- once in the Barrens or Westfall (a Classic entrance zone);
- once with their own group listed, so that `hasSelf` is true.

### Part 2: the feature (Algot)

Files:
- `Fathom_LFG/Core.lua`, `Browser.lua` and `Defaults.lua`;
- a new data file, `Fathom_LFG/Zones.lua`, added to both TOCs;
- `tests/huddle.lua` and `tests/fathom/lfg.lua`, plus the mock if needed;
- both changelogs, and the Huddle README and CURSEFORGE text.

- **Reading.** `Core.ReadResult` reads the leader's `areaName`. The value is text from another player's client, so the code limits its length, removes `|` and control characters, and treats an empty value or a missing field as "unknown".
- **Zone data (`Zones.lua`).**
  - Instance map ID to entrance `uiMapID`(s), for the Classic dungeons.
  - Each zone `uiMapID` to the zones next to it.
  - The data uses IDs only, no names. Names come from `C_Map.GetMapInfo` at run time, so localized clients work. Each name is looked up once and then cached.
- **Matching.** One function decides "near dungeon", "near me" or "unknown", so Part 1's answer changes only this function. If a dungeon isn't in the table (for example a new Forever dungeon), its group gets no tag and the row shows the zone alone.
- **List.**
  - A "Zone" column, which makes the window a little wider.
  - A marker for near the dungeon and one for near me.
  - Sorting by the new column follows the order near the dungeon, near me, then the rest.
- **Filter.** A checkbox in the filter panel, "Near the dungeon only", saved with the other filters in `HuddleDB`. It defaults to off, so existing saved files load unchanged.
- **Combat.** Huddle's lock rules already apply: no reads while locked.

Part 2 can start alongside Part 1. If Part 1 shows that `areaName` is a subzone, the matching function gets a fix before the PR.

## Open questions

- **New Forever dungeons.** Which dungeons are they, and in which zones are their entrances? Without that information they get no near tag. The maintainer can send them later, as a small follow-up.

## Checks

- `check` and `build`, run by the builder and again by me.
- Gudrun (review).
- Ester (tests): both builds, an empty or missing `areaName`, an unknown dungeon, and a sort and filter that keep working after a fresh search.
- Torsten (integration): the change ships in both Fathom and Huddle, and adds a new `HuddleDB` filter key.
- Barbro (security): the zone text comes from other players.

## In game (maintainer)

1. Fathom and the standalone Huddle each load with no errors, and `/reload` gives none either.
2. Search in the Barrens. A group for Wailing Caverns whose leader is in the Barrens is marked near the dungeon.
3. A leader in your own zone is marked near me.
4. Sorting by Zone puts near the dungeon first, then near me.
5. "Near the dungeon only" hides the other groups, and the setting is still on after `/reload`.
6. A new Forever dungeon shows the zone and no tag, and nothing breaks.
7. The list behaves in combat as before.
8. The `addon-zips` artifact is on the PR.
