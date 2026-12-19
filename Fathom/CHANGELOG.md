# Fathom changelog

All notable changes to Fathom. Versions follow [Semantic Versioning](https://semver.org/).

## 0.5.0 (unreleased)

### Looking For Group (Huddle)

- A **Zone** column shows the zone the group's leader (or the player) is in, as the game reports it. A tag in front of it says how near they are: **[in]** when the leader is already inside the dungeon, **[D]** when they are in the dungeon's entrance zone or the zone next to it, and **[here]** when they are in your own zone. Sort by Zone to get in the dungeon first, then near it, then your zone, then the rest. Dungeons Huddle has no zone data for (a new one, say) show the zone and no tag. The window is a little wider to fit the column. Zone changes update the list.
- A **Near the dungeon only** filter hides groups whose leader is neither in nor near their dungeon. It is off by default and saved with the other filters.

### Larder

- Larder's group buff reminder, for paladins: when PallyPower is loaded and has given you a blessing for a class or a player, the reminder follows it. Members count as buffed only when they have the blessing you were assigned (normal or Greater, from any paladin), and a click casts that blessing. A blessing assigned to one player always goes on that player alone. Once PallyPower has any assignment for you and another paladin is in your group or raid, Larder leaves alone the classes and players it gave you nothing for (or only Sacrifice or Horn of Lordaeron, which Larder doesn't cast): they are another paladin's job. Larder's own choice (Kings, else Wisdom or Might) applies when PallyPower is missing, has no assignment for you, or you are the only paladin (PallyPower keeps old assignments until they are cleared). The tooltip says how many paladins it is following. It only reads PallyPower: it changes nothing there and sends no addon messages. With PallyPower loaded, the reminder's tooltip says where the blessing comes from.
- Greater Blessings: a click casts the Greater version once you know it, carry a Symbol of Kings and two or more members of the same class are missing the blessing. Otherwise it casts the normal blessing on one member, as before. This holds with or without PallyPower.
- Larder's group buff reminder, for every class: a cast that fails (out of range, out of line of sight, interrupted) now moves the next click on to the next person. The person who failed stays behind the others for up to 30 seconds (instead of coming back after 3), but is offered again at once when nobody else can be reached, and a failure never holds up the next buff on your list. A cast that lands, or someone joining or leaving the group, clears it; a cast long after the click (from an action bar, say) is not taken as the click's. A click during the global cooldown no longer counts as a failure.

## 0.4.0 (2026-12-14)

### Unit frames

- A new shot timer: one bar for your repeating ranged attacks, Auto Shot, wands, and Shoot or Throw. It shows while one of them is on, fills from one shot to the next and fades out when you stop. When a shot is late (you are moving, casting or out of range), the bar stays full and dims until the shot goes. On WoW Forever, for hunters, it marks the last half second before each Auto Shot with a band and a line: moving then delays the shot. The seconds to your next shot can show at the bar's right end too (off until you tick it). On by default; set its size or turn it off on the Shot timer tab of the Unit frames page, and move it in Edit Mode. The clip mark and the seconds need your shot speed, which is known out of combat; after a reload in combat they may take a few shots to show.
- There is no timer for melee swings: the game doesn't tell addons when you swing, and in combat it hides your attack speed.

### Bags and bank

- On WoW Forever's bank, whose bank bag slots are bank tabs 2 to 9 (tab 1 is the bank itself), a bag icon in the bank window's top row, left of Sort, shows or hides a row of your bank bag slots. Drop a bag on a slot to put it on, drop one on a worn bag to swap them, or click or drag a bag off to pick it up, all without opening the game's bank, and the bank's items follow at once. Slots you haven't bought show locked; point at the next one to see its price (red when you can't pay it). The cost and a Purchase button, as in the game's bank, sit at the right end of the slots' own line, centred on it (on a line of their own under the slots when the window is too narrow for both). The button presses the game's own purchase button, so the game asks its own confirmation; Fathom never buys anything itself. The button shows greyed, with the reason in its tooltip, away from a banker, without the gold, when the game's bank panel has no purchase button or shows another bank than your character bank, and it is greyed in combat. A character with no bank bought yet (the bank itself is the first tab, and it is free) sees "Your bank isn't open yet." in the bank window with the same cost (Free) and Purchase button; it is the first tab even when your warband bank has tabs, and its button reads "Open your bank"; after the game's confirmation the bank shows. The row shows on your character bank, not the warband bank. Shown or hidden is not saved. In combat the slots work, and the row shows or hides when combat ends. Other banks are unchanged.
- On WoW Forever's bank, your character bank shows as one grid by default: the bank and every bank bag you have bought in one grid, with search, deposit and right-click storing working over all of it, and no row of tab buttons for it; the warband bank stays a view of its own. A bag you put on or take off adds or removes its slots at once. A new Bank layout choice on the Bags page (Window tab), All in one or Tabs, switches it, with the bank open too (after combat, if you are in it). Other clients keep their tabs, and the choice isn't shown there.
- A bag icon in the bag window's search row, left of Sort, shows or hides a row under the search box with your backpack, your bags and your reagent bag (where the game has one). Drop a bag on a slot to put it on, or drag one off to pick it up; point at a slot to see the bag. In combat the row shows or hides when combat ends, and a line in chat says so. It stays as you left it until you log out or reload. Bank bags aren't in the row.
- A new All characters window shows what every character on your account carries, on every realm: their bags and bank, and your warband bank. Open it with the new icon in the bag window's search row, left of the bag icon, or type `/fathom chars`, which shows or hides it whichever bags you use (the game's, another addon's or Fathom's) as long as the bags part is on. Pick a character on the left to see their items, with the same items added together, and search them by name; the list says each character's realm and how long ago they were last seen, and the window shows your gold on all characters. It only shows items: you can't use or move them from there. A character shows up once you log in on them with the bags part on, and their bank once you open it at a banker. If you delete or move a character, pick them and click Forget this character. If you lose the window off screen, click Put the All characters window back in Bags, Window.
- On WoW Forever, characters show with their full name, first name and surname ("Mira Ashvale"). The game gives no realm names there, so a realm shows as "This realm" for the one you play on, or by its server number, such as "Realm 4002".
- Point at the gold in the bag window to see your gold on all characters, in groups of realm and faction, each with its total and each character under it (in class colours), and the total over all. When all your characters are on the realm you play on, the groups are just "Horde" and "Alliance"; otherwise they say the realm too, such as "This realm, Horde" or "Realm 4002, Alliance". With only one group you see just the characters. Note: this shows your other characters' names, realms, factions and gold, for example on a stream, but only while you point at the gold in your bag window.
- Fathom keeps this in the bags part's saved file, each character under their GUID (on WoW Forever that holds the server number): item IDs and counts, and each character's name, realm (or nothing on WoW Forever, which has no realm names), class, faction and gold.

