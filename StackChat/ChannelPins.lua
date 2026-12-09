local _, addon = ...

local function public(value)
    return not issecretvalue or not issecretvalue(value)
end

local function nameOf(value)
    if public(value) and type(value) == "string" and value ~= "" then return value end
end

local function slotOf(value)
    if public(value) and type(value) == "number" and value > 0 then return value end
end

addon.TRADE_CHANNEL_ID = 2
local SERVICES_CHANNEL_ID = 42
addon.LOCAL_DEFENSE_CHANNEL_ID = 22
local DEFENSE_FILTERS = { [addon.LOCAL_DEFENSE_CHANNEL_ID] = "localDefense" }
local TRADE_FILTERS = { trade = "trade", tradelocal = "tradeLocal", ["trade (local)"] = "tradeLocal",
    services = "services", ["trade (services)"] = "services" }

local function tradeFilterForName(value)
    local name = nameOf(value)
    if name then return TRADE_FILTERS[name:gsub("^%d+%.%s+", ""):gsub("%s+%-%s+.*$", ""):lower()] end
end

function addon.GetTradeChannelFilter(zone, baseName, channelName)
    if not public(zone) then return end
    if zone == addon.TRADE_CHANNEL_ID then return "trade" end
    if zone == SERVICES_CHANNEL_ID then return "services" end
    -- Forever exposes Trade (Local) as TradeLocal. Resolve its shortcut without assuming a numbered slot.
    local shortcut = C_ChatInfo.GetChannelShortcutForChannelID
    return (slotOf(zone) and shortcut and tradeFilterForName(shortcut(zone)))
        or tradeFilterForName(baseName) or tradeFilterForName(channelName)
end

function addon.GetDefenseChannelFilter(zone)
    if slotOf(zone) then return DEFENSE_FILTERS[zone] end
end
local function zoneKey(id) return "zone:" .. id end
local function namedKey(name) return "name:" .. name:lower() end

local function tradeFilterForKey(key, name)
    if key then
        return addon.GetTradeChannelFilter(tonumber(key:match("^zone:(%d+)$")), key:match("^name:(.+)$"), name)
    end
end

-- Slots are used only for the current send or roster request, never as saved pin identities.
local function joinedChannels()
    local byKey = {}
    if not GetChannelList then return byKey end
    local joined = { GetChannelList() }
    for i = 1, #joined, 3 do
        local slot, name, disabled = slotOf(joined[i]), nameOf(joined[i + 1]), joined[i + 2]
        if slot and name and public(disabled) and not disabled then
            local lookup = C_ChatInfo.GetChannelInfoFromIdentifier
            local info = lookup and lookup(tostring(slot))
            if public(info) and info == nil and lookup then info = lookup(name) end
            local zone = public(info) and type(info) == "table" and slotOf(info.zoneChannelID)
            local community = name:match("^Community:%d+:%d+$") ~= nil
            local key = zone and not community and zoneKey(zone) or namedKey(name)
            local title = community and ChatFrameUtil and ChatFrameUtil.ResolveChannelName and ChatFrameUtil.ResolveChannelName(name)
                or (zone and C_ChatInfo.GetChannelShortcutForChannelID and C_ChatInfo.GetChannelShortcutForChannelID(zone))
            if byKey[key] == nil then
                byKey[key] = { slot = slot, name = name, title = nameOf(title) or name, community = community }
            else
                byKey[key] = false -- Ambiguous names must never select an arbitrary slot.
            end
        end
    end
    return byKey
end

function addon.GetJoinedChannelSlot(zone)
    local channel = joinedChannels()[zoneKey(zone)]
    return channel and channel.slot or nil
end

local function eventKey(zone, baseName, channelName)
    if not public(zone) then return end
    local name = nameOf(baseName)
    local fullName = nameOf(channelName)
    local unnumbered = fullName and (fullName:match("^%d+%.%s+(.+)$") or fullName)
    local community = (name and name:match("^Community:%d+:%d+$")) or (unnumbered and unnumbered:match("^Community:%d+:%d+$"))
    if community then return namedKey(community) end
    if slotOf(zone) then return zoneKey(zone) end
    name = name or unnumbered
    if name then return namedKey(name) end
end

local NOTICE_EVENTS = { "CHAT_MSG_CHANNEL_JOIN", "CHAT_MSG_CHANNEL_LEAVE", "CHAT_MSG_CHANNEL_LEAVE_PREVENTED",
    "CHAT_MSG_CHANNEL_LIST", "CHAT_MSG_CHANNEL_NOTICE", "CHAT_MSG_CHANNEL_NOTICE_USER" }

