_addon.name = 'BagCheck'
_addon.author = 'Rakshire'
_addon.version = '1.2.0'
_addon.commands = {'bagcheck', 'bc'}

require('luau')
local extdata = require('extdata')
local slip_lib = require('slips')

local scan = require('scan')
local deposits = require('deposits')
local ffxiah = require('ffxiah')
local overlay = require('overlay')

local settings = config.load({
    cache_minutes = 30,
    window = {x = 300, y = 200, rows = 18, size = 10, font = 'Arial', background = 200},
})

local TABS = {'Dupes', 'Deposit', 'Slips', 'AH'}
local BAG_ORDER = {0, 5, 6, 7, 1, 9, 2, 4, 8, 10, 11, 12, 13, 14, 15, 16}
local LINE_LENGTH = 110
local RELIC_PLUS_2_SLIP = 13

local key_path = windower.addon_path .. 'data/ffxiah_key.txt'
local ca_path = windower.addon_path .. 'cacert.pem'

local bags = {}
for _, id in ipairs(BAG_ORDER) do
    if res.bags[id] then
        bags[#bags + 1] = {api = res.bags[id].api, name = res.bags[id].en}
    end
end

local prices, pending, queue = {}, {}, {}
local fetching = false
local ah_filter = ''
local ah_bag -- nil shows every bag
local choosing_bag = false
local window, refresh

local function commas(number)
    local text = tostring(math.floor(number + 0.5))
    repeat
        local count
        text, count = text:gsub('^(-?%d+)(%d%d%d)', '%1,%2')
    until count == 0
    return text
end

local function entries()
    local items = windower.ffxi.get_info().logged_in and windower.ffxi.get_items()
    if not items then
        warning('Your inventory has not loaded yet.')
        return nil
    end
    return scan.collect(items, bags)
end

local function auctionable(id)
    local item = res.items[id]
    return item ~= nil and not item.flags:contains('No Auction')
end

local function locations(group)
    local out = {}
    for _, bag in ipairs(group.bags) do
        out[#out + 1] = #group.bags > 1 and bag.name .. ' x' .. bag.count or bag.name
    end
    return table.concat(out, ', ')
end

-- Prints a heading and its parts, wrapped so the chat log does not cut them off.
local function say(heading, parts)
    local line = heading
    for index, part in ipairs(parts) do
        local piece = part .. (index < #parts and ', ' or '')
        if #line + #piece > LINE_LENGTH and line ~= '' then
            log(line)
            line = '   '
        end
        line = line .. piece
    end
    log(line)
end

local function stored_on_slips()
    local stored = {}
    for slip_id, ids in pairs(slip_lib.get_player_items()) do
        stored[slip_id] = {}
        for id in ids:it() do
            stored[slip_id][id] = true
        end
    end
    return stored
end

local function find_slips(found, include_wardrobes)
    return scan.slips(found, res.items, res.slips, stored_on_slips(), include_wardrobes)
end

local function trial_items(found)
    local ids = {}
    for _, entry in ipairs(found) do
        local item = res.items[entry.id]
        if item and (item.category == 'Weapon' or item.category == 'Armor') then
            local ok, data = pcall(extdata.decode, entry.item)
            if ok and data and data.trial_number and data.trial_number > 0 and not data.trial_complete then
                ids[entry.id] = true
            end
        end
    end
    return ids
end

local function slip_status(slip)
    local status = slip.held_in and 'in ' .. slip.held_in or 'not owned, 1,000 gil'
    return slip.number == RELIC_PLUS_2_SLIP and status .. '; pieces must be augmented' or status
end

local function slip_item_note(group, trials)
    return group.stored and ' [already on slip]' or trials[group.id] and ' [in Magian trial]' or ''
end

local function split_dupes(dupes)
    local combine, split = {}, {}
    for _, group in ipairs(dupes) do
        local list = group.saves > 0 and combine or split
        list[#list + 1] = group
    end
    return combine, split
end

local function report_dupes(include_unstackable)
    local found = entries()
    if not found then
        return
    end
    local dupes = scan.duplicates(found, res.items, include_unstackable)
    if #dupes == 0 then
        log('No duplicate entries found.')
        return
    end
    local combine, split = split_dupes(dupes)
    local saves = 0
    for _, group in ipairs(combine) do
        saves = saves + group.saves
    end
    if #combine > 0 then
        log(('Combine these to free %d slots:'):format(saves))
        for _, group in ipairs(combine) do
            log(('   %s x%d: %s (frees %d)'):format(group.name, group.total, locations(group), group.saves))
        end
    end
    if #split > 0 then
        log('In more than one place, but combining frees nothing:')
        for _, group in ipairs(split) do
            log(('   %s x%d: %s'):format(group.name, group.total, locations(group)))
        end
    end
end

local function report_deposits()
    local found = entries()
    if not found then
        return
    end
    local results = scan.deposits(found, res.items, deposits)
    for _, deposit in ipairs(results) do
        local parts = {}
        for _, group in ipairs(deposit.items) do
            parts[#parts + 1] = ('%s x%d (%s)'):format(group.name, group.total, locations(group))
        end
        say(('%s, %s%s: '):format(deposit.npc, deposit.where, deposit.note and ' [' .. deposit.note .. ']' or ''), parts)
    end
    if #results == 0 then
        log('Nothing to deposit.')
    end
end

local function report_slips(include_wardrobes)
    local found = entries()
    if not found then
        return
    end
    local results, skipped = find_slips(found, include_wardrobes)
    local trials = trial_items(found)
    for _, slip in ipairs(results) do
        local parts = {}
        for _, group in ipairs(slip.items) do
            parts[#parts + 1] = ('%s (%s)%s'):format(group.name, locations(group), slip_item_note(group, trials))
        end
        say(('Slip %02d (%s): '):format(slip.number, slip_status(slip)), parts)
    end
    if #results == 0 then
        log('Nothing to store on slips.')
    end
    if skipped > 0 then
        log(('%d more in wardrobes. Use //bc slips all to include them.'):format(skipped))
    end
end

local function read_key()
    local file = io.open(key_path, 'r')
    if not file then
        return nil
    end
    local key = file:read('*a'):match('%S+')
    file:close()
    return key
end

local function save_key(key)
    windower.create_dir(windower.addon_path .. 'data')
    local file = io.open(key_path, 'w')
    if not file then
        error('Could not write data/ffxiah_key.txt.')
        return
    end
    file:write(key)
    file:close()
    log('FFXIAH API key saved.')
end

local function server_name()
    local server = res.servers[windower.ffxi.get_info().server]
    return server and server.en
end

local function cached(id)
    local entry = prices[id]
    return entry and os.time() - entry.time < settings.cache_minutes * 60 and entry or nil
end

local function ago(seconds)
    if seconds < 3600 then
        return ('%dm ago'):format(math.floor(seconds / 60))
    elseif seconds < 48 * 3600 then
        return ('%dh ago'):format(math.floor(seconds / 3600))
    end
    return ('%dd ago'):format(math.floor(seconds / 86400))
end

local function describe(price)
    if not price.median then
        return 'no sales' .. (price.stock and (', %d in stock'):format(price.stock) or '')
    end
    local last = ''
    if price.last then
        local age = ffxiah.last_sale_age(price)
        last = ('last sold %s%s, '):format(commas(price.last), age and ' (' .. ago(age) .. ')' or '')
    end
    return ('%s%s median (%s-%s), %s/day, %d in stock'):format(
        last, commas(price.median), commas(price.min or price.median), commas(price.max or price.median), tostring(price.sales_per_day or 0), price.stock or 0)
end

local function report_price(id)
    local entry = prices[id]
    log(('%s on %s: %s'):format(res.items[id].en, entry.server, describe(entry.single)))
    if entry.stack then
        log(('   Stack of %d: %s'):format(res.items[id].stack, describe(entry.stack)))
    end
end

local function work_queue()
    while #queue > 0 do
        local request = table.remove(queue, 1)
        local price, err = ffxiah.price(request.id, request.server, request.key, ca_path, coroutine.sleep)
        pending[request.id] = nil
        if price then
            price.time, price.server = os.time(), request.server
            prices[request.id] = price
            report_price(request.id)
        else
            error(('No price for %s: %s.'):format(res.items[request.id].en, tostring(err)))
        end
        if window.visible then
            refresh(true)
        end
    end
    fetching = false
end

local function request_price(id)
    if not auctionable(id) then
        log(res.items[id].en .. ' cannot be sold on the auction house.')
        return
    elseif cached(id) then
        report_price(id)
        return
    elseif pending[id] then
        return
    end

    local key, server = read_key(), server_name()
    if not key then
        warning('Price lookups need a free FFXIAH API key: ffxiah.com, Account Settings, Security.')
        warning('Save it with //bc key <your key>. Right-click a row to open its FFXIAH page instead.')
        return
    elseif not server then
        warning('Could not tell which server you are on.')
        return
    end

    pending[id] = true
    queue[#queue + 1] = {id = id, server = server, key = key}
    if not fetching then
        fetching = true
        coroutine.schedule(work_queue, 0)
    end
end

local function short_price(price)
    if not price.median then
        return 'no sales'
    elseif not price.last then
        return 'median ' .. commas(price.median)
    end
    return ('last %s, median %s'):format(commas(price.last), commas(price.median))
end

local function price_tag(id)
    if not auctionable(id) then
        return ''
    elseif pending[id] then
        return '  \\cs(140,140,140)...\\cr'
    end
    local entry = cached(id)
    if not entry then
        return '  \\cs(120,190,255)[price]\\cr'
    end
    local stack = entry.stack and entry.stack.median and ' / stack ' .. short_price(entry.stack) or ''
    return ('  \\cs(140,230,140)%s%s\\cr'):format(short_price(entry.single), stack)
end

local function item_row(group, indent, note, hide_location)
    return {
        id = group.id,
        text = ('%s%s%s  \\cs(170,170,170)%s%s\\cr%s'):format(
            indent, group.name, group.total > 1 and ' x' .. group.total or '', hide_location and '' or locations(group), note or '', price_tag(group.id)),
    }
end

local function heading_row(text)
    return {text = '\\cs(255,220,120)' .. text .. '\\cr'}
end

local function sellable(found)
    local groups = {}
    for _, group in ipairs(scan.sorted(found, res.items)) do
        if auctionable(group.id) and group.name:lower():find(ah_filter, 1, true) then
            groups[#groups + 1] = group
        end
    end
    return groups
end

local function bag_rows(found, rows)
    rows[1] = {text = ('All bags (%d)'):format(#sellable(found)), all_bags = true}
    for _, bag in ipairs(bags) do
        local count = #sellable(scan.in_bag(found, bag.name))
        if count > 0 then
            rows[#rows + 1] = {text = ('%s (%d)'):format(bag.name, count), bag = bag.name}
        end
    end
    return {filter = 'Showing: choose a bag', hint = 'Left-click a bag to show only its items.'}
end

-- Each builder fills rows and may return options for window.set_rows.
local builders = {
    Dupes = function(found, rows)
        local combine, split = split_dupes(scan.duplicates(found, res.items))
        if #combine > 0 then
            rows[#rows + 1] = heading_row('Combine to free slots')
            for _, group in ipairs(combine) do
                rows[#rows + 1] = item_row(group, '   ', (' (frees %d)'):format(group.saves))
            end
        end
        if #split > 0 then
            rows[#rows + 1] = heading_row('In more than one place, frees nothing')
            for _, group in ipairs(split) do
                rows[#rows + 1] = item_row(group, '   ')
            end
        end
    end,
    Deposit = function(found, rows)
        for _, deposit in ipairs(scan.deposits(found, res.items, deposits)) do
            rows[#rows + 1] = heading_row(deposit.npc .. ', ' .. deposit.where)
            for _, group in ipairs(deposit.items) do
                rows[#rows + 1] = item_row(group, '   ')
            end
        end
    end,
    Slips = function(found, rows)
        local trials = trial_items(found)
        local results, skipped = find_slips(found, false)
        for _, slip in ipairs(results) do
            rows[#rows + 1] = heading_row(('Slip %02d (%s)'):format(slip.number, slip_status(slip)))
            for _, group in ipairs(slip.items) do
                rows[#rows + 1] = item_row(group, '   ', slip_item_note(group, trials))
            end
        end
        if skipped > 0 then
            rows[#rows + 1] = heading_row(('%d more in wardrobes: //bc slips all'):format(skipped))
        end
    end,
    AH = function(found, rows)
        if choosing_bag then
            return bag_rows(found, rows)
        end
        for _, group in ipairs(sellable(ah_bag and scan.in_bag(found, ah_bag) or found)) do
            rows[#rows + 1] = item_row(group, '', nil, ah_bag ~= nil)
        end
        local matching = ah_filter ~= '' and (' matching "%s"'):format(ah_filter) or ''
        return {filter = ('Showing: %s%s (%d)  [change bag]'):format(ah_bag or 'All bags', matching, #rows)}
    end,
}

function refresh(keep_position)
    local found = entries()
    if not found then
        return false
    end
    local rows = {}
    local options = builders[window.tab](found, rows) or {}
    options.keep_position = keep_position
    window.set_rows(rows, options)
    return true
end

window = overlay.new(settings.window, TABS, {
    tab = function()
        choosing_bag = false
        refresh()
    end,
    filter = function()
        choosing_bag = not choosing_bag
        refresh()
    end,
    row = function(row)
        if row.bag or row.all_bags then
            ah_bag, choosing_bag = row.bag, false
            refresh()
        elseif row.id then
            request_price(row.id)
            refresh(true)
        end
    end,
    row_alt = function(row)
        if row.id then
            windower.open_url('https://www.ffxiah.com/item/' .. row.id)
        end
    end,
    moved = function() settings:save('all') end,
})

local function find_bag(name)
    name = name:lower():gsub('%s', '')
    for _, bag in ipairs(bags) do
        if bag.api == name then
            return bag.name
        end
    end
end

local function open_window(tab)
    window.tab = tab or window.tab
    if refresh() then
        window.show()
    end
end

local function price_command(query)
    if query == '' then
        warning('Usage: //bc price <item name>')
        return
    end
    local matches, total = scan.find_items(query, res.items, 10)
    if #matches == 0 then
        log(('No item matches "%s".'):format(query))
    elseif #matches == 1 then
        request_price(matches[1].id)
    else
        local names = {}
        for index, match in ipairs(matches) do
            names[index] = match.name
        end
        say(('%d items match: '):format(total), names)
    end
end

local function help()
    log('//bc - show or hide the window. Click an item for its AH price, right-click for its FFXIAH page.')
    log('//bc dupes [all] - items split across slots or bags (all: include gear)')
    log('//bc deposit - items an NPC can store for you')
    log('//bc slips [all] - items that fit on storage slips (all: include wardrobes)')
    log('//bc price <item> - AH price on your server')
    log('//bc ah [text] - window with your sellable items, filtered by name')
    log('//bc bag <bag> - the same window for one bag, such as sack or inventory (all: every bag)')
    log('//bc key <key> - save your FFXIAH API key')
end

local commands = {
    dupes = function(argument) report_dupes(argument:lower() == 'all') end,
    deposit = report_deposits,
    slips = function(argument) report_slips(argument:lower() == 'all') end,
    price = price_command,
    ah = function(argument)
        ah_filter, ah_bag, choosing_bag = argument:lower(), nil, false
        open_window('AH')
    end,
    bag = function(argument)
        local bag = find_bag(argument)
        if not bag and argument:lower() ~= 'all' then
            warning('Usage: //bc bag <all, inventory, satchel, sack, case, safe, safe2, storage, locker, wardrobe, wardrobe2-8>')
            return
        end
        ah_filter, ah_bag, choosing_bag = '', bag, false
        open_window('AH')
    end,
    key = function(argument)
        if argument == '' then
            warning('Usage: //bc key <your FFXIAH API key>')
        else
            save_key(argument)
        end
    end,
    help = help,
}

windower.register_event('addon command', function(command, ...)
    if not command then
        if window.visible then
            window.hide()
        else
            open_window()
        end
        return
    end
    local argument = windower.convert_auto_trans(table.concat({...}, ' '))
    local run = commands[command:lower()] or help
    run(argument)
end)

windower.register_event('mouse', function(kind, x, y, delta, blocked)
    return not blocked and window.mouse(kind, x, y, delta)
end)

windower.register_event('logout', function()
    window.hide()
    prices = {}
end)