### Tooltips

- Item tooltips now say how many of the item you have on all your characters: one line per character (bags and bank), the warband bank, and a total. A character on another realm has the realm after their name, such as "-Argent Dawn", or on WoW Forever the server number, such as "(Realm 4002)". It is on by default and works whichever tooltip you show, Fathom's or the game's. The lines need the bags part on, and don't show while Bagnon, Baganator, Syndicator or ElvUI is loaded, as those show their own counts.
- Note: these lines show your other characters' full names and realms or server numbers on item tooltips, the game's own tooltip too, for example on a stream. To turn them off, untick How many you have on all characters in Tooltips, Items and spells.

### Quality of life

- One key for dialogues now leaves the bank tab purchase popup alone, so Space can't spend your gold. It is a new Purchases switch under the helper, on by default (also for settings you already have); untick it to let the key accept purchases.

### Chat, group finder and Larder

- With fading on, the open tab's faded lines no longer come back when a new person's whisper tab is added to the whisper window ("One window", or "Move to whisper window" for a tab): only the new tab is drawn, the other tabs are left as they are.
- A chat tab's name no longer spills out past the window's left edge when it is longer than its tab (a whisper tab with a two-word character name, for example): the name is always held inside its tab and cut short ("...") if it must be, and a name the game can't measure at first (a new window or tab) gets its full tab as soon as it can (tried again for about a second), and a chat window is measured again when it is shown. A Battle.net whisper tab gets its full name too.
- Larder's group buff reminder now casts the buffs it lists. Out of combat, left-click the box to cast the next missing buff on the next person in range who is missing it, at a rank that suits their level; with 3 or more of one group missing it and the reagent in your bags, it casts the group version instead (Prayer of Fortitude, Arcane Brilliance, Gift of the Wild). Point at the box to see what the next click will cast. Right-drag the box to move it; a left click never moves it. In combat the box no longer hides: it stays on screen greyed out, and clicks go through it to whatever is under it.
- Larder, on WoW Forever: food that gives bonus XP is now used even when the game loads its details late after you log in (for example Spider Sausage and Goblin Deviled Clams). Before, Larder could take such food for food with no effect for the whole session, so Larder HP and Larder Buff used plain or stat food until you typed `/reload`. Larder now waits up to 30 seconds for a food's details and switches to it as soon as they arrive, even if that is later. Right after you log in, a food or drink whose details haven't loaded yet is left out of Larder HP and Larder MP until they do, about half a minute at most. Potions, healthstones, mana gems and bandages whose details are missing no longer make Larder rebuild its macros over and over.

## 0.3.0 (2026-11-30)

### Quality of life

