local addonName, addon = ...

local MIN_FONT_SIZE, MAX_FONT_SIZE = 8, 32
local HISTORY_LIMIT = 120
local DEFAULT_SCROLLBACK_LIMIT = 50
addon.MAX_SCROLLBACK_LIMIT = 500
local WHISPER_IDLE_SECONDS, EMPTY_WHISPER_SECONDS = 60 * 60, 3 * 60
local FADE_IN_SECONDS, FADE_OUT_SECONDS = 0.3, 2
local NEW_MESSAGE_MODES = { notification = true, window = true, none = true }
-- Hidden is a placement in Shared; minimizing a window leaves its placement alone.
local CHAT_STATES = { docked = true, floating = true, hidden = true }
-- Translate saved ordering keys from before Shared rows were renamed.
local LEGACY_SHARED_ROWS = {
    minimizedTools = "sharedTools", minimizedInput = "sharedInput", minimizedHeader = "sharedHeader",
}

local MIN_WIDTH, MIN_HEIGHT = 180, 90
local DEFAULT_HEIGHT = 160
local CHAT_TOP_PADDING, CHAT_SIDE_PADDING = 7, 7
local CHAT_BACKGROUND_ALPHA = 0.20
local BUTTON_GAP = 3
local BUTTON_ANCHORS = {
    -- Button point, window point, and vertical direction.
    ABOVELEFT = { "BOTTOMLEFT", "TOPLEFT", 1 },
    ABOVERIGHT = { "BOTTOMRIGHT", "TOPRIGHT", 1 },
    BELOWLEFT = { "TOPLEFT", "BOTTOMLEFT", -1 },
    BELOWRIGHT = { "TOPRIGHT", "BOTTOMRIGHT", -1 },
}

local function generalChannelID()
    return C_ChatInfo.GetGeneralChannelID and C_ChatInfo.GetGeneralChannelID() or 1
end

local function generalChannelTarget()
    return C_ChatInfo.GetGeneralChannelLocalID and C_ChatInfo.GetGeneralChannelLocalID()
end

-- Sending from the Trade window still targets regular Trade, using its current numbered slot.
local function tradeChannelTarget()
    local shortcut = C_ChatInfo.GetChannelShortcutForChannelID
    if shortcut and GetChannelName then
        local name = shortcut(addon.TRADE_CHANNEL_ID)
        if name and name ~= "" then return GetChannelName(name) end
    end
end

local function defenseChannelTarget()
    return addon.GetJoinedChannelSlot(addon.LOCAL_DEFENSE_CHANNEL_ID)
end

local WHISPER_EVENTS = {
    CHAT_MSG_WHISPER = "WHISPER", CHAT_MSG_WHISPER_INFORM = "WHISPER_INFORM",
    CHAT_MSG_BN_WHISPER = "BN_WHISPER", CHAT_MSG_BN_WHISPER_INFORM = "BN_WHISPER_INFORM",
}
local WHISPER_FILTERS = {
    { "incomingWhispers", "Show incoming character whispers", true, "WHISPER" },
    { "outgoingWhispers", "Show outgoing character whispers", true, "WHISPER_INFORM" },
    { "incomingBattleNetWhispers", "Show incoming Battle.net whispers", true, "BN_WHISPER" },
    { "outgoingBattleNetWhispers", "Show outgoing Battle.net whispers", true, "BN_WHISPER_INFORM" },
    { "awayReplies", "Show away replies", true, "AFK" },
    { "busyReplies", "Show do-not-disturb replies", true, "DND" },
    { "ignoredNotices", "Show ignored-recipient notices", true, "IGNORED" },
    { "offlineNotices", "Show offline Battle.net recipient notices", true, "BN_WHISPER_PLAYER_OFFLINE" },
}

local function hasMessageText(text)
    return (issecretvalue and issecretvalue(text)) or (type(text) == "string" and text ~= "")
end

local function whisperRecipient(event, sender, accountID)
    local name
    if not (issecretvalue and issecretvalue(sender)) and type(sender) == "string" and sender ~= "" then
        name = sender
    end
    local battleNet = event == "CHAT_MSG_BN_WHISPER" or event == "CHAT_MSG_BN_WHISPER_INFORM"
    if not battleNet then return name, false, name end
    if not (issecretvalue and issecretvalue(accountID)) and type(accountID) == "number"
        and accountID > 0 and accountID < math.huge then
        return accountID, true, name
    end
    return nil, true, name
end

local function publicString(value)
    return not (issecretvalue and issecretvalue(value)) and type(value) == "string" and value ~= "" and value or nil
end

local function playerClass(guid)
    guid = publicString(guid)
    if GetPlayerInfoByGUID and guid and guid:match("^Player%-") then
        local _, class = GetPlayerInfoByGUID(guid)
        return publicString(class)
    end
end

local function characterGUID()
    return UnitGUID and publicString(UnitGUID("player"))
end

local function characterScrollbackKey(chatKey)
    local character = characterGUID()
    if character and chatKey then return character .. "/" .. chatKey end
end

local function guildScrollbackKey()
    if not (C_Club and C_Club.GetGuildClubId) then return end
    -- At login the club service may not be ready yet; retry when its data arrives.
    local ok, id = pcall(C_Club.GetGuildClubId)
    if not ok or (issecretvalue and issecretvalue(id)) then return end
    if type(id) == "number" and id > 0 and id < math.huge then return ("%.0f"):format(id) end
    return publicString(id)
end

local function battleNetContactKey(info)
    if (issecretvalue and issecretvalue(info)) or type(info) ~= "table" then return end
    local tag = publicString(info.battleTag)
    if tag then return "bn:" .. tag:lower() end
end

local function battleNetScrollbackKey(accountID)
    if not (C_BattleNet and C_BattleNet.GetAccountInfoByID) then return end
    local ok, info = pcall(C_BattleNet.GetAccountInfoByID, accountID)
    if ok then return battleNetContactKey(info) end
end

local function findBattleNetRecipient(key)
    if not (key and BNGetNumFriends and C_BattleNet and C_BattleNet.GetFriendAccountInfo) then return end
    for index = 1, BNGetNumFriends() do
        local ok, info = pcall(C_BattleNet.GetFriendAccountInfo, index)
        if ok and battleNetContactKey(info) == key then
            return whisperRecipient("CHAT_MSG_BN_WHISPER", nil, info.bnetAccountID)
        end
    end
end

local function sendWhisper(text, target, battleNet)
    if not target then
        return false, "StackChat: No whisper recipient. Use /w Name message or /r message."
    elseif battleNet then
        return addon.SendBattleNetWhisper(target, text)
    end
    return C_ChatInfo.SendChatMessage(text, "WHISPER", nil, target)
end

local function playerKey(target)
    if not target then return end
    local realm = GetNormalizedRealmName and GetNormalizedRealmName()
    if realm and realm ~= "" and not target:find("-", 1, true) then target = target .. "-" .. realm end
    return "player:" .. target:lower()
end

local function noticeContactKey(sender, accountID, battleNet)
    local name = publicString(sender)
    if not battleNet then return playerKey(name) end
    if (not issecretvalue or not issecretvalue(accountID)) and type(accountID) == "number" and accountID > 0
        and accountID < math.huge then
        local key = battleNetScrollbackKey(accountID)
        if key then return key end
    end
    if not name then return end
    if name:match("^[^#]+#%d+$") then return "bn:" .. name:lower() end
    if not (BNGetNumFriends and C_BattleNet and C_BattleNet.GetFriendAccountInfo) then return end
    local match
    for index = 1, BNGetNumFriends() do
        local ok, info = pcall(C_BattleNet.GetFriendAccountInfo, index)
        if ok and (not issecretvalue or not issecretvalue(info)) and type(info) == "table" then
            local accountName = publicString(info.accountName)
            if accountName and accountName:lower() == name:lower() then
                if match then return end -- Real names need not be unique.
                match = battleNetContactKey(info)
                if not match then return end
            end
        end
    end
    return match
end

local function createWhisperChannel()
    local target, battleNet, lastIncomingSender
    local seen = {}
    return {
        key = "whisperChat", settingsKey = "whisperSettings", title = "Whispers", sendType = "WHISPER",
        persistByDefault = true,
        -- Keep the prefix when typing a recipient; a bare /w selects reply mode.
        commands = {
            ["/w"] = "", ["/w "] = "/w ",
            ["/r"] = function()
                if lastIncomingSender then return "/w " .. lastIncomingSender .. " " end
                return nil, "StackChat: No incoming whisper to reply to. Use /w Name message."
            end,
        },
        events = WHISPER_EVENTS,
        filters = WHISPER_FILTERS,
        knowsContact = function(key) return key and seen[key] end,
        onMessage = function(event, sender, bnetAccountID)
            local name
            target, battleNet, name = whisperRecipient(event, sender, bnetAccountID)
            local key = noticeContactKey(sender, bnetAccountID, battleNet)
            if target and key then seen[key] = true end
            -- Outgoing whispers change the conversation target, not who last whispered us.
            if event == "CHAT_MSG_WHISPER" or event == "CHAT_MSG_BN_WHISPER" then
                lastIncomingSender = target and name
            end
        end,
        sendMessage = function(text) return sendWhisper(text, target, battleNet) end,
    }
end

local GUILD_EVENTS = { "PLAYER_GUILD_UPDATE", "GUILD_ROSTER_UPDATE", "INITIAL_CLUBS_LOADED", "CLUB_ADDED", "CLUB_REMOVED" }
local GROUP_EVENTS = { "GROUP_ROSTER_UPDATE", "GROUP_JOINED", "GROUP_LEFT" }
local MESSAGE_PREFIXES = { RAID_LEADER = "[Leader] ", INSTANCE_CHAT_LEADER = "[Leader] ", RAID_WARNING = "[Raid Warning] ",
    RAID_BOSS_WHISPER = "[Personal] ", GUILD_DISCORD = "[Discord] ", GUILD_MOTD = "Guild message of the day: " }
local function inHomeRaid()
    return IsInRaid and IsInRaid(LE_PARTY_CATEGORY_HOME)
end
local function inInstanceGroup()
    return LE_PARTY_CATEGORY_INSTANCE ~= nil and IsInGroup(LE_PARTY_CATEGORY_INSTANCE)
end
local function inBattleground()
    if not IsInInstance then return false end
    local _, kind = IsInInstance()
    return kind == "pvp"
end
local function canUseOfficerChat()
    return IsInGuild() and C_GuildInfo and C_GuildInfo.IsGuildOfficer and C_GuildInfo.IsGuildOfficer() == true
end

