local _, addon = ...

local GAP, BORDER, TRANSITION = 8, 6, 0.2
local CHAT_BORDER_PIXELS, CHAT_BORDER_DRAW_SECONDS = 2, 0.16
local DEFAULT_WIDTH, DEFAULT_MAX_HEIGHT = 360, 460
local PINS = {
    top = { point = "TOPLEFT", fraction = 0, offset = -100, resize = -1 },
    bottom = { point = "BOTTOMLEFT", fraction = 1, offset = 100, resize = 1 },
    middle = { point = "LEFT", fraction = 0.5, offset = 0, resize = -2 },
}
local function number(value, fallback)
    if type(value) == "number" and value > -math.huge and value < math.huge then return value end
    return fallback
end

function addon.CreateChatBorder()
    local frame, target, edges, elapsed

    local function draw()
        if not elapsed then return end
        local width, height = frame:GetWidth(), frame:GetHeight()
        local thickness = CHAT_BORDER_PIXELS
        if PixelUtil and PixelUtil.GetPixelToUIUnitFactor then
            thickness = thickness * PixelUtil.GetPixelToUIUnitFactor() / frame:GetEffectiveScale()
        end
        thickness = math.min(thickness, width / 2, height / 2)
        edges[2]:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 0, -thickness)
        edges[3]:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -thickness, 0)
        edges[4]:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 0, thickness)

        -- Each corner belongs to one edge so it has the same opacity as the rest of the border.
        local lengths = { width, height - thickness, width - thickness, height - 2 * thickness }
        local distance = (2 * width + 2 * height - 4 * thickness) * (elapsed / CHAT_BORDER_DRAW_SECONDS)
        for index, edge in ipairs(edges) do
            local length = math.min(lengths[index], distance)
            local shown = thickness > 0 and length > 0
            if shown then
                if index % 2 == 1 then edge:SetSize(length, thickness) else edge:SetSize(thickness, length) end
            end
            edge:SetShown(shown)
            distance = math.max(0, distance - lengths[index])
        end
    end

    local function advance(_, delta)
        elapsed = math.min(CHAT_BORDER_DRAW_SECONDS, elapsed + delta)
        draw()
        if elapsed == CHAT_BORDER_DRAW_SECONDS then frame:SetScript("OnUpdate", nil) end
    end

    return function(content, r, g, b)
        if not content then
            if frame then
                elapsed = nil
                frame:Hide()
                frame:SetScript("OnUpdate", nil)
            end
            return
        end
        if not frame then
            frame = CreateFrame("Frame", nil, content)
            frame:Hide()
            edges = {}
            for i = 1, 4 do edges[i] = frame:CreateTexture(nil, "OVERLAY") end
            edges[1]:SetPoint("TOPLEFT")
            frame:SetScript("OnSizeChanged", draw)
        end
        if target ~= content then
            target = content
            frame:SetParent(content)
            frame:ClearAllPoints()
            frame:SetAllPoints(content)
            frame:SetFrameLevel(content:GetFrameLevel() + 1)
        end
        for _, edge in ipairs(edges) do edge:SetColorTexture(r, g, b, 1) end
        if not elapsed then
            elapsed = 0
            frame:SetScript("OnUpdate", advance)
        end
        draw()
        frame:Show()
    end
end

