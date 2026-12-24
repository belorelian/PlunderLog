-- PlunderLog - Data/Database.lua
-- PlunderLog's own drop database: item search, "who drops this" and drop rates.
-- Classic Era database + WoW Forever additions. Measured Forever drop rates
-- come from the Forever Drop Tables contributors (CC BY-SA 4.0, see
-- ForeverRates-LICENSE.txt).

local ADDON, ns = ...
local DB = {}
ns.DB = DB

-- Move the data out of the global namespace into the addon
DB.Items         = PlunderLogData_Items or {}         -- [itemId] = { name, quality }
DB.Creatures     = PlunderLogData_Creatures or {}     -- [npcId] = { name, minLevel, maxLevel, rank, type, family }
DB.LootByItem    = PlunderLogData_LootByItem or {}    -- [itemId] = { { npcId, chance, maxCount }, ... }
DB.CreaturePools = PlunderLogData_CreaturePools or {} -- [npcId] = { { poolId, chance }, ... }
DB.PoolItems     = PlunderLogData_PoolItems or {}     -- [poolId] = { { itemId, chance, maxCount }, ... }
DB.ItemPools     = PlunderLogData_ItemPools or {}     -- [itemId] = { poolId, ... }
DB.Zones         = PlunderLogData_Zones or {}         -- [npcId] = { { zone, x, y }, ... }
DB.Overrides     = PlunderLogData_Overrides or {}     -- ["npcId:itemId"] = measured Forever rate
DB.Measured      = PlunderLogData_Measured or {}      -- ["npcId:itemId"] = looted corpses behind a Forever rate
DB.Skinning      = PlunderLogData_Skinning or {}      -- [itemId] = { { npcId, chance per skinned corpse, skinned }, ... }
DB.Info          = PlunderLogData_Info or {}          -- when the Forever data was built
PlunderLogData_Measured, PlunderLogData_Skinning, PlunderLogData_Info = nil, nil, nil
PlunderLogData_Items, PlunderLogData_Creatures, PlunderLogData_LootByItem = nil, nil, nil
PlunderLogData_CreaturePools, PlunderLogData_PoolItems, PlunderLogData_ItemPools = nil, nil, nil
DB.Spawns        = PlunderLogData_Spawns or {}        -- [npcId] = { [mapId] = { worldX, worldY, ... } }
DB.Maps          = PlunderLogData_Maps or {}          -- [mapId] = { name, type }
DB.Spots         = PlunderLogData_Spots or {}         -- [npcId] = { [uiMapID] = { cell, kills, ... } } (Forever kill spots)
PlunderLogData_Zones, PlunderLogData_Overrides = nil, nil
PlunderLogData_Spawns, PlunderLogData_Maps, PlunderLogData_Spots = nil, nil, nil

----------------------------------------------------------------
-- Names
----------------------------------------------------------------
function DB.GetItemDisplayName(itemId, data)
    data = data or DB.Items[itemId]
    local n = data and data[1]
    if n and n ~= "" then return n end
    return "Item #" .. itemId
end

-- Items added from Forever data arrive without a name; the game client fills it in
function DB.FillUnnamed()
    local getInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    local request = C_Item and C_Item.RequestLoadItemDataByID
    local changed = false
    for id, data in pairs(DB.Items) do
        if data[3] then
            local name, _, q = getInfo(id)
            if name then
                data[1], data[2], data[3] = name, q or data[2], nil
                changed = true
            elseif request then
                pcall(request, id)
            end
        end
    end
    if changed then DB.ResetSearch() end
    return changed
end

-- Zone entries are { "Zone name", x, y } or, for newer data, { uiMapID, x, y }
function DB.ZoneName(z)
    local v = z and z[1]
    if type(v) == "number" then
        local info = C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(v)
        return info and info.name or nil
    end
    return v
end

