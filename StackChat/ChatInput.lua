local _, addon = ...

local MAX_VISIBLE_INPUT_BYTES, MAX_INPUT_BYTES = 255, 1280
local destinations, commandRoutes, targets = {}, {}, {}
local activeInput, lastDestination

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

function addon.EnableChatLinks(frame)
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
        if not SetItemRef or (issecretvalue and (issecretvalue(link) or issecretvalue(text))) then return end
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
    if activeInput == input then activeInput = nil end
end

local function openInput(destination, text, cursor)
    local input = destination.getInput()
    if activeInput and activeInput ~= input then closeInput(activeInput) end
    targets[input] = destination
    if input == destination.sharedInput then destination.selectShared(destination.channel) end
    if text ~= nil then input:SetText(text) end
    input:Show()
    input:SetFocus()
    if cursor ~= nil then input:SetCursorPosition(cursor) end
    activeInput, lastDestination = input, destination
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

local function routeCommand(input, text)
    local command = text:lower()
    local route = commandRoutes[command] or commandRoutes[(command:gsub(" $", ""))]
    if not route or not route.destination.isAvailable() then return false end
    local prefix, errorText = route.prefix
    if type(prefix) == "function" then
        prefix, errorText = prefix()
    elseif input and targets[input] == route.destination and prefix ~= "" then
        -- A fixed nonempty prefix is already present in the destination box.
        return false
    end
    if prefix then
        openInput(route.destination, prefix, #prefix)
    elseif errorText then
        showError(errorText)
    end
    return true
end

local function trimTrailing(text)
    return text:gsub("%s+$", "")
end

local function createInput(layoutFrame)
    local sendChatMessage = C_ChatInfo and C_ChatInfo.SendChatMessage
    if not sendChatMessage then return end

    -- Parent to the layout so the composer works while its chat window is hidden.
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
        activeInput, lastDestination = self, targets[self]
    end)
    input:SetScript("OnEditFocusLost", function(self)
        if activeInput == self then activeInput = nil end
        self:Hide()
    end)
    input:SetScript("OnTextChanged", function(self, userInput)
        if not userInput then return end
        -- Route after the space is inserted, so it cannot land in the destination box.
        local text = self:GetText()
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
                if destination.isAvailable() then
                    openInput(destination, text, self:GetCursorPosition())
                    break
                end
            end
        end
    end)
    input:SetScript("OnEnterPressed", function(self)
        local text = self:GetText():match("^%s*(.-)%s*$")
        if text == "" then
            closeInput(self)
        elseif text:sub(1, 1) == "/" then
            if routeCommand(self, text) then return end
            local ok, submitted = pcall(submitSlashCommand, text)
            if ok and submitted then
                closeInput(self)
            else
                showError("StackChat: Could not run the command. Try the stock chat box.")
            end
        else
            local channel = targets[self].channel
            local ok, result, sendError = pcall(function()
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

function addon.CreateChatInput(layoutFrame, channel, shared, isMinimized, isAvailable)
    if not channel.sendType then return end
    local input = createInput(layoutFrame)
    if not input then return end
    local destination = {
        index = #destinations + 1, channel = channel, isAvailable = isAvailable,
        sharedInput = shared.input, selectShared = shared.selectInput,
        getInput = function() return isMinimized() and shared.input or input end,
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
            openInput(destination, activeInput:GetText(), activeInput:GetCursorPosition())
        end
    end
    return input, updateInput
end
function addon.RegisterChatInputBindings(options)
    -- The first registered destination is Local, the default for Enter and /.
    local defaultDestination = destinations[1]
    if not defaultDestination then return end
    if ChatFrameUtil then
        wrapLinkInsertion(ChatFrameUtil, "InsertLink")
        local sendTellWithMessage = ChatFrameUtil.SendTellWithMessage
        local whisper = commandRoutes["/w"]
        if whisper and type(sendTellWithMessage) == "function" then
            -- Group Finder and other player menus call SendTell, which delegates here.
            -- Bypass stock edit-box activation while the stock chat is hidden.
            ChatFrameUtil.SendTellWithMessage = function(name, message, chatFrame, ...)
                local destination = whisper.destination
                if options.hideStockChat and destination.isAvailable()
                    and not (issecretvalue and (issecretvalue(name) or issecretvalue(message)))
                    and type(name) == "string" and name ~= "" and type(message) == "string" then
                    local draft = (SLASH_WHISPER1 or "/w") .. " " .. name .. " " .. message
                    openInput(destination, draft, #draft)
                    return
                end
                -- A StackChat menu owner has no stock edit box to activate.
                if chatLinkFrames[chatFrame] then chatFrame = nil end
                return sendTellWithMessage(name, message, chatFrame, ...)
            end
        end
    end
    wrapLinkInsertion(_G, "ChatEdit_InsertLink")

    local binding = CreateFrame("Button", "StackChatOpenChatButton", UIParent)
    binding:RegisterForClicks("LeftButtonUp", "RightButtonUp", "MiddleButtonUp")
    binding:SetScript("OnClick", function(_, button)
        if activeInput then
            -- Keep typed text if an override wins over native edit-box input.
            if button == "RightButton" then activeInput:Insert("/") end
            if button == "MiddleButton" then activeInput:Insert("r") end
            return
        end
        if button == "RightButton" then
            openInput(defaultDestination, "/", 1)
        elseif button == "MiddleButton" then
            routeCommand(nil, "/r")
        else
            local destination = lastDestination and lastDestination.isAvailable() and lastDestination or defaultDestination
            openInput(destination)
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
