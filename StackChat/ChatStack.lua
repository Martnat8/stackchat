local _, addon = ...

local GAP, BORDER, TRANSITION = 8, 6, 0.2
local CHAT_BORDER_PIXELS, CHAT_BORDER_DRAW_SECONDS = 2, 0.16
local GLINT_PIXELS, GLINT_TILE_PIXELS = 12, 24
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

local function easeInOut(t) return t * t * (3 - 2 * t) end
local function easeOut(t) return 1 - (1 - t)^3 end

local CORNER_ATLAS = "Interface\\AddOns\\StackChat\\ChatCorners.tga"
local ATLAS_SIZE, TILE_SIZE, CORNER_STEPS = 512, 32, 8
local CORNER_POINTS = { "TOPLEFT", "TOPRIGHT", "BOTTOMRIGHT", "BOTTOMLEFT" }
local CORNER_OFFSETS = { {0, 0}, {1, 0}, {1, 1}, {0, 1} }
local EDGE_DIRECTIONS = { {1, 0}, {0, 1}, {-1, 0}, {0, -1} }
-- Source corner order is top left, bottom left, top right, bottom right.
local CORNER_ROTATIONS = { {1, 2, 3, 4}, {2, 4, 1, 3}, {4, 3, 2, 1}, {3, 1, 4, 2} }

local function createCorners(frame, layer)
    local corners = {}
    for i, point in ipairs(CORNER_POINTS) do
        local texture = frame:CreateTexture(nil, layer)
        texture:SetTexture(CORNER_ATLAS)
        texture:SetPoint(point)
        texture:Hide()
        corners[i] = texture
    end
    return corners
end

local function atlasCoordinates(tile, pixels)
    local columns = ATLAS_SIZE / TILE_SIZE
    local x = (tile % columns) * TILE_SIZE + 1
    local y = math.floor(tile / columns) * TILE_SIZE + 1
    return x / ATLAS_SIZE, (x + pixels) / ATLAS_SIZE, y / ATLAS_SIZE, (y + pixels) / ATLAS_SIZE
end

local function setCorner(texture, index, pixels, radius, step)
    local tile = (pixels - 1) * (CORNER_STEPS + 1) + step
    local l, r, t, b = atlasCoordinates(tile, pixels)
    local u, v = {l, l, r, r}, {t, b, t, b}
    local topLeft, bottomLeft, topRight, bottomRight = unpack(CORNER_ROTATIONS[index])
    texture:SetTexCoord(u[topLeft], v[topLeft], u[bottomLeft], v[bottomLeft],
        u[topRight], v[topRight], u[bottomRight], v[bottomRight])
    texture:SetSize(radius, radius)
    texture:Show()
end

local function setRectangle(texture, frame, point, x, y, width, height)
    local visible = width > 0 and height > 0
    if visible then
        texture:SetPoint(point, frame, point, x, y)
        texture:SetSize(width, height)
    end
    texture:SetShown(visible)
end

