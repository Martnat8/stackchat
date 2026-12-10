local _, addon = ...

addon.DEFAULT_WINDOW_SECONDS = 10
local VISIBILITY_TIMEOUTS = {
    { "2s", 2 }, { "5s", 5 }, { "10s", 10 }, { "30s", 30 }, { "1m", 60 }, { "2m", 120 },
}
local MIN_BORDER_SPEED, MAX_BORDER_SPEED, BORDER_SPEED_STEP = 0.05, 0.75, 0.01
local MAX_BORDER_RADIUS = 24

local function sliderValue(value, fallback, minimum, maximum, step)
    if type(value) ~= "number" or not (value > -math.huge and value < math.huge) then return fallback end
    value = math.max(minimum, math.min(maximum, value))
    if value == minimum or value == maximum then return value end
    return minimum + math.floor((value - minimum) / step + 0.5) * step
end

function addon.InitializeChatBorderSettings(options)
    options.chatBorderSpeed = sliderValue(options.chatBorderSpeed, MAX_BORDER_SPEED,
        MIN_BORDER_SPEED, MAX_BORDER_SPEED, BORDER_SPEED_STEP)
    options.chatBorderRadius = sliderValue(options.chatBorderRadius, 8, 0, MAX_BORDER_RADIUS, 1)
    if options.chatBorderEasing ~= "ease-out" then options.chatBorderEasing = "ease-in-out" end
end

function addon.NormalizeVisibilityTimeout(seconds)
    if type(seconds) ~= "number" or not (seconds > -math.huge and seconds < math.huge) then return end
    -- Older settings allowed any number of seconds. Select the nearest preset (lower on a tie).
    for i = 1, #VISIBILITY_TIMEOUTS - 1 do
        local lower, upper = VISIBILITY_TIMEOUTS[i][2], VISIBILITY_TIMEOUTS[i + 1][2]
        if seconds <= (lower + upper) / 2 then return lower end
    end
    return VISIBILITY_TIMEOUTS[#VISIBILITY_TIMEOUTS][2]
end
local function addDropdown(panel, anchor, label, choices, get, set, x, y)
    local title = panel:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    title:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", x or 0, y or -16)
    title:SetText(label)
    local dropdown = CreateFrame("DropdownButton", nil, panel, "WowStyle1DropdownTemplate")
    dropdown:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -8)
    dropdown:SetWidth(150)
    dropdown:SetupMenu(function(_, description)
        local function selected(value) return get() == value end
        for _, choice in ipairs(choices) do
            description:CreateRadio(choice[1], selected, set, choice[2])
        end
    end)
    return dropdown
end

local function addCheckButton(panel, anchor, text, compact)
    local button = CreateFrame("CheckButton", nil, panel, "UICheckButtonTemplate")
    if compact then button:SetSize(24, 24) end
    button:SetPoint("TOPLEFT", anchor, anchor == panel and "TOPLEFT" or "BOTTOMLEFT", 0, compact and -4 or -12)
    local label = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    label:SetPoint("LEFT", button, "RIGHT", 4, 0)
    label:SetText(text)
    return button
end

local function addStepper(panel, anchor, label, get, set, minimum, maximum)
    local row = CreateFrame("Frame", nil, panel)
    row:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -12)
    row:SetSize(380, 24)
    local caption = row:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    caption:SetPoint("LEFT")
    caption:SetText(label)
    local decrease = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
    decrease:SetPoint("LEFT", caption, "RIGHT", 8, 0)
    decrease:SetSize(28, 24)
    decrease:SetText("-")
    local valueText = row:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    valueText:SetPoint("LEFT", decrease, "RIGHT", 4, 0)
    valueText:SetWidth(32)
    valueText:SetJustifyH("CENTER")
    local increase = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
    increase:SetPoint("LEFT", valueText, "RIGHT", 4, 0)
    increase:SetSize(28, 24)
    increase:SetText("+")

    local function refresh()
        local value = get()
        valueText:SetText(tostring(value))
        decrease:SetEnabled(value > minimum)
        increase:SetEnabled(value < maximum)
    end
    local function change(delta)
        local value = get() + delta
        if value < minimum or value > maximum then return end
        set(value)
        refresh()
    end
    decrease:SetScript("OnClick", function() change(-1) end)
    increase:SetScript("OnClick", function() change(1) end)
    refresh()
    return row, refresh
end

local function createPanel(titleText)
    local panel = CreateFrame("Frame")
    local title = panel:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 16, -16)
    title:SetText(titleText)
    return panel, title
end