- A new helper, Show keys on the cooldown manager: each spell icon on the game's cooldown manager (its Essential and Utility rows) shows the key you press for that spell, in the corner of the icon and written the same short way as on Fathom's action bars. It finds the spell on Fathom's bars or the game's, even as another rank or inside a macro. It follows bar 1 as it pages or changes with a stance or form. A spell on no button with a key shows nothing. The key text's size can be set for each row, under the helper's switch. Off until you tick it.
- A new helper, One key for dialogues (in place of the DialogKey addon): Space, or a key you pick, presses the first button of a popup, accepts, continues or hands in a quest, and picks the first line when you talk to someone (passing over quests you haven't finished). Number keys 1 to 9 pick a line (each shows its number in front of it), a quest on a greeting page or a reward. It never picks a reward for you when there is a choice, and leaves summons, duels, resurrections and release spirit, invites, kick votes, loot and trade popups, instance locks and shard moves alone unless you untick them. Nothing happens in combat, while you type or with Shift, Ctrl or Alt held, and with nothing to press the key works as usual (Space still jumps). With DialogueUI, its window keeps its own keys and popups are still pressed. Off until you tick it.
- A new helper, Fishing (in place of the everyday part of the FishFry addon): with a fishing pole on and out of combat, Space, or a key you pick, casts Fishing and then reels in. While you fish the bobber is easier to reach and loot is taken at once, put back to your own settings after; mounted, swimming, dead or in combat the key works as usual. A quick double right-click also casts, sound can be made louder while you fish so you hear the splash, and a small bar shown only with a pole holds your best lure, a button that puts your weapons back, a campfire and your sessions. Off until you tick it.
- Catch sessions, with Fishing: each session (from your first cast with a pole on until you take it off) keeps its casts and catches, with where and when. /fathom fishing, or the bar, opens the list, for this character or all of them, even with the helper off.

### Chat

- The chat part's standalone addon is now called Hubbub (it was Chinwag before its first release). In the addon list the chat part is now "Fathom Chat (Hubbub)". Its chat command is now /hubbub (it was /chinwag). Your chat settings are kept.

### Settings

- The addon list and the settings window name the parts the same way: "Looking For Group (Huddle)" and "Food and Potion Macros (Larder)", like "Chat (Hubbub)".

### Action bars

- Each action bar, the pet bar and the stance bar now has its own Key text size setting (6 to 20, 10 as before), next to Key bindings on its tab of the Action bars page. Each bar's tab now has two sections, Showing and Layout; on a small screen the tab scrolls.

## 0.2.0 (2026-11-28)

### Chat, group finder and Larder

- Chat: in a boss fight, where the game hides chat from addons, a chat line now keeps its time, its channel (such as [Guild] or [Party]) and who wrote it, instead of showing only the words. The name is plain text there, not a link you can click. If the game doesn't allow that, those lines show only the words, as before.

### Party and raid frames

- Fixed an error at login with the party and raid frames on, which stopped the dispel highlight being set up.

### Settings, looks and profiles

- Deleting all the text in the settings search box no longer takes you out of the box: you go back to the page you were on and can type a new search straight away.

### Quality of life

- A new helper, Mark the reward that sells for the most: when you turn in a quest that lets you pick one of several rewards, a small gold coin marks the one a vendor pays the most for (its sell price times how many you get; on a tie, each of them). It works on the game's quest window and on DialogueUI's. A second switch, Name the best-selling reward in chat, says once in chat which one it is (and how many you get) and what it sells for. Both are off until you tick them.

## 0.1.1 (2026-11-26)

### Settings, looks and profiles

- Dark text on orange (the main button in a window, a selected chip such as the chat tab you are editing in Chat's settings) stays crisp with a text outline on: it never gets the black outline, which made it unreadable. The other buttons and chips keep the outline you picked, and a chip gets it back when it is no longer selected.

### Chat, group finder and Larder

- Chat: the channel list on a tab now shows only the channels Forever has (General, LocalDefense, Services, Trade and TradeLocal) and your own channels. The leftover channels from the live game (ChromieTime, OOC, NewcomerChat, LookingForGroup and the beta and test discussion channels) are no longer listed, no longer shown by "All channels", taken off your saved tabs, and never joined. A channel of your own with one of those names is taken off too. On game clients in other languages these channels keep their own names and still show.
- Chat: if the server turns down one of your channel names ("Invalid channel name"), Chat stops trying to join it at every login and says once, in chat, which channel it is. When the server's message doesn't say which channel it means, Chat waits until it happens on two logins (or reloads) before giving up. Tick the channel again on a tab to have it tried again. Your channels are now joined one at a time.

## 0.1.0 (2026-11-25)

Fathom's first release: a complete, lightweight replacement for the game's interface, in parts you switch on one by one. Each area below says what it gives you.

### Getting started

- Fathom has its own icon, a porthole looking at an iceberg, in the addon list, on the minimap button and in the addon menu.
- One download, many parts. Switch each part on or off in `/fathom`; a part you switch off is never loaded and costs nothing.
- On your first login a short setup guide opens. Pick a look, the parts you want (it says when another addon you run already does the same job), where the frames sit (a Damage, Healer or Tank layout), whether each role gets its own profile, and whether to move your separate Chinwag, Huddle or Larder over. Skip any step to leave it as it is; `/fathom wizard` opens the guide again.
- Parts that change how the game works start off until you tick them: the chat, the group finder, Larder's macros, the unit frames, the action bars, the party and raid frames, the bags, the minimap, the tooltips, the data bars, the skins, the gear marks and the quality-of-life helpers.
- Already use Chinwag, Huddle or Larder? Fathom offers to move your settings over and switch the separate addon off for that character (`/fathom takeover` asks again). It only offers a part Fathom can actually load, so you are never left without either.
- Switching Chinwag, Huddle or Larder off on one character now counts: Fathom no longer keeps its own Chat, Huddle or Larder off because your other characters still have the separate addon on, and the takeover switches the separate addon off for this character only, as it says.
- Chat (Chinwag), Huddle and Larder now start properly inside Fathom. Before, they could load without setting up: Chinwag's settings window was empty and its chat windows never appeared, and Larder gave an error (Larder.lua:199) instead of making its macros.
- Opening the game's Looking For Group panel no longer flashes it up for a moment before Huddle's list takes its place.
- The General page in `/fathom` says in one sentence what each part changes, under its switch.
- The setup guide now does something even if you only press Next: it ticks the parts it suggests (not ones another addon you run already does, and not Chat, Huddle or Larder, which are yours to pick), so Finish switches them on. Untick any you don't want. It only does this the first time: open the guide again later and it starts from the parts you have on.
- The setup guide has a text size step for the text on Fathom's frames (unit frames, cast bars, action buttons, the XP and reputation bars and the minimap). It is the same setting as on the Fonts and text page, and your frames are redrawn at the new size when you press Finish. Leave it alone and the guide leaves your size alone too.
- Closing the setup guide early (Esc or ×) tells you that nothing changed and that `/fathom wizard` opens it again.
- When you ask a hidden game frame back and it needs a /reload, the settings window says so in its reload bar, not only in chat.
- The small prompt that offers new parts no longer draws its rows over each other when their text runs to two or three lines.
- A minimap button: left-click for settings, right-click for Edit Mode, drag it around the minimap. Hide it in `/fathom` or with `/fathom minimap button off`; Fathom is also in the game's addon menu by the minimap.
- Fathom's frames no longer overlap where they start: action bars 4 and 5 sit under the minimap with slightly smaller buttons, the minimap button moved off the frame rate and latency lines, and the personal resource bar sits clear of the target cast bar. Frames you already moved in Edit Mode, and a minimap button you dragged, stay where you put them (bars 4 and 5 take smaller, closer buttons unless you set a size or spacing).

### Which frame shows

- Every frame Fathom can replace has one choice: Fathom's, the game's, or hidden (both where two can show). So you can also hide a game frame without using Fathom's.
- Each piece is its own choice. The game's pet frame, class power bar and target and focus cast bars stay where they are, working, when you hide the frame they sit on.
- Most game frames come back without a /reload when you pick them again; where one is needed, Fathom says so.

### Settings, looks and profiles

- The settings window lists only the parts you have installed and names the rest on one line. Long pages scroll, and drop-down lists close on Esc without closing the window.
- The settings window fits at any text size. A page's tabs are now listed under it on the left, the list scrolls when it is long, a page scrolls when it is taller than the window, and the window uses more of a tall screen (up to 720 px). Long page names wrap instead of running out of their buttons.
- Search the settings: type in the box at the top of `/fathom`'s side list to find any setting on any page by its name, its tooltip or its choices. Click a result to go straight to it; Esc in the box takes you back.
- Settings controls now grow to fit their text, whatever font you pick: buttons are as wide as their label, a paragraph no longer overlaps the heading under it, drop-down lists are wide enough for their choices, and page names that wrap get a taller button. A font you pick on the Fonts and text page lays the window out again at once (the text size in windows still needs a /reload).
- Two looks, RaidSage and Neutral (`/fathom theme`), and your own: on the Themes page, copy one and change its colours and fonts (or `/fathom theme copy <from> <name>`). Your themes are shared by all your characters. Huddle, Larder and Chat follow the look you pick.
- Fonts and text: pick the fonts for all of Fathom (over any theme's), how big the text on Fathom's frames is (unit frames, cast bars, action buttons, the data bars and the minimap), and how big the text in Fathom's windows is (90 to 130%, after a /reload). The frame text setting's name and tooltip now say everything it changes.
- More fonts to pick from: the game's own fonts (Friz Quadrata, Arial Narrow, Morpheus and Skurri), and any fonts your other addons share through SharedMedia. Each font in the list is shown in itself. If you turn off the addon a font came from, Fathom uses your theme's font until it is back, and keeps the rest of your settings.
- Text outline: on the Fonts and text page, give all of Fathom's text an outline, a thick outline or a sharp monochrome look. It applies to all of Fathom's text, unit frame names and the counts on icons included, except chat messages and text you type. None keeps today's look.
- Chat now uses the Text font you pick on the Fonts and text page, at your chat text size; letters that font doesn't have (Cyrillic, Korean, Chinese) still show in the game's chat font. Untick "Chat text in Fathom's Text font" on Chat's Look page for the game's chat font. A new switch on the Fonts and text page, "Use these fonts for the game's text too", puts the game's own windows, quest text, tooltips and the addons that use the game's fonts in your fonts as well (chat, names over heads and damage numbers stay as they are, and letters of other alphabets may not show while it is on); it starts off, and turning it off puts the game's fonts back.
- If you turn on the game's colour-blind mode, Fathom follows it and adds words where it would otherwise use only red, yellow or green.
- Window size: make Fathom's windows, Huddle and Larder included, bigger or smaller (`/fathom scale 125`). Windows stay where you put them.
- Profiles: one for your whole account to start with. On the Profiles page, make, copy, rename and delete profiles, and pick one for this character, for your spec, for each role (tank, healer, damage) and as the account default. The first that applies is used, and the page says which and why. In a group you can let the role you were given decide. `/fathom profile help` lists the same from chat.
- Share a profile: Export gives a string to copy, with its theme and frame positions. Import shows what a pasted string holds before making it a new profile, so nothing of yours is overwritten.
- A setting that only changes Fathom's frame is greyed out while you pick the game's frame or hidden, and its tooltip says which choice to change. For example, the tooltip options are greyed while the game's tooltip shows, and the minimap's shape and size while the game's minimap shows. A skin's own options are greyed while that skin is off, and the coordinate decimals while the minimap's coordinates are off.
- `/fathom perf` shows how much memory and CPU each part uses.
- A button that is greyed out while your pointer is on it no longer stays lit up.
- `/fathom help` gives one line per command, and the About page lists every command.

### Edit Mode

- Move Fathom's frames in the game's Edit Mode. Positions follow your Edit Mode layout, and the game's Revert button undoes Fathom's moves too.
- With the game's XP and reputation bars hidden, opening Edit Mode no longer stops with an error (StatusTrackingManager.lua) that left Fathom's frames impossible to move and the rest of Edit Mode half set up.

### Unit frames

- Player and target frames: health, power, name and level, in class or reaction colours, with health as a percent, current health or both. Target-of-target, focus and pet frames too, each with its own size and texts.
- A section per frame under Unit frames in `/fathom`.
- "Dead" and "Offline" on a unit frame are easy to read: in the normal text colour, at the right end of the bar where the health text would be, and a long name now stops before the word instead of running under it.
- Click-casting works on them.
- In a vehicle, the player frame shows the vehicle and the pet frame shows you, as the game's own frames do.
- Combo points, holy power, soul shards, chi, arcane charges and essence get their own small bar under the player frame.
- Cast bars for you, your target and your focus: the spell icon, the time left, and a grey shield on casts you can't interrupt. An interrupted or failed cast stays up a moment in red with the word, and empowered spells (Evoker) mark each stage.
- Your cast bar, and any cast whose times the game shows, now move smoothly instead of in small jumps (worst when your computer had been on for days). Channels drain smoothly, even when their times are hidden in combat.
- A cast you can't interrupt now also shows a shield on the spell icon, not only a grey bar, and settings sliders are easier to grab and step with the arrow keys while the pointer is over them.
- Heal prediction and absorbs on the player, target and focus frames (see Party and raid frames).
- Point at a unit frame to see the unit's tooltip, as on the game's frames. With Fathom's tooltips on, it shows where you set them and follows their "In combat" choice.
- The target and focus frames are drawn once when they appear, not twice.
- Buffs and debuffs under the target and focus frames: your debuffs first in larger icons, then the ones creatures put on the unit (other players' debuffs are left out, so a raid's never floods a boss), then buffs, with the time left on each icon, stacks, a cooldown sweep and an edge in the debuff's colour (a buff you can steal or purge too). They update in combat, because the game itself fills them. Pick what shows, the icon sizes, how many in a row and which way the rows grow on the Target buffs and debuffs and Focus buffs and debuffs tabs. The focus frame shows only your debuffs at first.
- How far away your target is, as text left of the target frame ("8-28 yd"), from your spells and the game's interact distances. Off by default: "Distance to your target" on the Target tab. In combat it can be less exact (only your spells answer), and it shows nothing when the game keeps the answer hidden.
- New starting places so nothing of Fathom's overlaps at a 768-tall widescreen UI, and none of it covers the game's own player and target frames: in the Damage and Tank layouts the unit frames, cast bars and class power sit together in the middle, between the game's two frames, with focus above the game's target frame; in the Healer layout they sit above the game's frames, and the party and raid frames start just above the pet and stance bars. The raid frames start higher, near the top left. Frames you have moved in Edit Mode stay where you put them.
- A personal resource bar: your own health and power in a small bar below the middle of the screen, apart from the player frame. Off until you pick it on the Unit frames page (Personal resource bar tab); show it always, in combat only, or with a target or in combat; set its width and bar heights, and move it in Edit Mode. You can also hide the game's Personal Resource Display there: Fathom turns the game's own option for it off, and back on when you pick the game's or Both again, or at your next login if the unit frames are switched off.

### Party and raid frames

- Party frames: you and your party with health, power, name, class colours, role icons, raid markers, and who is offline, dead or a ghost. Set their size, the way they line up and whether you see yourself.
- Raid frames for up to 40: health, a short name, class colours, role icons, raid markers, the leader's crown, and who is offline, dead or a ghost. Sort by raid group or by role, and set their size, spacing, direction and how many groups sit side by side. The game's raid tools (markers, ready check) stay unless you hide them too.
- Someone who joins mid-fight gets a working frame.
- In Edit Mode, the party and raid frames' outline now changes shape when you change the way they line up.
- Click-casting on all of Fathom's unit, party and raid frames: the game's own Click Bindings work on them, and so does Clique. The Click-casting section says which one sets your clicks. Without a binding, left-click targets and right-click opens the menu.
- Heal prediction and absorbs: incoming heals after the health, absorb shields after them (with a glow when a shield is bigger than the missing health), and heal absorbs over the end of the health. Your own heals can have their own colour. Built to work in combat; still to be confirmed in game.
- Heal prediction keeps working after a hiccup. If the game refuses it once, only that one update is drawn the simpler way (all heals in one colour, no glow); it no longer stays that way until you /reload. If the game refuses it every time, it is tried again after your next loading screen. If the game refuses even the simpler way for someone, for example a player in an arena, their heal bars are hidden, with no error, until your next loading screen or a change in your group, or until you target someone else.
- Incoming heals are easy to see, whatever your eyes and whatever the health colour. Thin dark lines mark where health ends and the heals begin, and where the heals end and a shield begins; shields are striped and heal absorbs hatched (with the game's own patterns), so you can tell them apart without relying on colour. Heals are now pale cyan, or with yours split, pale cyan for yours and dark teal for others', and heal absorbs violet, so nothing is green on green or red next to green. On the player, target and focus frames too.
- Heal prediction never comes back on a party frame that no longer has anyone in it, and after a profile switch it follows the new profile's choices.
- Point at a party or raid frame to see that player's tooltip. With Fathom's tooltips on, it shows where you set them and follows their "In combat" choice.
- Buffs, debuffs and a dispel highlight on the party and raid frames. Your buffs on each member show at the top right of each frame as the game's own raid frames pick them (heals over time, shields and buffs like Fortitude), the ones ending soonest first. The debuffs that matter show at the bottom left, picked and ordered as the game's own raid frames do (boss and important debuffs first), followed by the ones you can dispel, each edged in its colour. While someone has a debuff you can dispel, their whole frame is outlined in its colour (with its letter in the game's colour-blind mode). They update in combat, because the game itself fills them, and clicks on the icons still go to the frame, so click-casting works. Point at an icon to see what it is (on raid frames, only out of combat); mouseover macros still cast on the person whose frame it is. "Show tooltips on icons" on each tab turns the tooltips off for party or raid frames. While the game keeps buffs and debuffs hidden from addons (in combat, and in some dungeons and raids), a change shows once that ends. Turn each on or off, and set how many show and how big they are, on the new Party buffs and debuffs and Raid buffs and debuffs tabs; you can also show what anyone in your group can dispel, not only you. The note that said these were missing is gone. Still to be confirmed in game.
- Your heals over time and shields now show on party and raid frames; before, the buffs row stayed empty.
- Party and raid members who are out of range fade, as on the game's raid frames; your own frame never does. Pick how faint they get (40% to start) or turn fading off in the new Range and status section.
- Status icons on party and raid frames: each member's ready check answer (a tick, a cross or a question mark, kept a few seconds after the check), and an icon when someone is being summoned or resurrected, or is nearby but in another phase. The party frames show the leader's crown too, and the raid frames show assistants' flags next to the leader's crown. Each can be turned off. If the game keeps one of these hidden in a fight, that icon just doesn't show. Still to be confirmed in game.
- Preview your raid frames outside a raid: turn on "Preview the raid frames" in the Raid layout section to see 40 placeholders laid out as a full raid, and change the size, spacing and layout while you watch. It turns off when combat starts or you join a raid, and your party frames stay on top of it.
- "Preview the raid frames" now shows the placeholders the first time you click it. Before, the switch could turn on while nothing appeared on screen. The first time you turn it on in a session, a chat line says where the preview is (for example at the top left), since the settings window can cover it; move it in Edit Mode.
- Changing the way the party or raid frames line up (down, up, right or left) no longer makes the frames stretch across the screen in the old and new directions at once.
- Raid and party frames do no work when nothing has changed. A name arriving for anyone (nameplates included) no longer redraws all 40 frames, in combat too. A roster update redraws only the frames whose person changed; in combat, where the game may hide who is who, a roster update still redraws each frame once. Health, heals and power are drawn at most once per frame, however many updates the game sends in that frame. The unit frames do the same for health, heals and power.
- Dragging a slider on the Party and raid frames page no longer redoes all your party and raid frames at every step, or makes them all flicker: only the frames the setting is for change (a raid setting leaves the party frames alone, and a name or power bar switch moves no frames at all). Raid frames sorted by role also cost less in a big raid, laid out exactly as before.
- The game's raid-style party frames and raid frames, once Fathom hides them, stop doing work in the background too: before, each of their member frames went on updating for every health, aura and roster change while hidden.

### Action bars

- Fathom's own bars 1 to 8, with your key bindings and drag and drop. Bar 1 follows your stance or form, and the creature you control, as the game's main bar does. Set buttons, buttons per row, size and spacing per bar.
- Pet bar (right-click to switch autocast) and stance bar, with their key bindings and their own size and layout.
- The bars now start just above the game's XP and reputation bars, where the game puts its own main bar, instead of on top of them. The pet and stance bars no longer overlap each other. Bars you have moved in Edit Mode stay where you put them. If you moved only some of your bars, open Edit Mode and check that bar 1 doesn't now sit on one of them.
- The game's vehicle bar still shows in a vehicle, and in pet battles your keys work the battle as usual.
- Keybind mode: press Keybind mode on the Action bars page (or type `/fathom bind`), point at any of Fathom's buttons and press a key, mouse button or wheel, with Shift, Ctrl, Alt or Cmd if you like. Fathom tells you if the key was already in use. Right-click a button to clear its keys; Escape or Done ends keybind mode. The keys are the game's own bindings, so they also show in the game's Key Bindings.
- Smoother action bars. Looting, using a potion or a global cooldown now redraws only what changed (an item count, a cooldown) instead of every button; changing form redraws bar 1 once; dragging a settings slider redoes only that bar. Bars 6 to 8 are made only once you switch them on.
- The game's Mouseover Cast, Self Cast and Focus Cast settings now work on Fathom's action buttons, as on the game's.
- The game's Press and Hold Casting setting now works on Fathom's action buttons: hold the key to keep casting.
- Action buttons now show when your target is out of range (a red icon, or red key text if you prefer), turn grey when you can't use them and blue when you lack mana or another resource, and show the seconds left on cooldowns. Each can be changed or switched off in the new All bars section of the Action bars page.
- Choose when each bar shows, on its tab of the Action bars page: always, only in combat, only out of combat, on mouseover (the bar is faded until you point at it), hidden, or your own macro conditions such as `[combat][harm] show; hide`. Conditions that aren't written as conditions followed by show or hide make the bar show always, and Fathom says so; a misspelt condition may simply never match. Every bar shows while Edit Mode is open, and vehicles and pet battles still hide the bars as before.
- New action bars 9 and 10, off until you switch them on in the Action bars page, for action slots 97 to 120 that the game shows on no bar of its own. Move them in Edit Mode like the others, and set their keys in keybind mode or under Fathom in the game's Key Bindings. Druids: these slots are your Bear Form (bar 9) and Moonkin Form (bar 10) actions, so what you place there also shows on bar 1 in that form.

### Bags and bank

- One window for your backpack, bags and reagent bag, opened by your bag key and the bag buttons. Search by name and the rest fade. Gear shows its item level, better items a border in their quality colour, grey items a small coin, and new items glow. Your money and free slots are at the bottom.
- Sell junk at a merchant, by button or as soon as the merchant opens. It never sells in combat.
- Bank: talking to a banker opens Fathom's bank window beside the game's, one bank tab at a time with your warband bank's tabs after them. Right-click moves an item between your bags and the bank, and buttons deposit your reagents or warbound items.
- With only Fathom's bank shown, right-clicking an item in your bags at a banker now puts it in the bank, on the tab you're looking at in Fathom's bank window, instead of using or equipping it. In combat it does nothing. Where that bank can't be used, for example at a warband banker before you've bought the warband bank, it says so and leaves the item in your bags. The game's bank is only hidden while the game's bags are hidden too, because right-clicking in the game's bags would still use the item.
- Sort with the game's own sort (never in combat), and pick which end it fills first. Group items by kind to see them under headings: new items, junk, quest items, equipment, consumables, trade goods and the rest.
- If you run Bagnon or another bag addon, Fathom leaves your bags to it and says so.
- Opening the bags or the bank no longer shows a bright blue glow on almost every slot, empty ones included. Only new items glow now, in Fathom's own colour, and only with "Glow on new items" on.
- Lighter bags. When something changes in one bag, only that bag is redrawn, once per frame, instead of every slot you have. Looting with your bags open, items grouped by kind, now costs about a tenth of what it did. The bank uses one set of slots for all its tabs instead of a set per tab, so looking through every tab no longer adds memory; a tab you pick in combat shows its items when combat ends. The extra layer for right-click deposits is only made once you use Fathom's bank alone.
- Upgrade arrows (off by default; Bags settings, Items tab, "Arrow on upgrades"): a small green arrow on gear in your bags and bank that you can wear and whose item level is higher than what you wear in that slot. Rings, trinkets and one-hand weapons are compared with the lower of your two; a two-hand weapon must beat both hands. No arrow when Fathom isn't sure, such as while item data is still loading.

### Minimap

- The minimap in Fathom's frame, square or round, any size. It gets a clock, coordinates, the zone name, the dungeon difficulty, a calendar button that lights up for invitations, tracking, a letter when mail is waiting, expansion and world map buttons, and zoom with the mouse wheel. Each of those can be Fathom's, the game's, both or hidden.
- Other addons' minimap buttons gather in a drawer that opens from a small button on the map. Pick any of them to keep on the minimap instead.
- `/fathom minimap` opens the Minimap settings.
- The game's own coordinates under the minimap no longer show twice with Fathom's. Coordinates on the Minimap page's Text tab is now a choice like the other pieces: Fathom's, the game's, both or hidden.
- The minimap's coordinates use much less memory: while you stand still they no longer ask the game for your position five times a second.
- The minimap can show your frame rate, your latency and how worn your gear is, each switched on by itself on the Minimap page's Status tab (all off to start). Latency can be the world number, the home number or both. Durability shows the percent of your most worn piece next to a repair icon, and below a level you pick (20% to start) it turns red and blinks. They cost nothing while they are off or the minimap is hidden.
- You can choose where the minimap's frame rate, latency and durability show: any corner of the map or under the map (Position on the Status tab). They move at once and keep clear of Fathom's own buttons and text already in that corner. Top left, where they were, stays the default.
- The minimap's text (zone, clock, coordinates, difficulty, calendar date and the drawer button) now grows all the way with the frame text size. The drawer button grows with it and the calendar button widens to fit the date. It used to stop growing early.
- A calendar invitation now puts a "!" after the date, so you don't need to see the colour to notice it.
- With the game's colour-blind mode on, the zone name says whether the zone is friendly, hostile, contested or a sanctuary, in the game's own words where it has them. A long zone name now stays on one line.
- "Friendly" and "Hostile" after the zone name are now in your game's language.
- With the game's mail icon hidden, new mail no longer gives an error (Minimap.lua, "attempt to call a nil value"). The game's mail icon is now hidden where it is, so the game's own code still works; it comes back at once when you pick it again. The game's crafting order icon next to it is not affected.
- Hiding the minimap also hides Fathom's minimap button and the game's addon menu. When nothing is left to click, Fathom tells you in chat that `/fathom` (or Esc, then Options, AddOns, Fathom) still opens its settings.

### Tooltips

- Tooltips in your theme's background and border. Tooltips for people and creatures can sit where you put them in Edit Mode or at the mouse pointer, or hide in combat, or show only while you hold Shift.
- Players' names in class colours and creatures' by how friendly they are, with guild and rank, level, race and class, who they are targeting and a health bar.
- Point at another player out of combat and their item level and specialization appear a moment later. Fathom asks the game one player at a time, remembers for five minutes, and never asks in combat or while the inspect window is open.
- Item tooltips can show the item level on gear, the item ID and the spell ID, and a border in the item's quality colour.
- Lighter item tooltips: while your pointer rests on an item or action button, the game redraws its tooltip five times a second, and Fathom now does almost no work each time.
- With the game's colour-blind mode on, the "Target:" line says in words how a creature being targeted feels about you ("Hostile", "Friendly"). The game's own tooltip line already says it for the creature you point at.

### Data bars, micro menu and bag bar

- XP bar with rested XP, and a reputation bar for the faction you watch, in its standing's colour (with renown and paragon progress). Pick the text, each bar's size, and whether the XP bar goes away at level 60. Point at a bar for the details.
- The game's own XP and reputation bars stay on by default, beside Fathom's, because they also show honor and other bars that Fathom doesn't have. Pick "Fathom's" to hide them. If you had hidden them before, they stay hidden. Fathom's bars now start side by side at the very top of the screen, clear of the game's bars and of the objectives the game shows at the top in delves, battlegrounds and scenarios; move them in Edit Mode.
- The reputation bar's text names your standing ("Friendly 27%"), or your rank with a friendship faction ("Good Friend 30%"), so you no longer need its colour to tell. A long faction name is cut short instead of running onto the XP bar.
- Rested XP is easier to see: it is drawn solid in the theme's mana colour instead of half see-through.
- Quest XP on the XP bar: a green part past your XP shows what the quests ready to turn in will give, and the text adds it ("+8% quests" or "+1,234 quest XP"). Or show all quests in your log, the ones not ready yet in a darker green (failed quests left out). Off until you pick it under Quest XP on the XP tab. It is only on Fathom's XP bar, not the game's.
- The bar text grows with the frame text size all the way, and a bar is always at least as tall as its text. It used to stop at the bar's height.
- The game's own micro menu and bag buttons in two bars of Fathom's, so they work exactly as before. Set buttons per row, size and spacing, and whether a bar stays faint until you point at it. In a vehicle or pet battle the game's bar shows the menu as usual.
- With Fathom's bag bar (or the bag bar hidden), Edit Mode no longer shows the game's empty "Bags" box as well: while Edit Mode is open, the game's bag bar is put out of sight, and it is back when Edit Mode closes. Pick the game's bag bar again and it comes back at once, no /reload.
- Hiding the game's XP and reputation bars no longer gives errors when the bars change or when Edit Mode opens. Fathom now hides the game's whole status bar frame instead of each bar on its own, so the game's code still finds what it needs.
- On the Data bars settings page, the "Status bars shown" choice (it was "XP and reputation bars shown") now sits at the top of the XP, Reputation and Honor tabs only, instead of above every tab, so the Micro menu and Bag bar tabs show just their own choice.
- An honor bar, off until you tick it on the Data bars page (Honor tab): on WoW Forever your PvP rank by its title ("Knight 25%") and the rank points to the next one, with a note when you reach the highest rank this week allows; where the game has honor levels instead, your honor level. Point at it for the details. It sits left of the XP bar; move it in Edit Mode.
- With the bag or micro menu buttons in Fathom's bars or hidden, the game's bag bar and micro menu no longer leave their empty borders (and the gold lines between the bags) behind.

### Chat, group finder and Larder

- Chinwag (chat), Huddle (group finder) and Larder (food and potion macros) are built in, each a part you tick.
- Chat: "Join my channels on every character" no longer tries to join the game's own channels at login, which showed "Invalid channel name" in chat. It now joins only your own channels, and leaves community and guild channels, Trade (Services) and the zone channels to the game.
- A whisper window that overlaps the main chat window now always draws on top of it, also after a /reload; before, its text could show underneath the main window's lines and the main window's tabs could cover it. Click a chat window's title bar or tabs to bring it to the front, and a whisper window comes to the front when it opens or a new whisper arrives in it.
- Chat: pick Chinwag's chat, the game's, both side by side, or neither (which hides every chat message, and the page says so; you can still type and use slash commands). Going back to the game's chat window needs a /reload and switches Chat off; switch it back on under Modules on the General page. Chat's settings have tabs and fit the screen at every window size up to 125%.
- Group finder: Huddle in place of the game's Looking For Group panel, the game's panel, both side by side, or neither (the panel's key then opens nothing). Huddle loads only when you first open it, so it costs no memory until then.
- Group finder: a Role Check button at the bottom left of Huddle's window while you're in a group, for the leader or an assistant, like the one on the game's own listing tab.
- Group finder: the game's popups (the role check, ready checks, group invites) show on top of Huddle's window instead of behind it.
- With a wide font (such as JetBrains Mono), the chat window's "..." settings button no longer pokes out past the window's right edge: it and the close and + buttons (and the small buttons in Huddle's and Larder's windows) widen to fit, and fit again when you change fonts. Long tab names are cut short rather than running under those buttons.
- Inside Fathom, Larder's own minimap button starts hidden (turn it on in Larder's options or with `/larder minimap on`).
- Larder: a group buff reminder, off until you turn it on in Larder's options or with `/larder groupbuffs on`. Out of combat, a small box lists what you can cast that you or your party or raid are missing: your class buff (Fortitude, Arcane Intellect, Mark of the Wild, a blessing and others you know), your own buff such as Inner Fire, a paladin aura or feral form, and a warlock's healthstone. Arcane Intellect and Divine Spirit leave out members without mana. It checks when your group changes, when you leave combat, on a ready check, when you change spec and after you cast one of these buffs.
- Larder uses less memory: it reads your bags again only when something in them changes, not every time an item or spell cooldown starts.
- Larder's No XP buff reminder and group buff reminder now fit their text and follow Fathom's fonts and text size for frames, as you change them: with a wider font the words no longer run past the box's edge.
- Larder reads your buffs once per change and shares them between its macros and both reminders, instead of up to four times.
- Chat windows are never drawn bigger than your screen, and their resize grip stops at the screen's edges. A big window you made on a large screen keeps its size there.
- Chat: a new setting, "Show whispers only in the whisper window", keeps whispers, your replies and away/busy replies out of your other tabs while whispers have their own window(s). Untick it to see them in those tabs again. A whisper with no whisper window open for that person still shows in your other tabs.
- Chat: whisper windows: "One window" now has a tab per person. Switching between it and "Own windows" keeps your open conversations, and both remember their size and place. Turning whisper windows on opens your latest conversations: up to 4 windows, or up to 10 tabs in one window.

### Safe settings

- If Fathom's saved settings get damaged, it resets just the damaged part, tells you in chat, and keeps loading.
- A pasted profile string or a hand-edited settings file can't stop a part loading: wrong values go back to their defaults, sizes are held to the sliders' limits, and a string that would unpack to more than 64 KB is refused. One line in chat names whatever was reset.
- A shared profile or a damaged settings file with huge sizes can no longer cover your screen with party frames, action bars or other frames, not even in the session you switch that part on: sizes are held to their sliders' limits before anything is drawn.
- Plays well with faders. If another addon has made the error messages, raid warnings or the game's tooltip border see-through, hiding them and showing them again, or going back to the game's tooltip, gives back the see-through look it had instead of making it solid.
- Going back to an older Fathom never changes your saved settings, so they are all still there when you update again. Fathom tells you that changes made on the older version aren't saved.

### Skins

- Tick Skins in `/fathom` to give the game's own windows your theme. Each skin has its own tick on the Skins page, and unticking it gives the game's look back with no reload. The windows stay where the game puts them and work as before, in combat too.
- Quest tracker: pick your theme's look, the game's look, or hidden. Your theme gives it its background and fonts, at the size you pick in Edit Mode, and flat progress bars in your accent colour. Hidden takes the whole tracker off the screen, and it stays hidden through quest updates, Edit Mode layouts and instances. Once hidden, it comes back after a /reload when you pick another choice. If you use Questie's tracker, Fathom leaves it alone.
- World map: your theme's border, background and title. Coordinates for you and the cursor at the bottom of the map (hidden in dungeons and raids), and an option to always open the map in a window.
- World map: point at a quest in the map's quest log, or open its details, and the map shows only that quest's icons (Questie's for it too) and your arrow. Every other icon fades out and comes back when you move off the quest; with the quest's details open, they come back when you close the details or the map. Turn it off on the World map tab of the Skins page.
- Character panel: your theme's background, border and fonts, and each item slot a thin border in its item's quality colour. Reputation bars keep their standing colours.
- Talent window: your theme on the frame, title and tabs. The talent tree, loadouts and the Apply and Undo buttons are the game's own, so changing talents works exactly as before.
- Spellbook: your theme on its pages, section headings, spell names and category tabs, and on the window around it as for the talent window. The spell buttons are the game's own, so casting from the book, dragging spells to your bars and click bindings work exactly as before, in combat too.
- Loot: your theme on the loot window, the need and greed roll frames and the bonus roll prompt. Each item sits on a card with an edge in its quality colour, and the roll timers are flat bars in your accent colour. The item icons and the need, greed, transmog and pass buttons are the game's own, so looting and rolling work exactly as before. If your version of the game lacks part of the loot window or bonus roll, the rest still takes your theme, with no error.
- Skins says what it changes. When you switch it on, it names every window and text it themes, and says which ones you can also hide or move. The Skins page says that the quest tracker and Errors and alerts have three choices (Fathom's, the game's or hidden) where the other skins are on or off.
- Error messages, raid warnings and toasts: for each, pick your theme's font, the game's look, or hidden. Toasts include achievements, loot, mounts, Battle.net, voice chat and Delves. You can also move the error messages up or down with "Error text position (up/down)". Colours and toast pictures stay the game's, hidden error messages still play their sounds, and nothing needs a reload. With raid warnings hidden, Edit Mode still shows their box when you turn it on, so you can move them, and they stay hidden in Edit Mode too. A hidden toast that appears under your mouse pointer can't be clicked by mistake (which used to open the achievement or collections window with nothing on screen), and it goes away on its own as usual.
- A hidden toast's reward icons no longer show their tooltips when your pointer passes over the spot.
- Your buffs and debuffs: the game's own icons in your theme, with a thin border and your theme's fonts for the stack count and time left. For buffs and for debuffs, pick your theme's look, the game's look, or hidden; hidden ones come back with no reload, and hiding one while Edit Mode is open happens when you close Edit Mode. They are still the game's icons, so they show in combat, keep their dispel colours, and right-click still cancels a buff. Where they sit and how big they are is set in the game's Edit Mode.
- Damage meter: the game's own damage meter in your theme. Its windows, header, bars and the breakdown that opens when you click a bar take your theme's colours and fonts, with flat bars that keep the game's class colours. It is still the game's meter, so it counts in combat exactly as before, and where it sits, its size, text size, opacity and when it shows stay in Edit Mode. Untick it on the Damage meter tab of the Skins page for the game's look, with no reload.
- Lighter skins: the world map's coordinates use much less memory while you stand still with the map open (they only check your world position, which is cheap, instead of asking the game for your map position ten times a second), and the quest tracker's theme costs about a third less on every quest update, in combat too.
- The quest tracker's theme leaves less garbage behind on each quest update.

### Gear

- A new part, Gear, puts the item level (in the item's quality colour), durability as a percentage (coloured fine, low or very low) and a "!" for a missing enchant on the item slots of your character panel. It is off until you switch it on, loads the first time you open the panel, and each of the three can be switched off on its Gear page. The enchant mark is only on slots that take an enchant on vanilla gear: back, chest, wrists, hands, feet, main hand, and the off hand when it holds a shield or a weapon.

### Quality of life

- A new part, Quality of life, holds small helpers you tick one by one. It is off until you switch it on, and with every helper unticked it doesn't load at login. The first helper, Type DELETE for me: when you destroy a rare or better item, Fathom types the word the game asks for (DELETE, or its translation), so one click on Yes or Enter destroys it. No and Esc still cancel, and other popups are never touched.
