# Larder changelog

All notable changes to Larder. Versions follow [Semantic Versioning](https://semver.org/).

## 0.5.0 (unreleased)

- Paladins: when PallyPower is loaded and has given you a blessing for a class or a player, the group buff reminder follows it. Members count as buffed only when they have the blessing you were assigned (normal or Greater, from any paladin), and a click casts that blessing. A blessing assigned to one player always goes on that player alone. Once PallyPower has any assignment for you and another paladin is in your group or raid, Larder leaves alone the classes and players it gave you nothing for (or only Sacrifice or Horn of Lordaeron, which Larder doesn't cast): they are another paladin's job. Larder's own choice (Kings, else Wisdom or Might) applies when PallyPower is missing, has no assignment for you, or you are the only paladin (PallyPower keeps old assignments until they are cleared). The tooltip says how many paladins it is following. It only reads PallyPower: it changes nothing there and sends no addon messages. With PallyPower loaded, the reminder's tooltip says where the blessing comes from.
- Greater Blessings: a click casts the Greater version once you know it, carry a Symbol of Kings and two or more members of the same class are missing the blessing. Otherwise it casts the normal blessing on one member, as before. This holds with or without PallyPower.
- Every class: a cast that fails (out of range, out of line of sight, interrupted) now moves the next click on to the next person. The person who failed stays behind the others for up to 30 seconds (instead of coming back after 3), but is offered again at once when nobody else can be reached, and a failure never holds up the next buff on your list. A cast that lands, or someone joining or leaving the group, clears it; a cast long after the click (from an action bar, say) is not taken as the click's. A click during the global cooldown no longer counts as a failure.

## 0.4.0 (2026-12-14)

- The group buff reminder now casts the buffs it lists. Out of combat, left-click the box to cast the next missing buff on the next person in range who is missing it, at a rank that suits their level; with 3 or more of one group missing it and the reagent in your bags, it casts the group version instead (Prayer of Fortitude, Arcane Brilliance, Gift of the Wild). Point at the box to see what the next click will cast. Right-drag the box to move it; a left click never moves it. In combat the box no longer hides: it stays on screen greyed out, and clicks go through it to whatever is under it.
- On WoW Forever, food that gives bonus XP is now used even when the game loads its details late after you log in (for example Spider Sausage and Goblin Deviled Clams). Before, Larder could take such food for food with no effect for the whole session, so Larder HP and Larder Buff used plain or stat food until you typed `/reload`. Larder now waits up to 30 seconds for a food's details and switches to it as soon as they arrive, even if that is later. Right after you log in, a food or drink whose details haven't loaded yet is left out of Larder HP and Larder MP until they do, about half a minute at most. Potions, healthstones, mana gems and bandages whose details are missing no longer make Larder rebuild its macros over and over.

## 0.3.0 (2026-11-25)

- The No XP buff reminder and the group buff reminder widen to fit their text, so a long line no longer runs past the edge or over the next line.
- New, off until you turn it on: a group buff reminder. Out of combat, a small box lists what you can cast that you or your party or raid are missing: your class buff (Fortitude, Arcane Intellect, Mark of the Wild, a blessing and others you know), your own buff such as Inner Fire, a paladin aura or feral form, and a warlock's healthstone. Arcane Intellect and Divine Spirit leave out members without mana. It checks when your group changes, when you leave combat, on a ready check, when you change spec and after you cast one of these buffs. Turn it on in the options window or with `/larder groupbuffs on`.
- Your buffs are now read once per change and shared by the macros and both reminders, instead of up to four times.
- A damaged or hand-edited settings file no longer stops Larder loading: a setting of the wrong kind goes back to its default, a saved window position that doesn't make sense puts the window at its default place, and one line in chat names what was reset.
- A mistyped command now says so ("Unknown command 'xyz'. Type /larder help.") instead of listing every command.
- The "No XP buff" reminder and buff food choice now notice Well Fed in every game language, not only English. `/larder status` lists the buff names the reminder looks for.
- Uses less memory: your bags are read again only when something in them changes, not every time an item or spell cooldown starts.
- Uses less memory and CPU: gear in your bags is no longer checked on every update, buff changes that only refresh a timer are ignored, and the XP reminder reads each buff's text once instead of on every spell the game loads.
- Small grey text is a little brighter and easier to read, and buttons light up more clearly under the mouse.
- A smaller download: an unused font and the listing artwork are no longer in the zip. Each release now lists its checksum, so you can check the zip you downloaded.
- Buttons and boxes have clearer borders and match the rest of our addons.

## 0.2.1 (2026-11-24)

- On Russian, Korean and Chinese game clients Larder's window now uses the game's own font, so text no longer shows as empty boxes.
- Larder no longer stumbles if the game hides your class or mana from addons during combat.

## 0.2.0 (2026-11-21)

- Larder HP now falls back to a bandage when there's nothing else: in combat when you have no healthstone or healing potion, and out of combat when you have no food. Hold Shift while clicking it in combat to bandage yourself instead, for when your healthstone and potion are on cooldown. It picks the best bandage your First Aid skill allows. Turn it off with `/larder bandage off`.

## 0.1.2 (2026-11-21)

- Fixed a Lua error ("Auras cannot be accessed when secret while tainted by 'Larder'") that could appear when your buffs changed in combat or in restricted content. Larder now never reads your buffs in combat and checks again when combat ends. While buffs can't be read, it keeps what it knew before and the No XP buff reminder stays hidden.

## 0.1.1 (2026-11-17)

- The No XP buff reminder now stays hidden while you're on a flight path.

## 0.1.0 (2026-11-15)

- New addon **Larder**: keeps three macros, **Larder HP**, **Larder MP** and **Larder Buff**, up to date with the best consumables in your bags. Out of combat they eat your best food or drink your best water; in combat they switch to your best healthstone or mana gem, then your best potion. The macros update when your bags change and wait until combat ends to do so.
- While you are levelling, Larder eats food that gives bonus XP (a WoW Forever Well Fed buff) first, and switches back to plain food once you are Well Fed. Other buff food is never eaten unless you allow it.
- `/larder config` opens the options window, in the same dark, orange-accented look as RaidSage Bridge, with three tabs: Settings (a switch for each option and what each macro uses right now), Buff food (spec and stat weights) and About (version, maker and our other addons). The No XP buff reminder and the minimap button use the same look.
- When choosing between XP foods for Larder HP and MP, the food whose other stats suit your spec wins (for example Soothing Turtle Bisque with Stamina over Rockscale Cod with Fishing). You can switch back to "most health" in the options window or with `/larder xpchoice health`.
- A third macro, **Larder Buff**, eats the best buff food in your bags for your spec. Larder reads each food's Well Fed tooltip (for example Smoked Sagefish: +4 Spell Damage and +5% XP) and scores it with stat weights for your spec. Your spec is detected from your talents, or you can pick it. Every spec starts with default weights that you can change in the options window or with `/larder weight`. While levelling, food with bonus XP comes first.
- An optional **No XP buff** reminder appears outside cities and inns while you are levelling and are not Well Fed. Drag it where you like, or turn it off in the options window or with `/larder xpreminder off`. The sleeping bag's Well-Rested buff no longer hides it outside towns. Any Well Fed buff counts as covered, since in WoW Forever the buff's own text may list only the stat. Use the size buttons in the options window, or `/larder xpreminder size`, to make it bigger or smaller.
- Larder has its own icon in the AddOns list.
- A Larder button on the minimap: left-click opens the options, right-click shows what each macro uses. Drag it around the minimap edge. Hide it in the options window or with `/larder minimap off`.
- The Larder macros always use the "?" icon, so the button shows the food out of combat and the healthstone or potion in combat. A custom icon you set on these two macros is reset when you log in.
