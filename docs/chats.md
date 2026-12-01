# WoW chat types and StackChat coverage

This inventory uses the **WoW: Forever** client event list as its baseline. It also lists common numbered channels from other WoW versions where noted. An event in the client API is not a guarantee that a feature is active on every realm or in every game version.

**StackChat window** names the native destination in [`StackChat/LocalChat.lua`](../StackChat/LocalChat.lua). **Not displayed** means StackChat has no route for that event or channel. It doesn't mean Blizzard suppresses it: the stock chat can still show it if **Hide stock WoW chat** is disabled and the appropriate stock filter or channel is enabled. Some rows describe data or separate UI surfaces, not ordinary chat lines. **Shared** is the notification and composer surface for minimized chats, not an additional message source.

## Player conversations and emotes

| Message type or channel | WoW event | Description | StackChat window |
| --- | --- | --- | --- |
| Say (`/s`, `/say`) | `CHAT_MSG_SAY` | Speech visible to nearby players. | Local |
| Yell (`/y`, `/yell`) | `CHAT_MSG_YELL` | Local speech with a larger range than Say. | Local |
| Custom emote (`/e`, `/emote`, `/me`) | `CHAT_MSG_EMOTE` | Player-written action or roleplay text prefixed with the character's name. | Local |
| Built-in text emote (e.g. `/wave`, `/dance`) | `CHAT_MSG_TEXT_EMOTE` | Blizzard-written emote text, sometimes with an animation, sound, or different wording when targeted. | Local |
| Incoming character whisper | `CHAT_MSG_WHISPER` | Private message from another WoW character. | Whispers |
| Outgoing character whisper (`/w`, `/tell`) | `CHAT_MSG_WHISPER_INFORM` | The sender's copy of a private message to a WoW character. Reply (`/r`) selects a recipient; it isn't a separate message type. | Whispers |
| Incoming Battle.net whisper | `CHAT_MSG_BN_WHISPER` | Private message from a Battle.net account, which can come from another Blizzard game or the Battle.net client. | Whispers |
| Outgoing Battle.net whisper | `CHAT_MSG_BN_WHISPER_INFORM` | The sender's copy of a message addressed to a Battle.net account rather than a character. | Whispers |
| Party (`/p`, `/party`) | `CHAT_MSG_PARTY` | Text to the player's regular party. StackChat's Party window is gated on membership in the home group. | Party |
| Party leader | `CHAT_MSG_PARTY_LEADER` | A party message sent by the leader and tagged separately; not a separate channel to join. | Party |
| Raid (`/ra`, `/raid`) | `CHAT_MSG_RAID` | Text to members of the raid group, not just the player's subgroup. | Not displayed |
| Raid leader | `CHAT_MSG_RAID_LEADER` | A raid message sent by the leader and tagged separately. | Not displayed |
| Raid warning (`/rw`) | `CHAT_MSG_RAID_WARNING` | Prominent instruction from the raid leader or an authorized assistant; can also appear as a stock on-screen warning. | Not displayed |
| Instance (`/i`, `/instance`) | `CHAT_MSG_INSTANCE_CHAT` | Text to a matchmade instance group, such as a queued dungeon, Raid Finder group, or battleground team. Separate from the home party or raid. | Not displayed |
| Instance leader | `CHAT_MSG_INSTANCE_CHAT_LEADER` | A message tagged as coming from the instance group's leader. | Not displayed |
| Guild (`/g`, `/guild`) | `CHAT_MSG_GUILD` | Text shared with guild members. StackChat's Guild window requires guild membership. | Guild |
| Guild officer (`/o`, `/officer`) | `CHAT_MSG_OFFICER` | Private guild channel controlled by rank permissions. It is not part of the normal Guild feed. | Not displayed |
| Guild Discord | `CHAT_MSG_GUILD_DISCORD` | Text on a guild's linked Discord chat channel where the integration is available. | Not displayed |
| Communities / Blizzard Groups | `CHAT_MSG_COMMUNITIES_CHANNEL` | Text in a specific stream of a WoW Community or Battle.net Group. Stock chat can display linked streams with channel numbers, but they are not General or Trade. | Not displayed |
| Voice transcription | `CHAT_MSG_VOICE_TEXT` | Speech-to-text output from supported in-game voice chat when transcription is enabled. The voice audio itself is not text chat. | Not displayed |

