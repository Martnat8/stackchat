local _, addon = ...

local INPUT_GAP, INPUT_LABEL_WIDTH = 6, 96
local FADE_IN_SECONDS, FADE_OUT_SECONDS = 0.3, 2
local TOAST_TIMEOUT = addon.DEFAULT_WINDOW_SECONDS
local TITLE_GAP, TOAST_TITLE_GAP, TOAST_HEADER_GAP = 5, 4, 2
local CHAT_BACKGROUND_ALPHA = 0.20

local WHISPER_ROWS, WHISPER_ROW_HEIGHT = 8, 27

local function createWhisperPicker(chats, formatDate)
    local frame = CreateFrame("Frame", "StackChatHiddenWhispers", UIParent, "BasicFrameTemplate")
    frame:SetSize(442, 82 + WHISPER_ROWS * WHISPER_ROW_HEIGHT)
    frame:SetPoint("CENTER")
    frame:SetFrameStrata("DIALOG")
    frame:SetClampedToScreen(true)
    frame:EnableMouse(true)
    frame:EnableMouseWheel(true)
    frame:Hide()
    if UISpecialFrames then table.insert(UISpecialFrames, "StackChatHiddenWhispers") end

    local function label(owner, text, point, x, y, font)
        local field = owner:CreateFontString(nil, "ARTWORK", font or "GameFontNormalSmall")
        field:SetPoint(point, owner, point, x, y)
        field:SetText(text)
        return field
    end
    label(frame, "Whispers", "TOP", 0, -5, "GameFontNormal")
    label(frame, "Contact", "TOPLEFT", 18, -32)
    label(frame, "Last message", "TOPLEFT", 236, -32)
    local empty = label(frame, "No hidden whispers", "CENTER", 0, 0, "GameFontHighlight")
    local pageLabel = label(frame, "", "BOTTOM", 0, 14)

    local function pagingButton(text, point, x)
        local button = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
        button:SetPoint(point, frame, point, x, 9)
        button:SetSize(84, 23)
        button:SetText(text)
        return button
    end
    local previous = pagingButton("Previous", "BOTTOMLEFT", 14)
    local nextPage = pagingButton("Next", "BOTTOMRIGHT", -14)
    local rows, entries, page = {}, {}, 1
    for i = 1, WHISPER_ROWS do
        local row = CreateFrame("Button", nil, frame)
        row:SetPoint("TOPLEFT", frame, "TOPLEFT", 14, -48 - (i - 1) * WHISPER_ROW_HEIGHT)
        row:SetSize(414, WHISPER_ROW_HEIGHT)
        row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
        local name = label(row, "", "LEFT", 4, 0, "GameFontHighlight")
        name:SetWidth(212)
        name:SetJustifyH("LEFT")
        name:SetWordWrap(false)
        local day = label(row, "", "LEFT", 222, 0, "GameFontHighlightSmall")
        local item = { row = row, name = name, day = day }
        rows[i] = item
        row:SetScript("OnClick", function()
            frame:Hide()
            item.chat.openWhisper()
        end)
        local delete = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
        delete:SetPoint("RIGHT", row, "RIGHT", -5, 0)
        delete:SetSize(62, 22)
        delete:SetText(DELETE or "Delete")
        delete:SetScript("OnClick", function()
            local chat = item.chat
            StaticPopup_ShowCustomGenericConfirmation({
                text = "Delete the whisper chat with %s and its StackChat history?",
                text_arg1 = chat.title,
                acceptText = DELETE or "Delete",
                cancelText = CANCEL or "Cancel",
                showAlert = true,
                callback = chat.deleteWhisper,
            })
        end)
    end

    local function draw()
        local pages = math.max(1, math.ceil(#entries / WHISPER_ROWS))
        page = math.max(1, math.min(page, pages))
        for i, item in ipairs(rows) do
            local chat = entries[(page - 1) * WHISPER_ROWS + i]
            item.chat = chat
            if chat then
                local day = chat.whisperLayout.lastMessageDate
                item.name:SetText(chat.title)
                item.day:SetText(day and formatDate(day) or "—")
            end
            item.row:SetShown(chat ~= nil)
        end
        empty:SetShown(#entries == 0)
        pageLabel:SetText(pages > 1 and ("%d / %d"):format(page, pages) or "")
        previous:SetShown(pages > 1)
        nextPage:SetShown(pages > 1)
        previous:SetEnabled(page > 1)
        nextPage:SetEnabled(page < pages)
    end
    previous:SetScript("OnClick", function() page = page - 1; draw() end)
    nextPage:SetScript("OnClick", function() page = page + 1; draw() end)
    frame:SetScript("OnMouseWheel", function(_, delta) page = page + (delta > 0 and -1 or 1); draw() end)

    local function refresh()
        entries = {}
        for _, chat in ipairs(chats) do
            if chat.isWhisperHidden and chat.isWhisperHidden() then entries[#entries + 1] = chat end
        end
        table.sort(entries, function(a, b)
            local ad, bd = a.whisperLayout.lastMessageDate or 0, b.whisperLayout.lastMessageDate or 0
            if ad ~= bd then return ad > bd end
            if a.title ~= b.title then return a.title < b.title end
            return a.registrationIndex < b.registrationIndex
        end)
        draw()
    end
    frame:SetScript("OnShow", function() page = 1; refresh() end)
    return frame, refresh
end

function addon.CreateMinimizedChat(stack, global, padding, formatDate)
    local host = CreateFrame("Frame", nil, UIParent)
    local toast = CreateFrame("Frame", nil, host)
    toast:SetAllPoints()
    local background = host:CreateTexture(nil, "BACKGROUND")
    background:SetColorTexture(0, 0, 0, 1)
    background:SetAlpha(0)
    local text = toast:CreateFontString(nil, "ARTWORK", "ChatFontNormal")
    local sourceTitle = toast:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    sourceTitle:SetPoint("TOPLEFT", toast, "TOPLEFT", padding, -padding)
    sourceTitle:SetPoint("TOPRIGHT", toast, "TOPRIGHT", -padding, -padding)
    sourceTitle:SetJustifyH("LEFT")
    sourceTitle:SetWordWrap(false)
    local titleHeight = math.ceil(sourceTitle:GetLineHeight())
    sourceTitle:SetHeight(titleHeight)
    local bottomPadding = math.floor(padding / 3 + 0.5)
    local toastChrome = titleHeight + TOAST_TITLE_GAP + padding + bottomPadding
    text:SetPoint("TOPLEFT", sourceTitle, "BOTTOMLEFT", 0, -TOAST_TITLE_GAP)
    text:SetPoint("BOTTOMRIGHT", toast, "BOTTOMRIGHT", -padding, bottomPadding)
    text:SetJustifyH("LEFT")
    text:SetJustifyV("TOP")
    text:SetNonSpaceWrap(true)
    toast:Hide()

    -- Measure wrapped text separately so the animated display height never limits the measurement.
    local metrics = host:CreateFontString(nil, "ARTWORK", "ChatFontNormal")
    metrics:SetNonSpaceWrap(true)
    metrics:Hide()
    local lineHeight

    local inputHost = CreateFrame("Frame", nil, UIParent)
    local shared = { input = addon.CreateSharedChatInput(inputHost) }
    local label = inputHost:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    label:SetWidth(INPUT_LABEL_WIDTH - INPUT_GAP)
    label:SetHeight(26)
    label:SetJustifyH("LEFT")
    label:SetPoint("TOPLEFT", inputHost, "TOPLEFT", INPUT_GAP, -INPUT_GAP)
    label:Hide()
    if shared.input then
        shared.input:SetPoint("TOPLEFT", inputHost, "TOPLEFT", INPUT_LABEL_WIDTH, -INPUT_GAP)
        shared.input:SetPoint("TOPRIGHT", inputHost, "TOPRIGHT", -INPUT_GAP, -INPUT_GAP)
        shared.input:HookScript("OnShow", function() label:Show(); stack:Invalidate() end)
        shared.input:HookScript("OnHide", function() label:Hide(); stack:Invalidate() end)
    end
    shared.selectInput = function(channel) label:SetText(channel.title) end

    local header = CreateFrame("Frame", nil, host)
    header:Hide()
    local dropdown = CreateFrame("DropdownButton", nil, header)
    local icon = dropdown:CreateTexture(nil, "OVERLAY")
    icon:SetAllPoints()
    icon:SetTexture("Interface\\ChatFrame\\ChatFrameExpandArrow")
    icon:SetRotation(-math.pi / 2)
    local title = header:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    title:SetText("Shared")


    local chats, whisperPicker, refreshWhisperPicker = {}
    local function showWhispers()
        if not whisperPicker then whisperPicker, refreshWhisperPicker = createWhisperPicker(chats, formatDate) end
        whisperPicker:Show()
    end
    function shared.refreshWhispers()
        if whisperPicker and whisperPicker:IsShown() then refreshWhisperPicker() end
    end
    function shared.updateHeader(closeMenu)
        if closeMenu and dropdown:IsMenuOpen() then dropdown:CloseMenu() end
        local show = false
        for _, chat in ipairs(chats) do
            if chat.isMinimized() or (chat.isWhisperHidden and chat.isWhisperHidden()) then show = true; break end
        end
        if header:IsShown() ~= show then
            header:SetShown(show)
            stack:Invalidate()
        end
        shared.refreshWhispers()
    end
    function shared.addChat(chat)
        chats[#chats + 1] = chat
        shared.updateHeader()
    end
    dropdown:SetupMenu(function(_, description)
        description:CreateTitle("Open")
        local hasWhispers, hasMinimized
        for _, chat in ipairs(chats) do
            if chat.isWhisperHidden then
                hasWhispers = hasWhispers or chat.isWhisperHidden()
            elseif chat.isMinimized() then
                description:CreateButton(chat.title, chat.restore)
                hasMinimized = true
            end
        end
        if hasWhispers then description:CreateButton("Whispers", showWhispers) end
        if not hasMinimized then return end

        description:CreateDivider()
        description:CreateTitle("Notify")
        for _, chat in ipairs(chats) do
            if not chat.isWhisperHidden and chat.isMinimized() then
                local label = chat.title
                if chat.getHiddenMessageMode() ~= "notification" then
                    label = "|cff808080" .. label .. "|r"
                end
                description:CreateButton(label, chat.toggleNotification)
            end
        end
    end)
    -- The intrinsic dropdown owns left-click; a second toggle on release closes it immediately.
    dropdown:RegisterForClicks("RightButtonUp")
    dropdown:SetScript("OnClick", function(self, button)
        if button == "RightButton" then
            MenuUtil.CreateContextMenu(self, function(_, description)
                description:CreateButton(stack:IsAdjusting() and "Lock" or "Unlock", function() stack:ToggleAdjust() end)
            end)
        end
    end)
    header:SetScript("OnHide", function() dropdown:CloseMenu() end)
    function shared.placeButton()
        local right = global.buttonCorner:sub(-5) == "RIGHT"
        dropdown:ClearAllPoints()
        local edge = right and "RIGHT" or "LEFT"
        dropdown:SetPoint(edge, header, edge)
        title:ClearAllPoints()
        title:SetPoint(right and "RIGHT" or "LEFT", dropdown, right and "LEFT" or "RIGHT", right and -TITLE_GAP or TITLE_GAP, 0)

        local below = global.buttonCorner:sub(1, 5) == "BELOW"
        background:ClearAllPoints()
        background:SetPoint("TOPLEFT", below and host or header, "TOPLEFT")
        background:SetPoint("BOTTOMRIGHT", below and header or host, "BOTTOMRIGHT")
    end
    shared.placeButton()

    local titleR, titleG, titleB = title:GetTextColor()
    local queue, first, last = {}, 1, 0
    local current, shownAt, fadeInAt, fadeStart
    local setBorder = addon.CreateChatBorder()
    addon.EnableChatLinks(toast, function() return current and current.owner.printSystem end)
    local lastArrival, recentGap, olderGap, arrivalInterval
    local function setOpacity(alpha)
        toast:SetAlpha(alpha)
        background:SetAlpha(alpha * CHAT_BACKGROUND_ALPHA)
    end
    local function showNext(now)
        local previous = current
        current = queue[first]
        sourceTitle:SetText(current and current.owner.title or "")
        if not current then
            first, last = 1, 0
            setOpacity(0)
            setBorder()
            toast:Hide()
            title:SetTextColor(titleR, titleG, titleB)
        else
            queue[first], first = nil, first + 1
            shownAt = now
            if not previous then
                fadeInAt = now
                setOpacity(0)
            elseif fadeStart then
                -- A new alert during fade-out brightens from its current opacity.
                fadeInAt = now - toast:GetAlpha() * FADE_IN_SECONDS
            end
            shared.refresh()
            toast:Show()
            title:SetTextColor(1, 1, 0.65)
        end
        fadeStart = nil
        stack:Invalidate()
    end

    local font, _, flags = ChatFontNormal:GetFont()
    function shared.refresh()
        text:SetFont(font, global.fontSize, flags)
        metrics:SetFont(font, global.fontSize, flags)
        lineHeight = math.ceil(metrics:GetLineHeight())
        local iconSize = lineHeight + padding
        dropdown:SetSize(iconSize, iconSize)
        if current then
            local message, r, g, b = current.format()
            metrics:SetText(message)
            text:SetText(message)
            text:SetTextColor(r, g, b)
            setBorder(toast, r, g, b)
        else
            text:SetText("")
        end
        stack:Invalidate()
    end

    local function recordArrival(now)
        if lastArrival then
            local gap = now - lastArrival
            if gap >= TOAST_TIMEOUT then
                -- A quiet period starts a fresh estimate instead of skewing the next burst.
                recentGap, olderGap, arrivalInterval = nil, nil, nil
            else
                -- Average the last three gaps: smooth short bursts without holding on to an old rate.
                if olderGap then
                    arrivalInterval = (gap + recentGap + olderGap) / 3
                elseif recentGap then
                    arrivalInterval = (gap + recentGap) / 2
                else
                    arrivalInterval = gap
                end
                olderGap, recentGap = recentGap, gap
            end
        end
        lastArrival = now
    end

    function shared.enqueue(owner, format)
        local now = GetTime()
        recordArrival(now)
        last = last + 1
        queue[last] = { owner = owner, format = format }
        if not current or fadeStart then showNext(now) end
    end

    function shared.remove(owner)
        local write = first
        for i = first, last do
            local item = queue[i]
            queue[i] = nil
            if item.owner ~= owner then
                queue[write], write = item, write + 1
            end
        end
        last = write - 1
        if current and current.owner == owner then showNext(GetTime()) end
    end

    function shared.removeChat(chat)
        shared.remove(chat)
        for i, candidate in ipairs(chats) do
            if candidate == chat then table.remove(chats, i); break end
        end
        shared.updateHeader(true)
    end

    toast:SetScript("OnUpdate", function()
        if not current then return end
        local now = GetTime()
        local opacity = math.min(1, (now - fadeInAt) / FADE_IN_SECONDS)
        if not fadeStart then
            local deadline = shownAt + math.min(TOAST_TIMEOUT, arrivalInterval or TOAST_TIMEOUT)
            if now < deadline or first <= last then
                setOpacity(opacity)
            end
            if now < deadline then return end
            if first <= last then
                -- Advance at most one message per frame, even for simultaneous arrivals.
                showNext(now)
                return
            end
            fadeStart = deadline
        end

        local fade = (now - fadeStart) / FADE_OUT_SECONDS
        if fade >= 1 then
            showNext(now)
        else
            setOpacity(opacity * (1 - fade))
        end
    end)

    local function addSharedRow(key, frame, group, getMinimum, getWanted, gapBefore)
        stack:AddRow({
            key = key,
            group = group,
            gapBefore = gapBefore,
            measure = function(width)
                local minimum = getMinimum()
                local wanted = minimum > 0 and getWanted and getWanted(width, minimum) or minimum
                return 0, 0, minimum, wanted, minimum == 0
            end,
            minimumHeight = getMinimum,
            place = function(container, width, y, height)
                frame:ClearAllPoints()
                frame:SetPoint("TOPLEFT", container, "TOPLEFT", 0, -y)
                frame:SetSize(width, math.max(1, height))
            end,
        })
    end
    addSharedRow("minimizedTools", host, function()
        -- The Shared header is group 0. Match the usual window-to-button order.
        return global.buttonCorner:sub(1, 5) == "BELOW" and -1 or 0.5
    end, function()
        return current and lineHeight + toastChrome or 0
    end, function(width, minimum)
        metrics:SetWidth(math.max(1, width - 2 * padding))
        local height = metrics:GetStringHeight()
        if issecretvalue and issecretvalue(height) then height = lineHeight * 3 end
        return math.max(minimum, math.min(stack:GetMaxHeight(), math.ceil(height) + toastChrome))
    end)
    addSharedRow("minimizedInput", inputHost, function() return 1 end, function()
        return shared.input and shared.input:IsShown() and shared.input:GetHeight() + INPUT_GAP + 2 or 0
    end)
    addSharedRow("minimizedHeader", header, function() return 0 end, function()
        return header:IsShown() and math.max(dropdown:GetHeight(), title:GetStringHeight() + 4) or 0
    end, nil, function(previous)
        if previous.key == "minimizedTools" then return TOAST_HEADER_GAP end
    end)
    function shared.getHeaderPosition()
        local top = header:GetTop()
        return header:GetLeft(), top and top - header:GetHeight() / 2
    end
    shared.refresh()
    return shared
end
