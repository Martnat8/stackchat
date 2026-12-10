# Changelog

## [Unreleased]

- A new message shows a border around the chat box in the message color. The border starts at the top left and goes clockwise. It stays visible while the box is open and fades with the box.
- The border goes around the chat name and the message. Use the Chat Border settings to change the draw speed and the corner radius. The preview shows the result as you change the settings.
- Use the Draw speed slider to set the speed in steps of 0.01×. The minimum speed is 0.05× and the maximum speed is 0.75×.
- With Ease in and out, the border starts at a low speed. Its speed increases, then decreases as it closes. A bright point moves with the end of the border and fades as the border closes.
- Select Ease out in the Chat Border settings to start the border at a high speed and decrease its speed as it closes.

## [0.1.0b8] - 2026-12-09

- Enter, `/`, and Reply skip minimized whispers. When there’s no eligible chat, the shortcuts open Party, Guild, or Local, in that order.
- Separate whisper chats with no sent or received messages are deleted after three minutes or as soon as you minimize them. Unsent drafts in those chats are discarded.
- Minimized chat notifications show the source chat title above the message, with less space below the message and before the Shared button when it’s underneath.
- Moved the scrollback limit to the global **Max saved messages** setting. It defaults to 50 per chat and shows an inline error for invalid entries.
- Moved **Show player last names** to the main StackChat settings so it applies to all chats.
- Removed the global visibility timeout and override checkboxes. Each chat’s window timeout can be set directly; Shared notifications use the standard timing.
- Trade now combines Trade, TradeLocal, and Services, with a checkbox for each feed in Trade settings.
- Added independent message-type checkboxes to mixed-feed chats, including Local, Guild, group chats, Whispers, Loot, System Messages, and channel notices.
- Added a built-in **Defense** chat for LocalDefense, with its own feed checkbox. WorldDefense is not routed to it yet.

## [0.1.0b7] - 2026-12-08

- At login and after you use `/reload`, StackChat starts with the chat history windows closed. Click a chat button to open its history window.
- The chat input box opens when you press Enter or `/`. It also opens when you press `R` to reply. You can type before you release the key.
- The chat input box shows one slash when you press `/` to open it.

## [0.1.0b6] - 2026-12-07

- Add a movable Social button with Blizzard’s original icon and online-friend count while stock chat is hidden.
- Grey out the Social icon and suppress its hover and press effects while it is unlocked.

## [0.1.0b5] - 2026-12-07

- Add Raid, Instance, and session-only Officer chats; add minimized Encounter, Battleground Updates, and Progression feeds.
- Add chat filters for NPC dialogue, built-in emotes, guild extras, and Battle.net notices; route delivery feedback without starting a new whisper conversation.
- Pin joined channels and linked community streams independently of their numbered slots, manage channel notices, and opt in to voice transcripts.
- Preserve player class colors and chat text colors when restoring saved scrollback.
- Auto-minimize hidden whisper chats after an hour of inactivity even if the UI was reloaded or the stack was temporarily unlocked.
- Group hidden whisper conversations under one Shared entry with the last message date for each contact.
- Add a Delete button to each hidden whisper row that removes the conversation and its local history after confirmation.
- Label the Shared menu sections Open and Notify.
- Return minimized whispers to the stack on new messages in either direction and remove the per-contact Alerts checkbox.
- Allow an explicitly authorized release to publish its pending commits and tag in one atomic push.

## [0.1.0b4] - 2026-12-06

- Open whispers in separate chats by default, restore their per-character windows on reload, and minimize them after 60 minutes hidden without new whispers. Turn this off in StackChat settings to keep one Whispers chat.
- Save configurable scrollback for each chat, enabled by default for Guild, Party, Loot, and Whispers. Guild history is shared within the same guild; other histories are per-character. Restore history on first view and mark session boundaries.

## [0.1.0b3] - 2026-12-06

- Shift-click a character name to see their name, level, class, guild in angle brackets, and location in the originating chat.

## [0.1.0b2] - 2026-12-03

- Rename BetterChat to StackChat, including its settings, addon folder, and saved-variable name.
- Adopt the project version and release rules and fix GitHub Actions validation and packaging.
- Make `/w` switch to Whispers and the Reply binding and `/r` address the last incoming whisper.
- Document which chat types and channels StackChat displays.
- Open player whispers started from Group Finder and other Blizzard menus in StackChat when stock chat is hidden.
- Right-click character and Battle.net names in chat and notifications to open Blizzard’s player menu.
- Show player names in brackets and color character names by class when class information is available.

## [0.1.0b1]

- Adopt `0.1.0b1` as the pre-release baseline for the existing stacked chat windows, Whisper support, and notification and composer fixes.
