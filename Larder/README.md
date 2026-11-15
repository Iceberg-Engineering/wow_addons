# Larder

Larder keeps two macros pointed at the best consumables in your bags, so one button per resource is all you need.

| Macro | Out of combat | In combat |
| --- | --- | --- |
| **Larder HP** | Best food | Best healthstone, then best healing potion |
| **Larder MP** | Best water | Best mana gem, then best mana potion |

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

## Commands

| Command | Effect |
| --- | --- |
| `/larder config` (or `/larder options`) | Open the options window |
| `/larder` or `/larder status` | Show which items each macro uses |
| `/larder rebuild` | Rebuild both macros now |
| `/larder on` / `off` | Turn automatic updates on or off |
| `/larder order stone` / `potion` | In combat, use the healthstone or mana gem first (default) or the potion first |
| `/larder bufffood on` / `off` | Allow any Well Fed food (default off) |
| `/larder xpfood on` / `off` | While levelling, prefer Well Fed food that boosts XP (default on) |
| `/larder ignore <itemID>` / `unignore <itemID>` | Never use an item, or allow it again |
| `/larder character` / `account` | Create new macros as character macros (default) or account macros |

Settings are saved per character.

### Options window

`/larder config` opens a small window with the same settings as checkboxes: automatic updates, bonus-XP food while levelling, any Well Fed food, potion first in combat, and character macros. It also shows which items the two macros use right now and has a **Rebuild now** button. Drag it by the title bar; Esc closes it. The ignore list is only available through `/larder ignore`.

## Notes

- Larder owns the two macros by name. Edits you make to them by hand are overwritten on the next update.
- If your character macro slots are full, Larder creates account macros instead. If both are full, it tells you once.
- Characters without mana (warriors, rogues) get no **Larder MP** macro.
- Rejuvenation potions count as both a healing and a mana potion.
- Bandages and runes (Demonic Rune, Dark Rune) are not used.

## Compatibility

Larder targets WoW Forever, which runs on the modern client API (`C_Container`, `C_Item`, `C_Spell`). The TOC declares `## Interface: 16001, 120105` (Forever and retail Midnight). It does not support the Classic Era client.
