local _, addon = ...

local MAX_VISIBLE_INPUT_BYTES, MAX_INPUT_BYTES = 255, 1280
local destinations, commandRoutes, targets = {}, {}, {}
local activeInput, lastDestination, pendingShortcutEcho, battleNetDraft

local function wrapLinkInsertion(owner, key)
    local insertLink = owner[key]
    if type(insertLink) ~= "function" then return end

    -- The bag UI checks the return value before falling back to actions like splitting stacks.
    -- A secure post-hook could insert the link, but it couldn't mark the click as handled.
    owner[key] = function(text, ...)
        local input = activeInput
        if input and input:IsVisible() and input:HasFocus() and type(text) == "string"
            and not (issecretvalue and issecretvalue(text)) then
            input:Insert(text)
            return true
        end
        return insertLink(text, ...)
    end
end

local chatLinkFrames = setmetatable({}, { __mode = "k" })
local function isPlayerLink(link)
    return type(link) == "string" and not (issecretvalue and issecretvalue(link))
        and (link:match("^player:") or link:match("^BNplayer:")
            or link:match("^playerCommunity:") or link:match("^BNplayerCommunity:")) ~= nil
end

local pendingWho, whoEvents
local function publicString(value)
    return not (issecretvalue and issecretvalue(value)) and type(value) == "string" and value ~= ""
end

local function whoKey(name)
    local character, realm = name:match("^(.-)%-(.+)$")
    realm = realm or (GetNormalizedRealmName and GetNormalizedRealmName()) or ""
    return (character or name):lower() .. "-" .. realm:gsub("%s", ""):lower()
end

local function finishWho(request)
    if pendingWho ~= request then return false end
    pendingWho = nil
    whoEvents:UnregisterEvent("WHO_LIST_UPDATE")
    C_FriendList.SetWhoToUi(false)
    return true
end

local function lookupPlayer(name, printSystem)
    if pendingWho then
        printSystem("A player lookup is already in progress.")
        return
    end
    local friends = C_FriendList
    if not (friends and friends.SendWho and friends.SetWhoToUi and friends.GetNumWhoResults and friends.GetWhoInfo) then
        printSystem("Player lookup is unavailable.")
        return
    end
    if not whoEvents then
        whoEvents = CreateFrame("Frame")
        whoEvents:SetScript("OnEvent", function()
            local request = pendingWho
            if not request then return end
            for index = 1, C_FriendList.GetNumWhoResults() do
                local info = C_FriendList.GetWhoInfo(index)
                if info and publicString(info.fullName) and whoKey(info.fullName) == request.key then
                    finishWho(request)
                    local level = info.level
                    local levelText = not (issecretvalue and issecretvalue(level)) and type(level) == "number" and tostring(level) or "Unknown"
                    local name = info.fullName:match("^(.-)%-.+$") or info.fullName
                    if publicString(info.fullGuildName) then name = name .. " <" .. info.fullGuildName .. ">" end
                    request.printSystem(name)
                    request.printSystem("Level " .. levelText .. " " .. (publicString(info.classStr) and info.classStr or "(unknown class)"))
                    request.printSystem(publicString(info.area) and info.area or "Unknown location")
                    return
                end
            end
        end)
    end
    local request = { key = whoKey(name), printSystem = printSystem }
    pendingWho = request
    whoEvents:RegisterEvent("WHO_LIST_UPDATE")
    -- Request structured results even for a single match, rather than a stock chat line.
    friends.SetWhoToUi(true)
    local convert = C_NameUtil and C_NameUtil.ReplaceSurnameSeparatorWithLinkSeparator
    local filter = (WHO_TAG_EXACT or 'n-') .. (convert and convert(name) or ('"' .. name .. '"'))
    local origin = Enum and Enum.SocialWhoOrigin and Enum.SocialWhoOrigin.Item
    local sent = pcall(friends.SendWho, filter, origin)
    if not sent then
        if finishWho(request) then printSystem("Could not look up " .. name .. ".") end
        return
    end
    C_Timer.After(8, function()
        if finishWho(request) then printSystem("No Who result for " .. name .. ".") end
    end)
