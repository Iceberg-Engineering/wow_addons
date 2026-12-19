# Larder

Larder keeps three macros pointed at the best consumables in your bags, so one button per job is all you need.

| Macro | Out of combat | In combat |
| --- | --- | --- |
| **Larder HP** | Best food, or a bandage if you have none | Best healthstone, then best healing potion; a bandage if you have neither. Shift-click bandages you instead |
| **Larder MP** | Best water | Best mana gem, then best mana potion |
| **Larder Buff** | Best buff food for your spec | Nothing (you can't eat in combat) |

Drag the macros from the macro window (`/macro`) onto your action bars once. Larder rewrites their contents as your bags change.

## How it works

A generated macro looks like this:

```
#showtooltip
/castsequence [combat] reset=combat item:19013, item:13446, item:13446, item:13446, item:13446
/use [nocombat] item:8950
```

- `[combat]` and `[nocombat]` switch between the combat items and food or water automatically, so there is nothing to toggle.
- In combat, the first press uses the healthstone (or mana gem), and the next presses use the potion. The potion is repeated so a long fight can use several potions; a consumed healthstone would otherwise jam the sequence. The sequence starts over when combat ends.
- If the healthstone or mana gem is on cooldown when Larder last rebuilt the macro, it is left out so it cannot block the potion. Larder adds it back once the cooldown ends, or after combat if the cooldown ends mid-fight.
- Items are ranked by how much they restore. Items above your level, or that you cannot use, are skipped. Conjured items win ties, then the smaller stack, so free food gets eaten and bag slots free up.
- WoW does not allow addons to change macros in combat, so changes wait until combat ends. They also wait while the macro window is open, so Larder and the window don't overwrite each other.
- Bag changes are batched, so looting a stack of items triggers one update.

### Items Larder knows about

`Data.lua` lists the classic food, water, healthstones, mana gems, and healing and mana potions, including battleground draughts and mana biscuits. If an item is not listed, Larder reads its tooltip to find out what it restores. This means new WoW Forever food and potions work too, on English clients. Food that gives Well Fed is skipped by default, so buff food is not eaten by accident (except bonus-XP food while levelling, see below). Food and water are always checked against their live tooltip, even when `Data.lua` lists them, because WoW Forever gave some classic food a buff (Rockscale Cod now gives +Fishing and +5% XP) and changed some amounts. The tooltip's amount wins. Tooltip reading only works on English clients; on other languages Larder falls back to `Data.lua` and cannot spot buff food. Items that put you to sleep or stun you (such as Dreamless Sleep Potion) are never used, even though they restore health and mana.

### Levelling: XP buff food

In WoW Forever some buff food also increases the experience you gain from kills. While you are below the level cap and not already Well Fed, **Larder HP** and **Larder MP** eat or drink that XP food first, even if plain food would heal more, and Larder tells you once per session. When the Well Fed buff is active they switch back to plain food so the buff food is not wasted (if XP food is all you have, they still use it). If you have turned off XP gain, you count as not levelling. At the level cap, buff food is skipped again. Turn this off with `/larder xpfood off`.

## Buff food for your spec

**Larder Buff** eats the buff food that suits your spec best. Larder reads the Well Fed part of each food's tooltip and turns it into stats, for example Smoked Sagefish gives "+4 Spell Damage, +5% XP" and Spiced Wolf Meat gives "+1 Agility, +5% XP". Each stat is multiplied by a weight for your spec and the food with the highest total wins. Ties go to the food that heals more, then the cheaper one.

- **Spec.** Larder detects your spec from your talents (the tree with the most points). With fewer than 5 points, or a tie, it uses the class default (for example Shadow for priests). You can pick a spec instead with `/larder spec <name>` or the spec button in the options window, and go back with `/larder spec auto`.
- **Weights.** Every spec starts with default weights, for example Shadow: Spell damage 1, Mana per 5 sec 1.2, Intellect 0.6, Stamina 0.6, Spirit 0.5. You can change any weight for the spec you are using; your changes are kept per spec and the rest stay at the defaults. **Defaults** (or `/larder weight <stat> default`) puts them back.
- **Levelling.** Below level 60, food that gives bonus XP always comes first, and Stamina and Spirit count a little extra because they cut downtime. Between two XP foods, the stats decide, so a shadow priest eats Smoked Sagefish before Spiced Wolf Meat. Food that only gives XP (such as Rockscale Cod, whose other bonus is Fishing) is still used while levelling if nothing better is in your bags.
- Stats Larder understands: Strength, Agility, Stamina, Intellect, Spirit, attack power, spell damage, healing, mana per 5 sec and health per 5 sec. Other bonuses (such as Fishing) count as 0.

### No XP buff reminder

While you are levelling, a small **No XP buff** box appears when you are outside a city or inn, not on a flight path, and not Well Fed (any Well Fed buff counts, since WoW Forever's buff text may list only the stat). The sleeping bag's Well-Rested buff doesn't count as being in a city. It shows the food Larder Buff would eat. Drag it to move it. Change its size from 50% to 300% with the **-**/**+** buttons in the options window or `/larder xpreminder size 150`. Turn it off in the options window or with `/larder xpreminder off`. The box only reminds you; press your Larder Buff button to eat.

### Group buff reminder

Off until you turn it on (in the options window or with `/larder groupbuffs on`). Out of combat, a small box lists what you can cast that is missing: your class buff on members of your party or raid and on you, for example "Power Word: Fortitude (2 missing)" (Fortitude and Divine Spirit, Arcane Intellect, Mark of the Wild, a blessing), your own buff (Inner Fire, a mage or warlock armor, Omen of Clarity, an aspect, Trueshot Aura), a paladin aura or, for a feral druid, Bear or Cat Form, and a healthstone in a warlock's bags. Only spells you know are listed, and only members who are online, alive and near enough to see. Arcane Intellect and Divine Spirit leave out members without mana. A member whose buffs the game hides from addons (a secret or private aura) is skipped, not counted as missing. It checks again when your group changes, when you leave combat, on a ready check, when you change spec or talents and after you cast one of these buffs, at most once a second. Out of combat, point at it to see who is missing each buff, left-click it to cast the next missing buff, and right-drag it to move it. In combat it stays on screen greyed out, and clicks go through it to whatever is under it. Each click casts one buff on the next person missing it who is in range, at a rank that suits their level; with 3 or more of one group missing it, and the reagent in your bags, it casts the group version (Prayer of Fortitude, Arcane Brilliance, Gift of the Wild). A paladin casts what PallyPower has assigned to that member (a class or a single player) when PallyPower is loaded, has any assignment for you and another paladin is in your group or raid; the classes and players it gave you nothing for are left alone (another paladin's job). Without PallyPower, with no assignment for you, or when you are the only paladin (PallyPower keeps old assignments until they are cleared), it casts Kings if known, else Wisdom on mana users and Might on the others. A Greater Blessing replaces the normal one when you know it, carry a Symbol of Kings and two or more of that class are missing it; a blessing assigned to one player is always the normal one. Larder only reads PallyPower: it changes nothing there and sends no addon messages. A cast that fails (out of range, out of line of sight, interrupted) moves the next click on to the next person; whoever failed stays behind the others for up to 30 seconds, and comes back at once when nobody else can be reached. Pointing at the box shows what the next click will cast, and for a blessing where the choice came from. Warriors, rogues and shamans have nothing to check.

![The group buff reminder out of combat, with its orange accent bar: Inner Fire is not on](../docs/larder/group-buffs.png)

![The same box in combat, greyed out, so clicks go through it](../docs/larder/group-buffs-combat.png)

## Commands

| Command | Effect |
| --- | --- |
| `/larder config` (or `/larder options`) | Open the options window |
| `/larder` or `/larder status` | Show which items each macro uses |
| `/larder rebuild` | Rebuild the macros now |
| `/larder on` / `off` | Turn automatic updates on or off |
| `/larder order stone` / `potion` | In combat, use the healthstone or mana gem first (default) or the potion first |
| `/larder bufffood on` / `off` | Allow any Well Fed food (default off) |
| `/larder xpfood on` / `off` | While levelling, prefer Well Fed food that boosts XP (default on) |
| `/larder bandage on` / `off` | Use a bandage in Larder HP when nothing else is left (default on) |
| `/larder ignore <itemID>` / `unignore <itemID>` | Never use an item, or allow it again |
| `/larder character` / `account` | Create new macros as character macros (default) or account macros |
| `/larder buffmacro on` / `off` | Keep the Larder Buff macro updated (default on) |
| `/larder spec auto` / `<spec>` | Spec used to rate buff food (default auto) |
| `/larder weights` | Show the weights used for your spec |
| `/larder weight <stat> <number>` / `default` | Change one weight for your spec (0 to 10). Stats: str, agi, sta, int, spi, ap, sp, heal, mp5, hp5 |
| `/larder xpchoice spec` / `health` | Between XP foods, Larder HP and MP pick the best stats for your spec (default) or the one that restores most |
| `/larder minimap on` / `off` | Show or hide the minimap button (default shown) |
| `/larder xpreminder size <50-300>` | Size of the No XP buff reminder in percent |
| `/larder xpreminder on` / `off` | Show the No XP buff reminder while levelling (default on) |
| `/larder groupbuffs on` / `off` | Show buffs you can cast that you or your group are missing; click the box to cast them out of combat (default off) |

Settings are saved per character.

### Options window

`/larder config` (or a left-click on the minimap button) opens the options window. It uses the same look as RaidSage Bridge: a flat dark window with an orange accent. It has three tabs:

- **Settings:** a switch for each setting (automatic updates, bonus-XP food while levelling, how XP foods are ranked, any Well Fed food, potion first in combat, the Larder Buff macro, the No XP buff reminder, the group buff reminder, the minimap button, character macros), the reminder size, what each macro uses right now, and a **Rebuild now** button.
- **Buff food:** the spec used to rate buff food (click it to switch, Auto first) and a box per stat weight. Type a number and press Enter; **Defaults** puts the spec back to the starting weights. Below is the food Larder Buff eats.
- **About:** Larder's version and maker, and our other addons with whether they are installed.

Drag the window by its header; Esc or × closes it. The ignore list is only available through `/larder ignore`.

### Minimap button

The Larder button on the minimap opens the options window with a left-click and shows what each macro uses with a right-click. Drag it to move it around the minimap edge. Untick **Show the minimap button** in the options window, or type `/larder minimap off`, to hide it; `/larder minimap on` brings it back. The ignore list is only available through `/larder ignore`.

## Notes

- Larder owns the macros by name. If you turn off Larder Buff, delete its macro from `/macro` yourself. Edits you make to them by hand are overwritten on the next update.
- If your character macro slots are full, Larder creates account macros instead. If both are full, it tells you once.
- Characters without mana (warriors, rogues) get no **Larder MP** macro.
- Rejuvenation potions count as both a healing and a mana potion.
- Bandages are only a last resort in Larder HP, and only ones your First Aid skill allows. Runes (Demonic Rune, Dark Rune) are not used.

## Compatibility

Larder targets WoW Forever, which runs on the modern client API (`C_Container`, `C_Item`, `C_Spell`). The TOC declares `## Interface: 16001, 120105` (Forever and retail Midnight). It does not support the Classic Era client.

## License

MIT. See [LICENSE](LICENSE).

The fonts in `media/fonts` (Figtree, Familjen Grotesk, JetBrains Mono) are under the SIL Open Font License 1.1; their licences are next to them (`OFL-*.txt`).
