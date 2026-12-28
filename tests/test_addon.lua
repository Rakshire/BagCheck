local h = dofile('tests/harness.lua')
local slips = dofile(os.getenv('SCRATCH') .. '/res/slips.lua')

local function has(text, wanted)
    if not text:find(wanted, 1, true) then
        lua_error('missing "' .. wanted .. '" in:\n' .. text, 2)
    end
end
local function lacks(text, unwanted)
    if text:find(unwanted, 1, true) then
        lua_error('unexpected "' .. unwanted .. '" in:\n' .. text, 2)
    end
end

-- Slip 23 with its second item already stored.
local slip23 = slips[23]
local first, second = slip23.items[1], slip23.items[2]
h.set_items({
    inventory = {{2955, 8}, {1179, 42}, {4096, 12}, {4096, 12}, {first, 1}, {4096, 3}},
    satchel = {{2955, 1}, {8711, 6}, {slip23.item_id, 1, string.char(2) .. ('\0'):rep(23)}},
    sack = {{1179, 99}, {1449, 65}},
    locker = {{1449, 18}, {2955, 99}},
    wardrobe = {{26181, 1}, {second, 1}},
    wardrobe2 = {{26181, 1}},
})

local out = h.command('dupes')
has(out, "Kindred's Crest x108: Inventory x8, Satchel x1, Locker x99 (frees 1)")
has(out, 'T. Whiteshell x83: Sack x65, Locker x18 (frees 1)')
has(out, 'Shihei x141')
lacks(out, 'Shihei x141: Inventory x42, Sack x99 (frees')
has(out, 'Combine these to free 2 slots:')
assert(out:find('combining frees nothing:\n[^\n]*Shihei x141'), out)
lacks(out, 'Fire Crystal')
lacks(out, 'Chirich')
has(h.command('dupes', 'all'), 'Chirich Ring x2: Wardrobe x1, Wardrobe 2 x1')

out = h.command('deposit')
has(out, "Shami, Port Jeuno H-8: Kindred's Crest x108")
has(out, 'Copper Voucher x6 (Satchel)')
has(out, 'Fire Crystal x27')
lacks(out, 'Whiteshell')

out = h.command('slips')
has(out, 'Slip 23 (in Satchel): ')
has(out, '1 more in wardrobes')
lacks(out, 'already on slip')
has(h.command('slips', 'all'), '[already on slip]')

-- Lookups
has(h.command('price', 'zzzz'), 'No item matches')
has(h.command('price', 'fire', 'cr'), 'Fire Crystal')
has(h.command('price', 'copper voucher'), 'cannot be sold')
has(h.command('price', 'shihei'), '//bc key')

-- Window
h.command()
assert(h.find_text('BagCheck'), 'window did not open')
has(h.click('Shihei'), '//bc key')
h.click('Shihei', true)
assert(h.urls[1] == 'https://www.ffxiah.com/item/1179', h.urls[1])
h.click('^ Deposit')
assert(h.find_text('Shami, Port Jeuno'))
h.click('^ Slips')
assert(h.find_text('Slip 23') and h.find_text('1 more in wardrobes'))
h.click('^ AH')
assert(h.find_text('Shihei') and not h.find_text('Copper Voucher'))
h.command('ah', 'whites')
assert(h.find_text('Whiteshell') and not h.find_text('Shihei'))

-- Bag filter: everything by default, then by click, then by command
h.command('ah')
assert(h.find_text('Showing: All bags %('))
assert(h.find_text('Shihei x141  Inventory x42, Sack x99'))
h.click('Showing: All bags')
assert(h.find_text('Inventory %(2%)') and h.find_text('Sack %(2%)'), 'bag list is wrong')
assert(not h.find_text('Satchel'), 'listed a bag with nothing to sell')
h.click('^ Sack %(2%)')
assert(h.find_text('Showing: Sack %(2%)'))
assert(h.find_text('Shihei x99 ') and h.find_text('Whiteshell x65 ') and not h.find_text('Fire Crystal'))
has(h.click('Shihei'), '//bc key')
h.click('^ Dupes')
assert(not h.find_text('Showing'), 'filter line stayed on another tab')
h.click('^ AH')
assert(h.find_text('Showing: Sack'), 'bag choice was lost on tab change')
h.click('Showing: Sack')
h.click('^ All bags')
assert(h.find_text('Shihei x141'))
h.command('bag', 'Wardrobe', '2')
assert(h.find_text('Showing: Wardrobe 2'))
h.command('bag', 'sack')
assert(h.find_text('Showing: Sack'))
has(h.command('bag', 'pocket'), 'Usage: //bc bag')
h.command('bag', 'all')
assert(h.find_text('Showing: All bags'))
h.command('ah', 'whites')
assert(h.find_text('Showing: All bags matching "whites" %(1%)'))
assert(not h.fire('mouse', 1, 1900, 1000, 0, false), 'click outside the window was swallowed')