end
function addon.EnableChatLinks(frame, getSystemOutput)
    chatLinkFrames[frame] = true
    frame:SetHyperlinksEnabled(true)
    local playerLinkHovered
    local function clearHover() playerLinkHovered = false end
    frame:SetScript("OnHyperlinkEnter", function(_, link, text)
        playerLinkHovered = isPlayerLink(link) and not (issecretvalue and issecretvalue(text))
    end)
    frame:SetScript("OnHyperlinkLeave", clearHover)
    frame:HookScript("OnHide", clearHover)
    frame:SetScript("OnHyperlinkClick", function(self, link, text, button)
        if issecretvalue and (issecretvalue(link) or issecretvalue(text)) then return end
        if button == "LeftButton" and getSystemOutput and IsShiftKeyDown and IsShiftKeyDown() and type(link) == "string" then
            local name = link:match("^player:([^:]+)") or link:match("^playerCommunity:([^:]+)")
            if name and not name:find('["|%c]') then
                local output = getSystemOutput()
                if output then lookupPlayer(name, output); return end
            end
        end
        if not SetItemRef then return end
        if button == "LeftButton" or (button == "RightButton" and isPlayerLink(link)) then
            SetItemRef(link, text, button, self)
        end
    end)
    return function() return SetItemRef and playerLinkHovered end
end
local function closeInput(input)
    input:Hide()
    input:ClearFocus()
    input:SetText("")
    if activeInput == input then activeInput, battleNetDraft = nil, nil end
end

local function openInput(destination, text, cursor, draft)
    local input = destination.getInput()
    if activeInput and activeInput ~= input then closeInput(activeInput) end
    pendingShortcutEcho = nil
    targets[input] = destination
    if input == destination.sharedInput then destination.selectShared(destination.channel) end
    if text ~= nil then input:SetText(text) end
    input:Show()
    input:SetFocus()
    if cursor ~= nil then input:SetCursorPosition(cursor) end
    activeInput, lastDestination, battleNetDraft = input, destination, draft
end

local function showError(text)
    UIErrorsFrame:AddMessage(text, 1, 0.25, 0.25)
end

local function submitSlashCommand(text)
    local chooseEditBox = (ChatFrameUtil and ChatFrameUtil.ChooseBoxForSend) or ChatEdit_ChooseBoxForSend
    local stockInput = chooseEditBox and chooseEditBox() or (DEFAULT_CHAT_FRAME and DEFAULT_CHAT_FRAME.editBox)
    local onEnter = stockInput and stockInput:GetScript("OnEnterPressed")
    if not onEnter then return false end

    -- Use Blizzard's parser and permissions, including for addon-registered commands.
    stockInput:SetText(text)
    onEnter(stockInput)
    return true
end

local function isHiddenWhisper(destination)
    return destination.channel.sendType == "WHISPER" and destination.isHidden()
end