function DB.GetCreatureDisplayName(npcId, englishName)
    return englishName or (DB.Creatures[npcId] and DB.Creatures[npcId][1]) or ("NPC #" .. npcId)
end

----------------------------------------------------------------
-- Item search (case and accent insensitive)
----------------------------------------------------------------
local NORM = {}
do
    local function add(chars, to)
        for ch in chars:gmatch("[\194-\244][\128-\191]*") do NORM[ch] = to end
    end
    add("àáâãäåÀÁÂÃÄÅ", "a"); add("çÇ", "c"); add("èéêëÈÉÊË", "e"); add("ìíîïÌÍÎÏ", "i")
    add("ñÑ", "n"); add("òóôõöøÒÓÔÕÖØ", "o"); add("ùúûüÙÚÛÜ", "u"); add("ýÿÝ", "y")
    add("ßẞ", "ss"); add("æÆ", "ae"); add("œŒ", "oe")
end

function DB.NormalizeText(s)
    if not s then return "" end
    s = s:gsub("[\194-\244][\128-\191]*", function(ch) return NORM[ch] end)
    return s:lower()
end

local searchIndex
local function BuildIndex()
    searchIndex = {}
    for id, data in pairs(DB.Items) do
        if data[1] and data[1] ~= "" then searchIndex[id] = DB.NormalizeText(data[1]) end
    end
end
function DB.ResetSearch() searchIndex = nil end

