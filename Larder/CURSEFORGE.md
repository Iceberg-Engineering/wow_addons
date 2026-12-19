# Larder: CurseForge listing

Not pasted: icon `media/icon-400.png` (400×400). Paste the Summary and Description sections below. Screenshots: take the shots listed at the end, upload them to the project's Images tab and replace the `IMAGE_*_URL` placeholders with their image addresses. Release type: Release. Licence: MIT, copyright Iceberg Engineering AB.

## Summary

Self-updating macros for your best food and water, healthstone and potion in combat, and buff food for your spec. Plus a one-click group buff reminder.

## Description

**Larder** keeps three macros pointed at the best consumables in your bags. Put them on your action bars once, and one button per job is all you need. When your bags change, Larder rewrites the macros for you.

Made for **WoW Forever** (not Classic Era). Reading buff food from tooltips needs an English client.

![Right-click the minimap button, or type /larder status, to see what each macro uses and why](IMAGE_STATUS_URL)

### What it does

| Macro | Out of combat | In combat |
| --- | --- | --- |
| **Larder HP** | Your best food, or a bandage if you have none | Your best healthstone, then your best healing potion, or a bandage if you have neither. Shift-click to bandage yourself instead |
| **Larder MP** | Your best water | Your best mana gem, then your best mana potion |
| **Larder Buff** | The best buff food for your spec | Nothing (you can't eat in combat) |

- **Switches by itself in combat.** The same button eats out of combat and uses your healthstone or potion in combat. The icon follows along, so you always see what the next press will use.
- **Picks the best item.** Items are ranked by how much they restore. Items above your level, or that you can't use, are skipped. When two items restore the same amount, conjured food and water go first, then the smaller stack, so bag slots free up.
- **Doesn't get stuck.** A healthstone on cooldown is left out so it can't block your potion, and it comes back when it's ready. The potion is repeated so a long fight can use several.
- **Buff food for your spec.** Larder reads the Well Fed part of each food's tooltip (for example Smoked Sagefish: +4 Spell Damage and +5% XP) and scores it with stat weights for your spec. Your spec is detected from your talents, or you can pick it. Every spec starts with sensible default weights that you can change.
- **XP food while levelling.** In WoW Forever some food also gives bonus XP from kills. While you level, Larder eats that food first. Once you're Well Fed it switches back to plain food, so buff food isn't wasted.
- **No XP buff reminder.** While levelling, a small box appears when you're outside a city or inn and not Well Fed (it stays hidden on flight paths), and it shows the food Larder Buff would eat. Press your Larder Buff button to eat it. You can move it, resize it, or turn it off.
- **Group buff reminder, and one click to cast.** Off until you turn it on with `/larder groupbuffs on` or in the options. Out of combat, a small box lists the buffs you can cast that you, your party or your raid are missing: your class buff (Power Word: Fortitude, Arcane Intellect, Mark of the Wild, a blessing and others you know), your own buff such as Inner Fire, a paladin aura or feral form, and a warlock's healthstone. Left-click the box to cast the next missing buff on the next person in range who needs it, at a rank that suits their level. With 3 or more of one group missing it and the reagent in your bags, it casts the group version instead (Prayer of Fortitude, Arcane Brilliance, Gift of the Wild). A paladin's click follows PallyPower when it is loaded and another paladin is in your group or raid: it casts the blessing assigned to that class or player and leaves alone whoever PallyPower gave you nothing for (read only; Larder changes nothing in PallyPower and sends no addon messages), or Kings, Wisdom or Might without PallyPower, without an assignment or when you are the only paladin, and the Greater Blessing when you know it, carry a Symbol of Kings and two or more of that class are missing it. A cast that fails (out of range, out of line of sight) moves the next click on to the next person. Point at the box to see what the next click will cast, and right-drag it to move it. In combat it stays on screen greyed out, and clicks go through it to whatever is under it. Warriors, rogues and shamans have nothing to check.
- **Never eats your raid food by accident.** Other buff food is only used by Larder Buff, or when you allow it.
- **Safe in combat.** WoW doesn't let addons change macros in combat, so Larder waits until combat ends. It also waits while the macro window is open.
- **Minimap button.** Left-click opens the options, right-click prints what each macro uses in chat. Drag it around the edge of the minimap, or hide it in the options or with `/larder minimap off`.
- **Knows new food.** Classic food, water, potions, healthstones and mana gems are built in. Anything else is read from its tooltip, so new WoW Forever items work too.

![The group buff reminder out of combat, with its orange accent bar: Inner Fire is not on](IMAGE_GROUPBUFFS_URL)

![The same box in combat, greyed out, so clicks go through it](IMAGE_GROUPBUFFS_COMBAT_URL)

### Getting started

1. Install Larder and log in. The macros **Larder HP**, **Larder MP** and **Larder Buff** are created for you.
2. Open the macro window with `/macro` and drag the three macros onto your action bars.
3. That's it. Type `/larder config` to change settings.

Characters without mana (warriors, rogues) don't get Larder MP.

### Options window

![Larder's options window on the Settings tab](IMAGE_OPTIONS_URL)

`/larder config`, or a left-click on the minimap button, opens a clean dark window with three tabs. **Settings** has a switch for most options (the group buff reminder too), the reminder size, what each macro uses right now and a Rebuild now button. The bandage setting and the ignore list are only in the commands below. **Buff food** has your spec and its stat weights, ready to edit. **About** shows the version and our other addons.

### Commands

| Command | What it does |
| --- | --- |
| `/larder help` | One line per command |
| `/larder config` (or `options`) | Open the options window |
| `/larder` or `/larder status` | Show which items each macro uses |
| `/larder rebuild` | Rebuild the macros now |
| `/larder on` / `off` | Turn automatic updates on or off |
| `/larder order stone` / `potion` | In combat, use the healthstone or mana gem first (default) or the potion first |
| `/larder xpfood on` / `off` | While levelling, eat bonus-XP food first (default on) |
| `/larder bandage on` / `off` | Use a bandage in Larder HP when nothing else is left (default on) |
| `/larder bufffood on` / `off` | Let Larder HP and MP use any buff food (default off) |
| `/larder buffmacro on` / `off` | Keep the Larder Buff macro updated (default on) |
| `/larder spec auto` / `<spec>` | The spec used to rate buff food |
| `/larder weights` | Show the stat weights for your spec |
| `/larder weight <stat> <number>` | Change one weight for your spec (0 to 10), or use `default` to reset it. Stats: str, agi, sta, int, spi, ap, sp, heal, mp5, hp5 |
| `/larder xpchoice spec` / `health` | Between XP foods, pick by your spec's stats (default) or by most health |
| `/larder minimap on` / `off` | Show or hide the minimap button |
| `/larder xpreminder size <50-300>` | Size of the No XP buff reminder in percent |
| `/larder xpreminder on` / `off` | Show the No XP buff reminder (default on) |
| `/larder groupbuffs on` / `off` | Show the buffs you can cast that you or your group are missing; click the box to cast them out of combat (default off) |
| `/larder ignore <itemID>` / `unignore <itemID>` | Never use an item, or allow it again |
| `/larder character` / `account` | Create new macros per character (default) or for the whole account |

Settings are saved per character.

### Good to know

- Larder owns its three macros by name. Changes you make to them by hand are overwritten on the next update. If you turn off Larder Buff, delete its macro yourself in `/macro`.
- Tooltip reading only works on English clients. On other languages, Larder uses its built-in item list and can't spot buff food or bonus-XP food. The No XP buff reminder and the group buff reminder work in every language.
- Bandages are only a last resort, and only ones your First Aid skill allows. Runes and items that put you to sleep (such as Dreamless Sleep Potion) are never used.
- If your character macro slots are full, Larder creates account macros instead.

### Credits

Made by Iceberg Engineering AB, the makers of RaidSage. Open source under the MIT licence, copyright Iceberg Engineering AB. If Larder keeps you fed and we meet some day, you can buy us a beer. Fonts: Figtree, Familjen Grotesk and JetBrains Mono, under the SIL Open Font License.

## Screenshots to take

Take them in game at 1920×1080 with the game's UI scale at its default. Save them as `docs/larder/<file>` (as Huddle's are in `docs/huddle/`) so the listing can be rebuilt. The alt text is the image line in the description above.

| # | Placeholder | File | What to show |
| --- | --- | --- | --- |
| 1 | `IMAGE_STATUS_URL` | `larder-status.png` (taken) | The chat lines of `/larder status` (a right-click on the minimap button): what each macro uses, the buff food score and the reminders |
| 2 | `IMAGE_OPTIONS_URL` | `larder-options.png` (taken) | The options window (`/larder config`) on the Settings tab |
| 3 | | `larder-bufffood.png` (taken) | The Buff food tab with a spec's stat weights, for the Images tab only |
| 4 | | `larder-macros.png` (taken) | Larder HP, MP and Buff in the macro window, for the Images tab only |
| 5 | `IMAGE_GROUPBUFFS_URL` | `group-buffs.png` (taken) | The group buff reminder out of combat |
| 6 | `IMAGE_GROUPBUFFS_COMBAT_URL` | `group-buffs-combat.png` (taken) | The group buff reminder greyed out in combat |
| 7 | | `larder-reminder.png` | The No XP buff reminder in the open world while levelling, for the Images tab only |
