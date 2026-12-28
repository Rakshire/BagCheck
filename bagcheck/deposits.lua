-- Items an NPC stores for you and hands back (or spends from your balance).
-- Trades that consume the item, such as Alexandrite or Kinetic Units, are left out.

local function range(first, last)
    local ids = {}
    for id = first, last do
        ids[#ids + 1] = id
    end
    return ids
end

local function join(...)
    local ids = {}
    for _, list in ipairs({...}) do
        for _, id in ipairs(list) do
            ids[#ids + 1] = id
        end
    end
    return ids
end

return {
    {npc = 'Shami', where = 'Port Jeuno H-8', ids = {1126, 1127, 2955, 2956, 2957}},
    {npc = 'RoE NPC', where = "Southern San d'Oria G-10, Bastok Markets E-11, Windurst Woods J-10, Western Adoulin H-11", ids = {8711}},
    {npc = 'Greyson', where = 'Lower Jeuno G-11', ids = {9277}},
    {npc = 'Sagheera', where = 'Port Jeuno I-8', note = 'max 9,999', ids = {1875}},
    {npc = 'Monisette', where = 'Port Jeuno I-8', note = 'max 255 each', ids = range(4064, 4073)},
    {npc = 'Ephemeral Moogle', where = 'crafting guilds, Mog Garden', note = 'max 5,000 per element', ids = range(4096, 4111)},
    {npc = 'Oseem', where = 'Norg I-7', note = 'max 255 each, costs silt', ids = {9210, 9211, 9212}},
    {npc = 'Divainy-Gamainy', where = 'Western Adoulin J-10', note = 'max 99 each', ids = join(range(3951, 3956), range(4033, 4035), range(8930, 8965))},
    {npc = 'Lola', where = 'Eastern Adoulin G-8', note = 'max 255 each', ids = {3950, 4036}},
    {npc = 'Lorissa', where = 'Yorcia Weald I-10 (???)', note = 'max 255', ids = {9050}},
}