-- Dragging moves the whole window
local title, body = h.find_text('BagCheck'), h.find_text('Whiteshell')
local dx, dy = body.x - title.x, body.y - title.y
h.fire('mouse', 1, title.x + 5, title.y + 5, 0, false)
h.fire('mouse', 0, title.x + 105, title.y + 55, 0, false)
h.fire('mouse', 2, title.x + 5, title.y + 5, 0, false)
assert(title.x == 400 and title.y == 250, title.x .. ',' .. title.y)
assert(body.x - title.x == dx and body.y - title.y == dy)

-- Price results, with the network stubbed
local ffxiah = require('ffxiah')
local real_get, calls = ffxiah.get, 0
local function sales(price, age)
    return ('{"item":{"id":1179},"stack":false,"sales":[{"sold_at":"%s","price":%d,"seller":{"name":"A","server":"Asura"},"buyer":null}],"truncated":true}')
        :format(os.date('!%Y-%m-%dT%H:%M:%SZ', os.time() - age), price)
end
local sales_down = false
ffxiah.get = function(path, key)
    calls = calls + 1
    assert(key == 'test-key')
    if path:find('/sales') then
        if sales_down then return nil, 'timed out' end
        if path == '/v1/items/1179/sales?server=Asura&limit=1' then return 200, sales(1250, 3 * 3600 + 60) end
        assert(path == '/v1/items/1179/sales?server=Asura&limit=1&stack=1', path)
        return 200, sales(39000, 5 * 86400 + 60)
    end
    assert(path == '/v1/items/1179?server=Asura', path)
    return 200, '{"item":{"id":1179,"name":"Shihei","name_jp":"\231\180\153","stack_size":99,"ex":false},"server":{"id":28,"name":"Asura"},'
        .. '"prices":{"single":{"median":1000,"average":1583.86,"min":200,"max":10000,"sales_per_day":0.16,"stock":0},'
        .. '"stack":{"median":45000,"average":45000.5,"min":40000,"max":50000,"sales_per_day":12.5,"stock":31}}}'
end
h.command('key', 'test-key')
h.command('ah')
assert(calls == 0, 'opening the window fetched a price')
h.click('Shihei')
assert(h.find_text('Shihei.*%.%.%.'), 'no pending marker')
h.click('Shihei')
h.run_scheduled()
has(table.concat(h.chat, '\n'), 'Shihei on Asura: last sold 1,250 (3h ago), 1,000 median (200-10,000), 0.16/day, 0 in stock')
has(table.concat(h.chat, '\n'), 'Stack of 99: last sold 39,000 (5d ago), 45,000 median (40,000-50,000), 12.5/day, 31 in stock')
assert(h.find_text('last 1,250, median 1,000 / stack last 39,000, median 45,000'))
h.click('Shihei')
h.run_scheduled()
assert(calls == 3, 'cached price was fetched again')

-- The median still shows when the sales request fails
sales_down = true
h.fire('logout')
h.command('price', 'shihei')
h.run_scheduled()
has(table.concat(h.chat, '\n'), 'Shihei on Asura: 1,000 median')
h.command('ah')

ffxiah.get = function() return 200, '{"prices":{"single":{"median":null,"min":null,"max":null,"sales_per_day":0,"stock":0},"stack":null}}' end
h.command('price', 't. whiteshell')
h.run_scheduled()
has(table.concat(h.chat, '\n'), 'no sales, 0 in stock')

-- Scrolling
h.set_items((function()
    local bag = {}
    for index = 1, 40 do bag[index] = {4095 + (index > 16 and index + 100 or index), 1} end
    return {inventory = bag}
end)())
h.command('ah')
local before = h.find_text('scroll for more')
assert(before, 'no paging footer')
local shown = before.text
assert(h.fire('mouse', 10, before.x + 5, before.y + 5, -1, false) == true)
assert(before.text ~= shown, 'wheel did not scroll')

h.click('^ x ')
assert(not h.find_text('BagCheck') and not h.find_text('Showing'), 'window did not close')

-- Real TLS round trip with a bad key
if os.getenv('LIVE') then
    ffxiah.get = real_get
    h.command('price', 'fire crystal')
    local polls = h.run_scheduled()
    has(table.concat(h.chat, '\n'), 'FFXIAH rejected the API key')
    print('live request ok, yielded ' .. polls .. ' times')
end
print('all tests passed')
