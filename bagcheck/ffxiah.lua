-- Client for the FFXIAH v1 API (https://api.ffxiah.com). Sockets are non-blocking so
-- the game keeps rendering; call from a coroutine and pass its sleep function.

local socket = require('socket')
local ssl = require('ssl')

local ffxiah = {}

local HOST = 'api.ffxiah.com'
local TIMEOUT = 15
local POLL = 0.05
local SUBJECT_ALT_NAME = '2.5.29.17'

local context

local retryable = {timeout = true, wantread = true, wantwrite = true}

local function tls_context(cafile)
    if not context then
        local created, err = ssl.newcontext({
            mode = 'client',
            protocol = 'any',
            options = {'all', 'no_sslv2', 'no_sslv3', 'no_tlsv1'},
            verify = 'peer',
            cafile = cafile,
        })
        if not created then
            return nil, err
        end
        context = created
    end
    return context
end

-- LuaSec checks the certificate chain but not the host name.
local function certificate_matches(connection)
    local certificate = connection:getpeercertificate()
    local names = certificate and (certificate:extensions()[SUBJECT_ALT_NAME] or {}).dNSName or {}
    for _, name in ipairs(names) do
        if name == HOST or name == HOST:gsub('^[^.]+', '*', 1) then
            return true
        end
    end
    return false
end

local function dechunk(body)
    local parts, position = {}, 1
    while true do
        local _, last, size = body:find('^(%x+)[^\r\n]*\r\n', position)
        size = size and tonumber(size, 16)
        if not size or size == 0 then
            return table.concat(parts)
        end
        parts[#parts + 1] = body:sub(last + 1, last + size)
        position = last + size + 3
    end
end

local function exchange(connection, request, sleep, deadline)
    local function wait(err)
        if not retryable[err] then
            return err or 'connection failed'
        elseif socket.gettime() > deadline then
            return 'timed out'
        end
        sleep(POLL)
    end

    while true do
        local done, err = connection:dohandshake()
        if done then
            break
        end
        local failure = wait(err)
        if failure then
            return nil, failure
        end
    end

    if not certificate_matches(connection) then
        return nil, 'certificate does not match ' .. HOST
    end

    local sent = 0
    while sent < #request do
        local last, err, partial = connection:send(request, sent + 1)
        sent = last or partial or sent
        if not last then
            local failure = wait(err)
            if failure then
                return nil, failure
            end
        end
    end

    local parts = {}
    while true do
        local data, err, partial = connection:receive(4096)
        parts[#parts + 1] = data or partial
        if err == 'closed' then
            return table.concat(parts)
        elseif not data then
            local failure = wait(err)
            if failure then
                return nil, failure
            end
        end
    end
end

-- Returns status, body or nil, error.
function ffxiah.get(path, key, cafile, sleep)
    local tls, err = tls_context(cafile)
    if not tls then
        return nil, err
    end

    local deadline = socket.gettime() + TIMEOUT
    local connection = socket.tcp()
    connection:settimeout(0)

    local connected, connect_err = connection:connect(HOST, 443)
    if not connected and connect_err ~= 'timeout' then
        connection:close()
        return nil, connect_err
    end
    while not connected do
        local _, writable = socket.select(nil, {connection}, 0)
        connected = writable[1] ~= nil
        if not connected then
            if socket.gettime() > deadline then
                connection:close()
                return nil, 'timed out'
            end
            sleep(POLL)
        end
    end

    local secure, wrap_err = ssl.wrap(connection, tls)
    if not secure then
        connection:close()
        return nil, wrap_err
    end
    secure:sni(HOST)
    secure:settimeout(0)

    local response, failure = exchange(secure, table.concat({
        'GET ' .. path .. ' HTTP/1.1',
        'Host: ' .. HOST,
        'Authorization: Bearer ' .. key,
        'Accept: application/json',
        'User-Agent: BagCheck (Windower addon)',
        'Connection: close',
        '', '',
    }, '\r\n'), sleep, deadline)
    secure:close()
    if not response then
        return nil, failure
    end

    local head, body = response:match('^(.-\r\n)\r\n(.*)$')
    local status = head and tonumber(head:match('^HTTP/%d%.%d (%d+)'))
    if not status then
        return nil, 'unreadable response'
    end
    if head:lower():find('\r\ntransfer%-encoding:%s*chunked') then
        body = dechunk(body)
    end
    return status, body
end

local function summary(block)
    if not block then
        return nil
    end
    local price = {}
    for _, field in ipairs({'median', 'min', 'max', 'sales_per_day', 'stock'}) do
        price[field] = tonumber(block:match('"' .. field .. '"%s*:%s*(-?[%d.]+)'))
    end
    return price
end

-- FFXIAH times are UTC. Both sides of the subtraction go through os.time the same way,
-- so the local time zone cancels out.
local function utc_now()
    return os.time(os.date('!*t'))
end

local function parse_time(text)
    local year, month, day, hour, min, sec = text:match('^(%d+)-(%d+)-(%d+)T(%d+):(%d+):(%d+)')
    return year and os.time({year = year, month = month, day = day, hour = hour, min = min, sec = sec, isdst = false})
end

-- Adds the newest sale to a price block. The median still stands if this request fails.
local function add_last_sale(price, id, server, stack, key, cafile, sleep)
    local path = ('/v1/items/%d/sales?server=%s&limit=1%s'):format(id, server, stack and '&stack=1' or '')
    local status, body = ffxiah.get(path, key, cafile, sleep)
    local sale = status == 200 and body:match('"sales"%s*:%s*%[%s*(%b{})')
    if sale then
        price.last = tonumber(sale:match('"price"%s*:%s*(%d+)'))
        price.last_time = parse_time(sale:match('"sold_at"%s*:%s*"([^"]*)"') or '')
    end
end

-- Seconds since the last sale, or nil if unknown.
function ffxiah.last_sale_age(price)
    return price.last_time and math.max(utc_now() - price.last_time, 0)
end

-- Returns {single=, stack=} (stack is nil for unstackable items) or nil, error.
function ffxiah.price(id, server, key, cafile, sleep)
    local status, body = ffxiah.get(('/v1/items/%d?server=%s'):format(id, server), key, cafile, sleep)
    if not status then
        return nil, body
    elseif status == 401 then
        return nil, 'FFXIAH rejected the API key'
    elseif status == 429 then
        return nil, 'FFXIAH rate limit reached, try again shortly'
    elseif status ~= 200 then
        return nil, body:match('"message"%s*:%s*"([^"]*)"') or 'HTTP ' .. status
    end

    local single = summary(body:match('"single"%s*:%s*(%b{})'))
    if not single then
        return nil, 'unexpected response from FFXIAH'
    end
    local stack = summary(body:match('"stack"%s*:%s*(%b{})'))
    if single.median then
        add_last_sale(single, id, server, false, key, cafile, sleep)
    end
    if stack and stack.median then
        add_last_sale(stack, id, server, true, key, cafile, sleep)
    end
    return {single = single, stack = stack}
end

return ffxiah