## Numbered public and custom channels

`/1`, `/2`, and other `/N` shortcuts refer to **local channel slots**, not fixed channel identities. Slots can change as channels are joined or left. StackChat listens to `CHAT_MSG_CHANNEL` only for **General** (built-in ID from `C_ChatInfo.GetGeneralChannelID()`, fallback `1`) and **Trade** (built-in ID `2`). It checks the event's `zoneChannelID`, not the slot or displayed name, and skips messages whose ID it cannot read. The other names below are not exhaustive: players can create channels with arbitrary names.

| Channel | WoW event | Description | StackChat window |
| --- | --- | --- | --- |
| General | `CHAT_MSG_CHANNEL` | Public chat for the current zone, often in slot `/1`. | General |
| Trade | `CHAT_MSG_CHANNEL` | Buying and selling goods and discussing profession services; shared across participating cities and hubs. Often `/2`. | Trade |
| Trade (Services) | `CHAT_MSG_CHANNEL` | Separate Retail channel for finding or advertising raid, dungeon, and PvP services. It is not the regular Trade channel. | Not displayed |
| Local Defense | `CHAT_MSG_CHANNEL` | Zone-specific defense and world-PvP alerts or coordination, where offered. | Not displayed |
| World Defense | `CHAT_MSG_CHANNEL` | Broader world-PvP defense alerts or coordination on versions that offer this channel. | Not displayed |
| LookingForGroup / Looking for Group | `CHAT_MSG_CHANNEL` | Broad public text channel for recruiting groups, especially in Classic. Separate from Group Finder listings and Instance chat. | Not displayed |
| Guild Recruitment | `CHAT_MSG_CHANNEL` | Public guild recruiting channel on clients or realms where offered. Separate from private Guild chat. | Not displayed |
| Newcomer Chat | `CHAT_MSG_CHANNEL` | Help channel for eligible new players and volunteer guides. The local slot varies. | Not displayed |
| HardcoreDeaths (Classic Hardcore) | Classic global channel | Dedicated feed for player death announcements on supported Hardcore realms, not a conversation channel. | Not displayed |
| Custom public or private channels (`/join <name>`) | `CHAT_MSG_CHANNEL` | Player-created rooms, for example `world`, `LFG`, or a guild alliance channel; may be moderated or password-protected. A custom `LFG` is not the built-in LookingForGroup channel. | Not displayed |

## Channel housekeeping and delivery notices

| Message type | WoW event | Description | StackChat window |
| --- | --- | --- | --- |
| Channel join | `CHAT_MSG_CHANNEL_JOIN` | A participant joined a numbered channel; distinct from their first chat message. | Not displayed |
| Channel leave | `CHAT_MSG_CHANNEL_LEAVE` | A participant left a numbered channel. | Not displayed |
| Leave prevented | `CHAT_MSG_CHANNEL_LEAVE_PREVENTED` | The client prevented leaving a channel. | Not displayed |
| Channel list | `CHAT_MSG_CHANNEL_LIST` | Channel member-list output, for example in response to a channel list command. | Not displayed |
| Channel notice | `CHAT_MSG_CHANNEL_NOTICE` | Channel status or configuration notices such as you joining or leaving, or an error entering the channel. | Not displayed |
| User-specific channel notice | `CHAT_MSG_CHANNEL_NOTICE_USER` | Channel actions involving a named player, for example an invite, kick, or ban. | Not displayed |
| Away response | `CHAT_MSG_AFK` | Automatic away reply associated with a whisper. Setting `/afk` is not a conversation channel. | Not displayed |
| Do-not-disturb response | `CHAT_MSG_DND` | Automatic do-not-disturb/busy reply associated with a whisper. | Not displayed |
| Ignored recipient | `CHAT_MSG_IGNORED` | Delivery feedback that the intended recipient is ignoring the sender. | Not displayed |
| Filtered message | `CHAT_MSG_FILTERED` | Client feedback about a message blocked by a chat filter. | Not displayed |
| Restricted chat | `CHAT_MSG_RESTRICTED` | Client feedback that a chat action is disallowed; not the same as a secret value in an otherwise routable event. | Not displayed |
| Offline Battle.net recipient | `CHAT_MSG_BN_WHISPER_PLAYER_OFFLINE` | Notice that a Battle.net whisper could not be delivered to an offline account. | System Messages |

