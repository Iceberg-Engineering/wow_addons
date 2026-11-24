# Fettle changelog

All notable changes to Fettle (working name). Versions follow [Semantic Versioning](https://semver.org/).

## 0.1.0 (unreleased)

- One download, many parts: switch each part on or off in `/fettle`. A part you switch off is never loaded and costs nothing.
- On your first login Fettle says hello in chat and asks which parts that change how the game works you want: the group finder, Larder's macros, the unit frames and the action bars start off until you tick them (`/fettle welcome` asks again).
- Profiles: one for your whole account by default. On the Profiles page in `/fettle` you can make, copy, rename and delete profiles, and pick one for this character, for your current spec, for each role (tank, healer, damage) and as the account default; the first that applies is used, and the page says which and why. In a group you can let the role you were given decide. `/fettle profile help` lists the same from chat.
- Share a profile: Export on the Profiles page gives a string to copy, with its theme and frame positions. Import shows what a pasted string holds before making it a new profile, so nothing of yours is overwritten.
- Two looks to choose from, RaidSage and Neutral (`/fettle theme`), and your own: on the Themes page in `/fettle`, copy one and change its colours and fonts (or `/fettle theme copy <from> <name>`). Your themes are shared by all your characters.
- Fonts and text: one page in `/fettle` to pick the fonts for all of Fettle (over any theme's) and how big the text on unit frames and cast bars is, apart from the window size. For all your characters.
- Each unit frame, cast bar and the class power bar has one choice: Fettle's, the game's, both, or hidden, so you can also hide a game frame without using Fettle's.
- Action bars: Fettle's own bars 1 to 8, with your key bindings and drag and drop. Bar 1 switches with your stance or form, and when you control another creature, as the game's main bar does. Pick per bar Fettle's, the game's, both or neither, and set buttons, buttons per row, size and spacing. Move them in Edit Mode. The game's vehicle bar still shows when you are in a vehicle, and in pet battles your keys work the battle as usual.
- Pet and stance bars: your pet's actions (right-click to switch autocast) and your stances or forms, with their key bindings, the same choices and Edit Mode.
- Move Fettle's frames in the game's Edit Mode. Positions follow your Edit Mode layout, and Blizzard's Revert button undoes Fettle moves too.
- A minimap button: left-click for settings, right-click for Edit Mode, drag it around the minimap. Hide it in `/fettle` or with `/fettle minimap off`; Fettle is also in the game's addon menu by the minimap. Left-click again closes the settings. Inside Fettle, Larder's own minimap button now starts hidden (turn it back on in Larder's options or with `/larder minimap on`).
- Every message from Fettle reads as a sentence, `/fettle help` gives one line per command, a mistyped command says "Unknown command 'xyz'. Type /fettle help.", and the About page lists every command.
- `/fettle perf` shows how much memory and CPU each part uses.
- Chinwag (chat), Larder and Huddle are built in. Chat is one of the parts you tick on first login, since it replaces the game's chat window; its tabs and settings follow the theme you pick. If you already use them, Fettle offers to move your settings over and switch the separate addons off for that character (`/fettle takeover` asks again). It only offers a part Fettle can actually load, so you're never left without both.
- New player and target frames: health, power, name and level (inside the health bar, before the name), in class or reaction colours, with health shown as percent, current health or both. They work with click-casting, you move them in Edit Mode, and you can hide the game's own frames. Turn them off or resize them under Unit frames in `/fettle`, which has a tab for each frame instead of one long page.
- Target-of-target (with its health in percent), focus and pet frames, each with its own size and texts. You can hide the game's focus and pet frames; the game's target-of-target goes with its target frame.
- In a vehicle, the player frame and your cast bar show the vehicle and the pet frame shows you, as the game's own frames do.
- If Fettle's saved settings get damaged, it resets just the damaged part, tells you in chat, and keeps loading.
- Going back to an older Fettle version never changes your saved settings, so they are all still there when you update again. Changes you make while on the older version aren't saved, and Fettle tells you so.
- The settings window lists only the parts you have installed and names the rest on one line. Huddle and Larder have their own pages with a button to their options, the current page is marked with a bar, buttons, boxes and switches are easier to see, and a theme picked in combat says it changes when combat ends.
- Combo points, holy power, soul shards, chi, arcane charges and essence get their own small bar under the player frame, in place of the game's. Move it in Edit Mode and size it under Unit frames in `/fettle`.
- Cast bars for you, your target and your focus, with the spell icon, time left and a grey shield on casts you can't interrupt. Move them in Edit Mode. An interrupted or failed cast stays up a moment in red with the word, and empowered spells (Evoker) show a mark where each stage is reached.
- Huddle and Larder now follow the look you pick in `/fettle theme`. Long settings pages show a thin scrollbar, and drop-down lists have an arrow, show ten choices at a time (scroll for more), and close on Esc without closing the window behind them.
- A window and text size setting in `/fettle` (or `/fettle scale 125`) makes Fettle's windows, including Huddle and Larder, bigger and easier to read, or smaller. It applies to all your characters at once, and windows stay where you put them.
- Huddle now loads only when you first open it (`/huddle`, its key, or the game's Looking For Group panel), so it costs no memory until you open it or Fettle's settings. `/fettle modules` shows it as "on: loads when you open it".