function addon.RegisterGlobalSettings(addonName, options, controls, minSize, maxSize)
    local panel, title = createPanel(addonName)
    local hideStockChat = addCheckButton(panel, title, "Hide stock WoW chat")
    hideStockChat:SetScript("OnClick", function(self)
        options.hideStockChat = not not self:GetChecked()
        controls.setStockChatHidden(options.hideStockChat)
    end)
    local separateWhispers = addCheckButton(panel, hideStockChat, "Separate whispers by player (requires UI reload)")
    separateWhispers:SetChecked(options.separateWhispers)
    separateWhispers:SetScript("OnClick", function(self)
        options.separateWhispers = not not self:GetChecked()
    end)
    local showLastNames = addCheckButton(panel, separateWhispers, "Show player last names")
    showLastNames:SetChecked(options.showLastNames)
    showLastNames:SetScript("OnClick", function(self)
        options.showLastNames = not not self:GetChecked()
        controls.refreshHistories()
    end)
    local font, refreshFont = addStepper(panel, showLastNames, "Font size", function() return options.fontSize end,
        function(value)
            options.fontSize = value
            controls.applyFontSize()
        end, minSize, maxSize)
    local corner = addDropdown(panel, font, "Chat button position", {
        { "Above left", "ABOVELEFT" }, { "Above right", "ABOVERIGHT" },
        { "Below left", "BELOWLEFT" }, { "Below right", "BELOWRIGHT" },
    }, function() return options.buttonCorner end, function(value)
        options.buttonCorner = value
        controls.placeButtons()
    end)
    local pin = addDropdown(panel, corner, "Stack pinning", {
        { "Top", "top" }, { "Bottom", "bottom" }, { "Middle", "middle" },
    }, controls.getPin, controls.setPin)
    local limitLabel = panel:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    limitLabel:SetPoint("TOPLEFT", pin, "BOTTOMLEFT", 0, -16)
    limitLabel:SetText("Max saved messages")
    local limit = CreateFrame("EditBox", nil, panel, "InputBoxTemplate")
    limit:SetPoint("LEFT", limitLabel, "RIGHT", 12, 0)
    limit:SetSize(50, 24)
    limit:SetAutoFocus(false)
    local limitError = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    limitError:SetPoint("LEFT", limit, "RIGHT", 8, 0)
    limitError:SetTextColor(1, 0.2, 0.2)
    local function refreshLimit()
        limit:SetText(tostring(options.scrollbackLimit))
        limitError:SetText("")
    end
    local function validateLimit()
        local value = tonumber(limit:GetText())
        local message
        if not value or value % 1 ~= 0 then
            message = "Must be a whole number"
        elseif value < 1 then
            message = "Must be at least 1"
        elseif value > addon.MAX_SCROLLBACK_LIMIT then
            message = ("Must be %d or less"):format(addon.MAX_SCROLLBACK_LIMIT)
        end
        limitError:SetText(message or "")
        if not message then return value end
    end
    limit:SetScript("OnTextChanged", validateLimit)
    limit:SetScript("OnEditFocusLost", function()
        local value = validateLimit()
        if not value then return end
        if value ~= options.scrollbackLimit then
            options.scrollbackLimit = value
            controls.applyScrollbackLimit()
        end
        refreshLimit()
    end)
    limit:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    limit:SetScript("OnEscapePressed", function(self)
        refreshLimit()
        self:ClearFocus()
    end)
    refreshLimit()
    hideStockChat:SetChecked(options.hideStockChat)
    panel:SetScript("OnShow", function()
        hideStockChat:SetChecked(options.hideStockChat)
        separateWhispers:SetChecked(options.separateWhispers)
        showLastNames:SetChecked(options.showLastNames)
        refreshFont()
        refreshLimit()
    end)

    local category = Settings.RegisterCanvasLayoutCategory(panel, addonName)
    Settings.RegisterAddOnCategory(category)
    return category
end

function addon.RegisterChannelPinSettings(category, buildMenu)
    local panel, title = createPanel("Pinned channels")
    local description = panel:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    description:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -16)
    description:SetText("Pin joined channels and linked community streams to the stack.")
    local dropdown = CreateFrame("DropdownButton", nil, panel, "WowStyle1DropdownTemplate")
    dropdown:SetPoint("TOPLEFT", description, "BOTTOMLEFT", 0, -8)
    dropdown:SetWidth(190)
    dropdown:SetDefaultText("Manage pinned channels")
    dropdown:SetupMenu(buildMenu)
    Settings.RegisterCanvasLayoutSubcategory(category, panel, "Pinned channels")
end