local function routeCommand(input, text, replyKey)
    local command = text:lower()
    local route = commandRoutes[command] or commandRoutes[(command:gsub(" $", ""))]
    if not route then return false end
    local destination = route.destination
    if route.getDestination then
        destination = route.getDestination()
        if not destination then
            if replyKey then return false end
            showError("StackChat: No incoming whisper to reply to. Use /w Name message.")
            return true
        end
    end
    if not destination.isAvailable() or (replyKey and isHiddenWhisper(destination)) then return false end
    local prefix, errorText = route.prefix
    if type(prefix) == "function" then
        prefix, errorText = prefix()
    elseif input and targets[input] == destination and prefix ~= "" then
        -- A fixed nonempty prefix is already present in the destination box.
        return false
    end
    if prefix then
        openInput(destination, prefix, #prefix)
    elseif replyKey then
        return false
    elseif errorText then
        showError(errorText)
    end
    return true
end

local function trimTrailing(text)
    return (text:gsub("%s+$", ""))
end

local function resolveBattleNetAccount(name)
    local id = BNet_GetBNetIDAccount and BNet_GetBNetIDAccount(name)
    if not (issecretvalue and issecretvalue(id)) and type(id) == "number" and id > 0 and id < math.huge then
        return id
    end
end

local function currentWoWCharacter(game)
    if (issecretvalue and issecretvalue(game)) or type(game) ~= "table" then return end
    local online, appearOffline, inRegion, project = game.isOnline, game.isAppearOffline, game.isInCurrentRegion, game.wowProjectID
    if issecretvalue and (issecretvalue(online) or issecretvalue(appearOffline) or issecretvalue(inRegion)
        or issecretvalue(project)) then return end
    if online ~= true or appearOffline or inRegion ~= true or not WOW_PROJECT_ID or project ~= WOW_PROJECT_ID then return end
    local program, name, realm = game.clientProgram, game.characterName, game.realmName
    if not publicString(program) or program ~= (BNET_CLIENT_WOW or "WoW") or not publicString(name)
        or not publicString(realm) then return end
    realm = realm:gsub("[%s%-]", "")
    if realm ~= "" then return name .. "-" .. realm end
end

local function resolveBattleNetCharacter(accountID)
    local battleNet = C_BattleNet
    if not battleNet then return end
    local titleTarget = battleNet.GetDefaultTitleWhisperTarget and battleNet.GetDefaultTitleWhisperTarget(accountID)
    if (issecretvalue and issecretvalue(titleTarget)) or publicString(titleTarget) then return titleTarget end

    local info = battleNet.GetAccountInfoByID and battleNet.GetAccountInfoByID(accountID)
    if issecretvalue and issecretvalue(info) then return end
    if type(info) == "table" then
        local appearOffline = info.appearOffline
        if (issecretvalue and issecretvalue(appearOffline)) or appearOffline then return end
        local target = currentWoWCharacter(info.gameAccountInfo)
        if target then return target end
    end

    -- The focused game account may be the Battle.net app while WoW is running in another session.
    if not (BNGetFriendIndex and battleNet.GetFriendNumGameAccounts and battleNet.GetFriendGameAccountInfo) then return end
    local index = BNGetFriendIndex(accountID)
    if (issecretvalue and issecretvalue(index)) or type(index) ~= "number" or index < 1 then return end
    local count = battleNet.GetFriendNumGameAccounts(index)
    if (issecretvalue and issecretvalue(count)) or type(count) ~= "number" then return end
    local target
    for slot = 1, count do
        local candidate = currentWoWCharacter(battleNet.GetFriendGameAccountInfo(index, slot))
        if candidate then
            if target and target ~= candidate then return end -- No single character to prefer.
            target = candidate
        end
    end
    return target
end

function addon.SendBattleNetWhisper(accountID, text)
    local send = (C_BattleNet and C_BattleNet.SendWhisper) or BNSendWhisper
    if not send then return false end
    return send(accountID, text)
end

local function createInput(layoutFrame)
    local sendChatMessage = C_ChatInfo and C_ChatInfo.SendChatMessage
    if not sendChatMessage then return end

    -- Parent to the layout so the composer works while its chat window is minimized.
    local input = CreateFrame("EditBox", nil, layoutFrame, "InputBoxTemplate")
    input:SetFrameStrata("DIALOG")
    input:SetHeight(26)
    input:SetAutoFocus(false)
    input:SetMultiLine(false)
    -- Match Blizzard's total and visible limits so hyperlink markup doesn't eat the text budget.
    input:SetMaxBytes(MAX_INPUT_BYTES)
    input:SetVisibleTextByteLimit(MAX_VISIBLE_INPUT_BYTES)
    input:Hide()


    input:SetScript("OnEscapePressed", closeInput)
    input:SetScript("OnEditFocusGained", function(self)
        activeInput, lastDestination, battleNetDraft = self, targets[self], nil
    end)
    input:SetScript("OnEditFocusLost", function(self)
        if activeInput == self then activeInput, pendingShortcutEcho, battleNetDraft = nil, nil, nil end
        self:Hide()
    end)
    input:SetScript("OnTextChanged", function(self, userInput)
        if not userInput then return end
        local text = self:GetText()
        local echo = pendingShortcutEcho
        pendingShortcutEcho = nil
        if echo and echo.input == self and echo.frameTime == GetTime() and text == echo.duplicatedText then
            self:SetText(echo.text)
            self:SetCursorPosition(echo.cursor)
            return
        end
        -- Route after the space is inserted, so it cannot land in the destination box.
        if text:find("^/%S+ $") then routeCommand(self, text) end
    end)
    input:SetScript("OnTabPressed", function(self)
        local text = self:GetText()
        if text:sub(1, 1) == "/" then
            routeCommand(self, trimTrailing(text))
        else
            local index = targets[self].index
            for step = 1, #destinations - 1 do
                local destination = destinations[(index + step - 1) % #destinations + 1]
                if destination.isAvailable() and not destination.isHidden() then
                    openInput(destination, text, self:GetCursorPosition())
                    break
                end
            end
        end
    end)
    input:SetScript("OnEnterPressed", function(self)
        local text = self:GetText()
        local draft = activeInput == self and battleNetDraft
        local battleNet = draft and (text:sub(1, #draft.prefix) == draft.prefix or text == draft.prefix:sub(1, -2))
        if battleNet then text = text:sub(#draft.prefix + 1) end
        text = text:match("^%s*(.-)%s*$")
        if text == "" then
            closeInput(self)
        elseif not battleNet and text:sub(1, 1) == "/" then
            if routeCommand(self, text) then return end
            local ok, submitted = pcall(submitSlashCommand, text)
            if ok and submitted then
                closeInput(self)
            else
                showError("StackChat: Could not run the command. Try the stock chat box.")
            end
        elseif draft and not battleNet then
            showError("StackChat: Keep the Battle.net address in the draft or enter a new whisper command.")
        else
            local channel = targets[self].channel
            local ok, result, sendError = pcall(function()
                if battleNet then
                    if resolveBattleNetAccount(draft.name) ~= draft.accountID then
                        return false, "StackChat: This Battle.net contact is not available to whisper."
                    end
                    return addon.SendBattleNetWhisper(draft.accountID, text)
                end
                if channel.sendMessage then return channel.sendMessage(text) end
                if not channel.getTarget then return sendChatMessage(text, channel.sendType) end
                local target = channel.getTarget()
                if not target or target <= 0 then return false end
                return sendChatMessage(text, channel.sendType, nil, target)
            end)
            if ok and result ~= false then
                closeInput(self)
            else
                showError(sendError or "StackChat: Could not send the message. Try the stock chat box.")
            end
        end
    end)
    return input
end

function addon.CreateSharedChatInput(layoutFrame)
    return createInput(layoutFrame)
end

function addon.CreateChatInput(layoutFrame, channel, shared, isHidden, isAvailable)
    if not channel.sendType then return end
    local input = createInput(layoutFrame)
    if not input then return end
    local destination = {
        index = #destinations + 1, channel = channel, isAvailable = isAvailable, isHidden = isHidden,
        sharedInput = shared.input, selectShared = shared.selectInput,
        getInput = function() return isHidden() and shared.input or input end,
    }
    targets[input] = destination
    destinations[destination.index] = destination
    for command, prefix in pairs(channel.commands or {}) do
        commandRoutes[command] = { destination = destination, prefix = prefix }
    end
    local function updateInput()
        if not activeInput or targets[activeInput] ~= destination then return end
        if not isAvailable() then
            closeInput(activeInput)
        elseif activeInput ~= destination.getInput() then
            openInput(destination, activeInput:GetText(), activeInput:GetCursorPosition(), battleNetDraft)
        end
    end
    local function unregister()
        closeInput(input)
        targets[input] = nil
        if shared.input and targets[shared.input] == destination then
            closeInput(shared.input)
            targets[shared.input] = nil
        end
        if lastDestination == destination then lastDestination = nil end
        for command in pairs(channel.commands or {}) do
            if commandRoutes[command] and commandRoutes[command].destination == destination then commandRoutes[command] = nil end
        end
        table.remove(destinations, destination.index)
        for i = destination.index, #destinations do destinations[i].index = i end
    end
    return input, updateInput, destination, unregister
end
function addon.RegisterChatInputBindings(options, whispers, fallbackChats)
    if #destinations == 0 then return end
    local function fallbackDestination()
        for _, chat in ipairs(fallbackChats) do
            if chat.destination and chat.destination.isAvailable() then return chat.destination end
        end
    end
    if whispers then commandRoutes["/r"] = { getDestination = whispers.reply, prefix = "" } end
    if ChatFrameUtil then
        wrapLinkInsertion(ChatFrameUtil, "InsertLink")
        local whisper = commandRoutes["/w"]
        local function openTell(name, message, accountID)
            local destination, text, draft
            if whispers then
                destination, text = whispers.tell(name, accountID), message
            elseif whisper then
                destination = whisper.destination
                local prefix = (SLASH_WHISPER1 or "/w") .. " " .. name .. " "
                text = prefix .. message
                -- Show the address without asking the slash parser to guess an account from a name.
                if accountID then draft = { name = name, prefix = prefix, accountID = accountID } end
            end
            if not (destination and destination.isAvailable()) then return false end
            openInput(destination, text, #text, draft)
            return true
        end
        local sendTellWithMessage = ChatFrameUtil.SendTellWithMessage
        if type(sendTellWithMessage) == "function" then
            -- Group Finder and other player menus call SendTell, which delegates here.
            ChatFrameUtil.SendTellWithMessage = function(name, message, chatFrame, ...)
                if options.hideStockChat and publicString(name) and not (issecretvalue and issecretvalue(message))
                    and type(message) == "string" and openTell(name, message) then return end
                -- A StackChat menu owner has no stock edit box to activate.
                if chatLinkFrames[chatFrame] then chatFrame = nil end
                return sendTellWithMessage(name, message, chatFrame, ...)
            end
        end
        local sendBNetTell = ChatFrameUtil.SendBNetTell
        if type(sendBNetTell) == "function" then
            -- Friends menus use a separate entry point for Battle.net accounts.
            ChatFrameUtil.SendBNetTell = function(name, ...)
                if options.hideStockChat and publicString(name) then
                    local accountID = resolveBattleNetAccount(name)
                    if accountID then
                        local character = resolveBattleNetCharacter(accountID)
                        if not (issecretvalue and issecretvalue(character)) then
                            local hasCharacter = publicString(character)
                            if openTell(hasCharacter and character or name, "", not hasCharacter and accountID or nil) then
                                return
                            end
                        end
                    end
                end
                return sendBNetTell(name, ...)
            end
        end
    end
    wrapLinkInsertion(_G, "ChatEdit_InsertLink")

    local binding = CreateFrame("Button", "StackChatOpenChatButton", UIParent)
    -- Focus the input on key-down so it can accept typing before key-up.
    binding:RegisterForClicks("LeftButtonDown", "RightButtonDown", "MiddleButtonDown")
    binding:SetScript("OnClick", function(_, button)
        pendingShortcutEcho = nil
        local character = button == "RightButton" and "/" or button == "MiddleButton" and "r" or nil
        if activeInput then
            -- Keep typed text if an override wins over native edit-box input.
            if character then activeInput:Insert(character) end
        elseif button == "MiddleButton" then
            if not routeCommand(nil, "/r", true) then
                local destination = fallbackDestination()
                if destination then openInput(destination) end
            end
        else
            local destination = lastDestination
            if not destination or not destination.isAvailable() or isHiddenWhisper(destination) then
                destination = fallbackDestination()
            end
            if destination then openInput(destination, character, character and 1) end
        end
        -- WoW can also deliver the binding's character as text input in the same frame.
        if character and activeInput then
            local text, cursor = activeInput:GetText(), activeInput:GetCursorPosition()
            pendingShortcutEcho = {
                input = activeInput, frameTime = GetTime(), text = text, cursor = cursor,
                duplicatedText = text:sub(1, cursor) .. character .. text:sub(cursor + 1),
            }
        end
    end)

    local function updateBinding(self)
        if InCombatLockdown() then
            self:RegisterEvent("PLAYER_REGEN_ENABLED")
            return
        end
        self:UnregisterEvent("PLAYER_REGEN_ENABLED")
        ClearOverrideBindings(self)
        -- Only replace the stock actions on Enter and /, not custom keybinds.
        if GetBindingAction("ENTER", true) == "OPENCHAT" then
            SetOverrideBindingClick(self, false, "ENTER", self:GetName(), "LeftButton")
        end
        if GetBindingAction("/", true) == "OPENCHATSLASH" then
            SetOverrideBindingClick(self, false, "/", self:GetName(), "RightButton")
        end
        if commandRoutes["/r"] and GetBindingAction("R", true) == "REPLY" then
            SetOverrideBindingClick(self, false, "R", self:GetName(), "MiddleButton")
        end
    end

    binding:RegisterEvent("PLAYER_LOGIN")
    binding:RegisterEvent("UPDATE_BINDINGS")
    binding:SetScript("OnEvent", updateBinding)
    if IsLoggedIn() then updateBinding(binding) end
end
