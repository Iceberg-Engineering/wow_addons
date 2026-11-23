# Chinwag

A chat window for **WoW Forever** whose tabs and settings are the same on every character of your account. Set up your General, Loot, Guild and Trade tabs once, log in on an alt, and it's all there.

## What it does

- **Replaces the game's chat window** with Chinwag's own: a flat dark window with tabs, in the RaidSage look. The game's own input box sits under it, so typing, `/` commands, links and macros work as always.
- **Account-wide.** Tabs, what each tab shows, window positions and sizes, text size, background, timestamps and chat colours are saved for your whole account. Every character sees the same chat.
- **Per-character if you want.** Settings > **Own settings for this character** gives one character its own copy. **Share these with all characters** makes that copy the shared one.
- **Starts from what you have.** The first time you log in, Chinwag copies the tabs from the game's chat settings of that character. **Take tabs from the game's chat** does it again later.
- **Tabs show what you pick**: say, whisper, party, guild, loot, money, XP, system messages, addon messages and more, plus any mix of channels (or all of them). Zone channels are kept by plain name ("General", "Trade"), so they follow you between zones. After a login or `/reload` each window opens on its General tab (or its first tab).
- **Several windows.** Right-click a tab to move it to a new window (a separate loot window, say), or back. Drag a window by its tab bar, resize it from the corner, or lock them all.
- **Colours for every character.** Click the swatch next to a message type in Settings to change its colour; Chinwag sets it on every character you log in with.
- **Your channels on every character.** Custom channels your tabs show are joined on every character (Settings > **Join my channels on every character**).
- **Input box where you want it:** Settings > **Input box**: below the main window (default), above it, or inside it at the bottom. Below and above swap by themselves when the window is at the edge of the screen. The box only shows while you type (press Enter to start).
- **Hide the game's chat buttons** (the yellow chat menu bubble, channels, voice and text-to-speech buttons): Settings > **Show the game's chat buttons**. When shown, they sit in a column on the left of the main Chinwag window.
- **Copy from chat:** right-click a tab and pick **Copy text...** (or type `/chinwag copy`) to get the tab's lines as plain text, selected and ready for Ctrl+C. With timestamps on, click a line's timestamp to copy just that line.
- **Web addresses** typed in chat (`https://...`, `www....`) show as blue links. The game can't open a browser, so a click opens the address in a copy box.
- **Right-click a name** in chat for the usual menu (whisper, invite, report and so on).
- **Whisper windows:** Settings > **Whispers**: **In tabs** (default, like the game's chat), **Own windows** (each conversation pops out into its own small window), or **One window** (all whispers in one window). Whispers also stay in your normal tabs if those show whispers. Close a whisper window with its ×; it comes back with the next whisper. Per-person windows are cleared at login; the combined window keeps its place. Switching the setting removes whisper windows the new choice doesn't use.
- Unread tabs light up orange. Mouse wheel scrolls (Shift to jump to the top or bottom, Ctrl a page at a time); the arrow in the corner takes you back to the newest line. Hover an item link for its tooltip. Click and drag to select and copy text.

<!-- Screenshots: add in-game shots to docs/chinwag/ and link them here. -->

## Commands

| Command | What it does |
| --- | --- |
| `/chinwag` | Open or close the settings |
| `/chinwag import` | Take the tabs from the game's chat settings (replaces Chinwag's) |
| `/chinwag reset` | Move the windows back to the bottom left |
| `/chinwag off` | Go back to the game's chat window (after `/reload`) |
| `/chinwag on` | Use Chinwag again (after `/reload`) |

## Good to know

- **Timestamps:** use either Chinwag's (Settings > Time) or the game's (Options > Social), not both, or chat lines show the time twice.
- **Whispers** show in your tabs. Chinwag sets the game's "New whispers" option to "In-line" so whispers don't open hidden windows of the game's chat, and puts your old setting back when you turn Chinwag off (`/chinwag off`, then `/reload`).
- **The combat log** tab of the game's chat is hidden with the rest. Chinwag is for chat, not combat text.
- **History:** Chinwag keeps the last 1000 lines. With **Keep chat history between sessions** on (the default), they come back after `/reload` or your next login, for as long as **Keep it for** says (1 hour to 7 days, default 1 day). History is saved per character, so each character sees its own chat. Text the game has made secret is never saved, and nor are Battle.net lines (their names only work in the session they arrived in). The saved history is plain text in your character's SavedVariables file and includes whispers and guild/officer chat; turn the option off if you'd rather not keep that on disk.

## Under the hood (and why it stays out of trouble)

- **Formatting:** Chinwag listens to the chat events itself and passes each one to the game's own chat formatter (`ChatFrameMixin.MessageEventHandler`), with Chinwag's own hidden frame as the "window". So names, class colours, links, language tags, AFK/DND flags and other addons' chat filters all look and work the same as in the game's chat. The formatter only ever writes to Chinwag's frame.
- **The game's chat windows** are moved into a hidden frame and stop listening to chat events (`UnregisterEvent`). Chinwag never writes fields on them. They still print lines that come from elsewhere (level-up, the guild message of the day, slash command output, addons' `print()`), and a `hooksecurefunc` on their `AddMessage` passes those to Chinwag. A hook can't change or taint the game's own code.
- **Whispers** are the one exception: the game's (hidden) main chat window still formats them, so the `/r` reply target, the whisper sound and the taskbar flash stay in the game's own code. Chinwag takes the finished line from that window.
- **The input box** is the game's own. Chinwag only moves it under its window (`SetParent`, `SetPoint`) and hides its border art, so sending chat and running slash commands and macros happen exactly as before.
- **Secret values:** the formatter runs in a `pcall`. If it fails, for example on text the game has made secret, Chinwag shows the bare text without reading it. Channel names are checked with `issecretvalue` before Chinwag does anything with them.
- **Links:** clicks go to the game's `SetItemRef`, as if you had clicked in the game's main chat window. (Like any addon chat window, a click on a player's name opens a whisper from addon code. If the game ever refuses that, type `/w name` instead.)
- **Window positions** are Chinwag's own (account-wide), not the game's per-character layout cache.

## License

MIT, by Iceberg Engineering AB (see [LICENSE](LICENSE)). The bundled fonts keep their own SIL Open Font License.

If Chinwag keeps the gossip flowing and we meet some day, you can buy us a beer.