function addon.CreateChatBox(owner, options, opacity)
    local box = {}
    local background = CreateFrame("Frame", nil, owner)
    background:SetFrameLevel(owner:GetFrameLevel())
    background:SetAlpha(0)
    local center = background:CreateTexture(nil, "BACKGROUND")
    center:SetColorTexture(0, 0, 0, 1)
    local upper, lower, fillCorners
    local content, topAnchor, bottomAnchor, topInset, bottomInset
    local outline, edges, strokeCorners, glint, progress, ease

    local function geometry(frame)
        local width, height = frame:GetWidth(), frame:GetHeight()
        local pixel = 1
        if PixelUtil and PixelUtil.GetPixelToUIUnitFactor then
            pixel = PixelUtil.GetPixelToUIUnitFactor() / frame:GetEffectiveScale()
        end
        local halfSize = math.min(width, height) / 2
        local pixels = math.min(options.chatBorderRadius, math.floor(halfSize / pixel))
        return width, height, pixels, pixels * pixel, math.min(CHAT_BORDER_PIXELS * pixel, halfSize), pixel
    end

    local function drawBackground()
        local width, height, pixels, radius = geometry(background)
        setRectangle(center, background, "TOPLEFT", 0, -radius, width, height - 2 * radius)
        if pixels > 0 then
            if not fillCorners then
                upper = background:CreateTexture(nil, "BACKGROUND")
                lower = background:CreateTexture(nil, "BACKGROUND")
                upper:SetColorTexture(0, 0, 0, 1)
                lower:SetColorTexture(0, 0, 0, 1)
                fillCorners = createCorners(background, "BACKGROUND")
                for _, corner in ipairs(fillCorners) do corner:SetVertexColor(0, 0, 0) end
            end
            setRectangle(upper, background, "TOPLEFT", radius, 0, width - 2 * radius, radius)
            setRectangle(lower, background, "BOTTOMLEFT", radius, 0, width - 2 * radius, radius)
            for i, corner in ipairs(fillCorners) do setCorner(corner, i, pixels, radius, 0) end
        elseif fillCorners then
            upper:Hide()
            lower:Hide()
            for _, corner in ipairs(fillCorners) do corner:Hide() end
        end
    end
    background:SetScript("OnSizeChanged", drawBackground)

    local function drawOutline()
        if not progress then return end
        local width, height, pixels, radius, thickness, pixel = geometry(outline)
        local lengths, offsetsX, offsetsY
        local arc, arcRadius = 0, 0
        if pixels > 0 then
            thickness = math.min(thickness, radius)
            local horizontal, vertical = width - 2 * radius, height - 2 * radius
            lengths = { horizontal, vertical, horizontal, vertical }
            offsetsX, offsetsY = { radius, 0, -radius, 0 }, { 0, -radius, 0, radius }
            arcRadius = radius - thickness / 2
            arc = math.pi / 2 * arcRadius
        else
            -- Assign each square corner to one edge to keep the fade uniform.
            lengths = { width, height - thickness, width - thickness, height - 2 * thickness }
            offsetsX, offsetsY = { 0, 0, -thickness, 0 }, { 0, -thickness, 0, thickness }
        end
        local distance = progress == 1 and math.huge or
            (lengths[1] + lengths[2] + lengths[3] + lengths[4] + 4 * arc) * ease(progress)
        local glintAlpha = math.min(1, progress / 0.12, (1 - progress) / 0.18)
        local glintX, glintY
        for i, edge in ipairs(edges) do
            local drawn = math.min(lengths[i], distance)
            local horizontal = i % 2 == 1
            setRectangle(edge, outline, CORNER_POINTS[i], offsetsX[i], offsetsY[i],
                horizontal and drawn or thickness, horizontal and thickness or drawn)
            if glintAlpha > 0 and thickness > 0 and not glintX and distance <= lengths[i] + arc then
                local dx, dy = unpack(EDGE_DIRECTIONS[i])
                local startX, startY = unpack(CORNER_OFFSETS[i])
                local x, y = startX * width + offsetsX[i], startY * height - offsetsY[i]
                local forward, inward = drawn, thickness / 2
                if distance > drawn then
                    -- Continue along the curve from the tangent at the end of this edge.
                    local angle = (distance - drawn) / arcRadius
                    forward = forward + arcRadius * math.sin(angle)
                    inward = inward + arcRadius * (1 - math.cos(angle))
                end
                glintX = x + dx * forward - dy * inward
                glintY = y + dy * forward + dx * inward
            end
            distance = math.max(0, distance - lengths[i])
            local nextCorner = i % 4 + 1
            local corner = strokeCorners[nextCorner]
            if arc > 0 and distance > 0 then
                local step = math.ceil(CORNER_STEPS * math.min(1, distance / arc))
                setCorner(corner, nextCorner, pixels, radius, step)
            else
                corner:Hide()
            end
            distance = math.max(0, distance - arc)
        end
        if glintX then
            local size = GLINT_PIXELS * pixel
            glint:SetPoint("CENTER", outline, "TOPLEFT", glintX, -glintY)
            glint:SetSize(size, size)
            glint:SetAlpha(glintAlpha)
        end
        glint:SetShown(glintX ~= nil)
    end

    local function advance(_, delta)
        progress = math.min(1, progress + delta * options.chatBorderSpeed / CHAT_BORDER_DRAW_SECONDS)
        drawOutline()
        if progress == 1 then outline:SetScript("OnUpdate", nil) end
    end

    function box:ClearBorder()
        if outline then
            progress = nil
            outline:Hide()
            outline:SetScript("OnUpdate", nil)
        end
    end

    function box:SetBounds(target, top, bottom, topOffset, bottomOffset)
        if not target then
            content = nil
            self:ClearBorder()
            background:SetAlpha(0)
            return
        end
        if content ~= target and outline then
            outline:SetParent(target)
            outline:SetFrameLevel(target:GetFrameLevel() + 1)
        end
        content = target
        if topAnchor ~= top or bottomAnchor ~= bottom or topInset ~= topOffset or bottomInset ~= bottomOffset then
            topAnchor, bottomAnchor, topInset, bottomInset = top, bottom, topOffset, bottomOffset
            background:ClearAllPoints()
            background:SetPoint("TOPLEFT", top, "TOPLEFT", 0, topOffset or 0)
            background:SetPoint("BOTTOMRIGHT", bottom, "BOTTOMRIGHT", 0, bottomOffset or 0)
            self:RefreshShape()
        end
    end

    function box:SetOpacity(alpha) background:SetAlpha(opacity * alpha) end

    function box:ShowBorder(r, g, b)
        if not content then return end
        if not outline then
            outline = CreateFrame("Frame", nil, content)
            outline:SetFrameLevel(content:GetFrameLevel() + 1)
            outline:SetAllPoints(background)
            outline:Hide()
            edges = {}
            for i = 1, 4 do edges[i] = outline:CreateTexture(nil, "OVERLAY") end
            strokeCorners = createCorners(outline, "OVERLAY")
            glint = outline:CreateTexture(nil, "OVERLAY", nil, 1)
            glint:SetTexture(CORNER_ATLAS)
            glint:SetTexCoord(atlasCoordinates((ATLAS_SIZE / TILE_SIZE)^2 - 1, GLINT_TILE_PIXELS))
            outline:SetScript("OnSizeChanged", drawOutline)
        end
        for i, edge in ipairs(edges) do
            edge:SetColorTexture(r, g, b, 1)
            strokeCorners[i]:SetVertexColor(r, g, b)
        end
        glint:SetVertexColor(0.55 + 0.45 * r, 0.55 + 0.45 * g, 0.55 + 0.45 * b)
        if not progress then
            ease = options.chatBorderEasing == "ease-out" and easeOut or easeInOut
            progress = 0
            outline:SetScript("OnUpdate", advance)
        end
        drawOutline()
        outline:Show()
    end

    function box:RefreshShape()
        drawBackground()
        drawOutline()
    end

    return box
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
            apply(easeInOut(t))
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
