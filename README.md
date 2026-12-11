# StackChat

**Version:** 0.1.0b8

StackChat is a WoW: Forever addon (interface `16001`) that splits chat into stackable windows. See [chat coverage](docs/chats.md) for supported and unsupported channels.

## Install or upgrade

Extract a release ZIP into `Interface/AddOns` so the manifest is at `Interface/AddOns/StackChat/StackChat.toc`.

StackChat replaces BetterChat. Exit WoW before upgrading and remove the old `Interface/AddOns/BetterChat` folder so both addons don't run at once. To keep your layout and settings, back up `WTF/Account/<account>/SavedVariables/BetterChat.lua`, copy it to `StackChat.lua` in the same directory, and change the top-level assignment from `BetterChatDB =` to `StackChatDB =`. Do not overwrite an existing `StackChat.lua` unless you intend to replace those settings. WoW does not automatically load saved settings from the old addon's file.

When **Hide stock WoW chat** is enabled, click the **Social** icon next to the stack to open WoW’s built-in Friends tab. To move it independently of the stack, right-click it, choose **Unlock**, drag it, then right-click and choose **Lock** to save its position.

## Chat visibility

Click a chat’s button to **minimize** or reopen its window. Minimizing leaves the button in place, whether the chat is docked or floating. To **hide** the chat itself, right-click its button and choose **Hide**. That removes its button and moves the chat to **Shared**. To bring it back, select it under **Show** in **Shared**; it returns to its previous docked or floating placement.

Use **New messages while minimized or hidden** in a chat’s settings to choose what happens when a new message arrives while its window is minimized or the chat is in Shared.

## Whispers

In separate-chat mode, StackChat starts with no whisper windows if the character has no saved conversations. Incoming whispers create a conversation for that player and show a notification without opening the history window. Press **R** (the default Reply binding) to type a reply in that conversation.

A conversation with no sent or received messages is deleted after three minutes or as soon as you hide it, even if it has an unsent draft. A conversation with messages is automatically hidden after its window has been minimized for 60 minutes without a whisper sent or received. Sending or receiving a new whisper returns a hidden conversation to the stack with its window minimized. Under **Show** in **Shared**, choose **Whispers** to see both hidden conversations and conversations with minimized windows, newest first, with the date of the last sent or received message. Click a contact to open its chat, or choose **Delete** to remove that conversation and its StackChat history. Dates are kept even if scrollback is off; a dash means no date is available.

On reload or login, StackChat restores the character’s whisper chats, including hidden ones. Conversations with existing scrollback from earlier builds also appear, even if their window layout was not saved. Contacts without a reliable identity are session-only.

To use one collective **Whispers** chat instead, turn off **Separate whispers by player** in StackChat settings and reload the UI.

## Scrollback

Guild, Party, Loot, and Whispers save their last 50 messages by default. Use **Max saved messages** in the main StackChat settings to set a limit from 1 to 500 per chat (per conversation for Whispers). Each chat’s settings still let you turn saving on or off. Past messages load only when the history window opens, not when a notification appears. A new session starts with a `---` divider in the history, followed by the date if the day also changed.

Guild history is shared by your characters in the same guild. Other histories are per-character, including Party, Loot, and Whispers. Messages are stored locally in WoW’s SavedVariables; don’t share those files if you want to keep your chat private. Restricted messages and whispers without a reliable contact identity are not saved. Changes are batched at most once per second, so reloading or logging out during that interval can leave the newest messages unsaved.

## Development and releases

Run `nix develop` for Node.js, Lua 5.1, and workflow linting. Run `node --test scripts/*.test.mjs`, `node scripts/check-version.mjs`, and `lua tests/chat-visibility.lua` before opening a PR. Every commit must update `CHANGELOG.md`; keep version metadata unchanged in PRs after the initial versioning adoption.

`VERSION` is the source of truth. Bump patch for fixes, minor for backward-compatible features, and major for breaking changes. Pre-releases append `b0`, `b1`, and so on. From a pre-release, `dev` increments the suffix and `prod` removes it without bumping the numeric version again. Published versions, tags, and assets are immutable.

The repository owner creates releases with `node scripts/release.mjs <prod|dev> [patch|minor|major]` from a clean `main` that includes the current upstream `main`. Local commits intended for the release can be included in the same push. The helper defaults to `patch`; it updates metadata and the changelog, then creates a local commit and annotated tag. It never pushes. If the owner authorizes publishing, push `main` and the tag atomically to the upstream repository; the tag triggers GitHub publishing.
