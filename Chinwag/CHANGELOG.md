# Chinwag changelog

All notable changes to Chinwag. Versions follow [Semantic Versioning](https://semver.org/).

## 0.1.0 (unreleased)

- A whisper window that overlaps the main chat window now always draws on top of it, also after a /reload; before, its text could show underneath the main window's lines and the main window's tabs could cover it. Click a chat window's title bar or tabs to bring it to the front, and a whisper window comes to the front when it opens or a new whisper arrives in it.
- A new setting, "Show whispers only in the whisper window", keeps whispers, your replies and away/busy replies out of your other tabs while whispers have their own window(s). Untick it to see them in those tabs again. A whisper with no whisper window open for that person still shows in your other tabs.
- Whisper windows: "One window" now has a tab per person. Switching between it and "Own windows" keeps your open conversations, and both remember their size and place. Turning whisper windows on opens your latest conversations: up to 4 windows, or up to 10 tabs in one window.
- A chat window is never drawn bigger than your screen, and its resize grip stops at the screen's edges. A big window you made on a large screen keeps its size there. A damaged or hand-edited settings file with a window size, text size or fade time that makes no sense goes back to the default.
- A chat window whose saved position doesn't make sense (a damaged or hand-edited settings file) now opens at a default place instead of not showing.
- New addon **Chinwag**: replaces the chat window with its own tabs and windows, shared by every character on your account. It starts from your current chat tabs. Pick what each tab shows (message types and channels), move tabs into their own windows, change chat colours, and set text size, background, timestamps and where the input box goes once for all characters, and hide the game's chat buttons if you like. Copy text from a tab (or one line, by clicking its timestamp), and click web addresses in chat to copy them. Whispers can pop out into a window per conversation or one combined window. Your chat comes back after a /reload or the next login (for 1 hour to 7 days, your pick). A character can keep its own settings instead. `/chinwag` opens the settings.
- Chinwag now shares its look and code with Fathom's chat module: its windows use the same controls as Larder and Huddle, and on Russian, Korean and Chinese game clients it uses the game's own font so every letter shows.
- The settings window (`/chinwag` or the gear on a tab) now has tabs: Chat tabs, Look, Whispers and history, and Shared settings. It is much shorter, so it fits the screen even at the game's largest UI scale. Every setting is still there and works as before.