## NPC, encounter, and PvP text

| Message type | WoW event | Description | StackChat window |
| --- | --- | --- | --- |
| NPC say | `CHAT_MSG_MONSTER_SAY` | Nearby NPC dialogue. | Local |
| NPC yell | `CHAT_MSG_MONSTER_YELL` | NPC shout or announcement. | Local |
| NPC emote | `CHAT_MSG_MONSTER_EMOTE` | Scripted NPC action or narrative line rather than speech. | Local |
| NPC whisper | `CHAT_MSG_MONSTER_WHISPER` | Private NPC dialogue to the player, not an addressable character whisper. | Not displayed |
| NPC party dialogue | `CHAT_MSG_MONSTER_PARTY` | Scripted NPC dialogue directed to the party. Stock groups this with Party, but StackChat does not. | Not displayed |
| Boss emote | `CHAT_MSG_RAID_BOSS_EMOTE` | Encounter emote or mechanic warning from a boss or script, not a player's `/rw`. | Not displayed |
| Boss whisper | `CHAT_MSG_RAID_BOSS_WHISPER` | Encounter instruction or warning directed to a particular player. | Not displayed |
| Neutral battleground announcement | `CHAT_MSG_BG_SYSTEM_NEUTRAL` | Match announcement without a faction attribution, such as a start or objective update. | Not displayed |
| Alliance battleground announcement | `CHAT_MSG_BG_SYSTEM_ALLIANCE` | Match announcement attributed to the Alliance, such as an objective capture. | Not displayed |
| Horde battleground announcement | `CHAT_MSG_BG_SYSTEM_HORDE` | Match announcement attributed to the Horde, such as an objective capture. | Not displayed |
| Ping | `CHAT_MSG_PING` | Group coordination ping; the stock marker, sound, and related feedback aren't a text channel. | Not displayed |
| Target icons | `CHAT_MSG_TARGETICONS` | Target-marker-related chat output where emitted; not a channel for icon markup typed into ordinary messages. | Not displayed |

## System, social, loot, and progression output

StackChat's System Messages window is an explicit event list, not a catch-all. The same subject can arrive on different events: for example, a plain `CHAT_MSG_SYSTEM` line is routed, but a dedicated guild achievement or guild MOTD event is not.

| Message type | WoW event | Description | StackChat window |
| --- | --- | --- | --- |
| System | `CHAT_MSG_SYSTEM` | General Blizzard-generated text such as command results, rolls, and other notices when emitted on this event. | System Messages |
| Battle.net system | `CHAT_MSG_BN` | General Battle.net service or social notices, separate from private messages. | System Messages |
| Battle.net alert | `CHAT_MSG_BN_INLINE_TOAST_ALERT` | Inline social alert, for example friend presence or friend-invite feedback. | System Messages |
| Battle.net broadcast | `CHAT_MSG_BN_INLINE_TOAST_BROADCAST` | Inline notice for a friend's Battle.net broadcast/status message. | System Messages |
| Own Battle.net broadcast | `CHAT_MSG_BN_INLINE_TOAST_BROADCAST_INFORM` | Confirmation that the player's own Battle.net broadcast/status was sent. | System Messages |
| Battle.net conversation notice | `CHAT_MSG_BN_INLINE_TOAST_CONVERSATION` | Conversation-related inline notice where emitted, not a normal whisper. | System Messages |
| Guild message of the day | `GUILD_MOTD` | Guild's welcome or announcement text. Stock Guild chat subscribes to this separately. | Not displayed |
| Achievement | `CHAT_MSG_ACHIEVEMENT` | Notice that a player earned an achievement. | Not displayed |
| Guild achievement | `CHAT_MSG_GUILD_ACHIEVEMENT` | Achievement announcement to guild members. | Not displayed |
| Guild item looted | `CHAT_MSG_GUILD_ITEM_LOOTED` | Guild announcement about a member obtaining an item, separate from normal loot output. | Not displayed |
| Item loot | `CHAT_MSG_LOOT` | Item acquisition and other loot-related lines delivered on the loot feed. | Loot |
| Money | `CHAT_MSG_MONEY` | Coin and money-related lines emitted on the money feed. | Loot |
| Currency | `CHAT_MSG_CURRENCY` | Currency gains or changes emitted on the currency feed. | Loot |
| Collected appearance | `CHAT_MSG_COLLECTED_APPEARANCE` | Notice that a transmog appearance was added to the collection. | Not displayed |
| Skill | `CHAT_MSG_SKILL` | Skill learned or skill increased feedback. | Not displayed |
| Trade skills | `CHAT_MSG_TRADESKILLS` | Profession-related chat output; not the public Trade channel. | Not displayed |
| Opening | `CHAT_MSG_OPENING` | Opening or unlocking feedback where emitted by the client. | Not displayed |
| Pet info | `CHAT_MSG_PET_INFO` | Pet-related informational output, separate from the pet battle log. | Not displayed |
| Miscellaneous combat info | `CHAT_MSG_COMBAT_MISC_INFO` | Miscellaneous combat-related chat feedback, not the raw combat log. | Not displayed |
| Experience gain | `CHAT_MSG_COMBAT_XP_GAIN` | Experience awards reported in chat. | Not displayed |
| Honor gain | `CHAT_MSG_COMBAT_HONOR_GAIN` | PvP honor awards reported in chat. | Not displayed |
| Reputation change | `CHAT_MSG_COMBAT_FACTION_CHANGE` | Reputation raised or lowered with a faction. | Not displayed |
| Pet battle combat log | `CHAT_MSG_PET_BATTLE_COMBAT_LOG` | Turn-by-turn pet battle actions and results. | Not displayed |
| Pet battle info | `CHAT_MSG_PET_BATTLE_INFO` | Pet battle notices distinct from the turn-by-turn log. | Not displayed |

