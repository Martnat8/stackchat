local addonName, addon = ...

local MIN_FONT_SIZE, MAX_FONT_SIZE = 8, 32
local HISTORY_LIMIT = 120
local DEFAULT_WINDOW_SECONDS = 10
local FADE_IN_SECONDS, FADE_OUT_SECONDS = 0.3, 2
local HIDDEN_MODES = { notification = true, window = true, none = true }
local CHAT_STATES = { docked = true, floating = true, minimized = true }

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

-- The built-in Trade ID is fixed; its numbered slot and name are not.
local TRADE_CHANNEL_ID = 2
local function tradeChannelTarget()
    local shortcut = C_ChatInfo.GetChannelShortcutForChannelID
    if shortcut and GetChannelName then
        local name = shortcut(TRADE_CHANNEL_ID)
        if name and name ~= "" then return GetChannelName(name) end
    end
end

local WHISPER_EVENTS = {
    CHAT_MSG_WHISPER = "WHISPER", CHAT_MSG_WHISPER_INFORM = "WHISPER_INFORM",
    CHAT_MSG_BN_WHISPER = "BN_WHISPER", CHAT_MSG_BN_WHISPER_INFORM = "BN_WHISPER_INFORM",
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

local function sendWhisper(text, target, battleNet)
    if not target then
        return false, "StackChat: No whisper recipient. Use /w Name message or /r message."
    elseif battleNet then
        if not BNSendWhisper then return false end
        return BNSendWhisper(target, text)
    end
    return C_ChatInfo.SendChatMessage(text, "WHISPER", nil, target)
end

local function createWhisperChannel()
    local target, battleNet, lastIncomingSender
    return {
        key = "whisperChat", settingsKey = "whisperSettings", title = "Whispers", sendType = "WHISPER",
        -- Keep the prefix when typing a recipient; a bare /w selects reply mode.
        commands = {
            ["/w"] = "", ["/w "] = "/w ",
            ["/r"] = function()
                if lastIncomingSender then return "/w " .. lastIncomingSender .. " " end
                return nil, "StackChat: No incoming whisper to reply to. Use /w Name message."
            end,
        },
        events = WHISPER_EVENTS,
        onMessage = function(event, sender, bnetAccountID)
            local name
            target, battleNet, name = whisperRecipient(event, sender, bnetAccountID)
            -- Outgoing whispers change the conversation target, not who last whispered us.
            if event == "CHAT_MSG_WHISPER" or event == "CHAT_MSG_BN_WHISPER" then
                lastIncomingSender = target and name
            end
        end,
        sendMessage = function(text) return sendWhisper(text, target, battleNet) end,
    }
end

local CHANNELS = {
    {
        key = "localChat", settingsKey = "settings", title = "Local", sendType = "SAY",
        events = {
            CHAT_MSG_SAY = "SAY", CHAT_MSG_YELL = "YELL",
            CHAT_MSG_EMOTE = "EMOTE", CHAT_MSG_TEXT_EMOTE = "TEXT_EMOTE",
            CHAT_MSG_MONSTER_SAY = "MONSTER_SAY", CHAT_MSG_MONSTER_YELL = "MONSTER_YELL",
            CHAT_MSG_MONSTER_EMOTE = "MONSTER_EMOTE",
        },
        commands = { ["/say"] = "/say ", ["/yell"] = "/yell " },
    },
    {
        key = "guildChat", settingsKey = "guildSettings", title = "Guild", sendType = "GUILD",
        isAvailable = IsInGuild,
        membershipEvents = { "PLAYER_GUILD_UPDATE", "GUILD_ROSTER_UPDATE" },
        events = { CHAT_MSG_GUILD = "GUILD" },
        commands = { ["/g"] = "" },
    },
    {
        key = "partyChat", settingsKey = "partySettings", title = "Party", sendType = "PARTY",
        isAvailable = function() return IsInGroup(LE_PARTY_CATEGORY_HOME) end,
        membershipEvents = { "GROUP_ROSTER_UPDATE", "GROUP_JOINED", "GROUP_LEFT" },
        events = { CHAT_MSG_PARTY = "PARTY", CHAT_MSG_PARTY_LEADER = "PARTY_LEADER" },
        commands = { ["/p"] = "", ["/party"] = "" },
    },
    {
        key = "systemChat", settingsKey = "systemSettings", title = "System Messages",
        events = {
            CHAT_MSG_SYSTEM = "SYSTEM", CHAT_MSG_BN = "BN",
            CHAT_MSG_BN_WHISPER_PLAYER_OFFLINE = "BN_WHISPER_PLAYER_OFFLINE",
            CHAT_MSG_BN_INLINE_TOAST_ALERT = "BN_INLINE_TOAST_ALERT",
            CHAT_MSG_BN_INLINE_TOAST_BROADCAST = "BN_INLINE_TOAST_BROADCAST",
            CHAT_MSG_BN_INLINE_TOAST_BROADCAST_INFORM = "BN_INLINE_TOAST_BROADCAST_INFORM",
            CHAT_MSG_BN_INLINE_TOAST_CONVERSATION = "BN_INLINE_TOAST_CONVERSATION",
        },
        defaultMinimized = true,
    },
    {
        key = "lootChat", settingsKey = "lootSettings", title = "Loot",
        events = { CHAT_MSG_LOOT = "LOOT", CHAT_MSG_MONEY = "MONEY", CHAT_MSG_CURRENCY = "CURRENCY" },
        defaultMinimized = true,
        preformatted = true,
    },
    {
        key = "generalChat", settingsKey = "generalSettings", title = "General", sendType = "CHANNEL",
        defaultMinimized = true,
        events = { CHAT_MSG_CHANNEL = "CHANNEL" }, channelID = generalChannelID, getTarget = generalChannelTarget,
    },
    {
        key = "tradeChat", settingsKey = "tradeSettings", title = "Trade", sendType = "CHANNEL",
        defaultMinimized = true,
        events = { CHAT_MSG_CHANNEL = "CHANNEL" }, channelID = function() return TRADE_CHANNEL_ID end,
        getTarget = tradeChannelTarget,
    },
}

local function finiteNumber(value, fallback)
    if type(value) == "number" and value > -math.huge and value < math.huge then
        return value
    end
    return fallback
end

local function createChatWindow(channel, layout, options, global, stack, shared)
    local stackRow = { key = channel.key, minHeight = MIN_HEIGHT }
    local stopEffects, setChatState, renderToast, grip, messages, resetIdleTimer
    local state = layout.state
    if not CHAT_STATES[state] then
        local minimized = layout.minimized
        if type(minimized) ~= "boolean" then minimized = channel.defaultMinimized end
        state = minimized and "minimized" or "docked"
    end
    layout.state, layout.minimized = state, nil
    stackRow.group = function() return state == "docked" and 2 or 0 end
    local available = not channel.isAvailable or not not channel.isAvailable()
    local manuallyOpen = layout.shown == nil or layout.shown == true
    local unread, adjusting = false, false
    local floating, floatingAdjusting, floatingDragOwner, buttonDragged
    local layoutFrame = CreateFrame("Frame", nil, UIParent)
    -- The stack row and pop-out provide geometry only. The live widgets stay
    -- under one visible host instead of being moved out of a hidden pop-out.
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

    local chatInput, updateInput, destination = addon.CreateChatInput(chatHost, channel, shared,
        function() return state == "minimized" end, function() return available end)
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
        attachedButton:SetShown(state ~= "minimized")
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
        if state == "minimized" then chatHost:Hide() end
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
        chatHost:SetShown(state ~= "minimized")
    end

    window:EnableMouse(true)
    window:EnableMouseWheel(true)


    messages = CreateFrame("ScrollingMessageFrame", nil, window)
    messages:SetPoint("TOPLEFT", CHAT_SIDE_PADDING, -CHAT_TOP_PADDING)
    messages:SetPoint("BOTTOMRIGHT", -CHAT_SIDE_PADDING, CHAT_TOP_PADDING)
    messages:SetFontObject(ChatFontNormal)
    messages:SetMaxLines(HISTORY_LIMIT)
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
        return available and state ~= "minimized" and (manuallyOpen or (state == "docked" and adjusting))
    end

    local function openMenu(owner)
        if not available or state == "minimized" then return end
        MenuUtil.CreateContextMenu(owner, function(_, description)
            if state == "floating" then
                description:CreateButton(floatingAdjusting and "Lock" or "Unlock", function()
                    if state == "floating" then setFloatingAdjusting(not floatingAdjusting) end
                end)
            else
                description:CreateButton(adjusting and "Lock" or "Unlock", function() stack:ToggleAdjust() end)
            end
            description:CreateDivider()
            description:CreateButton("Minimize", function() setChatState("minimized") end)
            local undock = state == "docked"
            description:CreateButton(undock and "Undock" or "Dock", function() setChatState(undock and "floating" or "docked") end)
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
    local function scrollMessages(_, delta)
        if delta > 0 then
            messages:ScrollUp()
        elseif delta < 0 then
            messages:ScrollDown()
        end
    end
    window:SetScript("OnMouseWheel", scrollMessages)
    messages:SetScript("OnMouseWheel", scrollMessages)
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

    local history = {}
    local function formatSender(entry, label)
        local sender, chatType = entry.sender, entry.chatType
        if not channel.sendType or (issecretvalue and issecretvalue(sender))
            or chatType:match("^MONSTER_") then return label, false end

        local battleNet = chatType == "BN_WHISPER" or chatType == "BN_WHISPER_INFORM"
        local guid = entry.guid
        if not battleNet and GetPlayerInfoByGUID and RAID_CLASS_COLORS
            and not (issecretvalue and issecretvalue(guid)) and type(guid) == "string" and guid:match("^Player%-") then
            local _, class = GetPlayerInfoByGUID(guid)
            local color = class and RAID_CLASS_COLORS[class]
            if color then label = color:WrapTextInColorCode(label) end
        end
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
        if hasSender and not options.showLastNames and not senderIsSecret and not chatType:match("^MONSTER_") then
            shortSender = sender:match("^([^%s]+)%s+%S")
        end

        if chatType == "MONSTER_EMOTE" then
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

        local color = entry.colorType and ChatTypeInfo[entry.colorType] or ChatTypeInfo[chatType] or ChatTypeInfo.SYSTEM
        if color then return text, color.r, color.g, color.b end
        return text, 1, 1, 1
    end

    local function appendHistory(entry)
        if #history == HISTORY_LIMIT then table.remove(history, 1) end
        history[#history + 1] = entry
        messages:AddMessage(formatMessage(entry))
    end
    function stackRow.printSystem(text)
        appendHistory({ chatType = "SYSTEM", text = text })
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
        previewFrame, previewElapsed, previewDuration = frame, 0, addon.GetVisibilityTimeout(global, options)
        -- Refresh an active preview from its current opacity instead of flashing back to zero.
        previewStartAlpha = frame:IsShown() and frame:GetAlpha() or 0
        setPreviewAlpha(frame, previewStartAlpha)
        attachedButton:SetScript("OnUpdate", updateEffects)
    end

    local function setHiddenMessageMode(mode)
        if mode == options.hiddenMessageMode then return end
        if mode == "notification" then
            options.previousNonNotificationMode = options.hiddenMessageMode
        end
        options.hiddenMessageMode = mode
        stopEffects()
        if mode == "none" then shared.remove(stackRow) end
    end

    setChatState = function(value)
        if not available or state == value then return end
        stopEffects()
        local previous = state
        state, layout.state = value, value
        if value == "minimized" then
            layout.previousState = previous
            -- Move any draft to Shared before hiding the old host.
            if updateInput then updateInput() end
        elseif previous == "minimized" then
            shared.remove(stackRow)
            manuallyOpen, layout.shown = true, true
        end
        placeChat()
        if value ~= "minimized" and updateInput then updateInput() end
        window:SetShown(defaultWindowShown())
        if value == "minimized" and resetIdleTimer then resetIdleTimer() end
        if window:IsShown() then
            if unread or previous == "minimized" then messages:ScrollToBottom() end
            unread = false
        end
        shared.updateHeader()
        stack:Regroup()
    end

    stackRow.title = channel.title
    stackRow.isMinimized = function() return available and state == "minimized" end
    stackRow.getHiddenMessageMode = function() return options.hiddenMessageMode end
    stackRow.toggleNotification = function()
        if not stackRow.isMinimized() then return end
        if options.hiddenMessageMode == "notification" then
            setHiddenMessageMode(options.previousNonNotificationMode == "window" and "window" or "none")
        else
            setHiddenMessageMode("notification")
        end
    end
    stackRow.restore = function()
        if state == "minimized" then
            setChatState(layout.previousState == "floating" and "floating" or "docked")
        end
    end

    attachedButton:SetScript("OnClick", function(self, button)
        if button == "RightButton" then
            openMenu(self)
            return
        end
        stopOwnedDrag(self)
        if buttonDragged then return end
        if not available or state == "minimized" then return end
        if state == "docked" and adjusting then
            setChatState("minimized")
            return
        end
        manuallyOpen = not window:IsShown()
        layout.shown = manuallyOpen
        if manuallyOpen then
            if unread then messages:ScrollToBottom() end
            unread = false
        end
        stopEffects()
    end)
    window:Hide()
    if channel.transient then
        local idleTimer
        resetIdleTimer = function()
            if idleTimer then idleTimer:Cancel(); idleTimer = nil end
            if state ~= "minimized" and not window:IsShown() then
                idleTimer = C_Timer.NewTimer(60 * 60, function()
                    idleTimer = nil
                    if not window:IsShown() then setChatState("minimized") end
                end)
            end
        end
        -- Visibility changes also include temporary Window previews and layout adjustment.
        window:HookScript("OnShow", resetIdleTimer)
        window:HookScript("OnHide", resetIdleTimer)
    end
    local function contentChanged()
        updateBackground()
        stack:Invalidate()
    end
    for _, frame in ipairs({ window, toast }) do
        frame:HookScript("OnShow", contentChanged)
        frame:HookScript("OnHide", contentChanged)
    end

    -- Membership hides the chat without changing its saved placement or open preference.
    local function refreshAvailability()
        local joined = not not channel.isAvailable()
        if available == joined then return end
        available = joined
        if not available then
            if updateInput then updateInput() end
            unread = false
            stopEffects()
            shared.remove(stackRow)
        end
        placeChat()
        window:SetShown(defaultWindowShown())
        if state == "minimized" then shared.updateHeader(true) end
        stack:Regroup(true)
    end
    if channel.membershipEvents then
        window:RegisterEvent("PLAYER_ENTERING_WORLD")
        for _, event in ipairs(channel.membershipEvents) do window:RegisterEvent(event) end
    end

    local function receiveMessage(event, text, sender, _, _, _, _, zoneChannelID, channelIndex, _, _, lineID, guid, bnetAccountID)
        local chatType = channel.events[event]
        if not chatType then
            if channel.membershipEvents then refreshAvailability() end
            return
        end
        if not available then return end
        if channel.channelID and ((issecretvalue and issecretvalue(zoneChannelID)) or zoneChannelID ~= channel.channelID()) then
            return
        end
        if not hasMessageText(text) then return end
        if resetIdleTimer then resetIdleTimer() end

        if channel.onMessage then channel.onMessage(event, sender, bnetAccountID) end
        local colorType
        if chatType == "CHANNEL" and not (issecretvalue and issecretvalue(channelIndex)) and type(channelIndex) == "number" then
            colorType = "CHANNEL" .. channelIndex
        end
        -- Loot notifications already include the recipient in the event text.
        if channel.preformatted then sender = nil end
        local entry = { chatType = chatType, text = text, sender = sender, colorType = colorType,
            lineID = lineID, guid = guid, bnetAccountID = bnetAccountID }
        appendHistory(entry)
        if state == "minimized" then
            if options.hiddenMessageMode ~= "none" then
                -- A minimized chat uses Shared even in Window mode; it cannot open its own window.
                shared.enqueue(stackRow, function() return formatMessage(entry) end)
            end
            return
        end
        if manuallyOpen then return end
        if state == "docked" and adjusting then
            unread = true
            return
        end

        unread = true
        if previewFrame == window or options.hiddenMessageMode == "window" then
            startPreview(window)
            window:Show()
            messages:ScrollToBottom()
            unread = false
        elseif options.hiddenMessageMode == "notification" then
            startPreview(toast)
            if #toastEntries == HISTORY_LIMIT then table.remove(toastEntries, 1) end
            toastEntries[#toastEntries + 1] = entry
            renderToast()
        end
    end
    window:SetScript("OnEvent", function(_, ...) receiveMessage(...) end)

    local function refreshNames()
        messages:Clear()
        for _, entry in ipairs(history) do messages:AddMessage(formatMessage(entry)) end
        if #toastEntries > 0 then renderToast() end
        shared.refresh()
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
    if resetIdleTimer then resetIdleTimer() end
    shared.addChat(stackRow)

    return {
        destination = destination,
        receiveMessage = receiveMessage,
        applyFontSize = function()
            applyFontSize()
            if #toastEntries > 0 then renderToast() end
        end,
        refreshNames = refreshNames,
        placeButton = placeButton,
        setHiddenMessageMode = setHiddenMessageMode,
    }
end


function addon.GetVisibilityTimeout(global, options)
    return (options.overrideWindowSeconds and options.windowSeconds) or global.windowSeconds
end

local function initializeOptions(options)
    if type(options.showLastNames) ~= "boolean" then options.showLastNames = true end
    if options.hiddenMessageMode == "glow" then options.hiddenMessageMode = "none" end
    if options.previousNonNotificationMode == "glow" then options.previousNonNotificationMode = "none" end
    if not HIDDEN_MODES[options.hiddenMessageMode] then options.hiddenMessageMode = "notification" end
    options.overrideWindowSeconds = options.overrideWindowSeconds == true
    options.windowSeconds = addon.NormalizeVisibilityTimeout(options.windowSeconds)
end

local function createWhisperRouter(stack, shared, global, category, chatControls)
    if type(StackChatDB.whisperSettings) ~= "table" then StackChatDB.whisperSettings = {} end
    local defaults = StackChatDB.whisperSettings
    initializeOptions(defaults)
    local conversations, lastIncoming = {}, nil
    local function getConversation(target, battleNet, name)
        local key = "unknown"
        if target and battleNet then
            key = "bn:" .. target
        elseif target then
            local realm = GetNormalizedRealmName and GetNormalizedRealmName()
            local fullName = target
            if realm and realm ~= "" and not target:find("-", 1, true) then fullName = target .. "-" .. realm end
            key = "player:" .. fullName:lower()
        end
        if not conversations[key] then
            local channel = {
                transient = true, title = target and (name or "Battle.net Whisper") or "Whispers",
                events = WHISPER_EVENTS, sendType = target and "WHISPER",
                sendMessage = function(text) return sendWhisper(text, target, battleNet) end,
            }
            -- No player names, account IDs, or window state are saved for these rows.
            local options = setmetatable({}, { __index = defaults })
            local controls = createChatWindow(channel, { shown = false }, options, global, stack, shared)
            conversations[key] = controls
            chatControls[#chatControls + 1] = controls
        end
        return conversations[key]
    end

    addon.RegisterSettings(category, "Whispers", defaults, global, {
        refreshNames = function()
            for _, controls in pairs(conversations) do controls.refreshNames() end
        end,
        setHiddenMessageMode = function(mode)
            for _, controls in pairs(conversations) do controls.setHiddenMessageMode(mode) end
            if mode == "notification" and mode ~= defaults.hiddenMessageMode then
                defaults.previousNonNotificationMode = defaults.hiddenMessageMode
            end
            defaults.hiddenMessageMode = mode
        end,
    })

    local receiver = CreateFrame("Frame")
    for event in pairs(WHISPER_EVENTS) do receiver:RegisterEvent(event) end
    receiver:SetScript("OnEvent", function(_, event, text, sender, ...)
        if not hasMessageText(text) then return end
        -- The eleventh argument after sender is the Battle.net account ID (event argument 13).
        local target, battleNet, name = whisperRecipient(event, sender, select(11, ...))
        local controls = getConversation(target, battleNet, name)
        if event == "CHAT_MSG_WHISPER" or event == "CHAT_MSG_BN_WHISPER" then
            lastIncoming = controls.destination
        end
        controls.receiveMessage(event, text, sender, ...)
    end)
    return {
        reply = function() return lastIncoming end,
        tell = function(name) return getConversation(name, false, name).destination end,
    }
end

local loader = CreateFrame("Frame")
loader:RegisterEvent("ADDON_LOADED")
loader:SetScript("OnEvent", function(self, _, loadedAddon)
    if loadedAddon ~= addonName then return end
    self:UnregisterEvent("ADDON_LOADED")
    if type(StackChatDB) ~= "table" then StackChatDB = {} end

    if type(StackChatDB.stack) ~= "table" then StackChatDB.stack = {} end
    StackChatDB.layoutMode = nil
    if type(StackChatDB.global) ~= "table" then StackChatDB.global = {} end
    local global = StackChatDB.global
    if not BUTTON_ANCHORS[global.buttonCorner] then global.buttonCorner = "BELOWLEFT" end
    global.windowSeconds = addon.NormalizeVisibilityTimeout(global.windowSeconds) or DEFAULT_WINDOW_SECONDS
    global.hideStockChat = global.hideStockChat ~= false
    global.separateWhispers = global.separateWhispers ~= false

    local _, defaultSize = ChatFontNormal:GetFont()
    local legacySize = type(StackChatDB.settings) == "table" and StackChatDB.settings.fontSize
    local size = finiteNumber(global.fontSize, finiteNumber(legacySize, defaultSize))
    global.fontSize = math.max(MIN_FONT_SIZE, math.min(MAX_FONT_SIZE, math.floor(size + 0.5)))
    local stack = addon.CreateChatStack(StackChatDB.stack, MIN_WIDTH)
    local shared = addon.CreateMinimizedChat(stack, global, CHAT_TOP_PADDING)
    local chatControls = {}
    local category = addon.RegisterGlobalSettings(addonName, global, {
        setStockChatHidden = addon.CreateStockChatVisibility(global.hideStockChat),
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
    }, MIN_FONT_SIZE, MAX_FONT_SIZE)
    local channels = { unpack(CHANNELS) }
    if not global.separateWhispers then channels[#channels + 1] = createWhisperChannel() end
    for _, channel in ipairs(channels) do
        if type(StackChatDB[channel.key]) ~= "table" then StackChatDB[channel.key] = {} end
        if type(StackChatDB[channel.settingsKey]) ~= "table" then StackChatDB[channel.settingsKey] = {} end
        local options = StackChatDB[channel.settingsKey]
        initializeOptions(options)
        local controls = createChatWindow(channel, StackChatDB[channel.key], options, global, stack, shared)
        chatControls[#chatControls + 1] = controls
        addon.RegisterSettings(category, channel.title, options, global, controls)
    end
    local whispers
    if global.separateWhispers then
        whispers = createWhisperRouter(stack, shared, global, category, chatControls)
    end
    stack:Start()
    addon.RegisterChatInputBindings(global, whispers)
end)
