local _, addon = ...

local CHAT_CONTROLS = {
    "ChatFrameMenuButton", "ChatFrameChannelButton", "ChatMenu", "QuickJoinToastButton", "TextToSpeechButtonFrame",
}

function addon.CreateStockChatVisibility(initiallyHidden)
    -- Stock chat saves window state from OnHide. Hiding an ancestor keeps its own IsShown state intact.
    local holder = CreateFrame("Frame", nil, UIParent)
    holder:SetAllPoints(UIParent)
    holder:Hide()
    local hidden, watched, parked = false, {}, {}

    local function park(frame)
        if not hidden then return end
        local parent = frame:GetParent()
        if parent == holder then return end

        -- Blizzard may move a tab in or out of the dock while stock chat is hidden.
        parked[frame] = nil
        local ancestor = parent
        while ancestor do
            if ancestor == holder then return end
            ancestor = ancestor:GetParent()
        end
        parked[frame] = parent or false
        frame:SetParent(holder)
    end

    local function watch(frame)
        if not frame then return end
        if not watched[frame] then
            watched[frame] = true
            hooksecurefunc(frame, "SetParent", park)
        end
        park(frame)
    end

    local function watchWindow(name)
        local frame = _G[name]
        watch(frame)
        watch(_G[name .. "Tab"])
        watch(_G[name .. "EditBox"] or (frame and frame.editBox))
        watch(_G[name .. "Minimized"] or (frame and frame.minFrame))
    end

    local function refresh()
        if not hidden then return end
        watch(GeneralDockManager or GENERAL_CHAT_DOCK)
        for i = 1, NUM_CHAT_WINDOWS or 10 do watchWindow("ChatFrame" .. i) end
        for _, name in ipairs(CHAT_FRAMES or {}) do watchWindow(name) end
        for _, name in ipairs(CHAT_CONTROLS) do watch(_G[name]) end
    end

    local observer = CreateFrame("Frame")
    observer:RegisterEvent("PLAYER_LOGIN")
    observer:RegisterEvent("PLAYER_ENTERING_WORLD")
    observer:RegisterEvent("UPDATE_CHAT_WINDOWS")
    observer:RegisterEvent("UPDATE_FLOATING_CHAT_WINDOWS")
    observer:SetScript("OnEvent", refresh)
    for _, name in ipairs({ "FCF_OpenTemporaryWindow", "FCF_MinimizeFrame" }) do
        if type(_G[name]) == "function" then hooksecurefunc(name, refresh) end
    end

    local function setHidden(value)
        if hidden == value then return end
        hidden = value
        if hidden then
            refresh()
        else
            for frame, parent in pairs(parked) do
                parked[frame] = nil
                frame:SetParent(parent or nil)
            end
        end
    end
    setHidden(initiallyHidden)
    return setHidden
end

function addon.CreateSocialButton(options, stackLeft, sharedCenterY)
    local size = 32
    local half = size / 2
    local button = CreateFrame("Button", "StackChatSocialButton", UIParent)
    button:Hide()
    button:SetSize(size, size)
    -- Match the stock button's strata so the nearby Shared dropdown stays clickable.
    button:SetFrameStrata("LOW")
    button:SetClampedToScreen(true)
    local normalAtlas, pressedAtlas = "quickjoin-button-friendslist-up", "quickjoin-button-friendslist-down"
    button:SetNormalAtlas(normalAtlas)
    button:SetPushedAtlas(pressedAtlas)
    button:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")
    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    button:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(SOCIAL_BUTTON or "Social")
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function() GameTooltip:Hide() end)

    local count = button:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    count:SetPoint("BOTTOM", button, "BOTTOM", 0, 4)
    count:SetShadowOffset(1, 1)
    local function updateFriendCount()
        if not button:IsShown() then return end
        local battleNet = BNGetNumFriends and select(2, BNGetNumFriends()) or 0
        local legacy = C_FriendList and C_FriendList.IsLegacyFriendSystemEnabled
            and C_FriendList.IsLegacyFriendSystemEnabled() and C_FriendList.GetNumOnlineFriends() or 0
        count:SetText((battleNet or 0) + legacy)
    end
    -- Presence can change without an account going online or offline, e.g. on a character switch.
    for _, event in ipairs({"PLAYER_LOGIN", "FRIENDLIST_UPDATE", "BN_CONNECTED", "BN_DISCONNECTED",
        "BN_FRIEND_LIST_SIZE_CHANGED", "BN_FRIEND_INFO_CHANGED",
        "BN_FRIEND_ACCOUNT_ONLINE", "BN_FRIEND_ACCOUNT_OFFLINE"}) do
        button:RegisterEvent(event)
    end
    button:SetScript("OnEvent", updateFriendCount)
    button:SetScript("OnShow", updateFriendCount)

    local left, top = UIParent:GetLeft() or 0, UIParent:GetTop() or UIParent:GetHeight()
    local defaultX, defaultY = (stackLeft or (left + 24)) - left - 5, (sharedCenterY or top - 100) - top
    local function finite(value)
        return type(value) == "number" and value > -math.huge and value < math.huge
    end
    local function place()
        local pos = options.socialButtonPosition
        local valid = type(pos) == "table" and finite(pos.x) and finite(pos.y)
        button:ClearAllPoints()
        button:SetPoint("CENTER", UIParent, "TOPLEFT", valid and pos.x or defaultX, valid and pos.y or defaultY)
    end

    local adjusting, dragging, moved = false, false, false
    local function stopDrag()
        if not dragging then return end
        dragging = false
        button:StopMovingOrSizing()
        button:SetUserPlaced(false)
    end
    local function setAdjusting(on, save)
        stopDrag()
        if save and moved then
            local x, y = button:GetLeft(), button:GetTop()
            if x and y then
                options.socialButtonPosition = { x = x + half - (UIParent:GetLeft() or 0),
                    y = y - half - (UIParent:GetTop() or UIParent:GetHeight()) }
            end
        end
        adjusting, moved = on, false
        button:SetMovable(on)
        -- Keep the drag target interactive without showing hover or press feedback.
        button:SetPushedAtlas(on and normalAtlas or pressedAtlas)
        button:GetNormalTexture():SetDesaturated(on)
        button:GetPushedTexture():SetDesaturated(on)
        button:GetHighlightTexture():SetAlpha(on and 0 or 1)
        if on then button:RegisterForDrag("LeftButton") else button:RegisterForDrag() end
        if not on then place() end
    end
    button:SetScript("OnDragStart", function()
        if not adjusting or dragging then return end
        dragging, moved = true, true
        button:StartMoving()
    end)
    button:SetScript("OnDragStop", stopDrag)
    button:SetScript("OnHide", function()
        if adjusting then setAdjusting(false, false) end
    end)
    button:SetScript("OnClick", function(self, mouseButton)
        if mouseButton == "RightButton" then
            MenuUtil.CreateContextMenu(self, function(_, description)
                description:CreateButton(adjusting and "Lock" or "Unlock", function()
                    setAdjusting(not adjusting, adjusting)
                end)
            end)
        elseif mouseButton == "LeftButton" and not adjusting and type(ToggleFriendsFrame) == "function" then
            ToggleFriendsFrame(FRIEND_TAB_FRIENDS)
        end
    end)

    local function setShown(hiddenStockChat)
        button:SetShown(hiddenStockChat and type(ToggleFriendsFrame) == "function")
    end
    place()
    setShown(options.hideStockChat)
    return setShown
end