local CHANNELS = {
    {
        key = "localChat", settingsKey = "settings", title = "Local", sendType = "SAY",
        events = {
            CHAT_MSG_SAY = "SAY", CHAT_MSG_YELL = "YELL",
            CHAT_MSG_EMOTE = "EMOTE", CHAT_MSG_TEXT_EMOTE = "TEXT_EMOTE",
            CHAT_MSG_MONSTER_SAY = "MONSTER_SAY", CHAT_MSG_MONSTER_YELL = "MONSTER_YELL",
            CHAT_MSG_MONSTER_EMOTE = "MONSTER_EMOTE", CHAT_MSG_MONSTER_WHISPER = "MONSTER_WHISPER",
            CHAT_MSG_MONSTER_PARTY = "MONSTER_PARTY",
        },
        filters = {
            { "say", "Show Say", true, "SAY" }, { "yell", "Show Yell", true, "YELL" },
            { "customEmotes", "Show custom emotes", true, "EMOTE" },
            { "builtInEmotes", "Show built-in text emotes", true, "TEXT_EMOTE" },
            { "npcSay", "Show NPC speech", true, "MONSTER_SAY", "npcDialogue" },
            { "npcYell", "Show NPC yells", true, "MONSTER_YELL", "npcDialogue" },
            { "npcEmotes", "Show NPC emotes", true, "MONSTER_EMOTE", "npcDialogue" },
            { "npcWhispers", "Show NPC whispers", true, "MONSTER_WHISPER", "npcDialogue" },
            { "npcParty", "Show NPC party dialogue", true, "MONSTER_PARTY", "npcDialogue" },
        },
        commands = { ["/say"] = "/say ", ["/yell"] = "/yell " },
    },
    {
        key = "guildChat", settingsKey = "guildSettings", title = "Guild", sendType = "GUILD",
        persistByDefault = true, guildHistory = true,
        isAvailable = IsInGuild,
        membershipEvents = { "PLAYER_GUILD_UPDATE", "GUILD_ROSTER_UPDATE", "INITIAL_CLUBS_LOADED", "CLUB_ADDED", "CLUB_REMOVED" },
        events = { CHAT_MSG_GUILD = "GUILD", CHAT_MSG_GUILD_DISCORD = "GUILD_DISCORD", GUILD_MOTD = "GUILD_MOTD",
            CHAT_MSG_GUILD_ACHIEVEMENT = "GUILD_ACHIEVEMENT", CHAT_MSG_GUILD_ITEM_LOOTED = "GUILD_ITEM_LOOTED" },
        filters = {
            { "guild", "Show guild chat", true, "GUILD" }, { "guildDiscord", "Show linked Discord messages", false, "GUILD_DISCORD" },
            { "guildMOTD", "Show guild message of the day", true, "GUILD_MOTD" },
            { "guildAchievements", "Show guild achievements", false, "GUILD_ACHIEVEMENT" },
            { "guildLoot", "Show guild loot announcements", false, "GUILD_ITEM_LOOTED" },
        },
        commands = { ["/g"] = "" },
    },
    {
        key = "partyChat", settingsKey = "partySettings", title = "Party", sendType = "PARTY",
        persistByDefault = true,
        isAvailable = function() return IsInGroup(LE_PARTY_CATEGORY_HOME) end,
        membershipEvents = { "GROUP_ROSTER_UPDATE", "GROUP_JOINED", "GROUP_LEFT" },
        events = { CHAT_MSG_PARTY = "PARTY", CHAT_MSG_PARTY_LEADER = "PARTY_LEADER" },
        filters = { { "party", "Show party chat", true, "PARTY" }, { "partyLeader", "Show party leader messages", true, "PARTY_LEADER" } },
        commands = { ["/p"] = "", ["/party"] = "" },
    },
    {
        key = "raidChat", settingsKey = "raidSettings", title = "Raid", sendType = "RAID",
        isAvailable = inHomeRaid, membershipEvents = GROUP_EVENTS,
        events = { CHAT_MSG_RAID = "RAID", CHAT_MSG_RAID_LEADER = "RAID_LEADER", CHAT_MSG_RAID_WARNING = "RAID_WARNING" },
        filters = { { "raid", "Show raid chat", true, "RAID" }, { "raidLeader", "Show raid leader messages", true, "RAID_LEADER" },
            { "raidWarnings", "Show raid warnings", true, "RAID_WARNING" } },
        commands = { ["/ra"] = "", ["/raid"] = "" },
    },
    {
        key = "instanceChat", settingsKey = "instanceSettings", title = "Instance", sendType = "INSTANCE_CHAT",
        isAvailable = inInstanceGroup, membershipEvents = GROUP_EVENTS,
        events = { CHAT_MSG_INSTANCE_CHAT = "INSTANCE_CHAT", CHAT_MSG_INSTANCE_CHAT_LEADER = "INSTANCE_CHAT_LEADER" },
        filters = { { "instance", "Show instance chat", true, "INSTANCE_CHAT" },
            { "instanceLeader", "Show instance leader messages", true, "INSTANCE_CHAT_LEADER" } },
        commands = { ["/i"] = "", ["/instance"] = "" },
    },
    {
        key = "officerChat", settingsKey = "officerSettings", title = "Officer", sendType = "OFFICER",
        -- Scope the live buffer to this guild, but never persist it or merge it into Guild.
        sessionOnly = true, clearOnLeave = true, guildHistory = true,
        sendMessage = function(text)
            if not canUseOfficerChat() then return false, "StackChat: Officer chat is not available." end
            return C_ChatInfo.SendChatMessage(text, "OFFICER")
        end,
        isAvailable = canUseOfficerChat, membershipEvents = GUILD_EVENTS,
        events = { CHAT_MSG_OFFICER = "OFFICER" }, commands = { ["/o"] = "", ["/officer"] = "" },
    },
    {
        key = "systemChat", settingsKey = "systemSettings", title = "System Messages",
        events = {
            CHAT_MSG_SYSTEM = "SYSTEM", CHAT_MSG_BN = "BN",
            AUCTION_HOUSE_SHOW_NOTIFICATION = "SYSTEM", AUCTION_HOUSE_SHOW_FORMATTED_NOTIFICATION = "SYSTEM",
            AUCTION_HOUSE_AUCTION_CREATED = "SYSTEM", AUCTION_HOUSE_SHOW_COMMODITY_WON_NOTIFICATION = "SYSTEM",
            CHAT_MSG_BN_INLINE_TOAST_ALERT = "BN_INLINE_TOAST_ALERT",
            CHAT_MSG_BN_INLINE_TOAST_BROADCAST = "BN_INLINE_TOAST_BROADCAST",
            CHAT_MSG_BN_INLINE_TOAST_BROADCAST_INFORM = "BN_INLINE_TOAST_BROADCAST_INFORM",
            CHAT_MSG_BN_INLINE_TOAST_CONVERSATION = "BN_INLINE_TOAST_CONVERSATION",
        },
        filters = addon.WithChannelNoticeFilters({
            { "system", "Show system messages", true, "SYSTEM" },
            { "battleNetSystem", "Show Battle.net system messages", true, "BN" },
            { "battleNetSocial", "Show Battle.net social alerts", true, "BN_INLINE_TOAST_ALERT" },
            { "battleNetBroadcasts", "Show Battle.net broadcasts", false, "BN_INLINE_TOAST_BROADCAST" },
            { "ownBattleNetBroadcasts", "Show your Battle.net broadcast confirmations", false, "BN_INLINE_TOAST_BROADCAST_INFORM", "battleNetBroadcasts" },
            { "battleNetConversations", "Show Battle.net conversation notices", true, "BN_INLINE_TOAST_CONVERSATION" },
            { "ignoredNotices", "Show ignored-recipient notices", true, "IGNORED" },
            { "offlineNotices", "Show offline Battle.net recipient notices", true, "BN_WHISPER_PLAYER_OFFLINE" },
        }, "fallback"),
        defaultHidden = true,
    },
    {
        key = "lootChat", settingsKey = "lootSettings", title = "Loot", persistByDefault = true,
        events = { CHAT_MSG_LOOT = "LOOT", CHAT_MSG_MONEY = "MONEY", CHAT_MSG_CURRENCY = "CURRENCY" },
        filters = { { "loot", "Show item loot", true, "LOOT" }, { "money", "Show money", true, "MONEY" },
            { "currency", "Show currency", true, "CURRENCY" } },
        defaultHidden = true,
        preformatted = true,
    },
    {
        key = "generalChat", settingsKey = "generalSettings", title = "General", sendType = "CHANNEL",
        defaultHidden = true,
        events = { CHAT_MSG_CHANNEL = "CHANNEL" }, channelID = generalChannelID, getTarget = generalChannelTarget,
        filters = addon.WithChannelNoticeFilters({ { "general", "Show General", true, "CHANNEL" } }),
    },
    {
        key = "tradeChat", settingsKey = "tradeSettings", title = "Trade", sendType = "CHANNEL",
        defaultHidden = true,
        events = { CHAT_MSG_CHANNEL = "CHANNEL" }, getTarget = tradeChannelTarget,
        channelFilter = addon.GetTradeChannelFilter, defaultChannelFilter = "trade",
        filters = addon.WithChannelNoticeFilters({ { "trade", "Show Trade", true }, { "tradeLocal", "Show TradeLocal", true },
            { "services", "Show Services", true } }),
    },
    {
        key = "defenseChat", settingsKey = "defenseSettings", title = "Defense", sendType = "CHANNEL",
        defaultHidden = true,
        events = { CHAT_MSG_CHANNEL = "CHANNEL" }, getTarget = defenseChannelTarget,
        isAvailable = function() return defenseChannelTarget() ~= nil end,
        membershipEvents = { "CHANNEL_UI_UPDATE", "ZONE_CHANGED_NEW_AREA" },
        channelFilter = addon.GetDefenseChannelFilter,
        filters = addon.WithChannelNoticeFilters({ { "localDefense", "Show LocalDefense", true } }),
    },
    {
        key = "encounterChat", settingsKey = "encounterSettings", title = "Encounter", defaultHidden = true,
        defaultNewMessageMode = "none", passive = true, sessionOnly = true,
        events = { CHAT_MSG_RAID_BOSS_EMOTE = "RAID_BOSS_EMOTE", CHAT_MSG_RAID_BOSS_WHISPER = "RAID_BOSS_WHISPER" },
        filters = { { "bossEmotes", "Show boss emotes", true, "RAID_BOSS_EMOTE" },
            { "bossWhispers", "Show boss whispers", true, "RAID_BOSS_WHISPER" } },
    },
    {
        key = "battlegroundChat", settingsKey = "battlegroundSettings", title = "Battleground Updates", defaultHidden = true,
        defaultNewMessageMode = "none", sessionOnly = true, clearOnLeave = true, isAvailable = inBattleground,
        membershipEvents = { "ZONE_CHANGED_NEW_AREA" }, events = { CHAT_MSG_BG_SYSTEM_NEUTRAL = "BG_SYSTEM_NEUTRAL",
            CHAT_MSG_BG_SYSTEM_ALLIANCE = "BG_SYSTEM_ALLIANCE", CHAT_MSG_BG_SYSTEM_HORDE = "BG_SYSTEM_HORDE" },
        filters = { { "neutralUpdates", "Show neutral updates", true, "BG_SYSTEM_NEUTRAL" },
            { "allianceUpdates", "Show Alliance updates", true, "BG_SYSTEM_ALLIANCE" },
            { "hordeUpdates", "Show Horde updates", true, "BG_SYSTEM_HORDE" } },
    },
    {
        key = "progressionChat", settingsKey = "progressionSettings", title = "Progression", defaultHidden = true,
        defaultNewMessageMode = "none", preformatted = true,
        events = { CHAT_MSG_ACHIEVEMENT = "ACHIEVEMENT", CHAT_MSG_COLLECTED_APPEARANCE = "COLLECTED_APPEARANCE",
            CHAT_MSG_SKILL = "SKILL", CHAT_MSG_TRADESKILLS = "TRADESKILLS", CHAT_MSG_COMBAT_XP_GAIN = "COMBAT_XP_GAIN",
            CHAT_MSG_COMBAT_HONOR_GAIN = "COMBAT_HONOR_GAIN", CHAT_MSG_COMBAT_FACTION_CHANGE = "COMBAT_FACTION_CHANGE" },
        filters = {
            { "achievements", "Show achievements", true, "ACHIEVEMENT" },
            { "collections", "Show collected appearances", true, "COLLECTED_APPEARANCE" },
            { "skills", "Show skill changes", true, "SKILL", "professions" },
            { "tradeskills", "Show profession messages", true, "TRADESKILLS", "professions" },
            { "experience", "Show experience gains", true, "COMBAT_XP_GAIN" },
            { "honor", "Show honor gains", true, "COMBAT_HONOR_GAIN" },
            { "reputation", "Show reputation changes", true, "COMBAT_FACTION_CHANGE" },
            { "experiencePreviews", "Preview experience gains while minimized or hidden" },
        },
    },
}

