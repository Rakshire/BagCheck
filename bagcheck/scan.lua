-- Inventory analysis. No Windower calls, so it can be tested outside the game.

local scan = {}

-- bags: ordered list of {api=, name=}; items: windower.ffxi.get_items()
function scan.collect(items, bags)
    local entries = {}
    for _, bag in ipairs(bags) do
        for _, item in ipairs(items[bag.api] or {}) do
            if type(item) == 'table' and item.id and item.id > 0 then
                entries[#entries + 1] = {
                    id = item.id,
                    count = item.count,
                    bag = bag.name,
                    wardrobe = bag.api:find('^wardrobe') ~= nil,
                    item = item,
                }
            end
        end
    end
    return entries
end

-- One group per item id, in first-seen order, with per-bag totals.
function scan.group(entries, res_items)
    local groups, by_id = {}, {}
    for _, entry in ipairs(entries) do
        local group = by_id[entry.id]
        if not group then
            local res = res_items[entry.id]
            group = {id = entry.id, name = res and res.en or 'Unknown item ' .. entry.id, stack = res and res.stack or 1, total = 0, slots = 0, bags = {}}
            by_id[entry.id] = group
            groups[#groups + 1] = group
        end
        group.total = group.total + entry.count
        group.slots = group.slots + 1

        local bag = group.bags[entry.bag]
        if not bag then
            bag = {name = entry.bag, count = 0}
            group.bags[entry.bag] = bag
            group.bags[#group.bags + 1] = bag
        end
        bag.count = bag.count + entry.count
    end
    return groups, by_id
end

function scan.in_bag(entries, bag)
    local found = {}
    for _, entry in ipairs(entries) do
        if entry.bag == bag then
            found[#found + 1] = entry
        end
    end
    return found
end

local function by_name(a, b)
    return a.name < b.name
end

function scan.sorted(entries, res_items)
    local groups = scan.group(entries, res_items)
    table.sort(groups, by_name)
    return groups
end

-- Items split over several bags, or over more slots than their stack size needs.
function scan.duplicates(entries, res_items, include_unstackable)
    local found = {}
    for _, group in ipairs(scan.group(entries, res_items)) do
        local stack = math.max(group.stack, 1)
        group.saves = group.slots - math.ceil(group.total / stack)
        if (stack > 1 or include_unstackable) and (#group.bags > 1 or group.saves > 0) then
            found[#found + 1] = group
        end
    end
    table.sort(found, function(a, b)
        if a.saves ~= b.saves then
            return a.saves > b.saves
        end
        return a.name < b.name
    end)
    return found
end

function scan.deposits(entries, res_items, deposits)
    local _, by_id = scan.group(entries, res_items)
    local found = {}
    for _, deposit in ipairs(deposits) do
        local items = {}
        for _, id in ipairs(deposit.ids) do
            items[#items + 1] = by_id[id]
        end
        if #items > 0 then
            found[#found + 1] = {npc = deposit.npc, where = deposit.where, note = deposit.note, items = items}
        end
    end
    return found
end

-- slips: res.slips; stored: {[slip item id] = {[item id] = true}}
-- Returns the slips with something to store, and how many wardrobe items were left out.
function scan.slips(entries, res_items, slips, stored, include_wardrobes)
    local slip_of, held = {}, {}
    for number, slip in pairs(slips) do
        for _, id in ipairs(slip.items) do
            if id > 0 then
                slip_of[id] = number
            end
        end
    end
    for _, entry in ipairs(entries) do
        held[entry.id] = held[entry.id] or entry.bag
    end

    local wanted, skipped = {}, 0
    for _, entry in ipairs(entries) do
        if slip_of[entry.id] then
            if entry.wardrobe and not include_wardrobes then
                skipped = skipped + 1
            else
                wanted[#wanted + 1] = entry
            end
        end
    end

    local found, by_number = {}, {}
    for _, group in ipairs(scan.sorted(wanted, res_items)) do
        local number = slip_of[group.id]
        local slip = by_number[number]
        if not slip then
            local item_id = slips[number].item_id
            slip = {number = number, item_id = item_id, held_in = held[item_id], items = {}}
            by_number[number] = slip
            found[#found + 1] = slip
        end
        group.stored = (stored[slip.item_id] or {})[group.id] or false
        slip.items[#slip.items + 1] = group
    end
    table.sort(found, function(a, b) return a.number < b.number end)
    return found, skipped
end

function scan.find_items(query, res_items, limit)
    query = query:lower()
    local partial = {}
    for id, item in pairs(res_items) do
        local short, long = item.en:lower(), (item.enl or ''):lower()
        if short == query or long == query then
            return {{id = id, name = item.en}}
        elseif short:find(query, 1, true) or long:find(query, 1, true) then
            partial[#partial + 1] = {id = id, name = item.en}
        end
    end
    table.sort(partial, by_name)
    local total = #partial
    for index = total, limit + 1, -1 do
        partial[index] = nil
    end
    return partial, total
end

return scan
