# Chinwag changelog

All notable changes to Chinwag. Versions follow [Semantic Versioning](https://semver.org/).

## 0.1.0 (unreleased)

- A damaged or hand-edited settings file can no longer make a chat window bigger than the screen: windows stay between 220 by 90 and 1600 by 1000, and the resize grip stops there too.
- A chat window whose saved position doesn't make sense (a damaged or hand-edited settings file) now opens at a default place instead of not showing.
- New addon **Chinwag**: replaces the chat window with its own tabs and windows, shared by every character on your account. It starts from your current chat tabs. Pick what each tab shows (message types and channels), move tabs into their own windows, change chat colours, and set text size, background, timestamps and where the input box goes once for all characters, and hide the game's chat buttons if you like. Copy text from a tab (or one line, by clicking its timestamp), and click web addresses in chat to copy them. Whispers can pop out into a window per conversation or one combined window. Your chat comes back after a /reload or the next login (for 1 hour to 7 days, your pick). A character can keep its own settings instead. `/chinwag` opens the settings.
- Chinwag now shares its look and code with Fettle's chat module: its windows use the same controls as Larder and Huddle, and on Russian, Korean and Chinese game clients it uses the game's own font so every letter shows.
- The settings window (`/chinwag` or the gear on a tab) now has tabs: Chat tabs, Look, Whispers and history, and Shared settings. It is much shorter, so it fits the screen even at the game's largest UI scale. Every setting is still there and works as before.