function addon.WithChannelNoticeFilters(filters, mode)
    if mode ~= "fallback" then
        filters[#filters + 1] = { "channelJoins", "Show channel join notices", false, "CHANNEL_JOIN", "channelNotices" }
        filters[#filters + 1] = { "channelLeaves", "Show channel leave notices", false, "CHANNEL_LEAVE", "channelNotices" }
    end
    filters[#filters + 1] = { "channelStatus", "Show channel status notices", true, "CHANNEL_NOTICE" }
    filters[#filters + 1] = { "channelUser", "Show player-specific channel notices", true, "CHANNEL_NOTICE_USER" }
    if mode ~= "fallback" then
        filters[#filters + 1] = { "channelNotices", "Include routine channel status and player notices" }
    end
    filters[#filters + 1] = { "channelLeavePrevented", "Show channel leave errors", true, "CHANNEL_LEAVE_PREVENTED" }
    if mode ~= "community" then
        filters[#filters + 1] = { "channelRoster", "Show requested channel member lists", true, "CHANNEL_LIST" }
    end
    filters[#filters + 1] = { "filteredMessages", "Show blocked-message notices", true, "FILTERED" }
    filters[#filters + 1] = { "restrictedMessages", "Show chat restriction notices", true, "RESTRICTED" }
    return filters
end
local ERRORS = { WRONG_PASSWORD = true, NOT_MEMBER = true, NOT_MODERATOR = true, NOT_OWNER = true,
    BANNED = true, WRONG_FACTION = true, INVALID_NAME = true, THROTTLED = true, TRIAL_RESTRICTED = true,
    TOO_MANY_CHANNELS = true, NOT_IN_AREA = true, INVITE = true, INVITE_WRONG_FACTION = true }

local function noticeText(token, fallback, ...)
    local format = _G["CHAT_" .. token .. "_NOTICE_BN"] or _G["CHAT_" .. token .. "_NOTICE"]
    if format then
        local ok, text = pcall(string.format, format, ...)
        if ok then return text end
    end
    return fallback
end

function addon.CreateChannelPins(saved, addChannel, windows, generalID, playerKey)
    local pins, requests = {}, {}
    local function builtInChannel(key, name, tradeFilter)
        if key == zoneKey(generalID()) then return windows.generalChat end
        local defenseFilter = key and addon.GetDefenseChannelFilter(tonumber(key:match("^zone:(%d+)$")))
        if defenseFilter then return windows.defenseChat, defenseFilter end
        tradeFilter = tradeFilter or tradeFilterForKey(key, name)
        if tradeFilter then return windows.tradeChat, tradeFilter end
    end

    local function channelFor(key, name, tradeFilter)
        local window, feed = builtInChannel(key, name, tradeFilter)
        return window or pins[key], feed
    end

    local function requestList(key)
        local joined = joinedChannels()[key]
        if not joined or not ListChannelByName then return end
        requests[key] = { slot = joined.slot, expires = GetTime() + 10 }
        ListChannelByName(joined.slot)
    end

    local function ensurePin(key, record)
        if builtInChannel(key, record.title) then return end
        if pins[key] then pins[key].refreshAvailability(); return end
        if record.enabled ~= true or not nameOf(record.title) then return end
        local function target()
            if record.enabled then
                local joined = joinedChannels()[key]
                if joined and not builtInChannel(key, joined.name) then return joined end
            end
        end
        local event = record.community and "CHAT_MSG_COMMUNITIES_CHANNEL" or "CHAT_MSG_CHANNEL"
        local dbKey = "pinnedChat/" .. key
        pins[key] = addChannel({ key = dbKey, settingsKey = dbKey .. "/settings", title = record.title, sendType = "CHANNEL",
            sessionOnly = true, clearOnLeave = true, defaultMinimized = true, events = { [event] = "CHANNEL" },
            filters = addon.WithChannelNoticeFilters({ { "channel", "Show channel messages", true, "CHANNEL" } },
                record.community and "community" or nil),
            isAvailable = function() return not not target() end, membershipEvents = { "CHANNEL_UI_UPDATE" },
            getTarget = function() local joined = target(); return joined and joined.slot end,
            listMembers = not record.community and ListChannelByName and function() requestList(key) end,
            matches = function(zone, slot, baseName, channelName)
                if eventKey(zone, baseName, channelName) ~= key then return false end
                local joined = target()
                return joined and slotOf(slot) == joined.slot
            end,
        })
    end

    local keys = {}
    for key, record in pairs(saved) do
        if nameOf(key) and type(record) == "table" then keys[#keys + 1] = key end
    end
    table.sort(keys)
    for _, key in ipairs(keys) do ensurePin(key, saved[key]) end
    windows.generalChat.setListMembers(ListChannelByName and function() requestList(zoneKey(generalID())) end)
    windows.tradeChat.setListMembers(ListChannelByName and function() requestList(zoneKey(addon.TRADE_CHANNEL_ID)) end)
    windows.defenseChat.setListMembers(ListChannelByName and function() requestList(zoneKey(addon.LOCAL_DEFENSE_CHANNEL_ID)) end)

    local receiver = CreateFrame("Frame")
    for _, event in ipairs(NOTICE_EVENTS) do receiver:RegisterEvent(event) end
    receiver:SetScript("OnEvent", function(_, event, text, actor, _, channelName, other, _, zone, slot, baseName)
        local key = eventKey(zone, baseName, channelName)
        local channel, feed = channelFor(key, nil, addon.GetTradeChannelFilter(zone, baseName, channelName))
        if event == "CHAT_MSG_CHANNEL_LEAVE_PREVENTED" then
            local name = nameOf(text)
            if not name then return end
            for id, joined in pairs(joinedChannels()) do
                if joined and joined.name:lower() == name:lower() then
                    channel, feed = channelFor(id, joined.name)
                    break
                end
            end
        end
        local displayName = nameOf(baseName) or nameOf(channelName) or "channel"
        local message, important
        if event == "CHAT_MSG_CHANNEL_LIST" then
            local request = key and requests[key]
            if not request or request.expires < GetTime() or slotOf(slot) ~= request.slot then return end
            requests[key] = nil
            local joined = joinedChannels()[key]
            if not joined or joined.slot ~= request.slot then return end
            message = nameOf(text)
            local label = nameOf(channelName)
            if message and label and CHAT_CHANNEL_LIST_GET then
                local ok, formatted = pcall(string.format, CHAT_CHANNEL_LIST_GET .. message, request.slot, label)
                if ok then message = formatted end
            end
            message = message or label
        elseif event == "CHAT_MSG_CHANNEL_LEAVE_PREVENTED" then
            message = CHAT_LEAVE_CHANNEL_PREVENTED and CHAT_LEAVE_CHANNEL_PREVENTED:format(text)
                or ("Could not leave %s."):format(text)
            important = true
        elseif event == "CHAT_MSG_CHANNEL_JOIN" or event == "CHAT_MSG_CHANNEL_LEAVE" then
            actor = nameOf(actor)
            if not actor then return end
            message = ("%s %s %s."):format(actor, event == "CHAT_MSG_CHANNEL_JOIN" and "joined" or "left", displayName)
        else
            local token = nameOf(text)
            if not token or not token:match("^[A-Z_]+$") then return end
            actor, other = nameOf(actor), nameOf(other)
            local me = UnitName and playerKey(nameOf(UnitName("player")))
            important = token:match("^YOU_") ~= nil or ERRORS[token] == true
                or (me ~= nil and (playerKey(actor) == me or playerKey(other) == me))
            local fallback = ("%s: %s"):format(displayName, token:lower():gsub("_", " "))
            if event == "CHAT_MSG_CHANNEL_NOTICE_USER" and token == "INVITE" then
                message = noticeText(token, fallback, displayName, actor or "")
            else
                message = noticeText(token, fallback, slotOf(slot) or 0, displayName, actor or "", other or "")
            end
        end
        if not message then return end
        local chatType = event:sub(10)
        local routine = not important and (chatType == "CHANNEL_NOTICE" or chatType == "CHANNEL_NOTICE_USER")
        if channel and channel.addNotice(message, chatType, important, feed, routine) then return end
        if important or event == "CHAT_MSG_CHANNEL_LIST" then windows.systemChat.addNotice(message, chatType, true) end
    end)

    local function buildMenu(_, description)
        local joined, choices = joinedChannels(), {}
        for key, info in pairs(joined) do
            if info and not builtInChannel(key, info.name) then choices[key] = info end
        end
        for key, record in pairs(saved) do
            if type(record) == "table" and record.enabled and not builtInChannel(key, record.title) then
                choices[key] = choices[key] or record
            end
        end
        local sorted = {}
        for key, info in pairs(choices) do
            if nameOf(info.title) then sorted[#sorted + 1] = { key = key, info = info } end
        end
        table.sort(sorted, function(a, b)
            if a.info.title ~= b.info.title then return a.info.title < b.info.title end
            return a.key < b.key
        end)
        if #sorted == 0 then description:CreateTitle("No other joined channels"); return end
        for _, choice in ipairs(sorted) do
            local key, info = choice.key, choice.info
            local record = saved[key]
            local enabled = record and record.enabled
            description:CreateButton((enabled and "Unpin " or "Pin ") .. info.title, function()
                if not enabled and not joinedChannels()[key] then return end
                if not record then
                    record = { title = info.title, community = info.community }
                    saved[key] = record
                end
                record.enabled = not enabled
                ensurePin(key, record)
            end)
        end
    end

    return buildMenu, function(zone, slot, baseName, channelName)
        local key = eventKey(zone, baseName, channelName)
        local joined = key and joinedChannels()[key]
        if joined and slotOf(slot) == joined.slot then return channelFor(key, nil, addon.GetTradeChannelFilter(zone, baseName, channelName)) end
    end
end