function addon.RegisterChatBorderSettings(category, options, refreshChatBoxes)
    local panel, title = createPanel("Chat Border")
    local sample = CreateFrame("Frame", nil, panel)
    local preview = addon.CreateChatBox(sample, options, 0.55)
    sample:SetSize(310, 62)
    preview:SetBounds(sample, sample, sample)
    preview:SetOpacity(1)
    local sampleTitle = sample:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    sampleTitle:SetPoint("TOPLEFT", 12, -10)
    sampleTitle:SetText("Guild")
    local message = sample:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    message:SetPoint("TOPLEFT", sampleTitle, "BOTTOMLEFT", 0, -8)
    message:SetText("Example chat message")
    message:SetTextColor(0.35, 0.9, 0.45)
    local function replay()
        preview:ClearBorder()
        preview:ShowBorder(0.35, 0.9, 0.45)
    end

    local function addSlider(anchor, label, key, minimum, maximum, step, format, apply)
        local caption = panel:CreateFontString(nil, "ARTWORK", "GameFontNormal")
        caption:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -18)
        caption:SetText(label)
        local valueText = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
        valueText:SetPoint("LEFT", caption, "RIGHT", 12, 0)
        valueText:SetText(format:format(options[key]))
        local slider = CreateFrame("Slider", nil, panel, "UISliderTemplate")
        slider:SetPoint("TOPLEFT", caption, "BOTTOMLEFT", 0, -8)
        slider:SetSize(260, 16)
        slider:SetMinMaxValues(minimum, maximum)
        slider:SetValueStep(step)
        slider:SetObeyStepOnDrag(true)
        slider:SetValue(options[key])
        slider:SetScript("OnValueChanged", function(_, value)
            value = sliderValue(value, options[key], minimum, maximum, step)
            if value == options[key] then return end
            options[key] = value
            valueText:SetText(format:format(value))
            apply()
        end)
        return slider
    end

    local easing = addDropdown(panel, title, "Draw easing", {
        { "Ease in and out", "ease-in-out" }, { "Ease out", "ease-out" },
    }, function() return options.chatBorderEasing end, function(value)
        options.chatBorderEasing = value
        replay()
    end)
    local speed = addSlider(easing, "Draw speed", "chatBorderSpeed", MIN_BORDER_SPEED, MAX_BORDER_SPEED,
        BORDER_SPEED_STEP, "%.2f×", replay)
    local radius = addSlider(speed, "Corner radius", "chatBorderRadius", 0, MAX_BORDER_RADIUS, 1, "%d px", function()
        preview:RefreshShape()
        refreshChatBoxes()
    end)
    sample:SetPoint("TOPLEFT", radius, "BOTTOMLEFT", 0, -24)
    panel:SetScript("OnShow", replay)
    panel:SetScript("OnHide", function() preview:ClearBorder() end)
    Settings.RegisterCanvasLayoutSubcategory(category, panel, "Chat Border")
end

function addon.RegisterSettings(parentCategory, channelTitle, options, controls, channel)
    channel = channel or {}
    local panel, title = createPanel(channelTitle)
    local hiddenMode = addDropdown(panel, title, "New messages while this chat is hidden", {
        { "Notification", "notification" }, { "Window", "window" }, { "None", "none" },
    }, function() return options.hiddenMessageMode end, controls.setHiddenMessageMode)
    local timeout = addDropdown(panel, hiddenMode, "Visibility timeout", VISIBILITY_TIMEOUTS,
        function() return options.windowSeconds end,
        function(value) options.windowSeconds = value end)
    local persist = addCheckButton(panel, timeout, "Save scrollback between sessions")
    local body, anchor, filters = panel, persist, {}
    if channel.filters and #channel.filters > 7 then
        -- The Blizzard canvas itself does not scroll. Keep the chat controls above the filter list.
        local scroll = CreateFrame("ScrollFrame", nil, panel, "UIPanelScrollFrameTemplate")
        scroll:SetPoint("TOPLEFT", persist, "BOTTOMLEFT", 0, -4)
        scroll:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -32, 16)
        body = CreateFrame("Frame", nil, scroll)
        body:SetSize(1, #channel.filters * 28 + 4)
        scroll:SetScrollChild(body)
        scroll:HookScript("OnSizeChanged", function(_, width) body:SetWidth(math.max(1, width)) end)
        anchor = body
    end
    for _, filter in ipairs(channel.filters or {}) do
        local key, label = filter[1], filter[2]
        local button = addCheckButton(body, anchor, label, true)
        filters[key], anchor = button, button
        button:SetScript("OnClick", function(self)
            options[key] = not not self:GetChecked()
            if controls.refreshFilters then controls.refreshFilters() end
        end)
    end
    local function refreshPersistence()
        for key, button in pairs(filters) do button:SetChecked(options[key]) end
        persist:SetChecked(options.saveScrollback)
        if channel.sessionOnly then persist:SetEnabled(false) end
    end
    persist:SetScript("OnClick", function(self)
        options.saveScrollback = not not self:GetChecked()
        controls.refreshScrollback()
        refreshPersistence()
    end)
    local function refresh()
        refreshPersistence()
        hiddenMode:SignalUpdate()
        timeout:SignalUpdate()
    end
    panel:SetScript("OnShow", refresh)
    refresh()
    return Settings.RegisterCanvasLayoutSubcategory(parentCategory, panel, channelTitle)
end