-- Exact name > starts with > contains
function DB.FindItemsByName(text)
    text = DB.NormalizeText(text):gsub("^%s+", ""):gsub("%s+$", "")
    if text == "" then return {} end
    if not searchIndex then BuildIndex() end
    local len = #text
    local exact, starts, contains = {}, {}, {}
    for id, n in pairs(searchIndex) do
        if n == text then exact[#exact + 1] = id
        elseif n:sub(1, len) == text then starts[#starts + 1] = id
        elseif n:find(text, 1, true) then contains[#contains + 1] = id end
    end
    if #exact > 0 then
        for _, id in ipairs(starts) do exact[#exact + 1] = id end
        return exact
    end
    if #starts > 0 then
        for _, id in ipairs(contains) do starts[#starts + 1] = id end
        return starts
    end
    return contains
end

----------------------------------------------------------------
-- Who drops an item: direct drops + shared loot pools
----------------------------------------------------------------
function DB.GetDropsForItem(itemId)
    local byCreature = {}

    local direct = DB.LootByItem[itemId]
    if direct then
        for _, row in ipairs(direct) do
            local npc, chance, maxCount = row[1], row[2], row[3]
            local cur = byCreature[npc]
            if not cur or math.abs(cur.chance) < math.abs(chance) then
                byCreature[npc] = { chance = chance, maxcount = maxCount }
            end
        end
    end

    local pools = DB.ItemPools[itemId]
    if pools then
        local poolSet = {}
        for _, p in ipairs(pools) do poolSet[p] = true end
        for npc, links in pairs(DB.CreaturePools) do
            for _, link in ipairs(links) do
                local pool, outer = link[1], link[2]
                if poolSet[pool] then
                    for _, pi in ipairs(DB.PoolItems[pool] or {}) do
                        if pi[1] == itemId then
                            local effective = outer * pi[2] / 100
                            local cur = byCreature[npc]
                            if not cur or math.abs(cur.chance) < effective then
                                byCreature[npc] = { chance = effective, maxcount = pi[3] }
                            end
                        end
                    end
                end
            end
        end
    end

    local results = {}
    for npc, d in pairs(byCreature) do
        local info = DB.Creatures[npc]
        if info then
            local key = npc .. ":" .. itemId
            local override = DB.Overrides[key]
            results[#results + 1] = {
                creatureId = npc,
                name = DB.GetCreatureDisplayName(npc, info[1]),
                minLevel = info[2] or 0,
                maxLevel = info[3] or 0,
                rank = info[4] or 0,
                creatureType = info[5],
                chance = override or d.chance,
                maxcount = d.maxcount,
                measured = DB.Measured[key],   -- looted corpses behind a Forever-measured rate
            }
        end
    end
    -- Skinning: chance per skinned corpse (shown as separate rows)
    for _, row in ipairs(DB.Skinning[itemId] or {}) do
        local npc, chance, skinned = row[1], row[2], row[3]
        local info = DB.Creatures[npc]
        if info then
            results[#results + 1] = {
                creatureId = npc,
                name = DB.GetCreatureDisplayName(npc, info[1]),
                minLevel = info[2] or 0, maxLevel = info[3] or 0, rank = info[4] or 0,
                chance = chance, skinning = true, measured = skinned,
            }
        end
    end
    table.sort(results, function(a, b) return a.chance > b.chance end)
    return results
end

function DB.GetPrecomputedZones(npcId)
    return DB.Zones[npcId]
end

----------------------------------------------------------------
-- Where you've actually killed a monster (recorded by PlunderLog)
----------------------------------------------------------------
function DB.RecordLocation(npcId)
    local db = ns.db
    if not db then return end
    local zone = (GetRealZoneText and GetRealZoneText()) or (GetZoneText and GetZoneText())
    if not zone or zone == "" then return end
    local sub = GetSubZoneText and GetSubZoneText() or ""
    if sub == zone then sub = "" end
    db.locations = db.locations or {}
    local list = db.locations[npcId]
    if not list then list = {}; db.locations[npcId] = list end
    local key = sub .. "|" .. zone
    for _, e in ipairs(list) do
        if e.key == key then e.count = e.count + 1; return end
    end
    if #list < 12 then
        list[#list + 1] = { key = key, zone = zone, subzone = sub ~= "" and sub or nil, count = 1 }
    end
end

function DB.GetCapturedLocations(npcId)
    local list = ns.db and ns.db.locations and ns.db.locations[npcId]
    if not list then return {} end
    local copy = {}
    for i, e in ipairs(list) do copy[i] = e end
    table.sort(copy, function(a, b) return a.count > b.count end)
    return copy
end

function DB.FormatCapturedLocation(loc)
    if loc.subzone then return loc.subzone .. " - " .. loc.zone end
    return loc.zone
end

function DB.GetTopCapturedZoneLabel(npcId)
    local caps = DB.GetCapturedLocations(npcId)
    return caps[1] and DB.FormatCapturedLocation(caps[1]) or nil
end

----------------------------------------------------------------
-- Catalog: every item a monster can drop, sorted into farming categories.
-- Item class and icon come from GetItemInfoInstant (no server request).
----------------------------------------------------------------
DB.CATEGORIES = {
    { key = "all",         label = "All farmable items",  rep = nil },
    { key = "cloth",       label = "Cloth",               rep = 2589 },  -- Linen Cloth
    { key = "leather",     label = "Leather & Hides",     rep = 2318 },  -- Light Leather
    { key = "ore",         label = "Ore, Metal & Stone",  rep = 2770 },  -- Copper Ore
    { key = "herb",        label = "Herbs",               rep = 2447 },  -- Peacebloom
    { key = "meat",        label = "Meat & Fish",         rep = 769 },   -- Chunk of Boar Meat
    { key = "elemental",   label = "Elemental",           rep = 7078 },  -- Essence of Fire
    { key = "enchanting",  label = "Enchanting",          rep = 10940 }, -- Strange Dust
    { key = "gems",        label = "Gems & Jewels",       rep = 818 },   -- Tigerseye
    { key = "recipes",     label = "Recipes & Patterns",  rep = nil },
    { key = "mounts",      label = "Mounts",              rep = 13335 }, -- Deathcharger's Reins
    { key = "pets",        label = "Pets",                rep = 8494 },  -- Parrot Cage (Hyacinth Macaw)
    { key = "weapons",     label = "Weapons",             rep = nil },
    { key = "armor",       label = "Armor",               rep = nil },
    { key = "consumables", label = "Consumables",         rep = 118 },   -- Minor Healing Potion
    { key = "tradegoods",  label = "Other Trade Goods",   rep = nil },
    { key = "quest",       label = "Quest Items",         rep = nil },
    { key = "other",       label = "Other",               rep = nil },
}

-- Popular farms shown on the welcome page (only those in the database appear)
DB.FEATURED = { 2589, 2592, 4306, 4338, 14047, 14256, 2318, 4234, 7078, 7076, 7067, 7080, 12811, 14344, 13468, 12808 }

local TRADE_SUB = { [5] = "cloth", [6] = "leather", [7] = "ore", [8] = "meat", [9] = "herb", [10] = "elemental", [12] = "enchanting", [4] = "gems" }
local SUBTYPE_WORDS = { { "cloth", "cloth" }, { "leather", "leather" }, { "metal", "ore" }, { "stone", "ore" },
    { "herb", "herb" }, { "meat", "meat" }, { "cooking", "meat" }, { "elemental", "elemental" }, { "enchant", "enchanting" }, { "jewel", "gems" } }

local function Classify(classID, subID, subType)
    if classID == 7 then
        if TRADE_SUB[subID] then return TRADE_SUB[subID] end
        local s = (subType or ""):lower()
        for _, w in ipairs(SUBTYPE_WORDS) do if s:find(w[1], 1, true) then return w[2] end end
        return "tradegoods"
    elseif classID == 3 then return "gems"
    elseif classID == 9 then return "recipes"
    elseif classID == 15 and subID == 5 then return "mounts"
    elseif (classID == 15 and subID == 2) or classID == 17 then return "pets"
    elseif classID == 2 then return "weapons"
    elseif classID == 4 then return "armor"
    elseif classID == 0 then return "consumables"
    elseif classID == 5 then return "tradegoods"
    elseif classID == 12 then return "quest"
    end
    return "other"
end

local function ItemInstant(id)
    local f = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    if not f then return nil end
    local ok, _, _, subType, _, icon, classID, subID = pcall(f, id)
    if not ok then return nil end
    return classID, subID, subType, icon
end
DB.ItemInstant = ItemInstant

-- Builds (once) and returns the catalog:
--   catalog.all = { entry, ... }, catalog.byCat[key] = { entry, ... }, catalog.byId[id] = entry
--   entry = { id, name, search, q, cat, icon, best }   (best = best known drop % or 0)
function DB.GetCatalog()
    if DB.catalog then return DB.catalog end
    local best = {}
    for item, rows in pairs(DB.LootByItem) do
        for _, r in ipairs(rows) do
            local c = math.abs(r[2] or 0)
            if c > (best[item] or -1) then best[item] = c end
        end
    end
    local poolOuter = {}
    for _, links in pairs(DB.CreaturePools) do
        for _, l in ipairs(links) do
            if (poolOuter[l[1]] or 0) < l[2] then poolOuter[l[1]] = l[2] end
        end
    end
    for pool, items in pairs(DB.PoolItems) do
        local outer = poolOuter[pool]
        if outer then
            for _, pi in ipairs(items) do
                local e = outer * pi[2] / 100
                if e > (best[pi[1]] or -1) then best[pi[1]] = e end
            end
        end
    end
    for key, rate in pairs(DB.Overrides) do
        local item = tonumber(key:match(":(%d+)$"))
        if item and best[item] and rate > best[item] then best[item] = rate end
    end

    local catalog = { all = {}, byCat = {}, byId = {} }
    for _, c in ipairs(DB.CATEGORIES) do catalog.byCat[c.key] = {} end
    for id, rate in pairs(best) do
        local data = DB.Items[id]
        if data then
            local classID, subID, subType, icon = ItemInstant(id)
            local cat = classID and Classify(classID, subID, subType) or "other"
            local e = { id = id, name = data[1], search = DB.NormalizeText(data[1]), q = data[2] or 1,
                        cat = cat, icon = icon, best = rate }
            catalog.all[#catalog.all + 1] = e
            local list = catalog.byCat[cat] or catalog.byCat.other
            list[#list + 1] = e
            catalog.byId[id] = e
        end
    end
    catalog.byCat.all = catalog.all
    -- Category icons: a typical item, or the best-quality item in it
    catalog.icons = {}
    for _, c in ipairs(DB.CATEGORIES) do
        local icon
        if c.rep then icon = select(4, ItemInstant(c.rep)) end
        if not icon then
            local pick
            for _, e in ipairs(catalog.byCat[c.key]) do
                if e.icon and (not pick or e.q > pick.q) then pick = e end
            end
            icon = pick and pick.icon
        end
        catalog.icons[c.key] = icon or "Interface\\Icons\\INV_Misc_Bag_10"
    end
    DB.catalog = catalog
    return catalog
end

----------------------------------------------------------------
-- Browse index: every item that drops from a monster, sorted into
-- categories. Built in small chunks so the game never stutters.
----------------------------------------------------------------
DB.CATEGORIES = {
    { key = "all",        label = "All drops",          icon = "Interface\\Icons\\INV_Misc_Bag_10" },
    { key = "cloth",      label = "Cloth",              icon = "Interface\\Icons\\INV_Fabric_Linen_01" },
    { key = "leather",    label = "Leather & Hides",    icon = "Interface\\Icons\\INV_Misc_LeatherScrap_02" },
    { key = "metal",      label = "Metal & Stone",      icon = "Interface\\Icons\\INV_Ore_Copper_01" },
    { key = "herb",       label = "Herbs",              icon = "Interface\\Icons\\INV_Misc_Flower_02" },
    { key = "cooking",    label = "Meat & Cooking",     icon = "Interface\\Icons\\INV_Misc_Food_14" },
    { key = "elemental",  label = "Elemental & Magic",  icon = "Interface\\Icons\\Spell_Fire_Fire" },
    { key = "gems",       label = "Gems",               icon = "Interface\\Icons\\INV_Misc_Gem_01" },
    { key = "tradegoods", label = "Other materials",    icon = "Interface\\Icons\\INV_Misc_Gear_01" },
    { key = "recipe",     label = "Recipes & Patterns", icon = "Interface\\Icons\\INV_Scroll_03" },
    { key = "weapon",     label = "Weapons",            icon = "Interface\\Icons\\INV_Sword_04" },
    { key = "armor",      label = "Armor",              icon = "Interface\\Icons\\INV_Chest_Chain" },
    { key = "consumable", label = "Consumables",        icon = "Interface\\Icons\\INV_Potion_51" },
    { key = "quest",      label = "Quest items",        icon = "Interface\\Icons\\INV_Misc_Note_01" },
    { key = "collect",    label = "Mounts & Pets",      icon = "Interface\\Icons\\Ability_Mount_RidingHorse" },
    { key = "other",      label = "Everything else",    icon = "Interface\\Icons\\INV_Misc_Bone_01" },
}
DB.CATEGORY_BY_KEY = {}
for _, c in ipairs(DB.CATEGORIES) do DB.CATEGORY_BY_KEY[c.key] = c end

local function NameGuess(name)
    local n = (name or ""):lower()
    if n:find("cloth") or n:find("silk") or n:find("weave") or n:find("felcloth") then return "cloth" end
    if n:find("leather") or n:find("hide") or n:find(" scale") or n:find("pelt") then return "leather" end
    if n:find(" ore$") or n:find(" bar$") or n:find("stone$") or n:find("^thorium") then return "metal" end
    if n:find("meat") or n:find("flank") or n:find("haunch") or n:find("egg") or n:find("chunk of") or n:find(" leg$") or n:find("fillet") then return "cooking" end
    if n:find("essence") or n:find("elemental") or n:find("^heart of") or n:find("^breath of") or n:find("^core of")
        or n:find("dust$") or n:find("shard$") or n:find("^globe of water") or n:find("ichor") then return "elemental" end
    return nil
end

local function Classify(id, data)
    local getInstant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    local classID, sub, icon
    if getInstant then
        local _, _, _, _, ic, c, s = getInstant(id)
        classID, sub, icon = c, s, ic
    end
    local name = data and data[1]
    if classID == 7 or classID == 5 then           -- Trade Goods / Reagent
        if sub == 5 then return "cloth", icon
        elseif sub == 6 then return "leather", icon
        elseif sub == 7 then return "metal", icon
        elseif sub == 9 then return "herb", icon
        elseif sub == 8 then return "cooking", icon
        elseif sub == 10 or sub == 12 then return "elemental", icon
        elseif sub == 4 then return "gems", icon end
        return NameGuess(name) or "tradegoods", icon
    elseif classID == 3 then return "gems", icon
    elseif classID == 9 then return "recipe", icon
    elseif classID == 2 then return "weapon", icon
    elseif classID == 4 then return "armor", icon
    elseif classID == 0 then return "consumable", icon
    elseif classID == 12 then return "quest", icon
    elseif classID == 17 or (classID == 15 and (sub == 2 or sub == 5)) then return "collect", icon
    elseif classID == nil then
        return NameGuess(name) or "other", icon
    end
    return "other", icon
end

DB.byCat, DB.catOf, DB.ready, DB.building = {}, {}, false, false

function DB.BuildBrowseIndex(onDone)
    if DB.ready then if onDone then onDone() end return end
    DB.onReady = DB.onReady or {}
    if onDone then DB.onReady[#DB.onReady + 1] = onDone end
    if DB.building then return end
    DB.building = true

    local ids, seen = {}, {}
    for id in pairs(DB.LootByItem) do if DB.Items[id] and not seen[id] then seen[id] = true; ids[#ids + 1] = id end end
    for id in pairs(DB.ItemPools) do if DB.Items[id] and not seen[id] then seen[id] = true; ids[#ids + 1] = id end end
    for id in pairs(DB.Skinning) do if DB.Items[id] and not seen[id] then seen[id] = true; ids[#ids + 1] = id end end
    if DB.ExtraItems then
        for _, id in ipairs(DB.ExtraItems()) do if DB.Items[id] and not seen[id] then seen[id] = true; ids[#ids + 1] = id end end
    end
    for _, c in ipairs(DB.CATEGORIES) do DB.byCat[c.key] = {} end

    local i = 1
    local function Step()
        local stop = math.min(#ids, i + 1500)
        for k = i, stop do
            local id = ids[k]
            local cat = Classify(id, DB.Items[id])
            DB.catOf[id] = cat
            local list = DB.byCat[cat] or DB.byCat.other
            list[#list + 1] = id
            local all = DB.byCat.all
            all[#all + 1] = id
        end
        i = stop + 1
        if i <= #ids and C_Timer then
            C_Timer.After(0, Step)
        else
            DB.ready, DB.building = true, false
            for _, fn in ipairs(DB.onReady) do pcall(fn) end
            DB.onReady = {}
        end
    end
    Step()
end

-- Add one item to a finished index (e.g. a new discovery)
function DB.AddToIndex(id)
    if not DB.ready or DB.catOf[id] or not DB.Items[id] then return end
    local cat = Classify(id, DB.Items[id])
    DB.catOf[id] = cat
    local list = DB.byCat[cat] or DB.byCat.other
    list[#list + 1] = id
    DB.byCat.all[#DB.byCat.all + 1] = id
end

function DB.CategoryCount(key)
    local list = DB.byCat[key]
    return list and #list or 0
end
