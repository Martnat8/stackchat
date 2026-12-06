local _, addon = ...

local VISIBILITY_TIMEOUTS = {
    { "2s", 2 }, { "5s", 5 }, { "10s", 10 }, { "30s", 30 }, { "1m", 60 }, { "2m", 120 },
}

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

local function addCheckButton(panel, anchor, text)
    local button = CreateFrame("CheckButton", nil, panel, "UICheckButtonTemplate")
    button:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -12)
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
    local font, refreshFont = addStepper(panel, separateWhispers, "Font size", function() return options.fontSize end,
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
    local timeout = addDropdown(panel, pin, "Default visibility timeout", VISIBILITY_TIMEOUTS,
        function() return options.windowSeconds end,
        function(value) options.windowSeconds = value end)
    hideStockChat:SetChecked(options.hideStockChat)
    panel:SetScript("OnShow", function()
        hideStockChat:SetChecked(options.hideStockChat)
        separateWhispers:SetChecked(options.separateWhispers)
        refreshFont()
        timeout:SignalUpdate()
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
function addon.RegisterSettings(parentCategory, channelTitle, options, global, controls, channel)
    channel = channel or {}
    local panel, title = createPanel(channelTitle)
    local showLastNames = addCheckButton(panel, title, "Show player last names")
    showLastNames:SetScript("OnClick", function(self)
        options.showLastNames = not not self:GetChecked()
        controls.refreshNames()
    end)
    local hiddenMode = addDropdown(panel, showLastNames, "New messages while this chat is hidden", {
        { "Notification", "notification" }, { "Window", "window" }, { "None", "none" },
    }, function() return options.hiddenMessageMode end, controls.setHiddenMessageMode)
    local override = addCheckButton(panel, hiddenMode, "Override default visibility timeout")
    local timeout = addDropdown(panel, override, "Visibility timeout", VISIBILITY_TIMEOUTS,
        function() return addon.GetVisibilityTimeout(global, options) end,
        function(value) options.windowSeconds = value end)
    local function refreshDuration()
        timeout:SetEnabled(options.overrideWindowSeconds)
        timeout:SignalUpdate()
    end
    override:SetScript("OnClick", function(self)
        options.overrideWindowSeconds = not not self:GetChecked()
        if options.overrideWindowSeconds and not options.windowSeconds then
            options.windowSeconds = global.windowSeconds
        end
        refreshDuration()
    end)
    local anchor, filters = timeout, {}
    for _, filter in ipairs(channel.filters or {}) do
        local key, label = filter[1], filter[2]
        local button = addCheckButton(panel, anchor, label)
        filters[key], anchor = button, button
        button:SetScript("OnClick", function(self)
            options[key] = not not self:GetChecked()
            if controls.refreshFilters then controls.refreshFilters() end
        end)
    end
    local persist = addCheckButton(panel, anchor, "Save scrollback between sessions")
    local limitLabel = panel:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    limitLabel:SetPoint("TOPLEFT", persist, "BOTTOMLEFT", 0, -16)
    limitLabel:SetText(("Messages to save (1–%d)"):format(addon.MAX_SCROLLBACK_LIMIT))
    local limit = CreateFrame("EditBox", nil, panel, "InputBoxTemplate")
    limit:SetPoint("LEFT", limitLabel, "RIGHT", 12, 0)
    limit:SetSize(50, 24)
    limit:SetAutoFocus(false)
    limit:SetNumeric(true)
    limit:SetMaxLetters(3)
    local function refreshPersistence()
        for key, button in pairs(filters) do button:SetChecked(options[key]) end
        persist:SetChecked(options.saveScrollback)
        if channel.sessionOnly then persist:SetEnabled(false) end
        limit:SetEnabled(options.saveScrollback)
        limit:SetText(tostring(options.scrollbackLimit))
    end
    persist:SetScript("OnClick", function(self)
        options.saveScrollback = not not self:GetChecked()
        controls.refreshScrollback()
        refreshPersistence()
    end)
    limit:SetScript("OnEditFocusLost", function(self)
        local value = tonumber(self:GetText())
        if value and value % 1 == 0 and value >= 1 and value <= addon.MAX_SCROLLBACK_LIMIT
            and value ~= options.scrollbackLimit then
            options.scrollbackLimit = value
            controls.refreshScrollback()
        end
        self:SetText(tostring(options.scrollbackLimit))
    end)
    limit:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    limit:SetScript("OnEscapePressed", function(self)
        self:SetText(tostring(options.scrollbackLimit))
        self:ClearFocus()
    end)
    local function refresh()
        refreshPersistence()
        showLastNames:SetChecked(options.showLastNames)
        override:SetChecked(options.overrideWindowSeconds)
        hiddenMode:SignalUpdate()
        refreshDuration()
    end
    panel:SetScript("OnShow", refresh)
    refresh()
    return Settings.RegisterCanvasLayoutSubcategory(parentCategory, panel, channelTitle)
end
