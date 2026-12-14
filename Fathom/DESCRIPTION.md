**Fathom** is a complete, lightweight replacement for the game's interface, in parts you switch on one by one: unit frames, party and raid frames, action bars, bags, minimap, tooltips, XP and reputation bars, skins for the game's own windows, marks on your character panel, small quality-of-life helpers, and Hubbub's chat, Huddle's group finder and Larder's macros built in. A part you switch off is never loaded, so it costs no memory and no CPU.

Made for **WoW Forever** (not Classic Era). Tell us what breaks, in the comments here or as an issue on [GitHub](https://github.com/Iceberg-Engineering/wow_addons/issues).

![Fathom in the RaidSage look over the game world, each part labelled: data bars, buffs, minimap, Larder's reminders, party and player frames, the cooldown manager with your keys, chat and the damage meter](IMAGE_FATHOM_OVERVIEW_URL)

### Fathom's, the game's, both or hidden

Every frame Fathom can replace gives you one choice: **Fathom's**, **the game's**, or **hidden**, and **both** where two can show (the minimap, tooltips, micro menu and bag bar have no both). Keep the game's bags but hide its micro menu, use Fathom's raid frames and the game's party frames, or hide the game's target frame without using Fathom's. Each piece is its own choice, so hiding the player frame doesn't take the pet frame or class power bar with it.

![The setup guide's parts step: tick the parts you want, with a note when another addon already does the job](IMAGE_FATHOM_WIZARD_URL)

### What's in it

- **Setup guide.** On your first login: pick a look, the parts you want, where the frames sit (Damage, Healer or Tank layout) and whether each role gets its own profile. `/fathom wizard` opens it again.
- **Unit frames.** Player, target, target-of-target, focus and pet, with health and power in class or reaction colours, cast bars for you, your target and focus (with a shield on casts you can't interrupt, and Evoker empower stages), a bar for combo points, holy power, soul shards, chi, arcane charges and essence, a shot timer for Auto Shot, wands, and Shoot or Throw (on WoW Forever with the Auto Shot clip window marked), the target's and focus's buffs and debuffs, kept up to date in combat by the game, and, if you want them, how far away your target is ("8-28 yd") and a personal resource bar under the middle of the screen. Vehicles are handled as the game does.
- **Party and raid frames.** Party, and raid up to 40 sorted by group or role, with role icons, raid markers and who is offline or dead. Your heals over time, the debuffs that matter and the ones you can dispel, with the whole frame outlined in the debuff's colour, kept up to date in combat by the game. Range fading, ready check and status icons. Heal prediction and absorbs, and click-casting with the game's Click Bindings or Clique, on someone who joins mid-fight too.
- **Action bars.** Bars 1 to 8, plus 9 and 10 if you want them, pet and stance bars, bar 1 paging with your stance or form, and a keybind mode: point at a button and press a key. The game's vehicle bar still shows in a vehicle, and in pet battles your keys work the battle as usual.
- **Bags and bank.** One bag window with search, item level, quality borders, new-item glow, upgrade arrows and Sell junk, and a row of your bag slots to put bags on and take them off; a bank window with your warband bank; the game's own sort and optional categories. On WoW Forever your whole bank shows as one grid, and its bank bag slots let you put on, swap and buy bank bags without opening the game's bank. An All characters window (`/fathom chars`) shows what every character on your account carries, and pointing at your gold shows your gold on all of them. Fathom steps aside for Bagnon and other bag addons.
- **Minimap.** Square or round, any size, with clock, coordinates, frame rate, latency, durability, zone, difficulty, calendar, tracking and mail, and a drawer for other addons' minimap buttons.
- **Tooltips.** In your theme, with class colours, guild, target and a health bar, other players' item level and spec (asked politely, never in combat), and how many of an item you have on all your characters (on by default, with the bags part on; it shows your alts' names, so you can turn it off).
- **Data bars.** XP with rested XP and the XP from quests ready to turn in, reputation with renown and paragon, your PvP rank and honor, and the game's own micro menu and bag buttons in bars you can size and fade.
- **Skins.** The game's quest tracker (Questie-safe, or hidden), world map (with coordinates and an always-windowed option), character panel, talent window, spellbook, loot window and roll frames, the damage meter, and your buffs and debuffs (the game's own icons, so they work in combat and right-click still cancels a buff) in your theme, and error messages, raid warnings and toasts in your theme's font, moved or hidden. Each window is a tick, and unticking it gives the game's look back with no reload; the quest tracker, your buffs and debuffs and the alert text have a choice instead (your theme, the game's look or hidden).
- **Gear.** Item level, durability and a mark for a missing enchant on your character panel's slots.
- **Quality of life.** Small helpers you tick one by one: one key (Space) for dialogues, quests and popups, which leaves purchases alone; fishing on one key, with your catch sessions; your keys on the game's cooldown manager; a coin on the quest reward that sells for the most; and DELETE typed for you when you destroy an item.
- **Chat, group finder and macros.** Hubbub's account-wide chat, Huddle's filterable Looking For Group list and Larder's three food and potion macros, built in. Already use the separate addons? Fathom offers to move your settings over.

![The bag window with item levels and quality borders](IMAGE_FATHOM_BAGS_URL)

![On WoW Forever, the bank as one grid, with its bank bag slots, the cost of the next one and Purchase](IMAGE_FATHOM_BANK_URL)

![The All characters window: every character's bags and bank](IMAGE_FATHOM_ALLCHARS_URL)

![Point at your gold to see your gold on all characters](IMAGE_FATHOM_GOLD_URL)

### Make it yours

- **Two looks, and your own.** RaidSage and Neutral, or copy one in the theme editor and change its colours and fonts.
- **Fonts and text sizes** for all of Fathom: the bundled fonts, the game's own and any fonts your other addons share, with an optional outline. Chat follows your font too, and with one switch the game's own windows, quests and tooltips do as well. A window size from small to large keeps everything readable.
- **Search** every setting from the box at the top of `/fathom`.
- **Profiles** per character, per spec and per role, picked for you as you swap. Share one as a string; importing shows what it holds first and never overwrites yours.
- **Edit Mode.** Move Fathom's frames in the game's own Edit Mode. Positions follow your Edit Mode layouts, and Revert undoes Fathom's moves too.

![The Themes page: pick a look, or copy one and change its colours](IMAGE_FATHOM_THEMES_URL)

### Light by design

Each part loads only when it is switched on (the group finder only when you first open it). `/fathom perf` shows how much memory and CPU each part uses. Fathom only shows what the game lets addons see in combat, never guesses at what it hides, and waits until combat ends to change anything the game locks during a fight.

### Not yet

- Cooldown sweeps on the action bars may not draw in combat yet.
- Heal prediction and absorbs are built to work in combat, but still to be confirmed in game.
- Nameplates stay the game's.

### Getting started

1. Install Fathom and log in. The setup guide opens.
2. Tick the parts you want and pick a layout. Skip any step to leave it as it is.
3. Type `/fathom` (or click the minimap button) for every setting.

### Commands

| Command | What it does |
| --- | --- |
| `/fathom` | Open or close the settings |
| `/fathom help` | One line per command |
| `/fathom wizard` | Open the setup guide again |
| `/fathom modules` | List the parts and whether each is on |
| `/fathom theme [name or help]` | Say which theme is used, or use another |
| `/fathom profile [help]` | Say which profile is active, or change profiles |
| `/fathom scale [percent]` | Say or set the size of Fathom's windows |
| `/fathom bind` | Keybind mode: point at an action button and press a key |
| `/fathom chars` | Show or hide every character's bags and bank (with the bags part on) |
| `/fathom fishing` | Show your catch sessions |
| `/fathom minimap button on` / `off` | Show or hide the minimap button |
| `/fathom perf` | Memory and CPU per part |
| `/fathom takeover` | Offer again to move standalone Hubbub, Huddle and Larder into Fathom |

### Credits

Made by Iceberg Engineering AB, the makers of RaidSage. Open source under the MIT licence, copyright Iceberg Engineering AB. If Fathom tidies up your screen and we meet some day, you can buy us a beer. Fonts: Figtree, Familjen Grotesk and JetBrains Mono, under the SIL Open Font License.