## Other chat-adjacent surfaces

| Surface | WoW event or mechanism | Description | StackChat window |
| --- | --- | --- | --- |
| Addon messages | `CHAT_MSG_ADDON`, `CHAT_MSG_ADDON_LOGGED`, `BN_CHAT_MSG_ADDON` | Structured addon-to-addon traffic. It may use group, guild, or whisper distribution, but is not ordinary player chat. | Not displayed (not intended as chat text) |
| Combat Log | `COMBAT_LOG_EVENT`, `COMBAT_LOG_EVENT_UNFILTERED` | Separate stock log of combat actions such as damage, healing, and aura changes. The `CHAT_MSG_COMBAT_*` notices above are different. | Not displayed |
| Game Master chat | Blizzard support UI | Dedicated conversation with Blizzard support when available; not a normal character whisper channel. | Not displayed |

## References

- [WoW: Forever generated `C_ChatInfo` event reference](https://github.com/Atraeau/WoW-Addons/blob/main/docs/api/Guild-Social-Chat/C_ChatInfo.md#events) — baseline for event names.
- [Forever stock chat types and event groups](https://github.com/Ketho/wow-ui-source-forever/blob/forever/Interface/AddOns/Blizzard_ChatFrameBase/Shared/ChatTypeInfoConstants.lua) and [stock chat handler](https://github.com/Ketho/wow-ui-source-forever/blob/forever/Interface/AddOns/Blizzard_ChatFrameBase/Mainline/ChatFrameOverrides.lua) — stock routing and special cases.
- [Warcraft Wiki: Chat](https://warcraft.wiki.gg/wiki/Chat), [Newcomer Chat](https://warcraft.wiki.gg/wiki/Newcomer_Chat), and [Classic Hardcore death announcements](https://warcraft.wiki.gg/wiki/Patch_1.15.2_(undocumented_changes)) — channel descriptions and flavor differences.
- [Blizzard's 9.2.7 update notes](https://news.blizzard.com/en-gb/article/23833174/shadowlands-9-2-7-update-notesnow-live) — regular Trade versus Trade (Services).
- [Prat 3.0: ChannelNames](https://github.com/sylvanaar/prat-3-0/blob/master/modules/ChannelNames.lua) and [Filtering](https://github.com/sylvanaar/prat-3-0/blob/master/modules/Filtering.lua) — cross-checks for slot labels, local messages, and channel notices; Prat's supported clients and routes aren't the StackChat baseline.