function addon.CreateChatStack(saved, minWidth)
    local stack = {}
    local rows, registrationIndex = {}, 0
    local border = CreateFrame("Frame", nil, UIParent)
    border:SetFrameStrata("LOW")
    border:Hide()
    local adjusting, dirty, transition = false, false, nil
    local drag, drawnHeight

    saved.x = number(saved.x, 24)
    saved.pin = PINS[saved.pin] and saved.pin or "bottom"
    saved.pinOffset = number(saved.pinOffset)
    saved.width = math.max(minWidth, number(saved.width, DEFAULT_WIDTH))
    saved.maxHeight = math.max(1, number(saved.maxHeight, DEFAULT_MAX_HEIGHT))
    if type(saved.order) ~= "table" then saved.order = {} end

    function stack:Invalidate() dirty = true end
    function stack:IsAdjusting() return adjusting end

    local function gapBefore(previous, row)
        if not previous then return 0 end
        return row.gapBefore and row.gapBefore(previous) or GAP
    end

    local function limits()
        local minimum, previous = 0, nil
        for _, row in ipairs(rows) do
            local height = row.minimumHeight()
            if height > 0 then
                minimum = minimum + height + gapBefore(previous, row)
                previous = row
            end
        end
        return math.max(1, minimum)
    end

    function stack:GetMaxHeight() return math.max(saved.maxHeight, limits()) end
    function stack:GetHorizontalBounds() return saved.x, saved.x + saved.width end

    local function group(row) return row.group and row.group() or 2 end

    local function positionBorder()
        border:ClearAllPoints()
        local pin = PINS[saved.pin]
        border:SetPoint(pin.point, UIParent, pin.point, saved.x, saved.pinOffset)
    end

    local function draw(height)
        drawnHeight = height
        local borderHeight = math.max(1, adjusting and stack:GetMaxHeight() or height)
        border:SetSize(saved.width, borderHeight)
        if not saved.pinOffset then
            local pin = PINS[saved.pin]
            local oldTop = number(saved.top)
            -- Convert the old top offset without moving the initial stack footprint.
            saved.pinOffset = oldTop and (-oldTop + pin.fraction * (UIParent:GetHeight() - borderHeight)) or pin.offset
            saved.top = nil
        end
    end

    local function measure()
        local fixed, flexible, previous = 0, 0, nil
        for _, row in ipairs(rows) do
            local top, bottom, minimum, wanted, inactive = row.measure(saved.width)
            row.top, row.bottom, row.minimum, row.wanted, row.inactive = top, bottom, minimum, wanted, inactive
            row.gapAfter = 0
            if not inactive then
                if previous then previous.gapAfter = gapBefore(previous, row) end
                previous = row
            end
            fixed = fixed + top + bottom + minimum
            flexible = flexible + wanted - minimum
        end
        local factor = flexible > 0 and math.min(1, math.max(0, stack:GetMaxHeight() - fixed) / flexible) or 0
        local y = 0
        for _, row in ipairs(rows) do
            row.targetY = y + row.top
            row.targetHeight = row.minimum + (row.wanted - row.minimum) * factor
            row.fromY, row.fromHeight = row.y or row.targetY, row.height or row.targetHeight
            y = row.targetY + row.targetHeight + row.bottom + row.gapAfter
        end
        return math.max(1, y)
    end

    local function apply(t)
        for _, row in ipairs(rows) do
            row.y = row.fromY + (row.targetY - row.fromY) * t
            row.height = row.fromHeight + (row.targetHeight - row.fromHeight) * t
            row.place(border, saved.width, row.y, row.height)
        end
        draw(transition.from + (transition.target - transition.from) * t)
        if t == 1 then transition = nil end
    end

    local function reflow(immediate)
        dirty = false
        local target = measure()
        transition = { from = drawnHeight or target, target = target, elapsed = 0 }
        if immediate then apply(1) end
    end

    local function cursor()
        local x, y = GetCursorPosition()
        local scale = UIParent:GetEffectiveScale()
        return x / scale, y / scale
    end

    local function saveOrder()
        local order, previous = {}, false
        for index, row in ipairs(rows) do
            if row.key then
                order[#order + 1] = row.key
                previous = row.key
            elseif row.whisperLayout then
                -- Keep private whisper positions with the character, not in the shared stack order.
                row.whisperLayout.stackAfter, row.whisperLayout.stackIndex = previous, index
            end
        end
        saved.order = order
    end

    local function resizeContainerHeight(height)
        if height == drag.appliedHeight then return end
        drag.appliedHeight = height
        if height == drag.height then
            saved.maxHeight = drag.savedMaxHeight
            for row, start in pairs(drag.rows) do row.setHeight(start.wanted) end
            return
        end

        saved.maxHeight = height
        if drag.contentHeight == 0 then return end
        -- Only the space available for the windows scales; gaps and controls stay fixed.
        local available = height - drag.chromeHeight
        local startAvailable = drag.height - drag.chromeHeight
        local target = drag.contentHeight * available / startAvailable
        local remaining, startRemaining = target, drag.contentHeight
        local clamped = {}
        -- Redistribute around rows that have reached their minimum height.
        repeat
            local changed = false
            for row, start in pairs(drag.rows) do
                if not clamped[row] and startRemaining > 0 and start.height * remaining / startRemaining < row.minHeight then
                    clamped[row] = true
                    remaining = remaining - row.minHeight
                    startRemaining = startRemaining - start.height
                    changed = true
                end
            end
            if not changed then break end
        until startRemaining <= 0
        local scale = startRemaining > 0 and remaining / startRemaining or 0
        for row, start in pairs(drag.rows) do
            row.setHeight(clamped[row] and row.minHeight or math.max(row.minHeight, start.height * scale))
        end
    end
    local function updateDrag()
        local x, y = cursor()
        local dx, dy = x - drag.x, y - drag.y
        if not drag.moved and dx * dx + dy * dy < 4 then return end
        drag.moved = true
        if drag.kind == "move" then
            saved.x = math.max(BORDER, math.min(UIParent:GetWidth() - saved.width - BORDER, drag.startX + dx))
            local screenHeight = UIParent:GetHeight()
            local anchorY = screenHeight * (1 - PINS[saved.pin].fraction)
            saved.pinOffset = math.max(BORDER - anchorY, math.min(screenHeight - BORDER - anchorY, drag.startOffset + dy))
            positionBorder()
        elseif drag.kind == "containerSize" then
            saved.width = math.max(minWidth, math.min(UIParent:GetWidth() - saved.x - BORDER, drag.width + dx))
            resizeContainerHeight(math.max(limits(), drag.height + dy * PINS[saved.pin].resize))
            reflow(true)
        elseif drag.kind == "rowSize" then
            drag.row.setHeight(math.max(drag.row.minHeight, drag.height - dy))
            reflow(true)
        else
            local row = drag.row
            local position = border:GetTop() - y - drag.grabOffset
            local index
            for i, candidate in ipairs(rows) do if candidate == row then index = i; break end end
            local nextIndex = index
            while nextIndex > 1 and group(rows[nextIndex - 1]) == group(row)
                and position < rows[nextIndex - 1].y + rows[nextIndex - 1].height / 2 do
                nextIndex = nextIndex - 1
            end
            while nextIndex < #rows and group(rows[nextIndex + 1]) == group(row)
                and position > rows[nextIndex + 1].y + rows[nextIndex + 1].height / 2 do
                nextIndex = nextIndex + 1
            end
            if nextIndex ~= index then
                table.remove(rows, index)
                table.insert(rows, nextIndex, row)
                saveOrder()
                reflow(true)
            end
        end
    end

    function stack:EndDrag(owner)
        if not drag or drag.owner ~= owner then return false end
        updateDrag()
        local moved = drag.moved
        local row = drag.row
        drag = nil
        if moved and row and row.onDragEnd then row.onDragEnd(owner) end
        return moved
    end

    local function beginDrag(owner, kind, row)
        if not adjusting or drag then return end
        local x, y = cursor()
        drag = { owner = owner, kind = kind, row = row, x = x, y = y, startX = saved.x, startOffset = saved.pinOffset,
            width = saved.width, height = stack:GetMaxHeight() }
        if kind == "rowSize" then
            drag.height = row.height
        elseif kind == "containerSize" then
            drag.rows, drag.contentHeight = {}, 0
            drag.appliedHeight, drag.savedMaxHeight = drag.height, saved.maxHeight
            for _, candidate in ipairs(rows) do
                if candidate.setHeight and group(candidate) == 2 and not candidate.inactive then
                    drag.rows[candidate] = { height = candidate.height, wanted = candidate.wanted }
                    drag.contentHeight = drag.contentHeight + candidate.height
                end
            end
            drag.chromeHeight = drawnHeight - drag.contentHeight
        elseif kind == "reorder" then
            drag.grabOffset = border:GetTop() - y - row.y - row.height / 2
        end
    end

    function stack:BeginRowDrag(owner, row, sizing)
        beginDrag(owner, sizing and "rowSize" or "reorder", row)
    end

    function stack:ToggleAdjust()
        drag = nil
        adjusting = not adjusting
        for _, row in ipairs(rows) do if row.setAdjusting then row.setAdjusting(adjusting) end end
        border:SetShown(adjusting)
        reflow(true)
    end

    local function handle(kind)
        local button = CreateFrame("Frame", nil, border)
        button:EnableMouse(true)
        button:SetScript("OnMouseDown", function(self, key)
            if key == "LeftButton" then beginDrag(self, kind) end
        end)
        button:SetScript("OnMouseUp", function(self, key)
            if key == "LeftButton" then stack:EndDrag(self) end
        end)
        return button
    end

    local function edge(first, last, dx1, dy1, dx2, dy2)
        local frame = handle("move")
        frame:SetPoint("TOPLEFT", border, first, dx1, dy1)
        frame:SetPoint("BOTTOMRIGHT", border, last, dx2, dy2)
        local texture = frame:CreateTexture(nil, "ARTWORK")
        texture:SetAllPoints()
        texture:SetColorTexture(0.7, 0.7, 0.7, 0.7)
    end
    edge("TOPLEFT", "TOPRIGHT", -BORDER, BORDER, BORDER, 0)
    edge("BOTTOMLEFT", "BOTTOMRIGHT", -BORDER, 0, BORDER, -BORDER)
    edge("TOPLEFT", "BOTTOMLEFT", -BORDER, 0, 0, 0)
    edge("TOPRIGHT", "BOTTOMRIGHT", 0, 0, BORDER, 0)
    local grip = handle("containerSize")
    grip:SetSize(16, 16)
    local gripTexture = grip:CreateTexture(nil, "ARTWORK")
    gripTexture:SetAllPoints()
    gripTexture:SetTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")

    local function positionGrip()
        grip:ClearAllPoints()
        if saved.pin == "bottom" then
            grip:SetPoint("BOTTOMLEFT", border, "TOPRIGHT")
            gripTexture:SetTexCoord(0, 1, 1, 0)
        else
            grip:SetPoint("TOPLEFT", border, "BOTTOMRIGHT")
            gripTexture:SetTexCoord(0, 1, 0, 1)
        end
    end

    function stack:GetPin() return saved.pin end

    function stack:SetPin(value)
        local pin = PINS[value]
        if not pin or value == saved.pin then return end
        drag = nil
        if saved.pinOffset then
            local height = border:GetHeight()
            if height <= 0 then height = self:GetMaxHeight() end
            -- Keep the current footprint in place when choosing another pinned point.
            local difference = pin.fraction - PINS[saved.pin].fraction
            saved.pinOffset = saved.pinOffset + difference * (UIParent:GetHeight() - height)
        end
        saved.pin = value
        if saved.pinOffset then positionBorder() end
        positionGrip()
    end

    local driver = CreateFrame("Frame", nil, UIParent)
    driver:Hide()
    driver:SetScript("OnUpdate", function(_, elapsed)
        if drag then
            if IsMouseButtonDown("LeftButton") then updateDrag() else stack:EndDrag(drag.owner) end
        end
        if dirty then reflow(false) end
        if transition then
            transition.elapsed = transition.elapsed + elapsed
            local t = math.min(1, transition.elapsed / TRANSITION)
            apply(t * t * (3 - 2 * t))
        end
    end)

    function stack:AddRow(row)
        rows[#rows + 1] = row
        registrationIndex = registrationIndex + 1
        row.registrationIndex = registrationIndex
        if adjusting and row.setAdjusting then row.setAdjusting(true) end
        self:Invalidate()
    end

    function stack:RemoveRow(row)
        for i, candidate in ipairs(rows) do
            if candidate == row then
                table.remove(rows, i)
                self:Regroup(true)
                return
            end
        end
    end

    local function sortGroups()
        for index, row in ipairs(rows) do row.groupOrder = index end
        table.sort(rows, function(a, b)
            local ag, bg = group(a), group(b)
            if ag ~= bg then return ag < bg end
            return a.groupOrder < b.groupOrder
        end)
    end

    function stack:Regroup(immediate)
        sortGroups()
        if immediate then
            drag = nil
            reflow(true)
        else
            self:Invalidate()
        end
    end
    function stack:ApplySavedOrder()
        local order = {}
        for index, key in ipairs(saved.order) do order[key] = index end
        for _, row in ipairs(rows) do
            local layout = row.whisperLayout
            local after = layout and layout.stackAfter
            local anchor = after == false and 0 or order[after]
            row.sortOrder = order[row.key] or (anchor and anchor + 0.5) or (#saved.order + row.registrationIndex)
        end
        table.sort(rows, function(a, b)
            if a.sortOrder ~= b.sortOrder then return a.sortOrder < b.sortOrder end
            local ai = number(a.whisperLayout and a.whisperLayout.stackIndex, a.registrationIndex)
            local bi = number(b.whisperLayout and b.whisperLayout.stackIndex, b.registrationIndex)
            if ai ~= bi then return ai < bi end
            return a.registrationIndex < b.registrationIndex
        end)
        self:Regroup(true)
    end
    function stack:Start()
        self:ApplySavedOrder()
        positionBorder()
        positionGrip()
        driver:Show()
    end

    return stack
end
