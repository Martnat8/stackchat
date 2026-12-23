-- Run from the repository root with: lua tests/chat-visibility.lua
local frames, sent, menu, menuOwner = {}, {}, nil, nil
local confirmation
function StaticPopup_ShowCustomGenericConfirmation(data) confirmation = data end
local function menuDescription(items, choices)
    return {
        CreateRadio = function(_, label, selected, select, value)
            choices[value] = select
            items[#items + 1] = { label = label, selected = function() return selected(value) end }
        end,
        CreateTitle = function(_, label) items[#items + 1] = { label = label, kind = 'title' } end,
        CreateDivider = function() items[#items + 1] = { label = '---', kind = 'divider' } end,
        CreateButton = function(_, label, action)
            local children = {}
            items[#items + 1] = { label = label, action = action }
            return menuDescription(children, choices)
        end,
    }
end
local function menuLabels(items, first, last, plain)
    local labels = {}
    for i = first or 1, last or #items do
        local label = items[i].label
        if plain then label = label:gsub('^|cff808080(.*)|r$', '%1') end
        labels[#labels + 1] = label
    end
    return table.concat(labels, ', ')
end
local function menuAction(label, first, last)
    for i = first or 1, last or #menu do
        if menu[i].label == label then return assert(menu[i].action) end
    end
    error('menu action not found: ' .. label)
end
local function notifyIndex()
    for i, item in ipairs(menu) do
        if item.kind == 'title' and item.label == 'Notify' then return i end
    end
    error('Notify section not found')
end
local x, y = 0, 0
local now = 100
function GetTime() return now end
date, time = os.date, os.time
local function advanceToast(toast, delta, incoming)
    now = now + delta
    if incoming then incoming() end
    toast:fire('OnUpdate', delta)
end
local function widget(kind, name, parent)
    local f = { kind = kind, name = name, parent = parent, scripts = {}, events = {},
        points = {}, messages = {}, messageColors = {}, parts = {}, shown = true, alpha = 1, w = 0, h = 0, text = '' }
    local function fire(self, event, ...)
        -- The intrinsic dropdown handles mouse-down independently of the addon scripts.
        if kind == 'DropdownButton' and self:IsEnabled() and event == 'OnMouseDown' and (...) == 'LeftButton' then
            self:SetMenuOpen(not self:IsMenuOpen())
        end
        if self.scripts[event] then self.scripts[event](self, ...) end
    end
    f.fire = fire
    function f:SetScript(event, fn) self.scripts[event] = fn end
    function f:RegisterForClicks(...)
        self.clickButtons = {}
        for _, button in ipairs({...}) do self.clickButtons[button] = true end
    end
    function f:RegisterForDrag(button) self.dragButton = button end
    function f:HookScript(event, fn)
        local old = self.scripts[event]
        self.scripts[event] = function(...) if old then old(...) end; fn(...) end
    end
    function f:RegisterEvent(event) self.events[event] = true end
    function f:UnregisterEvent(event) self.events[event] = nil end
    function f:SetShown(on)
        if on == self.shown then return end
        self.shown = on
        self:fire(on and 'OnShow' or 'OnHide')
    end
    function f:Show() self:SetShown(true) end
    function f:Hide() self:SetShown(false) end
    function f:IsShown() return self.shown end
    function f:SetEnabled(on) self.enabled = on end
    function f:IsEnabled() return rawget(self, 'enabled') ~= false end
    function f:SetChecked(on) self.checked = on end
    function f:GetChecked() return rawget(self, 'checked') end
    function f:SetScrollChild(body) self.scrollChild = body end
    function f:SetAlpha(a) self.alpha = a end
    function f:GetAlpha() return self.alpha end
    function f:SetParent(p) self.parent = p end
    function f:GetParent() return rawget(self, 'parent') end
    function f:SetAllPoints(p) self.allPoints = p end
    function f:SetPoint(point, ...) self.points[point] = {...} end
    function f:ClearAllPoints() self.points, self.allPoints = {}, nil end
    function f:SetSize(w, h)
        local changed = w ~= self.w or h ~= self.h
        self.w, self.h = w, h
        if changed then self:fire('OnSizeChanged', w, h) end
    end
    function f:SetWidth(w) self.w = w end
    function f:SetHeight(h) self.h = h end
    function f:GetWidth() return self.w end
    function f:GetHeight() return self.h end
    function f:GetStringWidth() return #self.text * 7 end
    function f:GetStringHeight()
        return 16 * (self.w > 0 and math.max(1, math.ceil(self:GetStringWidth() / self.w)) or 1)
    end
    function f:IsVisible() return self.shown and (type(self.parent) ~= 'table' or self.parent:IsVisible()) end
    function f:GetLineHeight() return 16 end
    function f:GetTop()
        local p = self.points.TOPLEFT
        if p and type(p[1]) == 'table' and p[3] then return p[1]:GetTop() + p[4] end
        return 900
    end
    function f:GetLeft()
        local p = self.points.TOPLEFT
        if p and type(p[1]) == 'table' and p[3] then return p[1]:GetLeft() + p[3] end
        return 0
    end
    function f:GetFrameLevel() return 1 end
    function f:GetFrameStrata() return rawget(self, 'strata') or 'MEDIUM' end
    function f:SetFrameStrata(strata) self.strata = strata end
    function f:GetEffectiveScale() return 1 end
    function f:SetTexture(texture) self.texture = texture end
    function f:SetNormalAtlas(atlas) self.normalAtlas = atlas end
    function f:SetPushedAtlas(atlas) self.pushedAtlas = atlas end
    function f:SetDesaturated(on) self.desaturated = on end
    local function buttonTexture(self, field)
        local texture = rawget(self, field)
        if not texture then texture = widget('Texture', nil, self); self[field] = texture end
        return texture
    end
    function f:GetNormalTexture() return buttonTexture(self, 'normalTexture') end
    function f:GetPushedTexture() return buttonTexture(self, 'pushedTexture') end
    function f:GetHighlightTexture() return buttonTexture(self, 'highlightTexture') end
    function f:SetColorTexture(...) self.fill = {...} end
    function f:SetText(t) self.text = t end
    function f:GetText() return self.text end
    function f:GetTextColor() return unpack(rawget(self, 'color') or { 1, .8, .4 }) end
    function f:SetTextColor(...) self.color = { ... } end
    function f:AddMessage(t, ...)
        self.messageColor = { ... }
        table.insert(self.messages, t); table.insert(self.messageColors, self.messageColor)
        if self.maxLines and #self.messages > self.maxLines then
            table.remove(self.messages, 1); table.remove(self.messageColors, 1)
        end
    end
    function f:Clear() self.messages, self.messageColors, self.scrollOffset = {}, {}, 0 end
    function f:GetScrollOffset() return rawget(self, 'scrollOffset') or 0 end
    function f:SetScrollOffset(offset) self.scrollOffset = offset end
    function f:SetMaxLines(limit)
        self.maxLines = limit
        while #self.messages > limit do
            table.remove(self.messages, 1); table.remove(self.messageColors, 1)
        end
    end
    function f:SetCursorPosition(n) self.cursor = n end
    function f:GetCursorPosition() return math.min(rawget(self, 'cursor') or #self.text, #self.text) end
    function f:SetFocus() self.focused = true; self:fire('OnEditFocusGained') end
    function f:ClearFocus() self.focused = false; self:fire('OnEditFocusLost') end
    function f:HasFocus() return rawget(self, 'focused') == true end
    function f:SetMaxBytes(n) self.maxBytes = n end
    function f:SetVisibleTextByteLimit(n) self.visibleBytes = n end
    function f:Insert(text)
        local cursor = self:GetCursorPosition()
        self.text = (self.text:sub(1, cursor) .. text .. self.text:sub(cursor + 1)):sub(1, self.maxBytes)
        self.cursor = cursor + #text
    end
    function f:SetHyperlinksEnabled(on) self.hyperlinks = on end
    function f:EnableMouseWheel(on) self.mouseWheel = on end
    function f:SetPropagateMouseClicks(on) self.propagatesClicks = on end
    function f:SetMovable(on) self.movable = on end
    function f:SetResizable(on) self.resizable = on end
    function f:StartSizing(side) assert(self.resizable); self.sizing = side end
    function f:StartMoving() assert(self.movable); self.moving = true end
    function f:StopMovingOrSizing() self.sizing, self.moving = false, false end
    function f:SetupMenu(fn)
        self.menuGenerator, self.choices, self.menuOpen = fn, {}, false
        self:SignalUpdate()
    end
    function f:SignalUpdate()
        local items = {}
        self.menuGenerator(self, menuDescription(items, self.choices))
        for _, item in ipairs(items) do
            if item.selected and item.selected() then self:SetText(item.label); break end
        end
    end
    function f:IsMenuOpen() return self.menuOpen end
    function f:SetMenuOpen(open)
        self.menuOpen = open
        if open then
            menu, menuOwner = {}, self
            self.menuGenerator(self, menuDescription(menu, self.choices))
        else
            menu, menuOwner = nil, nil
        end
    end
    function f:CloseMenu() if self.menuOpen then self:SetMenuOpen(false) end end
    local function part(k, owner)
        local result = widget(k, nil, owner)
        table.insert(owner.parts, result)
        return result
    end
    function f:CreateFontString(_, _, template)
        local fontString = part('FontString', self)
        fontString.fontTemplate = template
        return fontString
    end
    function f:CreateTexture() return part('Texture', self) end
    return setmetatable(f, { __index = function() return function() end end })
end
function CreateFrame(k, n, p)
    local f = widget(k, n, p)
    table.insert(frames, f)
    return f
end
UIParent = widget('Root'); UIParent:SetSize(1200, 900)
ChatFontNormal = { GetFont = function() return 'mock', 14 end }
ChatTypeInfo = {}
C_ChatInfo = {
    SendChatMessage = function(...) table.insert(sent, {...}) end,
    GetGeneralChannelID = function() return 1 end,
    GetGeneralChannelLocalID = function() return 7 end,
    GetChannelShortcutForChannelID = function(id) if id == 2 then return 'Trade' end end,
}
function GetChannelName(name) assert(name == 'Trade'); return 4 end
function IsLoggedIn() return false end
local inParty, inGuild = true, true
LE_PARTY_CATEGORY_HOME = 1
function IsInGroup(category) assert(category == LE_PARTY_CATEGORY_HOME); return inParty end
function IsInGuild() return inGuild end
function IsMouseButtonDown() return true end
function GetCursorPosition() return x, y end
Settings = { RegisterCanvasLayoutCategory = function(p) return p end, RegisterCanvasLayoutSubcategory = function() end,
    RegisterAddOnCategory = function() end }
MenuUtil = { CreateContextMenu = function(_, fn)
    menu = {}
    fn(nil, menuDescription(menu, {}))
end }
local function initialize(db)
    frames, menu, menuOwner, StackChatDB = {}, nil, nil, db
    local addon = {}
    for file in io.lines('StackChat/StackChat.toc') do
        if file:match('%.lua$') then assert(loadfile('StackChat/'..file))('StackChat', addon) end
    end
    frames[1]:fire('OnEvent', 'ADDON_LOADED', 'StackChat')
end
local db = { stack = { order = { 'minimizedTools', 'minimizedInput', 'minimizedHeader' } },
    generalChat = { shown = true }, tradeChat = { shown = true, minimized = true },
    systemChat = { shown = true }, localChat = { minimized = false, shown = true },
    guildSettings = { hiddenMessageMode = 'glow' },
    tradeSettings = { newMessageMode = 'notification', hiddenMessageMode = 'none', previousNonNotificationMode = 'glow' } }
initialize(db)
assert(db.generalChat.state == 'hidden' and db.tradeChat.state == 'hidden' and db.systemChat.state == 'hidden')
assert(db.localChat.state == 'docked' and db.tradeChat.minimized == nil)
assert(db.global.showLastNames, 'full player names remain the default')
assert(db.settings.windowSeconds == 10, 'new chats default to a 10-second window timeout')
assert(db.guildSettings.newMessageMode == 'none' and db.tradeSettings.previousNonNotificationMode == 'none',
    'legacy Glow choices must not turn into pop-up notifications')
assert(db.guildSettings.hiddenMessageMode == nil and db.tradeSettings.hiddenMessageMode == nil
    and db.tradeSettings.newMessageMode == 'notification', 'prefer the new settings key and remove the legacy key')
assert(table.concat(db.stack.order, ', ') == 'sharedTools, sharedInput, sharedHeader', 'migrate saved Shared row keys')
local localChat, guild, system, general, trade, input, driver, binding, dropdown, header, sharedTitle, tradeMode, generalMode
local generalModeDropdown
for _, f in ipairs(frames) do
    if f.events.CHAT_MSG_SAY then localChat = f end
    if f.events.CHAT_MSG_GUILD then guild = f end
    if f.events.CHAT_MSG_SYSTEM then system = f end
    if f.events.CHAT_MSG_CHANNEL then
        if not general then general = f elseif not trade then trade = f end
    end
    if not input and f.kind == 'EditBox' then input = f end
    if f.kind == 'DropdownButton' and f.parent.parts[1] then
        local title = f.parent.parts[1]
        if title.text == 'Shared' then dropdown, header, sharedTitle = f, f.parent, title end
        if title.text == 'Trade' and f.choices.none then tradeMode = f.choices end
        if title.text == 'General' and f.choices.none then generalModeDropdown, generalMode = f, f.choices end
    end
    if f.scripts.OnUpdate and f.parent == UIParent then driver = f end
    if f.name == 'StackChatOpenChatButton' then binding = f end
end
local function chatButton(chat)
    for _, f in ipairs(frames) do
        if f.kind == 'Button' and f.points.TOPLEFT and f.points.TOPLEFT[1] == chat.parent then return f end
    end
end
local function findPart(frame, match)
    for _, part in ipairs(frame.parts) do
        if type(part.texture) == 'string' and part.texture:find(match, 1, true) then return part end
    end
end
local function child(parent, kind)
    for _, f in ipairs(frames) do if f.parent == parent and f.kind == kind then return f end end
end
local function pressLeft(button)
    if menuOwner and menuOwner ~= button then menuOwner:CloseMenu() end
    button:fire('OnMouseDown', 'LeftButton')
end
local function releaseLeft(button)
    button:fire('OnMouseUp', 'LeftButton')
    local registered = rawget(button, 'clickButtons')
    if not registered or registered.LeftButtonUp then button:fire('OnClick', 'LeftButton') end
end
local function click(button)
    pressLeft(button); releaseLeft(button)
end
local function contextAction(owner, label, expected)
    owner:fire(owner.kind == 'Frame' and 'OnMouseUp' or 'OnClick', 'RightButton')
    if expected then assert(menuLabels(menu) == expected) end
    local action = menuAction(label)
    menu = nil
    action()
end
local function tick(t) driver:fire('OnUpdate', t or .2) end
local function placementOf(chat) return chat:GetParent().allPoints end
local function offset(chat) return placementOf(chat).points.TOPLEFT[4] end
local lb, gb, tb = chatButton(localChat), chatButton(general), chatButton(trade)
local localInput = child(localChat.parent, 'EditBox')
local function headerOffset() return header.points.TOPLEFT[4] end
local function listChats(expected)
    pressLeft(dropdown)
    assert(dropdown:IsMenuOpen(), 'the intrinsic dropdown should open on mouse-down')
    releaseLeft(dropdown)
    assert(dropdown:IsMenuOpen(), 'releasing the mouse button must not close the dropdown')
    assert(menu[1].kind == 'title' and menu[1].label == 'Show')
    local notify = notifyIndex()
    assert(menu[notify - 1].kind == 'divider')
    expected = expected .. ', Encounter, Progression'
    assert(menuLabels(menu, 2, notify - 2) == expected, menuLabels(menu, 2, notify - 2))
    assert(menuLabels(menu, notify + 1, #menu, true) == expected)
    click(UIParent)
    assert(not dropdown:IsMenuOpen(), 'clicking outside should dismiss the dropdown')
end
local function pickChat(title, notification, dimmed)
    assert(dropdown:IsVisible())
    click(dropdown)
    local heading = notifyIndex()
    local label = dimmed and ('|cff808080' .. title .. '|r') or title
    local action = notification and menuAction(label, heading + 1) or menuAction(label, 2, heading - 2)
    dropdown:CloseMenu()
    action()
    assert(not dropdown:IsMenuOpen(), 'selecting a menu entry should dismiss the dropdown')
    tick()
end

local function openWhisperPicker(...)
    local owner
    for _, f in ipairs(frames) do
        if f.kind == 'DropdownButton' and f.parent.parts[1] and f.parent.parts[1]:GetText() == 'Shared' then owner = f; break end
    end
    assert(owner:IsVisible())
    click(owner)
    assert(menu[1].kind == 'title' and menu[1].label == 'Show')
    local found = 0
    for _, item in ipairs(menu) do
        local label = item.label:gsub('^|cff808080(.*)|r$', '%1')
        if label == 'Whispers' then found = found + 1 end
        for i = 1, select('#', ...) do assert(label ~= select(i, ...), 'individual whispers should not be in the Shared menu') end
    end
    assert(found == 1, 'Shared must contain exactly one Whispers entry')
    local action = menuAction('Whispers')
    owner:CloseMenu()
    action()
    for _, f in ipairs(frames) do
        if f.name == 'StackChatWhisperPicker' then assert(f:IsVisible()); return f end
    end
    error('Whisper picker missing')
end

local function visibleWhisperRows(picker)
    local rows = {}
    for _, f in ipairs(frames) do
        if f.parent == picker and f.kind == 'Button' and f.parts[2] and f:IsVisible() then rows[#rows + 1] = f end
    end
    return rows
end

local function whisperRow(picker, title)
    for _, row in ipairs(visibleWhisperRows(picker)) do if row.parts[1]:GetText() == title then return row end end
end
assert(dropdown:IsVisible() and sharedTitle:IsVisible() and headerOffset() > offset(localChat))
for _, chat in ipairs({localChat, guild}) do
    assert(not chat:IsVisible() and chatButton(chat):IsVisible() and placementOf(chat).h == 1,
        'docked windows start minimized with their buttons visible for new and existing layouts')
end
assert(not general.shown and not trade.shown and not system.shown)
for _, chat in ipairs({system, general, trade}) do
    assert(not chatButton(chat):IsVisible() and not child(chatButton(chat), 'Frame'):IsVisible() and placementOf(chat).h == 0)
end
listChats('System Messages, Loot, General, Trade')
pickChat('General', true)
assert(db.generalSettings.newMessageMode == 'none' and db.generalChat.state == 'hidden')
assert(db.tradeSettings.newMessageMode == 'notification' and not gb:IsVisible())
generalModeDropdown:GetParent():fire('OnShow')
assert(generalModeDropdown:GetText() == 'None' and not generalMode.glow, 'Settings must reflect a change from Shared')
assert(generalModeDropdown.points.TOPLEFT[1]:GetText() == 'New messages while minimized or hidden')
pickChat('General', true, true)
assert(db.generalSettings.newMessageMode == 'notification' and db.generalChat.state == 'hidden')
contextAction(dropdown, 'Unlock', 'Unlock')
assert(guild.shown and not general.shown)
click(lb); tick(); assert(db.localChat.state == 'hidden' and not localChat.shown and not lb:IsVisible() and placementOf(localChat).h == 0)
listChats('Local, System Messages, Loot, General, Trade')
pickChat('Local')
assert(db.localChat.state == 'docked' and localChat.shown and lb:IsVisible())
-- A reorder drag releases without hiding the chat.
x, y = 0, 800; lb:fire('OnMouseDown', 'LeftButton'); y = 200
lb:fire('OnMouseUp', 'LeftButton'); lb:fire('OnClick', 'LeftButton'); assert(db.localChat.state == 'docked')
contextAction(lb, 'Lock', 'Lock, ---, Hide, Undock')
click(lb); tick()
assert(db.localChat.state == 'docked' and not localChat:IsVisible() and lb:IsVisible(),
    'minimizing a docked window keeps its chat button')
listChats('System Messages, Loot, General, Trade')
click(lb); tick()
assert(db.localChat.state == 'docked' and localChat:IsVisible(), 'the chat button reopens a minimized window')

local toast, position
for _, f in ipairs(frames) do
    if f.scripts.OnUpdate and f ~= driver then toast = f end
    if f.kind == 'DropdownButton' and f.choices.BELOWLEFT then position = f.choices end
end
local toastText, toastTitle = toast.parts[1], toast.parts[2]
local function channel(chat, text, id) chat:fire('OnEvent', 'CHAT_MSG_CHANNEL', text, 'Sender', nil,nil,nil,nil,id,7) end
local function containerBackground(host)
    local fill = assert(host.parts[1])
    assert(fill.kind == 'Texture' and table.concat(fill.fill, ',') == '0,0,0,1')
    return fill
end
for _, button in ipairs({lb, gb, tb, dropdown}) do
    assert(#button.parts == 1 and button.parts[1].texture, 'chat buttons should only render an icon')
    assert(button:GetWidth() == 23 and button:GetHeight() == 23, 'button size should not add icon padding')
end
assert(child(lb, 'Frame').parts[1]:GetText() == 'Local')
assert(not rawget(localChat.parts[1], 'fill'), 'the chat window must not have its own background')
local localBg = containerBackground(localChat.parent)
assert(localBg.alpha == .2 and localBg.points.TOPLEFT[1] == localChat and localBg.points.BOTTOMRIGHT[3] == 0
    and localBg.points.BOTTOMRIGHT[4] == -26, 'open history and its lower title row must share a backdrop')
channel(general, 'G1', 1); channel(general, 'G2', 1); channel(trade, 'T1', 2); tick()
local sharedBg = containerBackground(toast.parent)
assert(header.parent == toast.parent and #toast.parts == 2, 'Shared notifications and header use one backdrop')
assert(toastTitle.fontTemplate == child(lb, 'Frame').parts[1].fontTemplate and toastTitle.fontTemplate == 'GameFontNormalSmall')
local messagePoint = toastText.points.TOPLEFT
assert(messagePoint[1] == toastTitle and messagePoint[2] == 'BOTTOMLEFT' and messagePoint[3] == 0 and messagePoint[4] == -4,
    'the title must be directly above the message and left-aligned with it')
local function highlighted() local _, _, b = sharedTitle:GetTextColor(); return b == .65 end
assert(toast.shown and toastTitle.text == 'General' and toastText.text == '[Sender] G1' and sharedBg.alpha == 0 and highlighted())
local bottomPoint = toastText.points.BOTTOMRIGHT
assert(bottomPoint[1] == toast and bottomPoint[2] == 'BOTTOMRIGHT' and bottomPoint[3] == -7 and bottomPoint[4] == 2,
    'reduce only the padding below the message')
local shortToastHeight = toastText:GetLineHeight() + toastTitle:GetHeight() - messagePoint[4] + 7 + 2
assert(toast.parent.h == shortToastHeight, 'a short toast should fit one title line, one message line, and the reduced padding')
local function toastOffset() return toast.parent.points.TOPLEFT[4] end
assert(toastOffset() > headerOffset(), 'Below left: toast above Shared')
for _, corner in ipairs({'ABOVELEFT', 'ABOVERIGHT', 'BELOWRIGHT', 'BELOWLEFT'}) do
    position[corner](corner); tick()
    if corner:sub(1, 5) == 'BELOW' then
        assert(toastOffset() - toast.parent:GetHeight() - headerOffset() == 2, corner .. ': tighten space below the toast')
    else
        assert(headerOffset() - header:GetHeight() - toastOffset() == 8 and toastOffset() > offset(localChat),
            corner .. ': leave the spacing above the toast unchanged')
    end
    local right = corner:sub(-5) == 'RIGHT'
    assert(dropdown.points[right and 'RIGHT' or 'LEFT'][1] == header)
    assert(sharedTitle.points[right and 'RIGHT' or 'LEFT'][1] == dropdown)
    local below = corner:sub(1, 5) == 'BELOW'
    assert(sharedBg.points.TOPLEFT[1] == (below and toast.parent or header))
    assert(sharedBg.points.BOTTOMRIGHT[1] == (below and header or toast.parent))
    assert(toastTitle.text == 'General' and toastText.text == '[Sender] G1', 'repositioning must not interrupt the active toast')
end
advanceToast(toast, .25); assert(toastTitle.text == 'General' and toastText.text == '[Sender] G2' and math.abs(toast.alpha - 5/6) < .00001)
assert(sharedBg.alpha == toast.alpha * .2, 'the header backdrop must fade in alongside the notification')
advanceToast(toast, .25); assert(toastTitle.text == 'Trade' and toastText.text == '[Sender] T1' and toast.alpha == 1 and sharedBg.alpha == .2 and highlighted())
advanceToast(toast, 1); assert(toast.alpha == .5 and sharedBg.alpha == .1 and highlighted())
advanceToast(toast, 1); tick(); assert(not toast.shown and toastTitle.text == '' and sharedBg.alpha == 0 and not highlighted())
assert(dropdown:IsVisible() and sharedTitle:IsVisible(), 'fade-out must not hide the Shared controls')
channel(trade, ('word '):rep(20), 2); channel(trade, 'short', 2); tick()
local wideHeight = toast.parent.h
assert(wideHeight > 30, 'wrapped text should expand the toast')
local width = db.stack.width
-- Drive the same reflow used by settings and container resizing at a narrower width.
db.stack.width = 220; position.BELOWLEFT('BELOWLEFT'); tick()
assert(toast.parent.h > wideHeight, 'narrower toasts should grow to fit more lines')
db.stack.width = width; position.BELOWLEFT('BELOWLEFT'); tick()
assert(toast.parent.h == wideHeight, 'wider toasts should shrink to fit fewer lines')
advanceToast(toast, 12); tick(); assert(toast.parent.h == shortToastHeight, 'next short toast should shrink the window')
advanceToast(toast, 12); tick(); assert(not toast.shown)

localInput:Show(); localInput:SetFocus()
localInput:SetText('draft'); localInput:SetCursorPosition(2)
localInput:fire('OnTabPressed') -- Guild
local guildInput = child(guild.parent, 'EditBox'); assert(guildInput.shown)
guildInput:fire('OnTabPressed') -- Party
local partyInput
for _, f in ipairs(frames) do if f.kind == 'EditBox' and f:HasFocus() then partyInput = f end end
assert(partyInput ~= input); partyInput:fire('OnTabPressed') -- Wrap past hidden channels to Local.
assert(localInput:HasFocus() and not input:IsShown())
assert(localInput:GetText() == 'draft' and localInput:GetCursorPosition() == 2)
localInput:fire('OnEnterPressed'); assert(sent[1][2] == 'SAY')
binding:fire('OnClick', 'LeftButton'); assert(localInput.shown)
localInput:SetText('/g'); localInput:fire('OnEnterPressed'); assert(guildInput.shown and not localInput.shown)
guildInput:fire('OnEscapePressed')
localInput:Show(); localInput:SetFocus()
localInput:SetText('/g '); localInput:fire('OnTextChanged', true)
assert(guildInput:HasFocus() and guildInput:GetText() == '' and not localInput:IsShown(),
    'the Guild shortcut should still switch to an empty composer on space')
guildInput:fire('OnEscapePressed')

local chatHost = general:GetParent()
local originalRow, tradeRow = placementOf(general), placementOf(trade)
local generalHistory = child(general, 'ScrollingMessageFrame')
assert(#generalHistory.messages == 2)
channel(general, 'active', 1); channel(general, 'queued', 1); channel(trade, 'unrelated', 2)
pickChat('General')
assert(db.generalChat.state == 'docked' and general.shown and placementOf(general) == originalRow and gb:IsVisible())
assert(toastText.text == '[Sender] unrelated' and highlighted())
listChats('System Messages, Loot, Trade')
tradeMode.none('none')
channel(trade, 'unread', 2); assert(not toast.shown and sharedBg.alpha == 0 and not highlighted())
pickChat('Trade', true, true)
assert(db.tradeSettings.newMessageMode == 'notification' and sharedBg.alpha == 0)
channel(trade, 'shown after enabling', 2); channel(trade, 'queued after enabling', 2)
assert(toast:IsVisible() and toastText.text == '[Sender] shown after enabling')
pickChat('Trade', true)
assert(db.tradeSettings.newMessageMode == 'none' and not toast.shown and sharedBg.alpha == 0)
tradeMode.window('window')
pickChat('Trade', true, true)
assert(db.tradeSettings.newMessageMode == 'notification')
pickChat('Trade', true)
assert(db.tradeSettings.newMessageMode == 'window' and db.tradeChat.state == 'hidden')
channel(trade, 'hidden alert', 2); tick()
assert(db.tradeChat.state == 'hidden' and not trade.shown and not tb:IsVisible() and toast.shown)
pickChat('Trade')
assert(db.tradeChat.state == 'docked' and trade.shown and placementOf(trade) == tradeRow and not toast.shown)

contextAction(gb, 'Undock', 'Unlock, ---, Hide, Undock'); tick()
local floating = placementOf(general)
local grip, titleHandle = child(general, 'Button'), child(gb, 'Frame')
local generalInput = child(chatHost, 'EditBox')
local floatingToast
for _, frame in ipairs(frames) do
    if frame.parent == chatHost and frame.kind == 'Frame' and frame ~= general then floatingToast = frame end
end
assert(db.generalChat.state == 'floating' and general.shown and gb:IsVisible() and titleHandle:IsVisible())
assert(general.allPoints == chatHost and gb.parent == chatHost and gb.points.TOPLEFT[1] == chatHost and grip:IsVisible())
assert(chatHost:GetFrameStrata() == 'DIALOG' and general:GetParent() == chatHost)
assert(findPart(gb, 'ChatFrameExpandArrow') and floating.points.TOPLEFT[3] >= 384 and originalRow.h == 0)
local generalBg = containerBackground(chatHost)
assert(generalBg.alpha == .2 and generalBg.points.BOTTOMRIGHT[1] == general)
assert(generalInput and floatingToast and child(general, 'ScrollingMessageFrame') == generalHistory)
listChats('System Messages, Loot')

-- Move and resize while keeping docked geometry untouched.
grip:fire('OnMouseDown', 'LeftButton'); assert(floating.sizing == 'BOTTOMRIGHT')
floating:SetSize(260, 180)
grip:fire('OnMouseUp', 'LeftButton'); assert(not floating.sizing)
titleHandle:fire('OnMouseDown', 'LeftButton'); assert(floating.moving)
floating:ClearAllPoints(); floating:SetPoint('TOPLEFT', UIParent, 'TOPLEFT', 590, -86)
titleHandle:fire('OnMouseUp', 'LeftButton'); assert(not floating.moving)
assert(db.generalChat.floating.x == 590 and db.generalChat.floating.y == -86)
assert(db.generalChat.floating.width == 260 and db.generalChat.floating.height == 180)

-- Locking one pop-out must stop its drag without changing the stack or another pop-out.
contextAction(tb, 'Undock', 'Unlock, ---, Hide, Undock'); tick()
local tradeFloating, tradeGrip = placementOf(trade), child(trade, 'Button')
assert(tradeFloating ~= floating and tradeGrip:IsVisible())
local localGrip = child(localChat, 'Button')
titleHandle:fire('OnMouseDown', 'LeftButton'); assert(floating.moving)
contextAction(gb, 'Lock', 'Lock, ---, Hide, Dock')
assert(not floating.moving and not floating.movable and not floating.resizable and not grip:IsVisible())
assert(tradeFloating.movable and tradeFloating.resizable and tradeGrip:IsVisible() and not localGrip:IsVisible())
assert(db.generalChat.floating.adjusting == false and db.tradeChat.floating.adjusting == true)
for _, handle in ipairs({general, titleHandle, grip}) do handle:fire('OnMouseDown', 'LeftButton') end
assert(not floating.moving and not floating.sizing)
contextAction(dropdown, 'Unlock', 'Unlock')
assert(localGrip:IsVisible() and not grip:IsVisible() and tradeGrip:IsVisible())
contextAction(dropdown, 'Lock', 'Lock')
contextAction(tb, 'Dock', 'Lock, ---, Hide, Dock'); tick()
assert(not localGrip:IsVisible() and not grip:IsVisible())
-- A left click minimizes the window without changing its floating placement or controls.
click(gb); tick()
assert(db.generalChat.state == 'floating' and not generalHistory:IsVisible() and not grip:IsVisible())
assert(floating.shown and gb:IsVisible() and titleHandle:IsVisible() and generalBg.alpha == 0)
listChats('System Messages, Loot')
local localOffset = offset(localChat)
channel(general, 'floating toast', 1); tick()
assert(floatingToast:IsVisible() and floatingToast.parts[1].text == '[Sender] floating toast' and not toast.shown)
assert(generalBg.alpha == 0 and generalBg.points.BOTTOMRIGHT[1] == floatingToast and generalBg.points.BOTTOMRIGHT[4] == -26)
gb:fire('OnUpdate', .15); assert(generalBg.alpha == .1 and floatingToast.alpha == .5)
assert(floatingToast.w == 260 and floatingToast.h == 30 and floatingToast.points.BOTTOMLEFT[1] == chatHost)
channel(general, ('wrapped '):rep(15), 1)
assert(floatingToast.h > 30 and floatingToast.h <= 180 and offset(localChat) == localOffset and originalRow.h == 0)
assert(generalBg.alpha == .1 and floatingToast.alpha == .5, 'another message must not reset the fade')
position.ABOVERIGHT('ABOVERIGHT'); tick()
assert(floatingToast.points.TOPLEFT[1] == chatHost and not floatingToast.points.BOTTOMLEFT)
assert(generalBg.points.TOPLEFT[1] == floatingToast and generalBg.points.TOPLEFT[4] == 26
    and generalBg.points.BOTTOMRIGHT[4] == 0)
position.BELOWLEFT('BELOWLEFT'); tick()
gb:fire('OnUpdate', 11); assert(generalBg.alpha == .1 and floatingToast.alpha == .5)
gb:fire('OnUpdate', 1)
assert(not floatingToast.shown and not general.shown and gb:IsVisible() and titleHandle:IsVisible() and generalBg.alpha == 0)

contextAction(gb, 'Unlock', 'Unlock, ---, Hide, Dock')
assert(not general.shown and floating.movable and floating.resizable and not localGrip:IsVisible(),
    'Unlock only affects that floating chat and does not force its history open')
generalMode.none('none')
channel(general, 'quiet floating message', 1)
assert(gb:IsVisible() and generalBg.alpha == 0 and sharedBg.alpha == 0 and not floatingToast.shown)
click(gb); assert(generalHistory:IsVisible() and generalBg.alpha == .2)
click(gb); assert(not general.shown and gb:IsVisible())
contextAction(gb, 'Lock', 'Lock, ---, Hide, Dock')
assert(not floating.movable and not floating.resizable and not localGrip:IsVisible())
generalMode.window('window')
channel(general, 'floating preview', 1)
assert(generalHistory:IsVisible() and db.generalChat.state == 'floating' and generalBg.alpha == 0)
assert(generalBg.points.BOTTOMRIGHT[1] == general)
gb:fire('OnUpdate', .15); assert(generalBg.alpha == .1 and general.alpha == .5)
gb:fire('OnUpdate', 11.85); assert(not general.shown and gb:IsVisible() and generalBg.alpha == 0)
click(gb); assert(generalHistory:IsVisible())

-- Hide a floating chat: remove its controls, keep its geometry, and move the draft to Shared.
partyInput:Show(); partyInput:SetFocus(); partyInput:SetText('floating draft'); partyInput:SetCursorPosition(3)
partyInput:fire('OnTabPressed')
assert(generalInput:IsVisible() and generalInput:GetText() == 'floating draft')
chatHost:HookScript('OnHide', function()
    assert(not gb:IsVisible() and not titleHandle:IsVisible() and not generalHistory:IsVisible())
end)
contextAction(gb, 'Hide', 'Unlock, ---, Hide, Dock'); tick()
assert(db.generalChat.state == 'hidden' and db.generalChat.previousState == 'floating')
assert(not gb:IsVisible() and not titleHandle:IsVisible() and not generalHistory:IsVisible())
assert(input:IsVisible() and input:GetText() == 'floating draft' and input:GetCursorPosition() == 3)
listChats('System Messages, Loot, General')
channel(general, 'hidden again', 1)
assert(toast.shown and toastText.text == '[Sender] hidden again' and not floating.shown)
pickChat('General')
assert(db.generalChat.state == 'floating' and placementOf(general) == floating and generalHistory:IsVisible() and not toast.shown)
assert(floating:GetWidth() == 260 and floating:GetHeight() == 180 and floating:GetLeft() == 590 and floating:GetTop() == 814)
assert(not grip:IsVisible() and not floating.movable and not floating.resizable, 'restoring from Shared must keep the lock')
assert(generalInput:IsVisible() and generalInput:GetText() == 'floating draft' and not input:IsVisible())
generalInput:fire('OnEscapePressed')

contextAction(general, 'Dock', 'Unlock, ---, Hide, Dock'); tick()
assert(general:GetParent() == chatHost and gb:GetParent() == chatHost and generalInput:GetParent() == chatHost,
    'docking must keep the window, button, and composer under their live host')
assert(generalHistory:IsVisible() and gb:IsVisible() and titleHandle:IsVisible(), 'the locked chat must render in the stack')
assert(db.generalChat.state == 'docked' and placementOf(general) == originalRow and not floating.shown)
assert(chatHost:GetFrameStrata() == 'MEDIUM' and originalRow.h >= 90)
assert(general.allPoints == chatHost and gb.points.TOPLEFT[1] == chatHost and titleHandle.points.LEFT[1] == gb)
assert(generalHistory:IsVisible() and gb:IsVisible() and not grip:IsVisible() and findPart(gb, 'WhisperIcon'))
generalMode.notification('notification')
click(gb); tick()
channel(general, 'docked toast', 1); tick()
assert(not general.shown and floatingToast:IsVisible() and floatingToast.parent == chatHost and placementOf(general) == originalRow)
assert(floatingToast.parts[1].text == '[Sender] docked toast' and floatingToast.h == 30 and not toast.shown)
assert(generalBg.points.BOTTOMRIGHT[1] == floatingToast and generalBg.points.BOTTOMRIGHT[4] == -26)
gb:fire('OnUpdate', 12); tick(); assert(not floatingToast.shown)
contextAction(gb, 'Undock'); tick()
assert(not generalHistory:IsVisible() and gb:IsVisible() and titleHandle:IsVisible() and not floating.movable)
contextAction(gb, 'Dock', 'Unlock, ---, Hide, Dock'); tick()
assert(placementOf(general) == originalRow and originalRow.h == 1 and not generalHistory:IsVisible())
assert(not floating.shown and gb:IsVisible() and titleHandle:IsVisible())
click(gb); assert(generalHistory:IsVisible())
contextAction(gb, 'Hide', 'Unlock, ---, Hide, Undock'); tick()
assert(db.generalChat.previousState == 'docked')
pickChat('General')
assert(db.generalChat.state == 'docked' and placementOf(general) == originalRow and generalHistory:IsVisible())
pickChat('System Messages')
assert(dropdown:IsVisible(), 'Shared stays visible while Loot is still hidden')
pickChat('Loot')
pickChat('Encounter')
pickChat('Progression')
assert(not dropdown:IsVisible() and not dropdown:IsMenuOpen())

-- Both placement and the previous state survive reloads.
contextAction(gb, 'Undock'); tick()
assert(placementOf(general) == floating and floating:GetWidth() == 260 and floating:GetHeight() == 180)
assert(floating:GetLeft() == 590 and floating:GetTop() == 814 and not grip:IsVisible() and not floating.movable)
contextAction(gb, 'Hide'); tick()
initialize(db)
general = nil
assert(db.generalChat.state == 'hidden' and db.generalChat.previousState == 'floating' and db.tradeChat.state == 'docked')
for _, f in ipairs(frames) do
    if f.kind == 'DropdownButton' and f.parent.parts[1] and f.parent.parts[1].text == 'Shared' then dropdown = f end
    if f.events.CHAT_MSG_CHANNEL and not general then general = f end
    if f.scripts.OnUpdate and f.parent == UIParent then driver = f end
end
pickChat('General', true)
assert(db.generalSettings.newMessageMode == 'window' and db.generalChat.state == 'hidden',
    'restore the last non-Notification setting after reload')
pickChat('General', true, true)
pickChat('General')
assert(db.generalChat.state == 'floating' and general:IsVisible())
floating = placementOf(general)
assert(floating:GetWidth() == 260 and floating:GetHeight() == 180)
assert(floating:GetLeft() == 590 and floating:GetTop() == 814)
assert(not floating.movable and not floating.resizable and not child(general, 'Button'):IsVisible())
initialize(db)
for _, f in ipairs(frames) do
    if f.events.CHAT_MSG_CHANNEL then general = f; break end
end
assert(db.generalChat.state == 'floating' and not general:IsVisible() and chatButton(general):IsVisible(),
    'reload collapses an open floating history and keeps its button')
floating = placementOf(general)
assert(floating:GetWidth() == 260 and floating:GetLeft() == 590)
-- Previously saved bounds with no lock preference start locked; an explicit unlock persists too.
db.generalChat.floating.adjusting = nil
initialize(db)
for _, f in ipairs(frames) do
    if f.events.CHAT_MSG_CHANNEL then general = f; break end
end
floating = placementOf(general)
assert(not floating.movable and not floating.resizable)
contextAction(chatButton(general), 'Unlock', 'Unlock, ---, Hide, Dock')
initialize(db)
for _, f in ipairs(frames) do
    if f.events.CHAT_MSG_CHANNEL then general = f; break end
end
floating = placementOf(general)
assert(floating.movable and floating.resizable and db.generalChat.floating.adjusting == true)
assert(floating:GetWidth() == 260 and floating:GetLeft() == 590)
-- Shared timing stays at its standard value even with old global values and different per-chat timeouts.
initialize({ global = { windowSeconds = 120 }, generalSettings = { overrideWindowSeconds = true, windowSeconds = 2 } })
local timingToast, timingChat
for _, f in ipairs(frames) do
    if f.scripts.OnUpdate and f.parent ~= UIParent then timingToast = f end
    if f.events.CHAT_MSG_CHANNEL and not timingChat then timingChat = f end
end
local function frame(delta, incoming)
    advanceToast(timingToast, delta, incoming and function() channel(timingChat, incoming, 1) end)
end
local function displaying(message, alpha)
    local expected = '[Sender] ' .. message
    assert(timingToast:IsShown() and timingToast.parts[1]:GetText() == expected, 'expected toast: ' .. expected)
    assert(math.abs(timingToast:GetAlpha() - (alpha or 1)) < .00001, 'unexpected opacity for ' .. expected)
end

frame(0, 'slow 1'); frame(9.5); displaying('slow 1')
frame(1); displaying('slow 1', .75)
frame(1.5); assert(not timingToast:IsShown())
frame(3, 'slow 2'); frame(10); displaying('slow 2')
frame(1); displaying('slow 2', .5)
frame(.25, 'during fade'); displaying('during fade', .5)
frame(.25); displaying('during fade')
frame(.25, 'fast 1'); displaying('fast 1')
frame(.25); displaying('fast 1')
frame(.25, 'fast 2'); displaying('fast 2')
frame(.5, 'fast 3'); displaying('fast 3')
frame(.75); displaying('fast 3', .875)
frame(1.75); assert(not timingToast:IsShown())

-- A stream already arriving below the timeout must still pick up a much faster rate within a few messages.
frame(12, 'quiet 1'); frame(5, 'quiet 2'); displaying('quiet 2')
frame(5, 'quiet 3'); displaying('quiet 3')
frame(.5, 'busy 1'); displaying('quiet 3')
frame(.5, 'busy 2'); displaying('quiet 3')
frame(.5, 'busy 3'); displaying('busy 1')
frame(.25); displaying('busy 1')
frame(.25, 'busy 4'); displaying('busy 2')
frame(.5); displaying('busy 3')
frame(.5); displaying('busy 4')
frame(.75); displaying('busy 4', .875)
frame(1.75); assert(not timingToast:IsShown())
frame(15, 'back to quiet'); frame(9.5); displaying('back to quiet')

-- Membership is independent of the saved layout and chat input destination.
do
    inParty, inGuild = false, false
    local membershipDB = {}
    initialize(membershipDB)
    local party, partyInput, guildChat, guildInput, localComposer, composerBinding
    local sharedToast, sharedComposer
    for _, f in ipairs(frames) do
        if f.events.CHAT_MSG_PARTY then party = f end
        if f.events.CHAT_MSG_GUILD then guildChat = f end
        if f.events.CHAT_MSG_SAY then localComposer = child(f.parent, 'EditBox') end
        if f.name == 'StackChatOpenChatButton' then composerBinding = f end
        if f.kind == 'DropdownButton' and f.parent.parts[1] and f.parent.parts[1].text == 'Shared' then dropdown = f end
        if f.scripts.OnUpdate and f.parent == UIParent then driver = f end
        if f.scripts.OnUpdate and f.parent ~= UIParent then sharedToast = f end
        if not sharedComposer and f.kind == 'EditBox' then sharedComposer = f end
    end
    partyInput, guildInput = child(party.parent, 'EditBox'), child(guildChat.parent, 'EditBox')
    local partyButton, guildButton = chatButton(party), chatButton(guildChat)
    local function emit(event, ...)
        for _, f in ipairs(frames) do
            if f.events[event] then f:fire('OnEvent', event, ...) end
        end
    end
    assert(not partyButton:IsVisible() and not guildButton:IsVisible(), 'neither chat is available when solo and unguilded')
    assert(placementOf(party).h == 0 and placementOf(guildChat).h == 0, 'unavailable chats must leave no gap')
    composerBinding:fire('OnClick', 'LeftButton')
    localComposer:fire('OnTabPressed')
    assert(localComposer:HasFocus() and not sharedComposer:IsVisible()
        and not partyInput:IsShown() and not guildInput:IsShown(), 'Tab keeps focus when only one chat is available')
    localComposer:fire('OnEscapePressed')

    inParty = true; emit('GROUP_ROSTER_UPDATE')
    tick()
    assert(not party:IsVisible() and partyButton:IsVisible() and placementOf(party).h == 1)
    click(partyButton)
    assert(not guildButton:IsVisible())
    localComposer:Show(); localComposer:SetFocus()
    localComposer:SetText('/p'); localComposer:fire('OnTabPressed')
    assert(partyInput:IsVisible())
    inParty = false; emit('GROUP_ROSTER_UPDATE')
    assert(not partyButton:IsVisible() and placementOf(party).h == 0 and not partyInput:IsShown())
    composerBinding:fire('OnClick', 'LeftButton')
    assert(localComposer:IsVisible(), 'Enter must not reopen an unavailable chat')
    localComposer:SetText('/p'); localComposer:fire('OnTabPressed')
    assert(localComposer:IsVisible() and not partyInput:IsShown(), 'slash shortcuts must not open unavailable chats')
    localComposer:fire('OnEscapePressed')

    inParty = true; emit('GROUP_JOINED')
    assert(party:IsVisible())
    click(partyButton)
    inParty = false; emit('GROUP_LEFT')
    assert(not partyButton:IsVisible() and placementOf(party).h == 0)
    inParty = true; emit('GROUP_JOINED')
    assert(partyButton:IsVisible() and not party:IsVisible())
    inParty = false; emit('GROUP_LEFT')

    inGuild = true; emit('PLAYER_GUILD_UPDATE', 'player')
    tick()
    assert(not guildChat:IsVisible() and guildButton:IsVisible() and placementOf(guildChat).h == 1)
    click(guildButton)
    assert(not partyButton:IsVisible())
    contextAction(guildButton, 'Undock'); contextAction(guildButton, 'Lock'); tick()
    local guildFloat = placementOf(guildChat)
    local guildX, guildY = guildFloat:GetLeft(), guildFloat:GetTop()
    local guildW, guildH = guildFloat:GetWidth(), guildFloat:GetHeight()
    inGuild = false; emit('PLAYER_GUILD_UPDATE', 'player')
    assert(not guildChat:IsVisible() and not guildButton:IsVisible() and not guildFloat:IsShown())
    assert(membershipDB.guildChat.state == 'floating' and not membershipDB.guildChat.floating.adjusting)
    inGuild = true; emit('PLAYER_GUILD_UPDATE', 'player')
    assert(guildChat:IsVisible() and guildButton:IsVisible() and placementOf(guildChat) == guildFloat)
    assert(guildFloat:GetLeft() == guildX and guildFloat:GetTop() == guildY and guildFloat:GetWidth() == guildW and guildFloat:GetHeight() == guildH and not guildFloat.movable)

    contextAction(guildButton, 'Hide'); tick()
    listChats('Guild, System Messages, Loot, General, Trade')
    emit('CHAT_MSG_GUILD', 'guild message', 'Member')
    assert(sharedToast:IsVisible())
    click(dropdown)
    inGuild = false; emit('PLAYER_GUILD_UPDATE', 'player')
    assert(not dropdown:IsMenuOpen() and not sharedToast:IsVisible() and membershipDB.guildChat.state == 'hidden')
    emit('CHAT_MSG_GUILD', 'no longer a member', 'Member')
    assert(not sharedToast:IsVisible())
    listChats('System Messages, Loot, General, Trade')
    inGuild = true; emit('PLAYER_ENTERING_WORLD')
    listChats('Guild, System Messages, Loot, General, Trade')
    assert(not guildButton:IsVisible() and membershipDB.guildChat.state == 'hidden')
end

do
    local lootDB, registered = {}, {}
    local registerSubcategory = Settings.RegisterCanvasLayoutSubcategory
    Settings.RegisterCanvasLayoutSubcategory = function(_, _, title) registered[title] = true end
    initialize(lootDB)
    Settings.RegisterCanvasLayoutSubcategory = registerSubcategory
    for _, title in ipairs({'Local', 'Guild', 'Party', 'System Messages', 'Loot', 'General', 'Trade', 'Whispers'}) do
        assert(registered[title], 'missing settings category: ' .. title)
    end
    assert(lootDB.lootChat.state == 'hidden')
    assert(lootDB.lootSettings.newMessageMode == 'notification')

    local lootChat, systemChat, sharedToast
    for _, f in ipairs(frames) do
        if f.events.CHAT_MSG_LOOT then lootChat = f end
        if f.events.CHAT_MSG_SYSTEM then systemChat = f end
        if f.kind == 'DropdownButton' and f.parent.parts[1] and f.parent.parts[1].text == 'Shared' then dropdown = f end
        if f.scripts.OnUpdate and f.parent == UIParent then driver = f end
        if f.scripts.OnUpdate and f.parent ~= UIParent then sharedToast = f end
    end
    local history, systemHistory = child(lootChat, 'ScrollingMessageFrame'), child(systemChat, 'ScrollingMessageFrame')
    assert(not child(lootChat.parent, 'EditBox'), 'Loot must be receive-only')
    local function emit(event, text)
        for _, f in ipairs(frames) do
            if f.events[event] then f:fire('OnEvent', event, text, 'Other Player') end
        end
    end
    ChatTypeInfo.LOOT = {r = 0, g = 1, b = 0}
    ChatTypeInfo.MONEY = {r = 1, g = .8, b = 0}
    ChatTypeInfo.CURRENCY = {r = .5, g = .4, b = 1}
    local function checkMessage(event, text, color)
        local count = #history.messages
        emit(event, text)
        assert(#history.messages == count + 1 and history.messages[count + 1] == text)
        local r, g, b = unpack(history.messageColor)
        assert(r == color.r and g == color.g and b == color.b)
    end
    local item = 'Other Player receives loot: |cffffffff|Hitem:117|h[Tough Jerky]|h|r.'
    checkMessage('CHAT_MSG_LOOT', item, ChatTypeInfo.LOOT)
    assert(sharedToast:IsVisible() and sharedToast.parts[1]:GetText() == item)
    pickChat('Loot')
    assert(lootChat:IsVisible() and lootDB.lootChat.state == 'docked')
    assert(history.messages[1] == item and not sharedToast:IsVisible())
    checkMessage('CHAT_MSG_MONEY', 'You loot 2 Silver', ChatTypeInfo.MONEY)
    checkMessage('CHAT_MSG_CURRENCY', 'You receive currency: 10 Valor.', ChatTypeInfo.CURRENCY)
    assert(#systemHistory.messages == 0, 'loot should not be duplicated in System Messages')
    emit('CHAT_MSG_SYSTEM', 'A separate system message')
    assert(#history.messages == 3 and #systemHistory.messages == 1)
end

-- Scrolling a Loot preview should open history and keep it open while reading older messages.
do
    for _, placement in ipairs({'docked', 'floating'}) do
        for _, mode in ipairs({'window', 'notification'}) do
            initialize({ lootChat = { state = placement }, lootSettings = { newMessageMode = mode, windowSeconds = 2 } })
            local loot, notification
            for _, f in ipairs(frames) do if f.events.CHAT_MSG_LOOT then loot = f end end
            for _, f in ipairs(frames) do
                if f.parent == loot.parent and f.hyperlinks then notification = f end
            end
            local button, history = child(loot.parent, 'Button'), child(loot, 'ScrollingMessageFrame')
            function history:ScrollUp() self:SetScrollOffset(math.min(#self.messages - 1, self:GetScrollOffset() + 1)) end
            function history:ScrollDown() self:SetScrollOffset(math.max(0, self:GetScrollOffset() - 1)) end
            function history:ScrollToBottom() self:SetScrollOffset(0) end
            local addMessage = history.AddMessage
            function history:AddMessage(...)
                addMessage(self, ...)
                if self:GetScrollOffset() > 0 then self:ScrollUp() end -- Forever keeps the older line in view.
            end
            for i = 1, 20 do loot:fire('OnEvent', 'CHAT_MSG_LOOT', 'Loot ' .. i) end
            local preview = mode == 'notification' and notification or history
            assert(preview:IsVisible() and preview.mouseWheel == true, 'visible Loot previews must accept the mouse wheel')
            preview:fire('OnMouseWheel', 1)
            assert(history:IsVisible() and not notification:IsVisible() and history:GetScrollOffset() == 1,
                'scrolling up on a Loot preview should open and scroll the history')
            loot:fire('OnEvent', 'CHAT_MSG_MONEY', 'You loot 3 Silver')
            button:fire('OnUpdate', 3)
            assert(history:IsVisible() and history:GetScrollOffset() == 2,
                'new loot and the old preview timeout must not interrupt reading scrollback')
            history:fire('OnMouseWheel', -1)
            loot:fire('OnMouseWheel', -1)
            assert(history:GetScrollOffset() == 0, 'scroll down over text or window padding to return to the latest loot')
            loot:fire('OnMouseWheel', 1)
            click(button)
            assert(not history:IsVisible(), 'a window opened by scrolling can still be minimized')
            loot:fire('OnEvent', 'CHAT_MSG_CURRENCY', 'New currency')
            if mode == 'notification' then
                click(button)
                assert(history:IsVisible() and history:GetScrollOffset() == 0, 'reopening with unread loot should start at the bottom')
            end
        end
    end
end

do
    local timeoutDB = { global = { windowSeconds = 29 },
        settings = { hiddenMessageMode = 'window', overrideWindowSeconds = false, windowSeconds = 60 },
        guildSettings = { overrideWindowSeconds = true, windowSeconds = 6 },
        whisperSettings = { overrideWindowSeconds = true, windowSeconds = 2 } }
    initialize(timeoutDB)
    local function durationDropdown(panelTitle, label)
        for _, f in ipairs(frames) do
            if f.kind == 'DropdownButton' and f.parent.parts[1] and f.parent.parts[1]:GetText() == panelTitle
                and f.points.TOPLEFT and f.points.TOPLEFT[1]:GetText() == label then return f end
        end
    end
    for _, f in ipairs(frames) do
        for _, part in ipairs(f.parts) do
            assert(part:GetText() ~= 'Default visibility timeout' and part:GetText() ~= 'Override default visibility timeout',
                'the old global setting and override checkboxes must not be registered')
        end
    end
    local localTimeout = assert(durationDropdown('Local', 'Visibility timeout'))
    local guildTimeout = assert(durationDropdown('Guild', 'Visibility timeout'))
    local whisperTimeout = assert(durationDropdown('Whispers', 'Visibility timeout'))
    assert(timeoutDB.settings.newMessageMode == 'window' and timeoutDB.settings.hiddenMessageMode == nil)
    assert(timeoutDB.global.windowSeconds == nil and timeoutDB.settings.overrideWindowSeconds == nil
        and timeoutDB.guildSettings.overrideWindowSeconds == nil and timeoutDB.whisperSettings.overrideWindowSeconds == nil)
    assert(localTimeout:GetText() == '30s' and localTimeout:IsEnabled(), 'inherit the old effective value, not an inactive override')
    assert(guildTimeout:GetText() == '5s' and guildTimeout:IsEnabled(), 'migrate previously active overrides')
    assert(whisperTimeout:GetText() == '2s' and whisperTimeout:IsEnabled(), 'separate whispers retain their timeout')
    local function selectTimeout(control, value, label)
        click(control)
        assert(menuLabels(menu) == '2s, 5s, 10s, 30s, 1m, 2m')
        control.choices[value](value)
        control:CloseMenu()
        control:SignalUpdate()
        assert(control:GetText() == label)
    end
    selectTimeout(localTimeout, 5, '5s')
    selectTimeout(guildTimeout, 60, '1m')
    assert(timeoutDB.settings.windowSeconds == 5 and timeoutDB.guildSettings.windowSeconds == 60
        and timeoutDB.whisperSettings.windowSeconds == 2)

    local localWindow, lootWindow, sharedToast
    for _, f in ipairs(frames) do
        if f.events.CHAT_MSG_SAY then localWindow = f end
        if f.events.CHAT_MSG_LOOT then lootWindow = f end
        if f.scripts.OnUpdate and f.parent ~= UIParent then sharedToast = f end
    end
    local button = chatButton(localWindow)
    localWindow:fire('OnEvent', 'CHAT_MSG_SAY', 'Testing a chat timeout', 'Sender')
    button:fire('OnUpdate', 4.75); assert(localWindow:IsVisible() and localWindow:GetAlpha() == 1)
    button:fire('OnUpdate', 1.25); assert(localWindow:GetAlpha() == .5)
    button:fire('OnUpdate', 1); assert(not localWindow:IsVisible())

    lootWindow:fire('OnEvent', 'CHAT_MSG_LOOT', 'Testing standard Shared timing')
    advanceToast(sharedToast, 9.75); assert(sharedToast:IsVisible() and sharedToast:GetAlpha() == 1)
    advanceToast(sharedToast, 1.25); assert(sharedToast:GetAlpha() == .5)
    advanceToast(sharedToast, 1); assert(not sharedToast:IsVisible())
    initialize(timeoutDB)
    assert(durationDropdown('Local', 'Visibility timeout'):GetText() == '5s')
    assert(durationDropdown('Guild', 'Visibility timeout'):GetText() == '1m')
end

-- Native bag and chat item links share one insertion route.
do
    local itemPayload = 'item:117'
    local itemLink = '|cffffffff|H' .. itemPayload .. '|h[Tough Jerky]|h|r'
    local shift, splits, stockCalls = true, 0, 0
    local stockInput = widget('EditBox', nil, UIParent)
    stockInput:SetMaxBytes(1280)
    local function stockInsert(text, source)
        stockCalls = stockCalls + 1
        if stockInput:HasFocus() then stockInput:Insert(text); return true end
        return false, source
    end
    ChatFrameUtil = { InsertLink = stockInsert }
    ChatEdit_InsertLink = stockInsert
    local function bagClick()
        if shift and ChatFrameUtil.InsertLink(itemLink) then return end
        splits = splits + 1
    end
    local tooltip
    function SetItemRef(link, text, button, frame)
        if not (shift and ChatFrameUtil.InsertLink(text)) then tooltip = {link, text, button, frame} end
    end
    initialize({})
    local localWindow, sharedComposer, sharedToast, openChat
    for _, f in ipairs(frames) do
        if f.events.CHAT_MSG_SAY then localWindow = f end
        if f.kind == 'EditBox' and not sharedComposer then sharedComposer = f end
        if f.name == 'StackChatOpenChatButton' then openChat = f end
        if f.scripts.OnUpdate and f.hyperlinks == true then sharedToast = f end
        if f.scripts.OnUpdate and f.parent == UIParent then driver = f end
    end
    local composer = child(localWindow.parent, 'EditBox')
    local history = child(localWindow, 'ScrollingMessageFrame')
    local toast
    for _, f in ipairs(frames) do
        if f.parent == localWindow.parent and f.hyperlinks == true then toast = f end
    end
    local function clickLink(frame, button)
        assert(frame:IsVisible() and frame.hyperlinks == true)
        frame:fire('OnHyperlinkClick', itemPayload, itemLink, button or 'LeftButton')
    end
    local function incoming()
        localWindow:fire('OnEvent', 'CHAT_MSG_SAY', 'Selling ' .. itemLink, 'Other Player')
    end

    bagClick(); assert(splits == 1 and stockCalls == 1 and composer:GetText() == '')
    local handled, source = ChatFrameUtil.InsertLink(itemLink, 'native')
    assert(handled == false and source == 'native', 'unused links must return Blizzard’s original result')
    stockInput:SetFocus(); bagClick(); stockInput:ClearFocus()
    assert(splits == 1 and stockCalls == 3 and stockInput:GetText() == itemLink)

    composer:Show(); composer:SetFocus()
    assert(composer:HasFocus() and composer.visibleBytes == 255)
    local prefix = ('a'):rep(230)
    composer:SetText(prefix .. ' end'); composer:SetCursorPosition(#prefix)
    bagClick()
    local draft = prefix .. itemLink .. ' end'
    assert(composer:GetText() == draft and #draft > 255 and splits == 1 and stockCalls == 3,
        'bag shift-click should insert the whole link at the cursor and consume the click')
    composer:fire('OnEnterPressed')
    assert(sent[#sent][1] == draft and sent[#sent][2] == 'SAY' and not composer:HasFocus())

    click(chatButton(localWindow))
    incoming()
    assert(history.messages[1] == '[Other Player] says: Selling ' .. itemLink)
    assert(history.mouseWheel == true and history.propagatesClicks == true)
    local scroll = 0
    function history:ScrollUp() scroll = scroll + 1 end
    history:fire('OnMouseWheel', 1); assert(scroll == 1)
    shift = false
    clickLink(history, 'RightButton'); assert(not tooltip)
    clickLink(history)
    assert(tooltip[1] == itemPayload and tooltip[2] == itemLink and tooltip[3] == 'LeftButton' and tooltip[4] == history)

    openChat:fire('OnClick', 'LeftButton')
    shift = true
    clickLink(history); assert(composer:GetText() == itemLink and tooltip[4] == history and stockCalls == 3)
    composer:fire('OnEscapePressed')
    shift = false
    click(chatButton(localWindow)); incoming(); tick()
    assert(not history:IsVisible() and toast.parts[1]:GetText():find(itemLink, 1, true))
    clickLink(toast); assert(tooltip[4] == toast)

    openChat:fire('OnClick', 'LeftButton')
    contextAction(chatButton(localWindow), 'Hide')
    assert(sharedComposer:HasFocus() and not composer:IsVisible())
    shift = true
    bagClick(); assert(sharedComposer:GetText() == itemLink and splits == 1)
    assert(ChatEdit_InsertLink(itemLink) == true and sharedComposer:GetText() == itemLink .. itemLink)
    sharedComposer:fire('OnEscapePressed')
    shift = false
    incoming()
    assert(sharedToast.parts[1]:GetText():find(itemLink, 1, true))
    clickLink(sharedToast); assert(tooltip[4] == sharedToast)

    ChatFrameUtil, ChatEdit_InsertLink, SetItemRef = nil, nil, nil
end

-- Native player menus take priority over StackChat's layout menu on sender links.
do
    local oldPlayerLink, oldBNPlayerLink, oldItemRef = GetPlayerLink, GetBNPlayerLink, SetItemRef
    local oldUtil, oldSecret = ChatFrameUtil, issecretvalue
    local oldPlayerInfo, oldColors = GetPlayerInfoByGUID, RAID_CLASS_COLORS
    function GetPlayerInfoByGUID(guid)
        assert(guid == 'Player-1-ABCD' or guid == 'Player-1-FFFF')
        if guid == 'Player-1-ABCD' then return 'Mage', 'MAGE' end
    end
    RAID_CLASS_COLORS = { MAGE = { WrapTextInColorCode = function(_, name) return '|cff3fc7eb' .. name .. '|r' end } }
    local nativeClick, nativeTell
    local function link(payload, label) return '|H' .. payload .. '|h' .. label .. '|h' end
    function GetPlayerLink(name, label, lineID, chatType)
        local payload = 'player:' .. name
        if lineID then payload = payload .. ':' .. lineID .. ':' .. chatType .. ':' end
        return link(payload, label)
    end
    function GetBNPlayerLink(name, label, accountID, lineID, chatType, target)
        return link('BNplayer:' .. name .. ':' .. accountID .. ':' .. (lineID or 0) .. ':' .. chatType .. ':' .. target, label)
    end
    function SetItemRef(payload, text, button, frame) nativeClick = {payload, text, button, frame} end
    ChatFrameUtil = { SendTellWithMessage = function(...) nativeTell = {...} end }
    initialize({global = {hideStockChat = false, separateWhispers = false}, settings = {showLastNames = false}})
    local localWindow, whispers, sharedToast, showLastNames
    for _, f in ipairs(frames) do
        for _, part in ipairs(f.parts) do
            if part:GetText() == 'Show player last names' then
                assert(not showLastNames and not f:GetParent() and f.parts[1]:GetText() == 'StackChat',
                    'the names checkbox belongs only to the main settings')
                showLastNames = part.points.LEFT[1]
            end
        end
        if f.events.CHAT_MSG_SAY then localWindow = f end
        if f.events.CHAT_MSG_WHISPER then whispers = f end
        if f.scripts.OnUpdate and f.hyperlinks then sharedToast = f end
        if f.scripts.OnUpdate and f.parent == UIParent then driver = f end
    end
    assert(showLastNames and not showLastNames:GetChecked() and StackChatDB.global.showLastNames == false,
        'preserve the old Local preference when moving it to the global checkbox')
    local function setLastNames(show)
        showLastNames:SetChecked(show); showLastNames:fire('OnClick')
        assert(StackChatDB.global.showLastNames == show)
    end
    local history = child(localWindow, 'ScrollingMessageFrame')
    local payload = 'player:Other Player-Realm:17:SAY:'
    local playerLink = link(payload, '[|cff3fc7ebOther|r]')
    local fullPlayerLink = link(payload, '[|cff3fc7ebOther Player-Realm|r]')
    local function incoming()
        localWindow:fire('OnEvent', 'CHAT_MSG_SAY', 'hello', 'Other Player-Realm', nil, nil, nil, nil,
            nil, nil, nil, nil, 17, 'Player-1-ABCD')
    end
    click(chatButton(localWindow))
    incoming()
    assert(history.messages[1] == playerLink .. ' says: hello', 'class color and shortening must only affect the link label')
    history:fire('OnHyperlinkEnter', payload, playerLink)
    menu = nil
    localWindow:fire('OnMouseUp', 'RightButton')
    history:fire('OnHyperlinkClick', payload, playerLink, 'RightButton')
    assert(not menu and nativeClick[1] == payload and nativeClick[3] == 'RightButton' and nativeClick[4] == history,
        'the layout menu must not compete with the native player menu')
    ChatFrameUtil.SendTellWithMessage('Other Player-Realm', '', history)
    assert(nativeTell[1] == 'Other Player-Realm' and nativeTell[3] == nil,
        'stock whisper actions must not use the StackChat menu owner as an edit box')
    history:fire('OnHyperlinkLeave')
    localWindow:fire('OnMouseUp', 'RightButton')
    assert(menu and menuLabels(menu) == 'Unlock, ---, Hide, Undock', 'ordinary right-click should still open the layout menu')
    menu = nil

    localWindow:fire('OnEvent', 'CHAT_MSG_MONSTER_SAY', 'growl', 'Angry Wolf')
    assert(history.messages[2] == 'Angry Wolf says: growl')
    localWindow:fire('OnEvent', 'CHAT_MSG_TEXT_EMOTE', 'Other Player-Realm waves.', 'Other Player-Realm')
    assert(history.messages[3] == link('player:Other Player-Realm', '[Other]') .. ' waves.')
    issecretvalue = function(value) return value == 'Restricted Player' or value == 'player:Restricted' end
    localWindow:fire('OnEvent', 'CHAT_MSG_SAY', 'private', 'Restricted Player')
    assert(history.messages[4] == 'Restricted Player says: private')
    nativeClick = nil
    history:fire('OnHyperlinkClick', 'player:Restricted', 'Restricted Player', 'RightButton')
    assert(not nativeClick, 'restricted links must not be forwarded')
    issecretvalue = oldSecret

    setLastNames(true)
    assert(history.messages[1] == fullPlayerLink .. ' says: hello', 'toggle must redraw existing history')
    incoming()
    assert(history.messages[5] == fullPlayerLink .. ' says: hello')
    localWindow:fire('OnEvent', 'CHAT_MSG_SAY', 'unknown class', 'New Player', nil, nil, nil, nil,
        nil, nil, nil, nil, nil, 'Player-1-FFFF')
    assert(history.messages[6] == link('player:New Player', '[New Player]') .. ' says: unknown class')

    local bnPayload = 'BNplayer:Real Friend:42:19:BN_WHISPER:'
    local bnHistory = child(whispers, 'ScrollingMessageFrame')
    whispers:fire('OnEvent', 'CHAT_MSG_BN_WHISPER', 'hi', 'Real Friend', nil, nil, nil, nil, nil, nil, nil, nil, 19, nil, 42)
    assert(bnHistory.messages[1] == link(bnPayload, '[Real Friend]') .. ' hi')
    bnHistory:fire('OnHyperlinkClick', bnPayload, link(bnPayload, '[Real Friend]'), 'RightButton')
    assert(nativeClick[1] == bnPayload and nativeClick[4] == bnHistory)
    whispers:fire('OnEvent', 'CHAT_MSG_BN_WHISPER', 'hi', 'No Account')
    assert(bnHistory.messages[2] == '[No Account] hi', 'never treat an unresolved Battle.net sender as a character')
    setLastNames(false)
    assert(history.messages[1] == playerLink .. ' says: hello' and bnHistory.messages[1] == link(bnPayload, '[Real]') .. ' hi',
        'all chat histories use the global toggle')

    click(chatButton(localWindow)); incoming(); tick()
    local toast
    for _, f in ipairs(frames) do
        if f.parent == localWindow.parent and f.hyperlinks then toast = f end
    end
    assert(toast:IsVisible() and toast.parts[1]:GetText() == playerLink .. ' says: hello')
    toast:fire('OnHyperlinkClick', payload, playerLink, 'RightButton')
    assert(nativeClick[4] == toast)
    setLastNames(true)
    assert(toast.parts[1]:GetText() == fullPlayerLink .. ' says: hello', 'redraw docked toasts immediately')
    setLastNames(false)
    contextAction(chatButton(localWindow), 'Hide'); incoming()
    assert(sharedToast:IsVisible() and sharedToast.parts[1]:GetText() == playerLink .. ' says: hello')
    sharedToast:fire('OnHyperlinkClick', payload, playerLink, 'RightButton')
    assert(nativeClick[4] == sharedToast)
    setLastNames(true)
    assert(sharedToast.parts[1]:GetText() == fullPlayerLink .. ' says: hello', 'redraw the current Shared notification')
    setLastNames(false)

    local oldFriends, oldTimer, oldShift, oldSystem = C_FriendList, C_Timer, IsShiftKeyDown, ChatTypeInfo.SYSTEM
    local oldNameUtil, oldWhoTag = C_NameUtil, WHO_TAG_EXACT
    local filter, whoToUI, timer, results, queries = nil, nil, nil, {}, 0
    WHO_TAG_EXACT = 'n-'
    C_NameUtil = { ReplaceSurnameSeparatorWithLinkSeparator = function(name)
        assert(name == 'Other Player-Realm', 'the lookup must use the full name, not the shortened label')
        return 'Other_Player-Realm'
    end }
    ChatTypeInfo.SYSTEM = {r = .9, g = .8, b = .7}
    C_Timer = { After = function(_, callback) timer = callback end }
    C_FriendList = {
        SetWhoToUi = function(value) whoToUI = value end,
        SendWho = function(query) filter = query; queries = queries + 1; assert(whoToUI) end,
        GetNumWhoResults = function() return #results end,
        GetWhoInfo = function(i) return results[i] end,
    }
    local shifted = true
    IsShiftKeyDown = function() return shifted end
    nativeClick = nil
    local before = #history.messages
    history:fire('OnHyperlinkClick', payload, playerLink, 'LeftButton')
    assert(not nativeClick and queries == 1 and filter == 'n-Other_Player-Realm')
    local lookup
    for _, f in ipairs(frames) do if f.events.WHO_LIST_UPDATE then lookup = f end end
    assert(lookup and whoToUI)
    results = {{fullName = 'Other Player-WrongRealm'}}
    lookup:fire('OnEvent', 'WHO_LIST_UPDATE')
    assert(#history.messages == before and whoToUI, 'ignore unrelated Who results')
    results[2] = {fullName = 'Other Player-Realm', level = 60, classStr = 'Mage', fullGuildName = 'The Guild', area = 'Stormwind City'}
    lookup:fire('OnEvent', 'WHO_LIST_UPDATE')
    assert(#history.messages == before + 3 and history.messages[before + 1] == 'Other Player <The Guild>')
    assert(history.messages[before + 2] == 'Level 60 Mage' and history.messages[before + 3] == 'Stormwind City')
    local red, green, blue = unpack(history.messageColor)
    assert(red == .9 and green == .8 and blue == .7 and #bnHistory.messages == 2)
    assert(not whoToUI and not lookup.events.WHO_LIST_UPDATE)
    timer()
    assert(#history.messages == before + 3, 'a finished lookup must not time out')

    sharedToast:fire('OnHyperlinkClick', payload, playerLink, 'LeftButton')
    lookup:fire('OnEvent', 'WHO_LIST_UPDATE')
    assert(queries == 2 and #history.messages == before + 6, 'Shared toast results go to the originating chat')
    toast:fire('OnHyperlinkClick', payload, playerLink, 'LeftButton')
    timer()
    assert(queries == 3 and not whoToUI and history.messages[before + 7] == 'No Who result for Other Player-Realm.')
    shifted = false
    history:fire('OnHyperlinkClick', payload, playerLink, 'LeftButton')
    assert(queries == 3 and nativeClick[1] == payload, 'ordinary clicks still use the native handler')
    C_FriendList, C_Timer, IsShiftKeyDown, ChatTypeInfo.SYSTEM = oldFriends, oldTimer, oldShift, oldSystem
    C_NameUtil, WHO_TAG_EXACT = oldNameUtil, oldWhoTag

    GetPlayerLink, GetBNPlayerLink, SetItemRef = oldPlayerLink, oldBNPlayerLink, oldItemRef
    ChatFrameUtil, issecretvalue = oldUtil, oldSecret
    GetPlayerInfoByGUID, RAID_CLASS_COLORS = oldPlayerInfo, oldColors
end
-- Docked notification previews must not exceed the corresponding expanded history.
do
    for _, bounds in ipairs({
        { stackHeight = 90, corner = 'BELOWLEFT' },
        { stackHeight = 118, corner = 'ABOVERIGHT' },
        { stackHeight = 260, corner = 'BELOWRIGHT' },
        { stackHeight = 260, maxHeight = 460, corner = 'BELOWLEFT' },
        { height = 144, corner = 'ABOVELEFT' },
        { corner = 'BELOWLEFT' },
    }) do
        local previewDB = {
            stack = { maxHeight = bounds.maxHeight or 10000 }, global = { buttonCorner = bounds.corner },
            localChat = { stackHeight = bounds.stackHeight, height = bounds.height },
            settings = { newMessageMode = 'notification' },
        }
        initialize(previewDB)
        local chat, preview
        for _, f in ipairs(frames) do
            if f.events.CHAT_MSG_SAY then chat = f end
            if f.scripts.OnUpdate and f.parent == UIParent then driver = f end
        end
        for _, f in ipairs(frames) do
            if f.parent == chat.parent and f ~= chat and f.hyperlinks == true then preview = f end
        end
        local row, button = placementOf(chat), child(chat.parent, 'Button')
        click(button); tick()
        local expandedHeight = row:GetHeight()
        click(button); tick()
        for i = 1, 40 do
            chat:fire('OnEvent', 'CHAT_MSG_SAY', 'notification ' .. i, 'Sender')
            tick(); tick()
            assert(row:GetHeight() <= expandedHeight and preview:GetHeight() <= expandedHeight,
                'docked notifications must never grow beyond expanded history height')
        end
        assert(preview.parts[1]:GetText():find('notification 40', 1, true), 'the newest notification remains visible')
        assert(not preview.parts[40] or not preview.parts[40]:IsShown(), 'older notifications must be omitted at the height limit')
        chat:fire('OnEvent', 'CHAT_MSG_SAY', ('wrapped message '):rep(100), 'Sender')
        tick(); tick()
        assert(preview.parts[1]:IsShown() and row:GetHeight() <= expandedHeight)
        previewDB.stack.width = 220
        chat:fire('OnEvent', 'CHAT_MSG_SAY', 'after narrowing', 'Sender'); tick(); tick()
        assert(preview:GetWidth() == 220 and row:GetHeight() <= expandedHeight,
            'rewrapping notifications must preserve the expanded-height bound')
        button:fire('OnUpdate', 12); tick()
        assert(not preview:IsShown() and row:GetHeight() == 1, 'expired notifications release their layout space')
        click(button); tick()
        assert(row:GetHeight() == expandedHeight and chat:IsVisible(), 'notification growth must not change the expanded size')
    end
end

-- Persisted scrollback is throttled, bounded, scoped, and folded into the history only on first view.
do
    local oldGroup, oldGuild = inParty, inGuild
    inParty, inGuild = true, true
    local oldTimer, oldGUID, oldClub, oldBattleNet = C_Timer, UnitGUID, C_Club, C_BattleNet
    local oldDate, oldLocale, oldMonths, oldNow, oldSecret = date, GetLocale, CALENDAR_FULLDATE_MONTH_NAMES, now, issecretvalue
    local timers, today, guildID, character = {}, '261206', 'guild-one', 'Player-A'
    local locale = 'enUS'
    local function schedule(delay, callback)
        local timer = { at = now + delay, callback = callback, Cancel = function(self) self.cancelled = true end }
        timers[#timers + 1] = timer
        return timer
    end
    C_Timer = { After = schedule, NewTimer = schedule }
    function UnitGUID(unit) assert(unit == 'player'); return character end
    C_Club = { GetGuildClubId = function() return guildID end }
    C_BattleNet = { GetAccountInfoByID = function(id)
        if id == 41 or id == 42 then return { battleTag = 'StableFriend#1234' } end
    end }
    date = function(format, ...)
        if format == '%y%m%d' then return today end
        return os.date(format, ...)
    end
    GetLocale = function() return locale end
    CALENDAR_FULLDATE_MONTH_NAMES = { [12] = 'décembre' }
    issecretvalue = function(value) return value == 'restricted' or value == 'Player-Restricted' end
    local oldPlayerInfo, oldColors, oldLink = GetPlayerInfoByGUID, RAID_CLASS_COLORS, GetPlayerLink
    local oldGuildColor, oldWhisperColor, oldColorAPI = ChatTypeInfo.GUILD, ChatTypeInfo.WHISPER_INFORM, C_ChatInfo.GetColorForChatType
    local nativeGuildColor = { r = .25, g = 1, b = .25 }
    ChatTypeInfo.GUILD = { r = 1, g = 1, b = 1 } -- Blizzard's placeholder before chat settings load.
    C_ChatInfo.GetColorForChatType = function(chatType)
        if chatType == 'GUILD' then return nativeGuildColor end
    end
    ChatTypeInfo.WHISPER_INFORM = { r = 1, g = .4, b = 1 }
    GetPlayerInfoByGUID = function(guid)
        if guid == 'Player-1-ABCD' then return 'Mage', 'MAGE' end
        assert(guid == 'Player-1-EFAB', 'do not inspect restricted GUIDs')
        return 'Unknown', 'restricted'
    end
    RAID_CLASS_COLORS = { MAGE = { WrapTextInColorCode = function(_, name) return '|cff3fc7eb' .. name .. '|r' end } }
    GetPlayerLink = function(name, label, lineID, chatType)
        return '|Hplayer:' .. name .. (lineID and ':' .. lineID .. ':' .. chatType .. ':' or '') .. '|h' .. label .. '|h'
    end
    local function advance(seconds)
        now = now + seconds
        for _, timer in ipairs(timers) do
            if not timer.cancelled and timer.at <= now then
                timer.cancelled = true
                timer.callback()
            end
        end
    end
    local function emit(event, text, sender, accountID, guid, lineID)
        for _, f in ipairs(frames) do
            if f.events[event] then
                f:fire('OnEvent', event, text, sender, nil,nil,nil,nil,nil,nil,nil,nil,lineID,guid,accountID)
            end
        end
    end
    local function historyFor(event)
        for _, f in ipairs(frames) do if f.events[event] then return child(f, 'ScrollingMessageFrame'), f end end
    end
    local function conversation(title)
        for _, f in ipairs(frames) do
            if f:GetParent() and f.parent.kind == 'Button' and f.parts[1] and f.parts[1]:GetText() == title then
                for _, frame in ipairs(frames) do
                    if frame.parent == f.parent.parent and frame.scripts.OnEvent then
                        return child(frame, 'ScrollingMessageFrame'), frame, f.parent
                    end
                end
            end
        end
    end
    local function settings(title)
        for _, panel in ipairs(frames) do
            if not panel:GetParent() and panel.parts[1] and panel.parts[1]:GetText() == title then
                local enabled
                for _, part in ipairs(panel.parts) do
                    if part:GetText() == 'Save scrollback between sessions' then enabled = part.points.LEFT[1] end
                end
                return enabled, child(panel, 'EditBox'), panel
            end
        end
    end
    local function typeLimit(value)
        local _, limit = settings('StackChat')
        limit:SetFocus(); limit:SetText(tostring(value)); limit:fire('OnTextChanged', true)
        return limit
    end
    local function setLimit(value) typeLimit(value):fire('OnEnterPressed') end
    local function showFromShared(window, title)
        if window:IsVisible() then return end
        for _, f in ipairs(frames) do
            if f.kind == 'DropdownButton' and f.parent.parts[1] and f.parent.parts[1]:GetText() == 'Shared' then
                click(f)
                local showChat = menuAction(title, 2, notifyIndex() - 2)
                f:CloseMenu()
                showChat()
                assert(window:IsVisible())
                return
            end
        end
        error('Shared dropdown missing')
    end
    local function contains(frame, ...)
        local expected = {...}
        assert(#frame.messages == #expected, table.concat(frame.messages, ' | '))
        for i, text in ipairs(expected) do assert(frame.messages[i]:find(text, 1, true), frame.messages[i]) end
    end
    local db = { global = { showLastNames = false },
        guildSettings = { newMessageMode = 'none', showLastNames = true, scrollbackLimit = 4 } }
    initialize(db)
    local saved = db.scrollback
    assert(next(saved) == nil and not conversation('John'))
    for _, title in ipairs({'Guild', 'Party', 'Loot', 'Whispers'}) do
        local enabled, limit = settings(title)
        assert(enabled:GetChecked() and not limit, 'per-chat settings should retain only the save toggle')
    end
    for _, title in ipairs({'Local', 'System Messages', 'General', 'Trade'}) do
        local enabled, limit = settings(title)
        assert(not enabled:GetChecked() and not limit)
    end
    do
        local _, limit, panel = settings('StackChat')
        assert(limit:IsEnabled() and limit:GetText() == '50' and db.global.scrollbackLimit == 50)
        assert(limit.points.LEFT[1]:GetText() == 'Max saved messages' and db.guildSettings.scrollbackLimit == nil)
        local errorText
        for _, part in ipairs(panel.parts) do
            if part.points.LEFT and part.points.LEFT[1] == limit then errorText = part end
        end
        local r, g, b = errorText:GetTextColor()
        assert(r == 1 and g < .5 and b < .5 and errorText:GetText() == '', 'only invalid entries show a red error')
        for _, invalid in ipairs({{'501', 'Must be 500 or less'}, {'0', 'Must be at least 1'},
                {'', 'Must be a whole number'}, {'oops', 'Must be a whole number'}, {'2.5', 'Must be a whole number'}}) do
            typeLimit(invalid[1])
            assert(errorText:GetText() == invalid[2], 'show the error before submitting')
            limit:fire('OnEnterPressed')
            assert(errorText:GetText() == invalid[2] and limit:GetText() == invalid[1] and db.global.scrollbackLimit == 50,
                'an invalid edit must not change the active limit or erase the error')
        end
        limit:fire('OnEscapePressed')
        assert(limit:GetText() == '50' and errorText:GetText() == '')
        typeLimit('500')
        assert(errorText:GetText() == '' and db.global.scrollbackLimit == 50, 'typing alone must not save or prune history')
        limit:fire('OnEnterPressed')
        assert(db.global.scrollbackLimit == 500 and historyFor('CHAT_MSG_GUILD').maxLines == 999
            and historyFor('CHAT_MSG_SAY').maxLines == 120, 'valid changes resize only windows with saving enabled')
        typeLimit('1'):ClearFocus()
        assert(db.global.scrollbackLimit == 1, 'the lower boundary is valid and commits on focus loss')
        setLimit(50)
    end
    local guildText = 'A-guild-1 |cff0070dd|Hitem:117|h[Tough Jerky]|h|r available'
    emit('CHAT_MSG_GUILD', guildText, 'Guild Mage-Realm', nil, 'Player-1-ABCD', 17)
    local guildEntries = saved.guildSettings.chats['guild-one']
    local sessionA = guildEntries[1].session
    assert(guildEntries[1].date == 261206 and sessionA:match('^[A-Za-z0-9]+$') and #sessionA == 6)
    emit('CHAT_MSG_GUILD', 'A-guild-2', 'Sender', nil, 'Player-Restricted')
    emit('CHAT_MSG_GUILD', 'restricted', 'Sender')
    emit('CHAT_MSG_GUILD', 'restricted sender must not save', 'restricted')
    emit('CHAT_MSG_PARTY', 'A-party', 'Sender', nil, 'Player-1-EFAB')
    emit('CHAT_MSG_LOOT', 'A-loot')
    emit('CHAT_MSG_SAY', 'A-local-disabled', 'Sender')
    emit('CHAT_MSG_WHISPER', 'John-old', 'John')
    emit('CHAT_MSG_WHISPER', 'John-first', 'John')
    emit('CHAT_MSG_WHISPER_INFORM', 'John-second', 'John', nil, 'Player-1-ABCD', 18)
    emit('CHAT_MSG_WHISPER', 'Jane-old', 'Jane')
    emit('CHAT_MSG_WHISPER', 'Jane-first', 'Jane')
    emit('CHAT_MSG_WHISPER', 'Jane-second', 'Jane')
    emit('CHAT_MSG_BN_WHISPER', 'A-BNet', 'Display Friend', 41, 'Player-1-ABCD')
    emit('CHAT_MSG_BN_WHISPER', 'A-no-stable-ID', 'Anonymous', 99)
    assert(#guildEntries == 1 and not saved.partySettings and not saved.lootSettings and not saved.whisperSettings)
    advance(.99)
    assert(#saved.guildSettings.chats['guild-one'] == 1 and not saved.partySettings, 'no intermediate saved-variable writes')
    advance(.01)
    assert(#saved.guildSettings.chats['guild-one'] == 2 and not saved.settings)
    assert(#saved.whisperSettings.chats['Player-A/player:john'] == 3)
    local count = 0
    for _ in pairs(saved.whisperSettings.chats) do count = count + 1 end
    assert(count == 3, 'do not save unverified Battle.net identities')
    local localEnabled = settings('Local')
    localEnabled:SetChecked(true); localEnabled:fire('OnClick')
    emit('CHAT_MSG_SAY', 'A-local-enabled', 'Sender')
    setLimit(2)
    setLimit(0)
    assert(db.global.scrollbackLimit == 2)
    advance(1)
    assert(saved.settings.chats['Player-A/localChat'][1].text == 'A-local-enabled')
    for _, name in ipairs({'john', 'jane'}) do
        local entries = saved.whisperSettings.chats['Player-A/player:' .. name]
        assert(#entries == 2 and entries[1].text:match('first$') and entries[2].text:match('second$'))
    end

    -- A guild notice can arrive before the first view merges live lines with saved history.
    do
        local entries = {
            { chatType = 'GUILD', text = 'Older', session = 'first', date = 261204 },
            { chatType = 'GUILD', text = 'Undated', session = 'second' },
            { chatType = 'GUILD', text = 'Invalid date', session = 'third', date = 260229 },
        }
        local chats = { ['guild-one'] = entries }
        initialize({ scrollback = { guildSettings = { limit = 50, chats = chats } } })
        local history, window = historyFor('CHAT_MSG_GUILD')
        emit('GUILD_MOTD', 'Welcome back')
        click(chatButton(window))
        emit('CHAT_MSG_GUILD', 'Live message', 'Sender')
        contains(history, 'Older', '---', 'Undated', '---', 'Invalid date', '--- Dec 6 2026',
            'Guild message of the day: Welcome back', 'Live message')
        assert(history.messages[2] == '---', 'an undated session gets a plain divider')
        assert(history.messages[4] == '---', 'an invalid date gets a plain divider')
        advance(1)
        assert(#chats['guild-one'] == 4 and chats['guild-one'][4].text == 'Live message', 'notices must not be saved')
    end

    -- A different character in the same guild sees the guild scrollback, but not any private history.
    GetPlayerInfoByGUID = nil -- The sender need not be known to the client after reload.
    character = 'Player-B'
    local reads = 0
    guildEntries = saved.guildSettings.chats['guild-one']
    local watched = guildEntries[1]
    guildEntries[1] = setmetatable({}, { __index = function(_, key) reads = reads + 1; return watched[key] end })
    initialize(db)
    local _, reloadedLimit = settings('StackChat')
    assert(reloadedLimit:GetText() == '2', 'the global limit survives reload and prefills the field')
    setLimit(50)
    advance(1) -- Let the limit change write before testing the next batch.
    assert(not conversation('John') and reads == 0, 'minimized windows must not format history on startup')
    local guildHistory, guildWindow = historyFor('CHAT_MSG_GUILD')
    local partyHistory, partyWindow = historyFor('CHAT_MSG_PARTY')
    local lootHistory, lootWindow = historyFor('CHAT_MSG_LOOT')
    local localHistory, localWindow = historyFor('CHAT_MSG_SAY')
    emit('CHAT_MSG_GUILD', 'B-guild-evening', 'Sender')
    contains(guildHistory, 'B-guild-evening')
    assert(reads == 0, 'receiving a message while the window is minimized must not load old history')
    click(chatButton(guildWindow))
    contains(guildHistory, 'A-guild-1', '[Sender]|h A-guild-2', '---', 'B-guild-evening')
    local function hasColor(frame, line, r, g, b)
        local color = frame.messageColors[line]
        return color[1] == r and color[2] == g and color[3] == b
    end
    assert(hasColor(guildHistory, 1, .25, 1, .25), 'use native Guild RGB even if ChatTypeInfo still says white')
    assert(guildHistory.messages[1] == '|Hplayer:Guild Mage-Realm|h[|cff3fc7ebGuild|r]|h ' .. guildText)
    assert(watched.senderClass == 'MAGE' and not watched.guid and not watched.lineID)
    local bnSaved = saved.whisperSettings.chats['Player-A/bn:stablefriend#1234'][1]
    assert(not bnSaved.senderClass and not bnSaved.guid and not bnSaved.bnetAccountID)
    assert(not saved.guildSettings.chats['guild-one'][2].senderClass)
    assert(not saved.partySettings.chats['Player-A/partyChat'][1].senderClass, 'never save a restricted class')
    assert(reads > 0 and guildHistory.messages[3] == '---')
    local nextSession = saved.guildSettings.chats['guild-one'][3].session
    assert(nextSession ~= sessionA)
    click(chatButton(partyWindow)); click(chatButton(localWindow))
    showFromShared(lootWindow, 'Loot')
    contains(partyHistory); contains(lootHistory); contains(localHistory)
    emit('CHAT_MSG_PARTY', 'B-party', 'Sender'); emit('CHAT_MSG_LOOT', 'B-loot')
    emit('CHAT_MSG_WHISPER', 'B-John', 'John')
    local johnHistory, _, johnButton = conversation('John')
    click(johnButton)
    contains(johnHistory, 'B-John')
    today = '261207'
    emit('CHAT_MSG_GUILD', 'B-guild-morning', 'Sender')
    advance(1)
    contains(guildHistory, 'A-guild-1', 'A-guild-2', '---', 'B-guild-evening', 'B-guild-morning')
    assert(saved.guildSettings.chats['guild-one'][4].session == nextSession)
    assert(saved.partySettings.chats['Player-B/partyChat'][1].text == 'B-party')
    assert(saved.lootSettings.chats['Player-B/lootChat'][1].text == 'B-loot')
    saved.guildSettings.chats['guild-one'][1] = watched

    -- Reload the first character and open Guild before the club identity is available.
    db.global.showLastNames = true
    nativeGuildColor = nil -- Simulate a reload where neither colour source is ready yet.
    character, today, guildID = 'Player-A', '261208', nil
    initialize(db)
    guildHistory, guildWindow = historyFor('CHAT_MSG_GUILD')
    assert(not guildWindow:IsVisible())
    click(chatButton(guildWindow))
    contains(guildHistory)
    guildID = 'guild-one'
    emit('INITIAL_CLUBS_LOADED')
    contains(guildHistory, 'A-guild-1', 'A-guild-2', '---', 'B-guild-evening', 'B-guild-morning')
    local classLine = '|Hplayer:Guild Mage-Realm|h[|cff3fc7ebGuild Mage-Realm|r]|h ' .. guildText
    assert(guildHistory.messages[1] == classLine and hasColor(guildHistory, 1, 1, 1, 1))
    guildHistory:SetScrollOffset(2)
    for _, f in ipairs(frames) do
        if f.events.UPDATE_CHAT_COLOR then f:fire('OnEvent', 'UPDATE_CHAT_COLOR', 'guild', .2, .6, 1) end
    end
    advance(0)
    assert(hasColor(guildHistory, 1, .2, .6, 1) and hasColor(guildHistory, 2, .2, .6, 1)
        and hasColor(guildHistory, 4, .2, .6, 1), 'recolour existing Guild lines after settings arrive')
    assert(hasColor(guildHistory, 3, .65, .65, .65), 'session separators keep their neutral colour')
    assert(guildHistory.messages[1] == classLine and #guildHistory.messages == 5 and guildHistory:GetScrollOffset() == 2)
    assert(saved.guildSettings.chats['guild-one'][1] == watched and #saved.guildSettings.chats['guild-one'] == 4)
    emit('CHAT_MSG_GUILD', 'A-guild-today', 'Sender')
    assert(guildHistory.messages[6] == '--- Dec 8 2026')
    assert(hasColor(guildHistory, 7, .2, .6, 1), 'live lines use the new RGB even before Blizzard updates ChatTypeInfo')
    locale = 'frFR'
    partyHistory, partyWindow = historyFor('CHAT_MSG_PARTY')
    if not partyWindow:IsVisible() then click(chatButton(partyWindow)) end
    emit('CHAT_MSG_PARTY', 'A-party-new', 'Sender')
    assert(partyHistory.messages[1]:find('A-party', 1, true) and partyHistory.messages[2] == '--- 8 décembre 2026')
    lootHistory, lootWindow = historyFor('CHAT_MSG_LOOT')
    click(chatButton(lootWindow))
    contains(lootHistory, 'A-loot')
    emit('CHAT_MSG_WHISPER', 'A-John-new', 'John')
    johnHistory, _, johnButton = conversation('John')
    click(johnButton)
    contains(johnHistory, 'John-first', 'To |Hplayer:John|h[|cff3fc7ebJohn|r]|h John-second', '--- 8 décembre 2026', 'A-John-new')
    assert(hasColor(johnHistory, 2, 1, .4, 1))
    emit('CHAT_MSG_BN_WHISPER', 'A-BNet-new', 'New Display Friend', 42)
    local bnHistory, _, bnButton = conversation('Display Friend')
    assert(not conversation('New Display Friend'), 'a different event account ID must reuse the restored chat')
    click(bnButton)
    contains(bnHistory, 'A-BNet', '--- 8 décembre 2026', 'A-BNet-new')
    assert(not bnHistory.messages[1]:find('|cff3fc7eb', 1, true), 'Battle.net contacts have no character class color')

    guildID = 'guild-two'
    emit('PLAYER_GUILD_UPDATE')
    contains(guildHistory)
    emit('CHAT_MSG_GUILD', 'Other guild', 'Sender')
    contains(guildHistory, 'Other guild')
    advance(1)
    assert(saved.guildSettings.chats['guild-two'][1].text == 'Other guild')
    assert(#saved.guildSettings.chats['guild-one'] == 5)
    guildID = 'guild-one'; emit('PLAYER_GUILD_UPDATE')
    assert(guildHistory.messages[#guildHistory.messages]:find('A-guild-today', 1, true), 'same-session guild history is restored')
    guildID = 'guild-two'; emit('PLAYER_GUILD_UPDATE')
    contains(guildHistory, 'Other guild')

    -- The same limit applies to Guild, Whispers, and saved scopes without an active window.
    local source = saved.guildSettings.chats['guild-one']
    local inactive = { limit = 50, chats = { history = {source[1], source[2], source[3]} } }
    saved['inactive-pin/settings'] = inactive
    setLimit(2)
    for i = 1, 5 do emit('CHAT_MSG_WHISPER', 'burst ' .. i, 'John') end
    advance(1)
    local latest = saved.whisperSettings.chats['Player-A/player:john']
    assert(#latest == 2 and latest[1].text == 'burst 4' and latest[2].text == 'burst 5')
    assert(saved.guildSettings.limit == 2 and #saved.guildSettings.chats['guild-one'] == 2)
    assert(inactive.limit == 2 and #inactive.chats.history == 2 and inactive.chats.history[1] == source[2])
    local whisperEnabled = settings('Whispers')
    whisperEnabled:SetChecked(false); whisperEnabled:fire('OnClick')
    emit('CHAT_MSG_WHISPER', 'disabled', 'John')
    advance(1)
    assert(not saved.whisperSettings, 'disabling whispers clears all stored conversations, even inactive ones')

    initialize(db)
    assert(conversation('John'), 'disabling scrollback does not discard a saved window')
    contains((conversation('John')))

    -- Upgrade from a build with saved scrollback but no whisper-window roster.
    local reads = 0
    local legacyEntry = { sender = 'Legacy Contact', chatType = 'WHISPER', session = 'legacy', date = 261207 }
    setmetatable(legacyEntry, { __index = function(_, key)
        if key == 'text' then reads = reads + 1; return 'old history' end
    end })
    local layouts = { scrollback = { whisperSettings = { limit = 50, chats = {
        ['Player-Layout/player:legacy contact'] = { legacyEntry },
        ['Player-Alt/player:alt contact'] = { { sender = 'Alt Contact', text = 'alt history', chatType = 'WHISPER',
            session = 'legacy', date = 261207 } },
    } } } }
    character = nil -- ADDON_LOADED may run before WoW exposes the player's GUID.
    initialize(layouts)
    assert(not conversation('Legacy Contact'))
    character = 'Player-Layout'
    emit('PLAYER_ENTERING_WORLD')
    local legacyHistory, legacyWindow, legacyButton = conversation('Legacy Contact')
    assert(legacyButton:IsVisible() and not legacyWindow:IsVisible() and reads == 0)
    assert(not conversation('Alt Contact'))
    click(legacyButton)
    contains(legacyHistory, 'old history')
    assert(reads > 0)
    -- Replace the probe with an ordinary entry before writing further history.
    legacyEntry.text = 'old history'

    emit('CHAT_MSG_WHISPER', 'floated history', 'Floating Contact')
    emit('CHAT_MSG_WHISPER', 'hidden chat history', 'Shared Contact')
    today = '261209'
    emit('CHAT_MSG_BN_WHISPER', 'minimized window history', 'Battle.net Contact', 41)
    local _, floatWindow, floatButton = conversation('Floating Contact')
    local _, hiddenWindow, hiddenButton = conversation('Shared Contact')
    contextAction(floatButton, 'Undock')
    click(floatButton)
    contextAction(hiddenButton, 'Hide')
    contextAction(legacyButton, 'Unlock')
    x, y = 0, 200; pressLeft(legacyButton); y = 800; releaseLeft(legacyButton)
    contextAction(legacyButton, 'Lock')
    local _, localRow = historyFor('CHAT_MSG_SAY')
    assert(offset(legacyWindow) > offset(localRow), 'dragging should place this conversation above Local')
    local floating = placementOf(floatWindow)
    local titleHandle = child(floatButton, 'Frame')
    titleHandle:fire('OnMouseDown', 'LeftButton')
    floating:ClearAllPoints(); floating:SetPoint('TOPLEFT', UIParent, 'TOPLEFT', 525, -100)
    titleHandle:fire('OnMouseUp', 'LeftButton')
    advance(1)
    for _, record in ipairs(layouts.whisperWindows[character]) do
        if record.title == 'Shared Contact' then
            record.layout.lastMessageDate, record.layout.hasMessages = nil, nil
            record.layout.state, record.layout.stackAfter = 'minimized', 'minimizedHeader' -- Older saved layout.
        end
    end

    initialize(layouts)
    for _, record in ipairs(layouts.whisperWindows[character]) do
        if record.title == 'Shared Contact' then
            assert(record.layout.state == 'hidden' and record.layout.stackAfter == 'sharedHeader')
        end
    end
    legacyHistory, legacyWindow, legacyButton = conversation('Legacy Contact')
    assert(legacyButton:IsVisible() and not legacyWindow:IsVisible() and #legacyHistory.messages == 0,
        'restore the docked conversation with its window minimized and defer loading its history')
    click(legacyButton)
    contains(legacyHistory, 'old history')
    _, localRow = historyFor('CHAT_MSG_SAY')
    assert(offset(legacyWindow) > offset(localRow), 'restore the dragged whisper order')
    local floatHistory, restoredFloat, restoredFloatButton = conversation('Floating Contact')
    assert(restoredFloatButton:IsVisible() and not restoredFloat:IsVisible()
        and placementOf(restoredFloat).points.TOPLEFT[3] == 525)
    click(restoredFloatButton)
    contains(floatHistory, 'floated history')
    local hiddenHistory, hiddenChatWindow, hiddenChatButton = conversation('Shared Contact')
    assert(not hiddenChatButton:IsVisible() and #hiddenHistory.messages == 0)
    local picker = openWhisperPicker('Shared Contact', 'Battle.net Contact')
    local rows = visibleWhisperRows(picker)
    assert(#rows == 2 and rows[1].parts[1]:GetText() == 'Battle.net Contact' and rows[2].parts[1]:GetText() == 'Shared Contact',
        'include minimized and hidden chats, exclude open histories, and sort newest first')
    assert(rows[1].parts[2]:GetText() == '9 décembre 2026' and rows[2].parts[2]:GetText() == '8 décembre 2026')
    assert(#hiddenHistory.messages == 0, 'reading the date must not load the history')
    assert(not child(rows[1], 'CheckButton') and not child(rows[2], 'CheckButton'), 'whisper picker entries have no per-contact alert control')
    click(rows[2])
    assert(hiddenChatWindow:IsVisible() and not picker:IsVisible())
    contains(hiddenHistory, 'hidden chat history')
    local battleHistory, battleWindow, battleButton = conversation('Battle.net Contact')
    assert(battleButton:IsVisible() and not battleWindow:IsVisible() and #battleHistory.messages == 0)
    click(battleButton)
    contains(battleHistory, 'minimized window history')

    -- Reply to a restored Battle.net contact without needing another incoming whisper.
    local oldBNCount, oldBNSend = BNGetNumFriends, BNSendWhisper
    BNGetNumFriends = function() return 1 end
    C_BattleNet.GetFriendAccountInfo = function(index)
        assert(index == 1)
        return { battleTag = 'StableFriend#1234', bnetAccountID = 42 }
    end
    local recipient
    BNSendWhisper = function(id) recipient = id end
    contextAction(hiddenChatButton, 'Hide')
    local sharedInput
    for _, f in ipairs(frames) do
        if not sharedInput and f.kind == 'EditBox' then sharedInput = f end
        if f.name == 'StackChatOpenChatButton' then f:fire('OnClick', 'LeftButton'); break end
    end
    local battleInput = child(battleWindow.parent, 'EditBox')
    for _ = 1, 16 do
        if battleInput:HasFocus() then break end
        for _, f in ipairs(frames) do
            if f.kind == 'EditBox' and f:HasFocus() then f:fire('OnTabPressed'); break end
        end
        assert(not sharedInput:HasFocus(), 'Tab skips hidden conversations')
    end
    assert(battleInput:HasFocus())
    battleInput:SetText('restored reply'); battleInput:fire('OnEnterPressed')
    assert(recipient == 42, 'resolve the current account ID, not the ID from the previous session')
    BNGetNumFriends, BNSendWhisper = oldBNCount, oldBNSend

    contextAction(battleButton, 'Hide')
    advance(1)
    local histories = layouts.scrollback.whisperSettings.chats
    local historyKey = 'Player-Layout/bn:stablefriend#1234'
    assert(histories[historyKey][1].text == 'minimized window history')
    emit('CHAT_MSG_BN_WHISPER', 'saved before deletion', 'Battle.net Contact', 41)
    local savedCount = #histories[historyKey]
    emit('CHAT_MSG_BN_WHISPER', 'queued before deletion', 'Battle.net Contact', 41)
    assert(#histories[historyKey] == savedCount, 'the latest message is still in the write batch')
    local binding
    for _, f in ipairs(frames) do if f.name == 'StackChatOpenChatButton' then binding = f; break end end
    binding:fire('OnClick', 'MiddleButton')
    assert(battleButton:IsVisible() and not battleWindow:IsVisible() and battleInput:HasFocus(),
        'incoming Battle.net whispers restore the chat button and its local reply composer')
    battleInput:SetText('draft for the conversation being deleted')
    picker = openWhisperPicker('Battle.net Contact', 'Shared Contact')
    local deleteButton = child(whisperRow(picker, 'Battle.net Contact'), 'Button')
    assert(deleteButton:GetText() == 'Delete')
    click(deleteButton)
    assert(confirmation.text_arg1 == 'Battle.net Contact' and confirmation.acceptText == 'Delete')
    confirmation = nil -- Cancel: no accept callback.
    assert(histories[historyKey] and whisperRow(picker, 'Battle.net Contact'))
    local deleteToast
    for _, f in ipairs(frames) do
        if f.parent == battleWindow.parent and f.hyperlinks and f:IsVisible() then deleteToast = f; break end
    end
    assert(deleteToast, 'a notification for the selected chat is active')
    click(deleteButton)
    confirmation.callback(); confirmation = nil
    assert(not whisperRow(picker, 'Battle.net Contact') and whisperRow(picker, 'Shared Contact'))
    assert(not deleteToast:IsVisible(), 'the stack notification is removed')
    assert(not conversation('Battle.net Contact') and not battleButton:IsVisible() and #battleHistory.messages == 0)
    assert(not battleInput:HasFocus() and battleInput:GetText() == '', 'deleting the destination clears its draft')
    binding:fire('OnClick', 'MiddleButton')
    assert(not battleInput:HasFocus(), 'Reply cannot target the deleted contact')
    assert(not histories[historyKey] and histories['Player-Layout/player:shared contact'])
    advance(1)
    assert(not histories[historyKey], 'pending messages cannot recreate deleted history')
    initialize(layouts)
    assert(not conversation('Battle.net Contact') and conversation('Shared Contact'))
    emit('CHAT_MSG_BN_WHISPER', 'new after deletion', 'Battle.net Contact', 42)
    battleHistory, battleWindow, battleButton = conversation('Battle.net Contact')
    click(battleButton)
    contains(battleHistory, 'new after deletion')

    character = 'Player-Alt'
    initialize(layouts)
    assert(conversation('Alt Contact') and not conversation('Legacy Contact') and not conversation('Battle.net Contact'))
    inParty, inGuild = oldGroup, oldGuild
    C_Timer, UnitGUID, C_Club, C_BattleNet = oldTimer, oldGUID, oldClub, oldBattleNet
    date, GetLocale, CALENDAR_FULLDATE_MONTH_NAMES, now, issecretvalue = oldDate, oldLocale, oldMonths, oldNow, oldSecret
    GetPlayerInfoByGUID, RAID_CLASS_COLORS, GetPlayerLink = oldPlayerInfo, oldColors, oldLink
    ChatTypeInfo.GUILD, ChatTypeInfo.WHISPER_INFORM, C_ChatInfo.GetColorForChatType = oldGuildColor, oldWhisperColor, oldColorAPI
end

-- Minimized whisper windows auto-hide after an idle hour, even across layout previews or reloads.
do
    local oldTimer, oldUtil, oldRealm, oldTime, oldDate = C_Timer, ChatFrameUtil, GetNormalizedRealmName, time, date
    local oldGUID, oldBattleNet = UnitGUID, C_BattleNet
    time = function(value) return value and oldTime(value) or math.floor(now) end
    local today = '261210'
    date = function(format, ...) if format == '%y%m%d' then return today end; return oldDate(format, ...) end
    UnitGUID = function() return 'Player-Idle' end
    C_BattleNet = { GetAccountInfoByID = function() return { battleTag = 'Friend#1234' } end }
    local timers = {}
    C_Timer = { NewTimer = function(delay, callback)
        local timer = { time = now + delay, callback = callback, Cancel = function(self) self.cancelled = true end }
        timers[#timers + 1] = timer
        return timer
    end }
    local function advance(seconds)
        now = now + seconds
        for _, timer in ipairs(timers) do
            if not timer.cancelled and timer.time <= now then
                timer.cancelled = true
                timer.callback()
            end
        end
    end
    ChatFrameUtil = { SendTellWithMessage = function() error('unexpected native tell') end }
    GetNormalizedRealmName = function() return 'Realm' end
    local db = { whisperSettings = { saveScrollback = false } }
    initialize(db)
    local function emit(event, text, sender, accountID)
        for _, f in ipairs(frames) do
            if f.events[event] then
                f:fire('OnEvent', event, text, sender, nil,nil,nil,nil,nil,nil,nil,nil,nil,nil,accountID)
            end
        end
    end
    local function findConversation(title)
        for _, f in ipairs(frames) do
            if f.parts[1] and f.parts[1]:GetText() == title and f:GetParent() and f.parent.kind == 'Button' then
                local button, host = f.parent, f.parent.parent
                for _, window in ipairs(frames) do
                    if window.parent == host and window.scripts.OnEvent then return window, button end
                end
            end
        end
    end
    local openChat, toggle
    local function findControls()
        for _, f in ipairs(frames) do
            if f.name == 'StackChatOpenChatButton' then openChat = f end
            if f.kind == 'DropdownButton' and f.parent.parts[1] and f.parent.parts[1].text == 'Shared' then dropdown = f end
            if f.scripts.OnUpdate and f.parent == UIParent then driver = f end
            for _, part in ipairs(f.parts) do
                if part:GetText():find('Separate whispers by player', 1, true) then toggle = part.points.LEFT[1] end
            end
        end
    end
    findControls()
    assert(toggle:GetChecked() and not db.whisperChat and not findConversation('Whispers') and #timers == 0)
    local initialFrames = #frames
    emit('CHAT_MSG_WHISPER', '', 'Ignored')
    assert(#frames == initialFrames, 'empty events must not create a chat')

    emit('CHAT_MSG_WHISPER', 'hello', 'John Tauren'); tick()
    local john, button = findConversation('John Tauren')
    assert(john and button:IsVisible() and not john:IsVisible() and offset(john), 'a new chat must join the stack with its window minimized')
    local toast
    for _, f in ipairs(frames) do if f.parent == john.parent and f.hyperlinks then toast = f end end
    assert(toast:IsVisible() and toast.parts[1]:GetText():find('hello', 1, true), 'first whisper should be a notification')
    local composer, history = child(john.parent, 'EditBox'), child(john, 'ScrollingMessageFrame')
    openChat:fire('OnClick', 'MiddleButton')
    assert(composer:IsVisible() and composer:HasFocus() and not john:IsVisible())
    composer:SetText('hello back'); composer:fire('OnEnterPressed')
    assert(sent[#sent][1] == 'hello back' and sent[#sent][2] == 'WHISPER' and sent[#sent][4] == 'John Tauren')
    emit('CHAT_MSG_WHISPER_INFORM', 'hello back', 'John Tauren-Realm')
    assert(not findConversation('John Tauren-Realm'), 'same-realm aliases should not create a second chat')
    click(button)
    assert(john:IsVisible() and #history.messages == 2 and history.messages[1]:find('hello', 1, true)
        and history.messages[2]:find('hello back', 1, true))
    advance(3600)
    assert(john:IsVisible(), 'a visible conversation must not be hidden')
    click(button); advance(3599)
    assert(button:IsVisible() and not john:IsVisible(), 'the full hour starts when the window is minimized')
    contextAction(button, 'Unlock')
    assert(john:IsVisible(), 'stack adjustment temporarily shows chat windows')
    advance(1)
    assert(john:IsVisible(), 'defer auto-hide while the stack is unlocked')
    contextAction(button, 'Lock'); advance(0)
    assert(not button:IsVisible(), 'locking must not restart an expired whisper timer')
    emit('CHAT_MSG_WHISPER', 'welcome back', 'John Tauren-Realm'); tick()
    assert(button:IsVisible() and not john:IsVisible(), 'an incoming whisper restores the existing stack button, not the window')
    assert(toast:IsVisible() and toast.parts[1]:GetText():find('welcome back', 1, true), 'the alert appears in the stack')
    advance(3599)
    assert(button:IsVisible(), 'returning to the stack starts a fresh idle hour')
    advance(1)
    assert(not button:IsVisible(), 'the shown chat still auto-hides after another idle hour')
    local picker = openWhisperPicker('John Tauren')
    click(whisperRow(picker, 'John Tauren'))
    assert(john:IsVisible() and #history.messages == 3, 'Shared should restore the original and new history')
    assert(history.messages[3]:find('welcome back', 1, true))

    ChatFrameUtil.SendTellWithMessage('Jane Moonglade-Realm', 'hi Jane')
    local jane, janeButton = findConversation('Jane Moonglade-Realm')
    local janeComposer = child(jane.parent, 'EditBox')
    assert(janeComposer:HasFocus() and janeComposer:GetText() == 'hi Jane' and not jane:IsVisible())
    janeComposer:fire('OnEnterPressed')
    assert(sent[#sent][4] == 'Jane Moonglade-Realm')
    emit('CHAT_MSG_WHISPER_INFORM', 'hi Jane', 'Jane Moonglade-Realm')
    openChat:fire('OnClick', 'MiddleButton')
    assert(composer:HasFocus(), 'outgoing whispers must not change the last incoming conversation')
    composer:fire('OnEscapePressed')
    advance(3599); emit('CHAT_MSG_WHISPER', 'hi too', 'Jane Moonglade-Realm')
    advance(3599)
    assert(janeButton:IsVisible(), 'incoming activity must restart the timer')
    emit('CHAT_MSG_WHISPER_INFORM', 'bye', 'Jane Moonglade-Realm')
    advance(3599)
    assert(janeButton:IsVisible(), 'outgoing activity must restart the timer')
    advance(1)
    assert(not janeButton:IsVisible() and john:IsVisible() and #history.messages == 3,
        'conversations must keep independent timers and history')

    -- Reply through the typed shortcut as well, using the Battle.net account rather than a character name.
    local oldBNSend, bnSent = BNSendWhisper
    BNSendWhisper = function(id, text) bnSent = {id, text} end
    emit('CHAT_MSG_BN_WHISPER', 'BN hello', 'Battle.net Friend', 42)
    local bn = findConversation('Battle.net Friend')
    local bnComposer = child(bn.parent, 'EditBox')
    openChat:fire('OnClick', 'RightButton')
    local slashBox
    for _, f in ipairs(frames) do if f.kind == 'EditBox' and f:HasFocus() then slashBox = f end end
    slashBox:SetText('/r'); slashBox:fire('OnEnterPressed')
    assert(bnComposer:HasFocus() and not bn:IsVisible())
    bnComposer:SetText('BN reply'); bnComposer:fire('OnEnterPressed')
    assert(bnSent[1] == 42 and bnSent[2] == 'BN reply')
    picker = openWhisperPicker('Battle.net Friend')
    assert(whisperRow(picker, 'Battle.net Friend').parts[2]:GetText() == 'Dec 10 2026')
    today = '261211'
    emit('CHAT_MSG_BN_WHISPER_INFORM', 'BN reply', 'Renamed Friend', 42)
    assert(not findConversation('Renamed Friend') and #child(bn, 'ScrollingMessageFrame').messages == 2)
    assert(whisperRow(picker, 'Battle.net Friend').parts[2]:GetText() == 'Dec 11 2026', 'a sent whisper updates an open picker')
    BNSendWhisper = oldBNSend
    advance(1800)
    timers = {} -- The old UI's timers do not survive a reload.
    initialize(db)
    findControls()
    local restoredBN, restoredBNButton = findConversation('Battle.net Friend')
    advance(1799)
    assert(restoredBNButton:IsVisible() and not restoredBN:IsVisible())
    advance(1)
    assert(not restoredBNButton:IsVisible(), 'reload must not restart the idle hour for a minimized whisper window')
    picker = openWhisperPicker('Battle.net Friend')
    local restoredRow = whisperRow(picker, 'Battle.net Friend')
    assert(restoredRow.parts[2]:GetText() == 'Dec 11 2026', 'the outgoing date survives reload with scrollback disabled')
    emit('CHAT_MSG_BN_WHISPER_INFORM', '', 'Renamed Friend', 42)
    assert(not restoredBNButton:IsVisible(), 'an empty event is not activity')
    today = '261212'
    emit('CHAT_MSG_BN_WHISPER_INFORM', 'sent after reload', 'Renamed Friend', 42); tick()
    assert(restoredBNButton:IsVisible() and not restoredBN:IsVisible() and not findConversation('Renamed Friend'),
        'a sent whisper restores the same chat to the stack after reload')
    assert(restoredRow.parts[2]:GetText() == 'Dec 12 2026', 'the minimized conversation stays listed with the updated date')
    click(restoredRow)
    assert(restoredBN:IsVisible(), 'Shared can still open the conversation after it returns to the stack')
    assert(child(restoredBN, 'ScrollingMessageFrame').messages[1]:find('sent after reload', 1, true))

    today = '261212'
    for i = 1, 9 do emit('CHAT_MSG_WHISPER', 'hi', 'Contact ' .. i) end
    ChatFrameUtil.SendTellWithMessage('No Messages', 'unsent draft')
    picker = openWhisperPicker('Contact 1', 'Contact 9', 'No Messages')
    assert(#visibleWhisperRows(picker) == 8 and not whisperRow(picker, 'Contact 9'))
    picker:fire('OnMouseWheel', -1)
    assert(whisperRow(picker, 'No Messages').parts[2]:GetText() == '—', 'an unsent draft has no message date')
    local draftWindow, draftButton = findConversation('No Messages')
    local draftComposer = child(draftWindow.parent, 'EditBox')
    assert(draftComposer:HasFocus())
    local roster = db.whisperWindows['Player-Idle']
    local function isRemembered(title)
        for _, record in ipairs(roster) do if record.title == title then return true end end
        return false
    end
    local draftTimer = timers[#timers]
    assert(isRemembered('No Messages'))
    contextAction(draftButton, 'Hide')
    assert(not findConversation('No Messages') and not isRemembered('No Messages') and not whisperRow(picker, 'No Messages'),
        'hiding an empty whisper removes its stack row, saved layout, and Shared entry')
    assert(not draftButton:IsVisible() and not draftComposer:HasFocus() and draftComposer:GetText() == '')
    assert(draftTimer.cancelled and not confirmation, 'automatic deletion cancels the timer without asking for confirmation')
    for _, f in ipairs(frames) do
        assert(f.kind ~= 'EditBox' or not f:HasFocus(), 'hiding an empty whisper must not move its draft to Shared')
    end
    local minimizedContact, minimizedButton = findConversation('Contact 9')
    click(whisperRow(picker, 'Contact 9'))
    assert(minimizedContact:IsVisible() and not picker:IsVisible(), 'the picker also opens minimized windows still in the stack')
    ChatFrameUtil.SendTellWithMessage('Contact 9', 'a draft in an established chat')
    contextAction(minimizedButton, 'Hide')
    local sharedDraft
    for _, f in ipairs(frames) do if f.kind == 'EditBox' and f:HasFocus() then sharedDraft = f; break end end
    assert(sharedDraft and sharedDraft:GetText() == 'a draft in an established chat',
        'hiding a whisper with history keeps its draft in Shared')
    picker = openWhisperPicker('Contact 9')
    picker:fire('OnMouseWheel', -1)
    click(child(whisperRow(picker, 'Contact 9'), 'Button'))
    confirmation.callback(); confirmation = nil
    assert(not sharedDraft:HasFocus() and sharedDraft:GetText() == '', 'deleting a hidden chat clears its Shared draft')

    ChatFrameUtil.SendTellWithMessage('Timed Draft', 'still typing')
    local timedWindow, timedButton = findConversation('Timed Draft')
    local timedInput = child(timedWindow.parent, 'EditBox')
    click(timedButton)
    advance(179)
    assert(timedWindow:IsVisible() and timedInput:HasFocus() and isRemembered('Timed Draft'))
    ChatFrameUtil.SendTellWithMessage('Timed Draft', 'another unsent draft')
    advance(1)
    assert(not findConversation('Timed Draft') and not isRemembered('Timed Draft')
        and not timedInput:HasFocus() and timedInput:GetText() == '',
        'after three minutes delete an empty chat even while open, focused, and recently used')
    emit('CHAT_MSG_WHISPER', 'first real message', 'Timed Draft')
    local recreated = findConversation('Timed Draft')
    assert(recreated and recreated ~= timedWindow and isRemembered('Timed Draft'), 'a new whisper recreates the deleted conversation')

    ChatFrameUtil.SendTellWithMessage('Sent In Time', 'hello')
    local sentWindow, sentButton = findConversation('Sent In Time')
    advance(179)
    child(sentWindow.parent, 'EditBox'):fire('OnEnterPressed')
    assert(sent[#sent][4] == 'Sent In Time')
    emit('CHAT_MSG_WHISPER_INFORM', 'hello', 'Sent In Time')
    advance(1)
    assert(sentButton:IsVisible() and isRemembered('Sent In Time'), 'a sent message cancels empty-chat expiry even without scrollback')
    contextAction(sentButton, 'Hide')
    assert(findConversation('Sent In Time') and isRemembered('Sent In Time'), 'hiding a chat with a message must keep it')

    ChatFrameUtil.SendTellWithMessage('Across Reload', '')
    advance(100)
    roster[#roster + 1] = { key = 'player:old draft', title = 'Old Draft', layout = { state = 'minimized' } } -- Legacy state.
    timers = {}
    initialize(db)
    findControls()
    advance(79)
    assert(not findConversation('Old Draft') and not isRemembered('Old Draft'), 'clean up previously hidden empty chats on restore')
    assert(findConversation('Across Reload') and isRemembered('Across Reload'))
    advance(1)
    assert(not findConversation('Across Reload') and not isRemembered('Across Reload'), 'reload must not extend the three-minute deadline')
    toggle:SetChecked(false); toggle:fire('OnClick')
    assert(db.global.separateWhispers == false)
    initialize(db)
    local collective, collectiveButton = findConversation('Whispers')
    assert(not collective:IsVisible() and collectiveButton:IsVisible())
    assert(not findConversation('John Tauren') and not findConversation('Jane Moonglade-Realm'))
    UnitGUID, C_BattleNet = oldGUID, oldBattleNet
    C_Timer, ChatFrameUtil, GetNormalizedRealmName, time, date = oldTimer, oldUtil, oldRealm, oldTime, oldDate
end

-- The optional collective Whispers chat keeps its original history and reply behavior.
do
    inParty, inGuild = true, true
    local whisperDB = { global = { separateWhispers = false }, systemSettings = { newMessageMode = 'none' } }
    initialize(whisperDB)
    local whispers, systemChat, composer, localComposer, guildComposer, partyComposer, sharedComposer, openChat, sharedToast
    for _, f in ipairs(frames) do
        if f.events.CHAT_MSG_WHISPER then whispers = f end
        if f.events.CHAT_MSG_SYSTEM then systemChat = f end
        if f.events.CHAT_MSG_SAY then localComposer = child(f.parent, 'EditBox') end
        if f.events.CHAT_MSG_GUILD then guildComposer = child(f.parent, 'EditBox') end
        if f.events.CHAT_MSG_PARTY then partyComposer = child(f.parent, 'EditBox') end
        if not sharedComposer and f.kind == 'EditBox' then sharedComposer = f end
        if f.name == 'StackChatOpenChatButton' then openChat = f end
        if f.kind == 'DropdownButton' and f.parent.parts[1] and f.parent.parts[1].text == 'Shared' then dropdown = f end
        if f.scripts.OnUpdate and f.parent == UIParent then driver = f end
        if f.scripts.OnUpdate and f.parent ~= UIParent then sharedToast = f end
    end
    assert(whispers and not whispers:IsVisible() and chatButton(whispers):IsVisible() and whisperDB.whisperChat.state == 'docked')
    assert(whisperDB.whisperSettings.newMessageMode == 'notification')
    composer = child(whispers.parent, 'EditBox')
    local history, systemHistory = child(whispers, 'ScrollingMessageFrame'), child(systemChat, 'ScrollingMessageFrame')
    local function emit(event, text, sender, accountID)
        for _, f in ipairs(frames) do
            if f.events[event] then
                f:fire('OnEvent', event, text, sender, nil,nil,nil,nil,nil,nil,nil,nil,nil,nil,accountID)
            end
        end
    end
    local errors, bnSent = {}, {}
    local oldErrors, oldBNSend, oldSecret = UIErrorsFrame, BNSendWhisper, issecretvalue
    UIErrorsFrame = { AddMessage = function(_, text) errors[#errors + 1] = text end }
    BNSendWhisper = function(id, text) bnSent[#bnSent + 1] = {id, text} end
    local function focusLocal()
        localComposer:Show(); localComposer:SetFocus()
    end
    focusLocal()
    for _, input in ipairs({localComposer, guildComposer, partyComposer}) do
        input:fire('OnTabPressed')
    end
    assert(composer:HasFocus(), 'Whispers must participate in Tab navigation')
    composer:fire('OnEscapePressed')
    for _, event in ipairs({'OnEnterPressed', 'OnTabPressed'}) do
        focusLocal()
        assert(localComposer:HasFocus())
        localComposer:SetText('/W'); localComposer:fire(event)
        assert(composer:HasFocus() and composer:GetText() == '' and not localComposer:IsShown(),
            '/w should switch to an empty Whispers composer on ' .. event)
        composer:fire('OnEscapePressed')
    end
    openChat:fire('OnClick', 'LeftButton')
    local count = #sent
    composer:SetText('No recipient yet'); composer:fire('OnEnterPressed')
    assert(#sent == count and composer:HasFocus() and composer:GetText() == 'No recipient yet')
    assert(errors[#errors]:find('/w Name message', 1, true))
    composer:SetText('/r'); composer:fire('OnEnterPressed')
    assert(composer:HasFocus() and errors[#errors]:find('No incoming whisper', 1, true),
        '/r should report when nobody has whispered the player')

    ChatTypeInfo.WHISPER = {r = 1, g = .5, b = 1}
    ChatTypeInfo.WHISPER_INFORM = {r = 1, g = .4, b = 1}
    ChatTypeInfo.BN_WHISPER = {r = 0, g = 1, b = 1}
    ChatTypeInfo.BN_WHISPER_INFORM = {r = 0, g = .8, b = 1}
    emit('CHAT_MSG_WHISPER', 'hello', 'Friend-Realm')
    assert(history.messages[1] == '[Friend-Realm] hello' and history.messageColor[2] == .5)
    composer:SetText('hello back'); composer:fire('OnEnterPressed')
    assert(sent[#sent][1] == 'hello back' and sent[#sent][2] == 'WHISPER' and sent[#sent][4] == 'Friend-Realm')
    assert(not composer:IsShown())
    emit('CHAT_MSG_WHISPER_INFORM', 'outgoing', 'Other-Realm')
    assert(history.messages[2] == 'To [Other-Realm] outgoing' and history.messageColor[2] == .4)
    openChat:fire('OnClick', 'LeftButton'); composer:SetText('follow up'); composer:fire('OnEnterPressed')
    assert(sent[#sent][4] == 'Other-Realm', 'outgoing whispers must update the conversation target')
    focusLocal()
    localComposer:SetText('/R '); localComposer:fire('OnTextChanged', true)
    local playerReply = '/w Friend-Realm '
    assert(composer:HasFocus() and composer:GetText() == playerReply and composer:GetCursorPosition() == #playerReply,
        '/r with a space should prefill the full incoming sender, not the last outgoing recipient')
    composer:SetText('/r'); composer:fire('OnEnterPressed')
    assert(composer:GetText() == playerReply, '/r also works inside the Whispers composer')
    composer:fire('OnEscapePressed')

    emit('CHAT_MSG_BN_WHISPER', 'BN hello', 'Real Friend', 42)
    assert(history.messages[3] == '[Real Friend] BN hello' and history.messageColor[1] == 0)
    openChat:fire('OnClick', 'LeftButton'); composer:SetText('BN reply'); composer:fire('OnEnterPressed')
    assert(bnSent[1][1] == 42 and bnSent[1][2] == 'BN reply')
    emit('CHAT_MSG_BN_WHISPER_INFORM', 'BN outgoing', 'Another Friend', 43)
    assert(history.messages[4] == 'To [Another Friend] BN outgoing' and history.messageColor[2] == .8)
    openChat:fire('OnClick', 'LeftButton'); composer:SetText('BN follow up'); composer:fire('OnEnterPressed')
    assert(bnSent[2][1] == 43 and bnSent[2][2] == 'BN follow up')
    assert(#systemHistory.messages == 0, 'whispers must not be duplicated in System Messages')
    emit('CHAT_MSG_BN_WHISPER_PLAYER_OFFLINE', 'Friend is offline', '')
    assert(#systemHistory.messages == 1 and #history.messages == 4, 'offline notices remain system messages')

    -- Missing, invalid, and restricted recipients must never reuse a previous contact.
    for _, recipient in ipairs({false, 0, -1, math.huge, 'restricted'}) do
        issecretvalue = function(value) return value == 'restricted' end
        emit('CHAT_MSG_BN_WHISPER', 'unreplyable', 'Friend', recipient or nil)
        openChat:fire('OnClick', 'LeftButton'); composer:SetText('keep draft'); composer:fire('OnEnterPressed')
        assert(#bnSent == 2 and composer:HasFocus() and composer:GetText() == 'keep draft')
        composer:fire('OnEscapePressed')
    end
    emit('CHAT_MSG_WHISPER', 'restricted sender', 'restricted')
    openChat:fire('OnClick', 'LeftButton'); composer:SetText('do not misdirect'); composer:fire('OnEnterPressed')
    assert(#sent == count + 2 and composer:HasFocus())
    composer:fire('OnEscapePressed')
    focusLocal()
    localComposer:SetText('/r'); localComposer:fire('OnTabPressed')
    assert(localComposer:HasFocus() and errors[#errors]:find('No incoming whisper', 1, true),
        'a restricted incoming sender must not reuse the previous reply target')
    localComposer:fire('OnEscapePressed')
    issecretvalue = oldSecret

    local stockInput, slash = widget('EditBox', nil, UIParent), nil
    stockInput:SetScript('OnEnterPressed', function(self) slash = self:GetText() end)
    function stockInput:GetScript(event) return self.scripts[event] end
    local oldUtil = ChatFrameUtil
    ChatFrameUtil = { ChooseBoxForSend = function() return stockInput end }
    local oldCombat, oldAction, oldClear, oldOverride = InCombatLockdown, GetBindingAction, ClearOverrideBindings, SetOverrideBindingClick
    local overrides = {}
    local actions = { ENTER = 'OPENCHAT', ['/'] = 'OPENCHATSLASH', R = 'REPLY' }
    InCombatLockdown = function() return false end
    GetBindingAction = function(key) return actions[key] end
    ClearOverrideBindings = function() overrides = {} end
    SetOverrideBindingClick = function(_, _, key, _, button) overrides[key] = button end
    function openChat:GetName() return self.name end
    openChat:fire('OnEvent', 'PLAYER_LOGIN')
    local function fireBinding(key, down)
        local button = assert(overrides[key])
        if openChat.clickButtons[button .. (down and 'Down' or 'Up')] then
            openChat:fire('OnClick', button, down)
        end
    end
    local function typeText(input, text)
        assert(input:HasFocus())
        input:Insert(text)
        input:fire('OnTextChanged', true)
    end
    fireBinding('ENTER', true)
    assert(localComposer:IsVisible() and localComposer:HasFocus(),
        'Enter must focus the chat input before key release or the next layout update')
    localComposer:Insert('first letters')
    fireBinding('ENTER', false)
    assert(localComposer:HasFocus() and localComposer:GetText() == 'first letters')
    localComposer:SetCursorPosition(5)
    fireBinding('/', true)
    typeText(localComposer, '/')
    fireBinding('/', false)
    assert(localComposer:GetCursorPosition() == 6, 'the duplicate slash must not move the cursor')
    localComposer:fire('OnEnterPressed')
    assert(sent[#sent][1] == 'first/ letters' and not localComposer:IsShown(),
        'the slash shortcut must insert one slash when a chat draft is active')
    fireBinding('/', true)
    assert(localComposer:IsVisible() and localComposer:HasFocus() and localComposer:GetText() == '/',
        'the slash key must focus the input and insert its prefix on press')
    typeText(localComposer, '/')
    typeText(localComposer, 'mockcommand')
    fireBinding('/', false)
    localComposer:fire('OnEnterPressed')
    assert(slash == '/mockcommand' and not localComposer:IsShown(),
        'the native slash echo must not add a second slash or delay typing')
    fireBinding('/', true)
    fireBinding('/', false)
    now = now + .01
    typeText(localComposer, '/')
    assert(localComposer:GetText() == '//', 'a slash typed on a later frame is intentional')
    localComposer:fire('OnEscapePressed')
    fireBinding('R', true)
    fireBinding('R', false)
    assert(partyComposer:HasFocus() and not composer:IsShown(), 'R must fall back instead of using a stale reply target')
    partyComposer:fire('OnEscapePressed')
    emit('CHAT_MSG_BN_WHISPER', 'BN again', 'Real Friend', 42)
    fireBinding('R', true)
    local bnReply = '/w Real Friend '
    assert(composer:HasFocus() and composer:GetText() == bnReply and composer:GetCursorPosition() == #bnReply,
        'R must focus the input and prefill both parts of a Battle.net name on press')
    typeText(composer, 'r')
    fireBinding('R', false)
    assert(composer:GetText() == bnReply, 'the native reply key echo must not add a letter to the prefix')
    emit('CHAT_MSG_WHISPER', 'a newer incoming message', 'Another-Realm')
    fireBinding('R', true)
    fireBinding('R', false)
    assert(composer:GetText() == bnReply .. 'r', 'the reply key should not replace an active draft or swallow typed r')
    typeText(composer, 'eply'); composer:fire('OnEnterPressed')
    assert(slash == '/w Real Friend reply', 'the full named reply should reach Blizzard unchanged even after a newer whisper')
    actions.ENTER, actions['/'], actions.R = 'TOGGLEWORLDMAP', 'JUMP', 'MOVEFORWARD'
    openChat:fire('OnEvent', 'UPDATE_BINDINGS')
    assert(next(overrides) == nil, 'custom Enter, slash, and R bindings must not be overridden')
    InCombatLockdown, GetBindingAction, ClearOverrideBindings, SetOverrideBindingClick = oldCombat, oldAction, oldClear, oldOverride
    focusLocal()
    localComposer:SetText('/w '); localComposer:fire('OnTextChanged', true)
    assert(composer:HasFocus() and composer:GetText() == '/w ' and composer:GetCursorPosition() == 3,
        'typing /w and a space should switch to Whispers without losing the recipient command')
    composer:Insert('New-Realm hello'); composer:fire('OnEnterPressed')
    assert(slash == '/w New-Realm hello' and not composer:IsShown(), 'new conversations use the stock slash parser')
    ChatFrameUtil = oldUtil

    contextAction(chatButton(whispers), 'Hide'); tick()
    emit('CHAT_MSG_WHISPER', 'shared whisper', 'Friend-Realm'); tick()
    assert(whisperDB.whisperChat.state == 'hidden' and sharedToast:IsVisible())
    assert(sharedToast.parts[1]:GetText() == '[Friend-Realm] shared whisper' and sharedToast.parts[2]:GetText() == 'Whispers')
    openChat:fire('OnClick', 'RightButton')
    partyComposer:SetText('/w'); partyComposer:fire('OnEnterPressed')
    assert(sharedComposer:HasFocus() and sharedComposer:GetText() == '' and not composer:IsVisible(),
        '/w routes to Shared when Whispers is hidden')
    sharedComposer:SetText('shared reply'); sharedComposer:fire('OnEnterPressed')
    assert(sent[#sent][1] == 'shared reply' and sent[#sent][4] == 'Friend-Realm')
    openChat:fire('OnClick', 'RightButton')
    partyComposer:SetText('/r'); partyComposer:fire('OnTabPressed')
    assert(sharedComposer:HasFocus() and sharedComposer:GetText() == playerReply and not composer:IsVisible(),
        '/r opens the named reply in Shared when Whispers is hidden')
    sharedComposer:SetText('shared draft'); sharedComposer:SetCursorPosition(6)
    sharedComposer:fire('OnTabPressed')
    assert(localComposer:HasFocus() and not sharedComposer:IsShown()
        and localComposer:GetText() == 'shared draft' and localComposer:GetCursorPosition() == 6,
        'Tab moves a draft out of Shared to the next available chat')
    localComposer:fire('OnEscapePressed')
    pickChat('Whispers')
    assert(whispers:IsVisible() and whisperDB.whisperChat.state == 'docked' and not sharedToast:IsVisible())
    UIErrorsFrame, BNSendWhisper, issecretvalue = oldErrors, oldBNSend, oldSecret
end

-- Group Finder and the Friends menu should open StackChat’s composer, not the parked stock box.
do
    local oldUtil, oldWhisperCommand, oldSecret = ChatFrameUtil, SLASH_WHISPER1, issecretvalue
    local oldBattleNet, oldResolveAccount = C_BattleNet, BNet_GetBNetIDAccount
    local oldGameProject, oldFriendIndex = WOW_PROJECT_ID, BNGetFriendIndex
    WOW_PROJECT_ID = 16001
    local function game(character, realm, overrides)
        local info = { clientProgram = 'WoW', isOnline = true, isInCurrentRegion = true, wowProjectID = WOW_PROJECT_ID,
            characterName = character, realmName = realm }
        for key, value in pairs(overrides or {}) do info[key] = value end
        return info
    end
    local primary, secondary = game('Main', 'New Realm'), {}
    BNGetFriendIndex = function(id) if id == 43 then return 3 end end
    local stockInput = widget('EditBox', nil, UIParent)
    local slash, nativeCall, nativeBattleNet, battleNetSend
    function stockInput:GetScript(event) return self.scripts[event] end
    stockInput:SetScript('OnEnterPressed', function(self) slash = self:GetText() end)
    SLASH_WHISPER1 = '/flüstern'
    BNet_GetBNetIDAccount = function(name)
        if name == 'In Game Friend' then return 41 end
        if name == 'Desktop Friend' then return 42 end
        if name == 'Playing Friend' then return 43 end
    end
    C_BattleNet = {
        GetDefaultTitleWhisperTarget = function(id) if id == 41 then return 'Character-Realm' end end,
        GetAccountInfoByID = function(id)
            if id == 42 then return { battleTag = 'Desktop#1234', gameAccountInfo = { clientProgram = 'App' } } end
            if id == 43 then return { battleTag = 'Regular#1234', gameAccountInfo = primary } end
        end,
        GetFriendNumGameAccounts = function(index) assert(index == 3); return #secondary end,
        GetFriendGameAccountInfo = function(index, slot) assert(index == 3); return secondary[slot] end,
        SendWhisper = function(id, text) battleNetSend = {id, text}; return true end,
    }
    local function setupChatFrameUtil()
        ChatFrameUtil = {
            ChooseBoxForSend = function() return stockInput end,
            SendTellWithMessage = function(...) nativeCall = {...}; return 'native' end,
            SendTell = function(name, chatFrame) return ChatFrameUtil.SendTellWithMessage(name, '', chatFrame) end,
            SendBNetTell = function(name) nativeBattleNet = name; return 'native Battle.net' end,
        }
    end
    setupChatFrameUtil()
    local db = { global = { hideStockChat = true, separateWhispers = false } }
    initialize(db)
    local whispers, composer, sharedComposer, localComposer
    for _, f in ipairs(frames) do
        if f.events.CHAT_MSG_WHISPER then whispers, composer = f, child(f.parent, 'EditBox') end
        if f.events.CHAT_MSG_SAY then localComposer = child(f.parent, 'EditBox') end
        if not sharedComposer and f.kind == 'EditBox' then sharedComposer = f end
    end

    localComposer:Show(); localComposer:SetFocus()
    localComposer:SetText('Local draft')
    ChatFrameUtil.SendTell('Leader-Realm')
    local prefix = SLASH_WHISPER1 .. ' Leader-Realm '
    assert(composer:HasFocus() and composer:GetText() == prefix and composer:GetCursorPosition() == #prefix,
        'Group Finder should focus an addressed StackChat whisper')
    assert(not localComposer:IsShown() and not nativeCall and not slash, 'opening a whisper should not use the stock box or send')
    composer:Insert('Can I join?'); composer:fire('OnEnterPressed')
    assert(slash == prefix .. 'Can I join?' and not composer:IsShown(), 'the addressed whisper should reach Blizzard on Enter')

    -- The Friends menu calls SendBNetTell even when Blizzard can resolve a character.
    slash = nil
    ChatFrameUtil.SendBNetTell('In Game Friend')
    local characterPrefix = SLASH_WHISPER1 .. ' Character-Realm '
    assert(composer:HasFocus() and composer:GetText() == characterPrefix and not nativeBattleNet and not slash,
        'the Friends menu should start a character whisper when Blizzard provides a target')
    composer:Insert('Hi on WoW'); composer:fire('OnEnterPressed')
    assert(slash == characterPrefix .. 'Hi on WoW')

    local function checkPlayingFriend(target)
        ChatFrameUtil.SendBNetTell('Playing Friend')
        assert(composer:HasFocus() and composer:GetText() == SLASH_WHISPER1 .. ' ' .. target .. ' ',
            'the Friends menu should open a draft to ' .. target)
        composer:fire('OnEscapePressed')
    end
    checkPlayingFriend('Main-NewRealm')
    primary = game('Alt', 'Old Realm')
    checkPlayingFriend('Alt-OldRealm') -- Resolve the new character each time the menu action is used.
    primary, secondary = { clientProgram = 'App' }, { game('Alt', 'Old Realm') }
    checkPlayingFriend('Alt-OldRealm')
    secondary[2] = game('Main', 'New Realm')
    checkPlayingFriend('Playing Friend') -- Two unselected characters; do not guess which one to whisper.
    secondary = {}
    for _, incompatible in ipairs({ game('Offline', 'New Realm', { isOnline = false }),
        game('Hidden', 'New Realm', { isAppearOffline = true }), game('Abroad', 'New Realm', { isInCurrentRegion = false }),
        game('Retail', 'New Realm', { wowProjectID = 1 }), game(nil, 'New Realm'), game('NoRealm') }) do
        primary = incompatible
        checkPlayingFriend('Playing Friend')
    end
    primary = game('Alt', 'Old Realm')

    slash = nil
    ChatFrameUtil.SendBNetTell('Desktop Friend')
    local accountPrefix = SLASH_WHISPER1 .. ' Desktop Friend '
    assert(composer:HasFocus() and composer:GetText() == accountPrefix and not nativeBattleNet and not battleNetSend,
        'the Friends menu should address the combined composer to the Battle.net account without sending')
    composer:Insert('Hi on Battle.net')
    contextAction(chatButton(whispers), 'Hide'); tick()
    assert(sharedComposer:HasFocus() and sharedComposer:GetText() == accountPrefix .. 'Hi on Battle.net')
    sharedComposer:fire('OnEnterPressed')
    assert(battleNetSend and battleNetSend[1] == 42 and battleNetSend[2] == 'Hi on Battle.net' and not slash,
        'moving the draft to Shared must preserve the exact Battle.net recipient')

    battleNetSend = nil
    ChatFrameUtil.SendBNetTell('Desktop Friend')
    assert(sharedComposer:HasFocus() and sharedComposer:GetText() == accountPrefix)
    sharedComposer:fire('OnEnterPressed')
    assert(not battleNetSend and not slash and not sharedComposer:IsShown(), 'an empty draft must not send')
    ChatFrameUtil.SendBNetTell('Desktop Friend')
    local changedAddress = SLASH_WHISPER1 .. ' Other-Realm A different recipient'
    sharedComposer:SetText(changedAddress); sharedComposer:fire('OnEnterPressed')
    assert(slash == changedAddress and not battleNetSend, 'editing the address must not send to the original Battle.net account')

    local oldErrors, errorText = UIErrorsFrame
    UIErrorsFrame = { AddMessage = function(_, text) errorText = text end }
    ChatFrameUtil.SendBNetTell('Desktop Friend')
    local sendCount = #sent
    sharedComposer:SetText('No address'); sharedComposer:fire('OnEnterPressed')
    assert(errorText and sharedComposer:HasFocus() and #sent == sendCount and not battleNetSend,
        'removing the address must not fall through to the combined chat’s last recipient')
    sharedComposer:SetText(accountPrefix .. 'Draft before reconnect')
    local resolveAccount = BNet_GetBNetIDAccount
    BNet_GetBNetIDAccount = function() return 99 end
    sharedComposer:fire('OnEnterPressed')
    assert(not battleNetSend and sharedComposer:HasFocus() and errorText:find('not available', 1, true),
        'a changed account ID must not send to a potentially different recipient')
    sharedComposer:fire('OnEscapePressed')
    BNet_GetBNetIDAccount, UIErrorsFrame = resolveAccount, oldErrors
    ChatFrameUtil.SendTellWithMessage('Other-Realm', 'Hello')
    assert(sharedComposer:HasFocus() and sharedComposer:GetText() == SLASH_WHISPER1 .. ' Other-Realm Hello'
        and sharedComposer:GetCursorPosition() == #sharedComposer:GetText() and not composer:IsVisible(),
        'a prefilled UI whisper should use Shared when Whispers is hidden')
    sharedComposer:fire('OnEscapePressed')

    local restricted = 'restricted'
    issecretvalue = function(value) return value == restricted end
    assert(ChatFrameUtil.SendTell(restricted) == 'native' and nativeCall[1] == restricted and not sharedComposer:IsShown(),
        'restricted names should be left to Blizzard')
    assert(ChatFrameUtil.SendBNetTell(restricted) == 'native Battle.net' and nativeBattleNet == restricted)
    assert(ChatFrameUtil.SendBNetTell('Unknown Account') == 'native Battle.net' and nativeBattleNet == 'Unknown Account'
        and not sharedComposer:IsShown(), 'unresolvable accounts should be left to Blizzard')
    db.global.hideStockChat = false
    local preferredFrame = {}
    assert(ChatFrameUtil.SendTell('Stock-Realm', preferredFrame) == 'native' and nativeCall[1] == 'Stock-Realm'
        and nativeCall[2] == '' and nativeCall[3] == preferredFrame and not sharedComposer:IsShown(),
        'showing stock chat should restore native UI whisper behavior')
    assert(ChatFrameUtil.SendBNetTell('Desktop Friend') == 'native Battle.net' and nativeBattleNet == 'Desktop Friend',
        'showing stock chat should also leave Battle.net whispers to Blizzard')

    setupChatFrameUtil()
    local oldTimer = C_Timer
    C_Timer = { NewTimer = function() return { Cancel = function() end } end }
    initialize({ global = { hideStockChat = true, separateWhispers = true } })
    local function focusedComposer()
        for _, frame in ipairs(frames) do if frame.kind == 'EditBox' and frame:HasFocus() then return frame end end
    end
    local count = #sent
    nativeBattleNet, battleNetSend = nil, nil
    ChatFrameUtil.SendBNetTell('Playing Friend')
    composer = focusedComposer()
    assert(composer and composer:GetText() == '' and #sent == count and not nativeBattleNet)
    composer:Insert('Hi character'); composer:fire('OnEnterPressed')
    assert(#sent == count + 1 and sent[#sent][2] == 'WHISPER' and sent[#sent][4] == 'Alt-OldRealm')
    ChatFrameUtil.SendBNetTell('Desktop Friend')
    local accountComposer = focusedComposer()
    assert(accountComposer and accountComposer ~= composer and accountComposer:GetText() == ''
        and not nativeBattleNet and not battleNetSend, 'the account should open its own conversation without sending')
    accountComposer:Insert('Hi account'); accountComposer:fire('OnEnterPressed')
    assert(battleNetSend and battleNetSend[1] == 42 and battleNetSend[2] == 'Hi account')
    C_BattleNet, BNet_GetBNetIDAccount, C_Timer = oldBattleNet, oldResolveAccount, oldTimer
    WOW_PROJECT_ID, BNGetFriendIndex = oldGameProject, oldFriendIndex
    ChatFrameUtil, SLASH_WHISPER1, issecretvalue = oldUtil, oldWhisperCommand, oldSecret
end

-- Chat-opening shortcuts fall back by membership rather than opening a hidden whisper.
do
    local wasInParty, wasInGuild, oldTimer = inParty, inGuild, C_Timer
    C_Timer = { NewTimer = function() return { Cancel = function() end } end }
    for _, separate in ipairs({true, false}) do
        for _, membership in ipairs({
            {true, true, 'CHAT_MSG_PARTY'}, {false, true, 'CHAT_MSG_GUILD'}, {false, false, 'CHAT_MSG_SAY'},
        }) do
            for _, button in ipairs({'LeftButton', 'RightButton', 'MiddleButton'}) do
                inParty, inGuild = membership[1], membership[2]
                initialize({global = {separateWhispers = separate}})
                local openChat, fallback
                for _, f in ipairs(frames) do
                    if f.name == 'StackChatOpenChatButton' then openChat = f end
                    if f.events[membership[3]] then fallback = child(f.parent, 'EditBox') end
                end
                local function checkFallback(reason)
                    openChat:fire('OnClick', button, true)
                    assert(fallback:HasFocus() and fallback:IsVisible(), button .. ' should use ' .. membership[3] .. ': ' .. reason)
                    local prefix = button == 'RightButton' and '/' or ''
                    assert(fallback:GetText() == prefix)
                    if button ~= 'LeftButton' then
                        fallback:Insert(button == 'RightButton' and '/' or 'r')
                        fallback:fire('OnTextChanged', true)
                        assert(fallback:GetText() == prefix, 'the fallback must suppress the shortcut character echo')
                    end
                    fallback:fire('OnEscapePressed')
                end
                checkFallback('no previous chat')

                for _, f in ipairs(frames) do
                    if f.events.CHAT_MSG_WHISPER then f:fire('OnEvent', 'CHAT_MSG_WHISPER', 'hello', 'Friend-Realm') end
                end
                openChat:fire('OnClick', 'MiddleButton', true)
                local whisperInput
                for _, f in ipairs(frames) do
                    if f.kind == 'EditBox' and f:HasFocus() then whisperInput = f; break end
                end
                assert(whisperInput and whisperInput ~= fallback and whisperInput:IsVisible(), 'R should reply to a docked whisper')
                whisperInput:fire('OnEscapePressed')
                openChat:fire('OnClick', button, true)
                assert(whisperInput:HasFocus(), button .. ' should still open a docked recent or reply whisper')
                whisperInput:fire('OnEscapePressed')

                local whisperButton = chatButton(child(whisperInput.parent, 'Frame'))
                contextAction(whisperButton, 'Hide')
                assert(not whisperButton:IsShown())
                checkFallback('the previous whisper is hidden')
                for _, f in ipairs(frames) do
                    assert(f.kind ~= 'EditBox' or not f:HasFocus(), 'the shortcut must not focus a whisper in Shared')
                end
            end
        end
    end
    inParty, inGuild, C_Timer = wasInParty, wasInGuild, oldTimer
end

-- If the slash override fires while typing, it must insert rather than swallow the key.
do
    local oldUtil, wasInParty, wasInGuild = ChatFrameUtil, inParty, inGuild
    inParty, inGuild = false, false
    for _, state in ipairs({ 'docked', 'floating', 'hidden' }) do
        initialize({ localChat = { state = state } })
        local openChat
        for _, f in ipairs(frames) do
            if f.name == 'StackChatOpenChatButton' then openChat = f end
        end
        local function focusedComposer()
            for _, f in ipairs(frames) do
                if f.kind == 'EditBox' and f:IsVisible() and f:HasFocus() then return f end
            end
            error('no focused composer')
        end
        local stockInput, command = widget('EditBox', nil, UIParent), nil
        stockInput:SetScript('OnEnterPressed', function(self) command = self:GetText() end)
        function stockInput:GetScript(event) return self.scripts[event] end
        ChatFrameUtil = { ChooseBoxForSend = function() return stockInput end }

        openChat:fire('OnClick', 'LeftButton')
        local composer = focusedComposer()
        openChat:fire('OnClick', 'RightButton')
        assert(composer:GetText() == '/' and focusedComposer() == composer,
            'Enter followed by the slash binding must retain the slash in the active composer: ' .. state)
        composer:Insert('e waves'); composer:fire('OnEnterPressed')
        assert(command == '/e waves' and not composer:IsShown(), 'the full emote must reach the stock slash parser')

        openChat:fire('OnClick', 'RightButton')
        composer = focusedComposer()
        assert(composer:GetText() == '/', 'slash alone still opens chat with exactly one slash')
        composer:SetText('before after'); composer:SetCursorPosition(6)
        openChat:fire('OnClick', 'RightButton')
        assert(composer:GetText() == 'before/ after' and composer:GetCursorPosition() == 7,
            'a bound slash inserts at the cursor without replacing the draft')
        openChat:fire('OnClick', 'LeftButton')
        assert(composer:GetText() == 'before/ after', 'a repeated Enter binding must not replace or submit the draft')
        composer:SetText(''); composer:fire('OnTabPressed')
        local switched = focusedComposer()
        openChat:fire('OnClick', 'RightButton')
        assert(switched:GetText() == '/' and focusedComposer() == switched,
            'typing a bound slash must not switch back to Local')
        switched:fire('OnEscapePressed')
    end
    ChatFrameUtil, inParty, inGuild = oldUtil, wasInParty, wasInGuild
end

do
    function hooksecurefunc(target, method, after)
        if type(target) == 'string' then target, method, after = _G, target, method end
        local original = target[method]
        target[method] = function(...)
            local result = original(...)
            after(...)
            return result
        end
    end
    local function stockWindow(name)
        return setmetatable(widget('ScrollingMessageFrame', name, UIParent), nil)
    end
    ChatFrame1 = stockWindow('ChatFrame1')
    ChatFrame1:RegisterEvent('CHAT_MSG_SYSTEM')
    ChatFrame2 = stockWindow('ChatFrame2')
    ChatFrame2:Hide()
    GeneralDockManager = widget('Frame', 'GeneralDockManager', UIParent)
    ChatFrame1Tab = widget('Button', 'ChatFrame1Tab', GeneralDockManager)
    ChatFrame2Tab = widget('Button', 'ChatFrame2Tab', UIParent)
    QuickJoinToastButton = widget('Button', 'QuickJoinToastButton', UIParent)
    local socialClicks, socialOpen = 0, false
    local oldNumFriends, onlineFriends = BNGetNumFriends, 6
    BNGetNumFriends = function() return 8, onlineFriends end
    FRIEND_TAB_FRIENDS = 1
    function ToggleFriendsFrame(tab)
        assert(tab == FRIEND_TAB_FRIENDS, 'Social must request the native Friends tab')
        socialClicks, socialOpen = socialClicks + 1, not socialOpen
    end
    ChatFrame1EditBox = widget('EditBox', 'ChatFrame1EditBox', UIParent)
    ChatFrame1.editBox, DEFAULT_CHAT_FRAME = ChatFrame1EditBox, ChatFrame1
    CHAT_FRAMES = {'ChatFrame1', 'ChatFrame2'}
    NUM_CHAT_WINDOWS = 2
    function FCF_OpenTemporaryWindow()
        ChatFrame11 = stockWindow('ChatFrame11')
        ChatFrame11Tab = widget('Button', 'ChatFrame11Tab', UIParent)
        CHAT_FRAMES[#CHAT_FRAMES + 1] = 'ChatFrame11'
    end

    local stockDB = {}
    initialize(stockDB)
    local function findToggle()
        for _, f in ipairs(frames) do
            if not f:GetParent() and f.parts[1] and f.parts[1]:GetText() == 'StackChat' then
                for _, part in ipairs(f.parts) do
                    if part:GetText() == 'Hide stock WoW chat' then return part.points.LEFT[1] end
                end
            end
        end
        error('stock chat toggle not found')
    end
    local toggle = findToggle()
    local function setHidden(on)
        toggle:SetChecked(on); toggle:fire('OnClick')
        assert(stockDB.global.hideStockChat == on)
    end
    assert(toggle:GetChecked() and stockDB.global.hideStockChat)
    local function findSocialButton()
        for _, f in ipairs(frames) do
            if f.name == 'StackChatSocialButton' then return f end
        end
        error('StackChat Social button not found')
    end
    local social = findSocialButton()
    local function findSharedMenu()
        for _, f in ipairs(frames) do
            if f.kind == 'DropdownButton' and f.parent.parts[1] and f.parent.parts[1]:GetText() == 'Shared' then
                return f
            end
        end
        error('Shared dropdown not found')
    end
    local sharedMenu = findSharedMenu()
    local sharedHeader = sharedMenu:GetParent()
    local pos = social.points.CENTER
    assert(social:IsVisible() and social:GetParent() == UIParent and pos[1] == UIParent and pos[2] == 'TOPLEFT')
    assert(pos[3] == sharedHeader:GetLeft() - 5 and pos[4] == sharedHeader:GetTop() - sharedHeader:GetHeight() / 2 - UIParent:GetTop(),
        'Social must start 5 px left of the stack, centered vertically on Shared')
    assert(social:GetWidth() == 32 and social:GetHeight() == 32)
    assert(social.normalAtlas == 'quickjoin-button-friendslist-up' and social.pushedAtlas == 'quickjoin-button-friendslist-down')
    local function friendEvent(event, ...)
        if social.events[event] then social:fire('OnEvent', event, ...) end
    end
    assert(social.parts[1]:GetText() == 6)
    -- A presence update can arrive without an account login/logout or a change in roster size.
    onlineFriends = 3
    friendEvent('BN_FRIEND_INFO_CHANGED', 41)
    assert(social.parts[1]:GetText() == 3, 'Battle.net roster updates must refresh the Social count')
    friendEvent('BN_FRIEND_INFO_CHANGED', 41)
    assert(social.parts[1]:GetText() == 3, 'another update for the same friend must not inflate the count')
    onlineFriends = 4
    friendEvent('BN_FRIEND_ACCOUNT_ONLINE', 42)
    assert(social.parts[1]:GetText() == 4)
    onlineFriends = 3
    friendEvent('BN_FRIEND_ACCOUNT_OFFLINE', 42)
    assert(social.parts[1]:GetText() == 3)
    social:fire('OnClick', 'LeftButton'); assert(socialClicks == 1 and socialOpen)
    social:fire('OnClick', 'LeftButton'); assert(socialClicks == 2 and not socialOpen)
    local function socialMenuAction(label)
        social:fire('OnClick', 'RightButton')
        assert(menuLabels(menu) == label)
        menuAction(label)()
    end
    social:fire('OnDragStart'); assert(social.moving ~= true, 'a locked icon must not move')
    socialMenuAction('Unlock')
    assert(social.movable and social.dragButton == 'LeftButton')
    assert(social.pushedAtlas == social.normalAtlas and social:GetHighlightTexture():GetAlpha() == 0)
    assert(social:GetNormalTexture().desaturated and social:GetPushedTexture().desaturated)
    sharedMenu:fire('OnClick', 'RightButton'); assert(menuLabels(menu) == 'Unlock', 'the stack must stay locked')
    social:fire('OnClick', 'LeftButton'); assert(socialClicks == 2, 'adjust mode must not toggle Friends')
    social:fire('OnDragStart'); assert(social.moving)
    social:ClearAllPoints()
    social:SetPoint('TOPLEFT', UIParent, 'TOPLEFT', 200, -150) -- Simulate the native move.
    social:fire('OnDragStop'); assert(not social.moving and not stockDB.global.socialButtonPosition)
    socialMenuAction('Lock')
    assert(not social.movable and not rawget(social, 'dragButton'))
    assert(social.pushedAtlas == 'quickjoin-button-friendslist-down' and social:GetHighlightTexture():GetAlpha() == 1)
    assert(not social:GetNormalTexture().desaturated and not social:GetPushedTexture().desaturated)
    assert(stockDB.global.socialButtonPosition.x == 216 and stockDB.global.socialButtonPosition.y == -166)
    assert(sharedHeader:GetLeft() - 5 == pos[3], 'moving Social must not move the stack')
    assert(social.points.CENTER[3] == 216 and social.points.CENTER[4] == -166)
    assert(ChatFrame1:IsShown() and ChatFrame1.events.CHAT_MSG_SYSTEM, 'stock layout and event subscriptions must be preserved')
    for _, frame in ipairs({ChatFrame1, ChatFrame1Tab, ChatFrame2Tab, GeneralDockManager, QuickJoinToastButton, ChatFrame1EditBox}) do
        assert(not frame:IsVisible(), frame.name .. ' should be hidden')
    end

    local composer, binding
    for _, f in ipairs(frames) do
        if f.name == 'StackChatOpenChatButton' then binding = f end
    end
    local nativeCommand
    ChatFrame1EditBox:SetScript('OnEnterPressed', function(self) nativeCommand = self:GetText() end)
    function ChatFrame1EditBox:GetScript(event) return self.scripts[event] end
    binding:fire('OnClick', 'RightButton')
    for _, f in ipairs(frames) do if f.kind == 'EditBox' and f:HasFocus() then composer = f; break end end
    assert(composer and composer:IsVisible())
    composer:SetText('/mockcommand'); composer:fire('OnEnterPressed')
    assert(nativeCommand == '/mockcommand' and not composer:IsShown())

    ChatFrame2Minimized = widget('Button', 'ChatFrame2Minimized', UIParent)
    for _, f in ipairs(frames) do
        if f.events.UPDATE_FLOATING_CHAT_WINDOWS then f:fire('OnEvent', 'UPDATE_FLOATING_CHAT_WINDOWS') end
    end
    assert(ChatFrame2Minimized:IsShown() and not ChatFrame2Minimized:IsVisible())
    FCF_OpenTemporaryWindow()
    assert(ChatFrame11:IsShown() and not ChatFrame11:IsVisible() and not ChatFrame11Tab:IsVisible())
    local alternateParent = widget('Frame', nil, UIParent)
    ChatFrame2Tab:SetParent(alternateParent)
    assert(not ChatFrame2Tab:IsVisible())
    ChatFrame1Tab:SetParent(alternateParent)
    ChatFrame1Tab:SetParent(GeneralDockManager)
    assert(not ChatFrame1Tab:IsVisible())
    ChatFrame1EditBox:Hide()
    setHidden(false)
    assert(ChatFrame1:IsVisible() and ChatFrame1:GetParent() == UIParent and not ChatFrame2:IsShown())
    assert(ChatFrame1Tab:IsVisible() and ChatFrame1Tab:GetParent() == GeneralDockManager)
    assert(ChatFrame2Tab:IsVisible() and ChatFrame2Tab:GetParent() == alternateParent)
    assert(ChatFrame11:IsVisible() and ChatFrame11Tab:IsVisible() and not ChatFrame1EditBox:IsShown())
    assert(GeneralDockManager:IsVisible() and QuickJoinToastButton:IsVisible())
    assert(not social:IsVisible(), 'do not duplicate the stock Social button')
    assert(ChatFrame2Minimized:IsVisible() and ChatFrame2Minimized:GetParent() == UIParent)
    setHidden(true); assert(not ChatFrame1:IsVisible() and not ChatFrame2Tab:IsVisible())
    setHidden(false); assert(ChatFrame1:IsVisible() and ChatFrame2Tab:IsVisible())

    for _, layout in pairs(stockDB) do
        if type(layout) == 'table' and layout.state then layout.state = 'docked' end
    end
    stockDB.global.buttonCorner = 'BELOWRIGHT'
    stockDB.stack.x = 400
    initialize(stockDB)
    assert(not findToggle():GetChecked() and ChatFrame1:IsVisible(), 'opt-out must survive reload')
    toggle, social = findToggle(), findSocialButton()
    sharedMenu = findSharedMenu()
    assert(not social:IsVisible() and not sharedMenu:IsVisible())
    setHidden(true)
    assert(social:IsVisible() and not sharedMenu:IsVisible(), 'Social must work without any hidden chats')
    assert(social.points.CENTER[3] == 216 and social.points.CENTER[4] == -166,
        'the saved position must survive reload and changes to the stack position')
    social:fire('OnClick', 'LeftButton'); assert(socialClicks == 3 and socialOpen)
    setHidden(false)
    ToggleFriendsFrame, FRIEND_TAB_FRIENDS = nil, nil
    BNGetNumFriends = oldNumFriends
end

-- Expanded WoW: Forever routes: membership, quiet notices, opt-in filters and identity-based pins.
do
    local oldGroup, oldRaid, oldInstance, oldGuild = IsInGroup, IsInRaid, IsInInstance, C_GuildInfo
    local oldVoice, oldCvar, oldClub, oldGuid, oldTimer, oldBN = C_VoiceChat, GetCVarBool, C_Club, UnitGUID, C_Timer, C_BattleNet
    local oldJoined, oldChannelInfo, oldList, oldUtil = GetChannelList, C_ChatInfo.GetChannelInfoFromIdentifier, ListChannelByName, ChatFrameUtil
    local homeRaid, instanceGroup, inBG, officerAccess, speech = false, false, false, false, true
    LE_PARTY_CATEGORY_INSTANCE = 2
    IsInGroup = function(which) if which == LE_PARTY_CATEGORY_INSTANCE then return instanceGroup end return oldGroup(which) end
    IsInRaid = function(which) assert(which == LE_PARTY_CATEGORY_HOME); return homeRaid end
    IsInInstance = function() return inBG, inBG and 'pvp' or 'none' end
    C_GuildInfo = { IsGuildOfficer = function() return officerAccess end, GetMOTD = function() return 'Welcome' end }
    C_Club = { GetGuildClubId = function() return 123 end }
    UnitGUID = function() return 'Player-Chats' end
    C_VoiceChat = {}; GetCVarBool = function(key) assert(key == 'speechToText'); return speech end
    C_BattleNet = { GetAccountInfoByID = function(id) if id == 42 then return { battleTag = 'Stable#1234' } end end }
    local pending, idle = {}, 0
    C_Timer = { After = function(_, f) pending[#pending + 1] = f end,
        NewTimer = function() idle = idle + 1; return { Cancel = function() end } end }
    local function advance()
        now = now + 1
        local callbacks = pending
        pending = {}
        for _, callback in ipairs(callbacks) do callback() end
    end

    local joined = { 1, 'General - Valley', false, 4, 'Raid Friends', false, 6, 'Find Group - Valley', false,
        9, 'Community:43:99', false, 11, 'Trade - City', false, 8, 'Trade (Local) - Valley', false, 12, 'Services', false }
    local defenseSlot, worldSlot = 14, 15
    GetChannelList = function() return unpack(joined) end
    local oldShortcut = C_ChatInfo.GetChannelShortcutForChannelID
    C_ChatInfo.GetChannelShortcutForChannelID = function(id)
        local shortcuts = { [1] = 'General', [2] = 'Trade', [42] = 'Services', [77] = 'TradeLocal' }
        return shortcuts[id]
    end
    C_ChatInfo.GetChannelInfoFromIdentifier = function(identifier)
        local slot = tonumber(identifier)
        if slot == 1 then return { zoneChannelID = 1 } end
        if slot == 6 then return { zoneChannelID = 26 } end
        if slot == 8 then return { zoneChannelID = 77 } end -- Fixture ID; resolved by shortcut, not hardcoded by StackChat.
        if slot == 11 then return { zoneChannelID = 2 } end
        if slot == 12 then return { zoneChannelID = 42 } end
        if slot == defenseSlot then return { zoneChannelID = 22 } end
        if slot == worldSlot then return { zoneChannelID = 23 } end
        return { zoneChannelID = 0 }
    end
    local requested
    ListChannelByName = function(slot) requested = slot end
    ChatFrameUtil = { ResolveChannelName = function(name)
        if name == 'Community:43:99' then return 'My Community - Raids' end
    end }

    local config = { global = { hideStockChat = false }, officerSettings = { saveScrollback = true },
        tradeSettings = { saveScrollback = true }, channelPins = {
            ['zone:42'] = { enabled = true, title = 'Services' },
            ['name:tradelocal'] = { enabled = true, title = 'TradeLocal' },
            ['zone:22'] = { enabled = true, title = 'LocalDefense' },
        } }
    initialize(config)
    local function emit(event, ...)
        for _, f in ipairs(frames) do if f.events[event] then f:fire('OnEvent', event, ...) end end
    end
    local function chat(title)
        for _, tooltip in ipairs(frames) do
            if tooltip:GetParent() and tooltip.parent.kind == 'Button' and tooltip.parts[1] and tooltip.parts[1]:GetText() == title then
                for _, f in ipairs(frames) do
                    if f.parent == tooltip.parent.parent and f.scripts.OnEvent then
                        return f, child(f, 'ScrollingMessageFrame'), tooltip.parent
                    end
                end
            end
        end
    end
    local function settingsPanel(title)
        for _, f in ipairs(frames) do
            if not f:GetParent() and f.parts[1] and f.parts[1]:GetText() == title then return f end
        end
        error('missing settings panel: ' .. title)
    end
    local function filterLabels(title)
        local panel = settingsPanel(title)
        local scroll = child(panel, 'ScrollFrame')
        return scroll and scroll.scrollChild.parts or panel.parts
    end
    local function checkbox(title, label)
        for _, part in ipairs(filterLabels(title)) do
            if part:GetText() == label then return part.points.LEFT[1] end
        end
        error('missing ' .. title .. ' option: ' .. label)
    end
    local function toggle(title, label, value)
        local button = checkbox(title, label)
        button:SetChecked(value); button:fire('OnClick')
    end
    local function showFromShared(title)
        for _, f in ipairs(frames) do
            if f.kind == 'DropdownButton' and f.parent.parts[1]:GetText() == 'Shared' then
                f:SetMenuOpen(true)
                local action = menuAction(title, 2, notifyIndex() - 2)
                f:CloseMenu(); action(); return
            end
        end
        error('missing Shared dropdown')
    end
    local function includes(history, literal)
        for _, message in ipairs(history.messages) do if message:find(literal, 1, true) then return true end end
        return false
    end
    local function sendCommand(command, title, text)
        local binding
        for _, f in ipairs(frames) do if f.name == 'StackChatOpenChatButton' then binding = f end end
        binding:fire('OnClick', 'RightButton')
        local box
        for _, f in ipairs(frames) do if f.kind == 'EditBox' and f:HasFocus() then box = f end end
        box:SetText(command); box:fire('OnTextChanged', true)
        local window = chat(title)
        local destination = child(window.parent, 'EditBox')
        assert(destination:HasFocus(), command .. ' did not focus ' .. title)
        destination:SetText(text); destination:fire('OnEnterPressed')
    end

    local raid, raidHistory = chat('Raid')
    local instance, instanceHistory = chat('Instance')
    local officer, officerHistory = chat('Officer')
    assert(not raid:IsVisible() and not instance:IsVisible() and not officer:IsVisible())
    emit('CHAT_MSG_OFFICER', 'not authorized', 'Guildmate')
    assert(#officerHistory.messages == 0 and not config.officerSettings.saveScrollback)
    homeRaid, instanceGroup, officerAccess, inBG = true, true, true, true
    emit('GROUP_ROSTER_UPDATE'); emit('GUILD_ROSTER_UPDATE'); emit('ZONE_CHANGED_NEW_AREA')
    for _, window in ipairs({raid, instance, officer}) do
        assert(not window:IsVisible() and chatButton(window):IsVisible())
        click(chatButton(window))
    end
    assert(config.encounterChat.state == 'hidden' and config.battlegroundChat.state == 'hidden'
        and config.progressionChat.state == 'hidden')
    emit('CHAT_MSG_RAID_LEADER', 'move now', 'Lead')
    emit('CHAT_MSG_RAID_WARNING', 'warning', 'Lead')
    emit('CHAT_MSG_INSTANCE_CHAT_LEADER', 'ready?', 'Guide')
    emit('CHAT_MSG_OFFICER', 'private officer discussion', 'Guildmate')
    assert(includes(raidHistory, '[Leader]') and includes(raidHistory, '[Raid Warning]'))
    assert(includes(instanceHistory, 'ready?') and not includes(instanceHistory, 'move now'))
    assert(includes(officerHistory, 'private officer discussion') and not config.scrollback.officerSettings)
    sendCommand('/ra ', 'Raid', 'raid reply'); assert(sent[#sent][2] == 'RAID')
    sendCommand('/i ', 'Instance', 'instance reply'); assert(sent[#sent][2] == 'INSTANCE_CHAT')
    sendCommand('/o ', 'Officer', 'officer reply'); assert(sent[#sent][2] == 'OFFICER')
    officerAccess, homeRaid, instanceGroup = false, false, false
    emit('GUILD_ROSTER_UPDATE'); emit('GROUP_ROSTER_UPDATE')
    assert(not raid:IsVisible() and not instance:IsVisible() and not officer:IsVisible() and #officerHistory.messages == 0)

    local _, localHistory = chat('Local')
    local _, partyHistory = chat('Party')
    emit('CHAT_MSG_MONSTER_PARTY', 'NPC party line', 'NPC')
    emit('CHAT_MSG_MONSTER_WHISPER', 'NPC private line', 'NPC')
    assert(includes(localHistory, 'NPC party line') and includes(localHistory, 'NPC private line') and #partyHistory.messages == 0)
    toggle('Local', 'Show NPC speech', false)
    toggle('Local', 'Show built-in text emotes', false)
    emit('CHAT_MSG_MONSTER_SAY', 'filtered speech', 'NPC')
    emit('CHAT_MSG_TEXT_EMOTE', 'Someone waves.', 'Someone')
    emit('CHAT_MSG_EMOTE', 'greets the group.', 'Someone')
    assert(not includes(localHistory, 'filtered speech') and not includes(localHistory, 'waves.') and includes(localHistory, 'greets the group.'))

    local _, guildHistory = chat('Guild')
    assert(#guildHistory.messages == 1 and includes(guildHistory, 'Welcome'))
    emit('GUILD_MOTD', 'Welcome')
    assert(#guildHistory.messages == 1)
    local function bridged(event, text)
        emit(event, text, 'External Name', nil,nil,nil,nil,nil,nil,nil,nil,nil,nil,nil,nil,nil,nil,nil,{ userID = 9 })
    end
    bridged('CHAT_MSG_GUILD', 'blocked bridge')
    bridged('CHAT_MSG_GUILD_DISCORD', 'blocked explicit bridge')
    assert(#guildHistory.messages == 1 and not config.scrollback.guildSettings)
    toggle('Guild', 'Show linked Discord messages', true)
    bridged('CHAT_MSG_GUILD', 'accepted bridge')
    assert(includes(guildHistory, '[Discord] External Name: accepted bridge'))
    advance()
    local guildSaved = config.scrollback.guildSettings.chats['123']
    assert(#guildSaved == 1 and guildSaved[1].chatType == 'GUILD_DISCORD')
    toggle('Guild', 'Show linked Discord messages', false)
    assert(not includes(guildHistory, 'accepted bridge'))
    local _, systemHistory = chat('System Messages')
    do
        local oldFormatter = ChatFrameUtil.GetAuctionHouseNotificationText
        local oldStarted, oldCommodity = ERR_AUCTION_STARTED, ERR_AUCTION_COMMODITY_WON_S
        ERR_AUCTION_STARTED = 'Auction created.'
        ChatFrameUtil.GetAuctionHouseNotificationText = function(notification, item)
            if notification == 0 then assert(item == nil); return 'Bid accepted.' end
            if notification == 4 then return 'Auction sold: ' .. item end
            return ''
        end
        ERR_AUCTION_COMMODITY_WON_S = 'You bought %s × %d.'
        local _, lootHistory = chat('Loot')
        local lootCount = #lootHistory.messages
        local function checkAuction(event, expected, ...)
            local count = #systemHistory.messages
            emit(event, ...)
            assert(#systemHistory.messages == count + 1 and systemHistory.messages[count + 1] == expected,
                event .. ' should add exactly one localized line to System Messages')
        end
        local item = '|Hitem:2589|h[Linen Cloth]|h'
        checkAuction('AUCTION_HOUSE_SHOW_FORMATTED_NOTIFICATION', 'Auction sold: ' .. item, 4, item, 123)
        checkAuction('AUCTION_HOUSE_SHOW_NOTIFICATION', 'Bid accepted.', 0)
        checkAuction('AUCTION_HOUSE_AUCTION_CREATED', 'Auction created.', 123)
        checkAuction('AUCTION_HOUSE_SHOW_COMMODITY_WON_NOTIFICATION', 'You bought Linen Cloth × 3.', 'Linen Cloth', 3)
        assert(#lootHistory.messages == lootCount, 'auction notices must not also go to Loot')

        local label = 'Show system messages'
        toggle('System Messages', label, false)
        assert(not includes(systemHistory, 'Auction sold: '))
        emit('AUCTION_HOUSE_SHOW_FORMATTED_NOTIFICATION', 4, 'blocked auction notice', 124)
        toggle('System Messages', label, true)
        assert(includes(systemHistory, 'Auction sold: ' .. item) and not includes(systemHistory, 'blocked auction notice'))
        local count = #systemHistory.messages
        emit('AUCTION_HOUSE_SHOW_NOTIFICATION', 99)
        assert(#systemHistory.messages == count, 'an unrecognized auction notice should not add a blank line')
        ChatFrameUtil.GetAuctionHouseNotificationText = oldFormatter
        ERR_AUCTION_STARTED, ERR_AUCTION_COMMODITY_WON_S = oldStarted, oldCommodity
    end
    emit('CHAT_MSG_BN_INLINE_TOAST_BROADCAST', 'broadcast', 'Friend')
    assert(not includes(systemHistory, 'broadcast'))
    toggle('System Messages', 'Show Battle.net broadcasts', true)
    emit('CHAT_MSG_BN_INLINE_TOAST_BROADCAST', 'broadcast', 'Friend')
    assert(includes(systemHistory, 'broadcast'))

    local encounter, encounterHistory = chat('Encounter')
    local bg, bgHistory = chat('Battleground Updates')
    local progression, progressionHistory = chat('Progression')
    assert(not encounter:IsVisible() and not bg:IsVisible() and not progression:IsVisible())
    assert(not child(encounter.parent, 'EditBox') and not child(bg.parent, 'EditBox') and not child(progression.parent, 'EditBox'))
    emit('CHAT_MSG_RAID_BOSS_WHISPER', 'move alone', 'Boss')
    emit('CHAT_MSG_BG_SYSTEM_HORDE', 'flag taken')
    emit('CHAT_MSG_COMBAT_XP_GAIN', '10 XP')
    showFromShared('Encounter'); showFromShared('Battleground Updates'); showFromShared('Progression')
    assert(includes(encounterHistory, '[Personal] Boss: move alone') and includes(bgHistory, 'flag taken'))
    assert(includes(progressionHistory, '10 XP'))
    toggle('Progression', 'Show experience gains', false)
    emit('CHAT_MSG_COMBAT_XP_GAIN', '99 XP')
    assert(not includes(progressionHistory, '99 XP'))
    local voice, voiceHistory = chat('Transcription')
    emit('CHAT_MSG_VOICE_TEXT', 'not opted in', 'Voice')
    assert(not voice:IsVisible() and #voiceHistory.messages == 0)
    toggle('Transcription', 'Show voice transcripts (requires speech-to-text)', true)
    emit('CHAT_MSG_VOICE_TEXT', 'transcript', 'Voice')
    showFromShared('Transcription'); assert(includes(voiceHistory, 'transcript') and not config.scrollback.transcriptionSettings)
    speech = false; emit('CVAR_UPDATE'); assert(not voice:IsVisible() and #voiceHistory.messages == 0)

    emit('CHAT_MSG_WHISPER', 'Hello', 'Known-Realm')
    emit('CHAT_MSG_BN_WHISPER_INFORM', 'Hi', 'BNet Friend', nil,nil,nil,nil,nil,nil,nil,nil,nil,nil,42)
    local _, whisperHistory = chat('Known-Realm')
    local _, bnHistory = chat('BNet Friend')
    local timersBefore = idle
    emit('CHAT_MSG_AFK', 'away today', 'Known-Realm')
    emit('CHAT_MSG_DND', 'unrelated', 'Unknown-Realm')
    emit('CHAT_MSG_BN_WHISPER_PLAYER_OFFLINE', 'matched offline', 'BNet Friend', nil,nil,nil,nil,nil,nil,nil,nil,nil,nil,42)
    emit('CHAT_MSG_BN_WHISPER_PLAYER_OFFLINE', 'unattributed offline', '')
    assert(includes(whisperHistory, 'away today') and includes(bnHistory, 'matched offline'))
    assert(not includes(systemHistory, '[DND]') and includes(systemHistory, 'unattributed offline'))
    assert(not chat('Unknown-Realm') and idle == timersBefore)
    advance()
    sendCommand('/r ', 'Known-Realm', 'a real reply')
    assert(sent[#sent][2] == 'WHISPER' and sent[#sent][4] == 'Known-Realm')
    local whisperSaved = config.scrollback.whisperSettings.chats['Player-Chats/player:known-realm']
    assert(#whisperSaved == 1 and whisperSaved[1].text == 'Hello')

    do
        local _, tradeHistory = chat('Trade')
        local checks = {}
        for _, part in ipairs(filterLabels('Trade')) do
            if part.points.LEFT then checks[part:GetText()] = part.points.LEFT[1] end
        end
        for _, label in ipairs({'Show Trade', 'Show TradeLocal', 'Show Services'}) do
            assert(checks[label]:GetChecked(), label .. ' should default on')
        end
        assert(not chat('Services') and not chat('TradeLocal'), 'old pins must not duplicate the new feeds')
        local pinDropdown = child(settingsPanel('Pinned channels'), 'DropdownButton')
        pinDropdown:SetMenuOpen(true)
        local labels = menuLabels(menu)
        assert(not labels:find('Trade', 1, true) and not labels:find('Services', 1, true),
            'Trade feeds belong in Trade settings, not in the pins menu')
        pinDropdown:CloseMenu()

        local tradeFeeds = {
            { label = 'Show Trade', key = 'trade', zone = 2, slot = 11, name = 'Trade - City', text = 'trade goods' },
            { label = 'Show TradeLocal', key = 'tradeLocal', zone = 77, slot = 8, name = 'Localized Area Name', text = 'local goods' },
            { label = 'Show Services', key = 'services', zone = 42, slot = 12, name = 'Localized Services', text = 'service offer' },
        }
        local function feed(source, text)
            local display = source.slot .. '. ' .. source.name
            emit('CHAT_MSG_CHANNEL', text, 'Friend', nil, display, nil, nil, source.zone, source.slot, source.name)
        end
        for _, source in ipairs(tradeFeeds) do feed(source, source.text) end
        feed({slot = 8, zone = 0, name = 'Trade (Local) - Valley'}, 'local by name')
        feed({slot = 12, zone = 0, name = 'Unrelated'}, 'wrong channel in same slot')
        assert(includes(tradeHistory, 'local by name') and not includes(tradeHistory, 'wrong channel in same slot'))
        for _, source in ipairs(tradeFeeds) do
            assert(includes(tradeHistory, source.text))
            toggle('Trade', source.label, false)
            feed(source, 'blocked ' .. source.key)
            assert(config.tradeSettings[source.key] == false and not includes(tradeHistory, source.text))
            for _, other in ipairs(tradeFeeds) do
                if other ~= source then assert(includes(tradeHistory, other.text)) end
            end
            toggle('Trade', source.label, true)
            assert(includes(tradeHistory, source.text) and not includes(tradeHistory, 'blocked ' .. source.key))
        end
        advance()
        local saved = config.scrollback.tradeSettings.chats['Player-Chats/tradeChat']
        assert(#saved == 4 and saved[2].channelFilter == 'tradeLocal' and saved[3].channelFilter == 'services')
        toggle('Trade', 'Show channel join notices', true)
        emit('CHAT_MSG_CHANNEL_JOIN', '', 'Service One', nil, '12. Services', nil, nil, 42, 12, 'Services')
        assert(includes(tradeHistory, 'Service One joined Services'))
        toggle('Trade', 'Show Services', false)
        emit('CHAT_MSG_CHANNEL_JOIN', '', 'Service Two', nil, '12. Services', nil, nil, 42, 12, 'Services')
        assert(not includes(tradeHistory, 'Service Two joined Services'))
    end
    local function pin(label)
        local dropdown = child(settingsPanel('Pinned channels'), 'DropdownButton')
        dropdown:SetMenuOpen(true)
        local action = menuAction(label)
        dropdown:CloseMenu(); action()
    end
    pin('Pin Raid Friends'); pin('Pin Find Group - Valley'); pin('Pin My Community - Raids')
    assert(config.channelPins['name:raid friends'].enabled and config.channelPins['zone:26'].enabled)
    local pinned, pinHistory, pinButton = chat('Raid Friends')
    local _, zoneHistory = chat('Find Group - Valley')
    local _, communityHistory = chat('My Community - Raids')
    emit('CHAT_MSG_CHANNEL', 'custom', 'Friend', nil, '4. Raid Friends', nil,nil,0,4,'Raid Friends')
    emit('CHAT_MSG_CHANNEL', 'group recruitment', 'Friend', nil, '6. Find Group - Valley', nil,nil,26,6,'Find Group')
    emit('CHAT_MSG_COMMUNITIES_CHANNEL', 'community line', 'Friend', nil, '9. Community:43:99', nil,nil,0,9,'Community:43:99')
    assert(includes(pinHistory, 'custom') and includes(zoneHistory, 'group recruitment') and includes(communityHistory, 'community line'))
    emit('CHAT_MSG_CHANNEL_JOIN', '', 'Another', nil, '4. Raid Friends', nil,nil,0,4,'Raid Friends')
    assert(not includes(pinHistory, 'Another joined'))
    toggle('Raid Friends', 'Show channel join notices', true)
    emit('CHAT_MSG_CHANNEL_JOIN', '', 'Another', nil, '4. Raid Friends', nil,nil,0,4,'Raid Friends')
    assert(includes(pinHistory, 'Another joined'))
    emit('CHAT_MSG_CHANNEL_LIST', 'unrequested roster', '', nil, '4. Raid Friends', nil,nil,0,4,'Raid Friends')
    assert(not includes(pinHistory, 'unrequested roster'))
    showFromShared('Raid Friends')
    contextAction(pinButton, 'List members'); assert(requested == 4)
    emit('CHAT_MSG_CHANNEL_LIST', 'requested roster', '', nil, '4. Raid Friends', nil,nil,0,4,'Raid Friends')
    assert(includes(pinHistory, 'requested roster'))
    emit('CHAT_MSG_FILTERED', 'do not echo this', '', nil, '4. Raid Friends', nil,nil,0,4,'Raid Friends')
    assert(includes(pinHistory, 'blocked by a filter') and not includes(pinHistory, 'do not echo'))
    joined[4] = 7 -- The former /4 can now refer to an entirely different joined channel.
    emit('CHANNEL_UI_UPDATE')
    emit('CHAT_MSG_CHANNEL', 'wrong slot', 'Another', nil, '4. Raid Friends', nil,nil,0,4,'Raid Friends')
    emit('CHAT_MSG_CHANNEL', 'new slot', 'Another', nil, '7. Raid Friends', nil,nil,0,7,'Raid Friends')
    assert(not includes(pinHistory, 'wrong slot') and includes(pinHistory, 'new slot'))
    local pinnedInput = child(pinned.parent, 'EditBox')
    for _, f in ipairs(frames) do if f.name == 'StackChatOpenChatButton' then f:fire('OnClick', 'LeftButton') end end
    for _ = 1, 24 do
        if pinnedInput:HasFocus() then break end
        for _, f in ipairs(frames) do
            if f.kind == 'EditBox' and f:HasFocus() then f:fire('OnTabPressed'); break end
        end
    end
    assert(pinnedInput:HasFocus())
    pinnedInput:SetText('reply to current slot'); pinnedInput:fire('OnEnterPressed')
    assert(sent[#sent][2] == 'CHANNEL' and sent[#sent][4] == 7)
    contextAction(pinButton, 'List members'); assert(requested == 7)
    pin('Unpin Raid Friends'); assert(not pinned:IsVisible())
    initialize(config)
    assert(not chat('Raid Friends') and chat('My Community - Raids') and chat('Find Group - Valley'))
    local tradeToast
    for _, f in ipairs(frames) do
        if f.scripts.OnUpdate and f.hyperlinks then tradeToast = f end
    end
    emit('CHAT_MSG_CHANNEL', 'blocked toast', 'Friend', nil, '12. Services', nil, nil, 42, 12, 'Services')
    assert(not tradeToast:IsShown(), 'a disabled feed must not generate a Shared notification')
    emit('CHAT_MSG_CHANNEL', 'local toast', 'Friend', nil, '8. TradeLocal', nil, nil, 77, 8, 'TradeLocal')
    assert(tradeToast:IsShown() and tradeToast.parts[2]:GetText() == 'Trade'
        and tradeToast.parts[1]:GetText():find('local toast', 1, true), 'TradeLocal should notify through the Trade window')
    showFromShared('Trade')
    local _, restoredTrade = chat('Trade')
    assert(includes(restoredTrade, 'trade goods') and includes(restoredTrade, 'local goods') and not includes(restoredTrade, 'service offer'))
    toggle('Trade', 'Show Services', true)
    assert(includes(restoredTrade, 'service offer'), 'saved entries must keep their feed identity across reloads')
    assert(not chat('HardcoreDeaths'))

    do
        local defense, defenseHistory, defenseButton = chat('Defense')
        assert(defense and not defense:IsVisible() and not chat('LocalDefense'), 'Defense should not duplicate an old pin')
        assert(checkbox('Defense', 'Show LocalDefense'):GetChecked())
        for _, part in ipairs(filterLabels('Defense')) do
            assert(not part:GetText():find('WorldDefense', 1, true), 'do not expose future channels in Defense settings')
        end
        local defenseIndex = #joined + 1
        joined[defenseIndex], joined[defenseIndex + 1], joined[defenseIndex + 2] = defenseSlot, 'Localized Defense - Valley', false
        joined[defenseIndex + 3], joined[defenseIndex + 4], joined[defenseIndex + 5] = worldSlot, 'WorldDefense', false
        emit('CHANNEL_UI_UPDATE')
        local function defenseLine(text, zone, slot, name)
            emit('CHAT_MSG_CHANNEL', text, 'Guard', nil, slot .. '. ' .. name, nil, nil, zone, slot, name)
        end
        defenseLine('local warning', 22, defenseSlot, 'Localized Defense')
        defenseLine('other feed at same slot', 0, defenseSlot, 'LocalDefense')
        defenseLine('world warning', 23, worldSlot, 'WorldDefense')
        assert(includes(defenseHistory, 'local warning') and not includes(defenseHistory, 'other feed')
            and not includes(defenseHistory, 'world warning'))
        toggle('Defense', 'Show LocalDefense', false)
        defenseLine('filtered warning', 22, defenseSlot, 'Localized Defense')
        assert(not includes(defenseHistory, 'local warning'))
        toggle('Defense', 'Show LocalDefense', true)
        assert(includes(defenseHistory, 'local warning') and not includes(defenseHistory, 'filtered warning'))

        local pinDropdown = child(settingsPanel('Pinned channels'), 'DropdownButton')
        pinDropdown:SetMenuOpen(true)
        local labels = menuLabels(menu)
        assert(not labels:find('LocalDefense', 1, true) and not labels:find('Localized Defense', 1, true))
        assert(labels:find('Pin WorldDefense', 1, true), 'WorldDefense is still handled like any other optional joined channel')
        pinDropdown:CloseMenu()

        showFromShared('Defense')
        defenseSlot = 17
        joined[defenseIndex] = defenseSlot
        emit('CHANNEL_UI_UPDATE')
        contextAction(defenseButton, 'List members'); assert(requested == defenseSlot)
        emit('CHAT_MSG_CHANNEL_LIST', 'defense roster', '', nil, '17. LocalDefense', nil, nil, 22, defenseSlot, 'LocalDefense')
        assert(includes(defenseHistory, 'defense roster'))
        local defenseInput = child(defense.parent, 'EditBox')
        for _, f in ipairs(frames) do if f.name == 'StackChatOpenChatButton' then f:fire('OnClick', 'LeftButton') end end
        for _ = 1, 24 do
            if defenseInput:HasFocus() then break end
            for _, f in ipairs(frames) do
                if f.kind == 'EditBox' and f:HasFocus() then f:fire('OnTabPressed'); break end
            end
        end
        assert(defenseInput:HasFocus())
        defenseInput:SetText('defend here'); defenseInput:fire('OnEnterPressed')
        assert(sent[#sent][2] == 'CHANNEL' and sent[#sent][4] == defenseSlot)
        for index = defenseIndex, defenseIndex + 5 do joined[index] = nil end
        emit('CHANNEL_UI_UPDATE')
        assert(not defense:IsVisible() and not defenseButton:IsVisible(), 'Defense is unavailable after leaving LocalDefense')
    end

    local systemFilterList = child(settingsPanel('System Messages'), 'ScrollFrame')
    systemFilterList:SetSize(420, 210)
    assert(systemFilterList.scrollChild:GetWidth() == 420 and systemFilterList.scrollChild:GetHeight() > 210,
        'oversized filter lists need a scroll child sized to the available width')

    -- Each direct feed must independently stop new lines and filter or restore its existing history.
    homeRaid, instanceGroup, inBG = true, true, true
    emit('GROUP_ROSTER_UPDATE'); emit('ZONE_CHANGED_NEW_AREA')
    local function checkFeed(title, label, event, ...)
        local _, history = chat(title)
        local line, blocked = 'sample ' .. event, 'blocked ' .. event
        toggle(title, label, true)
        emit(event, line, ...)
        assert(includes(history, line), title .. ' did not route ' .. event)
        toggle(title, label, false)
        emit(event, blocked, ...)
        assert(not includes(history, line), label .. ' did not filter existing history')
        toggle(title, label, true)
        assert(includes(history, line) and not includes(history, blocked), label .. ' did not independently filter new lines')
    end
    local mixed = {
        Local = { {'Show Say', 'SAY'}, {'Show Yell', 'YELL'}, {'Show custom emotes', 'EMOTE'}, {'Show built-in text emotes', 'TEXT_EMOTE'},
            {'Show NPC speech', 'MONSTER_SAY'}, {'Show NPC yells', 'MONSTER_YELL'}, {'Show NPC emotes', 'MONSTER_EMOTE'},
            {'Show NPC whispers', 'MONSTER_WHISPER'}, {'Show NPC party dialogue', 'MONSTER_PARTY'} },
        Guild = { {'Show guild chat', 'GUILD'}, {'Show linked Discord messages', 'GUILD_DISCORD'},
            {'Show guild achievements', 'GUILD_ACHIEVEMENT'}, {'Show guild loot announcements', 'GUILD_ITEM_LOOTED'} },
        Party = { {'Show party chat', 'PARTY'}, {'Show party leader messages', 'PARTY_LEADER'} },
        Raid = { {'Show raid chat', 'RAID'}, {'Show raid leader messages', 'RAID_LEADER'}, {'Show raid warnings', 'RAID_WARNING'} },
        Instance = { {'Show instance chat', 'INSTANCE_CHAT'}, {'Show instance leader messages', 'INSTANCE_CHAT_LEADER'} },
        Loot = { {'Show item loot', 'LOOT'}, {'Show money', 'MONEY'}, {'Show currency', 'CURRENCY'} },
        ['System Messages'] = { {'Show system messages', 'SYSTEM'}, {'Show Battle.net system messages', 'BN'},
            {'Show Battle.net social alerts', 'BN_INLINE_TOAST_ALERT'}, {'Show Battle.net broadcasts', 'BN_INLINE_TOAST_BROADCAST'},
            {'Show your Battle.net broadcast confirmations', 'BN_INLINE_TOAST_BROADCAST_INFORM'},
            {'Show Battle.net conversation notices', 'BN_INLINE_TOAST_CONVERSATION'} },
        Encounter = { {'Show boss emotes', 'RAID_BOSS_EMOTE'}, {'Show boss whispers', 'RAID_BOSS_WHISPER'} },
        ['Battleground Updates'] = { {'Show neutral updates', 'BG_SYSTEM_NEUTRAL'}, {'Show Alliance updates', 'BG_SYSTEM_ALLIANCE'},
            {'Show Horde updates', 'BG_SYSTEM_HORDE'} },
        Progression = { {'Show achievements', 'ACHIEVEMENT'}, {'Show collected appearances', 'COLLECTED_APPEARANCE'},
            {'Show skill changes', 'SKILL'}, {'Show profession messages', 'TRADESKILLS'}, {'Show experience gains', 'COMBAT_XP_GAIN'},
            {'Show honor gains', 'COMBAT_HONOR_GAIN'}, {'Show reputation changes', 'COMBAT_FACTION_CHANGE'} },
    }
    for title, feeds in pairs(mixed) do
        for _, feed in ipairs(feeds) do checkFeed(title, feed[1], 'CHAT_MSG_' .. feed[2], 'Tester') end
    end
    checkFeed('Guild', 'Show guild message of the day', 'GUILD_MOTD')
    checkFeed('General', 'Show General', 'CHAT_MSG_CHANNEL', 'Tester', nil, '1. General', nil, nil, 1, 1, 'General')
    checkFeed('Find Group - Valley', 'Show channel messages', 'CHAT_MSG_CHANNEL', 'Tester', nil, '6. Find Group', nil, nil, 26, 6, 'Find Group')

    local _, groupHistory = chat('Find Group - Valley')
    local _, systemHistory = chat('System Messages')
    toggle('Find Group - Valley', 'Show channel leave notices', true)
    emit('CHAT_MSG_CHANNEL_JOIN', '', 'Join Tester', nil, '6. Find Group', nil, nil, 26, 6, 'Find Group')
    emit('CHAT_MSG_CHANNEL_LEAVE', '', 'Leave Tester', nil, '6. Find Group', nil, nil, 26, 6, 'Find Group')
    assert(not includes(groupHistory, 'Join Tester joined') and includes(groupHistory, 'Leave Tester left'))
    toggle('Find Group - Valley', 'Show blocked-message notices', false)
    emit('CHAT_MSG_FILTERED', 'sensitive content', '', nil, '6. Find Group', nil, nil, 26, 6, 'Find Group')
    assert(not includes(groupHistory, 'blocked by a filter') and not includes(systemHistory, 'blocked by a filter'),
        'disabled notices for a known chat must not fall through to System Messages')
    emit('CHAT_MSG_FILTERED', 'unattributed content', '')
    assert(includes(systemHistory, 'blocked by a filter'))
    toggle('System Messages', 'Show blocked-message notices', false)
    assert(not includes(systemHistory, 'blocked by a filter'))

    local characterLabel = 'Show incoming character whispers'
    toggle('Whispers', characterLabel, false)
    emit('CHAT_MSG_WHISPER', 'filtered incoming', 'Filtered-Realm')
    assert(not chat('Filtered-Realm'), 'a disabled whisper must not open a conversation')
    emit('CHAT_MSG_WHISPER_INFORM', 'shown outgoing', 'Filtered-Realm')
    local _, filteredHistory = chat('Filtered-Realm')
    assert(includes(filteredHistory, 'shown outgoing'))
    toggle('Whispers', 'Show away replies', false)
    emit('CHAT_MSG_AFK', 'filtered away', 'Filtered-Realm')
    emit('CHAT_MSG_DND', 'shown busy', 'Filtered-Realm')
    assert(not includes(filteredHistory, 'filtered away') and includes(filteredHistory, 'shown busy'))
    toggle('Whispers', 'Show outgoing character whispers', false)
    assert(not includes(filteredHistory, 'shown outgoing') and includes(filteredHistory, 'shown busy'))

    local legacy = { global = { hideStockChat = false, separateWhispers = false }, settings = { npcDialogue = false, npcSay = true },
        progressionSettings = { professions = false }, generalSettings = { channelNotices = true, channelLeaves = false },
        systemSettings = { battleNetBroadcasts = true } }
    initialize(legacy)
    assert(checkbox('Local', 'Show NPC speech'):GetChecked() and not checkbox('Local', 'Show NPC yells'):GetChecked())
    assert(not checkbox('Progression', 'Show skill changes'):GetChecked() and not checkbox('Progression', 'Show profession messages'):GetChecked())
    assert(checkbox('System Messages', 'Show your Battle.net broadcast confirmations'):GetChecked())
    assert(checkbox('General', 'Show channel join notices'):GetChecked() and not checkbox('General', 'Show channel leave notices'):GetChecked())
    checkFeed('Whispers', characterLabel, 'CHAT_MSG_WHISPER', 'Tester-Realm')
    checkFeed('Whispers', 'Show outgoing character whispers', 'CHAT_MSG_WHISPER_INFORM', 'Tester-Realm')
    checkFeed('Whispers', 'Show incoming Battle.net whispers', 'CHAT_MSG_BN_WHISPER', 'Friend', nil,nil,nil,nil,nil,nil,nil,nil,nil,nil,42)
    checkFeed('Whispers', 'Show outgoing Battle.net whispers', 'CHAT_MSG_BN_WHISPER_INFORM', 'Friend', nil,nil,nil,nil,nil,nil,nil,nil,nil,nil,42)
    IsInGroup, IsInRaid, IsInInstance, C_GuildInfo = oldGroup, oldRaid, oldInstance, oldGuild
    C_VoiceChat, GetCVarBool, C_Club, UnitGUID, C_Timer, C_BattleNet = oldVoice, oldCvar, oldClub, oldGuid, oldTimer, oldBN
    GetChannelList, C_ChatInfo.GetChannelInfoFromIdentifier, ListChannelByName, ChatFrameUtil = oldJoined, oldChannelInfo, oldList, oldUtil
    C_ChatInfo.GetChannelShortcutForChannelID = oldShortcut
    LE_PARTY_CATEGORY_INSTANCE = nil
end

print('PASS: chat and scrollback behavior, per-type filters, quiet notices, hidden feeds, and channel pins')
