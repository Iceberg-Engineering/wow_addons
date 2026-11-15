# Changelog

All notable changes to the addons in this repository. Versions follow [Semantic Versioning](https://semver.org/).

## Unreleased

### Larder 0.1.0
- New addon **Larder**: keeps two macros, **Larder HP** and **Larder MP**, up to date with the best consumables in your bags. Out of combat they eat your best food or drink your best water; in combat they switch to your best healthstone or mana gem, then your best potion. The macros update when your bags change and wait until combat ends to do so.
- While you are levelling, Larder eats food that gives bonus XP (a WoW Forever Well Fed buff) first, and switches back to plain food once you are Well Fed. Other buff food is never eaten unless you allow it.
- `/larder config` opens a small options window with checkboxes for each setting, the items each macro uses right now, and a **Rebuild now** button.
- The Larder macros always use the "?" icon, so the button shows the food out of combat and the healthstone or potion in combat. A custom icon you set on these two macros is reset when you log in.
