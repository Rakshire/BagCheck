-- Loads the addon against Windower's real libs and resources with a fake windower API.
-- Run through tests/run.sh, which copies the libs to a scratch directory first.

local root = assert(os.getenv('SCRATCH'))
local h = {chat = {}, handlers = {}, texts = {}, urls = {}, now = 0, errors = {}}

package.path = table.concat({root .. '/addons/bagcheck/?.lua', root .. '/addons/libs/?.lua', package.path}, ';')
_addon = {}
package.preload.pack = function() return true end -- built into Windower
lua_error = error

local function flags_off() end
local text_api = setmetatable({
    create = function(name) h.texts[name] = {x = 0, y = 0, text = '', visible = false} end,
    delete = function(name) h.texts[name] = nil end,
    set_text = function(name, text) h.texts[name].text = text end,
    set_location = function(name, x, y) h.texts[name].x, h.texts[name].y = x, y end,
    get_location = function(name) return h.texts[name].x, h.texts[name].y end,
    set_visibility = function(name, visible) h.texts[name].visible = visible end,
    get_extents = function(name)
        local width, lines = 0, 0
        for line in (h.plain(h.texts[name].text) .. '\n'):gmatch('(.-)\n') do
            width, lines = math.max(width, #line * 6), lines + 1
        end
        return width, lines * 16
    end,
}, {__index = function() return flags_off end})

function h.plain(text)
    return (text:gsub('\\cs%b()', ''):gsub('\\cr', ''))
end

local items = {}
windower = {
    addon_path = root .. '/addons/bagcheck/',
    windower_path = root .. '/',
    text = text_api,
    register_event = function(...)
        local arguments = {...}
        local fn = table.remove(arguments)
        for _, name in ipairs(arguments) do
            h.handlers[name] = h.handlers[name] or {}
            table.insert(h.handlers[name], fn)
        end
        return 1
    end,
    add_to_chat = function(_, line) h.chat[#h.chat + 1] = (line:gsub('[\30\31\127].', '')) end,
    to_shift_jis = function(text) return text end,
    from_shift_jis = function(text) return text end,
    convert_auto_trans = function(text) return text end,
    get_windower_settings = function() return {ui_x_res = 1920, ui_y_res = 1080, x_res = 1920, y_res = 1080} end,
    file_exists = function(path) local f = io.open(path, 'r') if f then f:close() end return f ~= nil end,
    dir_exists = function(path) return os.execute('test -d "' .. path .. '"') == 0 end,
    create_dir = function(path) os.execute('mkdir -p "' .. path .. '"') return true end,
    get_dir = function(path)
        local out, pipe = {}, io.popen('ls "' .. path .. '"')
        for line in pipe:lines() do out[#out + 1] = line end
        pipe:close()
        return out
    end,
    open_url = function(url) h.urls[#h.urls + 1] = url end,
    ffxi = {
        get_info = function() return {logged_in = true, server = 31, language = 'English'} end,
        get_player = function() return {name = 'Tester', id = 1} end,
        get_items = function() return items end,
        get_mob_by_index = function() end,
    },
}
windower.raw_register_event = windower.register_event

local scheduled = {}
coroutine.sleep = function(seconds) coroutine.yield(seconds) end
coroutine.schedule = function(fn) scheduled[#scheduled + 1] = coroutine.create(fn) end

function h.run_scheduled()
    local polls = 0
    while #scheduled > 0 do
        local thread = table.remove(scheduled, 1)
        while coroutine.status(thread) ~= 'dead' do
            local ok, delay = coroutine.resume(thread)
            assert(ok, delay)
            if delay then
                polls = polls + 1
                os.execute('sleep ' .. delay)
            end
        end
    end
    return polls
end

-- stacks: {bag = {{id, count, extdata}, ...}}
function h.set_items(stacks)
    items = {}
    for _, bag in ipairs({'inventory', 'safe', 'storage', 'temporary', 'locker', 'satchel', 'sack', 'case', 'wardrobe', 'safe2',
        'wardrobe2', 'wardrobe3', 'wardrobe4', 'wardrobe5', 'wardrobe6', 'wardrobe7', 'wardrobe8', 'recycle'}) do
        items[bag] = {max = 80, enabled = true}
        for slot = 1, 80 do
            local stack = (stacks[bag] or {})[slot]
            items[bag][slot] = {id = stack and stack[1] or 0, count = stack and stack[2] or 0, slot = slot, status = 0,
                extdata = stack and stack[3] or ('\0'):rep(24)}
        end
    end
end

function h.fire(event, ...)
    local result
    for _, fn in ipairs(h.handlers[event] or {}) do
        result = fn(...) or result
    end
    return result
end

function h.command(...)
    h.chat = {}
    h.fire('addon command', ...)
    return table.concat(h.chat, '\n')
end

function h.find_text(pattern)
    for _, text in pairs(h.texts) do
        for line in (text.visible and h.plain(text.text) .. '\n' or ''):gmatch('(.-)\n') do
            if line:find(pattern) then
                return text
            end
        end
    end
end

-- Clicks the line of a visible text object that matches the pattern.
function h.click(pattern, right)
    local text = assert(h.find_text(pattern), 'nothing on screen matches ' .. pattern)
    local line = 0
    for content in (h.plain(text.text) .. '\n'):gmatch('(.-)\n') do
        if content:find(pattern) then break end
        line = line + 1
    end
    local x, y = text.x + 3, text.y + line * 16 + 8
    h.chat = {}
    assert(h.fire('mouse', right and 4 or 1, x, y, 0, false) == true, 'press was not blocked')
    assert(h.fire('mouse', right and 5 or 2, x, y, 0, false) == true, 'release was not blocked')
    return table.concat(h.chat, '\n')
end

dofile(root .. '/addons/bagcheck/bagcheck.lua')
return h
