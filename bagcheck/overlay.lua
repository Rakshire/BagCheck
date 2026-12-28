-- Clickable list window: a draggable title, a row of tabs, an optional filter line and a
-- scrolling body.

local texts = require('texts')

local overlay = {}

local TITLE = ' BagCheck '
local CLOSE = ' x '
local HINT = 'Left-click an item: price. Right-click: FFXIAH page.'

local MOVE, LEFT_DOWN, LEFT_UP, RIGHT_DOWN, RIGHT_UP, WHEEL = 0, 1, 2, 4, 5, 10

local function label(settings, text)
    local object = texts.new(text, {
        pos = {x = 0, y = 0},
        bg = {alpha = settings.background, red = 10, green = 15, blue = 30},
        text = {font = settings.font, size = settings.size},
        flags = {draggable = false},
    })
    return object
end

-- on: {tab = fn(name), filter = fn(), row = fn(row), row_alt = fn(row), moved = fn()}
function overlay.new(settings, tabs, on)
    local self = {rows = {}, offset = 0, tab = tabs[1], visible = false, hint = HINT}
    local title, close, body = label(settings, TITLE), label(settings, CLOSE), label(settings, '')
    local filter = label(settings, '')
    local buttons = {}
    for index, name in ipairs(tabs) do
        buttons[index] = {name = name, text = label(settings, '')}
    end

    local lines = 1
    local pressed, drag

    local function place()
        local x, y, pitch = settings.x, settings.y, settings.size * 2
        title:pos(x, y)
        close:pos(x + settings.size * 9, y)
        for index, button in ipairs(buttons) do
            button.text:pos(x + (index - 1) * settings.size * 7, y + pitch)
        end
        filter:pos(x, y + pitch * 2)
        body:pos(x, y + pitch * (self.filter and 3 or 2))
    end

    local function draw()
        for _, button in ipairs(buttons) do
            local color = button.name == self.tab and '\\cs(255,220,120)' or '\\cs(170,170,170)'
            button.text:text(color .. ' ' .. button.name .. ' \\cr')
        end

        filter:text(self.filter and '\\cs(120,190,255) ' .. self.filter .. ' \\cr' or '')
        filter:visible(self.visible and self.filter ~= nil)

        local last = math.min(self.offset + settings.rows, #self.rows)
        local out = {}
        for index = self.offset + 1, last do
            out[#out + 1] = ' ' .. self.rows[index].text .. ' '
        end
        if #self.rows == 0 then
            out[1] = ' Nothing found. '
        elseif #self.rows > settings.rows then
            out[#out + 1] = ('\\cs(140,140,140) %d-%d of %d, scroll for more \\cr'):format(self.offset + 1, last, #self.rows)
        end
        if #self.rows > 0 then
            out[#out + 1] = '\\cs(140,140,140) ' .. self.hint .. ' \\cr'
        end
        lines = #out
        body:text(table.concat(out, '\n'))
    end

    local function each(method)
        title[method](title)
        close[method](close)
        body[method](body)
        for _, button in ipairs(buttons) do
            button.text[method](button.text)
        end
    end

    local function row_at(y)
        local _, top = body:pos()
        local _, height = body:extents()
        if height <= 0 then
            return nil
        end
        local line = math.floor((y - top) / (height / lines)) + 1
        return line <= settings.rows and self.rows[self.offset + line] or nil
    end

    local function target(x, y)
        if close:hover(x, y) then
            return {kind = 'close'}
        elseif title:hover(x, y) then
            return {kind = 'title'}
        elseif self.filter and filter:hover(x, y) then
            return {kind = 'filter'}
        elseif body:hover(x, y) then
            return {kind = 'row', value = row_at(y)}
        end
        for _, button in ipairs(buttons) do
            if button.text:hover(x, y) then
                return {kind = 'tab', value = button.name}
            end
        end
    end

    -- options: {keep_position =, filter = text of the filter line, hint = text below the rows}
    function self.set_rows(rows, options)
        local keep_position = options.keep_position
        self.rows, self.filter, self.hint = rows, options.filter, options.hint or HINT
        place()
        self.offset = keep_position and math.min(self.offset, math.max(#rows - settings.rows, 0)) or 0
        draw()
    end

    function self.show()
        self.visible = true
        place()
        draw()
        each('show')
    end

    function self.hide()
        self.visible = false
        pressed, drag = nil, nil
        each('hide')
        filter:hide()
    end

    -- Returns true when the event belongs to the window and the game must not see it.
    function self.mouse(kind, x, y, delta)
        if not self.visible then
            return false
        end

        if kind == MOVE then
            if drag then
                settings.x, settings.y = x - drag.x, y - drag.y
                place()
                return true
            end
        elseif kind == WHEEL then
            if body:hover(x, y) then
                local limit = math.max(#self.rows - settings.rows, 0)
                self.offset = math.max(0, math.min(limit, self.offset + (delta > 0 and -3 or 3)))
                draw()
                return true
            end
        elseif kind == LEFT_DOWN or kind == RIGHT_DOWN then
            pressed = target(x, y)
            if pressed and pressed.kind == 'title' and kind == LEFT_DOWN then
                drag = {x = x - settings.x, y = y - settings.y}
            end
            return pressed ~= nil
        elseif (kind == LEFT_UP or kind == RIGHT_UP) and pressed then
            local start, released = pressed, target(x, y)
            pressed = nil
            if drag then
                drag = nil
                on.moved()
            elseif released and released.kind == start.kind and released.value == start.value then
                if start.kind == 'row' and start.value then
                    on[kind == LEFT_UP and 'row' or 'row_alt'](start.value)
                elseif start.kind == 'tab' and kind == LEFT_UP then
                    self.tab = start.value
                    on.tab(start.value)
                elseif start.kind == 'filter' and kind == LEFT_UP then
                    on.filter()
                elseif start.kind == 'close' and kind == LEFT_UP then
                    self.hide()
                end
            end
            return true
        end
        return false
    end

    return self
end

return overlay