-- Each checkbox declares which saved/live message type it controls. Numbered feeds can also supply a source key.
local function messageFilter(filters, options)
    local byType = {}
    for _, filter in ipairs(filters or {}) do
        if filter[4] then byType[filter[4]] = filter[1] end
    end
    return function(chatType, feed, routine)
        local key = byType[chatType]
        return (not key or options[key] == true) and (not feed or options[feed] == true)
            and (not routine or options.channelNotices == true)
    end
end

local function finiteNumber(value, fallback)
    if type(value) == "number" and value > -math.huge and value < math.huge then
        return value
    end
    return fallback
end

local updatedChatColors = {}
local function chatColor(chatType)
    if not chatType then return end
    -- ChatTypeInfo starts with white placeholders until Blizzard loads chat settings.
    return updatedChatColors[chatType]
        or (C_ChatInfo.GetColorForChatType and C_ChatInfo.GetColorForChatType(chatType))
        or ChatTypeInfo[chatType]
end

local function newSessionID()
    local alphabet = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789"
    local letters = {}
    -- Mix in the clocks in case the Lua random stream starts from the same seed on a fresh client.
    local salt = time() + math.floor(GetTime() * 1000)
    for i = 1, 6 do
        local index = (math.random(0, #alphabet - 1) + salt) % #alphabet + 1
        letters[i] = alphabet:sub(index, index)
        salt = math.floor(salt / #alphabet)
    end
    return table.concat(letters)
end

local monthLengths = { 31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31 }
local function longDate(day)
    -- Dates are stored as YYMMDD for the years 2000 to 2099.
    if not finiteNumber(day) or day < 0 or day >= 1000000 or day % 1 ~= 0 then return end
    local year = 2000 + math.floor(day / 10000)
    local month, monthDay = math.floor(day / 100) % 100, day % 100
    local lastDay = monthLengths[month]
    if month == 2 and year % 4 == 0 then lastDay = 29 end
    if not lastDay or monthDay < 1 or monthDay > lastDay then return end

    local locale = GetLocale and GetLocale() or "enUS"
    if locale == "zhCN" or locale == "zhTW" or locale == "jaJP" then
        return ("%d年%d月%d日"):format(year, month, monthDay)
    elseif locale == "koKR" then
        return ("%d년 %d월 %d일"):format(year, month, monthDay)
    end
    local monthName = locale ~= "enUS" and CALENDAR_FULLDATE_MONTH_NAMES and CALENDAR_FULLDATE_MONTH_NAMES[month]
        or date("%b", time({ year = year, month = month, day = monthDay, hour = 12 }))
    if locale == "enUS" then return ("%s %d %d"):format(monthName, monthDay, year) end
    return ("%d %s %d"):format(monthDay, monthName, year)
end

local function historySeparator(previous, entry)
    if not previous or previous.session == entry.session then return end
    local label = previous.date ~= entry.date and longDate(entry.date)
    return label and "--- " .. label or "---"
end

local function createScrollback(saved, global)
    local session = newSessionID()
    local policies, batches, clear = {}, {}, {}
    local trim
    local lastWrite, scheduled

    local empty = {}
    local function recentMessages(old, pending, limit)
        old, pending = old or empty, pending or empty
        local kept, first = {}, #old + #pending - limit + 1
        for i = math.max(1, first), #old do kept[#kept + 1] = old[i] end
        for i = math.max(1, first - #old), #pending do kept[#kept + 1] = pending[i] end
        return kept
    end

    local function flush()
        lastWrite = GetTime()
        for scope in pairs(clear) do saved[scope] = nil end
        local limit = global.scrollbackLimit
        if trim then
            for _, bucket in pairs(saved) do
                if type(bucket) == "table" and type(bucket.chats) == "table" and bucket.limit ~= limit then
                    for key, entries in pairs(bucket.chats) do
                        bucket.chats[key] = recentMessages(entries, nil, limit)
                    end
                    bucket.limit = limit
                end
            end
        end
        for scope, chats in pairs(batches) do
            local bucket = saved[scope] or { limit = limit, chats = {} }
            saved[scope] = bucket
            for key, pending in pairs(chats) do
                bucket.chats[key] = recentMessages(bucket.chats[key], pending, limit)
            end
        end
        batches, trim, clear = {}, nil, {}
    end

    local function schedule()
        if scheduled then return end
        local delay = lastWrite and lastWrite + 1 - GetTime() or 0
        if delay <= 0 then
            flush()
        else
            scheduled = true
            C_Timer.After(delay, function()
                scheduled = false
                schedule()
            end)
        end
    end

    return {
        configure = function(scope, options)
            policies[scope] = options
            if not options.saveScrollback then
                batches[scope] = nil
                if saved[scope] then clear[scope] = true; schedule() end
            end
        end,
        refreshLimit = function()
            for _, bucket in pairs(saved) do
                if type(bucket) == "table" and type(bucket.chats) == "table" and bucket.limit ~= global.scrollbackLimit then
                    trim = true
                    schedule()
                    return
                end
            end
        end,
        tag = function(entry)
            entry.session, entry.date = session, tonumber(date("%y%m%d"))
        end,
        record = function(scope, key, entry)
            local options = policies[scope]
            if not key or not options.saveScrollback or not publicString(entry.text)
                or (issecretvalue and issecretvalue(entry.sender)) then return end
            local chats = batches[scope] or {}
            local pending = chats[key] or {}
            batches[scope], chats[key] = chats, pending
            local limit = global.scrollbackLimit
            while #pending >= limit do table.remove(pending, 1) end
            -- Don't persist session-specific line IDs, player GUIDs or Battle.net account IDs.
            local copy = { text = entry.text, sender = publicString(entry.sender), chatType = entry.chatType,
                senderClass = entry.senderClass, colorType = entry.colorType, channelFilter = entry.channelFilter,
                session = entry.session, date = entry.date }
            pending[#pending + 1] = copy
            schedule()
            return copy
        end,
        remove = function(scope, key)
            local bucket, pending = saved[scope], batches[scope]
            if bucket then bucket.chats[key] = nil end
            if pending then pending[key] = nil end
        end,
        read = function(scope, key)
            local options, bucket = policies[scope], saved[scope]
            if not options.saveScrollback then return end
            local entries = not clear[scope] and bucket and bucket.chats[key]
            local pending = batches[scope] and batches[scope][key]
            if entries or pending then return recentMessages(entries, pending, global.scrollbackLimit) end
        end,
    }
end

local function createChatWindow(channel, layout, options, global, stack, shared, scrollback)
    local stackRow = { key = channel.key, minHeight = MIN_HEIGHT, whisperLayout = channel.transient and layout }
    local stopEffects, setChatState, renderToast, grip, messages, updateIdleTimer
    -- Older layouts used "minimized" (or a boolean) for chats in Shared.
    local state = layout.state
    if state == "minimized" then state = "hidden" end
    if not CHAT_STATES[state] then
        local hidden = layout.minimized
        if type(hidden) ~= "boolean" then hidden = channel.defaultHidden end
        state = hidden and "hidden" or "docked"
    end
    layout.state, layout.minimized = state, nil
    layout.stackAfter = LEGACY_SHARED_ROWS[layout.stackAfter] or layout.stackAfter
    layout.shown = nil -- Older versions saved whether the history was open.
    stackRow.group = function() return state == "docked" and 2 or 0 end
    local available = not channel.isAvailable or not not channel.isAvailable()
    local manuallyOpen = false
    local unread, adjusting = false, false
    local floating, floatingAdjusting, floatingDragOwner, buttonDragged
    local layoutFrame = CreateFrame("Frame", nil, UIParent)
    -- The stack row and pop-out provide geometry only. The live widgets stay
    -- under one visible host instead of being moved out of an inactive pop-out.
    local chatHost = CreateFrame("Frame", nil, UIParent)
    local dockedStrata = chatHost:GetFrameStrata()
    chatHost:SetAllPoints(layoutFrame)
    chatHost:Hide()

    local window = CreateFrame("Frame", nil, chatHost)
    window:SetAllPoints(chatHost)

    local attachedButton = CreateFrame("Button", nil, chatHost)
    attachedButton:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    stackRow.onDragEnd = function(owner)
        if owner == attachedButton then buttonDragged = true end
    end
    local buttonIcon = attachedButton:CreateTexture(nil, "OVERLAY")
    buttonIcon:SetAllPoints()
    local chatIcon = "Interface\\ChatFrame\\UI-ChatWhisperIcon"
    local downIcon = "Interface\\ChatFrame\\ChatFrameExpandArrow"

    local titleHandle = CreateFrame("Frame", nil, attachedButton)
    titleHandle:EnableMouse(true)
    local title = titleHandle:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    title:SetPoint("CENTER")
    title:SetText(channel.title)
    titleHandle:SetSize(title:GetStringWidth(), title:GetStringHeight() + 4)
    local titleGap = 5

    local chatInput, updateInput, destination, unregisterInput = addon.CreateChatInput(chatHost, channel, shared,
        function() return state == "hidden" end, function() return available end)
    local buttonBelow
    local function updateTitleVisibility()
        titleHandle:SetShown(not (buttonBelow and chatInput and chatInput:IsShown()))
        stack:Invalidate()
    end
    if chatInput then
        chatInput:HookScript("OnShow", updateTitleVisibility)
        chatInput:HookScript("OnHide", updateTitleVisibility)
    end
    local toast = CreateFrame("Frame", nil, chatHost)
    addon.EnableChatLinks(toast, function() return stackRow.printSystem end)
    toast:Hide()

    local background = chatHost:CreateTexture(nil, "BACKGROUND")
    background:SetColorTexture(0, 0, 0, 1)
    local function buttonExtent()
        return math.max(attachedButton:GetHeight(), titleHandle:GetHeight()) + BUTTON_GAP
    end
    local function updateBackground()
        local content = window:IsShown() and window or (toast:IsShown() and toast)
        if not content then
            background:SetAlpha(0)
            return
        end
        local extent = buttonExtent()
        background:ClearAllPoints()
        background:SetPoint("TOPLEFT", content, "TOPLEFT", 0, buttonBelow and 0 or extent)
        background:SetPoint("BOTTOMRIGHT", content, "BOTTOMRIGHT", 0, buttonBelow and -extent or 0)
        background:SetAlpha(content:GetAlpha() * CHAT_BACKGROUND_ALPHA)
    end
    local function setPreviewAlpha(frame, alpha)
        frame:SetAlpha(alpha)
        if frame:IsShown() then background:SetAlpha(alpha * CHAT_BACKGROUND_ALPHA) end
    end
    local function placeButton()
        local point, windowPoint, dy = unpack(BUTTON_ANCHORS[global.buttonCorner])
        local y = dy * BUTTON_GAP
        attachedButton:ClearAllPoints()
        local anchor = chatHost
        attachedButton:SetPoint(point, anchor, windowPoint, 0, y)
        toast:ClearAllPoints()
        local toastEdge = dy < 0 and "BOTTOMLEFT" or "TOPLEFT"
        toast:SetPoint(toastEdge, anchor, toastEdge)

        local isRightCorner = windowPoint == "TOPRIGHT" or windowPoint == "BOTTOMRIGHT"
        titleHandle:ClearAllPoints()
        if isRightCorner then
            titleHandle:SetPoint("RIGHT", attachedButton, "LEFT", -titleGap, 0)
        else
            titleHandle:SetPoint("LEFT", attachedButton, "RIGHT", titleGap, 0)
        end

        buttonBelow = dy < 0
        if chatInput then
            -- The template's border extends past the edit box itself.
            local inset = 6
            chatInput:ClearAllPoints()
            if buttonBelow then
                local buttonHeight = attachedButton:GetHeight()
                local centerOffset = math.min(0, (buttonHeight - chatInput:GetHeight()) / 2)
                local rowY = y - buttonHeight / 2 + centerOffset
                if isRightCorner then
                    chatInput:SetPoint("LEFT", anchor, "BOTTOMLEFT", inset, rowY)
                    chatInput:SetPoint("RIGHT", attachedButton, "LEFT", -titleGap - inset, centerOffset)
                else
                    chatInput:SetPoint("LEFT", attachedButton, "RIGHT", titleGap + inset, centerOffset)
                    chatInput:SetPoint("RIGHT", anchor, "BOTTOMRIGHT", -inset, rowY)
                end
            else
                chatInput:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", inset, -BUTTON_GAP)
                chatInput:SetPoint("TOPRIGHT", anchor, "BOTTOMRIGHT", -inset, -BUTTON_GAP)
            end
        end
        attachedButton:SetShown(state ~= "hidden")
        updateTitleVisibility()
        updateBackground()
    end
    local function saveFloatingBounds()
        local left, top = floating:GetLeft(), floating:GetTop()
        if not left or not top then return end
        layout.floating = {
            x = left - (UIParent:GetLeft() or 0), y = top - UIParent:GetTop(),
            width = floating:GetWidth(), height = floating:GetHeight(), adjusting = floatingAdjusting,
        }
    end

    local function stopFloatingDrag()
        if not floatingDragOwner then return end
        floatingDragOwner = nil
        floating:StopMovingOrSizing()
        floating:SetScript("OnUpdate", nil)
        saveFloatingBounds()
    end

    local function setFloatingAdjusting(on)
        stopFloatingDrag()
        floatingAdjusting = on
        floating:SetMovable(on)
        floating:SetResizable(on)
        grip:SetShown(on)
        saveFloatingBounds()
    end

    local function startFloatingDrag(owner, sizing)
        if not floatingAdjusting or floatingDragOwner then return end
        floatingDragOwner = owner
        if sizing then floating:StartSizing("BOTTOMRIGHT") else floating:StartMoving() end
        floating:SetScript("OnUpdate", function()
            if not IsMouseButtonDown("LeftButton") then stopFloatingDrag() end
        end)
    end

    local function getFloatingFrame()
        if floating then return floating end
        floating = CreateFrame("Frame", nil, UIParent)
        floating:Hide()
        floating:SetFrameStrata("DIALOG")
        floating:SetClampedToScreen(true)
        floating:SetResizeBounds(MIN_WIDTH, MIN_HEIGHT)

        local saved = type(layout.floating) == "table" and layout.floating or {}
        local x, y = finiteNumber(saved.x), finiteNumber(saved.y)
        local savedWidth, savedHeight = finiteNumber(saved.width), finiteNumber(saved.height)
        local hasSavedBounds = x and y and savedWidth and savedWidth > 0 and savedHeight and savedHeight > 0
        floatingAdjusting = not hasSavedBounds or saved.adjusting == true
        local left, right = stack:GetHorizontalBounds()
        local screenWidth, screenHeight = UIParent:GetWidth(), UIParent:GetHeight()
        local width = math.max(MIN_WIDTH, math.min(screenWidth, savedWidth or right - left))
        local height = math.max(MIN_HEIGHT, math.min(screenHeight, savedHeight or finiteNumber(layout.stackHeight, DEFAULT_HEIGHT)))
        if not x then
            local gap = 12
            local leftSpace, rightSpace = left - gap, screenWidth - right - gap
            local useRight = rightSpace >= width or (leftSpace < width and rightSpace >= leftSpace)
            local space = useRight and rightSpace or leftSpace
            if space >= MIN_WIDTH then width = math.min(width, space) end
            x = useRight and right + gap or left - width - gap
        end
        local top = UIParent:GetTop()
        y = y or ((layoutFrame:GetTop() or top) - top)
        floating:SetSize(width, height)
        floating:SetPoint("TOPLEFT", UIParent, "TOPLEFT", math.max(0, math.min(screenWidth - width, x)),
            math.min(0, math.max(height - screenHeight, y)))
        floating:SetScript("OnSizeChanged", function()
            if toast:IsShown() then renderToast() end
        end)
        return floating
    end

    local function placeChat()
        stopFloatingDrag()
        if not available then
            chatHost:Hide()
            if floating then floating:Hide() end
            return
        end
        local host = state == "floating" and getFloatingFrame() or layoutFrame
        if state == "hidden" then chatHost:Hide() end
        chatHost:ClearAllPoints()
        chatHost:SetAllPoints(host)
        chatHost:SetFrameStrata(host == floating and "DIALOG" or dockedStrata)
        if floating then floating:SetShown(host == floating) end
        buttonIcon:SetTexture(state == "floating" and downIcon or chatIcon)
        buttonIcon:SetRotation(state == "floating" and -math.pi / 2 or 0)
        if host == floating then
            setFloatingAdjusting(floatingAdjusting)
        else
            grip:SetShown(state == "docked" and adjusting)
        end
        placeButton()
        chatHost:SetShown(state ~= "hidden")
    end

    window:EnableMouse(true)
    window:EnableMouseWheel(true)


    messages = CreateFrame("ScrollingMessageFrame", nil, window)
    messages:SetPoint("TOPLEFT", CHAT_SIDE_PADDING, -CHAT_TOP_PADDING)
    messages:SetPoint("BOTTOMRIGHT", -CHAT_SIDE_PADDING, CHAT_TOP_PADDING)
    messages:SetFontObject(ChatFontNormal)
    local historyLines
    local function applyHistoryLimit()
        local storedLines = options.saveScrollback and (2 * global.scrollbackLimit - 1) or 0
        historyLines = math.max(HISTORY_LIMIT, storedLines)
        messages:SetMaxLines(historyLines)
    end
    applyHistoryLimit()
    messages:SetJustifyH("LEFT")
    messages:SetFading(false)
    messages:EnableMouse(true)
    messages:SetPropagateMouseClicks(true) -- Preserve window dragging and its context menu.
    messages:EnableMouseWheel(true)
    local isPlayerLinkHovered = addon.EnableChatLinks(messages, function() return stackRow.printSystem end)

    grip = CreateFrame("Button", nil, window)
    grip:SetSize(16, 16)
    grip:SetPoint("BOTTOMRIGHT")
    grip:SetFrameLevel(messages:GetFrameLevel() + 1)
    local gripTexture = grip:CreateTexture(nil, "OVERLAY")
    gripTexture:SetAllPoints()
    gripTexture:SetTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    grip:Hide()


    local function defaultWindowShown()
        return available and state ~= "hidden" and (manuallyOpen or (state == "docked" and adjusting))
    end

    local function openMenu(owner)
        if not available or state == "hidden" then return end
        MenuUtil.CreateContextMenu(owner, function(_, description)
            if state == "floating" then
                description:CreateButton(floatingAdjusting and "Lock" or "Unlock", function()
                    if state == "floating" then setFloatingAdjusting(not floatingAdjusting) end
                end)
            else
                description:CreateButton(adjusting and "Lock" or "Unlock", function() stack:ToggleAdjust() end)
            end
            description:CreateDivider()
            description:CreateButton("Hide", function() setChatState("hidden") end)
            local undock = state == "docked"
            description:CreateButton(undock and "Undock" or "Dock", function() setChatState(undock and "floating" or "docked") end)
            if channel.listMembers then
                description:CreateDivider()
                description:CreateButton("List members", channel.listMembers)
            end
        end)
    end

    local function stopOwnedDrag(self)
        if floatingDragOwner == self then stopFloatingDrag() end
        stack:EndDrag(self)
    end

    local function onMouseUp(self, button)
        if button == "RightButton" then
            -- Message clicks propagate so the window can still drag and open its layout menu.
            if self ~= window or not isPlayerLinkHovered() then openMenu(self) end
        elseif button == "LeftButton" then
            stopOwnedDrag(self)
        end
    end

    local function onMoveMouseDown(self, button)
        if button ~= "LeftButton" then return end
        if self == attachedButton then buttonDragged = false end
        if state == "floating" then
            if self ~= attachedButton then startFloatingDrag(self, false) end
        elseif state == "docked" and adjusting then
            stack:BeginRowDrag(self, stackRow, false)
        end
    end

    for _, handle in ipairs({ window, attachedButton, titleHandle }) do
        handle:SetScript("OnMouseDown", onMoveMouseDown)
        handle:SetScript("OnHide", stopOwnedDrag)
    end
    window:SetScript("OnMouseUp", onMouseUp)
    titleHandle:SetScript("OnMouseUp", onMouseUp)
    attachedButton:SetScript("OnMouseUp", function(self, button)
        if button == "LeftButton" then stopOwnedDrag(self) end
    end)
    grip:SetScript("OnMouseDown", function(self, button)
        if button ~= "LeftButton" then return end
        if state == "floating" then startFloatingDrag(self, true)
        elseif state == "docked" and adjusting then stack:BeginRowDrag(self, stackRow, true) end
    end)
    grip:SetScript("OnMouseUp", onMouseUp)
    grip:SetScript("OnHide", stopOwnedDrag)

    if not channel.transient then
        for event in pairs(channel.events) do window:RegisterEvent(event) end
    end
    local font, _, flags = ChatFontNormal:GetFont()
    local lineMetrics = window:CreateFontString()
    lineMetrics:Hide()
    local function applyFontSize()
        messages:SetFont(font, global.fontSize, flags)
        lineMetrics:SetFontObject(messages:GetFontObject())
        local iconSize = lineMetrics:GetLineHeight() + CHAT_TOP_PADDING
        attachedButton:SetSize(iconSize, iconSize)
        placeButton()
    end
    applyFontSize()

    local history, previousEntry = {}, nil
    local function hasPlayerSender(chatType, sender)
        return channel.sendType and publicString(sender) and chatType ~= "GUILD_DISCORD" and not chatType:match("^MONSTER_")
    end
    local function isBattleNetWhisper(chatType)
        return chatType == "BN_WHISPER" or chatType == "BN_WHISPER_INFORM"
    end
    local function formatSender(entry, label)
        local sender, chatType = entry.sender, entry.chatType
        if not hasPlayerSender(chatType, sender) then return label, false end

        local battleNet = isBattleNetWhisper(chatType)
        local class = not battleNet and publicString(entry.senderClass)
        local color = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
        if color then label = color:WrapTextInColorCode(label) end
        label = "[" .. label .. "]"
        if sender:find("[:|]") then return label, true end

        local lineID = entry.lineID
        if (issecretvalue and issecretvalue(lineID)) or not finiteNumber(lineID) or lineID <= 0 then lineID = nil end
        if battleNet then
            local accountID = entry.bnetAccountID
            if GetBNPlayerLink and not (issecretvalue and issecretvalue(accountID))
                and finiteNumber(accountID) and accountID > 0 then
                return GetBNPlayerLink(sender, label, accountID, lineID, "BN_WHISPER", ""), true
            end
        elseif GetPlayerLink then
            return GetPlayerLink(sender, label, lineID, lineID and chatType), true
        end
        return label, true
    end
    local function formatMessage(entry)
        local chatType, text, sender = entry.chatType, entry.text, entry.sender
        local senderIsSecret = issecretvalue and issecretvalue(sender)
        local hasSender = senderIsSecret or (type(sender) == "string" and sender ~= "")
        local shortSender
        -- Restricted names can be displayed, but not inspected or shortened.
        if hasSender and not global.showLastNames and not senderIsSecret and not chatType:match("^MONSTER_") then
            shortSender = sender:match("^([^%s]+)%s+%S")
        end

        if chatType == "MONSTER_EMOTE" or chatType == "RAID_BOSS_EMOTE" then
            -- NPC emotes can contain a literal %s for the actor, or be complete sentences.
            if hasSender and not (issecretvalue and issecretvalue(text)) then
                local first, last = text:find("%s", 1, true)
                if first then text = text:sub(1, first - 1) .. sender .. text:sub(last + 1) end
            end
        elseif chatType == "TEXT_EMOTE" then
            -- Built-in emotes arrive already formatted, with the actor embedded in the text.
            if hasSender and not senderIsSecret and not (issecretvalue and issecretvalue(text)) then
                local first, last = text:find(sender, 1, true)
                if first then
                    local name = shortSender or sender
                    if not text:find("|H", 1, true) then name = formatSender(entry, name) end
                    text = text:sub(1, first - 1) .. name .. text:sub(last + 1)
                end
            end
        elseif chatType == "BN_INLINE_TOAST_ALERT" then
            if not (issecretvalue and issecretvalue(text)) then
                local template = _G["BN_INLINE_TOAST_" .. text]
                if template then
                    local argument = shortSender or sender
                    if text == "FRIEND_PENDING" then argument = BNGetNumFriendInvites and BNGetNumFriendInvites() or 0 end
                    local ok, formatted = pcall(string.format, template, argument)
                    if ok then text = formatted end
                end
            end
        elseif chatType == "BN_INLINE_TOAST_BROADCAST_INFORM" then
            text = BN_INLINE_TOAST_BROADCAST_INFORM or text
        elseif hasSender and chatType ~= "SYSTEM" and chatType ~= "BN_WHISPER_PLAYER_OFFLINE" then
            local name, isPlayer = formatSender(entry, shortSender or sender)
            local separator = isPlayer and " " or ": "
            if chatType == "EMOTE" then
                text = name .. " " .. text
            elseif chatType == "SAY" or chatType == "MONSTER_SAY" then
                text = name .. " says: " .. text
            elseif chatType == "YELL" or chatType == "MONSTER_YELL" then
                text = name .. " yells: " .. text
            elseif chatType == "WHISPER_INFORM" or chatType == "BN_WHISPER_INFORM" then
                text = "To " .. name .. separator .. text
            else
                text = name .. separator .. text
            end
        end

        if not (issecretvalue and issecretvalue(text)) then
            local prefix = MESSAGE_PREFIXES[chatType]
            if prefix then text = prefix .. text end
        end
        local color = chatColor(entry.colorType) or chatColor(chatType) or chatColor("SYSTEM")
        if color then return text, color.r, color.g, color.b end
        return text, 1, 1, 1
    end

    local allows = messageFilter(channel.filters, options)

    local function renderLine(line)
        if type(line) == "table" then
            local feed = line.channelFilter or (line.chatType == "CHANNEL" and channel.defaultChannelFilter)
            if not line.addonFeedback and not allows(line.chatType, feed, line.routine) then return end
        end
        if type(line) == "string" then
            messages:AddMessage(line, 0.65, 0.65, 0.65)
        else
            messages:AddMessage(formatMessage(line))
        end
    end
    local function appendLine(line)
        if #history == historyLines then table.remove(history, 1) end
        history[#history + 1] = line
        renderLine(line)
    end
    local function appendHistory(entry)
        local divider = historySeparator(previousEntry, entry)
        if divider then appendLine(divider) end
        appendLine(entry)
        previousEntry = entry
    end
    function stackRow.printSystem(text)
        local entry = { chatType = "SYSTEM", text = text, addonFeedback = true }
        scrollback.tag(entry)
        appendHistory(entry)
        messages:ScrollToBottom()
    end

    local previewFrame, previewElapsed, previewDuration, previewStartAlpha
    local toastEntries, toastRows = {}, {}
    local toastWanted = 1

    local function getToastRow(index)
        local row = toastRows[index]
        if not row then
            row = toast:CreateFontString(nil, "ARTWORK")
            row:SetJustifyH("LEFT")
            row:SetJustifyV("TOP")
            row:SetNonSpaceWrap(true)
            toastRows[index] = row
        end
        return row
    end

    local function clearToastRows(first)
        for i = first, #toastRows do
            toastRows[i]:Hide()
            toastRows[i]:SetText("")
        end
    end

    local function toastLineHeight()
        -- Reserve enough room for a full line even when the font metrics are fractional.
        return math.ceil(lineMetrics:GetLineHeight())
    end
    local function expandedHeight()
        return math.max(MIN_HEIGHT, finiteNumber(layout.stackHeight, finiteNumber(layout.height, DEFAULT_HEIGHT)))
    end

    renderToast = function()
        local host = state == "floating" and floating or layoutFrame
        local width, availableHeight = host:GetWidth(), host:GetHeight()
        local fontObject = messages:GetFontObject()
        local lineHeight = toastLineHeight()
        local maxHeight = state == "floating" and availableHeight or math.min(expandedHeight(), stack:GetMaxHeight())
        local heightLimit = math.max(lineHeight, maxHeight - 2 * CHAT_TOP_PADDING)
        local displayLimit = math.max(0, availableHeight - 2 * CHAT_TOP_PADDING)

        -- Stack upwards from the newest message so the oldest are omitted if space runs out.
        local measured, displayed, contentHeight, visibleHeight = 0, 0, 0, 0
        for i = #toastEntries, 1, -1 do
            local row = getToastRow(measured + 1)
            row:SetFontObject(fontObject)
            row:SetWidth(width - 2 * CHAT_SIDE_PADDING)
            row:SetHeight(0)
            local text, r, g, b = formatMessage(toastEntries[i])
            row:SetText(text)
            row:SetTextColor(r, g, b)
            local height = row:GetStringHeight()
            if issecretvalue and issecretvalue(height) then height = lineHeight * 3 end
            height = math.min(heightLimit, math.max(lineHeight, height))
            if contentHeight + height > heightLimit then break end
            measured = measured + 1
            contentHeight = contentHeight + height
            local remainingHeight = displayLimit - visibleHeight
            -- Padding subtraction can leave an exact fit a fraction of a pixel short.
            local tolerance = 0.01
            local fits = remainingHeight + tolerance >= height
            local fitsNewestLine = measured == 1 and remainingHeight + tolerance >= lineHeight
            if measured == displayed + 1 and (fits or fitsNewestLine) then
                local shownHeight = fits and height or math.max(remainingHeight, lineHeight)
                row:SetHeight(shownHeight)
                row:ClearAllPoints()
                row:SetPoint("BOTTOMLEFT", toast, "BOTTOMLEFT", CHAT_SIDE_PADDING, CHAT_TOP_PADDING + visibleHeight)
                row:Show()
                displayed = displayed + 1
                visibleHeight = visibleHeight + shownHeight
            end
            if contentHeight >= heightLimit then break end
        end
        clearToastRows(displayed + 1)

        local wanted = contentHeight + 2 * CHAT_TOP_PADDING
        if toastWanted ~= wanted then
            toastWanted = wanted
            stack:Invalidate()
        end
        toast:SetSize(width, math.min(wanted, availableHeight))
        toast:Show()
    end

    stopEffects = function()
        previewFrame = nil
        toastEntries = {}
        attachedButton:SetScript("OnUpdate", nil)
        toast:Hide()
        clearToastRows(1)
        window:SetAlpha(1)
        window:SetShown(defaultWindowShown())
        if updateIdleTimer then updateIdleTimer() end
        updateBackground()
    end

    local function updateEffects(_, elapsed)
        previewElapsed = previewElapsed + elapsed
        local fadeOutElapsed = previewElapsed - previewDuration
        if fadeOutElapsed >= FADE_OUT_SECONDS then
            stopEffects()
        elseif fadeOutElapsed >= 0 then
            setPreviewAlpha(previewFrame, 1 - fadeOutElapsed / FADE_OUT_SECONDS)
        else
            setPreviewAlpha(previewFrame, math.min(1, previewStartAlpha + previewElapsed / FADE_IN_SECONDS))
        end
    end

    local function startPreview(frame)
        previewFrame, previewElapsed, previewDuration = frame, 0, options.windowSeconds
        -- Refresh an active preview from its current opacity instead of flashing back to zero.
        previewStartAlpha = frame:IsShown() and frame:GetAlpha() or 0
        setPreviewAlpha(frame, previewStartAlpha)
        attachedButton:SetScript("OnUpdate", updateEffects)
    end

    local function setNewMessageMode(mode)
        if mode == options.newMessageMode then return end
        if mode == "notification" then
            options.previousNonNotificationMode = options.newMessageMode
        end
        options.newMessageMode = mode
        stopEffects()
        if mode == "none" then shared.remove(stackRow) end
    end

    local function isEmptyWhisper()
        return channel.transient and not layout.hasMessages
    end

    setChatState = function(value, keepMinimized)
        if not available or state == value then return end
        if value == "hidden" and isEmptyWhisper() then
            channel.deleteWhisper()
            return
        end
        stopEffects()
        local previous = state
        state, layout.state = value, value
        if value == "hidden" then
            layout.previousState = previous
            -- Move any draft to Shared before removing the old host.
            if updateInput then updateInput() end
        elseif previous == "hidden" then
            shared.remove(stackRow)
            manuallyOpen = not keepMinimized
        end
        placeChat()
        if value ~= "hidden" and updateInput then updateInput() end
        window:SetShown(defaultWindowShown())
        if updateIdleTimer then updateIdleTimer() end
        if window:IsShown() then
            if unread or previous == "hidden" then messages:ScrollToBottom() end
            unread = false
        end
        shared.updateHeader()
        stack:Regroup()
    end

    stackRow.title = channel.title
    stackRow.isHidden = function() return available and state == "hidden" end
    if channel.transient then
        stackRow.isInWhisperPicker = function() return state == "hidden" or not manuallyOpen end
        stackRow.deleteWhisper = channel.deleteWhisper
    end
    stackRow.getNewMessageMode = function() return options.newMessageMode end
    stackRow.toggleNotification = function()
        if not stackRow.isHidden() then return end
        if options.newMessageMode == "notification" then
            setNewMessageMode(options.previousNonNotificationMode == "window" and "window" or "none")
        else
            setNewMessageMode("notification")
        end
    end
    stackRow.show = function()
        if state == "hidden" then
            setChatState(layout.previousState == "floating" and "floating" or "docked")
        end
    end

    local function setWindowMinimized(minimized)
        manuallyOpen = not minimized
        if manuallyOpen then
            if unread then messages:ScrollToBottom() end
            unread = false
        end
        stopEffects()
        if channel.transient then shared.updateHeader(true) end
    end

    local function scrollMessages(_, delta)
        if delta == 0 then return end
        -- Switch to open history before scrolling so a preview can't expire or jump to new messages.
        if previewFrame then setWindowMinimized(false) end
        if delta > 0 then
            messages:ScrollUp()
        else
            messages:ScrollDown()
        end
    end
    window:SetScript("OnMouseWheel", scrollMessages)
    messages:SetScript("OnMouseWheel", scrollMessages)
    toast:EnableMouseWheel(true)
    toast:SetScript("OnMouseWheel", scrollMessages)

    if channel.transient then
        stackRow.showWhisper = function()
            if state == "hidden" then stackRow.show() else setWindowMinimized(false) end
        end
    end

    attachedButton:SetScript("OnClick", function(self, button)
        if button == "RightButton" then
            openMenu(self)
            return
        end
        stopOwnedDrag(self)
        if buttonDragged then return end
        if not available or state == "hidden" then return end
        if state == "docked" and adjusting then
            setChatState("hidden")
            return
        end
        setWindowMinimized(window:IsShown())
    end)
    window:Hide()
    local historyKey, scrollbackLoaded
    local function syncScrollbackKey()
        local key
        if channel.guildHistory then
            if available then key = guildScrollbackKey() end
        elseif historyKey or options.saveScrollback then
            key = historyKey or characterScrollbackKey(channel.key or (channel.getHistoryKey and channel.getHistoryKey()))
        end
        if key ~= historyKey then
            local switchedGuild = channel.guildHistory and historyKey ~= nil
            historyKey, scrollbackLoaded = key, false
            if switchedGuild then
                history, previousEntry, unread = {}, nil, false
                messages:Clear()
                shared.remove(stackRow)
                stopEffects()
            end
        end
        return key
    end
    local function loadScrollback()
        if scrollbackLoaded or not options.saveScrollback or not window:IsVisible() then return end
        local key = syncScrollbackKey()
        if not key then return end
        scrollbackLoaded = true
        local restored = scrollback.read(channel.settingsKey, key)
        if not restored or #restored == 0 then return end
        -- Storage and the live buffer may already contain the same messages. Match the exact copies,
        -- not their session, so returning to a guild can also restore messages from this session.
        local live, seen, older = history, {}, {}
        for _, entry in ipairs(live) do
            if entry.persisted then seen[entry.persisted] = true end
        end
        for _, entry in ipairs(restored) do
            if not seen[entry] then older[#older + 1] = entry end
        end
        if #older == 0 then return end
        history, previousEntry = {}, nil
        messages:Clear()
        for _, entry in ipairs(older) do appendHistory(entry) end
        for _, entry in ipairs(live) do appendHistory(entry) end
        messages:ScrollToBottom()
    end
    window:HookScript("OnShow", loadScrollback)
    if channel.transient then
        local idleTimer, timerDeadline
        local function expireIdleTimer()
            local deadline = timerDeadline
            idleTimer, timerDeadline = nil, nil
            if not available then return end
            if time() < deadline then
                updateIdleTimer()
            elseif isEmptyWhisper() then
                channel.deleteWhisper()
            elseif not manuallyOpen and state ~= "hidden" and not window:IsShown() then
                setChatState("hidden")
            end
        end
        updateIdleTimer = function(activity)
            local now, deadline = time(), nil
            -- Both deadlines survive reloads. Only real conversations pause while open.
            if available and isEmptyWhisper() then
                layout.idleDeadline = nil
                layout.emptyDeadline = finiteNumber(layout.emptyDeadline) or now + EMPTY_WHISPER_SECONDS
                deadline = state == "hidden" and now or layout.emptyDeadline
            else
                layout.emptyDeadline = nil
                if available and state ~= "hidden" and not manuallyOpen then
                    layout.idleDeadline = (not activity and finiteNumber(layout.idleDeadline)) or now + WHISPER_IDLE_SECONDS
                    if not window:IsShown() then deadline = layout.idleDeadline end
                else
                    layout.idleDeadline = nil
                end
            end
            if idleTimer and timerDeadline ~= deadline then idleTimer:Cancel(); idleTimer = nil end
            if deadline and not idleTimer then
                timerDeadline = deadline
                idleTimer = C_Timer.NewTimer(math.max(0, deadline - now), expireIdleTimer)
            end
        end
    end
    local function contentChanged()
        updateBackground()
        stack:Invalidate()
    end
    for _, frame in ipairs({ window, toast }) do
        frame:HookScript("OnShow", contentChanged)
        frame:HookScript("OnHide", contentChanged)
    end

    -- Membership can make a chat unavailable without changing its saved placement or open preference.
    local function refreshAvailability()
        local joined = not not channel.isAvailable()
        if available == joined then
            syncScrollbackKey()
            loadScrollback()
            return
        end
        available = joined
        syncScrollbackKey()
        if not available then
            if updateInput then updateInput() end
            unread = false
            stopEffects()
            shared.remove(stackRow)
            if channel.clearOnLeave then
                history, previousEntry = {}, nil
                messages:Clear()
            end
        end
        placeChat()
        window:SetShown(defaultWindowShown())
        loadScrollback()
        if state == "hidden" then shared.updateHeader(true) end
        stack:Regroup(true)
    end
    if channel.membershipEvents then
        for _, event in ipairs(channel.membershipEvents) do window:RegisterEvent(event) end
    end
    if not channel.transient then window:RegisterEvent("PLAYER_ENTERING_WORLD") end

    local function showNewEntry(entry)
        if state == "hidden" then
            if options.newMessageMode ~= "none" then
                shared.enqueue(stackRow, function() return formatMessage(entry) end)
            end
            return
        end
        if manuallyOpen then return end
        if state == "docked" and adjusting then unread = true; return end
        unread = true
        if previewFrame == window or options.newMessageMode == "window" then
            startPreview(window)
            window:Show()
            messages:ScrollToBottom()
            unread = false
        elseif options.newMessageMode == "notification" then
            startPreview(toast)
            if #toastEntries == HISTORY_LIMIT then table.remove(toastEntries, 1) end
            toastEntries[#toastEntries + 1] = entry
            renderToast()
        end
    end

    -- Feedback is not conversation activity and is never written to SavedVariables.
    local function addNotice(text, chatType, notify, feed, routine)
        if not available or not hasMessageText(text) then return false end
        chatType = chatType or "SYSTEM"
        -- A disabled notice for a known destination is handled, not rerouted to System Messages.
        if not allows(chatType, feed, routine) then return true end
        local entry = { text = text, chatType = chatType, channelFilter = feed, routine = routine }
        scrollback.tag(entry)
        appendHistory(entry)
        if notify then showNewEntry(entry) end
        return true
    end

    local lastMOTD, motdGuild
    local function showMOTD(text)
        if not available then lastMOTD, motdGuild = nil, nil; return end
        if not allows("GUILD_MOTD") then return end
        local currentGuild = guildScrollbackKey()
        if currentGuild ~= motdGuild then motdGuild, lastMOTD = currentGuild, nil end
        text = publicString(text)
        if text and text ~= lastMOTD then
            lastMOTD = text
            addNotice(text, "GUILD_MOTD")
        end
    end

    local function receiveMessage(event, text, sender, _, channelName, _, flags, zoneChannelID, channelIndex, channelBaseName,
        _, lineID, guid, bnetAccountID, _, _, _, _, discordInfo)
        local chatType = channel.events[event]
        if not chatType then
            if channel.membershipEvents then refreshAvailability() else loadScrollback() end
            if channel.events.GUILD_MOTD then
                local motd = available and C_GuildInfo and C_GuildInfo.GetMOTD and C_GuildInfo.GetMOTD()
                showMOTD(motd)
            end
            return
        end
        if channel.matches and not channel.matches(zoneChannelID, channelIndex, channelBaseName, channelName) then return end
        if channel.isAvailable and channel.clearOnLeave then refreshAvailability() end
        if not available then return end
        if event == "GUILD_MOTD" then showMOTD(text); return end
        if channel.channelID and ((issecretvalue and issecretvalue(zoneChannelID)) or zoneChannelID ~= channel.channelID()) then return end
        local channelFilter
        if channel.channelFilter then
            channelFilter = channel.channelFilter(zoneChannelID, channelBaseName, channelName)
            if not channelFilter then return end
        end
        if chatType == "GUILD" then
            if issecretvalue and issecretvalue(discordInfo) then return end
            local userID = type(discordInfo) == "table" and discordInfo.userID
            if issecretvalue and issecretvalue(userID) then return end
            if publicString(flags) == "DISCORD" or (userID and userID ~= 0 and userID ~= "0" and userID ~= "") then
                chatType = "GUILD_DISCORD"
            end
        end
        if not allows(chatType, channelFilter) then return end
        -- Blizzard writes Auction House notices directly to stock chat, not through CHAT_MSG_SYSTEM.
        if event == "AUCTION_HOUSE_SHOW_NOTIFICATION" or event == "AUCTION_HOUSE_SHOW_FORMATTED_NOTIFICATION" then
            local formatNotification = ChatFrameUtil and ChatFrameUtil.GetAuctionHouseNotificationText
            text, sender = formatNotification and formatNotification(text, sender), nil
        elseif event == "AUCTION_HOUSE_AUCTION_CREATED" then
            text, sender = ERR_AUCTION_STARTED, nil
        elseif event == "AUCTION_HOUSE_SHOW_COMMODITY_WON_NOTIFICATION" then
            text, sender = ERR_AUCTION_COMMODITY_WON_S and ERR_AUCTION_COMMODITY_WON_S:format(text, sender), nil
        end
        if not hasMessageText(text) then return end
        if channel.transient then layout.hasMessages = true end
        local key = syncScrollbackKey()
        loadScrollback()
        if channel.transient and state == "hidden" then
            -- New activity returns the chat to the stack with its window minimized.
            setChatState("docked", true)
        elseif updateIdleTimer then
            updateIdleTimer(true)
        end
        if channel.onMessage then channel.onMessage(event, sender, bnetAccountID) end
        local colorType
        if chatType == "CHANNEL" and finiteNumber(channelIndex) then colorType = "CHANNEL" .. channelIndex end
        if channel.preformatted and chatType ~= "ACHIEVEMENT" then sender = nil end
        local senderClass
        if hasPlayerSender(chatType, sender) and not isBattleNetWhisper(chatType) then
            -- Resolve the class while the sender is known; only the class token survives reload.
            senderClass = playerClass(guid)
        end
        local entry = { chatType = chatType, text = text, sender = sender, senderClass = senderClass,
            colorType = colorType, lineID = lineID, bnetAccountID = bnetAccountID, channelFilter = channelFilter }
        if chatType == "GUILD_ITEM_LOOTED" and publicString(text) and publicString(sender) and text:find("$s", 1, true) then
            local name = formatSender(entry, sender)
            entry.text, entry.sender, entry.senderClass = text:gsub("%$s", function() return name end), nil, nil
        end
        scrollback.tag(entry)
        if channel.transient and entry.date ~= layout.lastMessageDate then
            layout.lastMessageDate = entry.date
            if stackRow.isInWhisperPicker() then shared.refreshWhispers() end
        end
        if not channel.sessionOnly then entry.persisted = scrollback.record(channel.settingsKey, key, entry) end
        appendHistory(entry)
        local quiet = channel.passive or chatType == "RAID_WARNING" or (chatType == "COMBAT_XP_GAIN" and not options.experiencePreviews)
        if not quiet then showNewEntry(entry) end
    end
    window:SetScript("OnEvent", function(_, ...) receiveMessage(...) end)

    local function refreshHistory()
        if #history > 0 then
            local offset = messages.GetScrollOffset and messages:GetScrollOffset()
            messages:Clear()
            for _, line in ipairs(history) do renderLine(line) end
            if offset and messages.SetScrollOffset then messages:SetScrollOffset(offset) end
        end
        if #toastEntries > 0 then renderToast() end
    end

    local function stackChrome(composerVisible)
        local _, _, dy = unpack(BUTTON_ANCHORS[global.buttonCorner])
        local extent = buttonExtent()
        local top = dy > 0 and extent or 0
        local bottom = dy < 0 and extent or 0
        if chatInput and composerVisible then
            bottom = math.max(bottom, BUTTON_GAP + chatInput:GetHeight() + 2)
        end
        return top, bottom
    end

    stackRow.setAdjusting = function(on)
        adjusting = on
        if not available or state == "floating" then return end
        grip:SetShown(state == "docked" and on)
        stopEffects()
    end
    stackRow.setHeight = function(height) layout.stackHeight = height end
    stackRow.minimumHeight = function()
        if not available or state ~= "docked" then return 0 end
        local top, bottom = stackChrome(true)
        return top + bottom + math.max(MIN_HEIGHT, toastLineHeight() + 2 * CHAT_TOP_PADDING)
    end
    stackRow.measure = function()
        if not available or state ~= "docked" then return 0, 0, 0, 0, true end
        local top, bottom = stackChrome(chatInput and chatInput:IsShown())
        if window:IsShown() then
            local minimum = MIN_HEIGHT
            return top, bottom, minimum, expandedHeight()
        elseif toast:IsShown() then
            local minimum = math.min(toastWanted, toastLineHeight() + 2 * CHAT_TOP_PADDING)
            return top, bottom, minimum, math.max(minimum, toastWanted)
        end
        return top, bottom, 1, 1
    end
    stackRow.place = function(container, width, y, height)
        layoutFrame:ClearAllPoints()
        layoutFrame:SetPoint("TOPLEFT", container, "TOPLEFT", 0, -y)
        if width ~= layoutFrame:GetWidth() or height ~= layoutFrame:GetHeight() then
            layoutFrame:SetSize(width, height)
            if state == "docked" and toast:IsShown() then renderToast() end
        end
    end
    placeChat()
    window:SetShown(defaultWindowShown())
    stack:AddRow(stackRow)
    if updateIdleTimer then updateIdleTimer() end
    shared.addChat(stackRow)

    return {
        destination = destination,
        dispose = channel.transient and function()
            available = false
            if unregisterInput then unregisterInput() end
            stopEffects()
            placeChat()
            layoutFrame:Hide()
            history, previousEntry = {}, nil
            messages:Clear()
            window:SetScript("OnEvent", nil)
            shared.removeChat(stackRow)
            stack:RemoveRow(stackRow)
        end,
        receiveMessage = receiveMessage,
        addNotice = addNotice,
        setListMembers = function(action) channel.listMembers = action end,
        isAvailable = function() return available end,
        refreshAvailability = channel.isAvailable and refreshAvailability,
        refreshFilters = function()
            stopEffects()
            shared.remove(stackRow)
            refreshHistory()
            shared.refresh()
            if channel.isAvailable then refreshAvailability() end
        end,
        applyFontSize = function()
            applyFontSize()
            if #toastEntries > 0 then renderToast() end
        end,
        refreshHistory = refreshHistory,
        placeButton = placeButton,
        setNewMessageMode = setNewMessageMode,
        refreshScrollback = function()
            applyHistoryLimit()
            while #history > historyLines do table.remove(history, 1) end
            loadScrollback()
            if updateIdleTimer then updateIdleTimer() end
        end,
    }
end


local function initializeOptions(options, persistByDefault, channel, legacyWindowSeconds)
    channel = channel or {}
    if channel.sessionOnly then options.saveScrollback = false
    elseif type(options.saveScrollback) ~= "boolean" then options.saveScrollback = not not persistByDefault end
    for _, filter in ipairs(channel.filters or {}) do
        local key, default = filter[1], filter[3]
        if type(options[key]) ~= "boolean" then
            local previous = filter[5] and options[filter[5]]
            if type(previous) == "boolean" then default = previous end
            options[key] = default == true
        end
    end
    options.scrollbackLimit = nil -- The limit now applies globally.
    options.showLastNames = nil
    -- Older settings used one preference for both minimized windows and chats in Shared.
    local mode = options.newMessageMode
    if mode == nil then mode = options.hiddenMessageMode end
    if mode == "glow" then mode = "none" end
    options.newMessageMode = NEW_MESSAGE_MODES[mode] and mode or channel.defaultNewMessageMode or "notification"
    options.hiddenMessageMode = nil
    if options.previousNonNotificationMode == "glow" then options.previousNonNotificationMode = "none" end
    local savedTimeout = options.overrideWindowSeconds ~= false and addon.NormalizeVisibilityTimeout(options.windowSeconds)
    options.windowSeconds = savedTimeout or legacyWindowSeconds or addon.DEFAULT_WINDOW_SECONDS
    options.overrideWindowSeconds = nil
end

local function createWhisperRouter(stack, shared, global, category, chatControls, scrollback, legacyWindowSeconds)
    if type(StackChatDB.whisperSettings) ~= "table" then StackChatDB.whisperSettings = {} end
    local defaults = StackChatDB.whisperSettings
    local settings = { filters = WHISPER_FILTERS }
    initializeOptions(defaults, true, settings, legacyWindowSeconds)
    local allows = messageFilter(WHISPER_FILTERS, defaults)
    scrollback.configure("whisperSettings", defaults)
    local conversations, byKey, byAccount = {}, {}, {}
    local records, rosterGUID, lastIncoming, unknown

    local function removeValue(list, value)
        for i, item in ipairs(list) do
            if item == value then table.remove(list, i); return end
        end
    end

    local function deleteConversation(contact)
        if contact.deleted then return end
        contact.deleted = true
        if lastIncoming == contact.controls.destination then lastIncoming = nil end
        if unknown == contact then unknown = nil end
        for id, candidate in pairs(byAccount) do if candidate == contact then byAccount[id] = nil end end
        local key = contact.key
        if key and byKey[key] == contact then
            byKey[key] = nil
            local guid = rosterGUID or characterGUID()
            if guid then scrollback.remove("whisperSettings", guid .. "/" .. key) end
            if records then
                for i = #records, 1, -1 do
                    if records[i].key == key then table.remove(records, i) end
                end
            end
        end
        removeValue(conversations, contact)
        removeValue(chatControls, contact.controls)
        contact.controls.dispose()
    end


    local function createConversation(key, target, battleNet, title, layout)
        local contact = { key = key, target = target, title = title, layout = layout }
        local channel = {
            transient = true, title = title, settingsKey = "whisperSettings", events = WHISPER_EVENTS,
            filters = WHISPER_FILTERS,
            getHistoryKey = function() return contact.key end,
            deleteWhisper = function() deleteConversation(contact) end,
            sendType = (target or key) and "WHISPER",
            sendMessage = function(text)
                local recipient = contact.target
                if battleNet and recipient and contact.key then
                    local currentKey = battleNetScrollbackKey(recipient)
                    if currentKey and currentKey ~= contact.key then recipient = nil end
                end
                if battleNet and not recipient then
                    recipient = findBattleNetRecipient(contact.key)
                    if not recipient then return false, "StackChat: This Battle.net contact is not available to whisper." end
                end
                return sendWhisper(text, recipient, battleNet)
            end,
        }
        local options = setmetatable({}, { __index = defaults })
        contact.controls = createChatWindow(channel, layout, options, global, stack, shared, scrollback)
        conversations[#conversations + 1] = contact
        chatControls[#chatControls + 1] = contact.controls
        if key then byKey[key] = contact end
        return contact
    end

    local function remember(contact)
        if records and contact.key and not contact.saved then
            records[#records + 1] = { key = contact.key, title = contact.title, layout = contact.layout }
            contact.saved = true
        end
    end

    local function importScrollback(guid)
        -- Older versions saved conversation history but no window metadata. Read at most the
        -- last sender for a title; the history itself still loads only when the window opens.
        local entries = {}
        local bucket = StackChatDB.scrollback.whisperSettings
        local prefix = guid .. "/"
        for savedKey, messages in pairs(bucket and bucket.chats or {}) do
            if savedKey:sub(1, #prefix) == prefix then
                local key = savedKey:sub(#prefix + 1)
                local player = key:match("^player:(.+)$")
                local last = messages[#messages]
                local title = last and publicString(last.sender)
                if player or key:match("^bn:.+$") then
                    if player and (not title or playerKey(title) ~= key) then title = player end
                    entries[#entries + 1] = { key = key, title = title or "Battle.net Whisper", layout = {} }
                end
            end
        end
        table.sort(entries, function(a, b) return a.key < b.key end)
        return entries
    end

    local function restoreConversations(initializing)
        if records then return end
        local guid = characterGUID()
        if not guid then return end
        if type(StackChatDB.whisperWindows) ~= "table" then StackChatDB.whisperWindows = {} end
        local saved = StackChatDB.whisperWindows
        if type(saved[guid]) ~= "table" then saved[guid] = importScrollback(guid) end
        records, rosterGUID = saved[guid], guid
        local bucket = StackChatDB.scrollback.whisperSettings
        local histories = bucket and bucket.chats
        for _, record in ipairs(records) do
            local key, title = publicString(record.key), publicString(record.title)
            local player = key and key:match("^player:(.+)$")
            local battleNet = key and key:match("^bn:.+$") ~= nil
            if title and (player or battleNet) then
                if type(record.layout) ~= "table" then record.layout = {} end
                local contact = byKey[key]
                local layout = contact and contact.layout or record.layout
                -- Recognize real conversations from older rosters even before loading their history.
                local entries = histories and histories[guid .. "/" .. key]
                local last = entries and entries[#entries]
                local day = finiteNumber(layout.lastMessageDate) or finiteNumber(record.layout.lastMessageDate)
                    or (last and finiteNumber(last.date))
                layout.lastMessageDate = day
                layout.hasMessages = (layout.hasMessages == true or record.layout.hasMessages == true
                    or day ~= nil or last ~= nil) or nil
                local deadline, savedDeadline = finiteNumber(layout.emptyDeadline), finiteNumber(record.layout.emptyDeadline)
                if savedDeadline and (not deadline or savedDeadline < deadline) then layout.emptyDeadline = savedDeadline end
                if contact then
                    record.layout = layout
                    contact.controls.refreshScrollback()
                else
                    local target = player and (playerKey(title) == key and title or player)
                    contact = createConversation(key, target, battleNet, title, layout)
                end
                contact.saved = true
            end
        end
        for _, contact in ipairs(conversations) do remember(contact) end
        if not initializing and #records > 0 then stack:ApplySavedOrder() end
    end

    local function getConversation(target, battleNet, name)
        restoreConversations()
        local key
        if target then
            if battleNet then key = battleNetScrollbackKey(target) else key = playerKey(target) end
        end
        local accountContact = battleNet and byAccount[target]
        local contact = byKey[key] or (accountContact and (not key or not accountContact.key) and accountContact)
            or (not target and unknown)
        if not contact then
            local title = target and (name or "Battle.net Whisper") or "Whispers"
            contact = createConversation(key, target, battleNet, title, {})
        end
        if target and battleNet then
            byAccount[target] = contact
            contact.target = target
            if key and not contact.key then contact.key, byKey[key] = key, contact end
        elseif not target then
            unknown = contact
        end
        remember(contact)
        return contact.controls
    end

    addon.RegisterSettings(category, "Whispers", defaults, {
        refreshFilters = function()
            for _, contact in ipairs(conversations) do contact.controls.refreshFilters() end
        end,
        setNewMessageMode = function(mode)
            for _, contact in ipairs(conversations) do contact.controls.setNewMessageMode(mode) end
            if mode == "notification" and mode ~= defaults.newMessageMode then
                defaults.previousNonNotificationMode = defaults.newMessageMode
            end
            defaults.newMessageMode = mode
        end,
        refreshScrollback = function()
            scrollback.configure("whisperSettings", defaults)
            for _, contact in ipairs(conversations) do contact.controls.refreshScrollback() end
        end,
    }, settings)

    local receiver = CreateFrame("Frame")
    for event in pairs(WHISPER_EVENTS) do receiver:RegisterEvent(event) end
    receiver:RegisterEvent("PLAYER_LOGIN")
    receiver:RegisterEvent("PLAYER_ENTERING_WORLD")
    receiver:SetScript("OnEvent", function(_, event, text, sender, ...)
        if not WHISPER_EVENTS[event] then restoreConversations(); return end
        if not allows(WHISPER_EVENTS[event]) or not hasMessageText(text) then return end
        -- The eleventh argument after sender is the Battle.net account ID (event argument 13).
        local target, battleNet, name = whisperRecipient(event, sender, select(11, ...))
        local controls = getConversation(target, battleNet, name)
        if event == "CHAT_MSG_WHISPER" or event == "CHAT_MSG_BN_WHISPER" then
            lastIncoming = controls.destination
        end
        controls.receiveMessage(event, text, sender, ...)
    end)
    restoreConversations(true)
    return {
        reply = function() return lastIncoming end,
        findExisting = function(key)
            local contact = key and byKey[key]
            return contact and contact.controls
        end,
        tell = function(name, accountID) return getConversation(accountID or name, accountID ~= nil, name).destination end,
    }
end

local function registerDeliveryNotices(findWhisper, findChannel, system)
    local receiver = CreateFrame("Frame")
    for _, event in ipairs({ "CHAT_MSG_AFK", "CHAT_MSG_DND", "CHAT_MSG_IGNORED", "CHAT_MSG_FILTERED",
        "CHAT_MSG_RESTRICTED", "CHAT_MSG_BN_WHISPER_PLAYER_OFFLINE" }) do receiver:RegisterEvent(event) end
    receiver:SetScript("OnEvent", function(_, event, text, sender, ...)
        local name = publicString(sender)
        local away = event == "CHAT_MSG_AFK" or event == "CHAT_MSG_DND"
        local offline = event == "CHAT_MSG_BN_WHISPER_PLAYER_OFFLINE"
        local ignored = event == "CHAT_MSG_IGNORED"
        local chatType = event:sub(10)
        if away then
            if not hasMessageText(text) then return end
            local label = event == "CHAT_MSG_AFK" and "AFK" or "DND"
            if name and publicString(text) then text = ("[%s] %s: %s"):format(label, name, text) end
        elseif ignored then
            text = name and ("%s is ignoring you."):format(name) or "The recipient is ignoring you."
        elseif offline then
            if not hasMessageText(text) then text = "The Battle.net recipient is offline." end
        elseif event == "CHAT_MSG_FILTERED" then
            text = "A chat message was blocked by a filter."
        else
            text = CHAT_RESTRICTED_TRIAL or "That chat action is restricted."
        end
        if away or ignored or offline then
            local accountID = select(11, ...)
            local battleNet = offline or ((not issecretvalue or not issecretvalue(accountID))
                and type(accountID) == "number" and accountID > 0)
            local key = noticeContactKey(sender, accountID, battleNet)
            local chat = findWhisper(key)
            if chat and chat.addNotice(text, chatType) then return end
        else
            local _, channelName, _, _, zone, slot, baseName = ...
            local chat, feed = findChannel(zone, slot, baseName, channelName)
            if chat and chat.addNotice(text, chatType, true, feed) then return end
        end
        if not away then system.addNotice(text, chatType, true) end
    end)
end
local loader = CreateFrame("Frame")
loader:RegisterEvent("ADDON_LOADED")
loader:SetScript("OnEvent", function(self, _, loadedAddon)
    if loadedAddon ~= addonName then return end
    self:UnregisterEvent("ADDON_LOADED")
    if type(StackChatDB) ~= "table" then StackChatDB = {} end

    if type(StackChatDB.stack) ~= "table" then StackChatDB.stack = {} end
    if type(StackChatDB.stack.order) == "table" then
        for index, key in ipairs(StackChatDB.stack.order) do
            StackChatDB.stack.order[index] = LEGACY_SHARED_ROWS[key] or key
        end
    end
    StackChatDB.layoutMode = nil
    if type(StackChatDB.global) ~= "table" then StackChatDB.global = {} end
    local global = StackChatDB.global
    if not BUTTON_ANCHORS[global.buttonCorner] then global.buttonCorner = "BELOWLEFT" end
    local legacyWindowSeconds = addon.NormalizeVisibilityTimeout(global.windowSeconds)
    global.windowSeconds = nil
    global.scrollbackLimit = math.min(addon.MAX_SCROLLBACK_LIMIT,
        math.max(1, math.floor(finiteNumber(global.scrollbackLimit, DEFAULT_SCROLLBACK_LIMIT))))
    global.hideStockChat = global.hideStockChat ~= false
    global.separateWhispers = global.separateWhispers ~= false
    if type(global.showLastNames) ~= "boolean" then
        -- Use the old Local chat preference when upgrading from per-chat name settings.
        global.showLastNames = type(StackChatDB.settings) ~= "table" or StackChatDB.settings.showLastNames ~= false
    end

    local _, defaultSize = ChatFontNormal:GetFont()
    local legacySize = type(StackChatDB.settings) == "table" and StackChatDB.settings.fontSize
    local size = finiteNumber(global.fontSize, finiteNumber(legacySize, defaultSize))
    global.fontSize = math.max(MIN_FONT_SIZE, math.min(MAX_FONT_SIZE, math.floor(size + 0.5)))
    if type(StackChatDB.scrollback) ~= "table" then StackChatDB.scrollback = {} end
    local scrollback = createScrollback(StackChatDB.scrollback, global)
    local stack = addon.CreateChatStack(StackChatDB.stack, MIN_WIDTH)
    local shared = addon.CreateHiddenChat(stack, global, CHAT_TOP_PADDING, longDate)
    local chatControls = {}
    local function refreshHistories()
        for _, controls in ipairs(chatControls) do controls.refreshHistory() end
        shared.refresh()
    end
    local colorEvents = CreateFrame("Frame")
    local repaintQueued
    colorEvents:RegisterEvent("UPDATE_CHAT_COLOR")
    colorEvents:SetScript("OnEvent", function(_, _, name, r, g, b)
        local chatType = publicString(name)
        if not chatType then return end
        chatType = chatType:upper()
        local previous = updatedChatColors[chatType]
        if previous and previous.r == r and previous.g == g and previous.b == b then return end
        updatedChatColors[chatType] = { r = r, g = g, b = b }
        if repaintQueued then return end
        repaintQueued = true
        C_Timer.After(0, function()
            repaintQueued = false
            refreshHistories()
        end)
    end)
    local setStockChatHidden = addon.CreateStockChatVisibility(global.hideStockChat)
    local setSocialButtonShown
    local category = addon.RegisterGlobalSettings(addonName, global, {
        setStockChatHidden = function(hidden)
            setStockChatHidden(hidden)
            if setSocialButtonShown then setSocialButtonShown(hidden) end
        end,
        getPin = function() return stack:GetPin() end,
        setPin = function(value) stack:SetPin(value) end,
        placeButtons = function()
            for _, controls in ipairs(chatControls) do controls.placeButton() end
            shared.placeButton()
            stack:Regroup()
        end,
        applyFontSize = function()
            for _, controls in ipairs(chatControls) do controls.applyFontSize() end
            shared.refresh()
        end,
        refreshHistories = refreshHistories,
        applyScrollbackLimit = function()
            scrollback.refreshLimit()
            for _, controls in ipairs(chatControls) do controls.refreshScrollback() end
        end,
    }, MIN_FONT_SIZE, MAX_FONT_SIZE)
    local windows = {}
    local function addChannel(channel)
        if type(StackChatDB[channel.key]) ~= "table" then StackChatDB[channel.key] = {} end
        if type(StackChatDB[channel.settingsKey]) ~= "table" then StackChatDB[channel.settingsKey] = {} end
        local options = StackChatDB[channel.settingsKey]
        initializeOptions(options, channel.persistByDefault, channel, legacyWindowSeconds)
        scrollback.configure(channel.settingsKey, options)
        local controls = createChatWindow(channel, StackChatDB[channel.key], options, global, stack, shared, scrollback)
        local refreshScrollback = controls.refreshScrollback
        controls.refreshScrollback = function()
            scrollback.configure(channel.settingsKey, options)
            refreshScrollback()
        end
        chatControls[#chatControls + 1] = controls
        addon.RegisterSettings(category, channel.title, options, controls, channel)
        windows[channel.key] = controls
        return controls
    end
    for _, channel in ipairs(CHANNELS) do addChannel(channel) end
    local whispers, findWhisper
    if global.separateWhispers then
        whispers = createWhisperRouter(stack, shared, global, category, chatControls, scrollback, legacyWindowSeconds)
        findWhisper = whispers.findExisting
    else
        local channel = createWhisperChannel()
        local controls = addChannel(channel)
        findWhisper = function(key) if channel.knowsContact(key) then return controls end end
    end
    if type(StackChatDB.channelPins) ~= "table" then StackChatDB.channelPins = {} end
    local pinMenu, findChannel = addon.CreateChannelPins(StackChatDB.channelPins, addChannel, windows, generalChannelID, playerKey)
    registerDeliveryNotices(findWhisper, findChannel, windows.systemChat)
    addon.RegisterChannelPinSettings(category, pinMenu)
    if C_VoiceChat and GetCVarBool then
        addChannel({ key = "transcriptionChat", settingsKey = "transcriptionSettings", title = "Transcription",
            defaultHidden = true, defaultNewMessageMode = "none", sessionOnly = true, clearOnLeave = true,
            filters = { { "transcripts", "Show voice transcripts (requires speech-to-text)" } },
            isAvailable = function() return StackChatDB.transcriptionSettings.transcripts and GetCVarBool("speechToText") end,
            membershipEvents = { "CVAR_UPDATE" }, events = { CHAT_MSG_VOICE_TEXT = "VOICE_TEXT" },
        })
    end
    legacyWindowSeconds = nil -- Channels added later start with the standard timeout.
    scrollback.refreshLimit()
    stack:Start()
    setSocialButtonShown = addon.CreateSocialButton(global, shared.getHeaderPosition())
    addon.RegisterChatInputBindings(global, whispers, { windows.partyChat, windows.guildChat, windows.localChat })
end)
