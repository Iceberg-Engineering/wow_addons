# Changelog

All notable changes to the addons in this repository. Versions follow [Semantic Versioning](https://semver.org/).

## Unreleased

### Larder 0.1.0
- New addon **Larder**: keeps two macros, **Larder HP** and **Larder MP**, up to date with the best consumables in your bags. Out of combat they eat your best food or drink your best water; in combat they switch to your best healthstone or mana gem, then your best potion. The macros update when your bags change and wait until combat ends to do so.
- While you are levelling, Larder eats food that gives bonus XP (a WoW Forever Well Fed buff) first, and switches back to plain food once you are Well Fed. Other buff food is never eaten unless you allow it.
- `/larder config` opens the options window, in the same dark, orange-accented look as RaidSage Bridge, with three tabs: Settings (a switch for each option and what each macro uses right now), Buff food (spec and stat weights) and About (version, maker and our other addons). The No XP buff reminder and the minimap button use the same look.
- When choosing between XP foods for Larder HP and MP, the food whose other stats suit your spec wins (for example Soothing Turtle Bisque with Stamina over Rockscale Cod with Fishing). You can switch back to "most health" in the options window or with `/larder xpchoice health`.
- A third macro, **Larder Buff**, eats the best buff food in your bags for your spec. Larder reads each food's Well Fed tooltip (for example Smoked Sagefish: +4 Spell Damage and +5% XP) and scores it with stat weights for your spec. Your spec is detected from your talents, or you can pick it. Every spec starts with default weights that you can change in the options window or with `/larder weight`. While levelling, food with bonus XP comes first.
- An optional **No XP buff** reminder appears outside cities and inns while you are levelling and have no Well Fed buff that gives bonus XP. Drag it where you like, or turn it off in the options window or with `/larder xpreminder off`. The sleeping bag's Well-Rested buff no longer hides it outside towns. Any Well Fed buff counts as covered, since in WoW Forever the buff's own text may list only the stat. Scroll the mouse wheel over it, or use the size buttons in the options window, to make it bigger or smaller.
- Larder has its own icon in the AddOns list.
- A Larder button on the minimap: left-click opens the options, right-click shows what each macro uses. Drag it around the minimap edge. Hide it in the options window or with `/larder minimap off`.
- The Larder macros always use the "?" icon, so the button shows the food out of combat and the healthstone or potion in combat. A custom icon you set on these two macros is reset when you log in.
