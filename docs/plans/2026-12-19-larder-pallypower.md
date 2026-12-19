---
feature: larder-pallypower
phase: building
parts_total: 1
parts_done: 0
checks: check=pending build=pending review=pending tests=pending integration=pending security=pending
needs_you:
finish: pr
---

# Larder: paladin blessings that follow PallyPower

## Goal

Larder's group buff reminder (`Fathom_Larder/Group.lua`, roadmap 5.6) gives paladins the blessings their raid has assigned to them. Today it always picks Kings, or else Wisdom for mana users and Might for the rest, and it never casts a Greater Blessing.

## What we know (research, 2026-12-19)

- **PallyPower has a Forever build.** It is the official AznamirWoW/PallyPower, with a "PallyPower Forever" TOC at interface 16001. Its code is "All Rights Reserved", so Larder reads what it exposes and copies none of it.
- **Assignments are in globals.**
  - `PallyPower_Assignments[pally][classId] = blessingId` (per class).
  - `PallyPower_NormalAssignments[pally][classId][name] = blessingId` (per player; this wins over the class assignment).
  - `PallyPower:GetSpellID(classId, name)` returns `normal, greater` for this paladin.
  - This paladin's key is `PallyPower.player`. `PallyPower.ClassToID` maps class tokens to IDs; on Forever, Shaman is 9.
  - The blessing IDs are 1 Wisdom, 2 Might, 3 Kings, 4 Salvation, 5 Light, 6 Sanctuary, 7 Sacrifice and 8 Horn of Lordaeron.
- **PallyPower has no callbacks.** Larder reads the globals again on its own refresh.
- **Listening to PallyPower's addon messages (`PLPWR`) without PallyPower installed won't work.** A leader can only assign paladins who run it, and assignments aren't resent after a `/reload`.
- **Greater Blessings.** The port's notes say they were missing in the beta, but the maintainer believes they exist on Forever now. PallyPower decides at run time: it casts the Greater version once the character knows one. Larder does the same, so nothing is assumed.

## Decided with the maintainer

- Follow PallyPower whenever it is loaded and has an assignment for this paladin.
- Otherwise, keep today's rule.
- Greater Blessings are included, chosen at run time as described below.
- A failed cast moves on to the next person in line, for every class (the maintainer, 2026-12-19).

## Part 1: the feature (Algot)

Files:
- `Fathom_Larder/Group.lua`, plus a new `Fathom_Larder/PallyPower.lua` if the reader is cleaner on its own;
- both TOCs: `Fathom_Larder/Fathom_Larder.toc` and `Larder/Larder.toc` get `## OptionalDeps: PallyPower`;
- `tests/larder.lua`, `tests/fathom/larder.lua` and the mock;
- both changelogs (Fathom and Larder), Larder's README and `CURSEFORGE.md`, and the DESIGN paragraph on the group buff reminder.

**Reading PallyPower.**
- Every read is guarded with `type()` checks, and nothing is called or read in combat.
- Use `PallyPower:GetSpellID(classId, name)` when it is a function. Otherwise read the two tables with `PallyPower.player` as the key.
- Names on Forever are full names ("First Last"). Use the same name form for each group member.
- An unknown blessing ID, a missing class ID or any error falls back to today's rule.
- Larder writes nothing to PallyPower and sends no addon messages.

**What counts as buffed.** A member counts as buffed when they have the assigned blessing in any form, normal or Greater, from any paladin. The check is done only out of combat, as today.

**Next cast.**
1. Use the Greater version of the assigned blessing when all of these hold:
   - this paladin knows it;
   - they carry a Symbol of Kings (item 21177);
   - two or more members of that class are missing it.
2. Otherwise, cast the normal blessing on the member.
3. A per-player assignment always means the normal blessing on that player.

**Without PallyPower,** behaviour is unchanged, except that the same Greater rule also applies to today's choice: Kings, or Wisdom or Might.

**The reminder's tooltip** says where the choice came from: "assigned by PallyPower", or Larder's default.

**Tests.**
- PallyPower absent, or present with no assignment.
- A class assignment, and a per-player override.
- An unknown blessing ID, a broken or hostile global (wrong types), and combat lockdown.
- The Greater rule, both with and without the reagent and the known spell.
- Forever full names.
- Both builds.

## Failed casts move on (same part, all classes)

The reminder marks a member as "tried" after `UNIT_SPELLCAST_FAILED` for the click's spell, but only for 3 seconds (`MARK`) and only for that event. Then the same person comes back to the top of the line.

- **More failures count.** A failed cast of the click's spell marks its target as tried. That covers:
  - `UNIT_SPELLCAST_FAILED`, `UNIT_SPELLCAST_FAILED_QUIET` and `UNIT_SPELLCAST_INTERRUPTED`;
  - and, if the probe or tests show the game sends nothing else, a `UI_ERROR_MESSAGE` that arrives right after the click, such as out of range or line of sight.
- **A tried member stays skipped** until everyone else in line has been offered once (or a longer time limit, such as 30 s, if that is simpler). A successful buff, or leaving and joining the group again, clears the mark.
- **Group spells.** A failed group spell marks the unit it was cast on, so the next click picks another member of that subgroup, or another subgroup.
- **The tooltip** already says "was just tried". Keep that wording.
- **Tests.**
  - Each failure event moves the next click to the next member.
  - The skip ends after the others were offered, and a success clears the mark.
  - Combat behaves as today: nothing is marked or read.

## Checks

- `check` and `build`.
- Gudrun (review).
- Ester (tests).
- Torsten (integration): a new optional dependency in two TOCs, which ships in both Fathom and Larder.
- Barbro (security): this reads another addon's globals, and Larder casts from what it finds there.

## In game (maintainer, on a paladin)

1. Fathom and the standalone Larder each load with PallyPower and without it, and give no errors at login or on `/reload`.
2. Without PallyPower, the reminder behaves as before.
3. With PallyPower, give yourself a class assignment (for example Might on warriors): Larder reminds and casts Might on warriors.
4. A per-player override in PallyPower wins for that player.
5. Greater Blessings: with the spell known, a Symbol of Kings in your bags and two warriors missing the blessing, a click casts Greater Blessing of Might. Without a Symbol of Kings, it casts the normal blessing.
6. In combat the reminder greys out as before, and there are no errors.
7. A cast that fails (out of range, out of line of sight, interrupted) moves the next click to the next person, and the failed person comes back after the others.
8. The `addon-zips` artifact is on the PR.
