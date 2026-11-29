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
